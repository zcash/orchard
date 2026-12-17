module

public import Orchard.Proofs.Gadgets.NoteCommit
public import Orchard.Proofs.Complete.Gadgets.Sinsemilla

/-!
# The honest cells of the NoteCommit gadget satisfy its gates

`YCanonicity.complete` says that for every `y` there are cells of the regions of
`y_canonicity` that satisfy `YCanonicity.Gates` of
`Orchard/Proofs/Gadgets/NoteCommit.lean`, with the low bit of `y` in the returned cell.
`complete` says that for every pair of cells of two points, every 64-bit value, every
`ρ` and `ψ`, and every randomness whose `NoteCommit` is a point there are cells of the
regions of `note_commit` that satisfy `Gates`, with that point in the output cells.
`complete_of_ne_none` states the same for the generators of the specification, with
the hypothesis in the form that `NoExceptionalCase.oldNoteCommit` and
`NoExceptionalCase.newNoteCommit` give it.

The cells are those that `note_commit` assigns (`src/circuit/note_commit.rs`):

- `YCanonicity.k0Nat` to `YCanonicity.jNat` are the pieces of `y`, as natural numbers,
  `YCanonicity.jPrime` is the shifted value of its canonicity check, and
  `YCanonicity.assignment` is the cells of `y_canonicity`;
- `pieceA` to `pieceH` are the message pieces and the sub-pieces, as natural numbers:
  ranges of the bits of the canonical encodings of `x(g_d)`, `x(pk_d)`, the value, `ρ`,
  and `ψ`, and the low bits of the two `y`-coordinates;
- `aPrime`, `b3cPrime`, `e1fPrime`, and `g1g2Prime` are the four shifted values of the
  canonicity checks;
- `assignment` is the cells of the gadget, from the cells of its `commit`;
- `assignment_gates` says that they satisfy the gates, for cells of `commit` that
  satisfy its gates.

The canonicity checks hold for every field element: each encoding is the canonical one,
so when its top bit is set the bits below it hold a number less than `t_P`. Nothing
here depends on a transcription of a circuit.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.NoteCommit
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Halo2.Gadgets.Sinsemilla.HashToPoint
open Orchard.Proofs.Gadgets.Sinsemilla
open Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem (tp)

/-! ## The low bit of a `y`-coordinate -/

namespace YCanonicity

/-- The piece `k_0`: bits 1 to 9 of `y`. -/
def k0Nat (y : Fp) : ℕ := y.val / 2 % 2 ^ 9

/-- The piece `k_2`: bits 250 to 253 of `y`. -/
def k2Nat (y : Fp) : ℕ := y.val / 2 ^ 250 % 2 ^ 4

/-- The piece `k_3`: bit 254 of `y`. -/
def k3Nat (y : Fp) : ℕ := y.val / 2 ^ 254

/-- `j = lsb + 2 k_0 + 2^10 k_1`: bits 0 to 249 of `y`. -/
def jNat (y : Fp) : ℕ := y.val % 2 ^ 250

/-- `j' = j + 2^130 - t_P`. -/
def jPrime (y : Fp) : Fp :=
  (jNat y : Fp) + ((2 ^ (10 * 13) : ℕ) : Fp) + ((2 ^ 254 : ℕ) : Fp)

/-- The cells that `y_canonicity` assigns for `y`. -/
def assignment (y : Fp) : Cells where
  k0 := (k0Nat y : Fp)
  k2 := (k2Nat y : Fp)
  k3 := (k3Nat y : Fp)
  j := (jNat y : Fp)
  j' := jPrime y
  zj := RunningSum.sums 10 (jNat y : Fp)
  zj' := RunningSum.sums 10 (jPrime y)
  k0_shifted := (k0Nat y : Fp) * ((2 ^ (10 - 9) : ℕ) : Fp)
  k0_inv := (((2 ^ 9 : ℕ) : Fp))⁻¹
  k2_shifted := (k2Nat y : Fp) * ((2 ^ (10 - 4) : ℕ) : Fp)
  k2_inv := (((2 ^ 4 : ℕ) : Fp))⁻¹

/-- The top bit of `y` is a bit. -/
theorem k3Nat_le (y : Fp) : k3Nat y ≤ 1 := by
  have h := val_lt_literal y
  unfold k3Nat
  omega

/-- When the top bit of `y` is set, the bits below it hold a number less than `t_P`:
`k_2` is zero and `j` is less than `t_P`. -/
theorem canonical {y : Fp} (h : k3Nat y = 1) : k2Nat y = 0 ∧ jNat y < tp := by
  have hlt := val_lt_literal y
  unfold k3Nat at h
  unfold k2Nat jNat tp
  omega

/-- The cells that `y_canonicity` assigns for `y` satisfy its gates, with the low bit
of `y` in the returned cell, when the table of the lookup range check holds every
10-bit word. -/
theorem assignment_gates {table : List Fp} (ht : FullRangeTable 10 table) (y : Fp) :
    Gates table y ((y.val % 2 : ℕ) : Fp) (assignment y) := by
  have hk3 := k3Nat_le y
  have hj : jNat y < 2 ^ 250 := by unfold jNat; omega
  have htp := tp_lt
  have z1 : RunningSum.sums 10 (jNat y : Fp) 1 = ((jNat y / 2 ^ 10 : ℕ) : Fp) := by
    unfold RunningSum.sums
    rw [val_natCast_of_lt (by omega), pow_one]
  have ej : ((y.val % 2 + k0Nat y * 2 + jNat y / 2 ^ 10 * 1024 : ℕ) : Fp) = (jNat y : Fp) := by
    congr 1
    unfold k0Nat jNat
    omega
  have ey : ((jNat y + k2Nat y * 2 ^ 250 + k3Nat y * 2 ^ 254 : ℕ) : Fp) = y := by
    rw [show jNat y + k2Nat y * 2 ^ 250 + k3Nat y * 2 ^ 254 = y.val by
      unfold jNat k2Nat k3Nat; omega, ZMod.natCast_zmod_val]
  exact
    { k0_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      k2_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      j_range := LookupRangeCheck.RangeCheck.complete ht fun _ => Below.natCast hj
      j_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      lsb_bool := isBool_natCast (by omega)
      k3_check := isBool_natCast hk3
      j_check := by
        show (jNat y : Fp) - (((y.val % 2 : ℕ) : Fp) + (k0Nat y : Fp) * 2 +
          RunningSum.sums 10 (jNat y : Fp) 1 * 1024) = 0
        rw [z1]
        push_cast at ej ⊢
        linear_combination -ej
      y_check := by
        show y - ((jNat y : Fp) + (k2Nat y : Fp) * ((2 ^ 250 : ℕ) : Fp) +
          (k3Nat y : Fp) * ((2 ^ 254 : ℕ) : Fp)) = 0
        push_cast at ey ⊢
        linear_combination -ey
      j_prime_check := by
        show (jNat y : Fp) + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) - jPrime y = 0
        unfold jPrime
        ring
      k3_k2 :=
        top_mul_eq_zero hk3 fun h => by
          show (k2Nat y : Fp) = 0
          rw [(canonical h).1, Nat.cast_zero]
      k3_z13_j :=
        top_mul_eq_zero hk3 fun h => by
          have hlt := (canonical h).2
          exact RunningSum.sums_eq_zero (Below.natCast (show jNat y < 2 ^ 130 by omega))
      k3_z13_j_prime :=
        top_mul_eq_zero hk3 fun h => sums_prime_eq_zero (canonical h).2 (by omega) rfl }

/-- For every `y` there are cells of the regions of `y_canonicity` that satisfy their
gates, with the low bit of the natural number of `y` in the returned cell, when the
table of the lookup range check holds every 10-bit word. There is no exceptional case:
the checks hold of the canonical encoding of every field element, including those of
`2^254` and above. The cells are `assignment`. -/
theorem complete {table : List Fp} (ht : FullRangeTable 10 table) (y : Fp) :
    ∃ w : Cells, Gates table y ((y.val % 2 : ℕ) : Fp) w :=
  ⟨assignment y, assignment_gates ht y⟩

end YCanonicity

/-! ## The honest cells -/

/-- The piece `a`: bits 0 to 249 of `x(g_d)`. -/
def pieceA (x : Fp) : ℕ := x.val % 2 ^ 250

/-- The sub-piece `b_0`: bits 250 to 253 of `x(g_d)`. -/
def pieceB0 (x : Fp) : ℕ := x.val / 2 ^ 250 % 2 ^ 4

/-- The sub-piece `b_1`: bit 254 of `x(g_d)`. -/
def pieceB1 (x : Fp) : ℕ := x.val / 2 ^ 254

/-- The sub-piece `b_2`: the low bit of `y(g_d)`. -/
def pieceB2 (y : Fp) : ℕ := y.val % 2

/-- The sub-piece `b_3`: bits 0 to 3 of `x(pk_d)`. -/
def pieceB3 (x : Fp) : ℕ := x.val % 2 ^ 4

/-- The piece `c`: bits 4 to 253 of `x(pk_d)`. -/
def pieceC (x : Fp) : ℕ := x.val / 2 ^ 4 % 2 ^ 250

/-- The sub-piece `d_0`: bit 254 of `x(pk_d)`. -/
def pieceD0 (x : Fp) : ℕ := x.val / 2 ^ 254

/-- The sub-piece `d_1`: the low bit of `y(pk_d)`. -/
def pieceD1 (y : Fp) : ℕ := y.val % 2

/-- The sub-piece `d_2`: bits 0 to 7 of the value. -/
def pieceD2 (v : Fp) : ℕ := v.val % 2 ^ 8

/-- The sub-piece `d_3`: bits 8 to 57 of the value. -/
def pieceD3 (v : Fp) : ℕ := v.val / 2 ^ 8 % 2 ^ 50

/-- The sub-piece `e_0`: bits 58 to 63 of the value. -/
def pieceE0 (v : Fp) : ℕ := v.val / 2 ^ 58 % 2 ^ 6

/-- The sub-piece `e_1`: bits 0 to 3 of `ρ`. -/
def pieceE1 (rho : Fp) : ℕ := rho.val % 2 ^ 4

/-- The piece `f`: bits 4 to 253 of `ρ`. -/
def pieceF (rho : Fp) : ℕ := rho.val / 2 ^ 4 % 2 ^ 250

/-- The sub-piece `g_0`: bit 254 of `ρ`. -/
def pieceG0 (rho : Fp) : ℕ := rho.val / 2 ^ 254

/-- The sub-piece `g_1`: bits 0 to 8 of `ψ`. -/
def pieceG1 (psi : Fp) : ℕ := psi.val % 2 ^ 9

/-- The sub-piece `g_2`: bits 9 to 248 of `ψ`. -/
def pieceG2 (psi : Fp) : ℕ := psi.val / 2 ^ 9 % 2 ^ 240

/-- The sub-piece `h_0`: bits 249 to 253 of `ψ`. -/
def pieceH0 (psi : Fp) : ℕ := psi.val / 2 ^ 249 % 2 ^ 5

/-- The sub-piece `h_1`: bit 254 of `ψ`. -/
def pieceH1 (psi : Fp) : ℕ := psi.val / 2 ^ 254

/-- The piece `b = b_0 ‖ b_1 ‖ b_2 ‖ b_3`. -/
def pieceB (gd pkd : Fp × Fp) : ℕ :=
  pieceB0 gd.1 + pieceB1 gd.1 * 16 + pieceB2 gd.2 * 32 + pieceB3 pkd.1 * 64

/-- The piece `d = d_0 ‖ d_1 ‖ d_2 ‖ d_3`. -/
def pieceD (pkd : Fp × Fp) (v : Fp) : ℕ :=
  pieceD0 pkd.1 + pieceD1 pkd.2 * 2 + pieceD2 v * 4 + pieceD3 v * 1024

/-- The piece `e = e_0 ‖ e_1`. -/
def pieceE (v rho : Fp) : ℕ := pieceE0 v + pieceE1 rho * 64

/-- The piece `g = g_0 ‖ g_1 ‖ g_2`. -/
def pieceG (rho psi : Fp) : ℕ := pieceG0 rho + pieceG1 psi * 2 + pieceG2 psi * 1024

/-- The piece `h = h_0 ‖ h_1`, with four bits of padding. -/
def pieceH (psi : Fp) : ℕ := pieceH0 psi + pieceH1 psi * 32

/-- `a' = a + 2^130 - t_P`. -/
def aPrime (x : Fp) : Fp :=
  (pieceA x : Fp) + ((2 ^ (10 * 13) : ℕ) : Fp) + ((2 ^ 254 : ℕ) : Fp)

/-- `b3_c' = b_3 + 2^4 c + 2^140 - t_P`. -/
def b3cPrime (x : Fp) : Fp :=
  ((pieceB3 x + pieceC x * 16 : ℕ) : Fp) + ((2 ^ (10 * 14) : ℕ) : Fp) + ((2 ^ 254 : ℕ) : Fp)

/-- `e1_f' = e_1 + 2^4 f + 2^140 - t_P`. -/
def e1fPrime (rho : Fp) : Fp :=
  ((pieceE1 rho + pieceF rho * 16 : ℕ) : Fp) + ((2 ^ (10 * 14) : ℕ) : Fp) +
    ((2 ^ 254 : ℕ) : Fp)

/-- `g1_g2' = g_1 + 2^9 g_2 + 2^130 - t_P`. -/
def g1g2Prime (psi : Fp) : Fp :=
  ((pieceG1 psi + pieceG2 psi * 512 : ℕ) : Fp) + ((2 ^ (10 * 13) : ℕ) : Fp) +
    ((2 ^ 254 : ℕ) : Fp)

/-- The integers of the eight message pieces of `note_commit`. -/
def pieceNats (gd pkd : Fp × Fp) (v rho psi : Fp) : List ℕ :=
  [pieceA gd.1, pieceB gd pkd, pieceC pkd.1, pieceD pkd v, pieceE v rho, pieceF rho,
    pieceG rho psi, pieceH psi]

/-- The message pieces of `note_commit`, as the cells that `commit` takes with their
numbers of words. -/
def pieces (gd pkd : Fp × Fp) (v rho psi : Fp) : List (Fp × ℕ) :=
  [((pieceA gd.1 : Fp), 25), ((pieceB gd pkd : Fp), 1), ((pieceC pkd.1 : Fp), 25),
    ((pieceD pkd v : Fp), 6), ((pieceE v rho : Fp), 1), ((pieceF rho : Fp), 25),
    ((pieceG rho psi : Fp), 25), ((pieceH psi : Fp), 1)]

/-- The cells that `note_commit` assigns for the cells `gd` and `pkd` of two points,
the value `v`, `rho`, and `psi`, with `commit` the cells of its `commit`. -/
def assignment (gd pkd : Fp × Fp) (v rho psi : Fp) (commit : Commit.Cells) : Cells where
  commit := commit
  a := (pieceA gd.1 : Fp)
  b := (pieceB gd pkd : Fp)
  c := (pieceC pkd.1 : Fp)
  d := (pieceD pkd v : Fp)
  e := (pieceE v rho : Fp)
  f := (pieceF rho : Fp)
  g := (pieceG rho psi : Fp)
  h := (pieceH psi : Fp)
  b0 := (pieceB0 gd.1 : Fp)
  b1 := (pieceB1 gd.1 : Fp)
  b2 := (pieceB2 gd.2 : Fp)
  b3 := (pieceB3 pkd.1 : Fp)
  d0 := (pieceD0 pkd.1 : Fp)
  d1 := (pieceD1 pkd.2 : Fp)
  d2 := (pieceD2 v : Fp)
  e0 := (pieceE0 v : Fp)
  e1 := (pieceE1 rho : Fp)
  g0 := (pieceG0 rho : Fp)
  g1 := (pieceG1 psi : Fp)
  h0 := (pieceH0 psi : Fp)
  h1 := (pieceH1 psi : Fp)
  a' := aPrime gd.1
  bc' := b3cPrime pkd.1
  ef' := e1fPrime rho
  gg' := g1g2Prime psi
  za' := RunningSum.sums 10 (aPrime gd.1)
  zbc' := RunningSum.sums 10 (b3cPrime pkd.1)
  zef' := RunningSum.sums 10 (e1fPrime rho)
  zgg' := RunningSum.sums 10 (g1g2Prime psi)
  b0_shifted := (pieceB0 gd.1 : Fp) * ((2 ^ (10 - 4) : ℕ) : Fp)
  b0_inv := (((2 ^ 4 : ℕ) : Fp))⁻¹
  b3_shifted := (pieceB3 pkd.1 : Fp) * ((2 ^ (10 - 4) : ℕ) : Fp)
  b3_inv := (((2 ^ 4 : ℕ) : Fp))⁻¹
  d2_shifted := (pieceD2 v : Fp) * ((2 ^ (10 - 8) : ℕ) : Fp)
  d2_inv := (((2 ^ 8 : ℕ) : Fp))⁻¹
  e0_shifted := (pieceE0 v : Fp) * ((2 ^ (10 - 6) : ℕ) : Fp)
  e0_inv := (((2 ^ 6 : ℕ) : Fp))⁻¹
  e1_shifted := (pieceE1 rho : Fp) * ((2 ^ (10 - 4) : ℕ) : Fp)
  e1_inv := (((2 ^ 4 : ℕ) : Fp))⁻¹
  g1_shifted := (pieceG1 psi : Fp) * ((2 ^ (10 - 9) : ℕ) : Fp)
  g1_inv := (((2 ^ 9 : ℕ) : Fp))⁻¹
  h0_shifted := (pieceH0 psi : Fp) * ((2 ^ (10 - 5) : ℕ) : Fp)
  h0_inv := (((2 ^ 5 : ℕ) : Fp))⁻¹
  gd_y := YCanonicity.assignment gd.2
  pkd_y := YCanonicity.assignment pkd.2

/-! ## The pieces and the encodings -/

/-- The pieces of `x(g_d)` are its canonical encoding. -/
theorem val_gd (x : Fp) : x.val = pieceA x + 2 ^ 250 * pieceB0 x + 2 ^ 254 * pieceB1 x := by
  unfold pieceA pieceB0 pieceB1
  omega

/-- The pieces of `x(pk_d)` are its canonical encoding. -/
theorem val_pkd (x : Fp) : x.val = pieceB3 x + 16 * pieceC x + 2 ^ 254 * pieceD0 x := by
  unfold pieceB3 pieceC pieceD0
  omega

/-- The pieces of a 64-bit value are the value. -/
theorem val_value {v : Fp} (hv : v.val < 2 ^ 64) :
    v.val = pieceD2 v + 2 ^ 8 * pieceD3 v + 2 ^ 58 * pieceE0 v := by
  unfold pieceD2 pieceD3 pieceE0
  omega

/-- The pieces of `ρ` are its canonical encoding. -/
theorem val_rho (rho : Fp) :
    rho.val = pieceE1 rho + 16 * pieceF rho + 2 ^ 254 * pieceG0 rho := by
  unfold pieceE1 pieceF pieceG0
  omega

/-- The pieces of `ψ` are its canonical encoding. -/
theorem val_psi (psi : Fp) :
    psi.val =
      pieceG1 psi + 2 ^ 9 * pieceG2 psi + 2 ^ 249 * pieceH0 psi + 2 ^ 254 * pieceH1 psi := by
  unfold pieceG1 pieceG2 pieceH0 pieceH1
  omega

/-- The top bit of `x(g_d)` is a bit. -/
theorem pieceB1_le (x : Fp) : pieceB1 x ≤ 1 := by
  have h := val_lt_literal x
  unfold pieceB1
  omega

/-- The top bit of `x(pk_d)` is a bit. -/
theorem pieceD0_le (x : Fp) : pieceD0 x ≤ 1 := by
  have h := val_lt_literal x
  unfold pieceD0
  omega

/-- The top bit of `ρ` is a bit. -/
theorem pieceG0_le (rho : Fp) : pieceG0 rho ≤ 1 := by
  have h := val_lt_literal rho
  unfold pieceG0
  omega

/-- The top bit of `ψ` is a bit. -/
theorem pieceH1_le (psi : Fp) : pieceH1 psi ≤ 1 := by
  have h := val_lt_literal psi
  unfold pieceH1
  omega

/-- When the top bit of `x(g_d)` is set, the bits below it hold a number less than
`t_P`: `b_0` is zero and `a` is less than `t_P`. -/
theorem canonical_gd {x : Fp} (h : pieceB1 x = 1) : pieceB0 x = 0 ∧ pieceA x < tp := by
  have hlt := val_lt_literal x
  unfold pieceB1 at h
  unfold pieceB0 pieceA tp
  omega

/-- When the top bit of `x(pk_d)` is set, the bits below it hold a number less than
`t_P`. -/
theorem canonical_pkd {x : Fp} (h : pieceD0 x = 1) : pieceB3 x + pieceC x * 16 < tp := by
  have hlt := val_lt_literal x
  unfold pieceD0 at h
  unfold pieceB3 pieceC tp
  omega

/-- When the top bit of `ρ` is set, the bits below it hold a number less than `t_P`. -/
theorem canonical_rho {rho : Fp} (h : pieceG0 rho = 1) :
    pieceE1 rho + pieceF rho * 16 < tp := by
  have hlt := val_lt_literal rho
  unfold pieceG0 at h
  unfold pieceE1 pieceF tp
  omega

/-- When the top bit of `ψ` is set, the bits below it hold a number less than `t_P`:
`h_0` is zero and `g_1 + 2^9 g_2` is less than `t_P`. -/
theorem canonical_psi {psi : Fp} (h : pieceH1 psi = 1) :
    pieceH0 psi = 0 ∧ pieceG1 psi + pieceG2 psi * 512 < tp := by
  have hlt := val_lt_literal psi
  unfold pieceH1 at h
  unfold pieceH0 pieceG1 pieceG2 tp
  omega

/-- The message pieces hold integers of their numbers of words. -/
theorem pieces_forall₂ (gd pkd : Fp × Fp) (v rho psi : Fp) :
    List.Forall₂ (fun (N : ℕ) (p : Fp × ℕ) => N < 2 ^ (10 * p.2) ∧ (N : Fp) = p.1)
      (pieceNats gd pkd v rho psi) (pieces gd pkd v rho psi) := by
  have hb1 := pieceB1_le gd.1
  have hd0 := pieceD0_le pkd.1
  have hg0 := pieceG0_le rho
  have hh1 := pieceH1_le psi
  refine .cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩
    (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ (.cons ⟨?_, rfl⟩ .nil)))))))
  · show pieceA gd.1 < 2 ^ 250
    unfold pieceA
    omega
  · show pieceB gd pkd < 2 ^ 10
    unfold pieceB pieceB0 pieceB2 pieceB3
    omega
  · show pieceC pkd.1 < 2 ^ 250
    unfold pieceC
    omega
  · show pieceD pkd v < 2 ^ 60
    unfold pieceD pieceD1 pieceD2 pieceD3
    omega
  · show pieceE v rho < 2 ^ 10
    unfold pieceE pieceE0 pieceE1
    omega
  · show pieceF rho < 2 ^ 250
    unfold pieceF
    omega
  · show pieceG rho psi < 2 ^ 250
    unfold pieceG pieceG1 pieceG2
    omega
  · show pieceH psi < 2 ^ 10
    unfold pieceH pieceH0
    omega

set_option exponentiation.threshold 1100 in
/-- `SinsemillaCommit` of the message of the specification is that of the bits of the
message pieces: the two bit strings have the same words. -/
theorem commit_pieces {S : ℕ → Point} {Q R : Point} {n : ℕ} (gd pkd : Fp × Fp)
    {v : Fp} (rho psi : Fp) (hv : v.val < 2 ^ 64) :
    commit S Q R n
        (i2lebsp 255 gd.1.val ++ [gd.2.val.testBit 0] ++
          (i2lebsp 255 pkd.1.val ++ [pkd.2.val.testBit 0]) ++ i2lebsp 64 v.val ++
          i2lebsp 255 rho.val ++ i2lebsp 255 psi.val) =
      commit S Q R n (message (pieceNats gd pkd v rho psi) (pieces gd pkd v rho psi)) := by
  have hb1 := pieceB1_le gd.1
  have hd0 := pieceD0_le pkd.1
  have hg0 := pieceG0_le rho
  have hh1 := pieceH1_le psi
  have hA : pieceA gd.1 < 2 ^ 250 := by unfold pieceA; omega
  have hB0 : pieceB0 gd.1 < 2 ^ 4 := by unfold pieceB0; omega
  have hB2 : pieceB2 gd.2 < 2 := by unfold pieceB2; omega
  have hB3 : pieceB3 pkd.1 < 2 ^ 4 := by unfold pieceB3; omega
  have hC : pieceC pkd.1 < 2 ^ 250 := by unfold pieceC; omega
  have hD1 : pieceD1 pkd.2 < 2 := by unfold pieceD1; omega
  have hD2 : pieceD2 v < 2 ^ 8 := by unfold pieceD2; omega
  have hD3 : pieceD3 v < 2 ^ 50 := by unfold pieceD3; omega
  have hE0 : pieceE0 v < 2 ^ 6 := by unfold pieceE0; omega
  have hE1 : pieceE1 rho < 2 ^ 4 := by unfold pieceE1; omega
  have hF : pieceF rho < 2 ^ 250 := by unfold pieceF; omega
  have hG1 : pieceG1 psi < 2 ^ 9 := by unfold pieceG1; omega
  have hG2 : pieceG2 psi < 2 ^ 240 := by unfold pieceG2; omega
  have hH0 : pieceH0 psi < 2 ^ 5 := by unfold pieceH0; omega
  have hB : pieceB gd pkd < 2 ^ 10 := by unfold pieceB; omega
  have hD : pieceD pkd v < 2 ^ 60 := by unfold pieceD; omega
  have hE : pieceE v rho < 2 ^ 10 := by unfold pieceE; omega
  have hG : pieceG rho psi < 2 ^ 250 := by unfold pieceG; omega
  obtain ⟨W, eW⟩ : ∃ W : ℕ, pieceA gd.1 + 2 ^ 250 * (pieceB gd pkd + 2 ^ 10 *
      (pieceC pkd.1 + 2 ^ 250 * (pieceD pkd v + 2 ^ 60 * (pieceE v rho + 2 ^ 10 *
        (pieceF rho + 2 ^ 250 * (pieceG rho psi + 2 ^ 250 * pieceH psi)))))) = W := ⟨_, rfl⟩
  obtain ⟨hWlt, hval⟩ := message_value (W := W) hA hB0 hb1 hB2 hB3 hC hd0 hD1 hD2 hD3 hE0
    hE1 hF hg0 hG1 hG2 hH0 hh1
    (by rw [← eW]; unfold pieceB pieceD pieceE pieceG pieceH; ring)
    (val_gd gd.1) (val_pkd pkd.1) (val_value hv) (val_rho rho) (val_psi psi)
  have hbits : i2lebsp 255 gd.1.val ++ [gd.2.val.testBit 0] ++
        (i2lebsp 255 pkd.1.val ++ [pkd.2.val.testBit 0]) ++ i2lebsp 64 v.val ++
        i2lebsp 255 rho.val ++ i2lebsp 255 psi.val = i2lebsp 1086 W := by
    rw [← hval]
    exact message_bits (lt_trans (ZMod.val_lt gd.1) p_lt_two_pow_255)
      (lt_trans (ZMod.val_lt pkd.1) p_lt_two_pow_255) hv
      (lt_trans (ZMod.val_lt rho) p_lt_two_pow_255)
  have hpieces : message (pieceNats gd pkd v rho psi) (pieces gd pkd v rho psi) =
      i2lebsp (10 * 109) W := by
    show i2lebsp 250 (pieceA gd.1) ++ (i2lebsp 10 (pieceB gd pkd) ++
      (i2lebsp 250 (pieceC pkd.1) ++ (i2lebsp 60 (pieceD pkd v) ++
        (i2lebsp 10 (pieceE v rho) ++ (i2lebsp 250 (pieceF rho) ++
          (i2lebsp 250 (pieceG rho psi) ++ (i2lebsp 10 (pieceH psi) ++ []))))))) = _
    rw [List.append_nil, i2lebsp_append_of_lt 250 10 _ hG, i2lebsp_append_of_lt 250 _ _ hF,
      i2lebsp_append_of_lt 10 _ _ hE, i2lebsp_append_of_lt 60 _ _ hD,
      i2lebsp_append_of_lt 250 _ _ hC, i2lebsp_append_of_lt 10 _ _ hB,
      i2lebsp_append_of_lt 250 _ _ hA, eW]
  rw [hbits, commit_congr_chunks (chunks_i2lebsp_pad hWlt), ← hpieces]

/-! ## The gates -/

/-- The cells that `note_commit` assigns satisfy its gates, for a 64-bit value, when the
cells of its `commit` satisfy the gates of `commit` for the message pieces, with running
sums that are those of the integers of the pieces, and the lookup table holds every
10-bit word. -/
theorem assignment_gates {T : List (Fp × Fp × Fp)} {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp}
    {xQ yQ : Fp} {gd pkd : Fp × Fp} {v rho psi : Fp} {k : ℕ → Fp} {cm : Fp × Fp}
    {commit : Commit.Cells} (ht : FullRangeTable 10 (T.map Prod.fst)) (hv : v.val < 2 ^ 64)
    (g : Commit.Gates T coeff zt xQ yQ (pieces gd pkd v rho psi) k cm commit)
    (hz : sumCells commit.z 0 (pieces gd pkd v rho psi) =
      runningSums (pieceNats gd pkd v rho psi) (pieces gd pkd v rho psi)) :
    Gates T coeff zt xQ yQ gd pkd v rho psi k cm (assignment gd pkd v rho psi commit) := by
  have hb1 := pieceB1_le gd.1
  have hd0 := pieceD0_le pkd.1
  have hg0 := pieceG0_le rho
  have hh1 := pieceH1_le psi
  have htp := tp_lt
  have egd : ((pieceA gd.1 + 2 ^ 250 * pieceB0 gd.1 + 2 ^ 254 * pieceB1 gd.1 : ℕ) : Fp) =
      gd.1 := by
    rw [← val_gd, ZMod.natCast_zmod_val]
  have epkd : ((pieceB3 pkd.1 + 16 * pieceC pkd.1 + 2 ^ 254 * pieceD0 pkd.1 : ℕ) : Fp) =
      pkd.1 := by
    rw [← val_pkd, ZMod.natCast_zmod_val]
  have ev : ((pieceD2 v + 2 ^ 8 * pieceD3 v + 2 ^ 58 * pieceE0 v : ℕ) : Fp) = v := by
    rw [← val_value hv, ZMod.natCast_zmod_val]
  have erho : ((pieceE1 rho + 16 * pieceF rho + 2 ^ 254 * pieceG0 rho : ℕ) : Fp) = rho := by
    rw [← val_rho, ZMod.natCast_zmod_val]
  have epsi : ((pieceG1 psi + 2 ^ 9 * pieceG2 psi + 2 ^ 249 * pieceH0 psi +
      2 ^ 254 * pieceH1 psi : ℕ) : Fp) = psi := by
    rw [← val_psi, ZMod.natCast_zmod_val]
  simp only [pieces, pieceNats, sumCells, runningSums, List.zipWith_cons_cons,
    List.zipWith_nil_right, List.cons.injEq, and_true] at hz
  obtain ⟨ha, -, hc, hd, -, hf, hg, -⟩ := hz
  have z13a : commit.z 13 = ((pieceA gd.1 / 2 ^ (10 * 13) : ℕ) : Fp) :=
    sumCells_cell ha (i := 13) (by norm_num)
  have z13c : commit.z 39 = ((pieceC pkd.1 / 2 ^ (10 * 13) : ℕ) : Fp) :=
    sumCells_cell hc (i := 13) (by norm_num)
  have z1d : commit.z 52 = (pieceD3 v : Fp) := by
    have h : commit.z 52 = ((pieceD pkd v / 2 ^ 10 : ℕ) : Fp) :=
      sumCells_cell hd (i := 1) (by norm_num)
    rw [h]
    congr 1
    unfold pieceD pieceD1 pieceD2
    omega
  have z13f : commit.z 71 = ((pieceF rho / 2 ^ (10 * 13) : ℕ) : Fp) :=
    sumCells_cell hf (i := 13) (by norm_num)
  have z1g : commit.z 84 = (pieceG2 psi : Fp) := by
    have h : commit.z 84 = ((pieceG rho psi / 2 ^ 10 : ℕ) : Fp) :=
      sumCells_cell hg (i := 1) (by norm_num)
    rw [h]
    congr 1
    unfold pieceG pieceG1
    omega
  have z13g : commit.z 96 = ((pieceG rho psi / 2 ^ (10 * 13) : ℕ) : Fp) :=
    sumCells_cell hg (i := 13) (by norm_num)
  exact
    { commit := g
      b0_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      b3_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      d2_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      e0_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      e1_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      g1_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      h0_range :=
        LookupRangeCheck.ShortRangeCheck.complete ht (by norm_num)
          (Below.natCast (Nat.mod_lt _ (by norm_num)))
      gd_y := YCanonicity.assignment_gates ht gd.2
      pkd_y := YCanonicity.assignment_gates ht pkd.2
      a_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      b3_c_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      e1_f_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      g1_g2_prime_range := LookupRangeCheck.RangeCheck.complete ht (by simp)
      b1_bool := isBool_natCast hb1
      d0_bool := isBool_natCast hd0
      g0_bool := isBool_natCast hg0
      h1_bool := isBool_natCast hh1
      b_decomposition := by
        show (pieceB gd pkd : Fp) - ((pieceB0 gd.1 : Fp) + (pieceB1 gd.1 : Fp) * 16 +
          (pieceB2 gd.2 : Fp) * 32 + (pieceB3 pkd.1 : Fp) * 64) = 0
        unfold pieceB
        push_cast
        ring
      d_decomposition := by
        show (pieceD pkd v : Fp) - ((pieceD0 pkd.1 : Fp) + (pieceD1 pkd.2 : Fp) * 2 +
          (pieceD2 v : Fp) * 4 + commit.z 52 * 1024) = 0
        rw [z1d]
        unfold pieceD
        push_cast
        ring
      e_decomposition := by
        show (pieceE v rho : Fp) - ((pieceE0 v : Fp) + (pieceE1 rho : Fp) * 64) = 0
        unfold pieceE
        push_cast
        ring
      g_decomposition := by
        show (pieceG rho psi : Fp) - ((pieceG0 rho : Fp) + (pieceG1 psi : Fp) * 2 +
          commit.z 84 * 1024) = 0
        rw [z1g]
        unfold pieceG
        push_cast
        ring
      h_decomposition := by
        show (pieceH psi : Fp) - ((pieceH0 psi : Fp) + (pieceH1 psi : Fp) * 32) = 0
        unfold pieceH
        push_cast
        ring
      gd_decomposition := by
        show (pieceA gd.1 : Fp) + (pieceB0 gd.1 : Fp) * ((2 ^ 250 : ℕ) : Fp) +
          (pieceB1 gd.1 : Fp) * ((2 ^ 254 : ℕ) : Fp) - gd.1 = 0
        push_cast at egd ⊢
        linear_combination egd
      a_prime_check := by
        show (pieceA gd.1 : Fp) + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) -
          aPrime gd.1 = 0
        unfold aPrime
        ring
      b1_b0 :=
        top_mul_eq_zero hb1 fun h => by
          show (pieceB0 gd.1 : Fp) = 0
          rw [(canonical_gd h).1, Nat.cast_zero]
      b1_z13_a :=
        top_mul_eq_zero hb1 fun h => by
          have hlt := (canonical_gd h).2
          show commit.z 13 = 0
          rw [z13a, Nat.div_eq_of_lt (by omega), Nat.cast_zero]
      b1_z13_a_prime :=
        top_mul_eq_zero hb1 fun h => sums_prime_eq_zero (canonical_gd h).2 (by omega) rfl
      pkd_decomposition := by
        show (pieceB3 pkd.1 : Fp) + (pieceC pkd.1 : Fp) * 16 +
          (pieceD0 pkd.1 : Fp) * ((2 ^ 254 : ℕ) : Fp) - pkd.1 = 0
        push_cast at epkd ⊢
        linear_combination epkd
      b3_c_prime_check := by
        show (pieceB3 pkd.1 : Fp) + (pieceC pkd.1 : Fp) * 16 + ((2 ^ 140 : ℕ) : Fp) -
          -((2 ^ 254 : ℕ) : Fp) - b3cPrime pkd.1 = 0
        unfold b3cPrime
        push_cast
        ring
      d0_z13_c :=
        top_mul_eq_zero hd0 fun h => by
          have hlt := canonical_pkd h
          show commit.z 39 = 0
          rw [z13c, Nat.div_eq_of_lt (by omega), Nat.cast_zero]
      d0_z14_b3_c_prime :=
        top_mul_eq_zero hd0 fun h => sums_prime_eq_zero (canonical_pkd h) (by omega) rfl
      value_check := by
        show (pieceD2 v : Fp) + commit.z 52 * 256 + (pieceE0 v : Fp) * ((2 ^ 58 : ℕ) : Fp) -
          v = 0
        rw [z1d]
        push_cast at ev ⊢
        linear_combination ev
      rho_decomposition := by
        show (pieceE1 rho : Fp) + (pieceF rho : Fp) * 16 +
          (pieceG0 rho : Fp) * ((2 ^ 254 : ℕ) : Fp) - rho = 0
        push_cast at erho ⊢
        linear_combination erho
      e1_f_prime_check := by
        show (pieceE1 rho : Fp) + (pieceF rho : Fp) * 16 + ((2 ^ 140 : ℕ) : Fp) -
          -((2 ^ 254 : ℕ) : Fp) - e1fPrime rho = 0
        unfold e1fPrime
        push_cast
        ring
      g0_z13_f :=
        top_mul_eq_zero hg0 fun h => by
          have hlt := canonical_rho h
          show commit.z 71 = 0
          rw [z13f, Nat.div_eq_of_lt (by omega), Nat.cast_zero]
      g0_z14_e1_f_prime :=
        top_mul_eq_zero hg0 fun h => sums_prime_eq_zero (canonical_rho h) (by omega) rfl
      psi_decomposition := by
        show (pieceG1 psi : Fp) + commit.z 84 * 512 +
          (pieceH0 psi : Fp) * ((2 ^ 249 : ℕ) : Fp) +
          (pieceH1 psi : Fp) * ((2 ^ 254 : ℕ) : Fp) - psi = 0
        rw [z1g]
        push_cast at epsi ⊢
        linear_combination epsi
      g1_g2_prime_check := by
        show (pieceG1 psi : Fp) + commit.z 84 * 512 + ((2 ^ 130 : ℕ) : Fp) -
          -((2 ^ 254 : ℕ) : Fp) - g1g2Prime psi = 0
        rw [z1g]
        unfold g1g2Prime
        push_cast
        ring
      h1_h0 :=
        top_mul_eq_zero hh1 fun h => by
          show (pieceH0 psi : Fp) = 0
          rw [(canonical_psi h).1, Nat.cast_zero]
      h1_z13_g :=
        top_mul_eq_zero hh1 fun h => by
          have hlt := (canonical_psi h).2
          show commit.z 96 = 0
          rw [z13g, Nat.div_eq_of_lt (by unfold pieceG; omega), Nat.cast_zero]
      h1_z13_g1_g2_prime :=
        top_mul_eq_zero hh1 fun h =>
          sums_prime_eq_zero (canonical_psi h).2 (by omega) rfl }

/-- For every pair of cells `gd` and `pkd` of two points, every 64-bit value, every
`rho` and `psi`, and every randomness whose commitment is a point there are cells of the
regions of `note_commit` that satisfy their gates, with that point in the output cells.
The window cells `k` hold the digits in radix 8 of a number `n` below `2^255`, as in
`Contract`, the lookup table holds every generator, and the fixed cells hold the window
table of `R`, which has the group's order.

That `SinsemillaCommit_n` of the message of the specification is a point is the one
exceptional case. The canonicity checks, the range checks, and `y_canonicity` have
none: they hold of the canonical encoding of every field element, so nothing is
required of `gd`, `pkd`, `rho`, and `psi`. The cells are `assignment`, over the cells
that `Commit.complete` gives. -/
theorem complete {S : ℕ → Point} {T : List (Fp × Fp × Fp)} {Q R : Point}
    {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {gd pkd : Fp × Fp} {v rho psi : Fp} {k : ℕ → Fp}
    {n : ℕ} (tbl : FullGeneratorTable S T) (W : MulFixed.WindowTable 84 R coeff zt)
    (order : Pasta.q • R = 0) (hv : Below (2 ^ 64) v) (hn : n < 2 ^ 255)
    (hk : ∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) {C : Point}
    (hC : commit S Q R n
      (i2lebsp 255 gd.1.val ++ [gd.2.val.testBit 0] ++
        (i2lebsp 255 pkd.1.val ++ [pkd.2.val.testBit 0]) ++ i2lebsp 64 v.val ++
        i2lebsp 255 rho.val ++ i2lebsp 255 psi.val) = some C) :
    ∃ w : Cells, Gates T coeff zt (coords Q).1 (coords Q).2 gd pkd v rho psi k (coords C) w := by
  have hv' : v.val < 2 ^ 64 := RunningSum.val_lt_of_below hv
  rw [commit_pieces gd pkd rho psi hv'] at hC
  obtain ⟨w, g, hz⟩ :=
    Commit.complete tbl W order (pieces_forall₂ gd pkd v rho psi) (by simp [pieces])
      (by simp [pieces]) hn hk hC
  exact ⟨assignment gd pkd v rho psi w, assignment_gates tbl.fullRangeTable hv' g hz⟩

/-- `complete` for the generators of the specification, with the hypothesis as
`NoExceptionalCase.oldNoteCommit` and `NoExceptionalCase.newNoteCommit` give it: when
`NoteCommit_rcm(g_d, pk_d, v, ρ, ψ)` is not `⊥`, it is some point `cm`, and there are
cells of the regions of `note_commit` that satisfy their gates with `cm` in the output
cells. -/
theorem complete_of_ne_none {params : Orchard.Spec.Params} {T : List (Fp × Fp × Fp)}
    {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {gd pkd : Point} {v : ℕ} {rho psi : Fp}
    {k : ℕ → Fp} {rcm : ℕ} (tbl : FullGeneratorTable params.sinsemillaS T)
    (W : MulFixed.WindowTable 84 params.noteCommitR coeff zt)
    (order : Pasta.q • params.noteCommitR = 0) (hv : v < 2 ^ 64) (hn : rcm < 2 ^ 255)
    (hk : ∀ w < 85, k w = ((rcm / 8 ^ w % 8 : ℕ) : Fp))
    (h : Orchard.Spec.noteCommit params rcm gd pkd v rho psi ≠ none) :
    ∃ cm : Point, Orchard.Spec.noteCommit params rcm gd pkd v rho psi = some cm ∧
      ∃ w : Cells,
        Gates T coeff zt (coords params.noteCommitQ).1 (coords params.noteCommitQ).2
          (coords gd) (coords pkd) (v : Fp) rho psi k (coords cm) w := by
  cases hC : Orchard.Spec.noteCommit params rcm gd pkd v rho psi with
  | none => exact absurd hC h
  | some cm =>
    refine ⟨cm, rfl, ?_⟩
    have e : ((v : ℕ) : Fp).val = v := val_natCast_of_lt (by omega)
    refine complete tbl W order (Below.natCast hv) hn hk ?_
    rw [e]
    exact hC

end Orchard.Proofs.Gadgets.NoteCommit
