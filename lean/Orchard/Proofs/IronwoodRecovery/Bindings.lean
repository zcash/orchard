module

import Mathlib.Tactic.IntervalCases
public import Orchard.Proofs.IronwoodRecovery.Hashes
import Halo2.Proofs.Axioms

/-!
# What the binary circuit binds, of cells whose digests are the hashes

`Blake2bBindings` is what the binary circuit of the Hinoki proof constrains of the
cells of the BLAKE2b calls. `blake2bBindings` proves it of an assignment that satisfies
the circuit, whose digests are the hashes of the specification (`HashBindings`), and
whose nibble cells are nibbles: each cell of a call is then a nibble, a nibble cell or
a constant, and the message that the cells of the call hold is the one that the digest
is the hash of.

The message is the one that `hashBindings` reads, by the same lemmas:
`seedTag_message`, `NoteHashWiring.psi_message`, `NoteHashWiring.rcm_message`, and
`IntRivkWiring.call_message`. With `hashBindings`, `bindings_iff` is the equivalence of
the two relations, over such an assignment.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec

/-- Cells of a call that are nibbles, and digest cells that hold the hash of the message
that every reading of those cells has, are a call that the binary circuit binds. -/
theorem Blake2bCall.of_message {X D : ℕ → Fp} {n : ℕ} {M : List Bool}
    (cells : ∀ k : ℕ, k < n → Below 16 (X k))
    (msg : ∀ nibv : ℕ → ℕ,
      (∀ k < n, nibv k < 16 ∧ X k = ((nibv k : ℕ) : Fp)) → nibbleBits n nibv = M)
    (dig : ∃ d : ℕ → ℕ, Reduction.Limbs 8 D d ∧
      Reduction.value 8 d = Blake2b.blake2b512 expandSeed M) :
    Blake2bCall X D n := by
  have ex : ∀ k : ℕ, ∃ m : ℕ, k < n → m < 16 ∧ X k = ((m : ℕ) : Fp) := fun k => by
    by_cases hk : k < n
    · obtain ⟨m, hm, e⟩ := cells k hk
      exact ⟨m, fun _ => ⟨hm, e⟩⟩
    · exact ⟨0, fun h => absurd h hk⟩
  choose nibv hn using ex
  obtain ⟨d, hd, hv⟩ := dig
  exact ⟨nibv, hn, d, hd, by rw [hv, msg nibv hn]⟩

/-- The words that the cells of a digest are, of cells that hold a hash. -/
theorem digest_of_isBLAKE2bHash {cells : Vector Fp 8} {x : ℕ → Fp} {H : ℕ}
    (hx : ∀ i < 8, cellsOf cells i = x i) (h : IsBLAKE2bHash cells H) :
    ∃ d : ℕ → ℕ, Reduction.Limbs 8 x d ∧ Reduction.value 8 d = H := by
  obtain ⟨d, hd, hv⟩ := h
  exact ⟨d, fun i hi => by rw [← hx i hi]; exact hd i hi, hv⟩

/-- A call that hashes a seed and a tag byte, from the hash of the two. -/
theorem Blake2bCall.of_seedTag {X D : ℕ → Fp} {L : List Bool}
    (hL : L.length = 256)
    (seed : ∀ k : ℕ, k < 64 → X k = ((chunk L k : ℕ) : Fp))
    {a b : ℕ} (ha : a < 16) (hb : b < 16) (tag0 : X 64 = ((a : ℕ) : Fp))
    (tag1 : X 65 = ((b : ℕ) : Fp))
    (dig : ∃ d : ℕ → ℕ, Reduction.Limbs 8 D d ∧
      Reduction.value 8 d = prfExpand L (i2lebsp 4 a ++ i2lebsp 4 b)) :
    Blake2bCall X D 66 := by
  refine Blake2bCall.of_message (fun k hk => ?_)
    (fun nibv hn => seedTag_message hn hL seed ha hb tag0 tag1) dig
  rcases Nat.lt_or_ge k 64 with h | h
  · exact ⟨_, chunk_lt L k, seed k h⟩
  · obtain rfl | rfl : k = 64 ∨ k = 65 := by omega
    · exact ⟨a, ha, tag0⟩
    · exact ⟨b, hb, tag1⟩

/-- The two calls of the region of a note, from the hashes of its two digests. -/
theorem NoteHashWiring.calls {r dpsi drcm : Region Fp} {nib acc : ℕ}
    (wir : NoteHashWiring r nib acc)
    (range : ∀ k : ℕ, k < 272 → Below 16 (r.advice nib (80 + (k : ℤ))))
    {rseed : Vector Fp 64} {noterepr : Vector Fp 17} {psiHash rcmHash : Vector Fp 8}
    (hb : NoteHashBindings rseed noterepr psiHash rcmHash)
    (hseed : ∀ k : Fin 64, rseed[k] = r.advice nib (16 + (k.val : ℤ)))
    (hnote : ∀ i : ℕ, i < 17 → cellsOf noterepr i = r.advice acc (368 + 17 * (i : ℤ)))
    (hpsi : ∀ i : ℕ, i < 8 → cellsOf psiHash i = digestCells dpsi i)
    (hrcm : ∀ i : ℕ, i < 8 → cellsOf rcmHash i = digestCells drcm i)
    {bytes : Vector Bool 256} (hN : Nibbles bytes rseed) : NoteCalls r nib dpsi drcm := by
  have seed : ∀ k : ℕ, k < 64 →
      r.advice nib (16 + (k : ℤ)) = ((chunk bytes.toList k : ℕ) : Fp) := fun k hk => by
    rw [← hseed ⟨k, hk⟩]
    exact hN ⟨k, hk⟩
  have ex : ∀ k : ℕ, ∃ m : ℕ, k < 272 →
      m < 16 ∧ r.advice nib (80 + (k : ℤ)) = ((m : ℕ) : Fp) := fun k => by
    by_cases hk : k < 272
    · obtain ⟨m, hm, e⟩ := range k hk
      exact ⟨m, fun _ => ⟨hm, e⟩⟩
    · exact ⟨0, fun h => absurd h hk⟩
  choose g hg using ex
  obtain ⟨w, hwdef⟩ : ∃ w : ℕ → ℕ,
      w = fun i => ∑ t ∈ Finset.range 16, g (16 * i + t) * 16 ^ t := ⟨_, rfl⟩
  have hw : ∀ i < 17, w i < 2 ^ 64 := fun i hi => by
    rw [hwdef]
    exact lt_of_lt_of_eq (sum_nibbles_lt fun t ht => (hg (16 * i + t) (by omega)).1)
      (by norm_num)
  have word : ∀ i : ℕ, i < 17 →
      ∑ t ∈ Finset.range 16, r.advice nib (80 + 16 * (i : ℤ) + (t : ℤ)) * 16 ^ t
        = ((w i : ℕ) : Fp) := fun i hi => by
    rw [hwdef]
    push_cast
    refine Finset.sum_congr rfl fun t ht => ?_
    have ht' := Finset.mem_range.1 ht
    rw [← (hg (16 * i + t) (by omega)).2,
      show (80 : ℤ) + ((16 * i + t : ℕ) : ℤ) = 80 + 16 * (i : ℤ) + (t : ℤ) by push_cast; ring]
  have limbs : Reduction.Limbs 17 (cellsOf noterepr) w := fun i hi =>
    ⟨by rw [hnote i hi, wir.packed i hi, word i hi], hw i hi⟩
  constructor
  · refine Blake2bCall.of_message (fun k hk => ?_)
      (fun nibv hn => wir.psi_message hn (by simp) seed hw word)
      (digest_of_isBLAKE2bHash hpsi (hb.psi bytes w hN limbs))
    rcases Nat.lt_or_ge k 64 with h | h
    · exact ⟨_, chunk_lt _ k, (psiCells_seedTag (by omega)).trans
        ((seedTagCells_seed h).trans (seed k h))⟩
    rcases Nat.lt_or_ge k 66 with h2 | h2
    · obtain rfl | rfl : k = 64 ∨ k = 65 := by omega
      · exact ⟨9, by norm_num, by
          rw [psiCells_seedTag (by norm_num), seedTagCells_tag0]
          simpa using wir.psi⟩
      · exact ⟨0, by norm_num, by
          rw [psiCells_seedTag (by norm_num), seedTagCells_tag1]
          simpa using wir.tag0⟩
    obtain ⟨j, rfl⟩ : ∃ j, k = 66 + j := ⟨k - 66, by omega⟩
    obtain ⟨hm, e⟩ := hg (144 + j) (by omega)
    refine ⟨_, hm, ?_⟩
    rw [psiCells_rho, ← e,
      show (80 : ℤ) + ((144 + j : ℕ) : ℤ) = 224 + (j : ℤ) by push_cast; ring]
  · refine Blake2bCall.of_message (fun k hk => ?_)
      (fun nibv hn => wir.rcm_message hn (by simp) seed hw word)
      (digest_of_isBLAKE2bHash hrcm (hb.rcm bytes w hN limbs))
    rcases Nat.lt_or_ge k 64 with h | h
    · exact ⟨_, chunk_lt _ k, (rcmCells_seedTag (by omega)).trans
        ((seedTagCells_seed h).trans (seed k h))⟩
    rcases Nat.lt_or_ge k 66 with h2 | h2
    · obtain rfl | rfl : k = 64 ∨ k = 65 := by omega
      · exact ⟨11, by norm_num, by
          rw [rcmCells_seedTag (by norm_num), seedTagCells_tag0]
          simpa using wir.rcm⟩
      · exact ⟨0, by norm_num, by
          rw [rcmCells_seedTag (by norm_num), seedTagCells_tag1]
          simpa using wir.tag0⟩
    obtain ⟨j, rfl⟩ : ∃ j, k = 66 + j := ⟨k - 66, by omega⟩
    obtain ⟨hm, e⟩ := hg j (by omega)
    refine ⟨_, hm, ?_⟩
    rw [rcmCells_note, ← e]

/-- The call of a region `ZIP 32 internal rivk`, from the hash of its digest. -/
theorem IntRivkWiring.call {r : Region Fp} {D : ℕ → Fp} (wir : IntRivkWiring r)
    (range : ∀ i : ℕ, i < 12 → ∀ t : ℕ, t < 16 →
      Below 16 (r.advice 23 (16 + 33 * (i : ℤ) + (t : ℤ))))
    {xr xa xn : ℕ → Fp}
    (hxr : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * (i : ℤ)) = xr i)
    (hxa : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * ((4 + i : ℕ) : ℤ)) = xa i)
    (hxn : ∀ i : ℕ, i < 4 → r.advice 27 (48 + 33 * ((8 + i : ℕ) : ℤ)) = xn i)
    (dig : ∀ wr wa wn : ℕ → ℕ, Reduction.Limbs 4 xr wr → Reduction.Limbs 4 xa wa →
      Reduction.Limbs 4 xn wn →
        ∃ d : ℕ → ℕ, Reduction.Limbs 8 D d ∧
          Reduction.value 8 d
            = prfExpand (wordsBits 4 wr) (byte 0x83 ++ wordsBits 4 wa ++ wordsBits 4 wn)) :
    Blake2bCall (intRivkCells r) D 194 := by
  have ex : ∀ i t : ℕ, ∃ m : ℕ, i < 12 → t < 16 →
      m < 16 ∧ r.advice 23 (16 + 33 * (i : ℤ) + (t : ℤ)) = ((m : ℕ) : Fp) := fun i t => by
    by_cases hi : i < 12
    · by_cases ht : t < 16
      · obtain ⟨m, hm, e⟩ := range i hi t ht
        exact ⟨m, fun _ _ => ⟨hm, e⟩⟩
      · exact ⟨0, fun _ h => absurd h ht⟩
    · exact ⟨0, fun h => absurd h hi⟩
  choose g hg using ex
  obtain ⟨w, hwdef⟩ : ∃ w : ℕ → ℕ,
      w = fun i => ∑ t ∈ Finset.range 16, g i t * 16 ^ t := ⟨_, rfl⟩
  have hw : ∀ i < 12, w i < 2 ^ 64 := fun i hi => by
    rw [hwdef]
    exact lt_of_lt_of_eq (sum_nibbles_lt fun t ht => (hg i t hi ht).1) (by norm_num)
  have word : ∀ i : ℕ, i < 12 → r.advice 27 (48 + 33 * (i : ℤ)) = ((w i : ℕ) : Fp) :=
    fun i hi => by
      rw [wir.packed i hi, hwdef]
      push_cast
      exact Finset.sum_congr rfl fun t ht => by rw [(hg i t hi (Finset.mem_range.1 ht)).2]
  have hr : Reduction.Limbs 4 xr w := fun i hi =>
    ⟨by rw [← hxr i hi, word i (by omega)], hw i (by omega)⟩
  have ha : Reduction.Limbs 4 xa fun i => w (4 + i) := fun i hi =>
    ⟨by rw [← hxa i hi, word (4 + i) (by omega)], hw (4 + i) (by omega)⟩
  have hnk : Reduction.Limbs 4 xn fun i => w (8 + i) := fun i hi =>
    ⟨by rw [← hxn i hi, word (8 + i) (by omega)], hw (8 + i) (by omega)⟩
  refine Blake2bCall.of_message (fun k hk => ?_)
    (fun nibv hn => wir.call_message hn hxr hxa hxn hr ha hnk) (dig _ _ _ hr ha hnk)
  rcases Nat.lt_or_ge k 64 with h | h
  · obtain ⟨hm, e⟩ := hg (k / 16) (k % 16) (by omega) (Nat.mod_lt _ (by norm_num))
    refine ⟨_, hm, ?_⟩
    rw [← e, ← intRivkCells_key (k / 16) (k % 16) (by omega) (Nat.mod_lt _ (by norm_num))]
    congr 1
    omega
  rcases Nat.lt_or_ge k 66 with h2 | h2
  · obtain rfl | rfl : k = 64 ∨ k = 65 := by omega
    · exact ⟨3, by norm_num, by rw [intRivkCells_tag0]; simpa using wir.tag0⟩
    · exact ⟨8, by norm_num, by rw [intRivkCells_tag1]; simpa using wir.tag1⟩
  obtain ⟨j, rfl⟩ : ∃ j, k = 66 + j := ⟨k - 66, by omega⟩
  obtain ⟨hm, e⟩ := hg (4 + j / 16) (j % 16) (by omega) (Nat.mod_lt _ (by norm_num))
  refine ⟨_, hm, ?_⟩
  rw [← e, show (16 : ℤ) + 33 * ((4 + j / 16 : ℕ) : ℤ) + ((j % 16 : ℕ) : ℤ)
      = 148 + 33 * ((j / 16 : ℕ) : ℤ) + ((j % 16 : ℕ) : ℤ) by push_cast; ring,
    ← intRivkCells_message (j / 16) (j % 16) (Nat.mod_lt _ (by norm_num))]
  congr 1
  omega

/-! ## The circuit -/

variable {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp}

set_option maxRecDepth 8000 in
/-- The binary circuit's relation on the BLAKE2b calls holds of an assignment that
satisfies the circuit, whose digests are the hashes of the messages that the statement
names, whose witnesses hold an auxiliary input, and whose cells of the nibbles of each
note and of the words that `H^rivk_int` hashes are nibbles. -/
theorem blake2bBindings (hc : Arithmetic.Circuit c instances)
    (hb : HashBindings (view c instances) (akWords c) (nkWords c))
    {aux : JoinSplitAuxiliaryInput} (dec : (view c instances).Decodes aux)
    (in0 : ∀ k : ℕ, k < 272 → Below 16
      (c.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».advice 14 (80 + (k : ℤ))))
    (in1 : ∀ k : ℕ, k < 272 → Below 16
      (c.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».advice 23 (80 + (k : ℤ))))
    (out0 : ∀ k : ℕ, k < 272 → Below 16
      (c.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».advice 31 (80 + (k : ℤ))))
    (out1 : ∀ k : ℕ, k < 272 → Below 16
      (c.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».advice 39 (80 + (k : ℤ))))
    (enc : ∀ i : ℕ, i < 12 → ∀ t : ℕ, t < 16 → Below 16
      (c.«shared keys».«internal rivk».«ZIP 32 internal rivk».advice 23
        (16 + 33 * (i : ℤ) + (t : ℤ)))) :
    Blake2bBindings c := by
  have hkeys := hc.«shared keys».«legacy key PRFs»
  have hs := hc.«shared keys»
  have wir := hkeys.«ZIP 2005 ask and nk PRFs».wiring
  have seed : ∀ k : ℕ, k < 64 →
      c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs».advice 14 (16 + (k : ℤ))
        = ((chunk aux.sk.toList k : ℕ) : Fp) := fun k hk => by
    have e : (view c instances).witness.«sk»[(⟨k, hk⟩ : Fin 64)]
        = c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs».advice 14
          (16 + (k : ℤ)) := by
      interval_cases k <;> rfl
    rw [← e]
    exact dec.sk ⟨k, hk⟩
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · refine Blake2bCall.of_seedTag (L := aux.sk.toList) (a := 6) (b := 0) (by simp)
      (fun k hk => (seedTagCells_seed hk).trans (seed k hk)) (by norm_num) (by norm_num)
      (by rw [seedTagCells_tag0]; simpa using wir.ask)
      (by rw [seedTagCells_tag1]; simpa using wir.tag0) ?_
    rw [tag_06]
    exact digest_of_isBLAKE2bHash (fun i hi => by interval_cases i <;> rfl) (hb.ask aux.sk dec.sk)
  · refine Blake2bCall.of_seedTag (L := aux.sk.toList) (a := 7) (b := 0) (by simp)
      (fun k hk => (seedTagCells_seed hk).trans (seed k hk)) (by norm_num) (by norm_num)
      (by rw [seedTagCells_tag0]; simpa using wir.nk)
      (by rw [seedTagCells_tag1]; simpa using wir.tag0) ?_
    rw [tag_07]
    exact digest_of_isBLAKE2bHash (fun i hi => by interval_cases i <;> rfl) (hb.nk aux.sk dec.sk)
  · refine Blake2bCall.of_seedTag (L := aux.sk.toList) (a := 8) (b := 0) (by simp)
      (fun k hk => (seedTagCells_seed hk).trans (seed k hk)) (by norm_num) (by norm_num)
      (by rw [seedTagCells_tag0]; simpa using wir.rivkExt)
      (by rw [seedTagCells_tag1]; simpa using wir.tag0) ?_
    rw [tag_08]
    exact digest_of_isBLAKE2bHash (fun i hi => by interval_cases i <;> rfl)
      (hb.rivkExt aux.sk dec.sk)
  · refine hs.«internal rivk».«ZIP 32 internal rivk».wiring.call enc
      (xr := quad (view c instances).intermediate.«rivk_ext») (xa := akWords c)
      (xn := nkWords c) ?_ ?_ ?_ fun wr wa wn hr ha hn =>
        digest_of_isBLAKE2bHash (fun i hi => by interval_cases i <;> rfl)
          (hb.rivkInt wr wa wn hr ha hn)
    · intro i hi
      interval_cases i
      exacts [hs.«internal rivk / ZIP 32 internal rivk / packed word #15»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #31»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #47»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #63»]
    · intro i hi
      interval_cases i
      exacts [hs.«internal rivk / ZIP 32 internal rivk / packed word #79»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #95»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #111»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #127»]
    · intro i hi
      interval_cases i
      exacts [hs.«internal rivk / ZIP 32 internal rivk / packed word #143»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #159»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #175»,
        hs.«internal rivk / ZIP 32 internal rivk / packed word #191»]
  · exact hc.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.calls in0 (hb.input 0)
      (fun k => by fin_cases k <;> rfl) (fun i hi => by interval_cases i <;> rfl)
      (fun i hi => by interval_cases i <;> rfl) (fun i hi => by interval_cases i <;> rfl)
      (dec.rseedOld 0)
  · exact hc.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.calls in1 (hb.input 1)
      (fun k => by fin_cases k <;> rfl) (fun i hi => by interval_cases i <;> rfl)
      (fun i hi => by interval_cases i <;> rfl) (fun i hi => by interval_cases i <;> rfl)
      (dec.rseedOld 1)
  · exact hc.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.calls out0
      (hb.output 0) (fun k => by fin_cases k <;> rfl)
      (fun i hi => by interval_cases i <;> rfl) (fun i hi => by interval_cases i <;> rfl)
      (fun i hi => by interval_cases i <;> rfl) (dec.rseedNew 0)
  · exact hc.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.calls out1
      (hb.output 1) (fun k => by fin_cases k <;> rfl)
      (fun i hi => by interval_cases i <;> rfl) (fun i hi => by interval_cases i <;> rfl)
      (fun i hi => by interval_cases i <;> rfl) (dec.rseedNew 1)

/-- The binary circuit's relation on the BLAKE2b calls holds of an assignment that
satisfies the circuit, whose witnesses hold an auxiliary input, and whose cells of the
nibbles of each note and of the words that `H^rivk_int` hashes are nibbles, exactly when
its digests are the hashes of the messages that the statement names. -/
theorem bindings_iff (hc : Arithmetic.Circuit c instances)
    {aux : JoinSplitAuxiliaryInput} (dec : (view c instances).Decodes aux)
    (in0 : ∀ k : ℕ, k < 272 → Below 16
      (c.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».advice 14 (80 + (k : ℤ))))
    (in1 : ∀ k : ℕ, k < 272 → Below 16
      (c.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».advice 23 (80 + (k : ℤ))))
    (out0 : ∀ k : ℕ, k < 272 → Below 16
      (c.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».advice 31 (80 + (k : ℤ))))
    (out1 : ∀ k : ℕ, k < 272 → Below 16
      (c.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».advice 39 (80 + (k : ℤ))))
    (enc : ∀ i : ℕ, i < 12 → ∀ t : ℕ, t < 16 → Below 16
      (c.«shared keys».«internal rivk».«ZIP 32 internal rivk».advice 23
        (16 + 33 * (i : ℤ) + (t : ℤ)))) :
    Blake2bBindings c ↔ HashBindings (view c instances) (akWords c) (nkWords c) :=
  ⟨hashBindings hc, fun hb => blake2bBindings hc hb dec in0 in1 out0 out1 enc⟩

/-! ## The axioms the theorem depends on -/

open Halo2.Proofs in
assert_axioms Orchard.Circuit.IronwoodRecovery.bindings_iff

end Orchard.Circuit.IronwoodRecovery
