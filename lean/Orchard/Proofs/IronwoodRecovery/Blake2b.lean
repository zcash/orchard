module

public import Orchard.Proofs.IronwoodRecovery.Nibbles

/-!
# The wiring of the BLAKE2b regions

A region that hashes with BLAKE2b holds the nibbles of its messages in one column, with
the constant nibbles that the tag byte of each call is made of, and packs the nibbles of
a 64-bit word into the word. The binary circuit binds the nibbles themselves. The
structures here say what each constant nibble of a tag is, and what each packed word
is. `Blake2b/Regions.lean`, which is generated, proves them of the shapes of the
transcription.

- `KeyHashWiring`: `ZIP 2005 ask and nk PRFs`, which hashes `sk` with `0x06`, with
  `0x07`, and with `0x08`.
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

/-- The wiring of a region `ZIP 2005 ask and nk PRFs`: the constant nibbles of the tag
bytes `0x06`, `0x07`, and `0x08`, whose second nibble is zero. -/
structure KeyHashWiring (r : Region Fp) : Prop where
  tag0 : r.advice 14 0 = 0
  ask : r.advice 14 6 = 6
  nk : r.advice 14 7 = 7
  rivkExt : r.advice 14 8 = 8

/-- The wiring of a region `ZIP 32 internal rivk`: the constant nibbles of the tag byte
`0x83`, and word `i` of the twelve that it encodes, which has its nibbles in column 23
from the offset `16 + 33 i`. -/
structure IntRivkWiring (r : Region Fp) : Prop where
  tag0 : r.advice 23 3 = 3
  tag1 : r.advice 23 8 = 8
  packed : ∀ i : ℕ, i < 12 → r.advice 27 (48 + 33 * (i : ℤ))
    = ∑ t ∈ Finset.range 16, r.advice 23 (16 + 33 * (i : ℤ) + (t : ℤ)) * 16 ^ t

/-- The wiring of a region `ZIP 2005 BLAKE2b`, whose nibbles are in the column `nib` and
whose packed words are in the column `acc`: the constant nibbles of the tag bytes `0x09`
and `0x0B`, whose second nibble is zero, and word `i` of the encoding of the note, which
has its nibbles from the offset `80 + 16 i`. The nibbles of `rseed` are from the offset
16. -/
structure NoteHashWiring (r : Region Fp) (nib acc : ℕ) : Prop where
  tag0 : r.advice nib 0 = 0
  psi : r.advice nib 9 = 9
  rcm : r.advice nib 11 = 11
  packed : ∀ i : ℕ, i < 17 → r.advice acc (368 + 17 * (i : ℤ))
    = ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t

end Orchard.Circuit.IronwoodRecovery
