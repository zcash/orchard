-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Lookup.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.InsecurePreNu6_2.Table
public import Orchard.Proofs.InsecurePreNu6_2.Cells
public import Halo2.Gadgets.Utilities.LookupRangeCheck

/-!
# What the lookups of the circuit constrain

Each lookup argument says that a word, built from the cells of a row and its
selectors, is the first component of a row of the generator table, and so is a
natural number less than `2^10`.

Lookup 0 is the lookup range check, which shares the first column of the generator
table (`rangeWords` of `Table.lean`), whose words are 10-bit (`rangeWords_rangeTable`).
This file reads its regions as the constraints of
`Halo2.Gadgets.Utilities.LookupRangeCheck`, and so provides the contracts of that
gadget: `ShortRangeCheck.Contract` for each shape `Range check K bits`, and
`RangeCheck.Contract` for the shapes `13 words range check` and `Witness element`,
over the running sum `rangeCells` in advice column 9. Each is stated of a shape, over
the cells of its region by name, so it applies to every region of that shape wherever
a namespace of the circuit holds it.

Lookups 1 and 2 are those of the two Sinsemilla chips. The lemmas about them state
the bound of the looked-up word in each of the modes that `q_s2` puts a row in.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities

/-! ## The table and the cells of the range check -/

/-- The table of the lookup range check holds 10-bit words. -/
theorem rangeWords_rangeTable : RangeTable 10 rangeWords := by
  intro t ht
  obtain ⟨⟨w, x, y⟩, hm, rfl⟩ := List.mem_map.1 ht
  exact Table.«generator_table».below hm

/-- The running sum of a lookup range check region: the cells of advice column 9, by
offset. -/
def rangeCells (r : Region Fp) (i : ℕ) : Fp := r.advice 9 i

variable {r : Halo2.Region Halo2.Gadgets.Pasta.Fp} {o : Int} {sel : Nat → Halo2.Gadgets.Pasta.Fp}

/-! ## Lookup 0: the lookup range check -/

/-- The word that lookup 0 looks up is in the table of the range check. -/
theorem Lookup.lookup0.mem (h : Lookup.lookup0 r o sel) :
    sel 2 * (sel 3 * (r.advice 9 o - r.advice 9 (o + 1) * 1024) +
      (1 - sel 3) * r.advice 9 o) ∈ rangeWords := by
  obtain ⟨w, x, y, hmem, hw, -⟩ := h
  have hb : w ∈ rangeWords := List.mem_map_of_mem (f := Prod.fst) hmem
  rw [← hw] at hb
  exact hb

/-- In short mode (the lookup selector enabled, the running-sum selector not), lookup
0 puts the cell at its offset in the table, whether or not the bitshift selector is
also enabled. -/
theorem Lookup.lookup0.short_mem {on : List ℕ} (h : Lookup.lookup0 r o (enabled on))
    (h2 : 2 ∈ on) (h3 : 3 ∉ on) : r.advice 9 o ∈ rangeWords := by
  have hb := Lookup.lookup0.mem h
  simpa [enabled, h2, h3] using hb

/-- In running-sum mode (both selectors enabled), lookup 0 puts the word
`z_i - 2^10 * z_{i+1}` in the table. -/
theorem Lookup.lookup0.running_mem (h : Lookup.lookup0 r o (enabled [2, 3])) :
    r.advice 9 o - r.advice 9 (o + 1) * ((2 ^ 10 : ℕ) : Fp) ∈ rangeWords := by
  have hb := Lookup.lookup0.mem h
  simpa [enabled] using hb

/-- A region whose first `n` rows are running-sum lookups satisfies the constraints
of `range_check` with `n` words, and so its contract: the running sum starts at the
element and decomposes it into `n` words of ten bits. The copy of the element is the
hypothesis `he`, and the constant zero of strict mode is `hf`. -/
theorem range_check_contract {n : ℕ} {strict : Bool} {element : Fp}
    (he : r.advice 9 0 = element)
    (hl : ∀ i : ℕ, i < n → Lookup.lookup0 r (i : ℤ) (enabled [2, 3]))
    (hf : strict = true → r.advice 9 (n : ℤ) = 0) :
    LookupRangeCheck.RangeCheck.Contract 10 n strict element (rangeCells r) := by
  refine LookupRangeCheck.RangeCheck.sound rangeWords_rangeTable ⟨he, fun i hi => ?_, hf⟩
  have hb := Lookup.lookup0.running_mem (hl i hi)
  have e : ((i : ℤ) + 1) = ((i + 1 : ℕ) : ℤ) := by push_cast; rfl
  rw [e] at hb
  exact hb

/-- A region of the non-strict `copy_check` of 13 words: its running sum starts at
the copied element and decomposes it into thirteen 10-bit words and an unconstrained
last cell. The copy constraint, which the namespace of the region states, is the
hypothesis `he`. -/
theorem Shape.«13 words range check».contract (h : Shape.«13 words range check» r)
    {element : Fp} (he : Cell.«13 words range check».«z_0» r = element) :
    LookupRangeCheck.RangeCheck.Contract 10 13 false element (rangeCells r) := by
  refine range_check_contract he (fun i hi => ?_) (fun h => nomatch h)
  interval_cases i
  each_field g := h "lookup0 @ " 0 "" => exact g

/-- A region of the non-strict `witness_check` of 13 words: its running sum
decomposes the witnessed element into thirteen 10-bit words and an unconstrained
last cell. -/
theorem Shape.«Witness element».contract (h : Shape.«Witness element» r) :
    LookupRangeCheck.RangeCheck.Contract 10 13 false
      (Cell.«Witness element».«Witness element» r) (rangeCells r) := by
  refine range_check_contract rfl (fun i hi => ?_) (fun h => nomatch h)
  interval_cases i
  each_field g := h "lookup0 @ " 0 "" => exact g

/-- A region of the non-strict `witness_check` of 14 words: its running sum
decomposes the witnessed element into fourteen 10-bit words and an unconstrained
last cell. -/
theorem Shape.«Witness element #1».contract (h : Shape.«Witness element #1» r) :
    LookupRangeCheck.RangeCheck.Contract 10 14 false
      (Cell.«Witness element #1».«Witness element» r) (rangeCells r) := by
  refine range_check_contract rfl (fun i hi => ?_) (fun h => nomatch h)
  interval_cases i
  each_field g := h "lookup0 @ " 0 "" => exact g

/-- A region of the strict `witness_check` of 25 words: its running sum decomposes
the witnessed element into twenty-five 10-bit words, and its last cell is zero. -/
theorem Shape.«Witness element #2».contract (h : Shape.«Witness element #2» r) :
    LookupRangeCheck.RangeCheck.Contract 10 25 true
      (Cell.«Witness element #2».«Witness element» r) (rangeCells r) := by
  refine range_check_contract rfl (fun i hi => ?_) (fun _ => h.«z_25».trans Nat.cast_zero)
  interval_cases i
  each_field g := h "lookup0 @ " 0 "" => exact g

/-- A non-strict range check whose last running sum is zero bounds its element. -/
theorem below_of_range_check {n : ℕ} {strict : Bool} {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Contract 10 n strict element zs) (h0 : zs n = 0) :
    Below (2 ^ (10 * n)) element := by
  have hb := h.below_mul (c := 1) (by rw [h0]; exact Below.zero (by norm_num))
  rwa [Nat.mul_one] at hb

/-- A region of `witness_short_check` with 4 bits satisfies the constraints of
`short_range_check`, and so its contract: its element is a 4-bit value. -/
theorem Shape.«Range check 4 bits».contract (h : Shape.«Range check 4 bits» r) :
    LookupRangeCheck.ShortRangeCheck.Contract 4
      (Cell.«Range check 4 bits».«Witness element» r) := by
  refine LookupRangeCheck.ShortRangeCheck.sound (K := 10)
    (shifted := Cell.«Range check 4 bits».«element * 2^(10-4)» r)
    (inv := Cell.«Range check 4 bits».«2^(-4)» r) rangeWords_rangeTable (by decide)
    LookupRangeCheck.ShortRangeCheck.ten_bits
    ⟨Lookup.lookup0.short_mem h.«lookup0 @ 0» (by decide) (by decide),
      Lookup.lookup0.short_mem h.«lookup0 @ 1» (by decide) (by decide),
      h.«Short lookup bitshift @ 1».«constraint», ?_⟩
  rw [h.«2^(-4)»]
  decide +kernel

/-- The region of a short range check makes its element a 4-bit value. -/
theorem Shape.«Range check 4 bits».below (h : Shape.«Range check 4 bits» r) :
    Below (2 ^ 4) (Cell.«Range check 4 bits».«Witness element» r) :=
  Shape.«Range check 4 bits».contract h

/-- A region of `witness_short_check` with 5 bits satisfies the constraints of
`short_range_check`, and so its contract: its element is a 5-bit value. -/
theorem Shape.«Range check 5 bits».contract (h : Shape.«Range check 5 bits» r) :
    LookupRangeCheck.ShortRangeCheck.Contract 5
      (Cell.«Range check 5 bits».«Witness element» r) := by
  refine LookupRangeCheck.ShortRangeCheck.sound (K := 10)
    (shifted := Cell.«Range check 5 bits».«element * 2^(10-5)» r)
    (inv := Cell.«Range check 5 bits».«2^(-5)» r) rangeWords_rangeTable (by decide)
    LookupRangeCheck.ShortRangeCheck.ten_bits
    ⟨Lookup.lookup0.short_mem h.«lookup0 @ 0» (by decide) (by decide),
      Lookup.lookup0.short_mem h.«lookup0 @ 1» (by decide) (by decide),
      h.«Short lookup bitshift @ 1».«constraint», ?_⟩
  rw [h.«2^(-5)»]
  decide +kernel

/-- The region of a short range check makes its element a 5-bit value. -/
theorem Shape.«Range check 5 bits».below (h : Shape.«Range check 5 bits» r) :
    Below (2 ^ 5) (Cell.«Range check 5 bits».«Witness element» r) :=
  Shape.«Range check 5 bits».contract h

/-- A region of `witness_short_check` with 6 bits satisfies the constraints of
`short_range_check`, and so its contract: its element is a 6-bit value. -/
theorem Shape.«Range check 6 bits».contract (h : Shape.«Range check 6 bits» r) :
    LookupRangeCheck.ShortRangeCheck.Contract 6
      (Cell.«Range check 6 bits».«Witness element» r) := by
  refine LookupRangeCheck.ShortRangeCheck.sound (K := 10)
    (shifted := Cell.«Range check 6 bits».«element * 2^(10-6)» r)
    (inv := Cell.«Range check 6 bits».«2^(-6)» r) rangeWords_rangeTable (by decide)
    LookupRangeCheck.ShortRangeCheck.ten_bits
    ⟨Lookup.lookup0.short_mem h.«lookup0 @ 0» (by decide) (by decide),
      Lookup.lookup0.short_mem h.«lookup0 @ 1» (by decide) (by decide),
      h.«Short lookup bitshift @ 1».«constraint», ?_⟩
  rw [h.«2^(-6)»]
  decide +kernel

/-- The region of a short range check makes its element a 6-bit value. -/
theorem Shape.«Range check 6 bits».below (h : Shape.«Range check 6 bits» r) :
    Below (2 ^ 6) (Cell.«Range check 6 bits».«Witness element» r) :=
  Shape.«Range check 6 bits».contract h

/-- A region of `witness_short_check` with 8 bits satisfies the constraints of
`short_range_check`, and so its contract: its element is an 8-bit value. -/
theorem Shape.«Range check 8 bits».contract (h : Shape.«Range check 8 bits» r) :
    LookupRangeCheck.ShortRangeCheck.Contract 8
      (Cell.«Range check 8 bits».«Witness element» r) := by
  refine LookupRangeCheck.ShortRangeCheck.sound (K := 10)
    (shifted := Cell.«Range check 8 bits».«element * 2^(10-8)» r)
    (inv := Cell.«Range check 8 bits».«2^(-8)» r) rangeWords_rangeTable (by decide)
    LookupRangeCheck.ShortRangeCheck.ten_bits
    ⟨Lookup.lookup0.short_mem h.«lookup0 @ 0» (by decide) (by decide),
      Lookup.lookup0.short_mem h.«lookup0 @ 1» (by decide) (by decide),
      h.«Short lookup bitshift @ 1».«constraint», ?_⟩
  rw [h.«2^(-8)»]
  decide +kernel

/-- The region of a short range check makes its element an 8-bit value. -/
theorem Shape.«Range check 8 bits».below (h : Shape.«Range check 8 bits» r) :
    Below (2 ^ 8) (Cell.«Range check 8 bits».«Witness element» r) :=
  Shape.«Range check 8 bits».contract h

/-- A region of `witness_short_check` with 9 bits satisfies the constraints of
`short_range_check`, and so its contract: its element is a 9-bit value. -/
theorem Shape.«Range check 9 bits».contract (h : Shape.«Range check 9 bits» r) :
    LookupRangeCheck.ShortRangeCheck.Contract 9
      (Cell.«Range check 9 bits».«Witness element» r) := by
  refine LookupRangeCheck.ShortRangeCheck.sound (K := 10)
    (shifted := Cell.«Range check 9 bits».«element * 2^(10-9)» r)
    (inv := Cell.«Range check 9 bits».«2^(-9)» r) rangeWords_rangeTable (by decide)
    LookupRangeCheck.ShortRangeCheck.ten_bits
    ⟨Lookup.lookup0.short_mem h.«lookup0 @ 0» (by decide) (by decide),
      Lookup.lookup0.short_mem h.«lookup0 @ 1» (by decide) (by decide),
      h.«Short lookup bitshift @ 1».«constraint», ?_⟩
  rw [h.«2^(-9)»]
  decide +kernel

/-- The region of a short range check makes its element a 9-bit value. -/
theorem Shape.«Range check 9 bits».below (h : Shape.«Range check 9 bits» r) :
    Below (2 ^ 9) (Cell.«Range check 9 bits».«Witness element» r) :=
  Shape.«Range check 9 bits».contract h

/-! ## Lookup 1: a Sinsemilla chip -/

/-- The word that lookup 1 looks up is a 10-bit word. -/
theorem Lookup.lookup1.word (hs : sel 25 = 1) (h : Lookup.lookup1 r o sel) :
    Below (2 ^ 10) (r.advice 2 o -
      (r.fixed 12 o - r.fixed 12 o * (r.fixed 12 o - 1)) * r.advice 2 (o + 1) * 1024) := by
  obtain ⟨w, x, y, hmem, hw, -⟩ := h
  have hb := Table.«generator_table».below hmem
  rw [← hw, hs] at hb
  push_cast at hb
  rw [one_mul] at hb
  exact hb

/-- Within a message piece (`q_s2 = 1`), lookup 1 makes the word
`z_i - 2^10 * z_{i+1}` a 10-bit word. -/
theorem Lookup.lookup1.running (hs : sel 25 = 1) (hq : r.fixed 12 o = 1)
    (h : Lookup.lookup1 r o sel) :
    Below (2 ^ 10) (r.advice 2 o - r.advice 2 (o + 1) * 1024) := by
  have hb := Lookup.lookup1.word hs h
  rw [hq] at hb
  simpa using hb

/-- On the last row of a message piece (`q_s2 = 0`, or `2` for the final piece),
lookup 1 makes the last running sum `z_{n-1}` itself a 10-bit word. -/
theorem Lookup.lookup1.last (hs : sel 25 = 1) (hq : r.fixed 12 o = 0 ∨ r.fixed 12 o = 2)
    (h : Lookup.lookup1 r o sel) : Below (2 ^ 10) (r.advice 2 o) := by
  have hb := Lookup.lookup1.word hs h
  rcases hq with hq | hq <;> rw [hq] at hb <;> norm_num at hb <;> exact hb

/-- One step of the running sum of a message piece: a bound on `z_{i+1}` gives one
on `z_i`. -/
theorem Lookup.lookup1.step {b : ℕ} (hs : sel 25 = 1) (hq : r.fixed 12 o = 1)
    (h : Lookup.lookup1 r o sel) (hz : Below b (r.advice 2 (o + 1))) :
    Below (2 ^ 10 * b) (r.advice 2 o) :=
  Below.of_sub (by simpa using Lookup.lookup1.running hs hq h) hz

/-- The selector of lookup 1 is enabled where a Sinsemilla row enables it. -/
theorem enabled_lookup1 : (enabled [25] 25 : Halo2.Gadgets.Pasta.Fp) = 1 := by
  simp [enabled]

/-! ## Lookup 2: a Sinsemilla chip -/

/-- The word that lookup 2 looks up is a 10-bit word. -/
theorem Lookup.lookup2.word (hs : sel 29 = 1) (h : Lookup.lookup2 r o sel) :
    Below (2 ^ 10) (r.advice 7 o -
      (r.fixed 13 o - r.fixed 13 o * (r.fixed 13 o - 1)) * r.advice 7 (o + 1) * 1024) := by
  obtain ⟨w, x, y, hmem, hw, -⟩ := h
  have hb := Table.«generator_table».below hmem
  rw [← hw, hs] at hb
  push_cast at hb
  rw [one_mul] at hb
  exact hb

/-- Within a message piece (`q_s2 = 1`), lookup 2 makes the word
`z_i - 2^10 * z_{i+1}` a 10-bit word. -/
theorem Lookup.lookup2.running (hs : sel 29 = 1) (hq : r.fixed 13 o = 1)
    (h : Lookup.lookup2 r o sel) :
    Below (2 ^ 10) (r.advice 7 o - r.advice 7 (o + 1) * 1024) := by
  have hb := Lookup.lookup2.word hs h
  rw [hq] at hb
  simpa using hb

/-- On the last row of a message piece (`q_s2 = 0`, or `2` for the final piece),
lookup 2 makes the last running sum `z_{n-1}` itself a 10-bit word. -/
theorem Lookup.lookup2.last (hs : sel 29 = 1) (hq : r.fixed 13 o = 0 ∨ r.fixed 13 o = 2)
    (h : Lookup.lookup2 r o sel) : Below (2 ^ 10) (r.advice 7 o) := by
  have hb := Lookup.lookup2.word hs h
  rcases hq with hq | hq <;> rw [hq] at hb <;> norm_num at hb <;> exact hb

/-- One step of the running sum of a message piece: a bound on `z_{i+1}` gives one
on `z_i`. -/
theorem Lookup.lookup2.step {b : ℕ} (hs : sel 29 = 1) (hq : r.fixed 13 o = 1)
    (h : Lookup.lookup2 r o sel) (hz : Below b (r.advice 7 (o + 1))) :
    Below (2 ^ 10 * b) (r.advice 7 o) :=
  Below.of_sub (by simpa using Lookup.lookup2.running hs hq h) hz

/-- The selector of lookup 2 is enabled where a Sinsemilla row enables it. -/
theorem enabled_lookup2 : (enabled [29] 29 : Halo2.Gadgets.Pasta.Fp) = 1 := by
  simp [enabled]

end Orchard.Circuit.InsecurePreNu6_2
