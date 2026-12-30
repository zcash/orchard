"""Generates the window table of the NoteCommit randomness base from a transcription.

Usage, from any directory:

    python3 lean/scripts/proofgen/notecommit_gen_table.py <Circuit> [--check]

where `<Circuit>` is `FixedPostNu6_2`, `InsecurePreNu6_2`, or `PostNu6_3`. It reads
`Orchard/Circuit/<Circuit>.lean` and writes
`Orchard/Proofs/Gadgets/MulFixed/NoteCommitR.lean` (`noteCommitRTable`, 85 rows), from
the shape of the first region of the multiplication `[r] R` of the commitment
`Process NoteCommit inputs` of each note commitment. The three circuits fix the same
numbers, so each renders the same file.

The shapes are found by following the fields of the circuit: the fields of `Action`
that are a note commitment (a namespace `g★_d || pk★_d || …`), the type of the field
`Process NoteCommit inputs` of each, and of the fields `[r] R` and `M` of that
component. The script fails unless there are two note commitments that multiply with
the same shape and whose `hash_to_point` regions fix the same `Q`.

With `--check` nothing is written: the script fails if the committed file is not what
the transcription renders to.
"""
import os
import sys

sys.dont_write_bytecode = True  # Leave no `__pycache__` next to the scripts.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from commit_ivk_gen_table import field_type, fixed_q, render  # noqa: E402
from sinsemilla_gen import LEAN, structure_fields  # noqa: E402
from valuecommit_gen_tables import table  # noqa: E402

OUT = LEAN / "Orchard" / "Proofs" / "Gadgets" / "MulFixed" / "NoteCommitR.lean"

def read(circuit):
    """The table that the multiplications of the NoteCommit randomness base fix."""
    path = LEAN / "Orchard" / "Circuit" / (circuit + ".lean")
    lines = path.read_text(encoding="utf-8").split("\n")
    notes = [name for name, type_ in structure_fields(lines, "Action")
             if name.startswith("g★_d || pk★_d || ") and type_.startswith("Namespace.")]
    assert len(notes) == 2, notes
    commits = [field_type(lines, field_type(lines, "Action", note), "Process NoteCommit inputs")
               for note in notes]
    muls = {field_type(lines, field_type(lines, commit, "[r] R"),
                       "Full-width fixed-base mul (incomplete addition)") for commit in commits}
    qs = {fixed_q(lines, field_type(lines, commit, "M")) for commit in commits}
    assert len(muls) == 1 and len(qs) == 1, (muls, qs)
    return table(lines, "structure %s " % muls.pop(), 85)


if __name__ == "__main__":
    rows = read(sys.argv[1])
    text = render(rows, "noteCommitRTable", "notecommit_gen_table.py",
                  "the NoteCommit randomness base",
                  "the NoteCommit randomness base\n"
                  '`GroupHash^ℙ("z.cash:Orchard-NoteCommit-r", "")`',
                  "regions that multiply")
    if "--check" in sys.argv:
        assert OUT.read_text(encoding="utf-8") == text, "%s is stale" % OUT
        print("%s ok" % OUT.relative_to(LEAN))
    else:
        OUT.write_text(text, encoding="utf-8")
        print("wrote", OUT.relative_to(LEAN))
