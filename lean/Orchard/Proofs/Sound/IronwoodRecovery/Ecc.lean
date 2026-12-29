module

public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Halo2.Gadgets.Ecc.Basic
public import Halo2.Gadgets.Ecc.AddCompact

/-!
# The elliptic-curve gates of the `IronwoodRecovery` circuit

The gates that witness and add points, read off the transcription at any region and
offset, as the statements of `Halo2.Gadgets.Ecc`. The columns are those of the ECC
chip: the first operand in advice columns 0 and 1, the second in 2 and 3 with the sum
in the same columns on the next row, and, for the gate `complete Pallas addition`, the
identity indicators of the first operand, the second operand, and the sum in 4 to 6.
A region of many rows applies these gates at many offsets, so the lemmas about a gate
are over the columns.

The gate `complete Pallas addition` is the gate of
`Halo2.Gadgets.Ecc.AddCompact` (`Gate.«complete Pallas addition».compact`). It makes
its operand cells hold points, so its contract has no hypothesis on them
(`Gate.«complete Pallas addition».contract`).

The regions that `witness_point`, `witness_point_non_id`, and `add` produce have one
gate each. Their lemmas are stated of the shape, over the cells of the region by
name, so they apply to every region of that shape wherever a namespace of the
circuit holds it.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Arithmetic

/-- The gate `witness point`: the cells hold the identity or coordinates on the curve. -/
theorem witness_point_sound {r : Region Fp} {off : Int} (g : Gate.«witness point» r off) :
    OnCurve (r.advice 0 off, r.advice 1 off) ∨ (r.advice 0 off, r.advice 1 off) = (0, 0) :=
  witnessPoint_sound g.«x == 0 v on_curve» g.«y == 0 v on_curve»

/-- The gate `witness point`: the cells hold a point. -/
theorem witness_point_exists {r : Region Fp} {off : Int} (g : Gate.«witness point» r off) :
    ∃ P : Point, coords P = (r.advice 0 off, r.advice 1 off) :=
  exists_point_of_onCurve_or_zero (witness_point_sound g)

/-- The gate `witness non-identity point`: the cells hold coordinates on the curve. -/
theorem witness_non_identity_point_sound {r : Region Fp} {off : Int}
    (g : Gate.«witness non-identity point» r off) :
    OnCurve (r.advice 0 off, r.advice 1 off) :=
  witnessNonIdentityPoint_sound g.«on_curve»

/-- The gate `witness non-identity point`: the cells hold a point other than the identity. -/
theorem witness_non_identity_point_exists {r : Region Fp} {off : Int}
    (g : Gate.«witness non-identity point» r off) :
    ∃ P : Point, P ≠ 0 ∧ coords P = (r.advice 0 off, r.advice 1 off) :=
  exists_point_of_onCurve (witness_non_identity_point_sound g)

/-- The gate `incomplete addition` on cells that hold two points other than the
identity with different `x`-coordinates: the cells of the next row hold their sum,
which is not the identity. -/
theorem incomplete_addition_sound {r : Region Fp} {off : Int}
    (g : Gate.«incomplete addition» r off) {P Q : Point} (hP : P ≠ 0) (hQ : Q ≠ 0)
    (hp : (r.advice 0 off, r.advice 1 off) = coords P)
    (hq : (r.advice 2 off, r.advice 3 off) = coords Q)
    (hne : r.advice 0 off ≠ r.advice 2 off) :
    (r.advice 2 (off + 1), r.advice 3 (off + 1)) = coords (P + Q) ∧ P + Q ≠ 0 :=
  incompleteAdd_sound g.«x_r» g.«y_r» hP hQ hp hq hne

/-- The gate `incomplete addition` on cells that hold points: the two inputs differ in
`x`, or they are the same point, in which case the gate says nothing of the next row. -/
theorem incomplete_addition_x_ne_or_eq {r : Region Fp} {off : Int}
    (g : Gate.«incomplete addition» r off) {P Q : Point}
    (hp : (r.advice 0 off, r.advice 1 off) = coords P)
    (hq : (r.advice 2 off, r.advice 3 off) = coords Q) :
    r.advice 0 off ≠ r.advice 2 off ∨ P = Q :=
  incompleteAdd_x_ne_or_eq g.«x_r» hp hq

/-- The gate `complete Pallas addition` at an offset is the gate of the library over
the operand and indicator cells of that row and the sum cells of the next. -/
theorem Arithmetic.Gate.«complete Pallas addition».compact {r : Region Fp} {off : Int}
    (g : Gate.«complete Pallas addition» r off) :
    AddCompact.Constraints (r.advice 0 off, r.advice 1 off) (r.advice 2 off, r.advice 3 off)
      (r.advice 2 (off + 1), r.advice 3 (off + 1))
      (r.advice 4 off) (r.advice 5 off) (r.advice 6 off) :=
  ⟨g.«constraint», g.«constraint #1», g.«constraint #2», g.«constraint #3»,
    g.«constraint #4», g.«constraint #5», g.«constraint #6», g.«constraint #7»,
    g.«constraint #8», g.«constraint #9», g.«constraint #10», g.«constraint #11»,
    g.«constraint #12», g.«constraint #13»⟩

/-- The gate `complete Pallas addition`: the operand cells hold two points, and the
cells of the next row hold their sum, in every case of the group law. -/
theorem Arithmetic.Gate.«complete Pallas addition».contract {r : Region Fp} {off : Int}
    (g : Gate.«complete Pallas addition» r off) :
    AddCompact.Contract (r.advice 0 off, r.advice 1 off) (r.advice 2 off, r.advice 3 off)
      (r.advice 2 (off + 1), r.advice 3 (off + 1)) :=
  AddCompact.sound g.compact

/-- The gate `complete Pallas addition` on cells that hold two points: the cells of
the next row hold their sum, in every case of the group law. -/
theorem complete_addition_sound {r : Region Fp} {off : Int}
    (g : Gate.«complete Pallas addition» r off) {P Q : Point}
    (hp : (r.advice 0 off, r.advice 1 off) = coords P)
    (hq : (r.advice 2 off, r.advice 3 off) = coords Q) :
    (r.advice 2 (off + 1), r.advice 3 (off + 1)) = coords (P + Q) :=
  g.contract.add P Q hp hq

/-! ## The regions of one gate -/

/-- A region of `witness_point` holds the identity or coordinates on the curve. -/
theorem Arithmetic.Shape.«witness point».sound {r : Region Fp} (h : Shape.«witness point» r) :
    OnCurve (Cell.«witness point».«x» r, Cell.«witness point».«y» r) ∨
      (Cell.«witness point».«x» r, Cell.«witness point».«y» r) = (0, 0) :=
  witness_point_sound h.«witness point @ 0»

/-- A region of `witness_point` holds a point. -/
theorem Arithmetic.Shape.«witness point».exists_point {r : Region Fp} (h : Shape.«witness point» r) :
    ∃ P : Point, coords P = (Cell.«witness point».«x» r, Cell.«witness point».«y» r) :=
  witness_point_exists h.«witness point @ 0»

/-- A region of `witness_point_non_id` holds coordinates on the curve. -/
theorem Arithmetic.Shape.«witness nonidentity point».sound {r : Region Fp}
    (h : Shape.«witness nonidentity point» r) :
    OnCurve (Cell.«witness nonidentity point».«x» r, Cell.«witness nonidentity point».«y» r) :=
  witness_non_identity_point_sound h.«witness non-identity point @ 0»

/-- A region of `witness_point_non_id` holds a point other than the identity. -/
theorem Arithmetic.Shape.«witness nonidentity point».exists_point {r : Region Fp}
    (h : Shape.«witness nonidentity point» r) :
    ∃ P : Point, P ≠ 0 ∧ coords P =
      (Cell.«witness nonidentity point».«x» r, Cell.«witness nonidentity point».«y» r) :=
  witness_non_identity_point_exists h.«witness non-identity point @ 0»

/-- A region of `add` satisfies the gate of the library, over its operand cells, its
sum cells, and its three identity indicators, each by name. -/
theorem Arithmetic.Shape.«complete point addition».constraints {r : Region Fp}
    (h : Shape.«complete point addition» r) :
    AddCompact.Constraints
      (Cell.«complete point addition».«x» r, Cell.«complete point addition».«y» r)
      (Cell.«complete point addition».«x #1» r, Cell.«complete point addition».«y #1» r)
      (Cell.«complete point addition».«sum x» r, Cell.«complete point addition».«sum y» r)
      (Cell.«complete point addition».«identity indicator» r)
      (Cell.«complete point addition».«identity indicator #1» r)
      (Cell.«complete point addition».«identity indicator #2» r) :=
  h.«complete Pallas addition @ 0».compact

/-- A region of `add` provides the contract of the instruction: its operand cells hold
two points, and its sum cells hold their sum. -/
theorem Arithmetic.Shape.«complete point addition».contract {r : Region Fp}
    (h : Shape.«complete point addition» r) :
    AddCompact.Contract
      (Cell.«complete point addition».«x» r, Cell.«complete point addition».«y» r)
      (Cell.«complete point addition».«x #1» r, Cell.«complete point addition».«y #1» r)
      (Cell.«complete point addition».«sum x» r, Cell.«complete point addition».«sum y» r) :=
  AddCompact.sound h.constraints

end Orchard.Circuit.IronwoodRecovery
