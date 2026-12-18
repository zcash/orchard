module

public import Orchard.Proofs.Inhabitant
public import Orchard.Proofs.PostNu6_3
import Halo2.Proofs.Axioms

/-!
# A primary and an auxiliary input that the circuit from NU6.3 accepts

Soundness would hold of a circuit that no assignment satisfies. This module rules that
out for the circuit from NU6.3:

- `accepts`: the circuit accepts `pubNu6_3` and `aux`, so some assignment satisfies it.

`Orchard/Proofs/Inhabitant.lean` gives the input as numbers, and proves that it
satisfies the Action statement from NU6.3 (`statementNu6_3`) and meets no exceptional
case of Sinsemilla (`noExceptionalCase`). Completeness gives the rest.
-/

@[expose] public section

namespace Orchard.Circuit.PostNu6_3.Inhabitant
open Orchard.Proofs.Inhabitant (pubNu6_3 aux statementNu6_3 noExceptionalCase)

/-- The circuit from NU6.3 accepts the input, with `disableCrossAddress` false. -/
theorem accepts : Accepts pubNu6_3 aux :=
  .of_statement statementNu6_3 noExceptionalCase

/-! ## The axioms the theorem depends on -/

open Halo2.Proofs in
assert_axioms accepts

end Orchard.Circuit.PostNu6_3.Inhabitant
