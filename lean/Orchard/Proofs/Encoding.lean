module

public import Halo2.Gadgets.Ecc.Basic
public import Orchard.Spec.Action

/-!
# How field elements encode points, values, and bits

A circuit holds a point as two field elements, a value as one, and a flag as one.
This file holds the facts about those encodings that do not depend on a circuit:
small integers in the base field, the coordinates of a point, and the encodings of
a 64-bit value and of a bit.
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-! ## Small integers in the base field -/

/-- A natural number below `2 ^ 64` that is zero in the base field is zero. -/
theorem natCast_eq_zero_of_lt {n : ℕ} (hn : n < 2 ^ 64) (h : (n : Fp) = 0) : n = 0 := by
  rw [ZMod.natCast_eq_zero_iff] at h
  refine Nat.eq_zero_of_dvd_of_lt h (lt_trans hn ?_)
  norm_num [p]

/-- Two is not zero in the base field. -/
theorem two_ne_zero_Fp : (2 : Fp) ≠ 0 := by
  intro h
  have := natCast_eq_zero_of_lt (n := 2) (by norm_num) (by exact_mod_cast h)
  omega

/-- Three is not zero in the base field. -/
theorem three_ne_zero_Fp : (3 : Fp) ≠ 0 := by
  intro h
  have := natCast_eq_zero_of_lt (n := 3) (by norm_num) (by exact_mod_cast h)
  omega

/-- Five is not zero in the base field. -/
theorem five_ne_zero_Fp : (5 : Fp) ≠ 0 := by
  intro h
  have := natCast_eq_zero_of_lt (n := 5) (by norm_num) (by exact_mod_cast h)
  omega

/-! ## Points and coordinates -/

/-- The origin is not on the curve. -/
theorem not_onCurve_zero : ¬ OnCurve ((0, 0) : Fp × Fp) := Halo2.Gadgets.Ecc.not_onCurve_zero

/-- A point is determined by its coordinates: no point of the curve is `(0, 0)`. -/
theorem coords_injective : Function.Injective coords := Halo2.Gadgets.Ecc.coords_injective

/-- Coordinates on the curve are those of a point other than the identity. -/
theorem exists_point_of_onCurve {xy : Fp × Fp} (h : OnCurve xy) :
    ∃ P : Point, P ≠ 0 ∧ coords P = xy := Halo2.Gadgets.Ecc.exists_point_of_onCurve h

/-- The coordinates of a point other than the identity are on the curve. -/
theorem onCurve_coords {P : Point} (h : P ≠ 0) : OnCurve (coords P) :=
  Halo2.Gadgets.Ecc.onCurve_coords h

/-! ## Values and bits -/

/-- A value cell that is zero holds the integer zero, since a value is 64 bits. -/
theorem value_eq_zero {n : Fin (2 ^ 64)} (h : ((n : ℕ) : Fp) = 0) : n = 0 :=
  Fin.ext (natCast_eq_zero_of_lt n.isLt h)

/-- A bit whose encoding is one is set. -/
theorem bit_eq_one {b : Bool} (h : bit b = 1) : b = true := by
  cases b
  · simp [bit] at h
  · rfl

/-- A bit whose encoding is zero is clear. -/
theorem bit_eq_zero {b : Bool} (h : bit b = 0) : b = false := by
  cases b
  · rfl
  · simp [bit] at h

end Orchard.Proofs
