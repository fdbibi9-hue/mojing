#!/usr/bin/env bash
# Build mojing_ffi as MojingFFI.xcframework (device arm64 + simulator arm64/x86_64).
# Run on macOS with Xcode installed.
#
# Prerequisites (once):
#   rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
#
# Usage: scripts/build_ffi_ios.sh [output_dir]   (default: build/ios)
# Then: drag MojingFFI.xcframework into ios/Runner (Frameworks, "Do Not Embed",
# it is a static library) and add to Runner > Build Settings > Other Linker Flags:
#   -force_load $(PROJECT_DIR)/MojingFFI.xcframework/ios-arm64/libmojing_ffi.a   (device)
# or simpler: keep symbols with `-Wl,-u,_mj_version -Wl,-u,_mj_commit_switch ...`
# (see docs/03-构建与集成.md). Dart loads it via DynamicLibrary.process().
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
RUST_DIR="$HERE/../rust"
OUT="${1:-$HERE/../build/ios}"
export IPHONEOS_DEPLOYMENT_TARGET=12.0

cd "$RUST_DIR"
for t in aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios; do
  cargo build --release -p mojing_ffi --target "$t"
done

mkdir -p "$OUT/sim"
lipo -create \
  target/aarch64-apple-ios-sim/release/libmojing_ffi.a \
  target/x86_64-apple-ios/release/libmojing_ffi.a \
  -output "$OUT/sim/libmojing_ffi.a"

rm -rf "$OUT/MojingFFI.xcframework"
xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/release/libmojing_ffi.a -headers mojing_ffi/include \
  -library "$OUT/sim/libmojing_ffi.a" -headers mojing_ffi/include \
  -output "$OUT/MojingFFI.xcframework"

echo "Created $OUT/MojingFFI.xcframework"
