module

public import Orchard.Proofs.Hypotheses
public import Halo2.Proofs.Axioms
public import Orchard.Proofs.InsecurePreNu6_2.Generators
public import Orchard.Proofs.Sound.InsecurePreNu6_2
public import Orchard.Proofs.Complete.InsecurePreNu6_2
public import Orchard.Proofs.Sound.Statement

/-!
# The circuit before NU6.2 and the Action statement

Soundness and completeness of the circuit, about the same things as for the circuit
from NU6.2 (`Orchard/Proofs/FixedPostNu6_2.lean`): the Action statement
`Orchard.Spec.ActionStatement`, the declared values `view` of an assignment, the
relations `View.Encodes` and `View.Decodes`, and the generators `generators`.

The circuit does not establish the same statement as the circuit from NU6.2.
Variable-base multiplication computes `[ivk] g_d_old` only if the base that its
incomplete-addition rows add is `g_d_old`, and this circuit does not constrain those
cells: `not_sound` of `Orchard/Proofs/InsecurePreNu6_2/Counterexample.lean` gives an
input that it accepts and the statement does not. Its soundness theorem therefore takes
the constraint that NU6.2 added as a hypothesis.

- `Accepts pub aux`: some assignment satisfies the circuit, with public inputs that
  encode `pub` and witnesses that hold `aux`. `AcceptsAnchored pub aux`: the
  assignment also satisfies the constraint that the circuit lacks.
- Soundness, proved, of the assignments that satisfy the missing constraint:
  `action_sound_of_anchored`, and in terms of `AcceptsAnchored`,
  `AcceptsAnchored.statement`. The proof is
  `Orchard/Proofs/Sound/InsecurePreNu6_2.lean` and
  `Orchard/Proofs/Sound/Statement.lean`.
- Completeness, proved: `action_complete`, and in terms of `AcceptsAnchored`,
  `AcceptsAnchored.of_statement`. `ActionComplete` is the proposition that the first
  proves. It takes no hypothesis that the other versions do not, and concludes
  `AcceptsAnchored`, which implies `Accepts` (`AcceptsAnchored.accepts`). The proof is
  `Orchard/Proofs/Complete/InsecurePreNu6_2.lean`.
- Without the missing constraint: `Accepts.of_insecureUnanchored`. The circuit
  accepts every primary and auxiliary input that meet the conditions of the statement
  other than diversified address integrity (`ExceptAddressIntegrity`) and no
  exceptional case of Sinsemilla, and whose `pk_d_old` is `[flipped k + 2^254] g_d_old` for
  `k = ivk + t_q`: the incomplete additions then add `-g_d_old`. That point is not
  `[ivk] g_d_old` in general, and `Orchard/Proofs/InsecurePreNu6_2/Counterexample.lean`
  gives an input for which it is not, which the circuit accepts and the statement does
  not.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec Orchard.Proofs Orchard.Proofs.Complete

/-- Some assignment satisfies the circuit, with public inputs that encode `pub` and
witnesses that hold `aux`. -/
def Accepts (pub : PrimaryInput) (aux : AuxiliaryInput) : Prop :=
  ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
    Action c instances ∧ (view c instances).Encodes pub ∧ (view c instances).Decodes aux

/-- Some assignment satisfies the circuit and the constraint it lacks, that the base
of the incomplete-addition rows of `[ivk] g_d_old` is `g_d_old`, with public inputs
that encode `pub` and witnesses that hold `aux`. -/
def AcceptsAnchored (pub : PrimaryInput) (aux : AuxiliaryInput) : Prop :=
  ∃ (c : Action.Cells Fp) (instances : Nat → Nat → Fp),
    Action c instances ∧ (view c instances).mulBase = (view c instances).witness.gdOld ∧
      (view c instances).Encodes pub ∧ (view c instances).Decodes aux

/-- An assignment that satisfies the constraint the circuit lacks satisfies the
circuit. -/
theorem AcceptsAnchored.accepts {pub : PrimaryInput} {aux : AuxiliaryInput}
    (h : AcceptsAnchored pub aux) : Accepts pub aux := by
  obtain ⟨c, instances, circuit, -, encodes, decodes⟩ := h
  exact ⟨c, instances, circuit, encodes, decodes⟩

/-! ## Soundness -/

section Sound
variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

/-- The Action statement follows from the circuit together with the constraint it
is missing. -/
theorem action_sound_of_anchored (h : Action c instances)
    (anchored : (view c instances).mulBase = (view c instances).witness.gdOld)
    (pub : Orchard.Spec.PrimaryInput) (encodes : (view c instances).Encodes pub) :
    ∃ aux, (view c instances).Decodes aux ∧ Orchard.Spec.ActionStatement generators pub aux :=
  action_statement generators (facts generators constants q_nsmul h) anchored pub encodes

end Sound

/-- A primary and an auxiliary input that the circuit accepts with an assignment
that satisfies the constraint it lacks satisfy the Action statement. -/
theorem AcceptsAnchored.statement {pub : PrimaryInput} {aux : AuxiliaryInput}
    (h : AcceptsAnchored pub aux) : ActionStatement generators pub aux := by
  obtain ⟨c, instances, circuit, anchored, encodes, decodes⟩ := h
  obtain ⟨aux', decodes', statement⟩ :=
    action_sound_of_anchored circuit anchored pub encodes
  exact decodes'.unique decodes ▸ statement

/-! ## Completeness -/

/-- The statement of completeness of the circuit before NU6.2: it accepts every
primary and auxiliary input that satisfy the Action statement and meet no exceptional
case of Sinsemilla, with an assignment that also satisfies the constraint the circuit
lacks. `action_complete` proves it. -/
def ActionComplete : Prop :=
  ∀ (pub : PrimaryInput) (aux : AuxiliaryInput),
    ActionStatement generators pub aux → NoExceptionalCase generators pub aux →
      AcceptsAnchored pub aux

/-- The circuit accepts every primary and auxiliary input that satisfy the Action
statement and meet no exceptional case of Sinsemilla, with an assignment that also
satisfies the constraint the circuit lacks. -/
theorem action_complete : ActionComplete :=
  complete generators constants q_nsmul

/-- A primary and an auxiliary input that satisfy the Action statement and meet no
exceptional case of Sinsemilla are accepted by the circuit, with an assignment that
satisfies the constraint it lacks. -/
theorem AcceptsAnchored.of_statement {pub : PrimaryInput} {aux : AuxiliaryInput}
    (h : ActionStatement generators pub aux)
    (noExceptionalCase : NoExceptionalCase generators pub aux) :
    AcceptsAnchored pub aux :=
  action_complete pub aux h noExceptionalCase

/-! ## Without the constraint the circuit lacks -/

open Halo2.Gadgets.Ecc.Mul (scalar) in
open Halo2.Gadgets.Ecc.Mul.InsecureUnanchored (flipped) in
/-- A primary and an auxiliary input that meet the conditions of the Action statement
other than diversified address integrity and no exceptional case of Sinsemilla, and
whose `pk_d_old` is `[flipped k + 2^254] g_d_old` for `k = ivk + t_q` and the `ivk`
that `Commit^ivk` is, are accepted by the circuit. -/
theorem Accepts.of_insecureUnanchored {pub : PrimaryInput} {aux : AuxiliaryInput}
    (h : ExceptAddressIntegrity generators pub aux)
    (noExceptionalCase : NoExceptionalCase generators pub aux) {ivk : Fp}
    (hivk : commitIvk generators aux.rivk (Ecc.extract aux.ak) aux.nk = some ivk)
    (hpkd : (aux.pkdOld : Point) = (flipped (scalar ivk) + 2 ^ 254) • (aux.gdOld : Point)) :
    Accepts pub aux :=
  complete_insecureUnanchored generators constants q_nsmul pub aux h noExceptionalCase hivk hpkd

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms
  Orchard.Circuit.InsecurePreNu6_2.action_sound_of_anchored
  Orchard.Circuit.InsecurePreNu6_2.AcceptsAnchored.statement
  Orchard.Circuit.InsecurePreNu6_2.action_complete
  Orchard.Circuit.InsecurePreNu6_2.AcceptsAnchored.of_statement
  Orchard.Circuit.InsecurePreNu6_2.AcceptsAnchored.accepts
  Orchard.Circuit.InsecurePreNu6_2.Accepts.of_insecureUnanchored
  Orchard.Circuit.InsecurePreNu6_2.constants

end Orchard.Circuit.InsecurePreNu6_2
