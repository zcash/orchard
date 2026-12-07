//! Hinoki parameters and the interface between the circuit and its proof.

use alloc::{collections::BTreeMap, vec::Vec};

use crate::note::PRF_EXPAND_PERSONALIZATION;
use halo2_gadgets::blake2b::DIGEST_WORDS;
use halo2_proofs::{
    dev::{
        plonk_fixture::{advice_column_index, PlonkFixture},
        MockProver,
    },
    plonk::{
        bitz::{Blake2bCall, CellAddress, Key, OpeningProfile},
        ConstraintSystem,
    },
};

use super::{payment::LEAF_REGION, tree::RecoveryPath, Config, Fp, IronwoodJoinSplit, NOTES};

const LEAF_FIELDS: usize = 3;
/// Four shared key derivations and two hashes for each input and output note.
const BLAKE2B_CALLS: usize = 12;

/// BEEP parameters shared by the pinned proof and benchmark.
pub(super) const PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep:5-8",
    recursive_k: 4,
    query_grinding: 16,
    row_log: Some(17),
    final_log: 0,
};

/// Compile the circuit with its captured membership and hash boundaries.
pub(super) fn key_from_fixture<const BINARY_BLAKE2B: bool>(fixture: &MockProver<Fp>) -> Key {
    let fixture = fixture.plonk_fixture();
    let leaves = leaf_cells(&fixture);
    let hashes = if BINARY_BLAKE2B {
        captured_blake2b(&fixture)
    } else {
        Vec::new()
    };
    Key::for_signed_recovery_with_blake2b(&fixture, leaves, &hashes, PROFILE)
        .expect("compile recovery for Hinoki")
}

fn leaf_cells(fixture: &PlonkFixture<'_, Fp>) -> [[CellAddress; LEAF_FIELDS]; NOTES] {
    let mut regions = BTreeMap::<_, Vec<CellAddress>>::new();
    for (region, name, column, row) in fixture.assigned_advice_by_region() {
        if name == LEAF_REGION {
            regions.entry(region).or_default().push((column, row));
        }
    }
    regions
        .into_values()
        .map(|mut cells| {
            cells.sort_unstable_by_key(|&(_, row)| row);
            cells.try_into().expect("cmx, rho, and value in each leaf")
        })
        .collect::<Vec<_>>()
        .try_into()
        .expect("one leaf region per input")
}

fn captured_blake2b(fixture: &PlonkFixture<'_, Fp>) -> Vec<Blake2bCall> {
    let config = Config::configure::<true>(&mut ConstraintSystem::default());
    let [input, output] = config.input_hashes[0]
        .binary_capture()
        .expect("binary capture lanes")
        .map(advice_column_index);
    let mut regions = BTreeMap::<_, (Vec<_>, Vec<_>)>::new();
    for (region, _, column, row) in fixture.assigned_advice_by_region() {
        if column == input {
            regions.entry(region).or_default().0.push(row);
        } else if column == output {
            regions.entry(region).or_default().1.push(row);
        }
    }

    let mut calls = Vec::with_capacity(BLAKE2B_CALLS);
    for (mut preimages, mut digests) in regions.into_values() {
        preimages.sort_unstable();
        digests.sort_unstable();
        let mut digests = digests.into_iter();
        for rows in preimages.chunk_by(|a, b| *a + 1 == *b) {
            let digest: [CellAddress; DIGEST_WORDS] = core::array::from_fn(|word| {
                let row = rows[0] + word;
                assert_eq!(digests.next(), Some(row), "capture each complete digest");
                (output, row)
            });
            calls.push(Blake2bCall {
                preimage: rows.iter().map(|&row| (input, row)).collect(),
                digest,
                personalization: *PRF_EXPAND_PERSONALIZATION,
            });
        }
        assert!(digests.next().is_none(), "every digest has a preimage");
    }
    assert_eq!(calls.len(), BLAKE2B_CALLS, "check every delegated hash");
    calls
}

pub(super) fn paths<const BINARY_BLAKE2B: bool>(
    circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
) -> [RecoveryPath; NOTES] {
    circuit
        .inputs
        .each_ref()
        .map(|input| input.path.clone().expect("membership witness"))
}

#[cfg(test)]
mod tests {
    use super::super::{fixture::join_split_fixture, ROW_LOG};
    use super::*;

    #[test]
    fn rejects_a_misbound_binary_blake2b_digest() {
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let instances = instance.to_halo2_instance();
        let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
        let fixture = fixture.plonk_fixture();
        let mut hashes = captured_blake2b(&fixture);
        hashes[0].digest.swap(0, 1);
        let key =
            Key::for_signed_recovery_with_blake2b(&fixture, leaf_cells(&fixture), &hashes, PROFILE)
                .unwrap();
        let anchor = instance.anchor.root;
        if let Ok(proof) = key.prove(&fixture, &instances, anchor, &paths(&circuit)) {
            assert!(!key.verify(&instances, anchor, &proof));
        }
    }
}
