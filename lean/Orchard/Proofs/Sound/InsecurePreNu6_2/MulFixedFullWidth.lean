-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/MulFixedFullWidth.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Halo2.Gadgets.Ecc.MulFixed.FullWidth
public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedCommon
public import Orchard.Proofs.Gadgets.MulFixed.ValueCommitR
public import Orchard.Proofs.Gadgets.MulFixed.SpendAuthG
public import Orchard.Proofs.Gadgets.MulFixed.CommitIvkR
public import Orchard.Proofs.Gadgets.MulFixed.NoteCommitR

/-!
# Full-width fixed-base scalar multiplication in the `InsecurePreNu6_2` circuit

Each call of `FixedPoint::mul` is a namespace of the component
`ecc.mul_fixed.full_width`, of two regions. The first, of a shape "Full-width
fixed-base mul (incomplete addition)", has a row per window: the gate `Full-width
fixed-base scalar mul` on each of its 85 rows, the fixed cells of the window table,
and the gate `incomplete addition` on rows 1 to 83, which add the point of the row's
window to an accumulator that starts as the point of window 0. The second, of shape
"Full-width fixed-base mul (last window, complete addition)", adds the point of the
last window to the accumulator with the gate `complete addition`.

The circuit multiplies four bases, and the shape of the first region states the
numbers of the window table, so the component has four variants, one per base:

| Variant | Base | Table |
| --- | --- | --- |
| `ecc.mul_fixed.full_width` | the value commitment randomness base | `valueCommitRTable` |
| `ecc.mul_fixed.full_width #1` | the spend authorization base | `spendAuthGTable` |
| `ecc.mul_fixed.full_width #2` | the `CommitIvk` randomness base | `commitIvkRTable` |
| `ecc.mul_fixed.full_width #3` | the `NoteCommit` randomness base | `noteCommitRTable` |

`FullWidthRegion t` states a first region by row for the table `t`, and each
`Shape.«…».fullWidthRegion` proves it of one shape by reading the fields of the shape
by name, so Lean checks every number of a table against the shape. Each
`Component.«…».contract` is the contract of `Halo2.Gadgets.Ecc.MulFixed.FullWidth` for
a variant, for any base of the group's order whose window table is the variant's, and
each `Component.«…».windows` says that the window cells of a variant are 3-bit windows.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Proofs.Gadgets.MulFixed

/-- What a region of a shape "Full-width fixed-base mul (incomplete addition)" says,
for the window table it fixes. -/
structure FullWidthRegion (t : List (List ℕ)) (rg : Region Fp) : Prop where
  /-- The columns `lagrange_coeffs` hold the coefficients of each row. -/
  coeff : ∀ w : ℕ, w < 85 → ∀ j : ℕ, j < 8 →
    rg.fixed (windowCols.getD j 0) (w : ℤ) = tableCoeff t w j
  /-- The column `fixed_z` holds the `z` of each row. -/
  z : ∀ w : ℕ, w < 85 → rg.fixed 11 (w : ℤ) = tableZ t w
  /-- Every row constrains the point of its window. -/
  row : ∀ w : ℕ, w < 85 → Gate.«Full-width fixed-base scalar mul» rg (w : ℤ)
  /-- Rows 1 to 83 add the point of their window to the accumulator. -/
  add : ∀ w : ℕ, 1 ≤ w → w < 84 → Gate.«incomplete addition» rg (w : ℤ)
  /-- The accumulator starts as the point of window 0. -/
  init : rg.advice 2 1 = rg.advice 0 0 ∧ rg.advice 3 1 = rg.advice 1 0

/-- `full_width_region hs` proves `FullWidthRegion t rg` from `hs`, a shape "Full-width
fixed-base mul (incomplete addition)" of `rg` whose fixed cells are the numbers of `t`,
by reading each field of the shape by its name. -/
local macro "full_width_region " hs:ident : tactic =>
  `(tactic| (
    refine ⟨?_, ?_, ?_, ?_, ⟨($hs).«x_q», ($hs).«y_q»⟩⟩
    · intro w hw
      interval_cases w
      each_field
          c0 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 0",
          c1 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 1",
          c2 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 2",
          c3 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 3",
          c4 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 4",
          c5 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 5",
          c6 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 6",
          c7 := $hs "Lagrange interpolation coeff for window: " 0 ", k: 7" =>
        exact forall_coeff c0 c1 c2 c3 c4 c5 c6 c7
    · intro w hw
      interval_cases w
      each_field z := $hs "z-value for window: " 0 "" => exact z
    · intro w hw
      interval_cases w
      each_field g := $hs "Full-width fixed-base scalar mul @ " 0 "" => exact g
    · intro w h1 hw
      interval_cases w
      each_field g := $hs "incomplete addition @ " 1 "" => exact g))

/-- The first region of a multiplication of the value commitment randomness base
fixes `valueCommitRTable`. -/
theorem Shape.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion {rg : Region Fp}
    (hs : Shape.«Full-width fixed-base mul (incomplete addition)» rg) :
    FullWidthRegion valueCommitRTable rg := by
  full_width_region hs

/-- The first region of a multiplication of the spend authorization base fixes
`spendAuthGTable`. -/
theorem Shape.«Full-width fixed-base mul (incomplete addition) #1».fullWidthRegion
    {rg : Region Fp} (hs : Shape.«Full-width fixed-base mul (incomplete addition) #1» rg) :
    FullWidthRegion spendAuthGTable rg := by
  full_width_region hs

/-- The first region of a multiplication of the `CommitIvk` randomness base fixes
`commitIvkRTable`. -/
theorem Shape.«Full-width fixed-base mul (incomplete addition) #2».fullWidthRegion
    {rg : Region Fp} (hs : Shape.«Full-width fixed-base mul (incomplete addition) #2» rg) :
    FullWidthRegion commitIvkRTable rg := by
  full_width_region hs

/-- The first region of a multiplication of the `NoteCommit` randomness base fixes
`noteCommitRTable`. -/
theorem Shape.«Full-width fixed-base mul (incomplete addition) #3».fullWidthRegion
    {rg : Region Fp} (hs : Shape.«Full-width fixed-base mul (incomplete addition) #3» rg) :
    FullWidthRegion noteCommitRTable rg := by
  full_width_region hs

/-- The gate "Full-width fixed-base scalar mul" on a row of a `FullWidthRegion`, as
the coordinate checks of `Rows`. -/
theorem FullWidthRegion.rowChecks {t : List (List ℕ)} {rg : Region Fp}
    (h : FullWidthRegion t rg) {w : ℕ} (hw : w < 85) :
    interp (tableCoeff t w) (rg.advice 4 (w : ℤ)) = rg.advice 0 (w : ℤ) ∧
      rg.advice 5 (w : ℤ) * rg.advice 5 (w : ℤ) - rg.advice 1 (w : ℤ) - tableZ t w = 0 ∧
      rg.advice 1 (w : ℤ) * rg.advice 1 (w : ℤ)
        - rg.advice 0 (w : ℤ) * rg.advice 0 (w : ℤ) * rg.advice 0 (w : ℤ) - 5 = 0 := by
  have g := h.row w hw
  have gy : rg.advice 5 (w : ℤ) * rg.advice 5 (w : ℤ) - rg.advice 1 (w : ℤ)
      - rg.fixed 11 (w : ℤ) = 0 := g.«check y»
  refine ⟨?_, ?_, g.«on-curve»⟩
  · exact interp_of_check (h.coeff w hw 0 (by norm_num)) (h.coeff w hw 1 (by norm_num))
      (h.coeff w hw 2 (by norm_num)) (h.coeff w hw 3 (by norm_num))
      (h.coeff w hw 4 (by norm_num)) (h.coeff w hw 5 (by norm_num))
      (h.coeff w hw 6 (by norm_num)) (h.coeff w hw 7 (by norm_num)) g.«check x»
  · rw [← h.z w hw]
    exact gy

/-- Each window cell of a `FullWidthRegion` is a 3-bit window. -/
theorem FullWidthRegion.window {t : List (List ℕ)} {rg : Region Fp} (h : FullWidthRegion t rg)
    (i : Fin 85) : ∃ k : ℕ, k < 8 ∧ rg.advice 4 (i.val : ℤ) = (k : Fp) :=
  below_of_inRange_eight (h.row i.val i.isLt).«window range check»

/-- The two regions of a full-width multiplication satisfy the library's constraints,
with the cells of each role read by row. -/
theorem FullWidthRegion.constraints {t : List (List ℕ)} {rg rl : Region Fp}
    (h : FullWidthRegion t rg)
    (hl : Shape.«Full-width fixed-base mul (last window, complete addition)» rl)
    (hxp : rl.advice 0 0 = rg.advice 0 84) (hyp : rl.advice 1 0 = rg.advice 1 84)
    (hxq : rl.advice 2 0 = rg.advice 2 84) (hyq : rl.advice 3 0 = rg.advice 3 84) :
    FullWidth.Constraints (tableCoeff t) (tableZ t)
      (fun w => rg.advice 4 (w : ℤ)) (fun w => rg.advice 0 (w : ℤ))
      (fun w => rg.advice 1 (w : ℤ)) (fun w => rg.advice 5 (w : ℤ))
      (fun w => rg.advice 2 (w : ℤ)) (fun w => rg.advice 3 (w : ℤ))
      (rl.advice 4 0) (rl.advice 5 0) (rl.advice 6 0) (rl.advice 7 0) (rl.advice 8 0)
      (rl.advice 2 1, rl.advice 3 1) := by
  refine ⟨⟨fun w hw => (h.rowChecks (show w < 85 by omega)).1,
    fun w hw => (h.rowChecks (show w < 85 by omega)).2.1,
    fun w hw => (h.rowChecks (show w < 85 by omega)).2.2, h.init,
    fun w h1 hw => (incompleteAdd_of_gate (h.add w h1 hw)).1,
    fun w h1 hw => (incompleteAdd_of_gate (h.add w h1 hw)).2⟩,
    fun w hw => (h.row w hw).«window range check», ?_⟩
  have a := completeAdd_of_gate hl.«complete addition @ 0»
  rw [hxp, hyp, hxq, hyq] at a
  exact a

/-- The contract of `FixedPoint::mul` from the two regions of a call and the
equalities that copy the point of the last window and the accumulator from the first
to the second, for any base of the group's order whose window table the first region
fixes. -/
theorem FullWidthRegion.contract {B : Point} {t : List (List ℕ)} (T : IsWindowTable 84 B t)
    (order : q • B = 0) {rg rl : Region Fp} (h : FullWidthRegion t rg)
    (hl : Shape.«Full-width fixed-base mul (last window, complete addition)» rl)
    (hxp : rl.advice 0 0 = rg.advice 0 84) (hyp : rl.advice 1 0 = rg.advice 1 84)
    (hxq : rl.advice 2 0 = rg.advice 2 84) (hyq : rl.advice 3 0 = rg.advice 3 84) :
    FullWidth.Contract B (fun w => rg.advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r» rl,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r» rl) :=
  FullWidth.sound T order (h.constraints hl hxp hyp hxq hyq)

/-! ## The four variants of the component -/

/-- A multiplication of the value commitment randomness base provides the contract of
`FixedPoint::mul`: the 85 window cells of its first region are the digits in radix 8
of a number `n` below `2^255`, and the cells `x_r`, `y_r` of its second hold `[n] B`. -/
theorem Component.«ecc.mul_fixed.full_width».contract {B : Point}
    (T : IsWindowTable 84 B valueCommitRTable) (order : q • B = 0)
    {n : Component.«ecc.mul_fixed.full_width».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width».Constraints n) :
    FullWidth.Contract B
      (fun w => n.«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Full-width fixed-base mul (last window, complete addition)») :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.contract T order
    h.«Full-width fixed-base mul (last window, complete addition)»
    h.«Full-width fixed-base mul (last window, complete addition) / x_p»
    h.«Full-width fixed-base mul (last window, complete addition) / y_p»
    h.«Full-width fixed-base mul (last window, complete addition) / x_q»
    h.«Full-width fixed-base mul (last window, complete addition) / y_q»

/-- Each window cell of a multiplication of the value commitment randomness base is a
3-bit window. -/
theorem Component.«ecc.mul_fixed.full_width».windows
    {n : Component.«ecc.mul_fixed.full_width».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width».Constraints n) (i : Fin 85) :
    ∃ k : ℕ, k < 8 ∧
      n.«Full-width fixed-base mul (incomplete addition)».advice 4 (i.val : ℤ) = (k : Fp) :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.window i

/-- A multiplication of the spend authorization base provides the contract of
`FixedPoint::mul`: the 85 window cells of its first region are the digits in radix 8
of a number `n` below `2^255`, and the cells `x_r`, `y_r` of its second hold `[n] B`. -/
theorem Component.«ecc.mul_fixed.full_width #1».contract {B : Point}
    (T : IsWindowTable 84 B spendAuthGTable) (order : q • B = 0)
    {n : Component.«ecc.mul_fixed.full_width #1».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width #1».Constraints n) :
    FullWidth.Contract B
      (fun w => n.«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Full-width fixed-base mul (last window, complete addition)») :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.contract T order
    h.«Full-width fixed-base mul (last window, complete addition)»
    h.«Full-width fixed-base mul (last window, complete addition) / x_p»
    h.«Full-width fixed-base mul (last window, complete addition) / y_p»
    h.«Full-width fixed-base mul (last window, complete addition) / x_q»
    h.«Full-width fixed-base mul (last window, complete addition) / y_q»

/-- Each window cell of a multiplication of the spend authorization base is a 3-bit
window. -/
theorem Component.«ecc.mul_fixed.full_width #1».windows
    {n : Component.«ecc.mul_fixed.full_width #1».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width #1».Constraints n) (i : Fin 85) :
    ∃ k : ℕ, k < 8 ∧
      n.«Full-width fixed-base mul (incomplete addition)».advice 4 (i.val : ℤ) = (k : Fp) :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.window i

/-- A multiplication of the `CommitIvk` randomness base provides the contract of
`FixedPoint::mul`: the 85 window cells of its first region are the digits in radix 8
of a number `n` below `2^255`, and the cells `x_r`, `y_r` of its second hold `[n] B`. -/
theorem Component.«ecc.mul_fixed.full_width #2».contract {B : Point}
    (T : IsWindowTable 84 B commitIvkRTable) (order : q • B = 0)
    {n : Component.«ecc.mul_fixed.full_width #2».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width #2».Constraints n) :
    FullWidth.Contract B
      (fun w => n.«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Full-width fixed-base mul (last window, complete addition)») :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.contract T order
    h.«Full-width fixed-base mul (last window, complete addition)»
    h.«Full-width fixed-base mul (last window, complete addition) / x_p»
    h.«Full-width fixed-base mul (last window, complete addition) / y_p»
    h.«Full-width fixed-base mul (last window, complete addition) / x_q»
    h.«Full-width fixed-base mul (last window, complete addition) / y_q»

/-- Each window cell of a multiplication of the `CommitIvk` randomness base is a 3-bit
window. -/
theorem Component.«ecc.mul_fixed.full_width #2».windows
    {n : Component.«ecc.mul_fixed.full_width #2».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width #2».Constraints n) (i : Fin 85) :
    ∃ k : ℕ, k < 8 ∧
      n.«Full-width fixed-base mul (incomplete addition)».advice 4 (i.val : ℤ) = (k : Fp) :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.window i

/-- A multiplication of the `NoteCommit` randomness base provides the contract of
`FixedPoint::mul`: the 85 window cells of its first region are the digits in radix 8
of a number `n` below `2^255`, and the cells `x_r`, `y_r` of its second hold `[n] B`. -/
theorem Component.«ecc.mul_fixed.full_width #3».contract {B : Point}
    (T : IsWindowTable 84 B noteCommitRTable) (order : q • B = 0)
    {n : Component.«ecc.mul_fixed.full_width #3».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width #3».Constraints n) :
    FullWidth.Contract B
      (fun w => n.«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Full-width fixed-base mul (last window, complete addition)») :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.contract T order
    h.«Full-width fixed-base mul (last window, complete addition)»
    h.«Full-width fixed-base mul (last window, complete addition) / x_p»
    h.«Full-width fixed-base mul (last window, complete addition) / y_p»
    h.«Full-width fixed-base mul (last window, complete addition) / x_q»
    h.«Full-width fixed-base mul (last window, complete addition) / y_q»

/-- Each window cell of a multiplication of the `NoteCommit` randomness base is a
3-bit window. -/
theorem Component.«ecc.mul_fixed.full_width #3».windows
    {n : Component.«ecc.mul_fixed.full_width #3».Cells Fp}
    (h : Component.«ecc.mul_fixed.full_width #3».Constraints n) (i : Fin 85) :
    ∃ k : ℕ, k < 8 ∧
      n.«Full-width fixed-base mul (incomplete addition)».advice 4 (i.val : ℤ) = (k : Fp) :=
  h.«Full-width fixed-base mul (incomplete addition)».fullWidthRegion.window i

end Orchard.Circuit.InsecurePreNu6_2
