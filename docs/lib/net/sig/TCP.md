# signature TCP

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **TCP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/net/tcp\_sig.sml](../../../../lib/net/tcp_sig.sml) |

## Synopsis

```sml
signature TCP
structure Tcp :> TCP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tcp`](../str/Tcp.md) |  | [lib/net/tcp.sml](../../../../lib/net/tcp.sml) |

TCP: connections to an address or to a host by name, and listeners.

[`connectHost`](#val-connecthost) resolves the name and races the families as Happy Eyeballs
v2 (RFC 8305) says: an attempt to the first address, another to the next
address of the other family when the first has not answered within the
attempt delay or has failed, and so on; the first connection made wins
and the others are closed. A listener on `::` takes IPv4 as well
(`IPV6_V6ONLY` off on every system), and reuses an address as POSIX does.

## Interface

<pre>
signature TCP =
sig
  type <a href="#type-conn">conn</a> = NetConn.conn
  type <a href="#type-listener">listener</a> = NetConn.listener
  val <a href="#val-connect">connect</a> : SockAddr.t -&gt; conn
  val <a href="#val-connect-prime">connect'</a> : {<a href="#fld-connect-prime.remote">remote</a> : SockAddr.t, <a href="#fld-connect-prime.source">source</a> : SockAddr.t option, <a href="#fld-connect-prime.deadline">deadline</a> : NetDeadline.t,
                  <a href="#fld-connect-prime.settings">settings</a> : SockOpt.setting list} -&gt; conn
  val <a href="#val-connecthost">connectHost</a> : string * int -&gt; conn
  val <a href="#val-connecthost-prime">connectHost'</a> : {<a href="#fld-connecthost-prime.host">host</a> : string, <a href="#fld-connecthost-prime.port">port</a> : int, <a href="#fld-connecthost-prime.resolver">resolver</a> : NetResolver.resolver,
                      <a href="#fld-connecthost-prime.family">family</a> : NetResolver.family, <a href="#fld-connecthost-prime.deadline">deadline</a> : NetDeadline.t,
                      <a href="#fld-connecthost-prime.attemptdelay">attemptDelay</a> : Time.time, <a href="#fld-connecthost-prime.settings">settings</a> : SockOpt.setting list} -&gt; conn
  val <a href="#val-defaultattemptdelay">defaultAttemptDelay</a> : Time.time
  val <a href="#val-listen">listen</a> : SockAddr.t -&gt; listener
  val <a href="#val-listen-prime">listen'</a> : {<a href="#fld-listen-prime.addr">addr</a> : SockAddr.t, <a href="#fld-listen-prime.backlog">backlog</a> : int, <a href="#fld-listen-prime.settings">settings</a> : SockOpt.setting list} -&gt; listener
  val <a href="#val-listenany">listenAny</a> : int -&gt; listener
  val <a href="#val-info">info</a> : conn -&gt; {<a href="#fld-info.rtt">rtt</a> : Time.time, <a href="#fld-info.rttvariance">rttVariance</a> : Time.time, <a href="#fld-info.congestionwindow">congestionWindow</a> : int,
                      <a href="#fld-info.segmentsize">segmentSize</a> : int, <a href="#fld-info.retransmits">retransmits</a> : int} option
end
</pre>

### <a name="type-conn"></a>`conn`

```sml
type conn = NetConn.conn
```

A connection of TCP.

### <a name="type-listener"></a>`listener`

```sml
type listener = NetConn.listener
```

A listener of TCP.

### <a name="val-connect"></a>`connect`

```sml
val connect : SockAddr.t -> conn
```

`connect addr` is a connection to `addr`, waiting as long as the system
does.

### <a name="val-connect-prime"></a>`connect'`

```sml
val connect' : {remote : SockAddr.t, source : SockAddr.t option, deadline : NetDeadline.t,
                settings : SockOpt.setting list} -> conn
```

`connect' {remote, source, deadline, settings}` connects from `source`
where given, with the settings applied before, by the deadline.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `Refused`, `TimedOut`, ...

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connect-prime.remote"></a>`remote` | `SockAddr.t` |  |
| <a name="fld-connect-prime.source"></a>`source` | `SockAddr.t option` |  |
| <a name="fld-connect-prime.deadline"></a>`deadline` | `NetDeadline.t` |  |
| <a name="fld-connect-prime.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-connecthost"></a>`connectHost`

```sml
val connectHost : string * int -> conn
```

`connectHost (host, port)` connects to `host` by the system's resolver,
racing its addresses (RFC 8305), with no deadline.

### <a name="val-connecthost-prime"></a>`connectHost'`

```sml
val connectHost' : {host : string, port : int, resolver : NetResolver.resolver,
                    family : NetResolver.family, deadline : NetDeadline.t,
                    attemptDelay : Time.time, settings : SockOpt.setting list} -> conn
```

`connectHost' {host, port, resolver, family, deadline, attemptDelay, settings}` is [`connectHost`](#val-connecthost) with each part given.

`attemptDelay` is kept within 100 milliseconds and 2 seconds.

**Raises** [`NetError.Error`](../sig/NET_ERROR.md#exn-error): the resolver's, `TimedOut` at the deadline,
or the last attempt's failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connecthost-prime.host"></a>`host` | `string` |  |
| <a name="fld-connecthost-prime.port"></a>`port` | `int` |  |
| <a name="fld-connecthost-prime.resolver"></a>`resolver` | `NetResolver.resolver` |  |
| <a name="fld-connecthost-prime.family"></a>`family` | `NetResolver.family` |  |
| <a name="fld-connecthost-prime.deadline"></a>`deadline` | `NetDeadline.t` |  |
| <a name="fld-connecthost-prime.attemptdelay"></a>`attemptDelay` | `Time.time` |  |
| <a name="fld-connecthost-prime.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-defaultattemptdelay"></a>`defaultAttemptDelay`

```sml
val defaultAttemptDelay : Time.time
```

The attempt delay RFC 8305 recommends, 250 milliseconds.

**Example** `defaultAttemptDelay = Time.fromMilliseconds 250`

### <a name="val-listen"></a>`listen`

```sml
val listen : SockAddr.t -> listener
```

`listen addr` listens on `addr`, a port of 0 being one the system
picks: a backlog of 1024, the address reusable as POSIX means it.

### <a name="val-listen-prime"></a>`listen'`

```sml
val listen' : {addr : SockAddr.t, backlog : int, settings : SockOpt.setting list} -> listener
```

`listen' {addr, backlog, settings}` is [`listen`](#val-listen) with each part given.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listen-prime.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listen-prime.backlog"></a>`backlog` | `int` |  |
| <a name="fld-listen-prime.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-listenany"></a>`listenAny`

```sml
val listenAny : int -> listener
```

`listenAny port` listens on every address of the machine.

That is one socket for both versions, or one for each where the system
will not have one for both, or IPv4 alone where it has no IPv6.

### <a name="val-info"></a>`info`

```sml
val info : conn -> {rtt : Time.time, rttVariance : Time.time, congestionWindow : int,
                    segmentSize : int, retransmits : int} option
```

`info c` is what the system says of the connection, [`NONE`](../sig/NET_DEADLINE.md#val-never) where it
says nothing.

That is the round trip and its variance, the congestion window and the
segment's size in bytes, and the segments sent again.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.rtt"></a>`rtt` | `Time.time` |  |
| <a name="fld-info.rttvariance"></a>`rttVariance` | `Time.time` |  |
| <a name="fld-info.congestionwindow"></a>`congestionWindow` | `int` |  |
| <a name="fld-info.segmentsize"></a>`segmentSize` | `int` |  |
| <a name="fld-info.retransmits"></a>`retransmits` | `int` |  |

## See also

[`NET_CONN`](../sig/NET_CONN.md), [`NET_RESOLVER`](../sig/NET_RESOLVER.md), [`SOCK_OPT`](../sig/SOCK_OPT.md)

---

<sub>Generated by runedoc from lib/net/tcp\_sig.sml; do not edit.</sub>
