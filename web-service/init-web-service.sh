#!/bin/sh
set -eu

SERVICE_NAME="${SERVICE_NAME:-web-service}"
SERVICE_PORTS="${SERVICE_PORTS:-80 8000 8080}"
SERVICE_BODY="${SERVICE_BODY:-}"
ROUTER_IP="${ROUTER_IP:-}"
ROUTE_SUBNETS="${ROUTE_SUBNETS:-}"

if [ -n "$ROUTER_IP" ] && [ -n "$ROUTE_SUBNETS" ]; then
  for subnet in $ROUTE_SUBNETS; do
    ip route replace "$subnet" via "$ROUTER_IP"
  done
fi

mkdir -p /srv/http

cat > /srv/http/index.html <<HTML
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>${SERVICE_NAME}</title>
</head>
<body>
  <h1>${SERVICE_NAME}</h1>
  <p>${SERVICE_BODY}</p>
  <pre>$(ip -4 -brief addr show)

$(ip route)</pre>
</body>
</html>
HTML

set -- $SERVICE_PORTS
first_port="$1"
shift || true

for port in "$@"; do
  httpd -p "$port" -h /srv/http
done

exec httpd -f -p "$first_port" -h /srv/http
