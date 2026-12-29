module

public import Orchard.Proofs.IronwoodRecovery.View

/-!
# What the hash regions establish

`HashBindings` says that each BLAKE2b-512 digest that the circuit declares is the hash
of the message that the statement names, over the declared values that the message is
made of. The soundness proofs of the keys and of the notes take it as a hypothesis, and
`hashBindings` of `Orchard/Proofs/IronwoodRecovery/Hashes.lean` proves it from the
constraints of the hash regions and from what the binary circuit binds. Completeness
proves it of the cells of an honest prover, and `bindings_iff` of
`Orchard/Proofs/IronwoodRecovery/Bindings.lean` gives from it what the binary circuit
binds.

The messages are declared values, but for the words of `ak` and `nk` that `H^rivk_int`
hashes, which are cells of the reduction chip: `akWords` and `nkWords`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec

/-- The words of `ak` that `H^rivk_int` hashes: the limbs of the canonical encoding of
the `x`-coordinate of `ak^ℙ`. -/
def akWords (c : Arithmetic.Circuit.Cells Fp) (i : ℕ) : Fp :=
  c.«shared keys».«canonical ak».«utilities.reduction.witness_words».advice 49 ((8 * i : ℕ) : ℤ)

/-- The words of `nk` that `H^rivk_int` hashes: the limbs of the reduction of
`PRF^expand_sk([0x07])`. -/
def nkWords (c : Arithmetic.Circuit.Cells Fp) (i : ℕ) : Fp :=
  c.«shared keys».«legacy key PRFs».«nk mod Fp».«utilities.reduction.witness_words #1».advice 49
    ((8 * i : ℕ) : ℤ)

/-- The two hashes of the region `ZIP 2005 BLAKE2b` of one note, over its seed, the
encoding of the note, and the two digests: `PRF^expand_rseed([0x09] || ρ)`, where `ρ`
is words 9 to 12 of the encoding, and `PRF^expand_rseed([0x0B] || noterepr)`. -/
structure NoteHashBindings (rseed : Vector Fp 64) (noterepr : Vector Fp 17)
    (psiHash rcmHash : Vector Fp 8) : Prop where
  psi : ∀ (bytes : Vector Bool 256) (w : ℕ → ℕ), Nibbles bytes rseed →
    Reduction.Limbs 17 (cellsOf noterepr) w →
      IsBLAKE2bHash psiHash (prfExpand bytes.toList (byte 0x09 ++ wordsBits 4 fun i => w (9 + i)))
  rcm : ∀ (bytes : Vector Bool 256) (w : ℕ → ℕ), Nibbles bytes rseed →
    Reduction.Limbs 17 (cellsOf noterepr) w →
      IsBLAKE2bHash rcmHash (prfExpand bytes.toList (byte 0x0B ++ wordsBits 17 w))

/-- Each digest is the hash of the message that its region holds. `akLimbs` and
`nkLimbs` are the words that `H^rivk_int` hashes, which are `akWords` and `nkWords` of
the cells. -/
structure HashBindings (v : View) (akLimbs nkLimbs : ℕ → Fp) : Prop where
  /-- `PRF^expand_sk([0x06])`. -/
  ask : ∀ sk : Vector Bool 256, Nibbles sk v.witness.«sk» →
    IsBLAKE2bHash v.intermediate.«prf_expand_ask» (prfExpand sk.toList (byte 0x06))
  /-- `PRF^expand_sk([0x07])`. -/
  nk : ∀ sk : Vector Bool 256, Nibbles sk v.witness.«sk» →
    IsBLAKE2bHash v.intermediate.«prf_expand_nk» (prfExpand sk.toList (byte 0x07))
  /-- `PRF^expand_sk([0x08])`. -/
  rivkExt : ∀ sk : Vector Bool 256, Nibbles sk v.witness.«sk» →
    IsBLAKE2bHash v.intermediate.«prf_expand_rivk_ext»
      (prfExpand sk.toList (byte 0x08))
  /-- `PRF^expand_{rivk_ext}([0x83] || ak || nk)`. -/
  rivkInt : ∀ wr wa wn : ℕ → ℕ,
    Reduction.Limbs 4 (quad v.intermediate.«rivk_ext») wr →
    Reduction.Limbs 4 akLimbs wa → Reduction.Limbs 4 nkLimbs wn →
      IsBLAKE2bHash v.intermediate.«prf_expand_rivk_int»
        (prfExpand (wordsBits 4 wr) (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn))
  /-- The hashes of each input. -/
  input : ∀ i : Fin 2,
    NoteHashBindings (v.input i).rseed (v.input i).noterepr (v.input i).psiHash
      (v.input i).rcmHash
  /-- The hashes of each output. -/
  output : ∀ j : Fin 2,
    NoteHashBindings (v.output j).rseed (v.output j).noterepr (v.output j).psiHash
      (v.output j).rcmHash

end Orchard.Circuit.IronwoodRecovery
