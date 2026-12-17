module

public import Orchard.Proofs.IronwoodRecovery.View

/-!
# The bits of the encoding of a note

The encoding of a note is 17 words of 64 bits: the encodings of `g_d` and of `pk_d`,
the value, `ρ`, and `ψ`. `noteBit` is its bits in terms of those values, and the
lemmas of this module give the two bit sequences that the statement names in terms
of it: `noteRepr`, which `H^rcm` hashes (`noteRepr_eq`), and the message of
`NoteCommit`, which leaves out the top bit of `ρ` and of `ψ`
(`noteCommit_message_eq`, by `noteIndex`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Utilities Orchard.Spec

/-- Bit `k` of the encoding of a note, from the coordinates of `g_d` and of `pk_d`, the
value, `ρ`, and `ψ`. -/
def noteBit (gd pkd : Fp × Fp) (v rho psi : ℕ) (k : ℕ) : Bool :=
  if k < 255 then gd.1.val.testBit k
  else if k < 256 then gd.2.val.testBit 0
  else if k < 511 then pkd.1.val.testBit (k - 256)
  else if k < 512 then pkd.2.val.testBit 0
  else if k < 576 then v.testBit (k - 512)
  else if k < 832 then rho.testBit (k - 576)
  else psi.testBit (k - 832)

/-- Two sequences that are each given by index, one after the other. -/
theorem map_range_append {α : Type} (a b : ℕ) (f g : ℕ → α) :
    (List.range a).map f ++ (List.range b).map g
      = (List.range (a + b)).map fun k => if k < a then f k else g (k - a) := by
  rw [List.range_add, List.map_append, List.map_map]
  congr 1
  · refine List.map_congr_left fun k hk => ?_
    simp only [List.mem_range.1 hk, ↓reduceIte]
  · refine List.map_congr_left fun k _ => ?_
    simp

/-- A sequence of one element, as a sequence given by index. -/
theorem singleton_eq_map_range {α : Type} (x : α) : [x] = (List.range 1).map fun _ => x := rfl

/-- `noterepr`, as the bits of the encoding of a note. -/
theorem noteRepr_eq (gd pkd : Point) (v rho : ℕ) (psi : Fp) :
    noteRepr gd pkd v (i2lebsp 256 rho) psi
      = (List.range 1088).map (noteBit (coords gd) (coords pkd) v rho psi.val) := by
  simp only [noteRepr, reprP, i2lebsp, singleton_eq_map_range, map_range_append, Nat.reduceAdd]
  refine List.map_congr_left fun k hk => ?_
  have hk' := List.mem_range.1 hk
  simp only [noteBit]
  split_ifs <;> first | omega | exact congrArg (Nat.testBit _) (by omega)

/-- The bit of the encoding of a note that bit `m` of the message of `NoteCommit` is: the
message leaves out bit 831, the top bit of `ρ`. -/
def noteIndex (m : ℕ) : ℕ := if m < 831 then m else m + 1

/-- A sequence that is given by index, by index. -/
theorem getD_map_range {α : Type} {n i : ℕ} (f : ℕ → α) (d : α) (hi : i < n) :
    ((List.range n).map f).getD i d = f i := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_map, List.getElem?_range hi]
  rfl

/-- The message of `NoteCommit`, as the bits of the encoding of a note. -/
theorem noteCommit_message_eq (gd pkd : Point) (v rho : ℕ) (psi : Fp) :
    reprP gd ++ reprP pkd ++ i2lebsp 64 v ++ i2lebsp 255 rho ++ i2lebsp 255 psi.val
      = (List.range 1086).map fun m =>
        noteBit (coords gd) (coords pkd) v rho psi.val (noteIndex m) := by
  simp only [noteIndex, reprP, i2lebsp, singleton_eq_map_range, map_range_append, Nat.reduceAdd]
  refine List.map_congr_left fun k hk => ?_
  have hk' := List.mem_range.1 hk
  simp only [noteBit]
  split_ifs <;> first | omega | exact congrArg (Nat.testBit _) (by omega)

end Orchard.Circuit.IronwoodRecovery
