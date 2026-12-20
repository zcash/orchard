#!/usr/bin/env python3
"""Checks that every generated or replayed Lean module is what its script writes.

Usage, from any directory:

    python3 lean/scripts/check.py

It runs the check mode of each script under `scripts/proofgen`, writes nothing, and
exits with status 1 if any of them fails, after running them all:

- `replay.py <Target> --check`, for `InsecurePreNu6_2` and `PostNu6_3`: the replayed
  modules, shared, of the soundness proofs, and of the completeness proofs, are the
  modules of `FixedPostNu6_2` with the circuit name changed;
- `merkle_gen.py`, `sinsemilla_gen.py`, `merkle_complete_gen.py`,
  `commit_ivk_region_gen.py`, and `notecommit_complete_gen.py`, for each circuit: the
  generated modules are what the transcription of that circuit renders to;
- `reduction_gen.py`, `blake2b_gen.py`, and `complete_curve_gen.py`, for
  `IronwoodRecovery`: the regions of the reduction chip, the wiring of the BLAKE2b
  regions, and the regions, the window tables, and the certificates of the
  complete-curve chip are what the transcription of that circuit renders to;
- `binary_leaves_gen.py`, `binary_hashes_gen.py`, `binary_calls_gen.py`, and
  `binary_complete_gen.py`, in that order: the relations, the soundness proofs, and the
  completeness proofs of the templates of the binary circuit are what its transcription
  renders to;
- the table scripts: the window tables under `Orchard/Proofs/Gadgets/MulFixed/` are what
  the transcriptions fix; and
- `generators_gen.py`: the certificates and the coordinates under
  `Orchard/Proofs/Generators/` are what the tables, the lookup table of the
  transcription, and the Rust constants render to.

Whether a table is the window table of its base is not checked here: the Lean kernel
evaluates the certificates when the library is built.

It does not check the transcriptions themselves against the Rust circuits: for that, run
the examples `transcribe_action_circuit` and `transcribe_recovery_circuit` with `--check`
(see `lean/README.md`).
"""
import os
import subprocess
import sys

LEAN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CIRCUITS = ("FixedPostNu6_2", "InsecurePreNu6_2", "PostNu6_3")
TABLES = "Orchard/Proofs/Gadgets/MulFixed/"


def commands():
    """The command line of every check, without the interpreter."""
    for circuit in CIRCUITS[1:]:
        yield ["replay.py", circuit, "--check"]
    for circuit in CIRCUITS:
        yield ["merkle_gen.py", circuit, ".", "--check"]
        yield ["sinsemilla_gen.py", "--check", circuit]
        yield ["merkle_complete_gen.py", "--check", circuit]
        yield ["commit_ivk_region_gen.py", "--check", circuit]
        yield ["notecommit_complete_gen.py", "--check", circuit]
        yield ["valuecommit_gen_tables.py", circuit, "--check"]
        yield ["commit_ivk_gen_table.py", circuit, "--check"]
        yield ["notecommit_gen_table.py", circuit, "--check"]
    yield ["reduction_gen.py", "--check", "IronwoodRecovery"]
    yield ["blake2b_gen.py", "--check", "IronwoodRecovery"]
    yield ["complete_curve_gen.py", "--check", "IronwoodRecovery"]
    yield ["binary_leaves_gen.py", "--check"]
    yield ["binary_hashes_gen.py", "--check"]
    yield ["binary_calls_gen.py", "--check"]
    yield ["binary_complete_gen.py", "--check"]
    yield ["mulfixed_gen_table.py", "--check", "spend-auth", "spendAuthGTable",
           "the spend authorization base `𝒢^Orchard`", TABLES + "SpendAuthG.lean"]
    yield ["mulfixed_base_field_gen_table.py", "--check", "FixedPostNu6_2", "nullifierKTable",
           "the nullifier base `𝒦^Orchard`", TABLES + "NullifierK.lean"]
    yield ["generators_gen.py", "--check"]


def main():
    failed = []
    for command in commands():
        script = os.path.join("scripts", "proofgen", command[0])
        result = subprocess.run([sys.executable, "-B", script] + command[1:], cwd=LEAN,
                                capture_output=True, text=True)
        label = " ".join(command[:3] if command[0] != "replay.py" else command)
        if result.returncode == 0:
            print("ok      " + label)
        else:
            failed.append(label)
            print("FAILED  " + label)
            sys.stdout.write(result.stdout + result.stderr)
    if failed:
        sys.exit("%d of the checks failed" % len(failed))
    print("every generated and replayed module is up to date")


if __name__ == "__main__":
    main()
