module

public import Orchard.Proofs.Complete.IronwoodRecovery.Bits
public import Orchard.Proofs.Complete.IronwoodRecovery.CompleteCurve.Regions
public import Orchard.Proofs.Complete.IronwoodRecovery.Small

/-!
# The incoming viewing keys of the IronwoodJoinSplit circuit are satisfiable

The cells of the namespace of each incoming viewing key: the bits of its randomness,
the cells of `blind` whose scalar bit cells hold those bits, and the region that shows
the key is not zero.
-/

@[expose] public section

namespace Orchard.Circuit.IronwoodRecovery
open Halo2 Halo2.Gadgets Halo2.Gadgets.Pasta Halo2.Gadgets.Ecc
open Halo2.Gadgets.Ecc.CompleteCurve Halo2.Gadgets.Utilities
open CompleteCurveChip
open Arithmetic

/-- The cells of the external incoming viewing key: the limbs `rl` of its randomness and their
bits `rb`, the cells of the multiplication of the randomness base and of its addition to
the hash `hash`, and the inverse `inv` of the `x`-coordinate of the result. -/
def Arithmetic.Namespace.«external ivk».cells (rl rb : ℕ → Fp) (pt acc : ℕ → Fp × Fp)
    (ind : ℕ → Fp × Fp × Fp) (hash result : Fp × Fp) (ia ib ic inv : Fp) :
    Namespace.«external ivk».Cells Fp where
  «rivk bits» := bitsRegion rl rb
  «CommitIvk» := Component.«ecc.complete_curve.blind».cells (Multiply.windowBit 256 rb) pt acc
    ind hash result ia ib ic
  «nonzero ivk» := nonzeroRegion result.1 inv

/-- The cells of the external incoming viewing key satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«external ivk».cells_constraints {rl rb : ℕ → Fp} {pt acc : ℕ → Fp × Fp}
    {ind : ℕ → Fp × Fp × Fp} {hash result : Fp × Fp} {ia ib ic inv : Fp}
    (hrb : ∀ i, rb i * (rb i - 1) = 0)
    (hrp : ∀ k < 4, rl k = ∑ i ∈ Finset.range 64, rb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hm : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #1».table)
      (Multiply.windowBit 256 rb) pt acc ind)
    (ha : AddCompact.Constraints hash (acc 63) result ia ib ic)
    (hinv : result.1 * inv = 1) :
    Namespace.«external ivk».Constraints
      (Namespace.«external ivk».cells rl rb pt acc ind hash result ia ib ic inv) := by
  constructor
  all_goals first
    | exact bitsRegion_shape4 hrb hrp
    | exact Component.«ecc.complete_curve.blind».cells_constraints hm ha
    | exact nonzeroRegion_shape hinv
    | exact rfl

/-- The cells of the internal incoming viewing key: the limbs `rl` of its randomness and their
bits `rb`, the cells of the multiplication of the randomness base and of its addition to
the hash `hash`, and the inverse `inv` of the `x`-coordinate of the result. -/
def Arithmetic.Namespace.«internal ivk».cells (rl rb : ℕ → Fp) (pt acc : ℕ → Fp × Fp)
    (ind : ℕ → Fp × Fp × Fp) (hash result : Fp × Fp) (ia ib ic inv : Fp) :
    Namespace.«internal ivk».Cells Fp where
  «rivk bits» := bitsRegion rl rb
  «CommitIvk» := Component.«ecc.complete_curve.blind».cells (Multiply.windowBit 256 rb) pt acc
    ind hash result ia ib ic
  «nonzero ivk» := nonzeroRegion result.1 inv

/-- The cells of the internal incoming viewing key satisfy the constraints of their namespace. -/
theorem Arithmetic.Namespace.«internal ivk».cells_constraints {rl rb : ℕ → Fp} {pt acc : ℕ → Fp × Fp}
    {ind : ℕ → Fp × Fp × Fp} {hash result : Fp × Fp} {ia ib ic inv : Fp}
    (hrb : ∀ i, rb i * (rb i - 1) = 0)
    (hrp : ∀ k < 4, rl k = ∑ i ∈ Finset.range 64, rb (64 * k + i) * ((2 ^ i : ℕ) : Fp))
    (hm : Multiply.Constraints 63 (tableCoeff Component.«ecc.complete_curve.multiply #1».table)
      (Multiply.windowBit 256 rb) pt acc ind)
    (ha : AddCompact.Constraints hash (acc 63) result ia ib ic)
    (hinv : result.1 * inv = 1) :
    Namespace.«internal ivk».Constraints
      (Namespace.«internal ivk».cells rl rb pt acc ind hash result ia ib ic inv) := by
  constructor
  all_goals first
    | exact bitsRegion_shape4 hrb hrp
    | exact Component.«ecc.complete_curve.blind».cells_constraints hm ha
    | exact nonzeroRegion_shape hinv
    | exact rfl

end Orchard.Circuit.IronwoodRecovery
