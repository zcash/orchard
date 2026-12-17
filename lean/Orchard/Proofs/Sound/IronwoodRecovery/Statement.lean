module

public import Orchard.Proofs.Sound.IronwoodRecovery.Output
public import Orchard.Proofs.Sound.IronwoodRecovery.Balance
public import Orchard.Proofs.Sound.IronwoodRecovery.Decode
public import Orchard.Proofs.IronwoodRecovery.Constants

/-!
# From the facts of a note to the conditions of the statement

`InputFacts.statement` and `OutputFacts.statement` turn what the namespace of a note
establishes of its declared values into the conditions that
`Orchard.Spec.JoinSplitConditions` states of the note, given the auxiliary input that
the declared witnesses hold and what the binary circuit binds of the two hashes of the
note. `keys_statement` gives the conditions on the keys from the namespace of the
shared keys. `statement_of_decodes` puts them together with the balance and the
decoding of the public inputs: the statement holds of an assignment that satisfies the
circuit, of the primary input that its public inputs encode, and of the auxiliary input
that its witnesses hold.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec
open Arithmetic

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

/-- Hashes of the rehashed tree with the same two 128-bit limbs are equal. -/
theorem rehash_eq_of_limbs {X Y : MerkleRehash}
    (h : (((X.val % 2 ^ 128 : ℕ) : Fp), ((X.val / 2 ^ 128 : ℕ) : Fp))
      = (((Y.val % 2 ^ 128 : ℕ) : Fp), ((Y.val / 2 ^ 128 : ℕ) : Fp))) : X = Y := by
  obtain ⟨h1, h2⟩ := Prod.mk.inj h
  have hX := X.isLt
  have hY := Y.isLt
  have p128 : 2 ^ 128 < p := by norm_num [p]
  have e1 := natCast_inj_of_lt (lt_trans (Nat.mod_lt _ (by norm_num)) p128)
    (lt_trans (Nat.mod_lt _ (by norm_num)) p128) h1
  have e2 := natCast_inj_of_lt (i := X.val / 2 ^ 128) (j := Y.val / 2 ^ 128)
    (by have : X.val / 2 ^ 128 < 2 ^ 128 := by omega
        omega) (by have : Y.val / 2 ^ 128 < 2 ^ 128 := by omega
                   omega) h2
  exact Fin.ext (by omega)

/-- The conditions of the statement on the keys, from the namespace of the shared
keys. -/
theorem keys_statement {params : JoinSplitParams} (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {c : Arithmetic.Circuit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hk : Namespace.«shared keys».Constraints c.«shared keys»)
    {aux : JoinSplitAuxiliaryInput} (hsk : Nibbles aux.sk (view c instances).witness.«sk»)
    (hb : HashBindings (view c instances) (akWords c) (nkWords c)) {d : JoinSplitDerived}
    (dak : d.ak = (Arithmetic.Circuit.intermediate c).«ak_P».1)
    (dnk : d.nk = (Arithmetic.Circuit.intermediate c).«nk»)
    (dext : d.ivkExt = (Arithmetic.Circuit.intermediate c).«ivk_ext»)
    (dint : d.ivkInt = (Arithmetic.Circuit.intermediate c).«ivk_int») :
    akP params aux ≠ 0 ∧ d.ak = extract (akP params aux) ∧ d.nk = hNk aux.sk.toList
      ∧ commitIvk params.toParams (rivkExt aux) d.ak d.nk = some d.ivkExt
      ∧ commitIvk params.toParams (rivkInt aux d) d.ak d.nk = some d.ivkInt
      ∧ d.ivkExt ≠ 0 ∧ d.ivkInt ≠ 0 := by
  have eak : (Arithmetic.Circuit.intermediate c).«ak_P»
      = coords ((prfExpand aux.sk.toList (byte 0x06) % q) • params.spendAuthG) :=
    ak_eq hk consts.spendAuthG_ne (order _) consts.spendAuthG
      (ask_limbs hk (hb.ask aux.sk hsk))
  obtain ⟨wn, hwn, evn⟩ := nk_limbs hk (hb.nk aux.sk hsk)
  obtain ⟨wa, hwa, eva⟩ := ak_limbs hk
  have enk : d.nk = (prfExpand aux.sk.toList (byte 0x07) : Fp) := by
    rw [dnk, nk_eq hk hwn, evn, natCast_mod_p]
  rw [← dak] at eva
  have evn' : Reduction.value 4 wn = d.nk.val := by rw [evn, enk, ZMod.val_natCast]
  have hre := rivkExt_limbs hk (hb.rivkExt aux.sk hsk)
  obtain ⟨⟨P, hP, eP⟩, ne⟩ := ivkExt_eq consts.sinsemilla consts.commitIvkQ_ne
    consts.commitIvkQ consts.commitIvkR_ne (order _) consts.commitIvkR hk hwa hwn hre
  rw [eva, evn'] at hP
  obtain ⟨wr, hwr, evr⟩ := hre
  have hi := hb.rivkInt wr wa wn hwr hwa hwn
  rw [wordsBits_four fun i hi => (hwr i hi).2, wordsBits_four fun i hi => (hwa i hi).2,
    wordsBits_four fun i hi => (hwn i hi).2, evr, eva, evn'] at hi
  obtain ⟨⟨P', hP', eP'⟩, ne'⟩ := ivkInt_eq consts.sinsemilla consts.commitIvkQ_ne
    consts.commitIvkQ consts.commitIvkR_ne (order _) consts.commitIvkR hk hwa hwn
    (rivkInt_limbs hk hi)
  rw [eva, evn'] at hP'
  refine ⟨?_, ?_, ?_, ?_, ?_, dext ▸ ne, dint ▸ ne'⟩
  · unfold akP hAsk prfExpandScalar
    intro h0
    rw [h0, coords_zero] at eak
    exact ak_snd_ne_zero hk (congrArg Prod.snd eak)
  · unfold akP hAsk prfExpandScalar
    rw [dak, eak, extract_eq]
  · unfold hNk prfExpandBase
    exact enk
  · unfold commitIvk rivkExt hRivkLegacy prfExpandScalar
    rw [hP, Option.map_some, extract_eq, dext, eP]
  · unfold commitIvk rivkInt hRivkInt rivkExt hRivkLegacy prfExpandScalar
    rw [hP', Option.map_some, extract_eq, dint, eP']

/-- The statement, of an assignment that satisfies the circuit, of the primary input
that its public inputs encode, and of an auxiliary input that its witnesses hold, given
what the binary circuit binds. -/
theorem statement_of_decodes {params : JoinSplitParams} (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {c : Arithmetic.Circuit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hc : Arithmetic.Circuit c instances)
    {pub : JoinSplitPrimaryInput} (enc : (view c instances).Encodes pub)
    {aux : JoinSplitAuxiliaryInput} (dec : (view c instances).Decodes aux)
    (bindings : Blake2bBindings c) (member : Membership params c aux.path aux.pos) :
    JoinSplitStatement params pub aux := by
  have hb := hashBindings hc bindings
  have mem := (membership_iff (instances := instances)).1 member
  simp only [View.Encodes, JoinSplitPrimaryInput.encoding, List.cons.injEq, and_true] at enc
  obtain ⟨⟨elo, ehi, enf1, enf2, ecmx1, ecmx2⟩, -, evnet⟩ := enc
  have fin : ∀ i : Fin 2, InputFacts params.sinsemillaS params.noteCommitQ params.noteCommitR
      params.nullifierK (Arithmetic.Circuit.intermediate c).«nk»
      (Arithmetic.Circuit.intermediate c).«ivk_ext» (Arithmetic.Circuit.intermediate c).«ivk_int»
      (instances 0 0, instances 0 1) ((view c instances).input i) := by
    intro i
    fin_cases i
    · exact input1_facts consts.sinsemilla consts.noteCommitQ_ne consts.noteCommitQ
        consts.noteCommitR_ne consts.noteCommitR consts.nullifierK_ne consts.nullifierK order
        hc.«input 0»
        hc.«input 0 / Orchard nullifier PRF / Poseidon hash / add input for domain ConstantLength<2> / load input_0»
        hc.«input 0 / select input ivk / copy left» hc.«input 0 / select input ivk / copy right»
    · exact input2_facts consts.sinsemilla consts.noteCommitQ_ne consts.noteCommitQ
        consts.noteCommitR_ne consts.noteCommitR consts.nullifierK_ne consts.nullifierK order
        hc.«input 1»
        hc.«input 1 / Orchard nullifier PRF / Poseidon hash / add input for domain ConstantLength<2> / load input_0»
        hc.«input 1 / select input ivk / copy left» hc.«input 1 / select input ivk / copy right»
  have fout : ∀ j : Fin 2, OutputFacts params.sinsemillaS params.noteCommitQ
      params.noteCommitR ((view c instances).output j) := by
    intro j
    fin_cases j
    · exact output1_facts consts.sinsemilla consts.noteCommitQ_ne consts.noteCommitQ
        consts.noteCommitR_ne consts.noteCommitR order hc.«output 0»
    · exact output2_facts consts.sinsemilla consts.noteCommitQ_ne consts.noteCommitQ
        consts.noteCommitR_ne consts.noteCommitR order hc.«output 1»
  have enf : ∀ i : Fin 2, ((view c instances).input i).nf = pub.nfOld[i] := by
    intro i
    fin_cases i
    exacts [enf1, enf2]
  have ecmx : ∀ j : Fin 2, ((view c instances).output j).cmx = pub.cmxNew[j] := by
    intro j
    fin_cases j
    exacts [ecmx1, ecmx2]
  have erho : ∀ j : Fin 2, ((view c instances).output j).rho = pub.nfOld[j] := by
    intro j
    fin_cases j
    · exact (hc.«output 0 / output rho / field element».trans
        hc.«input 0».«Orchard nullifier / sum x»).trans enf1
    · exact (hc.«output 1 / output rho / field element».trans
        hc.«input 1».«Orchard nullifier / sum x»).trans enf2
  have st := fun i : Fin 2 =>
    (fin i).statement (dec.rseedOld i) (dec.internal i) (dec.gdOld i) (dec.vOld i)
      (dec.rhoOld i) (hb.input i) rfl rfl
  choose CM hCM using st
  obtain ⟨d, dak, dnk, dext, dint, dcm⟩ : ∃ d : JoinSplitDerived,
      d.ak = (Arithmetic.Circuit.intermediate c).«ak_P».1
      ∧ d.nk = (Arithmetic.Circuit.intermediate c).«nk»
      ∧ d.ivkExt = (Arithmetic.Circuit.intermediate c).«ivk_ext»
      ∧ d.ivkInt = (Arithmetic.Circuit.intermediate c).«ivk_int»
      ∧ ∀ i : Fin 2, d.cmOld[i] = CM i :=
    ⟨{ ak := _, nk := _, ivkExt := _, ivkInt := _, cmOld := Vector.ofFn CM }, rfl, rfl, rfl,
      rfl, fun i => by simp⟩
  obtain ⟨k1, k2, k3, k4, k5, k6, k7⟩ := keys_statement consts order hc.«shared keys» dec.sk hb
    dak dnk dext dint
  refine ⟨d, {
    spendValidatingKey := k1, ak := k2, nk := k3, ivkExt := k4, ivkInt := k5,
    ivkExtNonzero := k6, ivkIntNonzero := k7, oldNoteCommitment := ?_, merklePath := ?_,
    nullifier := ?_, newNoteCommitment := ?_, balance := ?_ }⟩
  · intro i
    unfold rcmOld pkdOld psiOld rhoOldBytes ivk
    rw [dcm i, dint, dext]
    exact (hCM i).1
  · intro i
    rcases (hCM i).2.2.2 with h0 | hroot
    · exact Or.inl h0
    · right
      have m := mem i
      unfold IsRehash at m
      rw [(hCM i).2.1, dec.rhoOld i] at m
      rw [dcm i, extract_eq]
      exact rehash_eq_of_limbs (m.symm.trans (hroot.trans (congrArg₂ Prod.mk elo ehi)))
  · intro i
    unfold psiOld rhoOldBytes
    rw [dcm i, dnk, ← enf i]
    exact (hCM i).2.2.1
  · intro j
    unfold rcmNew psiNew rhoNewBytes
    rw [← ecmx j]
    exact (fout j).statement (dec.rseedNew j) (dec.gdNew j) (dec.pkdNew j) (dec.vNew j)
      (erho j) (hb.output j) rfl
  · obtain ⟨v, lo, hi, ev, bal⟩ := hc.«value balance».balance (aux.vOld[(0 : Fin 2)]).isLt
      (aux.vNew[(0 : Fin 2)]).isLt (aux.vOld[(1 : Fin 2)]).isLt (aux.vNew[(1 : Fin 2)]).isLt
      (hc.«value balance / sum join-split values / note value».trans (dec.vOld 0))
      (hc.«value balance / sum join-split values / note value #1».trans (dec.vNew 0))
      (hc.«value balance / sum join-split values / note value #2».trans (dec.vOld 1))
      (hc.«value balance / sum join-split values / note value #3».trans (dec.vNew 1))
    have e : v = (pub.vNet : ℤ) := by
      have b1 := pub.vNet.2.1
      have b2 := pub.vNet.2.2
      exact intCast_inj (abs_lt.2 ⟨by omega, by omega⟩) (abs_lt.2 ⟨by omega, by omega⟩)
        (ev.symm.trans evnet)
    rw [e] at bal
    exact bal

end Orchard.Circuit.IronwoodRecovery
