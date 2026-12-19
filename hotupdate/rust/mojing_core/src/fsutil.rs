//! Small filesystem helpers. Symlinks are always rejected: resource trees are plain files.

use std::{
    fs::{self, File},
    io::Write,
    path::{Path, PathBuf},
};

use crate::{pathsafe::to_slash, ErrorCode, IoCtx, MjError, MjResult};

/// OS junk files ignored when scanning resource directories.
pub fn is_ignored_name(name: &str) -> bool {
    matches!(name, ".DS_Store" | "Thumbs.db" | "desktop.ini")
}

#[derive(Debug, Clone)]
pub struct WalkEntry {
    /// Forward-slash relative path, e.g. "img/logo.png".
    pub rel: String,
    pub abs: PathBuf,
    pub size: u64,
}

/// Recursively list regular files under `root`, sorted by relative path.
pub fn walk_files(root: &Path) -> MjResult<Vec<WalkEntry>> {
    let md = fs::metadata(root).ctx_path("stat", root)?;
    if !md.is_dir() {
        return Err(MjError::new(
            ErrorCode::InvalidArgument,
            format!("not a directory: {}", root.display()),
        ));
    }
    let mut out = Vec::new();
    walk(root, root, &mut out)?;
    out.sort_by(|a, b| a.rel.cmp(&b.rel));
    Ok(out)
}

fn walk(root: &Path, dir: &Path, out: &mut Vec<WalkEntry>) -> MjResult<()> {
    for entry in fs::read_dir(dir).ctx_path("read_dir", dir)? {
        let entry = entry.ctx_path("read_dir entry", dir)?;
        let path = entry.path();
        let name = entry.file_name().to_string_lossy().into_owned();
        if is_ignored_name(&name) {
            continue;
        }
        let md = fs::symlink_metadata(&path).ctx_path("lstat", &path)?;
        let ft = md.file_type();
        if ft.is_symlink() {
            return Err(MjError::new(
                ErrorCode::PathTraversal,
                format!("symlink not allowed: {}", path.display()),
            ));
        }
        if ft.is_dir() {
            walk(root, &path, out)?;
        } else if ft.is_file() {
            let rel = path.strip_prefix(root).map_err(|_| {
                MjError::new(
                    ErrorCode::PathTraversal,
                    format!("{} outside root", path.display()),
                )
            })?;
            out.push(WalkEntry {
                rel: to_slash(rel),
                abs: path.clone(),
                size: md.len(),
            });
        }
    }
    Ok(())
}

/// Copy a directory tree. `dst` must not exist yet.
pub fn copy_dir(src: &Path, dst: &Path) -> MjResult<()> {
    if dst.exists() {
        return Err(MjError::new(
            ErrorCode::AlreadyExists,
            format!("destination exists: {}", dst.display()),
        ));
    }
    fs::create_dir_all(dst).ctx_path("mkdir", dst)?;
    for e in walk_files(src)? {
        let target = dst.join(crate::pathsafe::sanitize_relative(&e.rel)?);
        ensure_parent(&target)?;
        fs::copy(&e.abs, &target).ctx_path("copy to", &target)?;
    }
    Ok(())
}

pub fn ensure_parent(path: &Path) -> MjResult<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).ctx_path("mkdir", parent)?;
    }
    Ok(())
}

pub fn remove_dir_if_exists(path: &Path) -> MjResult<()> {
    match fs::remove_dir_all(path) {
        Ok(()) => Ok(()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(e) => Err(MjError::io(e, format!("remove_dir_all {}", path.display()))),
    }
}

/// Crash-safe small file write: write tmp, fsync, rename over target.
pub fn write_file_atomic(path: &Path, data: &[u8]) -> MjResult<()> {
    ensure_parent(path)?;
    let tmp = path.with_extension("tmp-write");
    {
        let mut f = File::create(&tmp).ctx_path("create", &tmp)?;
        f.write_all(data).ctx_path("write", &tmp)?;
        f.sync_all().ctx_path("fsync", &tmp)?;
    }
    fs::rename(&tmp, path).ctx_path("rename to", path)?;
    Ok(())
}

pub fn now_millis() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}
