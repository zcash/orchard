//! Binary gates for recovery membership and the delegated PRFexpand calls.
//!
//! Construction depends only on captured cell addresses and hash lengths. Witness
//! values are supplied separately, in input-allocation order, through `Recipe`.

use alloc::vec::Vec;
use core::array;
use halo2_gadgets::{
    blake2b::binary::hash_with_tanuki, utilities::blake3::binary::derive_key_block_with_tanuki,
};
use halo2_proofs::plonk::bitz::{TanukiWordBuilder, TanukiWordCircuit};

use ff::PrimeField;
use halo2_gadgets::{
    blake2b::{
        binary::hash as blake2b_hash, DIGEST_WORDS, NIBBLES_PER_BYTE, PERSONALIZATION_BYTES,
    },
    utilities::blake3::binary::derive_key_block,
};
use halo2_proofs::plonk::bitz::{BinaryCircuit, BinaryCircuitBuilder, BinaryWire, CellAddress};

use super::super::{
    tree::{node_context, RecoveryPath, DEPTH, LEAF_CONTEXT, ROOT_LIMBS, ROOT_LIMB_BYTES},
    Fp, FIELD_BYTES, NOTES,
};
use super::{layout::LEAF_FIELDS, Blake2bCall};

/// The leaf hashes the commitment and rho; its final field is only the note value.
const LEAF_COORDINATES: usize = LEAF_FIELDS - 1;
/// Bit width of a serialized Pasta field element, including its unused high bit.
const FIELD_BITS: usize = FIELD_BYTES * u8::BITS as usize;
/// Canonical Pasta field encodings use 255 bits; the final encoding bit is zero.
const CANONICAL_BITS: usize = Fp::NUM_BITS as usize;
/// BLAKE3 words have the width specified by the BLAKE3 compression function.
const WORD_BITS: usize = u32::BITS as usize;
const BLOCK_WORDS: usize = blake3::BLOCK_LEN / core::mem::size_of::<u32>();
const BLAKE2B_WORD_BITS: usize = u64::BITS as usize;
/// A BLAKE3 chaining value consists of eight 32-bit words.
const CV_WORDS: usize = blake3::OUT_LEN / core::mem::size_of::<u32>();
/// Each root limb contains half of the BLAKE3 digest.
const ROOT_LIMB_BITS: usize = ROOT_LIMB_BYTES * u8::BITS as usize;
/// Width of each captured nibble, derived from the gadget's public byte layout.
const NIBBLE_BITS: usize = u8::BITS as usize / NIBBLES_PER_BYTE;

/// The input count and hash lengths needed to encode binary witnesses.
#[derive(Debug)]
pub(super) struct Recipe {
    input_count: usize,
    hash_bytes: Vec<usize>,
}

/// Bind both membership paths and every delegated hash to the field circuit.
///
/// The value cell is intentionally not used here: the field circuit decides
/// whether to compare each computed root with the public anchor. Both limbs of
/// every computed root are bound even when that membership check is disabled.
pub(super) fn compile(
    circuit: BinaryCircuitBuilder,
    leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    hashes: &[Blake2bCall],
    hash_word_budgets: [usize; 2],
) -> Result<(BinaryCircuit, Recipe), &'static str> {
    let [membership, prf] = hash_word_budgets;
    compile_with(
        leaves,
        roots,
        hashes,
        circuit.with_word_additions(0, membership),
        prf,
    )
}

pub(super) fn compile_tanuki(
    leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    hashes: &[Blake2bCall],
    defer_xors: bool,
) -> Result<(TanukiWordCircuit, Recipe), &'static str> {
    let builder = TanukiWordBuilder::default();
    let builder = if defer_xors {
        builder.with_deferred_xors()
    } else {
        builder
    };
    compile_with(leaves, roots, hashes, builder, 0)
}

fn compile_with<C: HashTrace>(
    leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    hashes: &[Blake2bCall],
    circuit: C,
    prf_budget: usize,
) -> Result<(C::Circuit, Recipe), &'static str> {
    if hashes.iter().any(|hash| {
        hash.preimage.len().checked_div(NIBBLES_PER_BYTE) != Some(hash.message_bytes)
            || !hash.preimage.len().is_multiple_of(NIBBLES_PER_BYTE)
    }) {
        return Err("BLAKE2b preimage must contain the declared number of whole bytes");
    }
    let mut builder = Builder { circuit };
    for ([cmx, rho, _], roots) in leaves.into_iter().zip(roots) {
        let digest = builder.path([cmx, rho])?;
        let digest: Vec<_> = digest.into_iter().flatten().collect();
        for (cell, bits) in roots.into_iter().zip(digest.chunks_exact(ROOT_LIMB_BITS)) {
            builder.circuit.bind(cell, bits)?;
        }
    }
    builder.circuit = builder.circuit.with_prf_budget(prf_budget);
    let mut hash_bytes = Vec::with_capacity(hashes.len());
    for hash in hashes {
        builder.blake2b(hash)?;
        hash_bytes.push(hash.message_bytes);
    }
    let (circuit, input_count) = builder.circuit.finish();
    let recipe = Recipe {
        input_count,
        hash_bytes,
    };
    Ok((circuit, recipe))
}

impl Recipe {
    /// Encode inputs without rebuilding, pruning, or otherwise changing gates.
    pub(super) fn witness_inputs(
        &self,
        paths: &[RecoveryPath; NOTES],
        hash_preimages: &[Vec<u8>],
    ) -> Result<Vec<bool>, &'static str> {
        if hash_preimages.len() != self.hash_bytes.len()
            || hash_preimages
                .iter()
                .zip(&self.hash_bytes)
                .any(|(message, &bytes)| message.len() != bytes)
        {
            return Err("BLAKE2b preimage length mismatch");
        }
        let mut inputs = Vec::with_capacity(self.input_count);
        for path in paths {
            for coordinate in path.leaf.chunks_exact(FIELD_BYTES) {
                let bytes = coordinate.try_into().expect("one encoded Pasta field");
                if !bool::from(Fp::from_repr(bytes).is_some()) {
                    return Err("noncanonical recovery leaf field");
                }
                // The remaining encoding bit is a constant-zero gate, not an input.
                inputs.extend(
                    coordinate
                        .iter()
                        .copied()
                        .flat_map(byte_bits)
                        .take(CANONICAL_BITS),
                );
            }
            for (level, sibling) in path.siblings.iter().enumerate() {
                inputs.push(path.position >> level & 1 != 0);
                inputs.extend(sibling.iter().copied().flat_map(byte_bits));
            }
        }
        inputs.extend(hash_preimages.iter().flatten().copied().flat_map(byte_bits));
        if inputs.len() != self.input_count {
            return Err("recovery binary input length mismatch");
        }
        Ok(inputs)
    }
}

type Word = [BinaryWire; WORD_BITS];

trait HashTrace: Default {
    type Circuit;

    fn input(&mut self) -> Result<BinaryWire, &'static str>;
    fn assign_zero(&mut self) -> Result<BinaryWire, &'static str>;
    fn bind(&mut self, cell: CellAddress, bits: &[BinaryWire]) -> Result<(), &'static str>;
    fn blake2b(
        &mut self,
        personalization: &[u8; PERSONALIZATION_BYTES],
        message: &[BinaryWire],
    ) -> Result<[[BinaryWire; BLAKE2B_WORD_BITS]; DIGEST_WORDS], &'static str>;
    fn blake3(
        &mut self,
        context: &str,
        block: &[Word; BLOCK_WORDS],
    ) -> Result<[Word; CV_WORDS], &'static str>;
    fn children(&mut self, direction: &BinaryWire, digest: &Word, sibling: &Word) -> (Word, Word);
    fn finish(self) -> (Self::Circuit, usize);
    fn with_prf_budget(self, _budget: usize) -> Self {
        self
    }
}

impl HashTrace for BinaryCircuitBuilder {
    fn with_prf_budget(self, budget: usize) -> Self {
        self.with_word_additions(0, budget)
    }
    type Circuit = BinaryCircuit;

    fn input(&mut self) -> Result<BinaryWire, &'static str> {
        BinaryCircuitBuilder::input(self)
    }

    fn assign_zero(&mut self) -> Result<BinaryWire, &'static str> {
        self.assign(BinaryWire::constant(false), None)
    }

    fn bind(&mut self, cell: CellAddress, bits: &[BinaryWire]) -> Result<(), &'static str> {
        BinaryCircuitBuilder::bind(self, cell, bits)
    }

    fn blake2b(
        &mut self,
        personalization: &[u8; PERSONALIZATION_BYTES],
        message: &[BinaryWire],
    ) -> Result<[[BinaryWire; BLAKE2B_WORD_BITS]; DIGEST_WORDS], &'static str> {
        blake2b_hash(self, personalization, message)
    }

    fn blake3(
        &mut self,
        context: &str,
        block: &[Word; BLOCK_WORDS],
    ) -> Result<[Word; CV_WORDS], &'static str> {
        derive_key_block(self, context, block)
    }

    fn children(&mut self, direction: &BinaryWire, digest: &Word, sibling: &Word) -> (Word, Word) {
        let xor = |left: BinaryWire, right: &BinaryWire| {
            left.xor(right).expect("hash wires belong to one builder")
        };
        let swaps: Word = array::from_fn(|i| {
            let difference = xor(digest[i].clone(), &sibling[i]);
            self.assign(BinaryWire::default(), Some([difference, direction.clone()]))
                .expect("hash wires and slot count are valid")
        });
        (
            array::from_fn(|i| xor(digest[i].clone(), &swaps[i])),
            array::from_fn(|i| xor(sibling[i].clone(), &swaps[i])),
        )
    }

    fn finish(self) -> (Self::Circuit, usize) {
        let circuit = self.build();
        let inputs = circuit.input_count();
        (circuit, inputs)
    }
}

impl HashTrace for TanukiWordBuilder {
    type Circuit = TanukiWordCircuit;

    fn input(&mut self) -> Result<BinaryWire, &'static str> {
        TanukiWordBuilder::input(self)
    }

    fn assign_zero(&mut self) -> Result<BinaryWire, &'static str> {
        self.assign(&BinaryWire::constant(false))
    }

    fn bind(&mut self, cell: CellAddress, bits: &[BinaryWire]) -> Result<(), &'static str> {
        TanukiWordBuilder::bind(self, cell, bits)
    }

    fn blake2b(
        &mut self,
        personalization: &[u8; PERSONALIZATION_BYTES],
        message: &[BinaryWire],
    ) -> Result<[[BinaryWire; BLAKE2B_WORD_BITS]; DIGEST_WORDS], &'static str> {
        hash_with_tanuki(self, personalization, message)
    }

    fn blake3(
        &mut self,
        context: &str,
        block: &[Word; BLOCK_WORDS],
    ) -> Result<[Word; CV_WORDS], &'static str> {
        derive_key_block_with_tanuki(self, context, block)
    }

    fn children(&mut self, direction: &BinaryWire, digest: &Word, sibling: &Word) -> (Word, Word) {
        (
            array::from_fn(|i| {
                self.select(&digest[i], &sibling[i], direction)
                    .expect("valid hash wires")
            }),
            array::from_fn(|i| {
                self.select(&sibling[i], &digest[i], direction)
                    .expect("valid hash wires")
            }),
        )
    }

    fn finish(self) -> (Self::Circuit, usize) {
        let circuit = self.build();
        let inputs = circuit.input_count();
        (circuit, inputs)
    }
}

#[derive(Default)]
struct Builder<C: HashTrace> {
    circuit: C,
}

impl<C: HashTrace> Builder<C> {
    fn input(&mut self) -> BinaryWire {
        self.circuit
            .input()
            .expect("hash circuit slot count fits u32")
    }

    fn input_word(&mut self) -> Word {
        array::from_fn(|_| self.input())
    }

    /// Bind the binary hash's input nibbles and digest words to the field circuit.
    fn blake2b(&mut self, call: &Blake2bCall) -> Result<(), &'static str> {
        let message: Vec<_> = (0..call.preimage.len() * NIBBLE_BITS)
            .map(|_| self.input())
            .collect();
        for (&cell, bits) in call.preimage.iter().zip(message.chunks_exact(NIBBLE_BITS)) {
            self.circuit.bind(cell, bits)?;
        }
        let digest = self.circuit.blake2b(&call.personalization, &message)?;
        for (cell, word) in call.digest.into_iter().zip(digest) {
            self.circuit.bind(cell, &word)?;
        }
        Ok(())
    }

    fn path(
        &mut self,
        leaf_cells: [CellAddress; LEAF_COORDINATES],
    ) -> Result<[Word; CV_WORDS], &'static str> {
        assert_eq!(FIELD_BITS, CANONICAL_BITS + 1);
        let mut leaf = Vec::with_capacity(blake3::BLOCK_LEN * u8::BITS as usize);
        for cell in leaf_cells {
            let coordinate: Vec<_> = (0..CANONICAL_BITS).map(|_| self.input()).collect();
            self.circuit.bind(cell, &coordinate)?;
            leaf.extend(coordinate);
            // Hash all 256 encoding bits, but never let the witness choose bit 255.
            leaf.push(self.circuit.assign_zero()?);
        }
        let leaf =
            array::from_fn(|word| array::from_fn(|bit| leaf[word * WORD_BITS + bit].clone()));
        let mut digest = self.circuit.blake3(LEAF_CONTEXT, &leaf)?;
        for level in 0..DEPTH {
            let direction = self.input();
            let sibling: [Word; CV_WORDS] = array::from_fn(|_| self.input_word());
            let pairs: [(Word, Word); CV_WORDS] =
                array::from_fn(|i| self.circuit.children(&direction, &digest[i], &sibling[i]));
            let mut block = array::from_fn(|_| array::from_fn(|_| BinaryWire::default()));
            for (i, (left, right)) in pairs.into_iter().enumerate() {
                block[i] = left;
                block[i + CV_WORDS] = right;
            }
            digest = self.circuit.blake3(&node_context(level), &block)?;
        }
        Ok(digest)
    }
}

fn byte_bits(byte: u8) -> impl Iterator<Item = bool> {
    (0..u8::BITS).map(move |bit| byte >> bit & 1 != 0)
}

#[cfg(test)]
mod tests {
    use alloc::vec;
    use ff::FromUniformBytes;
    use proptest::prelude::*;

    use crate::note::PRF_EXPAND_PERSONALIZATION;

    use super::*;

    /// A complete depth-32 binary path is expensive; sample two distinct witnesses.
    const PATH_CASES: u32 = 2;
    /// Domain-separated dummy cell columns used only for builder-level tests.
    const LEAF_COLUMN: usize = 0;
    /// The second test column represents the computed root limbs.
    const ROOT_COLUMN: usize = 1;
    /// Wide reduction samples a field element from twice its encoding width.
    const UNIFORM_FIELD_BYTES: usize = 2 * FIELD_BYTES;

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(PATH_CASES))]

        #[test]
        fn membership_matches_native_and_rejects_noncanonical_leaves(
            fields in any::<[[[u8; UNIFORM_FIELD_BYTES]; LEAF_COORDINATES]; NOTES]>(),
            siblings in any::<[[[u8; blake3::OUT_LEN]; DEPTH]; NOTES]>(),
            positions in any::<[u32; NOTES]>(),
        ) {
            let paths = array::from_fn(|note| RecoveryPath {
                leaf: {
                    let mut encoded = [0; blake3::BLOCK_LEN];
                    for (output, random) in encoded.chunks_exact_mut(FIELD_BYTES).zip(&fields[note]) {
                        output.copy_from_slice(&Fp::from_uniform_bytes(random).to_repr());
                    }
                    encoded
                },
                siblings: siblings[note],
                position: positions[note],
            });
            let mut builder = Builder { circuit: BinaryCircuitBuilder::new() };
            let mut root_slots = Vec::new();
            for note in 0..NOTES {
                let cells = array::from_fn(|coordinate| (LEAF_COLUMN, note * LEAF_COORDINATES + coordinate));
                let root = builder.path(cells).unwrap();
                let root: Vec<_> = root.into_iter().flatten().collect();
                for (limb, bits) in root.chunks_exact(ROOT_LIMB_BITS).enumerate() {
                    builder.circuit.bind((ROOT_COLUMN, note * ROOT_LIMBS + limb), bits).unwrap();
                }
                root_slots.push(root.iter().map(|wire| builder.circuit.wire_index(wire).unwrap()).collect::<Vec<_>>());
            }
            let circuit = builder.circuit.build();
            let recipe = Recipe { input_count: circuit.input_count(), hash_bytes: Vec::new() };
            let expected_inputs = NOTES * (LEAF_COORDINATES * CANONICAL_BITS + DEPTH * (1 + blake3::OUT_LEN * u8::BITS as usize));
            prop_assert_eq!(circuit.input_count(), expected_inputs);
            let inputs = recipe.witness_inputs(&paths, &[]).unwrap();
            let bits = circuit.evaluate(&inputs).unwrap();
            for (path, slots) in paths.iter().zip(root_slots) {
                let actual: Vec<_> = slots.iter().map(|&slot| bits[slot]).collect();
                let expected: Vec<_> = path.native_root().into_iter().flat_map(byte_bits).collect();
                prop_assert_eq!(actual, expected);
            }
            prop_assert!(circuit.evaluate(&inputs[..inputs.len() - 1]).is_err());

            for coordinate in 0..LEAF_COORDINATES {
                let mut invalid = paths.clone();
                let high_byte = (coordinate + 1) * FIELD_BYTES - 1;
                invalid[0].leaf[high_byte] |= 1 << (u8::BITS - 1);
                prop_assert!(recipe.witness_inputs(&invalid, &[]).is_err());

                let mut invalid = paths.clone();
                let mut modulus = (-Fp::from(1)).to_repr();
                // p - 1 is even, so adding one changes only its low bit.
                modulus[0] += 1;
                invalid[0].leaf[coordinate * FIELD_BYTES..(coordinate + 1) * FIELD_BYTES].copy_from_slice(&modulus);
                prop_assert!(recipe.witness_inputs(&invalid, &[]).is_err());
            }
            prop_assert!(recipe.witness_inputs(&paths, &[vec![]]).is_err());
            let expects_message = Recipe { input_count: recipe.input_count, hash_bytes: vec![1] };
            prop_assert!(expects_message.witness_inputs(&paths, &[vec![]]).is_err());
            prop_assert!(expects_message.witness_inputs(&paths, &[vec![0; NIBBLES_PER_BYTE]]).is_err());
        }

        #[test]
        fn rejects_inconsistent_hash_boundaries(message_bytes in 0usize..=usize::from(u8::MAX)) {
            let leaves = [[(LEAF_COLUMN, 0); LEAF_FIELDS]; NOTES];
            let roots = [[(ROOT_COLUMN, 0); ROOT_LIMBS]; NOTES];
            let mut call = Blake2bCall {
                preimage: (0..message_bytes * NIBBLES_PER_BYTE)
                    .map(|row| (LEAF_COLUMN, row))
                    .collect(),
                digest: array::from_fn(|word| (ROOT_COLUMN, word)),
                personalization: *PRF_EXPAND_PERSONALIZATION,
                message_bytes,
            };

            let mut wrong_length = call.clone();
            wrong_length.message_bytes += 1;
            prop_assert!(compile(BinaryCircuitBuilder::new(), leaves, roots, &[wrong_length], [0; 2]).is_err());

            call.preimage.push((LEAF_COLUMN, 0));
            prop_assert!(compile(BinaryCircuitBuilder::new(), leaves, roots, &[call], [0; 2]).is_err());
        }
    }
}
