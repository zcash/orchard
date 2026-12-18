//! Hinoki parameters and the interface between the circuit and its proof.

use alloc::{string::String, vec, vec::Vec};

use halo2_proofs::plonk::hinoki::{
    BinaryCircuitBuilder, HinokiKey, HinokiProof, InstanceShape, InstanceValue, OpeningProfile,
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
/// Pin everything that verification takes from the key: the transcript domain,
/// the compiled relation with the addresses and order of all binary bindings,
/// the witness grid, and the opening parameters.
const KEY_DIGEST: &[u8] =
    include_bytes!("../../circuit_data/circuit_description_ironwood_recovery");
/// The net value leaving the pool uses the complete signed i64 range.
const BALANCE_BITS: u8 = i64::BITS as u8;

/// Budgets for three-operand word additions in BLAKE3 membership and
/// BLAKE2b PRFexpand. Reserve room for the compact Recovery proof masks
/// in the 2^22-bit commitment domain.
const RECOVERY_HASH_WORD_BUDGETS: [usize; 2] = [3_900, 1_400];

/// BEEP parameters for every Recovery proof: compact masking for zero knowledge,
/// with Johnson slacks that sample 37 and 28 codeword rows.
pub(super) const PROFILE: OpeningProfile<'static> = OpeningProfile {
    ladder: "beep-mask-pallas-compact:6-8~14-10",
    recursive_k: 3,
    query_grinding: 18,
    row_log: Some(16),
    final_log: 0,
};

/// The compiled Orchard recovery relation, including every delegated hash.
///
/// The hash columns sit outside the arithmetic opening, and the masked fp64
/// bridge checks their bindings as bit equalities in the binary opening.
#[derive(Debug)]
pub(super) struct RecoveryKey {
    key: HinokiKey,
    recipe: binary::Recipe,
}

impl RecoveryKey {
    /// Only the layout with both membership and PRFexpand in the binary circuit
    /// has a pinned Recovery key.
    pub(super) fn from_circuit(circuit: &IronwoodJoinSplit<true>) -> Result<Self, String> {
        Self::from_layout(circuit, layout::Layout::from_circuit(circuit)?)
    }

    fn from_layout(
        circuit: &IronwoodJoinSplit<true>,
        layout: layout::Layout,
    ) -> Result<Self, String> {
        let key = Self::compile_layout(circuit, layout, PROFILE)?;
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
        Self::compile_layout(circuit, layout::Layout::from_circuit(circuit)?, profile)
    }

    fn compile_layout(
        circuit: &IronwoodJoinSplit<true>,
        layout: layout::Layout,
        profile: OpeningProfile<'_>,
    ) -> Result<Self, String> {
        let (binary, recipe) = binary::compile(
            BinaryCircuitBuilder::new().with_constant_folding(),
            layout.leaves,
            layout.roots,
            &layout.hashes,
            RECOVERY_HASH_WORD_BUDGETS,
        )?;
        let key = HinokiKey::from_circuit_with_separated_binary(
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
    ) -> Result<HinokiProof, String> {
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
    ) -> Result<HinokiProof, String> {
        if !self.check_instance(instances) {
            return Err("invalid Recovery public inputs".into());
        }
        let inputs = witness_inputs(&self.recipe, circuit, paths)?;
        self.key
            .prove_circuit_with_binary(circuit, instances, &inputs)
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

    /// Run the verifier on proof bytes and record what it did, or `None` if they do not decode.
    #[cfg(all(test, feature = "recovery-fingerprint"))]
    pub(super) fn capture_verifier(
        &self,
        instances: &[Vec<Fp>],
        proof: &[u8],
    ) -> Option<halo2_proofs::plonk::hinoki::fingerprint::VerifierCapture> {
        let proof = self.decode_proof(instances, proof)?;
        Some(self.key.capture_verifier(&instance_refs(instances), &proof))
    }

    /// The offset in proof bytes at which a stage of the verifier starts to read its own part
    /// of the proof, or `None` if they do not decode or the stage reads none of it.
    #[cfg(all(test, feature = "recovery-fingerprint"))]
    pub(super) fn stage_offset(
        &self,
        instances: &[Vec<Fp>],
        proof: &[u8],
        stage: halo2_proofs::plonk::hinoki::fingerprint::Stage,
    ) -> Option<usize> {
        self.decode_proof(instances, proof)?
            .stage_offset(&self.key, stage)
    }

    /// The key as a file that holds what its two digests hash.
    #[cfg(all(test, feature = "recovery-fingerprint"))]
    pub(super) fn export_key(&self) -> Vec<u8> {
        self.key.export_key()
    }

    /// Export one accepting run of the verifier as a Lean fixture.
    #[cfg(all(test, feature = "recovery-fingerprint"))]
    pub(super) fn dump_lean_fixture_honest(
        &self,
        lean_namespace: &str,
        instances: &[Vec<Fp>],
        proof: &[u8],
    ) -> String {
        let instances = instance_refs(instances);
        assert!(self.check_instance(&instances), "invalid public inputs");
        self.key.dump_hinoki_lean_fixture_honest(
            lean_namespace,
            super::fingerprint::CIRCUIT_ID,
            &instances,
            proof,
        )
    }

    /// Export one rejecting run of the verifier as a Lean fixture.
    #[cfg(all(test, feature = "recovery-fingerprint"))]
    pub(super) fn dump_lean_fixture_rejected(
        &self,
        lean_namespace: &str,
        instances: &[Vec<Fp>],
        proof: &[u8],
    ) -> String {
        let instances = instance_refs(instances);
        assert!(self.check_instance(&instances), "invalid public inputs");
        self.key.dump_hinoki_lean_fixture_rejected(
            lean_namespace,
            super::fingerprint::CIRCUIT_ID,
            &instances,
            proof,
        )
    }

    /// Export the run of the verifier on public inputs that the key does not take. The
    /// verifier rejects them before it reads the proof.
    #[cfg(all(test, feature = "recovery-fingerprint"))]
    pub(super) fn dump_lean_fixture_refused_instance(
        &self,
        lean_namespace: &str,
        instances: &[Vec<Fp>],
        proof: &[u8],
    ) -> String {
        let instances = instance_refs(instances);
        assert!(
            !self.key.accepts_instance(&instances),
            "public inputs that the key takes"
        );
        self.key.dump_hinoki_lean_fixture_rejected(
            lean_namespace,
            super::fingerprint::CIRCUIT_ID,
            &instances,
            proof,
        )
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
    use crate::{
        circuit::recovery::{
            testing::{fixture_with_output_rho, join_split_fixture, FIXTURE_INPUTS},
            InputNote,
        },
        value::{NoteValue, ValueSum},
    };
    use ff::{Field, PrimeField};
    use halo2_proofs::{
        plonk::{
            hinoki::{BinaryCircuit, CellAddress},
            keygen_vk, Circuit, Error,
        },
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
        let paths = paths(&circuit).unwrap();
        let inputs = witness_inputs(&key.recipe, &circuit, &paths).unwrap();
        let proof = key
            .key
            .prove_circuit_with_binary(&circuit, &columns, &inputs)
            .unwrap();
        assert!(key.key.verify(&columns, &proof));

        assert!(!key.accepts_instance(&instances));
        assert!(key.prove(&circuit, &instance).is_err());
        assert!(key.decode_proof(&instances, &proof.to_bytes()).is_none());
        assert!(!key.verify_instances(&instances, &proof));
        assert!(!key.verify(&instance, &proof));
    }

    #[test]
    fn rejects_repeated_membership_cells() {
        let circuit = join_split_fixture()
            .0
            .with_blake2b::<true>()
            .without_witnesses();
        let layout = layout::Layout::from_circuit(&circuit).unwrap();
        let rejects = |leaves, roots| {
            let result = binary::compile(
                BinaryCircuitBuilder::new().with_constant_folding(),
                leaves,
                roots,
                &layout.hashes,
                RECOVERY_HASH_WORD_BUDGETS,
            );
            assert_eq!(result.unwrap_err(), "repeated recovery leaf or root cell");
        };
        for (omitted, repeated) in [(0, 1), (1, 0)] {
            let mut leaves = layout.leaves;
            let mut roots = layout.roots;
            leaves[omitted] = leaves[repeated];
            roots[omitted] = roots[repeated];
            rejects(leaves, layout.roots);
            rejects(layout.leaves, roots);
            rejects(leaves, roots);
        }
        // A single repeated coordinate is enough to omit part of a leaf.
        let mut leaves = layout.leaves;
        leaves[0][0] = leaves[1][0];
        rejects(leaves, layout.roots);
    }

    #[test]
    fn rejects_crossed_membership_paths_even_with_distinct_cells() {
        let circuit = join_split_fixture()
            .0
            .with_blake2b::<true>()
            .without_witnesses();
        let mut layout = layout::Layout::from_circuit(&circuit).unwrap();
        layout.roots.swap(0, 1);
        assert_eq!(
            RecoveryKey::from_layout(&circuit, layout).unwrap_err(),
            "compiled Recovery key differs from the pinned digest"
        );
    }

    #[test]
    fn rejects_a_key_that_omits_a_membership_binding() {
        let circuit = join_split_fixture()
            .0
            .with_blake2b::<true>()
            .without_witnesses();
        let layout = layout::Layout::from_circuit(&circuit).unwrap();
        let leaves = layout.leaves.iter().flatten();
        let roots = layout.roots.iter().flatten();
        let cells: Vec<_> = leaves
            .map(|&cell| (cell, Fp::NUM_BITS as usize))
            .chain(roots.map(|&cell| (cell, ROOT_LIMB_BYTES * u8::BITS as usize)))
            .collect();
        // Halo 2 checks that each cell is bound, and the pinned digest fixes the
        // wires. Free bits can therefore stand in for the two paths here.
        let compile = |cells: &[(CellAddress, usize)]| {
            let mut binary = BinaryCircuitBuilder::new()
                .with_constant_folding()
                .with_word_additions(0, RECOVERY_HASH_WORD_BUDGETS[1]);
            for &(cell, bits) in cells {
                let wires: Vec<_> = (0..bits).map(|_| binary.input().unwrap()).collect();
                binary.bind(cell, &wires).unwrap();
            }
            for hash in &layout.hashes {
                hash.bind(&mut binary).unwrap();
            }
            HinokiKey::from_circuit_with_separated_binary(
                ROW_LOG,
                &circuit,
                TRANSCRIPT_DOMAIN,
                Some(instance_shape()),
                binary.build(),
                PROFILE,
            )
        };
        assert!(compile(&cells).is_ok());
        // Halo 2 requires a binding for every leaf and root cell, so that no key
        // leaves a leaf or a root for the prover to choose.
        for omitted in 0..cells.len() {
            let mut cells = cells.clone();
            cells.remove(omitted);
            assert!(compile(&cells).is_err(), "without cell {omitted}");
        }
        assert!(compile(&[]).is_err());
    }

    #[test]
    fn native_key_generation_rejects_the_circuit() {
        // The Pallas layout checks BLAKE2b in its gates, but membership remains
        // with the binary circuit, which the native backend does not have.
        let (circuit, _) = join_split_fixture();
        let params = Params::<vesta::Affine>::new(ROW_LOG);
        assert!(matches!(
            keygen_vk(&params, &circuit),
            Err(Error::BinaryBindingRequired)
        ));
    }

    #[test]
    fn rejects_a_key_that_omits_a_delegated_hash() {
        let (circuit, _) = join_split_fixture();
        let circuit = circuit.with_blake2b::<true>();
        let layout = layout::Layout::from_circuit(&circuit).unwrap();
        let compile = |hashes: &[_]| {
            let (binary, _) = binary::compile(
                BinaryCircuitBuilder::new().with_constant_folding(),
                layout.leaves,
                layout.roots,
                hashes,
                RECOVERY_HASH_WORD_BUDGETS,
            )
            .unwrap();
            HinokiKey::from_circuit_with_separated_binary(
                ROW_LOG,
                &circuit,
                TRANSCRIPT_DOMAIN,
                Some(instance_shape()),
                binary,
                PROFILE,
            )
        };
        assert!(compile(&layout.hashes).is_ok());
        // Halo 2 requires a binding for every captured cell, so that no key leaves
        // a digest for the prover to choose.
        for omitted in [0, layout.hashes.len() - 1] {
            let mut hashes = layout.hashes.clone();
            hashes.remove(omitted);
            assert!(compile(&hashes).is_err(), "without hash {omitted}");
        }
        assert!(HinokiKey::from_circuit_with_separated_binary(
            ROW_LOG,
            &circuit,
            TRANSCRIPT_DOMAIN,
            Some(instance_shape()),
            BinaryCircuit::default(),
            PROFILE,
        )
        .is_err());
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
