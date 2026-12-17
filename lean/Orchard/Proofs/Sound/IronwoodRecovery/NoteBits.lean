module

public import Orchard.Proofs.Sound.IronwoodRecovery.Keys

/-!
# The bits of the encoding of a note

The encoding of a note is 17 words of 64 bits: the encodings of `g_d` and of `pk_d`,
the value, `ρ`, and `ψ`. `noteBit` is its bits in terms of those values, and the
lemmas of this module give the two bit sequences that the statement names in terms
of it: `noteRepr`, which `H^rcm` hashes, and the message of `NoteCommit`, which
leaves out the top bit of `ρ` and of `ψ`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- Bit `k` of the encoding of a note, from the coordinates of `g_d` and of `pk_d`, the
value, `ρ`, and `ψ`. -/
def noteBit (gd pkd : Fp × Fp) (v rho psi : ℕ) (k : ℕ) : Bool :=
  if k < 255 then gd.1.val.testBit k
  else if k < 256 then gd.2.val.testBit 0
  else if k < 511 then pkd.1.val.testBit (k - 256)
  else if k < 512 then pkd.2.val.testBit 0
  else if k < 576 then v.testBit (k - 512)
  else if k < 832 then rho.testBit (k - 576)
  else psi.testBit (k - 832)

/-- The bits of 64-bit words are the bits of their limbs. -/
theorem wordsBits_eq (n : ℕ) (w : ℕ → ℕ) :
    wordsBits n w = (List.range (64 * n)).map (limbBit w) := by
  induction n with
  | zero => simp [wordsBits]
  | succ n ih =>
    have e : wordsBits (n + 1) w = wordsBits n w ++ i2lebsp 64 (w n) := by
      simp [wordsBits, List.range_succ]
    rw [e, ih, Nat.mul_succ, List.range_add, List.map_append, List.map_map]
    congr 1
    refine List.map_congr_left fun j hj => ?_
    have hj' : j < 64 := List.mem_range.1 hj
    simp only [Function.comp, limbBit]
    rw [show (64 * n + j) / 64 = n by omega, show (64 * n + j) % 64 = j by omega]

/-- Two sequences that are each given by index, one after the other. -/
theorem map_range_append {α : Type} (a b : ℕ) (f g : ℕ → α) :
    (List.range a).map f ++ (List.range b).map g
      = (List.range (a + b)).map fun k => if k < a then f k else g (k - a) := by
  rw [List.range_add, List.map_append, List.map_map]
  congr 1
  · refine List.map_congr_left fun k hk => ?_
    simp only [List.mem_range.1 hk, ↓reduceIte]
  · refine List.map_congr_left fun k _ => ?_
    simp

theorem singleton_eq_map_range {α : Type} (x : α) : [x] = (List.range 1).map fun _ => x := rfl

/-- `noterepr`, as the bits of the encoding of a note. -/
theorem noteRepr_eq (gd pkd : Point) (v rho : ℕ) (psi : Fp) :
    noteRepr gd pkd v (i2lebsp 256 rho) psi
      = (List.range 1088).map (noteBit (coords gd) (coords pkd) v rho psi.val) := by
  simp only [noteRepr, reprP, i2lebsp, singleton_eq_map_range, map_range_append, Nat.reduceAdd]
  refine List.map_congr_left fun k hk => ?_
  have hk' := List.mem_range.1 hk
  simp only [noteBit]
  split_ifs <;> first | omega | exact congrArg (Nat.testBit _) (by omega)

/-- The bit of the encoding of a note that bit `m` of the message of `NoteCommit` is: the
message leaves out bit 831, the top bit of `ρ`. -/
def noteIndex (m : ℕ) : ℕ := if m < 831 then m else m + 1

/-- A sequence that is given by index, by index. -/
theorem getD_map_range {α : Type} {n i : ℕ} (f : ℕ → α) (d : α) (hi : i < n) :
    ((List.range n).map f).getD i d = f i := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_map, List.getElem?_range hi]
  rfl

/-- The message of `NoteCommit`, as the bits of the encoding of a note. -/
theorem noteCommit_message_eq (gd pkd : Point) (v rho : ℕ) (psi : Fp) :
    reprP gd ++ reprP pkd ++ i2lebsp 64 v ++ i2lebsp 255 rho ++ i2lebsp 255 psi.val
      = (List.range 1086).map fun m =>
        noteBit (coords gd) (coords pkd) v rho psi.val (noteIndex m) := by
  simp only [noteIndex, reprP, i2lebsp, singleton_eq_map_range, map_range_append, Nat.reduceAdd]
  refine List.map_congr_left fun k hk => ?_
  have hk' := List.mem_range.1 hk
  simp only [noteBit]
  split_ifs <;> first | omega | exact congrArg (Nat.testBit _) (by omega)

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
theorem Namespace.«point bits».Constraints.bits {n : Namespace.«point bits».Cells Fp}
    (h : Namespace.«point bits».Constraints n) :
    (∀ k < 256, ReductionChip.bit n.«x bits».«base bits» ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ((((n.«x bits».«canonical base encoding».«bind canonical base field limbs».advice 50
        0).val.testBit k).toNat : ℕ) : Fp))
    ∧ ReductionChip.bit n.«y parity» ((8 * (0 / 64) : ℕ) : ℤ) (0 % 64)
      = ((((n.«canonical y».«bind canonical base field limbs».advice 50 0).val.testBit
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
