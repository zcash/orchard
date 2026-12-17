module

public import Orchard.Proofs.Sound.IronwoodRecovery.Nibbles

/-!
# The wiring of the BLAKE2b regions

A region that hashes with BLAKE2b copies each nibble of a message into the input column
of the call, which the binary circuit binds, and packs the nibbles of a 64-bit word
into the word. The structures here say where each region reads the nibbles of each
call from, and what each packed word is. `Blake2b/Regions.lean`, which is generated,
proves them of the shapes of the transcription.

- `KeyHashWiring`: `ZIP 2005 ask and nk PRFs`, which hashes `sk` with `0x06` and with
  `0x07`.
- `ExtRivkWiring`: `ZIP 2005 external rivk PRF`, which hashes `sk` with `0x08`. The
  region takes the nibbles of `sk` by copies that leave it.
- `IntRivkWiring`: `ZIP 32 internal rivk`, which hashes `0x83` and the words of `ak` and
  `nk` under the words of `rivk_ext`.
- `NoteHashWiring`: `ZIP 2005 BLAKE2b`, which hashes `0x09` and `ρ`, and `0x0B` and the
  encoding of the note, under `rseed`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec

/-- The gate `pack nibbles into a word` on sixteen rows from an accumulator of zero: the
last accumulator is the word of the nibbles `e`, which the rows take the most
significant first. -/
theorem pack_word {p x e : ℕ → Fp} (h0 : p 0 = 0)
    (hg : ∀ t < 16, p t * 16 + x t - p (t + 1) = 0) (hx : ∀ t < 16, x t = e (15 - t)) :
    p 16 = ∑ t ∈ Finset.range 16, e t * 16 ^ t := by
  have step : ∀ t < 16, p (t + 1) = p t * 16 + e (15 - t) := fun t ht => by
    rw [← hx t ht]
    linear_combination -(hg t ht)
  simp only [Finset.sum_range_succ, Finset.sum_range_zero]
  rw [step 15 (by norm_num), step 14 (by norm_num), step 13 (by norm_num),
    step 12 (by norm_num), step 11 (by norm_num), step 10 (by norm_num), step 9 (by norm_num),
    step 8 (by norm_num), step 7 (by norm_num), step 6 (by norm_num), step 5 (by norm_num),
    step 4 (by norm_num), step 3 (by norm_num), step 2 (by norm_num), step 1 (by norm_num),
    step 0 (by norm_num), h0]
  ring

/-- The wiring of a region `ZIP 2005 ask and nk PRFs`. -/
structure KeyHashWiring (r : Region Fp) : Prop where
  askSeed : ∀ k : ℕ, k < 64 → r.advice 19 (80 + (k : ℤ)) = r.advice 14 (16 + (k : ℤ))
  askTag0 : r.advice 19 144 = 6
  askTag1 : r.advice 19 145 = 0
  nkSeed : ∀ k : ℕ, k < 64 → r.advice 19 (147 + (k : ℤ)) = r.advice 14 (16 + (k : ℤ))
  nkTag0 : r.advice 19 211 = 7
  nkTag1 : r.advice 19 212 = 0

/-- The wiring of a region `ZIP 2005 external rivk PRF`. -/
structure ExtRivkWiring (r : Region Fp) : Prop where
  tag0 : r.advice 19 80 = 8
  tag1 : r.advice 19 81 = 0

/-- The wiring of a region `ZIP 32 internal rivk`: word `i` of the twelve that it
encodes has its nibbles in column 24 from the offset `16 + 33 i`. -/
structure IntRivkWiring (r : Region Fp) : Prop where
  key : ∀ i : ℕ, i < 4 → ∀ t : ℕ, t < 16 →
    r.advice 19 (412 + 16 * (i : ℤ) + (t : ℤ)) = r.advice 24 (16 + 33 * (i : ℤ) + (t : ℤ))
  tag0 : r.advice 19 476 = 3
  tag1 : r.advice 19 477 = 8
  message : ∀ i : ℕ, i < 8 → ∀ t : ℕ, t < 16 →
    r.advice 19 (478 + 16 * (i : ℤ) + (t : ℤ)) = r.advice 24 (148 + 33 * (i : ℤ) + (t : ℤ))
  packed : ∀ i : ℕ, i < 12 → r.advice 28 (48 + 33 * (i : ℤ))
    = ∑ t ∈ Finset.range 16, r.advice 24 (16 + 33 * (i : ℤ) + (t : ℤ)) * 16 ^ t

/-- The wiring of a region `ZIP 2005 BLAKE2b`, whose nibbles are in the column `nib` and
whose packed words are in the column `acc`: the nibbles of `rseed` are from the offset
16, and those of word `i` of the encoding of the note from the offset `80 + 16 i`. -/
structure NoteHashWiring (r : Region Fp) (nib acc : ℕ) : Prop where
  psiSeed : ∀ k : ℕ, k < 64 → r.advice 19 (352 + (k : ℤ)) = r.advice nib (16 + (k : ℤ))
  psiTag0 : r.advice 19 416 = 9
  psiTag1 : r.advice 19 417 = 0
  psiRho : ∀ k : ℕ, k < 64 → r.advice 19 (418 + (k : ℤ)) = r.advice nib (224 + (k : ℤ))
  rcmSeed : ∀ k : ℕ, k < 64 → r.advice 19 (772 + (k : ℤ)) = r.advice nib (16 + (k : ℤ))
  rcmTag0 : r.advice 19 836 = 11
  rcmTag1 : r.advice 19 837 = 0
  rcmNote : ∀ k : ℕ, k < 272 → r.advice 19 (838 + (k : ℤ)) = r.advice nib (80 + (k : ℤ))
  packed : ∀ i : ℕ, i < 17 → r.advice acc (499 + 17 * (i : ℤ))
    = ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t

end Orchard.Circuit.IronwoodRecovery
