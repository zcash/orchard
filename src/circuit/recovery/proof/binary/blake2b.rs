//! Unkeyed personalized BLAKE2b-512 for Orchard's delegated PRFexpand calls.

use alloc::vec::Vec;
use core::array;

use super::{xor, Blake2bCall, Builder, Word, MIX, NIBBLES_PER_BYTE, NIBBLE_BITS};

/// BLAKE2b operates on 64-bit words.
const WORD_BITS: usize = u64::BITS as usize;
/// BLAKE2b's block contains sixteen 64-bit message words.
const BLOCK_BYTES: usize = 128;
/// Number of words in the BLAKE2b compression state and message block.
const BLOCK_WORDS: usize = BLOCK_BYTES / core::mem::size_of::<u64>();
/// BLAKE2b-512 emits eight words and retains eight chaining-value words.
const DIGEST_WORDS: usize = halo2_gadgets::blake2b::DIGEST_WORDS;
/// BLAKE2b uses twelve rounds, cycling its ten-round message schedule.
const ROUNDS: usize = 12;
/// Digest length 64, key length zero, fanout one, and depth one.
const PARAMETER_WORD: u64 = 0x0101_0040;
/// The counter occupies the fifth word of the fixed half of the state.
const COUNTER_WORD: usize = 4;
/// The final-block flag occupies the seventh word of that state half.
const FINAL_WORD: usize = 6;
/// Personalization starts at the seventh chaining-value word.
const PERSONALIZATION_WORD: usize = 6;
/// Right rotations in BLAKE2b's G function, in execution order.
const ROTATIONS: [usize; 4] = [32, 24, 16, 63];
/// BLAKE2b IV, specified in RFC 7693, section 2.6.
const IV: [u64; DIGEST_WORDS] = [
    0x6a09e667f3bcc908,
    0xbb67ae8584caa73b,
    0x3c6ef372fe94f82b,
    0xa54ff53a5f1d36f1,
    0x510e527fade682d1,
    0x9b05688c2b3e6c1f,
    0x1f83d9abfb41bd6b,
    0x5be0cd19137e2179,
];
/// BLAKE2b message permutations, specified in RFC 7693, section 2.7.
const SIGMA: [[usize; BLOCK_WORDS]; 10] = [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
    [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
    [11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
    [7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
    [9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
    [2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
    [12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
    [13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
    [6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
    [10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0],
];

impl Builder {
    fn mix_blake2b(
        &mut self,
        [mut a, mut b, mut c, mut d]: [Word<WORD_BITS>; 4],
        x: &Word<WORD_BITS>,
        y: &Word<WORD_BITS>,
    ) -> [Word<WORD_BITS>; 4] {
        a = self.add_three(a, b.clone(), x);
        d = Self::xor_rotate(&d, &a, ROTATIONS[0]);
        c = self.add(c, d.clone());
        b = Self::xor_rotate(&b, &c, ROTATIONS[1]);
        a = self.add_three(a, b.clone(), y);
        d = Self::xor_rotate(&d, &a, ROTATIONS[2]);
        c = self.add(c, d.clone());
        b = Self::xor_rotate(&b, &c, ROTATIONS[3]);
        [a, b, c, d]
    }

    /// Allocate the message, bind every captured nibble, and bind every output word.
    pub(super) fn blake2b(&mut self, call: &Blake2bCall) -> Result<(), &'static str> {
        if !call.preimage.len().is_multiple_of(NIBBLES_PER_BYTE) {
            return Err("BLAKE2b preimage must contain whole bytes");
        }
        let bytes = call.preimage.len() / NIBBLES_PER_BYTE;
        let message: Vec<_> = (0..call.preimage.len() * NIBBLE_BITS)
            .map(|_| self.input())
            .collect();
        for (&cell, bits) in call.preimage.iter().zip(message.chunks_exact(NIBBLE_BITS)) {
            self.circuit.bind(cell, bits)?;
        }

        let mut initial = IV;
        initial[0] ^= PARAMETER_WORD;
        for (word, personal) in initial[PERSONALIZATION_WORD..].iter_mut().zip(
            call.personalization
                .chunks_exact(core::mem::size_of::<u64>()),
        ) {
            *word ^= u64::from_le_bytes(personal.try_into().expect("one personalization word"));
        }
        let mut h = initial.map(Self::constant_word::<WORD_BITS>);
        let blocks = bytes.div_ceil(BLOCK_BYTES).max(1);
        for block in 0..blocks {
            let message_words: [Word<WORD_BITS>; BLOCK_WORDS] = array::from_fn(|word| {
                array::from_fn(|bit| {
                    message
                        .get(block * u8::BITS as usize * BLOCK_BYTES + word * WORD_BITS + bit)
                        .cloned()
                        .unwrap_or_default()
                })
            });
            let mut iv = IV;
            iv[COUNTER_WORD] ^= ((block + 1) * BLOCK_BYTES).min(bytes) as u64;
            if block + 1 == blocks {
                iv[FINAL_WORD] = !iv[FINAL_WORD];
            }
            let mut state: [Word<WORD_BITS>; BLOCK_WORDS] = array::from_fn(|i| {
                if i < DIGEST_WORDS {
                    h[i].clone()
                } else {
                    Self::constant_word(iv[i - DIGEST_WORDS])
                }
            });
            for round in 0..ROUNDS {
                for (positions, words) in MIX
                    .into_iter()
                    .zip(SIGMA[round % SIGMA.len()].chunks_exact(2))
                {
                    let result = self.mix_blake2b(
                        positions.map(|position| state[position].clone()),
                        &message_words[words[0]],
                        &message_words[words[1]],
                    );
                    for (position, value) in positions.into_iter().zip(result) {
                        state[position] = value;
                    }
                }
            }
            for (i, word) in h.iter_mut().enumerate() {
                *word = array::from_fn(|bit| {
                    xor(
                        xor(word[bit].clone(), &state[i][bit]),
                        &state[i + DIGEST_WORDS][bit],
                    )
                });
            }
        }
        for (cell, word) in call.digest.into_iter().zip(h) {
            let word = word.map(|bit| self.assign(bit, None));
            self.circuit.bind(cell, &word)?;
        }
        Ok(())
    }
}

#[cfg(test)]
pub(super) mod testing {
    use alloc::{vec, vec::Vec};
    use core::array;
    use halo2_gadgets::blake2b::PERSONALIZATION_BYTES;
    use proptest::prelude::*;

    use super::*;
    use crate::note::PRF_EXPAND_PERSONALIZATION;

    /// Includes two-block and three-block messages in addition to PRFexpand sizes.
    pub(in super::super) const MAX_MESSAGE_BYTES: usize = 2 * BLOCK_BYTES + 1;
    /// The native-digest comparison needs few samples because it tests many sizes.
    const HASH_CASES: u32 = 2;
    /// Three representative one-byte-tagged PRFexpand input widths.
    const PRF_FIELD_COUNTS: [usize; 3] = [1, 2, 3];
    /// These dummy cell columns distinguish inputs from outputs in builder tests.
    const INPUT_COLUMN: usize = 0;
    /// The output is bound to its own dummy column.
    const OUTPUT_COLUMN: usize = 1;

    pub(in super::super) fn call(message_bytes: usize) -> Blake2bCall {
        Blake2bCall {
            preimage: (0..message_bytes * NIBBLES_PER_BYTE)
                .map(|row| (INPUT_COLUMN, row))
                .collect(),
            digest: array::from_fn(|word| (OUTPUT_COLUMN, word)),
            personalization: *PRF_EXPAND_PERSONALIZATION,
            message_bytes,
        }
    }

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(HASH_CASES))]

        #[test]
        fn personalized_hash_matches_native_for_block_boundaries(
            bytes in prop::collection::vec(any::<u8>(), MAX_MESSAGE_BYTES),
            alternate_personalization in any::<[u8; PERSONALIZATION_BYTES]>(),
        ) {
            let mut lengths = vec![0, BLOCK_BYTES - 1, BLOCK_BYTES, BLOCK_BYTES + 1, MAX_MESSAGE_BYTES];
            lengths.extend(PRF_FIELD_COUNTS.map(|count| count * super::super::FIELD_BYTES + 1));
            for length in lengths {
                for personalization in [*PRF_EXPAND_PERSONALIZATION, alternate_personalization] {
                    let mut call = call(length);
                    call.personalization = personalization;
                    let mut builder = Builder::default();
                    builder.blake2b(&call).unwrap();
                    let digest_start = builder.circuit.bit_count() - DIGEST_WORDS * WORD_BITS;
                    let circuit = builder.circuit.build();
                    let inputs: Vec<_> = bytes[..length].iter().copied().flat_map(super::super::byte_bits).collect();
                    let bits = circuit.evaluate(&inputs).unwrap();
                    let expected = blake2b_simd::Params::new().personal(&personalization).hash(&bytes[..length]);
                    let expected: Vec<_> = expected.as_bytes().iter().copied().flat_map(super::super::byte_bits).collect();
                    prop_assert_eq!(&bits[digest_start..], expected);
                    prop_assert_eq!(circuit.input_count(), length * u8::BITS as usize);
                }
            }
        }
    }
}
