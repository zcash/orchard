//! Hinoki parameters and the interface between the circuit and its proof.

use alloc::{string::String, vec, vec::Vec};

use halo2_proofs::plonk::bitz::{
    BinaryCircuit, BinaryCircuitBuilder, Fp64Key, Fp64Proof, InstanceShape, InstanceValue, Key,
    OpeningProfile, Proof,
};

use super::{
    tree::{RecoveryPath, ROOT_LIMB_BYTES},
    Fp, Instance, IronwoodJoinSplit, BALANCE_COLUMN, BALANCE_ROW, COMMITMENT_ROW, INSTANCE_COLUMNS,
    NOTES, NULLIFIER_ROW, PRIMARY_COLUMN, PRIMARY_LEN, ROOT_LIMBS, ROOT_ROW, ROW_LOG,
    SIGHASH_COLUMN, SIGHASH_WORDS, SIGHASH_WORD_BYTES,
};

mod binary;
mod layout;
mod preimages;

/// Preserve the domain of the original signed recovery transcript.
const TRANSCRIPT_DOMAIN: &[u8] = b"zcash/ironwood-bitz-signed-recovery/native-pallas/v1";
/// The net value leaving the pool uses the complete signed i64 range.
const BALANCE_BITS: u8 = i64::BITS as u8;

/// Budgets for three-operand word additions in BLAKE3 membership and
/// BLAKE2b PRFexpand. Reserve room for the compact Recovery proof masks
/// in the 2^22-bit commitment domain.
const RECOVERY_HASH_WORD_BUDGETS: [usize; 2] = [3_900, 1_400];

/// BEEP parameters for the pinned Recovery proof.
pub(super) const PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep:6-7",
    recursive_k: 3,
    query_grinding: 16,
    row_log: Some(17),
    final_log: 0,
};

/// The compiled Orchard recovery relation, including every delegated hash.
#[derive(Debug)]
pub(super) struct RecoveryKey {
    key: Key,
    recipe: binary::Recipe,
}

impl RecoveryKey {
    /// Discover the statically synthesized boundaries and compile the complete relation.
    pub(super) fn from_circuit<const BINARY_BLAKE2B: bool>(
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
    ) -> Result<Self, String> {
        Self::compile(circuit, PROFILE, false)
    }

    /// Compile the reduced Recovery relation with word-level hash additions.
    pub(super) fn from_circuit_with_reduced_witness<const BINARY_BLAKE2B: bool>(
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
        profile: OpeningProfile<'_>,
    ) -> Result<Self, String> {
        Self::compile(circuit, profile, true)
    }

    fn compile<const BINARY_BLAKE2B: bool>(
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
        profile: OpeningProfile<'_>,
        reduce_witness: bool,
    ) -> Result<Self, String> {
        let (binary, recipe) = compile_binary(circuit, reduce_witness)?;
        let compile_key = if reduce_witness {
            Key::from_circuit_with_linear_advice_elimination
        } else {
            Key::from_circuit_with_binary
        };
        let key = compile_key(
            ROW_LOG,
            circuit,
            TRANSCRIPT_DOMAIN,
            Some(instance_shape()),
            binary,
            profile,
        )?;
        Ok(Self { key, recipe })
    }

    /// Prove with the protocol-derived hash preimages and membership witnesses.
    pub(super) fn prove<const BINARY_BLAKE2B: bool>(
        &self,
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
        instance: &Instance,
    ) -> Result<Proof, String> {
        let instances = instance.to_halo2_instance();
        let paths = paths(circuit)?;
        self.prove_with_paths(circuit, &instance_refs(&instances), &paths)
    }

    /// Prove with prepared public columns and paths, expanding binary witnesses here.
    pub(super) fn prove_with_paths<const BINARY_BLAKE2B: bool>(
        &self,
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
        instances: &[&[Fp]],
        paths: &[RecoveryPath; NOTES],
    ) -> Result<Proof, String> {
        let inputs = witness_inputs(&self.recipe, circuit, paths)?;
        self.key
            .prove_circuit_with_binary(circuit, instances, &inputs)
    }

    pub(super) fn into_fp64(self) -> Result<Fp64RecoveryKey, String> {
        let key = Fp64Key::from_hinoki(self.key).map_err(String::from)?;
        Ok(Fp64RecoveryKey {
            key,
            recipe: self.recipe,
        })
    }

    /// Verify all public inputs, including the anchor encoded in the primary column.
    pub(super) fn verify(&self, instance: &Instance, proof: &Proof) -> bool {
        self.verify_instances(&instance.to_halo2_instance(), proof)
    }

    /// Check a wire statement as well, including malformed-column rejection tests.
    pub(super) fn verify_instances(&self, instances: &[Vec<Fp>], proof: &Proof) -> bool {
        self.key.verify(&instance_refs(instances), proof)
    }

    /// Check exact public-column lengths and protocol integer bounds before decoding.
    pub(super) fn accepts_instance(&self, instances: &[Vec<Fp>]) -> bool {
        self.key.accepts_instance(&instance_refs(instances))
    }

    /// Return the compiled relation digest used by the pinned circuit description.
    pub(super) fn circuit_digest(&self) -> [u8; 32] {
        self.key.circuit_digest()
    }

    /// The proof codec needs the same key that will verify the decoded proof.
    pub(super) fn key(&self) -> &Key {
        &self.key
    }
}

pub(super) struct Fp64RecoveryKey {
    pub(super) key: Fp64Key,
    recipe: binary::Recipe,
}

impl Fp64RecoveryKey {
    pub(super) fn compile_separated<const BINARY_BLAKE2B: bool>(
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
        profile: OpeningProfile<'_>,
    ) -> Result<Self, String> {
        let (binary, recipe) = compile_binary(circuit, true)?;
        let key = Fp64Key::from_circuit_with_separated_binary(
            ROW_LOG,
            circuit,
            TRANSCRIPT_DOMAIN,
            Some(instance_shape()),
            binary,
            profile,
        )?;
        Ok(Self { key, recipe })
    }

    pub(super) fn prove_with_paths<const BINARY_BLAKE2B: bool>(
        &self,
        circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
        instances: &[&[Fp]],
        paths: &[RecoveryPath; NOTES],
    ) -> Result<Fp64Proof, String> {
        let inputs = witness_inputs(&self.recipe, circuit, paths)?;
        self.key
            .prove_circuit_with_binary(circuit, instances, &inputs)
    }
}

fn compile_binary<const BINARY_BLAKE2B: bool>(
    circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
    reduce_witness: bool,
) -> Result<(BinaryCircuit, binary::Recipe), String> {
    let layout = layout::Layout::from_circuit(circuit)?;
    let builder = BinaryCircuitBuilder::new();
    let (builder, hash_word_budgets) = if reduce_witness {
        (builder.with_constant_folding(), RECOVERY_HASH_WORD_BUDGETS)
    } else {
        (builder, [0; 2])
    };
    Ok(binary::compile(
        builder,
        layout.leaves,
        layout.roots,
        &layout.hashes,
        hash_word_budgets,
    )?)
}

fn witness_inputs<const BINARY_BLAKE2B: bool>(
    recipe: &binary::Recipe,
    circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
    paths: &[RecoveryPath; NOTES],
) -> Result<Vec<bool>, String> {
    let preimages = if BINARY_BLAKE2B {
        preimages::capture(circuit)?
    } else {
        Vec::new()
    };
    recipe
        .witness_inputs(paths, &preimages)
        .map_err(String::from)
}

pub(super) fn paths<const BINARY_BLAKE2B: bool>(
    circuit: &IronwoodJoinSplit<BINARY_BLAKE2B>,
) -> Result<[RecoveryPath; NOTES], String> {
    circuit
        .inputs
        .iter()
        .map(|input| {
            input
                .path
                .clone()
                .ok_or_else(|| "missing recovery path witness".into())
        })
        .collect::<Result<Vec<_>, String>>()?
        .try_into()
        .map_err(|_| "expected one recovery path per input".into())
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
    use crate::circuit::recovery::testing::join_split_fixture;
    use ff::Field;
    use halo2_proofs::plonk::Circuit;

    #[test]
    fn rejects_a_key_that_omits_a_delegated_hash() {
        let (circuit, _) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let layout = layout::Layout::from_circuit(&circuit).unwrap();
        // Halo 2 requires a binding for every captured cell, so that no key leaves
        // a digest for the prover to choose.
        for omitted in [0, layout.hashes.len() - 1] {
            let mut hashes = layout.hashes.clone();
            hashes.remove(omitted);
            let (binary, _) = binary::compile(
                BinaryCircuitBuilder::new(),
                layout.leaves,
                layout.roots,
                &hashes,
                [0; 2],
            )
            .unwrap();
            let key = Key::from_circuit_with_binary(
                ROW_LOG,
                &circuit,
                TRANSCRIPT_DOMAIN,
                Some(instance_shape()),
                binary,
                PROFILE,
            );
            assert!(key.is_err(), "without hash {omitted}");
        }
        assert!(Key::from_circuit(ROW_LOG, &circuit, TRANSCRIPT_DOMAIN, PROFILE).is_err());
    }

    #[test]
    fn rejects_a_hash_input_that_differs_from_its_captured_preimage() {
        let (circuit, instance) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let key = RecoveryKey::from_circuit(&circuit).unwrap();
        let instances = instance.to_halo2_instance();
        let instances = instance_refs(&instances);
        let paths = paths(&circuit).unwrap();
        let preimages = preimages::capture(&circuit).unwrap();
        let accepts = |preimages: &[Vec<u8>]| {
            let inputs = key.recipe.witness_inputs(&paths, preimages).unwrap();
            key.key
                .prove_circuit_with_binary(&circuit, &instances, &inputs)
                .is_ok_and(|proof| key.key.verify(&instances, &proof))
        };
        assert!(accepts(&preimages));
        // Each delegated hash is of the bytes that the field circuit captured.
        for call in 0..preimages::CALLS {
            let mut changed = preimages.clone();
            let middle = changed[call].len() / 2;
            changed[call][middle] ^= 1;
            assert!(!accepts(&changed), "call {call}");
        }
    }

    #[test]
    fn layout_discovers_every_hash_without_witness_values() {
        let (circuit, _) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let known = layout::Layout::from_circuit(&circuit).unwrap();
        let unknown = layout::Layout::from_circuit(&circuit.without_witnesses()).unwrap();
        assert_eq!(known.leaves, unknown.leaves);
        assert_eq!(known.roots, unknown.roots);
        assert_eq!(known.hashes, unknown.hashes);
        assert_eq!(known.hashes.len(), preimages::CALLS);
        for (hash, length) in known.hashes.iter().zip(preimages::lengths()) {
            assert_eq!(hash.message_bytes(), length);
            assert_eq!(
                hash.personalization(),
                crate::note::PRF_EXPAND_PERSONALIZATION
            );
        }
    }

    #[test]
    fn signed_statement_has_exact_lengths_and_bounds() {
        let (_, instance) = join_split_fixture();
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
        for balance in [
            Fp::from(i64::MIN.unsigned_abs()),
            -Fp::from(i64::MIN.unsigned_abs()) - Fp::ONE,
        ] {
            let mut changed = canonical.clone();
            changed[BALANCE_COLUMN][BALANCE_ROW] = balance;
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
