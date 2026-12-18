(* The options of sockets as typed keys: `NetConn.get (c, SockOpt.noDelay)`
   is a `bool`, and a setting is a key with its value, given to a socket as
   it is made (`Tcp.connect'`) or set later (`NetConn.set`). A system that
   has no such option raises `NetError.Error` with `Unsupported`.

   Area: Networking and protocols

   See also: `NET_CONN`, `TCP`, `UDP` *)
signature SOCK_OPT =
sig
  (* An option whose value is an `'a`. *)
  type 'a key

  (* An option with its value. *)
  type setting

  (* `set (k, v)` is the setting of `k` to `v`. *)
  val set : 'a key * 'a -> setting

  (* `name k` is the option's name, for messages.

     Example: `name noDelay = "noDelay"` *)
  val name : 'a key -> string

  (* `read (k, d, h)` is the value of `k` on the socket `h` of the driver
     `d`: the way the library reads an option, for drivers and their tests. *)
  val read : 'a key * NetDriver.t * NetDriver.sock -> 'a

  (* `apply (s, d, h)` sets `s` on the socket `h` of the driver `d`. *)
  val apply : setting * NetDriver.t * NetDriver.sock -> unit

  (* ---- The socket *)

  (* Bind an address that a closed connection still holds, as POSIX means
     it (SO_REUSEADDR; Windows' sockets do so already). *)
  val reuseAddress : bool key

  (* Several sockets bind one address and share what comes (Linux's
     SO_REUSEPORT). *)
  val reusePort : bool key

  (* No other socket may bind the address (Windows' SO_EXCLUSIVEADDRUSE). *)
  val exclusiveAddress : bool key

  (* Probe a connection that is idle. *)
  val keepAlive : bool key

  (* How long a connection is idle before the first probe. *)
  val keepAliveIdle : Time.time key

  (* The time between probes. *)
  val keepAliveInterval : Time.time key

  (* The probes unanswered before the connection is dropped. *)
  val keepAliveCount : int key

  (* The bytes the system buffers for sending. *)
  val sendBuffer : int key

  (* The bytes the system buffers for receiving. *)
  val receiveBuffer : int key

  (* How long a close waits for what is not yet sent (`NONE`: it does not
     wait). *)
  val linger : Time.time option key

  (* Send datagrams to a broadcast address. *)
  val broadcast : bool key

  (* Send only from this device (Linux). *)
  val bindDevice : string key

  (* ---- TCP *)

  (* Send small writes at once (TCP_NODELAY). *)
  val noDelay : bool key

  (* How long sent data may go unacknowledged before the connection is
     dropped. *)
  val userTimeout : Time.time key

  (* The bytes not yet sent below which the socket counts as writable
     (Linux). *)
  val notSentLowWater : int key

  (* Hold back partial segments until this is off again (TCP_CORK). *)
  val cork : bool key

  (* The connections a listener queues that bring data with their SYN (TCP
     Fast Open, RFC 7413). *)
  val fastOpen : int key

  (* ---- IP *)

  (* An IPv6 socket that does not take IPv4. *)
  val v6Only : bool key

  (* The hop limit of what is sent. *)
  val ttl : int key

  (* The traffic class of what is sent, with its ECN bits. *)
  val trafficClass : int key

  (* Datagrams may not be fragmented. *)
  val dontFragment : bool key

  (* The MTU of a connected socket's path (read only: setting it raises
     `Unsupported`). *)
  val pathMtu : int key

  (* The hop limit of multicast datagrams sent. *)
  val multicastTtl : int key

  (* Hear one's own multicast datagrams. *)
  val multicastLoop : bool key

  (* The interface multicast datagrams go out on, by index. *)
  val multicastInterface : int key

  (* Say, of each datagram, where it was sent and the interface it came in
     on (`Udp.recvMsg`). *)
  val receivePacketInfo : bool key

  (* Say each datagram's traffic class. *)
  val receiveTrafficClass : bool key

  (* Say each datagram's hop limit. *)
  val receiveHopLimit : bool key

  (* The segments a datagram sent is cut into by the system (GSO, Linux). *)
  val udpSegment : int key

  (* Let the system join datagrams that come together (GRO, Linux). *)
  val udpGro : bool key

  (* The error waiting on the socket, read and cleared (read only). *)
  val pendingError : NetError.kind option key
end
