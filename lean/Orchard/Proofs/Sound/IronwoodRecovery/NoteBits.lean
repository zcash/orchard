module

public import Orchard.Proofs.Sound.IronwoodRecovery.Keys
public import Orchard.Proofs.IronwoodRecovery.NoteBits

/-!
# The bits of a note, from its cells

`noteBit_of_limbs`: limbs whose first 512 bits are the encodings of two points hold
the bits of the encoding of a note, `noteBit` of
`Orchard/Proofs/IronwoodRecovery/NoteBits.lean`. `Namespace.«point bits».Constraints.bits`:
the bit cells of the namespace `point bits` hold the bits of the coordinates of a point
that its canonical encodings bind.
-/
@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec
open Arithmetic

/-- Limbs whose first 512 bits are the encodings of two points hold the bits of the
encoding of a note, with the value, `ρ`, and `ψ` that the other limbs hold. -/
theorem noteBit_of_limbs {w : ℕ → ℕ} (hw : ∀ i < 17, w i < 2 ^ 64) {gd pkd : Fp × Fp}
    (hg : ∀ k < 255, limbBit w k = gd.1.val.testBit k)
    (hgy : limbBit w 255 = gd.2.val.testBit 0)
    (hp : ∀ k < 255, limbBit w (256 + k) = pkd.1.val.testBit k)
    (hpy : limbBit w 511 = pkd.2.val.testBit 0) :
    ∀ k < 1088, limbBit w k = noteBit gd pkd (w 8) (Reduction.value 4 fun i => w (9 + i))
      (Reduction.value 4 fun i => w (13 + i)) k := by
  intro k hk
  unfold noteBit
  split_ifs with h1 h2 h3 h4 h5 h6
  · exact hg k h1
  · rw [show k = 255 by omega]; exact hgy
  · rw [← hp (k - 256) (by omega), show 256 + (k - 256) = k by omega]
  · rw [show k = 511 by omega]; exact hpy
  · simp only [limbBit]
    rw [show k / 64 = 8 by omega, show k % 64 = k - 512 by omega]
  · rw [testBit_value 4 (fun i hi => hw (9 + i) (by omega)) (by omega)]
    simp only [limbBit]
    rw [show 9 + (k - 576) / 64 = k / 64 by omega, show (k - 576) % 64 = k % 64 by omega]
  · rw [testBit_value 4 (fun i hi => hw (13 + i) (by omega)) (by omega)]
    simp only [limbBit]
    rw [show 13 + (k - 832) / 64 = k / 64 by omega, show (k - 832) % 64 = k % 64 by omega]

/-! ## The bits of a point -/

/-- The bit cells of the namespace `point bits` hold the bits of the `x`-coordinate that
its canonical encoding binds, and the low bit of the `y`-coordinate. -/
theorem Arithmetic.Namespace.«point bits».Constraints.bits {n : Namespace.«point bits».Cells Fp}
    (h : Namespace.«point bits».Constraints n) :
    (∀ k < 256, ReductionChip.bit n.«x bits».«base bits» ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ((((n.«x bits».«canonical base encoding».«bind canonical base field limbs».advice 49
        0).val.testBit k).toNat : ℕ) : Fp))
    ∧ ReductionChip.bit n.«y parity» ((8 * (0 / 64) : ℕ) : ℤ) (0 % 64)
      = ((((n.«canonical y».«bind canonical base field limbs».advice 49 0).val.testBit
        0).toNat : ℕ) : Fp) := by
  have hx := h.«x bits»
  obtain ⟨wx, hwx, ex⟩ :=
    Component.«utilities.reduction.base_words».contract hx.«canonical base encoding»
  obtain ⟨wy, hwy, ey⟩ := Component.«utilities.reduction.base_words».contract h.«canonical y»
  refine ⟨fun k hk => ?_, ?_⟩
  · rw [← ex, testBit_value 4 (fun i hi => (hwx i hi).2) (by omega)]
    refine hx.«base bits».limbBits (fun i hi => ?_) k hk
    have := hwx i hi
    interval_cases i
    exacts [⟨hx.«base bits / limb».trans this.1, this.2⟩,
      ⟨hx.«base bits / limb #1».trans this.1, this.2⟩,
      ⟨hx.«base bits / limb #2».trans this.1, this.2⟩,
      ⟨hx.«base bits / limb #3».trans this.1, this.2⟩]
  · rw [← ey, testBit_value 4 (fun i hi => (hwy i hi).2) (by omega)]
    refine h.«y parity».limbBits (w := wy) (fun i hi => ?_) 0 (by norm_num)
    obtain rfl : i = 0 := by omega
    have := hwy 0 (by norm_num)
    exact ⟨h.«y parity / limb».trans this.1, this.2⟩

end Orchard.Circuit.IronwoodRecovery
