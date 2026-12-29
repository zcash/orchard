//! The ZIP 2005 note hash, and the encodings of the fields of a note.
//!
//! The hash derives `psi` and `rcm` for each input and output from its `rseed` and
//! note fields. `NoteCommit` absorbs the same encoded fields.

use alloc::{format, vec::Vec};

use ff::PrimeField;
use group::{Curve, GroupEncoding};
use halo2_proofs::{
    circuit::{Layouter, Value},
    plonk::Error,
};

use crate::{
    constants::{OrchardCommitDomains, L_ORCHARD_BASE, L_VALUE},
    note::{RandomSeed, Rho, ZIP2005_ORCHARD_QR_RCM_DOMAIN_SEPARATOR},
    value::NoteValue,
    Note,
};

use halo2_gadgets::{
    blake2b::{Blake2bConfig, Blake2bHasher, NIBBLES},
    ecc::chip::{CompleteCurveConfig, EccPoint},
    utilities::reduction::{CanonicalWords, CheckedBit, CheckedWord, ReductionConfig},
};

use super::{
    commit_bases, declare_intermediate, declare_value, nibble_cells, pallas,
    prf_expand::{prf_expand, PSI_DOMAIN},
    representation, word_cells, Cell, Fp, Scalar, WordAdditionBudgets, FIELD_BYTES, FIELD_WORDS,
    WORD_BITS, WORD_BYTES,
};

// ZIP 2005 frames the preimage of `rcm` as `rseed`, a domain byte, and the encoding of
// the note: `g_d`, `pk_d`, the value, `rho` and `psi`. `RandomSeed::rcm_v3` hashes the
// same bytes.
const VALUE_BYTES: usize = L_VALUE / u8::BITS as usize;
const DOMAIN_OFFSET: usize = FIELD_BYTES;
const NOTE_OFFSET: usize = DOMAIN_OFFSET + 1;
const RHO_OFFSET: usize = NOTE_OFFSET + 2 * FIELD_BYTES + VALUE_BYTES;
const PSI_OFFSET: usize = RHO_OFFSET + FIELD_BYTES;
pub(super) const PREIMAGE_BYTES: usize = PSI_OFFSET + FIELD_BYTES;

// The circuit packs the encoding of the note into radix-2^64 words.
pub(super) const RHO_WORD: usize = (RHO_OFFSET - NOTE_OFFSET) / WORD_BYTES;
pub(super) const PSI_WORD: usize = (PSI_OFFSET - NOTE_OFFSET) / WORD_BYTES;
pub(super) const VALUE_WORD: usize = RHO_WORD - 1;
/// The bit length of the encoding of a point.
pub(super) const POINT_BITS: usize = FIELD_WORDS * WORD_BITS;

/// The note encoding, the canonical limbs of its `psi`, and the limbs of `rcm`.
pub(super) type NoteHashLimbs = (Vec<CheckedWord>, CanonicalWords<Fp>, CanonicalWords<Scalar>);

/// Derive `psi` and the quantum-recoverable `rcm`, the blinding scalar of the note
/// commitment, from the preimage of `rcm`.
///
/// Returns the encoding of the note as radix-2^64 words, in which `psi` is bound to
/// its derivation from `rseed` and `rho`, the canonical limbs of that `psi`, and the
/// limbs of `rcm`.
///
/// Declares `rseed`, the encoding of the note, and the two hashes, each under its name
/// followed by `_` and `note`, which says which note of the statement this is.
pub(super) fn note_hash_limbs(
    hash: &Blake2bConfig,
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    note: &str,
    preimage: &[Value<u8>; PREIMAGE_BYTES],
    budgets: &mut WordAdditionBudgets,
) -> Result<NoteHashLimbs, Error> {
    let (rseed, note_nibbles, note_words, [psi_domain, rcm_domain]) = layouter.assign_region(
        || "ZIP 2005 BLAKE2b",
        |mut region| {
            let mut hasher = Blake2bHasher::new(hash, &mut region)?;
            let rseed = hasher.assign_preimage(&preimage[..DOMAIN_OFFSET])?;
            let note = hasher.assign_preimage(&preimage[NOTE_OFFSET..])?;
            let note_words = note
                .as_chunks::<NIBBLES>()
                .0
                .iter()
                .map(|word| hasher.pack(word))
                .collect::<Result<Vec<_>, _>>()?;
            let domains = [PSI_DOMAIN, ZIP2005_ORCHARD_QR_RCM_DOMAIN_SEPARATOR]
                .map(|domain| hasher.constant_byte(domain));
            Ok((rseed, note, note_words, domains))
        },
    )?;
    let rho = &note_nibbles[RHO_WORD * NIBBLES..PSI_WORD * NIBBLES];
    let psi_digest = prf_expand(
        hash,
        &mut layouter,
        || format!("prf_expand_psi_{note}"),
        &rseed,
        &psi_domain,
        &[rho],
        budgets,
    )?;
    let digest = prf_expand(
        hash,
        &mut layouter,
        || format!("prf_expand_rcm_{note}"),
        &rseed,
        &rcm_domain,
        &[&note_nibbles],
        budgets,
    )?;
    declare_value(
        &mut layouter,
        format!("rseed_{note}"),
        representation::BYTES,
        nibble_cells(&rseed),
    )?;
    declare_intermediate(
        &mut layouter,
        format!("noterepr_{note}"),
        representation::NOTE_WORDS,
        word_cells(&note_words),
    )?;
    declare_intermediate(
        &mut layouter,
        format!("prf_expand_psi_{note}"),
        representation::HASH_WORDS,
        word_cells(&psi_digest),
    )?;
    declare_intermediate(
        &mut layouter,
        format!("prf_expand_rcm_{note}"),
        representation::HASH_WORDS,
        word_cells(&digest),
    )?;
    let derived_psi =
        reduction.reduce::<Fp>(layouter.namespace(|| "Pallas base reduction"), &psi_digest)?;
    layouter.assign_region(
        || "bind psi to the committed note",
        |mut region| {
            for (input, derived) in note_words[PSI_WORD..].iter().zip(derived_psi.iter()) {
                region.constrain_equal(input.cell(), derived.cell())?;
            }
            Ok(())
        },
    )?;
    let rcm =
        reduction.reduce::<Scalar>(layouter.namespace(|| "Pallas scalar reduction"), &digest)?;
    Ok((note_words, derived_psi, rcm))
}

/// The preimage of the `rcm` of a note, which [`RandomSeed::rcm_v3`] hashes.
///
/// [`RandomSeed::rcm_v3`]: crate::note::RandomSeed::rcm_v3
pub(super) fn qr_preimage(note: &Note) -> [u8; PREIMAGE_BYTES] {
    let address = note.recipient();
    qr_preimage_from_parts(
        note.rseed(),
        address.g_d().to_affine(),
        address.pk_d().inner().to_affine(),
        note.value(),
        note.rho(),
    )
}

/// Encode the preimage of the note blinder, including the derived `psi`.
pub(super) fn qr_preimage_from_parts(
    rseed: &RandomSeed,
    g_d: pallas::Affine,
    pk_d: pallas::Affine,
    value: NoteValue,
    rho: Rho,
) -> [u8; PREIMAGE_BYTES] {
    let mut bytes = Vec::with_capacity(PREIMAGE_BYTES);
    bytes.extend_from_slice(rseed.as_bytes());
    bytes.push(ZIP2005_ORCHARD_QR_RCM_DOMAIN_SEPARATOR);
    bytes.extend_from_slice(&g_d.to_bytes());
    bytes.extend_from_slice(&pk_d.to_bytes());
    bytes.extend_from_slice(&value.inner().to_le_bytes());
    bytes.extend_from_slice(&rho.to_bytes());
    bytes.extend_from_slice(&rseed.psi(&rho).to_repr());
    bytes.try_into().unwrap()
}

/// Commit to the hashed fields with the derived blinder and return the encoded bits.
pub(super) fn note_commit(
    curve: &CompleteCurveConfig,
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    words: &[CheckedWord],
    rcm: &[CheckedWord],
) -> Result<(EccPoint, Vec<CheckedBit>), Error> {
    let bits = reduction.limb_bits(layouter.namespace(|| "encoded V3 note"), words)?;
    let blinder = reduction.limb_bits(layouter.namespace(|| "derived blinder bits"), rcm)?;
    // The PRF absorbs the full canonical encodings of rho and psi. Sinsemilla
    // absorbs the low L_ORCHARD_BASE bits of each.
    let message = [
        &bits[..RHO_WORD * WORD_BITS + L_ORCHARD_BASE],
        &bits[PSI_WORD * WORD_BITS..PSI_WORD * WORD_BITS + L_ORCHARD_BASE],
    ]
    .concat();
    let (q, r) = commit_bases(OrchardCommitDomains::NoteCommit);
    let commitment = curve.sinsemilla_commit(
        layouter.namespace(|| "NoteCommit"),
        q,
        r,
        &message,
        &blinder,
    )?;
    Ok((commitment, bits))
}

/// The low `L_ORCHARD_BASE` bits of the canonical encoding of a base field element.
pub(super) fn base_bits(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    value: &Cell,
) -> Result<Vec<CheckedBit>, Error> {
    let words = reduction.base_words(layouter.namespace(|| "canonical base encoding"), value)?;
    let mut bits = reduction.limb_bits(layouter.namespace(|| "base bits"), &words)?;
    bits.truncate(L_ORCHARD_BASE);
    Ok(bits)
}

/// The bits of the compressed encoding of a point: its x-coordinate, then the parity
/// of its y-coordinate.
fn point_bits(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    point: &EccPoint,
) -> Result<Vec<CheckedBit>, Error> {
    let mut bits = base_bits(reduction, layouter.namespace(|| "x bits"), &point.x())?;
    let y = reduction.base_words(layouter.namespace(|| "canonical y"), &point.y())?;
    let y = reduction.limb_bits(layouter.namespace(|| "y parity"), &y[..1])?;
    bits.push(y[0].clone());
    Ok(bits)
}

/// Constrain bits to be the compressed encoding of a point.
pub(super) fn bind_point_encoding(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    point: &EccPoint,
    encoded: &[CheckedBit],
) -> Result<(), Error> {
    let expected = point_bits(reduction, layouter.namespace(|| "point bits"), point)?;
    assert_eq!(encoded.len(), POINT_BITS);
    layouter.assign_region(
        || "bind canonical compressed point",
        |mut region| {
            for (expected, input) in expected.iter().zip(encoded) {
                region.constrain_equal(expected.cell(), input.cell())?;
            }
            Ok(())
        },
    )
}

#[cfg(test)]
mod tests {
    use halo2_proofs::{
        circuit::SimpleFloorPlanner,
        dev::MockProver,
        plonk::{Circuit, Column, ConstraintSystem, Instance},
    };
    use proptest::prelude::*;

    use super::*;
    use crate::{
        builder::testing::arb_spendable_note, note::PRF_EXPAND_PERSONALIZATION, spec::to_scalar,
        NoteVersion,
    };
    use halo2_gadgets::utilities::reduction::le_words;

    /// The note hash on its own, with the limbs of `rcm` as its public inputs.
    struct QrRcmHash {
        preimage: [Value<u8>; PREIMAGE_BYTES],
    }

    impl Circuit<Fp> for QrRcmHash {
        type Config = (Blake2bConfig, ReductionConfig, Column<Instance>);
        type FloorPlanner = SimpleFloorPlanner;

        fn without_witnesses(&self) -> Self {
            Self {
                preimage: [Value::unknown(); PREIMAGE_BYTES],
            }
        }

        fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
            let instance = meta.instance_column();
            meta.enable_equality(instance);
            let constants = meta.fixed_column();
            meta.enable_constant(constants);
            (
                Blake2bConfig::configure(meta),
                ReductionConfig::configure(meta),
                instance,
            )
        }

        fn synthesize(
            &self,
            (hash, reduction, instance): Self::Config,
            mut layouter: impl Layouter<Fp>,
        ) -> Result<(), Error> {
            hash.load_table(&mut layouter)?;
            let (_, _, rcm) = note_hash_limbs(
                &hash,
                &reduction,
                layouter.namespace(|| "QR note hash"),
                "old_1",
                &self.preimage,
                &mut WordAdditionBudgets::new(),
            )?;
            for (index, word) in rcm.iter().enumerate() {
                layouter.constrain_instance(word.cell(), instance, index)?;
            }
            Ok(())
        }
    }

    const ROW_LOG: u32 = 16;
    const CASES: u32 = 1;
    const NOTE_AMOUNT: u64 = 9;

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(CASES))]

        #[test]
        fn matches_the_v3_note_implementation(
            (_, note, _, _) in
                arb_spendable_note(NoteValue::from_raw(NOTE_AMOUNT), NoteVersion::V3),
        ) {
            // `PRF^expand` of a whole preimage, reduced to a scalar.
            let rcm = |preimage: &[u8]| {
                let hash = blake2b_simd::Params::new()
                    .personal(PRF_EXPAND_PERSONALIZATION)
                    .hash(preimage);
                to_scalar(hash.as_array())
            };
            let limbs = |rcm: Scalar| vec![le_words(rcm.to_repr()).map(Fp::from).to_vec()];

            let bytes = qr_preimage(&note);
            prop_assert_eq!(rcm(&bytes), note.rcm().inner());
            let circuit = QrRcmHash { preimage: bytes.map(Value::known) };
            MockProver::run(ROW_LOG, &circuit, limbs(rcm(&bytes)))
                .unwrap()
                .assert_satisfied();

            // The new rcm corresponds to a changed preimage but the psi
            // field is inconsistent with the unchanged rseed and rho.
            let mut bytes = bytes;
            bytes[PSI_OFFSET] ^= 1;
            let inconsistent_psi = QrRcmHash { preimage: bytes.map(Value::known) };
            let changed = MockProver::run(ROW_LOG, &inconsistent_psi, limbs(rcm(&bytes))).unwrap();
            prop_assert!(changed.verify().is_err());
        }
    }
}
