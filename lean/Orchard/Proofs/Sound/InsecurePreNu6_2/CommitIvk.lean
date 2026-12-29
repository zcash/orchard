-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/CommitIvk.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.CommitIvkChip
public import Orchard.Proofs.Sound.InsecurePreNu6_2.MulFixedFullWidth
public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Orchard.Proofs.Gadgets.Merkle
public import Halo2.Gadgets.Sinsemilla.Commit

/-!
# CommitIvk in the `InsecurePreNu6_2` circuit

The circuit computes `ivk = Extract(SinsemillaHashToPoint(ak ‖ nk) + [rivk] R)` in its
namespace `CommitIvk`. The regions `a` to `d = d_0 || d_1` witness the message pieces
and range-check `b_0`, `b_2`, and `d_0`. The namespace `Hash ak||nk` commits to the
pieces: its region `M` hashes them, its namespace `[r] R` multiplies the randomness
base by the 85 declared windows of `rivk`, and its region `M + [r] R` adds the two
points; the declared value `ivk` is the `x` cell of the result (`commit_ivk_ivk`). The regions
`ak canonicity` and `nk canonicity` decompose the two values that the canonicity
checks compare with `t_P`, and the region `Assign cells used in canonicity gate` holds
the gate `CommitIvk canonicity check`, which ties the pieces to its cells `ak` (a copy
of the `x`-coordinate of the declared point `ak`) and `nk`, and forces the bits hashed
to be their canonical encodings.

`commit_ivk_contract` is the contract of the gadget
(`Orchard.Proofs.Gadgets.CommitIvk.Contract`) for the namespace, by
`Namespace.«CommitIvk».contract`, given the contract of the fixed-base multiplication.
`ivk_computed` is the field `ivkComputed` of `Orchard.Proofs.Facts`, derived from that
contract and the contract of the multiplication
(`Component.«ecc.mul_fixed.full_width #2».contract`). It takes two hypotheses that are
not about an assignment: `CommitIvkConsts` (`Constants.lean`), that the lookup table, the cells the
region `M` fixes, and the numbers the first region of `[r] R` fixes are the Sinsemilla
generators, `Q("z.cash:Orchard-CommitIvk-M")`, and a window table of the randomness
base of `params`; and that the group order annihilates every point. Its conclusion is
conditional on the commitment not being `⊥`, as the field is: the Sinsemilla chip
constrains nothing useful when the hash is `⊥`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed

/-! ## What the namespace computes -/

/-- The contract of `commit_ivk` for the namespace `CommitIvk` with cells `n`, given
the contract of the multiplication of the randomness base: over the cells `ak` and
`nk` of the region of the canonicity gate, the window cells of the first region of
`[r] R`, and the `x` cell of the result of the addition. -/
theorem commit_ivk_contract (params : Params) (consts : CommitIvkConsts params)
    {n : Namespace.«CommitIvk».Cells Fp} (h : Namespace.«CommitIvk».Constraints n)
    (hR : MulFixed.FullWidth.Contract params.commitIvkR
      (fun w : ℕ => n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (last window, complete addition)»)) :
    Gadgets.CommitIvk.Contract params.sinsemillaS params.commitIvkQ params.commitIvkR
      (Cell.«Assign cells used in canonicity gate».«ak» n.«Assign cells used in canonicity gate»)
      (Cell.«Assign cells used in canonicity gate».«nk» n.«Assign cells used in canonicity gate»)
      (fun w : ℕ => n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (w : ℤ))
      (Cell.«complete point addition».«x_r» n.«Hash ak||nk».«M + [r] R») :=
  Namespace.«CommitIvk».contract consts.table consts.commitIvkQ h hR

/-! ## The declared values -/

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The declared value `ivk` is the `x` cell of the result of the addition. -/
theorem commit_ivk_ivk :
    (view c instances).intermediate.ivk =
      Cell.«complete point addition».«x_r» c.«CommitIvk».«Hash ak||nk».«M + [r] R» := rfl

/-- The declared windows of `rivk` are the window cells of the first region of the
multiplication of the randomness base. -/
theorem commit_ivk_window (i : Fin 85) :
    (view c instances).witness.rivk[i] =
      c.«CommitIvk».«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (i.val : ℤ) :=
  cell_rivk c instances i

/-- CommitIvk: the declared value `ivk` is `Commit^ivk_rivk(ak, nk)` for the auxiliary
input that the witnesses hold, when that is not `⊥`. -/
theorem ivk_computed (params : Params) (consts : CommitIvkConsts params)
    (order : ∀ P : Point, Halo2.Gadgets.Pasta.q • P = 0) (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      ∀ ivk, commitIvk params aux.rivk (extract aux.ak) aux.nk = some ivk →
        (view c instances).intermediate.ivk = ivk := by
  intro aux hd ivk hivk
  have key := commit_ivk_contract params consts h.«CommitIvk»
    (Component.«ecc.mul_fixed.full_width #2».contract consts.commitIvkR (order _)
      h.«CommitIvk».«Hash ak||nk».«[r] R»)
  have hak : Cell.«witness non-identity point».«x» c.«witness ak_P» = extract aux.ak := by
    rw [extract, ← hd.ak]
    rfl
  have hnk : Cell.«load private».«load private» c.«witness nk» = aux.nk := hd.nk
  rw [h.«CommitIvk / Assign cells used in canonicity gate / ak»,
    h.«CommitIvk / Assign cells used in canonicity gate / nk», hak, hnk] at key
  rw [commitIvk] at hivk
  cases hC : Sinsemilla.commit params.sinsemillaS params.commitIvkQ params.commitIvkR aux.rivk
      (i2lebsp 255 (extract aux.ak).val ++ i2lebsp 255 aux.nk.val) with
  | none =>
    rw [hC] at hivk
    exact absurd hivk (by simp)
  | some C =>
    rw [hC, Option.map_some] at hivk
    obtain rfl := Option.some.inj hivk
    rw [commit_ivk_ivk]
    exact key.of_windows aux.rivk.isLt
      (fun w hw => by
        rw [← commit_ivk_window (c := c) (instances := instances) ⟨w, hw⟩]
        exact hd.rivk ⟨w, hw⟩)
      C hC

end Orchard.Circuit.InsecurePreNu6_2
