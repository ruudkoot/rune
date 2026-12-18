(* A simulated network for tests, on a virtual clock and a seed: the same
   seed and the same program give the same run, event for event.

   A world has hosts with addresses, links between them with a latency, a
   loss, a reordering and a bandwidth, and partitions (docs/plans/lib/net.md,
   D12 and Part D). A host's sockets are those of its driver (`driver`): code
   run with that driver current (`NetDriver.using`) is the host, and what it
   does through lib/net -- `Tcp`, `Udp`, `UnixSocket`, `NetConn`,
   `NetResolver.system`, `NetInterface`, `Icmp` -- happens in the world. Its
   deadlines are on the world's clock, which moves only when something
   waits: an operation that has to wait runs the world -- a step of the
   shared loop (`loop`), the next event of the network, or the clock on to
   its deadline -- until it can go on, or raises `NetError.TimedOut` at its
   deadline having moved nothing. When an operation returns or raises, the
   world holds nothing of its buffer.

   So code under simulation runs inside `run` or `NetDriver.using`, and one
   piece of code waits in direct style: the code under test. Every other
   host is a set of functions of the shared loop, which the world runs while
   that code waits. The functions of the loop must not wait themselves: a
   call of `NetConn` rather than of `NetLoop` in one of them runs the network
   but not the loop, and raises `Stuck` where nothing else can happen. While
   the loop runs, the world's own driver is current, which makes no sockets:
   a function that makes one -- `NetLoop.connect`, `Tcp.connect` -- names
   its host with `NetDriver.using (driver (w, h), ...)`.

   What the network does:

   - Streams, of TCP and of the file system: a connection is made after a
     round trip, or refused (`NetError.Refused`) where nothing listens; the
     bytes of each write arrive together and in order after the path's
     latency; a writer may have its send buffer and its peer's receive
     buffer unread (`SockOpt.sendBuffer`, `SockOpt.receiveBuffer`, 64 KiB
     each) and waits beyond them; the end of the stream reads as 0; an
     abort, or a close that leaves bytes unread, resets the peer
     (`NetError.Reset`), as does data that reaches a closed socket. A segment
     that is lost is sent again 200 milliseconds later, the wait doubling,
     so that a stream loses nothing. A connection to a listener whose
     backlog is full is tried again after a second, then two, four and so
     on, and fails with `NetError.TimedOut` after the sixth time, as Linux's
     does.
   - Datagrams: lost with the path's probability, and with the world's
     `reorder` probability delayed by the path's greatest latency again, so
     that later ones overtake them; one longer than the world's `mtu` is
     refused (`NetError.MessageTooLong`), one longer than the slice it is
     received into is cut (`truncated` of `Udp.recvMsg`), and one that comes
     to a full receive buffer, or to a port where nothing is bound, is
     dropped.
   - Partitions: a datagram or an echo between the two sides is lost; a
     stream's segments wait until `heal` and then arrive in order.
   - Addresses: the loopback addresses (`127.0.0.0/8`, `::1`) and a host's
     own reach the host itself at once, with no loss; an address no host has
     loses what is sent to it; a host with no address of a family cannot
     send to it (`NetError.NetworkUnreachable`). A listener on `::` takes
     IPv4 too, and sees its peers as mapped addresses.
   - Names: `NetResolver.system` answers with the addresses of the hosts of
     a name, and `NetResolver.lookup` with `localhost` as it always does;
     `NetInterface.list` is a loopback interface, `lo`, and one with the
     host's addresses, `eth0`; `Icmp.echo` is answered after the path's round
     trip by any host, or times out.
   - Options are kept per socket, by the numbers of `NetSys.Opt`, and those
     that change what the network does are `linger`, `sendBuffer`,
     `receiveBuffer`, `v6Only`, `reuseAddress`, `reusePort`, `ttl`,
     `trafficClass` and the three that `Udp.recvMsg` reads.

   Not simulated: multicast, whose groups cannot be joined, the other
   options of `NetSys.Opt` set as bytes, and `NetLoop.watch`, all of which
   raise `NetError.Error` with `Unsupported`; broadcast, which is lost as
   an address no host has; the system's own copy of `NetConn.sendFile`,
   which reads and writes instead; `TIME_WAIT`, congestion and
   fragmentation. A datagram's headers do not count against the MTU.

   Area: Networking and protocols

   See also: `NET_DRIVER`, `NET_LOOP`, `NET_DEADLINE` *)
signature SIM_NET =
sig
  (* A world: its hosts, links and partitions, its clock, the events still
     to come and the trace of those gone. *)
  type world

  (* A host of a world. *)
  type host

  (* Raised by an operation that would wait for ever: the string says
     which.

     The operation has no deadline, and nothing left in the world -- no
     event of the network, no timer or operation of the loop -- can end its
     wait. *)
  exception Stuck of string

  (* `world {seed, latency, loss, reorder, mtu}` is a world with no host and
     its clock at zero.

     Between two hosts, a datagram or a segment takes a latency drawn
     between the two of `latency`, is lost with the probability `loss`, and
     a datagram is delayed with the probability `reorder`; a datagram's
     payload is at most `mtu` bytes. `seed` seeds every draw.

     Raises: `Domain` where a latency is negative or the second is less than
     the first, a probability is outside 0.0 to 1.0, or `mtu` is less than 1.

     Example: `now (world {seed = 0w1, latency = (Time.zeroTime, Time.zeroTime), loss = 0.0, reorder = 0.0, mtu = 1500}) = Time.zeroTime` *)
  val world : {seed : Word64.word, latency : Time.time * Time.time, loss : real, reorder : real,
               mtu : int} -> world

  (* `host (w, {name, addresses})` adds a host to `w` with the addresses
     beside its loopback ones, which `name` resolves to.

     Several hosts may have a name, which resolves to the addresses of all
     of them in the order they were added: a service on two machines.

     Raises: `NetError.Error` with `AddressInUse` where another host of `w`
     has one of the addresses. *)
  val host : world * {name : string, addresses : IpAddr.t list} -> host

  (* `driver (w, h)` is the driver of `h`'s sockets in `w`: what is done
     with it current (`NetDriver.using`) is done by `h`.

     Raises: `Domain` where `h` is not a host of `w`. *)
  val driver : world * host -> NetDriver.t

  (* `loop w` is the event loop of `w`, which the functions of every host
     share.

     The world runs it while code waits: in `run`, in `advance`, and in
     every operation of a host's driver that waits. An exception that a
     function of the loop raises leaves whichever of them was running it,
     the operation having moved nothing. Its timers are on the world's
     clock where they are set inside `run` or `NetDriver.using`, and on the
     system's elsewhere. *)
  val loop : world -> NetLoop.loop

  (* `resolver w` answers from the names of `w`'s hosts, whichever driver
     is current, as in a function of the loop, where the world's own is. *)
  val resolver : world -> NetResolver.resolver

  (* `link (w, a, b, {latency, loss, bandwidth})` sets the path between `a`
     and `b`, both ways, in place of the world's.

     Its latency is not drawn, and with a `bandwidth` it carries that many
     bytes a second: a datagram or segment waits its turn on it.

     Raises: `Domain` where the latency is negative, the loss outside 0.0 to
     1.0, the bandwidth less than 1, or a host not of `w`. *)
  val link : world * host * host * {latency : Time.time, loss : real, bandwidth : int option} -> unit

  (* `partition (w, side, other)` cuts every host of `side` off from every
     host of `other`, until `heal w`.

     Raises: `Domain` where a host is not of `w`. *)
  val partition : world * host list * host list -> unit

  (* `heal w` ends every partition of `w`: the segments of streams that
     waited leave again, after a latency. *)
  val heal : world -> unit

  (* `run (w, f)` is `f ()`, run with the world's clock current, after which
     the world's loop runs until nothing is left to happen.

     Nothing is left when no operation of the loop can complete, no timer is
     set and no event is on its way. A loop with a timer that repeats for
     ever (`NetLoop.every`) does not end: `advance` it instead. An exception
     of `f` or of a function of the loop leaves `run`. *)
  val run : world * (unit -> 'a) -> 'a

  (* `advance (w, t)` runs the world's loop and network for `t` of the
     clock, then what is ready at that instant.

     Example: `let val w = world {seed = 0w1, latency = (Time.zeroTime, Time.zeroTime), loss = 0.0, reorder = 0.0, mtu = 1500} in advance (w, Time.fromMilliseconds 250); now w = Time.fromMilliseconds 250 end` *)
  val advance : world * Time.time -> unit

  (* `now w` is the present instant of `w`'s clock, which starts at zero. *)
  val now : world -> Time.time

  (* `trace w` is what has happened in `w`, one line to an event, in order,
     for golden files.

     A line is the event's instant in seconds, the host it happened at and
     what it was. It holds nothing that changes from one run to the next.

     Example: `let val w = world {seed = 0w1, latency = (Time.zeroTime, Time.zeroTime), loss = 0.0, reorder = 0.0, mtu = 1500} val a = host (w, {name = "a", addresses = []}) val b = host (w, {name = "b", addresses = []}) in partition (w, [a], [b]); advance (w, Time.fromSeconds 1); heal w; trace w = ["0.000000 partition a | b", "1.000000 heal"] end` *)
  val trace : world -> string list
end
