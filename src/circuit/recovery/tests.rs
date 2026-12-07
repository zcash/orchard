//! Witness construction and circuit checks for IronwoodJoinSplit.

use crate::{
    builder::testing::arb_spendable_note,
    keys::{FullViewingKey, Scope, SpendingKey},
    note::{RandomSeed, Rho},
    spec::{commit_ivk, mod_r_p},
    value::{NoteValue, ValueSum},
    Note, NoteVersion,
};
use ff::{Field, PrimeField};
use group::Curve;
use halo2_proofs::{
    circuit::Value,
    dev::{FailureLocation, MockProver, VerifyFailure},
    plonk::Any,
};
use proptest::{
    strategy::{Strategy, ValueTree},
    test_runner::TestRunner,
};

use super::{
    tree::{LegacyLeaf, RecoveryPath, RecoveryTree, DEPTH},
    Fp, InputNote, Instance, IronwoodJoinSplit, OutputNote, KEY_BYTES, NOTES, NULLIFIER_ROW,
    PRIMARY_COLUMN, PRIMARY_LEN, ROW_LOG, SIGHASH_BYTES,
};

mod fixtures;
mod rigidity;

// The values of the pinned fixture. The inputs exceed the outputs by the
// signed public balance.
const FIXTURE_INPUTS: [u64; NOTES] = [9, 5];
const FIXTURE_OUTPUTS: [u64; NOTES] = [7, 6];
const FIXTURE_BALANCE: i64 = 1;
/// The transaction digest of the pinned fixture. Any value will do: no constraint
/// reads it, and the proof binds it through the transcript.
const FIXTURE_SIGHASH: [u8; SIGHASH_BYTES] = [0x5a; SIGHASH_BYTES];

/// The join-split of the pinned proof, with an input under each address scope.
fn join_split_fixture() -> (IronwoodJoinSplit, Instance) {
    fixture_with_values(
        FIXTURE_INPUTS,
        FIXTURE_OUTPUTS,
        ValueSum::from_raw(FIXTURE_BALANCE),
    )
}

/// A join-split with the given note values and signed public balance under one
/// spending key.
fn fixture_with_values(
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
fn fixture_with_output_rho(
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
            g_d: Value::known(notes[index].recipient().g_d().to_affine()),
            path: Value::known(path),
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
    let (circuit, instance) = fixture_with_values([9, 0], [6, 3], ValueSum::zero());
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

/// Whether the witness satisfies every gate and every lookup, and breaks a copy
/// constraint. A binding between two values then rejects it, and nothing else does.
fn only_copies_fail(prover: &MockProver<Fp>) -> bool {
    prover.verify().is_err_and(|failures| {
        failures
            .iter()
            .all(|failure| matches!(failure, VerifyFailure::Permutation { .. }))
    })
}

#[test]
fn rejects_a_diversified_base_that_the_note_does_not_encode() {
    let (mut circuit, instance) = join_split_fixture();
    // The first input is under the external incoming viewing key. Open it under the
    // internal one, with the base `[1 / ivk] pk_d`, for which the address of the note
    // still holds. Its path, its nullifier and the outputs do not change, so only the
    // binding of the base to the encoding of the note can reject the witness.
    let substitute = circuit
        .sk
        .as_ref()
        .zip(circuit.inputs[0].note.as_ref())
        .map(|(sk, note)| {
            let fvk = FullViewingKey::from(sk);
            let ak = Fp::from_repr(fvk.to_bytes()[..KEY_BYTES].try_into().unwrap()).unwrap();
            let rivk = fvk.rivk(Scope::Internal).inner();
            let ivk = commit_ivk(&ak, &fvk.nk().inner(), &rivk).unwrap();
            let pk_d = *note.recipient().pk_d().inner();
            (pk_d * mod_r_p(ivk).invert().unwrap()).to_affine()
        });
    circuit.inputs[0].scope = Value::known(Scope::Internal);
    circuit.inputs[0].g_d = substitute;
    let prover = MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance()).unwrap();
    assert!(only_copies_fail(&prover));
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
fn rejects_each_changed_primary_input() {
    let (circuit, instance) = join_split_fixture();
    let mut instances = instance.to_halo2_instance();
    for public in &mut instances[PRIMARY_COLUMN] {
        *public += Fp::ONE;
    }
    let failures = MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .verify()
        .unwrap_err();
    // The anchor is assigned from its public input, so its copy holds and the
    // membership gate of each input, which both have value, reads the changed anchor.
    let gates = failures
        .iter()
        .filter(|failure| matches!(failure, VerifyFailure::ConstraintNotSatisfied { .. }));
    assert_eq!(gates.count(), NOTES);
    // A changed nullifier or commitment breaks the copy that ties it to the circuit.
    for row in NULLIFIER_ROW..PRIMARY_LEN {
        let copy = VerifyFailure::Permutation {
            column: (Any::Instance, PRIMARY_COLUMN).into(),
            location: FailureLocation::OutsideRegion { row },
        };
        assert!(failures.contains(&copy), "row {row}");
    }
}

#[test]
fn rejects_an_output_rho_that_is_not_the_nullifier_of_its_input() {
    // Each output takes the nullifier of the other input as its `rho`. Only the binding
    // of an output to the input at its own index can reject the witness.
    let rho_from = core::array::from_fn(|index| (index + 1) % NOTES);
    let (circuit, instance) = fixture_with_output_rho(
        FIXTURE_INPUTS,
        FIXTURE_OUTPUTS,
        ValueSum::from_raw(FIXTURE_BALANCE),
        rho_from,
    );
    let prover = MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance()).unwrap();
    assert!(only_copies_fail(&prover));
}

#[test]
fn rejects_an_output_seed_that_does_not_match_its_commitment() {
    for index in 0..NOTES {
        let (mut circuit, instance) = join_split_fixture();
        circuit.outputs[index].rseed = circuit.outputs[(index + 1) % NOTES].rseed;
        assert!(
            MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance())
                .unwrap()
                .verify()
                .is_err()
        );
    }
}

#[test]
fn rejects_an_output_value_that_does_not_match_its_commitment() {
    const VALUE_INCREASE: u64 = 1;
    for index in 0..NOTES {
        let (mut circuit, mut instance) = join_split_fixture();
        circuit.outputs[index].value =
            Value::known(NoteValue::from_raw(FIXTURE_OUTPUTS[index] + VALUE_INCREASE));
        // Keep the public balance consistent with the changed value, so only
        // the fixed output commitment can reject it.
        instance.value_balance = ValueSum::from_raw(FIXTURE_BALANCE - VALUE_INCREASE as i64);
        assert!(
            MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance())
                .unwrap()
                .verify()
                .is_err()
        );
    }
}
