//! Pinned circuit description and FRI proof.

use alloc::{vec, vec::Vec};
use std::{fs, println, time::Instant};

use crate::constants::L_VALUE;
use ff::{Field, PrimeField};
use halo2_proofs::{
    dev::MockProver,
    plonk::fri::{FriParameters, LookupArgument, ReferenceKey, ReferenceProof},
};

use super::super::{
    Fp, BALANCE_COLUMN, BALANCE_ROW, COMMITMENT_ROW, FIELD_BYTES, NULLIFIER_ROW, PRIMARY_COLUMN,
    PRIMARY_LEN, ROOT_ROW, ROW_LOG, SIGHASH_COLUMN, SIGHASH_WORDS, SIGHASH_WORD_BYTES,
};
use super::join_split_fixture;

// Parameters used by the pinned k = 16 proof.
const BLOWUP_LOG: u32 = 6;
const QUERIES: usize = 37;
const GRINDING_BITS: u32 = 20;
const FOLDS: u32 = 3;
const DEGREE_HEADROOM: u32 = 512;
const COLUMN_MASK_LEN: usize = 256;
const QUOTIENT_MASK_LEN: usize = 128;

// The pinned fixtures, next to those of the Action circuit.
const DESCRIPTION_PATH: &str = "src/circuit_data/circuit_description_ironwood_recovery";
const PROOF_PATH: &str = "src/circuit_data/circuit_proof_test_case_ironwood_recovery.bin";

/// A reference key for the join-split that accepts only well-formed public inputs.
struct JoinSplitKey(ReferenceKey);

impl JoinSplitKey {
    fn from_fixture(fixture: &MockProver<Fp>) -> Option<Self> {
        let params = FriParameters::from_bounds(
            (1 << ROW_LOG) + DEGREE_HEADROOM,
            ROW_LOG + BLOWUP_LOG,
            QUERIES,
        )?
        .with_query_grinding(GRINDING_BITS)?
        .with_folds(FOLDS)?;
        ReferenceKey::from_fixture(
            fixture,
            params,
            COLUMN_MASK_LEN,
            QUOTIENT_MASK_LEN,
            LookupArgument::LogDerivative,
        )
        .map(Self)
    }

    fn circuit_description(&self) -> Vec<u8> {
        self.0.circuit_description()
    }

    fn prove_fixture(
        &self,
        fixture: &MockProver<Fp>,
        instances: &[Vec<Fp>],
    ) -> Option<ReferenceProof> {
        if !accepts_instances(instances) {
            return None;
        }
        self.0.prove_fixture(fixture, instances)
    }

    fn read_proof(&self, instances: &[Vec<Fp>], bytes: &[u8]) -> Option<ReferenceProof> {
        if !accepts_instances(instances) {
            return None;
        }
        self.0.read_proof(instances, bytes)
    }

    fn verify(&self, instances: &[Vec<Fp>], proof: &ReferenceProof) -> bool {
        accepts_instances(instances) && self.0.verify(instances, proof)
    }
}

/// Whether the instance columns have the expected shape, with the `SigHash` words
/// and the signed i64 balance in range.
fn accepts_instances(instances: &[Vec<Fp>]) -> bool {
    // In the order of `PRIMARY_COLUMN`, `SIGHASH_COLUMN` and `BALANCE_COLUMN`.
    let [primary, sighash, balance] = instances else {
        return false;
    };
    let [balance] = balance.as_slice() else {
        return false;
    };
    let magnitude_at_most = |field: Fp, maximum: u64| {
        let bytes = field.to_repr();
        bytes[size_of::<u64>()..].iter().all(|&byte| byte == 0)
            && u64::from_le_bytes(bytes[..size_of::<u64>()].try_into().unwrap()) <= maximum
    };
    [primary.len(), sighash.len()] == [PRIMARY_LEN, SIGHASH_WORDS]
        && sighash.iter().all(|word| {
            word.to_repr()[SIGHASH_WORD_BYTES..]
                .iter()
                .all(|&byte| byte == 0)
        })
        && (magnitude_at_most(*balance, i64::MAX as u64)
            || magnitude_at_most(-*balance, i64::MIN.unsigned_abs()))
}

fn fixture() -> (MockProver<Fp>, Vec<Vec<Fp>>) {
    let (circuit, instance) = join_split_fixture();
    let instances = instance.to_halo2_instance();
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    (fixture, instances)
}

/// Prove the fixture, and write the circuit description and the proof test case.
fn write_test_case(key: &JoinSplitKey, fixture: MockProver<Fp>, instances: &[Vec<Fp>]) {
    let start = Instant::now();
    let proof = key.prove_fixture(&fixture, instances).unwrap();
    println!("join_split proving_ms={}", start.elapsed().as_millis());
    drop(fixture);
    let start = Instant::now();
    assert!(key.verify(instances, &proof));
    println!("join_split verification_ms={}", start.elapsed().as_millis());

    fs::write(DESCRIPTION_PATH, key.circuit_description())
        .expect("should be able to write new circuit description");
    let bytes = proof.to_bytes();
    let mut case = Vec::new();
    for field in instances.iter().flatten() {
        case.extend_from_slice(field.to_repr().as_ref());
    }
    case.extend_from_slice(&bytes);
    fs::write(PROOF_PATH, case).expect("should be able to write new proof");
    println!("recovery proof_bytes={}", bytes.len());
}

#[test]
fn stored_join_split_proof_verifies() {
    let (fixture, instances) = fixture();
    let key = JoinSplitKey::from_fixture(&fixture).unwrap();
    // Set ORCHARD_CIRCUIT_TEST_GENERATE_NEW_PROOF to regenerate the pinned circuit
    // description and proof, as for the Action circuit. Proving takes minutes in a
    // debug build, so regenerate with `--release`.
    if std::env::var_os("ORCHARD_CIRCUIT_TEST_GENERATE_NEW_PROOF").is_some() {
        write_test_case(&key, fixture, &instances);
        // Regeneration only writes the fixtures; the non-generate run below embeds and
        // verifies them.
        return;
    }
    drop(fixture);
    assert_eq!(
        key.circuit_description(),
        include_bytes!("../../../circuit_data/circuit_description_ironwood_recovery"),
        "pinned circuit changed",
    );
    let case =
        include_bytes!("../../../circuit_data/circuit_proof_test_case_ironwood_recovery.bin");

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
    let proof = key.read_proof(&canonical, encoded_proof).unwrap();
    assert_eq!(proof.to_bytes(), encoded_proof);
    assert!(key.verify(&canonical, &proof));
    assert!(key
        .read_proof(&canonical, &encoded_proof[..encoded_proof.len() - 1])
        .is_none());
    let mut padded = encoded_proof.to_vec();
    padded.push(0);
    assert!(key.read_proof(&canonical, &padded).is_none());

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
        assert!(!key.verify(&changed, &proof), "column {column}, row {row}");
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
        assert!(key.read_proof(&malformed, encoded_proof).is_none());
        assert!(!key.verify(&malformed, &proof));
    }

    for balance in [
        Fp::from(i64::MAX as u64),
        Fp::ZERO,
        -Fp::from(i64::MIN.unsigned_abs()),
    ] {
        let mut instances = canonical.clone();
        instances[BALANCE_COLUMN][BALANCE_ROW] = balance;
        assert!(accepts_instances(&instances));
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
        assert!(!accepts_instances(&malformed));
        assert!(key.read_proof(&malformed, encoded_proof).is_none());
        assert!(!key.verify(&malformed, &proof));
    }
}
