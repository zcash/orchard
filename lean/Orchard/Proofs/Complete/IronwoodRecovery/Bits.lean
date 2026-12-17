module

public import Orchard.Proofs.Complete.IronwoodRecovery.Reduction

/-!
# The bit decompositions of the IronwoodJoinSplit circuit are satisfiable

`bitsRegion x b` holds the limbs `x` in advice column 49, eight rows to a limb, and
the bits `b` in advice columns 51 to 58, eight to a row. It has each shape
`bits of canonical limbs` when every bit is Boolean and each limb is the sum of its 64
bits. `packRegion limb x` holds four limbs and the field element that they pack.

The cells of the namespaces that decompose a base field element or a point into bits
are made of these regions and of the cells of `base_words`:
`Namespace.«x bits».cells`, `Namespace.«nullifier bits».cells`,
`Namespace.«point bits».cells`, and the cells of the four namespaces that bind a point
to the bits of a note.

Every cell that another region copies holds a parameter by itself, so that an
equality between two such cells holds by reduction.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open ReductionChip
open Arithmetic

/-! ## Regions -/

/-- The region that holds the limb `x k` in advice column 49 on the eight rows from
`8 * k`, and the bits `b` in advice columns 51 to 58, eight to a row. -/
def bitsRegion (x b : ℕ → Fp) : Region Fp where
  advice c o := if c = 49 then x (o.toNat / 8) else b (8 * o.toNat + (c - 51))
  fixed _ _ := 0

/-- Every row of a region of bits satisfies the gate `bounded integer bit`. -/
theorem bitsRegion_bool {x b : ℕ → Fp} (hb : ∀ i, b i * (b i - 1) = 0) (o : ℤ) :
    Gate.«bounded integer bit» (bitsRegion x b) o :=
  ⟨hb _, hb _, hb _, hb _, hb _, hb _, hb _, hb _⟩

/-- A region of bits satisfies the gate `pack bounded integer` at an offset, when the
limb there is the sum of the 64 bits from that row on. -/
theorem bitsRegion_pack {x b : ℕ → Fp} (hb : ∀ i, b i * (b i - 1) = 0) (o : ℤ) (ho : 0 ≤ o)
    (h : x (o.toNat / 8) = ∑ i ∈ Finset.range 64, b (8 * o.toNat + i) * ((2 ^ i : ℕ) : Fp)) :
    Gate.«pack bounded integer» (bitsRegion x b) o := by
  have e : ∀ i, bit (bitsRegion x b) o i = b (8 * o.toNat + i) := by
    intro i
    have hc : 51 + i % 8 ≠ 49 := by omega
    have e1 : 8 * (o + ((i / 8 : ℕ) : ℤ)).toNat + (51 + i % 8 - 51) = 8 * o.toNat + i := by
      omega
    simp only [bit, bitsRegion, ite_eq_right hc, e1]
  refine pack64 ⟨fun i _ => by rw [e]; exact hb _, ?_⟩
  simp only [e]
  exact h

/-- A region of the bits of four limbs has the shape `bits of canonical limbs`. -/
theorem bitsRegion_shape4 {x b : ℕ → Fp} (hb : ∀ i, b i * (b i - 1) = 0)
    (h : ∀ k < 4, x k = ∑ i ∈ Finset.range 64, b (64 * k + i) * ((2 ^ i : ℕ) : Fp)) :
    Shape.«bits of canonical limbs» (bitsRegion x b) := by
  constructor
  all_goals first
    | exact bitsRegion_bool hb _
    | exact bitsRegion_pack hb _ (by decide) (h _ (by decide))

/-- A region of the bits of seventeen limbs has the shape
`bits of canonical limbs #1`. -/
theorem bitsRegion_shape17 {x b : ℕ → Fp} (hb : ∀ i, b i * (b i - 1) = 0)
    (h : ∀ k < 17, x k = ∑ i ∈ Finset.range 64, b (64 * k + i) * ((2 ^ i : ℕ) : Fp)) :
    Shape.«bits of canonical limbs #1» (bitsRegion x b) := by
  constructor
  all_goals first
    | exact bitsRegion_bool hb _
    | exact bitsRegion_pack hb _ (by decide) (h _ (by decide))

/-- A region of the bits of one limb has the shape `bits of canonical limbs #2`. -/
theorem bitsRegion_shape1 {x b : ℕ → Fp} (hb : ∀ i, b i * (b i - 1) = 0)
    (h : x 0 = ∑ i ∈ Finset.range 64, b i * ((2 ^ i : ℕ) : Fp)) :
    Shape.«bits of canonical limbs #2» (bitsRegion x b) := by
  have h' : ∀ k < 1, x k = ∑ i ∈ Finset.range 64, b (64 * k + i) * ((2 ^ i : ℕ) : Fp) := by
    intro k hk
    obtain rfl : k = 0 := by omega
    simpa using h
  constructor
  all_goals first
    | exact bitsRegion_bool hb _
    | exact bitsRegion_pack hb _ (by decide) (h' _ (by decide))

/-- The region that packs four limbs into the field element `x`. -/
def packRegion (limb : ℕ → Fp) (x : Fp) : Region Fp where
  advice c _ := if c = 49 then x else limb (c - 44)
  fixed _ _ := 0

/-- A region that packs four limbs has the shape
`pack canonical limbs into pallas::Base`, when the gate holds of its cells. -/
theorem packRegion_shape {limb : ℕ → Fp} {x : Fp}
    (h : Reduction.BaseFromWords.Constraints x limb) :
    Shape.«pack canonical limbs into pallas::Base» (packRegion limb x) :=
  ⟨⟨h⟩⟩

/-! ## The bits of a base field element -/

/-- The cells of the bits of the base field element `x`: its canonical limbs `limb`
with the complement limbs `c` and the carries of `base_words`, and the bits `b` of the
limbs. -/
def Arithmetic.Namespace.«x bits».cells (x : Fp) (limb c carry b : ℕ → Fp) :
    Namespace.«x bits».Cells Fp where
  «canonical base encoding» := baseWordsCells x limb c carry
  «base bits» := bitsRegion limb b

/-- The cells of the bits of a base field element satisfy the constraints of their
namespace. -/
theorem Arithmetic.Namespace.«x bits».cells_constraints {x : Fp} {limb c carry b : ℕ → Fp}
    (h : Reduction.BaseWords.Constraints x limb c (fun i => (baseMaxWords i : Fp)) carry)
    (hb : ∀ i, b i * (b i - 1) = 0)
    (hp : ∀ k < 4, limb k = ∑ i ∈ Finset.range 64, b (64 * k + i) * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«x bits».Constraints (Namespace.«x bits».cells x limb c carry b) := by
  constructor
  all_goals first
    | exact Component.«utilities.reduction.base_words».of_constraints h
    | exact bitsRegion_shape4 hb hp
    | exact rfl

/-- The cells of the bits of the nullifier scalar `x`, as those of
`Namespace.«x bits».cells`. -/
def Arithmetic.Namespace.«nullifier bits».cells (x : Fp) (limb c carry b : ℕ → Fp) :
    Namespace.«nullifier bits».Cells Fp where
  «canonical base encoding» := baseWordsCells x limb c carry
  «base bits» := bitsRegion limb b

/-- The cells of the bits of the nullifier scalar satisfy the constraints of their
namespace. -/
theorem Arithmetic.Namespace.«nullifier bits».cells_constraints {x : Fp} {limb c carry b : ℕ → Fp}
    (h : Reduction.BaseWords.Constraints x limb c (fun i => (baseMaxWords i : Fp)) carry)
    (hb : ∀ i, b i * (b i - 1) = 0)
    (hp : ∀ k < 4, limb k = ∑ i ∈ Finset.range 64, b (64 * k + i) * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«nullifier bits».Constraints
      (Namespace.«nullifier bits».cells x limb c carry b) := by
  constructor
  all_goals first
    | exact Component.«utilities.reduction.base_words».of_constraints h
    | exact bitsRegion_shape4 hb hp
    | exact rfl

/-! ## The bits of a point -/

/-- The cells of the bits of the point `pt`: the cells of the bits of its
`x`-coordinate, the canonical limbs `yl` of its `y`-coordinate with the complement
limbs `yc` and the carries of `base_words`, and the bits `yb` of the lowest limb of
`y`. -/
def Arithmetic.Namespace.«point bits».cells (pt : Fp × Fp) (xl xc xcarry xb yl yc ycarry yb : ℕ → Fp) :
    Namespace.«point bits».Cells Fp where
  «x bits» := Namespace.«x bits».cells pt.1 xl xc xcarry xb
  «canonical y» := baseWordsCells pt.2 yl yc ycarry
  «y parity» := bitsRegion yl yb

/-- The cells of the bits of a point satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«point bits».cells_constraints {pt : Fp × Fp}
    {xl xc xcarry xb yl yc ycarry yb : ℕ → Fp}
    (hx : Reduction.BaseWords.Constraints pt.1 xl xc (fun i => (baseMaxWords i : Fp)) xcarry)
    (hxb : ∀ i, xb i * (xb i - 1) = 0)
    (hxp : ∀ k < 4, xl k = ∑ i ∈ Finset.range 64, xb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hy : Reduction.BaseWords.Constraints pt.2 yl yc (fun i => (baseMaxWords i : Fp)) ycarry)
    (hyb : ∀ i, yb i * (yb i - 1) = 0)
    (hyp : yl 0 = ∑ i ∈ Finset.range 64, yb i * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«point bits».Constraints
      (Namespace.«point bits».cells pt xl xc xcarry xb yl yc ycarry yb) := by
  constructor
  all_goals first
    | exact Namespace.«x bits».cells_constraints hx hxb hxp
    | exact Component.«utilities.reduction.base_words».of_constraints hy
    | exact bitsRegion_shape1 hyb hyp
    | exact rfl

/-- The cells that bind the bits of the diversified base of an input. -/
def Arithmetic.Namespace.«bind gd».cells (pt : Fp × Fp) (xl xc xcarry xb yl yc ycarry yb : ℕ → Fp) :
    Namespace.«bind gd».Cells Fp where
  «point bits» := Namespace.«point bits».cells pt xl xc xcarry xb yl yc ycarry yb
  «bind canonical compressed point» := ⟨fun _ _ => 0, fun _ _ => 0⟩

/-- The cells that bind the bits of the diversified base of an input satisfy the constraints of
their namespace. -/
theorem Arithmetic.Namespace.«bind gd».cells_constraints {pt : Fp × Fp}
    {xl xc xcarry xb yl yc ycarry yb : ℕ → Fp}
    (hx : Reduction.BaseWords.Constraints pt.1 xl xc (fun i => (baseMaxWords i : Fp)) xcarry)
    (hxb : ∀ i, xb i * (xb i - 1) = 0)
    (hxp : ∀ k < 4, xl k = ∑ i ∈ Finset.range 64, xb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hy : Reduction.BaseWords.Constraints pt.2 yl yc (fun i => (baseMaxWords i : Fp)) ycarry)
    (hyb : ∀ i, yb i * (yb i - 1) = 0)
    (hyp : yl 0 = ∑ i ∈ Finset.range 64, yb i * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«bind gd».Constraints
      (Namespace.«bind gd».cells pt xl xc xcarry xb yl yc ycarry yb) :=
  ⟨Namespace.«point bits».cells_constraints hx hxb hxp hy hyb hyp, ⟨⟩⟩

/-- The cells that bind the bits of the transmission key of an input. -/
def Arithmetic.Namespace.«bind pkd».cells (pt : Fp × Fp) (xl xc xcarry xb yl yc ycarry yb : ℕ → Fp) :
    Namespace.«bind pkd».Cells Fp where
  «point bits» := Namespace.«point bits».cells pt xl xc xcarry xb yl yc ycarry yb
  «bind canonical compressed point» := ⟨fun _ _ => 0, fun _ _ => 0⟩

/-- The cells that bind the bits of the transmission key of an input satisfy the constraints of
their namespace. -/
theorem Arithmetic.Namespace.«bind pkd».cells_constraints {pt : Fp × Fp}
    {xl xc xcarry xb yl yc ycarry yb : ℕ → Fp}
    (hx : Reduction.BaseWords.Constraints pt.1 xl xc (fun i => (baseMaxWords i : Fp)) xcarry)
    (hxb : ∀ i, xb i * (xb i - 1) = 0)
    (hxp : ∀ k < 4, xl k = ∑ i ∈ Finset.range 64, xb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hy : Reduction.BaseWords.Constraints pt.2 yl yc (fun i => (baseMaxWords i : Fp)) ycarry)
    (hyb : ∀ i, yb i * (yb i - 1) = 0)
    (hyp : yl 0 = ∑ i ∈ Finset.range 64, yb i * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«bind pkd».Constraints
      (Namespace.«bind pkd».cells pt xl xc xcarry xb yl yc ycarry yb) :=
  ⟨Namespace.«point bits».cells_constraints hx hxb hxp hy hyb hyp, ⟨⟩⟩

/-- The cells that bind the bits of the diversified base of an output. -/
def Arithmetic.Namespace.«bind output gd».cells (pt : Fp × Fp) (xl xc xcarry xb yl yc ycarry yb : ℕ → Fp) :
    Namespace.«bind output gd».Cells Fp where
  «point bits» := Namespace.«point bits».cells pt xl xc xcarry xb yl yc ycarry yb
  «bind canonical compressed point» := ⟨fun _ _ => 0, fun _ _ => 0⟩

/-- The cells that bind the bits of the diversified base of an output satisfy the constraints of
their namespace. -/
theorem Arithmetic.Namespace.«bind output gd».cells_constraints {pt : Fp × Fp}
    {xl xc xcarry xb yl yc ycarry yb : ℕ → Fp}
    (hx : Reduction.BaseWords.Constraints pt.1 xl xc (fun i => (baseMaxWords i : Fp)) xcarry)
    (hxb : ∀ i, xb i * (xb i - 1) = 0)
    (hxp : ∀ k < 4, xl k = ∑ i ∈ Finset.range 64, xb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hy : Reduction.BaseWords.Constraints pt.2 yl yc (fun i => (baseMaxWords i : Fp)) ycarry)
    (hyb : ∀ i, yb i * (yb i - 1) = 0)
    (hyp : yl 0 = ∑ i ∈ Finset.range 64, yb i * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«bind output gd».Constraints
      (Namespace.«bind output gd».cells pt xl xc xcarry xb yl yc ycarry yb) :=
  ⟨Namespace.«point bits».cells_constraints hx hxb hxp hy hyb hyp, ⟨⟩⟩

/-- The cells that bind the bits of the transmission key of an output. -/
def Arithmetic.Namespace.«bind output pkd».cells (pt : Fp × Fp) (xl xc xcarry xb yl yc ycarry yb : ℕ → Fp) :
    Namespace.«bind output pkd».Cells Fp where
  «point bits» := Namespace.«point bits».cells pt xl xc xcarry xb yl yc ycarry yb
  «bind canonical compressed point» := ⟨fun _ _ => 0, fun _ _ => 0⟩

/-- The cells that bind the bits of the transmission key of an output satisfy the constraints of
their namespace. -/
theorem Arithmetic.Namespace.«bind output pkd».cells_constraints {pt : Fp × Fp}
    {xl xc xcarry xb yl yc ycarry yb : ℕ → Fp}
    (hx : Reduction.BaseWords.Constraints pt.1 xl xc (fun i => (baseMaxWords i : Fp)) xcarry)
    (hxb : ∀ i, xb i * (xb i - 1) = 0)
    (hxp : ∀ k < 4, xl k = ∑ i ∈ Finset.range 64, xb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hy : Reduction.BaseWords.Constraints pt.2 yl yc (fun i => (baseMaxWords i : Fp)) ycarry)
    (hyb : ∀ i, yb i * (yb i - 1) = 0)
    (hyp : yl 0 = ∑ i ∈ Finset.range 64, yb i * ((2 ^ i : ℕ) : Fp)) :
    Namespace.«bind output pkd».Constraints
      (Namespace.«bind output pkd».cells pt xl xc xcarry xb yl yc ycarry yb) :=
  ⟨Namespace.«point bits».cells_constraints hx hxb hxp hy hyb hyp, ⟨⟩⟩

end Orchard.Circuit.IronwoodRecovery
