module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.IronwoodRecovery.NoteCommit
public import Orchard.Proofs.Sound.IronwoodRecovery.Ecc
public import Orchard.Proofs.Sound.IronwoodRecovery.Mul
public import Orchard.Proofs.Sound.IronwoodRecovery.Mux
public import Orchard.Proofs.Sound.IronwoodRecovery.Poseidon

/-!
# The inputs of the IronwoodJoinSplit circuit

`InputFacts` is what the namespace of one input establishes of its declared values,
and `input1_facts` and `input2_facts` prove it of each input. The two namespaces differ
in the shape of their hash region alone, so the two proofs read the same.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.CompleteCurve
open Halo2.Gadgets.Utilities Orchard.Spec

/-- Limbs of the same cells are equal. -/
theorem Reduction.Limbs.unique {n : ℕ} {x : ℕ → Fp} {w w' : ℕ → ℕ} (h : Reduction.Limbs n x w)
    (h' : Reduction.Limbs n x w') : ∀ i < n, w i = w' i := by
  intro i hi
  have p64 : 2 ^ 64 < p := by norm_num [p]
  exact natCast_inj_of_lt (lt_trans (h i hi).2 p64) (lt_trans (h' i hi).2 p64)
    ((h i hi).1.symm.trans (h' i hi).1)

/-- The value of limbs depends on the limbs it counts alone. -/
theorem value_congr {n : ℕ} {w w' : ℕ → ℕ} (h : ∀ i < n, w i = w' i) :
    Reduction.value n w = Reduction.value n w' :=
  Finset.sum_congr rfl fun i hi => by rw [h i (Finset.mem_range.1 hi)]

/-- The low 255 bits of limbs whose value is below the base modulus are its bits. -/
theorem ofBits_limbBit_of_lt {w : ℕ → ℕ} (hw : ∀ i < 4, w i < 2 ^ 64)
    (hv : Reduction.value 4 w < p) :
    Reduction.Bits.ofBits 255 (limbBit w) = Reduction.value 4 w := by
  have e := ofBits_limbBit 4 hw
  rw [show 64 * 4 = 255 + 1 from rfl, Reduction.Bits.ofBits_succ,
    ← testBit_value 4 hw (by norm_num : 255 < 64 * 4),
    Nat.testBit_lt_two_pow (lt_trans hv (by norm_num [p]))] at e
  simpa using e

/-- What the namespace of an input establishes of its declared values `iv`, for the
generators `S`, `Q`, and `R` of `NoteCommit`, the nullifier base `K`, the keys `nk`,
`ivkExt`, and `ivkInt`, and the anchor. -/
structure InputFacts (S : ℕ → Point) (Q R K : Point) (nk ivkExt ivkInt : Fp) (anchor : Fp × Fp)
    (iv : InputValues) : Prop where
  /-- The encoding of the note is limbs `w`: its bits are those of the encodings of
  `g_d` and of `pk_d`, the value, `ρ`, and `ψ`; `ρ` is canonical; `ψ` and `rcm` are the
  reductions of their hashes; and `cm` is the commitment to the note with `rcm`. -/
  note : ∃ w : ℕ → ℕ, Reduction.Limbs 17 (cellsOf iv.noterepr) w
    ∧ (∀ k < 1088, limbBit w k = noteBit iv.gd iv.pkd (w 8)
      (Reduction.value 4 fun i => w (9 + i)) (Reduction.value 4 fun i => w (13 + i)) k)
    ∧ iv.v = ((w 8 : ℕ) : Fp)
    ∧ Reduction.value 4 (fun i => w (9 + i)) < p
    ∧ iv.rho = ((Reduction.value 4 (fun i => w (9 + i)) : ℕ) : Fp)
    ∧ (∀ hash : ℕ, IsBLAKE2bHash iv.psiHash hash →
      Reduction.value 4 (fun i => w (13 + i)) = hash % p)
    ∧ iv.psi = ((Reduction.value 4 (fun i => w (13 + i)) : ℕ) : Fp)
    ∧ (∀ hash : ℕ, IsBLAKE2bHash iv.rcmHash hash → IsLimbs iv.rcm (hash % q))
    ∧ ∀ rcm : ℕ, IsLimbs iv.rcm rcm → ∃ P : Point, Sinsemilla.commit S Q R rcm
        ((List.range 1086).map fun m => limbBit w (noteIndex m)) = some P ∧ iv.cm = coords P
  /-- `ivk` is the key of the scope that `internal` selects. -/
  ivk : ∀ b : Bool, iv.internal = (if b then 1 else 0) →
    iv.ivk = if b then ivkInt else ivkExt
  /-- `pk_d = [ivk] g_d`. -/
  pkd : ∀ G : Point, G ≠ 0 → iv.gd = coords G → iv.pkd = coords (iv.ivk.val • G)
  /-- The nullifier. -/
  nullifier : ∀ CM : Point, iv.cm = coords CM →
    iv.nf = (coords ((Poseidon.hash nk iv.rho + iv.psi).val • K + CM)).1
  /-- The value is zero, or the root is the anchor. -/
  root : iv.v = 0 ∨ iv.root = anchor

variable {c : IronwoodJoinSplit.Cells Fp} {instances : ℕ → ℕ → Fp}

set_option maxHeartbeats 1600000 in
/-- What the namespace `input 0` establishes of the declared values of its input. -/
theorem input1_facts {S : ℕ → Point} {Q R K : Point}
    (tbl : SinsemillaHash.GeneratorTable S generators) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0)
    (tableR : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    (hK : K ≠ 0)
    (tableK : Multiply.WindowTable 63 K (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #3».table))
    (order : ∀ P : Point, q • P = 0)
    (h : Namespace.«input 0».Constraints c.«input 0» instances) {nk ivkExt ivkInt : Fp}
    (hnk : Cell.«add input for domain ConstantLength<2>».«load input_0»
      c.«input 0».«Orchard nullifier PRF».«Poseidon hash».«add input for domain ConstantLength<2>»
        = nk)
    (hext : Cell.«mux».«copy left» c.«input 0».«select input ivk» = ivkExt)
    (hint : Cell.«mux».«copy right» c.«input 0».«select input ivk» = ivkInt) :
    InputFacts S Q R K nk ivkExt ivkInt (instances 0 0, instances 0 1)
      (view c instances).input1 := by
  let n := c.«input 0»
  have hh := h.«ZIP 2005 note hash»
  have hc := h.«legacy note commitment»
  obtain ⟨w, hw⟩ := Reduction.exists_limbs hc.«encoded V3 note».below
  have hwn : Reduction.Limbs 17 (cellsOf (view c instances).input1.noterepr) w := by
    intro i hi
    have := hw i hi
    interval_cases i
    exacts [⟨(h.«legacy note commitment / encoded V3 note / limb»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #1»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #2»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #3»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #4»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #5»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #6»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #7»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #8»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #9»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #10»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #11»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #12»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #13»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #14»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #15»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #16»).symm.trans this.1, this.2⟩]
  have lt : ∀ i < 17, w i < 2 ^ 64 := fun i hi => (hw i hi).2
  -- The encodings of the two points.
  have cgd : ∀ k < 255, ReductionChip.bit n.«bind gd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit n.«legacy note commitment».«encoded V3 note» ((8 * ((0 + k) / 64) : ℕ) :
          ℤ)
        ((0 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind gd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind gd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have cpkd : ∀ k < 255, ReductionChip.bit n.«bind pkd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit n.«legacy note commitment».«encoded V3 note» ((8 * ((256 + k) / 64) : ℕ) :
          ℤ)
        ((256 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind pkd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind pkd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have gb := h.«bind gd».«point bits».bits
  rw [show
      n.«bind gd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      50 0 = (view c instances).input1.gd.1 from
    h.«bind gd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show n.«bind gd».«point bits».«canonical y».«bind canonical base field limbs».advice 50 0
      = (view c instances).input1.gd.2 from
    h.«bind gd / point bits / canonical y / bind canonical base field limbs / base field value»] at gb
  have pb := h.«bind pkd».«point bits».bits
  rw [show
      n.«bind pkd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      50 0 = (view c instances).input1.pkd.1 from
    h.«bind pkd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show n.«bind pkd».«point bits».«canonical y».«bind canonical base field limbs».advice 50 0
      = (view c instances).input1.pkd.2 from
    h.«bind pkd / point bits / canonical y / bind canonical base field limbs / base field value»] at pb
  have eb := hc.«encoded V3 note».limbBits hw
  have nb := noteBit_of_limbs lt
    (gd := (view c instances).input1.gd) (pkd := (view c instances).input1.pkd)
    (fun k hk => bool_of_cast_eq (((eb k (by omega)).symm.trans
      ((by simpa using (cgd k hk).symm) : _ = _)).trans (gb.1 k (by omega))))
    (bool_of_cast_eq (((eb 255 (by omega)).symm.trans
      h.«bind gd / point bits / y parity / decomposition bit».symm).trans gb.2))
    (fun k hk => bool_of_cast_eq (((eb (256 + k) (by omega)).symm.trans (cpkd k hk).symm).trans
      (pb.1 k (by omega))))
    (bool_of_cast_eq (((eb 511 (by omega)).symm.trans
      h.«bind pkd / point bits / y parity / decomposition bit».symm).trans pb.2))
  have w9 : Reduction.Limbs 4 (fun i => c.«input 0».«rho».advice (45 + i) 0) (fun i => w (9 + i)) :=
      by
    intro i hi
    have := hw (9 + i) (by omega)
    interval_cases i
    exacts [⟨(h.«rho / limb»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«rho / limb #1»).trans
          ((h.«legacy note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«rho / limb #2»).trans
          ((h.«legacy note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«rho / limb #3»).trans
          ((h.«legacy note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
  have w13r : Reduction.Limbs 4 (fun i =>
      c.«input 0».«ZIP 2005 note hash».«Pallas base reduction».«utilities.reduction.witness_words #1».advice
      50 ((8 * i : ℕ) : ℤ)) (fun i => w (13 + i)) := by
    intro i hi
    have := hw (13 + i) (by omega)
    interval_cases i
    exacts [⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #13»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #1»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #14»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #2»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #15»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #3»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #16»).symm.trans this.1), this.2⟩]
  refine ⟨⟨w, hwn, nb, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩, ?_, ?_, ?_, ?_⟩
  · exact (h.«legacy note commitment / encoded V3 note / limb #8»).symm.trans (hw 8 (by norm_num)).1
  · obtain ⟨wr, hwr, hlt⟩ := Component.«utilities.reduction.require_base_words».contract
      h.«canonical rho» (by
        intro i hi
        interval_cases i
        exacts [(h.«canonical rho / range-check base words / limb»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand»).symm,
      (h.«canonical rho / range-check base words / limb #1»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand #1»).symm,
      (h.«canonical rho / range-check base words / limb #2»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand #2»).symm,
      (h.«canonical rho / range-check base words / limb #3»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand #3»).symm])
    have hw9' : Reduction.Limbs 4
        (fun i => c.«input 0».«canonical rho».«canonical base words».«integer equality».advice 45 i)
        (fun i => w (9 + i)) := by
      intro i hi
      have := hw (9 + i) (by omega)
      interval_cases i
      exacts [⟨(h.«canonical rho / canonical base words / integer equality / multiplicand»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical rho / canonical base words / integer equality / multiplicand #1»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical rho / canonical base words / integer equality / multiplicand #2»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical rho / canonical base words / integer equality / multiplicand #3»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
    exact value_congr (hwr.unique hw9') ▸ hlt
  · exact h.«rho».contract _ w9
  · intro hash hp
    obtain ⟨wp, hwp, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce #1».contract hh.«Pallas base reduction»)
      (cells := (view c instances).input1.psiHash) (by
        intro i hi
        interval_cases i
        exacts
            [hh.«Pallas base reduction / quotient and remainder / integer equality / target limb»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #1»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #2»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #3»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #4»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #5»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #6»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #7»]) hp
    rw [← e]
    exact value_congr (w13r.unique hwp)
  · refine h.«psi».contract _ fun i hi => ?_
    have := w13r i hi
    interval_cases i
    exacts [⟨(h.«psi / limb»).trans this.1, this.2⟩,
      ⟨(h.«psi / limb #1»).trans this.1, this.2⟩,
      ⟨(h.«psi / limb #2»).trans this.1, this.2⟩,
      ⟨(h.«psi / limb #3»).trans this.1, this.2⟩]
  · intro hash hp
    obtain ⟨wr, hwr, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce».contract hh.«Pallas scalar reduction»)
      (cells := (view c instances).input1.rcmHash) (by
        intro i hi
        interval_cases i
        exacts
            [hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #1»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #2»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #3»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #4»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #5»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #6»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #7»])
            hp
    refine ⟨wr, fun i hi => ?_, e⟩
    have := hwr i hi
    interval_cases i <;> exact this
  · rintro rcm ⟨wr, hwr, rfl⟩
    refine hc.commit tbl hQ hq hR (order R) tableR hw fun i hi => ?_
    have := hwr i hi
    interval_cases i
    exacts [⟨(h.«legacy note commitment / derived blinder bits / limb»).trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / derived blinder bits / limb #1»).trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / derived blinder bits / limb #2»).trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / derived blinder bits / limb #3»).trans this.1, this.2⟩]
  · intro b hb
    have m := Shape.«mux».contract h.«select input ivk»
    rw [h.«select input ivk / copy choice», hext, hint] at m
    have one : (1 : Fp) ≠ 0 := one_ne_zero
    change (view c instances).input1.internal = (if b then 1 else 0) at hb
    change ((view c instances).input1.internal = 0 ∧ (view c instances).input1.ivk = ivkExt)
      ∨ ((view c instances).input1.internal = 1 ∧ (view c instances).input1.ivk = ivkInt) at m
    rcases m with ⟨e0, e⟩ | ⟨e1, e⟩ <;> cases b <;> simp_all
  · intro G hG hg
    exact Component.«ecc.mul».anchored_contract h.«[ivk] gd»
      h.«[ivk] gd / overflow check / overflow check / copy original alpha»
      (VarMul.baseCells_anchored h.«[ivk] gd / variable-base scalar mul / x»
        h.«[ivk] gd / variable-base scalar mul / y»
        h.«[ivk] gd / variable-base scalar mul / x #1»
        h.«[ivk] gd / variable-base scalar mul / y #1»
        h.«[ivk] gd / variable-base scalar mul / x_p»
        h.«[ivk] gd / variable-base scalar mul / y_p»
        h.«[ivk] gd / variable-base scalar mul / x #2»
        h.«[ivk] gd / variable-base scalar mul / Copy `base.y`»
        h.«[ivk] gd / variable-base scalar mul / x #6»
        h.«[ivk] gd / variable-base scalar mul / Copy `base.y` #1»
        h.«[ivk] gd / variable-base scalar mul / x #10»
        h.«[ivk] gd / variable-base scalar mul / Copy `base.y` #2»
        h.«[ivk] gd / variable-base scalar mul / copy base_x»
        h.«[ivk] gd / variable-base scalar mul / copy base_y») G hG (order G) hg
  · intro CM hcm
    have hp := h.«Orchard nullifier PRF»
    have ph := Component.«poseidon.hash».contract hp.«Poseidon initialization» hp.«Poseidon hash»
      hp.«Poseidon hash / add input for domain ConstantLength<2> / load state_0»
      hp.«Poseidon hash / add input for domain ConstantLength<2> / load state_1»
      hp.«Poseidon hash / add input for domain ConstantLength<2> / load state_2»
    rw [hnk,
        h.«Orchard nullifier PRF / Poseidon hash / add input for domain ConstantLength<2> / load input_1»]
      at ph
    have add := h.«nullifier scalar».«Field element addition: c = a + b @ 0».«constraint»
    have hs : c.«input 0».«nullifier scalar».advice 6 0
        = Poseidon.hash nk (view c instances).input1.rho + (view c instances).input1.psi := by
      have a : c.«input 0».«nullifier scalar».advice 7 0
          = Poseidon.hash nk (view c instances).input1.rho :=
        (h.«nullifier scalar / copy a»).trans ph
      have b : c.«input 0».«nullifier scalar».advice 8 0 = (view c instances).input1.psi :=
        h.«nullifier scalar / copy b»
      rw [← a, ← b]
      linear_combination -add
    have hb := h.«nullifier bits»
    obtain ⟨ws, hws, es⟩ :=
      Component.«utilities.reduction.base_words».contract hb.«canonical base encoding»
    rw [show
        c.«input 0».«nullifier bits».«canonical base encoding».«bind canonical base field limbs».advice
        50 0 = c.«input 0».«nullifier scalar».advice 6 0 from
      h.«nullifier bits / canonical base encoding / bind canonical base field limbs / base field value»,
      hs] at es
    have hbl : Reduction.Limbs 4
        (fun i => c.«input 0».«nullifier bits».«base bits».advice 50 ((8 * i : ℕ) : ℤ)) ws := by
      intro i hi
      have := hws i hi
      interval_cases i
      exacts [⟨(hb.«base bits / limb»).trans this.1, this.2⟩,
      ⟨(hb.«base bits / limb #1»).trans this.1, this.2⟩,
      ⟨(hb.«base bits / limb #2»).trans this.1, this.2⟩,
      ⟨(hb.«base bits / limb #3»).trans this.1, this.2⟩]
    have kb : ∀ i < 255, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #3».win
          c.«input 0».«nullifier fixed base» (i / 4)) (i % 4)
        = ReductionChip.bit c.«input 0».«nullifier bits».«base bits» ((8 * (i / 64) : ℕ) : ℤ) (i %
            64) := by
      have e : ∀ v < 63, ∀ j < 4, CompleteCurveChip.bits
            (Component.«ecc.complete_curve.multiply #3».win c.«input 0».«nullifier fixed base» v) j
          = ReductionChip.bit c.«input 0».«nullifier bits».«base bits» ((8 * ((4 * v + j) / 64) : ℕ)
              : ℤ)
            ((4 * v + j) % 64) := by
        intro v hv
        interval_cases v
        each_field b0 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit",
        b1 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit #3" =>
          intro j hj
          interval_cases j
          exacts [b0, b1, b2, b3]
      have e' : ∀ j < 3, CompleteCurveChip.bits
            (Component.«ecc.complete_curve.multiply #3».win c.«input 0».«nullifier fixed base» 63) j
          = ReductionChip.bit c.«input 0».«nullifier bits».«base bits» ((8 * ((252 + j) / 64) : ℕ) :
              ℤ)
            ((252 + j) % 64) := by
        intro j hj
        interval_cases j
        exacts [h.«nullifier fixed base / select fixed-base window #63 / scalar bit»,
          h.«nullifier fixed base / select fixed-base window #63 / scalar bit #1»,
          h.«nullifier fixed base / select fixed-base window #63 / scalar bit #2»]
      intro i hi
      by_cases h252 : i < 252
      · have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
        rwa [Nat.div_add_mod] at this
      · obtain ⟨j, rfl⟩ : ∃ j, i = 252 + j := ⟨i - 252, by omega⟩
        rw [show (252 + j) / 4 = 63 by omega, show (252 + j) % 4 = j by omega]
        exact e' j (by omega)
    have m := Component.«ecc.complete_curve.multiply #3».Constraints.contract hK (order K) tableK
      h.«nullifier fixed base» (limbBit ws)
      fun i hi => (kb i hi).trans (hb.«base bits».limbBits hbl i (by omega))
    rw [ofBits_limbBit_of_lt (fun i hi => (hws i hi).2) (es ▸ ZMod.val_lt _), es] at m
    obtain ⟨P, P', e1, e2, e3⟩ := Shape.«complete point addition».contract h.«Orchard nullifier»
    rw [h.«Orchard nullifier / x», h.«Orchard nullifier / y»] at e1
    rw [h.«Orchard nullifier / x #1», h.«Orchard nullifier / y #1»] at e2
    obtain rfl : CM = P := coords_injective (hcm.symm.trans e1)
    obtain rfl := coords_injective (m.symm.trans e2)
    rw [add_comm]
    exact (h.«Orchard nullifier / sum x»).symm.trans (congrArg Prod.fst e3)
  · have hr := h.«recovery root»
    have g0 :=
        hr.«bind nonzero input root to anchor».«nonzero input root equals anchor @ 0».«constraint»
    have g1 :=
        hr.«bind nonzero input root to anchor».«nonzero input root equals anchor @ 1».«constraint»
    rw [show c.«input 0».«recovery root».«bind nonzero input root to anchor».advice 0 0
      = (view c instances).input1.v from
        h.«recovery root / bind nonzero input root to anchor / note value»] at g0
    rw [show c.«input 0».«recovery root».«bind nonzero input root to anchor».advice 0 1
      = (view c instances).input1.v from
        h.«recovery root / bind nonzero input root to anchor / note value #1»] at g1
    by_cases hv : (view c instances).input1.v = 0
    · exact Or.inl hv
    · right
      have e0 := sub_eq_zero.1 ((mul_eq_zero.1 g0).resolve_left hv)
      have e1 := sub_eq_zero.1 ((mul_eq_zero.1 g1).resolve_left hv)
      exact Prod.ext
        ((hr.«bind nonzero input root to anchor / computed root limb»).symm.trans
          (e0.trans hr.«bind nonzero input root to anchor / public anchor limb»))
        ((hr.«bind nonzero input root to anchor / computed root limb #1»).symm.trans
          (e1.trans hr.«bind nonzero input root to anchor / public anchor limb #1»))

set_option maxHeartbeats 1600000 in
/-- What the namespace `input 1` establishes of the declared values of its input. -/
theorem input2_facts {S : ℕ → Point} {Q R K : Point}
    (tbl : SinsemillaHash.GeneratorTable S generators) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0)
    (tableR : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    (hK : K ≠ 0)
    (tableK : Multiply.WindowTable 63 K (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #3».table))
    (order : ∀ P : Point, q • P = 0)
    (h : Namespace.«input 1».Constraints c.«input 1» instances) {nk ivkExt ivkInt : Fp}
    (hnk : Cell.«add input for domain ConstantLength<2>».«load input_0»
      c.«input 1».«Orchard nullifier PRF».«Poseidon hash».«add input for domain ConstantLength<2>»
        = nk)
    (hext : Cell.«mux».«copy left» c.«input 1».«select input ivk» = ivkExt)
    (hint : Cell.«mux».«copy right» c.«input 1».«select input ivk» = ivkInt) :
    InputFacts S Q R K nk ivkExt ivkInt (instances 0 0, instances 0 1)
      (view c instances).input2 := by
  let n := c.«input 1»
  have hh := h.«ZIP 2005 note hash»
  have hc := h.«legacy note commitment»
  obtain ⟨w, hw⟩ := Reduction.exists_limbs hc.«encoded V3 note».below
  have hwn : Reduction.Limbs 17 (cellsOf (view c instances).input2.noterepr) w := by
    intro i hi
    have := hw i hi
    interval_cases i
    exacts [⟨(h.«legacy note commitment / encoded V3 note / limb»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #1»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #2»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #3»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #4»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #5»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #6»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #7»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #8»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #9»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #10»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #11»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #12»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #13»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #14»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #15»).symm.trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / encoded V3 note / limb #16»).symm.trans this.1, this.2⟩]
  have lt : ∀ i < 17, w i < 2 ^ 64 := fun i hi => (hw i hi).2
  -- The encodings of the two points.
  have cgd : ∀ k < 255, ReductionChip.bit n.«bind gd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit n.«legacy note commitment».«encoded V3 note» ((8 * ((0 + k) / 64) : ℕ) :
          ℤ)
        ((0 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind gd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind gd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have cpkd : ∀ k < 255, ReductionChip.bit n.«bind pkd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit n.«legacy note commitment».«encoded V3 note» ((8 * ((256 + k) / 64) : ℕ) :
          ℤ)
        ((256 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind pkd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind pkd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have gb := h.«bind gd».«point bits».bits
  rw [show
      n.«bind gd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      50 0 = (view c instances).input2.gd.1 from
    h.«bind gd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show n.«bind gd».«point bits».«canonical y».«bind canonical base field limbs».advice 50 0
      = (view c instances).input2.gd.2 from
    h.«bind gd / point bits / canonical y / bind canonical base field limbs / base field value»] at gb
  have pb := h.«bind pkd».«point bits».bits
  rw [show
      n.«bind pkd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      50 0 = (view c instances).input2.pkd.1 from
    h.«bind pkd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show n.«bind pkd».«point bits».«canonical y».«bind canonical base field limbs».advice 50 0
      = (view c instances).input2.pkd.2 from
    h.«bind pkd / point bits / canonical y / bind canonical base field limbs / base field value»] at pb
  have eb := hc.«encoded V3 note».limbBits hw
  have nb := noteBit_of_limbs lt
    (gd := (view c instances).input2.gd) (pkd := (view c instances).input2.pkd)
    (fun k hk => bool_of_cast_eq (((eb k (by omega)).symm.trans
      ((by simpa using (cgd k hk).symm) : _ = _)).trans (gb.1 k (by omega))))
    (bool_of_cast_eq (((eb 255 (by omega)).symm.trans
      h.«bind gd / point bits / y parity / decomposition bit».symm).trans gb.2))
    (fun k hk => bool_of_cast_eq (((eb (256 + k) (by omega)).symm.trans (cpkd k hk).symm).trans
      (pb.1 k (by omega))))
    (bool_of_cast_eq (((eb 511 (by omega)).symm.trans
      h.«bind pkd / point bits / y parity / decomposition bit».symm).trans pb.2))
  have w9 : Reduction.Limbs 4 (fun i => c.«input 1».«rho».advice (45 + i) 0) (fun i => w (9 + i)) :=
      by
    intro i hi
    have := hw (9 + i) (by omega)
    interval_cases i
    exacts [⟨(h.«rho / limb»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«rho / limb #1»).trans
          ((h.«legacy note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«rho / limb #2»).trans
          ((h.«legacy note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«rho / limb #3»).trans
          ((h.«legacy note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
  have w13r : Reduction.Limbs 4 (fun i =>
      c.«input 1».«ZIP 2005 note hash».«Pallas base reduction».«utilities.reduction.witness_words #1».advice
      50 ((8 * i : ℕ) : ℤ)) (fun i => w (13 + i)) := by
    intro i hi
    have := hw (13 + i) (by omega)
    interval_cases i
    exacts [⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #13»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #1»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #14»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #2»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #15»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #3»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #16»).symm.trans this.1), this.2⟩]
  refine ⟨⟨w, hwn, nb, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩, ?_, ?_, ?_, ?_⟩
  · exact (h.«legacy note commitment / encoded V3 note / limb #8»).symm.trans (hw 8 (by norm_num)).1
  · obtain ⟨wr, hwr, hlt⟩ := Component.«utilities.reduction.require_base_words».contract
      h.«canonical rho» (by
        intro i hi
        interval_cases i
        exacts [(h.«canonical rho / range-check base words / limb»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand»).symm,
      (h.«canonical rho / range-check base words / limb #1»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand #1»).symm,
      (h.«canonical rho / range-check base words / limb #2»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand #2»).symm,
      (h.«canonical rho / range-check base words / limb #3»).trans
          (h.«canonical rho / canonical base words / integer equality / multiplicand #3»).symm])
    have hw9' : Reduction.Limbs 4
        (fun i => c.«input 1».«canonical rho».«canonical base words».«integer equality».advice 45 i)
        (fun i => w (9 + i)) := by
      intro i hi
      have := hw (9 + i) (by omega)
      interval_cases i
      exacts [⟨(h.«canonical rho / canonical base words / integer equality / multiplicand»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical rho / canonical base words / integer equality / multiplicand #1»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical rho / canonical base words / integer equality / multiplicand #2»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical rho / canonical base words / integer equality / multiplicand #3»).trans
        ((h.«legacy note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
    exact value_congr (hwr.unique hw9') ▸ hlt
  · exact h.«rho».contract _ w9
  · intro hash hp
    obtain ⟨wp, hwp, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce #1».contract hh.«Pallas base reduction»)
      (cells := (view c instances).input2.psiHash) (by
        intro i hi
        interval_cases i
        exacts
            [hh.«Pallas base reduction / quotient and remainder / integer equality / target limb»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #1»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #2»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #3»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #4»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #5»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #6»,
        hh.«Pallas base reduction / quotient and remainder / integer equality / target limb #7»]) hp
    rw [← e]
    exact value_congr (w13r.unique hwp)
  · refine h.«psi».contract _ fun i hi => ?_
    have := w13r i hi
    interval_cases i
    exacts [⟨(h.«psi / limb»).trans this.1, this.2⟩,
      ⟨(h.«psi / limb #1»).trans this.1, this.2⟩,
      ⟨(h.«psi / limb #2»).trans this.1, this.2⟩,
      ⟨(h.«psi / limb #3»).trans this.1, this.2⟩]
  · intro hash hp
    obtain ⟨wr, hwr, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce».contract hh.«Pallas scalar reduction»)
      (cells := (view c instances).input2.rcmHash) (by
        intro i hi
        interval_cases i
        exacts
            [hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #1»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #2»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #3»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #4»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #5»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #6»,
        hh.«Pallas scalar reduction / quotient and remainder / integer equality / target limb #7»])
            hp
    refine ⟨wr, fun i hi => ?_, e⟩
    have := hwr i hi
    interval_cases i <;> exact this
  · rintro rcm ⟨wr, hwr, rfl⟩
    refine hc.commit tbl hQ hq hR (order R) tableR hw fun i hi => ?_
    have := hwr i hi
    interval_cases i
    exacts [⟨(h.«legacy note commitment / derived blinder bits / limb»).trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / derived blinder bits / limb #1»).trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / derived blinder bits / limb #2»).trans this.1, this.2⟩,
      ⟨(h.«legacy note commitment / derived blinder bits / limb #3»).trans this.1, this.2⟩]
  · intro b hb
    have m := Shape.«mux».contract h.«select input ivk»
    rw [h.«select input ivk / copy choice», hext, hint] at m
    have one : (1 : Fp) ≠ 0 := one_ne_zero
    change (view c instances).input2.internal = (if b then 1 else 0) at hb
    change ((view c instances).input2.internal = 0 ∧ (view c instances).input2.ivk = ivkExt)
      ∨ ((view c instances).input2.internal = 1 ∧ (view c instances).input2.ivk = ivkInt) at m
    rcases m with ⟨e0, e⟩ | ⟨e1, e⟩ <;> cases b <;> simp_all
  · intro G hG hg
    exact Component.«ecc.mul».anchored_contract h.«[ivk] gd»
      h.«[ivk] gd / overflow check / overflow check / copy original alpha»
      (VarMul.baseCells_anchored h.«[ivk] gd / variable-base scalar mul / x»
        h.«[ivk] gd / variable-base scalar mul / y»
        h.«[ivk] gd / variable-base scalar mul / x #1»
        h.«[ivk] gd / variable-base scalar mul / y #1»
        h.«[ivk] gd / variable-base scalar mul / x_p»
        h.«[ivk] gd / variable-base scalar mul / y_p»
        h.«[ivk] gd / variable-base scalar mul / x #2»
        h.«[ivk] gd / variable-base scalar mul / Copy `base.y`»
        h.«[ivk] gd / variable-base scalar mul / x #6»
        h.«[ivk] gd / variable-base scalar mul / Copy `base.y` #1»
        h.«[ivk] gd / variable-base scalar mul / x #10»
        h.«[ivk] gd / variable-base scalar mul / Copy `base.y` #2»
        h.«[ivk] gd / variable-base scalar mul / copy base_x»
        h.«[ivk] gd / variable-base scalar mul / copy base_y») G hG (order G) hg
  · intro CM hcm
    have hp := h.«Orchard nullifier PRF»
    have ph := Component.«poseidon.hash».contract hp.«Poseidon initialization» hp.«Poseidon hash»
      hp.«Poseidon hash / add input for domain ConstantLength<2> / load state_0»
      hp.«Poseidon hash / add input for domain ConstantLength<2> / load state_1»
      hp.«Poseidon hash / add input for domain ConstantLength<2> / load state_2»
    rw [hnk,
        h.«Orchard nullifier PRF / Poseidon hash / add input for domain ConstantLength<2> / load input_1»]
      at ph
    have add := h.«nullifier scalar».«Field element addition: c = a + b @ 0».«constraint»
    have hs : c.«input 1».«nullifier scalar».advice 6 0
        = Poseidon.hash nk (view c instances).input2.rho + (view c instances).input2.psi := by
      have a : c.«input 1».«nullifier scalar».advice 7 0
          = Poseidon.hash nk (view c instances).input2.rho :=
        (h.«nullifier scalar / copy a»).trans ph
      have b : c.«input 1».«nullifier scalar».advice 8 0 = (view c instances).input2.psi :=
        h.«nullifier scalar / copy b»
      rw [← a, ← b]
      linear_combination -add
    have hb := h.«nullifier bits»
    obtain ⟨ws, hws, es⟩ :=
      Component.«utilities.reduction.base_words».contract hb.«canonical base encoding»
    rw [show
        c.«input 1».«nullifier bits».«canonical base encoding».«bind canonical base field limbs».advice
        50 0 = c.«input 1».«nullifier scalar».advice 6 0 from
      h.«nullifier bits / canonical base encoding / bind canonical base field limbs / base field value»,
      hs] at es
    have hbl : Reduction.Limbs 4
        (fun i => c.«input 1».«nullifier bits».«base bits».advice 50 ((8 * i : ℕ) : ℤ)) ws := by
      intro i hi
      have := hws i hi
      interval_cases i
      exacts [⟨(hb.«base bits / limb»).trans this.1, this.2⟩,
      ⟨(hb.«base bits / limb #1»).trans this.1, this.2⟩,
      ⟨(hb.«base bits / limb #2»).trans this.1, this.2⟩,
      ⟨(hb.«base bits / limb #3»).trans this.1, this.2⟩]
    have kb : ∀ i < 255, CompleteCurveChip.bits (Component.«ecc.complete_curve.multiply #3».win
          c.«input 1».«nullifier fixed base» (i / 4)) (i % 4)
        = ReductionChip.bit c.«input 1».«nullifier bits».«base bits» ((8 * (i / 64) : ℕ) : ℤ) (i %
            64) := by
      have e : ∀ v < 63, ∀ j < 4, CompleteCurveChip.bits
            (Component.«ecc.complete_curve.multiply #3».win c.«input 1».«nullifier fixed base» v) j
          = ReductionChip.bit c.«input 1».«nullifier bits».«base bits» ((8 * ((4 * v + j) / 64) : ℕ)
              : ℤ)
            ((4 * v + j) % 64) := by
        intro v hv
        interval_cases v
        each_field b0 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit",
        b1 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit #1",
        b2 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit #2",
        b3 := h "nullifier fixed base / select fixed-base window #" 0 " / scalar bit #3" =>
          intro j hj
          interval_cases j
          exacts [b0, b1, b2, b3]
      have e' : ∀ j < 3, CompleteCurveChip.bits
            (Component.«ecc.complete_curve.multiply #3».win c.«input 1».«nullifier fixed base» 63) j
          = ReductionChip.bit c.«input 1».«nullifier bits».«base bits» ((8 * ((252 + j) / 64) : ℕ) :
              ℤ)
            ((252 + j) % 64) := by
        intro j hj
        interval_cases j
        exacts [h.«nullifier fixed base / select fixed-base window #63 / scalar bit»,
          h.«nullifier fixed base / select fixed-base window #63 / scalar bit #1»,
          h.«nullifier fixed base / select fixed-base window #63 / scalar bit #2»]
      intro i hi
      by_cases h252 : i < 252
      · have := e (i / 4) (by omega) (i % 4) (Nat.mod_lt _ (by norm_num))
        rwa [Nat.div_add_mod] at this
      · obtain ⟨j, rfl⟩ : ∃ j, i = 252 + j := ⟨i - 252, by omega⟩
        rw [show (252 + j) / 4 = 63 by omega, show (252 + j) % 4 = j by omega]
        exact e' j (by omega)
    have m := Component.«ecc.complete_curve.multiply #3».Constraints.contract hK (order K) tableK
      h.«nullifier fixed base» (limbBit ws)
      fun i hi => (kb i hi).trans (hb.«base bits».limbBits hbl i (by omega))
    rw [ofBits_limbBit_of_lt (fun i hi => (hws i hi).2) (es ▸ ZMod.val_lt _), es] at m
    obtain ⟨P, P', e1, e2, e3⟩ := Shape.«complete point addition».contract h.«Orchard nullifier»
    rw [h.«Orchard nullifier / x», h.«Orchard nullifier / y»] at e1
    rw [h.«Orchard nullifier / x #1», h.«Orchard nullifier / y #1»] at e2
    obtain rfl : CM = P := coords_injective (hcm.symm.trans e1)
    obtain rfl := coords_injective (m.symm.trans e2)
    rw [add_comm]
    exact (h.«Orchard nullifier / sum x»).symm.trans (congrArg Prod.fst e3)
  · have hr := h.«recovery root»
    have g0 :=
        hr.«bind nonzero input root to anchor».«nonzero input root equals anchor @ 0».«constraint»
    have g1 :=
        hr.«bind nonzero input root to anchor».«nonzero input root equals anchor @ 1».«constraint»
    rw [show c.«input 1».«recovery root».«bind nonzero input root to anchor».advice 0 0
      = (view c instances).input2.v from
        h.«recovery root / bind nonzero input root to anchor / note value»] at g0
    rw [show c.«input 1».«recovery root».«bind nonzero input root to anchor».advice 0 1
      = (view c instances).input2.v from
        h.«recovery root / bind nonzero input root to anchor / note value #1»] at g1
    by_cases hv : (view c instances).input2.v = 0
    · exact Or.inl hv
    · right
      have e0 := sub_eq_zero.1 ((mul_eq_zero.1 g0).resolve_left hv)
      have e1 := sub_eq_zero.1 ((mul_eq_zero.1 g1).resolve_left hv)
      exact Prod.ext
        ((hr.«bind nonzero input root to anchor / computed root limb»).symm.trans
          (e0.trans hr.«bind nonzero input root to anchor / public anchor limb»))
        ((hr.«bind nonzero input root to anchor / computed root limb #1»).symm.trans
          (e1.trans hr.«bind nonzero input root to anchor / public anchor limb #1»))

end Orchard.Circuit.IronwoodRecovery
