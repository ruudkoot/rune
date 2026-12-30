(* How the library waits: the one place that knows whether a wait stops the
   program (the driver of the system, `sync`, on the current runtime), a
   green thread (a driver of the concurrent runtime, later) or a simulated
   world (lib/net/sim's). Every operation of lib/net goes through the driver
   of the socket it acts on, which is the driver that was current when the
   socket was made (docs/plans/lib/net.md, D3, D4 and D13).

   A driver is a value: a record of operations. Each operation that may
   wait takes a deadline and waits for no longer; its `try` form never
   waits and is `NONE` where it would have to. When an operation returns or
   raises, the system no longer holds the buffer it was given, and one that
   raises `TimedOut` moved nothing. Readiness belongs to the driver: a
   program never waits for a socket to be readable and then reads, it
   reads. `poller` is the exception, for `NetLoop` and for descriptors the
   library did not make.

   This signature is for those who write drivers; a program uses `Tcp`,
   `Udp`, `UnixSocket`, `NetConn` and `NetLoop`.

   Area: Networking and protocols

   See also: `NET_CONN`, `NET_LOOP`, `NET_DEADLINE` *)
signature NET_DRIVER =
sig
  (* A socket, as the driver numbers it. *)
  type sock = int

  (* The domain of a socket: IPv4, IPv6, or the names of the file system. *)
  datatype domain = Inet | Inet6 | Local

  (* The kind of a socket. *)
  datatype kind = Stream | Dgram | Raw

  (* What the system says of a datagram it gave, as the socket was asked
     (`SockOpt.receivePacketInfo` and the others).

     That is its source, the address it was sent to and the interface it came
     in on, its traffic class with the ECN bits, its hop limit, whether it
     was cut to the buffer, and the size of the segments the system joined
     into it (GRO). *)
  type received = {source : SockAddr.t, destination : IpAddr.t option, interface : int option,
                   trafficClass : int option, hopLimit : int option, truncated : bool,
                   segmentSize : int option}

  (* What a datagram sent says of itself.

     That is its destination (`NONE`: the socket's peer), the source address
     and the interface to send it from, its traffic class, and the size of
     the segments the system cuts it into (GSO). *)
  type sending = {destination : SockAddr.t option, source : IpAddr.t option, interface : int option,
                  trafficClass : int option, segmentSize : int option}

  (* An interface of the machine, as a driver sees it. *)
  type interface = {name : string, index : int, up : bool, running : bool, loopback : bool,
                    multicast : bool, pointToPoint : bool, broadcast : bool, mtu : int option,
                    hardware : Word8Vector.vector, addresses : {addr : IpAddr.t, prefixLength : int} list}

  (* A set of sockets waited on together.

     `update (h, events, token)` watches `h` for the events (`readable`,
     `writable`; 0 forgets it) under a token; `wait (deadline, max)` waits
     until one is ready or the deadline passes and gives at most `max` pairs
     of a token and the events seen; `close` frees the set. *)
  type poller = {update : sock * int * int -> unit,
                 wait : NetDeadline.t * int -> (int * int) list,
                 close : unit -> unit}

  (* An echo of ICMP answered: the round trip, the hop limit of the answer
     where it is known, and who answered. *)
  type echo = {rtt : Time.time, hopLimit : int option, from : IpAddr.t}

  (* A driver: its operations. They raise `NetError.Error`. *)
  type t =
    {name : string,
     now : unit -> Time.time,
     sleep : NetDeadline.t -> unit,
     socket : domain * kind * int -> sock,
     socketPair : unit -> sock * sock,
     bind : sock * SockAddr.t -> unit,
     listen : sock * int -> unit,
     accept : sock * NetDeadline.t -> sock * SockAddr.t,
     tryAccept : sock -> (sock * SockAddr.t) option,
     connect : sock * SockAddr.t * NetDeadline.t -> unit,
     startConnect : sock * SockAddr.t -> bool,
     finishConnect : sock * SockAddr.t -> unit,
     recv : sock * Word8ArraySlice.slice * NetDeadline.t -> int,
     tryRecv : sock * Word8ArraySlice.slice -> int option,
     send : sock * Word8VectorSlice.slice list * NetDeadline.t -> int,
     trySend : sock * Word8VectorSlice.slice list -> int option,
     sendArr : sock * Word8ArraySlice.slice * NetDeadline.t -> int,
     recvFrom : sock * Word8ArraySlice.slice * NetDeadline.t -> int * SockAddr.t,
     tryRecvFrom : sock * Word8ArraySlice.slice -> (int * SockAddr.t) option,
     sendTo : sock * SockAddr.t * Word8VectorSlice.slice * NetDeadline.t -> int,
     trySendTo : sock * SockAddr.t * Word8VectorSlice.slice -> int option,
     recvMsg : sock * Word8ArraySlice.slice * NetDeadline.t -> int * received,
     sendMsg : sock * sending * Word8VectorSlice.slice list * NetDeadline.t -> int,
     recvBatch : sock * Word8ArraySlice.slice list * NetDeadline.t -> (int * SockAddr.t) list,
     sendBatch : sock * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -> int,
     shutdown : sock * int -> unit,
     close : sock -> unit,
     localAddr : sock -> SockAddr.t,
     peerAddr : sock -> SockAddr.t,
     getOpt : sock * int -> int,
     setOpt : sock * int * int -> unit,
     setOptBytes : sock * int * string -> unit,
     getOptBytes : sock * int * int -> Word8Vector.vector,
     poller : unit -> poller,
     resolve : {host : string, family : int, passive : bool} -> IpAddr.t list,
     reverse : IpAddr.t -> string list,
     interfaces : unit -> interface list,
     interfaceIndex : string -> int option,
     interfaceName : int -> string option,
     sendFile : sock * int * Position.int * int * NetDeadline.t -> int,
     icmpEcho : IpAddr.t * Word8Vector.vector * NetDeadline.t -> echo option}

  (* A poller's event: something to read, or the end of the stream. *)
  val readable : int

  (* A poller's event: room to write. *)
  val writable : int

  (* A poller's event seen: the other end has gone. *)
  val hangup : int

  (* A poller's event seen: an error waits on the socket. *)
  val failed : int

  (* The driver of the system's sockets on the current runtime.

     Its sockets are in non-blocking mode; each operation is tried and, where
     it would wait, the one socket is waited on (`NetSys.wait`), so that
     waiting stops the program until the socket is ready or the deadline
     passes (D3). Name lookups block the program and keep no deadline. *)
  val sync : t

  (* `current ()` is the driver new sockets, loops and lookups are made
     with: `sync`, unless `using` says otherwise. *)
  val current : unit -> t

  (* `using (d, f)` is `f ()` with `d` current, and its clock the deadlines',
     put back when `f` returns or raises.

     That holds for the fiber that calls it alone: one that `f` spawns starts
     with `sync`, and calls `using` itself. *)
  val using : t * (unit -> 'a) -> 'a

  (* `fail (operation, r, address)` raises the error of NetSys's negative
     result `r` as `NetError.Error`. *)
  val fail : string * int * SockAddr.t option -> 'a
end
