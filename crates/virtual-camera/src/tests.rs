//! The camera as the service of Windows uses it, but inside of the test.
use super::*;
use shared::{SIZE, Shared, USER, nv12, user};
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Com::{COINIT_MULTITHREADED, CoInitializeEx};
use windows::core::HSTRING;

const HD: (u32, u32) = (1920, 1080);

fn camera() -> IMFActivate {
    let mut factory = std::ptr::null_mut();
    unsafe {
        let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        MFStartup(MF_VERSION, MFSTARTUP_FULL).unwrap();
        let made = DllGetClassObject(&shared::CLASS, &IClassFactory::IID, &mut factory);
        made.ok().unwrap();
        let factory = IClassFactory::from_raw(factory);
        let camera: IMFActivate = factory.CreateInstance(None).unwrap();
        let size = u64::from(HD.0) << 32 | u64::from(HD.1);
        camera.SetUINT64(&SIZE, size).unwrap();
        let user = HSTRING::from(user().unwrap());
        camera.SetString(&USER, &user).unwrap();
        camera
    }
}

fn sample(reader: &IMFSourceReader) -> Vec<u8> {
    let first = MF_SOURCE_READER_FIRST_VIDEO_STREAM.0 as u32;
    for _ in 0..5 {
        let (mut stream, mut flags, mut time, mut sample) = (0, 0, 0, None);
        let (stream, flags, time) = (&raw mut stream, &raw mut flags, &raw mut time);
        unsafe {
            let (stream, flags, time) = (Some(stream), Some(flags), Some(time));
            let read = reader.ReadSample(first, 0, stream, flags, time, Some(&mut sample));
            read.unwrap();
            if let Some(sample) = sample {
                let buffer = sample.ConvertToContiguousBuffer().unwrap();
                let (mut data, mut size) = (std::ptr::null_mut(), 0);
                buffer.Lock(&mut data, None, Some(&mut size)).unwrap();
                let copy = std::slice::from_raw_parts(data, size as usize).to_vec();
                buffer.Unlock().unwrap();
                return copy;
            }
        }
    }
    panic!("no sample");
}

#[test]
fn a_program_sees_what_the_app_draws_until_it_closes() {
    let camera = camera();
    assert_eq!(DllCanUnloadNow(), S_FALSE);
    unsafe {
        let source: IMFMediaSourceEx = camera.ActivateObject().unwrap();
        let reader = MFCreateSourceReaderFromMediaSource(&source, None).unwrap();
        let first = MF_SOURCE_READER_FIRST_VIDEO_STREAM.0 as u32;
        let kind = reader.GetNativeMediaType(first, 0).unwrap();
        assert_eq!(kind.GetGUID(&MF_MT_SUBTYPE).unwrap(), MFVideoFormat_NV12);

        let app = Shared::open(&user().unwrap(), HD).unwrap();
        assert!(!app.is_watched());
        let (luma, all) = (nv12(HD) / 3 * 2, nv12(HD));
        let black = sample(&reader);
        assert_eq!(black.len(), all);
        assert!(black[..luma].iter().all(|y| *y == 16) && black[luma..].iter().all(|c| *c == 128));
        assert!(app.is_watched());

        // A sample or two may have been asked for before.
        for value in [50, 200] {
            app.write(|picture| picture.fill(value));
            let mut shown = vec![];
            for _ in 0..5 {
                shown = sample(&reader);
                if shown[0] == value {
                    break;
                }
            }
            assert!(shown.iter().all(|byte| *byte == value));
        }
        drop(reader);
        let _ = source.Shutdown();
        assert!(source.GetCharacteristics().is_err());
        assert!(source.CreatePresentationDescriptor().is_err());
    }
    drop(camera);
    // Media Foundation lets go a moment later.
    for _ in 0..50 {
        if DllCanUnloadNow() == S_OK {
            return;
        }
        std::thread::sleep(std::time::Duration::from_millis(100));
    }
    panic!("something keeps the library loaded");
}

#[test]
fn only_a_user_gets_into_the_rules() {
    for wrong in ["", "S-1-5-21)(A;;GA;;;WD", "WD", "S-1-1-0;x"] {
        assert!(Shared::create(wrong, HD).is_err(), "{wrong}");
    }
}
