//! What plays on this computer and how loud, how busy it is, turning it off, opening things on it and
//! which program is in front.
#![cfg(any(windows, target_os = "linux"))]
use anyhow::{Context, Result};
use core_proto::{MediaState, Player, Volume, VolumeChange};

#[cfg(target_os = "linux")]
mod linux;
#[cfg(target_os = "linux")]
use linux as os;
#[cfg(windows)]
mod windows;
#[cfg(windows)]
use windows as os;

pub use os::{Meter, act, cards, front, media, open, power};

/// Asks which program has the focus. None once the system does not tell any more.
pub type Front = Box<dyn FnMut() -> Option<String> + Send>;

/// The one with this id. Without one, the first that plays, or else the first.
fn player<'a>(state: &'a MediaState, id: &str) -> Result<&'a Player> {
    let players = &state.players;
    let found = match id {
        "" => players.iter().find(|p| p.playing).or(players.first()),
        id => players.iter().find(|p| p.id == id),
    };
    found.context("Nothing plays there now")
}

/// The volume and mute that `change` makes of `now`.
fn changed(now: &Volume, change: VolumeChange) -> (u32, bool) {
    match change {
        VolumeChange::To(percent) => (percent.min(100), now.muted),
        VolumeChange::By(step) => {
            let percent = now.percent.min(100).saturating_add_signed(step);
            (percent.min(100), now.muted)
        }
        VolumeChange::Mute(muted) => (now.percent, muted),
        VolumeChange::ToggleMute(()) => (now.percent, !now.muted),
    }
}

/// Per second, or nothing when it counted anew.
fn rate(before: u64, now: u64, seconds: f64) -> Option<u64> {
    let more = now.checked_sub(before)?;
    (seconds > 0.0).then(|| (more as f64 / seconds) as u64)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_key_goes_to_what_plays() {
        let one = |id: &str, playing| Player {
            id: id.into(),
            playing,
            ..Player::default()
        };
        let mut state = MediaState {
            players: vec![one("a", false), one("b", true)],
            ..MediaState::default()
        };
        assert_eq!(player(&state, "").unwrap().id, "b");
        assert_eq!(player(&state, "a").unwrap().id, "a");
        assert!(player(&state, "c").is_err());
        state.players[1].playing = false;
        assert_eq!(player(&state, "").unwrap().id, "a");
        assert!(player(&MediaState::default(), "").is_err());
    }

    #[test]
    fn volumes_stay_in_range() {
        let now = Volume {
            percent: 97,
            ..Volume::default()
        };
        assert_eq!(changed(&now, VolumeChange::To(4_000_000_000)), (100, false));
        assert_eq!(changed(&now, VolumeChange::By(5)), (100, false));
        assert_eq!(changed(&now, VolumeChange::By(i32::MIN)), (0, false));
        assert_eq!(changed(&now, VolumeChange::ToggleMute(())), (97, true));
    }
}
