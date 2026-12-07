//! A prechecked fixture for timing the experimental recovery prover.

use alloc::{string::String, vec::Vec};
use core::fmt;

use halo2_proofs::{
    dev::MockProver,
    plonk::bitz::{Digest, Key, Proof},
};

use super::{
    fixture::join_split_fixture,
    proof::{key_from_fixture, paths},
    tree::RecoveryPath,
    Fp, NOTES, ROW_LOG,
};

/// The two-input, two-output recovery witness and its compiled Hinoki key.
pub struct RecoveryBenchmarkFixture {
    key: Key,
    advice: Vec<Vec<Fp>>,
    instances: Vec<Vec<Fp>>,
    anchor: Digest,
    paths: [RecoveryPath; NOTES],
}

impl fmt::Debug for RecoveryBenchmarkFixture {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("RecoveryBenchmarkFixture")
            .finish_non_exhaustive()
    }
}

impl RecoveryBenchmarkFixture {
    /// Synthesize and check the circuit, then prepare the compiled key.
    pub fn build() -> Self {
        Self::build_for::<true>()
    }

    /// Prepare the same witness with the Pallas BLAKE2b constraints for comparison.
    pub fn build_with_pallas_blake2b() -> Self {
        Self::build_for::<false>()
    }

    fn build_for<const BINARY_BLAKE2B: bool>() -> Self {
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<BINARY_BLAKE2B>();
        let instances = instance.to_halo2_instance();
        let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone())
            .expect("recovery fixture synthesis must succeed");
        fixture.assert_satisfied();
        let key = key_from_fixture::<BINARY_BLAKE2B>(&fixture);
        let advice = fixture
            .plonk_fixture()
            .advice()
            .map(Iterator::collect)
            .collect();
        Self {
            key,
            advice,
            instances,
            anchor: instance.anchor.root,
            paths: paths(&circuit),
        }
    }

    /// Generate a proof using the prepared advice, paths, and key.
    pub fn prove(&self) -> Result<Proof, String> {
        self.key
            .prove_with_advice(&self.advice, &self.instances, self.anchor, &self.paths)
    }

    /// Verify a proof against the fixture's public inputs and BLAKE3 anchor.
    pub fn verify(&self, proof: &Proof) -> bool {
        self.key.verify(&self.instances, self.anchor, proof)
    }
}
