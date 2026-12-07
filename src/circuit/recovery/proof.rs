//! FRI parameters shared by the pinned recovery proof and its benchmark.

use halo2_proofs::{
    dev::MockProver,
    plonk::fri::{FriParameters, LookupArgument, ReferenceKey},
};

use super::{Fp, ROW_LOG};

/// The pinned proof's FRI codeword log exceeds the circuit row log by six.
const BLOWUP_LOG: u32 = 6;
/// The number of opening queries in the pinned proof's security profile.
const QUERIES: usize = 37;
/// Query grinding bits in the pinned proof's security profile.
const GRINDING_BITS: u32 = 20;
/// The pinned proof folds its FRI codeword three times.
const FOLDS: u32 = 3;
/// Extra polynomial degree capacity reserved by the pinned circuit key.
const DEGREE_HEADROOM: u32 = 512;
/// Length of the column masks used by the pinned reference key.
const COLUMN_MASK_LEN: usize = 256;
/// Length of the quotient masks used by the pinned reference key.
const QUOTIENT_MASK_LEN: usize = 128;

/// Build the exact reference key used by the pinned fixture and benchmark.
pub(super) fn reference_key_from_fixture(fixture: &MockProver<Fp>) -> Option<ReferenceKey> {
    let params = FriParameters::from_bounds(
        (1 << ROW_LOG) + DEGREE_HEADROOM,
        ROW_LOG + BLOWUP_LOG,
        QUERIES,
    )?
    .with_query_grinding(GRINDING_BITS)?
    .with_folds(FOLDS)?;
    ReferenceKey::from_fixture(
        fixture,
        params,
        COLUMN_MASK_LEN,
        QUOTIENT_MASK_LEN,
        LookupArgument::LogDerivative,
    )
}
