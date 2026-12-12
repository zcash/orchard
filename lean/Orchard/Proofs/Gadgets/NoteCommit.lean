module

public import Orchard.Proofs.Gadgets.Sinsemilla

/-!
# The NoteCommit gadget

`note_commit` of the Orchard circuit (`src/circuit/note_commit.rs`), over plain field
elements. Nothing here depends on a transcription of a circuit.

The gadget commits to eight message pieces with `CommitDomain::commit` of
`halo2_gadgets`: `a` (25 words), `b` (1), `c` (25), `d` (6), `e` (1), `f` (25), `g`
(25), and `h` (1). Its gates split `b`, `d`, `e`, `g`, and `h` into sub-pieces, and tie
the pieces to `x(g_d)`, `x(pk_d)`, `v`, `ρ`, and `ψ` as field elements, with a
canonicity check where a 255-bit encoding could exceed the field modulus. The low bit
of each `y`-coordinate is a sub-piece, tied to the coordinate by `y_canonicity`.

- The first section relates the bits of the message of the specification to the words
  of the pieces.
- `YCanonicity.Contract` and `YCanonicity.Constraints` are `y_canonicity`: the
  witnessed bit is the low bit of the canonical `y`.
- `Contract` is what the gadget provides: the window cells of `rcm` hold the windows of
  a number, the value is a 64-bit number, and the output is `NoteCommit` of the
  specification for that number, when that is not `⊥`.
- `Constraints` is what the regions of the gadget constrain, by the contracts of the
  instructions it calls (`Halo2.Gadgets.Sinsemilla.Commit.Contract`, the range checks
  of `Halo2.Gadgets.Utilities.LookupRangeCheck`, and `YCanonicity.Contract`) and the
  polynomials of its gates.

One theorem is about each of the two, in the namespace of this module:

- `YCanonicity.sound` and `sound`, in `Orchard/Proofs/Sound/Gadgets/NoteCommit.lean`,
  derive each contract from its constraints.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.NoteCommit
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Orchard.Proofs.Gadgets.Sinsemilla

/-! ## Bits and chunks -/

/-- The low bit of a number, as a sequence of one bit. -/
theorem testBit_zero_singleton (n : ℕ) : [n.testBit 0] = i2lebsp 1 (n % 2) := by
  have h1 : i2lebsp 1 n = [n.testBit 0] := rfl
  have h2 := i2lebsp_mod 1 n
  rw [pow_one] at h2
  rw [h2, h1]

/-- A nonempty list no longer than a chunk is one chunk. -/
theorem toChunks_short {α : Type} (k : ℕ) (a : α) (as : List α) (h : as.length ≤ k) :
    List.toChunks (k + 1) (a :: as) = [a :: as] := by
  rw [toChunks_cons, List.take_of_length_le h, List.drop_of_length_le h, toChunks_nil]

/-- The chunks of at most ten bits of a number are one word. -/
theorem chunks_i2lebsp_short (n : ℕ) (h0 : 0 < n) (h10 : n ≤ 10) (x : ℕ) :
    chunks (i2lebsp n x) = [x % 2 ^ n] := by
  have hl := i2lebsp_length n x
  cases hbs : i2lebsp n x with
  | nil => rw [hbs] at hl; simp at hl; omega
  | cons a as =>
    rw [hbs] at hl
    simp only [chunks]
    rw [toChunks_short 9 a as (by simp at hl; omega), List.map_singleton, ← hbs,
      lebs2ip_i2lebsp]

/-- The 1086 bits of the NoteCommit message have the chunks of the message padded to
1090 bits. -/
theorem chunks_i2lebsp_pad {W : ℕ} (hW : W < 2 ^ 1086) :
    chunks (i2lebsp 1086 W) = chunks (i2lebsp (10 * 109) W) := by
  have e1 : i2lebsp 1086 W = i2lebsp 1080 W ++ i2lebsp 6 (W / 2 ^ 1080) := i2lebsp_add 1080 6 W
  have e2 : i2lebsp (10 * 109) W = i2lebsp 1080 W ++ i2lebsp 10 (W / 2 ^ 1080) :=
    i2lebsp_add 1080 10 W
  have hlt : W / 2 ^ 1080 < 2 ^ 6 := by omega
  rw [e1, e2, chunks_append 108 _ _ (i2lebsp_length ..), chunks_append 108 _ _ (i2lebsp_length ..),
    chunks_i2lebsp_short 6 (by norm_num) (by norm_num),
    chunks_i2lebsp_short 10 (by norm_num) (by norm_num), Nat.mod_eq_of_lt hlt,
    Nat.mod_eq_of_lt (lt_trans hlt (by norm_num))]

/-- The message of the specification as the bits of one number. -/
theorem message_bits {X Y X' Y' v R S : ℕ} (hX : X < 2 ^ 255) (hX' : X' < 2 ^ 255)
    (hv : v < 2 ^ 64) (hR : R < 2 ^ 255) :
    i2lebsp 255 X ++ [Y.testBit 0] ++ (i2lebsp 255 X' ++ [Y'.testBit 0]) ++ i2lebsp 64 v ++
        i2lebsp 255 R ++ i2lebsp 255 S =
      i2lebsp 1086 (X + 2 ^ 255 * (Y % 2 + 2 ^ 1 * (X' + 2 ^ 255 * (Y' % 2 + 2 ^ 1 *
        (v + 2 ^ 64 * (R + 2 ^ 255 * S)))))) := by
  have hY : Y % 2 < 2 ^ 1 := Nat.mod_lt _ (by norm_num)
  have hY' : Y' % 2 < 2 ^ 1 := Nat.mod_lt _ (by norm_num)
  rw [testBit_zero_singleton, testBit_zero_singleton]
  simp only [List.append_assoc]
  rw [i2lebsp_append_of_lt 255 255 _ hR, i2lebsp_append_of_lt 64 _ _ hv,
    i2lebsp_append_of_lt 1 _ _ hY', i2lebsp_append_of_lt 255 _ _ hX',
    i2lebsp_append_of_lt 1 _ _ hY, i2lebsp_append_of_lt 255 _ _ hX]

/-- The value of the 109 words, from the pieces, is the number whose bits are the
message of the specification, and it has at most 1086 bits. -/
theorem message_value {A B0 B1 B2 B3 C D0 D1 D2 D3 E0 E1 F G0 G1 G2 H0 H1 W X X' v R S : ℕ}
    (hA : A < 2 ^ 250) (hB0 : B0 < 2 ^ 4) (hB1 : B1 ≤ 1) (hB2 : B2 < 2) (hB3 : B3 < 2 ^ 4)
    (hC : C < 2 ^ 250) (hD0 : D0 ≤ 1) (hD1 : D1 < 2) (hD2 : D2 < 2 ^ 8) (hD3 : D3 < 2 ^ 50)
    (hE0 : E0 < 2 ^ 6) (hE1 : E1 < 2 ^ 4) (hF : F < 2 ^ 250) (hG0 : G0 ≤ 1) (hG1 : G1 < 2 ^ 9)
    (hG2 : G2 < 2 ^ 240) (hH0 : H0 < 2 ^ 5) (hH1 : H1 ≤ 1)
    (e : A + 2 ^ 250 * (B0 + B1 * 16 + B2 * 32 + B3 * 64 + 2 ^ 10 * (C + 2 ^ 250 *
      (D0 + D1 * 2 + D2 * 4 + 2 ^ 10 * (D3 + 2 ^ 50 * (E0 + E1 * 64 + 2 ^ 10 * (F + 2 ^ 250 *
        (G0 + G1 * 2 + 2 ^ 10 * (G2 + 2 ^ 240 * (H0 + H1 * 32))))))))) = W)
    (vgd : X = A + 2 ^ 250 * B0 + 2 ^ 254 * B1) (vpk : X' = B3 + 16 * C + 2 ^ 254 * D0)
    (vv : v = D2 + 2 ^ 8 * D3 + 2 ^ 58 * E0) (vrho : R = E1 + 16 * F + 2 ^ 254 * G0)
    (vpsi : S = G1 + 2 ^ 9 * G2 + 2 ^ 249 * H0 + 2 ^ 254 * H1) :
    W < 2 ^ 1086 ∧
      X + 2 ^ 255 * (B2 + 2 ^ 1 * (X' + 2 ^ 255 * (D1 + 2 ^ 1 *
        (v + 2 ^ 64 * (R + 2 ^ 255 * S))))) = W := by
  subst vgd vpk vv vrho vpsi e
  refine ⟨?_, by ring⟩
  have t1 : H0 + H1 * 32 < 2 ^ 6 := by omega
  have t2 := radix_lt hG2 t1
  have t3 := radix_lt (by omega : G0 + G1 * 2 < 2 ^ 10) t2
  have t4 := radix_lt hF t3
  have t5 := radix_lt (by omega : E0 + E1 * 64 < 2 ^ 10) t4
  have t6 := radix_lt hD3 t5
  have t7 := radix_lt (by omega : D0 + D1 * 2 + D2 * 4 < 2 ^ 10) t6
  have t8 := radix_lt hC t7
  have t9 := radix_lt (by omega : B0 + B1 * 16 + B2 * 32 + B3 * 64 < 2 ^ 10) t8
  exact Nat.lt_of_lt_of_eq (radix_lt hA t9) (congrArg (2 ^ ·) (by norm_num))

/-! ## The low bit of a `y`-coordinate -/

namespace YCanonicity

/-- What `y_canonicity` provides, over the cell `y` and the returned cell `lsb`: the
returned cell holds the low bit of the natural number of `y`. -/
def Contract (y lsb : Fp) : Prop := lsb = ((y.val % 2 : ℕ) : Fp)

/-- What the regions of `y_canonicity` constrain:
`y = lsb + 2 k_0 + 2^10 k_1 + 2^250 k_2 + 2^254 k_3` with a canonicity check. The
cells `k0` and `k2` are range-checked to 9 and 4 bits; `j = lsb + 2 k_0 + 2^10 k_1` is
decomposed into 25 words of ten bits with running sum `zj`, in strict mode, and `k_1`
is the cell `zj 1`; and `j' = j + 2^130 - t_P` is decomposed into 13 words with
running sum `zj'`. The equations are those of the gate `y coordinate checks`, and
`lsb_bool` is the Boolean check of `lsb` that the gate of the message piece holding it
makes. -/
structure Constraints (y lsb k0 k2 k3 j j' : Fp) (zj zj' : ℕ → Fp) : Prop where
  k0_range : LookupRangeCheck.ShortRangeCheck.Contract 9 k0
  k2_range : LookupRangeCheck.ShortRangeCheck.Contract 4 k2
  j_range : LookupRangeCheck.RangeCheck.Contract 10 25 true j zj
  j_prime_range : LookupRangeCheck.RangeCheck.Contract 10 13 false j' zj'
  lsb_bool : IsBool lsb
  k3_check : IsBool k3
  j_check : j - (lsb + k0 * 2 + zj 1 * 1024) = 0
  y_check : y - (j + k2 * ((2 ^ 250 : ℕ) : Fp) + k3 * ((2 ^ 254 : ℕ) : Fp)) = 0
  j_prime_check : j + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - j' = 0
  /-- "k_3 = 1 => k_2 = 0". -/
  k3_k2 : k3 * k2 = 0
  /-- "k_3 = 1 => z13_j = 0", with the cell of the range check of `j` that the gate's
  cell copies. -/
  k3_z13_j : k3 * zj 13 = 0
  /-- "k_3 = 1 => z13_j_prime = 0", with the cell of the range check of `j'` that the
  gate's cell copies. -/
  k3_z13_j_prime : k3 * zj' 13 = 0

end YCanonicity

/-! ## The gadget -/

/-- What `note_commit` provides, for the generators `S`, `Q`, and `R` that the circuit
fixes, over the cells of the points `gd` and `pkd`, the cells `v`, `rho`, and `psi`,
the window cells `k` of the randomness, and the cells `cm` of the returned point. The
window cells are the 85 digits in radix 8 of a number `n` below `2^255`, `v` is a
64-bit number, and `cm` is `SinsemillaCommit_n` of the message of the specification:
the canonical bits of the `x`-coordinates and the low bits of the `y`-coordinates of
the two points, and the canonical bits of `v`, `rho`, and `psi`. Nothing is established
of `cm` when the commitment is `⊥`. -/
def Contract (S : ℕ → Point) (Q R : Point) (gd pkd : Fp × Fp) (v rho psi : Fp)
    (k : ℕ → Fp) (cm : Fp × Fp) : Prop :=
  ∃ n : ℕ, n < 2 ^ 255 ∧ (∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) ∧ Below (2 ^ 64) v ∧
    ∀ C : Point,
      commit S Q R n
        (i2lebsp 255 gd.1.val ++ [gd.2.val.testBit 0] ++
          (i2lebsp 255 pkd.1.val ++ [pkd.2.val.testBit 0]) ++ i2lebsp 64 v.val ++
          i2lebsp 255 rho.val ++ i2lebsp 255 psi.val) = some C →
        cm = coords C

/-- What the regions of `note_commit` constrain. The commitment to the eight pieces is
given by the contract of `commit`: its running sums are `zs_a` to `zs_h`, and its
output cells are `cm`. The cells `z13_a`, `z13_c`, `z1_d`, `z13_f`, `z1_g`, and `z13_g`
are copies of cells of those running sums. The sub-pieces `b0`, `b3`, `d2`, `e0`, `e1`,
`g1`, and `h0` are range-checked to 4, 4, 8, 6, 4, 9, and 5 bits; `b2` and `d1` are the
low bits of `gd.2` and `pkd.2` by `y_canonicity`; and the four primed values are
decomposed into 13 or 14 words of ten bits. The equations are those of the gates
`NoteCommit MessagePiece b`, `d`, `e`, `g`, `h` and `NoteCommit input g_d`, `pk_d`,
`value`, `rho`, `psi`; where a gate's cell copies the last cell of the range check of
a primed value, the equation is stated with that cell. -/
structure Constraints (S : ℕ → Point) (Q R : Point) (gd pkd : Fp × Fp) (v rho psi : Fp)
    (k : ℕ → Fp) (cm : Fp × Fp)
    (a b c d e f g h : Fp) (zs_a zs_b zs_c zs_d zs_e zs_f zs_g zs_h : List Fp)
    (b0 b1 b2 b3 d0 d1 d2 e0 e1 g0 g1 h0 h1 : Fp)
    (z13_a z13_c z1_d z13_f z1_g z13_g a' bc' ef' gg' : Fp)
    (za' zbc' zef' zgg' : ℕ → Fp) : Prop where
  commit_contract :
    Commit.Contract S Q R
      [(a, 25), (b, 1), (c, 25), (d, 6), (e, 1), (f, 25), (g, 25), (h, 1)] k
      [zs_a, zs_b, zs_c, zs_d, zs_e, zs_f, zs_g, zs_h] cm
  z13_a_copy : zs_a[13]? = some z13_a
  z13_c_copy : zs_c[13]? = some z13_c
  z1_d_copy : zs_d[1]? = some z1_d
  z13_f_copy : zs_f[13]? = some z13_f
  z1_g_copy : zs_g[1]? = some z1_g
  z13_g_copy : zs_g[13]? = some z13_g
  b0_range : LookupRangeCheck.ShortRangeCheck.Contract 4 b0
  b3_range : LookupRangeCheck.ShortRangeCheck.Contract 4 b3
  d2_range : LookupRangeCheck.ShortRangeCheck.Contract 8 d2
  e0_range : LookupRangeCheck.ShortRangeCheck.Contract 6 e0
  e1_range : LookupRangeCheck.ShortRangeCheck.Contract 4 e1
  g1_range : LookupRangeCheck.ShortRangeCheck.Contract 9 g1
  h0_range : LookupRangeCheck.ShortRangeCheck.Contract 5 h0
  gd_y : YCanonicity.Contract gd.2 b2
  pkd_y : YCanonicity.Contract pkd.2 d1
  a_prime_range : LookupRangeCheck.RangeCheck.Contract 10 13 false a' za'
  b3_c_prime_range : LookupRangeCheck.RangeCheck.Contract 10 14 false bc' zbc'
  e1_f_prime_range : LookupRangeCheck.RangeCheck.Contract 10 14 false ef' zef'
  g1_g2_prime_range : LookupRangeCheck.RangeCheck.Contract 10 13 false gg' zgg'
  b1_bool : IsBool b1
  d0_bool : IsBool d0
  g0_bool : IsBool g0
  h1_bool : IsBool h1
  b_decomposition : b - (b0 + b1 * 16 + b2 * 32 + b3 * 64) = 0
  d_decomposition : d - (d0 + d1 * 2 + d2 * 4 + z1_d * 1024) = 0
  e_decomposition : e - (e0 + e1 * 64) = 0
  g_decomposition : g - (g0 + g1 * 2 + z1_g * 1024) = 0
  h_decomposition : h - (h0 + h1 * 32) = 0
  gd_decomposition :
    a + b0 * ((2 ^ 250 : ℕ) : Fp) + b1 * ((2 ^ 254 : ℕ) : Fp) - gd.1 = 0
  a_prime_check : a + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - a' = 0
  b1_b0 : b1 * b0 = 0
  b1_z13_a : b1 * z13_a = 0
  b1_z13_a_prime : b1 * za' 13 = 0
  pkd_decomposition : b3 + c * 16 + d0 * ((2 ^ 254 : ℕ) : Fp) - pkd.1 = 0
  b3_c_prime_check :
    b3 + c * 16 + ((2 ^ 140 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - bc' = 0
  d0_z13_c : d0 * z13_c = 0
  d0_z14_b3_c_prime : d0 * zbc' 14 = 0
  value_check : d2 + z1_d * 256 + e0 * ((2 ^ 58 : ℕ) : Fp) - v = 0
  rho_decomposition : e1 + f * 16 + g0 * ((2 ^ 254 : ℕ) : Fp) - rho = 0
  e1_f_prime_check :
    e1 + f * 16 + ((2 ^ 140 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - ef' = 0
  g0_z13_f : g0 * z13_f = 0
  g0_z14_e1_f_prime : g0 * zef' 14 = 0
  psi_decomposition :
    g1 + z1_g * 512 + h0 * ((2 ^ 249 : ℕ) : Fp) + h1 * ((2 ^ 254 : ℕ) : Fp) - psi = 0
  g1_g2_prime_check :
    g1 + z1_g * 512 + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - gg' = 0
  h1_h0 : h1 * h0 = 0
  h1_z13_g : h1 * z13_g = 0
  h1_z13_g1_g2_prime : h1 * zgg' 13 = 0

end Orchard.Proofs.Gadgets.NoteCommit
