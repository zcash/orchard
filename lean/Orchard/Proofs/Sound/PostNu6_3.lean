module

public import Orchard.Proofs.PostNu6_3.Constants
public import Orchard.Proofs.Sound.PostNu6_3.CommitIvk
public import Orchard.Proofs.Sound.PostNu6_3.Merkle
public import Orchard.Proofs.Sound.PostNu6_3.Mul
public import Orchard.Proofs.Sound.PostNu6_3.NoteCommit
public import Orchard.Proofs.Sound.PostNu6_3.Nullifier
public import Orchard.Proofs.Sound.PostNu6_3.SpendAuth
public import Orchard.Proofs.Sound.PostNu6_3.ValueCommit
public import Orchard.Proofs.Sound.PostNu6_3.Values
public import Orchard.Proofs.Sound.PostNu6_3.WellTyped
public import Orchard.Proofs.Sound.Connect

/-!
# What the circuit from NU6.3 establishes of its declared values

The soundness proof of the circuit, up to the Action statement from NU6.3.

The circuit is the one from NU6.2 with one more region and one more public input.
Everything about the earlier statement is connected as it is for that circuit:
`facts` and `anchored` are the text of the macros of
`Orchard/Proofs/Sound/Connect.lean`, over the lemmas of the modules of
`Orchard/Proofs/Sound/PostNu6_3/`, which this module gathers.

The new region applies the "Orchard circuit checks" gate on four rows, with
`disableCrossAddress` in place of `v_old` and one coordinate of the old and new
addresses in place of the root and the anchor, so each row states that the flag is
zero or the two coordinates are equal (`cross_address_row`). `facts_nu6_3` is the
four rows over declared values, `Orchard.Proofs.FactsNu6_3`.

The shape of the region is the field `«post-NU 6.3 cross-address checks»` of the
circuit, and the gate of each row is a field of the shape. The equalities that tie
the cells of the region to the public input and to the cells of the witnessed points
are the fields `«post-NU 6.3 cross-address checks / …»` of the circuit.
-/

@[expose] public section

namespace Orchard.Circuit.PostNu6_3
open Halo2 Halo2.Gadgets Orchard.Proofs

action_circuit_connection
action_circuit_anchored

variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

/-- A row of the "Orchard circuit checks" gate whose `v_old` cell holds a flag, and
whose root and anchor cells hold two values: the flag is zero, or the values are
equal. -/
theorem cross_address_row {r : Region Halo2.Gadgets.Pasta.Fp} {offset : Int}
    {flag old new : Halo2.Gadgets.Pasta.Fp} (gate : Gate.«Orchard circuit checks» r offset)
    (flagCell : r.advice 0 offset = flag) (oldCell : r.advice 4 offset = old)
    (newCell : r.advice 5 offset = new) : flag * (old - new) = 0 := by
  subst flagCell oldCell newCell
  exact gate.«Either v_old = 0, or root = anchor»

/-- The four rows of the cross-address checks, over declared values. -/
theorem facts_nu6_3 (h : Action c instances) :
    FactsNu6_3 (view c instances) (Action.publicInputs instances).«disable_cross_address» where
  gdX :=
    cross_address_row h.«post-NU 6.3 cross-address checks».«Orchard circuit checks @ 0»
      h.«post-NU 6.3 cross-address checks / disableCrossAddress»
      h.«post-NU 6.3 cross-address checks / old g_d x»
      h.«post-NU 6.3 cross-address checks / new g_d x»
  gdY :=
    cross_address_row h.«post-NU 6.3 cross-address checks».«Orchard circuit checks @ 1»
      h.«post-NU 6.3 cross-address checks / disableCrossAddress #1»
      h.«post-NU 6.3 cross-address checks / old g_d y»
      h.«post-NU 6.3 cross-address checks / new g_d y»
  pkdX :=
    cross_address_row h.«post-NU 6.3 cross-address checks».«Orchard circuit checks @ 2»
      h.«post-NU 6.3 cross-address checks / disableCrossAddress #2»
      h.«post-NU 6.3 cross-address checks / old pk_d x»
      h.«post-NU 6.3 cross-address checks / new pk_d x»
  pkdY :=
    cross_address_row h.«post-NU 6.3 cross-address checks».«Orchard circuit checks @ 3»
      h.«post-NU 6.3 cross-address checks / disableCrossAddress #3»
      h.«post-NU 6.3 cross-address checks / old pk_d y»
      h.«post-NU 6.3 cross-address checks / new pk_d y»

end Orchard.Circuit.PostNu6_3
