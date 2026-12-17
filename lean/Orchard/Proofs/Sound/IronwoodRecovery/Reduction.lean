module

import Mathlib.Tactic.IntervalCases
public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Orchard.Proofs.IronwoodRecovery.Cells
public import Halo2.Gadgets.Utilities.Reduction

/-!
# The reduction chip

The regions of `ReductionConfig` in the circuit, read as the constraints of
`Halo2.Gadgets.Utilities.Reduction`.

The chip holds a word in advice column 49, and its bits in advice columns 51 to 58,
eight to a row from the row of the word (`ReductionChip.bit` of
`Orchard/Proofs/IronwoodRecovery/Cells.lean`). A row of an integer equality holds
its four products in advice columns 44 to 47 against fixed columns 5 to 8, its addend
in advice column 48, its target in advice column 49, and its carry in advice column
50.

`ReductionChip` holds what is stated of the columns, at any region and offset: the bits
of a word and of a carry (`bits64`, `bits67`), the rows of an integer equality
(`carries`), and the gate that binds a field element to its limbs (`bind`). The
regions of one gate are stated of their shape here. The regions of many rows, the
namespaces, and the components are in
`Orchard/Proofs/Sound/IronwoodRecovery/Reduction/Regions.lean`, which
`scripts/proofgen/reduction_gen.py` writes.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

namespace ReductionChip

variable {r : Region Fp}

/-- The gate `bounded integer bit` on each of the eight bit cells of a row. -/
theorem bool {o : ℤ} (g : Gate.«bounded integer bit» r o) :
    ∀ j < 8, r.advice (51 + j) o * (r.advice (51 + j) o - 1) = 0 := by
  intro j hj
  interval_cases j
  exacts [g.«constraint», g.«constraint #1», g.«constraint #2», g.«constraint #3»,
    g.«constraint #4», g.«constraint #5», g.«constraint #6», g.«constraint #7»]

/-- A word and its 64 bits, under the gates of the eight rows from its offset. -/
theorem bits64 {o : ℤ} (hp : Gate.«pack bounded integer» r o)
    (hb : ∀ k : ℕ, k < 8 → Gate.«bounded integer bit» r (o + (k : ℤ))) :
    Reduction.Bits.Constraints 64 (r.advice 49 o) (bit r o) where
  bool := fun i hi => bool (hb (i / 8) (by omega)) (i % 8) (Nat.mod_lt _ (by norm_num))
  pack := by
    have e := hp.«constraint»
    simp only [Finset.sum_range_succ, Finset.sum_range_zero, bit, Nat.zero_mod, Nat.zero_div,
      Nat.cast_zero, add_zero, zero_add]
    simp only [OfNat.ofNat] at e
    norm_num at e ⊢
    linear_combination e

/-- A carry and its 67 bits, under the gates of the nine rows from its offset. -/
theorem bits67 {o : ℤ} (hp : Gate.«pack bounded integer #1» r o)
    (hb : ∀ k : ℕ, k < 9 → Gate.«bounded integer bit» r (o + (k : ℤ))) :
    Reduction.Bits.Constraints 67 (r.advice 49 o) (bit r o) where
  bool := fun i hi => bool (hb (i / 8) (by omega)) (i % 8) (Nat.mod_lt _ (by norm_num))
  pack := by
    have e := hp.«constraint»
    simp only [Finset.sum_range_succ, Finset.sum_range_zero, bit, Nat.zero_mod, Nat.zero_div,
      Nat.cast_zero, add_zero, zero_add]
    simp only [OfNat.ofNat] at e
    norm_num at e ⊢
    linear_combination e

/-- The rows of an integer equality, under the gate of each row, with the first carry
and the last zero and every other carry range-checked. -/
theorem carries {n : ℕ} (hfirst : r.advice 50 0 = 0)
    (hstep : ∀ i : ℕ, i < n → Gate.«integer equality with carries» r (i : ℤ))
    (hlast : r.advice 50 (n : ℤ) = 0)
    (hrange : ∀ i : ℕ, i < n → Below (2 ^ 67) (r.advice 50 ((i : ℤ) + 1))) :
    Reduction.Carries.Constraints n
      (fun i => r.advice 44 i * r.fixed 5 i + r.advice 45 i * r.fixed 6 i
        + r.advice 46 i * r.fixed 7 i + r.advice 47 i * r.fixed 8 i)
      (fun i => r.advice 48 i) (fun i => r.advice 49 i) (fun i => r.advice 50 i) where
  first := hfirst
  step := by
    intro i hi
    have e := (hstep i hi).«constraint»
    simp only [OfNat.ofNat] at e
    push_cast at e ⊢
    linear_combination e
  last := hlast
  range := by
    intro i hi
    have := hrange i hi
    push_cast
    exact this

/-- The gate `bind base field encoding` at an offset, over the cell of the field element
and the four limb cells of that row. -/
theorem bind {o : ℤ} (g : Gate.«bind base field encoding» r o) :
    r.advice 49 o - r.advice 44 o * 1 - r.advice 45 o * ((2 ^ 64 : ℕ) : Fp)
      - r.advice 46 o * ((2 ^ 128 : ℕ) : Fp) - r.advice 47 o * ((2 ^ 192 : ℕ) : Fp) = 0 := by
  have e := g.«constraint»
  simp only [OfNat.ofNat] at e
  push_cast at e ⊢
  linear_combination e

end ReductionChip

/-! ## The regions of one gate -/

/-- The contract of `base_from_words` for a region of the shape
`pack canonical limbs into pallas::Base`. -/
theorem Arithmetic.Shape.«pack canonical limbs into pallas::Base».contract {r : Region Fp}
    (h : Shape.«pack canonical limbs into pallas::Base» r) :
    Reduction.BaseFromWords.Contract
      (Cell.«pack canonical limbs into pallas::Base».«field element» r)
      (fun i => r.advice (44 + i) 0) :=
  Reduction.BaseFromWords.sound (ReductionChip.bind h.«bind base field encoding @ 0»)

/-- A region of the shape `bind canonical base field limbs` holds a field element and
four limbs under the gate `bind base field encoding`. -/
theorem Arithmetic.Shape.«bind canonical base field limbs».contract {r : Region Fp}
    (h : Shape.«bind canonical base field limbs» r) :
    Reduction.BaseFromWords.Contract
      (Cell.«bind canonical base field limbs».«base field value» r)
      (fun i => r.advice (44 + i) 0) :=
  Reduction.BaseFromWords.sound (ReductionChip.bind h.«bind base field encoding @ 0»)

/-- The contract of `require_nonzero` for a region of the shape `nonzero value`. -/
theorem Arithmetic.Shape.«nonzero value».ne_zero {r : Region Fp} (h : Shape.«nonzero value» r) :
    Cell.«nonzero value».«original» r ≠ 0 := by
  have e := h.«nonzero recovery field value @ 0».«constraint»
  simp only [OfNat.ofNat] at e
  refine Reduction.RequireNonzero.sound (inv := Cell.«nonzero value».«inverse» r) ?_
  unfold Reduction.RequireNonzero.Constraints
  push_cast at e
  exact e

end Orchard.Circuit.IronwoodRecovery
