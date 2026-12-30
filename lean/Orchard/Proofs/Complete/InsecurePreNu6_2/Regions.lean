-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Regions.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Halo2.Proofs.Assigning
public import Halo2.Gadgets.Ecc.Add
public import Halo2.Gadgets.Ecc.AddIncomplete
public import Halo2.Gadgets.Ecc.MulFixed.Table
public import Halo2.Gadgets.Ecc.MulFixed.Assignment
public import Halo2.Gadgets.Ecc.MulFixed.FullWidth
public import Halo2.Gadgets.Utilities.LookupRangeCheck

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: regions that its parts share

The regions that more than one part of the circuit lays out, each with a lemma that
proves its gates or its shape from the constraints of the halo2 library, over cells
that are variables. The declarations are in the namespace `Regions`.

- `cellRegion` is a region of one cell, in a given advice column, and
  `Chip1.pieceRegion` and `Chip2.pieceRegion` are the `witness message piece` regions
  of the two Sinsemilla chips.
- `lookup0_of_running` and `lookup0_of_short` are lookup 0 in the two modes of the
  lookup range check.
- `shortRegion` is the region of a short range check, with `shortRegion_shape4` to
  `shortRegion_shape9` for each number of bits that the circuit checks.
- `runningSumRegion` is the region of a lookup range check, with
  `runningSumRegion_shape13`, `runningSumRegion_shape14`, and
  `runningSumRegion_strict25` for the three shapes `Witness element`, and
  `runningSumRegion_copyCheck` for the shape `13 words range check`.
- `addRegion` is a region of a complete addition, with `addRegion_shape` and
  `addRegion_lastWindow` for its two shapes, and `addPointsRegion` is the one that adds
  two points. `gate_of_add`, `gate_of_completeAdd`, and `gate_of_addIncomplete` give
  the two addition gates at an offset of any region.
- `windowRowsRegion` is the region of the rows of a fixed-base multiplication, for a
  window table of numbers. Its fixed columns hold the numbers of the table, so that
  each cell that a shape fixes is that number by definition. `gate_of_fullWidth`,
  `gate_of_runningCoords`, and `gate_of_rangeCheck` give the gates of a row of any
  region, and `windowRowsRegion_row` and `windowRowsRegion_add` those of a row of a
  full-width multiplication, from the fields of `Halo2.Gadgets.Ecc.MulFixed.Rows`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Regions
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Halo2.Gadgets.Utilities

/-! ## Regions of one cell -/

/-- A region of one cell: `v` in row 0 of the advice column `column`. -/
def cellRegion (column : ℕ) (v : Fp) : Region Fp :=
  Region.ofColumns (List.replicate column Column.zero ++ [Column.cells [v]]) []

/-- A `witness message piece` region of the first Sinsemilla chip: the piece in advice
column 6. -/
def Chip1.pieceRegion (piece : Fp) : Region Fp :=
  cellRegion 6 piece

/-- A `witness message piece` region of the second Sinsemilla chip: the piece in advice
column 7. -/
def Chip2.pieceRegion (piece : Fp) : Region Fp :=
  cellRegion 7 piece

/-! ## The lookup range check -/

/-- In running-sum mode (both selectors enabled), lookup 0 holds when the word
`z_i - 2^10 * z_{i+1}` is in the table of the range check. -/
theorem lookup0_of_running {r : Region Fp} {o : ℤ}
    (h : r.advice 9 o - r.advice 9 (o + 1) * ((2 ^ 10 : ℕ) : Fp) ∈ rangeWords) :
    Lookup.lookup0 r o (enabled [2, 3]) := by
  have e : r.advice 9 o - r.advice 9 (o + 1) * ((2 ^ 10 : ℕ) : Fp) =
      enabled [2, 3] 2 * (enabled [2, 3] 3 * (r.advice 9 o - r.advice 9 (o + 1) * 1024)
        + (1 - enabled [2, 3] 3) * r.advice 9 o) := by
    simp [enabled]
  rw [e] at h
  exact lookup_of_mem_fst h

/-- In short mode (the lookup selector enabled, the running-sum selector not), lookup 0
holds when the cell at its offset is in the table of the range check. -/
theorem lookup0_of_short {r : Region Fp} {o : ℤ} {on : List ℕ} (h2 : 2 ∈ on) (h3 : 3 ∉ on)
    (h : r.advice 9 o ∈ rangeWords) : Lookup.lookup0 r o (enabled on) := by
  have e : r.advice 9 o =
      enabled on 2 * (enabled on 3 * (r.advice 9 o - r.advice 9 (o + 1) * 1024)
        + (1 - enabled on 3) * r.advice 9 o) := by
    simp [enabled, h2, h3]
  rw [e] at h
  exact lookup_of_mem_fst h

/-- A short range check region: the element, the shifted element, and the inverse of
the power of two in advice column 9. -/
def shortRegion (element shifted inv : Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.zero, Column.zero, Column.cells [element, shifted, inv]] []

/-- The two lookups and the gate of a short range check region, from the constraints
of the instruction. -/
theorem shortRegion_gates {bits : ℕ} {element shifted inv : Fp}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 bits rangeWords element shifted inv) :
    Lookup.lookup0 (shortRegion element shifted inv) 0 (enabled [2]) ∧
      Gate.«Short lookup bitshift» (shortRegion element shifted inv) 1 ∧
      Lookup.lookup0 (shortRegion element shifted inv) 1 (enabled [2, 4]) :=
  ⟨lookup0_of_short (by decide) (by decide) h.element_word, ⟨h.bitshift⟩,
    lookup0_of_short (by decide) (by decide) h.shifted_word⟩

/-- The cell that a short range check fixes: the inverse of the power of two, which
the constraints determine. -/
theorem shortRegion_inv {bits : ℕ} {element shifted inv : Fp} {n : ℕ}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 bits rangeWords element shifted inv)
    (e : ((n : ℕ) : Fp) * ((2 ^ bits : ℕ) : Fp) = 1) : inv = ((n : ℕ) : Fp) :=
  mul_right_cancel₀ (natCast_two_pow_ne_zero bits) (h.inv_mul.trans e.symm)

/-- Cells that satisfy the constraints of a short range check of four bits make a
region of the shape `Range check 4 bits`. -/
theorem shortRegion_shape4 {element shifted inv : Fp}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 4 rangeWords element shifted inv) :
    Shape.«Range check 4 bits» (shortRegion element shifted inv) where
  «2^(-4)» := shortRegion_inv h (by decide +kernel)
  «lookup0 @ 0» := (shortRegion_gates h).1
  «Short lookup bitshift @ 1» := (shortRegion_gates h).2.1
  «lookup0 @ 1» := (shortRegion_gates h).2.2

/-- Cells that satisfy the constraints of a short range check of five bits make a
region of the shape `Range check 5 bits`. -/
theorem shortRegion_shape5 {element shifted inv : Fp}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 5 rangeWords element shifted inv) :
    Shape.«Range check 5 bits» (shortRegion element shifted inv) where
  «2^(-5)» := shortRegion_inv h (by decide +kernel)
  «lookup0 @ 0» := (shortRegion_gates h).1
  «Short lookup bitshift @ 1» := (shortRegion_gates h).2.1
  «lookup0 @ 1» := (shortRegion_gates h).2.2

/-- Cells that satisfy the constraints of a short range check of six bits make a
region of the shape `Range check 6 bits`. -/
theorem shortRegion_shape6 {element shifted inv : Fp}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 6 rangeWords element shifted inv) :
    Shape.«Range check 6 bits» (shortRegion element shifted inv) where
  «2^(-6)» := shortRegion_inv h (by decide +kernel)
  «lookup0 @ 0» := (shortRegion_gates h).1
  «Short lookup bitshift @ 1» := (shortRegion_gates h).2.1
  «lookup0 @ 1» := (shortRegion_gates h).2.2

/-- Cells that satisfy the constraints of a short range check of eight bits make a
region of the shape `Range check 8 bits`. -/
theorem shortRegion_shape8 {element shifted inv : Fp}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 8 rangeWords element shifted inv) :
    Shape.«Range check 8 bits» (shortRegion element shifted inv) where
  «2^(-8)» := shortRegion_inv h (by decide +kernel)
  «lookup0 @ 0» := (shortRegion_gates h).1
  «Short lookup bitshift @ 1» := (shortRegion_gates h).2.1
  «lookup0 @ 1» := (shortRegion_gates h).2.2

/-- Cells that satisfy the constraints of a short range check of nine bits make a
region of the shape `Range check 9 bits`. -/
theorem shortRegion_shape9 {element shifted inv : Fp}
    (h : LookupRangeCheck.ShortRangeCheck.Constraints 10 9 rangeWords element shifted inv) :
    Shape.«Range check 9 bits» (shortRegion element shifted inv) where
  «2^(-9)» := shortRegion_inv h (by decide +kernel)
  «lookup0 @ 0» := (shortRegion_gates h).1
  «Short lookup bitshift @ 1» := (shortRegion_gates h).2.1
  «lookup0 @ 1» := (shortRegion_gates h).2.2

/-- The region of a lookup range check: the running sum `zs` in advice column 9. -/
def runningSumRegion (zs : ℕ → Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.zero, Column.zero, Column.rows zs] []

/-- A running sum that satisfies the constraints of a non-strict range check of 13
words makes a region of the shape `Witness element`. -/
theorem runningSumRegion_shape13 {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Constraints 10 13 false rangeWords element zs) :
    Shape.«Witness element» (runningSumRegion zs) := by
  constructor
  for_fields k < 13, "lookup0 @ " 0 "" => exact lookup0_of_running (h.word k (by decide))

/-- A running sum that satisfies the constraints of a non-strict range check of 14
words makes a region of the shape `Witness element #1`. -/
theorem runningSumRegion_shape14 {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Constraints 10 14 false rangeWords element zs) :
    Shape.«Witness element #1» (runningSumRegion zs) := by
  constructor
  for_fields k < 14, "lookup0 @ " 0 "" => exact lookup0_of_running (h.word k (by decide))

/-- A running sum that satisfies the constraints of a strict range check of 25 words
makes a region of the shape `Witness element #2`. -/
theorem runningSumRegion_strict25 {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Constraints 10 25 true rangeWords element zs) :
    Shape.«Witness element #2» (runningSumRegion zs) := by
  constructor
  case «z_25» => exact (h.final rfl).trans Nat.cast_zero.symm
  for_fields k < 25, "lookup0 @ " 0 "" => exact lookup0_of_running (h.word k (by decide))

/-- A running sum that satisfies the constraints of a non-strict `copy_check` of 13
words makes a region of the shape `13 words range check`. -/
theorem runningSumRegion_copyCheck {element : Fp} {zs : ℕ → Fp}
    (h : LookupRangeCheck.RangeCheck.Constraints 10 13 false rangeWords element zs) :
    Shape.«13 words range check» (runningSumRegion zs) := by
  constructor
  for_fields k < 13, "lookup0 @ " 0 "" => exact lookup0_of_running (h.word k (by decide))

/-! ## Additions -/

/-- The gate of the library over the operands and the witnessed cells of an offset
and the result cells of the next is the gate `complete addition` at that offset. -/
theorem gate_of_add {r : Region Fp} {o : ℤ}
    (g : Add.Constraints (r.advice 0 o, r.advice 1 o) (r.advice 2 o, r.advice 3 o)
      (r.advice 2 (o + 1), r.advice 3 (o + 1)) (r.advice 4 o) (r.advice 5 o) (r.advice 6 o)
      (r.advice 7 o) (r.advice 8 o)) :
    Gate.«complete addition» r o :=
  ⟨g.c1, g.c2, g.c3a, g.c3b, g.c3c, g.c3d, g.c4a, g.c4b, g.c5a, g.c5b, g.c6a, g.c6b⟩

/-- The complete addition of the last window of a fixed-base multiplication, over the
operands and the witnessed cells of an offset and the result cells of the next, is the
gate `complete addition` at that offset. -/
theorem gate_of_completeAdd {r : Region Fp} {o : ℤ}
    (h : MulFixed.CompleteAdd (r.advice 0 o) (r.advice 1 o) (r.advice 2 o) (r.advice 3 o)
      (r.advice 4 o) (r.advice 5 o) (r.advice 6 o) (r.advice 7 o) (r.advice 8 o)
      (r.advice 2 (o + 1)) (r.advice 3 (o + 1))) :
    Gate.«complete addition» r o :=
  ⟨h.h1, h.h2, h.h3a, h.h3b, h.h3c, h.h3d, h.h4a, h.h4b, h.h5a, h.h5b, h.h6a, h.h6b⟩

/-- The gate of the library over the operands of an offset and the result cells of
the next is the gate `incomplete addition` at that offset. -/
theorem gate_of_addIncomplete {r : Region Fp} {o : ℤ}
    (g : AddIncomplete.Constraints (r.advice 0 o, r.advice 1 o) (r.advice 2 o, r.advice 3 o)
      (r.advice 2 (o + 1), r.advice 3 (o + 1))) :
    Gate.«incomplete addition» r o :=
  ⟨g.x_r, g.y_r⟩

/-- A region of `add`: the operands `p` and `q` and the witnessed slope and inverses
in row 0, and the result `r` in row 1. -/
def addRegion (p q r : Fp × Fp) (lam alpha beta gamma delta : Fp) : Region Fp :=
  Region.ofColumns
    [Column.cells [p.1], Column.cells [p.2], Column.cells [q.1, r.1], Column.cells [q.2, r.2],
      Column.cells [lam], Column.cells [alpha], Column.cells [beta], Column.cells [gamma],
      Column.cells [delta]] []

/-- Cells that satisfy the gate of `add` make a region of the shape
`complete point addition`. -/
theorem addRegion_shape {p q r : Fp × Fp} {lam alpha beta gamma delta : Fp}
    (h : Add.Constraints p q r lam alpha beta gamma delta) :
    Shape.«complete point addition» (addRegion p q r lam alpha beta gamma delta) :=
  ⟨gate_of_add h⟩

/-- Cells that satisfy the complete addition of the last window of a fixed-base
multiplication make a region of the shape
`Full-width fixed-base mul (last window, complete addition)`. -/
theorem addRegion_lastWindow {x_p y_p x_q y_q lam alpha beta gamma delta x_r y_r : Fp}
    (h : MulFixed.CompleteAdd x_p y_p x_q y_q lam alpha beta gamma delta x_r y_r) :
    Shape.«Full-width fixed-base mul (last window, complete addition)»
      (addRegion (x_p, y_p) (x_q, y_q) (x_r, y_r) lam alpha beta gamma delta) :=
  ⟨gate_of_completeAdd h⟩

/-- The region of `add` for two points, with the slope and the inverses that the chip
assigns, whose result cells hold `r`. -/
def addPointsRegion (P Q : Point) (r : Fp × Fp) : Region Fp :=
  addRegion (coords P) (coords Q) r (Add.lambda (coords P) (coords Q))
    (Add.alpha (coords P) (coords Q)) (Add.beta (coords P)) (Add.gamma (coords Q))
    (Add.delta (coords P) (coords Q))

/-- The region of `add` for two points whose sum is `R` has the shape
`complete point addition`. The result is stated as the cells of `R`, so that a region
that reads it finds those cells. -/
theorem addPointsRegion_shape {P Q R : Point} (h : P + Q = R) :
    Shape.«complete point addition» (addPointsRegion P Q (coords R)) := by
  subst h
  exact addRegion_shape (Add.assignment_constraints P Q)

/-! ## The rows of a fixed-base multiplication -/

/-- The region of the rows of a fixed-base multiplication, for the window table `t`:
the point of each window in advice columns 0 and 1, the accumulator in columns 2 and
3, the window or the running sum in column 4, and the square root in column 5; the
eight coefficients of each window in fixed columns 3 to 10, and its `z` in column
11. -/
def windowRowsRegion (t : List (List ℕ)) (x y ax ay k u : ℕ → Fp) : Region Fp :=
  Region.ofColumns
    [Column.rows x, Column.rows y, Column.rows ax, Column.rows ay, Column.rows k, Column.rows u]
    [Column.zero, Column.zero, Column.zero,
      Column.rows fun w => tableCoeff t w 0, Column.rows fun w => tableCoeff t w 1,
      Column.rows fun w => tableCoeff t w 2, Column.rows fun w => tableCoeff t w 3,
      Column.rows fun w => tableCoeff t w 4, Column.rows fun w => tableCoeff t w 5,
      Column.rows fun w => tableCoeff t w 6, Column.rows fun w => tableCoeff t w 7,
      Column.rows (tableZ t)]

section Gates
variable {r : Region Fp} {o : ℤ} {c : ℕ → Fp}

/-- The gate `Full-width fixed-base scalar mul` of a row, from the coordinate checks
of `Rows` on the window in advice column 4 and its range constraint. -/
theorem gate_of_fullWidth
    (c0 : r.fixed 3 o = c 0) (c1 : r.fixed 4 o = c 1) (c2 : r.fixed 5 o = c 2)
    (c3 : r.fixed 6 o = c 3) (c4 : r.fixed 7 o = c 4) (c5 : r.fixed 8 o = c 5)
    (c6 : r.fixed 9 o = c 6) (c7 : r.fixed 10 o = c 7)
    (hx : interp c (r.advice 4 o) = r.advice 0 o)
    (hy : r.advice 5 o * r.advice 5 o - r.advice 1 o - r.fixed 11 o = 0)
    (hc : r.advice 1 o * r.advice 1 o - r.advice 0 o * r.advice 0 o * r.advice 0 o - 5 = 0)
    (hr : InRange 8 (r.advice 4 o)) :
    Gate.«Full-width fixed-base scalar mul» r o :=
  ⟨check_of_interp c0 c1 c2 c3 c4 c5 c6 c7 hx, hy, hc, hr⟩

/-- The gate `Running sum coordinates check` of a row, from the coordinate checks of
`Rows` on the window that the running sum in advice column 4 gives the row. -/
theorem gate_of_runningCoords
    (c0 : r.fixed 3 o = c 0) (c1 : r.fixed 4 o = c 1) (c2 : r.fixed 5 o = c 2)
    (c3 : r.fixed 6 o = c 3) (c4 : r.fixed 7 o = c 4) (c5 : r.fixed 8 o = c 5)
    (c6 : r.fixed 9 o = c 6) (c7 : r.fixed 10 o = c 7)
    (hx : interp c (r.advice 4 o - r.advice 4 (o + 1) * 8) = r.advice 0 o)
    (hy : r.advice 5 o * r.advice 5 o - r.advice 1 o - r.fixed 11 o = 0)
    (hc : r.advice 1 o * r.advice 1 o - r.advice 0 o * r.advice 0 o * r.advice 0 o - 5 = 0) :
    Gate.«Running sum coordinates check» r o :=
  ⟨check_of_interp c0 c1 c2 c3 c4 c5 c6 c7 hx, hy, hc⟩

/-- The gate `range check` of a row: the window of the running sum is three bits. -/
theorem gate_of_rangeCheck (h : InRange 8 (r.advice 4 o - r.advice 4 (o + 1) * 8)) :
    Gate.«range check» r o :=
  ⟨h⟩

end Gates

section FullWidth
variable {t : List (List ℕ)} {k x y u ax ay : ℕ → Fp}

/-- The gate `Full-width fixed-base scalar mul` on a row of `windowRowsRegion`, from the
coordinate checks of `Rows` and the range constraint of the window. -/
theorem windowRowsRegion_row (h : Rows 84 (tableCoeff t) (tableZ t) k x y u ax ay)
    (hr : ∀ w < 85, InRange 8 (k w)) (w : ℕ) (hw : w < 85) :
    Gate.«Full-width fixed-base scalar mul» (windowRowsRegion t x y ax ay k u) (w : ℤ) :=
  gate_of_fullWidth (c := tableCoeff t w) rfl rfl rfl rfl rfl rfl rfl rfl
    (h.checkX w (Nat.le_of_lt_succ hw)) (h.checkY w (Nat.le_of_lt_succ hw))
    (h.onCurve w (Nat.le_of_lt_succ hw)) (hr w hw)

/-- The gate `incomplete addition` on a row of `windowRowsRegion` that adds the point of
its window to the accumulator, from `Rows`. -/
theorem windowRowsRegion_add (h : Rows 84 (tableCoeff t) (tableZ t) k x y u ax ay)
    (w : ℕ) (h1 : 1 ≤ w) (hw : w < 84) :
    Gate.«incomplete addition» (windowRowsRegion t x y ax ay k u) (w : ℤ) :=
  ⟨h.addX w h1 hw, h.addY w h1 hw⟩

end FullWidth

end Orchard.Circuit.InsecurePreNu6_2.Regions
