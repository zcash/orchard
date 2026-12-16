//! Derive the legacy key components that the join-split binds to `sk`.

use crate::constants::fixed_bases::spend_auth_g::generator as spend_auth_generator;

use halo2_gadgets::{
    blake2b::{Blake2bConfig, Blake2bHasher},
    ecc::chip::{CompleteCurveConfig, EccPoint},
    utilities::reduction::{CanonicalWords, CheckedWord, ReductionConfig},
};

use super::{
    declare_intermediate, declare_value, nibble_cells,
    prf_expand::{prf_expand, ASK_DOMAIN, INTERNAL_RIVK_DOMAIN, LEGACY_RIVK_DOMAIN, NK_DOMAIN},
    representation, word_cells, Fp, Scalar, WordAdditionBudgets, KEY_BYTES,
};
use halo2_proofs::{
    circuit::{Layouter, Value},
    plonk::Error,
};

/// Derive the nonidentity spend validating point.
pub(super) fn spend_validating_key(
    curve: &CompleteCurveConfig,
    reduction: &ReductionConfig,
    layouter: &mut impl Layouter<Fp>,
    ask: &[CheckedWord],
) -> Result<EccPoint, Error> {
    let ask = reduction.limb_bits(layouter.namespace(|| "ask bits"), ask)?;
    let ak = curve.multiply(layouter.namespace(|| "ak"), spend_auth_generator(), &ask)?;
    // ZIP 2005 requires a nonidentity point. On Pallas only the gadget's
    // encoding of the identity has y = 0.
    reduction.require_nonzero(layouter.namespace(|| "nonidentity ak"), &ak.y())?;
    Ok(ak)
}

/// Canonical radix-2^64 limbs. The scalar and base values use distinct moduli.
pub(super) struct LegacyKeyLimbs {
    pub(super) ask: CanonicalWords<Scalar>,
    pub(super) nk: CanonicalWords<Fp>,
    pub(super) external_rivk: CanonicalWords<Scalar>,
}

/// Derive `ask`, `nk` and the external `rivk` from the spending key, as canonical
/// limbs. `randomness_hash` is the lane that hashes the external `rivk`.
pub(super) fn legacy_key_limbs(
    hash: &Blake2bConfig,
    randomness_hash: &Blake2bConfig,
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    spending_key: Value<[u8; KEY_BYTES]>,
    budgets: &mut WordAdditionBudgets,
) -> Result<LegacyKeyLimbs, Error> {
    let (key, [ask_domain, nk_domain, rivk_domain]) = layouter.assign_region(
        || "ZIP 2005 ask and nk PRFs",
        |mut region| {
            let mut hasher = Blake2bHasher::new(hash, &mut region)?;
            let key = hasher.assign_preimage(&spending_key.transpose_array())?;
            let domains = [ASK_DOMAIN, NK_DOMAIN, LEGACY_RIVK_DOMAIN]
                .map(|domain| hasher.constant_byte(domain));
            Ok((key, domains))
        },
    )?;
    let ask_hash = prf_expand(
        hash,
        &mut layouter,
        || "prf_expand_ask",
        &key,
        &ask_domain,
        &[],
        budgets,
    )?;
    let nk_hash = prf_expand(
        hash,
        &mut layouter,
        || "prf_expand_nk",
        &key,
        &nk_domain,
        &[],
        budgets,
    )?;
    // Hash the same constrained spending-key nibbles in the second lane.
    let rivk_hash = prf_expand(
        randomness_hash,
        &mut layouter,
        || "prf_expand_rivk_ext",
        &key,
        &rivk_domain,
        &[],
        budgets,
    )?;

    declare_value(
        &mut layouter,
        "sk",
        representation::BYTES,
        nibble_cells(&key),
    )?;
    for (name, hash) in [
        ("prf_expand_ask", &ask_hash),
        ("prf_expand_nk", &nk_hash),
        ("prf_expand_rivk_ext", &rivk_hash),
    ] {
        declare_intermediate(
            &mut layouter,
            name,
            representation::HASH_WORDS,
            word_cells(hash),
        )?;
    }

    Ok(LegacyKeyLimbs {
        ask: reduction.reduce::<Scalar>(layouter.namespace(|| "ask mod Fq"), &ask_hash)?,
        nk: reduction.reduce::<Fp>(layouter.namespace(|| "nk mod Fp"), &nk_hash)?,
        external_rivk: reduction
            .reduce::<Scalar>(layouter.namespace(|| "legacy rivk mod Fq"), &rivk_hash)?,
    })
}

/// Derive the internal incoming-viewing-key randomness from rivk_ext.
pub(super) fn internal_rivk_limbs(
    hash: &Blake2bConfig,
    reduction: &ReductionConfig,
    mut layouter: impl Layouter<Fp>,
    external_rivk: &[CheckedWord],
    ak_words: &[CheckedWord],
    nk_words: &[CheckedWord],
    budgets: &mut WordAdditionBudgets,
) -> Result<CanonicalWords<Scalar>, Error> {
    let (key, domain, ak, nk) = layouter.assign_region(
        || "ZIP 32 internal rivk",
        |mut region| {
            let mut hasher = Blake2bHasher::new(hash, &mut region)?;
            let key = hasher.encode_words(external_rivk.iter())?;
            let ak = hasher.encode_words(ak_words.iter())?;
            let nk = hasher.encode_words(nk_words.iter())?;
            Ok((key, hasher.constant_byte(INTERNAL_RIVK_DOMAIN), ak, nk))
        },
    )?;
    let digest = prf_expand(
        hash,
        &mut layouter,
        || "prf_expand_rivk_int",
        &key,
        &domain,
        &[&ak, &nk],
        budgets,
    )?;
    declare_intermediate(
        &mut layouter,
        "prf_expand_rivk_int",
        representation::HASH_WORDS,
        word_cells(&digest),
    )?;
    reduction.reduce::<Scalar>(layouter.namespace(|| "internal rivk mod Fq"), &digest)
}

#[cfg(test)]
mod tests {
    use alloc::{vec, vec::Vec};

    use proptest::{
        strategy::{Strategy, ValueTree},
        test_runner::TestRunner,
    };

    use super::super::FIELD_WORDS;
    use super::*;
    use crate::{
        builder::testing::arb_spendable_note,
        keys::{FullViewingKey, Scope, SpendingKey},
        value::NoteValue,
        NoteVersion,
    };
    use ff::{Field, PrimeField};
    use halo2_gadgets::utilities::reduction::le_words;
    use halo2_proofs::{
        circuit::SimpleFloorPlanner,
        dev::MockProver,
        plonk::{Circuit, Column, ConstraintSystem, Instance},
    };

    struct LegacyKeys {
        spending_key: Value<[u8; KEY_BYTES]>,
        zero_ask: bool,
    }

    impl Circuit<Fp> for LegacyKeys {
        type Config = (
            Blake2bConfig,
            ReductionConfig,
            CompleteCurveConfig,
            Column<Instance>,
        );
        type FloorPlanner = SimpleFloorPlanner;

        fn without_witnesses(&self) -> Self {
            Self {
                spending_key: Value::unknown(),
                zero_ask: self.zero_ask,
            }
        }

        fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
            let instance = meta.instance_column();
            meta.enable_equality(instance);
            let constants = meta.fixed_column();
            meta.enable_constant(constants);
            let advices = core::array::from_fn(|_| meta.advice_column());
            for advice in advices {
                meta.enable_equality(advice);
            }
            (
                Blake2bConfig::configure(meta),
                ReductionConfig::configure(meta),
                CompleteCurveConfig::configure(meta, advices),
                instance,
            )
        }

        fn synthesize(
            &self,
            (hash, reduction, curve, instance): Self::Config,
            mut layouter: impl Layouter<Fp>,
        ) -> Result<(), Error> {
            hash.load_table(&mut layouter)?;
            let limbs = legacy_key_limbs(
                &hash,
                &hash,
                &reduction,
                layouter.namespace(|| "legacy key derivation"),
                self.spending_key,
                &mut WordAdditionBudgets::new(),
            )?;
            curve.load(&mut layouter)?;
            let zero;
            let ask: &[CheckedWord] = if self.zero_ask {
                zero = reduction.witness_words(
                    &mut layouter,
                    "zero ask limb",
                    Value::known([0; FIELD_WORDS]),
                )?;
                &zero
            } else {
                &limbs.ask
            };
            let ak_x = spend_validating_key(&curve, &reduction, &mut layouter, ask)?.x();
            for (row, cell) in core::iter::once(&ak_x)
                .chain(limbs.nk.iter().map(|word| &**word))
                .chain(limbs.external_rivk.iter().map(|word| &**word))
                .enumerate()
            {
                layouter.constrain_instance(cell.cell(), instance, row)?;
            }
            Ok(())
        }
    }

    // Three BLAKE2b compressions and their respective canonical reductions.
    const ROW_LOG: u32 = 16;

    fn legacy_key_fixture() -> (SpendingKey, Vec<Fp>) {
        let (sk, _, _, _) = arb_spendable_note(NoteValue::ZERO, NoteVersion::V3)
            .new_tree(&mut TestRunner::deterministic())
            .unwrap()
            .current();
        let fvk = FullViewingKey::from(&sk);
        let ak = Fp::from_repr(fvk.to_bytes()[..KEY_BYTES].try_into().unwrap()).unwrap();
        let mut expected = vec![ak];
        expected.extend(
            [
                fvk.nk().inner().to_repr(),
                fvk.rivk(Scope::External).inner().to_repr(),
            ]
            .into_iter()
            .flat_map(le_words)
            .map(Fp::from),
        );
        (sk, expected)
    }

    #[test]
    fn matches_legacy_orchard_key_prfs() {
        let (sk, expected) = legacy_key_fixture();
        let circuit = LegacyKeys {
            spending_key: Value::known(*sk.to_bytes()),
            zero_ask: false,
        };
        MockProver::run(ROW_LOG, &circuit, vec![expected])
            .unwrap()
            .assert_satisfied();
    }

    #[test]
    fn rejects_zero_ask() {
        let (sk, mut expected) = legacy_key_fixture();
        // Supply zero after the hash and use the identity's x-coordinate.
        // All other public inputs still match their derivations from sk.
        expected[0] = Fp::ZERO;
        let circuit = LegacyKeys {
            spending_key: Value::known(*sk.to_bytes()),
            zero_ask: true,
        };
        assert!(MockProver::run(ROW_LOG, &circuit, vec![expected])
            .unwrap()
            .verify()
            .is_err());
    }
}
