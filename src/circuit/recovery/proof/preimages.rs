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

#[cfg(test)]
mod tests {
    use group::Curve;
    use halo2_proofs::plonk::Circuit;
    use proptest::prelude::*;
    use zcash_spec::PrfExpand;

    use crate::{
        keys::{testing::arb_spending_key, Scope},
        note::{testing::arb_note, PRF_EXPAND_PERSONALIZATION},
        spec::{to_base, to_scalar},
        value::{testing::arb_note_value, NoteValue},
        Note, NoteVersion,
    };

    use super::super::super::{testing::join_split_fixture, InputNote, OutputNote};
    use super::*;

    /// Native-only encoding checks are cheap enough to exercise several witnesses.
    const CASES: u32 = 16;

    fn digest(preimage: &[u8]) -> [u8; blake2b_simd::OUTBYTES] {
        *blake2b_simd::Params::new()
            .personal(PRF_EXPAND_PERSONALIZATION)
            .hash(preimage)
            .as_array()
    }

    fn check_note(calls: &[Vec<u8>], note: &Note) {
        assert_eq!(calls.len(), CALLS_PER_NOTE);
        let psi = digest(&calls[0]);
        assert_eq!(
            psi,
            PrfExpand::PSI.with(note.rseed().as_bytes(), &note.rho().to_bytes())
        );
        assert_eq!(to_base(&psi), note.psi());
        assert_eq!(to_scalar(&digest(&calls[1])), note.rcm().inner());
    }

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(CASES))]

        #[test]
        fn captures_every_native_digest_in_synthesis_order(
            sk in arb_spending_key(),
            inputs in prop::array::uniform2(arb_note_value().prop_flat_map(|value| arb_note(value, NoteVersion::V3))),
            outputs in prop::array::uniform2(arb_note_value().prop_flat_map(|value| arb_note(value, NoteVersion::V3))),
        ) {
            // Ownership, membership and balance are irrelevant to extracting the
            // actual witnessed hash inputs. The arithmetic circuit checks them.
            let circuit: IronwoodJoinSplit<true> = IronwoodJoinSplit {
                sk: Value::known(sk),
                inputs: inputs.each_ref().map(|note| InputNote {
                    note: Value::known(*note),
                    g_d: Value::known(note.recipient().g_d().to_affine()),
                    path: None,
                    scope: Value::known(Scope::External),
                }),
                outputs: outputs.each_ref().map(|note| OutputNote {
                    g_d: Value::known(note.recipient().g_d().to_affine()),
                    pk_d: Value::known(note.recipient().pk_d().inner().to_affine()),
                    value: Value::known(note.value()),
                    rho: Value::known(note.rho()),
                    rseed: Value::known(*note.rseed()),
                }),
            };
            let calls = capture(&circuit).unwrap();
            prop_assert_eq!(calls.iter().map(Vec::len).collect::<Vec<_>>(), lengths());
            let sk = known(circuit.sk.as_ref()).unwrap();
            prop_assert_eq!(digest(&calls[0]), PrfExpand::ORCHARD_ASK.with(sk.to_bytes()));
            prop_assert_eq!(digest(&calls[1]), PrfExpand::ORCHARD_NK.with(sk.to_bytes()));
            prop_assert_eq!(digest(&calls[2]), PrfExpand::ORCHARD_RIVK.with(sk.to_bytes()));
            let external_rivk = CommitIvkRandomness::from(sk).to_bytes();
            let ak = SpendValidatingKey::from(&SpendAuthorizingKey::from(sk)).to_bytes();
            let nk = NullifierDerivingKey::from(sk).to_bytes();
            prop_assert_eq!(
                digest(&calls[SHARED_KEY_CALLS - 1]),
                PrfExpand::ORCHARD_RIVK_INTERNAL.with(&external_rivk, &ak, &nk)
            );
            let mut calls = calls[SHARED_KEY_CALLS..].chunks_exact(CALLS_PER_NOTE);
            for (input, output) in inputs.iter().zip(&outputs) {
                check_note(calls.next().unwrap(), input);
                check_note(calls.next().unwrap(), output);
            }
            prop_assert!(calls.next().is_none());

            // Zero-value notes still have precisely the same scheduled calls.
            let mut circuit = circuit;
            for output in &mut circuit.outputs {
                output.value = Value::known(NoteValue::ZERO);
            }
            prop_assert_eq!(capture(&circuit).unwrap().iter().map(Vec::len).collect::<Vec<_>>(), lengths());
            prop_assert!(capture(&circuit.without_witnesses()).is_err());
        }
    }

    #[test]
    fn rejects_each_missing_hash_input() {
        let (mut circuit, _) = join_split_fixture();
        let sk = circuit.sk;
        circuit.sk = Value::unknown();
        assert!(capture(&circuit).is_err());
        circuit.sk = sk;
        for index in 0..NOTES {
            let note = circuit.inputs[index].note;
            circuit.inputs[index].note = Value::unknown();
            assert!(capture(&circuit).is_err());
            circuit.inputs[index].note = note;

            let output = &mut circuit.outputs[index];
            let (g_d, pk_d, value, rho, rseed) = (
                output.g_d,
                output.pk_d,
                output.value,
                output.rho,
                output.rseed,
            );
            circuit.outputs[index].g_d = Value::unknown();
            assert!(capture(&circuit).is_err());
            circuit.outputs[index].g_d = g_d;
            circuit.outputs[index].pk_d = Value::unknown();
            assert!(capture(&circuit).is_err());
            circuit.outputs[index].pk_d = pk_d;
            circuit.outputs[index].value = Value::unknown();
            assert!(capture(&circuit).is_err());
            circuit.outputs[index].value = value;
            circuit.outputs[index].rho = Value::unknown();
            assert!(capture(&circuit).is_err());
            circuit.outputs[index].rho = rho;
            circuit.outputs[index].rseed = Value::unknown();
            assert!(capture(&circuit).is_err());
            circuit.outputs[index].rseed = rseed;
        }
        assert!(capture(&circuit).is_ok());
    }
}
