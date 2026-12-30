//! The rehashed note commitment tree of a pool that is closed to note creation.
//!
//! The shape of the tree is that of the [commitment tree hash] page of the PQ Zcash
//! book: a leaf is the hash of what its statement chooses, at the layer `LEAF_LAYER`, a
//! node with no right child hashes its left child alone, and an empty subtree is not
//! hashed. Every hash has an address: its pool, its layer, and the position of the
//! leftmost leaf below it.
//!
//! The hash is not the book's `MerkleRehash`, which is BLAKE3's keyed hash with the
//! address in the key. Here it is BLAKE2s-256. The personalization names the pool, and
//! the salt holds the layer and then the position, each as four little-endian bytes. So
//! a root of this tree is not a root of the book's.
//!
//! The book leaves each pool's depth open. The depth is the one that its circuit costs
//! assume for Sapling and Orchard.
//!
//! The circuit does not check which nodes of a path have a sibling: a path with a
//! sibling where the tree has none, or none where it has one, has the tree's root only
//! through a collision. Nor does it bound a position by that of the tree's last leaf, as
//! the book's statements do. A path to the tree's root already gives that bound, so it
//! only adds something for an input of no value, and the book's security argument does
//! not need it.
//!
//! [commitment tree hash]: https://zcash.github.io/pqzcash/interim-pq-protocol/shielded/commitment-tree-hash.html

#[cfg(test)]
use alloc::{vec, vec::Vec};
use core::array;

use halo2_gadgets::utilities::blake2s::{
    personalization, salted_hash, salted_hash_block, Blake2sWord, DIGEST_WORDS,
    PERSONALIZATION_BYTES, SALT_WORDS,
};
use halo2_proofs::{
    circuit::binary::{input, output, BinaryWire, Segment},
    plonk::Error,
};

/// The depth of the rehashed tree of a closed pool.
pub(super) const DEPTH: usize = 27;
/// The layer of the hash of a leaf, which no node has.
const LEAF_LAYER: u32 = 0xff;
pub(super) const WORD_BITS: usize = u32::BITS as usize;

const _: () = assert!(DEPTH <= u32::BITS as usize);

/// A hash of the tree, or a leaf.
pub(super) type Digest = [u8; blake2s_simd::OUTBYTES];

/// A closed pool, by the personalization of its hashes.
#[derive(Clone, Copy, Debug)]
pub(super) struct Pool([u8; PERSONALIZATION_BYTES]);

impl Pool {
    pub(super) const ORCHARD: Self = Self(*b"ZcashORC");
    pub(super) const SAPLING: Self = Self(*b"ZcashSAP");

    /// The hash of `input` at `layer` and `position`.
    fn rehash(self, layer: u32, position: u32, input: &[u8]) -> Digest {
        let mut salt = [0; blake2s_simd::SALTBYTES];
        let (layer_bytes, position_bytes) = salt.split_at_mut(size_of::<u32>());
        layer_bytes.copy_from_slice(&layer.to_le_bytes());
        position_bytes.copy_from_slice(&position.to_le_bytes());
        *blake2s_simd::Params::new()
            .personal(&self.0)
            .salt(&salt)
            .hash(input)
            .as_array()
    }

    /// The leaf at `position` that holds `data`.
    pub(super) fn leaf(self, position: u32, data: &[u8]) -> Digest {
        self.rehash(LEAF_LAYER, position, data)
    }

    /// The node at `layer` above the leaf at `position`, from its children.
    fn node(self, layer: usize, position: u32, left: &Digest, right: Option<&Digest>) -> Digest {
        let leftmost = position & (u32::MAX << layer << 1);
        let input = [&left[..], right.map_or(&[][..], |right| &right[..])].concat();
        self.rehash(layer as u32, leftmost, &input)
    }
}

/// A path from a leaf to the root.
#[derive(Clone)]
pub(super) struct ClosedPath {
    pub(super) position: u32,
    /// The sibling of the node at each layer, from the leaf up. A right child always
    /// has one.
    pub(super) siblings: [Option<Digest>; DEPTH],
}

impl ClosedPath {
    /// The root that the path computes from `leaf` in the tree of `pool`, if a right
    /// child on it has a sibling.
    pub(super) fn root(&self, pool: Pool, leaf: Digest) -> Option<Digest> {
        let mut digest = leaf;
        for (layer, sibling) in self.siblings.iter().enumerate() {
            let (left, right) = if self.position >> layer & 1 == 0 {
                (&digest, sibling.as_ref())
            } else {
                (sibling.as_ref()?, Some(&digest))
            };
            digest = pool.node(layer, self.position, left, right);
        }
        Some(digest)
    }
}

/// Every node of a closed pool's tree, by layer.
#[cfg(test)]
pub(super) struct ClosedTree {
    layers: Vec<Vec<Digest>>,
}

#[cfg(test)]
impl ClosedTree {
    /// Build the tree of `pool` from the data of its leaves, in commitment order.
    pub(super) fn build(pool: Pool, leaves: &[Vec<u8>]) -> Self {
        assert!(!leaves.is_empty() && leaves.len() as u64 <= 1 << DEPTH);
        let mut layers = Vec::with_capacity(DEPTH + 1);
        layers.push(
            leaves
                .iter()
                .zip(0..)
                .map(|(data, position)| pool.leaf(position, data))
                .collect::<Vec<_>>(),
        );
        for layer in 0..DEPTH {
            let parents = layers[layer]
                .chunks(2)
                .zip((0u32..).map(|pair| pair << layer << 1))
                .map(|(pair, position)| pool.node(layer, position, &pair[0], pair.get(1)))
                .collect();
            layers.push(parents);
        }
        Self { layers }
    }

    pub(super) fn root(&self) -> Digest {
        self.layers[DEPTH][0]
    }

    /// The path from the leaf at `position`.
    pub(super) fn path(&self, position: u32) -> ClosedPath {
        let index = position as usize;
        assert!(index < self.layers[0].len());
        ClosedPath {
            position,
            siblings: array::from_fn(|layer| self.layers[layer].get((index >> layer) ^ 1).copied()),
        }
    }
}

/// The 32-bit word of `value`, as constants.
fn constant(value: u32) -> Blake2sWord {
    array::from_fn(|bit| BinaryWire::constant(value >> bit & 1 != 0))
}

/// The salt of the hash at `layer` and the position whose bits are `position`.
fn salt(layer: u32, position: Blake2sWord) -> [Blake2sWord; SALT_WORDS] {
    [constant(layer), position]
}

/// The bits of the root of the tree of `pool`, along a path from the leaf that holds
/// `data` at the position whose bits are `position`.
///
/// At each layer, `siblings` has a bit that says whether the node has a sibling, and
/// the bits of the sibling, which a node without one ignores. The position and the
/// path are not constrained otherwise, so the root is that of some tree that holds the
/// leaf.
pub(super) fn root(
    segment: &mut Segment<'_>,
    pool: Pool,
    data: &[BinaryWire],
    position: &[BinaryWire],
    siblings: &[(BinaryWire, [Blake2sWord; DIGEST_WORDS])],
) -> Result<[Blake2sWord; DIGEST_WORDS], Error> {
    if position.len() != DEPTH || siblings.len() != DEPTH {
        return Err(Error::BinaryCircuit(
            "a path has a position bit and a sibling for each layer",
        ));
    }
    let mut leftmost = constant(0);
    leftmost[..DEPTH].clone_from_slice(position);
    let personal = personalization(&pool.0);
    let mut node = salted_hash(
        segment,
        &salt(LEAF_LAYER, leftmost.clone()),
        &personal,
        data,
    )?;
    for (layer, (is_right, (has_sibling, sibling))) in position.iter().zip(siblings).enumerate() {
        // Clearing the bit leaves the position of the leftmost leaf below the parent.
        leftmost[layer] = BinaryWire::default();
        node = segment.nest(
            "rehashed tree layer",
            (
                input(|| "node", &node),
                input(|| "position bit", is_right),
                input(|| "has sibling", has_sibling),
                input(|| "sibling", sibling),
                input(|| "leftmost position", &leftmost),
            ),
            |segment, (node, is_right, has_sibling, sibling, leftmost)| {
                // Either bit makes two children. If a right child could deny its
                // sibling, its parent would hash it alone, as a left child.
                let either = is_right.clone().xor(&has_sibling)?;
                let has_right = segment.assign(&either, [&is_right, &has_sibling])?;
                let mut block: [Blake2sWord; 2 * DIGEST_WORDS] = array::from_fn(|_| constant(0));
                for word in 0..DIGEST_WORDS {
                    for bit in 0..WORD_BITS {
                        let kept = &node[word][bit];
                        let other = segment.and(&sibling[word][bit], &has_sibling)?;
                        let swap = segment.and(&kept.clone().xor(&other)?, &is_right)?;
                        block[word][bit] = kept.clone().xor(&swap)?;
                        block[DIGEST_WORDS + word][bit] = other.xor(&swap)?;
                    }
                }
                // One digest is 32 bytes, and two are 64.
                let mut length = constant(0);
                length[5] = has_right.clone().not();
                length[6] = has_right;
                let salt = salt(layer as u32, leftmost);
                let parent = salted_hash_block(segment, &salt, &personal, &block, &length)?;
                Ok(output(|| "parent", parent))
            },
        )?;
    }
    Ok(node)
}

#[cfg(test)]
mod tests {
    use halo2_proofs::circuit::binary::{BinaryCircuitBuilder, SegmentOutput, WordAdditions};

    use super::*;

    const LEAVES: u32 = 5;
    const DATA_BYTES: usize = 116;

    fn data(index: u32) -> Vec<u8> {
        vec![index as u8 + 1; DATA_BYTES]
    }

    fn bits(bytes: &[u8]) -> impl Iterator<Item = bool> + '_ {
        bytes
            .iter()
            .flat_map(|&byte| (0..u8::BITS).map(move |bit| byte >> bit & 1 != 0))
    }

    #[test]
    fn every_path_computes_the_root() {
        let leaves: Vec<_> = (0..LEAVES).map(data).collect();
        let tree = ClosedTree::build(Pool::ORCHARD, &leaves);
        // The last leaf is the left child of a node without a right child.
        let last = Pool::ORCHARD.leaf(LEAVES - 1, &leaves[LEAVES as usize - 1]);
        let parent = blake2s_simd::Params::new()
            .personal(b"ZcashORC")
            .salt(&[0, 0, 0, 0, LEAVES as u8 - 1, 0, 0, 0])
            .hash(&last);
        assert_eq!(tree.layers[1].last(), Some(parent.as_array()));

        for position in 0..LEAVES {
            let leaf = Pool::ORCHARD.leaf(position, &leaves[position as usize]);
            let mut path = tree.path(position);
            assert_eq!(path.root(Pool::ORCHARD, leaf), Some(tree.root()));
            // Only a left child can lack a sibling.
            path.siblings[0] = None;
            assert_eq!(path.root(Pool::ORCHARD, leaf).is_none(), position & 1 == 1);
        }
    }

    /// The roots of five leaves of repeated bytes, which Python's `hashlib` computes.
    #[test]
    fn a_root_matches_an_independent_implementation() {
        // The fields of a leaf hold distinct bytes, so that a root fixes their order.
        let leaves = |fields: &[(u8, usize)]| -> Vec<Vec<u8>> {
            (1..=LEAVES as u8)
                .map(|leaf| {
                    let field = |&(byte, length)| vec![leaf + byte; length];
                    fields.iter().flat_map(field).collect()
                })
                .collect()
        };
        let orchard = leaves(&[(0, 32), (1, 32), (2, 32), (3, 52)]);
        assert_eq!(
            ClosedTree::build(Pool::ORCHARD, &orchard).root(),
            [
                197, 173, 89, 71, 252, 249, 75, 73, 104, 251, 243, 211, 27, 152, 190, 62, 119, 6,
                83, 105, 110, 249, 157, 190, 176, 7, 137, 221, 167, 180, 5, 141,
            ]
        );
        let sapling = leaves(&[(0, 32), (2, 32), (3, 52)]);
        assert_eq!(
            ClosedTree::build(Pool::SAPLING, &sapling).root(),
            [
                80, 111, 173, 5, 241, 10, 203, 236, 158, 69, 212, 59, 242, 134, 215, 247, 198, 203,
                171, 164, 166, 63, 78, 190, 59, 189, 133, 101, 28, 157, 57, 97,
            ]
        );
    }

    #[test]
    fn a_path_needs_a_bit_and_a_sibling_for_each_layer() {
        for (bits, siblings) in [(DEPTH - 1, DEPTH), (DEPTH, DEPTH - 1)] {
            let mut builder = BinaryCircuitBuilder::new();
            builder.open_segment(0, WordAdditions::default());
            let absent = (BinaryWire::default(), array::from_fn(|_| constant(0)));
            let root = root(
                &mut Segment::new(&mut builder),
                Pool::ORCHARD,
                &[],
                &vec![BinaryWire::default(); bits],
                &vec![absent; siblings],
            );
            assert!(root.is_err());
        }
    }

    /// The bits of the root that the binary path computes for `path` from `data`.
    fn binary_root(data: &[u8], path: &ClosedPath) -> Vec<bool> {
        let mut inputs: Vec<bool> = bits(data).collect();
        inputs.extend((0..DEPTH).map(|layer| path.position >> layer & 1 != 0));
        for sibling in &path.siblings {
            inputs.push(sibling.is_some());
            inputs.extend(bits(&sibling.unwrap_or([0xa5; blake2s_simd::OUTBYTES])));
        }
        let mut builder = BinaryCircuitBuilder::new();
        builder.open_segment(0, WordAdditions::default());
        let mut next = |count: usize| -> Vec<BinaryWire> {
            (0..count).map(|_| builder.input().unwrap()).collect()
        };
        let leaf = next(data.len() * 8);
        let position = next(DEPTH);
        let siblings: Vec<_> = (0..DEPTH)
            .map(|_| {
                let has = next(1).remove(0);
                let bits = next(blake2s_simd::OUTBYTES * 8);
                (
                    has,
                    array::from_fn(|word| {
                        array::from_fn(|bit| bits[word * WORD_BITS + bit].clone())
                    }),
                )
            })
            .collect();
        let digest = root(
            &mut Segment::new(&mut builder),
            Pool::ORCHARD,
            &leaf,
            &position,
            &siblings,
        )
        .unwrap();
        let slots = builder
            .output_bits(&SegmentOutput::new(|| "root".into(), digest.as_flattened()))
            .unwrap()
            .slots();
        builder.build().evaluate(&inputs).unwrap()[slots].to_vec()
    }

    #[test]
    fn the_binary_path_computes_the_native_root() {
        let leaves: Vec<_> = (0..LEAVES).map(data).collect();
        let tree = ClosedTree::build(Pool::ORCHARD, &leaves);
        let expected: Vec<bool> = bits(&tree.root()).collect();
        // A path with siblings on both sides, and the path of the last leaf, whose
        // nodes lack a sibling on two layers.
        for position in [1, LEAVES - 1] {
            let path = tree.path(position);
            assert_eq!(
                binary_root(&leaves[position as usize], &path),
                expected,
                "{position}"
            );
        }
        // A right child that denies its sibling has no path to the root.
        let mut path = tree.path(1);
        path.siblings[0] = None;
        assert_ne!(binary_root(&leaves[1], &path), expected);
        // Nor has a left child that denies its sibling, or claims one that it lacks.
        for (layer, lie) in [(1, None), (3, Some([0; blake2s_simd::OUTBYTES]))] {
            let mut path = tree.path(1);
            assert_ne!(path.siblings[layer].is_some(), lie.is_some());
            path.siblings[layer] = lie;
            assert_ne!(binary_root(&leaves[1], &path), expected, "layer {layer}");
        }
    }

    /// The paths of a small tree turn right only near the leaves.
    #[test]
    fn a_binary_path_turns_either_way_at_every_layer() {
        let every_other = |first: usize| {
            let turns = (first..DEPTH).step_by(2);
            turns.fold(0, |position, layer| position | 1 << layer)
        };
        let data = data(0);
        for position in [every_other(0), every_other(1)] {
            let path = ClosedPath {
                position,
                siblings: array::from_fn(|layer| Some([layer as u8; blake2s_simd::OUTBYTES])),
            };
            let leaf = Pool::ORCHARD.leaf(position, &data);
            let expected = path.root(Pool::ORCHARD, leaf).unwrap();
            assert_eq!(
                binary_root(&data, &path),
                bits(&expected).collect::<Vec<_>>(),
                "{position:#x}"
            );
        }
    }
}
