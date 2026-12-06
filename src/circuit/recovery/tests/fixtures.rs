//! Pinned circuit description and FRI proof.

use alloc::vec::Vec;
use std::{fs, path::PathBuf, println};

use ff::{Field, PrimeField};
use halo2_proofs::{
    dev::MockProver,
    plonk::fri::{FriParameters, LookupArgument, ReferenceKey, ReferenceProof},
};

use crate::circuit::recovery::{
    payment::DIGEST_WORDS, Fp, COMMITMENT_ROW, FIELD_BYTES, NULLIFIER_ROW, PRIMARY_LEN, ROOT_ROW,
    ROW_LOG,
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

struct RecoveryKey(ReferenceKey);

impl RecoveryKey {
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

fn accepts_instances(instances: &[Vec<Fp>]) -> bool {
    let [primary, digest, public_values] = instances else {
        return false;
    };
    [primary.len(), digest.len(), public_values.len()] == [PRIMARY_LEN, DIGEST_WORDS, 2]
        && digest.iter().all(|word| {
            word.to_repr()[size_of::<u128>()..]
                .iter()
                .all(|&byte| byte == 0)
        })
        && public_values.iter().all(|value| {
            value.to_repr()[size_of::<u64>()..]
                .iter()
                .all(|&byte| byte == 0)
        })
}

fn fixture() -> (MockProver<Fp>, Vec<Vec<Fp>>) {
    let (circuit, instance) = join_split_fixture();
    let instances = instance.to_halo2_instance();
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    (fixture, instances)
}

#[test]
fn stored_join_split_proof_verifies() {
    let (fixture, instances) = fixture();
    let key = RecoveryKey::from_fixture(&fixture).unwrap();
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
        (0, ROOT_ROW),
        (0, NULLIFIER_ROW),
        (0, NULLIFIER_ROW + 1),
        (0, COMMITMENT_ROW),
        (0, COMMITMENT_ROW + 1),
        (1, 0),
        (2, 0),
        (2, 1),
    ] {
        let mut changed = canonical.clone();
        changed[column][row] += Fp::ONE;
        assert!(!key.verify(&changed, &proof), "column {column}, row {row}");
    }

    let mut missing_digest = canonical.clone();
    missing_digest[1].clear();
    let mut missing_public_amount = canonical.clone();
    missing_public_amount[2].pop();
    let mut oversized_digest = canonical.clone();
    oversized_digest[1][0] = Fp::from_u128(u128::MAX) + Fp::ONE;
    for malformed in [missing_digest, missing_public_amount, oversized_digest] {
        assert!(key.read_proof(&malformed, encoded_proof).is_none());
        assert!(!key.verify(&malformed, &proof));
    }
}

#[test]
#[ignore = "regenerates the pinned JoinSplit fixture in release mode"]
fn write_join_split_proof_fixture() {
    let (fixture, instances) = fixture();
    let key = RecoveryKey::from_fixture(&fixture).unwrap();
    let start = std::time::Instant::now();
    let proof = key.prove_fixture(&fixture, &instances).unwrap();
    println!(
        "join_split proving_ms={:.0}",
        start.elapsed().as_secs_f64() * 1_000.0
    );
    drop(fixture);
    let start = std::time::Instant::now();
    assert!(key.verify(&instances, &proof));
    println!(
        "join_split verification_ms={:.0}",
        start.elapsed().as_secs_f64() * 1_000.0
    );
    let directory = std::env::var_os("IRONWOOD_FRI_FIXTURE_DIR").map_or_else(
        || std::env::temp_dir().join("ironwood-fri-generated"),
        PathBuf::from,
    );
    fs::create_dir_all(&directory).unwrap();
    fs::write(
        directory.join("circuit_description_ironwood_recovery"),
        key.circuit_description(),
    )
    .unwrap();

    let bytes = proof.to_bytes();
    let mut case = Vec::new();
    for field in instances.iter().flatten() {
        case.extend_from_slice(field.to_repr().as_ref());
    }
    case.extend_from_slice(&bytes);
    fs::write(
        directory.join("circuit_proof_test_case_ironwood_recovery.bin"),
        case,
    )
    .unwrap();
    println!("recovery proof_bytes={}", bytes.len());
}
