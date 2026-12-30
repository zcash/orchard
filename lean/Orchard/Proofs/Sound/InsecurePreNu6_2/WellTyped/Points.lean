-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/WellTyped/Points.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.Ecc

/-!
# The circuit constrains its declared points to the curve

Each declared point is the pair of cells of its own point-witnessing region, whose
gate (`Ecc.lean`) is the curve equation, or for `cm_old` the curve equation or the
encoding `(0, 0)` of the identity.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Proofs

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The circuit constrains the declared `gdOld` to be on the curve. -/
theorem wellTyped_gdOld (h : Action c instances) :
    Halo2.Gadgets.Pasta.OnCurve (view c instances).witness.gdOld :=
  h.«gd_old».sound

/-- The circuit constrains the declared `ak` to be on the curve. -/
theorem wellTyped_ak (h : Action c instances) :
    Halo2.Gadgets.Pasta.OnCurve (view c instances).witness.ak :=
  h.«witness ak_P».sound

/-- The circuit constrains the declared `pkdOld` to be on the curve. -/
theorem wellTyped_pkdOld (h : Action c instances) :
    Halo2.Gadgets.Pasta.OnCurve (view c instances).witness.pkdOld :=
  h.«witness pk_d_old».sound

/-- The circuit constrains the declared `gdNew` to be on the curve. -/
theorem wellTyped_gdNew (h : Action c instances) :
    Halo2.Gadgets.Pasta.OnCurve (view c instances).witness.gdNew :=
  h.«witness g_d_new_star».sound

/-- The circuit constrains the declared `pkdNew` to be on the curve. -/
theorem wellTyped_pkdNew (h : Action c instances) :
    Halo2.Gadgets.Pasta.OnCurve (view c instances).witness.pkdNew :=
  h.«witness pk_d_new».sound

/-- The circuit constrains the declared `cmOld` to be on the curve, or `(0, 0)`. -/
theorem wellTyped_cmOld (h : Action c instances) :
    Halo2.Gadgets.Pasta.OnCurve (view c instances).witness.cmOld ∨
      (view c instances).witness.cmOld = (0, 0) :=
  h.«cm_old».sound

end Orchard.Circuit.InsecurePreNu6_2
