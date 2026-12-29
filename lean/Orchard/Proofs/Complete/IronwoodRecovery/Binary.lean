module

public import Halo2.Proofs.Axioms
public import Orchard.Proofs.Complete.IronwoodRecovery.Binary.Calls
public import Orchard.Proofs.Complete.IronwoodRecovery.Binary.Hashes
public import Orchard.Proofs.IronwoodRecovery.Binary.Bound
public import Orchard.Proofs.IronwoodRecovery.BinaryInputs

/-!
# The binary circuit is satisfiable where its two relations hold

The completeness of the binary circuit: for every assignment of the arithmetic circuit
of which

- the digest words of each BLAKE2b-512 call are the hash of its nibbles
  (`Blake2bBindings`); and
- the root cells of each input are the root of a path, at a position, from the leaf of
  its two leaf cells (`Membership`),

some bits satisfy the binary circuit over the cells that it binds, and the circuit takes
that path and that position, with every parameter whose hashes of the rehashed tree are
the BLAKE3 hashes that the circuit computes. `binary_complete` has no hypothesis about
the arithmetic circuit other than the two relations.

The bits are those of an honest prover: the nibbles of each message, the bits of the two
leaf cells, the bits of each sibling and of the position, and everything that the circuit
computes from them (`Binary.Segment.«circuit».fill`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec

/-- Two elements that are those of a vector of two are the vector. -/
theorem vector2_of_getElem {α : Type} {a b : α} {v : Vector α 2} (h0 : a = v[0])
    (h1 : b = v[1]) : #v[a, b] = v := by
  subst h0 h1
  ext i hi : 1
  interval_cases i <;> rfl

/-- The root cells of an input that hold the root of a path, at a position, from the leaf
of two cells, give what satisfies its segment of the binary circuit: bits that the two
leaf cells are bound to, a bit and the bits of a sibling for each level, which read back
as the position and the path, and the words of the hash at each level, from the leaf up,
to the last of which the root cells are bound. -/
theorem exists_path_inputs {params : JoinSplitParams} (hl : params.rehashLeaf = rehashLeaf)
    (hn : params.rehashNode = rehashNode) {cmx rho : Fp} {root0 root1 : Fp} {root : Vector Fp 2}
    {path : Vector MerkleRehash 32} {pos : Fin (2 ^ 32)} (h0 : root[0] = root0)
    (h1 : root[1] = root1)
    (h : IsRehash (root0, root1)
      (rehashedRoot params path pos (params.rehashLeaf cmx rho))) :
    ∃ (c r : BitVec 255) (bit : ℕ → BitVec 1) (sibling : ℕ → BitVec 256)
      (node : ℕ → Vector (BitVec 32) 8),
      Binding Binary.modulus cmx c ∧ Binding Binary.modulus rho r ∧ node 0 = leafNode c r ∧
      (∀ (k : ℕ) (hk : k < 32), node (k + 1) = Blake3.Words.deriveKeyBlock rehashNodeKey[k]
        (children (node k) (words (n := 8) (w := 32) (sibling k)) ((bit k).getLsbD 0))) ∧
      BindSlices Binary.modulus root 128 (unwords (node 32) : BitVec 256) ∧
      #v[rehash (words (sibling 0)), rehash (words (sibling 1)), rehash (words (sibling 2)),
        rehash (words (sibling 3)), rehash (words (sibling 4)), rehash (words (sibling 5)),
        rehash (words (sibling 6)), rehash (words (sibling 7)), rehash (words (sibling 8)),
        rehash (words (sibling 9)), rehash (words (sibling 10)), rehash (words (sibling 11)),
        rehash (words (sibling 12)), rehash (words (sibling 13)), rehash (words (sibling 14)),
        rehash (words (sibling 15)), rehash (words (sibling 16)), rehash (words (sibling 17)),
        rehash (words (sibling 18)), rehash (words (sibling 19)), rehash (words (sibling 20)),
        rehash (words (sibling 21)), rehash (words (sibling 22)), rehash (words (sibling 23)),
        rehash (words (sibling 24)), rehash (words (sibling 25)), rehash (words (sibling 26)),
        rehash (words (sibling 27)), rehash (words (sibling 28)), rehash (words (sibling 29)),
        rehash (words (sibling 30)), rehash (words (sibling 31))] = path ∧
      (unwords #v[bit 0, bit 1, bit 2, bit 3, bit 4, bit 5, bit 6, bit 7, bit 8, bit 9,
        bit 10, bit 11, bit 12, bit 13, bit 14, bit 15, bit 16, bit 17, bit 18, bit 19, bit 20,
        bit 21, bit 22, bit 23, bit 24, bit 25, bit 26, bit 27, bit 28, bit 29, bit 30,
        bit 31]).toFin = pos :=
  ⟨fieldBits cmx, fieldBits rho, positionBit pos, siblingBits path,
    pathNode (fieldBits cmx) (fieldBits rho) (positionBit pos) (siblingBits path),
    binding_fieldBits cmx, binding_fieldBits rho, rfl, pathNode_succ _ _ _ _,
    root_binding hl hn h0 h1 h, path_siblingBits path, position_positionBit pos⟩

/-- **The binary circuit is satisfiable where its two relations hold.** For an assignment
of the arithmetic circuit in which every BLAKE2b-512 call is the hash of its nibbles and
the root cells of each input are the root of a path, at a position, from its leaf cells,
some bits satisfy the binary circuit, which takes those paths and those positions, with
the parameters whose hashes of the rehashed tree are the BLAKE3 hashes. -/
theorem binary_complete {params : JoinSplitParams} (hleaf : params.rehashLeaf = rehashLeaf)
    (hnode : params.rehashNode = rehashNode) {c : Arithmetic.Circuit.Cells Fp}
    {path : Vector (Vector MerkleRehash 32) 2} {pos : Vector (Fin (2 ^ 32)) 2}
    (hb : Blake2bBindings c) (hm : Membership params c path pos) :
    ∃ slot derived : ℕ → Bool,
      Binary.Circuit slot derived (Arithmetic.Circuit.binaryBound c)
        ∧ paths c slot derived = path ∧ positions c slot derived = pos := by
  obtain ⟨c1, r1, bit1, sibling1, node1, hc1, hr1, hz1, hn1, hroot1, hpath1, hpos1⟩ :=
    exists_path_inputs hleaf hnode
      (root := (Arithmetic.Circuit.binaryBound c).«membership_old_1».«root») rfl rfl hm.1
  obtain ⟨c2, r2, bit2, sibling2, node2, hc2, hr2, hz2, hn2, hroot2, hpath2, hpos2⟩ :=
    exists_path_inputs hleaf hnode
      (root := (Arithmetic.Circuit.binaryBound c).«membership_old_2».«root») rfl rfl hm.2
  obtain ⟨x0, p0, d0⟩ := hb.ask.bindings (Binary.«bound_prf_expand_ask_preimage» c)
    (Binary.«bound_prf_expand_ask_digest» c)
  obtain ⟨x1, p1, d1⟩ := hb.nk.bindings (Binary.«bound_prf_expand_nk_preimage» c)
    (Binary.«bound_prf_expand_nk_digest» c)
  obtain ⟨x2, p2, d2⟩ := hb.rivkExt.bindings (Binary.«bound_prf_expand_rivk_ext_preimage» c)
    (Binary.«bound_prf_expand_rivk_ext_digest» c)
  obtain ⟨x3, p3, d3⟩ := hb.rivkInt.bindings (Binary.«bound_prf_expand_rivk_int_preimage» c)
    (Binary.«bound_prf_expand_rivk_int_digest» c)
  obtain ⟨x4, p4, d4⟩ := hb.input1.psi.bindings
    (Binary.«bound_prf_expand_psi_old_1_preimage» c) (Binary.«bound_prf_expand_psi_old_1_digest» c)
  obtain ⟨x5, p5, d5⟩ := hb.input1.rcm.bindings
    (Binary.«bound_prf_expand_rcm_old_1_preimage» c) (Binary.«bound_prf_expand_rcm_old_1_digest» c)
  obtain ⟨x6, p6, d6⟩ := hb.output1.psi.bindings
    (Binary.«bound_prf_expand_psi_new_1_preimage» c) (Binary.«bound_prf_expand_psi_new_1_digest» c)
  obtain ⟨x7, p7, d7⟩ := hb.output1.rcm.bindings
    (Binary.«bound_prf_expand_rcm_new_1_preimage» c) (Binary.«bound_prf_expand_rcm_new_1_digest» c)
  obtain ⟨x8, p8, d8⟩ := hb.input2.psi.bindings
    (Binary.«bound_prf_expand_psi_old_2_preimage» c) (Binary.«bound_prf_expand_psi_old_2_digest» c)
  obtain ⟨x9, p9, d9⟩ := hb.input2.rcm.bindings
    (Binary.«bound_prf_expand_rcm_old_2_preimage» c) (Binary.«bound_prf_expand_rcm_old_2_digest» c)
  obtain ⟨x10, p10, d10⟩ := hb.output2.psi.bindings
    (Binary.«bound_prf_expand_psi_new_2_preimage» c) (Binary.«bound_prf_expand_psi_new_2_digest» c)
  obtain ⟨x11, p11, d11⟩ := hb.output2.rcm.bindings
    (Binary.«bound_prf_expand_rcm_new_2_preimage» c) (Binary.«bound_prf_expand_rcm_new_2_digest» c)
  obtain ⟨W, hW⟩ : ∃ W : Witness, W = Binary.Segment.«circuit».fill x0 x1 x2 x3 x4 x5
      c1 r1 bit1 sibling1 node1 x6 x7 x8 x9 c2 r2 bit2 sibling2 node2 x10 x11
      ⟨fun _ => false, fun _ => false⟩ := ⟨_, rfl⟩
  have hw : (binaryWitness c W.slot W.derived).toWitness = _ := hW
  obtain ⟨⟨_, e0⟩, ⟨_, e1⟩, ⟨_, e2⟩, ⟨_, e3⟩, ⟨_, e4⟩, ⟨_, e5⟩, ⟨_, m1⟩, ⟨_, e6⟩, ⟨_, e7⟩,
    ⟨_, e8⟩, ⟨_, e9⟩, ⟨_, m2⟩, ⟨_, e10⟩, ⟨_, e11⟩⟩ := Binary.Segment.«circuit».parts _ hw
  have t1 := Binary.Segment.«membership_old_1».taken _ m1
  have t2 := Binary.Segment.«membership_old_2».taken _ m2
  refine ⟨W.slot, W.derived, ?_, ?_, ?_⟩
  · show Binary.Segment.«circuit».Constraints (binaryWitness c W.slot W.derived)
    exact ⟨Binary.Segment.«prf_expand_ask».complete _ {} e0 p0 d0,
      Binary.Segment.«prf_expand_nk».complete _ {} e1 p1 d1,
      Binary.Segment.«prf_expand_rivk_ext».complete _ {} e2 p2 d2,
      Binary.Segment.«prf_expand_rivk_int».complete _ {} e3 p3 d3,
      Binary.Segment.«prf_expand_psi_old_1».complete _ {} e4 p4 d4,
      Binary.Segment.«prf_expand_rcm_old_1».complete _ {} e5 p5 d5,
      Binary.Segment.«membership_old_1».complete _ {} m1 hc1 hr1 hz1 hn1 hroot1,
      Binary.Segment.«prf_expand_psi_new_1».complete _ {} e6 p6 d6,
      Binary.Segment.«prf_expand_rcm_new_1».complete _ {} e7 p7 d7,
      Binary.Segment.«prf_expand_psi_old_2».complete _ {} e8 p8 d8,
      Binary.Segment.«prf_expand_rcm_old_2».complete _ {} e9 p9 d9,
      Binary.Segment.«membership_old_2».complete _ {} m2 hc2 hr2 hz2 hn2 hroot2,
      Binary.Segment.«prf_expand_psi_new_2».complete _ {} e10 p10 d10,
      Binary.Segment.«prf_expand_rcm_new_2».complete _ {} e11 p11 d11⟩
  · exact vector2_of_getElem (t1.1.trans hpath1) (t2.1.trans hpath2)
  · exact vector2_of_getElem (t1.2.trans hpos1) (t2.2.trans hpos2)

end Orchard.Circuit.IronwoodRecovery

assert_axioms Orchard.Circuit.IronwoodRecovery.binary_complete
