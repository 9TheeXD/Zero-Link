//! Seeing and controlling the screen of a linked device. Logic lives in `crate::screen`.
#[cfg(target_os = "android")]
use crate::android::Speaker;
use crate::frb_generated::StreamSink;
use crate::screen::{self, Feedback, Machine, Screen};
use anyhow::{Context, Result};
use core_input::Input;
use core_media::mode::Extra;
use core_media::stream::{End, Event};
#[cfg(not(target_os = "android"))]
use core_media::Speaker;
use core_net::Node;
use flutter_rust_bridge::frb;
use std::path::Path;
use std::sync::{Arc, OnceLock};
use tokio::runtime::Handle;

/// The screen and the camera.
static SCREEN: OnceLock<(Arc<Screen>, Arc<Screen>)> = OnceLock::new();
/// Dart calls the functions below outside of it.
pub(super) static RUNTIME: OnceLock<Handle> = OnceLock::new();

pub(super) fn start(node: &Node, data_dir: &Path) -> &'static Arc<Screen> {
    RUNTIME.get_or_init(Handle::current);
    let open = || Screen::new(node.clone(), Machine::this(data_dir), Machine::camera());
    &SCREEN.get_or_init(open).0
}

fn screen() -> Result<&'static Arc<Screen>> {
    let both = SCREEN.get().context("The link is not started")?;
    Ok(&both.0)
}

pub(super) fn camera() -> Result<&'static Arc<Screen>> {
    let both = SCREEN.get().context("The link is not started")?;
    Ok(&both.1)
}

pub struct ViewDisplay {
    pub id: String,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub primary: bool,
}

pub enum ViewCodec {
    /// HEVC where hardware here and there does it, which needs less data for the same picture.
    Automatic,
    H264,
    /// Also when this device has to decode it by its processor.
    Hevc,
}

pub struct ViewSettings {
    /// Longest side of the picture, in pixels.
    pub max_size: u32,
    pub fps: u32,
    /// Where the bitrate starts. It adapts to the link.
    pub bits_per_second: u32,
    pub codec: ViewCodec,
}

pub struct CursorImage {
    pub width: u16,
    pub height: u16,
    pub hotspot_x: u16,
    pub hotspot_y: u16,
    /// Straight alpha, `width * height * 4` bytes.
    pub rgba: Vec<u8>,
}

pub enum ViewEnd {
    /// The other device stopped it.
    Stopped,
    /// Its owner does not let this device see the screen, or not any more.
    NotAllowed,
    /// Another device is viewing it.
    Busy,
    /// It cannot share its screen yet.
    Unsupported,
    /// Its owner has to be asked first, which needs Zero Link on the screen there.
    NotInFront,
    /// Link again, then open a new view.
    LinkLost,
    Failed,
}

pub enum ViewEvent {
    /// First after opening, and after `list_displays`. Then `show_display` one.
    Displays { displays: Vec<ViewDisplay> },
    /// Size of the picture from now on.
    Resized { width: u32, height: u32 },
    /// In real pixels of the shared display, whatever the size of the picture.
    Cursor {
        x: i32,
        y: i32,
        visible: bool,
        /// None while it stays the same.
        image: Option<CursorImage>,
    },
    /// Once a second, averages of that second.
    Stats {
        fps: f32,
        bits_per_second: u32,
        /// From the first byte of a frame to its last. Half of the round trip comes on top.
        transfer_micros: u32,
        decode_micros: u32,
        /// Otherwise H.264.
        hevc: bool,
        /// The longest round trip of that second.
        worst_round_trip_micros: u32,
        /// 0 to 1. None while no sound comes.
        sound_lost: Option<f32>,
    },
    /// The other device's system keeps input from Zero Link there, for example while a window that
    /// runs as administrator is in front. At most once a second.
    InputBlocked,
    /// Its system shows a question for administrator rights or the lock screen, which takes input
    /// after `use_protected_screen` with this number. 0 when it is gone.
    Protected { number: u32 },
    /// How strong the motors of that controller run from now on, 0 to 255.
    Rumble { pad: u8, heavy: u8, light: u8 },
    /// The other device cannot have a controller until its owner installs the driver there.
    NoController,
    /// Always the last one. `detail` is for finding errors, in English.
    Ended { reason: ViewEnd, detail: String },
}

pub enum MouseButton {
    Left,
    Right,
    Middle,
    Back,
    Forward,
}

pub enum ViewInput {
    /// By this many pixels, like a touchpad.
    Move {
        dx: f32,
        dy: f32,
    },
    /// To a place on that display, 0 to 65535 across and down.
    MoveTo {
        display: String,
        x: u16,
        y: u16,
    },
    Button {
        button: MouseButton,
        down: bool,
    },
    /// In wheel notches, or parts of one. Positive is right and down.
    Scroll {
        dx: f32,
        dy: f32,
    },
    /// USB HID usage, keyboard page.
    Key {
        usage: u16,
        down: bool,
    },
    /// Finished text in any script.
    Text {
        text: String,
    },
    /// Lets go of everything held.
    ReleaseAll,
    /// Every finger on the display. One that is not in it any more was lifted. This and what follows
    /// only for devices whose `minor` is 3 or more; others never get it.
    Touch {
        display: String,
        fingers: Vec<ViewFinger>,
    },
    /// None once it is away from the display.
    Pen {
        display: String,
        pen: Option<ViewPen>,
    },
    /// All of a controller, every time. None once it is unplugged. Its id is below 4.
    Pad {
        id: u8,
        pad: Option<ViewPad>,
    },
}

pub struct ViewFinger {
    /// Its own until it is lifted, below 10.
    pub id: u8,
    pub x: u16,
    pub y: u16,
}

pub struct ViewPen {
    pub x: u16,
    pub y: u16,
    /// 0 while it hovers, up to 1024.
    pub pressure: u16,
    /// Degrees from upright, to the right and towards the user.
    pub tilt_x: i8,
    pub tilt_y: i8,
    pub eraser: bool,
    /// The one on its side.
    pub button: bool,
}

pub struct ViewPad {
    /// The bits of XInput.
    pub buttons: u16,
    pub left_trigger: u8,
    pub right_trigger: u8,
    /// Right and up are positive.
    pub left_x: i16,
    pub left_y: i16,
    pub right_x: i16,
    pub right_y: i16,
}

/// Opens a view of a linked device's screen on a texture, in place of any other view of that
/// device. The texture's id names the view below.
#[frb(sync)]
pub fn open_view(texture_id: i64, fingerprint: String, sink: StreamSink<ViewEvent>) -> Result<()> {
    let on_event = move |event| sink.add(event_for_dart(event)).is_ok();
    let view = screen()?.view(
        texture_id,
        fingerprint,
        move |events| {
            let mut decoder = core_media::Decoder::new(texture_id, events)?;
            Ok(move |frame| decoder.push(frame))
        },
        Speaker::start,
        on_event,
    );
    RUNTIME.get().context("no runtime")?.spawn(view);
    Ok(())
}

#[frb(sync)]
pub fn close_view(texture_id: i64) -> Result<()> {
    screen()?.close(texture_id);
    Ok(())
}

/// The fingerprints of the devices that see this screen, now and at every change.
pub async fn watch_viewers(sink: StreamSink<Vec<String>>) -> Result<()> {
    watch(screen()?, sink).await
}

pub(super) async fn watch(screen: &Screen, sink: StreamSink<Vec<String>>) -> Result<()> {
    let mut viewers = screen.viewers.subscribe();
    loop {
        let now = viewers.borrow_and_update().clone();
        // Either fails only at the end of the app.
        if sink.add(now).is_err() || viewers.changed().await.is_err() {
            return Ok(());
        }
    }
}

/// Ends the view that this device has of this screen. It may open another one while it is allowed to.
#[frb(sync)]
pub fn stop_viewer(fingerprint: String) -> Result<()> {
    screen()?.stop_viewer(&fingerprint);
    Ok(())
}

/// The answer is `ViewEvent::Displays`.
#[frb(sync)]
pub fn list_displays(texture_id: i64) -> Result<()> {
    screen()?.list_displays(texture_id);
    Ok(())
}

/// Starts the picture, or changes its display or settings.
#[frb(sync)]
pub fn show_display(texture_id: i64, display: String, settings: ViewSettings) -> Result<()> {
    let settings = core_media::Settings {
        max_size: settings.max_size,
        fps: settings.fps,
        bits_per_second: settings.bits_per_second,
        hevc: match settings.codec {
            ViewCodec::Automatic => core_media::shows_hevc(true),
            ViewCodec::H264 => false,
            ViewCodec::Hevc => core_media::shows_hevc(false),
        },
    };
    screen()?.show(texture_id, display, settings);
    Ok(())
}

/// Plays the sound of the other device in so many bits per second, or not at all. Off at first; turn
/// it on once there is a picture.
#[frb(sync)]
pub fn set_sound(texture_id: i64, wanted: Option<u32>) -> Result<()> {
    screen()?.set_sound(texture_id, wanted);
    Ok(())
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct DisplaySize {
    pub width: u32,
    pub height: u32,
    pub hz: u32,
}

/// Displays more than are plugged in, which a driver makes.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum ExtraDisplay {
    Unsupported,
    /// Its owner has to install the driver there first.
    NotInstalled,
    Absent,
    Present,
}

pub struct OwnExtra {
    /// What the system calls it.
    pub name: String,
    /// What its owner and viewers read.
    pub label: String,
    pub width: u32,
    pub height: u32,
}

pub struct OwnExtras {
    pub extra: ExtraDisplay,
    /// Those that are on.
    pub displays: Vec<OwnExtra>,
    /// How many more there are to turn on. On Windows each start turns them on, wanted or not.
    pub spare: u32,
    /// Whether the driver there knows only the shapes of monitors, and installing it again helps.
    pub lacks_sizes: bool,
}

pub struct DisplayState {
    /// The one asked about.
    pub display: String,
    /// What it can show, the largest first. Empty when its size cannot be changed.
    pub sizes: Vec<DisplaySize>,
    pub current: Option<DisplaySize>,
    /// The extra ones that are on, which stay as they are made. Empty from devices before 0.2.1.
    pub extras: Vec<String>,
    /// Why it was not done, in English. Empty when it was.
    pub error: String,
}

/// Changes a display of the viewed device, or only tells about it. An extra one stays so, any other one
/// until the view ends. Takes the nearest size that the display has. Fails when the device does not
/// allow control or is too old for this.
pub async fn arrange_display(
    texture_id: i64,
    display: String,
    size: Option<DisplaySize>,
) -> Result<DisplayState> {
    let mode = size.map(|s| core_net::DisplayMode {
        width: s.width,
        height: s.height,
        hz: s.hz,
    });
    let ask = core_net::DisplayAsk { display, mode };
    let answer = screen()?.ask(texture_id, ask).await?;
    let size = |m: core_net::DisplayMode| DisplaySize {
        width: m.width,
        height: m.height,
        hz: m.hz,
    };
    Ok(DisplayState {
        extras: answer.extras,
        display: answer.display,
        sizes: answer.modes.into_iter().map(size).collect(),
        current: answer.current.map(size),
        error: answer.error,
    })
}

/// The extra displays of this device, which stay until its owner takes them away. First adds one, or
/// removes the one with this name.
pub async fn own_extra_displays(add: bool, remove: Option<String>) -> Result<OwnExtras> {
    let screen = screen()?.clone();
    let changing = move || {
        let (extra, displays) = screen.own_extras(add, remove.as_deref())?;
        #[cfg(windows)]
        let (labels, lacks_sizes) = (
            core_media::windows::desktop::labels(),
            core_media::windows::driver::lacks_sizes(),
        );
        #[cfg(not(windows))]
        let (labels, lacks_sizes) = (Vec::<(String, String)>::new(), false);
        anyhow::Ok((extra, displays, labels, lacks_sizes))
    };
    let (extra, displays, labels, lacks_sizes) = tokio::task::spawn_blocking(changing).await??;
    Ok(OwnExtras {
        extra: match &extra {
            Extra::Unsupported => ExtraDisplay::Unsupported,
            Extra::NotInstalled => ExtraDisplay::NotInstalled,
            Extra::Installed { on, .. } if on.is_empty() => ExtraDisplay::Absent,
            Extra::Installed { .. } => ExtraDisplay::Present,
        },
        displays: displays
            .into_iter()
            .map(|display| OwnExtra {
                label: labels
                    .iter()
                    .find(|(name, _)| *name == display.name)
                    .map_or(&display.name, |(_, label)| label)
                    .clone(),
                name: display.name,
                width: display.mode.width,
                height: display.mode.height,
            })
            .collect(),
        spare: extra.off().len() as u32,
        lacks_sizes,
    })
}

/// Whether controllers of other devices can appear on this computer. Only Windows needs a driver.
pub async fn has_controller_driver() -> bool {
    #[cfg(windows)]
    return tokio::task::spawn_blocking(core_input::controller_driver)
        .await
        .unwrap_or(false);
    #[cfg(not(windows))]
    true
}

/// Ignored while the other device does not allow control.
#[frb(sync)]
pub fn send_input(texture_id: i64, input: ViewInput) -> Result<()> {
    screen()?.input(texture_id, input.into());
    Ok(())
}

/// Only after the person here said so: whatever is on that screen, a click there may give a program
/// administrator rights.
#[frb(sync)]
pub fn use_protected_screen(texture_id: i64, number: u32) -> Result<()> {
    screen()?.use_protected(texture_id, number);
    Ok(())
}

pub(super) fn event_for_dart(event: screen::Update) -> ViewEvent {
    let event = match event {
        screen::Update::Stream(event) => event,
        screen::Update::Stats(stats, way) => {
            return ViewEvent::Stats {
                fps: stats.fps,
                bits_per_second: stats.bits_per_second,
                transfer_micros: stats.transfer.as_micros() as u32,
                decode_micros: stats.decode.as_micros() as u32,
                hevc: stats.hevc,
                worst_round_trip_micros: way.worst_round_trip.as_micros() as u32,
                sound_lost: way.sound_lost,
            };
        }
        screen::Update::InputBlocked => return ViewEvent::InputBlocked,
        screen::Update::Protected(number) => return ViewEvent::Protected { number },
        screen::Update::Feedback(Feedback::NoController) => return ViewEvent::NoController,
        screen::Update::Feedback(Feedback::Rumble { pad, heavy, light }) => {
            return ViewEvent::Rumble { pad, heavy, light };
        }
    };
    match event {
        Event::Displays(displays) => ViewEvent::Displays {
            displays: displays.into_iter().map(ViewDisplay::from).collect(),
        },
        Event::Resized { width, height } => ViewEvent::Resized {
            width: width.into(),
            height: height.into(),
        },
        Event::Cursor(cursor) => ViewEvent::Cursor {
            x: cursor.x,
            y: cursor.y,
            visible: cursor.visible,
            image: cursor.shape.map(CursorImage::from),
        },
        Event::Ended(end) => {
            let (reason, detail) = match end {
                End::Stopped => (ViewEnd::Stopped, String::new()),
                End::NotAllowed => (ViewEnd::NotAllowed, String::new()),
                End::Busy => (ViewEnd::Busy, String::new()),
                End::Unsupported => (ViewEnd::Unsupported, String::new()),
                End::NotInFront => (ViewEnd::NotInFront, String::new()),
                End::LinkLost => (ViewEnd::LinkLost, String::new()),
                End::Failed(detail) => (ViewEnd::Failed, detail),
            };
            ViewEvent::Ended { reason, detail }
        }
    }
}

impl From<core_media::Display> for ViewDisplay {
    fn from(display: core_media::Display) -> Self {
        Self {
            id: display.id,
            name: display.name,
            width: display.width,
            height: display.height,
            primary: display.primary,
        }
    }
}

impl From<core_media::CursorShape> for CursorImage {
    fn from(shape: core_media::CursorShape) -> Self {
        Self {
            width: shape.width,
            height: shape.height,
            hotspot_x: shape.hotspot_x,
            hotspot_y: shape.hotspot_y,
            rgba: shape.rgba.into(),
        }
    }
}

impl From<ViewInput> for Input {
    fn from(input: ViewInput) -> Self {
        match input {
            ViewInput::Move { dx, dy } => Self::Move { dx, dy },
            ViewInput::MoveTo { display, x, y } => Self::MoveTo { display, x, y },
            ViewInput::Button { button, down } => Self::Button {
                button: button.into(),
                down,
            },
            ViewInput::Scroll { dx, dy } => Self::Scroll { dx, dy },
            ViewInput::Key { usage, down } => Self::Key { usage, down },
            ViewInput::Text { text } => Self::Text(text),
            ViewInput::ReleaseAll => Self::ReleaseAll,
            ViewInput::Touch { display, fingers } => Self::Touch {
                display,
                fingers: fingers
                    .into_iter()
                    .map(|ViewFinger { id, x, y }| core_input::Finger { id, x, y })
                    .collect(),
            },
            ViewInput::Pen { display, pen } => Self::Pen {
                display,
                pen: pen.map(|pen| core_input::Pen {
                    x: pen.x,
                    y: pen.y,
                    pressure: pen.pressure,
                    tilt_x: pen.tilt_x,
                    tilt_y: pen.tilt_y,
                    eraser: pen.eraser,
                    button: pen.button,
                }),
            },
            ViewInput::Pad { id, pad } => Self::Pad {
                id,
                pad: pad.map(|pad| core_input::Pad {
                    buttons: pad.buttons,
                    left_trigger: pad.left_trigger,
                    right_trigger: pad.right_trigger,
                    left: (pad.left_x, pad.left_y),
                    right: (pad.right_x, pad.right_y),
                }),
            },
        }
    }
}

impl From<MouseButton> for core_input::Button {
    fn from(button: MouseButton) -> Self {
        match button {
            MouseButton::Left => Self::Left,
            MouseButton::Right => Self::Right,
            MouseButton::Middle => Self::Middle,
            MouseButton::Back => Self::Back,
            MouseButton::Forward => Self::Forward,
        }
    }
}
