# Run every automated test on Windows: Rust unit tests, Dart unit tests and the
# Dart <-> Rust FFI end-to-end test.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1 [-Dart C:\path\dart.exe]
param([string]$Dart = 'dart')
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')

Push-Location (Join-Path $root 'rust')
try {
  cargo test --workspace
  if ($LASTEXITCODE -ne 0) { throw 'cargo test failed' }
  cargo build --release -p mojing_ffi -p mojing_cli
  if ($LASTEXITCODE -ne 0) { throw 'cargo build failed' }
} finally { Pop-Location }

$env:MOJING_FFI_LIB = Join-Path $root 'rust\target\release\mojing_ffi.dll'
$env:MOJING_CLI = Join-Path $root 'rust\target\release\mojing-res.exe'

Push-Location (Join-Path $root 'flutter\mojing_hot_update_core')
try {
  & $Dart pub get
  & $Dart analyze
  if ($LASTEXITCODE -ne 0) { throw 'dart analyze failed' }
  & $Dart test
  if ($LASTEXITCODE -ne 0) { throw 'dart test failed' }
} finally { Pop-Location }
