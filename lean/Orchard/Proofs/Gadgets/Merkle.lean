module

public import Orchard.Spec.Action
public import Halo2.Gadgets.Sinsemilla.Merkle
import Halo2.Proofs.Axioms

/-!
# The Merkle path of the specification and the Merkle gadget

The Merkle chip of `halo2_gadgets` is specified and proved in
`Halo2.Gadgets.Sinsemilla.Merkle`, over the generators `S` and `Q` that a circuit
fixes and for a path of any depth: `Sinsemilla.Merkle.MerkleLevel` is what one
`hash_layer` establishes, `Sinsemilla.Merkle.MerklePath` is a path of such layers, and
`Sinsemilla.Merkle.CalculateRoot.Contract` is what `calculate_root` provides.

The Action statement has its own `MerkleLevel` and `MerklePath`, over the constants
`params` and for the depth 32 of the Orchard note commitment tree. This file relates
the two, and nothing here depends on a transcription of a circuit:

- `merkleLevel_iff`: the level of the specification is the level of the library, for
  the generators `params.sinsemillaS` and `params.merkleCRHQ`;
- `MerkleLevel.eq_merkleCRH`: the conditions under which a level is
  `MerkleCRH^Orchard` of the specification.
- `MerklePath.eq_merkleRoot`: the conditions under which a path is `merkleRoot` of
  the specification.

`Orchard/Proofs/Sound/Gadgets/Merkle.lean` relates the paths of the two
(`merklePath_iff`), and derives the path of the specification from the contract of
`calculate_root` (`merklePath_of_calculateRoot`).
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.Merkle
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-- The level of the Action statement is the level of the library, for the
generators of `params`. -/
theorem merkleLevel_iff {params : Params} {l : ℕ} {left right out : Fp} :
    MerkleLevel params l left right out ↔
      Sinsemilla.Merkle.MerkleLevel params.sinsemillaS params.merkleCRHQ l left right out :=
  Iff.rfl

/-- A path of the library depends on the position only through the bits below its
depth. This lemma is about the library's `MerklePath` alone and should move to
`Halo2.Gadgets.Sinsemilla.Merkle`. -/
theorem merklePath_congr_pos {S : ℕ → Point} {Q : Point} {path : List Fp} {pos pos' : ℕ}
    {leaf root : Fp} (hpos : ∀ i < path.length, pos.testBit i = pos'.testBit i)
    (h : Sinsemilla.Merkle.MerklePath S Q path pos leaf root) :
    Sinsemilla.Merkle.MerklePath S Q path pos' leaf root := by
  obtain ⟨node, h0, hr, hs⟩ := h
  refine ⟨node, h0, hr, fun i hi => ?_⟩
  rw [← hpos i hi]
  exact hs i hi

/-- A level is `MerkleCRH^Orchard` of the specification, when neither input has a
second 255-bit encoding and the hash is not `⊥`. -/
theorem MerkleLevel.eq_merkleCRH {params : Params} {l : ℕ} {left right out : Fp}
    (h : MerkleLevel params l left right out) (hl : l ≤ 31)
    (hleft : 2 ^ 255 ≤ left.val + p) (hright : 2 ^ 255 ≤ right.val + p)
    (hne : Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
      (i2lebsp 10 l ++ i2lebsp 255 left.val ++ i2lebsp 255 right.val) ≠ none) :
    out = merkleCRH params (31 - l) left right := by
  have e : 31 - (31 - l) = l := by omega
  unfold merkleCRH
  rw [e]
  cases hP : Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
      (i2lebsp 10 l ++ i2lebsp 255 left.val ++ i2lebsp 255 right.val) with
  | none => exact absurd hP hne
  | some P =>
    exact Sinsemilla.Merkle.MerkleLevel.eq_crh (merkleLevel_iff.1 h) hleft hright
      (by unfold Sinsemilla.Merkle.crh; rw [hP]; rfl)

/-- A path is `merkleRoot` of the specification when, at every level, neither input
has a second 255-bit encoding and the hash is not `⊥`: the nodes of the path are then
the nodes that the specification computes. -/
theorem MerklePath.eq_merkleRoot {params : Params} {path : Vector Fp 32} {pos : ℕ}
    {leaf root : Fp} {node : ℕ → Fp} (h0 : node 0 = leaf) (h32 : node 32 = root)
    (hs : ∀ i : Fin 32,
      MerkleLevel params i.val
        (if pos.testBit i.val then path[i] else node i.val)
        (if pos.testBit i.val then node i.val else path[i])
        (node (i.val + 1)))
    (hc : ∀ i : Fin 32,
      2 ^ 255 ≤ (if pos.testBit i.val then path[i] else node i.val).val + p ∧
      2 ^ 255 ≤ (if pos.testBit i.val then node i.val else path[i]).val + p ∧
      Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
        (i2lebsp 10 i.val ++
          i2lebsp 255 (if pos.testBit i.val then path[i] else node i.val).val ++
          i2lebsp 255 (if pos.testBit i.val then node i.val else path[i]).val) ≠ none) :
    root = merkleRoot params path pos leaf := by
  let f : Fp → Fin 32 → Fp := fun n i =>
    if pos.testBit i.val then merkleCRH params (31 - i.val) path[i] n
    else merkleCRH params (31 - i.val) n path[i]
  have step : ∀ i : Fin 32, node (i.val + 1) = f (node i.val) i := by
    intro i
    obtain ⟨hl, hr, hne⟩ := hc i
    have e := MerkleLevel.eq_merkleCRH (hs i) (by omega) hl hr hne
    simp only [f]
    split_ifs with hb <;> simp only [hb] at e <;> exact e
  have key : ∀ k (hk : k ≤ 32), node k = ((List.finRange 32).take k).foldl f leaf := by
    intro k
    induction k with
    | zero => intro _; simpa using h0
    | succ k ih =>
      intro hk
      have hlt : k < 32 := by omega
      rw [List.take_add_one, List.foldl_append, ← ih (by omega),
        List.getElem?_eq_getElem (by simpa using hlt)]
      simp [step ⟨k, hlt⟩]
  rw [← h32, key 32 le_rfl, List.take_of_length_le (by simp)]
  rfl

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms MerkleLevel.eq_merkleCRH MerklePath.eq_merkleRoot

end Orchard.Proofs.Gadgets.Merkle
