-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Merkle/HashToPoint.lean by scripts/proofgen/replay.py. Do not edit.
module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Lookup
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Ecc
public import Orchard.Proofs.Sound.InsecurePreNu6_2.SinsemillaChip
public import Orchard.Proofs.Gadgets.Merkle
public import Halo2.Gadgets.Sinsemilla.Commit

/-!
# The `hash_to_point` regions of the Merkle path

Each level of the Merkle path hashes a message of three pieces, of 25, 2, and 25
words, with `Q("z.cash:Orchard-MerkleCRH")`. Levels 0 to 15 are laid out by the first
Sinsemilla chip, in regions of the shape `hash_to_point`, and levels 16 to 31 by the
second, in regions of the shape `hash_to_point #1`. No other region of the circuit has
either shape.

What such a region establishes is proved in the library over the columns of any chip
(`Columns.constraints` of `Halo2.Gadgets.Sinsemilla.HashToPoint`). For each of the two
shapes, this module reads what that proof needs from the fields of the shape: `gates`
is the gate and the lookup of each of the 52 rows, `q_s2` is the fixed cell of each row
that marks the ends of the pieces, and `contract` is the `Contract` of `hash_to_point`
over the cells that the shape names, for the generators of `params`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Sinsemilla
open Halo2.Gadgets.Sinsemilla.HashToPoint Orchard.Spec Orchard.Proofs

variable {r : Region Fp}

/-- The point `Q` of the Merkle hash is not the identity, by its coordinates. -/
theorem merkleCRHQ_ne_zero {params : Params} (consts : MerkleConstants params) :
    params.merkleCRHQ ≠ 0 :=
  ne_zero_of_coords
    (x := 9991206725476878888751475603038274618448000607209514551456795194094072219296)
    (y := 24209798415301550423396126020228723009317736024280831393239261884225294625378)
    (by exact_mod_cast consts.merkleCRHQ) (by norm_num) (by norm_num [p])

/-! ## The shape `hash_to_point`, of the first chip -/

/-- The gate and the lookup of each of the 52 rows of a region of the shape. -/
theorem Shape.«hash_to_point».gates (h : Shape.«hash_to_point» r) : ∀ i : ℕ, i < 52 →
    SinsemillaChip1.chip.RowGate generatorTable r (i : ℤ) := by
  intro i hi
  interval_cases i
  each_field g := h "Sinsemilla gate @ " 0 "", lk := h "lookup1 @ " 0 "" =>
    exact SinsemillaChip1.rowGate (by decide) g lk

/-- The `q_s2` cell of each row holds the value of a message of pieces of 25, 2, and 25
words. -/
theorem Shape.«hash_to_point».q_s2 (h : Shape.«hash_to_point» r) : ∀ i : ℕ, i < 52 →
    r.fixed 12 (i : ℤ) = ((Columns.qOf [25, 2, 25] i : ℕ) : Fp) := by
  intro i hi
  interval_cases i
  exacts [
    h.«q_s2 = 1», h.«q_s2 = 1 #1», h.«q_s2 = 1 #2», h.«q_s2 = 1 #3», h.«q_s2 = 1 #4»,
    h.«q_s2 = 1 #5», h.«q_s2 = 1 #6», h.«q_s2 = 1 #7», h.«q_s2 = 1 #8», h.«q_s2 = 1 #9»,
    h.«q_s2 = 1 #10», h.«q_s2 = 1 #11», h.«q_s2 = 1 #12», h.«q_s2 = 1 #13», h.«q_s2 = 1 #14»,
    h.«q_s2 = 1 #15», h.«q_s2 = 1 #16», h.«q_s2 = 1 #17», h.«q_s2 = 1 #18», h.«q_s2 = 1 #19»,
    h.«q_s2 = 1 #20», h.«q_s2 = 1 #21», h.«q_s2 = 1 #22», h.«q_s2 = 1 #23», h.«q_s2 between pieces»,
    h.«q_s2 = 1 #24», h.«q_s2 between pieces #1», h.«q_s2 = 1 #25», h.«q_s2 = 1 #26»,
    h.«q_s2 = 1 #27», h.«q_s2 = 1 #28», h.«q_s2 = 1 #29», h.«q_s2 = 1 #30», h.«q_s2 = 1 #31»,
    h.«q_s2 = 1 #32», h.«q_s2 = 1 #33», h.«q_s2 = 1 #34», h.«q_s2 = 1 #35», h.«q_s2 = 1 #36»,
    h.«q_s2 = 1 #37», h.«q_s2 = 1 #38», h.«q_s2 = 1 #39», h.«q_s2 = 1 #40», h.«q_s2 = 1 #41»,
    h.«q_s2 = 1 #42», h.«q_s2 = 1 #43», h.«q_s2 = 1 #44», h.«q_s2 = 1 #45», h.«q_s2 = 1 #46»,
    h.«q_s2 = 1 #47», h.«q_s2 = 1 #48», h.«q_s2 for final piece»]

/-- A region of the shape establishes the contract of `hash_to_point` for the
generators of `params`, when the constants of the Merkle gadget are those of `params`.
The pieces are the cells that the message pieces are copied to, the running sums are
the cells of the column `z` on the rows of each piece, and the output is the final
accumulator. -/
theorem Shape.«hash_to_point».contract (h : Shape.«hash_to_point» r) {params : Params}
    (consts : MerkleConstants params) :
    HashToPoint.Contract params.sinsemillaS params.merkleCRHQ
      [(Cell.«hash_to_point».«z_0 (copy of message piece)» r, 25),
       (Cell.«hash_to_point».«z_0 (copy of message piece) #1» r, 2),
       (Cell.«hash_to_point».«z_0 (copy of message piece) #2» r, 25)]
      [(List.range' 0 25).map fun i : ℕ => r.advice 2 (i : ℤ),
       (List.range' 25 2).map fun i : ℕ => r.advice 2 (i : ℤ),
       (List.range' 27 25).map fun i : ℕ => r.advice 2 (i : ℤ)]
      (Cell.«hash_to_point».«x_a #51» r, Cell.«hash_to_point».«y_a» r) :=
  Columns.contract (k := SinsemillaChip1.chip) [25, 2, 25] (by decide) (by decide) consts.table
    (merkleCRHQ_ne_zero consts) h.«variable x_q» h.«fixed y_q»
    (SinsemillaChip1.initialYQ h.«Initial y_Q @ 0») consts.merkleCRHQ h.gates h.q_s2

/-! ## The shape `hash_to_point #1`, of the second chip -/

/-- The gate and the lookup of each of the 52 rows of a region of the shape. -/
theorem Shape.«hash_to_point #1».gates (h : Shape.«hash_to_point #1» r) : ∀ i : ℕ, i < 52 →
    SinsemillaChip2.chip.RowGate generatorTable r (i : ℤ) := by
  intro i hi
  interval_cases i
  each_field g := h "Sinsemilla gate #1 @ " 0 "", lk := h "lookup2 @ " 0 "" =>
    exact SinsemillaChip2.rowGate (by decide) g lk

/-- The `q_s2` cell of each row holds the value of a message of pieces of 25, 2, and 25
words. -/
theorem Shape.«hash_to_point #1».q_s2 (h : Shape.«hash_to_point #1» r) : ∀ i : ℕ, i < 52 →
    r.fixed 13 (i : ℤ) = ((Columns.qOf [25, 2, 25] i : ℕ) : Fp) := by
  intro i hi
  interval_cases i
  exacts [
    h.«q_s2 = 1», h.«q_s2 = 1 #1», h.«q_s2 = 1 #2», h.«q_s2 = 1 #3», h.«q_s2 = 1 #4»,
    h.«q_s2 = 1 #5», h.«q_s2 = 1 #6», h.«q_s2 = 1 #7», h.«q_s2 = 1 #8», h.«q_s2 = 1 #9»,
    h.«q_s2 = 1 #10», h.«q_s2 = 1 #11», h.«q_s2 = 1 #12», h.«q_s2 = 1 #13», h.«q_s2 = 1 #14»,
    h.«q_s2 = 1 #15», h.«q_s2 = 1 #16», h.«q_s2 = 1 #17», h.«q_s2 = 1 #18», h.«q_s2 = 1 #19»,
    h.«q_s2 = 1 #20», h.«q_s2 = 1 #21», h.«q_s2 = 1 #22», h.«q_s2 = 1 #23», h.«q_s2 between pieces»,
    h.«q_s2 = 1 #24», h.«q_s2 between pieces #1», h.«q_s2 = 1 #25», h.«q_s2 = 1 #26»,
    h.«q_s2 = 1 #27», h.«q_s2 = 1 #28», h.«q_s2 = 1 #29», h.«q_s2 = 1 #30», h.«q_s2 = 1 #31»,
    h.«q_s2 = 1 #32», h.«q_s2 = 1 #33», h.«q_s2 = 1 #34», h.«q_s2 = 1 #35», h.«q_s2 = 1 #36»,
    h.«q_s2 = 1 #37», h.«q_s2 = 1 #38», h.«q_s2 = 1 #39», h.«q_s2 = 1 #40», h.«q_s2 = 1 #41»,
    h.«q_s2 = 1 #42», h.«q_s2 = 1 #43», h.«q_s2 = 1 #44», h.«q_s2 = 1 #45», h.«q_s2 = 1 #46»,
    h.«q_s2 = 1 #47», h.«q_s2 = 1 #48», h.«q_s2 for final piece»]

/-- A region of the shape establishes the contract of `hash_to_point` for the
generators of `params`, when the constants of the Merkle gadget are those of `params`.
The pieces are the cells that the message pieces are copied to, the running sums are
the cells of the column `z` on the rows of each piece, and the output is the final
accumulator. -/
theorem Shape.«hash_to_point #1».contract (h : Shape.«hash_to_point #1» r) {params : Params}
    (consts : MerkleConstants params) :
    HashToPoint.Contract params.sinsemillaS params.merkleCRHQ
      [(Cell.«hash_to_point #1».«z_0 (copy of message piece)» r, 25),
       (Cell.«hash_to_point #1».«z_0 (copy of message piece) #1» r, 2),
       (Cell.«hash_to_point #1».«z_0 (copy of message piece) #2» r, 25)]
      [(List.range' 0 25).map fun i : ℕ => r.advice 7 (i : ℤ),
       (List.range' 25 2).map fun i : ℕ => r.advice 7 (i : ℤ),
       (List.range' 27 25).map fun i : ℕ => r.advice 7 (i : ℤ)]
      (Cell.«hash_to_point #1».«x_a #51» r, Cell.«hash_to_point #1».«y_a» r) :=
  Columns.contract (k := SinsemillaChip2.chip) [25, 2, 25] (by decide) (by decide) consts.table
    (merkleCRHQ_ne_zero consts) h.«variable x_q» h.«fixed y_q»
    (SinsemillaChip2.initialYQ h.«Initial y_Q #1 @ 0») consts.merkleCRHQ h.gates h.q_s2

end Orchard.Circuit.InsecurePreNu6_2
