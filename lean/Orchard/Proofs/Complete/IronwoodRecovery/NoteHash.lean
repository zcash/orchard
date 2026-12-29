module

public import Orchard.Proofs.Complete.IronwoodRecovery.Nibbles

/-!
# The note hashes of the IronwoodJoinSplit circuit are satisfiable

`noteHashRegion cn cp` is the region of the four shapes `ZIP 2005 BLAKE2b`, which
differ in the advice columns `cn` of the nibbles and `cp` of the packed words. Its
cells are:

- `nib j`, for `j < 336`: the nibbles of the preimage, those of `rseed` then those of
  the 17 words of the note, the low nibble of each byte first;
- `word g`, for `g < 17`: the words of the note, and `pk k` the partial words on the
  way to them (`packAcc`).

`digestRegion dig` is the region of the shape `BLAKE2b-512 digest`, of the digest words
`dig i`, for `i < 8`, of a hash, which nothing in this circuit constrains.

`Namespace.«ZIP 2005 note hash».cells` and its three variants add the regions of the
digests `digPsi` and `digRcm` of the two hashes, and the reductions of the two: the remainder of the first is the words 13 to 16 of the note, and the
remainder of the second is `rs`. `cells_constraints` proves the constraints of each
from the range of the nibbles, the rows of the accumulators (`PackRows`), and the
constraints of the two reductions.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open ReductionChip
open Arithmetic

/-- The region of the shape `BLAKE2b-512 digest`, which constrains nothing, of the words
`dig` of a digest. -/
def digestRegion (dig : ℕ → Fp) : Region Fp where
  advice _ o := dig o.toNat
  fixed _ _ := 0

/-- The region of a shape `ZIP 2005 BLAKE2b`, with its nibbles in advice column `cn`
and its packed words in advice column `cp`. -/
def noteHashRegion (cn cp : ℕ) (nib word pk : ℕ → Fp) : Region Fp where
  advice c o :=
    if c = cn then
      (if o.toNat < 16 then ((o.toNat : ℕ) : Fp)
      else if o.toNat < 352 then nib (o.toNat - 16)
      else nib (64 + 16 * ((o.toNat - 352) / 17) + (15 - (o.toNat - 352) % 17)))
    else if c = cp then packAcc word pk ((o.toNat - 352) / 17) ((o.toNat - 352) % 17)
    else 0
  fixed _ _ := 0

variable {cn cp : ℕ} {nib word pk : ℕ → Fp}

/-- A preimage nibble of the region is a nibble. -/
theorem noteHashRegion_nibble (hnib : ∀ j < 336, Below 16 (nib j)) (o : ℤ)
    (ho : 16 ≤ o ∧ o < 352) :
    Below 16 ((noteHashRegion cn cp nib word pk).advice cn o) := by
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ o)
  simp only [noteHashRegion, ↓reduceIte, Int.toNat_natCast, show ¬n < 16 by omega,
    show n < 352 by omega]
  exact hnib _ (by omega)

/-- A row of an accumulator of the region satisfies the equation of the gate
`pack nibbles into a word`. -/
theorem noteHashRegion_pack (hc : cp ≠ cn) (hp : PackRows 64 nib word pk) (o : ℤ)
    (ho : 352 ≤ o ∧ o < 641 ∧ (o.toNat - 352) % 17 ≠ 16) :
    (noteHashRegion cn cp nib word pk).advice cp o * ((16 : ℕ) : Fp)
      + (noteHashRegion cn cp nib word pk).advice cn o
      - (noteHashRegion cn cp nib word pk).advice cp (o + 1) = 0 := by
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ o)
  have e : ((n : ℤ) + 1).toNat = n + 1 := by omega
  have ho' : (n - 352) % 17 ≠ 16 := by simpa using ho.2.2
  have e1 : (n + 1 - 352) / 17 = (n - 352) / 17 := by omega
  have e2 : (n + 1 - 352) % 17 = (n - 352) % 17 + 1 := by omega
  simp only [noteHashRegion, ↓reduceIte, hc, Int.toNat_natCast, e, e1, e2,
    show ¬n < 16 by omega, show ¬n < 352 by omega]
  exact sub_eq_zero.2 (hp _ _ (by omega)).symm

/-- Lookup 0 on a nibble. -/
theorem lookup0_of_below {r : Region Fp} {o : ℤ} (h : Below 16 (r.advice 14 o)) :
    Lookup.lookup0 r o (enabled [1]) := by
  obtain ⟨f2, f3, f4, hm⟩ := nibble_mem h
  exact ⟨_, f2, f3, f4, hm, by simp [enabled], trivial⟩

/-- Lookup 2 on a nibble. -/
theorem lookup2_of_below {r : Region Fp} {o : ℤ} (h : Below 16 (r.advice 23 o)) :
    Lookup.lookup2 r o (enabled [6]) := by
  obtain ⟨f2, f3, f4, hm⟩ := nibble_mem h
  exact ⟨_, f2, f3, f4, hm, by simp [enabled], trivial⟩

/-- Lookup 4 on a nibble. -/
theorem lookup4_of_below {r : Region Fp} {o : ℤ} (h : Below 16 (r.advice 31 o)) :
    Lookup.lookup4 r o (enabled [11]) := by
  obtain ⟨f2, f3, f4, hm⟩ := nibble_mem h
  exact ⟨_, f2, f3, f4, hm, by simp [enabled], trivial⟩

/-- Lookup 6 on a nibble. -/
theorem lookup6_of_below {r : Region Fp} {o : ℤ} (h : Below 16 (r.advice 39 o)) :
    Lookup.lookup6 r o (enabled [16]) := by
  obtain ⟨f2, f3, f4, hm⟩ := nibble_mem h
  exact ⟨_, f2, f3, f4, hm, by simp [enabled], trivial⟩

-- Each of the copies of the shape is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The region with its nibbles in column 14 has the shape `ZIP 2005 BLAKE2b`. -/
theorem noteHashRegion_shape (hnib : ∀ j < 336, Below 16 (nib j))
    (hp : PackRows 64 nib word pk) :
    Shape.«ZIP 2005 BLAKE2b» (noteHashRegion 14 18 nib word pk) := by
  constructor
  all_goals first
    | exact lookup0_of_below (noteHashRegion_nibble hnib _ (by decide))
    | exact ⟨noteHashRegion_pack (by decide) hp _ (by decide)⟩
    | exact rfl

-- Each of the copies of the shape is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The region with its nibbles in column 31 has the shape `ZIP 2005 BLAKE2b #1`. -/
theorem noteHashRegion_shape1 (hnib : ∀ j < 336, Below 16 (nib j))
    (hp : PackRows 64 nib word pk) :
    Shape.«ZIP 2005 BLAKE2b #1» (noteHashRegion 31 35 nib word pk) := by
  constructor
  all_goals first
    | exact lookup4_of_below (noteHashRegion_nibble hnib _ (by decide))
    | exact ⟨noteHashRegion_pack (by decide) hp _ (by decide)⟩
    | exact rfl

-- Each of the copies of the shape is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The region with its nibbles in column 23 has the shape `ZIP 2005 BLAKE2b #2`. -/
theorem noteHashRegion_shape2 (hnib : ∀ j < 336, Below 16 (nib j))
    (hp : PackRows 64 nib word pk) :
    Shape.«ZIP 2005 BLAKE2b #2» (noteHashRegion 23 27 nib word pk) := by
  constructor
  all_goals first
    | exact lookup2_of_below (noteHashRegion_nibble hnib _ (by decide))
    | exact ⟨noteHashRegion_pack (by decide) hp _ (by decide)⟩
    | exact rfl

-- Each of the copies of the shape is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The region with its nibbles in column 39 has the shape `ZIP 2005 BLAKE2b #3`. -/
theorem noteHashRegion_shape3 (hnib : ∀ j < 336, Below 16 (nib j))
    (hp : PackRows 64 nib word pk) :
    Shape.«ZIP 2005 BLAKE2b #3» (noteHashRegion 39 43 nib word pk) := by
  constructor
  all_goals first
    | exact lookup6_of_below (noteHashRegion_nibble hnib _ (by decide))
    | exact ⟨noteHashRegion_pack (by decide) hp _ (by decide)⟩
    | exact rfl

/-! ## The namespaces

The parameters of the cells of each namespace: the nibbles `nib`, the words `word` of
the note and the partial words `pk`, the digest words `digPsi` and `digRcm`, and the
cells of the two reductions, of `digPsi` modulo the base modulus (the quotient `qp`,
the complement `cp'`, and the carries `kp` and `kp'`; its remainder is the words 13 to
16 of the note) and of `digRcm` modulo the scalar modulus (the quotient `qs`, the
remainder `rs`, the complement `cs`, and the carries `ks` and `ks'`). -/

/-- The cells of `Namespace.«ZIP 2005 note hash»`. -/
def Arithmetic.Namespace.«ZIP 2005 note hash».cells
    (nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp) :
    Namespace.«ZIP 2005 note hash».Cells Fp where
  «ZIP 2005 BLAKE2b» := noteHashRegion 14 18 nib word pk
  «BLAKE2b-512 digest #0» := digestRegion digPsi
  «BLAKE2b-512 digest #1» := digestRegion digRcm
  «Pallas base reduction» := reduceBaseCells digPsi qp (fun i => word (13 + i)) cp' kp kp'
  «bind psi to the committed note» := ⟨fun _ _ => 0, fun _ _ => 0⟩
  «Pallas scalar reduction» := reduceScalarCells digRcm qs rs cs ks ks'

-- Each of the copies of the namespace is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«ZIP 2005 note hash»` satisfy its constraints, when the
preimage nibbles are nibbles, the accumulators pack the nibbles of the note into its words, and
the cells of the two reductions satisfy the constraints of `reduce`. -/
theorem Arithmetic.Namespace.«ZIP 2005 note hash».cells_constraints
    {nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp}
    (hnib : ∀ j < 336, Below 16 (nib j)) (hp : PackRows 64 nib word pk)
    (hpsi : Reduction.Reduce.Constraints digPsi qp (fun i => word (13 + i)) cp'
      (fun i => (baseWords i : Fp)) (fun i => (baseMaxWords i : Fp)) kp kp')
    (hrcm : Reduction.Reduce.Constraints digRcm qs rs cs (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) ks ks') :
    Namespace.«ZIP 2005 note hash».Constraints
      (Namespace.«ZIP 2005 note hash».cells nib word pk digPsi digRcm qp cp' kp kp'
        qs rs cs ks ks') := by
  constructor
  all_goals first
    | exact noteHashRegion_shape hnib hp
    | exact Component.«utilities.reduction.reduce #1».of_constraints hpsi
    | exact Component.«utilities.reduction.reduce».of_constraints hrcm
    | exact ⟨⟩
    | exact rfl

/-- The cells of `Namespace.«ZIP 2005 output note hash»`. -/
def Arithmetic.Namespace.«ZIP 2005 output note hash».cells
    (nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp) :
    Namespace.«ZIP 2005 output note hash».Cells Fp where
  «ZIP 2005 BLAKE2b» := noteHashRegion 31 35 nib word pk
  «BLAKE2b-512 digest #0» := digestRegion digPsi
  «BLAKE2b-512 digest #1» := digestRegion digRcm
  «Pallas base reduction» := reduceBaseCells digPsi qp (fun i => word (13 + i)) cp' kp kp'
  «bind psi to the committed note» := ⟨fun _ _ => 0, fun _ _ => 0⟩
  «Pallas scalar reduction» := reduceScalarCells digRcm qs rs cs ks ks'

-- Each of the copies of the namespace is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«ZIP 2005 output note hash»` satisfy its constraints, when the
preimage nibbles are nibbles, the accumulators pack the nibbles of the note into its words, and
the cells of the two reductions satisfy the constraints of `reduce`. -/
theorem Arithmetic.Namespace.«ZIP 2005 output note hash».cells_constraints
    {nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp}
    (hnib : ∀ j < 336, Below 16 (nib j)) (hp : PackRows 64 nib word pk)
    (hpsi : Reduction.Reduce.Constraints digPsi qp (fun i => word (13 + i)) cp'
      (fun i => (baseWords i : Fp)) (fun i => (baseMaxWords i : Fp)) kp kp')
    (hrcm : Reduction.Reduce.Constraints digRcm qs rs cs (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) ks ks') :
    Namespace.«ZIP 2005 output note hash».Constraints
      (Namespace.«ZIP 2005 output note hash».cells nib word pk digPsi digRcm qp cp' kp kp'
        qs rs cs ks ks') := by
  constructor
  all_goals first
    | exact noteHashRegion_shape1 hnib hp
    | exact Component.«utilities.reduction.reduce #1».of_constraints hpsi
    | exact Component.«utilities.reduction.reduce».of_constraints hrcm
    | exact ⟨⟩
    | exact rfl

/-- The cells of `Namespace.«ZIP 2005 note hash #1»`. -/
def Arithmetic.Namespace.«ZIP 2005 note hash #1».cells
    (nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp) :
    Namespace.«ZIP 2005 note hash #1».Cells Fp where
  «ZIP 2005 BLAKE2b» := noteHashRegion 23 27 nib word pk
  «BLAKE2b-512 digest #0» := digestRegion digPsi
  «BLAKE2b-512 digest #1» := digestRegion digRcm
  «Pallas base reduction» := reduceBaseCells digPsi qp (fun i => word (13 + i)) cp' kp kp'
  «bind psi to the committed note» := ⟨fun _ _ => 0, fun _ _ => 0⟩
  «Pallas scalar reduction» := reduceScalarCells digRcm qs rs cs ks ks'

-- Each of the copies of the namespace is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«ZIP 2005 note hash #1»` satisfy its constraints, when the
preimage nibbles are nibbles, the accumulators pack the nibbles of the note into its words, and
the cells of the two reductions satisfy the constraints of `reduce`. -/
theorem Arithmetic.Namespace.«ZIP 2005 note hash #1».cells_constraints
    {nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp}
    (hnib : ∀ j < 336, Below 16 (nib j)) (hp : PackRows 64 nib word pk)
    (hpsi : Reduction.Reduce.Constraints digPsi qp (fun i => word (13 + i)) cp'
      (fun i => (baseWords i : Fp)) (fun i => (baseMaxWords i : Fp)) kp kp')
    (hrcm : Reduction.Reduce.Constraints digRcm qs rs cs (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) ks ks') :
    Namespace.«ZIP 2005 note hash #1».Constraints
      (Namespace.«ZIP 2005 note hash #1».cells nib word pk digPsi digRcm qp cp' kp kp'
        qs rs cs ks ks') := by
  constructor
  all_goals first
    | exact noteHashRegion_shape2 hnib hp
    | exact Component.«utilities.reduction.reduce #1».of_constraints hpsi
    | exact Component.«utilities.reduction.reduce».of_constraints hrcm
    | exact ⟨⟩
    | exact rfl

/-- The cells of `Namespace.«ZIP 2005 output note hash #1»`. -/
def Arithmetic.Namespace.«ZIP 2005 output note hash #1».cells
    (nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp) :
    Namespace.«ZIP 2005 output note hash #1».Cells Fp where
  «ZIP 2005 BLAKE2b» := noteHashRegion 39 43 nib word pk
  «BLAKE2b-512 digest #0» := digestRegion digPsi
  «BLAKE2b-512 digest #1» := digestRegion digRcm
  «Pallas base reduction» := reduceBaseCells digPsi qp (fun i => word (13 + i)) cp' kp kp'
  «bind psi to the committed note» := ⟨fun _ _ => 0, fun _ _ => 0⟩
  «Pallas scalar reduction» := reduceScalarCells digRcm qs rs cs ks ks'

-- Each of the copies of the namespace is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«ZIP 2005 output note hash #1»` satisfy its constraints, when the
preimage nibbles are nibbles, the accumulators pack the nibbles of the note into its words, and
the cells of the two reductions satisfy the constraints of `reduce`. -/
theorem Arithmetic.Namespace.«ZIP 2005 output note hash #1».cells_constraints
    {nib word pk digPsi digRcm qp cp' kp kp' qs rs cs ks ks' : ℕ → Fp}
    (hnib : ∀ j < 336, Below 16 (nib j)) (hp : PackRows 64 nib word pk)
    (hpsi : Reduction.Reduce.Constraints digPsi qp (fun i => word (13 + i)) cp'
      (fun i => (baseWords i : Fp)) (fun i => (baseMaxWords i : Fp)) kp kp')
    (hrcm : Reduction.Reduce.Constraints digRcm qs rs cs (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) ks ks') :
    Namespace.«ZIP 2005 output note hash #1».Constraints
      (Namespace.«ZIP 2005 output note hash #1».cells nib word pk digPsi digRcm qp cp' kp kp'
        qs rs cs ks ks') := by
  constructor
  all_goals first
    | exact noteHashRegion_shape3 hnib hp
    | exact Component.«utilities.reduction.reduce #1».of_constraints hpsi
    | exact Component.«utilities.reduction.reduce».of_constraints hrcm
    | exact ⟨⟩
    | exact rfl

end Orchard.Circuit.IronwoodRecovery
