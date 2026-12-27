-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/NoteCommit/New.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.NoteCommit.Base
public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedFullWidth

/-!
# The new note commitment in the `InsecurePreNu6_2` circuit

The second namespace `g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) ||
i2lebsp_{255}(psi)` of the circuit computes `NoteCommit^Orchard_rcm(g★_d, pk★_d, v, ρ, ψ)`
of the new note. Its namespace `Process NoteCommit inputs`, of the component
`sinsemilla.commit #2`, commits to the message: the region `M` hashes it on the second
Sinsemilla chip, the namespace `[r] R` multiplies the NoteCommit randomness base by the
85 declared windows of `rcm_new`, and the region `M + [r] R` adds the two. The other
regions decompose the message pieces and check that the pieces are the canonical
encodings of the inputs.

- `Component.«sinsemilla.commit #2».contract` is the contract of `commit`
  (`Halo2.Gadgets.Sinsemilla.Commit.Contract`) over the component.
- `note_commit_new_contract` is the contract of the gadget
  (`Orchard.Proofs.Gadgets.NoteCommit.Contract`) over the namespace, by
  `note_commit_regions`. Both take the contract of the fixed-base multiplication
  `[r] R` as a hypothesis.
- `new_note_commitment` is the field `newNoteCommitment` of `Orchard.Proofs.Facts`,
  derived from that contract and the contract of the multiplication
  (`Component.«ecc.mul_fixed.full_width #3».contract`). It takes two hypotheses that
  are not about an assignment: `NoteCommitConsts`, and that the group order annihilates
  every point.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Halo2.Gadgets.Utilities Halo2.Gadgets.Sinsemilla
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed

/-! ## The gadget -/

/-- The call of `commit` of the new note's commitment, the component
`sinsemilla.commit #2` with cells `n`: the hash of the message (`M`) and the addition
(`M + [r] R`) by their shapes, and the fixed-base multiplication `[r] R` by its
contract over its window cells and the cells of its output. The pieces are the cells
of `M` that the message pieces are copied to, and the running sums are the cells of
advice column 7 of `M`. -/
theorem Component.«sinsemilla.commit #2».contract {S : ℕ → Point} {Q R : Point}
    (tbl : HashToPoint.GeneratorTable S generatorTable)
    (hQ : coords Q =
      (10629404576683096409262958701336170057000067777256141967953463442979689100381,
       22898949290933268079297281211505753011910178734473470279111609228438645877859))
    {n : Component.«sinsemilla.commit #2».Cells Fp} {instances : Nat → Nat → Fp}
    (h : Component.«sinsemilla.commit #2».Constraints n instances)
    (hR : MulFixed.FullWidth.Contract R
      (fun w : ℕ =>
        n.«[r] R».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«[r] R».«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«[r] R».«Full-width fixed-base mul (last window, complete addition)»)) :
    Commit.Contract S Q R
      [(Cell.«hash_to_point #4».«z_0 (copy of message piece)» n.«M», 25),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #1» n.«M», 1),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #2» n.«M», 25),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #3» n.«M», 6),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #4» n.«M», 1),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #5» n.«M», 25),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #6» n.«M», 25),
       (Cell.«hash_to_point #4».«z_0 (copy of message piece) #7» n.«M», 1)]
      (fun w : ℕ =>
        n.«[r] R».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      [(List.range' 0 25).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 25 1).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 26 25).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 51 6).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 57 1).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 58 25).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 83 25).map fun i : ℕ => n.«M».advice 7 (i : ℤ),
       (List.range' 108 1).map fun i : ℕ => n.«M».advice 7 (i : ℤ)]
      (Cell.«complete point addition».«x_r» n.«M + [r] R»,
        Cell.«complete point addition».«y_r» n.«M + [r] R») := by
  have add := h.«M + [r] R».contract
  rw [h.«M + [r] R / x_p», h.«M + [r] R / y_p», h.«M + [r] R / x_q», h.«M + [r] R / y_q»]
    at add
  exact Commit.sound ⟨h.«M».contract tbl hQ, hR, add⟩

/-- The contract of `note_commit` for the namespace of the new note's commitment with
cells `n`, given the contract of the multiplication of the randomness base: over the
cells of the inputs (the `x`-coordinates in the regions `NoteCommit input g_d` and
`NoteCommit input pk_d`, the `y`-coordinates in the regions `y canonicity`, and the
cells `value`, `rho`, and `psi`), the window cells of the first region of `[r] R`, and
the result cells of the addition. -/
theorem note_commit_new_contract (params : Params) (consts : NoteCommitConsts params)
    {n : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp}
    {instances : Nat → Nat → Fp}
    (h : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Constraints n instances)
    (hR : MulFixed.FullWidth.Contract params.noteCommitR
      (fun w : ℕ => n.«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (last window, complete addition)»)) :
    Gadgets.NoteCommit.Contract params.sinsemillaS params.noteCommitQ params.noteCommitR
      (Cell.«NoteCommit input g_d».«gd_x» n.«NoteCommit input g_d»,
        Cell.«y canonicity».«copy y» n.«y(g_d) decomposition».«y canonicity»)
      (Cell.«NoteCommit input pk_d».«pkd_x» n.«NoteCommit input pk_d»,
        Cell.«y canonicity».«copy y» n.«y(pk_d) decomposition».«y canonicity»)
      (Cell.«NoteCommit input value».«value» n.«NoteCommit input value»)
      (Cell.«NoteCommit input rho».«rho» n.«NoteCommit input rho»)
      (Cell.«NoteCommit input psi».«psi» n.«NoteCommit input psi»)
      (fun w : ℕ => n.«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (w : ℤ))
      (Cell.«complete point addition».«x_r» n.«Process NoteCommit inputs».«M + [r] R»,
        Cell.«complete point addition».«y_r» n.«Process NoteCommit inputs».«M + [r] R») := by
  have gb := h.«NoteCommit MessagePiece b».«NoteCommit MessagePiece b @ 0»
  have gd := h.«NoteCommit MessagePiece d».«NoteCommit MessagePiece d @ 0»
  have hb2 : Gadgets.NoteCommit.YCanonicity.Contract
      (Cell.«y canonicity».«copy y» n.«y(g_d) decomposition».«y canonicity»)
      (Cell.«NoteCommit MessagePiece b».«b_2» n.«NoteCommit MessagePiece b») := by
    have lsb : IsBool (Cell.«NoteCommit MessagePiece b».«b_2» n.«NoteCommit MessagePiece b») :=
      gb.«bool_check b_2»
    rw [h.«NoteCommit MessagePiece b / b_2»] at lsb ⊢
    exact Namespace.«y(g_d) decomposition».contract h.«y(g_d) decomposition» lsb
  have hd1 : Gadgets.NoteCommit.YCanonicity.Contract
      (Cell.«y canonicity».«copy y» n.«y(pk_d) decomposition».«y canonicity»)
      (Cell.«NoteCommit MessagePiece d».«d_1» n.«NoteCommit MessagePiece d») := by
    have lsb : IsBool (Cell.«NoteCommit MessagePiece d».«d_1» n.«NoteCommit MessagePiece d») :=
      gd.«bool_check d_1»
    rw [h.«NoteCommit MessagePiece d / d_1»] at lsb ⊢
    exact Namespace.«y(pk_d) decomposition».contract h.«y(pk_d) decomposition» lsb
  exact note_commit_regions
    (z := fun i : ℕ => n.«Process NoteCommit inputs».«M».advice 7 (i : ℤ))
    (Component.«sinsemilla.commit #2».contract consts.table consts.noteCommitQ
      h.«Process NoteCommit inputs» hR)
    gb gd h.«NoteCommit MessagePiece e».«NoteCommit MessagePiece e @ 0»
    h.«NoteCommit MessagePiece g».«NoteCommit MessagePiece g @ 0»
    h.«NoteCommit MessagePiece h».«NoteCommit MessagePiece h @ 0»
    h.«NoteCommit input g_d».«NoteCommit input g_d @ 0»
    h.«NoteCommit input pk_d».«NoteCommit input pk_d @ 0»
    h.«NoteCommit input value».«NoteCommit input value @ 0»
    h.«NoteCommit input rho».«NoteCommit input rho @ 0»
    h.«NoteCommit input psi».«NoteCommit input psi @ 0»
    h.«b_0» h.«b_3» h.«d_2» h.«e_0» h.«e_1» h.«g_1» h.«h_0»
    h.«x(g_d) canonicity» h.«x(pk_d) canonicity» h.«rho canonicity» h.«psi canonicity»
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece)».trans
      h.«NoteCommit input g_d / a».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #1».trans
      h.«NoteCommit MessagePiece b / b».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #2».trans
      h.«NoteCommit input pk_d / c».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #3».trans
      h.«NoteCommit MessagePiece d / d».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #4».trans
      h.«NoteCommit MessagePiece e / e».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #5».trans
      h.«NoteCommit input rho / f».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #6».trans
      h.«NoteCommit MessagePiece g / g».symm)
    (h.«Process NoteCommit inputs / M / z_0 (copy of message piece) #7».trans
      h.«NoteCommit MessagePiece h / h».symm)
    h.«NoteCommit MessagePiece b / b_0» h.«NoteCommit input g_d / b_0»
    h.«NoteCommit input g_d / b_1» h.«NoteCommit MessagePiece b / b_3»
    h.«NoteCommit input pk_d / b_3» h.«NoteCommit input pk_d / d_0»
    h.«NoteCommit MessagePiece d / d_2» h.«NoteCommit input value / d_2»
    h.«NoteCommit MessagePiece d / d_3 = z1_d» h.«NoteCommit input value / d3 = z1_d»
    h.«NoteCommit MessagePiece e / e_0» h.«NoteCommit input value / e_0»
    h.«NoteCommit MessagePiece e / e_1» h.«NoteCommit input rho / e_1»
    h.«NoteCommit input rho / g_0» h.«NoteCommit MessagePiece g / g_1»
    h.«NoteCommit input psi / g_1» h.«NoteCommit MessagePiece g / g_2 = z1_g»
    h.«NoteCommit input psi / g_2 = z1_g» h.«NoteCommit MessagePiece h / h_0»
    h.«NoteCommit input psi / h_0» h.«NoteCommit input psi / h_1»
    h.«NoteCommit input g_d / a_prime» h.«NoteCommit input g_d / z13_a»
    h.«NoteCommit input g_d / z13_a_prime» h.«NoteCommit input pk_d / b3_c_prime»
    h.«NoteCommit input pk_d / z13_c» h.«NoteCommit input pk_d / z14_b3_c_prime»
    h.«NoteCommit input rho / e1_f_prime» h.«NoteCommit input rho / z13_f»
    h.«NoteCommit input rho / z14_e1_f_prime» h.«NoteCommit input psi / g1_g2_prime»
    h.«NoteCommit input psi / z13_g» h.«NoteCommit input psi / z13_g1_g2_prime»
    hb2 hd1

/-! ## The declared values -/

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The declared windows of `rcm_new` are the window cells of the first region of the
multiplication of the randomness base. -/
theorem note_commit_new_window (i : Fin 85) :
    (view c instances).witness.rcmNew[i] =
      c.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) :=
  cell_rcmNew c instances i

/-- New note commitment integrity: the public input `cmx` is the `x`-coordinate of
`NoteCommit` of the new note, whose `ρ` is the public input `nf_old`, unless that is
`⊥`, for the auxiliary input that the witnesses hold. -/
theorem new_note_commitment (params : Params) (consts : NoteCommitConsts params)
    (order : ∀ P : Point, Halo2.Gadgets.Pasta.q • P = 0) (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      (noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew
        (view c instances).publicInputs.nfOld aux.psiNew).map extract
          ∈ [some (view c instances).publicInputs.cmx, none] := by
  intro aux hd
  have key := note_commit_new_contract params consts
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1»
    (Component.«ecc.mul_fixed.full_width #3».contract consts.r (order _)
      h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«[r] R»)
  have egd : (Cell.«witness non-identity point».«x» c.«witness g_d_new_star»,
      Cell.«witness non-identity point».«y» c.«witness g_d_new_star») = coords aux.gdNew :=
    hd.gdNew
  have epk : (Cell.«witness non-identity point».«x» c.«witness pk_d_new»,
      Cell.«witness non-identity point».«y» c.«witness pk_d_new») = coords aux.pkdNew :=
    hd.pkdNew
  have ev : Cell.«load private».«load private» c.«witness v_new» = ((aux.vNew : ℕ) : Fp) :=
    hd.vNew
  have erho : Cell.«complete point addition».«x_r»
      c.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».«nf» =
      (view c instances).publicInputs.nfOld :=
    h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».«nf / x_r»
  have epsi : Cell.«load private».«load private» c.«witness psi_new» = aux.psiNew := hd.psiNew
  have ecmx : Cell.«complete point addition».«x_r»
      c.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«M + [r] R» =
      (view c instances).publicInputs.cmx :=
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».«Process NoteCommit inputs».«M + [r] R / x_r»
  rw [h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input g_d / gd_x»,
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / y(g_d) decomposition / y canonicity / copy y»,
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input pk_d / pkd_x»,
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / y(pk_d) decomposition / y canonicity / copy y»,
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input value / value»,
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input rho / rho»,
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input psi / psi»,
    egd, epk, ev, erho, epsi, ecmx] at key
  cases hC : noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew
      (view c instances).publicInputs.nfOld aux.psiNew with
  | none => simp
  | some C =>
    have hout := Gadgets.NoteCommit.Contract.of_windows (gd := aux.gdNew) (pkd := aux.pkdNew)
      key aux.vNew.isLt aux.rcmNew.isLt
      (fun w hw85 => by
        rw [← note_commit_new_window (c := c) (instances := instances) ⟨w, hw85⟩]
        exact hd.rcmNew ⟨w, hw85⟩)
      C hC
    have e : extract C = (view c instances).publicInputs.cmx := (congrArg Prod.fst hout).symm
    rw [Option.map_some, e]
    exact List.mem_cons_self

end Orchard.Circuit.InsecurePreNu6_2
