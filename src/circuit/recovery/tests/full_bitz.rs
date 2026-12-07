//! Full proof roundtrip for the BLAKE3 recovery variant.

use alloc::vec::Vec;
use std::{collections::BTreeMap, println, time::Instant};

use crate::note::PRF_EXPAND_PERSONALIZATION;
use ff::{Field, PrimeField};
use halo2_proofs::dev::MockProver;
use halo2_proofs::{
    dev::plonk_fixture::{advice_column_index, synthesize_advice, PlonkFixture},
    plonk::{
        bitz::{fixture_paths, Blake2bCall, Digest, Key, OpeningProfile, Proof},
        Circuit, ConstraintSystem,
    },
};

use super::{
    super::{payment::LEAF_REGION, tree::LegacyLeaf, FIELD_BYTES, ROOT_ROW},
    fixture_with_values, join_split_fixture, Fp, Instance, IronwoodJoinSplit, NOTES, ROW_LOG,
};

const DEFAULT_RUNS: usize = 4;
const LEAF_FIELDS: usize = 3;
const LEAF_BYTES: usize = 2 * FIELD_BYTES;

fn encoded_leaves(circuit: &IronwoodJoinSplit) -> [[u8; LEAF_BYTES]; NOTES] {
    circuit.inputs.each_ref().map(|input| {
        let mut bytes = [0; LEAF_BYTES];
        input.note.as_ref().map(|note| {
            let leaf = LegacyLeaf::from(note);
            bytes[..FIELD_BYTES].copy_from_slice(leaf.cmx.inner().to_repr().as_ref());
            bytes[FIELD_BYTES..].copy_from_slice(leaf.rho.into_inner().to_repr().as_ref());
        });
        bytes
    })
}

fn bitz_circuit<const BINARY_BLAKE2B: bool>(
    original: IronwoodJoinSplit,
    public: &Instance,
) -> (IronwoodJoinSplit<true, BINARY_BLAKE2B>, Vec<Vec<Fp>>) {
    // The 32-byte BLAKE3 anchor is supplied to the BitZ verifier.
    let mut instance = public.to_halo2_instance();
    instance[0][ROOT_ROW] = Fp::ZERO;
    let circuit = IronwoodJoinSplit::<true, BINARY_BLAKE2B> {
        sk: original.sk,
        inputs: original.inputs,
        outputs: original.outputs,
    };
    (circuit, instance)
}

fn captured_hashes(fixture: &PlonkFixture<'_, Fp>) -> Vec<Blake2bCall> {
    let config = IronwoodJoinSplit::<true, true>::configure(&mut ConstraintSystem::default());
    let [input, output] = config.hashes[0]
        .binary_capture()
        .unwrap()
        .map(advice_column_index);
    let mut regions = BTreeMap::<usize, (Vec<usize>, Vec<usize>)>::new();
    for (region, _, column, row) in fixture.assigned_advice_by_region() {
        if column == input {
            regions.entry(region).or_default().0.push(row);
        } else if column == output {
            regions.entry(region).or_default().1.push(row);
        }
    }
    let mut hashes = Vec::new();
    for (mut inputs, mut outputs) in regions.into_values() {
        inputs.sort_unstable();
        outputs.sort_unstable();
        let mut outputs = outputs.into_iter();
        for rows in inputs.chunk_by(|a, b| *a + 1 == *b) {
            let first = rows[0];
            let digest = core::array::from_fn(|i| {
                assert_eq!(outputs.next(), Some(first + i));
                (output, first + i)
            });
            hashes.push(Blake2bCall {
                preimage: rows.iter().map(|&row| (input, row)).collect(),
                digest,
                personalization: *PRF_EXPAND_PERSONALIZATION,
            });
        }
        assert!(outputs.next().is_none());
    }
    hashes
}

#[test]
#[ignore = "local recovery proof benchmark"]
fn full_recovery_bitz() {
    let backend = std::env::var("IRONWOOD_BLAKE2B_BACKEND");
    if backend.as_deref() == Ok("pallas") {
        full_recovery::<false>();
    } else {
        full_recovery::<true>();
    }
}

fn full_recovery<const BINARY_BLAKE2B: bool>() {
    let (original, public) = join_split_fixture();
    let leaves = encoded_leaves(&original);
    let paths = fixture_paths(leaves);
    let anchor = paths[0].native_root();
    assert_eq!(anchor, paths[1].native_root());
    let (circuit, instance) = bitz_circuit::<BINARY_BLAKE2B>(original, &public);
    let start = Instant::now();
    let mock = MockProver::run(ROW_LOG, &circuit, instance.clone()).unwrap();
    let mock_synthesis_ms = start.elapsed().as_secs_f64() * 1_000.0;
    mock.assert_satisfied();
    let fixture = mock.plonk_fixture();
    let mut leaf_regions = BTreeMap::<usize, Vec<(usize, usize)>>::new();
    for (region, name, column, row) in fixture.assigned_advice_by_region() {
        if name == LEAF_REGION {
            leaf_regions.entry(region).or_default().push((column, row));
        }
    }
    let leaf_cells: [[(usize, usize); LEAF_FIELDS]; NOTES] = leaf_regions
        .into_values()
        .map(|mut cells| {
            cells.sort_by_key(|&(_, row)| row);
            cells.try_into().unwrap()
        })
        .collect::<Vec<_>>()
        .try_into()
        .unwrap();
    let specs = std::env::var("IRONWOOD_FULL_BITZ_PROFILES")
        .unwrap_or_else(|_| "beep:5-8/4/16/17/0".into());
    let row_log = std::env::var("IRONWOOD_FULL_BITZ_ROW_LOG")
        .ok()
        .map(|row_log| row_log.parse().unwrap());
    let profiles: Vec<_> = specs
        .split(',')
        .map(|spec| {
            let mut fields = spec.split('/');
            let profile = OpeningProfile {
                ladder: fields.next().unwrap(),
                recursive_k: fields.next().map_or(4, |n| n.parse().unwrap()),
                query_grinding: fields.next().map_or(0, |n| n.parse().unwrap()),
                row_log: fields.next().map(|n| n.parse().unwrap()).or(row_log),
                final_log: fields.next().map_or(5, |n| n.parse().unwrap()),
            };
            assert!(fields.next().is_none());
            (spec, profile)
        })
        .collect();
    let hashes = if BINARY_BLAKE2B {
        captured_hashes(&fixture)
    } else {
        Vec::new()
    };
    if BINARY_BLAKE2B {
        assert_eq!(hashes.len(), 8);
        assert_eq!(
            hashes
                .iter()
                .map(|hash| (hash.preimage.len() / 2).div_ceil(128))
                .sum::<usize>(),
            10
        );
    }
    let start = Instant::now();
    let mut key = Key::new_with_blake2b(&fixture, leaf_cells, &hashes, profiles[0].1).unwrap();
    println!(
        "full_bitz mock_synthesis_ms={mock_synthesis_ms:.3} key_ms={:.3}",
        start.elapsed().as_secs_f64() * 1_000.0
    );
    let runs = std::env::var("IRONWOOD_FULL_BITZ_RUNS")
        .ok()
        .map_or(DEFAULT_RUNS, |value| value.parse().unwrap());
    for run in 0..runs {
        // Vary case values while preserving both input scopes and value balance.
        let (case, public) = fixture_with_values([9 + run as u64, 5], [7 + run as u64, 6], [2, 3]);
        let paths = fixture_paths(encoded_leaves(&case));
        let anchor = paths[0].native_root();
        assert_eq!(anchor, paths[1].native_root());
        let (circuit, instance) = bitz_circuit::<BINARY_BLAKE2B>(case, &public);
        for offset in 0..profiles.len() {
            let index = if run % 2 == 0 {
                (2 * run + offset) % profiles.len()
            } else {
                (2 * run + profiles.len() - offset) % profiles.len()
            };
            let (spec, profile) = profiles[index];
            key.select_opening_profile(profile).unwrap();
            let start = Instant::now();
            let advice = synthesize_advice(ROW_LOG, &circuit, &instance).unwrap();
            let synthesis_ms = start.elapsed().as_secs_f64() * 1_000.0;
            if run == 0 && offset == 0 {
                assert!(fixture
                    .advice()
                    .zip(&advice)
                    .all(|(expected, actual)| expected.eq(actual.iter().copied())));
            }
            let start = Instant::now();
            let bytes = key
                .prove_with_advice(&advice, &instance, anchor, &paths)
                .unwrap()
                .to_bytes();
            let prove_ms = start.elapsed().as_secs_f64() * 1_000.0;
            let start = Instant::now();
            let proof = Proof::from_bytes(&key, &bytes).unwrap();
            assert!(key.verify(&instance, anchor, &proof));
            let verify_ms = start.elapsed().as_secs_f64() * 1_000.0;
            println!("proof hash={}", blake3::hash(&bytes));
            println!(
                "full_bitz run={run} bytes={} prove_ms={prove_ms:.3} decode_verify_ms={verify_ms:.3} synthesis_ms={synthesis_ms:.3} profile={spec}",
                bytes.len()
            );
            if run == 0 && profiles.len() == 1 {
                let mut other_root = anchor;
                other_root[0] ^= 1;
                assert!(!key.verify(&instance, other_root, &proof));
                let mut other_instance = instance.clone();
                other_instance[2][0] += Fp::ONE;
                assert!(!key.verify(&other_instance, anchor, &proof));
                assert!(Proof::from_bytes(&key, &bytes[..bytes.len() - 1]).is_none());
                if profile.ladder.starts_with("beep:") {
                    let mut altered_binding = bytes.clone();
                    altered_binding[size_of::<Digest>()] ^= 1;
                    let altered = Proof::from_bytes(&key, &altered_binding).unwrap();
                    assert!(!key.verify(&instance, anchor, &altered));
                }
                let mut altered = bytes;
                *altered.last_mut().unwrap() ^= 1;
                let altered = Proof::from_bytes(&key, &altered).unwrap();
                assert!(!key.verify(&instance, anchor, &altered));
            }
        }
    }
    if BINARY_BLAKE2B && std::env::var_os("IRONWOOD_FULL_BITZ_CHECK_HASH").is_some() {
        let mut swapped = hashes;
        swapped[0].digest.swap(0, 1);
        let key = Key::new_with_blake2b(&fixture, leaf_cells, &swapped, profiles[0].1).unwrap();
        assert!(key.prove(&fixture, &instance, anchor, &paths).is_err());
        println!("full_bitz rejects a BLAKE2b digest with swapped words");
    }
    if std::env::var_os("IRONWOOD_FULL_BITZ_CHECK_LEAF").is_some() {
        let mut leaves = leaves;
        leaves[0][0] ^= 1;
        let fake_paths = fixture_paths(leaves);
        let fake_root = fake_paths[0].native_root();
        assert_eq!(fake_root, fake_paths[1].native_root());
        assert!(key
            .prove(&fixture, &instance, fake_root, &fake_paths)
            .is_err());
        println!("full_bitz rejects a valid BLAKE3 path for an unrelated leaf");

        let mut wrong_path = paths.clone();
        wrong_path[0].siblings[0][0] ^= 1;
        assert_ne!(wrong_path[0].native_root(), anchor);
        assert!(key.prove(&fixture, &instance, anchor, &wrong_path).is_err());
        println!("full_bitz rejects a changed sibling for the correct leaf");
    }
    if std::env::var_os("IRONWOOD_FULL_BITZ_CHECK_DUMMY").is_some() {
        let (original, public) = fixture_with_values([9, 0], [6, 3], [0, 0]);
        let leaves = encoded_leaves(&original);
        let [real, _] = fixture_paths(leaves);
        let mut other_tree = leaves;
        other_tree[0][0] ^= 1;
        let [_, dummy] = fixture_paths(other_tree);
        let root = real.native_root();
        assert_ne!(root, dummy.native_root());
        let (circuit, instance) = bitz_circuit::<BINARY_BLAKE2B>(original, &public);
        let advice = synthesize_advice(ROW_LOG, &circuit, &instance).unwrap();
        let paths = [real, dummy];
        let proof = key
            .prove_with_advice(&advice, &instance, root, &paths)
            .unwrap();
        assert!(key.verify(&instance, root, &proof));
        println!("full_bitz proves a zero-value input whose path does not reach the anchor");
    }
}
