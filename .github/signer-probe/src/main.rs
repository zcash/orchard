//! A minimal `no_std` firmware image exercising the Orchard signer path.
//!
//! Hardware signers (for example Keystone) link orchard with
//! `default-features = false` and use it to sign PCZTs. This probe does the
//! same work, in the same order, as such a signer:
//!
//! 1. derive the spending key from the seed (ZIP 32) and the spend authorizing
//!    and full viewing keys from it;
//! 2. parse a PCZT bundle with one action from its wire fields;
//! 3. run the checks a signer runs before signing (the cross-address
//!    restriction, `cv_net`, `rk`, the nullifier and the output note
//!    commitment);
//! 4. sign the action's spend with [`orchard::pczt::Action::sign`].
//!
//! Every input is read through [`core::hint::black_box`], so the optimizer
//! cannot fold any of it away: the linked image contains every function and
//! every constant a real signer would link, and nothing else. CI measures the
//! image with `check.sh`, next to this crate.
//!
//! The probe is never run. Its random number generator is deterministic and
//! insecure, and stands in for the device's hardware generator only so that
//! the signing code is linked.

#![no_std]
#![no_main]

extern crate alloc;

use alloc::{collections::BTreeMap, vec};
use core::{
    alloc::{GlobalAlloc, Layout},
    cell::UnsafeCell,
    convert::Infallible,
    hint::black_box,
    panic::PanicInfo,
    ptr,
    sync::atomic::{AtomicUsize, Ordering},
};

use orchard::{
    bundle::BundleVersion,
    keys::{FullViewingKey, SpendAuthorizingKey, SpendingKey},
    note::NoteVersion,
    note_encryption::ENC_CIPHERTEXT_SIZE,
    pczt::{Action, Bundle, Output, Spend},
};
use rand_core::{TryCryptoRng, TryRng};
use zip32::AccountId;

/// Size in bytes of a ZIP 32 seed. A BIP 39 seed is 64 bytes.
const SEED_SIZE: usize = 64;

/// SLIP 44 coin type for Zcash mainnet, as a signer passes it to ZIP 32.
const ZCASH_MAINNET_COIN_TYPE: u32 = 133;

/// Size in bytes of an encoded Pallas point or scalar.
const FIELD_ELEMENT_SIZE: usize = 32;

/// Size in bytes of a raw Orchard address.
const RAW_ADDRESS_SIZE: usize = 43;

/// Size in bytes of an encoded full viewing key.
const FVK_SIZE: usize = 96;

/// Size in bytes of an Orchard `out_ciphertext`: a 64-byte payload and a
/// 16-byte AEAD tag (protocol spec section 5.5).
const OUT_CIPHERTEXT_SIZE: usize = 80;

/// Size in bytes of a transaction sighash.
const SIGHASH_SIZE: usize = 32;

/// Size in bytes of the probe's heap. A signer handling one action allocates a
/// few kilobytes; this leaves room. It occupies RAM (`.bss`), not flash, and
/// the size check budgets flash only.
const HEAP_SIZE: usize = 64 * 1024;

/// The wire fields of a one-action PCZT bundle, plus the signer's secrets.
///
/// Its contents never matter, because the probe is never run: it exists so
/// that every input the signer path reads comes from memory the optimizer
/// cannot see through.
#[repr(C)]
struct ProbeInput {
    seed: [u8; SEED_SIZE],
    account: u32,
    sighash: [u8; SIGHASH_SIZE],
    rng_seed: u64,
    // Bundle.
    flags: u8,
    value_sum_magnitude: u64,
    value_sum_is_negative: bool,
    anchor: [u8; FIELD_ELEMENT_SIZE],
    // Action.
    cv_net: [u8; FIELD_ELEMENT_SIZE],
    rcv: [u8; FIELD_ELEMENT_SIZE],
    // Spend.
    nullifier: [u8; FIELD_ELEMENT_SIZE],
    rk: [u8; FIELD_ELEMENT_SIZE],
    spend_recipient: [u8; RAW_ADDRESS_SIZE],
    spend_value: u64,
    rho: [u8; FIELD_ELEMENT_SIZE],
    spend_rseed: [u8; FIELD_ELEMENT_SIZE],
    fvk: [u8; FVK_SIZE],
    alpha: [u8; FIELD_ELEMENT_SIZE],
    // Output.
    cmx: [u8; FIELD_ELEMENT_SIZE],
    ephemeral_key: [u8; FIELD_ELEMENT_SIZE],
    enc_ciphertext: [u8; ENC_CIPHERTEXT_SIZE],
    out_ciphertext: [u8; OUT_CIPHERTEXT_SIZE],
    output_recipient: [u8; RAW_ADDRESS_SIZE],
    output_value: u64,
    output_rseed: [u8; FIELD_ELEMENT_SIZE],
}

static INPUT: ProbeInput = ProbeInput {
    seed: [0; SEED_SIZE],
    account: 0,
    sighash: [0; SIGHASH_SIZE],
    rng_seed: 0,
    flags: 0,
    value_sum_magnitude: 0,
    value_sum_is_negative: false,
    anchor: [0; FIELD_ELEMENT_SIZE],
    cv_net: [0; FIELD_ELEMENT_SIZE],
    rcv: [0; FIELD_ELEMENT_SIZE],
    nullifier: [0; FIELD_ELEMENT_SIZE],
    rk: [0; FIELD_ELEMENT_SIZE],
    spend_recipient: [0; RAW_ADDRESS_SIZE],
    spend_value: 0,
    rho: [0; FIELD_ELEMENT_SIZE],
    spend_rseed: [0; FIELD_ELEMENT_SIZE],
    fvk: [0; FVK_SIZE],
    alpha: [0; FIELD_ELEMENT_SIZE],
    cmx: [0; FIELD_ELEMENT_SIZE],
    ephemeral_key: [0; FIELD_ELEMENT_SIZE],
    enc_ciphertext: [0; ENC_CIPHERTEXT_SIZE],
    out_ciphertext: [0; OUT_CIPHERTEXT_SIZE],
    output_recipient: [0; RAW_ADDRESS_SIZE],
    output_value: 0,
    output_rseed: [0; FIELD_ELEMENT_SIZE],
};

/// Why the probe stopped. Only observed through [`black_box`].
enum Outcome {
    Signed,
    Failed,
}

/// Parses, checks and signs the one action in [`INPUT`].
fn sign_action(input: &ProbeInput) -> Result<Bundle, ()> {
    let account = AccountId::try_from(input.account).map_err(drop)?;
    let sk = SpendingKey::from_zip32_seed(&input.seed, ZCASH_MAINNET_COIN_TYPE, account)
        .map_err(drop)?;
    let ask = SpendAuthorizingKey::from(&sk);
    let fvk = FullViewingKey::from(&sk);

    let note_version = NoteVersion::V2;
    let spend = Spend::parse(
        input.nullifier,
        input.rk,
        None,
        Some(input.spend_recipient),
        Some(input.spend_value),
        Some(input.rho),
        Some(input.spend_rseed),
        Some(input.fvk),
        None,
        Some(input.alpha),
        None,
        None,
        note_version,
        BTreeMap::new(),
    )
    .map_err(drop)?;
    let output = Output::parse(
        *spend.nullifier(),
        input.cmx,
        input.ephemeral_key,
        input.enc_ciphertext.to_vec(),
        input.out_ciphertext.to_vec(),
        Some(input.output_recipient),
        Some(input.output_value),
        Some(input.output_rseed),
        None,
        None,
        None,
        note_version,
        BTreeMap::new(),
    )
    .map_err(drop)?;
    let action = Action::parse(input.cv_net, spend, output, Some(input.rcv)).map_err(drop)?;
    let mut bundle = Bundle::parse(
        vec![action],
        input.flags,
        BundleVersion::orchard_v3(),
        (input.value_sum_magnitude, input.value_sum_is_negative),
        input.anchor,
        None,
        None,
    )
    .map_err(drop)?;

    bundle.verify_cross_address_restriction().map_err(drop)?;
    let mut rng = ProbeRng(input.rng_seed);
    for action in bundle.actions_mut() {
        action.verify_cv_net().map_err(drop)?;
        action.spend().verify_rk(Some(&fvk)).map_err(drop)?;
        action.spend().verify_nullifier(Some(&fvk)).map_err(drop)?;
        action
            .output()
            .verify_note_commitment(action.spend())
            .map_err(drop)?;
        action.sign(input.sighash, &ask, &mut rng).map_err(drop)?;
    }
    Ok(bundle)
}

/// The firmware entry point. The linker keeps only what is reachable from here.
#[no_mangle]
pub extern "C" fn _start() -> ! {
    let outcome = match sign_action(black_box(&INPUT)) {
        Ok(bundle) => {
            black_box(&bundle);
            Outcome::Signed
        }
        Err(()) => Outcome::Failed,
    };
    black_box(outcome);
    loop {
        core::hint::spin_loop();
    }
}

#[panic_handler]
fn panic(_: &PanicInfo<'_>) -> ! {
    loop {
        core::hint::spin_loop();
    }
}

/// A deterministic, INSECURE generator (xorshift64) standing in for the
/// device's hardware generator. The probe is never run; see the crate docs.
struct ProbeRng(u64);

/// xorshift64 shift amounts (Marsaglia, "Xorshift RNGs", 2003).
const XORSHIFT_SHIFTS: (u32, u32, u32) = (13, 7, 17);

impl TryRng for ProbeRng {
    type Error = Infallible;

    fn try_next_u32(&mut self) -> Result<u32, Self::Error> {
        self.try_next_u64().map(|x| x as u32)
    }

    fn try_next_u64(&mut self) -> Result<u64, Self::Error> {
        let (a, b, c) = XORSHIFT_SHIFTS;
        self.0 ^= self.0 << a;
        self.0 ^= self.0 >> b;
        self.0 ^= self.0 << c;
        Ok(self.0)
    }

    fn try_fill_bytes(&mut self, dst: &mut [u8]) -> Result<(), Self::Error> {
        for chunk in dst.chunks_mut(core::mem::size_of::<u64>()) {
            let bytes = self.try_next_u64()?.to_le_bytes();
            chunk.copy_from_slice(&bytes[..chunk.len()]);
        }
        Ok(())
    }
}

impl TryCryptoRng for ProbeRng {}

/// A bump allocator over a static heap that never frees, enough for a probe
/// that is never run but must link an allocator.
struct BumpAllocator {
    heap: UnsafeCell<[u8; HEAP_SIZE]>,
    next: AtomicUsize,
}

// SAFETY: the allocator hands out disjoint ranges of `heap`, claimed with an
// atomic compare-and-swap on `next`.
unsafe impl Sync for BumpAllocator {}

unsafe impl GlobalAlloc for BumpAllocator {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        let mut next = self.next.load(Ordering::Relaxed);
        loop {
            let start = (next + layout.align() - 1) & !(layout.align() - 1);
            let end = match start.checked_add(layout.size()) {
                Some(end) if end <= HEAP_SIZE => end,
                _ => return ptr::null_mut(),
            };
            match self
                .next
                .compare_exchange_weak(next, end, Ordering::Relaxed, Ordering::Relaxed)
            {
                Ok(_) => return self.heap.get().cast::<u8>().add(start),
                Err(current) => next = current,
            }
        }
    }

    unsafe fn dealloc(&self, _: *mut u8, _: Layout) {}
}

#[global_allocator]
static ALLOCATOR: BumpAllocator = BumpAllocator {
    heap: UnsafeCell::new([0; HEAP_SIZE]),
    next: AtomicUsize::new(0),
};
