//! Ways to reach a server: straight, through a proxy, or through another server.
use crate::client::Client;
use crate::messages::*;
use anyhow::{Error, Result, anyhow, ensure};
use futures_util::{StreamExt, stream::FuturesUnordered};
use serde::{Deserialize, Serialize};
use std::io::ErrorKind;
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr};
use std::time::Duration;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio::net::{TcpStream, lookup_host};
use tokio::time::{sleep, timeout};

/// How long one address may stay silent before the next one is tried beside it.
const STAGGER: Duration = Duration::from_millis(250);
const CONNECT: Duration = Duration::from_secs(8);

#[derive(Clone, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct Address {
    pub host: String,
    pub port: u16,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum ProxyKind {
    Socks5,
    Http,
}

// shortcut: proxies that ask for a name and password are not supported, add them when one is met.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Proxy {
    pub kind: ProxyKind,
    pub address: Address,
}

pub trait Stream: AsyncRead + AsyncWrite + Unpin + Send {}
impl<S: AsyncRead + AsyncWrite + Unpin + Send> Stream for S {}
/// Any connection an SSH session can run over.
pub type Pipe = Box<dyn Stream>;

#[derive(Clone, Copy)]
pub enum Via<'a> {
    Direct,
    Proxy(&'a Proxy),
    Jump(&'a Client),
}

/// Starts the attempts one after the other, each a moment after the one before or at once when
/// that has failed. The first success wins. An error that `is_final` ends the race too.
pub async fn race<T, F: Future<Output = Result<T>>>(
    attempts: impl IntoIterator<Item = F>,
    is_final: impl Fn(&Error) -> bool,
) -> Result<T> {
    let mut attempts = attempts.into_iter();
    let mut running = FuturesUnordered::new();
    let mut failure: Option<Error> = None;
    running.extend(attempts.next());
    loop {
        tokio::select! {
            result = running.next() => match result {
                Some(Ok(winner)) => return Ok(winner),
                Some(Err(e)) => {
                    // A changed key matters more than another address that is only unreachable.
                    if is_final(&e) {
                        return Err(e);
                    }
                    if !failure.as_ref().is_some_and(|f| is(f, HOST_CHANGED)) {
                        failure = Some(e);
                    }
                    running.extend(attempts.next());
                }
                None => return Err(failure.unwrap_or_else(|| anyhow!(NO_ADDRESS))),
            },
            () = sleep(STAGGER) => running.extend(attempts.next()),
        }
    }
}

pub async fn reach(via: Via<'_>, to: &Address) -> Result<Pipe> {
    let bad = |c: char| c.is_whitespace() || c.is_control();
    ensure!(!to.host.is_empty() && !to.host.contains(bad), NO_ADDRESS);
    match via {
        Via::Direct => Ok(Box::new(dial(to).await?)),
        Via::Proxy(proxy) => {
            let mut tcp = dial(&proxy.address).await?;
            let greet = async {
                match proxy.kind {
                    ProxyKind::Socks5 => socks5(&mut tcp, to).await,
                    ProxyKind::Http => http_connect(&mut tcp, to).await,
                }
            };
            let result = timeout(CONNECT * 2, greet).await;
            result
                .map_err(|_| anyhow!(NO_ANSWER))?
                .map_err(|e| detailed(PROXY_REFUSED, e))?;
            Ok(Box::new(tcp))
        }
        Via::Jump(client) => {
            let open = timeout(CONNECT * 2, client.reach(&to.host, to.port)).await;
            Ok(Box::new(open.map_err(|_| detailed(NO_ANSWER, &to.host))??))
        }
    }
}

async fn dial(to: &Address) -> Result<TcpStream> {
    let found = lookup_host((&*to.host, to.port)).await;
    let found = found.map_err(|e| detailed(NO_ADDRESS, format!("{}: {e}", to.host)))?;
    let connect = |address: SocketAddr| async move {
        match timeout(CONNECT, TcpStream::connect(address)).await {
            Ok(Ok(tcp)) => {
                let _ = tcp.set_nodelay(true);
                Ok(tcp)
            }
            Ok(Err(e)) if e.kind() == ErrorKind::ConnectionRefused => {
                Err(detailed(NOT_LISTENING, address))
            }
            Ok(Err(e)) => Err(detailed(CANNOT_CONNECT, format!("{address}: {e}"))),
            Err(_) => Err(detailed(NO_ANSWER, address)),
        }
    };
    race(found.map(connect), |_| false).await
}

/// Asks a SOCKS5 proxy. It resolves the name, which may exist only on its side.
async fn socks5(tcp: &mut TcpStream, to: &Address) -> Result<()> {
    tcp.write_all(&[5, 1, 0]).await?; // version 5, one method: no login
    let mut answer = [0; 2];
    tcp.read_exact(&mut answer).await?;
    ensure!(answer == [5, 0], "it asks for a login");
    let mut request = vec![5, 1, 0]; // connect
    match to.host.parse() {
        Ok(IpAddr::V4(ip)) => request.extend([&[1][..], &ip.octets()].concat()),
        Ok(IpAddr::V6(ip)) => request.extend([&[4][..], &ip.octets()].concat()),
        Err(_) => {
            request.extend([3, u8::try_from(to.host.len())?]);
            request.extend(to.host.as_bytes());
        }
    }
    request.extend(to.port.to_be_bytes());
    tcp.write_all(&request).await?;
    let mut head = [0; 4];
    tcp.read_exact(&mut head).await?;
    ensure!(head[..2] == [5, 0], "SOCKS5 error {}", head[1]);
    socks5_address(tcp, head[3]).await.map(drop)
}

/// Reads the address that ends both the requests and the answers of SOCKS5.
async fn socks5_address(tcp: &mut TcpStream, kind: u8) -> Result<Address> {
    let host = match kind {
        1 => Ipv4Addr::from_bits(tcp.read_u32().await?).to_string(),
        4 => Ipv6Addr::from_bits(tcp.read_u128().await?).to_string(),
        3 => {
            let mut name = vec![0; tcp.read_u8().await?.into()];
            tcp.read_exact(&mut name).await?;
            String::from_utf8(name)?
        }
        _ => return Err(anyhow!("SOCKS5 address of kind {kind}")),
    };
    Ok(Address {
        host,
        port: tcp.read_u16().await?,
    })
}

/// The other side of SOCKS5, for a forwarded port: finds out where a program wants to go.
pub async fn socks5_accept(tcp: &mut TcpStream) -> Result<Address> {
    let mut head = [0; 2];
    tcp.read_exact(&mut head).await?;
    ensure!(head[0] == 5, "not SOCKS5");
    let mut methods = vec![0; head[1].into()];
    tcp.read_exact(&mut methods).await?;
    ensure!(methods.contains(&0), "it wants to log in");
    tcp.write_all(&[5, 0]).await?;
    let mut request = [0; 4];
    tcp.read_exact(&mut request).await?;
    if request[1] != 1 {
        socks5_answer(tcp, 7).await?; // only connecting is known here
        return Err(anyhow!("SOCKS5 command {}", request[1]));
    }
    socks5_address(tcp, request[3]).await
}

pub async fn socks5_answer(tcp: &mut TcpStream, code: u8) -> std::io::Result<()> {
    tcp.write_all(&[5, code, 0, 1, 0, 0, 0, 0, 0, 0]).await
}

async fn http_connect(tcp: &mut TcpStream, to: &Address) -> Result<()> {
    let host = if to.host.contains(':') {
        format!("[{}]", to.host)
    } else {
        to.host.clone()
    };
    let target = format!("{host}:{}", to.port);
    let request = format!("CONNECT {target} HTTP/1.1\r\nHost: {target}\r\n\r\n");
    tcp.write_all(request.as_bytes()).await?;
    // One byte at a time: what follows the answer is already SSH.
    let mut head = vec![];
    while !head.ends_with(b"\r\n\r\n") {
        ensure!(head.len() < 16 << 10, "too long an answer");
        head.push(tcp.read_u8().await?);
    }
    let line = String::from_utf8_lossy(&head);
    let line = line.lines().next().unwrap_or_default();
    let accepted = line.starts_with("HTTP/1.")
        && line
            .split(' ')
            .nth(1)
            .is_some_and(|code| code.starts_with('2'));
    ensure!(accepted, "{line}");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test(start_paused = true)]
    async fn the_first_success_wins_and_nobody_waits_for_a_silent_one() {
        let attempt = |delay: u64, result: Result<u32, &'static str>| async move {
            sleep(Duration::from_millis(delay)).await;
            result.map_err(|e| anyhow!(e))
        };
        let run = |attempts: Vec<(u64, Result<u32, &'static str>)>| async move {
            let start = tokio::time::Instant::now();
            let attempts = attempts
                .into_iter()
                .map(|(delay, result)| attempt(delay, result));
            let result = race(attempts, |e| is(e, UNKNOWN_HOST)).await;
            (
                result.map_err(|e| e.to_string()),
                start.elapsed().as_millis(),
            )
        };
        assert_eq!(run(vec![(9000, Ok(1)), (100, Ok(2))]).await, (Ok(2), 350));
        assert_eq!(run(vec![(300, Ok(1)), (100, Ok(2))]).await, (Ok(1), 300)); // the preferred one
        assert_eq!(
            run(vec![(10, Err(NO_ANSWER)), (10, Ok(2))]).await,
            (Ok(2), 20)
        );
        let changed = vec![(10, Err(HOST_CHANGED)), (10, Err(NO_ANSWER))];
        assert_eq!(run(changed).await.0, Err(HOST_CHANGED.into()));
        let unknown = vec![(10, Err(UNKNOWN_HOST)), (10, Ok(2))];
        assert_eq!(run(unknown).await.0, Err(UNKNOWN_HOST.into()));
        assert_eq!(run(vec![]).await.0, Err(NO_ADDRESS.into()));
    }
}
