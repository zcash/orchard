#!/usr/bin/env python3
"""Generates the modules that read each level of the Merkle path by name.

Usage, from the `lean` directory:

    python3 scripts/proofgen/merkle_gen.py <Circuit> <lean project root> [--check]

where `<Circuit>` is `FixedPostNu6_2`, `InsecurePreNu6_2`, or `PostNu6_3`. It reads
`Orchard/Circuit/<Circuit>.lean` and writes two modules:

- `Orchard/Proofs/<Circuit>/MerkleLevels.lean`: `merkleLevels`, the cells of every level
  of the path, from the leaf up, and `merkleSiblings` and `merklePosBits`, the cells of
  the siblings and of the position bits; and
- `Orchard/Proofs/Sound/<Circuit>/Merkle/Levels.lean`: for each variant of the component
  `sinsemilla.merkle.hash_layer`, which is one level of the path, the theorem
  `Constraints.contract` of the variant: the contract of `hash_layer` from the variant's
  `Constraints`, named so that `h.contract` finds it whichever variant `h` is of.

What is generated is only what Lean cannot state once: a transcription gives each level
of the path a component of its own type. Every lemma that the generated proofs apply is
hand-written, in `Merkle/HashToPoint.lean` and `Merkle/HashLayer.lean` of
`Orchard/Proofs/Sound/<Circuit>/`, and what is proved of the generated declarations is
hand-written in `Merkle.lean` of that directory.

The script takes every name from the transcription:

- The path: the component `sinsemilla.merkle.calculate_root`. Its children alternate
  between a region of a `swap` shape and a namespace whose component is a variant of
  `sinsemilla.merkle.hash_layer`, and each such pair is a level.
- The chip of a level: that of the shape of its `hash_to_point` region. The shapes of
  its `swap` region and the gate of its decomposition region must be those of the same
  chip (`CHIPS`).
- The level `l` that a variant fixes: the fixed cell `l <k>` of its decomposition
  shape, which must be the index of the level.

It fails with a message if it does not find what it expects. Whether what it found
states what the hand-written lemmas need is for Lean to check.

With `--check`, nothing is written: the exit code is 1 if a file on disk is not what
the transcription renders to.
"""
import os
import re
import sys

CALCULATE_ROOT = "sinsemilla.merkle.calculate_root"
HASH_LAYER = "sinsemilla.merkle.hash_layer"

# For the shape of the `hash_to_point` region of each Merkle chip: the namespace of the
# columns of its Sinsemilla chip (`Cells.lean`), the lemma of `Merkle/HashLayer.lean`
# for its gate `Decomposition check`, the name of that gate, and its `swap` shape.
CHIPS = {
    "hash_to_point": dict(
        chip="SinsemillaChip1", lemma="chip1", gate="Decomposition check", swap="swap"
    ),
    "hash_to_point #1": dict(
        chip="SinsemillaChip2", lemma="chip2", gate="Decomposition check #1", swap="swap #1"
    ),
}


def expect(cond, message):
    """Exits with `message` unless `cond` holds."""
    if not cond:
        sys.exit(f"merkle_gen.py: {message}")


def structure_fields(lines, header):
    """The fields `(name, type)` of the structure whose declaration starts with `header`."""
    starts = [i for i, line in enumerate(lines) if line.startswith(header)]
    expect(len(starts) == 1, f"expected one structure `{header}`, found {len(starts)}")
    fields = []
    for line in lines[starts[0] + 1:]:
        if not line.strip():
            break
        m = re.match(r"  «([^»]*)» : (.*)$", line)
        if m:
            fields.append((m[1], m[2]))
    return fields


def shape_of(ty):
    """The shape that the type of a region's field of a `Constraints` names."""
    m = re.match(r"Shape\.«([^»]*)» ", ty)
    return m[1] if m else None


def read_levels(lines):
    """The levels of the path, from the leaf up, each as a dictionary of its names."""
    fields = structure_fields(lines, f"structure Component.«{CALCULATE_ROOT}».Constraints ")
    children = [(name, ty) for name, ty in fields if " / " not in name]
    expect(children and len(children) % 2 == 0, "the path is not a list of pairs")
    levels = []
    for k in range(len(children) // 2):
        (swap_name, swap_ty), (layer_name, layer_ty) = children[2 * k], children[2 * k + 1]
        m = re.match(rf"Component\.«({re.escape(HASH_LAYER)}[^»]*)»\.Constraints ", layer_ty)
        expect(m, f"child `{layer_name}` of the path is not a `{HASH_LAYER}`")
        component = m[1]
        layer = dict(structure_fields(lines, f"structure Component.«{component}».Constraints "))
        hashes = [n for n, ty in layer.items() if shape_of(ty) in CHIPS]
        expect(len(hashes) == 1, f"`{component}` does not have one `hash_to_point` region")
        hash_shape = shape_of(layer[hashes[0]])
        chip = CHIPS[hash_shape]
        expect(shape_of(swap_ty) == chip["swap"], f"`{swap_name}` is not on the chip of its level")
        decomposition = shape_of(layer.get("Check piece decomposition", ""))
        expect(decomposition, f"`{component}` has no `Check piece decomposition` region")
        shape = dict(structure_fields(lines, f"structure Shape.«{decomposition}» "))
        expect(f"{chip['gate']} @ 0" in shape, f"`{decomposition}` is not on the chip of its level")
        fixes_l = shape.get(f"l {k}", "").endswith(f" = {k}")
        expect(fixes_l, f"`{decomposition}` does not fix l = {k}")
        levels.append(
            dict(
                k=k, swap_name=swap_name, layer_name=layer_name, component=component,
                hash_name=hashes[0], hash_shape=hash_shape, decomposition=decomposition, **chip,
            )
        )
    return levels


def layer_theorem(lv):
    """The contract of `hash_layer` for the variant of one level."""
    component = f"Component.«{lv['component']}»"
    hash_name = lv["hash_name"]
    return f"""/-- The `hash_layer` of level {lv['k']}. -/
theorem {component}.Constraints.contract
    {{n : {component}.Cells Fp}}
    (h : {component}.Constraints n)
    {{params : Params}} (consts : MerkleConstants params) :
    Merkle.HashLayer.Contract params.sinsemillaS params.merkleCRHQ {lv['k']}
      (Cell.«{lv['decomposition']}».«left» n.«Check piece decomposition»)
      (Cell.«{lv['decomposition']}».«right» n.«Check piece decomposition»)
      (Cell.«{lv['hash_shape']}».«x_a #51» n.«{hash_name}») :=
  hash_layer_contract (k := {lv['chip']}.chip) (l := {lv['k']}) (by norm_num)
    (h.«{hash_name}».contract consts)
    (.{lv['lemma']} h.«Check piece decomposition».«{lv['gate']} @ 0»)
    h.«Check piece decomposition».«l {lv['k']}» h.«b_1» h.«b_2»
    h.«{hash_name} / z_0 (copy of message piece)»
    h.«{hash_name} / z_0 (copy of message piece) #1»
    h.«{hash_name} / z_0 (copy of message piece) #2»
    h.«Check piece decomposition / copy a» h.«Check piece decomposition / copy b»
    h.«Check piece decomposition / copy c» h.«Check piece decomposition / z1_a»
    h.«Check piece decomposition / z1_b» h.«Check piece decomposition / b_1»
    h.«Check piece decomposition / b_2»
"""


def render_contracts(circuit, levels):
    """The text of `Sound/<Circuit>/Merkle/Levels.lean`."""
    out = [f"""-- Generated by `scripts/proofgen/merkle_gen.py`. Do not edit.
module

public import Orchard.Proofs.Sound.{circuit}.Merkle.HashLayer

/-!
# The levels of the Merkle path of the `{circuit}` circuit

The Merkle path of the circuit has {len(levels)} levels. The transcription states the
`hash_layer` of each as a variant of the component `{HASH_LAYER}`, a
type of its own, so what is said of every level is said here of each:
`Constraints.contract` of each variant proves the contract of the `hash_layer` of its
level from the variant's `Constraints` (so `h.contract`, whichever variant `h` is
of), by `hash_layer_contract` of `HashLayer.lean`, over the
cells `left` and `right` of its decomposition region and the cell of the hash's
output.

Every hypothesis is a field of a `Constraints`, read by its name.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Sinsemilla
open Orchard.Spec Orchard.Proofs
"""]
    out += [layer_theorem(lv) for lv in levels]
    out.append(f"""end Orchard.Circuit.{circuit}
""")
    return "\n".join(out)


def render_cells(circuit, levels):
    """The text of `<Circuit>/MerkleLevels.lean`."""
    cells = ",\n   ".join(
        f"Shape.«{lv['swap']}».levelCells n.«{lv['swap_name']}» "
        f"n.«{lv['layer_name']}».«{lv['hash_name']}»"
        for lv in levels
    )
    return f"""-- Generated by `scripts/proofgen/merkle_gen.py`. Do not edit.
module

public import Orchard.Proofs.{circuit}.Cells

/-!
# The cells of the Merkle path of the `{circuit}` circuit

The Merkle path of the circuit has {len(levels)} levels, each a `swap` region and a
namespace of a variant of the component `{HASH_LAYER}`.
`merkleLevels` is the cells of every level, from the leaf up, over the cells of the
component `{CALCULATE_ROOT}`, by `levelCells` of `Cells.lean`.
`merkleSiblings` and `merklePosBits` are the cells that hold the siblings of the path
and the bits of the position.
-/

@[expose] public section

namespace Orchard.Circuit.{circuit}
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta
open Halo2.Gadgets.Sinsemilla.Merkle.CalculateRoot (LevelCells)

/-- The cells of each level of the path, from the leaf up. -/
def merkleLevels (n : Component.«{CALCULATE_ROOT}».Cells Fp) : List LevelCells :=
  [{cells}]

/-- The cells that hold the siblings of the path: the `witness b` cell of each `swap`
region, from the leaf up. -/
def merkleSiblings (n : Component.«{CALCULATE_ROOT}».Cells Fp) : List Fp :=
  (merkleLevels n).map (·.sibling)

/-- The cells that hold the bits of the position: the `swap` cell of each `swap`
region, from the leaf up. -/
def merklePosBits (n : Component.«{CALCULATE_ROOT}».Cells Fp) : List Fp :=
  (merkleLevels n).map (·.bit)

end Orchard.Circuit.{circuit}
"""


def main():
    args = [a for a in sys.argv[1:] if a != "--check"]
    expect(len(args) == 2, "usage: merkle_gen.py <Circuit> <lean project root> [--check]")
    circuit, root = args
    with open(os.path.join(root, "Orchard", "Circuit", circuit + ".lean")) as f:
        lines = f.read().split("\n")
    levels = read_levels(lines)
    proofs = os.path.join(root, "Orchard", "Proofs")
    rendered = {
        os.path.join(proofs, circuit, "MerkleLevels.lean"): render_cells(circuit, levels),
        os.path.join(proofs, "Sound", circuit, "Merkle", "Levels.lean"):
            render_contracts(circuit, levels),
    }
    if "--check" in sys.argv[1:]:
        stale = [path for path, text in rendered.items()
                 if not os.path.exists(path) or open(path).read() != text]
        if stale:
            sys.exit("merkle_gen.py: not what the transcription renders to: " + ", ".join(stale))
        return
    for path, text in rendered.items():
        with open(path, "w") as f:
            f.write(text)
        print(f"wrote {path}")


if __name__ == "__main__":
    main()
