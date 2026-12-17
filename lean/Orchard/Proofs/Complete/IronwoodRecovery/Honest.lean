module

public import Orchard.Proofs.Complete.IronwoodRecovery.Bits
public import Orchard.Proofs.Complete.IronwoodRecovery.CompleteCurve.Regions
public import Orchard.Proofs.Sound.IronwoodRecovery.Keys

/-!
# The cells of an honest prover

The values that the cells of the IronwoodJoinSplit circuit hold for an integer: its
limbs `Reduction.word N k`, its bits `bitCell N i`, and its nibbles `nibOf`. The limbs
with those bits meet what the regions of bits require, and the gadgets over them hold
what the specification computes.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Ecc.CompleteCurve ReductionChip CompleteCurveChip

/-- The cell that holds bit `i` of the integer `N`. -/
def bitCell (N i : ℕ) : Fp := (((N.testBit i).toNat : ℕ) : Fp)

/-- The cell of a bit is Boolean. -/
theorem bitCell_bool (N i : ℕ) : bitCell N i * (bitCell N i - 1) = 0 := bool_mul _

/-- Bit `i` of limb `k` of an integer is its bit `64 * k + i`. -/
theorem testBit_word (N k : ℕ) {i : ℕ} (hi : i < 64) :
    (Reduction.word N k).testBit i = N.testBit (64 * k + i) := by
  unfold Reduction.word
  rw [Nat.testBit_mod_two_pow, Nat.testBit_div_two_pow]
  simp [hi, Nat.add_comm]

/-- A limb of an integer is the sum of its 64 bits. -/
theorem word_pack (N k : ℕ) :
    ((Reduction.word N k : ℕ) : Fp)
      = ∑ i ∈ Finset.range 64, bitCell N (64 * k + i) * ((2 ^ i : ℕ) : Fp) := by
  have a := (Reduction.Bits.assignment_constraints (Reduction.word_lt N k)).pack
  rw [a]
  refine Finset.sum_congr rfl fun i hi => ?_
  unfold bitCell
  rw [testBit_word N k (Finset.mem_range.1 hi)]

/-- The limbs of an integer encode its limbs. -/
theorem limbs_word (n N : ℕ) : Reduction.Limbs n (fun i => ((Reduction.word N i : ℕ) : Fp))
    (Reduction.word N) :=
  fun i _ => ⟨rfl, Reduction.word_lt N i⟩

/-- The cells of the fixed-base multiplication of the base `G` by an integer below
`2^256`, over the bit cells of the integer: they satisfy the constraints of `multiply`,
and the last accumulator holds the multiple. -/
theorem multiply_honest {G : Point} (hG : G ≠ 0) (order : q • G = 0) {t : List (List ℕ)}
    (table : Multiply.WindowTable 63 G (tableCoeff t)) {N : ℕ} (hN : N < 2 ^ 256) :
    ∃ (pt acc : ℕ → Fp × Fp) (ind : ℕ → Fp × Fp × Fp),
      Multiply.Constraints 63 (tableCoeff t) (Multiply.windowBit 256 (bitCell N)) pt acc ind
        ∧ acc 63 = coords (N • G) := by
  obtain ⟨pt, acc, ind, h, hr⟩ := Multiply.complete hG order table (n := 256) (by norm_num)
    N.testBit
  rw [ofBits_testBit hN] at hr
  exact ⟨pt, acc, ind, h, hr⟩

/-- The symbol bit cells depend only on the bit cells below the length. -/
theorem symbolBit_congr {n : ℕ} {f g : ℕ → Fp} (h : ∀ i < n, f i = g i) :
    SinsemillaHash.symbolBit n f = SinsemillaHash.symbolBit n g := by
  funext i j
  unfold SinsemillaHash.symbolBit
  split_ifs with hlt
  · exact h _ hlt
  · rfl

/-- The cells of the Sinsemilla hash of a message whose hash is a point, over bit cells
that hold the message: they satisfy the constraints of `sinsemilla_hash`, and the last
accumulator holds the hash. -/
theorem sinsemilla_honest {S : ℕ → Point} {T : List (Fp × Fp × Fp × Fp)} {Q H : Point}
    {M : List Bool} (full : SinsemillaHash.FullGeneratorTable S T)
    (h : Sinsemilla.hashToPoint S Q M = some H) {bit : ℕ → Fp}
    (hb : ∀ i < M.length, bit i = (((M.getD i false).toNat : ℕ) : Fp)) :
    ∃ (word : ℕ → Fp) (gen acc sum : ℕ → Fp × Fp) (d : ℕ → Fp) (inv : Fp),
      SinsemillaHash.Constraints T Q ((M.length + 9) / 10)
          (SinsemillaHash.symbolBit M.length bit) word gen acc sum d inv
        ∧ acc ((M.length + 9) / 10) = coords H := by
  rw [symbolBit_congr hb]
  exact SinsemillaHash.complete full h

/-- The cells of the fixed-base multiplication of the base `G` by an integer below
`2^255`, over the bit cells of the integer: they satisfy the constraints of `multiply`,
and the last accumulator holds the multiple. -/
theorem multiply_honest255 {G : Point} (hG : G ≠ 0) (order : q • G = 0) {t : List (List ℕ)}
    (table : Multiply.WindowTable 63 G (tableCoeff t)) {N : ℕ} (hN : N < 2 ^ 255) :
    ∃ (pt acc : ℕ → Fp × Fp) (ind : ℕ → Fp × Fp × Fp),
      Multiply.Constraints 63 (tableCoeff t) (Multiply.windowBit 255 (bitCell N)) pt acc ind
        ∧ acc 63 = coords (N • G) := by
  obtain ⟨pt, acc, ind, h, hr⟩ := Multiply.complete hG order table (n := 255) (by norm_num)
    N.testBit
  rw [ofBits_testBit hN] at hr
  exact ⟨pt, acc, ind, h, hr⟩

/-- The cells that blind the point `H` with the multiple of the base `R` by an integer
below `2^256`: those of the multiplication, over the bit cells of the integer, and the
indicators of the addition of the multiple to `H`. -/
theorem blind_honest {R : Point} (hR : R ≠ 0) (order : q • R = 0) {t : List (List ℕ)}
    (table : Multiply.WindowTable 63 R (tableCoeff t)) {r : ℕ} (hr : r < 2 ^ 256) (H : Point) :
    ∃ (pt racc : ℕ → Fp × Fp) (ind : ℕ → Fp × Fp × Fp) (ia ib ic : Fp),
      Multiply.Constraints 63 (tableCoeff t) (Multiply.windowBit 256 (bitCell r)) pt racc ind
        ∧ Add.Compact.Constraints (coords H) (racc 63) (coords (H + r • R)) ia ib ic := by
  obtain ⟨pt, racc, ind, h, e⟩ := multiply_honest hR order table hr
  exact ⟨pt, racc, ind, _, _, _, h, e ▸ Add.Compact.assignment_constraints H (r • R)⟩

/-! ## Digests and their reductions -/

set_option exponentiation.threshold 512 in
/-- The cells of the reduction modulo the scalar modulus of a digest below `2^512`,
over the limbs of the digest: the remainder cells hold the limbs of the remainder. -/
theorem reduce_scalar_honest {H : ℕ} (hH : H < 2 ^ 512) :
    ∃ quot c k k' : ℕ → Fp,
      Reduction.Reduce.Constraints (fun i => ((Reduction.word H i : ℕ) : Fp)) quot
        (fun i => ((Reduction.word (H % q) i : ℕ) : Fp)) c (fun i => (scalarWords i : Fp))
        (fun i => (scalarMaxWords i : Fp)) k k' := by
  obtain ⟨quot, c, k, k', h⟩ := Reduction.Reduce.complete (d := Reduction.word H)
    (fun i _ => Reduction.word_lt H i)
    (fun i hi => (scalarWords_limbs i hi).2) value_scalarWords
    (fun i hi => (scalarMaxWords_limbs i hi).2) value_scalarMaxWords
    (by unfold Halo2.Gadgets.Pasta.q; norm_num)
  rw [Reduction.value_word_of_lt (n := 8) hH] at h
  exact ⟨quot, c, k, k', h⟩

set_option exponentiation.threshold 512 in
/-- The cells of the reduction modulo the base modulus of a digest below `2^512`, over
the limbs of the digest: the remainder cells hold the limbs of the remainder. -/
theorem reduce_base_honest {H : ℕ} (hH : H < 2 ^ 512) :
    ∃ quot c k k' : ℕ → Fp,
      Reduction.Reduce.Constraints (fun i => ((Reduction.word H i : ℕ) : Fp)) quot
        (fun i => ((Reduction.word (H % p) i : ℕ) : Fp)) c (fun i => (baseWords i : Fp))
        (fun i => (baseMaxWords i : Fp)) k k' := by
  obtain ⟨quot, c, k, k', h⟩ := Reduction.Reduce.complete (d := Reduction.word H)
    (fun i _ => Reduction.word_lt H i)
    (fun i hi => (baseWords_limbs i hi).2) value_baseWords
    (fun i hi => (baseMaxWords_limbs i hi).2) value_baseMaxWords
    (by unfold Halo2.Gadgets.Pasta.p; norm_num)
  rw [Reduction.value_word_of_lt (n := 8) hH] at h
  exact ⟨quot, c, k, k', h⟩

/-! ## Field elements and their limbs -/

/-- A field element is packed from the limbs of an integer below `2^256` that it is the
cast of. -/
theorem baseFromWords_of {x : Fp} {limb : ℕ → Fp} {N : ℕ} (hN : N < 2 ^ 256)
    (h : ∀ k < 4, limb k = ((Reduction.word N k : ℕ) : Fp)) (hx : x = ((N : ℕ) : Fp)) :
    Reduction.BaseFromWords.Constraints x limb := by
  have key := Reduction.BaseFromWords.assignment_constraints (Reduction.word N)
  rw [Reduction.value_word_of_lt (n := 4) hN] at key
  unfold Reduction.BaseFromWords.Constraints at key ⊢
  rw [h 0 (by norm_num), h 1 (by norm_num), h 2 (by norm_num), h 3 (by norm_num), hx]
  exact key

/-- The canonical integer of a base field element is below `2^256`. -/
theorem val_lt_pow (x : Fp) : x.val < 2 ^ 256 :=
  lt_trans (ZMod.val_lt x) (by unfold p; norm_num)

/-! ## Nibbles -/

/-- The cell that holds nibble `j` of a byte sequence, the low nibble of each byte
first. -/
def nibbleCell (bits : List Bool) (j : ℕ) : Fp :=
  ((lebs2ip ((bits.drop (4 * j)).take 4) : ℕ) : Fp)

/-- The integer of at most `n` bits is below `2^n`. -/
theorem lebs2ip_lt : ∀ (L : List Bool) (n : ℕ), L.length ≤ n → lebs2ip L < 2 ^ n
  | [], n, _ => by simp [lebs2ip]
  | b :: bs, 0, h => by simp at h
  | b :: bs, n + 1, h => by
    have ih := lebs2ip_lt bs n (by simpa using h)
    rw [Sinsemilla.lebs2ip_cons, pow_succ]
    cases b <;> simp <;> omega

/-- The cell of a nibble of a byte sequence is a nibble. -/
theorem nibbleCell_below (bits : List Bool) (j : ℕ) : Below 16 (nibbleCell bits j) :=
  ⟨_, lebs2ip_lt _ 4 (by simp), rfl⟩

/-- The cell that holds nibble `j` of a sequence of 64-bit words, the least significant
nibble of each word first. -/
def nibOf (w : ℕ → ℕ) (j : ℕ) : Fp := ((w (j / 16) / 16 ^ (j % 16) % 16 : ℕ) : Fp)

/-- The cell of a nibble of a word is a nibble. -/
theorem nibOf_below (w : ℕ → ℕ) (j : ℕ) : Below 16 (nibOf w j) :=
  ⟨_, Nat.mod_lt _ (by norm_num), rfl⟩

/-- An integer modulo `16^k` is the sum of its first `k` hexadecimal digits. -/
theorem sum_nibbles (n : ℕ) : ∀ k : ℕ,
    ∑ j ∈ Finset.range k, n / 16 ^ j % 16 * 16 ^ j = n % 16 ^ k
  | 0 => by simp [Nat.mod_one]
  | k + 1 => by
    rw [Finset.sum_range_succ, sum_nibbles n k, Nat.mod_pow_succ]
    ring

/-- A 64-bit word is the sum of its sixteen nibbles. -/
theorem nibOf_pack {w : ℕ → ℕ} {g : ℕ} (hw : w g < 2 ^ 64) :
    ((w g : ℕ) : Fp) = ∑ j ∈ Finset.range 16, nibOf w (16 * g + j) * ((16 ^ j : ℕ) : Fp) := by
  have e : ∀ j ∈ Finset.range 16, nibOf w (16 * g + j) * ((16 ^ j : ℕ) : Fp)
      = ((w g / 16 ^ j % 16 * 16 ^ j : ℕ) : Fp) := by
    intro j hj
    have hj' := Finset.mem_range.mp hj
    unfold nibOf
    rw [show (16 * g + j) / 16 = g by omega, show (16 * g + j) % 16 = j by omega]
    push_cast
    rfl
  rw [Finset.sum_congr rfl e, ← Nat.cast_sum, sum_nibbles, Nat.mod_eq_of_lt (by simpa using hw)]

end Orchard.Circuit.IronwoodRecovery
