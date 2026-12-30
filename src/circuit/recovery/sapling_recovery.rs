//! A model of the [SaplingRecovery] statement, which moves Sapling notes out of the
//! closed Sapling pool when discrete logarithms on Jubjub are no longer hard to find.
//!
//! A Sapling note commitment is a Pedersen commitment, which then opens to any note.
//! The statement reads the note from its ciphertext instead, which the leaf of the note
//! in the closed pool's rehashed tree holds with the commitment and the ephemeral key.
//!
//! The circuit derives the spend authorizing key `ask` once: from a spending key, or by
//! one hardened step of ZIP 32 from a parent's extended spending key. A statement whose
//! balance is at most the public pre-quantum spend limit may take any `ask` instead.
//! For each input, the circuit:
//!
//! - takes a point whose multiple by the cofactor is `nk`, and derives `ivk` from `ak`
//!   and `nk`;
//! - derives the key of the note's ciphertext from `[8 ivk] epk` and `epk`, decrypts the
//!   first 52 bytes of the ciphertext with ChaCha20, and reads the lead byte, the
//!   diversifier, the value and `rseed` from them;
//! - derives the diversified base from the diversifier, `pk_d` from it and `ivk`, and
//!   `rcm` from `rseed` as the lead byte says, and recomputes the note commitment;
//! - checks the path of the leaf that holds `cmu`, `epk` and the 52 bytes, unless the
//!   note has no value;
//! - reveals the Sapling nullifier of the note, or `PRF^nfSaplingDummy` for a note
//!   without value.
//!
//! Jubjub is over a field other than the Pallas base field, so its arithmetic is on
//! limbs of that field ([`Edwards`]). Every hash, selection and comparison is in a
//! segment of the binary circuit. A segment reads each point that it hashes from its
//! coordinates below the modulus, and gives back the digits of each scalar that the
//! curve arithmetic multiplies by.
//!
//! Like the statement, the model does not check the memo, the authentication tag of
//! the ciphertext, or that `epk` derives from `rseed`. It differs from the statement in
//! two ways, which [`closed_tree`] explains:
//!
//! - The hash of the rehashed tree is BLAKE2s-256 and not BLAKE3, so the anchor is not
//!   the root that the book defines.
//! - It does not bound a position by that of the tree's last leaf.
//!
//! Like the statement, the model accepts the same note in both inputs, which counts its
//! value twice. The verifier has to refuse equal nullifiers.
//!
//! [SaplingRecovery]: https://zcash.github.io/pqzcash/interim-pq-protocol/shielded/sapling-recovery.html

use alloc::{string::String, vec, vec::Vec};
use core::{array, iter, ops::Range, slice};
use std::sync::OnceLock;

use ff::{Field, PrimeField};
use halo2_gadgets::{
    blake2b::binary::{hash, hash_256},
    utilities::{
        blake2s,
        chacha20::{self, keystream},
        edwards::{
            Edwards, EdwardsConfig, EdwardsPoint, FixedWindow, FIXED_WINDOW, VARIABLE_WINDOW,
        },
        foreign_field::{at_most, ForeignValue, LIMBS, LIMB_WIDTHS},
        reduction::CheckedWord,
    },
};
use halo2_proofs::{
    circuit::{
        binary::{AssignedBits, BinaryWire, Segment, SegmentInput, SegmentOutput, WordAdditions},
        Layouter, Region, SimpleFloorPlanner, Value,
    },
    plonk::{Advice, Circuit, Column, ConstraintSystem, Error},
};
use jubjub::{AffinePoint, ExtendedPoint, Fq, Fr};
use sapling::{
    constants::{
        CRH_IVK_PERSONALIZATION, GH_FIRST_BLOCK, KEY_DIVERSIFICATION_PERSONALIZATION,
        NOTE_COMMITMENT_RANDOMNESS_GENERATOR, NULLIFIER_POSITION_GENERATOR,
        PEDERSEN_HASH_CHUNKS_PER_GENERATOR, PEDERSEN_HASH_GENERATORS, PRF_NF_PERSONALIZATION,
        SPENDING_KEY_GENERATOR,
    },
    note_encryption::{COMPACT_NOTE_SIZE, KDF_SAPLING_PERSONALIZATION},
};

use super::{
    closed_tree::{self, ClosedPath, Digest, Pool, DEPTH},
    encode_balance, indexed,
    tree::{ROOT_LIMBS, ROOT_LIMB_BYTES},
    Cell, Config, Fp, BALANCE_COLUMN, FIELD_BYTES, INSTANCE_COLUMNS, KEY_BYTES, NOTES,
    NULLIFIER_ROW, PRIMARY_COLUMN, ROOT_ROW, SIGHASH_BYTES, SIGHASH_COLUMN, SIGHASH_WORDS,
    SIGHASH_WORD_BYTES, WORD_BITS,
};
use crate::{note::PRF_EXPAND_PERSONALIZATION, value::ValueSum};

const BYTE_BITS: usize = u8::BITS as usize;
/// The bits of the ciphertext that the leaf holds and the statement decrypts.
const CIPHERTEXT_BITS: usize = COMPACT_NOTE_SIZE * BYTE_BITS;
/// ChaCha20 words of keystream that cover the ciphertext.
const KEYSTREAM_WORDS: usize = CIPHERTEXT_BITS / chacha20::WORD_BITS;
/// The counter of the ChaCha20 block that encrypts the start of a note plaintext.
const FIRST_BLOCK: u32 = 1;
/// The cells that carry the ciphertext from the segment that decrypts it to the one that
/// hashes its leaf, and the bits of each.
const CIPHERTEXT_CELLS: usize = 4;
const CIPHERTEXT_CELL_BITS: usize = CIPHERTEXT_BITS / CIPHERTEXT_CELLS;

/// The bytes of a Sapling diversifier.
const DIVERSIFIER_BYTES: usize = 11;
// The fields of a note plaintext, as bit ranges.
const LEAD_BYTE: Range<usize> = 0..BYTE_BITS;
const DIVERSIFIER: Range<usize> = LEAD_BYTE.end..LEAD_BYTE.end + DIVERSIFIER_BYTES * BYTE_BITS;
const VALUE: Range<usize> = DIVERSIFIER.end..DIVERSIFIER.end + WORD_BITS;
const RSEED: Range<usize> = VALUE.end..CIPHERTEXT_BITS;
/// The bit of the lead byte that a plaintext from before ZIP 212 sets: its lead byte is
/// 1, and its `rseed` field holds `rcm` itself. The lead byte of one after is 2.
const BEFORE_ZIP_212_BIT: usize = 0;
const AFTER_ZIP_212_BIT: usize = 1;

const KEY_BITS: usize = KEY_BYTES * BYTE_BITS;
/// The bits of a hardened child index below its hardened bit.
const INDEX_BITS: usize = u32::BITS as usize - 1;
/// The parts of a key derivation's witness: a spending key, then the `ask`, `nsk`,
/// `ovk`, `dk` and chain code of a parent's extended spending key.
const KEY_PARTS: usize = 6;
/// Whether `ask` is taken as it is, and whether it derives from a spending key.
const KEY_FLAGS: usize = 2;
/// The flags, the parts, and the index.
const KEY_WITNESS_BITS: usize = KEY_FLAGS + KEY_PARTS * KEY_BITS + INDEX_BITS;

// The inputs of `PRF^expand` that the statement hashes.
const ASK_DOMAIN: u8 = 0x00;
const RCM_DOMAIN: u8 = 0x04;
const ZIP32_CHILD_DOMAIN: u8 = 0x11;
const ZIP32_ASK_DOMAIN: u8 = 0x13;

/// The personalization of `PRF^nfSaplingDummy`, which hashes what an input without value
/// reveals in place of a nullifier.
///
/// Such an input proves no membership, and its `nk` is a witness. Under `PRF^nfSapling`,
/// one who can find discrete logarithms could give it the `nk`, the commitment and the
/// position of a note of another key, and reveal the nullifier of that note, which its
/// owner could then not recover.
const DUMMY_NF_PERSONALIZATION: &[u8; 8] = b"ZcashDnf";

/// The bits of a scalar below the order of Jubjub's subgroup.
const SCALAR_BITS: usize = Fr::NUM_BITS as usize;
/// `CRH^ivk` keeps the low 251 bits of its hash.
const IVK_BITS: usize = 251;
/// The bits that `NoteCommit^Sapling` hashes: six of personalization, the value and two
/// encoded points.
const COMMIT_BITS: usize = 6 + WORD_BITS + 2 * FIELD_BYTES * BYTE_BITS;
/// A digit of a Pedersen hash holds two chunks of three bits.
const CHUNK_BITS: usize = FIXED_WINDOW / 2;
const COMMIT_DIGITS: usize = COMMIT_BITS / FIXED_WINDOW;
const SCALAR_DIGITS: usize = SCALAR_BITS / FIXED_WINDOW;
const POSITION_DIGITS: usize = DEPTH.div_ceil(FIXED_WINDOW);

/// The byte of a leaf where the ciphertext starts, after `cmu` and `epk`.
const LEAF_CIPHERTEXT: usize = 2 * FIELD_BYTES;
/// The bits of a leaf: `cmu`, `epk` and the start of the ciphertext.
const LEAF_BITS: usize = LEAF_CIPHERTEXT * BYTE_BITS + CIPHERTEXT_BITS;
const DIGEST_BITS: usize = blake2s_simd::OUTBYTES * BYTE_BITS;
const ROOT_LIMB_BITS: usize = ROOT_LIMB_BYTES * BYTE_BITS;

/// The pre-quantum spend limit is below 2^63.
const LIMIT_BITS: usize = 63;
/// The row of the limit in the primary column, after the anchor and the limbs of each
/// nullifier, which has as many as the anchor.
const LIMIT_ROW: usize = NULLIFIER_ROW + NOTES * ROOT_LIMBS;
const PRIMARY_LEN: usize = LIMIT_ROW + 1;

/// Every addition of a segment is a word addition. With no Hinoki prover here, nothing
/// bounds the commitment that they take.
const WORD_ADDITIONS: WordAdditions = WordAdditions {
    two_operand: usize::MAX,
    three_operand: usize::MAX,
};

/// How the spend authorizing key is derived.
#[derive(Clone)]
enum SpendAuthority {
    /// From a spending key.
    SpendingKey([u8; KEY_BYTES]),
    /// By one hardened step of ZIP 32 from the parts of a parent's extended spending key.
    Zip32 {
        ask: Fr,
        nsk: Fr,
        ovk: [u8; KEY_BYTES],
        dk: [u8; KEY_BYTES],
        chain_code: [u8; KEY_BYTES],
        /// The index of the child, whose hardened bit is set.
        index: u32,
    },
    /// The key itself. Only a statement within the pre-quantum spend limit takes it.
    Underived(Fr),
}

impl SpendAuthority {
    /// The witness of the key derivation, in the order of [`KEY_WITNESS_BITS`]. A key
    /// that is not derived from a parent leaves zeros in its parts, apart from `ask`.
    fn bits(&self) -> Vec<bool> {
        let mut parts = [[0; KEY_BYTES]; KEY_PARTS];
        let mut index = 0;
        match self {
            Self::SpendingKey(sk) => parts[0] = *sk,
            Self::Zip32 {
                ask,
                nsk,
                ovk,
                dk,
                chain_code,
                index: child,
            } => {
                parts[1..].copy_from_slice(&[ask.to_repr(), nsk.to_repr(), *ovk, *dk, *chain_code]);
                index = *child;
            }
            Self::Underived(ask) => parts[1] = ask.to_repr(),
        }
        let mut bits = vec![
            matches!(self, Self::Underived(_)),
            matches!(self, Self::SpendingKey(_)),
        ];
        bits.extend(byte_bits(parts.as_flattened()));
        bits.extend((0..INDEX_BITS).map(|bit| index >> bit & 1 != 0));
        bits
    }
}

/// The private inputs of one input of the statement.
struct RecoveryInput {
    /// A point whose multiple by the cofactor is `nk`.
    pre_nk: Value<AffinePoint>,
    epk: Value<AffinePoint>,
    /// The point that the hash of the diversifier encodes, whose multiple by the cofactor
    /// is the diversified base.
    hashed: Value<AffinePoint>,
    /// The first 52 bytes of the note's ciphertext.
    ciphertext: Value<[u8; COMPACT_NOTE_SIZE]>,
    path: Option<ClosedPath>,
}

/// The SaplingRecovery circuit, with its private inputs.
struct SaplingRecovery {
    /// The witness of the key derivation, as [`SpendAuthority::bits`] gives it.
    key_witness: Value<Vec<bool>>,
    inputs: [RecoveryInput; NOTES],
}

/// Configuration of the SaplingRecovery circuit.
#[derive(Clone)]
struct RecoveryConfig {
    /// The statement has no outputs.
    shared: Config<0>,
    edwards: EdwardsConfig<Fq>,
}

/// The bits of `bytes`, least significant first within each byte.
fn byte_bits(bytes: &[u8]) -> impl Iterator<Item = bool> + '_ {
    (0..bytes.len() * BYTE_BITS).map(|bit| bytes[bit / BYTE_BITS] >> (bit % BYTE_BITS) & 1 != 0)
}

/// The constant bits of `bytes`.
fn constant_bits(bytes: &[u8]) -> Vec<BinaryWire> {
    byte_bits(bytes).map(BinaryWire::constant).collect()
}

/// The complement of a wire.
fn not(wire: &BinaryWire) -> Result<BinaryWire, Error> {
    wire.clone().xor(&BinaryWire::constant(true))
}

/// Whether every one of `conditions` holds.
fn all(segment: &mut Segment<'_>, conditions: &[BinaryWire]) -> Result<BinaryWire, Error> {
    let mut hold = BinaryWire::constant(true);
    for condition in conditions {
        hold = segment.and(&hold, condition)?;
    }
    Ok(hold)
}

/// Whether two sequences of bits are equal.
fn equal(
    segment: &mut Segment<'_>,
    left: &[BinaryWire],
    right: &[BinaryWire],
) -> Result<BinaryWire, Error> {
    let same = left
        .iter()
        .zip(right)
        .map(|(left, right)| not(&left.clone().xor(right)?))
        .collect::<Result<Vec<_>, _>>()?;
    all(segment, &same)
}

/// `yes` where `condition` holds, and `no` elsewhere.
fn select(
    segment: &mut Segment<'_>,
    condition: &BinaryWire,
    yes: &[BinaryWire],
    no: &[BinaryWire],
) -> Result<Vec<BinaryWire>, Error> {
    yes.iter()
        .zip(no)
        .map(|(yes, no)| {
            let chosen = segment.and(condition, &yes.clone().xor(no)?)?;
            segment.derive(&chosen.xor(no)?)
        })
        .collect()
}

/// The bits of the byte `yes` where `condition` holds, and of `no` elsewhere.
fn select_byte(condition: &BinaryWire, yes: u8, no: u8) -> Result<Vec<BinaryWire>, Error> {
    (0..BYTE_BITS)
        .map(|bit| {
            let no_bit = BinaryWire::constant(no >> bit & 1 != 0);
            if (yes ^ no) >> bit & 1 == 0 {
                Ok(no_bit)
            } else {
                no_bit.xor(condition)
            }
        })
        .collect()
}

/// The sum of two integers of bits, least significant first, with a bit more than the
/// longer has.
fn add(
    segment: &mut Segment<'_>,
    left: &[BinaryWire],
    right: &[BinaryWire],
) -> Result<Vec<BinaryWire>, Error> {
    let zero = BinaryWire::constant(false);
    let mut carry = zero.clone();
    let mut sum = Vec::with_capacity(left.len().max(right.len()) + 1);
    for bit in 0..left.len().max(right.len()) {
        let (left, right) = (
            left.get(bit).unwrap_or(&zero),
            right.get(bit).unwrap_or(&zero),
        );
        let half = segment.derive(&left.clone().xor(right)?)?;
        sum.push(segment.derive(&half.clone().xor(&carry)?)?);
        // The majority of the three bits.
        let both = segment.and(left, right)?;
        carry = segment.assign(&both, [&carry, &half])?;
    }
    sum.push(carry);
    Ok(sum)
}

/// The sum, modulo the order of Jubjub's subgroup, of two scalars below it.
fn add_scalars(
    segment: &mut Segment<'_>,
    left: &[BinaryWire],
    right: &[BinaryWire],
) -> Result<Vec<BinaryWire>, Error> {
    let max = (-Fr::ONE).to_repr();
    let sum = add(segment, left, right)?;
    let below = at_most(segment, &sum, &max)?;
    // The order, taken from a power of two, is the complement of the largest scalar.
    let complement: Vec<_> = (0..sum.len())
        .map(|bit| {
            BinaryWire::constant(
                max.get(bit / BYTE_BITS)
                    .is_none_or(|byte| byte >> (bit % BYTE_BITS) & 1 == 0),
            )
        })
        .collect();
    let reduced = add(segment, &sum, &complement)?;
    select(
        segment,
        &below,
        &sum[..SCALAR_BITS],
        &reduced[..SCALAR_BITS],
    )
}

/// Whether the total of `values` is at most `limit`, which only an `underived` key is
/// held to.
fn within_limit(
    segment: &mut Segment<'_>,
    underived: &BinaryWire,
    [first, second]: [&[BinaryWire]; NOTES],
    limit: &[BinaryWire],
) -> Result<BinaryWire, Error> {
    let total = add(segment, first, second)?;
    // The total is over the limit when its sum with the limit's complement carries.
    let mut complement = limit.iter().map(not).collect::<Result<Vec<_>, _>>()?;
    complement.resize(total.len(), BinaryWire::constant(true));
    let sum = add(segment, &total, &complement)?;
    not(&segment.and(underived, &sum[total.len()])?)
}

/// The inputs of a segment, read in order.
struct Reader<'a>(slice::Iter<'a, AssignedBits>);

impl<'a> Reader<'a> {
    /// A reader of `inputs` from the first.
    fn new(inputs: &'a [AssignedBits]) -> Self {
        Self(inputs.iter())
    }

    /// The bits of the next input.
    fn bits(&mut self) -> Result<&'a [BinaryWire], Error> {
        self.0
            .next()
            .map(|bits| &bits[..])
            .ok_or(Error::BinaryCircuit(
                "a segment has an input for each value",
            ))
    }

    /// The bits of the next `count` inputs, in turn.
    fn concat(&mut self, count: usize) -> Result<Vec<BinaryWire>, Error> {
        let mut bits = Vec::new();
        for _ in 0..count {
            bits.extend_from_slice(self.bits()?);
        }
        Ok(bits)
    }

    /// The encoding of the next point, as [`encoding`] gives it: `v`, and then the sign
    /// of `u`.
    fn point(&mut self) -> Result<Vec<BinaryWire>, Error> {
        let sign = self.bits()?[0].clone();
        let mut encoding = self.concat(LIMBS)?;
        encoding.push(sign);
        Ok(encoding)
    }
}

/// A point with its coordinates below the modulus.
struct Encoded {
    u: ForeignValue,
    v: ForeignValue,
}

/// The inputs of a segment that hold `value`, a coordinate below the modulus.
fn coordinate<'a>(
    name: &'a dyn Fn() -> String,
    value: &'a ForeignValue,
) -> impl Iterator<Item = SegmentInput<'a, Fp>> {
    value
        .limbs()
        .iter()
        .zip(LIMB_WIDTHS)
        .map(move |(limb, width)| SegmentInput::from_cell(name, limb, width))
}

/// The inputs of a segment that hold the encoding of `point`: the low limb of `u`, whose
/// low bit is its sign, then `v`.
fn encoding<'a>(
    name: &'a dyn Fn() -> String,
    point: &'a Encoded,
) -> impl Iterator<Item = SegmentInput<'a, Fp>> {
    iter::once(SegmentInput::from_cell(
        name,
        &point.u.limbs()[0],
        LIMB_WIDTHS[0],
    ))
    .chain(coordinate(name, &point.v))
}

/// The outputs of a segment, assigned to consecutive rows of one column.
struct Rows<'a, 'r> {
    region: &'a mut Region<'r, Fp>,
    column: Column<Advice>,
    offset: usize,
}

impl Rows<'_, '_> {
    /// The cell of `bits`.
    fn cell(&mut self, bits: &AssignedBits) -> Result<Cell, Error> {
        self.offset += 1;
        self.region
            .assign_advice_from_bits(|| "segment output", self.column, self.offset - 1, bits)
    }

    /// The cells of `bits` in pieces of `width` bits, the last of which may be short.
    fn chunks(&mut self, bits: &AssignedBits, width: usize) -> Result<Vec<Cell>, Error> {
        (0..bits.len().div_ceil(width))
            .map(|chunk| {
                let range = chunk * width..bits.len().min((chunk + 1) * width);
                let piece = bits
                    .get(range)
                    .ok_or(Error::BinaryCircuit("a segment output has its bits"))?;
                self.cell(&piece)
            })
            .collect()
    }

    /// The words of `bits`, which has whole words.
    fn words<const N: usize>(&mut self, bits: &AssignedBits) -> Result<[CheckedWord; N], Error> {
        let words = (0..N)
            .map(|word| {
                let piece = bits
                    .get(word * WORD_BITS..(word + 1) * WORD_BITS)
                    .ok_or(Error::BinaryCircuit("a segment output has whole words"))?;
                self.offset += 1;
                CheckedWord::from_bits(
                    self.region,
                    || "segment word",
                    self.column,
                    self.offset - 1,
                    &piece,
                )
            })
            .collect::<Result<Vec<_>, _>>()?;
        Ok(words
            .try_into()
            .unwrap_or_else(|_| unreachable!("one word for each index")))
    }

    /// Constrain the bit of `bits` to be one.
    fn holds(&mut self, bits: &AssignedBits) -> Result<(), Error> {
        let cell = self.cell(bits)?;
        self.region.constrain_constant(cell.cell(), Fp::ONE)
    }
}

/// Assign the outputs of a segment with `assign`.
fn assign_outputs<T>(
    config: &RecoveryConfig,
    mut layouter: impl Layouter<Fp>,
    assign: impl Fn(&mut Rows<'_, '_>) -> Result<T, Error>,
) -> Result<T, Error> {
    let column = config.shared.root.computed;
    layouter.assign_region(
        || "segment outputs",
        |mut region| {
            assign(&mut Rows {
                region: &mut region,
                column,
                offset: 0,
            })
        },
    )
}

/// An output of a segment.
fn output(name: &'static str, bits: &[BinaryWire]) -> SegmentOutput {
    SegmentOutput::new(move || name.into(), bits)
}

/// The constant `d` of Jubjub.
fn edwards_d() -> Fq {
    -(Fq::from(10240) * Fq::from(10241).invert().expect("nonzero"))
}

/// The window whose digit `i` selects `points[i]`.
fn window(points: &mut [ExtendedPoint]) -> FixedWindow {
    let points: Vec<_> = jubjub::batch_normalize(points)
        .map(|point| (point.get_u(), point.get_v()))
        .collect();
    FixedWindow::new(edwards_d(), &points)
}

/// The windows of the multiples of `base` by a scalar of `count` digits.
fn multiples(base: ExtendedPoint, count: usize) -> Vec<FixedWindow> {
    // The base of a digit is that of the digit before, times the number of points of a
    // window.
    let next = |base: &ExtendedPoint| Some((0..FIXED_WINDOW).fold(*base, |base, _| base.double()));
    iter::successors(Some(base), next)
        .take(count)
        .map(|base| {
            let mut points: Vec<_> =
                iter::successors(Some(ExtendedPoint::identity()), |point| Some(point + base))
                    .take(1 << FIXED_WINDOW)
                    .collect();
            window(&mut points)
        })
        .collect()
}

/// The windows of a Pedersen hash of `count` digits, each of two chunks.
fn pedersen(count: usize) -> Vec<FixedWindow> {
    // The base of a chunk is its generator's multiple by 16 for each chunk before it in
    // its segment.
    let bases: Vec<ExtendedPoint> = PEDERSEN_HASH_GENERATORS
        .iter()
        .flat_map(|generator| {
            iter::successors(Some(ExtendedPoint::from(*generator)), |base| {
                Some((0..=CHUNK_BITS).fold(*base, |base, _| base.double()))
            })
            .take(PEDERSEN_HASH_CHUNKS_PER_GENERATOR)
        })
        .take(2 * count)
        .collect();
    // A chunk of bits `(a, b, c)` encodes `(1 + a + 2 b) (1 - 2 c)`.
    let term = |base: ExtendedPoint, chunk: usize| {
        let multiple = (0..=chunk & 3).fold(ExtendedPoint::identity(), |sum, _| sum + base);
        if chunk & 4 == 0 {
            multiple
        } else {
            -multiple
        }
    };
    bases
        .as_chunks::<2>()
        .0
        .iter()
        .map(|&[first, second]| {
            let mut points: Vec<_> = (0..1 << FIXED_WINDOW)
                .map(|digit| term(first, digit & 7) + term(second, digit >> CHUNK_BITS))
                .collect();
            window(&mut points)
        })
        .collect()
}

/// The fixed points of the statement, as the windows of the sums that select them.
struct Bases {
    /// `[ask] G`.
    spend: Vec<FixedWindow>,
    /// `NoteCommit^Sapling`: the Pedersen hash, and then `[rcm] R`.
    commit: Vec<FixedWindow>,
    /// `[pos] J`.
    position: Vec<FixedWindow>,
}

impl Bases {
    /// The windows, which are built once.
    fn get() -> &'static Self {
        static BASES: OnceLock<Bases> = OnceLock::new();
        BASES.get_or_init(|| {
            let mut commit = pedersen(COMMIT_DIGITS);
            commit.extend(multiples(
                NOTE_COMMITMENT_RANDOMNESS_GENERATOR.into(),
                SCALAR_DIGITS,
            ));
            Self {
                spend: multiples(SPENDING_KEY_GENERATOR.into(), SCALAR_DIGITS),
                commit,
                position: multiples(NULLIFIER_POSITION_GENERATOR.into(), POSITION_DIGITS),
            }
        })
    }
}

/// The multiple of a point by the cofactor of Jubjub.
fn clear_cofactor(
    edwards: &Edwards<Fq>,
    mut layouter: impl Layouter<Fp>,
    point: &EdwardsPoint,
) -> Result<EdwardsPoint, Error> {
    let mut point = point.clone();
    for _ in 0..3 {
        point = edwards.double(layouter.namespace(|| "double"), &point)?;
    }
    Ok(point)
}

/// The coordinates of a point below the modulus.
fn encode(
    edwards: &Edwards<Fq>,
    mut layouter: impl Layouter<Fp>,
    point: &EdwardsPoint,
) -> Result<Encoded, Error> {
    Ok(Encoded {
        u: edwards.canonical(layouter.namespace(|| "u"), point.u())?,
        v: edwards.canonical(layouter.namespace(|| "v"), point.v())?,
    })
}

/// Witness a point by its coordinates below the modulus.
fn witness_encoded(
    edwards: &Edwards<Fq>,
    mut layouter: impl Layouter<Fp>,
    point: Value<AffinePoint>,
) -> Result<(EdwardsPoint, Encoded), Error> {
    let u = edwards.canonical_coordinate(layouter.namespace(|| "u"), point.map(|p| p.get_u()))?;
    let v = edwards.canonical_coordinate(layouter.namespace(|| "v"), point.map(|p| p.get_v()))?;
    let point = edwards.point(layouter.namespace(|| "point"), u.clone(), v.clone())?;
    Ok((point, Encoded { u, v }))
}

/// What the segment of an input's address gives back.
struct Viewed {
    ivk: Vec<Cell>,
    position: Vec<Cell>,
}

/// What the segment that decrypts an input gives back.
struct Decrypted {
    value: Cell,
    rcm: [CheckedWord; 8],
    ciphertext: Vec<Cell>,
}

impl SaplingRecovery {
    /// Derive `ask` and return the encoding of `ak`, and a cell that is one if `ask` is
    /// taken as it is.
    fn derive_ak(
        &self,
        config: &RecoveryConfig,
        edwards: &Edwards<Fq>,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(Encoded, Cell), Error> {
        let reduction = &config.shared.reduction;
        let witness = |bit: usize| self.key_witness.as_ref().map(|bits| bits[bit]);
        let inputs = [SegmentInput::from_witness(
            &|| "key witness".into(),
            KEY_WITNESS_BITS,
            &witness,
        )];
        let outputs = layouter.assign_segment(
            || "sapling_key_derivation",
            WORD_ADDITIONS,
            &inputs,
            |mut segment, inputs| {
                let witness = Reader::new(inputs).bits()?;
                let (flags, rest) = witness.split_at(KEY_FLAGS);
                let (parts, index) = rest.split_at(KEY_PARTS * KEY_BITS);
                let [underived, from_spending_key] = [&flags[0], &flags[1]];
                let part = |part: usize| &parts[part * KEY_BITS..(part + 1) * KEY_BITS];
                let [sk, ask, nsk, ovk, dk, chain_code] = array::from_fn(part);
                let order = (-Fr::ONE).to_repr();
                let ask_in_range = at_most(&mut segment, ask, &order)?;
                let nsk_in_range = at_most(&mut segment, nsk, &order)?;

                // One step of ZIP 32 from the parent's key.
                let index: Vec<_> = index
                    .iter()
                    .cloned()
                    .chain(iter::once(BinaryWire::constant(true)))
                    .collect();
                let parent = [
                    chain_code,
                    &constant_bits(&[ZIP32_CHILD_DOMAIN]),
                    ask,
                    nsk,
                    ovk,
                    dk,
                    &index,
                ]
                .concat();
                let i = hash(&mut segment, PRF_EXPAND_PERSONALIZATION, &parent)?;

                // One hash gives `ask` in both derivations.
                let key = select(
                    &mut segment,
                    from_spending_key,
                    sk,
                    &i.as_flattened()[..KEY_BITS],
                )?;
                let zip32 = not(from_spending_key)?;
                let domain = select_byte(&zip32, ZIP32_ASK_DOMAIN, ASK_DOMAIN)?;
                let digest = hash(
                    &mut segment,
                    PRF_EXPAND_PERSONALIZATION,
                    &[key, domain].concat(),
                )?;
                let hold = all(&mut segment, &[ask_in_range, nsk_in_range])?;
                Ok(vec![
                    output("ask digest", digest.as_flattened()),
                    output("parent ask", ask),
                    output("underived", slice::from_ref(underived)),
                    output("zip32", slice::from_ref(&zip32)),
                    output("conditions", &[hold]),
                ])
            },
        )?;
        let [digest, ask, underived, zip32, hold] = &outputs[..] else {
            return Err(Error::BinaryCircuit("a key derivation has five outputs"));
        };
        let (digest, ask, underived, zip32) =
            assign_outputs(config, layouter.namespace(|| "key derivation"), |rows| {
                rows.holds(hold)?;
                Ok((
                    rows.words::<8>(digest)?,
                    rows.chunks(ask, WORD_BITS)?,
                    rows.cell(underived)?,
                    rows.cell(zip32)?,
                ))
            })?;

        // The derived `ask` is the reduced hash, plus the parent's `ask` in ZIP 32.
        let reduced = reduction.reduce::<Fr>(layouter.namespace(|| "reduce ask"), &digest)?;
        let mut inputs: Vec<_> = reduced
            .iter()
            .map(|word| SegmentInput::from_cell(&|| "reduced hash".into(), word, WORD_BITS))
            .collect();
        inputs.extend(
            ask.iter()
                .map(|word| SegmentInput::from_cell(&|| "parent ask".into(), word, WORD_BITS)),
        );
        inputs.push(SegmentInput::from_cell(
            &|| "underived".into(),
            &underived,
            1,
        ));
        inputs.push(SegmentInput::from_cell(&|| "zip32".into(), &zip32, 1));
        let outputs = layouter.assign_segment(
            || "sapling_ask",
            WORD_ADDITIONS,
            &inputs,
            |mut segment, inputs| {
                let mut inputs = Reader::new(inputs);
                let reduced = inputs.concat(LIMBS)?;
                let ask = inputs.concat(LIMBS)?;
                let underived = inputs.bits()?[0].clone();
                let zip32 = inputs.bits()?[0].clone();
                let addend = ask[..SCALAR_BITS]
                    .iter()
                    .map(|bit| segment.and(bit, &zip32))
                    .collect::<Result<Vec<_>, _>>()?;
                let derived = add_scalars(&mut segment, &reduced[..SCALAR_BITS], &addend)?;
                let ask = select(&mut segment, &underived, &ask[..SCALAR_BITS], &derived)?;
                Ok(vec![output("ask", &ask)])
            },
        )?;
        let digits = assign_outputs(config, layouter.namespace(|| "ask digits"), |rows| {
            rows.chunks(&outputs[0], FIXED_WINDOW)
        })?;

        let ak = edwards.fixed_sum(layouter.namespace(|| "ak"), &Bases::get().spend, &digits)?;
        // A multiple of a generator of the subgroup has small order only if it is the
        // identity, which an `ask` of zero gives.
        edwards.nonzero(layouter.namespace(|| "ak is not the identity"), ak.u())?;
        Ok((
            encode(edwards, layouter.namespace(|| "encoded ak"), &ak)?,
            underived,
        ))
    }

    /// Derive the key and recover the inputs of `indices`, each with its public nullifier.
    /// Return a cell that is one if `ask` is taken as it is, and the value of each input.
    fn recover_inputs(
        &self,
        config: &RecoveryConfig,
        layouter: &mut impl Layouter<Fp>,
        indices: Range<usize>,
    ) -> Result<(Cell, Vec<Cell>), Error> {
        let shared = &config.shared;
        shared.input_hashes[0].load_table(layouter)?;
        shared.curve.load(layouter)?;
        let edwards = config
            .edwards
            .load(layouter.namespace(|| "Jubjub constants"))?;
        let (ak, underived) = self.derive_ak(config, &edwards, layouter.namespace(|| "ak"))?;

        let mut values = Vec::with_capacity(indices.len());
        for index in indices {
            let (nullifier, value) = self.inputs[index].recover(
                config,
                &edwards,
                layouter.namespace(|| indexed("input", index)),
                index,
                &ak,
            )?;
            for (limb, cell) in nullifier.iter().enumerate() {
                let row = NULLIFIER_ROW + index * ROOT_LIMBS + limb;
                layouter.constrain_instance(cell.cell(), shared.primary, row)?;
            }
            values.push(value);
        }
        Ok((underived, values))
    }
}

impl RecoveryInput {
    /// Recover the input under `ak`, and return the limbs of its nullifier and its value.
    /// `index` is the index of the input, counted from zero.
    fn recover(
        &self,
        config: &RecoveryConfig,
        edwards: &Edwards<Fq>,
        mut layouter: impl Layouter<Fp>,
        index: usize,
        ak: &Encoded,
    ) -> Result<([Cell; ROOT_LIMBS], Cell), Error> {
        let shared = &config.shared;
        let bases = Bases::get();

        // `nk` is in the subgroup.
        let pre_nk = self.pre_nk;
        let u = edwards.coordinate(layouter.namespace(|| "pre_nk u"), pre_nk.map(|p| p.get_u()))?;
        let v = edwards.coordinate(layouter.namespace(|| "pre_nk v"), pre_nk.map(|p| p.get_v()))?;
        let pre_nk = edwards.point(layouter.namespace(|| "pre_nk"), u, v)?;
        let nk = clear_cofactor(edwards, layouter.namespace(|| "nk"), &pre_nk)?;
        let nk = encode(edwards, layouter.namespace(|| "encoded nk"), &nk)?;

        // `ivk = CRH^ivk(ak, nk)`, with the bits of the position.
        let position = |bit: usize| match &self.path {
            Some(path) => Value::known(path.position >> bit & 1 != 0),
            None => Value::unknown(),
        };
        let mut inputs: Vec<_> = encoding(&|| "ak".into(), ak)
            .chain(encoding(&|| "nk".into(), &nk))
            .collect();
        inputs.push(SegmentInput::from_witness(
            &|| "position".into(),
            DEPTH,
            &position,
        ));
        let outputs = layouter.assign_segment(
            || indexed("sapling_ivk", index),
            WORD_ADDITIONS,
            &inputs,
            |mut segment, inputs| {
                let mut inputs = Reader::new(inputs);
                let message = [inputs.point()?, inputs.point()?].concat();
                let personalization = blake2s::personalization(CRH_IVK_PERSONALIZATION);
                let ivk = blake2s::hash(&mut segment, &personalization, &message)?;
                Ok(vec![
                    output("ivk", &ivk.as_flattened()[..IVK_BITS]),
                    output("position", inputs.bits()?),
                ])
            },
        )?;
        let viewed = assign_outputs(config, layouter.namespace(|| "ivk digits"), |rows| {
            Ok(Viewed {
                ivk: rows.chunks(&outputs[0], VARIABLE_WINDOW)?,
                position: rows.chunks(&outputs[1], FIXED_WINDOW)?,
            })
        })?;

        // The shared secret that encrypts the note, and the point that the hash of the
        // diversifier encodes.
        let (epk_point, epk) = witness_encoded(edwards, layouter.namespace(|| "epk"), self.epk)?;
        let secret = edwards.mul(layouter.namespace(|| "[ivk] epk"), &epk_point, &viewed.ivk)?;
        let secret = clear_cofactor(edwards, layouter.namespace(|| "shared secret"), &secret)?;
        let secret = encode(
            edwards,
            layouter.namespace(|| "encoded shared secret"),
            &secret,
        )?;
        let (hashed_point, hashed) =
            witness_encoded(edwards, layouter.namespace(|| "hashed"), self.hashed)?;

        let ciphertext = |bit| {
            self.ciphertext
                .map(|c| c[bit / BYTE_BITS] >> (bit % BYTE_BITS) & 1 != 0)
        };
        let mut inputs: Vec<_> = encoding(&|| "epk".into(), &epk)
            .chain(encoding(&|| "shared secret".into(), &secret))
            .chain(encoding(&|| "hashed diversifier".into(), &hashed))
            .collect();
        inputs.push(SegmentInput::from_witness(
            &|| "ciphertext".into(),
            CIPHERTEXT_BITS,
            &ciphertext,
        ));
        let outputs = layouter.assign_segment(
            || indexed("sapling_note", index),
            WORD_ADDITIONS,
            &inputs,
            |mut segment, inputs| {
                let mut inputs = Reader::new(inputs);
                let epk = inputs.point()?;
                let secret = inputs.point()?;
                let hashed = inputs.point()?;
                let ciphertext = inputs.bits()?;

                let key = hash_256(
                    &mut segment,
                    KDF_SAPLING_PERSONALIZATION,
                    &[secret, epk].concat(),
                )?;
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

                // The lead byte is 1 or 2.
                let lead = &plaintext[LEAD_BYTE];
                let before = lead[BEFORE_ZIP_212_BIT].clone();
                let mut conditions = vec![before.clone().xor(&lead[AFTER_ZIP_212_BIT])?];
                for bit in &lead[AFTER_ZIP_212_BIT + 1..] {
                    conditions.push(not(bit)?);
                }

                // The hash of the diversifier encodes the witnessed point.
                let message =
                    [&constant_bits(GH_FIRST_BLOCK)[..], &plaintext[DIVERSIFIER]].concat();
                let personalization = blake2s::personalization(KEY_DIVERSIFICATION_PERSONALIZATION);
                let digest = blake2s::hash(&mut segment, &personalization, &message)?;
                conditions.push(equal(&mut segment, digest.as_flattened(), &hashed)?);

                // `rcm` is the `rseed` field itself before ZIP 212, which has to be a
                // scalar, and a hash of it after.
                let rseed = &plaintext[RSEED];
                let message = [rseed, &constant_bits(&[RCM_DOMAIN])].concat();
                let digest = hash(&mut segment, PRF_EXPAND_PERSONALIZATION, &message)?;
                let mut field = rseed.to_vec();
                field.resize(2 * KEY_BITS, BinaryWire::constant(false));
                let integer = select(&mut segment, &before, &field, digest.as_flattened())?;
                let in_range = at_most(&mut segment, rseed, &(-Fr::ONE).to_repr())?;
                let out_of_range = segment.and(&before, &not(&in_range)?)?;
                conditions.push(not(&out_of_range)?);

                let hold = all(&mut segment, &conditions)?;
                Ok(vec![
                    output("value", &plaintext[VALUE]),
                    output("rcm integer", &integer),
                    output("ciphertext", ciphertext),
                    output("conditions", &[hold]),
                ])
            },
        )?;
        let decrypted = assign_outputs(config, layouter.namespace(|| "decrypted note"), |rows| {
            rows.holds(&outputs[3])?;
            Ok(Decrypted {
                value: rows.cell(&outputs[0])?,
                rcm: rows.words::<8>(&outputs[1])?,
                ciphertext: rows.chunks(&outputs[2], CIPHERTEXT_CELL_BITS)?,
            })
        })?;

        // The diversified base, and the address under `ivk`. The address is in the
        // subgroup, so `ivk` is not zero if `pk_d` is not the identity.
        let g_d = clear_cofactor(edwards, layouter.namespace(|| "gd"), &hashed_point)?;
        edwards.nonzero(layouter.namespace(|| "gd is not the identity"), g_d.u())?;
        let pk_d = edwards.mul(layouter.namespace(|| "[ivk] gd"), &g_d, &viewed.ivk)?;
        edwards.nonzero(layouter.namespace(|| "ivk is not zero"), pk_d.u())?;
        let g_d = encode(edwards, layouter.namespace(|| "encoded gd"), &g_d)?;
        let pk_d = encode(edwards, layouter.namespace(|| "encoded pkd"), &pk_d)?;
        let rcm = shared
            .reduction
            .reduce::<Fr>(layouter.namespace(|| "rcm"), &decrypted.rcm)?;

        // The digits of `NoteCommit^Sapling`: those of the Pedersen hash of the note,
        // then those of `rcm`.
        let mut inputs = vec![SegmentInput::from_cell(
            &|| "value".into(),
            &decrypted.value,
            WORD_BITS,
        )];
        inputs.extend(encoding(&|| "g_d".into(), &g_d).chain(encoding(&|| "pk_d".into(), &pk_d)));
        inputs.extend(
            rcm.iter()
                .map(|word| SegmentInput::from_cell(&|| "rcm".into(), word, WORD_BITS)),
        );
        let outputs = layouter.assign_segment(
            || indexed("sapling_commitment_digits", index),
            WORD_ADDITIONS,
            &inputs,
            |_, inputs| {
                let mut inputs = Reader::new(inputs);
                let personalization = vec![BinaryWire::constant(true); FIXED_WINDOW];
                let value = inputs.bits()?.to_vec();
                let message = [personalization, value, inputs.point()?, inputs.point()?].concat();
                let rcm = inputs.concat(LIMBS)?;
                Ok(vec![
                    output("message", &message),
                    output("rcm", &rcm[..SCALAR_BITS]),
                ])
            },
        )?;
        let commit = assign_outputs(config, layouter.namespace(|| "commitment digits"), |rows| {
            let mut digits = rows.chunks(&outputs[0], FIXED_WINDOW)?;
            digits.extend(rows.chunks(&outputs[1], FIXED_WINDOW)?);
            Ok(digits)
        })?;
        let cm = edwards.fixed_sum(layouter.namespace(|| "NoteCommit"), &bases.commit, &commit)?;
        let cmu = edwards.canonical(layouter.namespace(|| "cmu"), cm.u())?;

        // `rho` is the mixing Pedersen hash of the commitment and the position.
        let mask = edwards.fixed_sum(
            layouter.namespace(|| "[pos] J"),
            &bases.position,
            &viewed.position,
        )?;
        let mask = edwards.operand(layouter.namespace(|| "mask"), &mask)?;
        let rho = edwards.add(layouter.namespace(|| "rho"), &cm, &mask)?;
        let rho = encode(edwards, layouter.namespace(|| "encoded rho"), &rho)?;

        // The leaf, its path, and the nullifier.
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
                move |bit: usize| match &self.path {
                    Some(path) => {
                        let sibling = path.siblings[layer].unwrap_or_default();
                        Value::known(sibling[bit / BYTE_BITS] >> (bit % BYTE_BITS) & 1 != 0)
                    }
                    None => Value::unknown(),
                }
            })
            .collect();
        let ciphertext = decrypted.ciphertext.iter().map(|cell| {
            SegmentInput::from_cell(&|| "ciphertext".into(), cell, CIPHERTEXT_CELL_BITS)
        });
        let mut inputs: Vec<_> = coordinate(&|| "cmu".into(), &cmu)
            .chain(encoding(&|| "epk".into(), &epk))
            .chain(ciphertext)
            .chain(encoding(&|| "nk".into(), &nk))
            .chain(encoding(&|| "rho".into(), &rho))
            .collect();
        inputs.push(SegmentInput::from_cell(
            &|| "value".into(),
            &decrypted.value,
            WORD_BITS,
        ));
        // The position and the siblings have no name of their own: each layer of the path
        // names its position bit and its sibling.
        for (digit, cell) in viewed.position.iter().enumerate() {
            let width = FIXED_WINDOW.min(DEPTH - digit * FIXED_WINDOW);
            inputs.push(SegmentInput::from_cell(&String::new, cell, width));
        }
        for (has, sibling) in has_sibling.iter().zip(&sibling) {
            inputs.push(SegmentInput::from_witness(&String::new, 1, has));
            inputs.push(SegmentInput::from_witness(
                &String::new,
                DIGEST_BITS,
                sibling,
            ));
        }
        let outputs = layouter.assign_segment(
            || indexed("sapling_nullifier", index),
            WORD_ADDITIONS,
            &inputs,
            |mut segment, inputs| {
                let mut inputs = Reader::new(inputs);
                let mut cmu = inputs.concat(LIMBS)?;
                cmu.push(BinaryWire::constant(false));
                let epk = inputs.point()?;
                let ciphertext = inputs.concat(CIPHERTEXT_CELLS)?;
                let nk = inputs.point()?;
                let rho = inputs.point()?;
                let value = inputs.bits()?;
                let position = inputs.concat(POSITION_DIGITS)?;
                let siblings = (0..DEPTH)
                    .map(|_| {
                        let has = inputs.bits()?[0].clone();
                        let bits = inputs.bits()?;
                        let words = array::from_fn(|word| {
                            array::from_fn(|bit| bits[word * closed_tree::WORD_BITS + bit].clone())
                        });
                        Ok((has, words))
                    })
                    .collect::<Result<Vec<_>, Error>>()?;

                let leaf = [cmu, epk, ciphertext].concat();
                debug_assert_eq!(leaf.len(), LEAF_BITS);
                let root =
                    closed_tree::root(&mut segment, Pool::SAPLING, &leaf, &position, &siblings)?;

                // An input without value takes `DUMMY_NF_PERSONALIZATION`.
                let no_value = at_most(&mut segment, value, &[])?;
                let mut personalization = blake2s::personalization(PRF_NF_PERSONALIZATION);
                let dummy = byte_bits(DUMMY_NF_PERSONALIZATION);
                for ((bit, wire), dummy) in byte_bits(PRF_NF_PERSONALIZATION)
                    .zip(personalization.iter_mut())
                    .zip(dummy)
                {
                    if bit != dummy {
                        *wire = wire.clone().xor(&no_value)?;
                    }
                }
                let nullifier = blake2s::hash(&mut segment, &personalization, &[nk, rho].concat())?;
                Ok(vec![
                    output("root", root.as_flattened()),
                    output("nullifier", nullifier.as_flattened()),
                ])
            },
        )?;
        let (root, nullifier) =
            assign_outputs(config, layouter.namespace(|| "nullifier"), |rows| {
                let root = rows.chunks(&outputs[0], ROOT_LIMB_BITS)?;
                let nullifier = rows.chunks(&outputs[1], ROOT_LIMB_BITS)?;
                Ok((root, nullifier))
            })?;
        let limbs = |cells: Vec<Cell>| -> Result<[Cell; ROOT_LIMBS], Error> {
            cells
                .try_into()
                .map_err(|_| Error::BinaryCircuit("a digest has the limbs of a root"))
        };
        let root = limbs(root)?;
        shared.root.require_anchor(
            layouter.namespace(|| "recovery root"),
            &root,
            &decrypted.value,
        )?;
        Ok((limbs(nullifier)?, decrypted.value))
    }
}

impl Circuit<Fp> for SaplingRecovery {
    type Config = RecoveryConfig;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        Self {
            key_witness: Value::unknown(),
            inputs: array::from_fn(|_| RecoveryInput {
                pre_nk: Value::unknown(),
                epk: Value::unknown(),
                hashed: Value::unknown(),
                ciphertext: Value::unknown(),
                path: None,
            }),
        }
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        RecoveryConfig {
            shared: Config::configure::<false>(meta),
            edwards: EdwardsConfig::configure(meta, edwards_d()),
        }
    }

    fn synthesize(
        &self,
        config: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        let shared = &config.shared;
        let (underived, values) = self.recover_inputs(&config, &mut layouter, 0..NOTES)?;

        // An `ask` that is not derived takes at most the limit out of the pool.
        let limit = layouter.assign_region(
            || "pre-quantum spend limit",
            |mut region| {
                region.assign_advice_from_instance(
                    || "limit",
                    shared.primary,
                    LIMIT_ROW,
                    shared.root.computed,
                    0,
                )
            },
        )?;
        let mut inputs = vec![SegmentInput::from_cell(
            &|| "underived".into(),
            &underived,
            1,
        )];
        inputs.extend(
            values
                .iter()
                .map(|value| SegmentInput::from_cell(&|| "value".into(), value, WORD_BITS)),
        );
        inputs.push(SegmentInput::from_cell(
            &|| "limit".into(),
            &limit,
            LIMIT_BITS,
        ));
        let outputs = layouter.assign_segment(
            || "sapling_spend_limit",
            WORD_ADDITIONS,
            &inputs,
            |mut segment, inputs| {
                let mut inputs = Reader::new(inputs);
                let underived = inputs.bits()?[0].clone();
                let values = [inputs.bits()?, inputs.bits()?];
                let within = within_limit(&mut segment, &underived, values, inputs.bits()?)?;
                Ok(vec![output("within the limit", &[within])])
            },
        )?;
        assign_outputs(&config, layouter.namespace(|| "spend limit"), |rows| {
            rows.holds(&outputs[0])
        })?;

        shared
            .payment
            .balance
            .enforce(layouter.namespace(|| "Sapling balance"), &values, &[])
    }
}

/// The limbs of a digest, as public inputs.
fn digest_limbs(digest: &[u8; FIELD_BYTES]) -> impl Iterator<Item = Fp> + '_ {
    digest
        .as_chunks::<ROOT_LIMB_BYTES>()
        .0
        .iter()
        .map(|limb| Fp::from_u128(u128::from_le_bytes(*limb)))
}

/// Public inputs to the SaplingRecovery circuit.
struct RecoveryInstance {
    /// The root of the closed pool's rehashed tree.
    anchor: Digest,
    /// The Sapling nullifier of each input.
    nullifiers: [[u8; FIELD_BYTES]; NOTES],
    /// The largest balance that an `ask` that is not derived can take out of the pool.
    pre_quantum_spend_limit: u64,
    sighash: [u8; SIGHASH_BYTES],
    /// The value that leaves the Sapling pool.
    sapling_balance: ValueSum,
}

impl RecoveryInstance {
    /// The instance columns: the limbs of the anchor and of each nullifier and then the
    /// limit, the transaction digest, and the balance.
    fn to_halo2_instance(&self) -> Vec<Vec<Fp>> {
        let mut primary: Vec<_> = digest_limbs(&self.anchor).collect();
        debug_assert_eq!(primary.len(), NULLIFIER_ROW - ROOT_ROW);
        primary.extend(self.nullifiers.iter().flat_map(digest_limbs));
        primary.push(Fp::from(self.pre_quantum_spend_limit));
        debug_assert_eq!(primary.len(), PRIMARY_LEN);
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
        instance[BALANCE_COLUMN] = vec![encode_balance(self.sapling_balance)];
        instance
    }
}

#[cfg(test)]
mod tests {
    use alloc::{collections::BTreeSet, string::ToString};

    use blake2s_simd::Params as Blake2sParams;
    use group::{Curve, GroupEncoding};
    use halo2_gadgets::utilities::rigidity::{self, Passes};
    use halo2_proofs::{
        circuit::binary::BinaryCircuitBuilder,
        dev::{FailureLocation, MockProver, VerifyFailure},
        plonk::Any,
    };
    use proptest::{
        prelude::{prop_oneof, Just},
        strategy::{Strategy, ValueTree},
        test_runner::TestRunner,
    };
    use rand::{rngs::StdRng, SeedableRng};
    use sapling::{
        keys::{
            Diversifier, ExpandedSpendingKey, FullViewingKey, OutgoingViewingKey, SaplingIvk,
            ViewingKey,
        },
        note_encryption::{sapling_note_encryption, SaplingDomain},
        pedersen_hash::{pedersen_hash, Personalization},
        value::NoteValue,
        zip32::ExtendedSpendingKey,
        Note, NullifierDerivingKey, PaymentAddress, Rseed,
    };
    use zcash_note_encryption::Domain;
    use zip32::ChildIndex;

    use super::*;

    use super::super::{
        tests::{only_copies_fail, ROW_LOG},
        BALANCE_ROW,
    };

    /// Leaves of other notes before those of the fixture, so that its paths have
    /// siblings on both sides and a node with no right child.
    const OTHER_LEAVES: usize = 3;
    const FIXTURE_SIGHASH: [u8; SIGHASH_BYTES] = [0x5a; SIGHASH_BYTES];
    const FIXTURE_VALUES: [u64; NOTES] = [9, 5];
    /// The pre-quantum spend limit of the fixture, under the total of its values.
    const FIXTURE_LIMIT: u64 = 13;
    /// The `rcm` of the first note of the fixture, which is from before ZIP 212.
    const FIXTURE_RCM: u64 = 0x21 * 0x21;
    /// The `rseed` of the second note of the fixture.
    const FIXTURE_RSEED: [u8; KEY_BYTES] = [0x22; KEY_BYTES];
    /// The seed of the master key of the fixture.
    const FIXTURE_SEED: [u8; KEY_BYTES] = [7; KEY_BYTES];
    /// The index of the child whose notes the fixture recovers.
    const CHILD: u32 = 5;

    /// The gate that compares the root of a path with the anchor.
    const ANCHOR_GATE: &str = "nonzero input root equals anchor";
    /// The gate of the congruences of the coordinates.
    const CONGRUENCE_GATE: &str = "foreign field congruence";

    // The parts of the witness of a key derivation that hold a parent's `ask` and `nsk`.
    const PARENT_ASK: usize = 1;
    const PARENT_NSK: usize = 2;

    /// The part of the statement that its input `index` has: the derivation of the key and
    /// the recovery of that input. The statement has every constraint of it, so it refuses
    /// what this refuses, and this is much faster to check.
    struct OneInput {
        statement: SaplingRecovery,
        index: usize,
    }

    impl Circuit<Fp> for OneInput {
        type Config = RecoveryConfig;
        type FloorPlanner = SimpleFloorPlanner;

        fn without_witnesses(&self) -> Self {
            Self {
                statement: self.statement.without_witnesses(),
                index: self.index,
            }
        }

        fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
            SaplingRecovery::configure(meta)
        }

        fn synthesize(
            &self,
            config: Self::Config,
            mut layouter: impl Layouter<Fp>,
        ) -> Result<(), Error> {
            let indices = self.index..self.index + 1;
            self.statement
                .recover_inputs(&config, &mut layouter, indices)?;
            Ok(())
        }
    }

    /// A spend authority, with the address and `nk` of each note sent under it.
    struct Keys {
        authority: SpendAuthority,
        recipients: [(PaymentAddress, jubjub::SubgroupPoint); NOTES],
    }

    /// The first address of a viewing key, with its `nk`.
    fn recipient(vk: &ViewingKey) -> (PaymentAddress, jubjub::SubgroupPoint) {
        let address = (0..)
            .find_map(|byte| vk.to_payment_address(Diversifier([byte; DIVERSIFIER_BYTES])))
            .unwrap();
        (address, vk.nk().0)
    }

    /// The parts of an extended spending key that follow the depth, the tag of the parent
    /// and the index of the child in its encoding: the chain code, `ask`, `nsk`, `ovk` and
    /// `dk`.
    fn encoded_parts(key: &ExtendedSpendingKey) -> [[u8; KEY_BYTES]; 5] {
        const PREFIX_BYTES: usize = 1 + 2 * size_of::<u32>();
        let bytes = key.to_bytes();
        let (parts, []) = bytes[PREFIX_BYTES..].as_chunks() else {
            unreachable!("whole parts")
        };
        parts.try_into().unwrap()
    }

    /// The keys of a hardened child of a master key, with its internal and its external
    /// address. The two share `ask`, and differ in `nk`.
    fn child_keys() -> Keys {
        let parent = ExtendedSpendingKey::master(&FIXTURE_SEED).unwrap();
        let [chain_code, ask, nsk, ovk, dk] = encoded_parts(&parent);
        let child = parent.derive_child(ChildIndex::hardened(CHILD)).unwrap();
        let internal = child.derive_internal().unwrap();
        Keys {
            authority: SpendAuthority::Zip32 {
                chain_code,
                ask: Fr::from_repr(ask).unwrap(),
                nsk: Fr::from_repr(nsk).unwrap(),
                ovk,
                dk,
                index: ChildIndex::hardened(CHILD).index(),
            },
            recipients: [internal, child]
                .map(|key| recipient(&key.to_diversifiable_full_viewing_key().fvk().vk)),
        }
    }

    /// The keys of a spending key, with one address.
    fn spending_key_keys() -> Keys {
        let sk = [3; KEY_BYTES];
        let expsk = ExpandedSpendingKey::from_spending_key(&sk).unwrap();
        let vk = FullViewingKey::from_expanded_spending_key(&expsk).vk;
        Keys {
            authority: SpendAuthority::SpendingKey(sk),
            recipients: [recipient(&vk); NOTES],
        }
    }

    /// A value that a note can have, often one at the edges.
    fn arb_value() -> impl Strategy<Value = u64> {
        const MAX_MONEY: u64 = 21_000_000 * 100_000_000;
        prop_oneof![Just(0), Just(1), Just(MAX_MONEY), 0..=MAX_MONEY]
    }

    /// The keys of [`child_keys`], for a holder who has only their `ask`.
    fn exported_keys() -> Keys {
        let child = ExtendedSpendingKey::master(&FIXTURE_SEED)
            .unwrap()
            .derive_child(ChildIndex::hardened(CHILD))
            .unwrap();
        let [_, ask, ..] = encoded_parts(&child);
        Keys {
            authority: SpendAuthority::Underived(Fr::from_repr(ask).unwrap()),
            ..child_keys()
        }
    }

    /// Replace one of the [`KEY_PARTS`] of the witness of the key derivation.
    fn set_key_part(circuit: &mut SaplingRecovery, part: usize, bytes: [u8; KEY_BYTES]) {
        let start = KEY_FLAGS + part * KEY_BITS;
        circuit.key_witness.as_mut().map(|witness| {
            for (bit, value) in witness[start..].iter_mut().zip(byte_bits(&bytes)) {
                *bit = value;
            }
        });
    }

    /// A personalized BLAKE2s-256 hash.
    fn blake2s(personalization: &[u8; 8], parts: &[&[u8]]) -> [u8; FIELD_BYTES] {
        let mut hash = Blake2sParams::new()
            .hash_length(FIELD_BYTES)
            .personal(personalization)
            .to_state();
        for part in parts {
            hash.update(part);
        }
        *hash.finalize().as_array()
    }

    /// What `PRF^nfSaplingDummy` gives for `note` at `position` under `nk`.
    fn dummy_nullifier(
        note: &Note,
        nk: &jubjub::SubgroupPoint,
        position: u32,
    ) -> [u8; FIELD_BYTES] {
        let address = note.recipient();
        let contents = [
            &note.value().inner().to_le_bytes()[..],
            &address.diversifier().g_d().unwrap().to_bytes(),
            &address.pk_d().inner().to_bytes(),
        ]
        .concat();
        let hash = pedersen_hash(Personalization::NoteCommitment, byte_bits(&contents));
        let cm = hash + NOTE_COMMITMENT_RANDOMNESS_GENERATOR * note.rcm();
        let rho = cm + NULLIFIER_POSITION_GENERATOR * Fr::from(u64::from(position));
        blake2s(DUMMY_NF_PERSONALIZATION, &[&nk.to_bytes(), &rho.to_bytes()])
    }

    /// A recovery of notes of `values` sent under `keys`: one from before ZIP 212, and one
    /// with a derived `rcm`.
    fn fixture(keys: Keys, values: [u64; NOTES]) -> (SaplingRecovery, RecoveryInstance) {
        fixture_with(keys, values, |_| {})
    }

    /// [`fixture`], in a tree whose leaves `change` changes.
    fn fixture_with(
        keys: Keys,
        values: [u64; NOTES],
        change: impl FnOnce(&mut [Vec<u8>]),
    ) -> (SaplingRecovery, RecoveryInstance) {
        let rseeds = [
            Rseed::BeforeZip212(Fr::from(FIXTURE_RCM)),
            Rseed::AfterZip212(FIXTURE_RSEED),
        ];
        let notes: [Note; NOTES] = array::from_fn(|index| {
            Note::from_parts(
                keys.recipients[index].0,
                NoteValue::from_raw(values[index]),
                rseeds[index],
            )
        });
        let encrypted: [_; NOTES] = array::from_fn(|index| {
            let note = &notes[index];
            // A note from before ZIP 212 has a random ephemeral key.
            let mut rng = StdRng::seed_from_u64(index as u64);
            let ovk = OutgoingViewingKey([0; KEY_BYTES]);
            let encryption = sapling_note_encryption(Some(ovk), note.clone(), [0; 512], &mut rng);
            let ciphertext = encryption.encrypt_note_plaintext();
            let epk = SaplingDomain::epk_bytes(encryption.epk()).0;
            let ciphertext: [u8; COMPACT_NOTE_SIZE] =
                ciphertext.as_ref()[..COMPACT_NOTE_SIZE].try_into().unwrap();
            (epk, ciphertext)
        });

        let mut leaves: Vec<Vec<u8>> = (0..OTHER_LEAVES)
            .map(|leaf| vec![leaf as u8; LEAF_BITS / BYTE_BITS])
            .collect();
        let mut positions = [0; NOTES];
        for index in 0..NOTES {
            if values[index] != 0 {
                positions[index] = leaves.len() as u32;
                let (epk, ciphertext) = &encrypted[index];
                leaves.push([&notes[index].cmu().to_bytes()[..], epk, ciphertext].concat());
            }
        }
        change(&mut leaves);
        let tree = closed_tree::ClosedTree::build(Pool::SAPLING, &leaves);

        let eighth = Fr::from(8).invert().unwrap();
        let inputs = array::from_fn(|index| {
            let note = &notes[index];
            let (epk, ciphertext) = encrypted[index];
            let diversifier = note.recipient().diversifier().0;
            let hashed = blake2s(
                KEY_DIVERSIFICATION_PERSONALIZATION,
                &[GH_FIRST_BLOCK, &diversifier],
            );
            RecoveryInput {
                pre_nk: Value::known(
                    (ExtendedPoint::from(keys.recipients[index].1) * eighth).to_affine(),
                ),
                epk: Value::known(AffinePoint::from_bytes(epk).unwrap()),
                hashed: Value::known(AffinePoint::from_bytes(hashed).unwrap()),
                ciphertext: Value::known(ciphertext),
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
        let nullifiers = array::from_fn(|index| {
            let (note, nk) = (&notes[index], &keys.recipients[index].1);
            if values[index] == 0 {
                dummy_nullifier(note, nk, positions[index])
            } else {
                note.nf(&NullifierDerivingKey(*nk), u64::from(positions[index]))
                    .0
            }
        });
        let instance = RecoveryInstance {
            anchor: tree.root(),
            nullifiers,
            pre_quantum_spend_limit: FIXTURE_LIMIT,
            sighash: FIXTURE_SIGHASH,
            sapling_balance: ValueSum::from_raw(values.iter().sum::<u64>() as i64),
        };
        let circuit = SaplingRecovery {
            key_witness: Value::known(keys.authority.bits()),
            inputs,
        };
        (circuit, instance)
    }

    /// The fixture with one bit of the first note's plaintext flipped, through its
    /// ciphertext, in the leaf and in the witness.
    fn fixture_with_flipped_plaintext(bit: usize) -> (SaplingRecovery, RecoveryInstance) {
        let (byte, mask) = (bit / BYTE_BITS, 1 << (bit % BYTE_BITS));
        let (mut circuit, instance) = fixture_with(child_keys(), FIXTURE_VALUES, |leaves| {
            leaves[OTHER_LEAVES][LEAF_CIPHERTEXT + byte] ^= mask;
        });
        let ciphertext = &mut circuit.inputs[0].ciphertext;
        *ciphertext = ciphertext.map(|mut ciphertext| {
            ciphertext[byte] ^= mask;
            ciphertext
        });
        (circuit, instance)
    }

    fn prover(circuit: &SaplingRecovery, instance: &RecoveryInstance) -> MockProver<Fp> {
        MockProver::run(ROW_LOG, circuit, instance.to_halo2_instance()).unwrap()
    }

    /// Whether the mock prover accepts `circuit` for `instance`.
    fn verifies(circuit: &SaplingRecovery, instance: &RecoveryInstance) -> bool {
        prover(circuit, instance).verify().is_ok()
    }

    /// The mock prover of the input `index` of `statement` alone, in half the rows.
    fn input_prover(
        statement: SaplingRecovery,
        index: usize,
        instance: &RecoveryInstance,
    ) -> MockProver<Fp> {
        let circuit = OneInput { statement, index };
        MockProver::run(ROW_LOG - 1, &circuit, instance.to_halo2_instance()).unwrap()
    }

    /// Whether `failure` is of a constraint of the gate `name`.
    fn is_of_gate(failure: &VerifyFailure, name: &str) -> bool {
        matches!(failure, VerifyFailure::ConstraintNotSatisfied { constraint, .. }
            if constraint.to_string().contains(name))
    }

    /// Checks that the input `index` of `statement` breaks constraints of the gate `name`
    /// and nothing else.
    fn only_a_gate_refuses(
        statement: SaplingRecovery,
        index: usize,
        instance: &RecoveryInstance,
        name: &str,
    ) {
        let prover = input_prover(statement, index, instance);
        for failure in prover.verify().unwrap_err() {
            assert!(is_of_gate(&failure, name), "{failure}");
        }
    }

    /// Checks that the input `index` of `statement` breaks copy constraints and nothing
    /// else: that of a condition of a segment, or of a public nullifier.
    fn only_a_copy_refuses(statement: SaplingRecovery, index: usize, instance: &RecoveryInstance) {
        assert!(only_copies_fail(&input_prover(statement, index, instance)));
    }

    #[test]
    fn recovers_notes_under_a_zip_32_child() {
        let (circuit, instance) = fixture(child_keys(), FIXTURE_VALUES);
        prover(&circuit, &instance).assert_satisfied();
    }

    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn recovers_notes_under_a_spending_key() {
        let (mut circuit, instance) = fixture(spending_key_keys(), FIXTURE_VALUES);
        // Nothing of a parent's is added to the key: a parent's `ask` of one changes nothing.
        set_key_part(&mut circuit, PARENT_ASK, Fr::ONE.to_repr());
        assert!(verifies(&circuit, &instance));
    }

    #[test]
    fn the_scalars_of_a_parent_are_below_the_order() {
        // Nothing else reads them under a spending key.
        for part in [PARENT_ASK, PARENT_NSK] {
            let (mut circuit, instance) = fixture(spending_key_keys(), FIXTURE_VALUES);
            let mut order = (-Fr::ONE).to_repr();
            order[0] += 1;
            assert!(bool::from(Fr::from_repr(order).is_none()));
            set_key_part(&mut circuit, part, order);
            only_a_copy_refuses(circuit, 0, &instance);
        }
    }

    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn a_key_that_is_not_derived_is_held_to_the_limit() {
        let (mut circuit, mut instance) = fixture(exported_keys(), FIXTURE_VALUES);
        assert!(only_copies_fail(&prover(&circuit, &instance)));
        instance.pre_quantum_spend_limit = FIXTURE_VALUES.iter().sum();
        assert!(verifies(&circuit, &instance));
        // A limit has 63 bits. The total is within the low ones of this one.
        instance.pre_quantum_spend_limit |= 1 << LIMIT_BITS;
        let failures = prover(&circuit, &instance).verify().unwrap_err();
        assert!(failures
            .iter()
            .all(|failure| matches!(failure, VerifyFailure::SegmentInputOutOfRange { .. })));
        // The holder cannot clear the first flag to claim that the key was derived.
        circuit
            .key_witness
            .as_mut()
            .map(|witness| witness[0] = false);
        assert!(input_prover(circuit, 0, &instance).verify().is_err());
    }

    /// Every kind of key recovers notes of random values, and only with their nullifiers. The
    /// limit and the balance have tests of their own, so each run has one input.
    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn random_values_need_their_nullifiers() {
        let mut runner = TestRunner::deterministic();
        for keys in [child_keys, spending_key_keys, exported_keys] {
            let values = [arb_value(), arb_value()]
                .new_tree(&mut runner)
                .unwrap()
                .current();
            let (circuit, instance) = fixture(keys(), values);
            input_prover(circuit, 0, &instance).assert_satisfied();
            let (circuit, mut instance) = fixture(keys(), values);
            instance.nullifiers[1][0] ^= 1;
            only_a_copy_refuses(circuit, 1, &instance);
        }
    }

    /// Whether the segment of the limit finds the total of `values` within it.
    fn segment_finds_within_limit(underived: bool, values: [u64; NOTES], limit: u64) -> bool {
        let mut builder = BinaryCircuitBuilder::new();
        builder.open_segment(0, WordAdditions::default());
        let mut next = |count: usize| -> Vec<BinaryWire> {
            (0..count).map(|_| builder.input().unwrap()).collect()
        };
        let flag = next(1).remove(0);
        let wires: [_; NOTES] = array::from_fn(|_| next(WORD_BITS));
        let limit_wires = next(LIMIT_BITS);
        let within = within_limit(
            &mut Segment::new(&mut builder),
            &flag,
            wires.each_ref().map(|wires| &wires[..]),
            &limit_wires,
        )
        .unwrap();
        let slots = builder
            .output_bits(&output("within the limit", &[within]))
            .unwrap()
            .slots();
        let mut inputs = vec![underived];
        for value in values {
            inputs.extend(byte_bits(&value.to_le_bytes()));
        }
        inputs.extend(byte_bits(&limit.to_le_bytes()).take(LIMIT_BITS));
        builder.build().evaluate(&inputs).unwrap()[slots][0]
    }

    #[test]
    fn the_limit_holds_for_every_total() {
        let largest = (1 << LIMIT_BITS) - 1;
        // Random withdrawals, with a limit on their total, one under it, or near it.
        let above = prop_oneof![Just(0), Just(-1), -1000..1000i64];
        let withdrawals = ([arb_value(), arb_value()], above);
        let mut runner = TestRunner::deterministic();
        let random = (0..100).map(|_| {
            let (values, above) = withdrawals.new_tree(&mut runner).unwrap().current();
            (
                values,
                values.iter().sum::<u64>().saturating_add_signed(above),
            )
        });
        let edges = [
            ([0, 0], 0),
            ([1, 0], 0),
            ([9, 5], 14),
            ([9, 5], 13),
            ([largest, 0], largest),
            ([largest, 1], largest),
            // Totals of 65 bits, whose low 64 bits are within the limit.
            ([u64::MAX, 1], largest),
            ([u64::MAX, 1], 0),
            ([u64::MAX; NOTES], largest),
        ];
        for (values, limit) in edges.into_iter().chain(random) {
            let total: u128 = values.into_iter().map(u128::from).sum();
            let within = total <= u128::from(limit);
            assert_eq!(
                segment_finds_within_limit(true, values, limit),
                within,
                "{values:?} under {limit}"
            );
            assert!(segment_finds_within_limit(false, values, limit));
        }
    }

    #[test]
    fn rejects_a_spend_authorizing_key_of_zero() {
        // The `ak` of a zero `ask` is the identity. The notes are sent to addresses of the
        // viewing keys with that `ak`, so that nothing else is wrong with the statement.
        let mut keys = child_keys();
        keys.authority = SpendAuthority::Underived(Fr::ZERO);
        let ak = AffinePoint::identity().to_bytes();
        for (address, nk) in &mut keys.recipients {
            let mut ivk = blake2s(CRH_IVK_PERSONALIZATION, &[&ak, &nk.to_bytes()]);
            ivk[IVK_BITS / BYTE_BITS] &= (1 << (IVK_BITS % BYTE_BITS)) - 1;
            let ivk = SaplingIvk::from_bytes(&ivk).unwrap();
            *address = ivk.to_payment_address(*address.diversifier()).unwrap();
        }
        let (circuit, mut instance) = fixture(keys, FIXTURE_VALUES);
        instance.pre_quantum_spend_limit = FIXTURE_VALUES.iter().sum();
        only_a_gate_refuses(circuit, 0, &instance, CONGRUENCE_GATE);
    }

    #[test]
    fn rejects_the_notes_of_another_key() {
        // The notes are sent to a child, and its sibling tries to recover them.
        let mut keys = child_keys();
        let SpendAuthority::Zip32 { index, .. } = &mut keys.authority else {
            unreachable!("the keys of a child")
        };
        *index += 1;
        let (circuit, instance) = fixture(keys, FIXTURE_VALUES);
        assert!(input_prover(circuit, 0, &instance).verify().is_err());
    }

    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn an_input_of_no_value_reveals_its_dummy_nullifier() {
        let (circuit, mut instance) = fixture(child_keys(), [9, 0]);
        assert!(verifies(&circuit, &instance));
        // `PRF^nfSapling` would give the note's nullifier at its position.
        let (address, nk) = child_keys().recipients[1];
        let note = Note::from_parts(
            address,
            NoteValue::from_raw(0),
            Rseed::AfterZip212(FIXTURE_RSEED),
        );
        instance.nullifiers[1] = note.nf(&NullifierDerivingKey(nk), 0).0;
        only_a_copy_refuses(circuit, 1, &instance);
    }

    #[test]
    fn an_input_with_a_value_cannot_omit_membership() {
        let (mut circuit, instance) = fixture(child_keys(), [9, 1]);
        let path = circuit.inputs[1].path.as_mut().unwrap();
        path.siblings.iter_mut().flatten().next().unwrap()[0] ^= 1;
        only_a_gate_refuses(circuit, 1, &instance, ANCHOR_GATE);
    }

    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn rejects_a_leaf_that_does_not_hold_the_note() {
        // A byte of `cmu`, of `epk` and of the ciphertext.
        for byte in [0, FIELD_BYTES, LEAF_CIPHERTEXT + COMPACT_NOTE_SIZE - 1] {
            let (circuit, instance) = fixture_with(child_keys(), FIXTURE_VALUES, |leaves| {
                leaves[OTHER_LEAVES][byte] ^= 1;
            });
            only_a_gate_refuses(circuit, 0, &instance, ANCHOR_GATE);
        }
    }

    #[test]
    fn a_commitment_cannot_open_to_another_value_than_its_ciphertext() {
        // One who can find discrete logarithms opens the commitment of the first leaf to a
        // larger value than the ciphertext beside it holds, and encrypts that note instead.
        let mut opened = Vec::new();
        let values = [1_000, FIXTURE_VALUES[1]];
        let (mut circuit, mut instance) = fixture_with(child_keys(), values, |leaves| {
            opened = leaves[OTHER_LEAVES][..FIELD_BYTES].to_vec();
        });
        let (honest, tree) = fixture_with(child_keys(), FIXTURE_VALUES, |leaves| {
            leaves[OTHER_LEAVES][..FIELD_BYTES].copy_from_slice(&opened);
        });
        instance.anchor = tree.anchor;
        for (input, honest) in circuit.inputs.iter_mut().zip(honest.inputs) {
            input.path = honest.path;
        }
        only_a_gate_refuses(circuit, 0, &instance, ANCHOR_GATE);
    }

    #[test]
    fn a_note_commitment_randomness_field_must_be_a_scalar() {
        // The plaintext of the first note holds `rcm` itself. Another integer of the same
        // residue gives the same commitment.
        let rcm = Fr::from(FIXTURE_RCM).to_repr();
        let mut field = (-Fr::ONE).to_repr();
        let (low, _) = field.split_first_chunk_mut().unwrap();
        *low = (u64::from_le_bytes(*low) + 1 + FIXTURE_RCM).to_le_bytes();
        let mut wide = [0; 2 * KEY_BYTES];
        wide[..KEY_BYTES].copy_from_slice(&field);
        assert_eq!(Fr::from_bytes_wide(&wide).to_repr(), rcm);

        // The field is the end of the plaintext, under a stream cipher.
        let replace = |ciphertext: &mut [u8]| {
            let masked = &mut ciphertext[COMPACT_NOTE_SIZE - KEY_BYTES..];
            for (byte, (old, new)) in masked.iter_mut().zip(rcm.iter().zip(field)) {
                *byte ^= old ^ new;
            }
        };
        let (mut circuit, instance) = fixture_with(child_keys(), FIXTURE_VALUES, |leaves| {
            replace(&mut leaves[OTHER_LEAVES][LEAF_CIPHERTEXT..]);
        });
        circuit.inputs[0].ciphertext = circuit.inputs[0].ciphertext.map(|mut ciphertext| {
            replace(&mut ciphertext);
            ciphertext
        });
        only_a_copy_refuses(circuit, 0, &instance);
    }

    #[test]
    fn a_lead_byte_is_one_or_two() {
        // The first note has a lead byte of one, which these change to three and to five.
        for bit in [AFTER_ZIP_212_BIT, AFTER_ZIP_212_BIT + 1] {
            let (circuit, instance) = fixture_with_flipped_plaintext(LEAD_BYTE.start + bit);
            only_a_copy_refuses(circuit, 0, &instance);
        }
    }

    #[test]
    fn rejects_a_point_that_the_diversifier_does_not_hash_to() {
        // The witness keeps the point whose multiple the commitment opens to.
        let (circuit, instance) = fixture_with_flipped_plaintext(DIVERSIFIER.start);
        only_a_copy_refuses(circuit, 0, &instance);
    }

    #[test]
    fn rejects_a_diversified_base_and_an_address_of_small_order() {
        // No diversifier is known to hash to the identity, so more than this is wrong with
        // the witness. The diversified base and `pk_d` each break a congruence of their own.
        let (mut circuit, instance) = fixture(child_keys(), FIXTURE_VALUES);
        circuit.inputs[0].hashed = Value::known(AffinePoint::identity());
        let failures = input_prover(circuit, 0, &instance).verify().unwrap_err();
        let congruences: BTreeSet<_> = failures
            .iter()
            .filter(|failure| is_of_gate(failure, CONGRUENCE_GATE))
            .map(|failure| match failure {
                VerifyFailure::ConstraintNotSatisfied { location, .. } => location.to_string(),
                _ => unreachable!("a failure of a gate"),
            })
            .collect();
        assert_eq!(congruences.len(), 2, "{congruences:?}");
    }

    #[test]
    fn rejects_each_changed_nullifier_and_balance() {
        let (circuit, mut instance) = fixture(child_keys(), FIXTURE_VALUES);
        instance.sapling_balance =
            ValueSum::from_raw(FIXTURE_VALUES.iter().sum::<u64>() as i64 - 1);
        for limb in instance
            .nullifiers
            .as_flattened_mut()
            .chunks_mut(ROOT_LIMB_BYTES)
        {
            limb[0] ^= 1;
        }
        let failures = prover(&circuit, &instance).verify().unwrap_err();
        let nullifiers = (NULLIFIER_ROW..LIMIT_ROW).map(|row| (PRIMARY_COLUMN, row));
        for (column, row) in nullifiers.chain([(BALANCE_COLUMN, BALANCE_ROW)]) {
            let copy = VerifyFailure::Permutation {
                column: (Any::Instance, column).into(),
                location: FailureLocation::OutsideRegion { row },
            };
            assert!(failures.contains(&copy), "column {column}, row {row}");
        }
    }

    /// Another value for the first assignment of each name is refused, apart from the row
    /// where the sums of a selection start, which no constraint reads.
    #[test]
    #[ignore = "slow: run with --ignored after a change to the circuit"]
    fn a_lie_about_a_value_of_each_name_is_refused() {
        const FREE: &str = "start";

        let (statement, instance) = fixture(child_keys(), FIXTURE_VALUES);
        let circuit = OneInput {
            statement,
            index: 0,
        };
        let circuit = Passes::new(&circuit);
        let run = || MockProver::run(ROW_LOG - 1, &circuit, instance.to_halo2_instance()).unwrap();
        let (_, sites) = rigidity::sites(run);
        let mut names = BTreeSet::new();
        for (assignment, name) in sites.iter().enumerate() {
            if names.insert(name) {
                let (prover, lie) = rigidity::lie(assignment, run);
                assert!(lie.is_some(), "no lie about {name}");
                let accepted = prover.verify().is_ok();
                assert_eq!(accepted, name == FREE, "a lie about {name}");
            }
        }
        assert!(names.len() > 1);
    }
}
