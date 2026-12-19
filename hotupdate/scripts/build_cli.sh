#!/usr/bin/env bash
# Build the packaging CLI `mojing-res`.
#   scripts/build_cli.sh            -> native release binary
#   scripts/build_cli.sh --linux    -> static Linux binary for the server
#                                      (needs: rustup target add x86_64-unknown-linux-musl)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE/../rust"

if [[ "${1:-}" == "--linux" ]]; then
  cargo build --release -p mojing_cli --target x86_64-unknown-linux-musl
  echo "Built: rust/target/x86_64-unknown-linux-musl/release/mojing-res"
else
  cargo build --release -p mojing_cli
  echo "Built: rust/target/release/mojing-res"
fi
