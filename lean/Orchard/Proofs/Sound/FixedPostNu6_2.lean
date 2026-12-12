module

public import Orchard.Proofs.FixedPostNu6_2.Constants
public import Orchard.Proofs.Sound.FixedPostNu6_2.CommitIvk
public import Orchard.Proofs.Sound.FixedPostNu6_2.Merkle
public import Orchard.Proofs.Sound.FixedPostNu6_2.Mul
public import Orchard.Proofs.Sound.FixedPostNu6_2.NoteCommit
public import Orchard.Proofs.Sound.FixedPostNu6_2.Nullifier
public import Orchard.Proofs.Sound.FixedPostNu6_2.SpendAuth
public import Orchard.Proofs.Sound.FixedPostNu6_2.ValueCommit
public import Orchard.Proofs.Sound.FixedPostNu6_2.Values
public import Orchard.Proofs.Sound.FixedPostNu6_2.WellTyped
public import Orchard.Proofs.Sound.Connect

/-!
# What the circuit from NU6.2 establishes of its declared values

The soundness proof of the circuit, up to the Action statement:

- `facts`: an assignment that satisfies the circuit establishes
  `Orchard.Proofs.Facts` of its view, given `Constants params` and the order of the
  group; and
- `anchored`: the base of the incomplete-addition rows of `[ivk] g_d_old` is
  `g_d_old`.

Both are the text of the macros of `Orchard/Proofs/Sound/Connect.lean`, over the
lemmas of the modules of `Orchard/Proofs/Sound/FixedPostNu6_2/`, which this module
gathers. `action_sound` of `Orchard/Proofs/FixedPostNu6_2.lean` follows from the two
by `action_statement` of `Orchard/Proofs/Sound/Statement.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.FixedPostNu6_2
open Halo2 Halo2.Gadgets Orchard.Proofs

action_circuit_connection
action_circuit_anchored

end Orchard.Circuit.FixedPostNu6_2
