//! H.264 from pictures, by the hardware.
use super::{check, created};
use anyhow::{Context, Result, ensure};
use objc2_core_foundation::*;
use objc2_core_media::*;
use objc2_core_video::{CVImageBuffer, kCVImageBufferYCbCrMatrix_ITU_R_709_2};
use objc2_video_toolbox::*;
use std::ffi::c_void;
use std::ptr::{NonNull, null, null_mut};

/// Gets the time of a picture and what came of it, a frame and whether that is a keyframe, or
/// nothing when it was skipped. On a thread of the system.
pub type Done = Box<dyn Fn(u64, Result<Option<(Vec<u8>, bool)>>) + Send + Sync>;

pub struct Encoder {
    pub size: (usize, usize),
    session: CFRetained<VTCompressionSession>,
    /// The session calls it until it is invalid.
    done: *mut Done,
}

// SAFETY: a session may be used from any thread.
unsafe impl Send for Encoder {}

impl Encoder {
    pub fn new(size: (usize, usize), fps: u32, bits: u32, done: Done) -> Result<Self> {
        let done = Box::into_raw(Box::new(done));
        let (mut session, mut made) = (null_mut(), 0);
        // The encoder of video calls: nothing waits in it. Older devices have only the usual one.
        let quick = unsafe { kVTVideoEncoderSpecification_EnableLowLatencyRateControl };
        let quick = CFDictionary::from_slices(&[quick], &[CFBoolean::new(true)]);
        for specification in [Some(quick.as_opaque()), None] {
            made = unsafe {
                VTCompressionSession::create(
                    None,
                    size.0 as i32,
                    size.1 as i32,
                    kCMVideoCodecType_H264,
                    specification,
                    None,
                    None,
                    Some(encoded),
                    done.cast(),
                    NonNull::from(&mut session),
                )
            };
            if made == 0 {
                break;
            }
        }
        let session = created(made, session, "start an encoder").inspect_err(|_| {
            // SAFETY: no session has it.
            drop(unsafe { Box::from_raw(done) });
        })?;
        let encoder = Self {
            size,
            session,
            done,
        };
        let number = |n: u32| CFNumber::new_i32(n as i32);
        // What an encoder does not know it ignores.
        unsafe {
            encoder.set(
                kVTCompressionPropertyKey_RealTime,
                CFBoolean::new(true).as_ref(),
            );
            encoder.set(
                kVTCompressionPropertyKey_AllowFrameReordering,
                CFBoolean::new(false).as_ref(),
            );
            encoder.set(
                kVTCompressionPropertyKey_ProfileLevel,
                kVTProfileLevel_H264_High_AutoLevel.as_ref(),
            );
            encoder.set(
                kVTCompressionPropertyKey_ExpectedFrameRate,
                number(fps).as_ref(),
            );
            // The viewer asks when it needs one.
            encoder.set(
                kVTCompressionPropertyKey_MaxKeyFrameInterval,
                number(fps * 600).as_ref(),
            );
            encoder.set(
                kVTCompressionPropertyKey_YCbCrMatrix,
                kCVImageBufferYCbCrMatrix_ITU_R_709_2.as_ref(),
            );
        }
        encoder.set_bitrate(bits);
        Ok(encoder)
    }

    fn set(&self, key: &CFString, value: &CFType) {
        let _ = unsafe { VTSessionSetProperty(self.session.as_ref(), key, Some(value)) };
    }

    pub fn set_bitrate(&self, bits: u32) {
        let bits = CFNumber::new_i32(bits as i32);
        self.set(
            unsafe { kVTCompressionPropertyKey_AverageBitRate },
            bits.as_ref(),
        );
    }

    /// `time` is in microseconds and has to grow. After an error `done` is not called.
    pub fn encode(&self, picture: &CVImageBuffer, time: u64, keyframe: bool) -> Result<()> {
        let force = unsafe { kVTEncodeFrameOptionKey_ForceKeyFrame };
        let options = CFDictionary::from_slices(&[force], &[CFBoolean::new(keyframe)]);
        let status = unsafe {
            self.session.encode_frame(
                picture,
                CMTime::new(time as i64, 1_000_000),
                kCMTimeInvalid,
                Some(options.as_opaque()),
                time as usize as *mut c_void,
                null_mut(),
            )
        };
        check(status, "encode")
    }
}

impl Drop for Encoder {
    fn drop(&mut self) {
        // SAFETY: once nothing is under way and the session is invalid, nothing uses `done`.
        unsafe {
            self.session.complete_frames(kCMTimeInvalid);
            self.session.invalidate();
            drop(Box::from_raw(self.done));
        }
    }
}

unsafe extern "C-unwind" fn encoded(
    done: *mut c_void,
    time: *mut c_void,
    status: i32,
    _: VTEncodeInfoFlags,
    sample: *mut CMSampleBuffer,
) {
    // SAFETY: `Encoder` keeps it, and the sample lives until this returns.
    let (done, sample) = unsafe { (&*done.cast::<Done>(), sample.as_ref()) };
    let frame = check(status, "encode").and_then(|()| sample.map(frame).transpose());
    done(time as u64, frame);
}

/// With start codes in place of the sizes, and a keyframe after its parameter sets.
fn frame(sample: &CMSampleBuffer) -> Result<(Vec<u8>, bool)> {
    let block = unsafe { sample.data_buffer() }.context("no data")?;
    let mut data = vec![0u8; unsafe { block.data_length() }];
    let first = NonNull::from(data.first_mut().context("no data")?).cast();
    check(
        unsafe { block.copy_data_bytes(0, data.len(), first) },
        "read a frame",
    )?;
    let (mut frame, mut keyframe) = (Vec::with_capacity(data.len() + 64), false);
    let mut rest = &data[..];
    while let Some((size, after)) = rest.split_first_chunk::<4>() {
        let size = u32::from_be_bytes(*size) as usize;
        let (nal, after) = after.split_at_checked(size).context("a broken frame")?;
        if nal.first().is_some_and(|kind| kind & 0x1f == 5) && !keyframe {
            keyframe = true;
            let format = unsafe { sample.format_description() }.context("no format")?;
            for index in 0..2 {
                let set = parameter_set(&format, index)?;
                frame.extend([0, 0, 0, 1]);
                frame.extend(set);
            }
        }
        frame.extend([0, 0, 0, 1]);
        frame.extend(nal);
        rest = after;
    }
    Ok((frame, keyframe))
}

fn parameter_set(format: &CMFormatDescription, index: usize) -> Result<&[u8]> {
    let (mut start, mut size) = (null(), 0);
    let status = unsafe {
        CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            format,
            index,
            &mut start,
            &mut size,
            null_mut(),
            null_mut(),
        )
    };
    check(status, "read a parameter set")?;
    ensure!(!start.is_null(), "no parameter set");
    // SAFETY: it belongs to the format.
    Ok(unsafe { std::slice::from_raw_parts(start, size) })
}
