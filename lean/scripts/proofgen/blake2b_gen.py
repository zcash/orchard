#!/usr/bin/env python3
"""Generate the wiring of the BLAKE2b regions for the soundness proofs.

Usage, from any directory:

    python3 lean/scripts/proofgen/blake2b_gen.py [--check] [<Circuit>]

where `<Circuit>` is `IronwoodRecovery` (the default). It reads
`Orchard/Circuit/<Circuit>.lean` and writes
`Orchard/Proofs/Sound/<Circuit>/Blake2b/Regions.lean`, which imports the hand-written
`Orchard/Proofs/Sound/<Circuit>/Blake2b.lean`.

The module holds, in the namespace `Orchard.Circuit.<Circuit>`, the theorem `wiring` of
every shape of a region that hashes with BLAKE2b: the structure of `Blake2b.lean` for
the kind of the region (`KeyHashWiring`, `ExtRivkWiring`, `IntRivkWiring`, or
`NoteHashWiring`), from the constraints of the shape.

The module is generated because it spells what only the transcription knows: the name
of the equality that copies each nibble into the input column of a call or into a row
of the packing gate, which is numbered among the cells of its kind in the order the
chip assigns them, and the offset of each row of the gate.

With `--check`, nothing is written: the exit code is 1 if the file is not what the
transcription renders to. The exit code is 2 if the transcription is not of the form that
this script expects: a shape that does not copy a cell that the structure says it
copies, or does not hold the gate on a row that packs a nibble.
"""
import argparse
import os
import re
import sys

LEAN = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# The input column of a call, which the binary circuit binds.
INPUT = 19
NIBBLES = 16


class Unexpected(Exception):
    """The transcription is not of the form that this script expects."""


def expect(condition, message):
    if not condition:
        raise Unexpected(message)


def run(name, count, column, start, source, origin):
    """`∀ k < count`, the cell of `column` at `start + k` is that of `source` at
    `origin + k`."""
    return ("run", name, count, (column, start), (source, origin))


def grid(name, words, column, start, source, origin, stride):
    """`∀ i < words, ∀ t < 16`, the cell of `column` at `start + 16 i + t` is that of
    `source` at `origin + stride i + t`."""
    return ("grid", name, words, (column, start), (source, origin, stride))


def tag(name, offset, value):
    """The cell of the input column at `offset` is the constant `value`."""
    return ("tag", name, offset, value)


def packed(words, nibble, accumulator, first, stride, origin, spread):
    """`∀ i < words`, the rows of the packing gate from `first + stride i` take the
    nibbles of `nibble` from `origin + spread i`, the most significant first."""
    return ("packed", "packed", words, nibble, accumulator, first, stride, origin, spread)


def note(nibble, accumulator):
    return ("NoteHashWiring", (nibble, accumulator), [
        run("psiSeed", 64, INPUT, 352, nibble, 16),
        tag("psiTag0", 416, 9),
        tag("psiTag1", 417, 0),
        run("psiRho", 64, INPUT, 418, nibble, 224),
        run("rcmSeed", 64, INPUT, 772, nibble, 16),
        tag("rcmTag0", 836, 11),
        tag("rcmTag1", 837, 0),
        run("rcmNote", 272, INPUT, 838, nibble, 80),
        packed(17, nibble, accumulator, 483, 17, 80, 16),
    ])


# The structure of `Blake2b.lean` for each shape, its arguments after the region, and
# its fields.
SHAPES = {
    "ZIP 2005 ask and nk PRFs": ("KeyHashWiring", (), [
        run("askSeed", 64, INPUT, 80, 14, 16),
        tag("askTag0", 144, 6),
        tag("askTag1", 145, 0),
        run("nkSeed", 64, INPUT, 147, 14, 16),
        tag("nkTag0", 211, 7),
        tag("nkTag1", 212, 0),
    ]),
    "ZIP 2005 external rivk PRF": ("ExtRivkWiring", (), [
        tag("tag0", 80, 8),
        tag("tag1", 81, 0),
    ]),
    "ZIP 32 internal rivk": ("IntRivkWiring", (), [
        grid("key", 4, INPUT, 412, 24, 16, 33),
        tag("tag0", 476, 3),
        tag("tag1", 477, 8),
        grid("message", 8, INPUT, 478, 24, 148, 33),
        packed(12, 24, 28, 32, 33, 16, 33),
    ]),
    "ZIP 2005 BLAKE2b": note(14, 18),
    "ZIP 2005 BLAKE2b #1": note(32, 36),
    "ZIP 2005 BLAKE2b #2": note(24, 28),
    "ZIP 2005 BLAKE2b #3": note(40, 44),
}

CELL = re.compile(r"def «([^»]*)» \(r : Region F\) : F := r\.advice (\d+) (\d+)\n")
COPY = re.compile(r"  «([^»]*)» : Cell\.«[^»]*»\.«([^»]*)» r = Cell\.«[^»]*»\.«([^»]*)» r\n")
FIXED = re.compile(r"  «([^»]*)» : Cell\.«[^»]*»\.«([^»]*)» r = (\d+)\n")
GATE = re.compile(r"  «(pack nibbles into a word[^»@]*) @ (\d+)» : ")


class Shape:
    """The cells, the copies, the fixed cells, and the packing gates of a shape."""

    def __init__(self, text, name):
        self.name = name
        start = text.find("namespace Cell.«%s»\n" % name)
        expect(start >= 0, "no cells of the shape «%s»" % name)
        cells = text[start:text.index("end Cell.«%s»" % name, start)]
        where = {m.group(1): (int(m.group(2)), int(m.group(3))) for m in CELL.finditer(cells)}
        start = text.find("structure Shape.«%s» (r : Region F) : Prop where\n" % name)
        expect(start >= 0, "no shape «%s»" % name)
        body = text[start:text.index("\n\n", start)] + "\n"
        # The field that copies into a cell, with the cell that it copies.
        self.copies = {where[m.group(2)]: (m.group(1), where[m.group(3)])
                       for m in COPY.finditer(body)}
        # The field that fixes a cell, with the constant.
        self.fixed = {where[m.group(2)]: (m.group(1), int(m.group(3)))
                      for m in FIXED.finditer(body)}
        self.gates = {int(m.group(2)): "%s @ %s" % (m.group(1), m.group(2))
                      for m in GATE.finditer(body)}

    def copy(self, target, source):
        """The field that copies the cell `source` into the cell `target`."""
        expect(target in self.copies, "«%s» copies nothing into column %d, offset %d"
               % ((self.name,) + target))
        field, found = self.copies[target]
        expect(found == source, "«%s» copies column %d, offset %d into «%s», not column %d, "
               "offset %d" % ((self.name,) + found + (field,) + source))
        return "h.«%s»" % field

    def constant(self, target, value):
        """A proof that the cell `target` is `value`: a fixed cell, or a copy of one."""
        if target in self.copies:
            field, source = self.copies[target]
            expect(source in self.fixed and self.fixed[source][1] == value,
                   "«%s» does not copy the constant %d into «%s»" % (self.name, value, field))
            return "h.«%s».trans h.«%s»" % (field, self.fixed[source][0])
        expect(target in self.fixed and self.fixed[target][1] == value,
               "«%s» does not fix column %d, offset %d to %d" % ((self.name,) + target + (value,)))
        return "h.«%s»" % self.fixed[target][0]

    def gate(self, offset):
        expect(offset in self.gates, "«%s» has no packing gate at offset %d"
               % (self.name, offset))
        return "h.«%s».«constraint»" % self.gates[offset]


def wrap(terms, indent):
    """The terms of an `exacts`, wrapped."""
    lines, line = [], " " * indent + "exacts ["
    for index, term in enumerate(terms):
        piece = term + ("]" if index == len(terms) - 1 else ",")
        if len(line) + 1 + len(piece) > 100 and not line.endswith("["):
            lines.append(line)
            line = " " * (indent + 2) + piece
        else:
            line += piece if line.endswith("[") else " " + piece
    return lines + [line]


def render_field(shape, field):
    kind, name = field[0], field[1]
    if kind == "tag":
        _, _, offset, value = field
        return ["  %s := %s" % (name, shape.constant((INPUT, offset), value))]
    if kind == "run":
        _, _, count, (column, start), (source, origin) = field
        terms = [shape.copy((column, start + k), (source, origin + k)) for k in range(count)]
        return ["  %s := by" % name, "    intro k hk", "    interval_cases k"] + wrap(terms, 4)
    if kind == "grid":
        _, _, words, (column, start), (source, origin, stride) = field
        terms = [shape.copy((column, start + NIBBLES * i + t), (source, origin + stride * i + t))
                 for i in range(words) for t in range(NIBBLES)]
        return ["  %s := by" % name, "    intro i hi t ht",
                "    interval_cases i <;> interval_cases t"] + wrap(terms, 4)
    _, _, words, nibble, accumulator, first, stride, origin, spread = field
    lines = ["  %s := by" % name, "    intro i hi", "    interval_cases i"]
    for i in range(words):
        row, low = first + stride * i, origin + spread * i
        lines += [
            "    · refine pack_word (p := fun t => r.advice %d (%d + (t : ℤ)))" % (accumulator, row),
            "        (x := fun t => r.advice %d (%d + (t : ℤ)))" % (nibble, row),
            "        (e := fun t => r.advice %d (%d + (t : ℤ)))" % (nibble, low),
            "        (%s) ?_ ?_" % shape.constant((accumulator, row), 0),
            "      · intro t ht",
            "        interval_cases t",
        ]
        lines += wrap([shape.gate(row + t) for t in range(NIBBLES)], 8)
        lines += ["      · intro t ht", "        interval_cases t"]
        lines += wrap([shape.copy((nibble, row + t), (nibble, low + NIBBLES - 1 - t))
                       for t in range(NIBBLES)], 8)
    return lines


HEADER = """-- Generated by `scripts/proofgen/blake2b_gen.py`. Do not edit.
module

import Mathlib.Tactic.IntervalCases
public import Orchard.Proofs.Sound.{circuit}.Blake2b

/-!
# The wiring of the BLAKE2b regions in the `{circuit}` circuit

`Shape.«S».wiring`, for each shape `S` of a region that hashes with BLAKE2b: the
structure of `Orchard/Proofs/Sound/{circuit}/Blake2b.lean` for the kind of the region,
from the copies, the fixed cells, and the gates of the shape.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta
"""


def render(circuit):
    with open(os.path.join(LEAN, "Orchard", "Circuit", circuit + ".lean")) as source:
        text = source.read()
    out = [HEADER.replace("{circuit}", circuit)]
    for name, (structure, arguments, fields) in SHAPES.items():
        shape = Shape(text, name)
        applied = " ".join([structure, "r"] + [str(argument) for argument in arguments])
        out += [
            "set_option maxRecDepth 4000 in",
            "/-- The wiring of a region of the shape `%s`. -/" % name,
            "theorem Shape.«%s».wiring {r : Region Fp}" % name,
            "    (h : Shape.«%s» r) : %s where" % (name, applied),
        ]
        for field in fields:
            out += render_field(shape, field)
        out.append("")
    out.append("end Orchard.Circuit.%s" % circuit)
    return "\n".join(out) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true")
    parser.add_argument("circuit", nargs="?", default="IronwoodRecovery")
    arguments = parser.parse_args()
    path = os.path.join(LEAN, "Orchard", "Proofs", "Sound", arguments.circuit, "Blake2b",
                        "Regions.lean")
    try:
        text = render(arguments.circuit)
    except Unexpected as error:
        print("blake2b_gen.py: %s" % error, file=sys.stderr)
        return 2
    if arguments.check:
        current = None
        if os.path.exists(path):
            with open(path) as existing:
                current = existing.read()
        if current != text:
            print("blake2b_gen.py: %s is not what the transcription renders to" % path,
                  file=sys.stderr)
            return 1
        return 0
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as target:
        target.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
