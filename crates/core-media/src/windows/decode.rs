//! H.264 and HEVC through Microsoft's decoders, into textures that Flutter can show.
use super::gpu::{Convert, Gpu, Scaler, describe};
use super::mft::{self, MediaFoundation};
use super::yuv::to_bgra;
use crate::Frame;
use crate::texture::Picture;
use anyhow::{Context, Result, ensure};
use std::sync::{Arc, OnceLock};
use windows::Win32::Foundation::{HANDLE, WAIT_OBJECT_0};
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Graphics::Dxgi::Common::*;
use windows::Win32::Graphics::Dxgi::IDXGIResource;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Com::{CLSCTX_INPROC_SERVER, CoCreateInstance};
use windows::Win32::System::Threading::{CreateEventW, WaitForSingleObject};
use windows::core::{Interface, Owned};

/// One on the screen, one waiting for it, one that the GPU may still be reading, one being drawn.
const SURFACES: usize = 4;

/// A BGRA texture that other devices on this GPU can open.
pub struct Shared {
    texture: ID3D11Texture2D,
    /// Valid as long as the texture.
    handle: isize,
    size: (u32, u32),
}

pub type Surface = Arc<Shared>;

// SAFETY: its device is protected for use from several threads.
unsafe impl Send for Shared {}
unsafe impl Sync for Shared {}

impl Shared {
    fn new(gpu: &Gpu, size: (u32, u32)) -> Result<Surface> {
        let format = DXGI_FORMAT_B8G8R8A8_UNORM;
        let texture = gpu.texture(size, format, D3D11_RESOURCE_MISC_SHARED)?;
        let handle = unsafe { texture.cast::<IDXGIResource>()?.GetSharedHandle() }?;
        Ok(Arc::new(Self {
            texture,
            handle: handle.0 as isize,
            size,
        }))
    }

    #[cfg(test)]
    pub fn filled(gpu: &Gpu, size: (u32, u32), bgra: [u8; 4]) -> Result<Surface> {
        let new = Self::new(gpu, size)?;
        let pixels = bgra.repeat(size.0 as usize * size.1 as usize);
        let data = pixels.as_ptr().cast();
        let context = &gpu.context;
        unsafe { context.UpdateSubresource(&new.texture, 0, None, data, size.0 * 4, 0) };
        Ok(new)
    }

    pub fn texture(&self) -> &ID3D11Texture2D {
        &self.texture
    }

    pub fn picture(&self) -> Picture {
        Picture {
            data: self.handle as _,
            width: self.size.0,
            height: self.size.1,
        }
    }
}

/// The transform alone, which also runs on a PC without a GPU.
pub struct Codec(IMFTransform);

/// The decoder for HEVC, which on some PCs has to be bought in the store.
fn hevc_extension() -> Result<IMFActivate> {
    let formats = (&MFVideoFormat_HEVC, &MFVideoFormat_NV12);
    let found = mft::list(
        MFT_CATEGORY_VIDEO_DECODER,
        MFT_ENUM_FLAG_SYNCMFT,
        formats,
        None,
    )?;
    let first = found.into_iter().next();
    first.context("this Windows has no HEVC decoder")
}

/// Its owner may install it at any time.
pub fn has_hevc_extension() -> bool {
    MediaFoundation::start().is_ok_and(|_media| hevc_extension().is_ok())
}

/// Asks the default GPU, which is nearly always the one that Flutter draws with.
pub fn hevc_decoder(by_hardware: bool) -> bool {
    // It may load a driver, and the answer stays the same.
    static GPU: OnceLock<Option<bool>> = OnceLock::new();
    let asked = || {
        let video: ID3D11VideoDevice = Gpu::of_flutter(0, true).ok()?.device.cast().ok()?;
        let has = (0..unsafe { video.GetVideoDecoderProfileCount() })
            .filter_map(|i| unsafe { video.GetVideoDecoderProfile(i) }.ok())
            .any(|profile| profile == D3D11_DECODER_PROFILE_HEVC_VLD_MAIN);
        Some(has)
    };
    has_hevc_extension()
        && GPU
            .get_or_init(asked)
            .is_some_and(|has| has || !by_hardware)
}

impl Codec {
    pub fn new(gpu: Option<&Gpu>, hevc: bool) -> Result<Self> {
        let mft: IMFTransform = if hevc {
            unsafe { hevc_extension()?.ActivateObject() }.context("HEVC decoder")?
        } else {
            unsafe { CoCreateInstance(&CLSID_MSH264DecoderMFT, None, CLSCTX_INPROC_SERVER) }
                .context("this Windows has no H.264 decoder")?
        };
        unsafe {
            // Show each frame at once instead of filling the reorder buffer first.
            mft.GetAttributes()?.SetUINT32(&MF_LOW_LATENCY, 1)?;
        }
        if let Some(gpu) = gpu {
            let manager = mft::device_manager(gpu)?;
            let manager = manager.as_raw() as usize;
            // A GPU that cannot decode leaves it to the CPU.
            let _ = unsafe { mft.ProcessMessage(MFT_MESSAGE_SET_D3D_MANAGER, manager) };
        }
        let format = if hevc {
            MFVideoFormat_HEVC
        } else {
            MFVideoFormat_H264
        };
        let kind = mft::video_type(&format, (1920, 1080), 60)?;
        unsafe { mft.SetInputType(0, &kind, 0) }.context("decoder input")?;
        choose_nv12(&mft)?;
        unsafe { mft.ProcessMessage(MFT_MESSAGE_NOTIFY_BEGIN_STREAMING, 0) }?;
        unsafe { mft.ProcessMessage(MFT_MESSAGE_NOTIFY_START_OF_STREAM, 0) }?;
        Ok(Self(mft))
    }

    /// The newest picture that came out, if any.
    pub fn decode(&self, frame: &Frame) -> Result<Option<IMFSample>> {
        let input = mft::sample(&mft::memory(&frame.data)?, frame.time, 0)?;
        let mut newest = None;
        let result = unsafe { self.0.ProcessInput(0, &input, 0) };
        if result
            .as_ref()
            .is_err_and(|e| e.code() == MF_E_NOTACCEPTING)
        {
            self.drain(&mut newest)?;
            unsafe { self.0.ProcessInput(0, &input, 0) }?;
        } else {
            result?;
        }
        self.drain(&mut newest)?;
        if let Some(sample) = &newest {
            let corrupt = unsafe { sample.GetUINT32(&MFSampleExtension_FrameCorruption) } == Ok(1);
            ensure!(!corrupt, "corrupt frame");
        }
        Ok(newest)
    }

    fn drain(&self, newest: &mut Option<IMFSample>) -> Result<()> {
        loop {
            match mft::output(&self.0, 0) {
                Ok(Some(sample)) => *newest = Some(sample),
                Ok(None) => return Ok(()),
                Err(e) if e.code() == MF_E_TRANSFORM_STREAM_CHANGE => choose_nv12(&self.0)?,
                Err(e) => return Err(e.into()),
            }
        }
    }

    /// Larger than the picture, whose size a macroblock has to divide.
    pub fn coded_size(&self) -> Result<(u32, u32)> {
        let kind = unsafe { self.0.GetOutputCurrentType(0) }?;
        let size = unsafe { kind.GetUINT64(&MF_MT_FRAME_SIZE) }?;
        Ok(((size >> 32) as u32, size as u32))
    }
}

/// One way to decode, for as long as nothing goes wrong.
pub struct Session {
    codec: Codec,
    gpu: Gpu,
    drawn: Owned<HANDLE>,
    hardware: bool,
    video: Option<Video>,
    pixels: Vec<u8>,
    surfaces: Vec<Surface>,
    next: usize,
    // Dropped last, after everything that uses it.
    _media: MediaFoundation,
}

// SAFETY: neither Direct3D with multithread protection nor these transforms belong to one thread,
// and `&mut self` keeps two from using them at once.
unsafe impl Send for Session {}

impl Session {
    pub const HELP: &str = "No video decoder works on this PC";

    /// The GPU, then the CPU, which also works without a graphics driver. HEVC gives way to H.264
    /// instead.
    pub fn choices(hevc: bool) -> usize {
        if hevc { 1 } else { 2 }
    }

    pub fn start(choice: usize, adapter: i64, hevc: bool) -> Result<Self> {
        let media = MediaFoundation::start()?;
        let hardware = choice == 0;
        let gpu = Gpu::of_flutter(adapter, hardware)?;
        let codec = Codec::new(hardware.then_some(&gpu), hevc)?;
        let drawn = unsafe { Owned::new(CreateEventW(None, false, false, None)?) };
        Ok(Self {
            codec,
            gpu,
            drawn,
            hardware,
            video: None,
            pixels: Vec::new(),
            surfaces: Vec::new(),
            next: 0,
            _media: media,
        })
    }

    pub fn decode(&mut self, frame: &Frame) -> Result<Option<Surface>> {
        let Some(sample) = self.codec.decode(frame)? else {
            return Ok(None);
        };
        let size = (frame.width.into(), frame.height.into());
        self.draw(&sample, size).map(Some)
    }

    fn draw(&mut self, sample: &IMFSample, size: (u32, u32)) -> Result<Surface> {
        let coded = self.codec.coded_size()?;
        let context = &self.gpu.context;
        if self.hardware {
            let decoded = Decoded::of(sample)?;
            let coded = decoded.as_ref().map_or(coded, |d| d.size);
            let size = (size.0.min(coded.0), size.1.min(coded.1));
            let surface = surface(&self.gpu, &mut self.surfaces, &mut self.next, size)?;
            let video = match &mut self.video {
                Some(video) if (video.size, video.coded) == (size, coded) => video,
                old => old.insert(Video::new(&self.gpu, size, coded)?),
            };
            match decoded {
                Some(from) => unsafe {
                    let (texture, index) = (&from.texture, from.index);
                    context.CopySubresourceRegion(&video.nv12, 0, 0, 0, 0, texture, index, None);
                },
                None => mft::with_bytes(sample, |data| {
                    let whole = coded.0 * coded.1 / 2 * 3;
                    ensure!(data.len() >= whole as usize, "short picture");
                    let data = data.as_ptr().cast();
                    unsafe {
                        context.UpdateSubresource(&video.nv12, 0, None, data, coded.0, whole);
                    }
                    Ok(())
                })??,
            }
            let output = video.scaler.output(&surface.texture)?;
            video.scaler.run(&video.input, &output)?;
            self.finish()?;
            return Ok(surface);
        }
        let size = (size.0.min(coded.0), size.1.min(coded.1));
        let surface = surface(&self.gpu, &mut self.surfaces, &mut self.next, size)?;
        let pixels = &mut self.pixels;
        mft::with_bytes(sample, |data| to_bgra(data, coded, size, pixels))??;
        let data = self.pixels.as_ptr().cast();
        unsafe { context.UpdateSubresource(&surface.texture, 0, None, data, size.0 * 4, 0) };
        self.finish()?;
        Ok(surface)
    }

    /// Flutter reads the surface from another device, which does not wait for this one.
    fn finish(&self) -> Result<()> {
        unsafe {
            self.gpu
                .context
                .cast::<ID3D11DeviceContext3>()?
                .Flush1(D3D11_CONTEXT_TYPE_ALL, Some(*self.drawn));
            ensure!(
                WaitForSingleObject(*self.drawn, 1000) == WAIT_OBJECT_0,
                "GPU hangs"
            );
        }
        Ok(())
    }
}

/// The surface that was used longest ago, and that Flutter neither shows nor will show next.
fn surface(
    gpu: &Gpu,
    all: &mut Vec<Surface>,
    next: &mut usize,
    size: (u32, u32),
) -> Result<Surface> {
    if all.first().is_none_or(|s| s.size != size) {
        *all = (0..SURFACES)
            .map(|_| Shared::new(gpu, size))
            .collect::<Result<_>>()?;
    }
    let free = (0..SURFACES)
        .map(|i| (*next + i) % SURFACES)
        .find(|&i| Arc::strong_count(&all[i]) == 1)
        .context("no free surface")?;
    *next = free + 1;
    Ok(all[free].clone())
}

/// A picture of the GPU decoder, in one of its textures.
struct Decoded {
    texture: ID3D11Texture2D,
    index: u32,
    size: (u32, u32),
}

impl Decoded {
    /// None when it is in plain memory, because the GPU left the decoding to the CPU.
    fn of(sample: &IMFSample) -> Result<Option<Self>> {
        let Ok(buffer) = unsafe { sample.GetBufferByIndex(0) }?.cast::<IMFDXGIBuffer>() else {
            return Ok(None);
        };
        let mut texture = std::ptr::null_mut();
        let texture = unsafe {
            buffer.GetResource(&ID3D11Texture2D::IID, &mut texture)?;
            ID3D11Texture2D::from_raw(texture)
        };
        let desc = describe(&texture);
        Ok(Some(Self {
            texture,
            index: unsafe { buffer.GetSubresourceIndex() }?,
            size: (desc.Width, desc.Height),
        }))
    }
}

/// The colour conversion on the GPU for one picture size.
struct Video {
    size: (u32, u32),
    coded: (u32, u32),
    scaler: Scaler,
    nv12: ID3D11Texture2D,
    input: ID3D11VideoProcessorInputView,
}

impl Video {
    fn new(gpu: &Gpu, size: (u32, u32), coded: (u32, u32)) -> Result<Self> {
        let scaler = Scaler::new(gpu, Convert::YuvToRgb, size, size, 0)?;
        let nv12 = gpu.texture(coded, DXGI_FORMAT_NV12, D3D11_RESOURCE_MISC_FLAG(0))?;
        let input = scaler.input(&nv12)?;
        Ok(Self {
            size,
            coded,
            scaler,
            nv12,
            input,
        })
    }
}

fn choose_nv12(mft: &IMFTransform) -> Result<()> {
    unsafe {
        let kind = (0..)
            .map_while(|i| mft.GetOutputAvailableType(0, i).ok())
            .find(|kind| kind.GetGUID(&MF_MT_SUBTYPE) == Ok(MFVideoFormat_NV12))
            .context("the decoder offers no NV12")?;
        mft.SetOutputType(0, &kind, 0).context("decoder output")
    }
}
