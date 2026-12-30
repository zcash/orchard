module

public import Halo2.Gadgets.Pasta.Order
public import Orchard.Spec.Action
public import Orchard.Proofs.Generators.CommitIvkR
public import Orchard.Proofs.Generators.NoteCommitR
public import Orchard.Proofs.Generators.NullifierK
public import Orchard.Proofs.Generators.Sinsemilla
public import Orchard.Proofs.Generators.SpendAuthG
public import Orchard.Proofs.Generators.ValueCommitR
public import Orchard.Proofs.Generators.ValueCommitV

/-!
# The generators that the circuits fix

`Orchard.Spec.Params` holds the generators of the specification as points. `generators`
is the points whose coordinates the implementation has: those of each fixed base and of
each starting point of a Sinsemilla hash, as the constants of `src/constants` hold
them, and those of the Sinsemilla generators, as the lookup table of the circuits holds
them. The modules of `Orchard/Proofs/Generators` hold the coordinates.

The theorems here say what the proofs about a circuit need of these points, which the
kernel evaluates from the certificates of those modules: each table of
`Orchard/Proofs/Gadgets/MulFixed` is the window table of its base, the coordinates of
the Sinsemilla generators are those of points of the curve, and each starting point has
its coordinates. That these points are the group hashes that the specification defines
its generators as is not proved: hashing to the curve is not defined here.
-/

@[expose] public section

namespace Orchard.Proofs
open Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.MulFixed
open Halo2.Gadgets.Sinsemilla Orchard.Spec Orchard.Proofs.Gadgets.MulFixed

/-- The generators with the coordinates that the implementation has. -/
def generators : Params where
  sinsemillaS := HashToPoint.Cert.generators Generators.sinsemillaS
  merkleCRHQ := Cert.pt Generators.merkleCRHQ
  noteCommitQ := Cert.pt Generators.noteCommitQ
  noteCommitR := Cert.pt Generators.noteCommitRCert.base
  commitIvkQ := Cert.pt Generators.commitIvkQ
  commitIvkR := Cert.pt Generators.commitIvkRCert.base
  valueCommitV := Cert.pt Generators.valueCommitVCert.base
  valueCommitR := Cert.pt Generators.valueCommitRCert.base
  nullifierK := Cert.pt Generators.nullifierKCert.base
  spendAuthG := Cert.pt Generators.spendAuthGCert.base

namespace Generators

/-- The table whose row `j` holds `j` and the coordinates of `S(j)` is the generator
table of the Sinsemilla generators. -/
theorem sinsemillaS_table :
    HashToPoint.GeneratorTable generators.sinsemillaS (HashToPoint.Cert.rows sinsemillaS) :=
  HashToPoint.Cert.generatorTable sinsemillaS_check

/-- The coordinates of `Q` of `MerkleCRH^Orchard` are those of `merkleCRHQ`. -/
theorem coords_merkleCRHQ :
    coords generators.merkleCRHQ = ((merkleCRHQ.1 : Fp), (merkleCRHQ.2 : Fp)) :=
  Cert.coords_pt merkleCRHQ_onCurve

/-- The coordinates of `Q` of `NoteCommit^Orchard` are those of `noteCommitQ`. -/
theorem coords_noteCommitQ :
    coords generators.noteCommitQ = ((noteCommitQ.1 : Fp), (noteCommitQ.2 : Fp)) :=
  Cert.coords_pt noteCommitQ_onCurve

/-- The coordinates of `Q` of `Commit^ivk` are those of `commitIvkQ`. -/
theorem coords_commitIvkQ :
    coords generators.commitIvkQ = ((commitIvkQ.1 : Fp), (commitIvkQ.2 : Fp)) :=
  Cert.coords_pt commitIvkQ_onCurve

/-- `noteCommitRTable` is the window table of `R` of `NoteCommit^Orchard`, by its certificate. -/
theorem noteCommitR_table : IsWindowTable 84 generators.noteCommitR noteCommitRTable :=
  Cert.isWindowTable noteCommitRCert_check

/-- `commitIvkRTable` is the window table of `R` of `Commit^ivk`, by its certificate. -/
theorem commitIvkR_table : IsWindowTable 84 generators.commitIvkR commitIvkRTable :=
  Cert.isWindowTable commitIvkRCert_check

/-- `valueCommitVTable` is the window table of `V` of the value commitment, by its certificate. -/
theorem valueCommitV_table : IsWindowTable 21 generators.valueCommitV valueCommitVTable :=
  Cert.isWindowTable valueCommitVCert_check

/-- `valueCommitRTable` is the window table of `R` of the value commitment, by its certificate. -/
theorem valueCommitR_table : IsWindowTable 84 generators.valueCommitR valueCommitRTable :=
  Cert.isWindowTable valueCommitRCert_check

/-- `nullifierKTable` is the window table of `K^Orchard` of the nullifier, by its certificate. -/
theorem nullifierK_table : IsWindowTable 84 generators.nullifierK nullifierKTable :=
  Cert.isWindowTable nullifierKCert_check

/-- `spendAuthGTable` is the window table of `G^Orchard` of spend authorization, by
its certificate. -/
theorem spendAuthG_table : IsWindowTable 84 generators.spendAuthG spendAuthGTable :=
  Cert.isWindowTable spendAuthGCert_check

end Generators

end Orchard.Proofs
