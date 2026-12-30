module

public import Halo2.Gadgets.Pasta.Curve

/-!
# The gates of the Action circuit itself

Two gates of the Orchard circuit belong to no gadget of `halo2_gadgets`, over plain
field elements. Nothing here depends on a transcription of a circuit.

- `Constraints` is the gate `Orchard circuit checks` of `src/circuit.rs`, over the
  eight cells of one row. The circuit applies it once to the values of the two notes,
  and from NU6.3 once more for each coordinate of the two addresses, with
  `disableCrossAddress` in the place of `v_old`.
- `AddChip.Constraints` is the gate `Field element addition: c = a + b` of
  `src/circuit/gadget/add_chip.rs`.

`complete`, `crossAddress_complete`, and `AddChip.complete`, in
`Orchard/Proofs/Complete/Gadgets/CircuitChecks.lean`, say that the cells of an honest
prover satisfy each.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.CircuitChecks
open Halo2.Gadgets.Pasta

/-- The gate `Orchard circuit checks`, over the cells of one row: the two values, the
magnitude and the sign of their difference, the root and the anchor, and the two enable
flags. -/
structure Constraints (vOld vNew magnitude sign root anchor enableSpend enableOutput : Fp) :
    Prop where
  /-- "v_old - v_new = magnitude * sign". -/
  value : vOld - vNew - magnitude * sign = 0
  /-- "Either v_old = 0, or root = anchor". -/
  anchor : vOld * (root - anchor) = 0
  /-- "v_old = 0 or enable_spend = 1". -/
  spend : vOld * (1 - enableSpend) = 0
  /-- "v_new = 0 or enable_output = 1". -/
  output : vNew * (1 - enableOutput) = 0

end Orchard.Proofs.Gadgets.CircuitChecks

namespace Orchard.Proofs.Gadgets.AddChip
open Halo2.Gadgets.Pasta

/-- The gate `Field element addition: c = a + b`, over its three cells. -/
structure Constraints (a b c : Fp) : Prop where
  /-- The polynomial `a + b - c`. -/
  add : a + b - c = 0

end Orchard.Proofs.Gadgets.AddChip
