-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Pieces.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.MerklePath.Complete
public import Orchard.Proofs.Complete.InsecurePreNu6_2.NoteCommit.Old
public import Orchard.Proofs.Complete.InsecurePreNu6_2.NoteCommit.New
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Ivk.Commit
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Ivk.Mul
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.ValueCommit
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.Nullifier
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.SpendAuth
public import Orchard.Proofs.Complete.Gadgets.CircuitChecks
public import Orchard.Proofs.InsecurePreNu6_2.View
public import Orchard.Proofs.Hypotheses
public import Halo2.Gadgets.Ecc.WitnessPoint

/-!
# The parts of an assignment to the `InsecurePreNu6_2` circuit, from the Action statement

What the proof that the circuit is satisfiable is assembled from, for a primary and an
auxiliary input that satisfy the Action statement and `NoExceptionalCase`.

- `Root` holds the regions of the circuit that belong to no child namespace and that no
  part of it shares: a region that witnesses a point (`pointRegion`), the region of
  `constrain_equal`, which assigns no cell (`emptyRegion`), and the region of the gate
  `Orchard circuit checks` (`checksRegion`), each with its shape.
- `PublicRows pub instances` says that the instance cells hold the encoding of `pub`,
  one field per row. `instances pub` is the instance cells that do, and
  `PublicRows.encodes` is `View.Encodes` of them.
- `Pieces` gathers cells of the eight child namespaces of the circuit that satisfy
  their constraints, with what each holds (its interface, of the modules of this
  directory) over the inputs, and the three facts about the inputs that the regions of
  the circuit itself need: the nullifier, `rk = [alpha] 𝒢 + ak`, and the gate
  `Orchard circuit checks`. The cells of `[ivk] g_d_old` hold `pk_d_old` in the result.
- `pieces_of` gives such cells for every pair of inputs that satisfies the conditions of
  the Action statement other than diversified address integrity
  (`ExceptAddressIntegrity`) and `NoExceptionalCase`, given cells of `[ivk] g_d_old`
  with the result `pk_d_old`. `pieces_exist` gives them for every pair that satisfies
  the Action statement, with the cells of `ivkMul_complete`, which also hold the base
  in the first row of the incomplete additions.

Nothing here reads the structure `Action` of the transcription:
`Orchard/Proofs/Complete/InsecurePreNu6_2.lean` builds its cells from these parts.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Complete Orchard.Proofs.Gadgets

namespace Root

/-! ## The regions of the circuit itself -/

/-- A region that witnesses a point: its coordinates in advice columns 0 and 1. -/
def pointRegion (p : Fp × Fp) : Region Fp :=
  Region.ofColumns [Column.cells [p.1], Column.cells [p.2]] []

/-- The cells of a point, the identity included, make a region of the shape
`witness point`. -/
theorem pointRegion_point (P : Point) : Shape.«witness point» (pointRegion (coords P)) :=
  have h := WitnessPoint.complete ⟨P, rfl⟩
  ⟨⟨h.x_zero_or_on_curve, h.y_zero_or_on_curve⟩⟩

/-- The cells of a point other than the identity make a region of the shape
`witness non-identity point`. -/
theorem pointRegion_nonId {P : Point} (hP : P ≠ 0) :
    Shape.«witness non-identity point» (pointRegion (coords P)) :=
  ⟨⟨(WitnessPointNonId.complete ⟨P, hP, rfl⟩).on_curve⟩⟩

/-- The region of `constrain_equal`, which assigns no cell. -/
def emptyRegion : Region Fp :=
  Region.ofColumns [] []

/-- The region of `constrain_equal` has the shape `constrain equal`, which has no
gate. -/
theorem emptyRegion_shape : Shape.«constrain equal» emptyRegion :=
  ⟨⟩

/-- The region of the gate `Orchard circuit checks`: the eight cells of its row, in
advice columns 0 to 7. -/
def checksRegion (vOld vNew magnitude sign root anchor enableSpend enableOutput : Fp) :
    Region Fp :=
  Region.ofColumns
    [Column.cells [vOld], Column.cells [vNew], Column.cells [magnitude], Column.cells [sign],
      Column.cells [root], Column.cells [anchor], Column.cells [enableSpend],
      Column.cells [enableOutput]] []

/-- Cells that satisfy the gate `Orchard circuit checks` make a region of its shape. -/
theorem checksRegion_shape {vOld vNew magnitude sign root anchor enableSpend enableOutput : Fp}
    (h : CircuitChecks.Constraints vOld vNew magnitude sign root anchor enableSpend
      enableOutput) :
    Shape.«Orchard circuit checks»
      (checksRegion vOld vNew magnitude sign root anchor enableSpend enableOutput) :=
  ⟨⟨h.value, h.anchor, h.spend, h.output⟩⟩

end Root

/-! ## The instance cells -/

/-- The instance cells hold the encoding of a primary input: one field per row of the
instance column, in the order of `PrimaryInput.encoding`. -/
structure PublicRows (pub : PrimaryInput) (instances : ℕ → ℕ → Fp) : Prop where
  anchor : instances 0 0 = pub.rt
  cvNetX : instances 0 1 = (coords pub.cvNet).1
  cvNetY : instances 0 2 = (coords pub.cvNet).2
  nfOld : instances 0 3 = pub.nfOld
  rkX : instances 0 4 = (coords pub.rk).1
  rkY : instances 0 5 = (coords pub.rk).2
  cmx : instances 0 6 = pub.cmx
  enableSpend : instances 0 7 = bit pub.enableSpends
  enableOutput : instances 0 8 = bit pub.enableOutputs

/-- The instance cells of a primary input: its encoding in the rows of column 0, and
zero elsewhere. -/
def instances (pub : PrimaryInput) : ℕ → ℕ → Fp := fun column row =>
  if column = 0 then pub.encoding.getD row 0 else 0

/-- The instance cells of a primary input hold its encoding. -/
theorem publicRows (pub : PrimaryInput) : PublicRows pub (instances pub) where
  anchor := rfl
  cvNetX := rfl
  cvNetY := rfl
  nfOld := rfl
  rkX := rfl
  rkY := rfl
  cmx := rfl
  enableSpend := rfl
  enableOutput := rfl

/-- Instance cells that hold the encoding of a primary input are public inputs that
encode it, whatever the cells of the regions are. -/
theorem PublicRows.encodes {pub : PrimaryInput} {instances : ℕ → ℕ → Fp}
    (h : PublicRows pub instances) (c : Action.Cells Fp) : (view c instances).Encodes pub := by
  show pub.encoding =
    [instances 0 0, instances 0 1, instances 0 2, instances 0 3, instances 0 4, instances 0 5,
      instances 0 6, instances 0 7, instances 0 8]
  rw [h.anchor, h.cvNetX, h.cvNetY, h.nfOld, h.rkX, h.rkY, h.cmx, h.enableSpend, h.enableOutput]
  rfl

/-! ## The child namespaces -/

/-- Cells of the eight child namespaces of the circuit that satisfy their constraints
and hold a primary and an auxiliary input, with the root that the Merkle path computes,
`ivk`, and the new note's commitment. The last three fields are what the regions of the
circuit itself need of the inputs. -/
structure Pieces (params : Params) (pub : PrimaryInput) (aux : AuxiliaryInput)
    (instances : ℕ → ℕ → Fp) (root ivk : Fp) (cmNew : Point)
    (merklePath : Component.«sinsemilla.merkle.calculate_root».Cells Fp)
    (valueCommit : Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Cells Fp)
    (nullifier : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Cells Fp)
    (spendAuth : Component.«ecc.mul_fixed.full_width #1».Cells Fp)
    (commitIvk : Namespace.«CommitIvk».Cells Fp)
    (ivkMul : Component.«ecc.mul».Cells Fp)
    (noteCommitOld : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi)».Cells Fp)
    (noteCommitNew : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp) :
    Prop where
  /-- The Merkle path, from `cm_old` to the root. -/
  merklePathHolds : Component.«sinsemilla.merkle.calculate_root».Constraints merklePath
  merklePathCells : MerklePathInterface aux.path aux.pos (extract aux.cmOld) root merklePath
  /-- The value commitment. -/
  valueCommitHolds :
    Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Constraints valueCommit instances
  valueCommitCells : ValueCommitInterface params aux.vOld aux.vNew aux.rcv valueCommit
  /-- The nullifier. -/
  nullifierHolds :
    Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Constraints nullifier
      instances
  nullifierCells :
    NullifierInterface params aux.nk aux.rhoOld aux.psiOld aux.cmOld nullifier
  /-- `[alpha] SpendAuthG`. -/
  spendAuthHolds : Component.«ecc.mul_fixed.full_width #1».Constraints spendAuth
  spendAuthCells : SpendAuthInterface params aux.alpha spendAuth
  /-- `Commit^ivk`. -/
  commitIvkHolds : Namespace.«CommitIvk».Constraints commitIvk
  commitIvkCells : CommitIvkInterface (extract aux.ak) aux.nk aux.rivk ivk commitIvk
  /-- `[ivk] g_d_old`. -/
  ivkMulHolds : Component.«ecc.mul».Constraints ivkMul
  ivkMulCells : IvkMulInterface ivk aux.gdOld aux.pkdOld ivkMul
  /-- The old note's commitment. -/
  noteCommitOldHolds :
    Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi)».Constraints
      noteCommitOld
  noteCommitOldCells :
    NoteCommitOldInterface aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld aux.rcmOld
      aux.cmOld noteCommitOld
  /-- The new note's commitment, whose `ρ` is the nullifier of the old note. -/
  noteCommitNewHolds :
    Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Constraints
      noteCommitNew instances
  noteCommitNewCells :
    NoteCommitNewInterface aux.gdNew aux.pkdNew aux.vNew pub.nfOld aux.psiNew aux.rcmNew cmNew
      noteCommitNew
  /-- Nullifier integrity. -/
  nfOld : pub.nfOld = deriveNullifier params aux.nk aux.rhoOld aux.psiOld aux.cmOld
  /-- Spend authority, as the sum that the region `rk` computes. -/
  rk : (aux.alpha : ℕ) • params.spendAuthG + (aux.ak : Point) = pub.rk
  /-- The gate `Orchard circuit checks`, on the row of the two note values. -/
  checks :
    CircuitChecks.Constraints ((aux.vOld : ℕ) : Fp) ((aux.vNew : ℕ) : Fp)
      (MulFixedShort.magnitude aux.vOld aux.vNew : Fp) (MulFixedShort.sign aux.vOld aux.vNew)
      root pub.rt (bit pub.enableSpends) (bit pub.enableOutputs)

/-- For every primary and auxiliary input that satisfy the conditions of the Action
statement other than diversified address integrity and meet no exceptional case of
Sinsemilla, and instance cells that hold the encoding of the primary input, there are
cells of the eight child namespaces of the circuit that satisfy their constraints and
hold the inputs, given, for the `ivk` that `Commit^ivk` is, cells of `[ivk] g_d_old`
that satisfy their constraints with the result `pk_d_old`. The cells of
`[ivk] g_d_old` are those given, so they have the property `P` that those have. -/
theorem pieces_of (params : Params) (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {pub : PrimaryInput} {aux : AuxiliaryInput}
    (statement : ExceptAddressIntegrity params pub aux)
    (noExceptionalCase : NoExceptionalCase params pub aux)
    {P : Component.«ecc.mul».Cells Fp → Prop}
    (mul : ∀ ivk, commitIvk params aux.rivk (extract aux.ak) aux.nk = some ivk →
      ∃ n, Component.«ecc.mul».Constraints n ∧ IvkMulInterface ivk aux.gdOld aux.pkdOld n ∧ P n)
    {instances : ℕ → ℕ → Fp} (rows : PublicRows pub instances) :
    ∃ (root ivk : Fp) (cmNew : Point) (merklePath : _) (valueCommit : _) (nullifier : _)
      (spendAuth : _) (commitIvk : _) (ivkMul : _) (noteCommitOld : _) (noteCommitNew : _),
      Pieces params pub aux instances root ivk cmNew merklePath valueCommit nullifier spendAuth
        commitIvk ivkMul noteCommitOld noteCommitNew ∧ P ivkMul := by
  obtain ⟨root, pathDefined, hroot⟩ := noExceptionalCase.merklePath
  obtain ⟨merklePath, merklePathHolds, merklePathCells⟩ :=
    merklePath_complete consts.merkle pathDefined
  obtain ⟨valueCommit, valueCommitHolds, valueCommitCells⟩ :=
    valueCommit_complete consts.valueCommit order aux.vOld.isLt aux.vNew.isLt aux.rcv.isLt
      (instances := instances)
      ((Prod.ext rows.cvNetX rows.cvNetY).trans
        (congrArg coords statement.valueCommitmentIntegrity))
  obtain ⟨nullifier, nullifierHolds, nullifierCells⟩ :=
    nullifier_complete consts.nullifierK order aux.nk aux.rhoOld aux.psiOld aux.cmOld
      (instances := instances) (rows.nfOld.trans statement.nullifierIntegrity)
  obtain ⟨spendAuth, spendAuthHolds, spendAuthCells⟩ :=
    spendAuth_complete consts.spendAuthG order aux.alpha.isLt
  obtain ⟨ivk, hivk, commitIvk, commitIvkHolds, commitIvkCells⟩ :=
    commitIvk_complete_of_ne_none consts.commitIvk (order _) (extract aux.ak) aux.nk
      aux.rivk.isLt noExceptionalCase.commitIvk
  obtain ⟨ivkMul, ivkMulHolds, ivkMulCells, hP⟩ := mul ivk hivk
  have hOld :
      noteCommit params aux.rcmOld aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld
        = some aux.cmOld := by
    rcases List.mem_cons.1 statement.oldNoteCommitmentIntegrity with h | h
    · exact h
    · exact absurd (List.mem_singleton.1 h) noExceptionalCase.oldNoteCommit
  obtain ⟨noteCommitOld, noteCommitOldHolds, noteCommitOldCells⟩ :=
    noteCommitOld_complete params consts.noteCommit (order _) aux.gdOld aux.pkdOld
      aux.vOld.isLt aux.rhoOld aux.psiOld aux.rcmOld.isLt hOld
  have hNew :
      (noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew pub.nfOld aux.psiNew).map
        extract = some (instances 0 6) := by
    rw [rows.cmx]
    rcases List.mem_cons.1 statement.newNoteCommitmentIntegrity with h | h
    · exact h
    · exact absurd (Option.map_eq_none_iff.1 (List.mem_singleton.1 h))
        noExceptionalCase.newNoteCommit
  obtain ⟨cmNew, -, noteCommitNew, noteCommitNewHolds, noteCommitNewCells⟩ :=
    noteCommitNew_complete_of_cmx params consts.noteCommit (order _) aux.gdNew aux.pkdNew
      aux.vNew.isLt pub.nfOld aux.psiNew aux.rcmNew.isLt instances hNew
  exact ⟨root, ivk, cmNew, merklePath, valueCommit, nullifier, spendAuth, commitIvk, ivkMul,
    noteCommitOld, noteCommitNew,
    { merklePathHolds := merklePathHolds
      merklePathCells := merklePathCells
      valueCommitHolds := valueCommitHolds
      valueCommitCells := valueCommitCells
      nullifierHolds := nullifierHolds
      nullifierCells := nullifierCells
      spendAuthHolds := spendAuthHolds
      spendAuthCells := spendAuthCells
      commitIvkHolds := commitIvkHolds
      commitIvkCells := commitIvkCells
      ivkMulHolds := ivkMulHolds
      ivkMulCells := ivkMulCells
      noteCommitOldHolds := noteCommitOldHolds
      noteCommitOldCells := noteCommitOldCells
      noteCommitNewHolds := noteCommitNewHolds
      noteCommitNewCells := noteCommitNewCells
      nfOld := statement.nullifierIntegrity
      rk := statement.spendAuthority.symm
      checks :=
        CircuitChecks.complete aux.vOld aux.vNew (hroot.imp_left Fin.val_eq_zero_iff.2)
          (statement.enableSpend.imp_left Fin.val_eq_zero_iff.2)
          (statement.enableOutput.imp_left Fin.val_eq_zero_iff.2) }, hP⟩

/-- For every primary and auxiliary input that satisfy the Action statement and meet no
exceptional case of Sinsemilla, and instance cells that hold the encoding of the primary
input, there are cells of the eight child namespaces of the circuit that satisfy their
constraints and hold the inputs, with the base in the first row of the incomplete
additions of `[ivk] g_d_old`. -/
theorem pieces_exist (params : Params) (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {pub : PrimaryInput} {aux : AuxiliaryInput}
    (statement : ActionStatement params pub aux)
    (noExceptionalCase : NoExceptionalCase params pub aux)
    {instances : ℕ → ℕ → Fp} (rows : PublicRows pub instances) :
    ∃ (root ivk : Fp) (cmNew : Point) (merklePath : _) (valueCommit : _) (nullifier : _)
      (spendAuth : _) (commitIvk : _) (ivkMul : _) (noteCommitOld : _) (noteCommitNew : _),
      Pieces params pub aux instances root ivk cmNew merklePath valueCommit nullifier spendAuth
        commitIvk ivkMul noteCommitOld noteCommitNew ∧ IvkMulAnchored aux.gdOld ivkMul :=
  pieces_of params consts order statement.exceptAddressIntegrity noExceptionalCase
    (fun ivk hivk => by
      obtain ⟨n, holds, cells, anchored⟩ := ivkMul_complete ivk aux.gdOld.2 (order _)
      rw [← statement.diversifiedAddressIntegrity ivk hivk] at cells
      exact ⟨n, holds, cells, anchored⟩)
    rows

end Orchard.Circuit.InsecurePreNu6_2
