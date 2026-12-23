module

public import Orchard.Proofs.Hypotheses
import Halo2.Proofs.Axioms

/-!
# The Merkle path an honest prover computes

`MerklePathDefined` of `Orchard/Proofs/Hypotheses.lean` allows every encoding that
the circuit accepts. An honest prover (`MerklePath::calculate_root`, from the
witness values of `src/circuit.rs`) hashes the canonical encodings, and its nodes
are a function of the path, the position, and the leaf. `honestNode` is that
function, and it gives a `MerklePathDefined` when every one of its hashes is a
point.
-/

@[expose] public section

namespace Orchard.Proofs.Complete
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Orchard.Spec

/-- The node at level `i` of the path that an honest prover computes from a leaf,
hashing the canonical encodings of each pair, with `none` once a hash is `⊥`. -/
def honestNode (params : Params) (path : Vector Fp 32) (pos : ℕ) (leaf : Fp) : ℕ → Option Fp
  | 0 => some leaf
  | i + 1 => (honestNode params path pos leaf i).bind fun node =>
      if h : i < 32 then
        (Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
          (i2lebsp 10 i ++
            i2lebsp 255 (if pos.testBit i then path[(⟨i, h⟩ : Fin 32)] else node).val ++
            i2lebsp 255 (if pos.testBit i then node else path[(⟨i, h⟩ : Fin 32)]).val)).map
          extract
      else none

/-- The nodes that an honest prover computes, up to a level at which none of its
hashes has been `⊥`, are levels on which the hash is a point. -/
theorem honestNode_levels {params : Params} {path : Vector Fp 32} {pos : ℕ} {leaf : Fp} :
    ∀ (n : ℕ) (r : Fp), honestNode params path pos leaf n = some r →
      ∃ node : ℕ → Fp, node 0 = leaf ∧ node n = r ∧
        ∀ i : Fin 32, i.val < n →
          MerkleLevelDefined params i.val
            (if pos.testBit i.val then path[i] else node i.val)
            (if pos.testBit i.val then node i.val else path[i])
            (node (i.val + 1)) := by
  have lt : ∀ x : Fp, x.val < 2 ^ 255 := fun x =>
    lt_trans (ZMod.val_lt x) (by norm_num [p])
  intro n
  induction n with
  | zero =>
    intro r h
    exact ⟨fun _ => r, (Option.some.inj h).symm, rfl, fun i hi => absurd hi (Nat.not_lt_zero _)⟩
  | succ n ih =>
    intro r h
    rw [honestNode, Option.bind_eq_some_iff] at h
    obtain ⟨m, hm, h⟩ := h
    obtain ⟨node, h0, hn, levels⟩ := ih m hm
    by_cases hlt : n < 32
    · simp only [hlt, ↓reduceDIte, Option.map_eq_some_iff] at h
      obtain ⟨P, hP, rfl⟩ := h
      have old : ∀ j, j ≤ n → Function.update node (n + 1) (extract P) j = node j := fun j hj =>
        Function.update_of_ne (by omega) _ _
      refine ⟨Function.update node (n + 1) (extract P), (old 0 (by omega)).trans h0,
        Function.update_self _ _ _, fun i hi => ?_⟩
      rcases Nat.lt_succ_iff_lt_or_eq.mp hi with hi | hi
      · rw [old i.val (by omega), old (i.val + 1) (by omega)]
        exact levels i hi
      · obtain rfl : i = ⟨n, hlt⟩ := Fin.ext hi
        rw [old n (le_refl n), hn]
        exact ⟨_, _, lt _, lt _, ZMod.natCast_zmod_val _, ZMod.natCast_zmod_val _, P, hP,
          Function.update_self _ _ _⟩
    · simp [hlt] at h

/-- The hash that takes an honest prover from the node at level `i` to the next. -/
def honestStep (params : Params) (path : Vector Fp 32) (pos i : ℕ) (node : Fp) : Option Fp :=
  if h : i < 32 then
    (Sinsemilla.hashToPoint params.sinsemillaS params.merkleCRHQ
      (i2lebsp 10 i ++
        i2lebsp 255 (if pos.testBit i then path[(⟨i, h⟩ : Fin 32)] else node).val ++
        i2lebsp 255 (if pos.testBit i then node else path[(⟨i, h⟩ : Fin 32)]).val)).map
      extract
  else none

/-- The node at level `i + 1` is the step from the node at level `i`. -/
theorem honestNode_succ (params : Params) (path : Vector Fp 32) (pos : ℕ) (leaf : Fp) (i : ℕ) :
    honestNode params path pos leaf (i + 1)
      = (honestNode params path pos leaf i).bind (honestStep params path pos i) := rfl

/-- The nodes of the path that an honest prover computes are `nodes` when the first is
the leaf and each step gives the next. Each step is a hypothesis of its own, so that the
kernel can evaluate the hashes one at a time. -/
theorem honestNode_of_steps {params : Params} {path : Vector Fp 32} {pos : ℕ} {leaf : Fp}
    {nodes : Vector Fp 33} (h0 : nodes[0] = leaf)
    (steps : ∀ i : Fin 32, honestStep params path pos i nodes[i] = some nodes[i.val + 1]) :
    honestNode params path pos leaf 32 = some nodes[32] := by
  have h : ∀ i (hi : i ≤ 32), honestNode params path pos leaf i = some nodes[i] := by
    intro i
    induction i with
    | zero => intro _; rw [h0]; rfl
    | succ i ih =>
      intro hi
      rw [honestNode_succ, ih (by omega), Option.bind_some]
      exact steps ⟨i, by omega⟩
  exact h 32 le_rfl

/-- A path on which no hash that an honest prover computes is `⊥` is a path on which
no hash is `⊥`, to the root that the prover computes. -/
theorem MerklePathDefined.of_honestNode {params : Params} {path : Vector Fp 32} {pos : ℕ}
    {leaf root : Fp} (h : honestNode params path pos leaf 32 = some root) :
    MerklePathDefined params path pos leaf root := by
  obtain ⟨node, h0, h32, levels⟩ := honestNode_levels 32 root h
  exact ⟨node, h0, h32, fun i => levels i i.isLt⟩

/-! ## The axioms the theorems depend on -/

open Halo2.Proofs in
assert_axioms MerklePathDefined.of_honestNode honestNode_of_steps

end Orchard.Proofs.Complete
