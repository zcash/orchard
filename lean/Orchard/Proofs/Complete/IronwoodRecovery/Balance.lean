module

public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Halo2.Gadgets.Utilities.RunningSum
public import Halo2.Proofs.Reading

/-!
# The value balance of the IronwoodJoinSplit circuit is satisfiable

`Namespace.«value balance».cells` holds the values of the four notes, the running sum
of each, and the running sum of their signed balance offset by `2^63`.
`Namespace.«value balance».cells_constraints`: they satisfy the constraints of the
namespace when each value and the offset balance are below `2^64`, and the balance is
the public net value.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open Arithmetic

/-- A region that holds the running sum of `x` in windows of two bits, in every
column. -/
def sumsRegion (x : Fp) : Region Fp where
  advice _ o := if o = 0 then x else RunningSum.sums 2 x o.toNat
  fixed _ _ := 0

/-- The cell at offset `i` of a region of running sums. -/
theorem sumsRegion_advice (x : Fp) (c i : ℕ) :
    (sumsRegion x).advice c (i : ℤ) = RunningSum.sums 2 x i := by
  unfold sumsRegion
  obtain _ | i := i
  · simp [RunningSum.sums_zero]
  · simp only [Int.toNat_natCast]
    exact ite_eq_right (by omega)

/-- The gate `range check` on a row of a region of running sums. -/
theorem sumsRegion_gate {x : Fp} (hx : Below (2 ^ 64) x) (o : ℤ) (ho : 0 ≤ o ∧ o < 32) :
    Gate.«range check» (sumsRegion x) o := by
  obtain ⟨i, rfl⟩ := Int.eq_ofNat_of_zero_le ho.1
  have c := RunningSum.Decompose.complete (w := 2) (n := 32) (strict := true) (x := x)
    fun _ => by simpa using hx
  refine ⟨?_⟩
  have e := c.window i (by omega)
  have e1 := sumsRegion_advice x 71 i
  have e2 := sumsRegion_advice x 71 (i + 1)
  rw [Nat.cast_add, Nat.cast_one] at e2
  rw [e1, e2]
  simpa using e

/-- The last cell of a region of running sums of an element below `2^64`. -/
theorem sumsRegion_final {x : Fp} (hx : Below (2 ^ 64) x) : (sumsRegion x).advice 71 32 = 0 := by
  have c := RunningSum.Decompose.complete (w := 2) (n := 32) (strict := true) (x := x)
    fun _ => by simpa using hx
  exact (sumsRegion_advice x 71 32).trans (c.final rfl)

/-- A region of running sums of an element below `2^64` has the shape
`unsigned note value`. -/
theorem sumsRegion_unsigned {x : Fp} (hx : Below (2 ^ 64) x) :
    Shape.«unsigned note value» (sumsRegion x) := by
  constructor
  all_goals first
    | exact sumsRegion_final hx
    | exact sumsRegion_gate hx _ (by norm_num)

/-- A region of running sums of an element below `2^64` has the shape
`signed balance range`. -/
theorem sumsRegion_signed {x : Fp} (hx : Below (2 ^ 64) x) :
    Shape.«signed balance range» (sumsRegion x) := by
  constructor
  all_goals first
    | exact sumsRegion_final hx
    | exact sumsRegion_gate hx _ (by norm_num)

/-- The region that sums the values of the notes: the inputs `a` and `c`, the outputs
`b` and `d`, and the sums `s1`, `s2`, and `s3` after each of its three rows. -/
def balanceRegion (a b c d s1 s2 s3 : Fp) : Region Fp where
  advice col o :=
    if col = 68 then (if o = 0 then a else if o = 1 then c else ((2 ^ 63 : ℕ) : Fp))
    else if col = 69 then (if o = 0 then b else if o = 1 then d else 0)
    else if o = 0 then 0 else if o = 1 then s1 else if o = 2 then s2 else s3
  fixed _ _ := 0

/-- The region that sums the values of the notes has the shape
`sum join-split values`. -/
theorem balanceRegion_shape {a b c d s1 s2 s3 : Fp} (h1 : s1 = a - b) (h2 : s2 = s1 + c - d)
    (h3 : s3 = s2 + ((2 ^ 63 : ℕ) : Fp)) :
    Shape.«sum join-split values» (balanceRegion a b c d s1 s2 s3) := by
  subst h1 h2 h3
  constructor
  all_goals first
    | exact rfl
    | exact ⟨by simp [balanceRegion]⟩

/-- The cells of the value balance, from the values of the inputs `a` and `c`, of the
outputs `b` and `d`, and the sums `s1`, `s2`, and `s3` of the region that sums them. -/
def Arithmetic.Namespace.«value balance».cells (a b c d s1 s2 s3 : Fp) :
    Namespace.«value balance».Cells Fp where
  «unsigned note value #0» := sumsRegion a
  «unsigned note value #1» := sumsRegion c
  «unsigned note value #2» := sumsRegion b
  «unsigned note value #3» := sumsRegion d
  «sum join-split values» := balanceRegion a b c d s1 s2 s3
  «signed balance range» := sumsRegion s3

/-- The cells of the value balance satisfy its constraints, when each value and the
offset balance are below `2^64` and the balance is the public net value. -/
theorem Arithmetic.Namespace.«value balance».cells_constraints {a b c d s1 s2 s3 : Fp}
    {instances : ℕ → ℕ → Fp} (ha : Below (2 ^ 64) a) (hb : Below (2 ^ 64) b)
    (hc : Below (2 ^ 64) c) (hd : Below (2 ^ 64) d) (h1 : s1 = a - b) (h2 : s2 = s1 + c - d)
    (h3 : s3 = s2 + ((2 ^ 63 : ℕ) : Fp)) (hs : Below (2 ^ 64) s3) (hi : s2 = instances 2 0) :
    Namespace.«value balance».Constraints (Namespace.«value balance».cells a b c d s1 s2 s3)
      instances := by
  constructor
  case «sum join-split values / running sum #1» => exact hi
  case «signed balance range / copy z_0 = alpha» => exact rfl
  all_goals first
    | exact balanceRegion_shape h1 h2 h3
    | exact sumsRegion_signed hs
    | exact sumsRegion_unsigned ‹_›

end Orchard.Circuit.IronwoodRecovery
