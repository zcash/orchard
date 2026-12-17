module

public import Orchard.Proofs.Sound.IronwoodRecovery.Output

/-!
# From the facts of a note to the conditions of the statement

`InputFacts.statement` and `OutputFacts.statement` turn what the namespace of a note
establishes of its declared values into the conditions that
`Orchard.Spec.JoinSplitConditions` states of the note, given the auxiliary input that
the declared witnesses hold and what the binary circuit binds of the two hashes of the
note. Nothing here reads a cell.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- The byte sequence of four 64-bit limbs is that of their value. -/
theorem wordsBits_four {w : ℕ → ℕ} (hw : ∀ i < 4, w i < 2 ^ 64) :
    wordsBits 4 w = i2lebsp 256 (Reduction.value 4 w) := by
  rw [wordsBits_eq]
  refine List.map_congr_left fun k hk => ?_
  exact (testBit_value 4 hw (List.mem_range.1 hk)).symm

/-- `Extract_ℙ` is the first coordinate. -/
theorem extract_eq (P : Point) : extract P = (coords P).1 := rfl

/-- The field element of a hash is that of its reduction. -/
theorem natCast_mod_p (a : ℕ) : (((a % p : ℕ) : Fp)) = (a : Fp) := ZMod.natCast_mod a p

/-- What the facts of a note give of its encoding, for the values that its witnesses
hold: the bits of its limbs, with `ψ` and `rcm` as the statement defines them. -/
theorem note_statement {noterepr : Vector Fp 17} {rseedCells : Vector Fp 64}
    {psiHash rcmHash : Vector Fp 8} {w : ℕ → ℕ} {gd pkd : Point} {v : ℕ} {rho : Fp}
    {rseed : Vector Bool 256}
    (hwn : Reduction.Limbs 17 (cellsOf noterepr) w)
    (nb : ∀ k < 1088, limbBit w k = noteBit (coords gd) (coords pkd) (w 8)
      (Reduction.value 4 fun i => w (9 + i)) (Reduction.value 4 fun i => w (13 + i)) k)
    (ev : w 8 = v) (erho : Reduction.value 4 (fun i => w (9 + i)) = rho.val)
    (hpsi : ∀ hash : ℕ, IsBLAKE2bHash psiHash hash →
      Reduction.value 4 (fun i => w (13 + i)) = hash % p)
    (hrs : Nibbles rseed rseedCells)
    (nhb : NoteHashBindings rseedCells noterepr psiHash rcmHash) :
    Reduction.value 4 (fun i => w (13 + i))
        = (hPsi rseed.toList (i2lebsp 256 rho.val)).val
      ∧ IsBLAKE2bHash rcmHash (prfExpand rseed.toList (byte 0x0B ++
        noteRepr gd pkd v (i2lebsp 256 rho.val) (hPsi rseed.toList (i2lebsp 256 rho.val))))
      ∧ (List.range 1086).map (fun m => limbBit w (noteIndex m))
        = reprP gd ++ reprP pkd ++ i2lebsp 64 v ++ i2lebsp 255 rho.val
          ++ i2lebsp 255 (hPsi rseed.toList (i2lebsp 256 rho.val)).val := by
  have lt : ∀ i < 17, w i < 2 ^ 64 := fun i hi => (hwn i hi).2
  have hp := nhb.psi rseed w hrs hwn
  rw [wordsBits_four fun i hi => lt (9 + i) (by omega), erho] at hp
  have epsi : Reduction.value 4 (fun i => w (13 + i))
      = (hPsi rseed.toList (i2lebsp 256 rho.val)).val := by
    rw [hpsi _ hp, hPsi, prfExpandBase, ZMod.val_natCast]
  rw [ev, erho, epsi] at nb
  refine ⟨epsi, ?_, ?_⟩
  · have hr := nhb.rcm rseed w hrs hwn
    rwa [wordsBits_eq, List.map_congr_left (fun k hk => nb k (List.mem_range.1 hk)),
      ← noteRepr_eq] at hr
  · rw [noteCommit_message_eq]
    refine List.map_congr_left fun m hm => nb _ ?_
    have := List.mem_range.1 hm
    unfold noteIndex
    split_ifs <;> omega

/-- The conditions of the statement on one input, from the facts of its namespace: the
commitment of its note, its nullifier, and its root. -/
theorem InputFacts.statement {params : JoinSplitParams} {nk ivkExt ivkInt : Fp}
    {anchor : Fp × Fp} {iv : InputValues}
    (f : InputFacts params.sinsemillaS params.noteCommitQ params.noteCommitR params.nullifierK
      nk ivkExt ivkInt anchor iv)
    {rseed : Vector Bool 256} {internal : Bool} {gd : PointStar} {v : Fin (2 ^ 64)} {rho : Fp}
    (hrs : Nibbles rseed iv.rseed) (hint : iv.internal = if internal then 1 else 0)
    (hgd : iv.gd = coords gd) (hv : iv.v = ((v.val : ℕ) : Fp)) (hrho : iv.rho = rho)
    (nhb : NoteHashBindings iv.rseed iv.noterepr iv.psiHash iv.rcmHash)
    {pkd : Point} (hpkd : pkd = (if internal then ivkInt else ivkExt).val • (gd : Point))
    {psi : Fp} (hpsi : psi = hPsi rseed.toList (i2lebsp 256 rho.val)) :
    ∃ CM : Point,
      noteCommit params.toParams
          (hRcm rseed.toList (noteRepr gd pkd v (i2lebsp 256 rho.val) psi)) gd pkd v rho psi
        = some CM
      ∧ iv.cm = coords CM
      ∧ iv.nf = deriveNullifier params.toParams nk rho psi CM
      ∧ (v = 0 ∨ iv.root = anchor) := by
  subst hrho hpkd hpsi
  obtain ⟨w, hwn, nb, ev, rlt, erho, hps, epsi, hrcm, hcommit⟩ := f.note
  have p64 : 2 ^ 64 < p := by norm_num [p]
  have ev' : w 8 = v.val :=
    natCast_inj_of_lt (lt_trans (hwn 8 (by norm_num)).2 p64) (lt_trans v.isLt p64)
      (ev.symm.trans hv)
  have erho' : Reduction.value 4 (fun i => w (9 + i)) = iv.rho.val := by
    rw [erho, ZMod.val_natCast_of_lt rlt]
  have epkd : iv.pkd = coords ((if internal then ivkInt else ivkExt).val • (gd : Point)) := by
    rw [f.pkd gd gd.2 hgd, f.ivk internal hint]
  rw [hgd, epkd] at nb
  obtain ⟨e13, hr, msg⟩ := note_statement hwn nb ev' erho' hps hrs nhb
  obtain ⟨CM, hCM, ecm⟩ := hcommit _ (hrcm _ hr)
  refine ⟨CM, ?_, ecm, ?_, ?_⟩
  · rw [msg] at hCM
    unfold noteCommit
    exact hCM
  · have epsi' : iv.psi = hPsi rseed.toList (i2lebsp 256 iv.rho.val) := by
      rw [epsi, e13, ZMod.natCast_zmod_val]
    rw [f.nullifier CM ecm, epsi']
    unfold deriveNullifier
    rw [extract_eq]
  · rcases f.root with h0 | hroot
    · left
      have p0 : 0 < p := by norm_num [p]
      have e : ((v.val : ℕ) : Fp) = ((0 : ℕ) : Fp) := (hv.symm.trans h0).trans Nat.cast_zero.symm
      have := natCast_inj_of_lt (lt_trans v.isLt p64) p0 e
      exact Fin.val_eq_zero_iff.1 this
    · exact Or.inr hroot

/-- The condition of the statement on one output, from the facts of its namespace: the
public commitment is the `x`-coordinate of the commitment of its note. -/
theorem OutputFacts.statement {params : JoinSplitParams} {ov : OutputValues}
    (f : OutputFacts params.sinsemillaS params.noteCommitQ params.noteCommitR ov)
    {rseed : Vector Bool 256} {gd : PointStar} {pkd : Point} {v : Fin (2 ^ 64)} {rho : Fp}
    (hrs : Nibbles rseed ov.rseed) (hgd : ov.gd = coords gd) (hpkd : ov.pkd = coords pkd)
    (hv : ov.v = ((v.val : ℕ) : Fp)) (hrho : ov.rho = rho)
    (nhb : NoteHashBindings ov.rseed ov.noterepr ov.psiHash ov.rcmHash)
    {psi : Fp} (hpsi : psi = hPsi rseed.toList (i2lebsp 256 rho.val)) :
    (noteCommit params.toParams
        (hRcm rseed.toList (noteRepr gd pkd v (i2lebsp 256 rho.val) psi)) gd pkd v rho psi).map
      extract = some ov.cmx := by
  subst hrho hpsi
  obtain ⟨w, hwn, nb, ev, rlt, erho, hps, hrcm, hcommit⟩ := f.note
  have p64 : 2 ^ 64 < p := by norm_num [p]
  have ev' : w 8 = v.val :=
    natCast_inj_of_lt (lt_trans (hwn 8 (by norm_num)).2 p64) (lt_trans v.isLt p64)
      (ev.symm.trans hv)
  have erho' : Reduction.value 4 (fun i => w (9 + i)) = ov.rho.val := by
    rw [erho, ZMod.val_natCast_of_lt rlt]
  rw [hgd, hpkd] at nb
  obtain ⟨-, hr, msg⟩ := note_statement hwn nb ev' erho' hps hrs nhb
  obtain ⟨CM, hCM, ecm⟩ := hcommit _ (hrcm _ hr)
  rw [msg] at hCM
  unfold noteCommit hRcm prfExpandScalar
  rw [hCM, Option.map_some, f.cmx, ecm, extract_eq]

/-- The root cells of each input are the root of a path from its leaf cells exactly
when the root that the input declares is the root of that path from the leaf of its
`cm_x` and `ρ`: the leaf cells that the binary circuit binds are copies of the two. -/
theorem membership_iff {params : JoinSplitParams} {c : IronwoodJoinSplit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hc : IronwoodJoinSplit c instances)
    {path : Vector (Vector MerkleRehash 32) 2} {pos : Vector (Fin (2 ^ 32)) 2} :
    Membership params c path pos ↔
      ∀ i : Fin 2, IsRehash ((view c instances).input i).root
        (rehashedRoot params path[i] pos[i] (params.rehashLeaf
          ((view c instances).input i).cm.1 ((view c instances).input i).rho)) := by
  unfold Membership
  rw [hc.«input 0».«recovery leaf / cmx», hc.«input 0».«recovery leaf / rho»,
    hc.«input 1».«recovery leaf / cmx», hc.«input 1».«recovery leaf / rho»]
  constructor
  · rintro ⟨h0, h1⟩ i
    fin_cases i
    · exact h0
    · exact h1
  · intro h
    exact ⟨h 0, h 1⟩

end Orchard.Circuit.IronwoodRecovery
