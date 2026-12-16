module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.IronwoodRecovery.Lookup
public import Orchard.Proofs.Sound.IronwoodRecovery.Ecc
public import Halo2.Gadgets.Ecc.Mul

/-!
# The parts of variable-base scalar multiplication in the `IronwoodRecovery` circuit

The file names the cells of a region of shape `variable-base scalar mul` and of its
overflow check by the roles that the library's `Ecc.Mul.Cells` and `Ecc.Mul.BaseCells`
give them (`VarMul.cells` and `VarMul.baseCells`). The layout of the region, by offset:
row 0 doubles the base; rows 2 to 126 are the high half and rows 2 to 127 the low half
of the incomplete additions, which share the base cells of advice columns 0 and 1;
rows 129 to 134 are the complete rounds; row 135 is the last bit, with the result in
row 136. The high half keeps its accumulator's `x`-coordinate in advice column 3, its
gradients in columns 4 and 5, and its running sum in column 9; the low half uses
columns 7, 8 and 2, and 6. Each row of complete addition has its operands in columns 0
and 1 and in columns 2 and 3, and the sum in columns 2 and 3 of the next row.

Over those cells, this file proves from the fields of the shape, each read by its
name, the constraints of each part of the multiplication, as the halo2 library states
them: the two runs of incomplete additions
(`Halo2.Gadgets.Ecc.Mul.Incomplete.Constraints`), the three complete rounds
(`Halo2.Gadgets.Ecc.Mul.CompleteRound.Constraints`), and the last bit
(`Halo2.Gadgets.Ecc.Mul.Lsb.Constraints`).

The library states the complete rounds and the last bit over
`Halo2.Gadgets.Ecc.Mul.CompleteAdd`, the existence of a slope and inverses that
satisfy the gate `complete addition`. The rows of complete addition of this region
have the gate `complete Pallas addition`, which establishes that its operand cells
hold points and that the cells of the next row hold their sum (`Ecc.lean`); the cells
of two points and of their sum satisfy `CompleteAdd` (`VarMul.completeAdd`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Arithmetic

namespace VarMul

/-- The base of the incomplete additions, by row: `x`-coordinate. -/
def xP (r : Region Fp) (i : ℕ) : Fp := r.advice 0 ((i : ℤ) + 2)
/-- The base of the incomplete additions, by row: `y`-coordinate. -/
def yP (r : Region Fp) (i : ℕ) : Fp := r.advice 1 ((i : ℤ) + 2)
/-- The high half: the accumulator's `x`-coordinate, by row. -/
def hiX (r : Region Fp) (i : ℕ) : Fp := r.advice 3 ((i : ℤ) + 2)
/-- The high half: the first gradient, by row. -/
def hiL1 (r : Region Fp) (i : ℕ) : Fp := r.advice 4 ((i : ℤ) + 2)
/-- The high half: the second gradient, by row. -/
def hiL2 (r : Region Fp) (i : ℕ) : Fp := r.advice 5 ((i : ℤ) + 2)
/-- The high half: the running sum before each row. -/
def hiZ (r : Region Fp) (i : ℕ) : Fp := r.advice 9 ((i : ℤ) + 1)
/-- The low half: the accumulator's `x`-coordinate, by row. -/
def loX (r : Region Fp) (i : ℕ) : Fp := r.advice 7 ((i : ℤ) + 2)
/-- The low half: the first gradient, by row. -/
def loL1 (r : Region Fp) (i : ℕ) : Fp := r.advice 8 ((i : ℤ) + 2)
/-- The low half: the second gradient, by row. -/
def loL2 (r : Region Fp) (i : ℕ) : Fp := r.advice 2 ((i : ℤ) + 2)
/-- The low half: the running sum before each row. -/
def loZ (r : Region Fp) (i : ℕ) : Fp := r.advice 6 ((i : ℤ) + 1)

/-- The base cells of each complete round. -/
def cBase (r : Region Fp) : ℕ → Fp × Fp
  | 0 => (r.advice 0 129, r.advice 9 130)
  | 1 => (r.advice 0 131, r.advice 9 132)
  | _ => (r.advice 0 133, r.advice 9 134)

/-- The signed `y`-coordinate of the base in each complete round. -/
def cYP (r : Region Fp) : ℕ → Fp
  | 0 => r.advice 1 129
  | 1 => r.advice 1 131
  | _ => r.advice 1 133

/-- The result of the first addition of each complete round. -/
def cSum (r : Region Fp) : ℕ → Fp × Fp
  | 0 => (r.advice 2 130, r.advice 3 130)
  | 1 => (r.advice 2 132, r.advice 3 132)
  | _ => (r.advice 2 134, r.advice 3 134)

/-- The accumulator before each complete round, and after the last. -/
def cAcc (r : Region Fp) : ℕ → Fp × Fp
  | 0 => (r.advice 7 128, r.advice 8 128)
  | 1 => (r.advice 2 131, r.advice 3 131)
  | 2 => (r.advice 2 133, r.advice 3 133)
  | _ => (r.advice 2 135, r.advice 3 135)

/-- The running sum before each complete round, and after the last. -/
def cZ (r : Region Fp) : ℕ → Fp
  | 0 => r.advice 9 129
  | 1 => r.advice 9 131
  | 2 => r.advice 9 133
  | _ => r.advice 9 135

/-- The cells of an instance of `mul`, by role: `r` is the region of shape
`variable-base scalar mul`, `rr` the region of shape `13 words range check`, `ro` the
region of shape `overflow check`, and `alpha` the scalar. -/
def cells (r rr ro : Region Fp) (alpha : Fp) : Mul.Cells where
  alpha := alpha
  doubleP := (r.advice 0 0, r.advice 1 0)
  doubleQ := (r.advice 2 0, r.advice 3 0)
  acc0 := (r.advice 2 1, r.advice 3 1)
  xP := xP r
  yP := yP r
  hiX := hiX r
  hiL1 := hiL1 r
  hiL2 := hiL2 r
  hiZ := hiZ r
  hiY := r.advice 4 127
  loX := loX r
  loL1 := loL1 r
  loL2 := loL2 r
  loZ := loZ r
  loY := r.advice 8 128
  cBase := cBase r
  cYP := cYP r
  cSum := cSum r
  cAcc := cAcc r
  cZ := cZ r
  lsbBase := (r.advice 0 136, r.advice 1 136)
  lsbL := (r.advice 0 135, r.advice 1 135)
  result := (r.advice 2 136, r.advice 3 136)
  z0 := r.advice 9 136
  s := ro.advice 8 1
  eta := ro.advice 6 2
  zs := rangeCells rr

/-- The seven groups of cells from which a region of shape `variable-base scalar mul`
reads the base, under the names that the transcription gives them. -/
def baseCells (r : Region Fp) : Mul.BaseCells where
  doubleP := (Cell.«variable-base scalar mul».«x» r,
    Cell.«variable-base scalar mul».«y» r)
  doubleQ := (Cell.«variable-base scalar mul».«x #1» r,
    Cell.«variable-base scalar mul».«y #1» r)
  incomplete := (Cell.«variable-base scalar mul».«x_p» r,
    Cell.«variable-base scalar mul».«y_p» r)
  complete1 := (Cell.«variable-base scalar mul».«x #2» r,
    Cell.«variable-base scalar mul».«Copy `base.y`» r)
  complete2 := (Cell.«variable-base scalar mul».«x #6» r,
    Cell.«variable-base scalar mul».«Copy `base.y` #1» r)
  complete3 := (Cell.«variable-base scalar mul».«x #10» r,
    Cell.«variable-base scalar mul».«Copy `base.y` #2» r)
  lsb := (Cell.«variable-base scalar mul».«copy base_x» r,
    Cell.«variable-base scalar mul».«copy base_y» r)

/-- The cells of a call of `mul`, by role, for the scalar `alpha`. -/
def componentCells (n : Component.«ecc.mul».Cells Fp) (alpha : Fp) : Mul.Cells :=
  cells n.«variable-base scalar mul» n.«overflow check».«decompose s_{0..=129}»
    n.«overflow check».«overflow check» alpha

variable {r : Region Fp}

/-! ## What the shape says, over the cells by column and offset -/

/-- The gates of the rows of the high half other than its last: rows 2 to 125. -/
theorem hi_gates (hs : Shape.«variable-base scalar mul» r) :
    ∀ i : ℕ, i < 124 → Gate.«q_mul_2 == 1 checks» r ((i : ℤ) + 2) := by
  intro i hi
  interval_cases i
  each_field g := hs "q_mul_2 == 1 checks @ " 2 "" => exact g

/-- The gates of the rows of the low half other than its last: rows 2 to 126. -/
theorem lo_gates (hs : Shape.«variable-base scalar mul» r) :
    ∀ i : ℕ, i < 125 → Gate.«q_mul_2 == 1 checks #1» r ((i : ℤ) + 2) := by
  intro i hi
  interval_cases i
  each_field g := hs "q_mul_2 == 1 checks #1 @ " 2 "" => exact g

section Shape
variable (hs : Shape.«variable-base scalar mul» r)
include hs

/-- The running sum starts at zero. -/
theorem z_init : r.advice 9 1 = 0 :=
  hs.«z_init = 0».trans Nat.cast_zero

/-- The high half starts from the `x`-coordinate of `[2] B`. -/
theorem start_hi_x : r.advice 3 2 = r.advice 2 1 :=
  hs.«starting x_a»

/-- The high half starts from the `y`-coordinate of `[2] B`. -/
theorem start_hi_y : r.advice 4 1 = r.advice 3 1 :=
  hs.«starting y_a»

/-- The low half starts from the running sum of the high half. -/
theorem start_lo_z : r.advice 6 1 = r.advice 9 126 :=
  hs.«starting z #1»

/-- The low half starts from the accumulator of the high half: its `x`-coordinate. -/
theorem start_lo_x : r.advice 7 2 = r.advice 3 127 :=
  hs.«starting x_a #1»

/-- The low half starts from the accumulator of the high half: its `y`-coordinate. -/
theorem start_lo_y : r.advice 8 1 = r.advice 4 127 :=
  hs.«starting y_a #1»

/-- The complete rounds start from the running sum of the low half. -/
theorem start_complete_z : r.advice 9 129 = r.advice 6 127 :=
  hs.«Copy `z` running sum from incomplete addition»

/-- The first complete round adds to the accumulator of the low half: its `x`-coordinate. -/
theorem acc129_x : r.advice 2 129 = r.advice 7 128 :=
  hs.«x #3»

/-- The first complete round adds to the accumulator of the low half: its `y`-coordinate. -/
theorem acc129_y : r.advice 3 129 = r.advice 8 128 :=
  hs.«y #3»

/-- The first complete round adds the accumulator again: its `x`-coordinate. -/
theorem acc130_x : r.advice 0 130 = r.advice 7 128 :=
  hs.«x #4»

/-- The first complete round adds the accumulator again: its `y`-coordinate. -/
theorem acc130_y : r.advice 1 130 = r.advice 8 128 :=
  hs.«y #4»

/-- The second complete round adds its accumulator again: its `x`-coordinate. -/
theorem acc132_x : r.advice 0 132 = r.advice 2 131 :=
  hs.«x #8»

/-- The second complete round adds its accumulator again: its `y`-coordinate. -/
theorem acc132_y : r.advice 1 132 = r.advice 3 131 :=
  hs.«y #8»

/-- The third complete round adds its accumulator again: its `x`-coordinate. -/
theorem acc134_x : r.advice 0 134 = r.advice 2 133 :=
  hs.«x #12»

/-- The third complete round adds its accumulator again: its `y`-coordinate. -/
theorem acc134_y : r.advice 1 134 = r.advice 3 133 :=
  hs.«y #12»

end Shape

/-! ## The gates, over the cells by role -/

/-- A Boolean constraint of the transcription. -/
theorem isBool {k : Fp} (h : IsBool k) : k * (1 - k) = 0 := by
  simpa [IsBool] using h

/-- The gate `complete Pallas addition` at an offset, over the cells of that row and
the next: the gate makes its operand cells hold points and the cells of the next row
hold their sum, and the cells of two points and of their sum satisfy the constraints
of complete addition that the multiplication is stated over. -/
theorem completeAdd {o : ℤ} (g : Gate.«complete Pallas addition» r o) :
    Mul.CompleteAdd (r.advice 0 o, r.advice 1 o) (r.advice 2 o, r.advice 3 o)
      (r.advice 2 (o + 1), r.advice 3 (o + 1)) := by
  obtain ⟨P, Q, hp, hq, hr⟩ := g.contract
  rw [hp, hq, hr]
  exact Add.complete P Q

/-! ## The high half -/

/-- A row of the high half other than its last. -/
theorem hi_row (i : ℕ) (g : Gate.«q_mul_2 == 1 checks» r ((i : ℤ) + 2)) :
    xP r i - xP r (i + 1) = 0 ∧ yP r i - yP r (i + 1) = 0 ∧
    (hiZ r (i + 1) - hiZ r i * 2) * (1 - (hiZ r (i + 1) - hiZ r i * 2)) = 0 ∧
    hiL1 r i * (hiX r i - xP r i)
      - Mul.Incomplete.derivedY (xP r i) (hiX r i) (hiL1 r i) (hiL2 r i)
      + ((hiZ r (i + 1) - hiZ r i * 2) * 2 - 1) * yP r i = 0 ∧
    hiL2 r i * hiL2 r i - hiX r (i + 1)
      - (hiL1 r i * hiL1 r i - hiX r i - xP r i) - hiX r i = 0 ∧
    hiL2 r i * (hiX r i - hiX r (i + 1))
      - Mul.Incomplete.derivedY (xP r i) (hiX r i) (hiL1 r i) (hiL2 r i)
      - Mul.Incomplete.derivedY (xP r (i + 1)) (hiX r (i + 1)) (hiL1 r (i + 1))
        (hiL2 r (i + 1)) = 0 := by
  have e : ((i + 1 : ℕ) : ℤ) + 2 = (i : ℤ) + 2 + 1 := by push_cast; ring
  have e1 : ((i + 1 : ℕ) : ℤ) + 1 = (i : ℤ) + 2 := by push_cast; ring
  have e0 : (i : ℤ) + 1 = (i : ℤ) + 2 - 1 := by ring
  simp only [xP, yP, hiX, hiL1, hiL2, hiZ, Mul.Incomplete.derivedY_eq]
  rw [e, e1, e0]
  exact ⟨g.«x_p_check», g.«y_p_check», isBool g.«bool_check», g.«gradient_1»,
    g.«secant_line», g.«gradient_2»⟩

/-- The last row of the high half, whose result has its `y`-coordinate in a cell. -/
theorem hi_last (i : ℕ) (g : Gate.«q_mul_3 == 1 checks» r ((i : ℤ) + 2)) :
    (hiZ r (i + 1) - hiZ r i * 2) * (1 - (hiZ r (i + 1) - hiZ r i * 2)) = 0 ∧
    hiL1 r i * (hiX r i - xP r i)
      - Mul.Incomplete.derivedY (xP r i) (hiX r i) (hiL1 r i) (hiL2 r i)
      + ((hiZ r (i + 1) - hiZ r i * 2) * 2 - 1) * yP r i = 0 ∧
    hiL2 r i * hiL2 r i - hiX r (i + 1)
      - (hiL1 r i * hiL1 r i - hiX r i - xP r i) - hiX r i = 0 ∧
    hiL2 r i * (hiX r i - hiX r (i + 1))
      - Mul.Incomplete.derivedY (xP r i) (hiX r i) (hiL1 r i) (hiL2 r i)
      - r.advice 4 ((i : ℤ) + 2 + 1) = 0 := by
  have e : ((i + 1 : ℕ) : ℤ) + 2 = (i : ℤ) + 2 + 1 := by push_cast; ring
  have e1 : ((i + 1 : ℕ) : ℤ) + 1 = (i : ℤ) + 2 := by push_cast; ring
  have e0 : (i : ℤ) + 1 = (i : ℤ) + 2 - 1 := by ring
  simp only [xP, yP, hiX, hiL1, hiL2, hiZ, Mul.Incomplete.derivedY_eq]
  rw [e, e1, e0]
  exact ⟨isBool g.«bool_check», g.«gradient_1», g.«secant_line», g.«gradient_2»⟩

/-- The high half of the incomplete additions: 125 rows from the doubled base, whose
`y`-coordinate is in the cell `y_r` of row 1, to the accumulator of row 127. -/
theorem hi_constraints (hs : Shape.«variable-base scalar mul» r) :
    Mul.Incomplete.Constraints 125 (xP r) (yP r) (hiX r) (hiL1 r) (hiL2 r)
      (hiZ r) (r.advice 3 1) (r.advice 4 127) := by
  have row := fun i hi => hi_row i (hi_gates hs i hi)
  have last := hi_last 124 hs.«q_mul_3 == 1 checks @ 126»
  have split : ∀ i < 125, i < 124 ∨ i = 124 := fun i hi => by omega
  refine ⟨?_, fun i hi => (row i (by omega)).1, fun i hi => (row i (by omega)).2.1,
    fun i hi => ?_, fun i hi => ?_, fun i hi => ?_,
    fun i hi => (row i (by omega)).2.2.2.2.2, fun i hi => ?_⟩
  · have g : r.advice 4 1 - Mul.Incomplete.derivedY (xP r 0) (hiX r 0) (hiL1 r 0)
        (hiL2 r 0) = 0 := by
      rw [Mul.Incomplete.derivedY_eq]
      exact hs.«q_mul_1 == 1 checks @ 1».«init y_a»
    rw [← start_hi_y hs]
    exact g
  · rcases split i hi with h | rfl
    · exact (row i h).2.2.1
    · exact last.1
  · rcases split i hi with h | rfl
    · exact (row i h).2.2.2.1
    · exact last.2.1
  · rcases split i hi with h | rfl
    · exact (row i h).2.2.2.2.1
    · exact last.2.2.1
  · obtain rfl : i = 124 := by omega
    exact last.2.2.2

/-! ## The low half -/

/-- A row of the low half other than its last. -/
theorem lo_row (i : ℕ) (g : Gate.«q_mul_2 == 1 checks #1» r ((i : ℤ) + 2)) :
    xP r i - xP r (i + 1) = 0 ∧ yP r i - yP r (i + 1) = 0 ∧
    (loZ r (i + 1) - loZ r i * 2) * (1 - (loZ r (i + 1) - loZ r i * 2)) = 0 ∧
    loL1 r i * (loX r i - xP r i)
      - Mul.Incomplete.derivedY (xP r i) (loX r i) (loL1 r i) (loL2 r i)
      + ((loZ r (i + 1) - loZ r i * 2) * 2 - 1) * yP r i = 0 ∧
    loL2 r i * loL2 r i - loX r (i + 1)
      - (loL1 r i * loL1 r i - loX r i - xP r i) - loX r i = 0 ∧
    loL2 r i * (loX r i - loX r (i + 1))
      - Mul.Incomplete.derivedY (xP r i) (loX r i) (loL1 r i) (loL2 r i)
      - Mul.Incomplete.derivedY (xP r (i + 1)) (loX r (i + 1)) (loL1 r (i + 1))
        (loL2 r (i + 1)) = 0 := by
  have e : ((i + 1 : ℕ) : ℤ) + 2 = (i : ℤ) + 2 + 1 := by push_cast; ring
  have e1 : ((i + 1 : ℕ) : ℤ) + 1 = (i : ℤ) + 2 := by push_cast; ring
  have e0 : (i : ℤ) + 1 = (i : ℤ) + 2 - 1 := by ring
  simp only [xP, yP, loX, loL1, loL2, loZ, Mul.Incomplete.derivedY_eq]
  rw [e, e1, e0]
  exact ⟨g.«x_p_check», g.«y_p_check», isBool g.«bool_check», g.«gradient_1»,
    g.«secant_line», g.«gradient_2»⟩

/-- The last row of the low half, whose result has its `y`-coordinate in a cell. -/
theorem lo_last (i : ℕ) (g : Gate.«q_mul_3 == 1 checks #1» r ((i : ℤ) + 2)) :
    (loZ r (i + 1) - loZ r i * 2) * (1 - (loZ r (i + 1) - loZ r i * 2)) = 0 ∧
    loL1 r i * (loX r i - xP r i)
      - Mul.Incomplete.derivedY (xP r i) (loX r i) (loL1 r i) (loL2 r i)
      + ((loZ r (i + 1) - loZ r i * 2) * 2 - 1) * yP r i = 0 ∧
    loL2 r i * loL2 r i - loX r (i + 1)
      - (loL1 r i * loL1 r i - loX r i - xP r i) - loX r i = 0 ∧
    loL2 r i * (loX r i - loX r (i + 1))
      - Mul.Incomplete.derivedY (xP r i) (loX r i) (loL1 r i) (loL2 r i)
      - r.advice 8 ((i : ℤ) + 2 + 1) = 0 := by
  have e : ((i + 1 : ℕ) : ℤ) + 2 = (i : ℤ) + 2 + 1 := by push_cast; ring
  have e1 : ((i + 1 : ℕ) : ℤ) + 1 = (i : ℤ) + 2 := by push_cast; ring
  have e0 : (i : ℤ) + 1 = (i : ℤ) + 2 - 1 := by ring
  simp only [xP, yP, loX, loL1, loL2, loZ, Mul.Incomplete.derivedY_eq]
  rw [e, e1, e0]
  exact ⟨isBool g.«bool_check», g.«gradient_1», g.«secant_line», g.«gradient_2»⟩

/-- The low half of the incomplete additions: 126 rows from the accumulator of the
high half, whose `y`-coordinate is in row 127, to the accumulator of row 128. -/
theorem lo_constraints (hs : Shape.«variable-base scalar mul» r) :
    Mul.Incomplete.Constraints 126 (xP r) (yP r) (loX r) (loL1 r) (loL2 r)
      (loZ r) (r.advice 4 127) (r.advice 8 128) := by
  have row := fun i hi => lo_row i (lo_gates hs i hi)
  have last := lo_last 125 hs.«q_mul_3 == 1 checks #1 @ 127»
  have split : ∀ i < 126, i < 125 ∨ i = 125 := fun i hi => by omega
  refine ⟨?_, fun i hi => (row i (by omega)).1, fun i hi => (row i (by omega)).2.1,
    fun i hi => ?_, fun i hi => ?_, fun i hi => ?_,
    fun i hi => (row i (by omega)).2.2.2.2.2, fun i hi => ?_⟩
  · have g : r.advice 8 1 - Mul.Incomplete.derivedY (xP r 0) (loX r 0) (loL1 r 0)
        (loL2 r 0) = 0 := by
      rw [Mul.Incomplete.derivedY_eq]
      exact hs.«q_mul_1 == 1 checks #1 @ 1».«init y_a»
    rw [← start_lo_y hs]
    exact g
  · rcases split i hi with h | rfl
    · exact (row i h).2.2.1
    · exact last.1
  · rcases split i hi with h | rfl
    · exact (row i h).2.2.2.1
    · exact last.2.1
  · rcases split i hi with h | rfl
    · exact (row i h).2.2.2.2.1
    · exact last.2.2.1
  · obtain rfl : i = 125 := by omega
    exact last.2.2.2

/-! ## The complete rounds and the last bit -/

/-- The three complete rounds, from the accumulator of the low half. -/
theorem complete_constraints (hs : Shape.«variable-base scalar mul» r) :
    ∀ i < 3, Mul.CompleteRound.Constraints (cBase r i) (cYP r i) (cAcc r i)
      (cZ r i) (cSum r i) (cAcc r (i + 1)) (cZ r (i + 1)) := by
  intro i hi
  interval_cases i
  · have d := hs.«Decompose scalar for complete bits of variable-base mul @ 130»
    refine ⟨isBool d.«bool_check», d.«y_switch», ?_, ?_⟩
    · have a := completeAdd hs.«complete Pallas addition @ 129»
      rw [acc129_x hs, acc129_y hs] at a
      exact a
    · have a := completeAdd hs.«complete Pallas addition @ 130»
      rw [acc130_x hs, acc130_y hs] at a
      exact a
  · have d := hs.«Decompose scalar for complete bits of variable-base mul @ 132»
    refine ⟨isBool d.«bool_check», d.«y_switch»,
      completeAdd hs.«complete Pallas addition @ 131», ?_⟩
    have a := completeAdd hs.«complete Pallas addition @ 132»
    rw [acc132_x hs, acc132_y hs] at a
    exact a
  · have d := hs.«Decompose scalar for complete bits of variable-base mul @ 134»
    refine ⟨isBool d.«bool_check», d.«y_switch»,
      completeAdd hs.«complete Pallas addition @ 133», ?_⟩
    have a := completeAdd hs.«complete Pallas addition @ 134»
    rw [acc134_x hs, acc134_y hs] at a
    exact a

/-- The last bit: it reads the base from row 136 and adds the point of row 135 to the
accumulator of the complete rounds. -/
theorem lsb_constraints (hs : Shape.«variable-base scalar mul» r) :
    Mul.Lsb.Constraints (r.advice 0 136, r.advice 1 136) (r.advice 0 135, r.advice 1 135)
      (cAcc r 3) (cZ r 3) (r.advice 2 136, r.advice 3 136) (r.advice 9 136) :=
  have g := hs.«LSB check @ 135»
  ⟨isBool g.«bool_check», g.«lsb_x», g.«lsb_y»,
    completeAdd hs.«complete Pallas addition @ 135»⟩

end VarMul

end Orchard.Circuit.IronwoodRecovery
