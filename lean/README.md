# Lean model of the Action circuits

This Lean project, `Orchard`, connects the Action statement of the Zcash protocol
specification to the circuits this crate proves and verifies.

| Path | What it is |
| --- | --- |
| `Orchard/Spec/Action.lean` | The Action statement, as the protocol specification gives it. |
| `Orchard/Spec/RehashedTree.lean` | The BLAKE3 hashes of the rehashed commitment tree, `rehashLeaf` and `rehashNode`. |
| `Orchard/Spec/IronwoodJoinSplit.lean` | The IronwoodJoinSplit statement, as the [pqzcash page](https://github.com/zcash/pqzcash/blob/main/ragu-pcs/statement-ironwood-joinsplit.md) gives it. |
| `Orchard/Circuit/<version>.lean` | The transcription of the circuit that `Circuit::synthesize` builds for one `OrchardCircuitVersion`. Generated. |
| `Orchard/Circuit/IronwoodRecovery/Arithmetic.lean` | The transcription of the arithmetic circuit of the IronwoodJoinSplit proof, which recovers ZIP 2005 notes. Generated. |
| `Orchard/Circuit/IronwoodRecovery/Binary.lean` | The transcription of the binary circuit of the IronwoodJoinSplit proof: the BLAKE3 path of each note and the BLAKE2b-512 hashes. Generated. |
| `Orchard/Circuit/IronwoodRecovery.lean` | The IronwoodJoinSplit circuit: the arithmetic circuit and the binary circuit of its proof, together. Generated. |
| `Orchard/Proofs/IronwoodRecovery.lean` | Soundness and completeness of the IronwoodJoinSplit circuit for the IronwoodJoinSplit statement. |
| `Orchard/Proofs/IronwoodRecovery/` | What both directions share: the declared values of an assignment and the relations of the binary circuit (`View.lean`); the paths and the positions that the binary circuit takes (`BinaryInputs.lean`); what the proofs about the binary circuit share (`Binary/`, see "The proofs about the binary circuit"); the hashes that the statement names of them (`HashBindings.lean`); the wiring of the BLAKE2b regions (`Blake2b.lean`, and the generated `Blake2b/Regions.lean`); that, of an assignment that satisfies the circuit, the binary circuit binds the cells of the BLAKE2b calls exactly when the digests are those hashes (`Hashes.lean`, `Bindings.lean`); byte sequences from nibbles (`Nibbles.lean`); the bits of the encoding of a note (`NoteBits.lean`); the cells of the reduction and complete-curve chips by role (`Cells.lean`), and the regions of the complete-curve chip by number (the generated `CompleteCurveRegions.lean`); what the proofs need of the constants (`Constants.lean`); that the constants are those of the generators (`Generators.lean`); and the tables. |
| `Orchard/Proofs/Sound/IronwoodRecovery/` | The soundness proof: each component read as a contract of the halo2 Lean library, then each namespace of the circuit. |
| `Orchard/Proofs/Complete/IronwoodRecovery.lean`, `Orchard/Proofs/Complete/IronwoodRecovery/` | The completeness proof: the cells of each namespace from the values they are made of, and those values for an honest prover. |
| `Orchard/Proofs/<version>.lean` | Soundness and completeness of one circuit version for the Action statement: the soundness theorem, and the completeness theorem. |
| `Orchard/Proofs/` | What the theorems are stated with, and what the soundness and completeness proofs share (see "The layout of the proofs"). |
| `Orchard/Proofs/Sound/` | The soundness proofs. |
| `Orchard/Proofs/Complete/` | The completeness proofs. |
| `scripts/` | The scripts that write and check the generated and replayed modules of `Orchard/Proofs/`. |

It builds on the halo2 Lean library, `Halo2` (see "The halo2 Lean library"), which
holds what is not specific to Orchard: the definitions a transcription is stated
with, the Pallas curve, the specifications of Sinsemilla and Poseidon, and what each
instruction of a halo2 gadget establishes (its `Contract`). The README of that
library, `lean/README.md` of the halo2 repository, describes what a transcription
states, and how to read one and prove something from it.

The library names the two moduli as the halo2 book and the Rust code do: `p` is the
order of the base field `Fp` (`q_ℙ` in the protocol specification), and `q` is the
order of the group and of the scalar field `Fq` (`r_ℙ` in the protocol
specification).

To audit what is claimed, read `Orchard/Spec/Action.lean` against § 4.18.4 of the
protocol specification, with the library definitions that its header lists, then
`Orchard/Proofs/<version>.lean` for each circuit version, with the definitions of
`Orchard/Proofs/View.lean` and `Orchard/Proofs/Hypotheses.lean` that its statements
name, and then "What is assumed".

## Circuit versions

`Orchard/Proofs/<version>.lean` holds, for one version, the soundness theorem and
the completeness theorem, `action_complete`, which proves the proposition
`ActionComplete` of the same module. Both are about the same Action statement, the
same declared values (`view`), the same relations between those values and the
inputs of the statement (`View.Encodes` and `View.Decodes`), and the same
generators (`generators` of `Orchard/Proofs/Generators.lean`). Completeness takes one
hypothesis, `NoExceptionalCase` (see "What is proved").

| Transcription and `OrchardCircuitVersion` | Soundness | Completeness |
| --- | --- | --- |
| `InsecurePreNu6_2` | `action_sound_of_anchored`: the Action statement, given the constraint the circuit is missing as a hypothesis. `AcceptsAnchored.statement` is the same over the pairs the circuit accepts with that constraint. Without it the circuit is not sound: `not_sound` (`Orchard/Proofs/InsecurePreNu6_2/Counterexample.lean`). | `action_complete`: the circuit accepts, with an assignment that satisfies the missing constraint, every pair that satisfies the Action statement and `NoExceptionalCase`. `AcceptsAnchored.of_statement` is the same with the hypotheses as arguments. |
| `FixedPostNu6_2` | `action_sound`: the Action statement. `Accepts.statement` is the same over the pairs the circuit accepts. | `action_complete`: the circuit accepts every pair that satisfies the Action statement and `NoExceptionalCase`. `Accepts.of_statement` is the same with the hypotheses as arguments. |
| `PostNu6_3` | `action_sound` and `Accepts.statement`: the Action statement from NU6.3, which adds the `disableCrossAddress` input and the cross-address restriction. | `action_complete` and `Accepts.of_statement`, for the Action statement from NU6.3. |

Each transcription is the whole circuit of one version, in the namespace
`Orchard.Circuit.<version>`, with the circuit named `Action`. The three have the
same tree of regions, namespaces, and components, with the same names, except that:

- `InsecurePreNu6_2` lacks the two equalities
  `«[ivk] g_d_old / variable-base scalar mul / x_p #1»` and `… / y_p #1` of the
  circuit; and
- `PostNu6_3` adds the region `«post-NU 6.3 cross-address checks»`, its equalities
  `«post-NU 6.3 cross-address checks / …»`, and the public input
  `disable_cross_address`.

## What is proved

For each circuit version, with no `sorry` and no axioms beyond Lean's three
standard ones (`propext`, `Classical.choice`, and `Quot.sound`) and the one listed
under "What is assumed":

> For every assignment that satisfies the circuit, the cells it declares as
> witnesses hold an auxiliary input `aux` such that, for every primary input its
> public input cells encode, the Action statement holds of that primary input and
> `aux`.

This is the soundness direction: what the circuit accepts, the statement accepts.
The witnesses of an assignment hold at most one auxiliary input
(`View.Decodes.unique`), so the theorem is also stated as an inclusion: every primary
and auxiliary input that the circuit accepts (`Accepts`) satisfies the Action
statement (`Accepts.statement`).

The converse, completeness, is proved under one hypothesis about the inputs:

> For every primary and auxiliary input that satisfy the Action statement and meet
> no exceptional case of Sinsemilla, some assignment satisfies the circuit, with
> public input cells that encode the primary input and witnesses that hold the
> auxiliary input.

This is `action_complete` of `Orchard/Proofs/<version>.lean`, which proves the
proposition `ActionComplete`, and `Accepts.of_statement` in terms of `Accepts`. It
takes the hypothesis `NoExceptionalCase` (`Orchard/Proofs/Hypotheses.lean`), which names the inputs on which no Sinsemilla
hash is `⊥`: the statement requires nothing of a value that such a hash would have
determined, and the circuit does not accept every such input. The header of that
module lists, for each condition of the statement, what the circuit enforces
besides. `Orchard/Proofs/Complete/HonestPath.lean` shows that the Merkle path that an
honest prover computes meets the Merkle path condition of `NoExceptionalCase` when
every one of its hashes is a point.

Neither direction would mean anything if nothing satisfied its hypotheses: soundness
holds of a circuit that no assignment satisfies, and completeness of a statement that
no input satisfies. `Orchard/Proofs/Inhabitant.lean` gives one primary and one
auxiliary input, as numbers, and the kernel checks that they satisfy the Action
statement and `NoExceptionalCase` by evaluating every hash, commitment, and scalar
multiplication of the statement on them. Completeness then gives, for each version,
an assignment that satisfies the circuit: `Inhabitant.accepts` of
`Orchard/Proofs/<version>/Inhabitant.lean`.
`Orchard/Proofs/IronwoodRecovery/Inhabitant.lean` does the same for the
IronwoodJoinSplit statement and its circuit, as the next section says.

### The IronwoodJoinSplit circuit

`Orchard/Proofs/IronwoodRecovery.lean` proves both directions for the
IronwoodJoinSplit circuit, `IronwoodJoinSplit c instances slot derived`, and
`Orchard.Spec.JoinSplitStatement`, with no `sorry` and no axioms beyond those listed
under "What is assumed":

> The circuit accepts a primary and an auxiliary input exactly when they satisfy the
> IronwoodJoinSplit statement.

This is `accepts_iff`, from `Accepts.statement` (soundness) and `Accepts.of_statement`
(completeness). As for the Action circuits, `joinSplit_sound` is soundness from an
assignment, and `joinSplit_complete` proves the proposition `JoinSplitComplete`. The
theorems are of `parameters` (`Orchard/Proofs/IronwoodRecovery/Generators.lean`): the
generators `generators`, and the BLAKE3 hashes of the rehashed commitment tree that the
binary circuit computes, `Orchard.Spec.rehashLeaf` and `Orchard.Spec.rehashNode`
(`Orchard/Spec/RehashedTree.lean`). Completeness takes no hypothesis on the inputs:
the statement already says that each commitment is not `⊥`, which is when no incomplete
addition of its Sinsemilla hash meets an exceptional case, and no incomplete addition of
a fixed-base multiplication of this circuit meets one (`Multiply.incomplete_operands`
of the halo2 Lean library).

The statement and the circuit are inhabited.
`Orchard/Proofs/IronwoodRecovery/Inhabitant.lean` gives one primary and one auxiliary
input of the IronwoodJoinSplit statement, as numbers: two input notes at different
positions of the rehashed commitment tree, the address of one of `ivk_ext` and that of
the other of `ivk_int`, and two output notes, all four with a value other than zero.
The kernel checks that they satisfy the statement
(`joinSplitStatement`) by evaluating every BLAKE2b-512 hash, BLAKE3 hash, commitment,
and scalar multiplication of the statement on them, and completeness then gives an
assignment that satisfies the circuit (`Inhabitant.accepts`).

`joinSplit_sound` states soundness without naming an auxiliary input: the witnesses of
every assignment that satisfies the circuit hold an auxiliary input that satisfies the
statement with any primary input that the public input cells encode. The auxiliary
input is built from the cells of the arithmetic circuit
(`Orchard/Proofs/Sound/IronwoodRecovery/Decode.lean`): constraints of the circuit make
each seed a byte sequence, each scope a bit, each `g_d` a point other than the
identity, each `pk_d^new` a point, and each value a 64-bit word. The paths and the
positions are the inputs of the binary circuit, `paths` and `positions`: level `k` of
the segment `membership_old_1` or `membership_old_2` takes the sibling at that level as
its `sibling`, and bit `k` of the position as its `position bit`.

`Accepts pub aux` says that some assignment satisfies the circuit, that its public
input cells encode `pub` and its declared witnesses hold `aux`, and that the binary
circuit takes the paths and the positions of `aux`.

The proofs read both circuits, and meet at two relations among the cells of the
arithmetic circuit that the binary circuit binds:

- `Blake2bBindings`: for each BLAKE2b-512 call, the cells of its message are nibbles,
  the cells of its digest region are 64-bit words, and the words are the hash of the
  nibbles.
- `Membership`: the root cells of each input are the root of a path, from the leaf of
  the cells of its `cm_x` and `ρ`, in the rehashed commitment tree.

Both are defined in `Orchard/Proofs/IronwoodRecovery/View.lean`. The binary circuit
holds of some bits exactly when both hold, with the paths and the positions that it
takes:

- `binary_sound` (`Orchard/Proofs/Sound/IronwoodRecovery/Binary.lean`): the constraints
  of the binary circuit, over the cells that it binds, make both relations hold.
- `binary_complete` (`Orchard/Proofs/Complete/IronwoodRecovery/Binary.lean`): where both
  hold, with any paths and positions, some bits satisfy the binary circuit, and the
  circuit takes those paths and positions. The bits are those of an honest prover: the
  nibbles of each message, the bits of the cells of `cm_x` and `ρ`, each sibling, each bit
  of the position, and what the circuit computes from them.

Both are proved from the transcription of the binary circuit, template by template
(see "The proofs about the binary circuit"), and neither has a hypothesis about the
arithmetic circuit. Soundness of the whole circuit takes the two relations from
`binary_sound`, and completeness proves them of the assignment of an honest prover and
takes the bits of the binary circuit from `binary_complete`.
That the cells of each call hold the message that the statement names (the nibbles of a
seed, the constant nibbles of a tag, and the nibbles that a gate packs into each word of
an encoding) is proved from the constraints of the circuit
(`Orchard/Proofs/IronwoodRecovery/Hashes.lean`). Over an assignment that satisfies the
circuit, `Blake2bBindings` is then equivalent to the digests being the hashes of the
messages that the statement names (`bindings_iff`,
`Orchard/Proofs/IronwoodRecovery/Bindings.lean`).

`Membership` is equivalent to the root that each input declares being the root of a
path from the leaf of its `cm_x` and `ρ` (`membership_iff`,
`Orchard/Proofs/IronwoodRecovery/View.lean`). The declared witnesses of an assignment
hold at most one auxiliary input with given paths and positions
(`View.Decodes.unique`, `Orchard/Proofs/Sound/IronwoodRecovery/Decode.lean`).

### What is not proved

Nothing here decides whether a circuit accepts a pair of inputs that satisfies the
Action statement and meets an exceptional case of Sinsemilla.

Of the two layouts of the IronwoodJoinSplit circuit, only the one of the Hinoki proof
is transcribed, which leaves its BLAKE2b compressions to the binary circuit. Nothing
here is proved about the layout that constrains them in the arithmetic circuit
(`transcribe_recovery_circuit(false)`), or about the Hinoki proof system (see "What is
assumed").

## The layout of the proofs

`Orchard/Proofs/<version>.lean` is the whole interface of a version: `Accepts`, the
soundness theorem, and the completeness theorem. Its proofs are calls into
`Orchard/Proofs/Sound/` and `Orchard/Proofs/Complete/`. Everything else under
`Orchard/Proofs/` is in one of three places.

| Path | What it holds |
| --- | --- |
| `Orchard/Proofs/View.lean` | The declared values of a circuit in types shared by every version (`View`), and the relations `View.Decodes`, `View.Encodes`, and `View.EncodesNu6_3` that the theorems are stated with. |
| `Orchard/Proofs/Hypotheses.lean` | `NoExceptionalCase`, the hypothesis of the completeness theorems, and `ExceptAddressIntegrity`, the conditions of the statement other than diversified address integrity. |
| `Orchard/Proofs/Inhabitant.lean` | A primary and an auxiliary input that satisfy the Action statement and `NoExceptionalCase`. It names no circuit: `Orchard/Proofs/<version>/Inhabitant.lean` proves that each version accepts the input. |
| `Orchard/Proofs/IronwoodRecovery/Inhabitant.lean` | A primary and an auxiliary input that satisfy the IronwoodJoinSplit statement, and that the IronwoodJoinSplit circuit therefore accepts. |
| `Orchard/Proofs/Generators.lean` | `generators`, the generators with the coordinates that the implementation has, and what the proofs need of them: each window table is that of its base, and the coordinates of the Sinsemilla generators are those of points of the curve. |
| `Orchard/Proofs/Generators/` | The coordinates of the Sinsemilla generators and starting points, and a certificate for the window table of each fixed base, each with the check that the kernel evaluates. Generated. |
| `Orchard/Proofs/Connect.lean` | The command `action_circuit_view`, which defines `view` for a transcription. |
| `Orchard/Proofs/Gadgets/` | What both directions use of the gadgets that are specific to Orchard: the `Contract`, `Constraints`, and `Gates` of `Commit^ivk` and `NoteCommit` (see "How a gadget of Orchard is stated"), the gates of the Action circuit itself (`CircuitChecks.lean`), the equivalences that carry the library's Sinsemilla and Merkle definitions to the statement's, and the window tables of the Orchard fixed bases. |
| `Orchard/Proofs/<version>/` | What both directions use of one transcription, an input that its circuit accepts, and for `InsecurePreNu6_2` an input that it accepts and the Action statement does not (see "The shared modules of a version"). |
| `Orchard/Proofs/Sound/` | The soundness proofs (see "The soundness proofs"). |
| `Orchard/Proofs/Complete/` | The completeness proofs (see "The completeness proofs"). |

A module belongs outside `Sound/` and `Complete/` when it holds definitions,
contracts, equalities, or equivalences. A lemma that derives a consequence from a
constraint belongs in `Sound/`. A lemma that constructs an assignment, or shows that
one satisfies a constraint, belongs in `Complete/`.

### The shared modules of a version

| Module of `Orchard/Proofs/<version>/` | What it holds |
| --- | --- |
| `View.lean` | `view`, the declared values of an assignment. Hand-written for every version. |
| `Table.lean` | The words of the Sinsemilla generator table are below `2^10`, and are every 10-bit word. `generatorTable` and `rangeWords`, the lookup tables over the base field, with `rangeWords_fullRangeTable` for completeness. `Lookup.lookup0.disabled_holds` and the two after it: each lookup argument holds where none of its selectors is enabled. |
| `Cells.lean` | The cells of the regions of the circuit under the roles by which the halo2 library names them: the columns of the two Sinsemilla chips, the cells of a level of the Merkle path, and the cells of the declared scalars. |
| `MerkleLevels.lean` | The cells of each of the 32 levels of the Merkle path. Generated. |
| `Constants.lean` | `Constants params`, what the proofs of a version need of the numbers that its circuit fixes, and its parts. `fullGeneratorTable`: under `SinsemillaConstants params`, the lookup table holds every generator, which is what completeness needs of it. |
| `Generators.lean` | `constants`: `Constants` holds of `generators`. |
| `Inhabitant.lean` | `Inhabitant.accepts`: the circuit accepts the input of `Orchard/Proofs/Inhabitant.lean`, by completeness, so some assignment satisfies it. For `InsecurePreNu6_2`, also `Inhabitant.acceptsAnchored`: the assignment satisfies the constraint that the circuit lacks. Hand-written for every version. |
| `Counterexample.lean` | Of `InsecurePreNu6_2` only. A primary and an auxiliary input that the circuit accepts and the Action statement does not, `InsecurePreNu6_2.not_sound`, and that the other two versions reject that input (`fixedPostNu6_2_rejects` and `postNu6_3_rejects`). Hand-written. |

`Table.lean`, `Cells.lean`, `Constants.lean`, and `Generators.lean` are hand-written for
`FixedPostNu6_2` and replayed for the other two versions (see "The generated and
replayed modules").

### The soundness proofs

The proof has three layers.

- `Orchard/Proofs/Sound/Statement.lean` derives the Action statement, and its NU6.3
  extension, from a list of facts about a circuit's declared values
  (`Orchard.Proofs.Facts` and `FactsNu6_3` in `Orchard/Proofs/Sound/Facts.lean`).
  `Orchard/Proofs/Sound/Decode.lean` shows that well-typed cells hold an auxiliary
  input, and at most one (`View.Decodes.unique`). Both are proved once and used by
  every circuit version.
- The halo2 Lean library proves what the constraints of each halo2 chip instruction
  imply, without reference to a circuit. `Orchard/Proofs/Sound/Gadgets/` proves the
  same of what is specific to Orchard: the gates of `Commit^ivk` and `NoteCommit`
  establish their contracts (`sound`, and `Gates.constraints` and `Gates.sound` from
  the gates and the lookups of their regions), the value-balance step of the short
  multiplication, and the lemmas that carry the library's Sinsemilla and Merkle
  contracts to the statement's definitions.
- `Orchard/Proofs/Sound/<version>/` reads one transcription by the names of its
  fields, shows that its regions satisfy the `Constraints` of each instruction, and
  derives each fact from the contracts. `Orchard/Proofs/Sound/<version>.lean` gathers
  them into `facts`.

`Orchard/Proofs/Sound/Connect.lean` holds the text that is the same for every
version, as two commands used inside a transcription's namespace:
`action_circuit_connection` proves `facts`, calling one theorem of the directory for
each field of `Orchard.Proofs.Facts`; and `action_circuit_anchored` proves `anchored`.

The directory of a version holds these modules. The modules marked "generated" are
written by a script for every version. Every other module is hand-written for
`FixedPostNu6_2` and replayed for the other two versions.

| Modules of `Orchard/Proofs/Sound/<version>/` | What they prove | Theorems that `facts` calls |
| --- | --- | --- |
| `Lookup.lean`, `Ecc.lean`, `SinsemillaChip.lean`, `MulFixedCommon.lean`, `MulFixedRunningSum.lean` | What the shapes that several facts share establish: the range checks, point witnessing and addition, the gates of the two Sinsemilla chips, and the rows of a fixed-base multiplication. | |
| `Values.lean` | The note values are 64-bit. | `wellTyped_vOld`, `wellTyped_vNew` |
| `Merkle.lean`, `Merkle/HashToPoint.lean`, `Merkle/HashLayer.lean`, and the generated `Merkle/Levels.lean` | The Merkle path. `Levels.lean` states the contract of each of the 32 levels, each of which is a component variant of its own. | `merkle_path`, `wellTyped_pos` |
| `MulRows.lean`, `Mul.lean` | Variable-base multiplication, and `[ivk] g_d_old`. | `VarMul.pkd_old_derived` |
| `MulFixedFullWidth.lean`, `ValueCommitShort.lean`, `ValueCommit.lean`, `SpendAuth.lean` | Full-width and short fixed-base multiplication, the value commitment, and spend authority. | `value_commitment`, `spend_authority` |
| `WellTyped.lean`, `WellTyped/Points.lean`, `WellTyped/Scalars.lean` | The declared points are on the curve, and the declared scalars are made of 3-bit windows. | `wellTyped_gdOld`, `wellTyped_ak`, `wellTyped_pkdOld`, `wellTyped_gdNew`, `wellTyped_pkdNew`, `wellTyped_cmOld`, `wellTyped_alpha`, `wellTyped_rcv`, `wellTyped_rivk`, `wellTyped_rcmOld`, `wellTyped_rcmNew` |
| `CommitIvkChip.lean`, `CommitIvk.lean`, and the generated `CommitIvkRows.lean` | `Commit^ivk`. `CommitIvkRows.lean` reads the rows of its `hash_to_point` region. | `ivk_computed` |
| `NoteCommit.lean`, `NoteCommit/Base.lean`, `NoteCommit/Old.lean`, `NoteCommit/New.lean`, and the generated `NoteCommit/Rows.lean` | The two note commitments. `Rows.lean` reads the rows of their `hash_to_point` regions. | `old_note_commitment`, `new_note_commitment` |
| `Poseidon.lean`, `Poseidon/Permute.lean`, `NullifierBaseField.lean`, `Nullifier.lean` | The Poseidon hash, the multiplication by a base-field element, and the nullifier. | `nullifier` |

Only the theorems that `facts` calls take the whole circuit, `h : Action c instances`,
and conclude over `view c instances`. Every other lemma is stated over a shape, a
component, or a namespace.

### The completeness proofs

The proof has three layers, as the soundness proof has.

- The halo2 Lean library proves that the cells each chip instruction assigns satisfy
  its gates (`complete` and `assignment_gates` of each instruction).
  `Orchard/Proofs/Complete/Gadgets/` proves the same of what is specific to Orchard.
- `Orchard/Proofs/Complete/<version>/` builds the regions of one transcription from
  those cells, and proves the `Constraints` of each child namespace of the circuit,
  with an interface: a structure that states the value of every cell of the namespace
  that the circuit ties to a cell outside it, or declares. `Pieces.lean` derives the
  inputs of each namespace from the Action statement and `NoExceptionalCase`.
- `Orchard/Proofs/Complete/<version>.lean` assembles the assignment (`cells`), proves
  the circuit of it (`action`), each equality between two regions from the interfaces
  of the two, proves that its witnesses hold the auxiliary input (`decodes`), and
  concludes `complete`, which `action_complete` is.

What no transcription is needed for:

| Module of `Orchard/Proofs/Complete/` | What it proves |
| --- | --- |
| `HonestPath.lean` | The Merkle path that an honest prover computes is a `MerklePathDefined` when every one of its hashes is a point. |
| `Gadgets/CommitIvk.lean` | `CommitIvk.complete`: for every `ak`, `nk`, and `rivk` whose `Commit^ivk` is a point, the cells that `commit_ivk` assigns (`CommitIvk.assignment`) satisfy `CommitIvk.Gates`, with `ivk` in the output cell. `CommitIvk.complete_of_ne_none` takes the hypothesis as `NoExceptionalCase.commitIvk` gives it. |
| `Gadgets/NoteCommit.lean` | `NoteCommit.YCanonicity.complete`: for every `y`, the cells that `y_canonicity` assigns satisfy `YCanonicity.Gates`, with the low bit of `y` in the returned cell. `NoteCommit.complete`: for every pair of point cells, 64-bit value, `ρ`, `ψ`, and `rcm` whose `NoteCommit` is a point, the cells that `note_commit` assigns (`NoteCommit.assignment`) satisfy `NoteCommit.Gates`, with the commitment in the output cells. `NoteCommit.complete_of_ne_none` takes the hypothesis as `NoExceptionalCase.oldNoteCommit` and `NoExceptionalCase.newNoteCommit` give it. |
| `Gadgets/MulFixedShort.lean` | The magnitude and the sign of `v_old - v_new` satisfy `v_old - v_new = magnitude * sign` and the contract of the short signed multiplication, with `[v_old - v_new] B` in the output cells (`signed_complete`). |
| `Gadgets/CircuitChecks.lean` | The gate `Orchard circuit checks` holds of the row of the two note values (`CircuitChecks.complete`) and of each row of the cross-address checks from NU6.3 (`CircuitChecks.crossAddress_complete`), and the gate of the field addition holds of a sum (`AddChip.complete`). |

Each `complete` is about cell values, and mentions no transcription. The hypotheses
about the circuit's constants are `FullGeneratorTable` (`fullGeneratorTable` of a
version's `Constants.lean`), the window table of the randomness base, and the order
of the group, which the theorems of `Orchard/Proofs/<version>.lean` discharge.

The directory of a version holds these modules. The modules marked "generated" are
written by a script for every version. Every other module is hand-written for
`FixedPostNu6_2` and replayed for the other two versions.

| Modules of `Orchard/Proofs/Complete/<version>/` | What they prove |
| --- | --- |
| `Regions.lean` | The regions that more than one part of the circuit lays out, each with its shape from the constraints of the halo2 library: a region of one cell, the two range checks, complete addition, and the rows of a fixed-base multiplication. |
| `MerklePath/Regions.lean`, `MerklePath/Complete.lean`, and the generated `MerklePath/HashToPointRegion.lean` and `MerklePath/LevelRegions.lean` | The Merkle path: `merklePath_complete`, for a path that is a `MerklePathDefined`. `LevelRegions.lean` builds the regions of each of the 32 levels. |
| `NoteCommit/Regions.lean`, `NoteCommit/Old.lean`, `NoteCommit/New.lean`, and the generated `NoteCommit/HashRegion.lean` | The two note commitments: `noteCommitOld_complete` and `noteCommitNew_complete`, for inputs whose commitment is not `⊥`. `HashRegion.lean` builds their `hash_to_point` regions. |
| `Ivk/Regions.lean`, `Ivk/Commit.lean`, `Ivk/Mul.lean`, and the generated `Ivk/CommitHashRegion.lean` | `Commit^ivk` and `[ivk] g_d_old`: `commitIvk_complete`, for inputs whose commitment is not `⊥`, and `ivkMul_complete`, for every scalar and every base other than the identity. |
| `Value/FullWidth.lean`, `Value/Short.lean`, `Value/BaseFieldElem.lean`, `Value/Poseidon.lean`, `Value/ValueCommit.lean`, `Value/Nullifier.lean`, `Value/SpendAuth.lean` | The fixed-base multiplications and the Poseidon hash, and from them the value commitment, the nullifier, and `[alpha] SpendAuthG`: `valueCommit_complete`, `nullifier_complete`, and `spendAuth_complete`, for every input. |
| `Pieces.lean` | The regions of the circuit itself, the instance cells of a primary input (`instances` and `PublicRows`), and `pieces_of`: cells of the eight child namespaces that satisfy their constraints and hold the inputs, for every pair of inputs that satisfies `ExceptAddressIntegrity` and `NoExceptionalCase`, given cells of `[ivk] g_d_old` whose result is `pk_d_old`. `pieces_exist` gives them for every pair that satisfies the Action statement. |

`Orchard/Proofs/Complete/<version>.lean` is hand-written for every version, since the
circuits differ in the fields of `Action` (see "Circuit versions"):
`Orchard/Proofs/Complete/InsecurePreNu6_2.lean` also proves that the assignment
satisfies the constraint the circuit lacks (`anchored`), and that without it the
circuit accepts inputs whose `pk_d_old` is not `[ivk] g_d_old`
(`complete_insecureUnanchored`), and `Orchard/Proofs/Complete/PostNu6_3.lean` builds
the region of the cross-address checks and the instance cell of `disableCrossAddress`.

### The proofs about the binary circuit

The binary circuit is stated as templates (see "The binary circuit"), and the proofs
about it are per template: a theorem about a template is proved once, from the theorems
about the templates that it uses, and holds at every place where the circuit uses the
template. The modules are in three places, and all but the ones named as hand-written
are generated. No module of the soundness proofs imports a module of the completeness
proofs, and none of the completeness proofs imports one of the soundness proofs: what
both need is in the shared modules, and the two meet in
`Orchard/Proofs/IronwoodRecovery.lean`.

| Path | What it holds |
| --- | --- |
| `Orchard/Proofs/IronwoodRecovery/Binary/Rel.lean`, `Rel/` | For every template, `Segment.«T».Rel`, the relations among the bits of its inputs that hold wherever the circuit uses it, and what the words of each of its constraints are; and, for an `add three` that is carry gates and an `add`, and for the templates `mix`, `BLAKE2b round`, `BLAKE3 round`, `BLAKE2b compression`, `BLAKE3 derive-key block`, and `BLAKE2b-512`, `Segment.«T».of_parts`: its outputs are the function of `Halo2.Gadgets.Blake2b.Words` or `Halo2.Gadgets.Blake3.Words` of its inputs, where the outputs of each child are the function of the inputs of the child. The other templates with children, `prf_expand_*`, `leaf`, `level`, `membership_old_*`, and `circuit`, have no `of_parts`: a lemma of `Calls.lean` or `Tree.lean` is what each computes from what its children compute. Both directions use them. |
| `Orchard/Proofs/IronwoodRecovery/Binary/Bound.lean` | That the cells that the arithmetic circuit passes to each `prf_expand_*` are the rows of the two columns of its BLAKE2b-512 call. |
| `Orchard/Proofs/IronwoodRecovery/Binary/Calls.lean`, `Tree.lean` | Hand-written: a BLAKE2b-512 call and a path of the rehashed tree, over words, with what the templates `prf_expand_*`, `leaf`, `order the children`, `level`, and `membership_old_*` compute from what their children compute. |
| `Orchard/Proofs/Sound/IronwoodRecovery/Binary.lean` | Hand-written: `binary_sound`. |
| `Orchard/Proofs/Sound/IronwoodRecovery/Binary/` | `Segment.«T».sound`: the constraints of a template make its outputs the function of `Halo2.Gadgets.Blake2b.Words` or `Halo2.Gadgets.Blake3.Words` of its inputs. For a template that has `of_parts`, it is `of_parts` of `sound` of each child, and for `prf_expand_*`, `level`, and `membership_old_*` it is a lemma of `Calls.lean` or `Tree.lean` of `sound` of each child. `Leaves/` has the adders, `Hashes/` the templates from `mix` to a BLAKE2b compression and a BLAKE3 block, and `Calls/` the templates from `BLAKE2b-512` to `circuit`. `Leaf.lean`, for `leaf` and `order the children`, is hand-written. |
| `Orchard/Proofs/Complete/IronwoodRecovery/Binary.lean` | Hand-written: `binary_complete`. |
| `Orchard/Proofs/Complete/IronwoodRecovery/Binary/` | For every template, `Segment.«T».fill`, the bits of an honest prover from the inputs of the template; `complete`, that a segment whose bits are those satisfies the constraints of the template; and `out`, what its outputs then are: for an adder, what `fill` put in the slots and the derived forms of the sum, and for a template that has `of_parts`, `of_parts` of `out` of each child. `Hashes/` has the templates from the adders to a BLAKE2b compression and a BLAKE3 block, and `Calls/` the templates from `BLAKE2b-512` to `circuit`. `Leaf.lean`, for `leaf` and `order the children`, and `Honest.lean`, the bits that the cells of an assignment give, are hand-written. |

The halo2 Lean library has what these use of bits, words, and the two hash functions
(`Halo2/Proofs/Binary/`, and `Halo2/Gadgets/Blake2b/` and `Halo2/Gadgets/Blake3/`).

### How a gadget of Orchard is stated

`Commit^ivk`, `NoteCommit`, and `y_canonicity` are stated as the halo2 Lean library
states an instruction ("How a gadget is stated" of its README), with the declarations
of one gadget in one namespace, `Orchard.Proofs.Gadgets.<Gadget>`, over three modules:

| Module | Holds |
| --- | --- |
| `Orchard/Proofs/Gadgets/<Gadget>.lean` | `Contract`, `Constraints`, `Cells`, and `Gates`. `Constraints` takes `commit`, the range checks, and `y_canonicity` by their contracts, and `Gates` has their gates and lookups in the place of the contracts, so that it is what the regions of the gadget state. |
| `Orchard/Proofs/Sound/Gadgets/<Gadget>.lean` | `sound : Constraints … → Contract …`, `Gates.constraints : Gates … → Constraints …`, and `Gates.sound : Gates … → Contract …`. |
| `Orchard/Proofs/Complete/Gadgets/<Gadget>.lean` | The cells that the Rust assigns, as definitions (`assignment`, and a definition for each piece), `assignment_gates`, and `complete`, which concludes `Gates`. |

`Orchard/Proofs/Gadgets/CircuitChecks.lean` states the two gates of the Action circuit
itself as `CircuitChecks.Constraints` and `AddChip.Constraints`. They are what the
gates state, and have no `Gates`.

### Where the statement departs from a naive reading

- **Merkle path validity** is `MerklePath` in `Orchard/Spec/Action.lean`, not
  equality with a computed root. As the specification notes (§ 4.9 and § 4.18.4),
  the circuit does not check that the encodings each layer hashes are canonical,
  and constrains nothing when a layer's hash is `⊥`. `MerklePath` is the condition
  with those two allowances, and the stricter one cannot be proved of the circuit.
  `MerklePath.eq_merkleRoot` in `Orchard/Proofs/Gadgets/Merkle.lean` states when
  the two agree: when at every level neither input has a second encoding and the
  hash is not `⊥`.
- **`InsecurePreNu6_2`** does not constrain the base that the incomplete-addition
  rows of `[ivk] g_d_old` add. Its theorem, `action_sound_of_anchored`, takes that
  constraint (`anchored`) as a hypothesis. The other two versions prove it. Without
  it the circuit does not establish the statement: `InsecurePreNu6_2.not_sound` of
  `Orchard/Proofs/InsecurePreNu6_2/Counterexample.lean` gives an input that the
  circuit accepts and whose `pk_d_old` is not `[ivk] g_d_old`.

### What is assumed

- The theorems are about the transcriptions under `Orchard/Circuit`, which
  `halo2_proofs::dev::lean` renders from the circuit of each version as its
  implementation of the `Circuit` trait defines it. That the renderer states that
  circuit faithfully is not proved; CI checks that each committed transcription is
  what the circuit renders to (see "Regenerating the transcriptions"). The theorems
  do not cover floor planning, or the transformations of the circuit that follow it,
  such as combining selectors.
- The theorems about the IronwoodJoinSplit circuit are also about
  `Orchard/Circuit/IronwoodRecovery/Binary.lean`, which
  `halo2_proofs::dev::lean::binary` renders from the binary circuit of the Hinoki
  proof. That the renderer states that circuit faithfully is not proved. The renderer
  expands its templates again and compares each gate, derived form, word addition,
  binding, and input with the circuit; CI checks that the committed module is what the
  circuit renders to; and the test `annotated_binary_circuit_is_that_of_the_pinned_key`
  of `src/circuit/recovery/proof.rs` checks that the circuit that is rendered, which is
  built with the names of its parts, is the one that the pinned key of the proof is
  compiled from: a key compiled from it has the pinned digest.
- A binding of the binary circuit is stated as `Halo2.Binary.Binding`
  (`Halo2/Proofs/BinaryPrelude.lean` of the halo2 Lean library): the cell holds the bits
  as an integer below the modulus of the field. That the Hinoki proof system enforces
  this of a binding of as many bits as the modulus has, as each of the two leaf cells
  of a note is bound, is not proved: the documentation of `BinaryCircuitBuilder::bind`
  requires it of the proof system.
- `IronwoodJoinSplit` (`Orchard/Circuit/IronwoodRecovery.lean`) is the conjunction of the
  arithmetic circuit and the binary circuit, the second over the cells of the first
  that `Arithmetic.Circuit.binaryBound` reads. That a Hinoki proof attests that
  conjunction is not proved. Nor is the map from the binary circuit to those cells: a
  binding takes the column and the absolute row of its cell, which a floor planner
  decides, and `Layout::from_circuit_annotated` of
  `src/circuit/recovery/proof/layout.rs` gives the renderer the cell that
  `CircuitLayout::from_circuit_with_cells` of `halo2_proofs` finds at each address.
- `PrimaryInput.encoding` and `PrimaryInputNu6_3.encoding`
  (`Orchard/Spec/Action.lean`) are the order in which the theorems read the primary
  input from the instance column. That it is the order in which
  `Instance::to_halo2_instance` of `src/circuit.rs` writes it is not proved.
- `JoinSplitPrimaryInput.encoding` (`Orchard/Spec/IronwoodJoinSplit.lean`) is the order
  in which the theorems about the IronwoodJoinSplit circuit read the primary input
  from the three instance columns. That it is the order in which
  `Instance::to_halo2_instance` of `src/circuit/recovery.rs` writes it is not proved.
- The Poseidon hash of the statement is `Poseidon.hash` of the halo2 Lean library,
  whose round constants and MDS matrix are those of `halo2_poseidon`, copied from the
  Rust. That they are the ones that § 5.4.1.10 of the specification generates is not
  proved in Lean. Tests of `halo2_poseidon` check that the Lean constants are its
  own, that its own are what its implementation of the generation procedure
  produces, and its permutation against the test vectors of the reference
  implementation.
- `PRF^expand` of the IronwoodJoinSplit statement is BLAKE2b-512 as
  `Blake2b.blake2b512` of the halo2 Lean library defines it. That it is the function
  that RFC 7693 specifies is not proved: the library checks it against three hashes,
  one of them of the RFC, with `#guard`, which compiled code evaluates and the kernel
  does not.
- The hashes of the rehashed commitment tree are `rehashLeaf` and `rehashNode` of
  `Orchard/Spec/RehashedTree.lean`, which are specified from
  `src/circuit/recovery/tree.rs`: the page of the statement leaves them open. They are
  BLAKE3 in its key derivation mode, as `Blake3.deriveKey` of the halo2 Lean library
  defines it, and that it is the function of the BLAKE3 paper is not proved: the
  library checks it against test vectors of the reference implementation with
  `#guard`. That `rehashLeaf` and `rehashNode` are what `leaf_digest` and `parent` of
  the Rust compute is not proved either: `#guard`s of the module check nine hashes, and
  the test `leaf_and_node_digests_are_those_of_the_lean_specification` of `tree.rs`
  asserts the same nine of the Rust. The kernel evaluates none of these checks.
- The theorems are about `generators` (`Orchard/Proofs/Generators.lean`): the
  points whose coordinates `src/constants` has for the fixed bases and the starting
  points of the Sinsemilla hashes, and the points whose coordinates the lookup table
  of the circuit has for the Sinsemilla generators. That these are the group hashes
  that the specification defines its generators as is not proved: hashing to the
  curve is not defined here. That the numbers each circuit fixes are derived from
  them is proved (`constants` of `Orchard/Proofs/<version>/Generators.lean`, and of
  `Orchard/Proofs/IronwoodRecovery/Generators.lean` for the IronwoodJoinSplit
  circuit, which fixes window tables of its own).
- The theorems depend on one axiom beyond Lean's three: the one that
  `native_decide` adds for `CompElliptic.Curves.Pasta.Pallas.q_nsmul_Gpt`, the fact
  that `q` annihilates the point `(-1, 2)`, which compiled code evaluates and the
  kernel does not. CompElliptic derives the order of the Pallas group from it, and
  the proofs use that order (`Halo2.Gadgets.Pasta.q_nsmul`). `assert_axioms`, at
  the end of each `Orchard/Proofs/<version>.lean`, of
  `Orchard/Proofs/IronwoodRecovery.lean`, and of each module that holds another
  theorem this file cites, fails the build if one of those theorems depends on any
  other axiom.

## The halo2 Lean library

The project requires the Lean package in the `lean` directory of the
[halo2 repository](https://github.com/zcash/halo2), at a pinned revision:

```toml
[[require]]
name = "Halo2"
git = "https://github.com/zcash/halo2"
rev = "<revision>"
subDir = "lean"
```

The revision is the one that the crate's halo2 dependencies are built from (see "The
halo2 version"): the transcriptions import the library's prelude, the library's proofs
are about the chips of that revision, and `Orchard/Spec/IronwoodJoinSplit.lean` takes
BLAKE2b-512 from it. After changing it, run `lake update Halo2` to rewrite
`lake-manifest.json`.

To work on the library and this project together, require a checkout of halo2 by
path in place of `git`, `rev`, and `subDir`, as `path = "../../halo2/lean"` for a
checkout beside this repository. Do not commit that change.

The library and this project pin the same Lean version and the same Mathlib
revision. Keep them equal when either changes.

## Building

Install [elan](https://github.com/leanprover/elan). The Lean version is pinned in
`lean-toolchain`, and Mathlib and the halo2 Lean library are required in
`lakefile.toml`. From this directory:

```text
lake exe cache get
lake build
```

`lake exe cache get` downloads Mathlib's compiled files. `lake build` fetches the
halo2 library, and builds
`Orchard.lean` and everything it imports: the modules of the halo2 library that this
project uses, and the modules under `Orchard/`.

## Regenerating the transcriptions

The files under `Orchard/Circuit` are written by an example in this crate, one file
per circuit version. From the crate root:

```text
cargo run --release --features circuit --example transcribe_action_circuit
```

To check that the committed files are what the circuits render to, without
writing anything:

```text
cargo run --release --features circuit --example transcribe_action_circuit -- --check
```

`--check` exits with a failure, and lists the files that differ, if any does. A
directory given as the last argument replaces `lean/Orchard/Circuit`.

Regenerate after any change to the circuit, or to the `halo2_proofs` and
`halo2_gadgets` versions it is built with. Then rerun the scripts of "The generated
and replayed modules", and run `lake build`: a change to a region or a cell name can
break a proof in `Orchard/Proofs`, and the build reports where.

### The IronwoodJoinSplit circuit

`Orchard/Circuit/IronwoodRecovery.lean` and its submodules
`Orchard/Circuit/IronwoodRecovery/Arithmetic.lean` and
`Orchard/Circuit/IronwoodRecovery/Binary.lean` are written by a second example, which
needs the `recovery-circuit` feature and takes the same arguments:

```text
cargo run --release --features recovery-circuit --example transcribe_recovery_circuit
cargo run --release --features recovery-circuit --example transcribe_recovery_circuit -- --check
```

The Hinoki proof has an arithmetic circuit and a binary circuit, and
`Orchard.Circuit.IronwoodRecovery` states the two together, as the `Prop`

```lean
IronwoodJoinSplit (c : Arithmetic.Circuit.Cells F) (instances : Nat → Nat → F)
    (slot derived : Nat → Bool)
```

which is `Arithmetic.Circuit c instances ∧ Binary.Circuit slot derived
(Arithmetic.Circuit.binaryBound c)`: the arithmetic circuit holds of the cells `c`, and
the binary circuit holds of its bits and of the cells of the arithmetic circuit that it
binds. Each is a submodule, in the namespace of its name.

The arithmetic module states the arithmetic circuit as the `Prop` `Arithmetic.Circuit`.
It is the circuit that the Hinoki proof is made of, and a transcription states only what
the gates, lookups, and equalities of that circuit constrain. Two parts of the
statement are constrained by the binary circuit of the proof instead, and the module
says nothing about them:

- **The BLAKE2b compressions.** Each hash appears as the nibbles that its region
  assigns, and digest cells named for the hash, such as `prf_expand_ask`, in a region
  `BLAKE2b-512 digest`, with no relation between the nibbles and the words.
- **Membership in the rehashed tree.** The limbs of each computed root are cells of one
  advice column, with no relation between the commitment and `rho` of a note and its
  root.

A proof about this circuit alone has to take both relations as hypotheses.

The module names the cells that the binary circuit binds, by the names that the binary
circuit gives them. `Arithmetic.Circuit.BinaryBound.«circuit» F` has a field for each
membership and each hash, `«membership_old_1»` to `«prf_expand_rcm_new_2»`:

- A membership holds the leaf fields `«cmx»` and `«rho»`, and `«root»`, the two limbs
  of the computed root.
- A hash holds `«preimage»`, a cell for each nibble, and `«digest»`, its eight words.

`Arithmetic.Circuit.binaryBound c` reads them from the cells `c` of the circuit.

#### The binary circuit

`Orchard/Circuit/IronwoodRecovery/Binary.lean` states the binary circuit, in the
namespace `Orchard.Circuit.IronwoodRecovery.Binary`, as the `Prop`
`Circuit slot derived cells`: of the bit in each slot of the circuit, the bit of each
derived form, and the cells `cells : Arithmetic.Circuit.BinaryBound.«circuit» F` that
the arithmetic circuit shares with it. The module imports the first one for those
structures. It is the circuit of the segments that the arithmetic circuit assigns, in
the order of synthesis, which the key of the proof is compiled from.

The circuit has over a million gates, so the module does not state it gate by gate.
It states each operation of the circuit once, as a template over the words that the
operation is given, and each use of an operation by the words that it is given there.
`lean/README.md` of the halo2 repository gives the declarations of a template. The
templates of this circuit are these, each `Segment.«<name>»` and each using the ones
after it:

| Template | What it is |
| --- | --- |
| `circuit` | The whole circuit: a segment for each hash and for the path of each input, in the order in which the arithmetic circuit assigns them, under the name that the circuit gives each where it calls it, from `prf_expand_ask` to `prf_expand_rcm_new_2`. |
| `membership_old_1`, `membership_old_2` | The path of one note: the two leaf fields, each 255 input bits bound to a cell of the arithmetic circuit, a position bit and a sibling for each level as inputs, a `leaf` and 32 uses of `level`, with the 256 bits of the root bound to the two root limbs of the arithmetic circuit. |
| `leaf` | The BLAKE3 block that hashes the two leaf fields. |
| `level` | `order the children`, of the node, the position bit, and the sibling that it is given, and the BLAKE3 block that hashes the two children. |
| `BLAKE3 derive-key block` | Seven uses of `BLAKE3 round` and `BLAKE3 chaining value`. |
| `prf_expand_ask` and the other hashes | The preimage as input bits, each nibble bound to a cell, a `BLAKE2b-512` of one or two `BLAKE2b compression`, each twelve uses of `BLAKE2b round`, and each word of the digest bound to a cell. |
| `BLAKE3 round`, `BLAKE2b round` | Eight uses of `mix`. |
| `mix` | The quarter-round: two uses of `add three`, two of `add`, and four rotations. |
| `add`, `add three` | A wrapping addition of two or three words, as a word addition that the arithmetic part of the proof checks, or as carry gates. |

A name is numbered where its segments do not all state the same, as
`Segment.«BLAKE3 derive-key block #5»`. The key of each level of the tree is folded into the
first round of its block, so each level has a block, a first round, and first mixes of
its own, and the other rounds are shared. The proof checks a budget of the additions
of each word size as word additions, and each budget runs out part of the way through
the circuit, so an addition before that point and one after it are different templates.

A segment that binds cells holds them as `s.cells`, a value of the structure that the
first module declares for it, and states its bindings of named cells, as
`BindSlices modulus s.cells.«preimage» 4 s.«preimage»`: each cell of the preimage
holds the next four bits. Neither
module holds a column, a row, or the index of a region, so both are the same
whichever floor planner places the regions.

`orchard::circuit::transcribe_recovery_circuit(false)` transcribes the layout that
constrains BLAKE2b in the circuit itself. It renders to about 196 MB of Lean, so no
example writes it.

#### The declared values

The circuit declares the values of the statement in
`Orchard/Spec/IronwoodJoinSplit.lean`, which the module gives as
`Arithmetic.Circuit.witness`, `Arithmetic.Circuit.intermediate`, and
`Arithmetic.Circuit.publicInputs`. A value has the name the Action circuit gives it
where the two statements share it. A value that the statement has for each input or
output ends in `_1` or `_2`, as the statement counts.

| Structure | Values |
| --- | --- |
| `Witness` | The auxiliary input, but for `path` and `pos`, which only the binary circuit has: `sk`, and for each note `rseed_old`, `internal`, `g_d_old`, `rho_old`, `v_old`, `rseed_new`, `g_d_new`, `pk_d_new`, and `v_new`. |
| `Intermediate` | What the statement derives: `ask`, `ak_P`, `nk`, `rivk_ext`, `rivk_int`, `ivk_ext`, `ivk_int`, and for each note `ivk`, `pk_d_old`, `psi_old`, `rcm_old`, `cm_old`, `root`, `rho_new`, `psi_new`, `rcm_new`, and `cm_new`. |
| `Intermediate` | What leaves a region that hashes with BLAKE2b: each hash, as `prf_expand_<value>`, and the encoding of each note, as `noterepr_old` and `noterepr_new`. |
| `PublicInputs` | `anchor_low`, `anchor_high`, `nf_old`, `cmx`, `sighash_low`, `sighash_high`, and `v_net`. |

The two layouts declare the same values, with the same names and types. They differ
in the cells of the regions that hash, and in the numbers of the columns. `HashBindings`
(`Orchard/Proofs/IronwoodRecovery/HashBindings.lean`) states what the hash regions
establish over the declared values: each digest is the hash of the message that the
statement names. For the layout that this module transcribes it is proved from
`Blake2bBindings`, which the binary circuit constrains (`hashBindings`,
`Orchard/Proofs/IronwoodRecovery/Hashes.lean`). The other layout is not transcribed.

### The halo2 version

The examples need the `halo2_proofs::dev::lean` module and the declaration methods
that `src/circuit.rs` calls, and the IronwoodJoinSplit circuit needs the Hinoki
backend. No published `halo2_proofs` and `halo2_gadgets` has both, so the crate's
`Cargo.toml` takes `halo2_proofs`, `halo2_gadgets`, and `halo2_poseidon` from a
revision of the halo2 repository, on a branch that merges the two.

To move to another revision, change `rev` in the four entries of `Cargo.toml` and in
the `Halo2` requirement of `lean/lakefile.toml` to the same value, then run:

```text
cargo update halo2_proofs halo2_gadgets halo2_poseidon
(cd lean && lake update Halo2)
```

and regenerate the transcriptions.

## The generated and replayed modules

Three kinds of module under `Orchard/Proofs/` are written by a script: the replayed
modules, the generated modules of each version, and the window tables. Each starts
with a line or a paragraph that names its script, and `.gitattributes` in the crate
root marks each as generated. Every script is run from this directory, needs only
Python 3 and its standard library, and gives its full usage in its docstring.

To check all of them at once, without writing anything:

```text
python3 scripts/check.py
```

It runs the check of every script below, for every version, prints one line per
check, and exits with a failure if any module is not what its script writes. It
does not check the transcriptions against the Rust circuits (see "Regenerating the
transcriptions").

### Replayed modules

The hand-written modules under `Orchard/Proofs/FixedPostNu6_2/`,
`Orchard/Proofs/Sound/FixedPostNu6_2/`, and `Orchard/Proofs/Complete/FixedPostNu6_2/`
name the transcription relative to their namespace, and read it by the names of its
fields, so the same text states and proves the same of the other versions.
`replay.py` writes each of them into the matching directory of another version,
`Orchard/Proofs/<version>/`, `Orchard/Proofs/Sound/<version>/`, or
`Orchard/Proofs/Complete/<version>/`, changing the name `FixedPostNu6_2` to the name
of that version and nothing else, under a first line that says where it came from.
After changing a module of `FixedPostNu6_2`:

```text
python3 scripts/proofgen/replay.py InsecurePreNu6_2
python3 scripts/proofgen/replay.py PostNu6_3
```

`replay.py` does not write `View.lean` and `Inhabitant.lean`, which are hand-written
for each version, nor `Counterexample.lean`, which only `InsecurePreNu6_2` has, nor
the eight generated modules of the next section.

A replayed module must read nothing that a version lacks (see "Circuit versions"):
it would fail to build in that version, and `lake build` reports where. Of the
differences between the versions, only `action_circuit_anchored`, which
`Orchard/Proofs/Sound/InsecurePreNu6_2.lean` does not use, reads the two equalities
that `InsecurePreNu6_2` lacks, and only `Orchard/Proofs/Sound/PostNu6_3.lean` reads
what `PostNu6_3` adds. No module under `Orchard/Proofs/Complete/<version>/` reads the
structure `Action`: `Orchard/Proofs/Complete/<version>.lean`, which does, is
hand-written for every version.

### Generated modules of each version

Eight modules of every version spell names and numbers that only the transcription
knows, and are rendered from the transcription of that version: `MerkleLevels.lean`
of `Orchard/Proofs/<version>/`; `Merkle/Levels.lean`, `CommitIvkRows.lean`, and
`NoteCommit/Rows.lean` of `Orchard/Proofs/Sound/<version>/`; and
`MerklePath/HashToPointRegion.lean`, `MerklePath/LevelRegions.lean`,
`Ivk/CommitHashRegion.lean`, and `NoteCommit/HashRegion.lean` of
`Orchard/Proofs/Complete/<version>/`. After regenerating a transcription, for each
`<version>` of the Action circuit:

```text
python3 scripts/proofgen/merkle_gen.py <version> .
python3 scripts/proofgen/sinsemilla_gen.py <version>
python3 scripts/proofgen/merkle_complete_gen.py <version>
python3 scripts/proofgen/commit_ivk_region_gen.py <version>
python3 scripts/proofgen/notecommit_complete_gen.py <version>
```

The IronwoodJoinSplit circuit has eight generated modules, besides the proofs about its
binary circuit. Five read regions and
components of the transcription as contracts of the halo2 Lean library, one certifies
the window tables, one names regions of the complete-curve chip by number, and the last
proves components satisfiable:

- `Orchard/Proofs/Sound/IronwoodRecovery/Reduction/Regions.lean`: the regions, the
  namespaces, and the components of the reduction chip.
- `Orchard/Proofs/IronwoodRecovery/Blake2b/Regions.lean`: for every region that
  hashes with BLAKE2b, the constant that each nibble of a tag is, and the word that
  each run of the packing gate packs.
- `Orchard/Proofs/IronwoodRecovery/WindowTables.lean`: the window table of every
  fixed-base multiplication of the complete-curve chip, as the numbers that its window
  regions fix.
- `Orchard/Proofs/IronwoodRecovery/WindowCerts.lean`: for each of those tables, the
  certificate from which the Lean kernel evaluates that it is the window table of its
  fixed base.
- `Orchard/Proofs/IronwoodRecovery/CompleteCurveRegions.lean`: the window regions and
  the regions of the incomplete additions of every fixed-base multiplication of the
  complete-curve chip, and the symbol regions of every `sinsemilla_hash`, by number.
- `Orchard/Proofs/Sound/IronwoodRecovery/CompleteCurve/Regions.lean`: every
  fixed-base multiplication of the complete-curve chip.
- `Orchard/Proofs/Sound/IronwoodRecovery/CompleteCurve/SinsemillaRegions.lean`: every
  `sinsemilla_hash`, `blind`, and `sinsemilla_commit` of the complete-curve chip.
- `Orchard/Proofs/Complete/IronwoodRecovery/CompleteCurve/Regions.lean`: the cells of
  every component of the complete-curve chip, and that every honest input has cells
  that satisfy the component.

After regenerating that transcription:

```text
python3 scripts/proofgen/reduction_gen.py
python3 scripts/proofgen/blake2b_gen.py
python3 scripts/proofgen/complete_curve_gen.py
```

The proofs about the binary circuit are generated from its transcription, a module or a
directory of modules for each kind of template (see "The proofs about the binary
circuit"). Each script reads what the ones before it wrote, so after regenerating the
transcription of the binary circuit, run them in this order:

```text
python3 scripts/proofgen/binary_leaves_gen.py
python3 scripts/proofgen/binary_hashes_gen.py
python3 scripts/proofgen/binary_calls_gen.py
python3 scripts/proofgen/binary_complete_gen.py
```

Each fails, and names the module, if a directory that it writes holds a module that it
does not write. The four take several minutes together.

### Window tables

The modules under `Orchard/Proofs/Gadgets/MulFixed/` hold the window tables of the
fixed bases, as lists of numbers read from the fixed cells of a transcription. The
three transcriptions fix the same numbers, so any `<version>` renders the same
files. After a change to a fixed base, run each table script of the next section.

The check of a table script compares the module with what the transcription
renders to.

The modules under `Orchard/Proofs/Generators/` hold, for each table, a certificate
that it is the window table of the base whose coordinates `src/constants/fixed_bases`
has, and the coordinates of the Sinsemilla generators and starting points.
`generators_gen.py` writes them, from the tables, the lookup table of the
`FixedPostNu6_2` transcription, and the Rust files. The Lean kernel evaluates each
certificate when the library is built, so a table that is not the window table of
its base fails the build. After a change to a fixed base or to a Sinsemilla
constant, run the table scripts and then `generators_gen.py`.

### The scripts

`<version>` is `FixedPostNu6_2`, `InsecurePreNu6_2`, or `PostNu6_3`. The scripts that
take a `<version>` are for the Action circuit.

| Script | Writes | Check |
| --- | --- | --- |
| `scripts/check.py` | Nothing. | Runs every check below, for every version. |
| `scripts/proofgen/replay.py <target>` | Every module of `Orchard/Proofs/<target>/`, `Orchard/Proofs/Sound/<target>/`, and `Orchard/Proofs/Complete/<target>/` other than `View.lean`, `Inhabitant.lean`, `Counterexample.lean`, and the eight generated modules, from the three directories of `FixedPostNu6_2`. `<target>` is `InsecurePreNu6_2` or `PostNu6_3`. | `replay.py <target> --check`, which also fails if a directory of the target holds a module that is neither replayed, generated, nor one of those three. |
| `scripts/proofgen/merkle_gen.py <version> .` | `Orchard/Proofs/<version>/MerkleLevels.lean`, the cells of every level of the Merkle path, and `Orchard/Proofs/Sound/<version>/Merkle/Levels.lean`, the contract of each level. | `merkle_gen.py <version> . --check`, which also checks the `Q` of the `MerkleCRH` hashes. |
| `scripts/proofgen/sinsemilla_gen.py <version>` | `CommitIvkRows.lean` and `NoteCommit/Rows.lean` of `Orchard/Proofs/Sound/<version>/`: the rows of the `hash_to_point` regions of `Commit^ivk` and of the two note commitments, and the contract of each region. | `sinsemilla_gen.py --check <version>` |
| `scripts/proofgen/merkle_complete_gen.py <version>` | `MerklePath/HashToPointRegion.lean` and `MerklePath/LevelRegions.lean` of `Orchard/Proofs/Complete/<version>/`: the `hash_to_point` region of each Merkle chip, and the regions of each level of the Merkle path, each with its shape from the gates of the instruction. | `merkle_complete_gen.py --check <version>` |
| `scripts/proofgen/commit_ivk_region_gen.py <version>` | `Ivk/CommitHashRegion.lean` of `Orchard/Proofs/Complete/<version>/`: the `hash_to_point` region of `Commit^ivk`, with its shape. | `commit_ivk_region_gen.py --check <version>` |
| `scripts/proofgen/notecommit_complete_gen.py <version>` | `NoteCommit/HashRegion.lean` of `Orchard/Proofs/Complete/<version>/`: the `hash_to_point` regions of the two note commitments, each with its shape. | `notecommit_complete_gen.py --check <version>` |
| `scripts/proofgen/reduction_gen.py` | `Reduction/Regions.lean` of `Orchard/Proofs/Sound/IronwoodRecovery/`: for the reduction chip of the IronwoodJoinSplit circuit, the bound of every range-checked word, the rows of every integer equality, and the contract of every call of `reduce`, `require_base_words`, and `base_words`. | `reduction_gen.py --check`, which also checks the modulus of each `reduce`, and that each integer equality multiplies and adds the limbs that the instruction lays out. |
| `scripts/proofgen/blake2b_gen.py` | `Blake2b/Regions.lean` of `Orchard/Proofs/IronwoodRecovery/`: for the BLAKE2b regions of the IronwoodJoinSplit circuit, the constant in each nibble of a tag, and the packing of each word. | `blake2b_gen.py --check`. The script exits with status 2, and writes nothing, if a region does not fix a cell that the proof says it fixes, does not copy a cell that the gate packs, or lacks a row of the packing gate. |
| `scripts/proofgen/binary_model.py` | Nothing: it parses `Orchard/Circuit/IronwoodRecovery/Binary.lean`, evaluates the binary circuit of the IronwoodJoinSplit circuit bit by bit, and prints statistics. The scripts that generate the proofs about the binary circuit import it. | Running it: it fails on a line of the transcription that it does not understand, on a slot or a derived form that is not stated exactly once, and on an evaluation that does not give the hashes that it computes itself. |
| `scripts/proofgen/binary_leaves_gen.py` | `Rel/Leaves.lean` and every module of `Rel/Leaves/` of `Orchard/Proofs/IronwoodRecovery/Binary/`, and `Leaves.lean` and every module of `Leaves/` of `Orchard/Proofs/Sound/IronwoodRecovery/Binary/`: for every template `add` and `add three` of the binary transcription, the relations `Rel` among the bits of its inputs that hold at each place where the circuit uses it, what the words that an addition constraint adds are, `of_parts` of a carry-save adder, and `sound`, that the sum is the sum of the inputs. | `binary_leaves_gen.py --check` |
| `scripts/proofgen/binary_hashes_gen.py`, after `binary_leaves_gen.py` | `Rel/Hashes.lean` and every module of `Rel/Hashes/` of `Orchard/Proofs/IronwoodRecovery/Binary/`, and `Hashes.lean` and every module of `Hashes/` of `Orchard/Proofs/Sound/IronwoodRecovery/Binary/`: for every template `mix`, `BLAKE2b round`, `BLAKE3 round`, `BLAKE2b compression`, `BLAKE3 chaining value`, and `BLAKE3 derive-key block` of the binary transcription, the relations `Rel`, that they give the `Rel` of each child, `of_parts`, and `sound`, that the outputs are the function of `Halo2.Gadgets.Blake2b.Words` or `Halo2.Gadgets.Blake3.Words` of the inputs. | `binary_hashes_gen.py --check` |
| `scripts/proofgen/binary_calls_gen.py`, after `binary_hashes_gen.py` | `Bound.lean`, `Rel.lean`, `Rel/Calls.lean`, and every module of `Rel/Calls/` of `Orchard/Proofs/IronwoodRecovery/Binary/`, and `Calls.lean` and every module of `Calls/` of `Orchard/Proofs/Sound/IronwoodRecovery/Binary/`: for every template `BLAKE2b-512`, `prf_expand_*`, `leaf`, `order the children`, `level`, `membership_old_*`, and `circuit` of the binary transcription, the relations `Rel`, that they give the `Rel` of each child, `of_parts` of a `BLAKE2b-512`, and `sound` for each but `leaf`, `order the children`, and `circuit`; and the rows that the cells of each `prf_expand_*` are. | `binary_calls_gen.py --check` |
| `scripts/proofgen/binary_complete_gen.py`, after `binary_calls_gen.py` | `Hashes.lean`, `Calls.lean`, and every module of `Hashes/` and `Calls/` of `Orchard/Proofs/Complete/IronwoodRecovery/Binary/`: for every template of the binary transcription other than `leaf` and `order the children`, `fill`, the bits of an honest prover, and what it gives each child; and, for each but `circuit`, `complete`, that a segment with those bits satisfies the constraints, and `out`, what its outputs are, where it has outputs. It reads the modules under `Rel/` and none of the soundness proofs. | `binary_complete_gen.py --check` |
| `scripts/proofgen/complete_curve_gen.py` | `WindowTables.lean`, `WindowCerts.lean`, and `CompleteCurveRegions.lean` of `Orchard/Proofs/IronwoodRecovery/`, `CompleteCurve/Regions.lean` and `CompleteCurve/SinsemillaRegions.lean` of `Orchard/Proofs/Sound/IronwoodRecovery/`, and `CompleteCurve/Regions.lean` of `Orchard/Proofs/Complete/IronwoodRecovery/`: for the complete-curve chip of the IronwoodJoinSplit circuit, the window table and its certificate, the regions by number, the contract, and the converse of every call of `multiply`, and the contract and the converse of every call of `sinsemilla_hash`, `blind`, and `sinsemilla_commit`. | `complete_curve_gen.py --check` |
| `scripts/proofgen/valuecommit_gen_tables.py <version>` | `Gadgets/MulFixed/ValueCommitV.lean` and `ValueCommitR.lean`. | `valuecommit_gen_tables.py <version> --check` |
| `scripts/proofgen/commit_ivk_gen_table.py <version>` | `Gadgets/MulFixed/CommitIvkR.lean`. | `commit_ivk_gen_table.py <version> --check` |
| `scripts/proofgen/notecommit_gen_table.py <version>` | `Gadgets/MulFixed/NoteCommitR.lean`. | `notecommit_gen_table.py <version> --check` |
| `scripts/proofgen/mulfixed_gen_table.py spend-auth spendAuthGTable '<doc name>' <file>` | `Gadgets/MulFixed/SpendAuthG.lean`, as `<file>`, from `FixedPostNu6_2`. | The same command with `--check` as its first argument, which also checks that the other two versions fix the same table; and `mulfixed_tbl.py`, for the numbers. |
| `scripts/proofgen/mulfixed_tbl.py` | Nothing: `mulfixed_gen_table.py` imports it for reading the table. | None. |
| `scripts/proofgen/mulfixed_base_field_gen_table.py <version> nullifierKTable '<doc name>' <file>` | `Gadgets/MulFixed/NullifierK.lean`, as `<file>`. | The same command with `--check` as its first argument. |
| `scripts/proofgen/generators_gen.py` | Every module of `Orchard/Proofs/Generators/`. | `generators_gen.py --check` |
| `scripts/proofgen/cert.py` | Nothing: `generators_gen.py` and `complete_curve_gen.py` import it for computing a certificate, and the first for reading a point from a Rust file. | None. |

The `<doc name>` of a table is the name in the title of its module, in single
quotes: ``'the spend authorization base `𝒢^Orchard`'`` and
``'the nullifier base `𝒦^Orchard`'``. `scripts/check.py` holds both command lines in
full.

## Proving something about a transcription

The README of the halo2 Lean library ("Transcribing a circuit" and "Proving
something about a transcription") describes what a transcription states, how to
read one, and how to write a proof from one. What is specific to this project:

- The circuit is `Action`: a proof takes `c : Action.Cells Fp` and
  `h : Action c instances`, and the declared values are the fields of
  `Action.witness c`, `Action.intermediate c`, and `Action.publicInputs instances`.
  They name the cells that `src/circuit.rs` declares.
- A soundness proof that every version needs goes in
  `Orchard/Proofs/Sound/FixedPostNu6_2/`, names the transcription relative to the
  namespace `Orchard.Circuit.FixedPostNu6_2`, and is replayed (see "Replayed
  modules"). A definition, an equality, or an equivalence that a completeness proof
  can also use goes in `Orchard/Proofs/FixedPostNu6_2/`, and is replayed the same
  way. A soundness proof about what one version alone has goes in
  `Orchard/Proofs/Sound/<version>.lean`.
- A completeness proof goes under `Orchard/Proofs/Complete/`. It imports the shared
  modules and nothing under `Orchard/Proofs/Sound/`. The honest cells of a gadget of
  Orchard and its `complete` go in `Orchard/Proofs/Complete/Gadgets/<Gadget>.lean` (see
  "How a gadget of Orchard is stated"). The regions of a transcription go in
  `Orchard/Proofs/Complete/FixedPostNu6_2/`, name the transcription relative to the
  namespace `Orchard.Circuit.FixedPostNu6_2`, and are replayed. A region is built
  with `Region.ofColumns` from cells that are variables, and a cell that the rest of
  the circuit reads is stated in the interface of its namespace, so that no proof
  compares two regions or evaluates a point.
- Every file under `Orchard/`, and `Orchard.lean`, is a module of Lean's module
  system, as the transcriptions and the halo2 library are. Begin a new file as
  "Modules" of the halo2 README shows: `module`, a `public import` of each module
  whose declarations the file states something with, an `import` of each module
  that only gives a tactic to its proofs (`Halo2.Proofs.Reading`,
  `Mathlib.Tactic.IntervalCases`), and `@[expose] public section` after the module
  documentation. The line that names the script of a replayed module, or of a
  generated module of a version, is a comment before `module`.

For example, `Orchard/Proofs/Sound/PostNu6_3.lean` proves each cross-address fact from
the gate of one row of the region and three equalities of the circuit:

```lean
  gdX :=
    cross_address_row h.«post-NU 6.3 cross-address checks».«Orchard circuit checks @ 0»
      h.«post-NU 6.3 cross-address checks / disableCrossAddress»
      h.«post-NU 6.3 cross-address checks / old g_d x»
      h.«post-NU 6.3 cross-address checks / new g_d x»
```

## Adding a circuit version

1. Add the version and its module name to `VERSIONS` in
   `examples/transcribe_action_circuit.rs`, and regenerate the transcriptions.
2. Add `Orchard/Proofs/<version>/View.lean`, copied from another version with the
   name changed. Add the version to the targets that `replay.py` accepts, to
   `CIRCUITS` of `scripts/check.py`, and to the versions that
   `mulfixed_gen_table.py` and `mulfixed_base_field_gen_table.py` compare, and add
   the directories `Orchard/Proofs/<version>/`, `Orchard/Proofs/Sound/<version>/`, and
   `Orchard/Proofs/Complete/<version>/` to `.gitattributes` as those of the other two
   are.
3. Write the shared modules, the soundness proofs, and the completeness proofs of
   the version: run `replay.py`, `merkle_gen.py`, `sinsemilla_gen.py`,
   `merkle_complete_gen.py`, `commit_ivk_region_gen.py`, and
   `notecommit_complete_gen.py` for the version. A proof fails where the new circuit
   differs from `FixedPostNu6_2` in something it reads.
4. Add `Orchard/Proofs/Sound/<version>.lean`. In the transcription's namespace,
   `action_circuit_connection` proves `facts` from the soundness proofs of the
   version, and `action_circuit_anchored` proves `anchored`. Copy
   `Orchard/Proofs/Sound/FixedPostNu6_2.lean` for a circuit with the same statement,
   or `Orchard/Proofs/Sound/PostNu6_3.lean` for one that extends it.
5. Add `Orchard/Proofs/Complete/<version>.lean`, with `cells`, `action`, `decodes`,
   and `complete`. Copy `Orchard/Proofs/Complete/FixedPostNu6_2.lean` for a circuit
   with the same regions and equalities, and add a field to `cells` and to `action`
   for each region and each equality that the new circuit adds, as
   `Orchard/Proofs/Complete/PostNu6_3.lean` does for the cross-address checks.
6. Add `Orchard/Proofs/<version>.lean`, with `Accepts`, the soundness theorem,
   `ActionComplete`, and `action_complete`. Copy `Orchard/Proofs/FixedPostNu6_2.lean`
   for a circuit with the same statement, or `Orchard/Proofs/PostNu6_3.lean` for one
   that extends it.
7. If the specification changes the statement, extend it in
   `Orchard/Spec/Action.lean` the way `ActionStatementNu6_3` extends
   `ActionStatement`.
8. Import `Orchard.Proofs.<version>` in `Orchard.lean`, with `public import`.
9. Add `Orchard/Proofs/<version>/Inhabitant.lean`, in which `accepts` proves that the
   version accepts the input of `Orchard/Proofs/Inhabitant.lean`, with
   `assert_axioms`. Copy `Orchard/Proofs/FixedPostNu6_2/Inhabitant.lean` for a circuit
   with the same statement, or `Orchard/Proofs/PostNu6_3/Inhabitant.lean` for one that
   extends it. If the statement changed, give the input any new primary input that
   the extended statement needs in `Orchard/Proofs/Inhabitant.lean`, as `pubNu6_3`
   does. Import the module in `Orchard.lean`, and mark it in `.gitattributes` as
   `View.lean` is.
10. In `Orchard/Proofs/InsecurePreNu6_2/Counterexample.lean`, import
    `Orchard.Proofs.<version>` and prove that the version rejects the input there, as
    `fixedPostNu6_2_rejects` does, and add the theorem to `assert_axioms`.
