module

public import Halo2.Gadgets.Utilities.Reduction.Lemmas
public import Halo2.Gadgets.Utilities.Assignment
public import Orchard.Circuit.IronwoodRecovery.Arithmetic
public import Orchard.Spec.IronwoodJoinSplit
import Halo2.Proofs.Axioms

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
  cells that the binary circuit binds. The theorems about the arithmetic circuit take
  both as hypotheses, and the binary circuit holds of some bits exactly when both hold
  (`binary_sound`, `binary_complete`).

## The encodings

A byte sequence is held as its nibbles, the low nibble of each byte first, which is
`Nibbles`, and `nibbleBits` is the byte sequence of nibbles. A hash, a scalar, and the
encoding of a note are held as 64-bit words, the least significant first, which is
`Reduction.Limbs`, and `wordsBits` is the byte sequence of such words. `limbBit` is
a bit of such words, which is the bit of their value (`testBit_value`) and of their
byte sequence (`wordsBits_eq`).

## What the binary circuit binds

A region that hashes with BLAKE2b holds the nibbles of each message in one column,
which the circuit requires the binary circuit to bind exactly, with the constant
nibbles of the tag byte of each call. The eight words of the digest of a call are the
cells of a region `BLAKE2b-512 digest`, in column 19. `Blake2bCall` is one call, over
the cells of its nibbles and of its digest: `seedTagCells`, `psiCells`, `rcmCells`, and
`intRivkCells` are the nibbles of each kind of call, and `digestCells` the digest.
`Blake2bBindings` lists the calls of the circuit. `membership_iff` states `Membership`
over the declared values of the inputs: the cells that the binary circuit binds are
their roots, their `cm_x`, and their `ρ`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec
open Arithmetic

/-! ## The declared values -/

/-- The declared values of an assignment. -/
structure View where
  witness : Arithmetic.Circuit.Witness Fp
  intermediate : Arithmetic.Circuit.Intermediate Fp
  publicInputs : Arithmetic.Circuit.PublicInputs Fp

/-- The declared values of the cells of an assignment. -/
def view (c : Arithmetic.Circuit.Cells Fp) (instances : ℕ → ℕ → Fp) : View where
  witness := Arithmetic.Circuit.witness c
  intermediate := Arithmetic.Circuit.intermediate c
  publicInputs := Arithmetic.Circuit.publicInputs instances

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

/-- The nibbles of a sequence of 32 bytes determine it. -/
theorem Nibbles.unique {b b' : Vector Bool 256} {cells : Vector Fp 64} (h : Nibbles b cells)
    (h' : Nibbles b' cells) : b = b' := by
  have hp : (16 : ℕ) < p := by unfold p; norm_num
  have e : ∀ k < 64, lebs2ip ((b.toList.drop (4 * k)).take 4)
      = lebs2ip ((b'.toList.drop (4 * k)).take 4) := fun k hk =>
    natCast_inj_of_lt (lt_trans (lebs2ip_lt _ 4 (by simp)) hp)
      (lt_trans (lebs2ip_lt _ 4 (by simp)) hp) ((h ⟨k, hk⟩).symm.trans (h' ⟨k, hk⟩))
  have bit : ∀ (c : Vector Bool 256) (i : ℕ) (hi : i < 256),
      (lebs2ip ((c.toList.drop (4 * (i / 4))).take 4)).testBit (i % 4) = c[i] := by
    intro c i hi
    rw [testBit_lebs2ip, List.getD_eq_getElem?_getD, List.getElem?_take,
      ite_eq_left (Nat.mod_lt _ (by norm_num)), List.getElem?_drop, Nat.div_add_mod]
    simp [hi]
  ext i hi
  rw [← bit b i hi, ← bit b' i hi, e (i / 4) (by omega)]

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

/-- Bit `k` of the integer that 64-bit limbs hold. -/
def limbBit (w : ℕ → ℕ) (k : ℕ) : Bool := (w (k / 64)).testBit (k % 64)

/-- The bits of `n` 64-bit limbs are the bits of their value. -/
theorem ofBits_limbBit {w : ℕ → ℕ} (n : ℕ) (hw : ∀ i < n, w i < 2 ^ 64) :
    Reduction.Bits.ofBits (64 * n) (limbBit w) = Reduction.value n w := by
  induction n with
  | zero => simp [Reduction.Bits.ofBits, Reduction.value]
  | succ n ih =>
    rw [Nat.mul_succ, Reduction.Bits.ofBits_add, ih fun i hi => hw i (by omega),
      Reduction.value_succ]
    have e : Reduction.Bits.ofBits 64 (fun j => limbBit w (64 * n + j))
        = Reduction.Bits.ofBits 64 (w n).testBit := by
      refine Finset.sum_congr rfl fun j hj => ?_
      have hj' : j < 64 := Finset.mem_range.1 hj
      simp only [limbBit]
      rw [show (64 * n + j) / 64 = n by omega, show (64 * n + j) % 64 = j by omega]
    rw [e, Reduction.Bits.ofBits_testBit (hw n (by omega)), Nat.mul_comm]

/-- The bits of the value of 64-bit limbs. -/
theorem testBit_value {w : ℕ → ℕ} (n : ℕ) (hw : ∀ i < n, w i < 2 ^ 64) {k : ℕ}
    (hk : k < 64 * n) : (Reduction.value n w).testBit k = limbBit w k := by
  rw [← ofBits_limbBit n hw, Reduction.Bits.testBit_ofBits _ hk]

/-- The bits of two sequences of 255 bits, one after the other. -/
theorem getD_i2lebsp_append (a b : ℕ) {i : ℕ} (hi : i < 510) :
    (i2lebsp 255 a ++ i2lebsp 255 b).getD i false
      = if i < 255 then a.testBit i else b.testBit (i - 255) := by
  by_cases h : i < 255
  · simp [i2lebsp, List.getD_eq_getElem?_getD, List.getElem?_append_left, h]
  · have hl : (i2lebsp 255 a).length ≤ i := by simp [i2lebsp]; omega
    simp only [h, ↓reduceIte]
    rw [List.getD_eq_getElem?_getD, List.getElem?_append_right hl]
    simp [i2lebsp, show i - 255 < 255 by omega]

/-- The bits of 64-bit words are the bits of their limbs. -/
theorem wordsBits_eq (n : ℕ) (w : ℕ → ℕ) :
    wordsBits n w = (List.range (64 * n)).map (limbBit w) := by
  induction n with
  | zero => simp [wordsBits]
  | succ n ih =>
    have e : wordsBits (n + 1) w = wordsBits n w ++ i2lebsp 64 (w n) := by
      simp [wordsBits, List.range_succ]
    rw [e, ih, Nat.mul_succ, List.range_add, List.map_append, List.map_map]
    congr 1
    refine List.map_congr_left fun j hj => ?_
    have hj' : j < 64 := List.mem_range.1 hj
    simp only [Function.comp, limbBit]
    rw [show (64 * n + j) / 64 = n by omega, show (64 * n + j) % 64 = j by omega]

/-- The byte sequence of four 64-bit limbs is that of their value. -/
theorem wordsBits_four {w : ℕ → ℕ} (hw : ∀ i < 4, w i < 2 ^ 64) :
    wordsBits 4 w = i2lebsp 256 (Reduction.value 4 w) := by
  rw [wordsBits_eq]
  refine List.map_congr_left fun k hk => ?_
  exact (testBit_value 4 hw (List.mem_range.1 hk)).symm

/-- `Extract_ℙ` is the first coordinate. -/
theorem extract_eq (P : Point) : extract P = (coords P).1 := rfl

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

/-- The nibbles of a call that hashes a seed and a tag byte, in the column `nib` of a
region: the 64 nibbles of the seed from the offset 16, and the two constant nibbles of
the tag byte, of which the first is at the offset `tag` and the second is zero. -/
def seedTagCells (r : Region Fp) (nib : ℕ) (tag : ℤ) (k : ℕ) : Fp :=
  if k < 64 then r.advice nib (16 + (k : ℤ)) else if k = 64 then r.advice nib tag
  else r.advice nib 0

/-- The nibbles of the call of `H^ψ` in a region `ZIP 2005 BLAKE2b`: the seed, the tag
`0x09`, and the four words of `ρ`, from the offset 224. -/
def psiCells (r : Region Fp) (nib : ℕ) (k : ℕ) : Fp :=
  if k < 66 then seedTagCells r nib 9 k else r.advice nib (224 + ((k - 66 : ℕ) : ℤ))

/-- The nibbles of the call of `H^rcm` in a region `ZIP 2005 BLAKE2b`: the seed, the tag
`0x0B`, and the seventeen words of the encoding of the note, from the offset 80. -/
def rcmCells (r : Region Fp) (nib : ℕ) (k : ℕ) : Fp :=
  if k < 66 then seedTagCells r nib 11 k else r.advice nib (80 + ((k - 66 : ℕ) : ℤ))

/-- The nibbles of the call of a region `ZIP 32 internal rivk`, in column 23: the four
words of the key, the two constant nibbles of the tag `0x83`, and the eight words of
the message. Word `i` of the twelve has its nibbles from the offset `16 + 33 i`. -/
def intRivkCells (r : Region Fp) (k : ℕ) : Fp :=
  if k < 64 then r.advice 23 (16 + 33 * ((k / 16 : ℕ) : ℤ) + ((k % 16 : ℕ) : ℤ))
  else if k = 64 then r.advice 23 3
  else if k = 65 then r.advice 23 8
  else r.advice 23 (148 + 33 * (((k - 66) / 16 : ℕ) : ℤ) + (((k - 66) % 16 : ℕ) : ℤ))

/-- The words of the digest of a call: the cells of its region `BLAKE2b-512 digest`. -/
def digestCells (r : Region Fp) (i : ℕ) : Fp := r.advice 19 (i : ℤ)

/-- One BLAKE2b-512 hash that the binary circuit computes, under the personalization of
`PRF^expand`. The binary circuit binds four bits to each of the `n` cells `x` of the
nibbles of the message and 64 bits to each of the eight cells `d` of the digest, and
the words are the hash of the bytes of the nibbles. -/
def Blake2bCall (x d : ℕ → Fp) (n : ℕ) : Prop :=
  ∃ nib : ℕ → ℕ, (∀ k < n, nib k < 16 ∧ x k = ((nib k : ℕ) : Fp)) ∧
    ∃ w : ℕ → ℕ, Reduction.Limbs 8 d w ∧
      Reduction.value 8 w = Blake2b.blake2b512 expandSeed (nibbleBits n nib)

/-- The two hashes of the region `ZIP 2005 BLAKE2b` of a note, whose nibbles are in the
column `nib`: `ψ`, of 65 bytes, and `rcm`, of 169 bytes, with the regions `dpsi` and
`drcm` of their digests. -/
structure NoteCalls (r : Region Fp) (nib : ℕ) (dpsi drcm : Region Fp) : Prop where
  psi : Blake2bCall (psiCells r nib) (digestCells dpsi) 130
  rcm : Blake2bCall (rcmCells r nib) (digestCells drcm) 338

/-- What the binary circuit binds of the BLAKE2b-512 hashes: every call that a region of
the circuit lays out. -/
structure Blake2bBindings (c : Arithmetic.Circuit.Cells Fp) : Prop where
  /-- `PRF^expand_sk([0x06])`, of 33 bytes. -/
  ask : Blake2bCall
    (seedTagCells c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs» 14 6)
    (digestCells c.«shared keys».«legacy key PRFs».«BLAKE2b-512 digest #0») 66
  /-- `PRF^expand_sk([0x07])`, of 33 bytes. -/
  nk : Blake2bCall
    (seedTagCells c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs» 14 7)
    (digestCells c.«shared keys».«legacy key PRFs».«BLAKE2b-512 digest #1») 66
  /-- `PRF^expand_sk([0x08])`, of 33 bytes. -/
  rivkExt : Blake2bCall
    (seedTagCells c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs» 14 8)
    (digestCells c.«shared keys».«legacy key PRFs».«BLAKE2b-512 digest #2») 66
  /-- `PRF^expand_{rivk_ext}([0x83] || ak || nk)`, of 97 bytes. -/
  rivkInt : Blake2bCall (intRivkCells c.«shared keys».«internal rivk».«ZIP 32 internal rivk»)
    (digestCells c.«shared keys».«internal rivk».«BLAKE2b-512 digest») 194
  input1 : NoteCalls c.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b» 14
    c.«input 0».«ZIP 2005 note hash».«BLAKE2b-512 digest #0»
    c.«input 0».«ZIP 2005 note hash».«BLAKE2b-512 digest #1»
  input2 : NoteCalls c.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b» 23
    c.«input 1».«ZIP 2005 note hash».«BLAKE2b-512 digest #0»
    c.«input 1».«ZIP 2005 note hash».«BLAKE2b-512 digest #1»
  output1 : NoteCalls c.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b» 31
    c.«output 0».«ZIP 2005 output note hash».«BLAKE2b-512 digest #0»
    c.«output 0».«ZIP 2005 output note hash».«BLAKE2b-512 digest #1»
  output2 : NoteCalls c.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b» 39
    c.«output 1».«ZIP 2005 output note hash».«BLAKE2b-512 digest #0»
    c.«output 1».«ZIP 2005 output note hash».«BLAKE2b-512 digest #1»

/-- What the binary circuit binds of the rehashed tree: for each input, the cells of the
region `BLAKE3 recovery root` hold the root of a path, at a position, from the leaf of
the cells of its `cm_x` and `ρ`. The paths and the positions are witnesses of the binary
circuit, which this circuit does not declare. -/
def Membership (params : JoinSplitParams) (c : Arithmetic.Circuit.Cells Fp)
    (path : Vector (Vector MerkleRehash 32) 2) (pos : Vector (Fin (2 ^ 32)) 2) : Prop :=
  IsRehash
      (Cell.«BLAKE3 recovery root».«computed root limb»
          c.«input 0».«recovery root».«BLAKE3 recovery root»,
        Cell.«BLAKE3 recovery root».«computed root limb #1»
          c.«input 0».«recovery root».«BLAKE3 recovery root»)
      (rehashedRoot params path[0] pos[0]
        (params.rehashLeaf
          (Cell.«complete point addition».«sum x»
            c.«input 0».«legacy note commitment».«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment»)
          (Cell.«pack canonical limbs into pallas::Base».«field element» c.«input 0».«rho»))) ∧
    IsRehash
      (Cell.«BLAKE3 recovery root».«computed root limb»
          c.«input 1».«recovery root».«BLAKE3 recovery root»,
        Cell.«BLAKE3 recovery root».«computed root limb #1»
          c.«input 1».«recovery root».«BLAKE3 recovery root»)
      (rehashedRoot params path[1] pos[1]
        (params.rehashLeaf
          (Cell.«complete point addition».«sum x»
            c.«input 1».«legacy note commitment».«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment»)
          (Cell.«pack canonical limbs into pallas::Base».«field element» c.«input 1».«rho»)))

/-! ## Membership, over the declared values -/

/-- The root cells of each input are the root of a path from the leaf of the cells of
its `cm_x` and `ρ` exactly when the root that the input declares is the root of that
path from the leaf of the `cm_x` and `ρ` that it declares: the cells are the declared
values. -/
theorem membership_iff {params : JoinSplitParams} {c : Arithmetic.Circuit.Cells Fp}
    {instances : ℕ → ℕ → Fp}
    {path : Vector (Vector MerkleRehash 32) 2} {pos : Vector (Fin (2 ^ 32)) 2} :
    Membership params c path pos ↔
      ∀ i : Fin 2, IsRehash ((view c instances).input i).root
        (rehashedRoot params path[i] pos[i] (params.rehashLeaf
          ((view c instances).input i).cm.1 ((view c instances).input i).rho)) := by
  unfold Membership
  constructor
  · rintro ⟨h0, h1⟩ i
    fin_cases i
    · exact h0
    · exact h1
  · intro h
    exact ⟨h 0, h 1⟩

/-! ## The axioms the theorem depends on -/

open Halo2.Proofs in
assert_axioms Orchard.Circuit.IronwoodRecovery.membership_iff

end Orchard.Circuit.IronwoodRecovery
