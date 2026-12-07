//! Legacy note opening and new note commitments.

use alloc::vec::Vec;

use ff::PrimeField;
use group::Curve;
use halo2_gadgets::ecc::chip::FixedPoint as _;
use halo2_proofs::{circuit::Layouter, plonk::Error};

use crate::{
    constants::{
        fixed_bases::OrchardBaseFieldBases, OrchardCommitDomains, L_ORCHARD_BASE, L_VALUE,
    },
    keys::Scope,
};

use super::{
    blake2b::{self, HashConfig},
    curve::CurvePoint,
    reduction::ReductionConfig,
    tree::{DEPTH, LEGACY_LEAF_DOMAIN, LEGACY_NODE_DOMAIN},
    witness, Cell, Config, Fp, InputNote, OutputNote, FIELD_WORDS, ROOT_ROW, WORD_BITS, WORD_BYTES,
};

const RHO_WORD: usize = 2 * FIELD_WORDS + L_VALUE / WORD_BITS;
const PSI_WORD: usize = RHO_WORD + FIELD_WORDS;
const POINT_BITS: usize = FIELD_WORDS * WORD_BITS;

impl InputNote {
    pub(super) fn open(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        nk: &Cell,
        ivks: &[Cell; 2],
        hash: &HashConfig,
        blake3_tree: bool,
    ) -> Result<(Cell, Cell), Error> {
        let Config {
            reduction,
            curve,
            payment,
            ..
        } = config;
        let preimage = self
            .note
            .as_ref()
            .map(blake2b::qr_preimage)
            .transpose_array();
        let (words, rcm) = hash.note_hash_limbs(
            reduction,
            layouter.namespace(|| "ZIP 2005 note hash"),
            &preimage,
        )?;
        let rho_words = &words[RHO_WORD..PSI_WORD];
        reduction.require_base_words(layouter.namespace(|| "canonical rho"), rho_words)?;
        let bits = reduction.limb_bits(layouter.namespace(|| "encoded V3 note"), &words)?;
        let blinder = reduction.limb_bits(layouter.namespace(|| "derived blinder bits"), &rcm)?;
        // The PRF absorbs the full canonical encodings of rho and psi.
        // Sinsemilla absorbs only the low 255 bits of the same cells.
        let message = [
            &bits[..RHO_WORD * WORD_BITS + L_ORCHARD_BASE],
            &bits[PSI_WORD * WORD_BITS..PSI_WORD * WORD_BITS + L_ORCHARD_BASE],
        ]
        .concat();
        let commitment = curve.sinsemilla_commit(
            layouter.namespace(|| "legacy NoteCommit"),
            OrchardCommitDomains::NoteCommit,
            &message,
            &blinder,
        )?;

        let scope = payment.load(
            layouter.namespace(|| "input key scope"),
            self.scope
                .map(|scope| Fp::from(u64::from(scope == Scope::Internal))),
        )?;
        let ivk = reduction.choose_words(
            layouter.namespace(|| "select input ivk"),
            &scope,
            &ivks[..1],
            &ivks[1..],
        )?;
        let ivk_bits = base_bits(reduction, layouter.namespace(|| "ivk bits"), &ivk[0])?;
        let gd = self
            .note
            .as_ref()
            .map(|note| note.recipient().g_d().to_affine());
        let gd = curve.point(
            layouter.namespace(|| "diversified base"),
            witness::point("diversified base", gd),
        )?;
        reduction.require_nonzero(layouter.namespace(|| "nonidentity gd"), &gd.inner().y())?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind gd"),
            &gd,
            &bits[..POINT_BITS],
        )?;
        let pkd = curve.multiply_variable(layouter.namespace(|| "[ivk] gd"), &gd, &ivk_bits)?;
        bind_point_encoding(
            reduction,
            layouter.namespace(|| "bind pkd"),
            &pkd,
            &bits[POINT_BITS..2 * POINT_BITS],
        )?;

        let rho = reduction.base_from_words(layouter.namespace(|| "rho"), rho_words)?;
        let psi = reduction.base_from_words(layouter.namespace(|| "psi"), &words[PSI_WORD..])?;
        let prf = payment.hash(
            layouter.namespace(|| "Orchard nullifier PRF"),
            [nk.clone(), rho.clone()],
        )?;
        let scalar = reduction.add_base(layouter.namespace(|| "nullifier scalar"), &prf, &psi)?;
        let scalar_bits = base_bits(reduction, layouter.namespace(|| "nullifier bits"), &scalar)?;
        let mask = curve.multiply(
            layouter.namespace(|| "nullifier fixed base"),
            OrchardBaseFieldBases::NullifierK.generator(),
            &scalar_bits,
        )?;
        let nullifier = commitment
            .add(layouter.namespace(|| "Orchard nullifier"), &mask)?
            .inner()
            .x();

        let value = words[RHO_WORD - 1].clone();
        if blake3_tree {
            payment.capture_leaf(
                layouter.namespace(|| "BLAKE3 leaf binding"),
                [&commitment.inner().x(), &rho, &value],
            )?;
            return Ok((nullifier, value));
        }
        let domain = payment.domain(
            layouter.namespace(|| "legacy leaf domain"),
            LEGACY_LEAF_DOMAIN,
        )?;
        let mut root = payment.hash(
            layouter.namespace(|| "legacy leaf"),
            [domain, commitment.inner().x(), rho],
        )?;
        for level in 0..DEPTH {
            root = payment.merkle_parent(
                layouter.namespace(|| "legacy path"),
                LEGACY_NODE_DOMAIN + level as u64,
                root,
                self.path.as_ref().map(|path| path.siblings[level]),
                self.path
                    .as_ref()
                    .map(|path| (path.position >> level) & 1 == 1),
            )?;
        }
        payment.require_membership(
            layouter.namespace(|| "real input membership"),
            &value,
            &root,
            (hash.instance, ROOT_ROW),
        )?;
        Ok((nullifier, value))
    }
}

impl OutputNote {
    pub(super) fn commit(
        &self,
        config: &Config,
        mut layouter: impl Layouter<Fp>,
        rho: &Cell,
    ) -> Result<(Cell, Cell), Error> {
        let Config {
            reduction,
            curve,
            payment,
            ..
        } = config;
        let gd = curve.point(layouter.namespace(|| "output gd"), self.gd)?;
        reduction.require_nonzero(layouter.namespace(|| "nonidentity gd"), &gd.inner().y())?;
        let pkd = curve.point(layouter.namespace(|| "output pkd"), self.pkd)?;
        let value = payment.load(
            layouter.namespace(|| "output value"),
            self.value.map(|value| Fp::from(value.inner())),
        )?;
        let psi = payment.load(layouter.namespace(|| "output psi"), self.psi)?;

        let mut message = point_bits(reduction, layouter.namespace(|| "encode gd"), &gd)?;
        message.extend(point_bits(
            reduction,
            layouter.namespace(|| "encode pkd"),
            &pkd,
        )?);
        message.extend(reduction.limb_bits(
            layouter.namespace(|| "encode output value"),
            core::slice::from_ref(&value),
        )?);
        message.extend(base_bits(
            reduction,
            layouter.namespace(|| "encode output rho"),
            rho,
        )?);
        message.extend(base_bits(
            reduction,
            layouter.namespace(|| "encode output psi"),
            &psi,
        )?);

        // The model witnesses psi and rcm. Post-break deployment also
        // requires their V3 derivations to be bound to the output fields.
        let rcm = reduction.witness_words::<FIELD_WORDS>(
            &mut layouter,
            "output blinder limb",
            self.rcm.as_ref().map(|rcm| {
                let bytes = rcm.inner().to_repr();
                core::array::from_fn(|i| {
                    u64::from_le_bytes(
                        bytes[i * WORD_BYTES..(i + 1) * WORD_BYTES]
                            .try_into()
                            .unwrap(),
                    )
                })
            }),
        )?;
        let blinder = reduction.limb_bits(layouter.namespace(|| "output blinder bits"), &rcm)?;
        let cmx = curve
            .sinsemilla_commit(
                layouter.namespace(|| "output NoteCommit"),
                OrchardCommitDomains::NoteCommit,
                &message,
                &blinder,
            )?
            .inner()
            .x();
        Ok((cmx, value))
    }
}

fn base_bits(
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    value: &Cell,
) -> Result<Vec<Cell>, Error> {
    let words = reduction.base_words(layouter.namespace(|| "canonical base encoding"), value)?;
    let mut bits = reduction.limb_bits(layouter.namespace(|| "base bits"), &words)?;
    bits.truncate(L_ORCHARD_BASE);
    Ok(bits)
}

fn point_bits(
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

fn bind_point_encoding(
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
