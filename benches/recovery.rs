use std::time::Instant;

use orchard::circuit::RecoveryBenchmarkFixture;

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

fn main() {
    // Rayon reads this when its global pool is first built. Set it before the
    // fixture constructs or proves anything, and honor an explicit override.
    if std::env::var_os("RAYON_NUM_THREADS").is_none() {
        std::env::set_var("RAYON_NUM_THREADS", DEFAULT_RAYON_THREADS);
    }

    let fixture = RecoveryBenchmarkFixture::build();
    for run in 0..=BENCHMARK_SAMPLES {
        let start = Instant::now();
        let advice = fixture.synthesize().expect("synthesize recovery advice");
        let synthesis_ms = start.elapsed().as_secs_f64() * 1_000.0;

        let start = Instant::now();
        let proof = fixture.prove(&advice).expect("prove recovery").to_bytes();
        let prove_ms = start.elapsed().as_secs_f64() * 1_000.0;

        let start = Instant::now();
        assert!(
            fixture.decode_and_verify(&proof),
            "recovery proof must verify"
        );
        let decode_verify_ms = start.elapsed().as_secs_f64() * 1_000.0;

        println!(
            "recovery run={run} bytes={} synthesis_ms={synthesis_ms:.3} prove_ms={prove_ms:.3} synthesis_prove_ms={:.3} decode_verify_ms={decode_verify_ms:.3}",
            proof.len(),
            synthesis_ms + prove_ms,
        );
    }

    #[cfg(any(target_os = "macos", target_os = "linux"))]
    if let Some(peak) = peak_rss_bytes() {
        println!("recovery process peak RSS bytes={peak}");
    }
}
