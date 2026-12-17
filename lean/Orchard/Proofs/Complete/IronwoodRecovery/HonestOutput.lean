module

public import Orchard.Proofs.Complete.IronwoodRecovery.HonestNote
public import Orchard.Proofs.Complete.IronwoodRecovery.Output

/-!
# The cells of an output of an honest prover

`OutputCells.Honest` says what the cells of an output hold that the declared values of
the circuit read, and `output_honest` gives cells that are valid and honest for an
output that meets the conditions of the statement.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- The cells of an output hold its note, `g_d`, and `pk_d`. -/
structure OutputCells.Honest (v : OutputCells) (rseed : List Bool) (gd pkd : Point) (val : ℕ)
    (rho psi : Fp) : Prop where
  note : v.note.Honest rseed gd pkd val rho psi
  gd : v.gd = coords gd
  pkd : v.pkd = coords pkd

/-- For an output that meets the conditions of the statement, there are valid cells that
hold it: `g_d` is not the identity, `ψ` is `H^ψ`, and the commitment is a point whose
`x`-coordinate is the public one. -/
theorem output_honest {params : JoinSplitParams} (consts : Constants params)
    (order : ∀ P : Point, q • P = 0) {rseed : List Bool} {gd pkd cm : Point} {val : ℕ}
    {rho psi cmx : Fp} (hgd : gd ≠ 0) (hval : val < 2 ^ 64)
    (hpsi : psi = hPsi rseed (i2lebsp 256 rho.val))
    (hcm : noteCommit params.toParams (hRcm rseed (noteRepr gd pkd val (i2lebsp 256 rho.val) psi))
      gd pkd val rho psi = some cm)
    (hcmx : cmx = extract cm) :
    ∃ v : OutputCells, v.Valid rho params.noteCommitQ cmx ∧ v.Honest rseed gd pkd val rho psi := by
  obtain ⟨n, hv, hh⟩ := note_honest consts order hval hpsi hcm
  have hy : (coords gd).2 ≠ 0 := y_ne_zero_of_onCurve (onCurve_coords hgd)
  refine ⟨{ note := n, cm := coords cm, gd := coords gd, gInv := (coords gd).2⁻¹,
            pkd := coords pkd }, ?_, ⟨hh, rfl, rfl⟩⟩
  exact
    { note := hv
      rho := Reduction.BaseFromWords.assignment_constraints_of_word (val_lt_pow rho)
        (fun k hk => by rw [hh.word, noteInt_rho hk]) (ZMod.natCast_zmod_val rho).symm
      cmx := hcmx.symm
      gd := WitnessPoint.complete ⟨gd, rfl⟩
      gInv := mul_inv_cancel₀ hy
      pkd := WitnessPoint.complete ⟨pkd, rfl⟩ }

end Orchard.Circuit.IronwoodRecovery
