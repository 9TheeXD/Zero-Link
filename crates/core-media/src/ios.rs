//! H.264 and HEVC through VideoToolbox, to a Flutter texture. The plugin `zl_video` puts the callbacks that
//! show a picture into the registry here, under the id of their texture.
#[cfg(target_os = "ios")]
pub mod camera;
#[cfg_attr(not(target_os = "ios"), allow(dead_code))]
mod encode;
#[allow(dead_code, clippy::duplicate_mod)]
#[path = "windows/nal.rs"]
mod nal;
pub(crate) mod sound;
#[cfg(test)]
mod tests;

use crate::{Decoded, DecoderEvents, Frame};
use anyhow::{Context, Result, ensure};
use objc2_core_foundation::{
    CFBoolean, CFDictionary, CFNumber, CFRetained, CFString, CFType, Type,
};
use objc2_core_media::{
    CMBlockBuffer, CMFormatDescription, CMSampleBuffer, CMTime,
    CMVideoFormatDescriptionCreateFromH264ParameterSets,
    CMVideoFormatDescriptionCreateFromHEVCParameterSets, kCMBlockBufferAssureMemoryNowFlag,
    kCMVideoCodecType_HEVC,
};
use objc2_core_video::{
    CVImageBuffer, kCVPixelBufferIOSurfacePropertiesKey, kCVPixelBufferMetalCompatibilityKey,
    kCVPixelBufferPixelFormatTypeKey, kCVPixelFormatType_32BGRA,
};
use objc2_video_toolbox::{
    VTDecodeFrameFlags, VTDecodeInfoFlags, VTDecompressionOutputCallbackRecord,
    VTDecompressionSession, VTIsHardwareDecodeSupported,
};
use std::collections::BTreeMap;
use std::ffi::c_void;
use std::ptr::{NonNull, null, null_mut};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError, Weak};
use std::time::Instant;

/// A `CVPixelBuffer` for the texture with this id, which has to retain it to keep it.
pub type Show = extern "C" fn(texture: i64, picture: NonNull<CVImageBuffer>);

/// So many keyframes in a row may fail. The system takes the decoder away when the app leaves the
/// screen, which can be before the app hears of it.
const FAILURES: u32 = 5;

/// The system decodes it by itself where the chip does not.
pub fn hevc_decoder(by_hardware: bool) -> bool {
    !by_hardware || unsafe { VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC) }
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

struct Texture {
    /// None while the app is in the background.
    show: Option<Show>,
    decoder: Weak<Mutex<State>>,
}

static TEXTURES: Mutex<BTreeMap<i64, Texture>> = Mutex::new(BTreeMap::new());

/// Without `show` the decoder is given back to the system, and `show` before is not called again.
#[unsafe(no_mangle)]
pub extern "C" fn zl_video_set(texture: i64, show: Option<Show>) {
    let mut textures = lock(&TEXTURES);
    let texture = textures.entry(texture).or_insert_with(|| Texture {
        show: None,
        decoder: Weak::new(),
    });
    texture.show = show;
    if let Some(decoder) = texture.decoder.upgrade() {
        lock(&decoder).show_with(show);
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn zl_video_remove(texture: i64) {
    let removed = lock(&TEXTURES).remove(&texture);
    if let Some(decoder) = removed.and_then(|t| t.decoder.upgrade()) {
        lock(&decoder).show_with(None);
    }
}

pub struct Decoder(Arc<Mutex<State>>);

impl Decoder {
    /// `texture` is the id of a `VideoTexture` in Dart. Takes it over from the decoder before.
    pub fn new(id: i64, events: DecoderEvents) -> Result<Self> {
        let mut textures = lock(&TEXTURES);
        let texture = textures.get_mut(&id).context("no such texture")?;
        if let Some(old) = texture.decoder.upgrade() {
            lock(&old).show_with(None);
        }
        let state = Arc::new(Mutex::new(State {
            texture: id,
            show: texture.show,
            session: None,
            hevc: false,
            failures: 0,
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
    texture: i64,
    show: Option<Show>,
    session: Option<Session>,
    hevc: bool,
    failures: u32,
    events: DecoderEvents,
}

impl State {
    fn show_with(&mut self, show: Option<Show>) {
        self.session = None;
        self.show = show;
        if show.is_some() {
            (self.events)(Decoded::NeedKeyframe);
        }
    }

    fn push(&mut self, frame: &Frame) -> Result<()> {
        let Some(show) = self.show else {
            return Ok(());
        };
        let begun = Instant::now();
        if frame.hevc != self.hevc {
            (self.session, self.hevc, self.failures) = (None, frame.hevc, 0);
        }
        match self.decode(frame) {
            Ok(Some(picture)) => {
                self.failures = 0;
                show(self.texture, CFRetained::as_ptr(&picture));
                (self.events)(Decoded::Shown(begun.elapsed()));
            }
            Ok(None) => {}
            Err(error) => {
                self.session = None;
                self.failures += u32::from(frame.keyframe);
                if self.failures == FAILURES {
                    return Err(error);
                }
                (self.events)(Decoded::NeedKeyframe);
            }
        }
        Ok(())
    }

    /// None when there is no picture to show for it.
    fn decode(&mut self, frame: &Frame) -> Result<Option<CFRetained<CVImageBuffer>>> {
        let cut;
        let data = if frame.hevc && frame.keyframe {
            let shown = (frame.width.into(), frame.height.into());
            cut = nal::hevc::prepare(&frame.data, Some(shown)).context("malformed keyframe")?;
            &cut.0[..]
        } else {
            &frame.data
        };
        let is_set = |nal: &&[u8]| match frame.hevc {
            true => nal::hevc::is_set(nal),
            false => matches!(nal.first().map(|b| b & 0x1f), Some(7 | 8)),
        };
        let (sets, picture): (Vec<_>, Vec<_>) = nal::split(data).into_iter().partition(is_set);
        if frame.keyframe && self.session.as_ref().is_none_or(|s| s.sets != sets) {
            self.session = None;
            self.session = Some(Session::new(sets, frame.hevc)?);
        }
        match &self.session {
            Some(session) => session.decode(&picture),
            None => Ok(None),
        }
    }
}

struct Session {
    /// The parameter sets it was made for.
    sets: Vec<Vec<u8>>,
    format: CFRetained<CMFormatDescription>,
    session: CFRetained<VTDecompressionSession>,
}

// SAFETY: both accept calls from any thread, and the mutex around it lets in one at a time.
unsafe impl Send for Session {}

impl Drop for Session {
    fn drop(&mut self) {
        unsafe { self.session.invalidate() };
    }
}

impl Session {
    fn new(sets: Vec<&[u8]>, hevc: bool) -> Result<Self> {
        let first = |set: &&[u8]| NonNull::from(&set[0]);
        let mut pointers: Vec<_> = sets.iter().map(first).collect();
        let mut sizes: Vec<_> = sets.iter().map(|set| set.len()).collect();
        ensure!(!sets.is_empty(), "a keyframe without parameter sets");
        let mut format = null();
        let (count, format_of) = (sets.len(), NonNull::from(&mut format));
        let pointers = NonNull::from(&mut pointers[0]);
        let sizes = NonNull::from(&mut sizes[0]);
        let made = unsafe {
            if hevc {
                CMVideoFormatDescriptionCreateFromHEVCParameterSets(
                    None, count, pointers, sizes, 4, None, format_of,
                )
            } else {
                CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    None, count, pointers, sizes, 4, format_of,
                )
            }
        };
        let format = created(made, format.cast_mut(), "read the parameter sets")?;

        // Flutter takes YUV for BT.601, so the conversion has to happen before.
        let pixels = CFNumber::new_i32(kCVPixelFormatType_32BGRA as i32);
        let surface = CFDictionary::<CFString, CFType>::empty();
        let attributes = CFDictionary::<CFString, CFType>::from_slices(
            &unsafe {
                [
                    kCVPixelBufferPixelFormatTypeKey,
                    kCVPixelBufferIOSurfacePropertiesKey,
                    kCVPixelBufferMetalCompatibilityKey,
                ]
            },
            &[&pixels, surface.as_ref(), CFBoolean::new(true)],
        );
        let output = VTDecompressionOutputCallbackRecord {
            decompressionOutputCallback: Some(decoded),
            decompressionOutputRefCon: null_mut(),
        };
        let mut session = null_mut();
        let made = unsafe {
            VTDecompressionSession::create(
                None,
                &format,
                None,
                Some(attributes.as_opaque()),
                &output,
                NonNull::from(&mut session),
            )
        };
        Ok(Self {
            sets: sets.into_iter().map(<[u8]>::to_vec).collect(),
            session: created(made, session, "start")?,
            format,
        })
    }

    fn decode(&self, nals: &[&[u8]]) -> Result<Option<CFRetained<CVImageBuffer>>> {
        let mut data = Vec::new();
        for nal in nals {
            data.extend((nal.len() as u32).to_be_bytes());
            data.extend(*nal);
        }
        let Some(first) = data.first() else {
            return Ok(None);
        };
        let mut block = null_mut();
        let made = unsafe {
            CMBlockBuffer::create_with_memory_block(
                None,
                null_mut(),
                data.len(),
                None,
                null(),
                0,
                data.len(),
                kCMBlockBufferAssureMemoryNowFlag,
                NonNull::from(&mut block),
            )
        };
        let block = created(made, block, "get memory")?;
        let first = NonNull::from(first).cast();
        check(
            unsafe { CMBlockBuffer::replace_data_bytes(first, &block, 0, data.len()) },
            "fill memory",
        )?;
        let mut sample = null_mut();
        let made = unsafe {
            CMSampleBuffer::create_ready(
                None,
                Some(&block),
                Some(&self.format),
                1,
                0,
                null(),
                1,
                &data.len(),
                NonNull::from(&mut sample),
            )
        };
        let sample = created(made, sample, "make a sample")?;
        let mut output = Output::default();
        // Without the flag for asynchronous decoding it calls `decoded` before it returns.
        let status = unsafe {
            self.session.decode_frame(
                &sample,
                VTDecodeFrameFlags::empty(),
                (&raw mut output).cast(),
                null_mut(),
            )
        };
        check(status, "decode")?;
        check(output.status, "decode")?;
        Ok(output.picture)
    }
}

#[derive(Default)]
struct Output {
    status: i32,
    picture: Option<CFRetained<CVImageBuffer>>,
}

unsafe extern "C-unwind" fn decoded(
    _: *mut c_void,
    output: *mut c_void,
    status: i32,
    _: VTDecodeInfoFlags,
    picture: *mut CVImageBuffer,
    _: CMTime,
    _: CMTime,
) {
    let output = unsafe { &mut *output.cast::<Output>() };
    output.status = status;
    output.picture = NonNull::new(picture).map(|p| unsafe { CFRetained::retain(p) });
}

fn check(status: i32, what: &str) -> Result<()> {
    ensure!(status == 0, "decoder: {what} failed with {status}");
    Ok(())
}

/// Takes over what a `Create` function returned.
fn created<T: Type>(status: i32, made: *mut T, what: &str) -> Result<CFRetained<T>> {
    check(status, what)?;
    let made = NonNull::new(made).with_context(|| format!("decoder: {what} gave nothing"))?;
    Ok(unsafe { CFRetained::from_raw(made) })
}
