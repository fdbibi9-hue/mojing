# Build mojing_ffi for Android on Windows and copy .so files into the Flutter app.
# Prerequisites:
#   rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
#   cargo install cargo-ndk
#   $env:ANDROID_NDK_HOME = "C:\dev\android-sdk\ndk\<version>"
# Usage: powershell -File scripts\build_ffi_android.ps1 -AppDir C:\path\to\app-src [-WithX86]
param(
  [Parameter(Mandatory = $true)][string]$AppDir,
  [switch]$WithX86
)
$ErrorActionPreference = 'Stop'
if (-not $env:ANDROID_NDK_HOME) { throw 'ANDROID_NDK_HOME is not set' }
$rust = Join-Path $PSScriptRoot '..\rust'
$jni = Join-Path (Resolve-Path $AppDir) 'android\app\src\main\jniLibs'
$targets = @('-t', 'arm64-v8a', '-t', 'armeabi-v7a')
if ($WithX86) { $targets += @('-t', 'x86_64') }
Push-Location $rust
try {
  cargo ndk @targets --platform 24 -o $jni build --release -p mojing_ffi
  if ($LASTEXITCODE -ne 0) { throw "cargo ndk failed: $LASTEXITCODE" }
} finally { Pop-Location }
Get-ChildItem -Recurse -Filter libmojing_ffi.so $jni | Select-Object FullName, Length
