//! Atomic directory switch with automatic rollback.
//!
//! Layout under the hot-update root (all on the SAME filesystem, so `rename` is atomic):
//!
//! ```text
//! <root>/active/                  currently effective resources (+ _index.json)
//! <root>/staging/                 new version being prepared (unzipped / patched)
//! <root>/backups/<ver>__<millis>/ previous active versions, newest = highest millis
//! <root>/trash/                   directories waiting for deletion
//! <root>/switch.journal.json      exists only while a switch is in flight
//! ```
//!
//! Switch protocol:
//! 1. strict-verify `staging` against its own index
//! 2. write journal (fsync)
//! 3. rename `active` -> `backups/<old>__<ts>`
//! 4. rename `staging` -> `active`
//! 5. verify `active` index; remove journal; prune old backups
//!
//! Any failure in 3-5 restores the backup into `active`. If the process dies
//! between steps, `recover()` (called on next start) finishes or undoes the switch
//! using the journal. Resources are therefore never left half-switched.

use std::{
    fs,
    path::{Path, PathBuf},
};

use serde::{Deserialize, Serialize};

use crate::{
    diff::apply_diff,
    fsutil::{now_millis, remove_dir_if_exists, write_file_atomic},
    index::{read_dir_index, verify_dir_self, ResIndex},
    unzip::{safe_unzip, UnzipLimits},
    ErrorCode, IoCtx, MjError, MjResult,
};

pub const ACTIVE: &str = "active";
pub const STAGING: &str = "staging";
pub const BACKUPS: &str = "backups";
pub const TRASH: &str = "trash";
pub const JOURNAL: &str = "switch.journal.json";

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Journal {
    pub new_version: String,
    pub old_version: Option<String>,
    pub backup: Option<String>,
    pub started_at: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct SwitchResult {
    pub previous_version: Option<String>,
    pub current_version: Option<String>,
    pub backup: Option<String>,
    pub pruned: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct RecoverResult {
    /// "none" | "completed" | "restored" | "cleared"
    pub action: String,
    pub current_version: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct BackupInfo {
    pub name: String,
    pub version: String,
    pub created_at: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct ActiveInfo {
    pub version: Option<String>,
    pub file_count: u64,
    pub total_size: u64,
    pub backups: Vec<BackupInfo>,
    pub switch_pending: bool,
}

pub struct Layout {
    pub root: PathBuf,
}

impl Layout {
    pub fn new(root: &Path) -> Self {
        Self {
            root: root.to_path_buf(),
        }
    }
    pub fn active(&self) -> PathBuf {
        self.root.join(ACTIVE)
    }
    pub fn staging(&self) -> PathBuf {
        self.root.join(STAGING)
    }
    pub fn backups(&self) -> PathBuf {
        self.root.join(BACKUPS)
    }
    pub fn trash(&self) -> PathBuf {
        self.root.join(TRASH)
    }
    pub fn journal(&self) -> PathBuf {
        self.root.join(JOURNAL)
    }
}

fn sanitize_name(v: &str) -> String {
    let s: String = v
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() || c == '.' || c == '-' { c } else { '_' })
        .take(64)
        .collect();
    if s.is_empty() {
        "unknown".into()
    } else {
        s
    }
}

/// Parse `<ver>__<millis>` backup directory names.
fn parse_backup(name: &str) -> Option<(String, u64)> {
    let (v, ts) = name.rsplit_once("__")?;
    Some((v.to_string(), ts.parse().ok()?))
}

/// Backups sorted newest first.
pub fn list_backups(root: &Path) -> MjResult<Vec<BackupInfo>> {
    let dir = Layout::new(root).backups();
    let rd = match fs::read_dir(&dir) {
        Ok(rd) => rd,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(vec![]),
        Err(e) => return Err(MjError::io(e, format!("read_dir {}", dir.display()))),
    };
    let mut out = Vec::new();
    for e in rd {
        let e = e.ctx_path("read_dir entry", &dir)?;
        let name = e.file_name().to_string_lossy().into_owned();
        if let Some((version, created_at)) = parse_backup(&name) {
            if e.path().is_dir() {
                out.push(BackupInfo {
                    name,
                    version,
                    created_at,
                });
            }
        }
    }
    out.sort_by(|a, b| b.created_at.cmp(&a.created_at).then(b.name.cmp(&a.name)));
    Ok(out)
}

/// Move a directory into trash then delete it (rename first so a crash never leaves
/// a half-deleted directory at a meaningful path).
fn discard_dir(l: &Layout, dir: &Path) -> MjResult<()> {
    if !dir.exists() {
        return Ok(());
    }
    fs::create_dir_all(l.trash()).ctx_path("mkdir", &l.trash())?;
    let t = l.trash().join(format!("d{}", now_millis()));
    match fs::rename(dir, &t) {
        Ok(()) => remove_dir_if_exists(&t),
        Err(_) => remove_dir_if_exists(dir),
    }
}

/// Unzip a verified full package into `staging` and strictly verify it.
pub fn stage_full(root: &Path, zip: &Path, limits: UnzipLimits) -> MjResult<ResIndex> {
    let l = Layout::new(root);
    fs::create_dir_all(root).ctx_path("mkdir", root)?;
    discard_dir(&l, &l.staging())?;
    safe_unzip(zip, &l.staging(), limits)?;
    match verify_dir_self(&l.staging()) {
        Ok(idx) => Ok(idx),
        Err(e) => {
            let _ = discard_dir(&l, &l.staging());
            Err(e)
        }
    }
}

/// Apply a diff package on top of `active`, producing a verified `staging`.
pub fn stage_diff(root: &Path, diff_zip: &Path, limits: UnzipLimits) -> MjResult<ResIndex> {
    let l = Layout::new(root);
    if !l.active().is_dir() {
        return Err(MjError::new(
            ErrorCode::PatchFailed,
            "no active resources to apply diff on (use full package)",
        ));
    }
    discard_dir(&l, &l.staging())?;
    apply_diff(&l.active(), diff_zip, &l.staging(), limits)
}

/// Atomically promote `staging` to `active`, backing up the previous active.
pub fn commit(root: &Path, max_backups: u32) -> MjResult<SwitchResult> {
    let l = Layout::new(root);
    recover(root)?;
    let new_idx = verify_dir_self(&l.staging())?;
    let old_version = read_dir_index(&l.active()).ok().map(|i| i.version);
    let has_active = l.active().exists();

    let backup_name = if has_active {
        Some(format!(
            "{}__{}",
            sanitize_name(old_version.as_deref().unwrap_or("unknown")),
            now_millis()
        ))
    } else {
        None
    };
    let journal = Journal {
        new_version: new_idx.version.clone(),
        old_version: old_version.clone(),
        backup: backup_name.clone(),
        started_at: now_millis(),
    };
    let jbytes = serde_json::to_vec(&journal)
        .map_err(|e| MjError::new(ErrorCode::Io, e.to_string()))?;
    write_file_atomic(&l.journal(), &jbytes)?;

    let backup_path = backup_name.as_ref().map(|n| l.backups().join(n));
    if let Some(bp) = &backup_path {
        fs::create_dir_all(l.backups()).ctx_path("mkdir", &l.backups())?;
        if let Err(e) = fs::rename(l.active(), bp) {
            let _ = fs::remove_file(l.journal());
            return Err(MjError::new(
                ErrorCode::RolledBack,
                format!("backup of active failed, nothing changed: {e}"),
            ));
        }
    }

    let promote = fs::rename(l.staging(), l.active())
        .ctx("promote staging")
        .and_then(|_| read_dir_index(&l.active()))
        .and_then(|idx| {
            if idx.version == new_idx.version {
                Ok(())
            } else {
                Err(MjError::new(ErrorCode::SwitchFailed, "active index changed during switch"))
            }
        });

    if let Err(e) = promote {
        return Err(restore_after_failed_switch(&l, backup_path.as_deref(), &e));
    }

    let _ = fs::remove_file(l.journal());
    let pruned = crate::clean::prune_backups(root, max_backups).unwrap_or_default();
    Ok(SwitchResult {
        previous_version: old_version,
        current_version: Some(new_idx.version),
        backup: backup_name,
        pruned,
    })
}

fn restore_after_failed_switch(l: &Layout, backup: Option<&Path>, cause: &MjError) -> MjError {
    // Put whatever ended up in active aside (it may be a half-promoted staging).
    if l.active().exists() {
        let _ = discard_dir(l, &l.active());
    }
    let restored = match backup {
        Some(bp) => fs::rename(bp, l.active()).is_ok(),
        None => true,
    };
    let _ = fs::remove_file(l.journal());
    if restored {
        MjError::new(
            ErrorCode::RolledBack,
            format!("switch failed and previous resources were restored: {}", cause.message),
        )
    } else {
        MjError::new(
            ErrorCode::SwitchFailed,
            format!("switch failed and backup restore failed: {}", cause.message),
        )
    }
}

/// Finish or undo an interrupted switch. Safe to call at every app start.
pub fn recover(root: &Path) -> MjResult<RecoverResult> {
    let l = Layout::new(root);
    let jpath = l.journal();
    let current = || read_dir_index(&l.active()).ok().map(|i| i.version);
    let bytes = match fs::read(&jpath) {
        Ok(b) => b,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
            return Ok(RecoverResult {
                action: "none".into(),
                current_version: current(),
            })
        }
        Err(e) => return Err(MjError::io(e, "read journal")),
    };
    let journal: Option<Journal> = serde_json::from_slice(&bytes).ok();
    let Some(j) = journal else {
        let _ = fs::remove_file(&jpath);
        return Ok(RecoverResult {
            action: "cleared".into(),
            current_version: current(),
        });
    };

    let active_ok = verify_dir_self(&l.active())
        .map(|i| i.version == j.new_version)
        .unwrap_or(false);
    if active_ok {
        fs::remove_file(&jpath).ctx_path("remove", &jpath)?;
        return Ok(RecoverResult {
            action: "completed".into(),
            current_version: current(),
        });
    }

    // Switch did not complete: bring the backup back.
    if let Some(name) = &j.backup {
        let bp = l.backups().join(name);
        if bp.is_dir() {
            if l.active().exists() {
                discard_dir(&l, &l.active())?;
            }
            fs::rename(&bp, l.active()).ctx("restore backup")?;
        }
    }
    fs::remove_file(&jpath).ctx_path("remove", &jpath)?;
    Ok(RecoverResult {
        action: "restored".into(),
        current_version: current(),
    })
}

/// Roll back to the newest backup. The current active directory is discarded.
/// Returns NOT_FOUND when there is no backup (caller may then `reset_to_builtin`).
pub fn rollback(root: &Path) -> MjResult<SwitchResult> {
    let l = Layout::new(root);
    recover(root)?;
    let backups = list_backups(root)?;
    let Some(b) = backups.into_iter().find(|b| verify_dir_self(&l.backups().join(&b.name)).is_ok()) else {
        return Err(MjError::new(ErrorCode::NotFound, "no valid backup to roll back to"));
    };
    let previous = read_dir_index(&l.active()).ok().map(|i| i.version);
    if l.active().exists() {
        discard_dir(&l, &l.active())?;
    }
    fs::rename(l.backups().join(&b.name), l.active()).ctx("restore backup")?;
    Ok(SwitchResult {
        previous_version: previous,
        current_version: read_dir_index(&l.active()).ok().map(|i| i.version),
        backup: None,
        pruned: vec![],
    })
}

/// Drop the hot-update `active` directory so the app falls back to built-in assets.
pub fn reset_to_builtin(root: &Path) -> MjResult<()> {
    let l = Layout::new(root);
    discard_dir(&l, &l.staging())?;
    discard_dir(&l, &l.active())?;
    let _ = fs::remove_file(l.journal());
    Ok(())
}

pub fn active_info(root: &Path) -> MjResult<ActiveInfo> {
    let l = Layout::new(root);
    let idx = read_dir_index(&l.active()).ok();
    Ok(ActiveInfo {
        version: idx.as_ref().map(|i| i.version.clone()),
        file_count: idx.as_ref().map(|i| i.file_count).unwrap_or(0),
        total_size: idx.as_ref().map(|i| i.total_size).unwrap_or(0),
        backups: list_backups(root)?,
        switch_pending: l.journal().exists(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::pack::pack_full;

    fn make_pkg(dir: &Path, name: &str, version: &str, content: &[u8]) -> PathBuf {
        let src = dir.join(format!("src-{name}"));
        fs::create_dir_all(src.join("cfg")).unwrap();
        fs::write(src.join("cfg/a.json"), content).unwrap();
        let zp = dir.join(format!("{name}.zip"));
        pack_full(&src, version, &zp).unwrap();
        zp
    }

    #[test]
    fn full_switch_backup_and_rollback() {
        let d = tempfile::tempdir().unwrap();
        let root = d.path().join("res");
        let z1 = make_pkg(d.path(), "v1", "1.0.0", b"v1");
        let z2 = make_pkg(d.path(), "v2", "1.0.1", b"v2");

        stage_full(&root, &z1, UnzipLimits::default()).unwrap();
        let r = commit(&root, 2).unwrap();
        assert_eq!(r.current_version.as_deref(), Some("1.0.0"));
        assert!(r.backup.is_none());

        stage_full(&root, &z2, UnzipLimits::default()).unwrap();
        let r = commit(&root, 2).unwrap();
        assert_eq!(r.previous_version.as_deref(), Some("1.0.0"));
        assert_eq!(fs::read(root.join("active/cfg/a.json")).unwrap(), b"v2");
        assert_eq!(list_backups(&root).unwrap().len(), 1);

        let r = rollback(&root).unwrap();
        assert_eq!(r.current_version.as_deref(), Some("1.0.0"));
        assert_eq!(fs::read(root.join("active/cfg/a.json")).unwrap(), b"v1");
        assert_eq!(rollback(&root).unwrap_err().code, ErrorCode::NotFound);
    }

    #[test]
    fn tampered_staging_is_never_committed() {
        let d = tempfile::tempdir().unwrap();
        let root = d.path().join("res");
        let z1 = make_pkg(d.path(), "v1", "1", b"v1");
        let z2 = make_pkg(d.path(), "v2", "2", b"v2");
        stage_full(&root, &z1, UnzipLimits::default()).unwrap();
        commit(&root, 3).unwrap();
        stage_full(&root, &z2, UnzipLimits::default()).unwrap();
        fs::write(root.join("staging/cfg/a.json"), b"evil").unwrap();
        assert_eq!(commit(&root, 3).unwrap_err().code, ErrorCode::HashMismatch);
        assert_eq!(fs::read(root.join("active/cfg/a.json")).unwrap(), b"v1");
    }

    #[test]
    fn recover_after_crash_mid_switch() {
        let d = tempfile::tempdir().unwrap();
        let root = d.path().join("res");
        let z1 = make_pkg(d.path(), "v1", "1", b"v1");
        let z2 = make_pkg(d.path(), "v2", "2", b"v2");
        stage_full(&root, &z1, UnzipLimits::default()).unwrap();
        commit(&root, 3).unwrap();
        stage_full(&root, &z2, UnzipLimits::default()).unwrap();

        // Simulate a kill right after step 3 (active moved to backup, staging not promoted).
        let l = Layout::new(&root);
        let name = "1__1".to_string();
        let j = Journal {
            new_version: "2".into(),
            old_version: Some("1".into()),
            backup: Some(name.clone()),
            started_at: 1,
        };
        write_file_atomic(&l.journal(), &serde_json::to_vec(&j).unwrap()).unwrap();
        fs::create_dir_all(l.backups()).unwrap();
        fs::rename(l.active(), l.backups().join(&name)).unwrap();

        let r = recover(&root).unwrap();
        assert_eq!(r.action, "restored");
        assert_eq!(r.current_version.as_deref(), Some("1"));
        assert!(!l.journal().exists());

        // Simulate a kill after step 4 (promotion done, journal still present).
        commit(&root, 3).unwrap();
        write_file_atomic(
            &l.journal(),
            &serde_json::to_vec(&Journal {
                new_version: "2".into(),
                old_version: Some("1".into()),
                backup: None,
                started_at: 1,
            })
            .unwrap(),
        )
        .unwrap();
        assert_eq!(recover(&root).unwrap().action, "completed");
        assert_eq!(active_info(&root).unwrap().version.as_deref(), Some("2"));
    }

    #[test]
    fn diff_stage_requires_active() {
        let d = tempfile::tempdir().unwrap();
        let e = stage_diff(&d.path().join("r"), &d.path().join("x.zip"), UnzipLimits::default())
            .unwrap_err();
        assert_eq!(e.code, ErrorCode::PatchFailed);
    }
}
