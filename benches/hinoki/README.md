# Hinoki benchmarks

## Current Ironwood recovery

```sh
RUSTFLAGS='-C target-cpu=native' RAYON_NUM_THREADS=1 \
  cargo +1.97.1 bench --locked --features recovery-circuit --bench recovery
```

The signed-balance circuit uses BLAKE3 tree paths and checks its BLAKE2b computations in the binary trace. The benchmark reuses one compiled key and prints synthesis, proving with serialization, and decoding with verification for one warm-up proof (run 0) and ten measured proofs. Append `--features pasta_curves/asm` for the ARM64 assembly build.

## Published Action and Recovery replay

The replay uses the exact post-NU6.3 Action and two-input, two-output Recovery JoinSplit fixtures from `ironwood-hinoki-benchmarks` at `5050d272`. The runner exports that commit and applies a manifest and lockfile patch that pins Halo2 at `a88d251e`, not at this branch's revision: the archived fixtures do not build against the current Halo2. The archived Recovery fixture uses BLAKE3 tree paths, binary BLAKE2b, and two unsigned public amounts. The replay reproduces an earlier published run, not the current figures in [Halo2 #1021](https://github.com/zcash/halo2/pull/1021).

Run the command from a full Git clone with Rustup toolchain 1.97.1, Python 3.9 or later, and `tar` installed.

```sh
python3 benches/hinoki/bench.py
```

On ARM64, append `--backend both` to replay the portable and assembly builds. Use `--offline` with a populated Cargo cache. Each build checks every serialized proof against the original length and digest, including the warm-up. The expected median sizes are 66,592 bytes for Action and 75,628 bytes for Recovery.
