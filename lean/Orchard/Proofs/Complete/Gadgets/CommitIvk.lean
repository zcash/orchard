module

public import Orchard.Proofs.Gadgets.CommitIvk
public import Halo2.Gadgets.Utilities.Canonical.Assignment

/-!
# The honest cells of the CommitIvk gadget satisfy its gates

`complete` says that for every `ak`, `nk`, and randomness whose `Commit^ivk` is a point
there are cells of the regions of `commit_ivk` that satisfy `Gates` of
`Orchard/Proofs/Gadgets/CommitIvk.lean`, with the `x`-coordinate of that point in the
output cell. `complete_of_ne_none` states the same for the generators of the
specification, with the hypothesis in the form that `NoExceptionalCase.commitIvk`
gives it.

The cells are those that `commit_ivk` assigns (`src/circuit/commit_ivk.rs`):

- `pieceA` to `pieceD1` are the message pieces and the sub-pieces, as natural numbers:
  ranges of the bits of the canonical encodings of `ak` and `nk`;
- `aPrime` and `b2cPrime` are the two shifted values of the canonicity checks;
- `assignment` is the cells of the gadget, from the cells of its `commit`;
- `assignment_gates` says that they satisfy the gates, for cells of `commit` that
  satisfy its gates.

The canonicity checks hold for every `ak` and `nk`: the encoding is the canonical one,
so when its top bit is set the bits below it hold a number less than `t_P`. Nothing
here depends on a transcription of a circuit.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.CommitIvk
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla.HashToPoint
open Halo2.Gadgets.Utilities.Canonical
open Halo2.Gadgets.Sinsemilla (i2lebsp_append_of_lt)

/-! ## The honest cells -/

/-- The piece `a`: bits 0 to 249 of `ak`. -/
def pieceA (ak : Fp) : ℕ := ak.val % 2 ^ 250

/-- The sub-piece `b_0`: bits 250 to 253 of `ak`. -/
def pieceB0 (ak : Fp) : ℕ := ak.val / 2 ^ 250 % 2 ^ 4

/-- The sub-piece `b_1`: bit 254 of `ak`. -/
def pieceB1 (ak : Fp) : ℕ := ak.val / 2 ^ 254

/-- The sub-piece `b_2`: bits 0 to 4 of `nk`. -/
def pieceB2 (nk : Fp) : ℕ := nk.val % 2 ^ 5

/-- The piece `c`: bits 5 to 244 of `nk`. -/
def pieceC (nk : Fp) : ℕ := nk.val / 2 ^ 5 % 2 ^ 240

/-- The sub-piece `d_0`: bits 245 to 253 of `nk`. -/
def pieceD0 (nk : Fp) : ℕ := nk.val / 2 ^ 245 % 2 ^ 9

/-- The sub-piece `d_1`: bit 254 of `nk`. -/
def pieceD1 (nk : Fp) : ℕ := nk.val / 2 ^ 254

/-- The piece `b = b_0 ‖ b_1 ‖ b_2`. -/
def pieceB (ak nk : Fp) : ℕ := pieceB0 ak + pieceB1 ak * 16 + pieceB2 nk * 32

/-- The piece `d = d_0 ‖ d_1`. -/
def pieceD (nk : Fp) : ℕ := pieceD0 nk + pieceD1 nk * 512

/-- `a' = a + 2^130 - t_P`. -/
def aPrime (ak : Fp) : Fp :=
  (pieceA ak : Fp) + ((2 ^ (10 * 13) : ℕ) : Fp) + ((2 ^ 254 : ℕ) : Fp)

/-- `b2_c' = b_2 + 2^5 c + 2^140 - t_P`. -/
def b2cPrime (nk : Fp) : Fp :=
  ((pieceB2 nk + pieceC nk * 32 : ℕ) : Fp) + ((2 ^ (10 * 14) : ℕ) : Fp) +
    ((2 ^ 254 : ℕ) : Fp)

/-- The message pieces of `commit_ivk`, as the cells that `commit` takes with their
numbers of words. -/
def pieces (ak nk : Fp) : List (Fp × ℕ) :=
  [((pieceA ak : Fp), 25), ((pieceB ak nk : Fp), 1), ((pieceC nk : Fp), 24),
    ((pieceD nk : Fp), 1)]

/-- The cells that `commit_ivk` assigns for `ak` and `nk`, with `commit` the cells of
its `commit` and `out` the cells of the output point. -/
def assignment (ak nk : Fp) (commit : Sinsemilla.Commit.Cells) (out : Fp × Fp) : Cells where
  commit := commit
  a := (pieceA ak : Fp)
  b := (pieceB ak nk : Fp)
  c := (pieceC nk : Fp)
  d := (pieceD nk : Fp)
  b0 := (pieceB0 ak : Fp)
  b1 := (pieceB1 ak : Fp)
  b2 := (pieceB2 nk : Fp)
  d0 := (pieceD0 nk : Fp)
  d1 := (pieceD1 nk : Fp)
  a' := aPrime ak
  bc' := b2cPrime nk
  za' := RunningSum.sums 10 (aPrime ak)
  zbc' := RunningSum.sums 10 (b2cPrime nk)
  b0_shifted := (pieceB0 ak : Fp) * ((2 ^ (10 - 4) : ℕ) : Fp)
  b0_inv := (((2 ^ 4 : ℕ) : Fp))⁻¹
  b2_shifted := (pieceB2 nk : Fp) * ((2 ^ (10 - 5) : ℕ) : Fp)
  b2_inv := (((2 ^ 5 : ℕ) : Fp))⁻¹
  d0_shifted := (pieceD0 nk : Fp) * ((2 ^ (10 - 9) : ℕ) : Fp)
  d0_inv := (((2 ^ 9 : ℕ) : Fp))⁻¹
  out := out

/-! ## The pieces and the encodings -/

/-- The pieces of `ak` are its canonical encoding. -/
theorem val_ak (ak : Fp) :
    ak.val = pieceA ak + pieceB0 ak * 2 ^ 250 + pieceB1 ak * 2 ^ 254 := by
  unfold pieceA pieceB0 pieceB1
  omega

/-- The pieces of `nk` are its canonical encoding. -/
theorem val_nk (nk : Fp) :
    nk.val = pieceB2 nk + pieceC nk * 32 + pieceD0 nk * 2 ^ 245 + pieceD1 nk * 2 ^ 254 := by
  unfold pieceB2 pieceC pieceD0 pieceD1
  omega

/-- The top bit of `ak` is a bit. -/
theorem pieceB1_le (ak : Fp) : pieceB1 ak ≤ 1 := by
  have h := val_lt_literal ak
  unfold pieceB1
  omega

/-- The top bit of `nk` is a bit. -/
theorem pieceD1_le (nk : Fp) : pieceD1 nk ≤ 1 := by
  have h := val_lt_literal nk
  unfold pieceD1
  omega

/-- When the top bit of `ak` is set, the bits below it hold a number less than `t_P`:
`b_0` is zero and `a` is less than `t_P`. -/
theorem canonical_ak {ak : Fp} (h : pieceB1 ak = 1) : pieceB0 ak = 0 ∧ pieceA ak < tp := by
  have hlt := val_lt_literal ak
  unfold pieceB1 at h
  unfold pieceB0 pieceA tp
  omega

/-- When the top bit of `nk` is set, the bits below it hold a number less than `t_P`:
`d_0` is zero and `b_2 + 2^5 c` is less than `t_P`. -/
theorem canonical_nk {nk : Fp} (h : pieceD1 nk = 1) :
    pieceD0 nk = 0 ∧ pieceB2 nk + pieceC nk * 32 < tp := by
  have hlt := val_lt_literal nk
  unfold pieceD1 at h
  unfold pieceD0 pieceB2 pieceC tp
  omega

/-- The message pieces hold integers of their numbers of words. -/
theorem pieces_forall₂ (ak nk : Fp) :
    List.Forall₂ (fun (N : ℕ) (p : Fp × ℕ) => N < 2 ^ (10 * p.2) ∧ (N : Fp) = p.1)
      [pieceA ak, pieceB ak nk, pieceC nk, pieceD nk] (pieces ak nk) := by
  have hb1 := pieceB1_le ak
  have hd1 := pieceD1_le nk
  refine .cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ .nil)))
  · show pieceA ak < 2 ^ 250
    unfold pieceA
    omega
  · show pieceB ak nk < 2 ^ 10
    unfold pieceB pieceB0 pieceB2
    omega
  · show pieceC nk < 2 ^ 240
    unfold pieceC
    omega
  · show pieceD nk < 2 ^ 10
    unfold pieceD pieceD0
    omega

/-- The bits of the message pieces are the canonical encodings of `ak` and `nk`. -/
theorem message_pieces (ak nk : Fp) :
    message [pieceA ak, pieceB ak nk, pieceC nk, pieceD nk] (pieces ak nk) =
      i2lebsp 255 ak.val ++ i2lebsp 255 nk.val := by
  have hb1 := pieceB1_le ak
  have hA : pieceA ak < 2 ^ 250 := by unfold pieceA; omega
  have hB : pieceB ak nk < 2 ^ 10 := by unfold pieceB pieceB0 pieceB2; omega
  have hC : pieceC nk < 2 ^ 240 := by unfold pieceC; omega
  have hak : ak.val < 2 ^ 255 := lt_trans (ZMod.val_lt ak) p_lt_two_pow_255
  show i2lebsp 250 (pieceA ak) ++ (i2lebsp 10 (pieceB ak nk) ++
    (i2lebsp 240 (pieceC nk) ++ (i2lebsp 10 (pieceD nk) ++ []))) = _
  rw [List.append_nil, i2lebsp_append_of_lt 240 10 _ hC, i2lebsp_append_of_lt 10 _ _ hB,
    i2lebsp_append_of_lt 250 _ _ hA, i2lebsp_append_of_lt 255 255 nk.val hak]
  have e : pieceA ak + 2 ^ 250 * (pieceB ak nk + 2 ^ 10 * (pieceC nk + 2 ^ 240 * pieceD nk)) =
      ak.val + 2 ^ 255 * nk.val := by
    have h1 := val_ak ak
    have h2 := val_nk nk
    unfold pieceB pieceD
    omega
  rw [e]

/-! ## The gates -/

/-- The cells that `commit_ivk` assigns satisfy its gates, when the cells of its
`commit` satisfy the gates of `commit` for the message pieces, with running sums that
are those of the integers of the pieces, and the lookup table holds every 10-bit
word. -/
theorem assignment_gates {T : List (Fp × Fp × Fp)} {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp}
    {xQ yQ : Fp} {ak nk : Fp} {k : ℕ → Fp} {commit : Sinsemilla.Commit.Cells} {out : Fp × Fp}
    (ht : FullRangeTable 10 (T.map Prod.fst))
    (g : Sinsemilla.Commit.Gates T coeff zt xQ yQ (pieces ak nk) k out commit)
    (hz : sumCells commit.z 0 (pieces ak nk) =
      runningSums [pieceA ak, pieceB ak nk, pieceC nk, pieceD nk] (pieces ak nk)) :
    Gates T coeff zt xQ yQ ak nk k out.1 (assignment ak nk commit out) := by
  have hb1 := pieceB1_le ak
  have hd1 := pieceD1_le nk
  have eak : ((pieceA ak + pieceB0 ak * 2 ^ 250 + pieceB1 ak * 2 ^ 254 : ℕ) : Fp) = ak := by
    rw [← val_ak, ZMod.natCast_zmod_val]
  have enk : ((pieceB2 nk + pieceC nk * 32 + pieceD0 nk * 2 ^ 245 + pieceD1 nk * 2 ^ 254 : ℕ) :
      Fp) = nk := by
    rw [← val_nk, ZMod.natCast_zmod_val]
  simp only [pieces, sumCells, runningSums, List.zipWith_cons_cons, List.zipWith_nil_right,
    List.cons.injEq, and_true] at hz
  obtain ⟨ha, -, hc, -⟩ := hz
  have z13a : commit.z 13 = ((pieceA ak / 2 ^ (10 * 13) : ℕ) : Fp) :=
    Sinsemilla.Commit.sumCells_cell ha (i := 13) (by norm_num)
  have z13c : commit.z 39 = ((pieceC nk / 2 ^ (10 * 13) : ℕ) : Fp) :=
    Sinsemilla.Commit.sumCells_cell hc (i := 13) (by norm_num)
  have htp := tp_lt
  exact
    { commit := g
      ivk := rfl
      b0_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      b2_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      d0_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      a_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      b2_c_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      b1_bool_check := isBool_natCast hb1
      d1_bool_check := isBool_natCast hd1
      b_decomposition_check := by
        show (pieceB ak nk : Fp) -
          ((pieceB0 ak : Fp) + (pieceB1 ak : Fp) * 16 + (pieceB2 nk : Fp) * 32) = 0
        unfold pieceB
        push_cast
        ring
      d_decomposition_check := by
        show (pieceD nk : Fp) - ((pieceD0 nk : Fp) + (pieceD1 nk : Fp) * 512) = 0
        unfold pieceD
        push_cast
        ring
      ak_decomposition_check := by
        show (pieceA ak : Fp) + (pieceB0 ak : Fp) * ((2 ^ 250 : ℕ) : Fp) +
          (pieceB1 ak : Fp) * ((2 ^ 254 : ℕ) : Fp) - ak = 0
        push_cast at eak ⊢
        linear_combination eak
      nk_decomposition_check := by
        show (pieceB2 nk : Fp) + (pieceC nk : Fp) * 32 +
          (pieceD0 nk : Fp) * ((2 ^ 245 : ℕ) : Fp) +
          (pieceD1 nk : Fp) * ((2 ^ 254 : ℕ) : Fp) - nk = 0
        push_cast at enk ⊢
        linear_combination enk
      b0_canon_check :=
        top_mul_eq_zero hb1 fun h => by
          show (pieceB0 ak : Fp) = 0
          rw [(canonical_ak h).1, Nat.cast_zero]
      z13_a_check :=
        top_mul_eq_zero hb1 fun h => by
          have hlt := (canonical_ak h).2
          show commit.z 13 = 0
          rw [z13a, Nat.div_eq_of_lt (by omega), Nat.cast_zero]
      a_prime_check := by
        show (pieceA ak : Fp) + ((2 ^ 130 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) - aPrime ak = 0
        unfold aPrime
        ring
      z13_a_prime :=
        top_mul_eq_zero hb1 fun h =>
          sums_prime_eq_zero (canonical_ak h).2 (by omega) rfl
      c0_canon_check :=
        top_mul_eq_zero hd1 fun h => by
          show (pieceD0 nk : Fp) = 0
          rw [(canonical_nk h).1, Nat.cast_zero]
      z13_c_check :=
        top_mul_eq_zero hd1 fun h => by
          have hlt := (canonical_nk h).2
          show commit.z 39 = 0
          rw [z13c, Nat.div_eq_of_lt (by omega), Nat.cast_zero]
      b2_c_prime_check := by
        show (pieceB2 nk : Fp) + (pieceC nk : Fp) * 32 + ((2 ^ 140 : ℕ) : Fp) -
          (-((2 ^ 254 : ℕ) : Fp)) - b2cPrime nk = 0
        unfold b2cPrime
        push_cast
        ring
      z14_b2_c_prime :=
        top_mul_eq_zero hd1 fun h =>
          sums_prime_eq_zero (canonical_nk h).2 (by omega) rfl }

/-- For every `ak`, `nk`, and randomness whose commitment is a point there are cells of
the regions of `commit_ivk` that satisfy their gates, with the `x`-coordinate of that
point in the output cell `ivk`. The window cells `k` hold the digits in radix 8 of a
number `n` below `2^255`, as in `Contract`, the lookup table holds every generator, and
the fixed cells hold the window table of `R`, which has the group's order.

That `SinsemillaCommit_n` of the canonical bits of `ak` and `nk` is a point is the one
exceptional case. The canonicity checks and the range checks of the gadget have none:
they hold of the canonical encodings of every `ak` and `nk`. The cells are
`assignment`, over the cells that `Sinsemilla.Commit.complete` gives. -/
theorem complete {S : ℕ → Point} {T : List (Fp × Fp × Fp)} {Q R : Point}
    {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {ak nk : Fp} {k : ℕ → Fp} {n : ℕ}
    (tbl : FullGeneratorTable S T) (W : MulFixed.WindowTable 84 R coeff zt)
    (order : Pasta.q • R = 0) (hn : n < 2 ^ 255)
    (hk : ∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) {C : Point}
    (hC : Sinsemilla.commit S Q R n (i2lebsp 255 ak.val ++ i2lebsp 255 nk.val) = some C) :
    ∃ w : Cells, Gates T coeff zt (coords Q).1 (coords Q).2 ak nk k (extract C) w ∧
      w.out = coords C := by
  rw [← message_pieces] at hC
  obtain ⟨w, g, hz⟩ :=
    Sinsemilla.Commit.complete tbl W order (pieces_forall₂ ak nk) (by simp [pieces])
      (by simp [pieces]) hn hk hC
  exact ⟨assignment ak nk w (coords C), assignment_gates tbl.fullRangeTable g hz, rfl⟩

/-- `complete` for the generators of the specification, with the hypothesis as
`NoExceptionalCase.commitIvk` gives it: when `Commit^ivk_rivk(ak, nk)` is not `⊥`, it is
some `ivk`, and there are cells of the regions of `commit_ivk` that satisfy their gates
with `ivk` in the output cell. -/
theorem complete_of_ne_none {params : Orchard.Spec.Params} {T : List (Fp × Fp × Fp)}
    {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {ak nk : Fp} {k : ℕ → Fp} {rivk : ℕ}
    (tbl : FullGeneratorTable params.sinsemillaS T)
    (W : MulFixed.WindowTable 84 params.commitIvkR coeff zt)
    (order : Pasta.q • params.commitIvkR = 0) (hn : rivk < 2 ^ 255)
    (hk : ∀ w < 85, k w = ((rivk / 8 ^ w % 8 : ℕ) : Fp))
    (h : Orchard.Spec.commitIvk params rivk ak nk ≠ none) :
    ∃ ivk : Fp, Orchard.Spec.commitIvk params rivk ak nk = some ivk ∧
      ∃ w : Cells,
        Gates T coeff zt (coords params.commitIvkQ).1 (coords params.commitIvkQ).2 ak nk k
          ivk w := by
  unfold Orchard.Spec.commitIvk at h ⊢
  cases hC : Sinsemilla.commit params.sinsemillaS params.commitIvkQ params.commitIvkR rivk
      (i2lebsp 255 ak.val ++ i2lebsp 255 nk.val) with
  | none => rw [hC] at h; exact absurd rfl h
  | some C =>
    obtain ⟨w, g, -⟩ := complete tbl W order hn hk hC
    exact ⟨extract C, rfl, w, g⟩

end Orchard.Proofs.Gadgets.CommitIvk
