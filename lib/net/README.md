# Networking

<!-- Area: Networking and protocols -->

Sockets of TCP, UDP and the file system, written in direct style: a call
returns when it is done, or raises `NetError.Error` with the kind of the
failure, the operation, the address and how many bytes moved. Every call
that waits takes a deadline (`NetDeadline`), on a clock the driver owns, so
that a program and its tests can bound every wait; a deadline that passes
moves nothing.

`Tcp` connects to an address or to a host by name, trying its addresses as
RFC 8305 says (Happy Eyeballs: the other family after 250 ms), and listens
on one address or on every address of both families (`Tcp.listenAny`).
`NetConn` is the connection and the listener: reads into an array in
place, gathered writes, half-close, abort, and deadlines for each direction.
`Udp` sends and receives datagrams, with their control data (the address
they came to, the traffic class with ECN, the hop limit, whether one was
cut), multicast and broadcast, batches, and the size of the path.
`UnixSocket` is the stream sockets of the file system, and of Linux's
abstract names. `NetResolver` turns names into addresses through the
system, a table, or a function of the program's (a DNS client of its own),
with the rules for literals and `localhost`; `NetInterface` lists the
interfaces of the machine. `SockOpt` names the options of a socket by
values, which the driver turns into the system's.

`NetStream` makes a byte stream a value -- a connection, a part of one, a
script of bytes for a test -- with bounded readers (`NetStream.Reader`: a
line, a length, a delimiter, each with the most it reads) and buffered
writers, and gives `BinIO` and `TextIO` streams of one. `NetBuffer` keeps
arrays to read into, of a size the collector never moves.

A program of several fibers (`Fiber`, of the Basis Library's extensions) may
give each connection one of its own: a call that waits holds up no other fiber,
and is written as if there were none. (`examples/concurrent/echo_server.sml` is
a server so, over the Basis Library's `Socket`.)

`NetLoop` runs many connections at once in one fiber: an operation is
begun with a function to call when it completes, readiness is the loop's
business (epoll, `poll` or `WSAPoll`), and timers share the loop's clock, as
libuv's loop does it for Node; a function
the loop calls must not wait, since nothing else of the loop runs while it does.

`Icmp` sends echoes (ping) where the system lets the program: by a datagram
socket of ICMP on Linux (`net.ipv4.ping_group_range`), a raw socket where
the program may make one, and `IcmpSendEcho2` on Windows.

Every socket belongs to a driver (`NetDriver`), the one seam between the
library and the system: the driver of the system (`NetDriver.sync`, over the
Basis Library's `NetSys`) or a simulated network (`net/sim`), chosen for the
dynamic extent of a function by `NetDriver.using`. The driver of the system
serves a program of one fiber and one of many alike, since it is `NetSys` that
waits as the calling fiber alone. These rules keep whatever knows how to wait
in that one place (docs/plans/lib/net.md, D13):

* **R1, one seam.** Only the driver of the system names `NetSys`'s calls that
  move data or wait; everything else goes through `NetDriver.t`.
* **R2, operations.** The driver's vocabulary is operations, with forms that
  never wait (`try*`) for the loop and Happy Eyeballs.
* **R3, the buffer contract.** When an operation returns or raises, nothing
  holds its buffer; an operation that timed out moved nothing.
* **R4, each direction apart.** A connection keeps its reading and its
  writing apart; `close` is the one operation across both, and ends what
  waits with `Closed`.
* **R5, reentrant.** No result of the system is left in a buffer of the
  runtime's, and no error in a global.
* **R6, sockets born ready.** Non-blocking and close-on-exec; on Windows
  non-inheritable.
* **R7, blocking marked.** What cannot wait asynchronously everywhere -- the
  resolver of the system, the list of interfaces, a copy from a file -- is
  marked so in `NetDriver.t`.
* **R8, the driver's time.** Every deadline and timer reads the driver's
  clock (`NetClock`), never `Time.now`.
* **R9, readiness stays.** The driver over epoll, `poll` and `WSAPoll` stays,
  for the systems where asynchronous I/O is turned off.

A driver that would be the default is held to the conformance suite
(`tests/lib/net/conformance.sml`) first. The library is Rune's alone; the
addresses it uses are those of `net/addr`, which every SML system builds.
