-- Replayed from Orchard/Proofs/FixedPostNu6_2/Cells.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.IntervalCases
public import Orchard.Proofs.InsecurePreNu6_2.View
public import Halo2.Gadgets.Sinsemilla.HashToPoint
public import Halo2.Gadgets.Sinsemilla.Merkle

/-!
# The cells of the `InsecurePreNu6_2` circuit, by role

The halo2 library states what an instruction constrains over cells named by their
role. This module names the cells of the regions of this circuit by those roles, and
states where the cells of the declared values are. It holds definitions and the
equalities that hold by definition, and no consequence of a constraint.

- `SinsemillaChip1.chip` and `SinsemillaChip2.chip`: the columns of the two Sinsemilla
  chips, as the library's `Sinsemilla.HashToPoint.Columns`. The first has `x_a`, `x_p`,
  the running sum `z`, `λ_1`, and `λ_2` in advice columns 0 to 4, `q_s2` in fixed
  column 12, and the fixed `y_Q` in fixed column 3. The second has the same in advice
  columns 5 to 9, with `q_s2` in fixed column 13 and `y_Q` in fixed column 4.
- `Shape.«swap».levelCells` and `Shape.«swap #1».levelCells`: the cells of a level of
  the Merkle path on each chip, as the library's
  `Sinsemilla.Merkle.CalculateRoot.LevelCells`.
- `cell_rcv`, `cell_alpha`, `cell_rivk`, `cell_rcmOld`, and `cell_rcmNew`: each of the
  five declared scalars is the 85 window cells of the first region of a full-width
  fixed-base multiplication.

The cells that only the soundness proofs name are beside those proofs: the running sum
of a lookup range check region in `Sound/InsecurePreNu6_2/Lookup.lean`, the fixed
columns of a window table in `Sound/InsecurePreNu6_2/MulFixedCommon.lean`, the cells of
variable-base multiplication in `Sound/InsecurePreNu6_2/MulRows.lean`, and the cell of
the declared `ivk` in `Sound/InsecurePreNu6_2/CommitIvk.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Proofs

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
  obtain ⟨i, hi⟩ := i
  dsimp only [view, Action.witness]
  rw [Fin.getElem_fin, Vector.getElem_append]
  split <;> interval_cases i <;> rfl

/-- Each declared `alpha` cell is the window cell of `[alpha] SpendAuthG` at its index. -/
theorem cell_alpha (i : Fin 85) :
    (view c instances).witness.alpha[i] =
      c.«[alpha] SpendAuthG».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  obtain ⟨i, hi⟩ := i
  dsimp only [view, Action.witness]
  rw [Fin.getElem_fin, Vector.getElem_append]
  split <;> interval_cases i <;> rfl

/-- Each declared `rivk` cell is the window cell of `[r] R` of `CommitIvk` at its
index. -/
theorem cell_rivk (i : Fin 85) :
    (view c instances).witness.rivk[i] =
      c.«CommitIvk».«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  obtain ⟨i, hi⟩ := i
  dsimp only [view, Action.witness]
  rw [Fin.getElem_fin, Vector.getElem_append]
  split <;> interval_cases i <;> rfl

/-- Each declared `rcm_old` cell is the window cell of `[r] R` of the old note's
commitment at its index. -/
theorem cell_rcmOld (i : Fin 85) :
    (view c instances).witness.rcmOld[i] =
      c.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0».«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  obtain ⟨i, hi⟩ := i
  dsimp only [view, Action.witness]
  rw [Fin.getElem_fin, Vector.getElem_append]
  split <;> interval_cases i <;> rfl

/-- Each declared `rcm_new` cell is the window cell of `[r] R` of the new note's
commitment at its index. -/
theorem cell_rcmNew (i : Fin 85) :
    (view c instances).witness.rcmNew[i] =
      c.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) := by
  obtain ⟨i, hi⟩ := i
  dsimp only [view, Action.witness]
  rw [Fin.getElem_fin, Vector.getElem_append]
  split <;> interval_cases i <;> rfl

end Cells

end Orchard.Circuit.InsecurePreNu6_2
