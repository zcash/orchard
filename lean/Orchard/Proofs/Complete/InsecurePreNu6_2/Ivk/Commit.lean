-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Ivk/Commit.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Ivk.Regions
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Ivk.CommitHashRegion
public import Orchard.Proofs.Complete.Gadgets.CommitIvk
public import Orchard.Proofs.InsecurePreNu6_2.Constants
import Mathlib.Tactic.LinearCombination

/-!
# The namespace `CommitIvk` is satisfiable

The converse of `Orchard/Proofs/Sound/InsecurePreNu6_2/CommitIvk.lean`: cells that satisfy
the gates of the CommitIvk gadget (`Orchard.Proofs.Gadgets.CommitIvk.Gates`) make the
namespace `CommitIvk` of the circuit, and for every `ak`, `nk`, and `rivk` whose
commitment is not `⊥` the namespace has cells that satisfy it, with `ak` and `nk` in the
cells that the circuit copies them into, the digits of `rivk` in the window cells, and
`Commit^ivk_rivk(ak, nk)` in the output cell (`commitIvk_complete`).

In the namespace `Ivk`, `commitCells` is the component `sinsemilla.commit`, with the
`hash_to_point` region of `CommitHashRegion.lean`, and `commitIvkCells` is the
namespace. Their regions are those of `Ivk/Regions.lean` and of the shared
`Orchard/Proofs/Complete/InsecurePreNu6_2/Regions.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Ecc.MulFixed (tableCoeff tableZ IsWindowTable)
open Orchard.Proofs.Gadgets Orchard.Proofs.Gadgets.MulFixed

namespace Ivk
open Regions

/-! ## The commitment -/

/-- The cells of the component `sinsemilla.commit`, for the cells `w` that the
instruction witnesses, the window cells `k` of the scalar, and the cells `out` of the
commitment: the two regions of the fixed-base multiplication `[r] R`, the
`hash_to_point` region `M` of the message, and the region of the final addition. -/
def commitCells (w : Sinsemilla.Commit.Cells) (k : ℕ → Fp) (out : Fp × Fp) :
    Component.«sinsemilla.commit».Cells Fp where
  «[r] R» :=
    { «Full-width fixed-base mul (incomplete addition)» :=
        windowRowsRegion commitIvkRTable w.mul_x w.mul_y w.mul_ax w.mul_ay k w.mul_u
      «Full-width fixed-base mul (last window, complete addition)» :=
        addRegion (w.mul_x 84, w.mul_y 84) (w.mul_ax 84, w.mul_ay 84) (w.blind.1, w.blind.2)
          w.mul_lam w.mul_alpha w.mul_beta w.mul_gamma w.mul_delta }
  «M» := CommitHash.region w.xa w.xp w.lambda1 w.lambda2 w.z w.q
  «M + [r] R» := addRegion w.add_p w.add_q out w.lam w.alpha w.beta w.gamma w.delta

/-- Cells that satisfy the gates of `commit`, for a message of pieces of 25, 1, 24, and
1 words, the window table `commitIvkRTable`, and the `Q` whose coordinates the shape of
`M` fixes, make the component `sinsemilla.commit`. -/
theorem commitCells_constraints {w : Sinsemilla.Commit.Cells} {k : ℕ → Fp} {out : Fp × Fp}
    {a b c d : Fp}
    (g : Sinsemilla.Commit.Gates generatorTable (tableCoeff commitIvkRTable)
      (tableZ commitIvkRTable)
      2593820817260930114322133467408868473290945477826616247349533151445648376562
      12214744946019415453501880094709511126888074367290315326445800415816181472958
      [(a, 25), (b, 1), (c, 24), (d, 1)] k out w) :
    Component.«sinsemilla.commit».Constraints (commitCells w k out) where
  «[r] R» :=
    { «Full-width fixed-base mul (incomplete addition)» :=
        blindRegion_shape g.blind.rows g.blind.range
      «Full-width fixed-base mul (last window, complete addition)» :=
        addRegion_lastWindow g.blind.add
      «Full-width fixed-base mul (last window, complete addition) / x_p» := rfl
      «Full-width fixed-base mul (last window, complete addition) / y_p» := rfl
      «Full-width fixed-base mul (last window, complete addition) / x_q» := rfl
      «Full-width fixed-base mul (last window, complete addition) / y_q» := rfl }
  «M» := CommitHash.region_shape g.hash
  «M + [r] R» := addRegion_shape g.add
  «M + [r] R / x_p» := congrArg Prod.fst g.add_p_copy
  «M + [r] R / y_p» := congrArg Prod.snd g.add_p_copy
  «M + [r] R / x_q» := congrArg Prod.fst g.add_q_copy
  «M + [r] R / y_q» := congrArg Prod.snd g.add_q_copy

/-! ## The namespace -/

/-- The cells of the namespace `CommitIvk`, for `ak`, `nk`, the window cells `k` of
`rivk`, and the cells `w` of the gadget: the message pieces and the sub-pieces `b_0`,
`b_2`, and `d_0` with their range checks, the commitment, the range checks of `a'` and
`b2_c'`, and the cells of the canonicity gate. -/
def commitIvkCells (ak nk : Fp) (k : ℕ → Fp) (w : CommitIvk.Cells) :
    Namespace.«CommitIvk».Cells Fp where
  «a» := Chip1.pieceRegion w.a
  «b_0» := shortRegion w.b0 w.b0_shifted w.b0_inv
  «b_2» := shortRegion w.b2 w.b2_shifted w.b2_inv
  «b = b_0 || b_1 || b_2» := Chip1.pieceRegion w.b
  «c» := Chip1.pieceRegion w.c
  «d_0» := shortRegion w.d0 w.d0_shifted w.d0_inv
  «d = d_0 || d_1» := Chip1.pieceRegion w.d
  «Hash ak||nk» := commitCells w.commit k w.out
  «ak canonicity» := runningSumRegion w.za'
  «nk canonicity» := runningSumRegion w.zbc'
  «Assign cells used in canonicity gate» := canonicityRegion ak nk w

/-- Cells that satisfy the gates of the gadget, for the lookup table of the circuit,
the window table `commitIvkRTable`, and the `Q` whose coordinates the shape of `M`
fixes, make the namespace `CommitIvk`. -/
theorem commitIvkCells_constraints {ak nk : Fp} {k : ℕ → Fp} {ivk : Fp} {w : CommitIvk.Cells}
    (g : CommitIvk.Gates generatorTable (tableCoeff commitIvkRTable) (tableZ commitIvkRTable)
      2593820817260930114322133467408868473290945477826616247349533151445648376562
      12214744946019415453501880094709511126888074367290315326445800415816181472958
      ak nk k ivk w) :
    Namespace.«CommitIvk».Constraints (commitIvkCells ak nk k w) where
  «a» := ⟨⟩
  «b_0» := shortRegion_shape4 g.b0_range
  «b_2» := shortRegion_shape5 g.b2_range
  «b = b_0 || b_1 || b_2» := ⟨⟩
  «c» := ⟨⟩
  «d_0» := shortRegion_shape9 g.d0_range
  «d = d_0 || d_1» := ⟨⟩
  «Hash ak||nk» := commitCells_constraints g.commit
  «ak canonicity» := runningSumRegion_shape13 g.a_prime_range
  «nk canonicity» := runningSumRegion_shape14 g.b2_c_prime_range
  «Assign cells used in canonicity gate» := canonicityRegion_shape g
  «Hash ak||nk / M / z_0 (copy of message piece)» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 0 (0, 0)).1) g.commit.pieces_copy
  «Hash ak||nk / M / z_0 (copy of message piece) #1» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 1 (0, 0)).1) g.commit.pieces_copy
  «Hash ak||nk / M / z_0 (copy of message piece) #2» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 2 (0, 0)).1) g.commit.pieces_copy
  «Hash ak||nk / M / z_0 (copy of message piece) #3» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 3 (0, 0)).1) g.commit.pieces_copy
  «Assign cells used in canonicity gate / a» := Eq.refl w.a
  «Assign cells used in canonicity gate / b» := Eq.refl w.b
  «Assign cells used in canonicity gate / b_0» := Eq.refl w.b0
  «Assign cells used in canonicity gate / b_2» := Eq.refl w.b2
  «Assign cells used in canonicity gate / z13_a» := Eq.refl (w.commit.z 13)
  «Assign cells used in canonicity gate / a_prime» := g.a_prime_range.copy.symm
  «Assign cells used in canonicity gate / z13_a_prime» := Eq.refl (w.za' 13)
  «Assign cells used in canonicity gate / c» := Eq.refl w.c
  «Assign cells used in canonicity gate / d» := Eq.refl w.d
  «Assign cells used in canonicity gate / d_0» := Eq.refl w.d0
  «Assign cells used in canonicity gate / z13_c» := Eq.refl (w.commit.z 39)
  «Assign cells used in canonicity gate / b2_c_prime» := g.b2_c_prime_range.copy.symm
  «Assign cells used in canonicity gate / z14_b2_c_prime» := Eq.refl (w.zbc' 14)

end Ivk

/-! ## The interface of the namespace -/

/-- What the cells of the namespace `CommitIvk` hold, for `ak`, `nk`, the randomness
`rivk`, and the commitment `ivk`: the two cells that the circuit copies `ak` and `nk`
into hold them, the 85 window cells of `[r] R` hold the digits of `rivk` in radix 8, and
the `x` cell of the result of the final addition, which is the declared `ivk` and which
the circuit copies into `[ivk] g_d_old`, holds `ivk`. -/
structure CommitIvkInterface (ak nk : Fp) (rivk : ℕ) (ivk : Fp)
    (n : Namespace.«CommitIvk».Cells Fp) : Prop where
  ak :
    Cell.«Assign cells used in canonicity gate».«ak» n.«Assign cells used in canonicity gate»
      = ak
  nk :
    Cell.«Assign cells used in canonicity gate».«nk» n.«Assign cells used in canonicity gate»
      = nk
  rivk : ∀ w : ℕ, w < 85 →
    n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ)
      = ((rivk / 8 ^ w % 8 : ℕ) : Fp)
  ivk : Cell.«complete point addition».«x_r» n.«Hash ak||nk».«M + [r] R» = ivk

/-- The namespace `CommitIvk` is satisfiable for every `ak` and `nk` and every
randomness `rivk` below `2^255` whose commitment is not `⊥`: the commitment is some
`ivk`, and there are cells of the namespace that satisfy it and hold `ak`, `nk`, the
digits of `rivk`, and `ivk`. The constants are those of `params`, and the randomness
base has the order of the group. That the commitment is not `⊥` is the one exceptional
case, as `NoExceptionalCase.commitIvk` gives it. -/
theorem commitIvk_complete_of_ne_none {params : Orchard.Spec.Params}
    (consts : CommitIvkConsts params) (order : q • params.commitIvkR = 0) (ak nk : Fp)
    {rivk : ℕ} (hrivk : rivk < 2 ^ 255)
    (h : Orchard.Spec.commitIvk params rivk ak nk ≠ none) :
    ∃ ivk : Fp, Orchard.Spec.commitIvk params rivk ak nk = some ivk ∧
      ∃ n : Namespace.«CommitIvk».Cells Fp,
        Namespace.«CommitIvk».Constraints n ∧ CommitIvkInterface ak nk rivk ivk n := by
  obtain ⟨ivk, hivk, w, g⟩ :=
    CommitIvk.complete_of_ne_none (k := fun w => ((rivk / 8 ^ w % 8 : ℕ) : Fp))
      (fullGeneratorTable consts.table) consts.commitIvkR order hrivk (fun _ _ => rfl) h
  rw [consts.commitIvkQ] at g
  exact ⟨ivk, hivk, Ivk.commitIvkCells ak nk _ w, Ivk.commitIvkCells_constraints g,
    { ak := Eq.refl ak
      nk := Eq.refl nk
      rivk := fun _ _ => rfl
      ivk := g.ivk.symm }⟩

/-- `commitIvk_complete_of_ne_none` for the `ivk` that the commitment is: the namespace
`CommitIvk` has cells that satisfy it and hold `ak`, `nk`, the digits of `rivk`, and
`ivk`. -/
theorem commitIvk_complete {params : Orchard.Spec.Params}
    (consts : CommitIvkConsts params) (order : q • params.commitIvkR = 0) (ak nk : Fp)
    {rivk : ℕ} (hrivk : rivk < 2 ^ 255) {ivk : Fp}
    (h : Orchard.Spec.commitIvk params rivk ak nk = some ivk) :
    ∃ n : Namespace.«CommitIvk».Cells Fp,
      Namespace.«CommitIvk».Constraints n ∧ CommitIvkInterface ak nk rivk ivk n := by
  obtain ⟨ivk', hivk, n, hn, hi⟩ :=
    commitIvk_complete_of_ne_none consts order ak nk hrivk (by rw [h]; exact Option.some_ne_none _)
  obtain rfl : ivk = ivk' := Option.some.inj (h.symm.trans hivk)
  exact ⟨n, hn, hi⟩

end Orchard.Circuit.InsecurePreNu6_2
