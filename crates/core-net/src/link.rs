use crate::frame::CONTROL_PRIORITY;
use quinn::{Connection, ConnectionError, ConnectionStats, SendStream, WriteError};

/// One connection to an authorized peer. If the peer reconnects, this one closes and
/// `Node::link` gives the new one.
#[derive(Clone)]
pub struct Link {
    /// The peer's fingerprint.
    pub peer: String,
    pub(crate) connection: Connection,
}

impl Link {
    /// Opens a one-way stream. Data of a higher `priority` goes out first; pings go before all.
    /// Waits while the peer has too many of our streams open.
    pub async fn open(&self, kind: u8, priority: i32) -> Result<SendStream, WriteError> {
        let mut stream = self.connection.open_uni().await?;
        let _ = stream.set_priority(priority.min(CONTROL_PRIORITY - 1));
        stream.write_all(&[kind]).await?;
        Ok(stream)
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
