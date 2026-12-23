module

public import Orchard.Spec.Action
public import Halo2.Gadgets.Sinsemilla.Commit
public import Halo2.Gadgets.Utilities.LookupRangeCheck

/-!
# The CommitIvk gadget

`commit_ivk` of the Orchard circuit (`src/circuit/commit_ivk.rs`), over plain field
elements. Nothing here depends on a transcription of a circuit.

The gadget commits to four message pieces with `CommitDomain::commit` of
`halo2_gadgets`: `a = ak[0..250)`, `b = ak[250..254) ‖ ak[254] ‖ nk[0..5)`,
`c = nk[5..245)`, and `d = nk[245..254) ‖ nk[254]`. Its gate
`CommitIvk canonicity check` ties them to `ak` and `nk` as field elements, and also
forces the 255-bit strings that the pieces hold to be the canonical encodings of `ak`
and `nk`: when the top bit of one is set, the bits below it are constrained to hold a
number less than `t_P`, where `p = 2^254 + t_P`.

- `Contract` is what the gadget provides: the window cells of `rivk` hold the windows
  of a number, and `ivk` is `Commit^ivk` of the specification for that number, when
  that is not `⊥`.
- `Constraints` is what the regions of the gadget constrain, by the contracts of the
  instructions it calls (`Halo2.Gadgets.Sinsemilla.Commit.Contract`, and the range
  checks of `Halo2.Gadgets.Utilities.LookupRangeCheck`) and the polynomials of its
  gate.

- `Gates` is what the gates and the lookups of the regions state of the cells that the
  gadget witnesses (`Cells`): the gates of `commit`
  (`Halo2.Gadgets.Sinsemilla.Commit.Gates`) and the constraints of the range checks, in
  the place of their contracts, with the polynomials of the gate.

Three theorems are about these, in the namespace of this module:

- `sound`, in `Orchard/Proofs/Sound/Gadgets/CommitIvk.lean`, derives the contract from
  the constraints. `Gates.constraints`, beside it, derives `Constraints` from `Gates`,
  and `Gates.sound` the contract.
- `complete`, in `Orchard/Proofs/Complete/Gadgets/CommitIvk.lean`, says that there are
  cells that satisfy `Gates`, with `Commit^ivk` in the output cell, for every `ak`,
  `nk`, and randomness whose commitment is a point. That the commitment is not `⊥` is
  the one exceptional case.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.CommitIvk
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities

/-- What `commit_ivk` provides, for the generators `S`, `Q`, and `R` that the circuit
fixes, over the cells `ak` and `nk`, the window cells `k` of the randomness, and the
returned cell `ivk`. The window cells are the 85 digits in radix 8 of a number `n`
below `2^255`, and `ivk` is `Extract_ℙ` of `SinsemillaCommit_n` of the canonical bits
of `ak` and `nk`, when that is a point. Nothing is established of `ivk` when the
commitment is `⊥`. -/
def Contract (S : ℕ → Point) (Q R : Point) (ak nk : Fp) (k : ℕ → Fp) (ivk : Fp) : Prop :=
  ∃ n : ℕ, n < 2 ^ 255 ∧ (∀ w < 85, k w = ((n / 8 ^ w % 8 : ℕ) : Fp)) ∧
    ∀ C : Point,
      Sinsemilla.commit S Q R n (i2lebsp 255 ak.val ++ i2lebsp 255 nk.val) = some C →
        ivk = extract C

/-- What the regions of `commit_ivk` constrain. The commitment to the pieces `a` (25
words), `b` (1 word), `c` (24 words), and `d` (1 word) is given by the contract of
`commit`: its running sums are `zs_a`, `zs_b`, `zs_c`, and `zs_d`, its output cells are
`out`, and `ivk` is the `x`-coordinate of that output. The cells `z13_a` and `z13_c`
are copies of the cells of index 13 of the running sums of `a` and `c`. The cells
`b0`, `b2`, and `d0` are range-checked to 4, 5, and 9 bits, and `a'` and `bc'` are
decomposed into 13 and 14 words of ten bits with running sums `za'` and `zbc'`. The
equations are those of the gate `CommitIvk canonicity check`. -/
structure Constraints (S : ℕ → Point) (Q R : Point) (ak nk : Fp) (k : ℕ → Fp) (ivk : Fp)
    (a b c d b0 b1 b2 d0 d1 z13_a z13_c a' bc' : Fp) (zs_a zs_b zs_c zs_d : List Fp)
    (za' zbc' : ℕ → Fp) (out : Fp × Fp) : Prop where
  commit_contract :
    Sinsemilla.Commit.Contract S Q R [(a, 25), (b, 1), (c, 24), (d, 1)] k
      [zs_a, zs_b, zs_c, zs_d] out
  ivk : ivk = out.1
  z13_a_copy : zs_a[13]? = some z13_a
  z13_c_copy : zs_c[13]? = some z13_c
  b0_range : LookupRangeCheck.ShortRangeCheck.Contract 4 b0
  b2_range : LookupRangeCheck.ShortRangeCheck.Contract 5 b2
  d0_range : LookupRangeCheck.ShortRangeCheck.Contract 9 d0
  a_prime_range : LookupRangeCheck.RangeCheck.Contract 10 13 false a' za'
  b2_c_prime_range : LookupRangeCheck.RangeCheck.Contract 10 14 false bc' zbc'
  b1_bool_check : IsBool b1
  d1_bool_check : IsBool d1
  b_decomposition_check : b - (b0 + b1 * 16 + b2 * 32) = 0
  d_decomposition_check : d - (d0 + d1 * 512) = 0
  ak_decomposition_check :
    a + b0 * ((2 ^ 250 : ℕ) : Fp) + b1 * ((2 ^ 254 : ℕ) : Fp) - ak = 0
  nk_decomposition_check :
    b2 + c * 32 + d0 * ((2 ^ 245 : ℕ) : Fp) + d1 * ((2 ^ 254 : ℕ) : Fp) - nk = 0
  b0_canon_check : b1 * b0 = 0
  z13_a_check : b1 * z13_a = 0
  a_prime_check : a + ((2 ^ 130 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) - a' = 0
  /-- "z13_a_prime", with the cell of the range check of `a'` that the gate's cell
  copies. -/
  z13_a_prime : b1 * za' 13 = 0
  c0_canon_check : d1 * d0 = 0
  z13_c_check : d1 * z13_c = 0
  b2_c_prime_check :
    b2 + c * 32 + ((2 ^ 140 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) - bc' = 0
  /-- "z14_b2_c_prime", with the cell of the range check of `b2_c'` that the gate's
  cell copies. -/
  z14_b2_c_prime : d1 * zbc' 14 = 0

/-! ## The gates -/

/-- The cells that one `commit_ivk` witnesses, besides `ak`, `nk`, and the window cells
of the randomness: the cells of its `commit`, the four message pieces, the sub-pieces,
the two shifted values `a'` and `b2_c'` with their running sums, the shifted cell and
the fixed inverse of each short range check, and the cells of the output point of the
commitment. -/
structure Cells where
  /-- The cells of `commit`. -/
  commit : Sinsemilla.Commit.Cells
  /-- The piece `a`, bits 0 to 249 of `ak`. -/
  a : Fp
  /-- The piece `b = b_0 ‖ b_1 ‖ b_2`. -/
  b : Fp
  /-- The piece `c`, bits 5 to 244 of `nk`. -/
  c : Fp
  /-- The piece `d = d_0 ‖ d_1`. -/
  d : Fp
  /-- Bits 250 to 253 of `ak`. -/
  b0 : Fp
  /-- Bit 254 of `ak`. -/
  b1 : Fp
  /-- Bits 0 to 4 of `nk`. -/
  b2 : Fp
  /-- Bits 245 to 253 of `nk`. -/
  d0 : Fp
  /-- Bit 254 of `nk`. -/
  d1 : Fp
  /-- `a' = a + 2^130 - t_P`. -/
  a' : Fp
  /-- `b2_c' = b_2 + 2^5 c + 2^140 - t_P`. -/
  bc' : Fp
  /-- The running sum of the range check of `a'`. -/
  za' : ℕ → Fp
  /-- The running sum of the range check of `b2_c'`. -/
  zbc' : ℕ → Fp
  /-- The shifted cell of the short range check of `b_0`. -/
  b0_shifted : Fp
  /-- The fixed cell `2^(-4)` of the short range check of `b_0`. -/
  b0_inv : Fp
  /-- The shifted cell of the short range check of `b_2`. -/
  b2_shifted : Fp
  /-- The fixed cell `2^(-5)` of the short range check of `b_2`. -/
  b2_inv : Fp
  /-- The shifted cell of the short range check of `d_0`. -/
  d0_shifted : Fp
  /-- The fixed cell `2^(-9)` of the short range check of `d_0`. -/
  d0_inv : Fp
  /-- The cells of the output point of `commit`. -/
  out : Fp × Fp

/-- What the gates and the lookups of the regions of one `commit_ivk` state of its
cells `w`, with `T` the lookup table, `(xQ, yQ)` the coordinates of `Q`, and `coeff`
and `zt` the fixed cells of the window table of `R`. Where `Constraints` takes `commit`
and the range checks by their contracts, this has the gates of `commit`
(`Sinsemilla.Commit.Gates`) and the lookups and the gate of each range check
(`LookupRangeCheck.ShortRangeCheck.Constraints` and
`LookupRangeCheck.RangeCheck.Constraints`), over the first column of the table. The
cells `z13_a` and `z13_c` of the canonicity gate are the cells of the column of running
sums of the hash on rows 13 and 39. `Gates.constraints` derives `Constraints` from
it. -/
structure Gates (T : List (Fp × Fp × Fp)) (coeff : ℕ → ℕ → Fp) (zt : ℕ → Fp) (xQ yQ : Fp)
    (ak nk : Fp) (k : ℕ → Fp) (ivk : Fp) (w : Cells) : Prop where
  /-- The gates of the regions of `commit`. -/
  commit :
    Sinsemilla.Commit.Gates T coeff zt xQ yQ [(w.a, 25), (w.b, 1), (w.c, 24), (w.d, 1)] k
      w.out w.commit
  ivk : ivk = w.out.1
  b0_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 4 (T.map Prod.fst) w.b0 w.b0_shifted
      w.b0_inv
  b2_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 5 (T.map Prod.fst) w.b2 w.b2_shifted
      w.b2_inv
  d0_range :
    LookupRangeCheck.ShortRangeCheck.Constraints 10 9 (T.map Prod.fst) w.d0 w.d0_shifted
      w.d0_inv
  a_prime_range :
    LookupRangeCheck.RangeCheck.Constraints 10 13 false (T.map Prod.fst) w.a' w.za'
  b2_c_prime_range :
    LookupRangeCheck.RangeCheck.Constraints 10 14 false (T.map Prod.fst) w.bc' w.zbc'
  b1_bool_check : IsBool w.b1
  d1_bool_check : IsBool w.d1
  b_decomposition_check : w.b - (w.b0 + w.b1 * 16 + w.b2 * 32) = 0
  d_decomposition_check : w.d - (w.d0 + w.d1 * 512) = 0
  ak_decomposition_check :
    w.a + w.b0 * ((2 ^ 250 : ℕ) : Fp) + w.b1 * ((2 ^ 254 : ℕ) : Fp) - ak = 0
  nk_decomposition_check :
    w.b2 + w.c * 32 + w.d0 * ((2 ^ 245 : ℕ) : Fp) + w.d1 * ((2 ^ 254 : ℕ) : Fp) - nk = 0
  b0_canon_check : w.b1 * w.b0 = 0
  z13_a_check : w.b1 * w.commit.z 13 = 0
  a_prime_check : w.a + ((2 ^ 130 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) - w.a' = 0
  z13_a_prime : w.b1 * w.za' 13 = 0
  c0_canon_check : w.d1 * w.d0 = 0
  z13_c_check : w.d1 * w.commit.z 39 = 0
  b2_c_prime_check :
    w.b2 + w.c * 32 + ((2 ^ 140 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) - w.bc' = 0
  z14_b2_c_prime : w.d1 * w.zbc' 14 = 0

end Orchard.Proofs.Gadgets.CommitIvk
