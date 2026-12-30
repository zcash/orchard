module

public import Orchard.Proofs.Gadgets.Merkle

/-!
# The Merkle gadget computes the Merkle path of the specification

`merklePath_iff`: the path of the Action statement is the path of the library, for
the list of the 32 siblings. `merklePath_of_calculateRoot`: the contract of
`calculate_root` (`Halo2.Gadgets.Sinsemilla.Merkle.CalculateRoot.Contract`) over cells
that hold the bits of a position gives the `MerklePath` of the Action statement at
that position. Nothing here depends on a transcription of a circuit.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.Merkle
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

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

/-- The contract of `calculate_root` gives the Merkle path of the Action statement:
when the cells of the position bits hold the bits of `pos`, the root is the root of a
`MerklePath` at `pos`. -/
theorem merklePath_of_calculateRoot {params : Params} {path posBits : Vector Fp 32} {pos : ℕ}
    {leaf root : Fp} (hbits : ∀ i : Fin 32, posBits[i] = bit (pos.testBit i.val))
    (h : Sinsemilla.Merkle.CalculateRoot.Contract params.sinsemillaS params.merkleCRHQ
      path.toList posBits.toList leaf root) :
    MerklePath params path pos leaf root := by
  obtain ⟨pos', -, hlen, hb, hpath⟩ := h
  have hl : posBits.toList.length = 32 := by simp
  have hp : path.toList.length = 32 := by simp
  refine merklePath_iff.2 (Sinsemilla.Merkle.MerklePath.congr_pos (fun i hi => ?_) hpath)
  have hi32 : i < 32 := hp ▸ hi
  have hil : i < posBits.toList.length := by rw [hl]; exact hi32
  have e1 := hb i hil
  have e2 := hbits ⟨i, hi32⟩
  have e : posBits.toList[i]'hil = posBits[(⟨i, hi32⟩ : Fin 32)] := by
    simp [Vector.getElem_toList]
  rw [e, e2] at e1
  have one_ne : (1 : Fp) ≠ 0 := one_ne_zero
  cases h1 : pos.testBit i <;> cases h2 : pos'.testBit i <;>
    simp [bit, h1, h2, one_ne] at e1 ⊢

end Orchard.Proofs.Gadgets.Merkle
