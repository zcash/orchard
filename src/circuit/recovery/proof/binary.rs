//! Binary gates for recovery membership and the delegated PRFexpand calls.
//!
//! Construction depends only on the cell addresses of the paths and on the hashes
//! that Halo 2's BLAKE2b gadget captured, which bind themselves. Witness values are
//! supplied separately, in input-allocation order, through `Recipe`.

use alloc::{collections::BTreeSet, vec::Vec};
use core::array;

use ff::PrimeField;
use halo2_gadgets::{
    blake2b::binary::{message_bits, CapturedHash},
    utilities::blake3::binary::derive_key_block,
};
use halo2_proofs::plonk::hinoki::{BinaryCircuit, BinaryCircuitBuilder, BinaryWire, CellAddress};

use super::super::{
    tree::{node_context, RecoveryPath, DEPTH, LEAF_CONTEXT, ROOT_LIMBS, ROOT_LIMB_BYTES},
    Fp, FIELD_BYTES, NOTES,
};
use super::layout::LEAF_FIELDS;

/// The leaf hashes the commitment and rho; its final field is only the note value.
const LEAF_COORDINATES: usize = LEAF_FIELDS - 1;
/// Bit width of a serialized Pasta field element, including its unused high bit.
const FIELD_BITS: usize = FIELD_BYTES * u8::BITS as usize;
/// Canonical Pasta field encodings use 255 bits; the final encoding bit is zero.
const CANONICAL_BITS: usize = Fp::NUM_BITS as usize;
/// BLAKE3 words have the width specified by the BLAKE3 compression function.
const WORD_BITS: usize = u32::BITS as usize;
/// A BLAKE3 chaining value consists of eight 32-bit words.
const CV_WORDS: usize = blake3::OUT_LEN / core::mem::size_of::<u32>();
/// Each root limb contains half of the BLAKE3 digest.
const ROOT_LIMB_BITS: usize = ROOT_LIMB_BYTES * u8::BITS as usize;

/// The input count and hash lengths needed to encode binary witnesses.
#[derive(Debug)]
pub(super) struct Recipe {
    input_count: usize,
    hash_bytes: Vec<usize>,
}

/// Bind both membership paths to the field circuit, and add every delegated hash,
/// which the BLAKE2b gadget binds to the cells that it captured.
///
/// The value cell is intentionally not used here: the field circuit decides
/// whether to compare each computed root with the public anchor. Both limbs of
/// every computed root are bound even when that membership check is disabled.
pub(super) fn compile(
    circuit: BinaryCircuitBuilder,
    leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    hashes: &[CapturedHash],
    hash_word_budgets: [usize; 2],
) -> Result<(BinaryCircuit, Recipe), &'static str> {
    // Each path must bind its own leaf and root cells. The two notes can
    // have equal values, so check physical addresses before allocating wires.
    let mut cells = BTreeSet::new();
    if leaves
        .iter()
        .flatten()
        .chain(roots.iter().flatten())
        .any(|&cell| !cells.insert(cell))
    {
        return Err("repeated recovery leaf or root cell");
    }
    let [membership_budget, prf_budget] = hash_word_budgets;
    let mut builder = Builder {
        circuit: circuit.with_word_additions(0, membership_budget),
    };
    for ([cmx, rho, _], roots) in leaves.into_iter().zip(roots) {
        let digest = builder.path([cmx, rho])?;
        let digest: Vec<_> = digest.into_iter().flatten().collect();
        for (cell, bits) in roots.into_iter().zip(digest.chunks_exact(ROOT_LIMB_BITS)) {
            builder.circuit.bind(cell, bits)?;
        }
    }
    builder.circuit = builder.circuit.with_word_additions(0, prf_budget);
    let mut hash_bytes = Vec::with_capacity(hashes.len());
    for hash in hashes {
        hash.bind(&mut builder.circuit)?;
        hash_bytes.push(hash.message_bytes());
    }
    let circuit = builder.circuit.build();
    let recipe = Recipe {
        input_count: circuit.input_count(),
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
        inputs.extend(
            hash_preimages
                .iter()
                .flat_map(|message| message_bits(message)),
        );
        if inputs.len() != self.input_count {
            return Err("recovery binary input length mismatch");
        }
        Ok(inputs)
    }
}

type Word = [BinaryWire; WORD_BITS];

struct Builder {
    circuit: BinaryCircuitBuilder,
}

// Every nonconstant wire in these routines comes from the same checked builder.
fn xor(left: BinaryWire, right: &BinaryWire) -> BinaryWire {
    left.xor(right).expect("hash wires belong to one builder")
}

impl Builder {
    fn input(&mut self) -> BinaryWire {
        self.circuit
            .input()
            .expect("hash circuit slot count fits u32")
    }

    fn input_word(&mut self) -> Word {
        array::from_fn(|_| self.input())
    }

    fn assign(&mut self, linear: BinaryWire, product: Option<[BinaryWire; 2]>) -> BinaryWire {
        self.circuit
            .assign(linear, product)
            .expect("hash wires and slot count are valid")
    }

    fn children(&mut self, direction: &BinaryWire, digest: &Word, sibling: &Word) -> (Word, Word) {
        let swaps: Word = array::from_fn(|i| {
            let difference = xor(digest[i].clone(), &sibling[i]);
            self.assign(BinaryWire::default(), Some([difference, direction.clone()]))
        });
        (
            array::from_fn(|i| xor(digest[i].clone(), &swaps[i])),
            array::from_fn(|i| xor(sibling[i].clone(), &swaps[i])),
        )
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
            leaf.push(self.assign(BinaryWire::constant(false), None));
        }
        let leaf =
            array::from_fn(|word| array::from_fn(|bit| leaf[word * WORD_BITS + bit].clone()));
        let mut digest = derive_key_block(&mut self.circuit, LEAF_CONTEXT, &leaf)?;
        for level in 0..DEPTH {
            let direction = self.input();
            let sibling: [Word; CV_WORDS] = array::from_fn(|_| self.input_word());
            let pairs: [(Word, Word); CV_WORDS] =
                array::from_fn(|i| self.children(&direction, &digest[i], &sibling[i]));
            let mut block = array::from_fn(|_| array::from_fn(|_| BinaryWire::default()));
            for (i, (left, right)) in pairs.into_iter().enumerate() {
                block[i] = left;
                block[i + CV_WORDS] = right;
            }
            digest = derive_key_block(&mut self.circuit, &node_context(level), &block)?;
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
            prop_assert!(expects_message.witness_inputs(&paths, &[vec![0; 2]]).is_err());
        }
    }
}
