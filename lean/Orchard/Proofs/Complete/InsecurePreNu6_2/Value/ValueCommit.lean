-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/ValueCommit.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.FullWidth
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.Short

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: the value commitment

The namespace `cv_net = ValueCommit^Orchard_rcv(v_net)` of the circuit: the short
signed multiplication `[v_old - v_new] 𝒱`, the full-width multiplication `[rcv] ℛ`,
and the complete addition of the two products, whose result the circuit constrains
equal to the instance cells of `cv_net`.

`valueCommit_complete` gives cells of the namespace for every two values below `2^64`
and every `rcv` below `2^255`, with instance cells that hold the value commitment of
the specification. There is no exceptional case. `ValueCommitInterface` states the
cells that the rest of the circuit reads: the magnitude and the sign of
`v_old - v_new`, which the circuit copies from the regions `v_net magnitude` and
`v_net sign`; the windows of `rcv`, which are the declared value `rcv`; and the result
of the addition.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs.Gadgets

/-- What the cells of the namespace `cv_net = ValueCommit^Orchard_rcv(v_net)` hold, for
the values `vOld` and `vNew` and the randomness `rcv`. -/
structure ValueCommitInterface (params : Params) (vOld vNew rcv : ℕ)
    (c : Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Cells Fp) : Prop where
  /-- The first running sum of `[v] ValueCommitV` is the magnitude of
  `v_old - v_new`. -/
  magnitude :
    Cell.«Short fixed-base mul (incomplete addition)».«copy z_0 = alpha»
        c.«[v] ValueCommitV».«Short fixed-base mul (incomplete addition)»
      = (MulFixedShort.magnitude vOld vNew : Fp)
  /-- The sign cell of `[v] ValueCommitV` is the sign of `v_old - v_new`. -/
  sign :
    Cell.«Short fixed-base mul (most significant word)».«sign»
        c.«[v] ValueCommitV».«Short fixed-base mul (most significant word)»
      = MulFixedShort.sign vOld vNew
  /-- The window cells of `[rcv] ValueCommitR` are the digits of `rcv` in radix 8. -/
  windows : ∀ w : ℕ, w < 85 →
    c.«[rcv] ValueCommitR».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ)
      = ((rcv / 8 ^ w % 8 : ℕ) : Fp)
  /-- The result cells of the addition hold the value commitment. -/
  result :
    (Cell.«complete point addition».«x_r» c.«cv», Cell.«complete point addition».«y_r» c.«cv»)
      = coords (valueCommit params rcv ((vOld : ℤ) - (vNew : ℤ)))

/-- The namespace `cv_net = ValueCommit^Orchard_rcv(v_net)` is satisfiable for every
two values below `2^64` and every `rcv` below `2^255`, with instance cells that hold
the value commitment in rows 1 and 2. There is no exceptional case. -/
theorem valueCommit_complete {params : Params} (consts : ValueCommitConsts params)
    (order : ∀ P : Point, q • P = 0) {vOld vNew rcv : ℕ} (hOld : vOld < 2 ^ 64)
    (hNew : vNew < 2 ^ 64) (hrcv : rcv < 2 ^ 255) {instances : ℕ → ℕ → Fp}
    (hinst : (instances 0 1, instances 0 2)
      = coords (valueCommit params rcv ((vOld : ℤ) - (vNew : ℤ)))) :
    ∃ cells : Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Cells Fp,
      Namespace.«cv_net = ValueCommit^Orchard_rcv(v_net)».Constraints cells instances
        ∧ ValueCommitInterface params vOld vNew rcv cells := by
  obtain ⟨cs, hcs, hv⟩ := Value.shortCall_exists consts.v (order _) hOld hNew
  obtain ⟨cr, hcr, hr⟩ := Value.valueCommitRCall_exists consts.r (order _) hrcv
  exact ⟨
    { «[v] ValueCommitV» := cs
      «[rcv] ValueCommitR» := cr
      «cv» := Regions.addPointsRegion ((((vOld : ℤ) - (vNew : ℤ))) • params.valueCommitV)
        (rcv • params.valueCommitR)
        (coords (valueCommit params rcv ((vOld : ℤ) - (vNew : ℤ)))) },
    { «[v] ValueCommitV» := hcs
      «[rcv] ValueCommitR» := hcr
      «cv» := Regions.addPointsRegion_shape rfl
      «cv / x_p» := (congrArg Prod.fst hv.result).symm
      «cv / y_p» := (congrArg Prod.snd hv.result).symm
      «cv / x_q» := (congrArg Prod.fst hr.result).symm
      «cv / y_q» := (congrArg Prod.snd hr.result).symm
      «cv / x_r» := (congrArg Prod.fst hinst).symm
      «cv / y_r» := (congrArg Prod.snd hinst).symm },
    ⟨hv.magnitude, hv.sign, hr.windows, rfl⟩⟩

end Orchard.Circuit.InsecurePreNu6_2
