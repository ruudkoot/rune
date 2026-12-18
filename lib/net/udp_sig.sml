(* UDP: datagrams to and from addresses, each whole or not at all; what
   the system can say of each (where it was sent, on which interface, with
   which traffic class and hop limit, whether it was cut); batches of them
   in one call where the system can; and multicast groups, any source or one
   (RFC 3678).

   Area: Networking and protocols

   See also: `SOCK_OPT`, `NET_LOOP` *)
signature UDP =
sig
  (* A datagram socket. *)
  type socket

  (* What the system says of a datagram received. *)
  type received = NetDriver.received

  (* What a datagram sent says. *)
  type sending = NetDriver.sending

  (* `bind addr` is a socket bound to `addr`; a port of 0 is one the system
     picks. *)
  val bind : SockAddr.t -> socket

  (* `bind' {addr, settings}` is `bind` with the settings applied first. *)
  val bind' : {addr : SockAddr.t, settings : SockOpt.setting list} -> socket

  (* `unbound v` is a socket of the version `v` that the system binds when
     it first sends. *)
  val unbound : IpAddr.version -> socket

  (* `connect (s, addr)` makes `addr` the socket's peer: it sends there
     (`send`) and hears no other. *)
  val connect : socket * SockAddr.t -> unit

  (* `sendTo (s, addr, slice)` sends one datagram, whole.

     Raises: `NetError.Error` with `MessageTooLong` where it does not fit. *)
  val sendTo : socket * SockAddr.t * Word8VectorSlice.slice -> unit

  (* `send (s, slice)` sends one datagram to the peer. *)
  val send : socket * Word8VectorSlice.slice -> unit

  (* `recvFrom (s, slice)` is the next datagram's length and source, waiting
     for one; what does not fit the slice is lost (`recvMsg` says so). *)
  val recvFrom : socket * Word8ArraySlice.slice -> int * SockAddr.t

  (* `recv (s, slice)` is the next datagram's length. *)
  val recv : socket * Word8ArraySlice.slice -> int

  (* `recvMsg (s, slice)` is `recvFrom` with what the system says of the
     datagram, as the socket was asked (`SockOpt.receivePacketInfo`, ...). *)
  val recvMsg : socket * Word8ArraySlice.slice -> int * received

  (* `sendMsg (s, sending, slices)` sends the slices as one datagram, from
     the source and interface given. *)
  val sendMsg : socket * sending * Word8VectorSlice.slice list -> unit

  (* `recvBatch (s, slices)` receives up to one datagram into each slice,
     waiting for the first: what came, in order.

     Slices of one array are received in one call where the system can. *)
  val recvBatch : socket * Word8ArraySlice.slice list -> (int * SockAddr.t) list

  (* `sendBatch (s, datagrams)` sends each slice to its address, in one call
     where the system can: how many went. *)
  val sendBatch : socket * (SockAddr.t * Word8VectorSlice.slice) list -> int

  (* `join (s, {group, interface, source})` joins a multicast group on an
     interface (`NONE`: the system's choice), for every source or only
     `source`. *)
  val join : socket * {group : IpAddr.t, interface : int option, source : IpAddr.t option} -> unit

  (* `leave (s, membership)` leaves it. *)
  val leave : socket * {group : IpAddr.t, interface : int option, source : IpAddr.t option} -> unit

  (* `localAddr s` is the socket's address. *)
  val localAddr : socket -> SockAddr.t

  (* `getReadDeadline s` is the current receive deadline on `s`. *)
  val getReadDeadline : socket -> NetDeadline.t

  (* `getWriteDeadline s` is the current send deadline on `s`. *)
  val getWriteDeadline : socket -> NetDeadline.t

  (* `setReadDeadline (s, d)` sets the deadline of every receive. *)
  val setReadDeadline : socket * NetDeadline.t -> unit

  (* `setWriteDeadline (s, d)` sets the deadline of every send. *)
  val setWriteDeadline : socket * NetDeadline.t -> unit

  (* `get (s, k)` is the value of the option `k`. *)
  val get : socket * 'a SockOpt.key -> 'a

  (* `set (s, k, v)` sets it. *)
  val set : socket * 'a SockOpt.key * 'a -> unit

  (* `close s` closes `s`; again, it does nothing. *)
  val close : socket -> unit

  (* `isClosed s` is whether `s` has been closed. *)
  val isClosed : socket -> bool
end
