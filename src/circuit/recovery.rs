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
//! - `payment` holds the gates of the balance;
//! - `membership` hashes the path of a note in the rehashed tree, in a segment of the
//!   binary circuit;
//! - `prf_expand` is `PRF^expand` over the BLAKE2b chip, and `keys` and `note` lay out
//!   the ZIP 2005 derivations on it and encode the fields of a note;
//! - `tree` is the rehashed tree, outside the circuit.
//!
//! The fixed bases, the Sinsemilla domains, the note and key types, `AddChip` and
//! `assign_free_advice` come from the rest of the crate.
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
//! chips constrain. The circuit checks BLAKE2b either in segments of the same binary
//! circuit as membership, or in gates.
//! The chips assign through `halo2_gadgets::utilities::rigidity`, so that a test can
//! replace one assigned value and check that the proof rejects it.
//!
//! # What the model leaves open
//!
//! - It covers the keys that derive `rivk` from `sk`. The `qsk` branch of ZIP 2005 is
//!   not constrained.
//! - ZIP 2005 leaves the hash of the rehashed tree open. This model uses BLAKE3.
//!
//! The Pallas circuit binds the leaf data to the note, and a segment of the binary
//! circuit reads the leaf from its cells and assigns the root that its BLAKE3 path
//! computes, which a gate compares with the public anchor.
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

use alloc::{format, string::String, vec, vec::Vec};

use crate::{
    constants::{fixed_bases::OrchardBaseFieldBases, OrchardCommitDomains, L_ORCHARD_BASE},
    keys::{Scope, SpendingKey},
    note::{ExtractedNoteCommitment, Note, Nullifier, RandomSeed, Rho},
    value::{NoteValue, Sign, ValueSum},
};
use ff::{Field, PrimeField};
use halo2_gadgets::{
    blake2b::{Blake2bConfig, CheckedNibble},
    ecc::chip::{CompleteCurveConfig, EccPoint, FixedPoint as _},
    sinsemilla::{CommitDomains, HashDomains},
    utilities::{
        reduction::{CheckedWord, ReductionConfig},
        rigidity,
    },
};
use halo2_proofs::{
    circuit::{
        self, binary::WordAdditions, AssignedCell, CellAnnotation, Layouter, SimpleFloorPlanner,
        Value,
    },
    dev::lean,
    plonk::{
        Advice, Circuit, Column, ConstraintSystem, Error, Instance as InstanceColumn, Selector,
    },
    poly::Rotation,
};
use pasta_curves::pallas::{self, Base as Fp, Scalar};

use self::{
    keys::{internal_rivk_limbs, legacy_key_limbs, spend_validating_key},
    membership::recovery_root,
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
mod membership;
mod note;
mod payment;
mod prf_expand;
mod testing;
mod tree;

/// Transcribes the IronwoodJoinSplit circuit for rendering to Lean: its gates, its
/// regions, and the equalities between their cells.
///
/// With `binary_blake2b`, the circuit is the one of the Hinoki proof, which leaves
/// its BLAKE2b compressions to the binary circuit. Without it, the circuit constrains
/// them itself.
///
/// A transcription holds no witness, so the circuit is synthesized without one.
pub fn transcribe_recovery_circuit(binary_blake2b: bool) -> Result<lean::Transcription<Fp>, Error> {
    let (circuit, _) = testing::join_split_fixture();
    if binary_blake2b {
        lean::transcribe(&circuit.with_blake2b::<true>().without_witnesses())
    } else {
        lean::transcribe(&circuit.without_witnesses())
    }
}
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

/// The annotation of a value of the IronwoodJoinSplit statement that the circuit
/// declares: its name in the statement, and how the declared cells represent it.
///
/// The names are those of the Action circuit where the two statements share a value.
/// A value that the statement has for each input or output carries its index, counted
/// from one as the statement counts.
///
/// The circuit also declares what leaves each region that hashes with BLAKE2b: the
/// hashes, as `prf_expand_*`, and the encoding of each note, as `noterepr_*`. The cells
/// of such a region differ between the two layouts of the hash, and the declared values
/// name the same cells in both.
struct Declared {
    name: String,
    representation: Option<&'static str>,
}

impl CellAnnotation for Declared {
    fn as_str(&self) -> &str {
        &self.name
    }

    fn cell_type(&self) -> Option<&str> {
        self.representation
    }
}

/// How the cells of a declared value represent it.
mod representation {
    pub(super) const BYTES: &str = "32 bytes as 64 nibbles, the low nibble of each byte first";
    pub(super) const BASE_LIMBS: &str =
        "Pallas base field element as 4 little-endian 64-bit limbs, canonical";
    pub(super) const SCALAR_LIMBS: &str =
        "Pallas scalar as 4 little-endian 64-bit limbs, canonical";
    pub(super) const POINT: &str = "affine Pallas point (x, y), or (0, 0) for the identity";
    pub(super) const NON_IDENTITY_POINT: &str = "affine Pallas point (x, y), not the identity";
    pub(super) const HASH_WORDS: &str = "BLAKE2b-512 hash as 8 little-endian 64-bit words";
    pub(super) const NOTE_WORDS: &str =
        "encoding of a note as 17 little-endian 64-bit words: g_d, pk_d, v, rho, and psi";
    pub(super) const DIGEST_LIMBS: &str =
        "256-bit hash of the rehashed tree as 2 little-endian 128-bit limbs";
}

/// The name of a value that the statement has for each input or output.
fn indexed(name: &str, index: usize) -> String {
    format!("{name}_{}", index + 1)
}

/// Declares that `cells` hold the auxiliary input `name` of the statement.
fn declare_value(
    layouter: &mut impl Layouter<Fp>,
    name: impl Into<String>,
    representation: impl Into<Option<&'static str>>,
    cells: impl IntoIterator<Item = circuit::Cell>,
) -> Result<(), Error> {
    let (name, representation) = (name.into(), representation.into());
    layouter.declare_value(
        || Declared {
            name: name.clone(),
            representation,
        },
        || cells,
    )
}

/// Declares that `cells` hold the value `name` that the statement derives from its
/// inputs.
fn declare_intermediate(
    layouter: &mut impl Layouter<Fp>,
    name: impl Into<String>,
    representation: impl Into<Option<&'static str>>,
    cells: impl IntoIterator<Item = circuit::Cell>,
) -> Result<(), Error> {
    let (name, representation) = (name.into(), representation.into());
    layouter.declare_intermediate(
        || Declared {
            name: name.clone(),
            representation,
        },
        || cells,
    )
}

fn nibble_cells(nibbles: &[CheckedNibble]) -> Vec<circuit::Cell> {
    nibbles.iter().map(|nibble| nibble.cell().cell()).collect()
}

fn word_cells(words: &[CheckedWord]) -> Vec<circuit::Cell> {
    words.iter().map(|word| word.cell()).collect()
}

fn point_cells(point: &EccPoint) -> [circuit::Cell; 2] {
    [point.x().cell(), point.y().cell()]
}

/// The initial point and the blinding base of an Orchard Sinsemilla commitment domain.
fn commit_bases(domain: OrchardCommitDomains) -> (pallas::Affine, pallas::Affine) {
    (domain.hash_domain().Q(), domain.r().generator())
}

/// Region containing exactly the computed root's low and high 128-bit limbs, which
/// the binary circuit assigns from its hash output.
const ROOT_REGION: &str = "BLAKE3 recovery root";

/// Budgets for three-operand word additions in BLAKE3 membership and BLAKE2b
/// PRFexpand. Reserve room for the compact Recovery proof masks in the 2^22-bit
/// commitment domain.
const MEMBERSHIP_WORD_ADDITIONS: usize = 3_900;
const PRF_WORD_ADDITIONS: usize = 1_400;

/// The three-operand word additions that the segments still to come may use. The
/// segments draw on each budget in the order of synthesis, so the first additions
/// of the membership paths and of the PRFexpand calls are the word additions.
struct WordAdditionBudgets {
    membership: usize,
    prf: usize,
}

impl WordAdditionBudgets {
    fn new() -> Self {
        Self {
            membership: MEMBERSHIP_WORD_ADDITIONS,
            prf: PRF_WORD_ADDITIONS,
        }
    }

    /// The word additions of a membership path that builds `additions`.
    fn membership(&mut self, additions: usize) -> WordAdditions {
        Self::draw(&mut self.membership, additions)
    }

    /// The word additions of a PRFexpand call that builds `additions`.
    fn prf(&mut self, additions: usize) -> WordAdditions {
        Self::draw(&mut self.prf, additions)
    }

    fn draw(budget: &mut usize, additions: usize) -> WordAdditions {
        let three_operand = additions.min(*budget);
        *budget -= three_operand;
        WordAdditions {
            two_operand: 0,
            three_operand,
        }
    }
}

/// Configuration of the IronwoodJoinSplit circuit.
#[derive(Clone)]
struct Config {
    primary: Column<InstanceColumn>,
    sighash: Column<InstanceColumn>,
    advices: [Column<Advice>; sinsemilla::K],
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

        // No gate computes a root. The binary circuit assigns every cell of this
        // column.
        let membership = meta.advice_column();
        meta.enable_equality(membership);

        let root = RootConfig::configure(
            meta,
            primary,
            membership,
            [advices[0], advices[1], advices[2]],
        );

        let first_hash = Blake2bConfig::configure(meta);
        let first_hash = if BINARY_BLAKE2B {
            first_hash.with_binary_hash(meta, WordAdditions::default())
        } else {
            first_hash
        };
        let second_hash = first_hash.second_lane(meta);
        // The input lanes also run the shared key derivations. Each output
        // has its own lane for the three additional BLAKE2b compressions.
        let output_hashes = core::array::from_fn(|_| first_hash.second_lane(meta));
        Self {
            primary,
            sighash,
            advices,
            input_hashes: [first_hash, second_hash],
            output_hashes,
            reduction: ReductionConfig::configure(meta),
            curve: CompleteCurveConfig::configure(meta, advices),
            add_config: AddChip::configure(meta, advices[7], advices[8], advices[6]),
            payment: PaymentConfig::configure(meta, balance),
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

    /// Compute the root of the tree that holds the leaf of `cmx` and `rho` under
    /// `path`, bind both of its limbs to the public anchor for a nonzero input, and
    /// return them. A zero-value input still computes a root, but need not belong to
    /// this tree. `name` names the path in the binary circuit.
    fn bind(
        &self,
        mut layouter: impl Layouter<Fp>,
        name: &str,
        leaf: [&Cell; 2],
        path: Option<&RecoveryPath>,
        value: &Cell,
        budgets: &mut WordAdditionBudgets,
    ) -> Result<[Cell; ROOT_LIMBS], Error> {
        let root = recovery_root(
            &mut layouter,
            || name.into(),
            self.computed,
            budgets,
            leaf,
            path,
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
        )?;
        Ok(root)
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
    budgets: &mut WordAdditionBudgets,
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
        budgets,
    )?;
    declare_intermediate(
        &mut layouter,
        "ask",
        representation::SCALAR_LIMBS,
        word_cells(&keys.ask),
    )?;
    let ak = spend_validating_key(curve, reduction, &mut layouter, &keys.ask)?;
    declare_intermediate(
        &mut layouter,
        "ak_P",
        representation::POINT,
        point_cells(&ak),
    )?;
    let ak = reduction.base_words(layouter.namespace(|| "canonical ak"), &ak.x())?;
    let nk = reduction.base_from_words(layouter.namespace(|| "nk"), &keys.nk)?;
    declare_intermediate(&mut layouter, "nk", None, [nk.cell()])?;
    declare_intermediate(
        &mut layouter,
        "rivk_ext",
        representation::SCALAR_LIMBS,
        word_cells(&keys.external_rivk),
    )?;
    let internal_rivk = internal_rivk_limbs(
        randomness_hash,
        reduction,
        layouter.namespace(|| "internal rivk"),
        &keys.external_rivk,
        &ak,
        &keys.nk,
        budgets,
    )?;
    declare_intermediate(
        &mut layouter,
        "rivk_int",
        representation::SCALAR_LIMBS,
        word_cells(&internal_rivk),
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
    declare_intermediate(&mut layouter, "ivk_ext", None, [external.cell()])?;
    declare_intermediate(&mut layouter, "ivk_int", None, [internal.cell()])?;
    Ok((nk, [external, internal]))
}

impl InputNote {
    /// Open the note under one of the shared incoming viewing keys, and return its
    /// nullifier and its value. `index` is the index of the input, counted from zero.
    fn open(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        index: usize,
        nk: &Cell,
        ivks: &[Cell; 2],
        hash: &Blake2bConfig,
        budgets: &mut WordAdditionBudgets,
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
            &indexed("old", index),
            &preimage,
            budgets,
        )?;
        declare_intermediate(
            &mut layouter,
            indexed("rcm_old", index),
            representation::SCALAR_LIMBS,
            word_cells(&rcm),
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
        declare_intermediate(
            &mut layouter,
            indexed("cm_old", index),
            representation::POINT,
            point_cells(&commitment),
        )?;

        // Diversified address integrity, under the incoming viewing key of the scope
        // that the input selects.
        let scope = assign_free_advice(
            layouter.namespace(|| "input key scope"),
            config.advices[0],
            self.scope
                .map(|scope| Fp::from(u64::from(scope == Scope::Internal))),
        )?;
        declare_value(
            &mut layouter,
            indexed("internal", index),
            None,
            [scope.cell()],
        )?;
        let [external, internal] = ivks;
        let ivk = payment.mux(
            layouter.namespace(|| "select input ivk"),
            &scope,
            external,
            internal,
        )?;
        declare_intermediate(&mut layouter, indexed("ivk", index), None, [ivk.cell()])?;
        let g_d = curve.nonidentity_point(
            layouter.namespace(|| "diversified base"),
            rigidity::point("diversified base", self.g_d),
        )?;
        declare_value(
            &mut layouter,
            indexed("g_d_old", index),
            representation::NON_IDENTITY_POINT,
            [g_d.x().cell(), g_d.y().cell()],
        )?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind gd"),
            &g_d.clone().into(),
            &bits[..POINT_BITS],
        )?;
        let pk_d =
            curve.multiply_variable_base_field(layouter.namespace(|| "[ivk] gd"), &g_d, &ivk)?;
        declare_intermediate(
            &mut layouter,
            indexed("pk_d_old", index),
            representation::POINT,
            point_cells(&pk_d),
        )?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind pkd"),
            &pk_d,
            &bits[POINT_BITS..2 * POINT_BITS],
        )?;

        // Nullifier integrity.
        let rho = reduction.base_from_words(layouter.namespace(|| "rho"), &rho_words)?;
        let psi = reduction.base_from_words(layouter.namespace(|| "psi"), &psi_words)?;
        declare_value(&mut layouter, indexed("rho_old", index), None, [rho.cell()])?;
        declare_intermediate(&mut layouter, indexed("psi_old", index), None, [psi.cell()])?;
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

        // The binary circuit hashes the path of each input.
        let value = (*words[VALUE_WORD]).clone();
        declare_value(&mut layouter, indexed("v_old", index), None, [value.cell()])?;
        let root = config.root.bind(
            layouter.namespace(|| "recovery root"),
            &indexed("membership_old", index),
            [&commitment.x(), &rho],
            self.path.as_ref(),
            &value,
            budgets,
        )?;
        declare_intermediate(
            &mut layouter,
            indexed("root", index),
            representation::DIGEST_LIMBS,
            root.iter().map(|limb| limb.cell()),
        )?;
        Ok((nullifier, value))
    }
}

impl OutputNote {
    /// Commit to the note, with its `rho` bound to `nullifier`, the nullifier of the
    /// input at the same index. Return its extracted commitment and its value. `index`
    /// is the index of the output, counted from zero.
    fn commit(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        index: usize,
        nullifier: &Cell,
        hash: &Blake2bConfig,
        budgets: &mut WordAdditionBudgets,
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
        let (words, psi_words, rcm) = note_hash_limbs(
            hash,
            reduction,
            layouter.namespace(|| "ZIP 2005 output note hash"),
            &indexed("new", index),
            &preimage,
            budgets,
        )?;
        declare_value(
            &mut layouter,
            indexed("v_new", index),
            None,
            [words[VALUE_WORD].cell()],
        )?;
        declare_intermediate(
            &mut layouter,
            indexed("psi_new", index),
            representation::BASE_LIMBS,
            word_cells(&psi_words),
        )?;
        declare_intermediate(
            &mut layouter,
            indexed("rcm_new", index),
            representation::SCALAR_LIMBS,
            word_cells(&rcm),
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
        declare_intermediate(
            &mut layouter,
            indexed("rho_new", index),
            None,
            [note_rho.cell()],
        )?;

        let (commitment, bits) = note_commit(
            curve,
            reduction,
            layouter.namespace(|| "output note commitment"),
            &words,
            &rcm,
        )?;
        declare_intermediate(
            &mut layouter,
            indexed("cm_new", index),
            representation::POINT,
            point_cells(&commitment),
        )?;
        let g_d = curve.point(layouter.namespace(|| "output gd"), self.g_d)?;
        declare_value(
            &mut layouter,
            indexed("g_d_new", index),
            representation::POINT,
            point_cells(&g_d),
        )?;
        reduction.require_nonzero(layouter.namespace(|| "nonidentity gd"), &g_d.y())?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind output gd"),
            &g_d,
            &bits[..POINT_BITS],
        )?;
        let pk_d = curve.point(layouter.namespace(|| "output pkd"), self.pk_d)?;
        declare_value(
            &mut layouter,
            indexed("pk_d_new", index),
            representation::POINT,
            point_cells(&pk_d),
        )?;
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
        for (name, column, row) in [
            ("anchor_low", config.primary, ROOT_ROW),
            ("anchor_high", config.primary, ROOT_ROW + 1),
            ("nf_old_1", config.primary, NULLIFIER_ROW),
            ("nf_old_2", config.primary, NULLIFIER_ROW + 1),
            ("cmx_1", config.primary, COMMITMENT_ROW),
            ("cmx_2", config.primary, COMMITMENT_ROW + 1),
            ("sighash_low", config.sighash, 0),
            ("sighash_high", config.sighash, 1),
            ("v_net", config.payment.balance.instance(), BALANCE_ROW),
        ] {
            layouter.declare_instance(|| name, column, row)?;
        }
        let sk = self.sk.as_ref().map(|sk| *sk.to_bytes());
        let mut budgets = WordAdditionBudgets::new();
        let (nk, ivks) = derive_keys(
            &config,
            layouter.namespace(|| "shared keys"),
            sk,
            &mut budgets,
        )?;

        let mut inputs = Vec::with_capacity(NOTES);
        let mut outputs = Vec::with_capacity(NOTES);
        for (index, (input, output)) in self.inputs.iter().zip(&self.outputs).enumerate() {
            let (nullifier, value) = input.open(
                &config,
                layouter.namespace(|| format!("input {index}")),
                index,
                &nk,
                &ivks,
                &config.input_hashes[index],
                &mut budgets,
            )?;
            layouter.constrain_instance(nullifier.cell(), instance, NULLIFIER_ROW + index)?;
            inputs.push(value);

            let (commitment, value) = output.commit(
                &config,
                layouter.namespace(|| format!("output {index}")),
                index,
                &nullifier,
                &config.output_hashes[index],
                &mut budgets,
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

/// Encode the full `ValueSum` without narrowing it. The balance gate enforces the
/// signed `i64` range.
fn encode_balance(balance: ValueSum) -> Fp {
    let (magnitude, sign) = balance.magnitude_sign();
    match sign {
        Sign::Positive => Fp::from(magnitude),
        Sign::Negative => -Fp::from(magnitude),
    }
}
