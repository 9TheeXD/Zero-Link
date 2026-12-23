//! What users may see when something fails, as in `core-net`: each sentence is always the whole
//! first line, and details go on the second.
use anyhow::{Error, anyhow};
use std::fmt::Display;

/// The second line is the fingerprint to show, and to pass back once the user has confirmed it.
pub const UNKNOWN_HOST: &str = "This SSH server is not known yet";
/// The second line is the fingerprint the server shows now.
pub const HOST_CHANGED: &str = "The key of this SSH server has changed";
pub const NO_ADDRESS: &str = "No address was found for this SSH server";
pub const NO_ANSWER: &str = "No answer from the SSH server";
pub const NOT_LISTENING: &str = "Nothing listens for SSH at this address";
pub const CANNOT_CONNECT: &str = "Could not connect to the SSH server";
pub const PROXY_REFUSED: &str = "The proxy could not reach the SSH server";
pub const LOGIN_REFUSED: &str = "The SSH server refused the login";
pub const CLOSED: &str = "The SSH connection was closed";
pub const REFUSED: &str = "The other side does not allow this";
pub const BAD_KEY: &str = "This is not a private key Zero Link can read";
pub const KEY_LOCKED: &str = "This private key needs its passphrase";
pub const BAD_PASSPHRASE: &str = "The passphrase of this private key is wrong";
pub const WRONG_SETTINGS: &str = "These SSH settings cannot be used";
pub const NO_USER: &str = "This SSH server needs a user name";
pub const TOO_MUCH_OUTPUT: &str = "The command printed too much";
pub const CANNOT_LISTEN: &str = "This device could not start listening";
pub const NOT_FOUND: &str = "The file or folder does not exist";
pub const DENIED: &str = "You may not open or change this file or folder";
pub const EXISTS: &str = "A file or folder with this name already exists";
pub const BAD_NAME: &str = "This name cannot be used on this device";
pub const CHANGED: &str = "The file changed while it was copied";
pub const REMOTE_FILES: &str = "The other side could not do this with its files";
pub const LOCAL_FILES: &str = "This device could not read or write its files";
pub const DATA_ERROR: &str = "The data of Zero Link on this device could not be read or saved";

/// The second line is the path of the file.
pub const VAULT_LOCKED: &str =
    "The saved SSH servers cannot be opened with the key this device keeps";

pub fn detailed(sentence: &str, detail: impl Display) -> Error {
    anyhow!("{sentence}\n{detail:#}")
}

/// Whether `error` shows this sentence.
pub fn is(error: &Error, sentence: &str) -> bool {
    error.to_string().lines().next() == Some(sentence)
}
