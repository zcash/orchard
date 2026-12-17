module

public import Orchard.Spec.IronwoodJoinSplit
public import Halo2.Gadgets.Blake2b.Range

/-!
# The range of a BLAKE2b-512 hash

`PRF^expand` is an integer below `2^512`, so it has eight 64-bit limbs.
-/

@[expose] public section

namespace Orchard.Spec

/-- `LEOS2IP_512(PRF^expand_key(t))` is below `2^512`. -/
theorem prfExpand_lt (key t : List Bool) : prfExpand key t < 2 ^ 512 :=
  Halo2.Gadgets.Blake2b.blake2b512_lt _ _

end Orchard.Spec
