use std::{
    env::{self, VarError},
    time::{Instant, SystemTime, UNIX_EPOCH},
};

use orchard::circuit::{RecoveryBenchmarkFixture, RecoveryFp64BenchmarkFixture};

/// Default to one Rayon worker, while allowing a caller to select more.
const DEFAULT_RAYON_THREADS: &str = "1";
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
    Fp64(RecoveryFp64BenchmarkFixture),
}

impl Fixture {
    fn prove(&self) -> Result<Vec<u8>, String> {
        match self {
            Self::Native(fixture) => fixture.prove().map(|proof| proof.to_bytes()),
            Self::Fp64(fixture) => fixture.prove().map(|proof| proof.to_bytes()),
        }
    }

    fn decode_and_verify(&self, bytes: &[u8]) -> bool {
        match self {
            Self::Native(fixture) => fixture.decode_and_verify(bytes),
            Self::Fp64(fixture) => fixture.decode_and_verify(bytes),
        }
    }
}

fn clock() -> u128 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos()
}

fn benchmark_var(name: &str, legacy_name: &str) -> Result<String, VarError> {
    match env::var(name) {
        Err(VarError::NotPresent) => env::var(legacy_name),
        value => value,
    }
}

fn main() {
    // Rayon reads this when its global pool is first built. Set it before the
    // fixture constructs or proves anything, and honor an explicit override.
    if std::env::var_os("RAYON_NUM_THREADS").is_none() {
        std::env::set_var("RAYON_NUM_THREADS", DEFAULT_RAYON_THREADS);
    }

    let fixture =
        if benchmark_var("HINOKI_MASKED_FP64", "HINOKI_MASKED_AKITA").as_deref() == Ok("0") {
            Fixture::Native(RecoveryBenchmarkFixture::build())
        } else if std::env::var("HINOKI_SEPARATE_BINARY").as_deref() == Ok("0") {
            Fixture::Fp64(
                RecoveryBenchmarkFixture::build()
                    .into_fp64()
                    .expect("compile the masked fp64 bridge"),
            )
        } else {
            Fixture::Fp64(RecoveryFp64BenchmarkFixture::build_separated())
        };
    if let Fixture::Fp64(fixture) = &fixture {
        let (arithmetic, total) = fixture.opening_columns();
        println!(
            "fp64 Recovery layout packed_words={} arithmetic_columns={arithmetic}/{total}",
            fixture.packed_words()
        );
    }
    let samples = benchmark_var("HINOKI_MASKED_FP64_SAMPLES", "HINOKI_MASKED_AKITA_SAMPLES")
        .map_or(BENCHMARK_SAMPLES, |count| {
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
