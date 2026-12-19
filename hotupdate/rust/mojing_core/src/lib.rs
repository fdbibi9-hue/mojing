//! mojing_core: pure low-level primitives for Mojing static-resource hot update.
//!
//! This crate contains NO business decisions (no version policy, no rollout,
//! no network). It is linked by both:
//! - `mojing_ffi` (client side, called from Dart via FFI)
//! - `mojing_cli` (packaging side, runs on developer machine / server)
//!
//! Because both sides use exactly the same hashing / zip / diff code, a
//! package produced by the CLI is always verifiable by the client.

pub mod clean;
pub mod diff;
pub mod disk;
pub mod error;
pub mod fsutil;
pub mod hash;
pub mod index;
pub mod pack;
pub mod pathsafe;
pub mod switch;
pub mod unzip;

pub use error::{ErrorCode, IoCtx, MjError, MjResult};

/// Reserved metadata file names living in the root of a resource directory / package.
pub const INDEX_FILE: &str = "_index.json";
pub const DIFF_FILE: &str = "_diff.json";
