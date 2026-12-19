module

public import Orchard.Proofs.Complete.PostNu6_3.Pieces
public import Orchard.Proofs.PostNu6_3.Cells

/-!
# The circuit from NU6.3 is satisfiable

The completeness proof of the circuit: for every primary and auxiliary input that
satisfy the Action statement from NU6.3 and meet no exceptional case of Sinsemilla
(`NoExceptionalCase`), an assignment satisfies the circuit, with public inputs that
encode the primary input and witnesses that hold the auxiliary input.

- `crossAddressRegion` is the region `post-NU 6.3 cross-address checks`: four rows of
  the gate `Orchard circuit checks`, one for each coordinate of `g_d` and `pk_d`, with
  the encoding of `disableCrossAddress` in the place of `v_old`.
  `crossAddressRegion_shape` proves its shape from the cross-address restriction of
  the statement.
- `instancesNu6_3 pub` is the instance cells that hold the encoding of a primary input
  from NU6.3.

- `cells` is the assignment: the cells of the eight child namespaces, which
  `pieces_exist` of `Orchard/Proofs/Complete/PostNu6_3/Pieces.lean` gives for the
  primary input without the flag, and the regions of the circuit itself, which hold
  the inputs.
- `action` proves the circuit of it. Each equality of the circuit between cells of two
  regions, or between a cell and an instance cell, holds because both sides are the
  same value of the inputs, as the interfaces of the two namespaces state.
- `decodes` proves that its witnesses hold the auxiliary input.
- `complete` is the statement. `action_complete` of
  `Orchard/Proofs/PostNu6_3.lean` is this theorem.
-/

@[expose] public section

namespace Orchard.Circuit.PostNu6_3
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Complete Orchard.Proofs.Gadgets

/-! ## The cross-address checks -/

/-- The region `post-NU 6.3 cross-address checks`, for the encoding `flag` of
`disableCrossAddress` and the cells of the old and the new `g_d` and `pk_d`: one row
of the gate `Orchard circuit checks` for each of the four coordinates, with the flag in
the cells of `v_old`, of the magnitude, and of the two padding columns, zero in the
cell of `v_new`, one in the cells of the sign and of the two enable flags, and the old
and the new coordinate in the cells of the root and the anchor. -/
def crossAddressRegion (flag : Fp) (gdOld gdNew pkdOld pkdNew : Fp × Fp) : Region Fp :=
  Region.ofColumns
    [Column.cells [flag, flag, flag, flag], Column.cells [0, 0, 0, 0],
      Column.cells [flag, flag, flag, flag], Column.cells [1, 1, 1, 1],
      Column.cells [gdOld.1, gdOld.2, pkdOld.1, pkdOld.2],
      Column.cells [gdNew.1, gdNew.2, pkdNew.1, pkdNew.2],
      Column.cells [1, 1, 1, 1], Column.cells [1, 1, 1, 1],
      Column.cells [flag, flag, flag, flag], Column.cells [flag, flag, flag, flag]] []

/-- A row of the gate `Orchard circuit checks` whose cells satisfy it. -/
theorem checksGate {r : Region Fp} {o : ℤ}
    (h : CircuitChecks.Constraints (r.advice 0 o) (r.advice 1 o) (r.advice 2 o) (r.advice 3 o)
      (r.advice 4 o) (r.advice 5 o) (r.advice 6 o) (r.advice 7 o)) :
    Gate.«Orchard circuit checks» r o :=
  ⟨h.value, h.anchor, h.spend, h.output⟩

/-- The region of the cross-address checks has its shape when the flag is not set or
the old and the new address are equal, which is the cross-address restriction of the
statement. -/
theorem crossAddressRegion_shape {flag : Bool} {gdOld gdNew pkdOld pkdNew : Point}
    (h : flag = false ∨ (gdOld = gdNew ∧ pkdOld = pkdNew)) :
    Shape.«post-NU 6.3 cross-address checks»
      (crossAddressRegion (bit flag) (coords gdOld) (coords gdNew) (coords pkdOld)
        (coords pkdNew)) where
  «zero» := Nat.cast_zero.symm
  «positive sign» := Nat.cast_one.symm
  «one (neutralize enable_spend check)» := Nat.cast_one.symm
  «one (neutralize enable_output check)» := Nat.cast_one.symm
  «zero #1» := Nat.cast_zero.symm
  «positive sign #1» := Nat.cast_one.symm
  «one (neutralize enable_spend check) #1» := Nat.cast_one.symm
  «one (neutralize enable_output check) #1» := Nat.cast_one.symm
  «zero #2» := Nat.cast_zero.symm
  «positive sign #2» := Nat.cast_one.symm
  «one (neutralize enable_spend check) #2» := Nat.cast_one.symm
  «one (neutralize enable_output check) #2» := Nat.cast_one.symm
  «zero #3» := Nat.cast_zero.symm
  «positive sign #3» := Nat.cast_one.symm
  «one (neutralize enable_spend check) #3» := Nat.cast_one.symm
  «one (neutralize enable_output check) #3» := Nat.cast_one.symm
  «disableCrossAddress magnitude» := rfl
  «disableCrossAddress padding» := rfl
  «disableCrossAddress padding #1» := rfl
  «disableCrossAddress magnitude #1» := rfl
  «disableCrossAddress padding #2» := rfl
  «disableCrossAddress padding #3» := rfl
  «disableCrossAddress magnitude #2» := rfl
  «disableCrossAddress padding #4» := rfl
  «disableCrossAddress padding #5» := rfl
  «disableCrossAddress magnitude #3» := rfl
  «disableCrossAddress padding #6» := rfl
  «disableCrossAddress padding #7» := rfl
  «Orchard circuit checks @ 0» :=
    checksGate (CircuitChecks.crossAddress_complete flag
      (h.imp_right fun e => congrArg (fun P => (coords P).1) e.1))
  «Orchard circuit checks @ 1» :=
    checksGate (CircuitChecks.crossAddress_complete flag
      (h.imp_right fun e => congrArg (fun P => (coords P).2) e.1))
  «Orchard circuit checks @ 2» :=
    checksGate (CircuitChecks.crossAddress_complete flag
      (h.imp_right fun e => congrArg (fun P => (coords P).1) e.2))
  «Orchard circuit checks @ 3» :=
    checksGate (CircuitChecks.crossAddress_complete flag
      (h.imp_right fun e => congrArg (fun P => (coords P).2) e.2))

/-! ## The instance cells -/

/-- The instance cells of a primary input from NU6.3: its encoding in the rows of
column 0, and zero elsewhere. -/
def instancesNu6_3 (pub : PrimaryInputNu6_3) : ℕ → ℕ → Fp := fun column row =>
  if column = 0 then pub.encoding.getD row 0 else 0

/-- The first nine instance cells of a primary input from NU6.3 hold the encoding of
the primary input without the flag. -/
theorem publicRowsNu6_3 (pub : PrimaryInputNu6_3) :
    PublicRows pub.toPrimaryInput (instancesNu6_3 pub) where
  anchor := rfl
  cvNetX := rfl
  cvNetY := rfl
  nfOld := rfl
  rkX := rfl
  rkY := rfl
  cmx := rfl
  enableSpend := rfl
  enableOutput := rfl

/-- The instance cells of a primary input from NU6.3 are public inputs that encode it,
whatever the cells of the regions are. -/
theorem encodesNu6_3 (pub : PrimaryInputNu6_3) (c : Action.Cells Fp) :
    (view c (instancesNu6_3 pub)).EncodesNu6_3 pub
      (Action.publicInputs (instancesNu6_3 pub)).«disable_cross_address» :=
  rfl

/-! ## The assignment -/

section Assignment
variable (params : Params) (pub : PrimaryInputNu6_3) (aux : AuxiliaryInput) (root : Fp)
  (merklePath : Component.«sinsemilla.merkle.calculate_root».Cells Fp)
  (valueCommit : Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Cells Fp)
  (nullifier : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Cells Fp)
  (spendAuth : Component.«ecc.mul_fixed.full_width #1».Cells Fp)
  (commitIvk : Namespace.«CommitIvk».Cells Fp)
  (ivkMul : Component.«ecc.mul».Cells Fp)
  (noteCommitOld : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi)».Cells Fp)
  (noteCommitNew : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp)

/-- The cells of the circuit for a primary and an auxiliary input: each region of the
circuit itself holds the inputs that the circuit loads into it, the region `rk` adds
`[alpha] 𝒢` and `ak`, the region `Orchard circuit checks` holds the row of the two
note values with the root that the Merkle path computes, and the child namespaces are
the given cells. From NU6.3, the region of the cross-address checks holds the flag and
the coordinates of the two addresses. -/
def cells : Action.Cells Fp where
  «witness psi_old» := Regions.cellRegion 0 aux.psiOld
  «witness rho_old» := Regions.cellRegion 0 aux.rhoOld
  «cm_old» := Root.pointRegion (coords aux.cmOld)
  «gd_old» := Root.pointRegion (coords aux.gdOld)
  «witness ak_P» := Root.pointRegion (coords aux.ak)
  «witness nk» := Regions.cellRegion 0 aux.nk
  «witness v_old» := Regions.cellRegion 0 ((aux.vOld : ℕ) : Fp)
  «witness v_new» := Regions.cellRegion 0 ((aux.vNew : ℕ) : Fp)
  «Merkle path» := merklePath
  «v_net magnitude» := Regions.cellRegion 9 (MulFixedShort.magnitude aux.vOld aux.vNew : Fp)
  «v_net sign» := Regions.cellRegion 9 (MulFixedShort.sign aux.vOld aux.vNew)
  «cv_net = ValueCommit^Orchard_rcv(v_net)» := valueCommit
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)» := nullifier
  «[alpha] SpendAuthG» := spendAuth
  «rk» := Regions.addPointsRegion ((aux.alpha : ℕ) • params.spendAuthG) aux.ak (coords pub.rk)
  «CommitIvk» := commitIvk
  «[ivk] g_d_old» := ivkMul
  «witness pk_d_old» := Root.pointRegion (coords aux.pkdOld)
  «pk_d_old equality» := Root.emptyRegion
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0» := noteCommitOld
  «cm_old equality» := Root.emptyRegion
  «witness g_d_new_star» := Root.pointRegion (coords aux.gdNew)
  «witness pk_d_new» := Root.pointRegion (coords aux.pkdNew)
  «witness psi_new» := Regions.cellRegion 0 aux.psiNew
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1» := noteCommitNew
  «Orchard circuit checks» :=
    Root.checksRegion ((aux.vOld : ℕ) : Fp) ((aux.vNew : ℕ) : Fp)
      (MulFixedShort.magnitude aux.vOld aux.vNew : Fp) (MulFixedShort.sign aux.vOld aux.vNew)
      root pub.rt (bit pub.enableSpends) (bit pub.enableOutputs)
  «post-NU 6.3 cross-address checks» :=
    crossAddressRegion (bit pub.disableCrossAddress) (coords aux.gdOld) (coords aux.gdNew)
      (coords aux.pkdOld) (coords aux.pkdNew)

variable {params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
  noteCommitOld noteCommitNew} {instances : ℕ → ℕ → Fp} {ivk : Fp} {cmNew : Point}

/-- The cells satisfy the circuit, when the child namespaces are `Pieces`, the first row
of the incomplete additions of `[ivk] g_d_old` holds `g_d_old`, the instance cells hold
the encoding of the primary input, and the cross-address restriction holds. -/
theorem action
    (h : Pieces params pub.toPrimaryInput aux instances root ivk cmNew merklePath valueCommit
      nullifier spendAuth commitIvk ivkMul noteCommitOld noteCommitNew)
    (anchoredMul : IvkMulAnchored aux.gdOld ivkMul)
    (rows : PublicRows pub.toPrimaryInput instances)
    (flagRow : instances 0 9 = bit pub.disableCrossAddress)
    (crossAddress :
      pub.disableCrossAddress = false ∨ (aux.gdOld = aux.gdNew ∧ aux.pkdOld = aux.pkdNew)) :
    Action
      (cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
        noteCommitOld noteCommitNew) instances where
  «witness psi_old» := ⟨⟩
  «witness rho_old» := ⟨⟩
  «cm_old» := Root.pointRegion_point _
  «gd_old» := Root.pointRegion_nonId aux.gdOld.2
  «witness ak_P» := Root.pointRegion_nonId aux.ak.2
  «witness nk» := ⟨⟩
  «witness v_old» := ⟨⟩
  «witness v_new» := ⟨⟩
  «Merkle path» := h.merklePathHolds
  «v_net magnitude» := ⟨⟩
  «v_net sign» := ⟨⟩
  «cv_net = ValueCommit^Orchard_rcv(v_net)» := h.valueCommitHolds
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)» := h.nullifierHolds
  «[alpha] SpendAuthG» := h.spendAuthHolds
  «rk» := Regions.addPointsRegion_shape h.rk
  «CommitIvk» := h.commitIvkHolds
  «[ivk] g_d_old» := h.ivkMulHolds
  «witness pk_d_old» := Root.pointRegion_nonId aux.pkdOld.2
  «pk_d_old equality» := Root.emptyRegion_shape
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0» := h.noteCommitOldHolds
  «cm_old equality» := Root.emptyRegion_shape
  «witness g_d_new_star» := Root.pointRegion_nonId aux.gdNew.2
  «witness pk_d_new» := Root.pointRegion_nonId aux.pkdNew.2
  «witness psi_new» := ⟨⟩
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1» := h.noteCommitNewHolds
  «Orchard circuit checks» := Root.checksRegion_shape h.checks
  «post-NU 6.3 cross-address checks» :=
    crossAddressRegion_shape
      (crossAddress.imp_right fun e => ⟨congrArg Subtype.val e.1, congrArg Subtype.val e.2⟩)
  «Merkle path / node position #0 / copy a» := h.merklePathCells.leaf
  «cv_net = ValueCommit^Orchard_rcv(v_net) / [v] ValueCommitV / Short fixed-base mul (incomplete addition) / copy z_0 = alpha» := h.valueCommitCells.magnitude
  «cv_net = ValueCommit^Orchard_rcv(v_net) / [v] ValueCommitV / Short fixed-base mul (most significant word) / sign» := h.valueCommitCells.sign
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load input_0» := h.nullifierCells.hashNk
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load input_1» := h.nullifierCells.hashRho
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / scalar = poseidon_hash(nk, rho) + psi / copy b» := h.nullifierCells.addPsi
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / nf / x_p» := congrArg Prod.fst h.nullifierCells.addCm
  «nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / nf / y_p» := congrArg Prod.snd h.nullifierCells.addCm
  «rk / x_p» := (congrArg Prod.fst h.spendAuthCells.result).symm
  «rk / y_p» := (congrArg Prod.snd h.spendAuthCells.result).symm
  «rk / x_q» := rfl
  «rk / y_q» := rfl
  «CommitIvk / Assign cells used in canonicity gate / ak» := h.commitIvkCells.ak
  «CommitIvk / Assign cells used in canonicity gate / nk» := h.commitIvkCells.nk
  «[ivk] g_d_old / variable-base scalar mul / x_p» := h.ivkMulCells.«x_p»
  «[ivk] g_d_old / variable-base scalar mul / y_p» := h.ivkMulCells.«y_p»
  «[ivk] g_d_old / variable-base scalar mul / x_q» := h.ivkMulCells.«x_q»
  «[ivk] g_d_old / variable-base scalar mul / y_q» := h.ivkMulCells.«y_q»
  «[ivk] g_d_old / variable-base scalar mul / x_p #1» := anchoredMul.«x_p #1»
  «[ivk] g_d_old / variable-base scalar mul / y_p #1» := anchoredMul.«y_p #1»
  «[ivk] g_d_old / variable-base scalar mul / Copy `base.y`» := h.ivkMulCells.«Copy `base.y`»
  «[ivk] g_d_old / variable-base scalar mul / x_p #127» := h.ivkMulCells.«x_p #127»
  «[ivk] g_d_old / variable-base scalar mul / Copy `base.y` #1» := h.ivkMulCells.«Copy `base.y` #1»
  «[ivk] g_d_old / variable-base scalar mul / x_p #129» := h.ivkMulCells.«x_p #129»
  «[ivk] g_d_old / variable-base scalar mul / Copy `base.y` #2» := h.ivkMulCells.«Copy `base.y` #2»
  «[ivk] g_d_old / variable-base scalar mul / x_p #131» := h.ivkMulCells.«x_p #131»
  «[ivk] g_d_old / variable-base scalar mul / copy base_x» := h.ivkMulCells.«copy base_x»
  «[ivk] g_d_old / variable-base scalar mul / copy base_y» := h.ivkMulCells.«copy base_y»
  «[ivk] g_d_old / overflow check / overflow check / copy original alpha» := h.ivkMulCells.«copy original alpha».trans h.commitIvkCells.ivk.symm
  «witness pk_d_old / x» := h.ivkMulCells.«x_r #7».symm
  «witness pk_d_old / y» := h.ivkMulCells.«y_r #7».symm
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / y(g_d) decomposition / y canonicity / copy y» := h.noteCommitOldCells.gd_y
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / y(pk_d) decomposition / y canonicity / copy y» := h.noteCommitOldCells.pkd_y
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / NoteCommit input g_d / gd_x» := h.noteCommitOldCells.gd_x
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / NoteCommit input pk_d / pkd_x» := h.noteCommitOldCells.pkd_x
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / NoteCommit input value / value» := h.noteCommitOldCells.value
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / NoteCommit input rho / rho» := h.noteCommitOldCells.rho
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / NoteCommit input psi / psi» := h.noteCommitOldCells.psi
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / Process NoteCommit inputs / M + [r] R / x_r» := h.noteCommitOldCells.cm_x
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / Process NoteCommit inputs / M + [r] R / y_r» := h.noteCommitOldCells.cm_y
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / y(g_d) decomposition / y canonicity / copy y» := h.noteCommitNewCells.gd_y
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / y(pk_d) decomposition / y canonicity / copy y» := h.noteCommitNewCells.pkd_y
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input g_d / gd_x» := h.noteCommitNewCells.gd_x
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input pk_d / pkd_x» := h.noteCommitNewCells.pkd_x
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input value / value» := h.noteCommitNewCells.value
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input rho / rho» := h.noteCommitNewCells.rho.trans (h.nfOld.trans h.nullifierCells.nfX.symm)
  «g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input psi / psi» := h.noteCommitNewCells.psi
  «Orchard circuit checks / pub input anchor» := rows.anchor.symm
  «Orchard circuit checks / enable spend» := rows.enableSpend.symm
  «Orchard circuit checks / enable output» := rows.enableOutput.symm
  «Orchard circuit checks / v_old» := rfl
  «Orchard circuit checks / v_new» := rfl
  «Orchard circuit checks / v_net magnitude» := rfl
  «Orchard circuit checks / v_net sign» := rfl
  «Orchard circuit checks / calculated root» := h.merklePathCells.root.symm
  «post-NU 6.3 cross-address checks / disableCrossAddress» := flagRow.symm
  «post-NU 6.3 cross-address checks / disableCrossAddress #1» := flagRow.symm
  «post-NU 6.3 cross-address checks / disableCrossAddress #2» := flagRow.symm
  «post-NU 6.3 cross-address checks / disableCrossAddress #3» := flagRow.symm
  «post-NU 6.3 cross-address checks / old g_d x» := rfl
  «post-NU 6.3 cross-address checks / new g_d x» := rfl
  «post-NU 6.3 cross-address checks / old g_d y» := rfl
  «post-NU 6.3 cross-address checks / new g_d y» := rfl
  «post-NU 6.3 cross-address checks / old pk_d x» := rfl
  «post-NU 6.3 cross-address checks / new pk_d x» := rfl
  «post-NU 6.3 cross-address checks / old pk_d y» := rfl
  «post-NU 6.3 cross-address checks / new pk_d y» := rfl
  «rk / x_r» := rows.rkX.symm
  «rk / y_r» := rows.rkY.symm
  «lookup0 disabled» := Lookup.lookup0.disabled_holds
  «lookup1 disabled» := Lookup.lookup1.disabled_holds
  «lookup2 disabled» := Lookup.lookup2.disabled_holds

/-- The witnesses of the cells hold the auxiliary input, when the child namespaces are
`Pieces`. -/
theorem decodes
    (h : Pieces params pub.toPrimaryInput aux instances root ivk cmNew merklePath valueCommit nullifier
      spendAuth commitIvk ivkMul noteCommitOld noteCommitNew) :
    (view
      (cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
        noteCommitOld noteCommitNew) instances).Decodes aux where
  path := h.merklePathCells.view_path
  pos := h.merklePathCells.view_pos
  gdOld := rfl
  pkdOld := rfl
  vOld := rfl
  rhoOld := rfl
  psiOld := rfl
  rcmOld := fun i => (cell_rcmOld _ _ i).trans (h.noteCommitOldCells.rcm i i.isLt)
  cmOld := rfl
  alpha := fun i => (cell_alpha _ _ i).trans (h.spendAuthCells.windows i i.isLt)
  ak := rfl
  nk := rfl
  rivk := fun i => (cell_rivk _ _ i).trans (h.commitIvkCells.rivk i i.isLt)
  gdNew := rfl
  pkdNew := rfl
  vNew := rfl
  psiNew := rfl
  rcmNew := fun i => (cell_rcmNew _ _ i).trans (h.noteCommitNewCells.rcm i i.isLt)
  rcv := fun i => (cell_rcv _ _ i).trans (h.valueCommitCells.windows i i.isLt)

end Assignment

/-- The circuit is satisfiable for every primary and auxiliary input that satisfy the
Action statement from NU6.3 and meet no exceptional case of Sinsemilla: an assignment
satisfies it, with public inputs that encode the primary input and witnesses that hold
the auxiliary input. -/
theorem complete (params : Params) (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) (pub : PrimaryInputNu6_3) (aux : AuxiliaryInput)
    (statement : ActionStatementNu6_3 params pub aux)
    (noExceptionalCase : NoExceptionalCase params pub.toPrimaryInput aux) :
    ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
      Action c instances ∧
        (view c instances).EncodesNu6_3 pub
          (Action.publicInputs instances).«disable_cross_address» ∧
        (view c instances).Decodes aux := by
  obtain ⟨root, ivk, cmNew, merklePath, valueCommit, nullifier, spendAuth, commitIvk, ivkMul,
      noteCommitOld, noteCommitNew, h, anchoredMul⟩ :=
    pieces_exist params consts order statement.toActionStatement noExceptionalCase
      (publicRowsNu6_3 pub)
  exact ⟨cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
      noteCommitOld noteCommitNew, instancesNu6_3 pub,
    action h anchoredMul (publicRowsNu6_3 pub) rfl statement.crossAddressRestriction,
    encodesNu6_3 pub _, decodes h⟩

end Orchard.Circuit.PostNu6_3
