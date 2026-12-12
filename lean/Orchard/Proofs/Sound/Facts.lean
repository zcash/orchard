module

public import Orchard.Proofs.View

/-!
# What a satisfied Action circuit establishes

`Facts` states what the soundness proofs need a circuit to establish about its
declared values, over a `View` (`Orchard/Proofs/View.lean`).
`Orchard/Proofs/Sound/Connect.lean` proves it of a transcription, and
`Orchard/Proofs/Sound/Statement.lean` derives the Action statement from it once, for
every version.
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-- Each cell holds a 3-bit window. -/
def AreWindows (cells : Vector Fp 85) : Prop :=
  ∀ i : Fin 85, ∃ k : ℕ, k < 8 ∧ cells[i] = (k : Fp)

/-- That a circuit constrains its witnesses to the types of the auxiliary input. -/
structure WellTyped (v : View) : Prop where
  gdOld : OnCurve v.witness.gdOld
  pkdOld : OnCurve v.witness.pkdOld
  ak : OnCurve v.witness.ak
  gdNew : OnCurve v.witness.gdNew
  pkdNew : OnCurve v.witness.pkdNew
  /-- `cm_old` may be the identity, which the circuit represents as `(0, 0)`. -/
  cmOld : OnCurve v.witness.cmOld ∨ v.witness.cmOld = (0, 0)
  vOld : ∃ n : ℕ, n < 2 ^ 64 ∧ v.witness.vOld = (n : Fp)
  vNew : ∃ n : ℕ, n < 2 ^ 64 ∧ v.witness.vNew = (n : Fp)
  pos : ∀ i : Fin 32, v.witness.pos[i] = 0 ∨ v.witness.pos[i] = 1
  rcmOld : AreWindows v.witness.rcmOld
  alpha : AreWindows v.witness.alpha
  rivk : AreWindows v.witness.rivk
  rcmNew : AreWindows v.witness.rcmNew
  rcv : AreWindows v.witness.rcv

variable (params : Params)

/-- What a satisfied Action circuit establishes about its declared values.

The first group restates constraints of the final "Orchard circuit checks" gate
over declared values. The rest say what a gadget computes, for the auxiliary input
that the witnesses hold. -/
structure Facts (v : View) : Prop where
  /-- `v_old * (1 - enable_spend) = 0`. -/
  enableSpendGate : v.witness.vOld * (1 - v.publicInputs.enableSpend) = 0
  /-- `v_new * (1 - enable_output) = 0`. -/
  enableOutputGate : v.witness.vNew * (1 - v.publicInputs.enableOutput) = 0
  /-- `v_old * (root - anchor) = 0`. -/
  rootGate : v.witness.vOld * (v.intermediate.root - v.publicInputs.anchor) = 0
  wellTyped : WellTyped v
  /-- The Merkle gadget computes the root of the path from the old commitment. -/
  rootComputed : ∀ aux, v.Decodes aux →
    MerklePath params aux.path aux.pos (extract aux.cmOld) v.intermediate.root
  /-- The CommitIvk gadget computes `ivk`, when it is not `⊥`. -/
  ivkComputed : ∀ aux, v.Decodes aux →
    ∀ ivk, commitIvk params aux.rivk (extract aux.ak) aux.nk = some ivk →
      v.intermediate.ivk = ivk
  /-- Variable-base multiplication computes `[ivk] g_d_old`, provided that the base
  its incomplete-addition rows add is `g_d_old`. -/
  pkdOldDerived : ∀ aux, v.Decodes aux → v.mulBase = v.witness.gdOld →
    (aux.pkdOld : Point) = v.intermediate.ivk.val • (aux.gdOld : Point)
  oldNoteCommitment : ∀ aux, v.Decodes aux →
    noteCommit params aux.rcmOld aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld
      ∈ [some aux.cmOld, none]
  valueCommitment : ∀ aux, v.Decodes aux →
    coords (valueCommit params aux.rcv ((aux.vOld : ℤ) - (aux.vNew : ℤ))) =
      (v.publicInputs.cvNetX, v.publicInputs.cvNetY)
  nullifier : ∀ aux, v.Decodes aux →
    v.publicInputs.nfOld = deriveNullifier params aux.nk aux.rhoOld aux.psiOld aux.cmOld
  spendAuthority : ∀ aux, v.Decodes aux →
    coords (randomizePublic params aux.alpha aux.ak) = (v.publicInputs.rkX, v.publicInputs.rkY)
  newNoteCommitment : ∀ aux, v.Decodes aux →
    (noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew
      v.publicInputs.nfOld aux.psiNew).map extract ∈ [some v.publicInputs.cmx, none]

/-- What the NU6.3 circuit additionally establishes: the four rows of its
cross-address checks, over declared values. -/
structure FactsNu6_3 (v : View) (disableCrossAddress : Fp) : Prop where
  gdX : disableCrossAddress * (v.witness.gdOld.1 - v.witness.gdNew.1) = 0
  gdY : disableCrossAddress * (v.witness.gdOld.2 - v.witness.gdNew.2) = 0
  pkdX : disableCrossAddress * (v.witness.pkdOld.1 - v.witness.pkdNew.1) = 0
  pkdY : disableCrossAddress * (v.witness.pkdOld.2 - v.witness.pkdNew.2) = 0

end Orchard.Proofs
