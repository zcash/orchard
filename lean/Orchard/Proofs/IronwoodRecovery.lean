module

public import Orchard.Proofs.Complete.IronwoodRecovery
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.IronwoodRecovery.BinaryInputs
public import Orchard.Proofs.IronwoodRecovery.Generators
public import Orchard.Proofs.Sound.IronwoodRecovery.Statement

/-!
# The IronwoodJoinSplit circuit and its statement

Soundness and completeness of the circuit, about the same things: the IronwoodJoinSplit
statement `Orchard.Spec.JoinSplitStatement`, the declared values `view` of an assignment
(`Orchard/Proofs/IronwoodRecovery/View.lean`), the relations `View.Encodes` and
`View.Decodes` between those values and the inputs of the statement, the paths and the
positions that the binary circuit takes, `paths` and `positions`
(`Orchard/Proofs/IronwoodRecovery/BinaryInputs.lean`), and the generators that the
statement is about, `Orchard.Proofs.generators` (`Orchard/Proofs/Generators.lean`). The
constants of the circuit are derived from the generators (`constants`,
`Orchard/Proofs/IronwoodRecovery/Generators.lean`).

The statement takes the hashes of the rehashed tree as parameters, so the theorems are
of the parameters whose generators are those, the hypothesis `gens`, with any hashes of
the rehashed tree of which the binary circuit has the relations, the hypothesis
`binary`.

The circuit is `IronwoodJoinSplit` (`Orchard/Circuit/IronwoodRecovery.lean`), the
arithmetic circuit and the binary circuit of the Hinoki proof together.

- `Accepts pub aux`: some assignment satisfies the circuit, with public inputs that
  encode `pub`, witnesses that hold `aux`, and the paths and the positions of `aux` as
  the inputs of the binary circuit.
- Soundness, proved: `joinSplit_sound`, and in terms of `Accepts`, `Accepts.statement`.
  The proof is `Orchard/Proofs/Sound/IronwoodRecovery/Statement.lean`.
- Completeness, proved: `joinSplit_complete`, and in terms of `Accepts`,
  `Accepts.of_statement`. `JoinSplitComplete` is the proposition that the first proves.
  The proof is `Orchard/Proofs/Complete/IronwoodRecovery.lean`.
- `accepts_iff`: the two together.

## What the two establish together

The witnesses of an assignment do not hold the paths and the positions of an auxiliary
input, which only the binary circuit takes, so `joinSplit_sound` gives the auxiliary
input that the witnesses hold with those paths and positions, and soundness is the
inclusion `Accepts.statement`. The circuit adds points with complete formulae, so
completeness has no exceptional case, and `Accepts.of_statement` is the converse:

```text
{ (pub, aux) | Accepts } = { (pub, aux) | statement }
```

The two say nothing of how many assignments hold a given pair, nor of the cells that
`view` does not name.

## The two circuits

The proofs read the arithmetic circuit. Of the binary circuit they take
`BinaryRelations` as a hypothesis (`Orchard/Proofs/IronwoodRecovery/BinaryInputs.lean`):
that it holds exactly when the digest words of each BLAKE2b-512 call are the hash of its
nibbles, `Blake2bBindings`, and the root cells of each input are the root of a path from
the leaf of the cells of its `cm_x` and `ρ`, `Membership`, with the path and the position
that it takes.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- The circuit accepts a primary and an auxiliary input: some assignment satisfies it
with declared values that hold them, and with their paths and positions as the inputs of
the binary circuit. -/
def Accepts (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput) : Prop :=
  ∃ (c : Arithmetic.Circuit.Cells Fp) (instances : ℕ → ℕ → Fp) (slot derived : ℕ → Bool),
    IronwoodJoinSplit c instances slot derived ∧ (view c instances).Encodes pub
      ∧ (view c instances).Decodes aux
      ∧ paths c slot derived = aux.path ∧ positions c slot derived = aux.pos

/-! ## Soundness -/

/-- The witnesses of every assignment that satisfies the circuit hold an auxiliary
input that, with the paths and the positions that the binary circuit takes and with any
primary input that its public inputs encode, satisfies the IronwoodJoinSplit
statement. -/
theorem joinSplit_sound {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) (binary : BinaryRelations params)
    {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp} {slot derived : ℕ → Bool}
    (h : IronwoodJoinSplit c instances slot derived)
    (pub : JoinSplitPrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux : JoinSplitAuxiliaryInput, (view c instances).Decodes aux
      ∧ aux.path = paths c slot derived ∧ aux.pos = positions c slot derived
      ∧ JoinSplitStatement params pub aux := by
  obtain ⟨bindings, member⟩ := binary.sound h
  obtain ⟨aux, dec, hp, hq⟩ :=
    exists_aux (wellTyped h.1 bindings) (paths c slot derived) (positions c slot derived)
  rw [← hp, ← hq] at member
  exact ⟨aux, dec, hp, hq,
    statement_of_decodes (constants gens) q_nsmul h.1 encodes dec bindings member⟩

/-- A primary and an auxiliary input that the circuit accepts satisfy the
IronwoodJoinSplit statement. -/
theorem Accepts.statement {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) (binary : BinaryRelations params)
    {pub : JoinSplitPrimaryInput} {aux : JoinSplitAuxiliaryInput}
    (h : Accepts pub aux) : JoinSplitStatement params pub aux := by
  obtain ⟨c, instances, slot, derived, h, enc, dec, hp, hq⟩ := h
  obtain ⟨bindings, member⟩ := binary.sound h
  rw [hp, hq] at member
  exact statement_of_decodes (constants gens) q_nsmul h.1 enc dec bindings member

/-! ## Completeness -/

/-- The statement of completeness of the circuit: it accepts every primary and auxiliary
input that satisfy the IronwoodJoinSplit statement. `joinSplit_complete` proves it. -/
def JoinSplitComplete (params : JoinSplitParams) : Prop :=
  ∀ (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput),
    JoinSplitStatement params pub aux → Accepts pub aux

/-- The circuit accepts every primary and auxiliary input that satisfy the
IronwoodJoinSplit statement. -/
theorem joinSplit_complete {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) (binary : BinaryRelations params) :
    JoinSplitComplete params := by
  intro pub aux h
  obtain ⟨c, instances, hc, enc, dec, bindings, member⟩ := complete (constants gens) q_nsmul h
  obtain ⟨slot, derived, hb, hp, hq⟩ := binary.complete hc bindings member
  exact ⟨c, instances, slot, derived, ⟨hc, hb⟩, enc, dec, hp, hq⟩

/-- A primary and an auxiliary input that satisfy the IronwoodJoinSplit statement are
accepted by the circuit. -/
theorem Accepts.of_statement {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) (binary : BinaryRelations params)
    {pub : JoinSplitPrimaryInput} {aux : JoinSplitAuxiliaryInput}
    (h : JoinSplitStatement params pub aux) : Accepts pub aux :=
  joinSplit_complete gens binary pub aux h

/-- The circuit accepts exactly the inputs that satisfy the IronwoodJoinSplit
statement. -/
theorem accepts_iff {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) (binary : BinaryRelations params)
    {pub : JoinSplitPrimaryInput} {aux : JoinSplitAuxiliaryInput} :
    Accepts pub aux ↔ JoinSplitStatement params pub aux :=
  ⟨Accepts.statement gens binary, Accepts.of_statement gens binary⟩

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
