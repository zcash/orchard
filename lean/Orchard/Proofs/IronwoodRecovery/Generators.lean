module

public import Orchard.Proofs.IronwoodRecovery.Constants
public import Orchard.Proofs.IronwoodRecovery.WindowCerts
public import Orchard.Spec.RehashedTree

/-!
# The constants of the circuit are those of the generators

`constants` proves `Constants` of every `JoinSplitParams` whose generators are
`Orchard.Proofs.generators`: the numbers that this transcription fixes are derived from
the points whose coordinates the implementation has. The window tables are those that
`Orchard/Proofs/IronwoodRecovery/WindowCerts.lean` proves the same of, and the starting
points have the coordinates that `Orchard/Proofs/Generators.lean` proves of them. The
lookup table is the row `(0, 0, 0, 0)` and then the table of the coordinates of the
Sinsemilla generators, row for row under the tag `1`, which the kernel evaluates
(`generatorTable_eq`).
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc Halo2.Gadgets.Ecc.CompleteCurve
open Halo2.Gadgets.Sinsemilla Orchard.Spec
open Arithmetic

set_option maxRecDepth 1000000 in
/-- The circuit's lookup table holds the row of zeros, and then, in row `j + 1`, the tag
`1`, `j`, and the coordinates of `S(j)`. -/
theorem generatorTable_eq :
    generatorTable = (0, 0, 0, 0) ::
      (HashToPoint.Cert.rows Orchard.Proofs.Generators.sinsemillaS).map fun row =>
        ((1 : Fp), row) := by
  decide +kernel

/-- The circuit's lookup table holds the Sinsemilla generators. -/
theorem sinsemillaTable :
    SinsemillaHash.GeneratorTable Orchard.Proofs.generators.sinsemillaS generatorTable := by
  refine ⟨fun t ht h1 => ?_⟩
  rw [generatorTable_eq, List.mem_cons] at ht
  rcases ht with rfl | ht
  · exact absurd h1 zero_ne_one
  · obtain ⟨row, hrow, rfl⟩ := List.mem_map.1 ht
    obtain ⟨j, hj, rfl, hne⟩ := Orchard.Proofs.Generators.sinsemillaS_table.row row hrow
    exact ⟨j, hj, rfl, hne⟩

/-- The constants that the circuit fixes are derived from `Orchard.Proofs.generators`. -/
theorem constants {params : JoinSplitParams}
    (gens : params.toParams = Orchard.Proofs.generators) : Constants params := by
  obtain ⟨generators, rehashLeaf, rehashNode⟩ := params
  change generators = _ at gens
  subst gens
  exact {
    sinsemilla := sinsemillaTable
    commitIvkQ_ne := MulFixed.Cert.pt_ne_zero Orchard.Proofs.Generators.commitIvkQ_onCurve
    commitIvkQ := (Orchard.Proofs.Generators.coords_commitIvkQ.trans (by
      simp only [Orchard.Proofs.Generators.commitIvkQ, Nat.cast_ofNat])).symm
    commitIvkR_ne := Multiply.Cert.ne_zero Component.«ecc.complete_curve.multiply #1».cert_check
    commitIvkR := Component.«ecc.complete_curve.multiply #1».windowTable
    noteCommitQ_ne := MulFixed.Cert.pt_ne_zero Orchard.Proofs.Generators.noteCommitQ_onCurve
    noteCommitQ := (Orchard.Proofs.Generators.coords_noteCommitQ.trans (by
      simp only [Orchard.Proofs.Generators.noteCommitQ, Nat.cast_ofNat])).symm
    noteCommitR_ne := Multiply.Cert.ne_zero Component.«ecc.complete_curve.multiply #2».cert_check
    noteCommitR := Component.«ecc.complete_curve.multiply #2».windowTable
    spendAuthG_ne := Multiply.Cert.ne_zero Component.«ecc.complete_curve.multiply».cert_check
    spendAuthG := Component.«ecc.complete_curve.multiply».windowTable
    nullifierK_ne := Multiply.Cert.ne_zero Component.«ecc.complete_curve.multiply #3».cert_check
    nullifierK := Component.«ecc.complete_curve.multiply #3».windowTable }

/-- The parameters that the theorems of the circuit are about: the generators
`Orchard.Proofs.generators`, and the BLAKE3 hashes of the rehashed tree that the binary
circuit computes. -/
def parameters : JoinSplitParams :=
  { Orchard.Proofs.generators with
    rehashLeaf := Orchard.Spec.rehashLeaf
    rehashNode := Orchard.Spec.rehashNode }

end Orchard.Circuit.IronwoodRecovery
