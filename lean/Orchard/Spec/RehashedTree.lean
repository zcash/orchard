module

public import Halo2.Gadgets.Blake3.Spec
public import Orchard.Spec.IronwoodJoinSplit
meta import Halo2.Gadgets.Blake3.Spec
meta import Orchard.Spec.IronwoodJoinSplit

/-!
# The hashes of the rehashed commitment tree

The hash of a leaf and the hash of a node of the rehashed commitment tree, as
`src/circuit/recovery/tree.rs` computes them: the BLAKE3 key derivation mode, with a
context string for the leaves and one for each level of nodes.

BLAKE3 is `Blake3.deriveKey` of `Halo2/Gadgets/Blake3/Spec.lean`, to be read there
against the BLAKE3 paper. A context string is the byte sequence of its characters,
which are ASCII, and a byte sequence is the sequence of its bits, as in
`Orchard/Spec/IronwoodJoinSplit.lean`. A hash is the integer that its 32 bytes encode,
the least significant first, as `MerkleRehash` has it.

This file does not depend on any circuit, and nothing here is proved. `Fin.ofNat`
makes the integer of a derived key a `MerkleRehash` by reducing it modulo `2^256`. That
changes no hash, since a derived key is 32 bytes: `rehashLeaf_eq` and `rehashNode_eq` of
`Orchard/Proofs/IronwoodRecovery/RehashKeys.lean` prove that each hash is the integer of
the derived key itself.
-/

@[expose] public section

namespace Orchard.Spec
open Halo2.Gadgets Halo2.Gadgets.Pasta

/-- The context string of the hash of a leaf. -/
def rehashLeafContext : List Bool := Blake3.ofString "Zcash Ironwood recovery leaf v1"

/-- The ASCII characters of a number in decimal, with no leading zeros. -/
def decimal (n : ℕ) : List ℕ :=
  if n = 0 then [48] else (Nat.digits 10 n).reverse.map (48 + ·)

/-- The context string of the hash of a node at a level: a prefix, then the level in
decimal. Level `0` is the level whose children are leaves. -/
def rehashNodeContext (level : ℕ) : List Bool :=
  Blake3.ofString "Zcash Ironwood recovery interior node v1, level " ++
    Blake3.ofBytes (decimal level)

/-- The hash of the leaf of a note in the rehashed tree: the key that BLAKE3 derives
under the context string of a leaf from the 32 bytes of the note's `cm_x`, then the 32
bytes of its `ρ`, each `I2LEOSP_256` of the field element. -/
def rehashLeaf (cmx rho : Fp) : MerkleRehash :=
  Fin.ofNat (2 ^ 256)
    (Blake3.deriveKey rehashLeafContext (i2lebsp 256 cmx.val ++ i2lebsp 256 rho.val))

/-- The hash of a node of the rehashed tree: the key that BLAKE3 derives under the
context string of the node's level from the 32 bytes of the left child, then the 32
bytes of the right child. -/
def rehashNode (level : ℕ) (left right : MerkleRehash) : MerkleRehash :=
  Fin.ofNat (2 ^ 256)
    (Blake3.deriveKey (rehashNodeContext level) (i2lebsp 256 left.val ++ i2lebsp 256 right.val))

-- The context string of a level is the UTF-8 encoding of the string that the Rust
-- formats, for every level of the tree and for levels of more decimal digits.
#guard (List.range 32 ++ [99, 100, 4294967296]).all fun level =>
  rehashNodeContext level = Blake3.ofBytes
    (s!"Zcash Ironwood recovery interior node v1, level {level}".toUTF8.toList.map UInt8.toNat)

-- The hashes of three leaves, as `leaf_digest` of `src/circuit/recovery/tree.rs` gives
-- them: of `cm_x = 0` and `ρ = 0`, of `cm_x = 1` and `ρ = 2`, and of `cm_x = p - 1` and
-- a `ρ` above `2^128`. The test `leaf_and_node_digests_are_those_of_the_lean_specification`
-- of that Rust module asserts these values and the six after them of the same inputs.
#guard (rehashLeaf 0 0).val =
  Blake3.ofHex "49b1592242d1f094c4fa47256e80b33fa01a66d5aa8c7501d89cec5f0117c63d"
#guard (rehashLeaf 1 2).val =
  Blake3.ofHex "07b2b8a24412bb55dba120dcdea8b98d1c467da1c15cfd9557ed892fd0c7c543"
#guard (rehashLeaf (-1) 0x112233445566778801234567_89abcdef0fedcba987654321).val =
  Blake3.ofHex "52e9e8c8dea430de84a868ef04ffc7e9520626e3ec0f79ef23a2e428a1c92aa9"

-- The hashes of the node of the first two of those leaves at levels of one and of two
-- decimal digits, and of the two in the other order, as `parent` gives them.
#guard (rehashNode 0 (rehashLeaf 0 0) (rehashLeaf 1 2)).val =
  Blake3.ofHex "a75a2dd2c0d6c2c0c4a4b89b4fd16981a9cb917793c8a11ca4305ffa40db2927"
#guard (rehashNode 1 (rehashLeaf 0 0) (rehashLeaf 1 2)).val =
  Blake3.ofHex "d90b4b05f939bc1713ec8febeec412149ff4bc4cdfbb4738edcc7e428e466a9d"
#guard (rehashNode 9 (rehashLeaf 0 0) (rehashLeaf 1 2)).val =
  Blake3.ofHex "6a4137c44531f8ab9e01d599423b289d9f7ccc8f854d9050084dd93597dd0b4d"
#guard (rehashNode 10 (rehashLeaf 0 0) (rehashLeaf 1 2)).val =
  Blake3.ofHex "8a182c26f09a392d64201830c08495138e835c0848e3c1f0716e4a7ed03ce399"
#guard (rehashNode 31 (rehashLeaf 0 0) (rehashLeaf 1 2)).val =
  Blake3.ofHex "4c9283caa292386e2b6374e407d40fd7e2beef0f2d33f989ae5a6587d01749b7"
#guard (rehashNode 0 (rehashLeaf 1 2) (rehashLeaf 0 0)).val =
  Blake3.ofHex "3bfc9a84024d05e406907f422d5139c7579c16d76f5994724899b9f25f69efdc"

end Orchard.Spec
