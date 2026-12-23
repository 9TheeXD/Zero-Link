//! A file that is still arriving. It gets its name when it is complete, and is gone if it never is.
use super::names::numbered;
use std::fs;
use std::io::{ErrorKind, Result, SeekFrom};
use std::path::{Path, PathBuf};
use std::time::Duration;
use tempfile::TempPath;
use tokio::io::{AsyncSeekExt, AsyncWriteExt, BufWriter};

const PREFIX: &str = ".zerolink-";
const SUFFIX: &str = ".part";

pub struct Part {
    pub file: BufWriter<tokio::fs::File>,
    place: Place,
}

enum Place {
    Folder(TempPath, PathBuf),
    #[cfg(target_os = "android")]
    Downloads(crate::android::Download),
}

impl Part {
    /// `name` is where it will be, if that is free.
    pub fn create(folder: &Path, name: &str) -> Result<Self> {
        #[cfg(target_os = "android")]
        if let Some((file, download)) = crate::android::Download::create(name)? {
            return Ok(Self::new(file, Place::Downloads(download)));
        }
        fs::create_dir_all(folder)?;
        let mut builder = tempfile::Builder::new();
        builder.prefix(PREFIX).suffix(SUFFIX);
        // Like any other new file, not for this user alone.
        #[cfg(unix)]
        builder.permissions(std::os::unix::fs::PermissionsExt::from_mode(0o666));
        let (file, path) = builder.tempfile_in(folder)?.into_parts();
        Ok(Self::new(file, Place::Folder(path, folder.join(name))))
    }

    fn new(file: fs::File, place: Place) -> Self {
        let file = BufWriter::with_capacity(256 << 10, file.into());
        Self { file, place }
    }

    /// Waits for what is being written, and says how much there is.
    pub async fn settle(&mut self) -> Result<u64> {
        self.file.flush().await?;
        self.file.seek(SeekFrom::End(0)).await
    }

    /// Everything has to be written. Never replaces a file.
    pub fn finish(self) -> Result<()> {
        drop(self.file);
        let (mut part, wanted) = match self.place {
            Place::Folder(part, wanted) => (part, wanted),
            #[cfg(target_os = "android")]
            Place::Downloads(download) => return download.finish(),
        };
        let name = wanted.file_name().unwrap_or_default().to_string_lossy();
        for number in 0..10_000 {
            let to = wanted.with_file_name(numbered(&name, number));
            part = match part.persist_noclobber(&to) {
                Ok(()) => return Ok(()),
                Err(e) if e.error.kind() == ErrorKind::AlreadyExists || to.exists() => e.path,
                // Some file systems cannot promise it.
                Err(e) => return e.path.persist(&to).map_err(|e| e.error),
            };
        }
        Err(ErrorKind::AlreadyExists.into())
    }
}

/// Removes what an app that was ended left behind. Not what another one may be receiving now.
pub fn clean_up(folder: &Path) {
    for entry in fs::read_dir(folder).into_iter().flatten().flatten() {
        let name = entry.file_name();
        let name = name.to_string_lossy();
        let age = entry.metadata().and_then(|m| m.modified()).ok();
        let age = age.and_then(|at| at.elapsed().ok());
        let old = age.is_some_and(|age| age > Duration::from_secs(24 * 60 * 60));
        if old && name.starts_with(PREFIX) && name.ends_with(SUFFIX) {
            let _ = fs::remove_file(entry.path());
        }
    }
}

#[cfg(all(test, not(any(target_os = "android", target_os = "ios"))))]
mod tests {
    use super::*;

    #[tokio::test]
    async fn a_file_gets_a_free_name_once_it_is_complete() {
        let dir = tempfile::TempDir::new().unwrap();
        let folder = dir.path().join("new");
        for text in ["one", "two"] {
            let mut part = Part::create(&folder, "ก.txt").unwrap();
            part.file.write_all(text.as_bytes()).await.unwrap();
            assert_eq!(part.settle().await.unwrap(), 3);
            part.finish().unwrap();
        }
        drop(Part::create(&folder, "never").unwrap());
        assert_eq!(fs::read_dir(&folder).unwrap().count(), 2);
        assert_eq!(fs::read(folder.join("ก.txt")).unwrap(), b"one");
        assert_eq!(fs::read(folder.join("ก (1).txt")).unwrap(), b"two");
    }
}
