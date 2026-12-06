//! Halo 2 circuit for the modeled [IronwoodJoinSplit].
//!
//! A shared spending key authorizes both inputs. Each input selects its
//! address scope and proves membership in the rehashed tree when it has value.
//! Each output uses its corresponding input nullifier as rho.
//!
//! [IronwoodJoinSplit]: https://zcash.github.io/pqzcash/statements/ironwood-joinsplit.html

use alloc::{vec, vec::Vec};

use crate::{
    keys::{Scope, SpendingKey},
    note::{commitment::NoteCommitTrapdoor, ExtractedNoteCommitment, Note, Nullifier},
    value::NoteValue,
};
use ff::{Field, PrimeField};
use halo2_proofs::{
    circuit::{AssignedCell, Layouter, SimpleFloorPlanner, Value},
    plonk::{Circuit, ConstraintSystem, Error},
};
use pasta_curves::pallas::{self, Base as Fp, Scalar};

use self::{
    blake2b::HashConfig,
    curve::CompleteCurve,
    payment::Config as PaymentConfig,
    reduction::ReductionConfig,
    tree::{RecoveryAnchor, RecoveryPath},
};

mod blake2b;
mod curve;
mod keys;
mod note;
mod payment;
mod reduction;
mod tests;
mod tree;
mod witness;

type Cell = AssignedCell<Fp, Fp>;

const FIELD_BYTES: usize = 32;
const WORD_BYTES: usize = size_of::<u64>();
const FIELD_WORDS: usize = FIELD_BYTES / WORD_BYTES;
const WORD_BITS: usize = u64::BITS as usize;

/// Number of inputs and outputs in an IronwoodJoinSplit.
const NOTES: usize = 2;
/// The byte length of an Orchard spending key.
const KEY_BYTES: usize = 32;
const ROOT_ROW: usize = 0;
const NULLIFIER_ROW: usize = ROOT_ROW + 1;
const COMMITMENT_ROW: usize = NULLIFIER_ROW + NOTES;
const PRIMARY_LEN: usize = COMMITMENT_ROW + NOTES;
/// Circuit domain size for the two-lane BLAKE2b layout.
const ROW_LOG: u32 = 16;

#[derive(Clone)]
struct Config {
    hashes: [HashConfig; NOTES],
    reduction: ReductionConfig,
    curve: CompleteCurve,
    payment: PaymentConfig,
}

impl Config {
    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self {
        let first_hash = HashConfig::configure(meta);
        let second_hash = first_hash.second_lane(meta);
        Self {
            hashes: [first_hash, second_hash],
            reduction: ReductionConfig::configure(meta),
            curve: CompleteCurve::configure(meta),
            payment: PaymentConfig::configure(meta),
        }
    }
}

struct InputNote {
    note: Value<Note>,
    path: Value<RecoveryPath>,
    scope: Value<Scope>,
}

struct OutputNote {
    gd: Value<pallas::Affine>,
    pkd: Value<pallas::Affine>,
    value: Value<NoteValue>,
    psi: Value<Fp>,
    rcm: Value<NoteCommitTrapdoor>,
}

/// Private witnesses for the recovery transfer.
struct IronwoodJoinSplit {
    sk: Value<SpendingKey>,
    inputs: [InputNote; NOTES],
    outputs: [OutputNote; NOTES],
}

impl Circuit<Fp> for IronwoodJoinSplit {
    type Config = Config;
    type FloorPlanner = SimpleFloorPlanner;

    fn without_witnesses(&self) -> Self {
        Self {
            sk: Value::unknown(),
            inputs: core::array::from_fn(|_| InputNote {
                note: Value::unknown(),
                path: Value::unknown(),
                scope: Value::unknown(),
            }),
            outputs: core::array::from_fn(|_| OutputNote {
                gd: Value::unknown(),
                pkd: Value::unknown(),
                value: Value::unknown(),
                psi: Value::unknown(),
                rcm: Value::unknown(),
            }),
        }
    }

    fn configure(meta: &mut ConstraintSystem<Fp>) -> Self::Config {
        Config::configure(meta)
    }

    fn synthesize(
        &self,
        config: Self::Config,
        mut layouter: impl Layouter<Fp>,
    ) -> Result<(), Error> {
        config.hashes[0].load_table(&mut layouter)?;
        config.curve.load(&mut layouter)?;
        let instance = config.hashes[0].instance;
        let sk = self.sk.as_ref().map(|sk| *sk.to_bytes());
        let (nk, ivks) = keys::derive_keys(&config, layouter.namespace(|| "shared keys"), sk)?;

        let mut inputs = Vec::with_capacity(NOTES);
        let mut outputs = Vec::with_capacity(NOTES);
        for (index, (input, output)) in self.inputs.iter().zip(&self.outputs).enumerate() {
            let (nullifier, value) = input.open(
                &config,
                layouter.namespace(|| format!("input {index}")),
                &nk,
                &ivks,
                &config.hashes[index],
            )?;
            layouter.constrain_instance(nullifier.cell(), instance, NULLIFIER_ROW + index)?;
            inputs.push(value);

            let (commitment, value) = output.commit(
                &config,
                layouter.namespace(|| format!("output {index}")),
                &nullifier,
            )?;
            layouter.constrain_instance(commitment.cell(), instance, COMMITMENT_ROW + index)?;
            outputs.push(value);
        }

        config.payment.balance.enforce(
            layouter.namespace(|| "value balance"),
            &inputs,
            &outputs,
        )?;
        config
            .payment
            .bind_digest(layouter.namespace(|| "transaction digest"))
    }
}

/// Public inputs for one IronwoodJoinSplit.
struct Instance {
    anchor: RecoveryAnchor,
    nullifiers: [Nullifier; NOTES],
    commitments: [ExtractedNoteCommitment; NOTES],
    sighash: [u8; FIELD_BYTES],
    value_in: NoteValue,
    value_out: NoteValue,
}

impl Instance {
    fn to_halo2_instance(&self) -> Vec<Vec<Fp>> {
        let mut primary = vec![Fp::ZERO; PRIMARY_LEN];
        primary[ROOT_ROW] = self.anchor.root;
        primary[NULLIFIER_ROW..COMMITMENT_ROW]
            .copy_from_slice(&self.nullifiers.map(|nf| nf.inner()));
        primary[COMMITMENT_ROW..].copy_from_slice(&self.commitments.map(|cmx| cmx.inner()));

        let digest = self
            .sighash
            .as_chunks::<{ size_of::<u128>() }>()
            .0
            .iter()
            .map(|word| Fp::from_u128(u128::from_le_bytes(*word)))
            .collect();

        vec![
            primary,
            digest,
            vec![
                Fp::from(self.value_in.inner()),
                Fp::from(self.value_out.inner()),
            ],
        ]
    }
}
