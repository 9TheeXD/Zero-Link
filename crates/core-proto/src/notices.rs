//! Notifications of one device on another.

/// First message of a two-way stream. Without `id` the answer is a `NoticeChange` for all that is
/// there, then for every change until one side ends the stream. With it, one byte: 1 when it was done.
#[derive(Clone, PartialEq, prost::Message)]
pub struct NoticeAsk {
    #[prost(fixed64, tag = "1")]
    pub id: u64,
    /// Goes where the notification takes an answer. Without it the notification is dismissed.
    #[prost(string, optional, tag = "2")]
    pub answer: Option<String>,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct NoticeChange {
    /// New, or in place of the one with the same `id`.
    #[prost(message, optional, tag = "1")]
    pub shown: Option<Notice>,
    /// The `id` of one that is not there any more.
    #[prost(fixed64, tag = "2")]
    pub gone: u64,
}

#[derive(Clone, PartialEq, prost::Message)]
pub struct Notice {
    /// Never 0. The same each time the same notification is told.
    #[prost(fixed64, tag = "1")]
    pub id: u64,
    /// The name of the app.
    #[prost(string, tag = "2")]
    pub app: String,
    #[prost(string, tag = "3")]
    pub title: String,
    #[prost(string, tag = "4")]
    pub text: String,
    /// Milliseconds since 1970.
    #[prost(uint64, tag = "5")]
    pub time: u64,
    /// A small PNG, or empty.
    #[prost(bytes = "vec", tag = "6")]
    pub icon: Vec<u8>,
    #[prost(bool, tag = "7")]
    pub can_answer: bool,
    #[prost(bool, tag = "8")]
    pub can_dismiss: bool,
    /// It is new enough and loud enough to call its owner.
    #[prost(bool, tag = "9")]
    pub alert: bool,
}
