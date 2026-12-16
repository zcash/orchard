module

public import Orchard.Proofs.IronwoodRecovery.Cells

/-!
# The reduction chip is satisfiable

The converse of `Orchard/Proofs/Sound/IronwoodRecovery/Reduction.lean` and of the
components of `Orchard/Proofs/Sound/IronwoodRecovery/Reduction/Regions.lean`: cells
that satisfy the constraints of an instruction of
`Halo2.Gadgets.Utilities.Reduction` make regions that satisfy the constraints of its
component in the transcription.

`ReductionChip.wordsRegion` is the region of words with their bits, and
`ReductionChip.equalityRegion` the region of the rows of an integer equality. Each
shape of the chip is proved of one of them. For each component `C` of `reduce`,
`require_base_words`, and `base_words`:

- `ReductionChip.reduceScalarCells`, `reduceBaseCells`, `requireBaseWordsCells`, and
  `baseWordsCells` are its cells, built from the cells of the instruction;
- `Component.«C».of_constraints` proves the constraints of the component from those of
  the instruction; and
- `Component.«C».complete` gives, for every honest input, cells that satisfy the
  constraints of the component and hold the input and the output of the instruction.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

namespace ReductionChip

/-! ## Words with their bits -/

/-- The region that holds the word `x k` in advice column 49 at the offset `rows * k`,
and its bits in advice columns 51 to 58, eight to a row from that offset. -/
def wordsRegion (rows : ℕ) (x : ℕ → Fp) : Region Fp where
  advice c o :=
    if c = 49 then (if o.toNat % rows = 0 then x (o.toNat / rows) else 0)
    else ((((x (o.toNat / rows)).val.testBit (8 * (o.toNat % rows) + (c - 51))).toNat : ℕ) : Fp)
  fixed _ _ := 0

/-- The field element of a bit satisfies the equation of a bit. -/
theorem bool_mul (b : Bool) : ((b.toNat : ℕ) : Fp) * (((b.toNat : ℕ) : Fp) - 1) = 0 := by
  cases b <;> simp

/-- Every row of a region of words satisfies the gate `bounded integer bit`. -/
theorem wordsRegion_bool (rows : ℕ) (x : ℕ → Fp) (o : ℤ) :
    Gate.«bounded integer bit» (wordsRegion rows x) o :=
  ⟨bool_mul _, bool_mul _, bool_mul _, bool_mul _, bool_mul _, bool_mul _, bool_mul _,
    bool_mul _⟩

/-- A region of words holds word `k` in advice column 49 at the offset `rows * k`. -/
theorem wordsRegion_word {rows : ℕ} (hrows : 0 < rows) (x : ℕ → Fp) (k : ℕ) :
    (wordsRegion rows x).advice 49 ((rows * k : ℕ) : ℤ) = x k := by
  simp only [wordsRegion, Int.toNat_natCast, Nat.mul_mod_right, Nat.mul_div_cancel_left _ hrows,
    ite_true]

/-- Bit cell `i` of word `k` of a region of words holds bit `i` of the word. -/
theorem wordsRegion_bit {rows : ℕ} (x : ℕ → Fp) (k : ℕ) {i : ℕ} (hi : i < 8 * rows) :
    bit (wordsRegion rows x) ((rows * k : ℕ) : ℤ) i
      = ((((x k).val.testBit i).toNat : ℕ) : Fp) := by
  have hrows : 0 < rows := by omega
  have h8 : i / 8 < rows := by omega
  have e : ((rows * k : ℕ) : ℤ) + ((i / 8 : ℕ) : ℤ) = ((rows * k + i / 8 : ℕ) : ℤ) := by
    push_cast
    rfl
  have e1 : (rows * k + i / 8) / rows = k := by
    rw [Nat.mul_add_div hrows, Nat.div_eq_of_lt h8, Nat.add_zero]
  have e2 : (rows * k + i / 8) % rows = i / 8 := by
    rw [Nat.mul_add_mod, Nat.mod_eq_of_lt h8]
  have e3 : 8 * (i / 8) + (51 + i % 8 - 51) = i := by omega
  have hc : 51 + i % 8 ≠ 49 := by omega
  simp only [bit, wordsRegion, e, Int.toNat_natCast, e1, e2, e3, ite_eq_right hc]

/-- A word below `2 ^ width` and its bits satisfy the constraints of `assign_bits`. -/
theorem wordsRegion_bits {rows width : ℕ} (hwidth : width ≤ 67) (hrows : width ≤ 8 * rows)
    (hpos : 0 < rows) {x : ℕ → Fp} {k : ℕ} (hx : Below (2 ^ width) (x k)) :
    Reduction.Bits.Constraints width ((wordsRegion rows x).advice 49 ((rows * k : ℕ) : ℤ))
      (bit (wordsRegion rows x) ((rows * k : ℕ) : ℤ)) := by
  obtain ⟨n, hn, e⟩ := hx
  have hp : n < p := by
    have h1 : 2 ^ width ≤ 2 ^ 67 := Nat.pow_le_pow_right (by norm_num) hwidth
    have h2 : 2 ^ 67 < p := by unfold p; norm_num
    omega
  have hv : (x k).val = n := by rw [e, ZMod.val_natCast_of_lt hp]
  have hb : ∀ i < width, bit (wordsRegion rows x) ((rows * k : ℕ) : ℤ) i
      = (((n.testBit i).toNat : ℕ) : Fp) := fun i hi => by
    rw [wordsRegion_bit x k (by omega), hv]
  have a := Reduction.Bits.assignment_constraints hn
  refine ⟨fun i hi => by rw [hb i hi]; exact bool_mul _, ?_⟩
  rw [wordsRegion_word hpos, e]
  exact a.pack.trans (Finset.sum_congr rfl fun i hi => by rw [hb i (Finset.mem_range.mp hi)])

/-- The gate `pack bounded integer` at an offset, from the constraints of `assign_bits`
on the word and the 64 bits at that offset. -/
theorem pack64 {r : Region Fp} {o : ℤ}
    (h : Reduction.Bits.Constraints 64 (r.advice 49 o) (bit r o)) :
    Gate.«pack bounded integer» r o := by
  constructor
  have e := h.pack
  simp only [Finset.sum_range_succ, Finset.sum_range_zero, bit, Nat.zero_mod, Nat.zero_div,
    Nat.cast_zero, add_zero, zero_add] at e
  simp only [OfNat.ofNat]
  norm_num at e ⊢
  linear_combination e

/-- The gate `pack bounded integer` of a carry at an offset, from the constraints of
`assign_bits` on the carry and the 67 bits at that offset. -/
theorem pack67 {r : Region Fp} {o : ℤ}
    (h : Reduction.Bits.Constraints 67 (r.advice 49 o) (bit r o)) :
    Gate.«pack bounded integer #1» r o := by
  constructor
  have e := h.pack
  simp only [Finset.sum_range_succ, Finset.sum_range_zero, bit, Nat.zero_mod, Nat.zero_div,
    Nat.cast_zero, add_zero, zero_add] at e
  simp only [OfNat.ofNat]
  norm_num at e ⊢
  linear_combination e

/-- An offset that is a multiple of the rows of a word is `rows` times the index of its word. -/
theorem offset_eq {rows : ℕ} {o : ℤ} (ho : 0 ≤ o) (hm : o.toNat % rows = 0) :
    o = ((rows * (o.toNat / rows) : ℕ) : ℤ) := by
  have := Nat.div_add_mod o.toNat rows
  omega

/-- A region of words of 64 bits, eight rows to a word, satisfies the gate
`pack bounded integer` at the offset of a word below `2 ^ 64`. -/
theorem wordsRegion_pack64 {x : ℕ → Fp} (o : ℤ) (hx : Below (2 ^ 64) (x (o.toNat / 8)))
    (ho : 0 ≤ o) (hm : o.toNat % 8 = 0) : Gate.«pack bounded integer» (wordsRegion 8 x) o := by
  rw [offset_eq ho hm]
  exact pack64 (wordsRegion_bits (by norm_num) (by norm_num) (by norm_num) hx)

/-- A region of carries of 67 bits, nine rows to a carry, satisfies the gate
`pack bounded integer` at the offset of a carry below `2 ^ 67`. -/
theorem wordsRegion_pack67 {x : ℕ → Fp} (o : ℤ) (hx : Below (2 ^ 67) (x (o.toNat / 9)))
    (ho : 0 ≤ o) (hm : o.toNat % 9 = 0) :
    Gate.«pack bounded integer #1» (wordsRegion 9 x) o := by
  rw [offset_eq ho hm]
  exact pack67 (wordsRegion_bits (by norm_num) (by norm_num) (by norm_num) hx)

/-- The bit cells past bit 67 of a carry below `2 ^ 67` are zero. -/
theorem wordsRegion_padding {x : ℕ → Fp} (c : ℕ) (o : ℤ)
    (hx : Below (2 ^ 67) (x (o.toNat / 9))) (hc : 52 ≤ c)
    (h : 67 ≤ 8 * (o.toNat % 9) + (c - 51)) : (wordsRegion 9 x).advice c o = 0 := by
  obtain ⟨n, hn, e⟩ := hx
  have hp : n < p := lt_trans hn (by unfold p; norm_num)
  have hc' : c ≠ 49 := by omega
  have hb : n.testBit (8 * (o.toNat % 9) + (c - 51)) = false :=
    Nat.testBit_lt_two_pow (lt_of_lt_of_le hn (Nat.pow_le_pow_right (by norm_num) h))
  simp only [wordsRegion, ite_eq_right hc', e, ZMod.val_natCast_of_lt hp, hb]
  rfl

/-- The tactic that proves a shape of a region of words. -/
local macro "words_shape " h:term : tactic =>
  `(tactic| (
    constructor
    all_goals first
      | exact wordsRegion_bool _ _ _
      | exact wordsRegion_pack64 _ ($h _ (by decide)) (by decide) (by decide)
      | exact wordsRegion_pack67 _ ($h _ (by decide)) (by decide) (by decide)
      | exact wordsRegion_padding _ _ ($h _ (by decide)) (by decide) (by decide)))

/-- A region of five words below `2 ^ 64` satisfies the shape `range-checked limbs`. -/
theorem wordsRegion_limbs5 {x : ℕ → Fp} (h : ∀ i < 5, Below (2 ^ 64) (x i)) :
    Shape.«range-checked limbs» (wordsRegion 8 x) := by
  words_shape h

/-- A region of four words below `2 ^ 64` satisfies the shape `range-checked limbs #1`. -/
theorem wordsRegion_limbs4 {x : ℕ → Fp} (h : ∀ i < 4, Below (2 ^ 64) (x i)) :
    Shape.«range-checked limbs #1» (wordsRegion 8 x) := by
  words_shape h

/-- A region of four words below `2 ^ 64` satisfies the shape `range-check base words`. -/
theorem wordsRegion_base {x : ℕ → Fp} (h : ∀ i < 4, Below (2 ^ 64) (x i)) :
    Shape.«range-check base words» (wordsRegion 8 x) := by
  words_shape h

/-- A region of eight carries below `2 ^ 67` satisfies the shape `range-checked carries`. -/
theorem wordsRegion_carries8 {x : ℕ → Fp} (h : ∀ i < 8, Below (2 ^ 67) (x i)) :
    Shape.«range-checked carries» (wordsRegion 9 x) := by
  words_shape h

/-- A region of four carries below `2 ^ 67` satisfies the shape `range-checked carries #1`. -/
theorem wordsRegion_carries4 {x : ℕ → Fp} (h : ∀ i < 4, Below (2 ^ 67) (x i)) :
    Shape.«range-checked carries #1» (wordsRegion 9 x) := by
  words_shape h

/-! ## Integer equalities -/

/-- The region of an integer equality: on row `i`, the products `mult j i` against the
fixed multipliers `fix j i` for `j < 4`, the addend, the target, and the carry. -/
def equalityRegion (mult fix : ℕ → ℕ → Fp) (addend target carry : ℕ → Fp) : Region Fp where
  advice c o :=
    if c = 48 then addend o.toNat
    else if c = 49 then target o.toNat
    else if c = 50 then carry o.toNat
    else mult (c - 44) o.toNat
  fixed c o := fix (c - 5) o.toNat

/-- A row of the region of an integer equality satisfies the gate, when its cells
satisfy the equation of the row. -/
theorem equalityRegion_gate {mult fix : ℕ → ℕ → Fp} {addend target carry : ℕ → Fp} (o : ℤ)
    (ho : 0 ≤ o)
    (h : carry o.toNat + addend o.toNat - target o.toNat
        - carry (o.toNat + 1) * ((2 ^ 64 : ℕ) : Fp)
        + (mult 0 o.toNat * fix 0 o.toNat + mult 1 o.toNat * fix 1 o.toNat
          + mult 2 o.toNat * fix 2 o.toNat + mult 3 o.toNat * fix 3 o.toNat) = 0) :
    Gate.«integer equality with carries» (equalityRegion mult fix addend target carry) o := by
  constructor
  have e : (o + 1).toNat = o.toNat + 1 := by omega
  show carry o.toNat + addend o.toNat - target o.toNat
      - carry (o + 1).toNat * ((2 ^ 64 : ℕ) : Fp)
      + mult 0 o.toNat * fix 0 o.toNat + mult 1 o.toNat * fix 1 o.toNat
      + mult 2 o.toNat * fix 2 o.toNat + mult 3 o.toNat * fix 3 o.toNat = 0
  rw [e]
  linear_combination h

/-- The multiplicand of column `j` on row `i` of the long multiplication of `reduce`. -/
def mulMult (quot : ℕ → Fp) (j i : ℕ) : Fp := if j ≤ i ∧ i - j < 5 then quot (i - j) else 0

/-- The fixed multiplier of column `j` on row `i` of the long multiplication. -/
def mulFix (m : ℕ → ℕ) (j i : ℕ) : Fp := if j ≤ i ∧ i - j < 5 then (m j : Fp) else 0

/-- The multiplicand of column `j` of a row of an addition: the limb, in column 0. -/
def addMult (limb : ℕ → Fp) (j i : ℕ) : Fp := if j = 0 then limb i else 0

/-- The fixed multiplier of column `j` of a row of an addition: one, in column 0. -/
def addFix (j _i : ℕ) : Fp := if j = 0 then 1 else 0

/-- The products of a row of the long multiplication of `reduce` are the sum, over the four
columns of the row, of the multiplicand times the fixed multiplier. -/
theorem products_eq (quot : ℕ → Fp) (m : ℕ → ℕ) (i : ℕ) :
    Reduction.Reduce.products quot (fun i => (m i : Fp)) i
      = mulMult quot 0 i * mulFix m 0 i + mulMult quot 1 i * mulFix m 1 i
        + mulMult quot 2 i * mulFix m 2 i + mulMult quot 3 i * mulFix m 3 i := by
  have e : ∀ (c : Prop) [Decidable c] (a b : Fp),
      (if c then a else 0) * (if c then b else 0) = if c then a * b else 0 := by
    intro c _ a b
    split_ifs <;> simp
  simp only [Reduction.Reduce.products, Finset.sum_range_succ, Finset.sum_range_zero, zero_add,
    mulMult, mulFix, e]

/-- The region of limbs that the chip assigns as constants, one to a row of advice
column 49. -/
def limbsRegion (t : ℕ → ℕ) : Region Fp where
  advice _ o := (t o.toNat : Fp)
  fixed _ _ := 0

/-- The region that binds a field element to its four limbs. -/
def bindRegion (x : Fp) (limb : ℕ → Fp) : Region Fp where
  advice c _ := if c = 49 then x else limb (c - 44)
  fixed _ _ := 0

/-- The tactic that proves a shape of a region of an integer equality from the rows
`h` of its `Carries.Constraints`, and a shape of a region of constant limbs. -/
local macro "equality_shape " h:term : tactic =>
  `(tactic| (
    constructor
    all_goals first
      | rfl
      | exact ($h).first
      | exact ($h).last
      | exact equalityRegion_gate _ (by decide) (($h).step _ (by decide))
      | (show (mulFix _ _ _ : Fp) = _; norm_num [mulFix, scalarWords, baseWords])
      | (show (addFix _ _ : Fp) = _; norm_num [addFix])))

/-- The region of the integer equality of `reduce` modulo the scalar modulus satisfies the shape
`integer equality`, when its rows satisfy the constraints of the carries. -/
theorem equalityRegion_scalar {quot addend target carry : ℕ → Fp}
    (h : Reduction.Carries.Constraints 8 (fun i => mulMult quot 0 i * mulFix scalarWords 0 i
        + mulMult quot 1 i * mulFix scalarWords 1 i + mulMult quot 2 i * mulFix scalarWords 2 i
        + mulMult quot 3 i * mulFix scalarWords 3 i)
      (fun i => if i < 4 then addend i else 0) target carry) :
    Shape.«integer equality» (equalityRegion (mulMult quot) (mulFix scalarWords)
      (fun i => if i < 4 then addend i else 0) target carry) := by
  equality_shape h

/-- The region of the integer equality of `reduce` modulo the base modulus satisfies the shape
`integer equality #2`, when its rows satisfy the constraints of the carries. -/
theorem equalityRegion_base {quot addend target carry : ℕ → Fp}
    (h : Reduction.Carries.Constraints 8 (fun i => mulMult quot 0 i * mulFix baseWords 0 i
        + mulMult quot 1 i * mulFix baseWords 1 i + mulMult quot 2 i * mulFix baseWords 2 i
        + mulMult quot 3 i * mulFix baseWords 3 i)
      (fun i => if i < 4 then addend i else 0) target carry) :
    Shape.«integer equality #2» (equalityRegion (mulMult quot) (mulFix baseWords)
      (fun i => if i < 4 then addend i else 0) target carry) := by
  equality_shape h

/-- The region of the integer equality of an addition of limbs satisfies the shape
`integer equality #1`, when its rows satisfy the constraints of the carries. -/
theorem equalityRegion_add {limb addend target carry : ℕ → Fp}
    (h : Reduction.Carries.Constraints 4 (fun i => addMult limb 0 i * addFix 0 i
        + addMult limb 1 i * addFix 1 i + addMult limb 2 i * addFix 2 i
        + addMult limb 3 i * addFix 3 i) addend target carry) :
    Shape.«integer equality #1» (equalityRegion (addMult limb) addFix addend target carry) := by
  equality_shape h

/-- The region of the limbs of the scalar modulus less one satisfies the shape
`modulus minus one limbs`. -/
theorem limbsRegion_scalarMax : Shape.«modulus minus one limbs» (limbsRegion scalarMaxWords) := by
  constructor
  all_goals
    show ((scalarMaxWords _ : ℕ) : Fp) = _
    norm_num [scalarMaxWords]

/-- The region of the limbs of the base modulus less one satisfies the shape
`modulus minus one limbs #1`. -/
theorem limbsRegion_baseMax : Shape.«modulus minus one limbs #1» (limbsRegion baseMaxWords) := by
  constructor
  all_goals
    show ((baseMaxWords _ : ℕ) : Fp) = _
    norm_num [baseMaxWords]

/-- The region of the limbs of the base modulus less one satisfies the shape
`maximum base limbs`. -/
theorem limbsRegion_maximumBase : Shape.«maximum base limbs» (limbsRegion baseMaxWords) := by
  constructor
  all_goals
    show ((baseMaxWords _ : ℕ) : Fp) = _
    norm_num [baseMaxWords]

/-- The region that binds a field element to its limbs satisfies its shape, when the two satisfy
the constraints of `base_from_words`. -/
theorem bindRegion_shape {x : Fp} {limb : ℕ → Fp}
    (h : Reduction.BaseFromWords.Constraints x limb) :
    Shape.«bind canonical base field limbs» (bindRegion x limb) :=
  ⟨⟨h⟩⟩

/-! ## The cells of each component -/

/-- The cells of `reduce` modulo the scalar modulus, from the digest limbs, the quotient,
remainder, and complement limbs, and the carries of its two integer equalities. -/
def reduceScalarCells (digest quot r c carry carry' : ℕ → Fp) :
    Component.«utilities.reduction.reduce».Cells Fp where
  «utilities.reduction.witness_words #0» := wordsRegion 8 quot
  «utilities.reduction.witness_words #1» := wordsRegion 8 r
  «utilities.reduction.witness_words #2» := wordsRegion 8 c
  «quotient and remainder» :=
    ⟨equalityRegion (mulMult quot) (mulFix scalarWords) (fun i => if i < 4 then r i else 0)
      digest carry, wordsRegion 9 fun k => carry (k + 1)⟩
  «modulus minus one limbs» := limbsRegion scalarMaxWords
  «canonical remainder» :=
    ⟨equalityRegion (addMult r) addFix c (fun i => (scalarMaxWords i : Fp)) carry',
      wordsRegion 9 fun k => carry' (k + 1)⟩

/-- The cells of `reduce` modulo the base modulus. -/
def reduceBaseCells (digest quot r c carry carry' : ℕ → Fp) :
    Component.«utilities.reduction.reduce #1».Cells Fp where
  «utilities.reduction.witness_words #0» := wordsRegion 8 quot
  «utilities.reduction.witness_words #1» := wordsRegion 8 r
  «utilities.reduction.witness_words #2» := wordsRegion 8 c
  «quotient and remainder» :=
    ⟨equalityRegion (mulMult quot) (mulFix baseWords) (fun i => if i < 4 then r i else 0)
      digest carry, wordsRegion 9 fun k => carry (k + 1)⟩
  «modulus minus one limbs» := limbsRegion baseMaxWords
  «canonical remainder» :=
    ⟨equalityRegion (addMult r) addFix c (fun i => (baseMaxWords i : Fp)) carry',
      wordsRegion 9 fun k => carry' (k + 1)⟩

/-- The cells of `require_base_words`, from the limbs, the complement limbs, and the
carries. -/
def requireBaseWordsCells (limb c carry : ℕ → Fp) :
    Component.«utilities.reduction.require_base_words».Cells Fp where
  «range-check base words» := wordsRegion 8 limb
  «utilities.reduction.witness_words» := wordsRegion 8 c
  «maximum base limbs» := limbsRegion baseMaxWords
  «canonical base words» :=
    ⟨equalityRegion (addMult limb) addFix c (fun i => (baseMaxWords i : Fp)) carry,
      wordsRegion 9 fun k => carry (k + 1)⟩

/-- The cells of `base_words`, from the field element, its limbs, the complement limbs,
and the carries. -/
def baseWordsCells (x : Fp) (limb c carry : ℕ → Fp) :
    Component.«utilities.reduction.base_words».Cells Fp where
  «utilities.reduction.witness_words» := wordsRegion 8 limb
  «bind canonical base field limbs» := bindRegion x limb
  «utilities.reduction.require_base_words» := requireBaseWordsCells limb c carry

/-- The cells of `reduce` modulo the scalar modulus hold limb `i` of the digest as the target of
row `i` of the integer equality. -/
theorem reduceScalarCells_digest (digest quot r c carry carry' : ℕ → Fp) (i : ℕ) :
    (reduceScalarCells digest quot r c carry
      carry').«quotient and remainder».«integer equality».advice 49 i = digest i := by
  simp [reduceScalarCells, equalityRegion]

/-- The cells of `reduce` modulo the scalar modulus hold limb `i` of the remainder at the offset
`8 * i` of its region of words. -/
theorem reduceScalarCells_remainder (digest quot r c carry carry' : ℕ → Fp) (i : ℕ) :
    (reduceScalarCells digest quot r c carry carry').«utilities.reduction.witness_words #1».advice
      49 ((8 * i : ℕ) : ℤ) = r i :=
  wordsRegion_word (by norm_num) r i

/-- The cells of `reduce` modulo the base modulus hold limb `i` of the digest as the target of
row `i` of the integer equality. -/
theorem reduceBaseCells_digest (digest quot r c carry carry' : ℕ → Fp) (i : ℕ) :
    (reduceBaseCells digest quot r c carry
      carry').«quotient and remainder».«integer equality».advice 49 i = digest i := by
  simp [reduceBaseCells, equalityRegion]

/-- The cells of `reduce` modulo the base modulus hold limb `i` of the remainder at the offset
`8 * i` of its region of words. -/
theorem reduceBaseCells_remainder (digest quot r c carry carry' : ℕ → Fp) (i : ℕ) :
    (reduceBaseCells digest quot r c carry carry').«utilities.reduction.witness_words #1».advice
      49 ((8 * i : ℕ) : ℤ) = r i :=
  wordsRegion_word (by norm_num) r i

/-- The cells of `require_base_words` hold limb `i` at the offset `8 * i` of the region that
range-checks the limbs. -/
theorem requireBaseWordsCells_limb (limb c carry : ℕ → Fp) (i : ℕ) :
    (requireBaseWordsCells limb c carry).«range-check base words».advice 49 ((8 * i : ℕ) : ℤ)
      = limb i :=
  wordsRegion_word (by norm_num) limb i

/-- The cells of `require_base_words` hold limb `i` as the multiplicand of row `i` of the
integer equality. -/
theorem requireBaseWordsCells_multiplicand (limb c carry : ℕ → Fp) (i : ℕ) :
    (requireBaseWordsCells limb c carry).«canonical base words».«integer equality».advice 44 i
      = limb i := by
  simp [requireBaseWordsCells, equalityRegion, addMult]

/-- The cells of `base_words` hold the field element in the region that binds it to its limbs.
-/
theorem baseWordsCells_value (x : Fp) (limb c carry : ℕ → Fp) :
    (baseWordsCells x limb c carry).«bind canonical base field limbs».advice 49 0 = x := by
  simp [baseWordsCells, bindRegion]

/-- The cells of `base_words` hold limb `i` at the offset `8 * i` of its region of words. -/
theorem baseWordsCells_limb (x : Fp) (limb c carry : ℕ → Fp) (i : ℕ) :
    (baseWordsCells x limb c carry).«utilities.reduction.witness_words».advice 49
      ((8 * i : ℕ) : ℤ) = limb i :=
  wordsRegion_word (by norm_num) limb i

/-- The rows of an addition of limbs, as the rows of its region. -/
theorem addRows {limb addend target carry : ℕ → Fp}
    (h : Reduction.Carries.Constraints 4 limb addend target carry) :
    Reduction.Carries.Constraints 4 (fun i => addMult limb 0 i * addFix 0 i
        + addMult limb 1 i * addFix 1 i + addMult limb 2 i * addFix 2 i
        + addMult limb 3 i * addFix 3 i) addend target carry :=
  h.congr (fun i _ => by simp [addMult, addFix]) (fun _ _ => rfl) (fun _ _ => rfl)

end ReductionChip

open ReductionChip

/-- The tactic that proves the constraints of a namespace or a component whose regions
and namespaces are the terms listed: every other field is a copy between cells that
hold the same value by definition. -/
local macro "copies_or " ts:term,* : tactic =>
  `(tactic| (
    constructor
    all_goals first
      $[| exact $ts]*
      | exact rfl))

-- Each of the copies of the component is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- Cells that satisfy the constraints of `reduce` for the scalar modulus make a
component of the circuit. -/
theorem Arithmetic.Component.«utilities.reduction.reduce».of_constraints
    {digest quot r c carry carry' : ℕ → Fp}
    (h : Reduction.Reduce.Constraints digest quot r c (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) carry carry') :
    Component.«utilities.reduction.reduce».Constraints
      (reduceScalarCells digest quot r c carry carry') := by
  have hm : Namespace.«quotient and remainder».Constraints
      (reduceScalarCells digest quot r c carry carry').«quotient and remainder» := by
    copies_or equalityRegion_scalar
        (h.mul.congr (fun i _ => products_eq quot scalarWords i) (fun _ _ => rfl) fun _ _ => rfl),
      wordsRegion_carries8 h.mul.range
  have hc : Namespace.«canonical remainder».Constraints
      (reduceScalarCells digest quot r c carry carry').«canonical remainder» := by
    copies_or equalityRegion_add (addRows h.canonical.rows),
      wordsRegion_carries4 h.canonical.rows.range
  copies_or hm, hc, wordsRegion_limbs5 h.q_range, wordsRegion_limbs4 h.r_range,
    wordsRegion_limbs4 h.canonical.c_range, limbsRegion_scalarMax

-- Each of the copies of the component is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- Cells that satisfy the constraints of `reduce` for the base modulus make a component
of the circuit. -/
theorem Arithmetic.Component.«utilities.reduction.reduce #1».of_constraints
    {digest quot r c carry carry' : ℕ → Fp}
    (h : Reduction.Reduce.Constraints digest quot r c (fun i => (baseWords i : Fp))
      (fun i => (baseMaxWords i : Fp)) carry carry') :
    Component.«utilities.reduction.reduce #1».Constraints
      (reduceBaseCells digest quot r c carry carry') := by
  have hm : Namespace.«quotient and remainder #1».Constraints
      (reduceBaseCells digest quot r c carry carry').«quotient and remainder» := by
    copies_or equalityRegion_base
        (h.mul.congr (fun i _ => products_eq quot baseWords i) (fun _ _ => rfl) fun _ _ => rfl),
      wordsRegion_carries8 h.mul.range
  have hc : Namespace.«canonical remainder».Constraints
      (reduceBaseCells digest quot r c carry carry').«canonical remainder» := by
    copies_or equalityRegion_add (addRows h.canonical.rows),
      wordsRegion_carries4 h.canonical.rows.range
  copies_or hm, hc, wordsRegion_limbs5 h.q_range, wordsRegion_limbs4 h.r_range,
    wordsRegion_limbs4 h.canonical.c_range, limbsRegion_baseMax

/-- Cells that satisfy the constraints of `require_base_words` make a component of the
circuit. -/
theorem Arithmetic.Component.«utilities.reduction.require_base_words».of_constraints
    {limb c carry : ℕ → Fp}
    (h : Reduction.RequireBaseWords.Constraints limb c (fun i => (baseMaxWords i : Fp)) carry) :
    Component.«utilities.reduction.require_base_words».Constraints
      (requireBaseWordsCells limb c carry) := by
  have hc : Namespace.«canonical base words».Constraints
      (requireBaseWordsCells limb c carry).«canonical base words» := by
    copies_or equalityRegion_add (addRows h.canonical.rows),
      wordsRegion_carries4 h.canonical.rows.range
  copies_or hc, wordsRegion_base h.range, wordsRegion_limbs4 h.canonical.c_range,
    limbsRegion_maximumBase

/-- Cells that satisfy the constraints of `base_words` make a component of the
circuit. -/
theorem Arithmetic.Component.«utilities.reduction.base_words».of_constraints
    {x : Fp} {limb c carry : ℕ → Fp}
    (h : Reduction.BaseWords.Constraints x limb c (fun i => (baseMaxWords i : Fp)) carry) :
    Component.«utilities.reduction.base_words».Constraints (baseWordsCells x limb c carry) := by
  copies_or Component.«utilities.reduction.require_base_words».of_constraints h.canonical,
    wordsRegion_limbs4 h.canonical.range, bindRegion_shape h.bind

/-- For every digest of eight limbs, there are cells that satisfy the constraints of
`reduce` modulo the scalar modulus, whose target cells hold the digest and whose
remainder cells hold the limbs of its remainder. -/
theorem Arithmetic.Component.«utilities.reduction.reduce».complete {d : ℕ → ℕ}
    (hd : ∀ i < 8, d i < 2 ^ 64) :
    ∃ n : Component.«utilities.reduction.reduce».Cells Fp,
      Component.«utilities.reduction.reduce».Constraints n ∧
      (∀ i : ℕ, n.«quotient and remainder».«integer equality».advice 49 i = (d i : Fp)) ∧
      ∀ i : ℕ, n.«utilities.reduction.witness_words #1».advice 49 ((8 * i : ℕ) : ℤ)
        = (Reduction.word (Reduction.value 8 d % Halo2.Gadgets.Pasta.q) i : Fp) := by
  obtain ⟨quot, c, carry, carry', h⟩ := Reduction.Reduce.complete hd
    (fun i hi => (scalarWords_limbs i hi).2) value_scalarWords
    (fun i hi => (scalarMaxWords_limbs i hi).2) value_scalarMaxWords
    (by unfold Halo2.Gadgets.Pasta.q; norm_num)
  refine ⟨reduceScalarCells _ quot _ c carry carry',
    Component.«utilities.reduction.reduce».of_constraints h, fun i => ?_, fun i => ?_⟩
  · exact reduceScalarCells_digest _ _ _ _ _ _ i
  · exact reduceScalarCells_remainder _ _ _ _ _ _ i

/-- For every digest of eight limbs, there are cells that satisfy the constraints of
`reduce` modulo the base modulus, whose target cells hold the digest and whose remainder
cells hold the limbs of its remainder. -/
theorem Arithmetic.Component.«utilities.reduction.reduce #1».complete {d : ℕ → ℕ}
    (hd : ∀ i < 8, d i < 2 ^ 64) :
    ∃ n : Component.«utilities.reduction.reduce #1».Cells Fp,
      Component.«utilities.reduction.reduce #1».Constraints n ∧
      (∀ i : ℕ, n.«quotient and remainder».«integer equality».advice 49 i = (d i : Fp)) ∧
      ∀ i : ℕ, n.«utilities.reduction.witness_words #1».advice 49 ((8 * i : ℕ) : ℤ)
        = (Reduction.word (Reduction.value 8 d % Halo2.Gadgets.Pasta.p) i : Fp) := by
  obtain ⟨quot, c, carry, carry', h⟩ := Reduction.Reduce.complete hd
    (fun i hi => (baseWords_limbs i hi).2) value_baseWords
    (fun i hi => (baseMaxWords_limbs i hi).2) value_baseMaxWords
    (by unfold Halo2.Gadgets.Pasta.p; norm_num)
  refine ⟨reduceBaseCells _ quot _ c carry carry',
    Component.«utilities.reduction.reduce #1».of_constraints h, fun i => ?_, fun i => ?_⟩
  · exact reduceBaseCells_digest _ _ _ _ _ _ i
  · exact reduceBaseCells_remainder _ _ _ _ _ _ i

/-- For every four limbs that encode an integer below the base modulus, there are cells
that satisfy the constraints of `require_base_words`, whose range-checked cells and
whose multiplicand cells hold the limbs. -/
theorem Arithmetic.Component.«utilities.reduction.require_base_words».complete {w : ℕ → ℕ}
    (hw : ∀ i < 4, w i < 2 ^ 64) (hlt : Reduction.value 4 w < Halo2.Gadgets.Pasta.p) :
    ∃ n : Component.«utilities.reduction.require_base_words».Cells Fp,
      Component.«utilities.reduction.require_base_words».Constraints n ∧
      (∀ i : ℕ, n.«range-check base words».advice 49 ((8 * i : ℕ) : ℤ) = (w i : Fp)) ∧
      ∀ i : ℕ, n.«canonical base words».«integer equality».advice 44 i = (w i : Fp) := by
  obtain ⟨c, carry, h⟩ := Reduction.RequireBaseWords.complete hw
    (fun i hi => (baseMaxWords_limbs i hi).2) value_baseMaxWords hlt
  refine ⟨requireBaseWordsCells _ c carry,
    Component.«utilities.reduction.require_base_words».of_constraints h, fun i => ?_, fun i => ?_⟩
  · exact requireBaseWordsCells_limb _ _ _ i
  · exact requireBaseWordsCells_multiplicand _ _ _ i

/-- For every field element, there are cells that satisfy the constraints of
`base_words`, whose value cell holds the element and whose limb cells hold the limbs of
its canonical encoding. -/
theorem Arithmetic.Component.«utilities.reduction.base_words».complete (x : Fp) :
    ∃ n : Component.«utilities.reduction.base_words».Cells Fp,
      Component.«utilities.reduction.base_words».Constraints n ∧
      n.«bind canonical base field limbs».advice 49 0 = x ∧
      ∀ i : ℕ, n.«utilities.reduction.witness_words».advice 49 ((8 * i : ℕ) : ℤ)
        = (Reduction.word x.val i : Fp) := by
  obtain ⟨c, carry, h⟩ := Reduction.BaseWords.complete x
    (fun i hi => (baseMaxWords_limbs i hi).2) value_baseMaxWords
  refine ⟨baseWordsCells x _ c carry,
    Component.«utilities.reduction.base_words».of_constraints h, ?_, fun i => ?_⟩
  · exact baseWordsCells_value _ _ _ _
  · exact baseWordsCells_limb _ _ _ _ i

end Orchard.Circuit.IronwoodRecovery
