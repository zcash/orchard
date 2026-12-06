//! The public input layout and FRI parameters for the recovery fixture.

use super::*;
use halo2_proofs::plonk::fri::{FriParameters, LookupArgument, ReferenceKey, ReferenceProof};

pub(super) struct RecoveryKey(ReferenceKey);

impl RecoveryKey {
    pub(super) fn from_fixture(fixture: &MockProver<Fp>) -> Option<Self> {
        let params = FriParameters::from_bounds((1 << ROW_LOG) + 512, ROW_LOG + 6, 37)?
            .with_query_grinding(20)?
            .with_folds(3)?;
        ReferenceKey::from_fixture(fixture, params, 256, 128, LookupArgument::LogDerivative)
            .map(Self)
    }

    pub(super) fn circuit_description(&self) -> Vec<u8> {
        self.0.circuit_description()
    }

    pub(super) fn prove_fixture(
        &self,
        fixture: &MockProver<Fp>,
        instances: &[Vec<Fp>],
    ) -> Option<ReferenceProof> {
        if !accepts_instances(instances) {
            return None;
        }
        self.0.prove_fixture(fixture, instances)
    }

    pub(super) fn read_proof(&self, instances: &[Vec<Fp>], bytes: &[u8]) -> Option<ReferenceProof> {
        if !accepts_instances(instances) {
            return None;
        }
        self.0.read_proof(instances, bytes)
    }

    pub(super) fn verify(&self, instances: &[Vec<Fp>], proof: &ReferenceProof) -> bool {
        accepts_instances(instances) && self.0.verify(instances, proof)
    }
}

fn accepts_instances(instances: &[Vec<Fp>]) -> bool {
    let [primary, digest, balance] = instances else {
        return false;
    };
    [primary.len(), digest.len(), balance.len()] == [COMMITMENT_ROW + 1, 2, 1]
        && (primary[RK_ROW] != Fp::ZERO || primary[RK_ROW + 1] != Fp::ZERO)
        && digest.iter().all(|word| {
            word.to_repr()[size_of::<u128>()..]
                .iter()
                .all(|&byte| byte == 0)
        })
}

mod support {
    use alloc::vec::Vec;
    use std::println;

    use std::{fs, path::PathBuf};

    use ff::PrimeField;
    use pasta_curves::pallas::Base as Fp;

    use super::RecoveryKey;

    pub(super) fn check(key: &RecoveryKey, shape: &[Vec<Fp>], circuit: &[u8], case: &[u8]) {
        assert_eq!(key.circuit_description(), circuit, "pinned circuit changed");

        let count = shape.iter().map(Vec::len).sum::<usize>();
        let (inputs, bytes) = case.split_at(count * 32);
        let mut fields = inputs.chunks_exact(32).map(|bytes| {
            Fp::from_repr_vartime(bytes.try_into().unwrap()).expect("canonical public input")
        });
        let instances: Vec<Vec<Fp>> = shape
            .iter()
            .map(|column| fields.by_ref().take(column.len()).collect())
            .collect();

        let proof = key
            .read_proof(&instances, bytes)
            .expect("decode pinned proof");
        assert_eq!(proof.to_bytes(), bytes);
        assert!(key.verify(&instances, &proof));
        assert!(key
            .read_proof(&instances, &bytes[..bytes.len() - 1])
            .is_none());

        let mut padded = bytes.to_vec();
        padded.push(0);
        assert!(key.read_proof(&instances, &padded).is_none());
    }

    pub(super) fn write(name: &str, key: &RecoveryKey, instances: &[Vec<Fp>], proof: &[u8]) {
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
        let mut case = Vec::new();
        for field in instances.iter().flatten() {
            case.extend_from_slice(field.to_repr().as_ref());
        }
        case.extend_from_slice(proof);
        fs::write(
            directory.join("circuit_proof_test_case_ironwood_recovery.bin"),
            case,
        )
        .unwrap();
        println!("{name} proof_bytes={}", proof.len());
    }
}

fn fixture() -> (MockProver<Fp>, Vec<Vec<Fp>>) {
    let (circuit, instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    (fixture, instances)
}

#[test]
fn stored_recovery_proof_verifies() {
    let (fixture, instances) = fixture();
    let key = RecoveryKey::from_fixture(&fixture).unwrap();
    drop(fixture);
    let case =
        include_bytes!("../../../circuit_data/circuit_proof_test_case_ironwood_recovery.bin");
    support::check(
        &key,
        &instances,
        include_bytes!("../../../circuit_data/circuit_description_ironwood_recovery"),
        case,
    );

    let public_len = instances.iter().map(Vec::len).sum::<usize>() * FIELD_BYTES;
    let (public, encoded_proof) = case.split_at(public_len);
    let mut fields = public.chunks_exact(FIELD_BYTES).map(|bytes| {
        Fp::from_repr_vartime(bytes.try_into().unwrap()).expect("canonical public input")
    });
    let canonical: Vec<Vec<Fp>> = instances
        .iter()
        .map(|column| fields.by_ref().take(column.len()).collect())
        .collect();
    let proof = key.read_proof(&canonical, encoded_proof).unwrap();

    let mut missing_digest = canonical.clone();
    missing_digest[1].clear();
    let mut extra_primary_row = canonical.clone();
    extra_primary_row[0].push(Fp::ZERO);
    let mut identity_rk = canonical.clone();
    identity_rk[0][RK_ROW..RK_ROW + 2].fill(Fp::ZERO);
    let mut oversized_digest_word = canonical.clone();
    oversized_digest_word[1][0] = Fp::from_u128(u128::MAX) + Fp::ONE;
    for malformed in [
        missing_digest,
        extra_primary_row,
        identity_rk,
        oversized_digest_word,
    ] {
        assert!(key.read_proof(&malformed, encoded_proof).is_none());
        assert!(!key.verify(&malformed, &proof));
    }
}

#[test]
fn recovery_prover_rejects_missing_digest() {
    let (circuit, mut instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    instances[1].clear();
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    fixture.assert_satisfied();
    let key = RecoveryKey::from_fixture(&fixture).unwrap();
    assert!(key.prove_fixture(&fixture, &instances).is_none());
}

#[test]
#[ignore = "regenerates the pinned recovery fixture in release mode"]
fn write_recovery_proof_fixture() {
    let (fixture, instances) = fixture();
    let key = RecoveryKey::from_fixture(&fixture).unwrap();
    let proof = key.prove_fixture(&fixture, &instances).unwrap();
    drop(fixture);
    assert!(key.verify(&instances, &proof));
    support::write("recovery", &key, &instances, &proof.to_bytes());
}
