//! Full-depth test circuit for one-note ZIP 2005 recovery.
//!
//! Bind the recovery key to a legacy note and check the note's membership
//! and original nullifier. The payment constraints bind a candidate output
//! and enforce the public value balance. The circuit exposes `rk` for the
//! separate RedPallas signature check.

mod curve;
mod hash;
mod keys;
mod payment;
mod reduction;
mod tests;
mod tree;
mod witness;

use alloc::vec::Vec;

use self::{
    curve::{CompleteCurve, CurvePoint},
    hash::{HashConfig, PREIMAGE_BYTES},
    payment::{Config as PaymentConfig, NoteFields},
    reduction::ReductionConfig,
    tree::{RecoveryPath, DEPTH, LEGACY_LEAF_DOMAIN, LEGACY_NODE_DOMAIN},
};
use crate::constants::{
    fixed_bases::{spend_auth_g::generator as spend_auth_generator, OrchardBaseFieldBases},
    OrchardCommitDomains, L_ORCHARD_BASE, L_VALUE,
};
use ff::{Field, PrimeField};
use group::{CurveAffine as _, GroupEncoding};
use halo2_gadgets::ecc::chip::FixedPoint as _;
use halo2_proofs::{
    circuit::{AssignedCell, Layouter, SimpleFloorPlanner, Value},
    plonk::{Circuit, ConstraintSystem, Error},
};
use pasta_curves::{
    arithmetic::CurveAffine as _,
    pallas::{self, Base as Fp, Scalar},
};

type Cell = AssignedCell<Fp, Fp>;
const FIELD_BYTES: usize = 32;
/// Size of an Orchard spending key.
const KEY_BYTES: usize = 32;
/// ZIP 2005 context for deriving qk from qsk.
const QK_CONTEXT: &str = "Zcash ZIP 2005 qk-derivation v1";
/// ZIP 2005 domain separator for external rivk derived from qk.
const RIVK_EXT_DOMAIN: u8 = 0x0d;
const WORD_BYTES: usize = size_of::<u64>();
const FIELD_WORDS: usize = FIELD_BYTES / WORD_BYTES;
const WORD_BITS: usize = u64::BITS as usize;
const RHO_WORD: usize = 2 * FIELD_WORDS + L_VALUE / WORD_BITS;
const PSI_WORD: usize = RHO_WORD + FIELD_WORDS;
const BASE_ENCODING_BITS: usize = FIELD_WORDS * WORD_BITS;
// The primary inputs start with the recovery root, then rk and the nullifier.
const ROOT_ROW: usize = 0;
const RK_ROW: usize = ROOT_ROW + 1;
const NULLIFIER_ROW: usize = RK_ROW + 2;
const COMMITMENT_ROW: usize = NULLIFIER_ROW + 1;

/// The key witness of the statement. It holds exactly one branch, and the
/// circuit keeps private which one.
#[derive(Clone, Copy)]
enum RecoveryAuthority {
    /// `sk`, from which `ak`, `nk` and `rivk_ext` all derive.
    Legacy([u8; KEY_BYTES]),
    /// `qsk`, with the `ak` and `nk` that `rivk_ext` binds to its `qk`.
    Quantum {
        qsk: [u8; KEY_BYTES],
        ak: pallas::Affine,
        nk: Fp,
    },
}

struct RecoveryNoteOpening {
    preimage: [Value<u8>; PREIMAGE_BYTES],
    path: Value<RecoveryPath>,
    authority: Value<RecoveryAuthority>,
    internal_scope: Value<bool>,
    alpha: Value<Scalar>,
    output: NoteFields,
    owner: Value<Fp>,
}

#[derive(Clone)]
struct Config {
    hash: HashConfig,
    reduction: ReductionConfig,
    curve: CompleteCurve,
    payment: PaymentConfig,
}

impl Config {
    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self {
        Self {
            hash: HashConfig::configure(meta),
            reduction: ReductionConfig::configure(meta),
            curve: CompleteCurve::configure(meta),
            payment: PaymentConfig::configure(meta),
        }
    }
}

impl Circuit<Fp> for RecoveryNoteOpening {
    type Config = Config;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        Self {
            preimage: [Value::unknown(); PREIMAGE_BYTES],
            path: Value::unknown(),
            authority: Value::unknown(),
            internal_scope: Value::unknown(),
            alpha: Value::unknown(),
            output: NoteFields::unknown(),
            owner: Value::unknown(),
        }
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        Config::configure(meta)
    }

    fn synthesize(
        &self,
        Config {
            hash,
            reduction,
            curve,
            payment,
        }: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        hash.load_table(&mut layouter)?;
        curve.load(&mut layouter)?;
        let (words, rcm) = hash.note_hash_limbs(
            &reduction,
            layouter.namespace(|| "ZIP 2005 note hash"),
            &self.preimage,
        )?;
        let rho = &words[RHO_WORD..PSI_WORD];
        reduction.require_base_words(layouter.namespace(|| "canonical rho"), rho)?;
        let bits = reduction.limb_bits(layouter.namespace(|| "encoded V3 note"), &words)?;
        let blinder = reduction.limb_bits(layouter.namespace(|| "derived blinder bits"), &rcm)?;
        // Sinsemilla absorbs 255 bits each of rho and psi. The PRF absorbs
        // their full canonical encodings, and both consume the same limbs.
        let message = [
            &bits[..RHO_WORD * WORD_BITS + L_ORCHARD_BASE],
            &bits[PSI_WORD * WORD_BITS..PSI_WORD * WORD_BITS + L_ORCHARD_BASE],
        ]
        .concat();
        let commitment = curve.sinsemilla_commit(
            layouter.namespace(|| "complete legacy NoteCommit"),
            OrchardCommitDomains::NoteCommit,
            &message,
            &blinder,
        )?;
        // Complete additions produce a defined point. ZIP 2005 permits the
        // identity commitment, whose extracted x-coordinate is zero.

        // BindKeys^sk derives every key component from sk. The quantum
        // branch runs it on a placeholder and discards the result.
        let spending_key = self.authority.map(|authority| match authority {
            RecoveryAuthority::Legacy(spending_key) => spending_key,
            RecoveryAuthority::Quantum { .. } => [0; KEY_BYTES],
        });
        let derived = hash.legacy_key_limbs(
            &reduction,
            layouter.namespace(|| "legacy spending authority"),
            spending_key,
        )?;
        let ask = reduction.limb_bits(layouter.namespace(|| "ask bits"), &derived.ask)?;
        let derived_ak = curve.multiply(
            layouter.namespace(|| "spending key point"),
            spend_auth_generator(),
            &ask,
        )?;

        // The quantum branch takes ak and nk as given and binds them to qk.
        let given = self.authority.map(|authority| match authority {
            RecoveryAuthority::Legacy(_) => (pallas::Affine::identity(), Fp::ZERO),
            RecoveryAuthority::Quantum { ak, nk, .. } => (ak, nk),
        });
        let given_ak = curve.point(
            layouter.namespace(|| "quantum FVK ak"),
            witness::point("given ak", given.map(|(ak, _)| ak)),
        )?;
        let given_nk = payment.load(
            layouter.namespace(|| "quantum FVK nk"),
            given.map(|(_, nk)| nk),
        )?;
        let given_nk = reduction.base_words(layouter.namespace(|| "canonical nk"), &given_nk)?;

        // One private tag selects the branch of every key component, so that
        // a witness cannot take ak, nk and rivk_ext from different branches.
        let quantum = self.authority.map(|authority| match authority {
            RecoveryAuthority::Legacy(_) => false,
            RecoveryAuthority::Quantum { .. } => true,
        });
        let branch = payment.load(
            layouter.namespace(|| "key branch"),
            quantum.map(|quantum| Fp::from(u64::from(quantum))),
        )?;
        let ak_coordinates = reduction.choose_words(
            layouter.namespace(|| "select ak"),
            &branch,
            &[derived_ak.inner().x(), derived_ak.inner().y()],
            &[given_ak.inner().x(), given_ak.inner().y()],
        )?;
        let nk_words = reduction.choose_words(
            layouter.namespace(|| "select nk"),
            &branch,
            &derived.nk,
            &given_nk,
        )?;
        let chosen_ak = quantum
            .zip(derived_ak.inner().point())
            .zip(given_ak.inner().point())
            .map(|((quantum, derived), given)| if quantum { given } else { derived });
        let ak = curve.point(layouter.namespace(|| "ak"), witness::point("ak", chosen_ak))?;
        layouter.assign_region(
            || "bind ak to its branch",
            |mut region| {
                region.constrain_equal(ak.inner().x().cell(), ak_coordinates[0].cell())?;
                region.constrain_equal(ak.inner().y().cell(), ak_coordinates[1].cell())
            },
        )?;
        reduction.require_nonzero(
            layouter.namespace(|| "nonidentity authorization key"),
            &ak.inner().y(),
        )?;
        // The statement leaves the sign of the point free, and ak is its
        // x-coordinate wherever a hash or commitment takes it.
        let ak_words =
            reduction.base_words(layouter.namespace(|| "canonical ak"), &ak.inner().x())?;

        // rk rerandomizes ak by alpha, as in the legacy Action.
        let alpha = self.alpha.map(|alpha| {
            let bytes = alpha.to_repr();
            core::array::from_fn(|i| {
                let word = &bytes[i * WORD_BYTES..(i + 1) * WORD_BYTES];
                u64::from_le_bytes(word.try_into().unwrap())
            })
        });
        let alpha = reduction.witness_words::<FIELD_WORDS>(&mut layouter, "alpha limb", alpha)?;
        let alpha = reduction.limb_bits(layouter.namespace(|| "alpha bits"), &alpha)?;
        let randomizer = curve.multiply(
            layouter.namespace(|| "spend authorization randomizer"),
            spend_auth_generator(),
            &alpha,
        )?;
        let rk = ak.add(layouter.namespace(|| "rk"), &randomizer)?;
        reduction.require_nonzero(
            layouter.namespace(|| "nonidentity randomized key"),
            &rk.inner().y(),
        )?;
        for (row, coordinate) in [rk.inner().x(), rk.inner().y()].iter().enumerate() {
            layouter.constrain_instance(coordinate.cell(), hash.instance, RK_ROW + row)?;
        }

        // In the quantum branch rivk_ext hashes ak and nk under qk, and
        // knowing the qsk behind qk is the statement of SoK^qsk.
        let qsk = self.authority.map(|authority| match authority {
            RecoveryAuthority::Legacy(_) => [0; KEY_BYTES],
            RecoveryAuthority::Quantum { qsk, .. } => qsk,
        });
        let quantum_rivk = hash.quantum_external_rivk_limbs(
            &reduction,
            layouter.namespace(|| "qsk key binding"),
            qsk,
            &ak_words,
            &nk_words,
        )?;
        let external_rivk = reduction.choose_words(
            layouter.namespace(|| "select rivk_ext"),
            &branch,
            &derived.external_rivk,
            &quantum_rivk,
        )?;
        let internal_rivk = hash.internal_rivk_limbs(
            &reduction,
            layouter.namespace(|| "internal key binding"),
            &external_rivk,
            &ak_words,
            &nk_words,
        )?;
        let scope = payment.load(
            layouter.namespace(|| "key scope"),
            self.internal_scope
                .map(|internal| Fp::from(u64::from(internal))),
        )?;
        let rivk = reduction.choose_words(
            layouter.namespace(|| "select key scope"),
            &scope,
            &external_rivk,
            &internal_rivk,
        )?;
        let ak_bits = reduction.limb_bits(layouter.namespace(|| "ak bits"), &ak_words)?;
        let nk_bits = reduction.limb_bits(layouter.namespace(|| "nk bits"), &nk_words)?;
        let message = [&ak_bits[..L_ORCHARD_BASE], &nk_bits[..L_ORCHARD_BASE]].concat();
        let rivk = reduction.limb_bits(layouter.namespace(|| "rivk bits"), &rivk)?;
        let ivk = curve
            .sinsemilla_commit(
                layouter.namespace(|| "complete CommitIvk"),
                OrchardCommitDomains::CommitIvk,
                &message,
                &rivk,
            )?
            .inner()
            .x();
        reduction.require_nonzero(layouter.namespace(|| "nonzero ivk"), &ivk)?;
        let ivk_words = reduction.base_words(layouter.namespace(|| "canonical ivk"), &ivk)?;
        let ivk_bits = reduction.limb_bits(layouter.namespace(|| "ivk bits"), &ivk_words)?;

        let gd: Value<pallas::Affine> = self.preimage
            [hash::DOMAIN_OFFSET + 1..hash::DOMAIN_OFFSET + 1 + FIELD_BYTES]
            .iter()
            .copied()
            .collect::<Value<Vec<_>>>()
            .map(|bytes| {
                pallas::Affine::from_bytes(&bytes.try_into().unwrap())
                    .unwrap_or(pallas::Affine::identity())
            });
        let gd = curve.point(
            layouter.namespace(|| "diversified base"),
            witness::point("diversified base", gd),
        )?;
        bind_point_encoding(
            &reduction,
            layouter.namespace(|| "bind gd"),
            &gd,
            &bits[..BASE_ENCODING_BITS],
        )?;
        let pkd = curve.multiply_variable(layouter.namespace(|| "[ivk] gd"), &gd, &ivk_bits)?;
        bind_point_encoding(
            &reduction,
            layouter.namespace(|| "bind pkd"),
            &pkd,
            &bits[BASE_ENCODING_BITS..2 * BASE_ENCODING_BITS],
        )?;

        let nk = reduction.base_from_words(layouter.namespace(|| "nk"), &nk_words)?;
        let rho_value = reduction.base_from_words(layouter.namespace(|| "rho"), rho)?;
        let psi = reduction.base_from_words(layouter.namespace(|| "psi"), &words[PSI_WORD..])?;
        let prf = payment.hash(
            layouter.namespace(|| "Orchard nullifier PRF"),
            [nk, rho_value.clone()],
        )?;
        let scalar = reduction.add_base(layouter.namespace(|| "nullifier scalar"), &prf, &psi)?;
        let limbs =
            reduction.base_words(layouter.namespace(|| "canonical nullifier scalar"), &scalar)?;
        let scalar_bits = reduction.limb_bits(layouter.namespace(|| "nullifier bits"), &limbs)?;
        let mask = curve.multiply(
            layouter.namespace(|| "nullifier fixed base"),
            OrchardBaseFieldBases::NullifierK.generator(),
            &scalar_bits,
        )?;
        let nullifier = commitment
            .add(layouter.namespace(|| "Orchard nullifier"), &mask)?
            .inner()
            .x();
        layouter.constrain_instance(nullifier.cell(), hash.instance, NULLIFIER_ROW)?;

        // The new note takes the nullifier of the note it replaces as its
        // uniqueness input, as an Orchard output takes the nullifier of the
        // note spent in its Action.
        let owner = payment.load(layouter.namespace(|| "new recipient"), self.owner)?;
        let (output_cm, output_amount) = payment.commitment(
            layouter.namespace(|| "new note"),
            owner,
            nullifier.clone(),
            &self.output,
        )?;
        layouter.constrain_instance(output_cm.cell(), hash.instance, COMMITMENT_ROW)?;
        let value = words[RHO_WORD - 1].clone();
        payment.balance.enforce(
            layouter.namespace(|| "recovered bundle balance"),
            &[value],
            &[output_amount],
        )?;
        payment.bind_digest(layouter.namespace(|| "transaction digest"))?;

        let domain = payment.domain(
            layouter.namespace(|| "legacy leaf domain"),
            LEGACY_LEAF_DOMAIN,
        )?;
        let mut root = payment.hash(
            layouter.namespace(|| "legacy leaf"),
            [domain, commitment.inner().x(), rho_value],
        )?;
        let path = self.path.as_ref();
        for level in 0..DEPTH {
            root = payment.merkle_parent(
                layouter.namespace(|| "legacy path"),
                LEGACY_NODE_DOMAIN + level as u64,
                root,
                path.map(|path| path.siblings[level]),
                path.map(|path| (path.position >> level) & 1 == 1),
            )?;
        }
        layouter.constrain_instance(root.cell(), hash.instance, ROOT_ROW)
    }
}

fn bind_point_encoding(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    point: &CurvePoint,
    encoded: &[Cell],
) -> Result<(), Error> {
    let x = point.inner().x();
    let y = point.inner().y();
    reduction.require_nonzero(layouter.namespace(|| "nonidentity point"), &y)?;
    let x = reduction.base_words(layouter.namespace(|| "canonical x"), &x)?;
    let y = reduction.base_words(layouter.namespace(|| "canonical y"), &y)?;
    let x = reduction.limb_bits(layouter.namespace(|| "x bits"), &x)?;
    let y = reduction.limb_bits(layouter.namespace(|| "y bits"), &y[..1])?;
    assert_eq!(encoded.len(), BASE_ENCODING_BITS);
    layouter.assign_region(
        || "bind canonical compressed point",
        |mut region| {
            for (expected, input) in x[..L_ORCHARD_BASE].iter().chain(&y[..1]).zip(encoded) {
                region.constrain_equal(expected.cell(), input.cell())?;
            }
            Ok(())
        },
    )
}

const ROW_LOG: u32 = 17;
