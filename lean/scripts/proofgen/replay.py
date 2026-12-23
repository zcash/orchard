#!/usr/bin/env python3
"""Replays the per-circuit modules of one transcription in the namespace of another.

The modules of `FixedPostNu6_2` name the transcription relative to their namespace, so
the same text states and proves the same of the other circuits. They are in three
directories: `Orchard/Proofs/FixedPostNu6_2/`, which holds what the soundness and the
completeness proofs share, `Orchard/Proofs/Sound/FixedPostNu6_2/`, which holds the
soundness proofs, and `Orchard/Proofs/Complete/FixedPostNu6_2/`, which holds the
completeness proofs. This script writes the text of all three for a target circuit, into
`Orchard/Proofs/<Target>/`, `Orchard/Proofs/Sound/<Target>/`, and
`Orchard/Proofs/Complete/<Target>/`, changing only the circuit name.

Usage (from the `lean` directory):
    python3 scripts/proofgen/replay.py <Target> [--check] [prefix ...]

`<Target>` is `InsecurePreNu6_2` or `PostNu6_3`. With prefixes, only source files whose
name starts with one of them are replayed: the name of a shared module is relative to
its directory (`Cells.lean`), and the name of a soundness or a completeness module is
that under `Sound/` or `Complete/` (`Sound/Merkle/HashLayer.lean`,
`Complete/Pieces.lean`). With `--check`, nothing is written, and the exit status
is nonzero if a file would change.

Two kinds of module are never replayed, because something else owns them in every
circuit's directories:

- `View.lean` and `Inhabitant.lean`, which are hand-written for each circuit, and
  `Counterexample.lean`, which is hand-written and which only `InsecurePreNu6_2` has;
  and
- the generated modules `MerkleLevels.lean` and `Sound/Merkle/Levels.lean`
  (`merkle_gen.py`), `Sound/CommitIvkRows.lean` and `Sound/NoteCommit/Rows.lean`
  (`sinsemilla_gen.py`), `Complete/MerklePath/HashToPointRegion.lean` and
  `Complete/MerklePath/LevelRegions.lean` (`merkle_complete_gen.py`),
  `Complete/Ivk/CommitHashRegion.lean` (`commit_ivk_region_gen.py`), and
  `Complete/NoteCommit/HashRegion.lean` (`notecommit_complete_gen.py`), which their
  generators write for each circuit from that circuit's own transcription.

`--check` also fails if a directory of the target holds a module that is neither replayed
nor one of these, so that a module removed from the source does not linger in a target.
"""
import os
import sys

SOURCE = "FixedPostNu6_2"
ROOT = "Orchard/Proofs"
# The directories that hold per-circuit modules, each relative to `ROOT` and followed by
# the modules of a circuit that it holds and that this script does not write.
TREES = (
    ("", ("View.lean", "Inhabitant.lean", "Counterexample.lean", "MerkleLevels.lean")),
    ("Sound", ("Merkle/Levels.lean", "CommitIvkRows.lean", "NoteCommit/Rows.lean")),
    ("Complete", ("MerklePath/HashToPointRegion.lean", "MerklePath/LevelRegions.lean",
                  "Ivk/CommitHashRegion.lean", "NoteCommit/HashRegion.lean")),
)
HEADER = "-- Replayed from Orchard/Proofs/{src} by scripts/proofgen/replay.py. Do not edit.\n"


def modules(tree, circuit, skip):
    """The modules of a circuit in a directory, other than those skipped, each as its
    path and its name relative to the directory of the circuit."""
    top = os.path.join(ROOT, tree, circuit)
    for d, _, files in os.walk(top):
        for f in sorted(files):
            path = os.path.join(d, f)
            rel = os.path.relpath(path, top)
            if f.endswith(".lean") and rel not in skip:
                yield path, rel


def main():
    args = [a for a in sys.argv[1:] if a != "--check"]
    check = "--check" in sys.argv[1:]
    if not args or args[0] not in ("InsecurePreNu6_2", "PostNu6_3"):
        sys.exit(__doc__)
    target, prefixes = args[0], args[1:]
    stale, stray = [], []
    for tree, skip in TREES:
        for src, rel in modules(tree, SOURCE, skip):
            if prefixes and not any(os.path.join(tree, rel).startswith(p) for p in prefixes):
                continue
            text = HEADER.format(src=os.path.join(tree, SOURCE, rel)) \
                + open(src).read().replace(SOURCE, target)
            dst = os.path.join(ROOT, tree, target, rel)
            old = open(dst).read() if os.path.exists(dst) else None
            if old == text:
                continue
            stale.append(dst)
            if not check:
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                open(dst, "w").write(text)
        if not prefixes:
            for dst, rel in modules(tree, target, skip):
                if not os.path.exists(os.path.join(ROOT, tree, SOURCE, rel)):
                    stray.append(dst)
    for dst in stale:
        print(("stale: " if check else "wrote: ") + dst)
    for dst in stray:
        print("no source: " + dst)
    if check and (stale or stray):
        sys.exit(1)


if __name__ == "__main__":
    main()
