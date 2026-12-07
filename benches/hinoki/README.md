# Hinoki benchmarks

This branch reproduces the Action and Recovery JoinSplit rows in [Halo2 PR #1021](https://github.com/zcash/halo2/pull/1021). It uses Orchard `0fe64a408c4dda64287a7f8b32c008ad434aac80` as its base and pins Halo2 to `c4f3541f591d1e3a7d3910c74bcb091b0551cc69` in both the manifest and lockfile.

The test-only Recovery circuit uses a BLAKE3 tree and binary BLAKE2b. The Action fixture uses the post-NU6.3 circuit.

## Run

From the repository root, use Rustup with Rust 1.97.1 and Python 3.9 or later.

```sh
python3 benches/hinoki/bench.py
```

On ARM64, add `--backend both` for the portable and assembly variants. Add `--offline` when the pinned Cargo dependencies are cached.

The runner builds the locked release tests with `-C target-cpu=native` and uses one Rayon worker. Each benchmark reuses its key for one warm-up proof and five measured proofs with distinct witnesses. Action uses rates 1/64 and 1/256, with 38 and 29 queries and 19 bits of query grinding. Recovery uses rates 1/32 and 1/256, with 47 and 30 queries and 16 bits of query grinding.

The runner decodes and verifies each proof, then checks its serialized length and BLAKE3 digest against `reference-proofs.tsv`. The median lengths are 66,592 bytes for Action and 75,628 bytes for Recovery. The runner prints the directory containing build logs, fixture logs, and per-proof measurements. Synthesis and proving time exclude key preparation. Peak process RSS includes key preparation.
