module

public import Halo2.Proofs.Axioms
public import Orchard.Proofs.FixedPostNu6_2.Generators
public import Orchard.Proofs.Sound.FixedPostNu6_2
public import Orchard.Proofs.Sound.Statement

/-!
# The circuit from NU6.2 establishes the Action statement

`action_sound` is stated with the Action statement `Orchard.Spec.ActionStatement`,
the declared values `view` of an assignment
(`Orchard/Proofs/FixedPostNu6_2/View.lean`), the relations `View.Encodes` and
`View.Decodes` between those values and the inputs of the statement
(`Orchard/Proofs/View.lean`), and the generators that the statement is
about, `generators` (`Orchard/Proofs/Generators.lean`). The constants of the circuit
are derived from them (`constants`, `Orchard/Proofs/FixedPostNu6_2/Generators.lean`).

The proof is `Orchard/Proofs/Sound/FixedPostNu6_2.lean` and
`Orchard/Proofs/Sound/Statement.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.FixedPostNu6_2
open Halo2 Halo2.Gadgets Orchard.Proofs

variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

/-- The witnesses of every assignment that satisfies the circuit hold an auxiliary
input that, with any primary input that its public inputs encode, satisfies the
Action statement. -/
theorem action_sound (h : Action c instances)
    (pub : Orchard.Spec.PrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux, (view c instances).Decodes aux ∧ Orchard.Spec.ActionStatement generators pub aux :=
  action_statement generators (facts generators constants Pasta.q_nsmul h) (anchored h)
    pub encodes

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.FixedPostNu6_2.action_sound

end Orchard.Circuit.FixedPostNu6_2
