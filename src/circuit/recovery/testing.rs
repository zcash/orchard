//! Deterministic recovery witnesses for circuit tests and benchmarks.

use alloc::{string::String, vec::Vec};
use core::fmt;

use crate::{
    builder::testing::arb_spendable_note,
    keys::{FullViewingKey, Scope},
    note::{RandomSeed, Rho},
    value::{NoteValue, ValueSum},
    Note, NoteVersion,
};
use group::Curve;
use halo2_proofs::{
    circuit::Value,
    plonk::bitz::{Fp64Proof, OpeningProfile, Proof},
};
use proptest::{
    strategy::{Strategy, ValueTree},
    test_runner::TestRunner,
};

use super::{
    proof::{paths, Fp64RecoveryKey, RecoveryKey},
    tree::{LegacyLeaf, RecoveryPath, RecoveryTree, DEPTH},
    Fp, InputNote, Instance, IronwoodJoinSplit, OutputNote, FIELD_BYTES, INSTANCE_COLUMNS, NOTES,
    SIGHASH_BYTES,
};

/// Nonzero input values under the external and internal address scopes.
pub(super) const FIXTURE_INPUTS: [u64; NOTES] = [9, 5];
/// Output values whose sum leaves a signed net balance of one.
pub(super) const FIXTURE_OUTPUTS: [u64; NOTES] = [7, 6];
/// The difference between the sums of the input and output values.
pub(super) const FIXTURE_BALANCE: i64 = 1;
/// A fixed digest: the proof binds it through the transcript.
const FIXTURE_SIGHASH: [u8; SIGHASH_BYTES] = [0x5a; SIGHASH_BYTES];

/// The join-split of the pinned proof, with an input under each address scope.
pub(super) fn join_split_fixture() -> (IronwoodJoinSplit, Instance) {
    fixture_with_values(
        FIXTURE_INPUTS,
        FIXTURE_OUTPUTS,
        ValueSum::from_raw(FIXTURE_BALANCE),
    )
}

/// A join-split with the given note values and signed public balance under one
/// spending key.
pub(super) fn fixture_with_values(
    inputs: [u64; NOTES],
    outputs: [u64; NOTES],
    value_balance: ValueSum,
) -> (IronwoodJoinSplit, Instance) {
    // The statement has each output take the nullifier of the input at its own index.
    let rho_from = core::array::from_fn(|index| index);
    fixture_with_output_rho(inputs, outputs, value_balance, rho_from)
}

/// A join-split as [`fixture_with_values`] builds it, except that output `j` takes
/// the nullifier of input `rho_from[j]` as its `rho`. Its seed, its commitment and
/// the public inputs follow from that `rho`.
pub(super) fn fixture_with_output_rho(
    inputs: [u64; NOTES],
    outputs: [u64; NOTES],
    value_balance: ValueSum,
    rho_from: [usize; NOTES],
) -> (IronwoodJoinSplit, Instance) {
    let mut runner = TestRunner::deterministic();
    let base = |runner: &mut TestRunner, amount| {
        arb_spendable_note(NoteValue::from_raw(amount), NoteVersion::V3)
            .new_tree(runner)
            .unwrap()
            .current()
    };
    let (sk, first, _, _) = base(&mut runner, inputs[0]);
    let (_, second, _, _) = base(&mut runner, inputs[1]);
    let fvk = FullViewingKey::from(&sk);
    let scopes = [Scope::External, Scope::Internal];
    let notes: [Note; NOTES] = core::array::from_fn(|index| {
        let note = [&first, &second][index];
        Note::from_parts(
            fvk.address(note.recipient().diversifier(), scopes[index]),
            note.value(),
            note.rho(),
            *note.rseed(),
            NoteVersion::V3,
        )
        .unwrap()
    });

    let tree = RecoveryTree::build(
        notes
            .iter()
            .filter(|note| note.value() != NoteValue::ZERO)
            .map(LegacyLeaf::from),
    )
    .unwrap();
    let nullifiers = notes.each_ref().map(|note| note.nullifier(&fvk));

    let input_notes = core::array::from_fn(|index| {
        let leaf = LegacyLeaf::from(&notes[index]);
        let path = if inputs[index] == 0 {
            RecoveryPath {
                position: 0,
                siblings: [[0; FIELD_BYTES]; DEPTH],
                leaf: leaf.encoded(),
            }
        } else {
            let position = inputs[..index].iter().filter(|&&value| value != 0).count() as u32;
            tree.path(position, leaf).unwrap()
        };
        InputNote {
            note: Value::known(notes[index]),
            g_d: Value::known(notes[index].recipient().g_d().to_affine()),
            path: Some(path),
            scope: Value::known(scopes[index]),
        }
    });
    let notes_out: [Note; NOTES] = core::array::from_fn(|index| {
        let (_, note, _, _) = base(&mut runner, outputs[index]);
        let rho = Rho::from_nf_old(nullifiers[rho_from[index]]);
        let seed = RandomSeed::from_bytes(*note.rseed().as_bytes(), &rho).unwrap();
        Note::from_parts(note.recipient(), note.value(), rho, seed, NoteVersion::V3).unwrap()
    });
    let output_notes = notes_out.each_ref().map(|note| {
        let g_d = note.recipient().g_d();
        let pk_d = note.recipient().pk_d().inner();
        OutputNote {
            g_d: Value::known(g_d.to_affine()),
            pk_d: Value::known(pk_d.to_affine()),
            value: Value::known(note.value()),
            rho: Value::known(note.rho()),
            rseed: Value::known(*note.rseed()),
        }
    });
    let instance = Instance {
        anchor: tree.anchor(),
        nullifiers,
        commitments: notes_out.each_ref().map(|note| note.commitment().into()),
        sighash: FIXTURE_SIGHASH,
        value_balance,
    };
    let circuit = IronwoodJoinSplit {
        sk: Value::known(sk),
        inputs: input_notes,
        outputs: output_notes,
    };
    (circuit, instance)
}

/// Compact masking with the published Recovery benchmark geometry.
const BENCHMARK_PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep-mask-pallas-compact:6-8",
    recursive_k: 3,
    query_grinding: 18,
    row_log: Some(16),
    final_log: 0,
};

/// Use 37 and 28 sampled rows for the separated binary witness benchmark.
const SEPARATED_BENCHMARK_PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep-mask-pallas-compact:6-8~14-10",
    ..BENCHMARK_PROFILE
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
    /// Prepare the compiled key for the compact Recovery benchmark.
    pub fn build() -> Self {
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let instances = instance.to_halo2_instance();
        let key = RecoveryKey::from_circuit_with_reduced_witness(&circuit, BENCHMARK_PROFILE)
            .expect("compile compact Recovery for Hinoki");
        let paths = paths(&circuit).expect("membership witness");
        Self {
            circuit,
            key,
            instances: instances.try_into().expect("recovery instance columns"),
            paths,
        }
    }

    /// Use the compiled relation with the masked fp64 bridge.
    pub fn into_fp64(self) -> Result<RecoveryFp64BenchmarkFixture, String> {
        Ok(RecoveryFp64BenchmarkFixture {
            circuit: self.circuit,
            key: self.key.into_fp64()?,
            instances: self.instances,
            paths: self.paths,
        })
    }

    #[doc(hidden)]
    pub fn into_akita(self) -> Result<RecoveryFp64BenchmarkFixture, String> {
        self.into_fp64()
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

/// The same Recovery benchmark with the experimental masked fp64 bridge.
pub struct RecoveryFp64BenchmarkFixture {
    circuit: IronwoodJoinSplit<true>,
    key: Fp64RecoveryKey,
    instances: [Vec<Fp>; INSTANCE_COLUMNS],
    paths: [RecoveryPath; NOTES],
}

impl fmt::Debug for RecoveryFp64BenchmarkFixture {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter
            .debug_struct("RecoveryFp64BenchmarkFixture")
            .finish_non_exhaustive()
    }
}

impl RecoveryFp64BenchmarkFixture {
    /// Compile the fixture with binary-only witness columns.
    pub fn build_separated() -> Self {
        Self::build_separated_with_profile(SEPARATED_BENCHMARK_PROFILE)
    }

    fn build_separated_with_profile(profile: OpeningProfile<'_>) -> Self {
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let key = Fp64RecoveryKey::compile_separated(&circuit, profile)
            .expect("compile Recovery with separate binary columns");
        let paths = paths(&circuit).expect("membership witness");
        Self {
            circuit,
            key,
            instances: instance
                .to_halo2_instance()
                .try_into()
                .expect("recovery instance columns"),
            paths,
        }
    }

    /// Arithmetic opening columns and total columns in the commitment grid.
    pub fn opening_columns(&self) -> (usize, usize) {
        self.key.key.opening_columns()
    }

    /// Size of the masked BEEP commitment domain in packed words.
    pub fn packed_words(&self) -> usize {
        self.key.key.packed_words()
    }

    /// Synthesize the benchmark witness and generate a masked fp64 proof.
    pub fn prove(&self) -> Result<Fp64Proof, String> {
        self.key.prove_with_paths(
            &self.circuit,
            &self.instances.each_ref().map(Vec::as_slice),
            &self.paths,
        )
    }

    /// Decode the proof and bind it to the benchmark's public inputs.
    pub fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        let key = &self.key.key;
        Fp64Proof::from_bytes(key, bytes)
            .is_some_and(|proof| key.verify(&self.instances.each_ref().map(Vec::as_slice), &proof))
    }
}

#[test]
fn masked_fp64_recovery_binds_public_inputs() {
    check_fp64_public_inputs(RecoveryBenchmarkFixture::build().into_fp64().unwrap());
}

#[test]
fn separated_fp64_recovery_binds_public_inputs() {
    let fixture = RecoveryFp64BenchmarkFixture::build_separated();
    let (arithmetic, total) = fixture.opening_columns();
    assert!(arithmetic < total);
    check_fp64_public_inputs(fixture);
}

#[cfg(test)]
fn check_fp64_public_inputs(fixture: RecoveryFp64BenchmarkFixture) {
    use ff::Field;

    let bytes = fixture.prove().unwrap().to_bytes();
    assert!(fixture.decode_and_verify(&bytes));
    let key = &fixture.key.key;
    let proof = Fp64Proof::from_bytes(key, &bytes).unwrap();
    for column in 0..INSTANCE_COLUMNS {
        let mut changed = fixture.instances.clone();
        changed[column][0] += Fp::ONE;
        assert!(!key.verify(&changed.each_ref().map(Vec::as_slice), &proof));
    }
    assert!(!fixture.decode_and_verify(&bytes[..bytes.len() - 1]));
}

#[test]
fn separated_recovery_binds_the_opening_profile() {
    let legacy = RecoveryFp64BenchmarkFixture::build_separated_with_profile(BENCHMARK_PROFILE);
    let smaller = RecoveryFp64BenchmarkFixture::build_separated();
    assert_eq!(legacy.packed_words(), smaller.packed_words());
    let legacy_bytes = legacy.prove().unwrap().to_bytes();
    let mut smaller_bytes = smaller.prove().unwrap().to_bytes();
    assert!(legacy.decode_and_verify(&legacy_bytes));
    assert!(smaller.decode_and_verify(&smaller_bytes));
    assert!(!legacy.decode_and_verify(&smaller_bytes));
    assert!(!smaller.decode_and_verify(&legacy_bytes));
    *smaller_bytes.last_mut().unwrap() ^= 1;
    assert!(!smaller.decode_and_verify(&smaller_bytes));
}

#[test]
fn compact_recovery_with_reduced_witness_binds_public_inputs() {
    use ff::Field;

    let fixture = RecoveryBenchmarkFixture::build();
    let bytes = fixture.prove().unwrap().to_bytes();
    assert!(fixture.decode_and_verify(&bytes));
    let key = fixture.key.key();
    let proof = Proof::from_bytes(key, &bytes).unwrap();
    for column in 0..INSTANCE_COLUMNS {
        let mut changed = fixture.instances.clone();
        changed[column][0] += Fp::ONE;
        assert!(!key.verify(&changed.each_ref().map(Vec::as_slice), &proof));
    }
    assert!(!fixture.decode_and_verify(&bytes[..bytes.len() - 1]));
}
