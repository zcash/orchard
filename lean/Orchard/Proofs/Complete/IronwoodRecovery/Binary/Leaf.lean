module

public import Halo2.Proofs.Binary.Honest
public import Orchard.Proofs.Complete.IronwoodRecovery.Binary.Hashes
public import Orchard.Proofs.Complete.IronwoodRecovery.Binary.Honest
public import Orchard.Proofs.IronwoodRecovery.Binary.Rel.Calls
public import Orchard.Proofs.IronwoodRecovery.Binary.Tree

/-!
# The templates `leaf` and `order the children`, satisfied

For the two templates of the binary transcription that every path of the rehashed tree
starts from and that every level holds: `fill`, the witness that satisfies the template
and then goes on as a given witness; `fill_shift`, that after the template it is the
given witness; `complete`, that a segment whose witness is filled satisfies the
constraints; and `out`, what the outputs of such a segment are.

- `order the children` is filled on its node, its bit of the position, and its sibling,
  with the words that swap the two when the bit is one.
- `leaf` is filled, on the 255 bits of `cm_x` and of `ρ` that it is given, with the
  witness of its compression of those bits, each followed by a zero.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery.Binary
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec

variable {F : Type}

namespace Segment.«order the children»

/-- The witness that satisfies `order the children` on its inputs: the bits of its
slots, and then the witness `w`. -/
def fill («node» : Vector (BitVec 32) 8) («position bit» : BitVec 1)
    («sibling» : Vector (BitVec 32) 8) (w : Witness) : Witness :=
  Witness.fillSlots (((unwords «node» ^^^ unwords «sibling») &&&
    BitVec.fill 256 («position bit».getLsbD 0)) : BitVec 256) w

/-- After the slots of `order the children`, the witness is the witness that it was
filled before. -/
theorem fill_shift («node» : Vector (BitVec 32) 8) («position bit» : BitVec 1)
    («sibling» : Vector (BitVec 32) 8) (w : Witness) :
    (fill «node» «position bit» «sibling» w).shift layout.size = w :=
  Witness.shift_fillSlots _ _ _ rfl

/-- A segment `order the children` whose witness is filled on its inputs satisfies the
constraints. -/
theorem complete (s : Segment.«order the children» F) (_ : s.Rel)
    {«node» : Vector (BitVec 32) 8} {«position bit» : BitVec 1}
    {«sibling» : Vector (BitVec 32) 8} {w : Witness} (p0 : s.«node» = «node»)
    (p1 : s.«position bit» = «position bit») (p2 : s.«sibling» = «sibling»)
    (hw : s.toWitness = fill «node» «position bit» «sibling» w) : s.Constraints := by
  subst p0 p1 p2
  exact ⟨Witness.slots_of_fillSlots ((Witness.shift_zero _).trans hw) 0⟩

/-- The outputs of a segment `order the children` whose witness is filled on its
inputs. -/
theorem out (s : Segment.«order the children» F) (_ : s.Rel) {«node» : Vector (BitVec 32) 8}
    {«position bit» : BitVec 1} {«sibling» : Vector (BitVec 32) 8} {w : Witness}
    (p0 : s.«node» = «node») (p1 : s.«position bit» = «position bit»)
    (p2 : s.«sibling» = «sibling»)
    (hw : s.toWitness = fill «node» «position bit» «sibling» w) :
    s.«left» = (if «position bit».getLsbD 0 then «sibling» else «node») ∧
      s.«right» = (if «position bit».getLsbD 0 then «node» else «sibling») := by
  subst p0 p1 p2
  exact ordered s (Witness.slots_of_fillSlots ((Witness.shift_zero _).trans hw) 0)

end Segment.«order the children»

namespace Segment.«leaf»

/-- The witness that satisfies `leaf` on the bits `cmx` and `rho`: the bits of the
compression, and then the witness `w`. -/
def fill (cmx rho : BitVec 255) (w : Witness) : Witness :=
  Segment.«BLAKE3 derive-key block».fill (leafBlock cmx rho 0#1 0#1) w

/-- After the slots and the derived forms of `leaf`, the witness is the witness that it
was filled before. -/
theorem fill_shift (cmx rho : BitVec 255) (w : Witness) :
    (fill cmx rho w).shift layout.size = w :=
  Witness.shift_of_shift (Witness.shift_zero _) (Segment.«BLAKE3 derive-key block».fill_shift _ _)

/-- What a filled segment `leaf` holds: the words that it compresses, and the witness of
its compression. -/
theorem parts (s : Segment.«leaf» F) {cmx rho : BitVec 255} {w : Witness} (p0 : s.«cmx» = cmx)
    (p1 : s.«rho» = rho) (hw : s.toWitness = fill cmx rho w) :
    s.«BLAKE3 derive-key block».«m» = leafBlock cmx rho 0#1 0#1 ∧
      s.«BLAKE3 derive-key block».toWitness =
        Segment.«BLAKE3 derive-key block».fill (leafBlock cmx rho 0#1 0#1) w := by
  subst p0 p1
  exact ⟨rfl, (Witness.shift_zero _).trans hw⟩

/-- A segment `leaf` whose witness is filled on its bits satisfies the constraints. -/
theorem complete (s : Segment.«leaf» F) (r : s.Rel) {cmx rho : BitVec 255} {w : Witness}
    (p0 : s.«cmx» = cmx) (p1 : s.«rho» = rho) (hw : s.toWitness = fill cmx rho w) :
    s.Constraints := by
  obtain ⟨q, t⟩ := parts s p0 p1 hw
  exact ⟨Segment.«BLAKE3 derive-key block».complete s.«BLAKE3 derive-key block»
    («rel_BLAKE3 derive-key block» s r) q t⟩

/-- The words that the compression of a filled segment `leaf` gives are the words of the
hash of the leaf. -/
theorem out (s : Segment.«leaf» F) (r : s.Rel) {cmx rho : BitVec 255} {w : Witness}
    (p0 : s.«cmx» = cmx) (p1 : s.«rho» = rho) (hw : s.toWitness = fill cmx rho w) :
    s.«BLAKE3 derive-key block».«h» = leafNode cmx rho := by
  obtain ⟨q, t⟩ := parts s p0 p1 hw
  exact deriveKeyBlock_of_key (by decide) (Segment.«BLAKE3 derive-key block».out
    s.«BLAKE3 derive-key block» («rel_BLAKE3 derive-key block» s r) q t)

end Segment.«leaf»

end Orchard.Circuit.IronwoodRecovery.Binary
