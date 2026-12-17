#!/usr/bin/env bash
# Guards the size of orchard's signer path (see "Keep the signing path small" in
# AGENTS.md). Builds the `no_std` signer probe in this directory for a Cortex-M
# target, in release mode with LTO, and fails if:
#
#   1. it links a symbol on the DENIED_SYMBOLS list (data that only
#      verification needs, which a signer must never pay for);
#   2. it links a read-only or writable data object larger than
#      LARGE_OBJECT_BYTES that is not on LARGE_OBJECT_ALLOWLIST, so a NEW
#      large table is caught whatever it is called;
#   3. its flash footprint (code, read-only data and initialized data) exceeds
#      FLASH_BUDGET_BYTES.
#
# Run it from anywhere: `.github/signer-probe/check.sh`. It needs the toolchain
# pinned in rust-toolchain.toml, its thumbv7em-none-eabihf target, and its
# llvm-tools component:
#
#   rustup target add thumbv7em-none-eabihf
#   rustup component add llvm-tools
#
# Updating the budget or the allowlist: if a change legitimately makes the
# signer larger, raise FLASH_BUDGET_BYTES (or extend LARGE_OBJECT_ALLOWLIST) in
# this file in the same PR, to the size the script reports plus a little
# headroom, and justify the increase in the PR description: what the signer
# now links, how many bytes it costs, and why it cannot stay off the signer
# path (for example behind a cargo feature). Lower the budget when a change
# makes the signer smaller, so the headroom does not grow unnoticed.

set -euo pipefail

# Hardware signers such as Keystone run on Cortex-M4F/M7 class chips.
readonly TARGET=thumbv7em-none-eabihf

# Flash budget in bytes for the probe image, as measured by `llvm-size`
# (text + data). Measured at 173616 bytes with Rust 1.88 when this check was
# added; the budget leaves about 6.4 KiB of headroom for ordinary changes while
# failing on any new table of the size of a precomputed curve-point table.
readonly FLASH_BUDGET_BYTES=180224

# A data object at least this large is a table, not incidental data.
readonly LARGE_OBJECT_BYTES=4096

# Large data objects a signer is expected to link. Each entry is a prefix of a
# demangled symbol name.
readonly LARGE_OBJECT_ALLOWLIST=(
  # The Sinsemilla S table (1024 Pallas points, 64 KiB), needed on the signer
  # path for note commitments and commit_ivk.
  'sinsemilla::sinsemilla_s::SINSEMILLA_S'
)

# Symbols a signer must never link: data reachable only from verification
# (`Bundle::binding_validating_key`, `BatchValidator`). Each entry is a prefix
# of a demangled symbol name.
readonly DENIED_SYMBOLS=(
  # The fixed-base table behind `ValueCommitment::derive_public`.
  'orchard::value::commitment_table::'
)

probe_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "${probe_dir}/../.." && pwd)
target_dir="${repo_root}/target/signer-probe"
cargo_home="${CARGO_HOME:-${HOME}/.cargo}"
elf="${target_dir}/${TARGET}/release/orchard-signer-probe"

# Run rustup and cargo from the repository root so that rust-toolchain.toml
# selects the pinned toolchain.
cd "${repo_root}"

sysroot=$(rustc --print sysroot)
host=$(rustc -vV | sed -n 's/^host: //p')
llvm_bin="${sysroot}/lib/rustlib/${host}/bin"
if [[ ! -x "${llvm_bin}/llvm-size" || ! -x "${llvm_bin}/llvm-nm" ]]; then
  echo "error: llvm-size or llvm-nm not found in ${llvm_bin}." >&2
  echo "Install them with: rustup component add llvm-tools" >&2
  exit 1
fi

# Build against the dependency versions orchard itself pins. The copied
# lockfile is gitignored.
cp "${repo_root}/Cargo.lock" "${probe_dir}/Cargo.lock"

# Panic locations embed source paths in the image; remap them so the size does
# not depend on where the repository and the cargo registry live.
export CARGO_TARGET_THUMBV7EM_NONE_EABIHF_RUSTFLAGS="--remap-path-prefix=${cargo_home}=/cargo --remap-path-prefix=${repo_root}=/orchard"

cargo build --release --target "${TARGET}" \
  --manifest-path "${probe_dir}/Cargo.toml" --target-dir "${target_dir}"

failures=0

read -r text data bss _ < <("${llvm_bin}/llvm-size" "${elf}" | tail -n 1)
flash=$((text + data))
echo "Signer probe (${TARGET}): text ${text} + data ${data} = ${flash} bytes" \
  "of flash (budget ${FLASH_BUDGET_BYTES}); bss ${bss} bytes."

# `llvm-nm --print-size` prints: address, size (hex), type, demangled name.
# Data object types: r/R read-only, d/D initialized writable.
symbols=$("${llvm_bin}/llvm-nm" --print-size --defined-only --demangle "${elf}")

for denied in "${DENIED_SYMBOLS[@]}"; do
  hits=$(awk -v p="${denied}" \
    '{ n = $4; for (i = 5; i <= NF; i++) n = n " " $i }
     index(n, p) == 1 { print "  " n }' <<<"${symbols}")
  if [[ -n "${hits}" ]]; then
    echo "error: the signer links verification-only data (${denied}):" >&2
    echo "${hits}" >&2
    echo "Reference it only from the verification path; see" \
      "\"Keep the signing path small\" in AGENTS.md." >&2
    failures=$((failures + 1))
  fi
done

large=$(awk -v min="${LARGE_OBJECT_BYTES}" \
  '$3 ~ /^[rRdD]$/ {
     size = 0; s = tolower($2)
     for (i = 1; i <= length(s); i++)
       size = size * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1
     n = $4; for (i = 5; i <= NF; i++) n = n " " $i
     if (size >= min) print size, n
   }' <<<"${symbols}")
while read -r size name; do
  [[ -z "${size}" ]] && continue
  # The probe's own input buffer is not orchard data.
  [[ "${name}" == orchard_signer_probe::* ]] && continue
  allowed=false
  for prefix in "${LARGE_OBJECT_ALLOWLIST[@]}"; do
    if [[ "${name}" == "${prefix}"* ]]; then
      allowed=true
    fi
  done
  if [[ "${allowed}" == true ]]; then
    echo "Allowed large object: ${name} (${size} bytes)."
  else
    echo "error: the signer links a new large data object: ${name}" \
      "(${size} bytes, limit ${LARGE_OBJECT_BYTES})." >&2
    echo "Keep it off the signer path, or add it to LARGE_OBJECT_ALLOWLIST" \
      "in ${probe_dir#"${repo_root}/"}/check.sh and justify it in the PR." >&2
    failures=$((failures + 1))
  fi
done <<<"${large}"

if ((flash > FLASH_BUDGET_BYTES)); then
  echo "error: the signer image is ${flash} bytes of flash, over the budget" \
    "of ${FLASH_BUDGET_BYTES} bytes by $((flash - FLASH_BUDGET_BYTES))." >&2
  echo "If the increase is intended, raise FLASH_BUDGET_BYTES in" \
    "${probe_dir#"${repo_root}/"}/check.sh and justify it in the PR" \
    "description (see the comment at the top of that file)." >&2
  failures=$((failures + 1))
fi

if ((failures > 0)); then
  exit 1
fi
echo "Signer size check passed."
