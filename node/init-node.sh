#!/bin/sh
set -eu

SERVICE_NAME="${SERVICE_NAME:-node}"
SERVICE_PORT="${SERVICE_PORT:-}"
ROUTER_IP="${ROUTER_IP:-}"
ROUTE_SUBNETS="${ROUTE_SUBNETS:-}"

if [ -n "$ROUTER_IP" ] && [ -n "$ROUTE_SUBNETS" ]; then
  for subnet in $ROUTE_SUBNETS; do
    ip route replace "$subnet" via "$ROUTER_IP"
  done
fi

if [ -n "$SERVICE_PORT" ]; then
  echo "$SERVICE_NAME is listening on TCP port $SERVICE_PORT"
  echo "$SERVICE_NAME is ready"
  ip -4 -brief addr show
  ip route show

  while true; do
    printf '%s\n' "$SERVICE_NAME" | nc -l -p "$SERVICE_PORT" -q 1
  done
fi

echo "$SERVICE_NAME is ready"
ip -4 -brief addr show
ip route show

exec tail -f /dev/null
