//! Deterministic zip writer (sorted entries, fixed timestamp, fixed permissions),
//! so the same input directory always produces the same bytes / same sha256.

use std::{
    fs::{self, File},
    io::{self, BufWriter, Write},
    path::{Path, PathBuf},
};

use zip::{write::SimpleFileOptions, CompressionMethod, ZipWriter};

use crate::{
    fsutil::{ensure_parent, walk_files},
    index::{build_index, is_reserved, ResIndex},
    pathsafe::sanitize_relative,
    ErrorCode, IoCtx, MjError, MjResult, INDEX_FILE,
};

fn zip_err(e: zip::result::ZipError) -> MjError {
    MjError::new(ErrorCode::ZipCorrupt, format!("zip error: {e}"))
}

fn options() -> SimpleFileOptions {
    SimpleFileOptions::default()
        .compression_method(CompressionMethod::Deflated)
        .last_modified_time(zip::DateTime::default())
        .unix_permissions(0o644)
}

/// Streaming zip builder writing to `<dst>.part` and renaming on finish.
pub struct ZipOut {
    writer: ZipWriter<BufWriter<File>>,
    tmp: PathBuf,
    dst: PathBuf,
}

impl ZipOut {
    pub fn create(dst: &Path) -> MjResult<Self> {
        ensure_parent(dst)?;
        let tmp = dst.with_extension("zip.part");
        let f = File::create(&tmp).ctx_path("create", &tmp)?;
        Ok(Self {
            writer: ZipWriter::new(BufWriter::new(f)),
            tmp,
            dst: dst.to_path_buf(),
        })
    }

    pub fn add_bytes(&mut self, name: &str, data: &[u8]) -> MjResult<()> {
        sanitize_relative(name)?;
        self.writer
            .start_file(name.to_string(), options())
            .map_err(zip_err)?;
        self.writer.write_all(data).ctx(format!("zip write {name}"))
    }

    pub fn add_file(&mut self, name: &str, path: &Path) -> MjResult<()> {
        sanitize_relative(name)?;
        self.writer
            .start_file(name.to_string(), options())
            .map_err(zip_err)?;
        let mut f = File::open(path).ctx_path("open", path)?;
        io::copy(&mut f, &mut self.writer).ctx_path("zip copy", path)?;
        Ok(())
    }

    /// Finish the archive, fsync, rename into place. Returns final file size.
    pub fn finish(self) -> MjResult<u64> {
        let buf = self.writer.finish().map_err(zip_err)?;
        let file = buf
            .into_inner()
            .map_err(|e| MjError::io(e.into_error(), "flush zip"))?;
        file.sync_all().ctx_path("fsync", &self.tmp)?;
        drop(file);
        fs::rename(&self.tmp, &self.dst).ctx_path("rename to", &self.dst)?;
        Ok(fs::metadata(&self.dst).ctx_path("stat", &self.dst)?.len())
    }
}

#[derive(Debug, Clone)]
pub struct FullPackInfo {
    pub size: u64,
    pub index: ResIndex,
}

/// Build a full resource package: all files of `src` + generated `_index.json`.
pub fn pack_full(src: &Path, version: &str, out_zip: &Path) -> MjResult<FullPackInfo> {
    let index = build_index(src, version)?;
    let index_json = serde_json::to_vec_pretty(&index)
        .map_err(|e| MjError::new(ErrorCode::IndexInvalid, e.to_string()))?;
    let mut z = ZipOut::create(out_zip)?;
    for e in walk_files(src)? {
        if is_reserved(&e.rel) {
            continue;
        }
        z.add_file(&e.rel, &e.abs)?;
    }
    z.add_bytes(INDEX_FILE, &index_json)?;
    let size = z.finish()?;
    Ok(FullPackInfo { size, index })
}
