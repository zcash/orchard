module

public import Halo2.Proofs.Axioms
public import Orchard.Proofs.PostNu6_3.Generators
public import Orchard.Proofs.Sound.PostNu6_3
public import Orchard.Proofs.Sound.Statement

/-!
# The circuit from NU6.3 establishes the Action statement from NU6.3

`action_sound` is stated with the Action statement from NU6.3,
`Orchard.Spec.ActionStatementNu6_3`, whose primary input has `disableCrossAddress`,
the declared values `view` of an assignment (`Orchard/Proofs/PostNu6_3/View.lean`),
the relations `View.EncodesNu6_3` and `View.Decodes` between those values and the
inputs of the statement (`Orchard/Proofs/View.lean`), and the generators that the statement is
about, `generators` (`Orchard/Proofs/Generators.lean`). The constants of the circuit
are derived from them (`constants`, `Orchard/Proofs/PostNu6_3/Generators.lean`).

The proof is `Orchard/Proofs/Sound/PostNu6_3.lean` and
`Orchard/Proofs/Sound/Statement.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.PostNu6_3
open Halo2 Halo2.Gadgets Orchard.Proofs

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
  action_statement_nu6_3 generators (facts generators constants Pasta.q_nsmul h) (facts_nu6_3 h)
    (anchored h)
    pub encodes

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.PostNu6_3.action_sound

end Orchard.Circuit.PostNu6_3
