module

public import Halo2.Gadgets.Sinsemilla.HashToPoint.Words
public import Halo2.Gadgets.Utilities.Lemmas
public import Orchard.Proofs.IronwoodRecovery.View

/-!
# Byte sequences from nibbles

What the proofs use of `nibbleBits`, the byte sequence of nibbles:

- `nibbleBits_add` splits it where a message is a concatenation;
- `nibbleBits_chunk` and `chunk_nibbleBits`: a byte sequence is that of its nibbles,
  which `chunk` reads; and
- `nibbleBits_words`: nibbles that sum to 64-bit words, sixteen to a word, are the byte
  sequence of the words.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec
open Halo2.Gadgets.Sinsemilla

/-- Nibble `k` of a byte sequence. -/
def chunk (L : List Bool) (k : ℕ) : ℕ := lebs2ip ((L.drop (4 * k)).take 4)

/-- A nibble of a byte sequence is below 16. -/
theorem chunk_lt (L : List Bool) (k : ℕ) : chunk L k < 16 := by
  have h := lebs2ip_lt_pow ((L.drop (4 * k)).take 4)
  have : ((L.drop (4 * k)).take 4).length ≤ 4 := by simp
  exact lt_of_lt_of_le h (by
    calc 2 ^ ((L.drop (4 * k)).take 4).length ≤ 2 ^ 4 := Nat.pow_le_pow_right (by norm_num) this
      _ = 16 := by norm_num)

/-- The bits of `n + 1` nibbles are the bits of the first `n`, then the four bits of nibble
`n`. -/
theorem nibbleBits_succ (n : ℕ) (f : ℕ → ℕ) :
    nibbleBits (n + 1) f = nibbleBits n f ++ i2lebsp 4 (f n) := by
  simp [nibbleBits, List.range_succ]

/-- The bits of `n` nibbles are `4 * n` bits. -/
theorem nibbleBits_length (n : ℕ) (f : ℕ → ℕ) : (nibbleBits n f).length = 4 * n := by
  induction n with
  | zero => simp [nibbleBits]
  | succ n ih => rw [nibbleBits_succ, List.length_append, ih, i2lebsp_length]; ring

/-- The bits of `n` nibbles depend only on the first `n` nibbles. -/
theorem nibbleBits_congr {n : ℕ} {f g : ℕ → ℕ} (h : ∀ k < n, f k = g k) :
    nibbleBits n f = nibbleBits n g := by
  induction n with
  | zero => simp [nibbleBits]
  | succ n ih =>
    rw [nibbleBits_succ, nibbleBits_succ, ih fun k hk => h k (by omega), h n (by omega)]

/-- The nibbles of a concatenation. -/
theorem nibbleBits_add (a b : ℕ) (f : ℕ → ℕ) :
    nibbleBits (a + b) f = nibbleBits a f ++ nibbleBits b fun k => f (a + k) := by
  induction b with
  | zero => simp [nibbleBits]
  | succ b ih => rw [← Nat.add_assoc, nibbleBits_succ, ih, nibbleBits_succ, List.append_assoc]

/-- The integer of the bits of `n` nibbles, each below 16, is the sum of the nibbles weighted by
the powers of 16. -/
theorem lebs2ip_nibbleBits {n : ℕ} {f : ℕ → ℕ} (hf : ∀ k < n, f k < 16) :
    lebs2ip (nibbleBits n f) = ∑ k ∈ Finset.range n, f k * 16 ^ k := by
  induction n with
  | zero => simp [nibbleBits, lebs2ip]
  | succ n ih =>
    rw [nibbleBits_succ, lebs2ip_append, ih fun k hk => hf k (by omega), nibbleBits_length,
      lebs2ip_i2lebsp, Finset.sum_range_succ,
      Nat.mod_eq_of_lt (by have := hf n (by omega); omega : f n < 2 ^ 4), pow_mul]
    norm_num
    ring

/-- The sum of `n` nibbles, each below 16, weighted by the powers of 16 is below `16 ^ n`. -/
theorem sum_nibbles_lt {n : ℕ} {f : ℕ → ℕ} (hf : ∀ k < n, f k < 16) :
    ∑ k ∈ Finset.range n, f k * 16 ^ k < 16 ^ n := by
  induction n with
  | zero => simp
  | succ n ih =>
    have := ih fun k hk => hf k (by omega)
    have h16 := hf n (by omega)
    rw [Finset.sum_range_succ, pow_succ]
    nlinarith [Nat.pow_pos (n := n) (show 0 < 16 by norm_num)]

/-- Sixteen nibbles that sum to a word are its byte sequence. -/
theorem nibbleBits_word {g : ℕ → ℕ} {w : ℕ} (hg : ∀ t < 16, g t < 16)
    (hw : ∑ t ∈ Finset.range 16, g t * 16 ^ t = w) : nibbleBits 16 g = i2lebsp 64 w := by
  refine bits_eq_of_lebs2ip (by rw [nibbleBits_length, i2lebsp_length]) ?_
  rw [lebs2ip_nibbleBits hg, lebs2ip_i2lebsp, hw, Nat.mod_eq_of_lt]
  rw [← hw]
  exact lt_of_lt_of_eq (sum_nibbles_lt hg) (by norm_num)

/-- The bits of `m + 1` words are the bits of the first `m`, then the 64 bits of word `m`. -/
theorem wordsBits_succ (m : ℕ) (w : ℕ → ℕ) :
    wordsBits (m + 1) w = wordsBits m w ++ i2lebsp 64 (w m) := by
  simp [wordsBits, List.range_succ]

/-- Nibbles that sum to 64-bit words, sixteen to a word, are the byte sequence of the
words. -/
theorem nibbleBits_words {m : ℕ} {g w : ℕ → ℕ} (hg : ∀ j < 16 * m, g j < 16)
    (hw : ∀ i < m, ∑ t ∈ Finset.range 16, g (16 * i + t) * 16 ^ t = w i) :
    nibbleBits (16 * m) g = wordsBits m w := by
  induction m with
  | zero => simp [nibbleBits, wordsBits]
  | succ m ih =>
    rw [Nat.mul_succ, nibbleBits_add, wordsBits_succ,
      ih (fun j hj => hg j (by omega)) fun i hi => hw i (by omega),
      nibbleBits_word (fun t ht => hg _ (by omega)) (hw m (by omega))]

/-- A byte sequence is that of its nibbles. -/
theorem nibbleBits_chunk : ∀ (n : ℕ) {L : List Bool}, L.length = 4 * n →
    nibbleBits n (chunk L) = L := by
  intro n L hL
  refine bits_eq_of_lebs2ip (by rw [nibbleBits_length, hL]) ?_
  rw [lebs2ip_nibbleBits fun k _ => chunk_lt L k]
  induction n generalizing L with
  | zero => simp [List.length_eq_zero_iff.1 (by simpa using hL), lebs2ip]
  | succ n ih =>
    have hd : (L.drop 4).length = 4 * n := by rw [List.length_drop]; omega
    have e := ih hd
    have hc : ∀ k, chunk L (k + 1) = chunk (L.drop 4) k := fun k => by
      unfold chunk
      rw [List.drop_drop]
      congr 3
      ring
    rw [Finset.sum_range_succ', Finset.sum_congr rfl fun k _ => by rw [hc k, pow_succ]]
    have hs : ∑ k ∈ Finset.range n, chunk (L.drop 4) k * (16 ^ k * 16)
        = 16 * ∑ k ∈ Finset.range n, chunk (L.drop 4) k * 16 ^ k := by
      rw [Finset.mul_sum]
      exact Finset.sum_congr rfl fun k _ => by ring
    rw [hs, e]
    conv_rhs => rw [← List.take_append_drop 4 L]
    rw [lebs2ip_append, List.length_take, Nat.min_eq_left (by omega)]
    simp [chunk]
    ring

/-- The nibbles of the byte sequence of nibbles. -/
theorem chunk_nibbleBits {n : ℕ} {f : ℕ → ℕ} (hf : ∀ k < n, f k < 16) {k : ℕ} (hk : k < n) :
    chunk (nibbleBits n f) k = f k := by
  obtain ⟨d, rfl⟩ : ∃ d, n = k + (1 + d) := ⟨n - k - 1, by omega⟩
  unfold chunk
  rw [nibbleBits_add, nibbleBits_add,
    List.drop_left' (by rw [nibbleBits_length]), List.take_left' (by
      rw [nibbleBits_length])]
  simp only [nibbleBits, List.range_one, List.flatMap_cons, List.flatMap_nil, List.append_nil,
    Nat.add_zero]
  rw [lebs2ip_i2lebsp]
  exact Nat.mod_eq_of_lt (hf k hk)

end Orchard.Circuit.IronwoodRecovery
