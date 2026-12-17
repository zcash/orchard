module

public import Orchard.Circuit.IronwoodRecovery
public import Halo2.Gadgets.Ecc.WitnessPoint

/-!
# The small regions of the IronwoodJoinSplit circuit are satisfiable

For each region of one or two rows that a namespace of the circuit uses directly, the
region from the values of its cells, and the shape it has when those values satisfy the
relation of its gate:

- `muxRegion`, of the shape `mux`;
- `addRegion`, of the shape `c = a + b`;
- `pointRegion2`, of the shapes `witness nonidentity point` and `witness point`;
- `nonzeroRegion`, of the shape `nonzero value`;
- `privateRegion`, of the shapes `load private` and `bind output rho to input nullifier`;
- `leafRegion`, of the shapes `BLAKE3 recovery leaf` and `BLAKE3 recovery root`; and
- `rootRegion`, of the shape `bind nonzero input root to anchor`, with
  `Namespace.«recovery root».cells`.

Every cell holds one of the values the region is built from, so that an equality between
cells of two regions is an equality between those values.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc

/-- The region of a multiplexer: the two inputs, the choice, the output, and the
input that is not selected. -/
def muxRegion (choice left right out other : Fp) : Region Fp where
  advice c _ :=
    if c = 64 then left else if c = 65 then right else if c = 66 then out
    else if c = 67 then other else choice
  fixed _ _ := 0

/-- The region of a multiplexer has the shape `mux`, when the choice is a bit, the
output is the input it selects, and the other output is the other input. -/
theorem muxRegion_shape {choice left right out other : Fp}
    (h : (choice = 0 ∧ out = left ∧ other = right) ∨ (choice = 1 ∧ out = right ∧ other = left)) :
    Shape.«mux» (muxRegion choice left right out other) := by
  refine ⟨⟨?_, ?_, ?_⟩⟩
  all_goals
    rcases h with ⟨rfl, rfl, rfl⟩ | ⟨rfl, rfl, rfl⟩
    all_goals simp [muxRegion, IsBool]

/-- The region of a field addition: the two addends and the sum. -/
def addRegion (a b c : Fp) : Region Fp where
  advice col _ := if col = 7 then a else if col = 8 then b else c
  fixed _ _ := 0

/-- The region of a field addition has the shape `c = a + b`. -/
theorem addRegion_shape {a b c : Fp} (h : c = a + b) : Shape.«c = a + b» (addRegion a b c) := by
  subst h
  exact ⟨⟨by simp [addRegion]⟩⟩

/-- The region of a witnessed point: its two coordinates. -/
def pointRegion2 (pt : Fp × Fp) : Region Fp where
  advice c _ := if c = 0 then pt.1 else pt.2
  fixed _ _ := 0

/-- The region of the coordinates of a point other than the identity has the shape
`witness nonidentity point`. -/
theorem pointRegion2_nonidentity {pt : Fp × Fp} (h : WitnessPointNonId.Constraints pt) :
    Shape.«witness nonidentity point» (pointRegion2 pt) := by
  have e := h.on_curve
  refine ⟨⟨?_⟩⟩
  simp only [pointRegion2, ↓reduceIte, one_ne_zero]
  linear_combination e

/-- The region of the coordinates of a point has the shape `witness point`. -/
theorem pointRegion2_point {pt : Fp × Fp} (h : WitnessPoint.Constraints pt) :
    Shape.«witness point» (pointRegion2 pt) := by
  have e := h.x_zero_or_on_curve
  have e' := h.y_zero_or_on_curve
  refine ⟨⟨?_, ?_⟩⟩
  · simp only [pointRegion2, ↓reduceIte, one_ne_zero]
    linear_combination e
  · simp only [pointRegion2, ↓reduceIte, one_ne_zero]
    linear_combination e'

/-- The region of a value that is not zero: the value and its inverse. -/
def nonzeroRegion (x inv : Fp) : Region Fp where
  advice c _ := if c = 45 then x else inv
  fixed _ _ := 0

/-- The region of a value and its inverse has the shape `nonzero value`. -/
theorem nonzeroRegion_shape {x inv : Fp} (h : x * inv = 1) :
    Shape.«nonzero value» (nonzeroRegion x inv) := by
  refine ⟨⟨?_⟩⟩
  simp only [nonzeroRegion, ↓reduceIte, Nat.reduceEqDiff]
  linear_combination h

/-- A region that holds one value in every cell. -/
def privateRegion (x : Fp) : Region Fp where
  advice _ _ := x
  fixed _ _ := 0

/-- A region has the shape `load private`, which constrains nothing. -/
theorem privateRegion_shape (x : Fp) : Shape.«load private» (privateRegion x) := ⟨⟩

/-- A region has the shape `bind output rho to input nullifier`, which constrains
nothing. -/
theorem privateRegion_bind (x : Fp) :
    Shape.«bind output rho to input nullifier» (privateRegion x) := ⟨⟩

/-- A region that holds `a` in its first row and `b` in the others. -/
def leafRegion (a b : Fp) : Region Fp where
  advice _ o := if o = 0 then a else b
  fixed _ _ := 0

/-- A region has the shape `BLAKE3 recovery leaf`, which constrains nothing. -/
theorem leafRegion_leaf (a b : Fp) : Shape.«BLAKE3 recovery leaf» (leafRegion a b) := ⟨⟩

/-- A region has the shape `BLAKE3 recovery root`, which constrains nothing. -/
theorem leafRegion_root (a b : Fp) : Shape.«BLAKE3 recovery root» (leafRegion a b) := ⟨⟩

/-- The region that binds the root of an input to the anchor: the value of the note,
and the two limbs of the root and of the anchor. -/
def rootRegion (v : Fp) (root anchor : Fp × Fp) : Region Fp where
  advice c o :=
    if c = 0 then v else if c = 1 then (if o = 0 then root.1 else root.2)
    else if o = 0 then anchor.1 else anchor.2
  fixed _ _ := 0

/-- The region that binds the root of an input to the anchor has the shape
`bind nonzero input root to anchor`, when the value is zero or the root is the anchor. -/
theorem rootRegion_shape {v : Fp} {root anchor : Fp × Fp} (h : v = 0 ∨ root = anchor) :
    Shape.«bind nonzero input root to anchor» (rootRegion v root anchor) := by
  refine ⟨⟨?_⟩, ⟨?_⟩⟩
  all_goals
    rcases h with rfl | rfl
    all_goals simp [rootRegion]

/-- The cells of the recovery root of an input, from the value of its note, the two
limbs of its root, and the two limbs of the anchor. -/
def Namespace.«recovery root».cells (v : Fp) (root anchor : Fp × Fp) :
    Namespace.«recovery root».Cells Fp where
  «BLAKE3 recovery root» := leafRegion root.1 root.2
  «bind nonzero input root to anchor» := rootRegion v root anchor

/-- The cells of the recovery root of an input satisfy its constraints, when the value
is zero or the root is the anchor, and the anchor is the public one. -/
theorem Namespace.«recovery root».cells_constraints {v : Fp} {root anchor : Fp × Fp}
    {instances : ℕ → ℕ → Fp} (h : v = 0 ∨ root = anchor) (h0 : anchor.1 = instances 0 0)
    (h1 : anchor.2 = instances 0 1) :
    Namespace.«recovery root».Constraints (Namespace.«recovery root».cells v root anchor)
      instances := by
  constructor
  case «bind nonzero input root to anchor / public anchor limb» => exact h0
  case «bind nonzero input root to anchor / public anchor limb #1» => exact h1
  all_goals first
    | exact rootRegion_shape h
    | exact leafRegion_root _ _
    | exact rfl

end Orchard.Circuit.IronwoodRecovery
