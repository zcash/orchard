-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/FullWidth.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Regions
public import Halo2.Gadgets.Ecc.MulFixed.FullWidth

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: two full-width fixed-base multiplications

The components `ecc.mul_fixed.full_width`, which multiplies the value commitment
randomness base, and `ecc.mul_fixed.full_width #1`, which multiplies the spend
authorization base. Cells that satisfy the constraints of
`Halo2.Gadgets.Ecc.MulFixed.FullWidth` for the window table of a variant make its
component, and every scalar below `2^255` has such cells.

For each variant, `…Region_shape` proves the shape of the region of the rows from the
constraints, `…Cells` and `…_constraints` are the component, and `…Call_exists` is a
call for a scalar by `FullWidth.complete`, whose window cells hold the digits of the
scalar in radix 8 and whose result cells hold the multiple of the base.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Value
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Proofs.Gadgets.MulFixed
open Regions

/-! ## The value commitment randomness base -/

/-- Rows that satisfy `Rows` for `valueCommitRTable`, with windows of three bits, make
a region of the shape "Full-width fixed-base mul (incomplete addition)": every cell
that the shape fixes is a number of the table, and every gate is a row of `Rows`. -/
theorem valueCommitRRegion_shape {k x y u ax ay : ℕ → Fp}
    (h : Rows 84 (tableCoeff valueCommitRTable) (tableZ valueCommitRTable) k x y u ax ay)
    (hr : ∀ w < 85, InRange 8 (k w)) :
    Shape.«Full-width fixed-base mul (incomplete addition)»
      (windowRowsRegion valueCommitRTable x y ax ay k u) := by
  constructor
  case «x_q» => exact h.init.1
  case «y_q» => exact h.init.2
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 0" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 1" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 2" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 3" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 4" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 5" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 6" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 7" => exact rfl
  for_fields i < 85, "z-value for window: " 0 "" => exact rfl
  for_fields i < 85, "Full-width fixed-base scalar mul @ " 0 "" =>
    exact windowRowsRegion_row h hr i (by decide)
  for_fields i < 83, "incomplete addition @ " 1 "" =>
    exact windowRowsRegion_add h (i + 1) (by decide) (by decide)

/-- The cells of a multiplication of the value commitment randomness base: the region
of the rows, and the region that adds the point of window 84 to the accumulator, with
the result `out`. -/
def valueCommitRCells (k x y u ax ay : ℕ → Fp) (w : AddWitness) (out : Fp × Fp) :
    Component.«ecc.mul_fixed.full_width».Cells Fp where
  «Full-width fixed-base mul (incomplete addition)» :=
    windowRowsRegion valueCommitRTable x y ax ay k u
  «Full-width fixed-base mul (last window, complete addition)» :=
    addRegion (x 84, y 84) (ax 84, ay 84) out w.lam w.alpha w.beta w.gamma w.delta

/-- Cells that satisfy the constraints of full-width multiplication, for the fixed
cells of `valueCommitRTable`, make a component `ecc.mul_fixed.full_width`. -/
theorem valueCommitR_constraints {k x y u ax ay : ℕ → Fp} {lam alpha beta gamma delta : Fp}
    {out : Fp × Fp}
    (h : FullWidth.Constraints (tableCoeff valueCommitRTable) (tableZ valueCommitRTable)
      k x y u ax ay lam alpha beta gamma delta out) :
    Component.«ecc.mul_fixed.full_width».Constraints
      (valueCommitRCells k x y u ax ay ⟨lam, alpha, beta, gamma, delta⟩ out) where
  «Full-width fixed-base mul (incomplete addition)» := valueCommitRRegion_shape h.rows h.range
  «Full-width fixed-base mul (last window, complete addition)» :=
    ⟨gate_of_add (AddWitness.holds_of_completeAdd h.add)⟩
  «Full-width fixed-base mul (last window, complete addition) / x_p» := Eq.refl (x 84)
  «Full-width fixed-base mul (last window, complete addition) / y_p» := Eq.refl (y 84)
  «Full-width fixed-base mul (last window, complete addition) / x_q» := Eq.refl (ax 84)
  «Full-width fixed-base mul (last window, complete addition) / y_q» := Eq.refl (ay 84)

/-- What the cells of a multiplication of the value commitment randomness base hold,
for the base `B` and the scalar `n`: the window cells hold the 85 digits of `n` in
radix 8, and the result cells hold `[n] B`. -/
structure ValueCommitRHolds (B : Point) (n : ℕ)
    (c : Component.«ecc.mul_fixed.full_width».Cells Fp) : Prop where
  windows : ∀ w : ℕ, w < 85 →
    c.«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ)
      = ((n / 8 ^ w % 8 : ℕ) : Fp)
  result :
    (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
        c.«Full-width fixed-base mul (last window, complete addition)»,
      Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
        c.«Full-width fixed-base mul (last window, complete addition)») = coords (n • B)

/-- A multiplication of the value commitment randomness base is satisfiable for every
scalar below `2^255`, for a base of the group's order whose window table is
`valueCommitRTable`. There is no exceptional scalar. -/
theorem valueCommitRCall_exists {B : Point} (T : IsWindowTable 84 B valueCommitRTable)
    (order : q • B = 0) {n : ℕ} (hn : n < 2 ^ 255) :
    ∃ c : Component.«ecc.mul_fixed.full_width».Cells Fp,
      Component.«ecc.mul_fixed.full_width».Constraints c ∧ ValueCommitRHolds B n c := by
  obtain ⟨x, y, u, ax, ay, lam, alpha, beta, gamma, delta, h⟩ :=
    FullWidth.complete (k := fun w => ((n / 8 ^ w % 8 : ℕ) : Fp)) T order
      ⟨n, hn, fun _ _ => rfl, rfl⟩
  exact ⟨_, valueCommitR_constraints h, fun _ _ => rfl, rfl⟩

/-! ## The spend authorization base -/

/-- Rows that satisfy `Rows` for `spendAuthGTable`, with windows of three bits, make a
region of the shape "Full-width fixed-base mul (incomplete addition) #1". -/
theorem spendAuthGRegion_shape {k x y u ax ay : ℕ → Fp}
    (h : Rows 84 (tableCoeff spendAuthGTable) (tableZ spendAuthGTable) k x y u ax ay)
    (hr : ∀ w < 85, InRange 8 (k w)) :
    Shape.«Full-width fixed-base mul (incomplete addition) #1»
      (windowRowsRegion spendAuthGTable x y ax ay k u) := by
  constructor
  case «x_q» => exact h.init.1
  case «y_q» => exact h.init.2
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 0" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 1" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 2" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 3" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 4" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 5" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 6" => exact rfl
  for_fields i < 85, "Lagrange interpolation coeff for window: " 0 ", k: 7" => exact rfl
  for_fields i < 85, "z-value for window: " 0 "" => exact rfl
  for_fields i < 85, "Full-width fixed-base scalar mul @ " 0 "" =>
    exact windowRowsRegion_row h hr i (by decide)
  for_fields i < 83, "incomplete addition @ " 1 "" =>
    exact windowRowsRegion_add h (i + 1) (by decide) (by decide)

/-- The cells of a multiplication of the spend authorization base: the region of the
rows, and the region that adds the point of window 84 to the accumulator, with the
result `out`. -/
def spendAuthGCells (k x y u ax ay : ℕ → Fp) (w : AddWitness) (out : Fp × Fp) :
    Component.«ecc.mul_fixed.full_width #1».Cells Fp where
  «Full-width fixed-base mul (incomplete addition)» :=
    windowRowsRegion spendAuthGTable x y ax ay k u
  «Full-width fixed-base mul (last window, complete addition)» :=
    addRegion (x 84, y 84) (ax 84, ay 84) out w.lam w.alpha w.beta w.gamma w.delta

/-- Cells that satisfy the constraints of full-width multiplication, for the fixed
cells of `spendAuthGTable`, make a component `ecc.mul_fixed.full_width #1`. -/
theorem spendAuthG_constraints {k x y u ax ay : ℕ → Fp} {lam alpha beta gamma delta : Fp}
    {out : Fp × Fp}
    (h : FullWidth.Constraints (tableCoeff spendAuthGTable) (tableZ spendAuthGTable)
      k x y u ax ay lam alpha beta gamma delta out) :
    Component.«ecc.mul_fixed.full_width #1».Constraints
      (spendAuthGCells k x y u ax ay ⟨lam, alpha, beta, gamma, delta⟩ out) where
  «Full-width fixed-base mul (incomplete addition)» := spendAuthGRegion_shape h.rows h.range
  «Full-width fixed-base mul (last window, complete addition)» :=
    ⟨gate_of_add (AddWitness.holds_of_completeAdd h.add)⟩
  «Full-width fixed-base mul (last window, complete addition) / x_p» := Eq.refl (x 84)
  «Full-width fixed-base mul (last window, complete addition) / y_p» := Eq.refl (y 84)
  «Full-width fixed-base mul (last window, complete addition) / x_q» := Eq.refl (ax 84)
  «Full-width fixed-base mul (last window, complete addition) / y_q» := Eq.refl (ay 84)

end Orchard.Circuit.InsecurePreNu6_2.Value
