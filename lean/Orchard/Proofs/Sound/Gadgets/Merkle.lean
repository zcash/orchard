module

public import Orchard.Proofs.Gadgets.Merkle

/-!
# The Merkle gadget computes the Merkle path of the specification

`merklePath_of_calculateRoot`: the contract of `calculate_root`
(`Halo2.Gadgets.Sinsemilla.Merkle.CalculateRoot.Contract`) over cells that hold the
bits of a position gives the `MerklePath` of the Action statement at that position,
by the relations of `Orchard/Proofs/Gadgets/Merkle.lean`. Nothing here depends on a
transcription of a circuit.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.Merkle
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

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
  refine merklePath_iff.2 (merklePath_congr_pos (fun i hi => ?_) hpath)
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
