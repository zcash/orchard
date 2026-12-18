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
//! - for each output, derives `psi` and `rcm` from its `rseed` and note fields and
//!   commits to the resulting Ironwood note. Its `rho` is the nullifier of the input
//!   at the same index ([`OutputNote::commit`]);
//! - exposes the signed sum of input note values minus output note values, over
//!   the integers.
//!
//! # Relation to the Action circuit
//!
//! The module is laid out as the Action circuit is. This file holds the statement, as
//! `circuit.rs` does: a [`Config`], a witness that implements [`Circuit`], an
//! [`Instance`] of public inputs, and the functions above, which `synthesize` calls in
//! the order of the statement. [`Config`] owns the columns of the public inputs and of
//! the constants, and the advice columns that its chips share. The submodules hold what
//! the statement is built from:
//!
//! - `payment` holds the gates of membership in the rehashed tree and of the balance;
//! - `prf_expand` is `PRF^expand` over the BLAKE2b chip, and `keys` and `note` lay out
//!   the ZIP 2005 derivations on it and encode the fields of a note;
//! - `tree` is the rehashed tree, outside the circuit.
//!
//! The pinned fixtures are under `src/circuit_data`. The fixed bases, the Sinsemilla
//! domains, the note and key types, `AddChip` and `assign_free_advice` come from the
//! rest of the crate.
//!
//! The generic chips come from `halo2_gadgets`: BLAKE2b, the reduction of 512-bit
//! integers to field elements, and the curve arithmetic. The statement must not rely
//! on discrete logarithms being hard to find, so each incomplete addition needs an
//! argument that it cannot reach an exceptional case:
//!
//! - Each step of `SinsemillaHashToPoint` requires distinct x-coordinates in
//!   both incomplete additions. A hash that is undefined has no witness.
//! - A fixed-base multiplication adds offset multiples, which cannot be exceptional,
//!   in each window but the last, which adds completely.
//! - `[ivk] g_d` uses the variable-base multiplication of the Action circuit, whose
//!   incomplete additions the range of the scalar keeps from exceptional cases.
//! - Every other addition is complete. In particular, [SinsemillaCommit] adds
//!   `[r] R` to the hash by the group law, as in native Orchard. This covers
//!   doubling and cancellation without a discrete-log assumption. The
//!   [JoinSplit cost model] assumes a distinct-x check here too, which would
//!   exclude these defined commitments.
//!
//! A note also enters as the preimage of its `rcm`, which the BLAKE2b and reduction
//! chips constrain. The Hinoki proof checks BLAKE2b in the same binary trace as
//! membership. The Pallas layout is also available for comparison and constraint tests.
//! The chips assign through `halo2_gadgets::utilities::rigidity`, so that a test can
//! replace one assigned value and check that the proof rejects it.
//!
//! # What the model leaves open
//!
//! - It covers the keys that derive `rivk` from `sk`. The `qsk` branch of ZIP 2005 is
//!   not constrained.
//! - ZIP 2005 leaves the hash of the rehashed tree open. This model uses BLAKE3.
//! - The proof binds `SigHash` through the transcript. A transaction validator
//!   must supply the expected digest and check that the anchor is accepted.
//! - The circuit permits the same note in both slots. `RecoveryKey` rejects
//!   equal public nullifiers before proving, decoding or verifying, which also
//!   keeps the two output `rho` values distinct. A transaction validator must
//!   check for repeats across the entire transaction and against spent nullifiers.
//!
//! The pinned proof uses Hinoki, enabled by `halo2_proofs/unstable-hinoki`.
//! Every proof, in the tests and in the benchmark, uses one profile: compact
//! masking for zero knowledge, the hash columns outside the arithmetic
//! opening, and the masked fp64 bridge.
//! The Pallas circuit binds the leaf data to the note and exposes it to the
//! backend, which proves both BLAKE3 paths against the public anchor. Key
//! generation rejects a binary circuit that leaves a leaf or root cell unbound.
//! The module is compiled only with the experimental
//! `recovery-circuit` feature. Its tests synthesize the circuit many times over, so run
//! them in release mode:
//!
//! ```sh
//! cargo test --release --features recovery-circuit circuit::recovery
//! ```
//!
//! [IronwoodJoinSplit]: https://zcash.github.io/pqzcash/interim-pq-protocol/shielded/ironwood-joinsplit.html
//! [JoinSplit cost model]: https://zcash.github.io/pqzcash/interim-pq-protocol/shielded/ironwood-joinsplit.html#elliptic-curve-operations
//! [SinsemillaCommit]: https://zips.z.cash/protocol/protocol.pdf#concretesinsemillacommit
//! [ZIP 2005]: https://zips.z.cash/zip-2005

use alloc::{vec, vec::Vec};

use crate::{
    constants::{fixed_bases::OrchardBaseFieldBases, OrchardCommitDomains, L_ORCHARD_BASE},
    keys::{Scope, SpendingKey},
    note::{ExtractedNoteCommitment, Note, Nullifier, RandomSeed, Rho, PRF_EXPAND_PERSONALIZATION},
    value::{NoteValue, Sign, ValueSum},
};
use ff::{Field, PrimeField};
use halo2_gadgets::{
    blake2b::Blake2bConfig,
    ecc::chip::{CompleteCurveConfig, FixedPoint as _},
    sinsemilla::{CommitDomains, HashDomains},
    utilities::{
        reduction::{CheckedWord, ReductionConfig},
        rigidity::{self, Witness},
    },
};
use halo2_proofs::{
    circuit::{AssignedCell, Layouter, SimpleFloorPlanner, Value},
    plonk::{
        Advice, Circuit, Column, ConstraintSystem, Error, Instance as InstanceColumn, Selector,
    },
    poly::Rotation,
};
use pasta_curves::pallas::{self, Base as Fp, Scalar};

use self::{
    keys::{internal_rivk_limbs, legacy_key_limbs, spend_validating_key_x},
    note::{
        base_bits, bind_point_encoding, note_commit, note_hash_limbs, qr_preimage,
        qr_preimage_from_parts, POINT_BITS, PSI_WORD, RHO_WORD, VALUE_WORD,
    },
    payment::Config as PaymentConfig,
    tree::{RecoveryAnchor, RecoveryPath, ROOT_LIMBS},
};
use super::gadget::{
    add_chip::{AddChip, AddConfig},
    assign_free_advice, AddInstruction,
};

mod keys;
mod note;
mod payment;
mod prf_expand;
mod proof;
mod testing;
mod tree;

pub use testing::RecoveryBenchmarkFixture;
#[cfg(all(test, feature = "recovery-fingerprint"))]
mod fingerprint;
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
/// Circuit domain size for the BLAKE2b layout with one lane per note.
const ROW_LOG: u32 = 16;

// The public inputs, by instance column and row. `Config::configure` creates the
// columns in this order.
const INSTANCE_COLUMNS: usize = 3;

/// The column of the anchor, the nullifiers and the output commitments.
const PRIMARY_COLUMN: usize = 0;
/// The low and high little-endian 128-bit anchor limbs start at this row.
const ROOT_ROW: usize = 0;
const NULLIFIER_ROW: usize = ROOT_ROW + ROOT_LIMBS;
const COMMITMENT_ROW: usize = NULLIFIER_ROW + NOTES;
const PRIMARY_LEN: usize = COMMITMENT_ROW + NOTES;

/// The column of `SigHash`, as little-endian words that fit a field element.
const SIGHASH_COLUMN: usize = 1;
/// The byte length of a transaction digest.
const SIGHASH_BYTES: usize = 32;
const SIGHASH_WORD_BYTES: usize = size_of::<u128>();
const SIGHASH_WORDS: usize = SIGHASH_BYTES / SIGHASH_WORD_BYTES;

/// The column and row of the signed net value leaving the pool.
const BALANCE_COLUMN: usize = 2;
const BALANCE_ROW: usize = 0;

/// The initial point and the blinding base of an Orchard Sinsemilla commitment domain.
fn commit_bases(domain: OrchardCommitDomains) -> (pallas::Affine, pallas::Affine) {
    (domain.hash_domain().Q(), domain.r().generator())
}

/// Region containing exactly the computed root's low and high 128-bit limbs.
/// The binary membership circuit binds these advice cells to its hash output.
const ROOT_REGION: &str = "BLAKE3 recovery root";

/// Configuration of the IronwoodJoinSplit circuit.
#[derive(Clone)]
struct Config {
    primary: Column<InstanceColumn>,
    advices: [Column<Advice>; sinsemilla::K],
    /// The leaf and root cells of both paths, which only the binary circuit constrains.
    membership: Column<Advice>,
    input_hashes: [Blake2bConfig; NOTES],
    output_hashes: [Blake2bConfig; NOTES],
    reduction: ReductionConfig,
    curve: CompleteCurveConfig,
    add_config: AddConfig,
    payment: PaymentConfig,
    root: RootConfig,
}

impl Config {
    fn configure<const BINARY_BLAKE2B: bool>(meta: &mut ConstraintSystem<Fp>) -> Self {
        // Instance columns used for public inputs, in the order of `PRIMARY_COLUMN`,
        // `SIGHASH_COLUMN` and `BALANCE_COLUMN`.
        let primary = meta.instance_column();
        meta.enable_equality(primary);
        // No constraint reads `SigHash`: the verifier binds it to the proof through the
        // transcript.
        let sighash = meta.instance_column();
        meta.enable_equality(sighash);
        let balance = meta.instance_column();

        // The constants of every chip.
        let constants = meta.fixed_column();
        meta.enable_constant(constants);

        // Advice columns that the curve chip, field addition and free witnesses share,
        // as in the Action circuit. The curve chip packs a Sinsemilla symbol into one
        // column per bit.
        let advices = core::array::from_fn(|_| meta.advice_column());
        for advice in advices {
            meta.enable_equality(advice);
        }

        // No gate hashes a leaf or computes a root. Key generation fails unless
        // the binary circuit binds every cell of this column.
        let membership = meta.advice_column();
        meta.enable_equality(membership);
        meta.require_binary_binding(membership);

        let root = RootConfig::configure(
            meta,
            primary,
            membership,
            [advices[0], advices[1], advices[2]],
        );

        let first_hash = Blake2bConfig::configure(meta);
        let first_hash = if BINARY_BLAKE2B {
            first_hash.with_binary_capture(meta, PRF_EXPAND_PERSONALIZATION)
        } else {
            first_hash
        };
        let second_hash = first_hash.second_lane(meta);
        // The input lanes also run the shared key derivations. Each output
        // has its own lane for the three additional BLAKE2b compressions.
        let output_hashes = core::array::from_fn(|_| first_hash.second_lane(meta));
        Self {
            primary,
            advices,
            membership,
            input_hashes: [first_hash, second_hash],
            output_hashes,
            reduction: ReductionConfig::configure(meta),
            curve: CompleteCurveConfig::configure(meta, advices),
            add_config: AddChip::configure(meta, advices[7], advices[8], advices[6]),
            payment: PaymentConfig::configure(meta, balance, membership),
            root,
        }
    }

    fn add_chip(&self) -> AddChip {
        AddChip::construct(self.add_config.clone())
    }
}

/// Conditional equality between a binary path's root and the public anchor.
#[derive(Clone)]
struct RootConfig {
    primary: Column<InstanceColumn>,
    /// Holds each computed root, in the column that requires binary bindings.
    computed: Column<Advice>,
    value: Column<Advice>,
    root: Column<Advice>,
    anchor: Column<Advice>,
    equality: Selector,
}

impl RootConfig {
    fn configure(
        meta: &mut ConstraintSystem<Fp>,
        primary: Column<InstanceColumn>,
        computed: Column<Advice>,
        [value, root, anchor]: [Column<Advice>; 3],
    ) -> Self {
        let equality = meta.selector();
        meta.create_gate("nonzero input root equals anchor", |meta| {
            let enabled = meta.query_selector(equality);
            let value = meta.query_advice(value, Rotation::cur());
            let root = meta.query_advice(root, Rotation::cur());
            let anchor = meta.query_advice(anchor, Rotation::cur());
            [enabled * value * (root - anchor)]
        });
        Self {
            primary,
            computed,
            value,
            root,
            anchor,
            equality,
        }
    }

    /// Bind both computed root limbs to the public anchor for a nonzero input.
    /// A zero-value input still computes a root, but need not belong to this tree.
    fn bind(
        &self,
        mut layouter: impl Layouter<Fp>,
        path: Option<&RecoveryPath>,
        value: &Cell,
    ) -> Result<(), Error> {
        let root = path
            .map(|path| {
                Value::known(
                    RecoveryAnchor {
                        root: path.native_root(),
                    }
                    .limbs(),
                )
            })
            .unwrap_or_else(Value::unknown)
            .transpose_array();
        let root: [Cell; ROOT_LIMBS] = layouter.assign_region(
            || ROOT_REGION,
            |mut region| {
                root.iter()
                    .enumerate()
                    .map(|(limb, value)| {
                        region.witness(|| "computed root limb", self.computed, limb, || *value)
                    })
                    .collect::<Result<Vec<_>, _>>()
                    .map(|cells| cells.try_into().expect("both root limbs"))
            },
        )?;
        layouter.assign_region(
            || "bind nonzero input root to anchor",
            |mut region| {
                for (limb, root) in root.iter().enumerate() {
                    self.equality.enable(&mut region, limb)?;
                    value.copy_advice(|| "note value", &mut region, self.value, limb)?;
                    root.copy_advice(|| "computed root limb", &mut region, self.root, limb)?;
                    region.assign_advice_from_instance(
                        || "public anchor limb",
                        self.primary,
                        ROOT_ROW + limb,
                        self.anchor,
                        limb,
                    )?;
                }
                Ok(())
            },
        )
    }
}

/// The private inputs for one input of the join-split.
struct InputNote {
    /// The note to recover, with its `rseed`.
    note: Value<Note>,
    /// The diversified base of the address of the note. It is witnessed apart from
    /// the note, and the circuit binds it to the encoding that the note commits to.
    g_d: Value<pallas::Affine>,
    /// The path from the leaf of the note to the anchor of the rehashed tree.
    path: Option<RecoveryPath>,
    /// The scope of the incoming viewing key that the address of the note is under.
    scope: Value<Scope>,
}

/// The private inputs for one output of the join-split.
struct OutputNote {
    g_d: Value<pallas::Affine>,
    pk_d: Value<pallas::Affine>,
    value: Value<NoteValue>,
    /// The `rho` of the note. It is witnessed apart from the nullifiers, and the
    /// circuit binds it to the nullifier of the input at the same index.
    rho: Value<Rho>,
    rseed: Value<RandomSeed>,
}

/// The IronwoodJoinSplit circuit, with its private inputs.
struct IronwoodJoinSplit<const BINARY_BLAKE2B: bool = false> {
    /// The spending key that every input is under.
    sk: Value<SpendingKey>,
    inputs: [InputNote; NOTES],
    outputs: [OutputNote; NOTES],
}

impl IronwoodJoinSplit {
    fn with_blake2b<const BINARY_BLAKE2B: bool>(self) -> IronwoodJoinSplit<BINARY_BLAKE2B> {
        IronwoodJoinSplit {
            sk: self.sk,
            inputs: self.inputs,
            outputs: self.outputs,
        }
    }
}

/// Derive `nk` and the incoming viewing key of each scope from the spending key that
/// the inputs share.
fn derive_keys(
    config: &Config,
    mut layouter: impl Layouter<Fp>,
    sk: Value<[u8; KEY_BYTES]>,
) -> Result<(Cell, [Cell; 2]), Error> {
    let Config {
        input_hashes: [hash, randomness_hash],
        reduction,
        curve,
        ..
    } = config;

    // Spend authority. `ask`, `nk` and the external `rivk` are `PRF^expand` outputs of
    // `sk`, `ak` is the x-coordinate of `[ask] SpendAuthG`, and the internal `rivk`
    // derives from the external one with `ak` and `nk`.
    let keys = legacy_key_limbs(
        hash,
        randomness_hash,
        reduction,
        layouter.namespace(|| "legacy key PRFs"),
        sk,
    )?;
    let ak = spend_validating_key_x(curve, reduction, &mut layouter, &keys.ask)?;
    let ak = reduction.base_words(layouter.namespace(|| "canonical ak"), &ak)?;
    let nk = reduction.base_from_words(layouter.namespace(|| "nk"), &keys.nk)?;
    let internal_rivk = internal_rivk_limbs(
        randomness_hash,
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
    let (q, r) = commit_bases(OrchardCommitDomains::CommitIvk);
    let ivk_hash = curve.sinsemilla_hash(layouter.namespace(|| "shared IVK hash"), q, &message)?;

    let mut derive_ivk = |scope: &'static str, rivk: &[CheckedWord]| {
        let mut layouter = layouter.namespace(|| scope);
        let bits = reduction.limb_bits(layouter.namespace(|| "rivk bits"), rivk)?;
        let ivk = curve
            .blind(layouter.namespace(|| "CommitIvk"), &ivk_hash, r, &bits)?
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
        hash: &Blake2bConfig,
    ) -> Result<(Cell, Cell), Error> {
        let Config {
            reduction,
            curve,
            payment,
            ..
        } = config;

        // Old note commitment integrity, with `psi` and `rcm` derived from `rseed`.
        let preimage = self.note.as_ref().map(qr_preimage).transpose_array();
        let (words, psi_words, rcm) = note_hash_limbs(
            hash,
            reduction,
            layouter.namespace(|| "ZIP 2005 note hash"),
            &preimage,
        )?;
        let rho_words = reduction.require_base_words(
            layouter.namespace(|| "canonical rho"),
            &words[RHO_WORD..PSI_WORD],
        )?;
        let (commitment, bits) = note_commit(
            curve,
            reduction,
            layouter.namespace(|| "legacy note commitment"),
            &words,
            &rcm,
        )?;

        // Diversified address integrity, under the incoming viewing key of the scope
        // that the input selects.
        let scope = assign_free_advice(
            layouter.namespace(|| "input key scope"),
            config.advices[0],
            self.scope
                .map(|scope| Fp::from(u64::from(scope == Scope::Internal))),
        )?;
        let [external, internal] = ivks;
        let ivk = payment.mux(
            layouter.namespace(|| "select input ivk"),
            &scope,
            external,
            internal,
        )?;
        let g_d = curve.nonidentity_point(
            layouter.namespace(|| "diversified base"),
            rigidity::point("diversified base", self.g_d),
        )?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind gd"),
            &g_d.clone().into(),
            &bits[..POINT_BITS],
        )?;
        let pk_d =
            curve.multiply_variable_base_field(layouter.namespace(|| "[ivk] gd"), &g_d, &ivk)?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind pkd"),
            &pk_d,
            &bits[POINT_BITS..2 * POINT_BITS],
        )?;

        // Nullifier integrity.
        let rho = reduction.base_from_words(layouter.namespace(|| "rho"), &rho_words)?;
        let psi = reduction.base_from_words(layouter.namespace(|| "psi"), &psi_words)?;
        let prf = payment.hash(
            layouter.namespace(|| "Orchard nullifier PRF"),
            [nk.clone(), rho.clone()],
        )?;
        let scalar =
            config
                .add_chip()
                .add(layouter.namespace(|| "nullifier scalar"), &prf, &psi)?;
        let scalar_bits = base_bits(reduction, layouter.namespace(|| "nullifier bits"), &scalar)?;
        let mask = curve.multiply(
            layouter.namespace(|| "nullifier fixed base"),
            OrchardBaseFieldBases::NullifierK.generator(),
            &scalar_bits,
        )?;
        let nullifier = curve
            .add(
                layouter.namespace(|| "Orchard nullifier"),
                &commitment,
                &mask,
            )?
            .x();

        // Hinoki's binary trace checks the path for each nonzero input.
        let value = (*words[VALUE_WORD]).clone();
        payment.bind_recovery_leaf(
            layouter.namespace(|| "recovery leaf"),
            &commitment.x(),
            &rho,
        )?;
        config.root.bind(
            layouter.namespace(|| "recovery root"),
            self.path.as_ref(),
            &value,
        )?;
        Ok((nullifier, value))
    }
}

impl OutputNote {
    /// Commit to the note, with its `rho` bound to `nullifier`, the nullifier of the
    /// input at the same index. Return its extracted commitment and its value.
    fn commit(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        nullifier: &Cell,
        hash: &Blake2bConfig,
    ) -> Result<(Cell, Cell), Error> {
        let Config {
            reduction, curve, ..
        } = config;

        let address = self.g_d.zip(self.pk_d);
        let randomness = self.rseed.as_ref().zip(self.rho);
        let preimage = address
            .zip(self.value)
            .zip(randomness)
            .map(|(((g_d, pk_d), value), (rseed, rho))| {
                qr_preimage_from_parts(rseed, g_d, pk_d, value, rho)
            })
            .transpose_array();
        let (words, _, rcm) = note_hash_limbs(
            hash,
            reduction,
            layouter.namespace(|| "ZIP 2005 output note hash"),
            &preimage,
        )?;

        // Bind the canonical rho absorbed by both PRFs to the corresponding input nullifier.
        let rho_words = reduction.require_base_words(
            layouter.namespace(|| "canonical output rho"),
            &words[RHO_WORD..PSI_WORD],
        )?;
        let note_rho =
            reduction.base_from_words(layouter.namespace(|| "output rho"), &rho_words)?;
        layouter.assign_region(
            || "bind output rho to input nullifier",
            |mut region| region.constrain_equal(note_rho.cell(), nullifier.cell()),
        )?;

        let (commitment, bits) = note_commit(
            curve,
            reduction,
            layouter.namespace(|| "output note commitment"),
            &words,
            &rcm,
        )?;
        let g_d = curve.point(layouter.namespace(|| "output gd"), self.g_d)?;
        reduction.require_nonzero(layouter.namespace(|| "nonidentity gd"), &g_d.y())?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind output gd"),
            &g_d,
            &bits[..POINT_BITS],
        )?;
        let pk_d = curve.point(layouter.namespace(|| "output pkd"), self.pk_d)?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind output pkd"),
            &pk_d,
            &bits[POINT_BITS..2 * POINT_BITS],
        )?;
        Ok((commitment.x(), (*words[VALUE_WORD]).clone()))
    }
}

impl<const BINARY_BLAKE2B: bool> Circuit<Fp> for IronwoodJoinSplit<BINARY_BLAKE2B> {
    type Config = Config;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        Self {
            sk: Value::unknown(),
            inputs: core::array::from_fn(|_| InputNote {
                note: Value::unknown(),
                g_d: Value::unknown(),
                path: None,
                scope: Value::unknown(),
            }),
            outputs: core::array::from_fn(|_| OutputNote {
                g_d: Value::unknown(),
                pk_d: Value::unknown(),
                value: Value::unknown(),
                rho: Value::unknown(),
                rseed: Value::unknown(),
            }),
        }
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        Config::configure::<BINARY_BLAKE2B>(meta)
    }

    fn synthesize(
        &self,
        config: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        config.input_hashes[0].load_table(&mut layouter)?;
        config.curve.load(&mut layouter)?;
        let instance = config.primary;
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
                &config.input_hashes[index],
            )?;
            layouter.constrain_instance(nullifier.cell(), instance, NULLIFIER_ROW + index)?;
            inputs.push(value);

            let (commitment, value) = output.commit(
                &config,
                layouter.namespace(|| format!("output {index}")),
                &nullifier,
                &config.output_hashes[index],
            )?;
            layouter.constrain_instance(commitment.cell(), instance, COMMITMENT_ROW + index)?;
            outputs.push(value);
        }

        config
            .payment
            .balance
            .enforce(layouter.namespace(|| "value balance"), &inputs, &outputs)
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
    /// The signed net value leaving the pool.
    value_balance: ValueSum,
}

impl Instance {
    fn to_halo2_instance(&self) -> Vec<Vec<Fp>> {
        let mut primary = vec![Fp::ZERO; PRIMARY_LEN];
        primary[ROOT_ROW..NULLIFIER_ROW].copy_from_slice(&self.anchor.limbs());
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

        let mut instance = vec![Vec::new(); INSTANCE_COLUMNS];
        instance[PRIMARY_COLUMN] = primary;
        instance[SIGHASH_COLUMN] = sighash;
        instance[BALANCE_COLUMN] = vec![encode_balance(self.value_balance)];
        instance
    }
}

/// Encode the full `ValueSum` without narrowing it. The public input shape
/// and the balance gate both enforce the signed `i64` range.
fn encode_balance(balance: ValueSum) -> Fp {
    let (magnitude, sign) = balance.magnitude_sign();
    match sign {
        Sign::Positive => Fp::from(magnitude),
        Sign::Negative => -Fp::from(magnitude),
    }
}
