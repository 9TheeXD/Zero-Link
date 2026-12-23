//! Plays sound through the output unit of iOS, or of macOS for tests.
use crate::sound::{Fill, RATE};
use anyhow::{Result, ensure};
use objc2_audio_toolbox::*;
use objc2_core_audio_types::*;
use std::ffi::c_void;
use std::ptr::{NonNull, null_mut};

#[cfg(target_os = "ios")]
const OUTPUT: u32 = u32::from_be_bytes(*b"rioc");
#[cfg(not(target_os = "ios"))]
const OUTPUT: u32 = kAudioUnitSubType_DefaultOutput;

/// Plays until dropped. After a failure or a phone call it asks for no more.
pub struct Speaker {
    unit: AudioUnit,
    /// The unit calls it until it is disposed of.
    fill: *mut Fill,
}

// SAFETY: audio units may be used from any thread, and `fill` is `Send`.
unsafe impl Send for Speaker {}

impl Speaker {
    pub fn start(fill: Fill) -> Result<Self> {
        #[cfg(target_os = "ios")]
        activate_session()?;
        let mut wanted = AudioComponentDescription {
            componentType: kAudioUnitType_Output,
            componentSubType: OUTPUT,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0,
        };
        let mut unit: AudioUnit = null_mut();
        unsafe {
            let component = AudioComponentFindNext(null_mut(), NonNull::from(&mut wanted));
            ensure!(!component.is_null(), "no sound output");
            check(AudioComponentInstanceNew(
                component,
                NonNull::from(&mut unit),
            ))?;
        }
        let fill = Box::into_raw(Box::new(fill));
        let speaker = Self { unit, fill };
        speaker.set(
            kAudioUnitProperty_StreamFormat,
            &AudioStreamBasicDescription {
                mSampleRate: RATE.into(),
                mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 8,
                mFramesPerPacket: 1,
                mBytesPerFrame: 8,
                mChannelsPerFrame: 2,
                mBitsPerChannel: 32,
                mReserved: 0,
            },
        )?;
        speaker.set(
            kAudioUnitProperty_SetRenderCallback,
            &AURenderCallbackStruct {
                inputProc: Some(render),
                inputProcRefCon: fill.cast(),
            },
        )?;
        unsafe {
            check(AudioUnitInitialize(unit))?;
            check(AudioOutputUnitStart(unit))?;
        }
        Ok(speaker)
    }

    fn set<T>(&self, property: AudioUnitPropertyID, value: &T) -> Result<()> {
        let (value, size) = (std::ptr::from_ref(value).cast(), size_of::<T>() as u32);
        // SAFETY: the callers give each property the type it has.
        check(unsafe {
            AudioUnitSetProperty(self.unit, property, kAudioUnitScope_Input, 0, value, size)
        })
    }
}

impl Drop for Speaker {
    fn drop(&mut self) {
        // SAFETY: disposing waits for `render`, so nothing uses `fill` after it.
        unsafe {
            AudioOutputUnitStop(self.unit);
            AudioUnitUninitialize(self.unit);
            AudioComponentInstanceDispose(self.unit);
            drop(Box::from_raw(self.fill));
        }
    }
}

unsafe extern "C-unwind" fn render(
    fill: NonNull<c_void>,
    _: NonNull<AudioUnitRenderActionFlags>,
    _: NonNull<AudioTimeStamp>,
    _: u32,
    _: u32,
    buffers: *mut AudioBufferList,
) -> i32 {
    // SAFETY: `fill` lives as long as the unit, which calls this on one thread, with one buffer for
    // interleaved samples.
    unsafe {
        let buffer = (*buffers).mBuffers[0];
        let samples = buffer.mDataByteSize as usize / size_of::<f32>();
        if !buffer.mData.is_null() {
            let samples = std::slice::from_raw_parts_mut(buffer.mData.cast(), samples);
            fill.cast::<Fill>().as_mut()(samples);
        }
    }
    0
}

fn check(status: i32) -> Result<()> {
    ensure!(status == 0, "sound output: error {status}");
    Ok(())
}

/// The same session as in `Background.swift`, so it does not matter which of the two was first.
#[cfg(target_os = "ios")]
fn activate_session() -> Result<()> {
    use anyhow::Context;
    use objc2_avf_audio::*;
    let failed = |e: objc2::rc::Retained<objc2_foundation::NSError>| anyhow::anyhow!("{e}");
    unsafe {
        let session = AVAudioSession::sharedInstance();
        let playback = AVAudioSessionCategoryPlayback.context("no audio session")?;
        let mix = AVAudioSessionCategoryOptions::MixWithOthers;
        session
            .setCategory_withOptions_error(playback, mix)
            .map_err(failed)?;
        // Only a wish.
        let _ = session.setPreferredIOBufferDuration_error(0.01);
        session.setActive_error(true).map_err(failed)
    }
}
