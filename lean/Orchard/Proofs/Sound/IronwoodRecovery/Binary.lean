module

public import Halo2.Proofs.Axioms
public import Orchard.Proofs.IronwoodRecovery.Binary.Bound
public import Orchard.Proofs.Sound.IronwoodRecovery.Binary.Calls
public import Orchard.Proofs.Sound.IronwoodRecovery.Binary.Hashes
public import Orchard.Proofs.Sound.IronwoodRecovery.Binary.Leaves
public import Orchard.Proofs.IronwoodRecovery.BinaryInputs

/-!
# What the binary circuit constrains of the arithmetic circuit

The soundness of the binary circuit: its constraints, over the cells of an assignment of
the arithmetic circuit that it binds, make

- the digest words of each BLAKE2b-512 call of a region of the arithmetic circuit the hash
  of its nibbles (`Blake2bBindings`); and
- the root cells of each input the root of the path and the position that the binary
  circuit takes, from the leaf of the two leaf cells of the input (`Membership`),

with every parameter whose hashes of the rehashed tree are the BLAKE3 hashes that the
circuit computes. `binary_sound` has no hypothesis about the binary circuit other than its
constraints.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Binary Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec

/-- The constraints of the binary circuit make each BLAKE2b-512 call of the arithmetic
circuit the hash of its nibbles. -/
theorem binary_blake2bBindings {c : Arithmetic.Circuit.Cells Fp} {slot derived : ℕ → Bool}
    (h : Binary.Circuit slot derived (Arithmetic.Circuit.binaryBound c)) :
    Blake2bBindings c where
  ask := (Binary.Segment.«prf_expand_ask».sound _ h.«prf_expand_ask» {}).call
    (Binary.«bound_prf_expand_ask_preimage» c) (Binary.«bound_prf_expand_ask_digest» c)
  nk := (Binary.Segment.«prf_expand_nk».sound _ h.«prf_expand_nk» {}).call
    (Binary.«bound_prf_expand_nk_preimage» c) (Binary.«bound_prf_expand_nk_digest» c)
  rivkExt := (Binary.Segment.«prf_expand_rivk_ext».sound _ h.«prf_expand_rivk_ext» {}).call
    (Binary.«bound_prf_expand_rivk_ext_preimage» c)
    (Binary.«bound_prf_expand_rivk_ext_digest» c)
  rivkInt := (Binary.Segment.«prf_expand_rivk_int».sound _ h.«prf_expand_rivk_int» {}).call
    (Binary.«bound_prf_expand_rivk_int_preimage» c)
    (Binary.«bound_prf_expand_rivk_int_digest» c)
  input1 := {
    psi := (Binary.Segment.«prf_expand_psi_old_1».sound _ h.«prf_expand_psi_old_1» {}).call
      (Binary.«bound_prf_expand_psi_old_1_preimage» c)
      (Binary.«bound_prf_expand_psi_old_1_digest» c)
    rcm := (Binary.Segment.«prf_expand_rcm_old_1».sound _ h.«prf_expand_rcm_old_1» {}).call
      (Binary.«bound_prf_expand_rcm_old_1_preimage» c)
      (Binary.«bound_prf_expand_rcm_old_1_digest» c) }
  input2 := {
    psi := (Binary.Segment.«prf_expand_psi_old_2».sound _ h.«prf_expand_psi_old_2» {}).call
      (Binary.«bound_prf_expand_psi_old_2_preimage» c)
      (Binary.«bound_prf_expand_psi_old_2_digest» c)
    rcm := (Binary.Segment.«prf_expand_rcm_old_2».sound _ h.«prf_expand_rcm_old_2» {}).call
      (Binary.«bound_prf_expand_rcm_old_2_preimage» c)
      (Binary.«bound_prf_expand_rcm_old_2_digest» c) }
  output1 := {
    psi := (Binary.Segment.«prf_expand_psi_new_1».sound _ h.«prf_expand_psi_new_1» {}).call
      (Binary.«bound_prf_expand_psi_new_1_preimage» c)
      (Binary.«bound_prf_expand_psi_new_1_digest» c)
    rcm := (Binary.Segment.«prf_expand_rcm_new_1».sound _ h.«prf_expand_rcm_new_1» {}).call
      (Binary.«bound_prf_expand_rcm_new_1_preimage» c)
      (Binary.«bound_prf_expand_rcm_new_1_digest» c) }
  output2 := {
    psi := (Binary.Segment.«prf_expand_psi_new_2».sound _ h.«prf_expand_psi_new_2» {}).call
      (Binary.«bound_prf_expand_psi_new_2_preimage» c)
      (Binary.«bound_prf_expand_psi_new_2_digest» c)
    rcm := (Binary.Segment.«prf_expand_rcm_new_2».sound _ h.«prf_expand_rcm_new_2» {}).call
      (Binary.«bound_prf_expand_rcm_new_2_preimage» c)
      (Binary.«bound_prf_expand_rcm_new_2_digest» c) }

/-- The constraints of the binary circuit make the root cells of each input the root of
the path and the position that the circuit takes, in the rehashed tree whose hashes are
the BLAKE3 hashes. -/
theorem binary_membership {params : JoinSplitParams} (hleaf : params.rehashLeaf = rehashLeaf)
    (hnode : params.rehashNode = rehashNode) {c : Arithmetic.Circuit.Cells Fp}
    {slot derived : ℕ → Bool}
    (h : Binary.Circuit slot derived (Arithmetic.Circuit.binaryBound c)) :
    Membership params c (paths c slot derived) (positions c slot derived) :=
  ⟨Binary.Segment.«membership_old_1».sound hleaf hnode _ h.«membership_old_1» {},
    Binary.Segment.«membership_old_2».sound hleaf hnode _ h.«membership_old_2» {}⟩

/-- **Soundness of the binary circuit.** Its constraints make every BLAKE2b-512 call the
hash of its nibbles and the root cells of each input the root of the path and the
position that the circuit takes, with the parameters whose hashes of the rehashed tree
are the BLAKE3 hashes. -/
theorem binary_sound {params : JoinSplitParams} (hleaf : params.rehashLeaf = rehashLeaf)
    (hnode : params.rehashNode = rehashNode) {c : Arithmetic.Circuit.Cells Fp}
    {slot derived : ℕ → Bool}
    (h : Binary.Circuit slot derived (Arithmetic.Circuit.binaryBound c)) :
    Blake2bBindings c ∧ Membership params c (paths c slot derived) (positions c slot derived) :=
  ⟨binary_blake2bBindings h, binary_membership hleaf hnode h⟩

end Orchard.Circuit.IronwoodRecovery

assert_axioms Orchard.Circuit.IronwoodRecovery.binary_sound
