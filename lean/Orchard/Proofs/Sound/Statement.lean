module

public import Orchard.Proofs.Sound.Decode
public import Halo2.Gadgets.Utilities.Sound

/-!
# The Action statement follows from what a circuit establishes

Proved once, over a `View` and its `Facts`, for every circuit version. The file starts
with what the proof uses of the encodings of values and bits: a value cell that is
zero holds the integer zero, and a bit is determined by its encoding.
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-! ## The encodings of values and bits -/

/-- A value cell that is zero holds the integer zero, since a value is 64 bits. -/
theorem value_eq_zero {n : Fin (2 ^ 64)} (h : ((n : ℕ) : Fp) = 0) : n = 0 :=
  Fin.ext (eq_zero_of_natCast_eq_zero (lt_trans n.isLt (by norm_num)) h)

/-- A bit whose encoding is one is set. -/
theorem bit_eq_one {b : Bool} (h : bit b = 1) : b = true := by
  cases b
  · simp [bit] at h
  · rfl

/-- A bit whose encoding is zero is clear. -/
theorem bit_eq_zero {b : Bool} (h : bit b = 0) : b = false := by
  cases b
  · rfl
  · simp [bit] at h

variable (params : Params)

/-- A circuit that establishes `Facts`, and that anchors the base of its
variable-base multiplication, establishes the Action statement: its witnesses hold
an auxiliary input that, with any primary input that its public inputs encode,
satisfies every condition. -/
theorem action_statement {v : View} (facts : Facts params v)
    (anchored : v.mulBase = v.witness.gdOld)
    (pub : PrimaryInput) (encodes : v.Encodes pub) :
    ∃ aux, v.Decodes aux ∧ ActionStatement params pub aux := by
  obtain ⟨aux, dec⟩ := exists_aux facts.wellTyped
  simp only [View.Encodes, PrimaryInput.encoding, List.cons.injEq, and_true] at encodes
  obtain ⟨rt, cvNetX, cvNetY, nfOld, rkX, rkY, cmx, enableSpends, enableOutputs⟩ := encodes
  refine ⟨aux, dec, ?_⟩
  exact {
    oldNoteCommitmentIntegrity := facts.oldNoteCommitment aux dec
    merklePathValidity := by
      rcases mul_eq_zero.mp facts.rootGate with zero | root
      · exact .inl (value_eq_zero (dec.vOld ▸ zero))
      · exact .inr (((sub_eq_zero.mp root).trans rt.symm) ▸ facts.rootComputed aux dec)
    valueCommitmentIntegrity :=
      coords_injective ((Prod.ext cvNetX cvNetY).trans (facts.valueCommitment aux dec).symm)
    nullifierIntegrity := nfOld.trans (facts.nullifier aux dec)
    spendAuthority :=
      coords_injective ((Prod.ext rkX rkY).trans (facts.spendAuthority aux dec).symm)
    diversifiedAddressIntegrity := fun ivk hivk => by
      rw [← facts.ivkComputed aux dec ivk hivk]
      exact facts.pkdOldDerived aux dec anchored
    newNoteCommitmentIntegrity := by
      rw [nfOld, cmx]
      exact facts.newNoteCommitment aux dec
    enableSpend := by
      rcases mul_eq_zero.mp facts.enableSpendGate with zero | flag
      · exact .inl (value_eq_zero (dec.vOld ▸ zero))
      · exact .inr (bit_eq_one (enableSpends.trans (sub_eq_zero.mp flag).symm))
    enableOutput := by
      rcases mul_eq_zero.mp facts.enableOutputGate with zero | flag
      · exact .inl (value_eq_zero (dec.vNew ▸ zero))
      · exact .inr (bit_eq_one (enableOutputs.trans (sub_eq_zero.mp flag).symm))
  }

/-- The NU6.3 circuit additionally establishes the cross-address restriction. -/
theorem action_statement_nu6_3 {v : View} {disableCrossAddress : Fp}
    (facts : Facts params v) (factsNu6_3 : FactsNu6_3 v disableCrossAddress)
    (anchored : v.mulBase = v.witness.gdOld)
    (pub : PrimaryInputNu6_3) (encodes : v.EncodesNu6_3 pub disableCrossAddress) :
    ∃ aux, v.Decodes aux ∧ ActionStatementNu6_3 params pub aux := by
  obtain ⟨encodes, encodesFlag⟩ := List.append_inj' encodes rfl
  injection encodesFlag with encodesFlag _
  obtain ⟨aux, dec, statement⟩ := action_statement params facts anchored pub.toPrimaryInput encodes
  refine ⟨aux, dec, { toActionStatement := statement, crossAddressRestriction := ?_ }⟩
  have clear : disableCrossAddress = 0 → pub.disableCrossAddress = false :=
    fun zero => bit_eq_zero (encodesFlag.trans zero)
  rcases mul_eq_zero.mp factsNu6_3.gdX with zero | gdX
  · exact .inl (clear zero)
  rcases mul_eq_zero.mp factsNu6_3.gdY with zero | gdY
  · exact .inl (clear zero)
  rcases mul_eq_zero.mp factsNu6_3.pkdX with zero | pkdX
  · exact .inl (clear zero)
  rcases mul_eq_zero.mp factsNu6_3.pkdY with zero | pkdY
  · exact .inl (clear zero)
  refine .inr ⟨Subtype.ext (coords_injective ?_), Subtype.ext (coords_injective ?_)⟩
  · rw [← dec.gdOld, ← dec.gdNew]
    exact Prod.ext (sub_eq_zero.mp gdX) (sub_eq_zero.mp gdY)
  · rw [← dec.pkdOld, ← dec.pkdNew]
    exact Prod.ext (sub_eq_zero.mp pkdX) (sub_eq_zero.mp pkdY)

end Orchard.Proofs
