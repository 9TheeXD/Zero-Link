use super::*;
use std::sync::Arc;
use std::sync::atomic::AtomicUsize;
use std::sync::mpsc::{Receiver, channel};

/// Left and right half: red and green, then blue and white.
const SMALL: Clip = (320, 180, include_bytes!("../android/testdata/small.h264"));
const LARGE: Clip = (640, 360, include_bytes!("../android/testdata/large.h264"));
const RED_GREEN: [[u8; 3]; 2] = [[255, 0, 0], [0, 255, 0]];
const BLUE_WHITE: [[u8; 3]; 2] = [[0, 0, 255], [255, 255, 255]];

type Clip = (u16, u16, &'static [u8]);

/// Every access unit of the clips starts with a delimiter.
fn frames((width, height, clip): Clip) -> Vec<Frame> {
    let starts = (0..clip.len()).filter(|&i| clip[i..].starts_with(&[0, 0, 0, 1, 9]));
    let starts: Vec<_> = starts.chain([clip.len()]).collect();
    let units = starts.windows(2).map(|w| &clip[w[0]..w[1]]);
    units
        .enumerate()
        .map(|(i, data)| Frame {
            keyframe: i == 0,
            hevc: false,
            time: u64::MAX - i as u64,
            width,
            height,
            data: data.into(),
        })
        .collect()
}

#[cfg(target_os = "linux")]
fn adapter() -> i64 {
    0
}

/// Without a graphics driver, as on CI, Flutter draws with this one.
#[cfg(windows)]
fn adapter() -> i64 {
    use ::windows::Win32::Graphics::Dxgi::{CreateDXGIFactory1, IDXGIAdapter, IDXGIFactory4};
    let factory: IDXGIFactory4 = unsafe { CreateDXGIFactory1() }.unwrap();
    let warp: IDXGIAdapter = unsafe { factory.EnumWarpAdapter() }.unwrap();
    let id = unsafe { warp.GetDesc() }.unwrap().AdapterLuid;
    i64::from(id.HighPart) << 32 | i64::from(id.LowPart)
}

/// RGB, as Flutter reads it.
#[cfg(target_os = "linux")]
fn pixels(picture: &Picture) -> Vec<[u8; 3]> {
    let size = picture.width as usize * picture.height as usize * 4;
    let data = unsafe { std::slice::from_raw_parts(picture.data.cast::<u8>(), size) };
    data.chunks(4).map(|p| [p[0], p[1], p[2]]).collect()
}

#[cfg(windows)]
fn pixels(picture: &Picture) -> Vec<[u8; 3]> {
    crate::windows::tests::shared_pixels(adapter(), picture)
}

struct View {
    texture: i64,
    redrawn: Box<AtomicUsize>,
    decoder: Decoder,
    events: Receiver<Decoded>,
}

extern "C" fn redraw(user: *mut c_void) {
    unsafe { &*user.cast::<AtomicUsize>() }.fetch_add(1, Relaxed);
}

fn decoder(texture: i64) -> (Decoder, Receiver<Decoded>) {
    let (sender, events) = channel();
    let events_of = Arc::new(move |event| {
        let _ = sender.send(event);
    });
    (Decoder::new(texture, events_of).unwrap(), events)
}

impl View {
    fn new(texture: i64) -> Self {
        let redrawn = Box::new(AtomicUsize::new(0));
        let user = &raw const *redrawn;
        zl_video_add(texture, adapter(), redraw, user as *mut c_void);
        let (decoder, events) = decoder(texture);
        Self {
            texture,
            redrawn,
            decoder,
            events,
        }
    }

    fn push(&mut self, frame: Frame) -> Vec<Decoded> {
        self.decoder.push(frame).unwrap();
        self.events.try_iter().collect()
    }

    #[track_caller]
    fn show(&mut self, frame: Frame) {
        let events = self.push(frame);
        assert!(matches!(events[..], [Decoded::Shown(_)]), "{events:?}");
    }

    #[track_caller]
    fn check(&self, size: (u32, u32), halves: [[u8; 3]; 2]) {
        let mut picture = Picture {
            data: std::ptr::null(),
            width: 0,
            height: 0,
        };
        assert!(unsafe { zl_video_picture(self.texture, &mut picture) });
        assert_eq!((picture.width, picture.height), size);
        let pixels = pixels(&picture);
        let (width, middle) = (size.0 as usize, size.1 as usize / 2);
        for (half, wanted) in halves.into_iter().enumerate() {
            let seen = pixels[middle * width + width * (2 * half + 1) / 4];
            let near = seen.iter().zip(wanted).all(|(a, b)| a.abs_diff(b) < 20);
            assert!(near, "{seen:?} instead of {wanted:?}");
        }
    }
}

impl Drop for View {
    fn drop(&mut self) {
        zl_video_remove(self.texture);
    }
}

#[test]
fn every_frame_shows_at_once_and_the_size_may_change() {
    let mut view = View::new(1);
    let small = frames(SMALL);
    for frame in small.iter().take(20) {
        view.show(frame.clone());
    }
    view.check((320, 180), RED_GREEN);
    for frame in frames(LARGE).into_iter().take(20) {
        view.show(frame);
    }
    view.check((640, 360), BLUE_WHITE);
    view.show(small[0].clone());
    view.check((320, 180), RED_GREEN);
    assert_eq!(view.redrawn.load(Relaxed), 41);
}

#[test]
fn a_new_decoder_takes_the_texture_over_and_keeps_the_last_picture() {
    let mut view = View::new(2);
    let clip = frames(SMALL);
    view.show(clip[0].clone());
    let (mut next, events) = decoder(2);
    assert_eq!(view.push(clip[1].clone()), [], "not its texture any more");
    view.check((320, 180), RED_GREEN);
    next.push(frames(LARGE).remove(0)).unwrap();
    assert!(matches!(events.try_recv(), Ok(Decoded::Shown(_))));
    view.check((640, 360), BLUE_WHITE);
    zl_video_remove(2);
    next.push(clip[0].clone()).unwrap();
    assert!(events.try_recv().is_err());
    let mut picture = Picture {
        data: std::ptr::null(),
        width: 0,
        height: 0,
    };
    assert!(!unsafe { zl_video_picture(2, &mut picture) });
}

/// A baseline SPS for a picture of this many blocks.
fn sps(width: u32, height: u32) -> Vec<u8> {
    let mut bits = vec![true, true, false, true, true, false, true, false, false];
    for blocks in [width, height] {
        let length = blocks.ilog2() as usize + 1;
        bits.extend(vec![false; length - 1]);
        bits.extend((0..length).rev().map(|i| blocks >> i & 1 == 1));
    }
    bits.extend([true, true, false, false, true]);
    let mut nal = vec![0, 0, 0, 1, 0x67, 66, 0xc0, 31];
    nal.extend(
        bits.chunks(8)
            .map(|byte| (0..8).fold(0, |b, i| b << 1 | u8::from(byte.get(i) == Some(&true)))),
    );
    nal
}

#[test]
fn what_breaks_the_picture_asks_for_a_keyframe_and_nothing_else_happens() {
    let mut view = View::new(3);
    let clip = frames(SMALL);
    let with = |frame: &Frame, data: Vec<u8>| Frame {
        data: data.into(),
        ..frame.clone()
    };
    assert_eq!(view.push(clip[1].clone()), [], "nothing to build on yet");
    view.show(clip[0].clone());
    let choice = view.decoder.choice;
    view.show(clip[1].clone());
    assert_eq!(view.push(clip[3].clone()), [Decoded::NeedKeyframe], "gap");
    assert_eq!(view.push(clip[4].clone()), [], "asks once");
    view.show(clip[0].clone());

    let (key, delta) = (&clip[0], &clip[1]);
    let huge = [sps(4096, 4096), key.data.to_vec()].concat();
    let noise: Vec<u8> = (0..5000u32).map(|i| ((i * i) >> 3) as u8).collect();
    let hostile = [
        with(key, Vec::new()),
        with(delta, Vec::new()),
        with(key, noise.clone()),
        with(delta, noise),
        with(key, huge.clone()),
        with(delta, huge),
        with(key, delta.data.to_vec()),
        with(
            key,
            [&[0, 0, 0, 1, 0x67][..], &[0xff; 40], &key.data].concat(),
        ),
    ];
    for (i, frame) in hostile.into_iter().enumerate() {
        let events = view.push(frame);
        assert!(events.len() < 2, "{i}: {events:?}");
        view.show(key.clone());
    }
    // Where the damage is inside the picture, the decoder may make the best of it.
    for i in (0..key.data.len()).step_by(7) {
        let mut data = key.data.to_vec();
        data[i] ^= 0x55;
        view.push(with(key, data));
        view.push(with(key, key.data[..i].to_vec()));
        view.show(key.clone());
    }
    assert_eq!(view.decoder.choice, choice, "blamed the decoder");
    view.check((320, 180), RED_GREEN);
}

#[test]
fn a_size_that_does_not_match_the_stream_is_harmless() {
    let mut view = View::new(4);
    for (width, height) in [(1, 1), (u16::MAX, 1), (16, 16), (u16::MAX, u16::MAX)] {
        let frame = Frame {
            width,
            height,
            ..frames(SMALL).remove(0)
        };
        view.show(frame);
        let mut picture = Picture {
            data: std::ptr::null(),
            width: 0,
            height: 0,
        };
        assert!(unsafe { zl_video_picture(4, &mut picture) });
        assert!(!pixels(&picture).is_empty());
    }
}

/// Each on its own, because the best one that works hides the others.
#[cfg(target_os = "linux")]
#[test]
fn all_installed_decoders_work() {
    for choice in 0..Session::choices(false) {
        let mut view = View::new(5);
        view.decoder.choice = choice;
        let clip = frames(SMALL);
        let mut shown = 0;
        for frame in &clip {
            match view.decoder.push(frame.clone()) {
                Ok(()) => shown += 1,
                Err(error) => {
                    println!("{choice}: {error:#}");
                    break;
                }
            }
        }
        println!("{choice}: {shown} frames, used {}", view.decoder.choice);
        if shown > 0 {
            let events: Vec<_> = view.events.try_iter().collect();
            // The last resort needs a second frame to let go of the first.
            let late = usize::from(choice == Session::choices(false) - 1);
            let all = events[late..]
                .iter()
                .all(|e| matches!(e, Decoded::Shown(_)));
            assert!(all && events.len() == clip.len(), "{events:?}");
            view.check((320, 180), RED_GREEN);
        }
    }
}

/// Coded in 320 x 176, as a sender pads it.
#[test]
fn hevc_shows_and_h264_after_it() {
    if !crate::shows_hevc(false) {
        println!("skipped: this PC has no decoder for HEVC");
        return;
    }
    let clip = include_bytes!("../android/testdata/small.h265");
    let starts = (0..clip.len()).filter(|&i| clip[i..].starts_with(&[0, 0, 0, 1, 35 << 1]));
    let starts: Vec<_> = starts.chain([clip.len()]).collect();
    let units: Vec<_> = starts
        .windows(2)
        .map(|w| hevc::access_unit(&clip[w[0]..w[1]], &mut Vec::new()).unwrap())
        .map(|(data, keyframe)| Frame {
            keyframe,
            hevc: true,
            time: 0,
            width: 312,
            height: 170,
            data: data.into(),
        })
        .collect();
    assert_eq!(units.len(), 20);
    let mut view = View::new(6);
    view.show(frames(SMALL)[0].clone());
    assert_eq!(view.push(units[1].clone()), [], "nothing to build on yet");
    for frame in &units {
        view.show(frame.clone());
    }
    view.check((312, 170), RED_GREEN);
    // Without parameter sets, and with a broken one.
    let nals = split(&units[0].data);
    let slices = hevc::join(nals.into_iter().filter(|nal| !hevc::is_set(nal)));
    for data in [slices, units[0].data[..60].to_vec()] {
        let data = data.into();
        let bad = Frame {
            data,
            ..units[0].clone()
        };
        assert_eq!(view.push(bad), [Decoded::NeedKeyframe]);
        view.show(units[0].clone());
    }
    view.show(frames(SMALL)[0].clone());
    view.check((320, 180), RED_GREEN);
}
