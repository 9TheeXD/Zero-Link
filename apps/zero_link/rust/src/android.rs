//! Android gives screen capture, cameras, sound, input and the shared Downloads to Java only.
//! `ScreenShare.kt`, `PhoneCamera.kt`, `Sound.kt`, `Control.kt`, `Notices.kt`, `Clips.kt`, `Hid.kt` and
//! `Downloads.kt` in the app do that work, and this file steers them.
use crate::camera::{sources, Source};
use crate::hid::{self, Port, Status, Trouble};
use crate::notices;
use crate::screen::{Capturing, Machine};
use anyhow::{bail, ensure, Context, Result};
use core_input::clipboard::Copied;
use core_input::{Finger, Input};
use core_media::sound::{Fill, Heard};
use core_media::stream::{Control, End, Ready, Sink};
use core_media::{Display, Frame, Output, Settings};
use core_net::Notice;
use jni::objects::{GlobalRef, JByteArray, JByteBuffer, JObject, JString, JValue, JValueOwned};
use jni::sys::{jboolean, jfloat, jint, jlong};
use jni::{JNIEnv, JavaVM};
use std::collections::BTreeMap;
use std::fs::File;
use std::os::fd::FromRawFd;
use std::sync::atomic::{AtomicI64, Ordering::Relaxed};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock, PoisonError};
use std::{io, iter};
use tokio::sync::oneshot;

/// A Kotlin object, and the way to it from any thread.
struct Java(JavaVM, GlobalRef);

static SHARE: OnceLock<Java> = OnceLock::new();
static CAMERA: OnceLock<Java> = OnceLock::new();
static CONTROL: OnceLock<Java> = OnceLock::new();
static DOWNLOADS: OnceLock<Java> = OnceLock::new();
static SOUND: OnceLock<Java> = OnceLock::new();
static NOTICES: OnceLock<Java> = OnceLock::new();
static HID: OnceLock<Java> = OnceLock::new();

fn register(env: &JNIEnv, object: &JObject, java: &OnceLock<Java>) {
    if let (Ok(vm), Ok(object)) = (env.get_java_vm(), env.new_global_ref(object)) {
        let _ = java.set(Java(vm, object));
    }
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_ScreenShare_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &SHARE);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_PhoneCamera_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &CAMERA);
}

/// In the notification, or by not allowing it.
#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_PhoneCamera_stopAll(_: JNIEnv, _: JObject) {
    // On a thread that waits for nothing of Java's main one, which called this.
    std::thread::spawn(crate::api::camera::stop_all);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Control_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &CONTROL);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Downloads_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &DOWNLOADS);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Sound_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &SOUND);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Hid_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &HID);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Notices_register(env: JNIEnv, this: JObject) {
    register(&env, &this, &NOTICES);
}

/// Swiped away, the app may live on for a service of its own, but not for its peers.
#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_ScreenShare_unlink(_: JNIEnv, _: JObject) {
    if let Ok(node) = crate::api::link::node() {
        for peer in node.peers() {
            node.disconnect(&peer.fingerprint);
        }
        node.stop_host();
    }
}

fn call(
    java: &OnceLock<Java>,
    name: &str,
    signature: &str,
    arguments: &[JValue],
) -> Result<JValueOwned<'static>> {
    let Java(vm, object) = java.get().context("the app is not running")?;
    let mut env = vm.attach_current_thread()?;
    let result = env.call_method(object, name, signature, arguments);
    if result.is_err() {
        env.exception_clear()?;
    }
    // Only numbers come back, so nothing in it belongs to this thread.
    Ok(match result? {
        JValueOwned::Bool(value) => JValueOwned::Bool(value),
        JValueOwned::Int(value) => JValueOwned::Int(value),
        JValueOwned::Long(value) => JValueOwned::Long(value),
        _ => JValueOwned::Void,
    })
}

struct Running {
    ready: Ready,
    output: Sink,
    sets: Vec<Vec<u8>>,
}

/// By their ids: the screen and a camera may run at once.
static RUNNING: Mutex<BTreeMap<i64, Running>> = Mutex::new(BTreeMap::new());

fn running() -> MutexGuard<'static, BTreeMap<i64, Running>> {
    RUNNING.lock().unwrap_or_else(PoisonError::into_inner)
}

/// What Kotlin tells about a capture that is over is ignored.
fn with<T: Default>(id: jlong, work: impl FnOnce(&mut Running) -> T) -> T {
    running().get_mut(&id).map(work).unwrap_or_default()
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_ScreenShare_ready(
    _: JNIEnv,
    _: JObject,
    id: jlong,
) -> jboolean {
    with(id, |running| (running.ready)()).into()
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_ScreenShare_encoded(
    env: JNIEnv,
    _: JObject,
    id: jlong,
    hevc: jboolean,
    buffer: JByteBuffer,
    offset: jint,
    size: jint,
    width: jint,
    height: jint,
    time: jlong,
) {
    let (Ok(start), Ok(capacity)) = (
        env.get_direct_buffer_address(&buffer),
        env.get_direct_buffer_capacity(&buffer),
    ) else {
        return;
    };
    // SAFETY: MediaCodec keeps the buffer until Kotlin gives it back, after this returns.
    let data = unsafe { std::slice::from_raw_parts(start, capacity) };
    let (offset, size) = (offset as usize, size as usize);
    let Some(data) = data.get(offset..).and_then(|data| data.get(..size)) else {
        return;
    };
    with(id, |running| {
        let hevc = hevc != 0;
        let Some((data, keyframe)) = core_media::unit(data, &mut running.sets, hevc) else {
            return;
        };
        (running.output)(Ok(Output::Frame(Frame {
            keyframe,
            hevc,
            time: time as u64,
            width: width as u16,
            height: height as u16,
            data: data.into(),
        })));
    });
}

/// `why` is one of the constants in `ScreenShare.kt`.
#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_ScreenShare_ended(
    mut env: JNIEnv,
    _: JObject,
    id: jlong,
    why: jint,
    detail: JString,
) {
    let end = match why {
        0 => End::Stopped,
        1 => End::NotInFront,
        _ => End::Failed(
            env.get_string(&detail)
                .map(String::from)
                .unwrap_or_default(),
        ),
    };
    with(id, |running| (running.output)(Err(anyhow::Error::msg(end))));
}

static IDS: AtomicI64 = AtomicI64::new(1);

/// Of `SHARE` or `CAMERA`.
struct Capture(&'static OnceLock<Java>, i64);

impl Capture {
    /// A lens is front, torch and turns.
    fn start(
        lens: Option<(bool, bool, u8)>,
        settings: Settings,
        ready: Ready,
        output: Sink,
    ) -> Result<Self> {
        let id = IDS.fetch_add(1, Relaxed);
        let new = Running {
            ready,
            output,
            sets: Vec::new(),
        };
        running().insert(id, new);
        let capture = Self(if lens.is_some() { &CAMERA } else { &SHARE }, id);
        let numbers = [settings.max_size, settings.fps, settings.bits_per_second];
        let [size, fps, bits] = numbers.map(|n| JValue::Int(n as i32));
        let id = JValue::Long(id);
        match lens {
            Some((front, torch, turns)) => {
                let [front, torch] = [front, torch].map(|is| JValue::Bool(is.into()));
                let all = [id, size, fps, bits, front, torch, JValue::Int(turns.into())];
                call(&CAMERA, "start", "(JIIIZZI)V", &all)?;
            }
            None => {
                call(
                    &SHARE,
                    "start",
                    "(JIIIZ)V",
                    &[id, size, fps, bits, JValue::Bool(settings.hevc.into())],
                )?;
            }
        }
        Ok(capture)
    }

    fn control(&self, control: Control) {
        // shortcut: when Java is out of memory this is lost, and the viewer asks again.
        let _ = match control {
            Control::Keyframe => call(self.0, "keyframe", "(J)V", &[JValue::Long(self.1)]),
            Control::Bitrate(bits) => call(
                self.0,
                "bitrate",
                "(JI)V",
                &[JValue::Long(self.1), JValue::Int(bits as i32)],
            ),
        };
    }
}

impl Drop for Capture {
    fn drop(&mut self) {
        running().remove(&self.1);
        let _ = call(self.0, "stop", "(J)V", &[JValue::Long(self.1)]);
    }
}

/// The newest listener or speaker. Kotlin's thread for one before it ends when it asks.
type Current<T> = Mutex<Option<(i64, T)>>;

static LISTENER: Current<Heard> = Mutex::new(None);
static MICROPHONE: Current<Heard> = Mutex::new(None);
static SPEAKER: Current<Fill> = Mutex::new(None);

fn replace<T>(current: &Current<T>, new: T) -> i64 {
    let id = IDS.fetch_add(1, Relaxed);
    *current.lock().unwrap_or_else(PoisonError::into_inner) = Some((id, new));
    id
}

fn remove<T>(current: &Current<T>, id: i64) {
    let mut current = current.lock().unwrap_or_else(PoisonError::into_inner);
    current.take_if(|(current, _)| *current == id);
}

/// False when `id` is over.
fn with_current<T>(current: &Current<T>, id: i64, work: impl FnOnce(&mut T)) -> jboolean {
    let mut current = current.lock().unwrap_or_else(PoisonError::into_inner);
    let current = current.as_mut().filter(|(current, _)| *current == id);
    current.map(|(_, current)| work(current)).is_some().into()
}

/// The samples of a direct buffer, which must have the type `T`.
fn samples<'a, T>(env: &JNIEnv, buffer: JByteBuffer<'a>, bytes: usize) -> Option<&'a mut [T]> {
    let start = env.get_direct_buffer_address(&buffer).ok()?.cast::<T>();
    let capacity = env.get_direct_buffer_capacity(&buffer).ok()?;
    let size = bytes.min(capacity) / size_of::<T>();
    // SAFETY: Kotlin keeps the buffer and does not touch it until this returns.
    start
        .is_aligned()
        .then(|| unsafe { std::slice::from_raw_parts_mut(start, size) })
}

/// `bytes` is not above 0 when `AudioRecord` failed, which ends it.
#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Sound_heard(
    env: JNIEnv,
    _: JObject,
    id: jlong,
    buffer: JByteBuffer,
    bytes: jint,
) -> jboolean {
    let bytes = usize::try_from(bytes).ok().filter(|bytes| *bytes > 0);
    let samples = bytes.and_then(|bytes| samples::<i16>(&env, buffer, bytes));
    // Mono becomes the stereo that goes over the network.
    let tell = |heard: &mut Heard, channels: usize| match &samples {
        Some(samples) => {
            let each = samples.iter().map(|s| f32::from(*s) / 32768.0);
            let samples: Vec<_> = each.flat_map(|s| iter::repeat_n(s, 2 / channels)).collect();
            heard(Ok(&samples));
        }
        None => heard(Err(anyhow::anyhow!("no more sound"))),
    };
    with_current(&LISTENER, id, |heard| tell(heard, 2))
        | with_current(&MICROPHONE, id, |heard| tell(heard, 1))
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Sound_fill(
    env: JNIEnv,
    _: JObject,
    id: jlong,
    buffer: JByteBuffer,
) -> jboolean {
    with_current(&SPEAKER, id, |fill| {
        if let Some(samples) = samples::<f32>(&env, buffer, usize::MAX) {
            fill(samples);
        }
    })
}

/// Hears what plays here until dropped, once the owner allows it.
struct Listener(i64);

impl Listener {
    fn start(heard: Heard) -> Result<Self> {
        let listener = Self(replace(&LISTENER, heard));
        call(&SHARE, "listen", "(J)V", &[JValue::Long(listener.0)])?;
        Ok(listener)
    }
}

impl Drop for Listener {
    fn drop(&mut self) {
        remove(&LISTENER, self.0);
    }
}

/// The microphone until dropped, once the owner allows it.
struct Microphone(i64);

impl Microphone {
    fn start(heard: Heard) -> Result<Self> {
        let microphone = Self(replace(&MICROPHONE, heard));
        call(&CAMERA, "listen", "(J)V", &[JValue::Long(microphone.0)])?;
        Ok(microphone)
    }
}

impl Drop for Microphone {
    fn drop(&mut self) {
        remove(&MICROPHONE, self.0);
        let _ = call(&CAMERA, "unlisten", "(J)V", &[JValue::Long(self.0)]);
    }
}

/// Plays until dropped. After a failure it asks for no more.
pub struct Speaker(i64);

impl Speaker {
    pub fn start(fill: Fill) -> Result<Self> {
        let speaker = Self(replace(&SPEAKER, fill));
        call(&SOUND, "play", "(J)V", &[JValue::Long(speaker.0)])?;
        Ok(speaker)
    }
}

impl Drop for Speaker {
    fn drop(&mut self) {
        remove(&SPEAKER, self.0);
    }
}

fn displays() -> Result<Vec<Display>> {
    let size = call(&SHARE, "size", "()J", &[])?.j()?;
    let (width, height) = ((size >> 32) as u32, size as u32);
    ensure!(width > 0 && height > 0, "the screen has no size");
    Ok(vec![Display {
        id: "screen".into(),
        name: "Screen".into(),
        width,
        height,
        primary: true,
    }])
}

/// False when the owner has not let this app tap and type, by Shizuku or its accessibility service.
fn apply(input: &Input) -> Result<bool> {
    let part = |at: u16| JValue::Float(f32::from(at) / 65535.0);
    let result = match input {
        Input::Move { dx, dy } => call(
            &CONTROL,
            "moveBy",
            "(FF)Z",
            &[JValue::Float(*dx), JValue::Float(*dy)],
        ),
        Input::MoveTo { x, y, .. } => call(&CONTROL, "moveTo", "(FF)Z", &[part(*x), part(*y)]),
        Input::Scroll { dx, dy } => call(
            &CONTROL,
            "scroll",
            "(FF)Z",
            &[JValue::Float(*dx), JValue::Float(*dy)],
        ),
        Input::Button { button, down } => call(
            &CONTROL,
            "button",
            "(IZ)Z",
            &[JValue::Int(*button as i32), JValue::Bool((*down).into())],
        ),
        Input::Key { usage, down } => call(
            &CONTROL,
            "key",
            "(IZ)Z",
            &[JValue::Int((*usage).into()), JValue::Bool((*down).into())],
        ),
        Input::Text(text) => return type_text(text),
        Input::ReleaseAll => call(&CONTROL, "release", "()Z", &[]),
        Input::Touch { fingers, .. } => return touch(fingers),
        // Android lets no app be a pen or a controller, and no viewer offers them for one.
        Input::Pen { .. } | Input::Pad { .. } => return Ok(true),
    };
    Ok(result?.z()?)
}

/// The id and the place of each, one after the other.
fn touch(fingers: &[Finger]) -> Result<bool> {
    let numbers: Vec<jfloat> = fingers
        .iter()
        .flat_map(|f| {
            [
                f.id.into(),
                f32::from(f.x) / 65535.0,
                f32::from(f.y) / 65535.0,
            ]
        })
        .collect();
    let Java(vm, _) = CONTROL.get().context("the app is not running")?;
    let env = vm.attach_current_thread()?;
    let array = env.new_float_array(numbers.len() as i32)?;
    env.set_float_array_region(&array, 0, &numbers)?;
    Ok(call(&CONTROL, "touch", "([F)Z", &[JValue::Object(&array)])?.z()?)
}

fn type_text(text: &str) -> Result<bool> {
    Ok(call_with_text(&CONTROL, "text", "(Ljava/lang/String;)Z", text)?.z()?)
}

fn call_with_text(
    java: &OnceLock<Java>,
    name: &str,
    signature: &str,
    text: &str,
) -> Result<JValueOwned<'static>> {
    let Java(vm, _) = java.get().context("the app is not running")?;
    let env = vm.attach_current_thread()?;
    let text = env.new_string(text)?;
    call(java, name, signature, &[JValue::Object(&text)])
}

/// Empty where Java has none.
fn string(env: &mut JNIEnv, text: &JString) -> String {
    env.get_string(text).map(String::from).unwrap_or_default()
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Notices_posted(
    mut env: JNIEnv,
    _: JObject,
    key: JString,
    app: JString,
    title: JString,
    text: JString,
    time: jlong,
    icon: JByteArray,
    can_answer: jboolean,
    can_dismiss: jboolean,
    alert: jboolean,
) {
    let Ok(notices) = crate::api::notices::notices() else {
        return;
    };
    let notice = Notice {
        id: 0,
        app: string(&mut env, &app),
        title: string(&mut env, &title),
        text: string(&mut env, &text),
        time: time as u64,
        icon: env.convert_byte_array(&icon).unwrap_or_default(),
        can_answer: can_answer != 0,
        can_dismiss: can_dismiss != 0,
        alert: alert != 0,
    };
    notices.posted(string(&mut env, &key), notice);
}

#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Notices_removed(
    mut env: JNIEnv,
    _: JObject,
    key: JString,
) {
    if let Ok(notices) = crate::api::notices::notices() {
        notices.removed(&string(&mut env, &key));
    }
}

/// Copied on this device. Neither of them stands for all that is not sent.
#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Clips_tell(
    mut env: JNIEnv,
    _: JObject,
    text: JString,
    png: JByteArray,
) {
    let copy = if !text.is_null() {
        Some(Copied::Text(string(&mut env, &text)))
    } else if !png.is_null() {
        env.convert_byte_array(&png).ok().map(Copied::Picture)
    } else {
        None
    };
    if let Ok(share) = crate::api::share::share() {
        share.copied(copy);
    }
}

fn answer(key: &str, text: &str) -> Result<bool> {
    let Java(vm, _) = NOTICES.get().context("the app is not running")?;
    let env = vm.attach_current_thread()?;
    let (key, text) = (env.new_string(key)?, env.new_string(text)?);
    let arguments = [JValue::Object(&key), JValue::Object(&text)];
    let signature = "(Ljava/lang/String;Ljava/lang/String;)Z";
    Ok(call(&NOTICES, "answer", signature, &arguments)?.z()?)
}

pub fn notices() -> notices::Source {
    notices::Source {
        watch: Box::new(|on| drop(call(&NOTICES, "watch", "(Z)V", &[JValue::Bool(on.into())]))),
        dismiss: Box::new(|key| {
            let done = call_with_text(&NOTICES, "dismiss", "(Ljava/lang/String;)Z", key);
            done.and_then(|done| Ok(done.z()?)).unwrap_or(false)
        }),
        answer: Box::new(|key, text| answer(key, text).unwrap_or(false)),
    }
}

/// What `Hid.kt` tells about goes here.
static PORT: Mutex<Option<Arc<Port>>> = Mutex::new(None);

fn port() -> MutexGuard<'static, Option<Arc<Port>>> {
    PORT.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Android asks its owner itself before another device may pair.
pub async fn run_hid(port: Arc<Port>, stop: oneshot::Receiver<()>) {
    *self::port() = Some(port.clone());
    let start = || {
        let Java(vm, _) = HID.get().context("the app is not running")?;
        let env = vm.attach_current_thread()?;
        let map = env.byte_array_from_slice(&hid::report_map())?;
        call(&HID, "start", "([B)V", &[JValue::Object(&map)])
    };
    if let Err(error) = start() {
        port.tell(Status::Failed(Trouble::Other, format!("{error:#}")));
    }
    let _ = stop.await;
    port.disconnect();
    // A newer one may have begun.
    if self::port().take_if(|p| Arc::ptr_eq(p, &port)).is_some() {
        let _ = call(&HID, "stop", "()V", &[]);
    }
}

fn send_report(id: u8, data: &[u8]) -> Result<()> {
    let Java(vm, _) = HID.get().context("the app is not running")?;
    let env = vm.attach_current_thread()?;
    let data = env.byte_array_from_slice(data)?;
    let id = JValue::Int(id.into());
    call(&HID, "send", "(I[B)V", &[id, JValue::Object(&data)])?;
    Ok(())
}

/// `state` is one of the constants in `Hid.kt`.
#[no_mangle]
extern "system" fn Java_io_github_theexd_zerolink_Hid_tell(
    mut env: JNIEnv,
    _: JObject,
    state: jint,
    text: JString,
) {
    let Some(port) = port().clone() else { return };
    let text = env.get_string(&text).map(String::from).unwrap_or_default();
    let failed = |trouble| Status::Failed(trouble, text.clone());
    if state == 1 {
        let write = |id: u8, data: &[u8]| drop(send_report(id, data));
        return port.connect(text, Box::new(write));
    }
    port.disconnect();
    port.tell(match state {
        0 => Status::Waiting(text),
        2 => failed(Trouble::Off),
        3 => failed(Trouble::Refused),
        4 => failed(Trouble::Unsupported),
        _ => failed(Trouble::Other),
    });
}

/// A file in the shared Downloads, which others see only once it is finished. Dropping it before
/// removes it.
pub struct Download(Option<i64>);

impl Download {
    /// `None` before Android 10, which has no such place. Android numbers a name that is taken.
    pub fn create(name: &str) -> io::Result<Option<(File, Self)>> {
        let create = || {
            let row = call_with_text(&DOWNLOADS, "create", "(Ljava/lang/String;)J", name)?.j()?;
            if row < 0 {
                return Ok(None);
            }
            let download = Self(Some(row));
            let file = call(&DOWNLOADS, "open", "(J)I", &[JValue::Long(row)])?.i()?;
            // SAFETY: Kotlin gave it away.
            Ok(Some((unsafe { File::from_raw_fd(file) }, download)))
        };
        create().map_err(|e: anyhow::Error| io::Error::other(e))
    }

    pub fn finish(mut self) -> io::Result<()> {
        if let Some(row) = self.0 {
            let row = [JValue::Long(row)];
            call(&DOWNLOADS, "finish", "(J)V", &row).map_err(io::Error::other)?;
        }
        self.0 = None;
        Ok(())
    }
}

impl Drop for Download {
    fn drop(&mut self) {
        if let Some(row) = self.0 {
            let _ = call(&DOWNLOADS, "discard", "(J)V", &[JValue::Long(row)]);
        }
    }
}

struct Injector;

impl Drop for Injector {
    fn drop(&mut self) {
        let _ = apply(&Input::ReleaseAll);
        let _ = call(&CONTROL, "end", "()V", &[]);
    }
}

pub fn machine() -> Machine {
    Machine {
        displays: Box::new(displays),
        capture: Box::new(|_, settings, ready, sink| -> Result<Capturing> {
            let capture = Capture::start(None, settings, ready, sink)?;
            Ok(Box::new(move |control| capture.control(control)))
        }),
        injector: Box::new(|_| {
            let injector = Injector;
            let _ = call(&CONTROL, "begin", "()V", &[]);
            Ok(Box::new(move |_, input| {
                let _ = &injector;
                apply(&input).unwrap_or(false)
            }))
        }),
        sound: Box::new(|heard| Ok(Box::new(Listener::start(heard)?))),
        arranger: None,
        guard: None,
    }
}

/// Of a phone that is the camera of a computer.
pub fn camera() -> Machine {
    Machine {
        displays: Box::new(|| {
            let found = call(&CAMERA, "lenses", "()I", &[])?.i()?;
            Ok(sources(found & 1 != 0, found & 2 != 0, found & 4 != 0))
        }),
        capture: Box::new(|source, settings, ready, sink| -> Result<Capturing> {
            if !call(&CAMERA, "mayStart", "()Z", &[])?.z()? {
                bail!(End::NotInFront);
            }
            let Source::Lens(lens) = source.parse()? else {
                return Ok(Box::new(|_| {}));
            };
            let lens = Some((lens.front, lens.torch, lens.turns));
            let capture = Capture::start(lens, settings, ready, sink)?;
            Ok(Box::new(move |control| capture.control(control)))
        }),
        injector: Box::new(|_| bail!("a camera takes no input")),
        sound: Box::new(|heard| Ok(Box::new(Microphone::start(heard)?))),
        arranger: None,
        guard: None,
    }
}
