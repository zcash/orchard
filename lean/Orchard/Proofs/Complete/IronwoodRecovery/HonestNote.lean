module

public import Orchard.Proofs.Complete.IronwoodRecovery.Digest
public import Orchard.Proofs.Complete.IronwoodRecovery.Honest
public import Orchard.Proofs.Complete.IronwoodRecovery.Note
public import Orchard.Proofs.Complete.IronwoodRecovery.NoteValues
public import Orchard.Proofs.IronwoodRecovery.Constants
public import Orchard.Proofs.Sound.IronwoodRecovery.NoteBits

/-!
# The cells of a note of an honest prover

`NoteCells.Honest` says what the cells of a note hold that the declared values of the
circuit read, and `note_honest` gives cells that are valid and honest for a note whose
commitment is a point.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec
open Halo2.Gadgets.Ecc.CompleteCurve ReductionChip CompleteCurveChip

/-- The cells of a note hold the seed `rseed`, the encoding of the note of `g_d`,
`pk_d`, the value, `ρ`, and `ψ`, and the two digests of `PRF^expand_rseed`. -/
structure NoteCells.Honest (n : NoteCells) (rseed : List Bool) (gd pkd : Point) (val : ℕ)
    (rho psi : Fp) : Prop where
  nib : ∀ j < 64, n.nib j = nibbleCell rseed j
  word : ∀ i, n.word i
    = ((Reduction.word (noteInt (coords gd) (coords pkd) val rho.val psi.val) i : ℕ) : Fp)
  digPsi : ∀ i, n.digPsi i
    = ((Reduction.word (prfExpand rseed (byte 0x09 ++ i2lebsp 256 rho.val)) i : ℕ) : Fp)
  digRcm : ∀ i, n.digRcm i
    = ((Reduction.word (prfExpand rseed
        (byte 0x0B ++ noteRepr gd pkd val (i2lebsp 256 rho.val) psi)) i : ℕ) : Fp)

/-- A limb of an integer past its last one is zero. -/
theorem word_of_lt {N k i : ℕ} (h : N < 2 ^ (64 * k)) (hi : k ≤ i) : Reduction.word N i = 0 := by
  unfold Reduction.word
  rw [Nat.div_eq_of_lt (lt_of_lt_of_le h (Nat.pow_le_pow_right (by norm_num) (by omega)))]
  rfl

/-- A base field element is below `2^255`. -/
theorem val_lt_255 (x : Fp) : x.val < 2 ^ 255 :=
  lt_trans (ZMod.val_lt x) (by unfold p; norm_num)

/-- Bit cells that hold the bits of an integer are Boolean, and pack its limbs. -/
theorem bits_valid {f : ℕ → Fp} {X : ℕ} (hf : ∀ i, f i = bitCell X i) :
    (∀ i, f i * (f i - 1) = 0)
      ∧ (∀ k, ((Reduction.word X k : ℕ) : Fp)
        = ∑ i ∈ Finset.range 64, f (64 * k + i) * ((2 ^ i : ℕ) : Fp))
      ∧ ((Reduction.word X 0 : ℕ) : Fp) = ∑ i ∈ Finset.range 64, f i * ((2 ^ i : ℕ) : Fp) := by
  have e : f = bitCell X := funext hf
  subst e
  refine ⟨fun i => bitCell_bool X i, fun k => word_pack X k, ?_⟩
  rw [word_pack X 0]
  refine Finset.sum_congr rfl fun i _ => ?_
  rw [Nat.mul_zero, Nat.zero_add]

/-- The 255 bits of an integer from bit `o`, when they are those of a base field
element, are its bit cells. -/
theorem xbits_eq {N o : ℕ} {x : Fp} (h : ∀ i < 255, N.testBit (o + i) = x.val.testBit i)
    (i : ℕ) : (if i < 255 then bitCell N (o + i) else 0) = bitCell x.val i := by
  unfold bitCell
  split_ifs with hi
  · rw [h i hi]
  · rw [Nat.testBit_lt_two_pow (lt_of_lt_of_le (val_lt_255 x)
      (Nat.pow_le_pow_right (by norm_num) (by omega)))]
    simp

/-- The bits of the lowest limb of an integer, with the first given apart, are its bit
cells. -/
theorem ybits_eq {N o y : ℕ} (h : N.testBit o = y.testBit 0) (i : ℕ) :
    (if i = 0 then bitCell N o else bitCell y i) = bitCell y i := by
  split_ifs with hi
  · subst hi
    unfold bitCell
    rw [h]
  · rfl

/-- The nibbles that the hashes of a note take: the 64 of `rseed`, then those of the
words of the note `N`. -/
def noteNib (rseed : List Bool) (N j : ℕ) : Fp :=
  if j < 64 then nibbleCell rseed j else nibOf (Reduction.word N) (j - 64)

/-- A nibble that the hashes of a note take is a nibble. -/
theorem noteNib_below (rseed : List Bool) (N j : ℕ) : Below 16 (noteNib rseed N j) := by
  unfold noteNib
  split_ifs
  · exact nibbleCell_below _ _
  · exact nibOf_below _ _

/-- The honest partial words pack the nibbles of the note into its words. -/
theorem noteNib_pack (rseed : List Bool) (N : ℕ) :
    PackRows 64 (noteNib rseed N) (fun g => ((Reduction.word N g : ℕ) : Fp))
      (packed 64 (noteNib rseed N)) := by
  refine packed_rows fun g => ?_
  rw [nibOf_pack (w := Reduction.word N) (g := g) (Reduction.word_lt N g)]
  refine Finset.sum_congr rfl fun j _ => ?_
  unfold noteNib
  rw [ite_eq_right (by omega), show 64 + 16 * g + j - 64 = 16 * g + j by omega]

set_option exponentiation.threshold 1088 in
/-- For a note whose commitment is a point, there are valid cells that hold it. -/
theorem note_honest {params : JoinSplitParams} (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {rseed : List Bool} {gd pkd cm : Point} {val : ℕ}
    {rho psi : Fp} (hval : val < 2 ^ 64) (hpsi : psi = hPsi rseed (i2lebsp 256 rho.val))
    (hcm : noteCommit params.toParams (hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi))
      gd pkd val rho psi = some cm) :
    ∃ n : NoteCells, n.Valid (coords gd) (coords pkd) (coords cm) params.noteCommitQ
      ∧ n.Honest rseed gd pkd val rho psi := by
  have _ := hval
  have hmaxw : ∀ i < 4, baseMaxWords i < 2 ^ 64 := fun i hi => (baseMaxWords_limbs i hi).2
  -- The digests and their reductions.
  have hv : psi.val = prfExpand rseed (byte 0x09 ++ i2lebsp 256 rho.val) % p := by
    rw [hpsi]
    exact ZMod.val_natCast _ _
  obtain ⟨qp, cp', kp, kp', hpsiRed⟩ := reduce_base_honest
    (prfExpand_lt rseed (byte 0x09 ++ i2lebsp 256 rho.val))
  have hN := noteInt_lt (gd := coords gd) (pkd := coords pkd) (v := val) (rho := rho.val)
    (psi := psi.val)
  have epsi : (fun i => ((Reduction.word
        (prfExpand rseed (byte 0x09 ++ i2lebsp 256 rho.val) % p) i : ℕ) : Fp))
      = fun i => ((Reduction.word
        (noteInt (coords gd) (coords pkd) val rho.val psi.val) (13 + i) : ℕ) : Fp) := by
    funext i
    refine congrArg (Nat.cast : ℕ → Fp) ?_
    rw [← hv]
    by_cases hi : i < 4
    · exact (noteInt_psi hi).symm
    · rw [word_of_lt (k := 4) (lt_trans (val_lt_255 psi) (by norm_num)) (by omega),
        word_of_lt (k := 17) hN (by omega)]
  rw [epsi] at hpsiRed
  obtain ⟨qs, cs, ks, ks', hrcmRed⟩ := reduce_scalar_honest
    (prfExpand_lt rseed (byte 0x0B ++ noteRepr gd pkd val (i2lebsp 256 rho.val) psi))
  have er : prfExpand rseed (byte 0x0B ++ noteRepr gd pkd val (i2lebsp 256 rho.val) psi) % q
      = hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi) := rfl
  rw [er] at hrcmRed
  have hr : hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi) < 2 ^ 256 :=
    er ▸ lt_trans (Nat.mod_lt _ (by unfold Halo2.Gadgets.Pasta.q; norm_num))
      (by unfold Halo2.Gadgets.Pasta.q; norm_num)
  -- The limbs of `ρ`.
  obtain ⟨rc, rk, hrho⟩ := Reduction.RequireBaseWords.complete
    (w := fun k => Reduction.word (noteInt (coords gd) (coords pkd) val rho.val psi.val) (9 + k))
    (fun i _ => Reduction.word_lt _ _) hmaxw value_baseMaxWords (by
      rw [Reduction.value_congr (w' := Reduction.word rho.val) fun i hi => noteInt_rho hi,
        Reduction.value_word_of_lt (lt_trans (val_lt_255 rho) (by norm_num))]
      exact ZMod.val_lt rho)
  -- The commitment.
  unfold noteCommit Sinsemilla.commit at hcm
  obtain ⟨H, hH, hcmEq⟩ := Option.map_eq_some_iff.mp hcm
  rw [noteCommit_message_eq] at hH
  have hs := sinsemilla_honest consts.fullGeneratorTable hH
    (bit := fun m => bitCell (noteInt (coords gd) (coords pkd) val rho.val psi.val)
      (noteIndex m)) (fun i hi => by
        rw [List.length_map, List.length_range] at hi
        rw [getD_map_range _ _ hi]
        unfold bitCell
        rw [noteInt_testBit (by unfold noteIndex; split_ifs <;> omega)])
  simp only [List.length_map, List.length_range] at hs
  obtain ⟨cWord, cGen, cAcc, cSum, cD, cInv, hhash, hacc⟩ := hs
  obtain ⟨cPt, cRacc, cInd, ca, cb, cc, hmul, hadd⟩ :=
    blind_honest consts.noteCommitR_ne (order _) consts.noteCommitR hr H
  rw [hcmEq, ← hacc] at hadd
  -- The coordinates of the two points.
  obtain ⟨gxc, gxk, hgdx⟩ := Reduction.BaseWords.complete (coords gd).1 hmaxw value_baseMaxWords
  obtain ⟨gyc, gyk, hgdy⟩ := Reduction.BaseWords.complete (coords gd).2 hmaxw value_baseMaxWords
  obtain ⟨pxc, pxk, hpkdx⟩ :=
    Reduction.BaseWords.complete (coords pkd).1 hmaxw value_baseMaxWords
  obtain ⟨pyc, pyk, hpkdy⟩ :=
    Reduction.BaseWords.complete (coords pkd).2 hmaxw value_baseMaxWords
  have hgx : ∀ i, (if i < 255
      then bitCell (noteInt (coords gd) (coords pkd) val rho.val psi.val) i else 0)
      = bitCell (coords gd).1.val i := fun i => by
    have h := xbits_eq (N := noteInt (coords gd) (coords pkd) val rho.val psi.val) (o := 0)
      (x := (coords gd).1) (fun i hi => by
        rw [noteInt_testBit (by omega), Nat.zero_add]
        unfold noteBit
        rw [ite_eq_left hi]) i
    rwa [Nat.zero_add] at h
  have hgy := ybits_eq (N := noteInt (coords gd) (coords pkd) val rho.val psi.val) (o := 255)
    (y := (coords gd).2.val) (by
      rw [noteInt_testBit (by norm_num)]
      unfold noteBit
      rw [ite_eq_right (by norm_num), ite_eq_left (by norm_num)])
  have hpx := xbits_eq (N := noteInt (coords gd) (coords pkd) val rho.val psi.val) (o := 256)
    (x := (coords pkd).1) (fun i hi => by
      rw [noteInt_testBit (by omega)]
      unfold noteBit
      rw [ite_eq_right (by omega), ite_eq_right (by omega), ite_eq_left (by omega),
        Nat.add_sub_cancel_left])
  have hpy := ybits_eq (N := noteInt (coords gd) (coords pkd) val rho.val psi.val) (o := 511)
    (y := (coords pkd).2.val) (by
      rw [noteInt_testBit (by norm_num)]
      unfold noteBit
      rw [ite_eq_right (by norm_num), ite_eq_right (by norm_num), ite_eq_right (by norm_num),
        ite_eq_left (by norm_num)])
  obtain ⟨gxbB, gxbP, -⟩ := bits_valid hgx
  obtain ⟨gybB, -, gybP⟩ := bits_valid hgy
  obtain ⟨pxbB, pxbP, -⟩ := bits_valid hpx
  obtain ⟨pybB, -, pybP⟩ := bits_valid hpy
  refine ⟨
    { nib := noteNib rseed (noteInt (coords gd) (coords pkd) val rho.val psi.val)
      word := fun i =>
        ((Reduction.word (noteInt (coords gd) (coords pkd) val rho.val psi.val) i : ℕ) : Fp)
      pk := packed 64 (noteNib rseed (noteInt (coords gd) (coords pkd) val rho.val psi.val))
      digPsi := fun i =>
        ((Reduction.word (prfExpand rseed (byte 0x09 ++ i2lebsp 256 rho.val)) i : ℕ) : Fp)
      digRcm := fun i => ((Reduction.word (prfExpand rseed
        (byte 0x0B ++ noteRepr gd pkd val (i2lebsp 256 rho.val) psi)) i : ℕ) : Fp)
      qp := qp, cp' := cp', kp := kp, kp' := kp', qs := qs
      rs := fun i => ((Reduction.word
        (hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi)) i : ℕ) : Fp)
      cs := cs, ks := ks, ks' := ks', rc := rc, rk := rk
      nb := bitCell (noteInt (coords gd) (coords pkd) val rho.val psi.val)
      rb := bitCell (hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi))
      cWord := cWord, cGen := cGen, cAcc := cAcc, cSum := cSum, cD := cD, cInv := cInv
      cPt := cPt, cRacc := cRacc, cInd := cInd, ca := ca, cb := cb, cc := cc
      gxl := fun i => ((Reduction.word (coords gd).1.val i : ℕ) : Fp)
      gxc := gxc, gxk := gxk
      gyl := fun i => ((Reduction.word (coords gd).2.val i : ℕ) : Fp)
      gyc := gyc, gyk := gyk, gyb := bitCell (coords gd).2.val
      pxl := fun i => ((Reduction.word (coords pkd).1.val i : ℕ) : Fp)
      pxc := pxc, pxk := pxk
      pyl := fun i => ((Reduction.word (coords pkd).2.val i : ℕ) : Fp)
      pyc := pyc, pyk := pyk, pyb := bitCell (coords pkd).2.val },
    { nib := fun j _ => noteNib_below _ _ j
      pack := noteNib_pack _ _
      psiRed := hpsiRed
      rcmRed := hrcmRed
      rhoWords := hrho
      nb := fun i => bitCell_bool _ i
      np := fun k _ => word_pack _ k
      rb := fun i => bitCell_bool _ i
      rp := fun k _ => word_pack _ k
      hQ := consts.noteCommitQ_ne
      hq := consts.noteCommitQ
      hash := hhash
      cMul := hmul
      cAdd := hadd
      gdx := hgdx
      gxb := gxbB
      gxp := fun k _ => gxbP k
      gdy := hgdy
      gyb := gybB
      gyp := gybP
      pkdx := hpkdx
      pxb := pxbB
      pxp := fun k _ => pxbP k
      pkdy := hpkdy
      pyb := pybB
      pyp := pybP },
    { nib := fun j hj => ite_eq_left hj
      word := fun _ => rfl
      digPsi := fun _ => rfl
      digRcm := fun _ => rfl }⟩

end Orchard.Circuit.IronwoodRecovery
