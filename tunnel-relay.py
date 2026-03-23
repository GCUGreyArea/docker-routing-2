#!/usr/bin/env python3
import argparse
import fcntl
import os
import select
import socket
import struct

TUNSETIFF = 0x400454CA
IFF_TUN = 0x0001
IFF_NO_PI = 0x1000


def open_tun(name: str) -> int:
    fd = os.open('/dev/net/tun', os.O_RDWR)
    ifreq = struct.pack('16sH', name.encode('ascii'), IFF_TUN | IFF_NO_PI)
    fcntl.ioctl(fd, TUNSETIFF, ifreq)
    return fd


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument('--name', required=True)
    parser.add_argument('--bind-ip', required=True)
    parser.add_argument('--peer-ip', required=True)
    parser.add_argument('--port', type=int, required=True)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    tun_fd = open_tun(args.name)

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.bind((args.bind_ip, args.port))
    peer = (args.peer_ip, args.port)

    while True:
        readable, _, _ = select.select([tun_fd, sock], [], [])

        if tun_fd in readable:
            packet = os.read(tun_fd, 65535)
            if packet:
                sock.sendto(packet, peer)

        if sock in readable:
            packet, _ = sock.recvfrom(65535)
            if packet:
                os.write(tun_fd, packet)


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit(0)
