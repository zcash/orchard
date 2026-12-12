-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/NoteCommit/Base.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.NoteCommit.Rows
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Lookup
public import Orchard.Proofs.Sound.InsecurePreNu6_2.Ecc
public import Orchard.Proofs.InsecurePreNu6_2.Constants
public import Orchard.Proofs.Gadgets.Merkle
public import Orchard.Proofs.Sound.Gadgets.NoteCommit
public import Halo2.Gadgets.Sinsemilla.Commit

/-!
# The NoteCommit gadget in the `InsecurePreNu6_2` circuit: what the two calls share

`note_commit` of the Orchard circuit is called twice, for the old note and for the new
one. The two calls are namespaces of different types, since each commits on a
Sinsemilla chip of its own, and the new note's commitment is tied to a public input.
Their gates, the shapes of their other regions, and their two `y_canonicity`
namespaces are the same definitions. This module holds what both calls use.

- `note_commit_y_canonicity` is the contract of `y_canonicity`
  (`Orchard.Proofs.Gadgets.NoteCommit.YCanonicity.Contract`) from its five regions,
  and `Namespace.«y(g_d) decomposition».contract` and
  `Namespace.«y(pk_d) decomposition».contract` are that contract over the two
  namespaces of a commitment, whose equalities join the regions.
- `note_commit_regions` is the contract of the gadget
  (`Orchard.Proofs.Gadgets.NoteCommit.Contract`) from the gates of its regions, the
  shapes of its range checks, the equalities between their cells, the contract of its
  commitment (`Halo2.Gadgets.Sinsemilla.Commit.Contract`) over the running sum `z` of
  the hash, and the contracts of `y_canonicity`. `NoteCommit/Old.lean` and
  `NoteCommit/New.lean` apply it to the namespace of each call, whose fields state
  every hypothesis.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Halo2.Gadgets.Utilities Halo2.Gadgets.Sinsemilla
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed

/-! ## `y_canonicity` -/

/-- `y_canonicity`: the region `y canonicity` (`ry`), the range checks of `k_0` and
`k_2`, and the decompositions of `j` and `j'` satisfy its constraints, by the contracts
of the range checks and the polynomials of the gate `y coordinate checks`, and so
provide its contract: the witnessed bit is the low bit of the natural number of `y`.
The Boolean check of the bit, which the gate of the message piece that holds it makes,
is the hypothesis `hlsb`. -/
theorem note_commit_y_canonicity {ry rk0 rk2 rj rj' : Region Fp}
    (g : Gate.«y coordinate checks» ry 0) (hk0 : Shape.«Range check 9 bits» rk0)
    (hk2 : Shape.«Range check 4 bits» rk2) (hj : Shape.«Witness element #2» rj)
    (hj' : Shape.«Witness element» rj')
    (jk0 : ry.advice 7 0 = rk0.advice 9 0) (jk2 : ry.advice 8 0 = rk2.advice 9 0)
    (jj : ry.advice 5 1 = rj.advice 9 0) (jz1 : ry.advice 6 1 = rj.advice 9 1)
    (jz13 : ry.advice 7 1 = rj.advice 9 13) (jj' : ry.advice 8 1 = rj'.advice 9 0)
    (jz13' : ry.advice 9 1 = rj'.advice 9 13)
    (hlsb : IsBool (ry.advice 6 0)) :
    Gadgets.NoteCommit.YCanonicity.Contract (ry.advice 5 0) (ry.advice 6 0) := by
  have j_check : ry.advice 5 1 - (ry.advice 6 0 + ry.advice 7 0 * 2 + ry.advice 6 1 * 1024) = 0 :=
    g.«j_check»
  have y_check : ry.advice 5 0 - (ry.advice 5 1 + ry.advice 8 0 * ((2 ^ 250 : ℕ) : Fp) +
      ry.advice 9 0 * ((2 ^ 254 : ℕ) : Fp)) = 0 := g.«y_check»
  have j_prime : ry.advice 5 1 + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) -
      ry.advice 8 1 = 0 := g.«j_prime_check»
  have c1 : ry.advice 9 0 * ry.advice 8 0 = 0 := g.«k_3 = 1 => k_2 = 0»
  have c2 : ry.advice 9 0 * ry.advice 7 1 = 0 := g.«k_3 = 1 => z13_j = 0»
  have c3 : ry.advice 9 0 * ry.advice 9 1 = 0 := g.«k_3 = 1 => z13_j_prime = 0»
  rw [jz1] at j_check
  rw [jz13] at c2
  rw [jz13'] at c3
  exact Gadgets.NoteCommit.YCanonicity.sound (k0 := ry.advice 7 0) (k2 := ry.advice 8 0)
    (k3 := ry.advice 9 0) (j := ry.advice 5 1) (j' := ry.advice 8 1) (zj := rangeCells rj)
    (zj' := rangeCells rj')
    { k0_range := by rw [jk0]; exact hk0.contract
      k2_range := by rw [jk2]; exact hk2.contract
      j_range := by rw [jj]; exact hj.contract
      j_prime_range := by rw [jj']; exact hj'.contract
      lsb_bool := hlsb
      k3_check := g.«k3_check»
      j_check := j_check
      y_check := y_check
      j_prime_check := j_prime
      k3_k2 := c1
      k3_z13_j := c2
      k3_z13_j_prime := c3 }

/-- `y_canonicity` of `g_d` in a note commitment: the copy of `y` in its
region `y canonicity` has the witnessed bit as its low bit, when that bit is Boolean. -/
theorem Namespace.«y(g_d) decomposition».contract
    {n : Namespace.«y(g_d) decomposition».Cells Fp}
    (h : Namespace.«y(g_d) decomposition».Constraints n)
    (hlsb : IsBool (Cell.«y canonicity».«witness LSB» n.«y canonicity»)) :
    Gadgets.NoteCommit.YCanonicity.Contract (Cell.«y canonicity».«copy y» n.«y canonicity»)
      (Cell.«y canonicity».«witness LSB» n.«y canonicity») :=
  note_commit_y_canonicity h.«y canonicity».«y coordinate checks @ 0» h.«k_0» h.«k_2»
    h.«Decompose j = LSB + (2)k_0 + (2^10)k_1» h.«j_prime = j + 2^130 - t_P»
    h.«y canonicity / copy k_0» h.«y canonicity / copy k_2» h.«y canonicity / copy j»
    h.«y canonicity / copy z1_j» h.«y canonicity / copy z13_j» h.«y canonicity / copy j_prime»
    h.«y canonicity / copy z13_j_prime» hlsb

/-- `y_canonicity` of `pk_d` in a note commitment: the copy of `y` in its
region `y canonicity` has the witnessed bit as its low bit, when that bit is Boolean. -/
theorem Namespace.«y(pk_d) decomposition».contract
    {n : Namespace.«y(pk_d) decomposition».Cells Fp}
    (h : Namespace.«y(pk_d) decomposition».Constraints n)
    (hlsb : IsBool (Cell.«y canonicity».«witness LSB» n.«y canonicity»)) :
    Gadgets.NoteCommit.YCanonicity.Contract (Cell.«y canonicity».«copy y» n.«y canonicity»)
      (Cell.«y canonicity».«witness LSB» n.«y canonicity») :=
  note_commit_y_canonicity h.«y canonicity».«y coordinate checks @ 0» h.«k_0» h.«k_2»
    h.«Decompose j = LSB + (2)k_0 + (2^10)k_1» h.«j_prime = j + 2^130 - t_P»
    h.«y canonicity / copy k_0» h.«y canonicity / copy k_2» h.«y canonicity / copy j»
    h.«y canonicity / copy z1_j» h.«y canonicity / copy z13_j» h.«y canonicity / copy j_prime»
    h.«y canonicity / copy z13_j_prime» hlsb

/-! ## The gadget -/

/-- The contract of `note_commit` from its regions: `NoteCommit MessagePiece b`, `d`,
`e`, `g`, `h` (`rb`, `rd`, `re`, `rg`, `rhh`), `NoteCommit input g_d`, `pk_d`, `value`,
`rho`, `psi` (`rgd`, `rpk`, `rv`, `rrho`, `rpsi`), the short range checks of `b_0`,
`b_3`, `d_2`, `e_0`, `e_1`, `g_1`, `h_0`, and the range checks of the four primed
canonicity values, with the equalities that join them. The commitment is given by its
contract, over the cells `z` of the running sum of its hash by row, the window cells
`k`, and the output cells `cm`. The cells `b_2` and `d_1` are the low bits of `gdy` and
`pkdy` by the contract of `y_canonicity`. -/
theorem note_commit_regions {S : ℕ → Point} {Q R : Point} {z k : ℕ → Fp} {cm : Fp × Fp}
    {rb rd re rg rhh rgd rpk rv rrho rpsi : Region Fp}
    {sb0 sb3 sd2 se0 se1 sg1 sh0 wa wbc wef wgg : Region Fp}
    (commit : Commit.Contract S Q R
      [(z 0, 25), (z 25, 1), (z 26, 25), (z 51, 6), (z 57, 1), (z 58, 25), (z 83, 25),
       (z 108, 1)] k
      [(List.range' 0 25).map z, (List.range' 25 1).map z, (List.range' 26 25).map z,
       (List.range' 51 6).map z, (List.range' 57 1).map z, (List.range' 58 25).map z,
       (List.range' 83 25).map z, (List.range' 108 1).map z] cm)
    (gb : Gate.«NoteCommit MessagePiece b» rb 0)
    (gd : Gate.«NoteCommit MessagePiece d» rd 0)
    (ge : Gate.«NoteCommit MessagePiece e» re 0)
    (gg : Gate.«NoteCommit MessagePiece g» rg 0)
    (gh : Gate.«NoteCommit MessagePiece h» rhh 0)
    (ggd : Gate.«NoteCommit input g_d» rgd 0)
    (gpk : Gate.«NoteCommit input pk_d» rpk 0)
    (gv : Gate.«NoteCommit input value» rv 0)
    (grho : Gate.«NoteCommit input rho» rrho 0)
    (gpsi : Gate.«NoteCommit input psi» rpsi 0)
    (hb0 : Shape.«Range check 4 bits» sb0) (hb3 : Shape.«Range check 4 bits» sb3)
    (hd2 : Shape.«Range check 8 bits» sd2) (he0 : Shape.«Range check 6 bits» se0)
    (he1 : Shape.«Range check 4 bits» se1) (hg1 : Shape.«Range check 9 bits» sg1)
    (hh0 : Shape.«Range check 5 bits» sh0)
    (hwa : Shape.«Witness element» wa) (hwbc : Shape.«Witness element #1» wbc)
    (hwef : Shape.«Witness element #1» wef) (hwgg : Shape.«Witness element» wgg)
    (ja : z 0 = rgd.advice 8 0)
    (jb : z 25 = rb.advice 6 0)
    (jc : z 26 = rpk.advice 8 0)
    (jd : z 51 = rd.advice 6 0)
    (je : z 57 = re.advice 6 0)
    (jf : z 58 = rrho.advice 8 0)
    (jg : z 83 = rg.advice 6 0)
    (jh : z 108 = rhh.advice 6 0)
    (jb0 : rb.advice 7 0 = sb0.advice 9 0)
    (jb0' : rgd.advice 7 0 = sb0.advice 9 0)
    (jb1 : rgd.advice 7 1 = rb.advice 8 0)
    (jb3 : rb.advice 8 1 = sb3.advice 9 0)
    (jb3' : rpk.advice 7 0 = sb3.advice 9 0)
    (jd0 : rpk.advice 7 1 = rd.advice 7 0)
    (jd2 : rd.advice 7 1 = sd2.advice 9 0)
    (jd2' : rv.advice 7 0 = sd2.advice 9 0)
    (jd3 : rd.advice 8 1 = z 52)
    (jd3' : rv.advice 8 0 = z 52)
    (je0 : re.advice 7 0 = se0.advice 9 0)
    (je0' : rv.advice 9 0 = se0.advice 9 0)
    (je1 : re.advice 8 0 = se1.advice 9 0)
    (je1' : rrho.advice 7 0 = se1.advice 9 0)
    (jg0 : rrho.advice 7 1 = rg.advice 7 0)
    (jg1 : rg.advice 6 1 = sg1.advice 9 0)
    (jg1' : rpsi.advice 7 0 = sg1.advice 9 0)
    (jg2 : rg.advice 7 1 = z 84)
    (jg2' : rpsi.advice 8 0 = z 84)
    (jh0 : rhh.advice 7 0 = sh0.advice 9 0)
    (jh0' : rpsi.advice 6 1 = sh0.advice 9 0)
    (jh1 : rpsi.advice 7 1 = rhh.advice 8 0)
    (ja' : rgd.advice 8 1 = wa.advice 9 0)
    (jza : rgd.advice 9 0 = z 13)
    (jza' : rgd.advice 9 1 = wa.advice 9 13)
    (jbc' : rpk.advice 8 1 = wbc.advice 9 0)
    (jzc : rpk.advice 9 0 = z 39)
    (jzbc' : rpk.advice 9 1 = wbc.advice 9 14)
    (jef' : rrho.advice 8 1 = wef.advice 9 0)
    (jzf : rrho.advice 9 0 = z 71)
    (jzef' : rrho.advice 9 1 = wef.advice 9 14)
    (jgg' : rpsi.advice 8 1 = wgg.advice 9 0)
    (jzg : rpsi.advice 9 0 = z 96)
    (jzgg' : rpsi.advice 9 1 = wgg.advice 9 13)
    {gdy pkdy : Fp}
    (hgdy : Gadgets.NoteCommit.YCanonicity.Contract gdy (rb.advice 7 1))
    (hpkdy : Gadgets.NoteCommit.YCanonicity.Contract pkdy (rd.advice 8 0)) :
    Gadgets.NoteCommit.Contract S Q R (rgd.advice 6 0, gdy) (rpk.advice 6 0, pkdy)
      (rv.advice 6 0) (rrho.advice 6 0) (rpsi.advice 6 0) k cm := by
  have b_dec : rb.advice 6 0 - (rb.advice 7 0 + rb.advice 8 0 * 16 + rb.advice 7 1 * 32 +
      rb.advice 8 1 * 64) = 0 := gb.«decomposition»
  have d_dec : rd.advice 6 0 - (rd.advice 7 0 + rd.advice 8 0 * 2 + rd.advice 7 1 * 4 +
      rd.advice 8 1 * 1024) = 0 := gd.«decomposition»
  have e_dec : re.advice 6 0 - (re.advice 7 0 + re.advice 8 0 * 64) = 0 := ge.«decomposition»
  have g_dec : rg.advice 6 0 - (rg.advice 7 0 + rg.advice 6 1 * 2 + rg.advice 7 1 * 1024) = 0 :=
    gg.«decomposition»
  have h_dec : rhh.advice 6 0 - (rhh.advice 7 0 + rhh.advice 8 0 * 32) = 0 := gh.«decomposition»
  have gd_dec : rgd.advice 8 0 + rgd.advice 7 0 * ((2 ^ 250 : ℕ) : Fp) +
      rgd.advice 7 1 * ((2 ^ 254 : ℕ) : Fp) - rgd.advice 6 0 = 0 := ggd.«decomposition»
  have gd_prime : rgd.advice 8 0 + ((2 ^ 130 : ℕ) : Fp) - -((2 ^ 254 : ℕ) : Fp) -
      rgd.advice 8 1 = 0 := ggd.«a_prime_check»
  have gd_c1 : rgd.advice 7 1 * rgd.advice 7 0 = 0 := ggd.«b_1 = 1 => b_0»
  have gd_c2 : rgd.advice 7 1 * rgd.advice 9 0 = 0 := ggd.«b_1 = 1 => z13_a»
  have gd_c3 : rgd.advice 7 1 * rgd.advice 9 1 = 0 := ggd.«b_1 = 1 => z13_a_prime»
  have pk_dec : rpk.advice 7 0 + rpk.advice 8 0 * 16 + rpk.advice 7 1 * ((2 ^ 254 : ℕ) : Fp) -
      rpk.advice 6 0 = 0 := gpk.«decomposition»
  have pk_prime : rpk.advice 7 0 + rpk.advice 8 0 * 16 + ((2 ^ 140 : ℕ) : Fp) -
      -((2 ^ 254 : ℕ) : Fp) - rpk.advice 8 1 = 0 := gpk.«b3_c_prime_check»
  have pk_c1 : rpk.advice 7 1 * rpk.advice 9 0 = 0 := gpk.«d_0 = 1 => z13_c»
  have pk_c2 : rpk.advice 7 1 * rpk.advice 9 1 = 0 := gpk.«d_0 = 1 => z14_b3_c_prime»
  have v_dec : rv.advice 7 0 + rv.advice 8 0 * 256 + rv.advice 9 0 * ((2 ^ 58 : ℕ) : Fp) -
      rv.advice 6 0 = 0 := gv.«value_check»
  have rho_dec : rrho.advice 7 0 + rrho.advice 8 0 * 16 +
      rrho.advice 7 1 * ((2 ^ 254 : ℕ) : Fp) - rrho.advice 6 0 = 0 := grho.«decomposition»
  have rho_prime : rrho.advice 7 0 + rrho.advice 8 0 * 16 + ((2 ^ 140 : ℕ) : Fp) -
      -((2 ^ 254 : ℕ) : Fp) - rrho.advice 8 1 = 0 := grho.«e1_f_prime_check»
  have rho_c1 : rrho.advice 7 1 * rrho.advice 9 0 = 0 := grho.«g_0 = 1 => z13_f»
  have rho_c2 : rrho.advice 7 1 * rrho.advice 9 1 = 0 := grho.«g_0 = 1 => z14_e1_f_prime»
  have psi_dec : rpsi.advice 7 0 + rpsi.advice 8 0 * 512 +
      rpsi.advice 6 1 * ((2 ^ 249 : ℕ) : Fp) + rpsi.advice 7 1 * ((2 ^ 254 : ℕ) : Fp) -
      rpsi.advice 6 0 = 0 := gpsi.«decomposition»
  have psi_prime : rpsi.advice 7 0 + rpsi.advice 8 0 * 512 + ((2 ^ 130 : ℕ) : Fp) -
      -((2 ^ 254 : ℕ) : Fp) - rpsi.advice 8 1 = 0 := gpsi.«g1_g2_prime_check»
  have psi_c1 : rpsi.advice 7 1 * rpsi.advice 6 1 = 0 := gpsi.«h_1 = 1 => h_0»
  have psi_c2 : rpsi.advice 7 1 * rpsi.advice 9 0 = 0 := gpsi.«h_1 = 1 => z13_g»
  have psi_c3 : rpsi.advice 7 1 * rpsi.advice 9 1 = 0 := gpsi.«h_1 = 1 => z13_g1_g2_prime»
  rw [← jb] at b_dec
  rw [← jd, jd3] at d_dec
  rw [← je] at e_dec
  rw [← jg, jg2] at g_dec
  rw [← jh] at h_dec
  rw [← ja, jb0', ← jb0, jb1] at gd_dec
  rw [← ja] at gd_prime
  rw [jb1, jb0', ← jb0] at gd_c1
  rw [jb1, jza] at gd_c2
  rw [jb1] at gd_c3
  rw [jb3', ← jb3, ← jc, jd0] at pk_dec
  rw [jb3', ← jb3, ← jc] at pk_prime
  rw [jd0, jzc] at pk_c1
  rw [jd0] at pk_c2
  rw [jd2', ← jd2, jd3', je0', ← je0] at v_dec
  rw [je1', ← je1, ← jf, jg0] at rho_dec
  rw [je1', ← je1, ← jf] at rho_prime
  rw [jg0, jzf] at rho_c1
  rw [jg0] at rho_c2
  rw [jg1', ← jg1, jg2', jh0', ← jh0, jh1] at psi_dec
  rw [jg1', ← jg1, jg2'] at psi_prime
  rw [jh1, jh0', ← jh0] at psi_c1
  rw [jh1, jzg] at psi_c2
  rw [jh1] at psi_c3
  rw [jza'] at gd_c3
  rw [jzbc'] at pk_c2
  rw [jzef'] at rho_c2
  rw [jzgg'] at psi_c3
  exact Gadgets.NoteCommit.sound (a := z 0) (b := z 25) (c := z 26) (d := z 51) (e := z 57)
    (f := z 58) (g := z 83) (h := z 108)
    (b0 := rb.advice 7 0) (b1 := rb.advice 8 0) (b2 := rb.advice 7 1) (b3 := rb.advice 8 1)
    (d0 := rd.advice 7 0) (d1 := rd.advice 8 0) (d2 := rd.advice 7 1)
    (e0 := re.advice 7 0) (e1 := re.advice 8 0) (g0 := rg.advice 7 0) (g1 := rg.advice 6 1)
    (h0 := rhh.advice 7 0) (h1 := rhh.advice 8 0)
    (z13_a := z 13) (z13_c := z 39) (z1_d := z 52) (z13_f := z 71) (z1_g := z 84)
    (z13_g := z 96)
    (a' := rgd.advice 8 1) (bc' := rpk.advice 8 1) (ef' := rrho.advice 8 1)
    (gg' := rpsi.advice 8 1) (za' := rangeCells wa) (zbc' := rangeCells wbc)
    (zef' := rangeCells wef) (zgg' := rangeCells wgg)
    { commit_contract := commit
      z13_a_copy := rfl
      z13_c_copy := rfl
      z1_d_copy := rfl
      z13_f_copy := rfl
      z1_g_copy := rfl
      z13_g_copy := rfl
      b0_range := by rw [jb0]; exact hb0.contract
      b3_range := by rw [jb3]; exact hb3.contract
      d2_range := by rw [jd2]; exact hd2.contract
      e0_range := by rw [je0]; exact he0.contract
      e1_range := by rw [je1]; exact he1.contract
      g1_range := by rw [jg1]; exact hg1.contract
      h0_range := by rw [jh0]; exact hh0.contract
      gd_y := hgdy
      pkd_y := hpkdy
      a_prime_range := by rw [ja']; exact hwa.contract
      b3_c_prime_range := by rw [jbc']; exact hwbc.contract
      e1_f_prime_range := by rw [jef']; exact hwef.contract
      g1_g2_prime_range := by rw [jgg']; exact hwgg.contract
      b1_bool := gb.«bool_check b_1»
      d0_bool := gd.«bool_check d_0»
      g0_bool := gg.«bool_check g_0»
      h1_bool := gh.«bool_check h_1»
      b_decomposition := b_dec
      d_decomposition := d_dec
      e_decomposition := e_dec
      g_decomposition := g_dec
      h_decomposition := h_dec
      gd_decomposition := gd_dec
      a_prime_check := gd_prime
      b1_b0 := gd_c1
      b1_z13_a := gd_c2
      b1_z13_a_prime := gd_c3
      pkd_decomposition := pk_dec
      b3_c_prime_check := pk_prime
      d0_z13_c := pk_c1
      d0_z14_b3_c_prime := pk_c2
      value_check := v_dec
      rho_decomposition := rho_dec
      e1_f_prime_check := rho_prime
      g0_z13_f := rho_c1
      g0_z14_e1_f_prime := rho_c2
      psi_decomposition := psi_dec
      g1_g2_prime_check := psi_prime
      h1_h0 := psi_c1
      h1_z13_g := psi_c2
      h1_z13_g1_g2_prime := psi_c3 }

end Orchard.Circuit.InsecurePreNu6_2
