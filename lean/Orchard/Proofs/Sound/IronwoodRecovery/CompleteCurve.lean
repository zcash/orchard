module

public import Orchard.Proofs.Sound.IronwoodRecovery.Ecc
public import Halo2.Gadgets.Ecc.CompleteCurve
public import Halo2.Proofs.Reading

/-!
# The fixed-base multiplication of the `IronwoodRecovery` circuit

`multiply` of `CompleteCurveConfig`, read off the transcription as
`Halo2.Gadgets.Ecc.CompleteCurve.Multiply`. Every call in the circuit has 64 windows.

A window region holds its four scalar bits in advice columns 5 to 8, the selected
point in advice columns 1 and 2, and, for the mask `m`, the coefficients of the two
interpolation polynomials in fixed columns `13 + 2 * m` and `14 + 2 * m`
(`Gate.«select a fixed-base window».window`).

`WindowRegion t w r` says that the region `r` is window `w` of a multiplication whose
coefficients are the numbers of the table `t`, one row of 32 for each window.
`MultiplyRegions` says the same of the 64 window regions, the 62 regions of incomplete
additions, and the region of the last, complete addition of a call, with the copies
between them. It gives the constraints of the library
(`MultiplyRegions.constraints`), and from them the contract of the instruction over
the 256 bit cells of the window regions (`MultiplyRegions.contract`), given what the
table says of the generator.

`Orchard/Proofs/Sound/IronwoodRecovery/CompleteCurve/Regions.lean`, which is
generated, proves `MultiplyRegions` of every component of `multiply`, for the table of
the component in `Orchard/Proofs/IronwoodRecovery/WindowTables.lean`.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve

namespace CompleteCurveChip

/-- The coefficients that a window region fixes, by mask. -/
def coeff (r : Region Fp) (mask : ℕ) : Fp × Fp :=
  (r.fixed (13 + 2 * mask) 0, r.fixed (14 + 2 * mask) 0)

/-- The four scalar bit cells of a window region. -/
def bits (r : Region Fp) (j : ℕ) : Fp := r.advice (5 + j) 0

/-- The cells of the point that a window region selects. -/
def selected (r : Region Fp) : Fp × Fp := (r.advice 1 0, r.advice 2 0)

/-- The coefficients of window `w` in a table, by mask. -/
def tableCoeff (t : List (List ℕ)) (w mask : ℕ) : Fp × Fp :=
  ((((t.getD w []).getD (2 * mask) 0 : ℕ) : Fp), (((t.getD w []).getD (2 * mask + 1) 0 : ℕ) : Fp))

end CompleteCurveChip

open CompleteCurveChip

/-- The gate `select a fixed-base window` is the gate of the library, over the
coefficients, the bit cells, and the selected cells of its row. -/
theorem Gate.«select a fixed-base window».window {r : Region Fp}
    (g : Gate.«select a fixed-base window» r 0) :
    Window.Constraints (coeff r) (bits r) (selected r) := by
  have e := g.«constraint»
  have e' := g.«constraint #1»
  simp only [OfNat.ofNat] at e e'
  push_cast at e e'
  constructor
  · simp +decide [Window.select, Window.monomial, Finset.sum_range_succ,
      Finset.prod_range_succ, coeff, bits, selected]
    linear_combination e
  · simp +decide [Window.select, Window.monomial, Finset.sum_range_succ,
      Finset.prod_range_succ, coeff, bits, selected]
    linear_combination e'

/-- The gate of a window does not depend on the coefficients of the other masks. -/
theorem _root_.Halo2.Gadgets.Ecc.CompleteCurve.Window.Constraints.congr_coeff
    {c c' : ℕ → Fp × Fp} {k : ℕ → Fp} {s : Fp × Fp}
    (hc : ∀ mask < 16, c mask = c' mask) (h : Window.Constraints c k s) :
    Window.Constraints c' k s := by
  refine .of_eq (h.eq.trans ?_)
  have e1 : ∑ mask ∈ Finset.range 16, (c mask).1 * Window.monomial k mask
      = ∑ mask ∈ Finset.range 16, (c' mask).1 * Window.monomial k mask :=
    Finset.sum_congr rfl fun m hm => by rw [hc m (Finset.mem_range.mp hm)]
  have e2 : ∑ mask ∈ Finset.range 16, (c mask).2 * Window.monomial k mask
      = ∑ mask ∈ Finset.range 16, (c' mask).2 * Window.monomial k mask :=
    Finset.sum_congr rfl fun m hm => by rw [hc m (Finset.mem_range.mp hm)]
  unfold Window.select
  rw [e1, e2]

/-- The region `r` is window `w` of a multiplication whose coefficients are the
numbers of the table `t`. -/
structure WindowRegion (t : List (List ℕ)) (w : ℕ) (r : Region Fp) : Prop where
  /-- The fixed cells hold the coefficients of the window. -/
  coeff : ∀ mask < 16, coeff r mask = tableCoeff t w mask
  gate : Gate.«select a fixed-base window» r 0

theorem WindowRegion.constraints {t : List (List ℕ)} {w : ℕ} {r : Region Fp}
    (h : WindowRegion t w r) : Window.Constraints (tableCoeff t w) (bits r) (selected r) :=
  h.gate.window.congr_coeff h.coeff

/-- The regions of a call of `multiply` with 64 windows, for the table `t`: the window
regions `win`, the regions `add` of the incomplete additions, of which region `w` adds
window `w + 1`, and the region `fin` of the complete addition of the last window. -/
structure MultiplyRegions (t : List (List ℕ)) (win add : ℕ → Region Fp) (fin : Region Fp) :
    Prop where
  window : ∀ w < 64, WindowRegion t w (win w)
  gate : ∀ w < 62, Gate.«incomplete addition» (add w) 0
  /-- The first operand of an incomplete addition is the point of its window. -/
  pWindow : ∀ w < 62, (add w).advice 0 0 = (win (w + 1)).advice 1 0 ∧
    (add w).advice 1 0 = (win (w + 1)).advice 2 0
  /-- The second operand of the first incomplete addition is the point of window 0. -/
  qFirst : (add 0).advice 2 0 = (win 0).advice 1 0 ∧ (add 0).advice 3 0 = (win 0).advice 2 0
  /-- The second operand of every other is the sum of the one before. -/
  qNext : ∀ w < 61, (add (w + 1)).advice 2 0 = (add w).advice 2 1 ∧
    (add (w + 1)).advice 3 0 = (add w).advice 3 1
  sum : Shape.«complete point addition» fin
  sumP : Cell.«complete point addition».«x» fin = (add 61).advice 2 1 ∧
    Cell.«complete point addition».«y» fin = (add 61).advice 3 1
  sumQ : Cell.«complete point addition».«x #1» fin = (win 63).advice 1 0 ∧
    Cell.«complete point addition».«y #1» fin = (win 63).advice 2 0

namespace MultiplyRegions

variable {t : List (List ℕ)} {win add : ℕ → Region Fp} {fin : Region Fp}

/-- The cells of the accumulator once window `w` is added. -/
def acc (win add : ℕ → Region Fp) (fin : Region Fp) (w : ℕ) : Fp × Fp :=
  if w = 0 then selected (win 0)
  else if w = 63 then
    (Cell.«complete point addition».«sum x» fin, Cell.«complete point addition».«sum y» fin)
  else ((add (w - 1)).advice 2 1, (add (w - 1)).advice 3 1)

/-- The regions of a call satisfy the constraints of `multiply`. -/
theorem constraints (h : MultiplyRegions t win add fin) :
    Multiply.Constraints 63 (tableCoeff t) (fun w => bits (win w)) (fun w => selected (win w))
      (acc win add fin)
      (fun _ => (Cell.«complete point addition».«identity indicator» fin,
        Cell.«complete point addition».«identity indicator #1» fin,
        Cell.«complete point addition».«identity indicator #2» fin)) where
  window := fun w hw => (h.window w (by omega)).constraints
  first := by simp [acc]
  incomplete := by
    intro _ w hw
    have g := h.gate w (by omega)
    have hp : selected (win (w + 1)) = ((add w).advice 0 0, (add w).advice 1 0) :=
      Prod.ext (h.pWindow w (by omega)).1.symm (h.pWindow w (by omega)).2.symm
    have hq : acc win add fin w = ((add w).advice 2 0, (add w).advice 3 0) := by
      obtain _ | w := w
      · exact Prod.ext h.qFirst.1.symm h.qFirst.2.symm
      · have e : acc win add fin (w + 1) = ((add w).advice 2 1, (add w).advice 3 1) := by
          have h63 : w + 1 ≠ 63 := by omega
          simp [acc, h63]
        rw [e]
        exact Prod.ext (h.qNext w (by omega)).1.symm (h.qNext w (by omega)).2.symm
    have hr : acc win add fin (w + 1) = ((add w).advice 2 (0 + 1), (add w).advice 3 (0 + 1)) := by
      have h63 : w + 1 ≠ 63 := by omega
      simp [acc, h63]
    rw [hp, hq, hr]
    exact ⟨g.«x_r», g.«y_r»⟩
  complete := by
    intro w hw hlast
    obtain rfl : w = 62 := by
      have := hlast (by norm_num)
      omega
    have e1 : acc win add fin 62 = (Cell.«complete point addition».«x» fin,
        Cell.«complete point addition».«y» fin) := by
      have e : acc win add fin 62 = ((add 61).advice 2 1, (add 61).advice 3 1) := by
        simp [acc]
      rw [e]
      exact Prod.ext h.sumP.1.symm h.sumP.2.symm
    have e2 : selected (win (62 + 1)) = (Cell.«complete point addition».«x #1» fin,
        Cell.«complete point addition».«y #1» fin) :=
      Prod.ext h.sumQ.1.symm h.sumQ.2.symm
    have e3 : acc win add fin (62 + 1) = (Cell.«complete point addition».«sum x» fin,
        Cell.«complete point addition».«sum y» fin) := by
      simp [acc]
    rw [e1, e2, e3]
    exact h.sum.constraints

/-- A call of `multiply` over `n` scalar bits provides the contract of the instruction
for the generator `G`, over the bit cells of its window regions and its sum cells:
given that the table holds the multiples of `G`, and that the bit cells past bit `n`
are zero. -/
theorem contract {G : Point} {n : ℕ} (hG : G ≠ 0) (order : q • G = 0)
    (table : Multiply.WindowTable 63 G (tableCoeff t)) (h : MultiplyRegions t win add fin)
    (hn : n ≤ 256) (pad : ∀ i, n ≤ i → i < 256 → bits (win (i / 4)) (i % 4) = 0) :
    Multiply.Contract n G (fun i => bits (win (i / 4)) (i % 4))
      (Cell.«complete point addition».«sum x» fin, Cell.«complete point addition».«sum y» fin) := by
  have c := h.constraints.congr (k' := Multiply.windowBit n fun i => bits (win (i / 4)) (i % 4))
    (fun w hw j hj => by
      have e1 : (4 * w + j) / 4 = w := by omega
      have e2 : (4 * w + j) % 4 = j := by omega
      unfold Multiply.windowBit
      split_ifs with hlt
      · simp only [e1, e2]
      · have hz := pad (4 * w + j) (by omega) (by omega)
        rw [e1, e2] at hz
        exact hz)
  have e : acc win add fin 63 = (Cell.«complete point addition».«sum x» fin,
      Cell.«complete point addition».«sum y» fin) := by
    simp [acc]
  rw [← e]
  exact Multiply.sound hG order table (by omega) c

end MultiplyRegions

end Orchard.Circuit.IronwoodRecovery
