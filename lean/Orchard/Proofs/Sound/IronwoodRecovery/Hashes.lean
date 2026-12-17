module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.IronwoodRecovery.Blake2b.Regions
public import Orchard.Proofs.Sound.IronwoodRecovery.HashBindings

/-!
# What the hash regions establish

The binary circuit binds the input nibbles and the digest words of each BLAKE2b call
(`Blake2bBindings`). The constraints of a hash region say which nibbles those are: the
nibbles of `sk` or of `rseed`, the constants of a tag byte, and the nibbles that the
region packs into the words of a scalar or of the encoding of a note. So each digest is
the hash of the message that the statement names, which is `HashBindings`, over the
declared values of the circuit.

- `nibbleBits_seed`, `nibbleBits_tag`, and `nibbleBits_packed` read the three kinds of
  piece of a message from the nibbles of a call.
- `Blake2bCall.seedTag` is a call that hashes a seed and a tag byte.
- `NoteHashWiring.bindings` is the two calls of the region of a note.
- `hashBindings` is `HashBindings` of an assignment that satisfies the circuit.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec

/-! ## The pieces of a message -/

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

/-- The message of a call that hashes a seed and a tag byte. -/
theorem seedTag_message {r : Region Fp} {start : ℤ} {nibv : ℕ → ℕ}
    (hn : ∀ k < 66, nibv k < 16 ∧ r.advice 19 (start + (k : ℤ)) = ((nibv k : ℕ) : Fp))
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → r.advice 19 (start + (k : ℤ)) = ((chunk L k : ℕ) : Fp))
    {a b : ℕ} (ha : a < 16) (hb : b < 16) (tag0 : r.advice 19 (start + 64) = ((a : ℕ) : Fp))
    (tag1 : r.advice 19 (start + 65) = ((b : ℕ) : Fp)) :
    nibbleBits 66 nibv = L ++ (i2lebsp 4 a ++ i2lebsp 4 b) := by
  rw [show (66 : ℕ) = 64 + 2 from rfl, nibbleBits_add,
    nibbleBits_seed (X := fun k => r.advice 19 (start + (k : ℤ)))
      (fun k hk => hn k (by omega)) hL seed,
    nibbleBits_tag (X := fun k => r.advice 19 (start + ((64 + k : ℕ) : ℤ)))
      (fun k hk => hn (64 + k) (by omega)) ha hb (by simpa using tag0)
      (by
        have e : start + ((64 + 1 : ℕ) : ℤ) = start + 65 := by norm_num
        rw [e]
        exact tag1)]

/-- A call that hashes a seed and a tag byte. -/
theorem Blake2bCall.seedTag {r : Region Fp} {start : ℤ} (call : Blake2bCall r start 66)
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → r.advice 19 (start + (k : ℤ)) = ((chunk L k : ℕ) : Fp))
    {a b : ℕ} (ha : a < 16) (hb : b < 16) (tag0 : r.advice 19 (start + 64) = ((a : ℕ) : Fp))
    (tag1 : r.advice 19 (start + 65) = ((b : ℕ) : Fp)) :
    ∃ d : ℕ → ℕ, Reduction.Limbs 8 (fun i => r.advice 20 (start + (i : ℤ))) d ∧
      Reduction.value 8 d = prfExpand L (i2lebsp 4 a ++ i2lebsp 4 b) := by
  obtain ⟨nibv, hn, d, hd, hv⟩ := call
  exact ⟨d, hd, by rw [hv, prfExpand, seedTag_message hn hL seed ha hb tag0 tag1]⟩

theorem tag_06 : i2lebsp 4 6 ++ i2lebsp 4 0 = byte 0x06 := by decide
theorem tag_07 : i2lebsp 4 7 ++ i2lebsp 4 0 = byte 0x07 := by decide
theorem tag_08 : i2lebsp 4 8 ++ i2lebsp 4 0 = byte 0x08 := by decide
theorem tag_09 : i2lebsp 4 9 ++ i2lebsp 4 0 = byte 0x09 := by decide
theorem tag_0B : i2lebsp 4 11 ++ i2lebsp 4 0 = byte 0x0B := by decide
theorem tag_83 : i2lebsp 4 3 ++ i2lebsp 4 8 = byte 0x83 := by decide

/-! ## The regions -/

/-- The message of the call of `H^ψ` in the region of a note: the seed, the tag, and
the four words of `ρ`. -/
theorem NoteHashWiring.psi_message {r : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) {nibv : ℕ → ℕ}
    (hn : ∀ k < 130, nibv k < 16 ∧ r.advice 19 (352 + (k : ℤ)) = ((nibv k : ℕ) : Fp))
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → r.advice nib (16 + (k : ℤ)) = ((chunk L k : ℕ) : Fp))
    {w : ℕ → ℕ} (hw : ∀ i < 17, w i < 2 ^ 64)
    (word : ∀ i : ℕ, i < 17 →
      ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t
        = ((w i : ℕ) : Fp)) :
    nibbleBits 130 nibv = L ++ (byte 0x09 ++ wordsBits 4 fun i => w (9 + i)) := by
  rw [show (130 : ℕ) = 64 + (2 + 16 * 4) from rfl, nibbleBits_add, nibbleBits_add,
    nibbleBits_seed (X := fun k => r.advice 19 (352 + (k : ℤ))) (fun k hk => hn k (by omega))
      hL fun k hk => (wir.psiSeed k hk).trans (seed k hk),
    nibbleBits_tag (a := 9) (b := 0)
      (X := fun k => r.advice 19 (352 + ((64 + k : ℕ) : ℤ)))
      (fun k hk => hn (64 + k) (by omega)) (by norm_num) (by norm_num)
      (by simpa using wir.psiTag0) (by simpa using wir.psiTag1),
    nibbleBits_packed (m := 4) (w := fun i => w (9 + i))
      (X := fun k => r.advice 19 (352 + ((64 + (2 + k) : ℕ) : ℤ)))
      (fun k hk => hn (64 + (2 + k)) (by omega)) (fun i hi => hw (9 + i) (by omega)) ?_,
    tag_09]
  intro i hi
  rw [← word (9 + i) (by omega)]
  refine Finset.sum_congr rfl fun t ht => ?_
  have ht' := Finset.mem_range.1 ht
  show r.advice 19 (352 + ((64 + (2 + (16 * i + t)) : ℕ) : ℤ)) * 16 ^ t = _
  rw [show (352 : ℤ) + ((64 + (2 + (16 * i + t)) : ℕ) : ℤ) = 418 + ((16 * i + t : ℕ) : ℤ) by
      push_cast; ring, wir.psiRho (16 * i + t) (by omega),
    show (224 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * ((9 + i : ℕ) : ℤ) + (t : ℤ) by
      push_cast; ring]

/-- The message of the call of `H^rcm` in the region of a note: the seed, the tag, and
the seventeen words of the encoding of the note. -/
theorem NoteHashWiring.rcm_message {r : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) {nibv : ℕ → ℕ}
    (hn : ∀ k < 338, nibv k < 16 ∧ r.advice 19 (772 + (k : ℤ)) = ((nibv k : ℕ) : Fp))
    {L : List Bool} (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → r.advice nib (16 + (k : ℤ)) = ((chunk L k : ℕ) : Fp))
    {w : ℕ → ℕ} (hw : ∀ i < 17, w i < 2 ^ 64)
    (word : ∀ i : ℕ, i < 17 →
      ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t
        = ((w i : ℕ) : Fp)) :
    nibbleBits 338 nibv = L ++ (byte 0x0B ++ wordsBits 17 w) := by
  rw [show (338 : ℕ) = 64 + (2 + 16 * 17) from rfl, nibbleBits_add, nibbleBits_add,
    nibbleBits_seed (X := fun k => r.advice 19 (772 + (k : ℤ))) (fun k hk => hn k (by omega))
      hL fun k hk => (wir.rcmSeed k hk).trans (seed k hk),
    nibbleBits_tag (a := 11) (b := 0)
      (X := fun k => r.advice 19 (772 + ((64 + k : ℕ) : ℤ)))
      (fun k hk => hn (64 + k) (by omega)) (by norm_num) (by norm_num)
      (by simpa using wir.rcmTag0) (by simpa using wir.rcmTag1),
    nibbleBits_packed (m := 17) (w := w)
      (X := fun k => r.advice 19 (772 + ((64 + (2 + k) : ℕ) : ℤ)))
      (fun k hk => hn (64 + (2 + k)) (by omega)) hw ?_, tag_0B]
  intro i hi
  rw [← word i hi]
  refine Finset.sum_congr rfl fun t ht => ?_
  have ht' := Finset.mem_range.1 ht
  show r.advice 19 (772 + ((64 + (2 + (16 * i + t)) : ℕ) : ℤ)) * 16 ^ t = _
  rw [show (772 : ℤ) + ((64 + (2 + (16 * i + t)) : ℕ) : ℤ) = 838 + ((16 * i + t : ℕ) : ℤ) by
      push_cast; ring, wir.rcmNote (16 * i + t) (by omega),
    show (80 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * (i : ℤ) + (t : ℤ) by push_cast; ring]

/-- The two calls of the region of a note, over the cells of its seed, of the encoding
of the note, and of the two digests. -/
theorem NoteHashWiring.bindings {r : Region Fp} {nib acc : ℕ} (wir : NoteHashWiring r nib acc)
    (calls : NoteCalls r) {rseed : Vector Fp 64} {noterepr : Vector Fp 17}
    {psiHash rcmHash : Vector Fp 8}
    (hseed : ∀ k : Fin 64, rseed[k] = r.advice nib (16 + (k.val : ℤ)))
    (hnote : ∀ i : ℕ, i < 17 → cellsOf noterepr i = r.advice acc (499 + 17 * (i : ℤ)))
    (hpsi : ∀ i : ℕ, i < 8 → cellsOf psiHash i = r.advice 20 (352 + (i : ℤ)))
    (hrcm : ∀ i : ℕ, i < 8 → cellsOf rcmHash i = r.advice 20 (772 + (i : ℤ))) :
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
bits to the copy of each. -/
theorem NoteHashWiring.exists_seed {r : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc) (calls : NoteCalls r) {rseed : Vector Fp 64}
    (hseed : ∀ k : Fin 64, rseed[k] = r.advice nib (16 + (k.val : ℤ))) :
    ∃ bytes : Vector Bool 256, Nibbles bytes rseed := by
  obtain ⟨nibv, hn, -⟩ := calls.psi
  exact exists_nibbles fun k => ⟨nibv k, (hn k (by omega)).1, by
    rw [hseed k, ← wir.psiSeed k k.isLt]
    exact (hn k (by omega)).2⟩

/-- Each packed word of the region of a note is below `2^64`: the binary circuit binds
four bits to the copy of each of its nibbles. -/
theorem NoteHashWiring.word_lt {r : Region Fp} {nib acc : ℕ} (wir : NoteHashWiring r nib acc)
    (calls : NoteCalls r) {i : ℕ} (hi : i < 17) :
    ∃ n : ℕ, n < 2 ^ 64 ∧ r.advice acc (499 + 17 * (i : ℤ)) = ((n : ℕ) : Fp) := by
  obtain ⟨nibv, hn, -⟩ := calls.rcm
  refine ⟨∑ t ∈ Finset.range 16, nibv (66 + (16 * i + t)) * 16 ^ t,
    lt_of_lt_of_eq (sum_nibbles_lt fun t ht => (hn (66 + (16 * i + t)) (by omega)).1)
      (by norm_num), ?_⟩
  rw [wir.packed i hi]
  push_cast
  refine Finset.sum_congr rfl fun t ht => ?_
  have ht' := Finset.mem_range.1 ht
  rw [← (hn (66 + (16 * i + t)) (by omega)).2,
    show (772 : ℤ) + ((66 + (16 * i + t) : ℕ) : ℤ) = 838 + ((16 * i + t : ℕ) : ℤ) by
      push_cast; ring, wir.rcmNote (16 * i + t) (by omega),
    show (80 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * (i : ℤ) + (t : ℤ) by push_cast; ring]

/-- The message of the call of a region `ZIP 32 internal rivk`, over the cells of the
limbs that its packed words are copies of: those of the key, the tag, and those of the
two words of the message. -/
theorem IntRivkWiring.call_message {r : Region Fp} (wir : IntRivkWiring r) {nibv : ℕ → ℕ}
    (hn : ∀ k < 194, nibv k < 16 ∧ r.advice 19 (412 + (k : ℤ)) = ((nibv k : ℕ) : Fp))
    {xr xa xn : ℕ → Fp}
    (hxr : ∀ i : ℕ, i < 4 → r.advice 28 (48 + 33 * (i : ℤ)) = xr i)
    (hxa : ∀ i : ℕ, i < 4 → r.advice 28 (48 + 33 * ((4 + i : ℕ) : ℤ)) = xa i)
    (hxn : ∀ i : ℕ, i < 4 → r.advice 28 (48 + 33 * ((8 + i : ℕ) : ℤ)) = xn i)
    {wr wa wn : ℕ → ℕ} (hr : Reduction.Limbs 4 xr wr) (ha : Reduction.Limbs 4 xa wa)
    (hnk : Reduction.Limbs 4 xn wn) :
    nibbleBits 194 nibv
      = wordsBits 4 wr ++ (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn) := by
  rw [show (194 : ℕ) = 16 * 4 + (2 + (16 * 4 + 16 * 4)) from rfl, nibbleBits_add,
    nibbleBits_add, nibbleBits_add,
    nibbleBits_packed (m := 4) (w := wr) (X := fun k => r.advice 19 (412 + (k : ℤ)))
      (fun k hk => hn k (by omega)) (fun i hi => (hr i hi).2) ?_,
    nibbleBits_tag (a := 3) (b := 8)
      (X := fun k => r.advice 19 (412 + ((16 * 4 + k : ℕ) : ℤ)))
      (fun k hk => hn (16 * 4 + k) (by omega)) (by norm_num) (by norm_num)
      (by simpa using wir.tag0) (by simpa using wir.tag1),
    nibbleBits_packed (m := 4) (w := wa)
      (X := fun k => r.advice 19 (412 + ((16 * 4 + (2 + k) : ℕ) : ℤ)))
      (fun k hk => hn (16 * 4 + (2 + k)) (by omega)) (fun i hi => (ha i hi).2) ?_,
    nibbleBits_packed (m := 4) (w := wn)
      (X := fun k => r.advice 19 (412 + ((16 * 4 + (2 + (16 * 4 + k)) : ℕ) : ℤ)))
      (fun k hk => hn (16 * 4 + (2 + (16 * 4 + k))) (by omega)) (fun i hi => (hnk i hi).2) ?_,
    tag_83, List.append_assoc]
  · intro i hi
    rw [← (hnk i hi).1, ← hxn i hi, wir.packed (8 + i) (by omega)]
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    show r.advice 19 (412 + ((16 * 4 + (2 + (16 * 4 + (16 * i + t))) : ℕ) : ℤ)) * 16 ^ t = _
    rw [show (412 : ℤ) + ((16 * 4 + (2 + (16 * 4 + (16 * i + t))) : ℕ) : ℤ)
        = 478 + 16 * ((4 + i : ℕ) : ℤ) + (t : ℤ) by push_cast; ring,
      wir.message (4 + i) (by omega) t ht',
      show (148 : ℤ) + 33 * ((4 + i : ℕ) : ℤ) + (t : ℤ) = 16 + 33 * ((8 + i : ℕ) : ℤ) + (t : ℤ) by
        push_cast; ring]
  · intro i hi
    rw [← (ha i hi).1, ← hxa i hi, wir.packed (4 + i) (by omega)]
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    show r.advice 19 (412 + ((16 * 4 + (2 + (16 * i + t)) : ℕ) : ℤ)) * 16 ^ t = _
    rw [show (412 : ℤ) + ((16 * 4 + (2 + (16 * i + t)) : ℕ) : ℤ)
        = 478 + 16 * (i : ℤ) + (t : ℤ) by push_cast; ring, wir.message i (by omega) t ht',
      show (148 : ℤ) + 33 * (i : ℤ) + (t : ℤ) = 16 + 33 * ((4 + i : ℕ) : ℤ) + (t : ℤ) by
        push_cast; ring]
  · intro i hi
    rw [← (hr i hi).1, ← hxr i hi, wir.packed i (by omega)]
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    show r.advice 19 (412 + ((16 * i + t : ℕ) : ℤ)) * 16 ^ t = _
    rw [show (412 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 412 + 16 * (i : ℤ) + (t : ℤ) by
      push_cast; ring, wir.key i hi t ht']

/-- The call of a region `ZIP 32 internal rivk`, over the cells of the limbs that its
packed words are copies of. -/
theorem IntRivkWiring.binding {r : Region Fp} (wir : IntRivkWiring r)
    (call : Blake2bCall r 412 194)
    {xr xa xn : ℕ → Fp}
    (hxr : ∀ i : ℕ, i < 4 → r.advice 28 (48 + 33 * (i : ℤ)) = xr i)
    (hxa : ∀ i : ℕ, i < 4 → r.advice 28 (48 + 33 * ((4 + i : ℕ) : ℤ)) = xa i)
    (hxn : ∀ i : ℕ, i < 4 → r.advice 28 (48 + 33 * ((8 + i : ℕ) : ℤ)) = xn i)
    {wr wa wn : ℕ → ℕ} (hr : Reduction.Limbs 4 xr wr) (ha : Reduction.Limbs 4 xa wa)
    (hnk : Reduction.Limbs 4 xn wn) :
    ∃ d : ℕ → ℕ, Reduction.Limbs 8 (fun i => r.advice 20 (412 + (i : ℤ))) d ∧
      Reduction.value 8 d
        = prfExpand (wordsBits 4 wr) (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn) := by
  obtain ⟨nibv, hn, d, hd, hv⟩ := call
  exact ⟨d, hd, by rw [hv, prfExpand, wir.call_message hn hxr hxa hxn hr ha hnk]⟩

/-- The region `ZIP 2005 external rivk PRF` takes the nibbles of `sk` from the region
`ZIP 2005 ask and nk PRFs`. -/
theorem Namespace.«legacy key PRFs».Constraints.extRivk_seed
    {n : Namespace.«legacy key PRFs».Cells Fp} (h : Namespace.«legacy key PRFs».Constraints n) :
    ∀ k : ℕ, k < 64 → n.«ZIP 2005 external rivk PRF».advice 19 (16 + (k : ℤ))
      = n.«ZIP 2005 ask and nk PRFs».advice 14 (16 + (k : ℤ)) := by
  intro k hk
  interval_cases k
  · exact h.«ZIP 2005 external rivk PRF / binary BLAKE2b input nibble»
  each_field g := h "ZIP 2005 external rivk PRF / binary BLAKE2b input nibble #" 1 "" => exact g

/-! ## The circuit -/

variable {c : IronwoodJoinSplit.Cells Fp} {instances : ℕ → ℕ → Fp}

set_option maxRecDepth 8000 in
/-- The hashes of the keys: each digest is the hash of the message that the statement
names, over the declared values. -/
theorem keyHashes (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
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
  have ext := hkeys.«ZIP 2005 external rivk PRF».wiring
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
        (fun k hk => (wir.askSeed k hk).trans (seed sk hN k hk)) (by norm_num) (by norm_num)
        (by norm_num; exact wir.askTag0) (by norm_num; exact wir.askTag1))
    interval_cases i <;> rfl
  · rw [← tag_07]
    refine isBLAKE2bHash_of_cells (fun i hi => ?_)
      (hb.nk.seedTag (L := sk.toList) (by simp)
        (fun k hk => (wir.nkSeed k hk).trans (seed sk hN k hk)) (by norm_num) (by norm_num)
        (by norm_num; exact wir.nkTag0) (by norm_num; exact wir.nkTag1))
    interval_cases i <;> rfl
  · rw [← tag_08]
    refine isBLAKE2bHash_of_cells (fun i hi => ?_)
      (hb.rivkExt.seedTag (L := sk.toList) (by simp)
        (fun k hk => (hkeys.extRivk_seed k hk).trans (seed sk hN k hk)) (by norm_num)
        (by norm_num) (by norm_num; exact ext.tag0) (by norm_num; exact ext.tag1))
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
theorem input1_hashes (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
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
theorem input2_hashes (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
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
theorem output1_hashes (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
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
theorem output2_hashes (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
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
theorem hashBindings (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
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
