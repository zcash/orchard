module

public import Halo2.Proofs.Axioms
public import Orchard.Proofs.InsecurePreNu6_2.Generators
public import Orchard.Proofs.Sound.InsecurePreNu6_2
public import Orchard.Proofs.Sound.Statement

/-!
# The circuit before NU6.2 does not establish the Action statement

It was meant to establish the same statement as the circuit from NU6.2
(`Orchard/Proofs/FixedPostNu6_2.lean`), and the proof is the same up to one step.
Variable-base multiplication computes `[ivk] g_d_old` only if the base that its
incomplete-addition rows add is `g_d_old`, and this circuit does not constrain
those cells: `anchored` cannot be proved of it. `action_sound_of_anchored` therefore
takes it as a hypothesis, which is the constraint that NU6.2 added.

The proof is `Orchard/Proofs/Sound/InsecurePreNu6_2.lean` and
`Orchard/Proofs/Sound/Statement.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Orchard.Proofs

variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

/-- The Action statement follows from the circuit together with the constraint it
is missing. -/
theorem action_sound_of_anchored (h : Action c instances)
    (anchored : (view c instances).mulBase = (view c instances).witness.gdOld)
    (pub : Orchard.Spec.PrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux, (view c instances).Decodes aux ∧ Orchard.Spec.ActionStatement generators pub aux :=
  action_statement generators (facts generators constants Pasta.q_nsmul h) anchored pub encodes

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.InsecurePreNu6_2.action_sound_of_anchored

end Orchard.Circuit.InsecurePreNu6_2
