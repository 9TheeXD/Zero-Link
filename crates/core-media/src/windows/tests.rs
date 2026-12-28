use super::api::*;
use super::decode::{Codec, Session};
use super::encode::{Config, Encoder, Notes, candidates};
use super::gpu::{Convert, Gpu, Scaler, ToneMap, describe};
use super::mft::{self, MediaFoundation};
use super::nal::References;
use super::pipeline::{Choice, Layout, Pipeline};
use crate::texture::{Decoder, Picture, zl_video_add, zl_video_picture, zl_video_remove};
use crate::{Decoded, Frame, Output, Settings};
use anyhow::{Context, Result, ensure};
use std::ffi::c_void;
use std::sync::atomic::{AtomicI64, Ordering::Relaxed};
use std::sync::{Arc, mpsc};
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

/// The same in BT.709 limited range.
const YUV: [[u8; 3]; 4] = [
    [63, 102, 240],
    [173, 42, 26],
    [32, 240, 118],
    [126, 128, 128],
];

const SDR: Layout = Layout {
    size: SIZE,
    format: DXGI_FORMAT_B8G8R8A8_UNORM,
    quarter_turns: 0,
    white: 1.0,
    peak: 1.0,
};
const SETTINGS: Settings = Settings {
    max_size: 4096,
    fps: 60,
    bits_per_second: 8_000_000,
    hevc: false,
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
    /// Microsoft's software encoder, or one of the others by its number.
    fn new(layout: Layout, settings: Settings, encoder: Option<usize>) -> Result<Self> {
        let media = MediaFoundation::start()?;
        let gpu = Gpu::default()?;
        let software = candidates(&gpu, settings.hevc)?.len().saturating_sub(1);
        let mut choice = Choice {
            skip: encoder.unwrap_or(software),
            ..Default::default()
        };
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
        let this = Self::new(SDR, SETTINGS, None)?;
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

/// RGB from the shared texture, opened on another device as Flutter does.
pub fn shared_pixels(adapter: i64, picture: &Picture) -> Vec<[u8; 3]> {
    let gpu = Gpu::of_flutter(adapter, false).unwrap();
    let mut texture: Option<ID3D11Texture2D> = None;
    let handle = HANDLE(picture.data.cast_mut());
    unsafe { gpu.device.OpenSharedResource(handle, &mut texture) }.unwrap();
    let (data, pitch) = read(&gpu, &texture.unwrap()).unwrap();
    let rows = data.chunks(pitch).take(picture.height as usize);
    rows.flat_map(|row| row.chunks(4).take(picture.width as usize))
        .map(|p| [p[2], p[1], p[0]])
        .collect()
}

struct Viewer {
    texture: i64,
    decoder: Decoder,
    events: mpsc::Receiver<Decoded>,
}

extern "C" fn redraw(_: *mut c_void) {}

impl Drop for Viewer {
    fn drop(&mut self) {
        zl_video_remove(self.texture);
    }
}

impl Viewer {
    /// Of the default GPU.
    fn new() -> Result<Self> {
        static TEXTURES: AtomicI64 = AtomicI64::new(100);
        let texture = TEXTURES.fetch_add(1, Relaxed);
        zl_video_add(texture, 0, redraw, std::ptr::null_mut());
        let (sender, events) = mpsc::channel();
        let decoder = Decoder::new(
            texture,
            Arc::new(move |event| {
                let _ = sender.send(event);
            }),
        )?;
        Ok(Self {
            texture,
            decoder,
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

    #[track_caller]
    fn check(&self, size: (u32, u32), corners: [[u8; 3]; 4]) {
        let mut picture = Picture {
            data: std::ptr::null(),
            width: 0,
            height: 0,
        };
        let shown = unsafe { zl_video_picture(self.texture, &mut picture) };
        assert!(shown, "nothing shown");
        assert_eq!((picture.width, picture.height), size);
        let pixels = shared_pixels(0, &picture);
        for (i, want) in corners.into_iter().enumerate() {
            let x = (size.0 / 4 + size.0 / 2 * (i as u32 % 2)) as usize;
            let y = (size.1 / 4 + size.1 / 2 * (i as u32 / 2)) as usize;
            let got = pixels[y * size.0 as usize + x];
            let near = got.iter().zip(want).all(|(&a, b)| a.abs_diff(b) <= 10);
            assert!(near, "corner {i} is {got:?}, not {want:?}");
        }
    }
}

#[test]
#[ignore = "needs a GPU with video support"]
fn colours_are_bt709_limited() -> Result<()> {
    let gpu = Gpu::default()?;
    let none = D3D11_RESOURCE_MISC_FLAG(0);
    let from = gpu.texture(SIZE, DXGI_FORMAT_B8G8R8A8_UNORM, none)?;
    fill_corners(&gpu, &from);
    let to = gpu.texture((320, 180), DXGI_FORMAT_NV12, none)?;
    let scaler = Scaler::new(&gpu, Convert::RgbToYuv, SIZE, (320, 180), 0)?;
    scaler.run(&scaler.input(&from)?, &scaler.output(&to)?)?;
    let (data, pitch) = read(&gpu, &to)?;
    for (i, want) in YUV.into_iter().enumerate() {
        let (x, y) = (80 + 160 * (i % 2), 44 + 90 * (i / 2));
        let chroma = (180 + y / 2) * pitch + x;
        let got = [data[y * pitch + x], data[chroma], data[chroma + 1]];
        let near = got.iter().zip(want).all(|(&a, b)| a.abs_diff(b) <= 3);
        assert!(near, "corner {i} is {got:?}, not {want:?}");
    }
    Ok(())
}

#[test]
#[ignore = "needs a GPU with video support"]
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

/// New noise in blocks of 8 for every frame, or there is nothing to spend bits on.
fn noise(seed: u32, x: u32, y: u32) -> [u8; 4] {
    (seed ^ (x / 8 * 71 + y / 8 * 1009))
        .wrapping_mul(2_654_435_761)
        .rotate_left(11)
        .wrapping_mul(2_654_435_761)
        .to_le_bytes()
}

/// Tries every encoder and only then fails, since each run on a real PC is precious.
#[test]
#[ignore = "needs a GPU with video support"]
fn the_encoders_of_this_pc_work() -> Result<()> {
    let _media = MediaFoundation::start()?;
    let count = candidates(&Gpu::default()?, crate::shows_hevc(false))?.len();
    let failed: Vec<_> = (0..count)
        .filter_map(|i| Some(format!("{i}: {:#}", try_encoder(i).err()?)))
        .collect();
    ensure!(
        count > 0 && failed.is_empty(),
        "of {count} failed: {failed:?}"
    );
    Ok(())
}

fn try_encoder(number: usize) -> Result<()> {
    let size = (1920, 1080);
    let settings = Settings {
        hevc: crate::shows_hevc(false),
        ..SETTINGS
    };
    let mut sender = Sender::new(Layout { size, ..SDR }, settings, Some(number))?;
    fill(&sender.gpu, &sender.pipeline.image, |x, y| {
        let [r, g, b] = CORNERS[corner((x, y), size)];
        [b, g, r, 255]
    });
    let (mut keyframes, mut took) = (Vec::new(), Vec::new());
    // Hardware may buffer, which is printed and not a failure.
    let mut run = |sender: &mut Sender, keyframe| -> Result<Vec<Frame>> {
        sender.time += 16_667;
        let mut frames = Vec::new();
        let (convert, encode) =
            sender
                .pipeline
                .encode(sender.time, keyframe, &mut sender.choice, &mut |f| {
                    frames.push(f)
                })?;
        took.push(convert + encode);
        ensure!(
            sender.choice.skip == number,
            "gave up: {:?}",
            sender.choice.notes.0
        );
        Ok(frames)
    };
    let mut viewer = Viewer::new()?;
    for i in 0..60 {
        for frame in run(&mut sender, i == 30)? {
            if frame.keyframe {
                keyframes.push(i);
            }
            viewer.push(frame)?;
        }
    }
    viewer.check(size, CORNERS);

    let mut bytes = |sender: &mut Sender| -> Result<usize> {
        let mut sum = 0;
        for i in 0..50 {
            let seed = sender.time as u32;
            fill(&sender.gpu, &sender.pipeline.image, |x, y| {
                noise(seed, x, y)
            });
            let frames = run(sender, false)?;
            // The first ones still follow the old rate.
            if i >= 20 {
                sum += frames.iter().map(|f| f.data.len()).sum::<usize>();
            }
        }
        Ok(sum)
    };
    sender.pipeline.set_bitrate(30_000_000)?;
    let before = bytes(&mut sender)?;
    sender.pipeline.set_bitrate(6_000_000)?;
    let after = bytes(&mut sender)?;
    took.sort();
    println!(
        "{number}: {} holds {}, keyframes {keyframes:?}, median {:?}, max {:?}, \
         30 frames of noise {before} then {after} bytes, {:?}",
        sender.pipeline.encoder.name,
        sender.pipeline.encoder.held,
        took[took.len() / 2],
        took[took.len() - 1],
        sender.choice.notes.0,
    );
    ensure!(keyframes.len() == 2, "keyframes at {keyframes:?}");
    ensure!(
        after * 2 < before,
        "the bitrate did not change: {before}, {after}"
    );
    Ok(())
}

/// Microsoft's encoder and decoder without any GPU.
struct Software {
    encoder: Encoder,
    time: u64,
    _media: MediaFoundation,
}

impl Software {
    fn new() -> Result<Self> {
        let media = MediaFoundation::start()?;
        let config = Config {
            size: SIZE,
            hevc: false,
            fps: SETTINGS.fps,
            bits_per_second: SETTINGS.bits_per_second,
        };
        let mut notes = Notes::default();
        let (encoder, _) = Encoder::open(&Gpu::warp()?, config, 0, &mut notes)?;
        println!("{}, {:?}", encoder.name, notes.0);
        Ok(Self {
            encoder,
            time: 0,
            _media: media,
        })
    }

    /// Exactly one frame has to come out.
    fn send(&mut self, keyframe: bool, pixel: impl Fn(u32, u32) -> [u8; 3]) -> Result<Frame> {
        let (w, h) = SIZE;
        let luma = (0..w * h).map(|i| pixel(i % w, i / w)[0]);
        let chroma = (0..w * h / 4).flat_map(|i| {
            let [_, u, v] = pixel(i % (w / 2) * 2, i / (w / 2) * 2);
            [u, v]
        });
        let picture = mft::memory(&luma.chain(chroma).collect::<Vec<u8>>())?;
        self.time += 16_667;
        let mut frames = Vec::new();
        self.encoder
            .encode(&picture, self.time, keyframe, &mut |f| frames.push(f))?;
        assert_eq!(frames.len(), 1, "{} buffers", self.encoder.name);
        assert_eq!(frames[0].time, self.time);
        Ok(frames.remove(0))
    }
}

#[test]
fn software_sends_each_frame_at_once_and_keyframes_on_request() -> Result<()> {
    let mut sender = Software::new()?;
    let decoder = Codec::new(None, false)?;
    let mut references = References::default();
    for i in 0..30 {
        let wanted = i % 10 == 5;
        let frame = sender.send(wanted, |x, y| YUV[corner((x, y), SIZE)])?;
        assert_eq!(frame.keyframe, wanted || i == 0, "frame {i}");
        assert!(references.follows(&frame.data), "frame {i}");
        let picture = decoder
            .decode(&frame)?
            .with_context(|| format!("frame {i} is held"))?;
        let (width, height) = decoder.coded_size()?;
        let (w, h) = (width as usize, height as usize);
        let data = mft::with_bytes(&picture, <[u8]>::to_vec)?;
        for (c, want) in YUV.into_iter().enumerate() {
            let (x, y) = (160 + 320 * (c % 2), 90 + 180 * (c / 2));
            let chroma = (h + y / 2) * w + x;
            let got = [data[y * w + x], data[chroma], data[chroma + 1]];
            let near = got.iter().zip(want).all(|(&a, b)| a.abs_diff(b) <= 5);
            assert!(near, "frame {i}, corner {c} is {got:?}, not {want:?}");
        }
        // A viewer may join at any keyframe.
        if frame.keyframe {
            assert!(
                Codec::new(None, false)?.decode(&frame)?.is_some(),
                "frame {i} alone"
            );
        }
    }
    sender.send(false, |_, _| [16, 128, 128])?;
    let after_a_lost_one = sender.send(false, |_, _| [16, 128, 128])?;
    assert!(!references.follows(&after_a_lost_one.data));
    Ok(())
}

#[test]
fn software_changes_its_bitrate_without_a_keyframe() -> Result<()> {
    let mut sender = Software::new()?;
    let bytes = |sender: &mut Software| -> Result<usize> {
        let mut sum = 0;
        for i in 0..50 {
            let seed = sender.time as u32;
            // Noise all over takes more than the lower rate even at the worst quality.
            let frame = sender.send(false, |x, y| match x {
                0..320 => [noise(seed, x, y)[0], 128, 128],
                _ => [128; 3],
            })?;
            // The first ones still follow the old rate.
            if i >= 20 {
                assert!(!frame.keyframe);
                sum += frame.data.len();
            }
        }
        Ok(sum)
    };
    let before = bytes(&mut sender)?;
    sender.encoder.set_bitrate(3_000_000)?;
    let after = bytes(&mut sender)?;
    println!("30 frames: {before} bytes at 8 Mbit/s, {after} at 3 Mbit/s");
    assert!(after * 2 < before, "{before} then {after}");
    Ok(())
}

#[test]
#[ignore = "needs a GPU with video support"]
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
    let mut sender = Sender::new(SDR, settings, None)?;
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
#[ignore = "needs a GPU with video support"]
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

const HDR: Layout = Layout {
    format: DXGI_FORMAT_R16G16B16A16_FLOAT,
    white: 2.5, // 200 nits
    ..SDR
};
const HDR_SHOWN: [[u8; 3]; 4] = [[255; 3], GREY, [255; 3], [0; 3]];

fn fill_hdr(gpu: &Gpu, texture: &ID3D11Texture2D) {
    // Half floats: white, linear 0.2140 of it which is grey 128 in sRGB, a highlight of 10.0, black.
    let levels = [0x4100_u16, 0x3848, 0x4900, 0];
    fill(gpu, texture, |x, y| {
        let [low, high] = levels[corner((x, y), SIZE)].to_le_bytes();
        [low, high, low, high, low, high, 0, 0x3c]
    });
}

#[test]
fn hdr_white_becomes_white() -> Result<()> {
    let gpu = Gpu::warp()?;
    let none = D3D11_RESOURCE_MISC_FLAG(0);
    let hdr = gpu.texture(SIZE, HDR.format, none)?;
    let sdr = gpu.texture(SIZE, SDR.format, none)?;
    fill_hdr(&gpu, &hdr);
    ToneMap::new(&gpu, &hdr, &sdr, HDR.white, HDR.peak)?.run(&gpu);
    let (data, pitch) = read(&gpu, &sdr)?;
    for (i, want) in HDR_SHOWN.into_iter().enumerate() {
        let at = (90 + 180 * (i / 2)) * pitch + (160 + 320 * (i % 2)) * 4;
        let got = &data[at..at + 3];
        let near = got.iter().zip(want).all(|(&a, b)| a.abs_diff(b) <= 1);
        assert!(near, "corner {i} is {got:?}, not {want:?}");
    }
    Ok(())
}

#[test]
fn hdr_highlights_are_neither_cut_off_nor_grey() -> Result<()> {
    let gpu = Gpu::warp()?;
    let none = D3D11_RESOURCE_MISC_FLAG(0);
    let hdr = gpu.texture(SIZE, HDR.format, none)?;
    let sdr = gpu.texture(SIZE, SDR.format, none)?;
    // Half floats of times 80 nits: 2.5 is white here, 3.75, 6 and 12.5 are the highlights, of
    // which the third has a colour.
    let (white, brighter, orange, peak) =
        ([0x4100; 3], [0x4380; 3], [0x4600, 0x4200, 0], [0x4a40; 3]);
    let levels: [[u16; 3]; 4] = [white, brighter, orange, peak];
    fill(&gpu, &hdr, |x, y| {
        let [r, g, b] = levels[corner((x, y), SIZE)].map(u16::to_le_bytes);
        [r[0], r[1], g[0], g[1], b[0], b[1], 0, 0x3c]
    });
    ToneMap::new(&gpu, &hdr, &sdr, HDR.white, 5.0)?.run(&gpu);
    let (data, pitch) = read(&gpu, &sdr)?;
    let [white, brighter, orange, peak] = [0, 1, 2, 3].map(|i| {
        let at = (90 + 180 * (i / 2)) * pitch + (160 + 320 * (i % 2)) * 4;
        [data[at + 2], data[at + 1], data[at]]
    });
    println!("{white:?} {brighter:?} {orange:?} {peak:?}");
    assert!((240..250).contains(&white[0]), "{white:?}");
    assert!(
        brighter[0] > white[0] + 4 && brighter[0] < 254,
        "{brighter:?}"
    );
    assert!(peak[0] >= 254, "{peak:?}");
    // Half as much green as red is 188 of 255 in sRGB.
    assert!(orange[1].abs_diff(186) < 5 && orange[2] == 0, "{orange:?}");
    Ok(())
}

#[test]
#[ignore = "needs a GPU with video support"]
fn an_hdr_desktop_keeps_its_white() -> Result<()> {
    let mut sender = Sender::new(HDR, SETTINGS, None)?;
    fill_hdr(&sender.gpu, &sender.pipeline.image);
    let mut viewer = Viewer::new()?;
    for _ in 0..5 {
        viewer.show(sender.send(false)?);
    }
    viewer.check(SIZE, HDR_SHOWN);
    Ok(())
}

#[test]
#[ignore = "needs a GPU with video support"]
fn a_rotated_display_comes_out_upright() -> Result<()> {
    let layout = Layout {
        quarter_turns: 1,
        ..SDR
    };
    let mut sender = match Sender::new(layout, SETTINGS, None) {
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

/// Both ways to decode at full size, and how long they take until Flutter can show the picture.
#[test]
#[ignore = "needs a GPU with video support"]
fn full_hd_decodes_on_the_gpu_and_on_the_cpu() -> Result<()> {
    let size = (1920, 1080);
    let mut sender = Sender::new(Layout { size, ..SDR }, SETTINGS, None)?;
    fill_corners(&sender.gpu, &sender.pipeline.image);
    let frames: Vec<_> = (0..120)
        .map(|_| sender.send(false))
        .collect::<Result<_>>()?;
    for choice in 0..Session::choices(false) {
        let mut session = Session::start(choice, 0, false)?;
        let mut times = Vec::new();
        for frame in &frames {
            let start = Instant::now();
            let shown = session.decode(frame)?;
            times.push(start.elapsed());
            let shown = shown.context("held a frame back")?;
            if times.len() == frames.len() {
                let pixels = shared_pixels(0, &shown.picture());
                let red = pixels[270 * 1920 + 480];
                assert!(red[0] > 240 && red[1] < 15, "{red:?}");
            }
        }
        times.sort();
        println!(
            "{}: median {:?}, slowest {:?}",
            ["GPU", "CPU"][choice],
            times[times.len() / 2],
            times[times.len() - 1]
        );
    }
    Ok(())
}

/// Installs the driver and removes it again, so it needs administrator rights, and `EXTRA_DISPLAY`
/// has to name the folder with the driver.
#[test]
#[ignore = "changes the displays of this PC"]
fn extra_displays_come_are_controlled_and_go() -> Result<()> {
    use super::{desktop, driver};
    use crate::mode::{Extra, Mode, Placed};
    use core_input::{Button, Injector, Input};
    use windows::Win32::Foundation::POINT;
    use windows::Win32::UI::WindowsAndMessaging::GetCursorPos;

    let folder = std::path::PathBuf::from(std::env::var("EXTRA_DISPLAY")?);
    let before = displays()?;
    println!("{before:?}");
    assert_eq!(desktop::extra(), Extra::NotInstalled);
    let on_and_off = || (desktop::extra().on().len(), desktop::extra().off().len());
    driver::fit(&folder, 1)?;
    assert_eq!(on_and_off(), (0, 1), "{:?}", desktop::extra());
    assert_eq!(displays()?, before);

    let mode = |width, height, hz| Mode { width, height, hz };
    let add = |mode, at| {
        let name = desktop::extra().off()[0].clone();
        let wanted = Placed {
            name: String::new(),
            mode,
            at,
        };
        desktop::place(&[(&name, &wanted)]).map(|()| name)
    };
    assert!(!driver::lacks_sizes());
    let name = add(mode(1500, 700, 60), None)?;
    println!("{name}: {:?}", desktop::modes(&name));
    assert_eq!(desktop::extra().on(), std::slice::from_ref(&name));
    assert_eq!(desktop::current(&name), Some(mode(1560, 720, 60)));
    let shown = displays()?;
    let extra = shown.iter().find(|d| d.id == name).context("not shown")?;
    assert_eq!(
        (extra.width, extra.height, extra.primary),
        (1560, 720, false)
    );

    // Held upright, then as it was.
    assert!(desktop::change(&name, mode(720, 1600, 120), false)?);
    assert_eq!(desktop::current(&name), Some(mode(720, 1600, 120)));
    assert!(!desktop::change(&name, mode(720, 1600, 120), false)?);
    desktop::restore(&name)?;
    assert_eq!(desktop::current(&name), Some(mode(1560, 720, 60)));
    // What is to last is what it goes back to.
    assert!(desktop::change(&name, mode(2048, 1536, 60), true)?);
    desktop::restore(&name)?;
    assert_eq!(desktop::current(&name), Some(mode(2048, 1536, 60)));
    assert!(desktop::change(&name, mode(1560, 720, 60), true)?);

    // Its place is right of the others.
    let left = before.iter().map(|d| d.width as i32).max().unwrap_or(0);
    let cursor = || {
        let mut at = POINT::default();
        unsafe { GetCursorPos(&mut at) }.unwrap();
        (at.x, at.y)
    };
    let mut injector = Injector::new(std::sync::Arc::new(|_, _, _| {}))?;
    let home = Input::MoveTo {
        display: before[0].id.clone(),
        x: 0,
        y: 0,
    };
    injector.apply(home.clone())?;
    println!("pointer at {:?}, the display starts at {left}", cursor());
    // A touchpad starts in the middle and does not leave.
    injector.show(&name);
    injector.apply(Input::Move { dx: 10.0, dy: 5.0 })?;
    let at = cursor();
    assert!(
        (at.0 - left - 790).abs() <= 1 && (at.1 - 365).abs() <= 1,
        "{at:?}"
    );
    injector.apply(Input::Move {
        dx: -9000.0,
        dy: 9000.0,
    })?;
    assert_eq!(cursor(), (left, 719));
    injector.apply(home)?;
    for down in [true, false] {
        injector.apply(Input::Button {
            button: Button::Middle,
            down,
        })?;
    }
    assert!(cursor().0 > left, "{:?}", cursor());

    let (sender, outputs) = mpsc::channel();
    let output = move |output| {
        let _ = sender.send(output);
    };
    match Capture::start(&name, SETTINGS, || true, output) {
        Err(e) => println!("not captured: {e:#}"),
        Ok(_capture) => {
            // Also when it changes meanwhile.
            for size in [(1560, 720), (720, 1600)] {
                desktop::change(&name, mode(size.0, size.1, 60), false)?;
                let end = Instant::now() + Duration::from_secs(15);
                loop {
                    let left = end.saturating_duration_since(Instant::now());
                    if let Output::Frame(frame) =
                        outputs.recv_timeout(left).context("no picture")??
                        && (u32::from(frame.width), u32::from(frame.height)) == size
                    {
                        break;
                    }
                }
            }
        }
    }

    // One after the other. Those that are on keep their size and their place, and none is to spare.
    desktop::remove_extras(&[name])?;
    let how = || {
        let placed = desktop::placed().into_iter();
        placed.map(|p| (p.mode, p.at)).collect::<Vec<_>>()
    };
    let timed = |spare| {
        let since = Instant::now();
        let was = how();
        driver::fit(&folder, spare)?;
        println!("{:?} for {:?}", since.elapsed(), desktop::extra());
        assert_eq!(how(), was);
        anyhow::Ok(())
    };
    for (n, (width, height)) in [(1920, 1080), (720, 1600), (2048, 1536)]
        .into_iter()
        .enumerate()
    {
        timed(1)?;
        assert_eq!(on_and_off(), (n, 1));
        add(mode(width, height, 60), None)?;
        assert_eq!(on_and_off(), (n + 1, 0));
    }
    // The last one goes to the left of the first display of the PC.
    let last = desktop::placed().remove(2);
    let moved = Placed {
        at: Some((-2048, 0)),
        ..last.clone()
    };
    desktop::place(&[(&last.name, &moved)])?;
    let was = how();
    println!("{was:?}");
    assert_eq!(was[2], (mode(2048, 1536, 60), Some((-2048, 0))));
    let names: Vec<_> = displays()?.into_iter().map(|d| d.name).collect();
    println!("{names:?}");
    for n in 1..=3 {
        assert!(names.contains(&format!("Zero Link {n}")));
    }

    // Whichever goes, the driver has only the others then.
    let first = desktop::extra().on()[..1].to_vec();
    desktop::remove_extras(&first)?;
    assert_eq!(on_and_off(), (2, 1));
    timed(0)?;
    assert_eq!(on_and_off(), (2, 0));
    // Windows leaves no gap where the first one was, so only their sizes are as before.
    let sizes = |displays: &[(Mode, _)]| displays.iter().map(|d| d.0).collect::<Vec<_>>();
    assert_eq!(sizes(&how()), sizes(&was[1..]));
    desktop::remove_extras(desktop::extra().on())?;
    timed(0)?;
    assert_eq!(on_and_off(), (0, 0));
    assert_ne!(desktop::extra(), Extra::NotInstalled);
    assert_eq!(displays()?, before);
    // It can have some again.
    timed(1)?;
    assert_eq!(on_and_off(), (0, 1));
    timed(0)?;
    driver::uninstall(&folder)?;
    assert_eq!(desktop::extra(), Extra::NotInstalled);
    Ok(())
}

#[link(name = "dwmapi")]
unsafe extern "system" {
    fn DwmFlush() -> i32;
}

#[test]
#[ignore = "measures the driver"]
fn five_displays() -> Result<()> {
    use super::{desktop, driver};
    use crate::mode::{Mode, Placed};
    use windows::Win32::UI::WindowsAndMessaging::SetCursorPos;
    let folder = std::path::PathBuf::from(std::env::var("ZL_DRIVER")?);
    let used = || {
        let text = std::process::Command::new("powershell")
            .args(["-NoProfile", "-Command", "Get-Process dwm,WUDFHost,csrss,System -ErrorAction Ignore | Group-Object Name | ForEach-Object { $_.Name + '=' + ($_.Group | Measure-Object CPU -Sum).Sum }"])
            .output()
            .unwrap();
        let text = String::from_utf8_lossy(&text.stdout).into_owned();
        text.lines()
            .filter_map(|l| l.trim().split_once('='))
            .map(|(n, c)| (n.to_owned(), c.parse::<f64>().unwrap_or(0.0)))
            .collect::<std::collections::BTreeMap<_, _>>()
    };
    let measure = |what: &str, at: Option<(i32, i32)>, paint: i32| {
        use windows::Win32::Graphics::Gdi::*;
        use windows::Win32::UI::WindowsAndMessaging::*;
        let wall = (paint > 0).then(|| unsafe {
            CreateWindowExW(WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW, windows::core::w!("STATIC"), None, WS_POPUP | WS_VISIBLE, 0, 0, paint, 1080, None, None, None, None).unwrap()
        });
        let before = used();
        let since = Instant::now();
        let mut flushes = 0;
        let mut worst = Duration::ZERO;
        while since.elapsed() < Duration::from_secs(8) {
            if let Some((x, y)) = at {
                let n = flushes % 400;
                let _ = unsafe { SetCursorPos(x + n, y + n) };
            }
            if let Some(wall) = wall {
                unsafe {
                    let dc = GetDC(Some(wall));
                    let brush = CreateSolidBrush(windows::Win32::Foundation::COLORREF(flushes as u32 * 0x030507 & 0xffffff));
                    FillRect(dc, &windows::Win32::Foundation::RECT { left: 0, top: 0, right: paint, bottom: 1080 }, brush);
                    let _ = DeleteObject(brush.into());
                    ReleaseDC(Some(wall), dc);
                }
            }
            let one = Instant::now();
            unsafe { DwmFlush() };
            worst = worst.max(one.elapsed());
            if one.elapsed() < Duration::from_millis(4) {
                std::thread::sleep(Duration::from_millis(8));
            }
            flushes += 1;
        }
        let took = since.elapsed().as_secs_f64();
        if let Some(wall) = wall {
            let _ = unsafe { DestroyWindow(wall) };
        }
        let after = used();
        let cpu: Vec<_> = after
            .iter()
            .map(|(n, c)| format!("{n} {:.0}%", (c - before.get(n).unwrap_or(&0.0)) / took * 100.0))
            .collect();
        println!("MEASURED {what}: {:.0} frames/s, worst {worst:?}, {}", f64::from(flushes) / took, cpu.join(", "));
    };
    measure("no extra, still", None, 0);
    measure("no extra, pointer", Some((100, 100)), 0);
    measure("no extra, all moves", None, 1024);
    let since = Instant::now();
    driver::fit(&folder, 5)?;
    println!("MEASURED fit 5: {:?} {:?}", since.elapsed(), desktop::extra());
    let off = desktop::extra().off().to_vec();
    let wanted: Vec<_> = (0..off.len() as i32)
        .map(|n| Placed { name: String::new(), mode: Mode { width: 1920, height: 1080, hz: 60 }, at: Some((1024 + n * 1920, 0)) })
        .collect();
    desktop::place(&off.iter().zip(&wanted).collect::<Vec<_>>())?;
    println!("{:?}", desktop::placed());
    std::thread::sleep(Duration::from_secs(5));
    measure("5 extra, still", None, 0);
    measure("5 extra, pointer on own", Some((100, 100)), 0);
    measure("5 extra, pointer on extra", Some((1100, 100)), 0);
    measure("5 extra, all moves", None, 1024 + 5 * 1920);
    measure("5 extra, all moves, pointer too", Some((1100, 100)), 1024 + 5 * 1920);
    // As after a start of Windows: turned off before, then the driver starts again.
    desktop::remove_extras(desktop::extra().on())?;
    std::thread::sleep(Duration::from_secs(2));
    println!("MEASURED off: {:?}", desktop::extra());
    driver::again()?;
    for _ in 0..8 {
        std::thread::sleep(Duration::from_secs(1));
        println!("MEASURED after a restart: {} on {:?}", desktop::extra().on().len(), desktop::placed());
    }
    // Whether it stops while its displays are in use.
    let since = Instant::now();
    println!("MEASURED stop in use, needs a restart: {:?} {:?}", driver::stop(), since.elapsed());
    std::thread::sleep(Duration::from_secs(1));
    println!("MEASURED after the stop: {:?}", desktop::extra());
    driver::uninstall(&folder)
}
