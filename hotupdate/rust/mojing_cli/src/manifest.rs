//! manifest.json model + helpers shared by CLI subcommands.
//! The client (Dart `Manifest.fromJson`) parses exactly this schema.

use std::{cmp::Ordering, collections::BTreeMap, fs, path::Path};

use mojing_core::{fsutil::write_file_atomic, ErrorCode, IoCtx, MjError, MjResult};
use serde::{Deserialize, Serialize};

pub const SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Manifest {
    pub schema_version: u32,
    pub app: String,
    pub channel: String,
    pub updated_at: String,
    /// Resource version floor: clients never install / keep anything lower.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub min_resource_version: Option<String>,
    /// Versions withdrawn after release; clients stop installing them and roll back if active.
    #[serde(default)]
    pub disabled_versions: Vec<String>,
    /// Newest first.
    pub releases: Vec<Release>,
    /// Optional extension: detached signature of the canonical manifest (see docs, not required).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signature: Option<Signature>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Signature {
    pub alg: String,
    pub key_id: String,
    pub value: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Release {
    pub resource_version: String,
    pub min_app_version: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_app_version: Option<String>,
    pub published_at: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub expires_at: Option<String>,
    #[serde(default)]
    pub disabled: bool,
    #[serde(default)]
    pub force_update: bool,
    pub rollout: Rollout,
    #[serde(default)]
    pub notes: BTreeMap<String, String>,
    pub full: Package,
    #[serde(default)]
    pub patches: Vec<Patch>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Rollout {
    /// 0..=100. Device bucket = sha256(salt + ":" + deviceId)[0..4] as u32 % 100.
    pub percent: u8,
    pub salt: String,
    #[serde(default)]
    pub allow_devices: Vec<String>,
    #[serde(default)]
    pub deny_devices: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Package {
    pub url: String,
    pub size: u64,
    pub sha256: String,
    pub file_count: u64,
    pub unpacked_size: u64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Patch {
    pub from_version: String,
    pub url: String,
    pub size: u64,
    pub sha256: String,
}

impl Manifest {
    pub fn new(app: &str, channel: &str) -> Self {
        Self {
            schema_version: SCHEMA_VERSION,
            app: app.into(),
            channel: channel.into(),
            updated_at: now_rfc3339(),
            min_resource_version: None,
            disabled_versions: vec![],
            releases: vec![],
            signature: None,
        }
    }

    pub fn load(path: &Path) -> MjResult<Self> {
        let b = fs::read(path).ctx_path("read", path)?;
        let m: Manifest = serde_json::from_slice(&b)
            .map_err(|e| MjError::new(ErrorCode::IndexInvalid, format!("bad manifest: {e}")))?;
        m.validate()?;
        Ok(m)
    }

    pub fn load_or_new(path: &Path, app: &str, channel: &str) -> MjResult<Self> {
        if path.exists() {
            Self::load(path)
        } else {
            Ok(Self::new(app, channel))
        }
    }

    pub fn save(&mut self, path: &Path) -> MjResult<()> {
        self.updated_at = now_rfc3339();
        self.releases
            .sort_by(|a, b| cmp_version(&b.resource_version, &a.resource_version));
        // Any change invalidates a previous signature.
        self.signature = None;
        self.validate()?;
        let json = serde_json::to_vec_pretty(self)
            .map_err(|e| MjError::new(ErrorCode::Io, e.to_string()))?;
        write_file_atomic(path, &json)
    }

    pub fn find_mut(&mut self, version: &str) -> MjResult<&mut Release> {
        self.releases
            .iter_mut()
            .find(|r| r.resource_version == version)
            .ok_or_else(|| MjError::new(ErrorCode::NotFound, format!("release {version} not in manifest")))
    }

    /// Same rules the client enforces; failing here keeps bad manifests off the CDN.
    pub fn validate(&self) -> MjResult<()> {
        let bad = |m: String| Err(MjError::new(ErrorCode::IndexInvalid, m));
        if self.schema_version != SCHEMA_VERSION {
            return bad(format!("unsupported schemaVersion {}", self.schema_version));
        }
        let mut seen = std::collections::BTreeSet::new();
        for r in &self.releases {
            if !is_valid_version(&r.resource_version) {
                return bad(format!("invalid resourceVersion {:?}", r.resource_version));
            }
            if !is_valid_version(&r.min_app_version) {
                return bad(format!("invalid minAppVersion {:?}", r.min_app_version));
            }
            if !seen.insert(r.resource_version.clone()) {
                return bad(format!("duplicate resourceVersion {}", r.resource_version));
            }
            if r.rollout.percent > 100 {
                return bad(format!("rollout.percent > 100 for {}", r.resource_version));
            }
            mojing_core::hash::normalize_hex(&r.full.sha256)?;
            for p in &r.patches {
                mojing_core::hash::normalize_hex(&p.sha256)?;
                if cmp_version(&p.from_version, &r.resource_version) != Ordering::Less {
                    return bad(format!("patch fromVersion {} not older than {}", p.from_version, r.resource_version));
                }
            }
        }
        Ok(())
    }
}

/// Dotted numeric version with optional `-pre` / `+build`: "1.7.10", "2026.12.18.1", "1.8.0-beta.1".
pub fn is_valid_version(v: &str) -> bool {
    let core = v.split(['-', '+']).next().unwrap_or("");
    !core.is_empty()
        && core.split('.').count() <= 6
        && core.split('.').all(|s| !s.is_empty() && s.len() <= 9 && s.bytes().all(|b| b.is_ascii_digit()))
}

/// Same algorithm as Dart `compareVersions`: numeric segments (missing = 0),
/// then a pre-release sorts BEFORE the release; build metadata is ignored.
pub fn cmp_version(a: &str, b: &str) -> Ordering {
    fn split(v: &str) -> (Vec<u64>, Option<&str>) {
        let v = v.split('+').next().unwrap_or("");
        let (core, pre) = match v.split_once('-') {
            Some((c, p)) => (c, Some(p)),
            None => (v, None),
        };
        (core.split('.').map(|s| s.parse().unwrap_or(0)).collect(), pre)
    }
    let (ca, pa) = split(a);
    let (cb, pb) = split(b);
    for i in 0..ca.len().max(cb.len()) {
        let o = ca.get(i).unwrap_or(&0).cmp(cb.get(i).unwrap_or(&0));
        if o != Ordering::Equal {
            return o;
        }
    }
    match (pa, pb) {
        (None, None) => Ordering::Equal,
        (None, Some(_)) => Ordering::Greater,
        (Some(_), None) => Ordering::Less,
        (Some(x), Some(y)) => x.cmp(y),
    }
}

/// RFC 3339 UTC timestamp without external crates.
pub fn now_rfc3339() -> String {
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    rfc3339(secs)
}

pub fn rfc3339(secs: i64) -> String {
    let days = secs.div_euclid(86_400);
    let rem = secs.rem_euclid(86_400);
    // Howard Hinnant's civil_from_days.
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = if m <= 2 { y + 1 } else { y };
    format!(
        "{y:04}-{m:02}-{d:02}T{:02}:{:02}:{:02}Z",
        rem / 3600,
        rem % 3600 / 60,
        rem % 60
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn version_order() {
        assert_eq!(cmp_version("1.7.10", "1.7.9"), Ordering::Greater);
        assert_eq!(cmp_version("2026.12.18.1", "2026.12.17.9"), Ordering::Greater);
        assert_eq!(cmp_version("1.8", "1.8.0"), Ordering::Equal);
        assert_eq!(cmp_version("1.8.0-beta", "1.8.0"), Ordering::Less);
        assert_eq!(cmp_version("1.8.0+abc", "1.8.0"), Ordering::Equal);
        assert!(is_valid_version("2026.12.18.1"));
        assert!(!is_valid_version("1..2"));
        assert!(!is_valid_version("v1.2"));
    }

    #[test]
    fn time_format() {
        assert_eq!(rfc3339(0), "1970-01-01T00:00:00Z");
        assert_eq!(rfc3339(1_797_552_000), "2026-12-18T00:00:00Z");
    }
}
