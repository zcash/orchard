-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Poseidon.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.Poseidon.Permute

/-!
# The circuit computes the Poseidon hash of the nullifier derivation

`Hash::init` lays out the "initial state" region, and `Hash::hash` is the component
`poseidon.hash`: the "add input" region and the "permute state" region, for the domain
`ConstantLength<2>`. Their gates and constants are assembled into
`Halo2.Gadgets.Poseidon.Hash.Constraints`, from which the library concludes
`Hash.Contract`: the output cell is the hash of the two message cells.

`Component.«poseidon.hash».contract` is the contract of the instruction, stated once
over the component: from the shape of the "initial state" region, the constraints of
the component, and the equalities that load the initial state into it. The namespace
of the nullifier derivation provides those (`….hash_contract`), and its region after
the hash adds a summand to the output of the hash, which is the scalar of the
fixed-base multiplication that follows (`….scalar`).
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Poseidon
open Halo2.Gadgets.Pasta (Fp)

/-- The contract of `Hash::hash` for one call of the component `poseidon.hash`, whose
cells are `n`, and the "initial state" region `ri` that `Hash::init` laid out before it,
where the state that the input is added to is the initial state. The component states
that the state that is permuted is the output of the addition. The message is the input
cells of the "add input" region, and the output is word 0 of the last state of the
permutation. -/
theorem Component.«poseidon.hash».contract {ri : Region Fp}
    {n : Component.«poseidon.hash».Cells Fp}
    (hi : Shape.«initial state for domain ConstantLength<2>» ri)
    (hn : Component.«poseidon.hash».Constraints n)
    (s0 : Cell.«add input for domain ConstantLength<2>».«load state_0»
        n.«add input for domain ConstantLength<2>» =
      Cell.«initial state for domain ConstantLength<2>».«state_0» ri)
    (s1 : Cell.«add input for domain ConstantLength<2>».«load state_1»
        n.«add input for domain ConstantLength<2>» =
      Cell.«initial state for domain ConstantLength<2>».«state_1» ri)
    (s2 : Cell.«add input for domain ConstantLength<2>».«load state_2»
        n.«add input for domain ConstantLength<2>» =
      Cell.«initial state for domain ConstantLength<2>».«state_2» ri) :
    Hash.Contract
      (Cell.«add input for domain ConstantLength<2>».«load input_0»
        n.«add input for domain ConstantLength<2>»)
      (Cell.«add input for domain ConstantLength<2>».«load input_1»
        n.«add input for domain ConstantLength<2>»)
      (Cell.«permute state».«round_64 state_0» n.«poseidon.pow5.permute») := by
  let ra := n.«add input for domain ConstantLength<2>»
  let rp := n.«poseidon.pow5.permute»
  have g : Gate.«pad-and-add» ra 1 := hn.«add input for domain ConstantLength<2>».«pad-and-add @ 1»
  have i0 : ri.advice 6 0 = 0 := hi.«state_0»
  have i1 : ri.advice 7 0 = 0 := hi.«state_1»
  have i2 : ri.advice 8 0 = ((2 ^ 65 : ℕ) : Fp) := hi.«state_2»
  have g0 : ra.advice 6 0 + ra.advice 6 1 - ra.advice 6 2 = 0 := g.«constraint»
  have g1 : ra.advice 7 0 + ra.advice 7 1 - ra.advice 7 2 = 0 := g.«constraint #1»
  have g2 : ra.advice 8 0 - ra.advice 8 2 = 0 := g.«constraint #2»
  have s0 : ra.advice 6 0 = ri.advice 6 0 := s0
  have s1 : ra.advice 7 0 = ri.advice 7 0 := s1
  have s2 : ra.advice 8 0 = ri.advice 8 0 := s2
  have p0 : rp.advice 6 0 = ra.advice 6 2 := hn.«poseidon.pow5.permute / load state_0»
  have p1 : rp.advice 7 0 = ra.advice 7 2 := hn.«poseidon.pow5.permute / load state_1»
  have p2 : rp.advice 8 0 = ra.advice 8 2 := hn.«poseidon.pow5.permute / load state_2»
  rw [s0, ← p0] at g0
  rw [s1, ← p1] at g1
  rw [s2, ← p2] at g2
  exact Hash.sound (initial0 := ri.advice 6 0) (initial1 := ri.advice 7 0)
    (initial2 := ri.advice 8 0)
    { initial0_eq := i0
      initial1_eq := i1
      initial2_eq := i2
      pad_and_add := ⟨g0, g1, g2⟩
      permute := hn.«poseidon.pow5.permute».constraints }

variable {n : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Cells Fp}
  {instances : ℕ → ℕ → Fp}

/-- The contract of the hash of the nullifier derivation: the output cell of its
"permute state" region is the hash of the two input cells of its "add input"
region. -/
theorem Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».hash_contract
    (h : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Constraints
      n instances) :
    Hash.Contract
      (Cell.«add input for domain ConstantLength<2>».«load input_0»
        n.«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>»)
      (Cell.«add input for domain ConstantLength<2>».«load input_1»
        n.«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>»)
      (Cell.«permute state».«round_64 state_0»
        n.«Poseidon hash (nk, rho)».«poseidon.pow5.permute») :=
  Component.«poseidon.hash».contract h.«Poseidon init» h.«Poseidon hash (nk, rho)»
    h.«Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load state_0»
    h.«Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load state_1»
    h.«Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load state_2»

/-- The scalar of the fixed-base multiplication of the nullifier derivation is the
hash of the two input cells of the "add input" region, plus the second summand of the
region after the hash. -/
theorem Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».scalar
    (h : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Constraints
      n instances) :
    Cell.«Base-field elem fixed-base mul (incomplete addition)».«copy z_0 = alpha»
        n.«[poseidon_output + psi] NullifierK».«Base-field elem fixed-base mul (incomplete addition)» =
      Poseidon.hash
          (Cell.«add input for domain ConstantLength<2>».«load input_0»
            n.«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>»)
          (Cell.«add input for domain ConstantLength<2>».«load input_1»
            n.«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>») +
        Cell.«c = a + b».«copy b» n.«scalar = poseidon_hash(nk, rho) + psi» := by
  let ra := n.«scalar = poseidon_hash(nk, rho) + psi»
  have g : ra.advice 7 0 + ra.advice 8 0 - ra.advice 6 0 = 0 :=
    h.«scalar = poseidon_hash(nk, rho) + psi».«Field element addition: c = a + b @ 0».«constraint»
  have a : ra.advice 7 0 = _ := h.«scalar = poseidon_hash(nk, rho) + psi / copy a»
  have hc : _ = Poseidon.hash _ _ :=
    Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».hash_contract h
  rw [h.«[poseidon_output + psi] NullifierK / Base-field elem fixed-base mul (incomplete addition) / copy z_0 = alpha»,
    ← hc, ← a]
  exact (sub_eq_zero.mp g).symm

end Orchard.Circuit.InsecurePreNu6_2
