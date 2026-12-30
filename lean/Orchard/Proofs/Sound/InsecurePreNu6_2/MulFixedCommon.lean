-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/MulFixedCommon.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.Cells
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Ecc
public import Halo2.Gadgets.Ecc.MulFixed.Table

/-!
# Fixed-base scalar multiplication in the `InsecurePreNu6_2` circuit: shared parts

What the three fixed-base multiplications of the circuit share when they are read as
the constraints of `Halo2.Gadgets.Ecc.MulFixed`: the gates `complete addition` and
`incomplete addition` in the form of the library's constraints. Both gates are applied
at many offsets of a region, so the lemmas are over the columns. The fixed columns
that hold a window table are `windowCols`. The region of `add` that
follows each multiplication is read in `Orchard/Proofs/Sound/InsecurePreNu6_2/Ecc.lean`,
which this module imports, as `Shape.«complete point addition».contract`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed

/-- The fixed columns of a window table in this circuit: the eight columns
`lagrange_coeffs`, then the column `fixed_z`. -/
def windowCols : List ℕ := [3, 4, 5, 6, 7, 8, 9, 10, 11]

/-- The gate `complete addition` is the library's `CompleteAdd` of its cells. -/
theorem completeAdd_of_gate {rg : Region Fp} {off : ℤ} (g : Gate.«complete addition» rg off) :
    CompleteAdd (rg.advice 0 off) (rg.advice 1 off) (rg.advice 2 off) (rg.advice 3 off)
      (rg.advice 4 off) (rg.advice 5 off) (rg.advice 6 off) (rg.advice 7 off) (rg.advice 8 off)
      (rg.advice 2 (off + 1)) (rg.advice 3 (off + 1)) :=
  ⟨g.«1», g.«2», g.«3a», g.«3b», g.«3c», g.«3d», g.«4a», g.«4b», g.«5a», g.«5b», g.«6a», g.«6b»⟩

/-- The gate `incomplete addition` on row `w`, over cell functions of the row. -/
theorem incompleteAdd_of_gate {rg : Region Fp} {w : ℕ}
    (g : Gate.«incomplete addition» rg (w : ℤ)) :
    ((rg.advice 2 ((w + 1 : ℕ) : ℤ) + rg.advice 2 (w : ℤ) + rg.advice 0 (w : ℤ))
        * (rg.advice 0 (w : ℤ) - rg.advice 2 (w : ℤ)) * (rg.advice 0 (w : ℤ) - rg.advice 2 (w : ℤ))
        - (rg.advice 1 (w : ℤ) - rg.advice 3 (w : ℤ)) * (rg.advice 1 (w : ℤ) - rg.advice 3 (w : ℤ))
        = 0) ∧
      ((rg.advice 3 ((w + 1 : ℕ) : ℤ) + rg.advice 3 (w : ℤ))
        * (rg.advice 0 (w : ℤ) - rg.advice 2 (w : ℤ))
        - (rg.advice 1 (w : ℤ) - rg.advice 3 (w : ℤ))
          * (rg.advice 2 (w : ℤ) - rg.advice 2 ((w + 1 : ℕ) : ℤ)) = 0) := by
  have gx := g.«x_r»
  have gy := g.«y_r»
  simp only [Nat.cast_add, Nat.cast_one]
  exact ⟨gx, gy⟩

end Orchard.Circuit.InsecurePreNu6_2
