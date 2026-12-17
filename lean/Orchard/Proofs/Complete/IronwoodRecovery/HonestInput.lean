module

public import Orchard.Proofs.Complete.IronwoodRecovery.HonestNote
public import Orchard.Proofs.Complete.IronwoodRecovery.Input
public import Orchard.Proofs.IronwoodRecovery.View

/-!
# The cells of an input of an honest prover

`InputCells.Honest` says what the cells of an input hold that the declared values of
the circuit read, and `input_honest` gives cells that are valid and honest for an input
that meets the conditions of the statement.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Poseidon CompleteCurveChip

/-- The cells of an input hold its note, its key scope, `g_d`, `ρ`, its commitment,
and the two limbs `root` of its root. -/
structure InputCells.Honest (v : InputCells) (rseed : List Bool) (gd pkd cm : Point) (val : ℕ)
    (rho psi : Fp) (internal : Bool) (root : Fp × Fp) : Prop where
  note : v.note.Honest rseed gd pkd val rho psi
  internal : v.internal = if internal then 1 else 0
  gd : v.gd = coords gd
  rho : v.rho = rho
  cm : v.cm = coords cm
  root : v.root = root

/-- For an input that meets the conditions of the statement, there are valid cells that
hold it: `pk_d` is the multiple of `g_d` by the incoming viewing key of its scope,
`ψ` is `H^ψ`, the commitment is a point, the nullifier is the public one, and the value
is zero or the root is the anchor. -/
theorem input_honest {params : JoinSplitParams} (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {nk ext int ivk : Fp} {rseed : List Bool}
    {gd pkd cm : Point} {val : ℕ} {rho psi : Fp} {internal : Bool} {root anchor : Fp × Fp}
    {nfPub : Fp} (hgd : gd ≠ 0) (hivk : ivk = if internal then int else ext)
    (hpkd : pkd = ivk.val • gd) (hval : val < 2 ^ 64)
    (hpsi : psi = hPsi rseed (i2lebsp 256 rho.val))
    (hcm : noteCommit params.toParams (hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi))
      gd pkd val rho psi = some cm)
    (hnf : nfPub = deriveNullifier params.toParams nk rho psi cm)
    (hroot : ((val : ℕ) : Fp) = 0 ∨ root = anchor) :
    ∃ v : InputCells, v.Valid nk ext int params.noteCommitQ nfPub anchor
      ∧ v.Honest rseed gd pkd cm val rho psi internal root := by
  obtain ⟨n, hv, hh⟩ := note_honest consts order hval hpsi hcm
  obtain ⟨mulInd, hmul⟩ := VarMul.mulCompact_assignment ivk gd
  obtain ⟨init0, init1, init2, st0, st1, st2, sbox, rcA0, rcA1, rcA2, rcB0, rcB1, rcB2, hpos,
    hout⟩ := Hash.complete (rfl : Hash.Contract nk rho (Poseidon.hash nk rho))
  obtain ⟨s, hs⟩ : ∃ s : Fp, s = st0 36 + psi := ⟨_, rfl⟩
  obtain ⟨sc, sk, hsw⟩ := Reduction.BaseWords.complete s
    (fun i hi => (ReductionChip.baseMaxWords_limbs i hi).2) ReductionChip.value_baseMaxWords
  have hslt : s.val < 2 ^ 255 := lt_trans (ZMod.val_lt s) (by unfold p; norm_num)
  obtain ⟨kPt, kAcc, kInd, hk, ek⟩ :=
    multiply_honest255 consts.nullifierK_ne (order _) consts.nullifierK hslt
  have hadd := AddCompact.assignment_constraints cm (s.val • params.nullifierK)
  rw [← ek] at hadd
  have hnf' : (coords (cm + s.val • params.nullifierK)).1 = nfPub := by
    rw [hnf]
    unfold deriveNullifier
    rw [extract_eq, hs, hout, add_comm cm]
  refine ⟨{ note := n, cm := coords cm, internal := if internal then 1 else 0, ivk := ivk,
            other := if internal then ext else int, gd := coords gd,
            mul := Mul.assignment ivk gd, mulInd := mulInd, pkd := coords pkd, rho := rho,
            psi := psi, init0 := init0, init1 := init1, init2 := init2, st0 := st0, st1 := st1,
            st2 := st2, sbox := sbox, rcA0 := rcA0, rcA1 := rcA1, rcA2 := rcA2, rcB0 := rcB0,
            rcB1 := rcB1, rcB2 := rcB2, s := s,
            sl := fun i => ((Reduction.word s.val i : ℕ) : Fp), sc := sc, sk := sk,
            sb := bitCell s.val, kPt := kPt, kAcc := kAcc, kInd := kInd,
            nf := coords (cm + s.val • params.nullifierK),
            nInd := (AddCompact.indicator cm,
              AddCompact.indicator (s.val • params.nullifierK),
              AddCompact.indicator (cm + s.val • params.nullifierK)),
            root := root, anchor := anchor }, ?_, ⟨hh, rfl, rfl, rfl, rfl, rfl⟩⟩
  exact
    { note := hv
      mux := by
        cases internal
        · exact Or.inl ⟨rfl, hivk, rfl⟩
        · exact Or.inr ⟨rfl, hivk, rfl⟩
      gd := WitnessPointNonId.complete ⟨gd, hgd, rfl⟩
      mulGates := Mul.assignment_gates rangeWords_fullRangeTable ivk hgd (order gd)
      mulCompact := hmul
      mulAlpha := Mul.assignment_alpha ivk gd
      mulBase := Mul.assignment_base ivk gd
      mulResult := (Mul.assignment_result ivk (order gd)).trans (congrArg coords hpkd.symm)
      rho := Reduction.BaseFromWords.assignment_constraints_of_word (val_lt_pow rho)
        (fun k hk => by rw [hh.word, noteInt_rho hk]) (ZMod.natCast_zmod_val rho).symm
      psi := Reduction.BaseFromWords.assignment_constraints_of_word (val_lt_pow psi)
        (fun k hk => by rw [hh.word, noteInt_psi hk]) (ZMod.natCast_zmod_val psi).symm
      poseidon := hpos
      sum := hs
      sWords := hsw
      sb := bitCell_bool s.val
      sp := fun k _ => word_pack s.val k
      kMul := hk
      nfAdd := hadd
      nfPub := hnf'
      root := by
        rcases hroot with h0 | h1
        · exact Or.inl (by rw [hh.word, noteInt_value hval]; exact h0)
        · exact Or.inr h1
      anchor := rfl }

end Orchard.Circuit.IronwoodRecovery
