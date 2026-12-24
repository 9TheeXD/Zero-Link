//! A phone as the camera and the microphone of a linked computer. Logic lives in `crate::camera`.
use crate::api::screen::ViewEvent;
#[cfg(any(windows, target_os = "linux"))]
use crate::api::screen::{event_for_dart, RUNTIME};
use crate::camera;
use crate::frb_generated::StreamSink;
use crate::screen::Screen;
#[cfg(any(windows, target_os = "linux"))]
use anyhow::Context;
use anyhow::Result;
use flutter_rust_bridge::frb;
use std::sync::Arc;

fn camera() -> Result<&'static Arc<Screen>> {
    super::screen::camera()
}

pub enum CameraEvent {
    /// As of a screen. The ids of its displays are what the phone has: `front`, `back`, `back torch`
    /// and `microphone`.
    View {
        event: ViewEvent,
    },
    /// Whether programs of this computer get the picture. Empty when they do, else why not.
    Camera {
        error: String,
    },
    Microphone {
        error: String,
    },
}

pub struct CameraLens {
    pub front: bool,
    pub torch: bool,
    /// Quarter turns clockwise, on top of how the phone is held.
    pub turns: u8,
}

/// What this computer has for programs that want a camera.
pub struct CameraOutlets {
    pub camera: bool,
    /// Linux: for programs that do not ask PipeWire.
    pub loopback: bool,
    pub microphone: bool,
}

pub async fn camera_outlets() -> CameraOutlets {
    #[cfg(any(windows, target_os = "linux"))]
    {
        use core_media::webcam::{has_camera, has_loopback, has_microphone};
        // Looks at every plugin or device.
        let look = || CameraOutlets {
            camera: has_camera(),
            loopback: has_loopback(),
            microphone: has_microphone(),
        };
        if let Ok(outlets) = tokio::task::spawn_blocking(look).await {
            return outlets;
        }
    }
    CameraOutlets {
        camera: false,
        loopback: false,
        microphone: false,
    }
}

/// Uses the camera of a linked phone, whose picture also goes to a texture. The texture's id names it
/// below. Wait for `ViewEvent::Displays`, then `show_camera`.
#[frb(sync)]
pub fn open_camera(
    texture_id: i64,
    fingerprint: String,
    sink: StreamSink<CameraEvent>,
) -> Result<()> {
    #[cfg(any(windows, target_os = "linux"))]
    {
        let sink = Arc::new(sink);
        let told = sink.clone();
        let outlet = camera::add_outlet(texture_id, move |news| {
            let error = |done: Result<()>| match done {
                Ok(()) => String::new(),
                Err(error) => format!("{error:#}"),
            };
            let _ = told.add(match news {
                camera::Told::Camera(done) => CameraEvent::Camera { error: error(done) },
                camera::Told::Microphone(done) => CameraEvent::Microphone { error: error(done) },
            });
        });
        let (shown, played) = (outlet.clone(), outlet);
        let view = camera()?.view(
            texture_id,
            fingerprint,
            move |events| {
                let tap = move |surface: &_| camera::lock(&shown).show(surface);
                let decoder = core_media::Decoder::tapped(texture_id, events, Box::new(tap));
                let mut decoder = decoder?;
                Ok(move |frame| decoder.push(frame))
            },
            move |fill| camera::lock(&played).play(fill),
            move |event| {
                let event = event_for_dart(event);
                sink.add(CameraEvent::View { event }).is_ok()
            },
        );
        RUNTIME.get().context("no runtime")?.spawn(view);
        Ok(())
    }
    #[cfg(not(any(windows, target_os = "linux")))]
    {
        let _ = (texture_id, fingerprint, sink);
        anyhow::bail!("only a computer uses the camera of a phone")
    }
}

/// Starts or changes what the phone sends. No lens is only its microphone. `large` is 1080p, else it
/// is 720p.
pub async fn show_camera(
    texture_id: i64,
    lens: Option<CameraLens>,
    large: bool,
    sound: bool,
) -> Result<()> {
    #[cfg(any(windows, target_os = "linux"))]
    {
        use crate::camera::{Lens, Source};
        let size = if large { (1920, 1080) } else { (1280, 720) };
        let source = lens.map_or(Source::Microphone, |lens| {
            Source::Lens(Lens {
                front: lens.front,
                torch: lens.torch,
                turns: lens.turns,
            })
        });
        let outlet = camera::outlet(texture_id).context("no such camera")?;
        let canvas = (source != Source::Microphone).then_some(size);
        tokio::task::spawn_blocking(move || camera::lock(&outlet).set(canvas, sound)).await?;
        let settings = core_media::Settings {
            max_size: size.0,
            fps: 30,
            // Neither phone encodes its camera in anything else.
            hevc: false,
            bits_per_second: if large { 8_000_000 } else { 4_000_000 },
        };
        camera()?.show(texture_id, source.to_string(), settings);
        camera()?.set_sound(texture_id, sound.then_some(64_000));
        Ok(())
    }
    #[cfg(not(any(windows, target_os = "linux")))]
    {
        let _ = (texture_id, lens, large, sound);
        anyhow::bail!("only a computer uses the camera of a phone")
    }
}

pub async fn close_camera(texture_id: i64) -> Result<()> {
    camera()?.close(texture_id);
    #[cfg(any(windows, target_os = "linux"))]
    if let Some(outlet) = camera::remove_outlet(texture_id) {
        // What is already on its way must not start it again.
        tokio::task::spawn_blocking(move || camera::lock(&outlet).set(None, false)).await?;
    }
    Ok(())
}

/// The fingerprints of the computers that use the camera or microphone of this phone, now and at
/// every change.
pub async fn watch_camera_users(sink: StreamSink<Vec<String>>) -> Result<()> {
    super::screen::watch(camera()?, sink).await
}

/// Ends that at once.
#[frb(sync)]
pub fn stop_camera(fingerprint: String) -> Result<()> {
    camera()?.stop_viewer(&fingerprint);
    Ok(())
}

#[frb(ignore)]
pub fn stop_all() {
    if let Ok(camera) = camera() {
        let users = camera.viewers.borrow().clone();
        for user in users.iter() {
            camera.stop_viewer(user);
        }
    }
}

/// Asks the owner of a computer whether to use this phone as its camera.
pub async fn offer_camera(fingerprint: String) -> Result<()> {
    camera::offer(camera()?.node(), &fingerprint).await
}

/// The fingerprints of phones that offer themselves to this computer. Only one place listens.
pub async fn watch_camera_offers(sink: StreamSink<String>) {
    camera::on_offer(move |peer| sink.add(peer).is_ok());
}

/// iOS: whether this app is on the screen. When it goes, camera and microphone end.
#[frb(sync)]
pub fn set_camera_in_front(is: bool) -> Result<()> {
    #[cfg(any(target_os = "android", target_os = "ios"))]
    camera::set_in_front(is);
    if !is {
        stop_all();
    }
    Ok(())
}
