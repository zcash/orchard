module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Halo2.Gadgets.Utilities.RunningSum
public import Orchard.Proofs.IronwoodRecovery.View

/-!
# The value balance of the IronwoodJoinSplit circuit

- `Shape.«signed balance range».below`: the cell that the region decomposes is below
  `2^64`.
- `intCast_inj`: integers of small magnitude with the same field element are equal.
- `Namespace.«value balance».Constraints.balance`: the public net value is the field
  element of an integer in the range of a signed 64-bit integer, and the values of the
  notes balance with it over the integers.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

/-- The cell that a region of the shape `signed balance range` decomposes is below
`2^64`. -/
theorem Arithmetic.Shape.«signed balance range».below {r : Region Fp}
    (h : Shape.«signed balance range» r) :
    Below (2 ^ 64) (Cell.«signed balance range».«copy z_0 = alpha» r) := by
  have c : RunningSum.Decompose.Constraints 2 32 true (fun i => r.advice 71 (i : ℤ)) := by
    refine ⟨fun i hi => ?_, fun _ => h.«z_32»⟩
    interval_cases i
    each_field g := h "range check @ " 0 "" =>
      have e := g.«constraint»
      simpa using e
  have b := (RunningSum.Decompose.sound c).below_mul (c := 1)
    ⟨0, by norm_num, h.«z_32».trans Nat.cast_zero.symm⟩ (i := 0) (Nat.zero_le _)
  have e : (2 ^ 2) ^ (32 - 0) * 1 = 2 ^ 64 := by norm_num
  exact e ▸ b

/-- Integers of magnitude below `2^66` with the same field element are equal. -/
theorem intCast_inj {x y : ℤ} (hx : |x| < 2 ^ 66) (hy : |y| < 2 ^ 66)
    (h : (x : Fp) = (y : Fp)) : x = y := by
  obtain ⟨k, hk⟩ := (ZMod.intCast_eq_intCast_iff_dvd_sub x y p).1 h
  rw [abs_lt] at hx hy
  unfold p at hk
  omega

/-- The public net value is the field element of an integer in the range of a signed
64-bit integer, with which the values of the notes balance over the integers: `a` and
`c` are the values of the inputs, and `b` and `d` those of the outputs. -/
theorem Arithmetic.Namespace.«value balance».Constraints.balance
    {n : Namespace.«value balance».Cells Fp} {instances : ℕ → ℕ → Fp}
    (h : Namespace.«value balance».Constraints n instances) {a b c d : ℕ}
    (la : a < 2 ^ 64) (lb : b < 2 ^ 64) (lc : c < 2 ^ 64) (ld : d < 2 ^ 64)
    (ha : Cell.«sum join-split values».«note value» n.«sum join-split values» = (a : Fp))
    (hb : Cell.«sum join-split values».«note value #1» n.«sum join-split values» = (b : Fp))
    (hc : Cell.«sum join-split values».«note value #2» n.«sum join-split values» = (c : Fp))
    (hd : Cell.«sum join-split values».«note value #3» n.«sum join-split values» = (d : Fp)) :
    ∃ v : ℤ, -2 ^ 63 ≤ v ∧ v < 2 ^ 63 ∧ instances 2 0 = ((v : ℤ) : Fp)
      ∧ (a : ℤ) + (c : ℤ) = v + (b : ℤ) + (d : ℤ) := by
  have s := h.«sum join-split values»
  have g0 := s.«signed join-split balance @ 0».«constraint»
  have g1 := s.«signed join-split balance @ 1».«constraint»
  have g2 := s.«signed join-split balance @ 2».«constraint»
  obtain ⟨j, hj, ej⟩ := h.«signed balance range».below
  rw [h.«signed balance range / copy z_0 = alpha»] at ej
  have i0 := s.«initial sum»
  have i1 := s.«signed balance offset»
  have i2 := s.«zero output»
  have net := h.«sum join-split values / running sum #1»
  simp only [Cell.«sum join-split values».«note value»,
      Cell.«sum join-split values».«note value #1»,
    Cell.«sum join-split values».«note value #2», Cell.«sum join-split values».«note value #3»,
    Cell.«sum join-split values».«initial sum»,
        Cell.«sum join-split values».«signed balance offset»,
    Cell.«sum join-split values».«zero output», Cell.«sum join-split values».«running sum #1»,
    Cell.«sum join-split values».«offset signed balance»] at ha hb hc hd i0 i1 i2 net ej
  norm_num at g0 g1 g2
  have e2 : instances 2 0 = (((a : ℤ) + c - b - d : ℤ) : Fp) := by
    push_cast
    linear_combination -net - g0 - g1 + i0 + ha + hc - hb - hd
  have e3 : ((((a : ℤ) + c - b - d + 2 ^ 63 : ℤ)) : Fp) = ((j : ℤ) : Fp) := by
    have e2' := e2
    push_cast at e2' ⊢
    linear_combination -e2' - net + g2 + ej - i1 + i2
  have e := intCast_inj (by rw [abs_lt]; constructor <;> omega) (by rw [abs_lt]; constructor <;>
      omega)
    e3
  exact ⟨(a : ℤ) + c - b - d, by omega, by omega, e2, by omega⟩

end Orchard.Circuit.IronwoodRecovery
