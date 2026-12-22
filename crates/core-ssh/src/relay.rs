use std::io;
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt, BufReader, copy_buf, split};
use tokio::net::TcpStream;
use tokio::time::timeout;

/// How long one consumer may take nothing before it is given up. Shorter than the keepalives.
// shortcut: russh stops reading the whole connection while one channel is full, so a stalled
// consumer freezes the others until then; drop this once russh opens its window as data is taken.
pub const STALL: Duration = Duration::from_secs(20);

/// Copies both ways between a forwarded TCP connection and its SSH channel.
pub async fn relay(mut tcp: TcpStream, channel: impl AsyncRead + AsyncWrite) -> io::Result<()> {
    let (tcp_read, mut tcp_write) = tcp.split();
    let (mut ssh_read, mut ssh_write) = split(channel);
    let out = async {
        copy_buf(
            &mut BufReader::with_capacity(32 << 10, tcp_read),
            &mut ssh_write,
        )
        .await?;
        ssh_write.shutdown().await
    };
    let back = async {
        let mut buffer = vec![0; 32 << 10];
        loop {
            let n = ssh_read.read(&mut buffer).await?;
            if n == 0 {
                return tcp_write.shutdown().await;
            }
            timeout(STALL, tcp_write.write_all(&buffer[..n])).await??;
        }
    };
    tokio::try_join!(out, back).map(drop)
}
