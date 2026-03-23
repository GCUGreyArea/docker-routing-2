#!/bin/bash
set -euo pipefail

CONFIG_PATH="${1:-/usr/local/etc/routing.json}"
STATE_FILE="/run/router-routing.state"

if [[ ! -f "$CONFIG_PATH" ]]; then
  echo "config file not found: $CONFIG_PATH" >&2
  exit 1
fi

readarray -t CONFIG_VALUES < <(
  python3 - "$CONFIG_PATH" <<'PY'
import ipaddress
import json
import sys

path = sys.argv[1]
with open(path, 'r', encoding='utf-8') as fh:
    cfg = json.load(fh)

routing = cfg.get('routing')
subnet = cfg.get('subnet', '')
if routing not in {'internal', 'host', 'aux'}:
    raise SystemExit('routing must be one of: internal, host, aux')

if routing == 'internal':
    subnet = ''
else:
    if not subnet:
        raise SystemExit('subnet is required for host and aux routing')
    try:
        subnet = str(ipaddress.ip_network(subnet, strict=False))
    except ValueError as exc:
        raise SystemExit(f'invalid subnet: {exc}')

print(routing)
print(subnet)
PY
)

ROUTING_MODE="${CONFIG_VALUES[0]}"
TARGET_SUBNET="${CONFIG_VALUES[1]}"

ANP_SUBNET="${ANP_SUBNET:?ANP_SUBNET is required}"
WEB_SUBNET="${WEB_SUBNET:?WEB_SUBNET is required}"
AUTH_SUBNET="${AUTH_SUBNET:?AUTH_SUBNET is required}"
CMD_SUBNET="${CMD_SUBNET:?CMD_SUBNET is required}"
WEB_ROUTER_IP="${WEB_ROUTER_IP:?WEB_ROUTER_IP is required}"
WEB_GATEWAY_IP="${WEB_GATEWAY_IP:?WEB_GATEWAY_IP is required}"
AUTH_ROUTER_IP="${AUTH_ROUTER_IP:?AUTH_ROUTER_IP is required}"
CMD_ROUTER_IP="${CMD_ROUTER_IP:?CMD_ROUTER_IP is required}"
WEB_TCP_PORTS="${WEB_TCP_PORTS:-80,443,8000,8080}"
AUX_INTERFACE="${AUX_INTERFACE:-}"
AUX_GATEWAY_IP="${AUX_GATEWAY_IP:-}"
AUX_SNAT_IP="${AUX_SNAT_IP:-}"

cleanup_previous_route() {
  local previous_mode=""
  local previous_subnet=""

  if [[ -f "$STATE_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$STATE_FILE"
    previous_mode="${PREVIOUS_MODE:-}"
    previous_subnet="${PREVIOUS_SUBNET:-}"
  fi

  if [[ -n "$previous_subnet" && "$previous_mode" != "internal" ]]; then
    ip route del "$previous_subnet" >/dev/null 2>&1 || true
  fi
}

reset_policy() {
  iptables -F FORWARD
  iptables -t nat -F POSTROUTING
  iptables -P FORWARD DROP
  iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
}

apply_internal() {
  iptables -A FORWARD -i anp -d "$WEB_SUBNET" -p tcp -m multiport --dports "$WEB_TCP_PORTS" -j ACCEPT
  iptables -t nat -A POSTROUTING -s "$ANP_SUBNET" -d "$WEB_SUBNET" -p tcp -m multiport --dports "$WEB_TCP_PORTS" -j SNAT --to-source "$WEB_ROUTER_IP"
}

apply_host() {
  ip route replace "$TARGET_SUBNET" via "$WEB_GATEWAY_IP"
  iptables -A FORWARD -i anp -d "$TARGET_SUBNET" -p tcp -m multiport --dports "$WEB_TCP_PORTS" -j ACCEPT
  iptables -t nat -A POSTROUTING -s "$ANP_SUBNET" -d "$TARGET_SUBNET" -p tcp -m multiport --dports "$WEB_TCP_PORTS" -j SNAT --to-source "$WEB_ROUTER_IP"
}

apply_aux() {
  if [[ -z "$AUX_INTERFACE" ]]; then
    echo 'AUX_INTERFACE is required for aux routing' >&2
    exit 1
  fi

  local gateway_ip="$AUX_GATEWAY_IP"
  if [[ -z "$gateway_ip" ]]; then
    gateway_ip="$(ip route show default dev "$AUX_INTERFACE" | awk '/default/ {print $3; exit}')"
  fi
  if [[ -z "$gateway_ip" ]]; then
    echo "could not determine gateway for AUX_INTERFACE=$AUX_INTERFACE" >&2
    exit 1
  fi

  local snat_ip="$AUX_SNAT_IP"
  if [[ -z "$snat_ip" ]]; then
    snat_ip="$(ip -4 -o addr show dev "$AUX_INTERFACE" | awk 'NR==1 {split($4, a, "/"); print a[1]}')"
  fi
  if [[ -z "$snat_ip" ]]; then
    echo "could not determine source IP for AUX_INTERFACE=$AUX_INTERFACE" >&2
    exit 1
  fi

  ip route replace "$TARGET_SUBNET" via "$gateway_ip" dev "$AUX_INTERFACE"
  iptables -A FORWARD -i anp -o "$AUX_INTERFACE" -d "$TARGET_SUBNET" -p tcp -m multiport --dports "$WEB_TCP_PORTS" -j ACCEPT
  iptables -t nat -A POSTROUTING -s "$ANP_SUBNET" -d "$TARGET_SUBNET" -o "$AUX_INTERFACE" -p tcp -m multiport --dports "$WEB_TCP_PORTS" -j SNAT --to-source "$snat_ip"
}

cleanup_previous_route
reset_policy

case "$ROUTING_MODE" in
  internal)
    apply_internal
    ;;
  host)
    apply_host
    ;;
  aux)
    apply_aux
    ;;
  *)
    echo "unsupported routing mode: $ROUTING_MODE" >&2
    exit 1
    ;;
esac

cat > "$STATE_FILE" <<STATE
PREVIOUS_MODE=$ROUTING_MODE
PREVIOUS_SUBNET=$TARGET_SUBNET
STATE

echo "applied routing mode: $ROUTING_MODE"
if [[ -n "$TARGET_SUBNET" ]]; then
  echo "target subnet: $TARGET_SUBNET"
fi
iptables -S FORWARD
iptables -t nat -S POSTROUTING
