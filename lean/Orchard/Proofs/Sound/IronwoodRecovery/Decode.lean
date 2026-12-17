module

import Mathlib.Tactic.IntervalCases
public import Orchard.Proofs.Sound.IronwoodRecovery.Ecc
public import Orchard.Proofs.Sound.IronwoodRecovery.Hashes
public import Orchard.Proofs.Sound.IronwoodRecovery.Mux
public import Orchard.Proofs.Sound.IronwoodRecovery.Reduction

/-!
# From constrained cells to a typed auxiliary input

The circuit holds a byte sequence as nibbles, a scope as a bit, a point as two field
elements, and a value as a 64-bit word. `WellTyped` says that the declared witnesses
are such cells, `wellTyped` proves it of an assignment that satisfies the circuit and
whose BLAKE2b calls the binary circuit binds, and `exists_aux` shows that well-typed
witnesses hold an auxiliary input, with any paths and positions. `View.Decodes.unique`
shows that they hold no other with those paths and positions.

Each part of `WellTyped` is from a constraint on the cells:

- the nibbles of `sk` and of each `rseed` are copied into the input column of a BLAKE2b
  call, to each cell of which the binary circuit binds four bits;
- `internal` is the choice of a `mux`, which is a bit;
- each `g_d^old` is a region of `witness_point_non_id`;
- each `g_d^new` and `pk_d^new` is a region of `witness_point`, and the `y`-coordinate
  of `g_d^new` is nonzero; and
- each value is a word that its hash region packs from sixteen nibbles of a call.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- The declared witnesses are cells of the types of an auxiliary input. -/
structure WellTyped (v : View) : Prop where
  sk : ∃ b : Vector Bool 256, Nibbles b v.witness.«sk»
  rseedOld : ∀ i : Fin 2, ∃ b : Vector Bool 256, Nibbles b (v.input i).rseed
  internal : ∀ i : Fin 2, ∃ b : Bool, (v.input i).internal = if b then 1 else 0
  gdOld : ∀ i : Fin 2, ∃ G : PointStar, (v.input i).gd = coords G
  vOld : ∀ i : Fin 2, ∃ n : Fin (2 ^ 64), (v.input i).v = ((n.val : ℕ) : Fp)
  gdNew : ∀ j : Fin 2, ∃ G : PointStar, (v.output j).gd = coords G
  pkdNew : ∀ j : Fin 2, ∃ P : Point, (v.output j).pkd = coords P
  vNew : ∀ j : Fin 2, ∃ n : Fin (2 ^ 64), (v.output j).v = ((n.val : ℕ) : Fp)
  rseedNew : ∀ j : Fin 2, ∃ b : Vector Bool 256, Nibbles b (v.output j).rseed

/-- A vector of two elements, from a function of the index. -/
theorem exists_pair {α : Type} {P : Fin 2 → α → Prop} (h : ∀ i, ∃ a, P i a) :
    ∃ v : Vector α 2, ∀ i : Fin 2, P i v[i] := by
  obtain ⟨a, ha⟩ := h 0
  obtain ⟨b, hb⟩ := h 1
  refine ⟨#v[a, b], fun i => ?_⟩
  fin_cases i
  · exact ha
  · exact hb

/-- Well-typed witnesses hold an auxiliary input, with any paths and positions. -/
theorem exists_aux {v : View} (h : WellTyped v) (path : Vector (Vector MerkleRehash 32) 2)
    (pos : Vector (Fin (2 ^ 32)) 2) :
    ∃ aux : JoinSplitAuxiliaryInput, v.Decodes aux ∧ aux.path = path ∧ aux.pos = pos := by
  obtain ⟨sk, hsk⟩ := h.sk
  obtain ⟨rseedOld, h1⟩ := exists_pair h.rseedOld
  obtain ⟨internal, h2⟩ := exists_pair h.internal
  obtain ⟨gdOld, h3⟩ := exists_pair h.gdOld
  obtain ⟨vOld, h4⟩ := exists_pair h.vOld
  obtain ⟨gdNew, h5⟩ := exists_pair h.gdNew
  obtain ⟨pkdNew, h6⟩ := exists_pair h.pkdNew
  obtain ⟨vNew, h7⟩ := exists_pair h.vNew
  obtain ⟨rseedNew, h8⟩ := exists_pair h.rseedNew
  let aux : JoinSplitAuxiliaryInput :=
    { sk := sk, path := path, pos := pos, internal := internal, rseedOld := rseedOld,
      gdOld := gdOld, vOld := vOld, rhoOld := #v[(v.input 0).rho, (v.input 1).rho],
      gdNew := gdNew, pkdNew := pkdNew, vNew := vNew, rseedNew := rseedNew }
  have dec : v.Decodes aux :=
    { sk := hsk, rseedOld := h1, internal := h2, gdOld := h3, vOld := h4,
      rhoOld := fun i => by fin_cases i <;> rfl,
      gdNew := h5, pkdNew := h6, vNew := h7, rseedNew := h8 }
  exact ⟨aux, dec, rfl, rfl⟩

/-! ## Uniqueness -/

/-- Cells hold the nibbles of at most one byte sequence. -/
theorem Nibbles.unique {b b' : Vector Bool 256} {cells : Vector Fp 64} (h : Nibbles b cells)
    (h' : Nibbles b' cells) : b = b' := by
  have e : b.toList = b'.toList := by
    rw [← nibbleBits_chunk 64 (L := b.toList) (by simp),
      ← nibbleBits_chunk 64 (L := b'.toList) (by simp)]
    exact nibbleBits_congr fun k hk =>
      nibble_cast_inj (chunk_lt _ k) (chunk_lt _ k) ((h ⟨k, hk⟩).symm.trans (h' ⟨k, hk⟩))
  exact Vector.toList_inj.1 e

theorem pair_ext {α : Type} {a b : Vector α 2} (h : ∀ i : Fin 2, a[i] = b[i]) : a = b :=
  Vector.ext fun i hi => h ⟨i, hi⟩

theorem value_inj {a b : Fin (2 ^ 64)} (h : ((a.val : ℕ) : Fp) = ((b.val : ℕ) : Fp)) : a = b :=
  Fin.ext (natCast_inj_of_lt (lt_trans a.isLt (by norm_num [p]))
    (lt_trans b.isLt (by norm_num [p])) h)

/-- Declared witnesses hold at most one auxiliary input with given paths and
positions. -/
theorem View.Decodes.unique {v : View} {aux aux' : JoinSplitAuxiliaryInput}
    (h : v.Decodes aux) (h' : v.Decodes aux') (hpath : aux.path = aux'.path)
    (hpos : aux.pos = aux'.pos) : aux = aux' := by
  obtain ⟨sk, path, pos, internal, rseedOld, gdOld, vOld, rhoOld, gdNew, pkdNew, vNew,
    rseedNew⟩ := aux
  obtain ⟨sk', path', pos', internal', rseedOld', gdOld', vOld', rhoOld', gdNew', pkdNew',
    vNew', rseedNew'⟩ := aux'
  obtain rfl : sk = sk' := h.sk.unique h'.sk
  obtain rfl : path = path' := hpath
  obtain rfl : pos = pos' := hpos
  obtain rfl : internal = internal' := pair_ext fun i => by
    have e := (h.internal i).symm.trans (h'.internal i)
    revert e
    cases (internal[i]) <;> cases (internal'[i]) <;> simp
  obtain rfl : rseedOld = rseedOld' := pair_ext fun i => (h.rseedOld i).unique (h'.rseedOld i)
  obtain rfl : gdOld = gdOld' := pair_ext fun i =>
    Subtype.ext (coords_injective ((h.gdOld i).symm.trans (h'.gdOld i)))
  obtain rfl : vOld = vOld' := pair_ext fun i => value_inj ((h.vOld i).symm.trans (h'.vOld i))
  obtain rfl : rhoOld = rhoOld' := pair_ext fun i => (h.rhoOld i).symm.trans (h'.rhoOld i)
  obtain rfl : gdNew = gdNew' := pair_ext fun j =>
    Subtype.ext (coords_injective ((h.gdNew j).symm.trans (h'.gdNew j)))
  obtain rfl : pkdNew = pkdNew' := pair_ext fun j =>
    coords_injective ((h.pkdNew j).symm.trans (h'.pkdNew j))
  obtain rfl : vNew = vNew' := pair_ext fun j => value_inj ((h.vNew j).symm.trans (h'.vNew j))
  obtain rfl : rseedNew = rseedNew' := pair_ext fun j => (h.rseedNew j).unique (h'.rseedNew j)
  rfl

/-! ## The witnesses of the circuit -/

variable {c : IronwoodJoinSplit.Cells Fp} {instances : ℕ → ℕ → Fp}

/-- A cell that is `0` or `1` holds a bit. -/
theorem exists_bool {x : Fp} (h : x = 0 ∨ x = 1) : ∃ b : Bool, x = if b then 1 else 0 := by
  rcases h with rfl | rfl
  · exact ⟨false, by simp⟩
  · exact ⟨true, by simp⟩

/-- The cells of a point whose `y`-coordinate is nonzero hold a point other than the
identity. -/
theorem exists_pointStar {x y : Fp} (h : ∃ P : Point, coords P = (x, y)) (hy : y ≠ 0) :
    ∃ G : PointStar, (x, y) = coords G := by
  obtain ⟨P, e⟩ := h
  refine ⟨⟨P, ?_⟩, e.symm⟩
  rintro rfl
  rw [coords_zero] at e
  exact hy (congrArg Prod.snd e).symm

set_option maxRecDepth 8000 in
/-- The declared witnesses of an assignment that satisfies the circuit, and whose
BLAKE2b calls the binary circuit binds, are well typed. -/
theorem wellTyped (hc : IronwoodJoinSplit c instances) (hb : Blake2bBindings c) :
    WellTyped (view c instances) := by
  refine ⟨?_, fun i => ?_, fun i => ?_, fun i => ?_, fun i => ?_, fun j => ?_, fun j => ?_,
    fun j => ?_, fun j => ?_⟩
  · obtain ⟨nib, hn, -⟩ := hb.ask
    have wir := hc.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs».wiring
    refine exists_nibbles fun k => ⟨nib k, (hn k (by omega)).1, ?_⟩
    have e : (view c instances).witness.«sk»[k]
        = c.«shared keys».«legacy key PRFs».«ZIP 2005 ask and nk PRFs».advice 14
          (16 + (k.val : ℤ)) := by
      fin_cases k <;> rfl
    rw [e, ← wir.askSeed k k.isLt]
    exact (hn k (by omega)).2
  · fin_cases i
    · exact hc.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.exists_seed hb.input1
        (rseed := (view c instances).input1.rseed) fun k => by fin_cases k <;> rfl
    · exact hc.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.exists_seed hb.input2
        (rseed := (view c instances).input2.rseed) fun k => by fin_cases k <;> rfl
  · fin_cases i
    · exact exists_bool (by
        rcases hc.«input 0».«select input ivk».contract with ⟨h, -⟩ | ⟨h, -⟩
        · exact Or.inl (hc.«input 0».«select input ivk / copy choice».symm.trans h)
        · exact Or.inr (hc.«input 0».«select input ivk / copy choice».symm.trans h))
    · exact exists_bool (by
        rcases hc.«input 1».«select input ivk».contract with ⟨h, -⟩ | ⟨h, -⟩
        · exact Or.inl (hc.«input 1».«select input ivk / copy choice».symm.trans h)
        · exact Or.inr (hc.«input 1».«select input ivk / copy choice».symm.trans h))
  · fin_cases i
    · obtain ⟨P, hP, e⟩ := hc.«input 0».«diversified base».exists_point
      exact ⟨⟨P, hP⟩, e.symm⟩
    · obtain ⟨P, hP, e⟩ := hc.«input 1».«diversified base».exists_point
      exact ⟨⟨P, hP⟩, e.symm⟩
  · fin_cases i
    · obtain ⟨n, hn, e⟩ := hc.«input 0».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.word_lt
        hb.input1 (i := 8) (by norm_num)
      exact ⟨⟨n, hn⟩, e⟩
    · obtain ⟨n, hn, e⟩ := hc.«input 1».«ZIP 2005 note hash».«ZIP 2005 BLAKE2b».wiring.word_lt
        hb.input2 (i := 8) (by norm_num)
      exact ⟨⟨n, hn⟩, e⟩
  · fin_cases j
    · exact exists_pointStar hc.«output 0».«output gd».exists_point (fun h =>
        hc.«output 0».«nonidentity gd».ne_zero (hc.«output 0».«nonidentity gd / original».trans h))
    · exact exists_pointStar hc.«output 1».«output gd».exists_point (fun h =>
        hc.«output 1».«nonidentity gd».ne_zero (hc.«output 1».«nonidentity gd / original».trans h))
  · fin_cases j
    · obtain ⟨P, e⟩ := hc.«output 0».«output pkd».exists_point
      exact ⟨P, e.symm⟩
    · obtain ⟨P, e⟩ := hc.«output 1».«output pkd».exists_point
      exact ⟨P, e.symm⟩
  · fin_cases j
    · obtain ⟨n, hn, e⟩ :=
        hc.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.word_lt hb.output1
          (i := 8) (by norm_num)
      exact ⟨⟨n, hn⟩, e⟩
    · obtain ⟨n, hn, e⟩ :=
        hc.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.word_lt hb.output2
          (i := 8) (by norm_num)
      exact ⟨⟨n, hn⟩, e⟩
  · fin_cases j
    · exact hc.«output 0».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.exists_seed
        hb.output1 (rseed := (view c instances).output1.rseed) fun k => by fin_cases k <;> rfl
    · exact hc.«output 1».«ZIP 2005 output note hash».«ZIP 2005 BLAKE2b».wiring.exists_seed
        hb.output2 (rseed := (view c instances).output2.rseed) fun k => by fin_cases k <;> rfl

end Orchard.Circuit.IronwoodRecovery
