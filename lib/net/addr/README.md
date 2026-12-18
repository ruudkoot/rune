# Network addresses

<!-- Area: Networking and protocols -->

Network addresses as values: IPv4 and IPv6 addresses with their strict text
and the IANA special-purpose registries (`IpAddr`), CIDR prefixes
(`IpPrefix`), longest-prefix-match tables (`IpTrie`) and sets of addresses
(`IpSet`), the addresses of sockets (`SockAddr`), `host:port` text
(`HostPort`) and IEEE 802 hardware addresses (`MacAddr`).

The library is pure Standard ML on the Basis Library, and builds on every
SML system Rune is tested with, so that a codec that names an address -- a
DNS record, an HTTP `Host` header, an X.509 `iPAddress`, a BitTorrent peer
-- can stay portable. It opens no socket and asks no resolver.

`IpAddr` reads text strictly by default: an IPv4 address has four decimal
numbers without leading zeros (RFC 6943, section 3.1.1), so `"010.0.0.1"`
is refused rather than read as octal by one program and as decimal by the
next, and an IPv6 address is any text of RFC 4291 without a zone.
`IpAddr.fromStringLegacy` reads the older forms of `inet_aton` where a
program must. `IpAddr.toString` writes RFC 5952. An IPv4 address and its
IPv4-mapped IPv6 address are different values, which `IpAddr.unmap`
relates.

What an address is for comes from the IANA IPv4 and IPv6 Special-Purpose
Address Registries, transcribed with their dates as `IpAddr.registry`:
`IpAddr.isGlobal` is their "Globally Reachable" column, the question a
client asks before it connects to an address it was given (server-side
request forgery, DNS rebinding) and that a peer-to-peer program asks of
the peers it is told of.

`IpPrefix` computes with prefixes: containment, splitting, the prefixes of
a range of addresses, and aggregation (RFC 4632). `IpTrie` maps prefixes
to values with longest-prefix match, persistently, and `IpSet` keeps a set
of addresses as its fewest prefixes. `SockAddr` is the address of a
socket's end, including the IPv6 flow and zone and Unix sockets, and
`HostPort` is a host and port as a user writes them, `[fe80::1%eth0]:80`
included.
