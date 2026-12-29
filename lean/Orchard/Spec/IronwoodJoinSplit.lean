module

public import Halo2.Gadgets.Blake2b.Spec
public import Orchard.Spec.Action

/-!
# The IronwoodJoinSplit statement

The IronwoodJoinSplit statement, as "The statement" of
<https://github.com/zcash/pqzcash/blob/main/ragu-pcs/statement-ironwood-joinsplit.md>
gives it, with the functions that it takes from ZIP 2005.

This file is meant to be read against that page. It does not depend on any circuit,
and nothing here is proved.

Naming follows the page, with `Old` and `New` for the `old` and `new` superscripts.
The page indexes inputs and outputs from one, and a `Fin 2` indexes them from zero.

## What comes from the Action statement

The statement shares its curve, its commitments, and its nullifier with the Action
statement, and they are the definitions of `Orchard/Spec/Action.lean`: `Params`,
`reprP`, `PointStar`, `noteCommit`, `commitIvk`, and `deriveNullifier`.

## Byte sequences

A byte sequence is the sequence of its bits, eight to a byte, the least significant
bit of each byte first. `LEBS2OSP` and `I2LEOSP` are then the identity and `I2LEBSP`,
and the concatenation of byte sequences is the concatenation of their bits.

## What comes from the halo2 Lean library

`PRF^expand` (protocol specification, § 5.4.2) is BLAKE2b-512 under a
personalization, and BLAKE2b-512 is `Blake2b.blake2b512` of
`Halo2/Gadgets/Blake2b/Spec.lean`, to be read there against RFC 7693.

## What is a parameter

The page leaves the hash of the rehashed tree open. It is not defined here, so it is
a parameter, as the fixed group elements of `Params` are.
-/

@[expose] public section

namespace Orchard.Spec
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc

/-! ## Parameters -/

/-- `MerkleRehash`, the type of the hashes of the rehashed commitment tree: a
256-bit hash, as the integer its bytes encode, least significant first. -/
abbrev MerkleRehash := Fin (2 ^ 256)

/-- `MerkleRehashDepth`, the depth of the rehashed commitment tree. -/
abbrev merkleRehashDepth : ℕ := 32

structure JoinSplitParams extends Params where
  /-- The hash of the leaf of a note in the rehashed tree, from the note's `cm_x`
  and `ρ`. -/
  rehashLeaf : (cmx rho : Fp) → MerkleRehash
  /-- The hash of a node of the rehashed tree from its two children. Level `0` is
  the level whose children are leaves. -/
  rehashNode : (level : ℕ) → (left right : MerkleRehash) → MerkleRehash

variable (params : JoinSplitParams)

/-! ## The functions of ZIP 2005 -/

/-- The byte sequence of one byte. -/
def byte (b : ℕ) : List Bool := i2lebsp 8 b

/-- The personalization of `PRF^expand`, `"Zcash_ExpandSeed"`. -/
def expandSeed : List Bool :=
  Blake2b.ofBytes [90, 99, 97, 115, 104, 95, 69, 120, 112, 97, 110, 100, 83, 101, 101, 100]

/-- `LEOS2IP_512(PRF^expand_key(t))`, where
`PRF^expand_key(t) = BLAKE2b-512("Zcash_ExpandSeed", key || t)` (protocol
specification, § 5.4.2), of a key and an input given as byte sequences. -/
def prfExpand (key t : List Bool) : ℕ := Blake2b.blake2b512 expandSeed (key ++ t)

/-- `ToScalar^Orchard(PRF^expand_key(t))`, as an integer. -/
def prfExpandScalar (key t : List Bool) : ℕ := prfExpand key t % q

/-- `ToBase^Orchard(PRF^expand_key(t))`. -/
def prfExpandBase (key t : List Bool) : Fp := (prfExpand key t : Fp)

/-- `H^ask(sk)`. -/
def hAsk (sk : List Bool) : ℕ := prfExpandScalar sk (byte 0x06)

/-- `H^nk(sk)`. -/
def hNk (sk : List Bool) : Fp := prfExpandBase sk (byte 0x07)

/-- `H^rivk_legacy(sk)`. -/
def hRivkLegacy (sk : List Bool) : ℕ := prfExpandScalar sk (byte 0x08)

/-- `H^rivk_int_{rivk_ext}(ak, nk)`. -/
def hRivkInt (rivkExt : ℕ) (ak nk : Fp) : ℕ :=
  prfExpandScalar (i2lebsp 256 rivkExt)
    (byte 0x83 ++ i2lebsp 256 ak.val ++ i2lebsp 256 nk.val)

/-- `H^{ψ,Orchard}_rseed(ρ)`, of the byte sequence of `ρ`. -/
def hPsi (rseed rho : List Bool) : Fp := prfExpandBase rseed (byte 0x09 ++ rho)

/-- `noterepr`, as the byte sequence that `H^{rcm,Orchard}` hashes: `g_d`, `pk_d`,
`v`, the byte sequence of `ρ`, and `ψ`. -/
def noteRepr (gd pkd : Point) (v : ℕ) (rho : List Bool) (psi : Fp) : List Bool :=
  reprP gd ++ reprP pkd ++ i2lebsp 64 v ++ rho ++ i2lebsp 256 psi.val

/-- `H^{rcm,Orchard}_rseed(0x03, noterepr)`: the note commitment randomness of a
note whose plaintext has the lead byte `0x03`. -/
def hRcm (rseed noterepr : List Bool) : ℕ :=
  prfExpandScalar rseed (byte 0x0B ++ noterepr)

/-! ## The rehashed commitment tree -/

/-- The root of the path of depth `MerkleRehashDepth` from a leaf at a position. -/
def rehashedRoot (path : Vector MerkleRehash merkleRehashDepth) (pos : ℕ)
    (leaf : MerkleRehash) : MerkleRehash :=
  (List.finRange merkleRehashDepth).foldl
    (fun node (i : Fin merkleRehashDepth) =>
      if pos.testBit i.val then params.rehashNode i.val path[i] node
      else params.rehashNode i.val node path[i])
    leaf

/-! ## Inputs -/

/-- The primary input. -/
structure JoinSplitPrimaryInput where
  rtRehashed : MerkleRehash
  nfOld : Vector Fp 2
  cmxNew : Vector Fp 2
  vNet : { v : ℤ // -2 ^ 63 ≤ v ∧ v < 2 ^ 63 }
  sigHash : Fin (2 ^ 256)

/-- The auxiliary input. -/
structure JoinSplitAuxiliaryInput where
  sk : Vector Bool 256
  path : Vector (Vector MerkleRehash merkleRehashDepth) 2
  pos : Vector (Fin (2 ^ merkleRehashDepth)) 2
  internal : Vector Bool 2
  rseedOld : Vector (Vector Bool 256) 2
  gdOld : Vector PointStar 2
  vOld : Vector (Fin (2 ^ 64)) 2
  rhoOld : Vector Fp 2
  gdNew : Vector PointStar 2
  pkdNew : Vector Point 2
  vNew : Vector (Fin (2 ^ 64)) 2
  rseedNew : Vector (Vector Bool 256) 2

/-- The primary input as the field elements a proof is verified with, one sequence
for each instance column: `rt^rehashed` as two 128-bit limbs, the low one first,
then the nullifiers and the commitments; `SigHash` as two 128-bit limbs, the low one
first; and `v^net`. -/
def JoinSplitPrimaryInput.encoding (pub : JoinSplitPrimaryInput) : List (List Fp) :=
  [[((pub.rtRehashed.val % 2 ^ 128 : ℕ) : Fp), ((pub.rtRehashed.val / 2 ^ 128 : ℕ) : Fp),
    pub.nfOld[0], pub.nfOld[1], pub.cmxNew[0], pub.cmxNew[1]],
   [((pub.sigHash.val % 2 ^ 128 : ℕ) : Fp), ((pub.sigHash.val / 2 ^ 128 : ℕ) : Fp)],
   [((pub.vNet : ℤ) : Fp)]]

/-! ## The values the conditions name

The conditions name some values with `let`. Those that are a function of the inputs
are the definitions below. A Sinsemilla commitment is not: it can be `⊥`, for which
the statement has no witness. `JoinSplitDerived` holds the values that depend on
one, and the conditions say what they are. -/

/-- The values that the conditions define from a commitment. -/
structure JoinSplitDerived where
  ak : Fp
  nk : Fp
  ivkExt : Fp
  ivkInt : Fp
  cmOld : Vector Point 2

/-- `ak^ℙ`. -/
def akP (aux : JoinSplitAuxiliaryInput) : Point :=
  hAsk aux.sk.toList • params.spendAuthG

/-- `rivk_ext`. -/
def rivkExt (aux : JoinSplitAuxiliaryInput) : ℕ := hRivkLegacy aux.sk.toList

/-- `rivk_int`. -/
def rivkInt (aux : JoinSplitAuxiliaryInput) (d : JoinSplitDerived) : ℕ :=
  hRivkInt (rivkExt aux) d.ak d.nk

/-- `ivk_i`. -/
def ivk (aux : JoinSplitAuxiliaryInput) (d : JoinSplitDerived) (i : Fin 2) : Fp :=
  if aux.internal[i] then d.ivkInt else d.ivkExt

/-- The byte sequence of `ρ^old_i`, `I2LEOSP_256(ρ^old_i)`. -/
def rhoOldBytes (aux : JoinSplitAuxiliaryInput) (i : Fin 2) : List Bool :=
  i2lebsp 256 aux.rhoOld[i].val

/-- `pk_d^old_i`. -/
def pkdOld (aux : JoinSplitAuxiliaryInput) (d : JoinSplitDerived) (i : Fin 2) : Point :=
  (ivk aux d i).val • (aux.gdOld[i] : Point)

/-- `ψ^old_i`. -/
def psiOld (aux : JoinSplitAuxiliaryInput) (i : Fin 2) : Fp :=
  hPsi aux.rseedOld[i].toList (rhoOldBytes aux i)

/-- `rcm^old_i`. -/
def rcmOld (aux : JoinSplitAuxiliaryInput) (d : JoinSplitDerived) (i : Fin 2) : ℕ :=
  hRcm aux.rseedOld[i].toList
    (noteRepr aux.gdOld[i] (pkdOld aux d i) aux.vOld[i] (rhoOldBytes aux i)
      (psiOld aux i))

/-- The byte sequence of `ρ^new_j`, where `ρ^new_j = nf^old_j`. -/
def rhoNewBytes (pub : JoinSplitPrimaryInput) (j : Fin 2) : List Bool :=
  i2lebsp 256 pub.nfOld[j].val

/-- `ψ^new_j`. -/
def psiNew (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput) (j : Fin 2) : Fp :=
  hPsi aux.rseedNew[j].toList (rhoNewBytes pub j)

/-- `rcm^new_j`. -/
def rcmNew (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput) (j : Fin 2) : ℕ :=
  hRcm aux.rseedNew[j].toList
    (noteRepr aux.gdNew[j] aux.pkdNew[j] aux.vNew[j] (rhoNewBytes pub j)
      (psiNew pub aux j))

/-! ## The statement -/

/-- The conditions of the IronwoodJoinSplit statement on a primary and an auxiliary
input and on the values that they define, one field per condition, in the order the
page gives them. -/
structure JoinSplitConditions (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput)
    (d : JoinSplitDerived) : Prop where
  /-- `ak^ℙ ≠ 𝒪_ℙ`. -/
  spendValidatingKey : akP params aux ≠ 0
  /-- `ak = Extract_ℙ(ak^ℙ)`. -/
  ak : d.ak = extract (akP params aux)
  /-- `nk = H^nk(sk)`. -/
  nk : d.nk = hNk aux.sk.toList
  /-- `ivk_ext = Commit^ivk_{rivk_ext}(ak, nk)`, which is not `⊥`. -/
  ivkExt : commitIvk params.toParams (rivkExt aux) d.ak d.nk = some d.ivkExt
  /-- `ivk_int = Commit^ivk_{rivk_int}(ak, nk)`, which is not `⊥`. -/
  ivkInt : commitIvk params.toParams (rivkInt aux d) d.ak d.nk = some d.ivkInt
  /-- `ivk_ext ≠ 0`. -/
  ivkExtNonzero : d.ivkExt ≠ 0
  /-- `ivk_int ≠ 0`. -/
  ivkIntNonzero : d.ivkInt ≠ 0
  /-- For each input, `cm^old_i = NoteCommit^Orchard_{rcm^old_i}(noterepr^old_i)`,
  which is not `⊥`. -/
  oldNoteCommitment : ∀ i : Fin 2,
    noteCommit params.toParams (rcmOld aux d i) aux.gdOld[i] (pkdOld aux d i)
      aux.vOld[i] aux.rhoOld[i] (psiOld aux i) = some d.cmOld[i]
  /-- For each input, `v^old_i = 0`, or `path_i` is a path from the leaf of
  `(Extract_ℙ(cm^old_i), ρ^old_i)` at position `pos_i` to `rt^rehashed`. -/
  merklePath : ∀ i : Fin 2,
    aux.vOld[i] = 0 ∨
      rehashedRoot params aux.path[i] aux.pos[i]
        (params.rehashLeaf (extract d.cmOld[i]) aux.rhoOld[i]) = pub.rtRehashed
  /-- For each input, `nf^old_i = DeriveNullifier_nk(ρ^old_i, ψ^old_i, cm^old_i)`. -/
  nullifier : ∀ i : Fin 2,
    pub.nfOld[i] =
      deriveNullifier params.toParams d.nk aux.rhoOld[i] (psiOld aux i) d.cmOld[i]
  /-- For each output, `cm^new_{x,j}` is `Extract_ℙ` of
  `NoteCommit^Orchard_{rcm^new_j}(noterepr^new_j)`, which is not `⊥`, where
  `ρ^new_j = nf^old_j`. -/
  newNoteCommitment : ∀ j : Fin 2,
    (noteCommit params.toParams (rcmNew pub aux j) aux.gdNew[j] aux.pkdNew[j]
      aux.vNew[j] pub.nfOld[j] (psiNew pub aux j)).map extract = some pub.cmxNew[j]
  /-- Balance, over the integers. -/
  balance :
    (aux.vOld[0] : ℤ) + (aux.vOld[1] : ℤ) =
      (pub.vNet : ℤ) + (aux.vNew[0] : ℤ) + (aux.vNew[1] : ℤ)

/-- The IronwoodJoinSplit statement: the values that the conditions define exist,
and the conditions hold of them. -/
def JoinSplitStatement (pub : JoinSplitPrimaryInput) (aux : JoinSplitAuxiliaryInput) : Prop :=
  ∃ d : JoinSplitDerived, JoinSplitConditions params pub aux d

end Orchard.Spec
