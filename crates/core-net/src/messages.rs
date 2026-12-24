//! What users may see when something fails. Dart recognizes these sentences to translate them, so
//! each is always the whole first line; details go on the second.
use anyhow::{Error, anyhow};
use std::fmt::Display;

pub const WRONG_DEVICE: &str = "The device at this address is not the one you paired with";
pub const OWN_DEVICE: &str = "This code or address belongs to this device";
pub const NO_ADDRESS: &str = "No address is known for the other device";
pub const NO_ANSWER: &str = "No answer from the other device";
pub const NO_ANSWER_OUTSIDE: &str = "The other device does not answer over the internet";
pub const UNREACHABLE: &str = "The other device cannot be reached from this network";
pub const NOT_OPEN: &str = "Zero Link is not open on the other device";
pub const CANNOT_CONNECT: &str = "Could not connect to the other device";
pub const CLOSED: &str = "The other device closed the connection";
pub const REFUSED: &str = "The other device could not accept the connection";
pub const VERSION_MISMATCH: &str = "The two devices run incompatible versions of Zero Link";
pub const NOT_PAIRED: &str = "This device is not paired";
pub const FORGOTTEN: &str = "The other device no longer knows this one";
pub const CODE_EXPIRED: &str = "This code was already used or has expired";
pub const WRONG_DIGITS: &str = "The digits are wrong";
pub const DIGITS_LOCKED: &str = "Too many wrong digits";
pub const BAD_CODE: &str = "This is not a valid Zero Link pairing code";
pub const BAD_DIGITS: &str = "The code must be six digits";
pub const BAD_ADDRESS: &str = "This is not a valid address";
pub const NO_PORT: &str = "The address needs a port";
pub const BAD_FINGERPRINT: &str = "This is not a device fingerprint";
pub const NOT_HOSTING: &str = "Start hosting before pairing";
pub const NO_NETWORK: &str = "This device is not on a network";
pub const CANNOT_HOST: &str = "This device could not start listening";
pub const DATA_ERROR: &str = "The data of Zero Link on this device could not be read or saved";

pub fn detailed(sentence: &str, detail: impl Display) -> Error {
    anyhow!("{sentence}\n{detail:#}")
}
