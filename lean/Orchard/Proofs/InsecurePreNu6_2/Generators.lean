-- Replayed from Orchard/Proofs/FixedPostNu6_2/Generators.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Generators
public import Orchard.Proofs.InsecurePreNu6_2.Constants

/-!
# The constants of the circuit are those of the generators

`constants` proves `Constants` of `Orchard.Proofs.generators`: the numbers that this
transcription fixes are derived from the points whose coordinates the implementation
has. The window tables and the starting points are those that
`Orchard/Proofs/Generators.lean` proves the same of. The lookup table is the table of
the coordinates of the Sinsemilla generators, row for row, which the kernel evaluates
(`generatorTable_eq`).
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Sinsemilla
open Orchard.Spec Orchard.Proofs

set_option maxRecDepth 1000000 in
/-- The circuit's lookup table holds, in row `j`, `j` and the coordinates of `S(j)`. -/
theorem generatorTable_eq :
    (Table.«generator_table» : List (Fp × Fp × Fp)) =
      HashToPoint.Cert.rows Generators.sinsemillaS := by
  decide +kernel

/-- The Sinsemilla generators of `generators` are those of the lookup table of the
circuit. -/
theorem sinsemillaConstants : SinsemillaConstants generators := by
  unfold SinsemillaConstants
  rw [generatorTable_eq]
  exact Generators.sinsemillaS_table

/-- The constants that the circuit fixes are derived from `generators`. -/
theorem constants : Constants generators where
  merkle := ⟨sinsemillaConstants, Generators.coords_merkleCRHQ⟩
  commitIvk :=
    ⟨sinsemillaConstants, Generators.coords_commitIvkQ, Generators.commitIvkR_table⟩
  noteCommit :=
    ⟨sinsemillaConstants, Generators.coords_noteCommitQ, Generators.noteCommitR_table⟩
  valueCommit := ⟨Generators.valueCommitV_table, Generators.valueCommitR_table⟩
  nullifierK := Generators.nullifierK_table
  spendAuthG := Generators.spendAuthG_table

end Orchard.Circuit.InsecurePreNu6_2
