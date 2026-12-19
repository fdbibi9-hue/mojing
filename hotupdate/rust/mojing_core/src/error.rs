//! Unified error type. Every public function returns `MjResult<T>`; nothing panics on bad input.
//! The numeric codes are part of the FFI ABI: never renumber, only append.

use std::{fmt, io, path::Path};

#[repr(i32)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ErrorCode {
    Ok = 0,
    InvalidArgument = 1,
    Io = 2,
    NotFound = 3,
    HashMismatch = 4,
    ZipCorrupt = 5,
    PathTraversal = 6,
    SizeLimit = 7,
    PatchFailed = 8,
    DiskSpace = 9,
    /// Switch failed AND the previous state could not be fully restored (critical).
    SwitchFailed = 10,
    /// Switch failed, previous active resources were restored successfully.
    RolledBack = 11,
    Panic = 12,
    IndexInvalid = 13,
    AlreadyExists = 14,
}

impl ErrorCode {
    pub fn as_i32(self) -> i32 {
        self as i32
    }

    pub fn name(self) -> &'static str {
        match self {
            ErrorCode::Ok => "OK",
            ErrorCode::InvalidArgument => "INVALID_ARGUMENT",
            ErrorCode::Io => "IO",
            ErrorCode::NotFound => "NOT_FOUND",
            ErrorCode::HashMismatch => "HASH_MISMATCH",
            ErrorCode::ZipCorrupt => "ZIP_CORRUPT",
            ErrorCode::PathTraversal => "PATH_TRAVERSAL",
            ErrorCode::SizeLimit => "SIZE_LIMIT",
            ErrorCode::PatchFailed => "PATCH_FAILED",
            ErrorCode::DiskSpace => "DISK_SPACE",
            ErrorCode::SwitchFailed => "SWITCH_FAILED",
            ErrorCode::RolledBack => "ROLLED_BACK",
            ErrorCode::Panic => "PANIC",
            ErrorCode::IndexInvalid => "INDEX_INVALID",
            ErrorCode::AlreadyExists => "ALREADY_EXISTS",
        }
    }
}

#[derive(Debug, Clone)]
pub struct MjError {
    pub code: ErrorCode,
    pub message: String,
}

pub type MjResult<T> = Result<T, MjError>;

impl MjError {
    pub fn new(code: ErrorCode, message: impl Into<String>) -> Self {
        Self {
            code,
            message: message.into(),
        }
    }

    /// Map an io::Error to the closest code, keeping a human readable context.
    pub fn io(err: io::Error, ctx: impl fmt::Display) -> Self {
        let code = match err.kind() {
            io::ErrorKind::NotFound => ErrorCode::NotFound,
            io::ErrorKind::AlreadyExists => ErrorCode::AlreadyExists,
            _ if is_disk_full(&err) => ErrorCode::DiskSpace,
            _ => ErrorCode::Io,
        };
        Self::new(code, format!("{ctx}: {err}"))
    }
}

fn is_disk_full(err: &io::Error) -> bool {
    let Some(code) = err.raw_os_error() else {
        return false;
    };
    #[cfg(unix)]
    {
        // ENOSPC = 28 on Linux/Android/Darwin, EDQUOT = 122 (Linux) / 69 (Darwin)
        matches!(code, 28 | 122 | 69)
    }
    #[cfg(windows)]
    {
        // ERROR_HANDLE_DISK_FULL = 39, ERROR_DISK_FULL = 112
        matches!(code, 39 | 112)
    }
    #[cfg(not(any(unix, windows)))]
    {
        let _ = code;
        false
    }
}

impl fmt::Display for MjError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "[{}] {}", self.code.name(), self.message)
    }
}

impl std::error::Error for MjError {}

/// Attach context to io results: `fs::read(p).ctx_path("read", p)?`.
pub trait IoCtx<T> {
    fn ctx(self, ctx: impl fmt::Display) -> MjResult<T>;
    fn ctx_path(self, op: &str, path: &Path) -> MjResult<T>;
}

impl<T> IoCtx<T> for io::Result<T> {
    fn ctx(self, ctx: impl fmt::Display) -> MjResult<T> {
        self.map_err(|e| MjError::io(e, ctx))
    }

    fn ctx_path(self, op: &str, path: &Path) -> MjResult<T> {
        self.map_err(|e| MjError::io(e, format!("{op} {}", path.display())))
    }
}
