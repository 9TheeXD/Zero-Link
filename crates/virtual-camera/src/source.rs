//! What Media Foundation wants of a camera, after Microsoft's sample "VirtualCamera": something that
//! activates a media source, which has one stream, which gives a sample for every request.
use crate::Alive;
use crate::shared::{self, Shared, is_size, nv12};
use std::ffi::c_void;
use std::sync::{Mutex, MutexGuard, PoisonError};
use windows::Win32::Foundation::{E_INVALIDARG, E_NOTIMPL, E_POINTER, ERROR_SET_NOT_FOUND};
use windows::Win32::Media::KernelStreaming::*;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Com::StructuredStorage::PROPVARIANT;
use windows::Win32::System::LibraryLoader::{GetProcAddress, LoadLibraryW};
use windows::core::{
    BOOL, GUID, HRESULT, IUnknown, Interface, PCWSTR, PWSTR, Ref, Result, implement, s, w,
};

const STREAM: u32 = 0;
const FPS: u32 = 30;
/// One frame in units of 100 ns.
const FRAME: i64 = 10_000_000 / FPS as i64;

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

fn attributes() -> Result<IMFAttributes> {
    let mut attributes = None;
    unsafe { MFCreateAttributes(&mut attributes, 8) }?;
    attributes.ok_or_else(|| E_POINTER.into())
}

#[implement(IMFActivate)]
pub struct Activate {
    /// Windows copies here what the app told the camera.
    attributes: IMFAttributes,
    _alive: Alive,
}

// SAFETY, here and below: the objects of Media Foundation may be used from any thread.
unsafe impl Send for Activate {}
unsafe impl Sync for Activate {}

impl Activate {
    pub fn new() -> Result<Self> {
        let attributes = attributes()?;
        // Media Foundation looks for it in every activation object.
        unsafe { attributes.SetGUID(&MFT_TRANSFORM_CLSID_Attribute, &shared::CLASS) }?;
        Ok(Self {
            attributes,
            _alive: Alive::new(),
        })
    }
}

impl IMFActivate_Impl for Activate_Impl {
    fn ActivateObject(&self, id: *const GUID, object: *mut *mut c_void) -> Result<()> {
        if id.is_null() || object.is_null() {
            return Err(E_POINTER.into());
        }
        let source = Source::start(&self.attributes)?;
        // SAFETY: COM passes `id` and a place for a pointer.
        unsafe { source.query(id, object) }.ok()
    }

    fn ShutdownObject(&self) -> Result<()> {
        Ok(())
    }

    fn DetachObject(&self) -> Result<()> {
        Ok(())
    }
}

/// All of it goes to the object that keeps them.
impl IMFAttributes_Impl for Activate_Impl {
    fn GetItem(&self, key: *const GUID, value: *mut PROPVARIANT) -> Result<()> {
        unsafe { self.attributes.GetItem(key, Some(value)) }
    }
    fn GetItemType(&self, key: *const GUID) -> Result<MF_ATTRIBUTE_TYPE> {
        unsafe { self.attributes.GetItemType(key) }
    }
    fn CompareItem(&self, key: *const GUID, value: *const PROPVARIANT) -> Result<BOOL> {
        unsafe { self.attributes.CompareItem(key, value) }
    }
    fn Compare(&self, theirs: Ref<IMFAttributes>, kind: MF_ATTRIBUTES_MATCH_TYPE) -> Result<BOOL> {
        unsafe { self.attributes.Compare(theirs.as_ref(), kind) }
    }
    fn GetUINT32(&self, key: *const GUID) -> Result<u32> {
        unsafe { self.attributes.GetUINT32(key) }
    }
    fn GetUINT64(&self, key: *const GUID) -> Result<u64> {
        unsafe { self.attributes.GetUINT64(key) }
    }
    fn GetDouble(&self, key: *const GUID) -> Result<f64> {
        unsafe { self.attributes.GetDouble(key) }
    }
    fn GetGUID(&self, key: *const GUID) -> Result<GUID> {
        unsafe { self.attributes.GetGUID(key) }
    }
    fn GetStringLength(&self, key: *const GUID) -> Result<u32> {
        unsafe { self.attributes.GetStringLength(key) }
    }
    fn GetString(&self, key: *const GUID, value: PWSTR, size: u32, length: *mut u32) -> Result<()> {
        let all = &self.attributes;
        unsafe { (all.vtable().GetString)(all.as_raw(), key, value, size, length) }.ok()
    }
    fn GetAllocatedString(
        &self,
        key: *const GUID,
        value: *mut PWSTR,
        length: *mut u32,
    ) -> Result<()> {
        unsafe { self.attributes.GetAllocatedString(key, value, length) }
    }
    fn GetBlobSize(&self, key: *const GUID) -> Result<u32> {
        unsafe { self.attributes.GetBlobSize(key) }
    }
    fn GetBlob(&self, key: *const GUID, value: *mut u8, size: u32, used: *mut u32) -> Result<()> {
        let all = &self.attributes;
        unsafe { (all.vtable().GetBlob)(all.as_raw(), key, value, size, used) }.ok()
    }
    fn GetAllocatedBlob(
        &self,
        key: *const GUID,
        value: *mut *mut u8,
        size: *mut u32,
    ) -> Result<()> {
        unsafe { self.attributes.GetAllocatedBlob(key, value, size) }
    }
    fn GetUnknown(
        &self,
        key: *const GUID,
        id: *const GUID,
        object: *mut *mut c_void,
    ) -> Result<()> {
        let all = &self.attributes;
        unsafe { (all.vtable().GetUnknown)(all.as_raw(), key, id, object) }.ok()
    }
    fn SetItem(&self, key: *const GUID, value: *const PROPVARIANT) -> Result<()> {
        unsafe { self.attributes.SetItem(key, value) }
    }
    fn DeleteItem(&self, key: *const GUID) -> Result<()> {
        unsafe { self.attributes.DeleteItem(key) }
    }
    fn DeleteAllItems(&self) -> Result<()> {
        unsafe { self.attributes.DeleteAllItems() }
    }
    fn SetUINT32(&self, key: *const GUID, value: u32) -> Result<()> {
        unsafe { self.attributes.SetUINT32(key, value) }
    }
    fn SetUINT64(&self, key: *const GUID, value: u64) -> Result<()> {
        unsafe { self.attributes.SetUINT64(key, value) }
    }
    fn SetDouble(&self, key: *const GUID, value: f64) -> Result<()> {
        unsafe { self.attributes.SetDouble(key, value) }
    }
    fn SetGUID(&self, key: *const GUID, value: *const GUID) -> Result<()> {
        unsafe { self.attributes.SetGUID(key, value) }
    }
    fn SetString(&self, key: *const GUID, value: &PCWSTR) -> Result<()> {
        unsafe { self.attributes.SetString(key, *value) }
    }
    fn SetBlob(&self, key: *const GUID, value: *const u8, size: u32) -> Result<()> {
        let all = &self.attributes;
        unsafe { (all.vtable().SetBlob)(all.as_raw(), key, value, size) }.ok()
    }
    fn SetUnknown(&self, key: *const GUID, value: Ref<IUnknown>) -> Result<()> {
        unsafe { self.attributes.SetUnknown(key, value.as_ref()) }
    }
    fn LockStore(&self) -> Result<()> {
        unsafe { self.attributes.LockStore() }
    }
    fn UnlockStore(&self) -> Result<()> {
        unsafe { self.attributes.UnlockStore() }
    }
    fn GetCount(&self) -> Result<u32> {
        unsafe { self.attributes.GetCount() }
    }
    fn GetItemByIndex(&self, index: u32, key: *mut GUID, value: *mut PROPVARIANT) -> Result<()> {
        unsafe { self.attributes.GetItemByIndex(index, key, Some(value)) }
    }
    fn CopyAllItems(&self, target: Ref<IMFAttributes>) -> Result<()> {
        unsafe { self.attributes.CopyAllItems(target.as_ref()) }
    }
}

/// `None` once it is shut down.
struct Open {
    attributes: IMFAttributes,
    events: IMFMediaEventQueue,
    presentation: IMFPresentationDescriptor,
    stream: IMFMediaStream2,
    /// Whether the stream was told before.
    known: bool,
    started: bool,
}

unsafe impl Send for Open {}

#[implement(IMFMediaSourceEx, IMFGetService, IKsControl, IMFSampleAllocatorControl)]
struct Source {
    open: Mutex<Option<Open>>,
    _alive: Alive,
}

impl Source {
    fn start(told: &IMFAttributes) -> Result<IMFMediaSourceEx> {
        let packed = unsafe { told.GetUINT64(&shared::SIZE) }.unwrap_or_default();
        let size = ((packed >> 32) as u32, packed as u32);
        let size = if is_size(size) { size } else { (1280, 720) };
        let attributes = attributes()?;
        unsafe { told.CopyAllItems(&attributes) }?;
        // Programs that ask for profiles want at least this one. Others work without.
        if let Ok(profiles) = profiles() {
            unsafe { attributes.SetUnknown(&MF_DEVICEMFT_SENSORPROFILE_COLLECTION, &profiles) }?;
        }
        let kind = kind(size)?;
        let descriptor = unsafe { MFCreateStreamDescriptor(STREAM, &[Some(kind.clone())]) }?;
        unsafe { descriptor.GetMediaTypeHandler()?.SetCurrentMediaType(&kind) }?;
        describe(&descriptor.cast()?)?;
        let stream = Stream {
            open: Mutex::new(Some(Streaming {
                source: None,
                events: unsafe { MFCreateEventQueue() }?,
                descriptor: descriptor.clone(),
                allocator: None,
                state: MF_STREAM_STATE_STOPPED,
                size,
                // Only the service may make it. Elsewhere, and before the app writes, it is black.
                shared: user(told).and_then(|user| Shared::create(&user, size).ok()),
                next: Vec::new(),
                last: black(size),
            })),
            _alive: Alive::new(),
        };
        let stream: IMFMediaStream2 = stream.into();
        let descriptors = [Some(descriptor)];
        let open = Open {
            attributes,
            events: unsafe { MFCreateEventQueue() }?,
            presentation: unsafe { MFCreatePresentationDescriptor(Some(&descriptors)) }?,
            stream: stream.clone(),
            known: false,
            started: false,
        };
        unsafe { open.presentation.SelectStream(0) }?;
        let source: IMFMediaSourceEx = Source {
            open: Mutex::new(Some(open)),
            _alive: Alive::new(),
        }
        .into();
        let stream = stream.cast_object_ref::<Stream>()?;
        // Each holds the other until `Shutdown`, as Media Foundation demands.
        stream.with(|s| {
            s.source = Some(source.cast()?);
            Ok(())
        })?;
        Ok(source)
    }

    fn with<T>(&self, work: impl FnOnce(&mut Open) -> Result<T>) -> Result<T> {
        match &mut *lock(&self.open) {
            Some(open) => work(open),
            None => Err(MF_E_SHUTDOWN.into()),
        }
    }
}

fn user(told: &IMFAttributes) -> Option<String> {
    let mut text = [0u16; 200];
    let mut length = 0;
    unsafe { told.GetString(&shared::USER, &mut text, Some(&mut length)) }.ok()?;
    String::from_utf16(text.get(..length as usize)?).ok()
}

fn kind(size: (u32, u32)) -> Result<IMFMediaType> {
    let pair = |(a, b): (u32, u32)| u64::from(a) << 32 | u64::from(b);
    unsafe {
        let kind = MFCreateMediaType()?;
        kind.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)?;
        kind.SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_NV12)?;
        kind.SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)?;
        kind.SetUINT32(&MF_MT_ALL_SAMPLES_INDEPENDENT, 1)?;
        kind.SetUINT64(&MF_MT_FRAME_SIZE, pair(size))?;
        kind.SetUINT64(&MF_MT_FRAME_RATE, pair((FPS, 1)))?;
        kind.SetUINT64(&MF_MT_PIXEL_ASPECT_RATIO, pair((1, 1)))?;
        kind.SetUINT32(&MF_MT_DEFAULT_STRIDE, size.0)?;
        kind.SetUINT32(&MF_MT_AVG_BITRATE, nv12(size) as u32 * 8 * FPS)?;
        kind.SetUINT32(&MF_MT_YUV_MATRIX, MFVideoTransferMatrix_BT709.0 as u32)?;
        kind.SetUINT32(&MF_MT_VIDEO_NOMINAL_RANGE, MFNominalRange_16_235.0 as u32)?;
        Ok(kind)
    }
}

/// Says that the stream is a camera, which several programs may use at once.
fn describe(attributes: &IMFAttributes) -> Result<()> {
    unsafe {
        attributes.SetGUID(&MF_DEVICESTREAM_STREAM_CATEGORY, &PINNAME_VIDEO_CAPTURE)?;
        attributes.SetUINT32(&MF_DEVICESTREAM_STREAM_ID, STREAM)?;
        attributes.SetUINT32(&MF_DEVICESTREAM_FRAMESERVER_SHARED, 1)?;
        let colour = MFFrameSourceTypes_Color.0 as u32;
        attributes.SetUINT32(&MF_DEVICESTREAM_ATTRIBUTE_FRAMESOURCE_TYPES, colour)
    }
}

/// Loaded by hand, so that this also starts where that library is absent.
fn profiles() -> Result<IUnknown> {
    type NewCollection =
        unsafe extern "system" fn(*mut Option<IMFSensorProfileCollection>) -> HRESULT;
    type NewProfile = unsafe extern "system" fn(
        *const GUID,
        u32,
        PCWSTR,
        *mut Option<IMFSensorProfile>,
    ) -> HRESULT;
    let missing = || windows::core::Error::from(E_NOTIMPL);
    unsafe {
        let library = LoadLibraryW(w!("mfsensorgroup.dll"))?;
        let find = |name| GetProcAddress(library, name).ok_or_else(missing);
        // SAFETY: as their documentation has them.
        let new_collection: NewCollection =
            std::mem::transmute(find(s!("MFCreateSensorProfileCollection"))?);
        let new_profile: NewProfile = std::mem::transmute(find(s!("MFCreateSensorProfile"))?);
        let (mut collection, mut profile) = (None, None);
        new_collection(&mut collection).ok()?;
        new_profile(&KSCAMERAPROFILE_Legacy, 0, PCWSTR::null(), &mut profile).ok()?;
        let collection = collection.ok_or_else(missing)?;
        let profile = profile.ok_or_else(missing)?;
        profile.AddProfileFilter(STREAM, w!("((RES==;FRT<=30,1;SUT==))"))?;
        collection.AddProfile(&profile)?;
        collection.cast()
    }
}

/// A moment, as events carry it.
fn now() -> PROPVARIANT {
    PROPVARIANT::from(unsafe { MFGetSystemTime() })
}

fn tell(events: &IMFMediaEventQueue, event: MF_EVENT_TYPE, at: Option<PROPVARIANT>) -> Result<()> {
    let at = at.unwrap_or_default();
    let nothing = GUID::zeroed();
    unsafe { events.QueueEventParamVar(event.0 as u32, &nothing, HRESULT(0), &at) }
}

fn tell_about(events: &IMFMediaEventQueue, event: MF_EVENT_TYPE, what: &IUnknown) -> Result<()> {
    let nothing = GUID::zeroed();
    unsafe { events.QueueEventParamUnk(event.0 as u32, &nothing, HRESULT(0), what) }
}

/// The same for both: everything goes to the queue.
macro_rules! events {
    ($object:ident) => {
        impl IMFMediaEventGenerator_Impl for $object {
            fn GetEvent(
                &self,
                flags: MEDIA_EVENT_GENERATOR_GET_EVENT_FLAGS,
            ) -> Result<IMFMediaEvent> {
                // It can wait for ever, so not while the lock is held.
                let events = self.with(|open| Ok(open.events.clone()))?;
                unsafe { events.GetEvent(flags.0) }
            }

            fn BeginGetEvent(
                &self,
                callback: Ref<IMFAsyncCallback>,
                state: Ref<IUnknown>,
            ) -> Result<()> {
                let (callback, state) = (callback.as_ref(), state.as_ref());
                self.with(|open| unsafe { open.events.BeginGetEvent(callback, state) })
            }

            fn EndGetEvent(&self, result: Ref<IMFAsyncResult>) -> Result<IMFMediaEvent> {
                self.with(|open| unsafe { open.events.EndGetEvent(result.as_ref()) })
            }

            fn QueueEvent(
                &self,
                event: u32,
                extended: *const GUID,
                status: HRESULT,
                value: *const PROPVARIANT,
            ) -> Result<()> {
                self.with(|open| unsafe {
                    open.events
                        .QueueEventParamVar(event, extended, status, value)
                })
            }
        }
    };
}
events!(Source_Impl);
events!(Stream_Impl);

impl IMFMediaSource_Impl for Source_Impl {
    fn GetCharacteristics(&self) -> Result<u32> {
        self.with(|_| Ok(MFMEDIASOURCE_IS_LIVE.0 as u32))
    }

    fn CreatePresentationDescriptor(&self) -> Result<IMFPresentationDescriptor> {
        self.with(|open| unsafe { open.presentation.Clone() })
    }

    fn Start(
        &self,
        wanted: Ref<IMFPresentationDescriptor>,
        format: *const GUID,
        _from: *const PROPVARIANT,
    ) -> Result<()> {
        let wanted = wanted.ok()?;
        // SAFETY: null or valid.
        if unsafe { format.as_ref() }.is_some_and(|format| *format != GUID::zeroed()) {
            return Err(MF_E_UNSUPPORTED_TIME_FORMAT.into());
        }
        self.with(|open| {
            if unsafe { wanted.GetStreamDescriptorCount() }? != 1 {
                return Err(E_INVALIDARG.into());
            }
            let (mut selected, mut descriptor) = (BOOL::default(), None);
            unsafe { wanted.GetStreamDescriptorByIndex(0, &mut selected, &mut descriptor) }?;
            let descriptor = descriptor.ok_or(windows::core::Error::from(E_POINTER))?;
            let stream = open.stream.cast_object_ref::<Stream>()?;
            if selected.as_bool() {
                unsafe { open.presentation.SelectStream(0) }?;
                let event = if open.known {
                    MEUpdatedStream
                } else {
                    MENewStream
                };
                tell_about(&open.events, event, &open.stream.cast()?)?;
                open.known = true;
                let kind = unsafe { descriptor.GetMediaTypeHandler()?.GetCurrentMediaType() }?;
                stream.with(|stream| stream.run(&kind, true))?;
            } else {
                unsafe { open.presentation.DeselectStream(0) }?;
                stream.with(|stream| stream.stop(open.started))?;
            }
            open.started = true;
            tell(&open.events, MESourceStarted, Some(now()))
        })
    }

    fn Stop(&self) -> Result<()> {
        self.with(|open| {
            if !open.started {
                return Err(MF_E_INVALID_STATE_TRANSITION.into());
            }
            open.started = false;
            let stream = open.stream.cast_object_ref::<Stream>()?;
            stream.with(|stream| stream.stop(true))?;
            tell(&open.events, MESourceStopped, Some(now()))
        })
    }

    fn Pause(&self) -> Result<()> {
        Err(MF_E_INVALID_STATE_TRANSITION.into())
    }

    fn Shutdown(&self) -> Result<()> {
        // Twice is fine.
        if let Some(open) = lock(&self.open).take() {
            unsafe { open.events.Shutdown() }?;
            let stream = open.stream.cast_object_ref::<Stream>()?;
            let streaming = lock(&stream.open).take();
            if let Some(streaming) = streaming {
                unsafe { streaming.events.Shutdown() }?;
            }
        }
        Ok(())
    }
}

impl IMFMediaSourceEx_Impl for Source_Impl {
    fn GetSourceAttributes(&self) -> Result<IMFAttributes> {
        self.with(|open| Ok(open.attributes.clone()))
    }

    fn GetStreamAttributes(&self, stream: u32) -> Result<IMFAttributes> {
        if stream != STREAM {
            return Err(MF_E_NOT_FOUND.into());
        }
        let about = attributes()?;
        describe(&about)?;
        self.with(|_| Ok(about))
    }

    fn SetD3DManager(&self, _: Ref<IUnknown>) -> Result<()> {
        // Pictures come through main memory.
        Err(E_NOTIMPL.into())
    }
}

impl IMFGetService_Impl for Source_Impl {
    fn GetService(&self, _: *const GUID, _: *const GUID, object: *mut *mut c_void) -> Result<()> {
        if !object.is_null() {
            // SAFETY: COM passes a place for a pointer.
            unsafe { object.write(std::ptr::null_mut()) };
        }
        Err(MF_E_UNSUPPORTED_SERVICE.into())
    }
}

/// As a driver without any controls answers.
impl IKsControl_Impl for Source_Impl {
    fn KsProperty(
        &self,
        _: *const KSIDENTIFIER,
        _: u32,
        _: *mut c_void,
        _: u32,
        _: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND.into())
    }

    fn KsMethod(
        &self,
        _: *const KSIDENTIFIER,
        _: u32,
        _: *mut c_void,
        _: u32,
        _: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND.into())
    }

    fn KsEvent(
        &self,
        _: *const KSIDENTIFIER,
        _: u32,
        _: *mut c_void,
        _: u32,
        _: *mut u32,
    ) -> Result<()> {
        Err(ERROR_SET_NOT_FOUND.into())
    }
}

impl IMFSampleAllocatorControl_Impl for Source_Impl {
    fn SetDefaultAllocator(&self, stream: u32, allocator: Ref<IUnknown>) -> Result<()> {
        if stream != STREAM {
            return Err(MF_E_NOT_FOUND.into());
        }
        let allocator = allocator.ok()?.cast()?;
        self.with(|open| {
            let stream = open.stream.cast_object_ref::<Stream>()?;
            stream.with(|stream| {
                if stream.state == MF_STREAM_STATE_RUNNING {
                    return Err(MF_E_INVALIDREQUEST.into());
                }
                stream.allocator = Some(allocator);
                Ok(())
            })
        })
    }

    fn GetAllocatorUsage(
        &self,
        stream: u32,
        input: *mut u32,
        usage: *mut MFSampleAllocatorUsage,
    ) -> Result<()> {
        if stream != STREAM {
            return Err(MF_E_NOT_FOUND.into());
        }
        if input.is_null() || usage.is_null() {
            return Err(E_POINTER.into());
        }
        // SAFETY: COM passes places for both.
        unsafe {
            input.write(STREAM);
            usage.write(MFSampleAllocatorUsage_UsesProvidedAllocator);
        }
        Ok(())
    }
}

/// `None` once it is shut down.
struct Streaming {
    source: Option<IMFMediaSource>,
    events: IMFMediaEventQueue,
    descriptor: IMFStreamDescriptor,
    /// From Windows. Its samples reach other programs without another copy.
    allocator: Option<IMFVideoSampleAllocator>,
    state: MF_STREAM_STATE,
    size: (u32, u32),
    shared: Option<Shared>,
    next: Vec<u8>,
    /// Shown until there is a newer one.
    last: Vec<u8>,
}

unsafe impl Send for Streaming {}

fn black(size: (u32, u32)) -> Vec<u8> {
    let mut picture = vec![16; nv12(size)];
    let chroma = size.0 as usize * size.1 as usize;
    picture[chroma..].fill(128);
    picture
}

impl Streaming {
    fn run(&mut self, kind: &IMFMediaType, told: bool) -> Result<()> {
        if self.state != MF_STREAM_STATE_RUNNING
            && let Some(allocator) = &self.allocator
        {
            unsafe { allocator.InitializeSampleAllocator(10, kind) }?;
        }
        if told {
            tell(&self.events, MEStreamStarted, Some(now()))?;
        }
        self.state = MF_STREAM_STATE_RUNNING;
        Ok(())
    }

    fn stop(&mut self, told: bool) -> Result<()> {
        self.state = MF_STREAM_STATE_STOPPED;
        if told {
            tell(&self.events, MEStreamStopped, Some(now()))?;
        }
        Ok(())
    }

    fn give(&mut self, token: Option<&IUnknown>) -> Result<()> {
        if self.state != MF_STREAM_STATE_RUNNING {
            return Err(MF_E_INVALIDREQUEST.into());
        }
        if let Some(shared) = &self.shared
            && shared.read(&mut self.next)
        {
            std::mem::swap(&mut self.next, &mut self.last);
        }
        unsafe {
            let sample = match &self.allocator {
                Some(allocator) => allocator.AllocateSample()?,
                None => {
                    let sample = MFCreateSample()?;
                    sample.AddBuffer(&MFCreateMemoryBuffer(self.last.len() as u32)?)?;
                    sample
                }
            };
            self.draw(&sample.GetBufferByIndex(0)?)?;
            sample.SetSampleTime(MFGetSystemTime())?;
            sample.SetSampleDuration(FRAME)?;
            if let Some(token) = token {
                sample.SetUnknown(&MFSampleExtension_Token, token)?;
            }
            tell_about(&self.events, MEMediaSample, &sample.cast()?)
        }
    }

    fn draw(&self, buffer: &IMFMediaBuffer) -> Result<()> {
        let (width, height) = (self.size.0 as usize, self.size.1 as usize);
        unsafe {
            let Ok(rows) = buffer.cast::<IMF2DBuffer2>() else {
                let (mut data, mut room) = (std::ptr::null_mut(), 0);
                buffer.Lock(&mut data, Some(&mut room), None)?;
                let fits = room as usize >= self.last.len();
                if fits {
                    std::ptr::copy_nonoverlapping(self.last.as_ptr(), data, self.last.len());
                }
                buffer.Unlock()?;
                return match fits {
                    true => buffer.SetCurrentLength(self.last.len() as u32),
                    false => Err(MF_E_BUFFERTOOSMALL.into()),
                };
            };
            let (mut first, mut pitch) = (std::ptr::null_mut(), 0);
            let (mut start, mut room) = (std::ptr::null_mut(), 0);
            let write = MF2DBuffer_LockFlags_Write;
            rows.Lock2DSize(write, &mut first, &mut pitch, &mut start, &mut room)?;
            let lines = height / 2 * 3;
            let fits =
                pitch >= width as i32 && room as usize >= pitch as usize * (lines - 1) + width;
            if fits {
                // The colours follow the last line of the brightness, with the same pitch.
                for (i, line) in self.last.chunks_exact(width).enumerate() {
                    let target = first.add(i * pitch as usize);
                    std::ptr::copy_nonoverlapping(line.as_ptr(), target, width);
                }
            }
            rows.Unlock2D()?;
            if !fits {
                return Err(MF_E_BUFFERTOOSMALL.into());
            }
        }
        Ok(())
    }
}

#[implement(IMFMediaStream2)]
struct Stream {
    open: Mutex<Option<Streaming>>,
    _alive: Alive,
}

impl Stream {
    fn with<T>(&self, work: impl FnOnce(&mut Streaming) -> Result<T>) -> Result<T> {
        match &mut *lock(&self.open) {
            Some(open) => work(open),
            None => Err(MF_E_SHUTDOWN.into()),
        }
    }
}

impl IMFMediaStream_Impl for Stream_Impl {
    fn GetMediaSource(&self) -> Result<IMFMediaSource> {
        self.with(|open| open.source.clone().ok_or_else(|| E_POINTER.into()))
    }

    fn GetStreamDescriptor(&self) -> Result<IMFStreamDescriptor> {
        self.with(|open| Ok(open.descriptor.clone()))
    }

    fn RequestSample(&self, token: Ref<IUnknown>) -> Result<()> {
        self.with(|open| open.give(token.as_ref()))
    }
}

impl IMFMediaStream2_Impl for Stream_Impl {
    fn SetStreamState(&self, state: MF_STREAM_STATE) -> Result<()> {
        self.with(|open| match state {
            _ if state == open.state => Ok(()),
            MF_STREAM_STATE_RUNNING => {
                let kind = unsafe { open.descriptor.GetMediaTypeHandler()?.GetCurrentMediaType() }?;
                open.run(&kind, false)
            }
            MF_STREAM_STATE_STOPPED => open.stop(false),
            MF_STREAM_STATE_PAUSED if open.state == MF_STREAM_STATE_RUNNING => {
                open.state = state;
                Ok(())
            }
            _ => Err(MF_E_INVALID_STATE_TRANSITION.into()),
        })
    }

    fn GetStreamState(&self) -> Result<MF_STREAM_STATE> {
        self.with(|open| Ok(open.state))
    }
}
