//! Wire messages. Every frame on the control stream is one `Envelope`.

/// Bump when an old peer could misread a message. Peers must match exactly.
pub const PROTOCOL_VERSION: u32 = 1;

#[derive(Clone, PartialEq, prost::Message)]
pub struct Envelope {
    #[prost(oneof = "Body", tags = "1, 2, 3, 4, 5")]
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
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct Welcome {
    #[prost(string, tag = "1")]
    pub name: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, prost::Enumeration)]
#[repr(i32)]
pub enum RejectReason {
    Internal = 0,
    VersionMismatch = 1,
    /// Neither paired nor holding a valid pairing token.
    NotPaired = 2,
}
