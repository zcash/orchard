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
    /// Compile the layout with both membership and PRFexpand in the binary circuit.
    pub(super) fn from_circuit(circuit: &IronwoodJoinSplit<true>) -> Result<Self, String> {
        Self::compile(circuit, PROFILE)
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
        self.key.prove_circuit(circuit, instances)
    }

    /// Verify all public inputs, including the anchor encoded in the primary column.
    pub(super) fn verify(&self, instance: &Instance, proof: &HinokiProof) -> bool {
        self.verify_instances(&instance.to_halo2_instance(), proof)
    }

    /// Check a wire statement as well, including malformed-column rejection tests.
    pub(super) fn verify_instances(&self, instances: &[Vec<Fp>], proof: &HinokiProof) -> bool {
        self.key.verify(&instance_refs(instances), proof)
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
    use crate::{circuit::recovery::testing::join_split_fixture, value::NoteValue};
    use ff::Field;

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
