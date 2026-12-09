# Orchard - Agent Guidelines

Conventions for working in this crate. They mirror the shared conventions in the
`librustzcash` repository's `AGENTS.md`; when a convention changes in one repo,
keep the other aligned. Orchard is `#![no_std]` (the `std` feature is optional)
and is a payment-protocol crate, so some librustzcash conventions about database
/ storage layout do not apply, but the ones below do.

## Code Conventions

- **Never use magic numbers.** Do not inline a bare numeric (or string) literal
  whose meaning is not obvious from context. Give it a `const` with a
  doc-commented rationale, and reuse the protocol's own named constants rather
  than re-deriving their values. This applies to production code, tests, and
  fixtures alike.

- **Public APIs use semantic types, never bare primitives.** A `pub` function,
  trait method, field accessor, or constructor must not represent a domain
  quantity as a bare integer, byte array, or scalar: note values are
  `NoteValue`, value sums are `ValueSum`, tree roots are `Anchor`, commitments
  are `ValueCommitment` / `ExtractedNoteCommitment`, and so on. Reuse the crate's
  existing newtypes, or introduce one when none exists. Bare primitives are
  acceptable only for genuinely unitless quantities (counts, indices) and in
  module-internal arithmetic, converting at the public boundary.

- **Keep domain types whole, and convert only at the wire edge.** A newtype
  hides its inner primitive (private field plus a constructor and accessor), so
  no caller can pass a raw scalar where a value or an anchor is meant.
  Collections and options carry the newtype too (`Vec<NoteValue>`, never
  `Vec<u64>`). Down-convert to a bare primitive in exactly one place, the
  serialization / wire boundary, and convert straight back on read.

- **Canonical binary serialization lives with the type.** A type's on-wire byte
  format is a property of the type, not of any one consumer: define it next to
  the definition (`read<R: Read>(r) -> io::Result<Self>` and
  `write<W: Write>(&self, w) -> io::Result<()>`) over `corez::io::{Read, Write}`,
  so it stays `no_std`. Do NOT hand-roll a bespoke byte codec for an orchard type
  inside a downstream crate, and do NOT use `serde` for the canonical consensus
  binary format (reserve `serde` for JSON / structured metadata such as PCZT
  proprietary fields and test vectors).

- **A `proptest` strategy lives with the type it generates.** An `arb_*` strategy
  belongs in that type's module, in a `pub mod testing` gated
  `#[cfg(any(test, feature = "test-dependencies"))]` (e.g. `arb_note` in `note`,
  `arb_spending_key` in `keys`, `arb_action` in `action`, `arb_spendable_note` in
  `builder`), NOT redefined in each consumer's test module. Before writing an
  `arb_*`, search this repo (and the wider ecosystem, e.g.
  `zcash_protocol::value::testing::arb_zatoshis`) for an existing one and reuse
  it; compose canonical leaf strategies into strategies for larger types rather
  than re-deriving the leaves. Tests receive the generated values as inputs (the
  strategy is the fixture) and focus on assertions. Downstream crates reuse these
  strategies through the `test-dependencies` feature.

- **Keep the signing path small: hardware signers link this crate.** Devices
  with little flash and RAM build orchard `no_std` to sign PCZTs (Keystone's
  firmware depends on it with `default-features = false`). Any large constant
  data, such as a precomputed table of curve points, must follow these rules:
  - Store it as a `static` or `const` built at compile time, never built at
    runtime or on the heap, so it costs read-only flash and no RAM.
  - Reference it only from the code path that needs it. The linker drops a
    `static` nothing references, so data reachable only from verification
    (`Bundle::binding_validating_key`, `BatchValidator`) never reaches a
    signer. Do not call it from the signer path (`keys`, `pczt::Signer`, the
    redactor, note encryption) without measuring the cost, and put it behind
    a cargo feature if a signer would pay for it.
  - State its size in the changelog entry and the PR description, and measure
    it: build a release binary that calls the new API and one that does not,
    compare their sizes, and check with `nm` that the data is absent when the
    API is unused.
  - CI enforces this with `.github/signer-probe/check.sh`, which builds a
    `no_std` signer for `thumbv7em-none-eabihf` and fails on verification-only
    symbols, on new large data objects, and on exceeding a flash budget. If a
    change must grow the signer, update the budget or allowlist there and
    justify it in the PR description.

## Testing

- Property tests use `proptest`. Expose reusable strategies through the
  `test-dependencies` feature in `pub mod testing` modules (see the strategy
  convention above), so other crates in the ecosystem reuse them instead of
  re-deriving fixtures. A `#[test]` that hand-builds the values it exercises is a
  smell: extract the value-building into an `arb_*` and drive the test with it.

- **Run `cargo mutants` whenever you are asked to review a change or to check
  its tests.** Passing tests only show the code agrees with them; mutation
  testing shows whether they would notice the code being wrong. Scope it to the
  functions the change touches, and the tests that exercise them:

  ```sh
  cargo mutants -f src/value.rs --re 'derive_public' -- --lib value::
  ```

  Report the outcome counts (caught, missed, unviable, timeout) in the review.
  Read each kind as follows:
  - **Missed**: either add a test that kills it, or show it is an
    *equivalent* mutant and say why in the review. For example, changing
    `digit > HALF_RADIX` to `>=` in `derive_public` only picks the other
    signed-digit encoding of the same point, so no test can catch it.
  - **Unviable**: the mutant did not compile, so it says nothing about the
    tests. If every mutant of a function is unviable, the function is untested
    by this method: say so rather than counting it as covered.
  - **Timeout**: treat it as caught only if the mutant loops forever; otherwise
    raise the timeout and rerun.

## Pull Requests

- **A reviewer who commits on top of a PR they approve must publish a recap
  before merging it, showing the diff is purely cosmetic.** Without one, the
  author has to re-review their own PR to learn what changed under their name.
  Post the recap as a PR comment, after pushing and before merging, and:
  - Name the author's last commit and diff the PR head against it
    (`git diff <author-last-commit> HEAD`). Also link the same diff as a GitHub
    `compare` view
    (`https://github.com/zcash/orchard/compare/<author-last-commit>..<head>`),
    so the author can read it in the browser without checking out the branch.
  - State which production lines changed, if any, and why their behavior is
    unchanged: for example, a literal replaced by a named constant of the same
    value. Show that additions outside production code are confined to tests,
    examples, CI and docs (`git diff -U0` hunks inside `mod tests`, not in the
    code under review).
  - Show that generated or data files are byte-identical, or explain exactly
    what changed in them.
  - List each added commit by hash with a one-line reason.
  - Separate follow-ups that do not block the merge, with links to where each
    is tracked.

  If the diff is not purely cosmetic, because some behavior changed, do not
  merge: ask the author to review it first.
