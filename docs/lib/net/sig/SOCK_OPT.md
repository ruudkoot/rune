# signature SOCK_OPT

[Networking](../README.md) &rsaquo; Networking and protocols &rsaquo; **SOCK_OPT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/net/sockopt\_sig.sml](../../../../lib/net/sockopt_sig.sml) |

## Synopsis

```sml
signature SOCK_OPT
structure SockOpt :> SOCK_OPT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SockOpt`](../str/SockOpt.md) |  | [lib/net/sockopt.sml](../../../../lib/net/sockopt.sml) |

The options of sockets as typed keys: `NetConn.get (c, SockOpt.noDelay)`
is a [`bool`](../../basis/sig/BOOL.md#type-bool), and a setting is a key with its value, given to a socket as
it is made ([`Tcp.connect'`](../sig/TCP.md#val-connect-prime)) or set later ([`NetConn.set`](../sig/NET_CONN.md#val-set)). A system that
has no such option raises [`NetError.Error`](../sig/NET_ERROR.md#exn-error) with `Unsupported`.

## Contents

[The socket](#the-socket) &middot;
[TCP](#tcp) &middot;
[IP](#ip)

## Interface

<pre>
signature SOCK_OPT =
sig
  type 'a <a href="#type-key">key</a>
  type <a href="#type-setting">setting</a>
  val <a href="#val-set">set</a> : 'a key * 'a -&gt; setting
  val <a href="#val-name">name</a> : 'a key -&gt; string
  val <a href="#val-read">read</a> : 'a key * NetDriver.t * NetDriver.sock -&gt; 'a
  val <a href="#val-apply">apply</a> : setting * NetDriver.t * NetDriver.sock -&gt; unit
  val <a href="#val-reuseaddress">reuseAddress</a> : bool key
  val <a href="#val-reuseport">reusePort</a> : bool key
  val <a href="#val-exclusiveaddress">exclusiveAddress</a> : bool key
  val <a href="#val-keepalive">keepAlive</a> : bool key
  val <a href="#val-keepaliveidle">keepAliveIdle</a> : Time.time key
  val <a href="#val-keepaliveinterval">keepAliveInterval</a> : Time.time key
  val <a href="#val-keepalivecount">keepAliveCount</a> : int key
  val <a href="#val-sendbuffer">sendBuffer</a> : int key
  val <a href="#val-receivebuffer">receiveBuffer</a> : int key
  val <a href="#val-linger">linger</a> : Time.time option key
  val <a href="#val-broadcast">broadcast</a> : bool key
  val <a href="#val-binddevice">bindDevice</a> : string key
  val <a href="#val-nodelay">noDelay</a> : bool key
  val <a href="#val-usertimeout">userTimeout</a> : Time.time key
  val <a href="#val-notsentlowwater">notSentLowWater</a> : int key
  val <a href="#val-cork">cork</a> : bool key
  val <a href="#val-fastopen">fastOpen</a> : int key
  val <a href="#val-v6only">v6Only</a> : bool key
  val <a href="#val-ttl">ttl</a> : int key
  val <a href="#val-trafficclass">trafficClass</a> : int key
  val <a href="#val-dontfragment">dontFragment</a> : bool key
  val <a href="#val-pathmtu">pathMtu</a> : int key
  val <a href="#val-multicastttl">multicastTtl</a> : int key
  val <a href="#val-multicastloop">multicastLoop</a> : bool key
  val <a href="#val-multicastinterface">multicastInterface</a> : int key
  val <a href="#val-receivepacketinfo">receivePacketInfo</a> : bool key
  val <a href="#val-receivetrafficclass">receiveTrafficClass</a> : bool key
  val <a href="#val-receivehoplimit">receiveHopLimit</a> : bool key
  val <a href="#val-udpsegment">udpSegment</a> : int key
  val <a href="#val-udpgro">udpGro</a> : bool key
  val <a href="#val-pendingerror">pendingError</a> : NetError.kind option key
end
</pre>

### <a name="type-key"></a>`key`

```sml
type 'a key
```

An option whose value is an `'a`.

### <a name="type-setting"></a>`setting`

```sml
type setting
```

An option with its value.

### <a name="val-set"></a>`set`

```sml
val set : 'a key * 'a -> setting
```

`set (k, v)` is the setting of `k` to `v`.

### <a name="val-name"></a>`name`

```sml
val name : 'a key -> string
```

`name k` is the option's name, for messages.

**Example** `name noDelay = "noDelay"`

### <a name="val-read"></a>`read`

```sml
val read : 'a key * NetDriver.t * NetDriver.sock -> 'a
```

`read (k, d, h)` is the value of `k` on the socket `h` of the driver
`d`: the way the library reads an option, for drivers and their tests.

### <a name="val-apply"></a>`apply`

```sml
val apply : setting * NetDriver.t * NetDriver.sock -> unit
```

`apply (s, d, h)` sets `s` on the socket `h` of the driver `d`.

## The socket

### <a name="val-reuseaddress"></a>`reuseAddress`

```sml
val reuseAddress : bool key
```

Bind an address that a closed connection still holds, as POSIX means
it (SO\_REUSEADDR; Windows' sockets do so already).

### <a name="val-reuseport"></a>`reusePort`

```sml
val reusePort : bool key
```

Several sockets bind one address and share what comes (Linux's
SO\_REUSEPORT).

### <a name="val-exclusiveaddress"></a>`exclusiveAddress`

```sml
val exclusiveAddress : bool key
```

No other socket may bind the address (Windows' SO\_EXCLUSIVEADDRUSE).

### <a name="val-keepalive"></a>`keepAlive`

```sml
val keepAlive : bool key
```

Probe a connection that is idle.

### <a name="val-keepaliveidle"></a>`keepAliveIdle`

```sml
val keepAliveIdle : Time.time key
```

How long a connection is idle before the first probe.

### <a name="val-keepaliveinterval"></a>`keepAliveInterval`

```sml
val keepAliveInterval : Time.time key
```

The time between probes.

### <a name="val-keepalivecount"></a>`keepAliveCount`

```sml
val keepAliveCount : int key
```

The probes unanswered before the connection is dropped.

### <a name="val-sendbuffer"></a>`sendBuffer`

```sml
val sendBuffer : int key
```

The bytes the system buffers for sending.

### <a name="val-receivebuffer"></a>`receiveBuffer`

```sml
val receiveBuffer : int key
```

The bytes the system buffers for receiving.

### <a name="val-linger"></a>`linger`

```sml
val linger : Time.time option key
```

How long a close waits for what is not yet sent ([`NONE`](../sig/NET_DEADLINE.md#val-never): it does not
wait).

### <a name="val-broadcast"></a>`broadcast`

```sml
val broadcast : bool key
```

Send datagrams to a broadcast address.

### <a name="val-binddevice"></a>`bindDevice`

```sml
val bindDevice : string key
```

Send only from this device (Linux).

## TCP

### <a name="val-nodelay"></a>`noDelay`

```sml
val noDelay : bool key
```

Send small writes at once (TCP\_NODELAY).

### <a name="val-usertimeout"></a>`userTimeout`

```sml
val userTimeout : Time.time key
```

How long sent data may go unacknowledged before the connection is
dropped.

### <a name="val-notsentlowwater"></a>`notSentLowWater`

```sml
val notSentLowWater : int key
```

The bytes not yet sent below which the socket counts as writable
(Linux).

### <a name="val-cork"></a>`cork`

```sml
val cork : bool key
```

Hold back partial segments until this is off again (TCP\_CORK).

### <a name="val-fastopen"></a>`fastOpen`

```sml
val fastOpen : int key
```

The connections a listener queues that bring data with their SYN (TCP
Fast Open, RFC 7413).

## IP

### <a name="val-v6only"></a>`v6Only`

```sml
val v6Only : bool key
```

An IPv6 socket that does not take IPv4.

### <a name="val-ttl"></a>`ttl`

```sml
val ttl : int key
```

The hop limit of what is sent.

### <a name="val-trafficclass"></a>`trafficClass`

```sml
val trafficClass : int key
```

The traffic class of what is sent, with its ECN bits.

### <a name="val-dontfragment"></a>`dontFragment`

```sml
val dontFragment : bool key
```

Datagrams may not be fragmented.

### <a name="val-pathmtu"></a>`pathMtu`

```sml
val pathMtu : int key
```

The MTU of a connected socket's path (read only: setting it raises
`Unsupported`).

### <a name="val-multicastttl"></a>`multicastTtl`

```sml
val multicastTtl : int key
```

The hop limit of multicast datagrams sent.

### <a name="val-multicastloop"></a>`multicastLoop`

```sml
val multicastLoop : bool key
```

Hear one's own multicast datagrams.

### <a name="val-multicastinterface"></a>`multicastInterface`

```sml
val multicastInterface : int key
```

The interface multicast datagrams go out on, by index.

### <a name="val-receivepacketinfo"></a>`receivePacketInfo`

```sml
val receivePacketInfo : bool key
```

Say, of each datagram, where it was sent and the interface it came in
on ([`Udp.recvMsg`](../sig/UDP.md#val-recvmsg)).

### <a name="val-receivetrafficclass"></a>`receiveTrafficClass`

```sml
val receiveTrafficClass : bool key
```

Say each datagram's traffic class.

### <a name="val-receivehoplimit"></a>`receiveHopLimit`

```sml
val receiveHopLimit : bool key
```

Say each datagram's hop limit.

### <a name="val-udpsegment"></a>`udpSegment`

```sml
val udpSegment : int key
```

The segments a datagram sent is cut into by the system (GSO, Linux).

### <a name="val-udpgro"></a>`udpGro`

```sml
val udpGro : bool key
```

Let the system join datagrams that come together (GRO, Linux).

### <a name="val-pendingerror"></a>`pendingError`

```sml
val pendingError : NetError.kind option key
```

The error waiting on the socket, read and cleared (read only).

## See also

[`NET_CONN`](../sig/NET_CONN.md), [`TCP`](../sig/TCP.md), [`UDP`](../sig/UDP.md)

---

<sub>Generated by runedoc from lib/net/sockopt\_sig.sml; do not edit.</sub>
