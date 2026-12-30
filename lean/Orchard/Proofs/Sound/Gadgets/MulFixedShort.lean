module

public import Halo2.Gadgets.Ecc.MulFixed.Short

/-!
# The integer that a short signed multiplication multiplies by

`Halo2.Gadgets.Ecc.MulFixed.Short.Contract` gives the product of a base by a magnitude
below `2^64` and a sign. The Action circuit constrains
`v_old - v_new = magnitude * sign` in the field. With `v_old` and `v_new` below `2^64`
as well, the equation holds of the integers, and the product is `[v_old - v_new] B`.
A magnitude of zero has either sign, and then `v_old = v_new` and the product is the
identity for both.

Nothing here depends on a circuit or on a particular base.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.MulFixedShort
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc

/-- When `a - b = magnitude * sign` in the field, for `a` and `b` below `2^64`, a
short signed multiplication of `B` by that magnitude and sign outputs `[a - b] B`. -/
theorem signed_sound {B : Point} {a b : ℕ} (ha : a < 2 ^ 64) (hb : b < 2 ^ 64)
    {magnitude sign : Fp} {out : Fp × Fp} (h : MulFixed.Short.Contract B magnitude sign out)
    (hv : (a : Fp) - (b : Fp) - magnitude * sign = 0) :
    out = coords (((a : ℤ) - (b : ℤ)) • B) := by
  have hp : 2 ^ 65 < p := by unfold p; norm_num
  obtain ⟨n, hn, rfl, ⟨rfl, hout⟩ | ⟨rfl, hout⟩⟩ := h
  · have hab : a = b + n :=
      natCast_inj_of_lt (by omega) (by omega) (by push_cast; linear_combination hv)
    rw [hout, hab]
    push_cast
    rw [add_sub_cancel_left]
  · have hab : a + n = b :=
      natCast_inj_of_lt (by omega) (by omega) (by push_cast; linear_combination hv)
    rw [hout, ← hab]
    push_cast
    rw [show (a : ℤ) - ((a : ℤ) + (n : ℤ)) = -(n : ℤ) by ring]

end Orchard.Proofs.Gadgets.MulFixedShort
