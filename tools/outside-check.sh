#!/bin/bash
# Reaches a device in a home from another network, through a real router: three network namespaces and
# miniupnpd. Needs root, Linux and: iproute2 nftables miniupnpd-nftables
# Run it with `cargo` in the PATH. Nothing leaves this machine: 8.9.9.0/24 is only a made-up internet.
set -euo pipefail
cd "$(dirname "$0")/.."
test=$(cargo test -p core-net --no-run --message-format=json 2>/dev/null |
  sed -n 's/.*"executable":"\([^"]*core_net[^"]*\)".*/\1/p' | tail -1)
work=$(mktemp -d)
router=
clean() {
  [ -z "$router" ] || kill "$router" 2>/dev/null || true
  for space in zl-home zl-router zl-away; do ip netns del $space 2>/dev/null || true; done
}
trap 'clean; rm -rf "$work"' EXIT

# try <address of the router outside> <UPnP: yes|no> <NAT-PMP: yes|no> <what the app should say>
try() {
  local wan=$1 upnp=$2 natpmp=$3 state=$4
  echo "== router at $wan, UPnP $upnp, NAT-PMP $natpmp: $state"
  clean
  local space
  for space in zl-home zl-router zl-away; do
    ip netns add $space
    ip -n $space link set lo up
  done
  ip link add eth0 netns zl-home type veth peer name lan0 netns zl-router
  ip link add wan0 netns zl-router type veth peer name eth0 netns zl-away
  ip -n zl-home addr add 192.168.1.2/24 dev eth0
  ip -n zl-router addr add 192.168.1.1/24 dev lan0
  ip -n zl-router addr add "$wan/24" dev wan0
  ip -n zl-away addr add "${wan%.*}.9/32" dev eth0
  ip -n zl-home link set eth0 up
  ip -n zl-router link set lan0 up
  ip -n zl-router link set wan0 up
  ip -n zl-away link set eth0 up
  ip -n zl-away route add default dev eth0
  ip -n zl-home route add default via 192.168.1.1
  ip netns exec zl-router sh -c 'echo 1 > /proc/sys/net/ipv4/ip_forward'
  ip netns exec zl-router nft -f - <<NFT
table inet home {
  chain upnp_forward {
  }
  chain forward {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "lan0" accept
    jump upnp_forward
  }
  chain upnp_in {
    type nat hook prerouting priority -100; policy accept;
  }
  chain upnp_out {
    type nat hook postrouting priority 100; policy accept;
    oifname "wan0" masquerade
  }
}
NFT
  cat >"$work/router.conf" <<CONF
ext_ifname=wan0
listening_ip=lan0
enable_upnp=$upnp
enable_natpmp=$natpmp
secure_mode=yes
port=5000
uuid=00000000-0000-0000-0000-000000000000
upnp_table_name=home
upnp_nat_table_name=home
upnp_forward_chain=upnp_forward
upnp_nat_chain=upnp_in
upnp_nat_postrouting_chain=upnp_out
allow 1024-65535 192.168.1.0/24 1024-65535
CONF
  ip netns exec zl-router miniupnpd -d -f "$work/router.conf" >"$work/router.log" 2>&1 &
  router=$!
  sleep 1

  rm -rf "$work/devices"
  mkdir "$work/devices"
  export ZL_OUTSIDE="$work/devices" ZL_STATE=$state
  local run=(timeout 60 "$test" --ignored --exact --nocapture)
  ip netns exec zl-home "${run[@]}" tests::outside::through_a_router::home &
  local home=$!
  if [ "$state" = Open ]; then
    ip netns exec zl-away "${run[@]}" tests::outside::through_a_router::away
  fi
  wait $home
  if ip netns exec zl-router nft list chain inet home upnp_in | grep dnat; then
    echo "the router still has the port open"
    return 1
  fi
  kill "$router" 2>/dev/null || true # with nothing to do it ended by itself
  router=
}

try 8.9.9.2 yes no Open
try 8.9.9.2 no yes Open
try 100.64.9.2 yes yes Shared # a provider that lets many homes share one address
try 8.9.9.2 no no Closed
echo "== all good"
