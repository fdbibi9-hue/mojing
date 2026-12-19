//! Disk space checks.

use std::path::Path;

use crate::{ErrorCode, IoCtx, MjError, MjResult};

/// Available bytes for an unprivileged user on the filesystem holding `path`.
/// Walks up to the nearest existing ancestor so it works before directories are created.
pub fn available_space(path: &Path) -> MjResult<u64> {
    let mut p = path;
    while !p.exists() {
        p = p.parent().ok_or_else(|| {
            MjError::new(ErrorCode::NotFound, format!("no existing ancestor for {}", path.display()))
        })?;
    }
    fs2::available_space(p).ctx_path("statvfs", p)
}

/// Fail with DISK_SPACE when less than `required` bytes are available.
pub fn ensure_space(path: &Path, required: u64) -> MjResult<u64> {
    let avail = available_space(path)?;
    if avail < required {
        return Err(MjError::new(
            ErrorCode::DiskSpace,
            format!("need {required} bytes, only {avail} available at {}", path.display()),
        ));
    }
    Ok(avail)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reports_space() {
        let d = tempfile::tempdir().unwrap();
        assert!(available_space(&d.path().join("not/yet/created")).unwrap() > 0);
        assert!(ensure_space(d.path(), 1).is_ok());
        assert_eq!(
            ensure_space(d.path(), u64::MAX).unwrap_err().code,
            ErrorCode::DiskSpace
        );
    }
}
