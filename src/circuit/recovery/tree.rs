//! The BLAKE3 tree that the recovery proof opens. A leaf hashes the canonical
//! encoding of a note’s extracted commitment and rho. Each internal level
//! uses its own derive-key context.

use alloc::vec::Vec;
use halo2_proofs::plonk::bitz::{leaf_digest, parent, Digest, Witness, EMPTY_CONTEXT};

use crate::{
    constants::MERKLE_DEPTH_ORCHARD,
    note::{ExtractedNoteCommitment, Rho},
    Note,
};

use super::FIELD_BYTES;

pub(super) type RecoveryPath = Witness;

/// The rehashed tree has the depth of the Orchard note commitment tree.
pub(super) const DEPTH: usize = MERKLE_DEPTH_ORCHARD;
const CAPACITY: u64 = 1 << DEPTH;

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

/// The root of the rehashed tree, which the join-split takes as its anchor.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct RecoveryAnchor {
    pub(super) root: Digest,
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

    pub(super) fn path(&self, position: u32, leaf: LegacyLeaf) -> Option<RecoveryPath> {
        let index = position as usize;
        if index >= self.levels[0].len() {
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
            leaf: leaf.encoded(),
            position,
            siblings,
        })
    }
}
