-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/SinsemillaChip.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.Table
public import Orchard.Proofs.InsecurePreNu6_2.Cells
public import Halo2.Gadgets.Sinsemilla.HashToPoint

/-!
# The two Sinsemilla chips of the `InsecurePreNu6_2` circuit

The circuit has two Sinsemilla chips over disjoint advice columns. Every
`hash_to_point` region of the circuit is laid out by one of them: those of the Merkle
path alternate between the two, that of `CommitIvk` and that of the old note
commitment are on the first, and that of the new note commitment is on the second.

What such a region establishes is proved in the library over the columns of any chip
(`Columns.constraints` and `Columns.contract` of
`Halo2.Gadgets.Sinsemilla.HashToPoint`). This module gives what every use of them in
this circuit shares: over the columns `chip` of each chip (`Cells.lean`) and the lookup
table `generatorTable` (`Table.lean`), the gate and lookup of the chip on a row as the
library's `Columns.RowGate`, and its gate on the first row as `Columns.InitialYQ`.

- `SinsemillaChip1`: its gates are `Sinsemilla gate` and `Initial y_Q`, and its lookup
  is `lookup1`.
- `SinsemillaChip2`: its gates are `Sinsemilla gate #1` and `Initial y_Q #1`, and its
  lookup is `lookup2`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Sinsemilla
open Halo2.Gadgets.Sinsemilla.HashToPoint

namespace SinsemillaChip1

variable {r : Region Fp}

/-- The gate and the lookup of the chip on a row that enables their selector are what
`Columns.RowGate` states of the row. -/
theorem rowGate {o : ℤ} {on : List ℕ} (hs : 25 ∈ on)
    (g : Gate.«Sinsemilla gate» r o (enabled on)) (lk : Lookup.lookup1 r o (enabled on)) :
    chip.RowGate generatorTable r o :=
  Columns.Polys.rowGate_enabled ⟨lk, g.«Secant line», g.«y check»⟩ hs

/-- The gate "Initial y_Q" of the chip on the first row is `Columns.InitialYQ`. -/
theorem initialYQ (g : Gate.«Initial y_Q» r 0) : chip.InitialYQ r 0 :=
  g.«init_y_q_check»

end SinsemillaChip1

namespace SinsemillaChip2

variable {r : Region Fp}

/-- The gate and the lookup of the chip on a row that enables their selector are what
`Columns.RowGate` states of the row. -/
theorem rowGate {o : ℤ} {on : List ℕ} (hs : 29 ∈ on)
    (g : Gate.«Sinsemilla gate #1» r o (enabled on)) (lk : Lookup.lookup2 r o (enabled on)) :
    chip.RowGate generatorTable r o :=
  Columns.Polys.rowGate_enabled ⟨lk, g.«Secant line», g.«y check»⟩ hs

/-- The gate "Initial y_Q" of the chip on the first row is `Columns.InitialYQ`. -/
theorem initialYQ (g : Gate.«Initial y_Q #1» r 0) : chip.InitialYQ r 0 :=
  g.«init_y_q_check»

end SinsemillaChip2

end Orchard.Circuit.InsecurePreNu6_2
