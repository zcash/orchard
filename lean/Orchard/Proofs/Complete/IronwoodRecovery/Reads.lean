module

public import Orchard.Proofs.Complete.IronwoodRecovery.Circuit
public import Orchard.Proofs.IronwoodRecovery.HashBindings

/-!
# The declared values of the cells of the IronwoodJoinSplit circuit

What the declared values of `Arithmetic.Circuit.cells v` are, in terms of what the cells
are made of. `NoteReads` collects those of the hashes of one note.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities

variable (v : CircuitCells) (instances : ℕ → ℕ → Fp)

/-- The declared values of the hashes of a note are the cells of the note. -/
structure NoteReads (n : NoteCells) (rseed : Vector Fp 64) (noterepr : Vector Fp 17)
    (psiHash rcmHash : Vector Fp 8) : Prop where
  rseed : ∀ k : Fin 64, rseed[k] = n.nib k
  noterepr : ∀ i < 17, cellsOf noterepr i = n.word i
  psiHash : ∀ i < 8, cellsOf psiHash i = n.digPsi i
  rcmHash : ∀ i < 8, cellsOf rcmHash i = n.digRcm i

/-! ## The shared keys -/

/-- The declared `sk` holds the nibbles of the spending key. -/
theorem view_sk (k : Fin 64) :
    (view (Arithmetic.Circuit.cells v) instances).witness.«sk»[k] = v.keys.sk k := by
  fin_cases k <;> rfl

/-- The declared hash `prf_expand_ask` holds the digest cells of `H^ask`. -/
theorem view_dAsk {i : ℕ} (hi : i < 8) :
    cellsOf (view (Arithmetic.Circuit.cells v) instances).intermediate.«prf_expand_ask» i
      = v.keys.dAsk i := by
  interval_cases i <;> rfl

/-- The declared hash `prf_expand_nk` holds the digest cells of `H^nk`. -/
theorem view_dNk {i : ℕ} (hi : i < 8) :
    cellsOf (view (Arithmetic.Circuit.cells v) instances).intermediate.«prf_expand_nk» i
      = v.keys.dNk i := by
  interval_cases i <;> rfl

/-- The declared hash `prf_expand_rivk_ext` holds the digest cells of `H^rivk_legacy`. -/
theorem view_dRivk {i : ℕ} (hi : i < 8) :
    cellsOf (view (Arithmetic.Circuit.cells v) instances).intermediate.«prf_expand_rivk_ext» i
      = v.keys.dRivk i := by
  interval_cases i <;> rfl

/-- The declared hash `prf_expand_rivk_int` holds the digest cells of `H^rivk_int`. -/
theorem view_dInt {i : ℕ} (hi : i < 8) :
    cellsOf (view (Arithmetic.Circuit.cells v) instances).intermediate.«prf_expand_rivk_int» i
      = v.keys.dInt i := by
  interval_cases i <;> rfl

/-- The declared `rivk_ext` holds the limbs of the remainder of its reduction. -/
theorem view_rivkExt {i : ℕ} (hi : i < 4) :
    quad (view (Arithmetic.Circuit.cells v) instances).intermediate.«rivk_ext» i = v.keys.rr i := by
  interval_cases i <;> rfl

/-- The words of `ak` that `H^rivk_int` hashes are the limbs of `ak` of the shared keys. -/
theorem akWords_cells {i : ℕ} (hi : i < 4) :
    akWords (Arithmetic.Circuit.cells v) i = v.keys.akl i := by
  interval_cases i <;> rfl

/-- The words of `nk` that `H^rivk_int` hashes are the limbs of `nk` of the shared keys. -/
theorem nkWords_cells {i : ℕ} (hi : i < 4) :
    nkWords (Arithmetic.Circuit.cells v) i = v.keys.rn i := by
  interval_cases i <;> rfl

/-! ## The first input -/

/-- The declared values of the hashes of the first input are the cells of its note. -/
theorem view_input1_reads :
    NoteReads v.in0.note (view (Arithmetic.Circuit.cells v) instances).input1.rseed
      (view (Arithmetic.Circuit.cells v) instances).input1.noterepr
      (view (Arithmetic.Circuit.cells v) instances).input1.psiHash
      (view (Arithmetic.Circuit.cells v) instances).input1.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

/-! ## The second input -/

/-- The declared values of the hashes of the second input are the cells of its note. -/
theorem view_input2_reads :
    NoteReads v.in1.note (view (Arithmetic.Circuit.cells v) instances).input2.rseed
      (view (Arithmetic.Circuit.cells v) instances).input2.noterepr
      (view (Arithmetic.Circuit.cells v) instances).input2.psiHash
      (view (Arithmetic.Circuit.cells v) instances).input2.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

/-! ## The first output -/

/-- The declared values of the hashes of the first output are the cells of its note. -/
theorem view_output1_reads :
    NoteReads v.out0.note (view (Arithmetic.Circuit.cells v) instances).output1.rseed
      (view (Arithmetic.Circuit.cells v) instances).output1.noterepr
      (view (Arithmetic.Circuit.cells v) instances).output1.psiHash
      (view (Arithmetic.Circuit.cells v) instances).output1.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

/-! ## The second output -/

/-- The declared values of the hashes of the second output are the cells of its note. -/
theorem view_output2_reads :
    NoteReads v.out1.note (view (Arithmetic.Circuit.cells v) instances).output2.rseed
      (view (Arithmetic.Circuit.cells v) instances).output2.noterepr
      (view (Arithmetic.Circuit.cells v) instances).output2.psiHash
      (view (Arithmetic.Circuit.cells v) instances).output2.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

end Orchard.Circuit.IronwoodRecovery
