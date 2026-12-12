module

public import Orchard.Proofs.Sound.Facts

/-!
# From constrained cells to a typed auxiliary input

A circuit holds a point as two field elements, a value as one, and a scalar as 85
windows. This file shows that cells constrained as `WellTyped` says are the
encoding of an `AuxiliaryInput`.
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-! ## Integers from their digits -/

/-- Any `m` digits in base `b` are the low digits of an integer below `b ^ m`. -/
theorem exists_digits (b : ℕ) (m : ℕ) : ∀ f : ℕ → ℕ, (∀ i, f i < b) →
    ∃ n, n < b ^ m ∧ ∀ i, i < m → n / b ^ i % b = f i := by
  induction m with
  | zero => exact fun f _ => ⟨0, by simp, fun i hi => absurd hi (Nat.not_lt_zero i)⟩
  | succ m ih =>
    intro f hf
    have hb : 0 < b := Nat.zero_lt_of_lt (hf 0)
    obtain ⟨n, hn, hd⟩ := ih (fun i => f (i + 1)) (fun i => hf (i + 1))
    refine ⟨f 0 + b * n, ?_, ?_⟩
    · have h1 : f 0 + b * n < b * (n + 1) := by
        have := hf 0
        rw [Nat.mul_succ]
        omega
      calc f 0 + b * n < b * (n + 1) := h1
        _ ≤ b * b ^ m := Nat.mul_le_mul_left b hn
        _ = b ^ (m + 1) := by rw [pow_succ, mul_comm]
    · intro i hi
      cases i with
      | zero =>
        simp only [pow_zero, Nat.div_one, Nat.add_mul_mod_self_left]
        exact Nat.mod_eq_of_lt (hf 0)
      | succ i =>
        rw [pow_succ', ← Nat.div_div_eq_div_mul, Nat.add_mul_div_left _ _ hb,
          Nat.div_eq_of_lt (hf 0), zero_add]
        exact hd i (Nat.lt_of_succ_lt_succ hi)

/-- Cells that each hold a 3-bit window hold the windows of a 255-bit integer. -/
theorem exists_windows {cells : Vector Fp 85} (h : AreWindows cells) :
    ∃ n : Fin (2 ^ 255), Windows n cells := by
  choose k hk hc using h
  obtain ⟨n, hn, hd⟩ := exists_digits 8 85 (fun i => if hi : i < 85 then k ⟨i, hi⟩ else 0)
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
  obtain ⟨n, hn, hd⟩ := exists_digits 2 32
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

end Orchard.Proofs
