use super::api::*;
use super::gpu::{Convert, Gpu, Scaler, describe};
use super::mft::MediaFoundation;
use super::pipeline::{Choice, Layout, Pipeline};
use crate::{Decoded, Frame, Output, Settings};
use anyhow::{Context, Result};
use std::sync::{Arc, Mutex, mpsc};
use std::time::{Duration, Instant};
use windows::Win32::Foundation::HANDLE;
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Graphics::Dxgi::Common::*;

const SIZE: (u32, u32) = (640, 360);
const RED: [u8; 3] = [255, 0, 0];
const GREEN: [u8; 3] = [0, 255, 0];
const BLUE: [u8; 3] = [0, 0, 255];
const GREY: [u8; 3] = [128, 128, 128];
/// Top left, top right, bottom left, bottom right.
const CORNERS: [[u8; 3]; 4] = [RED, GREEN, BLUE, GREY];

const SDR: Layout = Layout {
    size: SIZE,
    format: DXGI_FORMAT_B8G8R8A8_UNORM,
    quarter_turns: 0,
    white: 1.0,
};
const SETTINGS: Settings = Settings {
    max_size: 4096,
    fps: 60,
    bits_per_second: 8_000_000,
};

fn corner(at: (u32, u32), size: (u32, u32)) -> usize {
    usize::from(at.0 >= size.0 / 2) + 2 * usize::from(at.1 >= size.1 / 2)
}

fn fill<const N: usize>(gpu: &Gpu, texture: &ID3D11Texture2D, pixel: impl Fn(u32, u32) -> [u8; N]) {
    let desc = describe(texture);
    let data: Vec<u8> = (0..desc.Height)
        .flat_map(|y| (0..desc.Width).map(move |x| (x, y)))
        .flat_map(|(x, y)| pixel(x, y))
        .collect();
    let pitch = desc.Width * N as u32;
    unsafe {
        gpu.context
            .UpdateSubresource(texture, 0, None, data.as_ptr().cast(), pitch, 0)
    };
}

fn fill_corners(gpu: &Gpu, texture: &ID3D11Texture2D) {
    fill(gpu, texture, |x, y| {
        let [r, g, b] = CORNERS[corner((x, y), SIZE)];
        [b, g, r, 255]
    });
}

/// The rows as they are in memory, and their pitch.
fn read(gpu: &Gpu, texture: &ID3D11Texture2D) -> Result<(Vec<u8>, usize)> {
    let mut desc = describe(texture);
    desc.Usage = D3D11_USAGE_STAGING;
    desc.BindFlags = 0;
    desc.MiscFlags = 0;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ.0 as u32;
    let mut copy = None;
    let mut map = D3D11_MAPPED_SUBRESOURCE::default();
    unsafe {
        gpu.device.CreateTexture2D(&desc, None, Some(&mut copy))?;
        let copy: ID3D11Texture2D = copy.context("no staging texture")?;
        gpu.context.CopyResource(&copy, texture);
        gpu.context
            .Map(&copy, 0, D3D11_MAP_READ, 0, Some(&mut map))?;
        let rows = if desc.Format == DXGI_FORMAT_NV12 {
            desc.Height / 2 * 3
        } else {
            desc.Height
        };
        let len = (map.RowPitch * rows) as usize;
        let data = std::slice::from_raw_parts(map.pData.cast::<u8>(), len).to_vec();
        gpu.context.Unmap(&copy, 0);
        Ok((data, map.RowPitch as usize))
    }
}

struct Sender {
    gpu: Gpu,
    choice: Choice,
    pipeline: Pipeline,
    time: u64,
    _media: MediaFoundation,
}

impl Sender {
    fn new(gpu: Gpu, layout: Layout, settings: Settings) -> Result<Self> {
        let media = MediaFoundation::start()?;
        let mut choice = Choice::default();
        let pipeline = Pipeline::new(&gpu, layout, settings, &mut choice)?;
        println!("{}, {:?}", pipeline.encoder.name, choice.notes.0);
        Ok(Self {
            gpu,
            choice,
            pipeline,
            time: 0,
            _media: media,
        })
    }

    fn corners() -> Result<Self> {
        let this = Self::new(Gpu::warp()?, SDR, SETTINGS)?;
        fill_corners(&this.gpu, &this.pipeline.image);
        Ok(this)
    }

    /// Exactly one frame has to come out.
    fn send(&mut self, keyframe: bool) -> Result<Frame> {
        self.time += 16_667;
        let mut frames = Vec::new();
        self.pipeline
            .encode(self.time, keyframe, &mut self.choice, &mut |f| {
                frames.push(f)
            })?;
        assert_eq!(frames.len(), 1, "{} buffers", self.pipeline.encoder.name);
        assert_eq!(frames[0].time, self.time);
        Ok(frames.remove(0))
    }
}

struct Viewer {
    decoder: Decoder,
    shown: Arc<Mutex<Option<(isize, u32, u32)>>>,
    events: mpsc::Receiver<Decoded>,
}

impl Viewer {
    fn new() -> Result<Self> {
        let shown = Arc::new(Mutex::new(None));
        let latest = shown.clone();
        let (sender, events) = mpsc::channel();
        let decoder = Decoder::new(
            Box::new(move |handle, width, height| {
                *latest.lock().unwrap() = Some((handle, width, height));
            }),
            Arc::new(move |event| {
                let _ = sender.send(event);
            }),
        )?;
        Ok(Self {
            decoder,
            shown,
            events,
        })
    }

    fn push(&mut self, frame: Frame) -> Result<Vec<Decoded>> {
        self.decoder.push(frame)?;
        Ok(self.events.try_iter().collect())
    }

    #[track_caller]
    fn show(&mut self, frame: Frame) {
        let events = self.push(frame).unwrap();
        assert!(matches!(events[..], [Decoded::Shown(_)]), "{events:?}");
    }

    /// Opens the shared texture on another device, as Flutter does.
    #[track_caller]
    fn check(&self, size: (u32, u32), corners: [[u8; 3]; 4]) {
        let (handle, width, height) = self.shown.lock().unwrap().expect("nothing shown");
        assert_eq!((width, height), size);
        let gpu = Gpu::default().unwrap();
        let mut texture: Option<ID3D11Texture2D> = None;
        unsafe {
            gpu.device
                .OpenSharedResource(HANDLE(handle as _), &mut texture)
        }
        .unwrap();
        let (data, pitch) = read(&gpu, &texture.unwrap()).unwrap();
        for (i, want) in corners.into_iter().enumerate() {
            let x = (size.0 / 4 + size.0 / 2 * (i as u32 % 2)) as usize;
            let y = (size.1 / 4 + size.1 / 2 * (i as u32 / 2)) as usize;
            let at = y * pitch + x * 4;
            let got = [data[at + 2], data[at + 1], data[at]];
            let near = got.iter().zip(want).all(|(&a, b)| a.abs_diff(b) <= 10);
            assert!(near, "corner {i} is {got:?}, not {want:?}");
        }
    }
}

#[test]
fn colours_are_bt709_limited() -> Result<()> {
    let gpu = Gpu::warp()?;
    let none = D3D11_RESOURCE_MISC_FLAG(0);
    let from = gpu.texture(SIZE, DXGI_FORMAT_B8G8R8A8_UNORM, none)?;
    fill_corners(&gpu, &from);
    let to = gpu.texture((320, 180), DXGI_FORMAT_NV12, none)?;
    let scaler = Scaler::new(&gpu, Convert::RgbToYuv, SIZE, (320, 180), 0)?;
    scaler.run(&scaler.input(&from)?, &scaler.output(&to)?)?;
    let (data, pitch) = read(&gpu, &to)?;
    for (i, want) in [
        [63, 102, 240],
        [173, 42, 26],
        [32, 240, 118],
        [126, 128, 128],
    ]
    .into_iter()
    .enumerate()
    {
        let (x, y) = (80 + 160 * (i % 2), 44 + 90 * (i / 2));
        let chroma = (180 + y / 2) * pitch + x;
        let got = [data[y * pitch + x], data[chroma], data[chroma + 1]];
        let near = got.iter().zip(want).all(|(&a, b)| a.abs_diff(b) <= 3);
        assert!(near, "corner {i} is {got:?}, not {want:?}");
    }
    Ok(())
}

#[test]
fn every_frame_goes_through_at_once() -> Result<()> {
    let mut sender = Sender::corners()?;
    let mut viewer = Viewer::new()?;
    for i in 0..20 {
        let frame = sender.send(false)?;
        assert_eq!(frame.keyframe, i == 0);
        viewer.show(frame);
    }
    viewer.check(SIZE, CORNERS);
    Ok(())
}

#[test]
fn the_encoder_of_this_pc_works() -> Result<()> {
    let mut sender = Sender::new(
        Gpu::default()?,
        Layout {
            size: (1920, 1080),
            ..SDR
        },
        SETTINGS,
    )?;
    fill(&sender.gpu, &sender.pipeline.image, |x, y| {
        let [r, g, b] = CORNERS[corner((x, y), (1920, 1080))];
        [b, g, r, 255]
    });
    let mut viewer = Viewer::new()?;
    for i in 0..30 {
        // Hardware may buffer, which is reported and not an error.
        sender.time += 16_667;
        let mut frames = Vec::new();
        sender
            .pipeline
            .encode(sender.time, i == 15, &mut sender.choice, &mut |f| {
                frames.push(f)
            })?;
        for frame in frames {
            viewer.push(frame)?;
        }
    }
    let encoder = &sender.pipeline.encoder;
    println!(
        "{} holds {}, {:?}",
        encoder.name, encoder.held, sender.choice.notes.0
    );
    viewer.check((1920, 1080), CORNERS);
    Ok(())
}

#[test]
fn a_keyframe_comes_when_asked_for() -> Result<()> {
    let mut sender = Sender::corners()?;
    for i in 0..30 {
        let wanted = i % 10 == 5;
        let frame = sender.send(wanted)?;
        assert_eq!(frame.keyframe, wanted || i == 0, "frame {i}");
        if frame.keyframe {
            // A viewer that joins here has all it needs.
            let mut viewer = Viewer::new()?;
            viewer.show(frame);
            viewer.check(SIZE, CORNERS);
        }
    }
    Ok(())
}

#[test]
fn the_bitrate_changes_without_a_keyframe() -> Result<()> {
    let mut sender = Sender::new(Gpu::warp()?, SDR, SETTINGS)?;
    let frames = |sender: &mut Sender, count: u32| -> Result<usize> {
        let mut bytes = 0;
        for _ in 0..count {
            let seed = sender.time as u32;
            // New noise in blocks of 8 for every frame, or there is nothing to spend bits on.
            fill(&sender.gpu, &sender.pipeline.image, |x, y| {
                (seed ^ (x / 8 * 71 + y / 8 * 1009))
                    .wrapping_mul(2_654_435_761)
                    .rotate_left(11)
                    .wrapping_mul(2_654_435_761)
                    .to_le_bytes()
            });
            bytes += sender.send(false)?.data.len();
        }
        Ok(bytes)
    };
    frames(&mut sender, 20)?;
    let before = frames(&mut sender, 30)?;
    sender.pipeline.set_bitrate(1_000_000)?;
    frames(&mut sender, 20)?;
    let after = frames(&mut sender, 30)?;
    println!("30 frames: {before} bytes at 8 Mbit/s, {after} at 1 Mbit/s");
    assert!(after * 2 < before, "{before} then {after}");
    Ok(())
}

#[test]
fn the_viewer_follows_a_new_resolution() -> Result<()> {
    let mut viewer = Viewer::new()?;
    let mut sender = Sender::corners()?;
    for _ in 0..3 {
        viewer.show(sender.send(false)?);
    }
    viewer.check(SIZE, CORNERS);
    let settings = Settings {
        max_size: 320,
        ..SETTINGS
    };
    let mut sender = Sender::new(sender.gpu, SDR, settings)?;
    fill_corners(&sender.gpu, &sender.pipeline.image);
    for i in 0..3 {
        let frame = sender.send(false)?;
        assert_eq!(
            (frame.width, frame.height, frame.keyframe),
            (320, 180, i == 0)
        );
        viewer.show(frame);
    }
    viewer.check((320, 180), CORNERS);
    Ok(())
}

#[test]
fn a_lost_or_broken_frame_asks_for_a_keyframe() -> Result<()> {
    let mut sender = Sender::corners()?;
    let mut viewer = Viewer::new()?;
    viewer.show(sender.send(false)?);
    viewer.show(sender.send(false)?);
    sender.send(false)?;
    assert_eq!(viewer.push(sender.send(false)?)?, [Decoded::NeedKeyframe]);
    assert_eq!(viewer.push(sender.send(false)?)?, [], "asks once");
    viewer.show(sender.send(true)?);

    let mut broken = sender.send(true)?;
    broken.data = broken.data.slice(..40.min(broken.data.len()));
    println!("cut keyframe: {:?}", viewer.push(broken)?);
    let mut noise = sender.send(false)?;
    noise.data = vec![0xA5; 500].into();
    println!("noise: {:?}", viewer.push(noise)?);
    viewer.show(sender.send(true)?);
    viewer.check(SIZE, CORNERS);
    Ok(())
}

#[test]
fn an_hdr_desktop_keeps_its_white() -> Result<()> {
    // Windows shows white at 200 nits here, and linear 0.2140 is grey 128 in sRGB.
    let white = 2.5;
    let layout = Layout {
        format: DXGI_FORMAT_R16G16B16A16_FLOAT,
        white,
        ..SDR
    };
    let mut sender = Sender::new(Gpu::warp()?, layout, SETTINGS)?;
    // 2.5, 0.535 (2.5 * 0.2140), 10.0 (a highlight) and 0 as half floats.
    let levels = [0x4100_u16, 0x3848, 0x4900, 0];
    fill(&sender.gpu, &sender.pipeline.image, |x, y| {
        let [low, high] = levels[corner((x, y), SIZE)].to_le_bytes();
        [low, high, low, high, low, high, 0, 0x3c]
    });
    let mut viewer = Viewer::new()?;
    for _ in 0..5 {
        viewer.show(sender.send(false)?);
    }
    viewer.check(SIZE, [[255; 3], GREY, [255; 3], [0; 3]]);
    Ok(())
}

#[test]
fn a_rotated_display_comes_out_upright() -> Result<()> {
    let layout = Layout {
        quarter_turns: 1,
        ..SDR
    };
    let mut sender = match Sender::new(Gpu::warp()?, layout, SETTINGS) {
        Err(e) if format!("{e:#}").contains("rotate") => {
            println!("skipped: {e:#}");
            return Ok(());
        }
        sender => sender?,
    };
    fill_corners(&sender.gpu, &sender.pipeline.image);
    let mut viewer = Viewer::new()?;
    for _ in 0..5 {
        viewer.show(sender.send(false)?);
    }
    viewer.check((360, 640), [BLUE, RED, GREY, GREEN]);
    Ok(())
}

#[test]
fn captures_the_primary_display() -> Result<()> {
    let displays = displays()?;
    println!("{displays:?}");
    let Some(display) = displays.iter().find(|d| d.primary) else {
        println!("skipped: no display");
        return Ok(());
    };
    let (sender, outputs) = mpsc::channel();
    let output = move |output: Result<Output>| {
        let _ = sender.send(output);
    };
    let capture = match Capture::start(&display.id, SETTINGS, || true, output) {
        Ok(capture) => capture,
        Err(e) => {
            println!("skipped: {e:#}");
            return Ok(());
        }
    };
    let keyframe = || -> Result<()> {
        let end = Instant::now() + Duration::from_secs(10);
        loop {
            let left = end.saturating_duration_since(Instant::now());
            if let Output::Frame(frame) = outputs.recv_timeout(left).context("no keyframe")??
                && frame.keyframe
            {
                println!(
                    "{}x{}, {} bytes",
                    frame.width,
                    frame.height,
                    frame.data.len()
                );
                return Ok(());
            }
        }
    };
    keyframe()?;
    // Also when nothing moves any more.
    std::thread::sleep(Duration::from_secs(1));
    capture.request_keyframe();
    keyframe()?;
    println!("{:?}", capture.stats());
    let start = Instant::now();
    drop(capture);
    assert!(start.elapsed() < Duration::from_secs(1), "stops promptly");
    Ok(())
}
