#!/usr/bin/env python3
"""Generate the modules that build the regions of every level of the Merkle path.

Usage, from any directory:

    python3 lean/scripts/proofgen/merkle_complete_gen.py [--check] [<Circuit>]

where `<Circuit>` is `FixedPostNu6_2` (the default), `InsecurePreNu6_2`, or `PostNu6_3`.
It reads `Orchard/Circuit/<Circuit>.lean` and writes, under
`Orchard/Proofs/Complete/<Circuit>/MerklePath/`,

- `HashToPointRegion.lean`: for the `hash_to_point` shape of each Merkle chip,
  `hashRegion`, a region with given cells in the columns of the chip, and
  `hashRegion_shape`, the shape of it from the gates of the instruction
  (`Halo2.Gadgets.Sinsemilla.HashToPoint.Gates`); and
- `LevelRegions.lean`: for each variant of the component
  `sinsemilla.merkle.hash_layer`, which is one level of the path, `layerCells_<k>`, the
  cells of the level's `hash_layer` from the cells that the instruction witnesses, and
  `layerCells_<k>_constraints`, the variant's `Constraints` of them from the gates of
  the instruction; then `pathCells` and `pathCells_constraints`, the same of the
  component `sinsemilla.merkle.calculate_root`.

These are the converses of what `merkle_gen.py` generates for the soundness proofs. What
is generated is only what Lean cannot state once: the `q_s2` cell of each row of a
`hash_to_point` shape is a field named after its value and its number among the cells of
that value, and a transcription gives each level of the path a component of its own type.
Every lemma that the generated proofs apply is in the halo2 library, in the hand-written
`Regions.lean` beside the generated modules, or in the `Regions.lean` of the directory
above, which holds the regions that the parts of the circuit share.

The script takes every name from the transcription, with the readers of `merkle_gen.py`
(the levels of the path) and of `sinsemilla_gen.py` (a `hash_to_point` shape):

- The chip of a level is that of the shape of its `hash_to_point` region, which must hash
  pieces of 25, 2, and 25 words, and both chips must fix the same `Q`, which the module
  names by the definition of `Orchard/Proofs/Generators/Sinsemilla.lean` that holds its
  coordinates (`starting_point` of `sinsemilla_gen.py`).
- The regions of a level are found by their shapes, and the proof of each equality by the
  column and the offset of the cell that it is for.

With `--check`, nothing is written: the exit code is 1 if a file is not what the
transcription renders to. The exit code is 2 if the transcription is not of the form that
this script expects.
"""
import argparse
import pathlib
import re
import sys

sys.dont_write_bytecode = True  # Leave no `__pycache__` next to the scripts.

import merkle_gen  # noqa: E402
import sinsemilla_gen  # noqa: E402
from sinsemilla_gen import TranscriptionError, expect, wrap  # noqa: E402

LEAN = pathlib.Path(__file__).resolve().parent.parent.parent

CALCULATE_ROOT = merkle_gen.CALCULATE_ROOT
HASH_LAYER = merkle_gen.HASH_LAYER

# The namespace of the two `Regions.lean` for the Merkle chip on each Sinsemilla chip of
# `Cells.lean`.
TAGS = {"SinsemillaChip1": "Chip1", "SinsemillaChip2": "Chip2"}

# The numbers of words of the pieces that a level hashes.
PIECES = [25, 2, 25]

EQUALITY = re.compile(r"Cell\.«([^»]*)»\.«(.*)» c'((?:\.«[^»]*»)+) = "
                      r"Cell\.«([^»]*)»\.«(.*)» c'((?:\.«[^»]*»)+)$")


def base_name(name):
    """A name without the number that the transcriber gives it."""
    return re.sub(r" #\d+$", "", name)


def read_equality(type_):
    """The two sides of an equality between cells of two regions, each as the shape, the
    cell, and the path of the region."""
    m = EQUALITY.match(type_)
    if not m:
        return None
    path = lambda text: re.findall(r"«([^»]*)»", text)  # noqa: E731
    return (m.group(1), m.group(2), path(m.group(3))), (m.group(4), m.group(5), path(m.group(6)))


def read_layer(lines, lv, chip):
    """The fields of the `Constraints` of one level's `hash_layer`: its regions by what
    they are, and the proof of each equality."""
    structure = "Component.«%s».Constraints" % lv["component"]
    fields = sinsemilla_gen.structure_fields(lines, structure)
    regions = [(name, m.group(1)) for name, type_ in fields
               for m in [re.match(r"Shape\.«([^»]*)» c'\.«[^»]*»$", type_)] if m]

    def of_shape(base, count):
        found = [name for name, shape in regions if base_name(shape) == base]
        expect(len(found) == count, "`%s` does not have %d region(s) of a shape named `%s`"
               % (structure, count, base))
        return found

    pieces = of_shape("witness message piece", 3)
    checks = of_shape("Range check 5 bits", 2)
    expect(of_shape("hash_to_point", 1) == [lv["hash_name"]]
           and of_shape("Check piece decomposition", 1) == ["Check piece decomposition"],
           "`%s` does not have the regions that `merkle_gen.py` reads" % structure)
    expect(len(regions) == 7, "`%s` has a region that this script does not know" % structure)

    hash_cells = sinsemilla_gen.shape_cells(lines, lv["hash_shape"])
    dec_cells = sinsemilla_gen.shape_cells(lines, lv["decomposition"])
    col = dict(zip(("XA", "XP", "Z", "L1", "L2"), chip["columns"]))
    # The proof of an equality, by the region, the column, and the offset of its cell.
    in_hash = {("advice", col["Z"], s): proof
               for (s, _), proof in zip(chip["pieces"], ("g.a_copy", "g.b_copy", "g.c_copy"))}
    in_dec = {("advice", col["XA"], 0): "rfl", ("advice", col["XP"], 0): "rfl",
              ("advice", col["Z"], 0): "rfl", ("advice", col["XA"], 1): "g.z1_a_copy",
              ("advice", col["XP"], 1): "g.z1_b_copy", ("advice", col["Z"], 1): "rfl",
              ("advice", col["L1"], 1): "rfl"}
    equalities = []
    for name, type_ in fields:
        if " / " not in name:
            continue
        sides = read_equality(type_)
        expect(sides, "`%s` has a field that is no equality of two cells: «%s»" % (structure, name))
        (shape, cell, path), _ = sides
        if path == [lv["hash_name"]]:
            proof = in_hash.get(hash_cells.get(cell))
        else:
            expect(path == ["Check piece decomposition"],
                   "the equality «%s» of `%s` is for a cell of no region that this script knows"
                   % (name, structure))
            proof = in_dec.get(dec_cells.get(cell))
        expect(proof, "this script does not know the equality «%s» of `%s`" % (name, structure))
        equalities.append((name, proof))
    expect(len(equalities) == 10, "`%s` does not have the ten equalities of a `hash_layer`"
           % structure)
    return dict(pieces=pieces, checks=checks, equalities=equalities)


def read_path(lines):
    """The levels of the path, the `hash_to_point` shape of each chip, and the equalities
    of the path with the proof of each."""
    levels = merkle_gen.read_levels(lines)
    chips = {}
    for lv in levels:
        if lv["chip"] not in chips:
            d = sinsemilla_gen.read_hash_shape(lines, lv["hash_shape"])
            expect(d["chip"] == lv["chip"] and lv["chip"] in TAGS,
                   "the shape `%s` is not on the chip that `merkle_gen.py` reads" % d["shape"])
            expect([n for _, n in d["pieces"]] == PIECES,
                   "the shape `%s` does not hash pieces of 25, 2, and 25 words" % d["shape"])
            columns = [c for c, (name, _) in sinsemilla_gen.CHIPS.items() if name == d["chip"]]
            d.update(columns=columns[0][:5], FY=columns[0][6], tag=TAGS[d["chip"]])
            chips[lv["chip"]] = d
        lv.update(read_layer(lines, lv, chips[lv["chip"]]), tag=TAGS[lv["chip"]])
    q = {(d["xq"], d["yq"]) for d in chips.values()}
    expect(len(q) == 1, "the chips of the path do not fix the same `Q`")

    # The equalities of the path: the pair of a level is the pair that its swap returns,
    # and the node that a level starts from is the output of the level before.
    structure = "Component.«%s».Constraints" % CALCULATE_ROOT
    by_swap = {lv["swap_name"]: lv for lv in levels}
    by_layer = {lv["layer_name"]: lv for lv in levels}
    equalities = []
    for name, type_ in sinsemilla_gen.structure_fields(lines, structure):
        if " / " not in name:
            continue
        sides = read_equality(type_)
        expect(sides, "`%s` has a field that is no equality of two cells: «%s»" % (structure, name))
        (_, cell, path), (_, earlier_cell, earlier) = sides
        if len(path) == 1 and path[0] in by_swap:
            lv = by_swap[path[0]]
            prev = levels[lv["k"] - 1] if lv["k"] else None
            expect(cell == "copy a" and prev
                   and earlier == [prev["layer_name"], prev["hash_name"]]
                   and earlier_cell == chips[prev["chip"]]["out_x"],
                   "the equality «%s» does not copy the output of a level to the next" % name)
            equalities.append((name, "(hhash %d (by decide)).out" % prev["k"]))
        else:
            expect(len(path) == 2 and path[0] in by_layer
                   and path[1] == "Check piece decomposition" and cell in ("left", "right")
                   and earlier == [by_layer[path[0]]["swap_name"]]
                   and earlier_cell == {"left": "a_swapped", "right": "b_swapped"}[cell],
                   "the equality «%s» does not copy the pair of a swap to its level" % name)
            equalities.append((name, "rfl"))
    expect(len(equalities) == 3 * len(levels) - 1,
           "`%s` does not have the equalities of a path" % structure)
    return levels, [chips[name] for name in sorted(chips)], equalities


# Rendering.


def columns_list(columns, indent):
    """A list of columns by index, with `Column.zero` where the chip has none."""
    terms = [columns.get(i, "Column.zero") for i in range(max(columns) + 1)]
    return "[" + wrap(terms, indent).lstrip() + "]"


def render_hash_region(d):
    """The region of one `hash_to_point` shape, and its shape."""
    XA, XP, Z, L1, L2 = d["columns"]
    advice = {XA: "Column.rows xa", XP: "Column.rows xp", Z: "Column.rows z",
              L1: "Column.rows l1", L2: "Column.rows l2"}
    fixed = {d["FY"]: "Column.cells [yQ]", d["FQ"]: "Column.rows q"}
    q_cases = "\n".join("  case «%s» => exact g.q_s2 %d (by decide)" % (name, i)
                        for i, name in enumerate(d["q_fields"]))
    return """
namespace {tag}

/-- A region of the columns of the chip that lays out the shape `{shape}`: `x_a`,
`x_p`, the running sum `z`, `λ_1`, and `λ_2` in advice columns {XA}, {XP}, {Z}, {L1}, and {L2},
and `q_s2` in fixed column {FQ}, each by row, and `yQ` in row 0 of fixed column {FY}. -/
def hashRegion (xa xp l1 l2 z q : ℕ → Fp) : Region Fp :=
  Region.ofColumns
    {advice}
    {fixed}

/-- Columns that satisfy the gates of `hash_to_point`, for a message of pieces of
25, 2, and 25 words and the `Q` whose coordinates the shape fixes, make a region of the
shape `{shape}`. -/
theorem hashRegion_shape {{xa xp l1 l2 z q : ℕ → Fp}}
    (g : HashToPoint.Gates generatorTable [25, 2, 25] xQ yQ xa xp l1 l2 z q) :
    Shape.«{shape}» (hashRegion xa xp l1 l2 z q) := by
  obtain ⟨hx, hinit, hg, -⟩ := g.region (k := {chip}.chip)
    (r := hashRegion xa xp l1 l2 z q) (fun _ => rfl) (fun _ => rfl) (fun _ => rfl)
    (fun _ => rfl) (fun _ => rfl) (fun _ => rfl) rfl
  constructor
  case «{yq_field}» => rfl
  case «{xq_field}» => exact hx
  case «{init_field}» => exact ⟨hinit⟩
  for_fields k < {rows}, "{gsin} @ " 0 "" =>
    exact ⟨((hg k (by decide)).polys_enabled (by decide)).secant,
      ((hg k (by decide)).polys_enabled (by decide)).ycheck⟩
  for_fields k < {rows}, "{lk} @ " 0 "" =>
    exact ((hg k (by decide)).polys_enabled (by decide)).lookup
{q_cases}

end {tag}
""".format(XA=XA, XP=XP, Z=Z, L1=L1, L2=L2, advice=columns_list(advice, "     "),
           fixed=columns_list(fixed, "     "), q_cases=q_cases,
           **{key: d[key] for key in ("tag", "shape", "chip", "FQ", "FY", "rows", "gsin", "lk",
                                      "xq_field", "yq_field", "init_field")})


def render_hash_regions(circuit, chips):
    """The text of `HashToPointRegion.lean`."""
    out = ["""-- Generated by `scripts/proofgen/merkle_complete_gen.py`. Do not edit.
module

public import Orchard.Proofs.{circuit}.Cells
public import Orchard.Proofs.{circuit}.Table
public import Orchard.Proofs.Generators.Sinsemilla
public import Halo2.Proofs.Assigning

/-!
# A region of each `hash_to_point` shape of the Merkle path of the `{circuit}` circuit

A region whose cells are columns that satisfy
`Halo2.Gadgets.Sinsemilla.HashToPoint.Gates` has the `hash_to_point` shape of its chip,
which `SinsemillaChip::hash_to_point` lays out. The cells that the chip assigns satisfy
`Gates` (`HashToPoint.assignment_gates`), so this is the step from the instruction to
its region.

`xQ` and `yQ` are the coordinates `Generators.{q}` of `Q`, which the shapes fix. In
the namespace of each chip, `hashRegion` is the region with given cells in the
columns of the chip and `yQ` in the cell of the fixed `y_Q`, and `hashRegion_shape`
proves the shape of it: the gate and the lookup of every row from `Gates.region` and
`Columns.RowGate.polys_enabled` of the library, and the `q_s2` cell of every row from
the field `q_s2` of `Gates`, each by the name of its field.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}.MerklePath
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Sinsemilla
open Halo2.Gadgets.Sinsemilla.HashToPoint Orchard.Proofs

/-- The `x`-coordinate of `Q`, which the `hash_to_point` shapes of the path fix. -/
abbrev xQ : Fp := Generators.{q}.1

/-- The `y`-coordinate of `Q`, which the `hash_to_point` shapes of the path fix. -/
abbrev yQ : Fp := Generators.{q}.2
""".format(circuit=circuit, q=chips[0]["q"])]
    out += [render_hash_region(d) for d in chips]
    out.append("""
end Orchard.Circuit.{circuit}.MerklePath
""".format(circuit=circuit))
    return "".join(out)


def render_layer(lv):
    """The cells of the `hash_layer` of one level, and their `Constraints`."""
    pa, pb, pc = lv["pieces"]
    b1, b2 = lv["checks"]
    return """
/-- The cells of the `hash_layer` of level {k}, for the cells `w` that the instruction
witnesses and the pair `left`, `right` that it hashes. -/
def layerCells_{k} (w : Merkle.HashLayer.Cells) (left right : Fp) :
    Component.«{component}».Cells Fp where
  «{pa}» := Regions.{tag}.pieceRegion w.a
  «{b1}» := Regions.shortRegion w.b1 w.b1_shifted w.b1_inv
  «{b2}» := Regions.shortRegion w.b2 w.b2_shifted w.b2_inv
  «{pb}» := Regions.{tag}.pieceRegion w.b
  «{pc}» := Regions.{tag}.pieceRegion w.c
  «{hash_name}» := {tag}.hashRegion w.xa w.xp w.lambda1 w.lambda2 w.z w.q
  «Check piece decomposition» := {tag}.decompositionRegion w {k} left right

/-- Cells that satisfy the gates of `hash_layer` for level {k} make the `hash_layer` of
level {k}. -/
theorem layerCells_{k}_constraints {{left right out : Fp}} {{w : Merkle.HashLayer.Cells}}
    (g : Merkle.HashLayer.Gates generatorTable xQ yQ {k} left right out w) :
    Component.«{component}».Constraints (layerCells_{k} w left right) where
  «{pa}» := ⟨⟩
  «{b1}» := Regions.shortRegion_shape5 g.b1_check
  «{b2}» := Regions.shortRegion_shape5 g.b2_check
  «{pb}» := ⟨⟩
  «{pc}» := ⟨⟩
  «{hash_name}» := {tag}.hashRegion_shape g.hash
  «Check piece decomposition» :=
    {{ «l {k}» := rfl, «{gate} @ 0» := {tag}.decomposition_gate g }}
{equalities}
""".format(pa=pa, pb=pb, pc=pc, b1=b1, b2=b2,
           equalities="\n".join("  «%s» := %s" % e for e in lv["equalities"]),
           **{key: lv[key] for key in ("k", "component", "tag", "hash_name", "gate")})


def render_level_regions(circuit, levels, equalities):
    """The text of `LevelRegions.lean`."""
    depth = len(levels)
    out = ["""-- Generated by `scripts/proofgen/merkle_complete_gen.py`. Do not edit.
module

public import Orchard.Proofs.Complete.{circuit}.MerklePath.HashToPointRegion
public import Orchard.Proofs.Complete.{circuit}.MerklePath.Regions

/-!
# The regions of every level of the Merkle path of the `{circuit}` circuit

The Merkle path of the circuit has {depth} levels, and the transcription states the
`hash_layer` of each as a variant of the component `{layer}`, a type
of its own, so the cells of every level are built here for each:

- `layerCells_<k>` is the cells of the `hash_layer` of level `k`, from the cells `w`
  that the instruction witnesses (`Merkle.HashLayer.Cells`) and the pair that it
  hashes: the regions of `Regions.lean`, of `HashToPointRegion.lean`, and of the shared
  `Orchard/Proofs/Complete/{circuit}/Regions.lean`, in the columns of the chip of the
  level.
- `layerCells_<k>_constraints` proves the `Constraints` of the variant of them, when
  `w` satisfies the gates of the instruction (`Merkle.HashLayer.Gates`) for the level.
- `pathCells` is the cells of the component `{root}`,
  from the nodes, the siblings, the position bits, and the swapped pairs by level, and
  the cells that the layer of each level witnesses. `pathCells_constraints` proves the
  `Constraints` of the component of them, from the gate of the conditional swap and
  the gates of the layer of every level.

Every field is proved by its name.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}.MerklePath
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Sinsemilla Halo2.Gadgets.Utilities
""".format(circuit=circuit, depth=depth, layer=HASH_LAYER, root=CALCULATE_ROOT)]
    out += [render_layer(lv) for lv in levels]
    cells, facts = [], []
    for lv in levels:
        k = lv["k"]
        cells.append("  «%s» := %s.swapRegion (node %d) (sibling %d) (bit %d) (left %d) (right %d)"
                     % (lv["swap_name"], lv["tag"], k, k, k, k, k))
        cells.append("  «%s» := layerCells_%d (cells %d) (left %d) (right %d)"
                     % (lv["layer_name"], k, k, k, k))
        facts.append("  «%s» := %s.swapRegion_shape (hswap %d (by decide))"
                     % (lv["swap_name"], lv["tag"], k))
        facts.append("  «%s» := layerCells_%d_constraints (hhash %d (by decide))"
                     % (lv["layer_name"], k, k))
    facts += ["  «%s» := %s" % e for e in equalities]
    out.append("""
/-- The cells of the path: at each level `i`, the `swap` region of the node `node i`,
the sibling `sibling i`, and the position bit `bit i`, which returns the pair `left i`,
`right i`, and the `hash_layer` of that pair with the cells `cells i`. -/
def pathCells (node sibling bit left right : ℕ → Fp) (cells : ℕ → Merkle.HashLayer.Cells) :
    Component.«{root}».Cells Fp where
{cells}

/-- Cells that satisfy, at every level, the gate of the conditional swap and the gates
of `hash_layer` from the swapped pair to the next node make the path. -/
theorem pathCells_constraints {{node sibling bit left right : ℕ → Fp}}
    {{cells : ℕ → Merkle.HashLayer.Cells}}
    (hswap : ∀ i < {depth},
      CondSwap.Swap.Constraints (node i) (sibling i) (bit i) (left i) (right i))
    (hhash : ∀ i < {depth},
      Merkle.HashLayer.Gates generatorTable xQ yQ i (left i) (right i) (node (i + 1))
        (cells i)) :
    Component.«{root}».Constraints
      (pathCells node sibling bit left right cells) where
{facts}

end Orchard.Circuit.{circuit}.MerklePath
""".format(circuit=circuit, root=CALCULATE_ROOT, depth=depth, cells="\n".join(cells),
           facts="\n".join(facts)))
    return "".join(out)


def render(circuit):
    """The text of every file that this script writes, by path."""
    path = LEAN / "Orchard" / "Circuit" / (circuit + ".lean")
    expect(path.exists(), "%s does not exist" % path)
    lines = path.read_text(encoding="utf-8").split("\n")
    levels, chips, equalities = read_path(lines)
    out = LEAN / "Orchard" / "Proofs" / "Complete" / circuit / "MerklePath"
    return {
        out / "HashToPointRegion.lean": render_hash_regions(circuit, chips),
        out / "LevelRegions.lean": render_level_regions(circuit, levels, equalities),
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
