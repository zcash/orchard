module

public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Orchard.Proofs.Sound.InsecurePreNu6_2.CommitIvk
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Merkle
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Mul
public import Orchard.Proofs.Sound.InsecurePreNu6_2.NoteCommit
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Nullifier
public import Orchard.Proofs.Sound.InsecurePreNu6_2.SpendAuth
public import Orchard.Proofs.Sound.InsecurePreNu6_2.ValueCommit
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Values
public import Orchard.Proofs.Sound.InsecurePreNu6_2.WellTyped
public import Orchard.Proofs.Sound.Connect

/-!
# What the circuit before NU6.2 establishes of its declared values

The soundness proof of the circuit, up to the Action statement: `facts`, that an
assignment that satisfies the circuit establishes `Orchard.Proofs.Facts` of its
view, given `Constants params` and the order of the group. It is the text of the
macro `action_circuit_connection` of `Orchard/Proofs/Sound/Connect.lean`, over the
lemmas of the modules of `Orchard/Proofs/Sound/InsecurePreNu6_2/`, which this module
gathers.

Variable-base multiplication computes `[ivk] g_d_old` only if the base that its
incomplete-addition rows add is `g_d_old`, and this circuit does not constrain those
cells: `anchored` cannot be proved of it, so `action_circuit_anchored` is not used
here. `action_sound_of_anchored` of `Orchard/Proofs/InsecurePreNu6_2.lean` takes it
as a hypothesis.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Orchard.Proofs

action_circuit_connection

end Orchard.Circuit.InsecurePreNu6_2
