-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/WellTyped.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.WellTyped.Points
public import Orchard.Proofs.Sound.InsecurePreNu6_2.WellTyped.Scalars

/-!
# The circuit constrains its declared witnesses to their types

The fields of `Orchard.Proofs.WellTyped` for the declared points and scalars, proved
from the transcription in the files this one gathers: the declared points are on the
curve (`WellTyped/Points.lean`), and the declared scalar cells are 3-bit windows
(`WellTyped/Scalars.lean`). The two 64-bit value ranges are in `Values.lean`, and the
bits of the declared position are proved with the Merkle path.
-/

@[expose] public section
