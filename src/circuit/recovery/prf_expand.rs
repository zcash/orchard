//! `PRF^expand` over the BLAKE2b chip.
//!
//! `PRF^expand_key(t) = BLAKE2b-512("Zcash_ExpandSeed", key || t)`, as defined in
//! [Zcash Protocol Spec § 5.4.2: Pseudo Random Functions][concreteprfs]. This module
//! holds the Zcash side of the derivations that the circuit constrains: the
//! personalization and the domain separators. `halo2_gadgets::blake2b` holds the hash.
//!
//! [concreteprfs]: https://zips.z.cash/protocol/protocol.pdf#concreteprfs

use alloc::string::String;

use halo2_gadgets::{
    blake2b::{
        binary::three_operand_additions, Blake2bConfig, CheckedNibble, DIGEST_WORDS,
        NIBBLES_PER_BYTE,
    },
    utilities::reduction::CheckedWord,
};
use halo2_proofs::{circuit::Layouter, plonk::Error};

use super::{Fp, WordAdditionBudgets, KEY_BYTES};
use crate::note::PRF_EXPAND_PERSONALIZATION;

// The domain separators of the `PRF^expand` calls that the circuit constrains.
//
// `zcash_spec::PrfExpand` keeps its domain separators private, so that every domain is
// defined in one place. The circuit lays out the preimages itself and needs the bytes,
// so it restates the ones it uses here and nowhere else. The tests check each of them
// against the crate's own derivations, which go through `PrfExpand`.

/// The domain of `PrfExpand::ORCHARD_ASK`.
pub(super) const ASK_DOMAIN: u8 = 0x06;
/// The domain of `PrfExpand::ORCHARD_NK`.
pub(super) const NK_DOMAIN: u8 = 0x07;
/// The domain of `PrfExpand::ORCHARD_RIVK`.
pub(super) const LEGACY_RIVK_DOMAIN: u8 = 0x08;
/// The domain of `PrfExpand::ORCHARD_RCM`.
pub(super) const RCM_DOMAIN: u8 = 0x05;
/// The domain of `PrfExpand::PSI`.
pub(super) const PSI_DOMAIN: u8 = 0x09;
/// The domain of `PrfExpand::ORCHARD_RIVK_INTERNAL`.
pub(super) const INTERNAL_RIVK_DOMAIN: u8 = 0x83;

/// `PRF^expand_key(domain || inputs)`, over the nibbles of `key`, of the constant
/// byte `domain` and of each input, hashed in the lane `hash`. Returns the digest as
/// eight 64-bit words. `annotation` names the hash. A lane in binary mode draws its
/// word additions from `budgets`.
pub(super) fn prf_expand<A: Into<String>>(
    hash: &Blake2bConfig,
    layouter: &mut impl Layouter<Fp>,
    annotation: impl Fn() -> A,
    key: &[CheckedNibble],
    domain: &[CheckedNibble; NIBBLES_PER_BYTE],
    inputs: &[&[CheckedNibble]],
    budgets: &mut WordAdditionBudgets,
) -> Result<[CheckedWord; DIGEST_WORDS], Error> {
    // Every key that the circuit expands is 32 bytes: `sk`, `rseed` or a `rivk`.
    assert_eq!(key.len(), KEY_BYTES * NIBBLES_PER_BYTE);
    let mut message = key.to_vec();
    message.extend_from_slice(domain);
    for input in inputs {
        message.extend_from_slice(input);
    }
    let additions = three_operand_additions(message.len() / NIBBLES_PER_BYTE);
    hash.with_word_additions(budgets.prf(additions)).hash(
        layouter,
        annotation,
        PRF_EXPAND_PERSONALIZATION,
        &message,
    )
}
