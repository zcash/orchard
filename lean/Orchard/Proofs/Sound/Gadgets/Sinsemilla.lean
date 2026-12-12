module

public import Orchard.Proofs.Gadgets.Sinsemilla
public import Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem

/-!
# What the commitment gadgets of Orchard derive from the contracts of Sinsemilla

The proofs that the CommitIvk and NoteCommit gadgets establish their contracts
(`Orchard/Proofs/Sound/Gadgets/CommitIvk.lean` and
`Orchard/Proofs/Sound/Gadgets/NoteCommit.lean`) are built on the contract of `commit`
of `Halo2.Gadgets.Sinsemilla.Commit`. This file holds what both derive from that
contract, and nothing here depends on a transcription of a circuit:

- the first section holds consequences of the contracts of the library that are not
  specific to Orchard, and that should move to the library;
- the second section holds the canonicity argument that both gadgets make for the
  255-bit encoding of a field element.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.Sinsemilla
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Halo2.Gadgets.Sinsemilla.HashToPoint
open Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem (tp p_eq)

/-! ## Consequences of the contracts of the library

Each lemma of this section is about definitions of the halo2 Lean library alone and
should move there: the first two to `Halo2.Gadgets.Sinsemilla.Commit`, and the last
two to `Halo2.Gadgets.Utilities.LookupRangeCheck`. -/

/-- A cell of the running sum of a message piece, as `Contract.canonical` gives the
running sums: the cell `z_i` of a piece that holds `N` is `N` without its `i` lowest
words. -/
theorem runningSum_cell {N n i : ℕ} {z : Fp} (hi : i < n)
    (h : ((List.range n).map fun i => ((N / 2 ^ (10 * i) : ℕ) : Fp))[i]? = some z) :
    z = ((N / 2 ^ (10 * i) : ℕ) : Fp) := by
  rw [List.getElem?_map, List.getElem?_range hi] at h
  exact (Option.some.inj h).symm

/-- The contract of `commit` for a scalar whose windows the window cells are known to
hold: the number that the contract gives is that scalar. -/
theorem commit_of_windows {S : ℕ → Point} {Q R : Point} {M : List Bool}
    {k : ℕ → Fp} {out : Fp × Fp}
    (h : ∃ n : ℕ, n < 2 ^ 255 ∧ (∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) ∧
      ∀ C : Point, commit S Q R n M = some C → out = coords C)
    {n : ℕ} (hn : n < 2 ^ 255) (hk : ∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) :
    ∀ C : Point, commit S Q R n M = some C → out = coords C := by
  obtain ⟨n', hn', hk', hc⟩ := h
  have h8 : (2 : ℕ) ^ 255 = 8 ^ 85 := by norm_num
  rw [h8] at hn hn'
  rw [← MulFixed.scalar_unique hn' hn fun w hw => (hk' w hw).symm.trans (hk w hw)]
  exact hc

/-- A range check whose last running sum is zero bounds its element by the words that
it has. -/
theorem below_of_rangeCheck {n : ℕ} {strict : Bool} {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Contract 10 n strict element zs) (h0 : zs n = 0) :
    Below (2 ^ (10 * n)) element := by
  have hb := h.below_mul (c := 1) (by rw [h0]; exact Below.zero (by norm_num))
  rwa [Nat.mul_one] at hb

/-- A strict range check whose running sum is zero after `m` words bounds its element
by those words. This lemma is about the contract of the library alone and should move
to `Halo2.Gadgets.Utilities.LookupRangeCheck`. -/
theorem below_of_rangeCheck_prefix {n m : ℕ} {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Contract 10 n true element zs) (hm : m ≤ n)
    (hn : 10 * (n - m) ≤ 254) (h0 : zs m = 0) : Below (2 ^ (10 * m)) element := by
  obtain ⟨h0e, hc⟩ := h
  have hw := hc.1
  have e0 := hc.eq_value (Nat.zero_le n)
  have em := hc.eq_value hm
  rw [h0] at em
  have hlt : RunningSum.value (2 ^ 10) (RunningSum.window 10 zs) (n - m) m <
      (2 ^ 10) ^ (n - m) :=
    RunningSum.value_lt _ _ fun i _ hi => hw i (by omega)
  have hz : RunningSum.value (2 ^ 10) (RunningSum.window 10 zs) (n - m) m = 0 :=
    eq_zero_of_natCast_eq_zero
      (lt_of_lt_of_le hlt (by rw [← pow_mul]; exact Nat.pow_le_pow_right (by norm_num) hn))
      em.symm
  have hsplit := RunningSum.value_split (2 ^ 10) (RunningSum.window 10 zs) m (n - m) 0
  rw [show m + (n - m) = n by omega, Nat.zero_add, hz, Nat.mul_zero, Nat.add_zero] at hsplit
  refine ⟨RunningSum.value (2 ^ 10) (RunningSum.window 10 zs) m 0, ?_, ?_⟩
  · have := RunningSum.value_lt (b := 2 ^ 10) (d := RunningSum.window 10 zs) m 0
      fun i _ hi => hw i (by omega)
    rwa [← pow_mul] at this
  · rw [← h0e, e0, Nat.sub_zero, hsplit]

/-! ## Canonicity -/

/-- The canonicity argument. A field element is `lo + 2^254 top` for a number `lo`
below `2^254` and a bit `top`. When `top` is set, `lo` is below a bound `B` of at
most `2^140`, and `lo + B - t_P` is also below `B` as a field element, which makes
`lo` less than `t_P`. Then `lo + 2^254 top` is less than the modulus: it is the
natural number of the field element. -/
theorem canonical_val {x : Fp} {lo top B : ℕ}
    (hx : x = (lo : Fp) + (top : Fp) * ((2 ^ 254 : ℕ) : Fp))
    (hlo : lo < 2 ^ 254) (htop : top ≤ 1) (hB : B ≤ 2 ^ 140)
    (hc : top = 1 → lo < B ∧
      ∃ p : ℕ, p < B ∧ (lo : Fp) + (B : Fp) + ((2 ^ 254 : ℕ) : Fp) = (p : Fp)) :
    x.val = lo + 2 ^ 254 * top := by
  rcases Nat.le_one_iff_eq_zero_or_eq_one.1 htop with rfl | rfl
  · rw [hx]
    simp only [Nat.cast_zero, zero_mul, add_zero, Nat.mul_zero]
    exact val_natCast_of_lt hlo
  · obtain ⟨hloB, p, hp, e⟩ := hc rfl
    have e' : ((lo + B + 2 ^ 254 : ℕ) : Fp) = (p : Fp) := by push_cast; exact e
    have hmod := (ZMod.natCast_eq_natCast_iff' _ _ Pasta.p).1 e'
    have hpq : p < Pasta.p := by have := two_pow_254_lt_p; omega
    rw [Nat.mod_eq_of_lt hpq] at hmod
    have hdm := Nat.div_add_mod (lo + B + 2 ^ 254) Pasta.p
    rw [hmod] at hdm
    generalize (lo + B + 2 ^ 254) / Pasta.p = k at hdm
    have hlt : lo + 2 ^ 254 < Pasta.p := by
      rw [p_eq] at hdm ⊢
      simp only [tp] at hdm ⊢
      rcases Nat.lt_or_ge k 1 with hk | hk
      · obtain rfl : k = 0 := by omega
        omega
      · rcases Nat.lt_or_ge k 2 with hk2 | hk2
        · obtain rfl : k = 1 := by omega
          omega
        · have := Nat.mul_le_mul_left (2 ^ 254 + 0x224698fc094cf91b992d30ed00000001) hk2
          omega
    have hx' : x = ((lo + 2 ^ 254 * 1 : ℕ) : Fp) := by rw [hx]; push_cast; ring
    rw [hx']
    exact ZMod.val_natCast_of_lt (by omega)

end Orchard.Proofs.Gadgets.Sinsemilla
