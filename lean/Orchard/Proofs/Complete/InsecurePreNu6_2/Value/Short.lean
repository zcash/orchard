-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/Short.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Regions
public import Orchard.Proofs.Complete.Gadgets.MulFixedShort
public import Halo2.Gadgets.Ecc.MulFixed.Short

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: the short signed multiplication

The component `ecc.mul_fixed.short`, which multiplies the value commitment value base
by `v_old - v_new`. Cells that satisfy the constraints of
`Halo2.Gadgets.Ecc.MulFixed.Short` for `valueCommitVTable` make the component, and
every pair of values below `2^64` has such cells.

`shortRegion_shape` proves the shape of the region of the rows from the constraints,
and `shortLastRegion_shape` that of the region of the most significant word, which
adds the point of the last window and applies the sign. `shortCells` and
`short_constraints` are the component, and `shortCall_exists` is a call for two
values by `signed_complete`, with the magnitude and the sign of their difference in
the cells that the circuit copies them into, and `[v_old - v_new] B` in the result
cells.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Value
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Proofs.Gadgets.MulFixed Orchard.Proofs.Gadgets
open Regions

/-- Rows that satisfy `Rows` for `valueCommitVTable` on the windows of the running sum
`z`, each of three bits, with the running sum ending in zero, make a region of the
shape "Short fixed-base mul (incomplete addition)". -/
theorem shortRegion_shape {z x y u ax ay : ℕ → Fp}
    (h : Rows 21 (tableCoeff valueCommitVTable) (tableZ valueCommitVTable)
      (fun w => z w - z (w + 1) * 8) x y u ax ay)
    (hr : ∀ w < 22, InRange 8 (z w - z (w + 1) * 8)) (hf : z 22 = 0) :
    Shape.«Short fixed-base mul (incomplete addition)»
      (windowRowsRegion valueCommitVTable x y ax ay z u) := by
  constructor
  case «z_22» => exact hf
  case «x_q» => exact h.init.1
  case «y_q» => exact h.init.2
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 0" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 1" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 2" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 3" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 4" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 5" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 6" => exact rfl
  for_fields i < 22, "Lagrange interpolation coeff for window: " 0 ", k: 7" => exact rfl
  for_fields i < 22, "z-value for window: " 0 "" => exact rfl
  for_fields i < 22, "range check @ " 0 "" => exact gate_of_rangeCheck (hr i (by decide))
  for_fields i < 22, "Running sum coordinates check @ " 0 "" =>
    exact gate_of_runningCoords (c := tableCoeff valueCommitVTable i)
      rfl rfl rfl rfl rfl rfl rfl rfl
      (h.checkX i (by decide)) (h.checkY i (by decide)) (h.onCurve i (by decide))
  for_fields i < 20, "incomplete addition @ " 1 "" =>
    exact gate_of_addIncomplete
      ⟨h.addX (i + 1) (by decide) (by decide), h.addY (i + 1) (by decide) (by decide)⟩

/-- The region "Short fixed-base mul (most significant word)": the addition of the
point `p` of the last window to the accumulator `q`, with the cells `w` beside it, in
row 0; and in row 1 the unsigned product `(x_r, y_r)`, the sign, the last window, and
the `y`-coordinate `y_var` of the signed product. -/
def shortLastRegion (p q : Fp × Fp) (w : AddWitness) (x_r y_r sign last y_var : Fp) :
    Region Fp :=
  Region.ofColumns
    [Column.cells [p.1], Column.cells [p.2, y_var], Column.cells [q.1, x_r],
      Column.cells [q.2, y_r], Column.cells [w.lam, sign], Column.cells [w.alpha, last],
      Column.cells [w.beta], Column.cells [w.gamma], Column.cells [w.delta]] []

/-- Cells that satisfy the complete addition and the gate of the short scalar make a
region of the shape "Short fixed-base mul (most significant word)". -/
theorem shortLastRegion_shape {p q : Fp × Fp} {w : AddWitness} {x_r y_r sign last y_var : Fp}
    (add : w.Holds p q (x_r, y_r)) (bool : IsBool last) (sign_check : sign * sign - 1 = 0)
    (y_check : (y_var - y_r) * (y_var + y_r) = 0) (negation : sign * y_var - y_r = 0) :
    Shape.«Short fixed-base mul (most significant word)»
      (shortLastRegion p q w x_r y_r sign last y_var) :=
  ⟨gate_of_add add, ⟨bool, sign_check, y_check, negation⟩⟩

/-- The cells of a call of multiplication by a short signed scalar: the region of the
rows, and the region of the most significant word. -/
def shortCells (z x y u ax ay : ℕ → Fp) (w : AddWitness) (y_r sign : Fp) (out : Fp × Fp) :
    Component.«ecc.mul_fixed.short».Cells Fp where
  «Short fixed-base mul (incomplete addition)» :=
    windowRowsRegion valueCommitVTable x y ax ay z u
  «Short fixed-base mul (most significant word)» :=
    shortLastRegion (x 21, y 21) (ax 21, ay 21) w out.1 y_r sign (z 21) out.2

/-- Cells that satisfy the constraints of multiplication by a short signed scalar, for
the fixed cells of `valueCommitVTable`, make a component `ecc.mul_fixed.short`. -/
theorem short_constraints {z x y u ax ay : ℕ → Fp} {lam alpha beta gamma delta y_r sign : Fp}
    {out : Fp × Fp}
    (h : Short.Constraints (tableCoeff valueCommitVTable) (tableZ valueCommitVTable)
      z x y u ax ay lam alpha beta gamma delta y_r sign out) :
    Component.«ecc.mul_fixed.short».Constraints
      (shortCells z x y u ax ay ⟨lam, alpha, beta, gamma, delta⟩ y_r sign out) where
  «Short fixed-base mul (incomplete addition)» := shortRegion_shape h.rows h.range h.final
  «Short fixed-base mul (most significant word)» :=
    shortLastRegion_shape (AddWitness.holds_of_completeAdd h.add) h.last_window_check
      h.sign_check h.y_check h.negation_check
  «Short fixed-base mul (most significant word) / x_p» := Eq.refl (x 21)
  «Short fixed-base mul (most significant word) / y_p» := Eq.refl (y 21)
  «Short fixed-base mul (most significant word) / x_q» := Eq.refl (ax 21)
  «Short fixed-base mul (most significant word) / y_q» := Eq.refl (ay 21)
  «Short fixed-base mul (most significant word) / last_window» := Eq.refl (z 21)

/-- What the cells of the short signed multiplication hold, for the base `B` and the
values `a` and `b`: the first running sum is the magnitude of `a - b`, the sign cell
is its sign, and the result cells hold `[a - b] B`. -/
structure ShortHolds (B : Point) (a b : ℕ)
    (c : Component.«ecc.mul_fixed.short».Cells Fp) : Prop where
  magnitude :
    Cell.«Short fixed-base mul (incomplete addition)».«copy z_0 = alpha»
      c.«Short fixed-base mul (incomplete addition)» = (MulFixedShort.magnitude a b : Fp)
  sign :
    Cell.«Short fixed-base mul (most significant word)».«sign»
      c.«Short fixed-base mul (most significant word)» = MulFixedShort.sign a b
  result :
    (Cell.«Short fixed-base mul (most significant word)».«x_r»
        c.«Short fixed-base mul (most significant word)»,
      Cell.«Short fixed-base mul (most significant word)».«y_var»
        c.«Short fixed-base mul (most significant word)»)
      = coords (((a : ℤ) - (b : ℤ)) • B)

/-- The short signed multiplication is satisfiable for every two values below `2^64`,
for a base of the group's order whose window table is `valueCommitVTable`. There is no
exceptional case. -/
theorem shortCall_exists {B : Point} (T : IsWindowTable 21 B valueCommitVTable)
    (order : q • B = 0) {a b : ℕ} (ha : a < 2 ^ 64) (hb : b < 2 ^ 64) :
    ∃ c : Component.«ecc.mul_fixed.short».Cells Fp,
      Component.«ecc.mul_fixed.short».Constraints c ∧ ShortHolds B a b c := by
  obtain ⟨z, x, y, u, ax, ay, lam, alpha, beta, gamma, delta, y_r, hz, h⟩ :=
    MulFixedShort.signed_complete T order ha hb
  exact ⟨_, short_constraints h, hz, rfl, rfl⟩

end Orchard.Circuit.InsecurePreNu6_2.Value
