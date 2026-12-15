module

public import Orchard.Spec.Action
public import Halo2.Gadgets.Sinsemilla.Commit
public import Halo2.Gadgets.Utilities.LookupRangeCheck

/-!
# What the commitment gadgets of Orchard need of Sinsemilla

The Sinsemilla chip of `halo2_gadgets` is specified and proved in
`Halo2.Gadgets.Sinsemilla.HashToPoint` and `Halo2.Gadgets.Sinsemilla.Commit`. The
CommitIvk and NoteCommit gadgets of the Orchard circuit
(`Orchard.Proofs.Gadgets.CommitIvk` and `Orchard.Proofs.Gadgets.NoteCommit`) are built
on the contract of `commit`. This file holds the facts about bit strings and about
natural numbers in the base field that both use, and nothing here depends on a
transcription of a circuit:

- the first section holds facts about definitions of the halo2 Lean library that are
  not specific to Orchard, and that should move to the library;
- the second section holds the bounds and the casts that the canonicity argument for
  the 255-bit encoding of a field element is made with.

What follows from the contracts of the library in one direction, and the canonicity
argument itself, are in `Orchard/Proofs/Sound/Gadgets/Sinsemilla.lean`.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.Sinsemilla
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Halo2.Gadgets.Sinsemilla.HashToPoint

/-! ## Facts about the definitions of the library

Each lemma of this section is about definitions of the halo2 Lean library alone and
should move there: the first and the third to `Halo2.Gadgets.Sinsemilla.HashToPoint`,
and the second to `Halo2.Gadgets.Sinsemilla.Commit`. -/

/-- The bits of a number below `2^a` followed by the bits of another are the bits of
their combination. -/
theorem i2lebsp_append_of_lt (a b : ℕ) {x : ℕ} (y : ℕ) (hx : x < 2 ^ a) :
    i2lebsp a x ++ i2lebsp b y = i2lebsp (a + b) (x + 2 ^ a * y) := by
  rw [i2lebsp_add, ← i2lebsp_mod a (x + 2 ^ a * y), Nat.add_mul_mod_self_left,
    Nat.mod_eq_of_lt hx, Nat.add_mul_div_left _ _ (by positivity), Nat.div_eq_of_lt hx,
    Nat.zero_add]

/-- `SinsemillaCommit` depends on its message only through the words that it is
split into. -/
theorem commit_congr_chunks {S : ℕ → Point} {Q R : Point} {n : ℕ} {M M' : List Bool}
    (h : chunks M = chunks M') : commit S Q R n M = commit S Q R n M' := by
  unfold commit
  rw [hashToPoint_eq, hashToPoint_eq, h]

/-- A generator table whose first column holds every 10-bit word holds every
generator. -/
theorem fullGeneratorTable_of_words {S : ℕ → Point} {T : List (Fp × Fp × Fp)}
    (tbl : GeneratorTable S T) (full : FullRangeTable 10 (T.map Prod.fst)) :
    FullGeneratorTable S T := by
  intro j hj
  obtain ⟨t, ht, e⟩ := List.mem_map.1 (full _ (Below.natCast hj))
  obtain ⟨j', hj', rfl, -⟩ := tbl.row t ht
  have hp : 2 ^ 10 < p := by norm_num [p]
  obtain rfl : j' = j := natCast_inj_of_lt (lt_trans hj' hp) (lt_trans hj hp) e
  exact ht

/-! ## Natural numbers in the base field -/

theorem two_pow_254_lt_p : 2 ^ 254 < p := by norm_num [p]

theorem p_lt_two_pow_255 : p < 2 ^ 255 := by norm_num [p]

/-- A natural number below `2^254` whose cast is zero is zero. -/
theorem eq_zero_of_natCast_eq_zero {n : ℕ} (hn : n < 2 ^ 254) (h : (n : Fp) = 0) : n = 0 := by
  rw [ZMod.natCast_eq_zero_iff] at h
  exact Nat.eq_zero_of_dvd_of_lt h (lt_trans hn two_pow_254_lt_p)

/-- Natural numbers below `2^254` with equal casts are equal. -/
theorem eq_of_natCast_eq {i j : ℕ} (hi : i < 2 ^ 254) (hj : j < 2 ^ 254)
    (h : (i : Fp) = (j : Fp)) : i = j :=
  natCast_inj_of_lt (lt_trans hi two_pow_254_lt_p) (lt_trans hj two_pow_254_lt_p) h

/-- The natural number of a cast below `2^254`. -/
theorem val_natCast_of_lt {n : ℕ} (hn : n < 2 ^ 254) : ((n : Fp)).val = n :=
  ZMod.val_natCast_of_lt (lt_trans hn two_pow_254_lt_p)

/-- A field element whose natural number is below a bound, as the cast of a number
below that bound. -/
theorem exists_val {x : Fp} {B : ℕ} (h : x.val < B) :
    ∃ X : ℕ, X < B ∧ x = (X : Fp) ∧ x.val = X :=
  ⟨x.val, h, (ZMod.natCast_zmod_val x).symm, rfl⟩

/-- A Boolean cell holds `0` or `1` as a natural number. -/
theorem bool_nat {x : Fp} (h : IsBool x) : ∃ n : ℕ, n ≤ 1 ∧ x = (n : Fp) := by
  rcases eq_zero_or_one_of_isBool h with rfl | rfl
  · exact ⟨0, by norm_num, by simp⟩
  · exact ⟨1, le_rfl, by simp⟩

/-- A number below `2^n` and a higher part below `2^k` combine to a number below
`2^(n + k)`. -/
theorem radix_lt {a b n k : ℕ} (ha : a < 2 ^ n) (hb : b < 2 ^ k) :
    a + 2 ^ n * b < 2 ^ (n + k) := by
  calc a + 2 ^ n * b < 2 ^ n + 2 ^ n * b := by omega
    _ = 2 ^ n * (b + 1) := by ring
    _ ≤ 2 ^ n * 2 ^ k := Nat.mul_le_mul_left _ hb
    _ = 2 ^ (n + k) := (pow_add 2 n k).symm

end Orchard.Proofs.Gadgets.Sinsemilla
