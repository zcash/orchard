-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Mul.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.Lookup
public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulRows
public import Halo2.Gadgets.Utilities.LookupRangeCheck

/-!
# Variable-base scalar multiplication computes `[ivk] g_d_old` in the `InsecurePreNu6_2` circuit

A call of `NonIdentityPoint::mul` is a namespace of the component `ecc.mul`: a region
of shape `variable-base scalar mul`, and the namespace `overflow check` of three
regions, of shapes `s = alpha + k_254 ⋅ 2^130`, `13 words range check`, and
`overflow check`. `MulRows.lean` names the cells of the call by role (`VarMul.cells`,
`VarMul.baseCells`, and `VarMul.componentCells`). `Component.«ecc.mul».constraints` proves
`Halo2.Gadgets.Ecc.Mul.Constraints` from `Component.«ecc.mul».Constraints`, which
states the shapes of the four regions and the equalities between their cells, and
`Component.«ecc.mul».contract` is the contract of the instruction,
`Halo2.Gadgets.Ecc.Mul.Contract`, by `Halo2.Gadgets.Ecc.Mul.sound`. The one equality
that leaves the component, the copy of the scalar into the overflow check, is a
hypothesis of both.

The contract is over the seven groups of cells that the region reads the base from,
and requires that every group holds the base. The circuit calls the instruction once,
as `[ivk] g_d_old`, and copies `g_d_old`, the point of the region `gd_old`, into six
of the groups: both operands of the doubling, the three complete rounds, and the last
bit. The seventh group is the cells of the first row of the incomplete additions,
which `Orchard.Proofs.View.mulBase` names. That they hold `g_d_old` is the hypothesis
of `VarMul.base_anchored` and of `VarMul.pkd_old_derived`; with it, the contract is
`Halo2.Gadgets.Ecc.Mul.AnchoredContract` over `g_d_old`.

That `q` annihilates the base is the hypothesis `order`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Proofs

namespace VarMul

/-! ## The regions of an instance -/

/-- The overflow check, over the cells of the three regions. The hypotheses after the
shapes are the copy constraints between the regions: the overflow check copies the
running sums `z_0`, `z_130`, and `k_254` of the multiplication, the scalar, and what
the range check leaves of `s`, and the range check copies `s`. -/
theorem overflow_constraints {r rr ro : Region Fp} {alpha : Fp}
    (hr : Shape.«13 words range check» rr) (ho : Shape.«overflow check» ro)
    (hz0 : Cell.«overflow check».«copy z_0» ro = Cell.«variable-base scalar mul».«z_0» r)
    (hz130 : Cell.«overflow check».«copy z_130» ro =
      Cell.«variable-base scalar mul».«z #124» r)
    (hk254 : Cell.«overflow check».«copy k_254» ro =
      Cell.«variable-base scalar mul».«z» r)
    (halpha : Cell.«overflow check».«copy original alpha» ro = alpha)
    (hsml : Cell.«overflow check».«copy s_minus_lo_130» ro =
      Cell.«13 words range check».«z_13» rr)
    (hs : Cell.«13 words range check».«z_0» rr = Cell.«overflow check».«copy s» ro) :
    Mul.Overflow.Constraints alpha (r.advice 9 136) (hiZ r 125) (hiZ r 1)
      (ro.advice 8 1) (ro.advice 6 2) (rangeCells rr) := by
  have g := ho.«overflow checks @ 1»
  have s_check : ro.advice 8 1 - (ro.advice 7 1
      + ro.advice 7 0 * (((2 ^ 124 : ℕ) : Fp) * 64)) = 0 := g.«s_check»
  have recovery : ro.advice 6 0 - ro.advice 7 1
      - 45560315531506369815346746415080538113 = 0 := g.«recovery»
  have lo_zero : ro.advice 7 0 * (ro.advice 6 1 - ((2 ^ 124 : ℕ) : Fp)) = 0 := g.«lo_zero»
  have s_minus_lo : ro.advice 7 0 * ro.advice 7 2 = 0 := g.«s_minus_lo_130_check»
  have canonicity : (1 - ro.advice 7 0) * (1 - ro.advice 6 1 * ro.advice 6 2)
      * ro.advice 7 2 = 0 := g.«canonicity»
  have e0 : ro.advice 6 0 = r.advice 9 136 := hz0
  have e130 : ro.advice 6 1 = hiZ r 125 := hz130
  have ek : ro.advice 7 0 = hiZ r 1 := hk254
  have ea : ro.advice 7 1 = alpha := halpha
  have esml : ro.advice 7 2 = rangeCells rr 13 := hsml
  rw [e0, ea] at recovery
  rw [ek, ea] at s_check
  rw [ek, e130] at lo_zero
  rw [ek, esml] at s_minus_lo
  rw [ek, e130, esml] at canonicity
  refine ⟨?_, ?_, ?_, s_minus_lo, canonicity, Shape.«13 words range check».contract hr hs⟩
  · push_cast at s_check
    linear_combination s_check
  · rw [Mul.tq]
    push_cast
    linear_combination recovery
  · push_cast at lo_zero
    linear_combination lo_zero

/-- The seven groups of cells that a region of shape `variable-base scalar mul` reads
the base from are anchored to a base when each of their fourteen cells equals the
coordinate of the base that it copies. -/
theorem baseCells_anchored {r : Region Fp} {x y : Fp}
    (double_x_p : Cell.«variable-base scalar mul».«x_p» r = x)
    (double_y_p : Cell.«variable-base scalar mul».«y_p» r = y)
    (double_x_q : Cell.«variable-base scalar mul».«x_q» r = x)
    (double_y_q : Cell.«variable-base scalar mul».«y_q» r = y)
    (incomplete_x : Cell.«variable-base scalar mul».«x_p #1» r = x)
    (incomplete_y : Cell.«variable-base scalar mul».«y_p #1» r = y)
    (complete1_x : Cell.«variable-base scalar mul».«x_p #127» r = x)
    (complete1_y : Cell.«variable-base scalar mul».«Copy `base.y`» r = y)
    (complete2_x : Cell.«variable-base scalar mul».«x_p #129» r = x)
    (complete2_y : Cell.«variable-base scalar mul».«Copy `base.y` #1» r = y)
    (complete3_x : Cell.«variable-base scalar mul».«x_p #131» r = x)
    (complete3_y : Cell.«variable-base scalar mul».«Copy `base.y` #2» r = y)
    (lsb_x : Cell.«variable-base scalar mul».«copy base_x» r = x)
    (lsb_y : Cell.«variable-base scalar mul».«copy base_y» r = y) :
    (baseCells r).Anchored (x, y) :=
  ⟨congrArg₂ Prod.mk double_x_p double_y_p, congrArg₂ Prod.mk double_x_q double_y_q,
    congrArg₂ Prod.mk incomplete_x incomplete_y, congrArg₂ Prod.mk complete1_x complete1_y,
    congrArg₂ Prod.mk complete2_x complete2_y, congrArg₂ Prod.mk complete3_x complete3_y,
    congrArg₂ Prod.mk lsb_x lsb_y⟩

end VarMul

/-! ## A call of the instruction -/

section Component
variable {n : Component.«ecc.mul».Cells Fp} {alpha : Fp}

/-- A call of `mul` satisfies the constraints of the instruction. The component
states every copy constraint between its regions; the hypothesis is the one that
leaves it, the copy of the scalar into the overflow check. -/
theorem Component.«ecc.mul».constraints (h : Component.«ecc.mul».Constraints n)
    (halpha : Cell.«overflow check».«copy original alpha»
      n.«overflow check».«overflow check» = alpha) :
    Mul.Constraints (VarMul.componentCells n alpha) where
  double := VarMul.completeAdd h.«variable-base scalar mul».«complete addition @ 0»
  z_init := VarMul.z_init h.«variable-base scalar mul»
  hi_x := VarMul.start_hi_x h.«variable-base scalar mul»
  hi := VarMul.hi_constraints h.«variable-base scalar mul»
  lo_x := VarMul.start_lo_x h.«variable-base scalar mul»
  lo_z := VarMul.start_lo_z h.«variable-base scalar mul»
  lo := VarMul.lo_constraints h.«variable-base scalar mul»
  complete_acc := rfl
  complete_z := VarMul.start_complete_z h.«variable-base scalar mul»
  complete := VarMul.complete_constraints h.«variable-base scalar mul»
  lsb := VarMul.lsb_constraints h.«variable-base scalar mul»
  overflow :=
    VarMul.overflow_constraints h.«overflow check».«decompose s_{0..=129}»
      h.«overflow check».«overflow check»
      h.«overflow check / overflow check / copy z_0»
      h.«overflow check / overflow check / copy z_130»
      h.«overflow check / overflow check / copy k_254»
      halpha
      h.«overflow check».«overflow check / copy s_minus_lo_130»
      (h.«overflow check».«decompose s_{0..=129} / z_0».trans
        h.«overflow check».«overflow check / copy s».symm)

/-- A call of `mul`: when the seven groups of cells that the region reads the base
from hold a point `B` other than the identity that `q` annihilates, the result cells
hold `[alpha.val] B`. The hypothesis after the component is the copy of the scalar
into the overflow check. -/
theorem Component.«ecc.mul».contract (h : Component.«ecc.mul».Constraints n)
    (halpha : Cell.«overflow check».«copy original alpha»
      n.«overflow check».«overflow check» = alpha) :
    Mul.Contract alpha (VarMul.baseCells n.«variable-base scalar mul»)
      (Cell.«variable-base scalar mul».«x_r #7» n.«variable-base scalar mul»,
        Cell.«variable-base scalar mul».«y_r #7» n.«variable-base scalar mul») :=
  Mul.sound (Component.«ecc.mul».constraints h halpha)

/-- A call of `mul` whose seven groups of base cells are copies of the base `base`
of the instruction: when the base holds a point `B` other than the identity that `q`
annihilates, the result cells hold `[alpha.val] B`. -/
theorem Component.«ecc.mul».anchored_contract (h : Component.«ecc.mul».Constraints n)
    (halpha : Cell.«overflow check».«copy original alpha»
      n.«overflow check».«overflow check» = alpha)
    {base : Fp × Fp} (hbase : (VarMul.baseCells n.«variable-base scalar mul»).Anchored base) :
    Mul.AnchoredContract alpha base
      (Cell.«variable-base scalar mul».«x_r #7» n.«variable-base scalar mul»,
        Cell.«variable-base scalar mul».«y_r #7» n.«variable-base scalar mul») :=
  Mul.sound_anchored (Component.«ecc.mul».constraints h halpha) hbase

end Component

/-! ## The multiplication of the circuit -/

namespace VarMul

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The contract of `mul` for the multiplication of the circuit, over `ivk`, the seven
groups of cells that the region reads the base from, and its result cells. Nothing is
assumed of the base cells. -/
theorem contract (h : Action c instances) :
    Mul.Contract (view c instances).intermediate.ivk
      (baseCells c.«[ivk] g_d_old».«variable-base scalar mul»)
      (Cell.«variable-base scalar mul».«x_r #7» c.«[ivk] g_d_old».«variable-base scalar mul»,
        Cell.«variable-base scalar mul».«y_r #7» c.«[ivk] g_d_old».«variable-base scalar mul») :=
  Component.«ecc.mul».contract h.«[ivk] g_d_old»
    h.«[ivk] g_d_old / overflow check / overflow check / copy original alpha»

/-- Every group of base cells of the multiplication is a copy of `g_d_old`, the point
of the region `gd_old`. The circuit states six of the copies. The seventh, of the
cells that the first row of the incomplete additions reads, is the hypothesis
`hbase`. -/
theorem base_anchored (h : Action c instances)
    (hbase : (view c instances).mulBase = (view c instances).witness.gdOld) :
    (baseCells c.«[ivk] g_d_old».«variable-base scalar mul»).Anchored
      (view c instances).witness.gdOld :=
  baseCells_anchored
    h.«[ivk] g_d_old / variable-base scalar mul / x_p»
    h.«[ivk] g_d_old / variable-base scalar mul / y_p»
    h.«[ivk] g_d_old / variable-base scalar mul / x_q»
    h.«[ivk] g_d_old / variable-base scalar mul / y_q»
    (congrArg Prod.fst hbase)
    (congrArg Prod.snd hbase)
    h.«[ivk] g_d_old / variable-base scalar mul / x_p #127»
    h.«[ivk] g_d_old / variable-base scalar mul / Copy `base.y`»
    h.«[ivk] g_d_old / variable-base scalar mul / x_p #129»
    h.«[ivk] g_d_old / variable-base scalar mul / Copy `base.y` #1»
    h.«[ivk] g_d_old / variable-base scalar mul / x_p #131»
    h.«[ivk] g_d_old / variable-base scalar mul / Copy `base.y` #2»
    h.«[ivk] g_d_old / variable-base scalar mul / copy base_x»
    h.«[ivk] g_d_old / variable-base scalar mul / copy base_y»

/-- The contract of `mul` over the base of the instruction, `g_d_old`, provided that
the base that the rows of incomplete addition add is a copy of it. -/
theorem anchored_contract (h : Action c instances)
    (hbase : (view c instances).mulBase = (view c instances).witness.gdOld) :
    Mul.AnchoredContract (view c instances).intermediate.ivk
      (view c instances).witness.gdOld
      (Cell.«variable-base scalar mul».«x_r #7» c.«[ivk] g_d_old».«variable-base scalar mul»,
        Cell.«variable-base scalar mul».«y_r #7» c.«[ivk] g_d_old».«variable-base scalar mul») :=
  (contract h).anchored (base_anchored h hbase)

/-- Variable-base scalar multiplication computes `[ivk] g_d_old`, in a group of order
`q`, provided that the base its rows of incomplete addition add is `g_d_old`. -/
theorem pkd_old_derived (order : ∀ P : Point, Halo2.Gadgets.Pasta.q • P = 0)
    (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      (view c instances).mulBase = (view c instances).witness.gdOld →
      (aux.pkdOld : Halo2.Gadgets.Pasta.Point) =
        (view c instances).intermediate.ivk.val • (aux.gdOld : Halo2.Gadgets.Pasta.Point) := by
  intro aux hdec hbase
  have hres := anchored_contract h hbase (aux.gdOld : Point) aux.gdOld.property (order _)
    hdec.gdOld
  have hpkd : (view c instances).witness.pkdOld =
      (Cell.«variable-base scalar mul».«x_r #7» c.«[ivk] g_d_old».«variable-base scalar mul»,
        Cell.«variable-base scalar mul».«y_r #7» c.«[ivk] g_d_old».«variable-base scalar mul») :=
    Prod.ext h.«witness pk_d_old / x» h.«witness pk_d_old / y»
  apply Halo2.Gadgets.Ecc.coords_injective
  rw [← hdec.pkdOld, hpkd]
  exact hres

end VarMul

end Orchard.Circuit.InsecurePreNu6_2
