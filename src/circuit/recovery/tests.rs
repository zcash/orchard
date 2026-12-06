//! Witness construction and circuit checks for IronwoodJoinSplit.

use crate::{
    builder::testing::arb_spendable_note,
    keys::{FullViewingKey, Scope, SpendingKey},
    note::{RandomSeed, Rho},
    value::NoteValue,
    Note, NoteVersion,
};
use ff::Field;
use group::Curve;
use halo2_proofs::{circuit::Value, dev::MockProver};
use proptest::{
    strategy::{Strategy, ValueTree},
    test_runner::TestRunner,
};

use super::{
    tree::{LegacyLeaf, RecoveryPath, RecoveryTree, DEPTH},
    Fp, InputNote, Instance, IronwoodJoinSplit, OutputNote, COMMITMENT_ROW, KEY_BYTES, NOTES,
    PRIMARY_COLUMN, ROW_LOG, SIGHASH_BYTES,
};

mod fixtures;
mod rigidity;

// The values of the pinned fixture. The inputs and the public value that enters the
// pool sum to the outputs and the public value that leaves it.
const FIXTURE_INPUTS: [u64; NOTES] = [9, 5];
const FIXTURE_OUTPUTS: [u64; NOTES] = [7, 6];
const FIXTURE_PUBLIC: [u64; 2] = [2, 3];
/// The transaction digest of the pinned fixture. Any value will do: no constraint
/// reads it, and the proof binds it through the transcript.
const FIXTURE_SIGHASH: [u8; SIGHASH_BYTES] = [0x5a; SIGHASH_BYTES];

/// The join-split of the pinned proof, with an input under each address scope.
fn join_split_fixture() -> (IronwoodJoinSplit, Instance) {
    fixture_with_values(FIXTURE_INPUTS, FIXTURE_OUTPUTS, FIXTURE_PUBLIC)
}

/// A join-split of notes with the given values, under one spending key, and the
/// public values that enter and leave the pool.
fn fixture_with_values(
    inputs: [u64; NOTES],
    outputs: [u64; NOTES],
    public: [u64; 2],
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
        let path = if inputs[index] == 0 {
            RecoveryPath {
                position: 0,
                siblings: [Fp::ZERO; DEPTH],
            }
        } else {
            let position = inputs[..index].iter().filter(|&&value| value != 0).count() as u32;
            tree.path(position).unwrap()
        };
        InputNote {
            note: Value::known(notes[index]),
            path: Value::known(path),
            scope: Value::known(scopes[index]),
        }
    });
    let notes_out: [Note; NOTES] = core::array::from_fn(|index| {
        let (_, note, _, _) = base(&mut runner, outputs[index]);
        let rho = Rho::from_nf_old(nullifiers[index]);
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
            psi: Value::known(note.psi()),
            rcm: Value::known(note.rcm()),
        }
    });
    let instance = Instance {
        anchor: tree.anchor(),
        nullifiers,
        commitments: notes_out.each_ref().map(|note| note.commitment().into()),
        sighash: FIXTURE_SIGHASH,
        value_in: NoteValue::from_raw(public[0]),
        value_out: NoteValue::from_raw(public[1]),
    };
    let circuit = IronwoodJoinSplit {
        sk: Value::known(sk),
        inputs: input_notes,
        outputs: output_notes,
    };
    (circuit, instance)
}

#[test]
fn joinsplits_inputs_from_both_address_scopes() {
    let (circuit, instance) = join_split_fixture();
    let instances = instance.to_halo2_instance();
    MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .assert_satisfied();
}

#[test]
fn zero_value_input_can_omit_membership() {
    let (circuit, instance) = fixture_with_values([9, 0], [6, 3], [0, 0]);
    let instances = instance.to_halo2_instance();
    MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .assert_satisfied();
}

#[test]
fn rejects_wrong_membership_for_a_nonzero_input() {
    let (mut circuit, instance) = join_split_fixture();
    let instances = instance.to_halo2_instance();
    circuit.inputs[1].path = circuit.inputs[1].path.clone().map(|mut path| {
        path.position ^= 1;
        path
    });
    assert!(MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .verify()
        .is_err());
}

#[test]
fn rejects_wrong_scope_and_requires_the_same_key_for_both_inputs() {
    let (mut circuit, instance) = join_split_fixture();
    let instances = instance.to_halo2_instance();
    // The second note is still in the tree and under the right spending key.
    circuit.inputs[1].scope = Value::known(Scope::External);
    assert!(MockProver::run(ROW_LOG, &circuit, instances.clone())
        .unwrap()
        .verify()
        .is_err());

    circuit.inputs[1].scope = Value::known(Scope::Internal);
    // A fixed valid spending key unrelated to the fixture's notes.
    const WRONG_SPENDING_KEY: [u8; KEY_BYTES] = [0x2a; KEY_BYTES];
    circuit.sk = Value::known(SpendingKey::from_bytes(WRONG_SPENDING_KEY).unwrap());
    assert!(MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .verify()
        .is_err());
}

#[test]
fn rejects_an_incorrect_output_commitment() {
    let (circuit, instance) = join_split_fixture();
    let mut instances = instance.to_halo2_instance();
    instances[PRIMARY_COLUMN][COMMITMENT_ROW + 1] += Fp::ONE;
    assert!(MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .verify()
        .is_err());
}
