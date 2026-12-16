module

import Mathlib.Tactic.IntervalCases
public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Halo2.Gadgets.Utilities.Reduction

/-!
# The cells of the `IronwoodRecovery` circuit, by role

The halo2 library states what an instruction constrains over cells named by their
role. This module names, at any region and offset, the cells of the chips whose
regions both directions read by column: definitions, and the equalities that hold by
definition.

- `ReductionChip.bit`: the reduction chip holds a word in advice column 49, and its
  bits in advice columns 51 to 58, eight to a row from the row of the word. The limbs
  of the moduli of the two Pallas fields, which the chip fixes, are `scalarWords`,
  `scalarMaxWords`, `baseWords`, and `baseMaxWords`.
- `CompleteCurveChip`: a window region of `multiply` holds its four scalar bits in
  advice columns 5 to 8 (`bits`), the selected point in advice columns 1 and 2
  (`selected`), and, for the mask `m`, the coefficients of the two interpolation
  polynomials in fixed columns `13 + 2 * m` and `14 + 2 * m` (`coeff`). `tableCoeff`
  reads the coefficients of a window from a table of numbers.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities

/-! ## The reduction chip -/

namespace ReductionChip

/-- Bit `i` of the word at offset `o`. -/
def bit (r : Region Fp) (o : ℤ) (i : ℕ) : Fp := r.advice (51 + i % 8) (o + ((i / 8 : ℕ) : ℤ))

/-! ## The limbs of the moduli -/

/-- The limbs of the modulus of the Pallas scalar field. -/
def scalarWords : ℕ → ℕ
  | 0 => 10108024940646105089
  | 1 => 2469829653919213789
  | 3 => 2 ^ 62
  | _ => 0

/-- The limbs of the modulus of the Pallas scalar field less one. -/
def scalarMaxWords : ℕ → ℕ
  | 0 => 10108024940646105088
  | 1 => 2469829653919213789
  | 3 => 2 ^ 62
  | _ => 0

/-- The limbs of the modulus of the Pallas base field. -/
def baseWords : ℕ → ℕ
  | 0 => 11037532056220336129
  | 1 => 2469829653914515739
  | 3 => 2 ^ 62
  | _ => 0

/-- The limbs of the modulus of the Pallas base field less one. -/
def baseMaxWords : ℕ → ℕ
  | 0 => 11037532056220336128
  | 1 => 2469829653914515739
  | 3 => 2 ^ 62
  | _ => 0

/-- The limbs of the modulus of the scalar field are each below `2 ^ 64`, and the
cells that are their field elements hold them. -/
theorem scalarWords_limbs :
    Reduction.Limbs 4 (fun i => (scalarWords i : Fp)) scalarWords :=
  fun i hi => ⟨rfl, by interval_cases i <;> norm_num [scalarWords]⟩

/-- The limbs of the modulus of the scalar field less one are each below `2 ^ 64`, and the
cells that are their field elements hold them. -/
theorem scalarMaxWords_limbs :
    Reduction.Limbs 4 (fun i => (scalarMaxWords i : Fp)) scalarMaxWords :=
  fun i hi => ⟨rfl, by interval_cases i <;> norm_num [scalarMaxWords]⟩

/-- The limbs of the modulus of the base field are each below `2 ^ 64`, and the
cells that are their field elements hold them. -/
theorem baseWords_limbs : Reduction.Limbs 4 (fun i => (baseWords i : Fp)) baseWords :=
  fun i hi => ⟨rfl, by interval_cases i <;> norm_num [baseWords]⟩

/-- The limbs of the modulus of the base field less one are each below `2 ^ 64`, and the
cells that are their field elements hold them. -/
theorem baseMaxWords_limbs :
    Reduction.Limbs 4 (fun i => (baseMaxWords i : Fp)) baseMaxWords :=
  fun i hi => ⟨rfl, by interval_cases i <;> norm_num [baseMaxWords]⟩

/-- The integer of `scalarWords` is the modulus `q` of the scalar field. -/
theorem value_scalarWords : Reduction.value 4 scalarWords = Halo2.Gadgets.Pasta.q := by
  norm_num [Reduction.value, Finset.sum_range_succ, scalarWords, Halo2.Gadgets.Pasta.q]

/-- The integer of `scalarMaxWords` is `q - 1`. -/
theorem value_scalarMaxWords :
    Reduction.value 4 scalarMaxWords + 1 = Halo2.Gadgets.Pasta.q := by
  norm_num [Reduction.value, Finset.sum_range_succ, scalarMaxWords, Halo2.Gadgets.Pasta.q]

/-- The integer of `baseWords` is the modulus `p` of the base field. -/
theorem value_baseWords : Reduction.value 4 baseWords = Halo2.Gadgets.Pasta.p := by
  norm_num [Reduction.value, Finset.sum_range_succ, baseWords, Halo2.Gadgets.Pasta.p]

/-- The integer of `baseMaxWords` is `p - 1`. -/
theorem value_baseMaxWords : Reduction.value 4 baseMaxWords + 1 = Halo2.Gadgets.Pasta.p := by
  norm_num [Reduction.value, Finset.sum_range_succ, baseMaxWords, Halo2.Gadgets.Pasta.p]

end ReductionChip

/-! ## The complete-curve chip -/

namespace CompleteCurveChip

/-- The coefficients that a window region fixes, by mask. -/
def coeff (r : Region Fp) (mask : ℕ) : Fp × Fp :=
  (r.fixed (13 + 2 * mask) 0, r.fixed (14 + 2 * mask) 0)

/-- The four scalar bit cells of a window region. -/
def bits (r : Region Fp) (j : ℕ) : Fp := r.advice (5 + j) 0

/-- The cells of the point that a window region selects. -/
def selected (r : Region Fp) : Fp × Fp := (r.advice 1 0, r.advice 2 0)

/-- The coefficients of window `w` in a table, by mask. -/
def tableCoeff (t : List (List ℕ)) (w mask : ℕ) : Fp × Fp :=
  ((((t.getD w []).getD (2 * mask) 0 : ℕ) : Fp), (((t.getD w []).getD (2 * mask + 1) 0 : ℕ) : Fp))

end CompleteCurveChip

end Orchard.Circuit.IronwoodRecovery
