-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Nullifier.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.NullifierBaseField
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Poseidon
public import Orchard.Proofs.Gadgets.MulFixed.NullifierK

/-!
# The nullifier in the `InsecurePreNu6_2` circuit

The circuit computes `nf_old = Extract([α] 𝒦 + cm_old)` for
`α = Poseidon(nk, rho_old) + psi_old`, in the namespace
`nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)`: the region `Poseidon init`,
the component `Poseidon hash (nk, rho)`, and the region
`scalar = poseidon_hash(nk, rho) + psi` compute `α`, the component
`[poseidon_output + psi] NullifierK` multiplies the nullifier base by the integer `α`,
the region `nf` adds the declared point `cm_old` with the gate `complete addition`,
and the namespace equates the `x` output cell of `nf` to the public input `nf_old`.
The identity is held as `(0, 0)`, whose `x` is the `Extract` of the identity.

`nullifier` follows from the scalar of the namespace
(`Orchard/Proofs/Sound/InsecurePreNu6_2/Poseidon.lean`), the contract of
`Halo2.Gadgets.Ecc.MulFixed.BaseFieldElem` for the component
(`Orchard/Proofs/Sound/InsecurePreNu6_2/NullifierBaseField.lean`), and the contract of
`Halo2.Gadgets.Ecc.Add` for the region `nf`.

`nullifier` is the field `nullifier` of `Orchard.Proofs.Facts`. It takes two
hypotheses that are not about an assignment: that `nullifierKTable`, the numbers the
first region of the multiplication fixes, are a window table of the base
`params.nullifierK`, and that the group order annihilates every point.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed

/-- Nullifier integrity: the public input `nf_old` is
`DeriveNullifier_nk(rho_old, psi_old, cm_old)`, for the auxiliary input that the
witnesses hold. -/
theorem nullifier (params : Params)
    (consts : IsWindowTable 84 params.nullifierK nullifierKTable)
    (order : ∀ P : Point, Halo2.Gadgets.Pasta.q • P = 0)
    {c : Action.Cells Fp} {instances : ℕ → ℕ → Fp} (h : Action c instances) :
    ∀ aux, (view c instances).Decodes aux →
      (view c instances).publicInputs.nfOld =
        deriveNullifier params aux.nk aux.rhoOld aux.psiOld aux.cmOld := by
  intro aux hd
  let n := c.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)»
  have hn := h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)»
  have key : ∀ f : Fp → Fp → Fp, (∀ nk rho, f nk rho = Halo2.Gadgets.Poseidon.hash nk rho) →
      (view c instances).publicInputs.nfOld =
        extract ((f aux.nk aux.rhoOld + aux.psiOld).val • params.nullifierK + aux.cmOld) := by
    intro f hprf
    have hmul :
        (Cell.«Base-field elem fixed-base mul (complete addition)».«x_r»
            n.«[poseidon_output + psi] NullifierK».«Base-field elem fixed-base mul (complete addition)»,
          Cell.«Base-field elem fixed-base mul (complete addition)».«y_r»
            n.«[poseidon_output + psi] NullifierK».«Base-field elem fixed-base mul (complete addition)») =
        coords ((Cell.«Base-field elem fixed-base mul (incomplete addition)».«copy z_0 = alpha»
          n.«[poseidon_output + psi] NullifierK».«Base-field elem fixed-base mul (incomplete addition)»).val •
            params.nullifierK) :=
      Component.«ecc.mul_fixed.base_field_elem».contract consts (order _)
        hn.«[poseidon_output + psi] NullifierK»
    have enk : Cell.«load private».«load private» c.«witness nk» = aux.nk := hd.nk
    have erho : Cell.«load private».«load private» c.«witness rho_old» = aux.rhoOld := hd.rhoOld
    have epsi : Cell.«load private».«load private» c.«witness psi_old» = aux.psiOld := hd.psiOld
    have hα : Cell.«Base-field elem fixed-base mul (incomplete addition)».«copy z_0 = alpha»
        n.«[poseidon_output + psi] NullifierK».«Base-field elem fixed-base mul (incomplete addition)» =
        f aux.nk aux.rhoOld + aux.psiOld := by
      rw [Namespace.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old)».scalar hn,
        h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load input_0»,
        h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / Poseidon hash (nk, rho) / add input for domain ConstantLength<2> / load input_1»,
        h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / scalar = poseidon_hash(nk, rho) + psi / copy b»,
        enk, erho, epsi, hprf]
    have hcm : (Cell.«complete point addition».«x_p» n.«nf»,
        Cell.«complete point addition».«y_p» n.«nf») = coords aux.cmOld := by
      rw [h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / nf / x_p»,
        h.«nf_old = DeriveNullifier_nk(rho_old, psi_old, cm_old) / nf / y_p», ← hd.cmOld]
      rfl
    have hsum := hn.«nf».contract _ _ hcm
      (by rw [hn.«nf / x_q», hn.«nf / y_q»]
          exact hmul)
    have hnf : (view c instances).publicInputs.nfOld =
        Cell.«complete point addition».«x_r» n.«nf» := hn.«nf / x_r».symm
    have hex : ∀ P : Point, extract P = (coords P).1 := fun _ => rfl
    rw [hex, hnf, ← hα, add_comm, ← hsum]
  rw [deriveNullifier]
  exact key Halo2.Gadgets.Poseidon.hash (fun _ _ => Eq.refl _)

end Orchard.Circuit.InsecurePreNu6_2
