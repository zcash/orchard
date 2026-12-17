-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/Values.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.View
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Lookup

/-!
# The note values are 64-bit

The circuit constrains the value of each note to 64 bits where it decomposes the
value for the note commitment: `v = d_2 + 2^8 * d_3 + 2^58 * e_0`, with `d_2` and
`e_0` range-checked by short lookups and `d_3` the running sum `z_1` of message
piece `d` in the Sinsemilla hash.

The bound on the value is stated of the shape of the region `NoteCommit input value`,
which the two note commitments share, given a bound on `d_3`. The bound on `d_3` is
stated of the shape of the hash region. The two note commitments are namespaces of
different types, since each uses a Sinsemilla chip of its own, so each has its own
hash region and its own statement over its cells. The circuit ties the value cell of
each to the declared value.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Proofs

/-! ## The value cell of a note commitment -/

/-- The value cell of a region `NoteCommit input value` (`rv`) is a 64-bit value: it
is `d_2 + 2^8 * d_3 + 2^58 * e_0` by the gate of the region, with `d_2` of 8 bits and
`e_0` of 6 by their range checks (`sd2` and `se0`), and `d_3` the 50-bit value `d3`. -/
theorem Shape.«NoteCommit input value».value_below {rv sd2 se0 : Region Fp} {d3 : Fp}
    (h : Shape.«NoteCommit input value» rv)
    (hd2 : Shape.«Range check 8 bits» sd2) (he0 : Shape.«Range check 6 bits» se0)
    (hd3 : Below (2 ^ 50) d3)
    (jd2 : Cell.«NoteCommit input value».«d_2» rv =
      Cell.«Range check 8 bits».«Witness element» sd2)
    (jd3 : Cell.«NoteCommit input value».«d3 = z1_d» rv = d3)
    (je0 : Cell.«NoteCommit input value».«e_0» rv =
      Cell.«Range check 6 bits».«Witness element» se0) :
    Below (2 ^ 64) (Cell.«NoteCommit input value».«value» rv) := by
  have g := h.«NoteCommit input value @ 0».«value_check»
  push_cast at g
  have d2 := Shape.«Range check 8 bits».below hd2
  have e0 := Shape.«Range check 6 bits».below he0
  rw [← jd2] at d2
  rw [← jd3] at hd3
  rw [← je0] at e0
  have hv := (d2.radix hd3).radix e0
  have e : Cell.«NoteCommit input value».«value» rv =
      Cell.«NoteCommit input value».«d_2» rv +
      Cell.«NoteCommit input value».«d3 = z1_d» rv * ((2 ^ 8 : ℕ) : Fp) +
      Cell.«NoteCommit input value».«e_0» rv * ((2 ^ 8 * 2 ^ 50 : ℕ) : Fp) := by
    unfold Cell.«NoteCommit input value».«value» Cell.«NoteCommit input value».«d_2»
      Cell.«NoteCommit input value».«d3 = z1_d» Cell.«NoteCommit input value».«e_0»
    rw [← sub_eq_zero.1 g]
    norm_num
  rw [e]
  exact hv.mono (by decide)

/-! ## The value of the old note -/

/-- The running sum `z_1` of message piece `d` of the old note's commitment, which
is `d_3`, is a 50-bit value: it is the sum of five 10-bit words of the Sinsemilla
hash. -/
theorem Shape.«hash_to_point #3».d3_below {r : Region Fp} (h : Shape.«hash_to_point #3» r) :
    Below (2 ^ 50) (Cell.«hash_to_point #3».«z_1 #2» r) := by
  have z5 := Lookup.lookup1.last enabled_lookup1
    (.inl (h.«q_s2 between pieces #3».trans Nat.cast_zero)) h.«lookup1 @ 56»
  have z4 := Lookup.lookup1.step enabled_lookup1 (h.«q_s2 = 1 #52».trans Nat.cast_one)
    h.«lookup1 @ 55» z5
  have z3 := Lookup.lookup1.step enabled_lookup1 (h.«q_s2 = 1 #51».trans Nat.cast_one)
    h.«lookup1 @ 54» z4
  have z2 := Lookup.lookup1.step enabled_lookup1 (h.«q_s2 = 1 #50».trans Nat.cast_one)
    h.«lookup1 @ 53» z3
  have z1 := Lookup.lookup1.step enabled_lookup1 (h.«q_s2 = 1 #49».trans Nat.cast_one)
    h.«lookup1 @ 52» z2
  exact z1.mono (by decide)

/-- The value cell of the old note's commitment is a 64-bit value: it is
`d_2 + 2^8 * d_3 + 2^58 * e_0` with `d_2` of 8 bits, `d_3` of 50, and `e_0` of 6. -/
theorem old_value_below
    {n : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi)».Cells Fp}
    (h : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi)».Constraints n) :
    Below (2 ^ 64) (Cell.«NoteCommit input value».«value» n.«NoteCommit input value») :=
  Shape.«NoteCommit input value».value_below h.«NoteCommit input value» h.«d_2» h.«e_0»
    (Shape.«hash_to_point #3».d3_below h.«Process NoteCommit inputs».«M»)
    h.«NoteCommit input value / d_2» h.«NoteCommit input value / d3 = z1_d»
    h.«NoteCommit input value / e_0»

/-! ## The value of the new note -/

/-- The running sum `z_1` of message piece `d` of the new note's commitment, which
is `d_3`, is a 50-bit value: it is the sum of five 10-bit words of the Sinsemilla
hash. -/
theorem Shape.«hash_to_point #4».d3_below {r : Region Fp} (h : Shape.«hash_to_point #4» r) :
    Below (2 ^ 50) (Cell.«hash_to_point #4».«z_1 #2» r) := by
  have z5 := Lookup.lookup2.last enabled_lookup2
    (.inl (h.«q_s2 between pieces #3».trans Nat.cast_zero)) h.«lookup2 @ 56»
  have z4 := Lookup.lookup2.step enabled_lookup2 (h.«q_s2 = 1 #52».trans Nat.cast_one)
    h.«lookup2 @ 55» z5
  have z3 := Lookup.lookup2.step enabled_lookup2 (h.«q_s2 = 1 #51».trans Nat.cast_one)
    h.«lookup2 @ 54» z4
  have z2 := Lookup.lookup2.step enabled_lookup2 (h.«q_s2 = 1 #50».trans Nat.cast_one)
    h.«lookup2 @ 53» z3
  have z1 := Lookup.lookup2.step enabled_lookup2 (h.«q_s2 = 1 #49».trans Nat.cast_one)
    h.«lookup2 @ 52» z2
  exact z1.mono (by decide)

/-- The value cell of the new note's commitment is a 64-bit value: it is
`d_2 + 2^8 * d_3 + 2^58 * e_0` with `d_2` of 8 bits, `d_3` of 50, and `e_0` of 6. -/
theorem new_value_below
    {n : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp}
    {instances : Nat → Nat → Fp}
    (h : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Constraints n instances) :
    Below (2 ^ 64) (Cell.«NoteCommit input value».«value» n.«NoteCommit input value») :=
  Shape.«NoteCommit input value».value_below h.«NoteCommit input value» h.«d_2» h.«e_0»
    (Shape.«hash_to_point #4».d3_below h.«Process NoteCommit inputs».«M»)
    h.«NoteCommit input value / d_2» h.«NoteCommit input value / d3 = z1_d»
    h.«NoteCommit input value / e_0»

/-! ## The well-typedness of the values -/

variable {c : Action.Cells Fp} {instances : Nat → Nat → Fp}

/-- The circuit constrains the value of the old note to 64 bits. -/
theorem wellTyped_vOld (h : Action c instances) :
    ∃ n : ℕ, n < 2 ^ 64 ∧ (view c instances).witness.vOld = (n : Fp) := by
  have b := old_value_below
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0»
  rw [h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #0 / NoteCommit input value / value»]
    at b
  exact b

/-- The circuit constrains the value of the new note to 64 bits. -/
theorem wellTyped_vNew (h : Action c instances) :
    ∃ n : ℕ, n < 2 ^ 64 ∧ (view c instances).witness.vNew = (n : Fp) := by
  have b := new_value_below
    h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1»
  rw [h.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1 / NoteCommit input value / value»]
    at b
  exact b

end Orchard.Circuit.InsecurePreNu6_2
