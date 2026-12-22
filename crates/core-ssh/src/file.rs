use crate::messages::{DATA_ERROR, detailed};
use anyhow::Result;
use std::{fs, io, io::Write, path::Path};
use tempfile::NamedTempFile;
use zeroize::Zeroizing;

/// `None` only if the file does not exist.
pub fn read(path: &Path) -> Result<Option<Zeroizing<String>>> {
    match fs::read_to_string(path) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(detailed(DATA_ERROR, format!("{}: {e}", path.display()))),
        Ok(text) => Ok(Some(text.into())),
    }
}

/// Replaces the file in one step, readable by the owner only (tempfile creates it 0600 on Unix).
pub fn write(path: &Path, text: &str) -> Result<()> {
    let save = || -> io::Result<()> {
        let mut file = NamedTempFile::new_in(path.parent().unwrap_or(Path::new(".")))?;
        file.write_all(text.as_bytes())?;
        file.as_file().sync_all()?;
        file.persist(path)?;
        Ok(())
    };
    save().map_err(|e| detailed(DATA_ERROR, format!("{}: {e}", path.display())))
}
