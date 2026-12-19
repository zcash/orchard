-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Merkle/HashLayer.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.Merkle.HashToPoint
public import Halo2.Gadgets.Utilities.CondSwap
public import Halo2.Gadgets.Sinsemilla.Merkle

/-!
# The conditional swap and the `hash_layer` of a level of the Merkle path

Each level of the Merkle path calls `CondSwapChip::swap` and then
`MerkleChip::hash_layer`. Levels 0 to 15 are laid out by the first Merkle chip, in the
advice columns 0 to 4 of the first Sinsemilla chip, and levels 16 to 31 by the second,
in the advice columns 5 to 9 of the second Sinsemilla chip.

- `Shape.«swap».contract` and `Shape.«swap #1».contract` prove the contract of the
  conditional swap from the `swap` region of each chip. The cells of a level on each
  chip are `Shape.«swap».levelCells` and `Shape.«swap #1».levelCells` of `Cells.lean`.
- `Decomposition` is the gate `Decomposition check` in the columns of a chip, and
  `Decomposition.chip1` and `Decomposition.chip2` derive it from the gate of each chip.
- `hash_layer_contract` proves the contract of `hash_layer` once, over the columns of
  a chip, from what the regions of one call state and the equalities between their
  cells. The `hash_to_point` region enters by its contract, and the message pieces
  enter as the values that the cells of both the hash and the decomposition are
  copies of.

`Levels.lean`, which `scripts/proofgen/merkle_gen.py` generates, applies
`hash_layer_contract` to each variant of the component `sinsemilla.merkle.hash_layer`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Orchard.Spec Orchard.Proofs
open Halo2.Gadgets.Sinsemilla.HashToPoint (Columns)
open Halo2.Gadgets.Sinsemilla.Merkle.CalculateRoot (LevelCells)

/-! ## The conditional swap -/

/-- A `swap` region of the first chip returns its pair in the order its flag, a bit,
selects. -/
theorem Shape.«swap».contract {r : Region Fp} (h : Shape.«swap» r) :
    CondSwap.Swap.Contract (Cell.«swap».«copy a» r) (Cell.«swap».«witness b» r)
      (Cell.«swap».«swap» r) (Cell.«swap».«a_swapped» r) (Cell.«swap».«b_swapped» r) :=
  let g := h.«a' = b ⋅ swap + a ⋅ (1-swap) @ 0»
  CondSwap.Swap.sound ⟨g.«a check», g.«b check», g.«swap is bool»⟩

/-- A `swap` region of the second chip returns its pair in the order its flag, a bit,
selects. -/
theorem Shape.«swap #1».contract {r : Region Fp} (h : Shape.«swap #1» r) :
    CondSwap.Swap.Contract (Cell.«swap #1».«copy a» r) (Cell.«swap #1».«witness b» r)
      (Cell.«swap #1».«swap» r) (Cell.«swap #1».«a_swapped» r)
      (Cell.«swap #1».«b_swapped» r) :=
  let g := h.«a' = b ⋅ swap + a ⋅ (1-swap) #1 @ 0»
  CondSwap.Swap.sound ⟨g.«a check», g.«b check», g.«swap is bool»⟩

/-! ## `hash_layer` -/

/-- The polynomials of the gate `Decomposition check` on the first row of a region,
in the columns of a chip. The row holds `a`, `b`, `c`, `left`, and `right`, and the
next `z1_a`, `z1_b`, `b_1`, `b_2`, and `l`. -/
structure Decomposition (k : Columns) (rd : Region Fp) : Prop where
  /-- `a = l + 2^10 z1_a`. -/
  l_check : rd.advice k.xA 0 - rd.advice k.xA 1 * 1024 - rd.advice k.lambda2 1 = 0
  /-- `left = z1_a + 2^240 (b - 2^10 z1_b + 2^10 b_1)`. -/
  left_check : rd.advice k.xA 1 +
      (rd.advice k.xP 0 - rd.advice k.xP 1 * 1024 + rd.advice k.z 1 * 1024) *
        ((2 ^ 240 : ℕ) : Fp) -
      rd.advice k.lambda1 0 = 0
  /-- `right = b_2 + 2^5 c`. -/
  right_check : rd.advice k.lambda1 1 + rd.advice k.z 0 * 32 - rd.advice k.lambda2 0 = 0
  /-- `z1_b = b_1 + 2^5 b_2`. -/
  b1_b2_check : rd.advice k.xP 1 - (rd.advice k.z 1 + rd.advice k.lambda1 1 * 32) = 0

/-- The gate of the first chip. -/
theorem Decomposition.chip1 {rd : Region Fp} (g : Gate.«Decomposition check» rd 0) :
    Decomposition SinsemillaChip1.chip rd :=
  ⟨g.«l_check», g.«left_check», g.«right_check», g.«b1_b2_check»⟩

/-- The gate of the second chip. -/
theorem Decomposition.chip2 {rd : Region Fp} (g : Gate.«Decomposition check #1» rd 0) :
    Decomposition SinsemillaChip2.chip rd :=
  ⟨g.«l_check», g.«left_check», g.«right_check», g.«b1_b2_check»⟩

/-- The regions of one `hash_layer` on a chip of columns `k`: the two `Range check 5
bits` regions (`r1` for `b_1`, `r2` for `b_2`), the `hash_to_point` region (`rh`) by
its contract, and the `Check piece decomposition` region (`rd`) with the level `l` that
it fixes, and the equalities that join them, each as the transcription states it. The
witnessed message pieces are `a`, `b`, and `c`. The inputs are the cells `left` and
`right` of the decomposition region, and the output is the `x`-coordinate of the
hash. -/
theorem hash_layer_contract {k : Columns} {r1 r2 rh rd : Region Fp} {a b c : Fp} {l : ℕ}
    (hl : l < 2 ^ 10) {S : ℕ → Point} {Q : Point}
    (hh : HashToPoint.Contract S Q
      [(rh.advice k.z 0, 25), (rh.advice k.z 25, 2), (rh.advice k.z 27, 25)]
      [(List.range' 0 25).map fun i : ℕ => rh.advice k.z (i : ℤ),
       (List.range' 25 2).map fun i : ℕ => rh.advice k.z (i : ℤ),
       (List.range' 27 25).map fun i : ℕ => rh.advice k.z (i : ℤ)]
      (rh.advice k.xA 52, rh.advice k.lambda1 52))
    (gd : Decomposition k rd) (hlc : rd.advice k.lambda2 1 = ((l : ℕ) : Fp))
    (h1 : Shape.«Range check 5 bits» r1) (h2 : Shape.«Range check 5 bits» r2)
    (ja : rh.advice k.z 0 = a) (jb : rh.advice k.z 25 = b) (jc : rh.advice k.z 27 = c)
    (ca : rd.advice k.xA 0 = a) (cb : rd.advice k.xP 0 = b) (cc : rd.advice k.z 0 = c)
    (jza : rd.advice k.xA 1 = rh.advice k.z 1) (jzb : rd.advice k.xP 1 = rh.advice k.z 26)
    (j1 : rd.advice k.z 1 = r1.advice 9 0) (j2 : rd.advice k.lambda1 1 = r2.advice 9 0) :
    Merkle.HashLayer.Contract S Q l (rd.advice k.lambda1 0) (rd.advice k.lambda2 0)
      (rh.advice k.xA 52) := by
  have lc := gd.l_check
  have lfc := gd.left_check
  have rc := gd.right_check
  have bc := gd.b1_b2_check
  rw [ca, ← ja, hlc] at lc
  rw [cb, ← jb, j1] at lfc
  rw [j2, cc, ← jc] at rc
  rw [j1, j2] at bc
  exact Merkle.HashLayer.sound (a := rh.advice k.z 0) (b := rh.advice k.z 25)
    (c := rh.advice k.z 27) (z1_a := rd.advice k.xA 1) (z1_b := rd.advice k.xP 1)
    (b1 := r1.advice 9 0) (b2 := r2.advice 9 0) hl
    ⟨hh, rfl, jza ▸ rfl, jzb ▸ rfl, Shape.«Range check 5 bits».below h1,
      Shape.«Range check 5 bits».below h2, lc, lfc, rc, bc⟩

end Orchard.Circuit.InsecurePreNu6_2
