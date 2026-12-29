-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/ValueCommitShort.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedRunningSum
public import Orchard.Proofs.Gadgets.MulFixed.ValueCommitV
public import Halo2.Gadgets.Ecc.MulFixed.Short

/-!
# Short fixed-base scalar multiplication in the `InsecurePreNu6_2` circuit

A call of `FixedPointShort::mul` is a namespace of the component
`ecc.mul_fixed.short`, of two regions. The first, of shape "Short fixed-base mul
(incomplete addition)", has a row per window of the magnitude, over its running sum
in advice column 4: it is a `RunningRegion 21` of the window table it fixes. The
second, of shape "Short fixed-base mul (most significant word)", adds the point of
the last window to the accumulator with the gate `complete addition`, and applies the
gate `Short fixed-base mul gate` to the sum, the sign, and the last window.

The circuit calls the instruction once, on the value commitment base, so the shape of
the first region fixes `valueCommitVTable`:
`Shape.«Short fixed-base mul (incomplete addition)».runningRegion` reads each field of
the shape by its name, so Lean checks every number of the table against the shape.
`short_constraints` are the constraints of `Halo2.Gadgets.Ecc.MulFixed.Short` for any
window table, and `Component.«ecc.mul_fixed.short».contract` is its contract, for any
base of the group's order whose window table is `valueCommitVTable`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Proofs.Gadgets.MulFixed

/-- A region of shape "Short fixed-base mul (incomplete addition)", by row: it fixes
`valueCommitVTable` in its fixed columns, and has the gates of a multiplication over a
running sum of 22 windows. -/
theorem Shape.«Short fixed-base mul (incomplete addition)».runningRegion {rg : Region Fp}
    (hs : Shape.«Short fixed-base mul (incomplete addition)» rg) :
    RunningRegion 21 valueCommitVTable rg where
  coeff := by
    intro w hw
    interval_cases w
    each_field
        c0 := hs "Lagrange interpolation coeff for window: " 0 ", k: 0",
        c1 := hs "Lagrange interpolation coeff for window: " 0 ", k: 1",
        c2 := hs "Lagrange interpolation coeff for window: " 0 ", k: 2",
        c3 := hs "Lagrange interpolation coeff for window: " 0 ", k: 3",
        c4 := hs "Lagrange interpolation coeff for window: " 0 ", k: 4",
        c5 := hs "Lagrange interpolation coeff for window: " 0 ", k: 5",
        c6 := hs "Lagrange interpolation coeff for window: " 0 ", k: 6",
        c7 := hs "Lagrange interpolation coeff for window: " 0 ", k: 7" =>
      exact forall_coeff c0 c1 c2 c3 c4 c5 c6 c7
  z := by
    intro w hw
    interval_cases w
    each_field z := hs "z-value for window: " 0 "" => exact z
  row := by
    intro w hw
    interval_cases w
    each_field g := hs "Running sum coordinates check @ " 0 "" => exact g
  range := by
    intro w hw
    interval_cases w
    each_field g := hs "range check @ " 0 "" => exact g
  add := by
    intro w h1 hw
    interval_cases w
    each_field g := hs "incomplete addition @ " 1 "" => exact g
  last := hs.«z_22».trans Nat.cast_zero
  init := ⟨hs.«x_q», hs.«y_q»⟩

/-- The two regions of a multiplication by a short signed scalar satisfy the
library's constraints, with the cells of each role read by row. -/
theorem short_constraints {t : List (List ℕ)} {rg rl : Region Fp}
    (h : RunningRegion 21 t rg)
    (hl : Shape.«Short fixed-base mul (most significant word)» rl)
    (hxp : rl.advice 0 0 = rg.advice 0 21) (hyp : rl.advice 1 0 = rg.advice 1 21)
    (hxq : rl.advice 2 0 = rg.advice 2 21) (hyq : rl.advice 3 0 = rg.advice 3 21)
    (hlw : rl.advice 5 1 = rg.advice 4 21) :
    Short.Constraints (tableCoeff t) (tableZ t)
      (fun w => rg.advice 4 (w : ℤ)) (fun w => rg.advice 0 (w : ℤ))
      (fun w => rg.advice 1 (w : ℤ)) (fun w => rg.advice 5 (w : ℤ))
      (fun w => rg.advice 2 (w : ℤ)) (fun w => rg.advice 3 (w : ℤ))
      (rl.advice 4 0) (rl.advice 5 0) (rl.advice 6 0) (rl.advice 7 0) (rl.advice 8 0)
      (rl.advice 3 1) (rl.advice 4 1) (rl.advice 2 1, rl.advice 1 1) := by
  have g := hl.«Short fixed-base mul gate @ 1»
  have a := completeAdd_of_gate hl.«complete addition @ 0»
  rw [hxp, hyp, hxq, hyq] at a
  have b : IsBool (rl.advice 5 1) := g.«last_window_check»
  rw [hlw] at b
  exact
    { rows := running_rows h
      range := fun w hw => running_range h (show w ≤ 21 by omega)
      final := h.last
      add := a
      last_window_check := b
      sign_check := g.«sign_check»
      y_check := g.«y_check»
      negation_check := g.«negation_check» }

/-- The contract of `FixedPointShort::mul`: a call provides it, for any base of the
group's order whose window table is `valueCommitVTable`. The roles are the cell
`copy z_0 = alpha` of the first region, a copy of the magnitude, the cell `sign` of
the second, a copy of the sign, and the cells `x_r`, `y_var` of the second. -/
theorem Component.«ecc.mul_fixed.short».contract {B : Point}
    (T : IsWindowTable 21 B valueCommitVTable) (order : q • B = 0)
    {n : Component.«ecc.mul_fixed.short».Cells Fp}
    (h : Component.«ecc.mul_fixed.short».Constraints n) :
    Short.Contract B
      (Cell.«Short fixed-base mul (incomplete addition)».«copy z_0 = alpha»
        n.«Short fixed-base mul (incomplete addition)»)
      (Cell.«Short fixed-base mul (most significant word)».«sign»
        n.«Short fixed-base mul (most significant word)»)
      (Cell.«Short fixed-base mul (most significant word)».«x_r»
          n.«Short fixed-base mul (most significant word)»,
        Cell.«Short fixed-base mul (most significant word)».«y_var»
          n.«Short fixed-base mul (most significant word)») :=
  Short.sound T order
    (short_constraints
      h.«Short fixed-base mul (incomplete addition)».runningRegion
      h.«Short fixed-base mul (most significant word)»
      h.«Short fixed-base mul (most significant word) / x_p»
      h.«Short fixed-base mul (most significant word) / y_p»
      h.«Short fixed-base mul (most significant word) / x_q»
      h.«Short fixed-base mul (most significant word) / y_q»
      h.«Short fixed-base mul (most significant word) / last_window»)

end Orchard.Circuit.InsecurePreNu6_2
