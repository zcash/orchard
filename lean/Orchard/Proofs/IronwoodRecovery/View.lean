module

public import Halo2.Gadgets.Utilities.Reduction
public import Orchard.Circuit.IronwoodRecovery
public import Orchard.Spec.IronwoodJoinSplit

/-!
# The declared values of the IronwoodJoinSplit circuit, and what the binary circuit binds

What the theorems about the whole circuit are stated over.

- `View` is the declared values of an assignment, and `view` reads it from the cells.
  `View.input` and `View.output` give the values of one note.
- `View.Decodes` and `View.Encodes` relate the declared values to an auxiliary and a
  primary input of `Orchard.Spec.JoinSplitStatement`. The circuit declares neither
  `path` nor `pos`, so `View.Decodes` says nothing of them: `Membership` does.
- `Blake2bBindings` and `Membership` are the two relations that the binary circuit of
  the Hinoki proof constrains, and that the transcription does not state: each BLAKE2b-512
  hash, and the membership of each input in the rehashed tree. Each is stated over the
  cells that the binary circuit binds, and both are hypotheses of every theorem about the
  whole circuit.

## The encodings

A byte sequence is held as its nibbles, the low nibble of each byte first, which is
`Nibbles`, and `nibbleBits` is the byte sequence of nibbles. A hash, a scalar, and the
encoding of a note are held as 64-bit words, the least significant first, which is
`Reduction.Limbs`, and `wordsBits` is the byte sequence of such words.

## What the binary circuit binds

A region that hashes with BLAKE2b lays out each call in two columns, which the circuit
requires the binary circuit to bind exactly: column 19 holds a copy of each nibble of
the message, from the first row of the call, and column 20 holds the eight words of the
digest, from the same row. `Blake2bCall` is one call, and `Blake2bBindings` lists the
calls of the circuit by the first row and the number of nibbles of each.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-! ## The declared values -/

/-- The declared values of an assignment. -/
structure View where
  witness : IronwoodJoinSplit.Witness Fp
  intermediate : IronwoodJoinSplit.Intermediate Fp
  publicInputs : IronwoodJoinSplit.PublicInputs Fp

/-- The declared values of the cells of an assignment. -/
def view (c : IronwoodJoinSplit.Cells Fp) (instances : ℕ → ℕ → Fp) : View where
  witness := IronwoodJoinSplit.witness c
  intermediate := IronwoodJoinSplit.intermediate c
  publicInputs := IronwoodJoinSplit.publicInputs instances

/-- The declared values of one input. -/
structure InputValues where
  rseed : Vector Fp 64
  internal : Fp
  gd : Fp × Fp
  rho : Fp
  v : Fp
  noterepr : Vector Fp 17
  psiHash : Vector Fp 8
  rcmHash : Vector Fp 8
  rcm : Fp × Fp × Fp × Fp
  cm : Fp × Fp
  ivk : Fp
  pkd : Fp × Fp
  psi : Fp
  root : Fp × Fp
  nf : Fp

/-- The declared values of one output. -/
structure OutputValues where
  rseed : Vector Fp 64
  v : Fp
  gd : Fp × Fp
  pkd : Fp × Fp
  noterepr : Vector Fp 17
  psiHash : Vector Fp 8
  rcmHash : Vector Fp 8
  psi : Fp × Fp × Fp × Fp
  rcm : Fp × Fp × Fp × Fp
  rho : Fp
  cm : Fp × Fp
  cmx : Fp

/-- The declared values of the first input. -/
def View.input1 (v : View) : InputValues :=
  { rseed := v.witness.«rseed_old_1», internal := v.witness.«internal_1»,
    gd := v.witness.«g_d_old_1», rho := v.witness.«rho_old_1», v := v.witness.«v_old_1»,
    noterepr := v.intermediate.«noterepr_old_1»,
    psiHash := v.intermediate.«prf_expand_psi_old_1»,
    rcmHash := v.intermediate.«prf_expand_rcm_old_1», rcm := v.intermediate.«rcm_old_1»,
    cm := v.intermediate.«cm_old_1», ivk := v.intermediate.«ivk_1»,
    pkd := v.intermediate.«pk_d_old_1», psi := v.intermediate.«psi_old_1»,
    root := v.intermediate.«root_1», nf := v.publicInputs.«nf_old_1» }

/-- The declared values of the second input. -/
def View.input2 (v : View) : InputValues :=
  { rseed := v.witness.«rseed_old_2», internal := v.witness.«internal_2»,
    gd := v.witness.«g_d_old_2», rho := v.witness.«rho_old_2», v := v.witness.«v_old_2»,
    noterepr := v.intermediate.«noterepr_old_2»,
    psiHash := v.intermediate.«prf_expand_psi_old_2»,
    rcmHash := v.intermediate.«prf_expand_rcm_old_2», rcm := v.intermediate.«rcm_old_2»,
    cm := v.intermediate.«cm_old_2», ivk := v.intermediate.«ivk_2»,
    pkd := v.intermediate.«pk_d_old_2», psi := v.intermediate.«psi_old_2»,
    root := v.intermediate.«root_2», nf := v.publicInputs.«nf_old_2» }

/-- The declared values of each input. -/
def View.input (v : View) : Fin 2 → InputValues := ![v.input1, v.input2]

/-- The declared values of the first output. -/
def View.output1 (v : View) : OutputValues :=
  { rseed := v.witness.«rseed_new_1», v := v.witness.«v_new_1»,
    gd := v.witness.«g_d_new_1», pkd := v.witness.«pk_d_new_1»,
    noterepr := v.intermediate.«noterepr_new_1»,
    psiHash := v.intermediate.«prf_expand_psi_new_1»,
    rcmHash := v.intermediate.«prf_expand_rcm_new_1», psi := v.intermediate.«psi_new_1»,
    rcm := v.intermediate.«rcm_new_1», rho := v.intermediate.«rho_new_1»,
    cm := v.intermediate.«cm_new_1», cmx := v.publicInputs.«cmx_1» }

/-- The declared values of the second output. -/
def View.output2 (v : View) : OutputValues :=
  { rseed := v.witness.«rseed_new_2», v := v.witness.«v_new_2»,
    gd := v.witness.«g_d_new_2», pkd := v.witness.«pk_d_new_2»,
    noterepr := v.intermediate.«noterepr_new_2»,
    psiHash := v.intermediate.«prf_expand_psi_new_2»,
    rcmHash := v.intermediate.«prf_expand_rcm_new_2», psi := v.intermediate.«psi_new_2»,
    rcm := v.intermediate.«rcm_new_2», rho := v.intermediate.«rho_new_2»,
    cm := v.intermediate.«cm_new_2», cmx := v.publicInputs.«cmx_2» }

/-- The declared values of each output. -/
def View.output (v : View) : Fin 2 → OutputValues := ![v.output1, v.output2]

/-! ## The encodings -/

/-- The cells hold the nibbles of a sequence of 32 bytes, the low nibble of each byte
first. -/
def Nibbles (bytes : Vector Bool 256) (cells : Vector Fp 64) : Prop :=
  ∀ k : Fin 64, cells[k] = ((lebs2ip ((bytes.toList.drop (4 * k.val)).take 4) : ℕ) : Fp)

/-- Four cells, as the limbs of a scalar or of a base field element are held. -/
def quad (t : Fp × Fp × Fp × Fp) : ℕ → Fp
  | 0 => t.1
  | 1 => t.2.1
  | 2 => t.2.2.1
  | _ => t.2.2.2

/-- The cells of a vector, by index. -/
def cellsOf {n : ℕ} (cells : Vector Fp n) (i : ℕ) : Fp := cells.toList.getD i 0

/-- The byte sequence of `n` 64-bit words, the least significant byte of each first. -/
def wordsBits (n : ℕ) (w : ℕ → ℕ) : List Bool := (List.range n).flatMap fun i => i2lebsp 64 (w i)

/-- The cells hold a BLAKE2b-512 hash, as its eight 64-bit words. -/
def IsBLAKE2bHash (cells : Vector Fp 8) (hash : ℕ) : Prop :=
  ∃ w : ℕ → ℕ, Reduction.Limbs 8 (cellsOf cells) w ∧ Reduction.value 8 w = hash

/-- The cells hold an integer below `2^256`, as its four 64-bit limbs. -/
def IsLimbs (cells : Fp × Fp × Fp × Fp) (n : ℕ) : Prop :=
  ∃ w : ℕ → ℕ, Reduction.Limbs 4 (quad cells) w ∧ Reduction.value 4 w = n

/-- The two cells hold a 256-bit hash of the rehashed tree, as its 128-bit limbs. -/
def IsRehash (cells : Fp × Fp) (hash : MerkleRehash) : Prop :=
  cells = (((hash.val % 2 ^ 128 : ℕ) : Fp), ((hash.val / 2 ^ 128 : ℕ) : Fp))

/-- The byte sequence of `n` nibbles, the low nibble of each byte first. -/
def nibbleBits (n : ℕ) (nib : ℕ → ℕ) : List Bool :=
  (List.range n).flatMap fun k => i2lebsp 4 (nib k)

/-! ## The inputs of the statement -/

/-- The declared witnesses hold an auxiliary input. Nothing is said of `path` and
`pos`, which the circuit does not declare. -/
structure View.Decodes (v : View) (aux : JoinSplitAuxiliaryInput) : Prop where
  sk : Nibbles aux.sk v.witness.«sk»
  rseedOld : ∀ i : Fin 2, Nibbles aux.rseedOld[i] (v.input i).rseed
  internal : ∀ i : Fin 2, (v.input i).internal = if aux.internal[i] then 1 else 0
  gdOld : ∀ i : Fin 2, (v.input i).gd = coords aux.gdOld[i]
  vOld : ∀ i : Fin 2, (v.input i).v = ((aux.vOld[i].val : ℕ) : Fp)
  rhoOld : ∀ i : Fin 2, (v.input i).rho = aux.rhoOld[i]
  gdNew : ∀ j : Fin 2, (v.output j).gd = coords aux.gdNew[j]
  pkdNew : ∀ j : Fin 2, (v.output j).pkd = coords aux.pkdNew[j]
  vNew : ∀ j : Fin 2, (v.output j).v = ((aux.vNew[j].val : ℕ) : Fp)
  rseedNew : ∀ j : Fin 2, Nibbles aux.rseedNew[j] (v.output j).rseed

/-- The declared public inputs are the encoding of a primary input. -/
def View.Encodes (v : View) (pub : JoinSplitPrimaryInput) : Prop :=
  [[v.publicInputs.«anchor_low», v.publicInputs.«anchor_high», v.publicInputs.«nf_old_1»,
      v.publicInputs.«nf_old_2», v.publicInputs.«cmx_1», v.publicInputs.«cmx_2»],
    [v.publicInputs.«sighash_low», v.publicInputs.«sighash_high»],
    [v.publicInputs.«v_net»]] = pub.encoding

/-! ## What the binary circuit binds -/

/-- One BLAKE2b-512 hash that the binary circuit computes, under the personalization of
`PRF^expand`, laid out from the row `start` of a region. The binary circuit binds four
bits to each of the `n` cells of the input column and 64 bits to each of the eight cells
of the output column, and the words are the hash of the bytes of the nibbles. -/
def Blake2bCall (r : Region Fp) (start : ℤ) (n : ℕ) : Prop :=
  ∃ nib : ℕ → ℕ, (∀ k < n, nib k < 16 ∧ r.advice 19 (start + (k : ℤ)) = ((nib k : ℕ) : Fp)) ∧
    ∃ w : ℕ → ℕ, Reduction.Limbs 8 (fun i => r.advice 20 (start + (i : ℤ))) w ∧
      Reduction.value 8 w = Blake2b.blake2b512 expandSeed (nibbleBits n nib)

/-- The two hashes of the region `ZIP 2005 BLAKE2b` of a note: `ψ`, of 65 bytes, and
`rcm`, of 169 bytes. -/
structure NoteCalls (r : Region Fp) : Prop where
  psi : Blake2bCall r 352 130
  rcm : Blake2bCall r 772 338

/-- What the binary circuit binds of the BLAKE2b-512 hashes: every call that a region of
the circuit lays out. -/
structure Blake2bBindings (c : IronwoodJoinSplit.Cells Fp) : Prop where
  /-- `PRF^expand_sk([0x06])`, of 33 bytes. -/
  ask : Blake2bCall c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs» 80 66
  /-- `PRF^expand_sk([0x07])`, of 33 bytes. -/
  nk : Blake2bCall c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs» 147 66
  /-- `PRF^expand_sk([0x08])`, of 33 bytes. -/
  rivkExt : Blake2bCall c.«shared keys».«legacy key PRFs».«ZIP 2005 external rivk PRF» 16 66
  /-- `PRF^expand_{rivk_ext}([0x83] || ak || nk)`, of 97 bytes. -/
  rivkInt : Blake2bCall c.«shared keys».«internal rivk».«ZIP 32 internal rivk» 412 194
  input1 : NoteCalls c.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b»
  input2 : NoteCalls c.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b»
  output1 : NoteCalls c.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b»
  output2 : NoteCalls c.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b»

/-- What the binary circuit binds of the rehashed tree: for each input, the cells of the
region `BLAKE3 recovery root` hold the root of a path, at a position, from the leaf of
the two cells of the region `BLAKE3 recovery leaf`. The paths and the positions are
witnesses of the binary circuit, which this circuit does not declare. -/
def Membership (params : JoinSplitParams) (c : IronwoodJoinSplit.Cells Fp)
    (path : Vector (Vector MerkleRehash 32) 2) (pos : Vector (Fin (2 ^ 32)) 2) : Prop :=
  IsRehash
      (Cell.«BLAKE3 recovery root».«computed root limb»
          c.«input 0».«recovery root».«BLAKE3 recovery root»,
        Cell.«BLAKE3 recovery root».«computed root limb #1»
          c.«input 0».«recovery root».«BLAKE3 recovery root»)
      (rehashedRoot params path[0] pos[0]
        (params.rehashLeaf (Cell.«BLAKE3 recovery leaf».«cmx» c.«input 0».«recovery leaf»)
          (Cell.«BLAKE3 recovery leaf».«rho» c.«input 0».«recovery leaf»))) ∧
    IsRehash
      (Cell.«BLAKE3 recovery root».«computed root limb»
          c.«input 1».«recovery root».«BLAKE3 recovery root»,
        Cell.«BLAKE3 recovery root».«computed root limb #1»
          c.«input 1».«recovery root».«BLAKE3 recovery root»)
      (rehashedRoot params path[1] pos[1]
        (params.rehashLeaf (Cell.«BLAKE3 recovery leaf».«cmx» c.«input 1».«recovery leaf»)
          (Cell.«BLAKE3 recovery leaf».«rho» c.«input 1».«recovery leaf»)))

end Orchard.Circuit.IronwoodRecovery
