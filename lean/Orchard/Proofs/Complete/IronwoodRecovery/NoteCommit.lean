module

public import Orchard.Proofs.Complete.IronwoodRecovery.Bits
public import Orchard.Proofs.Complete.IronwoodRecovery.CompleteCurve.Regions
public import Orchard.Proofs.IronwoodRecovery.NoteBits

/-!
# The note commitments of the IronwoodJoinSplit circuit are satisfiable

The cells of each namespace that commits to a note: the limbs of the encoded note with
their bits, the limbs of the randomness with their bits, and the cells of
`sinsemilla_commit` whose message bit cells and scalar bit cells hold those bits.
`noteSymbol` says which bit of the note each message bit cell holds.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities
open CompleteCurveChip
open Arithmetic

/-- The message bit cells of a note commitment, from the bits `nb` of the encoded note:
the bit `j` of the symbol `s` is the bit `noteIndex (10 * s + j)` of the note, and zero
past the 1086 bits of the message. -/
def noteSymbol (nb : ℕ → Fp) : ℕ → ℕ → Fp :=
  SinsemillaHash.symbolBit 1086 fun m => nb (noteIndex m)

/-- The last symbol of a note commitment is padded with zeros. -/
theorem noteSymbol_pad {nb : ℕ → Fp} : ∀ j, 6 ≤ j → j < 10 → noteSymbol nb 108 j = 0 := by
  intro j h6 _
  unfold noteSymbol SinsemillaHash.symbolBit
  exact ite_eq_right (by omega)

/-- The cells of the note commitment of an input: the limbs `nl` of the encoded note and
their bits `nb`, the limbs `rl` of the randomness and their bits `rb`, and the cells of
the Sinsemilla commitment over those bits. -/
def Arithmetic.Namespace.«legacy note commitment».cells (nl nb rl rb word : ℕ → Fp) (gen acc sum : ℕ → Fp × Fp)
    (d : ℕ → Fp) (inv : Fp) (pt racc : ℕ → Fp × Fp) (ind : ℕ → Fp × Fp × Fp)
    (result : Fp × Fp) (ia ib ic : Fp) : Namespace.«legacy note commitment».Cells Fp where
  «encoded V3 note» := bitsRegion nl nb
  «derived blinder bits» := bitsRegion rl rb
  «NoteCommit» := Component.«ecc.complete_curve.sinsemilla_commit».cells (noteSymbol nb) word gen
      acc
    sum d inv (Multiply.windowBit 256 rb) pt racc ind result ia ib ic

set_option maxHeartbeats 1600000 in
/-- The cells of the note commitment of an input satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«legacy note commitment».cells_constraints {Q : Point} {nl nb rl rb word : ℕ → Fp}
    {gen acc sum : ℕ → Fp × Fp} {d : ℕ → Fp} {inv : Fp} {pt racc : ℕ → Fp × Fp}
    {ind : ℕ → Fp × Fp × Fp} {result : Fp × Fp} {ia ib ic : Fp}
    (hnb : ∀ i, nb i * (nb i - 1) = 0)
    (hnp : ∀ k < 17, nl k = ∑ i ∈ Finset.range 64, nb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hrb : ∀ i, rb i * (rb i - 1) = 0)
    (hrp : ∀ k < 4, rl k = ∑ i ∈ Finset.range 64, rb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hQ : Q ≠ 0) (hq : Component.«ecc.complete_curve.sinsemilla_hash #1».initial = coords Q)
    (h : SinsemillaHash.Constraints generatorTable Q 109 (noteSymbol nb) word gen acc sum d inv)
    (hm : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #2».table)
      (Multiply.windowBit 256 rb) pt racc ind)
    (ha : AddCompact.Constraints (acc 109) (racc 63) result ia ib ic) :
    Namespace.«legacy note commitment».Constraints
      (Namespace.«legacy note commitment».cells nl nb rl rb word gen acc sum d inv pt racc ind
          result ia ib
        ic) := by
  constructor
  all_goals first
    | exact bitsRegion_shape17 hnb hnp
    | exact bitsRegion_shape4 hrb hrp
    | exact Component.«ecc.complete_curve.sinsemilla_commit».cells_constraints hQ hq h
        noteSymbol_pad hm
        ha
    | exact rfl

/-- The cells of the note commitment of the first output: the limbs `nl` of the encoded note and
their bits `nb`, the limbs `rl` of the randomness and their bits `rb`, and the cells of
the Sinsemilla commitment over those bits. -/
def Arithmetic.Namespace.«output note commitment».cells (nl nb rl rb word : ℕ → Fp) (gen acc sum : ℕ → Fp × Fp)
    (d : ℕ → Fp) (inv : Fp) (pt racc : ℕ → Fp × Fp) (ind : ℕ → Fp × Fp × Fp)
    (result : Fp × Fp) (ia ib ic : Fp) : Namespace.«output note commitment».Cells Fp where
  «encoded V3 note» := bitsRegion nl nb
  «derived blinder bits» := bitsRegion rl rb
  «NoteCommit» := Component.«ecc.complete_curve.sinsemilla_commit #1».cells (noteSymbol nb) word
      gen acc
    sum d inv (Multiply.windowBit 256 rb) pt racc ind result ia ib ic

set_option maxHeartbeats 1600000 in
/-- The cells of the note commitment of the first output satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«output note commitment».cells_constraints {Q : Point} {nl nb rl rb word : ℕ → Fp}
    {gen acc sum : ℕ → Fp × Fp} {d : ℕ → Fp} {inv : Fp} {pt racc : ℕ → Fp × Fp}
    {ind : ℕ → Fp × Fp × Fp} {result : Fp × Fp} {ia ib ic : Fp}
    {instances : ℕ → ℕ → Fp}
    (hnb : ∀ i, nb i * (nb i - 1) = 0)
    (hnp : ∀ k < 17, nl k = ∑ i ∈ Finset.range 64, nb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hrb : ∀ i, rb i * (rb i - 1) = 0)
    (hrp : ∀ k < 4, rl k = ∑ i ∈ Finset.range 64, rb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hQ : Q ≠ 0) (hq : Component.«ecc.complete_curve.sinsemilla_hash #1».initial = coords Q)
    (h : SinsemillaHash.Constraints generatorTable Q 109 (noteSymbol nb) word gen acc sum d inv)
    (hm : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #2».table)
      (Multiply.windowBit 256 rb) pt racc ind)
    (ha : AddCompact.Constraints (acc 109) (racc 63) result ia ib ic)
    (hinst : result.1 = instances 0 4) :
    Namespace.«output note commitment».Constraints
      (Namespace.«output note commitment».cells nl nb rl rb word gen acc sum d inv pt racc ind
          result ia ib
        ic) instances := by
  constructor
  all_goals first
    | exact bitsRegion_shape17 hnb hnp
    | exact bitsRegion_shape4 hrb hrp
    | exact Component.«ecc.complete_curve.sinsemilla_commit #1».cells_constraints hQ hq h
        noteSymbol_pad hm
        ha hinst
    | exact rfl

/-- The cells of the note commitment of the second output: the limbs `nl` of the encoded note and
their bits `nb`, the limbs `rl` of the randomness and their bits `rb`, and the cells of
the Sinsemilla commitment over those bits. -/
def Arithmetic.Namespace.«output note commitment #1».cells (nl nb rl rb word : ℕ → Fp) (gen acc sum : ℕ → Fp ×
    Fp)
    (d : ℕ → Fp) (inv : Fp) (pt racc : ℕ → Fp × Fp) (ind : ℕ → Fp × Fp × Fp)
    (result : Fp × Fp) (ia ib ic : Fp) : Namespace.«output note commitment #1».Cells Fp where
  «encoded V3 note» := bitsRegion nl nb
  «derived blinder bits» := bitsRegion rl rb
  «NoteCommit» := Component.«ecc.complete_curve.sinsemilla_commit #2».cells (noteSymbol nb) word
      gen acc
    sum d inv (Multiply.windowBit 256 rb) pt racc ind result ia ib ic

set_option maxHeartbeats 1600000 in
/-- The cells of the note commitment of the second output satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«output note commitment #1».cells_constraints {Q : Point} {nl nb rl rb word : ℕ →
    Fp}
    {gen acc sum : ℕ → Fp × Fp} {d : ℕ → Fp} {inv : Fp} {pt racc : ℕ → Fp × Fp}
    {ind : ℕ → Fp × Fp × Fp} {result : Fp × Fp} {ia ib ic : Fp}
    {instances : ℕ → ℕ → Fp}
    (hnb : ∀ i, nb i * (nb i - 1) = 0)
    (hnp : ∀ k < 17, nl k = ∑ i ∈ Finset.range 64, nb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hrb : ∀ i, rb i * (rb i - 1) = 0)
    (hrp : ∀ k < 4, rl k = ∑ i ∈ Finset.range 64, rb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hQ : Q ≠ 0) (hq : Component.«ecc.complete_curve.sinsemilla_hash #1».initial = coords Q)
    (h : SinsemillaHash.Constraints generatorTable Q 109 (noteSymbol nb) word gen acc sum d inv)
    (hm : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #2».table)
      (Multiply.windowBit 256 rb) pt racc ind)
    (ha : AddCompact.Constraints (acc 109) (racc 63) result ia ib ic)
    (hinst : result.1 = instances 0 5) :
    Namespace.«output note commitment #1».Constraints
      (Namespace.«output note commitment #1».cells nl nb rl rb word gen acc sum d inv pt racc ind
          result ia ib
        ic) instances := by
  constructor
  all_goals first
    | exact bitsRegion_shape17 hnb hnp
    | exact bitsRegion_shape4 hrb hrp
    | exact Component.«ecc.complete_curve.sinsemilla_commit #2».cells_constraints hQ hq h
        noteSymbol_pad hm
        ha hinst
    | exact rfl

end Orchard.Circuit.IronwoodRecovery
