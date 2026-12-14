//! The BLAKE3 tree that the recovery proof opens. A leaf hashes the canonical
//! encoding of a note’s extracted commitment and rho. Each internal level
//! uses its own derive-key context.

use alloc::{format, string::String, vec::Vec};

use crate::{
    constants::MERKLE_DEPTH_ORCHARD,
    note::{ExtractedNoteCommitment, Rho},
    Note,
};

use super::{Fp, FIELD_BYTES};
use ff::PrimeField;

/// The rehashed tree has the depth of the Orchard note commitment tree.
pub(super) const DEPTH: usize = MERKLE_DEPTH_ORCHARD;
const CAPACITY: u64 = 1 << DEPTH;
/// A BLAKE3 tree digest occupies two little-endian 128-bit public limbs.
pub(super) const ROOT_LIMB_BYTES: usize = size_of::<u128>();
/// Both limbs are needed to retain all 256 bits of a BLAKE3 root.
pub(super) const ROOT_LIMBS: usize = blake3::OUT_LEN / ROOT_LIMB_BYTES;
/// BLAKE3 derive-key context for an empty recovery leaf.
pub(super) const EMPTY_CONTEXT: &str = "Zcash Ironwood recovery empty leaf v1";
/// BLAKE3 derive-key context for a canonical commitment and rho pair.
pub(super) const LEAF_CONTEXT: &str = "Zcash Ironwood recovery leaf v1";
/// Prefix of the BLAKE3 derive-key context for each internal tree level.
const NODE_CONTEXT: &str = "Zcash Ironwood recovery interior node v1";

/// The canonical byte encoding of a BLAKE3 recovery tree digest.
pub(super) type Digest = [u8; blake3::OUT_LEN];

/// A path in the Orchard-owned rehashed commitment tree.
#[derive(Clone)]
pub(super) struct RecoveryPath {
    /// The canonical encoding of the extracted commitment followed by rho.
    pub(super) leaf: [u8; 2 * FIELD_BYTES],
    /// Siblings from the leaf level up to the root.
    pub(super) siblings: [Digest; DEPTH],
    /// The original commitment position, including dummy outputs.
    pub(super) position: u32,
}

impl core::fmt::Debug for RecoveryPath {
    fn fmt(&self, formatter: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        formatter
            .debug_struct("RecoveryPath")
            .finish_non_exhaustive()
    }
}

impl RecoveryPath {
    /// Recompute the full BLAKE3 root without reducing it to a field element.
    pub(super) fn native_root(&self) -> Digest {
        let mut digest = leaf_digest(&self.leaf);
        for (level, sibling) in self.siblings.iter().enumerate() {
            let (left, right) = if self.position & (1 << level) == 0 {
                (digest, *sibling)
            } else {
                (*sibling, digest)
            };
            digest = parent(level, left, right);
        }
        digest
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct LegacyLeaf {
    cmx: ExtractedNoteCommitment,
    rho: Rho,
}

impl From<&Note> for LegacyLeaf {
    fn from(note: &Note) -> Self {
        Self {
            cmx: note.commitment().into(),
            rho: note.rho(),
        }
    }
}

impl LegacyLeaf {
    pub(super) fn encoded(self) -> [u8; 2 * FIELD_BYTES] {
        let mut encoded = [0; 2 * FIELD_BYTES];
        encoded[..FIELD_BYTES].copy_from_slice(&self.cmx.to_bytes());
        encoded[FIELD_BYTES..].copy_from_slice(&self.rho.to_bytes());
        encoded
    }
}

/// Hash the canonical commitment and rho bytes of a recovery leaf.
pub(super) fn leaf_digest(leaf: &[u8; 2 * FIELD_BYTES]) -> Digest {
    blake3::derive_key(LEAF_CONTEXT, leaf)
}

/// The derive-key context separates internal nodes at every tree level.
pub(super) fn node_context(level: usize) -> String {
    format!("{NODE_CONTEXT}, level {level}")
}

/// Hash two child digests in their left-to-right commitment position order.
pub(super) fn parent(level: usize, left: Digest, right: Digest) -> Digest {
    let mut hasher = blake3::Hasher::new_derive_key(&node_context(level));
    hasher.update(&left).update(&right);
    *hasher.finalize().as_bytes()
}

/// The root of the rehashed tree, which the join-split takes as its anchor.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct RecoveryAnchor {
    pub(super) root: Digest,
}

impl RecoveryAnchor {
    /// Encode the low and high halves independently, so no root bits are lost.
    pub(super) fn limbs(self) -> [Fp; ROOT_LIMBS] {
        let (limbs, _) = self.root.as_chunks::<ROOT_LIMB_BYTES>();
        core::array::from_fn(|limb| Fp::from_u128(u128::from_le_bytes(limbs[limb])))
    }
}

/// Retain populated nodes so fixtures can construct Merkle paths.
pub(super) struct RecoveryTree {
    levels: Vec<Vec<Digest>>,
    empty: [Digest; DEPTH + 1],
}

impl RecoveryTree {
    /// Use the original commitment position order, including dummy outputs.
    pub(super) fn build(leaves: impl IntoIterator<Item = LegacyLeaf>) -> Option<Self> {
        let mut first = Vec::new();
        for leaf in leaves {
            if first.len() as u64 == CAPACITY {
                return None;
            }
            first.push(leaf_digest(&leaf.encoded()));
        }

        let mut empty = [Digest::default(); DEPTH + 1];
        empty[0] = blake3::derive_key(EMPTY_CONTEXT, &[]);
        let mut levels = Vec::with_capacity(DEPTH + 1);
        levels.push(first);
        for level in 0..DEPTH {
            empty[level + 1] = parent(level, empty[level], empty[level]);
            let nodes = levels[level]
                .chunks(2)
                .map(|pair| parent(level, pair[0], pair.get(1).copied().unwrap_or(empty[level])))
                .collect();
            levels.push(nodes);
        }
        Some(Self { levels, empty })
    }

    pub(super) fn anchor(&self) -> RecoveryAnchor {
        RecoveryAnchor {
            root: self.levels[DEPTH]
                .first()
                .copied()
                .unwrap_or(self.empty[DEPTH]),
        }
    }

    /// Return a path only if the supplied commitment and rho match the stored leaf.
    pub(super) fn path(&self, position: u32, leaf: LegacyLeaf) -> Option<RecoveryPath> {
        let index = position as usize;
        let stored = self.levels[0].get(index)?;
        let leaf = leaf.encoded();
        if leaf_digest(&leaf) != *stored {
            return None;
        }
        let siblings = core::array::from_fn(|level| {
            let sibling = (index >> level) ^ 1;
            self.levels[level]
                .get(sibling)
                .copied()
                .unwrap_or(self.empty[level])
        });
        Some(RecoveryPath {
            leaf,
            position,
            siblings,
        })
    }
}
