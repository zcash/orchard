//! The rehashed Ironwood note commitment tree that the recovery circuit opens.
//!
//! ZIP 2005 leaves the hash of this tree open. Poseidon is a placeholder for it:
//! constraining BLAKE3 over a prime field took about half of the circuit. A leaf hashes
//! the extracted commitment of a note with its `rho`.

use alloc::vec::Vec;
use ff::Field;
use halo2_gadgets::poseidon::primitives::{ConstantLength, Hash, P128Pow5T3};

use crate::{
    constants::MERKLE_DEPTH_ORCHARD,
    note::{ExtractedNoteCommitment, Rho},
    Note,
};

use super::Fp;

// Domain tags for leaves, empty leaves, and the first internal level.
pub(super) const LEGACY_LEAF_DOMAIN: u64 = 5;
const LEGACY_EMPTY_DOMAIN: u64 = 6;
pub(super) const LEGACY_NODE_DOMAIN: u64 = 7;

/// The rehashed tree has the depth of the Orchard note commitment tree.
pub(super) const DEPTH: usize = MERKLE_DEPTH_ORCHARD;
const CAPACITY: u64 = 1 << DEPTH;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct LegacyLeaf {
    pub(super) cmx: ExtractedNoteCommitment,
    pub(super) rho: Rho,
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
    fn digest(self) -> Fp {
        tree_hash(LEGACY_LEAF_DOMAIN, self.cmx.inner(), self.rho.into_inner())
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct RecoveryAnchor {
    pub(super) root: Fp,
    leaves: u64,
}

#[derive(Clone, Debug)]
pub(super) struct RecoveryPath {
    pub(super) position: u32,
    pub(super) siblings: [Fp; DEPTH],
}

impl RecoveryPath {
    pub(super) fn verifies(&self, leaf: LegacyLeaf, anchor: RecoveryAnchor) -> bool {
        if u64::from(self.position) >= anchor.leaves {
            return false;
        }
        let mut root = leaf.digest();
        for (level, sibling) in self.siblings.into_iter().enumerate() {
            let (left, right) = if self.position >> level & 1 == 0 {
                (root, sibling)
            } else {
                (sibling, root)
            };
            root = parent(level, left, right);
        }
        root == anchor.root
    }
}

/// Retain populated nodes so fixtures can construct Merkle paths.
pub(super) struct RecoveryTree {
    levels: Vec<Vec<Fp>>,
    empty: [Fp; DEPTH + 1],
}

impl RecoveryTree {
    /// Use the original commitment position order, including dummy outputs.
    pub(super) fn build(leaves: impl IntoIterator<Item = LegacyLeaf>) -> Option<Self> {
        let mut first = Vec::new();
        for leaf in leaves {
            if first.len() as u64 == CAPACITY {
                return None;
            }
            first.push(leaf.digest());
        }

        let mut empty = [Fp::ZERO; DEPTH + 1];
        empty[0] = tree_hash(LEGACY_EMPTY_DOMAIN, Fp::ZERO, Fp::ZERO);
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
            leaves: self.levels[0].len() as u64,
        }
    }

    pub(super) fn path(&self, position: u32) -> Option<RecoveryPath> {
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
        Some(RecoveryPath { position, siblings })
    }
}

fn parent(level: usize, left: Fp, right: Fp) -> Fp {
    tree_hash(LEGACY_NODE_DOMAIN + level as u64, left, right)
}

fn tree_hash(domain: u64, left: Fp, right: Fp) -> Fp {
    Hash::<Fp, P128Pow5T3, ConstantLength<3>, 3, 2>::init().hash([Fp::from(domain), left, right])
}
