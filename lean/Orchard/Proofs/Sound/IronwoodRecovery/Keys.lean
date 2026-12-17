module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.IronwoodRecovery.HashBindings
public import Orchard.Proofs.Sound.IronwoodRecovery.Reduction.Regions
public import Orchard.Proofs.Sound.IronwoodRecovery.CompleteCurve.SinsemillaRegions

/-!
# The keys of the IronwoodJoinSplit circuit

What the namespace `shared keys` establishes of the declared keys, given what the
binary circuit binds of their hashes.

- `reduce_hash`: a reduction of a digest that is a hash holds the hash modulo the
  modulus.
- `ask_limbs`, `nk_limbs`, and `rivkExt_limbs`: the reductions of the three hashes of
  the spending key.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.CompleteCurve
open Halo2.Gadgets.Utilities Orchard.Spec

/-- A reduction of the cells of a hash holds the hash modulo the modulus. -/
theorem reduce_hash {M : ℕ} {digest r : ℕ → Fp} (hc : Reduction.Reduce.Contract M digest r)
    {cells : Vector Fp 8} (he : ∀ i < 8, digest i = cellsOf cells i) {hash : ℕ}
    (hh : IsBLAKE2bHash cells hash) :
    ∃ w : ℕ → ℕ, Reduction.Limbs 4 r w ∧ Reduction.value 4 w = hash % M
        := by
  obtain ⟨d, hd, rfl⟩ := hh
  exact hc d fun i hi => he i hi ▸ hd i hi

/-! ## The bits of limbs -/

/-- Bit `k` of the integer that 64-bit limbs hold. -/
def limbBit (w : ℕ → ℕ) (k : ℕ) : Bool := (w (k / 64)).testBit (k % 64)

theorem ofBits_add (a m : ℕ) (b : ℕ → Bool) :
    Reduction.Bits.ofBits (a + m) b
      = Reduction.Bits.ofBits a b + 2 ^ a * Reduction.Bits.ofBits m fun j => b (a + j) := by
  induction m with
  | zero => simp [Reduction.Bits.ofBits]
  | succ m ih =>
    rw [← Nat.add_assoc, Reduction.Bits.ofBits_succ, Reduction.Bits.ofBits_succ, ih]
    ring

theorem ofBits_testBit {width n : ℕ} (hn : n < 2 ^ width) :
    Reduction.Bits.ofBits width n.testBit = n := by
  refine Nat.eq_of_testBit_eq fun i => ?_
  by_cases hi : i < width
  · rw [Reduction.Bits.testBit_ofBits _ hi]
  · have hw : 2 ^ width ≤ 2 ^ i := Nat.pow_le_pow_right (by decide) (by omega)
    rw [Nat.testBit_lt_two_pow (lt_of_lt_of_le (Reduction.Bits.ofBits_lt width _) hw),
      Nat.testBit_lt_two_pow (lt_of_lt_of_le hn hw)]

/-- The bits of `n` 64-bit limbs are the bits of their value. -/
theorem ofBits_limbBit {w : ℕ → ℕ} (n : ℕ) (hw : ∀ i < n, w i < 2 ^ 64) :
    Reduction.Bits.ofBits (64 * n) (limbBit w) = Reduction.value n w := by
  induction n with
  | zero => simp [Reduction.Bits.ofBits, Reduction.value]
  | succ n ih =>
    rw [Nat.mul_succ, ofBits_add, ih fun i hi => hw i (by omega), Reduction.value_succ]
    have e : Reduction.Bits.ofBits 64 (fun j => limbBit w (64 * n + j))
        = Reduction.Bits.ofBits 64 (w n).testBit := by
      refine Finset.sum_congr rfl fun j hj => ?_
      have hj' : j < 64 := Finset.mem_range.1 hj
      simp only [limbBit]
      rw [show (64 * n + j) / 64 = n by omega, show (64 * n + j) % 64 = j by omega]
    rw [e, ofBits_testBit (hw n (by omega)), Nat.mul_comm]

/-- Bit cells under the contract of `assign_bits` for each of `n` limbs hold the bits of
the limbs. -/
theorem limbBits_of {n : ℕ} {x : ℕ → Fp} {bit : ℕ → ℕ → Fp}
    (hb : ∀ k < n, Reduction.Bits.Contract 64 (x k) (bit k)) {w : ℕ → ℕ}
    (hw : Reduction.Limbs n x w) :
    ∀ k < 64 * n, bit (k / 64) (k % 64) = (((limbBit w k).toNat : ℕ) : Fp) := by
  intro k hk
  obtain ⟨m, hm, hx, hbit⟩ := hb (k / 64) (by omega)
  obtain ⟨e, lt⟩ := hw (k / 64) (by omega)
  have p64 : 2 ^ 64 < p := by norm_num [p]
  obtain rfl : m = w (k / 64) :=
    natCast_inj_of_lt (lt_trans hm p64) (lt_trans lt p64) (hx.symm.trans e)
  exact hbit (k % 64) (Nat.mod_lt _ (by norm_num))

/-- The bit cells of a region of the shape `bits of canonical limbs` hold the bits of
its limbs. -/
theorem Shape.«bits of canonical limbs».limbBits {r : Region Fp}
    (h : Shape.«bits of canonical limbs» r) {w : ℕ → ℕ}
    (hw : Reduction.Limbs 4 (fun i => r.advice 50 ((8 * i : ℕ) : ℤ)) w) :
    ∀ k < 256, ReductionChip.bit r ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = (((limbBit w k).toNat : ℕ) : Fp) :=
  limbBits_of (bit := fun i => ReductionChip.bit r ((8 * i : ℕ) : ℤ)) h.bits hw

/-- The bit cells of a region of the shape `bits of canonical limbs #1` hold the bits of
its limbs. -/
theorem Shape.«bits of canonical limbs #1».limbBits {r : Region Fp}
    (h : Shape.«bits of canonical limbs #1» r) {w : ℕ → ℕ}
    (hw : Reduction.Limbs 17 (fun i => r.advice 50 ((8 * i : ℕ) : ℤ)) w) :
    ∀ k < 1088, ReductionChip.bit r ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = (((limbBit w k).toNat : ℕ) : Fp) :=
  limbBits_of (bit := fun i => ReductionChip.bit r ((8 * i : ℕ) : ℤ)) h.bits hw

/-- The bit cells of a region of the shape `bits of canonical limbs #2` hold the bits of
its limb. -/
theorem Shape.«bits of canonical limbs #2».limbBits {r : Region Fp}
    (h : Shape.«bits of canonical limbs #2» r) {w : ℕ → ℕ}
    (hw : Reduction.Limbs 1 (fun i => r.advice 50 ((8 * i : ℕ) : ℤ)) w) :
    ∀ k < 64, ReductionChip.bit r ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = (((limbBit w k).toNat : ℕ) : Fp) :=
  limbBits_of (bit := fun i => ReductionChip.bit r ((8 * i : ℕ) : ℤ)) h.bits hw

/-- Bits whose cells are equal are equal. -/
theorem bool_of_cast_eq {a b : Bool} (h : ((a.toNat : ℕ) : Fp) = ((b.toNat : ℕ) : Fp)) :
    a = b := by
  have : (1 : Fp) ≠ 0 := one_ne_zero
  cases a <;> cases b <;> simp_all

variable {c : IronwoodJoinSplit.Cells Fp}

/-- The declared `ask` holds the reduction of `PRF^expand_sk([0x06])` modulo the order
of the scalar field. -/
theorem ask_limbs (h : Namespace.«shared keys».Constraints c.«shared keys») {hash : ℕ}
    (hh : IsBLAKE2bHash (IronwoodJoinSplit.intermediate c).«prf_expand_ask» hash) :
    IsLimbs (IronwoodJoinSplit.intermediate c).«ask» (hash % q) := by
  have k := h.«legacy key PRFs»
  obtain ⟨w, hw, e⟩ := reduce_hash (Component.«utilities.reduction.reduce».contract k.«ask mod Fq»)
    (cells := (IronwoodJoinSplit.intermediate c).«prf_expand_ask») (by
      intro i hi
      interval_cases i
      exacts [k.«ask mod Fq / quotient and remainder / integer equality / target limb»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #1»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #2»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #3»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #4»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #5»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #6»,
        k.«ask mod Fq / quotient and remainder / integer equality / target limb #7»]) hh
  refine ⟨w, fun i hi => ?_, e⟩
  have := hw i hi
  interval_cases i <;> exact this

/-- The scalar bit cells of the multiplication `ak` are the bit cells of `ask bits`. -/
theorem ak_bits (h : Namespace.«shared keys».Constraints c.«shared keys») :
    ∀ i < 256, CompleteCurveChip.bits
        (Component.«ecc.complete_curve.multiply».win c.«shared keys».«ak» (i / 4)) (i % 4)
      = ReductionChip.bit c.«shared keys».«ask bits» ((8 * (i / 64) : ℕ) : ℤ) (i % 64) := by
  have e : ∀ w < 64, ∀ j < 4, CompleteCurveChip.bits
        (Component.«ecc.complete_curve.multiply».win c.«shared keys».«ak» w) j
      = ReductionChip.bit c.«shared keys».«ask bits» ((8 * ((4 * w + j) / 64) : ℕ) : ℤ)
        ((4 * w + j) % 64) := by
    intro w hw
    interval_cases w
    each_field b0 := h "ak / select fixed-base window #" 0 " / scalar bit",
        b1 := h "ak / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "ak / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "ak / select fixed-base window #" 0 " / scalar bit #3" =>
      intro j hj
      interval_cases j
      exacts [b0, b1, b2, b3]
  intro i hi
  have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
  rwa [Nat.div_add_mod] at this

/-- The declared `ak^ℙ` is the multiple of the generator by the declared `ask`. -/
theorem ak_eq (h : Namespace.«shared keys».Constraints c.«shared keys») {G : Point}
    (hG : G ≠ 0) (order : q • G = 0)
    (table : Multiply.WindowTable 63 G (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply».table))
    {ask : ℕ} (ha : IsLimbs (IronwoodJoinSplit.intermediate c).«ask» ask) :
    (IronwoodJoinSplit.intermediate c).«ak_P» = coords (ask • G) := by
  obtain ⟨w, hw, rfl⟩ := ha
  have hl : Reduction.Limbs 4
      (fun i => c.«shared keys».«ask bits».advice 50 ((8 * i : ℕ) : ℤ)) w := by
    intro i hi
    have := hw i hi
    interval_cases i
    exacts [⟨h.«ask bits / limb».trans this.1, this.2⟩,
      ⟨h.«ask bits / limb #1».trans this.1, this.2⟩,
      ⟨h.«ask bits / limb #2».trans this.1, this.2⟩,
      ⟨h.«ask bits / limb #3».trans this.1, this.2⟩]
  have m := Component.«ecc.complete_curve.multiply».Constraints.contract hG order table h.«ak»
    (limbBit w) fun i hi => (ak_bits h i hi).trans (h.«ask bits».limbBits hl i hi)
  rw [show 256 = 64 * 4 from rfl, ofBits_limbBit 4 fun i hi => (hw i hi).2] at m
  exact m

/-- The words of `nk` hold the reduction of `PRF^expand_sk([0x07])` modulo the order of
the base field. -/
theorem nk_limbs (h : Namespace.«shared keys».Constraints c.«shared keys») {hash : ℕ}
    (hh : IsBLAKE2bHash (IronwoodJoinSplit.intermediate c).«prf_expand_nk» hash) :
    ∃ w : ℕ → ℕ, Reduction.Limbs 4 (nkWords c) w ∧ Reduction.value 4 w = hash % p := by
  have k := h.«legacy key PRFs»
  obtain ⟨w, hw, e⟩ := reduce_hash (Component.«utilities.reduction.reduce #1».contract
      k.«nk mod Fp»)
    (cells := (IronwoodJoinSplit.intermediate c).«prf_expand_nk») (by
      intro i hi
      interval_cases i
      exacts [k.«nk mod Fp / quotient and remainder / integer equality / target limb»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #1»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #2»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #3»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #4»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #5»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #6»,
        k.«nk mod Fp / quotient and remainder / integer equality / target limb #7»]) hh
  refine ⟨w, fun i hi => ?_, e⟩
  have := hw i hi
  interval_cases i <;> exact this

/-- The declared `rivk_ext` holds the reduction of `PRF^expand_sk([0x08])` modulo the
order of the scalar field. -/
theorem rivkExt_limbs (h : Namespace.«shared keys».Constraints c.«shared keys») {hash : ℕ}
    (hh : IsBLAKE2bHash (IronwoodJoinSplit.intermediate c).«prf_expand_rivk_ext» hash) :
    IsLimbs (IronwoodJoinSplit.intermediate c).«rivk_ext» (hash % q) := by
  have k := h.«legacy key PRFs»
  obtain ⟨w, hw, e⟩ := reduce_hash (Component.«utilities.reduction.reduce».contract
      k.«legacy rivk mod Fq»)
    (cells := (IronwoodJoinSplit.intermediate c).«prf_expand_rivk_ext») (by
      intro i hi
      interval_cases i
      exacts [k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #1»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #2»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #3»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #4»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #5»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #6»,
        k.«legacy rivk mod Fq / quotient and remainder / integer equality / target limb #7»]) hh
  refine ⟨w, fun i hi => ?_, e⟩
  have := hw i hi
  interval_cases i <;> exact this

/-- The declared `rivk_int` holds the reduction of its hash modulo the order of the
scalar field. -/
theorem rivkInt_limbs (h : Namespace.«shared keys».Constraints c.«shared keys») {hash : ℕ}
    (hh : IsBLAKE2bHash (IronwoodJoinSplit.intermediate c).«prf_expand_rivk_int» hash) :
    IsLimbs (IronwoodJoinSplit.intermediate c).«rivk_int» (hash % q) := by
  have k := h.«internal rivk»
  obtain ⟨w, hw, e⟩ := reduce_hash (Component.«utilities.reduction.reduce».contract
      k.«internal rivk mod Fq»)
    (cells := (IronwoodJoinSplit.intermediate c).«prf_expand_rivk_int») (by
      intro i hi
      interval_cases i
      exacts [k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #1»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #2»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #3»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #4»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #5»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #6»,
        k.«internal rivk mod Fq / quotient and remainder / integer equality / target limb #7»]) hh
  refine ⟨w, fun i hi => ?_, e⟩
  have := hw i hi
  interval_cases i <;> exact this

/-- The `y`-coordinate of the declared `ak^ℙ` is not zero. -/
theorem ak_snd_ne_zero (h : Namespace.«shared keys».Constraints c.«shared keys») :
    (IronwoodJoinSplit.intermediate c).«ak_P».2 ≠ 0 := by
  have := h.«nonidentity ak».ne_zero
  rwa [h.«nonidentity ak / original»] at this

/-- The words of `ak` hold the `x`-coordinate of the declared `ak^ℙ`. -/
theorem ak_limbs (h : Namespace.«shared keys».Constraints c.«shared keys») :
    ∃ w : ℕ → ℕ, Reduction.Limbs 4 (akWords c) w
      ∧ Reduction.value 4 w = (IronwoodJoinSplit.intermediate c).«ak_P».1.val := by
  obtain ⟨w, hw, e⟩ := Component.«utilities.reduction.base_words».contract h.«canonical ak»
  exact ⟨w, hw, e.trans (congrArg ZMod.val
    h.«canonical ak / bind canonical base field limbs / base field value»)⟩

/-- The declared `nk` is the field element of the words of `nk`. -/
theorem nk_eq (h : Namespace.«shared keys».Constraints c.«shared keys») {w : ℕ → ℕ}
    (hw : Reduction.Limbs 4 (nkWords c) w) :
    (IronwoodJoinSplit.intermediate c).«nk» = ((Reduction.value 4 w : ℕ) : Fp) := by
  refine h.«nk».contract w fun i hi => ?_
  have := hw i hi
  interval_cases i
  exacts [⟨h.«nk / limb».trans this.1, this.2⟩, ⟨h.«nk / limb #1».trans this.1, this.2⟩,
    ⟨h.«nk / limb #2».trans this.1, this.2⟩, ⟨h.«nk / limb #3».trans this.1, this.2⟩]

/-! ## The incoming viewing keys -/

/-- Bit `k` of the message of the shared hash of `Commit^ivk`: 255 bit cells of
`ak bits`, then 255 of `nk bits`. -/
def ivkBit (c : IronwoodJoinSplit.Cells Fp) (k : ℕ) : Fp :=
  if k < 255 then
    ReductionChip.bit c.«shared keys».«ak bits» ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
  else
    ReductionChip.bit c.«shared keys».«nk bits» ((8 * ((k - 255) / 64) : ℕ) : ℤ) ((k - 255) % 64)

/-- The message bit cells of the shared hash of `Commit^ivk`. -/
theorem ivk_bits (h : Namespace.«shared keys».Constraints c.«shared keys») :
    ∀ i < 510, (Component.«ecc.complete_curve.sinsemilla_hash».sym
        c.«shared keys».«shared IVK hash» (i / 10)).advice (i % 10) 0 = ivkBit c i := by
  have e : ∀ s < 51, ∀ j < 10, (Component.«ecc.complete_curve.sinsemilla_hash».sym
        c.«shared keys».«shared IVK hash» s).advice j 0 = ivkBit c (10 * s + j) := by
    intro s hs
    interval_cases s
    each_field b0 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit",
        b1 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #1",
        b2 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #2",
        b3 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #3",
        b4 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #4",
        b5 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #5",
        b6 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #6",
        b7 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #7",
        b8 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #8",
        b9 := h "shared IVK hash / Sinsemilla symbol #" 0 " / message bit #9" =>
      intro j hj
      interval_cases j
      exacts [b0, b1, b2, b3, b4, b5, b6, b7, b8, b9]
  intro i hi
  have := e (i / 10) (by omega) (i % 10) (Nat.mod_lt _ (by norm_num))
  rwa [Nat.div_add_mod] at this

/-- The scalar bit cells of the blinding of the external `ivk` are the bit cells of its
`rivk bits`. -/
theorem «external ivk».blind_bits {n : Namespace.«external ivk».Cells Fp}
    (h : Namespace.«external ivk».Constraints n) :
    ∀ i < 256, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #1».win
        n.«CommitIvk».«Sinsemilla blinding» (i / 4)) (i % 4)
      = ReductionChip.bit n.«rivk bits» ((8 * (i / 64) : ℕ) : ℤ) (i % 64) := by
  have e : ∀ w < 64, ∀ j < 4, CompleteCurveChip.bits
        (Component.«ecc.complete_curve.multiply #1».win n.«CommitIvk».«Sinsemilla blinding» w) j
      = ReductionChip.bit n.«rivk bits» ((8 * ((4 * w + j) / 64) : ℕ) : ℤ)
        ((4 * w + j) % 64) := by
    intro w hw
    interval_cases w
    each_field b0 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit",
        b1 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #3" =>
      intro j hj
      interval_cases j
      exacts [b0, b1, b2, b3]
  intro i hi
  have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
  rwa [Nat.div_add_mod] at this

/-- The scalar bit cells of the blinding of the internal `ivk` are the bit cells of its
`rivk bits`. -/
theorem «internal ivk».blind_bits {n : Namespace.«internal ivk».Cells Fp}
    (h : Namespace.«internal ivk».Constraints n) :
    ∀ i < 256, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #1».win
        n.«CommitIvk».«Sinsemilla blinding» (i / 4)) (i % 4)
      = ReductionChip.bit n.«rivk bits» ((8 * (i / 64) : ℕ) : ℤ) (i % 64) := by
  have e : ∀ w < 64, ∀ j < 4, CompleteCurveChip.bits
        (Component.«ecc.complete_curve.multiply #1».win n.«CommitIvk».«Sinsemilla blinding» w) j
      = ReductionChip.bit n.«rivk bits» ((8 * ((4 * w + j) / 64) : ℕ) : ℤ)
        ((4 * w + j) % 64) := by
    intro w hw
    interval_cases w
    each_field b0 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit",
        b1 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "CommitIvk / Sinsemilla blinding / select fixed-base window #" 0 " / scalar bit #3" =>
      intro j hj
      interval_cases j
      exacts [b0, b1, b2, b3]
  intro i hi
  have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
  rwa [Nat.div_add_mod] at this

/-- The bits of the value of 64-bit limbs. -/
theorem testBit_value {w : ℕ → ℕ} (n : ℕ) (hw : ∀ i < n, w i < 2 ^ 64) {k : ℕ}
    (hk : k < 64 * n) : (Reduction.value n w).testBit k = limbBit w k := by
  rw [← ofBits_limbBit n hw, Reduction.Bits.testBit_ofBits _ hk]

/-- The bits of two sequences of 255 bits, one after the other. -/
theorem getD_i2lebsp_append (a b : ℕ) {i : ℕ} (hi : i < 510) :
    (i2lebsp 255 a ++ i2lebsp 255 b).getD i false
      = if i < 255 then a.testBit i else b.testBit (i - 255) := by
  by_cases h : i < 255
  · simp [i2lebsp, List.getD_eq_getElem?_getD, List.getElem?_append_left, h]
  · have hl : (i2lebsp 255 a).length ≤ i := by simp [i2lebsp]; omega
    simp only [h, ↓reduceIte]
    rw [List.getD_eq_getElem?_getD, List.getElem?_append_right hl]
    simp [i2lebsp, show i - 255 < 255 by omega]

/-- A commitment of `Commit^ivk`, for the blinding of one scope: the result of `blind` is
the commitment to the words of `ak` and of `nk` with the limbs of its `rivk bits`. -/
theorem commitIvk_blind {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generators) (hQ : Q ≠ 0)
    (hq : ((2593820817260930114322133467408868473290945477826616247349533151445648376562 : Fp),
      (12214744946019415453501880094709511126888074367290315326445800415816181472958 : Fp)) =
          coords Q)
    (hR : R ≠ 0) (order : q • R = 0)
    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #1».table))
    (h : Namespace.«shared keys».Constraints c.«shared keys») {wa wn : ℕ → ℕ}
    (hwa : Reduction.Limbs 4 (akWords c) wa) (hwn : Reduction.Limbs 4 (nkWords c) wn)
    {n : Component.«ecc.complete_curve.blind».Cells Fp}
    (hb : Component.«ecc.complete_curve.blind».Constraints n) {rb : Region Fp}
    (hrb : Shape.«bits of canonical limbs» rb)
    (hx : Cell.«complete point addition».«x» n.«blind Sinsemilla commitment»
      = Cell.«Sinsemilla additions».«x_r #101»
          c.«shared keys».«shared IVK hash».«Sinsemilla additions»)
    (hy : Cell.«complete point addition».«y» n.«blind Sinsemilla commitment»
      = Cell.«Sinsemilla additions».«y_r #101»
          c.«shared keys».«shared IVK hash».«Sinsemilla additions»)
    (hbits : ∀ i < 256, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #1».win
        n.«Sinsemilla blinding» (i / 4)) (i % 4)
      = ReductionChip.bit rb ((8 * (i / 64) : ℕ) : ℤ) (i % 64))
    {wr : ℕ → ℕ} (hwr : Reduction.Limbs 4 (fun i => rb.advice 50 ((8 * i : ℕ) : ℤ)) wr) :
    ∃ P : Point, Sinsemilla.commit S Q R (Reduction.value 4 wr)
        (i2lebsp 255 (Reduction.value 4 wa) ++ i2lebsp 255 (Reduction.value 4 wn)) = some P
      ∧ (Cell.«complete point addition».«sum x» n.«blind Sinsemilla commitment»,
        Cell.«complete point addition».«sum y» n.«blind Sinsemilla commitment») = coords P := by
  have hla : Reduction.Limbs 4
      (fun i => c.«shared keys».«ak bits».advice 50 ((8 * i : ℕ) : ℤ)) wa := by
    intro i hi
    have := hwa i hi
    interval_cases i
    exacts [⟨h.«ak bits / limb».trans this.1, this.2⟩,
      ⟨h.«ak bits / limb #1».trans this.1, this.2⟩,
      ⟨h.«ak bits / limb #2».trans this.1, this.2⟩,
      ⟨h.«ak bits / limb #3».trans this.1, this.2⟩]
  have hln : Reduction.Limbs 4
      (fun i => c.«shared keys».«nk bits».advice 50 ((8 * i : ℕ) : ℤ)) wn := by
    intro i hi
    have := hwn i hi
    interval_cases i
    exacts [⟨h.«nk bits / limb».trans this.1, this.2⟩,
      ⟨h.«nk bits / limb #1».trans this.1, this.2⟩,
      ⟨h.«nk bits / limb #2».trans this.1, this.2⟩,
      ⟨h.«nk bits / limb #3».trans this.1, this.2⟩]
  obtain ⟨P, hP, eP, -⟩ := Component.«ecc.complete_curve.sinsemilla_hash».Constraints.contract
    tbl hQ hq h.«shared IVK hash»
    (i2lebsp 255 (Reduction.value 4 wa) ++ i2lebsp 255 (Reduction.value 4 wn))
    (by simp [i2lebsp]) (fun i hi => (ivk_bits h i hi).trans (by
      rw [getD_i2lebsp_append _ _ hi]
      unfold ivkBit
      split_ifs with hi'
      · rw [h.«ak bits».limbBits hla i (by omega),
          testBit_value 4 (fun i hi => (hwa i hi).2) (by omega)]
      · rw [h.«nk bits».limbBits hln (i - 255) (by omega),
          testBit_value 4 (fun i hi => (hwn i hi).2) (by omega)]))
  have b := Component.«ecc.complete_curve.blind».Constraints.contract hR order table hb P
    (limbBit wr) ((Prod.ext hx hy).trans eP)
    fun i hi => (hbits i hi).trans (hrb.limbBits hwr i hi)
  rw [show 256 = 64 * 4 from rfl, ofBits_limbBit 4 fun i hi => (hwr i hi).2] at b
  exact ⟨_, by rw [Sinsemilla.commit, hP]; rfl, b⟩

/-- The declared `ivk_ext` is the `x`-coordinate of the commitment to the words of `ak`
and of `nk` with the declared `rivk_ext`, and is not zero. -/
theorem ivkExt_eq {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generators) (hQ : Q ≠ 0)
    (hq : ((2593820817260930114322133467408868473290945477826616247349533151445648376562 : Fp),
      (12214744946019415453501880094709511126888074367290315326445800415816181472958 : Fp)) =
          coords Q)
    (hR : R ≠ 0) (order : q • R = 0)
    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #1».table))
    (h : Namespace.«shared keys».Constraints c.«shared keys») {wa wn : ℕ → ℕ}
    (hwa : Reduction.Limbs 4 (akWords c) wa) (hwn : Reduction.Limbs 4 (nkWords c) wn)
    {rivk : ℕ} (hr : IsLimbs (IronwoodJoinSplit.intermediate c).«rivk_ext» rivk) :
    (∃ P : Point, Sinsemilla.commit S Q R rivk
        (i2lebsp 255 (Reduction.value 4 wa) ++ i2lebsp 255 (Reduction.value 4 wn)) = some P
      ∧ (IronwoodJoinSplit.intermediate c).«ivk_ext» = (coords P).1)
    ∧ (IronwoodJoinSplit.intermediate c).«ivk_ext» ≠ 0 := by
  obtain ⟨wr, hwr, rfl⟩ := hr
  refine ⟨?_, ?_⟩
  · obtain ⟨P, hP, e⟩ := commitIvk_blind tbl hQ hq hR order table h hwa hwn
      h.«external ivk».«CommitIvk» h.«external ivk».«rivk bits»
      h.«external ivk / CommitIvk / blind Sinsemilla commitment / x»
      h.«external ivk / CommitIvk / blind Sinsemilla commitment / y»
      («external ivk».blind_bits h.«external ivk») (wr := wr) (by
        intro i hi
        have := hwr i hi
        interval_cases i
        exacts [⟨h.«external ivk / rivk bits / limb».trans this.1, this.2⟩,
      ⟨h.«external ivk / rivk bits / limb #1».trans this.1, this.2⟩,
      ⟨h.«external ivk / rivk bits / limb #2».trans this.1, this.2⟩,
      ⟨h.«external ivk / rivk bits / limb #3».trans this.1, this.2⟩])
    exact ⟨P, hP, congrArg Prod.fst e⟩
  · have := h.«external ivk».«nonzero ivk».ne_zero
    rwa [h.«external ivk».«nonzero ivk / original»] at this

/-- The declared `ivk_int` is the `x`-coordinate of the commitment to the words of `ak`
and of `nk` with the declared `rivk_int`, and is not zero. -/
theorem ivkInt_eq {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generators) (hQ : Q ≠ 0)
    (hq : ((2593820817260930114322133467408868473290945477826616247349533151445648376562 : Fp),
      (12214744946019415453501880094709511126888074367290315326445800415816181472958 : Fp)) =
          coords Q)
    (hR : R ≠ 0) (order : q • R = 0)
    (table : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #1».table))
    (h : Namespace.«shared keys».Constraints c.«shared keys») {wa wn : ℕ → ℕ}
    (hwa : Reduction.Limbs 4 (akWords c) wa) (hwn : Reduction.Limbs 4 (nkWords c) wn)
    {rivk : ℕ} (hr : IsLimbs (IronwoodJoinSplit.intermediate c).«rivk_int» rivk) :
    (∃ P : Point, Sinsemilla.commit S Q R rivk
        (i2lebsp 255 (Reduction.value 4 wa) ++ i2lebsp 255 (Reduction.value 4 wn)) = some P
      ∧ (IronwoodJoinSplit.intermediate c).«ivk_int» = (coords P).1)
    ∧ (IronwoodJoinSplit.intermediate c).«ivk_int» ≠ 0 := by
  obtain ⟨wr, hwr, rfl⟩ := hr
  refine ⟨?_, ?_⟩
  · obtain ⟨P, hP, e⟩ := commitIvk_blind tbl hQ hq hR order table h hwa hwn
      h.«internal ivk».«CommitIvk» h.«internal ivk».«rivk bits»
      h.«internal ivk / CommitIvk / blind Sinsemilla commitment / x»
      h.«internal ivk / CommitIvk / blind Sinsemilla commitment / y»
      («internal ivk».blind_bits h.«internal ivk») (wr := wr) (by
        intro i hi
        have := hwr i hi
        interval_cases i
        exacts [⟨h.«internal ivk / rivk bits / limb».trans this.1, this.2⟩,
      ⟨h.«internal ivk / rivk bits / limb #1».trans this.1, this.2⟩,
      ⟨h.«internal ivk / rivk bits / limb #2».trans this.1, this.2⟩,
      ⟨h.«internal ivk / rivk bits / limb #3».trans this.1, this.2⟩])
    exact ⟨P, hP, congrArg Prod.fst e⟩
  · have := h.«internal ivk».«nonzero ivk».ne_zero
    rwa [h.«internal ivk».«nonzero ivk / original»] at this

end Orchard.Circuit.IronwoodRecovery
