//! Hinoki parameters and the interface between the circuit and its proof.

use alloc::{string::String, vec, vec::Vec};

use halo2_proofs::plonk::hinoki::{
    HinokiKey, HinokiProof, InstanceShape, InstanceValue, OpeningProfile,
};

use super::{
    tree::ROOT_LIMB_BYTES, Fp, Instance, IronwoodJoinSplit, BALANCE_COLUMN, BALANCE_ROW,
    COMMITMENT_ROW, INSTANCE_COLUMNS, NOTES, NULLIFIER_ROW, PRIMARY_COLUMN, PRIMARY_LEN,
    ROOT_LIMBS, ROOT_ROW, SIGHASH_COLUMN, SIGHASH_WORDS, SIGHASH_WORD_BYTES,
};

/// Preserve the domain of the original signed recovery transcript.
const TRANSCRIPT_DOMAIN: &[u8] = b"zcash/ironwood-bitz-signed-recovery/native-pallas/v1";
/// Pin everything that verification takes from the key: the transcript domain,
/// the compiled relation with its binary circuit, the witness grid, and the
/// opening parameters.
const KEY_DIGEST: &[u8] =
    include_bytes!("../../circuit_data/circuit_description_ironwood_recovery");
/// The net value leaving the pool uses the complete signed i64 range.
const BALANCE_BITS: u8 = i64::BITS as u8;

/// BEEP parameters for every Recovery proof: compact masking for zero knowledge,
/// with Johnson slacks that sample 37 and 28 codeword rows.
pub(super) const PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep-mask-pallas-compact:6-8~14-10",
    recursive_k: 3,
    query_grinding: 18,
    row_log: Some(16),
    final_log: 0,
};

/// The compiled Orchard recovery relation, including the binary circuit of every
/// membership path and every hash.
///
/// The cells that the binary circuit reads and assigns sit outside the arithmetic
/// opening, and the masked fp64 bridge checks them as bit equalities in the binary
/// opening.
#[derive(Debug)]
pub(super) struct RecoveryKey {
    key: HinokiKey,
}

impl RecoveryKey {
    /// Only the layout with both membership and PRFexpand in the binary circuit
    /// has a pinned Recovery key.
    pub(super) fn from_circuit(circuit: &IronwoodJoinSplit<true>) -> Result<Self, String> {
        let key = Self::compile(circuit, PROFILE)?;
        if key.key_digest() != KEY_DIGEST {
            return Err("compiled Recovery key differs from the pinned digest".into());
        }
        Ok(key)
    }

    /// Only the fixture generator and the opening-profile test use an unpinned key.
    #[cfg(test)]
    pub(super) fn compile_for_test(
        circuit: &IronwoodJoinSplit<true>,
        profile: OpeningProfile<'_>,
    ) -> Result<Self, String> {
        Self::compile(circuit, profile)
    }

    fn compile(
        circuit: &IronwoodJoinSplit<true>,
        profile: OpeningProfile<'_>,
    ) -> Result<Self, String> {
        let key =
            HinokiKey::from_circuit(circuit, TRANSCRIPT_DOMAIN, Some(instance_shape()), profile)?;
        Ok(Self { key })
    }

    /// Prove with the witnesses of the circuit, which include both membership paths.
    pub(super) fn prove(
        &self,
        circuit: &IronwoodJoinSplit<true>,
        instance: &Instance,
    ) -> Result<HinokiProof, String> {
        let instances = instance.to_halo2_instance();
        self.prove_instances(circuit, &instance_refs(&instances))
    }

    /// Prove with prepared public columns.
    pub(super) fn prove_instances(
        &self,
        circuit: &IronwoodJoinSplit<true>,
        instances: &[&[Fp]],
    ) -> Result<HinokiProof, String> {
        if !self.check_instance(instances) {
            return Err("invalid Recovery public inputs".into());
        }
        self.key.prove_circuit(circuit, instances)
    }

    /// Verify all public inputs, including the anchor encoded in the primary column.
    pub(super) fn verify(&self, instance: &Instance, proof: &HinokiProof) -> bool {
        self.verify_instances(&instance.to_halo2_instance(), proof)
    }

    /// Check a wire statement as well, including malformed-column rejection tests.
    pub(super) fn verify_instances(&self, instances: &[Vec<Fp>], proof: &HinokiProof) -> bool {
        let instances = instance_refs(instances);
        self.check_instance(&instances) && self.key.verify(&instances, proof)
    }

    /// Check the wire shape, integer bounds and both public nullifiers.
    pub(super) fn accepts_instance(&self, instances: &[Vec<Fp>]) -> bool {
        self.check_instance(&instance_refs(instances))
    }

    // Membership alone allows the same note in both slots. Enforce distinct
    // nullifiers here, including for zero-valued inputs. A transaction validator
    // must also check other proofs and the spent nullifier set.
    fn check_instance(&self, instances: &[&[Fp]]) -> bool {
        let Some([first, second]) = instances
            .get(PRIMARY_COLUMN)
            .and_then(|column| column.get(NULLIFIER_ROW..COMMITMENT_ROW))
        else {
            return false;
        };
        first != second && self.key.accepts_instance(instances)
    }

    /// Validate the public columns before decoding with the compiled key.
    pub(super) fn decode_proof(&self, instances: &[Vec<Fp>], bytes: &[u8]) -> Option<HinokiProof> {
        if !self.accepts_instance(instances) {
            return None;
        }
        HinokiProof::from_bytes(&self.key, bytes)
    }

    /// Return the digest of the complete key, which the pinned circuit description stores.
    pub(super) fn key_digest(&self) -> [u8; 32] {
        self.key.key_digest()
    }

    pub(super) fn opening_columns(&self) -> (usize, usize) {
        self.key.opening_columns()
    }

    pub(super) fn packed_words(&self) -> usize {
        self.key.packed_words()
    }
}

fn instance_refs(instances: &[Vec<Fp>]) -> Vec<&[Fp]> {
    instances.iter().map(Vec::as_slice).collect()
}

/// Pin the signed statement shape independently of any particular witness.
fn instance_shape() -> InstanceShape {
    let mut columns = vec![Vec::new(); INSTANCE_COLUMNS];
    columns[PRIMARY_COLUMN] = vec![InstanceValue::Field; PRIMARY_LEN];
    for row in ROOT_ROW..ROOT_ROW + ROOT_LIMBS {
        columns[PRIMARY_COLUMN][row] =
            InstanceValue::Unsigned((ROOT_LIMB_BYTES * u8::BITS as usize) as u8);
    }
    debug_assert_eq!(NULLIFIER_ROW, ROOT_ROW + ROOT_LIMBS);
    debug_assert_eq!(COMMITMENT_ROW, NULLIFIER_ROW + NOTES);
    columns[SIGHASH_COLUMN] =
        vec![
            InstanceValue::Unsigned((SIGHASH_WORD_BYTES * u8::BITS as usize) as u8);
            SIGHASH_WORDS
        ];
    columns[BALANCE_COLUMN] = vec![InstanceValue::Signed(BALANCE_BITS); BALANCE_ROW + 1];
    InstanceShape::new(columns)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{
        circuit::recovery::{
            testing::{fixture_with_output_rho, join_split_fixture, FIXTURE_INPUTS},
            tests::ROW_LOG,
            InputNote,
        },
        value::{NoteValue, ValueSum},
    };
    use ff::Field;
    use halo2_proofs::{
        plonk::{keygen_vk, Circuit, Error},
        poly::commitment::Params,
    };
    use pasta_curves::vesta;

    #[test]
    fn rejects_a_valid_raw_proof_with_a_repeated_nullifier() {
        // Authenticate just one note. Spend it twice and derive both output
        // rhos from its nullifier so that the bare circuit balances.
        let amount = FIXTURE_INPUTS[0];
        let (mut circuit, mut instance) =
            fixture_with_output_rho([amount, 0], [amount; NOTES], ValueSum::zero(), [0; NOTES]);
        circuit.inputs[1] = InputNote {
            note: circuit.inputs[0].note,
            g_d: circuit.inputs[0].g_d,
            path: circuit.inputs[0].path.clone(),
            scope: circuit.inputs[0].scope,
        };
        instance.nullifiers[1] = instance.nullifiers[0];
        let circuit = circuit.with_blake2b::<true>();
        let key = RecoveryKey::from_circuit(&circuit.without_witnesses()).unwrap();
        let instances = instance.to_halo2_instance();
        let columns = instance_refs(&instances);
        let proof = key.key.prove_circuit(&circuit, &columns).unwrap();
        assert!(key.key.verify(&columns, &proof));

        assert!(!key.accepts_instance(&instances));
        assert!(key.prove(&circuit, &instance).is_err());
        assert!(key.decode_proof(&instances, &proof.to_bytes()).is_none());
        assert!(!key.verify_instances(&instances, &proof));
        assert!(!key.verify(&instance, &proof));
    }

    #[test]
    fn native_key_generation_rejects_the_circuit() {
        // The Pallas layout checks BLAKE2b in its gates, but membership remains
        // with the binary circuit, which the native backend does not have.
        let (circuit, _) = join_split_fixture();
        let params = Params::<vesta::Affine>::new(ROW_LOG);
        assert!(matches!(
            keygen_vk(&params, &circuit),
            Err(Error::BinaryCircuitUnsupported)
        ));
    }

    #[test]
    fn signed_statement_has_exact_lengths_and_bounds() {
        let (_, mut instance) = join_split_fixture();
        let canonical = instance.to_halo2_instance();
        let shape = instance_shape();
        assert!(shape.accepts(&instance_refs(&canonical)));
        for balance in [
            Fp::ZERO,
            Fp::from(i64::MAX as u64),
            -Fp::from(i64::MIN.unsigned_abs()),
        ] {
            let mut changed = canonical.clone();
            changed[BALANCE_COLUMN][BALANCE_ROW] = balance;
            assert!(shape.accepts(&instance_refs(&changed)));
        }
        // A difference of note values can exceed the signed range on either side.
        let limit = i64::MIN.unsigned_abs();
        let positive = NoteValue::from_raw(limit) - NoteValue::ZERO;
        let negative = NoteValue::ZERO - NoteValue::from_raw(limit + 1);
        for (balance, expected) in [
            (positive, Fp::from(limit)),
            (negative, -Fp::from(limit + 1)),
        ] {
            instance.value_balance = balance;
            let changed = instance.to_halo2_instance();
            assert_eq!(changed[BALANCE_COLUMN][BALANCE_ROW], expected);
            assert!(!shape.accepts(&instance_refs(&changed)));
        }
        for column in 0..INSTANCE_COLUMNS {
            let mut missing = canonical.clone();
            missing[column].pop();
            assert!(!shape.accepts(&instance_refs(&missing)));
            let mut extra = canonical.clone();
            extra[column].push(Fp::ZERO);
            assert!(!shape.accepts(&instance_refs(&extra)));
        }
        for (column, row, bytes) in (ROOT_ROW..NULLIFIER_ROW)
            .map(|row| (PRIMARY_COLUMN, row, ROOT_LIMB_BYTES))
            .chain((0..SIGHASH_WORDS).map(|row| (SIGHASH_COLUMN, row, SIGHASH_WORD_BYTES)))
        {
            let mut changed = canonical.clone();
            changed[column][row] = Fp::from(2).pow_vartime([bytes as u64 * u64::from(u8::BITS)]);
            assert!(!shape.accepts(&instance_refs(&changed)));
        }
    }
}
