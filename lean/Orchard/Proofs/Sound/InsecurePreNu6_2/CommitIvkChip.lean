-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/CommitIvkChip.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.CommitIvkRows
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Lookup
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Ecc
public import Orchard.Proofs.Sound.Gadgets.CommitIvk

/-!
# The CommitIvk gadget in the `InsecurePreNu6_2` circuit

`commit_ivk` of the Orchard circuit is the namespace `CommitIvk` of the circuit. Its
call of `CommitDomain::commit` is the namespace `Hash ak||nk`, of the component
`sinsemilla.commit`: the full-width fixed-base multiplication `[r] R`, the
`hash_to_point` of the message (the region `M`), and their complete addition (the
region `M + [r] R`).

- `Component.«sinsemilla.commit».contract` is the contract of `commit`
  (`Halo2.Gadgets.Sinsemilla.Commit.Contract`) over the component: from the shapes of
  the hash and of the addition and the equalities that join them and the
  multiplication, all of which the component states.
- `Namespace.«CommitIvk».contract` is the contract of the gadget
  (`Orchard.Proofs.Gadgets.CommitIvk.Contract`) over the namespace. The regions satisfy
  the constraints of the gadget by the contracts of the instructions that it calls
  (`commit`, the three short range checks of `b_0`, `b_2`, and `d_0`, and the two
  decompositions of `a + 2^130 - t_P` and `b_2 + 2^5 c + 2^140 - t_P` into 10-bit
  words) and the polynomials of the gate `CommitIvk canonicity check`. The equalities
  that join the regions are fields of the namespace.

The contract of the fixed-base multiplication,
`Halo2.Gadgets.Ecc.MulFixed.FullWidth.Contract`, is a hypothesis of both, stated over
the window cells of the first region of `[r] R` and the output cells of its second.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Sinsemilla Orchard.Proofs

/-- The call of `commit` of CommitIvk, the component `sinsemilla.commit` with cells
`n`: the hash of the message (`M`) and the addition (`M + [r] R`) by their shapes, and
the fixed-base multiplication `[r] R` by its contract over its window cells and the
cells of its output. The component states the equalities that copy the hash and the
blinding point into the addition. The pieces are the cells of `M` that the message
pieces are copied to, and the running sums are the cells of advice column 2 of `M`. -/
theorem Component.«sinsemilla.commit».contract {S : ℕ → Point} {Q R : Point}
    (tbl : HashToPoint.GeneratorTable S generatorTable)
    (hQ : coords Q =
      (2593820817260930114322133467408868473290945477826616247349533151445648376562,
       12214744946019415453501880094709511126888074367290315326445800415816181472958))
    {n : Component.«sinsemilla.commit».Cells Fp}
    (h : Component.«sinsemilla.commit».Constraints n)
    (hR : MulFixed.FullWidth.Contract R
      (fun w : ℕ =>
        n.«[r] R».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«[r] R».«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«[r] R».«Full-width fixed-base mul (last window, complete addition)»)) :
    Commit.Contract S Q R
      [(Cell.«hash_to_point #2».«z_0 (copy of message piece)» n.«M», 25),
       (Cell.«hash_to_point #2».«z_0 (copy of message piece) #1» n.«M», 1),
       (Cell.«hash_to_point #2».«z_0 (copy of message piece) #2» n.«M», 24),
       (Cell.«hash_to_point #2».«z_0 (copy of message piece) #3» n.«M», 1)]
      (fun w : ℕ =>
        n.«[r] R».«Full-width fixed-base mul (incomplete addition)».advice 4 (w : ℤ))
      [(List.range' 0 25).map fun i : ℕ => n.«M».advice 2 (i : ℤ),
       (List.range' 25 1).map fun i : ℕ => n.«M».advice 2 (i : ℤ),
       (List.range' 26 24).map fun i : ℕ => n.«M».advice 2 (i : ℤ),
       (List.range' 50 1).map fun i : ℕ => n.«M».advice 2 (i : ℤ)]
      (Cell.«complete point addition».«x_r» n.«M + [r] R»,
        Cell.«complete point addition».«y_r» n.«M + [r] R») := by
  have add := h.«M + [r] R».contract
  rw [h.«M + [r] R / x_p», h.«M + [r] R / y_p», h.«M + [r] R / x_q», h.«M + [r] R / y_q»]
    at add
  exact Commit.sound ⟨h.«M».contract tbl hQ, hR, add⟩

/-- The contract of `commit_ivk` over the namespace `CommitIvk` with cells `n`, given
the contract of the fixed-base multiplication `[r] R` of its commitment. The roles are
the cells `ak` and `nk` of the region of the canonicity gate, the window cells of the
first region of `[r] R`, and the `x` cell of the result of the addition. -/
theorem Namespace.«CommitIvk».contract {S : ℕ → Point} {Q R : Point}
    (tbl : HashToPoint.GeneratorTable S generatorTable)
    (hQ : coords Q =
      (2593820817260930114322133467408868473290945477826616247349533151445648376562,
       12214744946019415453501880094709511126888074367290315326445800415816181472958))
    {n : Namespace.«CommitIvk».Cells Fp} (h : Namespace.«CommitIvk».Constraints n)
    (hR : MulFixed.FullWidth.Contract R
      (fun w : ℕ => n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (w : ℤ))
      (Cell.«Full-width fixed-base mul (last window, complete addition)».«x_r»
          n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (last window, complete addition)»,
        Cell.«Full-width fixed-base mul (last window, complete addition)».«y_r»
          n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (last window, complete addition)»)) :
    Gadgets.CommitIvk.Contract S Q R
      (Cell.«Assign cells used in canonicity gate».«ak» n.«Assign cells used in canonicity gate»)
      (Cell.«Assign cells used in canonicity gate».«nk» n.«Assign cells used in canonicity gate»)
      (fun w : ℕ => n.«Hash ak||nk».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
        4 (w : ℤ))
      (Cell.«complete point addition».«x_r» n.«Hash ak||nk».«M + [r] R») := by
  have g := h.«Assign cells used in canonicity gate».«CommitIvk canonicity check @ 0»
  have commit := Component.«sinsemilla.commit».contract tbl hQ h.«Hash ak||nk» hR
  rw [h.«Hash ak||nk / M / z_0 (copy of message piece)»,
    h.«Hash ak||nk / M / z_0 (copy of message piece) #1»,
    h.«Hash ak||nk / M / z_0 (copy of message piece) #2»,
    h.«Hash ak||nk / M / z_0 (copy of message piece) #3»] at commit
  have bd :
      Cell.«Assign cells used in canonicity gate».«b» n.«Assign cells used in canonicity gate» -
      (Cell.«Assign cells used in canonicity gate».«b_0» n.«Assign cells used in canonicity gate» +
        Cell.«Assign cells used in canonicity gate».«Witness b_1»
          n.«Assign cells used in canonicity gate» * 16 +
        Cell.«Assign cells used in canonicity gate».«b_2» n.«Assign cells used in canonicity gate» *
          32) = 0 := g.«b_decomposition_check»
  have dd :
      Cell.«Assign cells used in canonicity gate».«d» n.«Assign cells used in canonicity gate» -
      (Cell.«Assign cells used in canonicity gate».«d_0» n.«Assign cells used in canonicity gate» +
        Cell.«Assign cells used in canonicity gate».«Witness d_1»
          n.«Assign cells used in canonicity gate» * 512) = 0 := g.«d_decomposition_check»
  have akd :
      Cell.«Assign cells used in canonicity gate».«a» n.«Assign cells used in canonicity gate» +
      Cell.«Assign cells used in canonicity gate».«b_0» n.«Assign cells used in canonicity gate» *
        ((2 ^ 250 : ℕ) : Fp) +
      Cell.«Assign cells used in canonicity gate».«Witness b_1»
        n.«Assign cells used in canonicity gate» * ((2 ^ 254 : ℕ) : Fp) -
      Cell.«Assign cells used in canonicity gate».«ak» n.«Assign cells used in canonicity gate» =
        0 := g.«ak_decomposition_check»
  have nkd :
      Cell.«Assign cells used in canonicity gate».«b_2» n.«Assign cells used in canonicity gate» +
      Cell.«Assign cells used in canonicity gate».«c» n.«Assign cells used in canonicity gate» *
        32 +
      Cell.«Assign cells used in canonicity gate».«d_0» n.«Assign cells used in canonicity gate» *
        ((2 ^ 245 : ℕ) : Fp) +
      Cell.«Assign cells used in canonicity gate».«Witness d_1»
        n.«Assign cells used in canonicity gate» * ((2 ^ 254 : ℕ) : Fp) -
      Cell.«Assign cells used in canonicity gate».«nk» n.«Assign cells used in canonicity gate» =
        0 := g.«nk_decomposition_check»
  have b0c : Cell.«Assign cells used in canonicity gate».«Witness b_1»
        n.«Assign cells used in canonicity gate» *
      Cell.«Assign cells used in canonicity gate».«b_0» n.«Assign cells used in canonicity gate» =
        0 := g.«b0_canon_check»
  have z13a : Cell.«Assign cells used in canonicity gate».«Witness b_1»
        n.«Assign cells used in canonicity gate» *
      Cell.«Assign cells used in canonicity gate».«z13_a» n.«Assign cells used in canonicity gate» =
        0 := g.«z13_a_check»
  have ap :
      Cell.«Assign cells used in canonicity gate».«a» n.«Assign cells used in canonicity gate» +
      ((2 ^ 130 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) -
      Cell.«Assign cells used in canonicity gate».«a_prime»
        n.«Assign cells used in canonicity gate» = 0 := g.«a_prime_check»
  have zap : Cell.«Assign cells used in canonicity gate».«Witness b_1»
        n.«Assign cells used in canonicity gate» *
      Cell.«Assign cells used in canonicity gate».«z13_a_prime»
        n.«Assign cells used in canonicity gate» = 0 := g.«z13_a_prime»
  have d0c : Cell.«Assign cells used in canonicity gate».«Witness d_1»
        n.«Assign cells used in canonicity gate» *
      Cell.«Assign cells used in canonicity gate».«d_0» n.«Assign cells used in canonicity gate» =
        0 := g.«c0_canon_check»
  have z13c : Cell.«Assign cells used in canonicity gate».«Witness d_1»
        n.«Assign cells used in canonicity gate» *
      Cell.«Assign cells used in canonicity gate».«z13_c» n.«Assign cells used in canonicity gate» =
        0 := g.«z13_c_check»
  have cp :
      Cell.«Assign cells used in canonicity gate».«b_2» n.«Assign cells used in canonicity gate» +
      Cell.«Assign cells used in canonicity gate».«c» n.«Assign cells used in canonicity gate» *
        32 +
      ((2 ^ 140 : ℕ) : Fp) - (-((2 ^ 254 : ℕ) : Fp)) -
      Cell.«Assign cells used in canonicity gate».«b2_c_prime»
        n.«Assign cells used in canonicity gate» = 0 := g.«b2_c_prime_check»
  have zcp : Cell.«Assign cells used in canonicity gate».«Witness d_1»
        n.«Assign cells used in canonicity gate» *
      Cell.«Assign cells used in canonicity gate».«z14_b2_c_prime»
        n.«Assign cells used in canonicity gate» = 0 := g.«z14_b2_c_prime»
  rw [h.«Assign cells used in canonicity gate / b», h.«Assign cells used in canonicity gate / b_0»,
    h.«Assign cells used in canonicity gate / b_2»] at bd
  rw [h.«Assign cells used in canonicity gate / d», h.«Assign cells used in canonicity gate / d_0»]
    at dd
  rw [h.«Assign cells used in canonicity gate / a», h.«Assign cells used in canonicity gate / b_0»]
    at akd
  rw [h.«Assign cells used in canonicity gate / b_2», h.«Assign cells used in canonicity gate / c»,
    h.«Assign cells used in canonicity gate / d_0»] at nkd
  rw [h.«Assign cells used in canonicity gate / b_0»] at b0c
  rw [h.«Assign cells used in canonicity gate / z13_a»] at z13a
  rw [h.«Assign cells used in canonicity gate / a»,
    h.«Assign cells used in canonicity gate / a_prime»] at ap
  rw [h.«Assign cells used in canonicity gate / z13_a_prime»] at zap
  rw [h.«Assign cells used in canonicity gate / d_0»] at d0c
  rw [h.«Assign cells used in canonicity gate / z13_c»] at z13c
  rw [h.«Assign cells used in canonicity gate / b_2», h.«Assign cells used in canonicity gate / c»,
    h.«Assign cells used in canonicity gate / b2_c_prime»] at cp
  rw [h.«Assign cells used in canonicity gate / z14_b2_c_prime»] at zcp
  exact Gadgets.CommitIvk.sound
    (z13_a := Cell.«hash_to_point #2».«z_13» n.«Hash ak||nk».«M»)
    (z13_c := Cell.«hash_to_point #2».«z_13 #1» n.«Hash ak||nk».«M»)
    (za' := rangeCells n.«ak canonicity») (zbc' := rangeCells n.«nk canonicity»)
    { commit_contract := commit
      ivk := rfl
      z13_a_copy := rfl
      z13_c_copy := rfl
      b0_range := h.«b_0».contract
      b2_range := h.«b_2».contract
      d0_range := h.«d_0».contract
      a_prime_range := h.«ak canonicity».contract
      b2_c_prime_range := h.«nk canonicity».contract
      b1_bool_check := g.«b1_bool_check»
      d1_bool_check := g.«d1_bool_check»
      b_decomposition_check := bd
      d_decomposition_check := dd
      ak_decomposition_check := akd
      nk_decomposition_check := nkd
      b0_canon_check := b0c
      z13_a_check := z13a
      a_prime_check := ap
      z13_a_prime := zap
      c0_canon_check := d0c
      z13_c_check := z13c
      b2_c_prime_check := cp
      z14_b2_c_prime := zcp }

end Orchard.Circuit.InsecurePreNu6_2
