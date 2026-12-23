module

public import Orchard.Proofs.Hypotheses
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.PostNu6_3.Generators
public import Orchard.Proofs.Sound.PostNu6_3
public import Orchard.Proofs.Complete.PostNu6_3
public import Orchard.Proofs.Sound.Statement

/-!
# The circuit from NU6.3 and the Action statement from NU6.3

Soundness and completeness of the circuit, about the same things: the Action
statement from NU6.3, `Orchard.Spec.ActionStatementNu6_3`, whose primary input has
`disableCrossAddress`, the declared values `view` of an assignment
(`Orchard/Proofs/PostNu6_3/View.lean`), the relations `View.EncodesNu6_3` and
`View.Decodes` between those values and the inputs of the statement
(`Orchard/Proofs/View.lean`), and the generators that the statement is about,
`generators` (`Orchard/Proofs/Generators.lean`). The constants of the circuit are
derived from them (`constants`, `Orchard/Proofs/PostNu6_3/Generators.lean`).

- `Accepts pub aux`: some assignment satisfies the circuit, with public inputs that
  encode `pub` and witnesses that hold `aux`.
- Soundness, proved: `action_sound`, and in terms of `Accepts`, `Accepts.statement`.
  The proof is `Orchard/Proofs/Sound/PostNu6_3.lean` and
  `Orchard/Proofs/Sound/Statement.lean`.
- Completeness, proved: `action_complete`, and in terms of `Accepts`,
  `Accepts.of_statement`. `ActionComplete` is the proposition that the first proves.
  `NoExceptionalCase` (`Orchard/Proofs/Hypotheses.lean`) is the one of the other
  versions, over the primary input without the flag. The proof is
  `Orchard/Proofs/Complete/PostNu6_3.lean`.

`Orchard/Proofs/FixedPostNu6_2.lean` describes what the two establish together.
-/

@[expose] public section

namespace Orchard.Circuit.PostNu6_3
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec Orchard.Proofs Orchard.Proofs.Complete

/-- Some assignment satisfies the circuit, with public inputs that encode `pub` and
witnesses that hold `aux`. -/
def Accepts (pub : PrimaryInputNu6_3) (aux : AuxiliaryInput) : Prop :=
  ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
    Action c instances ∧
      (view c instances).EncodesNu6_3 pub (Action.publicInputs instances).«disable_cross_address» ∧
      (view c instances).Decodes aux

/-! ## Soundness -/

section Sound
variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

/-- The witnesses of every assignment that satisfies the circuit hold an auxiliary
input that, with any primary input that its public inputs encode, satisfies the
Action statement from NU6.3. -/
theorem action_sound (h : Action c instances)
    (pub : Orchard.Spec.PrimaryInputNu6_3)
    (encodes : (view c instances).EncodesNu6_3 pub
      (Action.publicInputs instances).«disable_cross_address») :
    ∃ aux, (view c instances).Decodes aux ∧
      Orchard.Spec.ActionStatementNu6_3 generators pub aux :=
  action_statement_nu6_3 generators (facts generators constants q_nsmul h) (facts_nu6_3 h)
    (anchored h)
    pub encodes

end Sound

/-- A primary and an auxiliary input that the circuit accepts satisfy the Action
statement from NU6.3. -/
theorem Accepts.statement {pub : PrimaryInputNu6_3} {aux : AuxiliaryInput}
    (h : Accepts pub aux) : ActionStatementNu6_3 generators pub aux := by
  obtain ⟨c, instances, circuit, encodes, decodes⟩ := h
  obtain ⟨aux', decodes', statement⟩ := action_sound circuit pub encodes
  exact decodes'.unique decodes ▸ statement

/-! ## Completeness -/

/-- The statement of completeness of the circuit from NU6.3: it accepts every primary
and auxiliary input that satisfy the Action statement from NU6.3 and meet no
exceptional case of Sinsemilla. `action_complete` proves it. -/
def ActionComplete : Prop :=
  ∀ (pub : PrimaryInputNu6_3) (aux : AuxiliaryInput),
    ActionStatementNu6_3 generators pub aux →
      NoExceptionalCase generators pub.toPrimaryInput aux → Accepts pub aux

/-- The circuit accepts every primary and auxiliary input that satisfy the Action
statement from NU6.3 and meet no exceptional case of Sinsemilla. -/
theorem action_complete : ActionComplete :=
  complete generators constants q_nsmul

/-- A primary and an auxiliary input that satisfy the Action statement from NU6.3 and
meet no exceptional case of Sinsemilla are accepted by the circuit. -/
theorem Accepts.of_statement {pub : PrimaryInputNu6_3} {aux : AuxiliaryInput}
    (h : ActionStatementNu6_3 generators pub aux)
    (noExceptionalCase : NoExceptionalCase generators pub.toPrimaryInput aux) : Accepts pub aux :=
  action_complete pub aux h noExceptionalCase

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.PostNu6_3.action_sound
  Orchard.Circuit.PostNu6_3.Accepts.statement
  Orchard.Circuit.PostNu6_3.action_complete
  Orchard.Circuit.PostNu6_3.Accepts.of_statement
  Orchard.Circuit.PostNu6_3.constants

end Orchard.Circuit.PostNu6_3
