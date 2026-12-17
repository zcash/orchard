module

public import Halo2.Proofs.Axioms
public import Orchard.Proofs.IronwoodRecovery.Generators
public import Orchard.Proofs.Sound.IronwoodRecovery.Statement

/-!
# The IronwoodJoinSplit circuit and its statement

Soundness of the circuit, about these things: the IronwoodJoinSplit statement
`Orchard.Spec.JoinSplitStatement`, the declared values `view` of an assignment
(`Orchard/Proofs/IronwoodRecovery/View.lean`), the relations `View.Encodes` and
`View.Decodes` between those values and the inputs of the statement, the two relations
of the binary circuit, `Blake2bBindings` and `Membership` (the same module), and the
generators that the statement is about, `Orchard.Proofs.generators`
(`Orchard/Proofs/Generators.lean`). The constants of the circuit are derived from the
generators (`constants`, `Orchard/Proofs/IronwoodRecovery/Generators.lean`).

The statement takes the hashes of the rehashed tree as parameters, so the theorems are
of the parameters whose generators are those, the hypothesis `gens`, with any hashes of
the rehashed tree.

- `Accepts params pub aux`: some assignment satisfies the transcribed circuit, with
  public inputs that encode `pub` and witnesses that hold `aux`, and both relations of
  the binary circuit hold of it, the second with the paths and the positions of `aux`.
- Soundness, proved: `joinSplit_sound`, and in terms of `Accepts`, `Accepts.statement`.
  The proof is `Orchard/Proofs/Sound/IronwoodRecovery/Statement.lean`.

The witnesses of an assignment do not hold the paths and the positions of an auxiliary
input, which only `Membership` names, so `joinSplit_sound` gives the auxiliary input
that the witnesses hold with those paths and positions.

## The binary circuit

The transcription does not state what the binary circuit of the Hinoki proof constrains,
so the theorems take it over the cells that the binary circuit binds: `Blake2bBindings`,
that the digest words of each BLAKE2b-512 call are the hash of its input nibbles, and
`Membership`, that the root cells of each input are the root of a path from the leaf
of the cells of its `cm_x` and `ρ`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- The circuit accepts a primary and an auxiliary input: some assignment satisfies it
with declared values that hold them, and the relations of the binary circuit hold of
those values. -/
def Accepts (params : JoinSplitParams) (pub : JoinSplitPrimaryInput)
    (aux : JoinSplitAuxiliaryInput) : Prop :=
  ∃ (c : Arithmetic.Circuit.Cells Fp) (instances : ℕ → ℕ → Fp),
    Arithmetic.Circuit c instances ∧ (view c instances).Encodes pub
      ∧ (view c instances).Decodes aux
      ∧ Blake2bBindings c ∧ Membership params c aux.path aux.pos

/-! ## Soundness -/

/-- The witnesses of every assignment that satisfies the circuit, and whose bound cells
the binary circuit constrains with some paths and positions, hold an auxiliary input
that, with those paths and positions and with any primary input that its public inputs
encode, satisfies the IronwoodJoinSplit statement. -/
theorem joinSplit_sound {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {c : Arithmetic.Circuit.Cells Fp}
    {instances : ℕ → ℕ → Fp} (hc : Arithmetic.Circuit c instances)
    (bindings : Blake2bBindings c) {path : Vector (Vector MerkleRehash 32) 2}
    {pos : Vector (Fin (2 ^ 32)) 2} (member : Membership params c path pos)
    (pub : JoinSplitPrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux : JoinSplitAuxiliaryInput, (view c instances).Decodes aux ∧ aux.path = path
      ∧ aux.pos = pos ∧ JoinSplitStatement params pub aux := by
  obtain ⟨aux, dec, rfl, rfl⟩ := exists_aux (wellTyped hc bindings) path pos
  exact ⟨aux, dec, rfl, rfl,
    statement_of_decodes (constants gens) q_nsmul hc encodes dec bindings member⟩

/-- A primary and an auxiliary input that the circuit accepts satisfy the
IronwoodJoinSplit statement. -/
theorem Accepts.statement {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {pub : JoinSplitPrimaryInput}
    {aux : JoinSplitAuxiliaryInput} (h : Accepts params pub aux) :
    JoinSplitStatement params pub aux := by
  obtain ⟨c, instances, hc, enc, dec, bindings, member⟩ := h
  exact statement_of_decodes (constants gens) q_nsmul hc enc dec bindings member

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms joinSplit_sound Accepts.statement

end Orchard.Circuit.IronwoodRecovery
