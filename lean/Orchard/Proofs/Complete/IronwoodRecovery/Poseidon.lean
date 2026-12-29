module

public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Halo2.Gadgets.Poseidon.Pow5
public import Halo2.Proofs.Assigning

/-!
# The Poseidon hash of the IronwoodJoinSplit circuit is satisfiable

The converse of `Orchard/Proofs/Sound/IronwoodRecovery/Poseidon.lean`: cells that
satisfy `Halo2.Gadgets.Poseidon.Hash.Constraints` make a component `poseidon.hash`,
and with the region of the initial state a namespace `Orchard nullifier PRF`.

`permuteRegion` and `addInputRegion` are the regions of the component, with the cells
of a hash, by row, in the columns of the chip: `state` (advice 59 to 61),
`partial_sbox` (advice 62), `rc_a` (fixed 45 to 47), and `rc_b` (fixed 48 to 50). The
round constants of the shape are fields of the constraints of the gadget, so the fixed
cells of the region are what the shape fixes. The message cells of
`Component.«poseidon.hash».cells` hold the two message words, and the output cell
`round_64 state_0` holds `state0 36`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Poseidon
open Halo2.Gadgets.Pasta (Fp)
open Arithmetic

/-- The gate of the library over the state and `rc_a` cells of an offset and the state
cells of the next is the "full round" gate at that offset. -/
theorem gate_of_fullRound {r : Region Fp} {o : ℤ}
    (g : Pow5.FullRound (r.advice 59 o) (r.advice 60 o) (r.advice 61 o)
      (r.fixed 45 o) (r.fixed 46 o) (r.fixed 47 o)
      (r.advice 59 (o + 1)) (r.advice 60 (o + 1)) (r.advice 61 (o + 1))) :
    Gate.«full round» r o :=
  ⟨g.next0, g.next1, g.next2⟩

/-- The gate of the library over the state, `partial_sbox`, `rc_a`, and `rc_b` cells of
an offset and the state cells of the next is the "partial rounds" gate at that offset. -/
theorem gate_of_partialRounds {r : Region Fp} {o : ℤ}
    (g : Pow5.PartialRounds (r.advice 59 o) (r.advice 60 o) (r.advice 61 o) (r.advice 62 o)
      (r.fixed 45 o) (r.fixed 46 o) (r.fixed 47 o) (r.fixed 48 o) (r.fixed 49 o) (r.fixed 50 o)
      (r.advice 59 (o + 1)) (r.advice 60 (o + 1)) (r.advice 61 (o + 1))) :
    Gate.«partial rounds» r o :=
  ⟨g.sbox, g.next0, g.next1, g.next2⟩

/-- A "permute state" region: the columns `state` (advice 59 to 61), `partial_sbox`
(advice 62), `rc_a` (fixed 45 to 47), and `rc_b` (fixed 48 to 50), each by row. -/
def permuteRegion (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp) :
    Region Fp where
  advice c :=
    if c = 59 then Column.rows state0 else if c = 60 then Column.rows state1
    else if c = 61 then Column.rows state2 else Column.rows partialSbox
  fixed c :=
    if c = 45 then Column.rows rcA0 else if c = 46 then Column.rows rcA1
    else if c = 47 then Column.rows rcA2 else if c = 48 then Column.rows rcB0
    else if c = 49 then Column.rows rcB1 else Column.rows rcB2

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

/-- An "add input" region: the state before in row 0, the two message words in row 1,
and the state after in row 2. The capacity word has no input. -/
def addInputRegion (s0 s1 s2 i0 i1 o0 o1 o2 : Fp) : Region Fp where
  advice c :=
    if c = 59 then Column.cells [s0, i0, o0] else if c = 60 then Column.cells [s1, i1, o1]
    else Column.cells [s2, 0, o2]
  fixed _ _ := 0

/-- The region of the initial state of a hash: its three words. -/
def initialStateRegion (initial0 initial1 initial2 : Fp) : Region Fp where
  advice c _ := if c = 59 then initial0 else if c = 60 then initial1 else initial2
  fixed _ _ := 0

/-- The cells of one call of the component `poseidon.hash`: the "add input" region,
whose state after is the first row of the "permute state" region. -/
def Arithmetic.Component.«poseidon.hash».cells (message0 message1 initial0 initial1 initial2 : Fp)
    (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp) :
    Component.«poseidon.hash».Cells Fp where
  «add input for domain ConstantLength<2>» :=
    addInputRegion initial0 initial1 initial2 message0 message1 (state0 0) (state1 0) (state2 0)
  «poseidon.pow5.permute» :=
    permuteRegion state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2

/-- Cells that satisfy the constraints of a hash make a component `poseidon.hash`. -/
theorem Arithmetic.Component.«poseidon.hash».cells_constraints
    {message0 message1 initial0 initial1 initial2 : Fp}
    {state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp}
    (h : Hash.Constraints message0 message1 initial0 initial1 initial2
      state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) :
    Component.«poseidon.hash».Constraints
      (Component.«poseidon.hash».cells message0 message1 initial0 initial1 initial2
        state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) where
  «add input for domain ConstantLength<2>» :=
    ⟨⟨h.pad_and_add.add0, h.pad_and_add.add1, h.pad_and_add.capacity⟩⟩
  «poseidon.pow5.permute» := permuteRegion_shape h.permute
  «poseidon.pow5.permute / load state_0» := rfl
  «poseidon.pow5.permute / load state_1» := rfl
  «poseidon.pow5.permute / load state_2» := rfl

/-- The cells of the nullifier PRF: the region of the initial state, and one call of
the component `poseidon.hash` on the two message words. -/
def Arithmetic.Namespace.«Orchard nullifier PRF».cells (message0 message1 initial0 initial1 initial2 : Fp)
    (state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp) :
    Namespace.«Orchard nullifier PRF».Cells Fp where
  «Poseidon initialization» := initialStateRegion initial0 initial1 initial2
  «Poseidon hash» :=
    Component.«poseidon.hash».cells message0 message1 initial0 initial1 initial2
      state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2

/-- Cells that satisfy the constraints of a hash make a namespace
`Orchard nullifier PRF`. -/
theorem Arithmetic.Namespace.«Orchard nullifier PRF».cells_constraints
    {message0 message1 initial0 initial1 initial2 : Fp}
    {state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2 : ℕ → Fp}
    (h : Hash.Constraints message0 message1 initial0 initial1 initial2
      state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) :
    Namespace.«Orchard nullifier PRF».Constraints
      (Namespace.«Orchard nullifier PRF».cells message0 message1 initial0 initial1 initial2
        state0 state1 state2 partialSbox rcA0 rcA1 rcA2 rcB0 rcB1 rcB2) where
  «Poseidon initialization» := ⟨h.initial0_eq, h.initial1_eq, h.initial2_eq⟩
  «Poseidon hash» := Component.«poseidon.hash».cells_constraints h
  «Poseidon hash / add input for domain ConstantLength<2> / load state_0» := rfl
  «Poseidon hash / add input for domain ConstantLength<2> / load state_1» := rfl
  «Poseidon hash / add input for domain ConstantLength<2> / load state_2» := rfl

end Orchard.Circuit.IronwoodRecovery
