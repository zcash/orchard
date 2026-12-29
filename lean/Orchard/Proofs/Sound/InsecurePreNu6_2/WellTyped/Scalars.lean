-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/WellTyped/Scalars.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedFullWidth
public import Orchard.Proofs.Sound.Facts

/-!
# The circuit constrains its declared scalar cells to 3-bit windows

Each of the five declared scalars is the 85 window cells of the first region of a
full-width fixed-base multiplication: `rcv` under `[rcv] ValueCommitR` of the value
commitment, `alpha` under `[alpha] SpendAuthG`, `rivk` under `[r] R` of `CommitIvk`,
and `rcm_old` and `rcm_new` under `[r] R` of the two note commitments. Each `cell_*`
lemma of `Cells.lean` states the declared cell at an index as the cell of advice
column 4 at that row, and each `wellTyped_*` theorem follows from the `windows` lemma
of the component (`MulFixedFullWidth.lean`), which reads the range check of the gate
`Full-width fixed-base scalar mul` on every row.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Proofs

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The circuit constrains each declared `rcv` cell to be a 3-bit window. -/
theorem wellTyped_rcv (h : Action c instances) :
    AreWindows (view c instances).witness.rcv := by
  intro i
  rw [cell_rcv c instances i]
  exact Component.«ecc.mul_fixed.full_width».windows
    h.«cv_net = ValueCommit^Orchard_rcv(v_net)».«[rcv] ValueCommitR» i

/-- The circuit constrains each declared `alpha` cell to be a 3-bit window. -/
theorem wellTyped_alpha (h : Action c instances) :
    AreWindows (view c instances).witness.alpha := by
  intro i
  rw [cell_alpha c instances i]
  exact Component.«ecc.mul_fixed.full_width #1».windows h.«[alpha] SpendAuthG» i

/-- The circuit constrains each declared `rivk` cell to be a 3-bit window. -/
theorem wellTyped_rivk (h : Action c instances) :
    AreWindows (view c instances).witness.rivk := by
  intro i
  rw [cell_rivk c instances i]
  exact Component.«ecc.mul_fixed.full_width #2».windows h.«CommitIvk».«Hash ak||nk».«[r] R» i

/-- The circuit constrains each declared `rcm_old` cell to be a 3-bit window. -/
theorem wellTyped_rcmOld (h : Action c instances) :
    AreWindows (view c instances).witness.rcmOld := by
  intro i
  rw [cell_rcmOld c instances i]
  exact Component.«ecc.mul_fixed.full_width #3».windows
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0».«Process NoteCommit inputs».«[r] R»
    i

/-- The circuit constrains each declared `rcm_new` cell to be a 3-bit window. -/
theorem wellTyped_rcmNew (h : Action c instances) :
    AreWindows (view c instances).witness.rcmNew := by
  intro i
  rw [cell_rcmNew c instances i]
  exact Component.«ecc.mul_fixed.full_width #3».windows
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«[r] R»
    i

end Orchard.Circuit.InsecurePreNu6_2
