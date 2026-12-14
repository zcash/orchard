//! Orchard's leaf and root bindings for the binary circuit, and its delegated hashes.
//!
//! Halo 2 supplies the synthesis traversal, and its BLAKE2b gadget finds the hashes
//! that it delegated. This module interprets the leaf and root regions according to
//! the recovery statement, and checks the hashes against the protocol's schedule.

use alloc::{collections::BTreeMap, format, string::String, vec::Vec};

use halo2_gadgets::blake2b::binary::{CapturedHash, CapturedHashes};
use halo2_proofs::plonk::{
    hinoki::{advice_column_index, CellAddress, CircuitLayout},
    ConstraintSystem,
};

use super::super::{
    payment::LEAF_REGION, Config, IronwoodJoinSplit, NOTES, PRF_EXPAND_PERSONALIZATION, ROOT_LIMBS,
    ROOT_REGION, ROW_LOG,
};
use super::preimages;

/// Each membership leaf hashes the commitment and rho.
pub(super) const LEAF_FIELDS: usize = 2;

#[derive(Debug)]
pub(super) struct Layout {
    pub(super) leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    pub(super) roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    /// Every delegated BLAKE2b call, in synthesis order.
    pub(super) hashes: Vec<CapturedHash>,
}

impl Layout {
    pub(super) fn from_circuit<const BINARY_BLAKE2B: bool>(
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
    ) -> Result<Self, String> {
        let config = Config::configure::<BINARY_BLAKE2B>(&mut ConstraintSystem::default());
        // Every lane shares the capture columns of the first.
        let mut hashes = config.input_hashes[0]
            .binary_capture()
            .map(CapturedHashes::new);
        let mut leaves = BTreeMap::<_, Vec<CellAddress>>::new();
        let mut roots = BTreeMap::<_, Vec<CellAddress>>::new();
        let synthesized = CircuitLayout::from_circuit(ROW_LOG, circuit, |region, name, cell| {
            if name == LEAF_REGION {
                leaves.entry(region).or_default().push(cell);
            } else if name == ROOT_REGION {
                roots.entry(region).or_default().push(cell);
            }
            if let Some(hashes) = &mut hashes {
                hashes.visit(region, cell);
            }
        })
        .map_err(|error| format!("recovery layout synthesis: {error:?}"))?;
        // Key generation looks for missing bindings only where the circuit requires them.
        if synthesized
            .binary_binding_context(config.membership)
            .is_none()
        {
            return Err("recovery membership cells do not require binary bindings".into());
        }
        let membership = advice_column_index(config.membership);

        let leaves: [[CellAddress; LEAF_FIELDS]; NOTES] = leaves
            .into_values()
            .map(|mut cells| {
                cells.sort_unstable_by_key(|&(_, row)| row);
                cells
                    .try_into()
                    .map_err(|_| String::from("expected cmx and rho in each recovery leaf"))
            })
            .collect::<Result<Vec<_>, _>>()?
            .try_into()
            .map_err(|_| String::from("expected one recovery leaf per input"))?;

        let roots: [[CellAddress; ROOT_LIMBS]; NOTES] = roots
            .into_values()
            .map(|mut cells| {
                cells.sort_unstable_by_key(|&(_, row)| row);
                cells
                    .try_into()
                    .map_err(|_| String::from("expected both limbs of each recovery root"))
            })
            .collect::<Result<Vec<_>, _>>()?
            .try_into()
            .map_err(|_| String::from("expected one recovery root per input"))?;
        if leaves
            .iter()
            .flatten()
            .chain(roots.iter().flatten())
            .any(|&(column, _)| column != membership)
        {
            return Err("recovery leaf or root cell outside the membership column".into());
        }

        let hashes = match hashes {
            Some(hashes) => {
                let hashes = hashes.finish()?;
                if hashes.len() != preimages::CALLS {
                    return Err("expected every delegated BLAKE2b call".into());
                }
                if hashes
                    .iter()
                    .any(|hash| hash.personalization() != PRF_EXPAND_PERSONALIZATION)
                {
                    return Err("unexpected recovery PRFexpand personalization".into());
                }
                if hashes
                    .iter()
                    .map(CapturedHash::message_bytes)
                    .ne(preimages::lengths())
                {
                    return Err(
                        "captured BLAKE2b lengths differ from the protocol call order".into(),
                    );
                }
                hashes
            }
            None if BINARY_BLAKE2B => return Err("missing recovery BLAKE2b capture".into()),
            None => Vec::new(),
        };
        Ok(Self {
            leaves,
            roots,
            hashes,
        })
    }
}
