//! mojing_ffi: C ABI for the Mojing static-resource hot update.
//!
//! # Calling convention (identical for every `mj_*` function except `mj_version` / `mj_free_string`)
//!
//! ```c
//! int32_t mj_xxx(const char* arg..., char** out_json);
//! ```
//!
//! - All string arguments are NUL-terminated UTF-8. NULL pointers => `INVALID_ARGUMENT`.
//! - Return value: error code (`0` = OK, see `ErrorCode` / `mojing_ffi.h`).
//! - `out_json` (may be NULL if the caller does not care) receives a heap string that
//!   MUST be released with `mj_free_string`:
//!   - on success: a JSON result document (function specific, `{}` if nothing to return)
//!   - on failure: `{"code":N,"name":"HASH_MISMATCH","message":"..."}`
//! - No function ever unwinds across the FFI boundary: every body is wrapped in
//!   `catch_unwind` and panics are reported as `PANIC` (12).
//! - Functions are synchronous and blocking (IO heavy). Call them from a background
//!   isolate in Dart, never on the UI isolate.
//! - Functions are thread-safe with respect to themselves, but callers must not
//!   run two switch operations (`stage_*`, `commit`, `rollback`, `reset`) on the same
//!   root concurrently: the Dart update lock guarantees that.
//!
//! This library contains no business policy: no versions are compared, no network
//! is used. Dart decides WHAT to do, Rust only does it safely.

use std::{
    ffi::{c_char, CStr, CString},
    panic::{catch_unwind, AssertUnwindSafe},
    path::PathBuf,
    ptr,
};

use mojing_core::{
    clean, diff, disk, hash, index, switch,
    unzip::{self, UnzipLimits},
    ErrorCode, MjError, MjResult,
};
use serde_json::{json, Value};

const VERSION: &[u8] = concat!(env!("CARGO_PKG_VERSION"), "\0").as_bytes();

// ---------------------------------------------------------------------------
// plumbing
// ---------------------------------------------------------------------------

/// # Safety
/// `p` must be NULL or a valid NUL-terminated string.
unsafe fn arg_str<'a>(p: *const c_char, name: &str) -> MjResult<&'a str> {
    if p.is_null() {
        return Err(MjError::new(ErrorCode::InvalidArgument, format!("{name} is null")));
    }
    CStr::from_ptr(p)
        .to_str()
        .map_err(|_| MjError::new(ErrorCode::InvalidArgument, format!("{name} is not UTF-8")))
}

unsafe fn arg_path(p: *const c_char, name: &str) -> MjResult<PathBuf> {
    let s = arg_str(p, name)?;
    if s.trim().is_empty() {
        return Err(MjError::new(ErrorCode::InvalidArgument, format!("{name} is empty")));
    }
    Ok(PathBuf::from(s))
}

unsafe fn arg_opt_path(p: *const c_char) -> MjResult<Option<PathBuf>> {
    if p.is_null() {
        return Ok(None);
    }
    let s = arg_str(p, "path")?;
    Ok(if s.is_empty() { None } else { Some(PathBuf::from(s)) })
}

fn to_cstring(s: String) -> *mut c_char {
    // Interior NULs cannot appear in serde_json output, but stay defensive.
    CString::new(s.replace('\0', " "))
        .map(CString::into_raw)
        .unwrap_or(ptr::null_mut())
}

unsafe fn write_out(out: *mut *mut c_char, s: String) {
    if !out.is_null() {
        *out = to_cstring(s);
    }
}

fn error_json(e: &MjError) -> String {
    json!({"code": e.code.as_i32(), "name": e.code.name(), "message": e.message}).to_string()
}

/// Run `f`, convert result/panic into (code, json) and publish json via `out`.
unsafe fn run<F>(out: *mut *mut c_char, f: F) -> i32
where
    F: FnOnce() -> MjResult<Value>,
{
    if !out.is_null() {
        *out = ptr::null_mut();
    }
    let r = catch_unwind(AssertUnwindSafe(f));
    let (code, body) = match r {
        Ok(Ok(v)) => (0, v.to_string()),
        Ok(Err(e)) => (e.code.as_i32(), error_json(&e)),
        Err(p) => {
            let msg = p
                .downcast_ref::<&str>()
                .map(|s| s.to_string())
                .or_else(|| p.downcast_ref::<String>().cloned())
                .unwrap_or_else(|| "unknown panic".into());
            let e = MjError::new(ErrorCode::Panic, msg);
            (e.code.as_i32(), error_json(&e))
        }
    };
    write_out(out, body);
    code
}

fn to_value<T: serde::Serialize>(v: &T) -> MjResult<Value> {
    serde_json::to_value(v).map_err(|e| MjError::new(ErrorCode::Io, e.to_string()))
}

fn limits(max_total: u64, max_entry: u64, max_entries: u32) -> UnzipLimits {
    let d = UnzipLimits::default();
    UnzipLimits {
        max_total_bytes: if max_total == 0 { d.max_total_bytes } else { max_total },
        max_entry_bytes: if max_entry == 0 { d.max_entry_bytes } else { max_entry },
        max_entries: if max_entries == 0 { d.max_entries } else { max_entries },
        max_ratio: d.max_ratio,
    }
}

// ---------------------------------------------------------------------------
// exported API
// ---------------------------------------------------------------------------

/// Library version, static string, do NOT free.
#[no_mangle]
pub extern "C" fn mj_version() -> *const c_char {
    VERSION.as_ptr() as *const c_char
}

/// Free a string returned through `out_json`. NULL is accepted.
///
/// # Safety
/// `s` must come from this library and must not be freed twice.
#[no_mangle]
pub unsafe extern "C" fn mj_free_string(s: *mut c_char) {
    if !s.is_null() {
        drop(CString::from_raw(s));
    }
}

/// Streaming SHA-256 of a file. Success: `{"sha256":"<64 hex>","size":N}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_sha256_file(path: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let p = arg_path(path, "path")?;
        let sha = hash::sha256_file(&p)?;
        let size = std::fs::metadata(&p).map(|m| m.len()).unwrap_or(0);
        Ok(json!({"sha256": sha, "size": size}))
    })
}

/// SHA-256 of a UTF-8 string (used by Dart for rollout bucketing so that Dart
/// never implements hashing itself). Success: `{"sha256":"<64 hex>"}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_sha256_text(text: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let t = arg_str(text, "text")?;
        Ok(json!({"sha256": hash::sha256_bytes(t.as_bytes())}))
    })
}

/// Verify size (when `expected_size > 0`) and SHA-256 of a downloaded file.
/// Errors: NOT_FOUND, SIZE_LIMIT (size differs), HASH_MISMATCH, INVALID_ARGUMENT.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_verify_file(
    path: *const c_char,
    expected_sha256: *const c_char,
    expected_size: u64,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let p = arg_path(path, "path")?;
        let sha = arg_str(expected_sha256, "expected_sha256")?;
        if expected_size > 0 {
            let actual = std::fs::metadata(&p)
                .map_err(|e| MjError::io(e, format!("stat {}", p.display())))?
                .len();
            if actual != expected_size {
                return Err(MjError::new(
                    ErrorCode::SizeLimit,
                    format!("size mismatch: expected {expected_size}, got {actual}"),
                ));
            }
        }
        hash::verify_file_sha256(&p, sha)?;
        Ok(json!({"ok": true}))
    })
}

/// Safe unzip into a NEW directory `dest`. Limits of 0 use defaults
/// (512 MiB total, 128 MiB per entry, 20000 entries).
/// Success: `{"files":N,"bytes":N}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_unzip(
    zip_path: *const c_char,
    dest_dir: *const c_char,
    max_total_bytes: u64,
    max_entry_bytes: u64,
    max_entries: u32,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let z = arg_path(zip_path, "zip_path")?;
        let d = arg_path(dest_dir, "dest_dir")?;
        let s = unzip::safe_unzip(&z, &d, limits(max_total_bytes, max_entry_bytes, max_entries))?;
        Ok(json!({"files": s.files, "bytes": s.bytes}))
    })
}

/// Single file bspatch: `new = patch(old)`, result must match `expected_sha256`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_bspatch_file(
    old_path: *const c_char,
    patch_path: *const c_char,
    new_path: *const c_char,
    expected_sha256: *const c_char,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let o = arg_path(old_path, "old_path")?;
        let p = arg_path(patch_path, "patch_path")?;
        let n = arg_path(new_path, "new_path")?;
        let sha = arg_str(expected_sha256, "expected_sha256")?;
        diff::bspatch_file(&o, &p, &n, sha)?;
        Ok(json!({"ok": true}))
    })
}

/// Apply a diff package on `base_dir` into a NEW `out_dir` (fully verified).
/// Success: `{"version":"..","fileCount":N,"totalSize":N}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_apply_diff(
    base_dir: *const c_char,
    diff_zip: *const c_char,
    out_dir: *const c_char,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let b = arg_path(base_dir, "base_dir")?;
        let z = arg_path(diff_zip, "diff_zip")?;
        let o = arg_path(out_dir, "out_dir")?;
        let idx = diff::apply_diff(&b, &z, &o, UnzipLimits::default())?;
        Ok(json!({"version": idx.version, "fileCount": idx.file_count, "totalSize": idx.total_size}))
    })
}

/// Available bytes on the filesystem holding `path`. Success: `{"available":N}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_disk_available(path: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let p = arg_path(path, "path")?;
        Ok(json!({"available": disk::available_space(&p)?}))
    })
}

/// DISK_SPACE (9) when fewer than `required_bytes` are available.
/// Success: `{"available":N,"required":N}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_check_disk_space(
    path: *const c_char,
    required_bytes: u64,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let p = arg_path(path, "path")?;
        let avail = disk::ensure_space(&p, required_bytes)?;
        Ok(json!({"available": avail, "required": required_bytes}))
    })
}

/// Strictly verify a resource directory against its own `_index.json`.
/// Success: `{"version":"..","fileCount":N,"totalSize":N}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_verify_dir(dir: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let d = arg_path(dir, "dir")?;
        let idx = index::verify_dir_self(&d)?;
        Ok(json!({"version": idx.version, "fileCount": idx.file_count, "totalSize": idx.total_size}))
    })
}

/// Unzip a (hash-verified) FULL package into `<root>/staging` and strictly verify it.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_stage_full(
    root: *const c_char,
    zip_path: *const c_char,
    max_total_bytes: u64,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        let z = arg_path(zip_path, "zip_path")?;
        let idx = switch::stage_full(&r, &z, limits(max_total_bytes, 0, 0))?;
        Ok(json!({"version": idx.version, "fileCount": idx.file_count, "totalSize": idx.total_size}))
    })
}

/// Apply a (hash-verified) DIFF package on `<root>/active` into `<root>/staging`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_stage_diff(
    root: *const c_char,
    diff_zip: *const c_char,
    max_total_bytes: u64,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        let z = arg_path(diff_zip, "diff_zip")?;
        let idx = switch::stage_diff(&r, &z, limits(max_total_bytes, 0, 0))?;
        Ok(json!({"version": idx.version, "fileCount": idx.file_count, "totalSize": idx.total_size}))
    })
}

/// Atomically promote staging to active, backing up the old active and keeping at
/// most `max_backups` backups. Errors: ROLLED_BACK (old state restored) or
/// SWITCH_FAILED (critical, caller should `mj_reset_to_builtin`).
/// Success: `{"previousVersion":..,"currentVersion":..,"backup":..,"pruned":[..]}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_commit_switch(
    root: *const c_char,
    max_backups: u32,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        to_value(&switch::commit(&r, max_backups)?)
    })
}

/// Restore the newest valid backup into active. NOT_FOUND when none exists.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_rollback(root: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        to_value(&switch::rollback(&r)?)
    })
}

/// Finish/undo an interrupted switch (call at every app start before loading resources).
/// Success: `{"action":"none|completed|restored|cleared","currentVersion":..}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_recover(root: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        to_value(&switch::recover(&r)?)
    })
}

/// Remove active + staging so the app uses built-in assets only.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_reset_to_builtin(root: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        switch::reset_to_builtin(&r)?;
        Ok(json!({"ok": true}))
    })
}

/// Info about active resources and backups.
/// Success: `{"version":..,"fileCount":N,"totalSize":N,"backups":[..],"switchPending":bool}`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_active_info(root: *const c_char, out_json: *mut *mut c_char) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        to_value(&switch::active_info(&r)?)
    })
}

/// Housekeeping: prune backups beyond `keep_backups`, empty trash, drop orphan staging,
/// delete entries in `tmp_dir` (nullable) older than `tmp_max_age_secs`.
///
/// # Safety
/// Pointers must be valid per the module contract.
#[no_mangle]
pub unsafe extern "C" fn mj_clean(
    root: *const c_char,
    keep_backups: u32,
    tmp_dir: *const c_char,
    tmp_max_age_secs: u64,
    out_json: *mut *mut c_char,
) -> i32 {
    run(out_json, || {
        let r = arg_path(root, "root")?;
        let t = arg_opt_path(tmp_dir)?;
        to_value(&clean::clean_all(&r, keep_backups, t.as_deref(), tmp_max_age_secs)?)
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::Path;

    fn call<F: FnOnce(*mut *mut c_char) -> i32>(f: F) -> (i32, Value) {
        let mut out: *mut c_char = ptr::null_mut();
        let code = f(&mut out);
        assert!(!out.is_null());
        let s = unsafe { CStr::from_ptr(out) }.to_str().unwrap().to_string();
        unsafe { mj_free_string(out) };
        (code, serde_json::from_str(&s).unwrap())
    }

    fn c(s: &Path) -> CString {
        CString::new(s.to_str().unwrap()).unwrap()
    }

    #[test]
    fn null_and_bad_args_do_not_crash() {
        let (code, v) = call(|o| unsafe { mj_sha256_file(ptr::null(), o) });
        assert_eq!(code, ErrorCode::InvalidArgument.as_i32());
        assert_eq!(v["name"], "INVALID_ARGUMENT");
        unsafe { mj_free_string(ptr::null_mut()) };
        assert_eq!(unsafe { mj_sha256_file(ptr::null(), ptr::null_mut()) }, 1);
    }

    #[test]
    fn end_to_end_through_c_abi() {
        let d = tempfile::tempdir().unwrap();
        let src = d.path().join("src");
        std::fs::create_dir_all(&src).unwrap();
        std::fs::write(src.join("a.json"), b"{\"a\":1}").unwrap();
        let zip = d.path().join("p.zip");
        mojing_core::pack::pack_full(&src, "2026.12.18.1", &zip).unwrap();
        let sha = hash::sha256_file(&zip).unwrap();
        let size = std::fs::metadata(&zip).unwrap().len();

        let (zc, shac) = (c(&zip), CString::new(sha).unwrap());
        let (code, _) = call(|o| unsafe { mj_verify_file(zc.as_ptr(), shac.as_ptr(), size, o) });
        assert_eq!(code, 0);
        let bad = CString::new("0".repeat(64)).unwrap();
        let (code, v) = call(|o| unsafe { mj_verify_file(zc.as_ptr(), bad.as_ptr(), 0, o) });
        assert_eq!(code, ErrorCode::HashMismatch.as_i32());
        assert_eq!(v["name"], "HASH_MISMATCH");

        let root = c(&d.path().join("res"));
        let (code, v) = call(|o| unsafe { mj_stage_full(root.as_ptr(), zc.as_ptr(), 0, o) });
        assert_eq!(code, 0, "{v}");
        let (code, v) = call(|o| unsafe { mj_commit_switch(root.as_ptr(), 3, o) });
        assert_eq!(code, 0, "{v}");
        assert_eq!(v["currentVersion"], "2026.12.18.1");
        let (code, v) = call(|o| unsafe { mj_active_info(root.as_ptr(), o) });
        assert_eq!(code, 0);
        assert_eq!(v["fileCount"], 1);
        let (code, v) = call(|o| unsafe { mj_recover(root.as_ptr(), o) });
        assert_eq!((code, v["action"].as_str()), (0, Some("none")));
        let (code, _) = call(|o| unsafe { mj_check_disk_space(root.as_ptr(), u64::MAX, o) });
        assert_eq!(code, ErrorCode::DiskSpace.as_i32());
        let (code, _) = call(|o| unsafe { mj_clean(root.as_ptr(), 1, ptr::null(), 0, o) });
        assert_eq!(code, 0);
    }
}
