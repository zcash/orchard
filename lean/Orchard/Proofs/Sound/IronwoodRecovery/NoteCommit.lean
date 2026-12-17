module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.IronwoodRecovery.NoteBits

/-!
# The note commitments of the IronwoodJoinSplit circuit

`Namespace.«N».Constraints.commit`, for each namespace `N` that commits to a note: the
result of its `NoteCommit` is the Sinsemilla commitment to the bits of its encoded note
that the message takes, with the limbs of its blinder. The proof reads the equalities
that copy each message bit and each bit of the blinder.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.CompleteCurve
open Halo2.Gadgets.Utilities Orchard.Spec
open Arithmetic

set_option maxHeartbeats 1600000 in
/-- The commitment of the namespace `legacy note commitment`: its result is the commitment to
the bits of its encoded note that the message of `NoteCommit` takes, with the limbs of
its blinder. -/
theorem Arithmetic.Namespace.«legacy note commitment».Constraints.commit {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0) (order : q • R = 0)
    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    {n : Namespace.«legacy note commitment».Cells Fp}
    (h : Namespace.«legacy note commitment».Constraints n) {w wr : ℕ → ℕ}
    (hw : Reduction.Limbs 17 (fun i => n.«encoded V3 note».advice 49 ((8 * i : ℕ) : ℤ)) w)
    (hwr : Reduction.Limbs 4
      (fun i => n.«derived blinder bits».advice 49 ((8 * i : ℕ) : ℤ)) wr) :
    ∃ P : Point, Sinsemilla.commit S Q R (Reduction.value 4 wr)
        ((List.range 1086).map fun m => limbBit w (noteIndex m)) = some P
      ∧ (Cell.«complete point addition».«sum x»
          n.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment»,
        Cell.«complete point addition».«sum y»
          n.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment») = coords P := by
  have msg : ∀ i < 1086, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
        n.«NoteCommit».«Sinsemilla hash» (i / 10)).advice (i % 10) 0
      = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex i / 64) : ℕ) : ℤ)
        (noteIndex i % 64) := by
    have e : ∀ s < 108, ∀ j < 10, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
          n.«NoteCommit».«Sinsemilla hash» s).advice j 0
        = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex (10 * s + j) / 64) : ℕ) : ℤ)
          (noteIndex (10 * s + j) % 64) := by
      intro s hs
      interval_cases s
      each_field b0 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit",
        b1 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #1",
        b2 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #2",
        b3 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #3",
        b4 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #4",
        b5 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #5",
        b6 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #6",
        b7 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #7",
        b8 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #8",
        b9 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #9" =>
        intro j hj
        interval_cases j
        exacts [b0, b1, b2, b3, b4, b5, b6, b7, b8, b9]
    have e' : ∀ j < 6, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
          n.«NoteCommit».«Sinsemilla hash» 108).advice j 0
        = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex (1080 + j) / 64) : ℕ) : ℤ)
          (noteIndex (1080 + j) % 64) := by
      intro j hj
      interval_cases j
      exacts [h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #1»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #2»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #3»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #4»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #5»]
    intro i hi
    by_cases h108 : i < 1080
    · have := e (i / 10) (by omega) (i % 10) (Nat.mod_lt _ (by norm_num))
      rwa [Nat.div_add_mod] at this
    · obtain ⟨j, rfl⟩ : ∃ j, i = 1080 + j := ⟨i - 1080, by omega⟩
      rw [show (1080 + j) / 10 = 108 by omega, show (1080 + j) % 10 = j by omega]
      exact e' j (by omega)
  have blind : ∀ i < 256, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #2».win
        n.«NoteCommit».«ecc.complete_curve.blind».«Sinsemilla blinding» (i / 4)) (i % 4)
      = ReductionChip.bit n.«derived blinder bits» ((8 * (i / 64) : ℕ) : ℤ) (i % 64) := by
    have e : ∀ v < 64, ∀ j < 4, CompleteCurveChip.bits
          (Component.«ecc.complete_curve.multiply #2».win
            n.«NoteCommit».«ecc.complete_curve.blind».«Sinsemilla blinding» v) j
        = ReductionChip.bit n.«derived blinder bits» ((8 * ((4 * v + j) / 64) : ℕ) : ℤ)
          ((4 * v + j) % 64) := by
      intro v hv
      interval_cases v
      each_field b0 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit",
        b1 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #3" =>
        intro j hj
        interval_cases j
        exacts [b0, b1, b2, b3]
    intro i hi
    have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
    rwa [Nat.div_add_mod] at this
  have c := Component.«ecc.complete_curve.sinsemilla_commit».Constraints.contract tbl hQ hq hR order
      table h.«NoteCommit»
    ((List.range 1086).map fun m => limbBit w (noteIndex m)) (limbBit wr)
    (by rw [List.length_map, List.length_range])
    (fun i hi => (msg i hi).trans (by
      rw [getD_map_range _ _ hi]
      exact h.«encoded V3 note».limbBits hw (noteIndex i) (by unfold noteIndex; split_ifs <;>
          omega)))
    fun i hi => (blind i hi).trans (h.«derived blinder bits».limbBits hwr i hi)
  rwa [show 256 = 64 * 4 from rfl, ofBits_limbBit 4 fun i hi => (hwr i hi).2] at c

set_option maxHeartbeats 1600000 in
/-- The commitment of the namespace `output note commitment`: its result is the commitment to
the bits of its encoded note that the message of `NoteCommit` takes, with the limbs of
its blinder. -/
theorem Arithmetic.Namespace.«output note commitment».Constraints.commit {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0) (order : q • R = 0)
    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    {n : Namespace.«output note commitment».Cells Fp} {instances : ℕ → ℕ → Fp}
    (h : Namespace.«output note commitment».Constraints n instances) {w wr : ℕ → ℕ}
    (hw : Reduction.Limbs 17 (fun i => n.«encoded V3 note».advice 49 ((8 * i : ℕ) : ℤ)) w)
    (hwr : Reduction.Limbs 4
      (fun i => n.«derived blinder bits».advice 49 ((8 * i : ℕ) : ℤ)) wr) :
    ∃ P : Point, Sinsemilla.commit S Q R (Reduction.value 4 wr)
        ((List.range 1086).map fun m => limbBit w (noteIndex m)) = some P
      ∧ (Cell.«complete point addition».«sum x»
          n.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment»,
        Cell.«complete point addition».«sum y»
          n.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment») = coords P := by
  have msg : ∀ i < 1086, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
        n.«NoteCommit».«Sinsemilla hash» (i / 10)).advice (i % 10) 0
      = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex i / 64) : ℕ) : ℤ)
        (noteIndex i % 64) := by
    have e : ∀ s < 108, ∀ j < 10, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
          n.«NoteCommit».«Sinsemilla hash» s).advice j 0
        = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex (10 * s + j) / 64) : ℕ) : ℤ)
          (noteIndex (10 * s + j) % 64) := by
      intro s hs
      interval_cases s
      each_field b0 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit",
        b1 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #1",
        b2 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #2",
        b3 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #3",
        b4 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #4",
        b5 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #5",
        b6 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #6",
        b7 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #7",
        b8 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #8",
        b9 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #9" =>
        intro j hj
        interval_cases j
        exacts [b0, b1, b2, b3, b4, b5, b6, b7, b8, b9]
    have e' : ∀ j < 6, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
          n.«NoteCommit».«Sinsemilla hash» 108).advice j 0
        = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex (1080 + j) / 64) : ℕ) : ℤ)
          (noteIndex (1080 + j) % 64) := by
      intro j hj
      interval_cases j
      exacts [h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #1»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #2»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #3»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #4»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #5»]
    intro i hi
    by_cases h108 : i < 1080
    · have := e (i / 10) (by omega) (i % 10) (Nat.mod_lt _ (by norm_num))
      rwa [Nat.div_add_mod] at this
    · obtain ⟨j, rfl⟩ : ∃ j, i = 1080 + j := ⟨i - 1080, by omega⟩
      rw [show (1080 + j) / 10 = 108 by omega, show (1080 + j) % 10 = j by omega]
      exact e' j (by omega)
  have blind : ∀ i < 256, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #2».win
        n.«NoteCommit».«ecc.complete_curve.blind».«Sinsemilla blinding» (i / 4)) (i % 4)
      = ReductionChip.bit n.«derived blinder bits» ((8 * (i / 64) : ℕ) : ℤ) (i % 64) := by
    have e : ∀ v < 64, ∀ j < 4, CompleteCurveChip.bits
          (Component.«ecc.complete_curve.multiply #2».win
            n.«NoteCommit».«ecc.complete_curve.blind».«Sinsemilla blinding» v) j
        = ReductionChip.bit n.«derived blinder bits» ((8 * ((4 * v + j) / 64) : ℕ) : ℤ)
          ((4 * v + j) % 64) := by
      intro v hv
      interval_cases v
      each_field b0 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit",
        b1 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #3" =>
        intro j hj
        interval_cases j
        exacts [b0, b1, b2, b3]
    intro i hi
    have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
    rwa [Nat.div_add_mod] at this
  have c := Component.«ecc.complete_curve.sinsemilla_commit #1».Constraints.contract tbl hQ hq hR
      order table h.«NoteCommit»
    ((List.range 1086).map fun m => limbBit w (noteIndex m)) (limbBit wr)
    (by rw [List.length_map, List.length_range])
    (fun i hi => (msg i hi).trans (by
      rw [getD_map_range _ _ hi]
      exact h.«encoded V3 note».limbBits hw (noteIndex i) (by unfold noteIndex; split_ifs <;>
          omega)))
    fun i hi => (blind i hi).trans (h.«derived blinder bits».limbBits hwr i hi)
  rwa [show 256 = 64 * 4 from rfl, ofBits_limbBit 4 fun i hi => (hwr i hi).2] at c

set_option maxHeartbeats 1600000 in
/-- The commitment of the namespace `output note commitment #1`: its result is the commitment to
the bits of its encoded note that the message of `NoteCommit` takes, with the limbs of
its blinder. -/
theorem Arithmetic.Namespace.«output note commitment #1».Constraints.commit {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0) (order : q • R = 0)
    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    {n : Namespace.«output note commitment #1».Cells Fp} {instances : ℕ → ℕ → Fp}
    (h : Namespace.«output note commitment #1».Constraints n instances) {w wr : ℕ → ℕ}
    (hw : Reduction.Limbs 17 (fun i => n.«encoded V3 note».advice 49 ((8 * i : ℕ) : ℤ)) w)
    (hwr : Reduction.Limbs 4
      (fun i => n.«derived blinder bits».advice 49 ((8 * i : ℕ) : ℤ)) wr) :
    ∃ P : Point, Sinsemilla.commit S Q R (Reduction.value 4 wr)
        ((List.range 1086).map fun m => limbBit w (noteIndex m)) = some P
      ∧ (Cell.«complete point addition».«sum x»
          n.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment»,
        Cell.«complete point addition».«sum y»
          n.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment») = coords P := by
  have msg : ∀ i < 1086, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
        n.«NoteCommit».«Sinsemilla hash» (i / 10)).advice (i % 10) 0
      = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex i / 64) : ℕ) : ℤ)
        (noteIndex i % 64) := by
    have e : ∀ s < 108, ∀ j < 10, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
          n.«NoteCommit».«Sinsemilla hash» s).advice j 0
        = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex (10 * s + j) / 64) : ℕ) : ℤ)
          (noteIndex (10 * s + j) % 64) := by
      intro s hs
      interval_cases s
      each_field b0 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit",
        b1 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #1",
        b2 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #2",
        b3 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #3",
        b4 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #4",
        b5 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #5",
        b6 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #6",
        b7 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #7",
        b8 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #8",
        b9 := h "NoteCommit / Sinsemilla hash / Sinsemilla symbol #" 0 " / message bit #9" =>
        intro j hj
        interval_cases j
        exacts [b0, b1, b2, b3, b4, b5, b6, b7, b8, b9]
    have e' : ∀ j < 6, (Component.«ecc.complete_curve.sinsemilla_hash #1».sym
          n.«NoteCommit».«Sinsemilla hash» 108).advice j 0
        = ReductionChip.bit n.«encoded V3 note» ((8 * (noteIndex (1080 + j) / 64) : ℕ) : ℤ)
          (noteIndex (1080 + j) % 64) := by
      intro j hj
      interval_cases j
      exacts [h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #1»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #2»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #3»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #4»,
      h.«NoteCommit / Sinsemilla hash / Sinsemilla symbol #108 / message bit #5»]
    intro i hi
    by_cases h108 : i < 1080
    · have := e (i / 10) (by omega) (i % 10) (Nat.mod_lt _ (by norm_num))
      rwa [Nat.div_add_mod] at this
    · obtain ⟨j, rfl⟩ : ∃ j, i = 1080 + j := ⟨i - 1080, by omega⟩
      rw [show (1080 + j) / 10 = 108 by omega, show (1080 + j) % 10 = j by omega]
      exact e' j (by omega)
  have blind : ∀ i < 256, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #2».win
        n.«NoteCommit».«ecc.complete_curve.blind».«Sinsemilla blinding» (i / 4)) (i % 4)
      = ReductionChip.bit n.«derived blinder bits» ((8 * (i / 64) : ℕ) : ℤ) (i % 64) := by
    have e : ∀ v < 64, ∀ j < 4, CompleteCurveChip.bits
          (Component.«ecc.complete_curve.multiply #2».win
            n.«NoteCommit».«ecc.complete_curve.blind».«Sinsemilla blinding» v) j
        = ReductionChip.bit n.«derived blinder bits» ((8 * ((4 * v + j) / 64) : ℕ) : ℤ)
          ((4 * v + j) % 64) := by
      intro v hv
      interval_cases v
      each_field b0 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit",
        b1 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "NoteCommit / ecc.complete_curve.blind / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #3" =>
        intro j hj
        interval_cases j
        exacts [b0, b1, b2, b3]
    intro i hi
    have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
    rwa [Nat.div_add_mod] at this
  have c := Component.«ecc.complete_curve.sinsemilla_commit #2».Constraints.contract tbl hQ hq hR
      order table h.«NoteCommit»
    ((List.range 1086).map fun m => limbBit w (noteIndex m)) (limbBit wr)
    (by rw [List.length_map, List.length_range])
    (fun i hi => (msg i hi).trans (by
      rw [getD_map_range _ _ hi]
      exact h.«encoded V3 note».limbBits hw (noteIndex i) (by unfold noteIndex; split_ifs <;>
          omega)))
    fun i hi => (blind i hi).trans (h.«derived blinder bits».limbBits hwr i hi)
  rwa [show 256 = 64 * 4 from rfl, ofBits_limbBit 4 fun i hi => (hwr i hi).2] at c

end Orchard.Circuit.IronwoodRecovery
