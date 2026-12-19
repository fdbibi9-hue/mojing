//! Cleanup tools: expired backups, trash, orphan staging, stale temp downloads.

use std::{
    fs,
    path::Path,
    time::{Duration, SystemTime},
};

use serde::{Deserialize, Serialize};

use crate::{
    fsutil::remove_dir_if_exists,
    switch::{list_backups, Layout},
    IoCtx, MjResult,
};

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct CleanResult {
    pub pruned_backups: Vec<String>,
    pub removed_entries: u64,
    pub freed_bytes: u64,
}

/// Keep only the newest `keep` backups. Returns removed backup names.
pub fn prune_backups(root: &Path, keep: u32) -> MjResult<Vec<String>> {
    let l = Layout::new(root);
    let mut removed = Vec::new();
    for b in list_backups(root)?.into_iter().skip(keep as usize) {
        remove_dir_if_exists(&l.backups().join(&b.name))?;
        removed.push(b.name);
    }
    Ok(removed)
}

fn dir_size(p: &Path) -> u64 {
    if p.is_file() {
        return fs::metadata(p).map(|m| m.len()).unwrap_or(0);
    }
    crate::fsutil::walk_files(p)
        .map(|v| v.iter().map(|e| e.size).sum())
        .unwrap_or(0)
}

/// Remove direct children of `dir` whose mtime is older than `max_age`.
/// `max_age = 0` removes everything.
pub fn clean_older_than(dir: &Path, max_age: Duration) -> MjResult<(u64, u64)> {
    let rd = match fs::read_dir(dir) {
        Ok(rd) => rd,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok((0, 0)),
        Err(e) => return Err(crate::MjError::io(e, format!("read_dir {}", dir.display()))),
    };
    let now = SystemTime::now();
    let (mut n, mut bytes) = (0u64, 0u64);
    for e in rd {
        let e = e.ctx_path("read_dir entry", dir)?;
        let p = e.path();
        let md = fs::symlink_metadata(&p).ctx_path("lstat", &p)?;
        let age = md
            .modified()
            .ok()
            .and_then(|m| now.duration_since(m).ok())
            .unwrap_or(Duration::MAX);
        if age < max_age {
            continue;
        }
        let size = dir_size(&p);
        let r = if md.is_dir() {
            remove_dir_if_exists(&p)
        } else {
            fs::remove_file(&p).ctx_path("remove", &p)
        };
        if r.is_ok() {
            n += 1;
            bytes += size;
        }
    }
    Ok((n, bytes))
}

/// Full housekeeping:
/// - prune backups beyond `keep_backups`
/// - empty `trash/`
/// - remove orphan `staging/` when no switch is pending
/// - remove files in `tmp_dir` older than `tmp_max_age_secs` (optional)
pub fn clean_all(
    root: &Path,
    keep_backups: u32,
    tmp_dir: Option<&Path>,
    tmp_max_age_secs: u64,
) -> MjResult<CleanResult> {
    let l = Layout::new(root);
    let mut res = CleanResult {
        pruned_backups: prune_backups(root, keep_backups)?,
        ..Default::default()
    };
    let (n, b) = clean_older_than(&l.trash(), Duration::ZERO)?;
    res.removed_entries += n;
    res.freed_bytes += b;
    if !l.journal().exists() && l.staging().exists() {
        res.freed_bytes += dir_size(&l.staging());
        remove_dir_if_exists(&l.staging())?;
        res.removed_entries += 1;
    }
    if let Some(t) = tmp_dir {
        let (n, b) = clean_older_than(t, Duration::from_secs(tmp_max_age_secs))?;
        res.removed_entries += n;
        res.freed_bytes += b;
    }
    Ok(res)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prunes_oldest_backups() {
        let d = tempfile::tempdir().unwrap();
        let root = d.path();
        for (i, v) in ["a", "b", "c", "d"].iter().enumerate() {
            fs::create_dir_all(root.join(format!("backups/{v}__{}", 100 + i))).unwrap();
        }
        let removed = prune_backups(root, 2).unwrap();
        assert_eq!(removed, vec!["b__101".to_string(), "a__100".to_string()]);
        let left: Vec<_> = list_backups(root).unwrap().into_iter().map(|b| b.version).collect();
        assert_eq!(left, vec!["d", "c"]);
    }

    #[test]
    fn clean_all_removes_trash_staging_tmp() {
        let d = tempfile::tempdir().unwrap();
        let root = d.path().join("r");
        let tmp = d.path().join("tmp");
        fs::create_dir_all(root.join("trash/x")).unwrap();
        fs::write(root.join("trash/x/f"), b"1234").unwrap();
        fs::create_dir_all(root.join("staging")).unwrap();
        fs::create_dir_all(&tmp).unwrap();
        fs::write(tmp.join("old.part"), b"12").unwrap();
        let r = clean_all(&root, 3, Some(&tmp), 0).unwrap();
        assert_eq!(r.removed_entries, 3);
        assert!(!root.join("staging").exists());
        assert!(!tmp.join("old.part").exists());
    }
}
