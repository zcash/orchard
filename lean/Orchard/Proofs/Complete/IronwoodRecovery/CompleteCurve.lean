module

public import Orchard.Proofs.IronwoodRecovery.Cells
public import Orchard.Proofs.IronwoodRecovery.Table
public import Halo2.Gadgets.Ecc.CompleteCurve.Sinsemilla

/-!
# The complete-curve chip is satisfiable

The converse of `Orchard/Proofs/Sound/IronwoodRecovery/CompleteCurve.lean` and of
`Orchard/Proofs/Sound/IronwoodRecovery/CompleteCurve/Sinsemilla.lean`: cells that
satisfy the constraints of an instruction of `Halo2.Gadgets.Ecc.CompleteCurve` make
regions that satisfy the shapes of the transcription.

`CompleteCurveChip` holds the regions:

- `windowRegion` is a window region of `multiply`, with the coefficients of a row of a
  window table in its fixed cells;
- `additionRegion` is the region of an incomplete or of a complete addition;
- `symbolRegion` is a symbol region of `sinsemilla_hash`, and `pointRegion` the region
  of its initial point; and
- `additionsRegion` is the additions region of `sinsemilla_hash`.

`Orchard/Proofs/Complete/IronwoodRecovery/CompleteCurve/Regions.lean`, which is
generated, builds the cells of every component from them.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve
open Arithmetic

namespace CompleteCurveChip

/-! ## Fixed-base multiplication -/

/-- The window region of window `w` of the table `t`, with the bit cells `k` and the
cells `pt` of the selected point. -/
def windowRegion (t : List (List ℕ)) (w : ℕ) (k : ℕ → Fp) (pt : Fp × Fp) : Region Fp where
  advice c _ := if c = 1 then pt.1 else if c = 2 then pt.2 else k (c - 5)
  fixed c _ := (((t.getD w []).getD (c - 13) 0 : ℕ) : Fp)

/-- The gate `select a fixed-base window`, from the constraints of the library over
the cells of a window region. -/
theorem window_gate {r : Region Fp} (h : Window.Constraints (coeff r) (bits r) (selected r)) :
    Gate.«select a fixed-base window» r 0 := by
  have e := h.x
  have e' := h.y
  simp +decide [Window.select, Window.monomial, Finset.sum_range_succ,
    Finset.prod_range_succ, coeff, bits, selected] at e e'
  constructor
  · simp only [OfNat.ofNat]
    push_cast
    linear_combination e
  · simp only [OfNat.ofNat]
    push_cast
    linear_combination e'

/-- A window region satisfies its gate, when its cells satisfy the constraints of the
library for the coefficients of its row of the table. -/
theorem windowRegion_gate {t : List (List ℕ)} {w : ℕ} {k : ℕ → Fp} {pt : Fp × Fp}
    (h : Window.Constraints (tableCoeff t w) k pt) :
    Gate.«select a fixed-base window» (windowRegion t w k pt) 0 := by
  refine window_gate ?_
  have e1 : coeff (windowRegion t w k pt) = tableCoeff t w := by
    funext mask
    have a : 13 + 2 * mask - 13 = 2 * mask := by omega
    have b : 14 + 2 * mask - 13 = 2 * mask + 1 := by omega
    simp only [coeff, windowRegion, tableCoeff, a, b]
  have e2 : selected (windowRegion t w k pt) = pt := rfl
  rw [e1, e2]
  refine h.congr fun j hj => ?_
  have a : 5 + j ≠ 1 := by omega
  have b : 5 + j ≠ 2 := by omega
  have c : 5 + j - 5 = j := by omega
  simp only [bits, windowRegion, ite_eq_right a, ite_eq_right b, c]

/-- The region of an addition of the points in the cells `p` and `q` into the cells
`r` of the next row, with the indicators `ind` of a complete addition. -/
def additionRegion (p q r : Fp × Fp) (ind : Fp × Fp × Fp) : Region Fp where
  advice c o :=
    if o.toNat = 0 then
      if c = 0 then p.1 else if c = 1 then p.2 else if c = 2 then q.1
      else if c = 3 then q.2 else if c = 4 then ind.1 else if c = 5 then ind.2.1
      else ind.2.2
    else if c = 2 then r.1 else r.2
  fixed _ _ := 0

/-- The region of an addition satisfies the shape `incomplete fixed-base addition`, when its
points satisfy the constraints of an incomplete addition. -/
theorem additionRegion_incomplete {p q r : Fp × Fp} (ind : Fp × Fp × Fp)
    (h : AddIncomplete.Constraints p q r) :
    Shape.«incomplete fixed-base addition» (additionRegion p q r ind) :=
  ⟨⟨h.x_r, h.y_r⟩⟩

/-- The region of an addition satisfies the shape `complete point addition`, when its points and
its indicators satisfy the constraints of a complete addition. -/
theorem additionRegion_complete {p q r : Fp × Fp} {ind : Fp × Fp × Fp}
    (h : AddCompact.Constraints p q r ind.1 ind.2.1 ind.2.2) :
    Shape.«complete point addition» (additionRegion p q r ind) := by
  obtain ⟨a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13⟩ := h
  exact ⟨⟨a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13⟩⟩

/-- The bit cells of a window region. -/
theorem windowRegion_bits (t : List (List ℕ)) (w : ℕ) (k : ℕ → Fp) (pt : Fp × Fp) {j : ℕ}
    (hj : j < 4) : bits (windowRegion t w k pt) j = k j := by
  have a : 5 + j ≠ 1 := by omega
  have b : 5 + j ≠ 2 := by omega
  have c : 5 + j - 5 = j := by omega
  simp only [bits, windowRegion, ite_eq_right a, ite_eq_right b, c]

/-- The bit cell of bit `i` of a scalar of `n` bits. -/
theorem windowBit_div_mod {n : ℕ} (bit : ℕ → Fp) {i : ℕ} (hi : i < n) :
    Multiply.windowBit n bit (i / 4) (i % 4) = bit i := by
  have e : 4 * (i / 4) + i % 4 = i := Nat.div_add_mod i 4
  simp only [Multiply.windowBit, e, ite_eq_left hi]

/-! ## Sinsemilla -/

/-- A symbol region: the ten bit cells `k`, the cell of the symbol, and the cells of
its generator. -/
def symbolRegion (k : ℕ → Fp) (word : Fp) (gen : Fp × Fp) : Region Fp where
  advice c o :=
    if o.toNat = 0 then k c else if c = 0 then word else if c = 1 then gen.1 else gen.2
  fixed _ _ := 0

/-- The gate `pack Sinsemilla symbol`, from the equation of the symbol and its bits. -/
theorem pack_gate {r : Region Fp}
    (h : r.advice 0 1 - ∑ j ∈ Finset.range 10, r.advice j 0 * ((2 ^ j : ℕ) : Fp) = 0) :
    Gate.«pack Sinsemilla symbol» r 0 := by
  constructor
  simp only [Finset.sum_range_succ, Finset.sum_range_zero] at h
  simp only [OfNat.ofNat]
  push_cast at h ⊢
  linear_combination h

/-- Lookup 9 where its selector is enabled, from the row of the table. -/
theorem lookup_of_mem {r : Region Fp} {o : ℤ}
    (h : (1, r.advice 0 o, r.advice 1 o, r.advice 2 o) ∈ generatorTable) :
    Lookup.lookup9 r o (enabled [46]) :=
  ⟨1, r.advice 0 o, r.advice 1 o, r.advice 2 o, h, by simp [enabled], by simp [enabled],
    by simp [enabled], by simp [enabled], trivial⟩

/-- The region of a Sinsemilla symbol satisfies its shape, when the word is the sum of its ten
bits and the lookup table holds the word with its generator. -/
theorem symbolRegion_shape {k : ℕ → Fp} {word : Fp} {gen : Fp × Fp}
    (hp : word - ∑ j ∈ Finset.range 10, k j * ((2 ^ j : ℕ) : Fp) = 0)
    (hl : (1, word, gen) ∈ generatorTable) : Shape.«Sinsemilla symbol» (symbolRegion k word gen) :=
  ⟨pack_gate hp, lookup_of_mem hl⟩

/-- A symbol region whose last four bit cells are zero. -/
theorem symbolRegion_shape_padded {k : ℕ → Fp} {word : Fp} {gen : Fp × Fp}
    (hpad : ∀ j, 6 ≤ j → j < 10 → k j = 0)
    (hp : word - ∑ j ∈ Finset.range 10, k j * ((2 ^ j : ℕ) : Fp) = 0)
    (hl : (1, word, gen) ∈ generatorTable) :
    Shape.«Sinsemilla symbol #1» (symbolRegion k word gen) :=
  ⟨hpad 6 (by norm_num) (by norm_num), hpad 7 (by norm_num) (by norm_num),
    hpad 8 (by norm_num) (by norm_num), hpad 9 (by norm_num) (by norm_num), pack_gate hp,
    lookup_of_mem hl⟩

/-- The region of a point other than the identity. -/
def pointRegion (x y : Fp) : Region Fp where
  advice c _ := if c = 0 then x else y
  fixed _ _ := 0

/-- The region of a point satisfies the gate `witness non-identity point`, when its cells are
the coordinates of a point other than the identity. -/
theorem pointRegion_gate {x y : Fp} {Q : Point} (hQ : Q ≠ 0) (hq : (x, y) = coords Q) :
    Gate.«witness non-identity point» (pointRegion x y) 0 := by
  have h := onCurve_coords hQ
  rw [← hq] at h
  simp only [OnCurve] at h
  constructor
  show y * y - x * x * x - 5 = 0
  linear_combination h

/-- The additions region of `sinsemilla_hash`: for symbol `i`, row `2 * i` holds its
generator and the accumulator, and row `2 * i + 1` the accumulator and their sum. Advice
column 5 holds the product of the differences on the even rows, and advice column 6 its
inverse. -/
def additionsRegion (gen acc sum : ℕ → Fp × Fp) (d : ℕ → Fp) (inv : Fp) : Region Fp where
  advice c o :=
    if o.toNat % 2 = 0 then
      if c = 0 then (gen (o.toNat / 2)).1 else if c = 1 then (gen (o.toNat / 2)).2
      else if c = 2 then (acc (o.toNat / 2)).1 else if c = 3 then (acc (o.toNat / 2)).2
      else if c = 5 then d (o.toNat / 2) else inv
    else
      if c = 0 then (acc (o.toNat / 2)).1 else if c = 1 then (acc (o.toNat / 2)).2
      else if c = 2 then (sum (o.toNat / 2)).1 else (sum (o.toNat / 2)).2
  fixed _ _ := 0

variable {gen acc sum : ℕ → Fp × Fp} {d : ℕ → Fp} {inv : Fp}

/-- The first addition of a symbol, on an even row. -/
theorem additions_first (o : ℤ) (ho : 0 ≤ o) (he : o.toNat % 2 = 0)
    (h : AddIncomplete.Constraints (gen (o.toNat / 2)) (acc (o.toNat / 2)) (sum (o.toNat / 2))) :
    Gate.«incomplete addition» (additionsRegion gen acc sum d inv) o := by
  have a1 : (o + 1).toNat % 2 = 1 := by omega
  have a2 : (o + 1).toNat / 2 = o.toNat / 2 := by omega
  constructor
  · simp only [additionsRegion, he, a1, a2]
    simp only [reduceIte, OfNat.ofNat_ne_zero, OfNat.ofNat_ne_one, one_ne_zero]
    exact h.x_r
  · simp only [additionsRegion, he, a1, a2]
    simp only [reduceIte, OfNat.ofNat_ne_zero, OfNat.ofNat_ne_one, one_ne_zero]
    exact h.y_r

/-- The second addition of a symbol, on an odd row. -/
theorem additions_second (o : ℤ) (ho : 0 ≤ o) (he : o.toNat % 2 = 1)
    (h : AddIncomplete.Constraints (acc (o.toNat / 2)) (sum (o.toNat / 2))
      (acc (o.toNat / 2 + 1))) :
    Gate.«incomplete addition» (additionsRegion gen acc sum d inv) o := by
  have a1 : (o + 1).toNat % 2 = 0 := by omega
  have a2 : (o + 1).toNat / 2 = o.toNat / 2 + 1 := by omega
  constructor
  · simp only [additionsRegion, he, a1, a2]
    simp only [reduceIte, OfNat.ofNat_ne_zero, OfNat.ofNat_ne_one, one_ne_zero]
    exact h.x_r
  · simp only [additionsRegion, he, a1, a2]
    simp only [reduceIte, OfNat.ofNat_ne_zero, OfNat.ofNat_ne_one, one_ne_zero]
    exact h.y_r

/-- The product of the differences of a symbol, on its even row. -/
theorem additions_differences (o : ℤ) (ho : 0 ≤ o) (he : o.toNat % 2 = 0)
    (h : d (o.toNat / 2 + 1) - d (o.toNat / 2)
        * ((gen (o.toNat / 2)).1 - (acc (o.toNat / 2)).1)
        * ((acc (o.toNat / 2)).1 - (sum (o.toNat / 2)).1) = 0) :
    Gate.«Sinsemilla addend differences» (additionsRegion gen acc sum d inv) o := by
  have a1 : (o + 1).toNat % 2 = 1 := by omega
  have a2 : (o + 1).toNat / 2 = o.toNat / 2 := by omega
  have b1 : (o + 2).toNat % 2 = 0 := by omega
  have b2 : (o + 2).toNat / 2 = o.toNat / 2 + 1 := by omega
  constructor
  simp only [additionsRegion, he, a1, a2, b1, b2]
  simp only [reduceIte, OfNat.ofNat_ne_zero, OfNat.ofNat_ne_one, one_ne_zero]
  exact h

/-- The last product of the differences is not zero. -/
theorem additions_nonzero (o : ℤ) (he : o.toNat % 2 = 0) (h : d (o.toNat / 2) * inv - 1 = 0) :
    Gate.«Sinsemilla differences are nonzero» (additionsRegion gen acc sum d inv) o := by
  constructor
  simp only [additionsRegion, he]
  simp only [reduceIte, OfNat.ofNat_ne_zero, OfNat.ofNat_ne_one]
  exact h

/-- The bit cell of bit `i` of a message of `n` bits. -/
theorem symbolBit_div_mod {n : ℕ} (bit : ℕ → Fp) {i : ℕ} (hi : i < n) :
    SinsemillaHash.symbolBit n bit (i / 10) (i % 10) = bit i := by
  have e : 10 * (i / 10) + i % 10 = i := Nat.div_add_mod i 10
  simp only [SinsemillaHash.symbolBit, e, ite_eq_left hi]

/-- The constraints of `sinsemilla_hash` with the coordinates of the initial point in
the first cells of the accumulator. -/
theorem withInitial {T : List (Fp × Fp × Fp × Fp)} {Q : Point} {c : ℕ} {k : ℕ → ℕ → Fp}
    {word : ℕ → Fp} {qr : Fp × Fp} (hq : qr = coords Q)
    (h : SinsemillaHash.Constraints T Q c k word gen acc sum d inv) :
    SinsemillaHash.Constraints T Q c k word gen (fun i => if i = 0 then qr else acc i) sum d
      inv := by
  have e : (fun i => if i = 0 then qr else acc i) = acc := by
    funext i
    split_ifs with hi
    · rw [hi, hq, h.init]
    · rfl
  rw [e]
  exact h

/-- The tactic that proves a shape of the additions region from the constraints `h` of
`sinsemilla_hash`. -/
local macro "additions_shape " h:term : tactic =>
  `(tactic| (
    constructor
    all_goals first
      | exact rfl
      | exact ($h).product
      | exact additions_first _ (by decide) (by decide) (($h).first _ (by decide))
      | exact additions_second _ (by decide) (by decide) (($h).second _ (by decide))
      | exact additions_differences _ (by decide) (by decide) (($h).differences _ (by decide))
      | exact additions_nonzero _ (by decide) ($h).nonzero))

/-- The region of the additions of a Sinsemilla hash of 51 words satisfies the shape
`Sinsemilla additions`, when its cells satisfy the constraints of the hash. -/
theorem additionsRegion_shape51 {T : List (Fp × Fp × Fp × Fp)} {Q : Point} {k : ℕ → ℕ → Fp}
    {word : ℕ → Fp} (h : SinsemillaHash.Constraints T Q 51 k word gen acc sum d inv) :
    Shape.«Sinsemilla additions» (additionsRegion gen acc sum d inv) := by
  additions_shape h

/-- The region of the additions of a Sinsemilla hash of 109 words satisfies the shape
`Sinsemilla additions #1`, when its cells satisfy the constraints of the hash. -/
theorem additionsRegion_shape109 {T : List (Fp × Fp × Fp × Fp)} {Q : Point} {k : ℕ → ℕ → Fp}
    {word : ℕ → Fp} (h : SinsemillaHash.Constraints T Q 109 k word gen acc sum d inv) :
    Shape.«Sinsemilla additions #1» (additionsRegion gen acc sum d inv) := by
  additions_shape h

end CompleteCurveChip

open CompleteCurveChip

end Orchard.Circuit.IronwoodRecovery
