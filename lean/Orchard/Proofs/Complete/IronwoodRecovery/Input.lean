module

public import Orchard.Proofs.Complete.IronwoodRecovery.KeyHashes
public import Orchard.Proofs.Complete.IronwoodRecovery.Mul
public import Orchard.Proofs.Complete.IronwoodRecovery.Note
public import Orchard.Proofs.Complete.IronwoodRecovery.Poseidon
public import Orchard.Proofs.Complete.IronwoodRecovery.Small

/-!
# The inputs of the IronwoodJoinSplit circuit are satisfiable

`InputCells` holds what the cells of the namespace of an input are made of, and
`InputCells.Valid` what those values have to satisfy, given `nk` and the two incoming
viewing keys, which the namespace copies from the shared keys.
`Namespace.«input 0».cells` and `Namespace.«input 1».cells` build the cells, and their
`cells_constraints` prove the constraints of each namespace from `InputCells.Valid`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities Halo2.Gadgets.Poseidon
open CompleteCurveChip ReductionChip

/-- What the cells of an input are made of. -/
structure InputCells where
  /-- The cells of the note. -/
  note : NoteCells
  /-- The note commitment. -/
  cm : Fp × Fp
  /-- The key scope, the incoming viewing key that it selects, and the other one. -/
  (internal ivk other : Fp)
  /-- `g_d`. -/
  gd : Fp × Fp
  /-- The cells of `[ivk] g_d`, and the result `pk_d`. -/
  mul : Mul.Cells
  mulInd : ℕ → Fp × Fp × Fp
  pkd : Fp × Fp
  /-- `ρ` and `ψ`. -/
  (rho psi : Fp)
  /-- The cells of the Poseidon hash of `nk` and `ρ`. -/
  (init0 init1 init2 : Fp)
  (st0 st1 st2 sbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp)
  /-- The nullifier scalar, its limbs with their complement and carries, and its
  bits. -/
  s : Fp
  (sl sc sk sb : ℕ → Fp)
  /-- The cells of the multiple of the nullifier base, the nullifier point, and the
  indicators of its addition. -/
  (kPt kAcc : ℕ → Fp × Fp)
  kInd : ℕ → Fp × Fp × Fp
  nf : Fp × Fp
  nInd : Fp × Fp × Fp
  /-- The two limbs of the root of the input, and of the anchor. -/
  (root anchor : Fp × Fp)

/-- What the values of the cells of an input have to satisfy, for `nk`, the two
incoming viewing keys, the initial point `Q` of the hash of `NoteCommit`, and the
nullifier `nfPub` and the anchor of the public inputs. -/
structure InputCells.Valid (v : InputCells) (nk ext int : Fp) (Q : Point)
    (nfPub : Fp) (anchorPub : Fp × Fp) : Prop where
  note : v.note.Valid v.gd v.pkd v.cm Q
  mux : (v.internal = 0 ∧ v.ivk = ext ∧ v.other = int)
    ∨ (v.internal = 1 ∧ v.ivk = int ∧ v.other = ext)
  gd : WitnessPointNonId.Constraints v.gd
  mulGates : Mul.Gates rangeWords v.mul
  mulCompact : VarMul.MulCompact v.mul v.mulInd
  mulAlpha : v.mul.alpha = v.ivk
  mulBase : v.mul.base.Anchored v.gd
  mulResult : v.mul.result = v.pkd
  rho : Reduction.BaseFromWords.Constraints v.rho fun k => v.note.word (9 + k)
  psi : Reduction.BaseFromWords.Constraints v.psi fun k => v.note.word (13 + k)
  poseidon : Hash.Constraints nk v.rho v.init0 v.init1 v.init2 v.st0 v.st1 v.st2 v.sbox v.rcA0
    v.rcA1 v.rcA2 v.rcB0 v.rcB1 v.rcB2
  sum : v.s = v.st0 36 + v.psi
  sWords : Reduction.BaseWords.Constraints v.s v.sl v.sc (fun i => (baseMaxWords i : Fp)) v.sk
  sb : ∀ i, v.sb i * (v.sb i - 1) = 0
  sp : ∀ k < 4, v.sl k = ∑ i ∈ Finset.range 64, v.sb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  kMul : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #3».table)
    (Multiply.windowBit 255 v.sb) v.kPt v.kAcc v.kInd
  nfAdd : Add.Compact.Constraints v.cm (v.kAcc 63) v.nf v.nInd.1 v.nInd.2.1 v.nInd.2.2
  nfPub : v.nf.1 = nfPub
  root : v.note.word 8 = 0 ∨ v.root = v.anchor
  anchor : v.anchor = anchorPub

/-- The cells of `Namespace.«input 0»`, with `nk` and the two incoming viewing keys in
the cells that copy them from the shared keys. -/
def Namespace.«input 0».cells (v : InputCells) (nk ext int : Fp) :
    Namespace.«input 0».Cells Fp where
  «ZIP 2005 note hash» := Namespace.«ZIP 2005 note hash».cells v.note.nib v.note.word v.note.pk
      v.note.digPsi v.note.digRcm
    v.note.qp v.note.cp' v.note.kp v.note.kp' v.note.qs v.note.rs v.note.cs v.note.ks v.note.ks'
  «canonical rho» := requireBaseWordsCells (fun k => v.note.word (9 + k)) v.note.rc v.note.rk
  «legacy note commitment» := Namespace.«legacy note commitment».cells v.note.word v.note.nb
      v.note.rs v.note.rb
    v.note.cWord v.note.cGen v.note.cAcc v.note.cSum v.note.cD v.note.cInv v.note.cPt v.note.cRacc
        v.note.cInd v.cm v.note.ca v.note.cb v.note.cc
  «input key scope» := privateRegion v.internal
  «select input ivk» := muxRegion v.internal ext int v.ivk v.other
  «diversified base» := pointRegion2 v.gd
  «bind gd» := Namespace.«bind gd».cells v.gd v.note.gxl v.note.gxc v.note.gxk v.note.gxb
      v.note.gyl v.note.gyc v.note.gyk v.note.gyb'
  «[ivk] gd» := Component.«ecc.mul».cells v.mul v.mulInd v.ivk v.gd v.pkd
  «bind pkd» := Namespace.«bind pkd».cells v.pkd v.note.pxl v.note.pxc v.note.pxk v.note.pxb
      v.note.pyl v.note.pyc v.note.pyk
    v.note.pyb'
  «rho» := packRegion (fun k => v.note.word (9 + k)) v.rho
  «psi» := packRegion (fun k => v.note.word (13 + k)) v.psi
  «Orchard nullifier PRF» := Namespace.«Orchard nullifier PRF».cells nk v.rho v.init0 v.init1
    v.init2 v.st0 v.st1 v.st2 v.sbox v.rcA0 v.rcA1 v.rcA2 v.rcB0 v.rcB1 v.rcB2
  «nullifier scalar» := addRegion (v.st0 36) v.psi v.s
  «nullifier bits» := Namespace.«nullifier bits».cells v.s v.sl v.sc v.sk v.sb
  «nullifier fixed base» := Component.«ecc.complete_curve.multiply #3».cells
    (Multiply.windowBit 255 v.sb) v.kPt v.kAcc v.kInd
  «Orchard nullifier» := additionRegion v.cm (v.kAcc 63) v.nf v.nInd
  «recovery leaf» := leafRegion v.cm.1 v.rho
  «recovery root» := Namespace.«recovery root».cells (v.note.word 8) v.root v.anchor

set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«input 0»` satisfy its constraints. -/
theorem Namespace.«input 0».cells_constraints {v : InputCells} {nk ext int : Fp}
    {Q : Point} {instances : ℕ → ℕ → Fp}
    (h : v.Valid nk ext int Q (instances 0 2) (instances 0 0, instances 0 1)) :
    Namespace.«input 0».Constraints (Namespace.«input 0».cells v nk ext int) instances := by
  constructor
  case «ZIP 2005 note hash» =>
    exact Namespace.«ZIP 2005 note hash».cells_constraints h.note.nib h.note.pack h.note.psiRed
        h.note.rcmRed
  case «canonical rho» =>
    exact Component.«utilities.reduction.require_base_words».of_constraints h.note.rhoWords
  case «legacy note commitment» =>
    exact Namespace.«legacy note commitment».cells_constraints h.note.nb h.note.np h.note.rb
        h.note.rp h.note.hQ h.note.hq
      h.note.hash h.note.cMul h.note.cAdd
  case «input key scope» => exact privateRegion_shape _
  case «select input ivk» =>
    refine muxRegion_shape ?_
    rcases h.mux with ⟨a, b, c⟩ | ⟨a, b, c⟩
    · exact Or.inl ⟨a, b, c⟩
    · exact Or.inr ⟨a, b, c⟩
  case «diversified base» => exact pointRegion2_nonidentity h.gd
  case «bind gd» =>
    exact Namespace.«bind gd».cells_constraints h.note.gdx h.note.gxb h.note.gxp h.note.gdy
        h.note.gyb h.note.gyp
  case «[ivk] gd» =>
    exact Component.«ecc.mul».cells_constraints h.mulGates h.mulCompact h.mulAlpha h.mulBase
      h.mulResult
  case «bind pkd» =>
    exact Namespace.«bind pkd».cells_constraints h.note.pkdx h.note.pxb h.note.pxp h.note.pkdy
        h.note.pyb h.note.pyp
  case «rho» => exact packRegion_shape h.rho
  case «psi» => exact packRegion_shape h.psi
  case «Orchard nullifier PRF» =>
    exact Namespace.«Orchard nullifier PRF».cells_constraints h.poseidon
  case «nullifier scalar» => exact addRegion_shape h.sum
  case «nullifier bits» =>
    exact Namespace.«nullifier bits».cells_constraints h.sWords h.sb h.sp
  case «nullifier fixed base» =>
    exact Component.«ecc.complete_curve.multiply #3».cells_constraints h.kMul
      (ite_eq_right (by decide))
  case «Orchard nullifier» => exact additionRegion_complete h.nfAdd
  case «recovery leaf» => exact leafRegion_leaf _ _
  case «recovery root» =>
    exact Namespace.«recovery root».cells_constraints h.root
      (congrArg Prod.fst h.anchor) (congrArg Prod.snd h.anchor)
  case «Orchard nullifier / sum x» => exact h.nfPub
  all_goals exact rfl

/-- The cells of `Namespace.«input 1»`, with `nk` and the two incoming viewing keys in
the cells that copy them from the shared keys. -/
def Namespace.«input 1».cells (v : InputCells) (nk ext int : Fp) :
    Namespace.«input 1».Cells Fp where
  «ZIP 2005 note hash» := Namespace.«ZIP 2005 note hash #1».cells v.note.nib v.note.word v.note.pk
      v.note.digPsi v.note.digRcm
    v.note.qp v.note.cp' v.note.kp v.note.kp' v.note.qs v.note.rs v.note.cs v.note.ks v.note.ks'
  «canonical rho» := requireBaseWordsCells (fun k => v.note.word (9 + k)) v.note.rc v.note.rk
  «legacy note commitment» := Namespace.«legacy note commitment».cells v.note.word v.note.nb
      v.note.rs v.note.rb
    v.note.cWord v.note.cGen v.note.cAcc v.note.cSum v.note.cD v.note.cInv v.note.cPt v.note.cRacc
        v.note.cInd v.cm v.note.ca v.note.cb v.note.cc
  «input key scope» := privateRegion v.internal
  «select input ivk» := muxRegion v.internal ext int v.ivk v.other
  «diversified base» := pointRegion2 v.gd
  «bind gd» := Namespace.«bind gd».cells v.gd v.note.gxl v.note.gxc v.note.gxk v.note.gxb
      v.note.gyl v.note.gyc v.note.gyk v.note.gyb'
  «[ivk] gd» := Component.«ecc.mul».cells v.mul v.mulInd v.ivk v.gd v.pkd
  «bind pkd» := Namespace.«bind pkd».cells v.pkd v.note.pxl v.note.pxc v.note.pxk v.note.pxb
      v.note.pyl v.note.pyc v.note.pyk
    v.note.pyb'
  «rho» := packRegion (fun k => v.note.word (9 + k)) v.rho
  «psi» := packRegion (fun k => v.note.word (13 + k)) v.psi
  «Orchard nullifier PRF» := Namespace.«Orchard nullifier PRF».cells nk v.rho v.init0 v.init1
    v.init2 v.st0 v.st1 v.st2 v.sbox v.rcA0 v.rcA1 v.rcA2 v.rcB0 v.rcB1 v.rcB2
  «nullifier scalar» := addRegion (v.st0 36) v.psi v.s
  «nullifier bits» := Namespace.«nullifier bits».cells v.s v.sl v.sc v.sk v.sb
  «nullifier fixed base» := Component.«ecc.complete_curve.multiply #3».cells
    (Multiply.windowBit 255 v.sb) v.kPt v.kAcc v.kInd
  «Orchard nullifier» := additionRegion v.cm (v.kAcc 63) v.nf v.nInd
  «recovery leaf» := leafRegion v.cm.1 v.rho
  «recovery root» := Namespace.«recovery root».cells (v.note.word 8) v.root v.anchor

set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«input 1»` satisfy its constraints. -/
theorem Namespace.«input 1».cells_constraints {v : InputCells} {nk ext int : Fp}
    {Q : Point} {instances : ℕ → ℕ → Fp}
    (h : v.Valid nk ext int Q (instances 0 3) (instances 0 0, instances 0 1)) :
    Namespace.«input 1».Constraints (Namespace.«input 1».cells v nk ext int) instances := by
  constructor
  case «ZIP 2005 note hash» =>
    exact Namespace.«ZIP 2005 note hash #1».cells_constraints h.note.nib h.note.pack h.note.psiRed
        h.note.rcmRed
  case «canonical rho» =>
    exact Component.«utilities.reduction.require_base_words».of_constraints h.note.rhoWords
  case «legacy note commitment» =>
    exact Namespace.«legacy note commitment».cells_constraints h.note.nb h.note.np h.note.rb
        h.note.rp h.note.hQ h.note.hq
      h.note.hash h.note.cMul h.note.cAdd
  case «input key scope» => exact privateRegion_shape _
  case «select input ivk» =>
    refine muxRegion_shape ?_
    rcases h.mux with ⟨a, b, c⟩ | ⟨a, b, c⟩
    · exact Or.inl ⟨a, b, c⟩
    · exact Or.inr ⟨a, b, c⟩
  case «diversified base» => exact pointRegion2_nonidentity h.gd
  case «bind gd» =>
    exact Namespace.«bind gd».cells_constraints h.note.gdx h.note.gxb h.note.gxp h.note.gdy
        h.note.gyb h.note.gyp
  case «[ivk] gd» =>
    exact Component.«ecc.mul».cells_constraints h.mulGates h.mulCompact h.mulAlpha h.mulBase
      h.mulResult
  case «bind pkd» =>
    exact Namespace.«bind pkd».cells_constraints h.note.pkdx h.note.pxb h.note.pxp h.note.pkdy
        h.note.pyb h.note.pyp
  case «rho» => exact packRegion_shape h.rho
  case «psi» => exact packRegion_shape h.psi
  case «Orchard nullifier PRF» =>
    exact Namespace.«Orchard nullifier PRF».cells_constraints h.poseidon
  case «nullifier scalar» => exact addRegion_shape h.sum
  case «nullifier bits» =>
    exact Namespace.«nullifier bits».cells_constraints h.sWords h.sb h.sp
  case «nullifier fixed base» =>
    exact Component.«ecc.complete_curve.multiply #3».cells_constraints h.kMul
      (ite_eq_right (by decide))
  case «Orchard nullifier» => exact additionRegion_complete h.nfAdd
  case «recovery leaf» => exact leafRegion_leaf _ _
  case «recovery root» =>
    exact Namespace.«recovery root».cells_constraints h.root
      (congrArg Prod.fst h.anchor) (congrArg Prod.snd h.anchor)
  case «Orchard nullifier / sum x» => exact h.nfPub
  all_goals exact rfl

end Orchard.Circuit.IronwoodRecovery
