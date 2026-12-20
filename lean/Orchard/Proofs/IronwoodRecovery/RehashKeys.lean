module

public import Halo2.Gadgets.Blake3.Words
public import Orchard.Spec.RehashedTree

/-!
# The hashes of the rehashed tree as one compression

Each hash of the rehashed tree is of 64 bytes under a context string that is known, so
it is one BLAKE3 compression of the block of those bytes under a constant key
(`rehashLeaf_val`, `rehashNode_val`). A derived key is below `2^256`, so each hash is
the integer of the key that BLAKE3 derives (`rehashLeaf_eq`, `rehashNode_eq`). The keys
are the hashes of the context strings, which the circuit holds as constants:
`rehashLeafKey` and `rehashNodeKey` are their values, and Lean checks them against the
specification (`contextKey_leaf`, `contextKey_node`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2.Gadgets Halo2.Gadgets.Pasta Orchard.Spec

/-- The key of the context string of the hash of a leaf. -/
def rehashLeafKey : Vector (BitVec 32) 8 :=
  #v[0x5b132e4d#32, 0x48ff452e#32, 0xfb5735a2#32, 0x988e12de#32,
     0xfa59f470#32, 0x010ec30b#32, 0xf92a6150#32, 0x30265290#32]

/-- The key of the context string of the hash of a node at each level. -/
def rehashNodeKey : Vector (Vector (BitVec 32) 8) 32 :=
  #v[#v[0x829b33c4#32, 0x9d2daf49#32, 0xad27e95c#32, 0x8ff2568e#32,
       0x0438cc7f#32, 0x41ed6786#32, 0x595e8c7a#32, 0x008df4fc#32],
    #v[0x8df506b9#32, 0x7275293d#32, 0x41b84c3f#32, 0xd9fc3bec#32,
       0xdcf35e25#32, 0x1da3c6e7#32, 0x86294b02#32, 0xb311c681#32],
    #v[0xf185cce1#32, 0xa087668c#32, 0xfe0cc50d#32, 0xb9b15fcf#32,
       0x1ff4fbfd#32, 0x6c405849#32, 0x114df2b8#32, 0x22786d05#32],
    #v[0x2a352897#32, 0x3a6bcb6a#32, 0xdda8af1f#32, 0x7ff8b045#32,
       0x573b57d0#32, 0x322f5d01#32, 0x9abba827#32, 0x9a9710a0#32],
    #v[0x33a24492#32, 0x32f16941#32, 0xbafbce5a#32, 0x79d2d6e8#32,
       0xca0305d5#32, 0xf80ff514#32, 0x92cc5449#32, 0x37c8de9f#32],
    #v[0xf341d069#32, 0x6ab3e2bd#32, 0x265bbd14#32, 0x2781778d#32,
       0x8e7d5ce7#32, 0x9c4384e1#32, 0x7f2c668d#32, 0x0cce75d7#32],
    #v[0x569e1333#32, 0xfb74c900#32, 0x2f14c615#32, 0x86749a24#32,
       0x86b4d200#32, 0x77e8ec13#32, 0x11e92400#32, 0x977e5170#32],
    #v[0x896152c1#32, 0xb14adba1#32, 0xc74c6788#32, 0x99988e24#32,
       0x4ae3811a#32, 0xc5f212eb#32, 0x5b1c63b7#32, 0xd42bc2ee#32],
    #v[0x7cc3ca25#32, 0x4324ff7f#32, 0x5209badd#32, 0xb1f9bb05#32,
       0x94291f35#32, 0x19c92993#32, 0x687c1f2e#32, 0xb0f5d5c3#32],
    #v[0x7285691c#32, 0x990bec95#32, 0x97b8e279#32, 0xbdf6bcfb#32,
       0xd77abefa#32, 0x9f70ce64#32, 0x596382be#32, 0x50679861#32],
    #v[0x50c650ff#32, 0xa73563d4#32, 0x1539fb76#32, 0xf4a31b8f#32,
       0xbd47794e#32, 0x9e58788e#32, 0x73f5c099#32, 0x18f575ce#32],
    #v[0x069b2869#32, 0x1a6afe92#32, 0x33ce4b18#32, 0x37c02127#32,
       0x4b4bb2c7#32, 0xe72f4734#32, 0xc460d01b#32, 0x0f791ab5#32],
    #v[0x2e9d73fe#32, 0x67535c3a#32, 0xe81b5cd9#32, 0x2c6bc70b#32,
       0x901ecc5c#32, 0xa3f4950f#32, 0xd5b5ac23#32, 0x4b56120b#32],
    #v[0xf8e414cc#32, 0x5033f63e#32, 0xbe8dd211#32, 0x8f8343b0#32,
       0x2de9f8cb#32, 0xafac8c28#32, 0xc1ac8c2e#32, 0xb76eaa26#32],
    #v[0x21621253#32, 0x72a8b8fd#32, 0x81bdeb3b#32, 0x31e753be#32,
       0xc8368511#32, 0x4d4c573b#32, 0xd65719e7#32, 0x87e52295#32],
    #v[0x4e67f3d4#32, 0x65aabe12#32, 0x1c987fc7#32, 0x61d6fdc3#32,
       0x59c6ded4#32, 0x22cce08b#32, 0x5df91294#32, 0x9083ab8f#32],
    #v[0xce4e4130#32, 0x32f89805#32, 0x67c0d674#32, 0x5bdf5c4a#32,
       0x9cde455e#32, 0x93d6818a#32, 0x3e1e7950#32, 0xe43afe9b#32],
    #v[0x6cd0c06b#32, 0xe757c7fa#32, 0x013cbf51#32, 0xe9c73699#32,
       0xd17a687c#32, 0x900be7d5#32, 0xaff41832#32, 0xe23bed2b#32],
    #v[0x375d57e8#32, 0xb5678ad8#32, 0xb7eb5dd0#32, 0x92f6d9e5#32,
       0x3f538200#32, 0x4427617e#32, 0xf26c13ba#32, 0x8107de4b#32],
    #v[0xa60bd0f2#32, 0x640f8f07#32, 0xbf069a38#32, 0x0cc1500b#32,
       0x17ba6b1b#32, 0xa05e9019#32, 0xe314aeb4#32, 0xa636930f#32],
    #v[0x84a7b5c1#32, 0xa8203ba2#32, 0x3ce3130c#32, 0x94f08df0#32,
       0x1491a8fb#32, 0xca24878d#32, 0x5aa3f9f3#32, 0x67087d1c#32],
    #v[0xc3f3476f#32, 0xb0692fc3#32, 0x4ab128aa#32, 0xbecfcd00#32,
       0x60e00b3e#32, 0xf9b068d2#32, 0x31ba0ceb#32, 0x8e6834f3#32],
    #v[0x001a0184#32, 0xcb5ca903#32, 0xc25aca12#32, 0x12a14472#32,
       0x4999d277#32, 0xb01303cf#32, 0x45a76439#32, 0x1917ee55#32],
    #v[0xd1b49b0f#32, 0x7daed939#32, 0x90b74fc4#32, 0x1f7bbe5e#32,
       0xcfaaf32f#32, 0xb678197e#32, 0xdfb91ae5#32, 0x5f1a3e8b#32],
    #v[0x75dc026b#32, 0x1a6ea862#32, 0x69c0084c#32, 0x1dd4a98f#32,
       0x7d4ca95b#32, 0x580d45c5#32, 0x6bac1ead#32, 0xae63b088#32],
    #v[0x3bba1ff1#32, 0x24fd2df1#32, 0x1e70ad7d#32, 0xe9c1075e#32,
       0xfe4092b2#32, 0x40f01400#32, 0x75841716#32, 0xe605cce7#32],
    #v[0x4621cdc1#32, 0x1d73b6c3#32, 0x7450c970#32, 0x94b3a13a#32,
       0x71da2ca3#32, 0xa90a701f#32, 0xfba24bfc#32, 0x0dcb0fc3#32],
    #v[0xffb77b0f#32, 0x0ebe9c6d#32, 0x5fb1b572#32, 0xd14f0a5e#32,
       0x5258cfab#32, 0x05fc1340#32, 0xc6cea294#32, 0xb5b0f3ed#32],
    #v[0x13e2f09b#32, 0x97011a2c#32, 0x23ed0aed#32, 0xb1b758f3#32,
       0x5e85a6eb#32, 0x45c5160c#32, 0x424c6677#32, 0x39a55be7#32],
    #v[0xe58e8cfd#32, 0xaefd54d8#32, 0x45147288#32, 0x4481d516#32,
       0x6bbed7cc#32, 0xf63afd6f#32, 0xe2315c3b#32, 0x86860aa4#32],
    #v[0xc9e534ba#32, 0xfb146258#32, 0x14920d38#32, 0x8f64787f#32,
       0x803c9061#32, 0xba228456#32, 0x0331658f#32, 0x1a76d4c7#32],
    #v[0xfbcc7452#32, 0xe69bae68#32, 0xb8a66443#32, 0x6b62aeea#32,
       0x827b0417#32, 0xb8250611#32, 0xca10e5c2#32, 0x741fb122#32]]

/-- `rehashLeafKey` is the key of the context string of the hash of a leaf. -/
theorem contextKey_leaf :
    Blake3.Words.contextKey rehashLeafContext = rehashLeafKey := by
  decide +kernel

/-- `rehashNodeKey` holds the key of the context string of the hash of a node at each
level. -/
theorem contextKey_node : ∀ level : Fin 32,
    Blake3.Words.contextKey (rehashNodeContext level.val) = rehashNodeKey[level] := by
  decide +kernel

/-- The integer of the key that one compression derives from a key and 64 bytes. -/
theorem deriveKey_eq (context material : List Bool) (h : material.length = 512) :
    Blake3.deriveKey context material =
      Blake3.value ((Blake3.Words.deriveKeyBlock (Blake3.Words.contextKey context)
        (Blake3.Words.block material 0)).map BitVec.toNat) := by
  rw [Blake3.deriveKey, Blake3.Words.deriveKeyState_toNat,
    Blake3.Words.deriveKeyState_eq_deriveKeyBlock _ _ h]

/-- The hash of a leaf is the integer of the key that BLAKE3 derives: reducing it modulo `2^256`
changes nothing. -/
theorem rehashLeaf_eq (cmx rho : Fp) :
    (rehashLeaf cmx rho).val =
      Blake3.deriveKey rehashLeafContext (i2lebsp 256 cmx.val ++ i2lebsp 256 rho.val) := by
  rw [rehashLeaf, Fin.val_ofNat, Nat.mod_eq_of_lt (Blake3.Words.deriveKey_lt _ _)]

/-- The hash of a node is the integer of the key that BLAKE3 derives: reducing it modulo `2^256`
changes nothing. -/
theorem rehashNode_eq (level : ℕ) (left right : MerkleRehash) :
    (rehashNode level left right).val =
      Blake3.deriveKey (rehashNodeContext level)
        (i2lebsp 256 left.val ++ i2lebsp 256 right.val) := by
  rw [rehashNode, Fin.val_ofNat, Nat.mod_eq_of_lt (Blake3.Words.deriveKey_lt _ _)]

/-- The hash of a leaf is one compression, under the key of a leaf, of the block of
`cm_x` and `ρ`. -/
theorem rehashLeaf_val (cmx rho : Fp) :
    (rehashLeaf cmx rho).val =
      Blake3.value ((Blake3.Words.deriveKeyBlock rehashLeafKey
        (Blake3.Words.block (i2lebsp 256 cmx.val ++ i2lebsp 256 rho.val) 0)).map
          BitVec.toNat) := by
  rw [rehashLeaf_eq, ← contextKey_leaf]
  exact deriveKey_eq _ _ (by simp [i2lebsp])

/-- The hash of a node is one compression, under the key of its level, of the block of
its two children. -/
theorem rehashNode_val (level : Fin 32) (left right : MerkleRehash) :
    (rehashNode level.val left right).val =
      Blake3.value ((Blake3.Words.deriveKeyBlock rehashNodeKey[level]
        (Blake3.Words.block (i2lebsp 256 left.val ++ i2lebsp 256 right.val) 0)).map
          BitVec.toNat) := by
  rw [rehashNode_eq, ← contextKey_node]
  exact deriveKey_eq _ _ (by simp [i2lebsp])

end Orchard.Circuit.IronwoodRecovery
