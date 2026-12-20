module

public import Halo2.Gadgets.Utilities.Reduction.Assignment
public import Orchard.Proofs.IronwoodRecovery.Binary.Tree

/-!
# The inputs of the binary circuit of an honest prover

The bits that satisfy the binary circuit, from the cells of an assignment of the
arithmetic circuit of which `Blake2bBindings` and `Membership` hold:

- `Blake2bCall.bindings`: the bits of the nibbles of a BLAKE2b-512 call, to which the
  cells of its message are bound, and the cells of its digest to the words of the hash of
  those bits;
- `fieldBits`: the 255 bits of a cell, to which the cell is bound (`binding_fieldBits`);
- `leafBlock`, `leafNode`, `children`, and `pathNode`: the words that the leaf and each
  level of a path compress, and the words of the hash at each level, which are the hashes
  of the rehashed tree (`rehash_leafNode`, `rehash_pathNode_succ`);
- `positionBit` and `siblingBits`: the bit of a position and the bits of a sibling that
  a level takes, which read back as the position and the path (`position_positionBit`,
  `path_siblingBits`);
- `root_binding`: the root cells of an input, which hold the root of its path, are bound
  to the words at the last level; and
- `vector32_congr`: the 32 words that the levels of a path take are equal when each is.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities Orchard.Spec

/-! ## The BLAKE2b-512 calls -/

/-- The bits of `n` nibbles, the low bit of each first, as one word. -/
def nibbleWord (n : ℕ) (nib : ℕ → ℕ) : BitVec (n * 4) :=
  BitVec.ofNat (n * 4) (lebs2ip (nibbleBits n nib))

/-- The bit sequence of the word of nibbles is the byte sequence of the nibbles. -/
theorem bitList_nibbleWord (n : ℕ) (nib : ℕ → ℕ) :
    bitList (nibbleWord n nib) = nibbleBits n nib :=
  bitList_ofNat_lebs2ip _ ((nibbleBits_length n nib).trans (Nat.mul_comm 4 n))

/-- The powers of two that bound the runs of bits that the circuit binds are below the
modulus of the cells. -/
theorem two_pow_le_modulus {n : ℕ} (h : n ≤ 128) : 2 ^ n ≤ Binary.modulus :=
  le_trans (Nat.pow_le_pow_right (by decide) h) (by unfold Binary.modulus; norm_num)

/-- A BLAKE2b-512 call gives the bits that satisfy the bindings of its segment of the
binary circuit: the cells of the message are bound to the bits of the nibbles, and the
cells of the digest to the words of the hash of those bits. -/
theorem Blake2bCall.bindings {x d : ℕ → Fp} {n : ℕ} (h : Blake2bCall x d n)
    {preimage : Vector Fp n} {digest : Vector Fp 8}
    (hp : ∀ (k : ℕ) (hk : k < n), preimage[k] = x k)
    (hd : ∀ (i : ℕ) (hi : i < 8), digest[i] = d i) :
    ∃ x : BitVec (n * 4), BindSlices Binary.modulus preimage 4 x ∧
      BindSlices Binary.modulus digest 64
        (unwords (Blake2b.Words.state expandSeed (bitList x))) := by
  obtain ⟨nib, hn, w, hw, e⟩ := h
  refine ⟨nibbleWord n nib, BindSlices.of_getElem (two_pow_le_modulus (by decide)) ?_,
    BindSlices.of_getElem (two_pow_le_modulus (by decide)) ?_⟩
  · intro k hk
    rw [hp k hk, (hn k hk).2, ← lebs2ip_bitList, bitList_nibbleWord]
    exact congrArg _ (chunk_nibbleBits (fun j hj => (hn j hj).1) hk).symm
  · intro i hi
    rw [hd i hi, extractLsb'_unwords _ i hi, bitList_nibbleWord]
    refine (hw i hi).1.trans ?_
    have limb := Reduction.eq_of_value_eq 8 (fun j hj => (hw j hj).2)
      (fun j _ => BitVec.isLt _) (e.trans (Blake2b.Words.blake2b512_eq_value _ _)) i hi
    rw [limb]
    simp [hi]

/-! ## The leaf -/

/-- The 255 bits of a cell. -/
def fieldBits (x : Fp) : BitVec 255 := BitVec.ofNat 255 x.val

/-- A cell is bound to its 255 bits. -/
theorem binding_fieldBits (x : Fp) : Binding Binary.modulus x (fieldBits x) := by
  have lt : x.val < p := ZMod.val_lt x
  have e : (fieldBits x).toNat = x.val := by
    rw [fieldBits, BitVec.toNat_ofNat]
    exact Nat.mod_eq_of_lt (lt_trans lt (by unfold p; norm_num))
  exact ⟨by rw [e, modulus_eq]; exact lt, by rw [e, ZMod.natCast_zmod_val]⟩

/-- The sixteen words that a leaf compresses: the 255 bits of `cm_x`, one more bit, the
255 bits of `ρ`, and one more bit. -/
def leafBlock (c r : BitVec 255) (t t' : BitVec 1) : Vector (BitVec 32) 16 :=
  #v[c.extractLsb' 0 32, c.extractLsb' 32 32, c.extractLsb' 64 32, c.extractLsb' 96 32,
    c.extractLsb' 128 32, c.extractLsb' 160 32, c.extractLsb' 192 32,
    (c.extractLsb' 224 31) +++ t,
    r.extractLsb' 0 32, r.extractLsb' 32 32, r.extractLsb' 64 32, r.extractLsb' 96 32,
    r.extractLsb' 128 32, r.extractLsb' 160 32, r.extractLsb' 192 32,
    (r.extractLsb' 224 31) +++ t']

/-- The words of the hash of a leaf, from the bits of its `cm_x` and its `ρ`. -/
def leafNode (c r : BitVec 255) : Vector (BitVec 32) 8 :=
  Blake3.Words.deriveKeyBlock rehashLeafKey (leafBlock c r 0#1 0#1)

/-- The words of the hash of a leaf, from the bits of two cells, hold the hash of the
leaf of the cells. -/
theorem rehash_leafNode (cmx rho : Fp) :
    rehash (leafNode (fieldBits cmx) (fieldBits rho)) = rehashLeaf cmx rho :=
  rehash_leaf_of_bindings rfl (binding_fieldBits cmx) (binding_fieldBits rho) rfl rfl rfl

/-! ## The levels -/

/-- The sixteen words that a level compresses: its two children, the node on the left
exactly when the bit of the position is zero. -/
def children (node sibling : Vector (BitVec 32) 8) (bit : Bool) : Vector (BitVec 32) 16 :=
  (if bit then sibling else node) ++ (if bit then node else sibling)

/-- The words of two children in order are the words that a level compresses. -/
theorem children_of_ordered {node sibling left right : Vector (BitVec 32) 8} {bit : Bool}
    (h : left = (if bit then sibling else node) ∧ right = (if bit then node else sibling)) :
    #v[left.get 0, left.get 1, left.get 2, left.get 3, left.get 4, left.get 5, left.get 6,
      left.get 7, right.get 0, right.get 1, right.get 2, right.get 3, right.get 4, right.get 5,
      right.get 6, right.get 7] = children node sibling bit := by
  obtain ⟨rfl, rfl⟩ := h
  exact vector16_append _ _

/-- The words of a compression under a key that is equal to another are those of the
compression under the other. -/
theorem deriveKeyBlock_of_key {key key' h : Vector (BitVec 32) 8} {m : Vector (BitVec 32) 16}
    (hk : key' = key) (hh : h = Blake3.Words.deriveKeyBlock key m) :
    h = Blake3.Words.deriveKeyBlock key' m := by
  rw [hk, hh]

/-- The words of the hash at each level of a path, from the leaf up: level `k + 1` is the
compression, under the key of level `k`, of the words at level `k` and of the sibling
there, in the order of the bit of the position. -/
def pathNode (c r : BitVec 255) (bit : ℕ → BitVec 1) (sibling : ℕ → BitVec 256) :
    ℕ → Vector (BitVec 32) 8
  | 0 => leafNode c r
  | k + 1 => Blake3.Words.deriveKeyBlock (rehashNodeKey[k]?.getD default)
      (children (pathNode c r bit sibling k) (words (n := 8) (w := 32) (sibling k))
        ((bit k).getLsbD 0))

/-- The words at the level above one of the levels of a path. -/
theorem pathNode_succ (c r : BitVec 255) (bit : ℕ → BitVec 1) (sibling : ℕ → BitVec 256)
    (k : ℕ) (hk : k < 32) :
    pathNode c r bit sibling (k + 1) = Blake3.Words.deriveKeyBlock rehashNodeKey[k]
      (children (pathNode c r bit sibling k) (words (n := 8) (w := 32) (sibling k))
        ((bit k).getLsbD 0)) := by
  simp [pathNode, hk]

/-- The words at the level above one of the levels of a path hold the hash of the node of
the hash below and of the sibling, in the order of the bit of the position. -/
theorem rehash_pathNode_succ (c r : BitVec 255) (bit : ℕ → BitVec 1) (sibling : ℕ → BitVec 256)
    (k : ℕ) (hk : k < 32) :
    rehash (pathNode c r bit sibling (k + 1)) =
      if (bit k).getLsbD 0 then
        rehashNode k (rehash (words (n := 8) (w := 32) (sibling k)))
          (rehash (pathNode c r bit sibling k))
      else
        rehashNode k (rehash (pathNode c r bit sibling k))
          (rehash (words (n := 8) (w := 32) (sibling k))) :=
  rehash_level (level := ⟨k, hk⟩) rfl ⟨rfl, rfl⟩ (vector16_append _ _).symm
    (pathNode_succ c r bit sibling k hk)

/-- The bit of a position that the level `k` takes. -/
def positionBit (pos k : ℕ) : BitVec 1 := BitVec.ofBool (pos.testBit k)

/-- The bits of the sibling of a path that the level `k` takes. -/
def siblingBits (path : Vector MerkleRehash 32) (k : ℕ) : BitVec 256 :=
  BitVec.ofNat 256 ((path.map Fin.val)[k]?.getD 0)

/-- The words of the bits of a sibling hold the sibling. -/
theorem rehash_words_siblingBits (path : Vector MerkleRehash 32) (k : ℕ) (hk : k < 32) :
    rehash (words (n := 8) (w := 32) (siblingBits path k)) = path[k] := by
  apply Fin.ext
  rw [rehash_val, unwords_words, siblingBits, BitVec.toNat_ofNat]
  simp only [Vector.getElem?_eq_getElem hk, Option.getD_some, Vector.getElem_map]
  exact Nat.mod_eq_of_lt path[k].isLt

/-- The siblings that the levels take, from the bits of the siblings of a path, are the
path. -/
theorem path_siblingBits (path : Vector MerkleRehash 32) :
    #v[rehash (words (siblingBits path 0)), rehash (words (siblingBits path 1)),
      rehash (words (siblingBits path 2)), rehash (words (siblingBits path 3)),
      rehash (words (siblingBits path 4)), rehash (words (siblingBits path 5)),
      rehash (words (siblingBits path 6)), rehash (words (siblingBits path 7)),
      rehash (words (siblingBits path 8)), rehash (words (siblingBits path 9)),
      rehash (words (siblingBits path 10)), rehash (words (siblingBits path 11)),
      rehash (words (siblingBits path 12)), rehash (words (siblingBits path 13)),
      rehash (words (siblingBits path 14)), rehash (words (siblingBits path 15)),
      rehash (words (siblingBits path 16)), rehash (words (siblingBits path 17)),
      rehash (words (siblingBits path 18)), rehash (words (siblingBits path 19)),
      rehash (words (siblingBits path 20)), rehash (words (siblingBits path 21)),
      rehash (words (siblingBits path 22)), rehash (words (siblingBits path 23)),
      rehash (words (siblingBits path 24)), rehash (words (siblingBits path 25)),
      rehash (words (siblingBits path 26)), rehash (words (siblingBits path 27)),
      rehash (words (siblingBits path 28)), rehash (words (siblingBits path 29)),
      rehash (words (siblingBits path 30)), rehash (words (siblingBits path 31))] = path := by
  ext i hi : 1
  interval_cases i <;> exact rehash_words_siblingBits path _ (by decide)

/-- The position that the levels take, from the bits of a position, is the position. -/
theorem position_positionBit (pos : Fin (2 ^ 32)) :
    (unwords #v[positionBit pos 0, positionBit pos 1, positionBit pos 2, positionBit pos 3,
      positionBit pos 4, positionBit pos 5, positionBit pos 6, positionBit pos 7,
      positionBit pos 8, positionBit pos 9, positionBit pos 10, positionBit pos 11,
      positionBit pos 12, positionBit pos 13, positionBit pos 14, positionBit pos 15,
      positionBit pos 16, positionBit pos 17, positionBit pos 18, positionBit pos 19,
      positionBit pos 20, positionBit pos 21, positionBit pos 22, positionBit pos 23,
      positionBit pos 24, positionBit pos 25, positionBit pos 26, positionBit pos 27,
      positionBit pos 28, positionBit pos 29, positionBit pos 30, positionBit pos 31]).toFin
      = pos := by
  apply Fin.ext
  apply Nat.eq_of_testBit_eq
  intro i
  show (unwords _).toNat.testBit i = pos.val.testBit i
  rw [BitVec.testBit_toNat, getLsbD_unwords]
  by_cases hi : i < 32
  · simp only [Nat.div_one, hi, ↓reduceDIte, Nat.mod_one]
    interval_cases i <;> simp [positionBit]
  · have big : pos.val < 2 ^ i :=
      lt_of_lt_of_le pos.isLt (Nat.pow_le_pow_right (by decide) (by omega))
    simp [hi, Nat.testBit_lt_two_pow big]

/-! ## The root -/

/-- The root cells of an input, which hold the root of a path from the leaf of two cells,
are bound to the words at the last level of the path, from the bits of the cells, of the
position, and of the siblings. -/
theorem root_binding {params : JoinSplitParams} (hl : params.rehashLeaf = rehashLeaf)
    (hn : params.rehashNode = rehashNode) {cmx rho : Fp} {root0 root1 : Fp} {root : Vector Fp 2}
    {path : Vector MerkleRehash 32} {pos : ℕ} (h0 : root[0] = root0) (h1 : root[1] = root1)
    (h : IsRehash (root0, root1) (rehashedRoot params path pos (params.rehashLeaf cmx rho))) :
    BindSlices Binary.modulus root 128
      (unwords (pathNode (fieldBits cmx) (fieldBits rho) (positionBit pos) (siblingBits path)
        32) : BitVec 256) := by
  generalize hnode : pathNode (fieldBits cmx) (fieldBits rho) (positionBit pos)
    (siblingBits path) = node
  have hroot : rehashedRoot params path pos (params.rehashLeaf cmx rho) = rehash (node 32) := by
    have levels := rehashedRoot_of_levels (params := params) hn (path := path) (pos := pos)
      (node := Vector.ofFn fun i : Fin 33 => rehash (node i.val)) (by
        intro i hi
        simp only [Vector.getElem_ofFn]
        rw [← hnode, rehash_pathNode_succ _ _ _ _ i hi, rehash_words_siblingBits path i hi]
        simp [positionBit])
    simp only [Vector.getElem_ofFn] at levels
    rw [hl, ← rehash_leafNode, ← levels, ← hnode]
    rfl
  rw [hroot] at h
  obtain ⟨e0, e1⟩ := Prod.mk.inj h
  have lt : (unwords (node 32)).toNat < 2 ^ 256 := (unwords (node 32)).isLt
  refine BindSlices.of_getElem (two_pow_le_modulus (by decide)) fun i hi => ?_
  rw [BitVec.extractLsb'_toNat]
  interval_cases i
  · rw [h0, e0, rehash_val, Nat.mul_zero, Nat.shiftRight_zero]
  · rw [h1, e1, rehash_val, Nat.shiftRight_eq_div_pow, Nat.mul_one,
      Nat.mod_eq_of_lt (by omega)]

/-- Vectors of 32 elements that are equal one by one are equal. -/
theorem vector32_congr {α : Type}
    {a0 a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 a15 a16 a17 a18 a19 a20 a21 a22 a23 a24 a25
    a26 a27 a28 a29 a30 a31
      b0 b1 b2 b3 b4 b5 b6 b7 b8 b9 b10 b11 b12 b13 b14 b15 b16 b17 b18 b19 b20 b21 b22 b23 b24 b25
      b26 b27 b28 b29 b30 b31 : α}
    (h0 : a0 = b0) (h1 : a1 = b1) (h2 : a2 = b2) (h3 : a3 = b3) (h4 : a4 = b4) (h5 : a5 = b5)
    (h6 : a6 = b6) (h7 : a7 = b7) (h8 : a8 = b8) (h9 : a9 = b9) (h10 : a10 = b10) (h11 : a11 = b11)
    (h12 : a12 = b12) (h13 : a13 = b13) (h14 : a14 = b14) (h15 : a15 = b15) (h16 : a16 = b16)
    (h17 : a17 = b17) (h18 : a18 = b18) (h19 : a19 = b19) (h20 : a20 = b20) (h21 : a21 = b21)
    (h22 : a22 = b22) (h23 : a23 = b23) (h24 : a24 = b24) (h25 : a25 = b25) (h26 : a26 = b26)
    (h27 : a27 = b27) (h28 : a28 = b28) (h29 : a29 = b29) (h30 : a30 = b30) (h31 : a31 = b31) :
    #v[a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19,
    a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30, a31] =
      #v[b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15, b16, b17, b18, b19,
      b20, b21, b22, b23, b24, b25, b26, b27, b28, b29, b30, b31] := by
  subst h0 h1 h2 h3 h4 h5 h6 h7 h8 h9 h10 h11 h12 h13 h14 h15 h16 h17 h18 h19 h20 h21 h22 h23 h24
    h25 h26 h27 h28 h29 h30 h31
  rfl

end Orchard.Circuit.IronwoodRecovery
