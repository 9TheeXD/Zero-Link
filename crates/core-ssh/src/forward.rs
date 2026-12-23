//! Local ports that lead through a connection, whichever is the current one.
use crate::client::Client;
use crate::dial::{Address, socks5_accept, socks5_answer};
use crate::messages::*;
use crate::relay::relay;
use anyhow::{Result, anyhow};
use std::net::Ipv4Addr;
use std::sync::Arc;
use std::time::Duration;
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::watch;
use tokio::task::{AbortHandle, JoinSet};
use tokio::time::{sleep, timeout};

/// How long a program that connects waits for a connection that is just being restored.
const PATIENCE: Duration = Duration::from_secs(20);

pub type Current = watch::Receiver<Option<Arc<Client>>>;

/// A local port that leads through the connection. Dropping it closes the port.
pub struct Forward {
    pub port: u16,
    task: AbortHandle,
}

impl Drop for Forward {
    fn drop(&mut self) {
        self.task.abort();
    }
}

/// Listens on 127.0.0.1 and leads every connection to `to` as seen from the server, or as a SOCKS5
/// proxy if that is `None`. `prefer` is the port to use if it is free, 0 for any.
pub async fn listen(prefer: u16, to: Option<Address>, client: Current) -> Result<Forward> {
    let listener = match TcpListener::bind((Ipv4Addr::LOCALHOST, prefer)).await {
        Err(_) => TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).await,
        listener => listener,
    };
    let listener = listener.map_err(|e| detailed(CANNOT_LISTEN, e))?;
    let port = listener.local_addr()?.port();
    let task = tokio::spawn(async move {
        let mut links = JoinSet::new();
        loop {
            while links.try_join_next().is_some() {}
            let Ok((tcp, _)) = listener.accept().await else {
                sleep(Duration::from_millis(100)).await; // out of file descriptors
                continue;
            };
            let (client, to) = (client.clone(), to.clone());
            links.spawn(async move { drop(lead(tcp, to, client).await) });
        }
    });
    Ok(Forward {
        port,
        task: task.abort_handle(),
    })
}

async fn lead(mut tcp: TcpStream, to: Option<Address>, mut client: Current) -> Result<()> {
    let _ = tcp.set_nodelay(true);
    let socks = to.is_none();
    let to = match to {
        Some(to) => to,
        None => timeout(PATIENCE, socks5_accept(&mut tcp)).await??,
    };
    let reach = async {
        loop {
            let open = |c: &Option<Arc<Client>>| c.as_ref().is_some_and(|c| !c.is_closed());
            let client = client.wait_for(open).await?.clone();
            // Held only until here: an old connection must not live on because of this one.
            let client = client.ok_or_else(|| anyhow!(CLOSED))?;
            match client.reach(&to.host, to.port).await {
                // Lost just now, so the next connection may do it.
                Err(e) if is(&e, CLOSED) => sleep(Duration::from_millis(50)).await,
                channel => return channel,
            }
        }
    };
    let channel = timeout(PATIENCE, reach)
        .await
        .unwrap_or_else(|_| Err(anyhow!(CLOSED)));
    if socks {
        socks5_answer(&mut tcp, if channel.is_ok() { 0 } else { 5 }).await?;
    }
    Ok(relay(tcp, channel?).await?)
}
