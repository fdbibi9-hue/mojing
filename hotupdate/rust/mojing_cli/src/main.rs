//! mojing-res: Mojing static-resource packaging & operations CLI.
//!
//! Uses `mojing_core` — the very same hash / zip / diff / verify code that runs
//! inside the client FFI library — so anything this tool publishes is guaranteed
//! to be verifiable by the app.
//!
//! Typical release:
//! ```text
//! mojing-res pack --src ./res-src --version 2026.12.18.1 --out ./publish \
//!     --base-url https://your-server.example/res --min-app 1.7.10 --rollout 10 \
//!     --note "zh-CN=新增词条资料" --note "en=New glossary entries"
//! mojing-res verify  --out ./publish
//! # upload ./publish/packages/* first, then ./publish/manifest.json
//! mojing-res rollout --out ./publish --version 2026.12.18.1 --percent 100
//! ```

mod manifest;

use std::{
    cmp::Ordering,
    collections::{BTreeMap, BTreeSet},
    fs,
    path::{Path, PathBuf},
    process::ExitCode,
};

use clap::{Args, Parser, Subcommand};
use manifest::{cmp_version, is_valid_version, Manifest, Package, Patch, Release, Rollout};
use mojing_core::{
    diff::{apply_diff, generate_diff},
    fsutil::{now_millis, remove_dir_if_exists, write_file_atomic},
    hash::sha256_file,
    index::{build_index, verify_dir_self, write_index},
    pack::pack_full,
    unzip::{safe_unzip, UnzipLimits},
    ErrorCode, IoCtx, MjError, MjResult,
};
use serde::Deserialize;
use serde_json::json;

#[derive(Parser)]
#[command(name = "mojing-res", version, about = "Mojing static resource hot-update packaging tool")]
struct Cli {
    #[command(subcommand)]
    cmd: Cmd,
}

#[derive(Subcommand)]
enum Cmd {
    /// Build full package (+ diff packages from previous releases) and add a release to manifest.json
    Pack(PackArgs),
    /// Run several pack jobs from a JSON file (array of pack argument objects)
    Batch {
        #[arg(long)]
        file: PathBuf,
    },
    /// Verify every package referenced by manifest.json (size, sha256, content index, diff applicability)
    Verify {
        #[arg(long)]
        out: PathBuf,
        /// Only verify the newest N releases (0 = all)
        #[arg(long, default_value_t = 0)]
        latest: usize,
    },
    /// Change rollout percentage / salt / device lists of a release
    Rollout {
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        version: String,
        #[arg(long)]
        percent: u8,
        /// Changing the salt reshuffles which devices fall into the percentage
        #[arg(long)]
        salt: Option<String>,
        #[arg(long = "allow")]
        allow: Vec<String>,
        #[arg(long = "deny")]
        deny: Vec<String>,
    },
    /// Withdraw a release: clients stop installing it and roll back if it is active
    Disable {
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        version: String,
    },
    /// Re-enable a disabled release
    Enable {
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        version: String,
    },
    /// Set / clear the forceUpdate flag of a release
    Force {
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        version: String,
        #[arg(long, action = clap::ArgAction::Set)]
        on: bool,
    },
    /// Set expiresAt (RFC 3339) of a release, or "none" to clear
    Expire {
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        version: String,
        #[arg(long)]
        at: String,
    },
    /// Set the resource version floor (downgrade protection) or "none"
    SetMin {
        #[arg(long)]
        out: PathBuf,
        #[arg(long)]
        version: String,
    },
    /// Keep only the newest N releases in manifest and delete unreferenced package files
    Clean {
        #[arg(long)]
        out: PathBuf,
        #[arg(long, default_value_t = 5)]
        keep: usize,
        #[arg(long)]
        dry_run: bool,
    },
    /// Print (or write) the _index.json of a directory, e.g. for built-in app assets
    Index {
        #[arg(long)]
        dir: PathBuf,
        #[arg(long)]
        version: String,
        #[arg(long)]
        write: bool,
    },
    /// Standalone diff package between two directories
    Diff {
        #[arg(long)]
        old: PathBuf,
        #[arg(long)]
        new: PathBuf,
        #[arg(long)]
        from: String,
        #[arg(long)]
        to: String,
        #[arg(long)]
        output: PathBuf,
    },
    /// SHA-256 of files (identical algorithm to the client)
    Hash { files: Vec<PathBuf> },
}

#[derive(Args, Deserialize, Clone, Debug)]
#[serde(rename_all = "camelCase")]
struct PackArgs {
    /// Resource source directory
    #[arg(long)]
    src: PathBuf,
    /// New resource version, e.g. 2026.12.18.1
    #[arg(long)]
    version: String,
    /// Publish directory: <out>/manifest.json + <out>/packages/
    #[arg(long)]
    out: PathBuf,
    /// Public base URL of <out>/packages, e.g. https://your-server.example/res
    #[arg(long)]
    base_url: String,
    /// Lowest app version that may use these resources
    #[arg(long)]
    min_app: String,
    #[arg(long)]
    #[serde(default)]
    max_app: Option<String>,
    /// Initial rollout percentage (0-100)
    #[arg(long, default_value_t = 100)]
    #[serde(default = "default_rollout")]
    rollout: u8,
    /// Generate diff packages from the newest N enabled previous releases
    #[arg(long, default_value_t = 3)]
    #[serde(default = "default_diff_from")]
    diff_from: usize,
    #[arg(long)]
    #[serde(default)]
    force_update: bool,
    /// RFC 3339 expiry
    #[arg(long)]
    #[serde(default)]
    expires_at: Option<String>,
    /// Release note "lang=text", repeatable
    #[arg(long = "note")]
    #[serde(default)]
    notes: Vec<String>,
    #[arg(long, default_value = "mojing")]
    #[serde(default = "default_app")]
    app: String,
    #[arg(long, default_value = "prod")]
    #[serde(default = "default_channel")]
    channel: String,
}

fn default_rollout() -> u8 {
    100
}
fn default_diff_from() -> usize {
    3
}
fn default_app() -> String {
    "mojing".into()
}
fn default_channel() -> String {
    "prod".into()
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    match run(cli.cmd) {
        Ok(v) => {
            println!("{}", serde_json::to_string_pretty(&v).unwrap_or_default());
            ExitCode::SUCCESS
        }
        Err(e) => {
            eprintln!("error: {e}");
            ExitCode::from(e.code.as_i32().clamp(1, 255) as u8)
        }
    }
}

fn manifest_path(out: &Path) -> PathBuf {
    out.join("manifest.json")
}

fn packages_dir(out: &Path) -> PathBuf {
    out.join("packages")
}

fn file_name_of(url: &str) -> &str {
    url.rsplit('/').next().unwrap_or(url).split('?').next().unwrap_or("")
}

struct TempDir(PathBuf);

impl TempDir {
    fn new(tag: &str) -> MjResult<Self> {
        let p = std::env::temp_dir().join(format!("mojing-res-{tag}-{}-{}", std::process::id(), now_millis()));
        fs::create_dir_all(&p).ctx_path("mkdir", &p)?;
        Ok(Self(p))
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = remove_dir_if_exists(&self.0);
    }
}

fn invalid(m: impl Into<String>) -> MjError {
    MjError::new(ErrorCode::InvalidArgument, m)
}

fn run(cmd: Cmd) -> MjResult<serde_json::Value> {
    match cmd {
        Cmd::Pack(a) => pack(&a),
        Cmd::Batch { file } => {
            let bytes = fs::read(&file).ctx_path("read", &file)?;
            let jobs: Vec<PackArgs> =
                serde_json::from_slice(&bytes).map_err(|e| invalid(format!("bad batch file: {e}")))?;
            let mut results = Vec::new();
            for j in &jobs {
                results.push(pack(j)?);
            }
            Ok(json!({"jobs": results}))
        }
        Cmd::Verify { out, latest } => verify(&out, latest),
        Cmd::Rollout {
            out,
            version,
            percent,
            salt,
            allow,
            deny,
        } => {
            if percent > 100 {
                return Err(invalid("percent must be 0..=100"));
            }
            edit(&out, |m| {
                let r = m.find_mut(&version)?;
                r.rollout.percent = percent;
                if let Some(s) = &salt {
                    r.rollout.salt = s.clone();
                }
                if !allow.is_empty() {
                    r.rollout.allow_devices = allow.clone();
                }
                if !deny.is_empty() {
                    r.rollout.deny_devices = deny.clone();
                }
                Ok(())
            })
        }
        Cmd::Disable { out, version } => edit(&out, |m| {
            m.find_mut(&version)?.disabled = true;
            if !m.disabled_versions.contains(&version) {
                m.disabled_versions.push(version.clone());
            }
            Ok(())
        }),
        Cmd::Enable { out, version } => edit(&out, |m| {
            m.find_mut(&version)?.disabled = false;
            m.disabled_versions.retain(|v| v != &version);
            Ok(())
        }),
        Cmd::Force { out, version, on } => edit(&out, |m| {
            m.find_mut(&version)?.force_update = on;
            Ok(())
        }),
        Cmd::Expire { out, version, at } => edit(&out, |m| {
            m.find_mut(&version)?.expires_at = if at == "none" { None } else { Some(at.clone()) };
            Ok(())
        }),
        Cmd::SetMin { out, version } => edit(&out, |m| {
            if version == "none" {
                m.min_resource_version = None;
            } else if !is_valid_version(&version) {
                return Err(invalid(format!("invalid version {version}")));
            } else {
                m.min_resource_version = Some(version.clone());
            }
            Ok(())
        }),
        Cmd::Clean { out, keep, dry_run } => clean(&out, keep, dry_run),
        Cmd::Index { dir, version, write } => {
            let idx = build_index(&dir, &version)?;
            if write {
                write_index(&dir, &idx)?;
            }
            serde_json::to_value(&idx).map_err(|e| invalid(e.to_string()))
        }
        Cmd::Diff {
            old,
            new,
            from,
            to,
            output,
        } => {
            let s = generate_diff(&old, &new, &from, &to, &output)?;
            Ok(json!({"added": s.added, "patched": s.patched, "deleted": s.deleted,
                      "unchanged": s.unchanged, "size": s.zip_size,
                      "sha256": sha256_file(&output)?}))
        }
        Cmd::Hash { files } => {
            let mut m = BTreeMap::new();
            for f in files {
                m.insert(f.display().to_string(), sha256_file(&f)?);
            }
            serde_json::to_value(m).map_err(|e| invalid(e.to_string()))
        }
    }
}

fn edit<F: FnOnce(&mut Manifest) -> MjResult<()>>(out: &Path, f: F) -> MjResult<serde_json::Value> {
    let path = manifest_path(out);
    let mut m = Manifest::load(&path)?;
    f(&mut m)?;
    m.save(&path)?;
    serde_json::to_value(&m).map_err(|e| invalid(e.to_string()))
}

fn parse_notes(notes: &[String]) -> MjResult<BTreeMap<String, String>> {
    let mut out = BTreeMap::new();
    for n in notes {
        let (lang, text) = n
            .split_once('=')
            .ok_or_else(|| invalid(format!("note must be lang=text: {n}")))?;
        out.insert(lang.trim().to_string(), text.trim().to_string());
    }
    Ok(out)
}

fn pack(a: &PackArgs) -> MjResult<serde_json::Value> {
    if !is_valid_version(&a.version) {
        return Err(invalid(format!("invalid --version {}", a.version)));
    }
    if !is_valid_version(&a.min_app) {
        return Err(invalid(format!("invalid --min-app {}", a.min_app)));
    }
    if a.rollout > 100 {
        return Err(invalid("--rollout must be 0..=100"));
    }
    let mpath = manifest_path(&a.out);
    let mut m = Manifest::load_or_new(&mpath, &a.app, &a.channel)?;
    m.releases
        .sort_by(|x, y| cmp_version(&y.resource_version, &x.resource_version));
    if let Some(latest) = m.releases.iter().map(|r| r.resource_version.as_str()).max_by(|x, y| cmp_version(x, y)) {
        if cmp_version(&a.version, latest) != Ordering::Greater {
            return Err(invalid(format!(
                "version {} must be greater than latest released {latest}",
                a.version
            )));
        }
    }
    let pkg_dir = packages_dir(&a.out);
    fs::create_dir_all(&pkg_dir).ctx_path("mkdir", &pkg_dir)?;
    let base_url = a.base_url.trim_end_matches('/');

    // 1. full package
    let full_name = format!("mojing-res-{}.zip", a.version);
    let full_path = pkg_dir.join(&full_name);
    let info = pack_full(&a.src, &a.version, &full_path)?;
    let full_sha = sha256_file(&full_path)?;

    let tmp = TempDir::new("pack")?;

    // 2. self-check: the full package must pass exactly the client pipeline
    let stage = tmp.0.join("self-full");
    safe_unzip(&full_path, &stage, UnzipLimits::default())?;
    verify_dir_self(&stage)?;

    // 3. diff packages from previous enabled releases
    let mut patches = Vec::new();
    let mut diff_report = Vec::new();
    let prev: Vec<Release> = m
        .releases
        .iter()
        .filter(|r| !r.disabled)
        .take(a.diff_from)
        .cloned()
        .collect();
    for (i, r) in prev.iter().enumerate() {
        let old_zip = pkg_dir.join(file_name_of(&r.full.url));
        if !old_zip.exists() {
            diff_report.push(json!({"from": r.resource_version, "skipped": "full package not found locally"}));
            continue;
        }
        let old_dir = tmp.0.join(format!("old-{i}"));
        safe_unzip(&old_zip, &old_dir, UnzipLimits::default())?;
        verify_dir_self(&old_dir)?;
        let name = format!("mojing-res-{}-to-{}.patch.zip", r.resource_version, a.version);
        let patch_path = pkg_dir.join(&name);
        let st = generate_diff(&old_dir, &a.src, &r.resource_version, &a.version, &patch_path)?;
        if st.zip_size >= info.size {
            let _ = fs::remove_file(&patch_path);
            diff_report.push(json!({"from": r.resource_version, "skipped": "patch not smaller than full package"}));
            continue;
        }
        // self-check: apply patch on old version exactly like the client would
        let check = tmp.0.join(format!("check-{i}"));
        let idx = apply_diff(&old_dir, &patch_path, &check, UnzipLimits::default())?;
        if idx != info.index {
            return Err(MjError::new(ErrorCode::PatchFailed, "self-check: patched index differs from full index"));
        }
        let sha = sha256_file(&patch_path)?;
        diff_report.push(json!({"from": r.resource_version, "size": st.zip_size, "added": st.added,
            "patched": st.patched, "deleted": st.deleted, "unchanged": st.unchanged}));
        patches.push(Patch {
            from_version: r.resource_version.clone(),
            url: format!("{base_url}/packages/{name}"),
            size: st.zip_size,
            sha256: sha,
        });
    }

    // 4. manifest
    let release = Release {
        resource_version: a.version.clone(),
        min_app_version: a.min_app.clone(),
        max_app_version: a.max_app.clone(),
        published_at: manifest::now_rfc3339(),
        expires_at: a.expires_at.clone(),
        disabled: false,
        force_update: a.force_update,
        rollout: Rollout {
            percent: a.rollout,
            salt: a.version.clone(),
            allow_devices: vec![],
            deny_devices: vec![],
        },
        notes: parse_notes(&a.notes)?,
        full: Package {
            url: format!("{base_url}/packages/{full_name}"),
            size: info.size,
            sha256: full_sha.clone(),
            file_count: info.index.file_count,
            unpacked_size: info.index.total_size,
        },
        patches,
    };
    m.app = a.app.clone();
    m.channel = a.channel.clone();
    m.releases.push(release);
    m.save(&mpath)?;
    // Keep a copy of every manifest generation for audit / fast revert.
    let hist = a.out.join("history").join(format!("manifest-{}.json", a.version));
    write_file_atomic(&hist, &fs::read(&mpath).ctx_path("read", &mpath)?)?;

    Ok(json!({
        "version": a.version,
        "full": {"file": full_path.display().to_string(), "size": info.size, "sha256": full_sha,
                 "fileCount": info.index.file_count},
        "diffs": diff_report,
        "manifest": mpath.display().to_string(),
    }))
}

fn check_file(path: &Path, size: u64, sha: &str) -> MjResult<()> {
    let md = fs::metadata(path).ctx_path("stat", path)?;
    if md.len() != size {
        return Err(MjError::new(
            ErrorCode::SizeLimit,
            format!("{}: size {} != manifest {size}", path.display(), md.len()),
        ));
    }
    mojing_core::hash::verify_file_sha256(path, sha)
}

fn verify(out: &Path, latest: usize) -> MjResult<serde_json::Value> {
    let m = Manifest::load(&manifest_path(out))?;
    let pkg = packages_dir(out);
    let tmp = TempDir::new("verify")?;
    let take = if latest == 0 { usize::MAX } else { latest };
    let mut report = Vec::new();
    let mut extracted: BTreeMap<String, PathBuf> = BTreeMap::new();

    for (i, r) in m.releases.iter().enumerate() {
        let full = pkg.join(file_name_of(&r.full.url));
        let res = (|| -> MjResult<()> {
            check_file(&full, r.full.size, &r.full.sha256)?;
            let dir = tmp.0.join(format!("full-{i}"));
            safe_unzip(&full, &dir, UnzipLimits::default())?;
            let idx = verify_dir_self(&dir)?;
            if idx.version != r.resource_version {
                return Err(MjError::new(ErrorCode::IndexInvalid, "index version differs from release"));
            }
            if idx.file_count != r.full.file_count || idx.total_size != r.full.unpacked_size {
                return Err(MjError::new(ErrorCode::IndexInvalid, "fileCount/unpackedSize differ"));
            }
            extracted.insert(r.resource_version.clone(), dir);
            Ok(())
        })();
        report.push(json!({"version": r.resource_version, "package": "full", "ok": res.is_ok(),
            "error": res.err().map(|e| e.to_string())}));
    }
    for (i, r) in m.releases.iter().enumerate().take(take) {
        for (j, p) in r.patches.iter().enumerate() {
            let file = pkg.join(file_name_of(&p.url));
            let res = (|| -> MjResult<()> {
                check_file(&file, p.size, &p.sha256)?;
                let base = extracted.get(&p.from_version).ok_or_else(|| {
                    MjError::new(ErrorCode::NotFound, format!("base {} not available", p.from_version))
                })?;
                apply_diff(base, &file, &tmp.0.join(format!("p-{i}-{j}")), UnzipLimits::default())?;
                Ok(())
            })();
            report.push(json!({"version": r.resource_version, "package": format!("patch from {}", p.from_version),
                "ok": res.is_ok(), "error": res.err().map(|e| e.to_string())}));
        }
    }
    let failed = report.iter().filter(|r| r["ok"] == false).count();
    if failed > 0 {
        eprintln!("{}", serde_json::to_string_pretty(&report).unwrap_or_default());
        return Err(MjError::new(ErrorCode::HashMismatch, format!("{failed} package(s) failed verification")));
    }
    Ok(json!({"ok": true, "checked": report}))
}

fn clean(out: &Path, keep: usize, dry_run: bool) -> MjResult<serde_json::Value> {
    if keep == 0 {
        return Err(invalid("--keep must be >= 1"));
    }
    let mpath = manifest_path(out);
    let mut m = Manifest::load(&mpath)?;
    m.releases.sort_by(|a, b| cmp_version(&b.resource_version, &a.resource_version));
    let dropped: Vec<String> = m.releases.iter().skip(keep).map(|r| r.resource_version.clone()).collect();
    m.releases.truncate(keep);
    let kept_versions: BTreeSet<String> = m.releases.iter().map(|r| r.resource_version.clone()).collect();
    for r in &mut m.releases {
        r.patches.retain(|p| kept_versions.contains(&p.from_version));
    }
    let referenced: BTreeSet<String> = m
        .releases
        .iter()
        .flat_map(|r| {
            std::iter::once(file_name_of(&r.full.url).to_string())
                .chain(r.patches.iter().map(|p| file_name_of(&p.url).to_string()))
        })
        .collect();
    let mut removed = Vec::new();
    if let Ok(rd) = fs::read_dir(packages_dir(out)) {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().into_owned();
            if e.path().is_file() && !referenced.contains(&name) {
                if !dry_run {
                    fs::remove_file(e.path()).ctx_path("remove", &e.path())?;
                }
                removed.push(name);
            }
        }
    }
    if !dry_run {
        m.save(&mpath)?;
    }
    Ok(json!({"dryRun": dry_run, "droppedReleases": dropped, "removedFiles": removed}))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(src: &Path, out: &Path, v: &str) -> PackArgs {
        PackArgs {
            src: src.into(),
            version: v.into(),
            out: out.into(),
            base_url: "https://cdn.example.com/res/".into(),
            min_app: "1.7.10".into(),
            max_app: None,
            rollout: 10,
            diff_from: 3,
            force_update: false,
            expires_at: None,
            notes: vec!["zh-CN=测试".into()],
            app: "mojing".into(),
            channel: "prod".into(),
        }
    }

    #[test]
    fn pack_twice_verify_disable_clean() {
        let d = tempfile::tempdir().unwrap();
        let (src, out) = (d.path().join("src"), d.path().join("pub"));
        fs::create_dir_all(src.join("cfg")).unwrap();
        let big: String = (0..3000).map(|i| format!("line {i}\n")).collect();
        fs::write(src.join("cfg/big.txt"), &big).unwrap();
        fs::write(src.join("a.json"), b"{}").unwrap();
        pack(&args(&src, &out, "2026.12.17.1")).unwrap();

        fs::write(src.join("cfg/big.txt"), big.replace("line 7\n", "LINE 7\n")).unwrap();
        fs::write(src.join("b.json"), b"[]").unwrap();
        let r = pack(&args(&src, &out, "2026.12.18.1")).unwrap();
        assert_eq!(r["diffs"][0]["patched"], 1);

        // same / older version rejected
        assert!(pack(&args(&src, &out, "2026.12.18.1")).is_err());

        let m = Manifest::load(&manifest_path(&out)).unwrap();
        assert_eq!(m.releases[0].resource_version, "2026.12.18.1");
        assert_eq!(m.releases[0].patches.len(), 1);
        assert_eq!(m.releases[0].rollout.percent, 10);
        assert!(m.releases[0].full.url.starts_with("https://cdn.example.com/res/packages/"));

        verify(&out, 0).unwrap();

        // tamper => verify fails
        let p = packages_dir(&out).join("mojing-res-2026.12.18.1.zip");
        let mut bytes = fs::read(&p).unwrap();
        let n = bytes.len();
        bytes[n / 2] ^= 0xff;
        fs::write(&p, &bytes).unwrap();
        assert!(verify(&out, 0).is_err());

        run(Cmd::Disable { out: out.clone(), version: "2026.12.18.1".into() }).unwrap();
        let m = Manifest::load(&manifest_path(&out)).unwrap();
        assert!(m.releases[0].disabled);
        assert_eq!(m.disabled_versions, vec!["2026.12.18.1".to_string()]);

        let r = clean(&out, 1, false).unwrap();
        assert_eq!(r["droppedReleases"][0], "2026.12.17.1");
        assert_eq!(r["removedFiles"].as_array().unwrap().len(), 2);
    }
}
