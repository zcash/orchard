//! Window parameters of the public value-balance commitment table.
//!
//! This file is shared, through `#[path]`, with
//! `examples/generate_value_commitment_table.rs`, so the table and the program
//! that generates it can never disagree on its shape.

/// Bits consumed per window of the signed-digit recoding.
///
/// Six bits gives 32 points per window: wide enough that a `u64` needs only
/// eleven additions, small enough that the whole table stays at 22 KiB.
pub(crate) const WINDOW_BITS: u32 = 6;

/// The radix of the recoding, `2^WINDOW_BITS`.
pub(crate) const RADIX: u64 = 1 << WINDOW_BITS;

/// Mask selecting one window's digit from the remaining magnitude.
pub(crate) const DIGIT_MASK: u64 = RADIX - 1;

/// The largest positive digit, and the number of points stored per window.
///
/// Digits lie in `-(HALF_RADIX - 1)..=HALF_RADIX`. A raw digit `d` above
/// `HALF_RADIX` is rewritten as `d - RADIX` with a carry of one into the next
/// window. Negating a point is free, so only the positive multiples
/// `1..=HALF_RADIX` are stored.
pub(crate) const HALF_RADIX: usize = 1 << (WINDOW_BITS - 1);

/// Number of windows needed for any `u64` magnitude.
///
/// A recoding carry can extend the magnitude by one bit, so the windows must
/// cover `u64::BITS + 1` bits. After ten windows at most four bits plus a carry
/// remain, a digit of at most 16, which never carries out of the last window.
pub(crate) const WINDOWS: usize = (u64::BITS + 1).div_ceil(WINDOW_BITS) as usize;
