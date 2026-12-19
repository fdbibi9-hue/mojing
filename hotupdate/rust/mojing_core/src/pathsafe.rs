//! Path traversal protection. Every relative path coming from a package
//! (zip entry name, index entry, diff op) MUST go through `sanitize_relative`.

use std::path::{Component, Path, PathBuf};

use crate::{ErrorCode, MjError, MjResult};

/// Max length of a single relative path, defends against pathological names.
pub const MAX_REL_PATH_LEN: usize = 512;

/// Turn an untrusted relative path ("a/b.json", "a\\b.json") into a safe PathBuf.
///
/// Rejects: empty, absolute ("/x", "\\x"), drive / scheme prefixes ("C:x"),
/// parent components (".."), NUL bytes, overly long names.
pub fn sanitize_relative(rel: &str) -> MjResult<PathBuf> {
    let bad = |why: &str| {
        MjError::new(
            ErrorCode::PathTraversal,
            format!("unsafe path {rel:?}: {why}"),
        )
    };
    if rel.is_empty() {
        return Err(bad("empty"));
    }
    if rel.len() > MAX_REL_PATH_LEN {
        return Err(bad("too long"));
    }
    if rel.contains('\0') {
        return Err(bad("contains NUL"));
    }
    let normalized = rel.replace('\\', "/");
    if normalized.starts_with('/') {
        return Err(bad("absolute path"));
    }
    let mut out = PathBuf::new();
    for comp in normalized.split('/') {
        match comp {
            "" | "." => continue,
            ".." => return Err(bad("parent component")),
            c if c.contains(':') => return Err(bad("drive or stream prefix")),
            c => out.push(c),
        }
    }
    if out.as_os_str().is_empty() {
        return Err(bad("no normal component"));
    }
    // Defense in depth: the result must consist only of Normal components.
    if out.components().any(|c| !matches!(c, Component::Normal(_))) {
        return Err(bad("non-normal component"));
    }
    Ok(out)
}

/// Join an untrusted relative path under `root`, guaranteeing the result stays inside `root`.
pub fn join_safe(root: &Path, rel: &str) -> MjResult<PathBuf> {
    let joined = root.join(sanitize_relative(rel)?);
    if !joined.starts_with(root) {
        return Err(MjError::new(
            ErrorCode::PathTraversal,
            format!("{rel:?} escapes {}", root.display()),
        ));
    }
    Ok(joined)
}

/// Convert a relative path to the canonical forward-slash form used in index files.
pub fn to_slash(rel: &Path) -> String {
    rel.components()
        .filter_map(|c| match c {
            Component::Normal(s) => Some(s.to_string_lossy().into_owned()),
            _ => None,
        })
        .collect::<Vec<_>>()
        .join("/")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_normal_paths() {
        assert_eq!(
            sanitize_relative("a/b/c.json").unwrap(),
            PathBuf::from("a").join("b").join("c.json")
        );
        assert_eq!(
            sanitize_relative("./a\\b.png").unwrap(),
            PathBuf::from("a").join("b.png")
        );
    }

    #[test]
    fn rejects_traversal() {
        for p in [
            "../x",
            "a/../../x",
            "/etc/passwd",
            "\\win",
            "C:/x",
            "a/b:stream",
            "",
            ".",
            "a\0b",
        ] {
            let e = sanitize_relative(p).unwrap_err();
            assert_eq!(e.code, ErrorCode::PathTraversal, "{p:?}");
        }
    }

    #[test]
    fn join_stays_inside_root() {
        let root = Path::new("root");
        assert!(join_safe(root, "x/y").unwrap().starts_with(root));
        assert!(join_safe(root, "../y").is_err());
    }
}
