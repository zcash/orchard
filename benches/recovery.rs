use std::time::Duration;

use criterion::{black_box, criterion_group, criterion_main, Criterion, SamplingMode};
use orchard::circuit::RecoveryBenchmarkFixture;

/// Default to one Rayon worker, while allowing a caller to select more.
const DEFAULT_RAYON_THREADS: &str = "1";
/// Criterion's minimum sample count gives ten independent proofs per run.
const BENCHMARK_SAMPLES: usize = 10;
/// Warm the prover with one complete proof before taking samples.
const WARMUP_SECONDS: u64 = 1;
/// Criterion extends this interval to fit the minimum number of slow samples.
const MEASUREMENT_SECONDS: u64 = 15;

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

fn recovery_prover(c: &mut Criterion) {
    // Rayon reads this when its global pool is first built. Set it before the
    // fixture constructs or proves anything, and honor an explicit override.
    if std::env::var_os("RAYON_NUM_THREADS").is_none() {
        std::env::set_var("RAYON_NUM_THREADS", DEFAULT_RAYON_THREADS);
    }

    let backend = std::env::var("ORCHARD_RECOVERY_BLAKE2B").unwrap_or_else(|_| "binary".into());
    let fixture = match backend.as_str() {
        "binary" => RecoveryBenchmarkFixture::build(),
        "pallas" => RecoveryBenchmarkFixture::build_with_pallas_blake2b(),
        _ => panic!("ORCHARD_RECOVERY_BLAKE2B must be binary or pallas"),
    };
    println!("recovery BLAKE2b={backend}");
    let preflight = fixture.prove().expect("preflight proof must be produced");
    assert!(fixture.verify(&preflight), "preflight proof must verify");
    println!(
        "recovery preflight proof bytes={}",
        preflight.to_bytes().len()
    );
    drop(preflight);

    let mut group = c.benchmark_group("ironwood-recovery");
    group.sample_size(BENCHMARK_SAMPLES);
    group.sampling_mode(SamplingMode::Flat);
    group.warm_up_time(Duration::from_secs(WARMUP_SECONDS));
    group.measurement_time(Duration::from_secs(MEASUREMENT_SECONDS));
    group.bench_function("prove-joinsplit", |bencher| {
        bencher.iter(|| black_box(fixture.prove().expect("benchmark proof must be produced")))
    });
    group.finish();

    #[cfg(any(target_os = "macos", target_os = "linux"))]
    if let Some(peak) = peak_rss_bytes() {
        println!("recovery process peak RSS bytes={peak}");
    }
}

criterion_group!(benches, recovery_prover);
criterion_main!(benches);
