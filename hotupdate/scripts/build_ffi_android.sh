#!/usr/bin/env bash
# Build mojing_ffi for Android (arm64-v8a, armeabi-v7a [, x86_64 for emulator])
# and copy libmojing_ffi.so into the Flutter app's jniLibs.
#
# Prerequisites (once):
#   rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
#   cargo install cargo-ndk
#   export ANDROID_NDK_HOME=$ANDROID_HOME/ndk/<version>   # NDK r25+ recommended
#
# Usage: scripts/build_ffi_android.sh <flutter_app_dir> [--with-x86_64]
set -euo pipefail

APP_DIR="${1:?usage: build_ffi_android.sh <flutter_app_dir> [--with-x86_64]}"
HERE="$(cd "$(dirname "$0")" && pwd)"
RUST_DIR="$HERE/../rust"
JNI_DIR="$(cd "$APP_DIR" && pwd)/android/app/src/main/jniLibs"

TARGETS=(-t arm64-v8a -t armeabi-v7a)
if [[ "${2:-}" == "--with-x86_64" ]]; then
  TARGETS+=(-t x86_64)
fi

: "${ANDROID_NDK_HOME:?ANDROID_NDK_HOME must point to the Android NDK}"

cd "$RUST_DIR"
# --platform 24 == Android 7.0, matches the app's minSdk.
cargo ndk "${TARGETS[@]}" --platform 24 -o "$JNI_DIR" build --release -p mojing_ffi

echo "Built:"
find "$JNI_DIR" -name 'libmojing_ffi.so' -exec ls -l {} \;
