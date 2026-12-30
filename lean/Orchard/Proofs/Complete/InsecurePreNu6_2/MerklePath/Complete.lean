-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/MerklePath/Complete.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Data.List.GetD
public import Orchard.Proofs.Complete.InsecurePreNu6_2.MerklePath.LevelRegions
public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Orchard.Proofs.InsecurePreNu6_2.MerkleLevels
public import Orchard.Proofs.Hypotheses

/-!
# The Merkle path of the `InsecurePreNu6_2` circuit is satisfiable

The converse of `Orchard/Proofs/Sound/InsecurePreNu6_2/Merkle.lean`: for every leaf,
every path of 32 siblings, and every position there are cells of the component
`sinsemilla.merkle.calculate_root`, the child `Merkle path` of the circuit, that
satisfy its `Constraints`, provided that the Sinsemilla hash of every level is a
point.

- `MerklePathInterface` states the cells of the component that the rest of the
  circuit reads: the cell that the first swap copies the leaf to, the cells of the
  siblings and of the position bits that the swaps witness (`merkleSiblings` and
  `merklePosBits` of `MerkleLevels.lean`), and the cell of the root, the output of
  the last hash.
- `merklePath_complete` is the statement, for a path that is a `MerklePathDefined`
  of `Orchard/Proofs/Hypotheses.lean`: the hypothesis gives 255-bit encodings of the
  pair of each level, which need not be the canonical ones, and says that no hash is
  `⊥`, the one exceptional case. `Merkle.CalculateRoot.complete_of_pos` of the halo2
  library gives the cells that each level witnesses, and `pathCells` of
  `LevelRegions.lean` is the regions that hold them.
- `MerklePathInterface.view_path`, `MerklePathInterface.view_pos`, and
  `MerklePathInterface.view_root` restate the interface over the declared values of
  an assignment to the circuit whose `Merkle path` is such cells.

The one hypothesis about constants is `MerkleConstants params`: the lookup table holds
the Sinsemilla generators, and the coordinates that the `hash_to_point` regions fix
are those of `Q("z.cash:Orchard-MerkleCRH")`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Sinsemilla
open Orchard.Spec Orchard.Proofs

/-- The cells of the Merkle path that the rest of the circuit reads, for a leaf, the
siblings `path`, the position `pos`, and a root. -/
structure MerklePathInterface (path : Vector Fp 32) (pos : ℕ) (leaf root : Fp)
    (cells : Component.«sinsemilla.merkle.calculate_root».Cells Fp) : Prop where
  /-- The cell that the first swap copies the leaf to holds the leaf. -/
  leaf : Cell.«swap».«copy a» cells.«node position #0» = leaf
  /-- The `witness b` cells of the 32 swaps hold the siblings, from the leaf up. -/
  siblings : merkleSiblings cells = path.toList
  /-- The `swap` cells of the 32 swaps hold the bits of the position, least significant
  first. -/
  posBits : merklePosBits cells = (List.range 32).map fun i => bit (pos.testBit i)
  /-- The output of the last hash holds the root. -/
  root : Cell.«hash_to_point #1».«x_a #51»
    cells.«MerkleCRH(31, left, right)».«hash at l = 31» = root

/-- The Merkle path is satisfiable for every leaf, every path of 32 siblings, and
every position whose levels all have hashes that are points: there are cells of the
component that satisfy its `Constraints`, in which the first swap starts from the
leaf, the swaps witness the siblings `path` and the bits of `pos`, and the output of
the last hash is the root. -/
theorem merklePath_complete {params : Params} (consts : MerkleConstants params)
    {path : Vector Fp 32} {pos : ℕ} {leaf root : Fp}
    (hdef : Complete.MerklePathDefined params path pos leaf root) :
    ∃ cells : Component.«sinsemilla.merkle.calculate_root».Cells Fp,
      Component.«sinsemilla.merkle.calculate_root».Constraints cells ∧
        MerklePathInterface path pos leaf root cells := by
  obtain ⟨node, h0, h32, level⟩ := hdef
  have hlen : path.toList.length = 32 := by simp
  have hlevel : ∀ (i : ℕ) (h : i < path.toList.length),
      Merkle.MerkleLevelDefined params.sinsemillaS params.merkleCRHQ i
        (if pos.testBit i then path.toList[i] else node i)
        (if pos.testBit i then node i else path.toList[i])
        (node (i + 1)) := by
    intro i h
    have e : path.toList[i] = path[(⟨i, hlen ▸ h⟩ : Fin 32)] := by
      simp [Vector.getElem_toList]
    rw [e]
    exact level ⟨i, hlen ▸ h⟩
  obtain ⟨left, right, cells, g⟩ :=
    Merkle.CalculateRoot.complete_of_pos (T := generatorTable) (fullGeneratorTable consts.table)
      (by rw [hlen]; decide) hlevel
  have hx : (coords params.merkleCRHQ).1 = MerklePath.xQ := congrArg Prod.fst consts.merkleCRHQ
  have hy : (coords params.merkleCRHQ).2 = MerklePath.yQ := congrArg Prod.snd consts.merkleCRHQ
  rw [hx, hy] at g
  refine ⟨MerklePath.pathCells node (fun i => path.toList.getD i 0)
      (fun i => if pos.testBit i then 1 else 0) left right cells,
    MerklePath.pathCells_constraints (fun i hi => ?_)
      (fun i hi => g.hash i (lt_of_lt_of_eq hi hlen.symm)),
    h0, Merkle.map_range_getD hlen, rfl, ((g.hash 31 (by rw [hlen]; decide)).out).symm.trans h32⟩
  have h : i < path.toList.length := lt_of_lt_of_eq hi hlen.symm
  have e := g.swap i h (by rw [List.length_map, List.length_range]; exact h)
  rw [List.getElem_map, List.getElem_range] at e
  rw [List.getD_eq_getElem _ 0 h]
  exact e

namespace MerklePathInterface

variable {path : Vector Fp 32} {pos : ℕ} {leaf root : Fp} {c : Action.Cells Fp}
  {instances : Nat → Nat → Fp}

/-- The declared path of an assignment whose Merkle path has the interface is the
siblings. -/
theorem view_path (h : MerklePathInterface path pos leaf root c.«Merkle path») :
    (view c instances).witness.path = path :=
  Vector.toList_inj.1 h.siblings

/-- The declared position cells of an assignment whose Merkle path has the interface
hold the bits of the position. -/
theorem view_pos (h : MerklePathInterface path pos leaf root c.«Merkle path») :
    Bits pos (view c instances).witness.pos := by
  intro i
  have e : (view c instances).witness.pos.toList =
      (List.range 32).map fun i => bit (pos.testBit i) := h.posBits
  have e' := congrArg (fun l : List Fp => l[i.val]?) e
  simpa [i.isLt] using e'

/-- The declared root of an assignment whose Merkle path has the interface is the
root. -/
theorem view_root (h : MerklePathInterface path pos leaf root c.«Merkle path») :
    (view c instances).intermediate.root = root :=
  h.root

end MerklePathInterface

end Orchard.Circuit.InsecurePreNu6_2
