//! A model of the [OrchardRecovery] statement, which moves Orchard notes out of the
//! closed Orchard pool when discrete logarithms on Pallas are no longer hard to find.
//!
//! The keys are those of the IronwoodJoinSplit, which [`derive_keys`] lays out. For
//! each input, the circuit:
//!
//! - derives the key of the note's ciphertext from `[ivk] epk` and `epk`, decrypts the
//!   first 52 bytes of the ciphertext with ChaCha20, and reads the lead byte, the
//!   diversifier, the value and `rseed` from them;
//! - derives `psi` and `rcm` from `rseed` and `rho`, the diversified base from the
//!   diversifier, and `pk_d` from it and `ivk`, and recomputes the note commitment;
//! - checks the path of the leaf that holds the commitment, `rho`, `epk` and the 52
//!   bytes in the closed pool's rehashed tree, unless the note has no value;
//! - reveals the Orchard nullifier of the note, or `Extract([psi] K)` for a note
//!   without value.
//!
//! The hashes, the decryption and the path of an input are in one segment of the
//! binary circuit, which reads `rho`, `epk` and `[ivk] epk` from their canonical
//! words and gives the commitment's encoding back for the Pallas circuit to compare.
//!
//! Like the statement, the model does not check the ciphertext's memo or authentication
//! tag. It differs from the statement in three ways:
//!
//! - The hash of the rehashed tree is BLAKE2s-256 and not BLAKE3, as [`closed_tree`]
//!   explains, so the anchor is not the root that the book defines.
//! - It does not bound a position by that of the tree's last leaf, as
//!   [`closed_tree`] explains.
//! - An input whose diversifier hashes to the identity has no witness. `DiversifyHash`
//!   replaces the identity with a fixed point. No such diversifier is known.
//!
//! Like the statement, the model accepts the same note in both inputs, which counts its
//! value twice. The verifier has to refuse equal nullifiers.
//!
//! A commitment that [`super`] excludes has no witness. Orchard's own circuit accepted
//! those, but meeting one needs a discrete logarithm relation, which nobody could find
//! while the pool took notes, or an `rcm` of zero, which is a hash output here.
//!
//! [OrchardRecovery]: https://zcash.github.io/pqzcash/interim-pq-protocol/shielded/orchard-recovery.html

use alloc::{string::String, vec, vec::Vec};
use core::{array, iter, ops::Range};

use ff::{Field, PrimeField};
use halo2_gadgets::{
    blake2b::{
        binary::{hash, hash_256, three_operand_additions},
        DIGEST_WORDS,
    },
    ecc::chip::{EccPoint, FixedPoint as _, SimplifiedSwuConfig},
    utilities::{
        blake2s,
        chacha20::{self, keystream},
        hash_to_field::{self, hash_to_field},
        reduction::{CanonicalWords, CheckedWord},
        rigidity::{self, Witness as _},
    },
};
use halo2_proofs::{
    circuit::{
        binary::{AssignedBits, BinaryWire, SegmentInput, SegmentOutput, WordAdditions},
        Layouter, SimpleFloorPlanner, Value,
    },
    plonk::{Advice, Circuit, Column, ConstraintSystem, Error, Expression, Selector},
    poly::Rotation,
};
use pasta_curves::arithmetic::CurveExt;

use super::{
    closed_tree::{self, ClosedPath, Digest, Pool, DEPTH},
    commit_bases, derive_keys, encode_balance, indexed,
    note::{base_bits, point_bits},
    pallas,
    prf_expand::{PSI_DOMAIN, RCM_DOMAIN},
    tree::{ROOT_LIMBS, ROOT_LIMB_BYTES},
    AddInstruction, Cell, Config, Fp, Scalar, WordAdditionBudgets, BALANCE_COLUMN, FIELD_BYTES,
    FIELD_WORDS, INSTANCE_COLUMNS, NOTES, NULLIFIER_ROW, PRIMARY_COLUMN, ROOT_ROW, SIGHASH_BYTES,
    SIGHASH_COLUMN, SIGHASH_WORDS, SIGHASH_WORD_BYTES, WORD_BITS,
};
use crate::{
    constants::{
        fixed_bases::OrchardBaseFieldBases, OrchardCommitDomains,
        KEY_DIVERSIFICATION_PERSONALIZATION, L_ORCHARD_BASE,
    },
    keys::{Scope, SpendingKey, KDF_ORCHARD_PERSONALIZATION},
    note::{Nullifier, PRF_EXPAND_PERSONALIZATION},
    note_encryption::COMPACT_NOTE_SIZE,
    value::ValueSum,
    NoteVersion,
};

const BYTE_BITS: usize = u8::BITS as usize;
/// The bits of the ciphertext that the leaf holds and the statement decrypts.
const CIPHERTEXT_BITS: usize = COMPACT_NOTE_SIZE * BYTE_BITS;
/// ChaCha20 words of keystream that cover the ciphertext.
const KEYSTREAM_WORDS: usize = CIPHERTEXT_BITS / chacha20::WORD_BITS;
/// The counter of the ChaCha20 block that encrypts the start of a note plaintext.
const FIRST_BLOCK: u32 = 1;

/// The bytes of an Orchard diversifier.
const DIVERSIFIER_BYTES: usize = 11;
// The fields of a ZIP 212 note plaintext, as bit ranges.
const LEAD_BYTE: Range<usize> = 0..BYTE_BITS;
const DIVERSIFIER: Range<usize> = LEAD_BYTE.end..LEAD_BYTE.end + DIVERSIFIER_BYTES * BYTE_BITS;
const VALUE: Range<usize> = DIVERSIFIER.end..DIVERSIFIER.end + WORD_BITS;
const RSEED: Range<usize> = VALUE.end..CIPHERTEXT_BITS;

/// The canonical words of a point's x-coordinate, then the low word of its y.
const POINT_INPUTS: usize = FIELD_WORDS + 1;
const FIELD_BITS: usize = FIELD_WORDS * WORD_BITS;
/// A leaf holds `cmx`, `rho`, `epk` and the start of the ciphertext.
const LEAF_BITS: usize = 3 * FIELD_BITS + CIPHERTEXT_BITS;
const DIGEST_BYTES: usize = blake2s_simd::OUTBYTES;
const DIGEST_BITS: usize = DIGEST_BYTES * BYTE_BITS;
const ROOT_LIMB_BITS: usize = ROOT_LIMB_BYTES * BYTE_BITS;

/// The rows of the primary column: the anchor, then a nullifier for each input.
const PRIMARY_LEN: usize = NULLIFIER_ROW + NOTES;

/// The gate that sets the bit of an input without value.
const ZERO_GATE: &str = "is zero";

/// Whether a cell is zero, which an input of no value needs for its nullifier.
#[derive(Clone)]
struct ZeroConfig {
    value: Column<Advice>,
    inverse: Column<Advice>,
    zero: Column<Advice>,
    selector: Selector,
}

impl ZeroConfig {
    fn configure(
        meta: &mut ConstraintSystem<Fp>,
        [value, inverse, zero]: [Column<Advice>; 3],
    ) -> Self {
        let selector = meta.selector();
        meta.create_gate(ZERO_GATE, |meta| {
            let enabled = meta.query_selector(selector);
            let value = meta.query_advice(value, Rotation::cur());
            let inverse = meta.query_advice(inverse, Rotation::cur());
            let zero = meta.query_advice(zero, Rotation::cur());
            // A nonzero value has an inverse, so `zero` is 0. A zero value leaves 1.
            [
                enabled.clone()
                    * (value.clone() * inverse + zero.clone() - Expression::Constant(Fp::ONE)),
                enabled * value * zero,
            ]
        });
        Self {
            value,
            inverse,
            zero,
            selector,
        }
    }

    /// A cell that is 1 if `value` is zero and 0 otherwise.
    fn is_zero(&self, mut layouter: impl Layouter<Fp>, value: &Cell) -> Result<Cell, Error> {
        layouter.assign_region(
            || ZERO_GATE,
            |mut region| {
                self.selector.enable(&mut region, 0)?;
                let value = value.copy_advice(|| "value", &mut region, self.value, 0)?;
                let inverse = region.witness(
                    || "inverse of a value",
                    self.inverse,
                    0,
                    || {
                        value
                            .value()
                            .map(|value| value.invert().unwrap_or(Fp::ZERO))
                    },
                )?;
                let product = value.value().copied() * inverse.value().copied();
                region.witness(
                    || "no value",
                    self.zero,
                    0,
                    || product.map(|product| Fp::ONE - product),
                )
            },
        )
    }
}

/// Configuration of the OrchardRecovery circuit.
#[derive(Clone)]
struct RecoveryConfig {
    /// The statement has no outputs.
    shared: Config<0>,
    swu: SimplifiedSwuConfig,
    zero: ZeroConfig,
}

/// The private inputs of one input of the statement.
struct RecoveryInput {
    scope: Value<Scope>,
    epk: Value<pallas::Affine>,
    /// The first 52 bytes of the note's ciphertext.
    ciphertext: Value<[u8; COMPACT_NOTE_SIZE]>,
    rho: Value<Fp>,
    /// The encoding of the extracted note commitment that the leaf holds.
    cmx: Value<[u8; FIELD_BYTES]>,
    /// The diversified base of the address of the note. It is witnessed apart from the
    /// ciphertext, and the circuit binds it to the hash of the diversifier.
    g_d: Value<pallas::Affine>,
    path: Option<ClosedPath>,
}

/// The OrchardRecovery circuit, with its private inputs.
struct OrchardRecovery {
    sk: Value<SpendingKey>,
    inputs: [RecoveryInput; NOTES],
}

/// The bits of `bytes`, least significant first within each byte.
fn byte_bits(bytes: Value<&[u8]>, bit: usize) -> Value<bool> {
    bytes.map(|bytes| bytes[bit / BYTE_BITS] >> (bit % BYTE_BITS) & 1 != 0)
}

/// The constant bits of `byte`.
fn constant_byte(byte: u8) -> impl Iterator<Item = BinaryWire> {
    (0..BYTE_BITS).map(move |bit| BinaryWire::constant(byte >> bit & 1 != 0))
}

/// The encoding of a point from the inputs of its canonical x words and its low y
/// word: 255 bits of x, then the parity of y.
fn repr(inputs: &[AssignedBits]) -> Vec<BinaryWire> {
    let (x, y) = inputs.split_at(FIELD_WORDS);
    x.iter()
        .flat_map(|word| word.iter().cloned())
        .take(L_ORCHARD_BASE)
        .chain(iter::once(y[0][0].clone()))
        .collect()
}

/// `PRF^expand_rseed(domain || rho)`, as eight 64-bit words.
fn prf_expand(
    segment: &mut halo2_proofs::circuit::binary::Segment<'_>,
    rseed: &[BinaryWire],
    domain: u8,
    rho: &[BinaryWire],
) -> Result<Vec<BinaryWire>, Error> {
    let message: Vec<_> = rseed
        .iter()
        .cloned()
        .chain(constant_byte(domain))
        .chain(rho.iter().cloned())
        .collect();
    Ok(hash(segment, PRF_EXPAND_PERSONALIZATION, &message)?
        .as_flattened()
        .to_vec())
}

/// An array of the results of `f` for each index, or the first error.
fn try_array<T, const N: usize>(f: impl FnMut(usize) -> Result<T, Error>) -> Result<[T; N], Error> {
    let items = (0..N).map(f).collect::<Result<Vec<_>, _>>()?;
    Ok(items
        .try_into()
        .unwrap_or_else(|_| unreachable!("one item for each index")))
}

/// What the segment of an input gives back, as cells.
struct Opened {
    value: CheckedWord,
    psi: [CheckedWord; DIGEST_WORDS],
    rcm: [CheckedWord; DIGEST_WORDS],
    integers: [[CheckedWord; DIGEST_WORDS]; hash_to_field::ELEMENTS],
    cmx: [CheckedWord; FIELD_WORDS],
    root: [Cell; ROOT_LIMBS],
}

impl RecoveryInput {
    /// The segment of the binary circuit of this input. It decrypts the start of the
    /// ciphertext under the key that `secret` and `epk` derive, hashes what the
    /// plaintext needs, and computes the root of the leaf's path. `rho` and both points
    /// enter as their canonical words.
    fn open(
        &self,
        config: &RecoveryConfig,
        mut layouter: impl Layouter<Fp>,
        index: usize,
        [epk, secret, rho]: [&[CheckedWord]; 3],
        budgets: &mut WordAdditionBudgets,
    ) -> Result<Opened, Error> {
        // The words of a point or a field element share its name.
        let word_names: [fn() -> String; 3] =
            [|| "epk".into(), || "shared secret".into(), || "rho".into()];
        let ciphertext = |bit| byte_bits(self.ciphertext.as_ref().map(|c| &c[..]), bit);
        let cmx = |bit| byte_bits(self.cmx.as_ref().map(|c| &c[..]), bit);
        let position = |layer: usize| match &self.path {
            Some(path) => Value::known(path.position >> layer & 1 != 0),
            None => Value::unknown(),
        };
        let has_sibling: Vec<_> = (0..DEPTH)
            .map(|layer| {
                move |_| match &self.path {
                    Some(path) => Value::known(path.siblings[layer].is_some()),
                    None => Value::unknown(),
                }
            })
            .collect();
        let sibling: Vec<_> = (0..DEPTH)
            .map(|layer| {
                move |bit| match &self.path {
                    Some(path) => byte_bits(
                        Value::known(&path.siblings[layer].unwrap_or_default()[..]),
                        bit,
                    ),
                    None => Value::unknown(),
                }
            })
            .collect();

        let mut inputs: Vec<_> = word_names
            .iter()
            .zip([epk, secret, rho])
            .flat_map(|(name, words)| {
                words
                    .iter()
                    .map(move |word| SegmentInput::from_cell(name, word, WORD_BITS))
            })
            .collect();
        inputs.push(SegmentInput::from_witness(
            &|| "ciphertext".into(),
            CIPHERTEXT_BITS,
            &ciphertext,
        ));
        inputs.push(SegmentInput::from_witness(
            &|| "cmx".into(),
            FIELD_BITS,
            &cmx,
        ));
        // The position and the siblings have no name of their own: each layer of the path
        // names its position bit and its sibling.
        inputs.push(SegmentInput::from_witness(&String::new, DEPTH, &position));
        for (has, sibling) in has_sibling.iter().zip(&sibling) {
            inputs.push(SegmentInput::from_witness(&String::new, 1, has));
            inputs.push(SegmentInput::from_witness(
                &String::new,
                DIGEST_BITS,
                sibling,
            ));
        }

        let prf = 2 * three_operand_additions(FIELD_BYTES + 1 + FIELD_BYTES);
        let blake2b = three_operand_additions(2 * FIELD_BYTES)
            + prf
            + hash_to_field::three_operand_additions(
                KEY_DIVERSIFICATION_PERSONALIZATION,
                pallas::Point::CURVE_ID,
                DIVERSIFIER_BYTES,
            )?;
        let path = blake2s::three_operand_additions(LEAF_BITS / BYTE_BITS)
            + DEPTH * blake2s::three_operand_additions(2 * DIGEST_BYTES);
        let additions = WordAdditions {
            two_operand: chacha20::TWO_OPERAND_ADDITIONS,
            three_operand: budgets.prf(blake2b).three_operand
                + budgets.membership(path).three_operand,
        };

        let outputs = layouter.assign_segment(
            || indexed("recovery_old", index),
            additions,
            &inputs,
            |mut segment, inputs| {
                let (epk, rest) = inputs.split_at(POINT_INPUTS);
                let (secret, rest) = rest.split_at(POINT_INPUTS);
                let (rho, rest) = rest.split_at(FIELD_WORDS);
                let [ciphertext, cmx, position, path @ ..] = rest else {
                    return Err(Error::BinaryCircuit("an input has a ciphertext and a path"));
                };
                let epk = repr(epk);
                let rho: Vec<_> = rho.iter().flat_map(|word| word.iter().cloned()).collect();

                let shared: Vec<_> = repr(secret)
                    .into_iter()
                    .chain(epk.iter().cloned())
                    .collect();
                let key = hash_256(&mut segment, KDF_ORCHARD_PERSONALIZATION, &shared)?;
                let key = array::from_fn(|word| {
                    array::from_fn(|bit| {
                        key[word / 2][word % 2 * chacha20::WORD_BITS + bit].clone()
                    })
                });
                let stream = keystream::<KEYSTREAM_WORDS>(&mut segment, &key, FIRST_BLOCK)?;
                let plaintext = ciphertext
                    .iter()
                    .zip(stream.as_flattened())
                    .map(|(c, s)| c.clone().xor(s))
                    .collect::<Result<Vec<_>, _>>()?;

                let rseed = &plaintext[RSEED];
                let psi = prf_expand(&mut segment, rseed, PSI_DOMAIN, &rho)?;
                let rcm = prf_expand(&mut segment, rseed, RCM_DOMAIN, &rho)?;
                let integers = hash_to_field(
                    &mut segment,
                    KEY_DIVERSIFICATION_PERSONALIZATION,
                    pallas::Point::CURVE_ID,
                    &plaintext[DIVERSIFIER],
                )?;

                let leaf: Vec<_> = [&cmx[..], &rho, &epk, &ciphertext[..]].concat();
                let siblings: Vec<_> = path
                    .as_chunks::<2>()
                    .0
                    .iter()
                    .map(|[has, sibling]| {
                        let words = array::from_fn(|word| {
                            array::from_fn(|bit| {
                                sibling[word * closed_tree::WORD_BITS + bit].clone()
                            })
                        });
                        (has[0].clone(), words)
                    })
                    .collect();
                let root = closed_tree::root(
                    &mut segment,
                    Pool::ORCHARD,
                    &leaf,
                    &position[..],
                    &siblings,
                )?;

                Ok(vec![
                    SegmentOutput::new(|| "lead byte".into(), &plaintext[LEAD_BYTE]),
                    SegmentOutput::new(|| "value".into(), &plaintext[VALUE]),
                    SegmentOutput::new(|| "psi".into(), &psi),
                    SegmentOutput::new(|| "rcm".into(), &rcm),
                    SegmentOutput::new(
                        || "integers".into(),
                        integers.as_flattened().as_flattened(),
                    ),
                    SegmentOutput::new(|| "cmx".into(), cmx),
                    SegmentOutput::new(|| "root".into(), root.as_flattened()),
                ])
            },
        )?;

        let column = config.shared.root.computed;
        layouter.assign_region(
            || "recovered input",
            |mut region| {
                let mut offset = 0;
                let mut word = |bits: &AssignedBits, index: usize| {
                    let bits = bits
                        .get(index * WORD_BITS..(index + 1) * WORD_BITS)
                        .ok_or(Error::BinaryCircuit("a segment output has whole words"))?;
                    offset += 1;
                    CheckedWord::from_bits(
                        &mut region,
                        || "segment word",
                        column,
                        offset - 1,
                        &bits,
                    )
                };
                let [_, value, psi, rcm, integers, cmx, _] = &outputs[..] else {
                    return Err(Error::BinaryCircuit("a recovered input has seven outputs"));
                };
                let opened = (
                    word(value, 0)?,
                    try_array(|index| word(psi, index))?,
                    try_array(|index| word(rcm, index))?,
                    try_array(|element| {
                        try_array(|index| word(integers, element * DIGEST_WORDS + index))
                    })?,
                    try_array(|index| word(cmx, index))?,
                );
                let lead =
                    region.assign_advice_from_bits(|| "lead byte", column, offset, &outputs[0])?;
                region.constrain_constant(
                    lead.cell(),
                    Fp::from(u64::from(NoteVersion::V2.lead_byte())),
                )?;
                let root = try_array(|limb| {
                    let bits = outputs[6]
                        .get(limb * ROOT_LIMB_BITS..(limb + 1) * ROOT_LIMB_BITS)
                        .ok_or(Error::BinaryCircuit("a root has two limbs"))?;
                    region.assign_advice_from_bits(|| "root limb", column, offset + 1 + limb, &bits)
                })?;
                let (value, psi, rcm, integers, cmx) = opened;
                Ok(Opened {
                    value,
                    psi,
                    rcm,
                    integers,
                    cmx,
                    root,
                })
            },
        )
    }

    /// Recover the input under one of the shared incoming viewing keys, and return its
    /// nullifier and its value. `index` is the index of the input, counted from zero.
    fn recover(
        &self,
        config: &RecoveryConfig,
        mut layouter: impl Layouter<Fp>,
        index: usize,
        nk: &Cell,
        ivks: &[Cell; 2],
        budgets: &mut WordAdditionBudgets,
    ) -> Result<(Cell, Cell), Error> {
        let RecoveryConfig { shared, swu, zero } = config;
        let Config {
            reduction,
            curve,
            payment,
            ..
        } = shared;

        let scope = super::assign_free_advice(
            layouter.namespace(|| "input key scope"),
            shared.advices[0],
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

        let epk = curve.nonidentity_point(
            layouter.namespace(|| "ephemeral key"),
            rigidity::point("ephemeral key", self.epk),
        )?;
        let secret =
            curve.multiply_variable_base_field(layouter.namespace(|| "[ivk] epk"), &epk, &ivk)?;
        let rho =
            super::assign_free_advice(layouter.namespace(|| "rho"), shared.advices[0], self.rho)?;
        let mut words = |name: &'static str, point: &EccPoint| -> Result<Vec<CheckedWord>, Error> {
            let x = reduction.base_words(layouter.namespace(|| name), &point.x())?;
            let y = reduction.base_words(layouter.namespace(|| name), &point.y())?;
            Ok(x.iter().chain(&y[..1]).cloned().collect())
        };
        let epk_words = words("canonical epk", &epk.clone().into())?;
        let secret_words = words("canonical shared secret", &secret)?;
        let rho_words = reduction.base_words(layouter.namespace(|| "canonical rho"), &rho)?;
        let opened = self.open(
            config,
            layouter.namespace(|| "recovery segment"),
            index,
            [&epk_words, &secret_words, &rho_words],
            budgets,
        )?;

        // The diversified base is the sum of the two maps of the diversifier's hash.
        let maps = opened
            .integers
            .iter()
            .map(|integer| {
                let u = reduction.reduce::<Fp>(layouter.namespace(|| "hash to field"), integer)?;
                swu.map_to_curve(layouter.namespace(|| "map to curve"), reduction, &u)
            })
            .collect::<Result<Vec<_>, Error>>()?;
        let sum = curve.add(
            layouter.namespace(|| "diversified base"),
            &maps[0].clone().into(),
            &maps[1].clone().into(),
        )?;
        let g_d = curve.nonidentity_point(
            layouter.namespace(|| "diversified base"),
            rigidity::point("diversified base", self.g_d),
        )?;
        layouter.assign_region(
            || "bind the diversified base",
            |mut region| {
                region.constrain_equal(g_d.x().cell(), sum.x().cell())?;
                region.constrain_equal(g_d.y().cell(), sum.y().cell())
            },
        )?;
        let pk_d =
            curve.multiply_variable_base_field(layouter.namespace(|| "[ivk] gd"), &g_d, &ivk)?;

        // NoteCommit^Orchard(repr(g_d), repr(pk_d), v, rho, psi) with the derived rcm.
        let psi_words: CanonicalWords<Fp> =
            reduction.reduce(layouter.namespace(|| "psi"), &opened.psi)?;
        let rcm: CanonicalWords<Scalar> =
            reduction.reduce(layouter.namespace(|| "rcm"), &opened.rcm)?;
        let mut psi_bits = reduction.limb_bits(layouter.namespace(|| "psi bits"), &psi_words)?;
        psi_bits.truncate(L_ORCHARD_BASE);
        let mut rho_bits = reduction.limb_bits(layouter.namespace(|| "rho bits"), &rho_words)?;
        rho_bits.truncate(L_ORCHARD_BASE);
        let value_bits =
            reduction.limb_bits(layouter.namespace(|| "value bits"), &[opened.value.clone()])?;
        let message = [
            point_bits(
                reduction,
                layouter.namespace(|| "gd bits"),
                &g_d.clone().into(),
            )?,
            point_bits(reduction, layouter.namespace(|| "pkd bits"), &pk_d)?,
            value_bits,
            rho_bits,
            psi_bits,
        ]
        .concat();
        let blinder = reduction.limb_bits(layouter.namespace(|| "rcm bits"), &rcm)?;
        let (q, r) = commit_bases(OrchardCommitDomains::NoteCommit);
        let commitment = curve.sinsemilla_commit(
            layouter.namespace(|| "NoteCommit"),
            q,
            r,
            &message,
            &blinder,
        )?;
        let cmx = reduction.base_words(layouter.namespace(|| "canonical cmx"), &commitment.x())?;
        layouter.assign_region(
            || "the leaf holds the commitment",
            |mut region| {
                for (leaf, computed) in opened.cmx.iter().zip(cmx.iter()) {
                    region.constrain_equal(leaf.cell(), computed.cell())?;
                }
                Ok(())
            },
        )?;

        // The nullifier, or `Extract([psi] K)` for an input of no value.
        let value = (*opened.value).clone();
        let no_value = zero.is_zero(layouter.namespace(|| "input of no value"), &value)?;
        let psi = reduction.base_from_words(layouter.namespace(|| "psi"), &psi_words)?;
        let prf = payment.hash(
            layouter.namespace(|| "Orchard nullifier PRF"),
            [nk.clone(), rho],
        )?;
        let scalar =
            shared
                .add_chip()
                .add(layouter.namespace(|| "nullifier scalar"), &prf, &psi)?;
        let scalar = payment.mux(
            layouter.namespace(|| "select nullifier scalar"),
            &no_value,
            &scalar,
            &psi,
        )?;
        let scalar_bits = base_bits(reduction, layouter.namespace(|| "nullifier bits"), &scalar)?;
        let mask = curve.multiply(
            layouter.namespace(|| "nullifier fixed base"),
            OrchardBaseFieldBases::NullifierK.generator(),
            &scalar_bits,
        )?;
        let nullifier = curve.add(
            layouter.namespace(|| "Orchard nullifier"),
            &commitment,
            &mask,
        )?;
        let nullifier = payment.mux(
            layouter.namespace(|| "select nullifier"),
            &no_value,
            &nullifier.x(),
            &mask.x(),
        )?;

        shared
            .root
            .require_anchor(layouter.namespace(|| "recovery root"), &opened.root, &value)?;
        Ok((nullifier, value))
    }
}

impl Circuit<Fp> for OrchardRecovery {
    type Config = RecoveryConfig;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        Self {
            sk: Value::unknown(),
            inputs: array::from_fn(|_| RecoveryInput {
                scope: Value::unknown(),
                epk: Value::unknown(),
                ciphertext: Value::unknown(),
                rho: Value::unknown(),
                cmx: Value::unknown(),
                g_d: Value::unknown(),
                path: None,
            }),
        }
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        let shared = Config::configure::<false>(meta);
        let swu =
            SimplifiedSwuConfig::configure(meta, array::from_fn(|column| shared.advices[column]));
        let zero = ZeroConfig::configure(
            meta,
            [shared.advices[0], shared.advices[1], shared.advices[2]],
        );
        RecoveryConfig { shared, swu, zero }
    }

    fn synthesize(
        &self,
        config: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        let shared = &config.shared;
        shared.input_hashes[0].load_table(&mut layouter)?;
        shared.curve.load(&mut layouter)?;
        let sk = self.sk.as_ref().map(|sk| *sk.to_bytes());
        let mut budgets = WordAdditionBudgets::new();
        let (nk, ivks) = derive_keys(
            shared,
            layouter.namespace(|| "shared keys"),
            sk,
            &mut budgets,
        )?;

        let mut values = Vec::with_capacity(NOTES);
        for (index, input) in self.inputs.iter().enumerate() {
            let (nullifier, value) = input.recover(
                &config,
                layouter.namespace(|| indexed("input", index)),
                index,
                &nk,
                &ivks,
                &mut budgets,
            )?;
            layouter.constrain_instance(nullifier.cell(), shared.primary, NULLIFIER_ROW + index)?;
            values.push(value);
        }
        shared
            .payment
            .balance
            .enforce(layouter.namespace(|| "value balance"), &values, &[])
    }
}

/// Public inputs to the OrchardRecovery circuit.
struct RecoveryInstance {
    /// The root of the closed pool's rehashed tree.
    anchor: Digest,
    nullifiers: [Nullifier; NOTES],
    sighash: [u8; SIGHASH_BYTES],
    /// The value that leaves the Orchard pool.
    value_balance: ValueSum,
}

impl RecoveryInstance {
    fn to_halo2_instance(&self) -> Vec<Vec<Fp>> {
        let mut primary = vec![Fp::ZERO; PRIMARY_LEN];
        for (limb, bytes) in self
            .anchor
            .as_chunks::<ROOT_LIMB_BYTES>()
            .0
            .iter()
            .enumerate()
        {
            primary[ROOT_ROW + limb] = Fp::from_u128(u128::from_le_bytes(*bytes));
        }
        primary[NULLIFIER_ROW..].copy_from_slice(&self.nullifiers.map(|nf| nf.inner()));
        let sighash: Vec<_> = self
            .sighash
            .as_chunks::<SIGHASH_WORD_BYTES>()
            .0
            .iter()
            .map(|word| Fp::from_u128(u128::from_le_bytes(*word)))
            .collect();
        debug_assert_eq!(sighash.len(), SIGHASH_WORDS);

        let mut instance = vec![Vec::new(); INSTANCE_COLUMNS];
        instance[PRIMARY_COLUMN] = primary;
        instance[SIGHASH_COLUMN] = sighash;
        instance[BALANCE_COLUMN] = vec![encode_balance(self.value_balance)];
        instance
    }
}

#[cfg(test)]
mod tests {
    use alloc::{collections::BTreeSet, format};

    use group::{Curve, GroupEncoding};
    use halo2_gadgets::utilities::rigidity::Passes;
    use halo2_proofs::{
        dev::{FailureLocation, MockProver, VerifyFailure},
        plonk::Any,
    };
    use proptest::{
        strategy::{Strategy, ValueTree},
        test_runner::TestRunner,
    };

    use super::*;
    use crate::{
        builder::testing::arb_spendable_note,
        keys::FullViewingKey,
        note::ExtractedNoteCommitment,
        note_encryption::OrchardNoteEncryption,
        spec::{extract_p, mod_r_p},
        value::NoteValue,
        Note,
    };

    use super::super::{
        tests::{only_copies_fail, ROW_LOG},
        BALANCE_ROW,
    };

    /// Leaves of other notes around those of the fixture, so that its paths have
    /// siblings on both sides and a node with no right child.
    const OTHER_LEAVES: usize = 3;
    const FIXTURE_SIGHASH: [u8; SIGHASH_BYTES] = [0x5a; SIGHASH_BYTES];
    /// The scope of each input of the fixture.
    const SCOPES: [Scope; NOTES] = [Scope::External, Scope::Internal];
    /// The name of the gate of `RootConfig`.
    const ROOT_GATE: &str = "nonzero input root equals anchor";

    // The fields of a leaf, as byte ranges.
    const LEAF_CMX: Range<usize> = 0..FIELD_BYTES;
    const LEAF_RHO: Range<usize> = LEAF_CMX.end..LEAF_CMX.end + FIELD_BYTES;
    const LEAF_EPK: Range<usize> = LEAF_RHO.end..LEAF_RHO.end + FIELD_BYTES;
    const LEAF_CIPHERTEXT: Range<usize> = LEAF_EPK.end..LEAF_EPK.end + COMPACT_NOTE_SIZE;

    /// Two notes of `values` under one spending key, the first under the external scope
    /// and the second under the internal one.
    fn notes(values: [u64; NOTES]) -> (SpendingKey, [Note; NOTES]) {
        let mut runner = TestRunner::deterministic();
        let mut base = |amount| {
            arb_spendable_note(NoteValue::from_raw(amount), NoteVersion::V2)
                .new_tree(&mut runner)
                .unwrap()
                .current()
        };
        let (sk, first, _, _) = base(values[0]);
        let (_, second, _, _) = base(values[1]);
        let fvk = FullViewingKey::from(&sk);
        let notes = array::from_fn(|index| {
            let note = [&first, &second][index];
            Note::from_parts(
                fvk.address(note.recipient().diversifier(), SCOPES[index]),
                note.value(),
                note.rho(),
                *note.rseed(),
                NoteVersion::V2,
            )
            .unwrap()
        });
        (sk, notes)
    }

    /// `Extract([psi] K)`, which an input of no value reveals.
    fn psi_mask(note: &Note) -> Nullifier {
        let k = OrchardBaseFieldBases::NullifierK.generator();
        let psi = note.rseed().psi(&note.rho());
        Nullifier::from_bytes(&extract_p(&(k * mod_r_p(psi))).to_repr()).unwrap()
    }

    /// A recovery of the [`notes`] of `values`.
    fn fixture(values: [u64; NOTES]) -> (OrchardRecovery, RecoveryInstance) {
        fixture_with_leaves(values, |_| ())
    }

    /// A recovery as [`fixture`] builds it, from a tree in which `change` replaced the
    /// leaves of the notes that have a value. The witness follows the notes, and the
    /// anchor and the paths follow the tree.
    fn fixture_with_leaves(
        values: [u64; NOTES],
        change: impl FnOnce(&mut [Vec<u8>]),
    ) -> (OrchardRecovery, RecoveryInstance) {
        let (sk, notes) = notes(values);
        let fvk = FullViewingKey::from(&sk);
        let encrypted = notes.map(|note| {
            let encryption = OrchardNoteEncryption::new(None, note, [0; 512]);
            let ciphertext = encryption.encrypt_note_plaintext();
            let epk = encryption.epk().to_bytes().0;
            let ciphertext: [u8; COMPACT_NOTE_SIZE] =
                ciphertext.as_ref()[..COMPACT_NOTE_SIZE].try_into().unwrap();
            (epk, ciphertext)
        });
        let cmx = notes.map(|note| ExtractedNoteCommitment::from(note.commitment()).to_bytes());
        let mut leaves: Vec<Vec<u8>> = (0..OTHER_LEAVES)
            .map(|leaf| vec![leaf as u8; LEAF_BITS / BYTE_BITS])
            .collect();
        let mut positions = [0; NOTES];
        for index in 0..NOTES {
            if values[index] != 0 {
                positions[index] = leaves.len() as u32;
                let (epk, ciphertext) = &encrypted[index];
                leaves.push(
                    [
                        &cmx[index][..],
                        &notes[index].rho().to_bytes(),
                        epk,
                        ciphertext,
                    ]
                    .concat(),
                );
            }
        }
        change(&mut leaves[OTHER_LEAVES..]);
        let tree = closed_tree::ClosedTree::build(Pool::ORCHARD, &leaves);

        let nullifiers = notes.map(|note| {
            if note.value() == NoteValue::ZERO {
                psi_mask(&note)
            } else {
                note.nullifier(&fvk)
            }
        });
        let inputs = array::from_fn(|index| {
            let (epk, ciphertext) = encrypted[index];
            RecoveryInput {
                scope: Value::known(SCOPES[index]),
                epk: Value::known(pallas::Affine::from_bytes(&epk).unwrap()),
                ciphertext: Value::known(ciphertext),
                rho: Value::known(notes[index].rho().into_inner()),
                cmx: Value::known(cmx[index]),
                g_d: Value::known(notes[index].recipient().g_d().to_affine()),
                path: Some(if values[index] == 0 {
                    ClosedPath {
                        position: 0,
                        siblings: [None; DEPTH],
                    }
                } else {
                    tree.path(positions[index])
                }),
            }
        });
        let instance = RecoveryInstance {
            anchor: tree.root(),
            nullifiers,
            sighash: FIXTURE_SIGHASH,
            value_balance: ValueSum::from_raw(values.iter().sum::<u64>() as i64),
        };
        let circuit = OrchardRecovery {
            sk: Value::known(sk),
            inputs,
        };
        (circuit, instance)
    }

    fn prover(circuit: &OrchardRecovery, instance: &RecoveryInstance) -> MockProver<Fp> {
        MockProver::run(ROW_LOG, circuit, instance.to_halo2_instance()).unwrap()
    }

    fn verifies(circuit: &OrchardRecovery, instance: &RecoveryInstance) -> bool {
        prover(circuit, instance).verify().is_ok()
    }

    /// Whether the constraints reject the witness, and only the gate named `gate` does.
    fn only_gate_fails(prover: &MockProver<Fp>, gate: &str) -> bool {
        prover.verify().is_err_and(|failures| {
            failures.iter().all(|failure| {
                matches!(failure, VerifyFailure::ConstraintNotSatisfied { constraint, .. }
                    if format!("{constraint}").contains(gate))
            })
        })
    }

    #[test]
    fn recovers_notes_under_both_scopes() {
        let (circuit, instance) = fixture([9, 5]);
        prover(&circuit, &instance).assert_satisfied();
    }

    #[test]
    fn only_an_input_of_no_value_can_omit_membership() {
        for (values, accepted) in [([9, 0], true), ([9, 1], false)] {
            let (mut circuit, instance) = fixture(values);
            // The path of the second input no longer computes the anchor.
            circuit.inputs[1].path.as_mut().unwrap().position ^= 1 << 1;
            assert_eq!(verifies(&circuit, &instance), accepted, "{values:?}");
        }
    }

    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn a_leaf_must_hold_every_field_of_its_note() {
        for field in [LEAF_CMX, LEAF_RHO, LEAF_EPK, LEAF_CIPHERTEXT] {
            // The path of the first input opens to the anchor, but from a leaf that has
            // this field of the second note.
            let (circuit, instance) = fixture_with_leaves([9, 5], |leaves| {
                let [leaf, other] = leaves else {
                    unreachable!("both notes have a leaf")
                };
                leaf[field.clone()].copy_from_slice(&other[field.clone()]);
            });
            assert!(
                only_gate_fails(&prover(&circuit, &instance), ROOT_GATE),
                "{field:?}"
            );
        }
    }

    #[test]
    fn rejects_a_leaf_whose_commitment_does_not_open_to_its_ciphertext() {
        // The first leaf, and the witness for it, hold the commitment of the second note.
        let (mut circuit, instance) = fixture_with_leaves([9, 5], |leaves| {
            let [leaf, other] = leaves else {
                unreachable!("both notes have a leaf")
            };
            leaf[LEAF_CMX].copy_from_slice(&other[LEAF_CMX]);
        });
        circuit.inputs[0].cmx = circuit.inputs[1].cmx;
        assert!(only_copies_fail(&prover(&circuit, &instance)));
    }

    /// A recovery in which the bit `bit` of the first ciphertext is flipped, in the leaf
    /// and in the witness for it. ChaCha20 then flips that bit of the plaintext.
    fn fixture_with_flipped_plaintext(bit: usize) -> (OrchardRecovery, RecoveryInstance) {
        let (byte, mask) = (bit / BYTE_BITS, 1 << (bit % BYTE_BITS));
        let (mut circuit, instance) = fixture_with_leaves([9, 5], |leaves| {
            leaves[0][LEAF_CIPHERTEXT][byte] ^= mask;
        });
        let ciphertext = &mut circuit.inputs[0].ciphertext;
        *ciphertext = ciphertext.map(|mut ciphertext| {
            ciphertext[byte] ^= mask;
            ciphertext
        });
        (circuit, instance)
    }

    #[test]
    fn rejects_a_plaintext_with_another_lead_byte() {
        let (circuit, instance) = fixture_with_flipped_plaintext(LEAD_BYTE.start);
        assert!(only_copies_fail(&prover(&circuit, &instance)));
    }

    #[test]
    fn rejects_a_diversified_base_that_the_diversifier_does_not_hash_to() {
        // The witness keeps the base that the commitment opens to.
        let (circuit, instance) = fixture_with_flipped_plaintext(DIVERSIFIER.start);
        assert!(only_copies_fail(&prover(&circuit, &instance)));
    }

    /// The first note with its `psi` mask, and the second with its nullifier: what each
    /// input of the fixture of `[1, 0]` would reveal if it were of the other kind.
    fn claims_of_the_other_kind() -> [Nullifier; NOTES] {
        let (sk, [first, second]) = notes([1, 0]);
        let fvk = FullViewingKey::from(&sk);
        [psi_mask(&first), second.nullifier(&fvk)]
    }

    #[test]
    fn only_an_input_with_a_value_reveals_its_nullifier() {
        for (index, claim) in claims_of_the_other_kind().into_iter().enumerate() {
            let (circuit, mut instance) = fixture([1, 0]);
            instance.nullifiers[index] = claim;
            assert!(
                only_copies_fail(&prover(&circuit, &instance)),
                "input {index}"
            );
        }
    }

    /// A prover who lies about whether an input has a value, and follows the rules from
    /// there, reveals what an input of the other kind would. Only the gate of the bit
    /// rejects that.
    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn the_bit_of_an_input_without_value_follows_its_value() {
        // The inverse of one is one, and a lie flips its lowest bit. A zero inverse sets
        // the bit of the first input. A lie about the bit of the second clears it.
        let lies = ["inverse of a value", "no value"];
        for (index, (site, claim)) in lies.into_iter().zip(claims_of_the_other_kind()).enumerate() {
            let (circuit, mut instance) = fixture([1, 0]);
            instance.nullifiers[index] = claim;
            let run = || prover(&circuit, &instance);
            let (_, sites) = rigidity::sites(run);
            let mut named = sites.iter().enumerate().filter(|(_, name)| *name == site);
            let (assignment, _) = named.nth(index).expect("one site for each input");
            let (prover, lie) = rigidity::lie(assignment, run);
            assert!(lie.is_some());
            assert!(only_gate_fails(&prover, ZERO_GATE), "input {index}");
        }
    }

    #[test]
    fn rejects_a_note_under_the_other_scope() {
        let (mut circuit, instance) = fixture([9, 5]);
        circuit.inputs[0].scope = Value::known(Scope::Internal);
        assert!(!verifies(&circuit, &instance));
    }

    #[test]
    fn rejects_each_changed_limb_of_the_anchor() {
        let (circuit, instance) = fixture([9, 5]);
        for row in ROOT_ROW..NULLIFIER_ROW {
            let mut public = instance.to_halo2_instance();
            public[PRIMARY_COLUMN][row] += Fp::ONE;
            let prover = MockProver::run(ROW_LOG, &circuit, public).unwrap();
            assert!(only_gate_fails(&prover, ROOT_GATE), "row {row}");
        }
    }

    #[test]
    fn rejects_each_changed_nullifier_and_balance() {
        let (circuit, instance) = fixture([9, 5]);
        let mut public = instance.to_halo2_instance();
        let nullifiers = (NULLIFIER_ROW..PRIMARY_LEN).map(|row| (PRIMARY_COLUMN, row));
        let changed: Vec<_> = nullifiers.chain([(BALANCE_COLUMN, BALANCE_ROW)]).collect();
        for &(column, row) in &changed {
            public[column][row] -= Fp::ONE;
        }
        let failures = MockProver::run(ROW_LOG, &circuit, public)
            .unwrap()
            .verify()
            .unwrap_err();
        for (column, row) in changed {
            let copy = VerifyFailure::Permutation {
                column: (Any::Instance, column).into(),
                location: FailureLocation::OutsideRegion { row },
            };
            assert!(failures.contains(&copy), "column {column}, row {row}");
        }
    }

    /// Another value for the first assignment of each name is refused. The names of the
    /// curve map are left to its own tests, since most lies about them leave no witness.
    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn a_lie_about_a_value_of_each_name_is_refused() {
        let (circuit, instance) = fixture([9, 5]);
        let circuit = Passes::new(&circuit);
        let run = || MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance()).unwrap();
        let (_, sites) = rigidity::sites(run);
        let mut names = BTreeSet::new();
        for (assignment, name) in sites.iter().enumerate() {
            let of_the_curve_map = name.starts_with("SWU") || name.starts_with("isogeny");
            if !of_the_curve_map && names.insert(name) {
                let (prover, lie) = rigidity::lie(assignment, run);
                assert!(lie.is_some(), "no lie about {name}");
                assert!(prover.verify().is_err(), "a lie about {name}");
            }
        }
        assert!(names.len() > 1);
    }
}
