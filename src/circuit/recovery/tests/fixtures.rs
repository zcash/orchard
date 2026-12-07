//! Pinned circuit digest and Hinoki recovery proof.

use alloc::{vec, vec::Vec};
use std::{fs, println, time::Instant};

use crate::constants::L_VALUE;
use ff::{Field, PrimeField};
use halo2_proofs::{
    dev::MockProver,
    plonk::bitz::{Key, Proof},
};

use super::super::{
    proof::{key_from_fixture, paths},
    Fp, BALANCE_COLUMN, BALANCE_ROW, COMMITMENT_ROW, FIELD_BYTES, NULLIFIER_ROW, PRIMARY_COLUMN,
    ROOT_ROW, ROW_LOG, SIGHASH_COLUMN,
};
use super::join_split_fixture;

const DESCRIPTION_PATH: &str = "src/circuit_data/circuit_description_ironwood_recovery";
const PROOF_PATH: &str = "src/circuit_data/circuit_proof_test_case_ironwood_recovery.bin";

fn read_proof(key: &Key, instances: &[Vec<Fp>], bytes: &[u8]) -> Option<Proof> {
    if !key.accepts_instance(instances) {
        return None;
    }
    Proof::from_bytes(key, bytes)
}

#[test]
fn stored_join_split_proof_verifies() {
    let (circuit, instance) = join_split_fixture();
    let circuit = circuit.with_blake2b::<true>();
    let instances = instance.to_halo2_instance();
    let anchor = instance.anchor.root;
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    let key = key_from_fixture::<true>(&fixture);
    if std::env::var_os("ORCHARD_CIRCUIT_TEST_GENERATE_NEW_PROOF").is_some() {
        fixture.assert_satisfied();
        let start = Instant::now();
        let proof = key
            .prove(
                &fixture.plonk_fixture(),
                &instances,
                anchor,
                &paths(&circuit),
            )
            .unwrap();
        println!("join_split proving_ms={}", start.elapsed().as_millis());
        drop(fixture);
        let start = Instant::now();
        assert!(key.verify(&instances, anchor, &proof));
        println!("join_split verification_ms={}", start.elapsed().as_millis());

        fs::write(DESCRIPTION_PATH, key.circuit_digest()).expect("write the circuit digest");
        let bytes = proof.to_bytes();
        let mut case = anchor.to_vec();
        for field in instances.iter().flatten() {
            case.extend_from_slice(field.to_repr().as_ref());
        }
        case.extend_from_slice(&bytes);
        fs::write(PROOF_PATH, case).expect("write the proof fixture");
        println!("recovery proof_bytes={}", bytes.len());
        return;
    }
    drop(fixture);
    assert_eq!(
        key.circuit_digest().as_slice(),
        include_bytes!("../../../circuit_data/circuit_description_ironwood_recovery"),
        "pinned circuit changed",
    );
    let case =
        include_bytes!("../../../circuit_data/circuit_proof_test_case_ironwood_recovery.bin");
    let (stored_anchor, case) = case.split_at(anchor.len());
    assert_eq!(stored_anchor, anchor);

    let public_len = instances.iter().map(Vec::len).sum::<usize>() * FIELD_BYTES;
    let (public, encoded_proof) = case.split_at(public_len);
    let mut fields = public.chunks_exact(FIELD_BYTES).map(|bytes| {
        Fp::from_repr_vartime(bytes.try_into().unwrap()).expect("canonical public input")
    });
    let canonical: Vec<Vec<Fp>> = instances
        .iter()
        .map(|column| fields.by_ref().take(column.len()).collect())
        .collect();
    assert_eq!(canonical, instances, "pinned public inputs changed");
    let proof = read_proof(&key, &canonical, encoded_proof).unwrap();
    assert_eq!(proof.to_bytes(), encoded_proof);
    assert!(key.verify(&canonical, anchor, &proof));
    let mut wrong_anchor = anchor;
    wrong_anchor[0] ^= 1;
    assert!(!key.verify(&canonical, wrong_anchor, &proof));
    assert!(read_proof(&key, &canonical, &encoded_proof[..encoded_proof.len() - 1]).is_none());
    let mut padded = encoded_proof.to_vec();
    padded.push(0);
    assert!(read_proof(&key, &canonical, &padded).is_none());

    for (column, row) in [
        (PRIMARY_COLUMN, ROOT_ROW),
        (PRIMARY_COLUMN, NULLIFIER_ROW),
        (PRIMARY_COLUMN, NULLIFIER_ROW + 1),
        (PRIMARY_COLUMN, COMMITMENT_ROW),
        (PRIMARY_COLUMN, COMMITMENT_ROW + 1),
        (SIGHASH_COLUMN, 0),
        (BALANCE_COLUMN, BALANCE_ROW),
    ] {
        let mut changed = canonical.clone();
        changed[column][row] += Fp::ONE;
        assert!(
            !key.verify(&changed, anchor, &proof),
            "column {column}, row {row}"
        );
    }

    let mut missing_sighash = canonical.clone();
    missing_sighash[SIGHASH_COLUMN].clear();
    let mut missing_balance = canonical.clone();
    missing_balance[BALANCE_COLUMN].clear();
    let mut split_balance = canonical.clone();
    split_balance[BALANCE_COLUMN] = vec![Fp::ZERO, Fp::ONE];
    let mut oversized_sighash = canonical.clone();
    oversized_sighash[SIGHASH_COLUMN][0] = Fp::from_u128(u128::MAX) + Fp::ONE;
    for malformed in [
        missing_sighash,
        missing_balance,
        split_balance,
        oversized_sighash,
    ] {
        assert!(read_proof(&key, &malformed, encoded_proof).is_none());
        assert!(!key.verify(&malformed, anchor, &proof));
    }

    for balance in [
        Fp::from(i64::MAX as u64),
        Fp::ZERO,
        -Fp::from(i64::MIN.unsigned_abs()),
    ] {
        let mut instances = canonical.clone();
        instances[BALANCE_COLUMN][BALANCE_ROW] = balance;
        assert!(key.accepts_instance(&instances));
    }

    let oversized_balance = Fp::from_u128(1u128 << L_VALUE);
    for balance in [
        Fp::from(i64::MIN.unsigned_abs()),
        -Fp::from(i64::MIN.unsigned_abs() + 1),
        oversized_balance,
        -oversized_balance,
    ] {
        let mut malformed = canonical.clone();
        malformed[BALANCE_COLUMN][BALANCE_ROW] = balance;
        assert!(!key.accepts_instance(&malformed));
        assert!(read_proof(&key, &malformed, encoded_proof).is_none());
        assert!(!key.verify(&malformed, anchor, &proof));
    }
}
