#!/usr/bin/env python3
"""Build and replay the Hinoki Action and Recovery benchmark rows."""

import argparse
import csv
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
import tempfile


TOOLCHAIN = "+1.97.1"
CASES = {
    "action": (
        "circuit::tests::bitz_experiment::post_nu6_3_action_bench",
        "IRONWOOD_ACTION",
        "beep:6-8/3/19/17/0",
    ),
    "recovery": (
        "circuit::recovery::tests::full_bitz::full_recovery_bitz",
        "IRONWOOD_FULL_BITZ",
        "beep:5-8/4/16/17/0",
    ),
}
# One warm-up followed by five measured proofs with distinct fixtures.
RUNS = 6
BACKENDS = ("portable", "asm")
SAMPLE = re.compile(
    r"^proof hash=([0-9a-f]{64})\n\w+ run=(\d+) bytes=(\d+) prove_ms=([\d.]+) "
    r"decode_verify_ms=([\d.]+) synthesis_ms=([\d.]+) profile=(\S+)$",
    re.MULTILINE,
)


def build(orchard, output, backend, offline):
    command = [
        "cargo", TOOLCHAIN, "test", "--locked", "--release", "--lib", "--no-run",
        "--message-format=json",
    ]
    if backend == "asm":
        command.extend(["--features", "pasta_curves/asm"])
    if offline:
        command.append("--offline")
    environment = os.environ.copy()
    environment.pop("CARGO_ENCODED_RUSTFLAGS", None)
    environment["RUSTFLAGS"] = "-C target-cpu=native"
    metadata = output / f"{backend}-build.jsonl"
    log = output / f"{backend}-build.log"
    print(f"Building {backend}. Log at {log}", flush=True)
    with metadata.open("w") as stdout, log.open("w") as stderr:
        result = subprocess.run(
            command, cwd=orchard, env=environment, stdout=stdout, stderr=stderr,
        )
    if result.returncode:
        raise SystemExit(f"Cargo build failed. See {log} and {metadata}")
    artifacts = [
        record for line in metadata.read_text().splitlines()
        if (record := json.loads(line))["reason"] == "compiler-artifact"
    ]
    [pasta] = [i for i in artifacts if i["target"]["name"] == "pasta_curves"]
    if ("asm" in pasta["features"]) != (backend == "asm"):
        raise SystemExit(f"Unexpected pasta_curves features in {metadata}")
    [binary] = [
        i["executable"] for i in artifacts
        if i["target"]["name"] == "orchard" and i["profile"]["test"] and i["executable"]
    ]
    return binary


def measure(circuit, backend, binary, output, reference):
    fixture, env_prefix, profile = CASES[circuit]
    environment = {
        key: value for key, value in os.environ.items()
        if not key.startswith(("IRONWOOD_ACTION_", "IRONWOOD_FULL_BITZ_", "IRONWOOD_BITZ_"))
    }
    environment.update({
        f"{env_prefix}_RUNS": str(RUNS),
        f"{env_prefix}_PROFILES": profile,
        "RAYON_NUM_THREADS": "1",
        "IRONWOOD_BLAKE2B_BACKEND": "binary",
        "IRONWOOD_BITZ_OPENING_TIMINGS": "1",
        "IRONWOOD_FULL_BITZ_TRACE": "1",
        "IRONWOOD_FULL_BITZ_CENSUS": "1",
    })
    log = output / f"{circuit}-{backend}.log"
    print(f"Running {circuit} with {backend}. Log at {log}", flush=True)
    command = [binary, "--ignored", "--exact", fixture, "--test-threads=1", "--nocapture"]
    with log.open("w") as stdout, subprocess.Popen(
        command, env=environment, stdout=stdout, stderr=subprocess.STDOUT,
    ) as child:
        _, status, usage = os.wait4(child.pid, 0)
        child.returncode = os.waitstatus_to_exitcode(status)
        if child.returncode:
            raise SystemExit(f"Fixture failed. See {log}")

    records = SAMPLE.findall(log.read_text())
    if [int(record[1]) for record in records] != list(range(RUNS)):
        raise SystemExit(f"Expected {RUNS} verified proofs in order. See {log}")
    rss_bytes = usage.ru_maxrss if sys.platform == "darwin" else usage.ru_maxrss * 1024
    for digest, run, size, prove, verify, synthesis, actual_profile in records:
        if (size, digest) != reference[circuit, run] or actual_profile != profile:
            raise SystemExit(f"Proof or profile mismatch for {circuit} run {run}. See {log}")
        yield {
            "circuit": circuit, "backend": backend, "profile": profile, "run": int(run),
            "proof_bytes": int(size), "hash": digest, "synthesis_ms": float(synthesis),
            "prove_ms": float(prove), "total_ms": round(float(synthesis) + float(prove), 3),
            "decode_verify_ms": float(verify), "peak_rss_bytes": rss_bytes,
        }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--backend", choices=("both", *BACKENDS), default="portable")
    parser.add_argument("--offline", action="store_true")
    args = parser.parse_args()
    orchard = Path(__file__).resolve().parents[2]
    backends = BACKENDS if args.backend == "both" else (args.backend,)
    output = Path(tempfile.mkdtemp(prefix="hinoki-benchmarks."))
    with Path(__file__).with_name("reference-proofs.tsv").open() as source:
        reference = {
            (row["circuit"], row["run"]): (row["proof_bytes"], row["hash"])
            for row in csv.DictReader(source, delimiter="\t")
        }
    binaries = {name: build(orchard, output, name, args.offline) for name in backends}
    all_samples = []
    for circuit in CASES:
        order = reversed(backends) if circuit == "recovery" else backends
        for backend in order:
            samples = list(measure(circuit, backend, binaries[backend], output, reference))
            all_samples.extend(samples)
            warm = samples[1:]
            sizes = [sample["proof_bytes"] for sample in warm]
            totals = [sample["total_ms"] for sample in warm]
            print(
                f"{circuit} {backend}  {median(sizes):,} B  "
                f"{median(totals):.3f} ms synthesis + prove "
                f"({min(totals):.3f}–{max(totals):.3f} ms)  "
                f"{warm[0]['peak_rss_bytes'] / 2**30:.2f} GiB peak RSS",
                flush=True,
            )
    with (output / "samples.tsv").open("w") as destination:
        writer = csv.DictWriter(destination, fieldnames=list(all_samples[0]), delimiter="\t")
        writer.writeheader()
        writer.writerows(all_samples)
    print(f"Matched the published run's proof digests for all {len(all_samples)} proofs.")


if __name__ == "__main__":
    main()
