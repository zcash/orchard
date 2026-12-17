module

public import Orchard.Proofs.Complete.IronwoodRecovery
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.IronwoodRecovery.Generators
public import Orchard.Proofs.Sound.IronwoodRecovery.Balance
public import Orchard.Proofs.Sound.IronwoodRecovery.Decode
public import Orchard.Proofs.Sound.IronwoodRecovery.Statement

/-!
# The IronwoodJoinSplit circuit and its statement

- `joinSplit_sound`, soundness: the witnesses of every assignment that satisfies the
  circuit, and of which the two relations of the binary circuit hold, hold an auxiliary
  input that satisfies `Orchard.Spec.JoinSplitStatement` with any primary input that its
  public inputs encode.
- `Accepts.statement`: the inputs that the circuit accepts satisfy the statement.
- `Accepts.of_statement`, completeness: the circuit accepts the inputs that satisfy the
  statement.
- `accepts_iff`: the circuit accepts a primary and an auxiliary input exactly when they
  satisfy the statement.

The transcription does not state what the binary circuit of the Hinoki proof constrains,
so the theorems take it over the cells that the binary circuit binds: `Blake2bBindings`,
that the digest words of each BLAKE2b-512 call are the hash of its input nibbles, and
`Membership`, that the root cells of each input are the root of a path from its leaf
cells. `Accepts params pub aux` says that some assignment satisfies the transcribed
circuit with declared values that hold `pub` and `aux`, and that both relations hold of
it, the second with the paths and the positions of `aux`.

## The generators

The theorems are of the parameters whose generators are `Orchard.Proofs.generators`
(`Orchard/Proofs/Generators.lean`), with any hashes of the rehashed tree. The constants
of the circuit are derived from those generators (`constants`,
`Orchard/Proofs/IronwoodRecovery/Generators.lean`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- The circuit accepts a primary and an auxiliary input: some assignment satisfies it
with declared values that hold them, and the relations of the binary circuit hold of
those values. -/
def Accepts (params : JoinSplitParams) (pub : JoinSplitPrimaryInput)
    (aux : JoinSplitAuxiliaryInput) : Prop :=
  ∃ (c : IronwoodJoinSplit.Cells Fp) (instances : ℕ → ℕ → Fp),
    IronwoodJoinSplit c instances ∧ (view c instances).Encodes pub
      ∧ (view c instances).Decodes aux
      ∧ Blake2bBindings c ∧ Membership params c aux.path aux.pos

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
    (order : ∀ P : Point, q • P = 0) {c : IronwoodJoinSplit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hk : Namespace.«shared keys».Constraints c.«shared keys»)
    {aux : JoinSplitAuxiliaryInput} (hsk : Nibbles aux.sk (view c instances).witness.«sk»)
    (hb : HashBindings (view c instances) (akWords c) (nkWords c)) {d : JoinSplitDerived}
    (dak : d.ak = (IronwoodJoinSplit.intermediate c).«ak_P».1)
    (dnk : d.nk = (IronwoodJoinSplit.intermediate c).«nk»)
    (dext : d.ivkExt = (IronwoodJoinSplit.intermediate c).«ivk_ext»)
    (dint : d.ivkInt = (IronwoodJoinSplit.intermediate c).«ivk_int») :
    akP params aux ≠ 0 ∧ d.ak = extract (akP params aux) ∧ d.nk = hNk aux.sk.toList
      ∧ commitIvk params.toParams (rivkExt aux) d.ak d.nk = some d.ivkExt
      ∧ commitIvk params.toParams (rivkInt aux d) d.ak d.nk = some d.ivkInt
      ∧ d.ivkExt ≠ 0 ∧ d.ivkInt ≠ 0 := by
  have eak : (IronwoodJoinSplit.intermediate c).«ak_P»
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
    (order : ∀ P : Point, q • P = 0) {c : IronwoodJoinSplit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hc : IronwoodJoinSplit c instances)
    {pub : JoinSplitPrimaryInput} (enc : (view c instances).Encodes pub)
    {aux : JoinSplitAuxiliaryInput} (dec : (view c instances).Decodes aux)
    (bindings : Blake2bBindings c) (member : Membership params c aux.path aux.pos) :
    JoinSplitStatement params pub aux := by
  have hb := hashBindings hc bindings
  have mem := (membership_iff hc).1 member
  simp only [View.Encodes, JoinSplitPrimaryInput.encoding, List.cons.injEq, and_true] at enc
  obtain ⟨⟨elo, ehi, enf1, enf2, ecmx1, ecmx2⟩, -, evnet⟩ := enc
  have fin : ∀ i : Fin 2, InputFacts params.sinsemillaS params.noteCommitQ params.noteCommitR
      params.nullifierK (IronwoodJoinSplit.intermediate c).«nk»
      (IronwoodJoinSplit.intermediate c).«ivk_ext» (IronwoodJoinSplit.intermediate c).«ivk_int»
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
      d.ak = (IronwoodJoinSplit.intermediate c).«ak_P».1
      ∧ d.nk = (IronwoodJoinSplit.intermediate c).«nk»
      ∧ d.ivkExt = (IronwoodJoinSplit.intermediate c).«ivk_ext»
      ∧ d.ivkInt = (IronwoodJoinSplit.intermediate c).«ivk_int»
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

/-- **Soundness of the IronwoodJoinSplit circuit.** The witnesses of every assignment
that satisfies the circuit, and whose bound cells the binary circuit constrains with
some paths and positions, hold an auxiliary input with those paths and positions that,
with any primary input that its public inputs encode, satisfies the IronwoodJoinSplit
statement. -/
theorem joinSplit_sound {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {c : IronwoodJoinSplit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hc : IronwoodJoinSplit c instances)
    (bindings : Blake2bBindings c) {path : Vector (Vector MerkleRehash 32) 2}
    {pos : Vector (Fin (2 ^ 32)) 2} (member : Membership params c path pos) :
    ∃ aux : JoinSplitAuxiliaryInput, (view c instances).Decodes aux ∧ aux.path = path
      ∧ aux.pos = pos ∧ ∀ pub : JoinSplitPrimaryInput, (view c instances).Encodes pub →
        JoinSplitStatement params pub aux := by
  obtain ⟨aux, dec, rfl, rfl⟩ := exists_aux (wellTyped hc bindings) path pos
  exact ⟨aux, dec, rfl, rfl, fun pub enc =>
    statement_of_decodes (constants gens) q_nsmul hc enc dec bindings member⟩

/-- A primary and an auxiliary input that the circuit accepts satisfy the
IronwoodJoinSplit statement. -/
theorem Accepts.statement {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {pub : JoinSplitPrimaryInput}
    {aux : JoinSplitAuxiliaryInput} (h : Accepts params pub aux) :
    JoinSplitStatement params pub aux := by
  obtain ⟨c, instances, hc, enc, dec, bindings, member⟩ := h
  exact statement_of_decodes (constants gens) q_nsmul hc enc dec bindings member

/-- **Completeness of the IronwoodJoinSplit circuit.** The circuit accepts a primary and
an auxiliary input that satisfy the IronwoodJoinSplit statement. -/
theorem Accepts.of_statement {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {pub : JoinSplitPrimaryInput}
    {aux : JoinSplitAuxiliaryInput} (h : JoinSplitStatement params pub aux) :
    Accepts params pub aux :=
  complete (constants gens) q_nsmul h

/-- The circuit accepts exactly the inputs that satisfy the IronwoodJoinSplit
statement. -/
theorem accepts_iff {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {pub : JoinSplitPrimaryInput}
    {aux : JoinSplitAuxiliaryInput} :
    Accepts params pub aux ↔ JoinSplitStatement params pub aux :=
  ⟨Accepts.statement gens, Accepts.of_statement gens⟩

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms joinSplit_sound Accepts.statement Accepts.of_statement accepts_iff

end Orchard.Circuit.IronwoodRecovery
