(* Sockets of the file system (and of Linux's abstract names): streams,
   whose connections are `NetConn`'s, a connected pair, the peer's
   credentials, and datagrams. Windows 10 has the streams of paths alone.

   Area: Networking and protocols

   See also: `NET_CONN`, `TCP` *)
signature UNIX_SOCKET =
sig
  (* A connection. *)
  type conn = NetConn.conn

  (* A listener. *)
  type listener = NetConn.listener

  (* A datagram socket of the file system. *)
  type dgram

  (* `connect path` is a connection to the socket at `path`. *)
  val connect : string -> conn

  (* `connectAbstract name` is a connection to a socket of Linux's abstract
     namespace. *)
  val connectAbstract : string -> conn

  (* `listen path` listens at `path`, which must not exist. *)
  val listen : string -> listener

  (* `listenAbstract name` listens at a name of the abstract namespace. *)
  val listenAbstract : string -> listener

  (* `pair ()` is two connections joined to each other. *)
  val pair : unit -> conn * conn

  (* `peerCredentials c` is the peer's process, user and group, where the
     system says (Linux). *)
  val peerCredentials : conn -> {pid : int, uid : int, gid : int} option

  (* `bindDgram path` is a datagram socket at `path`. *)
  val bindDgram : string -> dgram

  (* `sendTo (s, path, slice)` sends one datagram to the socket at `path`. *)
  val sendTo : dgram * string * Word8VectorSlice.slice -> unit

  (* `recvFrom (s, slice)` is the next datagram's length and the path of its
     sender ("" for none). *)
  val recvFrom : dgram * Word8ArraySlice.slice -> int * string

  (* `closeDgram s` closes `s`. *)
  val closeDgram : dgram -> unit
end
