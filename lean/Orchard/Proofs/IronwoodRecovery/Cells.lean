module

public import Orchard.Circuit.IronwoodRecovery
public import Halo2.Gadgets.Ecc.Mul

/-!
# The cells of the `IronwoodRecovery` circuit, by role

The halo2 library states what an instruction constrains over cells named by their
role. This module names the cells of the regions of this circuit by those roles. It
holds definitions and the equalities that hold by definition, and no consequence of a
constraint.

- `rangeCells`: the running sum of a lookup range check region.
- `VarMul`: the cells of a region of shape `variable-base scalar mul` and of its
  overflow check, as the library's `Ecc.Mul.Cells` and `Ecc.Mul.BaseCells`. The layout
  of the region, by offset: row 0 doubles the base; rows 2 to 126 are the high half and
  rows 2 to 127 the low half of the incomplete additions, which share the base cells of
  advice columns 0 and 1; rows 129 to 134 are the complete rounds; row 135 is the last
  bit, with the result in row 136. The high half keeps its accumulator's `x`-coordinate
  in advice column 3, its gradients in columns 4 and 5, and its running sum in column
  9; the low half uses columns 7, 8 and 2, and 6. Each row of complete addition has
  its operands in columns 0 and 1 and in columns 2 and 3, and the sum in columns 2 and
  3 of the next row.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc

/-! ## The lookup range check -/

/-- The running sum of a lookup range check region: the cells of advice column 6, by
offset. -/
def rangeCells (r : Region Fp) (i : ℕ) : Fp := r.advice 6 i

/-! ## Variable-base scalar multiplication -/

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

/-- The base cells of `cells` are the named cells of the region. -/
theorem cells_base (r rr ro : Region Fp) (alpha : Fp) :
    (cells r rr ro alpha).base = baseCells r := rfl

/-- The cells of a call of `mul`, by role, for the scalar `alpha`. -/
def componentCells (n : Component.«ecc.mul».Cells Fp) (alpha : Fp) : Mul.Cells :=
  cells n.«variable-base scalar mul» n.«overflow check».«decompose s_{0..=129}»
    n.«overflow check».«overflow check» alpha

end VarMul

end Orchard.Circuit.IronwoodRecovery
