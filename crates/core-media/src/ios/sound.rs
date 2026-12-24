//! Plays sound through the output unit of iOS, or of macOS for tests, and hears the microphone.
#[cfg(target_os = "ios")]
use crate::sound::Heard;
use crate::sound::{Fill, RATE};
use anyhow::{Result, ensure};
use objc2_audio_toolbox::*;
use objc2_core_audio_types::*;
use std::ffi::c_void;
use std::ptr::{NonNull, null_mut};
#[cfg(target_os = "ios")]
use std::sync::{
    Arc, Mutex,
    atomic::{AtomicU32, Ordering::Relaxed},
};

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
        let unit = new_unit()?;
        let fill = Box::into_raw(Box::new(fill));
        let speaker = Self { unit, fill };
        let input = kAudioUnitScope_Input;
        set(unit, kAudioUnitProperty_StreamFormat, input, 0, &format(2))?;
        let call = AURenderCallbackStruct {
            inputProc: Some(render),
            inputProcRefCon: fill.cast(),
        };
        set(unit, kAudioUnitProperty_SetRenderCallback, input, 0, &call)?;
        unsafe {
            check(AudioUnitInitialize(unit))?;
            check(AudioOutputUnitStart(unit))?;
        }
        Ok(speaker)
    }
}

fn new_unit() -> Result<AudioUnit> {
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
    Ok(unit)
}

fn set<T>(unit: AudioUnit, property: u32, scope: u32, end: u32, value: &T) -> Result<()> {
    let (value, size) = (std::ptr::from_ref(value).cast(), size_of::<T>() as u32);
    // SAFETY: the callers give each property the type it has.
    check(unsafe { AudioUnitSetProperty(unit, property, scope, end, value, size) })
}

fn format(channels: u32) -> AudioStreamBasicDescription {
    AudioStreamBasicDescription {
        mSampleRate: RATE.into(),
        mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
        mBytesPerPacket: 4 * channels,
        mFramesPerPacket: 1,
        mBytesPerFrame: 4 * channels,
        mChannelsPerFrame: channels,
        mBitsPerChannel: 32,
        mReserved: 0,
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

/// How many microphones are open.
#[cfg(target_os = "ios")]
static HEARING: AtomicU32 = AtomicU32::new(0);

/// The microphone until dropped. The app has to be on the screen.
#[cfg(target_os = "ios")]
pub struct Microphone {
    /// Tells the thread that opens it. The unit is there once it is open.
    _unit: Arc<Mutex<Option<Hearing>>>,
}

#[cfg(target_os = "ios")]
impl Microphone {
    /// Returns before the owner has answered iOS.
    pub fn start(heard: Heard) -> Result<Self> {
        let unit = Arc::new(Mutex::new(None));
        let opened = Arc::downgrade(&unit);
        std::thread::Builder::new()
            .name("microphone".into())
            .spawn(move || {
                let heard = Arc::new(Mutex::new(heard));
                let hears = heard.clone();
                let fail = |error| super::lock(&heard)(Err(error));
                if !super::camera::is_allowed(unsafe { objc2_av_foundation::AVMediaTypeAudio }) {
                    return fail(anyhow::anyhow!("the microphone is not allowed"));
                }
                // Dropped while the owner was asked.
                let Some(unit) = opened.upgrade() else {
                    return;
                };
                match Hearing::start(Box::new(move |sound| super::lock(&hears)(sound))) {
                    Ok(hearing) => *super::lock(&unit) = Some(hearing),
                    Err(error) => fail(error),
                }
            })?;
        Ok(Self { _unit: unit })
    }
}

#[cfg(target_os = "ios")]
struct Hearing(*mut Ear);

/// The unit calls with it until it is disposed of.
#[cfg(target_os = "ios")]
struct Ear {
    unit: AudioUnit,
    heard: Heard,
    mono: Vec<f32>,
    stereo: Vec<f32>,
}

// SAFETY: audio units may be used from any thread, and `heard` is `Send`.
#[cfg(target_os = "ios")]
unsafe impl Send for Hearing {}

#[cfg(target_os = "ios")]
impl Hearing {
    fn start(heard: Heard) -> Result<Self> {
        HEARING.fetch_add(1, Relaxed);
        let ear = Ear {
            unit: null_mut(),
            heard,
            mono: Vec::new(),
            stereo: Vec::new(),
        };
        // From here on its end counts it down again.
        let hearing = Self(Box::into_raw(Box::new(ear)));
        activate_session()?;
        // SAFETY: nothing else uses it before it starts.
        let unit = unsafe { &mut (*hearing.0).unit };
        *unit = new_unit()?;
        let (output, input) = (kAudioUnitScope_Output, kAudioUnitScope_Input);
        // The end 1 is the microphone, 0 the speaker.
        set(*unit, kAudioOutputUnitProperty_EnableIO, input, 1, &1u32)?;
        set(*unit, kAudioOutputUnitProperty_EnableIO, output, 0, &0u32)?;
        let format = format(1);
        set(*unit, kAudioUnitProperty_StreamFormat, output, 1, &format)?;
        let call = AURenderCallbackStruct {
            inputProc: Some(hear),
            inputProcRefCon: hearing.0.cast(),
        };
        let global = kAudioUnitScope_Global;
        set(
            *unit,
            kAudioOutputUnitProperty_SetInputCallback,
            global,
            0,
            &call,
        )?;
        unsafe {
            check(AudioUnitInitialize(*unit))?;
            check(AudioOutputUnitStart(*unit))?;
        }
        Ok(hearing)
    }
}

#[cfg(target_os = "ios")]
impl Drop for Hearing {
    fn drop(&mut self) {
        // SAFETY: disposing waits for `hear`, so nothing uses it after that.
        unsafe {
            let unit = (*self.0).unit;
            if !unit.is_null() {
                AudioOutputUnitStop(unit);
                AudioUnitUninitialize(unit);
                AudioComponentInstanceDispose(unit);
            }
            drop(Box::from_raw(self.0));
        }
        HEARING.fetch_sub(1, Relaxed);
        // Sound that plays goes on as before.
        let _ = activate_session();
    }
}

#[cfg(target_os = "ios")]
unsafe extern "C-unwind" fn hear(
    ear: NonNull<c_void>,
    flags: NonNull<AudioUnitRenderActionFlags>,
    time: NonNull<AudioTimeStamp>,
    end: u32,
    frames: u32,
    _: *mut AudioBufferList,
) -> i32 {
    // SAFETY: it lives as long as the unit, which calls this on one thread.
    let ear = unsafe { ear.cast::<Ear>().as_mut() };
    ear.mono.resize(frames as usize, 0.0);
    let mut buffers = AudioBufferList {
        mNumberBuffers: 1,
        mBuffers: [AudioBuffer {
            mNumberChannels: 1,
            mDataByteSize: frames * 4,
            mData: ear.mono.as_mut_ptr().cast(),
        }],
    };
    let into = NonNull::from(&mut buffers);
    let status = unsafe { AudioUnitRender(ear.unit, flags.as_ptr(), time, end, frames, into) };
    if status == 0 {
        ear.stereo.clear();
        ear.stereo.extend(ear.mono.iter().flat_map(|s| [*s, *s]));
        (ear.heard)(Ok(&ear.stereo));
    }
    status
}

/// The same session as in `Background.swift`, so it does not matter which of the two was first. That
/// one leaves it alone while a microphone is open.
#[cfg(target_os = "ios")]
fn activate_session() -> Result<()> {
    use anyhow::Context;
    use objc2_avf_audio::*;
    let failed = |e: objc2::rc::Retained<objc2_foundation::NSError>| anyhow::anyhow!("{e}");
    unsafe {
        let session = AVAudioSession::sharedInstance();
        let mut options = AVAudioSessionCategoryOptions::MixWithOthers;
        let category = if HEARING.load(Relaxed) > 0 {
            // Else it plays where one holds it to the ear.
            options |= AVAudioSessionCategoryOptions::DefaultToSpeaker;
            AVAudioSessionCategoryPlayAndRecord
        } else {
            AVAudioSessionCategoryPlayback
        };
        session
            .setCategory_withOptions_error(category.context("no audio session")?, options)
            .map_err(failed)?;
        // Only a wish.
        let _ = session.setPreferredIOBufferDuration_error(0.01);
        session.setActive_error(true).map_err(failed)
    }
}
