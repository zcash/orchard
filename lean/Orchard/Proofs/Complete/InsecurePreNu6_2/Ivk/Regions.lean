-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Ivk/Regions.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Regions
public import Orchard.Proofs.Gadgets.CommitIvk
public import Orchard.Proofs.Gadgets.MulFixed.CommitIvkR

/-!
# Regions of the namespace `CommitIvk`

The regions of `CommitIvk` that no other part of the circuit lays out, in the namespace
`Ivk`:

- `canonicityRegion` is the region `Assign cells used in canonicity gate`, whose gate is
  the polynomials of `CommitIvk.Gates`.
- `blindRegion_shape` proves the shape of the region
  `Full-width fixed-base mul (incomplete addition)` of `[r] R`, which is
  `windowRowsRegion` for `commitIvkRTable`, from `MulFixed.Rows` and the range constraint
  of each window.

The other regions of the namespace are those of the shared
`Orchard/Proofs/Complete/InsecurePreNu6_2/Regions.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Ecc.MulFixed (tableCoeff tableZ)
open Orchard.Proofs.Gadgets Orchard.Proofs.Gadgets.MulFixed

namespace Ivk
open Regions

/-! ## The canonicity gate -/

/-- The region `Assign cells used in canonicity gate` for `ak`, `nk`, and the cells `w`
of the gadget: the cells of `ak` in row 0 and those of `nk` in row 1, each in the
column where `CommitIvkConfig::assign_gate` of `src/circuit/commit_ivk.rs` assigns
it. -/
def canonicityRegion (ak nk : Fp) (w : CommitIvk.Cells) : Region Fp :=
  Region.ofColumns
    [Column.cells [ak, nk], Column.cells [w.a, w.c], Column.cells [w.b, w.d],
      Column.cells [w.b0, w.d0], Column.cells [w.b1, w.d1], Column.cells [w.b2],
      Column.cells [w.commit.z 13, w.commit.z 39], Column.cells [w.a', w.bc'],
      Column.cells [w.za' 13, w.zbc' 14]] []

/-- Cells that satisfy the gates of the gadget make a region of the shape
`Assign cells used in canonicity gate`. -/
theorem canonicityRegion_shape {T : List (Fp × Fp × Fp)} {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp}
    {xQ yQ ak nk : Fp} {k : ℕ → Fp} {ivk : Fp} {w : CommitIvk.Cells}
    (g : CommitIvk.Gates T coeff zt xQ yQ ak nk k ivk w) :
    Shape.«Assign cells used in canonicity gate» (canonicityRegion ak nk w) :=
  ⟨⟨g.b1_bool_check, g.d1_bool_check, g.b_decomposition_check, g.d_decomposition_check,
    g.ak_decomposition_check, g.nk_decomposition_check, g.b0_canon_check, g.z13_a_check,
    g.a_prime_check, g.z13_a_prime, g.c0_canon_check, g.z13_c_check, g.b2_c_prime_check,
    g.z14_b2_c_prime⟩⟩

/-! ## The rows of the fixed-base multiplication -/

/-- Rows that satisfy the constraints of a full-width fixed-base multiplication over
`commitIvkRTable` make a region of the shape of the first region of `[r] R`: every gate
of the shape is a row of the constraints, and every number that the shape fixes is the
number of the table. -/
theorem blindRegion_shape {k x y u ax ay : ℕ → Fp}
    (h : MulFixed.Rows 84 (tableCoeff commitIvkRTable) (tableZ commitIvkRTable) k x y u ax ay)
    (hr : ∀ w < 85, InRange 8 (k w)) :
    Shape.«Full-width fixed-base mul (incomplete addition) #2»
      (windowRowsRegion commitIvkRTable x y ax ay k u) := by
  constructor
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 0" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 1" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 2" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 3" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 4" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 5" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 6" => rfl
  for_fields w < 85, "Lagrange interpolation coeff for window: " 0 ", k: 7" => rfl
  for_fields w < 85, "z-value for window: " 0 "" => rfl
  case «x_q» => exact h.init.1
  case «y_q» => exact h.init.2
  for_fields w < 85, "Full-width fixed-base scalar mul @ " 0 "" =>
    exact windowRowsRegion_row h hr w (by decide)
  for_fields w < 83, "incomplete addition @ " 1 "" =>
    exact windowRowsRegion_add h (w + 1) (by decide) (by decide)

end Ivk

end Orchard.Circuit.InsecurePreNu6_2
