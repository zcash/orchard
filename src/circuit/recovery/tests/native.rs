//! Native cross-checks for note recovery and ZIP 2005 key derivation.

use ff::{FromUniformBytes, PrimeField};
use proptest::prelude::*;

use crate::{
    builder::testing::arb_spendable_note,
    keys::{FullViewingKey, Scope, SpendingKey},
    note::{Nullifier, PRF_EXPAND_PERSONALIZATION},
    value::NoteValue,
    Note, NoteVersion,
};

use super::super::{
    tree::{LegacyLeaf, RecoveryAnchor, RecoveryPath, RecoveryTree},
    Scalar, KEY_BYTES,
};

const QSK_DOMAIN: u8 = 0x0c;
const RIVK_EXT_DOMAIN: u8 = 0x0d;
const QK_CONTEXT: &str = "Zcash ZIP 2005 qk-derivation v1";

struct RecoverySpendingKey([u8; KEY_BYTES]);

fn prf_expand(input: &[u8; KEY_BYTES], domain: u8) -> blake2b_simd::State {
    let mut state = blake2b_simd::Params::new()
        .personal(PRF_EXPAND_PERSONALIZATION)
        .to_state();
    state.update(input).update(&[domain]);
    state
}

impl RecoverySpendingKey {
    fn derive(sk: &SpendingKey) -> Self {
        let expanded = prf_expand(sk.to_bytes(), QSK_DOMAIN).finalize();
        Self(expanded.as_bytes()[..KEY_BYTES].try_into().unwrap())
    }

    fn external_rivk(&self, fvk: &FullViewingKey) -> Scalar {
        let qk = blake3::derive_key(QK_CONTEXT, &self.0);
        // The first two encoded FVK components are the canonical ak and nk.
        let bytes = fvk.to_bytes();
        let mut state = prf_expand(&qk, RIVK_EXT_DOMAIN);
        state.update(&bytes[..KEY_BYTES * 2]);
        Scalar::from_uniform_bytes(state.finalize().as_array())
    }
}

enum RecoveryKey<'a> {
    Legacy(&'a SpendingKey),
    Quantum {
        secret: &'a RecoverySpendingKey,
        viewing_key: &'a FullViewingKey,
    },
}

/// Values that must come from the same recovered witness in the circuit.
#[derive(Debug, PartialEq, Eq)]
struct RecoveredInput {
    nullifier: Nullifier,
    value: NoteValue,
}

fn recover(
    note: &Note,
    key: RecoveryKey<'_>,
    path: &RecoveryPath,
    anchor: RecoveryAnchor,
) -> Option<RecoveredInput> {
    if note.version() != NoteVersion::V3 || !path.verifies(note.into(), anchor) {
        return None;
    }
    let fvk = match key {
        RecoveryKey::Legacy(sk) => FullViewingKey::from(sk),
        RecoveryKey::Quantum {
            secret,
            viewing_key,
        } => {
            if secret.external_rivk(viewing_key).to_repr()
                != viewing_key.rivk(Scope::External).inner().to_repr()
            {
                return None;
            }
            viewing_key.clone()
        }
    };
    fvk.scope_for_address(&note.recipient())?;
    Some(RecoveredInput {
        nullifier: note.nullifier(&fvk),
        value: note.value(),
    })
}

/// Values of sk, ak, nk, qsk, qk and the qsk-derived rivk_ext. The last
/// three come from `zip2005_qsk_vectors.py`, which follows the
/// formulas of ZIP 2005 with Python's BLAKE2b and its own BLAKE3. They
/// are independent of this crate, and they are not official vectors.
const QSK_VECTORS: [[&str; 6]; 3] = [
    [
        "2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a2a",
        "c605c0eb00d6bb40b6d058a7308f85883a9b589feb7c4d07265951d415fb1e34",
        "18c5cd0dcf61488eec0ce2981deaa3343f36606137da78739171664d4dde5e37",
        "8a1ce81bc0e6f7cd3882da3b038efbf01b2395923813ea5ff67226e5563e5963",
        "4a2595442823a0ea617fd61d85a49d37594435218d8525c2ebe31f445bdd7c22",
        "cff6fe36aff82c5c4b70b1d325d3c78992551f611495a7b2fc7ba30cb42a3006",
    ],
    [
        "5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c",
        "a4aa0f7b2546093acba70eb72a3c7944127d21476aa852bff8898a66cd0b1801",
        "8a6d15ef17f62d4cdbffb0fb4835c7a320103b5ff00cf427332e511d5f586207",
        "b4444995707230ab95bfa72b74de26900d32930716b5b2486ebd809877e86f8b",
        "bd527f64112b1e814ef5d44a5d049101dfd38b0df67bf35384d7608ccf0ad03d",
        "2164857e214fb265d2096146f28cea599146d1bc9f812971dfd3885405c39a33",
    ],
    [
        "9191919191919191919191919191919191919191919191919191919191919191",
        "e797dab0c3df9ac28945875859f6b95039a9a31521a04fa4b5b95a79aca5e327",
        "91e75d4031b7db76371a68a78026e205c8e6406e73775f84461423945f5fb715",
        "d82ed674db996653dc82862b45dcba551efc3bcef4e3406e7a034d1c6abb0aa7",
        "f60fe60083cf4fcf68621cb8c65f32c073ce8a2d1e7e3e2b025366243a46a34f",
        "4003d84e7cba42cbcc7053f6c6cee0937aab3438f83a19907f1437ca176ff93d",
    ],
];

#[test]
fn matches_independent_qsk_vectors() {
    let bytes = |hex: &str| -> [u8; KEY_BYTES] {
        core::array::from_fn(|i| u8::from_str_radix(&hex[2 * i..2 * i + 2], 16).unwrap())
    };
    for [sk, ak, nk, qsk, qk, rivk_ext] in QSK_VECTORS.map(|vector| vector.map(bytes)) {
        let sk = SpendingKey::from_bytes(sk).unwrap();
        let fvk = FullViewingKey::from(&sk);
        assert_eq!(fvk.to_bytes()[..2 * KEY_BYTES], [ak, nk].concat());
        let secret = RecoverySpendingKey::derive(&sk);
        assert_eq!(secret.0, qsk);
        assert_eq!(blake3::derive_key(QK_CONTEXT, &secret.0), qk);
        assert_eq!(secret.external_rivk(&fvk).to_repr(), rivk_ext);
    }
}

const CASES: u32 = 8;
const INPUT_VALUE: u64 = 9;
const FIRST_POSITION: u32 = 0;
const SECOND_POSITION: u32 = FIRST_POSITION + 1;

proptest! {
    #![proptest_config(ProptestConfig::with_cases(CASES))]

    #[test]
    fn preserves_the_original_nullifier(
        (sk, note, _, _) in arb_spendable_note(NoteValue::from_raw(INPUT_VALUE), NoteVersion::V3),
        (other_sk, other_note, _, _) in arb_spendable_note(NoteValue::ZERO, NoteVersion::V3),
    ) {
        let leaf = LegacyLeaf::from(&note);
        let other_leaf = LegacyLeaf::from(&other_note);
        let tree = RecoveryTree::build([leaf, other_leaf]).unwrap();
        let reordered = RecoveryTree::build([other_leaf, leaf]).unwrap();
        let anchor = tree.anchor();
        let path = tree.path(FIRST_POSITION).unwrap();
        let expected = RecoveredInput {
            nullifier: note.nullifier(&FullViewingKey::from(&sk)),
            value: note.value(),
        };
        prop_assert_eq!(recover(&note, RecoveryKey::Legacy(&sk), &path, anchor), Some(expected));
        prop_assert!(recover(&note, RecoveryKey::Legacy(&other_sk), &path, anchor).is_none());
        prop_assert!(!path.verifies(leaf, reordered.anchor()));
        let wrong_rho = LegacyLeaf { rho: other_leaf.rho, ..leaf };
        prop_assert!(!path.verifies(wrong_rho, anchor));
        prop_assert!(tree.path(SECOND_POSITION).unwrap().verifies(other_leaf, anchor));
        prop_assert!(tree.path(SECOND_POSITION + 1).is_none());
    }

    #[test]
    fn recovers_a_qsk_address_for_either_scope(
        (sk, base, _, _) in arb_spendable_note(NoteValue::from_raw(INPUT_VALUE), NoteVersion::V3),
        (other_sk, _, _, _) in arb_spendable_note(NoteValue::ZERO, NoteVersion::V3),
    ) {
        let secret = RecoverySpendingKey::derive(&sk);
        let wrong_secret = RecoverySpendingKey::derive(&other_sk);
        let legacy = FullViewingKey::from(&sk);
        let mut bytes = legacy.to_bytes();
        bytes[KEY_BYTES * 2..].copy_from_slice(&secret.external_rivk(&legacy).to_repr());
        let fvk = FullViewingKey::from_bytes(&bytes).unwrap();
        let recipient = base.recipient();
        for scope in [Scope::External, Scope::Internal] {
            let note = Note::from_parts(
                fvk.address(recipient.diversifier(), scope),
                base.value(),
                base.rho(),
                *base.rseed(),
                NoteVersion::V3,
            ).unwrap();
            let tree = RecoveryTree::build([LegacyLeaf::from(&note)]).unwrap();
            let path = tree.path(FIRST_POSITION).unwrap();
            let anchor = tree.anchor();
            let key = RecoveryKey::Quantum { secret: &secret, viewing_key: &fvk };
            let expected = RecoveredInput { nullifier: note.nullifier(&fvk), value: note.value() };
            prop_assert_eq!(recover(&note, key, &path, anchor), Some(expected));
            let wrong = RecoveryKey::Quantum { secret: &wrong_secret, viewing_key: &fvk };
            prop_assert!(recover(&note, wrong, &path, anchor).is_none());
            prop_assert!(recover(&note, RecoveryKey::Legacy(&sk), &path, anchor).is_none());
        }
    }

    #[test]
    fn only_recovers_v3_notes(
        (sk, note, _, _) in arb_spendable_note(NoteValue::from_raw(INPUT_VALUE), NoteVersion::V2),
    ) {
        let leaf = LegacyLeaf::from(&note);
        let tree = RecoveryTree::build([leaf]).unwrap();
        let path = tree.path(FIRST_POSITION).unwrap();
        prop_assert!(path.verifies(leaf, tree.anchor()));
        prop_assert!(recover(&note, RecoveryKey::Legacy(&sk), &path, tree.anchor()).is_none());
    }
}
