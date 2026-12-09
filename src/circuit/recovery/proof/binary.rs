//! Binary gates for recovery membership and the delegated PRFexpand calls.
//!
//! Construction depends only on captured cell addresses and hash lengths. Witness
//! values are supplied separately, in input-allocation order, through `Recipe`.

mod blake2b;

use alloc::vec::Vec;
use core::array;

use ff::PrimeField;
use halo2_gadgets::blake2b::NIBBLES_PER_BYTE;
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
/// A BLAKE3 chaining value consists of eight 32-bit words.
const CV_WORDS: usize = blake3::OUT_LEN / core::mem::size_of::<u32>();
/// A BLAKE3 compression block consists of sixteen 32-bit words.
const BLOCK_WORDS: usize = 2 * CV_WORDS;
/// Both field encodings together fill one BLAKE3 block.
const BLOCK_BYTES: usize = BLOCK_WORDS * core::mem::size_of::<u32>();
/// Each root limb contains half of the BLAKE3 digest.
const ROOT_LIMB_BITS: usize = ROOT_LIMB_BYTES * u8::BITS as usize;
/// Width of each captured nibble, derived from the gadget's public byte layout.
const NIBBLE_BITS: usize = u8::BITS as usize / NIBBLES_PER_BYTE;
/// BLAKE3 applies seven rounds of its mixing function.
const ROUNDS: usize = 7;
/// BLAKE3 initializes the four fixed state lanes from the SHA-256 IV.
const IV: [u32; 4] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a];
/// BLAKE3 permutes the message schedule after every round.
const PERMUTE: [usize; BLOCK_WORDS] = [2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8];
/// Column and diagonal lane indices, shared by BLAKE3 and BLAKE2b.
const MIX: [[usize; 4]; 8] = [
    [0, 4, 8, 12],
    [1, 5, 9, 13],
    [2, 6, 10, 14],
    [3, 7, 11, 15],
    [0, 5, 10, 15],
    [1, 6, 11, 12],
    [2, 7, 8, 13],
    [3, 4, 9, 14],
];
/// Right rotations used by BLAKE3's G function, in execution order.
const ROTATIONS: [usize; 4] = [16, 12, 8, 7];
/// BLAKE3's first-block flag.
const CHUNK_START: u32 = 1;
/// BLAKE3's last-block flag.
const CHUNK_END: u32 = 1 << 1;
/// BLAKE3's root-output flag.
const ROOT: u32 = 1 << 3;
/// BLAKE3's derive-key material flag, after hashing the context string.
const DERIVE_KEY_MATERIAL: u32 = 1 << 6;
/// State lanes after the chaining value and fixed IV: counter, length, flags.
const COUNTER_LANES: usize = 2;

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
    leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    hashes: &[Blake2bCall],
) -> Result<(BinaryCircuit, Recipe), &'static str> {
    if hashes.iter().any(|hash| {
        hash.preimage.len().checked_div(NIBBLES_PER_BYTE) != Some(hash.message_bytes)
            || !hash.preimage.len().is_multiple_of(NIBBLES_PER_BYTE)
    }) {
        return Err("BLAKE2b preimage must contain the declared number of whole bytes");
    }
    let mut builder = Builder::default();
    for ([cmx, rho, _], roots) in leaves.into_iter().zip(roots) {
        let digest = builder.path([cmx, rho])?;
        let digest: Vec<_> = digest.into_iter().flatten().collect();
        for (cell, bits) in roots.into_iter().zip(digest.chunks_exact(ROOT_LIMB_BITS)) {
            builder.circuit.bind(cell, bits)?;
        }
    }
    let mut hash_bytes = Vec::with_capacity(hashes.len());
    for hash in hashes {
        let bytes = hash.preimage.len() / NIBBLES_PER_BYTE;
        builder.blake2b(hash)?;
        hash_bytes.push(bytes);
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
        inputs.extend(hash_preimages.iter().flatten().copied().flat_map(byte_bits));
        if inputs.len() != self.input_count {
            return Err("recovery binary input length mismatch");
        }
        Ok(inputs)
    }
}

type Word<const N: usize = WORD_BITS> = [BinaryWire; N];

#[derive(Default)]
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

    fn constant_word<const N: usize>(value: u64) -> Word<N> {
        array::from_fn(|i| BinaryWire::constant(value >> i & 1 != 0))
    }

    fn assign(&mut self, linear: BinaryWire, product: Option<[BinaryWire; 2]>) -> BinaryWire {
        self.circuit
            .assign(linear, product)
            .expect("hash wires and slot count are valid")
    }

    fn xor_rotate<const N: usize>(a: &Word<N>, b: &Word<N>, amount: usize) -> Word<N> {
        array::from_fn(|i| {
            let source = (i + amount) % N;
            xor(a[source].clone(), &b[source])
        })
    }

    fn carry(&mut self, a: &BinaryWire, b: &BinaryWire, c: &BinaryWire) -> BinaryWire {
        // In characteristic two, (a+b)(a+c)+a is the majority bit ab+ac+bc.
        self.assign(a.clone(), Some([xor(a.clone(), b), xor(a.clone(), c)]))
    }

    fn add<const N: usize>(&mut self, a: Word<N>, b: Word<N>) -> Word<N> {
        let mut carry = BinaryWire::default();
        array::from_fn(|i| {
            let sum = xor(xor(a[i].clone(), &b[i]), &carry);
            if i + 1 < N {
                carry = self.carry(&carry, &a[i], &b[i]);
            }
            self.circuit
                .derive(sum)
                .expect("addition wires belong to one builder")
        })
    }

    fn add_three<const N: usize>(&mut self, a: Word<N>, b: Word<N>, c: &Word<N>) -> Word<N> {
        // Carry-save addition writes a+b+c as parity + 2*majority. The final
        // addition discards the carry above the word width, as required by ARX.
        let parity = array::from_fn(|i| xor(xor(a[i].clone(), &b[i]), &c[i]));
        let shifted = array::from_fn(|i| {
            if i == 0 {
                BinaryWire::default()
            } else {
                self.carry(&a[i - 1], &b[i - 1], &c[i - 1])
            }
        });
        self.add(parity, shifted)
    }

    fn mix(&mut self, [mut a, mut b, mut c, mut d]: [Word; 4], mx: &Word, my: &Word) -> [Word; 4] {
        a = self.add_three(a, b.clone(), mx);
        d = Self::xor_rotate(&d, &a, ROTATIONS[0]);
        c = self.add(c, d.clone());
        b = Self::xor_rotate(&b, &c, ROTATIONS[1]);
        a = self.add_three(a, b.clone(), my);
        d = Self::xor_rotate(&d, &a, ROTATIONS[2]);
        c = self.add(c, d.clone());
        b = Self::xor_rotate(&b, &c, ROTATIONS[3]);
        [a, b, c, d]
    }

    /// Recovery leaves and pairs of child digests each fill exactly one block.
    fn compress(&mut self, context: &str, block: [Word; BLOCK_WORDS]) -> [Word; CV_WORDS] {
        let key = blake3::hazmat::hash_derive_key_context(context);
        let key_words = key.as_chunks::<{ core::mem::size_of::<u32>() }>().0;
        let fixed_lanes = CV_WORDS + IV.len();
        let mut state: [Word; BLOCK_WORDS] = array::from_fn(|i| {
            let word = if i < CV_WORDS {
                u32::from_le_bytes(key_words[i])
            } else if i < fixed_lanes {
                IV[i - CV_WORDS]
            } else if i < fixed_lanes + COUNTER_LANES {
                0
            } else if i == fixed_lanes + COUNTER_LANES {
                BLOCK_BYTES as u32
            } else {
                CHUNK_START | CHUNK_END | ROOT | DERIVE_KEY_MATERIAL
            };
            Self::constant_word(u64::from(word))
        });
        let mut schedule: [usize; BLOCK_WORDS] = array::from_fn(|i| i);
        for _ in 0..ROUNDS {
            for (indices, words) in MIX.into_iter().zip(schedule.chunks_exact(2)) {
                let result = self.mix(
                    indices.map(|i| state[i].clone()),
                    &block[words[0]],
                    &block[words[1]],
                );
                for (i, word) in indices.into_iter().zip(result) {
                    state[i] = word;
                }
            }
            schedule = PERMUTE.map(|i| schedule[i]);
        }
        array::from_fn(|i| {
            Self::xor_rotate(&state[i], &state[i + CV_WORDS], 0).map(|bit| self.assign(bit, None))
        })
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
        let mut leaf = Vec::with_capacity(BLOCK_BYTES * u8::BITS as usize);
        for cell in leaf_cells {
            let coordinate: Vec<_> = (0..CANONICAL_BITS).map(|_| self.input()).collect();
            self.circuit.bind(cell, &coordinate)?;
            leaf.extend(coordinate);
            // Hash all 256 encoding bits, but never let the witness choose bit 255.
            leaf.push(self.assign(BinaryWire::constant(false), None));
        }
        let leaf =
            array::from_fn(|word| array::from_fn(|bit| leaf[word * WORD_BITS + bit].clone()));
        let mut digest = self.compress(LEAF_CONTEXT, leaf);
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
            digest = self.compress(&node_context(level), block);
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
                    let mut encoded = [0; BLOCK_BYTES];
                    for (output, random) in encoded.chunks_exact_mut(FIELD_BYTES).zip(&fields[note]) {
                        output.copy_from_slice(&Fp::from_uniform_bytes(random).to_repr());
                    }
                    encoded
                },
                siblings: siblings[note],
                position: positions[note],
            });
            let mut builder = Builder::default();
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
        fn rejects_inconsistent_hash_boundaries(message_bytes in 0usize..blake2b::testing::MAX_MESSAGE_BYTES) {
            let leaves = [[(LEAF_COLUMN, 0); LEAF_FIELDS]; NOTES];
            let roots = [[(ROOT_COLUMN, 0); ROOT_LIMBS]; NOTES];
            let mut call = blake2b::testing::call(message_bytes);
            call.message_bytes += 1;
            prop_assert!(compile(leaves, roots, &[call]).is_err());

            let mut call = blake2b::testing::call(message_bytes);
            call.preimage.push((LEAF_COLUMN, 0));
            prop_assert!(compile(leaves, roots, &[call]).is_err());
        }
    }
}
