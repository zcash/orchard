-- Replayed from Orchard/Proofs/FixedPostNu6_2/Constants.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.InsecurePreNu6_2.Table
public import Orchard.Proofs.Generators.Sinsemilla
public import Orchard.Proofs.Gadgets.MulFixed.CommitIvkR
public import Orchard.Proofs.Gadgets.MulFixed.NoteCommitR
public import Orchard.Proofs.Gadgets.MulFixed.NullifierK
public import Orchard.Proofs.Gadgets.MulFixed.SpendAuthG
public import Orchard.Proofs.Gadgets.MulFixed.ValueCommitR
public import Orchard.Proofs.Gadgets.MulFixed.ValueCommitV
public import Orchard.Spec.Action
public import Halo2.Gadgets.Ecc.MulFixed.Table
public import Halo2.Gadgets.Sinsemilla.HashToPoint

/-!
# What the proofs need of the circuit's constants

The specification's generators are parameters (`Orchard.Spec.Params`), because
hashing to the curve is not defined here. The circuit fixes numbers derived from
them: the Sinsemilla generator table, the starting points of its hashes, and the
window tables of its fixed bases. `Constants params` states that the numbers this
transcription fixes are the ones derived from `params`. It is a closed statement:
it mentions no assignment. `Orchard/Proofs/InsecurePreNu6_2/Generators.lean` proves it
of the generators whose coordinates the implementation has.

No number of a generator is spelled here. The coordinates of each starting point are
those of its definition in `Orchard/Proofs/Generators/Sinsemilla.lean`, and each window
table is that of `Orchard/Proofs/Gadgets/MulFixed`. A proof that reads a
`hash_to_point` region checks that its cells hold those coordinates.

`Constants` gathers one hypothesis for each gadget: `MerkleConstants`,
`CommitIvkConsts`, `NoteCommitConsts`, `ValueCommitConsts`, and the window tables of
the nullifier base and of the spend authorization base.
-/

@[expose] public section

namespace Orchard.Circuit.InsecurePreNu6_2
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Orchard.Spec Orchard.Proofs Orchard.Proofs.Gadgets.MulFixed

/-- The circuit's lookup table holds the Sinsemilla generators of `params`: it is the
generator table of `Halo2.Gadgets.Sinsemilla.HashToPoint` for `params.sinsemillaS`. -/
abbrev SinsemillaConstants (params : Params) : Prop :=
  Sinsemilla.HashToPoint.GeneratorTable params.sinsemillaS
    (Table.«generator_table» : List (Fp × Fp × Fp))

/-- The circuit's lookup table holds every Sinsemilla generator of `params`: a row for
each 10-bit word, since its first column holds every 10-bit word
(`rangeWords_fullRangeTable`). -/
theorem fullGeneratorTable {params : Params} (c : SinsemillaConstants params) :
    Sinsemilla.HashToPoint.FullGeneratorTable params.sinsemillaS
      (Table.«generator_table» : List (Fp × Fp × Fp)) :=
  Sinsemilla.HashToPoint.fullGeneratorTable_of_words c rangeWords_fullRangeTable

/-- The constants of the Merkle gadget are those of `params`: the lookup table holds
the Sinsemilla generators, and `Q("z.cash:Orchard-MerkleCRH")` has the coordinates
`Generators.merkleCRHQ`, which the `hash_to_point` regions of the Merkle path fix. -/
structure MerkleConstants (params : Params) : Prop where
  table : SinsemillaConstants params
  merkleCRHQ : coords params.merkleCRHQ =
    ((Generators.merkleCRHQ.1 : Fp), (Generators.merkleCRHQ.2 : Fp))

/-- The constants of the CommitIvk gadget are those of `params`. -/
structure CommitIvkConsts (params : Params) : Prop where
  /-- The lookup table holds the Sinsemilla generators. -/
  table : SinsemillaConstants params
  /-- `Q("z.cash:Orchard-CommitIvk-M")` has the coordinates `Generators.commitIvkQ`,
  which the `hash_to_point` region of CommitIvk fixes. -/
  commitIvkQ : coords params.commitIvkQ =
    ((Generators.commitIvkQ.1 : Fp), (Generators.commitIvkQ.2 : Fp))
  /-- `commitIvkRTable` is the 85-window table of the randomness base. -/
  commitIvkR : IsWindowTable 84 params.commitIvkR commitIvkRTable

/-- The constants of the NoteCommit gadgets are those of `params`: the lookup table
holds the Sinsemilla generators, `Q("z.cash:Orchard-NoteCommit-M")` has the coordinates
`Generators.noteCommitQ`, which the `hash_to_point` regions of the two note commitments
fix, and
`noteCommitRTable`, the numbers the fixed-base multiplications fix, is a window table
of `GroupHash^ℙ("z.cash:Orchard-NoteCommit-r", "")`. -/
structure NoteCommitConsts (params : Params) : Prop where
  table : SinsemillaConstants params
  noteCommitQ : coords params.noteCommitQ =
    ((Generators.noteCommitQ.1 : Fp), (Generators.noteCommitQ.2 : Fp))
  r : IsWindowTable 84 params.noteCommitR noteCommitRTable

/-- The fixed cells of the regions that compute `cv_net` are the window tables of the
value commitment bases of `params`. -/
structure ValueCommitConsts (params : Params) : Prop where
  /-- `valueCommitVTable` is the 22-window table of the value base. -/
  v : IsWindowTable 21 params.valueCommitV valueCommitVTable
  /-- `valueCommitRTable` is the 85-window table of the randomness base. -/
  r : IsWindowTable 84 params.valueCommitR valueCommitRTable

/-- The constants the circuit fixes are derived from the generators `params`. -/
structure Constants (params : Params) : Prop where
  /-- The Sinsemilla table and the starting point of `MerkleCRH`. -/
  merkle : MerkleConstants params
  /-- The starting point and the randomness base of `Commit^ivk`. -/
  commitIvk : CommitIvkConsts params
  /-- The starting point and the randomness base of `NoteCommit`. -/
  noteCommit : NoteCommitConsts params
  /-- The two bases of `ValueCommit`. -/
  valueCommit : ValueCommitConsts params
  /-- The nullifier base. -/
  nullifierK : IsWindowTable 84 params.nullifierK nullifierKTable
  /-- The spend authorization base. -/
  spendAuthG : IsWindowTable 84 params.spendAuthG spendAuthGTable

end Orchard.Circuit.InsecurePreNu6_2
