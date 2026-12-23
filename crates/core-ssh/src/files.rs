use crate::messages::*;
use crate::names::{join, last, local};
use anyhow::{Error, Result, anyhow, ensure};
use futures_util::{StreamExt, TryStreamExt, stream};
use ring::digest::{SHA256, digest};
use russh_sftp::client::{Config, SftpSession, error::Error as SftpError};
use russh_sftp::protocol::{FileAttributes, FileType, OpenFlags, StatusCode};
use std::collections::HashSet;
use std::fs::Metadata;
use std::io::{ErrorKind, SeekFrom};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use tokio::fs;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncSeekExt, AsyncWrite, AsyncWriteExt};

/// Files of a folder copied at the same time, so that small ones do not wait for each other.
const PARALLEL: usize = 8;
const CHUNK: usize = 256 << 10;
/// Longer than any real path. Without it a hostile server could nest folders for ever.
const MAX_PATH: usize = 16 << 10;

/// The files at the other side of a [`Client`](crate::Client). Dropping a future cancels what it
/// does.
pub struct Files {
    sftp: SftpSession,
    origin: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    File,
    Folder,
    Link,
    Other,
}

#[derive(Clone, Debug)]
pub struct Entry {
    /// For the other calls. It may not be UTF-8.
    pub path: Vec<u8>,
    /// For the user to read.
    pub name: String,
    pub kind: Kind,
    pub size: u64,
    /// Seconds since 1970.
    pub modified: u32,
    /// The nine Unix permission bits and the three above them.
    pub permissions: u32,
}

impl Entry {
    fn new(path: Vec<u8>, attributes: &FileAttributes) -> Self {
        Self {
            name: String::from_utf8_lossy(last(&path)).into_owned(),
            kind: match attributes.file_type() {
                FileType::Dir => Kind::Folder,
                FileType::File => Kind::File,
                FileType::Symlink => Kind::Link,
                FileType::Other => Kind::Other,
            },
            size: attributes.len(),
            modified: attributes.mtime.unwrap_or(0),
            permissions: attributes.permissions.unwrap_or(0) & 0o7777,
            path,
        }
    }
}

/// Bytes copied so far, of all files together.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Progress {
    pub done: u64,
    pub total: u64,
}

#[derive(Debug)]
pub struct Copied<P> {
    pub path: P,
    /// What was left out of a folder: links, devices, and names this device cannot hold.
    pub skipped: Vec<String>,
}

/// How far one copy has come. Dropping the copy pauses it, and the same copy started again with the
/// same `Transfer` goes on where it stopped, also after a new connection.
#[derive(Default)]
pub struct Transfer {
    /// The sources of the files that are complete.
    finished: Mutex<HashSet<Vec<u8>>>,
    parts: Mutex<HashSet<Part>>,
}

#[derive(Clone, PartialEq, Eq, Hash)]
enum Part {
    Here(PathBuf),
    There(Vec<u8>),
}

impl Transfer {
    fn is_finished(&self, source: &[u8]) -> bool {
        self.finished.lock().unwrap().contains(source)
    }

    fn start(&self, part: Part) {
        self.parts.lock().unwrap().insert(part);
    }

    fn finish(&self, source: &[u8], part: Part) {
        self.finished.lock().unwrap().insert(source.into());
        self.parts.lock().unwrap().remove(&part);
    }

    /// Removes the partial files of a copy that nobody will continue. Those of an upload need
    /// `files`.
    pub async fn discard(&self, files: Option<&Files>) -> Result<()> {
        let parts: Vec<_> = self.parts.lock().unwrap().iter().cloned().collect();
        for part in parts {
            match (&part, files) {
                (Part::Here(path), _) => match fs::remove_file(path).await {
                    Err(e) if e.kind() != ErrorKind::NotFound => return Err(failed(path, e)),
                    _ => {}
                },
                (Part::There(path), Some(files)) if files.exists(path).await? => {
                    files.sftp.remove_file(path).await.map_err(remote)?;
                }
                (Part::There(_), Some(_)) => {}
                (Part::There(_), None) => continue,
            }
            self.parts.lock().unwrap().remove(&part);
        }
        Ok(())
    }
}

struct Item<F, T> {
    from: F,
    to: T,
    size: u64,
    /// Changes when the contents do, so that a partial file is never continued with others.
    version: u128,
}

impl Files {
    pub(crate) async fn open<S>(stream: S, origin: String) -> Result<Self>
    where
        S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
    {
        let config = Config {
            max_concurrent_writes: 64,
            // Only for a server that hangs: a lost connection ends every request at once.
            request_timeout_secs: 120,
            ..Default::default()
        };
        let sftp = SftpSession::new_with_config(stream, config).await;
        Ok(Self {
            sftp: sftp.map_err(|e| detailed(REFUSED, e))?,
            origin,
        })
    }

    /// The folder a login starts in.
    pub async fn home(&self) -> Result<Vec<u8>> {
        Ok(self
            .sftp
            .canonicalize(".")
            .await
            .map_err(remote)?
            .into_bytes())
    }

    pub async fn list(&self, folder: &[u8]) -> Result<Vec<Entry>> {
        let entries = self.sftp.read_dir(folder).await.map_err(remote)?;
        // Nothing, or a separator, is no name but an attempt to lead somewhere else.
        let entries = entries.filter(|e| {
            let name = e.file_name();
            !name.is_empty() && !name.contains(&b'/')
        });
        let entries = entries.map(|e| Entry::new(join(folder, &e.file_name()), &e.metadata()));
        Ok(entries.collect())
    }

    /// Follows links.
    pub async fn stat(&self, path: &[u8]) -> Result<Entry> {
        let attributes = self.sftp.metadata(path).await.map_err(remote)?;
        Ok(Entry::new(path.into(), &attributes))
    }

    pub async fn create_folder(&self, path: &[u8]) -> Result<()> {
        self.sftp.create_dir(path).await.map_err(remote)
    }

    pub async fn rename(&self, from: &[u8], to: &[u8]) -> Result<()> {
        ensure!(!self.exists(to).await?, EXISTS); // a few servers would replace it
        self.sftp.rename(from, to).await.map_err(remote)
    }

    /// Removes a file, a link, or an empty folder. With `recursive`, a folder with everything in
    /// it, but never what its links lead to.
    pub async fn remove(&self, path: &[u8], recursive: bool) -> Result<()> {
        ensure!(!last(path).is_empty(), BAD_NAME); // not the whole disk
        let attributes = self.sftp.symlink_metadata(path).await.map_err(remote)?;
        if !attributes.is_dir() {
            return self.sftp.remove_file(path).await.map_err(remote);
        }
        let mut folders = vec![path.to_vec()];
        let mut next = 0;
        while recursive && next < folders.len() {
            for entry in self.children(&folders[next]).await? {
                match entry.kind {
                    Kind::Folder => folders.push(entry.path),
                    _ => self.sftp.remove_file(entry.path).await.map_err(remote)?,
                }
            }
            next += 1;
        }
        for folder in folders.into_iter().rev() {
            self.sftp.remove_dir(folder).await.map_err(remote)?;
        }
        Ok(())
    }

    /// Copies a file, or a folder with everything in it, into the local folder `into`. Without
    /// `overwrite` nothing is copied if a file is already there.
    pub async fn download(
        &self,
        path: &[u8],
        into: &Path,
        overwrite: bool,
        transfer: &Transfer,
        progress: impl Fn(Progress) + Sync,
    ) -> Result<Copied<PathBuf>> {
        let name = local(last(path)).ok_or_else(|| bad_name(last(path)))?;
        let root = self.stat(path).await?;
        let target = into.join(name);
        let mut folders = vec![];
        let mut files = vec![];
        let mut skipped = vec![];
        let mut taken = HashSet::new();
        let mut waiting = vec![(root, target.clone())];
        while let Some((entry, to)) = waiting.pop() {
            // Two names of the other side can be one here, when only their case differs.
            let same = to.to_string_lossy().into_owned();
            if !taken.insert(if cfg!(windows) {
                same.to_lowercase()
            } else {
                same
            }) {
                skipped.push(entry.name);
                continue;
            }
            match entry.kind {
                Kind::File => files.push(Item {
                    from: entry.path,
                    to,
                    size: entry.size,
                    version: entry.modified.into(),
                }),
                Kind::Folder => {
                    for child in self.children(&entry.path).await? {
                        match local(last(&child.path)) {
                            Some(name) => waiting.push((child, to.join(name))),
                            None => skipped.push(child.name),
                        }
                    }
                    folders.push(to);
                }
                _ => skipped.push(entry.name),
            }
        }
        for item in files.iter().filter(|_| !overwrite) {
            let exists = item.to.exists() && !transfer.is_finished(&item.from);
            ensure!(!exists, detailed(EXISTS, item.to.display()));
        }
        for folder in folders {
            fs::create_dir_all(&folder)
                .await
                .map_err(|e| failed(&folder, e))?;
        }
        let progress = Counter::new(files.iter().map(|f| f.size).sum(), &progress);
        stream::iter(files)
            .map(Ok::<_, Error>)
            .try_for_each_concurrent(PARALLEL, |item| {
                let progress = &progress;
                async move {
                    if transfer.is_finished(&item.from) {
                        progress.add(item.size);
                        return Ok(());
                    }
                    self.fetch(&item, overwrite, transfer, progress).await
                }
            })
            .await?;
        Ok(Copied {
            path: target,
            skipped,
        })
    }

    async fn fetch(
        &self,
        item: &Item<Vec<u8>, PathBuf>,
        overwrite: bool,
        transfer: &Transfer,
        progress: &Counter<'_>,
    ) -> Result<()> {
        let part = item.to.with_file_name(self.part(&item.from, item));
        let io = |e| failed(&part, e);
        let mut from = self.sftp.open(&item.from).await.map_err(remote)?;
        transfer.start(Part::Here(part.clone()));
        // Not in the background, where it could still create the file after `discard`.
        let mut to = std::fs::OpenOptions::new();
        let to = to.create(true).write(true).truncate(false).open(&part);
        let mut to = fs::File::from_std(to.map_err(io)?);
        let mut done = to.metadata().await.map_err(io)?.len();
        if done > item.size {
            to.set_len(0).await.map_err(io)?;
            done = 0;
        }
        to.seek(SeekFrom::Start(done)).await.map_err(io)?;
        from.seek(SeekFrom::Start(done)).await.map_err(broken)?;
        progress.add(done);
        let mut buffer = vec![0; CHUNK];
        loop {
            let n = from.read(&mut buffer).await.map_err(broken)?;
            done += n as u64;
            // Checked for each part: a hostile server could send for ever.
            if done > item.size || (n == 0 && done < item.size) {
                drop(to);
                let _ = fs::remove_file(&part).await;
                return Err(detailed(CHANGED, item.to.display()));
            }
            if n == 0 {
                break;
            }
            to.write_all(&buffer[..n]).await.map_err(io)?;
            progress.add(n as u64);
        }
        to.flush().await.map_err(io)?;
        drop(to);
        let _ = from.close().await;
        ensure!(
            overwrite || !item.to.exists(),
            detailed(EXISTS, item.to.display())
        );
        fs::rename(&part, &item.to)
            .await
            .map_err(|e| failed(&item.to, e))?;
        transfer.finish(&item.from, Part::Here(part));
        Ok(())
    }

    /// Copies a local file, or a folder with everything in it, into the folder `into` of the other
    /// side. Without `overwrite` nothing is copied if a file is already there.
    pub async fn upload(
        &self,
        path: &Path,
        into: &[u8],
        overwrite: bool,
        transfer: &Transfer,
        progress: impl Fn(Progress) + Sync,
    ) -> Result<Copied<Vec<u8>>> {
        let name = path
            .file_name()
            .ok_or_else(|| detailed(BAD_NAME, path.display()))?;
        let root = fs::metadata(path).await.map_err(|e| failed(path, e))?;
        let target = join(into, name.as_encoded_bytes());
        let mut folders = vec![];
        let mut files = vec![];
        let mut skipped = vec![];
        let mut waiting = vec![(path.to_path_buf(), root, target.clone())];
        while let Some((from, metadata, to)) = waiting.pop() {
            if metadata.is_file() {
                let (size, version) = (metadata.len(), version(&metadata));
                files.push(Item {
                    from,
                    to,
                    size,
                    version,
                });
            } else if metadata.is_dir() {
                let io = |e| failed(&from, e);
                let mut children = fs::read_dir(&from).await.map_err(io)?;
                while let Some(child) = children.next_entry().await.map_err(io)? {
                    // Does not follow links.
                    let metadata = child
                        .metadata()
                        .await
                        .map_err(|e| failed(&child.path(), e))?;
                    let to = join(&to, child.file_name().as_encoded_bytes());
                    waiting.push((child.path(), metadata, to));
                }
                folders.push(to);
            } else {
                skipped.push(from.display().to_string());
            }
        }
        for item in files.iter().filter(|_| !overwrite) {
            let shown = String::from_utf8_lossy(&item.to);
            let exists = self.exists(&item.to).await? && !transfer.is_finished(source(&item.from));
            ensure!(!exists, detailed(EXISTS, shown));
        }
        for folder in folders {
            // SFTP has no code for a folder that is already there.
            if let Err(e) = self.sftp.create_dir(&folder).await {
                let there = self.sftp.metadata(&folder).await;
                ensure!(there.is_ok_and(|a| a.is_dir()), remote(e));
            }
        }
        let progress = Counter::new(files.iter().map(|f| f.size).sum(), &progress);
        stream::iter(files)
            .map(Ok::<_, Error>)
            .try_for_each_concurrent(PARALLEL, |item| {
                let progress = &progress;
                async move {
                    if transfer.is_finished(source(&item.from)) {
                        progress.add(item.size);
                        return Ok(());
                    }
                    self.send(&item, overwrite, transfer, progress).await
                }
            })
            .await?;
        Ok(Copied {
            path: target,
            skipped,
        })
    }

    async fn send(
        &self,
        item: &Item<PathBuf, Vec<u8>>,
        overwrite: bool,
        transfer: &Transfer,
        progress: &Counter<'_>,
    ) -> Result<()> {
        let io = |e| failed(&item.from, e);
        let folder = &item.to[..item.to.len() - last(&item.to).len()];
        let id = [source(&item.from), &item.to].concat();
        let part = join(folder, self.part(&id, item).as_bytes());
        let mut from = fs::File::open(&item.from).await.map_err(io)?;
        let mut done = match self.sftp.metadata(&part).await {
            Ok(attributes) if attributes.len() <= item.size => attributes.len(),
            _ => 0,
        };
        let mut flags = OpenFlags::WRITE | OpenFlags::CREATE;
        if done == 0 {
            flags |= OpenFlags::TRUNCATE;
        }
        transfer.start(Part::There(part.clone()));
        let mut to = self
            .sftp
            .open_with_flags(&part, flags)
            .await
            .map_err(remote)?;
        from.seek(SeekFrom::Start(done)).await.map_err(io)?;
        to.seek(SeekFrom::Start(done)).await.map_err(broken)?;
        progress.add(done);
        let mut buffer = vec![0; CHUNK];
        loop {
            let n = from.read(&mut buffer).await.map_err(io)?;
            if n == 0 {
                break;
            }
            done += n as u64;
            ensure!(done <= item.size, detailed(CHANGED, item.from.display()));
            to.write_all(&buffer[..n]).await.map_err(broken)?;
            progress.add(n as u64);
        }
        to.shutdown().await.map_err(broken)?;
        let sent = self.sftp.metadata(&part).await.map_err(remote)?.len();
        if done != item.size || sent != item.size {
            let _ = self.sftp.remove_file(&part).await;
            return Err(detailed(CHANGED, item.from.display()));
        }
        let mut renamed = false;
        if self.exists(&item.to).await? {
            let shown = String::from_utf8_lossy(&item.to);
            ensure!(overwrite, detailed(EXISTS, shown));
            let rename = self.sftp.posix_rename(&part, &item.to).await;
            renamed = rename.map_err(remote)?;
            if !renamed {
                self.sftp.remove_file(&item.to).await.map_err(remote)?;
            }
        }
        if !renamed {
            let rename = self.sftp.rename(&part, &item.to).await;
            rename.map_err(remote)?;
        }
        transfer.finish(source(&item.from), Part::There(part));
        Ok(())
    }

    /// The same copy always gets the same partial file, and never one of something else.
    fn part<F, T>(&self, source: &[u8], item: &Item<F, T>) -> String {
        let id = format!("{}\0{}\0{}\0", self.origin, item.size, item.version);
        let hash = digest(&SHA256, &[id.as_bytes(), source].concat());
        let hash = hash.as_ref()[..8].iter().map(|b| format!("{b:02x}"));
        format!(".{}.zlpart", hash.collect::<String>())
    }

    async fn children(&self, folder: &[u8]) -> Result<Vec<Entry>> {
        ensure!(
            folder.len() < MAX_PATH,
            detailed(REMOTE_FILES, "The path is too long")
        );
        self.list(folder).await
    }

    async fn exists(&self, path: &[u8]) -> Result<bool> {
        match self.sftp.symlink_metadata(path).await {
            Ok(_) => Ok(true),
            Err(SftpError::Status(s)) if s.status_code == StatusCode::NoSuchFile => Ok(false),
            Err(e) => Err(remote(e)),
        }
    }
}

struct Counter<'a> {
    done: AtomicU64,
    total: u64,
    report: &'a (dyn Fn(Progress) + Sync),
}

impl<'a> Counter<'a> {
    fn new(total: u64, report: &'a (dyn Fn(Progress) + Sync)) -> Self {
        report(Progress { done: 0, total });
        Self {
            done: 0.into(),
            total,
            report,
        }
    }

    fn add(&self, bytes: u64) {
        let done = self.done.fetch_add(bytes, Relaxed) + bytes;
        (self.report)(Progress {
            done,
            total: self.total,
        });
    }
}

fn source(path: &Path) -> &[u8] {
    path.as_os_str().as_encoded_bytes()
}

fn version(metadata: &Metadata) -> u128 {
    let modified = metadata.modified().ok();
    let since = modified.and_then(|m| m.duration_since(std::time::UNIX_EPOCH).ok());
    since.map_or(0, |d| d.as_nanos())
}

fn bad_name(name: &[u8]) -> Error {
    detailed(BAD_NAME, String::from_utf8_lossy(name))
}

fn failed(path: &Path, error: std::io::Error) -> Error {
    match error.kind() {
        ErrorKind::NotFound => detailed(NOT_FOUND, path.display()),
        ErrorKind::PermissionDenied => detailed(DENIED, path.display()),
        _ => detailed(LOCAL_FILES, format!("{}: {error}", path.display())),
    }
}

fn remote(error: SftpError) -> Error {
    match &error {
        SftpError::Status(s) if s.status_code == StatusCode::NoSuchFile => anyhow!(NOT_FOUND),
        SftpError::Status(s) if s.status_code == StatusCode::PermissionDenied => anyhow!(DENIED),
        _ => detailed(REMOTE_FILES, error),
    }
}

fn broken(error: std::io::Error) -> Error {
    detailed(REMOTE_FILES, error)
}
