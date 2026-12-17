module

public import Orchard.Proofs.IronwoodRecovery.Table
public import Orchard.Proofs.IronwoodRecovery.Cells
public import Halo2.Proofs.Assigning
public import Halo2.Gadgets.Ecc.Mul
public import Halo2.Gadgets.Ecc.Add.Compact
import Mathlib.Tactic.LinearCombination

/-!
# Variable-base scalar multiplication of the IronwoodJoinSplit circuit is satisfiable

The converse of `Orchard/Proofs/Sound/IronwoodRecovery/Mul.lean`: cells that satisfy
the gates of `Halo2.Gadgets.Ecc.Mul` make a component `ecc.mul`.

`VarMul.mulRegion` is the region `variable-base scalar mul` for the cells `c` of an
instance of `mul`, each in the column and at the offset where `Config::assign` of
`halo2_gadgets/src/ecc/chip/mul.rs` assigns it. The eight complete additions of the
region are compact ones: beside each, the region holds the indicators of its two
operands and of its sum. `VarMul.MulCompact` states the eight additions over those
indicators, and `VarMul.mulCompact_assignment` gives them for the cells that the chip
assigns.

`Component.«ecc.mul».cells` takes the scalar, the base, and the result besides the
cells of the instance, and holds them in the cells that a namespace of the circuit
reads them from: the scalar in the copy of the overflow check, the base in each of
the fourteen cells of the seven groups that the region reads it from, and the result
in the last row. `Component.«ecc.mul».cells_constraints` proves the constraints of the
component when the cells of the instance satisfy `Mul.Gates` and hold that scalar,
base, and result.

The layout of the region, by offset: row 0 doubles the base; rows 2 to 126 are the
high half and rows 2 to 127 the low half of the incomplete additions; rows 129 to 134
are the complete rounds; row 135 is the last bit, with the result in row 136.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities

namespace VarMul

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

/-- The gate of the library over the operands and the indicators of an offset and the
result cells of the next is the gate `complete Pallas addition` at that offset. -/
theorem gate_of_compact {r : Region Fp} {o : ℤ}
    (g : Add.Compact.Constraints (r.advice 0 o, r.advice 1 o) (r.advice 2 o, r.advice 3 o)
      (r.advice 2 (o + 1), r.advice 3 (o + 1)) (r.advice 4 o) (r.advice 5 o) (r.advice 6 o)) :
    Gate.«complete Pallas addition» r o := by
  obtain ⟨a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13⟩ := g
  exact ⟨a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13⟩

/-! ## The complete additions of a region -/

/-- The eight complete additions of an instance of `mul`, over the indicators `ind j`
that the region holds beside addition `j`: the doubling of the base (`ind 0`), the two
additions of each complete round (`ind 1` to `ind 6`), and the addition of the last
bit (`ind 7`). -/
structure MulCompact (c : Mul.Cells) (ind : ℕ → Fp × Fp × Fp) : Prop where
  double : Add.Compact.Constraints c.doubleP c.doubleQ c.acc0 (ind 0).1 (ind 0).2.1 (ind 0).2.2
  base0 : Add.Compact.Constraints ((c.cBase 0).1, c.cYP 0) (c.cAcc 0) (c.cSum 0)
    (ind 1).1 (ind 1).2.1 (ind 1).2.2
  acc0 : Add.Compact.Constraints (c.cAcc 0) (c.cSum 0) (c.cAcc 1)
    (ind 2).1 (ind 2).2.1 (ind 2).2.2
  base1 : Add.Compact.Constraints ((c.cBase 1).1, c.cYP 1) (c.cAcc 1) (c.cSum 1)
    (ind 3).1 (ind 3).2.1 (ind 3).2.2
  acc1 : Add.Compact.Constraints (c.cAcc 1) (c.cSum 1) (c.cAcc 2)
    (ind 4).1 (ind 4).2.1 (ind 4).2.2
  base2 : Add.Compact.Constraints ((c.cBase 2).1, c.cYP 2) (c.cAcc 2) (c.cSum 2)
    (ind 5).1 (ind 5).2.1 (ind 5).2.2
  acc2 : Add.Compact.Constraints (c.cAcc 2) (c.cSum 2) (c.cAcc 3)
    (ind 6).1 (ind 6).2.1 (ind 6).2.2
  lsb : Add.Compact.Constraints c.lsbL (c.cAcc 3) c.result (ind 7).1 (ind 7).2.1 (ind 7).2.2

/-- The indicators of an addition of two points. -/
noncomputable def indicators (P Q : Point) : Fp × Fp × Fp :=
  (Add.Compact.indicator P, Add.Compact.indicator Q, Add.Compact.indicator (P + Q))

open Mul in
/-- The cells of an instance whose rows read the bits of a number `k` of 255 bits
have indicators with which its eight complete additions hold. -/
theorem mulCompact_assignmentOf (alpha : Fp) {k : ℕ} (hk : k < 2 ^ 255) (B : Point) :
    ∃ ind : ℕ → Fp × Fp × Fp, MulCompact (Mul.assignmentOf alpha k B) ind := by
  have base : ∀ j : ℕ, Add.Compact.Constraints
      ((coords B).1, (coords (signedBase B k j)).2) (accX B k j, accY B k j)
      (coords (signedBase B k j + accPoint B k j))
      (indicators (signedBase B k j) (accPoint B k j)).1
      (indicators (signedBase B k j) (accPoint B k j)).2.1
      (indicators (signedBase B k j) (accPoint B k j)).2.2 := by
    intro j
    have hU : ((coords B).1, (coords (signedBase B k j)).2) = coords (signedBase B k j) := by
      rw [← signedBase_fst B k j]
    rw [hU, acc_coords]
    exact Add.Compact.assignment_constraints _ _
  have acc : ∀ j : ℕ, j ≤ 254 → Add.Compact.Constraints (accX B k j, accY B k j)
      (coords (signedBase B k j + accPoint B k j)) (accX B k (j + 1), accY B k (j + 1))
      (indicators (accPoint B k j) (signedBase B k j + accPoint B k j)).1
      (indicators (accPoint B k j) (signedBase B k j + accPoint B k j)).2.1
      (indicators (accPoint B k j) (signedBase B k j + accPoint B k j)).2.2 := by
    intro j hj
    rw [acc_coords, acc_coords, accPoint_succ B k hj,
      add_comm (accPoint B k j) (signedBase B k j)]
    exact Add.Compact.assignment_constraints _ _
  have double : Add.Compact.Constraints (coords B) (coords B) (accX B k 0, accY B k 0)
      (indicators B B).1 (indicators B B).2.1 (indicators B B).2.2 := by
    rw [acc_coords, accPoint_zero B hk]
    exact Add.Compact.assignment_constraints _ _
  have lsb : Add.Compact.Constraints (coords (lsbPoint B k)) (accX B k 254, accY B k 254)
      (coords ((k + 2 ^ 254) • B)) (indicators (lsbPoint B k) (accPoint B k 254)).1
      (indicators (lsbPoint B k) (accPoint B k 254)).2.1
      (indicators (lsbPoint B k) (accPoint B k 254)).2.2 := by
    rw [acc_coords, ← lsbPoint_add]
    exact Add.Compact.assignment_constraints _ _
  exact ⟨fun j =>
      [indicators B B,
        indicators (signedBase B k 251) (accPoint B k 251),
        indicators (accPoint B k 251) (signedBase B k 251 + accPoint B k 251),
        indicators (signedBase B k 252) (accPoint B k 252),
        indicators (accPoint B k 252) (signedBase B k 252 + accPoint B k 252),
        indicators (signedBase B k 253) (accPoint B k 253),
        indicators (accPoint B k 253) (signedBase B k 253 + accPoint B k 253),
        indicators (lsbPoint B k) (accPoint B k 254)].getD j (0, 0, 0),
    double, base 251, acc 251 (by norm_num), base 252, acc 252 (by norm_num), base 253,
    acc 253 (by norm_num), lsb⟩

/-- The cells that `mul` assigns have indicators with which their eight complete
additions hold. -/
theorem mulCompact_assignment (alpha : Fp) (B : Point) :
    ∃ ind : ℕ → Fp × Fp × Fp, MulCompact (Mul.assignment alpha B) ind :=
  mulCompact_assignmentOf alpha (Mul.scalar_lt alpha) B

/-! ## The region `variable-base scalar mul` -/

/-- The region `variable-base scalar mul` for the cells `c` of an instance of `mul`
and the indicators `ind` of its complete additions. A cell that the region copies from
another of its cells holds the same value. -/
def mulRegion (c : Mul.Cells) (ind : ℕ → Fp × Fp × Fp) : Region Fp :=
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
      piecesColumn [(ind 0).1, c.acc0.2] 2 125 c.hiL1
        [c.hiY, 0, (ind 1).1, (ind 2).1, (ind 3).1, (ind 4).1, (ind 5).1, (ind 6).1, (ind 7).1],
      piecesColumn [(ind 0).2.1, 0] 2 125 c.hiL2
        [0, 0, (ind 1).2.1, (ind 2).2.1, (ind 3).2.1, (ind 4).2.1, (ind 5).2.1, (ind 6).2.1,
          (ind 7).2.1],
      piecesColumn [(ind 0).2.2] 1 127 c.loZ
        [0, (ind 1).2.2, (ind 2).2.2, (ind 3).2.2, (ind 4).2.2, (ind 5).2.2, (ind 6).2.2,
          (ind 7).2.2],
      piecesColumn [0, 0] 2 127 c.loX [],
      piecesColumn [0, c.hiY] 2 126 c.loL1 [c.loY],
      piecesColumn [0] 1 126 c.hiZ
        [0, 0, c.cZ 0, (c.cBase 0).2, c.cZ 1, (c.cBase 1).2, c.cZ 2, (c.cBase 2).2, c.cZ 3,
          c.z0]]
    []

/-- Cells that satisfy the gates of `mul`, with the indicators of its complete
additions, make a region of the shape `variable-base scalar mul`. -/
theorem mulRegion_shape {table : List Fp} {c : Mul.Cells} {ind : ℕ → Fp × Fp × Fp}
    (h : Mul.Gates table c) (ha : MulCompact c ind) :
    Shape.«variable-base scalar mul» (mulRegion c ind) := by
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
  case «x #3» => exact Eq.refl (c.loX 126)
  case «y #3» => exact Eq.refl c.loY
  case «x #4» => exact Eq.refl (c.loX 126)
  case «y #4» => exact Eq.refl c.loY
  case «x #8» => exact Eq.refl (c.cAcc 1).1
  case «y #8» => exact Eq.refl (c.cAcc 1).2
  case «x #12» => exact Eq.refl (c.cAcc 2).1
  case «y #12» => exact Eq.refl (c.cAcc 2).2
  case «complete Pallas addition @ 0» => exact gate_of_compact ha.double
  case «q_mul_1 == 1 checks @ 1» => exact gate_of_hiInit h.hi.init
  case «q_mul_1 == 1 checks #1 @ 1» => exact gate_of_loInit h.lo.init
  case «q_mul_3 == 1 checks @ 126» =>
    exact gate_of_hiLast (h.hi.bool 124 (by decide)) (h.hi.gradient_1 124 (by decide))
      (h.hi.secant 124 (by decide)) (h.hi.gradient_2_last 124 rfl)
  case «q_mul_3 == 1 checks #1 @ 127» =>
    exact gate_of_loLast (h.lo.bool 125 (by decide)) (h.lo.gradient_1 125 (by decide))
      (h.lo.secant 125 (by decide)) (h.lo.gradient_2_last 125 rfl)
  case «complete Pallas addition @ 129» => exact gate_of_compact base0
  case «complete Pallas addition @ 130» => exact gate_of_compact acc0
  case «Decompose scalar for complete bits of variable-base mul @ 130» =>
    exact ⟨isBool_of_mul r0.bool, r0.y_switch⟩
  case «complete Pallas addition @ 131» => exact gate_of_compact ha.base1
  case «complete Pallas addition @ 132» => exact gate_of_compact ha.acc1
  case «Decompose scalar for complete bits of variable-base mul @ 132» =>
    exact ⟨isBool_of_mul r1.bool, r1.y_switch⟩
  case «complete Pallas addition @ 133» => exact gate_of_compact ha.base2
  case «complete Pallas addition @ 134» => exact gate_of_compact ha.acc2
  case «Decompose scalar for complete bits of variable-base mul @ 134» =>
    exact ⟨isBool_of_mul r2.bool, r2.y_switch⟩
  case «complete Pallas addition @ 135» => exact gate_of_compact ha.lsb
  case «LSB check @ 135» => exact ⟨isBool_of_mul h.lsb.bool, h.lsb.lsb_x, h.lsb.lsb_y⟩
  for_fields k < 124, "q_mul_2 == 1 checks @ " 2 "" =>
    exact gate_of_hiRow (h.hi.base_x k (by decide)) (h.hi.base_y k (by decide))
      (h.hi.bool k (by decide)) (h.hi.gradient_1 k (by decide)) (h.hi.secant k (by decide))
      (h.hi.gradient_2 k (by decide))
  for_fields k < 125, "q_mul_2 == 1 checks #1 @ " 2 "" =>
    exact gate_of_loRow (h.lo.base_x k (by decide)) (h.lo.base_y k (by decide))
      (h.lo.bool k (by decide)) (h.lo.gradient_1 k (by decide)) (h.lo.secant k (by decide))
      (h.lo.gradient_2 k (by decide))

/-! ## The overflow check -/

/-- The region `s = alpha + k_254 ⋅ 2^130`: the cell `s` in advice column 6. -/
def overflowSRegion (s : Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [s]] []

/-- The region of a lookup range check: the running sum `zs` in advice column 6. -/
def runningSumRegion (zs : ℕ → Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.rows zs] []

/-- In running-sum mode (both selectors enabled), lookup 8 holds when the word
`z_i - 2^10 * z_{i+1}` is in the table of the lookup range check. -/
theorem lookup8_of_running {r : Region Fp} {o : ℤ}
    (h : r.advice 6 o - r.advice 6 (o + 1) * ((2 ^ 10 : ℕ) : Fp) ∈ rangeWords) :
    Lookup.lookup8 r o (enabled [32, 33]) := by
  have e : r.advice 6 o - r.advice 6 (o + 1) * ((2 ^ 10 : ℕ) : Fp) =
      enabled [32, 33] 32 * (enabled [32, 33] 33 * (r.advice 6 o - r.advice 6 (o + 1) * 1024)
        + (1 - enabled [32, 33] 33) * r.advice 6 o) := by
    simp [enabled]
  rw [e] at h
  exact lookup_of_mem_rangeWords h

/-- A running sum that satisfies the constraints of a non-strict `copy_check` of 13
words makes a region of the shape `13 words range check`. -/
theorem runningSumRegion_copyCheck {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Constraints 10 13 false rangeWords element zs) :
    Shape.«13 words range check» (runningSumRegion zs) := by
  constructor
  for_fields k < 13, "lookup8 @ " 0 "" => exact lookup8_of_running (h.word k (by decide))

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

/-! ## The cells that a namespace reads -/

/-- The cells `c` of an instance of `mul`, with the scalar `alpha` in the scalar cell,
the base `base` in every group of base cells, and `result` in the result cells. -/
def anchored (c : Mul.Cells) (alpha : Fp) (base result : Fp × Fp) : Mul.Cells :=
  { c with
    alpha := alpha
    doubleP := base
    doubleQ := base
    xP := fun i => if i = 0 then base.1 else c.xP i
    yP := fun i => if i = 0 then base.2 else c.yP i
    cBase := fun i => if i = 0 then base else if i = 1 then base else if i = 2 then base
      else c.cBase i
    lsbBase := base
    result := result }

/-- Cells that hold a scalar, a base in every group of base cells, and a result are
those with them in these cells. -/
theorem anchored_eq {c : Mul.Cells} {alpha : Fp} {base result : Fp × Fp}
    (ha : c.alpha = alpha) (hb : c.base.Anchored base) (hr : c.result = result) :
    anchored c alpha base result = c := by
  obtain ⟨h1, h2, h3, h4, h5, h6, h7⟩ := hb
  have h3' := Prod.mk.inj h3
  have ex : (fun i => if i = 0 then base.1 else c.xP i) = c.xP := by
    funext i
    split_ifs with h
    · rw [h]
      exact h3'.1.symm
    · rfl
  have ey : (fun i => if i = 0 then base.2 else c.yP i) = c.yP := by
    funext i
    split_ifs with h
    · rw [h]
      exact h3'.2.symm
    · rfl
  have eb : (fun i => if i = 0 then base else if i = 1 then base else if i = 2 then base
      else c.cBase i) = c.cBase := by
    funext i
    split_ifs with h h' h''
    · rw [h]
      exact h4.symm
    · rw [h']
      exact h5.symm
    · rw [h'']
      exact h6.symm
    · rfl
  unfold anchored
  rw [ex, ey, eb]
  cases c
  simp only [Mul.Cells.base] at ha h1 h2 h7 hr
  subst ha h1 h7 hr
  simp only [h2]

end VarMul

/-! ## The component `ecc.mul` -/

/-- The cells of a call of `mul`, from the cells `c` of the instance and the
indicators `ind` of its complete additions: the region `variable-base scalar mul` and
the three regions of the overflow check, with the scalar `alpha`, the base `base`, and
the result `result` in the cells that a namespace reads them from. -/
def Component.«ecc.mul».cells (c : Mul.Cells) (ind : ℕ → Fp × Fp × Fp) (alpha : Fp)
    (base result : Fp × Fp) : Component.«ecc.mul».Cells Fp where
  «variable-base scalar mul» := VarMul.mulRegion (VarMul.anchored c alpha base result) ind
  «overflow check» :=
    { «s = alpha + k_254 ⋅ 2^130» := VarMul.overflowSRegion c.s
      «decompose s_{0..=129}» := VarMul.runningSumRegion c.zs
      «overflow check» := VarMul.overflowRegion (VarMul.anchored c alpha base result) }

/-- Cells that satisfy the gates of `mul`, with the lookups of the overflow check into
the table of the lookup range check, and that hold the scalar, the base in every group
of base cells, and the result, make a component `ecc.mul`. -/
theorem Component.«ecc.mul».cells_constraints {c : Mul.Cells} {ind : ℕ → Fp × Fp × Fp}
    {alpha : Fp} {base result : Fp × Fp} (h : Mul.Gates rangeWords c)
    (hc : VarMul.MulCompact c ind) (ha : c.alpha = alpha) (hb : c.base.Anchored base)
    (hr : c.result = result) :
    Component.«ecc.mul».Constraints (Component.«ecc.mul».cells c ind alpha base result) := by
  have e := VarMul.anchored_eq ha hb hr
  unfold Component.«ecc.mul».cells
  rw [e]
  exact
    { «variable-base scalar mul» := VarMul.mulRegion_shape h hc
      «overflow check» :=
        { «s = alpha + k_254 ⋅ 2^130» := ⟨⟩
          «decompose s_{0..=129}» := VarMul.runningSumRegion_copyCheck h.overflow.range
          «overflow check» := VarMul.overflowRegion_shape h.overflow
          «decompose s_{0..=129} / z_0» := h.overflow.range.copy
          «overflow check / copy s_minus_lo_130» := rfl
          «overflow check / copy s» := rfl }
      «overflow check / overflow check / copy z_0» := rfl
      «overflow check / overflow check / copy z_130» := rfl
      «overflow check / overflow check / copy k_254» := rfl }

end Orchard.Circuit.IronwoodRecovery
