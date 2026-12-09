//! Types related to Orchard note commitment trees and anchors.

use alloc::vec::Vec;
use core::iter;

use crate::{
    constants::{
        sinsemilla::{i2lebsp_k, L_ORCHARD_MERKLE, MERKLE_CRH_PERSONALIZATION},
        MERKLE_DEPTH_ORCHARD,
    },
    note::commitment::ExtractedNoteCommitment,
};

use incrementalmerkletree::{Hashable, Level};
use pasta_curves::pallas;
use sinsemilla::{HashDomain, K};

use ff::{Field, PrimeField, PrimeFieldBits};
use lazy_static::lazy_static;
use rand::Rng;

use serde::de::{Deserializer, Error};
use serde::ser::Serializer;
use serde::{Deserialize, Serialize};
use subtle::{Choice, ConditionallySelectable, CtOption};

// The uncommitted leaf is defined as pallas::Base(2).
// <https://zips.z.cash/protocol/protocol.pdf#thmuncommittedorchard>
lazy_static! {
    static ref UNCOMMITTED_ORCHARD: pallas::Base = pallas::Base::from(2);
    static ref MERKLE_CRH_DOMAIN: HashDomain = HashDomain::new(MERKLE_CRH_PERSONALIZATION);
    pub(crate) static ref EMPTY_ROOTS: Vec<MerkleHashOrchard> = {
        iter::empty()
            .chain(Some(MerkleHashOrchard::empty_leaf()))
            .chain(
                (0..MERKLE_DEPTH_ORCHARD).scan(MerkleHashOrchard::empty_leaf(), |state, l| {
                    let l = l as u8;
                    *state = MerkleHashOrchard::combine(l.into(), state, state);
                    Some(*state)
                }),
            )
            .collect()
    };
}

/// The root of an Orchard commitment tree. This must be a value
/// in the range {0..=q_ℙ-1}
#[derive(Eq, PartialEq, Clone, Copy, Debug)]
pub struct Anchor(pallas::Base);

impl From<pallas::Base> for Anchor {
    fn from(anchor_field: pallas::Base) -> Anchor {
        Anchor(anchor_field)
    }
}

impl From<MerkleHashOrchard> for Anchor {
    fn from(anchor: MerkleHashOrchard) -> Anchor {
        Anchor(anchor.0)
    }
}

impl Anchor {
    /// The anchor of the empty Orchard note commitment tree.
    ///
    /// This anchor does not correspond to any valid anchor for a spend, so it
    /// may only be used for bundles without real spends — e.g. coinbase bundles,
    /// where the pool's consensus rules permit them — or in circumstances where
    /// Orchard functionality is not active.
    pub fn empty_tree() -> Anchor {
        Anchor(MerkleHashOrchard::empty_root(Level::from(MERKLE_DEPTH_ORCHARD as u8)).0)
    }

    pub(crate) fn inner(&self) -> pallas::Base {
        self.0
    }

    /// Parses an Orchard anchor from a byte encoding.
    pub fn from_bytes(bytes: [u8; 32]) -> CtOption<Anchor> {
        pallas::Base::from_repr(bytes).map(Anchor)
    }

    /// Returns the byte encoding of this anchor.
    pub fn to_bytes(self) -> [u8; 32] {
        self.0.to_repr()
    }
}

/// The Merkle path from a leaf of the note commitment tree
/// to its anchor.
#[derive(Clone, Debug)]
pub struct MerklePath {
    position: u32,
    auth_path: [MerkleHashOrchard; MERKLE_DEPTH_ORCHARD],
}

#[cfg(any(test, feature = "test-dependencies"))]
#[cfg_attr(docsrs, doc(cfg(feature = "test-dependencies")))]
impl From<(incrementalmerkletree::Position, Vec<MerkleHashOrchard>)> for MerklePath {
    fn from(path: (incrementalmerkletree::Position, Vec<MerkleHashOrchard>)) -> Self {
        let position: u64 = path.0.into();
        Self {
            position: position as u32,
            auth_path: path.1.try_into().unwrap(),
        }
    }
}

impl From<incrementalmerkletree::MerklePath<MerkleHashOrchard, 32>> for MerklePath {
    fn from(path: incrementalmerkletree::MerklePath<MerkleHashOrchard, 32>) -> Self {
        let position: u64 = path.position().into();
        Self {
            position: position as u32,
            auth_path: path.path_elems().try_into().unwrap(),
        }
    }
}

impl MerklePath {
    /// Generates a dummy Merkle path for use in dummy spent notes.
    #[cfg_attr(feature = "unstable-voting-circuits", visibility::make(pub))]
    pub(crate) fn dummy(mut rng: &mut impl Rng) -> Self {
        MerklePath {
            position: rng.next_u32(),
            auth_path: [(); MERKLE_DEPTH_ORCHARD]
                .map(|_| MerkleHashOrchard(pallas::Base::random(&mut rng))),
        }
    }

    /// Instantiates a new Merkle path given a leaf position and authentication path.
    pub(crate) fn new(position: u32, auth_path: [pallas::Base; MERKLE_DEPTH_ORCHARD]) -> Self {
        Self::from_parts(position, auth_path.map(MerkleHashOrchard))
    }

    /// Instantiates a new Merkle path given a leaf position and authentication path.
    pub fn from_parts(position: u32, auth_path: [MerkleHashOrchard; MERKLE_DEPTH_ORCHARD]) -> Self {
        Self {
            position,
            auth_path,
        }
    }

    /// <https://zips.z.cash/protocol/protocol.pdf#orchardmerklecrh>
    /// The layer with 2^n nodes is called "layer n":
    ///      - leaves are at layer MERKLE_DEPTH_ORCHARD = 32;
    ///      - the root is at layer 0.
    /// `l` is MERKLE_DEPTH_ORCHARD - layer - 1.
    ///      - when hashing two leaves, we produce a node on the layer above the leaves, i.e.
    ///        layer = 31, l = 0
    ///      - when hashing to the final root, we produce the anchor with layer = 0, l = 31.
    pub fn root(&self, cmx: ExtractedNoteCommitment) -> Anchor {
        self.auth_path
            .iter()
            .enumerate()
            .fold(MerkleHashOrchard::from_cmx(&cmx), |node, (l, sibling)| {
                let l = l as u8;
                if self.position & (1 << l) == 0 {
                    MerkleHashOrchard::combine(l.into(), &node, sibling)
                } else {
                    MerkleHashOrchard::combine(l.into(), sibling, &node)
                }
            })
            .into()
    }

    /// Returns the position of the leaf using this Merkle path.
    pub fn position(&self) -> u32 {
        self.position
    }

    /// Returns the authentication path.
    pub fn auth_path(&self) -> [MerkleHashOrchard; MERKLE_DEPTH_ORCHARD] {
        self.auth_path
    }
}

/// A newtype wrapper for leaves and internal nodes in the Orchard
/// incremental note commitment tree.
#[derive(Copy, Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct MerkleHashOrchard(pallas::Base);

impl MerkleHashOrchard {
    /// Creates an incremental tree leaf digest from the specified
    /// Orchard extracted note commitment.
    pub fn from_cmx(value: &ExtractedNoteCommitment) -> Self {
        MerkleHashOrchard(value.inner())
    }

    /// Only used in the circuit.
    #[cfg_attr(feature = "unstable-voting-circuits", visibility::make(pub))]
    pub(crate) fn inner(&self) -> pallas::Base {
        self.0
    }

    /// Convert this digest to its canonical byte representation.
    pub fn to_bytes(&self) -> [u8; 32] {
        self.0.to_repr()
    }

    /// Parses a incremental tree leaf digest from the bytes of
    /// a note commitment.
    ///
    /// Returns the empty `CtOption` if the provided bytes represent
    /// a non-canonical encoding.
    pub fn from_bytes(bytes: &[u8; 32]) -> CtOption<Self> {
        pallas::Base::from_repr(*bytes).map(MerkleHashOrchard)
    }

    /// Hashes many pairs of Merkle tree nodes at one level faster than
    /// [`Hashable::combine`] hashes them one at a time.
    ///
    /// The hash is `MerkleCRH^Orchard`. This function runs in variable time, so
    /// use it only for public tree nodes.
    ///
    /// - Preconditions: the two children of each pair belong at `level`. The
    ///   function does not check this.
    /// - Inputs: `level` is the tree level of the children. `pairs` yields each
    ///   pair as (left child, right child), and borrows the nodes. The function
    ///   reads `pairs` once.
    /// - Outputs: a [`Vec`] with one parent node for each pair, in input order.
    ///   Each parent is the node that [`Hashable::combine`] returns for the same
    ///   level and pair. No pairs give an empty [`Vec`].
    /// - Side effects: with the `runtime-precomputation` feature flag, a call
    ///   that has at least one pair builds the Sinsemilla tables if they do not
    ///   exist yet. A call with no pairs has no side effects.
    pub fn combine_batch<'a>(
        level: Level,
        pairs: impl IntoIterator<Item = (&'a Self, &'a Self)>,
    ) -> Vec<Self> {
        let messages: Vec<_> = pairs
            .into_iter()
            .map(|(left, right)| merkle_crh_words(level, left, right))
            .collect();
        // `hash_many_vartime` builds the Sinsemilla tables even for no messages.
        if messages.is_empty() {
            return Vec::new();
        }
        MERKLE_CRH_DOMAIN
            .hash_many_vartime(&messages)
            .into_iter()
            .map(|hash| MerkleHashOrchard(hash.unwrap_or(pallas::Base::zero())))
            .collect()
    }
}

fn merkle_crh_message(
    level: Level,
    left: &MerkleHashOrchard,
    right: &MerkleHashOrchard,
) -> impl Iterator<Item = bool> {
    i2lebsp_k(usize::from(level))
        .into_iter()
        .chain(left.0.to_le_bits().into_iter().take(L_ORCHARD_MERKLE))
        .chain(right.0.to_le_bits().into_iter().take(L_ORCHARD_MERKLE))
}

/// `K`-bit words of a MerkleCRH message (10 + 2 · 255 = 520 bits, no padding word)
const MERKLE_CRH_WORDS: usize = (K + 2 * L_ORCHARD_MERKLE) / K;
const _: () = assert!((K + 2 * L_ORCHARD_MERKLE).is_multiple_of(K));

/// The number of bits in one `u64` limb of a packed MerkleCRH message.
const LIMB_BITS: usize = u64::BITS as usize;
/// The number of bytes in one `u64` limb of a node's canonical encoding.
const LIMB_BYTES: usize = core::mem::size_of::<u64>();

/// [`merkle_crh_message`] as `K`-bit words, packed limb-wise (not bit by bit)
fn merkle_crh_words(
    level: Level,
    left: &MerkleHashOrchard,
    right: &MerkleHashOrchard,
) -> [u16; MERKLE_CRH_WORDS] {
    let mut bits = [0u64; (MERKLE_CRH_WORDS * K).div_ceil(LIMB_BITS)];
    bits[0] = u64::from(u8::from(level));
    for (child, at) in [(left, K), (right, K + L_ORCHARD_MERKLE)] {
        // canonical repr < 2^255 (bit 255 = 0): spill past `L_ORCHARD_MERKLE` ORs nothing
        let repr = child.0.to_repr();
        for (i, limb) in repr.as_chunks::<LIMB_BYTES>().0.iter().enumerate() {
            let offset = at + LIMB_BITS * i;
            let (word, shift) = (offset / LIMB_BITS, offset % LIMB_BITS);
            let limb = u64::from_le_bytes(*limb);
            bits[word] |= limb << shift;
            if shift > 0 {
                bits[word + 1] |= limb >> (LIMB_BITS - shift);
            }
        }
    }
    core::array::from_fn(|i| {
        let (at, shift) = (i * K / LIMB_BITS, i * K % LIMB_BITS);
        let high = match shift + K > LIMB_BITS {
            true => bits[at + 1] << (LIMB_BITS - shift),
            false => 0,
        };
        // masked to K = 10 bits
        ((bits[at] >> shift | high) & ((1 << K) - 1)) as u16
    })
}

impl ConditionallySelectable for MerkleHashOrchard {
    fn conditional_select(a: &Self, b: &Self, choice: Choice) -> Self {
        MerkleHashOrchard(pallas::Base::conditional_select(&a.0, &b.0, choice))
    }
}

impl Hashable for MerkleHashOrchard {
    fn empty_leaf() -> Self {
        MerkleHashOrchard(*UNCOMMITTED_ORCHARD)
    }

    /// Implements `MerkleCRH^Orchard` as defined in
    /// <https://zips.z.cash/protocol/protocol.pdf#orchardmerklecrh>
    ///
    /// The layer with 2^n nodes is called "layer n":
    ///      - leaves are at layer MERKLE_DEPTH_ORCHARD = 32;
    ///      - the root is at layer 0.
    /// `l` is MERKLE_DEPTH_ORCHARD - layer - 1.
    ///      - when hashing two leaves, we produce a node on the layer above the leaves, i.e.
    ///        layer = 31, l = 0
    ///      - when hashing to the final root, we produce the anchor with layer = 0, l = 31.
    fn combine(level: Level, left: &Self, right: &Self) -> Self {
        MerkleHashOrchard(
            MERKLE_CRH_DOMAIN
                .hash(merkle_crh_message(level, left, right))
                .unwrap_or(pallas::Base::zero()),
        )
    }

    /// Hashes many pairs of Merkle tree nodes at one level with
    /// [`MerkleHashOrchard::combine_batch`], and splits a large batch across
    /// rayon tasks.
    ///
    /// The hash is `MerkleCRH^Orchard`. This function runs in variable time, so
    /// use it only for public tree nodes.
    ///
    /// - Preconditions: the two children of each pair belong at `level`. The
    ///   function does not check this.
    /// - Inputs: `level` is the tree level of the children. `pairs` yields each
    ///   pair as (left child, right child), and borrows the nodes. The function
    ///   reads `pairs` once.
    /// - Outputs: a [`Vec`] with one parent node for each pair, in input order.
    ///   Each parent is the node that [`Hashable::combine`] returns for the same
    ///   level and pair. No pairs give an empty [`Vec`].
    /// - Side effects: with the `multicore` feature flag, a batch of more than
    ///   `MIN_PAIRS_PER_TASK` pairs runs on the current rayon thread pool. If
    ///   the caller is outside any rayon thread pool, this builds the global
    ///   pool. With the `runtime-precomputation` feature flag, a call that has
    ///   at least one pair builds the Sinsemilla tables if they do not exist
    ///   yet. A call with no pairs has no side effects.
    fn combine_pairs<'a, I>(level: Level, pairs: I) -> Vec<Self>
    where
        Self: 'a,
        I: IntoIterator<Item = (&'a Self, &'a Self)>,
    {
        #[cfg(not(feature = "multicore"))]
        {
            Self::combine_batch(level, pairs)
        }

        #[cfg(feature = "multicore")]
        {
            use rayon::prelude::*;

            let pairs: Vec<_> = pairs.into_iter().collect();
            // A small batch runs on the calling thread and does not touch rayon.
            if pairs.len() <= MIN_PAIRS_PER_TASK {
                return Self::combine_batch(level, pairs);
            }
            let per_task = pairs
                .len()
                .div_ceil(rayon::current_num_threads())
                .clamp(MIN_PAIRS_PER_TASK, MAX_PAIRS_PER_TASK);
            if pairs.len() > per_task {
                // Without this, each rayon task that makes the first hash builds its
                // own copy of the Sinsemilla tables.
                #[cfg(feature = "runtime-precomputation")]
                sinsemilla::precompute();
                pairs
                    .par_chunks(per_task)
                    .flat_map_iter(|pairs| Self::combine_batch(level, pairs.iter().copied()))
                    .collect()
            } else {
                Self::combine_batch(level, pairs)
            }
        }
    }

    fn empty_root(level: Level) -> Self {
        EMPTY_ROOTS[<usize>::from(level)]
    }
}

/// The smallest task size, in pairs, that `combine_pairs` chooses for rayon tasks.
///
/// - `combine_pairs` hashes a batch of at most this many pairs on the calling thread, and
///   does not call into rayon.
/// - When `combine_pairs` splits a batch, each task gets at least this many pairs, except
///   the last task, which can get fewer.
///
/// A smaller task costs more to schedule than it saves.
#[cfg(feature = "multicore")]
const MIN_PAIRS_PER_TASK: usize = 8;

/// The largest task size, in pairs, that `combine_pairs` chooses for rayon tasks.
///
/// A large batch becomes more tasks than threads, so that rayon can balance the work across
/// cores of different speeds.
#[cfg(feature = "multicore")]
const MAX_PAIRS_PER_TASK: usize = 256;

impl Serialize for MerkleHashOrchard {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        self.to_bytes().serialize(serializer)
    }
}

impl<'de> Deserialize<'de> for MerkleHashOrchard {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let parsed = <[u8; 32]>::deserialize(deserializer)?;
        <Option<_>>::from(Self::from_bytes(&parsed)).ok_or_else(|| {
            Error::custom(
            "Attempted to deserialize a non-canonical representation of a Pallas base field element.",
        )
        })
    }
}

/// Test utilities available under the `test-dependencies` feature flag.
#[cfg(any(test, feature = "test-dependencies"))]
#[cfg_attr(docsrs, doc(cfg(feature = "test-dependencies")))]
pub mod testing {
    use ff::{Field, FromUniformBytes};
    use pasta_curves::pallas;
    use proptest::prelude::*;
    use rand::{
        distr::{Distribution, StandardUniform},
        Rng,
    };

    use super::MerkleHashOrchard;

    /// The number of bytes that `pallas::Base::from_uniform_bytes` reduces to one field element.
    const UNIFORM_BYTES_LEN: usize = 64;

    impl MerkleHashOrchard {
        /// Return a random fake `MerkleHashOrchard`.
        pub fn random(rng: &mut impl Rng) -> Self {
            StandardUniform.sample(rng)
        }
    }

    impl Distribution<MerkleHashOrchard> for StandardUniform {
        fn sample<R: rand::Rng + ?Sized>(&self, rng: &mut R) -> MerkleHashOrchard {
            MerkleHashOrchard(pasta_curves::Fp::random(rng))
        }
    }

    /// Generates arbitrary Merkle tree nodes for property tests.
    ///
    /// Each node holds a Pallas base field element. The strategy draws 32 bytes, reads them as
    /// a little-endian integer, and reduces that integer modulo the field order. A failing
    /// node shrinks toward the zero field element.
    ///
    /// - Preconditions: none.
    /// - Inputs: none.
    /// - Outputs: a strategy that generates [`MerkleHashOrchard`] values.
    /// - Side effects: none.
    pub fn arb_merkle_hash() -> impl Strategy<Value = MerkleHashOrchard> {
        prop::array::uniform32(any::<u8>()).prop_map(|bytes| {
            let mut uniform_bytes = [0u8; UNIFORM_BYTES_LEN];
            uniform_bytes[..bytes.len()].copy_from_slice(&bytes);
            MerkleHashOrchard(pallas::Base::from_uniform_bytes(&uniform_bytes))
        })
    }
}

#[cfg(test)]
mod tests {
    use {
        crate::{
            constants::sinsemilla::MERKLE_CRH_PERSONALIZATION,
            constants::MERKLE_DEPTH_ORCHARD,
            tree::{
                merkle_crh_message, merkle_crh_words, testing::arb_merkle_hash, MerkleHashOrchard,
                EMPTY_ROOTS,
            },
        },
        alloc::{rc::Rc, vec::Vec},
        core::{cell::Cell, iter},
        group::ff::{Field, PrimeField},
        incrementalmerkletree::{
            frontier::Frontier, testing::check_combine_pairs, Hashable, Level, Marking, MerklePath,
            Retention,
        },
        pasta_curves::pallas,
        proptest::prelude::*,
        rand::{rngs::ChaCha20Rng, SeedableRng},
        shardtree::{store::memory::MemoryShardStore, ShardTree},
        sinsemilla::HashDomain,
    };

    /// Batch sizes exercise empty, singleton, odd, and tree-level workloads.
    const BATCH_WIDTHS: [usize; 12] = [0, 1, 2, 3, 4, 8, 16, 32, 64, 128, 256, 512];
    /// Fixed seed makes the scalar-equivalence test deterministic.
    const BATCH_TEST_SEED: [u8; 32] = [0x42; 32];
    /// Each case hashes hundreds of nodes through both scalar and batch paths.
    const BATCH_PROPERTY_CASES: u32 = 8;
    /// Spans two maximum-sized tasks plus a trailing singleton.
    const MAX_ITERATOR_PAIRS: usize = 513;
    /// The lowest and the highest tree level at which `combine` hashes a pair of children.
    const BOUNDARY_COMBINE_LEVELS: [u8; 2] = [0, MERKLE_DEPTH_ORCHARD as u8 - 1];
    /// Allows all generated append batches to fit while crossing subtree boundaries.
    const FRONTIER_TEST_DEPTH: u8 = 11;
    /// Initial prefixes exercise carries from partially populated subtrees.
    const MAX_INITIAL_LEAVES: usize = 32;
    /// Includes batches that cross a 256-leaf subtree boundary.
    const MAX_APPEND_LEAVES: usize = 257;
    /// Successive appends exercise reuse of the resulting frontier.
    const MAX_APPEND_BATCHES: usize = 4;
    const _: () = assert!(
        MAX_INITIAL_LEAVES + MAX_APPEND_LEAVES * MAX_APPEND_BATCHES <= 1 << FRONTIER_TEST_DEPTH
    );

    /// Fixed pool sizes exercise serial execution and deterministic task splits.
    #[cfg(feature = "multicore")]
    const TEST_THREAD_COUNTS: [usize; 3] = [1, 2, 4];
    /// Covers both scheduling thresholds and an incomplete final task.
    #[cfg(feature = "multicore")]
    const TASK_BOUNDARY_WIDTHS: [usize; 9] = [
        0,
        1,
        super::MIN_PAIRS_PER_TASK - 1,
        super::MIN_PAIRS_PER_TASK,
        super::MIN_PAIRS_PER_TASK + 1,
        super::MAX_PAIRS_PER_TASK - 1,
        super::MAX_PAIRS_PER_TASK,
        super::MAX_PAIRS_PER_TASK + 1,
        MAX_ITERATOR_PAIRS,
    ];

    proptest! {
        #![proptest_config(ProptestConfig::with_cases(BATCH_PROPERTY_CASES))]

        #[test]
        fn combine_pairs_consumes_a_single_pass_iterator_in_order(
            level in 0u8..MERKLE_DEPTH_ORCHARD as u8,
            pairs in prop::collection::vec(
                (arb_merkle_hash(), arb_merkle_hash()),
                0..=MAX_ITERATOR_PAIRS,
            ),
        ) {
            let level = Level::from(level);
            let expected: Vec<_> = pairs
                .iter()
                .map(|(left, right)| MerkleHashOrchard::combine(level, left, right))
                .collect();
            let consumed = Rc::new(Cell::new(0));
            let count = Rc::clone(&consumed);
            let mut input = pairs.iter();
            // No exact size hint, and the captured Rc makes this iterator non-Send.
            let input = iter::from_fn(move || {
                let (left, right) = input.next()?;
                count.set(count.get() + 1);
                Some((left, right))
            });

            let actual = MerkleHashOrchard::combine_pairs(level, input);
            prop_assert_eq!(actual, expected);
            prop_assert_eq!(consumed.get(), pairs.len());
        }

        /// `combine_pairs` passes the `incrementalmerkletree` contract check for `Hashable`.
        #[test]
        fn combine_pairs_equals_combine_per_pair(
            level in 0u8..MERKLE_DEPTH_ORCHARD as u8,
            pairs in prop::collection::vec(
                (arb_merkle_hash(), arb_merkle_hash()),
                0..=MAX_ITERATOR_PAIRS,
            ),
        ) {
            check_combine_pairs(Level::from(level), &pairs);
        }

        #[test]
        fn append_batch_matches_serial_frontiers(
            initial in prop::collection::vec(arb_merkle_hash(), 0..=MAX_INITIAL_LEAVES),
            batches in prop::collection::vec(
                prop::collection::vec(arb_merkle_hash(), 0..=MAX_APPEND_LEAVES),
                0..=MAX_APPEND_BATCHES,
            ),
        ) {
            let mut serial: Frontier<MerkleHashOrchard, FRONTIER_TEST_DEPTH> = Frontier::empty();
            for leaf in initial {
                prop_assert!(serial.append(leaf));
            }
            let mut batched = serial.clone();

            for batch in batches {
                prop_assert!(batched.append_batch(&batch));
                for leaf in batch {
                    prop_assert!(serial.append(leaf));
                }
                prop_assert_eq!(&batched, &serial);
                prop_assert_eq!(batched.root(), serial.root());
            }
        }

        #[cfg(feature = "multicore")]
        #[test]
        fn combine_pairs_matches_scalar_in_fixed_thread_pools(
            level in 0u8..MERKLE_DEPTH_ORCHARD as u8,
            pairs in prop::collection::vec(
                (arb_merkle_hash(), arb_merkle_hash()),
                MAX_ITERATOR_PAIRS,
            ),
        ) {
            let level = Level::from(level);
            let expected: Vec<_> = pairs
                .iter()
                .map(|(left, right)| MerkleHashOrchard::combine(level, left, right))
                .collect();

            for threads in TEST_THREAD_COUNTS {
                let pool = rayon::ThreadPoolBuilder::new().num_threads(threads).build().unwrap();
                pool.install(|| {
                    for width in TASK_BOUNDARY_WIDTHS {
                        let actual = MerkleHashOrchard::combine_pairs(
                            level,
                            pairs[..width].iter().map(|(left, right)| (left, right)),
                        );
                        assert_eq!(actual, expected[..width], "{threads} threads, {width} pairs");
                    }
                });
            }
        }
    }

    fn combine_with_fresh_domain(
        level: Level,
        left: &MerkleHashOrchard,
        right: &MerkleHashOrchard,
    ) -> MerkleHashOrchard {
        let domain = HashDomain::new(MERKLE_CRH_PERSONALIZATION);
        MerkleHashOrchard(
            domain
                .hash(merkle_crh_message(level, left, right))
                .unwrap_or(pallas::Base::zero()),
        )
    }

    #[test]
    fn combine_batch_matches_scalar_at_every_level_and_width() {
        let mut rng = ChaCha20Rng::from_seed(BATCH_TEST_SEED);
        let pairs: Vec<_> = (0..*BATCH_WIDTHS.last().expect("batch widths are nonempty"))
            .map(|_| {
                (
                    MerkleHashOrchard(pallas::Base::random(&mut rng)),
                    MerkleHashOrchard(pallas::Base::random(&mut rng)),
                )
            })
            .collect();
        let tree_depth = u8::try_from(MERKLE_DEPTH_ORCHARD).expect("Orchard tree depth fits in u8");

        for level in 0..tree_depth {
            let level = Level::from(level);
            for width in BATCH_WIDTHS {
                let expected: Vec<_> = pairs[..width]
                    .iter()
                    .map(|(left, right)| MerkleHashOrchard::combine(level, left, right))
                    .collect();
                let actual = MerkleHashOrchard::combine_batch(
                    level,
                    pairs[..width].iter().map(|(left, right)| (left, right)),
                );

                assert_eq!(actual, expected, "level {level:?}, width {width}");
            }
        }
    }

    /// The Sinsemilla tables cover a whole MerkleCRH message, so a batch hashes with them.
    #[cfg(feature = "runtime-precomputation")]
    #[test]
    fn sinsemilla_tables_cover_merkle_crh_messages() {
        let leaf = MerkleHashOrchard::empty_leaf();
        MerkleHashOrchard::combine_batch(Level::ZERO, [(&leaf, &leaf)]);
        let covered_words = super::MERKLE_CRH_DOMAIN.precomputed_message_words();
        assert!(
            covered_words >= super::MERKLE_CRH_WORDS,
            "the tables cover {covered_words} words, and a MerkleCRH message has {} words",
            super::MERKLE_CRH_WORDS
        );
    }

    /// Splits a message into `K`-bit words, one bit at a time.
    ///
    /// - Preconditions: none.
    /// - Inputs: `message` yields the bits of the message in order.
    /// - Outputs: one word for each `K` consecutive bits of `message`. The first bit of each
    ///   group is the least significant bit of its word. A final group of fewer than `K` bits
    ///   gives a word with only those bits.
    /// - Side effects: none.
    fn k_bit_words(message: impl Iterator<Item = bool>) -> Vec<u16> {
        let bits: Vec<bool> = message.collect();
        bits.chunks(sinsemilla::K)
            .map(|word| {
                word.iter()
                    .rev()
                    .fold(0, |acc, &bit| acc << 1 | u16::from(bit))
            })
            .collect()
    }

    proptest! {
        /// `merkle_crh_words` returns the `K`-bit words of `merkle_crh_message` for any level
        /// and any two nodes.
        #[test]
        fn merkle_crh_words_pack_any_merkle_crh_message(
            level in any::<u8>(),
            left in arb_merkle_hash(),
            right in arb_merkle_hash(),
        ) {
            let level = Level::from(level);
            prop_assert_eq!(
                merkle_crh_words(level, &left, &right).to_vec(),
                k_bit_words(merkle_crh_message(level, &left, &right))
            );
        }
    }

    /// `merkle_crh_words` returns the `K`-bit words of `merkle_crh_message` for the children 0,
    /// 1 and p − 1 (the largest canonical value), at the levels in `BOUNDARY_COMBINE_LEVELS`.
    #[test]
    fn merkle_crh_words_pack_merkle_crh_message() {
        let children = [
            pallas::Base::zero(),
            pallas::Base::one(),
            -pallas::Base::one(),
        ]
        .map(MerkleHashOrchard);
        for level in BOUNDARY_COMBINE_LEVELS.map(Level::from) {
            for (left, right) in children
                .iter()
                .flat_map(|l| children.iter().map(move |r| (l, r)))
            {
                assert_eq!(
                    merkle_crh_words(level, left, right).to_vec(),
                    k_bit_words(merkle_crh_message(level, left, right)),
                    "level {level:?}, {left:?} ‖ {right:?}"
                );
            }
        }
    }

    #[test]
    fn combine_pairs_rebuilds_the_empty_root_and_merkle_path_vectors() {
        let tv_empty_roots = crate::test_vectors::commitment_tree::test_vectors().empty_roots;
        let mut node = MerkleHashOrchard::empty_leaf();
        assert_eq!(tv_empty_roots[0], node.to_bytes());
        for level in 0..MERKLE_DEPTH_ORCHARD as u8 {
            node = MerkleHashOrchard::combine_pairs(level.into(), [(&node, &node)])[0];
            assert_eq!(
                tv_empty_roots[usize::from(level) + 1],
                node.to_bytes(),
                "{level}"
            );
        }

        // vector `i` = depth-4 tree of leaves `0..=i`, the rest uncommitted
        for (i, tv) in crate::test_vectors::merkle_path::test_vectors()
            .into_iter()
            .enumerate()
        {
            let mut nodes: Vec<MerkleHashOrchard> = tv.leaves[..=i]
                .iter()
                .map(|leaf| MerkleHashOrchard::from_bytes(leaf).expect("canonical vector leaf"))
                .collect();
            nodes.resize(tv.leaves.len(), MerkleHashOrchard::empty_leaf());
            for level in 0..tv.paths[i].len() as u8 {
                nodes = MerkleHashOrchard::combine_pairs(
                    level.into(),
                    nodes
                        .as_chunks::<2>()
                        .0
                        .iter()
                        .map(|[left, right]| (left, right)),
                );
            }
            let root = MerkleHashOrchard::from_bytes(&tv.root).expect("canonical vector root");
            assert_eq!(nodes, [root], "vector {i}");
        }
    }

    #[test]
    fn cached_merkle_crh_domain_matches_fresh_domains() {
        // Domain construction depends only on its personalization. Cover every
        // level here; the official vectors below cover varied canonical nodes.
        let tree_depth = u8::try_from(MERKLE_DEPTH_ORCHARD).expect("Orchard tree depth fits in u8");
        let left = MerkleHashOrchard::empty_leaf();
        let right = MerkleHashOrchard::empty_root(Level::from(tree_depth));

        for level in 0..tree_depth {
            let level = Level::from(level);
            assert_eq!(
                MerkleHashOrchard::combine(level, &left, &right),
                combine_with_fresh_domain(level, &left, &right),
            );
        }
    }

    #[test]
    fn test_vectors() {
        let tv_empty_roots = crate::test_vectors::commitment_tree::test_vectors().empty_roots;

        for (height, root) in EMPTY_ROOTS.iter().enumerate() {
            assert_eq!(tv_empty_roots[height], root.to_bytes());
        }

        let mut tree: ShardTree<MemoryShardStore<MerkleHashOrchard, u32>, 4, 3> =
            ShardTree::new(MemoryShardStore::empty(), 100);
        for (i, tv) in crate::test_vectors::merkle_path::test_vectors()
            .into_iter()
            .enumerate()
        {
            let checkpoint_id = u32::try_from(i).unwrap();
            let cmx = MerkleHashOrchard::from_bytes(&tv.leaves[i]).unwrap();
            tree.append(
                cmx,
                Retention::Checkpoint {
                    id: checkpoint_id,
                    marking: Marking::Marked,
                },
            )
            .unwrap();

            let root = tree.root_at_checkpoint_id(&checkpoint_id).unwrap().unwrap();
            assert_eq!(root.0, pallas::Base::from_repr(tv.root).unwrap());

            // Check paths for all leaves up to this point. The test vectors include paths
            // for not-yet-appended leaves (using UNCOMMITTED_ORCHARD as the leaf value),
            // but BridgeTree doesn't encode these.
            for j in 0..=i {
                let position = j.try_into().unwrap();
                assert_eq!(
                    tree.witness_at_checkpoint_id(position, &checkpoint_id)
                        .unwrap(),
                    MerklePath::from_parts(
                        tv.paths[j]
                            .iter()
                            .map(|v| MerkleHashOrchard::from_bytes(v).unwrap())
                            .collect(),
                        position
                    )
                    .ok()
                );
            }
        }
    }

    #[test]
    fn empty_roots_incremental() {
        use incrementalmerkletree::Hashable;

        let tv_empty_roots = crate::test_vectors::commitment_tree::test_vectors().empty_roots;

        for (level, tv_root) in tv_empty_roots.iter().enumerate() {
            assert_eq!(
                MerkleHashOrchard::empty_root(Level::from(level as u8))
                    .0
                    .to_repr(),
                *tv_root,
                "Empty root mismatch at level {}",
                level
            );
        }
    }

    #[test]
    fn anchor_incremental() {
        // These commitment values are derived from the bundle data that was generated for
        // testing commitment tree construction inside of zcashd here.
        // https://github.com/zcash/zcash/blob/ecec1f9769a5e37eb3f7fd89a4fcfb35bc28eed7/src/test/data/merkle_roots_orchard.h
        let commitments = [
            [
                0x68, 0x13, 0x5c, 0xf4, 0x99, 0x33, 0x22, 0x90, 0x99, 0xa4, 0x4e, 0xc9, 0x9a, 0x75,
                0xe1, 0xe1, 0xcb, 0x46, 0x40, 0xf9, 0xb5, 0xbd, 0xec, 0x6b, 0x32, 0x23, 0x85, 0x6f,
                0xea, 0x16, 0x39, 0x0a,
            ],
            [
                0x78, 0x31, 0x50, 0x08, 0xfb, 0x29, 0x98, 0xb4, 0x30, 0xa5, 0x73, 0x1d, 0x67, 0x26,
                0x20, 0x7d, 0xc0, 0xf0, 0xec, 0x81, 0xea, 0x64, 0xaf, 0x5c, 0xf6, 0x12, 0x95, 0x69,
                0x01, 0xe7, 0x2f, 0x0e,
            ],
            [
                0xee, 0x94, 0x88, 0x05, 0x3a, 0x30, 0xc5, 0x96, 0xb4, 0x30, 0x14, 0x10, 0x5d, 0x34,
                0x77, 0xe6, 0xf5, 0x78, 0xc8, 0x92, 0x40, 0xd1, 0xd1, 0xee, 0x17, 0x43, 0xb7, 0x7b,
                0xb6, 0xad, 0xc4, 0x0a,
            ],
            [
                0x9d, 0xdc, 0xe7, 0xf0, 0x65, 0x01, 0xf3, 0x63, 0x76, 0x8c, 0x5b, 0xca, 0x3f, 0x26,
                0x46, 0x60, 0x83, 0x4d, 0x4d, 0xf4, 0x46, 0xd1, 0x3e, 0xfc, 0xd7, 0xc6, 0xf1, 0x7b,
                0x16, 0x7a, 0xac, 0x1a,
            ],
            [
                0xbd, 0x86, 0x16, 0x81, 0x1c, 0x6f, 0x5f, 0x76, 0x9e, 0xa4, 0x53, 0x9b, 0xba, 0xff,
                0x0f, 0x19, 0x8a, 0x6c, 0xdf, 0x3b, 0x28, 0x0d, 0xd4, 0x99, 0x26, 0x16, 0x3b, 0xd5,
                0x3f, 0x53, 0xa1, 0x21,
            ],
        ];

        // This value was produced by the Python test vector generation code implemented here:
        // https://github.com/zcash-hackworks/zcash-test-vectors/blob/f4d756410c8f2456f5d84cedf6dac6eb8c068eed/orchard_merkle_tree.py
        let anchor = [
            0xc8, 0x75, 0xbe, 0x2d, 0x60, 0x87, 0x3f, 0x8b, 0xcd, 0xeb, 0x91, 0x28, 0x2e, 0x64,
            0x2e, 0x0c, 0xc6, 0x5f, 0xf7, 0xd0, 0x64, 0x2d, 0x13, 0x7b, 0x28, 0xcf, 0x28, 0xcc,
            0x9c, 0x52, 0x7f, 0x0e,
        ];

        let mut frontier: Frontier<MerkleHashOrchard, 32> = Frontier::empty();
        for commitment in commitments.iter() {
            let cmx = MerkleHashOrchard(pallas::Base::from_repr(*commitment).unwrap());
            frontier.append(cmx);
        }
        assert_eq!(frontier.root().0, pallas::Base::from_repr(anchor).unwrap());
    }
}
