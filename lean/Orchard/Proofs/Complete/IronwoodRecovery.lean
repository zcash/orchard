module

public import Orchard.Proofs.Complete.IronwoodRecovery.Bindings
public import Orchard.Proofs.Complete.IronwoodRecovery.HonestInput
public import Orchard.Proofs.Complete.IronwoodRecovery.HonestKeys
public import Orchard.Proofs.Complete.IronwoodRecovery.HonestOutput
public import Orchard.Proofs.Complete.IronwoodRecovery.Reads
public import Orchard.Proofs.Sound.IronwoodRecovery.Statement

/-!
# The IronwoodJoinSplit circuit is complete

`complete`: for every primary and auxiliary input that satisfy
`Orchard.Spec.JoinSplitStatement`, there are cells that satisfy the constraints of the
circuit, whose declared values are the two inputs, and for which the two relations that
the binary circuit constrains, `Blake2bBindings` and `Membership`, hold.

The cells are those of an honest prover: `keys_honest`, `input_honest`, and
`output_honest` give what the cells of each namespace are made of, and
`IronwoodJoinSplit.cells` builds the cells from that. The public inputs are
`instancesOf`, the encoding of the primary input. The statement has no exceptional
case to exclude: every addition of the circuit is complete.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-! ## Byte sequences and hashes -/

/-- Bit `t` of the integer of a bit sequence is its element `t`. -/
theorem testBit_lebs2ip : ∀ (L : List Bool) (t : ℕ), (lebs2ip L).testBit t = L.getD t false
  | [], t => by simp [lebs2ip]
  | b :: bs, 0 => by
    rw [Sinsemilla.lebs2ip_cons, Nat.testBit_zero]
    cases b <;> simp
  | b :: bs, t + 1 => by
    rw [Sinsemilla.lebs2ip_cons, Nat.testBit_succ, List.getD_cons_succ, ← testBit_lebs2ip bs t]
    congr 1
    cases b <;> simp
    omega

/-- The nibbles of a sequence of 32 bytes determine it. -/
theorem Nibbles.unique {b b' : Vector Bool 256} {cells : Vector Fp 64} (h : Nibbles b cells)
    (h' : Nibbles b' cells) : b = b' := by
  have hp : (16 : ℕ) < p := by unfold p; norm_num
  have e : ∀ k < 64, lebs2ip ((b.toList.drop (4 * k)).take 4)
      = lebs2ip ((b'.toList.drop (4 * k)).take 4) := fun k hk =>
    natCast_inj_of_lt (lt_trans (lebs2ip_lt _ 4 (by simp)) hp)
      (lt_trans (lebs2ip_lt _ 4 (by simp)) hp) ((h ⟨k, hk⟩).symm.trans (h' ⟨k, hk⟩))
  have bit : ∀ (c : Vector Bool 256) (i : ℕ) (hi : i < 256),
      (lebs2ip ((c.toList.drop (4 * (i / 4))).take 4)).testBit (i % 4) = c[i] := by
    intro c i hi
    rw [testBit_lebs2ip, List.getD_eq_getElem?_getD, List.getElem?_take,
      ite_eq_left (Nat.mod_lt _ (by norm_num)), List.getElem?_drop, Nat.div_add_mod]
    simp [hi]
  ext i hi
  rw [← bit b i hi, ← bit b' i hi, e (i / 4) (by omega)]

/-- Cells that hold the limbs of an integer below `2^512` hold it as a hash. -/
theorem isBLAKE2bHash_word {cells : Vector Fp 8} {H : ℕ} (hH : H < 2 ^ (64 * 8))
    (h : ∀ i < 8, cellsOf cells i = ((Reduction.word H i : ℕ) : Fp)) : IsBLAKE2bHash cells H :=
  ⟨Reduction.word H, fun i hi => ⟨h i hi, Reduction.word_lt H i⟩, Reduction.value_word_of_lt hH⟩

set_option exponentiation.threshold 512 in
/-- `PRF^expand` has eight limbs. -/
theorem prfExpand_lt' (key t : List Bool) : prfExpand key t < 2 ^ (64 * 8) := prfExpand_lt key t

/-- The byte sequence of the limbs of cells that hold the limbs of an integer below
`2^256` is that of the integer. -/
theorem wordsBits_word {x : ℕ → Fp} {w : ℕ → ℕ} {N : ℕ} (hN : N < 2 ^ (64 * 4))
    (hw : Reduction.Limbs 4 x w) (hx : ∀ i < 4, x i = ((Reduction.word N i : ℕ) : Fp)) :
    wordsBits 4 w = i2lebsp 256 N := by
  have e : ∀ i < 4, w i = Reduction.word N i :=
    Reduction.Limbs.unique hw fun i hi => ⟨hx i hi, Reduction.word_lt N i⟩
  rw [wordsBits_four fun i hi => (hw i hi).2, Reduction.value_congr e,
    Reduction.value_word_of_lt hN]

/-- The hashes of a note whose cells are those of an honest prover are those of the
specification. -/
theorem NoteReads.bindings {n : NoteCells} {rseedCells : Vector Fp 64}
    {noterepr : Vector Fp 17} {psiHash rcmHash : Vector Fp 8}
    (hr : NoteReads n rseedCells noterepr psiHash rcmHash) {rseed : Vector Bool 256}
    {gd pkd : Point} {val : ℕ} {rho psi : Fp} (hn : n.Honest rseed.toList gd pkd val rho psi) :
    NoteHashBindings rseedCells noterepr psiHash rcmHash := by
  have hseed : Nibbles rseed rseedCells := fun k => by
    rw [hr.rseed]
    exact hn.nib k k.2
  have words : ∀ {w : ℕ → ℕ}, Reduction.Limbs 17 (cellsOf noterepr) w → ∀ i < 17,
      w i = Reduction.word (noteInt (coords gd) (coords pkd) val rho.val psi.val) i :=
    fun hw => Reduction.Limbs.unique hw fun i hi =>
      ⟨by rw [hr.noterepr i hi, hn.word], Reduction.word_lt _ _⟩
  constructor
  · intro bytes w hb hw
    obtain rfl : bytes = rseed := Nibbles.unique hb hseed
    have e : wordsBits 4 (fun i => w (9 + i)) = i2lebsp 256 rho.val := by
      rw [wordsBits_four fun i hi => (hw (9 + i) (by omega)).2,
        Reduction.value_congr (w' := Reduction.word rho.val) fun i hi => by
          rw [words hw (9 + i) (by omega), noteInt_rho hi],
        Reduction.value_word_of_lt (n := 4) (val_lt_pow rho)]
    rw [e]
    exact isBLAKE2bHash_word (prfExpand_lt' _ _) fun i hi => by
      rw [hr.psiHash i hi]
      exact hn.digPsi i
  · intro bytes w hb hw
    obtain rfl : bytes = rseed := Nibbles.unique hb hseed
    have e : wordsBits 17 w = noteRepr gd pkd val (i2lebsp 256 rho.val) psi := by
      rw [wordsBits_eq, noteRepr_eq]
      refine List.map_congr_left fun k hk => ?_
      have hk' : k < 1088 := List.mem_range.1 hk
      unfold limbBit
      rw [words hw (k / 64) (by omega), testBit_word _ _ (Nat.mod_lt _ (by norm_num)),
        Nat.div_add_mod, noteInt_testBit hk']
    rw [e]
    exact isBLAKE2bHash_word (prfExpand_lt' _ _) fun i hi => by
      rw [hr.rcmHash i hi]
      exact hn.digRcm i

/-! ## The cells of an honest prover -/

/-- The public inputs of a primary input: its encoding, by column and row. -/
def instancesOf (pub : JoinSplitPrimaryInput) (col row : ℕ) : Fp :=
  (pub.encoding.getD col []).getD row 0

/-- The two cells that hold a hash of the rehashed tree. -/
def rehashCells (X : MerkleRehash) : Fp × Fp :=
  (((X.val % 2 ^ 128 : ℕ) : Fp), ((X.val / 2 ^ 128 : ℕ) : Fp))

variable {params : JoinSplitParams} {pub : JoinSplitPrimaryInput}
  {aux : JoinSplitAuxiliaryInput} {d : JoinSplitDerived}

/-- The cells of an input of a statement that holds. -/
theorem input_cells (consts : Constants params) (order : ∀ P : Point, q • P = 0)
    (h : JoinSplitConditions params pub aux d) {k : KeyCells}
    (ek : k.Honest aux.sk.toList d.ak d.nk d.ivkExt d.ivkInt) (i : Fin 2) :
    ∃ v : InputCells,
      v.Valid k.nk k.ext.1 k.int.1 params.noteCommitQ pub.nfOld[i]
          (instancesOf pub 0 0, instancesOf pub 0 1)
        ∧ v.Honest aux.rseedOld[i].toList aux.gdOld[i] (pkdOld aux d i) d.cmOld[i] aux.vOld[i]
          aux.rhoOld[i] (psiOld aux i) aux.internal[i]
          (rehashCells (rehashedRoot params aux.path[i] aux.pos[i]
            (params.rehashLeaf (extract d.cmOld[i]) aux.rhoOld[i]))) := by
  refine input_honest consts order (ivk := ivk aux d i) aux.gdOld[i].2 ?_ rfl aux.vOld[i].isLt
    rfl (h.oldNoteCommitment i) ?_ ?_
  · unfold ivk
    rw [ek.ext, ek.int]
  · rw [ek.nk]
    exact h.nullifier i
  · rcases h.merklePath i with hv | hr
    · left
      simp [hv]
    · right
      rw [hr]
      rfl

/-- The cells of an output of a statement that holds. -/
theorem output_cells (consts : Constants params) (order : ∀ P : Point, q • P = 0)
    (h : JoinSplitConditions params pub aux d) (j : Fin 2) :
    ∃ v : OutputCells, v.Valid pub.nfOld[j] params.noteCommitQ pub.cmxNew[j]
      ∧ v.Honest aux.rseedNew[j].toList aux.gdNew[j] aux.pkdNew[j] aux.vNew[j] pub.nfOld[j]
        (psiNew pub aux j) := by
  obtain ⟨cm, hcm, hx⟩ := Option.map_eq_some_iff.mp (h.newNoteCommitment j)
  exact output_honest consts order aux.gdNew[j].2 aux.vNew[j].isLt rfl hcm hx.symm

/-! ## Completeness -/

-- The declared values are read through vectors of up to 64 cells.
set_option maxRecDepth 8000 in
/-- **Completeness of the IronwoodJoinSplit circuit.** For every primary and auxiliary
input that satisfy the statement, there are cells that satisfy the constraints of the
circuit and that hold them, for which the hashes and the roots that the binary circuit
constrains are those of the specification. -/
theorem complete (consts : Constants params) (order : ∀ P : Point, q • P = 0)
    (h : JoinSplitStatement params pub aux) :
    ∃ (c : IronwoodJoinSplit.Cells Fp) (instances : ℕ → ℕ → Fp),
      IronwoodJoinSplit c instances ∧ (view c instances).Encodes pub
        ∧ (view c instances).Decodes aux
        ∧ Blake2bBindings c ∧ Membership params c aux.path aux.pos := by
  obtain ⟨d, h⟩ := h
  obtain ⟨k, hk, ek⟩ := keys_honest consts order h.spendValidatingKey h.ak h.nk h.ivkExt h.ivkInt
    h.ivkExtNonzero h.ivkIntNonzero
  obtain ⟨i0, hi0, ei0⟩ := input_cells consts order h ek 0
  obtain ⟨i1, hi1, ei1⟩ := input_cells consts order h ek 1
  obtain ⟨o0, ho0, eo0⟩ := output_cells consts order h 0
  obtain ⟨o1, ho1, eo1⟩ := output_cells consts order h 1
  have w0 : i0.note.word 8 = ((aux.vOld[0].val : ℕ) : Fp) := by
    rw [ei0.note.word]
    exact congrArg (Nat.cast : ℕ → Fp) (noteInt_value aux.vOld[0].isLt)
  have w1 : i1.note.word 8 = ((aux.vOld[1].val : ℕ) : Fp) := by
    rw [ei1.note.word]
    exact congrArg (Nat.cast : ℕ → Fp) (noteInt_value aux.vOld[1].isLt)
  have x0 : o0.note.word 8 = ((aux.vNew[0].val : ℕ) : Fp) := by
    rw [eo0.note.word]
    exact congrArg (Nat.cast : ℕ → Fp) (noteInt_value aux.vNew[0].isLt)
  have x1 : o1.note.word 8 = ((aux.vNew[1].val : ℕ) : Fp) := by
    rw [eo1.note.word]
    exact congrArg (Nat.cast : ℕ → Fp) (noteInt_value aux.vNew[1].isLt)
  obtain ⟨s1, hs1⟩ : ∃ s1 : Fp, s1 = i0.note.word 8 - o0.note.word 8 := ⟨_, rfl⟩
  obtain ⟨s2, hs2⟩ : ∃ s2 : Fp, s2 = s1 + i1.note.word 8 - o1.note.word 8 := ⟨_, rfl⟩
  obtain ⟨s3, hs3⟩ : ∃ s3 : Fp, s3 = s2 + ((2 ^ 63 : ℕ) : Fp) := ⟨_, rfl⟩
  have hbal : s2 = ((pub.vNet : ℤ) : Fp) := by
    have e : (pub.vNet : ℤ) = (aux.vOld[0].val : ℤ) + (aux.vOld[1].val : ℤ)
        - (aux.vNew[0].val : ℤ) - (aux.vNew[1].val : ℤ) := by
      have := h.balance
      omega
    rw [hs2, hs1, w0, w1, x0, x1, e]
    push_cast
    ring
  have hrange : Below (2 ^ 64) s3 := by
    obtain ⟨lo, hi⟩ := pub.vNet.2
    obtain ⟨m, hm⟩ := Int.eq_ofNat_of_zero_le (by omega : (0 : ℤ) ≤ (pub.vNet : ℤ) + 2 ^ 63)
    refine ⟨m, by omega, ?_⟩
    have e := congrArg (Int.cast : ℤ → Fp) hm
    simp only [Int.cast_natCast] at e
    rw [hs3, hbal, ← e]
    push_cast
    ring
  obtain ⟨V, hVdef⟩ : ∃ V : CircuitCells, V = ⟨k, i0, i1, o0, o1, s1, s2, s3⟩ := ⟨_, rfl⟩
  have hV : V.Valid params.commitIvkQ params.noteCommitQ (instancesOf pub) := by
    subst hVdef
    exact
      { keys := hk
        in0 := hi0
        in1 := hi1
        out0 := by
          rw [hi0.nfPub]
          exact ho0
        out1 := by
          rw [hi1.nfPub]
          exact ho1
        vIn0 := ⟨_, aux.vOld[0].isLt, w0⟩
        vIn1 := ⟨_, aux.vOld[1].isLt, w1⟩
        vOut0 := ⟨_, aux.vNew[0].isLt, x0⟩
        vOut1 := ⟨_, aux.vNew[1].isLt, x1⟩
        s1 := hs1
        s2 := hs2
        s3 := hs3
        range := hrange
        balance := hbal }
  have hsk : Nibbles aux.sk (view (IronwoodJoinSplit.cells V) (instancesOf pub)).witness.«sk» :=
    fun kk => by
      rw [view_sk]
      subst hVdef
      exact ek.skNib kk kk.2
  have r0 := view_input1_reads V (instancesOf pub)
  have r1 := view_input2_reads V (instancesOf pub)
  have t0 := view_output1_reads V (instancesOf pub)
  have t1 := view_output2_reads V (instancesOf pub)
  have hc := IronwoodJoinSplit.cells_constraints hV
  have dec : (view (IronwoodJoinSplit.cells V) (instancesOf pub)).Decodes aux :=
      { sk := hsk
        rseedOld := fun i => by
          subst hVdef
          fin_cases i
          · exact fun kk => (r0.rseed kk).trans (ei0.note.nib kk kk.2)
          · exact fun kk => (r1.rseed kk).trans (ei1.note.nib kk kk.2)
        internal := fun i => by
          subst hVdef
          fin_cases i
          · exact ei0.internal
          · exact ei1.internal
        gdOld := fun i => by
          subst hVdef
          fin_cases i
          · exact ei0.gd
          · exact ei1.gd
        vOld := fun i => by
          subst hVdef
          fin_cases i
          · exact w0
          · exact w1
        rhoOld := fun i => by
          subst hVdef
          fin_cases i
          · exact ei0.rho
          · exact ei1.rho
        gdNew := fun j => by
          subst hVdef
          fin_cases j
          · exact eo0.gd
          · exact eo1.gd
        pkdNew := fun j => by
          subst hVdef
          fin_cases j
          · exact eo0.pkd
          · exact eo1.pkd
        vNew := fun j => by
          subst hVdef
          fin_cases j
          · exact x0
          · exact x1
        rseedNew := fun j => by
          subst hVdef
          fin_cases j
          · exact fun kk => (t0.rseed kk).trans (eo0.note.nib kk kk.2)
          · exact fun kk => (t1.rseed kk).trans (eo1.note.nib kk kk.2) }
  have hb : HashBindings (view (IronwoodJoinSplit.cells V) (instancesOf pub))
      (akWords (IronwoodJoinSplit.cells V)) (nkWords (IronwoodJoinSplit.cells V)) := by
    have hr : hRivkLegacy aux.sk.toList < 2 ^ (64 * 4) :=
      lt_trans (Nat.mod_lt _ (by unfold q; norm_num)) (by unfold q; norm_num)
    exact
      { ask := fun sk' hs => by
          obtain rfl : sk' = aux.sk := Nibbles.unique hs hsk
          exact isBLAKE2bHash_word (prfExpand_lt' _ _) fun i hi => by
            rw [view_dAsk V _ hi]
            subst hVdef
            exact ek.dAsk i
        nk := fun sk' hs => by
          obtain rfl : sk' = aux.sk := Nibbles.unique hs hsk
          exact isBLAKE2bHash_word (prfExpand_lt' _ _) fun i hi => by
            rw [view_dNk V _ hi]
            subst hVdef
            exact ek.dNk i
        rivkExt := fun sk' hs => by
          obtain rfl : sk' = aux.sk := Nibbles.unique hs hsk
          exact isBLAKE2bHash_word (prfExpand_lt' _ _) fun i hi => by
            rw [view_dRivk V _ hi]
            subst hVdef
            exact ek.dRivk i
        rivkInt := fun wr wa wn hwr hwa hwn => by
          rw [wordsBits_word hr hwr fun i hi => by
              rw [view_rivkExt V _ hi]
              subst hVdef
              exact ek.rr i,
            wordsBits_word (val_lt_pow d.ak) hwa fun i hi => by
              rw [akWords_cells V hi]
              subst hVdef
              exact ek.akl i,
            wordsBits_word (val_lt_pow d.nk) hwn fun i hi => by
              rw [nkWords_cells V hi]
              subst hVdef
              exact ek.rn i]
          exact isBLAKE2bHash_word (prfExpand_lt' _ _) fun i hi => by
            rw [view_dInt V _ hi]
            subst hVdef
            exact ek.dInt i
        input := fun i => by
          subst hVdef
          fin_cases i
          · exact r0.bindings ei0.note
          · exact r1.bindings ei1.note
        output := fun j => by
          subst hVdef
          fin_cases j
          · exact t0.bindings eo0.note
          · exact t1.bindings eo1.note }
  refine ⟨IronwoodJoinSplit.cells V, instancesOf pub, hc, rfl, dec,
    blake2bBindings hc hb dec ?_ ?_ ?_ ?_ ?_, (membership_iff hc).2 fun i => ?_⟩
  · intro kk hkk
    subst hVdef
    exact noteHashRegion_nibble hi0.note.nib _ (by omega)
  · intro kk hkk
    subst hVdef
    exact noteHashRegion_nibble hi1.note.nib _ (by omega)
  · intro kk hkk
    subst hVdef
    exact noteHashRegion_nibble ho0.note.nib _ (by omega)
  · intro kk hkk
    subst hVdef
    exact noteHashRegion_nibble ho1.note.nib _ (by omega)
  · intro ii hii tt htt
    subst hVdef
    exact internalRivkRegion_nibble hk.enc _ (by omega)
  · subst hVdef
    fin_cases i
    · change IsRehash i0.root (rehashedRoot params aux.path[0] aux.pos[0]
        (params.rehashLeaf i0.cm.1 i0.rho))
      rw [ei0.root, ei0.cm, ei0.rho]
      rfl
    · change IsRehash i1.root (rehashedRoot params aux.path[1] aux.pos[1]
        (params.rehashLeaf i1.cm.1 i1.rho))
      rw [ei1.root, ei1.cm, ei1.rho]
      rfl

end Orchard.Circuit.IronwoodRecovery
