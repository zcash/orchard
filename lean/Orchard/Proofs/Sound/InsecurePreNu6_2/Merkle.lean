-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Merkle.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.InsecurePreNu6_2.MerkleLevels
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Merkle.Levels
public import Orchard.Proofs.Sound.Gadgets.Merkle

/-!
# The Merkle path of the `InsecurePreNu6_2` circuit

The Merkle gadget of the circuit is one call of `MerklePath::calculate_root` for a
path of depth 32, which the transcription states as the component
`sinsemilla.merkle.calculate_root`, the child `Merkle path` of the circuit. Each level
is a conditional swap and a `hash_layer`. The cells of the levels (`merkleLevels`,
`merkleSiblings`, and `merklePosBits`) are in
`Orchard/Proofs/InsecurePreNu6_2/MerkleLevels.lean`.

Over the `Constraints` of the component alone:

- `level` proves the library's `Sinsemilla.Merkle.CalculateRoot.Level` of each level
  of `merkleLevels`, by the contract of its `swap` region and the contract of its
  `hash_layer` (`Levels.lean`, which `scripts/proofgen/merkle_gen.py` generates), and
  `level_next` is the equality that copies the output of each level to the node that
  the next starts from;
- `contract` is the contract of `calculate_root` that follows, by the library's
  `Level.path`: its roles are the cell that the first swap copies the leaf to, the cell
  of the root (the output of the last hash), and the cells that each level's swap
  witnesses, the sibling (`merkleSiblings`) and the position bit (`merklePosBits`).

Of the circuit:

- `wellTyped_pos`: each declared position cell is a bit, by the gate of its swap;
- `merkle_path`: the declared root is the root of a path of `MerkleLevel`s from
  `Extract_ℙ(cm_old)`. See `Orchard.Proofs.Gadgets.Merkle` for how the contract gives
  the `MerklePath` of the specification, and for how that differs from `merkleRoot`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Orchard.Spec Orchard.Proofs
open Halo2.Gadgets.Sinsemilla.Merkle.CalculateRoot (Level)

namespace Component.«sinsemilla.merkle.calculate_root».Constraints

variable {n : Component.«sinsemilla.merkle.calculate_root».Cells Fp}

/-- Each level of the path: the contract of its swap, and the contract of its
`hash_layer` over the pair that the swap returns. -/
theorem level (h : Component.«sinsemilla.merkle.calculate_root».Constraints n)
    {params : Params} (consts : MerkleConstants params) :
    ∀ (i : ℕ) (hi : i < (merkleLevels n).length),
      Level params.sinsemillaS params.merkleCRHQ i (merkleLevels n)[i] := by
  intro i hi
  have hi : i < 32 := hi
  interval_cases i
  each_field s := h "node position #" 0 "", m := h "MerkleCRH(" 0 ", left, right)",
      el := h "MerkleCRH(" 0 ", left, right) / Check piece decomposition / left",
      er := h "MerkleCRH(" 0 ", left, right) / Check piece decomposition / right" =>
    exact .of_copies s.contract (m.contract consts) el er

/-- The output of each level is the node that the next starts from. -/
theorem level_next (h : Component.«sinsemilla.merkle.calculate_root».Constraints n) :
    ∀ (i : ℕ) (hi : i + 1 < (merkleLevels n).length),
      (merkleLevels n)[i + 1].node = (merkleLevels n)[i].out := by
  intro i hi
  have hi : i < 31 := Nat.lt_pred_iff.2 hi
  interval_cases i
  each_field e := h "node position #" 1 " / copy a" => exact e

/-- The call of `calculate_root`: the output of the last hash is the root of a Merkle
path of the library, of depth 32, from the node that the first swap starts from, with
the siblings and the position that the swap regions witness. -/
theorem contract (h : Component.«sinsemilla.merkle.calculate_root».Constraints n)
    {params : Params} (consts : MerkleConstants params) :
    Merkle.CalculateRoot.Contract params.sinsemillaS params.merkleCRHQ
      (merkleSiblings n) (merklePosBits n) (Cell.«swap».«copy a» n.«node position #0»)
      (Cell.«hash_to_point #1».«x_a #51» n.«MerkleCRH(31, left, right)».«hash at l = 31») :=
  Level.path (Ls := merkleLevels n) (Nat.succ_pos 31) rfl (level h consts) (level_next h)

end Component.«sinsemilla.merkle.calculate_root».Constraints

/-- The circuit constrains each declared position cell to be a bit. -/
theorem wellTyped_pos {c : Action.Cells Fp} {instances : Nat → Nat → Fp}
    (h : Action c instances) (i : Fin 32) :
    (view c instances).witness.pos[i] = 0 ∨ (view c instances).witness.pos[i] = 1 := by
  have hm := h.«Merkle path»
  obtain ⟨i, hi⟩ := i
  interval_cases i
  each_field s := hm "node position #" 0 "" => exact s.contract.imp And.left And.left

/-- The leaf is the `x`-coordinate of the witnessed `cm_old`. -/
theorem merkle_leaf {c : Action.Cells Fp} {instances : Nat → Nat → Fp}
    (h : Action c instances) :
    Cell.«swap».«copy a» c.«Merkle path».«node position #0» =
      (view c instances).witness.cmOld.1 :=
  h.«Merkle path / node position #0 / copy a»

/-- The Merkle gadget: the declared root is the root of a path of `MerkleLevel`s
from `Extract_ℙ(cm_old)`, with the siblings and the position of the auxiliary input
that the witnesses hold. -/
theorem merkle_path {params : Params} (consts : MerkleConstants params)
    {c : Action.Cells Fp} {instances : Nat → Nat → Fp} (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      MerklePath params aux.path aux.pos (extract aux.cmOld)
        (view c instances).intermediate.root := by
  intro aux hd
  have key := h.«Merkle path».contract consts
  rw [(merkle_leaf h).trans (congrArg Prod.fst hd.cmOld)] at key
  rw [← hd.path]
  exact Gadgets.Merkle.merklePath_of_calculateRoot
    (posBits := (view c instances).witness.pos) hd.pos key

end Orchard.Circuit.InsecurePreNu6_2
