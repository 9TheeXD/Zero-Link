//! Pictures and sound of another device as a camera and a microphone that any program here can use.
//! Windows 11 makes a camera of the library `virtual-camera`, which setup registers. A microphone
//! needs a signed driver, so its owner installs VB-CABLE: what plays into one end of it is a
//! microphone at the other.
use super::decode::Surface;
use super::gpu::describe;
use super::mft::MediaFoundation;
use super::sound::{Speaker, cable};
use super::yuv::to_nv12;
use crate::sound::Fill;
use anyhow::{Context, Result, bail};
use shared::{CLASS, SIZE, Shared, USER};
use std::time::{Duration, Instant};
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::LibraryLoader::{GetProcAddress, LoadLibraryW};
use windows::Win32::System::Registry::{HKEY_LOCAL_MACHINE, RRF_RT_REG_SZ, RegGetValueW};
use windows::core::{GUID, HRESULT, HSTRING, PCWSTR, s, w};

#[path = "../../../virtual-camera/src/shared.rs"]
mod shared;

/// What programs call it. Windows adds that it is virtual.
const NAME: PCWSTR = w!("Zero Link");

type Create = unsafe extern "system" fn(
    MFVirtualCameraType,
    MFVirtualCameraLifetime,
    MFVirtualCameraAccess,
    PCWSTR,
    PCWSTR,
    *const GUID,
    u32,
    *mut Option<IMFVirtualCamera>,
) -> HRESULT;

/// None on Windows 10, so the app must not need it to start.
fn create() -> Option<Create> {
    unsafe {
        let library = LoadLibraryW(w!("mfsensorgroup.dll")).ok()?;
        let create = GetProcAddress(library, s!("MFCreateVirtualCamera"))?;
        // SAFETY: as its documentation has it.
        Some(std::mem::transmute::<
            unsafe extern "system" fn() -> isize,
            Create,
        >(create))
    }
}

fn class() -> String {
    format!("{{{CLASS:?}}}")
}

/// Whether this is Windows 11 and setup registered the camera.
pub fn has_camera() -> bool {
    let key: HSTRING = format!("SOFTWARE\\Classes\\CLSID\\{}\\InprocServer32", class()).into();
    let kind = RRF_RT_REG_SZ;
    let found = unsafe { RegGetValueW(HKEY_LOCAL_MACHINE, &key, None, kind, None, None, None) };
    create().is_some() && found.is_ok()
}

/// Every program here uses the same.
pub fn has_loopback() -> bool {
    false
}

/// Whether VB-CABLE is installed.
pub fn has_microphone() -> bool {
    cable().is_ok()
}

/// A camera until dropped. It keeps its size, whatever the pictures have: programs ask only once.
pub struct Webcam {
    camera: IMFVirtualCamera,
    user: String,
    size: (u32, u32),
    /// Only while a program looks at it.
    shared: Option<Shared>,
    looked: Instant,
    /// Where the CPU may read a picture.
    copy: Option<ID3D11Texture2D>,
    _media: MediaFoundation,
}

// SAFETY: its objects belong to no thread, and `&mut self` keeps two from using them at once.
unsafe impl Send for Webcam {}

impl Webcam {
    /// Blocks until Windows has it.
    pub fn start(size: (u32, u32)) -> Result<Self> {
        let create = create().context("this needs Windows 11")?;
        if !has_camera() {
            bail!("setup did not install the camera");
        }
        let media = MediaFoundation::start()?;
        let user = shared::user()?;
        let class = HSTRING::from(class());
        let mut camera = None;
        let camera = unsafe {
            create(
                MFVirtualCameraType_SoftwareCameraSource,
                MFVirtualCameraLifetime_Session,
                MFVirtualCameraAccess_CurrentUser,
                NAME,
                PCWSTR(class.as_ptr()),
                std::ptr::null(),
                0,
                &mut camera,
            )
            .ok()?;
            let camera: IMFVirtualCamera = camera.context("no camera")?;
            camera.SetUINT64(&SIZE, u64::from(size.0) << 32 | u64::from(size.1))?;
            camera.SetString(&USER, &HSTRING::from(&*user))?;
            camera
        };
        let webcam = Self {
            camera,
            user,
            size,
            shared: None,
            looked: Instant::now(),
            copy: None,
            _media: media,
        };
        unsafe { webcam.camera.Start(None) }.context("Windows does not start the camera")?;
        Ok(webcam)
    }

    /// Costs nothing while no program looks.
    pub fn push(&mut self, surface: &Surface) -> Result<()> {
        if self.shared.is_none() && self.looked.elapsed() > Duration::from_millis(500) {
            self.looked = Instant::now();
            self.shared = Shared::open(&self.user, self.size).ok();
        }
        // The next program may get another one.
        self.shared.take_if(|shared| !shared.is_watched());
        match &self.shared {
            Some(_) => self.copy(surface),
            None => Ok(()),
        }
    }

    fn copy(&mut self, surface: &Surface) -> Result<()> {
        let texture = surface.texture();
        let mut wanted = describe(texture);
        wanted.Usage = D3D11_USAGE_STAGING;
        wanted.BindFlags = 0;
        wanted.MiscFlags = 0;
        wanted.CPUAccessFlags = D3D11_CPU_ACCESS_READ.0 as u32;
        unsafe {
            let device = texture.GetDevice()?;
            let context = device.GetImmediateContext()?;
            let size = (wanted.Width, wanted.Height);
            // After a lost GPU it is another device.
            let fits = self.copy.take_if(|copy| {
                let old = describe(copy);
                (old.Width, old.Height) == size && copy.GetDevice().is_ok_and(|d| d == device)
            });
            let copy = match fits {
                Some(copy) => copy,
                None => {
                    let mut copy = None;
                    device.CreateTexture2D(&wanted, None, Some(&mut copy))?;
                    copy.context("no staging texture")?
                }
            };
            context.CopyResource(&copy, texture);
            let mut map = D3D11_MAPPED_SUBRESOURCE::default();
            context.Map(&copy, 0, D3D11_MAP_READ, 0, Some(&mut map))?;
            let bytes = map.RowPitch as usize * size.1 as usize;
            // SAFETY: mapped until `Unmap`.
            let rows = std::slice::from_raw_parts(map.pData.cast::<u8>(), bytes);
            if let Some(shared) = &self.shared {
                shared.write(|out| to_nv12(rows, map.RowPitch as usize, size, out, self.size));
            }
            context.Unmap(&copy, 0);
            self.copy = Some(copy);
        }
        Ok(())
    }
}

impl Drop for Webcam {
    fn drop(&mut self) {
        unsafe {
            let _ = self.camera.Remove();
            let _ = self.camera.Shutdown();
        }
    }
}

/// The end of VB-CABLE that takes sound.
pub struct Microphone(String);

impl Microphone {
    pub fn open() -> Result<Self> {
        cable().map(Self)
    }

    pub fn play(&self, fill: Fill) -> Result<Speaker> {
        Speaker::on(Some(self.0.clone()), fill)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::windows::decode::Shared as Picture;
    use crate::windows::gpu::Gpu;

    /// The whole way: the service of Windows loads the library, and this test is the program that
    /// looks. CI registers it and sets `ZL_CAMERA`.
    #[test]
    fn a_program_sees_the_pictures() {
        if !has_camera() || std::env::var_os("ZL_CAMERA").is_none() {
            return eprintln!("skipped: the camera is not registered");
        }
        let size = (1280, 720);
        let mut webcam = Webcam::start(size).unwrap();
        let gpu = Gpu::warp().unwrap();
        let white = Picture::filled(&gpu, size, [255; 4]).unwrap();
        let reader = unsafe {
            let mut wanted = None;
            MFCreateAttributes(&mut wanted, 1).unwrap();
            let wanted = wanted.unwrap();
            let kind = &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE;
            let video = &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_GUID;
            wanted.SetGUID(kind, video).unwrap();
            let (mut found, mut count) = (std::ptr::null_mut(), 0);
            MFEnumDeviceSources(&wanted, &mut found, &mut count).unwrap();
            let found = std::slice::from_raw_parts(found, count as usize);
            let name = |camera: &IMFActivate| {
                let mut name = [0; 200];
                let key = &MF_DEVSOURCE_ATTRIBUTE_FRIENDLY_NAME;
                let _ = camera.GetString(key, &mut name, None);
                String::from_utf16_lossy(&name)
            };
            let mut all = found.iter().flatten();
            let camera = all.find(|c| name(c).contains("Zero Link")).unwrap();
            let source: IMFMediaSource = camera.ActivateObject().unwrap();
            MFCreateSourceReaderFromMediaSource(&source, None).unwrap()
        };
        let first = MF_SOURCE_READER_FIRST_VIDEO_STREAM.0 as u32;
        let start = Instant::now();
        while start.elapsed() < Duration::from_secs(20) {
            webcam.push(&white).unwrap();
            let (mut stream, mut flags, mut time, mut sample) = (0, 0, 0, None);
            let (stream, flags, time) = (&raw mut stream, &raw mut flags, &raw mut time);
            let (stream, flags, time) = (Some(stream), Some(flags), Some(time));
            unsafe { reader.ReadSample(first, 0, stream, flags, time, Some(&mut sample)) }.unwrap();
            let Some(sample) = sample else {
                continue;
            };
            let brightness = super::super::mft::with_bytes(&sample, |data| data[1000]).unwrap();
            if brightness == 235 {
                return;
            }
        }
        panic!("the picture did not arrive");
    }
}
