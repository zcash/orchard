module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.IronwoodRecovery.Table
public import Halo2.Gadgets.Utilities.LookupRangeCheck

/-!
# What the lookup range check of the circuit constrains

Lookup 8 is the lookup range check. It says that a word, built from the cells of a
row of advice column 6 and its selectors, is the second component of a row of the
generator table (`rangeWords` of `Table.lean`), and so is a natural number less than
`2^10`. Selector 32 enables the lookup, and selector 33 puts a row in running-sum
mode, where the word is `z_i - 2^10 * z_{i+1}`; without it, the word is the cell of
the row.

This file reads the regions of the range check as the constraints of
`Halo2.Gadgets.Utilities.LookupRangeCheck`, and so provides the contract of that
gadget, `RangeCheck.Contract`, over the running sum `rangeCells` in advice column 6:
`range_check_contract` for any number of rows of running-sum lookups, and
`Shape.«13 words range check».contract` for the one shape of the range check that
the circuit has. The latter is stated of the shape, over the cells of its region by
name, so it applies to every region of that shape wherever a namespace of the circuit
holds it.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

/-! ## The table and the cells of the range check -/

/-- The table of the lookup range check holds 10-bit words. -/
theorem rangeWords_rangeTable : RangeTable 10 rangeWords := by
  intro t ht
  obtain ⟨⟨f, w, x, y⟩, hm, rfl⟩ := List.mem_map.1 ht
  exact Table.«Sinsemilla generators».below hm

/-- The running sum of a lookup range check region: the cells of advice column 6, by
offset. -/
def rangeCells (r : Region Fp) (i : ℕ) : Fp := r.advice 6 i

variable {r : Halo2.Region Halo2.Gadgets.Pasta.Fp} {o : Int} {sel : Nat → Halo2.Gadgets.Pasta.Fp}

/-! ## Lookup 8: the lookup range check -/

/-- The word that lookup 8 looks up is in the table of the range check. -/
theorem Arithmetic.Lookup.lookup8.mem (h : Lookup.lookup8 r o sel) :
    sel 32 * (sel 33 * (r.advice 6 o - r.advice 6 (o + 1) * 1024) +
      (1 - sel 33) * r.advice 6 o) ∈ rangeWords := by
  obtain ⟨f, w, x, y, hmem, hw, -⟩ := h
  have hb : w ∈ rangeWords := List.mem_map_of_mem (f := fun row => row.2.1) hmem
  rw [← hw] at hb
  exact hb

/-- In short mode (the lookup selector enabled, the running-sum selector not), lookup
8 puts the cell at its offset in the table, whatever other selectors are enabled. -/
theorem Arithmetic.Lookup.lookup8.short_mem {on : List ℕ} (h : Lookup.lookup8 r o (enabled on))
    (h32 : 32 ∈ on) (h33 : 33 ∉ on) : r.advice 6 o ∈ rangeWords := by
  have hb := Lookup.lookup8.mem h
  simpa [enabled, h32, h33] using hb

/-- In running-sum mode (both selectors enabled), lookup 8 puts the word
`z_i - 2^10 * z_{i+1}` in the table. -/
theorem Arithmetic.Lookup.lookup8.running_mem (h : Lookup.lookup8 r o (enabled [32, 33])) :
    r.advice 6 o - r.advice 6 (o + 1) * ((2 ^ 10 : ℕ) : Fp) ∈ rangeWords := by
  have hb := Lookup.lookup8.mem h
  simpa [enabled] using hb

/-- A region whose first `n` rows are running-sum lookups satisfies the constraints
of `range_check` with `n` words, and so its contract: the running sum starts at the
element and decomposes it into `n` words of ten bits. The copy of the element is the
hypothesis `he`, and the constant zero of strict mode is `hf`. -/
theorem range_check_contract {n : ℕ} {strict : Bool} {element : Fp}
    (he : r.advice 6 0 = element)
    (hl : ∀ i : ℕ, i < n → Lookup.lookup8 r (i : ℤ) (enabled [32, 33]))
    (hf : strict = true → r.advice 6 (n : ℤ) = 0) :
    LookupRangeCheck.RangeCheck.Contract 10 n strict element (rangeCells r) := by
  refine LookupRangeCheck.RangeCheck.sound rangeWords_rangeTable ⟨he, fun i hi => ?_, hf⟩
  have hb := Lookup.lookup8.running_mem (hl i hi)
  have e : ((i : ℤ) + 1) = ((i + 1 : ℕ) : ℤ) := by push_cast; rfl
  rw [e] at hb
  exact hb

/-- A region of the non-strict `copy_check` of 13 words: its running sum starts at
the copied element and decomposes it into thirteen 10-bit words and an unconstrained
last cell. The copy constraint, which the namespace of the region states, is the
hypothesis `he`. -/
theorem Arithmetic.Shape.«13 words range check».contract (h : Shape.«13 words range check» r)
    {element : Fp} (he : Cell.«13 words range check».«z_0» r = element) :
    LookupRangeCheck.RangeCheck.Contract 10 13 false element (rangeCells r) := by
  refine range_check_contract he (fun i hi => ?_) (fun h => nomatch h)
  interval_cases i
  each_field g := h "lookup8 @ " 0 "" => exact g

/-- A non-strict range check whose last running sum is zero bounds its element. -/
theorem below_of_range_check {n : ℕ} {strict : Bool} {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Contract 10 n strict element zs) (h0 : zs n = 0) :
    Below (2 ^ (10 * n)) element := by
  have hb := h.below_mul (c := 1) (by rw [h0]; exact Below.zero (by norm_num))
  rwa [Nat.mul_one] at hb

end Orchard.Circuit.IronwoodRecovery
