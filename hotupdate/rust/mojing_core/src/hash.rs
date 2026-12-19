//! Streaming SHA-256. The only hash implementation used by both client and CLI.
//! Output is always lowercase hex (64 chars).

use std::{
    fs::File,
    io::{self, BufReader, Read},
    path::Path,
};

use sha2::{Digest, Sha256};

use crate::{ErrorCode, IoCtx, MjError, MjResult};

const BUF_SIZE: usize = 64 * 1024;

/// Hash any reader in constant memory.
pub fn sha256_reader<R: Read>(mut reader: R) -> io::Result<String> {
    let mut hasher = Sha256::new();
    let mut buf = vec![0u8; BUF_SIZE];
    loop {
        let n = reader.read(&mut buf)?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Ok(hex::encode(hasher.finalize()))
}

pub fn sha256_bytes(data: &[u8]) -> String {
    hex::encode(Sha256::digest(data))
}

pub fn sha256_file(path: &Path) -> MjResult<String> {
    let f = File::open(path).ctx_path("open", path)?;
    sha256_reader(BufReader::with_capacity(BUF_SIZE, f)).ctx_path("read", path)
}

/// Validate a user supplied hex digest (64 hex chars).
pub fn normalize_hex(expected: &str) -> MjResult<String> {
    let e = expected.trim().to_ascii_lowercase();
    if e.len() != 64 || !e.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err(MjError::new(
            ErrorCode::InvalidArgument,
            format!("invalid sha256 hex {expected:?}"),
        ));
    }
    Ok(e)
}

pub fn verify_file_sha256(path: &Path, expected: &str) -> MjResult<()> {
    let expected = normalize_hex(expected)?;
    let actual = sha256_file(path)?;
    if actual != expected {
        return Err(MjError::new(
            ErrorCode::HashMismatch,
            format!(
                "sha256 mismatch for {}: expected {expected}, got {actual}",
                path.display()
            ),
        ));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_vectors() {
        assert_eq!(
            sha256_bytes(b""),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        );
        assert_eq!(
            sha256_bytes(b"abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }

    #[test]
    fn file_stream_equals_bytes() {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path().join("big.bin");
        let data: Vec<u8> = (0..300_000u32).map(|i| (i % 251) as u8).collect();
        std::fs::write(&p, &data).unwrap();
        assert_eq!(sha256_file(&p).unwrap(), sha256_bytes(&data));
        verify_file_sha256(&p, &sha256_bytes(&data).to_uppercase()).unwrap();
        let e = verify_file_sha256(&p, &sha256_bytes(b"x")).unwrap_err();
        assert_eq!(e.code, ErrorCode::HashMismatch);
        let e = verify_file_sha256(&p, "zz").unwrap_err();
        assert_eq!(e.code, ErrorCode::InvalidArgument);
    }
}
