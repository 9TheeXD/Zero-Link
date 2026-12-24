//! Players, as in the volume flyout of Windows.
use crate::player;
use anyhow::{Context, Result, ensure};
use core_proto::{MediaKey, MediaState, Player, Press};
use std::time::{SystemTime, UNIX_EPOCH};
use windows::Media::Control::{
    GlobalSystemMediaTransportControlsSession as Session,
    GlobalSystemMediaTransportControlsSessionManager as Manager,
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
};
use windows::Win32::System::Com::CoTaskMemFree;
use windows::Win32::UI::Shell::{
    FOLDERID_AppsFolder, IShellItem, KF_FLAG_DEFAULT, SHCreateItemInKnownFolder,
    SIGDN_NORMALDISPLAY,
};
use windows::core::{HSTRING, Result as Win};

/// Windows counts time in steps of 100 ns, and from the year 1601.
const STEPS: i64 = 10_000;
const EPOCH: i64 = 11_644_473_600_000;

fn sessions() -> Win<Vec<Session>> {
    let sessions = Manager::RequestAsync()?.join()?.GetSessions()?;
    Ok(sessions.into_iter().collect())
}

pub fn players() -> Win<Vec<Player>> {
    Ok(sessions()?.iter().flat_map(describe).collect())
}

fn describe(session: &Session) -> Win<Player> {
    let id = session.SourceAppUserModelId()?;
    let what = session.TryGetMediaPropertiesAsync()?.join()?;
    let info = session.GetPlaybackInfo()?;
    let can = info.Controls()?;
    let playing = info.PlaybackStatus()? == Status::Playing;
    let time = session.GetTimelineProperties()?;
    let start = time.StartTime()?.duration;
    let length = (time.EndTime()?.duration - start) / STEPS;
    let mut position = (time.Position()?.duration - start) / STEPS;
    if playing {
        // Players tell it now and then, not all the time.
        let told = time.LastUpdatedTime()?.universal_time / STEPS - EPOCH;
        let now = SystemTime::now().duration_since(UNIX_EPOCH);
        let since = now.unwrap_or_default().as_millis() as i64 - told;
        if told > 0 && since > 0 {
            position = (position + since).min(length);
        }
    }
    let positive = |millis: i64| u64::try_from(millis).unwrap_or(0);
    Ok(Player {
        name: name(&id),
        id: id.to_string_lossy(),
        title: what.Title()?.to_string_lossy(),
        artist: what.Artist()?.to_string_lossy(),
        playing,
        position: positive(position),
        length: positive(length),
        can_seek: can.IsPlaybackPositionEnabled()? && length > 0,
        can_next: can.IsNextEnabled()?,
        can_previous: can.IsPreviousEnabled()?,
    })
}

/// As the start menu has it: some ids are only a number.
fn name(id: &HSTRING) -> String {
    // SAFETY: the text is ours to free.
    let shown = unsafe {
        let item = SHCreateItemInKnownFolder(&FOLDERID_AppsFolder, KF_FLAG_DEFAULT, id);
        item.and_then(|item: IShellItem| item.GetDisplayName(SIGDN_NORMALDISPLAY))
            .ok()
            .and_then(|text| {
                let name = text.to_string();
                CoTaskMemFree(Some(text.0.cast()));
                name.ok()
            })
    };
    shown.unwrap_or_else(|| id.to_string_lossy().trim_end_matches(".exe").into())
}

pub fn press(key: MediaKey) -> Result<()> {
    let state = MediaState {
        players: players()?,
        ..MediaState::default()
    };
    let id = &player(&state, &key.player)?.id;
    let sessions = sessions()?;
    let is = |s: &&Session| s.SourceAppUserModelId().is_ok_and(|s| s == id.as_str());
    let session = sessions.iter().find(is).context("It is closed now")?;
    let done = match key.press.context("no key")? {
        Press::PlayPause(()) => session.TryTogglePlayPauseAsync(),
        Press::Next(()) => session.TrySkipNextAsync(),
        Press::Previous(()) => session.TrySkipPreviousAsync(),
        Press::Seek(millis) => {
            let start = session.GetTimelineProperties()?.StartTime()?.duration;
            let to = i64::try_from(millis)?.saturating_mul(STEPS);
            session.TryChangePlaybackPositionAsync(start.saturating_add(to))
        }
    };
    ensure!(done?.join()?, "The player did not do it");
    Ok(())
}
