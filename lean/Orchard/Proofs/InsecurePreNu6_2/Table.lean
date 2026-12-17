-- Replayed from Orchard/Proofs/FixedPostNu6_2/Table.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Circuit.InsecurePreNu6_2
public import Halo2.Gadgets.Utilities.Range
public import Halo2.Gadgets.Utilities.Lemmas

/-!
# The words of the Sinsemilla generator table

Every row `(w, x, y)` of the lookup table has as `w` a natural number less than
`2^10`. The table is 1024 literal rows, so this is proved once here, chunk by
chunk, for everything that reads a lookup.

`generatorTable` is the table over the base field, and `rangeWords` is its first
column, which is the table of the lookup range check (`rangeWords_rangeTable`). That
column is the words `0, …, 1023` in order (`rangeWords_eq`), so it holds every 10-bit
word (`rangeWords_fullRangeTable`), and each lookup argument holds where none of its
selectors is enabled (`Lookup.lookup0.disabled_holds` and the two after it).
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets

/-- Proves that the first component of every row of a literal table is a natural
number less than the stated bound. -/
local macro "rows_tac" : tactic =>
  `(tactic| repeat' first
    | exact List.forall_mem_nil _
    | refine List.forall_mem_cons.2 ⟨⟨_, by decide, rfl⟩, ?_⟩)

/-- The first component of every row of the chunk `rows0` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows0_below :
    ∀ row ∈ (Table.«generator_table».rows0 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows0
  rows_tac

/-- The first component of every row of the chunk `rows128` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows128_below :
    ∀ row ∈ (Table.«generator_table».rows128 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows128
  rows_tac

/-- The first component of every row of the chunk `rows256` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows256_below :
    ∀ row ∈ (Table.«generator_table».rows256 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows256
  rows_tac

/-- The first component of every row of the chunk `rows384` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows384_below :
    ∀ row ∈ (Table.«generator_table».rows384 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows384
  rows_tac

/-- The first component of every row of the chunk `rows512` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows512_below :
    ∀ row ∈ (Table.«generator_table».rows512 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows512
  rows_tac

/-- The first component of every row of the chunk `rows640` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows640_below :
    ∀ row ∈ (Table.«generator_table».rows640 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows640
  rows_tac

/-- The first component of every row of the chunk `rows768` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows768_below :
    ∀ row ∈ (Table.«generator_table».rows768 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows768
  rows_tac

/-- The first component of every row of the chunk `rows896` of the generator table is a
10-bit word. -/
theorem Table.«generator_table».rows896_below :
    ∀ row ∈ (Table.«generator_table».rows896 : List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.1 := by
  unfold Table.«generator_table».rows896
  rows_tac

/-- The first component of every row of the generator table is a 10-bit word. -/
theorem Table.«generator_table».below {w x y : Halo2.Gadgets.Pasta.Fp}
    (h : (w, x, y) ∈ (Table.«generator_table» : List _)) : Below (2 ^ 10) w := by
  unfold Table.«generator_table» at h
  simp only [List.mem_append] at h
  rcases h with ((((((h | h) | h) | h) | h) | h) | h) | h
  · exact Table.«generator_table».rows0_below _ h
  · exact Table.«generator_table».rows128_below _ h
  · exact Table.«generator_table».rows256_below _ h
  · exact Table.«generator_table».rows384_below _ h
  · exact Table.«generator_table».rows512_below _ h
  · exact Table.«generator_table».rows640_below _ h
  · exact Table.«generator_table».rows768_below _ h
  · exact Table.«generator_table».rows896_below _ h

section Fp
open Halo2.Gadgets Halo2.Gadgets.Pasta

/-- The lookup table of the circuit, over the base field. -/
abbrev generatorTable : List (Fp × Fp × Fp) := Table.«generator_table»

/-- The table of the lookup range check: the first column of the generator table. -/
abbrev rangeWords : List Fp := (Table.«generator_table» : List (Fp × Fp × Fp)).map Prod.fst

/-- The table of the lookup range check holds 10-bit words. -/
theorem rangeWords_rangeTable : RangeTable 10 rangeWords := by
  intro t ht
  obtain ⟨⟨w, x, y⟩, hm, rfl⟩ := List.mem_map.1 ht
  exact Table.«generator_table».below hm

/-- The table of the lookup range check is the 10-bit range table: the words
`0, …, 1023`, in order. -/
theorem rangeWords_eq : rangeWords = rangeTable 10 := by
  decide +kernel

/-- The table of the lookup range check holds every 10-bit word. -/
theorem rangeWords_fullRangeTable : FullRangeTable 10 rangeWords := by
  rw [rangeWords_eq]
  exact rangeTable_fullRangeTable 10

/-- Lookup 0 holds of the rows where none of its selectors is enabled: zero is in the
first column of the table. -/
theorem Lookup.lookup0.disabled_holds : Lookup.lookup0.disabled (F := Fp) :=
  lookup_of_mem_fst (rangeWords_fullRangeTable _ (Below.natCast (by decide)))

/-- Lookup 1 holds of the rows where its selector is not enabled: its constant inputs
are the first row of the table. -/
theorem Lookup.lookup1.disabled_holds : Lookup.lookup1.disabled (F := Fp) :=
  lookup₃_of_mem (by decide +kernel)

/-- Lookup 2 holds of the rows where its selector is not enabled: its constant inputs
are the first row of the table. -/
theorem Lookup.lookup2.disabled_holds : Lookup.lookup2.disabled (F := Fp) :=
  lookup₃_of_mem (by decide +kernel)

end Fp

end Orchard.Circuit.InsecurePreNu6_2
