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
    plonk::bitz::{AkitaProof, OpeningProfile, Proof, TanukiProof},
};
use proptest::{
    strategy::{Strategy, ValueTree},
    test_runner::TestRunner,
};

use super::{
    proof::{paths, AkitaRecoveryKey, RecoveryKey, TanukiRecoveryKey},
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
pub(super) const BENCHMARK_PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep-mask-pallas-compact:6-8",
    recursive_k: 3,
    query_grinding: 18,
    row_log: Some(16),
    final_log: 0,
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

    /// Compile the same statement with the masked Tanuki backend.
    pub fn into_tanuki(
        self,
        full: bool,
        defer_xors: bool,
        compact_advice: Option<usize>,
        profile: OpeningProfile<'_>,
        budgets: Option<[usize; 2]>,
    ) -> Result<RecoveryTanukiBenchmarkFixture, String> {
        let key = self.key.into_tanuki(
            &self.circuit,
            profile,
            full,
            defer_xors,
            compact_advice,
            budgets,
        )?;
        Ok(RecoveryTanukiBenchmarkFixture {
            circuit: self.circuit,
            key,
            instances: self.instances,
            paths: self.paths,
        })
    }

    /// Use the compiled relation with the masked Akita bridge.
    pub fn into_akita(self) -> Result<RecoveryAkitaBenchmarkFixture, String> {
        Ok(RecoveryAkitaBenchmarkFixture {
            circuit: self.circuit,
            key: self.key.into_akita()?,
            instances: self.instances,
            paths: self.paths,
        })
    }

    /// Recompile the hybrid with polynomial advice substitution.
    pub fn into_akita_with_compact_advice(
        self,
        degree: usize,
    ) -> Result<RecoveryAkitaBenchmarkFixture, String> {
        let key = RecoveryKey::compact_akita(&self.circuit, BENCHMARK_PROFILE, degree)?;
        Ok(RecoveryAkitaBenchmarkFixture {
            circuit: self.circuit,
            key,
            instances: self.instances,
            paths: self.paths,
        })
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

/// The same Recovery benchmark with the experimental masked Akita bridge.
pub struct RecoveryAkitaBenchmarkFixture {
    circuit: IronwoodJoinSplit<true>,
    key: AkitaRecoveryKey,
    instances: [Vec<Fp>; INSTANCE_COLUMNS],
    paths: [RecoveryPath; NOTES],
}

impl fmt::Debug for RecoveryAkitaBenchmarkFixture {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter
            .debug_struct("RecoveryAkitaBenchmarkFixture")
            .finish_non_exhaustive()
    }
}

impl RecoveryAkitaBenchmarkFixture {
    /// Compile the fixture with binary-only witness columns.
    pub fn build_separated() -> Self {
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let key = AkitaRecoveryKey::compile_separated(&circuit, BENCHMARK_PROFILE)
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

    /// Synthesize the benchmark witness and generate a masked Akita proof.
    pub fn prove(&self) -> Result<AkitaProof, String> {
        self.key.prove_with_paths(
            &self.circuit,
            &self.instances.each_ref().map(Vec::as_slice),
            &self.paths,
        )
    }

    /// Decode the proof and bind it to the benchmark's public inputs.
    pub fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        let key = &self.key.key;
        AkitaProof::from_bytes(key, bytes)
            .is_some_and(|proof| key.verify(&self.instances.each_ref().map(Vec::as_slice), &proof))
    }
}

/// The Recovery fixture using the masked Tanuki backend.
pub struct RecoveryTanukiBenchmarkFixture {
    circuit: IronwoodJoinSplit<true>,
    key: TanukiRecoveryKey,
    instances: [Vec<Fp>; INSTANCE_COLUMNS],
    paths: [RecoveryPath; NOTES],
}

impl fmt::Debug for RecoveryTanukiBenchmarkFixture {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("RecoveryTanukiBenchmarkFixture")
            .finish_non_exhaustive()
    }
}

impl RecoveryTanukiBenchmarkFixture {
    /// Synthesize the witness and prove the same Recovery statement.
    pub fn prove(&self) -> Result<TanukiProof, String> {
        self.key.prove_with_paths(
            &self.circuit,
            &self.instances.each_ref().map(Vec::as_slice),
            &self.paths,
        )
    }

    /// Decode and verify the proof against the fixture's public inputs.
    pub fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        let key = &self.key.key;
        TanukiProof::from_bytes(key, bytes)
            .is_some_and(|proof| key.verify(&self.instances.each_ref().map(Vec::as_slice), proof))
    }
}

#[test]
fn masked_tanuki_recovery_binds_public_inputs_and_wire() {
    use super::{COMMITMENT_ROW, ROOT_ROW};
    use ff::Field;

    for (full, defer) in [(false, false), (true, false), (true, true)] {
        let budgets = (!full).then_some([2_700, 0]);
        let fixture = RecoveryBenchmarkFixture::build()
            .into_tanuki(full, defer, None, BENCHMARK_PROFILE, budgets)
            .expect("compile Tanuki Recovery");
        let key = &fixture.key.key;
        let bytes = fixture
            .prove()
            .expect("produce a masked Tanuki proof")
            .to_bytes();
        assert!(fixture.decode_and_verify(&bytes));
        for (column, row) in [(0, COMMITMENT_ROW), (0, ROOT_ROW), (1, 0), (2, 0)] {
            let mut wrong = fixture.instances.clone();
            wrong[column][row] += Fp::ONE;
            let proof = TanukiProof::from_bytes(key, &bytes).unwrap();
            assert!(!key.verify(&wrong.each_ref().map(Vec::as_slice), proof));
        }
        for index in [0, 140, bytes.len() / 8, bytes.len() / 2, bytes.len() - 1] {
            let mut changed = bytes.clone();
            changed[index] ^= 1;
            assert!(!fixture.decode_and_verify(&changed));
        }
        assert!(!fixture.decode_and_verify(&bytes[..bytes.len() - 1]));
    }
}

#[test]
fn compact_polynomial_advice_fits_masked_recovery() {
    use super::{PRIMARY_COLUMN, ROOT_ROW};
    use ff::Field;

    // The published compact commitment contains 2^15 packed 128-bit words.
    const COMPACT_WORDS: usize = 1 << 15;
    // Retain the maximum degree of the original Recovery relation.
    const MAX_DEGREE: usize = 5;
    let mut full = RecoveryBenchmarkFixture::build()
        .into_tanuki(true, true, Some(MAX_DEGREE), BENCHMARK_PROFILE, None)
        .expect("compile compact all-Akita Tanuki");
    assert_eq!(full.key.key.packed_words(), COMPACT_WORDS);
    let proof = full.prove().unwrap().to_bytes();
    assert!(full.decode_and_verify(&proof));
    full.instances[PRIMARY_COLUMN][ROOT_ROW] += Fp::ONE;
    assert!(!full.decode_and_verify(&proof));

    let mut hybrid = RecoveryBenchmarkFixture::build()
        .into_akita_with_compact_advice(MAX_DEGREE)
        .expect("compile the compact Akita hybrid");
    assert_eq!(hybrid.packed_words(), COMPACT_WORDS);
    let proof = hybrid.prove().unwrap().to_bytes();
    assert!(hybrid.decode_and_verify(&proof));
    hybrid.instances[PRIMARY_COLUMN][ROOT_ROW] += Fp::ONE;
    assert!(!hybrid.decode_and_verify(&proof));
}

#[test]
fn masked_akita_recovery_binds_public_inputs() {
    check_akita_public_inputs(RecoveryBenchmarkFixture::build().into_akita().unwrap());
}

#[test]
fn separated_akita_recovery_binds_public_inputs() {
    let fixture = RecoveryAkitaBenchmarkFixture::build_separated();
    let (arithmetic, total) = fixture.opening_columns();
    assert!(arithmetic < total);
    check_akita_public_inputs(fixture);
}

#[cfg(test)]
fn check_akita_public_inputs(fixture: RecoveryAkitaBenchmarkFixture) {
    use ff::Field;

    let bytes = fixture.prove().unwrap().to_bytes();
    assert!(fixture.decode_and_verify(&bytes));
    let key = &fixture.key.key;
    let proof = AkitaProof::from_bytes(key, &bytes).unwrap();
    for column in 0..INSTANCE_COLUMNS {
        let mut changed = fixture.instances.clone();
        changed[column][0] += Fp::ONE;
        assert!(!key.verify(&changed.each_ref().map(Vec::as_slice), &proof));
    }
    assert!(!fixture.decode_and_verify(&bytes[..bytes.len() - 1]));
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
