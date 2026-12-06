//! The ZIP 2005 note hash, and the encodings of the fields of a note.
//!
//! An input enters as the preimage of its `rcm`. The hash derives `psi` and `rcm` from
//! the preimage, and returns the encoding of the note that `NoteCommit` then absorbs.

use alloc::vec::Vec;

use ff::PrimeField;
use group::GroupEncoding;
use halo2_proofs::{
    circuit::{Layouter, Value},
    plonk::Error,
};

use crate::{
    constants::{L_ORCHARD_BASE, L_VALUE},
    note::ZIP2005_ORCHARD_QR_RCM_DOMAIN_SEPARATOR,
    Note,
};

use super::{
    blake2b::{HashConfig, Hasher, NIBBLES, NIBBLES_PER_BYTE, PSI_DOMAIN},
    curve::CurvePoint,
    reduction::ReductionConfig,
    Cell, Fp, Scalar, FIELD_BYTES, FIELD_WORDS, WORD_BITS, WORD_BYTES,
};

// ZIP 2005 frames the preimage of `rcm` as `rseed`, a domain byte, and the encoding of
// the note: `g_d`, `pk_d`, the value, `rho` and `psi`. `RandomSeed::rcm_v3` hashes the
// same bytes.
const VALUE_BYTES: usize = L_VALUE / u8::BITS as usize;
const DOMAIN_OFFSET: usize = FIELD_BYTES;
const NOTE_OFFSET: usize = DOMAIN_OFFSET + 1;
const RHO_OFFSET: usize = NOTE_OFFSET + 2 * FIELD_BYTES + VALUE_BYTES;
const PSI_OFFSET: usize = RHO_OFFSET + FIELD_BYTES;
const PREIMAGE_BYTES: usize = PSI_OFFSET + FIELD_BYTES;

// The circuit packs the encoding of the note into radix-2^64 words.
pub(super) const RHO_WORD: usize = (RHO_OFFSET - NOTE_OFFSET) / WORD_BYTES;
pub(super) const PSI_WORD: usize = (PSI_OFFSET - NOTE_OFFSET) / WORD_BYTES;
/// The bit length of the encoding of a point.
pub(super) const POINT_BITS: usize = FIELD_WORDS * WORD_BITS;

impl HashConfig {
    /// Derive `psi` and the quantum-recoverable `rcm`, the blinding scalar of the
    /// note commitment, from the preimage of `rcm`.
    ///
    /// Returns the encoding of the note as radix-2^64 words, in which `psi` is bound
    /// to its derivation from `rseed` and `rho`, and the limbs of `rcm`.
    pub(super) fn note_hash_limbs(
        &self,
        reduction: &ReductionConfig,
        mut layouter: impl Layouter<Fp>,
        preimage: &[Value<u8>; PREIMAGE_BYTES],
    ) -> Result<(Vec<Cell>, Vec<Cell>), Error> {
        let (digest, psi_digest, note_words) = layouter.assign_region(
            || "ZIP 2005 BLAKE2b",
            |mut region| {
                let mut hasher = Hasher::new(self, &mut region)?;
                let note = [
                    &hasher.assign_preimage(&preimage[..DOMAIN_OFFSET])?[..],
                    &hasher.constant_byte(ZIP2005_ORCHARD_QR_RCM_DOMAIN_SEPARATOR)[..],
                    &hasher.assign_preimage(&preimage[NOTE_OFFSET..])?[..],
                ]
                .concat();
                let domain = DOMAIN_OFFSET * NIBBLES_PER_BYTE;
                let rho = RHO_OFFSET * NIBBLES_PER_BYTE;
                let psi = PSI_OFFSET * NIBBLES_PER_BYTE;
                let psi_preimage = [
                    &note[..domain],
                    &hasher.constant_byte(PSI_DOMAIN)[..],
                    &note[rho..psi],
                ]
                .concat();
                let psi_digest = hasher.hash(&psi_preimage)?;
                let note_words = note[NOTE_OFFSET * NIBBLES_PER_BYTE..]
                    .as_chunks::<NIBBLES>()
                    .0
                    .iter()
                    .map(|word| hasher.pack(word))
                    .collect::<Result<Vec<_>, _>>()?;
                let digest = hasher.hash(&note)?;
                Ok((digest, psi_digest, note_words))
            },
        )?;
        let derived_psi =
            reduction.reduce::<Fp>(layouter.namespace(|| "Pallas base reduction"), &psi_digest)?;
        layouter.assign_region(
            || "bind psi to the committed note",
            |mut region| {
                for (input, derived) in note_words[PSI_WORD..].iter().zip(&derived_psi) {
                    region.constrain_equal(input.cell(), derived.cell())?;
                }
                Ok(())
            },
        )?;
        let rcm = reduction
            .reduce::<Scalar>(layouter.namespace(|| "Pallas scalar reduction"), &digest)?;
        Ok((note_words, rcm))
    }
}

/// The preimage of the `rcm` of a note, which [`RandomSeed::rcm_v3`] hashes.
///
/// [`RandomSeed::rcm_v3`]: crate::note::RandomSeed::rcm_v3
pub(super) fn qr_preimage(note: &Note) -> [u8; PREIMAGE_BYTES] {
    let address = note.recipient();
    let mut bytes = Vec::with_capacity(PREIMAGE_BYTES);
    bytes.extend_from_slice(note.rseed().as_bytes());
    bytes.push(ZIP2005_ORCHARD_QR_RCM_DOMAIN_SEPARATOR);
    bytes.extend_from_slice(&address.g_d().to_bytes());
    bytes.extend_from_slice(&address.pk_d().to_bytes());
    bytes.extend_from_slice(&note.value().inner().to_le_bytes());
    bytes.extend_from_slice(&note.rho().to_bytes());
    bytes.extend_from_slice(&note.psi().to_repr());
    bytes.try_into().unwrap()
}

/// The low `L_ORCHARD_BASE` bits of the canonical encoding of a base field element.
pub(super) fn base_bits(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    value: &Cell,
) -> Result<Vec<Cell>, Error> {
    let words = reduction.base_words(layouter.namespace(|| "canonical base encoding"), value)?;
    let mut bits = reduction.limb_bits(layouter.namespace(|| "base bits"), &words)?;
    bits.truncate(L_ORCHARD_BASE);
    Ok(bits)
}

/// The bits of the compressed encoding of a point: its x-coordinate, then the parity
/// of its y-coordinate.
pub(super) fn point_bits(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    point: &CurvePoint,
) -> Result<Vec<Cell>, Error> {
    let mut bits = base_bits(
        reduction,
        layouter.namespace(|| "x bits"),
        &point.inner().x(),
    )?;
    let y = reduction.base_words(layouter.namespace(|| "canonical y"), &point.inner().y())?;
    let y = reduction.limb_bits(layouter.namespace(|| "y parity"), &y[..1])?;
    bits.push(y[0].clone());
    Ok(bits)
}

/// Constrain bits to be the compressed encoding of a point.
pub(super) fn bind_point_encoding(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    point: &CurvePoint,
    encoded: &[Cell],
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
        plonk::{Circuit, ConstraintSystem},
    };
    use proptest::prelude::*;

    use super::super::le_words;
    use super::*;
    use crate::{
        builder::testing::arb_spendable_note, note::PRF_EXPAND_PERSONALIZATION, spec::to_scalar,
        value::NoteValue, NoteVersion,
    };

    /// The note hash on its own, with the limbs of `rcm` as its public inputs.
    struct QrRcmHash {
        preimage: [Value<u8>; PREIMAGE_BYTES],
    }

    impl Circuit<Fp> for QrRcmHash {
        type Config = (HashConfig, ReductionConfig);
        type FloorPlanner = SimpleFloorPlanner;

        fn without_witnesses(&self) -> Self {
            Self {
                preimage: [Value::unknown(); PREIMAGE_BYTES],
            }
        }

        fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
            (
                HashConfig::configure(meta),
                ReductionConfig::configure(meta),
            )
        }

        fn synthesize(
            &self,
            (config, reduction): Self::Config,
            mut layouter: impl Layouter<Fp>,
        ) -> Result<(), Error> {
            config.load_table(&mut layouter)?;
            let (_, rcm) = config.note_hash_limbs(
                &reduction,
                layouter.namespace(|| "QR note hash"),
                &self.preimage,
            )?;
            for (index, word) in rcm.iter().enumerate() {
                layouter.constrain_instance(word.cell(), config.instance, index)?;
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
