//! A prechecked fixture for timing the experimental recovery prover.

use alloc::vec::Vec;
use core::fmt;

use halo2_proofs::{
    dev::MockProver,
    plonk::fri::{ReferenceKey, ReferenceProof},
};

use super::{fixture::join_split_fixture, proof::reference_key_from_fixture, Fp, ROW_LOG};

/// The pinned two-input, two-output recovery witness and its FRI reference key.
///
/// Construction checks the complete circuit once. Each call to [`Self::prove`]
/// then times proof generation without repeating that mock check. This is an
/// experimental benchmark fixture, not a transaction proving API.
pub struct RecoveryBenchmarkFixture {
    key: ReferenceKey,
    fixture: MockProver<Fp>,
    instances: Vec<Vec<Fp>>,
}

impl fmt::Debug for RecoveryBenchmarkFixture {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("RecoveryBenchmarkFixture")
            .finish_non_exhaustive()
    }
}

impl RecoveryBenchmarkFixture {
    /// Build and check the same witness and FRI parameters as the pinned proof.
    pub fn build() -> Self {
        let (circuit, instance) = join_split_fixture();
        let instances = instance.to_halo2_instance();
        let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone())
            .expect("recovery fixture synthesis must succeed");
        fixture
            .verify()
            .expect("recovery benchmark fixture must satisfy the circuit");
        let key = reference_key_from_fixture(&fixture)
            .expect("recovery fixture must fit the pinned FRI parameters");
        Self {
            key,
            fixture,
            instances,
        }
    }

    /// Generate a proof, omitting the mock check already done by [`Self::build`].
    pub fn prove(&self) -> Option<ReferenceProof> {
        self.key
            .prove_checked_fixture(&self.fixture, &self.instances)
    }

    /// Verify a proof against the fixture's public inputs.
    pub fn verify(&self, proof: &ReferenceProof) -> bool {
        self.key.verify(&self.instances, proof)
    }
}
