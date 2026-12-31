# Networking

Sockets of TCP, UDP and the file system, written in direct style: a call
returns when it is done, or raises [`NetError.Error`](sig/NET_ERROR.md#exn-error) with the kind of the
failure, the operation, the address and how many bytes moved. Every call
that waits takes a deadline ([`NetDeadline`](str/NetDeadline.md)), on a clock the driver owns, so
that a program and its tests can bound every wait; a deadline that passes
moves nothing.

[`Tcp`](str/Tcp.md) connects to an address or to a host by name, trying its addresses as
RFC 8305 says (Happy Eyeballs: the other family after 250 ms), and listens
on one address or on every address of both families ([`Tcp.listenAny`](sig/TCP.md#val-listenany)).
[`NetConn`](str/NetConn.md) is the connection and the listener: reads into an array in
place, gathered writes, half-close, abort, and deadlines for each direction.
[`Udp`](str/Udp.md) sends and receives datagrams, with their control data (the address
they came to, the traffic class with ECN, the hop limit, whether one was
cut), multicast and broadcast, batches, and the size of the path.
[`UnixSocket`](str/UnixSocket.md) is the stream sockets of the file system, and of Linux's
abstract names. [`NetResolver`](str/NetResolver.md) turns names into addresses through the
system, a table, or a function of the program's (a DNS client of its own),
with the rules for literals and `localhost`; [`NetInterface`](str/NetInterface.md) lists the
interfaces of the machine. [`SockOpt`](str/SockOpt.md) names the options of a socket by
values, which the driver turns into the system's.

[`NetStream`](str/NetStream.md) makes a byte stream a value -- a connection, a part of one, a
script of bytes for a test -- with bounded readers ([`NetStream.Reader`](str/NetStream.Reader.md): a
line, a length, a delimiter, each with the most it reads) and buffered
writers, and gives `BinIO` and `TextIO` streams of one. [`NetBuffer`](str/NetBuffer.md) keeps
arrays to read into, of a size the collector never moves.

A program of several fibers (`Fiber`, of the Basis Library's extensions) may
give each connection one of its own: a call that waits holds up no other fiber,
and is written as if there were none. (`examples/concurrent/echo_server.sml` is
a server so, over the Basis Library's `Socket`.)

[`NetLoop`](str/NetLoop.md) runs many connections at once in one fiber: an operation is
begun with a function to call when it completes, readiness is the loop's
business (epoll, `poll` or `WSAPoll`), and timers share the loop's clock, as
libuv's loop does it for Node; a function
the loop calls must not wait, since nothing else of the loop runs while it does.

[`Icmp`](str/Icmp.md) sends echoes (ping) where the system lets the program: by a datagram
socket of ICMP on Linux (`net.ipv4.ping_group_range`), a raw socket where
the program may make one, and `IcmpSendEcho2` on Windows.

Every socket belongs to a driver ([`NetDriver`](str/NetDriver.md)), the one seam between the
library and the system: the driver of the system ([`NetDriver.sync`](sig/NET_DRIVER.md#val-sync), over the
Basis Library's `NetSys`) or a simulated network (`net/sim`), chosen for the
dynamic extent of a function by [`NetDriver.using`](sig/NET_DRIVER.md#val-using). The driver of the system
serves a program of one fiber and one of many alike, since it is `NetSys` that
waits as the calling fiber alone. These rules keep whatever knows how to wait
in that one place (docs/plans/lib/net.md, D13):

\* \*\*R1, one seam.\*\* Only the driver of the system names `NetSys`'s calls that
  move data or wait; everything else goes through [`NetDriver.t`](sig/NET_DRIVER.md#type-t).
\* \*\*R2, operations.\*\* The driver's vocabulary is operations, with forms that
  never wait (`try*`) for the loop and Happy Eyeballs.
\* \*\*R3, the buffer contract.\*\* When an operation returns or raises, nothing
  holds its buffer; an operation that timed out moved nothing.
\* \*\*R4, each direction apart.\*\* A connection keeps its reading and its
  writing apart; `close` is the one operation across both, and ends what
  waits with `Closed`.
\* \*\*R5, reentrant.\*\* No result of the system is left in a buffer of the
  runtime's, and no error in a global.
\* \*\*R6, sockets born ready.\*\* Non-blocking and close-on-exec; on Windows
  non-inheritable.
\* \*\*R7, blocking marked.\*\* What cannot wait asynchronously everywhere -- the
  resolver of the system, the list of interfaces, a copy from a file -- is
  marked so in [`NetDriver.t`](sig/NET_DRIVER.md#type-t).
\* \*\*R8, the driver's time.\*\* Every deadline and timer reads the driver's
  clock (`NetClock`), never `Time.now`.
\* \*\*R9, readiness stays.\*\* The driver over epoll, `poll` and `WSAPoll` stays,
  for the systems where asynchronous I/O is turned off.

A driver that would be the default is held to the conformance suite
(`tests/lib/net/conformance.sml`) first. The library is Rune's alone; the
addresses it uses are those of `net/addr`, which every SML system builds.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Networking and protocols

| Signature |  |
| --- | --- |
| [`ICMP`](sig/ICMP.md) | Echoes of ICMP (RFC 792) and ICMPv6 (RFC 4443): whether a host answers, and how long it takes. Windows makes the echo itself (`IcmpSendEcho2`) and asks no privilege; Linux makes it with a datagram socket of ICMP where the group of the process may (the setting net.ipv4.ping\_group\_range), and with a raw socket where the process may instead; where it may neither, an echo raises [`NetError.Error`](sig/NET_ERROR.md#exn-error) with `PermissionDenied`. |
| [`NET_BUFFER`](sig/NET_BUFFER.md) | Arrays of bytes kept for I/O and used again. The arrays of a pool are at least the length the collector never moves (`NetSys.stableBytes`), so that a driver that hands a buffer to the system and returns before the system is done with it -- a completion of io\_uring or of Windows' ports, later -- can use them in place; and a pool is where such a driver registers its buffers (docs/plans/lib/net.md, D4 and R6). On the current runtime a pool saves the collector the arrays a server would make for every read. |
| [`NET_COMPAT`](sig/NET_COMPAT.md) | The Basis's sockets as the library's, and the library's as the Basis's, and the listeners a program is given by systemd (sd\_listen\_fds(3)). A socket of the Basis is a socket of the system, so these cost nothing; they belong to the driver of the system ([`NetDriver.sync`](sig/NET_DRIVER.md#val-sync)). The family and kind of a socket the library gives the Basis are the caller's word. |
| [`NET_CONN`](sig/NET_CONN.md) | Connections of stream sockets -- TCP's ([`Tcp`](str/Tcp.md)) and the file system's ([`UnixSocket`](str/UnixSocket.md)) -- and the listeners that accept them: reading into a slice in place, writing some or all of what is given, half-closing, deadlines and options. |
| [`NET_DEADLINE`](sig/NET_DEADLINE.md) | Deadlines: instants on a clock that never goes back, by which an operation must be done, or never. |
| [`NET_DRIVER`](sig/NET_DRIVER.md) | How the library waits: the one place that knows whether a wait is on the system, for the calling fiber (the driver of the system, `sync`), or in a simulated world (lib/net/sim's). Every operation of lib/net goes through the driver of the socket it acts on, which is the driver that was current when the socket was made (docs/plans/lib/net.md, D3, D4 and D13). |
| [`NET_ERROR`](sig/NET_ERROR.md) | What goes wrong on a network, as one exception with a kind that a program can act on: try the next address where one was refused, take a reset as the end of a peer, ask again where a lookup failed for now. |
| [`NET_INTERFACE`](sig/NET_INTERFACE.md) | The interfaces of the machine: their names, indexes, flags, MTUs, hardware addresses and addresses with the lengths of their prefixes, as the current driver sees them (getifaddrs; GetAdaptersAddresses on Windows, whose names are the ones Windows shows). |
| [`NET_LOOP`](sig/NET_LOOP.md) | An event loop: operations begun now whose results come later, to a function, so that one fiber serves many sockets at once (docs/plans/lib/net.md, D5). A program may also give each socket a fiber of its own (`Fiber`) and call [`NetConn`](str/NetConn.md) there, whose waits hold up no other. |
| [`NET_RESOLVER`](sig/NET_RESOLVER.md) | Names to addresses. A resolver is a value: the system's (getaddrinfo), one of a table for tests, or one a DNS client makes of its own functions (`custom`), so that what connects by name ([`Tcp.connectHost`](sig/TCP.md#val-connecthost)) can be given any of them (docs/plans/lib/net.md, D9). |
| [`NET_STREAM`](sig/NET_STREAM.md) | Streams of bytes as values: a connection's two directions behind functions, so that what reads and writes bytes -- a protocol, a log, a count -- is written once for TCP, a Unix socket, a future TLS session or a test's script (docs/plans/lib/net.md, D11). A read waits until there is a byte, the end of the stream (0) or the read deadline; a write moves some of what it is given. |
| [`SOCK_OPT`](sig/SOCK_OPT.md) | The options of sockets as typed keys: `NetConn.get (c, SockOpt.noDelay)` is a `bool`, and a setting is a key with its value, given to a socket as it is made ([`Tcp.connect'`](sig/TCP.md#val-connect-prime)) or set later ([`NetConn.set`](sig/NET_CONN.md#val-set)). A system that has no such option raises [`NetError.Error`](sig/NET_ERROR.md#exn-error) with `Unsupported`. |
| [`TCP`](sig/TCP.md) | TCP: connections to an address or to a host by name, and listeners. |
| [`UDP`](sig/UDP.md) | UDP: datagrams to and from addresses, each whole or not at all; what the system can say of each (where it was sent, on which interface, with which traffic class and hop limit, whether it was cut); batches of them in one call where the system can; and multicast groups, any source or one (RFC 3678). |
| [`UNIX_SOCKET`](sig/UNIX_SOCKET.md) | Sockets of the file system (and of Linux's abstract names): streams, whose connections are [`NetConn`](str/NetConn.md)'s, a connected pair, the peer's credentials, and datagrams. Windows 10 has the streams of paths alone. |

---

<sub>Generated by runedoc; do not edit.</sub>
