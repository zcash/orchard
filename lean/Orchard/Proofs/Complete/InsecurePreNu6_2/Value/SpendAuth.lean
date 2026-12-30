-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/SpendAuth.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.FullWidth

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: `[alpha] SpendAuthG`

The namespace `[alpha] SpendAuthG` of the circuit is a full-width multiplication of
the spend authorization base, the component `ecc.mul_fixed.full_width #1`.

`spendAuth_complete` gives cells of the namespace for every `alpha` below `2^255`.
There is no exceptional case. `SpendAuthInterface` states the cells that the rest of
the circuit reads: the windows of `alpha`, which are the declared value `alpha`, and
the result, which the region `rk` of the circuit copies as the first operand of its
addition.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs.Gadgets.MulFixed

/-- What the cells of the namespace `[alpha] SpendAuthG` hold, for the randomizer
`alpha`. -/
structure SpendAuthInterface (params : Params) (alpha : ℕ)
    (c : Component.«ecc.mul_fixed.full_width #1».Cells Fp) : Prop where
  /-- The window cells are the digits of `alpha` in radix 8. -/
  windows : ∀ w : ℕ, w < 85 →
    c.«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ)
      = ((alpha / 8 ^ w % 8 : ℕ) : Fp)
  /-- The result cells hold `[alpha] 𝒢`. -/
  result :
    (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
        c.«Full-width fixed-base mul (last window, complete addition)»,
      Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
        c.«Full-width fixed-base mul (last window, complete addition)»)
      = coords (alpha • params.spendAuthG)

/-- The namespace `[alpha] SpendAuthG` is satisfiable for every `alpha` below `2^255`.
There is no exceptional case. -/
theorem spendAuth_complete {params : Params}
    (consts : IsWindowTable 84 params.spendAuthG spendAuthGTable)
    (order : ∀ P : Point, q • P = 0) {alpha : ℕ} (halpha : alpha < 2 ^ 255) :
    ∃ cells : Component.«ecc.mul_fixed.full_width #1».Cells Fp,
      Component.«ecc.mul_fixed.full_width #1».Constraints cells
        ∧ SpendAuthInterface params alpha cells := by
  obtain ⟨x, y, u, ax, ay, lam, a, beta, gamma, delta, h⟩ :=
    FullWidth.complete (k := fun w => ((alpha / 8 ^ w % 8 : ℕ) : Fp)) consts (order _)
      ⟨alpha, halpha, fun _ _ => rfl, rfl⟩
  exact ⟨_, Value.spendAuthG_constraints h, fun _ _ => rfl, rfl⟩

end Orchard.Circuit.InsecurePreNu6_2
