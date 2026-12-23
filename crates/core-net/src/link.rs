use crate::frame::CONTROL_PRIORITY;
use quinn::{
    Connection, ConnectionError, ConnectionStats, RecvStream, SendDatagramError, SendStream,
    WriteError,
};

/// One connection to an authorized peer. If the peer reconnects, this one closes and
/// `Node::link` gives the new one.
#[derive(Clone)]
pub struct Link {
    /// The peer's fingerprint.
    pub peer: String,
    /// The peer's `PROTOCOL_MINOR`.
    pub minor: u32,
    pub(crate) connection: Connection,
}

impl Link {
    /// Opens a one-way stream. Data of a higher `priority` goes out first; pings go before all.
    /// Waits while the peer has too many of our streams open.
    pub async fn open(&self, kind: u8, priority: i32) -> Result<SendStream, WriteError> {
        start(self.connection.open_uni().await?, kind, priority).await
    }

    /// Opens a two-way stream, under the rules of `open`. The `priority` is for our half.
    pub async fn open_bi(
        &self,
        kind: u8,
        priority: i32,
    ) -> Result<(SendStream, RecvStream), WriteError> {
        let (send, recv) = self.connection.open_bi().await?;
        Ok((start(send, kind, priority).await?, recv))
    }

    /// Sends at most 1 KiB that may get lost or overtaken, ahead of what all streams have waiting.
    /// While the link is full, new packets push out the oldest unsent ones.
    pub fn send_packet(&self, kind: u8, data: &[u8]) -> Result<(), SendDatagramError> {
        let packet = [&[kind], data].concat();
        self.connection.send_datagram(packet.into())
    }

    /// Round trip, congestion window, losses and more.
    pub fn stats(&self) -> ConnectionStats {
        self.connection.stats()
    }

    /// Completes when this connection is over, for whatever reason.
    pub async fn closed(&self) -> ConnectionError {
        self.connection.closed().await
    }
}

async fn start(mut stream: SendStream, kind: u8, priority: i32) -> Result<SendStream, WriteError> {
    let _ = stream.set_priority(priority.min(CONTROL_PRIORITY - 1));
    stream.write_all(&[kind]).await?;
    Ok(stream)
}
