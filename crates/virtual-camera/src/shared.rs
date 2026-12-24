//! The memory through which the app gives pictures to the camera. The camera makes it, because only
//! a service may make one that other sessions see, and only its user may open it. Both sides compile
//! this file.
#![allow(dead_code)]
use std::ptr::{copy_nonoverlapping, slice_from_raw_parts_mut};
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering::*, fence};
use windows::Win32::Foundation::{HANDLE, HLOCAL, INVALID_HANDLE_VALUE, LocalFree};
use windows::Win32::Security::Authorization::{
    ConvertSidToStringSidW, ConvertStringSecurityDescriptorToSecurityDescriptorW, SDDL_REVISION_1,
};
use windows::Win32::Security::{
    GetTokenInformation, PSECURITY_DESCRIPTOR, SECURITY_ATTRIBUTES, TOKEN_QUERY, TOKEN_USER,
    TokenUser,
};
use windows::Win32::System::Memory::*;
use windows::Win32::System::SystemInformation::GetTickCount64;
use windows::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};
use windows::core::{Error, GUID, HSTRING, Owned, PWSTR, Result};

/// Setup registers it.
pub const CLASS: GUID = GUID::from_u128(0x6f1c5f0a_3c1b_4b0e_9d53_7a9f1e0c4d21);
/// What the app tells the camera when it makes it: the size of the picture, as Media Foundation
/// writes sizes, and the security identifier of its user as text.
pub const SIZE: GUID = GUID::from_u128(0x0b4d5c36_7d0e_4f3f_8a5e_52b0c2a9e6f4);
pub const USER: GUID = GUID::from_u128(0x5d9e2a71_1f64_4c8b_b0a7_c3e84f6d1b90);

/// Any larger or odd one is a mistake.
pub const fn is_size((width, height): (u32, u32)) -> bool {
    matches!((width, height), (1280, 720) | (1920, 1080))
}

pub const fn nv12((width, height): (u32, u32)) -> usize {
    width as usize * height as usize / 2 * 3
}

/// The security identifier of the user that runs this.
pub fn user() -> Result<String> {
    unsafe {
        let mut token = HANDLE::default();
        OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token)?;
        let token = Owned::new(token);
        // Room for the longest identifier behind the structure, which needs its alignment.
        let mut found = [0u64; 32];
        let (size, mut used) = (size_of_val(&found) as u32, 0);
        let into = Some(found.as_mut_ptr().cast());
        GetTokenInformation(*token, TokenUser, into, size, &mut used)?;
        let mut text = PWSTR::null();
        let user: &TOKEN_USER = &*found.as_ptr().cast();
        ConvertSidToStringSidW(user.User.Sid, &mut text)?;
        let user = text.to_string();
        LocalFree(Some(HLOCAL(text.0.cast())));
        user.map_err(|_| windows::Win32::Foundation::E_UNEXPECTED.into())
    }
}

/// How long after the last sample somebody counts as watching.
const WATCHED: u64 = 2000;

#[repr(C)]
struct Header {
    /// Odd while the app writes. 0 before the first picture.
    turn: AtomicU32,
    _padding: u32,
    /// `GetTickCount64` when a program asked for a picture last.
    asked: AtomicU64,
}
/// Where the picture starts.
const START: usize = 64;

pub struct Shared {
    view: MEMORY_MAPPED_VIEW_ADDRESS,
    size: usize,
    _mapping: Owned<HANDLE>,
}

// SAFETY: the header is atomic, and a picture that changed while it was read is not used.
unsafe impl Send for Shared {}

impl Shared {
    fn name(user: &str, (width, height): (u32, u32)) -> HSTRING {
        format!("Global\\ZeroLinkCamera-{user}-{width}x{height}").into()
    }

    /// For the camera. `user` is a security identifier.
    pub fn create(user: &str, size: (u32, u32)) -> Result<Self> {
        // It becomes a part of the rules.
        if !user.starts_with("S-1-") || !user[4..].bytes().all(|b| b.is_ascii_digit() || b == b'-')
        {
            return Err(windows::Win32::Foundation::E_INVALIDARG.into());
        }
        let rules = format!("D:P(A;;GA;;;SY)(A;;GA;;;LS)(A;;GRGW;;;{user})");
        let mut descriptor = PSECURITY_DESCRIPTOR::default();
        unsafe {
            ConvertStringSecurityDescriptorToSecurityDescriptorW(
                &HSTRING::from(rules),
                SDDL_REVISION_1,
                &mut descriptor,
                None,
            )?;
            let security = SECURITY_ATTRIBUTES {
                nLength: size_of::<SECURITY_ATTRIBUTES>() as u32,
                lpSecurityDescriptor: descriptor.0,
                bInheritHandle: false.into(),
            };
            let bytes = START + nv12(size);
            let made = CreateFileMappingW(
                INVALID_HANDLE_VALUE,
                Some(&security),
                PAGE_READWRITE,
                0,
                bytes as u32,
                &Self::name(user, size),
            );
            LocalFree(Some(HLOCAL(descriptor.0)));
            Self::map(Owned::new(made?), size)
        }
    }

    /// For the app. Fails while no program uses the camera.
    pub fn open(user: &str, size: (u32, u32)) -> Result<Self> {
        unsafe {
            let access = (FILE_MAP_READ | FILE_MAP_WRITE).0;
            let found = OpenFileMappingW(access, false, &Self::name(user, size))?;
            Self::map(Owned::new(found), size)
        }
    }

    unsafe fn map(mapping: Owned<HANDLE>, size: (u32, u32)) -> Result<Self> {
        let size = nv12(size);
        let access = FILE_MAP_READ | FILE_MAP_WRITE;
        // Fails when it is smaller.
        let view = unsafe { MapViewOfFile(*mapping, access, 0, 0, START + size) };
        if view.Value.is_null() {
            return Err(Error::from_thread());
        }
        Ok(Self {
            view,
            size,
            _mapping: mapping,
        })
    }

    fn header(&self) -> &Header {
        // SAFETY: mapped for as long as this lives, zeroed at first, and only atomics.
        unsafe { &*self.view.Value.cast() }
    }

    fn picture(&self) -> *mut u8 {
        // SAFETY: inside of what is mapped.
        unsafe { self.view.Value.cast::<u8>().add(START) }
    }

    /// Whether a program looks at the camera.
    pub fn is_watched(&self) -> bool {
        let now = unsafe { GetTickCount64() };
        now.saturating_sub(self.header().asked.load(Relaxed)) < WATCHED
    }

    /// Only one writes at a time.
    pub fn write(&self, draw: impl FnOnce(&mut [u8])) {
        let turn = &self.header().turn;
        let before = turn.load(Relaxed) & !1;
        turn.store(before | 1, Relaxed);
        fence(Release);
        // SAFETY: as above. Readers copy and then look at `turn`.
        draw(unsafe { &mut *slice_from_raw_parts_mut(self.picture(), self.size) });
        // Never 0 again.
        turn.store(before.wrapping_add(2).max(2), Release);
    }

    /// Copies the newest picture. False when there is none, or it changed meanwhile.
    pub fn read(&self, copy: &mut Vec<u8>) -> bool {
        let header = self.header();
        header.asked.store(unsafe { GetTickCount64() }, Relaxed);
        for _ in 0..3 {
            let before = header.turn.load(Acquire);
            if before == 0 {
                return false;
            }
            if before % 2 == 1 {
                std::thread::yield_now();
                continue;
            }
            copy.resize(self.size, 0);
            // SAFETY: both have this size.
            unsafe { copy_nonoverlapping(self.picture(), copy.as_mut_ptr(), self.size) };
            fence(Acquire);
            if header.turn.load(Relaxed) == before {
                return true;
            }
        }
        false
    }
}

impl Drop for Shared {
    fn drop(&mut self) {
        let _ = unsafe { UnmapViewOfFile(self.view) };
    }
}
