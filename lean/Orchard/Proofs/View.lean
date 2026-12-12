module

public import Orchard.Proofs.Encoding

/-!
# What every Action circuit has in common

Each circuit version is transcribed into its own namespace, so the same declared
value has a different Lean type in each. A `View` gathers the declared values of
one circuit into types shared by all. `View.Decodes` says that the witnesses of a
view hold an auxiliary input, and `View.Encodes` that its public inputs are the
encoding of a primary input. The soundness theorem of each circuit version
(`Orchard/Proofs/<version>.lean`) is stated with these three.

`Orchard/Proofs/Connect.lean` builds the view of a transcription.
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-- The witnesses an Action circuit declares, as its cells hold them. -/
structure Witness where
  cmOld : Fp × Fp
  gdOld : Fp × Fp
  ak : Fp × Fp
  psiOld : Fp
  rhoOld : Fp
  nk : Fp
  vOld : Fp
  vNew : Fp
  path : Vector Fp 32
  pos : Vector Fp 32
  rcv : Vector Fp 85
  alpha : Vector Fp 85
  rivk : Vector Fp 85
  pkdOld : Fp × Fp
  rcmOld : Vector Fp 85
  gdNew : Fp × Fp
  pkdNew : Fp × Fp
  psiNew : Fp
  rcmNew : Vector Fp 85

/-- The intermediate values an Action circuit declares. -/
structure Intermediate where
  root : Fp
  vNet : Fp × Fp
  ivk : Fp
  cmNew : Fp × Fp

/-- The public inputs every Action circuit declares. -/
structure PublicInputs where
  anchor : Fp
  cvNetX : Fp
  cvNetY : Fp
  nfOld : Fp
  rkX : Fp
  rkY : Fp
  cmx : Fp
  enableSpend : Fp
  enableOutput : Fp

/-- The values of one assignment to an Action circuit that the proofs refer to. -/
structure View where
  witness : Witness
  intermediate : Intermediate
  publicInputs : PublicInputs
  /-- The base point that the incomplete-addition rows of `[ivk] g_d_old` add. The
  circuit before NU6.2 does not constrain it to be `g_d_old`. -/
  mulBase : Fp × Fp

/-! ## How a circuit represents the auxiliary input -/

/-- The cells hold the 85 3-bit windows of an integer, least significant first. -/
def Windows (n : ℕ) (cells : Vector Fp 85) : Prop :=
  ∀ i : Fin 85, cells[i] = ((n / 8 ^ i.val % 8 : ℕ) : Fp)

/-- The cells hold the 32 bits of an integer, least significant first. -/
def Bits (n : ℕ) (cells : Vector Fp 32) : Prop :=
  ∀ i : Fin 32, cells[i] = bit (n.testBit i.val)

/-- Each cell holds a 3-bit window. -/
def AreWindows (cells : Vector Fp 85) : Prop :=
  ∀ i : Fin 85, ∃ k : ℕ, k < 8 ∧ cells[i] = (k : Fp)

/-- The witnesses of a circuit hold an auxiliary input. -/
structure View.Decodes (v : View) (aux : AuxiliaryInput) : Prop where
  path : v.witness.path = aux.path
  pos : Bits aux.pos v.witness.pos
  gdOld : v.witness.gdOld = coords aux.gdOld
  pkdOld : v.witness.pkdOld = coords aux.pkdOld
  vOld : v.witness.vOld = ((aux.vOld : ℕ) : Fp)
  rhoOld : v.witness.rhoOld = aux.rhoOld
  psiOld : v.witness.psiOld = aux.psiOld
  rcmOld : Windows aux.rcmOld v.witness.rcmOld
  cmOld : v.witness.cmOld = coords aux.cmOld
  alpha : Windows aux.alpha v.witness.alpha
  ak : v.witness.ak = coords aux.ak
  nk : v.witness.nk = aux.nk
  rivk : Windows aux.rivk v.witness.rivk
  gdNew : v.witness.gdNew = coords aux.gdNew
  pkdNew : v.witness.pkdNew = coords aux.pkdNew
  vNew : v.witness.vNew = ((aux.vNew : ℕ) : Fp)
  psiNew : v.witness.psiNew = aux.psiNew
  rcmNew : Windows aux.rcmNew v.witness.rcmNew
  rcv : Windows aux.rcv v.witness.rcv

/-- The circuit's public inputs are the encoding of a primary input. -/
def View.Encodes (v : View) (pub : PrimaryInput) : Prop :=
  pub.encoding =
    [v.publicInputs.anchor, v.publicInputs.cvNetX, v.publicInputs.cvNetY, v.publicInputs.nfOld,
     v.publicInputs.rkX, v.publicInputs.rkY, v.publicInputs.cmx,
     v.publicInputs.enableSpend, v.publicInputs.enableOutput]

/-- The NU6.3 circuit's public inputs are the encoding of a primary input: the
public inputs of every circuit, followed by `disableCrossAddress`. -/
def View.EncodesNu6_3 (v : View) (pub : PrimaryInputNu6_3) (disableCrossAddress : Fp) : Prop :=
  pub.encoding =
    [v.publicInputs.anchor, v.publicInputs.cvNetX, v.publicInputs.cvNetY, v.publicInputs.nfOld,
     v.publicInputs.rkX, v.publicInputs.rkY, v.publicInputs.cmx,
     v.publicInputs.enableSpend, v.publicInputs.enableOutput] ++ [disableCrossAddress]

end Orchard.Proofs
