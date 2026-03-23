#!/bin/sh
set -eu

DEVICE_LOCAL_CIDR="${DEVICE_LOCAL_CIDR:-10.1.1.2/24}"
DEVICE_GATEWAY_IP="${DEVICE_GATEWAY_IP:-10.1.1.1}"
RELAY_BIND_IP="${RELAY_BIND_IP:-172.31.255.2}"
RELAY_PEER_IP="${RELAY_PEER_IP:-172.31.255.1}"
RELAY_PORT="${RELAY_PORT:-7000}"

ip route del default || true
ip tuntap add dev anp mode tun
ip addr add "${DEVICE_LOCAL_CIDR}" dev anp
ip link set anp up
ip route replace 10.1.1.0/24 dev anp
ip route replace default via "$DEVICE_GATEWAY_IP" dev anp

echo "device is ready"
ip -4 -brief addr show
ip route show

exec python3 /usr/local/bin/tunnel-relay.py --name anp --bind-ip "${RELAY_BIND_IP}" --peer-ip "${RELAY_PEER_IP}" --port "${RELAY_PORT}"
