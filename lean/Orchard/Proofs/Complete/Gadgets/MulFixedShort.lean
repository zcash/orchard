module

public import Halo2.Gadgets.Ecc.MulFixed.Short

/-!
# The magnitude and the sign of a difference of two values

The Action circuit witnesses `v_old - v_new` as a magnitude and a sign
(`ValueSum::magnitude_sign` of `src/value.rs`, from `src/circuit.rs`), constrains
`v_old - v_new = magnitude * sign`, and multiplies the value commitment base by them
with `FixedPointShort::mul`. `magnitude` and `sign` are those two cells, for values
below `2^64`:

- `signed_gate` is the equation of the gate;
- `signed_contract` is the contract of the short signed multiplication
  (`Halo2.Gadgets.Ecc.MulFixed.Short.Contract`), with `[v_old - v_new] B` in the output
  cells;
- `signed_complete` gives cells of the multiplication that satisfy its constraints, by
  `Halo2.Gadgets.Ecc.MulFixed.Short.complete`.

Nothing here depends on a circuit or on a particular base.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.MulFixedShort
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc

/-- The magnitude of `a - b`. -/
def magnitude (a b : ℕ) : ℕ := if b ≤ a then a - b else b - a

/-- The sign of `a - b`: `1` when the difference is not negative, and `-1` when it
is. -/
def sign (a b : ℕ) : Fp := if b ≤ a then 1 else -1

/-- The magnitude of the difference of two values below `2^64` is below `2^64`. -/
theorem magnitude_lt {a b : ℕ} (ha : a < 2 ^ 64) (hb : b < 2 ^ 64) : magnitude a b < 2 ^ 64 := by
  unfold magnitude
  split <;> omega

/-- The magnitude and the sign satisfy `a - b = magnitude * sign` in the field. -/
theorem signed_gate (a b : ℕ) :
    (a : Fp) - (b : Fp) - (magnitude a b : Fp) * sign a b = 0 := by
  unfold magnitude sign
  by_cases h : b ≤ a
  · rw [ite_eq_left h, ite_eq_left h, Nat.cast_sub h]
    ring
  · rw [ite_eq_right h, ite_eq_right h, Nat.cast_sub (Nat.le_of_not_le h)]
    ring

/-- The magnitude and the sign of `a - b`, for `a` and `b` below `2^64`, meet the
contract of a short signed multiplication of `B` whose output is `[a - b] B`. -/
theorem signed_contract (B : Point) {a b : ℕ} (ha : a < 2 ^ 64) (hb : b < 2 ^ 64) :
    MulFixed.Short.Contract B (magnitude a b : Fp) (sign a b)
      (coords (((a : ℤ) - (b : ℤ)) • B)) := by
  refine ⟨magnitude a b, magnitude_lt ha hb, rfl, ?_⟩
  unfold magnitude sign
  by_cases h : b ≤ a
  · rw [ite_eq_left h, ite_eq_left h]
    exact Or.inl ⟨rfl, by rw [Nat.cast_sub h]⟩
  · rw [ite_eq_right h, ite_eq_right h]
    refine Or.inr ⟨rfl, ?_⟩
    rw [Nat.cast_sub (Nat.le_of_not_le h), neg_sub]

/-- For `a` and `b` below `2^64` there are cells of a short signed multiplication of
`B` that satisfy its constraints, with the magnitude of `a - b` in the first cell of
the running sum, its sign in the sign cell, and `[a - b] B` in the output cells. The
fixed cells hold the window table of `B`, which has the group's order. There is no
exceptional case. -/
theorem signed_complete {B : Point} {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp}
    (T : MulFixed.WindowTable 21 B coeff zt) (order : q • B = 0) {a b : ℕ}
    (ha : a < 2 ^ 64) (hb : b < 2 ^ 64) :
    ∃ (z x y u ax ay : ℕ → Fp) (lam alpha beta gamma delta y_r : Fp),
      z 0 = (magnitude a b : Fp) ∧
      MulFixed.Short.Constraints coeff zt z x y u ax ay lam alpha beta gamma delta y_r
        (sign a b) (coords (((a : ℤ) - (b : ℤ)) • B)) :=
  MulFixed.Short.complete T order (signed_contract B ha hb)

end Orchard.Proofs.Gadgets.MulFixedShort
