-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Ecc.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.View
public import Orchard.Spec.Action
public import Halo2.Gadgets.Ecc.Basic
public import Halo2.Gadgets.Ecc.Add

/-!
# The elliptic-curve gates of the `InsecurePreNu6_2` circuit

The gates that witness and add points, read off the transcription at any region and
offset, as the statements of `Halo2.Gadgets.Ecc`. The columns are those of
the ECC chip: `x_p`, `y_p` in advice columns 0 and 1, `x_q`, `y_q` in 2 and 3 with
the sum `x_r`, `y_r` in the same columns on the next row, and `λ`, `α`, `β`, `γ`, `δ`
in 4 to 8. A region of many rows applies these gates at many offsets, so the lemmas
about a gate are over the columns.

The regions that `witness_point`, `witness_point_non_id`, and `add` produce have one
gate each. Their lemmas are stated of the shape, over the cells of the region by
name, so they apply to every region of that shape wherever a namespace of the
circuit holds it.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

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

/-- The gate `complete addition` on cells that hold two points: the cells of the next
row hold their sum, in every case of the group law. -/
theorem complete_addition_sound {r : Region Fp} {off : Int}
    (g : Gate.«complete addition» r off) {P Q : Point}
    (hp : (r.advice 0 off, r.advice 1 off) = coords P)
    (hq : (r.advice 2 off, r.advice 3 off) = coords Q) :
    (r.advice 2 (off + 1), r.advice 3 (off + 1)) = coords (P + Q) :=
  completeAdd_sound g.«1» g.«2» g.«3a» g.«3b» g.«3c» g.«3d» g.«4a» g.«4b» g.«5a» g.«5b»
    g.«6a» g.«6b» hp hq

/-! ## The regions of one gate -/

/-- A region of `witness_point` holds the identity or coordinates on the curve. -/
theorem Shape.«witness point».sound {r : Region Fp} (h : Shape.«witness point» r) :
    OnCurve (Cell.«witness point».«x» r, Cell.«witness point».«y» r) ∨
      (Cell.«witness point».«x» r, Cell.«witness point».«y» r) = (0, 0) :=
  witness_point_sound h.«witness point @ 0»

/-- A region of `witness_point` holds a point. -/
theorem Shape.«witness point».exists_point {r : Region Fp} (h : Shape.«witness point» r) :
    ∃ P : Point, coords P = (Cell.«witness point».«x» r, Cell.«witness point».«y» r) :=
  witness_point_exists h.«witness point @ 0»

/-- A region of `witness_point_non_id` holds coordinates on the curve. -/
theorem Shape.«witness non-identity point».sound {r : Region Fp}
    (h : Shape.«witness non-identity point» r) :
    OnCurve (Cell.«witness non-identity point».«x» r, Cell.«witness non-identity point».«y» r) :=
  witness_non_identity_point_sound h.«witness non-identity point @ 0»

/-- A region of `witness_point_non_id` holds a point other than the identity. -/
theorem Shape.«witness non-identity point».exists_point {r : Region Fp}
    (h : Shape.«witness non-identity point» r) :
    ∃ P : Point, P ≠ 0 ∧ coords P =
      (Cell.«witness non-identity point».«x» r, Cell.«witness non-identity point».«y» r) :=
  witness_non_identity_point_exists h.«witness non-identity point @ 0»

/-- A region of `add` provides the contract of the instruction: when its operand cells
hold points, its result cells hold their sum. -/
theorem Shape.«complete point addition».contract {r : Region Fp}
    (h : Shape.«complete point addition» r) :
    Add.Contract
      (Cell.«complete point addition».«x_p» r, Cell.«complete point addition».«y_p» r)
      (Cell.«complete point addition».«x_q» r, Cell.«complete point addition».«y_q» r)
      (Cell.«complete point addition».«x_r» r, Cell.«complete point addition».«y_r» r) :=
  have g := h.«complete addition @ 0»
  Add.sound (lam := Cell.«complete point addition».«λ» r)
    (alpha := Cell.«complete point addition».«α» r)
    (beta := Cell.«complete point addition».«β» r)
    (gamma := Cell.«complete point addition».«γ» r)
    (delta := Cell.«complete point addition».«δ» r)
    ⟨g.«1», g.«2», g.«3a», g.«3b», g.«3c», g.«3d», g.«4a», g.«4b», g.«5a», g.«5b», g.«6a»,
      g.«6b»⟩

end Orchard.Circuit.InsecurePreNu6_2
