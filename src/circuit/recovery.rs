//! A model of the [IronwoodJoinSplit] statement, which recovers [ZIP 2005] notes.
//!
//! The statement lets a wallet move its Ironwood notes when discrete logarithms on
//! Pallas are no longer hard to find. A RedPallas signature cannot authorize a spend
//! then, so the proof itself shows knowledge of the spending key.
//!
//! One spending key authorizes both inputs. The circuit:
//!
//! - derives `ak`, `nk` and both `rivk` from `sk`, and from them the incoming viewing
//!   key of each scope ([`derive_keys`]);
//! - for each input, derives `psi` and the quantum-recoverable `rcm` from `rseed` and
//!   the fields of the note, recomputes the note commitment and the nullifier, and
//!   checks the path of the note in the rehashed commitment tree to the public anchor
//!   unless the note has no value ([`InputNote::open`]);
//! - for each output, commits to an Ironwood note that takes the nullifier of the input
//!   at the same index as its `rho` ([`OutputNote::commit`]);
//! - balances the values of the notes against the public values that enter and leave
//!   the pool, over the integers.
//!
//! # Relation to the Action circuit
//!
//! The module is laid out as the Action circuit is. This file holds the statement, as
//! `circuit.rs` does: a [`Config`], a witness that implements [`Circuit`], an
//! [`Instance`] of public inputs, and the functions above, which `synthesize` calls in
//! the order of the statement. The submodules hold what the statement is built from:
//!
//! - `blake2b`, `curve`, `reduction` and `payment` are the chips;
//! - `keys` and `note` are the `PRF^expand` derivations of ZIP 2005 over the BLAKE2b
//!   chip, and the encodings of the fields of a note;
//! - `tree` is the rehashed tree, outside the circuit;
//! - `witness` lets a test replace a value that the circuit assigns.
//!
//! The pinned fixtures are under `src/circuit_data`. The fixed bases, the Sinsemilla
//! domains and the note and key types come from the rest of the crate.
//!
//! The chips of the Action circuit do not. The statement must not rely on discrete
//! logarithms being hard to find, and it specifies complete addition for every curve
//! operation. The Sinsemilla chip adds incompletely, and so does scalar multiplication
//! for most of the scalar. `curve` builds both from the complete addition of `EccChip`,
//! and the statement builds `NoteCommit`, `CommitIvk` and the nullifier on that. A note
//! also enters as the preimage of its `rcm`, which is what `blake2b` and `reduction`
//! constrain.
//!
//! # What the model leaves open
//!
//! - It covers the keys that derive `rivk` from `sk`. The `qsk` branch of ZIP 2005 is
//!   not constrained.
//! - It witnesses `psi` and `rcm` of each output. A deployment also has to bind their
//!   ZIP 2005 derivations to the fields of the output.
//! - ZIP 2005 leaves the hash of the rehashed tree open. Poseidon stands in for it
//!   (`tree`).
//! - No constraint reads `SigHash`. The proof binds it through the transcript alone.
//!
//! The pinned proof comes from the reference prover of the PLONK-FRI backend, which
//! `halo2_proofs` provides under its `unstable-plonk-fri` feature and which proves from
//! a `MockProver`. The module is therefore compiled for tests only, with the
//! `recovery-circuit` feature. Its tests synthesize the circuit many times over, so run
//! them in release mode:
//!
//! ```sh
//! cargo test --release --features recovery-circuit circuit::recovery
//! ```
//!
//! [IronwoodJoinSplit]: https://zcash.github.io/pqzcash/statements/ironwood-joinsplit.html
//! [ZIP 2005]: https://zips.z.cash/zip-2005

use alloc::{vec, vec::Vec};

use crate::{
    constants::{
        fixed_bases::{spend_auth_g::generator as spend_auth_generator, OrchardBaseFieldBases},
        OrchardCommitDomains, L_ORCHARD_BASE,
    },
    keys::{Scope, SpendingKey},
    note::{commitment::NoteCommitTrapdoor, ExtractedNoteCommitment, Note, Nullifier},
    value::NoteValue,
};
use ff::{Field, PrimeField};
use group::Curve;
use halo2_gadgets::ecc::chip::FixedPoint as _;
use halo2_proofs::{
    circuit::{AssignedCell, Layouter, SimpleFloorPlanner, Value},
    plonk::{Circuit, ConstraintSystem, Error},
};
use pasta_curves::pallas::{self, Base as Fp, Scalar};

use self::{
    blake2b::HashConfig,
    curve::CompleteCurve,
    note::{
        base_bits, bind_point_encoding, point_bits, qr_preimage, POINT_BITS, PSI_WORD, RHO_WORD,
    },
    payment::Config as PaymentConfig,
    reduction::ReductionConfig,
    tree::{RecoveryAnchor, RecoveryPath, DEPTH, LEGACY_LEAF_DOMAIN, LEGACY_NODE_DOMAIN},
};

mod blake2b;
mod curve;
mod keys;
mod note;
mod payment;
mod reduction;
mod tree;
mod witness;

#[cfg(test)]
mod tests;

type Cell = AssignedCell<Fp, Fp>;

/// The byte length of the canonical encoding of a Pallas field element.
const FIELD_BYTES: usize = 32;
const WORD_BYTES: usize = size_of::<u64>();
const FIELD_WORDS: usize = FIELD_BYTES / WORD_BYTES;
const WORD_BITS: usize = u64::BITS as usize;

/// Number of inputs and outputs in an IronwoodJoinSplit.
const NOTES: usize = 2;
/// The byte length of an Orchard spending key.
const KEY_BYTES: usize = 32;
/// Circuit domain size for the two-lane BLAKE2b layout.
const ROW_LOG: u32 = 16;

// The public inputs, by instance column and row. `Config::configure` creates the
// columns in this order.
const INSTANCE_COLUMNS: usize = 3;

/// The column of the anchor, the nullifiers and the output commitments.
const PRIMARY_COLUMN: usize = 0;
const ROOT_ROW: usize = 0;
const NULLIFIER_ROW: usize = ROOT_ROW + 1;
const COMMITMENT_ROW: usize = NULLIFIER_ROW + NOTES;
const PRIMARY_LEN: usize = COMMITMENT_ROW + NOTES;

/// The column of `SigHash`, as little-endian words that fit a field element.
const SIGHASH_COLUMN: usize = 1;
/// The byte length of a transaction digest.
const SIGHASH_BYTES: usize = 32;
const SIGHASH_WORD_BYTES: usize = size_of::<u128>();
const SIGHASH_WORDS: usize = SIGHASH_BYTES / SIGHASH_WORD_BYTES;

/// The column of the public values that enter and leave the pool.
const BALANCE_COLUMN: usize = 2;
const PUBLIC_IN_ROW: usize = 0;
const PUBLIC_OUT_ROW: usize = PUBLIC_IN_ROW + 1;
const PUBLIC_VALUES: usize = PUBLIC_OUT_ROW + 1;

/// The radix-2^64 limbs of the canonical encoding of a field element, least
/// significant first.
fn le_words(repr: [u8; FIELD_BYTES]) -> [u64; FIELD_WORDS] {
    let words = repr.as_chunks::<WORD_BYTES>().0;
    core::array::from_fn(|index| u64::from_le_bytes(words[index]))
}

/// Configuration of the IronwoodJoinSplit circuit.
#[derive(Clone)]
struct Config {
    hashes: [HashConfig; NOTES],
    reduction: ReductionConfig,
    curve: CompleteCurve,
    payment: PaymentConfig,
}

impl Config {
    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self {
        let first_hash = HashConfig::configure(meta);
        let second_hash = first_hash.second_lane(meta);
        Self {
            hashes: [first_hash, second_hash],
            reduction: ReductionConfig::configure(meta),
            curve: CompleteCurve::configure(meta),
            payment: PaymentConfig::configure(meta),
        }
    }
}

/// The private inputs for one input of the join-split.
struct InputNote {
    /// The note to recover, with its `rseed`.
    note: Value<Note>,
    /// The path from the leaf of the note to the anchor of the rehashed tree.
    path: Value<RecoveryPath>,
    /// The scope of the incoming viewing key that the address of the note is under.
    scope: Value<Scope>,
}

/// The private inputs for one output of the join-split.
struct OutputNote {
    g_d: Value<pallas::Affine>,
    pk_d: Value<pallas::Affine>,
    value: Value<NoteValue>,
    psi: Value<Fp>,
    rcm: Value<NoteCommitTrapdoor>,
}

/// The IronwoodJoinSplit circuit, with its private inputs.
struct IronwoodJoinSplit {
    /// The spending key that every input is under.
    sk: Value<SpendingKey>,
    inputs: [InputNote; NOTES],
    outputs: [OutputNote; NOTES],
}

/// Derive `nk` and the incoming viewing key of each scope from the spending key that
/// the inputs share.
fn derive_keys(
    config: &Config,
    mut layouter: impl Layouter<Fp>,
    sk: Value<[u8; KEY_BYTES]>,
) -> Result<(Cell, [Cell; 2]), Error> {
    let Config {
        hashes: [hash, randomness_hash],
        reduction,
        curve,
        ..
    } = config;

    // Spend authority. `ask`, `nk` and the external `rivk` are `PRF^expand` outputs of
    // `sk`, `ak` is the x-coordinate of `[ask] SpendAuthG`, and the internal `rivk`
    // derives from the external one with `ak` and `nk`.
    let keys = hash.legacy_key_limbs(
        randomness_hash,
        reduction,
        layouter.namespace(|| "legacy key PRFs"),
        sk,
    )?;
    let ask = reduction.limb_bits(layouter.namespace(|| "ask bits"), &keys.ask)?;
    let ak = curve.multiply(layouter.namespace(|| "ak"), spend_auth_generator(), &ask)?;
    let ak = reduction.base_words(layouter.namespace(|| "canonical ak"), &ak.inner().x())?;
    let nk = reduction.base_from_words(layouter.namespace(|| "nk"), &keys.nk)?;
    let internal_rivk = randomness_hash.internal_rivk_limbs(
        reduction,
        layouter.namespace(|| "internal rivk"),
        &keys.external_rivk,
        &ak,
        &keys.nk,
    )?;

    // `ivk = Commit^ivk_rivk(ak, nk)` for each scope, and neither may be zero. The two
    // commitments share the Sinsemilla hash of `ak` and `nk`.
    let ak_bits = reduction.limb_bits(layouter.namespace(|| "ak bits"), &ak)?;
    let nk_bits = reduction.limb_bits(layouter.namespace(|| "nk bits"), &keys.nk)?;
    let message = [&ak_bits[..L_ORCHARD_BASE], &nk_bits[..L_ORCHARD_BASE]].concat();
    let domain = OrchardCommitDomains::CommitIvk;
    let ivk_hash =
        curve.sinsemilla_hash(layouter.namespace(|| "shared IVK hash"), &domain, &message)?;

    let mut derive_ivk = |scope: &'static str, rivk: &[Cell]| {
        let mut layouter = layouter.namespace(|| scope);
        let bits = reduction.limb_bits(layouter.namespace(|| "rivk bits"), rivk)?;
        let ivk = curve
            .blind_sinsemilla(
                layouter.namespace(|| "CommitIvk"),
                &domain,
                &ivk_hash,
                &bits,
            )?
            .inner()
            .x();
        reduction.require_nonzero(layouter.namespace(|| "nonzero ivk"), &ivk)?;
        Ok::<_, Error>(ivk)
    };
    let external = derive_ivk("external ivk", &keys.external_rivk)?;
    let internal = derive_ivk("internal ivk", &internal_rivk)?;
    Ok((nk, [external, internal]))
}

impl InputNote {
    /// Open the note under one of the shared incoming viewing keys, and return its
    /// nullifier and its value.
    fn open(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        nk: &Cell,
        ivks: &[Cell; 2],
        hash: &HashConfig,
    ) -> Result<(Cell, Cell), Error> {
        let Config {
            reduction,
            curve,
            payment,
            ..
        } = config;

        // Old note commitment integrity, with `psi` and `rcm` derived from `rseed`.
        let preimage = self.note.as_ref().map(qr_preimage).transpose_array();
        let (words, rcm) = hash.note_hash_limbs(
            reduction,
            layouter.namespace(|| "ZIP 2005 note hash"),
            &preimage,
        )?;
        let rho_words = &words[RHO_WORD..PSI_WORD];
        reduction.require_base_words(layouter.namespace(|| "canonical rho"), rho_words)?;
        let bits = reduction.limb_bits(layouter.namespace(|| "encoded V3 note"), &words)?;
        let blinder = reduction.limb_bits(layouter.namespace(|| "derived blinder bits"), &rcm)?;
        // The PRF absorbs the full canonical encodings of rho and psi.
        // Sinsemilla absorbs only the low 255 bits of the same cells.
        let message = [
            &bits[..RHO_WORD * WORD_BITS + L_ORCHARD_BASE],
            &bits[PSI_WORD * WORD_BITS..PSI_WORD * WORD_BITS + L_ORCHARD_BASE],
        ]
        .concat();
        let commitment = curve.sinsemilla_commit(
            layouter.namespace(|| "legacy NoteCommit"),
            OrchardCommitDomains::NoteCommit,
            &message,
            &blinder,
        )?;

        // Diversified address integrity, under the incoming viewing key of the scope
        // that the input selects.
        let scope = payment.load(
            layouter.namespace(|| "input key scope"),
            self.scope
                .map(|scope| Fp::from(u64::from(scope == Scope::Internal))),
        )?;
        let ivk = reduction.choose_words(
            layouter.namespace(|| "select input ivk"),
            &scope,
            &ivks[..1],
            &ivks[1..],
        )?;
        let ivk_bits = base_bits(reduction, layouter.namespace(|| "ivk bits"), &ivk[0])?;
        let g_d = self
            .note
            .as_ref()
            .map(|note| note.recipient().g_d().to_affine());
        let g_d = curve.point(
            layouter.namespace(|| "diversified base"),
            witness::point("diversified base", g_d),
        )?;
        reduction.require_nonzero(layouter.namespace(|| "nonidentity gd"), &g_d.inner().y())?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind gd"),
            &g_d,
            &bits[..POINT_BITS],
        )?;
        let pk_d = curve.multiply_variable(layouter.namespace(|| "[ivk] gd"), &g_d, &ivk_bits)?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind pkd"),
            &pk_d,
            &bits[POINT_BITS..2 * POINT_BITS],
        )?;

        // Nullifier integrity.
        let rho = reduction.base_from_words(layouter.namespace(|| "rho"), rho_words)?;
        let psi = reduction.base_from_words(layouter.namespace(|| "psi"), &words[PSI_WORD..])?;
        let prf = payment.hash(
            layouter.namespace(|| "Orchard nullifier PRF"),
            [nk.clone(), rho.clone()],
        )?;
        let scalar = reduction.add_base(layouter.namespace(|| "nullifier scalar"), &prf, &psi)?;
        let scalar_bits = base_bits(reduction, layouter.namespace(|| "nullifier bits"), &scalar)?;
        let mask = curve.multiply(
            layouter.namespace(|| "nullifier fixed base"),
            OrchardBaseFieldBases::NullifierK.generator(),
            &scalar_bits,
        )?;
        let nullifier = commitment
            .add(layouter.namespace(|| "Orchard nullifier"), &mask)?
            .inner()
            .x();

        // Merkle path validity. The circuit computes the root of the rehashed tree from
        // the leaf of the note and its path, and requires it to be the public anchor
        // unless the note has no value.
        let domain = payment.domain(
            layouter.namespace(|| "legacy leaf domain"),
            LEGACY_LEAF_DOMAIN,
        )?;
        let mut root = payment.hash(
            layouter.namespace(|| "legacy leaf"),
            [domain, commitment.inner().x(), rho],
        )?;
        for level in 0..DEPTH {
            root = payment.merkle_parent(
                layouter.namespace(|| "legacy path"),
                LEGACY_NODE_DOMAIN + level as u64,
                root,
                self.path.as_ref().map(|path| path.siblings[level]),
                self.path
                    .as_ref()
                    .map(|path| (path.position >> level) & 1 == 1),
            )?;
        }
        let value = words[RHO_WORD - 1].clone();
        payment.require_membership(
            layouter.namespace(|| "real input membership"),
            &value,
            &root,
            (hash.instance, ROOT_ROW),
        )?;
        Ok((nullifier, value))
    }
}

impl OutputNote {
    /// Commit to the note with the given `rho`, and return its extracted commitment
    /// and its value.
    fn commit(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        rho: &Cell,
    ) -> Result<(Cell, Cell), Error> {
        let Config {
            reduction,
            curve,
            payment,
            ..
        } = config;
        let g_d = curve.point(layouter.namespace(|| "output gd"), self.g_d)?;
        reduction.require_nonzero(layouter.namespace(|| "nonidentity gd"), &g_d.inner().y())?;
        let pk_d = curve.point(layouter.namespace(|| "output pkd"), self.pk_d)?;
        let value = payment.load(
            layouter.namespace(|| "output value"),
            self.value.map(|value| Fp::from(value.inner())),
        )?;
        let psi = payment.load(layouter.namespace(|| "output psi"), self.psi)?;

        let mut message = point_bits(reduction, layouter.namespace(|| "encode gd"), &g_d)?;
        message.extend(point_bits(
            reduction,
            layouter.namespace(|| "encode pkd"),
            &pk_d,
        )?);
        message.extend(reduction.limb_bits(
            layouter.namespace(|| "encode output value"),
            core::slice::from_ref(&value),
        )?);
        message.extend(base_bits(
            reduction,
            layouter.namespace(|| "encode output rho"),
            rho,
        )?);
        message.extend(base_bits(
            reduction,
            layouter.namespace(|| "encode output psi"),
            &psi,
        )?);

        // The model witnesses psi and rcm. Post-break deployment also
        // requires their V3 derivations to be bound to the output fields.
        let rcm = reduction.witness_words::<FIELD_WORDS>(
            &mut layouter,
            "output blinder limb",
            self.rcm.as_ref().map(|rcm| le_words(rcm.inner().to_repr())),
        )?;
        let blinder = reduction.limb_bits(layouter.namespace(|| "output blinder bits"), &rcm)?;
        let cmx = curve
            .sinsemilla_commit(
                layouter.namespace(|| "output NoteCommit"),
                OrchardCommitDomains::NoteCommit,
                &message,
                &blinder,
            )?
            .inner()
            .x();
        Ok((cmx, value))
    }
}

impl Circuit<Fp> for IronwoodJoinSplit {
    type Config = Config;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        Self {
            sk: Value::unknown(),
            inputs: core::array::from_fn(|_| InputNote {
                note: Value::unknown(),
                path: Value::unknown(),
                scope: Value::unknown(),
            }),
            outputs: core::array::from_fn(|_| OutputNote {
                g_d: Value::unknown(),
                pk_d: Value::unknown(),
                value: Value::unknown(),
                psi: Value::unknown(),
                rcm: Value::unknown(),
            }),
        }
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        Config::configure(meta)
    }

    fn synthesize(
        &self,
        config: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        config.hashes[0].load_table(&mut layouter)?;
        config.curve.load(&mut layouter)?;
        let instance = config.hashes[0].instance;
        let sk = self.sk.as_ref().map(|sk| *sk.to_bytes());
        let (nk, ivks) = derive_keys(&config, layouter.namespace(|| "shared keys"), sk)?;

        let mut inputs = Vec::with_capacity(NOTES);
        let mut outputs = Vec::with_capacity(NOTES);
        for (index, (input, output)) in self.inputs.iter().zip(&self.outputs).enumerate() {
            let (nullifier, value) = input.open(
                &config,
                layouter.namespace(|| format!("input {index}")),
                &nk,
                &ivks,
                &config.hashes[index],
            )?;
            layouter.constrain_instance(nullifier.cell(), instance, NULLIFIER_ROW + index)?;
            inputs.push(value);

            let (commitment, value) = output.commit(
                &config,
                layouter.namespace(|| format!("output {index}")),
                &nullifier,
            )?;
            layouter.constrain_instance(commitment.cell(), instance, COMMITMENT_ROW + index)?;
            outputs.push(value);
        }

        config.payment.balance.enforce(
            layouter.namespace(|| "value balance"),
            &inputs,
            &outputs,
        )?;
        config
            .payment
            .bind_digest(layouter.namespace(|| "transaction digest"))
    }
}

/// Public inputs to the IronwoodJoinSplit circuit.
struct Instance {
    /// The anchor of the rehashed commitment tree.
    anchor: RecoveryAnchor,
    /// The nullifier of each input.
    nullifiers: [Nullifier; NOTES],
    /// The extracted commitment of each output.
    commitments: [ExtractedNoteCommitment; NOTES],
    /// The transaction digest that the proof is made over.
    sighash: [u8; SIGHASH_BYTES],
    /// The public value that enters the pool.
    value_in: NoteValue,
    /// The public value that leaves the pool.
    value_out: NoteValue,
}

impl Instance {
    fn to_halo2_instance(&self) -> Vec<Vec<Fp>> {
        let mut primary = vec![Fp::ZERO; PRIMARY_LEN];
        primary[ROOT_ROW] = self.anchor.root;
        primary[NULLIFIER_ROW..COMMITMENT_ROW]
            .copy_from_slice(&self.nullifiers.map(|nf| nf.inner()));
        primary[COMMITMENT_ROW..].copy_from_slice(&self.commitments.map(|cmx| cmx.inner()));

        let sighash = self
            .sighash
            .as_chunks::<SIGHASH_WORD_BYTES>()
            .0
            .iter()
            .map(|word| Fp::from_u128(u128::from_le_bytes(*word)))
            .collect();

        let mut values = vec![Fp::ZERO; PUBLIC_VALUES];
        values[PUBLIC_IN_ROW] = Fp::from(self.value_in.inner());
        values[PUBLIC_OUT_ROW] = Fp::from(self.value_out.inner());

        let mut instance = vec![Vec::new(); INSTANCE_COLUMNS];
        instance[PRIMARY_COLUMN] = primary;
        instance[SIGHASH_COLUMN] = sighash;
        instance[BALANCE_COLUMN] = values;
        instance
    }
}
