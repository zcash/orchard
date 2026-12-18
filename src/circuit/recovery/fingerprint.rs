//! Feature-gated Recovery fixtures for Hinoki verifier fingerprints.
//!
//! # What these fixtures do and do not establish
//!
//! Each capture runs the deployed Hinoki verifier once, on the pinned Recovery key, and
//! exports what it did as a Lean fixture: the bytes that each transcript hashed, the
//! proof-of-work and Merkle checks, and the claims that each stage handed to the next. The
//! exporter first checks every recorded hash against the `blake3` crate. A fixture lets a
//! Lean model be checked against one concrete Rust verifier run. It is not a soundness proof
//! of the verifier.
//!
//! * The honest capture runs on the stored proof test case, so it needs no prover and
//!   regenerates byte for byte. Its fixture names the key by the digest that
//!   `circuit_description_ironwood_recovery` pins.
//! * Hinoki's verifier stops at the first check that fails. A rejected capture therefore ends
//!   at that check and records the stage that it was in. One run is on public inputs that the
//!   key does not take, which the verifier refuses before it hashes anything. Each of the
//!   others changes one bit of the stored proof, and between them they stop in every stage
//!   that reads the proof:
//!   * in the nonce of the first proof of work, which fails;
//!   * at the start of the part that the Pallas reduction, the bit sumcheck, the BitZ
//!     reduction or the ring switch reads, each of which then fails at a proof of work of
//!     its own;
//!   * in a value that the verifier refuses as it reads it, with no hash check failed: a
//!     field element of the Pallas reduction that is not canonical, a column of the bit
//!     sumcheck that is out of range, and a value of the ring switch's trace packing whose
//!     trace is not zero;
//!   * in BEEP's final message, which fails an equation after every hash check before it
//!     has passed;
//!   * in the salt of the last opened row, which fails the Merkle check of that row.
//!
//! Set the `ORCHARD_LEAN_RECOVERY_*_OUT` variable of a driver to write its fixture. Without it
//! the driver still runs the capture and its assertions.
//!
//! The key is too large for a fixture: the fixtures carry its digests. The key driver writes the
//! key itself, as a file that holds what those digests hash, for a model that verifies with it.
//! The file is several hundred megabytes, and is generated rather than committed.
//!
//! ```text
//! ORCHARD_LEAN_RECOVERY_FIXTURE_OUT=Fixture.lean \
//!   cargo test --release --locked --lib --features recovery-fingerprint \
//!   circuit::recovery::fingerprint::recovery_fingerprint_capture
//! ```

use alloc::{string::String, vec::Vec};
use std::fs;

use ff::{Field, PrimeField};
use halo2_proofs::plonk::hinoki::fingerprint::{Stage, TranscriptEvent};

use halo2_proofs::plonk::hinoki::fingerprint::VerifierCapture;

use super::{
    proof::RecoveryKey, testing::join_split_fixture, Fp, FIELD_BYTES, PRIMARY_COLUMN, ROOT_ROW,
};

/// The name that the fixtures carry for this circuit.
pub(super) const CIRCUIT_ID: &str = "IronwoodRecovery";

/// The offset of the nonce of the first proof of work: it follows the root, the mixer seed and
/// the binding values, which are 32 bytes each.
const NONCE_OFFSET: usize = 96;

/// The offset just past BEEP's final message in the stored proof. After the final message, the
/// proof holds the last level's query nonce, its opened rows without the lane that the final
/// message determines, their siblings and their salts.
fn final_message_end(key: &RecoveryKey, instances: &[Vec<Fp>], proof: &[u8]) -> usize {
    let capture = key
        .capture_verifier(instances, proof)
        .expect("the stored proof decodes");
    let last = capture.openings.last().expect("a Merkle check");
    let rows = last.positions.len();
    proof.len() - 8 - rows * (last.width - 1) * 16 - last.siblings.len() * 32 - rows * 32
}

/// The pinned key with the public inputs and the proof of the stored test case.
fn stored_case() -> (RecoveryKey, Vec<Vec<Fp>>, Vec<u8>) {
    let (circuit, instance) = join_split_fixture();
    let circuit = circuit.with_blake2b::<true>();
    // `from_circuit` fails unless the compiled key has the pinned digest.
    let key = RecoveryKey::from_circuit(&circuit).expect("the pinned Recovery key");
    let instances = instance.to_halo2_instance();
    let case = include_bytes!("../../circuit_data/circuit_proof_test_case_ironwood_recovery.bin");
    let (anchor, case) = case.split_at(instance.anchor.root.len());
    assert_eq!(anchor, instance.anchor.root, "pinned anchor changed");
    let public_len = instances.iter().map(Vec::len).sum::<usize>() * FIELD_BYTES;
    let (public, proof) = case.split_at(public_len);
    let mut fields = public.chunks_exact(FIELD_BYTES).map(|bytes| {
        Fp::from_repr_vartime(bytes.try_into().unwrap()).expect("canonical public input")
    });
    let stored: Vec<Vec<Fp>> = instances
        .iter()
        .map(|column| fields.by_ref().take(column.len()).collect())
        .collect();
    assert_eq!(stored, instances, "pinned public inputs changed");
    (key, instances, proof.to_vec())
}

/// Check that every proof of work and every Merkle check of a run passed, so that a run
/// which the verifier rejected was rejected by a check that hashes nothing.
fn assert_no_failed_hash_check(capture: &VerifierCapture) {
    assert!(capture.openings.iter().all(|opening| opening.accepted));
    assert!(capture
        .transcripts
        .iter()
        .flat_map(|transcript| &transcript.events)
        .all(|event| !matches!(
            event,
            TranscriptEvent::Work {
                accepted: false,
                ..
            } | TranscriptEvent::CircuitWork {
                accepted: false,
                ..
            }
        )));
}

/// Check the stages that a fixture records. A rejected run stops in the last of them.
fn assert_stages(fixture: &str, stages: &str) {
    assert!(
        fixture.contains(&format!("\n  stages := [{stages}]\n")),
        "the run must go through the stages {stages}"
    );
}

/// Write a fixture to the path that `variable` names, if it is set.
fn write_if_requested(variable: &str, fixture: &str) {
    if let Some(path) = std::env::var_os(variable) {
        fs::write(&path, fixture).expect("write the Lean fixture");
    }
}

/// The verifier accepts the stored proof.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture
/// ```
#[test]
fn recovery_fingerprint_capture() {
    let (key, instances, proof) = stored_case();
    let fixture = key.dump_lean_fixture_honest(
        "PQZcash.Hinoki.Fixtures.Recovery.Honest",
        &instances,
        &proof,
    );
    // The fixture names the key by the digest that the circuit description pins.
    let pinned = include_bytes!("../../circuit_data/circuit_description_ironwood_recovery");
    assert!(fixture.contains(&format!("keyDigest := \"{}\"", hex::encode(pinned))));
    // The Recovery key has compact proofs of work in its reductions.
    assert!(fixture.contains(", compactWork := true }\n"));
    // The verifier holds the weights of Recovery's binary circuit in no table. So the binary
    // claim has no term, and the fixture records its weights by their evaluation.
    let capture = key
        .capture_verifier(&instances, &proof)
        .expect("the stored proof decodes");
    let binary = capture.claims.binary.expect("the binary claim");
    assert!(binary.terms.is_empty());
    assert!(fixture.contains(&format!(
        "evaluation := \"{}\"",
        hex::encode(binary.evaluation)
    )));
    // The capture is a function of the key, the public inputs and the proof.
    assert_eq!(
        fixture,
        key.dump_lean_fixture_honest(
            "PQZcash.Hinoki.Fixtures.Recovery.Honest",
            &instances,
            &proof
        ),
    );
    write_if_requested("ORCHARD_LEAN_RECOVERY_FIXTURE_OUT", &fixture);
}

/// The verifier rejects the stored proof on public inputs that the key does not take, before
/// it hashes anything. The key declares each limb of the anchor an unsigned integer of at
/// most 128 bits, and the first limb is `2^128` here.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_INSTANCE_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_instance
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_instance() {
    let (key, mut instances, proof) = stored_case();
    instances[PRIMARY_COLUMN][ROOT_ROW] = Fp::from_u128(u128::MAX) + Fp::ONE;
    let fixture = key.dump_lean_fixture_refused_instance(
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedInstance",
        &instances,
        &proof,
    );
    assert_stages(&fixture, ".publicInputs");
    write_if_requested(
        "ORCHARD_LEAN_RECOVERY_REJECTED_INSTANCE_FIXTURE_OUT",
        &fixture,
    );
}

/// The verifier rejects the stored proof with another nonce, at the first proof of work.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_WORK_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_work
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_work() {
    let (key, instances, mut proof) = stored_case();
    proof[NONCE_OFFSET] ^= 1;
    let fixture = key.dump_lean_fixture_rejected(
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedWork",
        &instances,
        &proof,
    );
    assert_stages(&fixture, ".publicInputs, .circuitWork");
    write_if_requested("ORCHARD_LEAN_RECOVERY_REJECTED_WORK_FIXTURE_OUT", &fixture);
}

/// Capture the stored proof with one bit changed at the start of the part that `stage` reads.
/// The stages before it see the bytes that they accepted, so the run stops in `stage`: here
/// each time at a proof of work, which no longer matches the messages that it follows.
fn capture_rejected_in(stage: Stage, namespace: &str, stages: &str, variable: &str) {
    let (key, instances, mut proof) = stored_case();
    let offset = stage_offset(&key, &instances, &proof, stage);
    proof[offset] ^= 1;
    let capture = key
        .capture_verifier(&instances, &proof)
        .expect("the changed proof decodes");
    assert_eq!(capture.rejected_in(), Some(stage));
    // The last thing that the run did was a proof-of-work check, which failed.
    let last = capture
        .transcripts
        .last()
        .and_then(|transcript| transcript.events.last());
    assert!(matches!(
        last,
        Some(
            TranscriptEvent::Work {
                accepted: false,
                ..
            } | TranscriptEvent::CircuitWork {
                accepted: false,
                ..
            }
        )
    ));
    let fixture = key.dump_lean_fixture_rejected(namespace, &instances, &proof);
    assert_stages(&fixture, stages);
    write_if_requested(variable, &fixture);
}

/// The verifier rejects the stored proof with another first message of the Pallas reduction,
/// at a proof of work of that reduction.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_PALLAS_REDUCTION_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_pallas_reduction
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_pallas_reduction() {
    capture_rejected_in(
        Stage::PallasReduction,
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedPallasReduction",
        ".publicInputs, .circuitWork, .pallasReduction",
        "ORCHARD_LEAN_RECOVERY_REJECTED_PALLAS_REDUCTION_FIXTURE_OUT",
    );
}

/// The verifier rejects the stored proof with another first message of the bit sumcheck, at a
/// proof of work of that sumcheck.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_BIT_SUMCHECK_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_bit_sumcheck
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_bit_sumcheck() {
    capture_rejected_in(
        Stage::BitSumcheck,
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedBitSumcheck",
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck",
        "ORCHARD_LEAN_RECOVERY_REJECTED_BIT_SUMCHECK_FIXTURE_OUT",
    );
}

/// The verifier rejects the stored proof with another first message of the BitZ reduction, at
/// a proof of work of that reduction.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_FP64_REDUCTION_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_fp64_reduction
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_fp64_reduction() {
    capture_rejected_in(
        Stage::Fp64Reduction,
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedFp64Reduction",
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck, .fp64Reduction",
        "ORCHARD_LEAN_RECOVERY_REJECTED_FP64_REDUCTION_FIXTURE_OUT",
    );
}

/// The verifier rejects the stored proof with another first message of the ring switch, at a
/// proof of work of the ring switch.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_RING_SWITCH_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_ring_switch
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_ring_switch() {
    capture_rejected_in(
        Stage::RingSwitch,
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedRingSwitch",
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck, .fp64Reduction, \
         .ringSwitch",
        "ORCHARD_LEAN_RECOVERY_REJECTED_RING_SWITCH_FIXTURE_OUT",
    );
}

/// Capture the stored proof with the top bit of one byte changed, where that makes a value
/// that the verifier refuses as it reads it. The run stops in `stage` with no hash check
/// failed.
fn capture_refused_value(
    stage: Stage,
    offset: impl FnOnce(&RecoveryKey, &[Vec<Fp>], &[u8]) -> usize,
    namespace: &str,
    stages: &str,
    variable: &str,
) {
    let (key, instances, mut proof) = stored_case();
    let offset = offset(&key, &instances, &proof);
    proof[offset] ^= 0x80;
    let capture = key
        .capture_verifier(&instances, &proof)
        .expect("the changed proof decodes");
    assert_eq!(capture.rejected_in(), Some(stage));
    assert_no_failed_hash_check(&capture);
    let fixture = key.dump_lean_fixture_rejected(namespace, &instances, &proof);
    assert_stages(&fixture, stages);
    write_if_requested(variable, &fixture);
}

/// The offset in the stored proof at which `stage` starts to read its own part.
fn stage_offset(key: &RecoveryKey, instances: &[Vec<Fp>], proof: &[u8], stage: Stage) -> usize {
    key.stage_offset(instances, proof, stage)
        .expect("the part of the proof that the stage reads")
}

/// The verifier rejects the stored proof with a first element of the Pallas reduction that is
/// not canonical. The stored element is below the modulus, so the top bit of its 32 bytes is
/// clear, and with that bit set they spell an integer above the modulus. The reduction refuses
/// the element as it decodes it, before it absorbs it.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_ENCODING_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_encoding
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_encoding() {
    capture_refused_value(
        Stage::PallasReduction,
        |key, instances, proof| {
            stage_offset(key, instances, proof, Stage::PallasReduction) + FIELD_BYTES - 1
        },
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedEncoding",
        ".publicInputs, .circuitWork, .pallasReduction",
        "ORCHARD_LEAN_RECOVERY_REJECTED_ENCODING_FIXTURE_OUT",
    );
}

/// The verifier rejects the stored proof with a first column of the bit sumcheck that is out
/// of range. The sumcheck announces each column as 8 bytes and requires it to be below a power
/// of two that is at most `2^63`, so it refuses one with its top bit set before it absorbs any
/// of them.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_RANGE_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_range
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_range() {
    capture_refused_value(
        Stage::BitSumcheck,
        |key, instances, proof| stage_offset(key, instances, proof, Stage::BitSumcheck) + 7,
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedRange",
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck",
        "ORCHARD_LEAN_RECOVERY_REJECTED_RANGE_FIXTURE_OUT",
    );
}

/// The verifier rejects the stored proof with a first value of the ring switch's trace
/// packing whose trace is not zero. Every value that an honest prover sends there has trace
/// zero. The trace of a field element is the sum of two bits of its 16 bytes, of which the
/// top bit is one, so the value with that bit changed has trace one. The ring switch absorbs
/// the value and then refuses it.
///
/// The ring switch ends with its trace packing: 128 values of 16 bytes, a nonce of two bytes,
/// one more value and another nonce. The opening's part of the proof follows.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_TRACE_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_trace
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_trace() {
    capture_refused_value(
        Stage::RingSwitch,
        |key, instances, proof| {
            let values =
                stage_offset(key, instances, proof, Stage::Opening) - (128 * 16 + 2 + 16 + 2);
            values + 15
        },
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedTrace",
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck, .fp64Reduction, \
         .ringSwitch",
        "ORCHARD_LEAN_RECOVERY_REJECTED_TRACE_FIXTURE_OUT",
    );
}

/// The verifier rejects the stored proof with another last element of BEEP's final message, at
/// an equation: BEEP checks that the inner product of its weights with the final message is its
/// running claim, before any later hash check.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_EQUATION_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_equation
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_equation() {
    let (key, instances, mut proof) = stored_case();
    let end = final_message_end(&key, &instances, &proof);
    proof[end - 16] ^= 1;
    // Every proof of work and every Merkle check that the run made passed.
    let capture = key.capture_verifier(&instances, &proof).unwrap();
    assert_no_failed_hash_check(&capture);
    let fixture = key.dump_lean_fixture_rejected(
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedEquation",
        &instances,
        &proof,
    );
    assert_stages(
        &fixture,
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck, .fp64Reduction, \
         .ringSwitch, .opening",
    );
    write_if_requested(
        "ORCHARD_LEAN_RECOVERY_REJECTED_EQUATION_FIXTURE_OUT",
        &fixture,
    );
}

/// The verifier rejects the stored proof with another salt for the last opened row, at the
/// Merkle check of that row.
///
/// ```text
/// ORCHARD_LEAN_RECOVERY_REJECTED_OPENING_FIXTURE_OUT=Fixture.lean \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_capture_rejected_opening
/// ```
#[test]
fn recovery_fingerprint_capture_rejected_opening() {
    let (key, instances, mut proof) = stored_case();
    // The proof ends with the salts of the rows opened at the last level.
    *proof.last_mut().unwrap() ^= 1;
    let fixture = key.dump_lean_fixture_rejected(
        "PQZcash.Hinoki.Fixtures.Recovery.RejectedOpening",
        &instances,
        &proof,
    );
    assert_stages(
        &fixture,
        ".publicInputs, .circuitWork, .pallasReduction, .bitSumcheck, .fp64Reduction, \
         .ringSwitch, .opening",
    );
    write_if_requested(
        "ORCHARD_LEAN_RECOVERY_REJECTED_OPENING_FIXTURE_OUT",
        &fixture,
    );
}

/// The key as a file that holds what its two digests hash, so that a model can load the key and
/// check it against the digests in the fixtures.
///
/// ```text
/// ORCHARD_HINOKI_RECOVERY_KEY_OUT=recovery.key \
///   cargo test --release --locked --lib --features recovery-fingerprint \
///   circuit::recovery::fingerprint::recovery_fingerprint_key
/// ```
#[test]
fn recovery_fingerprint_key() {
    let (key, _, _) = stored_case();
    let file = key.export_key();
    let rest = file
        .strip_prefix(halo2_proofs::plonk::hinoki::fingerprint::KEY_FILE_MAGIC)
        .expect("the magic of a key file");
    let (len, rest) = rest.split_at(8);
    let key_input = &rest[..u64::from_le_bytes(len.try_into().unwrap()) as usize];
    // The key's input hashes to the digest that the circuit description pins.
    let pinned = include_bytes!("../../circuit_data/circuit_description_ironwood_recovery");
    assert_eq!(
        &blake3::derive_key("zcash/halo2-hinoki/key/v1", key_input),
        pinned
    );
    if let Some(path) = std::env::var_os("ORCHARD_HINOKI_RECOVERY_KEY_OUT") {
        fs::write(&path, &file).expect("write the key file");
    }
}

/// Each exporter refuses a run of the other kind, so a fixture cannot claim the wrong mode.
#[test]
fn recovery_fingerprint_exporters_check_their_mode() {
    let (key, instances, proof) = stored_case();
    let mut rejected = proof.clone();
    rejected[NONCE_OFFSET] ^= 1;
    let honest_on_rejected = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        key.dump_lean_fixture_honest("PQZcash.Hinoki.Fixtures.Test", &instances, &rejected)
    }));
    assert!(honest_on_rejected.is_err());
    let rejected_on_honest = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        key.dump_lean_fixture_rejected("PQZcash.Hinoki.Fixtures.Test", &instances, &proof)
    }));
    assert!(rejected_on_honest.is_err());
    // A capture that panicked must not leave a session recording.
    let _: String =
        key.dump_lean_fixture_honest("PQZcash.Hinoki.Fixtures.Test", &instances, &proof);
}
