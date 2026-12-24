//! Plays three small clips to a texture, for `integration_test/texture_test.dart` in `zl_video`.
#![cfg(target_os = "android")]
use core_media::{Decoded, Decoder, Frame};
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering::Relaxed};
use std::sync::{Arc, Mutex};
use std::thread::{JoinHandle, sleep, spawn};
use std::time::{Duration, Instant};

/// Left and right half: red and green, then blue and white, and red and green again in HEVC. The
/// last number is what starts their access units.
const CLIPS: [(u16, u16, &[u8], u8); 3] = [
    (320, 180, include_bytes!("testdata/small.h264"), 9),
    (640, 360, include_bytes!("testdata/large.h264"), 9),
    (312, 170, include_bytes!("testdata/small.h265"), 35 << 1),
];

static CLIP: AtomicI32 = AtomicI32::new(0);
static SHOWN: AtomicI32 = AtomicI32::new(0);
static KEYFRAMES_ASKED: AtomicI32 = AtomicI32::new(0);
static FAILED: AtomicBool = AtomicBool::new(false);
static KEYFRAME: AtomicBool = AtomicBool::new(true);
static PLAYING: AtomicBool = AtomicBool::new(false);
static PLAYER: Mutex<Option<JoinHandle<()>>> = Mutex::new(None);

/// Every access unit of the clips starts with a delimiter.
fn access_units(clip: &'static [u8], kind: u8) -> Vec<&'static [u8]> {
    let delimiter = [0, 0, 0, 1, kind];
    let starts = (0..clip.len()).filter(|&i| clip[i..].starts_with(&delimiter));
    let mut starts: Vec<_> = starts.chain([clip.len()]).collect();
    starts.dedup();
    starts.windows(2).map(|w| &clip[w[0]..w[1]]).collect()
}

fn play(texture: i64) -> anyhow::Result<()> {
    let events = |event| match event {
        Decoded::Shown(_) => drop(SHOWN.fetch_add(1, Relaxed)),
        Decoded::NeedKeyframe => {
            KEYFRAMES_ASKED.fetch_add(1, Relaxed);
            KEYFRAME.store(true, Relaxed);
        }
    };
    let mut decoder = Decoder::new(texture, Arc::new(events))?;
    let clips = CLIPS.map(|(width, height, clip, kind)| (width, height, access_units(clip, kind)));
    let begun = Instant::now();
    let (mut playing, mut next) = (0, 0);
    while PLAYING.load(Relaxed) {
        let wanted = CLIP.load(Relaxed) as usize;
        let (width, height, units) = &clips[wanted];
        if KEYFRAME.swap(false, Relaxed) || wanted != playing || next == units.len() {
            (playing, next) = (wanted, 0);
        }
        decoder.push(Frame {
            keyframe: next == 0,
            hevc: wanted == 2,
            time: begun.elapsed().as_micros() as u64,
            width: *width,
            height: *height,
            data: units[next].into(),
        })?;
        next += 1;
        sleep(Duration::from_millis(33));
    }
    Ok(())
}

#[unsafe(no_mangle)]
pub extern "C" fn test_play(texture: i64, clip: i32) {
    CLIP.store(clip, Relaxed);
    if !PLAYING.swap(true, Relaxed) {
        *PLAYER.lock().unwrap() = Some(spawn(move || {
            if play(texture).is_err() {
                FAILED.store(true, Relaxed);
            }
        }));
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn test_stop() {
    PLAYING.store(false, Relaxed);
    if let Some(player) = PLAYER.lock().unwrap().take() {
        let _ = player.join();
    }
}

/// Frames that went to the texture, or -1 when the decoder gave up.
#[unsafe(no_mangle)]
pub extern "C" fn test_shown() -> i32 {
    if FAILED.load(Relaxed) {
        return -1;
    }
    SHOWN.load(Relaxed)
}

#[unsafe(no_mangle)]
pub extern "C" fn test_keyframes_asked() -> i32 {
    KEYFRAMES_ASKED.load(Relaxed)
}
