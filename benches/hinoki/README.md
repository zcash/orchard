# Hinoki benchmark replay

The replay uses the exact post-NU6.3 Action and two-input, two-output Recovery JoinSplit fixtures from `ironwood-hinoki-benchmarks` at `5050d272`. The runner exports that commit and applies a manifest and lockfile patch to use the same Halo2 revision as this branch. The archived Recovery fixture uses BLAKE3 tree paths, binary BLAKE2b, and two unsigned public amounts. The current Recovery circuit uses Hinoki with BLAKE3 tree paths and one signed net balance. Hinoki checks its BLAKE2b computations in the binary trace. [Published Hinoki benchmark](https://github.com/zcash/halo2/pull/1021)

Run the command from a full Git clone with Rustup toolchain 1.97.1, Python 3.9 or later, and `tar` installed.

```sh
python3 benches/hinoki/bench.py
```

On ARM64, append `--backend both` to replay the portable and assembly builds. Use `--offline` with a populated Cargo cache. Each build checks every serialized proof against the original length and digest, including the warm-up. The expected median sizes are 66,592 bytes for Action and 75,628 bytes for Recovery.

Run `cargo bench --features recovery-circuit --bench recovery` to measure the current signed-balance circuit.
Set `ORCHARD_RECOVERY_BLAKE2B=pallas` to measure the same signed-balance witness and BEEP profile with BLAKE2b checks in the Pallas circuit.
