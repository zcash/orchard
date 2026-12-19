-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/NoteCommit/Regions.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Regions
public import Orchard.Proofs.Gadgets.NoteCommit
public import Halo2.Proofs.Assigning
public import Halo2.Gadgets.Ecc.MulFixed.Assignment
public import Halo2.Gadgets.Ecc.MulFixed.FullWidth

/-!
# Regions of the note commitments of the `InsecurePreNu6_2` circuit are satisfiable

The converse of `Orchard/Proofs/Sound/InsecurePreNu6_2/NoteCommit/Base.lean`, for the
regions that the two calls of `note_commit` share. Each `…Region` is a region with
given cells in the columns where `note_commit` (`src/circuit/note_commit.rs`) and the
chips it calls assign them, and each `…_shape` proves the shape of it from the
constraints of the gadget (`Orchard.Proofs.Gadgets.NoteCommit.Gates`).

- `yRegion` is the region `y canonicity`, and `yCells` and `yCells'` are the
  namespaces `y(g_d) decomposition` and `y(pk_d) decomposition`, with
  `yCells_constraints` and `yCells'_constraints`.
- `pieceBRegion` to `pieceHRegion` and `inputGdRegion` to `inputPsiRegion` are the
  ten regions of the gates of the gadget, each with its `…_shape`.
- `mulRegion_shape` proves the shape of the first region of the fixed-base
  multiplication `[rcm] R`, which is `windowRowsRegion` for `noteCommitRTable`.
  `blindCells` and `blindCells_constraints` are the component
  `ecc.mul_fixed.full_width #3`.

The range checks, the addition, and the rows of the multiplication are regions of the
shared `Orchard/Proofs/Complete/InsecurePreNu6_2/Regions.lean`.

`NoteCommit/HashRegion.lean`, which `scripts/proofgen/notecommit_complete_gen.py`
generates, has the two `hash_to_point` regions, and `NoteCommit/Old.lean` and
`NoteCommit/New.lean` build the two namespaces. The declarations that only this part
uses are in the namespace `NoteCommit`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Ecc.MulFixed (tableCoeff tableZ)
open Orchard.Proofs.Gadgets.MulFixed (noteCommitRTable)

namespace NoteCommit
open Regions

/-- The cells of the gadget, as `Orchard/Proofs/Gadgets/NoteCommit.lean` names them. -/
abbrev GadgetCells : Type := Orchard.Proofs.Gadgets.NoteCommit.Cells

/-- The cells of one `y_canonicity`. -/
abbrev YCells : Type := Orchard.Proofs.Gadgets.NoteCommit.YCanonicity.Cells

/-! ## `y_canonicity` -/

/-- The region `y canonicity`, in advice columns 5 to 9: `y`, the low bit, `k_0`,
`k_2`, and `k_3` in row 0, and `j`, `z1_j`, `z13_j`, `j'`, and `z13_j'` in row 1. -/
def yRegion (y lsb : Fp) (k : YCells) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [y, k.j], Column.cells [lsb, k.zj 1], Column.cells [k.k0, k.zj 13],
      Column.cells [k.k2, k.j'], Column.cells [k.k3, k.zj' 13]] []

/-- Cells that satisfy the gates of `y_canonicity` make a region of the shape
`y canonicity`. -/
theorem yRegion_shape {table : List Fp} {y lsb : Fp} {k : YCells}
    (g : Orchard.Proofs.Gadgets.NoteCommit.YCanonicity.Gates table y lsb k) :
    Shape.«y canonicity» (yRegion y lsb k) :=
  ⟨⟨g.k3_check, g.j_check, g.y_check, g.j_prime_check, g.k3_k2, g.k3_z13_j,
    g.k3_z13_j_prime⟩⟩

/-- The cells of the namespace `y(g_d) decomposition`, for the cells of a
`y_canonicity`. -/
def yCells (y lsb : Fp) (k : YCells) : Namespace.«y(g_d) decomposition».Cells Fp where
  «k_0» := shortRegion k.k0 k.k0_shifted k.k0_inv
  «k_2» := shortRegion k.k2 k.k2_shifted k.k2_inv
  «Decompose j = LSB + (2)k_0 + (2^10)k_1» := runningSumRegion k.zj
  «j_prime = j + 2^130 - t_P» := runningSumRegion k.zj'
  «y canonicity» := yRegion y lsb k

/-- Cells that satisfy the gates of `y_canonicity` make the namespace
`y(g_d) decomposition`. -/
theorem yCells_constraints {y lsb : Fp} {k : YCells}
    (g : Orchard.Proofs.Gadgets.NoteCommit.YCanonicity.Gates rangeWords y lsb k) :
    Namespace.«y(g_d) decomposition».Constraints (yCells y lsb k) where
  «k_0» := shortRegion_shape9 g.k0_range
  «k_2» := shortRegion_shape4 g.k2_range
  «Decompose j = LSB + (2)k_0 + (2^10)k_1» := runningSumRegion_strict25 g.j_range
  «j_prime = j + 2^130 - t_P» := runningSumRegion_shape13 g.j_prime_range
  «y canonicity» := yRegion_shape g
  «y canonicity / copy k_0» := rfl
  «y canonicity / copy k_2» := rfl
  «y canonicity / copy j» := g.j_range.copy.symm
  «y canonicity / copy z1_j» := rfl
  «y canonicity / copy z13_j» := rfl
  «y canonicity / copy j_prime» := g.j_prime_range.copy.symm
  «y canonicity / copy z13_j_prime» := rfl

/-- The cells of the namespace `y(pk_d) decomposition`, for the cells of a
`y_canonicity`. -/
def yCells' (y lsb : Fp) (k : YCells) : Namespace.«y(pk_d) decomposition».Cells Fp where
  «k_0» := shortRegion k.k0 k.k0_shifted k.k0_inv
  «k_2» := shortRegion k.k2 k.k2_shifted k.k2_inv
  «Decompose j = LSB + (2)k_0 + (2^10)k_1» := runningSumRegion k.zj
  «j_prime = j + 2^130 - t_P» := runningSumRegion k.zj'
  «y canonicity» := yRegion y lsb k

/-- Cells that satisfy the gates of `y_canonicity` make the namespace
`y(pk_d) decomposition`. -/
theorem yCells'_constraints {y lsb : Fp} {k : YCells}
    (g : Orchard.Proofs.Gadgets.NoteCommit.YCanonicity.Gates rangeWords y lsb k) :
    Namespace.«y(pk_d) decomposition».Constraints (yCells' y lsb k) where
  «k_0» := shortRegion_shape9 g.k0_range
  «k_2» := shortRegion_shape4 g.k2_range
  «Decompose j = LSB + (2)k_0 + (2^10)k_1» := runningSumRegion_strict25 g.j_range
  «j_prime = j + 2^130 - t_P» := runningSumRegion_shape13 g.j_prime_range
  «y canonicity» := yRegion_shape g
  «y canonicity / copy k_0» := rfl
  «y canonicity / copy k_2» := rfl
  «y canonicity / copy j» := g.j_range.copy.symm
  «y canonicity / copy z1_j» := rfl
  «y canonicity / copy z13_j» := rfl
  «y canonicity / copy j_prime» := g.j_prime_range.copy.symm
  «y canonicity / copy z13_j_prime» := rfl

/-! ## The gates of the gadget -/

/-- A region of three advice columns, 6 to 8, each given by its cells. -/
def cols3 (c6 c7 c8 : List Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells c6, Column.cells c7, Column.cells c8] []

/-- A region of four advice columns, 6 to 9, each given by its cells. -/
def cols4 (c6 c7 c8 c9 : List Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells c6, Column.cells c7, Column.cells c8, Column.cells c9] []

/-- The region `NoteCommit MessagePiece b`: `b`, `b_0`, and `b_1` in row 0, and `b_2`
and `b_3` in row 1. -/
def pieceBRegion (w : GadgetCells) : Region Fp := cols3 [w.b] [w.b0, w.b2] [w.b1, w.b3]

/-- The region `NoteCommit MessagePiece d`: `d`, `d_0`, and `d_1` in row 0, and `d_2`
and `z1_d` in row 1. -/
def pieceDRegion (w : GadgetCells) : Region Fp :=
  cols3 [w.d] [w.d0, w.d2] [w.d1, w.commit.z 52]

/-- The region `NoteCommit MessagePiece e`: `e`, `e_0`, and `e_1`. -/
def pieceERegion (w : GadgetCells) : Region Fp := cols3 [w.e] [w.e0] [w.e1]

/-- The region `NoteCommit MessagePiece g`: `g` and `g_0` in row 0, and `g_1` and
`z1_g` in row 1. -/
def pieceGRegion (w : GadgetCells) : Region Fp := cols3 [w.g, w.g1] [w.g0, w.commit.z 84] []

/-- The region `NoteCommit MessagePiece h`: `h`, `h_0`, and `h_1`. -/
def pieceHRegion (w : GadgetCells) : Region Fp := cols3 [w.h] [w.h0] [w.h1]

/-- The region `NoteCommit input g_d`: `x(g_d)`, `b_0`, `a`, and `z13_a` in row 0, and
`b_1`, `a'`, and `z13_a'` in row 1. -/
def inputGdRegion (w : GadgetCells) (x : Fp) : Region Fp :=
  cols4 [x] [w.b0, w.b1] [w.a, w.a'] [w.commit.z 13, w.za' 13]

/-- The region `NoteCommit input pk_d`: `x(pk_d)`, `b_3`, `c`, and `z13_c` in row 0,
and `d_0`, `b3_c'`, and `z14_b3_c'` in row 1. -/
def inputPkdRegion (w : GadgetCells) (x : Fp) : Region Fp :=
  cols4 [x] [w.b3, w.d0] [w.c, w.bc'] [w.commit.z 39, w.zbc' 14]

/-- The region `NoteCommit input value`: the value, `d_2`, `z1_d`, and `e_0`. -/
def inputValueRegion (w : GadgetCells) (v : Fp) : Region Fp :=
  cols4 [v] [w.d2] [w.commit.z 52] [w.e0]

/-- The region `NoteCommit input rho`: `ρ`, `e_1`, `f`, and `z13_f` in row 0, and
`g_0`, `e1_f'`, and `z14_e1_f'` in row 1. -/
def inputRhoRegion (w : GadgetCells) (rho : Fp) : Region Fp :=
  cols4 [rho] [w.e1, w.g0] [w.f, w.ef'] [w.commit.z 71, w.zef' 14]

/-- The region `NoteCommit input psi`: `ψ`, `g_1`, `z1_g`, and `z13_g` in row 0, and
`h_0`, `h_1`, `g1_g2'`, and `z13_g1_g2'` in row 1. -/
def inputPsiRegion (w : GadgetCells) (psi : Fp) : Region Fp :=
  cols4 [psi, w.h0] [w.g1, w.h1] [w.commit.z 84, w.gg'] [w.commit.z 96, w.zgg' 13]

section Shapes
variable {T : List (Fp × Fp × Fp)} {coeff : ℕ → ℕ → Fp} {zt : ℕ → Fp} {xQ yQ : Fp}
variable {gd pkd : Fp × Fp} {v rho psi : Fp} {k : ℕ → Fp} {cm : Fp × Fp} {w : GadgetCells}
variable (g : Orchard.Proofs.Gadgets.NoteCommit.Gates T coeff zt xQ yQ gd pkd v rho psi k cm w)
include g

/-- The gate of the region `NoteCommit MessagePiece b`. -/
theorem pieceBRegion_shape : Shape.«NoteCommit MessagePiece b» (pieceBRegion w) :=
  ⟨⟨g.b1_bool, g.gd_y.lsb_bool, g.b_decomposition⟩⟩

/-- The gate of the region `NoteCommit MessagePiece d`. -/
theorem pieceDRegion_shape : Shape.«NoteCommit MessagePiece d» (pieceDRegion w) :=
  ⟨⟨g.d0_bool, g.pkd_y.lsb_bool, g.d_decomposition⟩⟩

/-- The gate of the region `NoteCommit MessagePiece e`. -/
theorem pieceERegion_shape : Shape.«NoteCommit MessagePiece e» (pieceERegion w) :=
  ⟨⟨g.e_decomposition⟩⟩

/-- The gate of the region `NoteCommit MessagePiece g`. -/
theorem pieceGRegion_shape : Shape.«NoteCommit MessagePiece g» (pieceGRegion w) :=
  ⟨⟨g.g0_bool, g.g_decomposition⟩⟩

/-- The gate of the region `NoteCommit MessagePiece h`. -/
theorem pieceHRegion_shape : Shape.«NoteCommit MessagePiece h» (pieceHRegion w) :=
  ⟨⟨g.h1_bool, g.h_decomposition⟩⟩

/-- The gate of the region `NoteCommit input g_d`. -/
theorem inputGdRegion_shape : Shape.«NoteCommit input g_d» (inputGdRegion w gd.1) :=
  ⟨⟨g.gd_decomposition, g.a_prime_check, g.b1_b0, g.b1_z13_a, g.b1_z13_a_prime⟩⟩

/-- The gate of the region `NoteCommit input pk_d`. -/
theorem inputPkdRegion_shape : Shape.«NoteCommit input pk_d» (inputPkdRegion w pkd.1) :=
  ⟨⟨g.pkd_decomposition, g.b3_c_prime_check, g.d0_z13_c, g.d0_z14_b3_c_prime⟩⟩

/-- The gate of the region `NoteCommit input value`. -/
theorem inputValueRegion_shape : Shape.«NoteCommit input value» (inputValueRegion w v) :=
  ⟨⟨g.value_check⟩⟩

/-- The gate of the region `NoteCommit input rho`. -/
theorem inputRhoRegion_shape : Shape.«NoteCommit input rho» (inputRhoRegion w rho) :=
  ⟨⟨g.rho_decomposition, g.e1_f_prime_check, g.g0_z13_f, g.g0_z14_e1_f_prime⟩⟩

/-- The gate of the region `NoteCommit input psi`. -/
theorem inputPsiRegion_shape : Shape.«NoteCommit input psi» (inputPsiRegion w psi) :=
  ⟨⟨g.psi_decomposition, g.g1_g2_prime_check, g.h1_h0, g.h1_z13_g, g.h1_z13_g1_g2_prime⟩⟩

end Shapes

/-! ## The rows of the fixed-base multiplication -/

/-- Rows that satisfy the constraints of a full-width fixed-base multiplication over
`noteCommitRTable` make a region of the shape "Full-width fixed-base mul (incomplete
addition) #3": every gate of the shape is a row of the constraints, and every number
that the shape fixes is the number of the table. -/
theorem mulRegion_shape {k x y u ax ay : ℕ → Fp}
    (h : MulFixed.Rows 84 (tableCoeff noteCommitRTable) (tableZ noteCommitRTable) k x y u ax ay)
    (hr : ∀ w < 85, InRange 8 (k w)) :
    Shape.«Full-width fixed-base mul (incomplete addition) #3»
      (windowRowsRegion noteCommitRTable x y ax ay k u) := by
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

/-- The cells of the component `ecc.mul_fixed.full_width #3`, the multiplication
`[rcm] R`, for the cells `w` of a `commit` and the window cells `k`. -/
def blindCells (w : Sinsemilla.Commit.Cells) (k : ℕ → Fp) :
    Component.«ecc.mul_fixed.full_width #3».Cells Fp where
  «Full-width fixed-base mul (incomplete addition)» :=
    windowRowsRegion noteCommitRTable w.mul_x w.mul_y w.mul_ax w.mul_ay k w.mul_u
  «Full-width fixed-base mul (last window, complete addition)» :=
    addRegion (w.mul_x 84, w.mul_y 84) (w.mul_ax 84, w.mul_ay 84) (w.blind.1, w.blind.2)
      w.mul_lam w.mul_alpha w.mul_beta w.mul_gamma w.mul_delta

/-- Cells that satisfy the constraints of a full-width fixed-base multiplication over
`noteCommitRTable` make the component `ecc.mul_fixed.full_width #3`. -/
theorem blindCells_constraints {w : Sinsemilla.Commit.Cells} {k : ℕ → Fp}
    (g : MulFixed.FullWidth.Constraints (tableCoeff noteCommitRTable) (tableZ noteCommitRTable)
      k w.mul_x w.mul_y w.mul_u w.mul_ax w.mul_ay w.mul_lam w.mul_alpha w.mul_beta w.mul_gamma
      w.mul_delta w.blind) :
    Component.«ecc.mul_fixed.full_width #3».Constraints (blindCells w k) where
  «Full-width fixed-base mul (incomplete addition)» := mulRegion_shape g.rows g.range
  «Full-width fixed-base mul (last window, complete addition)» := addRegion_lastWindow g.add
  «Full-width fixed-base mul (last window, complete addition) / x_p» := rfl
  «Full-width fixed-base mul (last window, complete addition) / y_p» := rfl
  «Full-width fixed-base mul (last window, complete addition) / x_q» := rfl
  «Full-width fixed-base mul (last window, complete addition) / y_q» := rfl

end NoteCommit

end Orchard.Circuit.InsecurePreNu6_2
