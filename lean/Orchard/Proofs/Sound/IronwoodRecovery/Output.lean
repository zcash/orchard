module

import Mathlib.Tactic.IntervalCases
import Halo2.Proofs.Reading
public import Orchard.Proofs.Sound.IronwoodRecovery.Input

/-!
# The outputs of the IronwoodJoinSplit circuit

`OutputFacts` is what the namespace of one output establishes of its declared values,
and `output1_facts` and `output2_facts` prove it of each output. The two namespaces
differ in the shape of their hash region and in the row of the instance column that
holds the commitment, so the two proofs read the same.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.CompleteCurve
open Halo2.Gadgets.Utilities Orchard.Spec
open Arithmetic

/-- What the namespace of an output establishes of its declared values `ov`, for the
generators `S`, `Q`, and `R` of `NoteCommit`. -/
structure OutputFacts (S : ℕ → Point) (Q R : Point) (ov : OutputValues) : Prop where
  /-- The encoding of the note is limbs `w`: its bits are those of the encodings of
  `g_d` and of `pk_d`, the value, `ρ`, and `ψ`; `ρ` is canonical; `ψ` and `rcm` are the
  reductions of their hashes; and `cm` is the commitment to the note with `rcm`. -/
  note : ∃ w : ℕ → ℕ, Reduction.Limbs 17 (cellsOf ov.noterepr) w
    ∧ (∀ k < 1088, limbBit w k = noteBit ov.gd ov.pkd (w 8)
      (Reduction.value 4 fun i => w (9 + i)) (Reduction.value 4 fun i => w (13 + i)) k)
    ∧ ov.v = ((w 8 : ℕ) : Fp)
    ∧ Reduction.value 4 (fun i => w (9 + i)) < p
    ∧ ov.rho = ((Reduction.value 4 (fun i => w (9 + i)) : ℕ) : Fp)
    ∧ (∀ hash : ℕ, IsBLAKE2bHash ov.psiHash hash →
      Reduction.value 4 (fun i => w (13 + i)) = hash % p)
    ∧ (∀ hash : ℕ, IsBLAKE2bHash ov.rcmHash hash → IsLimbs ov.rcm (hash % q))
    ∧ ∀ rcm : ℕ, IsLimbs ov.rcm rcm → ∃ P : Point, Sinsemilla.commit S Q R rcm
        ((List.range 1086).map fun m => limbBit w (noteIndex m)) = some P ∧ ov.cm = coords P
  /-- The public commitment is the `x`-coordinate of `cm`. -/
  cmx : ov.cmx = ov.cm.1

variable {c : Arithmetic.Circuit.Cells Fp} {instances : ℕ → ℕ → Fp}

set_option maxHeartbeats 1600000 in
/-- What the namespace `output 0` establishes of the declared values of its output. -/
theorem output1_facts {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0)
    (tableR : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    (order : ∀ P : Point, q • P = 0)
    (h : Namespace.«output 0».Constraints c.«output 0» instances) :
    OutputFacts S Q R (view c instances).output1 := by
  have hh := h.«ZIP 2005 output note hash»
  have hc := h.«output note commitment»
  obtain ⟨w, hw⟩ := Reduction.exists_limbs hc.«encoded V3 note».below
  have hwn : Reduction.Limbs 17 (cellsOf (view c instances).output1.noterepr) w := by
    intro i hi
    have := hw i hi
    interval_cases i
    exacts [⟨(h.«output note commitment / encoded V3 note / limb»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #1»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #2»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #3»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #4»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #5»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #6»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #7»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #8»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #9»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #10»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #11»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #12»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #13»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #14»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #15»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #16»).symm.trans this.1, this.2⟩]
  have lt : ∀ i < 17, w i < 2 ^ 64 := fun i hi => (hw i hi).2
  have cgd : ∀ k < 255, ReductionChip.bit
      c.«output 0».«bind output gd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit c.«output 0».«output note commitment».«encoded V3 note» ((8 * ((0 + k) /
          64) : ℕ) : ℤ)
        ((0 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind output gd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind output gd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have cpkd : ∀ k < 255, ReductionChip.bit
      c.«output 0».«bind output pkd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit c.«output 0».«output note commitment».«encoded V3 note» ((8 * ((256 + k) /
          64) : ℕ) : ℤ)
        ((256 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind output pkd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind output pkd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have gb := h.«bind output gd».«point bits».bits
  rw [show
      c.«output 0».«bind output gd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      49 0 = (view c instances).output1.gd.1 from
    h.«bind output gd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show c.«output 0».«bind output gd».«point bits».«canonical y».«bind canonical base field limbs».advice 49 0
      = (view c instances).output1.gd.2 from
    h.«bind output gd / point bits / canonical y / bind canonical base field limbs / base field value»] at gb
  have pb := h.«bind output pkd».«point bits».bits
  rw [show
      c.«output 0».«bind output pkd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      49 0 = (view c instances).output1.pkd.1 from
    h.«bind output pkd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show c.«output 0».«bind output pkd».«point bits».«canonical y».«bind canonical base field limbs».advice 49 0
      = (view c instances).output1.pkd.2 from
    h.«bind output pkd / point bits / canonical y / bind canonical base field limbs / base field value»] at pb
  have eb := hc.«encoded V3 note».limbBits hw
  have nb := noteBit_of_limbs lt (gd := (view c instances).output1.gd) (pkd := (view c
      instances).output1.pkd)
    (fun k hk => bool_of_cast_eq (((eb k (by omega)).symm.trans
      ((by simpa using (cgd k hk).symm) : _ = _)).trans (gb.1 k (by omega))))
    (bool_of_cast_eq (((eb 255 (by omega)).symm.trans
      h.«bind output gd / point bits / y parity / decomposition bit».symm).trans gb.2))
    (fun k hk => bool_of_cast_eq (((eb (256 + k) (by omega)).symm.trans (cpkd k hk).symm).trans
      (pb.1 k (by omega))))
    (bool_of_cast_eq (((eb 511 (by omega)).symm.trans
      h.«bind output pkd / point bits / y parity / decomposition bit».symm).trans pb.2))
  have w9 : Reduction.Limbs 4 (fun i => c.«output 0».«output rho».advice (44 + i) 0)
      (fun i => w (9 + i)) := by
    intro i hi
    have := hw (9 + i) (by omega)
    interval_cases i
    exacts [⟨(h.«output rho / limb»).trans
        ((h.«output note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«output rho / limb #1»).trans
        ((h.«output note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«output rho / limb #2»).trans
        ((h.«output note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«output rho / limb #3»).trans
        ((h.«output note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
  have w13r : Reduction.Limbs 4 (fun i =>
      c.«output 0».«ZIP 2005 output note hash».«Pallas base reduction».«utilities.reduction.witness_words #1».advice
      49 ((8 * i : ℕ) : ℤ)) (fun i => w (13 + i)) := by
    intro i hi
    have := hw (13 + i) (by omega)
    interval_cases i
    exacts [⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb»).trans
        ((h.«output note commitment / encoded V3 note / limb #13»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #1»).trans
        ((h.«output note commitment / encoded V3 note / limb #14»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #2»).trans
        ((h.«output note commitment / encoded V3 note / limb #15»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #3»).trans
        ((h.«output note commitment / encoded V3 note / limb #16»).symm.trans this.1), this.2⟩]
  refine ⟨⟨w, hwn, nb, ?_, ?_, ?_, ?_, ?_, ?_⟩, ?_⟩
  · exact (h.«output note commitment / encoded V3 note / limb #8»).symm.trans (hw 8 (by norm_num)).1
  · obtain ⟨wr, hwr, hlt⟩ := Component.«utilities.reduction.require_base_words».contract
      h.«canonical output rho» (by
        intro i hi
        interval_cases i
        exacts [(h.«canonical output rho / range-check base words / limb»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand»).symm,
      (h.«canonical output rho / range-check base words / limb #1»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand #1»).symm,
      (h.«canonical output rho / range-check base words / limb #2»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand #2»).symm,
      (h.«canonical output rho / range-check base words / limb #3»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand #3»).symm])
    have hw9' : Reduction.Limbs 4
        (fun i =>
            c.«output 0».«canonical output rho».«canonical base words».«integer equality».advice 44
            i)
        (fun i => w (9 + i)) := by
      intro i hi
      have := hw (9 + i) (by omega)
      interval_cases i
      exacts
          [⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand»).trans
        ((h.«output note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand #1»).trans
        ((h.«output note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand #2»).trans
        ((h.«output note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand #3»).trans
        ((h.«output note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
    exact Reduction.value_congr (hwr.unique hw9') ▸ hlt
  · exact h.«output rho».contract _ w9
  · intro hash hp
    obtain ⟨wp, hwp, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce #1».contract hh.«Pallas base reduction»)
      (cells := (view c instances).output1.psiHash) (by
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
    exact Reduction.value_congr (w13r.unique hwp)
  · intro hash hp
    obtain ⟨wr, hwr, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce».contract hh.«Pallas scalar reduction»)
      (cells := (view c instances).output1.rcmHash) (by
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
    exacts [⟨(h.«output note commitment / derived blinder bits / limb»).trans this.1, this.2⟩,
      ⟨(h.«output note commitment / derived blinder bits / limb #1»).trans this.1, this.2⟩,
      ⟨(h.«output note commitment / derived blinder bits / limb #2»).trans this.1, this.2⟩,
      ⟨(h.«output note commitment / derived blinder bits / limb #3»).trans this.1, this.2⟩]
  · exact (hc.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment / sum x»).symm

set_option maxHeartbeats 1600000 in
/-- What the namespace `output 1` establishes of the declared values of its output. -/
theorem output2_facts {S : ℕ → Point} {Q R : Point}
    (tbl : SinsemillaHash.GeneratorTable S generatorTable) (hQ : Q ≠ 0)
    (hq : ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
          coords Q)
    (hR : R ≠ 0)
    (tableR : Multiply.WindowTable 63 R (CompleteCurveChip.tableCoeff
      Component.«ecc.complete_curve.multiply #2».table))
    (order : ∀ P : Point, q • P = 0)
    (h : Namespace.«output 1».Constraints c.«output 1» instances) :
    OutputFacts S Q R (view c instances).output2 := by
  have hh := h.«ZIP 2005 output note hash»
  have hc := h.«output note commitment»
  obtain ⟨w, hw⟩ := Reduction.exists_limbs hc.«encoded V3 note».below
  have hwn : Reduction.Limbs 17 (cellsOf (view c instances).output2.noterepr) w := by
    intro i hi
    have := hw i hi
    interval_cases i
    exacts [⟨(h.«output note commitment / encoded V3 note / limb»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #1»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #2»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #3»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #4»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #5»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #6»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #7»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #8»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #9»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #10»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #11»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #12»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #13»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #14»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #15»).symm.trans this.1, this.2⟩,
      ⟨(h.«output note commitment / encoded V3 note / limb #16»).symm.trans this.1, this.2⟩]
  have lt : ∀ i < 17, w i < 2 ^ 64 := fun i hi => (hw i hi).2
  have cgd : ∀ k < 255, ReductionChip.bit
      c.«output 1».«bind output gd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit c.«output 1».«output note commitment».«encoded V3 note» ((8 * ((0 + k) /
          64) : ℕ) : ℤ)
        ((0 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind output gd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind output gd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have cpkd : ∀ k < 255, ReductionChip.bit
      c.«output 1».«bind output pkd».«point bits».«x bits».«base bits»
        ((8 * (k / 64) : ℕ) : ℤ) (k % 64)
      = ReductionChip.bit c.«output 1».«output note commitment».«encoded V3 note» ((8 * ((256 + k) /
          64) : ℕ) : ℤ)
        ((256 + k) % 64) := by
    intro k hk
    obtain _ | k := k
    · exact h.«bind output pkd / point bits / x bits / base bits / decomposition bit»
    · have hk' : k < 254 := by omega
      interval_cases k
      each_field b := h "bind output pkd / point bits / x bits / base bits / decomposition bit #" 1 "" =>
        exact b
  have gb := h.«bind output gd».«point bits».bits
  rw [show
      c.«output 1».«bind output gd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      49 0 = (view c instances).output2.gd.1 from
    h.«bind output gd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show c.«output 1».«bind output gd».«point bits».«canonical y».«bind canonical base field limbs».advice 49 0
      = (view c instances).output2.gd.2 from
    h.«bind output gd / point bits / canonical y / bind canonical base field limbs / base field value»] at gb
  have pb := h.«bind output pkd».«point bits».bits
  rw [show
      c.«output 1».«bind output pkd».«point bits».«x bits».«canonical base encoding».«bind canonical base field limbs».advice
      49 0 = (view c instances).output2.pkd.1 from
    h.«bind output pkd / point bits / x bits / canonical base encoding / bind canonical base field limbs / base field value»,
    show c.«output 1».«bind output pkd».«point bits».«canonical y».«bind canonical base field limbs».advice 49 0
      = (view c instances).output2.pkd.2 from
    h.«bind output pkd / point bits / canonical y / bind canonical base field limbs / base field value»] at pb
  have eb := hc.«encoded V3 note».limbBits hw
  have nb := noteBit_of_limbs lt (gd := (view c instances).output2.gd) (pkd := (view c
      instances).output2.pkd)
    (fun k hk => bool_of_cast_eq (((eb k (by omega)).symm.trans
      ((by simpa using (cgd k hk).symm) : _ = _)).trans (gb.1 k (by omega))))
    (bool_of_cast_eq (((eb 255 (by omega)).symm.trans
      h.«bind output gd / point bits / y parity / decomposition bit».symm).trans gb.2))
    (fun k hk => bool_of_cast_eq (((eb (256 + k) (by omega)).symm.trans (cpkd k hk).symm).trans
      (pb.1 k (by omega))))
    (bool_of_cast_eq (((eb 511 (by omega)).symm.trans
      h.«bind output pkd / point bits / y parity / decomposition bit».symm).trans pb.2))
  have w9 : Reduction.Limbs 4 (fun i => c.«output 1».«output rho».advice (44 + i) 0)
      (fun i => w (9 + i)) := by
    intro i hi
    have := hw (9 + i) (by omega)
    interval_cases i
    exacts [⟨(h.«output rho / limb»).trans
        ((h.«output note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«output rho / limb #1»).trans
        ((h.«output note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«output rho / limb #2»).trans
        ((h.«output note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«output rho / limb #3»).trans
        ((h.«output note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
  have w13r : Reduction.Limbs 4 (fun i =>
      c.«output 1».«ZIP 2005 output note hash».«Pallas base reduction».«utilities.reduction.witness_words #1».advice
      49 ((8 * i : ℕ) : ℤ)) (fun i => w (13 + i)) := by
    intro i hi
    have := hw (13 + i) (by omega)
    interval_cases i
    exacts [⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb»).trans
        ((h.«output note commitment / encoded V3 note / limb #13»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #1»).trans
        ((h.«output note commitment / encoded V3 note / limb #14»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #2»).trans
        ((h.«output note commitment / encoded V3 note / limb #15»).symm.trans this.1), this.2⟩,
      ⟨(hh.«Pallas base reduction / utilities.reduction.witness_words #1 / limb #3»).trans
        ((h.«output note commitment / encoded V3 note / limb #16»).symm.trans this.1), this.2⟩]
  refine ⟨⟨w, hwn, nb, ?_, ?_, ?_, ?_, ?_, ?_⟩, ?_⟩
  · exact (h.«output note commitment / encoded V3 note / limb #8»).symm.trans (hw 8 (by norm_num)).1
  · obtain ⟨wr, hwr, hlt⟩ := Component.«utilities.reduction.require_base_words».contract
      h.«canonical output rho» (by
        intro i hi
        interval_cases i
        exacts [(h.«canonical output rho / range-check base words / limb»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand»).symm,
      (h.«canonical output rho / range-check base words / limb #1»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand #1»).symm,
      (h.«canonical output rho / range-check base words / limb #2»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand #2»).symm,
      (h.«canonical output rho / range-check base words / limb #3»).trans
          (h.«canonical output rho / canonical base words / integer equality / multiplicand #3»).symm])
    have hw9' : Reduction.Limbs 4
        (fun i =>
            c.«output 1».«canonical output rho».«canonical base words».«integer equality».advice 44
            i)
        (fun i => w (9 + i)) := by
      intro i hi
      have := hw (9 + i) (by omega)
      interval_cases i
      exacts
          [⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand»).trans
        ((h.«output note commitment / encoded V3 note / limb #9»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand #1»).trans
        ((h.«output note commitment / encoded V3 note / limb #10»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand #2»).trans
        ((h.«output note commitment / encoded V3 note / limb #11»).symm.trans this.1), this.2⟩,
      ⟨(h.«canonical output rho / canonical base words / integer equality / multiplicand #3»).trans
        ((h.«output note commitment / encoded V3 note / limb #12»).symm.trans this.1), this.2⟩]
    exact Reduction.value_congr (hwr.unique hw9') ▸ hlt
  · exact h.«output rho».contract _ w9
  · intro hash hp
    obtain ⟨wp, hwp, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce #1».contract hh.«Pallas base reduction»)
      (cells := (view c instances).output2.psiHash) (by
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
    exact Reduction.value_congr (w13r.unique hwp)
  · intro hash hp
    obtain ⟨wr, hwr, e⟩ := reduce_hash
      (Component.«utilities.reduction.reduce».contract hh.«Pallas scalar reduction»)
      (cells := (view c instances).output2.rcmHash) (by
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
    exacts [⟨(h.«output note commitment / derived blinder bits / limb»).trans this.1, this.2⟩,
      ⟨(h.«output note commitment / derived blinder bits / limb #1»).trans this.1, this.2⟩,
      ⟨(h.«output note commitment / derived blinder bits / limb #2»).trans this.1, this.2⟩,
      ⟨(h.«output note commitment / derived blinder bits / limb #3»).trans this.1, this.2⟩]
  · exact (hc.«NoteCommit».«ecc.complete_curve.blind».«blind Sinsemilla commitment / sum x»).symm

end Orchard.Circuit.IronwoodRecovery
