//! A prechecked fixture for timing the experimental recovery prover.

use alloc::{string::String, vec::Vec};
use core::fmt;

use halo2_proofs::{dev::MockProver, plonk::bitz::Proof};

use super::{
    fixture::join_split_fixture,
    proof::{paths, RecoveryKey},
    tree::RecoveryPath,
    Fp, IronwoodJoinSplit, INSTANCE_COLUMNS, NOTES, ROW_LOG,
};

/// The two-input, two-output recovery witness and its compiled Hinoki key.
pub struct RecoveryBenchmarkFixture {
    circuit: IronwoodJoinSplit<true>,
    key: RecoveryKey,
    instances: [Vec<Fp>; INSTANCE_COLUMNS],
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
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let instances = instance.to_halo2_instance();
        let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone())
            .expect("recovery fixture synthesis must succeed");
        fixture.assert_satisfied();
        let key = RecoveryKey::from_circuit(&circuit).expect("compile recovery for Hinoki");
        let paths = paths(&circuit).expect("membership witness");
        Self {
            circuit,
            key,
            instances: instances.try_into().expect("recovery instance columns"),
            paths,
        }
    }

    /// Synthesize advice and generate a proof using the prepared key.
    pub fn prove(&self) -> Result<Proof, String> {
        self.key.prove_with_paths(
            &self.circuit,
            &self.instances.each_ref().map(Vec::as_slice),
            &self.paths,
        )
    }

    /// Decode a proof and verify it against the public inputs and BLAKE3 anchor.
    pub fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        let key = self.key.key();
        Proof::from_bytes(key, bytes)
            .is_some_and(|proof| key.verify(&self.instances.each_ref().map(Vec::as_slice), &proof))
    }
}
