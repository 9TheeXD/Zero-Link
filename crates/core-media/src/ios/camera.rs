//! The camera and the microphone of this device, while the app is on the screen.
use super::encode::Encoder;
use super::lock;
pub use super::sound::Microphone;
use crate::stream::{Control, End, Ready, Sink};
use crate::{Frame, Output, Settings};
use anyhow::{Context, Error, Result, bail, ensure};
use block2::RcBlock;
use dispatch2::DispatchQueue;
use objc2::rc::Retained;
use objc2::runtime::{AnyObject, Bool, NSObjectProtocol, ProtocolObject};
use objc2::{AnyThread, DefinedClass, class, define_class, msg_send};
use objc2_av_foundation::*;
use objc2_core_media::CMSampleBuffer;
use objc2_core_video::{
    CVPixelBufferGetHeight, CVPixelBufferGetWidth, kCVPixelBufferPixelFormatTypeKey,
    kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
};
use objc2_foundation::{NSDictionary, NSNumber, NSObject, NSString};
use std::sync::atomic::{AtomicU8, Ordering::Relaxed};
use std::sync::{Arc, Mutex, mpsc};
use std::time::Instant;

/// How often in a row the encoder may fail.
const FAILURES: u32 = 5;

/// How the device is held: quarter turns clockwise from upright.
static HELD: AtomicU8 = AtomicU8::new(0);

/// Whether there is a front camera, one at the back, and a lamp beside that.
pub fn lenses() -> (bool, bool, bool) {
    let back = find(false);
    let torch = back.as_ref().is_some_and(|c| unsafe { c.hasTorch() });
    (find(true).is_some(), back.is_some(), torch)
}

fn find(front: bool) -> Option<Retained<AVCaptureDevice>> {
    let position = if front {
        AVCaptureDevicePosition::Front
    } else {
        AVCaptureDevicePosition::Back
    };
    unsafe {
        AVCaptureDevice::defaultDeviceWithDeviceType_mediaType_position(
            AVCaptureDeviceTypeBuiltInWideAngleCamera,
            AVMediaTypeVideo,
            position,
        )
    }
}

/// Waits for the owner when iOS asks.
pub(super) fn is_allowed(media: Option<&AVMediaType>) -> bool {
    let Some(media) = media else {
        return false;
    };
    let status = unsafe { AVCaptureDevice::authorizationStatusForMediaType(media) };
    if status != AVAuthorizationStatus::NotDetermined {
        return status == AVAuthorizationStatus::Authorized;
    }
    let (tell, told) = mpsc::channel();
    let answer = RcBlock::new(move |allowed: Bool| {
        let _ = tell.send(allowed.as_bool());
    });
    unsafe { AVCaptureDevice::requestAccessForMediaType_completionHandler(media, &answer) };
    told.recv().unwrap_or(false)
}

/// Runs until dropped, on a thread of its own because starting takes a while.
pub struct Camera {
    shared: Arc<Shared>,
    /// Without it the thread ends.
    _running: mpsc::Sender<()>,
}

struct Shared {
    ready: Mutex<Ready>,
    sink: Mutex<Sink>,
    now: Mutex<Now>,
}

struct Now {
    keyframe: bool,
    bits: u32,
    /// What the encoder still has.
    pending: u32,
    failures: u32,
}

impl Camera {
    /// `lens` is whether it is the front one, whether the lamp is on, and quarter turns clockwise.
    pub fn start(
        lens: (bool, bool, u8),
        settings: Settings,
        ready: Ready,
        sink: Sink,
    ) -> Result<Self> {
        let shared = Arc::new(Shared {
            ready: Mutex::new(ready),
            sink: Mutex::new(sink),
            now: Mutex::new(Now {
                keyframe: true,
                bits: settings.bits_per_second,
                pending: 0,
                failures: 0,
            }),
        });
        let (running, stopped) = mpsc::channel();
        let camera = Self {
            shared: shared.clone(),
            _running: running,
        };
        let run = move || {
            if let Err(error) = run(lens, settings, &shared, &stopped) {
                lock(&shared.sink)(Err(error));
            }
        };
        std::thread::Builder::new()
            .name("camera".into())
            .spawn(run)?;
        Ok(camera)
    }

    pub fn control(&self, control: Control) {
        let mut now = lock(&self.shared.now);
        match control {
            Control::Keyframe => now.keyframe = true,
            Control::Bitrate(bits) => now.bits = bits,
        }
    }
}

fn run(
    (front, torch, turns): (bool, bool, u8),
    settings: Settings,
    shared: &Arc<Shared>,
    stopped: &mpsc::Receiver<()>,
) -> Result<()> {
    let video = unsafe { AVMediaTypeVideo }.context("no video")?;
    if !is_allowed(Some(video)) {
        bail!(End::Stopped);
    }
    // The owner may have taken a while.
    if stopped.try_recv() == Err(mpsc::TryRecvError::Disconnected) {
        return Ok(());
    }
    let device = find(front).context("no such camera")?;
    let failed = |error: Retained<objc2_foundation::NSError>| Error::msg(error.to_string());
    let output = unsafe { AVCaptureVideoDataOutput::new() };
    let seer = Seer::new(front, turns, settings.fps, shared.clone());
    let queue = DispatchQueue::new("net.yumistack.zerolink.camera", None);
    let session = unsafe { AVCaptureSession::new() };
    let _turning = Turning::start();
    unsafe {
        let input = AVCaptureDeviceInput::deviceInputWithDevice_error(&device).map_err(failed)?;
        // Without a microphone in it, it must leave the sound of the app alone.
        session.setAutomaticallyConfiguresApplicationAudioSession(false);
        session.setAutomaticallyConfiguresCaptureDeviceForWideColor(false);
        ensure!(session.canAddInput(&input), "the camera is not free");
        session.addInput(&input);
        let wanted = if settings.max_size > 1280 {
            AVCaptureSessionPreset1920x1080
        } else {
            AVCaptureSessionPreset1280x720
        };
        if session.canSetSessionPreset(wanted) {
            session.setSessionPreset(wanted);
        }
        // SAFETY: Core Foundation and Foundation share their strings.
        let key = &*std::ptr::from_ref(kCVPixelBufferPixelFormatTypeKey).cast::<NSString>();
        let pixels = NSNumber::new_u32(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
        let pixels: &AnyObject = &pixels;
        output.setVideoSettings(Some(&NSDictionary::from_slices(&[key], &[pixels])));
        output.setSampleBufferDelegate_queue(Some(ProtocolObject::from_ref(&*seer)), Some(&queue));
        ensure!(
            session.canAddOutput(&output),
            "the camera gives no pictures"
        );
        session.addOutput(&output);
        session.startRunning();
        // The session turns it off when it starts.
        if torch && device.hasTorch() && device.lockForConfiguration().is_ok() {
            if device.isTorchModeSupported(AVCaptureTorchMode::On) {
                device.setTorchMode(AVCaptureTorchMode::On);
            }
            device.unlockForConfiguration();
        }
    }
    // shortcut: while a phone call or another app has the camera the picture stands still, and the
    // session goes on by itself after it; tell the viewer when that matters.
    let _ = stopped.recv();
    unsafe {
        session.stopRunning();
        output.setSampleBufferDelegate_queue(None, None);
    }
    // What still uses the delegate is over then.
    queue.exec_sync(|| {});
    Ok(())
}

/// Lets iOS tell how the device is held.
struct Turning;

impl Turning {
    fn start() -> Self {
        DispatchQueue::main().exec_async(|| unsafe {
            let device: Retained<AnyObject> = msg_send![class!(UIDevice), currentDevice];
            let _: () = msg_send![&device, beginGeneratingDeviceOrientationNotifications];
        });
        look();
        Self
    }
}

impl Drop for Turning {
    fn drop(&mut self) {
        DispatchQueue::main().exec_async(|| unsafe {
            let device: Retained<AnyObject> = msg_send![class!(UIDevice), currentDevice];
            let _: () = msg_send![&device, endGeneratingDeviceOrientationNotifications];
        });
    }
}

/// Only the main thread may ask.
fn look() {
    DispatchQueue::main().exec_async(|| {
        // SAFETY: both are as in the headers of UIKit.
        let orientation: isize = unsafe {
            let device: Retained<AnyObject> = msg_send![class!(UIDevice), currentDevice];
            msg_send![&device, orientation]
        };
        let held = match orientation {
            1 => 0,
            2 => 2,
            // The left side is up, then the right one.
            4 => 1,
            3 => 3,
            // It lies flat.
            _ => return,
        };
        HELD.store(held, Relaxed);
    });
}

struct Seeing {
    front: bool,
    turns: u8,
    fps: u32,
    shared: Arc<Shared>,
    begun: Instant,
    /// Only the queue of the camera uses these.
    encoder: Mutex<(Option<Encoder>, u32)>,
    seen: AtomicU8,
}

define_class!(
    #[unsafe(super(NSObject))]
    #[ivars = Seeing]
    struct Seer;

    unsafe impl NSObjectProtocol for Seer {}

    unsafe impl AVCaptureVideoDataOutputSampleBufferDelegate for Seer {
        #[unsafe(method(captureOutput:didOutputSampleBuffer:fromConnection:))]
        fn see(&self, _: &AVCaptureOutput, sample: &CMSampleBuffer, from: &AVCaptureConnection) {
            self.ivars().see(sample, from);
        }
    }
);

impl Seer {
    fn new(front: bool, turns: u8, fps: u32, shared: Arc<Shared>) -> Retained<Self> {
        let this = Self::alloc().set_ivars(Seeing {
            front,
            turns,
            fps,
            shared,
            begun: Instant::now(),
            encoder: Mutex::new((None, 0)),
            seen: AtomicU8::new(0),
        });
        unsafe { msg_send![super(this), init] }
    }
}

/// What turns a picture upright, by quarter turns: a camera sees best when held on its side, and the
/// front one looks from the other side.
#[allow(deprecated)] // Its replacement needs iOS 17.
fn orientation(front: bool, held: u8, turns: u8) -> AVCaptureVideoOrientation {
    use AVCaptureVideoOrientation as To;
    let (first, third, held) = if front {
        (To::LandscapeLeft, To::LandscapeRight, 4 - held % 4)
    } else {
        (To::LandscapeRight, To::LandscapeLeft, held)
    };
    let all = [first, To::Portrait, third, To::PortraitUpsideDown];
    all[usize::from((1 + held + turns) % 4)]
}

impl Seeing {
    #[allow(deprecated)]
    fn see(&self, sample: &CMSampleBuffer, from: &AVCaptureConnection) {
        if self.seen.fetch_add(1, Relaxed).is_multiple_of(8) {
            look();
        }
        unsafe {
            let wanted = orientation(self.front, HELD.load(Relaxed), self.turns);
            if from.isVideoOrientationSupported() && from.videoOrientation() != wanted {
                // Not as a mirror: that is for the one who looks into it.
                if from.isVideoMirroringSupported() {
                    from.setAutomaticallyAdjustsVideoMirroring(false);
                    from.setVideoMirrored(false);
                }
                return from.setVideoOrientation(wanted);
            }
        }
        let (keyframe, bits) = {
            let mut now = lock(&self.shared.now);
            // Here pictures are skipped, never after the encoder.
            if now.pending >= 2 || !lock(&self.shared.ready)() {
                return;
            }
            now.pending += 1;
            (std::mem::take(&mut now.keyframe), now.bits)
        };
        if let Err(error) = self.encode(sample, keyframe, bits) {
            lock(&self.encoder).0 = None;
            self.shared.failed(error);
        }
    }

    fn encode(&self, sample: &CMSampleBuffer, keyframe: bool, bits: u32) -> Result<()> {
        let picture = unsafe { sample.image_buffer() }.context("no picture")?;
        let size = (
            CVPixelBufferGetWidth(&picture),
            CVPixelBufferGetHeight(&picture),
        );
        let mut encoder = lock(&self.encoder);
        let (encoder, set) = &mut *encoder;
        if encoder.as_ref().is_none_or(|encoder| encoder.size != size) {
            // Its last pictures come out first.
            *encoder = None;
            let shared = self.shared.clone();
            let done = move |time, frame| shared.done(time, size, frame);
            *encoder = Some(Encoder::new(size, self.fps, bits, Box::new(done))?);
            *set = bits;
        }
        let encoder = encoder.as_ref().context("no encoder")?;
        if *set != bits {
            encoder.set_bitrate(bits);
            *set = bits;
        }
        let time = self.begun.elapsed().as_micros() as u64;
        encoder.encode(&picture, time, keyframe)
    }
}

impl Shared {
    fn done(&self, time: u64, size: (usize, usize), frame: Result<Option<(Vec<u8>, bool)>>) {
        match frame {
            Ok(frame) => {
                {
                    let mut now = lock(&self.now);
                    now.pending = now.pending.saturating_sub(1);
                    now.failures = 0;
                }
                let Some((data, keyframe)) = frame else {
                    return;
                };
                lock(&self.sink)(Ok(Output::Frame(Frame {
                    keyframe,
                    hevc: false,
                    time,
                    width: size.0 as u16,
                    height: size.1 as u16,
                    data: data.into(),
                })));
            }
            Err(error) => self.failed(error),
        }
    }

    fn failed(&self, error: Error) {
        let is_over = {
            let mut now = lock(&self.now);
            now.pending = now.pending.saturating_sub(1);
            now.keyframe = true;
            now.failures += 1;
            now.failures == FAILURES
        };
        if is_over {
            lock(&self.sink)(Err(error));
        }
    }
}
