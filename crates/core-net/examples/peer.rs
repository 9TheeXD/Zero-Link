//! Manual test: `peer host <dir>` on one machine, then on the other `peer pair <dir> <uri>` or
//! `peer digits <dir> <address> <digits>`.
use core_net::{DeviceKind, Event, Node};
use std::{env, path::Path};

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let args: Vec<String> = env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let open = |dir: &str| -> anyhow::Result<Node> {
        let node = Node::open(
            Path::new(dir),
            &format!("peer {}", args[0]),
            DeviceKind::Computer,
        )?;
        node.listen(|event| match event {
            Event::Rtt { micros, .. } => println!("RTT {micros} us"),
            event => println!("{event:?}"),
        });
        Ok(node)
    };
    // Kept alive until Ctrl-C.
    let _node = match args[..] {
        ["host", dir] => {
            let node = open(dir)?;
            let info = node.start_host().await?;
            println!("Port {}, addresses {:?}", info.port, info.addresses);
            let code = node.new_pairing_code(true)?;
            println!("{}", code.uri);
            println!("Digits {}", code.digits.unwrap_or_default());
            node
        }
        ["pair", dir, uri] => {
            let node = open(dir)?;
            println!("Paired with {}", node.pair(uri).await?.name);
            node
        }
        ["digits", dir, address, digits] => {
            let node = open(dir)?;
            let peer = node.pair_with_digits(&[address.into()], digits).await?;
            println!("Paired with {}", peer.name);
            node
        }
        _ => anyhow::bail!(
            "usage: peer host <dir> | peer pair <dir> <uri> | peer digits <dir> <address> <digits>"
        ),
    };
    std::future::pending().await
}
