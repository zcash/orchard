module

public import Orchard.Proofs.Complete.IronwoodRecovery
public import Orchard.Proofs.Complete.IronwoodRecovery.Binary
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.IronwoodRecovery.BinaryInputs
public import Orchard.Proofs.IronwoodRecovery.Generators
public import Orchard.Proofs.Sound.IronwoodRecovery.Binary
public import Orchard.Proofs.Sound.IronwoodRecovery.Statement

/-!
# The IronwoodJoinSplit circuit and its statement

Soundness and completeness of the circuit, about the same things: the IronwoodJoinSplit
statement `Orchard.Spec.JoinSplitStatement`, the declared values `view` of an assignment
(`Orchard/Proofs/IronwoodRecovery/View.lean`), the relations `View.Encodes` and
`View.Decodes` between those values and the inputs of the statement, the paths and the
positions that the binary circuit takes, `paths` and `positions`
(`Orchard/Proofs/IronwoodRecovery/BinaryInputs.lean`), and the parameters that the
statement is about, `parameters` (`Orchard/Proofs/IronwoodRecovery/Generators.lean`):
the generators `Orchard.Proofs.generators`, and the BLAKE3 hashes of the rehashed tree,
`Orchard.Spec.rehashLeaf` and `Orchard.Spec.rehashNode`
(`Orchard/Spec/RehashedTree.lean`). The constants of the circuit are derived from the
generators (`constants`).

The circuit is `IronwoodJoinSplit` (`Orchard/Circuit/IronwoodRecovery.lean`), the
arithmetic circuit and the binary circuit of the Hinoki proof together.

- `Accepts pub aux`: some assignment satisfies the circuit, with public inputs that
  encode `pub`, witnesses that hold `aux`, and the paths and the positions of `aux` as
  the inputs of the binary circuit.
- Soundness, proved: `joinSplit_sound`, and in terms of `Accepts`, `Accepts.statement`.
  The proof is `Orchard/Proofs/Sound/IronwoodRecovery/Statement.lean` and, of the binary
  circuit, `Orchard/Proofs/Sound/IronwoodRecovery/Binary.lean`.
- Completeness, proved: `joinSplit_complete`, and in terms of `Accepts`,
  `Accepts.of_statement`. `JoinSplitComplete` is the proposition that the first proves.
  The proof is `Orchard/Proofs/Complete/IronwoodRecovery.lean` and, of the binary
  circuit, `Orchard/Proofs/Complete/IronwoodRecovery/Binary.lean`.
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

The binary circuit holds of some bits exactly when the digest words of each BLAKE2b-512
call are the hash of its nibbles, `Blake2bBindings`, and the root cells of each input
are the root of a path from the leaf of the cells of its `cm_x` and `ρ`, `Membership`,
with the path and the position that it takes: `binary_sound` and `binary_complete`. The
theorems about the arithmetic circuit relate the two relations to the statement.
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
theorem joinSplit_sound {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp}
    {slot derived : ℕ → Bool} (h : IronwoodJoinSplit c instances slot derived)
    (pub : JoinSplitPrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux : JoinSplitAuxiliaryInput, (view c instances).Decodes aux
      ∧ aux.path = paths c slot derived ∧ aux.pos = positions c slot derived
      ∧ JoinSplitStatement parameters pub aux := by
  obtain ⟨bindings, member⟩ := binary_sound (params := parameters) rfl rfl h.2
  obtain ⟨aux, dec, hp, hq⟩ :=
    exists_aux (wellTyped h.1 bindings) (paths c slot derived) (positions c slot derived)
  rw [← hp, ← hq] at member
  exact ⟨aux, dec, hp, hq,
    statement_of_decodes (constants rfl) q_nsmul h.1 encodes dec bindings member⟩

/-- A primary and an auxiliary input that the circuit accepts satisfy the
IronwoodJoinSplit statement. -/
theorem Accepts.statement {pub : JoinSplitPrimaryInput} {aux : JoinSplitAuxiliaryInput}
    (h : Accepts pub aux) : JoinSplitStatement parameters pub aux := by
  obtain ⟨c, instances, slot, derived, h, enc, dec, hp, hq⟩ := h
  obtain ⟨bindings, member⟩ := binary_sound (params := parameters) rfl rfl h.2
  rw [hp, hq] at member
  exact statement_of_decodes (constants rfl) q_nsmul h.1 enc dec bindings member

/-! ## Completeness -/

/-- The statement of completeness of the circuit: it accepts every primary and auxiliary
input that satisfy the IronwoodJoinSplit statement. `joinSplit_complete` proves it. -/
def JoinSplitComplete : Prop :=
  ∀ (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput),
    JoinSplitStatement parameters pub aux → Accepts pub aux

/-- The circuit accepts every primary and auxiliary input that satisfy the
IronwoodJoinSplit statement. -/
theorem joinSplit_complete : JoinSplitComplete := by
  intro pub aux h
  obtain ⟨c, instances, hc, enc, dec, bindings, member⟩ :=
    complete (constants (params := parameters) rfl) q_nsmul h
  obtain ⟨slot, derived, hb, hp, hq⟩ :=
    binary_complete (params := parameters) rfl rfl bindings member
  exact ⟨c, instances, slot, derived, ⟨hc, hb⟩, enc, dec, hp, hq⟩

/-- A primary and an auxiliary input that satisfy the IronwoodJoinSplit statement are
accepted by the circuit. -/
theorem Accepts.of_statement {pub : JoinSplitPrimaryInput} {aux : JoinSplitAuxiliaryInput}
    (h : JoinSplitStatement parameters pub aux) : Accepts pub aux :=
  joinSplit_complete pub aux h

/-- The circuit accepts exactly the inputs that satisfy the IronwoodJoinSplit
statement. -/
theorem accepts_iff {pub : JoinSplitPrimaryInput} {aux : JoinSplitAuxiliaryInput} :
    Accepts pub aux ↔ JoinSplitStatement parameters pub aux :=
  ⟨Accepts.statement, Accepts.of_statement⟩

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
