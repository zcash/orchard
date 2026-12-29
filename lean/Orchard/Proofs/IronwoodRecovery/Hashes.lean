module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.IronwoodRecovery.Blake2b.Regions
public import Orchard.Proofs.IronwoodRecovery.HashBindings

/-!
# What the hash regions establish

The binary circuit binds the nibbles and the digest words of each BLAKE2b call
(`Blake2bBindings`). The nibbles of a call are cells of its hash region: the nibbles of
`sk` or of `rseed`, the constants of a tag byte, and the nibbles that the region packs
into the words of a scalar or of the encoding of a note. So each digest is
the hash of the message that the statement names, which is `HashBindings`, over the
declared values of the circuit.

- `nibbleBits_seed`, `nibbleBits_tag`, and `nibbleBits_packed` read the three kinds of
  piece of a message from the nibbles of a call.
- `seedTagCells_seed`, `psiCells_rho`, `rcmCells_note`, `intRivkCells_key`, and the
  lemmas beside them say which cell of its region each nibble of a call is.
- `Blake2bCall.seedTag` is a call that hashes a seed and a tag byte.
- `NoteHashWiring.bindings` is the two calls of the region of a note.
- `hashBindings` is `HashBindings` of an assignment that satisfies the circuit.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec
open Arithmetic

/-! ## The pieces of a message -/

/-- Two nibbles that are equal as field elements are equal. -/
theorem nibble_cast_inj {a b : ℕ} (ha : a < 16) (hb : b < 16)
    (h : ((a : ℕ) : Fp) = ((b : ℕ) : Fp)) : a = b :=
  natCast_inj_of_lt (lt_trans ha (by norm_num [p])) (lt_trans hb (by norm_num [p])) h

/-- Sixteen nibbles whose cells pack to the cell of a 64-bit word sum to the word. -/
theorem word_of_nibbles {x : ℕ → Fp} {g : ℕ → ℕ} {w : ℕ}
    (hg : ∀ t < 16, g t < 16 ∧ x t = ((g t : ℕ) : Fp))
    (hw : ∑ t ∈ Finset.range 16, x t * 16 ^ t = ((w : ℕ) : Fp)) (hlt : w < 2 ^ 64) :
    ∑ t ∈ Finset.range 16, g t * 16 ^ t = w := by
  have hs := sum_nibbles_lt (n := 16) fun t ht => (hg t ht).1
  refine natCast_inj_of_lt (lt_trans hs (by norm_num [p])) (lt_trans hlt (by norm_num [p])) ?_
  rw [← hw]
  push_cast
  exact Finset.sum_congr rfl fun t ht => by rw [(hg t (Finset.mem_range.1 ht)).2]

/-- The nibbles of a call that are those of a seed. -/
theorem nibbleBits_seed {g : ℕ → ℕ} {X : ℕ → Fp}
    (hg : ∀ k < 64, g k < 16 ∧ X k = ((g k : ℕ) : Fp)) {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k < 64, X k = ((chunk L k : ℕ) : Fp)) : nibbleBits 64 g = L := by
  rw [← nibbleBits_chunk 64 (L := L) (by rw [hL])]
  exact nibbleBits_congr fun k hk =>
    nibble_cast_inj (hg k hk).1 (chunk_lt L k) ((hg k hk).2.symm.trans (seed k hk))

/-- The nibbles of a call that are a tag byte. -/
theorem nibbleBits_tag {g : ℕ → ℕ} {X : ℕ → Fp}
    (hg : ∀ k < 2, g k < 16 ∧ X k = ((g k : ℕ) : Fp)) {a b : ℕ} (ha : a < 16) (hb : b < 16)
    (tag0 : X 0 = ((a : ℕ) : Fp)) (tag1 : X 1 = ((b : ℕ) : Fp)) :
    nibbleBits 2 g = i2lebsp 4 a ++ i2lebsp 4 b := by
  have e0 := nibble_cast_inj (hg 0 (by norm_num)).1 ha ((hg 0 (by norm_num)).2.symm.trans tag0)
  have e1 := nibble_cast_inj (hg 1 (by norm_num)).1 hb ((hg 1 (by norm_num)).2.symm.trans tag1)
  simp [nibbleBits, List.range_succ, e0, e1]

/-- The nibbles of a call that the region packs into 64-bit words. -/
theorem nibbleBits_packed {m : ℕ} {g : ℕ → ℕ} {X : ℕ → Fp}
    (hg : ∀ k < 16 * m, g k < 16 ∧ X k = ((g k : ℕ) : Fp)) {w : ℕ → ℕ}
    (hw : ∀ i < m, w i < 2 ^ 64)
    (words : ∀ i < m, ∑ t ∈ Finset.range 16, X (16 * i + t) * 16 ^ t = ((w i : ℕ) : Fp)) :
    nibbleBits (16 * m) g = wordsBits m w :=
  nibbleBits_words (fun j hj => (hg j hj).1) fun i hi =>
    word_of_nibbles (fun t ht => hg (16 * i + t) (by omega)) (words i hi) (hw i hi)

/-- Cells that are those of a digest hold the hash that the digest holds. -/
theorem isBLAKE2bHash_of_cells {cells : Vector Fp 8} {x : ℕ → Fp} {H : ℕ}
    (hx : ∀ i < 8, cellsOf cells i = x i)
    (h : ∃ d : ℕ → ℕ, Reduction.Limbs 8 x d ∧ Reduction.value 8 d = H) :
    IsBLAKE2bHash cells H := by
  obtain ⟨d, hd, hv⟩ := h
  exact ⟨d, fun i hi => by rw [hx i hi]; exact hd i hi, hv⟩

/-! ## The cells of a call -/

/-- A nibble of the seed of a call that hashes a seed and a tag byte. -/
theorem seedTagCells_seed {r : Region Fp} {nib : ℕ} {tag : ℤ} {k : ℕ} (hk : k < 64) :
    seedTagCells r nib tag k = r.advice nib (16 + (k : ℤ)) := by
  simp only [seedTagCells, ite_eq_left hk]

/-- The first nibble of the tag byte of a call that hashes a seed and a tag byte. -/
theorem seedTagCells_tag0 {r : Region Fp} {nib : ℕ} {tag : ℤ} :
    seedTagCells r nib tag 64 = r.advice nib tag := by
  simp [seedTagCells]

/-- The second nibble of the tag byte of a call that hashes a seed and a tag byte. -/
theorem seedTagCells_tag1 {r : Region Fp} {nib : ℕ} {tag : ℤ} :
    seedTagCells r nib tag 65 = r.advice nib 0 := by
  simp [seedTagCells]

/-- The call of `H^ψ` starts with a seed and a tag byte. -/
theorem psiCells_seedTag {r : Region Fp} {nib k : ℕ} (hk : k < 66) :
    psiCells r nib k = seedTagCells r nib 9 k := by
  simp only [psiCells, ite_eq_left hk]

/-- A nibble of `ρ` in the call of `H^ψ`. -/
theorem psiCells_rho {r : Region Fp} {nib : ℕ} (j : ℕ) :
    psiCells r nib (66 + j) = r.advice nib (224 + (j : ℤ)) := by
  have h : ¬66 + j < 66 := by omega
  simp only [psiCells, ite_eq_right h, Nat.add_sub_cancel_left]

/-- The call of `H^rcm` starts with a seed and a tag byte. -/
theorem rcmCells_seedTag {r : Region Fp} {nib k : ℕ} (hk : k < 66) :
    rcmCells r nib k = seedTagCells r nib 11 k := by
  simp only [rcmCells, ite_eq_left hk]

/-- A nibble of the encoding of the note in the call of `H^rcm`. -/
theorem rcmCells_note {r : Region Fp} {nib : ℕ} (j : ℕ) :
    rcmCells r nib (66 + j) = r.advice nib (80 + (j : ℤ)) := by
  have h : ¬66 + j < 66 := by omega
  simp only [rcmCells, ite_eq_right h, Nat.add_sub_cancel_left]

/-- Nibble `t` of word `i` of the key of the call of a region `ZIP 32 internal rivk`. -/
theorem intRivkCells_key {r : Region Fp} (i t : ℕ) (hi : i < 4) (ht : t < 16) :
    intRivkCells r (16 * i + t) = r.advice 23 (16 + 33 * (i : ℤ) + (t : ℤ)) := by
  have h : 16 * i + t < 64 := by omega
  have e1 : (16 * i + t) / 16 = i := by omega
  have e2 : (16 * i + t) % 16 = t := by omega
  simp only [intRivkCells, ite_eq_left h, e1, e2]

/-- The first nibble of the tag byte of the call of a region `ZIP 32 internal rivk`. -/
theorem intRivkCells_tag0 {r : Region Fp} : intRivkCells r 64 = r.advice 23 3 := by
  simp [intRivkCells]

/-- The second nibble of the tag byte of the call of a region `ZIP 32 internal rivk`. -/
theorem intRivkCells_tag1 {r : Region Fp} : intRivkCells r 65 = r.advice 23 8 := by
  simp [intRivkCells]

/-- Nibble `t` of word `i` of the message of the call of a region `ZIP 32 internal
rivk`. -/
theorem intRivkCells_message {r : Region Fp} (i t : ℕ) (ht : t < 16) :
    intRivkCells r (66 + (16 * i + t)) = r.advice 23 (148 + 33 * (i : ℤ) + (t : ℤ)) := by
  have h1 : ¬66 + (16 * i + t) < 64 := by omega
  have h2 : ¬66 + (16 * i + t) = 64 := by omega
  have h3 : ¬66 + (16 * i + t) = 65 := by omega
  have e1 : (16 * i + t) / 16 = i := by omega
  have e2 : (16 * i + t) % 16 = t := by omega
  simp only [intRivkCells, ite_eq_right h1, ite_eq_right h2, ite_eq_right h3, Nat.add_sub_cancel_left, e1, e2]

/-! ## The calls -/

/-- The message of a call that hashes a seed and a tag byte. -/
theorem seedTag_message {X : ℕ → Fp} {nibv : ℕ → ℕ}
    (hn : ∀ k < 66, nibv k < 16 ∧ X k = ((nibv k : ℕ) : Fp))
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → X k = ((chunk L k : ℕ) : Fp))
    {a b : ℕ} (ha : a < 16) (hb : b < 16) (tag0 : X 64 = ((a : ℕ) : Fp))
    (tag1 : X 65 = ((b : ℕ) : Fp)) :
    nibbleBits 66 nibv = L ++ (i2lebsp 4 a ++ i2lebsp 4 b) := by
  rw [show (66 : ℕ) = 64 + 2 from rfl, nibbleBits_add,
    nibbleBits_seed (X := X) (fun k hk => hn k (by omega)) hL seed,
    nibbleBits_tag (X := fun k => X (64 + k))
      (fun k hk => hn (64 + k) (by omega)) ha hb tag0 tag1]

/-- A call that hashes a seed and a tag byte. -/
theorem Blake2bCall.seedTag {X D : ℕ → Fp} (call : Blake2bCall X D 66)
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → X k = ((chunk L k : ℕ) : Fp))
    {a b : ℕ} (ha : a < 16) (hb : b < 16) (tag0 : X 64 = ((a : ℕ) : Fp))
    (tag1 : X 65 = ((b : ℕ) : Fp)) :
    ∃ d : ℕ → ℕ, Reduction.Limbs 8 D d ∧
      Reduction.value 8 d = prfExpand L (i2lebsp 4 a ++ i2lebsp 4 b) := by
  obtain ⟨nibv, hn, d, hd, hv⟩ := call
  exact ⟨d, hd, by rw [hv, prfExpand, seedTag_message hn hL seed ha hb tag0 tag1]⟩

/-- The nibbles `6` and `0` are the tag byte `0x06` of `H^ask`. -/
theorem tag_06 : i2lebsp 4 6 ++ i2lebsp 4 0 = byte 0x06 := by decide
/-- The nibbles `7` and `0` are the tag byte `0x07` of `H^nk`. -/
theorem tag_07 : i2lebsp 4 7 ++ i2lebsp 4 0 = byte 0x07 := by decide
/-- The nibbles `8` and `0` are the tag byte `0x08` of `H^rivk_legacy`. -/
theorem tag_08 : i2lebsp 4 8 ++ i2lebsp 4 0 = byte 0x08 := by decide
/-- The nibbles `9` and `0` are the tag byte `0x09` of `H^ψ`. -/
theorem tag_09 : i2lebsp 4 9 ++ i2lebsp 4 0 = byte 0x09 := by decide
/-- The nibbles `11` and `0` are the tag byte `0x0B` of `H^rcm`. -/
theorem tag_0B : i2lebsp 4 11 ++ i2lebsp 4 0 = byte 0x0B := by decide
/-- The nibbles `3` and `8` are the tag byte `0x83` of `H^rivk_int`. -/
theorem tag_83 : i2lebsp 4 3 ++ i2lebsp 4 8 = byte 0x83 := by decide

/-! ## The regions -/

/-- The message of the call of `H^ψ` in the region of a note: the seed, the tag, and
the four words of `ρ`. -/
theorem NoteHashWiring.psi_message {r : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) {nibv : ℕ → ℕ}
    (hn : ∀ k < 130, nibv k < 16 ∧ psiCells r nib k = ((nibv k : ℕ) : Fp))
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → r.advice nib (16 + (k : ℤ)) = ((chunk L k : ℕ) : Fp))
    {w : ℕ → ℕ} (hw : ∀ i < 17, w i < 2 ^ 64)
    (word : ∀ i : ℕ, i < 17 →
      ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t
        = ((w i : ℕ) : Fp)) :
    nibbleBits 130 nibv = L ++ (byte 0x09 ++ wordsBits 4 fun i => w (9 + i)) := by
  have tag0 : psiCells r nib 64 = ((9 : ℕ) : Fp) := by
    rw [psiCells_seedTag (by norm_num), seedTagCells_tag0]
    simpa using wir.psi
  have tag1 : psiCells r nib 65 = ((0 : ℕ) : Fp) := by
    rw [psiCells_seedTag (by norm_num), seedTagCells_tag1]
    simpa using wir.tag0
  rw [show (130 : ℕ) = 64 + (2 + 16 * 4) from rfl, nibbleBits_add, nibbleBits_add,
    nibbleBits_seed (X := psiCells r nib) (fun k hk => hn k (by omega))
      hL fun k hk => (psiCells_seedTag (by omega)).trans
        ((seedTagCells_seed hk).trans (seed k hk)),
    nibbleBits_tag (a := 9) (b := 0)
      (X := fun k => psiCells r nib (64 + k))
      (fun k hk => hn (64 + k) (by omega)) (by norm_num) (by norm_num) tag0 tag1,
    nibbleBits_packed (m := 4) (w := fun i => w (9 + i))
      (X := fun k => psiCells r nib (64 + (2 + k)))
      (fun k hk => hn (64 + (2 + k)) (by omega)) (fun i hi => hw (9 + i) (by omega)) ?_,
    tag_09]
  intro i hi
  rw [← word (9 + i) (by omega)]
  refine Finset.sum_congr rfl fun t ht => ?_
  have ht' := Finset.mem_range.1 ht
  show psiCells r nib (64 + (2 + (16 * i + t))) * 16 ^ t = _
  rw [show 64 + (2 + (16 * i + t)) = 66 + (16 * i + t) by omega, psiCells_rho,
    show (224 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * ((9 + i : ℕ) : ℤ) + (t : ℤ) by
      push_cast; ring]

/-- The message of the call of `H^rcm` in the region of a note: the seed, the tag, and
the seventeen words of the encoding of the note. -/
theorem NoteHashWiring.rcm_message {r : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) {nibv : ℕ → ℕ}
    (hn : ∀ k < 338, nibv k < 16 ∧ rcmCells r nib k = ((nibv k : ℕ) : Fp))
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → r.advice nib (16 + (k : ℤ)) = ((chunk L k : ℕ) : Fp))
    {w : ℕ → ℕ} (hw : ∀ i < 17, w i < 2 ^ 64)
    (word : ∀ i : ℕ, i < 17 →
      ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t
        = ((w i : ℕ) : Fp)) :
    nibbleBits 338 nibv = L ++ (byte 0x0B ++ wordsBits 17 w) := by
  have tag0 : rcmCells r nib 64 = ((11 : ℕ) : Fp) := by
    rw [rcmCells_seedTag (by norm_num), seedTagCells_tag0]
    simpa using wir.rcm
  have tag1 : rcmCells r nib 65 = ((0 : ℕ) : Fp) := by
    rw [rcmCells_seedTag (by norm_num), seedTagCells_tag1]
    simpa using wir.tag0
  rw [show (338 : ℕ) = 64 + (2 + 16 * 17) from rfl, nibbleBits_add, nibbleBits_add,
    nibbleBits_seed (X := rcmCells r nib) (fun k hk => hn k (by omega))
      hL fun k hk => (rcmCells_seedTag (by omega)).trans
        ((seedTagCells_seed hk).trans (seed k hk)),
    nibbleBits_tag (a := 11) (b := 0)
      (X := fun k => rcmCells r nib (64 + k))
      (fun k hk => hn (64 + k) (by omega)) (by norm_num) (by norm_num) tag0 tag1,
    nibbleBits_packed (m := 17) (w := w)
      (X := fun k => rcmCells r nib (64 + (2 + k)))
      (fun k hk => hn (64 + (2 + k)) (by omega)) hw ?_, tag_0B]
  intro i hi
  rw [← word i hi]
  refine Finset.sum_congr rfl fun t ht => ?_
  have ht' := Finset.mem_range.1 ht
  show rcmCells r nib (64 + (2 + (16 * i + t))) * 16 ^ t = _
  rw [show 64 + (2 + (16 * i + t)) = 66 + (16 * i + t) by omega, rcmCells_note,
    show (80 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * (i : ℤ) + (t : ℤ) by push_cast; ring]

/-- The two calls of the region of a note, over the cells of its seed, of the encoding
of the note, and of the two digests. -/
theorem NoteHashWiring.bindings {r dpsi drcm : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) (calls : NoteCalls r nib dpsi drcm)
    {rseed : Vector Fp 64} {noterepr : Vector Fp 17}
    {psiHash rcmHash : Vector Fp 8}
    (hseed : ∀ k : Fin 64, rseed[k] = r.advice nib (16 + (k.val : ℤ)))
    (hnote : ∀ i : ℕ, i < 17 → cellsOf noterepr i = r.advice acc (368 + 17 * (i : ℤ)))
    (hpsi : ∀ i : ℕ, i < 8 → cellsOf psiHash i = digestCells dpsi i)
    (hrcm : ∀ i : ℕ, i < 8 → cellsOf rcmHash i = digestCells drcm i) :
    NoteHashBindings rseed noterepr psiHash rcmHash := by
  have seedOf : ∀ bytes : Vector Bool 256, Nibbles bytes rseed → ∀ k : ℕ, k < 64 →
      r.advice nib (16 + (k : ℤ)) = ((chunk bytes.toList k : ℕ) : Fp) :=
    fun bytes hN k hk => by
      rw [← hseed ⟨k, hk⟩]
      exact hN ⟨k, hk⟩
  have word : ∀ w : ℕ → ℕ, Reduction.Limbs 17 (cellsOf noterepr) w → ∀ i : ℕ, i < 17 →
      ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t
        = ((w i : ℕ) : Fp) :=
    fun w hw i hi => by
      rw [← wir.packed i hi, ← hnote i hi]
      exact (hw i hi).1
  constructor
  · intro bytes w hN hw
    obtain ⟨nibv, hn, d, hd, hv⟩ := calls.psi
    exact isBLAKE2bHash_of_cells hpsi ⟨d, hd, by
      rw [hv, prfExpand, wir.psi_message hn (by simp) (seedOf bytes hN)
        (fun i hi => (hw i hi).2) (word w hw)]⟩
  · intro bytes w hN hw
    obtain ⟨nibv, hn, d, hd, hv⟩ := calls.rcm
    exact isBLAKE2bHash_of_cells hrcm ⟨d, hd, by
      rw [hv, prfExpand, wir.rcm_message hn (by simp) (seedOf bytes hN)
        (fun i hi => (hw i hi).2) (word w hw)]⟩

/-- Cells that are nibbles hold a byte sequence. -/
theorem exists_nibbles {cells : Vector Fp 64}
    (h : ∀ k : Fin 64, ∃ n : ℕ, n < 16 ∧ cells[k] = ((n : ℕ) : Fp)) :
    ∃ bytes : Vector Bool 256, Nibbles bytes cells := by
  choose f hf using h
  let g : ℕ → ℕ := fun k => if hk : k < 64 then f ⟨k, hk⟩ else 0
  have hg : ∀ k < 64, g k < 16 := fun k hk => by
    simp only [g, hk, ↓reduceDIte]
    exact (hf ⟨k, hk⟩).1
  refine ⟨⟨(nibbleBits 64 g).toArray, by simp [nibbleBits_length]⟩, fun k => ?_⟩
  have e := chunk_nibbleBits hg k.isLt
  unfold chunk at e
  simp only [Vector.toList_mk]
  rw [e, (hf k).2]
  simp [g]

/-- The cells of the seed of a note hold a byte sequence: the binary circuit binds four
bits to each. -/
theorem NoteHashWiring.exists_seed {r dpsi drcm : Region Fp} {nib : ℕ}
    (calls : NoteCalls r nib dpsi drcm) {rseed : Vector Fp 64}
    (hseed : ∀ k : Fin 64, rseed[k] = r.advice nib (16 + (k.val : ℤ))) :
    ∃ bytes : Vector Bool 256, Nibbles bytes rseed := by
  obtain ⟨nibv, hn, -⟩ := calls.psi
  exact exists_nibbles fun k => ⟨nibv k, (hn k (by have := k.isLt; omega)).1, by
    rw [hseed k, ← (hn k (by have := k.isLt; omega)).2,
      psiCells_seedTag (by have := k.isLt; omega), seedTagCells_seed k.isLt]⟩

/-- Each packed word of the region of a note is below `2^64`: the binary circuit binds
four bits to each of its nibbles. -/
theorem NoteHashWiring.word_lt {r dpsi drcm : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) (calls : NoteCalls r nib dpsi drcm) {i : ℕ}
    (hi : i < 17) :
    ∃ n : ℕ, n < 2 ^ 64 ∧ r.advice acc (368 + 17 * (i : ℤ)) = ((n : ℕ) : Fp) := by
  obtain ⟨nibv, hn, -⟩ := calls.rcm
  refine ⟨∑ t ∈ Finset.range 16, nibv (66 + (16 * i + t)) * 16 ^ t,
    lt_of_lt_of_eq (sum_nibbles_lt fun t ht => (hn (66 + (16 * i + t)) (by omega)).1)
      (by norm_num), ?_⟩
  rw [wir.packed i hi]
  push_cast
  refine Finset.sum_congr rfl fun t ht => ?_
  have ht' := Finset.mem_range.1 ht
  rw [← (hn (66 + (16 * i + t)) (by omega)).2, rcmCells_note,
    show (80 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * (i : ℤ) + (t : ℤ) by push_cast; ring]

/-- The message of the call of a region `ZIP 32 internal rivk`, over the cells of the
limbs that its packed words are copies of: those of the key, the tag, and those of the
two words of the message. -/
theorem IntRivkWiring.call_message {r : Region Fp} (wir : IntRivkWiring r) {nibv : ℕ → ℕ}
    (hn : ∀ k < 194, nibv k < 16 ∧ intRivkCells r k = ((nibv k : ℕ) : Fp))
    {xr xa xn : ℕ → Fp}
    (hxr : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * (i : ℤ)) = xr i)
    (hxa : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * ((4 + i : ℕ) : ℤ)) = xa i)
    (hxn : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * ((8 + i : ℕ) : ℤ)) = xn i)
    {wr wa wn : ℕ → ℕ} (hr : Reduction.Limbs 4 xr wr) (ha : Reduction.Limbs 4 xa wa)
    (hnk : Reduction.Limbs 4 xn wn) :
    nibbleBits 194 nibv
      = wordsBits 4 wr ++ (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn) := by
  have tag0 : intRivkCells r 64 = ((3 : ℕ) : Fp) := by
    rw [intRivkCells_tag0]
    simpa using wir.tag0
  have tag1 : intRivkCells r 65 = ((8 : ℕ) : Fp) := by
    rw [intRivkCells_tag1]
    simpa using wir.tag1
  rw [show (194 : ℕ) = 16 * 4 + (2 + (16 * 4 + 16 * 4)) from rfl, nibbleBits_add,
    nibbleBits_add, nibbleBits_add,
    nibbleBits_packed (m := 4) (w := wr) (X := intRivkCells r)
      (fun k hk => hn k (by omega)) (fun i hi => (hr i hi).2) ?_,
    nibbleBits_tag (a := 3) (b := 8)
      (X := fun k => intRivkCells r (16 * 4 + k))
      (fun k hk => hn (16 * 4 + k) (by omega)) (by norm_num) (by norm_num) tag0 tag1,
    nibbleBits_packed (m := 4) (w := wa)
      (X := fun k => intRivkCells r (16 * 4 + (2 + k)))
      (fun k hk => hn (16 * 4 + (2 + k)) (by omega)) (fun i hi => (ha i hi).2) ?_,
    nibbleBits_packed (m := 4) (w := wn)
      (X := fun k => intRivkCells r (16 * 4 + (2 + (16 * 4 + k))))
      (fun k hk => hn (16 * 4 + (2 + (16 * 4 + k))) (by omega)) (fun i hi => (hnk i hi).2) ?_,
    tag_83, List.append_assoc]
  · intro i hi
    rw [← (hnk i hi).1, ← hxn i hi, wir.packed (8 + i) (by omega)]
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    show intRivkCells r (16 * 4 + (2 + (16 * 4 + (16 * i + t)))) * 16 ^ t = _
    rw [show 16 * 4 + (2 + (16 * 4 + (16 * i + t))) = 66 + (16 * (4 + i) + t) by omega,
      intRivkCells_message _ _ ht',
      show (148 : ℤ) + 33 * ((4 + i : ℕ) : ℤ) + (t : ℤ) = 16 + 33 * ((8 + i : ℕ) : ℤ) + (t : ℤ) by
        push_cast; ring]
  · intro i hi
    rw [← (ha i hi).1, ← hxa i hi, wir.packed (4 + i) (by omega)]
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    show intRivkCells r (16 * 4 + (2 + (16 * i + t))) * 16 ^ t = _
    rw [show 16 * 4 + (2 + (16 * i + t)) = 66 + (16 * i + t) by omega,
      intRivkCells_message _ _ ht',
      show (148 : ℤ) + 33 * (i : ℤ) + (t : ℤ) = 16 + 33 * ((4 + i : ℕ) : ℤ) + (t : ℤ) by
        push_cast; ring]
  · intro i hi
    rw [← (hr i hi).1, ← hxr i hi, wir.packed i (by omega)]
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    show intRivkCells r (16 * i + t) * 16 ^ t = _
    rw [intRivkCells_key _ _ hi ht']

/-- The call of a region `ZIP 32 internal rivk`, over the cells of the limbs that its
packed words are copies of. -/
theorem IntRivkWiring.binding {r : Region Fp} {D : ℕ → Fp} (wir : IntRivkWiring r)
    (call : Blake2bCall (intRivkCells r) D 194)
    {xr xa xn : ℕ → Fp}
    (hxr : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * (i : ℤ)) = xr i)
    (hxa : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * ((4 + i : ℕ) : ℤ)) = xa i)
    (hxn : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * ((8 + i : ℕ) : ℤ)) = xn i)
    {wr wa wn : ℕ → ℕ} (hr : Reduction.Limbs 4 xr wr) (ha : Reduction.Limbs 4 xa wa)
    (hnk : Reduction.Limbs 4 xn wn) :
    ∃ d : ℕ → ℕ, Reduction.Limbs 8 D d ∧
      Reduction.value 8 d
        = prfExpand (wordsBits 4 wr) (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn) := by
  obtain ⟨nibv, hn, d, hd, hv⟩ := call
  exact ⟨d, hd, by rw [hv, prfExpand, wir.call_message hn hxr hxa hxn hr ha hnk]⟩

/-! ## The circuit -/

variable {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp}

set_option maxRecDepth 8000 in
/-- The hashes of the keys: each digest is the hash of the message that the statement
names, over the declared values. -/
theorem keyHashes (hc : Arithmetic.Circuit c instances) (hb : Blake2bBindings c) :
    (∀ sk : Vector Bool 256, Nibbles sk (view c instances).witness.«sk» →
      IsBLAKE2bHash (view c instances).intermediate.«prf_expand_ask»
        (prfExpand sk.toList (byte 0x06))) ∧
    (∀ sk : Vector Bool 256, Nibbles sk (view c instances).witness.«sk» →
      IsBLAKE2bHash (view c instances).intermediate.«prf_expand_nk»
        (prfExpand sk.toList (byte 0x07))) ∧
    (∀ sk : Vector Bool 256, Nibbles sk (view c instances).witness.«sk» →
      IsBLAKE2bHash (view c instances).intermediate.«prf_expand_rivk_ext»
        (prfExpand sk.toList (byte 0x08))) ∧
    ∀ wr wa wn : ℕ → ℕ,
      Reduction.Limbs 4 (quad (view c instances).intermediate.«rivk_ext») wr →
      Reduction.Limbs 4 (akWords c) wa → Reduction.Limbs 4 (nkWords c) wn →
        IsBLAKE2bHash (view c instances).intermediate.«prf_expand_rivk_int»
          (prfExpand (wordsBits 4 wr) (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn)) := by
  have hkeys := hc.«shared keys».«legacy key PRFs»
  have wir := hkeys.«ZIP 2005 ask and nk PRFs».wiring
  have skCells : ∀ k : Fin 64, (view c instances).witness.«sk»[k]
      = c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs».advice 14
        (16 + (k.val : ℤ)) := by
    intro k
    fin_cases k <;> rfl
  have seed : ∀ sk : Vector Bool 256, Nibbles sk (view c instances).witness.«sk» →
      ∀ k : ℕ, k < 64 → c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs».advice 14
        (16 + (k : ℤ)) = ((chunk sk.toList k : ℕ) : Fp) := fun sk hN k hk => by
    rw [← skCells ⟨k, hk⟩]
    exact hN ⟨k, hk⟩
  refine ⟨fun sk hN => ?_, fun sk hN => ?_, fun sk hN => ?_, fun wr wa wn hr ha hn => ?_⟩
  · rw [← tag_06]
    refine isBLAKE2bHash_of_cells (fun i hi => ?_)
      (hb.ask.seedTag (L := sk.toList) (by simp)
        (fun k hk => (seedTagCells_seed hk).trans (seed sk hN k hk)) (by norm_num)
        (by norm_num) (by rw [seedTagCells_tag0]; simpa using wir.ask)
        (by rw [seedTagCells_tag1]; simpa using wir.tag0))
    interval_cases i <;> rfl
  · rw [← tag_07]
    refine isBLAKE2bHash_of_cells (fun i hi => ?_)
      (hb.nk.seedTag (L := sk.toList) (by simp)
        (fun k hk => (seedTagCells_seed hk).trans (seed sk hN k hk)) (by norm_num)
        (by norm_num) (by rw [seedTagCells_tag0]; simpa using wir.nk)
        (by rw [seedTagCells_tag1]; simpa using wir.tag0))
    interval_cases i <;> rfl
  · rw [← tag_08]
    refine isBLAKE2bHash_of_cells (fun i hi => ?_)
      (hb.rivkExt.seedTag (L := sk.toList) (by simp)
        (fun k hk => (seedTagCells_seed hk).trans (seed sk hN k hk)) (by norm_num)
        (by norm_num) (by rw [seedTagCells_tag0]; simpa using wir.rivkExt)
        (by rw [seedTagCells_tag1]; simpa using wir.tag0))
    interval_cases i <;> rfl
  · have hs := hc.«shared keys»
    refine isBLAKE2bHash_of_cells (fun i hi => ?_)
      (hs.«internal rivk».«ZIP 32 internal rivk».wiring.binding hb.rivkInt
        (xr := quad (view c instances).intermediate.«rivk_ext») (xa := akWords c)
        (xn := nkWords c) ?_ ?_ ?_ hr ha hn)
    · interval_cases i <;> rfl
    · intro i hi
      interval_cases i
      exacts [hs.«internal rivk / ZIP 32 internal rivk / packed word #15»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #31»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #47»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #63»]
    · intro i hi
      interval_cases i
      exacts [hs.«internal rivk / ZIP 32 internal rivk / packed word #79»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #95»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #111»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #127»]
    · intro i hi
      interval_cases i
      exacts [hs.«internal rivk / ZIP 32 internal rivk / packed word #143»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #159»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #175»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #191»]

set_option maxRecDepth 8000 in
/-- The two hashes of the note of `input 0`. -/
theorem input1_hashes (hc : Arithmetic.Circuit c instances) (hb : Blake2bBindings c) :
    NoteHashBindings (view c instances).input1.rseed (view c instances).input1.noterepr
      (view c instances).input1.psiHash (view c instances).input1.rcmHash := by
  refine hc.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.bindings hb.input1
    (fun k => ?_) (fun i hi => ?_) (fun i hi => ?_) fun i hi => ?_
  · fin_cases k <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl

set_option maxRecDepth 8000 in
/-- The two hashes of the note of `input 1`. -/
theorem input2_hashes (hc : Arithmetic.Circuit c instances) (hb : Blake2bBindings c) :
    NoteHashBindings (view c instances).input2.rseed (view c instances).input2.noterepr
      (view c instances).input2.psiHash (view c instances).input2.rcmHash := by
  refine hc.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.bindings hb.input2
    (fun k => ?_) (fun i hi => ?_) (fun i hi => ?_) fun i hi => ?_
  · fin_cases k <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl

set_option maxRecDepth 8000 in
/-- The two hashes of the note of `output 0`. -/
theorem output1_hashes (hc : Arithmetic.Circuit c instances) (hb : Blake2bBindings c) :
    NoteHashBindings (view c instances).output1.rseed (view c instances).output1.noterepr
      (view c instances).output1.psiHash (view c instances).output1.rcmHash := by
  refine hc.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.bindings hb.output1
    (fun k => ?_) (fun i hi => ?_) (fun i hi => ?_) fun i hi => ?_
  · fin_cases k <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl

set_option maxRecDepth 8000 in
/-- The two hashes of the note of `output 1`. -/
theorem output2_hashes (hc : Arithmetic.Circuit c instances) (hb : Blake2bBindings c) :
    NoteHashBindings (view c instances).output2.rseed (view c instances).output2.noterepr
      (view c instances).output2.psiHash (view c instances).output2.rcmHash := by
  refine hc.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.bindings hb.output2
    (fun k => ?_) (fun i hi => ?_) (fun i hi => ?_) fun i hi => ?_
  · fin_cases k <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl
  · interval_cases i <;> rfl

/-- Each digest is the hash of the message that its region holds, in an assignment
that satisfies the circuit and whose calls the binary circuit binds. -/
theorem hashBindings (hc : Arithmetic.Circuit c instances) (hb : Blake2bBindings c) :
    HashBindings (view c instances) (akWords c) (nkWords c) := by
  obtain ⟨k1, k2, k3, k4⟩ := keyHashes hc hb
  refine ⟨k1, k2, k3, k4, fun i => ?_, fun j => ?_⟩
  · fin_cases i
    · exact input1_hashes hc hb
    · exact input2_hashes hc hb
  · fin_cases j
    · exact output1_hashes hc hb
    · exact output2_hashes hc hb

end Orchard.Circuit.IronwoodRecovery
