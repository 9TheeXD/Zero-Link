//! H.264 through Microsoft's decoder, into textures that Flutter can show.
use super::gpu::{Convert, Gpu, Scaler, describe};
use super::mft::{self, MediaFoundation};
use super::nal::References;
use crate::{Decoded, DecoderEvents, Frame};
use anyhow::{Context, Result, ensure};
use std::time::Instant;
use windows::Win32::Foundation::{HANDLE, WAIT_OBJECT_0};
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Graphics::Dxgi::Common::*;
use windows::Win32::Graphics::Dxgi::IDXGIResource;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Com::{CLSCTX_INPROC_SERVER, CoCreateInstance};
use windows::Win32::System::Threading::{CreateEventW, WaitForSingleObject};
use windows::core::{Interface, Owned};

/// One on the screen, one on its way there, one being drawn.
const SURFACES: usize = 3;

/// Gets a DXGI shared handle of a BGRA texture, its width and its height for every new frame. The
/// handle stays valid until two more frames came; the caller never closes it.
pub type Target = Box<dyn FnMut(isize, u32, u32) + Send>;

/// Decodes on the thread that pushes.
pub struct Decoder {
    session: Option<Session>,
    references: References,
    broken: bool,
    target: Target,
    events: DecoderEvents,
    // Dropped last, after everything that uses it.
    _media: MediaFoundation,
}

// Neither Direct3D with multithread protection nor these transforms belong to one thread, and
// `&mut self` keeps two from using them at once.
unsafe impl Send for Decoder {}

impl Decoder {
    pub fn new(target: Target, events: DecoderEvents) -> Result<Self> {
        let media = MediaFoundation::start()?;
        // Now, so that a PC that cannot decode says so before a view opens.
        let session = Session::new()?;
        Ok(Self {
            session: Some(session),
            references: References::default(),
            // Nothing can be shown before a keyframe.
            broken: true,
            target,
            events,
            _media: media,
        })
    }

    /// Shows the frame, or reports that a keyframe is needed and ignores the rest until it comes.
    /// Only an error is final.
    pub fn push(&mut self, frame: Frame) -> Result<()> {
        let start = Instant::now();
        // Before the check below, since it has to see every frame.
        let complete = self.references.follows(&frame.data);
        if frame.keyframe {
            self.broken = false;
        } else if self.broken {
            return Ok(());
        } else if !complete {
            self.need_keyframe();
            return Ok(());
        }
        if self.session.is_none() {
            self.session = Some(Session::new()?);
        }
        let Some(session) = &mut self.session else {
            return Ok(());
        };
        match session.decode(&frame, &mut self.target) {
            Ok(true) => (self.events)(Decoded::Shown(start.elapsed())),
            Ok(false) => {}
            Err(_) => {
                // Corrupt data or a GPU reset. Either way the next keyframe starts afresh.
                self.session = None;
                self.need_keyframe();
            }
        }
        Ok(())
    }

    fn need_keyframe(&mut self) {
        self.broken = true;
        (self.events)(Decoded::NeedKeyframe);
    }
}

/// The transform alone, which also runs on a PC without a GPU.
pub struct Codec(IMFTransform);

impl Codec {
    pub fn new(gpu: Option<&Gpu>) -> Result<Self> {
        let mft: IMFTransform =
            unsafe { CoCreateInstance(&CLSID_MSH264DecoderMFT, None, CLSCTX_INPROC_SERVER) }
                .context("this Windows has no H.264 decoder")?;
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
        let kind = mft::video_type(&MFVideoFormat_H264, (1920, 1080), 60)?;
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

struct Session {
    codec: Codec,
    gpu: Gpu,
    drawn: Owned<HANDLE>,
    screen: Option<Screen>,
}

impl Session {
    fn new() -> Result<Self> {
        let gpu = Gpu::default()?;
        let codec = Codec::new(Some(&gpu))?;
        let drawn = unsafe { Owned::new(CreateEventW(None, false, false, None)?) };
        Ok(Self {
            codec,
            gpu,
            drawn,
            screen: None,
        })
    }

    /// True when it showed something.
    fn decode(&mut self, frame: &Frame, target: &mut Target) -> Result<bool> {
        let Some(sample) = self.codec.decode(frame)? else {
            return Ok(false);
        };
        self.show(&sample, (frame.width.into(), frame.height.into()), target)?;
        Ok(true)
    }

    fn show(&mut self, sample: &IMFSample, size: (u32, u32), target: &mut Target) -> Result<()> {
        let buffer = unsafe { sample.GetBufferByIndex(0) }?;
        // A texture from the GPU decoder, or plain memory from the CPU one.
        let decoded = buffer
            .cast::<IMFDXGIBuffer>()
            .and_then(|buffer| unsafe {
                let mut texture = std::ptr::null_mut();
                buffer.GetResource(&ID3D11Texture2D::IID, &mut texture)?;
                Ok((
                    ID3D11Texture2D::from_raw(texture),
                    buffer.GetSubresourceIndex()?,
                ))
            })
            .ok();
        let coded = match &decoded {
            Some((texture, _)) => {
                let desc = describe(texture);
                (desc.Width, desc.Height)
            }
            None => self.codec.coded_size()?,
        };
        let size = (size.0.min(coded.0), size.1.min(coded.1));
        if self
            .screen
            .as_ref()
            .is_none_or(|s| (s.size, s.coded) != (size, coded))
        {
            self.screen = Some(Screen::new(&self.gpu, size, coded)?);
        }
        let screen = self.screen.as_mut().context("no screen")?;
        let context = &self.gpu.context;
        match &decoded {
            Some((texture, index)) => unsafe {
                context.CopySubresourceRegion(&screen.nv12, 0, 0, 0, 0, texture, *index, None);
            },
            None => mft::with_bytes(sample, |data| {
                let whole = coded.0 * coded.1 / 2 * 3;
                ensure!(data.len() >= whole as usize, "short picture");
                let data = data.as_ptr().cast();
                unsafe { context.UpdateSubresource(&screen.nv12, 0, None, data, coded.0, whole) };
                Ok(())
            })??,
        }
        let (view, handle) = &screen.surfaces[screen.next];
        screen.next = (screen.next + 1) % SURFACES;
        screen.scaler.run(&screen.input, view)?;
        // Flutter reads it from another device, which does not wait for this one.
        unsafe {
            context
                .cast::<ID3D11DeviceContext3>()?
                .Flush1(D3D11_CONTEXT_TYPE_ALL, Some(*self.drawn));
            ensure!(
                WaitForSingleObject(*self.drawn, 1000) == WAIT_OBJECT_0,
                "GPU hangs"
            );
        }
        target(*handle, size.0, size.1);
        Ok(())
    }
}

/// The textures for one picture size.
struct Screen {
    size: (u32, u32),
    coded: (u32, u32),
    scaler: Scaler,
    nv12: ID3D11Texture2D,
    input: ID3D11VideoProcessorInputView,
    /// The view keeps its texture alive, and that keeps the shared handle valid.
    surfaces: Vec<(ID3D11VideoProcessorOutputView, isize)>,
    next: usize,
}

impl Screen {
    fn new(gpu: &Gpu, size: (u32, u32), coded: (u32, u32)) -> Result<Self> {
        let scaler = Scaler::new(gpu, Convert::YuvToRgb, size, size, 0)?;
        let nv12 = gpu.texture(coded, DXGI_FORMAT_NV12, D3D11_RESOURCE_MISC_FLAG(0))?;
        let input = scaler.input(&nv12)?;
        let surfaces = (0..SURFACES)
            .map(|_| {
                let texture =
                    gpu.texture(size, DXGI_FORMAT_B8G8R8A8_UNORM, D3D11_RESOURCE_MISC_SHARED)?;
                let handle = unsafe { texture.cast::<IDXGIResource>()?.GetSharedHandle() }?;
                Ok((scaler.output(&texture)?, handle.0 as isize))
            })
            .collect::<Result<_>>()?;
        Ok(Self {
            size,
            coded,
            scaler,
            nv12,
            input,
            surfaces,
            next: 0,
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
