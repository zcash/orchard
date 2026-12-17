module

public import Orchard.Proofs.Encoding
import Halo2.Gadgets.Ecc.MulFixed.Sound

/-!
# What every Action circuit has in common

Each circuit version is transcribed into its own namespace, so the same declared
value has a different Lean type in each. A `View` gathers the declared values of
one circuit into types shared by all. `View.Decodes` says that the witnesses of a
view hold an auxiliary input, and `View.Encodes` that its public inputs are the
encoding of a primary input. The soundness theorem and the completeness statement
of each circuit version (`Orchard/Proofs/<version>.lean`) are both stated with these
three.

`Orchard/Proofs/Connect.lean` builds the view of a transcription.
`View.Decodes.unique` shows that the witnesses hold at most one auxiliary input.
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

/-! ## The witnesses hold at most one auxiliary input -/

/-- Cells hold the windows of at most one 255-bit integer. -/
theorem Windows.unique {n n' : Fin (2 ^ 255)} {cells : Vector Fp 85}
    (h : Windows n cells) (h' : Windows n' cells) : n = n' := by
  have lt : ∀ m : Fin (2 ^ 255), (m : ℕ) < 8 ^ 85 := fun m =>
    lt_of_lt_of_eq m.isLt (by norm_num)
  exact Fin.ext (MulFixed.scalar_unique (lt n) (lt n') fun w hw =>
    (h ⟨w, hw⟩).symm.trans (h' ⟨w, hw⟩))

/-- Cells hold the bits of at most one 32-bit integer. -/
theorem Bits.unique {n n' : Fin (2 ^ 32)} {cells : Vector Fp 32}
    (h : Bits n cells) (h' : Bits n' cells) : n = n' := by
  have high : ∀ (m : Fin (2 ^ 32)) (i : ℕ), 32 ≤ i → (m : ℕ).testBit i = false := fun m i hi =>
    Nat.testBit_lt_two_pow (lt_of_lt_of_le m.isLt (Nat.pow_le_pow_right (by norm_num) hi))
  refine Fin.ext (Nat.eq_of_testBit_eq fun i => ?_)
  by_cases hi : i < 32
  · have e : bit ((n : ℕ).testBit i) = bit ((n' : ℕ).testBit i) :=
      (h ⟨i, hi⟩).symm.trans (h' ⟨i, hi⟩)
    cases hn : (n : ℕ).testBit i <;> cases hn' : (n' : ℕ).testBit i <;>
      simp [hn, hn', bit] at e ⊢
  · rw [high n i (by omega), high n' i (by omega)]

/-- A field element is the cast of at most one 64-bit value. -/
theorem value_unique {n n' : Fin (2 ^ 64)} {cell : Fp}
    (h : cell = ((n : ℕ) : Fp)) (h' : cell = ((n' : ℕ) : Fp)) : n = n' := by
  have lt : ∀ m : Fin (2 ^ 64), (m : ℕ) < p := fun m =>
    lt_trans m.isLt (by norm_num [p])
  exact Fin.ext (natCast_inj_of_lt (lt n) (lt n') (h.symm.trans h'))

/-- Coordinates are those of at most one point other than the identity. -/
theorem pointStar_unique {P P' : PointStar} {cells : Fp × Fp}
    (h : cells = coords P) (h' : cells = coords P') : P = P' :=
  Subtype.ext (coords_injective (h.symm.trans h'))

/-- The witnesses of a circuit hold at most one auxiliary input. -/
theorem View.Decodes.unique {v : View} {aux aux' : AuxiliaryInput}
    (h : v.Decodes aux) (h' : v.Decodes aux') : aux = aux' := by
  obtain ⟨path, pos, gdOld, pkdOld, vOld, rhoOld, psiOld, rcmOld, cmOld, alpha, ak, nk, rivk,
    gdNew, pkdNew, vNew, psiNew, rcmNew, rcv⟩ := aux
  obtain ⟨path', pos', gdOld', pkdOld', vOld', rhoOld', psiOld', rcmOld', cmOld', alpha', ak',
    nk', rivk', gdNew', pkdNew', vNew', psiNew', rcmNew', rcv'⟩ := aux'
  obtain rfl : path = path' := h.path.symm.trans h'.path
  obtain rfl : pos = pos' := h.pos.unique h'.pos
  obtain rfl : gdOld = gdOld' := pointStar_unique h.gdOld h'.gdOld
  obtain rfl : pkdOld = pkdOld' := pointStar_unique h.pkdOld h'.pkdOld
  obtain rfl : vOld = vOld' := value_unique h.vOld h'.vOld
  obtain rfl : rhoOld = rhoOld' := h.rhoOld.symm.trans h'.rhoOld
  obtain rfl : psiOld = psiOld' := h.psiOld.symm.trans h'.psiOld
  obtain rfl : rcmOld = rcmOld' := h.rcmOld.unique h'.rcmOld
  obtain rfl : cmOld = cmOld' := coords_injective (h.cmOld.symm.trans h'.cmOld)
  obtain rfl : alpha = alpha' := h.alpha.unique h'.alpha
  obtain rfl : ak = ak' := pointStar_unique h.ak h'.ak
  obtain rfl : nk = nk' := h.nk.symm.trans h'.nk
  obtain rfl : rivk = rivk' := h.rivk.unique h'.rivk
  obtain rfl : gdNew = gdNew' := pointStar_unique h.gdNew h'.gdNew
  obtain rfl : pkdNew = pkdNew' := pointStar_unique h.pkdNew h'.pkdNew
  obtain rfl : vNew = vNew' := value_unique h.vNew h'.vNew
  obtain rfl : psiNew = psiNew' := h.psiNew.symm.trans h'.psiNew
  obtain rfl : rcmNew = rcmNew' := h.rcmNew.unique h'.rcmNew
  obtain rfl : rcv = rcv' := h.rcv.unique h'.rcv
  rfl

end Orchard.Proofs
