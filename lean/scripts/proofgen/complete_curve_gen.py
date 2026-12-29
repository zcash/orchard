#!/usr/bin/env python3
"""Generate the regions of the instructions of the complete-curve chip for the soundness
proofs.

Usage, from any directory:

    python3 lean/scripts/proofgen/complete_curve_gen.py [--check] [<Circuit>]

where `<Circuit>` is `IronwoodRecovery` (the default). It reads
`Orchard/Circuit/<Circuit>/Arithmetic.lean` and writes six modules:

- `Orchard/Proofs/<Circuit>/WindowTables.lean`: for every component
  `ecc.complete_curve.multiply`, `table`, the numbers that its window regions fix, one
  row of 32 for each window: for each mask of the four scalar bits in turn, the
  coefficient of the `x`-coordinate and then that of the `y`-coordinate.
- `Orchard/Proofs/<Circuit>/WindowCerts.lean`: for every such component, `cert`, the
  certificate of its table (`Halo2.Gadgets.Ecc.CompleteCurve.Multiply.Cert`), and
  `windowTable`, that the table is the window table of its fixed base, which the Lean
  kernel evaluates from the certificate.
- `Orchard/Proofs/<Circuit>/CompleteCurveRegions.lean`: for every component
  `ecc.complete_curve.multiply`, `win` and `add`, its window regions and the regions of
  its incomplete additions by number; and for every component
  `ecc.complete_curve.sinsemilla_hash`, `sym`, its symbol regions by number.
- `Orchard/Proofs/Sound/<Circuit>/CompleteCurve/Regions.lean`, which imports the
  hand-written `Orchard/Proofs/Sound/<Circuit>/CompleteCurve.lean`: for every shape of a
  window region, `region`, that it is a window of its table; and for every component,
  `regions`, that its regions by number are the regions of a call of `multiply`, and
  `contract`, the contract of the instruction.
- `Orchard/Proofs/Sound/<Circuit>/CompleteCurve/SinsemillaRegions.lean`, which imports
  the module above and the hand-written
  `Orchard/Proofs/Sound/<Circuit>/CompleteCurve/Sinsemilla.lean`: for every component
  `ecc.complete_curve.sinsemilla_hash`, `regions`, that its symbol regions and its
  additions region are the regions of a call of `sinsemilla_hash`, and `contract`; and
  for every component `ecc.complete_curve.blind` and
  `ecc.complete_curve.sinsemilla_commit`, `contract`.
- `Orchard/Proofs/Complete/<Circuit>/CompleteCurve/Regions.lean`, which imports the
  hand-written `Orchard/Proofs/Complete/<Circuit>/CompleteCurve.lean`: for every
  component of the four instructions, `cells`, its cells from the cells of the
  instruction, `cells_constraints`, that they satisfy the constraints of the component
  when those satisfy the constraints of the instruction, and `complete`, that every
  honest input has cells that satisfy the component and hold the input and the output.

The modules are generated because they spell what only the transcription knows: the
numbers that each window region fixes, and the names of the regions of each call and of
the copies between them.

Each table is certified for one of the fixed bases of `src/constants/fixed_bases`: the
one whose generator is the difference of the first two entries of the first window. The
script does not decide whether the table is the window table of that base: a module of
certificates for a table that is not does not build. Where the initial point of a hash
is one of the constants of `src/constants/sinsemilla.rs`, the documentation of its
contract names the constant.

With `--check`, nothing is written: the exit code is 1 if a file is not what the
transcription renders to. The exit code is 2 if the transcription is not of the form
that this script expects.
"""
import argparse
import os
import re
import sys

sys.dont_write_bytecode = True  # Leave no `__pycache__` next to the scripts.
from cert import multiply_cert, render_multiply_cert  # noqa: E402
from reduction_gen import LEAN, Transcription, TranscriptionError, expect, wrap  # noqa: E402

COMPONENT = "ecc.complete_curve.multiply"
WINDOW = "select fixed-base window"
ADDITION = "incomplete fixed-base addition"
LAST = "complete scalar addition"
WINDOWS = 64
MASKS = 16
# The columns of a window region (see `Orchard/Proofs/Sound/<Circuit>/CompleteCurve.lean`).
BIT_COLUMN, COEFFICIENT_COLUMN, POINT_COLUMNS = 5, 13, (1, 2)

P = 0x40000000000000000000000000000000224698fc094cf91b992d30ed00000001
# The fixed bases, by the file of `src/constants/fixed_bases` that holds each, with the
# name of each in the documentation.
BASES = {
    "spend_auth_g": "the spend authorization base `𝒢^Orchard`",
    "commit_ivk_r": "the randomness base of `Commit^ivk`",
    "note_commit_r": "the randomness base of `NoteCommit^Orchard`",
    "nullifier_k": "the nullifier base `𝒦^Orchard`",
    "value_commit_r": "the randomness base of `ValueCommit^Orchard`",
    "value_commit_v": "the value base of `ValueCommit^Orchard`",
}


def add(a, b):
    """The sum of two points of Pallas, each a pair of coordinates or `None`."""
    if a is None:
        return b
    if b is None:
        return a
    if a[0] == b[0]:
        if (a[1] + b[1]) % P == 0:
            return None
        slope = 3 * a[0] * a[0] * pow(2 * a[1], -1, P) % P
    else:
        slope = (a[1] - b[1]) * pow(a[0] - b[0], -1, P) % P
    x = (slope * slope - a[0] - b[0]) % P
    return (x, (slope * (a[0] - x) - a[1]) % P)


def negate(a):
    return None if a is None else (a[0], -a[1] % P)


def byte_pairs(path, pattern):
    """The pairs of field elements that a Rust file holds as pairs of byte arrays, by the
    name that `pattern` captures."""
    with open(path, encoding="utf-8") as source:
        text = source.read()
    found = {}
    for constant in re.finditer(
            r"pub const %s: \(\[u8; 32\], \[u8; 32\]\) = \((.*?)\);" % pattern, text, re.S):
        numbers = [int(n) for n in re.findall(r"\d+", constant.group(2))]
        expect(len(numbers) == 64, "%s is not two field elements" % constant.group(1))
        x = int.from_bytes(bytes(numbers[:32]), "little")
        y = int.from_bytes(bytes(numbers[32:]), "little")
        expect((y * y - x ** 3 - 5) % P == 0, "%s is not a point" % constant.group(1))
        found[constant.group(1)] = (x, y)
    return found


def bases():
    """The coordinates of each fixed base, by name."""
    directory = os.path.join(os.path.dirname(LEAN), "src", "constants", "fixed_bases")
    found = {}
    for name in BASES:
        constant = byte_pairs(os.path.join(directory, name + ".rs"), "(GENERATOR)")
        expect(len(constant) == 1, "no generator in %s.rs" % name)
        found[name] = constant["GENERATOR"]
    return found


def initial_points():
    """The coordinates of each initial point of Sinsemilla, by the name of its constant."""
    return byte_pairs(os.path.join(os.path.dirname(LEAN), "src", "constants", "sinsemilla.rs"),
                      r"(Q_\w+)")


def entry(row, digit):
    """The point at a digit of a window, from the coefficients of the window."""
    x = sum(row[2 * mask] for mask in range(MASKS) if mask & ~digit == 0) % P
    y = sum(row[2 * mask + 1] for mask in range(MASKS) if mask & ~digit == 0) % P
    return None if (x, y) == (0, 0) else (x, y)


def base_of(table, points):
    """The name of the fixed base that a table is of: the entry of the digit 1 of window
    0 less that of the digit 0."""
    generator = add(entry(table[0], 1), negate(entry(table[0], 0)))
    found = [name for name, point in points.items() if point == generator]
    expect(len(found) == 1, "a window table is of no fixed base")
    return found[0]


def number(name):
    """The number that ends the name of a shape or of a cell, with 0 for none."""
    found = re.search(r" #(\d+)»$", name)
    return int(found.group(1)) if found else 0


def numbered(stem, index):
    return "«%s»" % stem if index == 0 else "«%s #%d»" % (stem, index)


def read_shape(t, shape):
    """The 32 numbers that a window shape fixes, and the positions of its scalar bits
    that it fixes to zero."""
    cells = t.cells.get(shape, {})
    for index in range(2 * MASKS):
        expect(cells.get(numbered("fixed-base window coefficient", index))
               == ("fixed", COEFFICIENT_COLUMN + index, 0),
               "shape %s does not hold coefficient %d where expected" % (shape, index))
    expect(cells.get("«selected x»") == ("advice", POINT_COLUMNS[0], 0)
           and cells.get("«selected y»") == ("advice", POINT_COLUMNS[1], 0),
           "shape %s does not hold its point where expected" % shape)
    row, padding = [None] * (2 * MASKS), {}
    for field, kind in t.fields("Shape." + shape):
        fixed = re.fullmatch(r"Cell\.%s\.(«[^»]*») r = (\d+)" % re.escape(shape), kind)
        if fixed is None:
            expect(field == "«select a fixed-base window @ 0»",
                   "shape %s has the field %s" % (shape, field))
            continue
        cell, value = fixed.group(1), int(fixed.group(2))
        if cell.startswith("«fixed-base window coefficient"):
            row[number(cell)] = value
        else:
            expect(cell.startswith("«padding scalar bit") and value == 0,
                   "shape %s fixes the cell %s" % (shape, cell))
            kind_, column, offset = cells[cell]
            expect(kind_ == "advice" and offset == 0 and 0 <= column - BIT_COLUMN < 4,
                   "shape %s pads a cell that is not a scalar bit" % shape)
            padding[column - BIT_COLUMN] = cell
    expect(all(value is not None for value in row), "shape %s does not fix 32 numbers" % shape)
    return row, padding


def read_component(t, component):
    """The shapes of the window regions of a component, with the number of its scalar
    bits and the fields that say that the bits past them are zero."""
    name = "Component.%s" % component
    fields = dict(t.fields(name + ".Constraints"))
    shapes = []
    for window in range(WINDOWS):
        region = "«%s #%d»" % (WINDOW, window)
        kind = fields.get(region, "")
        found = re.fullmatch(r"Shape\.(«%s(?: #\d+)?») c'\.%s" % (WINDOW, re.escape(region)),
                             kind)
        expect(found is not None, "%s has no window %d" % (name, window))
        shapes.append(found.group(1))
    expect("«%s #%d»" % (WINDOW, WINDOWS) not in fields, "%s has more windows" % name)
    for index in range(WINDOWS - 2):
        region = "«%s #%d»" % (ADDITION, index)
        expect(fields.get(region) == "Shape.«%s» c'.%s" % (ADDITION, region),
               "%s has no incomplete addition %d" % (name, index))
        cell = "Cell.«%s»." % ADDITION
        window = "«%s #%d»" % (WINDOW, index + 1)
        before = ("«%s #0»" % WINDOW if index == 0 else "«%s #%d»" % (ADDITION, index - 1))
        source = ("Cell.%s.«selected %%s» c'.%s" % (shapes[0], before) if index == 0
                  else "Cell.«%s».«%%s_r» c'.%s" % (ADDITION, before))
        for axis in "xy":
            expect(fields.get("«%s #%d / %s_p»" % (ADDITION, index, axis))
                   == "%s«%s_p» c'.%s = Cell.%s.«selected %s» c'.%s"
                   % (cell, axis, region, shapes[index + 1], axis, window),
                   "%s does not copy window %d into its addition" % (name, index + 1))
            expect(fields.get("«%s #%d / %s_q»" % (ADDITION, index, axis))
                   == "%s«%s_q» c'.%s = %s" % (cell, axis, region, source % axis),
                   "%s does not copy the accumulator into addition %d" % (name, index))
    expect(fields.get("«%s»" % LAST) == "Shape.«complete point addition» c'.«%s»" % LAST,
           "%s has no complete addition" % name)
    for axis in "xy":
        expect(fields.get("«%s / %s»" % (LAST, axis))
               == "Cell.«complete point addition».«%s» c'.«%s» = Cell.«%s».«%s_r» c'.«%s #%d»"
               % (axis, LAST, ADDITION, axis, ADDITION, WINDOWS - 3),
               "%s does not copy the accumulator into its complete addition" % name)
        expect(fields.get("«%s / %s #1»" % (LAST, axis))
               == "Cell.«complete point addition».«%s #1» c'.«%s» = "
                  "Cell.%s.«selected %s» c'.«%s #%d»"
               % (axis, LAST, shapes[-1], axis, WINDOW, WINDOWS - 1),
               "%s does not copy the last window into its complete addition" % name)
    return shapes


def components(t):
    return [name[len("Component."):-len(".Constraints")] for name in t.order
            if re.fullmatch(r"Component\.«%s(?: #\d+)?»\.Constraints" % re.escape(COMPONENT),
                            name)]


TABLES = """module

public import Mathlib.Data.Nat.Notation

/-!
# The window tables of the fixed-base multiplications of the `{circuit}` circuit

Generated by `scripts/proofgen/complete_curve_gen.py` from the transcription. Do not
edit it: run the script.

For every component `ecc.complete_curve.multiply`, `table` holds the numbers that its
window regions fix, one row of 32 for each of its 64 windows: for each mask of the four
scalar bits in turn, the coefficient of the `x`-coordinate and then that of the
`y`-coordinate of the polynomials that interpolate the points of the window. Each row
is a definition of its own, `table.row<w>`.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}

"""

CERTS = """module

public import Halo2.Gadgets.Ecc.CompleteCurve.Mul.Sound.Cert
public import Orchard.Proofs.Generators
public import Orchard.Proofs.{circuit}.WindowTables

/-!
# The certificates of the window tables of the `{circuit}` circuit

Generated by `scripts/proofgen/complete_curve_gen.py` from the transcription. Do not
edit it: run the script.

For every component `ecc.complete_curve.multiply`, `cert` is what
`Halo2.Gadgets.Ecc.CompleteCurve.Multiply.Cert.check` needs to decide that `table` is
the window table of its fixed base, given by the coordinates that
`Orchard/Proofs/Generators` has for it. The kernel evaluates the check, and
`windowTable` is what it proves, of the point of `Orchard.Proofs.generators`.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2.Gadgets.Ecc.CompleteCurve
open Arithmetic

"""

NUMBERED = """module

public import Halo2.Gadgets.Pasta.Curve
public import Orchard.Circuit.{circuit}.Arithmetic

/-!
# The regions of the complete-curve chip of the `{circuit}` circuit, by number

Generated by `scripts/proofgen/complete_curve_gen.py` from the transcription. Do not
edit it: run the script.

- `Component.«C».win` and `Component.«C».add`, for each component `C` of `multiply`: its
  window regions and the regions of its incomplete additions, by number.
- `Component.«C».sym`, for each component `C` of `sinsemilla_hash`: its symbol regions,
  by number.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets.Pasta
open Arithmetic

"""

REGIONS = """module

public import Orchard.Proofs.Sound.{circuit}.CompleteCurve
public import Orchard.Proofs.{circuit}.CompleteCurveRegions
public import Orchard.Proofs.{circuit}.WindowTables

/-!
# The regions of the fixed-base multiplications of the `{circuit}` circuit

Generated by `scripts/proofgen/complete_curve_gen.py` from the transcription. Do not
edit it: run the script.

- `Shape.«S».region`, for each shape `S` of a window region: the region is a window of
  the table of its component.
- `Component.«C».Constraints.regions`, for each component `C` of `multiply`: its
  window regions and the regions of its incomplete additions, by number
  (`Orchard/Proofs/{circuit}/CompleteCurveRegions.lean`), are the regions of a call of
  `multiply`.
- `Component.«C».Constraints.contract`: the contract of the instruction for a
  generator, over the scalar bit cells of the window regions and the sum cells of the
  last addition, given that the table holds the multiples of the generator.

Each is stated of a shape or a component, so it applies wherever the circuit holds one.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve
open Arithmetic

/-- `window_region h` proves `WindowRegion t w r` from `h`, a shape of the window region
`r` whose fixed cells are the numbers of row `w` of `t`, by reading each field of the
shape by its name. -/
local macro "window_region " h:ident : tactic =>
  `(tactic| (
    refine ⟨fun mask hm => ?_, ($h).«select a fixed-base window @ 0»⟩
    obtain _ | mask := mask
    · exact Prod.ext ($h).«fixed-base window coefficient» ($h).«fixed-base window coefficient #1»
    · have hm' : mask < 15 := by omega
      interval_cases mask
      each_field x := $h "fixed-base window coefficient #" 2 by 2 "",
          y := $h "fixed-base window coefficient #" 3 by 2 "" =>
        exact Prod.ext x y))

"""


SINSEMILLA = """module

public import Orchard.Proofs.Sound.{circuit}.CompleteCurve.Regions
public import Orchard.Proofs.Sound.{circuit}.CompleteCurve.Sinsemilla

/-!
# The regions of the Sinsemilla instructions of the `{circuit}` circuit

Generated by `scripts/proofgen/complete_curve_gen.py` from the transcription. Do not
edit it: run the script.

- `Component.«C».Constraints.regions`, for each component `C` of `sinsemilla_hash`: its
  symbol regions, by number (`Orchard/Proofs/{circuit}/CompleteCurveRegions.lean`), and
  its additions region are the regions of a call of `sinsemilla_hash`.
- `Component.«C».Constraints.contract`, for each component `C` of `sinsemilla_hash`,
  `blind`, and `sinsemilla_commit`: the contract of the instruction, given what the
  tables hold: that the table of generators holds the generators, that the initial
  point has the coordinates that the circuit fixes, and that the window table holds the
  multiples of the randomness base.

Each is stated of a component, so it applies wherever the circuit holds one.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve
open Arithmetic

"""

HASH = "ecc.complete_curve.sinsemilla_hash"
BLIND = "ecc.complete_curve.blind"
COMMIT = "ecc.complete_curve.sinsemilla_commit"
SYMBOL = "Sinsemilla symbol"
ADDITIONS = "Sinsemilla additions"
SYMBOL_BITS = 10


def components_of(t, stem):
    return [name[len("Component."):-len(".Constraints")] for name in t.order
            if re.fullmatch(r"Component\.«%s(?: #\d+)?»\.Constraints" % re.escape(stem), name)]


def takes_instances(path, component):
    """Whether the constraints of a component take the instance columns."""
    header = "structure Component.%s.Constraints " % component
    with open(path, encoding="utf-8") as lines:
        for line in lines:
            if line.startswith(header):
                return "(instances : " in line
    raise TranscriptionError("no structure Component.%s.Constraints" % component)


def read_hash(t, component):
    """What the regions of a component of `sinsemilla_hash` are: the shape and the
    coordinates of its initial point, the shape of its additions, the number of its
    symbols, and the padding fields of its last symbol, by position."""
    name = "Component.%s" % component
    fields = dict(t.fields(name + ".Constraints"))
    q = re.fullmatch(r"Shape\.(«Sinsemilla Q(?: #\d+)?») c'\.«Sinsemilla Q»",
                     fields.get("«Sinsemilla Q»", ""))
    expect(q is not None, "%s has no initial point" % name)
    q_shape = q.group(1)
    expect(t.cells.get(q_shape) == {"«x»": ("advice", 0, 0), "«y»": ("advice", 1, 0)},
           "shape %s does not hold a point where expected" % q_shape)
    q_fields = dict(t.fields("Shape." + q_shape))
    point = []
    for axis in "xy":
        fixed = re.fullmatch(r"Cell\.%s\.«%s» r = (\d+)" % (re.escape(q_shape), axis),
                             q_fields.get("«%s»" % axis, ""))
        expect(fixed is not None, "shape %s does not fix its point" % q_shape)
        point.append(int(fixed.group(1)))
    a = re.fullmatch(r"Shape\.(«%s(?: #\d+)?») c'\.«%s»" % (ADDITIONS, ADDITIONS),
                     fields.get("«%s»" % ADDITIONS, ""))
    expect(a is not None, "%s has no additions" % name)
    add_shape = a.group(1)
    symbols = []
    while True:
        region = "«%s #%d»" % (SYMBOL, len(symbols))
        found = re.fullmatch(r"Shape\.(«%s(?: #\d+)?») c'\.%s" % (SYMBOL, re.escape(region)),
                             fields.get(region, ""))
        if found is None:
            break
        symbols.append(found.group(1))
    count = len(symbols)
    expect(count > 0, "%s has no symbols" % name)
    padding = {}
    for index, shape in enumerate(symbols):
        cells = t.cells.get(shape, {})
        for position in range(SYMBOL_BITS):
            expect(("advice", position, 0) in cells.values(),
                   "shape %s does not hold bit %d where expected" % (shape, position))
        expect(cells.get("«symbol»") == ("advice", 0, 1)
               and cells.get("«generator x»") == ("advice", 1, 1)
               and cells.get("«generator y»") == ("advice", 2, 1),
               "shape %s does not hold its generator where expected" % shape)
        shape_fields = dict(t.fields("Shape." + shape))
        expect(shape_fields.get("«pack Sinsemilla symbol @ 0»")
               == "Gate.«pack Sinsemilla symbol» r 0"
               and shape_fields.get("«lookup9 @ 1»") == "Lookup.lookup9 r 1 (enabled [46])",
               "shape %s does not pack and look up its symbol" % shape)
        for field, kind in shape_fields.items():
            fixed = re.fullmatch(r"Cell\.%s\.(«[^»]*») r = 0" % re.escape(shape), kind)
            if fixed is None:
                expect(" @ " in field, "shape %s has the field %s" % (shape, field))
                continue
            at = cells[fixed.group(1)]
            expect(index == count - 1 and at[0] == "advice" and at[2] == 0
                   and at[1] < SYMBOL_BITS, "shape %s fixes the cell %s" % (shape, field))
            padding[at[1]] = field
    bits = SYMBOL_BITS * count - len(padding)
    expect(sorted(padding) == list(range(SYMBOL_BITS - len(padding), SYMBOL_BITS))
           and len(padding) < SYMBOL_BITS, "%s pads bits that are not its last" % name)
    # The additions region and the copies into it.
    cell = "Cell.%s." % add_shape
    cells = t.cells.get(add_shape, {})
    add_fields = dict(t.fields("Shape." + add_shape))

    def at(what, kind, column, row):
        expect(cells.get(what) == (kind, column, row),
               "shape %s does not hold %s where expected" % (add_shape, what))

    def held(field, kind):
        expect(fields.get(field) == kind, "%s does not have the copy %s" % (name, field))

    at("«initial product»", "advice", 5, 0)
    at("«inverse of the product»", "advice", 6, 2 * count)
    expect(add_fields.get("«initial product»") == cell + "«initial product» r = 1",
           "shape %s does not start its product at one" % add_shape)
    expect(add_fields.get("«Sinsemilla differences are nonzero @ %d»" % (2 * count))
           == "Gate.«Sinsemilla differences are nonzero» r %d" % (2 * count),
           "shape %s does not invert its product" % add_shape)
    for row in range(2 * count):
        for axis, column in (("x", 0), ("y", 1)):
            at(numbered(axis + "_p", row), "advice", column, row)
            at(numbered(axis + "_q", row), "advice", column + 2, row)
            at(numbered(axis + "_r", row), "advice", column + 2, row + 1)
        expect(add_fields.get("«incomplete addition @ %d»" % row)
               == "Gate.«incomplete addition» r %d" % row,
               "shape %s has no addition at row %d" % (add_shape, row))
        if row % 2 == 0:
            expect(add_fields.get("«Sinsemilla addend differences @ %d»" % row)
                   == "Gate.«Sinsemilla addend differences» r %d" % row,
                   "shape %s has no difference at row %d" % (add_shape, row))
    region = "c'.«%s»" % ADDITIONS
    q_cell = "Cell.%s.«%%s» c'.«Sinsemilla Q»" % q_shape
    for axis in "xy":
        held("«%s / %s_q»" % (ADDITIONS, axis), "%s«%s_q» %s = %s"
             % (cell, axis, region, q_cell % axis))
        held("«%s / %s_p #1»" % (ADDITIONS, axis), "%s«%s_p #1» %s = %s"
             % (cell, axis, region, q_cell % axis))
        for index, shape in enumerate(symbols):
            operand = numbered(axis + "_p", 2 * index)
            held("«%s / %s»" % (ADDITIONS, operand[1:-1]),
                 "%s%s %s = Cell.%s.«generator %s» c'.«%s #%d»"
                 % (cell, operand, region, shape, axis, SYMBOL, index))
            if index > 0:
                operand = "«%s_p #%d»" % (axis, 2 * index + 1)
                expect(add_fields.get(operand) == "%s%s r = %s«%s_r #%d» r"
                       % (cell, operand, cell, axis, 2 * index - 1),
                       "shape %s does not copy its accumulator at row %d"
                       % (add_shape, 2 * index + 1))
    return q_shape, tuple(point), add_shape, count, bits, padding


def render_sinsemilla(t, path, multiplies):
    """The module of the Sinsemilla instructions. `multiplies` is the number of scalar
    bits of each component of `multiply`."""
    out, numbered, hashes, blinds = [], [], {}, {}
    constants = initial_points()
    for component in components_of(t, HASH):
        q_shape, point, add_shape, count, bits, padding = read_hash(t, component)
        named = [found for found, value in constants.items() if value == point]
        expect(len(named) <= 1, "two constants are the initial point of %s" % component)
        name = "Component.%s" % component
        hashes[component] = (bits, add_shape, count, point, q_shape, padding)
        q_cells = "(Cell.%s.«x» n.«Sinsemilla Q», Cell.%s.«y» n.«Sinsemilla Q»)" % (
            q_shape, q_shape)
        result = "(Cell.%s.«x_r #%d» n.«%s», Cell.%s.«y_r #%d» n.«%s»)" % (
            add_shape, 2 * count - 1, ADDITIONS, add_shape, 2 * count - 1, ADDITIONS)
        numbered.append("/-- The symbol regions of `%s`, by number. -/" % name)
        numbered.append("def Arithmetic.%s.sym (n : %s.Cells Fp) (i : ℕ) : Region Fp :=" % (name, name))
        names = ["n.«%s #%d»" % (SYMBOL, i) for i in range(count)]
        for start in range(0, count, 3):
            numbered.append(("  [" if start == 0 else "    ")
                            + ", ".join(names[start:start + 3])
                            + ("," if start + 3 < count else "].getD i"))
        numbered.append("    n.«%s #0»" % SYMBOL)
        numbered.append("")
        out.append("/-- The regions of `%s` are those of a call of `sinsemilla_hash` over %d "
                   "symbols. -/" % (name, count))
        out.append("theorem Arithmetic.%s.Constraints.regions {n : %s.Cells Fp}" % (name, name))
        out.append("    (h : %s.Constraints n) :" % name)
        out.append("    HashRegions %d" % count)
        out.append("      %s" % q_cells)
        out.append("      (%s.sym n) n.«%s» := by" % (name, ADDITIONS))
        out.append("  have a := h.«%s»" % ADDITIONS)
        out.append("  refine ⟨?_, ?_, a.«initial product», ?_, ?_, ?_,")
        out.append("    a.«Sinsemilla differences are nonzero @ %d», ?_," % (2 * count))
        out.append("    ⟨h.«%s / x_q», h.«%s / y_q»⟩," % (ADDITIONS, ADDITIONS))
        out.append("    ⟨h.«%s / x_p #1», h.«%s / y_p #1»⟩, ?_⟩" % (ADDITIONS, ADDITIONS))
        for run in ('s := h "%s #" 0 "" => exact s.«pack Sinsemilla symbol @ 0»' % SYMBOL,
                    's := h "%s #" 0 "" => exact s.«lookup9 @ 1»' % SYMBOL,
                    'g := a "incomplete addition @ " 0 by 2 "" => exact g',
                    'g := a "incomplete addition @ " 1 by 2 "" => exact g',
                    'g := a "Sinsemilla addend differences @ " 0 by 2 "" => exact g'):
            out.append("  · intro i hi")
            out.append("    interval_cases i")
            out.append("    each_field %s" % run)
        out.append("  · intro i hi")
        out.append("    obtain _ | i := i")
        out.append("    · exact ⟨h.«%s / x_p», h.«%s / y_p»⟩" % (ADDITIONS, ADDITIONS))
        out.append("    · have hi' : i < %d := by omega" % (count - 1))
        out.append("      interval_cases i")
        out.append('      each_field x := h "%s / x_p #" 2 by 2 "",' % ADDITIONS)
        out.append('          y := h "%s / y_p #" 2 by 2 "" =>' % ADDITIONS)
        out.append("        exact ⟨x, y⟩")
        out.append("  · intro i hi")
        out.append("    have hi' : i < %d := by omega" % (count - 1))
        out.append("    interval_cases i")
        out.append('    each_field x := a "x_p #" 3 by 2 "", y := a "y_p #" 3 by 2 "" =>')
        out.append("      exact ⟨x, y⟩")
        out.append("")
        constant = (", which is `%s` of `src/constants/sinsemilla.rs`" % named[0]
                    if named else "")
        out.append("/-- `%s` provides the contract of `sinsemilla_hash` for the generators "
                   "`S` and an initial point `Q`, over the %d message bit cells of its symbol "
                   "regions and the cells of its last accumulator, given that the table of "
                   "generators holds `S`, and that `Q` has the coordinates that the circuit "
                   "fixes%s. -/" % (name, bits, constant))
        out.append("theorem Arithmetic.%s.Constraints.contract {n : %s.Cells Fp}" % (name, name))
        out.append("    {S : ℕ → Point} {Q : Point}")
        out.append("    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)")
        out.append("    (hq : ((%d : Fp)," % point[0])
        out.append("      (%d : Fp)) = coords Q)" % point[1])
        out.append("    (h : %s.Constraints n) :" % name)
        out.append("    SinsemillaHash.Contract %d S Q" % bits)
        out.append("      (fun i => (%s.sym n (i / 10)).advice (i %% 10) 0)" % name)
        out.append("      %s := by" % result)
        out.append("  have e : %s" % q_cells)
        out.append("      = coords Q :=")
        out.append("    (Prod.ext h.«Sinsemilla Q».«x» h.«Sinsemilla Q».«y»).trans hq")
        out.append("  refine h.regions.contract tbl hQ e (by norm_num) fun i hi j hj hn => ?_")
        if not padding:
            out.append("  omega")
        else:
            out.append("  obtain rfl : i = %d := by omega" % (count - 1))
            out.append("  have hj' : %d ≤ j := by omega" % min(padding))
            out.append("  interval_cases j")
            for position in sorted(padding):
                out.append("  · exact h.«%s #%d».%s" % (SYMBOL, count - 1, padding[position]))
        out.append("")
    region = "n.«blind Sinsemilla commitment»"
    add = "Cell.«complete point addition»."
    for component in components_of(t, BLIND):
        name = "Component.%s" % component
        fields = dict(t.fields(name + ".Constraints"))
        instances = takes_instances(path, component)
        child = re.fullmatch(r"Component\.(«%s(?: #\d+)?»)\.Constraints c'\.«Sinsemilla blinding»"
                             % re.escape(COMPONENT), fields.get("«Sinsemilla blinding»", ""))
        expect(child is not None and child.group(1) in multiplies,
               "%s has no multiplication" % name)
        multiply = "Component.%s" % child.group(1)
        expect(fields.get("«blind Sinsemilla commitment»")
               == "Shape.«complete point addition» c'.«blind Sinsemilla commitment»",
               "%s has no addition" % name)
        for axis in "xy":
            expect(fields.get("«blind Sinsemilla commitment / %s #1»" % axis)
                   == "%s«%s #1» c'.«blind Sinsemilla commitment» = %s«sum %s» "
                      "c'.«Sinsemilla blinding».«%s»" % (add, axis, add, axis, LAST),
                   "%s does not copy its multiple into its addition" % name)
        bits = multiplies[child.group(1)]
        instance = None
        for field, kind in fields.items():
            if field.endswith("»") and " / " in field and "instances" in kind:
                found = re.fullmatch(r"%s«sum x» c'\.«blind Sinsemilla commitment» = "
                                     r"instances (\d+) (\d+)" % re.escape(add), kind)
                expect(found is not None and instance is None,
                       "%s binds an instance unexpectedly" % name)
                instance = (int(found.group(1)), int(found.group(2)))
        blinds[component] = (bits, multiply, instances, instance)
        out.append("/-- `%s` provides the contract of `blind` for a randomness base `R`, over "
                   "the hash cells and the sum cells of its addition and the %d scalar bit "
                   "cells of its multiplication, given that the window table holds the "
                   "multiples of `R`. -/" % (name, bits))
        out.append("theorem Arithmetic.%s.Constraints.contract {n : %s.Cells Fp}" % (name, name))
        if instances:
            out.append("    {instances : ℕ → ℕ → Fp}")
        out.append("    {R : Point} (hR : R ≠ 0) (order : q • R = 0)")
        out.append("    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff %s.table))"
                   % multiply)
        out.append("    (h : %s.Constraints n%s) :" % (name, " instances" if instances else ""))
        out.append("    Blind.Contract %d R" % bits)
        out.append("      (%s«x» %s, %s«y» %s)" % (add, region, add, region))
        out.append("      (fun i => CompleteCurveChip.bits")
        out.append("        (%s.win n.«Sinsemilla blinding» (i / 4)) (i %% 4))" % multiply)
        out.append("      (%s«sum x» %s, %s«sum y» %s) :=" % (add, region, add, region))
        out.append("  blind_contract (h.«Sinsemilla blinding».contract hR order table)")
        out.append("    h.«blind Sinsemilla commitment» h.«blind Sinsemilla commitment / x #1»")
        out.append("    h.«blind Sinsemilla commitment / y #1»")
        out.append("")
    region = "n.«%s».«blind Sinsemilla commitment»" % BLIND
    for component in components_of(t, COMMIT):
        name = "Component.%s" % component
        fields = dict(t.fields(name + ".Constraints"))
        instances = takes_instances(path, component)
        hashed = re.fullmatch(r"Component\.(«%s(?: #\d+)?»)\.Constraints c'\.«Sinsemilla hash»"
                              % re.escape(HASH), fields.get("«Sinsemilla hash»", ""))
        blinded = re.fullmatch(r"Component\.(«%s(?: #\d+)?»)\.Constraints c'\.«%s»( instances)?"
                               % (re.escape(BLIND), re.escape(BLIND)),
                               fields.get("«%s»" % BLIND, ""))
        expect(hashed is not None and hashed.group(1) in hashes, "%s has no hash" % name)
        expect(blinded is not None and blinded.group(1) in blinds, "%s has no blind" % name)
        bits, add_shape, count, point, _, _ = hashes[hashed.group(1)]
        rbits, multiply, blind_instances, _ = blinds[blinded.group(1)]
        expect(blind_instances == (blinded.group(2) is not None) and (instances or not
               blind_instances), "%s passes the instance columns unexpectedly" % name)
        for axis in "xy":
            expect(fields.get("«%s / blind Sinsemilla commitment / %s»" % (BLIND, axis))
                   == "%s«%s» c'.«%s».«blind Sinsemilla commitment» = Cell.%s.«%s_r #%d» "
                      "c'.«Sinsemilla hash».«%s»"
                   % (add, axis, BLIND, add_shape, axis, 2 * count - 1, ADDITIONS),
                   "%s does not copy its hash into its blind" % name)
        hash_name = "Component.%s" % hashed.group(1)
        out.append("/-- `%s` provides the contract of `sinsemilla_commit` for the generators "
                   "`S`, an initial point `Q`, and a randomness base `R`, over the %d message "
                   "bit cells of its hash, the %d scalar bit cells of its multiplication, and "
                   "the sum cells of its addition, given what the tables hold. -/"
                   % (name, bits, rbits))
        out.append("theorem Arithmetic.%s.Constraints.contract {n : %s.Cells Fp}" % (name, name))
        if instances:
            out.append("    {instances : ℕ → ℕ → Fp}")
        out.append("    {S : ℕ → Point} {Q R : Point}")
        out.append("    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)")
        out.append("    (hq : ((%d : Fp)," % point[0])
        out.append("      (%d : Fp)) = coords Q)" % point[1])
        out.append("    (hR : R ≠ 0) (order : q • R = 0)")
        out.append("    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff %s.table))"
                   % multiply)
        out.append("    (h : %s.Constraints n%s) :" % (name, " instances" if instances else ""))
        out.append("    SinsemillaCommit.Contract %d %d S Q R" % (bits, rbits))
        out.append("      (fun i => (%s.sym n.«Sinsemilla hash» (i / 10)).advice (i %% 10) 0)"
                   % hash_name)
        out.append("      (fun i => CompleteCurveChip.bits")
        out.append("        (%s.win n.«%s».«Sinsemilla blinding» (i / 4)) (i %% 4))"
                   % (multiply, BLIND))
        out.append("      (%s«sum x» %s," % (add, region))
        out.append("        %s«sum y» %s) := by" % (add, region))
        out.append("  have hh := h.«Sinsemilla hash».contract tbl hQ hq")
        out.append("  have hb := h.«%s».contract hR order table" % BLIND)
        out.append("  rw [h.«%s / blind Sinsemilla commitment / x»," % BLIND)
        out.append("    h.«%s / blind Sinsemilla commitment / y»] at hb" % BLIND)
        out.append("  exact SinsemillaCommit.sound hh hb")
        out.append("")
    return "\n".join(piece for line in out for piece in wrap(line)), numbered, hashes, blinds


COMPLETE = """module

public import Orchard.Proofs.Complete.{circuit}.CompleteCurve
public import Orchard.Proofs.{circuit}.CompleteCurveRegions
public import Orchard.Proofs.{circuit}.WindowTables

/-!
# The components of the complete-curve chip of the `{circuit}` circuit are satisfiable

Generated by `scripts/proofgen/complete_curve_gen.py` from the transcription. Do not
edit it: run the script.

For each component `C` of `multiply`, `sinsemilla_hash`, `blind`, and
`sinsemilla_commit`:

- `Component.«C».cells`: its cells, from the cells of the instruction of
  `Halo2.Gadgets.Ecc.CompleteCurve`;
- `Component.«C».cells_constraints`: they satisfy the constraints of the component,
  when those satisfy the constraints of the instruction; and
- `Component.«C».complete`: every honest input has cells that satisfy the constraints
  of the component and hold the input and the output, given what the tables hold.

A component whose result is an instance takes the equality of the two as a hypothesis.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities.Reduction
open CompleteCurveChip
open Arithmetic

"""

FP = "(((b i).toNat : ℕ) : Fp)"
MFP = "(((M.getD i false).toNat : ℕ) : Fp)"
SUM = "Cell.«complete point addition».«sum %s» %s"


def render_complete(t, path, tables, hashes, blinds):
    """The module of the converses. `tables` is, for each component of `multiply`, the
    number of its scalar bits and whether its last bit cell is padding; `hashes` and
    `blinds` are what `render_sinsemilla` read of each component."""
    out = []
    for component, (bits, padded) in tables.items():
        name = "Component.%s" % component
        last = "n.«%s»" % LAST
        out.append("/-- The cells of `%s`, from the cells of `multiply`. -/" % name)
        out.append("def Arithmetic.%s.cells (k : ℕ → ℕ → Fp) (pt acc : ℕ → Fp × Fp)" % name)
        out.append("    (ind : ℕ → Fp × Fp × Fp) : %s.Cells Fp where" % name)
        for w in range(WINDOWS):
            out.append("  «%s #%d» := windowRegion %s.table %d (k %d) (pt %d)"
                       % (WINDOW, w, name, w, w, w))
        out.append("  «%s #0» := additionRegion (pt 1) (pt 0) (acc 1) (ind 0)" % ADDITION)
        for i in range(1, WINDOWS - 2):
            out.append("  «%s #%d» := additionRegion (pt %d) (acc %d) (acc %d) (ind %d)"
                       % (ADDITION, i, i + 1, i, i + 1, i))
        out.append("  «%s» := additionRegion (acc %d) (pt %d) (acc %d) (ind %d)"
                   % (LAST, WINDOWS - 2, WINDOWS - 1, WINDOWS - 1, WINDOWS - 2))
        out.append("")
        out.append("/-- Cells that satisfy the constraints of `multiply` for the table of `%s` "
                   "make the component. -/" % name)
        out.append("theorem Arithmetic.%s.cells_constraints {k : ℕ → ℕ → Fp} {pt acc : ℕ → Fp × Fp}"
                   % name)
        out.append("    {ind : ℕ → Fp × Fp × Fp}")
        out.append("    (h : Multiply.Constraints %d (tableCoeff %s.table) k pt acc ind)%s :"
                   % (WINDOWS - 1, name,
                      " (hpad : k %d 3 = 0)" % (WINDOWS - 1) if padded else ""))
        out.append("    %s.Constraints (%s.cells k pt acc ind) := by" % (name, name))
        out.append("  have first := h.incomplete (by decide) 0 (by decide)")
        out.append("  rw [h.first] at first")
        out.append("  constructor")
        out.append("  all_goals first")
        out.append("    | exact rfl")
        out.append("    | exact additionRegion_incomplete _ (h.incomplete (by decide) _ (by decide))")
        out.append("    | exact additionRegion_incomplete _ first")
        out.append("    | exact additionRegion_complete (h.complete %d (by decide) fun _ => rfl)"
                   % (WINDOWS - 2))
        out.append("    | (constructor")
        out.append("       all_goals first")
        out.append("         | exact rfl")
        out.append("         | exact windowRegion_gate (h.window _ (by decide))"
                   + ("\n         | exact hpad)" if padded else ")"))
        out.append("")
        out.append("/-- The scalar bit cells of the cells of `%s`. -/" % name)
        out.append("theorem Arithmetic.%s.cells_bit (k : ℕ → ℕ → Fp) (pt acc : ℕ → Fp × Fp)" % name)
        out.append("    (ind : ℕ → Fp × Fp × Fp) {i : ℕ} (hi : i < %d) :" % (4 * WINDOWS))
        out.append("    CompleteCurveChip.bits (%s.win (%s.cells k pt acc ind) (i / 4)) (i %% 4)"
                   % (name, name))
        out.append("      = k (i / 4) (i % 4) := by")
        out.append("  have e : %s.win (%s.cells k pt acc ind) (i / 4)" % (name, name))
        out.append("      = windowRegion %s.table (i / 4) (k (i / 4)) (pt (i / 4)) := by" % name)
        out.append("    have hw : i / 4 < %d := by omega" % WINDOWS)
        out.append("    generalize i / 4 = w at hw")
        out.append("    interval_cases w <;> rfl")
        out.append("  rw [e]")
        out.append("  exact windowRegion_bits _ _ _ _ (Nat.mod_lt _ (by norm_num))")
        out.append("")
        out.append("/-- For every scalar of %d bits, there are cells that satisfy the constraints "
                   "of `%s`, whose scalar bit cells hold the bits and whose sum cells hold the "
                   "multiple of the generator `G`, given that the table holds the multiples of "
                   "`G`. -/" % (bits, name))
        out.append("theorem Arithmetic.%s.complete {G : Point} (hG : G ≠ 0) (order : q • G = 0)" % name)
        out.append("    (table : Multiply.WindowTable %d G (tableCoeff %s.table)) (b : ℕ → Bool) :"
                   % (WINDOWS - 1, name))
        out.append("    ∃ n : %s.Cells Fp, %s.Constraints n ∧" % (name, name))
        out.append("      (∀ i < %d, CompleteCurveChip.bits (%s.win n (i / 4)) (i %% 4)"
                   % (bits, name))
        out.append("        = %s) ∧" % FP)
        out.append("      (%s," % (SUM % ("x", last)))
        out.append("        %s) = coords (Bits.ofBits %d b • G) := by" % (SUM % ("y", last), bits))
        out.append("  obtain ⟨pt, acc, ind, h, hr⟩ :=")
        out.append("    Multiply.complete hG order table (n := %d) (by norm_num) b" % bits)
        out.append("  refine ⟨%s.cells (Multiply.windowBit %d fun i => %s) pt acc ind,"
                   % (name, bits, FP))
        out.append("    %s.cells_constraints h%s, fun i hi => ?_, hr⟩"
                   % (name, " rfl" if padded else ""))
        out.append("  exact (%s.cells_bit _ _ _ _ (by omega)).trans (windowBit_div_mod _ hi)" % name)
        out.append("")
    for component, (bits, add_shape, count, point, q_shape, padding) in hashes.items():
        name = "Component.%s" % component
        expect(count in (51, 109) and add_shape
               == ("«%s»" % ADDITIONS if count == 51 else "«%s #1»" % ADDITIONS),
               "%s has additions that CompleteCurve.lean has no shape lemma for" % name)
        expect(not padding or sorted(padding) == [6, 7, 8, 9],
               "%s has padding that CompleteCurve.lean has no shape lemma for" % name)
        hpad = (" (hpad : ∀ j, 6 ≤ j → j < 10 → k %d j = 0)" % (count - 1)) if padding else ""
        result = "(Cell.%s.«x_r #%d» n.«%s», Cell.%s.«y_r #%d» n.«%s»)" % (
            add_shape, 2 * count - 1, ADDITIONS, add_shape, 2 * count - 1, ADDITIONS)
        out.append("/-- The coordinates of the initial point that `%s` fixes. -/" % name)
        out.append("def Arithmetic.%s.initial : Fp × Fp :=" % name)
        out.append("  (%d," % point[0])
        out.append("    %d)" % point[1])
        out.append("")
        out.append("/-- The cells of `%s`, from the cells of `sinsemilla_hash`. -/" % name)
        out.append("def Arithmetic.%s.cells (k : ℕ → ℕ → Fp) (word : ℕ → Fp) (gen acc sum : ℕ → Fp × Fp)"
                   % name)
        out.append("    (d : ℕ → Fp) (inv : Fp) : %s.Cells Fp where" % name)
        out.append("  «Sinsemilla Q» := pointRegion %s.initial.1 %s.initial.2" % (name, name))
        for i in range(count):
            out.append("  «%s #%d» := symbolRegion (k %d) (word %d) (gen %d)"
                       % (SYMBOL, i, i, i, i))
        out.append("  «%s» := additionsRegion gen" % ADDITIONS)
        out.append("    (fun i => if i = 0 then %s.initial else acc i) sum d inv" % name)
        out.append("")
        out.append("/-- Cells that satisfy the constraints of `sinsemilla_hash` over %d symbols, "
                   "from an initial point `Q` with the coordinates that `%s` fixes, make the "
                   "component. -/" % (count, name))
        out.append("theorem Arithmetic.%s.cells_constraints {Q : Point} {k : ℕ → ℕ → Fp} {word : ℕ → Fp}"
                   % name)
        out.append("    {gen acc sum : ℕ → Fp × Fp} {d : ℕ → Fp} {inv : Fp} (hQ : Q ≠ 0)")
        out.append("    (hq : %s.initial = coords Q)" % name)
        out.append("    (h : SinsemillaHash.Constraints generatorTable Q %d k word gen acc sum d "
                   "inv)" % count)
        if hpad:
            out.append("   %s" % hpad)
        out.append("    : %s.Constraints (%s.cells k word gen acc sum d inv) := by" % (name, name))
        out.append("  have h' := withInitial hq h")
        out.append("  constructor")
        out.append("  all_goals first")
        out.append("    | exact rfl")
        out.append("    | exact ⟨rfl, rfl, pointRegion_gate hQ hq⟩")
        out.append("    | exact symbolRegion_shape (h.pack _ (by decide)) (h.lookup _ (by decide))")
        if padding:
            out.append("    | exact symbolRegion_shape_padded hpad (h.pack _ (by decide))")
            out.append("        (h.lookup _ (by decide))")
        out.append("    | exact additionsRegion_shape%d h'" % count)
        out.append("")
        out.append("/-- The message bit cells of the cells of `%s`. -/" % name)
        out.append("theorem Arithmetic.%s.cells_bit (k : ℕ → ℕ → Fp) (word : ℕ → Fp)" % name)
        out.append("    (gen acc sum : ℕ → Fp × Fp) (d : ℕ → Fp) (inv : Fp) {i : ℕ} (hi : i < %d) :"
                   % (SYMBOL_BITS * count))
        out.append("    (%s.sym (%s.cells k word gen acc sum d inv) (i / 10)).advice (i %% 10) 0"
                   % (name, name))
        out.append("      = k (i / 10) (i % 10) := by")
        out.append("  have e : %s.sym (%s.cells k word gen acc sum d inv) (i / 10)" % (name, name))
        out.append("      = symbolRegion (k (i / 10)) (word (i / 10)) (gen (i / 10)) := by")
        out.append("    have hw : i / 10 < %d := by omega" % count)
        out.append("    generalize i / 10 = w at hw")
        out.append("    interval_cases w <;> rfl")
        out.append("  rw [e]")
        out.append("  rfl")
        out.append("")
        out.append("/-- For every message of %d bits whose hash from `Q` is a point, there are "
                   "cells that satisfy the constraints of `%s`, whose message bit cells hold the "
                   "message and whose last accumulator cells hold the hash, given that the table "
                   "of generators holds every generator, and that `Q` has the coordinates that "
                   "the circuit fixes. -/" % (bits, name))
        out.append("theorem Arithmetic.%s.complete {S : ℕ → Point} {Q : Point}" % name)
        out.append("    (full : SinsemillaHash.FullGeneratorTable S generatorTable) (hQ : Q ≠ 0)")
        out.append("    (hq : %s.initial = coords Q) {M : List Bool}" % name)
        out.append("    (hM : M.length = %d) {P : Point}" % bits)
        out.append("    (hP : Sinsemilla.hashToPoint S Q M = some P) :")
        out.append("    ∃ n : %s.Cells Fp, %s.Constraints n ∧" % (name, name))
        out.append("      (∀ i < %d, (%s.sym n (i / 10)).advice (i %% 10) 0" % (bits, name))
        out.append("        = %s) ∧" % MFP)
        out.append("      %s = coords P := by" % result)
        out.append("  obtain ⟨word, gen, acc, sum, d, inv, h, hr⟩ := SinsemillaHash.complete full hP")
        out.append("  rw [hM] at h hr")
        out.append("  refine ⟨%s.cells" % name)
        out.append("      (SinsemillaHash.symbolBit %d fun i => %s)" % (bits, MFP))
        out.append("      word gen acc sum d inv,")
        out.append("    %s.cells_constraints hQ hq h%s," % (name, " ?_" if padding else ""))
        out.append("    fun i hi => ?_, hr⟩")
        if padding:
            out.append("  · intro j h6 h10")
            out.append("    unfold SinsemillaHash.symbolBit")
            out.append("    exact ite_eq_right (by omega)")
        out.append("  · exact (%s.cells_bit _ _ _ _ _ _ _ (by omega)).trans (symbolBit_div_mod _ hi)"
                   % name)
        out.append("")
    indicators = ("(AddCompact.indicator %s) (AddCompact.indicator (Bits.ofBits %d b • R))\n"
                  "      (AddCompact.indicator (%s + Bits.ofBits %d b • R))")
    for component, (rbits, multiply, instances, instance) in blinds.items():
        name = "Component.%s" % component
        child = multiply[len("Component."):]
        expect(not tables[child][1], "%s multiplies by a padded scalar" % name)
        region = "n.«blind Sinsemilla commitment»"
        given = " instances" if instances else ""
        out.append("/-- The cells of `%s`, from the cells of its multiplication, the cells of the "
                   "hash and of the result, and the indicators of its addition. -/" % name)
        out.append("def Arithmetic.%s.cells (k : ℕ → ℕ → Fp) (pt acc : ℕ → Fp × Fp)" % name)
        out.append("    (ind : ℕ → Fp × Fp × Fp) (hash result : Fp × Fp) (ia ib ic : Fp) :")
        out.append("    %s.Cells Fp where" % name)
        out.append("  «Sinsemilla blinding» := %s.cells k pt acc ind" % multiply)
        out.append("  «blind Sinsemilla commitment» :=")
        out.append("    additionRegion hash (acc %d) result (ia, ib, ic)" % (WINDOWS - 1))
        out.append("")
        out.append("/-- Cells that satisfy the constraints of `multiply` and of the addition of "
                   "its result to the hash make `%s`. -/" % name)
        out.append("theorem Arithmetic.%s.cells_constraints {k : ℕ → ℕ → Fp} {pt acc : ℕ → Fp × Fp}" % name)
        out.append("    {ind : ℕ → Fp × Fp × Fp} {hash result : Fp × Fp} {ia ib ic : Fp}")
        if instances:
            out.append("    {instances : ℕ → ℕ → Fp}")
        out.append("    (h : Multiply.Constraints %d (tableCoeff %s.table) k pt acc ind)"
                   % (WINDOWS - 1, multiply))
        out.append("    (ha : AddCompact.Constraints hash (acc %d) result ia ib ic)"
                   % (WINDOWS - 1))
        if instance:
            out.append("    (hinst : result.1 = instances %d %d)" % instance)
        out.append("    : %s.Constraints (%s.cells k pt acc ind hash result ia ib ic)%s := by"
                   % (name, name, given))
        out.append("  constructor")
        out.append("  all_goals first")
        out.append("    | exact rfl")
        out.append("    | exact %s.cells_constraints h" % multiply)
        out.append("    | exact additionRegion_complete ha" + ("\n    | exact hinst" if instance
                                                                else ""))
        out.append("")
        out.append("/-- For every point `H` and every scalar of %d bits, there are cells that "
                   "satisfy the constraints of `%s`, whose hash cells hold `H`, whose scalar bit "
                   "cells hold the bits, and whose sum cells hold `H` plus the multiple of the "
                   "randomness base `R`, given that the window table holds the multiples of "
                   "`R`%s. -/" % (rbits, name, ", and that the instance holds the `x`-coordinate "
                                  "of the result" if instance else ""))
        out.append("theorem Arithmetic.%s.complete {R : Point} (hR : R ≠ 0) (order : q • R = 0)" % name)
        out.append("    (table : Multiply.WindowTable %d R (tableCoeff %s.table))"
                   % (WINDOWS - 1, multiply))
        out.append("    (H : Point) (b : ℕ → Bool)")
        if instances:
            out.append("    {instances : ℕ → ℕ → Fp}")
        if instance:
            out.append("    (hinst : (coords (H + Bits.ofBits %d b • R)).1 = instances %d %d)"
                       % ((rbits,) + instance))
        out.append("    : ∃ n : %s.Cells Fp, %s.Constraints n%s ∧" % (name, name, given))
        out.append("      (Cell.«complete point addition».«x» %s," % region)
        out.append("        Cell.«complete point addition».«y» %s) = coords H ∧" % region)
        out.append("      (∀ i < %d, CompleteCurveChip.bits" % rbits)
        out.append("        (%s.win n.«Sinsemilla blinding» (i / 4)) (i %% 4)" % multiply)
        out.append("        = %s) ∧" % FP)
        out.append("      (%s," % (SUM % ("x", region)))
        out.append("        %s) = coords (H + Bits.ofBits %d b • R) := by"
                   % (SUM % ("y", region), rbits))
        out.append("  obtain ⟨pt, acc, ind, h, hr⟩ :=")
        out.append("    Multiply.complete hR order table (n := %d) (by norm_num) b" % rbits)
        out.append("  have ha := AddCompact.assignment_constraints H (Bits.ofBits %d b • R)" % rbits)
        out.append("  rw [← hr] at ha")
        out.append("  refine ⟨%s.cells (Multiply.windowBit %d fun i => %s) pt acc ind"
                   % (name, rbits, FP))
        out.append("      (coords H) (coords (H + Bits.ofBits %d b • R))" % rbits)
        out.append("      " + indicators % ("H", rbits, "H", rbits) + ",")
        out.append("    %s.cells_constraints h ha%s, Prod.ext rfl rfl, fun i hi => ?_,"
                   % (name, " hinst" if instance else ""))
        out.append("    Prod.ext rfl rfl⟩")
        out.append("  exact (%s.cells_bit _ _ _ _ (by omega)).trans (windowBit_div_mod _ hi)"
                   % multiply)
        out.append("")
    region = "n.«%s».«blind Sinsemilla commitment»" % BLIND
    for component in components_of(t, COMMIT):
        name = "Component.%s" % component
        fields = dict(t.fields(name + ".Constraints"))
        instances = takes_instances(path, component)
        hashed = re.fullmatch(r"Component\.(«%s(?: #\d+)?»)\.Constraints c'\.«Sinsemilla hash»"
                              % re.escape(HASH), fields["«Sinsemilla hash»"]).group(1)
        blinded = re.fullmatch(r"Component\.(«%s(?: #\d+)?»)\.Constraints c'\.«%s»( instances)?"
                               % (re.escape(BLIND), re.escape(BLIND)),
                               fields["«%s»" % BLIND]).group(1)
        bits, add_shape, count, point, q_shape, padding = hashes[hashed]
        rbits, multiply, _, instance = blinds[blinded]
        hash_name, blind_name = "Component.%s" % hashed, "Component.%s" % blinded
        given = " instances" if instances else ""
        hpad = (" (hpad : ∀ j, 6 ≤ j → j < 10 → k %d j = 0)" % (count - 1)) if padding else ""
        out.append("/-- The cells of `%s`, from the cells of its hash, of its multiplication, "
                   "and of its result, and the indicators of its addition. -/" % name)
        out.append("def Arithmetic.%s.cells (k : ℕ → ℕ → Fp) (word : ℕ → Fp) (gen acc sum : ℕ → Fp × Fp)"
                   % name)
        out.append("    (d : ℕ → Fp) (inv : Fp) (rk : ℕ → ℕ → Fp) (pt racc : ℕ → Fp × Fp)")
        out.append("    (ind : ℕ → Fp × Fp × Fp) (result : Fp × Fp) (ia ib ic : Fp) :")
        out.append("    %s.Cells Fp where" % name)
        out.append("  «Sinsemilla hash» := %s.cells k word gen acc sum d inv" % hash_name)
        out.append("  «%s» := %s.cells rk pt racc ind (acc %d) result ia ib ic"
                   % (BLIND, blind_name, count))
        out.append("")
        out.append("/-- Cells that satisfy the constraints of `sinsemilla_hash`, of `multiply`, "
                   "and of the addition of their results make `%s`. -/" % name)
        out.append("theorem Arithmetic.%s.cells_constraints {Q : Point} {k : ℕ → ℕ → Fp} {word : ℕ → Fp}"
                   % name)
        out.append("    {gen acc sum : ℕ → Fp × Fp} {d : ℕ → Fp} {inv : Fp} {rk : ℕ → ℕ → Fp}")
        out.append("    {pt racc : ℕ → Fp × Fp} {ind : ℕ → Fp × Fp × Fp} {result : Fp × Fp}")
        out.append("    {ia ib ic : Fp}" + (" {instances : ℕ → ℕ → Fp}" if instances else ""))
        out.append("    (hQ : Q ≠ 0) (hq : %s.initial = coords Q)" % hash_name)
        out.append("    (h : SinsemillaHash.Constraints generatorTable Q %d k word gen acc sum d "
                   "inv)" % count)
        if hpad:
            out.append("   %s" % hpad)
        out.append("    (hm : Multiply.Constraints %d (tableCoeff %s.table) rk pt racc ind)"
                   % (WINDOWS - 1, multiply))
        out.append("    (ha : AddCompact.Constraints (acc %d) (racc %d) result ia ib ic)"
                   % (count, WINDOWS - 1))
        if instance:
            out.append("    (hinst : result.1 = instances %d %d)" % instance)
        out.append("    : %s.Constraints" % name)
        out.append("      (%s.cells k word gen acc sum d inv rk pt racc ind result ia ib ic)%s := by"
                   % (name, given))
        out.append("  constructor")
        out.append("  all_goals first")
        out.append("    | exact rfl")
        out.append("    | exact %s.cells_constraints hQ hq h%s" % (hash_name,
                                                                 " hpad" if padding else ""))
        out.append("    | exact %s.cells_constraints hm ha%s" % (blind_name,
                                                               " hinst" if instance else ""))
        out.append("")
        out.append("/-- For every message of %d bits and every randomness of %d bits whose "
                   "commitment is a point `P`, there are cells that satisfy the constraints of "
                   "`%s`, whose message bit cells hold the message, whose scalar bit cells hold "
                   "the randomness, and whose sum cells hold `P`, given what the tables hold%s. "
                   "-/" % (bits, rbits, name, ", and that the instance holds the `x`-coordinate "
                           "of `P`" if instance else ""))
        out.append("theorem Arithmetic.%s.complete {S : ℕ → Point} {Q R : Point}" % name)
        out.append("    (full : SinsemillaHash.FullGeneratorTable S generatorTable) (hQ : Q ≠ 0)")
        out.append("    (hq : %s.initial = coords Q) (hR : R ≠ 0) (order : q • R = 0)" % hash_name)
        out.append("    (table : Multiply.WindowTable %d R (tableCoeff %s.table))"
                   % (WINDOWS - 1, multiply))
        out.append("    {M : List Bool} (hM : M.length = %d) (b : ℕ → Bool) {P : Point}" % bits)
        out.append("    (hP : Sinsemilla.commit S Q R (Bits.ofBits %d b) M = some P)" % rbits)
        if instances:
            out.append("    {instances : ℕ → ℕ → Fp}")
        if instance:
            out.append("    (hinst : (coords P).1 = instances %d %d)" % instance)
        out.append("    : ∃ n : %s.Cells Fp, %s.Constraints n%s ∧" % (name, name, given))
        out.append("      (∀ i < %d, (%s.sym n.«Sinsemilla hash» (i / 10)).advice (i %% 10) 0"
                   % (bits, hash_name))
        out.append("        = %s) ∧" % MFP)
        out.append("      (∀ i < %d, CompleteCurveChip.bits" % rbits)
        out.append("        (%s.win n.«%s».«Sinsemilla blinding» (i / 4)) (i %% 4)"
                   % (multiply, BLIND))
        out.append("        = %s) ∧" % FP)
        out.append("      (%s," % (SUM % ("x", region)))
        out.append("        %s) = coords P := by" % (SUM % ("y", region)))
        out.append("  obtain ⟨H, hH, rfl⟩ : ∃ H, Sinsemilla.hashToPoint S Q M = some H ∧")
        out.append("      H + Bits.ofBits %d b • R = P := by" % rbits)
        out.append("    simpa [Sinsemilla.commit] using hP")
        out.append("  obtain ⟨word, gen, acc, sum, d, inv, h, hr⟩ := SinsemillaHash.complete full hH")
        out.append("  rw [hM] at h hr")
        out.append("  have hr' : acc %d = coords H := hr" % count)
        out.append("  obtain ⟨pt, racc, ind, hm, hrr⟩ :=")
        out.append("    Multiply.complete hR order table (n := %d) (by norm_num) b" % rbits)
        out.append("  have ha := AddCompact.assignment_constraints H (Bits.ofBits %d b • R)" % rbits)
        out.append("  rw [← hr', ← hrr] at ha")
        out.append("  refine ⟨%s.cells" % name)
        out.append("      (SinsemillaHash.symbolBit %d fun i => %s)" % (bits, MFP))
        out.append("      word gen acc sum d inv (Multiply.windowBit %d fun i => %s)"
                   % (rbits, FP))
        out.append("      pt racc ind (coords (H + Bits.ofBits %d b • R))" % rbits)
        out.append("      " + indicators % ("H", rbits, "H", rbits) + ",")
        out.append("    %s.cells_constraints hQ hq h%s hm ha%s," % (
            name, " ?_" if padding else "", " hinst" if instance else ""))
        out.append("    fun i hi => ?_, fun i hi => ?_, Prod.ext rfl rfl⟩")
        if padding:
            out.append("  · intro j h6 h10")
            out.append("    unfold SinsemillaHash.symbolBit")
            out.append("    exact ite_eq_right (by omega)")
        out.append("  · exact (%s.cells_bit _ _ _ _ _ _ _ (by omega)).trans (symbolBit_div_mod _ hi)"
                   % hash_name)
        out.append("  · exact (%s.cells_bit _ _ _ _ (by omega)).trans (windowBit_div_mod _ hi)"
                   % multiply)
        out.append("")
    return "\n".join(piece for line in out for part in line.split("\n")
                     for piece in wrap(part))


def render(circuit):
    """The six modules."""
    path = os.path.join(LEAN, "Orchard", "Circuit", circuit, "Arithmetic.lean")
    t = Transcription(path)
    found = components(t)
    expect(found, "the circuit has no fixed-base multiplication of the complete-curve chip")
    points = bases()
    tables, certs, numbered, regions, multiplies, padded = [], [], [], [], {}, {}
    for component in found:
        shapes = read_component(t, component)
        rows, padding = [], {}
        for window, shape in enumerate(shapes):
            row, pads = read_shape(t, shape)
            rows.append(row)
            for position, cell in pads.items():
                padding[4 * window + position] = (window, cell)
        bits = 4 * WINDOWS - len(padding)
        expect(sorted(padding) == list(range(bits, 4 * WINDOWS)),
               "Component.%s pads bits that are not its last" % component)
        multiplies[component] = bits
        padded[component] = (bits, bool(padding))
        base = base_of(rows, points)
        name = "Component.%s" % component
        generator = re.sub(r"_(\w)", lambda found: found.group(1).upper(), base)
        certs.append("set_option maxRecDepth 100000 in")
        certs.append("/-- The certificate of the window table of `%s`. -/" % name)
        certs.append("def Arithmetic.%s.cert : Multiply.Cert :=" % name)
        certs.append(render_multiply_cert(multiply_cert(WINDOWS - 1, points[base])) + "\n")
        certs.append("set_option maxRecDepth 1000000 in")
        certs.extend(wrap("/-- The certificate passes for the table of `%s`, with the "
                          "coordinates of %s. -/" % (name, BASES[base])))
        certs.append("theorem Arithmetic.%s.cert_check :" % name)
        certs.append("    Multiply.Cert.check Orchard.Proofs.Generators.%sCert.base" % generator)
        certs.append("      %s.cert %d" % (name, WINDOWS - 1))
        certs.append("      %s.table = true := by" % name)
        certs.append("  decide +kernel\n")
        certs.extend(wrap("/-- The table of `%s` is the window table of %s. -/"
                          % (name, BASES[base])))
        certs.append("theorem Arithmetic.%s.windowTable :" % name)
        certs.append("    Multiply.WindowTable %d Orchard.Proofs.generators.%s"
                     % (WINDOWS - 1, generator))
        certs.append("      (Multiply.Cert.coeff %s.table) :=" % name)
        certs.append("  Multiply.Cert.windowTable %s.cert_check\n" % name)
        for window, row in enumerate(rows):
            tables.append("/-- Row %d of the window table of `%s`. -/" % (window, name))
            tables.append("def Arithmetic.%s.table.row%d : List ℕ :=" % (name, window))
            tables.append("  [" + ",\n   ".join(str(v) for v in row) + "]\n")
        tables.extend(wrap("/-- The window table of `%s`, which is one of %s. -/"
                           % (name, BASES[base])))
        tables.append("def Arithmetic.%s.table : List (List ℕ) :=" % name)
        names = ["%s.table.row%d" % (name, window) for window in range(WINDOWS)]
        for window, row_name in enumerate(names):
            tables.append(("  [" if window == 0 else "   ") + row_name
                          + ("," if window < WINDOWS - 1 else "]\n"))
        for window, shape in enumerate(shapes):
            regions.append("/-- A region of the shape `%s` is window %d of `%s`. -/"
                           % (shape[1:-1], window, name))
            regions.append("theorem Arithmetic.Shape.%s.region {r : Region Fp} (h : Shape.%s r) :"
                           % (shape, shape))
            regions.append("    WindowRegion %s.table %d r := by" % (name, window))
            regions.append("  window_region h\n")
        for stem, title, count in ((WINDOW, "win", WINDOWS), (ADDITION, "add", WINDOWS - 2)):
            what = "window regions" if title == "win" else "regions of the incomplete additions"
            numbered.append("/-- The %s of `%s`, by number. -/" % (what, name))
            numbered.append("def Arithmetic.%s.%s (n : %s.Cells Fp) (w : ℕ) : Region Fp :="
                            % (name, title, name))
            names = ["n.«%s #%d»" % (stem, i) for i in range(count)]
            per_line = 2 if title == "add" else 3
            for start in range(0, count, per_line):
                group = ", ".join(names[start:start + per_line])
                numbered.append(("  [" if start == 0 else "    ") + group
                                + ("," if start + per_line < count else "].getD w"))
            numbered.append("    n.«%s #0»" % stem)
            numbered.append("")
        regions.append("/-- The regions of `%s` are those of a call of `multiply` for its "
                       "table. -/" % name)
        regions.append("theorem Arithmetic.%s.Constraints.regions {n : %s.Cells Fp}" % (name, name))
        regions.append("    (h : %s.Constraints n) :" % name)
        regions.append("    MultiplyRegions %s.table (%s.win n) (%s.add n) n.«%s» := by"
                       % (name, name, name, LAST))
        regions.append("  refine ⟨?_, ?_, ?_, ⟨h.«%s #0 / x_q», h.«%s #0 / y_q»⟩, ?_, h.«%s»,"
                       % (ADDITION, ADDITION, LAST))
        regions.append("    ⟨h.«%s / x», h.«%s / y»⟩, ⟨h.«%s / x #1», h.«%s / y #1»⟩⟩"
                       % (LAST, LAST, LAST, LAST))
        regions.append("  · intro w hw")
        regions.append("    interval_cases w")
        regions.append('    each_field s := h "%s #" 0 "" => exact s.region' % WINDOW)
        regions.append("  · intro w hw")
        regions.append("    interval_cases w")
        regions.append('    each_field s := h "%s #" 0 "" => exact s.«incomplete addition @ 0»'
                       % ADDITION)
        for first in (0, 1):
            operand = "p" if first == 0 else "q"
            regions.append("  · intro w hw")
            regions.append("    interval_cases w")
            regions.append('    each_field x := h "%s #" %d " / x_%s",'
                           % (ADDITION, first, operand))
            regions.append('        y := h "%s #" %d " / y_%s" =>' % (ADDITION, first, operand))
            regions.append("      exact ⟨x, y⟩")
        regions.append("")
        regions.append("/-- `%s` provides the contract of `multiply` for a generator `G`, "
                       "over the %d scalar bit cells of its window regions and its sum cells, "
                       "given that its table holds the multiples of `G`. -/" % (name, bits))
        regions.append("theorem Arithmetic.%s.Constraints.contract {n : %s.Cells Fp} {G : Point}"
                       % (name, name))
        regions.append("    (hG : G ≠ 0)")
        regions.append("    (order : q • G = 0)")
        regions.append("    (table : Multiply.WindowTable 63 G (CompleteCurveChip.tableCoeff "
                       "%s.table))" % name)
        regions.append("    (h : %s.Constraints n) :" % name)
        regions.append("    Multiply.Contract %d G" % bits)
        regions.append("      (fun i => CompleteCurveChip.bits (%s.win n (i / 4)) (i %% 4))" % name)
        regions.append("      (Cell.«complete point addition».«sum x» n.«%s»," % LAST)
        regions.append("        Cell.«complete point addition».«sum y» n.«%s») := by" % LAST)
        regions.append("  refine h.regions.contract hG order table (by norm_num) fun i h1 h2 => ?_")
        if not padding:
            regions.append("  omega")
        else:
            regions.append("  interval_cases i")
            for position in sorted(padding):
                window, cell = padding[position]
                regions.append("  · exact h.«%s #%d».%s" % (WINDOW, window, cell))
        regions.append("")
    wrapped = "\n".join(piece for line in regions for piece in wrap(line))
    sinsemilla, symbols, hashes, blinds = render_sinsemilla(t, path, multiplies)
    numbered = "\n".join(piece for line in numbered + symbols for piece in wrap(line))
    complete = render_complete(t, path, padded, hashes, blinds)
    return (TABLES.format(circuit=circuit) + "\n".join(tables)
            + "\nend Orchard.Circuit.%s\n" % circuit,
            CERTS.format(circuit=circuit) + "\n".join(certs)
            + "\nend Orchard.Circuit.%s\n" % circuit,
            NUMBERED.format(circuit=circuit) + numbered + "\nend Orchard.Circuit.%s\n" % circuit,
            REGIONS.format(circuit=circuit) + wrapped + "\nend Orchard.Circuit.%s\n" % circuit,
            SINSEMILLA.format(circuit=circuit) + sinsemilla
            + "\nend Orchard.Circuit.%s\n" % circuit,
            COMPLETE.format(circuit=circuit) + complete
            + "\nend Orchard.Circuit.%s\n" % circuit)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true")
    parser.add_argument("circuit", nargs="?", default="IronwoodRecovery")
    args = parser.parse_args()
    try:
        tables, certs, numbered, regions, sinsemilla, complete = render(args.circuit)
    except TranscriptionError as error:
        print("complete_curve_gen.py: %s" % error, file=sys.stderr)
        sys.exit(2)
    outputs = (
        (os.path.join(LEAN, "Orchard", "Proofs", args.circuit, "WindowTables.lean"), tables),
        (os.path.join(LEAN, "Orchard", "Proofs", args.circuit, "WindowCerts.lean"), certs),
        (os.path.join(LEAN, "Orchard", "Proofs", args.circuit, "CompleteCurveRegions.lean"),
         numbered),
        (os.path.join(LEAN, "Orchard", "Proofs", "Sound", args.circuit, "CompleteCurve",
                      "Regions.lean"), regions),
        (os.path.join(LEAN, "Orchard", "Proofs", "Sound", args.circuit, "CompleteCurve",
                      "SinsemillaRegions.lean"), sinsemilla),
        (os.path.join(LEAN, "Orchard", "Proofs", "Complete", args.circuit, "CompleteCurve",
                      "Regions.lean"), complete),
    )
    if args.check:
        for path, text in outputs:
            try:
                with open(path, encoding="utf-8") as current:
                    same = current.read() == text
            except FileNotFoundError:
                same = False
            if not same:
                print("%s is not what the transcription renders to" % path, file=sys.stderr)
                sys.exit(1)
        return
    for path, text in outputs:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as out:
            out.write(text)
        print("wrote %s" % path)


if __name__ == "__main__":
    main()
