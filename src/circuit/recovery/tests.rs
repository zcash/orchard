//! Witness construction and checks for one-note recovery.

use alloc::{vec, vec::Vec};
use std::println;

use ff::FromUniformBytes;
use group::Curve;
use halo2_gadgets::poseidon::primitives::{ConstantLength, Hash, P128Pow5T3};
use halo2_proofs::dev::MockProver;
use proptest::{
    strategy::{Strategy, ValueTree},
    test_runner::TestRunner,
};

use crate::{
    builder::testing::arb_spendable_note,
    keys::{FullViewingKey, Scope, SpendingKey},
    value::NoteValue,
    Note, NoteVersion,
};

use self::native::{prf_expand, RecoverySpendingKey};
use super::{
    hash::qr_preimage,
    keys::ASK_DOMAIN,
    payment::{public_balance, NOTE_DOMAIN, RATE, WIDTH},
    tree::{LegacyLeaf, RecoveryTree},
    *,
};

mod fixtures;
mod native;
mod rigidity;

const NOTE_VALUE: u64 = 9;
const OUTPUT_VALUE: u64 = 7;

#[derive(Clone, Copy)]
enum TestAuthority {
    Legacy,
    Quantum,
}

/// `[H^ask(sk)] G`. The statement takes it without the sign adjustment that
/// key generation applies to `ask`.
fn derived_ak(spending_key: &SpendingKey) -> pallas::Affine {
    let ask = prf_expand(spending_key.to_bytes(), ASK_DOMAIN).finalize();
    let ask = Scalar::from_uniform_bytes(ask.as_array());
    (pallas::Point::from(spend_auth_generator()) * ask).to_affine()
}

fn has_odd_y(point: pallas::Affine) -> bool {
    point.coordinates().unwrap().y().to_repr()[0] & 1 == 1
}

/// The public coordinates of `rk` for this `ak` and randomizer.
fn randomized(ak: pallas::Affine, alpha: Scalar) -> [Fp; 2] {
    let randomizer = pallas::Point::from(spend_auth_generator()) * alpha;
    let rk = (pallas::Point::from(ak) + randomizer).to_affine();
    let rk = rk.coordinates().unwrap();
    [*rk.x(), *rk.y()]
}

fn fixture_key() -> SpendingKey {
    let (spending_key, ..) = arb_spendable_note(NoteValue::ZERO, NoteVersion::V3)
        .new_tree(&mut TestRunner::deterministic())
        .unwrap()
        .current();
    spending_key
}

fn fresh_alpha() -> Scalar {
    let mut rng = rand::rng();
    Scalar::random(&mut rng)
}

fn recovery_fixture(authority: TestAuthority, scope: Scope) -> (RecoveryNoteOpening, Vec<Vec<Fp>>) {
    recovery_fixture_for(&fixture_key(), authority, scope, fresh_alpha())
}

fn recovery_fixture_for(
    spending_key: &SpendingKey,
    authority: TestAuthority,
    scope: Scope,
    alpha: Scalar,
) -> (RecoveryNoteOpening, Vec<Vec<Fp>>) {
    recovery_fixture_with(spending_key, authority, scope, NoteVersion::V3, alpha)
}

/// Build the witness and public inputs for a note of the given version. The
/// tree, the nullifier and the preimage all follow that note.
fn recovery_fixture_with(
    spending_key: &SpendingKey,
    authority: TestAuthority,
    scope: Scope,
    version: NoteVersion,
    alpha: Scalar,
) -> (RecoveryNoteOpening, Vec<Vec<Fp>>) {
    let amount = NoteValue::from_raw(NOTE_VALUE);
    let output_amount = NoteValue::from_raw(OUTPUT_VALUE);
    let mut runner = TestRunner::deterministic();
    let (_, base, _, _) = arb_spendable_note(amount, NoteVersion::V3)
        .new_tree(&mut runner)
        .unwrap()
        .current();
    let legacy_fvk = FullViewingKey::from(spending_key);
    let (fvk, authority, ak) = match authority {
        TestAuthority::Legacy => (
            legacy_fvk,
            RecoveryAuthority::Legacy(*spending_key.to_bytes()),
            derived_ak(spending_key),
        ),
        TestAuthority::Quantum => {
            let secret = RecoverySpendingKey::derive(spending_key);
            let mut bytes = legacy_fvk.to_bytes();
            bytes[2 * KEY_BYTES..].copy_from_slice(&secret.external_rivk(&legacy_fvk).to_repr());
            let fvk = FullViewingKey::from_bytes(&bytes).unwrap();
            let ak = pallas::Affine::from_bytes(&bytes[..KEY_BYTES].try_into().unwrap()).unwrap();
            let nk = Fp::from_repr(bytes[KEY_BYTES..2 * KEY_BYTES].try_into().unwrap()).unwrap();
            let qsk = secret.0;
            (fvk, RecoveryAuthority::Quantum { qsk, ak, nk }, ak)
        }
    };
    let note = Note::from_parts(
        fvk.address(base.recipient().diversifier(), scope),
        base.value(),
        base.rho(),
        *base.rseed(),
        version,
    )
    .unwrap();
    // Use a distinct first leaf to exercise the right-child branch.
    let (_, sibling, _, _) = arb_spendable_note(NoteValue::ZERO, NoteVersion::V3)
        .new_tree(&mut runner)
        .unwrap()
        .current();
    let tree = RecoveryTree::build([LegacyLeaf::from(&sibling), LegacyLeaf::from(&note)]).unwrap();
    let mut public = vec![tree.anchor().root];
    public.extend(randomized(ak, alpha));
    let nullifier = Fp::from_repr(note.nullifier(&fvk).to_bytes()).unwrap();
    public.push(nullifier);

    let mut rng = rand::rng();
    let owner = Fp::random(&mut rng);
    let nonce = Fp::random(&mut rng);
    let output_cm = Hash::<Fp, P128Pow5T3, ConstantLength<5>, WIDTH, RATE>::init().hash([
        Fp::from(NOTE_DOMAIN),
        owner,
        Fp::from(output_amount.inner()),
        nonce,
        nullifier,
    ]);
    public.push(output_cm);
    let digest = blake3::hash(b"synthetic Ironwood recovery payment");
    let digest = digest
        .as_bytes()
        .as_chunks::<{ size_of::<u128>() }>()
        .0
        .iter()
        .map(|word| Fp::from_u128(u128::from_le_bytes(*word)))
        .collect::<Vec<_>>();
    let mut instances = vec![public, digest];
    instances.extend(public_balance(amount - output_amount));
    let circuit = RecoveryNoteOpening {
        preimage: qr_preimage(&note).map(Value::known),
        path: Value::known(tree.path(1).unwrap()),
        authority: Value::known(authority),
        internal_scope: Value::known(scope == Scope::Internal),
        alpha: Value::known(alpha),
        owner: Value::known(owner),
        output: NoteFields {
            value: Value::known(output_amount),
            nonce: Value::known(nonce),
        },
    };
    (circuit, instances)
}

fn satisfied(circuit: &RecoveryNoteOpening, instances: Vec<Vec<Fp>>) -> bool {
    let prover = MockProver::run(ROW_LOG, circuit, instances).unwrap();
    prover.verify().is_ok()
}

#[test]
fn recovery_fixture_uses_fresh_private_randomizers() {
    let (_, first) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    let (_, second) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    assert_eq!(&first[0][..RK_ROW], &second[0][..RK_ROW]);
    assert_eq!(first[0][NULLIFIER_ROW], second[0][NULLIFIER_ROW]);
    assert_ne!(
        &first[0][RK_ROW..RK_ROW + 2],
        &second[0][RK_ROW..RK_ROW + 2]
    );
    assert_ne!(first[0][COMMITMENT_ROW], second[0][COMMITMENT_ROW]);
}

#[test]
fn recovers_both_key_branches_and_address_scopes() {
    for authority in [TestAuthority::Legacy, TestAuthority::Quantum] {
        for scope in [Scope::External, Scope::Internal] {
            let (circuit, instances) = recovery_fixture(authority, scope);
            let prover = MockProver::run(ROW_LOG, &circuit, instances).unwrap();
            prover.assert_satisfied();
        }
    }
}

#[test]
fn recovers_internal_notes_for_either_sign_of_ak() {
    // The internal rivk hashes ak as an x-coordinate, so a legacy key
    // recovers its change whichever sign `[H^ask(sk)] G` has.
    assert!(!has_odd_y(derived_ak(&fixture_key())));
    let spending_key = (1..)
        .filter_map(|byte| SpendingKey::from_bytes([byte; KEY_BYTES]).into_option())
        .find(|spending_key| has_odd_y(derived_ak(spending_key)))
        .unwrap();
    let (circuit, instances) = recovery_fixture_for(
        &spending_key,
        TestAuthority::Legacy,
        Scope::Internal,
        fresh_alpha(),
    );
    assert!(satisfied(&circuit, instances));
}

#[test]
fn rejects_wrong_balance_for_recovered_legacy_note() {
    let (circuit, mut instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    let amount = NoteValue::from_raw(NOTE_VALUE);
    let output_amount = NoteValue::from_raw(OUTPUT_VALUE);
    instances.pop();
    instances.extend(public_balance(amount - amount));
    assert_ne!(amount, output_amount);
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_wrong_quantum_secret_and_scope() {
    let (mut circuit, instances) = recovery_fixture(TestAuthority::Quantum, Scope::Internal);
    circuit.authority = circuit.authority.map(|authority| match authority {
        RecoveryAuthority::Quantum { ak, nk, .. } => RecoveryAuthority::Quantum {
            qsk: [0; KEY_BYTES],
            ak,
            nk,
        },
        RecoveryAuthority::Legacy(_) => unreachable!(),
    });
    assert!(!satisfied(&circuit, instances));

    let (mut circuit, instances) = recovery_fixture(TestAuthority::Legacy, Scope::Internal);
    circuit.internal_scope = Value::known(false);
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_an_rk_that_does_not_rerandomize_ak() {
    let (circuit, mut instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    instances[0][RK_ROW] += Fp::ONE;
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_identity_randomized_key() {
    let spending_key = fixture_key();
    let ask = prf_expand(spending_key.to_bytes(), ASK_DOMAIN).finalize();
    let ask = Scalar::from_uniform_bytes(ask.as_array());
    let (mut circuit, mut instances) = recovery_fixture_for(
        &spending_key,
        TestAuthority::Legacy,
        Scope::External,
        fresh_alpha(),
    );
    circuit.alpha = Value::known(-ask);
    instances[0][RK_ROW..RK_ROW + 2].fill(Fp::ZERO);
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_a_quantum_address_under_the_legacy_branch() {
    // The owner of a quantum address holds the sk that its qsk came from,
    // but BindKeys^sk derives another rivk_ext from it. The public rk
    // follows the legacy ak, so only the key binding can fail.
    let spending_key = fixture_key();
    let alpha = fresh_alpha();
    let (mut circuit, mut instances) = recovery_fixture_for(
        &spending_key,
        TestAuthority::Quantum,
        Scope::External,
        alpha,
    );
    let rk = randomized(derived_ak(&spending_key), alpha);
    instances[0][RK_ROW..RK_ROW + 2].copy_from_slice(&rk);
    circuit.authority = Value::known(RecoveryAuthority::Legacy(*spending_key.to_bytes()));
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_tampered_public_inputs() {
    let (circuit, instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    for row in [ROOT_ROW, NULLIFIER_ROW, COMMITMENT_ROW] {
        let mut tampered = instances.clone();
        tampered[0][row] += Fp::ONE;
        assert!(!satisfied(&circuit, tampered), "row {row}");
    }
}

#[test]
fn rejects_an_incorrect_legacy_path() {
    let (mut circuit, instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    circuit.path = circuit.path.map(|mut path| {
        path.position ^= 1;
        path
    });
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_another_value_for_the_recovered_note() {
    // The leaf fixes the value through the note randomness, which hashes
    // every field. A balance that follows the claimed value does not help.
    let (mut circuit, mut instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    let value = hash::DOMAIN_OFFSET + 1 + 2 * FIELD_BYTES;
    circuit.preimage[value] = circuit.preimage[value].map(|byte| byte ^ 1);
    let claimed = NoteValue::from_raw(NOTE_VALUE ^ 1);
    instances.pop();
    instances.extend(public_balance(claimed - NoteValue::from_raw(OUTPUT_VALUE)));
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_a_note_with_legacy_commitment_randomness() {
    // A V2 note derives rcm from rseed and rho alone. Its commitment may be
    // in the tree, but the relation opens only the ZIP 2005 derivation.
    let (circuit, instances) = recovery_fixture_with(
        &fixture_key(),
        TestAuthority::Legacy,
        Scope::External,
        NoteVersion::V2,
        fresh_alpha(),
    );
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_another_spending_key_for_a_legacy_note() {
    // The public rk follows the other key's ak, so only the key binding
    // between that key and the note's address can fail.
    let other = SpendingKey::from_bytes([7; KEY_BYTES]).unwrap();
    let alpha = fresh_alpha();
    let (mut circuit, mut instances) = recovery_fixture_for(
        &fixture_key(),
        TestAuthority::Legacy,
        Scope::External,
        alpha,
    );
    let rk = randomized(derived_ak(&other), alpha);
    instances[0][RK_ROW..RK_ROW + 2].copy_from_slice(&rk);
    circuit.authority = Value::known(RecoveryAuthority::Legacy(*other.to_bytes()));
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn rejects_a_viewing_key_holder_under_the_quantum_branch() {
    // A full viewing key reveals the ak and nk of a legacy address. With a
    // qsk of the holder's choice they derive another rivk_ext.
    let spending_key = fixture_key();
    let viewing_key = FullViewingKey::from(&spending_key).to_bytes();
    let ak = pallas::Affine::from_bytes(&viewing_key[..KEY_BYTES].try_into().unwrap()).unwrap();
    let nk = Fp::from_repr(viewing_key[KEY_BYTES..2 * KEY_BYTES].try_into().unwrap()).unwrap();
    let alpha = fresh_alpha();
    let (mut circuit, mut instances) =
        recovery_fixture_for(&spending_key, TestAuthority::Legacy, Scope::External, alpha);
    instances[0][RK_ROW..RK_ROW + 2].copy_from_slice(&randomized(ak, alpha));
    circuit.authority = Value::known(RecoveryAuthority::Quantum {
        qsk: [9; KEY_BYTES],
        ak,
        nk,
    });
    assert!(!satisfied(&circuit, instances));
}

#[test]
fn recovers_under_the_quantum_branch_for_either_sign_of_ak() {
    // Only the x-coordinate of ak enters a hash or a commitment. The prover
    // takes the sign whose rk the signer can sign for.
    let alpha = fresh_alpha();
    let (mut circuit, mut instances) = recovery_fixture_for(
        &fixture_key(),
        TestAuthority::Quantum,
        Scope::External,
        alpha,
    );
    let mut negated = pallas::Affine::identity();
    circuit.authority = circuit.authority.map(|authority| match authority {
        RecoveryAuthority::Quantum { qsk, ak, nk } => {
            negated = -ak;
            RecoveryAuthority::Quantum { qsk, ak: -ak, nk }
        }
        RecoveryAuthority::Legacy(_) => unreachable!(),
    });
    let rk = randomized(negated, alpha);
    assert_ne!(instances[0][RK_ROW..RK_ROW + 2], rk);
    instances[0][RK_ROW..RK_ROW + 2].copy_from_slice(&rk);
    assert!(satisfied(&circuit, instances));
}

#[test]
fn leaves_the_transaction_digest_to_the_transcript() {
    // No constraint reads the digest, so the relation holds for any value.
    // A proof binds it because the verifier hashes the public inputs.
    let (circuit, mut instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    instances[1][0] += Fp::ONE;
    assert!(satisfied(&circuit, instances));
}

#[test]
fn signer_uses_the_unadjusted_key_of_the_legacy_branch() {
    use crate::{
        keys::SpendAuthorizingKey,
        primitives::redpallas::{SigningKey, SpendAuth, VerificationKey},
    };
    use rand_core::SeedableRng;

    // The statement takes `[H^ask(sk)] G` as ak, whatever its sign. A wallet
    // stores ask negated when that point has an odd y, so its own signature
    // verifies under the proof's rk only for a point with an even y.
    let message = b"recovery spend authorization";
    let scalar = Scalar::from_uniform_bytes(&[5; 64]);
    for odd in [false, true] {
        let spending_key = (1..)
            .filter_map(|byte| SpendingKey::from_bytes([byte; KEY_BYTES]).into_option())
            .find(|spending_key| has_odd_y(derived_ak(spending_key)) == odd)
            .unwrap();
        let [x, y] = randomized(derived_ak(&spending_key), scalar);
        let exposed = pallas::Affine::from_xy(x, y).unwrap().to_bytes();
        let rk = VerificationKey::<SpendAuth>::try_from(exposed).unwrap();

        let ask = prf_expand(spending_key.to_bytes(), ASK_DOMAIN).finalize();
        let ask = Scalar::from_uniform_bytes(ask.as_array());
        let unadjusted = SigningKey::<SpendAuth>::try_from(ask.to_repr()).unwrap();
        let mut rng = chacha20::ChaCha20Rng::from_seed([3; 32]);
        let signature = unadjusted.randomize(&scalar).sign(&mut rng, message);
        assert!(rk.verify(message, &signature).is_ok());

        let wallet = SpendAuthorizingKey::from(&spending_key).randomize(&scalar);
        let signature = wallet.sign(&mut rng, message);
        assert_eq!(rk.verify(message, &signature).is_ok(), !odd);
    }
}

/// Prove one recovery under each key branch with the recovery FRI profile,
/// and verify both under one key.
#[test]
#[ignore = "run in release mode with about 6 GiB available for proving"]
fn proves_recoveries_under_fri() {
    use self::fixtures::RecoveryKey;
    use std::time::Instant;

    let (circuit, instances) = recovery_fixture(TestAuthority::Legacy, Scope::External);
    let fixture = MockProver::run(ROW_LOG, &circuit, instances.clone()).unwrap();
    let key = RecoveryKey::from_fixture(&fixture).unwrap();
    let start = Instant::now();
    let proof = key.prove_fixture(&fixture, &instances).unwrap();
    let proving = start.elapsed();
    drop(fixture);
    let start = Instant::now();
    assert!(key.verify(&instances, &proof));
    println!(
        "recovery proving_ms={:.0} verification_ms={:.0} proof_bytes={}",
        proving.as_secs_f64() * 1_000.0,
        start.elapsed().as_secs_f64() * 1_000.0,
        proof.to_bytes().len(),
    );

    let proof = key.read_proof(&instances, &proof.to_bytes()).unwrap();
    assert!(key.verify(&instances, &proof));

    // The verifier hashes every public input, including the transaction
    // digest, into its proof transcript. This check tests transcript binding;
    // it does not establish chosen-message signature-of-knowledge security.
    let balance = instances.len() - 1;
    for (column, row) in [
        (0, 0),
        (0, RK_ROW),
        (0, NULLIFIER_ROW),
        (0, COMMITMENT_ROW),
        (1, 0),
        (balance, 0),
    ] {
        let mut tampered = instances.clone();
        tampered[column][row] += Fp::ONE;
        assert!(!key.verify(&tampered, &proof), "column {column} row {row}");
    }

    // The key does not depend on the witness, so it serves the other branch
    // and scope. Neither proof verifies for the other statement.
    let (circuit, other) = recovery_fixture(TestAuthority::Quantum, Scope::Internal);
    let fixture = MockProver::run(ROW_LOG, &circuit, other.clone()).unwrap();
    let other_proof = key.prove_fixture(&fixture, &other).unwrap();
    assert!(key.verify(&other, &other_proof));
    assert!(!key.verify(&instances, &other_proof));
    assert!(!key.verify(&other, &proof));
}
