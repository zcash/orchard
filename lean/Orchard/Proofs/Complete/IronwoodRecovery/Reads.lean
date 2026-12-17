module

public import Orchard.Proofs.Complete.IronwoodRecovery.Circuit
public import Orchard.Proofs.IronwoodRecovery.View

/-!
# The declared values of the cells of the IronwoodJoinSplit circuit

What the declared values of `IronwoodJoinSplit.cells v` are, in terms of what the cells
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

theorem view_sk (k : Fin 64) :
    (view (IronwoodJoinSplit.cells v) instances).witness.«sk»[k] = v.keys.sk k := by
  fin_cases k <;> rfl

theorem view_dAsk {i : ℕ} (hi : i < 8) :
    cellsOf (view (IronwoodJoinSplit.cells v) instances).intermediate.«prf_expand_ask» i
      = v.keys.dAsk i := by
  interval_cases i <;> rfl

theorem view_dNk {i : ℕ} (hi : i < 8) :
    cellsOf (view (IronwoodJoinSplit.cells v) instances).intermediate.«prf_expand_nk» i
      = v.keys.dNk i := by
  interval_cases i <;> rfl

theorem view_dRivk {i : ℕ} (hi : i < 8) :
    cellsOf (view (IronwoodJoinSplit.cells v) instances).intermediate.«prf_expand_rivk_ext» i
      = v.keys.dRivk i := by
  interval_cases i <;> rfl

theorem view_dInt {i : ℕ} (hi : i < 8) :
    cellsOf (view (IronwoodJoinSplit.cells v) instances).intermediate.«prf_expand_rivk_int» i
      = v.keys.dInt i := by
  interval_cases i <;> rfl

theorem view_rivkExt {i : ℕ} (hi : i < 4) :
    quad (view (IronwoodJoinSplit.cells v) instances).intermediate.«rivk_ext» i = v.keys.rr i := by
  interval_cases i <;> rfl

theorem akWords_cells {i : ℕ} (hi : i < 4) :
    akWords (IronwoodJoinSplit.cells v) i = v.keys.akl i := by
  interval_cases i <;> rfl

theorem nkWords_cells {i : ℕ} (hi : i < 4) :
    nkWords (IronwoodJoinSplit.cells v) i = v.keys.rn i := by
  interval_cases i <;> rfl

/-! ## The first input -/

theorem view_input1_reads :
    NoteReads v.in0.note (view (IronwoodJoinSplit.cells v) instances).input1.rseed
      (view (IronwoodJoinSplit.cells v) instances).input1.noterepr
      (view (IronwoodJoinSplit.cells v) instances).input1.psiHash
      (view (IronwoodJoinSplit.cells v) instances).input1.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

theorem view_input1_internal :
    (view (IronwoodJoinSplit.cells v) instances).input1.internal = v.in0.internal := rfl

theorem view_input1_gd :
    (view (IronwoodJoinSplit.cells v) instances).input1.gd = v.in0.gd := rfl

theorem view_input1_rho :
    (view (IronwoodJoinSplit.cells v) instances).input1.rho = v.in0.rho := rfl

theorem view_input1_v :
    (view (IronwoodJoinSplit.cells v) instances).input1.v = v.in0.note.word 8 := rfl

theorem view_input1_cm :
    (view (IronwoodJoinSplit.cells v) instances).input1.cm = v.in0.cm := rfl

theorem view_input1_root :
    (view (IronwoodJoinSplit.cells v) instances).input1.root = v.in0.root := rfl

/-! ## The second input -/

theorem view_input2_reads :
    NoteReads v.in1.note (view (IronwoodJoinSplit.cells v) instances).input2.rseed
      (view (IronwoodJoinSplit.cells v) instances).input2.noterepr
      (view (IronwoodJoinSplit.cells v) instances).input2.psiHash
      (view (IronwoodJoinSplit.cells v) instances).input2.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

theorem view_input2_internal :
    (view (IronwoodJoinSplit.cells v) instances).input2.internal = v.in1.internal := rfl

theorem view_input2_gd :
    (view (IronwoodJoinSplit.cells v) instances).input2.gd = v.in1.gd := rfl

theorem view_input2_rho :
    (view (IronwoodJoinSplit.cells v) instances).input2.rho = v.in1.rho := rfl

theorem view_input2_v :
    (view (IronwoodJoinSplit.cells v) instances).input2.v = v.in1.note.word 8 := rfl

theorem view_input2_cm :
    (view (IronwoodJoinSplit.cells v) instances).input2.cm = v.in1.cm := rfl

theorem view_input2_root :
    (view (IronwoodJoinSplit.cells v) instances).input2.root = v.in1.root := rfl

/-! ## The first output -/

theorem view_output1_reads :
    NoteReads v.out0.note (view (IronwoodJoinSplit.cells v) instances).output1.rseed
      (view (IronwoodJoinSplit.cells v) instances).output1.noterepr
      (view (IronwoodJoinSplit.cells v) instances).output1.psiHash
      (view (IronwoodJoinSplit.cells v) instances).output1.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

theorem view_output1_v :
    (view (IronwoodJoinSplit.cells v) instances).output1.v = v.out0.note.word 8 := rfl

theorem view_output1_gd :
    (view (IronwoodJoinSplit.cells v) instances).output1.gd = v.out0.gd := rfl

theorem view_output1_pkd :
    (view (IronwoodJoinSplit.cells v) instances).output1.pkd = v.out0.pkd := rfl

/-! ## The second output -/

theorem view_output2_reads :
    NoteReads v.out1.note (view (IronwoodJoinSplit.cells v) instances).output2.rseed
      (view (IronwoodJoinSplit.cells v) instances).output2.noterepr
      (view (IronwoodJoinSplit.cells v) instances).output2.psiHash
      (view (IronwoodJoinSplit.cells v) instances).output2.rcmHash where
  rseed k := by fin_cases k <;> rfl
  noterepr i hi := by interval_cases i <;> rfl
  psiHash i hi := by interval_cases i <;> rfl
  rcmHash i hi := by interval_cases i <;> rfl

theorem view_output2_v :
    (view (IronwoodJoinSplit.cells v) instances).output2.v = v.out1.note.word 8 := rfl

theorem view_output2_gd :
    (view (IronwoodJoinSplit.cells v) instances).output2.gd = v.out1.gd := rfl

theorem view_output2_pkd :
    (view (IronwoodJoinSplit.cells v) instances).output2.pkd = v.out1.pkd := rfl

end Orchard.Circuit.IronwoodRecovery
