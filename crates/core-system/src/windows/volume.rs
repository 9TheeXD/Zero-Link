//! Volumes of the default output, through WASAPI.
use crate::changed;
use anyhow::{Context, Result};
use core_proto::{Volume, VolumeSet};
use std::collections::BTreeMap;
use std::path::Path;
use std::ptr::null;
use windows::Win32::Foundation::{HANDLE, S_OK};
use windows::Win32::Media::Audio::Endpoints::IAudioEndpointVolume;
use windows::Win32::Media::Audio::*;
use windows::Win32::System::Com::{CLSCTX_ALL, CoCreateInstance};
use windows::Win32::System::Threading::*;
use windows::core::{Interface, Owned, PWSTR, Result as Win};

fn output() -> Win<IMMDevice> {
    // SAFETY: COM is ready on this thread, here and below.
    unsafe {
        let devices: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
        devices.GetDefaultAudioEndpoint(eRender, eConsole)
    }
}

fn percent(scalar: f32) -> u32 {
    (scalar * 100.0).round() as u32
}

/// The main one, and those of the programs.
pub fn read() -> Win<(Option<Volume>, Vec<Volume>)> {
    let output = output()?;
    let main: IAudioEndpointVolume = unsafe { output.Activate(CLSCTX_ALL, None) }?;
    let programs = programs(&output)?.into_values().map(|p| p.0).collect();
    Ok((Some(describe(&main)?), programs))
}

fn describe(main: &IAudioEndpointVolume) -> Win<Volume> {
    unsafe {
        Ok(Volume {
            percent: percent(main.GetMasterVolumeLevelScalar()?),
            muted: main.GetMute()?.as_bool(),
            ..Volume::default()
        })
    }
}

/// By id. A program can play several sounds, and they get the volume together.
fn programs(output: &IMMDevice) -> Win<BTreeMap<String, (Volume, Vec<ISimpleAudioVolume>)>> {
    let mut programs = BTreeMap::<_, (Volume, Vec<_>)>::new();
    unsafe {
        let manager: IAudioSessionManager2 = output.Activate(CLSCTX_ALL, None)?;
        let sessions = manager.GetSessionEnumerator()?;
        for index in 0..sessions.GetCount()? {
            let session: IAudioSessionControl2 = sessions.GetSession(index)?.cast()?;
            if session.GetState()? == AudioSessionStateExpired {
                continue;
            }
            let (id, name) = if session.IsSystemSoundsSession() == S_OK {
                ("system sounds".into(), String::new())
            } else {
                match program(session.GetProcessId()?) {
                    Some(name) => (name.to_lowercase(), name),
                    None => continue,
                }
            };
            let sound: ISimpleAudioVolume = session.cast()?;
            let now = Volume {
                percent: percent(sound.GetMasterVolume()?),
                muted: sound.GetMute()?.as_bool(),
                id: id.clone(),
                name,
            };
            let program = programs.entry(id).or_insert_with(|| (now, vec![]));
            program.1.push(sound);
        }
    }
    Ok(programs)
}

/// The name of its file, without the ending.
pub fn program(process: u32) -> Option<String> {
    let mut path = [0; 1024];
    let mut len = path.len() as u32;
    // SAFETY: `len` is that of the buffer.
    unsafe {
        let process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, process).ok()?;
        let process = Owned::<HANDLE>::new(process);
        let path = PWSTR(path.as_mut_ptr());
        QueryFullProcessImageNameW(*process, PROCESS_NAME_WIN32, path, &mut len).ok()?;
    }
    let path = String::from_utf16_lossy(&path[..len as usize]);
    Some(Path::new(&path).file_stem()?.to_str()?.into())
}

pub fn set(VolumeSet { id, change }: VolumeSet) -> Result<()> {
    let change = change.context("nothing to change")?;
    let output = output().context("There is no sound output")?;
    unsafe {
        if id.is_empty() {
            let main: IAudioEndpointVolume = output.Activate(CLSCTX_ALL, None)?;
            let now = describe(&main)?;
            let (to, muted) = changed(&now, change);
            if to != now.percent {
                main.SetMasterVolumeLevelScalar(to as f32 / 100.0, null())?;
            }
            return Ok(main.SetMute(muted, null())?);
        }
        let mut programs = programs(&output)?;
        let (now, sounds) = programs.remove(&id).context("It plays nothing now")?;
        let (to, muted) = changed(&now, change);
        for sound in sounds {
            if to != now.percent {
                sound.SetMasterVolume(to as f32 / 100.0, null())?;
            }
            sound.SetMute(muted, null())?;
        }
    }
    Ok(())
}
