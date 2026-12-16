//! Circuit checks for IronwoodJoinSplit.

use crate::{
    keys::{FullViewingKey, Scope, SpendingKey},
    spec::{commit_ivk, mod_r_p},
    value::{NoteValue, ValueSum},
};
use ff::{Field, PrimeField};
use group::Curve;
use halo2_gadgets::utilities::rigidity::{self, Lie};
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
    ROW_LOG,
};

mod fixtures;
mod roots;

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
    // Only the binding of input 0's leaf to its note can reject it.
    circuit.inputs[0].path = circuit.inputs[1].path.clone();
    MockProver::run(ROW_LOG, &circuit, instance.to_halo2_instance())
        .unwrap()
        .assert_satisfied();
    assert!(hinoki_rejects(&key, &circuit, &instance));
}

#[test]
fn rejects_a_root_that_the_membership_path_does_not_compute() {
    // Input 1 has no value, so only the root of input 0 must equal the anchor.
    let (circuit, mut instance) = fixture_with_values([9, 0], [6, 3], ValueSum::zero());
    let circuit = circuit.with_blake2b::<true>();
    let key = RecoveryKey::from_circuit(&circuit).unwrap();
    let root = assignment(&circuit, &instance, "computed root limb", 0);
    // Claim an anchor that differs in its lowest bit, and lie about the first root
    // limb of input 0 to match it. The path still computes the true root, so only
    // the binding of the root cells to the path can reject it.
    instance.anchor.root[0] ^= 1;
    let told = only_hinoki_rejects_lie(&key, &circuit, &instance, root);
    assert_eq!(told, instance.anchor.limbs()[0]);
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

/// The index of the `nth` assignment named `site`, in the order that `rigidity` counts.
fn assignment(
    circuit: &IronwoodJoinSplit<true>,
    instance: &Instance,
    site: &str,
    nth: usize,
) -> usize {
    let (_, sites) = rigidity::sites(|| {
        MockProver::run(ROW_LOG, circuit, instance.to_halo2_instance()).unwrap()
    });
    sites
        .iter()
        .enumerate()
        .filter(|(_, name)| name.as_str() == site)
        .nth(nth)
        .map(|(index, _)| index)
        .expect("the site is assigned")
}

/// Replace one assignment, and require that the Pallas constraints accept the lie
/// while Hinoki rejects it, so that only a binding to the binary trace can reject
/// it. Return the value told.
fn only_hinoki_rejects_lie(
    key: &RecoveryKey,
    circuit: &IronwoodJoinSplit<true>,
    instance: &Instance,
    assignment: usize,
) -> Fp {
    let (prover, pallas) = rigidity::lie(assignment, || {
        MockProver::run(ROW_LOG, circuit, instance.to_halo2_instance()).unwrap()
    });
    prover.assert_satisfied();
    let (rejected, proving) = rigidity::lie(assignment, || hinoki_rejects(key, circuit, instance));
    assert!(rejected);
    // Proving synthesizes once, so the lie replaces the same cell with the same value.
    match (pallas, proving) {
        (
            Some(Lie::Cell {
                offset,
                honest,
                told,
                ..
            }),
            Some(Lie::Cell {
                offset: proving_offset,
                honest: proving_honest,
                told: proving_told,
                ..
            }),
        ) => {
            assert_eq!(
                (offset, honest, told),
                (proving_offset, proving_honest, proving_told)
            );
            told
        }
        lies => panic!("expected the same cell lie in both syntheses: {lies:?}"),
    }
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

#[test]
fn rejects_an_rcm_that_the_binary_trace_does_not_compute() {
    use super::note::qr_preimage_from_parts;
    use crate::{
        constants::fixed_bases::NOTE_COMMITMENT_PERSONALIZATION,
        note::{ExtractedNoteCommitment, PRF_EXPAND_PERSONALIZATION},
        spec::to_scalar,
    };
    use alloc::vec::Vec;
    use group::GroupEncoding;
    use pasta_curves::arithmetic::CurveAffine as _;

    // The BLAKE2b calls in synthesis order: ask, nk, the external and internal rivk,
    // then the psi and rcm of input 0 and of output 0.
    const OUTPUT_RCM_CALL: usize = 7;
    const DIGEST_WORDS: usize = 8;
    let bits = |bytes: &[u8], count: usize| -> Vec<bool> {
        (0..count)
            .map(|i| bytes[i / 8] >> (i % 8) & 1 != 0)
            .collect()
    };

    let (circuit, mut instance) = join_split_fixture();
    let circuit = circuit.with_blake2b::<true>();
    let key = RecoveryKey::from_circuit(&circuit).unwrap();
    let word = assignment(
        &circuit,
        &instance,
        "binary BLAKE2b digest word",
        OUTPUT_RCM_CALL * DIGEST_WORDS,
    );

    // Claim the commitment that output 0 opens to under the rcm of a digest whose
    // first word has its lowest bit flipped, as the lie tells the circuit. The
    // binary trace still hashes the true preimage, so only the binding of the
    // digest cells to it can reject the lie.
    let mut parts = None;
    let output = &circuit.outputs[0];
    output
        .g_d
        .zip(output.pk_d)
        .zip(output.value)
        .zip(output.rho)
        .zip(output.rseed.as_ref())
        .map(|((((g_d, pk_d), value), rho), rseed)| parts = Some((g_d, pk_d, value, rho, *rseed)));
    let (g_d, pk_d, value, rho, rseed) = parts.unwrap();
    let mut digest = *blake2b_simd::Params::new()
        .personal(PRF_EXPAND_PERSONALIZATION)
        .hash(&qr_preimage_from_parts(&rseed, g_d, pk_d, value, rho))
        .as_array();
    digest[0] ^= 1;
    let mut message = bits(&g_d.to_bytes(), 256);
    message.extend(bits(&pk_d.to_bytes(), 256));
    message.extend(bits(&value.inner().to_le_bytes(), 64));
    message.extend(bits(&rho.to_bytes(), 255));
    message.extend(bits(rseed.psi(&rho).to_repr().as_ref(), 255));
    let commitment = sinsemilla::CommitDomain::new(NOTE_COMMITMENT_PERSONALIZATION)
        .commit(message.into_iter(), &to_scalar(&digest))
        .unwrap();
    let x = *commitment.to_affine().coordinates().unwrap().x();
    instance.commitments[0] = ExtractedNoteCommitment::from_bytes(&x.to_repr()).unwrap();

    only_hinoki_rejects_lie(&key, &circuit, &instance, word);
}
