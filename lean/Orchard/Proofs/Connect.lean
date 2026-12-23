module

public import Orchard.Proofs.View

/-!
# The view of a transcription

Every Action circuit is transcribed into its own namespace, and the circuits
declare the same values under the same names. The definition that reads those
values from a transcription is therefore the same text for each: only the namespace
it resolves names in differs. The macro here is that text. Used inside the
namespace of a transcription, `action_circuit_view` defines `view`, the
`Orchard.Proofs.View` of an assignment to the circuit.

A transcription states a circuit as structures, so the definition reads each
declared value as a field, by its name.
-/

@[expose] public section

namespace Orchard.Proofs

set_option hygiene false in
/-- Defines `view` for the transcription whose namespace it is used in. -/
macro "action_circuit_view" : command => `(
  section View
  variable (c : Action.Cells Halo2.Gadgets.Pasta.Fp)
  variable (instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp)

  /-- The declared values of an assignment to the circuit. -/
  def view : Orchard.Proofs.View where
    witness := {
      cmOld := (Action.witness c).«cm_old»
      gdOld := (Action.witness c).«g_d_old»
      ak := (Action.witness c).«ak_P»
      psiOld := (Action.witness c).«psi_old»
      rhoOld := (Action.witness c).«rho_old»
      nk := (Action.witness c).«nk»
      vOld := (Action.witness c).«v_old»
      vNew := (Action.witness c).«v_new»
      path := (Action.witness c).«path»
      pos := (Action.witness c).«pos»
      rcv := (Action.witness c).«rcv»
      alpha := (Action.witness c).«alpha»
      rivk := (Action.witness c).«rivk»
      pkdOld := (Action.witness c).«pk_d_old»
      rcmOld := (Action.witness c).«rcm_old»
      gdNew := (Action.witness c).«g_d_new»
      pkdNew := (Action.witness c).«pk_d_new»
      psiNew := (Action.witness c).«psi_new»
      rcmNew := (Action.witness c).«rcm_new»
    }
    intermediate := {
      root := (Action.intermediate c).«root»
      vNet := (Action.intermediate c).«v_net»
      ivk := (Action.intermediate c).«ivk»
      cmNew := (Action.intermediate c).«cm_new»
    }
    publicInputs := {
      anchor := (Action.publicInputs instances).«anchor»
      cvNetX := (Action.publicInputs instances).«cv_net_x»
      cvNetY := (Action.publicInputs instances).«cv_net_y»
      nfOld := (Action.publicInputs instances).«nf_old»
      rkX := (Action.publicInputs instances).«rk_x»
      rkY := (Action.publicInputs instances).«rk_y»
      cmx := (Action.publicInputs instances).«cmx»
      enableSpend := (Action.publicInputs instances).«enable_spend»
      enableOutput := (Action.publicInputs instances).«enable_output»
    }
    mulBase := (
      Cell.«variable-base scalar mul».«x_p #1» c.«[ivk] g_d_old».«variable-base scalar mul»,
      Cell.«variable-base scalar mul».«y_p #1» c.«[ivk] g_d_old».«variable-base scalar mul»)

  end View)

end Orchard.Proofs
