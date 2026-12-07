//! Matched proof and codec measurements for the full post-NU6.3 Action.

use alloc::vec::Vec;
use core::time::Duration;
use std::{println, time::Instant};

use ff::Field;
use halo2_proofs::{
    dev::plonk_fixture::synthesize_advice,
    plonk::bitz::{Key, OpeningProfile, Proof},
};
use pasta_curves::pallas::Scalar;
use proptest::{
    strategy::{Strategy, ValueTree},
    test_runner::TestRunner,
};
use rand::{rngs::ChaCha20Rng, SeedableRng};

use crate::{
    builder::{testing::arb_spendable_note, SpendInfo},
    bundle::Flags,
    circuit::INSTANCE_ROWS,
    keys::{FullViewingKey, SpendValidatingKey},
    note::{Note, NoteVersion, Rho},
    value::{NoteValue, ValueCommitTrapdoor, ValueCommitment},
};

use super::{Circuit, Instance, MockProver, OrchardCircuitVersion, K};

const RUNS: usize = 4;
const PROFILE: &str = "beep:7-7/3/16/17/0";

fn action(seed: u64) -> (Circuit, Instance) {
    let mut rng = ChaCha20Rng::seed_from_u64(seed);
    let (sk, spent, path, anchor) = arb_spendable_note(NoteValue::from_raw(9), NoteVersion::V3)
        .new_tree(&mut TestRunner::deterministic())
        .unwrap()
        .current();
    let fvk = FullViewingKey::from(&sk);
    let nullifier = spent.nullifier(&fvk);
    let output = Note::new(
        spent.recipient(),
        NoteValue::from_raw(7),
        Rho::from_nf_old(nullifier),
        NoteVersion::V3,
        &mut rng,
    );
    let alpha = Scalar::random(&mut rng);
    let rcv = ValueCommitTrapdoor::random(&mut rng);
    let rk = SpendValidatingKey::from(fvk.clone()).randomize(&alpha);
    let cv_net = ValueCommitment::derive(spent.value() - output.value(), rcv.clone());
    let cmx = output.commitment().into();
    let spend = SpendInfo::new(fvk, spent, path).unwrap();
    let circuit =
        Circuit::from_action_context(spend, output, alpha, rcv, OrchardCircuitVersion::PostNu6_3)
            .unwrap();
    let instance =
        Instance::from_parts(anchor, cv_net, nullifier, rk, cmx, Flags::ENABLED).unwrap();
    (circuit, instance)
}

fn elapsed_ms(time: Duration) -> f64 {
    time.as_secs_f64() * 1e3
}

fn profile(spec: &str) -> OpeningProfile<'_> {
    let mut fields = spec.split('/');
    let profile = OpeningProfile {
        ladder: fields.next().unwrap(),
        recursive_k: fields.next().unwrap().parse().unwrap(),
        query_grinding: fields.next().unwrap().parse().unwrap(),
        row_log: Some(fields.next().unwrap().parse().unwrap()),
        final_log: fields.next().unwrap().parse().unwrap(),
    };
    assert!(fields.next().is_none());
    profile
}

#[test]
#[ignore = "full Action proof benchmark"]
fn post_nu6_3_action_bench() {
    let (circuit, instance) = action(1);
    let inputs = vec![instance.to_halo2_instance()[0].to_vec()];
    let mock = MockProver::run(K, &circuit, inputs).unwrap();
    mock.assert_satisfied();
    let mut key = Key::for_action(&mock.plonk_fixture(), INSTANCE_ROWS, profile(PROFILE)).unwrap();
    let specs = std::env::var("IRONWOOD_ACTION_PROFILES").unwrap();
    let profiles: Vec<_> = specs.split(',').collect();
    let runs = std::env::var("IRONWOOD_ACTION_RUNS").map_or(RUNS, |n| n.parse().unwrap());

    for run in 0..runs {
        let seed = run as u64 + 1;
        let (circuit, instance) = action(seed);
        let inputs = vec![instance.to_halo2_instance()[0].to_vec()];

        for offset in 0..profiles.len() {
            let index = if run % 2 == 0 {
                (2 * run + offset) % profiles.len()
            } else {
                (2 * run + profiles.len() - offset) % profiles.len()
            };
            let spec = profiles[index];
            key.select_opening_profile(profile(spec)).unwrap();
            let start = Instant::now();
            let advice = synthesize_advice(K, &circuit, &inputs).unwrap();
            let synthesis_ms = elapsed_ms(start.elapsed());
            let start = Instant::now();
            let bytes = key
                .prove_action_with_advice(&advice, &inputs)
                .unwrap()
                .to_bytes();
            let prove_ms = elapsed_ms(start.elapsed());
            let start = Instant::now();
            let proof = Proof::from_bytes(&key, &bytes).unwrap();
            assert!(key.verify_action(&inputs, &proof));
            let verify_ms = elapsed_ms(start.elapsed());
            println!("proof hash={}", blake3::hash(&bytes));
            println!(
                "action_bitz run={run} bytes={} prove_ms={prove_ms:.3} decode_verify_ms={verify_ms:.3} synthesis_ms={synthesis_ms:.3} profile={spec}",
                bytes.len(),
            );
        }
    }
}
