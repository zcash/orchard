module

public import Orchard.Circuit.IronwoodRecovery
public import Orchard.Proofs.IronwoodRecovery.View

/-!
# The paths and the positions that the binary circuit takes

The binary circuit of the IronwoodJoinSplit proof takes the path and the position of each
input in the rehashed tree as inputs of its own, which the arithmetic circuit does not
declare. Its segment `membership_old_1` checks the first input and `membership_old_2` the
second. Each holds the levels `level #0` to `level #31`, from the leaf up, and level `k`
takes the sibling at that level as its `sibling` and bit `k` of the position as its
`position bit`, which is the order in which `Orchard.Spec.rehashedRoot` reads them.

- `paths` and `positions` read them from the witness of the binary circuit.
- `BinaryRelations` is what the binary circuit constrains of an assignment of the
  arithmetic circuit, over those paths and positions, and is a hypothesis of every
  theorem about the whole circuit.

A sibling is eight words, the low word first, of 32 bits each, the low bit first: the bits
of the 32 bytes of the hash in order, each byte the low bit first. A `MerkleRehash` is the
integer that those bytes encode, least significant first, so it is `unwords` of the words.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Binary Halo2.Gadgets.Pasta Orchard.Spec

/-- The hash of the rehashed tree that eight words hold, the low word first. -/
def rehash (w : Vector (BitVec 32) 8) : MerkleRehash :=
  (unwords w).toFin

/-- The siblings that `membership_old_1` takes, from the leaf up. -/
def Binary.Segment.«membership_old_1».path (m : Binary.Segment.«membership_old_1» Fp) :
    Vector MerkleRehash 32 := #v[
    rehash m.«level #0».«sibling»,
    rehash m.«level #1».«sibling»,
    rehash m.«level #2».«sibling»,
    rehash m.«level #3».«sibling»,
    rehash m.«level #4».«sibling»,
    rehash m.«level #5».«sibling»,
    rehash m.«level #6».«sibling»,
    rehash m.«level #7».«sibling»,
    rehash m.«level #8».«sibling»,
    rehash m.«level #9».«sibling»,
    rehash m.«level #10».«sibling»,
    rehash m.«level #11».«sibling»,
    rehash m.«level #12».«sibling»,
    rehash m.«level #13».«sibling»,
    rehash m.«level #14».«sibling»,
    rehash m.«level #15».«sibling»,
    rehash m.«level #16».«sibling»,
    rehash m.«level #17».«sibling»,
    rehash m.«level #18».«sibling»,
    rehash m.«level #19».«sibling»,
    rehash m.«level #20».«sibling»,
    rehash m.«level #21».«sibling»,
    rehash m.«level #22».«sibling»,
    rehash m.«level #23».«sibling»,
    rehash m.«level #24».«sibling»,
    rehash m.«level #25».«sibling»,
    rehash m.«level #26».«sibling»,
    rehash m.«level #27».«sibling»,
    rehash m.«level #28».«sibling»,
    rehash m.«level #29».«sibling»,
    rehash m.«level #30».«sibling»,
    rehash m.«level #31».«sibling»]

/-- The position that `membership_old_1` takes, of the bit that each level takes. -/
def Binary.Segment.«membership_old_1».position (m : Binary.Segment.«membership_old_1» Fp) :
    Fin (2 ^ 32) := (unwords #v[
    m.«level #0».«position bit»,
    m.«level #1».«position bit»,
    m.«level #2».«position bit»,
    m.«level #3».«position bit»,
    m.«level #4».«position bit»,
    m.«level #5».«position bit»,
    m.«level #6».«position bit»,
    m.«level #7».«position bit»,
    m.«level #8».«position bit»,
    m.«level #9».«position bit»,
    m.«level #10».«position bit»,
    m.«level #11».«position bit»,
    m.«level #12».«position bit»,
    m.«level #13».«position bit»,
    m.«level #14».«position bit»,
    m.«level #15».«position bit»,
    m.«level #16».«position bit»,
    m.«level #17».«position bit»,
    m.«level #18».«position bit»,
    m.«level #19».«position bit»,
    m.«level #20».«position bit»,
    m.«level #21».«position bit»,
    m.«level #22».«position bit»,
    m.«level #23».«position bit»,
    m.«level #24».«position bit»,
    m.«level #25».«position bit»,
    m.«level #26».«position bit»,
    m.«level #27».«position bit»,
    m.«level #28».«position bit»,
    m.«level #29».«position bit»,
    m.«level #30».«position bit»,
    m.«level #31».«position bit»]).toFin

/-- The siblings that `membership_old_2` takes, from the leaf up. -/
def Binary.Segment.«membership_old_2».path (m : Binary.Segment.«membership_old_2» Fp) :
    Vector MerkleRehash 32 := #v[
    rehash m.«level #0».«sibling»,
    rehash m.«level #1».«sibling»,
    rehash m.«level #2».«sibling»,
    rehash m.«level #3».«sibling»,
    rehash m.«level #4».«sibling»,
    rehash m.«level #5».«sibling»,
    rehash m.«level #6».«sibling»,
    rehash m.«level #7».«sibling»,
    rehash m.«level #8».«sibling»,
    rehash m.«level #9».«sibling»,
    rehash m.«level #10».«sibling»,
    rehash m.«level #11».«sibling»,
    rehash m.«level #12».«sibling»,
    rehash m.«level #13».«sibling»,
    rehash m.«level #14».«sibling»,
    rehash m.«level #15».«sibling»,
    rehash m.«level #16».«sibling»,
    rehash m.«level #17».«sibling»,
    rehash m.«level #18».«sibling»,
    rehash m.«level #19».«sibling»,
    rehash m.«level #20».«sibling»,
    rehash m.«level #21».«sibling»,
    rehash m.«level #22».«sibling»,
    rehash m.«level #23».«sibling»,
    rehash m.«level #24».«sibling»,
    rehash m.«level #25».«sibling»,
    rehash m.«level #26».«sibling»,
    rehash m.«level #27».«sibling»,
    rehash m.«level #28».«sibling»,
    rehash m.«level #29».«sibling»,
    rehash m.«level #30».«sibling»,
    rehash m.«level #31».«sibling»]

/-- The position that `membership_old_2` takes, of the bit that each level takes. -/
def Binary.Segment.«membership_old_2».position (m : Binary.Segment.«membership_old_2» Fp) :
    Fin (2 ^ 32) := (unwords #v[
    m.«level #0».«position bit»,
    m.«level #1».«position bit»,
    m.«level #2».«position bit»,
    m.«level #3».«position bit»,
    m.«level #4».«position bit»,
    m.«level #5».«position bit»,
    m.«level #6».«position bit»,
    m.«level #7».«position bit»,
    m.«level #8».«position bit»,
    m.«level #9».«position bit»,
    m.«level #10».«position bit»,
    m.«level #11».«position bit»,
    m.«level #12».«position bit»,
    m.«level #13».«position bit»,
    m.«level #14».«position bit»,
    m.«level #15».«position bit»,
    m.«level #16».«position bit»,
    m.«level #17».«position bit»,
    m.«level #18».«position bit»,
    m.«level #19».«position bit»,
    m.«level #20».«position bit»,
    m.«level #21».«position bit»,
    m.«level #22».«position bit»,
    m.«level #23».«position bit»,
    m.«level #24».«position bit»,
    m.«level #25».«position bit»,
    m.«level #26».«position bit»,
    m.«level #27».«position bit»,
    m.«level #28».«position bit»,
    m.«level #29».«position bit»,
    m.«level #30».«position bit»,
    m.«level #31».«position bit»]).toFin

/-- The witness of the binary circuit: the bit in each slot, the bit of each derived form,
and the cells of the assignment of the arithmetic circuit that it binds. -/
def binaryWitness (c : Arithmetic.Circuit.Cells Fp) (slot derived : ℕ → Bool) :
    Binary.Segment.«circuit» Fp :=
  { slot, derived, cells := Arithmetic.Circuit.binaryBound c }

/-- The path of each input that the binary circuit takes. -/
def paths (c : Arithmetic.Circuit.Cells Fp) (slot derived : ℕ → Bool) :
    Vector (Vector MerkleRehash 32) 2 :=
  #v[(binaryWitness c slot derived).«membership_old_1».path,
    (binaryWitness c slot derived).«membership_old_2».path]

/-- The position of each input that the binary circuit takes. -/
def positions (c : Arithmetic.Circuit.Cells Fp) (slot derived : ℕ → Bool) :
    Vector (Fin (2 ^ 32)) 2 :=
  #v[(binaryWitness c slot derived).«membership_old_1».position,
    (binaryWitness c slot derived).«membership_old_2».position]

/-- What the binary circuit constrains of an assignment of the arithmetic circuit, with
the rehashed tree of `params`:

- `sound`: of every assignment of the whole circuit, the digest words of each BLAKE2b-512
  call are the hash of its input nibbles (`Blake2bBindings`), and the root cells of each
  input are the root of the path and the position that the binary circuit takes
  (`Membership`); and
- `complete`: for every assignment of the arithmetic circuit of which both relations hold,
  with some paths and positions, some bits satisfy the binary circuit, which takes those
  paths and positions.

The binary circuit computes the hashes of the rehashed tree with BLAKE3, so the relations
hold only with the parameters whose `rehashLeaf` and `rehashNode` are those hashes. -/
structure BinaryRelations (params : JoinSplitParams) : Prop where
  sound {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp} {slot derived : ℕ → Bool} :
    IronwoodJoinSplit c instances slot derived →
      Blake2bBindings c ∧ Membership params c (paths c slot derived) (positions c slot derived)
  complete {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp}
      {path : Vector (Vector MerkleRehash 32) 2} {pos : Vector (Fin (2 ^ 32)) 2} :
    Arithmetic.Circuit c instances → Blake2bBindings c → Membership params c path pos →
      ∃ slot derived : ℕ → Bool,
        Binary.Circuit slot derived (Arithmetic.Circuit.binaryBound c)
          ∧ paths c slot derived = path ∧ positions c slot derived = pos

end Orchard.Circuit.IronwoodRecovery
