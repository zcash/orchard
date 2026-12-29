module

public import Orchard.Proofs.Complete.IronwoodRecovery.Bits
public import Orchard.Proofs.Complete.IronwoodRecovery.NoteCommit
public import Orchard.Proofs.Complete.IronwoodRecovery.NoteHash

/-!
# The cells of a note of the IronwoodJoinSplit circuit

An input and an output hold a note in the same way. `NoteCells` holds what the cells
of the hashes of a note, of its commitment, and of the bits of `g_d` and `pk_d` are
made of, and `NoteCells.Valid` what those values have to satisfy.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities
open CompleteCurveChip ReductionChip
open Arithmetic

/-- What the cells of a note are made of. -/
structure NoteCells where
  /-- The nibbles of `rseed` and of the 17 words of the note, the words, the partial
  words, the digest words of the two hashes, and the cells of their reductions: the
  remainder of the first is `ψ`, the words 13 to 16, and that of the second is `rcm`,
  `rs`. -/
  (nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp)
  /-- The complement of the limbs of `ρ`, and the carries. -/
  (rc rk : ℕ → Fp)
  /-- The bits of the note and of `rcm`. -/
  (nb rb : ℕ → Fp)
  /-- The cells of the note commitment: of its hash, of the multiple of its randomness
  base, and of the addition of the two. -/
  cWord : ℕ → Fp
  (cGen cAcc cSum : ℕ → Fp × Fp)
  cD : ℕ → Fp
  cInv : Fp
  (cPt cRacc : ℕ → Fp × Fp)
  cInd : ℕ → Fp × Fp × Fp
  (ca cb cc : Fp)
  /-- The limbs of the coordinates of `g_d` with their complements and carries, and the
  bits of the lowest limb of its `y`-coordinate. -/
  (gxl gxc gxk gyl gyc gyk gyb : ℕ → Fp)
  /-- The same for `pk_d`. -/
  (pxl pxc pxk pyl pyc pyk pyb : ℕ → Fp)

/-- The bits of the `x`-coordinate of `g_d`: the first 255 bits of the note. -/
def NoteCells.gxb (n : NoteCells) (i : ℕ) : Fp := if i < 255 then n.nb i else 0

/-- The bits of the lowest limb of the `y`-coordinate of `g_d`: the first is bit 255
of the note. -/
def NoteCells.gyb' (n : NoteCells) (i : ℕ) : Fp := if i = 0 then n.nb 255 else n.gyb i

/-- The bits of the `x`-coordinate of `pk_d`: the 255 bits of the note from bit 256. -/
def NoteCells.pxb (n : NoteCells) (i : ℕ) : Fp := if i < 255 then n.nb (256 + i) else 0

/-- The bits of the lowest limb of the `y`-coordinate of `pk_d`: the first is bit 511
of the note. -/
def NoteCells.pyb' (n : NoteCells) (i : ℕ) : Fp := if i = 0 then n.nb 511 else n.pyb i

/-- What the values of the cells of a note have to satisfy, for the cells `gd` and
`pkd` of its two points and `cm` of its commitment, and the initial point `Q` of the
hash of `NoteCommit`. -/
structure NoteCells.Valid (n : NoteCells) (gd pkd cm : Fp × Fp) (Q : Point) : Prop where
  nib : ∀ j < 336, Below 16 (n.nib j)
  pack : PackRows 64 n.nib n.word n.pk
  psiRed : Reduction.Reduce.Constraints n.digPsi n.qp (fun i => n.word (13 + i)) n.cp'
    (fun i => (baseWords i : Fp)) (fun i => (baseMaxWords i : Fp)) n.kp n.kp'
  rcmRed : Reduction.Reduce.Constraints n.digRcm n.qs n.rs n.cs
    (fun i => (scalarWords i : Fp)) (fun i => (scalarMaxWords i : Fp)) n.ks n.ks'
  rhoWords : Reduction.RequireBaseWords.Constraints (fun k => n.word (9 + k)) n.rc
    (fun i => (baseMaxWords i : Fp)) n.rk
  nb : ∀ i, n.nb i * (n.nb i - 1) = 0
  np : ∀ k < 17, n.word k = ∑ i ∈ Finset.range 64, n.nb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  rb : ∀ i, n.rb i * (n.rb i - 1) = 0
  rp : ∀ k < 4, n.rs k = ∑ i ∈ Finset.range 64, n.rb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  hQ : Q ≠ 0
  hq : Component.«ecc.complete_curve.sinsemilla_hash #1».initial = coords Q
  hash : SinsemillaHash.Constraints generatorTable Q 109 (noteSymbol n.nb) n.cWord n.cGen n.cAcc
    n.cSum n.cD n.cInv
  cMul : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #2».table)
    (Multiply.windowBit 256 n.rb) n.cPt n.cRacc n.cInd
  cAdd : AddCompact.Constraints (n.cAcc 109) (n.cRacc 63) cm n.ca n.cb n.cc
  gdx : Reduction.BaseWords.Constraints gd.1 n.gxl n.gxc (fun i => (baseMaxWords i : Fp))
    n.gxk
  gxb : ∀ i, n.gxb i * (n.gxb i - 1) = 0
  gxp : ∀ k < 4, n.gxl k = ∑ i ∈ Finset.range 64, n.gxb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  gdy : Reduction.BaseWords.Constraints gd.2 n.gyl n.gyc (fun i => (baseMaxWords i : Fp))
    n.gyk
  gyb : ∀ i, n.gyb' i * (n.gyb' i - 1) = 0
  gyp : n.gyl 0 = ∑ i ∈ Finset.range 64, n.gyb' i * ((2 ^ i : ℕ) : Fp)
  pkdx : Reduction.BaseWords.Constraints pkd.1 n.pxl n.pxc (fun i => (baseMaxWords i : Fp))
    n.pxk
  pxb : ∀ i, n.pxb i * (n.pxb i - 1) = 0
  pxp : ∀ k < 4, n.pxl k = ∑ i ∈ Finset.range 64, n.pxb (64 * k + i) * ((2 ^ i : ℕ) : Fp)
  pkdy : Reduction.BaseWords.Constraints pkd.2 n.pyl n.pyc (fun i => (baseMaxWords i : Fp))
    n.pyk
  pyb : ∀ i, n.pyb' i * (n.pyb' i - 1) = 0
  pyp : n.pyl 0 = ∑ i ∈ Finset.range 64, n.pyb' i * ((2 ^ i : ℕ) : Fp)

end Orchard.Circuit.IronwoodRecovery
