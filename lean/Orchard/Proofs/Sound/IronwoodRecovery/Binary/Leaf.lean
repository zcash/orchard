module

public import Halo2.Proofs.Binary.Tactic
public import Halo2.Proofs.Binary.Words
public import Orchard.Circuit.IronwoodRecovery.Binary
public import Orchard.Proofs.IronwoodRecovery.Binary.Rel.Calls
public import Orchard.Proofs.Sound.IronwoodRecovery.Binary.Hashes
public import Orchard.Proofs.IronwoodRecovery.Binary.Tree

/-!
# What the templates `leaf` and `order the children` compute

`sound` of the two templates of the binary transcription that every path of the rehashed
tree starts from and that every level holds:

- the constraints of `order the children` make its `left` and its `right` the node and the
  sibling, the node on the left exactly when the bit of the position is zero; and
- the constraints of `leaf` make the words of its compression the hash of the leaf of two
  cells that are bound to the bits of the two fields that it is given.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery.Binary
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec

variable {F : Type}

namespace Segment.«order the children»

/-- `order the children` orders: the node is the left child exactly when the bit of the
position is zero. -/
theorem sound (s : Segment.«order the children» F) (h : s.Constraints) (_ : s.Rel) :
    s.«left» = (if s.«position bit».getLsbD 0 then s.«sibling» else s.«node») ∧
      s.«right» = (if s.«position bit».getLsbD 0 then s.«node» else s.«sibling») :=
  ordered s h.slots0

end Segment.«order the children»

namespace Segment.«leaf»

/-- The words that the compression of `leaf` gives are the hash of the leaf of two cells
that are bound to the bits of the two fields that `leaf` is given. -/
theorem sound (s : Segment.«leaf» F) (h : s.Constraints) (r : s.Rel) {cmx rho : Fp}
    (hc : Binding modulus cmx s.«cmx») (hr : Binding modulus rho s.«rho») :
    rehash s.«BLAKE3 derive-key block».«h» = rehashLeaf cmx rho :=
  rehash_leaf_of_bindings (by decide) hc hr rfl rfl
    (Segment.«BLAKE3 derive-key block».sound s.«BLAKE3 derive-key block»
      h.«BLAKE3 derive-key block» («rel_BLAKE3 derive-key block» s r))

end Segment.«leaf»

end Orchard.Circuit.IronwoodRecovery.Binary
