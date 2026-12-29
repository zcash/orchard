-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/ValueCommit.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedFullWidth
public import Orchard.Proofs.Sound.InsecurePreNu6_2.ValueCommitShort
public import Orchard.Proofs.Sound.InsecurePreNu6_2.WellTyped.Scalars
public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Orchard.Proofs.Sound.Gadgets.MulFixedShort

/-!
# Value commitment in the `InsecurePreNu6_2` circuit

The circuit computes `cv_net = [v_old - v_new] ValueCommitV + [rcv] ValueCommitR` in
the namespace `cv_net = ValueCommit^Orchard_rcv(v_net)`. Its call `[v] ValueCommitV`,
of the component `ecc.mul_fixed.short`, multiplies the value base by `v_net`, which is
witnessed as a magnitude and a sign: it decomposes the magnitude into 22 windows,
bounds it by `2^64`, multiplies, and negates the product when the sign is `-1`. Its
call `[rcv] ValueCommitR`, of the component `ecc.mul_fixed.full_width`, multiplies the
randomness base by the 85 declared windows of `rcv`. Its region `cv` adds the two
products with the gate `complete addition`, and the namespace equates the two output
cells of `cv` to the public inputs `cv_net_x` and `cv_net_y`. The final checks gate,
in the region `Orchard circuit checks`, constrains
`v_old - v_new = magnitude * sign`, which holds of the integers because the three
numbers are below `2^64`.

`Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».sound` composes the contracts of
the two multiplications (`ValueCommitShort.lean`, `MulFixedFullWidth.lean`) with the
contract of `Halo2.Gadgets.Ecc.Add` for the region `cv`, and `value_commitment` follows
from it. The contract of the short multiplication leaves the sign open when the
magnitude is zero; the final checks gate then gives `v_old = v_new`, and both signs
give the identity, which is `[v_old - v_new] V`.

`value_commitment` is the field `valueCommitment` of `Orchard.Proofs.Facts`. It takes
two hypotheses that are not about an assignment: `ValueCommitConsts` (`Constants.lean`), that the numbers
the two multiplications fix are window tables of the bases `params.valueCommitV` and
`params.valueCommitR`, and that the group order annihilates every point.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed
open Orchard.Proofs.Gadgets.MulFixedShort (signed_sound)

/-- The namespace of the value commitment computes `[a - b] V + [r] R` into the public
inputs `cv_net_x`, `cv_net_y`, for bases `V` and `R` of the group's order whose window
tables its multiplications fix: when `a - b` is the product of the magnitude and the
sign of the short multiplication, for `a` and `b` below `2^64`, and the window cells
of the full-width multiplication hold the windows of a number `r` below `2^255`. -/
theorem Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».sound {V R : Point}
    (TV : IsWindowTable 21 V valueCommitVTable) (TR : IsWindowTable 84 R valueCommitRTable)
    (orderV : q • V = 0) (orderR : q • R = 0)
    {n : Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Cells Fp}
    {instances : Nat → Nat → Fp}
    (h : Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Constraints n instances)
    {a b : ℕ} (ha : a < 2 ^ 64) (hb : b < 2 ^ 64)
    (hv : (a : Fp) - (b : Fp)
      - Cell.«Short fixed-base mul (incomplete addition)».«copy z_0 = alpha»
          n.«[v] ValueCommitV».«Short fixed-base mul (incomplete addition)»
        * Cell.«Short fixed-base mul (most significant word)».«sign»
          n.«[v] ValueCommitV».«Short fixed-base mul (most significant word)» = 0)
    {r : ℕ} (hr : r < 2 ^ 255)
    (hk : ∀ w : ℕ, w < 85 →
      n.«[rcv] ValueCommitR».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ)
        = ((r / 8 ^ w % 8 : ℕ) : Fp)) :
    (instances 0 1, instances 0 2) = coords ((((a : ℤ) - (b : ℤ)) • V) + r • R) := by
  have hV := signed_sound ha hb
    (Component.«ecc.mul_fixed.short».contract TV orderV h.«[v] ValueCommitV») hv
  have hR := (Component.«ecc.mul_fixed.full_width».contract TR orderR
    h.«[rcv] ValueCommitR»).of_windows hr hk
  have hsum := Shape.«complete point addition».contract h.«cv» _ _
    ((congrArg₂ Prod.mk h.«cv / x_p» h.«cv / y_p»).trans hV)
    ((congrArg₂ Prod.mk h.«cv / x_q» h.«cv / y_q»).trans hR)
  exact (congrArg₂ Prod.mk h.«cv / x_r» h.«cv / y_r»).symm.trans hsum

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The final checks gate, over the numbers that the declared `v_old` and `v_new` hold
and the magnitude and sign cells of the short multiplication. -/
theorem value_commit_checks (h : Action c instances) {a b : ℕ}
    (hva : (view c instances).witness.vOld = (a : Fp))
    (hvb : (view c instances).witness.vNew = (b : Fp)) :
    (a : Fp) - (b : Fp)
      - Cell.«Short fixed-base mul (incomplete addition)».«copy z_0 = alpha»
          c.«cv_net = ValueCommit^Orchard_rcv(v_net)».«[v] ValueCommitV».«Short fixed-base mul (incomplete addition)»
        * Cell.«Short fixed-base mul (most significant word)».«sign»
          c.«cv_net = ValueCommit^Orchard_rcv(v_net)».«[v] ValueCommitV».«Short fixed-base mul (most significant word)»
      = 0 := by
  have gv : c.«Orchard circuit checks».advice 0 0 - c.«Orchard circuit checks».advice 1 0
      - c.«Orchard circuit checks».advice 2 0 * c.«Orchard circuit checks».advice 3 0 = 0 :=
    h.«Orchard circuit checks».«Orchard circuit checks @ 0».«v_old - v_new = magnitude * sign»
  have e0 : c.«Orchard circuit checks».advice 0 0 = (a : Fp) :=
    h.«Orchard circuit checks / v_old».trans hva
  have e1 : c.«Orchard circuit checks».advice 1 0 = (b : Fp) :=
    h.«Orchard circuit checks / v_new».trans hvb
  have e2 : c.«Orchard circuit checks».advice 2 0 =
      Cell.«Short fixed-base mul (incomplete addition)».«copy z_0 = alpha»
        c.«cv_net = ValueCommit^Orchard_rcv(v_net)».«[v] ValueCommitV».«Short fixed-base mul (incomplete addition)» :=
    h.«Orchard circuit checks / v_net magnitude».trans
      h.«cv_net = ValueCommit^Orchard_rcv(v_net) / [v] ValueCommitV / Short fixed-base mul (incomplete addition) / copy z_0 = alpha».symm
  have e3 : c.«Orchard circuit checks».advice 3 0 =
      Cell.«Short fixed-base mul (most significant word)».«sign»
        c.«cv_net = ValueCommit^Orchard_rcv(v_net)».«[v] ValueCommitV».«Short fixed-base mul (most significant word)» :=
    h.«Orchard circuit checks / v_net sign».trans
      h.«cv_net = ValueCommit^Orchard_rcv(v_net) / [v] ValueCommitV / Short fixed-base mul (most significant word) / sign».symm
  rw [e0, e1, e2, e3] at gv
  exact gv

/-- Value commitment: the public inputs `cv_net_x`, `cv_net_y` are the coordinates of
`[v_old - v_new] ValueCommitV + [rcv] ValueCommitR`, for the auxiliary input that the
witnesses hold. -/
theorem value_commitment (params : Params) (consts : ValueCommitConsts params)
    (order : ∀ P : Point, Halo2.Gadgets.Pasta.q • P = 0) (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      coords (valueCommit params aux.rcv ((aux.vOld : ℤ) - (aux.vNew : ℤ))) =
        ((view c instances).publicInputs.cvNetX,
          (view c instances).publicInputs.cvNetY) := by
  intro aux hd
  exact (Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».sound consts.v consts.r
    (order _) (order _) h.«cv_net = ValueCommit^Orchard_rcv(v_net)»
    aux.vOld.isLt aux.vNew.isLt (value_commit_checks h hd.vOld hd.vNew) aux.rcv.isLt
    (fun w hw => (cell_rcv c instances ⟨w, hw⟩).symm.trans (hd.rcv ⟨w, hw⟩))).symm

end Orchard.Circuit.InsecurePreNu6_2
