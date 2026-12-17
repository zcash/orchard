module

public import Orchard.Proofs.Complete.IronwoodRecovery.Digest
public import Orchard.Proofs.Complete.IronwoodRecovery.Honest
public import Orchard.Proofs.Complete.IronwoodRecovery.Keys
public import Orchard.Proofs.IronwoodRecovery.Constants

/-!
# The cells of the shared keys of an honest prover

`KeyCells.Honest` says what the cells of the shared keys hold that the declared values
of the circuit read, and `keys_honest` gives cells that are valid and honest for a
spending key whose keys meet the conditions of the statement.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec
open Halo2.Gadgets.Ecc.CompleteCurve CompleteCurveChip ReductionChip

/-- The cells of the shared keys hold the spending key `sk`, the four digests of
`PRF^expand`, the limbs of `rivk_ext`, of `ak`, and of `nk`, `nk`, and the two
incoming viewing keys. -/
structure KeyCells.Honest (k : KeyCells) (sk : List Bool) (ak nk ivkExt ivkInt : Fp) :
    Prop where
  skNib : ∀ j < 64, k.sk j = nibbleCell sk j
  dAsk : ∀ i, k.dAsk i = ((Reduction.word (prfExpand sk (byte 0x06)) i : ℕ) : Fp)
  dNk : ∀ i, k.dNk i = ((Reduction.word (prfExpand sk (byte 0x07)) i : ℕ) : Fp)
  dRivk : ∀ i, k.dRivk i = ((Reduction.word (prfExpand sk (byte 0x08)) i : ℕ) : Fp)
  dInt : ∀ i, k.dInt i
    = ((Reduction.word (prfExpand (i2lebsp 256 (hRivkLegacy sk))
        (byte 0x83 ++ i2lebsp 256 ak.val ++ i2lebsp 256 nk.val)) i : ℕ) : Fp)
  rr : ∀ i, k.rr i = ((Reduction.word (hRivkLegacy sk) i : ℕ) : Fp)
  akl : ∀ i, k.akl i = ((Reduction.word ak.val i : ℕ) : Fp)
  rn : ∀ i, k.rn i = ((Reduction.word nk.val i : ℕ) : Fp)
  nk : k.nk = nk
  ext : k.ext.1 = ivkExt
  int : k.int.1 = ivkInt

/-- The twelve words that `H^rivk_int` hashes, as integers: the limbs of `rivk_ext`, of
`ak`, and of `nk`. -/
def keyWord (rivk ak nk : ℕ) (g : ℕ) : ℕ :=
  if g < 4 then Reduction.word rivk g
  else if g < 8 then Reduction.word ak (g - 4) else Reduction.word nk (g - 8)

/-- Each of the words that `H^rivk_int` hashes is a 64-bit word. -/
theorem keyWord_lt (rivk ak nk g : ℕ) : keyWord rivk ak nk g < 2 ^ 64 := by
  unfold keyWord
  split_ifs <;> exact Reduction.word_lt _ _

/-- The accumulators of an honest prover pack the nibbles of the words that `H^rivk_int`
hashes into the limb cells of `rivk_ext`, of `ak`, and of `nk`. -/
theorem keyWord_pack (rivk ak nk : ℕ) :
    PackRows 0 (nibOf (keyWord rivk ak nk))
      (fun g => if g < 4 then ((Reduction.word rivk g : ℕ) : Fp)
        else if g < 8 then ((Reduction.word ak (g - 4) : ℕ) : Fp)
        else ((Reduction.word nk (g - 8) : ℕ) : Fp))
      (packed 0 (nibOf (keyWord rivk ak nk))) := by
  refine packed_rows fun g => ?_
  have h := nibOf_pack (keyWord_lt rivk ak nk g)
  simp only [zero_add]
  rw [← h]
  unfold keyWord
  split_ifs <;> rfl

/-- A Sinsemilla commitment that is a point is the hash of its message, which is a
point, blinded. -/
theorem commit_eq_some {S : ℕ → Point} {Q R P : Point} {r : ℕ} {M : List Bool}
    (h : Sinsemilla.commit S Q R r M = some P) :
    ∃ H : Point, Sinsemilla.hashToPoint S Q M = some H ∧ H + r • R = P := by
  unfold Sinsemilla.commit at h
  exact Option.map_eq_some_iff.mp h

/-- The bit cells of `ak` then of `nk` hold the message of `Commit^ivk`. -/
theorem ivkMessage_bits (ak nk : ℕ) :
    ∀ i < (i2lebsp 255 ak ++ i2lebsp 255 nk).length,
      (fun m => if m < 255 then bitCell ak m else bitCell nk (m - 255)) i
        = ((((i2lebsp 255 ak ++ i2lebsp 255 nk).getD i false).toNat : ℕ) : Fp) := by
  intro i hi
  have hi' : i < 510 := by simpa [Sinsemilla.i2lebsp_length] using hi
  rw [getD_i2lebsp_append _ _ hi']
  show (if i < 255 then bitCell ak i else bitCell nk (i - 255)) = _
  split_ifs <;> rfl

/-- For a spending key whose keys meet the conditions of the statement, there are valid
cells that hold them. -/
theorem keys_honest {params : JoinSplitParams} (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {sk : List Bool} {ak nk ivkExt ivkInt : Fp}
    (hakP : hAsk sk • params.spendAuthG ≠ 0)
    (hak : ak = extract (hAsk sk • params.spendAuthG)) (hnk : nk = hNk sk)
    (hext : commitIvk params.toParams (hRivkLegacy sk) ak nk = some ivkExt)
    (hint : commitIvk params.toParams (hRivkInt (hRivkLegacy sk) ak nk) ak nk = some ivkInt)
    (hextNe : ivkExt ≠ 0) (hintNe : ivkInt ≠ 0) :
    ∃ k : KeyCells, k.Valid params.commitIvkQ ∧ k.Honest sk ak nk ivkExt ivkInt := by
  have hq256 : q < 2 ^ 256 := by unfold Halo2.Gadgets.Pasta.q; norm_num
  have hp256 : p < 2 ^ 256 := by unfold Halo2.Gadgets.Pasta.p; norm_num
  have hqpos : 0 < q := by unfold Halo2.Gadgets.Pasta.q; norm_num
  have hask : hAsk sk = prfExpand sk (byte 0x06) % q := rfl
  have hrivk : hRivkLegacy sk = prfExpand sk (byte 0x08) % q := rfl
  have hrint : hRivkInt (hRivkLegacy sk) ak nk
      = prfExpand (i2lebsp 256 (hRivkLegacy sk))
        (byte 0x83 ++ i2lebsp 256 ak.val ++ i2lebsp 256 nk.val) % q := rfl
  have hnv : nk.val = prfExpand sk (byte 0x07) % p := by
    rw [hnk]
    exact ZMod.val_natCast _ _
  have haskLt : hAsk sk < 2 ^ 256 := lt_trans (hask ▸ Nat.mod_lt _ hqpos) hq256
  have hextLt : hRivkLegacy sk < 2 ^ 256 := lt_trans (hrivk ▸ Nat.mod_lt _ hqpos) hq256
  have hintLt : hRivkInt (hRivkLegacy sk) ak nk < 2 ^ 256 :=
    lt_trans (hrint ▸ Nat.mod_lt _ hqpos) hq256
  -- The digests and their reductions.
  obtain ⟨qa, ca, ka, ka', hredA⟩ := reduce_scalar_honest (prfExpand_lt sk (byte 0x06))
  rw [← hask] at hredA
  obtain ⟨qn, cn, kn, kn', hredN⟩ := reduce_base_honest (prfExpand_lt sk (byte 0x07))
  rw [← hnv] at hredN
  obtain ⟨qr, cr, kr, kr', hredR⟩ := reduce_scalar_honest (prfExpand_lt sk (byte 0x08))
  rw [← hrivk] at hredR
  obtain ⟨qi, ci, ki, ki', hredI⟩ := reduce_scalar_honest
    (prfExpand_lt (i2lebsp 256 (hRivkLegacy sk))
      (byte 0x83 ++ i2lebsp 256 ak.val ++ i2lebsp 256 nk.val))
  rw [← hrint] at hredI
  -- The spend validating key.
  obtain ⟨akPt, akAcc, akInd, hmul, hacc⟩ :=
    multiply_honest consts.spendAuthG_ne (order _) consts.spendAuthG haskLt
  have hakx : (akAcc 63).1 = ak := by rw [hacc, hak]; rfl
  have haky : (akAcc 63).2 ≠ 0 := by
    rw [hacc]
    exact y_ne_zero_of_onCurve (onCurve_coords hakP)
  have hakInv : (akAcc 63).2 * ((akAcc 63).2)⁻¹ = 1 := mul_inv_cancel₀ haky
  obtain ⟨akc, akk, hakw⟩ := Reduction.BaseWords.complete ak
    (fun i hi => (baseMaxWords_limbs i hi).2) value_baseMaxWords
  have hakw' : Reduction.BaseWords.Constraints (akAcc 63).1
      (fun i => ((Reduction.word ak.val i : ℕ) : Fp)) akc (fun i => (baseMaxWords i : Fp))
      akk := by
    rw [hakx]
    exact hakw
  have hnkc : Reduction.BaseFromWords.Constraints nk
      fun i => ((Reduction.word nk.val i : ℕ) : Fp) := by
    have h := Reduction.BaseFromWords.assignment_constraints (Reduction.word nk.val)
    rw [Reduction.value_word_of_lt (n := 4) (lt_trans (ZMod.val_lt nk) hp256),
      ZMod.natCast_zmod_val] at h
    exact h
  -- The hash of `Commit^ivk`, and its two blindings.
  unfold commitIvk at hext hint
  obtain ⟨Pe, hPe, hxe⟩ := Option.map_eq_some_iff.mp hext
  obtain ⟨Pi, hPi, hxi⟩ := Option.map_eq_some_iff.mp hint
  obtain ⟨Hh, hH, rfl⟩ := commit_eq_some hPe
  obtain ⟨Hh', hH', rfl⟩ := commit_eq_some hPi
  obtain rfl : Hh' = Hh := Option.some.inj (hH'.symm.trans hH)
  have hlen : (i2lebsp 255 ak.val ++ i2lebsp 255 nk.val).length = 510 := by
    simp [Sinsemilla.i2lebsp_length]
  obtain ⟨hWord, hGen, hAcc, hSum, hD, hInv, hhash, hlast⟩ :=
    sinsemilla_honest consts.fullGeneratorTable hH (ivkMessage_bits ak.val nk.val)
  rw [hlen, show (510 + 9) / 10 = 51 from rfl] at hhash hlast
  obtain ⟨ePt, eAcc, eInd, ea, eb, ec, hemul, headd⟩ :=
    blind_honest consts.commitIvkR_ne (order _) consts.commitIvkR hextLt Hh'
  obtain ⟨iPt, iAcc, iInd, ia, ib, ic, himul, hiadd⟩ :=
    blind_honest consts.commitIvkR_ne (order _) consts.commitIvkR hintLt Hh'
  rw [← hlast] at headd hiadd
  have hxe' : (coords (Hh' + hRivkLegacy sk • params.commitIvkR)).1 = ivkExt := hxe
  have hxi' : (coords (Hh' + hRivkInt (hRivkLegacy sk) ak nk • params.commitIvkR)).1
      = ivkInt := hxi
  have heInv : (coords (Hh' + hRivkLegacy sk • params.commitIvkR)).1 * ivkExt⁻¹ = 1 := by
    rw [hxe']
    exact mul_inv_cancel₀ hextNe
  have hiInv : (coords (Hh' + hRivkInt (hRivkLegacy sk) ak nk • params.commitIvkR)).1
      * ivkInt⁻¹ = 1 := by
    rw [hxi']
    exact mul_inv_cancel₀ hintNe
  refine ⟨
    { sk := nibbleCell sk
      dAsk := fun i => ((Reduction.word (prfExpand sk (byte 0x06)) i : ℕ) : Fp)
      qa := qa, ra := fun i => ((Reduction.word (hAsk sk) i : ℕ) : Fp), ca := ca, ka := ka
      ka' := ka'
      dNk := fun i => ((Reduction.word (prfExpand sk (byte 0x07)) i : ℕ) : Fp)
      qn := qn, rn := fun i => ((Reduction.word nk.val i : ℕ) : Fp), cn := cn, kn := kn
      kn' := kn'
      dRivk := fun i => ((Reduction.word (prfExpand sk (byte 0x08)) i : ℕ) : Fp)
      qr := qr, rr := fun i => ((Reduction.word (hRivkLegacy sk) i : ℕ) : Fp), cr := cr
      kr := kr, kr' := kr'
      askb := bitCell (hAsk sk)
      akPt := akPt, akAcc := akAcc, akInd := akInd, akInv := ((akAcc 63).2)⁻¹
      akl := fun i => ((Reduction.word ak.val i : ℕ) : Fp), akc := akc, akk := akk
      nk := nk
      enc := nibOf (keyWord (hRivkLegacy sk) ak.val nk.val)
      pk := packed 0 (nibOf (keyWord (hRivkLegacy sk) ak.val nk.val))
      dInt := fun i => ((Reduction.word (prfExpand (i2lebsp 256 (hRivkLegacy sk))
        (byte 0x83 ++ i2lebsp 256 ak.val ++ i2lebsp 256 nk.val)) i : ℕ) : Fp)
      qi := qi
      ri := fun i => ((Reduction.word (hRivkInt (hRivkLegacy sk) ak nk) i : ℕ) : Fp)
      ci := ci, ki := ki, ki' := ki'
      akb := bitCell ak.val, nkb := bitCell nk.val
      hWord := hWord, hGen := hGen, hAcc := hAcc, hSum := hSum, hD := hD, hInv := hInv
      extb := bitCell (hRivkLegacy sk)
      ePt := ePt, eAcc := eAcc, eInd := eInd
      ext := coords (Hh' + hRivkLegacy sk • params.commitIvkR)
      ea := ea, eb := eb, ec := ec, eInv := ivkExt⁻¹
      intb := bitCell (hRivkInt (hRivkLegacy sk) ak nk)
      iPt := iPt, iAcc := iAcc, iInd := iInd
      int := coords (Hh' + hRivkInt (hRivkLegacy sk) ak nk • params.commitIvkR)
      ia := ia, ib := ib, ic := ic, iInv := ivkInt⁻¹ },
    { sk := fun j _ => nibbleCell_below sk j
      ask := hredA
      nkWords := hredN
      rivk := hredR
      askb := bitCell_bool _
      askp := fun k _ => word_pack _ k
      ak := hmul
      akInv := hakInv
      akWords := hakw'
      nk := hnkc
      enc := fun j _ => nibOf_below _ j
      pack := keyWord_pack _ _ _
      rivkInt := hredI
      akb := bitCell_bool _
      akp := fun k _ => word_pack _ k
      nkb := bitCell_bool _
      nkp := fun k _ => word_pack _ k
      hQ := consts.commitIvkQ_ne
      hq := consts.commitIvkQ
      hash := hhash
      extb := bitCell_bool _
      extp := fun k _ => word_pack _ k
      extMul := hemul
      extAdd := headd
      extInv := heInv
      intb := bitCell_bool _
      intp := fun k _ => word_pack _ k
      intMul := himul
      intAdd := hiadd
      intInv := hiInv },
    { skNib := fun _ _ => rfl
      dAsk := fun _ => rfl
      dNk := fun _ => rfl
      dRivk := fun _ => rfl
      dInt := fun _ => rfl
      rr := fun _ => rfl
      akl := fun _ => rfl
      rn := fun _ => rfl
      nk := rfl
      ext := hxe'
      int := hxi' }⟩

end Orchard.Circuit.IronwoodRecovery
