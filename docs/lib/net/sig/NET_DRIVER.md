# signature NET_DRIVER

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **NET_DRIVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/net/driver\_sig.sml](../../../../lib/net/driver_sig.sml) |

## Synopsis

```sml
signature NET_DRIVER
structure NetDriver :> NET_DRIVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetDriver`](../str/NetDriver.md) | The driver of the system's sockets ([`sync`](#val-sync)) is the only code of the library that names NetSys's calls that move data or wait (R1 of docs/plans/lib/net.md): every other structure goes through a driver. | [lib/net/driver.sml](../../../../lib/net/driver.sml) |

How the library waits: the one place that knows whether a wait stops the
program (the driver of the system, [`sync`](#val-sync), on the current runtime), a
green thread (a driver of the concurrent runtime, later) or a simulated
world (lib/net/sim's). Every operation of lib/net goes through the driver
of the socket it acts on, which is the driver that was current when the
socket was made (docs/plans/lib/net.md, D3, D4 and D13).

A driver is a value: a record of operations. Each operation that may
wait takes a deadline and waits for no longer; its `try` form never
waits and is [`NONE`](../sig/NET_DEADLINE.md#val-never) where it would have to. When an operation returns or
raises, the system no longer holds the buffer it was given, and one that
raises `TimedOut` moved nothing. Readiness belongs to the driver: a
program never waits for a socket to be readable and then reads, it
reads. [`poller`](#type-poller) is the exception, for [`NetLoop`](../str/NetLoop.md) and for descriptors the
library did not make.

This signature is for those who write drivers; a program uses [`Tcp`](../str/Tcp.md),
[`Udp`](../str/Udp.md), [`UnixSocket`](../str/UnixSocket.md), [`NetConn`](../str/NetConn.md) and [`NetLoop`](../str/NetLoop.md).

## Interface

<pre>
signature NET_DRIVER =
sig
  type <a href="#type-sock">sock</a> = int
  datatype <a href="#type-domain">domain</a> = <a href="#con-inet">Inet</a> | <a href="#con-inet6">Inet6</a> | <a href="#con-local">Local</a>
  datatype <a href="#type-kind">kind</a> = <a href="#con-stream">Stream</a> | <a href="#con-dgram">Dgram</a> | <a href="#con-raw">Raw</a>
  type <a href="#type-received">received</a> = {<a href="#fld-received.source">source</a> : SockAddr.t, <a href="#fld-received.destination">destination</a> : IpAddr.t option, <a href="#fld-received.interface">interface</a> : int option,
                   <a href="#fld-received.trafficclass">trafficClass</a> : int option, <a href="#fld-received.hoplimit">hopLimit</a> : int option, <a href="#fld-received.truncated">truncated</a> : bool,
                   <a href="#fld-received.segmentsize">segmentSize</a> : int option}
  type <a href="#type-sending">sending</a> = {<a href="#fld-sending.destination">destination</a> : SockAddr.t option, <a href="#fld-sending.source">source</a> : IpAddr.t option, <a href="#fld-sending.interface">interface</a> : int option,
                  <a href="#fld-sending.trafficclass">trafficClass</a> : int option, <a href="#fld-sending.segmentsize">segmentSize</a> : int option}
  type <a href="#type-interface">interface</a> = {<a href="#fld-interface.name">name</a> : string, <a href="#fld-interface.index">index</a> : int, <a href="#fld-interface.up">up</a> : bool, <a href="#fld-interface.running">running</a> : bool, <a href="#fld-interface.loopback">loopback</a> : bool,
                    <a href="#fld-interface.multicast">multicast</a> : bool, <a href="#fld-interface.pointtopoint">pointToPoint</a> : bool, <a href="#fld-interface.broadcast">broadcast</a> : bool, <a href="#fld-interface.mtu">mtu</a> : int option,
                    <a href="#fld-interface.hardware">hardware</a> : Word8Vector.vector, <a href="#fld-interface.addresses">addresses</a> : {addr : IpAddr.t, prefixLength : int} list}
  type <a href="#type-poller">poller</a> = {<a href="#fld-poller.update">update</a> : sock * int * int -&gt; unit,
                 <a href="#fld-poller.wait">wait</a> : NetDeadline.t * int -&gt; (int * int) list,
                 <a href="#fld-poller.close">close</a> : unit -&gt; unit}
  type <a href="#type-echo">echo</a> = {<a href="#fld-echo.rtt">rtt</a> : Time.time, <a href="#fld-echo.hoplimit">hopLimit</a> : int option, <a href="#fld-echo.from">from</a> : IpAddr.t}
  type <a href="#type-t">t</a> =
    {<a href="#fld-t.name">name</a> : string,
     <a href="#fld-t.now">now</a> : unit -&gt; Time.time,
     <a href="#fld-t.sleep">sleep</a> : NetDeadline.t -&gt; unit,
     <a href="#fld-t.socket">socket</a> : domain * kind * int -&gt; sock,
     <a href="#fld-t.socketpair">socketPair</a> : unit -&gt; sock * sock,
     <a href="#fld-t.bind">bind</a> : sock * SockAddr.t -&gt; unit,
     <a href="#fld-t.listen">listen</a> : sock * int -&gt; unit,
     <a href="#fld-t.accept">accept</a> : sock * NetDeadline.t -&gt; sock * SockAddr.t,
     <a href="#fld-t.tryaccept">tryAccept</a> : sock -&gt; (sock * SockAddr.t) option,
     <a href="#fld-t.connect">connect</a> : sock * SockAddr.t * NetDeadline.t -&gt; unit,
     <a href="#fld-t.startconnect">startConnect</a> : sock * SockAddr.t -&gt; bool,
     <a href="#fld-t.finishconnect">finishConnect</a> : sock * SockAddr.t -&gt; unit,
     <a href="#fld-t.recv">recv</a> : sock * Word8ArraySlice.slice * NetDeadline.t -&gt; int,
     <a href="#fld-t.tryrecv">tryRecv</a> : sock * Word8ArraySlice.slice -&gt; int option,
     <a href="#fld-t.send">send</a> : sock * Word8VectorSlice.slice list * NetDeadline.t -&gt; int,
     <a href="#fld-t.trysend">trySend</a> : sock * Word8VectorSlice.slice list -&gt; int option,
     <a href="#fld-t.sendarr">sendArr</a> : sock * Word8ArraySlice.slice * NetDeadline.t -&gt; int,
     <a href="#fld-t.recvfrom">recvFrom</a> : sock * Word8ArraySlice.slice * NetDeadline.t -&gt; int * SockAddr.t,
     <a href="#fld-t.tryrecvfrom">tryRecvFrom</a> : sock * Word8ArraySlice.slice -&gt; (int * SockAddr.t) option,
     <a href="#fld-t.sendto">sendTo</a> : sock * SockAddr.t * Word8VectorSlice.slice * NetDeadline.t -&gt; int,
     <a href="#fld-t.trysendto">trySendTo</a> : sock * SockAddr.t * Word8VectorSlice.slice -&gt; int option,
     <a href="#fld-t.recvmsg">recvMsg</a> : sock * Word8ArraySlice.slice * NetDeadline.t -&gt; int * received,
     <a href="#fld-t.sendmsg">sendMsg</a> : sock * sending * Word8VectorSlice.slice list * NetDeadline.t -&gt; int,
     <a href="#fld-t.recvbatch">recvBatch</a> : sock * Word8ArraySlice.slice list * NetDeadline.t -&gt; (int * SockAddr.t) list,
     <a href="#fld-t.sendbatch">sendBatch</a> : sock * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -&gt; int,
     <a href="#fld-t.shutdown">shutdown</a> : sock * int -&gt; unit,
     <a href="#fld-t.close">close</a> : sock -&gt; unit,
     <a href="#fld-t.localaddr">localAddr</a> : sock -&gt; SockAddr.t,
     <a href="#fld-t.peeraddr">peerAddr</a> : sock -&gt; SockAddr.t,
     <a href="#fld-t.getopt">getOpt</a> : sock * int -&gt; int,
     <a href="#fld-t.setopt">setOpt</a> : sock * int * int -&gt; unit,
     <a href="#fld-t.setoptbytes">setOptBytes</a> : sock * int * string -&gt; unit,
     <a href="#fld-t.getoptbytes">getOptBytes</a> : sock * int * int -&gt; Word8Vector.vector,
     <a href="#fld-t.poller">poller</a> : unit -&gt; poller,
     <a href="#fld-t.resolve">resolve</a> : {host : string, family : int, passive : bool} -&gt; IpAddr.t list,
     <a href="#fld-t.reverse">reverse</a> : IpAddr.t -&gt; string list,
     <a href="#fld-t.interfaces">interfaces</a> : unit -&gt; interface list,
     <a href="#fld-t.interfaceindex">interfaceIndex</a> : string -&gt; int option,
     <a href="#fld-t.interfacename">interfaceName</a> : int -&gt; string option,
     <a href="#fld-t.sendfile">sendFile</a> : sock * int * Position.int * int * NetDeadline.t -&gt; int,
     <a href="#fld-t.icmpecho">icmpEcho</a> : IpAddr.t * Word8Vector.vector * NetDeadline.t -&gt; echo option}
  val <a href="#val-readable">readable</a> : int
  val <a href="#val-writable">writable</a> : int
  val <a href="#val-hangup">hangup</a> : int
  val <a href="#val-failed">failed</a> : int
  val <a href="#val-sync">sync</a> : t
  val <a href="#val-current">current</a> : unit -&gt; t
  val <a href="#val-using">using</a> : t * (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-fail">fail</a> : string * int * SockAddr.t option -&gt; 'a
end
</pre>

### <a name="type-sock"></a>`sock`

```sml
type sock = int
```

A socket, as the driver numbers it.

### <a name="type-domain"></a>`domain`

```sml
datatype domain = Inet | Inet6 | Local
```

The domain of a socket: IPv4, IPv6, or the names of the file system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inet"></a>`Inet` |  |  |
| <a name="con-inet6"></a>`Inet6` |  |  |
| <a name="con-local"></a>`Local` |  |  |

### <a name="type-kind"></a>`kind`

```sml
datatype kind = Stream | Dgram | Raw
```

The kind of a socket.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stream"></a>`Stream` |  |  |
| <a name="con-dgram"></a>`Dgram` |  |  |
| <a name="con-raw"></a>`Raw` |  |  |

### <a name="type-received"></a>`received`

```sml
type received = {source : SockAddr.t, destination : IpAddr.t option, interface : int option,
                 trafficClass : int option, hopLimit : int option, truncated : bool,
                 segmentSize : int option}
```

What the system says of a datagram it gave, as the socket was asked
([`SockOpt.receivePacketInfo`](../sig/SOCK_OPT.md#val-receivepacketinfo) and the others).

That is its source, the address it was sent to and the interface it came
in on, its traffic class with the ECN bits, its hop limit, whether it
was cut to the buffer, and the size of the segments the system joined
into it (GRO).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-received.source"></a>`source` | `SockAddr.t` |  |
| <a name="fld-received.destination"></a>`destination` | `IpAddr.t option` |  |
| <a name="fld-received.interface"></a>`interface` | `int option` |  |
| <a name="fld-received.trafficclass"></a>`trafficClass` | `int option` |  |
| <a name="fld-received.hoplimit"></a>`hopLimit` | `int option` |  |
| <a name="fld-received.truncated"></a>`truncated` | `bool` |  |
| <a name="fld-received.segmentsize"></a>`segmentSize` | `int option` |  |

### <a name="type-sending"></a>`sending`

```sml
type sending = {destination : SockAddr.t option, source : IpAddr.t option, interface : int option,
                trafficClass : int option, segmentSize : int option}
```

What a datagram sent says of itself.

That is its destination ([`NONE`](../sig/NET_DEADLINE.md#val-never): the socket's peer), the source address
and the interface to send it from, its traffic class, and the size of
the segments the system cuts it into (GSO).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sending.destination"></a>`destination` | `SockAddr.t option` |  |
| <a name="fld-sending.source"></a>`source` | `IpAddr.t option` |  |
| <a name="fld-sending.interface"></a>`interface` | `int option` |  |
| <a name="fld-sending.trafficclass"></a>`trafficClass` | `int option` |  |
| <a name="fld-sending.segmentsize"></a>`segmentSize` | `int option` |  |

### <a name="type-interface"></a>`interface`

```sml
type interface = {name : string, index : int, up : bool, running : bool, loopback : bool,
                  multicast : bool, pointToPoint : bool, broadcast : bool, mtu : int option,
                  hardware : Word8Vector.vector, addresses : {addr : IpAddr.t, prefixLength : int} list}
```

An interface of the machine, as a driver sees it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-interface.name"></a>`name` | `string` |  |
| <a name="fld-interface.index"></a>`index` | `int` |  |
| <a name="fld-interface.up"></a>`up` | `bool` |  |
| <a name="fld-interface.running"></a>`running` | `bool` |  |
| <a name="fld-interface.loopback"></a>`loopback` | `bool` |  |
| <a name="fld-interface.multicast"></a>`multicast` | `bool` |  |
| <a name="fld-interface.pointtopoint"></a>`pointToPoint` | `bool` |  |
| <a name="fld-interface.broadcast"></a>`broadcast` | `bool` |  |
| <a name="fld-interface.mtu"></a>`mtu` | `int option` |  |
| <a name="fld-interface.hardware"></a>`hardware` | `Word8Vector.vector` |  |
| <a name="fld-interface.addresses"></a>`addresses` | `{addr : IpAddr.t, prefixLength : int} list` |  |

### <a name="type-poller"></a>`poller`

```sml
type poller = {update : sock * int * int -> unit,
               wait : NetDeadline.t * int -> (int * int) list,
               close : unit -> unit}
```

A set of sockets waited on together.

`update (h, events, token)` watches `h` for the events ([`readable`](#val-readable),
[`writable`](#val-writable); 0 forgets it) under a token; `wait (deadline, max)` waits
until one is ready or the deadline passes and gives at most `max` pairs
of a token and the events seen; `close` frees the set.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poller.update"></a>`update` | `sock * int * int -> unit` |  |
| <a name="fld-poller.wait"></a>`wait` | `NetDeadline.t * int -> (int * int) list` |  |
| <a name="fld-poller.close"></a>`close` | `unit -> unit` |  |

### <a name="type-echo"></a>`echo`

```sml
type echo = {rtt : Time.time, hopLimit : int option, from : IpAddr.t}
```

An echo of ICMP answered: the round trip, the hop limit of the answer
where it is known, and who answered.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-echo.rtt"></a>`rtt` | `Time.time` |  |
| <a name="fld-echo.hoplimit"></a>`hopLimit` | `int option` |  |
| <a name="fld-echo.from"></a>`from` | `IpAddr.t` |  |

### <a name="type-t"></a>`t`

```sml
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
```

A driver: its operations. They raise [`NetError.Error`](../sig/NET_ERROR.md#exn-error).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.name"></a>`name` | `string` |  |
| <a name="fld-t.now"></a>`now` | `unit -> Time.time` |  |
| <a name="fld-t.sleep"></a>`sleep` | `NetDeadline.t -> unit` |  |
| <a name="fld-t.socket"></a>`socket` | `domain * kind * int -> sock` |  |
| <a name="fld-t.socketpair"></a>`socketPair` | `unit -> sock * sock` |  |
| <a name="fld-t.bind"></a>`bind` | `sock * SockAddr.t -> unit` |  |
| <a name="fld-t.listen"></a>`listen` | `sock * int -> unit` |  |
| <a name="fld-t.accept"></a>`accept` | `sock * NetDeadline.t -> sock * SockAddr.t` |  |
| <a name="fld-t.tryaccept"></a>`tryAccept` | `sock -> (sock * SockAddr.t) option` |  |
| <a name="fld-t.connect"></a>`connect` | `sock * SockAddr.t * NetDeadline.t -> unit` |  |
| <a name="fld-t.startconnect"></a>`startConnect` | `sock * SockAddr.t -> bool` |  |
| <a name="fld-t.finishconnect"></a>`finishConnect` | `sock * SockAddr.t -> unit` |  |
| <a name="fld-t.recv"></a>`recv` | `sock * Word8ArraySlice.slice * NetDeadline.t -> int` |  |
| <a name="fld-t.tryrecv"></a>`tryRecv` | `sock * Word8ArraySlice.slice -> int option` |  |
| <a name="fld-t.send"></a>`send` | `sock * Word8VectorSlice.slice list * NetDeadline.t -> int` |  |
| <a name="fld-t.trysend"></a>`trySend` | `sock * Word8VectorSlice.slice list -> int option` |  |
| <a name="fld-t.sendarr"></a>`sendArr` | `sock * Word8ArraySlice.slice * NetDeadline.t -> int` |  |
| <a name="fld-t.recvfrom"></a>`recvFrom` | `sock * Word8ArraySlice.slice * NetDeadline.t -> int * SockAddr.t` |  |
| <a name="fld-t.tryrecvfrom"></a>`tryRecvFrom` | `sock * Word8ArraySlice.slice -> (int * SockAddr.t) option` |  |
| <a name="fld-t.sendto"></a>`sendTo` | `sock * SockAddr.t * Word8VectorSlice.slice * NetDeadline.t -> int` |  |
| <a name="fld-t.trysendto"></a>`trySendTo` | `sock * SockAddr.t * Word8VectorSlice.slice -> int option` |  |
| <a name="fld-t.recvmsg"></a>`recvMsg` | `sock * Word8ArraySlice.slice * NetDeadline.t -> int * received` |  |
| <a name="fld-t.sendmsg"></a>`sendMsg` | `sock * sending * Word8VectorSlice.slice list * NetDeadline.t -> int` |  |
| <a name="fld-t.recvbatch"></a>`recvBatch` | `sock * Word8ArraySlice.slice list * NetDeadline.t -> (int * SockAddr.t) list` |  |
| <a name="fld-t.sendbatch"></a>`sendBatch` | `sock * (SockAddr.t * Word8VectorSlice.slice) list * NetDeadline.t -> int` |  |
| <a name="fld-t.shutdown"></a>`shutdown` | `sock * int -> unit` |  |
| <a name="fld-t.close"></a>`close` | `sock -> unit` |  |
| <a name="fld-t.localaddr"></a>`localAddr` | `sock -> SockAddr.t` |  |
| <a name="fld-t.peeraddr"></a>`peerAddr` | `sock -> SockAddr.t` |  |
| <a name="fld-t.getopt"></a>`getOpt` | `sock * int -> int` |  |
| <a name="fld-t.setopt"></a>`setOpt` | `sock * int * int -> unit` |  |
| <a name="fld-t.setoptbytes"></a>`setOptBytes` | `sock * int * string -> unit` |  |
| <a name="fld-t.getoptbytes"></a>`getOptBytes` | `sock * int * int -> Word8Vector.vector` |  |
| <a name="fld-t.poller"></a>`poller` | `unit -> poller` |  |
| <a name="fld-t.resolve"></a>`resolve` | `{host : string, family : int, passive : bool} -> IpAddr.t list` |  |
| <a name="fld-t.reverse"></a>`reverse` | `IpAddr.t -> string list` |  |
| <a name="fld-t.interfaces"></a>`interfaces` | `unit -> interface list` |  |
| <a name="fld-t.interfaceindex"></a>`interfaceIndex` | `string -> int option` |  |
| <a name="fld-t.interfacename"></a>`interfaceName` | `int -> string option` |  |
| <a name="fld-t.sendfile"></a>`sendFile` | `sock * int * Position.int * int * NetDeadline.t -> int` |  |
| <a name="fld-t.icmpecho"></a>`icmpEcho` | `IpAddr.t * Word8Vector.vector * NetDeadline.t -> echo option` |  |

### <a name="val-readable"></a>`readable`

```sml
val readable : int
```

A poller's event: something to read, or the end of the stream.

### <a name="val-writable"></a>`writable`

```sml
val writable : int
```

A poller's event: room to write.

### <a name="val-hangup"></a>`hangup`

```sml
val hangup : int
```

A poller's event seen: the other end has gone.

### <a name="val-failed"></a>`failed`

```sml
val failed : int
```

A poller's event seen: an error waits on the socket.

### <a name="val-sync"></a>`sync`

```sml
val sync : t
```

The driver of the system's sockets on the current runtime.

Its sockets are in non-blocking mode; each operation is tried and, where
it would wait, the one socket is waited on ([`NetSys.wait`](../../basis/sig/NET_SYS.md#val-wait)), so that
waiting stops the program until the socket is ready or the deadline
passes (D3). Name lookups block the program and keep no deadline.

### <a name="val-current"></a>`current`

```sml
val current : unit -> t
```

`current ()` is the driver new sockets, loops and lookups are made
with: [`sync`](#val-sync), unless [`using`](#val-using) says otherwise.

### <a name="val-using"></a>`using`

```sml
val using : t * (unit -> 'a) -> 'a
```

`using (d, f)` is `f ()` with `d` current, and its clock the deadlines',
put back when `f` returns or raises.

That holds for the fiber that calls it alone: one that `f` spawns starts
with [`sync`](#val-sync), and calls [`using`](#val-using) itself.

### <a name="val-fail"></a>`fail`

```sml
val fail : string * int * SockAddr.t option -> 'a
```

`fail (operation, r, address)` raises the error of NetSys's negative
result `r` as [`NetError.Error`](../sig/NET_ERROR.md#exn-error).

## See also

[`NET_CONN`](../sig/NET_CONN.md), [`NET_LOOP`](../sig/NET_LOOP.md), [`NET_DEADLINE`](../sig/NET_DEADLINE.md)

---

<sub>Generated by runedoc from lib/net/driver\_sig.sml; do not edit.</sub>
