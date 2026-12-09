//! Orchard's leaf, root, and hash bindings for the binary circuit.
//!
//! Halo 2 supplies the synthesis traversal. This module interprets the captured
//! regions and advice columns according to the recovery statement.

use alloc::{collections::BTreeMap, format, string::String, vec::Vec};

use halo2_gadgets::blake2b::{DIGEST_WORDS, NIBBLES_PER_BYTE, PERSONALIZATION_BYTES};
use halo2_proofs::plonk::{
    bitz::{advice_column_index, CellAddress, CircuitLayout},
    ConstraintSystem,
};

use crate::note::PRF_EXPAND_PERSONALIZATION;

use super::super::{
    payment::LEAF_REGION, Config, IronwoodJoinSplit, NOTES, ROOT_LIMBS, ROOT_REGION, ROW_LOG,
};
use super::preimages;

/// Each membership boundary binds the commitment, rho, and note value.
pub(super) const LEAF_FIELDS: usize = 3;

/// One complete captured BLAKE2b evaluation, in synthesis order.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(in super::super) struct Blake2bCall {
    /// Least-significant nibble first within each input byte.
    pub(in super::super) preimage: Vec<CellAddress>,
    /// Eight little-endian 64-bit words of the complete BLAKE2b-512 digest.
    pub(in super::super) digest: [CellAddress; DIGEST_WORDS],
    /// Personalization belongs to the relation, never to the witness.
    pub(in super::super) personalization: [u8; PERSONALIZATION_BYTES],
    /// Exact byte length, checked against the protocol's call schedule.
    pub(in super::super) message_bytes: usize,
}

#[derive(Debug)]
pub(super) struct Layout {
    pub(super) leaves: [[CellAddress; LEAF_FIELDS]; NOTES],
    pub(super) roots: [[CellAddress; ROOT_LIMBS]; NOTES],
    pub(super) hashes: Vec<Blake2bCall>,
}

impl Layout {
    pub(super) fn from_circuit<const BINARY_BLAKE2B: bool>(
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
    ) -> Result<Self, String> {
        let config = Config::configure::<BINARY_BLAKE2B>(&mut ConstraintSystem::default());
        let capture = config.input_hashes[0]
            .binary_capture()
            .map(|cols| cols.map(advice_column_index));
        let mut leaves = BTreeMap::<_, Vec<CellAddress>>::new();
        let mut roots = BTreeMap::<_, Vec<CellAddress>>::new();
        let mut hashes = BTreeMap::<_, (Vec<usize>, Vec<usize>)>::new();
        CircuitLayout::from_circuit(ROW_LOG, circuit, |region, name, (column, row)| {
            if name == LEAF_REGION {
                leaves.entry(region).or_default().push((column, row));
            } else if name == ROOT_REGION {
                roots.entry(region).or_default().push((column, row));
            }
            if let Some([input, output]) = capture {
                if column == input {
                    hashes.entry(region).or_default().0.push(row);
                } else if column == output {
                    hashes.entry(region).or_default().1.push(row);
                }
            }
        })
        .map_err(|error| format!("recovery layout synthesis: {error:?}"))?;

        let leaves = leaves
            .into_values()
            .map(|mut cells| {
                cells.sort_unstable_by_key(|&(_, row)| row);
                cells
                    .try_into()
                    .map_err(|_| String::from("expected cmx, rho, and value in each recovery leaf"))
            })
            .collect::<Result<Vec<_>, _>>()?
            .try_into()
            .map_err(|_| String::from("expected one recovery leaf per input"))?;

        let roots = roots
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

        let mut calls = Vec::new();
        if let Some([input, output]) = capture {
            for (mut preimages, mut digests) in hashes.into_values() {
                preimages.sort_unstable();
                digests.sort_unstable();
                if preimages.windows(2).any(|pair| pair[0] == pair[1])
                    || digests.windows(2).any(|pair| pair[0] == pair[1])
                {
                    return Err("duplicate binary BLAKE2b capture cell".into());
                }
                let mut digests = digests.into_iter();
                for rows in preimages.chunk_by(|a, b| *a + 1 == *b) {
                    if rows.len() % NIBBLES_PER_BYTE != 0 {
                        return Err("binary BLAKE2b preimage has an incomplete byte".into());
                    }
                    let start = rows[0];
                    let digest = core::array::from_fn(|word| (output, start + word));
                    if digest.iter().any(|&(_, row)| digests.next() != Some(row)) {
                        return Err("binary BLAKE2b capture has an incomplete digest".into());
                    }
                    let call = Blake2bCall {
                        preimage: rows.iter().map(|&row| (input, row)).collect(),
                        digest,
                        personalization: *PRF_EXPAND_PERSONALIZATION,
                        message_bytes: rows.len() / NIBBLES_PER_BYTE,
                    };
                    calls.push(call);
                }
                if digests.next().is_some() {
                    return Err("binary BLAKE2b digest has no captured preimage".into());
                }
            }
            if calls.len() != preimages::CALLS {
                return Err("expected every delegated BLAKE2b call".into());
            }
            if calls
                .iter()
                .map(|hash| hash.message_bytes)
                .ne(preimages::lengths())
            {
                return Err("captured BLAKE2b lengths differ from the protocol call order".into());
            }
        }
        Ok(Self {
            leaves,
            roots,
            hashes: calls,
        })
    }
}
