//! Circuit checks for IronwoodJoinSplit.

use crate::{
    keys::{FullViewingKey, Scope, SpendingKey},
    spec::{commit_ivk, mod_r_p},
    value::{NoteValue, ValueSum},
};
use ff::{Field, PrimeField};
use group::Curve;
use halo2_proofs::{
    circuit::Value,
    dev::{FailureLocation, MockProver, VerifyFailure},
    plonk::Any,
};

use super::{
    proof::RecoveryKey,
    testing::{
        fixture_with_output_rho, fixture_with_values, join_split_fixture, FIXTURE_BALANCE,
        FIXTURE_INPUTS, FIXTURE_OUTPUTS,
    },
    Fp, Instance, IronwoodJoinSplit, KEY_BYTES, NOTES, NULLIFIER_ROW, PRIMARY_COLUMN, PRIMARY_LEN,
};

mod fixtures;
mod roots;

/// The domain size that `MockProver` checks the circuit with. The circuit has
/// segments of a binary circuit, so `MockProver` gives each region rows of its own,
/// and the layout that checks BLAKE2b in gates needs this many.
pub(super) const ROW_LOG: u32 = 18;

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
    let circuit = circuit.with_blake2b::<true>();
    let instances = instance.to_halo2_instance();
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    fixture.assert_satisfied();
    let key = RecoveryKey::from_circuit(&circuit).unwrap();
    let proof = key.prove(&circuit, &instance).unwrap();
    assert!(key.verify(&instance, &proof));
}

#[test]
fn rejects_wrong_membership_for_a_nonzero_input() {
    let (circuit, instance) = join_split_fixture();
    let mut circuit = circuit.with_blake2b::<true>();
    let instances = instance.to_halo2_instance();
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    fixture.assert_satisfied();
    let key = RecoveryKey::from_circuit(&circuit).unwrap();
    circuit.inputs[1].path.as_mut().unwrap().position ^= 1;
    let result = key.prove(&circuit, &instance);
    assert!(result.is_err() || !key.verify(&instance, &result.unwrap()));
}

#[test]
fn rejects_the_membership_path_of_another_note() {
    let (circuit, instance) = join_split_fixture();
    let mut circuit = circuit.with_blake2b::<true>();
    let key = RecoveryKey::from_circuit(&circuit).unwrap();
    // The path of input 1 opens to the public anchor, but from the leaf of input 1.
    // The segment of input 0 reads the leaf of input 0 from its cells, so the root
    // that it computes differs from the anchor.
    circuit.inputs[0].path = circuit.inputs[1].path.clone();
    assert!(
        MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance())
            .unwrap()
            .verify()
            .is_err()
    );
    assert!(hinoki_rejects(&key, &circuit, &instance));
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

/// Whether Hinoki refuses to prove the witness, or proves something that does not verify.
fn hinoki_rejects(
    key: &RecoveryKey,
    circuit: &IronwoodJoinSplit<true>,
    instance: &Instance,
) -> bool {
    !key.prove(circuit, instance)
        .is_ok_and(|proof| key.verify(instance, &proof))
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
    for public in &mut instances[PRIMARY_COLUMN][NULLIFIER_ROW..] {
        *public += Fp::ONE;
    }
    let failures = MockProver::run(ROW_LOG, &circuit, instances)
        .unwrap()
        .verify()
        .unwrap_err();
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
    drop(prover);
    let circuit = circuit.with_blake2b::<true>();
    let key = RecoveryKey::from_circuit(&circuit).unwrap();
    assert!(hinoki_rejects(&key, &circuit, &instance));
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
    for (index, &value) in FIXTURE_OUTPUTS.iter().enumerate() {
        let (mut circuit, mut instance) = join_split_fixture();
        circuit.outputs[index].value = Value::known(NoteValue::from_raw(value + VALUE_INCREASE));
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
