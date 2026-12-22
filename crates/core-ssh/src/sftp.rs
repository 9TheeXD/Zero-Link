//! The files of this device for a peer, with the rights of the user who runs the app.
use crate::process::home;
use russh_sftp::protocol::{
    Attrs, Data, File as Item, FileAttributes, Handle, Name, OpenFlags, Packet, SftpHandle,
    SftpString, Status, StatusCode, Version,
};
use russh_sftp::server::{Handler, StatusReply};
use std::collections::HashMap;
use std::fs::{self, File, OpenOptions};
use std::io::{self, ErrorKind, Result as Io};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, UNIX_EPOCH};

const MAX_READ: u32 = 255 << 10;
const MAX_OPEN: usize = 256;
const POSIX_RENAME: &str = "posix-rename@openssh.com";

type Reply<T> = Result<T, StatusReply>;

#[derive(Default)]
pub struct Sftp {
    open: HashMap<Vec<u8>, Open>,
    next: u64,
}

enum Open {
    File(Arc<File>),
    Folder(std::vec::IntoIter<Item>),
}

/// Runs a file operation where it may take its time.
async fn blocking<T: Send + 'static>(work: impl FnOnce() -> Io<T> + Send + 'static) -> Reply<T> {
    let result = tokio::task::spawn_blocking(work).await;
    result
        .unwrap_or_else(|e| Err(io::Error::other(e)))
        .map_err(|e| {
            let code = match e.kind() {
                ErrorKind::NotFound => StatusCode::NoSuchFile,
                ErrorKind::PermissionDenied => StatusCode::PermissionDenied,
                _ => StatusCode::Failure,
            };
            code.with_message(e.to_string())
        })
}

fn done(id: u32) -> Status {
    Status {
        id,
        status_code: StatusCode::Ok,
        error_message: "Ok".into(),
        language_tag: "en-US".into(),
    }
}

impl Sftp {
    fn keep(&mut self, id: u32, open: Open) -> Reply<Handle> {
        if self.open.len() >= MAX_OPEN {
            return Err(StatusCode::Failure.with_message("Too many open files"));
        }
        self.next += 1;
        let handle = self.next.to_string().into_bytes();
        self.open.insert(handle.clone(), open);
        Ok(Handle {
            id,
            handle: handle.into(),
        })
    }

    fn file(&self, handle: &SftpHandle) -> Reply<Arc<File>> {
        match self.open.get(handle.as_bytes()) {
            Some(Open::File(file)) => Ok(file.clone()),
            _ => Err(StatusCode::Failure.with_message("Not an open file")),
        }
    }
}

impl Handler for Sftp {
    type Error = StatusReply;

    fn unimplemented(&self) -> StatusReply {
        StatusCode::OpUnsupported.into()
    }

    async fn init(&mut self, _: u32, _: HashMap<String, String>) -> Reply<Version> {
        let mut version = Version::new();
        version.extensions.insert(POSIX_RENAME.into(), "1".into());
        Ok(version)
    }

    async fn open(
        &mut self,
        id: u32,
        path: SftpString,
        flags: OpenFlags,
        _: FileAttributes,
    ) -> Reply<Handle> {
        let file = blocking(move || {
            let options = OpenOptions::from(flags);
            #[cfg(unix)]
            let options = {
                use std::os::unix::fs::OpenOptionsExt;
                // A pipe without a writer would block the open for ever.
                let mut options = options;
                options.custom_flags(rustix::fs::OFlags::NONBLOCK.bits() as i32);
                options
            };
            let file = options.open(local(&path)?)?;
            match file.metadata()?.is_dir() {
                true => Err(ErrorKind::IsADirectory.into()),
                false => Ok(file),
            }
        });
        let file = file.await?;
        self.keep(id, Open::File(Arc::new(file)))
    }

    async fn close(&mut self, id: u32, handle: SftpHandle) -> Reply<Status> {
        match self.open.remove(handle.as_bytes()) {
            Some(_) => Ok(done(id)),
            None => Err(StatusCode::Failure.into()),
        }
    }

    async fn read(&mut self, id: u32, handle: SftpHandle, offset: u64, len: u32) -> Reply<Data> {
        let file = self.file(&handle)?;
        let data = blocking(move || {
            let mut data = vec![0; len.min(MAX_READ) as usize];
            let mut filled = 0;
            while filled < data.len() {
                match read_at(&file, &mut data[filled..], offset + filled as u64) {
                    Ok(0) => break,
                    Ok(n) => filled += n,
                    Err(e) if e.kind() == ErrorKind::Interrupted => {}
                    Err(e) => return Err(e),
                }
            }
            data.truncate(filled);
            Ok(data)
        });
        match data.await? {
            data if data.is_empty() && len > 0 => Err(StatusCode::Eof.into()),
            data => Ok(Data { id, data }),
        }
    }

    async fn write(
        &mut self,
        id: u32,
        handle: SftpHandle,
        offset: u64,
        data: Vec<u8>,
    ) -> Reply<Status> {
        let file = self.file(&handle)?;
        let write = move || {
            let mut written = 0;
            while written < data.len() {
                match write_at(&file, &data[written..], offset + written as u64) {
                    Ok(0) => return Err(ErrorKind::WriteZero.into()),
                    Ok(n) => written += n,
                    Err(e) if e.kind() == ErrorKind::Interrupted => {}
                    Err(e) => return Err(e),
                }
            }
            Ok(())
        };
        blocking(write).await.map(|()| done(id))
    }

    async fn lstat(&mut self, id: u32, path: SftpString) -> Reply<Attrs> {
        let attrs = blocking(move || attributes(&path, |path| path.symlink_metadata())).await?;
        Ok(Attrs { id, attrs })
    }

    async fn stat(&mut self, id: u32, path: SftpString) -> Reply<Attrs> {
        let attrs = blocking(move || attributes(&path, |path| path.metadata())).await?;
        Ok(Attrs { id, attrs })
    }

    async fn fstat(&mut self, id: u32, handle: SftpHandle) -> Reply<Attrs> {
        let file = self.file(&handle)?;
        let metadata = blocking(move || file.metadata()).await?;
        Ok(Attrs {
            id,
            attrs: (&metadata).into(),
        })
    }

    async fn setstat(&mut self, id: u32, path: SftpString, to: FileAttributes) -> Reply<Status> {
        let set = move || {
            let mut options = OpenOptions::new();
            // Unix sets times through any descriptor, and a folder cannot be opened for writing.
            let options = options
                .read(cfg!(unix))
                .write(cfg!(windows) || to.size.is_some());
            set_attributes(&options.open(local(&path)?)?, &to)
        };
        blocking(set).await.map(|()| done(id))
    }

    async fn fsetstat(&mut self, id: u32, handle: SftpHandle, to: FileAttributes) -> Reply<Status> {
        let file = self.file(&handle)?;
        blocking(move || set_attributes(&file, &to))
            .await
            .map(|()| done(id))
    }

    async fn opendir(&mut self, id: u32, path: SftpString) -> Reply<Handle> {
        let items = blocking(move || {
            #[cfg(windows)]
            if absolute(&path)? == "/" {
                return Ok(drives());
            }
            let mut items = vec![];
            for entry in fs::read_dir(local(&path)?)? {
                let entry = entry?;
                // One that vanished or may not be seen is no reason to hide the others.
                let Ok(metadata) = entry.metadata() else {
                    continue;
                };
                items.push(Item::new(name(entry.file_name()), (&metadata).into()));
            }
            Ok(items)
        });
        let items = items.await?;
        self.keep(id, Open::Folder(items.into_iter()))
    }

    async fn readdir(&mut self, id: u32, handle: SftpHandle) -> Reply<Name> {
        let Some(Open::Folder(items)) = self.open.get_mut(handle.as_bytes()) else {
            return Err(StatusCode::Failure.with_message("Not an open folder"));
        };
        let files: Vec<Item> = items.take(100).collect();
        if files.is_empty() {
            return Err(StatusCode::Eof.into());
        }
        Ok(Name { id, files })
    }

    async fn remove(&mut self, id: u32, path: SftpString) -> Reply<Status> {
        blocking(move || fs::remove_file(local(&path)?))
            .await
            .map(|()| done(id))
    }

    async fn mkdir(&mut self, id: u32, path: SftpString, _: FileAttributes) -> Reply<Status> {
        blocking(move || fs::create_dir(local(&path)?))
            .await
            .map(|()| done(id))
    }

    async fn rmdir(&mut self, id: u32, path: SftpString) -> Reply<Status> {
        blocking(move || fs::remove_dir(local(&path)?))
            .await
            .map(|()| done(id))
    }

    async fn realpath(&mut self, id: u32, path: SftpString) -> Reply<Name> {
        let path = blocking(move || {
            #[cfg(unix)]
            {
                let path = local(&path)?;
                Ok(name(path.canonicalize().unwrap_or(path).into()))
            }
            #[cfg(windows)]
            Ok(SftpString::from(absolute(&path)?))
        });
        Ok(Name {
            id,
            files: vec![Item::dummy(path.await?)],
        })
    }

    async fn rename(&mut self, id: u32, from: SftpString, to: SftpString) -> Reply<Status> {
        let rename = move || {
            let to = local(&to)?;
            // This version of SFTP never replaces a file. Clients that want that say posix-rename.
            match to.symlink_metadata() {
                Ok(_) => Err(ErrorKind::AlreadyExists.into()),
                Err(_) => fs::rename(local(&from)?, to),
            }
        };
        blocking(rename).await.map(|()| done(id))
    }

    async fn readlink(&mut self, id: u32, path: SftpString) -> Reply<Name> {
        let target = blocking(move || fs::read_link(local(&path)?)).await?;
        Ok(Name {
            id,
            files: vec![Item::dummy(name(target.into()))],
        })
    }

    async fn extended(&mut self, id: u32, request: String, data: Vec<u8>) -> Reply<Packet> {
        if request != POSIX_RENAME {
            return Err(StatusCode::OpUnsupported.into());
        }
        let mut strings = data.as_slice();
        let (Some(from), Some(to)) = (string(&mut strings), string(&mut strings)) else {
            return Err(StatusCode::BadMessage.into());
        };
        blocking(move || fs::rename(local(&from)?, local(&to)?)).await?;
        Ok(done(id).into())
    }
}

/// Takes a length-prefixed string off the front.
fn string(data: &mut &[u8]) -> Option<SftpString> {
    let (length, rest) = data.split_first_chunk::<4>()?;
    let (string, rest) = rest.split_at_checked(u32::from_be_bytes(*length) as usize)?;
    *data = rest;
    Some(string.into())
}

fn attributes(path: &SftpString, read: fn(&Path) -> Io<fs::Metadata>) -> Io<FileAttributes> {
    #[cfg(windows)]
    if absolute(path)? == "/" {
        return Ok(FileAttributes::dummy());
    }
    Ok((&read(&local(path)?)?).into())
}

fn set_attributes(file: &File, to: &FileAttributes) -> Io<()> {
    if let Some(size) = to.size {
        file.set_len(size)?;
    }
    #[cfg(unix)]
    if let Some(mode) = to.permissions {
        use std::os::unix::fs::PermissionsExt;
        file.set_permissions(fs::Permissions::from_mode(mode & 0o7777))?;
    }
    if let (Some(accessed), Some(modified)) = (to.atime, to.mtime) {
        let time = |seconds: u32| UNIX_EPOCH + Duration::from_secs(seconds.into());
        let times = fs::FileTimes::new().set_accessed(time(accessed));
        file.set_times(times.set_modified(time(modified)))?;
    }
    Ok(())
}

#[cfg(unix)]
use std::os::unix::fs::FileExt;
#[cfg(windows)]
use std::os::windows::fs::FileExt;

#[cfg(unix)]
fn read_at(file: &File, data: &mut [u8], offset: u64) -> Io<usize> {
    file.read_at(data, offset)
}
#[cfg(unix)]
fn write_at(file: &File, data: &[u8], offset: u64) -> Io<usize> {
    file.write_at(data, offset)
}
#[cfg(windows)]
fn read_at(file: &File, data: &mut [u8], offset: u64) -> Io<usize> {
    file.seek_read(data, offset)
}
#[cfg(windows)]
fn write_at(file: &File, data: &[u8], offset: u64) -> Io<usize> {
    file.seek_write(data, offset)
}

#[cfg(unix)]
fn name(name: std::ffi::OsString) -> SftpString {
    name.into()
}
#[cfg(windows)]
fn name(name: std::ffi::OsString) -> SftpString {
    name.to_string_lossy().replace('\\', "/").into()
}

#[cfg(unix)]
fn local(path: &SftpString) -> Io<PathBuf> {
    Ok(home().unwrap_or("/".into()).join(path))
}

#[cfg(windows)]
fn local(path: &SftpString) -> Io<PathBuf> {
    windows::local(&absolute(path)?).ok_or(ErrorKind::NotFound.into())
}

#[cfg(windows)]
fn absolute(path: &SftpString) -> Io<String> {
    let home = home().unwrap_or_default();
    let path = path.to_str().map_err(io::Error::other)?;
    Ok(windows::absolute(path, &home.to_string_lossy()))
}

#[cfg(windows)]
fn drives() -> Vec<Item> {
    // SAFETY: takes nothing and returns a number.
    let mask = unsafe { ::windows::Win32::Storage::FileSystem::GetLogicalDrives() };
    let present = ('A'..='Z')
        .enumerate()
        .filter(|(i, _)| mask & (1 << i) != 0);
    present
        .map(|(_, drive)| Item::new(format!("{drive}:"), FileAttributes::dummy()))
        .collect()
}

/// As in OpenSSH for Windows, `/` holds the drives and `/C:/Users` is `C:\Users`.
#[cfg(any(windows, test))]
mod windows {
    use std::path::PathBuf;

    /// Resolves `.`, `..` and what is relative to `home`, and gives one spelling to one path.
    pub fn absolute(path: &str, home: &str) -> String {
        let path = path.replace('\\', "/");
        let rooted = path.starts_with('/') || path.get(1..2) == Some(":");
        let whole = if rooted {
            path
        } else {
            format!("{}/{path}", home.replace('\\', "/"))
        };
        let mut parts: Vec<&str> = vec![];
        for part in whole.split('/') {
            match part {
                "" | "." => {}
                ".." => drop(parts.pop()),
                part => parts.push(part),
            }
        }
        format!("/{}", parts.join("/"))
    }

    /// `None` for the list of drives, and for names that mean a device or a stream.
    pub fn local(absolute: &str) -> Option<PathBuf> {
        let mut parts = absolute.split('/').filter(|part| !part.is_empty());
        let drive = parts.next()?;
        if !matches!(drive.as_bytes(), [letter, b':'] if letter.is_ascii_alphabetic()) {
            return None;
        }
        let mut path = format!("{drive}\\");
        for (i, part) in parts.enumerate() {
            crate::names::check(part.as_bytes(), true)?;
            path += if i > 0 { "\\" } else { "" };
            path += part;
        }
        Some(path.into())
    }
}

#[cfg(test)]
mod tests {
    use super::windows::{absolute, local};

    #[cfg(unix)]
    #[tokio::test]
    async fn a_pipe_nobody_writes_to_does_not_hang() {
        use super::*;
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("pipe");
        let mut mkfifo = std::process::Command::new("mkfifo");
        assert!(mkfifo.arg(&path).status().unwrap().success());
        let path = SftpString::from(path.into_os_string());
        let mut sftp = Sftp::default();
        let open = sftp.open(1, path, OpenFlags::READ, FileAttributes::empty());
        let open = tokio::time::timeout(Duration::from_secs(5), open).await;
        assert!(open.expect("it hangs").is_ok());
    }

    #[test]
    fn windows_paths_are_those_of_openssh() {
        let path = |path| absolute(path, r"C:\Users\me");
        assert_eq!(path("."), "/C:/Users/me");
        assert_eq!(path(".."), "/C:/Users");
        assert_eq!(path("/"), "/");
        assert_eq!(path("/C:/a/../.."), "/");
        assert_eq!(path("/../../D:/x/./y/"), "/D:/x/y");
        assert_eq!(path(r"D:\x"), "/D:/x");
        assert_eq!(path("a/b"), "/C:/Users/me/a/b");
        let local = |path| local(path).map(|p| p.to_string_lossy().into_owned());
        assert_eq!(local("/C:").as_deref(), Some(r"C:\"));
        assert_eq!(local("/C:/a/b").as_deref(), Some(r"C:\a\b"));
        for path in [
            "/",
            "/x",
            "/CC:/x",
            "/C:/a:b",
            "/C:/NUL",
            "/C:/a/con.txt",
            "/?/x",
            "/C:/a.",
        ] {
            assert_eq!(local(path), None, "{path}");
        }
    }
}
