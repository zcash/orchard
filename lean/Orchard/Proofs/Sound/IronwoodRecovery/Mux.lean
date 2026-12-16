module

public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Halo2.Gadgets.Utilities.CondSwap

/-!
# The multiplexer of the `IronwoodRecovery` circuit

`CondSwapChip::mux` lays out the region `mux`: one row of the gate
`a' = b ⋅ swap + a ⋅ (1-swap)`, in advice columns 63 to 67. The region copies `left`
into the cell of `a`, `right` into the cell of `b`, and `choice` into the cell of
`swap`, and the instruction returns the cell of `a_swapped`. The cell of `b_swapped`
holds the other input, and nothing reads it.

- `Gate.«a' = b ⋅ swap + a ⋅ (1-swap)».swap` reads the gate at any offset as
  `Halo2.Gadgets.Utilities.CondSwap.Swap.Constraints`.
- `Shape.«mux».constraints` and `Shape.«mux».contract` prove the constraints and the
  contract of `mux`, `Halo2.Gadgets.Utilities.CondSwap.Mux.Contract`, over the cells of
  the region by name: the choice is a bit, and the returned cell is `left` when it is
  `0` and `right` when it is `1`.
- `Shape.«mux».swap_contract` is the contract of the conditional swap over all five
  cells, which also states the cell of `b_swapped`.

Each is stated of the shape, so it applies to every region of that shape wherever a
namespace of the circuit holds it.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

/-- The gate `a' = b ⋅ swap + a ⋅ (1-swap)` at an offset is the gate of the library
over the cells `a`, `b`, `swap`, `a_swapped`, and `b_swapped` of that row. -/
theorem Arithmetic.Gate.«a' = b ⋅ swap + a ⋅ (1-swap)».swap {r : Region Fp} {off : Int}
    (g : Gate.«a' = b ⋅ swap + a ⋅ (1-swap)» r off) :
    CondSwap.Swap.Constraints (r.advice 63 off) (r.advice 64 off) (r.advice 67 off)
      (r.advice 65 off) (r.advice 66 off) :=
  ⟨g.«a check», g.«b check», g.«swap is bool»⟩

/-- A `mux` region returns its pair in the order its choice, a bit, selects. -/
theorem Arithmetic.Shape.«mux».swap_contract {r : Region Fp} (h : Shape.«mux» r) :
    CondSwap.Swap.Contract (Cell.«mux».«copy left» r) (Cell.«mux».«copy right» r)
      (Cell.«mux».«copy choice» r) (Cell.«mux».«out a_swap» r) (Cell.«mux».«out b_swap» r) :=
  CondSwap.Swap.sound h.«a' = b ⋅ swap + a ⋅ (1-swap) @ 0».swap

/-- A `mux` region satisfies the constraints of `mux`: the cell `out b_swap` is the
cell of `b_swapped` that the instruction does not return. -/
theorem Arithmetic.Shape.«mux».constraints {r : Region Fp} (h : Shape.«mux» r) :
    CondSwap.Mux.Constraints (Cell.«mux».«copy choice» r) (Cell.«mux».«copy left» r)
      (Cell.«mux».«copy right» r) (Cell.«mux».«out a_swap» r) :=
  ⟨Cell.«mux».«out b_swap» r, h.«a' = b ⋅ swap + a ⋅ (1-swap) @ 0».swap⟩

/-- A `mux` region provides the contract of the instruction: its choice is a bit, and
its returned cell is `left` when the choice is `0` and `right` when it is `1`. -/
theorem Arithmetic.Shape.«mux».contract {r : Region Fp} (h : Shape.«mux» r) :
    CondSwap.Mux.Contract (Cell.«mux».«copy choice» r) (Cell.«mux».«copy left» r)
      (Cell.«mux».«copy right» r) (Cell.«mux».«out a_swap» r) :=
  CondSwap.Mux.sound h.constraints

end Orchard.Circuit.IronwoodRecovery
