#!/usr/bin/env bash
# Builds the Rust engine for Android. Gradle calls this; it also runs by hand.
#   build_engine_android.sh <output jniLibs folder> <debug|release> <abi>...
set -euo pipefail
out="$1"; mode="$2"; shift 2
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/scripts/fetch_filament.sh"
targets=()
for abi in "$@"; do targets+=(-t "$abi"); done
# "debug" still optimises (see engine/Cargo.toml); only checks are added.
profile=(); [[ "$mode" == release ]] && profile=(--release)
cd "$root/engine"
# 29 = Android 10, the oldest supported version. 16 KB pages: required by Play.
# "defs": a missing symbol stops the build here and not the app on the phone.
flags="-C link-arg=-Wl,-z,max-page-size=16384 -C link-arg=-Wl,-z,defs"
export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="$flags"
export CARGO_TARGET_X86_64_LINUX_ANDROID_RUSTFLAGS="$flags"
# The NDK must be the one Filament was built with: both share one C++ library.
export ANDROID_NDK_HOME="${ANDROID_HOME:?}/ndk/$(cat "$root/scripts/ndk_version.txt")"
export ANDROID_NDK_ROOT="$ANDROID_NDK_HOME"
cargo ndk -P 29 "${targets[@]}" -o "$out" build --locked -p lokara_bridge "${profile[@]}"
