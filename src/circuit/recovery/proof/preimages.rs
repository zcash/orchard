//! Exact byte witnesses for the BLAKE2b calls delegated by the recovery circuit.
//!
//! The order is the synthesis order, not a sort of witness labels: `ask`, `nk`,
//! external `rivk`, internal `rivk`, followed by `psi` and `rcm` for each input
//! and its corresponding output. Key construction discovers the cells without
//! witnesses; this module only supplies the bytes for those already-fixed calls.

use alloc::vec::Vec;

use halo2_proofs::circuit::Value;

use crate::keys::{
    CommitIvkRandomness, NullifierDerivingKey, SpendAuthorizingKey, SpendValidatingKey,
};

use super::super::{
    note::{qr_preimage, qr_preimage_from_parts, PREIMAGE_BYTES},
    prf_expand::{ASK_DOMAIN, INTERNAL_RIVK_DOMAIN, LEGACY_RIVK_DOMAIN, NK_DOMAIN, PSI_DOMAIN},
    IronwoodJoinSplit, FIELD_BYTES, KEY_BYTES, NOTES,
};

/// The domain separator occupies one byte immediately after a PRF key.
const DOMAIN_BYTES: usize = 1;
/// `ask`, `nk`, external `rivk`, and internal `rivk` are shared by all notes.
const SHARED_KEY_CALLS: usize = 4;
/// Each input and output note derives `psi` and `rcm`.
const CALLS_PER_NOTE: usize = 2;
/// Every action has one input and one output note.
const NOTES_PER_ACTION: usize = 2;
/// Every call is present even when an input or output has zero value.
pub(super) const CALLS: usize = SHARED_KEY_CALLS + NOTES * NOTES_PER_ACTION * CALLS_PER_NOTE;
/// The size of the key-only PRF preimages.
const KEY_PREIMAGE_BYTES: usize = KEY_BYTES + DOMAIN_BYTES;
/// The internal-rivk PRF additionally absorbs canonical `ak` and `nk`.
const INTERNAL_PREIMAGE_BYTES: usize = KEY_PREIMAGE_BYTES + 2 * FIELD_BYTES;
/// `psi` absorbs the note's canonical `rho` after the key and domain byte.
const PSI_PREIMAGE_BYTES: usize = KEY_PREIMAGE_BYTES + FIELD_BYTES;

/// The exact call lengths, in synthesis order, independent of witness values.
pub(super) fn lengths() -> [usize; CALLS] {
    let mut lengths = [KEY_PREIMAGE_BYTES; CALLS];
    lengths[SHARED_KEY_CALLS - 1] = INTERNAL_PREIMAGE_BYTES;
    for note in lengths[SHARED_KEY_CALLS..].chunks_exact_mut(CALLS_PER_NOTE) {
        note[0] = PSI_PREIMAGE_BYTES;
        note[1] = PREIMAGE_BYTES;
    }
    lengths
}

/// Encode all native hash inputs in the same order as `IronwoodJoinSplit::synthesize`.
///
/// This deliberately does not inspect nondeterministic-advice labels, derive
/// bytes from reduced digest words, or run a second circuit synthesis. In
/// particular, output `rho` comes from the output witness, not from recomputing
/// the corresponding nullifier: the arithmetic relation must check their equality.
/// A missing witness is an error, never a reason to omit a call.
pub(super) fn capture<const BINARY_BLAKE2B: bool>(
    circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
) -> Result<Vec<Vec<u8>>, &'static str> {
    let sk = known(circuit.sk.as_ref())?;
    let mut preimages = Vec::with_capacity(CALLS);
    for domain in [ASK_DOMAIN, NK_DOMAIN, LEGACY_RIVK_DOMAIN] {
        preimages.push(prf(sk.to_bytes(), domain, &[]));
    }

    // `SpendAuthorizingKey` normalizes the sign of its validating point, but
    // not its x-coordinate. These are the same canonical bytes that
    // `internal_rivk_limbs` obtains from the reduced external rivk, ak and nk.
    let external_rivk = CommitIvkRandomness::from(sk).to_bytes();
    let ak = SpendValidatingKey::from(&SpendAuthorizingKey::from(sk)).to_bytes();
    let nk = NullifierDerivingKey::from(sk).to_bytes();
    preimages.push(prf(&external_rivk, INTERNAL_RIVK_DOMAIN, &[&ak, &nk]));

    for (input, output) in circuit.inputs.iter().zip(&circuit.outputs) {
        let input = known(input.note.as_ref())?;
        preimages.push(prf(
            input.rseed().as_bytes(),
            PSI_DOMAIN,
            &[&input.rho().to_bytes()],
        ));
        preimages.push(qr_preimage(input).to_vec());

        let rseed = known(output.rseed.as_ref())?;
        let rho = known(output.rho)?;
        preimages.push(prf(rseed.as_bytes(), PSI_DOMAIN, &[&rho.to_bytes()]));
        preimages.push(
            qr_preimage_from_parts(
                rseed,
                known(output.g_d)?,
                known(output.pk_d)?,
                known(output.value)?,
                rho,
            )
            .to_vec(),
        );
    }

    debug_assert_eq!(
        preimages.iter().map(Vec::len).collect::<Vec<_>>(),
        lengths()
    );
    Ok(preimages)
}

/// Read a proving witness without making a missing value affect the call schedule.
fn known<T>(value: Value<T>) -> Result<T, &'static str> {
    let mut known = None;
    value.map(|value| known = Some(value));
    known.ok_or("missing Orchard BLAKE2b preimage witness")
}

fn prf(key: &[u8; KEY_BYTES], domain: u8, inputs: &[&[u8]]) -> Vec<u8> {
    let mut preimage = key.to_vec();
    preimage.push(domain);
    for input in inputs {
        preimage.extend_from_slice(input);
    }
    preimage
}
