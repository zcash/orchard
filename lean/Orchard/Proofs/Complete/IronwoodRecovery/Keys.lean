module

public import Orchard.Proofs.Complete.IronwoodRecovery.Ivk
public import Orchard.Proofs.Complete.IronwoodRecovery.KeyHashes

/-!
# The shared keys of the IronwoodJoinSplit circuit are satisfiable

`KeyCells` holds what the cells of the namespace of the shared keys are made of, and
`KeyCells.Valid` what those values have to satisfy. `Namespace.«shared keys».cells`
builds the cells, and `Namespace.«shared keys».cells_constraints` proves the
constraints of the namespace from `KeyCells.Valid`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities
open CompleteCurveChip ReductionChip
open Arithmetic

/-- What the cells of the shared keys are made of. -/
structure KeyCells where
  /-- The nibbles of `sk`. -/
  sk : ℕ → Fp
  /-- The digest words of `PRF^expand_sk([0x06])`, and the cells of its reduction modulo
  the scalar modulus: the quotient, the remainder `ask`, the complement, and the
  carries. -/
  (dAsk qa ra ca ka ka' : ℕ → Fp)
  /-- The digest words of `PRF^expand_sk([0x07])`, and the cells of its reduction modulo
  the base modulus: the remainder is `nk`. -/
  (dNk qn rn cn kn kn' : ℕ → Fp)
  /-- The digest words of `PRF^expand_sk([0x08])`, and the cells of its reduction modulo
  the scalar modulus: the remainder is `rivk_ext`. -/
  (dRivk qr rr cr kr kr' : ℕ → Fp)
  /-- The bits of `ask`. -/
  askb : ℕ → Fp
  /-- The cells of `[ask] 𝒢`: the selected points, the accumulators, and the indicators
  of the last addition. -/
  (akPt akAcc : ℕ → Fp × Fp)
  akInd : ℕ → Fp × Fp × Fp
  /-- The inverse of the `y`-coordinate of `ak^ℙ`. -/
  akInv : Fp
  /-- The limbs of the `x`-coordinate of `ak^ℙ`, their complement, and the carries. -/
  (akl akc akk : ℕ → Fp)
  /-- `nk`. -/
  nk : Fp
  /-- The nibbles that `H^rivk_int` hashes, the partial words, the digest words, and the
  cells of the reduction of the digest modulo the scalar modulus: the remainder is
  `rivk_int`. -/
  (enc pk dInt qi ri ci ki ki' : ℕ → Fp)
  /-- The bits of `ak` and of `nk`. -/
  (akb nkb : ℕ → Fp)
  /-- The cells of the Sinsemilla hash of `Commit^ivk`. -/
  hWord : ℕ → Fp
  (hGen hAcc hSum : ℕ → Fp × Fp)
  hD : ℕ → Fp
  hInv : Fp
  /-- The bits of `rivk_ext`, the cells of its multiple of the randomness base and of
  the addition of that to the hash, the result, and the inverse of `ivk_ext`. -/
  extb : ℕ → Fp
  (ePt eAcc : ℕ → Fp × Fp)
  eInd : ℕ → Fp × Fp × Fp
  ext : Fp × Fp
  (ea eb ec eInv : Fp)
  /-- The same for `rivk_int` and `ivk_int`. -/
  intb : ℕ → Fp
  (iPt iAcc : ℕ → Fp × Fp)
  iInd : ℕ → Fp × Fp × Fp
  int : Fp × Fp
  (ia ib ic iInv : Fp)

/-- The twelve words that `H^rivk_int` hashes: the limbs of `rivk_ext`, of `ak`, and of
`nk`. -/
def KeyCells.words (v : KeyCells) (g : ℕ) : Fp :=
  if g < 4 then v.rr g else if g < 8 then v.akl (g - 4) else v.rn (g - 8)

/-- The message bit cells of the hash of `Commit^ivk`: the 255 bits of `ak`, then the
255 bits of `nk`. -/
def KeyCells.symbol (v : KeyCells) : ℕ → ℕ → Fp :=
  SinsemillaHash.symbolBit 510 fun m => if m < 255 then v.akb m else v.nkb (m - 255)

/-- What the values of the cells of the shared keys have to satisfy, for the initial
point `Q` of the hash of `Commit^ivk`. -/
structure KeyCells.Valid (v : KeyCells) (Q : Point) : Prop where
  sk : ∀ j < 64, Below 16 (v.sk j)
  ask : Reduction.Reduce.Constraints v.dAsk v.qa v.ra v.ca (fun i => (scalarWords i : Fp))
    (fun i => (scalarMaxWords i : Fp)) v.ka v.ka'
  nkWords : Reduction.Reduce.Constraints v.dNk v.qn v.rn v.cn (fun i => (baseWords i : Fp))
    (fun i => (baseMaxWords i : Fp)) v.kn v.kn'
  rivk : Reduction.Reduce.Constraints v.dRivk v.qr v.rr v.cr (fun i => (scalarWords i : Fp))
    (fun i => (scalarMaxWords i : Fp)) v.kr v.kr'
  askb : ∀ i, v.askb i * (v.askb i - 1) = 0
  askp : ∀ k < 4, v.ra k = ∑ i ∈ Finset.range 64, v.askb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  ak : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply».table)
    (Multiply.windowBit 256 v.askb) v.akPt v.akAcc v.akInd
  akInv : (v.akAcc 63).2 * v.akInv = 1
  akWords : Reduction.BaseWords.Constraints (v.akAcc 63).1 v.akl v.akc
    (fun i => (baseMaxWords i : Fp)) v.akk
  nk : Reduction.BaseFromWords.Constraints v.nk v.rn
  enc : ∀ j < 192, Below 16 (v.enc j)
  pack : PackRows 0 v.enc v.words v.pk
  rivkInt : Reduction.Reduce.Constraints v.dInt v.qi v.ri v.ci (fun i => (scalarWords i : Fp))
    (fun i => (scalarMaxWords i : Fp)) v.ki v.ki'
  akb : ∀ i, v.akb i * (v.akb i - 1) = 0
  akp : ∀ k < 4, v.akl k = ∑ i ∈ Finset.range 64, v.akb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  nkb : ∀ i, v.nkb i * (v.nkb i - 1) = 0
  nkp : ∀ k < 4, v.rn k = ∑ i ∈ Finset.range 64, v.nkb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  hQ : Q ≠ 0
  hq : Component.«ecc.complete_curve.sinsemilla_hash».initial = coords Q
  hash : SinsemillaHash.Constraints generatorTable Q 51 v.symbol v.hWord v.hGen v.hAcc v.hSum
    v.hD v.hInv
  extb : ∀ i, v.extb i * (v.extb i - 1) = 0
  extp : ∀ k < 4, v.rr k = ∑ i ∈ Finset.range 64, v.extb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  extMul : Multiply.Constraints 63
    (tableCoeff Component.«ecc.complete_curve.multiply #1».table)
    (Multiply.windowBit 256 v.extb) v.ePt v.eAcc v.eInd
  extAdd : AddCompact.Constraints (v.hAcc 51) (v.eAcc 63) v.ext v.ea v.eb v.ec
  extInv : v.ext.1 * v.eInv = 1
  intb : ∀ i, v.intb i * (v.intb i - 1) = 0
  intp : ∀ k < 4, v.ri k = ∑ i ∈ Finset.range 64, v.intb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  intMul : Multiply.Constraints 63
    (tableCoeff Component.«ecc.complete_curve.multiply #1».table)
    (Multiply.windowBit 256 v.intb) v.iPt v.iAcc v.iInd
  intAdd : AddCompact.Constraints (v.hAcc 51) (v.iAcc 63) v.int v.ia v.ib v.ic
  intInv : v.int.1 * v.iInv = 1

/-- The cells of the shared keys. -/
def Arithmetic.Namespace.«shared keys».cells (v : KeyCells) : Namespace.«shared keys».Cells Fp where
  «legacy key PRFs» := Namespace.«legacy key PRFs».cells v.sk v.dAsk v.dNk v.dRivk v.qa v.ra
    v.ca v.ka v.ka' v.qn v.rn v.cn v.kn v.kn' v.qr v.rr v.cr v.kr v.kr'
  «ask bits» := bitsRegion v.ra v.askb
  «ak» := Component.«ecc.complete_curve.multiply».cells (Multiply.windowBit 256 v.askb)
    v.akPt v.akAcc v.akInd
  «nonidentity ak» := nonzeroRegion (v.akAcc 63).2 v.akInv
  «canonical ak» := baseWordsCells (v.akAcc 63).1 v.akl v.akc v.akk
  «nk» := packRegion v.rn v.nk
  «internal rivk» := Namespace.«internal rivk».cells v.enc v.words v.pk v.dInt v.qi v.ri v.ci
    v.ki v.ki'
  «ak bits» := bitsRegion v.akl v.akb
  «nk bits» := bitsRegion v.rn v.nkb
  «shared IVK hash» := Component.«ecc.complete_curve.sinsemilla_hash».cells v.symbol v.hWord
    v.hGen v.hAcc v.hSum v.hD v.hInv
  «external ivk» := Namespace.«external ivk».cells v.rr v.extb v.ePt v.eAcc v.eInd (v.hAcc 51)
    v.ext v.ea v.eb v.ec v.eInv
  «internal ivk» := Namespace.«internal ivk».cells v.ri v.intb v.iPt v.iAcc v.iInd (v.hAcc 51)
    v.int v.ia v.ib v.ic v.iInv

set_option maxHeartbeats 1600000 in
/-- The cells of the shared keys satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«shared keys».cells_constraints {v : KeyCells} {Q : Point}
    (h : v.Valid Q) :
    Namespace.«shared keys».Constraints (Namespace.«shared keys».cells v) := by
  constructor
  case «legacy key PRFs» =>
    exact Namespace.«legacy key PRFs».cells_constraints h.sk h.ask h.nkWords h.rivk
  case «ask bits» => exact bitsRegion_shape4 h.askb h.askp
  case «ak» => exact Component.«ecc.complete_curve.multiply».cells_constraints h.ak
  case «nonidentity ak» => exact nonzeroRegion_shape h.akInv
  case «canonical ak» =>
    exact Component.«utilities.reduction.base_words».of_constraints h.akWords
  case «nk» => exact packRegion_shape h.nk
  case «internal rivk» =>
    exact Namespace.«internal rivk».cells_constraints h.enc h.pack h.rivkInt
  case «ak bits» => exact bitsRegion_shape4 h.akb h.akp
  case «nk bits» => exact bitsRegion_shape4 h.nkb h.nkp
  case «shared IVK hash» =>
    exact Component.«ecc.complete_curve.sinsemilla_hash».cells_constraints h.hQ h.hq h.hash
  case «external ivk» =>
    exact Namespace.«external ivk».cells_constraints h.extb h.extp h.extMul h.extAdd h.extInv
  case «internal ivk» =>
    exact Namespace.«internal ivk».cells_constraints h.intb h.intp h.intMul h.intAdd h.intInv
  all_goals exact rfl

end Orchard.Circuit.IronwoodRecovery
