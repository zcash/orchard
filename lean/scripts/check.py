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
  generated modules are what the transcription of that circuit renders to; and
- the table scripts: the window tables under `Orchard/Proofs/Gadgets/MulFixed/` are what
  the transcriptions fix; and
- `generators_gen.py`: the certificates and the coordinates under
  `Orchard/Proofs/Generators/` are what the tables, the lookup table of the
  transcription, and the Rust constants render to.

It also checks that no module under `Orchard/` other than those of
`Orchard/Proofs/Generators/` and the transcriptions of `Orchard/Circuit/` spells a
coordinate of a fixed base or of a starting point of a Sinsemilla hash: each names the
definition of `Orchard/Proofs/Generators/` that holds it.

Whether a table is the window table of its base is not checked here: the Lean kernel
evaluates the certificates when the library is built.

It does not check the transcriptions themselves against the Rust circuits: for that, run
the example `transcribe_action_circuit` with `--check` (see `lean/README.md`).
"""
import os
import re
import subprocess
import sys

LEAN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CIRCUITS = ("FixedPostNu6_2", "InsecurePreNu6_2", "PostNu6_3")
TABLES = "Orchard/Proofs/Gadgets/MulFixed/"
GENERATORS = "Orchard/Proofs/Generators/"
TRANSCRIPTIONS = "Orchard/Circuit/"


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
    yield ["mulfixed_gen_table.py", "--check", "spend-auth", "spendAuthGTable",
           "the spend authorization base `𝒢^Orchard`", TABLES + "SpendAuthG.lean"]
    yield ["mulfixed_base_field_gen_table.py", "--check", "FixedPostNu6_2", "nullifierKTable",
           "the nullifier base `𝒦^Orchard`", TABLES + "NullifierK.lean"]
    yield ["generators_gen.py", "--check"]


def generator_coordinates():
    """The coordinates of every fixed base and of every starting point, each with the
    module of `GENERATORS` that defines it."""
    found = {}
    directory = os.path.join(LEAN, GENERATORS)
    for name in sorted(os.listdir(directory)):
        with open(os.path.join(directory, name), encoding="utf-8") as file:
            text = file.read()
        points = re.findall(r"base := \((\d+), (\d+)\)", text)
        points += re.findall(r"^def \w+ : ℕ × ℕ :=\n  \((\d+),\n   (\d+)\)$", text,
                             re.MULTILINE)
        for point in points:
            for coordinate in point:
                found[coordinate] = GENERATORS + name
    return found


def restated_generators():
    """A line for each module that spells a coordinate that a module of `GENERATORS`
    defines."""
    coordinates = generator_coordinates()
    if len(coordinates) != 18:
        return ["expected the coordinates of six fixed bases and three starting points "
                "under %s, found %d numbers" % (GENERATORS, len(coordinates))]
    lines = []
    for directory, _, names in sorted(os.walk(os.path.join(LEAN, "Orchard"))):
        for name in sorted(names):
            path = os.path.relpath(os.path.join(directory, name), LEAN)
            if not name.endswith(".lean") or path.startswith((GENERATORS, TRANSCRIPTIONS)):
                continue
            with open(os.path.join(LEAN, path), encoding="utf-8") as file:
                numbers = set(re.findall(r"\d+", file.read()))
            for module in sorted({coordinates[n] for n in numbers & set(coordinates)}):
                lines.append("%s spells a coordinate that %s defines" % (path, module))
    return lines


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
    label = "no generator is restated"
    restated = restated_generators()
    if restated:
        failed.append(label)
        print("FAILED  " + label)
        print("\n".join(restated))
    else:
        print("ok      " + label)
    if failed:
        sys.exit("%d of the checks failed" % len(failed))
    print("every generated and replayed module is up to date")


if __name__ == "__main__":
    main()
