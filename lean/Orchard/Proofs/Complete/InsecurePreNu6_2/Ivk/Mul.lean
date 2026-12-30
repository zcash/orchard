-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Ivk/Mul.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Regions
public import Halo2.Gadgets.Ecc.Mul
import Mathlib.Tactic.LinearCombination

/-!
# The component `[ivk] g_d_old` is satisfiable

The converse of `Orchard/Proofs/Sound/InsecurePreNu6_2/Mul.lean`: cells that satisfy the
gates of `Halo2.Gadgets.Ecc.Mul` make a component `ecc.mul`, and for every scalar and
every base other than the identity that `q` annihilates, the component has cells that
satisfy it, with the base in every group of base cells and the multiple of the base in
the result cells (`ivkMul_complete`). `IvkMulInterface` is what the circuit reads of the
component, and `IvkMulAnchored` what a circuit with `CircuitVersion::AnchoredBase` reads
besides: the cells of the first row of the incomplete additions.

`mulRegion` is the region `variable-base scalar mul` for the cells `c` of an instance
of `mul`, each in the column and at the offset where `Config::assign` of
`halo2_gadgets/src/ecc/chip/mul.rs` assigns it, and `mulRegion_shape` proves its
shape from `Mul.Gates`. The gates of the library state each of the eight complete
additions of the region with some slope and inverses; the region holds them in cells,
so `Mul.MulAdds` of the library states the additions over those cells, and
`Mul.mulAdds_exists` gives them from `Mul.Gates`. `mulAssignedCells` and
`mulAssigned_constraints` are the component with the three regions of the overflow
check.

The layout of the region, by offset: row 0 doubles the base; rows 2 to 126 are the
high half and rows 2 to 127 the low half of the incomplete additions; rows 129 to 134
are the complete rounds; row 135 is the last bit, with the result in row 136.

The declarations that only this part uses are in the namespace `Ivk`; the lookups, the
range check, and the complete addition are in the shared
`Orchard/Proofs/Complete/InsecurePreNu6_2/Regions.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Ecc.Mul (MulAdds mulAdds_exists)

namespace Ivk
open Regions

/-! ## The gates of the incomplete additions -/

section Gates
open Mul.Incomplete (derivedY derivedY_eq)
variable {r : Region Fp} {o : ℤ}

/-- The gate `q_mul_1 == 1 checks` of the high half: the cell at `o` holds the
`y`-coordinate that the gradients of the next row derive. -/
theorem gate_of_hiInit
    (g : r.advice 4 o - derivedY (r.advice 0 (o + 1)) (r.advice 3 (o + 1)) (r.advice 4 (o + 1))
      (r.advice 5 (o + 1)) = 0) :
    Gate.«q_mul_1 == 1 checks» r o := by
  rw [derivedY_eq] at g
  exact ⟨g⟩

/-- The gate `q_mul_2 == 1 checks` of a row of the high half other than its last. -/
theorem gate_of_hiRow
    (bx : r.advice 0 o - r.advice 0 (o + 1) = 0) (by' : r.advice 1 o - r.advice 1 (o + 1) = 0)
    (bool : (r.advice 9 o - r.advice 9 (o - 1) * 2)
      * (1 - (r.advice 9 o - r.advice 9 (o - 1) * 2)) = 0)
    (g1 : r.advice 4 o * (r.advice 3 o - r.advice 0 o)
      - derivedY (r.advice 0 o) (r.advice 3 o) (r.advice 4 o) (r.advice 5 o)
      + ((r.advice 9 o - r.advice 9 (o - 1) * 2) * 2 - 1) * r.advice 1 o = 0)
    (sec : r.advice 5 o * r.advice 5 o - r.advice 3 (o + 1)
      - (r.advice 4 o * r.advice 4 o - r.advice 3 o - r.advice 0 o) - r.advice 3 o = 0)
    (g2 : r.advice 5 o * (r.advice 3 o - r.advice 3 (o + 1))
      - derivedY (r.advice 0 o) (r.advice 3 o) (r.advice 4 o) (r.advice 5 o)
      - derivedY (r.advice 0 (o + 1)) (r.advice 3 (o + 1)) (r.advice 4 (o + 1))
        (r.advice 5 (o + 1)) = 0) :
    Gate.«q_mul_2 == 1 checks» r o := by
  simp only [derivedY_eq] at g1 g2
  exact ⟨bx, by', isBool_of_mul bool, g1, sec, g2⟩

/-- The gate `q_mul_3 == 1 checks` of the last row of the high half, whose result has
its `y`-coordinate in the cell of the next row. -/
theorem gate_of_hiLast
    (bool : (r.advice 9 o - r.advice 9 (o - 1) * 2)
      * (1 - (r.advice 9 o - r.advice 9 (o - 1) * 2)) = 0)
    (g1 : r.advice 4 o * (r.advice 3 o - r.advice 0 o)
      - derivedY (r.advice 0 o) (r.advice 3 o) (r.advice 4 o) (r.advice 5 o)
      + ((r.advice 9 o - r.advice 9 (o - 1) * 2) * 2 - 1) * r.advice 1 o = 0)
    (sec : r.advice 5 o * r.advice 5 o - r.advice 3 (o + 1)
      - (r.advice 4 o * r.advice 4 o - r.advice 3 o - r.advice 0 o) - r.advice 3 o = 0)
    (g2 : r.advice 5 o * (r.advice 3 o - r.advice 3 (o + 1))
      - derivedY (r.advice 0 o) (r.advice 3 o) (r.advice 4 o) (r.advice 5 o)
      - r.advice 4 (o + 1) = 0) :
    Gate.«q_mul_3 == 1 checks» r o := by
  simp only [derivedY_eq] at g1 g2
  exact ⟨isBool_of_mul bool, g1, sec, g2⟩

/-- The gate `q_mul_1 == 1 checks #1` of the low half. -/
theorem gate_of_loInit
    (g : r.advice 8 o - derivedY (r.advice 0 (o + 1)) (r.advice 7 (o + 1)) (r.advice 8 (o + 1))
      (r.advice 2 (o + 1)) = 0) :
    Gate.«q_mul_1 == 1 checks #1» r o := by
  rw [derivedY_eq] at g
  exact ⟨g⟩

/-- The gate `q_mul_2 == 1 checks #1` of a row of the low half other than its last. -/
theorem gate_of_loRow
    (bx : r.advice 0 o - r.advice 0 (o + 1) = 0) (by' : r.advice 1 o - r.advice 1 (o + 1) = 0)
    (bool : (r.advice 6 o - r.advice 6 (o - 1) * 2)
      * (1 - (r.advice 6 o - r.advice 6 (o - 1) * 2)) = 0)
    (g1 : r.advice 8 o * (r.advice 7 o - r.advice 0 o)
      - derivedY (r.advice 0 o) (r.advice 7 o) (r.advice 8 o) (r.advice 2 o)
      + ((r.advice 6 o - r.advice 6 (o - 1) * 2) * 2 - 1) * r.advice 1 o = 0)
    (sec : r.advice 2 o * r.advice 2 o - r.advice 7 (o + 1)
      - (r.advice 8 o * r.advice 8 o - r.advice 7 o - r.advice 0 o) - r.advice 7 o = 0)
    (g2 : r.advice 2 o * (r.advice 7 o - r.advice 7 (o + 1))
      - derivedY (r.advice 0 o) (r.advice 7 o) (r.advice 8 o) (r.advice 2 o)
      - derivedY (r.advice 0 (o + 1)) (r.advice 7 (o + 1)) (r.advice 8 (o + 1))
        (r.advice 2 (o + 1)) = 0) :
    Gate.«q_mul_2 == 1 checks #1» r o := by
  simp only [derivedY_eq] at g1 g2
  exact ⟨bx, by', isBool_of_mul bool, g1, sec, g2⟩

/-- The gate `q_mul_3 == 1 checks #1` of the last row of the low half. -/
theorem gate_of_loLast
    (bool : (r.advice 6 o - r.advice 6 (o - 1) * 2)
      * (1 - (r.advice 6 o - r.advice 6 (o - 1) * 2)) = 0)
    (g1 : r.advice 8 o * (r.advice 7 o - r.advice 0 o)
      - derivedY (r.advice 0 o) (r.advice 7 o) (r.advice 8 o) (r.advice 2 o)
      + ((r.advice 6 o - r.advice 6 (o - 1) * 2) * 2 - 1) * r.advice 1 o = 0)
    (sec : r.advice 2 o * r.advice 2 o - r.advice 7 (o + 1)
      - (r.advice 8 o * r.advice 8 o - r.advice 7 o - r.advice 0 o) - r.advice 7 o = 0)
    (g2 : r.advice 2 o * (r.advice 7 o - r.advice 7 (o + 1))
      - derivedY (r.advice 0 o) (r.advice 7 o) (r.advice 8 o) (r.advice 2 o)
      - r.advice 8 (o + 1) = 0) :
    Gate.«q_mul_3 == 1 checks #1» r o := by
  simp only [derivedY_eq] at g1 g2
  exact ⟨isBool_of_mul bool, g1, sec, g2⟩

end Gates

/-! ## The region `variable-base scalar mul` -/

/-- The region `variable-base scalar mul` for the cells `c` of an instance of `mul`
and the cells `w` beside its complete additions. A cell that the region copies from
another of its cells holds the same value. -/
def mulRegion (c : Mul.Cells) (w : ℕ → AddWitness) : Region Fp :=
  Region.ofColumns
    [piecesColumn [c.doubleP.1, 0] 2 126 c.xP
        [0, (c.cBase 0).1, c.loX 126, (c.cBase 1).1, (c.cAcc 1).1, (c.cBase 2).1, (c.cAcc 2).1,
          c.lsbL.1, c.lsbBase.1],
      piecesColumn [c.doubleP.2, 0] 2 126 c.yP
        [0, c.cYP 0, c.loY, c.cYP 1, (c.cAcc 1).2, c.cYP 2, (c.cAcc 2).2, c.lsbL.2,
          c.lsbBase.2],
      piecesColumn [c.doubleQ.1, c.acc0.1] 2 126 c.loL2
        [0, c.loX 126, (c.cSum 0).1, (c.cAcc 1).1, (c.cSum 1).1, (c.cAcc 2).1, (c.cSum 2).1,
          (c.cAcc 3).1, c.result.1],
      piecesColumn [c.doubleQ.2, c.acc0.2] 2 126 c.hiX
        [0, c.loY, (c.cSum 0).2, (c.cAcc 1).2, (c.cSum 1).2, (c.cAcc 2).2, (c.cSum 2).2,
          (c.cAcc 3).2, c.result.2],
      piecesColumn [(w 0).lam, c.acc0.2] 2 125 c.hiL1
        [c.hiY, 0, (w 1).lam, (w 2).lam, (w 3).lam, (w 4).lam, (w 5).lam, (w 6).lam, (w 7).lam],
      piecesColumn [(w 0).alpha, 0] 2 125 c.hiL2
        [0, 0, (w 1).alpha, (w 2).alpha, (w 3).alpha, (w 4).alpha, (w 5).alpha, (w 6).alpha,
          (w 7).alpha],
      piecesColumn [(w 0).beta] 1 127 c.loZ
        [0, (w 1).beta, (w 2).beta, (w 3).beta, (w 4).beta, (w 5).beta, (w 6).beta, (w 7).beta],
      piecesColumn [(w 0).gamma, 0] 2 127 c.loX
        [(w 1).gamma, (w 2).gamma, (w 3).gamma, (w 4).gamma, (w 5).gamma, (w 6).gamma,
          (w 7).gamma],
      piecesColumn [(w 0).delta, c.hiY] 2 126 c.loL1
        [c.loY, (w 1).delta, (w 2).delta, (w 3).delta, (w 4).delta, (w 5).delta, (w 6).delta,
          (w 7).delta],
      piecesColumn [0] 1 126 c.hiZ
        [0, 0, c.cZ 0, (c.cBase 0).2, c.cZ 1, (c.cBase 1).2, c.cZ 2, (c.cBase 2).2, c.cZ 3,
          c.z0]]
    []

/-- Cells that satisfy the gates of `mul`, with the cells beside its complete
additions, make a region of the shape `variable-base scalar mul`. -/
theorem mulRegion_shape {table : List Fp} {c : Mul.Cells} {w : ℕ → AddWitness}
    (h : Mul.Gates table c) (ha : MulAdds c w) :
    Shape.«variable-base scalar mul» (mulRegion c w) := by
  have base0 := ha.base0
  have acc0 := ha.acc0
  rw [h.complete_acc] at base0 acc0
  have r0 := h.complete 0 (by decide)
  have r1 := h.complete 1 (by decide)
  have r2 := h.complete 2 (by decide)
  constructor
  -- A copy within the region is stated with its value: comparing two columns of the
  -- region instead unfolds a subtraction from a row that is a variable.
  case «z_init = 0» => exact h.z_init.trans Nat.cast_zero.symm
  case «starting x_a» => exact h.hi_x
  case «starting y_a» => exact Eq.refl c.acc0.2
  case «starting z #1» => exact h.lo_z
  case «starting x_a #1» => exact h.lo_x
  case «starting y_a #1» => exact Eq.refl c.hiY
  case «Copy `z` running sum from incomplete addition» => exact h.complete_z
  case «x_q #1» => exact Eq.refl (c.loX 126)
  case «y_q #1» => exact Eq.refl c.loY
  case «x_p #128» => exact Eq.refl (c.loX 126)
  case «y_p #129» => exact Eq.refl c.loY
  case «x_p #130» => exact Eq.refl (c.cAcc 1).1
  case «y_p #132» => exact Eq.refl (c.cAcc 1).2
  case «x_p #132» => exact Eq.refl (c.cAcc 2).1
  case «y_p #135» => exact Eq.refl (c.cAcc 2).2
  case «complete addition @ 0» => exact gate_of_add ha.double
  case «q_mul_1 == 1 checks @ 1» => exact gate_of_hiInit h.hi.init
  case «q_mul_1 == 1 checks #1 @ 1» => exact gate_of_loInit h.lo.init
  case «q_mul_3 == 1 checks @ 126» =>
    exact gate_of_hiLast (h.hi.bool 124 (by decide)) (h.hi.gradient_1 124 (by decide))
      (h.hi.secant 124 (by decide)) (h.hi.gradient_2_last 124 rfl)
  case «q_mul_3 == 1 checks #1 @ 127» =>
    exact gate_of_loLast (h.lo.bool 125 (by decide)) (h.lo.gradient_1 125 (by decide))
      (h.lo.secant 125 (by decide)) (h.lo.gradient_2_last 125 rfl)
  case «complete addition @ 129» => exact gate_of_add base0
  case «complete addition @ 130» => exact gate_of_add acc0
  case «Decompose scalar for complete bits of variable-base mul @ 130» =>
    exact ⟨isBool_of_mul r0.bool, r0.y_switch⟩
  case «complete addition @ 131» => exact gate_of_add ha.base1
  case «complete addition @ 132» => exact gate_of_add ha.acc1
  case «Decompose scalar for complete bits of variable-base mul @ 132» =>
    exact ⟨isBool_of_mul r1.bool, r1.y_switch⟩
  case «complete addition @ 133» => exact gate_of_add ha.base2
  case «complete addition @ 134» => exact gate_of_add ha.acc2
  case «Decompose scalar for complete bits of variable-base mul @ 134» =>
    exact ⟨isBool_of_mul r2.bool, r2.y_switch⟩
  case «complete addition @ 135» => exact gate_of_add ha.lsb
  case «LSB check @ 135» => exact ⟨isBool_of_mul h.lsb.bool, h.lsb.lsb_x, h.lsb.lsb_y⟩
  for_fields k < 124, "q_mul_2 == 1 checks @ " 2 "" =>
    exact gate_of_hiRow (h.hi.base_x k (by decide)) (h.hi.base_y k (by decide))
      (h.hi.bool k (by decide)) (h.hi.gradient_1 k (by decide)) (h.hi.secant k (by decide))
      (h.hi.gradient_2 k (by decide))
  for_fields k < 125, "q_mul_2 == 1 checks #1 @ " 2 "" =>
    exact gate_of_loRow (h.lo.base_x k (by decide)) (h.lo.base_y k (by decide))
      (h.lo.bool k (by decide)) (h.lo.gradient_1 k (by decide)) (h.lo.secant k (by decide))
      (h.lo.gradient_2 k (by decide))

/-- The cells from which a region of `mul` reads the base hold `b`: the seven groups
of `Mul.BaseCells`, under the names that the transcription gives their cells. The circuit
states each as a copy of the base of the instruction. -/
structure MulBase (r : Region Fp) (b : Fp × Fp) : Prop where
  «x_p» : Cell.«variable-base scalar mul».«x_p» r = b.1
  «y_p» : Cell.«variable-base scalar mul».«y_p» r = b.2
  «x_q» : Cell.«variable-base scalar mul».«x_q» r = b.1
  «y_q» : Cell.«variable-base scalar mul».«y_q» r = b.2
  «x_p #1» : Cell.«variable-base scalar mul».«x_p #1» r = b.1
  «y_p #1» : Cell.«variable-base scalar mul».«y_p #1» r = b.2
  «x_p #127» : Cell.«variable-base scalar mul».«x_p #127» r = b.1
  «Copy `base.y`» : Cell.«variable-base scalar mul».«Copy `base.y`» r = b.2
  «x_p #129» : Cell.«variable-base scalar mul».«x_p #129» r = b.1
  «Copy `base.y` #1» : Cell.«variable-base scalar mul».«Copy `base.y` #1» r = b.2
  «x_p #131» : Cell.«variable-base scalar mul».«x_p #131» r = b.1
  «Copy `base.y` #2» : Cell.«variable-base scalar mul».«Copy `base.y` #2» r = b.2
  «copy base_x» : Cell.«variable-base scalar mul».«copy base_x» r = b.1
  «copy base_y» : Cell.«variable-base scalar mul».«copy base_y» r = b.2

/-- The base cells of the region are those of the instance. -/
theorem mulRegion_base {c : Mul.Cells} {w : ℕ → AddWitness} {b : Fp × Fp}
    (a : c.base.Anchored b) : MulBase (mulRegion c w) b where
  «x_p» := congrArg Prod.fst a.doubleP
  «y_p» := congrArg Prod.snd a.doubleP
  «x_q» := congrArg Prod.fst a.doubleQ
  «y_q» := congrArg Prod.snd a.doubleQ
  «x_p #1» := congrArg Prod.fst a.incomplete
  «y_p #1» := congrArg Prod.snd a.incomplete
  «x_p #127» := congrArg Prod.fst a.complete1
  «Copy `base.y`» := congrArg Prod.snd a.complete1
  «x_p #129» := congrArg Prod.fst a.complete2
  «Copy `base.y` #1» := congrArg Prod.snd a.complete2
  «x_p #131» := congrArg Prod.fst a.complete3
  «Copy `base.y` #2» := congrArg Prod.snd a.complete3
  «copy base_x» := congrArg Prod.fst a.lsb
  «copy base_y» := congrArg Prod.snd a.lsb

/-! ## The overflow check -/

/-- The region `overflow check` for the cells of an instance of `mul`: the copies of
the running sums `z_0` and `z_130` and the inverse `η` in advice column 6, the copies
of `k_254`, the scalar, and `s_minus_lo_130` in column 7, and the copy of `s` in
column 8. -/
def overflowRegion (c : Mul.Cells) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [c.z0, c.hiZ 125, c.eta], Column.cells [c.hiZ 1, c.alpha, c.zs 13],
      Column.cells [0, c.s]] []

/-- Cells that satisfy the gates of the overflow check make a region of the shape
`overflow check`. -/
theorem overflowRegion_shape {table : List Fp} {c : Mul.Cells}
    (h : Mul.Overflow.Gates table c.alpha c.z0 (c.hiZ 125) (c.hiZ 1) c.s c.eta c.zs) :
    Shape.«overflow check» (overflowRegion c) := by
  refine ⟨⟨?_, ?_, ?_, h.s_minus_lo_130_check, h.canonicity⟩⟩
  · show c.s - (c.alpha + c.hiZ 1 * (((2 ^ 124 : ℕ) : Fp) * 64)) = 0
    have e := h.s_check
    push_cast
    linear_combination e
  · show c.z0 - c.alpha - 45560315531506369815346746415080538113 = 0
    have e := h.recovery
    rw [Mul.tq] at e
    push_cast at e
    linear_combination e
  · show c.hiZ 1 * (c.hiZ 125 - ((2 ^ 124 : ℕ) : Fp)) = 0
    have e := h.lo_zero
    push_cast
    linear_combination e

/-! ## The component `ecc.mul` -/

/-- The cells of a call of `mul`: the region `variable-base scalar mul` and the three
regions of the overflow check. -/
def mulAssignedCells (c : Mul.Cells) (w : ℕ → AddWitness) : Component.«ecc.mul».Cells Fp where
  «variable-base scalar mul» := mulRegion c w
  «overflow check» :=
    { «s = alpha + k_254 ⋅ 2^130» := cellRegion 6 c.s
      «decompose s_{0..=129}» := runningSumRegion c.zs
      «overflow check» := overflowRegion c }

/-- Cells that satisfy the gates of `mul`, with the lookups of the overflow check
into the table of the range check, make a component `ecc.mul`. -/
theorem mulAssigned_constraints {c : Mul.Cells} {w : ℕ → AddWitness}
    (h : Mul.Gates rangeWords c) (ha : MulAdds c w) :
    Component.«ecc.mul».Constraints (mulAssignedCells c w) where
  «variable-base scalar mul» := mulRegion_shape h ha
  «overflow check» :=
    { «s = alpha + k_254 ⋅ 2^130» := ⟨⟩
      «decompose s_{0..=129}» := runningSumRegion_copyCheck h.overflow.range
      «overflow check» := overflowRegion_shape h.overflow
      «decompose s_{0..=129} / z_0» := h.overflow.range.copy
      «overflow check / copy s_minus_lo_130» := rfl
      «overflow check / copy s» := rfl }
  «overflow check / overflow check / copy z_0» := rfl
  «overflow check / overflow check / copy z_130» := rfl
  «overflow check / overflow check / copy k_254» := rfl

end Ivk

/-! ## The interface of the component -/

/-- What the cells of the component `[ivk] g_d_old` hold, for the scalar `ivk`, the
base `gd`, and the result `R`: the cell that the circuit copies the scalar into holds
`ivk`, every cell that the circuit copies the base into, but those of the first row of
the incomplete additions (`IvkMulAnchored`), holds a coordinate of `gd`, and the result
cells hold `R`. -/
structure IvkMulInterface (ivk : Fp) (gd R : Point) (n : Component.«ecc.mul».Cells Fp) :
    Prop where
  «copy original alpha» :
    Cell.«overflow check».«copy original alpha» n.«overflow check».«overflow check» = ivk
  «x_p» : Cell.«variable-base scalar mul».«x_p» n.«variable-base scalar mul» = (coords gd).1
  «y_p» : Cell.«variable-base scalar mul».«y_p» n.«variable-base scalar mul» = (coords gd).2
  «x_q» : Cell.«variable-base scalar mul».«x_q» n.«variable-base scalar mul» = (coords gd).1
  «y_q» : Cell.«variable-base scalar mul».«y_q» n.«variable-base scalar mul» = (coords gd).2
  «Copy `base.y`» :
    Cell.«variable-base scalar mul».«Copy `base.y`» n.«variable-base scalar mul» = (coords gd).2
  «x_p #127» :
    Cell.«variable-base scalar mul».«x_p #127» n.«variable-base scalar mul» = (coords gd).1
  «Copy `base.y` #1» :
    Cell.«variable-base scalar mul».«Copy `base.y` #1» n.«variable-base scalar mul» = (coords gd).2
  «x_p #129» :
    Cell.«variable-base scalar mul».«x_p #129» n.«variable-base scalar mul» = (coords gd).1
  «Copy `base.y` #2» :
    Cell.«variable-base scalar mul».«Copy `base.y` #2» n.«variable-base scalar mul» = (coords gd).2
  «x_p #131» :
    Cell.«variable-base scalar mul».«x_p #131» n.«variable-base scalar mul» = (coords gd).1
  «copy base_x» :
    Cell.«variable-base scalar mul».«copy base_x» n.«variable-base scalar mul» = (coords gd).1
  «copy base_y» :
    Cell.«variable-base scalar mul».«copy base_y» n.«variable-base scalar mul» = (coords gd).2
  «x_r #7» : Cell.«variable-base scalar mul».«x_r #7» n.«variable-base scalar mul» = (coords R).1
  «y_r #7» : Cell.«variable-base scalar mul».«y_r #7» n.«variable-base scalar mul» = (coords R).2

/-- The cells of the first row of the incomplete additions of the component
`[ivk] g_d_old` hold the base `gd`. -/
structure IvkMulAnchored (gd : Point) (n : Component.«ecc.mul».Cells Fp) : Prop where
  «x_p #1» : Cell.«variable-base scalar mul».«x_p #1» n.«variable-base scalar mul» = (coords gd).1
  «y_p #1» : Cell.«variable-base scalar mul».«y_p #1» n.«variable-base scalar mul» = (coords gd).2

/-- The component `[ivk] g_d_old` is satisfiable for every scalar `ivk` and every base
`gd` other than the identity that `q` annihilates, with the multiple of the base by
the integer of the scalar in the result cells and the base in the first row of the
incomplete additions. -/
theorem ivkMul_complete (ivk : Fp) {gd : Point} (hgd : gd ≠ 0) (order : q • gd = 0) :
    ∃ n : Component.«ecc.mul».Cells Fp, Component.«ecc.mul».Constraints n ∧
      IvkMulInterface ivk gd (ivk.val • gd) n ∧ IvkMulAnchored gd n := by
  obtain ⟨c, hα, hb, hr, hg⟩ := Mul.complete rangeWords_fullRangeTable ivk hgd order
  obtain ⟨w, hw⟩ := mulAdds_exists hg
  have b := Ivk.mulRegion_base (w := w) hb
  exact ⟨Ivk.mulAssignedCells c w, Ivk.mulAssigned_constraints hg hw,
    { «copy original alpha» := hα
      «x_p» := b.«x_p»
      «y_p» := b.«y_p»
      «x_q» := b.«x_q»
      «y_q» := b.«y_q»
      «Copy `base.y`» := b.«Copy `base.y`»
      «x_p #127» := b.«x_p #127»
      «Copy `base.y` #1» := b.«Copy `base.y` #1»
      «x_p #129» := b.«x_p #129»
      «Copy `base.y` #2» := b.«Copy `base.y` #2»
      «x_p #131» := b.«x_p #131»
      «copy base_x» := b.«copy base_x»
      «copy base_y» := b.«copy base_y»
      «x_r #7» := congrArg Prod.fst hr
      «y_r #7» := congrArg Prod.snd hr },
    ⟨b.«x_p #1», b.«y_p #1»⟩⟩

end Orchard.Circuit.InsecurePreNu6_2
