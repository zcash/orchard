//! Membership of a note in the rehashed commitment tree.
//!
//! A segment of the binary circuit reads the extracted commitment and `rho` of the
//! note from their cells, hashes them as the leaf, and hashes that digest with each
//! sibling up the path. The digest of the last level is the computed root, which
//! the segment gives back as two cells.

use alloc::{string::String, vec, vec::Vec};
use core::array;

use ff::PrimeField;
use halo2_gadgets::utilities::blake3::binary::{derive_key_block, THREE_OPERAND_ADDITIONS};
use halo2_proofs::{
    circuit::{
        binary::{input, output, BinaryWire, Segment, SegmentInput, SegmentOutput},
        Layouter, Value,
    },
    plonk::{Advice, Column, Error},
};

use super::{
    tree::{node_context, RecoveryPath, DEPTH, LEAF_CONTEXT, ROOT_LIMBS, ROOT_LIMB_BYTES},
    Cell, Fp, WordAdditionBudgets, ROOT_REGION,
};

/// Each membership leaf hashes the commitment and rho.
const LEAF_FIELDS: usize = 2;
/// The name of each field of a leaf, in the order in which the leaf hashes them.
const LEAF_FIELD_NAMES: [&str; LEAF_FIELDS] = ["cmx", "rho"];
/// Canonical Pasta field encodings use 255 bits; the final encoding bit is zero.
const CANONICAL_BITS: usize = Fp::NUM_BITS as usize;
/// BLAKE3 words have the width specified by the BLAKE3 compression function.
const WORD_BITS: usize = u32::BITS as usize;
/// A BLAKE3 chaining value consists of eight 32-bit words.
const CV_WORDS: usize = blake3::OUT_LEN / size_of::<u32>();
/// A BLAKE3 block holds two chaining values.
const BLOCK_WORDS: usize = 2 * CV_WORDS;
const DIGEST_BITS: usize = blake3::OUT_LEN * u8::BITS as usize;
/// Each root limb contains half of the BLAKE3 digest.
const ROOT_LIMB_BITS: usize = ROOT_LIMB_BYTES * u8::BITS as usize;

type Word = [BinaryWire; WORD_BITS];

/// Hash the leaf of `cmx` and `rho` up `path` in a segment of the binary circuit, and
/// assign both limbs of the root that it computes to `computed`. `annotation` names
/// the segment.
///
/// Nothing constrains the position or the siblings of the path, so the root is that
/// of some tree that holds the leaf. The path draws its word additions from `budgets`.
pub(super) fn recovery_root(
    layouter: &mut impl Layouter<Fp>,
    annotation: impl Fn() -> String,
    computed: Column<Advice>,
    budgets: &mut WordAdditionBudgets,
    [cmx, rho]: [&Cell; LEAF_FIELDS],
    path: Option<&RecoveryPath>,
) -> Result<[Cell; ROOT_LIMBS], Error> {
    let leaf_names: [fn() -> String; LEAF_FIELDS] =
        [|| LEAF_FIELD_NAMES[0].into(), || LEAF_FIELD_NAMES[1].into()];
    // The position and the siblings have no name of their own: each level names its
    // position bit and its sibling.
    let position = |level: usize| match path {
        Some(path) => Value::known(path.position >> level & 1 != 0),
        None => Value::unknown(),
    };
    let siblings: Vec<_> = (0..DEPTH)
        .map(|level| {
            move |bit: usize| match path {
                Some(path) => {
                    let byte = path.siblings[level][bit / u8::BITS as usize];
                    Value::known(byte >> (bit % u8::BITS as usize) & 1 != 0)
                }
                None => Value::unknown(),
            }
        })
        .collect();

    let mut inputs = vec![
        SegmentInput::from_cell(&leaf_names[0], cmx, CANONICAL_BITS),
        SegmentInput::from_cell(&leaf_names[1], rho, CANONICAL_BITS),
        SegmentInput::from_witness(&String::new, DEPTH, &position),
    ];
    inputs.extend(
        siblings
            .iter()
            .map(|bit| SegmentInput::from_witness(&String::new, DIGEST_BITS, bit)),
    );

    let root = layouter.assign_segment(
        &annotation,
        // The leaf and each level of the path hash one block.
        budgets.membership((1 + DEPTH) * THREE_OPERAND_ADDITIONS),
        &inputs,
        |mut segment, inputs| {
            let (leaf, path) = inputs.split_at(LEAF_FIELDS);
            let leaf: Vec<&[BinaryWire]> = leaf.iter().map(|field| &**field).collect();
            let siblings: Vec<&[BinaryWire]> = path[1..].iter().map(|sibling| &**sibling).collect();
            let digest = root(&mut segment, &leaf, &path[0], &siblings)?;
            Ok(vec![SegmentOutput::new(
                || "root".into(),
                digest.as_flattened(),
            )])
        },
    )?;

    layouter.assign_region(
        || ROOT_REGION,
        |mut region| {
            let limbs = (0..ROOT_LIMBS)
                .map(|limb| {
                    let bits = root
                        .first()
                        .and_then(|root| {
                            root.get(limb * ROOT_LIMB_BITS..(limb + 1) * ROOT_LIMB_BITS)
                        })
                        .ok_or(Error::BinaryCircuit("a recovery root has two limbs"))?;
                    region.assign_advice_from_bits(|| "computed root limb", computed, limb, &bits)
                })
                .collect::<Result<Vec<_>, _>>()?;
            Ok(limbs.try_into().expect("both root limbs"))
        },
    )
}

/// The root of the tree that holds the leaf at `position` under `siblings`, from the
/// 255 bits of each field of the leaf.
fn root(
    segment: &mut Segment<'_>,
    leaf: &[&[BinaryWire]],
    position: &[BinaryWire],
    siblings: &[&[BinaryWire]],
) -> Result<[Word; CV_WORDS], Error> {
    let [cmx, rho] = LEAF_FIELD_NAMES;
    let mut digest = segment.nest(
        "leaf",
        (input(|| cmx, leaf[0]), input(|| rho, leaf[1])),
        |segment, (cmx, rho)| {
            // Hash all 256 bits of each encoding. A canonical encoding clears the last one.
            let leaf: Vec<BinaryWire> = [cmx, rho]
                .iter()
                .flat_map(|field| field.iter().cloned().chain([BinaryWire::constant(false)]))
                .collect();
            let node = derive_key_block(segment, LEAF_CONTEXT, &words(&leaf))?;
            Ok(output(|| "node", node))
        },
    )?;
    for (level, (direction, sibling)) in position.iter().zip(siblings).enumerate() {
        let sibling = words(sibling);
        digest = segment.nest(
            "level",
            (
                input(|| "node", &digest),
                input(|| "position bit", direction),
                input(|| "sibling", &sibling),
            ),
            |segment, (node, direction, sibling)| {
                let block = children(segment, &direction, &node, &sibling)?;
                let parent = derive_key_block(segment, &node_context(level), &block)?;
                Ok(output(|| "parent", parent))
            },
        )?;
    }
    Ok(digest)
}

/// The block of a node: `digest` then `sibling`, swapped when `direction` is set.
fn children(
    segment: &mut Segment<'_>,
    direction: &BinaryWire,
    digest: &[Word; CV_WORDS],
    sibling: &[Word; CV_WORDS],
) -> Result<[Word; BLOCK_WORDS], Error> {
    let (left, right) = segment.nest(
        "order the children",
        (
            input(|| "node", digest),
            input(|| "position bit", direction),
            input(|| "sibling", sibling),
        ),
        |segment, (digest, direction, sibling)| {
            let mut left: [Word; CV_WORDS] =
                array::from_fn(|_| array::from_fn(|_| BinaryWire::default()));
            let mut right = left.clone();
            for word in 0..CV_WORDS {
                for bit in 0..WORD_BITS {
                    let (kept, other) = (&digest[word][bit], &sibling[word][bit]);
                    let swap = segment.and(&kept.clone().xor(other)?, &direction)?;
                    left[word][bit] = kept.clone().xor(&swap)?;
                    right[word][bit] = other.clone().xor(&swap)?;
                }
            }
            Ok((output(|| "left", left), output(|| "right", right)))
        },
    )?;
    let mut block = left.into_iter().chain(right);
    Ok(array::from_fn(|_| {
        block.next().expect("a block has both children")
    }))
}

fn words<const N: usize>(bits: &[BinaryWire]) -> [Word; N] {
    assert_eq!(bits.len(), N * WORD_BITS);
    array::from_fn(|word| array::from_fn(|bit| bits[word * WORD_BITS + bit].clone()))
}

#[cfg(test)]
mod tests {
    use ff::FromUniformBytes;
    use halo2_proofs::circuit::binary::{BinaryCircuitBuilder, WordAdditions};
    use proptest::prelude::*;

    use super::super::{tree::Digest, FIELD_BYTES};
    use super::*;

    /// A complete depth-32 binary path is expensive; sample two distinct witnesses.
    const PATH_CASES: u32 = 2;
    /// Wide reduction samples a field element from twice its encoding width.
    const UNIFORM_FIELD_BYTES: usize = 2 * FIELD_BYTES;

    fn byte_bits(byte: u8) -> impl Iterator<Item = bool> {
        (0..u8::BITS).map(move |bit| byte >> bit & 1 != 0)
    }

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(PATH_CASES))]

        #[test]
        fn root_matches_native_with_and_without_word_additions(
            fields in any::<[[u8; UNIFORM_FIELD_BYTES]; LEAF_FIELDS]>(),
            siblings in any::<[Digest; DEPTH]>(),
            position in any::<u32>(),
        ) {
            let mut leaf = [0; LEAF_FIELDS * FIELD_BYTES];
            for (encoded, random) in leaf.chunks_exact_mut(FIELD_BYTES).zip(&fields) {
                encoded.copy_from_slice(&Fp::from_uniform_bytes(random).to_repr());
            }
            let path = RecoveryPath { leaf, siblings, position };
            let mut inputs = Vec::new();
            for field in path.leaf.chunks_exact(FIELD_BYTES) {
                // The remaining encoding bit is a constant, not an input.
                inputs.extend(field.iter().copied().flat_map(byte_bits).take(CANONICAL_BITS));
            }
            inputs.extend((0..DEPTH).map(|level| path.position >> level & 1 != 0));
            inputs.extend(path.siblings.iter().flatten().copied().flat_map(byte_bits));
            let expected: Vec<_> = path.native_root().into_iter().flat_map(byte_bits).collect();

            for word_additions in [
                WordAdditions::default(),
                WordAdditionBudgets::new().membership(usize::MAX),
            ] {
                let mut builder = BinaryCircuitBuilder::new();
                builder.open_segment(0, word_additions);
                let mut input = |bits: usize| -> Vec<BinaryWire> {
                    (0..bits).map(|_| builder.input().unwrap()).collect()
                };
                let leaf = [input(CANONICAL_BITS), input(CANONICAL_BITS)];
                let position = input(DEPTH);
                let siblings: Vec<_> = (0..DEPTH).map(|_| input(DIGEST_BITS)).collect();
                let leaf: Vec<&[BinaryWire]> = leaf.iter().map(Vec::as_slice).collect();
                let siblings: Vec<&[BinaryWire]> = siblings.iter().map(Vec::as_slice).collect();
                let digest = root(&mut Segment::new(&mut builder), &leaf, &position, &siblings).unwrap();
                let digest: Vec<_> = digest.into_iter().flatten().collect();
                let output = builder
                    .output_bits(&SegmentOutput::new(|| "root".into(), &digest))
                    .unwrap()
                    .slots();
                let circuit = builder.build();
                prop_assert_eq!(circuit.input_count(), inputs.len());
                let bits = circuit.evaluate(&inputs).unwrap();
                prop_assert_eq!(&bits[output], &expected[..]);
            }
        }
    }
}
