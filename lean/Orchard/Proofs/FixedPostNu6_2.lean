module

public import Orchard.Proofs.Hypotheses
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.FixedPostNu6_2.Generators
public import Orchard.Proofs.Sound.FixedPostNu6_2
public import Orchard.Proofs.Complete.FixedPostNu6_2
public import Orchard.Proofs.Sound.Statement

/-!
# The circuit from NU6.2 and the Action statement

Soundness and completeness of the circuit, about the same things: the Action
statement `Orchard.Spec.ActionStatement`, the declared values `view` of an
assignment (`Orchard/Proofs/FixedPostNu6_2/View.lean`), the relations
`View.Encodes` and `View.Decodes` between those values and the inputs of the
statement (`Orchard/Proofs/View.lean`), and the generators that the statement is
about, `generators` (`Orchard/Proofs/Generators.lean`). The constants of the circuit
are derived from them (`constants`, `Orchard/Proofs/FixedPostNu6_2/Generators.lean`).

- `Accepts pub aux`: some assignment satisfies the circuit, with public inputs that
  encode `pub` and witnesses that hold `aux`.
- Soundness, proved: `action_sound`, and in terms of `Accepts`, `Accepts.statement`.
  The proof is `Orchard/Proofs/Sound/FixedPostNu6_2.lean` and
  `Orchard/Proofs/Sound/Statement.lean`.
- Completeness, proved: `action_complete`, and in terms of `Accepts`,
  `Accepts.of_statement`. `ActionComplete` is the proposition that the first proves.
  The proof is `Orchard/Proofs/Complete/FixedPostNu6_2.lean`.

## What the two establish together

The witnesses of an assignment hold at most one auxiliary input
(`View.Decodes.unique`), so the auxiliary input that `action_sound` gives is the one
that the witnesses hold, and soundness is the inclusion `Accepts.statement`.
`Accepts.of_statement` is its converse up to `NoExceptionalCase`
(`Orchard/Proofs/Hypotheses.lean`):

```text
{ (pub, aux) | statement ∧ NoExceptionalCase } ⊆ { (pub, aux) | Accepts } ⊆ { (pub, aux) | statement }
```

The two do not decide whether the circuit accepts a pair that satisfies the
statement and meets an exceptional case of Sinsemilla. They say nothing of how many
assignments hold a given pair, nor of the cells that `view` does not name.
-/

@[expose] public section

namespace Orchard.Circuit.FixedPostNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec Orchard.Proofs Orchard.Proofs.Complete

/-- Some assignment satisfies the circuit, with public inputs that encode `pub` and
witnesses that hold `aux`. -/
def Accepts (pub : PrimaryInput) (aux : AuxiliaryInput) : Prop :=
  ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
    Action c instances ∧ (view c instances).Encodes pub ∧ (view c instances).Decodes aux

/-! ## Soundness -/

section Sound
variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

/-- The witnesses of every assignment that satisfies the circuit hold an auxiliary
input that, with any primary input that its public inputs encode, satisfies the
Action statement. -/
theorem action_sound (h : Action c instances)
    (pub : Orchard.Spec.PrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux, (view c instances).Decodes aux ∧ Orchard.Spec.ActionStatement generators pub aux :=
  action_statement generators (facts generators constants q_nsmul h) (anchored h)
    pub encodes

end Sound

/-- A primary and an auxiliary input that the circuit accepts satisfy the Action
statement. -/
theorem Accepts.statement {pub : PrimaryInput} {aux : AuxiliaryInput}
    (h : Accepts pub aux) : ActionStatement generators pub aux := by
  obtain ⟨c, instances, circuit, encodes, decodes⟩ := h
  obtain ⟨aux', decodes', statement⟩ := action_sound circuit pub encodes
  exact decodes'.unique decodes ▸ statement

/-! ## Completeness -/

/-- The statement of completeness of the circuit from NU6.2: it accepts every primary
and auxiliary input that satisfy the Action statement and meet no exceptional case of
Sinsemilla. `action_complete` proves it. -/
def ActionComplete : Prop :=
  ∀ (pub : PrimaryInput) (aux : AuxiliaryInput),
    ActionStatement generators pub aux → NoExceptionalCase generators pub aux → Accepts pub aux

/-- The circuit accepts every primary and auxiliary input that satisfy the Action
statement and meet no exceptional case of Sinsemilla. -/
theorem action_complete : ActionComplete :=
  complete generators constants q_nsmul

/-- A primary and an auxiliary input that satisfy the Action statement and meet no
exceptional case of Sinsemilla are accepted by the circuit. -/
theorem Accepts.of_statement {pub : PrimaryInput} {aux : AuxiliaryInput}
    (h : ActionStatement generators pub aux)
    (noExceptionalCase : NoExceptionalCase generators pub aux) :
    Accepts pub aux :=
  action_complete pub aux h noExceptionalCase

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.FixedPostNu6_2.action_sound
  Orchard.Circuit.FixedPostNu6_2.Accepts.statement
  Orchard.Circuit.FixedPostNu6_2.action_complete
  Orchard.Circuit.FixedPostNu6_2.Accepts.of_statement
  Orchard.Circuit.FixedPostNu6_2.constants

end Orchard.Circuit.FixedPostNu6_2
