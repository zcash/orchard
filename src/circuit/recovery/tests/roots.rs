//! Full-width anchor encoding and conditional membership equality checks.

use alloc::{format, vec, vec::Vec};

use ff::{Field, FromUniformBytes, PrimeField};
use halo2_proofs::{
    circuit::{Layouter, SimpleFloorPlanner, Value},
    dev::MockProver,
    plonk::{Circuit, ConstraintSystem, Error},
};
use proptest::prelude::*;

use crate::{note::testing::arb_note, value::NoteValue, NoteVersion};

use super::super::{
    assign_free_advice,
    tree::{
        Digest, LegacyLeaf, RecoveryAnchor, RecoveryPath, RecoveryTree, DEPTH, ROOT_LIMBS,
        ROOT_LIMB_BYTES,
    },
    Fp, RootConfig, WordAdditionBudgets, FIELD_BYTES,
};

/// Enough rows for the value witness, both root limbs, and the equality gate.
const ROOT_TEST_ROW_LOG: u32 = 4;
/// Keep these cheap gate checks broad without repeating the full recovery layout.
const ROOT_TEST_CASES: u32 = 32;

#[derive(Clone, Debug)]
struct RootFixture {
    value: u64,
    path: RecoveryPath,
}

impl Circuit<Fp> for RootFixture {
    type Config = RootConfig;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        self.clone()
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        let primary = meta.instance_column();
        meta.enable_equality(primary);
        let computed = meta.advice_column();
        meta.enable_equality(computed);
        let columns = core::array::from_fn(|_| meta.advice_column());
        for column in columns {
            meta.enable_equality(column);
        }
        RootConfig::configure(meta, primary, computed, columns)
    }

    fn synthesize(
        &self,
        config: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        let value = assign_free_advice(
            layouter.namespace(|| "note value"),
            config.value,
            Value::known(Fp::from(self.value)),
        )?;
        let mut field = |bytes: &[u8]| {
            let bytes = bytes.try_into().expect("one encoded Pasta field");
            assign_free_advice(
                layouter.namespace(|| "leaf field"),
                config.value,
                Value::known(Fp::from_repr(bytes).expect("a canonical leaf field")),
            )
        };
        let (cmx, rho) = self.path.leaf.split_at(FIELD_BYTES);
        let (cmx, rho) = (field(cmx)?, field(rho)?);
        config
            .bind(
                layouter.namespace(|| "recovery root"),
                "membership_old_1",
                [&cmx, &rho],
                Some(&self.path),
                &value,
                &mut WordAdditionBudgets::new(),
            )
            .map(|_| ())
    }
}

fn arb_root_fixture() -> impl Strategy<Value = RootFixture> {
    (
        any::<u64>(),
        // Wide reduction samples each field of the leaf from twice its encoding width.
        any::<[[u8; 2 * FIELD_BYTES]; 2]>(),
        prop::array::uniform::<_, DEPTH>(any::<Digest>()),
        any::<u32>(),
    )
        .prop_map(|(value, fields, siblings, position)| {
            let mut leaf = [0; 2 * FIELD_BYTES];
            for (encoded, field) in leaf.chunks_exact_mut(FIELD_BYTES).zip(&fields) {
                encoded.copy_from_slice(&Fp::from_uniform_bytes(field).to_repr());
            }
            RootFixture {
                value,
                path: RecoveryPath {
                    leaf,
                    siblings,
                    position,
                },
            }
        })
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(ROOT_TEST_CASES))]

    #[test]
    fn root_limbs_preserve_all_anchor_bits(root in any::<Digest>()) {
        let limbs = RecoveryAnchor { root }.limbs();
        let recovered: Vec<_> = limbs.into_iter()
            .flat_map(|limb| limb.to_repr()[..ROOT_LIMB_BYTES].to_vec())
            .collect();
        prop_assert_eq!(recovered, root);
        for limb in limbs {
            prop_assert!(limb.to_repr()[ROOT_LIMB_BYTES..].iter().all(|byte| *byte == 0));
        }
    }

    #[test]
    fn paths_require_the_leaf_at_the_requested_position(
        // Three leaves exercise both populated siblings and an empty sibling.
        notes in prop::array::uniform3(arb_note(NoteValue::ZERO, NoteVersion::V3)),
    ) {
        let leaves = notes.each_ref().map(LegacyLeaf::from);
        let tree = RecoveryTree::build(leaves).unwrap();
        for (position, leaf) in leaves.into_iter().enumerate() {
            let position = position as u32;
            let path = tree.path(position, leaf).unwrap();
            prop_assert_eq!(path.position, position);
            prop_assert_eq!(path.leaf, leaf.encoded());
            prop_assert_eq!(path.native_root(), tree.anchor().root);
            for other in leaves {
                if other != leaf {
                    prop_assert!(tree.path(position, other).is_none());
                }
            }
        }
        prop_assert!(tree.path(leaves.len() as u32, leaves[0]).is_none());
    }

    #[test]
    fn native_path_preserves_recovery_hash_conventions(circuit in arb_root_fixture()) {
        // Duplicate the documented wire contexts here, not the implementation's
        // constants: a changed context must invalidate this compatibility check.
        const LEAF_CONTEXT: &str = "Zcash Ironwood recovery leaf v1";
        const NODE_CONTEXT: &str = "Zcash Ironwood recovery interior node v1";
        let mut expected = blake3::derive_key(LEAF_CONTEXT, &circuit.path.leaf);
        for (level, sibling) in circuit.path.siblings.iter().enumerate() {
            let mut hasher = blake3::Hasher::new_derive_key(
                &format!("{NODE_CONTEXT}, level {level}"),
            );
            if circuit.path.position.rotate_right(level as u32) & 1 == 0 {
                hasher.update(&expected).update(sibling);
            } else {
                hasher.update(sibling).update(&expected);
            }
            expected = *hasher.finalize().as_bytes();
        }
        prop_assert_eq!(circuit.path.native_root(), expected);
    }

    #[test]
    fn root_limbs_are_conditional_on_nonzero_value(mut circuit in arb_root_fixture()) {
        let anchor = RecoveryAnchor { root: circuit.path.native_root() }.limbs();
        // Every nonzero value must bind each root limb, not just their sum.
        circuit.value = circuit.value.max(1);
        MockProver::run(ROOT_TEST_ROW_LOG, &circuit, vec![anchor.to_vec()])
            .unwrap().assert_satisfied();
        for limb in 0..ROOT_LIMBS {
            let mut changed = anchor;
            changed[limb] += Fp::ONE;
            prop_assert!(MockProver::run(ROOT_TEST_ROW_LOG, &circuit, vec![changed.to_vec()])
                .unwrap().verify().is_err());
            circuit.value = 0;
            MockProver::run(ROOT_TEST_ROW_LOG, &circuit, vec![changed.to_vec()])
                .unwrap().assert_satisfied();
            circuit.value = 1;
        }
    }
}
