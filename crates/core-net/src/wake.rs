//! Wake-on-LAN.
use crate::messages::NO_NETWORK;
use anyhow::{Result, anyhow, ensure};
use if_addrs::IfAddr;
use std::net::{Ipv4Addr, UdpSocket};

/// Discard, which nothing listens to: the network card looks for the bytes, not the port.
const PORT: u16 = 9;

/// Fails only when nothing went out on any network.
pub fn wake(cards: &[[u8; 6]]) -> Result<()> {
    ensure!(!cards.is_empty(), "Its network cards are not known");
    let mut sent = false;
    let mut failed = anyhow!(NO_NETWORK);
    for interface in if_addrs::get_if_addrs()? {
        let IfAddr::V4(network) = interface.addr else {
            continue;
        };
        if network.is_loopback() {
            continue;
        }
        for to in [network.broadcast, Some(Ipv4Addr::BROADCAST)] {
            match to.map(|to| send(network.ip, to, PORT, cards)) {
                Some(Ok(())) => sent = true,
                Some(Err(e)) => failed = e.into(),
                None => {}
            }
        }
    }
    if sent { Ok(()) } else { Err(failed) }
}

/// `from` is the address on that network, or all would go out on the default one.
fn send(from: Ipv4Addr, to: Ipv4Addr, port: u16, cards: &[[u8; 6]]) -> std::io::Result<()> {
    let socket = UdpSocket::bind((from, 0))?;
    socket.set_broadcast(true)?;
    for card in cards {
        socket.send_to(&[&[0xff; 6][..], &card.repeat(16)].concat(), (to, port))?;
    }
    Ok(())
}

#[test]
fn the_magic_packet() {
    let sleeper = UdpSocket::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
    let port = sleeper.local_addr().unwrap().port();
    let card = [2, 4, 6, 8, 10, 12];
    send(Ipv4Addr::LOCALHOST, Ipv4Addr::LOCALHOST, port, &[card]).unwrap();
    let mut packet = [0; 200];
    assert_eq!(sleeper.recv(&mut packet).unwrap(), 102);
    assert_eq!(packet[..6], [0xff; 6]);
    assert!(packet[6..102].chunks(6).all(|mac| mac == card));
}
