//! Manual test: `peer host <dir>` on one machine, `peer pair <dir> <uri>` on the other.
use core_net::{Event, Node};
use std::{env, path::Path};

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let args: Vec<String> = env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let open = |dir: &str| -> anyhow::Result<Node> {
        let node = Node::open(Path::new(dir), &format!("peer {}", args[0]))?;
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
            println!("{}", node.new_pairing_uri()?);
            node
        }
        ["pair", dir, uri] => {
            let node = open(dir)?;
            println!("Paired with {}", node.pair(uri).await?.name);
            node
        }
        _ => anyhow::bail!("usage: peer host <dir> | peer pair <dir> <uri>"),
    };
    std::future::pending().await
}
