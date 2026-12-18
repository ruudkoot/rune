# signature UDP

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **UDP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/net/udp\_sig.sml](../../../../lib/net/udp_sig.sml) |

## Synopsis

```sml
signature UDP
structure Udp :> UDP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Udp`](../str/Udp.md) |  | [lib/net/udp.sml](../../../../lib/net/udp.sml) |

UDP: datagrams to and from addresses, each whole or not at all; what
the system can say of each (where it was sent, on which interface, with
which traffic class and hop limit, whether it was cut); batches of them
in one call where the system can; and multicast groups, any source or one
(RFC 3678).

## Interface

<pre>
signature UDP =
sig
  type <a href="#type-socket">socket</a>
  type <a href="#type-received">received</a> = NetDriver.received
  type <a href="#type-sending">sending</a> = NetDriver.sending
  val <a href="#val-bind">bind</a> : SockAddr.t -&gt; socket
  val <a href="#val-bind-prime">bind'</a> : {<a href="#fld-bind-prime.addr">addr</a> : SockAddr.t, <a href="#fld-bind-prime.settings">settings</a> : SockOpt.setting list} -&gt; socket
  val <a href="#val-unbound">unbound</a> : IpAddr.version -&gt; socket
  val <a href="#val-connect">connect</a> : socket * SockAddr.t -&gt; unit
  val <a href="#val-sendto">sendTo</a> : socket * SockAddr.t * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-send">send</a> : socket * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-recvfrom">recvFrom</a> : socket * Word8ArraySlice.slice -&gt; int * SockAddr.t
  val <a href="#val-recv">recv</a> : socket * Word8ArraySlice.slice -&gt; int
  val <a href="#val-recvmsg">recvMsg</a> : socket * Word8ArraySlice.slice -&gt; int * received
  val <a href="#val-sendmsg">sendMsg</a> : socket * sending * Word8VectorSlice.slice list -&gt; unit
  val <a href="#val-recvbatch">recvBatch</a> : socket * Word8ArraySlice.slice list -&gt; (int * SockAddr.t) list
  val <a href="#val-sendbatch">sendBatch</a> : socket * (SockAddr.t * Word8VectorSlice.slice) list -&gt; int
  val <a href="#val-join">join</a> : socket * {<a href="#fld-join.group">group</a> : IpAddr.t, <a href="#fld-join.interface">interface</a> : int option, <a href="#fld-join.source">source</a> : IpAddr.t option} -&gt; unit
  val <a href="#val-leave">leave</a> : socket * {<a href="#fld-leave.group">group</a> : IpAddr.t, <a href="#fld-leave.interface">interface</a> : int option, <a href="#fld-leave.source">source</a> : IpAddr.t option} -&gt; unit
  val <a href="#val-localaddr">localAddr</a> : socket -&gt; SockAddr.t
  val <a href="#val-getreaddeadline">getReadDeadline</a> : socket -&gt; NetDeadline.t
  val <a href="#val-getwritedeadline">getWriteDeadline</a> : socket -&gt; NetDeadline.t
  val <a href="#val-setreaddeadline">setReadDeadline</a> : socket * NetDeadline.t -&gt; unit
  val <a href="#val-setwritedeadline">setWriteDeadline</a> : socket * NetDeadline.t -&gt; unit
  val <a href="#val-get">get</a> : socket * 'a SockOpt.key -&gt; 'a
  val <a href="#val-set">set</a> : socket * 'a SockOpt.key * 'a -&gt; unit
  val <a href="#val-close">close</a> : socket -&gt; unit
  val <a href="#val-isclosed">isClosed</a> : socket -&gt; bool
end
</pre>

### <a name="type-socket"></a>`socket`

```sml
type socket
```

A datagram socket.

### <a name="type-received"></a>`received`

```sml
type received = NetDriver.received
```

What the system says of a datagram received.

### <a name="type-sending"></a>`sending`

```sml
type sending = NetDriver.sending
```

What a datagram sent says.

### <a name="val-bind"></a>`bind`

```sml
val bind : SockAddr.t -> socket
```

`bind addr` is a socket bound to `addr`; a port of 0 is one the system
picks.

### <a name="val-bind-prime"></a>`bind'`

```sml
val bind' : {addr : SockAddr.t, settings : SockOpt.setting list} -> socket
```

`bind' {addr, settings}` is [`bind`](#val-bind) with the settings applied first.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bind-prime.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-bind-prime.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-unbound"></a>`unbound`

```sml
val unbound : IpAddr.version -> socket
```

`unbound v` is a socket of the version `v` that the system binds when
it first sends.

### <a name="val-connect"></a>`connect`

```sml
val connect : socket * SockAddr.t -> unit
```

`connect (s, addr)` makes `addr` the socket's peer: it sends there
([`send`](#val-send)) and hears no other.

### <a name="val-sendto"></a>`sendTo`

```sml
val sendTo : socket * SockAddr.t * Word8VectorSlice.slice -> unit
```

`sendTo (s, addr, slice)` sends one datagram, whole.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `MessageTooLong` where it does not fit.

### <a name="val-send"></a>`send`

```sml
val send : socket * Word8VectorSlice.slice -> unit
```

`send (s, slice)` sends one datagram to the peer.

### <a name="val-recvfrom"></a>`recvFrom`

```sml
val recvFrom : socket * Word8ArraySlice.slice -> int * SockAddr.t
```

`recvFrom (s, slice)` is the next datagram's length and source, waiting
for one; what does not fit the slice is lost ([`recvMsg`](#val-recvmsg) says so).

### <a name="val-recv"></a>`recv`

```sml
val recv : socket * Word8ArraySlice.slice -> int
```

`recv (s, slice)` is the next datagram's length.

### <a name="val-recvmsg"></a>`recvMsg`

```sml
val recvMsg : socket * Word8ArraySlice.slice -> int * received
```

`recvMsg (s, slice)` is [`recvFrom`](#val-recvfrom) with what the system says of the
datagram, as the socket was asked ([`SockOpt.receivePacketInfo`](../sig/SOCK_OPT.md#val-receivepacketinfo), ...).

### <a name="val-sendmsg"></a>`sendMsg`

```sml
val sendMsg : socket * sending * Word8VectorSlice.slice list -> unit
```

`sendMsg (s, sending, slices)` sends the slices as one datagram, from
the source and interface given.

### <a name="val-recvbatch"></a>`recvBatch`

```sml
val recvBatch : socket * Word8ArraySlice.slice list -> (int * SockAddr.t) list
```

`recvBatch (s, slices)` receives up to one datagram into each slice,
waiting for the first: what came, in order.

Slices of one array are received in one call where the system can.

### <a name="val-sendbatch"></a>`sendBatch`

```sml
val sendBatch : socket * (SockAddr.t * Word8VectorSlice.slice) list -> int
```

`sendBatch (s, datagrams)` sends each slice to its address, in one call
where the system can: how many went.

### <a name="val-join"></a>`join`

```sml
val join : socket * {group : IpAddr.t, interface : int option, source : IpAddr.t option} -> unit
```

`join (s, {group, interface, source})` joins a multicast group on an
interface ([`NONE`](../sig/NET_DEADLINE.md#val-never): the system's choice), for every source or only
`source`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-join.group"></a>`group` | `IpAddr.t` |  |
| <a name="fld-join.interface"></a>`interface` | `int option` |  |
| <a name="fld-join.source"></a>`source` | `IpAddr.t option` |  |

### <a name="val-leave"></a>`leave`

```sml
val leave : socket * {group : IpAddr.t, interface : int option, source : IpAddr.t option} -> unit
```

`leave (s, membership)` leaves it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leave.group"></a>`group` | `IpAddr.t` |  |
| <a name="fld-leave.interface"></a>`interface` | `int option` |  |
| <a name="fld-leave.source"></a>`source` | `IpAddr.t option` |  |

### <a name="val-localaddr"></a>`localAddr`

```sml
val localAddr : socket -> SockAddr.t
```

`localAddr s` is the socket's address.

### <a name="val-getreaddeadline"></a>`getReadDeadline`

```sml
val getReadDeadline : socket -> NetDeadline.t
```

`getReadDeadline s` is the current receive deadline on `s`.

### <a name="val-getwritedeadline"></a>`getWriteDeadline`

```sml
val getWriteDeadline : socket -> NetDeadline.t
```

`getWriteDeadline s` is the current send deadline on `s`.

### <a name="val-setreaddeadline"></a>`setReadDeadline`

```sml
val setReadDeadline : socket * NetDeadline.t -> unit
```

`setReadDeadline (s, d)` sets the deadline of every receive.

### <a name="val-setwritedeadline"></a>`setWriteDeadline`

```sml
val setWriteDeadline : socket * NetDeadline.t -> unit
```

`setWriteDeadline (s, d)` sets the deadline of every send.

### <a name="val-get"></a>`get`

```sml
val get : socket * 'a SockOpt.key -> 'a
```

`get (s, k)` is the value of the option `k`.

### <a name="val-set"></a>`set`

```sml
val set : socket * 'a SockOpt.key * 'a -> unit
```

`set (s, k, v)` sets it.

### <a name="val-close"></a>`close`

```sml
val close : socket -> unit
```

`close s` closes `s`; again, it does nothing.

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : socket -> bool
```

`isClosed s` is whether `s` has been closed.

## See also

[`SOCK_OPT`](../sig/SOCK_OPT.md), [`NET_LOOP`](../sig/NET_LOOP.md)

---

<sub>Generated by runedoc from lib/net/udp\_sig.sml; do not edit.</sub>
