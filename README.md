# Docker routing

```text
                          +---------------------+
                          |       device        |
                          |  anp(TUN)=10.1.1.2  |
                          +---------------------+
                                     |
                                     | anp / 10.1.1.0/24
                                     |
                          +---------------------+
                          |       router        |
                          |  anp(TUN)=10.1.1.1  |
         +----------------|  web-net=10.4.1.4   |-----------+
         |                | auth-net=10.2.1.2   |           |
         |                |  cmd-net=10.3.1.3   |           |
         |                +---------------------+           |
         |                             |                    |
         |                             |                    |
         |                             |                    |
         |                             |                    |
+---------------------+  +---------------------+  +---------------------+
|     web-service     |  |    auth-service     |  |     cmd-service     |
|   web-net=10.4.1.1  |  |  auth-net=10.2.1.1  |  |   cmd-net=10.3.1.1  |
| ports 80,8000,8080  |  |      port 4001      |  |      port 5011      |
+---------------------+  +---------------------+  +---------------------+
```

## Description

This repository models the full topology inside Docker with container names that match the diagram:

- `device`
- `router`
- `web-service`
- `auth-service`
- `cmd-service`

Both `device` and `router` create a real Linux TUN interface named `anp`. Because two TUN interfaces do not directly connect on their own, the stack uses an internal transport network plus a small relay process in each container to carry raw IP packets between the two TUN interfaces over UDP.

## Routing model

The router is not tied to a fixed device host address. It treats `anp` as the subnet `10.1.1.0/24` and routes traffic based on source interface and destination subnet.

The device side is modeled with an example address `10.1.1.2/24`, but the router policy does not depend on that specific host IP.

Subnet routing is used where possible:

- `device` reaches `10.2.1.0/24`, `10.3.1.0/24`, and `10.4.1.0/24` via gateway `10.1.1.1`
- `router` routes `10.1.1.0/24` over `anp`
- the service containers use their local router IP as gateway for the other service subnets

## Port policy

The router only forwards these TCP destinations from `device` toward the service networks:

- `web-net` on ports `80`, `8000`, `8080`
- `auth-net` on port `4001`
- `cmd-net` on port `5011`

All other forwarded traffic is dropped by the router.

To make return traffic reliable without depending on a fixed device host address, the router SNATs service-bound traffic from `anp` to its own gateway IP on each service network:

- `10.4.1.4` for `web-net`
- `10.2.1.2` for `auth-net`
- `10.3.1.3` for `cmd-net`

## Internet isolation

In the default state, `device` must not have general internet access.

That is enforced by two choices:

- the hidden `anp-transport` network is marked Docker `internal`
- `device` removes its default route on startup

As a result, `device` can only reach the explicitly routed service networks and cannot reach external hosts like `google.com` by default.

## Routing control script

`router` now includes `/usr/local/bin/apply-routing.sh`. The router runs this script on startup using `/usr/local/etc/routing.json`, which defaults to:

```json
{
  "routing": "internal",
  "subnet": ""
}
```

The script reads a JSON file with two keys:

- `routing`: `internal`, `host`, or `aux`
- `subnet`: required for `host` and `aux`, ignored for `internal`

Behavior by mode:

- `internal`: removes any previously added external route and restores the default internal policy so `device` can only reach web traffic on `web-net`
- `host`: adds a route for the configured subnet or /32 host target via the `web-net` gateway and allows the configured web TCP ports from `device` to that destination
- `aux`: adds a route for the configured subnet via `AUX_INTERFACE` and allows the configured web TCP ports from `device` to that subnet

The script is stateful. It records the previously applied mode and subnet in `/run/router-routing.state`, removes the previously added external route on the next run, flushes the managed `FORWARD` and `POSTROUTING` rules, and then applies the new mode.

Manual examples:

```bash
docker compose exec router bash -lc 'cat /usr/local/etc/routing.json'
docker compose exec router bash -lc '/usr/local/bin/apply-routing.sh /usr/local/etc/routing.json'
docker compose exec router bash -lc '/usr/local/bin/apply-routing.sh /usr/local/share/routing-config.example.json'
```

### Routing modes

- **internal** — locks the device to `web-net` so only `web-service` ports are reachable:

  ```json
  {
    "routing": "internal",
    "subnet": ""
  }
  ```

  Apply with:

  ```bash
  docker compose exec router bash -lc '/usr/local/bin/apply-routing.sh /usr/local/etc/routing.json'
  ```

- **host** — routes an explicit host or subnet through `web-net`’s gateway (example targets Docker Desktop’s host gateway):

  ```json
  {
    "routing": "host",
    "subnet": "192.168.65.254/32"
  }
  ```

  Apply with:

  ```bash
  docker compose exec router bash -lc '/usr/local/bin/apply-routing.sh /usr/local/share/routing-config.example.json'
  ```

- **aux** — sends traffic out the auxiliary interface defined by `AUX_INTERFACE` toward any external subnet:

  ```json
  {
    "routing": "aux",
    "subnet": "203.0.113.0/24"
  }
  ```

  Apply with:

  ```bash
  docker compose exec router bash -lc '/usr/local/bin/apply-routing.sh /usr/local/etc/routing.json'
  ```

After each run the script reports the active mode and prints the resulting firewall/NAT rules.

### How `apply-routing.sh` behaves

1. Reads the JSON config, validates the mode/subnet, and loads required subnet/IP environment variables.
2. Removes any previously installed external route listed in `/run/router-routing.state` so only one override is active at a time.
3. Flushes and resets the `FORWARD` and `POSTROUTING` tables, defaulting `FORWARD` to `DROP` and preserving established connections.
4. Applies the requested mode:
   - `internal`: allows the configured TCP ports from `anp` to `web-net` and SNATs them to `WEB_ROUTER_IP`.
   - `host`: installs `ip route replace <subnet> via WEB_GATEWAY_IP`, permits those ports toward `<subnet>`, and SNATs to `WEB_ROUTER_IP`.
   - `aux`: discovers the gateway/source IP for `AUX_INTERFACE`, installs the route through that interface, permits the ports, and SNATs to the aux IP.
5. Writes the new mode/subnet to `/run/router-routing.state` and echoes the current `iptables -S FORWARD` and `iptables -t nat -S POSTROUTING` output for auditing.

For Docker Desktop, `routing-config.example.json` targets the Docker host gateway at `192.168.65.254/32`. Start the host-side test server on all interfaces so Docker Desktop can reach it:

```bash
python3 -m http.server 8000 --bind 0.0.0.0
```

Then verify the routed host path from `device`:

```bash
docker compose exec device bash -lc 'curl http://192.168.65.254:8000'
```

If `host.docker.internal` resolves to a different IP in your Docker Desktop environment, check it from the router container and update the example config to that `/32` address:

```bash
docker compose exec router bash -lc 'getent hosts host.docker.internal'
```

## Container behavior

- `web-service` runs HTTP listeners on ports `80`, `8000`, and `8080`
- `auth-service` runs a simple TCP listener on port `4001`
- `cmd-service` runs a simple TCP listener on port `5011`
- all containers include `bash`, `ifconfig`, and `ping`
- `device` and `router` also include `curl`

## Run

```bash
docker compose up --build
```

## Verify

Check the TUN interfaces:

```bash
docker compose exec router bash -lc 'ip addr show anp'
docker compose exec device bash -lc 'ip addr show anp'
```

Check router forwarding and NAT policy:

```bash
docker compose exec router bash -lc 'iptables -S FORWARD'
docker compose exec router bash -lc 'iptables -t nat -S POSTROUTING'
```

Check that `device` can reach `web-service`:

```bash
docker compose exec device bash -lc 'curl http://10.4.1.1:8080'
```

Check that `device` does not have default internet access:

```bash
docker compose exec device bash -lc 'ip route'
docker compose exec device bash -lc 'ping -c 1 -W 2 google.com'
```

Check listeners:

```bash
docker compose exec web-service bash -lc 'ss -lnt'
docker compose exec auth-service bash -lc 'ss -lnt'
docker compose exec cmd-service bash -lc 'ss -lnt'
```
