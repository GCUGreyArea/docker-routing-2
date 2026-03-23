#!/bin/sh
set -eu

ANP_LOCAL_CIDR="${ANP_LOCAL_CIDR:-10.1.1.1/24}"
ANP_SUBNET="${ANP_SUBNET:-10.1.1.0/24}"
RELAY_BIND_IP="${RELAY_BIND_IP:-172.31.255.1}"
RELAY_PEER_IP="${RELAY_PEER_IP:-172.31.255.2}"
RELAY_PORT="${RELAY_PORT:-7000}"
DEFAULT_ROUTING_CONFIG="${DEFAULT_ROUTING_CONFIG:-/usr/local/etc/routing.json}"

ip tuntap add dev anp mode tun
ip addr add "${ANP_LOCAL_CIDR}" dev anp
ip link set anp up
ip route replace "${ANP_SUBNET}" dev anp

/usr/local/bin/apply-routing.sh "$DEFAULT_ROUTING_CONFIG"

echo "router is ready"
ip -4 -brief addr show
ip route show
iptables -S FORWARD
iptables -t nat -S POSTROUTING

exec python3 /usr/local/bin/tunnel-relay.py --name anp --bind-ip "${RELAY_BIND_IP}" --peer-ip "${RELAY_PEER_IP}" --port "${RELAY_PORT}"
