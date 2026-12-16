module

public import Orchard.Proofs.Sound.IronwoodRecovery.CompleteCurve
public import Halo2.Gadgets.Ecc.CompleteCurve.Sinsemilla

/-!
# The Sinsemilla instructions of the complete-curve chip in the `IronwoodRecovery` circuit

`sinsemilla_hash`, `blind`, and `sinsemilla_commit` of `CompleteCurveConfig`, read off
the transcription as the instructions of `Halo2.Gadgets.Ecc.CompleteCurve.Sinsemilla`.

A symbol region holds its ten message bits in advice columns 0 to 9 of its first row,
and in its second row the symbol in advice column 0 and the coordinates of its
generator in advice columns 1 and 2, which lookup 9 finds in the table of generators
(`Lookup.lookup9.mem`).

The additions region gives two rows to each symbol. For symbol `i`, row `2 * i` adds
the generator, in advice columns 0 and 1, to the accumulator, in advice columns 2 and
3, and row `2 * i + 1` adds the accumulator, copied to columns 0 and 1, to that sum.
Advice column 5 holds the product of the differences on the rows `2 * i`, and advice
column 6 its inverse on the last.

`HashRegions c qr sym add` says that `sym` are the `c` symbol regions and `add` the
additions region of a call whose initial point has the coordinates `qr`, with the
copies between them. It gives the constraints of the library
(`HashRegions.constraints`), and from them the contract of the instruction over the
bit cells of the symbol regions (`HashRegions.contract`), given what the table says of
the generators.

`blind_contract` is the contract of `blind` from that of its multiplication and the
region of its addition.

`Orchard/Proofs/Sound/IronwoodRecovery/CompleteCurve/SinsemillaRegions.lean`, which is
generated, proves `HashRegions` of every component of `sinsemilla_hash`, and the
contract of every component of the three instructions.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve

/-- The table of generators over the base field. -/
abbrev generators : List (Fp × Fp × Fp × Fp) := Table.«Sinsemilla generators»

/-- Lookup 9 where its selector is enabled: the row of the tag `1`, the symbol, and the
coordinates is in the table of generators. -/
theorem Lookup.lookup9.mem {r : Region Fp} {o : ℤ} (h : Lookup.lookup9 r o (enabled [46])) :
    (1, r.advice 0 o, r.advice 1 o, r.advice 2 o) ∈ generators := by
  obtain ⟨f9, f10, f11, f12, hmem, h1, h2, h3, h4, -⟩ := h
  simp only [enabled, List.mem_singleton, ite_true, Nat.cast_one, one_mul] at h1 h2 h3 h4
  rw [h1, h2, h3, h4]
  exact hmem

/-- The gate `pack Sinsemilla symbol`: the symbol is the integer of the ten bit
cells. -/
theorem Gate.«pack Sinsemilla symbol».pack {r : Region Fp}
    (g : Gate.«pack Sinsemilla symbol» r 0) :
    r.advice 0 1 - ∑ j ∈ Finset.range 10, r.advice j 0 * ((2 ^ j : ℕ) : Fp) = 0 := by
  have e := g.«constraint»
  simp only [OfNat.ofNat] at e
  simp only [Finset.sum_range_succ, Finset.sum_range_zero]
  push_cast at e ⊢
  linear_combination e

/-- The regions of a call of `sinsemilla_hash` over `c` symbols, from the initial
point whose coordinates are `qr`: the symbol regions `sym` and the additions region
`add`. -/
structure HashRegions (c : ℕ) (qr : Fp × Fp) (sym : ℕ → Region Fp) (add : Region Fp) :
    Prop where
  pack : ∀ i < c, Gate.«pack Sinsemilla symbol» (sym i) 0
  lookup : ∀ i < c, Lookup.lookup9 (sym i) 1 (enabled [46])
  product : add.advice 5 0 = 1
  first : ∀ i < c, Gate.«incomplete addition» add (2 * (i : ℤ))
  second : ∀ i < c, Gate.«incomplete addition» add (2 * (i : ℤ) + 1)
  differences : ∀ i < c, Gate.«Sinsemilla addend differences» add (2 * (i : ℤ))
  nonzero : Gate.«Sinsemilla differences are nonzero» add (2 * (c : ℤ))
  /-- The first operand of the first addition of a symbol is its generator. -/
  generator : ∀ i < c, add.advice 0 (2 * (i : ℤ)) = (sym i).advice 1 1 ∧
    add.advice 1 (2 * (i : ℤ)) = (sym i).advice 2 1
  /-- The accumulator starts at the initial point. -/
  start : add.advice 2 0 = qr.1 ∧ add.advice 3 0 = qr.2
  /-- The first operand of the second addition of the first symbol is the initial
  point. -/
  startCopy : add.advice 0 1 = qr.1 ∧ add.advice 1 1 = qr.2
  /-- The first operand of the second addition of every other symbol is the
  accumulator. -/
  copy : ∀ i, i + 1 < c →
    add.advice 0 (2 * ((i + 1 : ℕ) : ℤ) + 1) = add.advice 2 (2 * ((i + 1 : ℕ) : ℤ)) ∧
      add.advice 1 (2 * ((i + 1 : ℕ) : ℤ) + 1) = add.advice 3 (2 * ((i + 1 : ℕ) : ℤ))

namespace HashRegions

variable {c : ℕ} {qr : Fp × Fp} {sym : ℕ → Region Fp} {add : Region Fp}

/-- The first operand of the second addition of every symbol is the accumulator. -/
theorem accumulator (h : HashRegions c qr sym add) {i : ℕ} (hi : i < c) :
    add.advice 0 (2 * (i : ℤ) + 1) = add.advice 2 (2 * (i : ℤ)) ∧
      add.advice 1 (2 * (i : ℤ) + 1) = add.advice 3 (2 * (i : ℤ)) := by
  obtain _ | i := i
  · have e := h.startCopy
    have s := h.start
    simp only [Nat.cast_zero, mul_zero, zero_add]
    exact ⟨e.1.trans s.1.symm, e.2.trans s.2.symm⟩
  · exact h.copy i hi

/-- The regions of a call satisfy the constraints of `sinsemilla_hash`, for an initial
point with the coordinates `qr`. -/
theorem constraints {Q : Point} (hq : qr = coords Q) (h : HashRegions c qr sym add) :
    SinsemillaHash.Constraints generators Q c (fun i j => (sym i).advice j 0)
      (fun i => (sym i).advice 0 1) (fun i => ((sym i).advice 1 1, (sym i).advice 2 1))
      (fun i => (add.advice 2 (2 * (i : ℤ)), add.advice 3 (2 * (i : ℤ))))
      (fun i => (add.advice 2 (2 * (i : ℤ) + 1), add.advice 3 (2 * (i : ℤ) + 1)))
      (fun i => add.advice 5 (2 * (i : ℤ))) (add.advice 6 (2 * (c : ℤ))) where
  init := by
    rw [← hq]
    simp only [Nat.cast_zero, mul_zero]
    exact Prod.ext h.start.1 h.start.2
  pack := fun i hi => (h.pack i hi).pack
  lookup := fun i hi => (h.lookup i hi).mem
  first := fun i hi => by
    have g := h.first i hi
    have e := h.generator i hi
    simp only [← e.1, ← e.2]
    exact ⟨g.«x_r», g.«y_r»⟩
  second := fun i hi => by
    have g := h.second i hi
    have e := h.accumulator hi
    have n : 2 * ((i + 1 : ℕ) : ℤ) = 2 * (i : ℤ) + 1 + 1 := by
      push_cast
      ring
    simp only [← e.1, ← e.2, n]
    exact ⟨g.«x_r», g.«y_r»⟩
  product := by
    simp only [Nat.cast_zero, mul_zero]
    exact h.product
  differences := fun i hi => by
    have g := (h.differences i hi).«constraint»
    have e := h.generator i hi
    have a := h.accumulator hi
    have n : 2 * ((i + 1 : ℕ) : ℤ) = 2 * (i : ℤ) + 2 := by
      push_cast
      ring
    rw [e.1, a.1] at g
    simp only [n]
    exact g
  nonzero := (h.nonzero).«constraint»

/-- A call of `sinsemilla_hash` over `n` message bits provides the contract of the
instruction for the generators `S` and the initial point `Q`, over the bit cells of
its symbol regions and the cells of the last accumulator: given that the table holds
`S`, that the initial point has the coordinates of `Q`, and that the bit cells past
bit `n` are zero. -/
theorem contract {S : ℕ → Point} {Q : Point} {n : ℕ}
    (tbl : SinsemillaHash.GeneratorTable S generators) (hQ : Q ≠ 0) (hq : qr = coords Q)
    (h : HashRegions c qr sym add) (hc : c = (n + 9) / 10)
    (pad : ∀ i < c, ∀ j < 10, n ≤ 10 * i + j → (sym i).advice j 0 = 0) :
    SinsemillaHash.Contract n S Q (fun i => (sym (i / 10)).advice (i % 10) 0)
      (add.advice 2 (2 * (c : ℤ)), add.advice 3 (2 * (c : ℤ))) := by
  have k := h.constraints hq
  have k' : SinsemillaHash.Constraints generators Q c
      (SinsemillaHash.symbolBit n fun i => (sym (i / 10)).advice (i % 10) 0)
      (fun i => (sym i).advice 0 1) (fun i => ((sym i).advice 1 1, (sym i).advice 2 1))
      (fun i => (add.advice 2 (2 * (i : ℤ)), add.advice 3 (2 * (i : ℤ))))
      (fun i => (add.advice 2 (2 * (i : ℤ) + 1), add.advice 3 (2 * (i : ℤ) + 1)))
      (fun i => add.advice 5 (2 * (i : ℤ))) (add.advice 6 (2 * (c : ℤ))) :=
    { k with
      pack := fun i hi => by
        have e := k.pack i hi
        have s : ∑ j ∈ Finset.range 10, SinsemillaHash.symbolBit n
              (fun i => (sym (i / 10)).advice (i % 10) 0) i j * ((2 ^ j : ℕ) : Fp)
            = ∑ j ∈ Finset.range 10, (sym i).advice j 0 * ((2 ^ j : ℕ) : Fp) :=
          Finset.sum_congr rfl fun j hj => by
            have hj' := Finset.mem_range.mp hj
            have e1 : (10 * i + j) / 10 = i := by omega
            have e2 : (10 * i + j) % 10 = j := by omega
            unfold SinsemillaHash.symbolBit
            split_ifs with hlt
            · simp only [e1, e2]
            · rw [pad i hi j hj' (by omega)]
        rw [s]
        exact e }
  subst hc
  exact SinsemillaHash.sound tbl hQ k'

end HashRegions

/-- `blind` provides its contract over the hash cells and the sum cells of the region
`reg` of its addition, given the contract of its multiplication, whose sum cells, in
the region `mul`, are copied to the second operand. -/
theorem blind_contract {r : ℕ} {R : Point} {bit : ℕ → Fp} {reg mul : Region Fp}
    (hm : Multiply.Contract r R bit
      (Cell.«complete point addition».«sum x» mul, Cell.«complete point addition».«sum y» mul))
    (s : Shape.«complete point addition» reg)
    (hx : Cell.«complete point addition».«x #1» reg
      = Cell.«complete point addition».«sum x» mul)
    (hy : Cell.«complete point addition».«y #1» reg
      = Cell.«complete point addition».«sum y» mul) :
    Blind.Contract r R
      (Cell.«complete point addition».«x» reg, Cell.«complete point addition».«y» reg) bit
      (Cell.«complete point addition».«sum x» reg,
        Cell.«complete point addition».«sum y» reg) := by
  have a := s.contract
  rw [hx, hy] at a
  exact Blind.sound hm a

end Orchard.Circuit.IronwoodRecovery
