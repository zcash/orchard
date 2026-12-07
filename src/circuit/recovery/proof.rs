//! Hinoki parameters and the interface between the circuit and its proof.

use alloc::{collections::BTreeMap, vec::Vec};

use halo2_proofs::{
    dev::MockProver,
    plonk::bitz::{CellAddress, Key, OpeningProfile},
};

use super::{payment::LEAF_REGION, tree::RecoveryPath, Fp, IronwoodJoinSplit, NOTES};

const LEAF_FIELDS: usize = 3;

/// BEEP parameters shared by the pinned proof and benchmark.
pub(super) const PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep:5-8",
    recursive_k: 4,
    query_grinding: 16,
    row_log: Some(17),
    final_log: 0,
};

/// Compile the circuit and attach each membership check to its copied leaf cells.
pub(super) fn key_from_fixture(fixture: &MockProver<Fp>) -> Key {
    let fixture = fixture.plonk_fixture();
    let mut regions = BTreeMap::<_, Vec<CellAddress>>::new();
    for (region, name, column, row) in fixture.assigned_advice_by_region() {
        if name == LEAF_REGION {
            regions.entry(region).or_default().push((column, row));
        }
    }
    let leaves: [[CellAddress; LEAF_FIELDS]; NOTES] = regions
        .into_values()
        .map(|mut cells| {
            cells.sort_unstable_by_key(|&(_, row)| row);
            cells.try_into().expect("cmx, rho, and value in each leaf")
        })
        .collect::<Vec<_>>()
        .try_into()
        .expect("one leaf region per input");
    Key::for_signed_recovery(&fixture, leaves, PROFILE).expect("compile recovery for Hinoki")
}

pub(super) fn paths(circuit: &IronwoodJoinSplit) -> [RecoveryPath; NOTES] {
    circuit
        .inputs
        .each_ref()
        .map(|input| input.path.clone().expect("membership witness"))
}
