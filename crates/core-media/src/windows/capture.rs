//! Desktop duplication of one display, and the loop that turns it into frames.
use super::cursor::{self, Raw};
use super::elsewhere::{Away, Elsewhere};
use super::gpu::{Gpu, describe};
use super::mft::MediaFoundation;
use super::pipeline::{Choice, Layout, Pipeline};
use super::plan::Pacer;
use super::{Control, Stats, Timing, clock, monitors};
use crate::{Cursor, Output, Settings};
use anyhow::{Context, Result, bail};
use std::sync::atomic::Ordering::Relaxed;
use std::time::{Duration, Instant};
use windows::Win32::Foundation::E_ACCESSDENIED;
use windows::Win32::Graphics::Direct3D11::ID3D11Texture2D;
use windows::Win32::Graphics::Dxgi::Common::*;
use windows::Win32::Graphics::Dxgi::*;
use windows::Win32::Media::{timeBeginPeriod, timeEndPeriod};
use windows::Win32::System::Threading::*;
use windows::Win32::UI::HiDpi::*;
use windows::core::Interface;

/// How often a still screen looks for keyframe requests and for the end.
const IDLE: Duration = Duration::from_millis(10);
/// Frames after the last change, for the encoder to spend bits on detail it had to leave out.
const SETTLE: u32 = 10;
/// A display may be gone this long, for example while a dock or a mode change settles.
const GONE: Duration = Duration::from_secs(10);
/// How often to try again while Windows keeps the display from this process.
const LOOK_AGAIN: Duration = Duration::from_millis(50);

pub struct Duplication {
    pub gpu: Gpu,
    output: IDXGIOutput,
    /// Windows allows one per display in a process, so the old one goes before a new one comes.
    frames: Option<IDXGIOutputDuplication>,
    quarter_turns: i32,
    white: f32,
    peak: f32,
}

pub struct Update {
    /// None when only the pointer moved.
    pub image: Option<(ID3D11Texture2D, u64)>,
    pub cursor: Option<Cursor>,
    pub quarter_turns: i32,
}

impl Duplication {
    /// Only to encode it, the GPU needs support for `video`. With `elsewhere` it is no error that Windows
    /// keeps the display from this process.
    pub fn open(display: &str, video: bool, elsewhere: bool) -> Result<Self> {
        let factory: IDXGIFactory1 = unsafe { CreateDXGIFactory1() }?;
        let (adapter, output) = super::outputs(&factory)
            .find(|(_, output)| {
                unsafe { output.GetDesc() }
                    .is_ok_and(|desc| super::text(&desc.DeviceName) == display)
            })
            .with_context(|| format!("display {display} is not connected"))?;
        let gpu = Gpu::on(&adapter.cast()?, video)?;
        let frames = match duplicate(&gpu, &output) {
            Err(e) if elsewhere && e.code() == E_ACCESSDENIED => None,
            result => Some(result.context("cannot capture this display")?),
        };
        let mut this = Self {
            gpu,
            output,
            frames,
            quarter_turns: 0,
            white: 1.0,
            peak: 1.0,
        };
        this.inspect(display);
        Ok(this)
    }

    /// Windows ends a duplication on every mode change, full screen switch and secure desktop.
    fn renew(&mut self, display: &str) -> windows::core::Result<()> {
        self.frames = None;
        self.frames = Some(duplicate(&self.gpu, &self.output)?);
        self.inspect(display);
        Ok(())
    }

    fn inspect(&mut self, display: &str) {
        // Both count clockwise quarter turns, but here one stands for none and zero for unknown.
        self.quarter_turns = self
            .frames
            .as_ref()
            .map_or(0, |frames| unsafe { frames.GetDesc() }.Rotation.0 - 1)
            .max(0);
        // shortcut: read once per duplication, so moving the SDR brightness slider of an HDR display
        // shows after the next mode change; poll it if somebody misses that.
        self.white = monitors()
            .into_iter()
            .find(|m| m.device == display)
            .map_or(1.0, |m| m.white);
        let nits = peak(display).unwrap_or_default();
        self.peak = (nits / 80.0 / self.white).max(1.0);
    }

    /// `want_image` also takes an image that Windows does not call new.
    pub fn acquire(
        &self,
        timeout: Duration,
        want_image: bool,
        cursor: &mut Cursor,
        take: &mut dyn FnMut(Update) -> Result<()>,
    ) -> Result<Acquired> {
        let Some(frames) = &self.frames else {
            return Ok(Acquired::Lost);
        };
        let mut info = DXGI_OUTDUPL_FRAME_INFO::default();
        let mut resource = None;
        // Rounded up, or the wait would end just too early.
        let timeout = timeout.as_micros().div_ceil(1000).max(1) as u32;
        if let Err(e) = unsafe { frames.AcquireNextFrame(timeout, &mut info, &mut resource) } {
            return Ok(if e.code() == DXGI_ERROR_WAIT_TIMEOUT {
                Acquired::Nothing
            } else {
                Acquired::Lost
            });
        }
        let cursor = move_cursor(frames, &info, cursor);
        let image = resource
            .filter(|_| info.LastPresentTime != 0 || want_image)
            .and_then(|resource| resource.cast::<ID3D11Texture2D>().ok())
            .map(|image| match info.LastPresentTime {
                0 => (image, clock::now()),
                time => (image, clock::micros(time)),
            });
        let result = take(Update {
            image,
            cursor,
            quarter_turns: self.quarter_turns,
        });
        // A failure shows again on the next acquire.
        let _ = unsafe { frames.ReleaseFrame() };
        result.map(|()| Acquired::Something)
    }
}

/// `last` keeps the position and hotspot between calls.
fn move_cursor(
    frames: &IDXGIOutputDuplication,
    info: &DXGI_OUTDUPL_FRAME_INFO,
    last: &mut Cursor,
) -> Option<Cursor> {
    if info.LastMouseUpdateTime == 0 {
        return None;
    }
    let shape = (info.PointerShapeBufferSize != 0)
        .then(|| cursor_shape(frames, info.PointerShapeBufferSize))
        .flatten();
    if let Some(shape) = &shape {
        last.shape = Some(crate::CursorShape {
            rgba: Default::default(),
            ..*shape
        });
    }
    let pointer = &info.PointerPosition;
    last.visible = pointer.Visible.as_bool();
    if last.visible {
        // Windows gives the corner of the shape.
        let hotspot = last
            .shape
            .as_ref()
            .map_or((0, 0), |s| (i32::from(s.hotspot_x), i32::from(s.hotspot_y)));
        last.x = pointer.Position.x + hotspot.0;
        last.y = pointer.Position.y + hotspot.1;
    }
    Some(Cursor {
        shape,
        ..last.clone()
    })
}

fn cursor_shape(frames: &IDXGIOutputDuplication, size: u32) -> Option<crate::CursorShape> {
    let mut data = vec![0; size as usize];
    let mut info = DXGI_OUTDUPL_POINTER_SHAPE_INFO::default();
    let mut required = 0;
    unsafe {
        frames.GetFramePointerShape(size, data.as_mut_ptr().cast(), &mut required, &mut info)
    }
    .ok()?;
    cursor::convert(&Raw {
        kind: info.Type,
        width: info.Width,
        height: info.Height,
        pitch: info.Pitch,
        hotspot: (info.HotSpot.x, info.HotSpot.y),
        data: &data,
    })
}

pub enum Acquired {
    Something,
    Nothing,
    Lost,
}

/// How bright an HDR display goes, in nits. `None` when it is not in HDR.
fn peak(display: &str) -> Option<f32> {
    // Only a new factory knows about a change.
    let factory: IDXGIFactory1 = unsafe { CreateDXGIFactory1() }.ok()?;
    let mut all = super::outputs(&factory)
        .filter_map(|(_, output)| unsafe { output.cast::<IDXGIOutput6>().ok()?.GetDesc1() }.ok());
    let desc = all.find(|desc| super::text(&desc.DeviceName) == display)?;
    let hdr = desc.ColorSpace == DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020;
    hdr.then_some(match desc.MaxLuminance {
        // Not told, so what most content is made for.
        0.0 => 1000.0,
        nits => nits,
    })
}

fn duplicate(gpu: &Gpu, output: &IDXGIOutput) -> windows::core::Result<IDXGIOutputDuplication> {
    // The older call clips an HDR desktop at 80 nits, which burns out everything white.
    let formats = [DXGI_FORMAT_R16G16B16A16_FLOAT, DXGI_FORMAT_B8G8R8A8_UNORM];
    let modern = output
        .cast::<IDXGIOutput5>()
        .and_then(|output| unsafe { output.DuplicateOutput1(&gpu.device, 0, &formats) });
    match modern {
        Err(e) if e.code() != E_ACCESSDENIED => unsafe {
            output.cast::<IDXGIOutput1>()?.DuplicateOutput(&gpu.device)
        },
        result => result,
    }
}

/// Makes this thread and process fit for a steady 60 frames a second while alive.
pub struct Boost;

impl Boost {
    pub fn new() -> Self {
        // The app is usually minimised while it shares, when Windows would slow it down and round
        // its waits up to 16 ms.
        let state = PROCESS_POWER_THROTTLING_STATE {
            Version: PROCESS_POWER_THROTTLING_CURRENT_VERSION,
            ControlMask: PROCESS_POWER_THROTTLING_EXECUTION_SPEED
                | PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION,
            StateMask: 0,
        };
        unsafe {
            // Windows 10 does not know the second flag and never needed it.
            let _ = SetProcessInformation(
                GetCurrentProcess(),
                ProcessPowerThrottling,
                (&raw const state).cast(),
                size_of_val(&state) as u32,
            );
            timeBeginPeriod(1);
            let _ = SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
            // The newer duplication call refuses threads that are not aware of scaling.
            SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        }
        Self
    }
}

impl Drop for Boost {
    fn drop(&mut self) {
        unsafe { timeEndPeriod(1) };
    }
}

/// Runs until `control.stop`. `started` hears first whether the display can be captured. `elsewhere`
/// shows it while Windows keeps it from this process.
pub fn run(
    display: &str,
    settings: Settings,
    control: &Control,
    started: impl FnOnce(Result<()>),
    ready: impl Fn() -> bool,
    output: &mut dyn FnMut(Result<Output>),
    elsewhere: Option<Box<dyn Elsewhere>>,
) -> Result<()> {
    let _boost = Boost::new();
    let opened = MediaFoundation::start()
        .and_then(|mf| Ok((mf, Duplication::open(display, true, elsewhere.is_some())?)));
    // Dropped last, after everything that uses it.
    let (_media, duplication) = match opened {
        Ok(opened) => opened,
        Err(e) => {
            started(Err(e));
            return Ok(());
        }
    };
    started(Ok(()));
    Loop {
        display,
        settings,
        control,
        duplication,
        pipeline: None,
        choice: Choice::default(),
        recovered: None,
        away: elsewhere.map(Away::new),
        looked: Instant::now(),
    }
    .run(ready, output)
}

struct Loop<'a> {
    display: &'a str,
    settings: Settings,
    control: &'a Control,
    // Before the duplication, whose device it uses.
    pipeline: Option<Pipeline>,
    duplication: Duplication,
    choice: Choice,
    recovered: Option<Instant>,
    away: Option<Away>,
    /// When it last tried to see the display again while it is `away`.
    looked: Instant,
}

impl Loop<'_> {
    fn run(
        mut self,
        ready: impl Fn() -> bool,
        output: &mut dyn FnMut(Result<Output>),
    ) -> Result<()> {
        let epoch = Instant::now();
        let mut pacer = Pacer::new(self.settings.fps);
        let mut pointer = Cursor {
            x: 0,
            y: 0,
            visible: false,
            shape: None,
        };
        // The change that no frame shows yet, by its capture time.
        let mut changed = None;
        let mut keyframe = false;
        let mut settle = 0;
        let mut last_sent = Duration::ZERO;
        let mut last_time = 0;
        let mut size = None;
        while !self.control.stop.load(Relaxed) {
            keyframe |= self.control.keyframe.swap(false, Relaxed);
            let bitrate = self.control.bitrate.swap(0, Relaxed);
            if bitrate != 0 {
                self.settings.bits_per_second = bitrate;
                if let Some(Err(e)) = self.pipeline.as_mut().map(|p| p.set_bitrate(bitrate)) {
                    self.choice.notes.add(format!("{e:#}"));
                }
            }

            // Well above the interval of a video, so that these never come between its frames.
            let settle_at = last_sent + pacer.interval() * 3;
            let due_in = |now: Duration| {
                if changed.is_some() || keyframe {
                    pacer.wait(now)
                } else if settle > 0 {
                    settle_at.saturating_sub(now)
                } else {
                    Duration::MAX
                }
            };
            let now = epoch.elapsed();
            let wait = due_in(now);
            if let Some(pipeline) = self.pipeline.as_mut().filter(|_| wait.is_zero())
                && ready()
            {
                let time = changed.unwrap_or_else(clock::now).max(last_time + 1);
                let begin = clock::now();
                let result = pipeline.encode(time, keyframe, &mut self.choice, &mut |frame| {
                    output(Ok(Output::Frame(frame)));
                });
                let (convert, encode) = match result {
                    Ok(times) => times,
                    Err(_) if self.reset() => {
                        self.recover(true)?;
                        continue;
                    }
                    Err(e) => return Err(e),
                };
                let wait = changed.map(|time| Duration::from_micros(begin.saturating_sub(time)));
                self.report(wait.map(|wait| Timing {
                    wait,
                    convert,
                    encode,
                }));
                settle = if changed.is_some() || keyframe {
                    SETTLE
                } else {
                    settle - 1
                };
                (changed, keyframe) = (None, false);
                last_time = time;
                last_sent = epoch.elapsed();
                pacer.sent(now);
                continue;
            }

            // Zero means due but not ready, and nothing tells when that changes.
            let timeout = wait.min(IDLE);
            if self.away.is_some()
                && self.duplication.frames.is_none()
                && self.looked.elapsed() > LOOK_AGAIN
            {
                self.recover(false)?;
                self.looked = Instant::now();
            }
            let Self {
                pipeline,
                duplication,
                choice,
                settings,
                away,
                display,
                ..
            } = &mut self;
            let first = pipeline.is_none();
            let mut take = |update: Update| {
                if let Some(cursor) = update.cursor {
                    output(Ok(Output::Cursor(cursor)));
                }
                let Some((image, time)) = update.image else {
                    return Ok(());
                };
                let desc = describe(&image);
                let layout = Layout {
                    size: (desc.Width, desc.Height),
                    format: desc.Format,
                    quarter_turns: update.quarter_turns,
                    white: duplication.white,
                    peak: duplication.peak,
                };
                if size.replace(layout.size) != Some(layout.size) {
                    output(Ok(Output::Resized));
                }
                if pipeline.as_ref().is_none_or(|p| p.layout != layout) {
                    // The old encoder first, since some GPUs run only a few at once.
                    *pipeline = None;
                    *pipeline = Some(Pipeline::new(&duplication.gpu, layout, *settings, choice)?);
                }
                if let Some(pipeline) = pipeline {
                    unsafe {
                        duplication
                            .gpu
                            .context
                            .CopyResource(&pipeline.image, &image)
                    };
                    changed = Some(time);
                }
                Ok(())
            };
            let acquired = match away {
                Some(away) if duplication.frames.is_none() => {
                    away.acquire(&duplication.gpu, display, timeout, &mut take)
                }
                _ => duplication.acquire(timeout, first, &mut pointer, &mut take),
            };
            match acquired {
                Ok(Acquired::Lost) => self.recover(false)?,
                Ok(_) => {}
                Err(_) if self.reset() => self.recover(true)?,
                Err(e) => return Err(e),
            }
            if let Some(pipeline) = &mut self.pipeline
                && let Err(_) = pipeline
                    .encoder
                    .poll(&mut |frame| output(Ok(Output::Frame(frame))))
            {
                // Sending it once more meets the fault again and changes the encoder.
                changed.get_or_insert_with(clock::now);
            }
        }
        Ok(())
    }

    /// The GPU was reset or its driver updated.
    fn reset(&self) -> bool {
        unsafe { self.duplication.gpu.device.GetDeviceRemovedReason() }.is_err()
    }

    /// Waits until the display can be captured again, or it is shown `away`. The encoder and the last
    /// image stay unless everything has to be made again.
    fn recover(&mut self, mut everything: bool) -> Result<()> {
        let mut since = Instant::now();
        // A full screen switch can end several duplications in a row.
        if self
            .recovered
            .is_some_and(|at| at.elapsed() < Duration::from_millis(100))
        {
            std::thread::sleep(Duration::from_millis(50));
        }
        while !self.control.stop.load(Relaxed) {
            let result = if everything {
                self.pipeline = None;
                self.duplication.frames = None;
                Duplication::open(self.display, true, self.away.is_some()).map(|new| {
                    self.duplication = new;
                    self.choice.skip = 0;
                })
            } else {
                self.duplication.renew(self.display).map_err(Into::into)
            };
            let Err(e) = result else {
                self.recovered = Some(Instant::now());
                if let Some(away) = &mut self.away
                    // A new GPU device cannot read what the one before opened.
                    && (everything || self.duplication.frames.is_some())
                {
                    away.over();
                }
                return Ok(());
            };
            let denied = e
                .downcast_ref::<windows::core::Error>()
                .is_some_and(|e| e.code() == E_ACCESSDENIED);
            if denied && self.away.is_some() {
                return Ok(());
            } else if denied {
                // The lock screen or a UAC prompt, for as long as the user takes.
                since = Instant::now();
            } else if since.elapsed() > GONE {
                bail!(e.context("the display went away"));
            } else {
                everything = true;
            }
            std::thread::sleep(Duration::from_millis(50));
        }
        Ok(())
    }

    fn report(&self, timing: Option<Timing>) {
        let Some(pipeline) = &self.pipeline else {
            return;
        };
        let mut stats = self.control.stats.lock().unwrap_or_else(|e| e.into_inner());
        if stats.encoder != pipeline.encoder.name {
            stats.encoder.clone_from(&pipeline.encoder.name);
        }
        stats.held = pipeline.encoder.held;
        stats.size = pipeline.layout.size;
        if stats.notes.len() != self.choice.notes.0.len() {
            stats.notes.clone_from(&self.choice.notes.0);
        }
        if stats.timings.len() == Stats::KEPT {
            stats.timings.pop_front();
        }
        stats.timings.extend(timing);
    }
}
