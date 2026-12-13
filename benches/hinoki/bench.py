#!/usr/bin/env python3
"""Replay an earlier published Hinoki benchmark with its archived fixtures and Halo2 revision."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile


# This commit is a parent of the merge that introduced this replay command.
BENCHMARK_COMMIT = "5050d272bc9f7b9e6fce1c6044a7240a9c0d9444"


def main():
    script = Path(__file__).resolve()
    orchard = script.parents[2]
    environment = os.environ.copy()
    environment.setdefault("CARGO_TARGET_DIR", str(orchard / "target" / "hinoki"))

    with tempfile.TemporaryDirectory(prefix="orchard-hinoki-source.") as directory:
        snapshot = Path(directory)
        archive = snapshot / "benchmark.tar"
        subprocess.run(
            ["git", "archive", "--format=tar", f"--output={archive}", BENCHMARK_COMMIT],
            cwd=orchard,
            check=True,
        )
        subprocess.run(["tar", "-xf", str(archive), "-C", str(snapshot)], check=True)
        subprocess.run(
            ["git", "apply", "--unidiff-zero", str(script.with_name("halo2.patch"))],
            cwd=snapshot,
            check=True,
        )
        runner = snapshot / script.relative_to(orchard)
        return subprocess.call([sys.executable, str(runner), *sys.argv[1:]], env=environment)


if __name__ == "__main__":
    sys.exit(main())
