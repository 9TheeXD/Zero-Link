//! H.264 and HEVC through MediaCodec, straight to the surface of a Flutter texture. The plugin `zl_video`
//! gives those surfaces to the registry here, under the id of their texture.
use crate::{Decoded, DecoderEvents, Frame, nal, sps};
use anyhow::{Context, Result, bail, ensure};
use jni_sys::{JNIEnv, jboolean, jlong, jobject};
use ndk_sys as ffi;
use std::collections::{BTreeMap, VecDeque};
use std::ffi::CStr;
use std::ptr::NonNull;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError, Weak};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

const INPUT_PATIENCE: Duration = Duration::from_millis(500);

type Keys = &'static [(&'static CStr, i32)];

/// Vendors ignore each other's keys, but a decoder without the first one refuses it.
const LOW_LATENCY: Keys = &[
    (c"low-latency", 1),
    // Real time, and as fast as it can rather than just in time for the next frame.
    (c"priority", 0),
    (c"operating-rate", 240),
    // Qualcomm
    (c"vendor.qti-ext-dec-low-latency.enable", 1),
    (c"vendor.qti-ext-dec-picture-order.enable", 1),
    // MediaTek
    (c"vdec-lowlatency", 1),
    // Exynos
    (c"vendor.rtc-ext-dec-low-latency.enable", 1),
    // Amlogic
    (c"vendor.low-latency.enable", 1),
    // Kirin
    (
        c"vendor.hisi-ext-low-latency-video-dec.video-scene-for-low-latency-req",
        1,
    ),
    (
        c"vendor.hisi-ext-low-latency-video-dec.video-scene-for-low-latency-rdy",
        -1,
    ),
];

/// What to try after a decoder failed with these.
fn fewer(keys: Keys) -> Option<Keys> {
    match keys.len() {
        0 => None,
        all if all == LOW_LATENCY.len() => Some(&LOW_LATENCY[1..]),
        _ => Some(&[]),
    }
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// One reference to an `ANativeWindow`.
struct Window(NonNull<ffi::ANativeWindow>);

// SAFETY: the NDK counts the references atomically.
unsafe impl Send for Window {}

impl Clone for Window {
    fn clone(&self) -> Self {
        unsafe { ffi::ANativeWindow_acquire(self.0.as_ptr()) };
        Self(self.0)
    }
}

impl Drop for Window {
    fn drop(&mut self) {
        unsafe { ffi::ANativeWindow_release(self.0.as_ptr()) };
    }
}

struct Texture {
    /// None while the app is in the background.
    window: Option<Window>,
    decoder: Weak<Mutex<State>>,
}

static TEXTURES: Mutex<BTreeMap<i64, Texture>> = Mutex::new(BTreeMap::new());

/// `Surfaces.set` in Kotlin. The surface may be released as soon as this returns.
///
/// # Safety
/// Only the JVM may call it.
#[unsafe(no_mangle)]
pub unsafe extern "system" fn Java_io_github_theexd_zl_1video_Surfaces_set(
    env: *mut JNIEnv,
    _: jobject,
    texture: jlong,
    surface: jobject,
) {
    let window = if surface.is_null() {
        None
    } else {
        NonNull::new(unsafe { ffi::ANativeWindow_fromSurface(env, surface) }).map(Window)
    };
    let mut textures = lock(&TEXTURES);
    let texture = textures.entry(texture).or_insert_with(|| Texture {
        window: None,
        decoder: Weak::new(),
    });
    texture.window = window.clone();
    if let Some(decoder) = texture.decoder.upgrade() {
        lock(&decoder).show_on(window);
    }
}

/// Whether there is a decoder for HEVC, and whether one is hardware.
static HEVC: [AtomicBool; 2] = [const { AtomicBool::new(false) }; 2];

/// `Surfaces.hevc` in Kotlin, before the first surface.
///
/// # Safety
/// Only the JVM may call it.
#[unsafe(no_mangle)]
pub unsafe extern "system" fn Java_io_github_theexd_zl_1video_Surfaces_hevc(
    _: *mut JNIEnv,
    _: jobject,
    any: jboolean,
    hardware: jboolean,
) {
    HEVC[0].store(any != 0, Relaxed);
    HEVC[1].store(hardware != 0, Relaxed);
}

pub fn hevc_decoder(by_hardware: bool) -> bool {
    HEVC[usize::from(by_hardware)].load(Relaxed)
}

/// `Surfaces.remove` in Kotlin.
///
/// # Safety
/// Only the JVM may call it.
#[unsafe(no_mangle)]
pub unsafe extern "system" fn Java_io_github_theexd_zl_1video_Surfaces_remove(
    _: *mut JNIEnv,
    _: jobject,
    texture: jlong,
) {
    let removed = lock(&TEXTURES).remove(&texture);
    if let Some(decoder) = removed.and_then(|t| t.decoder.upgrade()) {
        lock(&decoder).show_on(None);
    }
}

pub struct Decoder(Arc<Mutex<State>>);

impl Decoder {
    /// `texture` is the id of a `VideoTexture` in Dart. Takes it over from the decoder before.
    pub fn new(texture: i64, events: DecoderEvents) -> Result<Self> {
        let mut textures = lock(&TEXTURES);
        let texture = textures.get_mut(&texture).context("no such texture")?;
        if let Some(old) = texture.decoder.upgrade() {
            lock(&old).show_on(None);
        }
        let state = Arc::new(Mutex::new(State {
            window: texture.window.clone(),
            running: None,
            hevc: false,
            keys: LOW_LATENCY,
            events,
        }));
        texture.decoder = Arc::downgrade(&state);
        Ok(Self(state))
    }

    pub fn push(&mut self, frame: Frame) -> Result<()> {
        lock(&self.0).push(&frame)
    }
}

struct State {
    window: Option<Window>,
    running: Option<Running>,
    hevc: bool,
    keys: Keys,
    events: DecoderEvents,
}

impl State {
    fn show_on(&mut self, window: Option<Window>) {
        self.running = None;
        self.window = window;
        if self.window.is_some() {
            (self.events)(Decoded::NeedKeyframe);
        }
    }

    fn push(&mut self, frame: &Frame) -> Result<()> {
        let Some(window) = &self.window else {
            return Ok(());
        };
        if frame.hevc != self.hevc {
            (self.running, self.hevc, self.keys) = (None, frame.hevc, LOW_LATENCY);
        }
        let keyframe = match frame.keyframe {
            true if frame.hevc => Some(hevc_keyframe(frame)?),
            true => Some(sps::prepare(&frame.data)),
            false => None,
        };
        let size = (frame.width, frame.height);
        loop {
            if let Some(keyframe) = &keyframe
                && self.running.as_ref().is_none_or(|r| r.size != size)
            {
                // First, because a window takes one decoder at a time.
                self.running = None;
                let running = loop {
                    match (
                        Running::start(window, frame, keyframe, self.keys, &self.events),
                        fewer(self.keys),
                    ) {
                        (Err(_), Some(keys)) => self.keys = keys,
                        (started, _) => break started?,
                    }
                };
                self.running = Some(running);
            }
            let Some(running) = &self.running else {
                return Ok(());
            };
            let data = keyframe.as_ref().map_or(&frame.data[..], |k| &k.data);
            let Err(error) = running.feed(data, frame.time) else {
                return Ok(());
            };
            // The system takes decoders away, so one that worked gets replaced.
            if !running.progress.shown.load(Relaxed) {
                let Some(keys) = fewer(self.keys) else {
                    return Err(error);
                };
                self.keys = keys;
            }
            self.running = None;
            if keyframe.is_none() {
                (self.events)(Decoded::NeedKeyframe);
                return Ok(());
            }
        }
    }
}

/// All its parameter sets are in `sps`. Without cropping, for the same reason as in `sps.rs`.
fn hevc_keyframe(frame: &Frame) -> Result<sps::Keyframe> {
    let (data, size) = nal::hevc::prepare(&frame.data, None).context("malformed keyframe")?;
    // `VideoView` in Dart cuts off the rest up to this size, and H.264 always has it.
    ensure!(size == coded(frame), "coded as {size:?}");
    let nals = nal::split(&data).into_iter();
    Ok(sps::Keyframe {
        sps: nal::hevc::join(nals.filter(|nal| nal::hevc::is_set(nal))),
        pps: Vec::new(),
        data,
    })
}

/// Whole blocks of 16 pixels.
fn coded(frame: &Frame) -> (u32, u32) {
    let blocks = |pixels: u16| u32::from(pixels).next_multiple_of(16);
    (blocks(frame.width), blocks(frame.height))
}

struct Codec(NonNull<ffi::AMediaCodec>);

// SAFETY: MediaCodec has its own thread and accepts calls from any other.
unsafe impl Send for Codec {}
unsafe impl Sync for Codec {}

impl Drop for Codec {
    fn drop(&mut self) {
        unsafe { ffi::AMediaCodec_delete(self.0.as_ptr()) };
    }
}

#[derive(Default)]
struct Progress {
    /// Time stamps that went in and when.
    queued: Mutex<VecDeque<(i64, Instant)>>,
    shown: AtomicBool,
    stopping: AtomicBool,
}

struct Running {
    codec: Arc<Codec>,
    size: (u16, u16),
    progress: Arc<Progress>,
    output: Option<JoinHandle<()>>,
}

impl Drop for Running {
    fn drop(&mut self) {
        self.progress.stopping.store(true, Relaxed);
        // Wakes the thread, which gets an error.
        unsafe { ffi::AMediaCodec_stop(self.codec.0.as_ptr()) };
        if let Some(output) = self.output.take() {
            let _ = output.join();
        }
    }
}

impl Running {
    fn start(
        window: &Window,
        frame: &Frame,
        keyframe: &sps::Keyframe,
        keys: Keys,
        events: &DecoderEvents,
    ) -> Result<Self> {
        // The rewritten SPS has no cropping.
        let (width, height) = coded(frame);
        let (width, height) = (width as i32, height as i32);
        let mime = if frame.hevc {
            c"video/hevc"
        } else {
            c"video/avc"
        };
        let codec = unsafe { ffi::AMediaCodec_createDecoderByType(mime.as_ptr()) };
        let codec = Codec(NonNull::new(codec).context("no decoder")?);
        let raw = codec.0.as_ptr();
        unsafe {
            let format = ffi::AMediaFormat_new();
            let set = |key: &CStr, value| ffi::AMediaFormat_setInt32(format, key.as_ptr(), value);
            ffi::AMediaFormat_setString(format, c"mime".as_ptr(), mime.as_ptr());
            set(c"width", width);
            set(c"height", height);
            // The default can be too small for a sharp keyframe.
            set(c"max-input-size", (width * height).max(1 << 20));
            for (key, set) in [(c"csd-0", &keyframe.sps), (c"csd-1", &keyframe.pps)] {
                if set.is_empty() {
                    continue;
                }
                ffi::AMediaFormat_setBuffer(format, key.as_ptr(), set.as_ptr().cast(), set.len());
            }
            for &(key, value) in keys {
                set(key, value);
            }
            let window = window.0.as_ptr();
            let configured =
                ffi::AMediaCodec_configure(raw, format, window, std::ptr::null_mut(), 0);
            ffi::AMediaFormat_delete(format);
            check(configured, "configure")?;
            check(ffi::AMediaCodec_start(raw), "start")?;
        }
        let codec = Arc::new(codec);
        let progress = Arc::new(Progress::default());
        let output = {
            let (codec, progress, events) = (codec.clone(), progress.clone(), events.clone());
            move || show(&codec, &progress, &events)
        };
        let output = std::thread::Builder::new()
            .name("decoded".into())
            .spawn(output)?;
        Ok(Self {
            codec,
            size: (frame.width, frame.height),
            progress,
            output: Some(output),
        })
    }

    fn feed(&self, data: &[u8], time: u64) -> Result<()> {
        let codec = self.codec.0.as_ptr();
        let now = Instant::now();
        let patience = INPUT_PATIENCE.as_micros() as i64;
        let index = unsafe { ffi::AMediaCodec_dequeueInputBuffer(codec, patience) };
        let index = usize::try_from(index).context("the decoder takes no input")?;
        let mut size = 0;
        let buffer = unsafe { ffi::AMediaCodec_getInputBuffer(codec, index, &mut size) };
        ensure!(!buffer.is_null(), "the decoder has no input buffer");
        ensure!(
            data.len() <= size,
            "frame larger than the decoder's {size} bytes"
        );
        lock(&self.progress.queued).push_back((time as i64, now));
        unsafe {
            buffer.copy_from_nonoverlapping(data.as_ptr(), data.len());
            let queued = ffi::AMediaCodec_queueInputBuffer(codec, index, 0, data.len(), time, 0);
            check(queued, "queue")
        }
    }
}

fn check(status: ffi::media_status_t, what: &str) -> Result<()> {
    if status != ffi::media_status_t::AMEDIA_OK {
        bail!("decoder: {what} failed with {}", status.0);
    }
    Ok(())
}

/// Shows what comes out at once, and only the last of several that are ready.
fn show(codec: &Codec, progress: &Progress, events: &DecoderEvents) {
    let codec = codec.0.as_ptr();
    let release = |index, render| unsafe {
        ffi::AMediaCodec_releaseOutputBuffer(codec, index, render);
    };
    let mut newest: Option<(usize, i64)> = None;
    while !progress.stopping.load(Relaxed) {
        let mut info = ffi::AMediaCodecBufferInfo {
            offset: 0,
            size: 0,
            presentationTimeUs: 0,
            flags: 0,
        };
        let patience = if newest.is_some() { 0 } else { 1_000_000 };
        let index = unsafe { ffi::AMediaCodec_dequeueOutputBuffer(codec, &mut info, patience) };
        if let Ok(index) = usize::try_from(index) {
            if let Some((older, _)) = newest.replace((index, info.presentationTimeUs)) {
                release(older, false);
            }
            continue;
        }
        match index as i32 {
            ffi::AMEDIACODEC_INFO_TRY_AGAIN_LATER => {
                let Some((index, time)) = newest.take() else {
                    continue;
                };
                release(index, true);
                progress.shown.store(true, Relaxed);
                let mut queued = lock(&progress.queued);
                while let Some((other, since)) = queued.pop_front() {
                    if other == time {
                        events(Decoded::Shown(since.elapsed()));
                        break;
                    }
                }
            }
            ffi::AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED
            | ffi::AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED => {}
            _ => {
                // Its keyframe finds the decoder broken and replaces it.
                if !progress.stopping.load(Relaxed) {
                    events(Decoded::NeedKeyframe);
                }
                return;
            }
        }
    }
}
