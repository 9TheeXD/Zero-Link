//! Messages over a named pipe. Both ends are opened for overlapped use, because Windows lets a write on
//! another kind wait for as long as somebody reads.
use anyhow::{Result, ensure};
use serde::{Serialize, de::DeserializeOwned};
use windows::Win32::Foundation::{ERROR_IO_PENDING, HANDLE};
use windows::Win32::Storage::FileSystem::{ReadFile, WriteFile};
use windows::Win32::System::IO::{GetOverlappedResult, OVERLAPPED};
use windows::Win32::System::Pipes::DisconnectNamedPipe;
use windows::Win32::System::Threading::CreateEventW;
use windows::core::Owned;

pub struct Pipe(pub Owned<HANDLE>);

// A handle belongs to the process, not to a thread.
unsafe impl Send for Pipe {}
unsafe impl Sync for Pipe {}

impl Pipe {
    pub fn send(&self, message: &impl Serialize) -> Result<()> {
        let mut bytes = postcard::to_extend(message, vec![0; 4])?;
        let size = u32::try_from(bytes.len() - 4)?;
        bytes[..4].copy_from_slice(&size.to_le_bytes());
        let mut rest = &bytes[..];
        while !rest.is_empty() {
            let done =
                self.finish(|with| unsafe { WriteFile(*self.0, Some(rest), None, Some(with)) })?;
            rest = &rest[done..];
        }
        Ok(())
    }

    /// The next one, of at most `max` bytes.
    pub fn receive<T: DeserializeOwned>(&self, max: usize) -> Result<T> {
        let mut size = [0; 4];
        self.fill(&mut size)?;
        let size = u32::from_le_bytes(size) as usize;
        ensure!(size <= max, "a message of {size} bytes");
        let mut bytes = vec![0; size];
        self.fill(&mut bytes)?;
        Ok(postcard::from_bytes(&bytes)?)
    }

    /// Ends what the other side waits for. Only for the side that made the pipe.
    pub fn end(&self) {
        let _ = unsafe { DisconnectNamedPipe(*self.0) };
    }

    fn fill(&self, bytes: &mut [u8]) -> Result<()> {
        let mut filled = 0;
        while filled < bytes.len() {
            let rest = &mut bytes[filled..];
            let done =
                self.finish(|with| unsafe { ReadFile(*self.0, Some(rest), None, Some(with)) })?;
            ensure!(done > 0, "the pipe is closed");
            filled += done;
        }
        Ok(())
    }

    fn finish(
        &self,
        start: impl FnOnce(*mut OVERLAPPED) -> windows::core::Result<()>,
    ) -> Result<usize> {
        let event = unsafe { Owned::new(CreateEventW(None, true, false, None)?) };
        let mut state = OVERLAPPED {
            hEvent: *event,
            ..Default::default()
        };
        if let Err(e) = start(&mut state)
            && e.code() != ERROR_IO_PENDING.to_hresult()
        {
            return Err(e.into());
        }
        let mut done = 0;
        // Waits, so nothing that it uses goes away before.
        unsafe { GetOverlappedResult(*self.0, &state, &mut done, true) }?;
        Ok(done as usize)
    }
}
