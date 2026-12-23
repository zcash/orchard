module

public import Halo2.Gadgets.Poseidon.Spec
public import Halo2.Gadgets.Sinsemilla.Spec

/-!
# The Action statement

The Action statement of the Zcash protocol specification, § 4.18.4 "Action
Statement (Orchard)", and the definitions from § 5.4 that it is stated with.

This file is meant to be read against the specification. It does not depend on any
circuit, and nothing here is proved. `Orchard/Proofs` connects it to the circuits
that `Orchard/Circuit` transcribes.

Naming follows the specification, with `Old` and `New` for the `old` and `new`
superscripts.

## What comes from the halo2 Lean library

The definitions that the specification shares with the gadgets of `halo2_gadgets`
are those of the halo2 Lean library, and are to be read there against the same
sections of the specification.

| Specification | Library |
| --- | --- |
| `𝔽_{q_ℙ}`, `𝔽_{r_ℙ}`, `ℙ` (§ 5.4.9.6) | `Fp`, `Fq`, `Point` of `Halo2/Gadgets/Pasta/Curve.lean` |
| `I2LEBSP`, `LEBS2IP` (§ 5.1) | `i2lebsp`, `lebs2ip` of `Halo2/Gadgets/Utilities/Bits.lean` |
| `Select_x`, `Select_y`, `Extract_ℙ`, `⸭` (§ 5.4.9.6, § 5.4.9.7, § 5.4.1.9) | `coords`, `extract`, `incompleteAdd` of `Halo2/Gadgets/Ecc/Spec.lean` |
| `SinsemillaHashToPoint`, `SinsemillaCommit` (§ 5.4.1.9, § 5.4.8.4) | `Sinsemilla.hashToPoint`, `Sinsemilla.commit` of `Halo2/Gadgets/Sinsemilla/Spec.lean` |
| Poseidon (§ 5.4.1.10) | `Poseidon.hash` of `Halo2/Gadgets/Poseidon/Spec.lean`, with the constants of `halo2_poseidon` |

The library names the two moduli as the halo2 book does: its `p` is the
specification's `q_ℙ`, the order of the base field `Fp`, and its `q` is the
specification's `r_ℙ`, the order of the group and of the scalar field `Fq`.
-/

@[expose] public section

namespace Orchard.Spec
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc

/-! ## Encodings (§ 5.4.9.6, § 5.4.9.7) -/

/-- `repr_ℙ(P)`: the 255 bits of the `x`-coordinate followed by the low bit of the
`y`-coordinate, and 256 zero bits for `𝒪_ℙ`. -/
def reprP (P : Point) : List Bool :=
  i2lebsp 255 (coords P).1.val ++ [(coords P).2.val.testBit 0]

/-- `ℙ*`, the points other than `𝒪_ℙ`. -/
abbrev PointStar := { P : Point // P ≠ 0 }

/-! ## Parameters

The statement depends on fixed group elements that the specification derives with
`GroupHash^ℙ`. Hashing to the curve is not defined here, so they are parameters. -/

structure Params where
  /-- `S(j)` for `j : {0 .. 2^10 - 1}`, of § 5.4.1.9. -/
  sinsemillaS : ℕ → Point
  /-- `Q("z.cash:Orchard-MerkleCRH")`. -/
  merkleCRHQ : Point
  /-- `Q("z.cash:Orchard-NoteCommit-M")`. -/
  noteCommitQ : Point
  /-- `GroupHash^ℙ("z.cash:Orchard-NoteCommit-r", "")`. -/
  noteCommitR : Point
  /-- `Q("z.cash:Orchard-CommitIvk-M")`. -/
  commitIvkQ : Point
  /-- `GroupHash^ℙ("z.cash:Orchard-CommitIvk-r", "")`. -/
  commitIvkR : Point
  /-- `𝒱^Orchard`. -/
  valueCommitV : Point
  /-- `ℛ^Orchard`. -/
  valueCommitR : Point
  /-- `𝒦^Orchard`. -/
  nullifierK : Point
  /-- `𝒢^Orchard`, the spend authorization base. -/
  spendAuthG : Point

variable (params : Params)

/-! ## Commitments, hashes, and keys

`SinsemillaHashToPoint` and `SinsemillaCommit` (§ 5.4.1.9, § 5.4.8.4) are
`Sinsemilla.hashToPoint` and `Sinsemilla.commit`, given `S`. -/

/-- `MerkleCRH^Orchard(layer, left, right)` (§ 5.4.1.3). -/
def merkleCRH (layer : ℕ) (left right : Fp) : Fp :=
  match Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
      (i2lebsp 10 (31 - layer) ++ i2lebsp 255 left.val ++ i2lebsp 255 right.val) with
  | some P => extract P
  | none => 0

/-- The root of the Merkle path of depth 32 from a leaf at a position (§ 4.9). The
node at layer `31 - i` is hashed from the node below it and `path[i]`. -/
def merkleRoot (path : Vector Fp 32) (pos : ℕ) (leaf : Fp) : Fp :=
  (List.finRange 32).foldl
    (fun node (i : Fin 32) =>
      if pos.testBit i.val then merkleCRH params (31 - i.val) path[i] node
      else merkleCRH params (31 - i.val) node path[i])
    leaf

/-- One layer of a Merkle path as the Action statement constrains it (§ 4.9 and
§ 4.18.4, notes): `out` is the `x`-coordinate of the Sinsemilla hash of `l` and of
some 255-bit encodings of `left` and `right`, which need not be the canonical ones,
and nothing is required of `out` when that hash is `⊥`. Where both encodings are
canonical and the hash is a point, `out` is `merkleCRH (31 - l) left right`. -/
def MerkleLevel (params : Params) (l : ℕ) (left right out : Fp) : Prop :=
  ∃ L R : ℕ, L < 2 ^ 255 ∧ R < 2 ^ 255 ∧ (L : Fp) = left ∧ (R : Fp) = right ∧
    ∀ P : Point,
      Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
        (i2lebsp 10 l ++ i2lebsp 255 L ++ i2lebsp 255 R) = some P → out = extract P

/-- A Merkle path of depth 32 from a leaf to a root, as the Action statement
constrains it: there are nodes from the leaf to the root, each a `MerkleLevel` of
the one below it and the sibling the path gives, in the order the position gives.
Level `i`, counted from the leaf, is hashed with `l = i`. -/
def MerklePath (params : Params) (path : Vector Fp 32) (pos : ℕ) (leaf root : Fp) : Prop :=
  ∃ node : ℕ → Fp, node 0 = leaf ∧ node 32 = root ∧
    ∀ i : Fin 32,
      MerkleLevel params i.val
        (if pos.testBit i.val then path[i] else node i.val)
        (if pos.testBit i.val then node i.val else path[i])
        (node (i.val + 1))

/-- `NoteCommit^Orchard_rcm(repr_ℙ(g_d), repr_ℙ(pk_d), v, ρ, ψ)`, with `none` for `⊥`
(§ 5.4.8.4). -/
def noteCommit (rcm : ℕ) (gd pkd : Point) (v : ℕ) (rho psi : Fp) : Option Point :=
  Sinsemilla.commit params.sinsemillaS params.noteCommitQ params.noteCommitR rcm
    (reprP gd ++ reprP pkd ++ i2lebsp 64 v ++ i2lebsp 255 rho.val ++ i2lebsp 255 psi.val)

/-- `Commit^ivk_rivk(ak, nk)`, with `none` for `⊥` (§ 5.4.8.5). -/
def commitIvk (rivk : ℕ) (ak nk : Fp) : Option Fp :=
  (Sinsemilla.commit params.sinsemillaS params.commitIvkQ params.commitIvkR rivk
    (i2lebsp 255 ak.val ++ i2lebsp 255 nk.val)).map extract

/-- `ValueCommit^Orchard_rcv(v)` (§ 5.4.8.3). -/
def valueCommit (rcv : ℕ) (v : ℤ) : Point :=
  v • params.valueCommitV + rcv • params.valueCommitR

/-- `DeriveNullifier_nk(ρ, ψ, cm)` (§ 4.16), in which `PRF^nfOrchard_nk(ρ)` is the
Poseidon hash of `nk` and `ρ` (§ 5.4.2). -/
def deriveNullifier (nk rho psi : Fp) (cm : Point) : Fp :=
  extract ((Poseidon.hash nk rho + psi).val • params.nullifierK + cm)

/-- `SpendAuthSig^Orchard.RandomizePublic(α, ak^ℙ)` (§ 5.4.7.1). -/
def randomizePublic (alpha : ℕ) (ak : Point) : Point :=
  alpha • params.spendAuthG + ak

/-! ## Inputs (§ 4.18.4) -/

/-- The primary input. -/
structure PrimaryInput where
  rt : Fp
  cvNet : Point
  nfOld : Fp
  rk : Point
  cmx : Fp
  enableSpends : Bool
  enableOutputs : Bool

/-- The auxiliary input. -/
structure AuxiliaryInput where
  path : Vector Fp 32
  pos : Fin (2 ^ 32)
  gdOld : PointStar
  pkdOld : PointStar
  vOld : Fin (2 ^ 64)
  rhoOld : Fp
  psiOld : Fp
  rcmOld : Fin (2 ^ 255)
  cmOld : Point
  alpha : Fin (2 ^ 255)
  ak : PointStar
  nk : Fp
  rivk : Fin (2 ^ 255)
  gdNew : PointStar
  pkdNew : PointStar
  vNew : Fin (2 ^ 64)
  psiNew : Fp
  rcmNew : Fin (2 ^ 255)
  rcv : Fin (2 ^ 255)

/-- The field element that encodes a bit. -/
def bit (b : Bool) : Fp := if b then 1 else 0

/-- The primary input as the sequence of field elements a proof is verified with:
`[rt, Select_x(cv_net), Select_y(cv_net), nf_old, Select_x(rk), Select_y(rk), cm_x,
enableSpends, enableOutputs]`. -/
def PrimaryInput.encoding (pub : PrimaryInput) : List Fp :=
  [pub.rt, (coords pub.cvNet).1, (coords pub.cvNet).2, pub.nfOld,
   (coords pub.rk).1, (coords pub.rk).2, pub.cmx,
   bit pub.enableSpends, bit pub.enableOutputs]

/-! ## The statement (§ 4.18.4) -/

/-- The conditions of the Action statement on a primary and an auxiliary input,
one field per condition, in the order the specification gives them. -/
structure ActionStatement (pub : PrimaryInput) (aux : AuxiliaryInput) : Prop where
  /-- Old note commitment integrity. -/
  oldNoteCommitmentIntegrity :
    noteCommit params aux.rcmOld aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld
      ∈ [some aux.cmOld, none]
  /-- Merkle path validity. As the specification notes, the circuit need not check
  that the encodings each layer hashes are canonical, and may accept a path on
  which a hash is `⊥`; `MerklePath` is the condition with those two allowances. -/
  merklePathValidity :
    aux.vOld = 0 ∨ MerklePath params aux.path aux.pos (extract aux.cmOld) pub.rt
  /-- Value commitment integrity. -/
  valueCommitmentIntegrity :
    pub.cvNet = valueCommit params aux.rcv ((aux.vOld : ℤ) - (aux.vNew : ℤ))
  /-- Nullifier integrity. -/
  nullifierIntegrity :
    pub.nfOld = deriveNullifier params aux.nk aux.rhoOld aux.psiOld aux.cmOld
  /-- Spend authority. -/
  spendAuthority :
    pub.rk = randomizePublic params aux.alpha aux.ak
  /-- Diversified address integrity: `ivk = ⊥`, or `pk_d_old = [ivk] g_d_old`. -/
  diversifiedAddressIntegrity :
    ∀ ivk, commitIvk params aux.rivk (extract aux.ak) aux.nk = some ivk →
      (aux.pkdOld : Point) = ivk.val • (aux.gdOld : Point)
  /-- New note commitment integrity, where `ρ_new = nf_old`. -/
  newNoteCommitmentIntegrity :
    (noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew pub.nfOld aux.psiNew).map extract
      ∈ [some pub.cmx, none]
  /-- Enable spend flag. -/
  enableSpend : aux.vOld = 0 ∨ pub.enableSpends = true
  /-- Enable output flag. -/
  enableOutput : aux.vNew = 0 ∨ pub.enableOutputs = true

/-! ## From NU6.3

The statement gains one primary input, `disableCrossAddress`, and one condition.
Everything else is as before. -/

/-- The primary input from NU6.3. -/
structure PrimaryInputNu6_3 extends PrimaryInput where
  disableCrossAddress : Bool

/-- The primary input from NU6.3 as a sequence of field elements: the sequence
before NU6.3, followed by `disableCrossAddress`. -/
def PrimaryInputNu6_3.encoding (pub : PrimaryInputNu6_3) : List Fp :=
  pub.toPrimaryInput.encoding ++ [bit pub.disableCrossAddress]

/-- The Action statement from NU6.3. -/
structure ActionStatementNu6_3 (pub : PrimaryInputNu6_3) (aux : AuxiliaryInput) : Prop
    extends ActionStatement params pub.toPrimaryInput aux where
  /-- Cross-address restriction. -/
  crossAddressRestriction :
    pub.disableCrossAddress = false ∨ (aux.gdOld = aux.gdNew ∧ aux.pkdOld = aux.pkdNew)

end Orchard.Spec
