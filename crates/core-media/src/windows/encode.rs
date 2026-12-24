//! H.264 and HEVC through Media Foundation: the hardware encoder of the GPU, or for H.264
//! Microsoft's software one.
use super::gpu::Gpu;
use super::{mft, nal};
use crate::Frame;
use anyhow::{Context, Result, bail, ensure};
use std::collections::VecDeque;
use std::mem::ManuallyDrop;
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::time::{Duration, Instant};
use windows::Win32::Foundation::{E_NOTIMPL, LUID, VARIANT_BOOL};
use windows::Win32::Graphics::Dxgi::IDXGIDevice;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Variant::*;
use windows::core::{GUID, InRef, Interface, implement};

/// More frames than this inside an encoder means that it is stuck.
pub const MAX_HELD: usize = 3;
/// An encoder may take this many frames to answer a keyframe request.
const KEYFRAME_WITHIN: u32 = 8;

#[derive(Clone, Copy)]
pub struct Config {
    /// What is shown.
    pub size: (u32, u32),
    /// The viewer shows HEVC too.
    pub hevc: bool,
    pub fps: u32,
    pub bits_per_second: u32,
}

impl Config {
    /// Bytes. Two frames worth, so that a keyframe does not outgrow what the link carries in time.
    fn buffer(&self) -> u32 {
        self.bits_per_second / 8 / self.fps * 2
    }
}

/// What went wrong with encoders, each thing once.
#[derive(Default)]
pub struct Notes(pub Vec<String>);

impl Notes {
    pub fn add(&mut self, note: String) {
        if !self.0.contains(&note) {
            self.0.push(note);
        }
    }
}

pub struct Encoder {
    pub name: String,
    /// Frames it keeps back before the first one comes out. Each costs a frame of delay.
    pub held: usize,
    config: Config,
    hevc: bool,
    mft: IMFTransform,
    codec: ICodecAPI,
    /// Only asynchronous transforms, which all hardware encoders are.
    events: Option<Receiver<windows::core::Result<u32>>>,
    streams: (u32, u32),
    may_input: usize,
    pending: VecDeque<u64>,
    sets: Vec<Vec<u8>>,
    started: bool,
    /// Frames since a keyframe was asked for.
    forced: Option<u32>,
    // Shuts the transform down, so it goes last.
    _active: Active,
}

impl Encoder {
    /// Opens the first encoder that works, starting at number `skip`. Returns its number.
    pub fn open(
        gpu: &Gpu,
        config: Config,
        skip: usize,
        notes: &mut Notes,
    ) -> Result<(Self, usize)> {
        let candidates = candidates(gpu, config.hevc)?;
        for (index, (activate, hevc)) in candidates.into_iter().enumerate().skip(skip) {
            let name = name(&activate);
            match Self::start(gpu, config, activate, hevc, name.clone(), notes) {
                Ok(encoder) => return Ok((encoder, index)),
                Err(e) => notes.add(format!("{name}: {e:#}")),
            }
        }
        bail!("no video encoder works: {}", notes.0.join("; "))
    }

    fn start(
        gpu: &Gpu,
        mut config: Config,
        activate: IMFActivate,
        hevc: bool,
        name: String,
        notes: &mut Notes,
    ) -> Result<Self> {
        config.bits_per_second = crate::bits(config.bits_per_second, hevc);
        let mft: IMFTransform = unsafe { activate.ActivateObject() }.context("activate")?;
        let active = Active(activate, mft.clone());
        let attributes = unsafe { mft.GetAttributes() }.ok();
        let has = |key: &GUID| {
            attributes
                .as_ref()
                .is_some_and(|a| unsafe { a.GetUINT32(key) } == Ok(1))
        };
        let is_async = has(&MF_TRANSFORM_ASYNC);
        if let Some(attributes) = &attributes {
            if is_async {
                unsafe { attributes.SetUINT32(&MF_TRANSFORM_ASYNC_UNLOCK, 1) }.context("unlock")?;
            }
            let _ = unsafe { attributes.SetUINT32(&MF_LOW_LATENCY, 1) };
        }
        if is_async || has(&MF_SA_D3D11_AWARE) {
            let manager = mft::device_manager(gpu)?;
            let result = unsafe {
                mft.ProcessMessage(MFT_MESSAGE_SET_D3D_MANAGER, manager.as_raw() as usize)
            };
            // A software encoder reads the textures through system memory instead.
            if is_async {
                result.context("device")?;
            }
        }
        let (mut input, mut output) = ([0], [0]);
        // Not implemented means that both are zero.
        let _ = unsafe { mft.GetStreamIDs(&mut input, &mut output) };
        let streams = (input[0], output[0]);

        let codec: ICodecAPI = mft.cast().context("codec settings")?;
        let cbr = eAVEncCommonRateControlMode_CBR.0 as u32;
        // Some have to be set before the types. Encoders may lack any of them, which is worth
        // knowing but no reason to give up the hardware.
        for (what, key, value) in [
            ("low latency", CODECAPI_AVLowLatencyMode, flag(true)),
            (
                "constant bitrate",
                CODECAPI_AVEncCommonRateControlMode,
                number(cbr),
            ),
            (
                "no B-frames",
                CODECAPI_AVEncMPVDefaultBPictureCount,
                number(0),
            ),
            (
                "ten minutes between keyframes",
                CODECAPI_AVEncMPVGOPSize,
                number(36_000),
            ),
            (
                "small buffer",
                CODECAPI_AVEncCommonBufferSize,
                number(config.buffer()),
            ),
            (
                "bitrate",
                CODECAPI_AVEncCommonMeanBitRate,
                number(config.bits_per_second),
            ),
        ] {
            if let Err(e) = unsafe { codec.SetValue(&key, &value) } {
                notes.add(format!("{name}: {what} refused: {e}"));
            }
        }
        if !is_async {
            let _ = unsafe { codec.SetValue(&CODECAPI_AVEncCommonQualityVsSpeed, &number(0)) };
        }

        let fps = config.fps;
        let (subtype, profile) = match hevc {
            true => (MFVideoFormat_HEVC, eAVEncH265VProfile_Main_420_8.0),
            false => (MFVideoFormat_H264, eAVEncH264VProfile_High.0),
        };
        let size = picture_size(config.size, hevc);
        let coded = mft::video_type(&subtype, size, fps)?;
        let raw = mft::video_type(&MFVideoFormat_NV12, size, fps)?;
        unsafe {
            coded.SetUINT32(&MF_MT_AVG_BITRATE, config.bits_per_second)?;
            coded.SetUINT32(&MF_MT_MPEG2_PROFILE, profile as u32)?;
            mft.SetOutputType(streams.1, &coded, 0)
                .context("output type")?;
            mft.SetInputType(streams.0, &raw, 0).context("input type")?;
        }
        let events = is_async
            .then(|| listen(&mft))
            .transpose()
            .context("events")?;
        unsafe {
            mft.ProcessMessage(MFT_MESSAGE_NOTIFY_BEGIN_STREAMING, 0)
                .context("begin")?;
            mft.ProcessMessage(MFT_MESSAGE_NOTIFY_START_OF_STREAM, 0)
                .context("start")?;
        }
        Ok(Self {
            name,
            held: 0,
            config,
            hevc,
            mft,
            codec,
            events,
            streams,
            may_input: 0,
            pending: VecDeque::new(),
            sets: Vec::new(),
            started: false,
            forced: None,
            _active: active,
        })
    }

    /// Of the pictures it takes.
    pub fn picture_size(&self) -> (u32, u32) {
        picture_size(self.config.size, self.hevc)
    }

    pub fn set_bitrate(&mut self, bits_per_second: u32) -> Result<()> {
        let bits_per_second = crate::bits(bits_per_second, self.hevc);
        self.config.bits_per_second = bits_per_second;
        unsafe {
            let _ = self.codec.SetValue(
                &CODECAPI_AVEncCommonBufferSize,
                &number(self.config.buffer()),
            );
            self.codec
                .SetValue(&CODECAPI_AVEncCommonMeanBitRate, &number(bits_per_second))
        }
        .context("change bitrate")
    }

    /// Encodes one NV12 picture and waits for it, because anything started in the meantime would
    /// only be late. Its texture may be reused once `MAX_HELD` more frames went in.
    pub fn encode(
        &mut self,
        picture: &IMFMediaBuffer,
        time: u64,
        keyframe: bool,
        output: &mut dyn FnMut(Frame),
    ) -> Result<()> {
        let sample = mft::sample(picture, time, 1_000_000 / u64::from(self.config.fps))?;
        // The first frame is one anyway, and loading a driver can take a while.
        let patience = if self.started {
            if keyframe {
                unsafe {
                    self.codec
                        .SetValue(&CODECAPI_AVEncVideoForceKeyFrame, &number(1))
                }
                .context("keyframe request")?;
                self.forced.get_or_insert(0);
            }
            Duration::from_millis(100)
        } else {
            Duration::from_secs(1)
        };

        let deadline = Instant::now() + Duration::from_secs(1);
        while self.events.is_some() && self.may_input == 0 {
            ensure!(
                self.advance(deadline, output)?,
                "does not take the next frame"
            );
        }
        let mut result = unsafe { self.mft.ProcessInput(self.streams.0, &sample, 0) };
        if result
            .as_ref()
            .is_err_and(|e| e.code() == MF_E_NOTACCEPTING)
        {
            self.advance(deadline, output)?;
            result = unsafe { self.mft.ProcessInput(self.streams.0, &sample, 0) };
        }
        result.context("input")?;
        self.may_input = self.may_input.saturating_sub(1);
        self.pending.push_back(time);
        self.started = true;

        let deadline = Instant::now() + patience;
        while self.pending.len() > self.held {
            if !self.advance(deadline, output)? {
                self.held = self.pending.len();
            }
        }
        ensure!(
            self.held <= MAX_HELD,
            "took {} frames and returned none",
            self.held
        );
        Ok(())
    }

    /// Hands out frames that were late, without waiting.
    pub fn poll(&mut self, output: &mut dyn FnMut(Frame)) -> Result<()> {
        while !self.pending.is_empty() && self.advance(Instant::now(), output)? {}
        Ok(())
    }

    /// Handles one event or output. False when nothing came until `deadline`.
    fn advance(&mut self, deadline: Instant, output: &mut dyn FnMut(Frame)) -> Result<bool> {
        let Some(events) = &self.events else {
            return self.collect(output);
        };
        let kind = match events.recv_timeout(deadline.saturating_duration_since(Instant::now())) {
            Ok(event) => event.context("encoder event")? as i32,
            Err(RecvTimeoutError::Timeout) => return Ok(false),
            Err(RecvTimeoutError::Disconnected) => bail!("the encoder stopped"),
        };
        if kind == METransformNeedInput.0 {
            self.may_input += 1;
        } else if kind == METransformHaveOutput.0 {
            self.collect(output)?;
        }
        Ok(true)
    }

    fn collect(&mut self, output: &mut dyn FnMut(Frame)) -> Result<bool> {
        let stream = self.streams.1;
        let sample = match mft::output(&self.mft, stream) {
            Ok(Some(sample)) => sample,
            Ok(None) => return Ok(false),
            Err(e) if e.code() == MF_E_TRANSFORM_STREAM_CHANGE => {
                unsafe {
                    let kind = self.mft.GetOutputAvailableType(stream, 0)?;
                    self.mft.SetOutputType(stream, &kind, 0)?;
                }
                return Ok(true);
            }
            Err(e) => return Err(e).context("output"),
        };
        if self.sets.is_empty() {
            // For encoders that never put them in the stream itself.
            if let Ok(header) = unsafe { sequence_header(&self.mft, stream) } {
                nal::unit(&header, &mut self.sets, self.hevc);
            }
        }
        let Some((data, keyframe)) =
            mft::with_bytes(&sample, |data| nal::unit(data, &mut self.sets, self.hevc))?
        else {
            return Ok(true);
        };
        if keyframe {
            self.forced = None;
        } else if let Some(frames) = &mut self.forced {
            *frames += 1;
            ensure!(*frames < KEYFRAME_WITHIN, "ignores keyframe requests");
        }
        let time = self
            .pending
            .pop_front()
            .context("an output without an input")?;
        if self.pending.is_empty() {
            self.held = 0;
        }
        output(Frame {
            keyframe,
            hevc: self.hevc,
            time,
            width: self.config.size.0 as u16,
            height: self.config.size.1 as u16,
            data: data.into(),
        });
        Ok(true)
    }
}

/// See `nal::hevc`.
fn picture_size((width, height): (u32, u32), hevc: bool) -> (u32, u32) {
    if hevc {
        (width.next_multiple_of(16), height.next_multiple_of(16))
    } else {
        (width, height)
    }
}

/// Hardware encoders of this GPU, those for HEVC first, then software. With whether it is HEVC.
pub fn candidates(gpu: &Gpu, hevc: bool) -> Result<Vec<(IMFActivate, bool)>> {
    let mut attributes = None;
    let luid = unsafe {
        MFCreateAttributes(&mut attributes, 1)?;
        gpu.device
            .cast::<IDXGIDevice>()?
            .GetAdapter()?
            .GetDesc()?
            .AdapterLuid
    };
    let attributes = attributes.context("no attributes")?;
    let LUID { LowPart, HighPart } = luid;
    let luid = u64::from(LowPart) | (HighPart as u32 as u64) << 32;
    unsafe { attributes.SetBlob(&MFT_ENUM_ADAPTER_LUID, &luid.to_le_bytes()) }?;
    let list = |kind, format, attributes| {
        let formats = (&MFVideoFormat_NV12, format);
        mft::list(MFT_CATEGORY_VIDEO_ENCODER, kind, formats, attributes)
    };
    let mut found = Vec::new();
    let hardware = (MFT_ENUM_FLAG_HARDWARE, Some(&attributes));
    if hevc {
        let encoders = list(hardware.0, &MFVideoFormat_HEVC, hardware.1)?;
        found.extend(encoders.into_iter().map(|encoder| (encoder, true)));
    }
    for (kind, attributes) in [hardware, (MFT_ENUM_FLAG_SYNCMFT, None)] {
        let encoders = list(kind, &MFVideoFormat_H264, attributes)?;
        found.extend(encoders.into_iter().map(|encoder| (encoder, false)));
    }
    Ok(found)
}

fn name(activate: &IMFActivate) -> String {
    let (mut text, mut len) = ([0; 128], 0);
    match unsafe { activate.GetString(&MFT_FRIENDLY_NAME_Attribute, &mut text, Some(&mut len)) } {
        Ok(()) => String::from_utf16_lossy(&text[..len as usize]),
        Err(_) => "unnamed encoder".into(),
    }
}

unsafe fn sequence_header(mft: &IMFTransform, stream: u32) -> windows::core::Result<Vec<u8>> {
    unsafe {
        let kind = mft.GetOutputCurrentType(stream)?;
        let mut header = vec![0; kind.GetBlobSize(&MF_MT_MPEG_SEQUENCE_HEADER)? as usize];
        kind.GetBlob(&MF_MT_MPEG_SEQUENCE_HEADER, &mut header, None)?;
        Ok(header)
    }
}

fn number(value: u32) -> VARIANT {
    variant(VT_UI4, VARIANT_0_0_0 { ulVal: value })
}

fn flag(value: bool) -> VARIANT {
    let value = VARIANT_BOOL(if value { -1 } else { 0 });
    variant(VT_BOOL, VARIANT_0_0_0 { boolVal: value })
}

fn variant(vt: VARENUM, value: VARIANT_0_0_0) -> VARIANT {
    VARIANT {
        Anonymous: VARIANT_0 {
            Anonymous: ManuallyDrop::new(VARIANT_0_0 {
                vt,
                Anonymous: value,
                ..Default::default()
            }),
        },
    }
}

/// Without a shutdown an asynchronous transform and its event listener keep each other alive.
struct Active(IMFActivate, IMFTransform);

impl Drop for Active {
    fn drop(&mut self) {
        unsafe {
            let _ = self.1.ProcessMessage(MFT_MESSAGE_COMMAND_FLUSH, 0);
            if let Ok(shutdown) = self.1.cast::<IMFShutdown>() {
                let _ = shutdown.Shutdown();
            }
            let _ = self.0.ShutdownObject();
        }
    }
}

/// Forwards the events of the transform, since waiting for one directly has no timeout.
#[implement(IMFAsyncCallback)]
struct Listener {
    generator: IMFMediaEventGenerator,
    events: Sender<windows::core::Result<u32>>,
}

// Media Foundation calls event generators from any of its threads.
unsafe impl Send for Listener {}
unsafe impl Sync for Listener {}

fn listen(mft: &IMFTransform) -> windows::core::Result<Receiver<windows::core::Result<u32>>> {
    let (events, received) = channel();
    let generator: IMFMediaEventGenerator = mft.cast()?;
    let listener: IMFAsyncCallback = Listener {
        generator: generator.clone(),
        events,
    }
    .into();
    unsafe { generator.BeginGetEvent(&listener, None) }?;
    Ok(received)
}

impl IMFAsyncCallback_Impl for Listener_Impl {
    fn GetParameters(&self, _: *mut u32, _: *mut u32) -> windows::core::Result<()> {
        Err(E_NOTIMPL.into())
    }

    fn Invoke(&self, result: InRef<IMFAsyncResult>) -> windows::core::Result<()> {
        let event = unsafe {
            self.generator
                .EndGetEvent(result.as_ref())
                .and_then(|event| {
                    event.GetStatus()?.ok()?;
                    event.GetType()
                })
        };
        let more = event.is_ok();
        let _ = self.events.send(event);
        if more {
            let this: IMFAsyncCallback = windows::core::IUnknownImpl::to_interface(self);
            if let Err(e) = unsafe { self.generator.BeginGetEvent(&this, None) } {
                let _ = self.events.send(Err(e));
            }
        }
        Ok(())
    }
}
