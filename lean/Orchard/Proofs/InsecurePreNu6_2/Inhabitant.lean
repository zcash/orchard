module

public import Orchard.Proofs.Inhabitant
public import Orchard.Proofs.InsecurePreNu6_2
import Halo2.Proofs.Axioms

/-!
# A primary and an auxiliary input that the circuit before NU6.2 accepts

Soundness would hold of a circuit that no assignment satisfies. This module rules that
out for the circuit before NU6.2:

- `acceptsAnchored`: the circuit accepts `pub` and `aux`, with an assignment that also
  satisfies the constraint that the circuit lacks.
- `accepts`: the circuit accepts them, so some assignment satisfies it.

`Orchard/Proofs/Inhabitant.lean` gives the input as numbers, and proves that it
satisfies the Action statement (`statement`) and meets no exceptional case of Sinsemilla
(`noExceptionalCase`). Completeness gives the rest.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Inhabitant
open Orchard.Proofs.Inhabitant (pub aux statement noExceptionalCase)

/-- The circuit before NU6.2 accepts the input, with an assignment that also
satisfies the constraint it lacks. -/
theorem acceptsAnchored : AcceptsAnchored pub aux :=
  .of_statement statement noExceptionalCase

/-- The circuit before NU6.2 accepts the input. -/
theorem accepts : Accepts pub aux :=
  acceptsAnchored.accepts

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms acceptsAnchored accepts

end Orchard.Circuit.InsecurePreNu6_2.Inhabitant
