//! A prechecked fixture for timing the experimental recovery prover.

use alloc::{string::String, vec::Vec};
use core::fmt;

use halo2_proofs::{
    dev::{plonk_fixture::synthesize_advice, MockProver},
    plonk::{
        bitz::{Digest, Key, Proof},
        Error,
    },
};

use super::{
    fixture::join_split_fixture,
    proof::{key_from_fixture, paths},
    tree::RecoveryPath,
    Fp, IronwoodJoinSplit, NOTES, ROW_LOG,
};

/// The two-input, two-output recovery witness and its compiled Hinoki key.
pub struct RecoveryBenchmarkFixture {
    circuit: IronwoodJoinSplit<true>,
    key: Key,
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
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let instances = instance.to_halo2_instance();
        let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone())
            .expect("recovery fixture synthesis must succeed");
        fixture.assert_satisfied();
        let key = key_from_fixture::<true>(&fixture);
        let paths = paths(&circuit);
        Self {
            circuit,
            key,
            instances,
            anchor: instance.anchor.root,
            paths,
        }
    }

    /// Synthesize fresh advice for the prepared circuit and instance.
    pub fn synthesize(&self) -> Result<Vec<Vec<Fp>>, Error> {
        synthesize_advice(ROW_LOG, &self.circuit, &self.instances)
    }

    /// Generate a proof using synthesized advice and the prepared key.
    pub fn prove(&self, advice: &[Vec<Fp>]) -> Result<Proof, String> {
        self.key
            .prove_with_advice(advice, &self.instances, self.anchor, &self.paths)
    }

    /// Decode a proof and verify it against the public inputs and BLAKE3 anchor.
    pub fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        Proof::from_bytes(&self.key, bytes)
            .is_some_and(|proof| self.key.verify(&self.instances, self.anchor, &proof))
    }
}
