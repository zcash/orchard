-- Replayed from Orchard/Proofs/Sound/FixedPostNu6_2/NoteCommit.lean by scripts/proofgen/replay.py. Do not edit.
module

public import Orchard.Proofs.Sound.InsecurePreNu6_2.NoteCommit.Old
public import Orchard.Proofs.Sound.InsecurePreNu6_2.NoteCommit.New

/-!
# Note commitment integrity in the `InsecurePreNu6_2` circuit

The two note commitment fields of `Orchard.Proofs.Facts`: `old_note_commitment`
(`NoteCommit/Old.lean`) and `new_note_commitment` (`NoteCommit/New.lean`), both from
`NoteCommitConsts params` (`Constants.lean`) and the hypothesis that the group
order annihilates every point. `NoteCommit/Base.lean` holds what the two commitments
share, and `NoteCommit/Rows.lean`, which `scripts/proofgen/sinsemilla_gen.py`
generates, reads their `hash_to_point` regions.
-/

@[expose] public section
