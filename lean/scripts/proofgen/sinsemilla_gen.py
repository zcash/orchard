#!/usr/bin/env python3
"""Generate the readings of the `hash_to_point` shapes of the Sinsemilla commitments.

Usage, from any directory:

    python3 lean/scripts/proofgen/sinsemilla_gen.py [--check] [<Circuit>]

where `<Circuit>` is `FixedPostNu6_2` (the default), `InsecurePreNu6_2`, or `PostNu6_3`.
It reads `Orchard/Circuit/<Circuit>.lean` and writes, under
`Orchard/Proofs/Sound/<Circuit>/`,

- `CommitIvkRows.lean`: the shape of the region `M` of the commitment of CommitIvk; and
- `NoteCommit/Rows.lean`: the shapes of the regions `M` of the two note commitments.

Generate for each of the three circuits: `replay.py` does not copy these two modules,
so each circuit's are rendered from its own transcription.

What a `hash_to_point` region establishes is proved once in the halo2 library, over the
columns of any chip and any message (`Columns.contract` of
`Halo2/Gadgets/Sinsemilla/HashToPoint.lean`), and
`Orchard/Proofs/Sound/<Circuit>/SinsemillaChip.lean` states the gates of the two chips of
the circuit in the library's form. A generated module holds only what that proof needs of
each shape, as lemmas of the shape:

- `rowGates` and `q_s2`: the gate, the lookup, and the `q_s2` cell of every row, each read
  from the field of the shape that states it; and
- `contract`: a region of the shape establishes the contract of `hash_to_point`, over the
  cells of the shape by name.

The modules are generated because they spell what only the transcription knows: the
numbers of words of the pieces, which starting point `Q` is, and the names of the cells of
the pieces and of the output, which carry the numbers of the transcriber. No module spells
the coordinates of `Q`: it names the definition of
`Orchard/Proofs/Generators/Sinsemilla.lean` that holds the coordinates that the shape fixes. The gate and the
lookup of a row are fields named after the offset of the row, so `rowGates` reads them all
with one `each_field`. The `q_s2` cell of a row is named after its value and its number
among the cells of that value, which is no run of names that differ in one number, so
`q_s2` lists the field of each row.

Everything is read from the transcription.

- The shapes are those of the field `M` of each structure
  `Component.«sinsemilla.commit…».Constraints`, in the order the transcription defines
  them. The one whose message has the pieces of CommitIvk (25, 1, 24, and 1 words) goes
  to `CommitIvkRows.lean`, and the others, which must have the pieces of NoteCommit, to
  `NoteCommit/Rows.lean`.
- Of a shape: the names of its gates and of its lookup (from its fields), the columns of
  the chip (from the polynomials of its `Sinsemilla gate` and `Initial y_Q` gates and of
  its lookup), which must be those of `SinsemillaChip1` or `SinsemillaChip2` of
  `Orchard/Proofs/<Circuit>/Cells.lean`, the number of rows, the `q_s2` cell of each row and its value
  (which gives the message pieces), the coordinates of `Q`, and the names of the cells of
  the pieces and of the output (from their columns and rows).
- The coordinates of `Q` must be those of exactly one definition of
  `Orchard/Proofs/Generators/Sinsemilla.lean`, which `generators_gen.py` writes.

With `--check`, nothing is written: the exit code is 1 if a file is not what the
transcription renders to. The exit code is 2 if the transcription is not of the form that
this script expects.
"""
import argparse
import pathlib
import re
import sys
import textwrap

sys.dont_write_bytecode = True  # Leave no `__pycache__` next to the scripts.

LEAN = pathlib.Path(__file__).resolve().parent.parent.parent

# The inverse of 2 in the Pallas base field, as the lookup's polynomial spells it.
INV2 = "14474011154664524427946373126085988481681528240970780357977338382174983815169"

# The chips of `Cells.lean`, by their columns: the namespace of each, and the selector
# that its `rowGate` of `SinsemillaChip.lean` wants enabled.
CHIPS = {
    (0, 1, 2, 3, 4, 12, 3): ("SinsemillaChip1", 25),
    (5, 6, 7, 8, 9, 13, 4): ("SinsemillaChip2", 29),
}

# The module that defines the coordinates of each starting point of a Sinsemilla hash.
GENERATORS = LEAN / "Orchard" / "Proofs" / "Generators" / "Sinsemilla.lean"

# The numbers of words of the message pieces of the two gadgets.
COMMIT_IVK = [25, 1, 24, 1]
NOTE_COMMIT = [25, 1, 25, 6, 1, 25, 25, 1]


class TranscriptionError(Exception):
    """A transcription does not have the form that this script expects."""


def expect(condition, message):
    """Raises `TranscriptionError` with the message unless the condition holds."""
    if not condition:
        raise TranscriptionError(message)


def starting_point(shape, xq, yq):
    """The name of the definition of `GENERATORS` that holds the coordinates of `Q` that a
    shape fixes."""
    expect(GENERATORS.exists(), "%s does not exist" % GENERATORS)
    points = re.findall(r"^def (\w+) : ℕ × ℕ :=\n  \((\d+),\n   (\d+)\)$",
                        GENERATORS.read_text(encoding="utf-8"), re.MULTILINE)
    found = [name for name, x, y in points if (int(x), int(y)) == (xq, yq)]
    expect(len(found) == 1,
           "the shape `%s` fixes a `Q` whose coordinates %d definitions of %s hold"
           % (shape, len(found), GENERATORS.relative_to(LEAN)))
    return found[0]


# Reading a transcription.


def structure_fields(lines, name):
    """The fields of `structure <name>`, in order, as pairs of a name and a type."""
    starts = [i for i, line in enumerate(lines) if line.startswith("structure %s " % name)]
    expect(len(starts) == 1, "expected one `structure %s`, found %d" % (name, len(starts)))
    fields = []
    if not lines[starts[0]].rstrip().endswith("where"):
        return fields
    for line in lines[starts[0] + 1:]:
        if not line.startswith("  "):
            break
        text = line.strip()
        if text.startswith("--"):
            continue
        m = re.fullmatch(r"«([^»]*)» : (.*)", text)
        expect(m, "`structure %s` has a line that is not a field: %s" % (name, text))
        fields.append((m.group(1), m.group(2)))
    return fields


def declaration(lines, prefix):
    """The text of the one declaration that starts with `prefix`, up to the next blank
    line: the polynomials of a gate (`structure Gate.«<gate>» `) or of a lookup
    (`def Lookup.<lookup> `)."""
    starts = [i for i, line in enumerate(lines) if line.startswith(prefix)]
    expect(len(starts) == 1, "expected one declaration `%s`, found %d" % (prefix, len(starts)))
    end = starts[0]
    while lines[end].strip():
        end += 1
    return "\n".join(lines[starts[0]:end])


def shape_cells(lines, shape):
    """The named cells of a shape: name -> (`advice` or `fixed`, column, offset)."""
    head = "namespace Cell.«%s»" % shape
    expect(head in lines, "the transcription names no cells of a shape `%s`" % shape)
    cells = {}
    for line in lines[lines.index(head) + 1:]:
        if line.startswith("end Cell."):
            break
        m = re.match(r"def «(.*)» \(r : Region F\) : F := r\.(advice|fixed) (\d+) (\d+)$", line)
        if m:
            cells[m.group(1)] = (m.group(2), int(m.group(3)), int(m.group(4)))
    return cells


def cell_at(cells, shape, kind, column, offset):
    """The name of the cell of a shape in a column at an offset."""
    names = [name for name, where in cells.items() if where == (kind, column, offset)]
    expect(len(names) == 1, "expected one cell of the shape `%s` in %s column %d at offset %d, "
           "found %d" % (shape, kind, column, offset, len(names)))
    return names[0]


def commit_shapes(lines):
    """The shapes of the regions `M` of the components `sinsemilla.commit`, in the order
    the transcription defines the components."""
    shapes = []
    for line in lines:
        m = re.match(r"structure (Component\.«sinsemilla\.commit[^»]*»\.Constraints) ", line)
        if not m:
            continue
        types = [type_ for name, type_ in structure_fields(lines, m.group(1)) if name == "M"]
        expect(len(types) == 1, "`%s` has no one field `M`" % m.group(1))
        s = re.fullmatch(r"Shape\.«(hash_to_point[^»]*)» c'\.«M»", types[0])
        expect(s, "the field `M` of `%s` is no `hash_to_point` region: %s" % (m.group(1), types[0]))
        if s.group(1) not in shapes:
            shapes.append(s.group(1))
    expect(shapes, "the transcription has no component `sinsemilla.commit`")
    return shapes


def read_hash_shape(lines, shape):
    """What a `hash_to_point` shape lays out: the names of its gates and lookup, the
    chip, its rows, its message pieces, and the names of its cells."""
    cells = shape_cells(lines, shape)

    # The gates and the lookup of the shape, the number of rows, and the cells it fixes.
    ginit = gsin = lk = init_field = None
    rows = 0
    gate, lookup, fixed = {}, {}, {}
    for name, states in structure_fields(lines, "Shape.«%s»" % shape):
        m = re.match(r"Gate\.«(Initial y_Q[^»]*)» r 0$", states)
        if m:
            ginit, init_field = m.group(1), name
            continue
        m = re.match(r"Gate\.«(Sinsemilla gate[^»]*)» r (\d+) \(enabled \[([\d, ]+)\]\)$", states)
        if m:
            gsin = m.group(1)
            gate[int(m.group(2))] = (name, m.group(3).split(", "))
            rows = max(rows, int(m.group(2)) + 1)
            continue
        m = re.match(r"Lookup\.(lookup\d+) r (\d+) \(enabled \[([\d, ]+)\]\)$", states)
        if m:
            lk = m.group(1)
            lookup[int(m.group(2))] = (name, m.group(3).split(", "))
            continue
        m = re.match(r"Cell\.«[^»]*»\.«(.*)» r = (\d+)$", states)
        expect(m and m.group(1) == name and name in cells,
               "the shape `%s` has a field that this script does not know: «%s» : %s"
               % (shape, name, states))
        fixed[cells[name]] = (name, int(m.group(2)))
    expect(ginit and gsin and lk and rows,
           "the shape `%s` lacks an `Initial y_Q` gate, a `Sinsemilla gate`, or a lookup" % shape)

    # The columns, from the polynomials.
    sin = declaration(lines, "structure Gate.«%s» " % gsin)
    look = declaration(lines, "def Lookup.%s " % lk)
    m = re.search(r"sel (\d+) \* \(\(r\.advice (\d+) offset \* r\.advice \d+ offset\) - "
                  r"\(\(r\.advice (\d+) \(offset \+ 1\) \+ \(\(\(r\.advice (\d+) offset \* "
                  r"r\.advice \d+ offset\) - r\.advice \d+ offset\) - r\.advice (\d+) offset\)\)", sin)
    fq = re.search(r"\(2 - \(r\.fixed (\d+) offset", sin)
    fy = re.search(r"\(\(r\.fixed (\d+) offset \* 2\)",
                   declaration(lines, "structure Gate.«%s» " % ginit))
    z = re.search(r"sel \d+ \* \(r\.advice (\d+) offset - \(\(\(r\.fixed", look)
    expect(m and fq and fy and z and INV2 in look,
           "the polynomials of `%s`, `%s`, or `%s` are not those that this script reads the "
           "columns of the chip from" % (gsin, ginit, lk))
    sel, L2, XA, L1, XP = (int(x) for x in m.groups())
    FQ, FY, Z = int(fq.group(1)), int(fy.group(1)), int(z.group(1))
    columns = (XA, XP, Z, L1, L2, FQ, FY)
    expect(columns in CHIPS and CHIPS[columns][1] == sel,
           "the shape `%s` is on a chip of columns %s and selector %d, which is neither chip "
           "of `Cells.lean`" % (shape, columns, sel))
    chip = CHIPS[columns][0]

    for what, key in (("`y_Q`", ("fixed", FY, 0)), ("`x_Q`", ("advice", XA, 0))):
        expect(key in fixed, "the shape `%s` does not fix %s" % (shape, what))
    yq_field, yq = fixed["fixed", FY, 0]
    xq_field, xq = fixed["advice", XA, 0]
    for i in range(rows):
        expect(("fixed", FQ, i) in fixed and i in gate and i in lookup,
               "row %d of the shape `%s` lacks its `q_s2` cell, its gate, or its lookup"
               % (i, shape))
        # `rowGates` reads the two fields of every row by these names, and proves from the
        # selectors that each enables that the selector of the gate is among them.
        expect(gate[i][0] == "%s @ %d" % (gsin, i) and lookup[i][0] == "%s @ %d" % (lk, i),
               "the gate and the lookup of row %d of the shape `%s` are not fields named "
               "after the row" % (i, shape))
        expect(str(sel) in gate[i][1] and str(sel) in lookup[i][1],
               "row %d of the shape `%s` does not enable selector %d" % (i, shape, sel))
    q = [fixed["fixed", FQ, i] for i in range(rows)]
    expect(all(v in (0, 1, 2) for _, v in q) and q[rows - 1][1] == 2
           and all(v != 2 for _, v in q[:-1]),
           "the shape `%s` does not fix `q_s2` to 0 or 1 on each row and to 2 on the last" % shape)

    # The message pieces: a piece ends on a row where `q_s2` is not 1.
    pieces, start = [], 0
    for i in range(rows):
        if q[i][1] != 1:
            pieces.append((start, i + 1 - start))
            start = i + 1
    return dict(
        shape=shape, gsin=gsin, lk=lk, rows=rows, chip=chip, Z=Z, FQ=FQ, xq=xq, yq=yq,
        q=starting_point(shape, xq, yq),
        xq_field=xq_field, yq_field=yq_field, init_field=init_field,
        pieces=pieces, q_fields=[name for name, _ in q],
        piece_cells=[cell_at(cells, shape, "advice", Z, s) for s, _ in pieces],
        out_x=cell_at(cells, shape, "advice", XA, rows),
        out_y=cell_at(cells, shape, "advice", L1, rows))


# Rendering.

SECTION = """
/-! ## The shape `{shape}` -/

/-- The gate and the lookup of each of the {rows} rows of a region of the shape. -/
theorem Shape.«{shape}».rowGates (h : Shape.«{shape}» r) : ∀ i : ℕ, i < {rows} →
    {chip}.chip.RowGate generatorTable r (i : ℤ) := by
  intro i hi
  interval_cases i
  each_field g := h "{gsin} @ " 0 "", lk := h "{lk} @ " 0 "" =>
    exact {chip}.rowGate (by decide) g lk

{q_doc}
theorem Shape.«{shape}».q_s2 (h : Shape.«{shape}» r) : ∀ i : ℕ, i < {rows} →
    r.fixed {FQ} (i : ℤ) = ((Columns.qOf [{ns}] i : ℕ) : Fp) := by
  intro i hi
  interval_cases i
  exacts [
{q_terms}]

/-- A region of the shape establishes the contract of `hash_to_point`, when the
lookup table holds the generators `S` and `Q` is the point with the coordinates
`Generators.{q}`, which the shape fixes. The pieces are the cells that the message pieces are copied to, the
running sums are the cells of the column `z` on the rows of each piece, and the
output is the final accumulator. -/
theorem Shape.«{shape}».contract (h : Shape.«{shape}» r)
    {{S : ℕ → Point}} {{Q : Point}} (tbl : GeneratorTable S generatorTable)
    (hQ : coords Q = ((Generators.{q}.1 : Fp), (Generators.{q}.2 : Fp))) :
    HashToPoint.Contract S Q
      [{piece_list}]
      [{sum_list}]
      ({out}) :=
  Columns.contract (k := {chip}.chip) [{ns}] (by decide) (by decide) tbl
    (ne_zero_of_coords hQ (by decide) (by decide)) h.«{xq_field}» h.«{yq_field}»
    ({chip}.initialYQ h.«{init_field}») hQ h.rowGates h.q_s2
"""


def wrap(terms, indent, separator=",", width=100):
    """The terms, each followed by the separator but the last, in lines of at most `width`
    columns."""
    out, cur = [], ""
    for i, term in enumerate(terms):
        piece = term + (separator if i + 1 < len(terms) else "")
        if cur and len(indent) + len(cur) + 1 + len(piece) > width:
            out.append(indent + cur)
            cur = piece
        else:
            cur = (cur + " " + piece) if cur else piece
    out.append(indent + cur)
    return "\n".join(out)


def listed(numbers):
    """Numbers as a sentence lists them: `1, 25, and 25`."""
    words = [str(n) for n in numbers]
    if len(words) < 3:
        return " and ".join(words)
    return ", ".join(words[:-1]) + ", and " + words[-1]


def render_section(d):
    """The lemmas of one shape."""
    cell = "Cell.«%s».«%%s» r" % d["shape"]
    return SECTION.format(
        ns=", ".join(str(n) for _, n in d["pieces"]),
        q_doc=textwrap.fill(
            "/-- The `q_s2` cell of each row holds the value of a message of pieces of %s "
            "words. -/" % listed(n for _, n in d["pieces"]), width=90),
        q_terms=wrap(["h.«%s»" % name for name in d["q_fields"]], "    "),
        piece_list=",\n       ".join(
            "(%s, %d)" % (cell % c, n) for c, (_, n) in zip(d["piece_cells"], d["pieces"])),
        sum_list=",\n       ".join(
            "(List.range' %d %d).map fun i : ℕ => r.advice %d (i : ℤ)" % (s, n, d["Z"])
            for s, n in d["pieces"]),
        out="%s, %s" % (cell % d["out_x"], cell % d["out_y"]),
        **d)


def describe(d):
    """The entry of one shape in the description of a module."""
    text = ("- `%s`, on `%s`: %d rows that hash a word each and one more that holds the "
            "output, for a message of pieces of %s words."
            % (d["shape"], d["chip"], d["rows"], listed(n for _, n in d["pieces"])))
    return textwrap.fill(text, width=90, subsequent_indent="  ", break_on_hyphens=False)


MODULE = """-- Generated by `scripts/proofgen/sinsemilla_gen.py`. Do not edit.
module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Generators.Sinsemilla
public import Orchard.Proofs.Sound.{circuit}.SinsemillaChip

/-!
# The `hash_to_point` {regions} of {gadget} in the `{circuit}` circuit

A region of a `hash_to_point` shape, which `SinsemillaChip::hash_to_point` lays out,
establishes the contract of the instruction
(`Halo2.Gadgets.Sinsemilla.HashToPoint.Contract`). What such a region establishes is
proved in the halo2 library over the columns of any chip (`Columns.contract`), and
`SinsemillaChip.lean` states the gates of the two chips of the circuit in the form of
the library. This module reads what that proof needs from the fields of each shape:

{shapes}

For each shape, `rowGates` and `q_s2` read the gate, the lookup, and the `q_s2` cell of
every row from the fields of the shape, and `contract` concludes over the cells that
the shape names.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Sinsemilla
open Halo2.Gadgets.Sinsemilla.HashToPoint Orchard.Proofs

variable {{r : Region Fp}}
{sections}
end Orchard.Circuit.{circuit}
"""


def render_module(circuit, gadget, sections):
    """The text of a module: the lemmas of its shapes, each as `read_hash_shape` gives it."""
    return MODULE.format(
        circuit=circuit, gadget=gadget,
        regions="region" if len(sections) == 1 else "regions",
        shapes="\n".join(describe(d) for d in sections),
        sections="".join(render_section(d) for d in sections))


def render(circuit):
    """The text of every file that this script writes, by path."""
    path = LEAN / "Orchard" / "Circuit" / (circuit + ".lean")
    expect(path.exists(), "%s does not exist" % path)
    lines = path.read_text(encoding="utf-8").split("\n")
    read = [read_hash_shape(lines, shape) for shape in commit_shapes(lines)]
    ivk = [d for d in read if [n for _, n in d["pieces"]] == COMMIT_IVK]
    note = [d for d in read if [n for _, n in d["pieces"]] == NOTE_COMMIT]
    expect(len(ivk) == 1 and len(note) == 2 and len(read) == 3,
           "expected one commitment of the pieces of CommitIvk and two of those of NoteCommit, "
           "found the shapes %s" % ", ".join("`%s`" % d["shape"] for d in read))
    out = LEAN / "Orchard" / "Proofs" / "Sound" / circuit
    return {
        out / "CommitIvkRows.lean": render_module(circuit, "CommitIvk", ivk),
        out / "NoteCommit" / "Rows.lean": render_module(circuit, "the note commitments", note),
    }


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument(
        "--check", action="store_true",
        help="write nothing; exit 1 if a file is not what the transcription renders to")
    parser.add_argument("circuit", nargs="?", default="FixedPostNu6_2")
    args = parser.parse_args()
    try:
        rendered = render(args.circuit)
    except TranscriptionError as error:
        print("error: %s" % error, file=sys.stderr)
        return 2
    if args.check:
        stale = [path for path, text in rendered.items()
                 if not path.exists() or path.read_text(encoding="utf-8") != text]
        for path in stale:
            print("%s is not what the transcription renders to; run this script without "
                  "`--check`" % path.relative_to(LEAN), file=sys.stderr)
        return 1 if stale else 0
    for path, text in rendered.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        print("wrote %s" % path.relative_to(LEAN))
    return 0


if __name__ == "__main__":
    sys.exit(main())
