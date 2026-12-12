-- Replayed from Orchard/Proofs/FixedPostNu6_2/Cells.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.FinCases
public import Orchard.Proofs.InsecurePreNu6_2.View
public import Halo2.Gadgets.Ecc.Mul
public import Halo2.Gadgets.Sinsemilla.HashToPoint
public import Halo2.Gadgets.Sinsemilla.Merkle

/-!
# The cells of the `InsecurePreNu6_2` circuit, by role

The halo2 library states what an instruction constrains over cells named by their
role. This module names the cells of the regions of this circuit by those roles, and
states where the cells of the declared values are. It holds definitions and the
equalities that hold by definition, and no consequence of a constraint.

- `rangeCells`: the running sum of a lookup range check region.
- `SinsemillaChip1.chip` and `SinsemillaChip2.chip`: the columns of the two Sinsemilla
  chips, as the library's `Sinsemilla.HashToPoint.Columns`. The first has `x_a`, `x_p`,
  the running sum `z`, `λ_1`, and `λ_2` in advice columns 0 to 4, `q_s2` in fixed
  column 12, and the fixed `y_Q` in fixed column 3. The second has the same in advice
  columns 5 to 9, with `q_s2` in fixed column 13 and `y_Q` in fixed column 4.
- `windowCols`: the fixed columns of a window table of a fixed-base multiplication.
- `VarMul`: the cells of a region of shape `variable-base scalar mul` and of its
  overflow check, as the library's `Ecc.Mul.Cells` and `Ecc.Mul.BaseCells`. The layout
  of the region, by offset: row 0 doubles the base; rows 2 to 126 are the high half and
  rows 2 to 127 the low half of the incomplete additions, which share the base cells of
  advice columns 0 and 1; rows 129 to 134 are the complete rounds; row 135 is the last
  bit, with the result in row 136. The high half keeps its accumulator's `x`-coordinate
  in advice column 3, its gradients in columns 4 and 5, and its running sum in column
  9; the low half uses columns 7, 8 and 2, and 6.
- `Shape.«swap».levelCells` and `Shape.«swap #1».levelCells`: the cells of a level of
  the Merkle path on each chip, as the library's
  `Sinsemilla.Merkle.CalculateRoot.LevelCells`.
- `cell_rcv`, `cell_alpha`, `cell_rivk`, `cell_rcmOld`, and `cell_rcmNew`: each of the
  five declared scalars is the 85 window cells of the first region of a full-width
  fixed-base multiplication. `commit_ivk_ivk` states the cell of the declared `ivk`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Proofs

/-! ## The lookup range check -/

/-- The running sum of a lookup range check region: the cells of advice column 9, by
offset. -/
def rangeCells (r : Region Fp) (i : ℕ) : Fp := r.advice 9 i

/-! ## The two Sinsemilla chips -/

namespace SinsemillaChip1

/-- The columns of the first Sinsemilla chip. -/
abbrev chip : Sinsemilla.HashToPoint.Columns :=
  { xA := 0, xP := 1, z := 2, lambda1 := 3, lambda2 := 4, qS2 := 12, yQ := 3 }

end SinsemillaChip1

namespace SinsemillaChip2

/-- The columns of the second Sinsemilla chip. -/
abbrev chip : Sinsemilla.HashToPoint.Columns :=
  { xA := 5, xP := 6, z := 7, lambda1 := 8, lambda2 := 9, qS2 := 13, yQ := 4 }

end SinsemillaChip2

/-! ## Fixed-base scalar multiplication -/

/-- The fixed columns of a window table in this circuit: the eight columns
`lagrange_coeffs`, then the column `fixed_z`. -/
def windowCols : List ℕ := [3, 4, 5, 6, 7, 8, 9, 10, 11]

/-- A window table has nine fixed columns. -/
theorem windowCols_length : windowCols.length = 9 := rfl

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
  doubleP := (Cell.«variable-base scalar mul».«x_p» r,
    Cell.«variable-base scalar mul».«y_p» r)
  doubleQ := (Cell.«variable-base scalar mul».«x_q» r,
    Cell.«variable-base scalar mul».«y_q» r)
  incomplete := (Cell.«variable-base scalar mul».«x_p #1» r,
    Cell.«variable-base scalar mul».«y_p #1» r)
  complete1 := (Cell.«variable-base scalar mul».«x_p #127» r,
    Cell.«variable-base scalar mul».«Copy `base.y`» r)
  complete2 := (Cell.«variable-base scalar mul».«x_p #129» r,
    Cell.«variable-base scalar mul».«Copy `base.y` #1» r)
  complete3 := (Cell.«variable-base scalar mul».«x_p #131» r,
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

/-! ## The levels of the Merkle path -/

/-- The cells of a level on the first chip, from its `swap` region and its
`hash_to_point` region. -/
def Shape.«swap».levelCells (swap hash : Region Fp) :
    Sinsemilla.Merkle.CalculateRoot.LevelCells where
  node := Cell.«swap».«copy a» swap
  sibling := Cell.«swap».«witness b» swap
  bit := Cell.«swap».«swap» swap
  left := Cell.«swap».«a_swapped» swap
  right := Cell.«swap».«b_swapped» swap
  out := Cell.«hash_to_point».«x_a #51» hash

/-- The cells of a level on the second chip, from its `swap` region and its
`hash_to_point` region. -/
def Shape.«swap #1».levelCells (swap hash : Region Fp) :
    Sinsemilla.Merkle.CalculateRoot.LevelCells where
  node := Cell.«swap #1».«copy a» swap
  sibling := Cell.«swap #1».«witness b» swap
  bit := Cell.«swap #1».«swap» swap
  left := Cell.«swap #1».«a_swapped» swap
  right := Cell.«swap #1».«b_swapped» swap
  out := Cell.«hash_to_point #1».«x_a #51» hash

/-! ## The cells of the declared values -/

section Cells
variable (c : Action.Cells Fp) (instances : Nat → Nat → Fp)

/-- Each declared `rcv` cell is the window cell of `[rcv] ValueCommitR` at its index. -/
theorem cell_rcv (i : Fin 85) :
    (view c instances).witness.rcv[i] =
      c.«cv_net = ValueCommit^Orchard_rcv(v_net)».«[rcv] ValueCommitR».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  fin_cases i <;> rfl

/-- Each declared `alpha` cell is the window cell of `[alpha] SpendAuthG` at its index. -/
theorem cell_alpha (i : Fin 85) :
    (view c instances).witness.alpha[i] =
      c.«[alpha] SpendAuthG».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  fin_cases i <;> rfl

/-- Each declared `rivk` cell is the window cell of `[r] R` of `CommitIvk` at its
index. -/
theorem cell_rivk (i : Fin 85) :
    (view c instances).witness.rivk[i] =
      c.«CommitIvk».«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  fin_cases i <;> rfl

/-- Each declared `rcm_old` cell is the window cell of `[r] R` of the old note's
commitment at its index. -/
theorem cell_rcmOld (i : Fin 85) :
    (view c instances).witness.rcmOld[i] =
      c.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0».«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  fin_cases i <;> rfl

/-- Each declared `rcm_new` cell is the window cell of `[r] R` of the new note's
commitment at its index. -/
theorem cell_rcmNew (i : Fin 85) :
    (view c instances).witness.rcmNew[i] =
      c.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  fin_cases i <;> rfl

end Cells

section Declared
variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The declared value `ivk` is the `x` cell of the result of the addition. -/
theorem commit_ivk_ivk :
    (view c instances).intermediate.ivk =
      Cell.«complete point addition».«x_r» c.«CommitIvk».«Hash ak||nk».«M + [r] R» := rfl

end Declared

end Orchard.Circuit.InsecurePreNu6_2
