//! Run on a Mac, which has the same VideoToolbox.
use super::*;
use objc2_core_video::*;

/// Ten keyframes: seven bars above, noise in the lower right corner.
const BARS: &[u8] = include_bytes!("bars.h264");
/// Red and green, then blue and white, with frames in between that need the ones before.
const SMALL: &[u8] = include_bytes!("../android/testdata/small.h264");
const LARGE: &[u8] = include_bytes!("../android/testdata/large.h264");

type Picture = (i64, usize, usize, Vec<[u8; 3]>);
static SHOWN: Mutex<Vec<Picture>> = Mutex::new(Vec::new());

/// Notes the size, and the colours in the middle of 14 columns of the upper half.
extern "C" fn show(texture: i64, picture: NonNull<CVImageBuffer>) {
    let picture = unsafe { picture.as_ref() };
    assert_eq!(
        CVPixelBufferGetPixelFormatType(picture),
        kCVPixelFormatType_32BGRA
    );
    let (width, height) = (
        CVPixelBufferGetWidth(picture),
        CVPixelBufferGetHeight(picture),
    );
    let flags = CVPixelBufferLockFlags::ReadOnly;
    unsafe { CVPixelBufferLockBaseAddress(picture, flags) };
    let row = height / 4 * CVPixelBufferGetBytesPerRow(picture);
    let start = CVPixelBufferGetBaseAddress(picture).cast::<u8>();
    let columns = (0..14).map(|i| (width * (2 * i + 1) / 28) * 4);
    let colours = columns
        .map(|x| [2, 1, 0].map(|channel| unsafe { *start.add(row + x + channel) }))
        .collect();
    unsafe { CVPixelBufferUnlockBaseAddress(picture, flags) };
    lock(&SHOWN).push((texture, width, height, colours));
}

struct Screen {
    texture: i64,
    decoder: Decoder,
    events: Arc<Mutex<Vec<Decoded>>>,
}

impl Screen {
    fn new(texture: i64) -> Self {
        zl_video_set(texture, Some(show));
        let events = Arc::new(Mutex::new(Vec::new()));
        let noted = events.clone();
        let decoder = Decoder::new(texture, Arc::new(move |e| lock(&noted).push(e)));
        Self {
            texture,
            decoder: decoder.unwrap(),
            events,
        }
    }

    fn push(&mut self, data: &[u8]) -> Result<()> {
        self.decoder.push(Frame {
            hevc: false,
            keyframe: nal::split(data).iter().any(|nal| nal[0] & 0x1f == 5),
            time: 0,
            width: 1,
            height: 1,
            data: data.to_vec().into(),
        })
    }

    fn shown(&self) -> Vec<Picture> {
        let mut shown = lock(&SHOWN);
        let mine = shown.extract_if(.., |picture| picture.0 == self.texture);
        mine.collect()
    }

    /// How often it asked for a keyframe since the last call.
    fn asked(&self) -> usize {
        let events = std::mem::take(&mut *lock(&self.events));
        let asked = events.iter().filter(|e| **e == Decoded::NeedKeyframe);
        asked.count()
    }
}

/// The clip in access units, each of which starts with a NAL of this kind.
fn units(clip: &[u8], kind: u8) -> Vec<Vec<u8>> {
    let mut units: Vec<Vec<u8>> = Vec::new();
    for nal in nal::split(clip) {
        if nal[0] & 0x1f == kind {
            units.push(Vec::new());
        }
        let unit = units.last_mut().unwrap();
        unit.extend([0, 0, 0, 1]);
        unit.extend(nal);
    }
    units
}

fn near(colour: [u8; 3], wanted: [u8; 3]) -> bool {
    colour.iter().zip(wanted).all(|(a, b)| a.abs_diff(b) < 20)
}

#[test]
fn every_frame_shows_at_once_in_the_right_size_and_colours() {
    let mut screen = Screen::new(1);
    let units = units(BARS, 7);
    assert_eq!(units.len(), 10);
    for unit in &units {
        screen.push(unit).unwrap();
        let shown = screen.shown();
        let [(_, width, height, colours)] = &shown[..] else {
            panic!("{} pictures", shown.len());
        };
        // Not the 368 lines that are coded.
        assert_eq!((*width, *height), (640, 360));
        for (column, wanted) in [
            (1, [255; 3]),
            (7, [0, 255, 0]),
            (11, [255, 0, 0]),
            (13, [0, 0, 255]),
        ] {
            assert!(near(colours[column], wanted), "{colours:?}");
        }
    }
    assert_eq!(screen.asked(), 0);
    zl_video_remove(1);
}

#[test]
fn a_new_size_and_frames_that_need_others() {
    let mut screen = Screen::new(2);
    for (clip, size, left) in [
        (SMALL, (320, 180), [255, 0, 0]),
        (LARGE, (640, 360), [0, 0, 255]),
    ] {
        let units = units(clip, 9);
        assert!(units.len() > 1);
        for unit in &units {
            screen.push(unit).unwrap();
        }
        let shown = screen.shown();
        assert_eq!(shown.len(), units.len());
        for (_, width, height, colours) in shown {
            assert_eq!((width, height), size);
            assert!(near(colours[1], left), "{colours:?}");
        }
    }
    zl_video_remove(2);
}

#[test]
fn nothing_is_decoded_in_the_background() {
    let mut screen = Screen::new(3);
    let units = units(SMALL, 9);
    screen.push(&units[0]).unwrap();
    zl_video_set(3, None);
    screen.push(&units[1]).unwrap();
    assert_eq!((screen.shown().len(), screen.asked()), (1, 0));
    zl_video_set(3, Some(show));
    assert_eq!(screen.asked(), 1);
    screen.push(&units[2]).unwrap();
    assert_eq!(screen.shown().len(), 0, "its reference is gone");
    screen.push(&units[0]).unwrap();
    screen.push(&units[1]).unwrap();
    assert_eq!(screen.shown().len(), 2);

    // The next view on the same texture, and then none.
    let mut next = Screen::new(3);
    screen.push(&units[0]).unwrap();
    next.push(&units[0]).unwrap();
    assert_eq!(next.shown().len(), 1);
    zl_video_remove(3);
    next.push(&units[0]).unwrap();
    assert_eq!(next.shown().len(), 0);
    assert!(Decoder::new(3, Arc::new(|_| {})).is_err());
}

#[test]
fn broken_frames_ask_for_a_keyframe_and_give_up_in_the_end() {
    let mut screen = Screen::new(4);
    let good = &units(BARS, 7)[0];
    let broken = [0, 0, 0, 1, 0x67, 1, 2, 3, 0, 0, 0, 1, 0x65, 9, 9];
    for _ in 1..FAILURES {
        screen.push(&broken).unwrap();
        assert_eq!(screen.asked(), 1);
    }
    screen.push(good).unwrap();
    assert_eq!(screen.shown().len(), 1);
    for _ in 1..FAILURES {
        screen.push(&broken).unwrap();
    }
    assert!(screen.push(&broken).is_err());
    zl_video_remove(4);
}

#[test]
fn hevc_shows_without_its_padding_and_h264_after_it() {
    let mut screen = Screen::new(5);
    let clip = include_bytes!("../android/testdata/small.h265");
    let delimiter = [0, 0, 0, 1, 35 << 1];
    let starts = (0..clip.len()).filter(|&i| clip[i..].starts_with(&delimiter));
    let starts: Vec<_> = starts.chain([clip.len()]).collect();
    for unit in starts.windows(2).map(|w| &clip[w[0]..w[1]]) {
        let (data, keyframe) = nal::hevc::access_unit(unit, &mut Vec::new()).unwrap();
        let frame = Frame {
            keyframe,
            hevc: true,
            time: 0,
            width: 312,
            height: 170,
            data: data.into(),
        };
        screen.decoder.push(frame).unwrap();
    }
    let shown = screen.shown();
    assert_eq!(shown.len(), 20);
    for (_, width, height, colours) in shown {
        assert_eq!((width, height), (312, 170));
        assert!(near(colours[1], [255, 0, 0]), "{colours:?}");
        assert!(near(colours[12], [0, 255, 0]), "{colours:?}");
    }
    screen.push(&units(SMALL, 9)[0]).unwrap();
    assert_eq!((screen.shown().len(), screen.asked()), (1, 0));
    zl_video_remove(5);
}
