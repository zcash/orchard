module

public import Orchard.Proofs.Complete.IronwoodRecovery.NoteHash

/-!
# The key hashes of the IronwoodJoinSplit circuit are satisfiable

The regions of the two shapes that hold the preimages of the hashes of the keys:

- `askNkRegion sk`, of `ZIP 2005 ask and nk PRFs`: the sixteen constant nibbles, and
  the 64 nibbles `sk j` of the spending key, the low nibble of each byte first; and
- `internalRivkRegion enc word pk`, of `ZIP 32 internal rivk`: the sixteen constant
  nibbles, the 192 nibbles `enc j` of the twelve words `word g` that `H^rivk_int`
  hashes, and the partial words `pk k` on the way to them (`packAcc`).

The digest words of each hash are a region `digestRegion` of
`Orchard/Proofs/Complete/IronwoodRecovery/NoteHash.lean`. Nothing in this circuit
constrains a digest word. `Namespace.«legacy key PRFs».cells`
and `Namespace.«internal rivk».cells` add the reduction of each digest, and
`cells_constraints` proves the constraints of each from the range of the nibbles, the
rows of the accumulators (`PackRows`), and the constraints of the reductions.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Utilities
open ReductionChip
open Arithmetic

/-! ## The hashes of the spending key -/

/-- The region of the shape `ZIP 2005 ask and nk PRFs`. -/
def askNkRegion (sk : ℕ → Fp) : Region Fp where
  advice _ o := if o.toNat < 16 then ((o.toNat : ℕ) : Fp) else sk (o.toNat - 16)
  fixed _ _ := 0

/-- A preimage nibble of the region is a nibble. -/
theorem askNkRegion_nibble {sk : ℕ → Fp} (hsk : ∀ j < 64, Below 16 (sk j))
    (o : ℤ) (ho : 16 ≤ o ∧ o < 80) : Below 16 ((askNkRegion sk).advice 14 o) := by
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ o)
  simp only [askNkRegion, ↓reduceIte, Int.toNat_natCast, show ¬n < 16 by omega]
  exact hsk _ (by omega)

/-- The region has the shape `ZIP 2005 ask and nk PRFs`. -/
theorem askNkRegion_shape {sk : ℕ → Fp} (hsk : ∀ j < 64, Below 16 (sk j)) :
    Shape.«ZIP 2005 ask and nk PRFs» (askNkRegion sk) := by
  constructor
  all_goals first
    | exact lookup0_of_below (askNkRegion_nibble hsk _ (by decide))
    | exact rfl

/-- The cells of `Namespace.«legacy key PRFs»`: the nibbles `sk` of the spending key,
the digest words of its three hashes, and the cells of the reduction of each, of
`digAsk` modulo the scalar modulus (the quotient `qa`, the remainder `ra`, the
complement `ca`, and the carries `ka` and `ka'`), of `digNk` modulo the base modulus,
and of `digRivk` modulo the scalar modulus. -/
def Arithmetic.Namespace.«legacy key PRFs».cells
    (sk digAsk digNk digRivk qa ra ca ka ka' qn rn cn kn kn' qr rr cr kr kr' : ℕ → Fp) :
    Namespace.«legacy key PRFs».Cells Fp where
  «ZIP 2005 ask and nk PRFs» := askNkRegion sk
  «BLAKE2b-512 digest #0» := digestRegion digAsk
  «BLAKE2b-512 digest #1» := digestRegion digNk
  «BLAKE2b-512 digest #2» := digestRegion digRivk
  «ask mod Fq» := reduceScalarCells digAsk qa ra ca ka ka'
  «nk mod Fp» := reduceBaseCells digNk qn rn cn kn kn'
  «legacy rivk mod Fq» := reduceScalarCells digRivk qr rr cr kr kr'

-- Each of the copies of the namespace is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The cells of `Namespace.«legacy key PRFs»` satisfy its constraints, when the
nibbles of the spending key are nibbles and the cells of the three reductions satisfy
the constraints of `reduce`. -/
theorem Arithmetic.Namespace.«legacy key PRFs».cells_constraints
    {sk digAsk digNk digRivk qa ra ca ka ka' qn rn cn kn kn' qr rr cr kr kr' : ℕ → Fp}
    (hsk : ∀ j < 64, Below 16 (sk j))
    (hask : Reduction.Reduce.Constraints digAsk qa ra ca (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) ka ka')
    (hnk : Reduction.Reduce.Constraints digNk qn rn cn (fun i => (baseWords i : Fp))
      (fun i => (baseMaxWords i : Fp)) kn kn')
    (hrivk : Reduction.Reduce.Constraints digRivk qr rr cr (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) kr kr') :
    Namespace.«legacy key PRFs».Constraints
      (Namespace.«legacy key PRFs».cells sk digAsk digNk digRivk qa ra ca ka ka' qn rn cn kn kn'
        qr rr cr kr kr') := by
  constructor
  case «ask mod Fq» => exact Component.«utilities.reduction.reduce».of_constraints hask
  case «legacy rivk mod Fq» => exact Component.«utilities.reduction.reduce».of_constraints hrivk
  all_goals first
    | exact askNkRegion_shape hsk
    | exact ⟨⟩
    | exact Component.«utilities.reduction.reduce #1».of_constraints hnk
    | exact rfl

/-! ## The hash of the internal `rivk` -/

/-- The region of the shape `ZIP 32 internal rivk`. -/
def internalRivkRegion (enc word pk : ℕ → Fp) : Region Fp where
  advice c o :=
    if c = 23 then
      (if o.toNat < 16 then ((o.toNat : ℕ) : Fp)
      else if (o.toNat - 16) % 33 < 16 then
        enc (16 * ((o.toNat - 16) / 33) + (o.toNat - 16) % 33)
      else enc (16 * ((o.toNat - 16) / 33) + (31 - (o.toNat - 16) % 33)))
    else packAcc word pk ((o.toNat - 16) / 33) ((o.toNat - 16) % 33 - 16)
  fixed _ _ := 0

variable {enc word pk dig : ℕ → Fp}

/-- An encoded nibble of the region is a nibble. -/
theorem internalRivkRegion_nibble (henc : ∀ j < 192, Below 16 (enc j)) (o : ℤ)
    (ho : 16 ≤ o ∧ o < 412 ∧ (o.toNat - 16) % 33 < 16) :
    Below 16 ((internalRivkRegion enc word pk).advice 23 o) := by
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ o)
  have ho' : (n - 16) % 33 < 16 := by simpa using ho.2.2
  simp only [internalRivkRegion, ↓reduceIte, Int.toNat_natCast, show ¬n < 16 by omega, ho']
  exact henc _ (by omega)

/-- A row of an accumulator of the region satisfies the equation of the gate
`pack nibbles into a word #1`. -/
theorem internalRivkRegion_pack (hp : PackRows 0 enc word pk) (o : ℤ)
    (ho : 16 ≤ o ∧ o < 412 ∧ 16 ≤ (o.toNat - 16) % 33 ∧ (o.toNat - 16) % 33 < 32) :
    (internalRivkRegion enc word pk).advice 27 o * ((16 : ℕ) : Fp)
      + (internalRivkRegion enc word pk).advice 23 o
      - (internalRivkRegion enc word pk).advice 27 (o + 1) = 0 := by
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (by omega : 0 ≤ o)
  have e : ((n : ℤ) + 1).toNat = n + 1 := by omega
  have h1 : 16 ≤ (n - 16) % 33 := by simpa using ho.2.2.1
  have h2 : (n - 16) % 33 < 32 := by simpa using ho.2.2.2
  have e1 : (n + 1 - 16) / 33 = (n - 16) / 33 := by omega
  have e2 : (n + 1 - 16) % 33 - 16 = (n - 16) % 33 - 16 + 1 := by omega
  have e3 : 16 * ((n - 16) / 33) + (31 - (n - 16) % 33)
      = 0 + 16 * ((n - 16) / 33) + (15 - ((n - 16) % 33 - 16)) := by omega
  simp only [internalRivkRegion, ↓reduceIte, Nat.reduceEqDiff, Int.toNat_natCast, e, e1, e2,
    e3, show ¬n < 16 by omega, show ¬(n - 16) % 33 < 16 by omega]
  exact sub_eq_zero.2 (hp _ _ (by omega)).symm

-- Each of the copies of the shape is checked by unfolding both of its cells.
set_option maxHeartbeats 1600000 in
/-- The region has the shape `ZIP 32 internal rivk`. -/
theorem internalRivkRegion_shape (henc : ∀ j < 192, Below 16 (enc j))
    (hp : PackRows 0 enc word pk) :
    Shape.«ZIP 32 internal rivk» (internalRivkRegion enc word pk) := by
  constructor
  all_goals first
    | exact lookup2_of_below (internalRivkRegion_nibble henc _ (by decide))
    | exact ⟨internalRivkRegion_pack hp _ (by decide)⟩
    | exact rfl

/-- The cells of `Namespace.«internal rivk»`: the cells of its region, and the cells
of the reduction of the digest modulo the scalar modulus (the quotient `q`, the
remainder `r`, the complement `c`, and the carries `k` and `k'`). -/
def Arithmetic.Namespace.«internal rivk».cells (enc word pk dig q r c k k' : ℕ → Fp) :
    Namespace.«internal rivk».Cells Fp where
  «ZIP 32 internal rivk» := internalRivkRegion enc word pk
  «BLAKE2b-512 digest» := digestRegion dig
  «internal rivk mod Fq» := reduceScalarCells dig q r c k k'

/-- The cells of `Namespace.«internal rivk»` satisfy its constraints, when the encoded
nibbles are nibbles, the accumulators pack them into the words, and the cells of the
reduction satisfy the constraints of `reduce`. -/
theorem Arithmetic.Namespace.«internal rivk».cells_constraints {q r c k k' : ℕ → Fp}
    (henc : ∀ j < 192, Below 16 (enc j)) (hp : PackRows 0 enc word pk)
    (hred : Reduction.Reduce.Constraints dig q r c (fun i => (scalarWords i : Fp))
      (fun i => (scalarMaxWords i : Fp)) k k') :
    Namespace.«internal rivk».Constraints
      (Namespace.«internal rivk».cells enc word pk dig q r c k k') := by
  constructor
  all_goals first
    | exact internalRivkRegion_shape henc hp
    | exact ⟨⟩
    | exact Component.«utilities.reduction.reduce».of_constraints hred
    | exact rfl

end Orchard.Circuit.IronwoodRecovery
