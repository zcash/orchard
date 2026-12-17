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

- `YCanonicity.Gates` and `Gates` are what the gates and the lookups of the regions
  state of the cells that each witnesses (`YCanonicity.Cells` and `Cells`): the gates of
  `commit` (`Halo2.Gadgets.Sinsemilla.Commit.Gates`), the constraints of the range
  checks, and `YCanonicity.Gates`, in the place of their contracts, with the
  polynomials of the gates.

Three theorems are about each of the two, in the namespace of this module:

- `YCanonicity.sound` and `sound`, in `Orchard/Proofs/Sound/Gadgets/NoteCommit.lean`,
  derive each contract from its constraints. `YCanonicity.Gates.constraints` and
  `Gates.constraints`, beside them, derive each `Constraints` from its `Gates`, and
  `YCanonicity.Gates.sound` and `Gates.sound` each contract.
- `YCanonicity.complete` and `complete`, in
  `Orchard/Proofs/Complete/Gadgets/NoteCommit.lean`, say that there are cells that
  satisfy each `Gates`: for every `y`, with its low bit in the returned cell, and for
  every pair of points, 64-bit value, `ρ`, `ψ`, and randomness whose commitment is a
  point, with that point in the output cells. That the commitment is not `⊥` is the
  one exceptional case.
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

/-! ## The gates -/

namespace YCanonicity

/-- The cells that one `y_canonicity` witnesses, besides `y` and the returned `lsb`:
the pieces `k_0`, `k_2`, and `k_3`, the values `j` and `j'` with their running sums,
and the shifted cell and the fixed inverse of each short range check. -/
structure Cells where
  /-- Bits 1 to 9 of `y`. -/
  k0 : Fp
  /-- Bits 250 to 253 of `y`. -/
  k2 : Fp
  /-- Bit 254 of `y`. -/
  k3 : Fp
  /-- `j = lsb + 2 k_0 + 2^10 k_1`. -/
  j : Fp
  /-- `j' = j + 2^130 - t_P`. -/
  j' : Fp
  /-- The running sum of the range check of `j`. -/
  zj : ℕ → Fp
  /-- The running sum of the range check of `j'`. -/
  zj' : ℕ → Fp
  /-- The shifted cell of the short range check of `k_0`. -/
  k0_shifted : Fp
  /-- The fixed cell `2^(-9)` of the short range check of `k_0`. -/
  k0_inv : Fp
  /-- The shifted cell of the short range check of `k_2`. -/
  k2_shifted : Fp
  /-- The fixed cell `2^(-4)` of the short range check of `k_2`. -/
  k2_inv : Fp

/-- What the gates and the lookups of the regions of one `y_canonicity` state of its
cells `w`, with `table` the table of the lookup range check. Where `Constraints` takes
the range checks by their contracts, this has the lookups and the gate of each
(`LookupRangeCheck.ShortRangeCheck.Constraints` and
`LookupRangeCheck.RangeCheck.Constraints`). `Gates.constraints` derives `Constraints`
from it. -/
structure Gates (table : List Fp) (y lsb : Fp) (w : Cells) : Prop where
  k0_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 9 table w.k0 w.k0_shifted w.k0_inv
  k2_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 4 table w.k2 w.k2_shifted w.k2_inv
  j_range : LookupRangeCheck.RangeCheck.Constraints 10 25 true table w.j w.zj
  j_prime_range : LookupRangeCheck.RangeCheck.Constraints 10 13 false table w.j' w.zj'
  lsb_bool : IsBool lsb
  k3_check : IsBool w.k3
  j_check : w.j - (lsb + w.k0 * 2 + w.zj 1 * 1024) = 0
  y_check : y - (w.j + w.k2 * ((2 ^ 250 : ℕ) : Fp) + w.k3 * ((2 ^ 254 : ℕ) : Fp)) = 0
  j_prime_check : w.j + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - w.j' = 0
  k3_k2 : w.k3 * w.k2 = 0
  k3_z13_j : w.k3 * w.zj 13 = 0
  k3_z13_j_prime : w.k3 * w.zj' 13 = 0

end YCanonicity

/-- The cells that one `note_commit` witnesses, besides the cells of its inputs and of
the returned point: the cells of its `commit`, the eight message pieces, the
sub-pieces, the four shifted values with their running sums, the shifted cell and the
fixed inverse of each short range check, and the cells of the two `y_canonicity`. -/
structure Cells where
  /-- The cells of `commit`. -/
  commit : Commit.Cells
  /-- The piece `a`, bits 0 to 249 of `x(g_d)`. -/
  a : Fp
  /-- The piece `b = b_0 ‖ b_1 ‖ b_2 ‖ b_3`. -/
  b : Fp
  /-- The piece `c`, bits 4 to 253 of `x(pk_d)`. -/
  c : Fp
  /-- The piece `d = d_0 ‖ d_1 ‖ d_2 ‖ d_3`. -/
  d : Fp
  /-- The piece `e = e_0 ‖ e_1`. -/
  e : Fp
  /-- The piece `f`, bits 4 to 253 of `ρ`. -/
  f : Fp
  /-- The piece `g = g_0 ‖ g_1 ‖ g_2`. -/
  g : Fp
  /-- The piece `h = h_0 ‖ h_1`, with four bits of padding. -/
  h : Fp
  /-- Bits 250 to 253 of `x(g_d)`. -/
  b0 : Fp
  /-- Bit 254 of `x(g_d)`. -/
  b1 : Fp
  /-- The low bit of `y(g_d)`. -/
  b2 : Fp
  /-- Bits 0 to 3 of `x(pk_d)`. -/
  b3 : Fp
  /-- Bit 254 of `x(pk_d)`. -/
  d0 : Fp
  /-- The low bit of `y(pk_d)`. -/
  d1 : Fp
  /-- Bits 0 to 7 of the value. -/
  d2 : Fp
  /-- Bits 58 to 63 of the value. -/
  e0 : Fp
  /-- Bits 0 to 3 of `ρ`. -/
  e1 : Fp
  /-- Bit 254 of `ρ`. -/
  g0 : Fp
  /-- Bits 0 to 8 of `ψ`. -/
  g1 : Fp
  /-- Bits 249 to 253 of `ψ`. -/
  h0 : Fp
  /-- Bit 254 of `ψ`. -/
  h1 : Fp
  /-- `a' = a + 2^130 - t_P`. -/
  a' : Fp
  /-- `b3_c' = b_3 + 2^4 c + 2^140 - t_P`. -/
  bc' : Fp
  /-- `e1_f' = e_1 + 2^4 f + 2^140 - t_P`. -/
  ef' : Fp
  /-- `g1_g2' = g_1 + 2^9 g_2 + 2^130 - t_P`. -/
  gg' : Fp
  /-- The running sum of the range check of `a'`. -/
  za' : ℕ → Fp
  /-- The running sum of the range check of `b3_c'`. -/
  zbc' : ℕ → Fp
  /-- The running sum of the range check of `e1_f'`. -/
  zef' : ℕ → Fp
  /-- The running sum of the range check of `g1_g2'`. -/
  zgg' : ℕ → Fp
  /-- The shifted cell of the short range check of `b_0`. -/
  b0_shifted : Fp
  /-- The fixed cell `2^(-4)` of the short range check of `b_0`. -/
  b0_inv : Fp
  /-- The shifted cell of the short range check of `b_3`. -/
  b3_shifted : Fp
  /-- The fixed cell `2^(-4)` of the short range check of `b_3`. -/
  b3_inv : Fp
  /-- The shifted cell of the short range check of `d_2`. -/
  d2_shifted : Fp
  /-- The fixed cell `2^(-8)` of the short range check of `d_2`. -/
  d2_inv : Fp
  /-- The shifted cell of the short range check of `e_0`. -/
  e0_shifted : Fp
  /-- The fixed cell `2^(-6)` of the short range check of `e_0`. -/
  e0_inv : Fp
  /-- The shifted cell of the short range check of `e_1`. -/
  e1_shifted : Fp
  /-- The fixed cell `2^(-4)` of the short range check of `e_1`. -/
  e1_inv : Fp
  /-- The shifted cell of the short range check of `g_1`. -/
  g1_shifted : Fp
  /-- The fixed cell `2^(-9)` of the short range check of `g_1`. -/
  g1_inv : Fp
  /-- The shifted cell of the short range check of `h_0`. -/
  h0_shifted : Fp
  /-- The fixed cell `2^(-5)` of the short range check of `h_0`. -/
  h0_inv : Fp
  /-- The cells of `y_canonicity` of `y(g_d)`. -/
  gd_y : YCanonicity.Cells
  /-- The cells of `y_canonicity` of `y(pk_d)`. -/
  pkd_y : YCanonicity.Cells

/-- What the gates and the lookups of the regions of one `note_commit` state of its
cells `w`, with `T` the lookup table, `(xQ, yQ)` the coordinates of `Q`, and `coeff`
and `zt` the fixed cells of the window table of `R`. Where `Constraints` takes
`commit`, the range checks, and `y_canonicity` by their contracts, this has the gates
of `commit` (`Commit.Gates`), the lookups and the gate of each range check
(`LookupRangeCheck.ShortRangeCheck.Constraints` and
`LookupRangeCheck.RangeCheck.Constraints`), and `YCanonicity.Gates`, over the first
column of the table. The cells `z13_a`, `z13_c`, `z1_d`, `z13_f`, `z1_g`, and `z13_g` of
the gates are the cells of the column of running sums of the hash on rows 13, 39, 52,
71, 84, and 96. `Gates.constraints` derives `Constraints` from it. -/
structure Gates (T : List (Fp × Fp × Fp)) (coeff : ℕ → ℕ → Fp) (zt : ℕ → Fp) (xQ yQ : Fp)
    (gd pkd : Fp × Fp) (v rho psi : Fp) (k : ℕ → Fp) (cm : Fp × Fp) (w : Cells) : Prop where
  /-- The gates of the regions of `commit`. -/
  commit :
    Commit.Gates T coeff zt xQ yQ
      [(w.a, 25), (w.b, 1), (w.c, 25), (w.d, 6), (w.e, 1), (w.f, 25), (w.g, 25), (w.h, 1)] k
      cm w.commit
  b0_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 4 (T.map Prod.fst) w.b0 w.b0_shifted
      w.b0_inv
  b3_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 4 (T.map Prod.fst) w.b3 w.b3_shifted
      w.b3_inv
  d2_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 8 (T.map Prod.fst) w.d2 w.d2_shifted
      w.d2_inv
  e0_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 6 (T.map Prod.fst) w.e0 w.e0_shifted
      w.e0_inv
  e1_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 4 (T.map Prod.fst) w.e1 w.e1_shifted
      w.e1_inv
  g1_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 9 (T.map Prod.fst) w.g1 w.g1_shifted
      w.g1_inv
  h0_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 5 (T.map Prod.fst) w.h0 w.h0_shifted
      w.h0_inv
  gd_y : YCanonicity.Gates (T.map Prod.fst) gd.2 w.b2 w.gd_y
  pkd_y : YCanonicity.Gates (T.map Prod.fst) pkd.2 w.d1 w.pkd_y
  a_prime_range :
    LookupRangeCheck.RangeCheck.Constraints 10 13 false (T.map Prod.fst) w.a' w.za'
  b3_c_prime_range :
    LookupRangeCheck.RangeCheck.Constraints 10 14 false (T.map Prod.fst) w.bc' w.zbc'
  e1_f_prime_range :
    LookupRangeCheck.RangeCheck.Constraints 10 14 false (T.map Prod.fst) w.ef' w.zef'
  g1_g2_prime_range :
    LookupRangeCheck.RangeCheck.Constraints 10 13 false (T.map Prod.fst) w.gg' w.zgg'
  b1_bool : IsBool w.b1
  d0_bool : IsBool w.d0
  g0_bool : IsBool w.g0
  h1_bool : IsBool w.h1
  b_decomposition : w.b - (w.b0 + w.b1 * 16 + w.b2 * 32 + w.b3 * 64) = 0
  d_decomposition : w.d - (w.d0 + w.d1 * 2 + w.d2 * 4 + w.commit.z 52 * 1024) = 0
  e_decomposition : w.e - (w.e0 + w.e1 * 64) = 0
  g_decomposition : w.g - (w.g0 + w.g1 * 2 + w.commit.z 84 * 1024) = 0
  h_decomposition : w.h - (w.h0 + w.h1 * 32) = 0
  gd_decomposition :
    w.a + w.b0 * ((2 ^ 250 : ℕ) : Fp) + w.b1 * ((2 ^ 254 : ℕ) : Fp) - gd.1 = 0
  a_prime_check : w.a + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - w.a' = 0
  b1_b0 : w.b1 * w.b0 = 0
  b1_z13_a : w.b1 * w.commit.z 13 = 0
  b1_z13_a_prime : w.b1 * w.za' 13 = 0
  pkd_decomposition : w.b3 + w.c * 16 + w.d0 * ((2 ^ 254 : ℕ) : Fp) - pkd.1 = 0
  b3_c_prime_check :
    w.b3 + w.c * 16 + ((2 ^ 140 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - w.bc' = 0
  d0_z13_c : w.d0 * w.commit.z 39 = 0
  d0_z14_b3_c_prime : w.d0 * w.zbc' 14 = 0
  value_check : w.d2 + w.commit.z 52 * 256 + w.e0 * ((2 ^ 58 : ℕ) : Fp) - v = 0
  rho_decomposition : w.e1 + w.f * 16 + w.g0 * ((2 ^ 254 : ℕ) : Fp) - rho = 0
  e1_f_prime_check :
    w.e1 + w.f * 16 + ((2 ^ 140 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - w.ef' = 0
  g0_z13_f : w.g0 * w.commit.z 71 = 0
  g0_z14_e1_f_prime : w.g0 * w.zef' 14 = 0
  psi_decomposition :
    w.g1 + w.commit.z 84 * 512 + w.h0 * ((2 ^ 249 : ℕ) : Fp) + w.h1 * ((2 ^ 254 : ℕ) : Fp) -
      psi = 0
  g1_g2_prime_check :
    w.g1 + w.commit.z 84 * 512 + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - w.gg' = 0
  h1_h0 : w.h1 * w.h0 = 0
  h1_z13_g : w.h1 * w.commit.z 96 = 0
  h1_z13_g1_g2_prime : w.h1 * w.zgg' 13 = 0

end Orchard.Proofs.Gadgets.NoteCommit
