# signature NET_LOOP

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **NET_LOOP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/net/loop\_sig.sml](../../../../lib/net/loop_sig.sml) |

## Synopsis

```sml
signature NET_LOOP
structure NetLoop :> NET_LOOP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetLoop`](../str/NetLoop.md) | A loop keeps, for each socket it waits on, the operations waiting to read and to write, in order; the socket is watched by the driver's poller for the directions that have one, and only while they have one, so that the poller is changed only when a queue empties or fills (docs/plans/lib/net.md, D5). An operation is tried when it is begun, if none is ahead of it, and again whenever its socket is ready; readiness is a hint, and an operation that would wait waits again. Timers are a binary heap on the driver's clock. | [lib/net/loop.sml](../../../../lib/net/loop.sml) |

An event loop: operations begun now whose results come later, to a
function, so that one fiber serves many sockets at once
(docs/plans/lib/net.md, D5). A program may also give each socket a fiber
of its own ([`Fiber`](../../basis/str/Fiber.md)) and call [`NetConn`](../str/NetConn.md) there, whose waits hold up no other.

An operation of a loop is begun at once and completes in [`run`](#val-run), where its
function is called exactly once with its outcome: `Done` with what it
gives, or `Failed`; a cancelled one with `Failed {kind = Cancelled, ...}`,
one that passed its socket's deadline with `TimedOut`, one whose socket
was closed with `Closed`. Functions are never called inside the call
that begins their operation. Operations on one socket in one direction
complete in the order they were begun.

How the loop waits is its driver's: readiness of the system's sockets
(epoll, poll, WSAPoll) for the driver of the system, a virtual clock in a
simulated network. A function that waits itself -- a call of [`NetConn`](../str/NetConn.md)
rather than of the loop -- stops the whole loop while it waits. An
exception a function raises leaves [`run`](#val-run), and the loop may be run again.

## Interface

<pre>
signature NET_LOOP =
sig
  type <a href="#type-loop">loop</a>
  type <a href="#type-ticket">ticket</a>
  val <a href="#val-create">create</a> : unit -&gt; loop
  val <a href="#val-run">run</a> : loop -&gt; unit
  val <a href="#val-rununtil">runUntil</a> : loop * NetDeadline.t -&gt; unit
  val <a href="#val-runonce">runOnce</a> : loop * NetDeadline.t -&gt; unit
  val <a href="#val-stop">stop</a> : loop -&gt; unit
  val <a href="#val-pending">pending</a> : loop -&gt; int
  val <a href="#val-defer">defer</a> : loop * (unit -&gt; unit) -&gt; unit
  val <a href="#val-after">after</a> : loop * Time.time * (unit -&gt; unit) -&gt; ticket
  val <a href="#val-every">every</a> : loop * Time.time * (unit -&gt; unit) -&gt; ticket
  val <a href="#val-cancel">cancel</a> : ticket -&gt; unit
  val <a href="#val-ticket">ticket</a> : (unit -&gt; unit) -&gt; ticket
  val <a href="#val-accept">accept</a> : loop * NetConn.listener * (NetConn.conn NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-accepteach">acceptEach</a> : loop * NetConn.listener * (NetConn.conn NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-connect">connect</a> : loop * {<a href="#fld-connect.remote">remote</a> : SockAddr.t, <a href="#fld-connect.deadline">deadline</a> : NetDeadline.t, <a href="#fld-connect.settings">settings</a> : SockOpt.setting list}
                * (NetConn.conn NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-connecthost">connectHost</a> : loop * {<a href="#fld-connecthost.host">host</a> : string, <a href="#fld-connecthost.port">port</a> : int, <a href="#fld-connecthost.resolver">resolver</a> : NetResolver.resolver, <a href="#fld-connecthost.deadline">deadline</a> : NetDeadline.t}
                    * (NetConn.conn NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-read">read</a> : loop * NetConn.conn * Word8ArraySlice.slice * (int NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-write">write</a> : loop * NetConn.conn * Word8VectorSlice.slice list * (unit NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-recvfrom">recvFrom</a> : loop * Udp.socket * Word8ArraySlice.slice * ((int * SockAddr.t) NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-sendto">sendTo</a> : loop * Udp.socket * SockAddr.t * Word8VectorSlice.slice * (unit NetError.outcome -&gt; unit) -&gt; ticket
  val <a href="#val-watch">watch</a> : loop * OS.IO.iodesc * {<a href="#fld-watch.read">read</a> : bool, <a href="#fld-watch.write">write</a> : bool} * (unit -&gt; unit) -&gt; ticket
end
</pre>

### <a name="type-loop"></a>`loop`

```sml
type loop
```

A loop.

### <a name="type-ticket"></a>`ticket`

```sml
type ticket
```

An operation or a timer begun: what [`cancel`](#val-cancel) takes.

### <a name="val-create"></a>`create`

```sml
val create : unit -> loop
```

`create ()` is a loop of the current driver.

### <a name="val-run"></a>`run`

```sml
val run : loop -> unit
```

`run l` runs the loop until nothing is left to do -- no operation, no
timer, no deferred function -- or until `stop l`.

### <a name="val-rununtil"></a>`runUntil`

```sml
val runUntil : loop * NetDeadline.t -> unit
```

`runUntil (l, d)` runs the loop until nothing is left to do, `stop l`, or
the deadline `d`.

### <a name="val-runonce"></a>`runOnce`

```sml
val runOnce : loop * NetDeadline.t -> unit
```

`runOnce (l, d)` is one step of [`run`](#val-run): what is ready is called, the loop
waits once, at most until `d`, and what that made ready is called.

It is for a program or a simulation that runs the loop among other
things.

### <a name="val-stop"></a>`stop`

```sml
val stop : loop -> unit
```

`stop l` ends [`run`](#val-run) once the function running returns.

### <a name="val-pending"></a>`pending`

```sml
val pending : loop -> int
```

`pending l` is how many operations and timers wait.

### <a name="val-defer"></a>`defer`

```sml
val defer : loop * (unit -> unit) -> unit
```

`defer (l, f)` calls `f` in [`run`](#val-run), after what is ready now.

### <a name="val-after"></a>`after`

```sml
val after : loop * Time.time * (unit -> unit) -> ticket
```

`after (l, d, f)` calls `f` once `d` has passed.

### <a name="val-every"></a>`every`

```sml
val every : loop * Time.time * (unit -> unit) -> ticket
```

`every (l, d, f)` calls `f` every `d`, until cancelled.

### <a name="val-cancel"></a>`cancel`

```sml
val cancel : ticket -> unit
```

`cancel t` cancels the operation or timer `t`: an operation's function
is called with `Cancelled`, a timer's never. One that has completed is
left as it is.

### <a name="val-ticket"></a>`ticket`

```sml
val ticket : (unit -> unit) -> ticket
```

`ticket onCancel` creates a [`ticket`](#val-ticket) whose [`cancel`](#val-cancel) invokes `onCancel` once, for higher-level protocols built on [`NetLoop`](../str/NetLoop.md).

### <a name="val-accept"></a>`accept`

```sml
val accept : loop * NetConn.listener * (NetConn.conn NetError.outcome -> unit) -> ticket
```

`accept (l, listener, k)` gives `k` the next connection made to the
listener.

### <a name="val-accepteach"></a>`acceptEach`

```sml
val acceptEach : loop * NetConn.listener * (NetConn.conn NetError.outcome -> unit) -> ticket
```

`acceptEach (l, listener, k)` gives `k` every connection made to the
listener, until cancelled.

Where the program has no descriptor left, `k` is told (`TooManyOpen`)
and the loop waits before it accepts again, from 1 millisecond to 1
second.

### <a name="val-connect"></a>`connect`

```sml
val connect : loop * {remote : SockAddr.t, deadline : NetDeadline.t, settings : SockOpt.setting list}
              * (NetConn.conn NetError.outcome -> unit) -> ticket
```

`connect (l, {remote, deadline, settings}, k)` gives `k` a connection to
`remote` of TCP or of the file system.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connect.remote"></a>`remote` | `SockAddr.t` |  |
| <a name="fld-connect.deadline"></a>`deadline` | `NetDeadline.t` |  |
| <a name="fld-connect.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-connecthost"></a>`connectHost`

```sml
val connectHost : loop * {host : string, port : int, resolver : NetResolver.resolver, deadline : NetDeadline.t}
                  * (NetConn.conn NetError.outcome -> unit) -> ticket
```

`connectHost (l, {host, port, resolver, deadline}, k)` resolves `host`
and races its addresses (RFC 8305) as [`Tcp.connectHost`](../sig/TCP.md#val-connecthost) does.

The system's resolver answers before the call returns, waiting itself.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connecthost.host"></a>`host` | `string` |  |
| <a name="fld-connecthost.port"></a>`port` | `int` |  |
| <a name="fld-connecthost.resolver"></a>`resolver` | `NetResolver.resolver` |  |
| <a name="fld-connecthost.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-read"></a>`read`

```sml
val read : loop * NetConn.conn * Word8ArraySlice.slice * (int NetError.outcome -> unit) -> ticket
```

`read (l, c, slice, k)` gives `k` how many bytes were read into `slice`,
0 at the end of the stream, by the connection's read deadline.

### <a name="val-write"></a>`write`

```sml
val write : loop * NetConn.conn * Word8VectorSlice.slice list * (unit NetError.outcome -> unit) -> ticket
```

`write (l, c, slices, k)` writes all of the slices, in order, by the
connection's write deadline, then calls `k`.

One that fails, or is cancelled, may have written a part: `transferred`
is how many bytes.

### <a name="val-recvfrom"></a>`recvFrom`

```sml
val recvFrom : loop * Udp.socket * Word8ArraySlice.slice * ((int * SockAddr.t) NetError.outcome -> unit) -> ticket
```

`recvFrom (l, s, slice, k)` gives `k` the next datagram's length and
source.

### <a name="val-sendto"></a>`sendTo`

```sml
val sendTo : loop * Udp.socket * SockAddr.t * Word8VectorSlice.slice * (unit NetError.outcome -> unit) -> ticket
```

`sendTo (l, s, addr, slice, k)` sends one datagram, whole.

### <a name="val-watch"></a>`watch`

```sml
val watch : loop * OS.IO.iodesc * {read : bool, write : bool} * (unit -> unit) -> ticket
```

`watch (l, d, {read, write}, f)` calls `f` each time the descriptor `d`
is ready, until cancelled.

The descriptor is one the library did not make: standard input, a pipe,
a socket of the Basis. Windows watches sockets alone.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) where the driver cannot watch `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-watch.read"></a>`read` | `bool` |  |
| <a name="fld-watch.write"></a>`write` | `bool` |  |

## See also

[`NET_CONN`](../sig/NET_CONN.md), [`UDP`](../sig/UDP.md), [`NET_DRIVER`](../sig/NET_DRIVER.md)

---

<sub>Generated by runedoc from lib/net/loop\_sig.sml; do not edit.</sub>
