-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/Nullifier.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.BaseFieldElem
public import Orchard.Proofs.Complete.InsecurePreNu6_2.Value.Poseidon
public import Orchard.Proofs.Complete.Gadgets.CircuitChecks

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: the nullifier

The namespace `nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)` of the circuit:
the Poseidon hash of `nk` and `rho_old`, the field addition of `psi_old`, the
multiplication of the nullifier base by the sum, and the complete addition of
`cm_old` to the product, whose `x`-coordinate the circuit constrains equal to the
instance cell of `nf_old`.

`nullifier_complete` gives cells of the namespace for every `nk`, `rho`, `psi`, and
`cm`, the identity included, with an instance cell that holds the nullifier of the
specification. There is no exceptional case. `NullifierInterface` states the cells
that the rest of the circuit reads: the two message words of the hash, which the
circuit copies from the regions `witness nk` and `witness rho_old`; the second operand
of the field addition, copied from `witness psi_old`; the first operand of the point
addition, copied from `cm_old`; and the `x`-coordinate of the sum, which the new
note's commitment copies as its `rho`.

`Value.nullifierCells` is the namespace over the value of the hash, the sum, the
product, and the result as variables, with `Value.nullifierCells_constraints` and
`Value.nullifierCells_holds`. Stating them over variables keeps Lean from comparing
two cells by evaluating the hash or the scalar of the multiplication.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs.Gadgets Orchard.Proofs.Gadgets.MulFixed

namespace Value

/-- The region of the field addition: the sum in advice column 6, and the operands in
columns 7 and 8. -/
def sumRegion (a b c : Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [c], Column.cells [a], Column.cells [b]] []

/-- Cells that satisfy the gate of the field addition make a region of the shape
`c = a + b`. -/
theorem sumRegion_shape {a b c : Fp} (h : AddChip.Constraints a b c) :
    Shape.«c = a + b» (sumRegion a b c) :=
  ⟨⟨h.add⟩⟩

/-- The cells of the namespace, for the message `nk` and `rho`, cells of the hash, its
output `hsh`, the sum `s` of `hsh` and `psi`, the cells `cb` of the multiplication,
its result `R`, and the sum `N` of `cm` and `R`. -/
def nullifierCells (nk rho psi hsh s : Fp) (cm R N : Point) (initial0 initial1 initial2 : Fp)
    (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp)
    (cb : Component.«ecc.mul_fixed.base_field_elem».Cells Fp) :
    Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Cells Fp where
  «Poseidon init» := stateRegion initial0 initial1 initial2
  «Poseidon hash (nk, rho)» := hashCells nk rho initial0 initial1 initial2
    state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2
  «scalar = poseidon_hash(nk, rho) + psi» := sumRegion hsh psi s
  «[poseidon_output + psi] NullifierK» := cb
  «nf» := Regions.addPointsRegion cm R (coords N)

/-- The cells of the namespace satisfy its constraints, when the cells of the hash
satisfy its constraints with the output `hsh`, `s` is the sum of `hsh` and `psi`, the
cells of the multiplication satisfy its constraints with the input `s` and the result
`R`, `N` is the sum of `cm` and `R`, and the instance cell holds the `x`-coordinate of
`N`. -/
theorem nullifierCells_constraints {nk rho psi hsh s : Fp} {cm R N : Point}
    {instances : ℕ → ℕ → Fp} {initial0 initial1 initial2 : Fp}
    {state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp}
    (h : Poseidon.Hash.Constraints nk rho initial0 initial1 initial2
      state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2)
    (ho : state0 36 = hsh) (hs : AddChip.Constraints hsh psi s)
    {cb : Component.«ecc.mul_fixed.base_field_elem».Cells Fp}
    (hcb : Component.«ecc.mul_fixed.base_field_elem».Constraints cb)
    (hin :
      Cell.«Base-field elem fixed-base mul (incomplete addition)».«copy z_0 = alpha»
        cb.«Base-field elem fixed-base mul (incomplete addition)» = s)
    (hres :
      (Cell.«Base-field elem fixed-base mul (complete addition)».«x_r»
          cb.«Base-field elem fixed-base mul (complete addition)»,
        Cell.«Base-field elem fixed-base mul (complete addition)».«y_r»
          cb.«Base-field elem fixed-base mul (complete addition)») = coords R)
    (hN : cm + R = N) (hinst : instances 0 3 = extract N) :
    Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Constraints
      (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2
        state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 cb) instances := by
  constructor
  case «Poseidon init» => exact stateRegion_initial h
  case «Poseidon hash (nk, rho)» => exact hash_constraints h
  case «scalar = poseidon_hash(nk, rho) + psi» => exact sumRegion_shape hs
  case «[poseidon_output + psi] NullifierK» => exact hcb
  case «nf» => exact Regions.addPointsRegion_shape hN
  case «Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load state_0» =>
    exact Eq.refl initial0
  case «Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load state_1» =>
    exact Eq.refl initial1
  case «Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load state_2» =>
    exact Eq.refl initial2
  case «scalar = poseidon_hash(nk, rho) + psi / copy a» => exact ho.symm
  case «[poseidon_output + psi] NullifierK / Base-field elem fixed-base mul (incomplete addition) / copy z_0 = alpha» =>
    exact hin
  case «nf / x_q» => exact (congrArg Prod.fst hres).symm
  case «nf / y_q» => exact (congrArg Prod.snd hres).symm
  case «nf / x_r» => exact hinst.symm

/-- What the cells of the namespace hold: the message of the hash, the second operand
of the field addition, the first operand of the point addition, and the
`x`-coordinate of its result. -/
theorem nullifierCells_holds (nk rho psi hsh s : Fp) (cm R N : Point)
    (initial0 initial1 initial2 : Fp)
    (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp)
    (cb : Component.«ecc.mul_fixed.base_field_elem».Cells Fp) :
    Cell.«add input for domain ConstantLength<2>».«load input_0»
        (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2 state0 state1 state2
          partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2
          cb).«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>» = nk
      ∧ Cell.«add input for domain ConstantLength<2>».«load input_1»
        (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2 state0 state1 state2
          partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2
          cb).«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>» = rho
      ∧ Cell.«c = a + b».«copy b»
        (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2 state0 state1 state2
          partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2
          cb).«scalar = poseidon_hash(nk, rho) + psi» = psi
      ∧ (Cell.«complete point addition».«x_p»
          (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2 state0 state1
            state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 cb).«nf»,
        Cell.«complete point addition».«y_p»
          (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2 state0 state1
            state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 cb).«nf») = coords cm
      ∧ Cell.«complete point addition».«x_r»
        (nullifierCells nk rho psi hsh s cm R N initial0 initial1 initial2 state0 state1 state2
          partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 cb).«nf» = extract N :=
  ⟨Eq.refl nk, Eq.refl rho, Eq.refl psi, Eq.refl (coords cm), Eq.refl (extract N)⟩

end Value

/-- The nullifier of the specification, with the definition of `deriveNullifier`
unfolded. -/
theorem deriveNullifier_eq (params : Params) (nk rho psi : Fp) (cm : Point) :
    deriveNullifier params nk rho psi cm
      = extract ((Poseidon.hash nk rho + psi).val • params.nullifierK + cm) := by
  unfold deriveNullifier
  exact Eq.refl _

/-- What the cells of the namespace
`nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)` hold, for the inputs `nk`,
`rho`, `psi`, and `cm`. -/
structure NullifierInterface (params : Params) (nk rho psi : Fp) (cm : Point)
    (c : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Cells Fp) :
    Prop where
  /-- The first message word of the hash is `nk`. -/
  hashNk :
    Cell.«add input for domain ConstantLength<2>».«load input_0»
      c.«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>» = nk
  /-- The second message word of the hash is `rho`. -/
  hashRho :
    Cell.«add input for domain ConstantLength<2>».«load input_1»
      c.«Poseidon hash (nk, rho)».«add input for domain ConstantLength<2>» = rho
  /-- The second operand of the field addition is `psi`. -/
  addPsi : Cell.«c = a + b».«copy b» c.«scalar = poseidon_hash(nk, rho) + psi» = psi
  /-- The first operand of the point addition is `cm`. -/
  addCm :
    (Cell.«complete point addition».«x_p» c.«nf», Cell.«complete point addition».«y_p» c.«nf»)
      = coords cm
  /-- The `x`-coordinate of the sum is the nullifier. -/
  nfX : Cell.«complete point addition».«x_r» c.«nf» = deriveNullifier params nk rho psi cm

/-- The namespace `nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)` is satisfiable
for every `nk`, `rho`, `psi`, and `cm`, with an instance cell that holds the nullifier
in row 3. There is no exceptional case. -/
theorem nullifier_complete {params : Params}
    (consts : IsWindowTable 84 params.nullifierK nullifierKTable)
    (order : ∀ P : Point, q • P = 0) (nk rho psi : Fp) (cm : Point)
    {instances : ℕ → ℕ → Fp}
    (hinst : instances 0 3 = deriveNullifier params nk rho psi cm) :
    ∃ cells : Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Cells Fp,
      Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».Constraints cells
          instances
        ∧ NullifierInterface params nk rho psi cm cells := by
  obtain ⟨initial0, initial1, initial2, state0, state1, state2, partialSbox,
      rcA0, rcA1, rcA2, rcB0, rcB1, rcB2, h, ho⟩ :=
    Poseidon.Hash.complete (message0 := nk) (message1 := rho)
      (output := Poseidon.hash nk rho) rfl
  obtain ⟨cb, hcb, hb⟩ :=
    Value.baseFieldCall_exists consts (order _) (Poseidon.hash nk rho + psi)
  have hi := Value.nullifierCells_holds nk rho psi (Poseidon.hash nk rho)
    (Poseidon.hash nk rho + psi) cm ((Poseidon.hash nk rho + psi).val • params.nullifierK)
    ((Poseidon.hash nk rho + psi).val • params.nullifierK + cm) initial0 initial1 initial2
    state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 cb
  exact ⟨_,
    Value.nullifierCells_constraints h ho (AddChip.complete (Poseidon.hash nk rho) psi) hcb
      hb.input hb.result (add_comm _ _)
      (hinst.trans (deriveNullifier_eq params nk rho psi cm)),
    ⟨hi.1, hi.2.1, hi.2.2.1, hi.2.2.2.1,
      hi.2.2.2.2.trans (deriveNullifier_eq params nk rho psi cm).symm⟩⟩

end Orchard.Circuit.InsecurePreNu6_2
