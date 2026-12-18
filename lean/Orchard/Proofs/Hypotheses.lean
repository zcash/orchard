module

public import Orchard.Spec.Action
import Halo2.Proofs.Axioms

/-!
# What completeness assumes of a primary and an auxiliary input

Completeness is the converse of soundness: a primary and an auxiliary input that
satisfy the Action statement are held by an assignment that satisfies the circuit.
It does not hold of every such pair. The statement, as the specification gives it
(§ 4.18.4), is weaker than the circuit wherever a Sinsemilla hash is `⊥`
(§ 5.4.1.9): there the statement requires nothing of the value that the hash would
have determined, while the rows of `SinsemillaChip` (`hash_to_point.rs` of
`halo2_gadgets`) still have to be satisfied, and are not for every such input.
`NoExceptionalCase` names the inputs on which no hash is `⊥`. It is the only
hypothesis about the inputs that the completeness statements of
`Orchard/Proofs/<version>.lean` take. `Orchard/Proofs/Complete/HonestPath.lean`
shows that the path an honest prover computes meets its Merkle path condition.

## The conditions of the statement, and what the circuit enforces besides

For each condition of `Orchard.Spec.ActionStatement`, what the circuit enforces and
whether completeness needs a hypothesis beyond the condition.

| Condition | The circuit | Hypothesis |
| --- | --- | --- |
| `oldNoteCommitmentIntegrity` | Computes `NoteCommit` with `SinsemillaChip` and constrains the result to equal `cm_old`. The condition leaves `cm_old` free when the commitment is `⊥`. | `NoExceptionalCase.oldNoteCommit` |
| `merklePathValidity` | Computes a root from `cm_old`, `path`, and `pos` at every one of the 32 levels whatever `v_old` is, then enforces `v_old * (root - anchor) = 0`. The condition requires nothing when `v_old = 0`, and leaves a node free when its hash is `⊥`. | `NoExceptionalCase.merklePath`, which implies the condition |
| `valueCommitmentIntegrity` | Witnesses a magnitude and a sign with `v_old - v_new = magnitude * sign`, range-checks the magnitude to 64 bits, and multiplies. `|v_old - v_new| < 2^64` for 64-bit values. | None |
| `nullifierIntegrity` | Poseidon, a field addition, a fixed-base multiplication by a base-field element, and a complete addition. All are total. | None |
| `spendAuthority` | A full-width fixed-base multiplication and a complete addition. Both are total. | None |
| `diversifiedAddressIntegrity` | Computes `ivk` with `SinsemillaChip`, multiplies `g_d_old` by it, and constrains the result to equal `pk_d_old`. The condition requires nothing when `ivk` is `⊥`. | `NoExceptionalCase.commitIvk` |
| `newNoteCommitmentIntegrity` | Computes `NoteCommit` with `SinsemillaChip` and constrains the `x`-coordinate of the result to equal `cmx`. The condition leaves `cmx` free when the commitment is `⊥`. | `NoExceptionalCase.newNoteCommit` |
| `enableSpend`, `enableOutput` | `v_old * (1 - enable_spend) = 0` and `v_new * (1 - enable_output) = 0`, over the encodings of the flags. | None |
| `crossAddressRestriction` (NU6.3) | `disableCrossAddress * (old - new) = 0` for each coordinate of `g_d` and `pk_d`. | None |

What the circuit enforces that no condition states, and why none of it needs a
hypothesis:

- The range and canonicity checks of `NoteCommit` and `Commit^ivk` (the gates of
  `src/circuit/note_commit.rs` and `src/circuit/commit_ivk.rs`), of the Merkle
  position bits, and of the windows of each scalar. `AuxiliaryInput` types every
  value so that its canonical decomposition passes: a value is `Fin (2 ^ 64)`, a
  scalar is `Fin (2 ^ 255)` and is held as its 85 windows, the position is
  `Fin (2 ^ 32)`, and `reprP` encodes a coordinate by its canonical bits.
- That `g_d_old`, `pk_d_old`, `ak`, `g_d_new`, and `pk_d_new` are points of the
  curve other than the identity (`NonIdentityPoint::new`), and that `cm_old` is a
  point of the curve or the identity (`Point::new`). These are the types `PointStar`
  and `Point` of the auxiliary input.
- That the base of every row of `[ivk] g_d_old` is `g_d_old`, from NU6.2. An
  assignment that computes the multiplication holds `g_d_old` in those cells.
- That the lookup arguments hold where no selector is enabled, and that every
  looked-up word is in the table. These follow from the constants the circuit
  fixes, not from the inputs.

No exceptional case of an elliptic curve addition outside `SinsemillaChip` needs a
hypothesis: the fixed-base multiplications use incomplete addition only between
multiples of the base that differ for every 255-bit scalar, variable-base
multiplication does so for every base-field scalar and every base other than the
identity, and every other addition of the circuit is complete.
-/

@[expose] public section

namespace Orchard.Proofs.Complete
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-- One layer of a Merkle path on which the hash is not `⊥`: `MerkleLevel` with the
hash of the two encodings required to be a point, of which `out` is the
`x`-coordinate. As in `MerkleLevel`, the encodings need not be the canonical ones:
`MerkleChip` (`sinsemilla/merkle/chip.rs` of `halo2_gadgets`) accepts every 255-bit
encoding of `left` and `right`. -/
def MerkleLevelDefined (params : Params) (l : ℕ) (left right out : Fp) : Prop :=
  ∃ L R : ℕ, L < 2 ^ 255 ∧ R < 2 ^ 255 ∧ (L : Fp) = left ∧ (R : Fp) = right ∧
    ∃ P : Point,
      Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
        (i2lebsp 10 l ++ i2lebsp 255 L ++ i2lebsp 255 R) = some P ∧ out = extract P

/-- A Merkle path of depth 32 from a leaf to a root on which no hash is `⊥`:
`MerklePath` with every level a `MerkleLevelDefined`. This is what
`MerklePath::calculate_root` computes when no layer meets an exceptional case of
`SinsemillaHashToPoint` (§ 5.4.1.9). -/
def MerklePathDefined (params : Params) (path : Vector Fp 32) (pos : ℕ) (leaf root : Fp) :
    Prop :=
  ∃ node : ℕ → Fp, node 0 = leaf ∧ node 32 = root ∧
    ∀ i : Fin 32,
      MerkleLevelDefined params i.val
        (if pos.testBit i.val then path[i] else node i.val)
        (if pos.testBit i.val then node i.val else path[i])
        (node (i.val + 1))

/-- A level on which the hash is a point is a level as the statement constrains
it. -/
theorem MerkleLevelDefined.merkleLevel {params : Params} {l : ℕ} {left right out : Fp}
    (h : MerkleLevelDefined params l left right out) :
    MerkleLevel params l left right out := by
  obtain ⟨L, R, hL, hR, eL, eR, P, hP, hout⟩ := h
  refine ⟨L, R, hL, hR, eL, eR, fun P' hP' => ?_⟩
  rw [hP] at hP'
  exact Option.some.inj hP' ▸ hout

/-- A path on which no hash is `⊥` is a path as the statement constrains it. -/
theorem MerklePathDefined.merklePath {params : Params} {path : Vector Fp 32} {pos : ℕ}
    {leaf root : Fp} (h : MerklePathDefined params path pos leaf root) :
    MerklePath params path pos leaf root := by
  obtain ⟨node, h0, h32, level⟩ := h
  exact ⟨node, h0, h32, fun i => (level i).merkleLevel⟩

/-! ## The hypothesis of completeness -/

/-- No Sinsemilla hash that the Action circuit computes for a primary and an
auxiliary input is `⊥` (§ 5.4.1.9, and the notes of § 4.18.4 on the cases that the
statement leaves unconstrained). Each field excludes the exceptional cases of one
use of `SinsemillaChip`, whose rows compute the incomplete additions of
`SinsemillaHashToPoint` and are not satisfiable on every input for which one of them
is exceptional. -/
structure NoExceptionalCase (params : Params) (pub : PrimaryInput) (aux : AuxiliaryInput) :
    Prop where
  /-- The old note commitment is not `⊥`. With old note commitment integrity, it is
  then `cm_old`. The circuit computes it with `gadget::note_commit` and constrains
  the result to equal the witnessed `cm_old`. -/
  oldNoteCommit :
    noteCommit params aux.rcmOld aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld ≠ none
  /-- The new note commitment is not `⊥`. With new note commitment integrity, its
  `x`-coordinate is then `cmx`. The circuit computes it with `gadget::note_commit`
  from `ρ_new = nf_old`. -/
  newNoteCommit :
    noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew pub.nfOld aux.psiNew ≠ none
  /-- `ivk` is not `⊥`. With diversified address integrity, `pk_d_old` is then
  `[ivk] g_d_old`. The circuit computes `ivk` with `gadget::commit_ivk` and
  multiplies `g_d_old` by it. -/
  commitIvk : commitIvk params aux.rivk (extract aux.ak) aux.nk ≠ none
  /-- The path from `cm_old` has a root with no hash `⊥`, and that root is the
  anchor unless `v_old = 0`. The circuit computes the root with
  `MerklePath::calculate_root` whatever `v_old` is, and then enforces
  `v_old * (root - anchor) = 0`. This implies Merkle path validity. For a dummy
  spend (`v_old = 0`) the path is an intentionally unconstrained witness, and
  the only requirement on it is that none of its 32 hashes is `⊥`. -/
  merklePath :
    ∃ root, MerklePathDefined params aux.path aux.pos (extract aux.cmOld) root ∧
      (aux.vOld = 0 ∨ root = pub.rt)

/-- The Merkle path hypothesis of completeness implies Merkle path validity. -/
theorem NoExceptionalCase.merklePathValidity {params : Params} {pub : PrimaryInput}
    {aux : AuxiliaryInput} (h : NoExceptionalCase params pub aux) :
    aux.vOld = 0 ∨ MerklePath params aux.path aux.pos (extract aux.cmOld) pub.rt := by
  obtain ⟨root, path, zero | anchor⟩ := h.merklePath
  · exact .inl zero
  · exact .inr (anchor ▸ path.merklePath)

/-! ## The statement without diversified address integrity -/

/-- The conditions of the Action statement other than diversified address integrity and
Merkle path validity, which `NoExceptionalCase` implies. The completeness proofs use
diversified address integrity only for the result of `[ivk] g_d_old`, so they also give
an assignment for these conditions and any other result that the multiplication can
have. -/
structure ExceptAddressIntegrity (params : Params) (pub : PrimaryInput) (aux : AuxiliaryInput) :
    Prop where
  /-- Old note commitment integrity. -/
  oldNoteCommitmentIntegrity :
    noteCommit params aux.rcmOld aux.gdOld aux.pkdOld aux.vOld aux.rhoOld aux.psiOld
      ∈ [some aux.cmOld, none]
  /-- Value commitment integrity. -/
  valueCommitmentIntegrity :
    pub.cvNet = valueCommit params aux.rcv ((aux.vOld : ℤ) - (aux.vNew : ℤ))
  /-- Nullifier integrity. -/
  nullifierIntegrity :
    pub.nfOld = deriveNullifier params aux.nk aux.rhoOld aux.psiOld aux.cmOld
  /-- Spend authority. -/
  spendAuthority : pub.rk = randomizePublic params aux.alpha aux.ak
  /-- New note commitment integrity, where `ρ_new = nf_old`. -/
  newNoteCommitmentIntegrity :
    (noteCommit params aux.rcmNew aux.gdNew aux.pkdNew aux.vNew pub.nfOld aux.psiNew).map extract
      ∈ [some pub.cmx, none]
  /-- Enable spend flag. -/
  enableSpend : aux.vOld = 0 ∨ pub.enableSpends = true
  /-- Enable output flag. -/
  enableOutput : aux.vNew = 0 ∨ pub.enableOutputs = true

/-- The Action statement implies its conditions other than diversified address
integrity. -/
theorem _root_.Orchard.Spec.ActionStatement.exceptAddressIntegrity {params : Params}
    {pub : PrimaryInput} {aux : AuxiliaryInput} (h : ActionStatement params pub aux) :
    ExceptAddressIntegrity params pub aux :=
  ⟨h.oldNoteCommitmentIntegrity, h.valueCommitmentIntegrity, h.nullifierIntegrity,
    h.spendAuthority, h.newNoteCommitmentIntegrity, h.enableSpend, h.enableOutput⟩

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms NoExceptionalCase.merklePathValidity ActionStatement.exceptAddressIntegrity

end Orchard.Proofs.Complete
