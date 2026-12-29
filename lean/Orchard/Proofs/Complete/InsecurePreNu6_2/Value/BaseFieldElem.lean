-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/BaseFieldElem.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Regions
public import Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: multiplication by a base-field element

The component `ecc.mul_fixed.base_field_elem`, which multiplies the nullifier base.
Cells that satisfy the gates of `Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem` for
`nullifierKTable` and the lookup table of the circuit make the component, and every
element has such cells.

`baseFieldRegion_shape` proves the shape of the region of the rows from the gates,
and `canonicityRegion` is the region `Canonicity checks`. `baseFieldCells` and
`baseField_constraints` are the component, and `baseFieldCall_exists` is a call for an
element by `BaseFieldElem.complete`, whose first running sum holds the element and
whose result cells hold the multiple of the base by its integer.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Value
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Halo2.Gadgets.Utilities Orchard.Proofs.Gadgets.MulFixed
open Regions

/-- Rows that satisfy `Rows` for `nullifierKTable` on the windows of the running sum
`z`, each of three bits, with the running sum ending in zero, make a region of the
shape "Base-field elem fixed-base mul (incomplete addition)". -/
theorem baseFieldRegion_shape {z x y u ax ay : ℕ → Fp}
    (h : Rows 84 (tableCoeff nullifierKTable) (tableZ nullifierKTable)
      (fun w => z w - z (w + 1) * 8) x y u ax ay)
    (hr : ∀ w < 85, InRange 8 (z w - z (w + 1) * 8)) (hf : z 85 = 0) :
    Shape.«Base-field elem fixed-base mul (incomplete addition)»
      (windowRowsRegion nullifierKTable x y ax ay z u) := by
  constructor
  case «z_85» => exact hf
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
  for_fields i < 85, "range check @ " 0 "" => exact gate_of_rangeCheck (hr i (by decide))
  for_fields i < 85, "Running sum coordinates check @ " 0 "" =>
    exact gate_of_runningCoords (c := tableCoeff nullifierKTable i)
      rfl rfl rfl rfl rfl rfl rfl rfl
      (h.checkX i (by decide)) (h.checkY i (by decide)) (h.onCurve i (by decide))
  for_fields i < 83, "incomplete addition @ " 1 "" =>
    exact gate_of_addIncomplete
      ⟨h.addX (i + 1) (by decide) (by decide), h.addY (i + 1) (by decide) (by decide)⟩

/-- The region `Canonicity checks`: the copies of the input `α` and of `z_84` in row
0; the copy of `α_0 + 2^130 - t_p` and the cells `α_1` and `α_2` in row 1; and the
copies of the last running sum of the range check, of `z_44`, and of `z_43` in
row 2. -/
def canonicityRegion (α z84 a0' a1 a2 z13 z44 z43 : Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [α, a0', z13], Column.cells [0, a1, z44], Column.cells [z84, a2, z43]] []

/-- The cells of a call of multiplication by a base-field element: the region of the
rows, the region that adds the point of window 84, the range check of
`α_0 + 2^130 - t_p`, and the canonicity checks. -/
def baseFieldCells (z x y u ax ay zs : ℕ → Fp) (w : AddWitness) (a0' a1 a2 : Fp)
    (out : Fp × Fp) : Component.«ecc.mul_fixed.base_field_elem».Cells Fp where
  «Base-field elem fixed-base mul (incomplete addition)» :=
    windowRowsRegion nullifierKTable x y ax ay z u
  «Base-field elem fixed-base mul (complete addition)» :=
    addRegion (x 84, y 84) (ax 84, ay 84) out w.lam w.alpha w.beta w.gamma w.delta
  «Lookup range check alpha_0 + 2^130 - t_p» := runningSumRegion zs
  «Canonicity checks» := canonicityRegion (z 0) (z 84) a0' a1 a2 (zs 13) (z 44) (z 43)

/-- Cells that satisfy the gates of multiplication by a base-field element, for the
fixed cells of `nullifierKTable` and the lookup table of the circuit, make a component
`ecc.mul_fixed.base_field_elem`. -/
theorem baseField_constraints {z x y u ax ay zs : ℕ → Fp}
    {lam alpha beta gamma delta a0' a1 a2 : Fp} {out : Fp × Fp}
    (h : BaseFieldElem.Gates rangeWords (tableCoeff nullifierKTable)
      (tableZ nullifierKTable) z x y u ax ay lam alpha beta gamma delta a0' zs a1 a2 out) :
    Component.«ecc.mul_fixed.base_field_elem».Constraints
      (baseFieldCells z x y u ax ay zs ⟨lam, alpha, beta, gamma, delta⟩ a0' a1 a2 out) where
  «Base-field elem fixed-base mul (incomplete addition)» :=
    baseFieldRegion_shape h.rows h.range h.final
  «Base-field elem fixed-base mul (complete addition)» :=
    ⟨gate_of_add (AddWitness.holds_of_completeAdd h.add)⟩
  «Lookup range check alpha_0 + 2^130 - t_p» := runningSumRegion_shape13 h.prime
  «Canonicity checks» := ⟨⟨h.c1, h.c2, h.c3, h.c4, h.a1_range, h.a2_bool, h.c7, h.c8⟩⟩
  «Base-field elem fixed-base mul (complete addition) / x_p» := Eq.refl (x 84)
  «Base-field elem fixed-base mul (complete addition) / y_p» := Eq.refl (y 84)
  «Base-field elem fixed-base mul (complete addition) / x_q» := Eq.refl (ax 84)
  «Base-field elem fixed-base mul (complete addition) / y_q» := Eq.refl (ay 84)
  «Canonicity checks / Copy α» := Eq.refl (z 0)
  «Canonicity checks / Copy z_84_alpha» := Eq.refl (z 84)
  «Canonicity checks / Copy α_0 + 2^130 - t_p» := h.prime.copy.symm
  «Canonicity checks / Copy z_13_alpha_0_prime» := Eq.refl (zs 13)
  «Canonicity checks / Copy z_44_alpha» := Eq.refl (z 44)
  «Canonicity checks / Copy z_43_alpha» := Eq.refl (z 43)

/-- What the cells of a call of multiplication by a base-field element hold, for the
base `B` and the element `α`: the first running sum is `α`, and the result cells hold
the multiple of the base by the integer of `α`. -/
structure BaseFieldHolds (B : Point) (α : Fp)
    (c : Component.«ecc.mul_fixed.base_field_elem».Cells Fp) : Prop where
  input :
    Cell.«Base-field elem fixed-base mul (incomplete addition)».«copy z_0 = alpha»
      c.«Base-field elem fixed-base mul (incomplete addition)» = α
  result :
    (Cell.«Base-field elem fixed-base mul (complete addition)».«x_r»
        c.«Base-field elem fixed-base mul (complete addition)»,
      Cell.«Base-field elem fixed-base mul (complete addition)».«y_r»
        c.«Base-field elem fixed-base mul (complete addition)») = coords (α.val • B)

/-- A call of multiplication by a base-field element is satisfiable for every element,
for a base of the group's order whose window table is `nullifierKTable`. There is no
exceptional element. -/
theorem baseFieldCall_exists {B : Point} (T : IsWindowTable 84 B nullifierKTable)
    (order : q • B = 0) (α : Fp) :
    ∃ c : Component.«ecc.mul_fixed.base_field_elem».Cells Fp,
      Component.«ecc.mul_fixed.base_field_elem».Constraints c ∧ BaseFieldHolds B α c := by
  obtain ⟨z, x, y, u, ax, ay, zs, lam, alpha, beta, gamma, delta, a0', a1, a2, hz, h⟩ :=
    BaseFieldElem.complete T order rangeWords_fullRangeTable α
  exact ⟨_, baseField_constraints h, hz, rfl⟩

end Orchard.Circuit.InsecurePreNu6_2.Value
