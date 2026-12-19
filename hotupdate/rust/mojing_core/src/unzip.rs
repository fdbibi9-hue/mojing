//! Safe zip extraction:
//! - path traversal protection (`..`, absolute, drive prefix, symlink entries)
//! - zip bomb protection (entry count, per-entry size, total size, compression ratio)
//! - limits are enforced on ACTUAL decompressed bytes, not only declared sizes
//! - CRC is verified by the zip reader; corrupted data => ZIP_CORRUPT
//! - on any failure the partially extracted destination is removed

use std::{
    fs::{self, File},
    io::{self, BufReader, Read, Write},
    path::Path,
};

use zip::ZipArchive;

use crate::{
    fsutil::{ensure_parent, remove_dir_if_exists},
    pathsafe::join_safe,
    ErrorCode, IoCtx, MjError, MjResult,
};

#[derive(Debug, Clone, Copy)]
pub struct UnzipLimits {
    pub max_total_bytes: u64,
    pub max_entry_bytes: u64,
    pub max_entries: u32,
    /// Max allowed uncompressed/compressed ratio for entries larger than 1 MiB.
    pub max_ratio: u64,
}

impl Default for UnzipLimits {
    fn default() -> Self {
        Self {
            max_total_bytes: 512 * 1024 * 1024,
            max_entry_bytes: 128 * 1024 * 1024,
            max_entries: 20_000,
            max_ratio: 200,
        }
    }
}

#[derive(Debug, Clone, Copy, Default)]
pub struct UnzipStats {
    pub files: u64,
    pub bytes: u64,
}

const S_IFMT: u32 = 0o170000;
const S_IFLNK: u32 = 0o120000;

fn limit(msg: String) -> MjError {
    MjError::new(ErrorCode::SizeLimit, msg)
}

/// Extract `zip_path` into `dest`. `dest` must not exist (a fresh staging dir).
pub fn safe_unzip(zip_path: &Path, dest: &Path, limits: UnzipLimits) -> MjResult<UnzipStats> {
    if dest.exists() {
        return Err(MjError::new(
            ErrorCode::AlreadyExists,
            format!("unzip destination exists: {}", dest.display()),
        ));
    }
    let result = extract_inner(zip_path, dest, limits);
    if result.is_err() {
        let _ = remove_dir_if_exists(dest);
    }
    result
}

fn extract_inner(zip_path: &Path, dest: &Path, limits: UnzipLimits) -> MjResult<UnzipStats> {
    let file = File::open(zip_path).ctx_path("open", zip_path)?;
    let mut archive = ZipArchive::new(BufReader::new(file)).map_err(|e| {
        MjError::new(
            ErrorCode::ZipCorrupt,
            format!("open zip {}: {e}", zip_path.display()),
        )
    })?;

    if archive.len() as u64 > limits.max_entries as u64 {
        return Err(limit(format!(
            "too many entries: {} > {}",
            archive.len(),
            limits.max_entries
        )));
    }

    // Pass 1: validate names and declared sizes before touching the disk.
    let mut declared_total = 0u64;
    for i in 0..archive.len() {
        let entry = archive
            .by_index_raw(i)
            .map_err(|e| MjError::new(ErrorCode::ZipCorrupt, format!("entry {i}: {e}")))?;
        let name = entry.name().to_string();
        if entry.enclosed_name().is_none() {
            return Err(MjError::new(
                ErrorCode::PathTraversal,
                format!("unsafe entry name {name:?}"),
            ));
        }
        join_safe(dest, &name)?;
        if let Some(mode) = entry.unix_mode() {
            if mode & S_IFMT == S_IFLNK {
                return Err(MjError::new(
                    ErrorCode::PathTraversal,
                    format!("symlink entry not allowed: {name:?}"),
                ));
            }
        }
        if entry.is_dir() {
            continue;
        }
        let size = entry.size();
        if size > limits.max_entry_bytes {
            return Err(limit(format!("entry {name:?} too large: {size}")));
        }
        let csize = entry.compressed_size().max(1);
        if size > 1024 * 1024 && size / csize > limits.max_ratio {
            return Err(limit(format!(
                "entry {name:?} compression ratio {} exceeds {}",
                size / csize,
                limits.max_ratio
            )));
        }
        declared_total = declared_total.saturating_add(size);
        if declared_total > limits.max_total_bytes {
            return Err(limit(format!("total uncompressed size exceeds {}", limits.max_total_bytes)));
        }
    }

    // Pass 2: extract, counting real bytes (declared sizes may lie).
    fs::create_dir_all(dest).ctx_path("mkdir", dest)?;
    let mut stats = UnzipStats::default();
    for i in 0..archive.len() {
        let mut entry = archive
            .by_index(i)
            .map_err(|e| MjError::new(ErrorCode::ZipCorrupt, format!("entry {i}: {e}")))?;
        let name = entry.name().to_string();
        let target = join_safe(dest, &name)?;
        if entry.is_dir() {
            fs::create_dir_all(&target).ctx_path("mkdir", &target)?;
            continue;
        }
        ensure_parent(&target)?;
        let mut out = File::create(&target).ctx_path("create", &target)?;
        let remaining_total = limits.max_total_bytes.saturating_sub(stats.bytes);
        let cap = limits.max_entry_bytes.min(remaining_total);
        let written = match copy_capped(&mut entry, &mut out, cap) {
            Ok(n) => n,
            Err(CopyError::Cap) => {
                return Err(limit(format!(
                    "entry {name:?} exceeds size limit while extracting"
                )))
            }
            Err(CopyError::Read(e)) => {
                return Err(MjError::new(
                    ErrorCode::ZipCorrupt,
                    format!("corrupted entry {name:?}: {e}"),
                ))
            }
            Err(CopyError::Write(e)) => return Err(MjError::io(e, format!("write {}", target.display()))),
        };
        out.sync_all().ctx_path("fsync", &target)?;
        stats.bytes += written;
        stats.files += 1;
    }
    Ok(stats)
}

enum CopyError {
    Cap,
    Read(io::Error),
    Write(io::Error),
}

/// Copy at most `cap` bytes. Read errors (CRC / inflate failures) are reported
/// separately from write errors (disk full / permission).
fn copy_capped<R: Read, W: Write>(r: &mut R, w: &mut W, cap: u64) -> Result<u64, CopyError> {
    let mut buf = vec![0u8; 64 * 1024];
    let mut total = 0u64;
    loop {
        let n = match r.read(&mut buf) {
            Ok(n) => n,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(CopyError::Read(e)),
        };
        if n == 0 {
            return Ok(total);
        }
        total += n as u64;
        if total > cap {
            return Err(CopyError::Cap);
        }
        w.write_all(&buf[..n]).map_err(CopyError::Write)?;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::pack::ZipOut;
    use zip::write::SimpleFileOptions;

    fn raw_zip(path: &Path, entries: &[(&str, &[u8])]) {
        let f = File::create(path).unwrap();
        let mut z = zip::ZipWriter::new(f);
        for (n, d) in entries {
            z.start_file(n.to_string(), SimpleFileOptions::default()).unwrap();
            z.write_all(d).unwrap();
        }
        z.finish().unwrap();
    }

    #[test]
    fn extracts_normal_zip() {
        let d = tempfile::tempdir().unwrap();
        let zp = d.path().join("a.zip");
        let mut z = ZipOut::create(&zp).unwrap();
        z.add_bytes("x/y.txt", b"hello").unwrap();
        z.add_bytes("z.json", b"{}").unwrap();
        z.finish().unwrap();
        let out = d.path().join("out");
        let s = safe_unzip(&zp, &out, UnzipLimits::default()).unwrap();
        assert_eq!(s.files, 2);
        assert_eq!(fs::read(out.join("x/y.txt")).unwrap(), b"hello");
    }

    #[test]
    fn rejects_path_traversal_and_cleans_up() {
        let d = tempfile::tempdir().unwrap();
        let zp = d.path().join("evil.zip");
        raw_zip(&zp, &[("ok.txt", b"1"), ("../evil.txt", b"2")]);
        let out = d.path().join("out");
        let e = safe_unzip(&zp, &out, UnzipLimits::default()).unwrap_err();
        assert_eq!(e.code, ErrorCode::PathTraversal);
        assert!(!out.exists());
        assert!(!d.path().join("evil.txt").exists());
    }

    #[test]
    fn rejects_zip_bomb() {
        let d = tempfile::tempdir().unwrap();
        let zp = d.path().join("bomb.zip");
        let zeros = vec![0u8; 4 * 1024 * 1024];
        let f = File::create(&zp).unwrap();
        let mut z = zip::ZipWriter::new(f);
        z.start_file(
            "zeros.bin",
            SimpleFileOptions::default().compression_method(zip::CompressionMethod::Deflated),
        )
        .unwrap();
        z.write_all(&zeros).unwrap();
        z.finish().unwrap();
        let out = d.path().join("out");
        let e = safe_unzip(&zp, &out, UnzipLimits::default()).unwrap_err();
        assert_eq!(e.code, ErrorCode::SizeLimit);
        let small = UnzipLimits {
            max_entry_bytes: 1024,
            ..UnzipLimits::default()
        };
        let e = safe_unzip(&zp, &out, small).unwrap_err();
        assert_eq!(e.code, ErrorCode::SizeLimit);
        assert!(!out.exists());
    }

    #[test]
    fn rejects_corrupted_zip() {
        let d = tempfile::tempdir().unwrap();
        let zp = d.path().join("bad.zip");
        fs::write(&zp, b"PK\x03\x04 definitely not a zip").unwrap();
        let e = safe_unzip(&zp, &d.path().join("o"), UnzipLimits::default()).unwrap_err();
        assert_eq!(e.code, ErrorCode::ZipCorrupt);
    }
}
