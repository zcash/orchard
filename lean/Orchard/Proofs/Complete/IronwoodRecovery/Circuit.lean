module

public import Orchard.Proofs.Complete.IronwoodRecovery.Balance
public import Orchard.Proofs.Complete.IronwoodRecovery.Input
public import Orchard.Proofs.Complete.IronwoodRecovery.Keys
public import Orchard.Proofs.Complete.IronwoodRecovery.Output

/-!
# The cells of the IronwoodJoinSplit circuit

`CircuitCells` holds what the cells of the circuit are made of: those of the shared
keys, of the two inputs, of the two outputs, and the three partial sums of the value
balance. `CircuitCells.Valid` is what they have to satisfy, and
`Arithmetic.Circuit.cells_constraints` proves the constraints of the circuit from it.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Arithmetic

/-- What the cells of the circuit are made of. -/
structure CircuitCells where
  keys : KeyCells
  (in0 in1 : InputCells)
  (out0 out1 : OutputCells)
  /-- The partial sums of the value balance: after the first output, after the second
  output, and shifted by `2^63`. -/
  (s1 s2 s3 : Fp)

/-- What the values of the cells of the circuit have to satisfy, for the initial points
`Qivk` and `Qnote` of the hashes of `Commit^ivk` and of `NoteCommit`, and the public
inputs. -/
structure CircuitCells.Valid (v : CircuitCells) (Qivk Qnote : Point)
    (instances : ℕ → ℕ → Fp) : Prop where
  keys : v.keys.Valid Qivk
  in0 : v.in0.Valid v.keys.nk v.keys.ext.1 v.keys.int.1 Qnote (instances 0 2)
    (instances 0 0, instances 0 1)
  in1 : v.in1.Valid v.keys.nk v.keys.ext.1 v.keys.int.1 Qnote (instances 0 3)
    (instances 0 0, instances 0 1)
  out0 : v.out0.Valid v.in0.nf.1 Qnote (instances 0 4)
  out1 : v.out1.Valid v.in1.nf.1 Qnote (instances 0 5)
  vIn0 : Below (2 ^ 64) (v.in0.note.word 8)
  vIn1 : Below (2 ^ 64) (v.in1.note.word 8)
  vOut0 : Below (2 ^ 64) (v.out0.note.word 8)
  vOut1 : Below (2 ^ 64) (v.out1.note.word 8)
  s1 : v.s1 = v.in0.note.word 8 - v.out0.note.word 8
  s2 : v.s2 = v.s1 + v.in1.note.word 8 - v.out1.note.word 8
  s3 : v.s3 = v.s2 + ((2 ^ 63 : ℕ) : Fp)
  range : Below (2 ^ 64) v.s3
  balance : v.s2 = instances 2 0

/-- The first row of the table `nibble XOR and high bit` is zero. -/
theorem nibbleTable_zero : ((0 : Fp), (0 : Fp), (0 : Fp), (0 : Fp)) ∈
    (Table.«nibble XOR and high bit» : List _) := by
  unfold Table.«nibble XOR and high bit» Table.«nibble XOR and high bit».rows0
  exact List.mem_append_left _ List.mem_cons_self

/-- The first row of the table `Sinsemilla generators` is zero. -/
theorem generatorTable_zero : ((0 : Fp), (0 : Fp), (0 : Fp), (0 : Fp)) ∈
    (Table.«Sinsemilla generators» : List _) := by
  unfold Table.«Sinsemilla generators» Table.«Sinsemilla generators».rows0
  repeat apply List.mem_append_left
  exact List.mem_cons_self

-- The arithmetic circuit is `Circuit`, in the module `Orchard.Circuit`.
set_option linter.dupNamespace false in
/-- The cells of the circuit. -/
def Arithmetic.Circuit.cells (v : CircuitCells) : Arithmetic.Circuit.Cells Fp where
  «shared keys» := Namespace.«shared keys».cells v.keys
  «input 0» := Namespace.«input 0».cells v.in0 v.keys.nk v.keys.ext.1 v.keys.int.1
  «input 1» := Namespace.«input 1».cells v.in1 v.keys.nk v.keys.ext.1 v.keys.int.1
  «output 0» := Namespace.«output 0».cells v.out0 v.in0.nf.1
  «output 1» := Namespace.«output 1».cells v.out1 v.in1.nf.1
  «value balance» := Namespace.«value balance».cells (v.in0.note.word 8) (v.out0.note.word 8)
    (v.in1.note.word 8) (v.out1.note.word 8) v.s1 v.s2 v.s3

-- The arithmetic circuit is `Circuit`, in the module `Orchard.Circuit`.
set_option linter.dupNamespace false in
set_option maxHeartbeats 1600000 in
/-- The cells of the circuit satisfy its constraints. -/
theorem Arithmetic.Circuit.cells_constraints {v : CircuitCells} {Qivk Qnote : Point}
    {instances : ℕ → ℕ → Fp} (h : v.Valid Qivk Qnote instances) :
    Arithmetic.Circuit (Arithmetic.Circuit.cells v) instances := by
  constructor
  case «shared keys» => exact Namespace.«shared keys».cells_constraints h.keys
  case «input 0» => exact Namespace.«input 0».cells_constraints h.in0
  case «input 1» => exact Namespace.«input 1».cells_constraints h.in1
  case «output 0» => exact Namespace.«output 0».cells_constraints h.out0
  case «output 1» => exact Namespace.«output 1».cells_constraints h.out1
  case «value balance» =>
    exact Namespace.«value balance».cells_constraints h.vIn0 h.vOut0 h.vIn1 h.vOut1 h.s1 h.s2
      h.s3 h.range h.balance
  case «lookup0 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, trivial⟩
  case «lookup1 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, rfl, rfl, rfl, trivial⟩
  case «lookup2 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, trivial⟩
  case «lookup3 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, rfl, rfl, rfl, trivial⟩
  case «lookup4 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, trivial⟩
  case «lookup5 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, rfl, rfl, rfl, trivial⟩
  case «lookup6 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, trivial⟩
  case «lookup7 disabled» => exact ⟨0, 0, 0, 0, nibbleTable_zero, rfl, rfl, rfl, rfl, trivial⟩
  case «lookup8 disabled» => exact Lookup.lookup8.disabled_holds
  case «lookup9 disabled» => exact ⟨0, 0, 0, 0, generatorTable_zero, rfl, rfl, rfl, rfl, trivial⟩
  all_goals exact rfl

end Orchard.Circuit.IronwoodRecovery
