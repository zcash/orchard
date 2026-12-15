module

public import Orchard.Proofs.Gadgets.CommitIvk
public import Halo2.Gadgets.Utilities.Canonical.Sound

/-!
# The CommitIvk gadget establishes its contract

`sound` derives the `Contract` of `commit_ivk` from its `Constraints`, both of
`Orchard/Proofs/Gadgets/CommitIvk.lean`: the canonicity checks of the gate make the
bits that the pieces hold the canonical encodings of `ak` and `nk`.
`Contract.of_windows` states the contract for a scalar whose windows the window
cells are known to hold. `Gates.constraints` derives the constraints from the gates and
the lookups of the regions (`Gates`), by the `sound` of each instruction that the gadget
calls, and `Gates.sound` the contract. Nothing here depends on a transcription of a
circuit.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.CommitIvk
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Utilities.Canonical
open Halo2.Gadgets.Sinsemilla (i2lebsp_append_of_lt)

/-- The contract for a scalar whose windows the window cells are known to hold: `ivk`
is the commitment with that scalar. -/
theorem Contract.of_windows {S : ℕ → Point} {Q R : Point} {ak nk : Fp} {k : ℕ → Fp}
    {ivk : Fp} (h : Contract S Q R ak nk k ivk) {n : ℕ} (hn : n < 2 ^ 255)
    (hk : ∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) (C : Point)
    (hC : Sinsemilla.commit S Q R n (i2lebsp 255 ak.val ++ i2lebsp 255 nk.val) = some C) :
    ivk = extract C := by
  obtain ⟨n', hn', hk', hc⟩ := h
  have h8 : (2 : ℕ) ^ 255 = 8 ^ 85 := by norm_num
  rw [h8] at hn hn'
  obtain rfl := MulFixed.scalar_unique hn' hn fun w hw => (hk' w hw).symm.trans (hk w hw)
  exact hc C hC

set_option exponentiation.threshold 600 in
/-- The regions of `commit_ivk` establish its contract. -/
theorem sound {S : ℕ → Point} {Q R : Point} {ak nk : Fp} {k : ℕ → Fp} {ivk : Fp}
    {a b c d b0 b1 b2 d0 d1 z13_a z13_c a' bc' : Fp} {zs_a zs_b zs_c zs_d : List Fp}
    {za' zbc' : ℕ → Fp} {out : Fp × Fp}
    (h : Constraints S Q R ak nk k ivk a b c d b0 b1 b2 d0 d1 z13_a z13_c a' bc'
      zs_a zs_b zs_c zs_d za' zbc' out) :
    Contract S Q R ak nk k ivk := by
  obtain ⟨n, hn, hk, hlt, hzs, hc⟩ := h.commit_contract.canonical (by simp)
  refine ⟨n, hn, hk, fun C hC => ?_⟩
  have hA : a.val < 2 ^ 250 := hlt (a, 25) (by simp)
  have hB : b.val < 2 ^ 10 := hlt (b, 1) (by simp)
  have hCv : c.val < 2 ^ 240 := hlt (c, 24) (by simp)
  have hD : d.val < 2 ^ 10 := hlt (d, 1) (by simp)
  simp only [List.map_cons, List.map_nil, List.cons.injEq, and_true] at hzs
  obtain ⟨rfl, -, rfl, -⟩ := hzs
  have ez13a := Sinsemilla.Commit.runningSum_cell (by norm_num) h.z13_a_copy
  have ez13c := Sinsemilla.Commit.runningSum_cell (by norm_num) h.z13_c_copy
  obtain ⟨A, hA, ea, eA⟩ := exists_val hA
  obtain ⟨B, hB, eb, eB⟩ := exists_val hB
  obtain ⟨Cv, hCv, ec, eC⟩ := exists_val hCv
  obtain ⟨D, hD, ed, eD⟩ := exists_val hD
  rw [eA] at ez13a
  rw [eC] at ez13c
  obtain ⟨n0, hn0, eb0⟩ : Below (2 ^ 4) b0 := h.b0_range
  obtain ⟨n2, hn2, eb2⟩ : Below (2 ^ 5) b2 := h.b2_range
  obtain ⟨e0, he0, ed0⟩ : Below (2 ^ 9) d0 := h.d0_range
  obtain ⟨n1, hn1, eb1⟩ := exists_le_one_of_isBool h.b1_bool_check
  obtain ⟨e1, he1, ed1⟩ := exists_le_one_of_isBool h.d1_bool_check
  have bd := h.b_decomposition_check
  have dd := h.d_decomposition_check
  have akd := h.ak_decomposition_check
  have nkd := h.nk_decomposition_check
  have b0c := h.b0_canon_check
  have z13a := h.z13_a_check
  have ap := h.a_prime_check
  have zap := h.z13_a_prime
  have d0c := h.c0_canon_check
  have z13c := h.z13_c_check
  have cp := h.b2_c_prime_check
  have zcp := h.z14_b2_c_prime
  rw [ea, eb0, eb1] at akd
  rw [eb, eb0, eb1, eb2] at bd
  rw [ed, ed0, ed1] at dd
  rw [eb2, ec, ed0, ed1] at nkd
  rw [eb1, eb0] at b0c
  rw [eb1, ez13a] at z13a
  rw [ea] at ap
  rw [eb1] at zap
  rw [ed1, ed0] at d0c
  rw [ed1, ez13c] at z13c
  rw [eb2, ec] at cp
  rw [ed1] at zcp
  -- The words of the two short pieces.
  have vB : B = n0 + n1 * 16 + n2 * 32 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination bd)
  have vD : D = e0 + e1 * 512 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination dd)
  -- Canonicity of `ak` and of `nk`.
  have vak : ak.val = A + 2 ^ 250 * n0 + 2 ^ 254 * n1 :=
    canonical_val (lo := A + 2 ^ 250 * n0) (B := 2 ^ 130)
      (by push_cast at akd ⊢; linear_combination -akd) (by omega) hn1 (by norm_num)
      (by
        intro h1
        subst h1
        simp only [Nat.cast_one, one_mul] at b0c z13a zap
        obtain rfl := eq_zero_of_natCast_eq_zero (by omega) b0c
        have hz := eq_zero_of_natCast_eq_zero (by omega) z13a
        obtain ⟨p, hp, ep⟩ := h.a_prime_range.below_of_eq_zero zap
        have hp' : p < 2 ^ 130 := hp
        refine ⟨by omega, p, hp', ?_⟩
        rw [ep] at ap
        push_cast at ap ⊢
        linear_combination ap)
  have vnk : nk.val = n2 + 32 * Cv + 2 ^ 245 * e0 + 2 ^ 254 * e1 :=
    canonical_val (lo := n2 + 32 * Cv + 2 ^ 245 * e0) (B := 2 ^ 140)
      (by push_cast at nkd ⊢; linear_combination -nkd) (by omega) he1 (by norm_num)
      (by
        intro h1
        subst h1
        simp only [Nat.cast_one, one_mul] at d0c z13c zcp
        obtain rfl := eq_zero_of_natCast_eq_zero (by omega) d0c
        have hz := eq_zero_of_natCast_eq_zero (by omega) z13c
        obtain ⟨p, hp, ep⟩ := h.b2_c_prime_range.below_of_eq_zero zcp
        have hp' : p < 2 ^ 140 := hp
        refine ⟨by omega, p, hp', ?_⟩
        rw [ep] at cp
        push_cast at cp ⊢
        linear_combination cp)
  -- The bits of the pieces are the canonical bits of `ak` and `nk`.
  have hak : ak.val < 2 ^ 255 := lt_trans (ZMod.val_lt ak) p_lt_two_pow_255
  have hbits : ([(a, 25), (b, 1), (c, 24), (d, 1)].flatMap fun p : Fp × ℕ =>
      i2lebsp (10 * p.2) p.1.val) = i2lebsp 255 ak.val ++ i2lebsp 255 nk.val := by
    simp only [List.flatMap_cons, List.flatMap_nil, List.append_nil]
    rw [eA, eB, eC, eD]
    show i2lebsp 250 A ++ (i2lebsp 10 B ++ (i2lebsp 240 Cv ++ i2lebsp 10 D)) = _
    rw [i2lebsp_append_of_lt 240 10 D hCv, i2lebsp_append_of_lt 10 _ _ hB,
      i2lebsp_append_of_lt 250 _ _ hA, i2lebsp_append_of_lt 255 255 nk.val hak]
    have e : A + 2 ^ 250 * (B + 2 ^ 10 * (Cv + 2 ^ 240 * D)) = ak.val + 2 ^ 255 * nk.val := by
      rw [vak, vnk, vB, vD]
      ring
    rw [e]
  rw [hbits] at hc
  exact h.ivk.trans (congrArg Prod.fst (hc C hC))

/-- Cells that satisfy `Gates` satisfy `Constraints`, when the lookup table holds the
generators `S`, `Q` is not the identity, and the fixed cells hold the window table of
`R`, which has the group's order: the running sums of the pieces are the cells of the
column of running sums of the hash on the rows of each piece. -/
theorem Gates.constraints {S : ℕ → Point} {T : List (Fp × Fp × Fp)} {Q R : Point}
    {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {ak nk : Fp} {k : ℕ → Fp} {ivk : Fp} {w : Cells}
    (tbl : Sinsemilla.HashToPoint.GeneratorTable S T) (hQ0 : Q ≠ 0)
    (W : MulFixed.WindowTable 84 R coeff zt) (order : Pasta.q • R = 0)
    (g : Gates T coeff zt (coords Q).1 (coords Q).2 ak nk k ivk w) :
    Constraints S Q R ak nk k ivk w.a w.b w.c w.d w.b0 w.b1 w.b2 w.d0 w.d1
      (w.commit.z 13) (w.commit.z 39) w.a' w.bc'
      ((List.range' 0 25).map w.commit.z) ((List.range' 25 1).map w.commit.z)
      ((List.range' 26 24).map w.commit.z) ((List.range' 50 1).map w.commit.z)
      w.za' w.zbc' w.out where
  commit_contract :=
    Sinsemilla.Commit.Gates.sound tbl hQ0 W order (by simp) (by simp) g.commit
  ivk := g.ivk
  z13_a_copy := rfl
  z13_c_copy := rfl
  b0_range :=
    LookupRangeCheck.ShortRangeCheck.sound tbl.rangeTable (by norm_num)
      LookupRangeCheck.ShortRangeCheck.ten_bits g.b0_range
  b2_range :=
    LookupRangeCheck.ShortRangeCheck.sound tbl.rangeTable (by norm_num)
      LookupRangeCheck.ShortRangeCheck.ten_bits g.b2_range
  d0_range :=
    LookupRangeCheck.ShortRangeCheck.sound tbl.rangeTable (by norm_num)
      LookupRangeCheck.ShortRangeCheck.ten_bits g.d0_range
  a_prime_range := LookupRangeCheck.RangeCheck.sound tbl.rangeTable g.a_prime_range
  b2_c_prime_range := LookupRangeCheck.RangeCheck.sound tbl.rangeTable g.b2_c_prime_range
  b1_bool_check := g.b1_bool_check
  d1_bool_check := g.d1_bool_check
  b_decomposition_check := g.b_decomposition_check
  d_decomposition_check := g.d_decomposition_check
  ak_decomposition_check := g.ak_decomposition_check
  nk_decomposition_check := g.nk_decomposition_check
  b0_canon_check := g.b0_canon_check
  z13_a_check := g.z13_a_check
  a_prime_check := g.a_prime_check
  z13_a_prime := g.z13_a_prime
  c0_canon_check := g.c0_canon_check
  z13_c_check := g.z13_c_check
  b2_c_prime_check := g.b2_c_prime_check
  z14_b2_c_prime := g.z14_b2_c_prime

/-- `sound` from the gates: cells that satisfy `Gates` establish the contract, under
the hypotheses of `Gates.constraints`. -/
theorem Gates.sound {S : ℕ → Point} {T : List (Fp × Fp × Fp)} {Q R : Point}
    {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {ak nk : Fp} {k : ℕ → Fp} {ivk : Fp} {w : Cells}
    (tbl : Sinsemilla.HashToPoint.GeneratorTable S T) (hQ0 : Q ≠ 0)
    (W : MulFixed.WindowTable 84 R coeff zt) (order : Pasta.q • R = 0)
    (g : Gates T coeff zt (coords Q).1 (coords Q).2 ak nk k ivk w) :
    Contract S Q R ak nk k ivk :=
  CommitIvk.sound (g.constraints tbl hQ0 W order)

end Orchard.Proofs.Gadgets.CommitIvk
