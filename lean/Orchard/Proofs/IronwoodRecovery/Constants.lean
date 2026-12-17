module

public import Halo2.Gadgets.Ecc.CompleteCurve.Sinsemilla
public import Orchard.Spec.IronwoodJoinSplit
public import Orchard.Proofs.IronwoodRecovery.Table
public import Orchard.Proofs.IronwoodRecovery.Cells
public import Orchard.Proofs.IronwoodRecovery.WindowTables

/-!
# The constants of the IronwoodJoinSplit circuit

`Constants params` says that the constants the circuit fixes are derived from the
generators `params`: the Sinsemilla table, the starting points of the two Sinsemilla
hashes, and the window table of each fixed base.
`Orchard/Proofs/IronwoodRecovery/Generators.lean` proves it of the generators whose
coordinates the implementation has.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.CompleteCurve
open Orchard.Spec Halo2.Gadgets.Utilities
open Arithmetic

/-- The constants the circuit fixes are derived from the generators `params`. -/
structure Constants (params : JoinSplitParams) : Prop where
  /-- The Sinsemilla table holds `S`. -/
  sinsemilla : SinsemillaHash.GeneratorTable params.sinsemillaS generatorTable
  /-- `Q("z.cash:Orchard-CommitIvk-M")` is not the identity. -/
  commitIvkQ_ne : params.commitIvkQ ≠ 0
  /-- The starting point of the hash of `Commit^ivk`. -/
  commitIvkQ :
    ((2593820817260930114322133467408868473290945477826616247349533151445648376562 : Fp),
      (12214744946019415453501880094709511126888074367290315326445800415816181472958 : Fp)) =
        coords params.commitIvkQ
  /-- The randomness base of `Commit^ivk` is not the identity. -/
  commitIvkR_ne : params.commitIvkR ≠ 0
  /-- The window table of the randomness base of `Commit^ivk`. -/
  commitIvkR : Multiply.WindowTable 63 params.commitIvkR
    (CompleteCurveChip.tableCoeff Component.«ecc.complete_curve.multiply #1».table)
  /-- `Q("z.cash:Orchard-NoteCommit-M")` is not the identity. -/
  noteCommitQ_ne : params.noteCommitQ ≠ 0
  /-- The starting point of the hash of `NoteCommit`. -/
  noteCommitQ :
    ((10629404576683096409262958701336170057000067777256141967953463442979689100381 : Fp),
      (22898949290933268079297281211505753011910178734473470279111609228438645877859 : Fp)) =
        coords params.noteCommitQ
  /-- The randomness base of `NoteCommit` is not the identity. -/
  noteCommitR_ne : params.noteCommitR ≠ 0
  /-- The window table of the randomness base of `NoteCommit`. -/
  noteCommitR : Multiply.WindowTable 63 params.noteCommitR
    (CompleteCurveChip.tableCoeff Component.«ecc.complete_curve.multiply #2».table)
  /-- The spend authorization base is not the identity. -/
  spendAuthG_ne : params.spendAuthG ≠ 0
  /-- The window table of the spend authorization base. -/
  spendAuthG : Multiply.WindowTable 63 params.spendAuthG
    (CompleteCurveChip.tableCoeff Component.«ecc.complete_curve.multiply».table)
  /-- The nullifier base is not the identity. -/
  nullifierK_ne : params.nullifierK ≠ 0
  /-- The window table of the nullifier base. -/
  nullifierK : Multiply.WindowTable 63 params.nullifierK
    (CompleteCurveChip.tableCoeff Component.«ecc.complete_curve.multiply #3».table)

/-- Every row of the generator table after the first is flagged, and their words are
the 10-bit words in order. -/
theorem generatorTable_flags :
    (generatorTable.tail.map fun r => (r.1, r.2.1))
      = (rangeTable 10).map fun w => ((1 : Fp), w) := by
  decide +kernel

/-- The generator table holds every Sinsemilla generator: a flagged row for each 10-bit
word. -/
theorem Constants.fullGeneratorTable {params : JoinSplitParams} (c : Constants params) :
    SinsemillaHash.FullGeneratorTable params.sinsemillaS generatorTable := by
  intro j hj
  have hm : ((1 : Fp), (j : Fp)) ∈ (rangeTable 10).map fun w => ((1 : Fp), w) :=
    List.mem_map.2 ⟨_, rangeTable_fullRangeTable 10 _ (Below.natCast hj), rfl⟩
  rw [← generatorTable_flags] at hm
  obtain ⟨t, ht, e⟩ := List.mem_map.1 hm
  have ht' : t ∈ generatorTable := List.mem_of_mem_tail ht
  obtain ⟨e1, e2⟩ := Prod.mk.inj e
  obtain ⟨j', hj', rfl, -⟩ := c.sinsemilla.row t ht' e1
  have hp : 2 ^ 10 < p := by norm_num [p]
  obtain rfl : j' = j := natCast_inj_of_lt (lt_trans hj' hp) (lt_trans hj hp) e2
  exact ht'

end Orchard.Circuit.IronwoodRecovery
