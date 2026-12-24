//! Lets a linked device use what Windows keeps from the app: its questions for administrator rights,
//! windows of programs that run as administrator, and the lock screen.
//!
//! That needs a process with the rights of the system, so it is built around one question: what could
//! a program do with it that runs in the account of the owner, where it can change the app itself?
//!
//! - Such a program must not be able to answer Windows' question for itself. So the app is not trusted.
//!   It only carries messages between the other device and the helper, which takes nothing but what that
//!   device sealed with its own key for this very connection (`seal`). The devices that may are listed in
//!   a file in Program Files, which takes administrator rights and a question of ours to write.
//! - Nor may it trick whoever is at the other device: with a false picture, a harmless click could land
//!   on a hidden "Yes". So input for a protected screen only counts when that person agreed there to use
//!   this one question or lock screen (`Order::agreed`).
//! - The service itself only listens on a pipe that no other computer can reach, checks which program
//!   calls, and starts the helper. It reads nothing from the pipe, knows no network, and never runs a
//!   command that it was given. Its program is in Program Files, or the feature is not there.
//! - The helper ends with the view, with the service, and when another account takes over the display.
//!
//! What remains, for a program that took over the app:
//! - It can see the protected screen while an allowed device looks at it, can show that device a false
//!   picture, and can stand between the two to read what is typed into it.
//! - Windows of programs that run as administrator, and questions that the owner told Windows to ask
//!   without its protected screen, are ordinary windows. There a false picture can get a click or a key.
//! - It names the devices when the owner turns this on. If it was there by then, it can put a device of its
//!   own under the name of a real one. The question shows the start of each fingerprint, which nobody
//!   will compare, so this must only be turned on where no such program runs.
use serde::{Deserialize, Serialize};

pub mod seal;

/// From the app to the helper.
#[derive(Debug, Serialize, Deserialize)]
pub enum Ask {
    /// The answer of the device to the offer.
    Hello(Vec<u8>),
    /// A sealed `Order`.
    Order(Vec<u8>),
    /// Which display the app cannot see, with another number for every time that it needs all anew.
    Show(Option<(String, u32)>),
    End,
}

#[cfg(windows)]
#[path = "windows/mod.rs"]
mod os;
#[cfg(windows)]
pub use os::*;
