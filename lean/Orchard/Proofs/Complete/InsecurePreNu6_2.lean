module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Pieces
public import Orchard.Proofs.InsecurePreNu6_2.Cells
public import Halo2.Gadgets.Ecc.Mul.InsecureUnanchored

/-!
# The circuit before NU6.2 is satisfiable

The completeness proof of the circuit: for every primary and auxiliary input that
satisfy the Action statement and meet no exceptional case of Sinsemilla
(`NoExceptionalCase`), an assignment satisfies the circuit, with public inputs that
encode the primary input and witnesses that hold the auxiliary input. The assignment
also satisfies the constraint that the circuit lacks: the base of the incomplete-addition
rows of `[ivk] g_d_old` is `g_d_old`.

- `cells` is the assignment: the cells of the eight child namespaces, which
  `pieces_exist` of `Orchard/Proofs/Complete/InsecurePreNu6_2/Pieces.lean` gives, and the
  regions of the circuit itself, which hold the inputs.
- `action` proves the circuit of it. Each equality of the circuit between cells of two
  regions, or between a cell and an instance cell, holds because both sides are the
  same value of the inputs, as the interfaces of the two namespaces state.
- `decodes` proves that its witnesses hold the auxiliary input, and `anchored` that it
  satisfies the constraint that the circuit lacks.
- `complete` is the statement. `action_complete` of
  `Orchard/Proofs/InsecurePreNu6_2.lean` is this theorem.

The circuit does not copy `g_d_old` into the first row of the incomplete additions of
`[ivk] g_d_old`, and it is satisfiable without it. `ivkMul_insecureUnanchored` gives
cells of `[ivk] g_d_old` with `-g_d_old` in those rows and the base in every other
group of base cells, whose result is `[flipped k + 2^254] g_d_old` for
`k = ivk + t_q` (`Halo2.Gadgets.Ecc.Mul.InsecureUnanchored.complete`).
`complete_insecureUnanchored` is the statement for inputs whose `pk_d_old` is that
point: an assignment satisfies the circuit when they meet the conditions of the Action
statement other than diversified address integrity (`ExceptAddressIntegrity`) and no
exceptional case of Sinsemilla.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Complete Orchard.Proofs.Gadgets

section Assignment
variable (params : Params) (pub : PrimaryInput) (aux : AuxiliaryInput) (root : Fp)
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
the given cells. -/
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

variable {params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
  noteCommitOld noteCommitNew} {instances : ℕ → ℕ → Fp} {ivk : Fp} {cmNew : Point}

/-- The cells satisfy the circuit, when the child namespaces are `Pieces` and the
instance cells hold the encoding of the primary input. -/
theorem action
    (h : Pieces params pub aux instances root ivk cmNew merklePath valueCommit nullifier
      spendAuth commitIvk ivkMul noteCommitOld noteCommitNew)
    (rows : PublicRows pub instances) :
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
  «rk / x_r» := rows.rkX.symm
  «rk / y_r» := rows.rkY.symm
  «lookup0 disabled» := Lookup.lookup0.disabled_holds
  «lookup1 disabled» := Lookup.lookup1.disabled_holds
  «lookup2 disabled» := Lookup.lookup2.disabled_holds

/-- The witnesses of the cells hold the auxiliary input, when the child namespaces are
`Pieces`. -/
theorem decodes
    (h : Pieces params pub aux instances root ivk cmNew merklePath valueCommit nullifier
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

/-- The cells satisfy the constraint that the circuit lacks: the base of the
incomplete-addition rows of `[ivk] g_d_old` is `g_d_old`, when the first of those rows
holds it, as it does in an assignment that computes the multiplication. -/
theorem anchored (anchoredMul : IvkMulAnchored aux.gdOld ivkMul) :
    (view
      (cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
        noteCommitOld noteCommitNew) instances).mulBase =
      (view
        (cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
          noteCommitOld noteCommitNew) instances).witness.gdOld :=
  Prod.ext anchoredMul.«x_p #1» anchoredMul.«y_p #1»

end Assignment

/-- The circuit is satisfiable for every primary and auxiliary input that satisfy the
Action statement and meet no exceptional case of Sinsemilla: an assignment satisfies
it and the constraint that it lacks, with public inputs that encode the primary input
and witnesses that hold the auxiliary input. -/
theorem complete (params : Params) (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) (pub : PrimaryInput) (aux : AuxiliaryInput)
    (statement : ActionStatement params pub aux)
    (noExceptionalCase : NoExceptionalCase params pub aux) :
    ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
      Action c instances ∧ (view c instances).mulBase = (view c instances).witness.gdOld ∧
        (view c instances).Encodes pub ∧ (view c instances).Decodes aux := by
  obtain ⟨root, ivk, cmNew, merklePath, valueCommit, nullifier, spendAuth, commitIvk, ivkMul,
      noteCommitOld, noteCommitNew, h, anchoredMul⟩ :=
    pieces_exist params consts order statement noExceptionalCase (publicRows pub)
  exact ⟨cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
      noteCommitOld noteCommitNew, instances pub, action h (publicRows pub), anchored anchoredMul,
    (publicRows pub).encodes _, decodes h⟩

/-! ## The circuit without the constraint it lacks -/

open Halo2.Gadgets.Ecc.Mul (scalar) in
open Halo2.Gadgets.Ecc.Mul.InsecureUnanchored (flipped) in
/-- The component `[ivk] g_d_old` is satisfiable for every scalar `ivk` and every base
`gd` other than the identity that `q` annihilates, with `-gd` in the first row of the
incomplete additions and the result `[flipped k + 2^254] gd` for `k = ivk + t_q`. -/
theorem ivkMul_insecureUnanchored (ivk : Fp) {gd : Point} (hgd : gd ≠ 0) (order : q • gd = 0) :
    ∃ n : Component.«ecc.mul».Cells Fp, Component.«ecc.mul».Constraints n ∧
      IvkMulInterface ivk gd ((flipped (scalar ivk) + 2 ^ 254) • gd) n ∧
      IvkMulAnchored (-gd) n := by
  obtain ⟨c, hα, hb, hr, hg⟩ :=
    Mul.InsecureUnanchored.complete rangeWords_fullRangeTable ivk hgd order
  obtain ⟨w, hw⟩ := Mul.mulAdds_exists hg
  have base := congrArg Mul.BaseCells.doubleP hb
  have baseQ := congrArg Mul.BaseCells.doubleQ hb
  have baseI := congrArg Mul.BaseCells.incomplete hb
  have base1 := congrArg Mul.BaseCells.complete1 hb
  have base2 := congrArg Mul.BaseCells.complete2 hb
  have base3 := congrArg Mul.BaseCells.complete3 hb
  have baseL := congrArg Mul.BaseCells.lsb hb
  exact ⟨Ivk.mulAssignedCells c w, Ivk.mulAssigned_constraints hg hw,
    { «copy original alpha» := hα
      «x_p» := congrArg Prod.fst base
      «y_p» := congrArg Prod.snd base
      «x_q» := congrArg Prod.fst baseQ
      «y_q» := congrArg Prod.snd baseQ
      «Copy `base.y`» := congrArg Prod.snd base1
      «x_p #127» := congrArg Prod.fst base1
      «Copy `base.y` #1» := congrArg Prod.snd base2
      «x_p #129» := congrArg Prod.fst base2
      «Copy `base.y` #2» := congrArg Prod.snd base3
      «x_p #131» := congrArg Prod.fst base3
      «copy base_x» := congrArg Prod.fst baseL
      «copy base_y» := congrArg Prod.snd baseL
      «x_r #7» := congrArg Prod.fst hr
      «y_r #7» := congrArg Prod.snd hr },
    ⟨congrArg Prod.fst baseI, congrArg Prod.snd baseI⟩⟩

open Halo2.Gadgets.Ecc.Mul (scalar) in
open Halo2.Gadgets.Ecc.Mul.InsecureUnanchored (flipped) in
/-- The circuit is satisfiable for every primary and auxiliary input that meet the
conditions of the Action statement other than diversified address integrity and no
exceptional case of Sinsemilla, and whose `pk_d_old` is `[flipped k + 2^254] g_d_old`
for `k = ivk + t_q` and the `ivk` that `Commit^ivk` is: an assignment satisfies it, with
public inputs that encode the primary input and witnesses that hold the auxiliary
input. -/
theorem complete_insecureUnanchored (params : Params) (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) (pub : PrimaryInput) (aux : AuxiliaryInput)
    (statement : ExceptAddressIntegrity params pub aux)
    (noExceptionalCase : NoExceptionalCase params pub aux) {ivk : Fp}
    (hivk : commitIvk params aux.rivk (extract aux.ak) aux.nk = some ivk)
    (hpkd : (aux.pkdOld : Point) = (flipped (scalar ivk) + 2 ^ 254) • (aux.gdOld : Point)) :
    ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
      Action c instances ∧ (view c instances).Encodes pub ∧ (view c instances).Decodes aux := by
  obtain ⟨root, ivk', cmNew, merklePath, valueCommit, nullifier, spendAuth, commitIvk, ivkMul,
      noteCommitOld, noteCommitNew, h, -⟩ :=
    pieces_of params consts order statement noExceptionalCase (P := fun _ => True)
      (fun ivk' hivk' => by
        obtain rfl : ivk' = ivk := Option.some.inj (hivk'.symm.trans hivk)
        obtain ⟨n, holds, cells, -⟩ := ivkMul_insecureUnanchored ivk' aux.gdOld.2 (order _)
        rw [← hpkd] at cells
        exact ⟨n, holds, cells, trivial⟩)
      (publicRows pub)
  exact ⟨cells params pub aux root merklePath valueCommit nullifier spendAuth commitIvk ivkMul
      noteCommitOld noteCommitNew, instances pub, action h (publicRows pub),
    (publicRows pub).encodes _, decodes h⟩

end Orchard.Circuit.InsecurePreNu6_2
