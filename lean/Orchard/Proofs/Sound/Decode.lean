module

public import Orchard.Proofs.Sound.Facts
public import Halo2.Gadgets.Ecc.MulFixed.Sound
import Halo2.Proofs.Axioms

/-!
# From constrained cells to a typed auxiliary input

A circuit holds a point as two field elements, a value as one, and a scalar as 85
windows. This file shows that cells constrained as `WellTyped` says are the
encoding of an `AuxiliaryInput`, and that they hold at most one
(`View.Decodes.unique`).
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-! ## Integers from their digits -/

/-- Cells that each hold a 3-bit window hold the windows of a 255-bit integer. -/
theorem exists_windows {cells : Vector Fp 85} (h : AreWindows cells) :
    ∃ n : Fin (2 ^ 255), Windows n cells := by
  choose k hk hc using h
  obtain ⟨n, hn, hd⟩ := MulFixed.exists_digits 8 85 (fun i => if hi : i < 85 then k ⟨i, hi⟩ else 0)
    (fun i => by
      by_cases hi : i < 85
      · simpa only [hi, dite_true] using hk ⟨i, hi⟩
      · simp only [hi, dite_false]
        norm_num)
  refine ⟨⟨n, lt_of_lt_of_eq hn (by norm_num)⟩, fun i => ?_⟩
  have := hd i.val i.isLt
  simp only [i.isLt, dite_true, Fin.eta] at this
  rw [hc i, this]

/-- Cells that each hold a bit hold the bits of a 32-bit integer. -/
theorem exists_bits {cells : Vector Fp 32} (h : ∀ i : Fin 32, cells[i] = 0 ∨ cells[i] = 1) :
    ∃ n : Fin (2 ^ 32), Bits n cells := by
  classical
  obtain ⟨n, hn, hd⟩ := MulFixed.exists_digits 2 32
    (fun i => if hi : i < 32 then (if cells[(⟨i, hi⟩ : Fin 32)] = 1 then 1 else 0) else 0)
    (fun i => by split_ifs <;> norm_num)
  refine ⟨⟨n, hn⟩, fun i => ?_⟩
  have := hd i.val i.isLt
  simp only [i.isLt, dite_true, Fin.eta] at this
  rw [Nat.testBit_eq_decide_div_mod_eq, this]
  rcases h i with h0 | h1
  · simp [bit, h0]
  · simp [bit, h1]

/-! ## Decoding -/

/-- Witnesses constrained to the types of the auxiliary input hold one. -/
theorem exists_aux {v : View} (h : WellTyped v) : ∃ aux, v.Decodes aux := by
  obtain ⟨gdOld, hgdOld0, hgdOld⟩ := exists_point_of_onCurve h.gdOld
  obtain ⟨pkdOld, hpkdOld0, hpkdOld⟩ := exists_point_of_onCurve h.pkdOld
  obtain ⟨ak, hak0, hak⟩ := exists_point_of_onCurve h.ak
  obtain ⟨gdNew, hgdNew0, hgdNew⟩ := exists_point_of_onCurve h.gdNew
  obtain ⟨pkdNew, hpkdNew0, hpkdNew⟩ := exists_point_of_onCurve h.pkdNew
  obtain ⟨cmOld, hcmOld⟩ : ∃ P : Point, coords P = v.witness.cmOld := by
    rcases h.cmOld with hc | hc
    · obtain ⟨P, -, hP⟩ := exists_point_of_onCurve hc
      exact ⟨P, hP⟩
    · exact ⟨0, hc.symm⟩
  obtain ⟨vOld, hvOldLt, hvOld⟩ := h.vOld
  obtain ⟨vNew, hvNewLt, hvNew⟩ := h.vNew
  obtain ⟨pos, hpos⟩ := exists_bits h.pos
  obtain ⟨rcmOld, hrcmOld⟩ := exists_windows h.rcmOld
  obtain ⟨alpha, halpha⟩ := exists_windows h.alpha
  obtain ⟨rivk, hrivk⟩ := exists_windows h.rivk
  obtain ⟨rcmNew, hrcmNew⟩ := exists_windows h.rcmNew
  obtain ⟨rcv, hrcv⟩ := exists_windows h.rcv
  exact
    ⟨{ path := v.witness.path
       pos := pos
       gdOld := ⟨gdOld, hgdOld0⟩
       pkdOld := ⟨pkdOld, hpkdOld0⟩
       vOld := ⟨vOld, hvOldLt⟩
       rhoOld := v.witness.rhoOld
       psiOld := v.witness.psiOld
       rcmOld := rcmOld
       cmOld := cmOld
       alpha := alpha
       ak := ⟨ak, hak0⟩
       nk := v.witness.nk
       rivk := rivk
       gdNew := ⟨gdNew, hgdNew0⟩
       pkdNew := ⟨pkdNew, hpkdNew0⟩
       vNew := ⟨vNew, hvNewLt⟩
       psiNew := v.witness.psiNew
       rcmNew := rcmNew
       rcv := rcv },
     { path := rfl
       pos := hpos
       gdOld := hgdOld.symm
       pkdOld := hpkdOld.symm
       vOld := hvOld
       rhoOld := rfl
       psiOld := rfl
       rcmOld := hrcmOld
       cmOld := hcmOld.symm
       alpha := halpha
       ak := hak.symm
       nk := rfl
       rivk := hrivk
       gdNew := hgdNew.symm
       pkdNew := hpkdNew.symm
       vNew := hvNew
       psiNew := rfl
       rcmNew := hrcmNew
       rcv := hrcv }⟩

/-! ## The witnesses hold at most one auxiliary input -/

/-- Cells hold the windows of at most one 255-bit integer. -/
theorem Windows.unique {n n' : Fin (2 ^ 255)} {cells : Vector Fp 85}
    (h : Windows n cells) (h' : Windows n' cells) : n = n' := by
  have lt : ∀ m : Fin (2 ^ 255), (m : ℕ) < 8 ^ 85 := fun m =>
    lt_of_lt_of_eq m.isLt (by norm_num)
  exact Fin.ext (MulFixed.scalar_unique (lt n) (lt n') fun w hw =>
    (h ⟨w, hw⟩).symm.trans (h' ⟨w, hw⟩))

/-- Cells hold the bits of at most one 32-bit integer. -/
theorem Bits.unique {n n' : Fin (2 ^ 32)} {cells : Vector Fp 32}
    (h : Bits n cells) (h' : Bits n' cells) : n = n' := by
  have high : ∀ (m : Fin (2 ^ 32)) (i : ℕ), 32 ≤ i → (m : ℕ).testBit i = false := fun m i hi =>
    Nat.testBit_lt_two_pow (lt_of_lt_of_le m.isLt (Nat.pow_le_pow_right (by norm_num) hi))
  refine Fin.ext (Nat.eq_of_testBit_eq fun i => ?_)
  by_cases hi : i < 32
  · have e : bit ((n : ℕ).testBit i) = bit ((n' : ℕ).testBit i) :=
      (h ⟨i, hi⟩).symm.trans (h' ⟨i, hi⟩)
    cases hn : (n : ℕ).testBit i <;> cases hn' : (n' : ℕ).testBit i <;>
      simp [hn, hn', bit] at e ⊢
  · rw [high n i (by omega), high n' i (by omega)]

/-- A field element is the cast of at most one 64-bit value. -/
theorem value_unique {n n' : Fin (2 ^ 64)} {cell : Fp}
    (h : cell = ((n : ℕ) : Fp)) (h' : cell = ((n' : ℕ) : Fp)) : n = n' := by
  have lt : ∀ m : Fin (2 ^ 64), (m : ℕ) < p := fun m =>
    lt_trans m.isLt (by norm_num [p])
  exact Fin.ext (natCast_inj_of_lt (lt n) (lt n') (h.symm.trans h'))

/-- Coordinates are those of at most one point other than the identity. -/
theorem pointStar_unique {P P' : PointStar} {cells : Fp × Fp}
    (h : cells = coords P) (h' : cells = coords P') : P = P' :=
  Subtype.ext (coords_injective (h.symm.trans h'))

/-- The witnesses of a circuit hold at most one auxiliary input. -/
theorem View.Decodes.unique {v : View} {aux aux' : AuxiliaryInput}
    (h : v.Decodes aux) (h' : v.Decodes aux') : aux = aux' := by
  obtain ⟨path, pos, gdOld, pkdOld, vOld, rhoOld, psiOld, rcmOld, cmOld, alpha, ak, nk, rivk,
    gdNew, pkdNew, vNew, psiNew, rcmNew, rcv⟩ := aux
  obtain ⟨path', pos', gdOld', pkdOld', vOld', rhoOld', psiOld', rcmOld', cmOld', alpha', ak',
    nk', rivk', gdNew', pkdNew', vNew', psiNew', rcmNew', rcv'⟩ := aux'
  obtain rfl : path = path' := h.path.symm.trans h'.path
  obtain rfl : pos = pos' := h.pos.unique h'.pos
  obtain rfl : gdOld = gdOld' := pointStar_unique h.gdOld h'.gdOld
  obtain rfl : pkdOld = pkdOld' := pointStar_unique h.pkdOld h'.pkdOld
  obtain rfl : vOld = vOld' := value_unique h.vOld h'.vOld
  obtain rfl : rhoOld = rhoOld' := h.rhoOld.symm.trans h'.rhoOld
  obtain rfl : psiOld = psiOld' := h.psiOld.symm.trans h'.psiOld
  obtain rfl : rcmOld = rcmOld' := h.rcmOld.unique h'.rcmOld
  obtain rfl : cmOld = cmOld' := coords_injective (h.cmOld.symm.trans h'.cmOld)
  obtain rfl : alpha = alpha' := h.alpha.unique h'.alpha
  obtain rfl : ak = ak' := pointStar_unique h.ak h'.ak
  obtain rfl : nk = nk' := h.nk.symm.trans h'.nk
  obtain rfl : rivk = rivk' := h.rivk.unique h'.rivk
  obtain rfl : gdNew = gdNew' := pointStar_unique h.gdNew h'.gdNew
  obtain rfl : pkdNew = pkdNew' := pointStar_unique h.pkdNew h'.pkdNew
  obtain rfl : vNew = vNew' := value_unique h.vNew h'.vNew
  obtain rfl : psiNew = psiNew' := h.psiNew.symm.trans h'.psiNew
  obtain rfl : rcmNew = rcmNew' := h.rcmNew.unique h'.rcmNew
  obtain rfl : rcv = rcv' := h.rcv.unique h'.rcv
  rfl

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms View.Decodes.unique

end Orchard.Proofs
