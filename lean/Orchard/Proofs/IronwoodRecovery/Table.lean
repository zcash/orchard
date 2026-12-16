module

public import Orchard.Circuit.IronwoodRecovery
public import Halo2.Gadgets.Utilities.Range
public import Halo2.Gadgets.Utilities.Lemmas

/-!
# The words of the Sinsemilla generator table

The table `Sinsemilla generators` has four columns and 1025 rows: the row
`(0, 0, 0, 0)`, and then the rows `(1, w, x, y)` for the words `w = 0, …, 1023` in
order. The second component of every row is a natural number less than `2^10`. The
table is literal rows, so this is proved once here, chunk by chunk, for everything
that reads a lookup into its second column.

`generatorTable` is the table over the base field, and `rangeWords` is its second
column, which is the table of the lookup range check (`rangeWords_rangeTable`). That
column is the word `0` and then the words `0, …, 1023` in order (`rangeWords_eq`): it
is the 10-bit range table with the word of the first row before it, so it is not that
table, and it holds the same words (`mem_rangeWords_iff`). It holds only 10-bit
words, which is what the range check needs to bound a word, and it holds every 10-bit
word (`rangeWords_fullRangeTable`), which is what an assignment needs. The lookup
argument of the range check holds where none of its selectors is enabled
(`Lookup.lookup8.disabled_holds`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets

/-- Proves that the second component of every row of a literal table is a natural
number less than the stated bound. -/
local macro "rows_tac" : tactic =>
  `(tactic| repeat' first
    | exact List.forall_mem_nil _
    | refine List.forall_mem_cons.2 ⟨⟨_, by decide, rfl⟩, ?_⟩)

/-- The second component of every row of the chunk `rows0` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows0_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows0 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows0
  rows_tac

/-- The second component of every row of the chunk `rows128` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows128_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows128 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows128
  rows_tac

/-- The second component of every row of the chunk `rows256` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows256_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows256 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows256
  rows_tac

/-- The second component of every row of the chunk `rows384` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows384_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows384 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows384
  rows_tac

/-- The second component of every row of the chunk `rows512` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows512_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows512 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows512
  rows_tac

/-- The second component of every row of the chunk `rows640` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows640_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows640 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows640
  rows_tac

/-- The second component of every row of the chunk `rows768` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows768_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows768 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows768
  rows_tac

/-- The second component of every row of the chunk `rows896` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows896_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows896 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows896
  rows_tac

/-- The second component of every row of the chunk `rows1024` of the generator table is
a 10-bit word. -/
theorem Table.«Sinsemilla generators».rows1024_below :
    ∀ row ∈ (Table.«Sinsemilla generators».rows1024 :
      List (Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp × Halo2.Gadgets.Pasta.Fp ×
        Halo2.Gadgets.Pasta.Fp)),
      Below (2 ^ 10) row.2.1 := by
  unfold Table.«Sinsemilla generators».rows1024
  rows_tac

/-- The second component of every row of the generator table is a 10-bit word. -/
theorem Table.«Sinsemilla generators».below {f w x y : Halo2.Gadgets.Pasta.Fp}
    (h : (f, w, x, y) ∈ (Table.«Sinsemilla generators» : List _)) : Below (2 ^ 10) w := by
  unfold Table.«Sinsemilla generators» at h
  simp only [List.mem_append] at h
  rcases h with (((((((h | h) | h) | h) | h) | h) | h) | h) | h
  · exact Table.«Sinsemilla generators».rows0_below _ h
  · exact Table.«Sinsemilla generators».rows128_below _ h
  · exact Table.«Sinsemilla generators».rows256_below _ h
  · exact Table.«Sinsemilla generators».rows384_below _ h
  · exact Table.«Sinsemilla generators».rows512_below _ h
  · exact Table.«Sinsemilla generators».rows640_below _ h
  · exact Table.«Sinsemilla generators».rows768_below _ h
  · exact Table.«Sinsemilla generators».rows896_below _ h
  · exact Table.«Sinsemilla generators».rows1024_below _ h

section Fp
open Halo2.Gadgets Halo2.Gadgets.Pasta

/-- The lookup table of the Sinsemilla generators, over the base field. -/
abbrev generatorTable : List (Fp × Fp × Fp × Fp) := Table.«Sinsemilla generators»

/-- The table of the lookup range check: the second column of the generator table. -/
abbrev rangeWords : List Fp :=
  (Table.«Sinsemilla generators» : List (Fp × Fp × Fp × Fp)).map fun row => row.2.1

/-- The table of the lookup range check holds 10-bit words. -/
theorem rangeWords_rangeTable : RangeTable 10 rangeWords := by
  intro t ht
  obtain ⟨⟨f, w, x, y⟩, hm, rfl⟩ := List.mem_map.1 ht
  exact Table.«Sinsemilla generators».below hm

/-- The table of the lookup range check is the word of the first row of the generator
table, which is zero, and then the 10-bit range table: the words `0, …, 1023`, in
order. -/
theorem rangeWords_eq : rangeWords = 0 :: rangeTable 10 := by
  decide +kernel

/-- A word is in the table of the lookup range check exactly when it is a 10-bit
word. -/
theorem mem_rangeWords_iff {t : Fp} : t ∈ rangeWords ↔ Below (2 ^ 10) t := by
  rw [rangeWords_eq, List.mem_cons, mem_rangeTable_iff]
  refine ⟨fun h => h.elim (fun h0 => ?_) id, Or.inr⟩
  rw [h0]
  exact Below.zero (by decide)

/-- The table of the lookup range check holds every 10-bit word. -/
theorem rangeWords_fullRangeTable : FullRangeTable 10 rangeWords :=
  fun _ h => mem_rangeWords_iff.mpr h

/-- A lookup of one expression into the second column of the generator table holds of
a word of the table of the lookup range check. -/
theorem lookup_of_mem_rangeWords {e : Fp} (h : e ∈ rangeWords) :
    ∃ f w x y : Fp, All [(f, w, x, y) ∈ (Table.«Sinsemilla generators» : List _), e = w] := by
  obtain ⟨⟨f, w, x, y⟩, hmem, rfl⟩ := List.mem_map.mp h
  exact ⟨f, w, x, y, hmem, rfl, trivial⟩

/-- Lookup 8 holds of the rows where none of its selectors is enabled: zero is in the
second column of the table. -/
theorem Lookup.lookup8.disabled_holds : Lookup.lookup8.disabled (F := Fp) :=
  lookup_of_mem_rangeWords (rangeWords_fullRangeTable _ (Below.natCast (by decide)))

end Fp

end Orchard.Circuit.IronwoodRecovery
