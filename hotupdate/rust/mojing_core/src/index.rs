//! `_index.json`: per-file size + sha256 list stored in the root of every
//! full package and every active resource directory. It lets the client
//! verify the WHOLE directory before switching (no half-broken resources).

use std::{collections::BTreeSet, fs, path::Path};

use serde::{Deserialize, Serialize};

use crate::{
    fsutil::{walk_files, write_file_atomic},
    hash::{normalize_hex, sha256_file},
    pathsafe::join_safe,
    ErrorCode, IoCtx, MjError, MjResult, DIFF_FILE, INDEX_FILE,
};

pub const INDEX_FORMAT: u32 = 1;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FileEntry {
    pub path: String,
    pub size: u64,
    pub sha256: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ResIndex {
    pub format: u32,
    /// Opaque version label written by the CLI; the core never interprets it.
    pub version: String,
    pub file_count: u64,
    pub total_size: u64,
    pub files: Vec<FileEntry>,
}

/// Root-level metadata files that are not resources.
pub fn is_reserved(rel: &str) -> bool {
    rel == INDEX_FILE || rel == DIFF_FILE
}

/// Scan a directory and hash every resource file.
pub fn build_index(root: &Path, version: &str) -> MjResult<ResIndex> {
    let mut files = Vec::new();
    let mut total = 0u64;
    for e in walk_files(root)? {
        if is_reserved(&e.rel) {
            continue;
        }
        let sha256 = sha256_file(&e.abs)?;
        total += e.size;
        files.push(FileEntry {
            path: e.rel,
            size: e.size,
            sha256,
        });
    }
    Ok(ResIndex {
        format: INDEX_FORMAT,
        version: version.to_string(),
        file_count: files.len() as u64,
        total_size: total,
        files,
    })
}

pub fn read_index(path: &Path) -> MjResult<ResIndex> {
    let bytes = fs::read(path).ctx_path("read", path)?;
    let idx: ResIndex = serde_json::from_slice(&bytes).map_err(|e| {
        MjError::new(
            ErrorCode::IndexInvalid,
            format!("bad index {}: {e}", path.display()),
        )
    })?;
    validate_index(&idx)?;
    Ok(idx)
}

pub fn read_dir_index(dir: &Path) -> MjResult<ResIndex> {
    read_index(&dir.join(INDEX_FILE))
}

pub fn write_index(dir: &Path, idx: &ResIndex) -> MjResult<()> {
    let json = serde_json::to_vec_pretty(idx)
        .map_err(|e| MjError::new(ErrorCode::IndexInvalid, e.to_string()))?;
    write_file_atomic(&dir.join(INDEX_FILE), &json)
}

/// Structural checks: known format, safe unique paths, valid hashes, consistent totals.
pub fn validate_index(idx: &ResIndex) -> MjResult<()> {
    let bad = |m: String| MjError::new(ErrorCode::IndexInvalid, m);
    if idx.format != INDEX_FORMAT {
        return Err(bad(format!("unsupported index format {}", idx.format)));
    }
    if idx.file_count != idx.files.len() as u64 {
        return Err(bad("fileCount mismatch".into()));
    }
    let mut seen = BTreeSet::new();
    let mut total = 0u64;
    for f in &idx.files {
        crate::pathsafe::sanitize_relative(&f.path)?;
        if is_reserved(&f.path) {
            return Err(bad(format!("reserved name in index: {}", f.path)));
        }
        if !seen.insert(f.path.as_str()) {
            return Err(bad(format!("duplicate path {}", f.path)));
        }
        normalize_hex(&f.sha256)?;
        total = total.saturating_add(f.size);
    }
    if total != idx.total_size {
        return Err(bad("totalSize mismatch".into()));
    }
    Ok(())
}

/// Verify every file of `idx` inside `root` (size + sha256).
/// `strict = true` additionally rejects files that are not listed in the index.
pub fn verify_dir(root: &Path, idx: &ResIndex, strict: bool) -> MjResult<()> {
    validate_index(idx)?;
    for f in &idx.files {
        let p = join_safe(root, &f.path)?;
        let md = fs::metadata(&p).ctx_path("stat", &p)?;
        if !md.is_file() {
            return Err(MjError::new(
                ErrorCode::IndexInvalid,
                format!("not a file: {}", f.path),
            ));
        }
        if md.len() != f.size {
            return Err(MjError::new(
                ErrorCode::HashMismatch,
                format!("size mismatch {}: expected {}, got {}", f.path, f.size, md.len()),
            ));
        }
        let actual = sha256_file(&p)?;
        if actual != f.sha256.to_ascii_lowercase() {
            return Err(MjError::new(
                ErrorCode::HashMismatch,
                format!("sha256 mismatch {}", f.path),
            ));
        }
    }
    if strict {
        let listed: BTreeSet<&str> = idx.files.iter().map(|f| f.path.as_str()).collect();
        for e in walk_files(root)? {
            if !is_reserved(&e.rel) && !listed.contains(e.rel.as_str()) {
                return Err(MjError::new(
                    ErrorCode::IndexInvalid,
                    format!("unexpected file not in index: {}", e.rel),
                ));
            }
        }
    }
    Ok(())
}

/// Verify a directory against its own `_index.json` (strict).
pub fn verify_dir_self(root: &Path) -> MjResult<ResIndex> {
    let idx = read_dir_index(root)?;
    verify_dir(root, &idx, true)?;
    Ok(idx)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn build_write_verify_and_detect_tamper() {
        let d = tempfile::tempdir().unwrap();
        let r = d.path();
        fs::create_dir_all(r.join("a")).unwrap();
        fs::write(r.join("a/x.json"), b"{\"k\":1}").unwrap();
        fs::write(r.join("b.txt"), b"hello").unwrap();
        let idx = build_index(r, "2026.12.18.1").unwrap();
        assert_eq!(idx.file_count, 2);
        assert_eq!(idx.files[0].path, "a/x.json");
        write_index(r, &idx).unwrap();
        verify_dir_self(r).unwrap();

        fs::write(r.join("b.txt"), b"HELLO").unwrap();
        assert_eq!(verify_dir_self(r).unwrap_err().code, ErrorCode::HashMismatch);
        fs::write(r.join("b.txt"), b"hello").unwrap();

        fs::write(r.join("extra.bin"), b"x").unwrap();
        assert_eq!(verify_dir_self(r).unwrap_err().code, ErrorCode::IndexInvalid);
        verify_dir(r, &idx, false).unwrap();
    }

    #[test]
    fn rejects_malicious_index() {
        let idx = ResIndex {
            format: 1,
            version: "v".into(),
            file_count: 1,
            total_size: 1,
            files: vec![FileEntry {
                path: "../evil".into(),
                size: 1,
                sha256: "0".repeat(64),
            }],
        };
        assert_eq!(validate_index(&idx).unwrap_err().code, ErrorCode::PathTraversal);
    }
}
