module

public import Halo2.Proofs.Binary.Arx
public import Halo2.Gadgets.Blake2b.Message
public import Halo2.Gadgets.Blake3.Message
public import Orchard.Proofs.IronwoodRecovery.Binary.Calls
public import Orchard.Proofs.IronwoodRecovery.BinaryInputs
public import Orchard.Proofs.IronwoodRecovery.RehashKeys

/-!
# The rehashed tree over the words of the binary circuit

The segments `membership_old_1` and `membership_old_2` of the binary circuit hold each
hash of a path of the rehashed tree as eight words, and compute each with one BLAKE3
compression of sixteen words under a constant key. What a proof of soundness and a proof
of completeness share of that:

- `rehash_node` and `rehash_leaf`: the compression of the words of two hashes under the
  key of a level is the hash of the node, and the compression of the words of `cm_x` and
  `ρ` under the key of a leaf is the hash of the leaf (`rehash_leaf_of_bindings`, from the
  bindings of the two);
- `ordered_children`: the two children of a level, from the words that the segment
  `order the children` holds, and `Binary.Segment.«order the children».ordered`: the
  children that the segment gives, from what its slots hold;
- `rehash_level`: the hash that a level gives, from its key, its children, and its
  compression;
- `rehashedRoot_of_levels`: the root of a path, level by level; and
- `isRehash_root`: the root cells of an input hold the root of its path.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec

/-- The integer of the hash that eight words hold. -/
theorem rehash_val (w : Vector (BitVec 32) 8) : (rehash w).val = (unwords w).toNat := rfl

/-- The words of the hash that eight words hold are those words. -/
theorem words_rehash (w : Vector (BitVec 32) 8) :
    words (n := 8) (w := 32) (BitVec.ofNat 256 (rehash w).val) = w := by
  have e : BitVec.ofNat 256 (rehash w).val = unwords w := by
    apply BitVec.eq_of_toNat_eq
    rw [BitVec.toNat_ofNat]
    exact Nat.mod_eq_of_lt (unwords w).isLt
  rw [e, words_unwords]

/-- Sixteen words, as the eight of one vector and the eight of another. -/
theorem vector16_append {α : Type} (l r : Vector α 8) :
    #v[l.get 0, l.get 1, l.get 2, l.get 3, l.get 4, l.get 5, l.get 6, l.get 7,
      r.get 0, r.get 1, r.get 2, r.get 3, r.get 4, r.get 5, r.get 6, r.get 7] = l ++ r := by
  ext i hi
  rw [Vector.getElem_append]
  interval_cases i <;> rfl

/-- The compression of the words of two hashes under the key of a level is the hash of
their node at that level. -/
theorem rehash_node (level : Fin 32) (l r : Vector (BitVec 32) 8) :
    rehash (Blake3.Words.deriveKeyBlock rehashNodeKey[level] (l ++ r)) =
      rehashNode level.val (rehash l) (rehash r) := by
  apply Fin.ext
  rw [rehashNode_val, i2lebsp_eq_bitList, i2lebsp_eq_bitList,
    Blake3.Words.block_append_bitList, Blake3.Words.value_map_toNat, words_rehash,
    words_rehash]
  rfl

/-- A run of the bits of the 32 bytes of an integer of 255 bits. -/
theorem extractLsb'_ofNat_toNat (c : BitVec 255) (k len : ℕ) :
    (BitVec.ofNat 256 c.toNat).extractLsb' k len = c.extractLsb' k len := by
  apply BitVec.eq_of_getLsbD_eq
  intro i hi
  rw [BitVec.getLsbD_extractLsb', BitVec.getLsbD_extractLsb', BitVec.getLsbD_ofNat,
    BitVec.testBit_toNat]
  by_cases h : k + i < 256
  · rw [decide_eq_true h, Bool.true_and]
  · rw [decide_eq_false h, Bool.false_and, BitVec.getLsbD_of_ge c (k + i) (by omega)]

/-- The words of the 32 bytes of an integer of 255 bits. -/
theorem words_ofNat_toNat (c : BitVec 255) :
    words (n := 8) (w := 32) (BitVec.ofNat 256 c.toNat) =
      #v[c.extractLsb' 0 32, c.extractLsb' 32 32, c.extractLsb' 64 32, c.extractLsb' 96 32,
        c.extractLsb' 128 32, c.extractLsb' 160 32, c.extractLsb' 192 32,
        (c.extractLsb' 224 31) +++ 0#1] := by
  ext j hj : 1
  rw [getElem_words _ _ hj, extractLsb'_ofNat_toNat]
  interval_cases j
  case «7» => exact BitVec.extractLsb'_eq_join_zero c 224 31 1 (by decide)
  all_goals rfl

/-- The compression of the words of `cm_x` and `ρ` under the key of a leaf is the hash
of the leaf, when the cells of the two are bound to their 255 bits. -/
theorem rehash_leaf_of_bindings {cmx rho : Fp} {c r : BitVec 255} {t t' : BitVec 1}
    {h : Vector (BitVec 32) 8} {key : Vector (BitVec 32) 8} (hk : rehashLeafKey = key)
    (hc : Binding Binary.modulus cmx c) (hr : Binding Binary.modulus rho r) (ht : t = 0#1)
    (ht' : t' = 0#1)
    (hh : h = Blake3.Words.deriveKeyBlock key
      #v[c.extractLsb' 0 32, c.extractLsb' 32 32, c.extractLsb' 64 32, c.extractLsb' 96 32,
        c.extractLsb' 128 32, c.extractLsb' 160 32, c.extractLsb' 192 32,
        (c.extractLsb' 224 31) +++ t,
        r.extractLsb' 0 32, r.extractLsb' 32 32, r.extractLsb' 64 32, r.extractLsb' 96 32,
        r.extractLsb' 128 32, r.extractLsb' 160 32, r.extractLsb' 192 32,
        (r.extractLsb' 224 31) +++ t']) :
    rehash h = rehashLeaf cmx rho := by
  subst hk ht ht' hh
  apply Fin.ext
  rw [rehashLeaf_val, i2lebsp_eq_bitList, i2lebsp_eq_bitList,
    Blake3.Words.block_append_bitList, Blake3.Words.value_map_toNat, val_of_binding hc,
    val_of_binding hr, words_ofNat_toNat, words_ofNat_toNat]
  rfl

/-- The two children of a level in order, from the words that swap them: the node is the
left child exactly when the bit of the position is zero. -/
theorem ordered_children {node sibling : Vector (BitVec 32) 8} {bit : Bool} {x : BitVec 256}
    {x0 x1 x2 x3 x4 x5 x6 x7 : BitVec 32}
    (h : x = (unwords node ^^^ unwords sibling) &&& BitVec.fill 256 bit)
    (h0 : x0 = x.extractLsb' 0 32) (h1 : x1 = x.extractLsb' 32 32)
    (h2 : x2 = x.extractLsb' 64 32) (h3 : x3 = x.extractLsb' 96 32)
    (h4 : x4 = x.extractLsb' 128 32) (h5 : x5 = x.extractLsb' 160 32)
    (h6 : x6 = x.extractLsb' 192 32) (h7 : x7 = x.extractLsb' 224 32) :
    #v[node.get 0 ^^^ x0, node.get 1 ^^^ x1, node.get 2 ^^^ x2, node.get 3 ^^^ x3,
        node.get 4 ^^^ x4, node.get 5 ^^^ x5, node.get 6 ^^^ x6, node.get 7 ^^^ x7] =
      (if bit then sibling else node) ∧
    #v[sibling.get 0 ^^^ x0, sibling.get 1 ^^^ x1, sibling.get 2 ^^^ x2,
        sibling.get 3 ^^^ x3, sibling.get 4 ^^^ x4, sibling.get 5 ^^^ x5,
        sibling.get 6 ^^^ x6, sibling.get 7 ^^^ x7] =
      (if bit then node else sibling) := by
  have e : ∀ j (hj : j < 8), x.extractLsb' (32 * j) 32 =
      if bit then node[j] ^^^ sibling[j] else 0#32 := by
    intro j hj
    have hn := getElem_words (unwords node) j hj
    have hs := getElem_words (unwords sibling) j hj
    rw [words_unwords] at hn hs
    rw [h]
    apply BitVec.eq_of_getLsbD_eq
    intro i hi
    have h256 : 32 * j + i < 256 := by omega
    rw [BitVec.getLsbD_extractLsb', BitVec.getLsbD_and, BitVec.getLsbD_fill,
      BitVec.getLsbD_xor, decide_eq_true hi, decide_eq_true h256, Bool.true_and, Bool.and_true]
    cases bit
    · rw [Bool.and_false]
      exact (BitVec.getLsbD_zero).symm
    · simp only [↓reduceIte]
      rw [Bool.and_true, hn, hs, BitVec.getLsbD_xor, BitVec.getLsbD_extractLsb',
        BitVec.getLsbD_extractLsb', decide_eq_true hi, Bool.true_and, Bool.true_and]
  have xl : ∀ a b : BitVec 32, a ^^^ (a ^^^ b) = b := fun a b => by
    rw [← BitVec.xor_assoc, BitVec.xor_self, BitVec.zero_xor]
  have xr : ∀ a b : BitVec 32, b ^^^ (a ^^^ b) = a := fun a b => by
    rw [BitVec.xor_comm a b, xl]
  subst h0 h1 h2 h3 h4 h5 h6 h7
  have e0 := e 0 (by decide)
  have e1 := e 1 (by decide)
  have e2 := e 2 (by decide)
  have e3 := e 3 (by decide)
  have e4 := e 4 (by decide)
  have e5 := e 5 (by decide)
  have e6 := e 6 (by decide)
  have e7 := e 7 (by decide)
  simp only [Nat.reduceMul] at e0 e1 e2 e3 e4 e5 e6 e7
  rw [e0, e1, e2, e3, e4, e5, e6, e7]
  cases bit
  · constructor <;> ext i hi : 1 <;> interval_cases i <;> simp [vector_get]
  · constructor <;> ext i hi : 1 <;> interval_cases i <;> simp [vector_get, xl, xr]

/-- The hash that a level gives: the hash of the node of its two children at that level,
the node on the left exactly when the bit of the position is zero. -/
theorem rehash_level {level : Fin 32} {key node sibling left right parent : Vector (BitVec 32) 8}
    {bit : Bool} {m : Vector (BitVec 32) 16} (hk : rehashNodeKey[level] = key)
    (ho : left = (if bit then sibling else node) ∧ right = (if bit then node else sibling))
    (hm : m = #v[left.get 0, left.get 1, left.get 2, left.get 3, left.get 4, left.get 5,
      left.get 6, left.get 7, right.get 0, right.get 1, right.get 2, right.get 3, right.get 4,
      right.get 5, right.get 6, right.get 7])
    (hp : parent = Blake3.Words.deriveKeyBlock key m) :
    rehash parent =
      if bit then rehashNode level.val (rehash sibling) (rehash node)
      else rehashNode level.val (rehash node) (rehash sibling) := by
  obtain ⟨hl, hr⟩ := ho
  subst hk hp hm hl hr
  rw [vector16_append]
  cases bit <;> exact rehash_node _ _ _

/-- The root of a path, from the hash at each level: each is the hash of the node of the
one below it and of the sibling at its level, in the order of the bit of the position. -/
theorem rehashedRoot_of_levels {params : JoinSplitParams}
    (hn : params.rehashNode = rehashNode) {path : Vector MerkleRehash 32} {pos : ℕ}
    {node : Vector MerkleRehash 33}
    (h : ∀ (i : ℕ) (hi : i < 32), node[i + 1] =
      if pos.testBit i then rehashNode i path[i] node[i] else rehashNode i node[i] path[i]) :
    rehashedRoot params path pos node[0] = node[32] := by
  have step : ∀ (n : ℕ) (hn' : n ≤ 32), ((List.finRange 32).take n).foldl
      (fun acc (i : Fin 32) =>
        if pos.testBit i.val then params.rehashNode i.val path[i] acc
        else params.rehashNode i.val acc path[i]) node[0] = node[n] := by
    intro n
    induction n with
    | zero => intro _; rfl
    | succ n ih =>
      intro hn'
      have hlen : n < (List.finRange 32).length := by rw [List.length_finRange]; omega
      rw [List.take_succ_eq_append_getElem hlen, List.foldl_append, ih (by omega),
        List.getElem_finRange, List.foldl_cons, List.foldl_nil, hn]
      exact (h n (by omega)).symm
  have full := step 32 (le_refl 32)
  rw [List.take_of_length_le (by rw [List.length_finRange])] at full
  exact full

/-- The root cells of an input hold the root of its path: the hash of the leaf, the hash
that each level gives, and the bits that are bound to the two cells, which are the words
of the last hash. -/
theorem isRehash_root {params : JoinSplitParams} (hl : params.rehashLeaf = rehashLeaf)
    (hn : params.rehashNode = rehashNode) {cmx rho : Fp} {cells : Vector Fp 2}
    {path : Vector MerkleRehash 32} {node : Vector (Vector (BitVec 32) 8) 33}
    {bit : Vector (BitVec 1) 32} {x : BitVec (2 * 128)}
    (hleaf : rehash node[0] = rehashLeaf cmx rho)
    (hlevel : ∀ (i : ℕ) (hi : i < 32), rehash node[i + 1] =
      if bit[i].getLsbD 0 then rehashNode i path[i] (rehash node[i])
      else rehashNode i (rehash node[i]) path[i])
    (hroot : BindSlices Binary.modulus cells 128 x)
    (hx : x = unwords (n := 8) (w := 32) node[32]) :
    IsRehash (cells[0], cells[1])
      (rehashedRoot params path (unwords bit).toFin (params.rehashLeaf cmx rho)) := by
  subst hx
  have hbit : ∀ (i : ℕ) (hi : i < 32), (unwords bit).toFin.val.testBit i = bit[i].getLsbD 0 := by
    intro i hi
    show (unwords bit).toNat.testBit i = _
    rw [BitVec.testBit_toNat, getLsbD_unwords]
    simp [hi, Nat.mod_one]
  have hroot' := rehashedRoot_of_levels (params := params) hn (path := path)
    (pos := (unwords bit).toFin.val) (node := node.map rehash) (by
      intro i hi
      simp only [Vector.getElem_map]
      rw [hbit i hi]
      exact hlevel i hi)
  simp only [Vector.getElem_map] at hroot'
  rw [hl, ← hleaf, hroot']
  have h0 := hroot.getElem_eq 0 (by decide)
  have h1 := hroot.getElem_eq 1 (by decide)
  have lt : (unwords node[32]).toNat < 2 ^ 256 := (unwords node[32]).isLt
  have e0 : (unwords node[32]).toNat >>> (128 * 0) % 2 ^ 128 =
      (unwords node[32]).toNat % 2 ^ 128 := by
    rw [Nat.mul_zero, Nat.shiftRight_zero]
  have e1 : (unwords node[32]).toNat >>> (128 * 1) % 2 ^ 128 =
      (unwords node[32]).toNat / 2 ^ 128 := by
    rw [Nat.shiftRight_eq_div_pow]
    omega
  rw [BitVec.extractLsb'_toNat, e0] at h0
  rw [BitVec.extractLsb'_toNat, e1] at h1
  unfold IsRehash
  rw [h0, h1, rehash_val]

/-- `order the children` orders, where its slots hold the words that swap the two: the
node is the left child exactly when the bit of the position is zero. -/
theorem Binary.Segment.«order the children».ordered {F : Type}
    (s : Binary.Segment.«order the children» F)
    (h : (s.slots 0 : BitVec 256) =
      ((unwords s.«node» ^^^ unwords s.«sibling») &&&
        BitVec.fill 256 (s.«position bit».getLsbD 0))) :
    s.«left» = (if s.«position bit».getLsbD 0 then s.«sibling» else s.«node») ∧
      s.«right» = (if s.«position bit».getLsbD 0 then s.«node» else s.«sibling») :=
  ordered_children h (s.extractLsb'_slots 0 256 0 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 32 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 64 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 96 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 128 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 160 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 192 32 (by decide)).symm
    (s.extractLsb'_slots 0 256 224 32 (by decide)).symm

end Orchard.Circuit.IronwoodRecovery
