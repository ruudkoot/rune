(* An event loop: operations begun now whose results come later, to a
   function, so that one fiber serves many sockets at once
   (docs/plans/lib/net.md, D5). A program may also give each socket a fiber
   of its own (`Fiber`) and call `NetConn` there, whose waits hold up no other.

   An operation of a loop is begun at once and completes in `run`, where its
   function is called exactly once with its outcome: `Done` with what it
   gives, or `Failed`; a cancelled one with `Failed {kind = Cancelled, ...}`,
   one that passed its socket's deadline with `TimedOut`, one whose socket
   was closed with `Closed`. Functions are never called inside the call
   that begins their operation. Operations on one socket in one direction
   complete in the order they were begun.

   How the loop waits is its driver's: readiness of the system's sockets
   (epoll, poll, WSAPoll) for the driver of the system, a virtual clock in a
   simulated network. A function that waits itself -- a call of `NetConn`
   rather than of the loop -- stops the whole loop while it waits. An
   exception a function raises leaves `run`, and the loop may be run again.

   Area: Networking and protocols

   See also: `NET_CONN`, `UDP`, `NET_DRIVER` *)
signature NET_LOOP =
sig
  (* A loop. *)
  type loop

  (* An operation or a timer begun: what `cancel` takes. *)
  type ticket

  (* `create ()` is a loop of the current driver. *)
  val create : unit -> loop

  (* `run l` runs the loop until nothing is left to do -- no operation, no
     timer, no deferred function -- or until `stop l`. *)
  val run : loop -> unit

  (* `runUntil (l, d)` runs the loop until nothing is left to do, `stop l`, or
     the deadline `d`. *)
  val runUntil : loop * NetDeadline.t -> unit

  (* `runOnce (l, d)` is one step of `run`: what is ready is called, the loop
     waits once, at most until `d`, and what that made ready is called.

     It is for a program or a simulation that runs the loop among other
     things. *)
  val runOnce : loop * NetDeadline.t -> unit

  (* `stop l` ends `run` once the function running returns. *)
  val stop : loop -> unit

  (* `pending l` is how many operations and timers wait. *)
  val pending : loop -> int

  (* `defer (l, f)` calls `f` in `run`, after what is ready now. *)
  val defer : loop * (unit -> unit) -> unit

  (* `after (l, d, f)` calls `f` once `d` has passed. *)
  val after : loop * Time.time * (unit -> unit) -> ticket

  (* `every (l, d, f)` calls `f` every `d`, until cancelled. *)
  val every : loop * Time.time * (unit -> unit) -> ticket

  (* `cancel t` cancels the operation or timer `t`: an operation's function
     is called with `Cancelled`, a timer's never. One that has completed is
     left as it is. *)
  val cancel : ticket -> unit

  (* `ticket onCancel` creates a `ticket` whose `cancel` invokes `onCancel` once, for higher-level protocols built on `NetLoop`. *)
  val ticket : (unit -> unit) -> ticket

  (* `accept (l, listener, k)` gives `k` the next connection made to the
     listener. *)
  val accept : loop * NetConn.listener * (NetConn.conn NetError.outcome -> unit) -> ticket

  (* `acceptEach (l, listener, k)` gives `k` every connection made to the
     listener, until cancelled.

     Where the program has no descriptor left, `k` is told (`TooManyOpen`)
     and the loop waits before it accepts again, from 1 millisecond to 1
     second. *)
  val acceptEach : loop * NetConn.listener * (NetConn.conn NetError.outcome -> unit) -> ticket

  (* `connect (l, {remote, deadline, settings}, k)` gives `k` a connection to
     `remote` of TCP or of the file system. *)
  val connect : loop * {remote : SockAddr.t, deadline : NetDeadline.t, settings : SockOpt.setting list}
                * (NetConn.conn NetError.outcome -> unit) -> ticket

  (* `connectHost (l, {host, port, resolver, deadline}, k)` resolves `host`
     and races its addresses (RFC 8305) as `Tcp.connectHost` does.

     The system's resolver answers before the call returns, waiting itself. *)
  val connectHost : loop * {host : string, port : int, resolver : NetResolver.resolver, deadline : NetDeadline.t}
                    * (NetConn.conn NetError.outcome -> unit) -> ticket

  (* `read (l, c, slice, k)` gives `k` how many bytes were read into `slice`,
     0 at the end of the stream, by the connection's read deadline. *)
  val read : loop * NetConn.conn * Word8ArraySlice.slice * (int NetError.outcome -> unit) -> ticket

  (* `write (l, c, slices, k)` writes all of the slices, in order, by the
     connection's write deadline, then calls `k`.

     One that fails, or is cancelled, may have written a part: `transferred`
     is how many bytes. *)
  val write : loop * NetConn.conn * Word8VectorSlice.slice list * (unit NetError.outcome -> unit) -> ticket

  (* `recvFrom (l, s, slice, k)` gives `k` the next datagram's length and
     source. *)
  val recvFrom : loop * Udp.socket * Word8ArraySlice.slice * ((int * SockAddr.t) NetError.outcome -> unit) -> ticket

  (* `sendTo (l, s, addr, slice, k)` sends one datagram, whole. *)
  val sendTo : loop * Udp.socket * SockAddr.t * Word8VectorSlice.slice * (unit NetError.outcome -> unit) -> ticket

  (* `watch (l, d, {read, write}, f)` calls `f` each time the descriptor `d`
     is ready, until cancelled.

     The descriptor is one the library did not make: standard input, a pipe,
     a socket of the Basis. Windows watches sockets alone.

     Raises: `NetError.Error` where the driver cannot watch `d`. *)
  val watch : loop * OS.IO.iodesc * {read : bool, write : bool} * (unit -> unit) -> ticket
end
