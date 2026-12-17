#!/usr/bin/env python3
"""Write tests/lib/net/addr/vectors.txt, the differential vectors of
lib/net/addr (docs/plans/lib/net.md, E7), which tests/lib/net/addr/vectors.sml
reads, so that no test needs Python.

The oracles are Python's ipaddress module (text, prefixes, ranges and
aggregation) and the C library's inet_pton and inet_ntop (text), through
the socket module; every vector is checked against both where both answer.
Python 3.12's ipaddress never writes an IPv6 address in mixed notation, so
the text written here is RFC 5952's with the dotted tail that inet_ntop
writes (an IPv4-compatible or IPv4-mapped address), and is asserted to be
inet_ntop's. Classification is not taken from Python: its is_private and
is_global changed in its 2024 releases, and the IANA registries are the
authority (tests/lib/net/addr/registry.sml).

Usage: python3 tests/lib/net/addr/gen_vectors.py > tests/lib/net/addr/vectors.txt
"""

import ipaddress
import random
import socket
import sys

rng = random.Random(20261213)
out = []


def emit(*fields):
    out.append(" ".join(str(f) for f in fields))


def groups6(a):
    n = int(a)
    return [(n >> (112 - 16 * i)) & 0xFFFF for i in range(8)]


def mixed_tail(g):
    """inet_ntop's dotted tail: an IPv4-compatible or IPv4-mapped address."""
    return (g[:6] == [0] * 6 and g[6] != 0) or (g[:5] == [0] * 5 and g[5] == 0xFFFF)


def canonical(a):
    if a.version == 4:
        text = str(a)
        assert socket.inet_ntop(socket.AF_INET, a.packed) == text
        return text
    g = groups6(a)
    if mixed_tail(g):
        quad = str(ipaddress.IPv4Address(int(a) & 0xFFFFFFFF))
        text = ("::ffff:" if g[5] == 0xFFFF else "::") + quad
    else:
        text = str(a)
    assert socket.inet_ntop(socket.AF_INET6, a.packed) == text, (text, socket.inet_ntop(socket.AF_INET6, a.packed))
    return text


def ptext(n):
    """A prefix as IpPrefix.toString writes it: its address's canonical text."""
    return canonical(n.network_address) + "/" + str(n.prefixlen)


def expanded(a):
    return a.exploded


def reverse(a):
    return a.reverse_pointer


def random6():
    shape = rng.randrange(10)
    g = [rng.randrange(65536) for _ in range(8)]
    if shape == 0:
        pass
    elif shape in (1, 2, 3):
        # a run of zeros, or two
        for _ in range(rng.randrange(1, 3)):
            start = rng.randrange(8)
            length = rng.randrange(1, 9 - start)
            for i in range(start, start + length):
                g[i] = 0
    elif shape == 4:
        g = [0] * 5 + [0xFFFF] + g[6:]
    elif shape == 5:
        g = [0] * 6 + g[6:]
    elif shape == 6:
        g = [0] * 7 + [g[7] & rng.choice([0xF, 0xFF, 0xFFFF])]
    elif shape == 7:
        g = [rng.choice([0, 1, 0x2001, 0xFE80, 0xFF02, 0x64]) if rng.random() < 0.5 else 0 for _ in range(8)]
    elif shape == 8:
        g = [rng.choice([0, 0, 0, 1, 0xFFFF]) for _ in range(8)]
    else:
        g = [0x2001, 0xDB8] + [rng.choice([0, rng.randrange(65536)]) for _ in range(6)]
    n = 0
    for x in g:
        n = (n << 16) | x
    return ipaddress.IPv6Address(n)


def random4():
    shape = rng.randrange(4)
    if shape == 0:
        return ipaddress.IPv4Address(rng.randrange(1 << 32))
    if shape == 1:
        return ipaddress.IPv4Address(bytes(rng.choice([0, 1, 9, 10, 99, 100, 127, 199, 200, 254, 255]) for _ in range(4)))
    if shape == 2:
        return ipaddress.IPv4Address(bytes([rng.randrange(256), 0, 0, rng.randrange(256)]))
    return ipaddress.IPv4Address(rng.choice([0, 0xFFFFFFFF, 0x7F000001, 0xC0000201]))


def spellings6(a):
    """Other texts of an IPv6 address that RFC 4291 allows."""
    g = groups6(a)
    texts = set()
    texts.add(a.exploded)
    texts.add(a.exploded.upper())
    texts.add(":".join("%x" % x for x in g))
    texts.add(":".join(("%0" + str(rng.randrange(1, 5)) + "x") % x for x in g))
    # "::" for some run of zeros other than the longest
    runs = []
    i = 0
    while i < 8:
        if g[i] == 0:
            j = i
            while j < 8 and g[j] == 0:
                j += 1
            runs.append((i, j))
            i = j
        else:
            i += 1
    for (i, j) in runs:
        for (s, e) in [(i, j), (i, rng.randrange(i + 1, j + 1))]:
            left = ":".join("%x" % x for x in g[:s])
            right = ":".join("%x" % x for x in g[e:])
            texts.add(left + "::" + right)
    # the last 32 bits as a dotted quad
    quad = str(ipaddress.IPv4Address(int(a) & 0xFFFFFFFF))
    texts.add(":".join("%x" % x for x in g[:6]) + ":" + quad)
    return sorted(texts)


def pton_ok(text):
    family = socket.AF_INET6 if ":" in text else socket.AF_INET
    try:
        socket.inet_pton(family, text)
        return True
    except OSError:
        return False


def python_ok(text):
    try:
        ipaddress.ip_address(text)
        return "%" not in text
    except ValueError:
        return False


# ---- addresses: canonical text, expanded text, reverse name, and two
# other spellings of each IPv6 one, read as the same address
emit("# Written by tests/lib/net/addr/gen_vectors.py from Python", sys.version.split()[0],
     "(ipaddress) and the C library (inet_pton, inet_ntop); do not edit.")
emit("# addr TEXT EXPANDED REVERSE: TEXT is an address's text, and its other texts follow")
emit("# spelling TEXT CANONICAL: TEXT reads as the address CANONICAL writes")
emit("# parse TEXT ok|bad: whether TEXT is an address to IpAddr.fromString")
emit("# prefix TEXT FIRST LAST SIZE NETMASK")
emit("# range LO HI PREFIX...: IpPrefix.fromRange")
emit("# collapse PREFIX... = PREFIX...: IpPrefix.aggregate")

addresses = [random4() for _ in range(400)] + [random6() for _ in range(500)]
for a in addresses:
    text = canonical(a)
    assert ipaddress.ip_address(text) == a and pton_ok(text), text
    emit("addr", text, expanded(a), reverse(a))
    if a.version == 6:
        others = [t for t in spellings6(a) if t != text]
        for s in rng.sample(others, min(2, len(others))):
            assert ipaddress.ip_address(s) == a and pton_ok(s), s
            emit("spelling", s, text)

# ---- text that is, or nearly is, an address
alphabet = "0123456789abcdefABCDEF:.%x "
seeds = [canonical(a) for a in addresses[::5]] + ["::", "::1", "1::", "1:2:3:4:5:6:7:8", "0.0.0.0", "255.255.255.255",
                                                  "::ffff:1.2.3.4", "1:2:3:4:5:6:1.2.3.4"]
seen = set()
for s in seeds:
    for _ in range(4):
        t = list(s)
        how = rng.randrange(6)
        k = rng.randrange(len(t) + 1)
        if how == 0 and t:
            del t[min(k, len(t) - 1)]
        elif how == 1:
            t.insert(k, rng.choice(alphabet))
        elif how == 2 and t:
            t[min(k, len(t) - 1)] = rng.choice(alphabet)
        elif how == 3:
            t.insert(k, "0")
        elif how == 4:
            t = t + [rng.choice([":", ".", "::", ":0", ".0", "0"])]
        else:
            t = [rng.choice([":", "::", "0", "1."])] + t
        text = "".join(t)
        if text in seen or " " in text or text == "":
            continue
        seen.add(text)
        ok = python_ok(text)
        if "%" not in text:
            assert ok == pton_ok(text), (text, ok)
        emit("parse", text, "ok" if ok else "bad")

# ---- prefixes
for _ in range(500):
    if rng.random() < 0.4:
        n = ipaddress.ip_network((random4(), rng.randrange(33)), strict=False)
    else:
        n = ipaddress.ip_network((random6(), rng.randrange(129)), strict=False)
    emit("prefix", ptext(n), canonical(n.network_address), canonical(n.broadcast_address),
         n.num_addresses, canonical(n.netmask))

# ---- ranges
for _ in range(250):
    shape = rng.randrange(20)
    if shape < 8:
        a, b = sorted([random4(), random4()])
        if shape < 4:
            b = ipaddress.IPv4Address(min(int(a) + rng.randrange(1, 600), (1 << 32) - 1))
    else:
        a, b = sorted([random6(), random6()])
        if shape < 14:
            b = ipaddress.IPv6Address(min(int(a) + rng.randrange(1, 1 << rng.randrange(1, 40)), (1 << 128) - 1))
        elif shape < 19:
            b = ipaddress.IPv6Address(int(a) | ((1 << rng.randrange(1, 64)) - 1))
    emit("range", canonical(a), canonical(b),
         *[ptext(p) for p in ipaddress.summarize_address_range(a, b)])

# ---- aggregation
for _ in range(250):
    v4 = rng.random() < 0.5
    base = random4() if v4 else random6()
    width = 32 if v4 else 128
    top = rng.randrange(8, width - 4)
    nets = []
    for _ in range(rng.randrange(1, 12)):
        length = rng.randrange(top, min(top + 6, width) + 1)
        offset = rng.randrange(1 << (min(top + 6, width) - top)) << (width - min(top + 6, width))
        addr = (int(base) & ~((1 << (width - top)) - 1)) | offset
        nets.append((ipaddress.IPv4Network if v4 else ipaddress.IPv6Network)((addr, length), strict=False))
    collapsed = list(ipaddress.collapse_addresses(nets))
    emit("collapse", *[ptext(n) for n in nets], "=", *[ptext(n) for n in collapsed])

sys.stdout.write("\n".join(out) + "\n")
