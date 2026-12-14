#!/usr/bin/env python3
"""The other side of bin/rune-protocol-check interop net: Python's socket
module, an implementation of its own, against lib/net. It echoes a large
stream through the SML server and half-closes, checking every byte and the
count after the end; sends datagrams to the UDP port and checks each answer;
and runs a TCP server that the SML side connects to, answering its line.

  peer.py PORTFILE"""
import os
import socket
import sys
import threading
import time


def main():
    path = sys.argv[1]
    for _ in range(200):
        if os.path.exists(path):
            break
        time.sleep(0.05)
    echo_port, udp_port, control_port = (int(p) for p in open(path).read().split())

    # a stream, written while it is read, then half-closed
    data = bytes((i * 31) % 256 for i in range(3 * 1024 * 1024 + 17))
    s = socket.create_connection(("127.0.0.1", echo_port), timeout=20)
    got = bytearray()

    def reader():
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            got.extend(chunk)

    t = threading.Thread(target=reader)
    t.start()
    s.sendall(data)
    s.shutdown(socket.SHUT_WR)
    t.join(20)
    s.close()
    tail = b"bytes %d" % len(data)
    assert bytes(got[:len(data)]) == data, "the echo differs"
    assert bytes(got[len(data):]) == tail, "the count: %r" % bytes(got[len(data):])
    print("peer: echoed %d bytes and the count" % len(data))

    # datagrams, each answered reversed
    u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    u.settimeout(5)
    for word in [b"hello", b"datagram", b"x" * 1400]:
        u.sendto(word, ("127.0.0.1", udp_port))
        answer, _ = u.recvfrom(4096)
        assert answer == word[::-1], "the datagram %r" % answer
    print("peer: three datagrams answered")

    # a server SML connects to
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.bind(("127.0.0.1", 0))
    srv.listen(1)
    srv.settimeout(10)
    c = socket.create_connection(("127.0.0.1", control_port), timeout=10)
    c.sendall(b"%d" % srv.getsockname()[1])
    conn, _ = srv.accept()
    conn.settimeout(10)
    heard = b""
    while True:
        chunk = conn.recv(1024)
        if not chunk:
            break
        heard += chunk
    assert heard == b"hello from SML", "SML said %r" % heard
    conn.sendall(b"hello from Python\n")
    conn.close()
    c.close()
    srv.close()
    print("peer: the SML client was answered")

    time.sleep(0.2)
    u.sendto(b"quit", ("127.0.0.1", udp_port))
    u.close()


main()
