//! File-level differential packages built on bsdiff.
//!
//! A diff package is a zip containing:
//! - `_diff.json`  : `DiffManifest` (from/to version + ordered ops)
//! - `_index.json` : full index of the TARGET version (used for strict verification)
//! - `data/<n>`    : payloads (whole new files for `add`, bsdiff patches for `patch`)
//!
//! Unchanged files are not shipped; they are copied from the base directory.
//! After applying, the result directory is verified file by file against the
//! target index, so a wrong base / corrupted patch can never become active.

use std::{
    collections::BTreeMap,
    fs,
    io::Cursor,
    panic::{catch_unwind, AssertUnwindSafe},
    path::{Path, PathBuf},
};

use serde::{Deserialize, Serialize};

use crate::{
    fsutil::{copy_dir, ensure_parent, remove_dir_if_exists},
    hash::sha256_bytes,
    index::{build_index, read_index, verify_dir, write_index, ResIndex},
    pack::ZipOut,
    pathsafe::join_safe,
    unzip::{safe_unzip, UnzipLimits},
    ErrorCode, IoCtx, MjError, MjResult, DIFF_FILE, INDEX_FILE,
};

pub const DIFF_FORMAT: u32 = 1;
/// Files larger than this are shipped whole instead of patched (bsdiff is in-memory).
pub const MAX_PATCH_INPUT: u64 = 64 * 1024 * 1024;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "op", rename_all = "camelCase")]
pub enum DiffOp {
    #[serde(rename_all = "camelCase")]
    Add {
        path: String,
        size: u64,
        sha256: String,
        data: String,
    },
    #[serde(rename_all = "camelCase")]
    Patch {
        path: String,
        from_sha256: String,
        size: u64,
        sha256: String,
        data: String,
    },
    #[serde(rename_all = "camelCase")]
    Delete { path: String, from_sha256: String },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DiffManifest {
    pub format: u32,
    pub from_version: String,
    pub to_version: String,
    pub ops: Vec<DiffOp>,
}

#[derive(Debug, Clone, Default)]
pub struct DiffStats {
    pub added: u64,
    pub patched: u64,
    pub deleted: u64,
    pub unchanged: u64,
    pub zip_size: u64,
}

fn patch_err(m: impl Into<String>) -> MjError {
    MjError::new(ErrorCode::PatchFailed, m)
}

/// Size of `data` after deflate (what it will roughly cost inside the zip).
fn deflated_len(data: &[u8]) -> u64 {
    use std::io::Write;
    let mut enc = flate2::write::DeflateEncoder::new(Vec::new(), flate2::Compression::default());
    if enc.write_all(data).is_err() {
        return data.len() as u64;
    }
    enc.finish().map(|v| v.len() as u64).unwrap_or(data.len() as u64)
}

/// bsdiff of two buffers. Panics inside the algorithm are converted to errors.
pub fn bsdiff_bytes(old: &[u8], new: &[u8]) -> MjResult<Vec<u8>> {
    let r = catch_unwind(AssertUnwindSafe(|| {
        let mut out = Vec::new();
        bsdiff::diff(old, new, &mut out).map(|_| out)
    }));
    match r {
        Ok(Ok(p)) => Ok(p),
        Ok(Err(e)) => Err(patch_err(format!("bsdiff: {e}"))),
        Err(_) => Err(patch_err("bsdiff panicked")),
    }
}

/// bspatch of a buffer. A malformed patch yields PATCH_FAILED, never a crash.
pub fn bspatch_bytes(old: &[u8], patch: &[u8]) -> MjResult<Vec<u8>> {
    let r = catch_unwind(AssertUnwindSafe(|| {
        let mut out = Vec::new();
        let mut cur = Cursor::new(patch);
        bsdiff::patch(old, &mut cur, &mut out).map(|_| out)
    }));
    match r {
        Ok(Ok(v)) => Ok(v),
        Ok(Err(e)) => Err(patch_err(format!("bspatch: {e}"))),
        Err(_) => Err(patch_err("bspatch panicked (malformed patch)")),
    }
}

/// Patch a single file: `new_path = bspatch(old_path, patch_path)`, checked against `expected_sha256`.
pub fn bspatch_file(
    old_path: &Path,
    patch_path: &Path,
    new_path: &Path,
    expected_sha256: &str,
) -> MjResult<()> {
    let expected = crate::hash::normalize_hex(expected_sha256)?;
    let old = fs::read(old_path).ctx_path("read", old_path)?;
    let patch = fs::read(patch_path).ctx_path("read", patch_path)?;
    let new = bspatch_bytes(&old, &patch)?;
    let actual = sha256_bytes(&new);
    if actual != expected {
        return Err(MjError::new(
            ErrorCode::HashMismatch,
            format!("patched result sha256 {actual} != expected {expected}"),
        ));
    }
    crate::fsutil::write_file_atomic(new_path, &new)
}

/// Generate a diff package turning `old_dir` (version `from`) into `new_dir` (version `to`).
pub fn generate_diff(
    old_dir: &Path,
    new_dir: &Path,
    from: &str,
    to: &str,
    out_zip: &Path,
) -> MjResult<DiffStats> {
    let old_idx = build_index(old_dir, from)?;
    let new_idx = build_index(new_dir, to)?;
    let old_map: BTreeMap<&str, &crate::index::FileEntry> =
        old_idx.files.iter().map(|f| (f.path.as_str(), f)).collect();
    let new_map: BTreeMap<&str, &crate::index::FileEntry> =
        new_idx.files.iter().map(|f| (f.path.as_str(), f)).collect();

    let mut z = ZipOut::create(out_zip)?;
    let mut ops = Vec::new();
    let mut stats = DiffStats::default();
    let mut n = 0usize;

    for nf in &new_idx.files {
        let new_abs = join_safe(new_dir, &nf.path)?;
        match old_map.get(nf.path.as_str()) {
            Some(of) if of.sha256 == nf.sha256 => stats.unchanged += 1,
            Some(of) if of.size <= MAX_PATCH_INPUT && nf.size <= MAX_PATCH_INPUT => {
                let old_bytes = fs::read(join_safe(old_dir, &of.path)?).ctx(format!("read old {}", of.path))?;
                let new_bytes = fs::read(&new_abs).ctx_path("read", &new_abs)?;
                let patch = bsdiff_bytes(&old_bytes, &new_bytes)?;
                let data = format!("data/{n}");
                n += 1;
                // Raw bsdiff output is mostly zeros and is deflated inside the zip, so
                // compare deflated sizes. A patch saving < 10% buys nothing: ship the file.
                if deflated_len(&patch) < deflated_len(&new_bytes).saturating_mul(9) / 10 {
                    z.add_bytes(&data, &patch)?;
                    ops.push(DiffOp::Patch {
                        path: nf.path.clone(),
                        from_sha256: of.sha256.clone(),
                        size: nf.size,
                        sha256: nf.sha256.clone(),
                        data,
                    });
                    stats.patched += 1;
                } else {
                    z.add_bytes(&data, &new_bytes)?;
                    ops.push(DiffOp::Add {
                        path: nf.path.clone(),
                        size: nf.size,
                        sha256: nf.sha256.clone(),
                        data,
                    });
                    stats.added += 1;
                }
            }
            _ => {
                let data = format!("data/{n}");
                n += 1;
                z.add_file(&data, &new_abs)?;
                ops.push(DiffOp::Add {
                    path: nf.path.clone(),
                    size: nf.size,
                    sha256: nf.sha256.clone(),
                    data,
                });
                stats.added += 1;
            }
        }
    }
    for of in &old_idx.files {
        if !new_map.contains_key(of.path.as_str()) {
            ops.push(DiffOp::Delete {
                path: of.path.clone(),
                from_sha256: of.sha256.clone(),
            });
            stats.deleted += 1;
        }
    }

    let manifest = DiffManifest {
        format: DIFF_FORMAT,
        from_version: from.to_string(),
        to_version: to.to_string(),
        ops,
    };
    let mj = serde_json::to_vec_pretty(&manifest).map_err(|e| patch_err(e.to_string()))?;
    let ij = serde_json::to_vec_pretty(&new_idx).map_err(|e| patch_err(e.to_string()))?;
    z.add_bytes(DIFF_FILE, &mj)?;
    z.add_bytes(INDEX_FILE, &ij)?;
    stats.zip_size = z.finish()?;
    Ok(stats)
}

fn read_diff_manifest(path: &Path) -> MjResult<DiffManifest> {
    let bytes = fs::read(path).ctx_path("read", path)?;
    let m: DiffManifest = serde_json::from_slice(&bytes)
        .map_err(|e| MjError::new(ErrorCode::IndexInvalid, format!("bad _diff.json: {e}")))?;
    if m.format != DIFF_FORMAT {
        return Err(MjError::new(
            ErrorCode::IndexInvalid,
            format!("unsupported diff format {}", m.format),
        ));
    }
    Ok(m)
}

/// Apply diff package `diff_zip` on `base_dir`, producing a fully verified `out_dir`.
/// `base_dir` is never modified. On error `out_dir` is removed.
pub fn apply_diff(
    base_dir: &Path,
    diff_zip: &Path,
    out_dir: &Path,
    limits: UnzipLimits,
) -> MjResult<ResIndex> {
    let work = PathBuf::from(format!("{}.diffpkg", out_dir.display()));
    remove_dir_if_exists(&work)?;
    remove_dir_if_exists(out_dir)?;
    let r = apply_inner(base_dir, diff_zip, out_dir, &work, limits);
    let _ = remove_dir_if_exists(&work);
    if r.is_err() {
        let _ = remove_dir_if_exists(out_dir);
    }
    r
}

fn apply_inner(
    base_dir: &Path,
    diff_zip: &Path,
    out_dir: &Path,
    work: &Path,
    limits: UnzipLimits,
) -> MjResult<ResIndex> {
    safe_unzip(diff_zip, work, limits)?;
    let manifest = read_diff_manifest(&work.join(DIFF_FILE))?;
    let target = read_index(&work.join(INDEX_FILE))?;
    if target.version != manifest.to_version {
        return Err(patch_err("diff target index version mismatch"));
    }

    // The base must be exactly the version this diff was built from, and intact.
    let base = read_index(&base_dir.join(INDEX_FILE))?;
    if base.version != manifest.from_version {
        return Err(patch_err(format!(
            "base version {} does not match diff fromVersion {}",
            base.version, manifest.from_version
        )));
    }
    verify_dir(base_dir, &base, false)?;

    copy_dir(base_dir, out_dir)?;
    let _ = fs::remove_file(out_dir.join(INDEX_FILE));

    for op in &manifest.ops {
        match op {
            DiffOp::Add { path, data, .. } => {
                let src = join_safe(work, data)?;
                let dst = join_safe(out_dir, path)?;
                ensure_parent(&dst)?;
                fs::copy(&src, &dst).ctx_path("copy to", &dst)?;
            }
            DiffOp::Patch {
                path,
                from_sha256,
                sha256,
                data,
                ..
            } => {
                let dst = join_safe(out_dir, path)?;
                let old = fs::read(&dst).ctx_path("read base", &dst)?;
                if sha256_bytes(&old) != from_sha256.to_ascii_lowercase() {
                    return Err(patch_err(format!("base file {path} does not match patch source")));
                }
                let patch = fs::read(join_safe(work, data)?).ctx(format!("read patch {data}"))?;
                let new = bspatch_bytes(&old, &patch)?;
                if sha256_bytes(&new) != sha256.to_ascii_lowercase() {
                    return Err(MjError::new(
                        ErrorCode::HashMismatch,
                        format!("patched {path} sha256 mismatch"),
                    ));
                }
                fs::write(&dst, &new).ctx_path("write", &dst)?;
            }
            DiffOp::Delete { path, .. } => {
                let dst = join_safe(out_dir, path)?;
                match fs::remove_file(&dst) {
                    Ok(()) => {}
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                    Err(e) => return Err(MjError::io(e, format!("delete {path}"))),
                }
            }
        }
    }

    write_index(out_dir, &target)?;
    verify_dir(out_dir, &target, true)?;
    Ok(target)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::index::write_index;

    fn mk(dir: &Path, files: &[(&str, &[u8])], version: &str) {
        for (p, d) in files {
            let f = dir.join(p);
            fs::create_dir_all(f.parent().unwrap()).unwrap();
            fs::write(f, d).unwrap();
        }
        let idx = build_index(dir, version).unwrap();
        write_index(dir, &idx).unwrap();
    }

    #[test]
    fn diff_roundtrip() {
        let d = tempfile::tempdir().unwrap();
        let (old, new) = (d.path().join("old"), d.path().join("new"));
        let big_old: Vec<u8> = (0..50_000u32).map(|i| (i % 97) as u8).collect();
        let mut big_new = big_old.clone();
        big_new[100] = 7;
        big_new.extend_from_slice(b"tail");
        mk(&old, &[("same.txt", b"same"), ("big.bin", &big_old), ("gone.txt", b"bye")], "1");
        mk(&new, &[("same.txt", b"same"), ("big.bin", &big_new), ("n/new.json", b"{}")], "2");

        let zp = d.path().join("p.zip");
        let st = generate_diff(&old, &new, "1", "2", &zp).unwrap();
        assert_eq!((st.unchanged, st.patched, st.added, st.deleted), (1, 1, 1, 1));

        let out = d.path().join("out");
        let idx = apply_diff(&old, &zp, &out, UnzipLimits::default()).unwrap();
        assert_eq!(idx.version, "2");
        assert_eq!(fs::read(out.join("big.bin")).unwrap(), big_new);
        assert!(!out.join("gone.txt").exists());
        crate::index::verify_dir_self(&out).unwrap();
        // base untouched
        crate::index::verify_dir_self(&old).unwrap();
    }

    #[test]
    fn wrong_base_is_rejected() {
        let d = tempfile::tempdir().unwrap();
        let (old, new, other) = (d.path().join("o"), d.path().join("n"), d.path().join("x"));
        mk(&old, &[("a.txt", b"aaaa")], "1");
        mk(&new, &[("a.txt", b"aaab")], "2");
        mk(&other, &[("a.txt", b"zzzz")], "9");
        let zp = d.path().join("p.zip");
        generate_diff(&old, &new, "1", "2", &zp).unwrap();
        let out = d.path().join("out");
        let e = apply_diff(&other, &zp, &out, UnzipLimits::default()).unwrap_err();
        assert_eq!(e.code, ErrorCode::PatchFailed);
        assert!(!out.exists());
    }

    #[test]
    fn malformed_patch_does_not_crash() {
        let e = bspatch_bytes(b"hello", b"garbage patch").unwrap_err();
        assert_eq!(e.code, ErrorCode::PatchFailed);
    }
}
