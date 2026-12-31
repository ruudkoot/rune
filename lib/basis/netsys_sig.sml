(* The system's networking calls as Rune's runtime makes them, for the
   networking library (lib/net; docs/plans/lib/net.md, Part A): sockets
   that are closed on exec from the start, data moved in place, addresses
   in one encoding whatever the system, options by Rune's numbers, and waits
   that the user's interrupt ends.

   A socket is a handle of the system, an `int`: a descriptor on POSIX, a
   number of the socket table on Windows, the same number the Basis's
   `Socket` keeps (`fromSocket`, `toSocket`). A call that can fail returns
   an `int`: what it gives when that is not negative, and the negation of
   the number of an error (`error`) when it is, so that nothing a call says
   is left in the system for the next one to lose. A call that would have
   had to wait on a non-blocking socket fails with `EAGAIN` (`again`).

   An address is a string of the layer's encoding: a family byte -- 0 none,
   4 IPv4, 6 IPv6, 1 a Unix path, 2 a Linux abstract name -- followed by its
   fields, big-endian: for IPv4 the port (2 bytes) and the address (4); for
   IPv6 the port, the flow information (4), the scope (4) and the address
   (16); for a Unix name its length (2) and its bytes. A call that gives one
   writes it at the start of an array of at least `maxAddr` bytes, and
   `addrAt` reads it back.

   The data calls move bytes between the system and a slice in place, and
   allocate nothing while they do; none of them waits on a non-blocking
   socket. The calls that wait -- `wait`, `Poller.wait`, `resolve`,
   `nameInfo`, `interfaces`, `icmpEcho` -- hold no pointer into the heap.

   Area: The operating system

   Status: extension

   Deviation: `NET_SYS/not-in-the-specification`. The specification's
   `Socket` moves no bytes in place, resolves no IPv6 names, waits for many
   sockets only by `select` and sets few options; this structure is Rune's
   own and does not port to other compilers.

   See also: `SOCKET`, `INET6_SOCK`, `NET_HOST_DB`, `OS_IO`, `SHM` *)
signature NET_SYS =
sig
  (* ---- Results *)

  (* `again r` is whether the call that returned `r` would have had to wait:
     `EAGAIN` (or `EWOULDBLOCK`), or a connection still being made
     (`EINPROGRESS`).

     Example: `again 0 = false` *)
  val again : int -> bool

  (* `error r` is the error a negative result names.

     Raises: `Domain` when `r` is not negative. *)
  val error : int -> OS.syserror

  (* `check (name, r)` is `r` when it is not negative.

     Raises: `OS.SysErr` with `error r`, its message beginning with `name`,
     when it is.

     Example: `check ("a call", 3) = 3` *)
  val check : string * int -> int

  (* ---- Families, kinds, flags and events, as the calls number them *)

  (* The domain of IPv4. *)
  val inet : int

  (* The domain of IPv6. *)
  val inet6 : int

  (* The domain of names in the file system (and Linux's abstract ones). *)
  val unix : int

  (* The kind of a stream socket. *)
  val stream : int

  (* The kind of a datagram socket. *)
  val dgram : int

  (* The kind of a raw socket. *)
  val raw : int

  (* The kind of a socket of records, in order and whole. *)
  val seqpacket : int

  (* A receive's flag: look at what has come without taking it. *)
  val peek : int

  (* A flag: the out-of-band byte. *)
  val oob : int

  (* A send's flag: to a host on a network of this machine's alone. *)
  val dontRoute : int

  (* A receive's flag: the whole of what is asked for, waiting for it. *)
  val waitAll : int

  (* A flag: this call does not wait, whatever the socket's mode. *)
  val dontWait : int

  (* An event: there is something to read, or the end of the stream. *)
  val readable : int

  (* An event: there is room to write. *)
  val writable : int

  (* An event: an out-of-band byte waits. *)
  val priority : int

  (* An event seen: the other end has gone. *)
  val hangup : int

  (* An event seen: the socket has an error waiting. *)
  val failed : int

  (* The longest an address of the layer's encoding is, in bytes. *)
  val maxAddr : int

  (* `addrAt (a, i)` is the address of the layer's encoding at `i` of `a`.

     Raises: `Subscript` when `a` does not hold a whole one there. *)
  val addrAt : Word8Array.array * int -> string

  (* ---- Sockets *)

  (* `socket (domain, kind, protocol, nonBlocking)` is a new socket, closed on
     exec, non-blocking where asked. `protocol` is IANA's number, or 0 for
     the kind's own. *)
  val socket : int * int * int * bool -> int

  (* `socketPair (domain, kind, nonBlocking)` is two sockets connected to
     each other.

     Raises: `OS.SysErr` where the system makes none. *)
  val socketPair : int * int * bool -> int * int

  (* `nonBlocking (h, mode)` puts `h` in non-blocking mode (`SOME true`) or
     takes it out (`SOME false`), or leaves it (`NONE`): 1 or 0, what it was. *)
  val nonBlocking : int * bool option -> int

  (* `bind (h, addr)` gives `h` the address `addr`. *)
  val bind : int * string -> int

  (* `listen (h, backlog)` lets `h` keep `backlog` connections waiting. *)
  val listen : int * int -> int

  (* `connect (h, addr)` connects `h` to `addr`; `again` of the result where
     the connection goes on, which `connectResult` then ends. *)
  val connect : int * string -> int

  (* `connectResult h` is 0 where the connection `h` began was made, and its
     error where it was not. *)
  val connectResult : int -> int

  (* `accept (h, nonBlocking, peer)` is a connection waiting on `h`, closed on
     exec and non-blocking where asked; the peer's address is written at the
     start of `peer`.

     Raises: `Subscript` where `peer` is shorter than `maxAddr`. *)
  val accept : int * bool * Word8Array.array -> int

  (* `recv (h, slice, flags)` reads into `slice` in place: the bytes read, 0
     at the end of the stream. *)
  val recv : int * Word8ArraySlice.slice * int -> int

  (* `send (h, slice, flags)` writes the bytes of `slice`: how many went. A
     peer that has gone is `EPIPE`, never a signal. *)
  val send : int * Word8VectorSlice.slice * int -> int

  (* `sendArr (h, slice, flags)` is `send` from an array's slice. *)
  val sendArr : int * Word8ArraySlice.slice * int -> int

  (* `sendv (h, slices, flags)` writes the slices in order in one call: how
     many bytes went. At most 1024 slices. *)
  val sendv : int * Word8VectorSlice.slice list * int -> int

  (* `recvFrom (h, slice, flags, from)` reads one datagram into `slice` and
     its source's address into `from`: the bytes read. *)
  val recvFrom : int * Word8ArraySlice.slice * int * Word8Array.array -> int

  (* `sendTo (h, slice, flags, addr)` sends one datagram to `addr`. *)
  val sendTo : int * Word8VectorSlice.slice * int * string -> int

  (* `sendArrTo (h, slice, flags, addr)` is `sendTo` from an array's slice. *)
  val sendArrTo : int * Word8ArraySlice.slice * int * string -> int

  (* `recvMsg (h, slice, flags, meta)` is `recvFrom` that also writes into
     `meta` what the socket was asked to tell.

     That is two bytes of its length, the source's address, then records of a
     type, a length and a value (docs/bytecode.md, `net_recvmsg`).

     Raises: `Subscript` where `meta` is shorter than `maxAddr + 2`. *)
  val recvMsg : int * Word8ArraySlice.slice * int * Word8Array.array -> int

  (* `sendMsg (h, slices, flags, meta)` sends the slices as one datagram, with
     the destination's address and the records of `meta`. *)
  val sendMsg : int * Word8VectorSlice.slice list * int * string -> int

  (* `recvBatch (h, a, runs, flags, meta)` receives up to one datagram into
     each run `(offset, length)` of `a`: how many came.

     It is one call where the system can. `meta` gets each one's length (4
     bytes), whether it was cut (1) and its source's address. At most 64
     runs. *)
  val recvBatch : int * Word8Array.array * (int * int) list * int * Word8Array.array -> int

  (* `sendBatch (h, datagrams, flags)` sends each slice to its address (the
     family 0: the socket's peer): how many went. At most 64. *)
  val sendBatch : int * (string * Word8VectorSlice.slice) list * int -> int

  (* `shutdown (h, how)` stops receiving (0), sending (1) or both (2). *)
  val shutdown : int * int -> int

  (* `close h` closes `h`. *)
  val close : int -> int

  (* `localAddr (h, out)` writes the address of `h` at the start of `out`: its
     length. *)
  val localAddr : int * Word8Array.array -> int

  (* `peerAddr (h, out)` writes the address at the other end. *)
  val peerAddr : int * Word8Array.array -> int

  (* `sendFile (h, fd, offset, n)` sends up to `n` bytes of the file `fd` from
     `offset` by the system's own copy: how many went; `ENOSYS` where the
     system has no such copy. *)
  val sendFile : int * int * Position.int * int -> int

  (* ---- Options *)

  (* The options of a socket, by Rune's numbers, which the layer turns into
     the system's own: `ENOPROTOOPT` where the system has no such option.

     A value is an `int`: 0 or 1 for a switch, seconds for `keepIdle` and
     `keepInterval`, milliseconds for `userTimeout`, an interface's index for
     `multicastInterface`. *)
  structure Opt :
  sig
    (* Bind an address that a closed connection still holds (POSIX's
       SO_REUSEADDR; on Windows, whose sockets do so already, remembered). *)
    val reuseAddr : int

    (* Several sockets bind one address and share what comes (Linux). *)
    val reusePort : int

    (* Probe a connection that is idle. *)
    val keepAlive : int

    (* The seconds idle before the first probe. *)
    val keepIdle : int

    (* The seconds between probes. *)
    val keepInterval : int

    (* The probes unanswered before the connection is dropped. *)
    val keepCount : int

    (* The bytes the system buffers for sending. *)
    val sendBuffer : int

    (* The bytes the system buffers for receiving. *)
    val receiveBuffer : int

    (* Send datagrams to a broadcast address. *)
    val broadcast : int

    (* SO_LINGER: read, 0 when off and the seconds plus 1 when on; set, the
       seconds, a negative number turning it off. *)
    val linger : int

    (* The error waiting on the socket, read and cleared: its number, 0 for
       none. *)
    val error : int

    (* The socket's kind (read only). *)
    val kind : int

    (* Send only from this device (Linux; `setOptBytes`, the device's name). *)
    val bindToDevice : int

    (* Send small writes at once (TCP_NODELAY). *)
    val noDelay : int

    (* The milliseconds sent data may go unacknowledged before the
       connection is dropped. *)
    val userTimeout : int

    (* The bytes not yet sent below which the socket is writable (Linux). *)
    val notSentLowWater : int

    (* Hold back partial segments (TCP_CORK, TCP_NOPUSH). *)
    val cork : int

    (* The queue of connections that bring data in their SYN (TCP Fast Open). *)
    val fastOpen : int

    (* An IPv6 socket that does not take IPv4. *)
    val v6Only : int

    (* The hop limit of what is sent (IP_TTL, IPV6_UNICAST_HOPS). *)
    val ttl : int

    (* The traffic class of what is sent, with its ECN bits (IP_TOS,
       IPV6_TCLASS). *)
    val trafficClass : int

    (* Send datagrams that may not be fragmented. *)
    val dontFragment : int

    (* The path's MTU, of a connected socket (read only). *)
    val mtu : int

    (* The hop limit of multicast datagrams sent. *)
    val multicastTtl : int

    (* Hear one's own multicast datagrams. *)
    val multicastLoop : int

    (* The interface multicast datagrams go out on, by index. *)
    val multicastInterface : int

    (* Join a group (`setOptBytes`: the interface (4 bytes), the group's
       address, then a source's or the family 0). *)
    val join : int

    (* Leave one, likewise. *)
    val leave : int

    (* Tell, of each datagram, the address it was sent to and the
       interface it came in on (`recvMsg`). *)
    val receivePacketInfo : int

    (* Tell each datagram's traffic class. *)
    val receiveTrafficClass : int

    (* Tell each datagram's hop limit. *)
    val receiveHopLimit : int

    (* The size of the segments a send is cut into by the system (GSO). *)
    val udpSegment : int

    (* Let the system join datagrams that come together (GRO). *)
    val udpGro : int

    (* What the system says of a connection (`getOptBytes`).

       That is the round trip and its variance in microseconds, 4 bytes each,
       the congestion window in bytes, 8, the segment's size, 4, and the
       segments sent again, 4. *)
    val tcpInfo : int

    (* The bytes a receive waits for. *)
    val receiveLowWater : int

    (* Out-of-band bytes come in the stream. *)
    val oobInline : int

    (* Send without routing. *)
    val dontRoute : int

    (* The system's debugging of the socket. *)
    val debug : int

    (* The bytes that can be read at once (read only). *)
    val nread : int

    (* Whether the next byte is the out-of-band mark (read only). *)
    val atMark : int

    (* The socket's domain, as `inet`, `inet6` or `unix` (read only). *)
    val domain : int

    (* No other socket may bind the address (Windows). *)
    val exclusiveAddrUse : int

    (* The peer's process, user and group (Linux; `getOptBytes`, 4 bytes
       each). *)
    val peerCredentials : int

    (* Whether the socket listens (read only). *)
    val acceptConn : int
  end

  (* `getOpt (h, opt)` is the value of `opt` on `h`. *)
  val getOpt : int * int -> int

  (* `setOpt (h, opt, v)` sets it. *)
  val setOpt : int * int * int -> int

  (* `setOptBytes (h, opt, v)` sets an option whose value is a record. *)
  val setOptBytes : int * int * string -> int

  (* `getOptBytes (h, opt, out)` reads one into `out`: its length. *)
  val getOptBytes : int * int * Word8Array.array -> int

  (* ---- Waiting *)

  (* `wait (h, events, limit)` waits until `h` is ready for the `events` or
     `limit` passes: the events seen; 0 at the limit.

     The events asked for are `readable`, `writable` and `priority`; those
     seen may also be `hangup` and `failed`. A limit `NONE` is no limit.

     Raises: `SML90.Interrupt` where the user's interrupt, caught
     (`Runtime.catchInterrupt`), ends the wait. *)
  val wait : int * int * Time.time option -> int

  (* A set of sockets waited on together: epoll on Linux, `poll` elsewhere in
     POSIX, `WSAPoll` on Windows.

     What it reports is level-triggered: a socket is reported at every wait
     while it is ready. A set belongs to the process that made it: after a
     fork, the child's calls fail with `EBADF`. *)
  structure Poller :
  sig
    (* `create portable` is a new set: with `portable`, the `poll` one. *)
    val create : bool -> int

    (* `control (p, h, events, token)` watches `h` for `events` under `token`
       (not negative); `events` 0 stops watching it. *)
    val control : int * int * int * int -> int

    (* `wait (p, out, limit)` waits until a socket of `p` is ready or `limit`
       passes: how many are.

       It writes into `out` a record of 8 bytes for each one ready: its
       token, then its events, big-endian. A socket that another fiber has
       `p` watch meanwhile is waited for as well, and where one closes `p`
       the wait is over and fails with `EBADF`.

       Raises: `SML90.Interrupt` as `NetSys.wait` raises it. *)
    val wait : int * Word8Array.array * Time.time option -> int

    (* `close p` frees `p`. *)
    val close : int -> int

    (* `backend p` is "epoll", "poll" or "wsapoll". *)
    val backend : int -> string
  end

  (* ---- Names *)

  (* What the resolver says when it has no answer, by a number.

     1 no such name, 2 try again, 3 failed, 4 the family, 5 the service, 6
     out of memory, 7 the flags, 8 the kind, 9 another reason. *)
  exception Resolver of int

  (* An answer of the resolver: a socket's kind, its protocol and the
     address. *)
  type resolved = {kind : int, protocol : int, address : string}

  (* `resolve {host, service, family, kind, flags}` is what getaddrinfo
     answers, in its order. The calling fiber waits for it, and no other.

     `family` is 0 any, 1 IPv4, 2 IPv6; `kind` 0 any, 1 stream, 2 datagram;
     `flags` the sum of 1 (passive), 2 (a numeric host), 4 (a numeric
     service), 8 (the families the machine has) and 16 (the canonical
     name).

     Raises: `Resolver`, or `OS.SysErr` where the system failed. *)
  val resolve : {host : string, service : string, family : int, kind : int, flags : int}
                -> {canonical : string option, results : resolved list}

  (* `nameInfo (addr, flags)` is the host and the service of an address, as
     getnameinfo gives them.

     `flags` is the sum of 1 (a numeric host), 2 (a numeric service), 4 (a
     name, or failure), 8 (a datagram's service) and 16 (no domain for a
     local host).

     Raises: `Resolver`, or `OS.SysErr`. *)
  val nameInfo : string * int -> string * string

  (* An interface of the machine.

     That is its name, its index, its flags (the sum of 1 up, 2 running, 4
     loopback, 8 multicast, 16 point-to-point and 32 broadcast), its MTU (0
     unknown), its hardware address and its addresses, each with the length
     of its prefix. *)
  type interface = {name : string, index : int, flags : int, mtu : int, hardware : string,
                    addresses : (int * string) list}

  (* `interfaces ()` is the machine's interfaces.

     Raises: `OS.SysErr` where the system will not say. *)
  val interfaces : unit -> interface list

  (* `interfaceIndex name` is the index of an interface, 0 where there is
     none. *)
  val interfaceIndex : string -> int

  (* `interfaceName i` is its name, "" where there is none. *)
  val interfaceName : int -> string

  (* `icmpEcho (addr, payload, limit, out)` is an echo of ICMP to `addr` made
     by the system itself (Windows): the length written to `out`.

     `out` gets the round trip in microseconds (4 bytes), the hop limit (1)
     and the address that answered. `ENOSYS` where a program makes the echo
     with a socket. *)
  val icmpEcho : string * string * Time.time option * Word8Array.array -> int

  (* ---- The Basis's sockets, and the collector *)

  (* `fromSocket s` is the handle of a socket of the Basis. *)
  val fromSocket : ('af, 'sock_type) Socket.sock -> int

  (* `toSocket h` is the Basis's socket of a handle, whose family and kind
     the caller vouches for. *)
  val toSocket : int -> ('af, 'sock_type) Socket.sock

  (* `ioDesc h` is the descriptor of `h`, for `OS.IO`. *)
  val ioDesc : int -> OS.IO.iodesc

  (* `stableBytes ()` is the least length of a byte array that the collector
     never moves, or `NONE` where any may move.

     Such an array is one a completion of the system could write into after
     the call that began it returns. *)
  val stableBytes : unit -> int option
end
