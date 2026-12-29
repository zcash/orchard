module

public import Orchard.Spec.Action
public import Orchard.Proofs.Gadgets.CircuitChecks
public import Orchard.Proofs.Complete.Gadgets.MulFixedShort

/-!
# The honest cells of the gates of the Action circuit itself

The gates of `Orchard/Proofs/Gadgets/CircuitChecks.lean` hold of the cells that an
honest prover assigns. Nothing here depends on a transcription of a circuit.

- `complete`: the gate `Orchard circuit checks` on the row of the two note values,
  with the magnitude and the sign of `Orchard/Proofs/Complete/Gadgets/MulFixedShort.lean`
  and the encodings of the two enable flags, when `v_old` is zero or the root is the
  anchor, and each value is zero or its flag is set.
- `crossAddress_complete`: the same gate on a row of the cross-address checks from
  NU6.3, which holds the flag `disableCrossAddress`, the constants `0`, `1`, `1`, and
  `1`, and one coordinate of the old and of the new address, when the flag is not set
  or the coordinates are equal.
- `AddChip.complete`: the gate of the field addition, with the sum in its third cell.
-/

@[expose] public section

namespace Orchard.Proofs.Gadgets.CircuitChecks
open Halo2.Gadgets.Pasta Orchard.Spec Orchard.Proofs.Gadgets.MulFixedShort

/-- A product `v * (1 - bit flag)` is zero when `v` is zero or the flag is set. -/
theorem mul_one_sub_bit {v : Fp} {flag : Bool} (h : v = 0 ∨ flag = true) :
    v * (1 - bit flag) = 0 := by
  rcases h with rfl | rfl
  · rw [zero_mul]
  · simp [bit]

/-- The gate `Orchard circuit checks` holds of the row of the two note values: `v_old`
and `v_new`, the magnitude and the sign of their difference, the computed root, the
anchor, and the encodings of the two enable flags. The hypotheses are the Merkle path
condition of `NoExceptionalCase` and the two enable conditions of the statement. -/
theorem complete (vOld vNew : ℕ) {root anchor : Fp} {enableSpends enableOutputs : Bool}
    (hroot : vOld = 0 ∨ root = anchor) (hspend : vOld = 0 ∨ enableSpends = true)
    (houtput : vNew = 0 ∨ enableOutputs = true) :
    Constraints (vOld : Fp) (vNew : Fp) (magnitude vOld vNew : Fp) (sign vOld vNew) root
      anchor (bit enableSpends) (bit enableOutputs) where
  value := signed_gate vOld vNew
  anchor := by
    rcases hroot with rfl | rfl
    · rw [Nat.cast_zero, zero_mul]
    · rw [sub_self, mul_zero]
  spend := mul_one_sub_bit (hspend.imp_left fun h => by rw [h, Nat.cast_zero])
  output := mul_one_sub_bit (houtput.imp_left fun h => by rw [h, Nat.cast_zero])

/-- The gate `Orchard circuit checks` holds of a row of the cross-address checks: the
encoding of `disableCrossAddress` in the cells of `v_old` and of the magnitude, zero in
the cell of `v_new`, one in the cells of the sign and of the two enable flags, and one
coordinate of the old and of the new address in the cells of the root and the anchor.
The hypothesis is the cross-address restriction of the statement for that
coordinate. -/
theorem crossAddress_complete (flag : Bool) {old new : Fp} (h : flag = false ∨ old = new) :
    Constraints (bit flag) 0 (bit flag) 1 old new 1 1 where
  value := by ring
  anchor := by
    rcases h with rfl | rfl
    · simp [bit]
    · rw [sub_self, mul_zero]
  spend := by rw [sub_self, mul_zero]
  output := by rw [zero_mul]

end Orchard.Proofs.Gadgets.CircuitChecks

namespace Orchard.Proofs.Gadgets.AddChip
open Halo2.Gadgets.Pasta

/-- The gate of the field addition holds with the sum in its third cell. -/
theorem complete (a b : Fp) : Constraints a b (a + b) :=
  ⟨sub_self _⟩

end Orchard.Proofs.Gadgets.AddChip
