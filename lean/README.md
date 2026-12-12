# Lean model of the Action circuits

This Lean project, `Orchard`, holds the Action statement of the Zcash protocol
specification and the circuits this crate proves and verifies.

| Path | What it is |
| --- | --- |
| `Orchard/Spec/Action.lean` | The Action statement, as the protocol specification gives it. |
| `Orchard/Circuit/<version>.lean` | The transcription of the circuit that `Circuit::synthesize` builds for one `OrchardCircuitVersion`. Generated. |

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

## Circuit versions

Each transcription is the whole circuit of one version, in the namespace
`Orchard.Circuit.<version>`, with the circuit named `Action`. The three have the
same tree of regions, namespaces, and components, with the same names, except that:

- `InsecurePreNu6_2` lacks the two equalities
  `«[ivk] g_d_old / variable-base scalar mul / x_p #1»` and `… / y_p #1` of the
  circuit; and
- `PostNu6_3` adds the region `«post-NU 6.3 cross-address checks»`, its equalities
  `«post-NU 6.3 cross-address checks / …»`, and the public input
  `disable_cross_address`.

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
halo2 version"): the transcriptions import the library's prelude, and the library's
proofs are about the chips of that revision. After changing it, run
`lake update Halo2` to rewrite `lake-manifest.json`.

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
`halo2_gadgets` versions it is built with.

### The halo2 version

The example needs the `halo2_proofs::dev::lean` module and the declaration methods
that `src/circuit.rs` calls, which are not in a published `halo2_proofs` or
`halo2_gadgets`. `[patch.crates-io]` in the crate's `Cargo.toml` therefore takes
`halo2_proofs`, `halo2_gadgets`, and `halo2_poseidon` from a revision of the halo2
repository.

To move to another revision, change `rev` in the three entries of the patch and in
the `Halo2` requirement of `lean/lakefile.toml` to the same value, then run:

```text
cargo update halo2_proofs halo2_gadgets halo2_poseidon
(cd lean && lake update Halo2)
```

and regenerate the transcriptions.
