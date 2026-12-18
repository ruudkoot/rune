(* TCP: connections to an address or to a host by name, and listeners.

   `connectHost` resolves the name and races the families as Happy Eyeballs
   v2 (RFC 8305) says: an attempt to the first address, another to the next
   address of the other family when the first has not answered within the
   attempt delay or has failed, and so on; the first connection made wins
   and the others are closed. A listener on `::` takes IPv4 as well
   (`IPV6_V6ONLY` off on every system), and reuses an address as POSIX does.

   Area: Networking and protocols

   See also: `NET_CONN`, `NET_RESOLVER`, `SOCK_OPT` *)
signature TCP =
sig
  (* A connection of TCP. *)
  type conn = NetConn.conn

  (* A listener of TCP. *)
  type listener = NetConn.listener

  (* `connect addr` is a connection to `addr`, waiting as long as the system
     does. *)
  val connect : SockAddr.t -> conn

  (* `connect' {remote, source, deadline, settings}` connects from `source`
     where given, with the settings applied before, by the deadline.

     Raises: `NetError.Error` with `Refused`, `TimedOut`, ... *)
  val connect' : {remote : SockAddr.t, source : SockAddr.t option, deadline : NetDeadline.t,
                  settings : SockOpt.setting list} -> conn

  (* `connectHost (host, port)` connects to `host` by the system's resolver,
     racing its addresses (RFC 8305), with no deadline. *)
  val connectHost : string * int -> conn

  (* `connectHost' {host, port, resolver, family, deadline, attemptDelay,
     settings}` is `connectHost` with each part given.

     `attemptDelay` is kept within 100 milliseconds and 2 seconds.

     Raises: `NetError.Error`: the resolver's, `TimedOut` at the deadline,
     or the last attempt's failure. *)
  val connectHost' : {host : string, port : int, resolver : NetResolver.resolver,
                      family : NetResolver.family, deadline : NetDeadline.t,
                      attemptDelay : Time.time, settings : SockOpt.setting list} -> conn

  (* The attempt delay RFC 8305 recommends, 250 milliseconds.

     Example: `defaultAttemptDelay = Time.fromMilliseconds 250` *)
  val defaultAttemptDelay : Time.time

  (* `listen addr` listens on `addr`, a port of 0 being one the system
     picks: a backlog of 1024, the address reusable as POSIX means it. *)
  val listen : SockAddr.t -> listener

  (* `listen' {addr, backlog, settings}` is `listen` with each part given. *)
  val listen' : {addr : SockAddr.t, backlog : int, settings : SockOpt.setting list} -> listener

  (* `listenAny port` listens on every address of the machine.

     That is one socket for both versions, or one for each where the system
     will not have one for both, or IPv4 alone where it has no IPv6. *)
  val listenAny : int -> listener

  (* `info c` is what the system says of the connection, `NONE` where it
     says nothing.

     That is the round trip and its variance, the congestion window and the
     segment's size in bytes, and the segments sent again. *)
  val info : conn -> {rtt : Time.time, rttVariance : Time.time, congestionWindow : int,
                      segmentSize : int, retransmits : int} option
end
