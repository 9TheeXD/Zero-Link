use anyhow::{Context, Result};
use serde::{Serialize, de::DeserializeOwned};
use std::{fs, io, io::Write, path::Path};
use tempfile::NamedTempFile;

/// `None` only if the file does not exist. An unreadable or corrupt file is an error.
pub fn read<T: DeserializeOwned>(path: &Path) -> Result<Option<T>> {
    let bytes = match fs::read(path) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(None),
        bytes => bytes.with_context(|| format!("Cannot read {}", path.display()))?,
    };
    let value = serde_json::from_slice(&bytes);
    value.with_context(|| format!("{} is corrupt", path.display()))
}

/// Replaces the file in one step, readable by the owner only (tempfile creates it 0600 on Unix).
pub fn write(path: &Path, value: &impl Serialize) -> Result<()> {
    let save = || -> Result<()> {
        let mut file = NamedTempFile::new_in(path.parent().context("no parent directory")?)?;
        file.write_all(&serde_json::to_vec(value)?)?;
        file.as_file().sync_all()?;
        file.persist(path)?;
        Ok(())
    };
    save().with_context(|| format!("Cannot write {}", path.display()))
}
