module

public import Orchard.Proofs.Gadgets.NoteCommit
public import Halo2.Gadgets.Utilities.Canonical.Sound

/-!
# The NoteCommit gadget establishes its contract

The contracts and the constraints of `note_commit` and of `y_canonicity` are in
`Orchard/Proofs/Gadgets/NoteCommit.lean`. Nothing here depends on a transcription of a
circuit.

- `YCanonicity.sound` derives the contract of `y_canonicity` from its constraints: the
  witnessed bit is the low bit of the canonical `y`.
- `sound` derives the contract of the gadget from its constraints: the canonicity
  checks of the gates make the bits that the pieces hold the message of the
  specification.
- `Contract.of_windows` states the contract for a scalar whose windows the window
  cells are known to hold.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.NoteCommit
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Halo2.Gadgets.Utilities.Canonical

/-! ## The low bit of a `y`-coordinate -/

namespace YCanonicity

/-- The regions of `y_canonicity` establish its contract. -/
theorem sound {y lsb k0 k2 k3 j j' : Fp} {zj zj' : ℕ → Fp}
    (cs : Constraints y lsb k0 k2 k3 j j' zj zj') : Contract y lsb := by
  obtain ⟨L, hL, eL⟩ := exists_le_one_of_isBool cs.lsb_bool
  obtain ⟨K0, hK0, eK0⟩ : Below (2 ^ 9) k0 := cs.k0_range
  obtain ⟨K1, hK1, eK1⟩ : Below (2 ^ 240) (zj 1) := cs.j_range.2.below (i := 1) (by norm_num)
  obtain ⟨K2, hK2, eK2⟩ : Below (2 ^ 4) k2 := cs.k2_range
  obtain ⟨K3, hK3, eK3⟩ := exists_le_one_of_isBool cs.k3_check
  have j_check := cs.j_check
  have y_check := cs.y_check
  have j_prime_check := cs.j_prime_check
  have c1 := cs.k3_k2
  have c2 := cs.k3_z13_j
  have c3 := cs.k3_z13_j_prime
  rw [eL, eK0, eK1] at j_check
  rw [eK2, eK3] at y_check
  rw [eK3, eK2] at c1
  rw [eK3] at c2 c3
  have hj : j = ((L + K0 * 2 + K1 * 1024 : ℕ) : Fp) := by
    push_cast; linear_combination j_check
  have hval := canonical_val (x := y) (lo := L + K0 * 2 + K1 * 1024 + 2 ^ 250 * K2) (top := K3)
    (B := 2 ^ 130)
    (by rw [hj] at y_check; push_cast at y_check ⊢; linear_combination y_check)
    (by omega) hK3 (by norm_num)
    (by
      intro h1
      subst h1
      simp only [Nat.cast_one, one_mul] at c1 c2 c3
      obtain rfl := eq_zero_of_natCast_eq_zero (by omega) c1
      obtain ⟨n, hn, en⟩ := cs.j_range.below_of_eq_zero_at (m := 13) (by norm_num)
        (by norm_num) c2
      obtain ⟨p, hp, ep⟩ := cs.j_prime_range.below_of_eq_zero c3
      have hn' : n < 2 ^ 130 := hn
      have hp' : p < 2 ^ 130 := hp
      rw [hj] at en
      have := eq_of_natCast_eq (by omega) (by omega) en
      refine ⟨by omega, p, hp', ?_⟩
      rw [hj, ep] at j_prime_check
      push_cast at j_prime_check ⊢
      linear_combination j_prime_check)
  have hmod : y.val % 2 = L := by rw [hval]; omega
  unfold Contract
  rw [hmod, eL]

end YCanonicity

/-! ## The gadget -/

/-- The contract for a scalar whose windows the window cells are known to hold, and
for cells that hold two points and a 64-bit value: `cm` is `NoteCommit` of the
specification with that scalar. -/
theorem Contract.of_windows {S : ℕ → Point} {Q R : Point} {gd pkd : Point} {v : ℕ}
    {rho psi : Fp} {k : ℕ → Fp} {cm : Fp × Fp}
    (h : Contract S Q R (coords gd) (coords pkd) (v : Fp) rho psi k cm) (hv : v < 2 ^ 64)
    {n : ℕ} (hn : n < 2 ^ 255) (hk : ∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) (C : Point)
    (hC : commit S Q R n
      (Orchard.Spec.reprP gd ++ Orchard.Spec.reprP pkd ++ i2lebsp 64 v ++ i2lebsp 255 rho.val ++
        i2lebsp 255 psi.val) = some C) :
    cm = coords C := by
  obtain ⟨n', hn', hk', -, hc⟩ := h
  rw [val_natCast_of_lt (lt_trans hv (by norm_num))] at hc
  exact Commit.commit_of_windows ⟨n', hn', hk', hc⟩ hn hk C hC

set_option exponentiation.threshold 1100 in
/-- The regions of `note_commit` establish its contract. -/
theorem sound {S : ℕ → Point} {Q R : Point} {gd pkd : Fp × Fp} {v rho psi : Fp}
    {k : ℕ → Fp} {cm : Fp × Fp}
    {a b c d e f g h : Fp} {zs_a zs_b zs_c zs_d zs_e zs_f zs_g zs_h : List Fp}
    {b0 b1 b2 b3 d0 d1 d2 e0 e1 g0 g1 h0 h1 : Fp}
    {z13_a z13_c z1_d z13_f z1_g z13_g a' bc' ef' gg' : Fp}
    {za' zbc' zef' zgg' : ℕ → Fp}
    (cs : Constraints S Q R gd pkd v rho psi k cm a b c d e f g h
      zs_a zs_b zs_c zs_d zs_e zs_f zs_g zs_h b0 b1 b2 b3 d0 d1 d2 e0 e1 g0 g1 h0 h1
      z13_a z13_c z1_d z13_f z1_g z13_g a' bc' ef' gg' za' zbc' zef' zgg') :
    Contract S Q R gd pkd v rho psi k cm := by
  obtain ⟨n, hn, hk, hlt, hzs, hc⟩ := cs.commit_contract.canonical (by simp)
  have hA : a.val < 2 ^ 250 := hlt (a, 25) (by simp)
  have hB : b.val < 2 ^ 10 := hlt (b, 1) (by simp)
  have hCv : c.val < 2 ^ 250 := hlt (c, 25) (by simp)
  have hD : d.val < 2 ^ 60 := hlt (d, 6) (by simp)
  have hE : e.val < 2 ^ 10 := hlt (e, 1) (by simp)
  have hF : f.val < 2 ^ 250 := hlt (f, 25) (by simp)
  have hG : g.val < 2 ^ 250 := hlt (g, 25) (by simp)
  have hH : h.val < 2 ^ 10 := hlt (h, 1) (by simp)
  simp only [List.map_cons, List.map_nil, List.cons.injEq, and_true] at hzs
  obtain ⟨rfl, -, rfl, rfl, -, rfl, rfl, -⟩ := hzs
  have ez13a := Sinsemilla.Commit.runningSum_cell (by norm_num) cs.z13_a_copy
  have ez13c := Sinsemilla.Commit.runningSum_cell (by norm_num) cs.z13_c_copy
  have ez1d := Sinsemilla.Commit.runningSum_cell (by norm_num) cs.z1_d_copy
  have ez13f := Sinsemilla.Commit.runningSum_cell (by norm_num) cs.z13_f_copy
  have ez1g := Sinsemilla.Commit.runningSum_cell (by norm_num) cs.z1_g_copy
  have ez13g := Sinsemilla.Commit.runningSum_cell (by norm_num) cs.z13_g_copy
  obtain ⟨A, hA, ea, eA⟩ := exists_val hA
  obtain ⟨B, hB, eb, eB⟩ := exists_val hB
  obtain ⟨Cv, hCv, ec, eC⟩ := exists_val hCv
  obtain ⟨D, hD, ed, eD⟩ := exists_val hD
  obtain ⟨E, hE, ee, eE⟩ := exists_val hE
  obtain ⟨F, hF, ef, eF⟩ := exists_val hF
  obtain ⟨G, hG, eg, eG⟩ := exists_val hG
  obtain ⟨H, hH, eh, eH⟩ := exists_val hH
  rw [eA] at ez13a
  rw [eC] at ez13c
  rw [eD] at ez1d
  rw [eF] at ez13f
  rw [eG] at ez1g ez13g
  -- The sub-pieces as natural numbers.
  obtain ⟨B0, hB0, eb0⟩ : Below (2 ^ 4) b0 := cs.b0_range
  obtain ⟨B1, hB1, eb1⟩ := exists_le_one_of_isBool cs.b1_bool
  obtain ⟨B2, hB2, eB2⟩ : ∃ m : ℕ, m < 2 ∧ m = gd.2.val % 2 :=
    ⟨_, Nat.mod_lt _ (by norm_num), rfl⟩
  have eb2 : b2 = (B2 : Fp) := by rw [eB2]; exact cs.gd_y
  obtain ⟨B3, hB3, eb3⟩ : Below (2 ^ 4) b3 := cs.b3_range
  obtain ⟨D0, hD0, ed0⟩ := exists_le_one_of_isBool cs.d0_bool
  obtain ⟨D1, hD1, eD1⟩ : ∃ m : ℕ, m < 2 ∧ m = pkd.2.val % 2 :=
    ⟨_, Nat.mod_lt _ (by norm_num), rfl⟩
  have ed1 : d1 = (D1 : Fp) := by rw [eD1]; exact cs.pkd_y
  obtain ⟨D2, hD2, ed2⟩ : Below (2 ^ 8) d2 := cs.d2_range
  obtain ⟨D3, eD3⟩ : ∃ m : ℕ, m = D / 2 ^ (10 * 1) := ⟨_, rfl⟩
  have hD3 : D3 < 2 ^ 50 := by omega
  obtain ⟨E0, hE0, ee0⟩ : Below (2 ^ 6) e0 := cs.e0_range
  obtain ⟨E1, hE1, ee1⟩ : Below (2 ^ 4) e1 := cs.e1_range
  obtain ⟨G0, hG0, eg0⟩ := exists_le_one_of_isBool cs.g0_bool
  obtain ⟨G1, hG1, eg1⟩ : Below (2 ^ 9) g1 := cs.g1_range
  obtain ⟨G2, eG2⟩ : ∃ m : ℕ, m = G / 2 ^ (10 * 1) := ⟨_, rfl⟩
  have hG2 : G2 < 2 ^ 240 := by omega
  obtain ⟨H0, hH0, eh0⟩ : Below (2 ^ 5) h0 := cs.h0_range
  obtain ⟨H1, hH1, eh1⟩ := exists_le_one_of_isBool cs.h1_bool
  rw [← eD3] at ez1d
  rw [← eG2] at ez1g
  have b_dec := cs.b_decomposition
  have d_dec := cs.d_decomposition
  have e_dec := cs.e_decomposition
  have g_dec := cs.g_decomposition
  have h_dec := cs.h_decomposition
  have gd_dec := cs.gd_decomposition
  have gd_prime := cs.a_prime_check
  have gd_c1 := cs.b1_b0
  have gd_c2 := cs.b1_z13_a
  have gd_c3 := cs.b1_z13_a_prime
  have pk_dec := cs.pkd_decomposition
  have pk_prime := cs.b3_c_prime_check
  have pk_c1 := cs.d0_z13_c
  have pk_c2 := cs.d0_z14_b3_c_prime
  have v_dec := cs.value_check
  have rho_dec := cs.rho_decomposition
  have rho_prime := cs.e1_f_prime_check
  have rho_c1 := cs.g0_z13_f
  have rho_c2 := cs.g0_z14_e1_f_prime
  have psi_dec := cs.psi_decomposition
  have psi_prime := cs.g1_g2_prime_check
  have psi_c1 := cs.h1_h0
  have psi_c2 := cs.h1_z13_g
  have psi_c3 := cs.h1_z13_g1_g2_prime
  rw [eb, eb0, eb1, eb2, eb3] at b_dec
  rw [ed, ed0, ed1, ed2, ez1d] at d_dec
  rw [ee, ee0, ee1] at e_dec
  rw [eg, eg0, eg1, ez1g] at g_dec
  rw [eh, eh0, eh1] at h_dec
  rw [ea, eb0, eb1] at gd_dec
  rw [ea] at gd_prime
  rw [eb1, eb0] at gd_c1
  rw [eb1, ez13a] at gd_c2
  rw [eb1] at gd_c3
  rw [eb3, ec, ed0] at pk_dec
  rw [eb3, ec] at pk_prime
  rw [ed0, ez13c] at pk_c1
  rw [ed0] at pk_c2
  rw [ed2, ez1d, ee0] at v_dec
  rw [ee1, ef, eg0] at rho_dec
  rw [ee1, ef] at rho_prime
  rw [eg0, ez13f] at rho_c1
  rw [eg0] at rho_c2
  rw [eg1, ez1g, eh0, eh1] at psi_dec
  rw [eg1, ez1g] at psi_prime
  rw [eh1, eh0] at psi_c1
  rw [eh1, ez13g] at psi_c2
  rw [eh1] at psi_c3
  -- The pieces from their sub-pieces.
  have vB : B = B0 + B1 * 16 + B2 * 32 + B3 * 64 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination b_dec)
  have vD : D = D0 + D1 * 2 + D2 * 4 + D3 * 1024 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination d_dec)
  have vE : E = E0 + E1 * 64 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination e_dec)
  have vG : G = G0 + G1 * 2 + G2 * 1024 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination g_dec)
  have vH : H = H0 + H1 * 32 :=
    eq_of_natCast_eq (by omega) (by omega) (by push_cast; linear_combination h_dec)
  -- The inputs as natural numbers.
  have vgd : gd.1.val = A + 2 ^ 250 * B0 + 2 ^ 254 * B1 :=
    canonical_val (lo := A + 2 ^ 250 * B0) (B := 2 ^ 130)
      (by push_cast at gd_dec ⊢; linear_combination -gd_dec) (by omega) hB1 (by norm_num)
      (by
        intro h1
        subst h1
        simp only [Nat.cast_one, one_mul] at gd_c1 gd_c2 gd_c3
        obtain rfl := eq_zero_of_natCast_eq_zero (by omega) gd_c1
        have hz := eq_zero_of_natCast_eq_zero (by omega) gd_c2
        obtain ⟨p, hp, ep⟩ := cs.a_prime_range.below_of_eq_zero gd_c3
        have hp' : p < 2 ^ 130 := hp
        refine ⟨by omega, p, hp', ?_⟩
        rw [ep] at gd_prime
        push_cast at gd_prime ⊢
        linear_combination gd_prime)
  have vpk : pkd.1.val = B3 + 16 * Cv + 2 ^ 254 * D0 :=
    canonical_val (lo := B3 + 16 * Cv) (B := 2 ^ 140)
      (by push_cast at pk_dec ⊢; linear_combination -pk_dec) (by omega) hD0 (by norm_num)
      (by
        intro h1
        subst h1
        simp only [Nat.cast_one, one_mul] at pk_c1 pk_c2
        have hz := eq_zero_of_natCast_eq_zero (by omega) pk_c1
        obtain ⟨p, hp, ep⟩ := cs.b3_c_prime_range.below_of_eq_zero pk_c2
        have hp' : p < 2 ^ 140 := hp
        refine ⟨by omega, p, hp', ?_⟩
        rw [ep] at pk_prime
        push_cast at pk_prime ⊢
        linear_combination pk_prime)
  have ev : v = ((D2 + 2 ^ 8 * D3 + 2 ^ 58 * E0 : ℕ) : Fp) := by
    push_cast; linear_combination -v_dec
  have hvlt : D2 + 2 ^ 8 * D3 + 2 ^ 58 * E0 < 2 ^ 64 := by omega
  have vv : v.val = D2 + 2 ^ 8 * D3 + 2 ^ 58 * E0 := by
    rw [ev]; exact val_natCast_of_lt (by omega)
  have vrho : rho.val = E1 + 16 * F + 2 ^ 254 * G0 :=
    canonical_val (lo := E1 + 16 * F) (B := 2 ^ 140)
      (by push_cast at rho_dec ⊢; linear_combination -rho_dec) (by omega) hG0 (by norm_num)
      (by
        intro h1
        subst h1
        simp only [Nat.cast_one, one_mul] at rho_c1 rho_c2
        have hz := eq_zero_of_natCast_eq_zero (by omega) rho_c1
        obtain ⟨p, hp, ep⟩ := cs.e1_f_prime_range.below_of_eq_zero rho_c2
        have hp' : p < 2 ^ 140 := hp
        refine ⟨by omega, p, hp', ?_⟩
        rw [ep] at rho_prime
        push_cast at rho_prime ⊢
        linear_combination rho_prime)
  have vpsi : psi.val = G1 + 2 ^ 9 * G2 + 2 ^ 249 * H0 + 2 ^ 254 * H1 :=
    canonical_val (lo := G1 + 2 ^ 9 * G2 + 2 ^ 249 * H0) (B := 2 ^ 130)
      (by push_cast at psi_dec ⊢; linear_combination -psi_dec) (by omega) hH1 (by norm_num)
      (by
        intro h1
        subst h1
        simp only [Nat.cast_one, one_mul] at psi_c1 psi_c2 psi_c3
        obtain rfl := eq_zero_of_natCast_eq_zero (by omega) psi_c1
        have hz := eq_zero_of_natCast_eq_zero (by omega) psi_c2
        obtain ⟨p, hp, ep⟩ := cs.g1_g2_prime_range.below_of_eq_zero psi_c3
        have hp' : p < 2 ^ 130 := hp
        refine ⟨by omega, p, hp', ?_⟩
        rw [ep] at psi_prime
        push_cast at psi_prime ⊢
        linear_combination psi_prime)
  refine ⟨n, hn, hk, ⟨_, hvlt, ev⟩, fun C hC => ?_⟩
  -- The value of the words of all pieces is the number whose bits are the message.
  obtain ⟨W, eW⟩ : ∃ W : ℕ, A + 2 ^ 250 * (B + 2 ^ 10 * (Cv + 2 ^ 250 * (D + 2 ^ 60 *
      (E + 2 ^ 10 * (F + 2 ^ 250 * (G + 2 ^ 250 * H)))))) = W := ⟨_, rfl⟩
  obtain ⟨hWlt, hval⟩ := message_value (W := W) hA hB0 hB1 hB2 hB3 hCv hD0 hD1 hD2 hD3 hE0
    hE1 hF hG0 hG1 hG2 hH0 hH1 (by rw [← eW, vB, vD, vE, vG, vH]; ring) vgd vpk vv vrho vpsi
  have hbits : i2lebsp 255 gd.1.val ++ [gd.2.val.testBit 0] ++
        (i2lebsp 255 pkd.1.val ++ [pkd.2.val.testBit 0]) ++ i2lebsp 64 v.val ++
        i2lebsp 255 rho.val ++ i2lebsp 255 psi.val = i2lebsp 1086 W := by
    rw [← hval, eB2, eD1]
    exact message_bits (lt_trans (ZMod.val_lt gd.1) p_lt_two_pow_255)
      (lt_trans (ZMod.val_lt pkd.1) p_lt_two_pow_255) (by rw [vv]; exact hvlt)
      (lt_trans (ZMod.val_lt rho) p_lt_two_pow_255)
  have hpieces : ([(a, 25), (b, 1), (c, 25), (d, 6), (e, 1), (f, 25), (g, 25), (h, 1)].flatMap
      fun p : Fp × ℕ => i2lebsp (10 * p.2) p.1.val) = i2lebsp (10 * 109) W := by
    simp only [List.flatMap_cons, List.flatMap_nil, List.append_nil]
    rw [eA, eB, eC, eD, eE, eF, eG, eH]
    show i2lebsp 250 A ++ (i2lebsp 10 B ++ (i2lebsp 250 Cv ++ (i2lebsp 60 D ++
      (i2lebsp 10 E ++ (i2lebsp 250 F ++ (i2lebsp 250 G ++ i2lebsp 10 H)))))) = _
    rw [i2lebsp_append_of_lt 250 10 H hG, i2lebsp_append_of_lt 250 _ _ hF,
      i2lebsp_append_of_lt 10 _ _ hE, i2lebsp_append_of_lt 60 _ _ hD,
      i2lebsp_append_of_lt 250 _ _ hCv, i2lebsp_append_of_lt 10 _ _ hB,
      i2lebsp_append_of_lt 250 _ _ hA, eW]
  rw [hbits, Commit.commit_congr_chunks (chunks_i2lebsp_pad hWlt), ← hpieces] at hC
  exact hc C hC

end Orchard.Proofs.Gadgets.NoteCommit
