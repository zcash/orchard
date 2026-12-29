module

public import Orchard.Proofs.Sound.Facts

/-!
# Connecting a transcription to what the soundness proofs need

Every Action circuit is transcribed into its own namespace, and the circuits
share almost all of their regions and gates. The steps that read a transcription
are therefore the same text for each: only the namespace they resolve names in
differs. The macros here are that text. Used inside the namespace of a
transcription, after `action_circuit_view` of `Orchard/Proofs/Connect.lean`:

- `action_circuit_connection` proves `facts`, that an assignment satisfying the
  circuit establishes `Orchard.Proofs.Facts` of its view; and
- `action_circuit_anchored` proves `anchored`, that the base of the
  incomplete-addition rows of `[ivk] g_d_old` is `g_d_old`.

The facts about the final checks gate are proved here. The facts about what a
gadget computes are proved in the files of each circuit's directory, which the
file using the macro imports; they assume `Constants params` and the order of the
curve group.

A transcription states a circuit as structures, so each step reads a field by its
name: the shape of the region `Orchard circuit checks`, and the equalities of the
circuit that tie its cells to the cells and instance cells that hold the declared
values.
-/

@[expose] public section

namespace Orchard.Proofs

set_option hygiene false in
/-- Proves `facts` for the transcription whose namespace it is used in, after
`action_circuit_view`. -/
macro "action_circuit_connection" : command => `(
  section Connection
  variable (params : Orchard.Spec.Params)
  variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
  variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

  /-! The gate of the "Orchard circuit checks" region, and the declared value that
  each of its cells holds. -/

  /-- The gate of the region `Orchard circuit checks`. -/
  theorem checks_gate (h : Action c instances) :
      Gate.«Orchard circuit checks» c.«Orchard circuit checks» 0 :=
    h.«Orchard circuit checks».«Orchard circuit checks @ 0»

  /-- The cell `v_old` of the checks holds the declared `v_old`. -/
  theorem checks_v_old (h : Action c instances) :
      Cell.«Orchard circuit checks».«v_old» c.«Orchard circuit checks» =
        (view c instances).witness.vOld :=
    h.«Orchard circuit checks / v_old»

  /-- The cell `v_new` of the checks holds the declared `v_new`. -/
  theorem checks_v_new (h : Action c instances) :
      Cell.«Orchard circuit checks».«v_new» c.«Orchard circuit checks» =
        (view c instances).witness.vNew :=
    h.«Orchard circuit checks / v_new»

  /-- The cell `calculated root` of the checks holds the declared `root`. -/
  theorem checks_root (h : Action c instances) :
      Cell.«Orchard circuit checks».«calculated root» c.«Orchard circuit checks» =
        (view c instances).intermediate.root :=
    h.«Orchard circuit checks / calculated root»

  /-- The cell `pub input anchor` of the checks holds the public input `anchor`. -/
  theorem checks_anchor (h : Action c instances) :
      Cell.«Orchard circuit checks».«pub input anchor» c.«Orchard circuit checks» =
        (view c instances).publicInputs.anchor :=
    h.«Orchard circuit checks / pub input anchor»

  /-- The cell `enable spend` of the checks holds the public input `enable_spend`. -/
  theorem checks_enable_spend (h : Action c instances) :
      Cell.«Orchard circuit checks».«enable spend» c.«Orchard circuit checks» =
        (view c instances).publicInputs.enableSpend :=
    h.«Orchard circuit checks / enable spend»

  /-- The cell `enable output` of the checks holds the public input `enable_output`. -/
  theorem checks_enable_output (h : Action c instances) :
      Cell.«Orchard circuit checks».«enable output» c.«Orchard circuit checks» =
        (view c instances).publicInputs.enableOutput :=
    h.«Orchard circuit checks / enable output»

  /-- An assignment that satisfies the circuit establishes the facts the Action
  statement is derived from. -/
  theorem facts (consts : Constants params)
      (order : ∀ P : Halo2.Gadgets.Pasta.Point, Halo2.Gadgets.Pasta.q • P = 0)
      (h : Action c instances) :
      Orchard.Proofs.Facts params (view c instances) where
    enableSpendGate := by
      rw [← checks_v_old h, ← checks_enable_spend h]
      have gate := (checks_gate h).«v_old = 0 or enable_spend = 1»
      push_cast at gate
      exact gate
    enableOutputGate := by
      rw [← checks_v_new h, ← checks_enable_output h]
      have gate := (checks_gate h).«v_new = 0 or enable_output = 1»
      push_cast at gate
      exact gate
    rootGate := by
      rw [← checks_v_old h, ← checks_root h, ← checks_anchor h]
      have gate := (checks_gate h).«Either v_old = 0, or root = anchor»
      push_cast at gate
      exact gate
    wellTyped := {
      gdOld := wellTyped_gdOld h
      pkdOld := wellTyped_pkdOld h
      ak := wellTyped_ak h
      gdNew := wellTyped_gdNew h
      pkdNew := wellTyped_pkdNew h
      cmOld := wellTyped_cmOld h
      vOld := wellTyped_vOld h
      vNew := wellTyped_vNew h
      pos := wellTyped_pos h
      rcmOld := wellTyped_rcmOld h
      alpha := wellTyped_alpha h
      rivk := wellTyped_rivk h
      rcmNew := wellTyped_rcmNew h
      rcv := wellTyped_rcv h
    }
    rootComputed := merkle_path consts.merkle h
    ivkComputed := ivk_computed params consts.commitIvk order h
    pkdOldDerived := VarMul.pkd_old_derived order h
    oldNoteCommitment := old_note_commitment params consts.noteCommit order h
    valueCommitment := value_commitment params consts.valueCommit order h
    nullifier := nullifier params consts.nullifierK order h
    spendAuthority := spend_authority params consts.spendAuthG order h
    newNoteCommitment := new_note_commitment params consts.noteCommit order h

  end Connection)

set_option hygiene false in
/-- Proves `anchored` for the transcription whose namespace it is used in: the
base that the incomplete-addition rows of `[ivk] g_d_old` add is `g_d_old`. It
holds of the circuits from NU6.2, which constrain those cells, and cannot be
proved of the circuit before, whose transcription has no such fields. -/
macro "action_circuit_anchored" : command => `(
  section Anchored
  variable {c : Action.Cells Halo2.Gadgets.Pasta.Fp}
  variable {instances : Nat → Nat → Halo2.Gadgets.Pasta.Fp}

  /-- The base that the incomplete-addition rows of `[ivk] g_d_old` add is the
  declared `g_d_old`. -/
  theorem anchored (h : Action c instances) :
      (view c instances).mulBase = (view c instances).witness.gdOld :=
    Prod.ext h.«[ivk] g_d_old / variable-base scalar mul / x_p #1»
      h.«[ivk] g_d_old / variable-base scalar mul / y_p #1»

  end Anchored)

end Orchard.Proofs
