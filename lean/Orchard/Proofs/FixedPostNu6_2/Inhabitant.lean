module

public import Orchard.Proofs.Inhabitant
public import Orchard.Proofs.FixedPostNu6_2
import Halo2.Proofs.Axioms

/-!
# A primary and an auxiliary input that the circuit from NU6.2 accepts

Soundness would hold of a circuit that no assignment satisfies. This module rules that
out for the circuit from NU6.2:

- `accepts`: the circuit accepts `pub` and `aux`, so some assignment satisfies it.

`Orchard/Proofs/Inhabitant.lean` gives the input as numbers, and proves that it
satisfies the Action statement (`statement`) and meets no exceptional case of Sinsemilla
(`noExceptionalCase`). Completeness gives the rest.
-/

@[expose] public section

namespace Orchard.Circuit.FixedPostNu6_2.Inhabitant
open Orchard.Proofs.Inhabitant (pub aux statement noExceptionalCase)

/-- The circuit from NU6.2 accepts the input. -/
theorem accepts : Accepts pub aux :=
  .of_statement statement noExceptionalCase

/-! ## The axioms the theorem depends on -/

open Halo2.Proofs in
assert_axioms accepts

end Orchard.Circuit.FixedPostNu6_2.Inhabitant
