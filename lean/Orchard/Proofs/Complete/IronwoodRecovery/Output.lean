module

public import Orchard.Proofs.Complete.IronwoodRecovery.Note
public import Orchard.Proofs.Complete.IronwoodRecovery.Small

/-!
# The outputs of the IronwoodJoinSplit circuit are satisfiable

`OutputCells` holds what the cells of the namespace of an output are made of, and
`OutputCells.Valid` what those values have to satisfy, given `ρ`, which the circuit
copies from the nullifier of the input of the same index.
`Namespace.«output 0».cells` and `Namespace.«output 1».cells` build the cells, and their
`cells_constraints` prove the constraints of each namespace from `OutputCells.Valid`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities
open CompleteCurveChip ReductionChip
open Arithmetic

/-- What the cells of an output are made of. -/
structure OutputCells where
  /-- The cells of the note. -/
  note : NoteCells
  /-- The note commitment. -/
  cm : Fp × Fp
  /-- `g_d`, and the inverse of its `y`-coordinate. -/
  gd : Fp × Fp
  gInv : Fp
  /-- `pk_d`. -/
  pkd : Fp × Fp

/-- What the values of the cells of an output have to satisfy, for `ρ`, the initial
point `Q` of the hash of `NoteCommit`, and the commitment `cmx` of the public
inputs. -/
structure OutputCells.Valid (v : OutputCells) (rho : Fp) (Q : Point) (cmx : Fp) : Prop where
  note : v.note.Valid v.gd v.pkd v.cm Q
  rho : Reduction.BaseFromWords.Constraints rho fun k => v.note.word (9 + k)
  cmx : v.cm.1 = cmx
  gd : WitnessPoint.Constraints v.gd
  gInv : v.gd.2 * v.gInv = 1
  pkd : WitnessPoint.Constraints v.pkd

/-- The cells of `Namespace.«output 0»`, with `ρ` in the cell that copies it from the
nullifier of the input. -/
def Arithmetic.Namespace.«output 0».cells (v : OutputCells) (rho : Fp) :
    Namespace.«output 0».Cells Fp where
  «ZIP 2005 output note hash» := Namespace.«ZIP 2005 output note hash».cells v.note.nib v.note.word
      v.note.pk v.note.digPsi
    v.note.digRcm v.note.qp v.note.cp' v.note.kp v.note.kp' v.note.qs v.note.rs v.note.cs v.note.ks
        v.note.ks'
  «canonical output rho» := requireBaseWordsCells (fun k => v.note.word (9 + k)) v.note.rc v.note.rk
  «output rho» := packRegion (fun k => v.note.word (9 + k)) rho
  «bind output rho to input nullifier» := privateRegion rho
  «output note commitment» := Namespace.«output note commitment».cells v.note.word v.note.nb
      v.note.rs v.note.rb
    v.note.cWord v.note.cGen v.note.cAcc v.note.cSum v.note.cD v.note.cInv v.note.cPt v.note.cRacc
        v.note.cInd v.cm v.note.ca v.note.cb v.note.cc
  «output gd» := pointRegion2 v.gd
  «nonidentity gd» := nonzeroRegion v.gd.2 v.gInv
  «bind output gd» := Namespace.«bind output gd».cells v.gd v.note.gxl v.note.gxc v.note.gxk
      v.note.gxb v.note.gyl
    v.note.gyc v.note.gyk v.note.gyb'
  «output pkd» := pointRegion2 v.pkd
  «bind output pkd» := Namespace.«bind output pkd».cells v.pkd v.note.pxl v.note.pxc v.note.pxk
      v.note.pxb v.note.pyl
    v.note.pyc v.note.pyk v.note.pyb'

set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«output 0»` satisfy its constraints. -/
theorem Arithmetic.Namespace.«output 0».cells_constraints {v : OutputCells} {rho : Fp} {Q : Point}
    {instances : ℕ → ℕ → Fp} (h : v.Valid rho Q (instances 0 4)) :
    Namespace.«output 0».Constraints (Namespace.«output 0».cells v rho) instances := by
  constructor
  case «ZIP 2005 output note hash» =>
    exact Namespace.«ZIP 2005 output note hash».cells_constraints h.note.nib h.note.pack
        h.note.psiRed h.note.rcmRed
  case «canonical output rho» =>
    exact Component.«utilities.reduction.require_base_words».of_constraints h.note.rhoWords
  case «output rho» => exact packRegion_shape h.rho
  case «bind output rho to input nullifier» => exact privateRegion_bind _
  case «output note commitment» =>
    exact Namespace.«output note commitment».cells_constraints h.note.nb h.note.np h.note.rb
        h.note.rp h.note.hQ h.note.hq
      h.note.hash h.note.cMul h.note.cAdd h.cmx
  case «output gd» => exact pointRegion2_point h.gd
  case «nonidentity gd» => exact nonzeroRegion_shape h.gInv
  case «bind output gd» =>
    exact Namespace.«bind output gd».cells_constraints h.note.gdx h.note.gxb h.note.gxp h.note.gdy
        h.note.gyb h.note.gyp
  case «output pkd» => exact pointRegion2_point h.pkd
  case «bind output pkd» =>
    exact Namespace.«bind output pkd».cells_constraints h.note.pkdx h.note.pxb h.note.pxp
        h.note.pkdy h.note.pyb h.note.pyp
  all_goals exact rfl

/-- The cells of `Namespace.«output 1»`, with `ρ` in the cell that copies it from the
nullifier of the input. -/
def Arithmetic.Namespace.«output 1».cells (v : OutputCells) (rho : Fp) :
    Namespace.«output 1».Cells Fp where
  «ZIP 2005 output note hash» := Namespace.«ZIP 2005 output note hash #1».cells v.note.nib
      v.note.word v.note.pk v.note.digPsi
    v.note.digRcm v.note.qp v.note.cp' v.note.kp v.note.kp' v.note.qs v.note.rs v.note.cs v.note.ks
        v.note.ks'
  «canonical output rho» := requireBaseWordsCells (fun k => v.note.word (9 + k)) v.note.rc v.note.rk
  «output rho» := packRegion (fun k => v.note.word (9 + k)) rho
  «bind output rho to input nullifier» := privateRegion rho
  «output note commitment» := Namespace.«output note commitment #1».cells v.note.word v.note.nb
      v.note.rs v.note.rb
    v.note.cWord v.note.cGen v.note.cAcc v.note.cSum v.note.cD v.note.cInv v.note.cPt v.note.cRacc
        v.note.cInd v.cm v.note.ca v.note.cb v.note.cc
  «output gd» := pointRegion2 v.gd
  «nonidentity gd» := nonzeroRegion v.gd.2 v.gInv
  «bind output gd» := Namespace.«bind output gd».cells v.gd v.note.gxl v.note.gxc v.note.gxk
      v.note.gxb v.note.gyl
    v.note.gyc v.note.gyk v.note.gyb'
  «output pkd» := pointRegion2 v.pkd
  «bind output pkd» := Namespace.«bind output pkd».cells v.pkd v.note.pxl v.note.pxc v.note.pxk
      v.note.pxb v.note.pyl
    v.note.pyc v.note.pyk v.note.pyb'

set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«output 1»` satisfy its constraints. -/
theorem Arithmetic.Namespace.«output 1».cells_constraints {v : OutputCells} {rho : Fp} {Q : Point}
    {instances : ℕ → ℕ → Fp} (h : v.Valid rho Q (instances 0 5)) :
    Namespace.«output 1».Constraints (Namespace.«output 1».cells v rho) instances := by
  constructor
  case «ZIP 2005 output note hash» =>
    exact Namespace.«ZIP 2005 output note hash #1».cells_constraints h.note.nib h.note.pack
        h.note.psiRed h.note.rcmRed
  case «canonical output rho» =>
    exact Component.«utilities.reduction.require_base_words».of_constraints h.note.rhoWords
  case «output rho» => exact packRegion_shape h.rho
  case «bind output rho to input nullifier» => exact privateRegion_bind _
  case «output note commitment» =>
    exact Namespace.«output note commitment #1».cells_constraints h.note.nb h.note.np h.note.rb
        h.note.rp h.note.hQ h.note.hq
      h.note.hash h.note.cMul h.note.cAdd h.cmx
  case «output gd» => exact pointRegion2_point h.gd
  case «nonidentity gd» => exact nonzeroRegion_shape h.gInv
  case «bind output gd» =>
    exact Namespace.«bind output gd».cells_constraints h.note.gdx h.note.gxb h.note.gxp h.note.gdy
        h.note.gyb h.note.gyp
  case «output pkd» => exact pointRegion2_point h.pkd
  case «bind output pkd» =>
    exact Namespace.«bind output pkd».cells_constraints h.note.pkdx h.note.pxb h.note.pxp
        h.note.pkdy h.note.pyb h.note.pyp
  all_goals exact rfl

end Orchard.Circuit.IronwoodRecovery
