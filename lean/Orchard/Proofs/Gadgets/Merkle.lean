module

public import Orchard.Spec.Action
public import Halo2.Gadgets.Sinsemilla.Merkle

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
- `merklePath_iff`: the path of the specification is the path of the library, for the
  list of the 32 siblings;
- `MerkleLevel.eq_merkleCRH`: the conditions under which a level is
  `MerkleCRH^Orchard` of the specification.

`merklePath_of_calculateRoot`, in `Orchard/Proofs/Sound/Gadgets/Merkle.lean`, derives
the path of the specification from the contract of `calculate_root`.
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

/-- The path of the Action statement is the path of the library of depth 32, for the
generators of `params` and the list of the siblings. -/
theorem merklePath_iff {params : Params} {path : Vector Fp 32} {pos : ℕ} {leaf root : Fp} :
    MerklePath params path pos leaf root ↔
      Sinsemilla.Merkle.MerklePath params.sinsemillaS params.merkleCRHQ path.toList pos
        leaf root := by
  have hlen : path.toList.length = 32 := by simp
  constructor
  · rintro ⟨node, h0, hr, hs⟩
    refine ⟨node, h0, by rw [hlen]; exact hr, fun i h => ?_⟩
    have key := hs ⟨i, hlen ▸ h⟩
    have e : path.toList[i] = path[(⟨i, hlen ▸ h⟩ : Fin 32)] := by
      simp [Vector.getElem_toList]
    rw [e]
    exact key
  · rintro ⟨node, h0, hr, hs⟩
    refine ⟨node, h0, by rw [← hlen]; exact hr, fun i => ?_⟩
    have key := hs i.val (by rw [hlen]; exact i.isLt)
    have e : path.toList[i.val]'(by rw [hlen]; exact i.isLt) = path[i] := by
      simp [Vector.getElem_toList]
    rw [e] at key
    exact key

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

end Orchard.Proofs.Gadgets.Merkle
