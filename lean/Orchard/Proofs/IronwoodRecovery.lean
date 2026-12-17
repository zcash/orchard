module

public import Orchard.Proofs.Complete.IronwoodRecovery
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.IronwoodRecovery.Generators
public import Orchard.Proofs.Sound.IronwoodRecovery.Statement

/-!
# The IronwoodJoinSplit circuit and its statement

Soundness and completeness of the circuit, about the same things: the IronwoodJoinSplit
statement `Orchard.Spec.JoinSplitStatement`, the declared values `view` of an assignment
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
- Completeness, proved: `joinSplit_complete`, and in terms of `Accepts`,
  `Accepts.of_statement`. `JoinSplitComplete` is the proposition that the first proves.
  The proof is `Orchard/Proofs/Complete/IronwoodRecovery.lean`.
- `accepts_iff`: the two together.

## What the two establish together

The witnesses of an assignment do not hold the paths and the positions of an auxiliary
input, which only `Membership` names, so `joinSplit_sound` gives the auxiliary input
that the witnesses hold with those paths and positions, and soundness is the
inclusion `Accepts.statement`. The circuit adds points with complete formulae, so
completeness has no exceptional case, and `Accepts.of_statement` is the converse:

```text
{ (pub, aux) | Accepts } = { (pub, aux) | statement }
```

The two say nothing of how many assignments hold a given pair, nor of the cells that
`view` does not name.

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

/-! ## Completeness -/

/-- The statement of completeness of the circuit: it accepts every primary and auxiliary
input that satisfy the IronwoodJoinSplit statement. `joinSplit_complete` proves it. -/
def JoinSplitComplete (params : JoinSplitParams) : Prop :=
  ∀ (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput),
    JoinSplitStatement params pub aux → Accepts params pub aux

/-- The circuit accepts every primary and auxiliary input that satisfy the
IronwoodJoinSplit statement. -/
theorem joinSplit_complete {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) : JoinSplitComplete params :=
  fun _ _ h => complete (constants gens) q_nsmul h

/-- A primary and an auxiliary input that satisfy the IronwoodJoinSplit statement are
accepted by the circuit. -/
theorem Accepts.of_statement {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {pub : JoinSplitPrimaryInput}
    {aux : JoinSplitAuxiliaryInput} (h : JoinSplitStatement params pub aux) :
    Accepts params pub aux :=
  joinSplit_complete gens pub aux h

/-- The circuit accepts exactly the inputs that satisfy the IronwoodJoinSplit
statement. -/
theorem accepts_iff {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) {pub : JoinSplitPrimaryInput}
    {aux : JoinSplitAuxiliaryInput} :
    Accepts params pub aux ↔ JoinSplitStatement params pub aux :=
  ⟨Accepts.statement gens, Accepts.of_statement gens⟩

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.IronwoodRecovery.joinSplit_sound
  Orchard.Circuit.IronwoodRecovery.Accepts.statement
  Orchard.Circuit.IronwoodRecovery.joinSplit_complete
  Orchard.Circuit.IronwoodRecovery.Accepts.of_statement
  Orchard.Circuit.IronwoodRecovery.accepts_iff
  Orchard.Circuit.IronwoodRecovery.constants

end Orchard.Circuit.IronwoodRecovery
