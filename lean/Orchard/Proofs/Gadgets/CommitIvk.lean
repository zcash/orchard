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

One theorem is about these, in the namespace of this module:

- `sound`, in `Orchard/Proofs/Sound/Gadgets/CommitIvk.lean`, derives the contract from
  the constraints.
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

end Orchard.Proofs.Gadgets.CommitIvk
