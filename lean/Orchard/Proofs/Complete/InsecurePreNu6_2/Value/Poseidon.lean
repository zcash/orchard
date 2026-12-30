-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/Value/Poseidon.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Halo2.Proofs.Assigning
public import Halo2.Gadgets.Poseidon.Pow5

/-!
# The `InsecurePreNu6_2` circuit is satisfiable: the Poseidon hash

The component `poseidon.hash` of the circuit, which hashes `nk` and `rho_old`. Cells
that satisfy the constraints of `Halo2.Gadgets.Poseidon.Hash` make the component.

`permuteRegion` and `addInputRegion` are the regions of the component with the cells
of a hash in the columns of the chip: the state in advice columns 6 to 8,
`partial_sbox` in advice column 5, `rc_a` in fixed columns 5 to 7, and `rc_b` in fixed
columns 8 to 10. `permuteRegion_shape` and `hash_constraints` prove the shape and the
constraints of the component from the constraints of the gadget. The round constants
of the shape are fields of those constraints, so the fixed cells of the region are
what the shape fixes.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2.Value
open Halo2 Halo2.Gadgets Halo2.Gadgets.Poseidon
open Halo2.Gadgets.Pasta (Fp)

/-- The gate of the library over the state and `rc_a` cells of an offset and the state
cells of the next is the "full round" gate at that offset. -/
theorem gate_of_fullRound {r : Region Fp} {o : ℤ}
    (g : Pow5.FullRound (r.advice 6 o) (r.advice 7 o) (r.advice 8 o)
      (r.fixed 5 o) (r.fixed 6 o) (r.fixed 7 o)
      (r.advice 6 (o + 1)) (r.advice 7 (o + 1)) (r.advice 8 (o + 1))) :
    Gate.«full round» r o :=
  ⟨g.next0, g.next1, g.next2⟩

/-- The gate of the library over the state, `partial_sbox`, `rc_a`, and `rc_b` cells of
an offset and the state cells of the next is the "partial rounds" gate at that offset. -/
theorem gate_of_partialRounds {r : Region Fp} {o : ℤ}
    (g : Pow5.PartialRounds (r.advice 6 o) (r.advice 7 o) (r.advice 8 o) (r.advice 5 o)
      (r.fixed 5 o) (r.fixed 6 o) (r.fixed 7 o) (r.fixed 8 o) (r.fixed 9 o) (r.fixed 10 o)
      (r.advice 6 (o + 1)) (r.advice 7 (o + 1)) (r.advice 8 (o + 1))) :
    Gate.«partial rounds» r o :=
  ⟨g.sbox, g.next0, g.next1, g.next2⟩

/-- A "permute state" region: the columns `state` (advice 6 to 8), `partial_sbox`
(advice 5), `rc_a` (fixed 5 to 7), and `rc_b` (fixed 8 to 10), each by row. -/
def permuteRegion (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp) :
    Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.rows partialSbox,
      Column.rows state0, Column.rows state1, Column.rows state2]
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.rows rcA0, Column.rows rcA1, Column.rows rcA2,
      Column.rows rcB0, Column.rows rcB1, Column.rows rcB2]

/-- Rows that satisfy the constraints of the permutation make a region of the shape
"permute state": every gate of the shape is a row of the constraints, and every round
constant that the shape fixes is the one the constraints state. -/
theorem permuteRegion_shape
    {state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp}
    (h : Permute.Constraints state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) :
    Shape.«permute state»
      (permuteRegion state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) := by
  constructor
  for_fields k < 4, "round_" 0 " rc_0" => exact Pow5.rc_get0 (h.first_full_rc k (by decide))
  for_fields k < 4, "round_" 0 " rc_1" => exact Pow5.rc_get1 (h.first_full_rc k (by decide))
  for_fields k < 4, "round_" 0 " rc_2" => exact Pow5.rc_get2 (h.first_full_rc k (by decide))
  for_fields k < 28, "round_" 4 by 2 " rc_0" =>
    exact Pow5.rc_get0 (h.partial_rounds_rc_a k (by decide))
  for_fields k < 28, "round_" 4 by 2 " rc_1" =>
    exact Pow5.rc_get1 (h.partial_rounds_rc_a k (by decide))
  for_fields k < 28, "round_" 4 by 2 " rc_2" =>
    exact Pow5.rc_get2 (h.partial_rounds_rc_a k (by decide))
  for_fields k < 28, "round_" 5 by 2 " rc_0" =>
    exact Pow5.rc_get0 (h.partial_rounds_rc_b k (by decide))
  for_fields k < 28, "round_" 5 by 2 " rc_1" =>
    exact Pow5.rc_get1 (h.partial_rounds_rc_b k (by decide))
  for_fields k < 28, "round_" 5 by 2 " rc_2" =>
    exact Pow5.rc_get2 (h.partial_rounds_rc_b k (by decide))
  for_fields k < 4, "round_" 60 " rc_0" => exact Pow5.rc_get0 (h.last_full_rc k (by decide))
  for_fields k < 4, "round_" 60 " rc_1" => exact Pow5.rc_get1 (h.last_full_rc k (by decide))
  for_fields k < 4, "round_" 60 " rc_2" => exact Pow5.rc_get2 (h.last_full_rc k (by decide))
  for_fields k < 4, "full round @ " 0 "" =>
    exact gate_of_fullRound (h.first_full k (by decide))
  for_fields k < 28, "partial rounds @ " 4 "" =>
    exact gate_of_partialRounds (h.partial_rounds k (by decide))
  for_fields k < 4, "full round @ " 32 "" =>
    exact gate_of_fullRound (h.last_full k (by decide))

/-- A region that holds three cells in advice columns 6 to 8: the initial state of a
hash. -/
def stateRegion (s0 s1 s2 : Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [s0], Column.cells [s1], Column.cells [s2]] []

/-- An "add input" region: the state before in row 0, the two message words in row 1,
and the state after in row 2. The capacity word has no input. -/
def addInputRegion (s0 s1 s2 i0 i1 o0 o1 o2 : Fp) : Region Fp :=
  Region.ofColumns
    [Column.zero, Column.zero, Column.zero, Column.zero, Column.zero, Column.zero,
      Column.cells [s0, i0, o0], Column.cells [s1, i1, o1], Column.cells [s2, 0, o2]] []

/-- The cells of one call of the component `poseidon.hash`: the "add input" region,
whose state after is the first row of the "permute state" region. -/
def hashCells (message0 message1 initial0 initial1 initial2 : Fp)
    (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp) :
    Component.«poseidon.hash».Cells Fp where
  «add input for domain ConstantLength<2>» :=
    addInputRegion initial0 initial1 initial2 message0 message1 (state0 0) (state1 0) (state2 0)
  «poseidon.pow5.permute» :=
    permuteRegion state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2

/-- Cells that satisfy the constraints of a hash make a component `poseidon.hash`. -/
theorem hash_constraints {message0 message1 initial0 initial1 initial2 : Fp}
    {state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp}
    (h : Hash.Constraints message0 message1 initial0 initial1 initial2
      state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) :
    Component.«poseidon.hash».Constraints
      (hashCells message0 message1 initial0 initial1 initial2
        state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) where
  «add input for domain ConstantLength<2>» :=
    ⟨⟨h.pad_and_add.add0, h.pad_and_add.add1, h.pad_and_add.capacity⟩⟩
  «poseidon.pow5.permute» := permuteRegion_shape h.permute
  «poseidon.pow5.permute / load state_0» := Eq.refl (state0 0)
  «poseidon.pow5.permute / load state_1» := Eq.refl (state1 0)
  «poseidon.pow5.permute / load state_2» := Eq.refl (state2 0)

/-- The cells of the initial state of a hash make a region of the shape
`initial state for domain ConstantLength<2>`. -/
theorem stateRegion_initial {message0 message1 initial0 initial1 initial2 : Fp}
    {state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp}
    (h : Hash.Constraints message0 message1 initial0 initial1 initial2
      state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) :
    Shape.«initial state for domain ConstantLength<2>»
      (stateRegion initial0 initial1 initial2) :=
  ⟨h.initial0_eq, h.initial1_eq, h.initial2_eq⟩

end Orchard.Circuit.InsecurePreNu6_2.Value
