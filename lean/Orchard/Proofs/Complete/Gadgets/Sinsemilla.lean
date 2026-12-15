module

public import Orchard.Proofs.Gadgets.Sinsemilla
public import Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem.Defs

/-!
# What the commitment gadgets of Orchard assign for a canonical encoding

The CommitIvk and NoteCommit gadgets split the canonical 255-bit encoding of a field
element into a low part of 254 bits and a top bit, and check that the encoding is
canonical: when the top bit is set, the low part is less than `t_P`, where
`p = 2^254 + t_P`. This file holds what the proofs that the honest cells satisfy those
checks (`Orchard/Proofs/Complete/Gadgets/CommitIvk.lean` and
`Orchard/Proofs/Complete/Gadgets/NoteCommit.lean`) share, and nothing here depends on a
transcription of a circuit:

- the natural number of a field element has a top bit of at most one, and a low part
  below `t_P` when that bit is set;
- the cell that a check multiplies by the top bit is zero when the bit is set
  (`top_mul_eq_zero`), and the running sum of the shifted low part `lo + 2^(10 n) - t_P`
  is zero after `n` words (`sums_prime_eq_zero`);
- the cells of the running sums of the message pieces, as `Commit.complete` gives them
  (`sumCells_cell`).
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.Sinsemilla
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Halo2.Gadgets.Sinsemilla.HashToPoint
open Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem (tp p_eq)

/-! ## The canonical encoding of a field element -/

/-- The natural number of a field element is below `2^254 + t_P`, with `t_P` as a
numeral. -/
theorem val_lt_literal (x : Fp) : x.val < 2 ^ 254 + 0x224698fc094cf91b992d30ed00000001 := by
  have h : x.val < p := ZMod.val_lt x
  exact lt_of_lt_of_eq h p_eq

/-- `t_P` is below `2^126`. -/
theorem tp_lt : tp < 2 ^ 126 := by
  unfold tp
  norm_num

/-- A field element is the cast of its natural number, read as an equation of
natural numbers: a decomposition of the number is a decomposition of the element. -/
theorem eq_natCast_of_val_eq {x : Fp} {n : ℕ} (h : x.val = n) : x = (n : Fp) := by
  rw [← h, ZMod.natCast_zmod_val]

/-- A Boolean cell: the cast of a number that is at most one. -/
theorem isBool_natCast {n : ℕ} (h : n ≤ 1) : IsBool ((n : Fp)) := by
  rcases Nat.le_one_iff_eq_zero_or_eq_one.1 h with rfl | rfl
  · exact isBool_iff.2 (Or.inl Nat.cast_zero)
  · exact isBool_iff.2 (Or.inr Nat.cast_one)

/-- A canonicity check `top * z = 0` holds when `z` is zero whenever the top bit is
set. -/
theorem top_mul_eq_zero {top : ℕ} {z : Fp} (htop : top ≤ 1) (h : top = 1 → z = 0) :
    (top : Fp) * z = 0 := by
  rcases Nat.le_one_iff_eq_zero_or_eq_one.1 htop with rfl | rfl
  · rw [Nat.cast_zero, zero_mul]
  · rw [h rfl, mul_zero]

/-- The shifted low part of a canonical encoding: for `lo` less than `t_P`, the field
element `lo + B + 2^254`, which is `lo + B - t_P`, is below `B`, for every bound `B`
that is at least `t_P`. -/
theorem prime_below {lo B : ℕ} (hlo : lo < tp) (hB : tp ≤ B) :
    Below B ((lo : Fp) + (B : Fp) + ((2 ^ 254 : ℕ) : Fp)) := by
  obtain ⟨j, hj⟩ : ∃ j, lo + B = j + tp := ⟨lo + B - tp, by omega⟩
  refine ⟨j, by omega, ?_⟩
  have h1 := congrArg (Nat.cast : ℕ → Fp) hj
  have h2 : ((2 ^ 254 + tp : ℕ) : Fp) = 0 := by rw [← p_eq, ZMod.natCast_self]
  push_cast at h1 h2 ⊢
  linear_combination h1 + h2

/-- The running sum of the shifted low part of a canonical encoding is zero after `n`
words of ten bits, when `2^(10 n)` is at least `t_P`. -/
theorem sums_prime_eq_zero {lo n : ℕ} {x : Fp} (hlo : lo < tp) (hn : tp ≤ 2 ^ (10 * n))
    (hx : x = (lo : Fp) + ((2 ^ (10 * n) : ℕ) : Fp) + ((2 ^ 254 : ℕ) : Fp)) :
    RunningSum.sums 10 x n = 0 := by
  refine RunningSum.sums_eq_zero ?_
  rw [← pow_mul, hx]
  exact prime_below hlo hn

/-! ## The cells of the running sums of the message pieces -/

/-- A cell of the running sum of a message piece, as `Commit.complete` gives the
running sums: on the rows from `s` on, the cell `z_i` of a piece that holds `N` is `N`
without its `i` lowest words. -/
theorem sumCells_cell {z : ℕ → Fp} {s n N : ℕ}
    (h : (List.range' s n).map z = (List.range n).map fun i => ((N / 2 ^ (10 * i) : ℕ) : Fp))
    {i : ℕ} (hi : i < n) : z (s + i) = ((N / 2 ^ (10 * i) : ℕ) : Fp) := by
  have e := congrArg (fun l : List Fp => l[i]?) h
  simp only [List.getElem?_map, List.getElem?_range' hi, List.getElem?_range hi,
    Option.map_some, Nat.one_mul] at e
  exact Option.some.inj e

end Orchard.Proofs.Gadgets.Sinsemilla
