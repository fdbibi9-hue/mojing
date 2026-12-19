#!/usr/bin/env bash
# Run every automated test: Rust unit tests, Dart unit tests and the
# Dart <-> Rust FFI end-to-end test (real library + real CLI + local HTTP server).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HERE/.."

(cd "$ROOT/rust" && cargo test --workspace && cargo build --release -p mojing_ffi -p mojing_cli)

case "$(uname -s)" in
  Darwin) LIB="libmojing_ffi.dylib" ;;
  *)      LIB="libmojing_ffi.so" ;;
esac
export MOJING_FFI_LIB="$ROOT/rust/target/release/$LIB"
export MOJING_CLI="$ROOT/rust/target/release/mojing-res"

cd "$ROOT/flutter/mojing_hot_update_core"
dart pub get
dart analyze
dart test
