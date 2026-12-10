use std::time::{Instant, SystemTime, UNIX_EPOCH};

use orchard::circuit::{
    RecoveryAkitaBenchmarkFixture, RecoveryBenchmarkFixture, RecoveryTanukiBenchmarkFixture,
};

/// Default to one Rayon worker, while allowing a caller to select more.
const DEFAULT_RAYON_THREADS: &str = "1";
/// Cap substitution at the existing degree of the Recovery gates.
const COMPACT_ADVICE_DEGREE: usize = 5;
/// Number of measured proofs after one warm-up.
const BENCHMARK_SAMPLES: usize = 10;

#[cfg(target_os = "linux")]
/// Linux reports `ru_maxrss` in KiB; convert it to bytes.
const KIBIBYTE_BYTES: u64 = 1024;

#[cfg(any(target_os = "macos", target_os = "linux"))]
fn peak_rss_bytes() -> Option<u64> {
    let mut usage = std::mem::MaybeUninit::<libc::rusage>::uninit();
    // `getrusage` initializes `usage` on success, before it is read below.
    if unsafe { libc::getrusage(libc::RUSAGE_SELF, usage.as_mut_ptr()) } != 0 {
        return None;
    }
    let raw = u64::try_from(unsafe { usage.assume_init() }.ru_maxrss).ok()?;
    #[cfg(target_os = "macos")]
    {
        Some(raw)
    }
    #[cfg(target_os = "linux")]
    {
        raw.checked_mul(KIBIBYTE_BYTES)
    }
}

enum Fixture {
    Native(RecoveryBenchmarkFixture),
    Akita(RecoveryAkitaBenchmarkFixture),
    Tanuki(RecoveryTanukiBenchmarkFixture),
}

impl Fixture {
    fn prove(&self) -> Result<Vec<u8>, String> {
        match self {
            Self::Native(fixture) => fixture.prove().map(|proof| proof.to_bytes()),
            Self::Akita(fixture) => fixture.prove().map(|proof| proof.to_bytes()),
            Self::Tanuki(fixture) => fixture.prove().map(|proof| proof.to_bytes()),
        }
    }

    fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        match self {
            Self::Native(fixture) => fixture.decode_and_verify(bytes),
            Self::Akita(fixture) => fixture.decode_and_verify(bytes),
            Self::Tanuki(fixture) => fixture.decode_and_verify(bytes),
        }
    }
}

fn clock() -> u128 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos()
}

fn main() {
    // Rayon reads this when its global pool is first built. Set it before the
    // fixture constructs or proves anything, and honor an explicit override.
    if std::env::var_os("RAYON_NUM_THREADS").is_none() {
        std::env::set_var("RAYON_NUM_THREADS", DEFAULT_RAYON_THREADS);
    }

    let compact_degree = std::env::var("HINOKI_COMPACT_ADVICE_DEGREE")
        .ok()
        .map(|degree| degree.parse().expect("polynomial degree"));
    let fixture = if let Ok(mode) = std::env::var("HINOKI_TANUKI") {
        let budgets = std::env::var("TANUKI_WORD_BUDGETS").ok().map(|value| {
            let (a, b) = value.split_once(',').expect("two word budgets");
            [
                a.parse().expect("membership budget"),
                b.parse().expect("PRF budget"),
            ]
        });
        let ladder = std::env::var("TANUKI_LADDER")
            .unwrap_or_else(|_| "beep-mask-pallas-compact:6-8".to_owned());
        let profile = halo2_proofs::plonk::bitz::OpeningProfile {
            ladder: &ladder,
            recursive_k: 3,
            query_grinding: 18,
            row_log: Some(
                std::env::var("TANUKI_ROW_LOG").map_or(16, |log| log.parse().expect("row log")),
            ),
            final_log: 0,
        };
        Fixture::Tanuki(
            RecoveryBenchmarkFixture::build()
                .into_tanuki(
                    mode.starts_with("full"),
                    mode != "full",
                    (mode == "full-compact")
                        .then_some(compact_degree.unwrap_or(COMPACT_ADVICE_DEGREE)),
                    profile,
                    budgets,
                )
                .expect("compile compact Tanuki"),
        )
    } else if std::env::var("HINOKI_MASKED_AKITA").as_deref() == Ok("0") {
        Fixture::Native(RecoveryBenchmarkFixture::build())
    } else if let Some(degree) = compact_degree {
        Fixture::Akita(
            RecoveryBenchmarkFixture::build()
                .into_akita_with_compact_advice(degree)
                .expect("compile the compact masked Akita bridge"),
        )
    } else if std::env::var("HINOKI_SEPARATE_BINARY").as_deref() == Ok("0") {
        Fixture::Akita(
            RecoveryBenchmarkFixture::build()
                .into_akita()
                .expect("compile the masked Akita bridge"),
        )
    } else {
        Fixture::Akita(RecoveryAkitaBenchmarkFixture::build_separated())
    };
    if let Fixture::Akita(fixture) = &fixture {
        let (arithmetic, total) = fixture.opening_columns();
        println!(
            "masked Akita commitment packed_words={} arithmetic_columns={arithmetic}/{total}",
            fixture.packed_words()
        );
    }
    let samples = std::env::var("HINOKI_MASKED_AKITA_SAMPLES").map_or(BENCHMARK_SAMPLES, |count| {
        count.parse().expect("number of warm samples")
    });
    println!("rss-key-ready {}", clock());
    for run in 0..=samples {
        let begin = clock();
        let start = Instant::now();
        let proof = fixture.prove().expect("synthesize and prove recovery");
        let synthesis_prove_ms = start.elapsed().as_secs_f64() * 1_000.0;
        let end = clock();
        println!("rss-proof-window {begin} {end}");

        let start = Instant::now();
        assert!(
            fixture.decode_and_verify(&proof),
            "recovery proof must verify"
        );
        let decode_verify_ms = start.elapsed().as_secs_f64() * 1_000.0;

        println!(
            "recovery run={run} bytes={} synthesis_prove_ms={synthesis_prove_ms:.3} decode_verify_ms={decode_verify_ms:.3}",
            proof.len(),
        );
    }

    #[cfg(any(target_os = "macos", target_os = "linux"))]
    if let Some(peak) = peak_rss_bytes() {
        println!("recovery process peak RSS bytes={peak}");
    }
}
