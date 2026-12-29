module

public import Halo2.Gadgets.Blake2b.Message
public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Orchard.Circuit.IronwoodRecovery.Binary
public import Orchard.Proofs.IronwoodRecovery.Nibbles

/-!
# The cells that a BLAKE2b-512 call of the binary circuit binds

A segment `prf_expand_*` of the binary circuit binds four bits of its message to each
cell of its `preimage` and the 64 bits of each word of its hash to a cell of its
`digest`. What a proof of soundness and a proof of completeness share of that:

- `modulus_eq`: the modulus of the transcription is that of the cells;
- `initial_expandSeed`: the chaining value that the builder of the circuit folded is the
  initial one under the personalization of `PRF^expand`;
- `Blake2bCells`: the cells hold the nibbles of a message and the words of its hash, which
  the bindings give when the slots of the digest hold the words of the hash of the bits
  (`Blake2bCells.of_bindings`);
- `Blake2bCells.call`: that is `Blake2bCall` of the nibble cells and the digest cells that
  the cells are; and
- `bound_cells`: a tactic that proves which cells of the arithmetic circuit
  `Arithmetic.Circuit.binaryBound` passes to the binary circuit.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec

/-- Proves `∀ (k : ℕ) (hk : k < n), v[k] = f k`, where `v` is a vector of cells of
`Arithmetic.Circuit.binaryBound c` and `f k` computes to cell `k`, one case at a time. -/
macro "bound_cells" : tactic =>
  `(tactic| (
    intro k hk
    unfold Arithmetic.Circuit.binaryBound
    dsimp only
    try rw [Vector.getElem_append]
    try simp only [Vector.getElem_append]
    interval_cases k <;>
      (try simp only [Nat.reduceLT, Nat.reduceSub, Nat.reduceAdd, reduceDIte]) <;> rfl))

/-- The modulus of the binary transcription is the modulus of the cells. -/
theorem modulus_eq : Binary.modulus = p := by
  unfold Binary.modulus p
  norm_num

/-- The integer of the bits that are bound to a cell is the canonical integer of the
cell. -/
theorem val_of_binding {n : ℕ} {x : Fp} {b : BitVec n} (h : Binding Binary.modulus x b) :
    x.val = b.toNat := by
  rw [h.2, ZMod.val_natCast, Nat.mod_eq_of_lt (modulus_eq ▸ h.1)]

/-- The initial chaining value of BLAKE2b-512 under the personalization of
`PRF^expand`. -/
theorem initial_expandSeed :
    Blake2b.Words.initial expandSeed =
      #v[0x6a09e667f2bdc948#64, 0xbb67ae8584caa73b#64, 0x3c6ef372fe94f82b#64,
        0xa54ff53a5f1d36f1#64, 0x510e527fade682d1#64, 0x9b05688c2b3e6c1f#64,
        0x67c686c38820de31#64, 0x3f85a84a77104009#64] := by
  decide +kernel

/-- The cells of `preimage` hold the nibbles of a message, the low nibble of each byte
first, and the cells of `digest` the eight words of its BLAKE2b-512 hash under the
personalization of `PRF^expand`. -/
def Blake2bCells {n : ℕ} (preimage : Vector Fp n) (digest : Vector Fp 8) : Prop :=
  ∃ nib : ℕ → ℕ, (∀ k (hk : k < n), nib k < 16 ∧ preimage[k] = ((nib k : ℕ) : Fp)) ∧
    ∃ w : ℕ → ℕ, (∀ i (hi : i < 8), digest[i] = ((w i : ℕ) : Fp) ∧ w i < 2 ^ 64) ∧
      Reduction.value 8 w = Blake2b.blake2b512 expandSeed (nibbleBits n nib)

/-- Cells that the bits of a message and of the slots of a digest are bound to, four
bits and one word to a cell, hold the message and its hash when the slots hold words that
are the hash of the bits. -/
theorem Blake2bCells.of_bindings {n : ℕ} {preimage : Vector Fp n} {digest : Vector Fp 8}
    {x : BitVec (n * 4)} {y : BitVec (8 * 64)} {d : Vector (BitVec 64) 8}
    (hp : BindSlices Binary.modulus preimage 4 x)
    (hd : BindSlices Binary.modulus digest 64 y) (hy : y = unwords d)
    (h : d = Blake2b.Words.state expandSeed (bitList x)) : Blake2bCells preimage digest := by
  subst hy
  refine ⟨chunk (bitList x), fun k hk => ⟨chunk_lt _ _, ?_⟩,
    fun i => (d[i]?.getD 0).toNat, fun i hi => ⟨?_, ?_⟩, ?_⟩
  · rw [hp.getElem_eq k hk, chunk, lebs2ip_bitList]
  · rw [hd.getElem_eq i hi, ← getElem_words _ _ hi, words_unwords]
    simp [hi]
  · exact (d[i]?.getD 0).isLt
  · rw [nibbleBits_chunk n ((length_bitList x).trans (Nat.mul_comm n 4)),
      Blake2b.Words.blake2b512_eq_value, h]

/-- Cells that hold a message and its hash, and that are the nibble cells and the digest
cells of a call, are that call. -/
theorem Blake2bCells.call {n : ℕ} {preimage : Vector Fp n} {digest : Vector Fp 8}
    {x d : ℕ → Fp} (h : Blake2bCells preimage digest)
    (hp : ∀ (k : ℕ) (hk : k < n), preimage[k] = x k)
    (hd : ∀ (i : ℕ) (hi : i < 8), digest[i] = d i) :
    Blake2bCall x d n := by
  obtain ⟨nib, hn, w, hw, e⟩ := h
  exact ⟨nib, fun k hk => ⟨(hn k hk).1, (hp k hk).symm.trans (hn k hk).2⟩, w,
    fun i hi => ⟨(hd i hi).symm.trans (hw i hi).1, (hw i hi).2⟩, e⟩

end Orchard.Circuit.IronwoodRecovery
