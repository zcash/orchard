module

public import Orchard.Proofs.Complete.IronwoodRecovery.Honest
public import Orchard.Proofs.Sound.IronwoodRecovery.NoteBits

/-!
# The encoding of a note as an integer

`noteInt` is the integer whose bits are those of the encoding of a note, `noteBit`. Its
17 limbs are the words that the circuit hashes and commits to. This module says which
limbs and bits of it are those of the value, of `ρ`, of `ψ`, and of the two points.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities

/-- The integer whose bits are those of the encoding of a note. -/
def noteInt (gd pkd : Fp × Fp) (v rho psi : ℕ) : ℕ :=
  Reduction.Bits.ofBits 1088 (noteBit gd pkd v rho psi)

variable {gd pkd : Fp × Fp} {v rho psi : ℕ}

theorem noteInt_lt : noteInt gd pkd v rho psi < 2 ^ 1088 := Reduction.Bits.ofBits_lt _ _

/-- The bits of the integer of a note are those of its encoding. -/
theorem noteInt_testBit {k : ℕ} (hk : k < 1088) :
    (noteInt gd pkd v rho psi).testBit k = noteBit gd pkd v rho psi k :=
  Reduction.Bits.testBit_ofBits _ hk

/-- Limbs with the same 64 bits are equal. -/
theorem word_eq_of_testBit {a b : ℕ} (ha : a < 2 ^ 64) (hb : b < 2 ^ 64)
    (h : ∀ i < 64, a.testBit i = b.testBit i) : a = b := by
  refine Nat.eq_of_testBit_eq fun i => ?_
  by_cases hi : i < 64
  · exact h i hi
  · have h64 : 2 ^ 64 ≤ 2 ^ i := Nat.pow_le_pow_right (by norm_num) (by omega)
    rw [Nat.testBit_lt_two_pow (lt_of_lt_of_le ha h64),
      Nat.testBit_lt_two_pow (lt_of_lt_of_le hb h64)]

/-- A limb of the integer of a note, from an integer whose bits the encoding holds
from the first bit of that limb. -/
theorem noteInt_word {n j k : ℕ} (hj : 64 * (j + k) + 64 ≤ 1088)
    (h : ∀ i < 64, noteBit gd pkd v rho psi (64 * (j + k) + i) = n.testBit (64 * k + i)) :
    Reduction.word (noteInt gd pkd v rho psi) (j + k) = Reduction.word n k := by
  refine word_eq_of_testBit (Reduction.word_lt _ _) (Reduction.word_lt _ _) fun i hi => ?_
  rw [testBit_word _ _ hi, testBit_word _ _ hi, noteInt_testBit (by omega), h i hi]

/-- Limb 8 of the integer of a note is its value. -/
theorem noteInt_value (hv : v < 2 ^ 64) : Reduction.word (noteInt gd pkd v rho psi) 8 = v := by
  have e := noteInt_word (gd := gd) (pkd := pkd) (v := v) (rho := rho) (psi := psi) (n := v)
    (j := 8) (k := 0) (by norm_num) fun i hi => by
      unfold noteBit
      simp only [show ¬ (64 * (8 + 0) + i < 255) by omega,
      show ¬ (64 * (8 + 0) + i < 256) by omega,
      show ¬ (64 * (8 + 0) + i < 511) by omega,
      show ¬ (64 * (8 + 0) + i < 512) by omega,
      show 64 * (8 + 0) + i < 576 by omega, ↓reduceIte]
      rw [show 64 * (8 + 0) + i - 512 = 64 * 0 + i by omega]
  rw [show (8 : ℕ) = 8 + 0 from rfl, e]
  unfold Reduction.word
  simpa using Nat.mod_eq_of_lt hv

/-- Limbs 9 to 12 of the integer of a note are those of `ρ`. -/
theorem noteInt_rho {k : ℕ} (hk : k < 4) :
    Reduction.word (noteInt gd pkd v rho psi) (9 + k) = Reduction.word rho k :=
  noteInt_word (by omega) fun i hi => by
    unfold noteBit
    simp only [show ¬ (64 * (9 + k) + i < 255) by omega,
      show ¬ (64 * (9 + k) + i < 256) by omega,
      show ¬ (64 * (9 + k) + i < 511) by omega,
      show ¬ (64 * (9 + k) + i < 512) by omega,
      show ¬ (64 * (9 + k) + i < 576) by omega,
      show 64 * (9 + k) + i < 832 by omega, ↓reduceIte]
    rw [show 64 * (9 + k) + i - 576 = 64 * k + i by omega]

/-- Limbs 13 to 16 of the integer of a note are those of `ψ`. -/
theorem noteInt_psi {k : ℕ} (hk : k < 4) :
    Reduction.word (noteInt gd pkd v rho psi) (13 + k) = Reduction.word psi k :=
  noteInt_word (by omega) fun i hi => by
    unfold noteBit
    simp only [show ¬ (64 * (13 + k) + i < 255) by omega,
      show ¬ (64 * (13 + k) + i < 256) by omega,
      show ¬ (64 * (13 + k) + i < 511) by omega,
      show ¬ (64 * (13 + k) + i < 512) by omega,
      show ¬ (64 * (13 + k) + i < 576) by omega,
      show ¬ (64 * (13 + k) + i < 832) by omega, ↓reduceIte]
    rw [show 64 * (13 + k) + i - 832 = 64 * k + i by omega]

end Orchard.Circuit.IronwoodRecovery
