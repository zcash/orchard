module

public import Orchard.Proofs.Complete.IronwoodRecovery.Reduction
public import Mathlib.Tactic.IntervalCases

/-!
# Nibbles and the words they pack into

What the regions that hold the preimage of a BLAKE2b hash share:

- `nibble_mem`: a nibble is the first cell of a row of the table
  `nibble XOR and high bit`, which is how the circuit range-checks one;
- `packAcc`: the cells of the accumulator that packs sixteen nibbles into a word, the
  most significant first; and
- `PackRows`: the equation of each of its rows.

`packed` is the accumulator of an honest prover: `packed_rows` proves `PackRows` of
it, given that each word is the number its nibbles are the digits of.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

/-- A nibble is the first cell of a row of the table `nibble XOR and high bit`. -/
theorem nibble_mem {x : Fp} (h : Below 16 x) :
    ∃ f2 f3 f4 : Fp, (x, f2, f3, f4) ∈ Table.«nibble XOR and high bit» := by
  obtain ⟨j, hj, rfl⟩ := h
  have h0 : ∀ i (hi : i < (Table.«nibble XOR and high bit».rows0 (F := Fp)).length),
      (Table.«nibble XOR and high bit».rows0 (F := Fp))[i]
        ∈ Table.«nibble XOR and high bit» (F := Fp) :=
    fun i hi => List.mem_append_left _ (List.getElem_mem hi)
  have h1 : ∀ i (hi : i < (Table.«nibble XOR and high bit».rows128 (F := Fp)).length),
      (Table.«nibble XOR and high bit».rows128 (F := Fp))[i]
        ∈ Table.«nibble XOR and high bit» (F := Fp) :=
    fun i hi => List.mem_append_right _ (List.getElem_mem hi)
  interval_cases j
  · exact ⟨_, _, _, h0 0 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 16 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 32 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 48 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 64 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 80 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 96 (by decide +kernel)⟩
  · exact ⟨_, _, _, h0 112 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 0 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 16 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 32 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 48 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 64 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 80 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 96 (by decide +kernel)⟩
  · exact ⟨_, _, _, h1 112 (by decide +kernel)⟩

/-- The cell of row `t` of the accumulator of word `g`: zero on the first row, the
word on the last, and the partial word `pk (16 * g + t - 1)` in between. -/
def packAcc (word pk : ℕ → Fp) (g t : ℕ) : Fp :=
  if t = 0 then ((0 : ℕ) : Fp) else if t = 16 then word g else pk (16 * g + t - 1)

/-- The rows of the accumulators that pack the nibbles from `base` on into words,
sixteen to a word and the most significant first. -/
def PackRows (base : ℕ) (nib word pk : ℕ → Fp) : Prop :=
  ∀ g t, t < 16 → packAcc word pk g (t + 1)
    = packAcc word pk g t * ((16 : ℕ) : Fp) + nib (base + 16 * g + (15 - t))

/-- The partial words of an honest prover: after `t + 1` nibbles of word `g`, the
number that they are the digits of. -/
def packed (base : ℕ) (nib : ℕ → Fp) (k : ℕ) : Fp :=
  ∑ j ∈ Finset.range (k % 16 + 1),
    nib (base + 16 * (k / 16) + (15 - k % 16) + j) * ((16 ^ j : ℕ) : Fp)

/-- The partial words of an honest prover satisfy the rows of the accumulators, when
each word is the number that its sixteen nibbles are the digits of. -/
theorem packed_rows {base : ℕ} {nib word : ℕ → Fp}
    (h : ∀ g, word g = ∑ j ∈ Finset.range 16, nib (base + 16 * g + j) * ((16 ^ j : ℕ) : Fp)) :
    PackRows base nib word (packed base nib) := by
  have key : ∀ g t, t < 16 → (if t + 1 = 16 then word g else packed base nib (16 * g + t))
      = ∑ j ∈ Finset.range (t + 1), nib (base + 16 * g + (15 - t) + j) * ((16 ^ j : ℕ) : Fp) := by
    intro g t ht
    split_ifs with e
    · obtain rfl : t = 15 := by omega
      exact h g
    · unfold packed
      have e1 : (16 * g + t) % 16 = t := by omega
      have e2 : (16 * g + t) / 16 = g := by omega
      rw [e1, e2]
  intro g t ht
  have lhs : packAcc word (packed base nib) g (t + 1)
      = if t + 1 = 16 then word g else packed base nib (16 * g + t) := by
    unfold packAcc
    simp only [show t + 1 ≠ 0 by omega, ↓reduceIte, Nat.add_sub_cancel, ← Nat.add_assoc]
  rw [lhs, key g t ht]
  obtain _ | s := t
  · simp [packAcc]
  · have rhs : packAcc word (packed base nib) g (s + 1) = packed base nib (16 * g + s) := by
      unfold packAcc
      simp only [show s + 1 ≠ 0 by omega, show s + 1 ≠ 16 by omega, ↓reduceIte,
        Nat.add_sub_cancel, ← Nat.add_assoc]
    have k' := key g s (by omega)
    simp only [show s + 1 ≠ 16 by omega, ↓reduceIte] at k'
    rw [rhs, k', Finset.sum_range_succ', Finset.sum_mul]
    have e : base + 16 * g + (15 - (s + 1)) + 0 = base + 16 * g + (15 - (s + 1)) := rfl
    simp only [pow_zero, Nat.cast_one, mul_one, e]
    congr 1
    refine Finset.sum_congr rfl fun j _ => ?_
    have e' : base + 16 * g + (15 - (s + 1)) + (j + 1) = base + 16 * g + (15 - s) + j := by omega
    rw [e', pow_succ]
    push_cast
    ring

end Orchard.Circuit.IronwoodRecovery
