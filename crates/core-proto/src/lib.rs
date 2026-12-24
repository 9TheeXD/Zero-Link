//! Wire messages. Every frame on the control stream is one `Envelope`.
use serde::{Deserialize, Serialize};

mod notices;
pub use notices::*;

/// Bump when an old peer could misread a message. Peers must match exactly.
pub const PROTOCOL_VERSION: u32 = 3;

/// Counts what older peers do without. 0 is before it was sent, 1 brought `FileOffer` and
/// sharing the clipboard, 2 brought `DisplayAsk` and choosing the quality of the sound, 3 brought
/// everything of 0.3: the grants from `media` on, and two-way streams from kind 6 on.
pub const PROTOCOL_MINOR: u32 = 3;

#[derive(Clone, PartialEq, prost::Message)]
pub struct Envelope {
    #[prost(oneof = "Body", tags = "1, 2, 3, 4, 5, 6, 7, 8, 9, 10")]
    pub body: Option<Body>,
}

#[derive(Clone, PartialEq, prost::Oneof)]
pub enum Body {
    #[prost(message, tag = "1")]
    Hello(Hello),
    #[prost(message, tag = "2")]
    Welcome(Welcome),
    /// A `RejectReason`.
    #[prost(enumeration = "RejectReason", tag = "3")]
    Reject(i32),
    /// Sequence number, echoed back in `Pong`.
    #[prost(uint64, tag = "4")]
    Ping(u64),
    #[prost(uint64, tag = "5")]
    Pong(u64),
    /// Host to client: the SPAKE2 answer to `Hello::digits_message`.
    #[prost(bytes, tag = "6")]
    Challenge(Vec<u8>),
    /// Client to host: proof that the client derived the same key, so typed the right digits.
    #[prost(bytes, tag = "7")]
    Confirm(Vec<u8>),
    /// What the sender lets the receiver do, after the handshake and on every change.
    #[prost(message, tag = "8")]
    Allowed(Grants),
    /// The sender has a new name.
    #[prost(string, tag = "9")]
    Renamed(String),
    /// After the handshake and on every change. Only for peers from minor 3 on: older ones end the
    /// link at a message they do not know.
    #[prost(message, tag = "10")]
    Reach(Reach),
}

/// How the sender can be reached.
#[derive(Clone, PartialEq, prost::Message)]
pub struct Reach {
    /// "ip:port" in other networks: of a VPN and, if its owner wants that, on the internet. They
    /// replace the ones of before.
    #[prost(string, repeated, tag = "1")]
    pub addresses: Vec<String>,
    /// This link goes over a USB cable, which not every system sees.
    #[prost(bool, tag = "2")]
    pub cable: bool,
}

/// What one device lets another do. Also stored with the peer; anything missing there is off.
#[derive(Clone, Copy, PartialEq, prost::Message, Serialize, Deserialize)]
#[serde(default)]
pub struct Grants {
    /// See the screen.
    #[prost(bool, tag = "1")]
    pub view: bool,
    /// Use mouse and keyboard.
    #[prost(bool, tag = "2")]
    pub control: bool,
    #[prost(bool, tag = "3")]
    pub terminal: bool,
    #[prost(bool, tag = "4")]
    pub files: bool,
    /// Reach network ports.
    #[prost(bool, tag = "5")]
    pub forward: bool,
    /// Text goes from one clipboard to the other while both sides have this on.
    #[prost(bool, tag = "6")]
    pub clipboard: bool,
    /// See and control what plays, and the volume of each program.
    #[prost(bool, tag = "7")]
    pub media: bool,
    /// See how busy the device is. Lock, sleep, restart and shut it down.
    #[prost(bool, tag = "8")]
    pub system: bool,
    /// Read its notifications, and answer them.
    #[prost(bool, tag = "9")]
    pub notices: bool,
    /// Be its camera and microphone.
    #[prost(bool, tag = "10")]
    pub camera: bool,
}

/// First message of a stream that sends files. The same one again goes on where it stopped.
#[derive(Clone, PartialEq, prost::Message)]
pub struct FileOffer {
    /// Random, the sender's own.
    #[prost(uint64, tag = "1")]
    pub id: u64,
    #[prost(message, repeated, tag = "2")]
    pub files: Vec<OfferedFile>,
    /// The sender gave it up. Nothing follows.
    #[prost(bool, tag = "3")]
    pub cancel: bool,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct OfferedFile {
    #[prost(string, tag = "1")]
    pub name: String,
    #[prost(uint64, tag = "2")]
    pub size: u64,
}

/// After `Go` the sender sends the files' bytes one after another, and waits for `Done`.
#[derive(Clone, PartialEq, prost::Message)]
pub struct FileAnswer {
    #[prost(enumeration = "FileVerdict", tag = "1")]
    pub verdict: i32,
    /// With `Go`: the first file that is not complete, and how much of it is there.
    #[prost(uint32, tag = "2")]
    pub file: u32,
    #[prost(uint64, tag = "3")]
    pub offset: u64,
}

/// `Failed` stays first: prost takes the first for values it does not know.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration)]
#[repr(i32)]
pub enum FileVerdict {
    Failed = 0,
    Go = 1,
    Done = 2,
    Refused = 3,
    /// The receiver gave it up.
    Cancelled = 4,
    NoSpace = 5,
    /// Nobody can be asked there now.
    Unavailable = 6,
}

/// The only message of a stream that asks for the displays of the shared screen to change. The
/// answer is a `DisplayAnswer`. Everything goes back to how it was when the view ends.
#[derive(Clone, PartialEq, prost::Message)]
pub struct DisplayAsk {
    /// As in the list of displays. Not needed to add an extra one.
    #[prost(string, tag = "1")]
    pub display: String,
    /// The nearest one that the display has is taken. Without it nothing changes.
    #[prost(message, optional, tag = "2")]
    pub mode: Option<DisplayMode>,
    /// Adds a display more than are plugged in, or takes away `display`, or the last one added when
    /// that is not an extra one.
    #[prost(bool, optional, tag = "3")]
    pub extra: Option<bool>,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct DisplayAnswer {
    /// The one asked about, or the extra one that was added.
    #[prost(string, tag = "1")]
    pub display: String,
    /// What it can show, the largest first.
    #[prost(message, repeated, tag = "2")]
    pub modes: Vec<DisplayMode>,
    #[prost(message, optional, tag = "3")]
    pub current: Option<DisplayMode>,
    #[prost(enumeration = "ExtraDisplay", tag = "4")]
    pub extra: i32,
    /// Why it was not done, in English. Empty when it was.
    #[prost(string, tag = "5")]
    pub error: String,
    /// The extra ones that are on. Devices before 0.2.1 have one at most and do not say which.
    #[prost(string, repeated, tag = "6")]
    pub extras: Vec<String>,
    /// Whether another one can be added.
    #[prost(bool, tag = "7")]
    pub more: bool,
}

#[derive(Clone, Copy, PartialEq, Eq, Hash, prost::Message)]
pub struct DisplayMode {
    #[prost(uint32, tag = "1")]
    pub width: u32,
    #[prost(uint32, tag = "2")]
    pub height: u32,
    #[prost(uint32, tag = "3")]
    pub hz: u32,
}

/// `Unsupported` stays first: prost takes the first for values it does not know.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration)]
#[repr(i32)]
pub enum ExtraDisplay {
    Unsupported = 0,
    /// Its owner has to install the driver there first.
    NotInstalled = 1,
    Off = 2,
    On = 3,
}

/// The only message of a stream about media. Without `act` the answer is a `MediaState` about every
/// second until either side ends the stream, else one `Outcome`.
#[derive(Clone, PartialEq, prost::Message)]
pub struct MediaAsk {
    #[prost(oneof = "MediaAct", tags = "1, 2")]
    pub act: Option<MediaAct>,
}

#[derive(Clone, PartialEq, prost::Oneof)]
pub enum MediaAct {
    #[prost(message, tag = "1")]
    Key(MediaKey),
    #[prost(message, tag = "2")]
    Volume(VolumeSet),
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct MediaKey {
    /// `Player::id`. Empty is the first that plays, or else the first.
    #[prost(string, tag = "1")]
    pub player: String,
    #[prost(oneof = "Press", tags = "2, 3, 4, 5")]
    pub press: Option<Press>,
}

#[derive(Clone, Copy, PartialEq, prost::Oneof)]
pub enum Press {
    #[prost(message, tag = "2")]
    PlayPause(()),
    #[prost(message, tag = "3")]
    Next(()),
    #[prost(message, tag = "4")]
    Previous(()),
    /// To this many milliseconds from the beginning.
    #[prost(uint64, tag = "5")]
    Seek(u64),
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct VolumeSet {
    /// `Volume::id`. Empty is the main one.
    #[prost(string, tag = "1")]
    pub id: String,
    #[prost(oneof = "VolumeChange", tags = "2, 3, 4, 5")]
    pub change: Option<VolumeChange>,
}

#[derive(Clone, Copy, PartialEq, prost::Oneof)]
pub enum VolumeChange {
    /// In percent, as everywhere here.
    #[prost(uint32, tag = "2")]
    To(u32),
    #[prost(sint32, tag = "3")]
    By(i32),
    #[prost(bool, tag = "4")]
    Mute(bool),
    #[prost(message, tag = "5")]
    ToggleMute(()),
}

/// How it went. Empty when it was done, else why not, in English.
#[derive(Clone, PartialEq, prost::Message)]
pub struct Outcome {
    #[prost(string, tag = "1")]
    pub error: String,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct MediaState {
    #[prost(message, repeated, tag = "1")]
    pub players: Vec<Player>,
    /// None without a sound output.
    #[prost(message, optional, tag = "2")]
    pub main: Option<Volume>,
    #[prost(message, repeated, tag = "3")]
    pub programs: Vec<Volume>,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct Player {
    #[prost(string, tag = "1")]
    pub id: String,
    #[prost(string, tag = "2")]
    pub name: String,
    #[prost(string, tag = "3")]
    pub title: String,
    #[prost(string, tag = "4")]
    pub artist: String,
    #[prost(bool, tag = "5")]
    pub playing: bool,
    /// Milliseconds. A `length` of 0 is not known, or a broadcast.
    #[prost(uint64, tag = "6")]
    pub position: u64,
    #[prost(uint64, tag = "7")]
    pub length: u64,
    #[prost(bool, tag = "8")]
    pub can_seek: bool,
    #[prost(bool, tag = "9")]
    pub can_next: bool,
    #[prost(bool, tag = "10")]
    pub can_previous: bool,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct Volume {
    #[prost(string, tag = "1")]
    pub id: String,
    /// Empty for the main one, and for the sounds of the system itself.
    #[prost(string, tag = "2")]
    pub name: String,
    #[prost(uint32, tag = "3")]
    pub percent: u32,
    #[prost(bool, tag = "4")]
    pub muted: bool,
}

/// The only message of a stream about the system. The answer to `Watch` is a `SystemState` about
/// every second until either side ends the stream, to `Cards` one `NetworkCards`, else one `Outcome`.
#[derive(Clone, PartialEq, prost::Message)]
pub struct SystemAsk {
    #[prost(enumeration = "SystemAct", tag = "1")]
    pub act: i32,
}

/// `Unknown` stays first: prost takes the first for values it does not know.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration)]
#[repr(i32)]
pub enum SystemAct {
    Unknown = 0,
    Watch = 1,
    Cards = 2,
    Lock = 3,
    Sleep = 4,
    Restart = 5,
    ShutDown = 6,
}

/// The MAC addresses that wake this computer.
#[derive(Clone, PartialEq, prost::Message)]
pub struct NetworkCards {
    #[prost(bytes = "vec", repeated, tag = "1")]
    pub macs: Vec<Vec<u8>>,
}

/// What a system does not tell is not there. Loads are in percent, sizes in bytes and rates in bytes
/// per second.
#[derive(Clone, PartialEq, prost::Message)]
pub struct SystemState {
    #[prost(uint32, optional, tag = "1")]
    pub cpu: Option<u32>,
    #[prost(uint32, optional, tag = "2")]
    pub gpu: Option<u32>,
    #[prost(uint64, tag = "3")]
    pub memory_used: u64,
    #[prost(uint64, tag = "4")]
    pub memory_total: u64,
    #[prost(uint64, optional, tag = "5")]
    pub net_down: Option<u64>,
    #[prost(uint64, optional, tag = "6")]
    pub net_up: Option<u64>,
    #[prost(uint64, optional, tag = "7")]
    pub disk_read: Option<u64>,
    #[prost(uint64, optional, tag = "8")]
    pub disk_write: Option<u64>,
    #[prost(message, repeated, tag = "9")]
    pub temperatures: Vec<Temperature>,
    /// What of `Lock` and the rest it can do now without a password.
    #[prost(enumeration = "SystemAct", repeated, tag = "10")]
    pub can: Vec<i32>,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct Temperature {
    #[prost(enumeration = "Part", tag = "1")]
    pub part: i32,
    #[prost(sint32, tag = "2")]
    pub celsius: i32,
}

/// Where a temperature is from.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration)]
#[repr(i32)]
pub enum Part {
    Other = 0,
    Cpu = 1,
    Gpu = 2,
    Disk = 3,
}

/// The only message of a stream of a deck: one thing to do there, answered by an `Outcome`, or
/// `Watch`, answered by a `FrontProgram` at every change until either side ends the stream.
#[derive(Clone, PartialEq, prost::Message)]
pub struct DeckAsk {
    #[prost(oneof = "DeckAct", tags = "1, 2, 3, 4")]
    pub act: Option<DeckAct>,
}

#[derive(Clone, PartialEq, prost::Oneof)]
pub enum DeckAct {
    #[prost(message, tag = "1")]
    Keys(KeysTogether),
    #[prost(string, tag = "2")]
    Text(String),
    #[prost(message, tag = "3")]
    Open(OpenThere),
    #[prost(message, tag = "4")]
    Watch(()),
}

/// Go down in this order and come up in the other one.
#[derive(Clone, PartialEq, prost::Message)]
pub struct KeysTogether {
    /// USB HID, keyboard page.
    #[prost(uint32, repeated, tag = "1")]
    pub usages: Vec<u32>,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct OpenThere {
    /// A program, a file, a folder or a web address.
    #[prost(string, tag = "1")]
    pub what: String,
    /// For a program, in one line with quotes where one has spaces. Never read by a shell.
    #[prost(string, tag = "2")]
    pub arguments: String,
}

/// Which program has the focus. Never what its window says.
#[derive(Clone, PartialEq, prost::Message)]
pub struct FrontProgram {
    /// The system does not tell, and nothing follows.
    #[prost(bool, tag = "1")]
    pub unknown: bool,
    /// Empty when none has it.
    #[prost(string, tag = "2")]
    pub name: String,
}

/// First message of every connection, client to host.
#[derive(Clone, PartialEq, prost::Message)]
pub struct Hello {
    #[prost(uint32, tag = "1")]
    pub version: u32,
    #[prost(string, tag = "2")]
    pub name: String,
    #[prost(string, optional, tag = "3")]
    pub pairing_token: Option<String>,
    /// The client's SPAKE2 message, when pairing by digits.
    #[prost(bytes, optional, tag = "4")]
    pub digits_message: Option<Vec<u8>>,
    /// Random per app start: tells a restarted peer from one that dials twice.
    #[prost(uint64, tag = "5")]
    pub instance: u64,
    /// Higher than any connection the client knew when it dialed. With two live connections, both
    /// sides keep the higher one.
    #[prost(uint64, tag = "6")]
    pub generation: u64,
    #[prost(enumeration = "DeviceOs", tag = "7")]
    pub os: i32,
    #[prost(enumeration = "DeviceKind", tag = "8")]
    pub kind: i32,
    /// `PROTOCOL_MINOR`.
    #[prost(uint32, tag = "9")]
    pub minor: u32,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct Welcome {
    #[prost(string, tag = "1")]
    pub name: String,
    #[prost(uint64, tag = "2")]
    pub instance: u64,
    /// The host's side of `Confirm`, when pairing by digits.
    #[prost(bytes, optional, tag = "3")]
    pub proof: Option<Vec<u8>>,
    #[prost(enumeration = "DeviceOs", tag = "4")]
    pub os: i32,
    #[prost(enumeration = "DeviceKind", tag = "5")]
    pub kind: i32,
    /// `PROTOCOL_MINOR`.
    #[prost(uint32, tag = "6")]
    pub minor: u32,
}

/// Only for showing the device. mDNS carries the names in lowercase. `Unknown` stays
/// first: prost takes the first for values it does not know.
#[derive(
    Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration, Serialize, Deserialize,
)]
#[serde(rename_all = "lowercase")]
#[repr(i32)]
pub enum DeviceOs {
    Unknown = 0,
    Windows = 1,
    Linux = 2,
    Android = 3,
    Ios = 4,
}

/// Like `DeviceOs`.
#[derive(
    Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration, Serialize, Deserialize,
)]
#[serde(rename_all = "lowercase")]
#[repr(i32)]
pub enum DeviceKind {
    Unknown = 0,
    Computer = 1,
    Phone = 2,
    Tablet = 3,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration)]
#[repr(i32)]
pub enum RejectReason {
    Internal = 0,
    VersionMismatch = 1,
    /// Neither paired nor holding a valid pairing code.
    NotPaired = 2,
    WrongDigits = 3,
    DigitsLocked = 4,
    /// The two devices dialed each other and the other connection stays.
    Superseded = 5,
}
