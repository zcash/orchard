-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/SpendAuth.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedFullWidth
public import Orchard.Proofs.Sound.InsecurePreNu6_2.WellTyped.Scalars
public import Orchard.Proofs.Gadgets.MulFixed.SpendAuthG

/-!
# Spend authority in the `InsecurePreNu6_2` circuit

The circuit computes `rk = [alpha] SpendAuthG + ak`: the call `[alpha] SpendAuthG`, of
the component `ecc.mul_fixed.full_width #1`, multiplies the spend authorization base
by the 85 declared windows of `alpha`, the region `rk` adds the declared point `ak` to
the result with the gate `complete addition`, and the circuit equates the two output
cells of `rk` to the public inputs `rk_x` and `rk_y`.

`spend_auth_mul` follows from the contract of the multiplication
(`Component.«ecc.mul_fixed.full_width #1».contract` of `MulFixedFullWidth.lean`), and
`spend_authority` from it and the contract of `Halo2.Gadgets.Ecc.Add` for the region
`rk`. The contract of the multiplication gives a number below `2^255` whose windows
the window cells hold; the auxiliary input that the witnesses hold has `alpha` below
`2^255` with the same windows, so it is that number.

`spend_authority` is the field `spendAuthority` of `Orchard.Proofs.Facts`. It takes
two hypotheses that are not about an assignment: that `spendAuthGTable`, the numbers
the multiplication fixes, are a window table of the base `params.spendAuthG`, and that
the group order annihilates every point.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The call `[alpha] SpendAuthG` computes `[n] B` from the declared windows of
`alpha`, when they are the windows of a number `n` below `2^255`. -/
theorem spend_auth_mul {B : Point} (consts : IsWindowTable 84 B spendAuthGTable)
    (order : Halo2.Gadgets.Pasta.q • B = 0) (h : Action c instances) {n : ℕ} (hn : n < 2 ^ 255)
    (hw : Windows n (view c instances).witness.alpha) :
    (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
        c.«[alpha] SpendAuthG».«Full-width fixed-base mul (last window, complete addition)»,
      Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
        c.«[alpha] SpendAuthG».«Full-width fixed-base mul (last window, complete addition)») =
      coords (n • B) :=
  (Component.«ecc.mul_fixed.full_width #1».contract consts order
    h.«[alpha] SpendAuthG»).of_windows hn
    (fun w hw85 => (cell_alpha c instances ⟨w, hw85⟩).symm.trans (hw ⟨w, hw85⟩))

/-- Spend authority: the public inputs `rk_x`, `rk_y` are the coordinates of
`[alpha] SpendAuthG + ak`, for the auxiliary input that the witnesses hold. -/
theorem spend_authority (params : Params)
    (consts : IsWindowTable 84 params.spendAuthG spendAuthGTable)
    (order : ∀ P : Point, Halo2.Gadgets.Pasta.q • P = 0) (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      coords (randomizePublic params aux.alpha aux.ak) =
        ((view c instances).publicInputs.rkX, (view c instances).publicInputs.rkY) := by
  intro aux hd
  have hmul := spend_auth_mul consts (order _) h aux.alpha.isLt hd.alpha
  have hak : (Cell.«complete point addition».«x_q» c.«rk»,
      Cell.«complete point addition».«y_q» c.«rk») = coords aux.ak :=
    (congrArg₂ Prod.mk h.«rk / x_q» h.«rk / y_q»).trans hd.ak
  have hsum := Shape.«complete point addition».contract h.«rk» _ _
    ((congrArg₂ Prod.mk h.«rk / x_p» h.«rk / y_p»).trans hmul) hak
  exact ((congrArg₂ Prod.mk h.«rk / x_r» h.«rk / y_r»).symm.trans hsum).symm

end Orchard.Circuit.InsecurePreNu6_2
