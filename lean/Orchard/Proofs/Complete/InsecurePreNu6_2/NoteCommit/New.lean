-- Replayed from Orchard/Proofs/Complete/FixedPostNu6_2/NoteCommit/New.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Complete.InsecurePreNu6_2.NoteCommit.Regions
public import Orchard.Proofs.Complete.InsecurePreNu6_2.NoteCommit.HashRegion
public import Orchard.Proofs.Complete.Gadgets.NoteCommit

/-!
# The new note commitment of the `InsecurePreNu6_2` circuit is satisfiable

The converse of `Orchard/Proofs/Sound/InsecurePreNu6_2/NoteCommit/New.lean`. The second
namespace `g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi)`
of the circuit computes `NoteCommit^Orchard_rcm(g★_d, pk★_d, v, ρ, ψ)` of the new note,
on the second Sinsemilla chip, and constrains the `x`-coordinate of the result to the
instance row of `cmx`. Its regions other than the message pieces and `M` have the
shapes of the old note's, so `NoteCommit/Regions.lean` proves them once.

- `NoteCommit.newCommitCells` is the cells of its component `sinsemilla.commit #2`
  from the cells of a `commit`, and `NoteCommit.newCommitCells_constraints` proves the
  component from `Halo2.Gadgets.Sinsemilla.Commit.Gates` and the instance row.
- `NoteCommit.newCells` is the cells of the namespace from the cells of the gadget
  (`Orchard.Proofs.Gadgets.NoteCommit.Cells`), and `NoteCommit.newCells_constraints`
  proves the namespace from `Orchard.Proofs.Gadgets.NoteCommit.Gates` and the
  instance row.
- `NoteCommitNewInterface` states the value of every cell of the namespace that the
  circuit ties to a cell outside it, or declares: the cells of the inputs, the 85
  window cells of `rcm`, and the cells of the commitment.
- `noteCommitNew_complete` says that for every pair of points, every 64-bit value,
  every `ρ` and `ψ`, and every `rcm` below `2^255` whose `NoteCommit` is a point, and
  instances whose row of `cmx` holds the `x`-coordinate of that point, there are cells
  of the namespace that satisfy it and hold those values.
  `noteCommitNew_complete_of_cmx` takes the commitment from the instance row: that
  `NoteCommit` of the inputs is a point whose `x`-coordinate is in the row, which is
  what `NoExceptionalCase.newNoteCommit` and the statement of the new note give.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities
open Halo2.Gadgets.Ecc.MulFixed (tableCoeff tableZ)
open Orchard.Proofs.Gadgets.MulFixed (noteCommitRTable)
open Orchard.Spec

namespace NoteCommit
open Regions

/-- The cells of the component `sinsemilla.commit #2`, for the cells `w` that `commit`
witnesses, the window cells `k` of the scalar, and the cells `out` of the commitment:
the two regions of the fixed-base multiplication `[rcm] R`, the `hash_to_point` region
`M` of the message, and the region of the final addition. -/
def newCommitCells (w : Sinsemilla.Commit.Cells) (k : ℕ → Fp) (out : Fp × Fp) :
    Component.«sinsemilla.commit #2».Cells Fp where
  «[r] R» := blindCells w k
  «M» := newHashRegion w.xa w.xp w.lambda1 w.lambda2 w.z w.q
  «M + [r] R» := addRegion w.add_p w.add_q out w.lam w.alpha w.beta w.gamma w.delta

/-- Cells that satisfy the gates of `commit`, for the eight message pieces of
`note_commit`, the window table `noteCommitRTable`, and the `Q` whose coordinates the
shape of `M` fixes, make the component `sinsemilla.commit #2` for instances whose row
of `cmx` holds the `x`-coordinate of the commitment. -/
theorem newCommitCells_constraints {w : Sinsemilla.Commit.Cells} {k : ℕ → Fp} {out : Fp × Fp}
    {a b c d e f g h : Fp} {instances : ℕ → ℕ → Fp} (hinst : instances 0 6 = out.1)
    (gc : Sinsemilla.Commit.Gates generatorTable (tableCoeff noteCommitRTable)
      (tableZ noteCommitRTable)
      ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : ℕ) : Fp)
      ((22898949290933268079297281211505753011910178734473470279111609228438645877859 : ℕ) : Fp)
      [(a, 25), (b, 1), (c, 25), (d, 6), (e, 1), (f, 25), (g, 25), (h, 1)] k out w) :
    Component.«sinsemilla.commit #2».Constraints (newCommitCells w k out) instances where
  «[r] R» := blindCells_constraints gc.blind
  «M» := newHashRegion_shape gc.hash
  «M + [r] R» := addRegion_shape gc.add
  «M + [r] R / x_p» := congrArg Prod.fst gc.add_p_copy
  «M + [r] R / y_p» := congrArg Prod.snd gc.add_p_copy
  «M + [r] R / x_q» := congrArg Prod.fst gc.add_q_copy
  «M + [r] R / y_q» := congrArg Prod.snd gc.add_q_copy
  «M + [r] R / x_r» := hinst.symm

/-- The cells of the namespace of the new note's commitment, for the cells `w` of the
gadget, the cells `gd` and `pkd` of the two points, the cells `v`, `rho`, and `psi`,
the window cells `k` of `rcm`, and the cells `cm` of the commitment. -/
def newCells (w : GadgetCells) (gd pkd : Fp × Fp) (v rho psi : Fp) (k : ℕ → Fp)
    (cm : Fp × Fp) :
    Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp where
  «a» := Chip2.pieceRegion w.a
  «b_0» := shortRegion w.b0 w.b0_shifted w.b0_inv
  «b_3» := shortRegion w.b3 w.b3_shifted w.b3_inv
  «b» := Chip2.pieceRegion w.b
  «c» := Chip2.pieceRegion w.c
  «d_2» := shortRegion w.d2 w.d2_shifted w.d2_inv
  «d» := Chip2.pieceRegion w.d
  «e_0» := shortRegion w.e0 w.e0_shifted w.e0_inv
  «e_1» := shortRegion w.e1 w.e1_shifted w.e1_inv
  «e» := Chip2.pieceRegion w.e
  «f» := Chip2.pieceRegion w.f
  «g_1» := shortRegion w.g1 w.g1_shifted w.g1_inv
  «g» := Chip2.pieceRegion w.g
  «h_0» := shortRegion w.h0 w.h0_shifted w.h0_inv
  «h» := Chip2.pieceRegion w.h
  «y(g_d) decomposition» := yCells gd.2 w.b2 w.gd_y
  «y(pk_d) decomposition» := yCells' pkd.2 w.d1 w.pkd_y
  «Process NoteCommit inputs» := newCommitCells w.commit k cm
  «x(g_d) canonicity» := runningSumRegion w.za'
  «x(pk_d) canonicity» := runningSumRegion w.zbc'
  «rho canonicity» := runningSumRegion w.zef'
  «psi canonicity» := runningSumRegion w.zgg'
  «NoteCommit MessagePiece b» := pieceBRegion w
  «NoteCommit MessagePiece d» := pieceDRegion w
  «NoteCommit MessagePiece e» := pieceERegion w
  «NoteCommit MessagePiece g» := pieceGRegion w
  «NoteCommit MessagePiece h» := pieceHRegion w
  «NoteCommit input g_d» := inputGdRegion w gd.1
  «NoteCommit input pk_d» := inputPkdRegion w pkd.1
  «NoteCommit input value» := inputValueRegion w v
  «NoteCommit input rho» := inputRhoRegion w rho
  «NoteCommit input psi» := inputPsiRegion w psi

/-- Cells that satisfy the gates of `note_commit`, for the lookup table and the window
table `noteCommitRTable` of the circuit and the `Q` whose coordinates the shape of `M`
fixes, make the namespace of the new note's commitment for instances whose row of
`cmx` holds the `x`-coordinate of the commitment. -/
theorem newCells_constraints {w : GadgetCells} {gd pkd : Fp × Fp} {v rho psi : Fp}
    {k : ℕ → Fp} {cm : Fp × Fp} {instances : ℕ → ℕ → Fp} (hinst : instances 0 6 = cm.1)
    (g : Orchard.Proofs.Gadgets.NoteCommit.Gates generatorTable (tableCoeff noteCommitRTable)
      (tableZ noteCommitRTable)
      ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : ℕ) : Fp)
      ((22898949290933268079297281211505753011910178734473470279111609228438645877859 : ℕ) : Fp)
      gd pkd v rho psi k cm w) :
    Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Constraints
      (newCells w gd pkd v rho psi k cm) instances where
  «a» := ⟨⟩
  «b_0» := shortRegion_shape4 g.b0_range
  «b_3» := shortRegion_shape4 g.b3_range
  «b» := ⟨⟩
  «c» := ⟨⟩
  «d_2» := shortRegion_shape8 g.d2_range
  «d» := ⟨⟩
  «e_0» := shortRegion_shape6 g.e0_range
  «e_1» := shortRegion_shape4 g.e1_range
  «e» := ⟨⟩
  «f» := ⟨⟩
  «g_1» := shortRegion_shape9 g.g1_range
  «g» := ⟨⟩
  «h_0» := shortRegion_shape5 g.h0_range
  «h» := ⟨⟩
  «y(g_d) decomposition» := yCells_constraints g.gd_y
  «y(pk_d) decomposition» := yCells'_constraints g.pkd_y
  «Process NoteCommit inputs» := newCommitCells_constraints hinst g.commit
  «x(g_d) canonicity» := runningSumRegion_shape13 g.a_prime_range
  «x(pk_d) canonicity» := runningSumRegion_shape14 g.b3_c_prime_range
  «rho canonicity» := runningSumRegion_shape14 g.e1_f_prime_range
  «psi canonicity» := runningSumRegion_shape13 g.g1_g2_prime_range
  «NoteCommit MessagePiece b» := pieceBRegion_shape g
  «NoteCommit MessagePiece d» := pieceDRegion_shape g
  «NoteCommit MessagePiece e» := pieceERegion_shape g
  «NoteCommit MessagePiece g» := pieceGRegion_shape g
  «NoteCommit MessagePiece h» := pieceHRegion_shape g
  «NoteCommit input g_d» := inputGdRegion_shape g
  «NoteCommit input pk_d» := inputPkdRegion_shape g
  «NoteCommit input value» := inputValueRegion_shape g
  «NoteCommit input rho» := inputRhoRegion_shape g
  «NoteCommit input psi» := inputPsiRegion_shape g
  «Process NoteCommit inputs / M / z_0 (copy of message piece)» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 0 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #1» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 1 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #2» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 2 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #3» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 3 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #4» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 4 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #5» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 5 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #6» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 6 (0, 0)).1) g.commit.pieces_copy
  «Process NoteCommit inputs / M / z_0 (copy of message piece) #7» :=
    congrArg (fun ps : List (Fp × ℕ) => (ps.getD 7 (0, 0)).1) g.commit.pieces_copy
  «NoteCommit MessagePiece b / b» := rfl
  «NoteCommit MessagePiece b / b_0» := rfl
  «NoteCommit MessagePiece b / b_2» := rfl
  «NoteCommit MessagePiece b / b_3» := rfl
  «NoteCommit MessagePiece d / d» := rfl
  «NoteCommit MessagePiece d / d_1» := rfl
  «NoteCommit MessagePiece d / d_2» := rfl
  «NoteCommit MessagePiece d / d_3 = z1_d» := rfl
  «NoteCommit MessagePiece e / e» := rfl
  «NoteCommit MessagePiece e / e_0» := rfl
  «NoteCommit MessagePiece e / e_1» := rfl
  «NoteCommit MessagePiece g / g» := rfl
  «NoteCommit MessagePiece g / g_1» := rfl
  «NoteCommit MessagePiece g / g_2 = z1_g» := rfl
  «NoteCommit MessagePiece h / h» := rfl
  «NoteCommit MessagePiece h / h_0» := rfl
  «NoteCommit input g_d / b_0» := rfl
  «NoteCommit input g_d / b_1» := rfl
  «NoteCommit input g_d / a» := rfl
  «NoteCommit input g_d / a_prime» := g.a_prime_range.copy.symm
  «NoteCommit input g_d / z13_a» := rfl
  «NoteCommit input g_d / z13_a_prime» := rfl
  «NoteCommit input pk_d / b_3» := rfl
  «NoteCommit input pk_d / d_0» := rfl
  «NoteCommit input pk_d / c» := rfl
  «NoteCommit input pk_d / b3_c_prime» := g.b3_c_prime_range.copy.symm
  «NoteCommit input pk_d / z13_c» := rfl
  «NoteCommit input pk_d / z14_b3_c_prime» := rfl
  «NoteCommit input value / d_2» := rfl
  «NoteCommit input value / d3 = z1_d» := rfl
  «NoteCommit input value / e_0» := rfl
  «NoteCommit input rho / e_1» := rfl
  «NoteCommit input rho / g_0» := rfl
  «NoteCommit input rho / f» := rfl
  «NoteCommit input rho / e1_f_prime» := g.e1_f_prime_range.copy.symm
  «NoteCommit input rho / z13_f» := rfl
  «NoteCommit input rho / z14_e1_f_prime» := rfl
  «NoteCommit input psi / h_0» := rfl
  «NoteCommit input psi / g_1» := rfl
  «NoteCommit input psi / h_1» := rfl
  «NoteCommit input psi / g_2 = z1_g» := rfl
  «NoteCommit input psi / g1_g2_prime» := g.g1_g2_prime_range.copy.symm
  «NoteCommit input psi / z13_g» := rfl
  «NoteCommit input psi / z13_g1_g2_prime» := rfl

end NoteCommit

/-! ## The interface -/

/-- The cells of the namespace of the new note's commitment that the circuit ties to a
cell outside the namespace, or declares, each with its value for the points `gd` and
`pkd`, the value `v`, `rho`, `psi`, the randomness `rcm`, and the commitment `cm`. The
cell `cm_x` is the one that the namespace constrains to the instance row of `cmx`. -/
structure NoteCommitNewInterface (gd pkd : Point) (v : ℕ) (rho psi : Fp) (rcm : ℕ) (cm : Point)
    (n : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp) :
    Prop where
  /-- The copy of `x(g_d)`. -/
  gd_x : Cell.«NoteCommit input g_d».«gd_x» n.«NoteCommit input g_d» = (coords gd).1
  /-- The copy of `y(g_d)`. -/
  gd_y : Cell.«y canonicity».«copy y» n.«y(g_d) decomposition».«y canonicity» = (coords gd).2
  /-- The copy of `x(pk_d)`. -/
  pkd_x : Cell.«NoteCommit input pk_d».«pkd_x» n.«NoteCommit input pk_d» = (coords pkd).1
  /-- The copy of `y(pk_d)`. -/
  pkd_y :
    Cell.«y canonicity».«copy y» n.«y(pk_d) decomposition».«y canonicity» = (coords pkd).2
  /-- The copy of the value. -/
  value : Cell.«NoteCommit input value».«value» n.«NoteCommit input value» = (v : Fp)
  /-- The copy of `ρ`. -/
  rho : Cell.«NoteCommit input rho».«rho» n.«NoteCommit input rho» = rho
  /-- The copy of `ψ`. -/
  psi : Cell.«NoteCommit input psi».«psi» n.«NoteCommit input psi» = psi
  /-- The window cells of `rcm` are its digits in radix 8. -/
  rcm : ∀ w : ℕ, w < 85 →
    n.«Process NoteCommit inputs».«[r] R».«Full-width fixed-base mul (incomplete addition)».advice
      4 (w : ℤ) = ((rcm / 8 ^ w % 8 : ℕ) : Fp)
  /-- The `x`-coordinate of the commitment. -/
  cm_x :
    Cell.«complete point addition».«x_r» n.«Process NoteCommit inputs».«M + [r] R» =
      (coords cm).1
  /-- The `y`-coordinate of the commitment. -/
  cm_y :
    Cell.«complete point addition».«y_r» n.«Process NoteCommit inputs».«M + [r] R» =
      (coords cm).2

/-- The namespace of the new note's commitment is satisfiable for every honest input:
for every pair of points `gd` and `pkd`, every 64-bit value `v`, every `rho` and `psi`,
and every `rcm` below `2^255` whose `NoteCommit` is a point `cm`, and for instances
whose row of `cmx` holds `extract cm`, there are cells of the namespace that satisfy
it, with the inputs in the cells that copy them, the digits of `rcm` in radix 8 in the
window cells, and `cm` in the cells of the result. That the commitment is not `⊥` is
the one exceptional case. -/
theorem noteCommitNew_complete (params : Params) (consts : NoteCommitConsts params)
    (order : q • params.noteCommitR = 0) (gd pkd : Point) {v : ℕ} (hv : v < 2 ^ 64)
    (rho psi : Fp) {rcm : ℕ} (hrcm : rcm < 2 ^ 255) {cm : Point}
    (hcm : noteCommit params rcm gd pkd v rho psi = some cm)
    (instances : ℕ → ℕ → Fp) (hinst : instances 0 6 = extract cm) :
    ∃ cells : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp,
      Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Constraints
          cells instances ∧
        NoteCommitNewInterface gd pkd v rho psi rcm cm cells := by
  obtain ⟨cm', hcm', w, g⟩ :=
    Orchard.Proofs.Gadgets.NoteCommit.complete_of_ne_none (T := generatorTable)
      (k := fun w : ℕ => ((rcm / 8 ^ w % 8 : ℕ) : Fp)) (gd := gd) (pkd := pkd) (rho := rho)
      (psi := psi) (fullGeneratorTable consts.table) consts.r order hv hrcm (fun _ _ => rfl)
      (ne_of_eq_of_ne hcm (Option.some_ne_none cm))
  obtain rfl : cm' = cm := Option.some.inj (hcm'.symm.trans hcm)
  have hQ : coords params.noteCommitQ =
      (((10629404576683096409262958701336170057000067777256141967953463442979689100381 : ℕ) : Fp),
       ((22898949290933268079297281211505753011910178734473470279111609228438645877859 : ℕ) : Fp)) :=
    consts.noteCommitQ.trans (Prod.ext Nat.cast_ofNat.symm Nat.cast_ofNat.symm)
  rw [hQ] at g
  exact ⟨_, NoteCommit.newCells_constraints hinst g,
    ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, fun _ _ => rfl, rfl, rfl⟩⟩

/-- `noteCommitNew_complete` with the commitment taken from the instance row: when
`NoteCommit` of the inputs is not `⊥` and the row of `cmx` holds its `x`-coordinate,
which is one hypothesis on the instances, the commitment is some point `cm` and there
are cells of the namespace that satisfy it and hold the inputs and `cm`. -/
theorem noteCommitNew_complete_of_cmx (params : Params) (consts : NoteCommitConsts params)
    (order : q • params.noteCommitR = 0) (gd pkd : Point) {v : ℕ} (hv : v < 2 ^ 64)
    (rho psi : Fp) {rcm : ℕ} (hrcm : rcm < 2 ^ 255)
    (instances : ℕ → ℕ → Fp)
    (hinst : (noteCommit params rcm gd pkd v rho psi).map extract = some (instances 0 6)) :
    ∃ cm : Point, noteCommit params rcm gd pkd v rho psi = some cm ∧
      ∃ cells : Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Cells Fp,
        Namespace.«g★_d || pk★_d || i2lebsp_{64}(v) || i2lebsp_{255}(rho) || i2lebsp_{255}(psi) #1».Constraints
            cells instances ∧
          NoteCommitNewInterface gd pkd v rho psi rcm cm cells := by
  obtain ⟨cm, hcm, hx⟩ := Option.map_eq_some_iff.mp hinst
  exact ⟨cm, hcm, noteCommitNew_complete params consts order gd pkd hv rho psi hrcm hcm
    instances hx.symm⟩

end Orchard.Circuit.InsecurePreNu6_2
