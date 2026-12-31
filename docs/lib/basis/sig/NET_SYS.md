# signature NET_SYS

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; **NET_SYS**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 115 of 115 entries documented |
| Tests | 117 checks of 112 entries |
| Source | [lib/basis/netsys\_sig.sml](../../../../lib/basis/netsys_sig.sml) |

## Synopsis

```sml
signature NET_SYS
structure NetSys :> NET_SYS  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NetSys`](../str/NetSys.md) | NetSys: the system's networking calls, over the primitives `net_*` (src/isa/prims.sml; runtime/sys/sys.h, Networking). Each passes its arguments on as they are -- a slice as its array, its start and its length, read or written in place -- and gives back what the system layer answers; the encodings of the answers to the cold calls (names, interfaces) are read here. | [lib/basis/netsys.sml](../../../../lib/basis/netsys.sml) |

The system's networking calls as Rune's runtime makes them, for the
networking library (lib/net; docs/plans/lib/net.md, Part A): sockets
that are closed on exec from the start, data moved in place, addresses
in one encoding whatever the system, options by Rune's numbers, and waits
that the user's interrupt ends.

A socket is a handle of the system, an `int`: a descriptor on POSIX, a
number of the socket table on Windows, the same number the Basis's
[`Socket`](../str/Socket.md) keeps ([`fromSocket`](#val-fromsocket), [`toSocket`](#val-tosocket)). A call that can fail returns
an `int`: what it gives when that is not negative, and the negation of
the number of an error ([`error`](#val-error)) when it is, so that nothing a call says
is left in the system for the next one to lose. A call that would have
had to wait on a non-blocking socket fails with `EAGAIN` ([`again`](#val-again)).

An address is a string of the layer's encoding: a family byte -- 0 none,
4 IPv4, 6 IPv6, 1 a Unix path, 2 a Linux abstract name -- followed by its
fields, big-endian: for IPv4 the port (2 bytes) and the address (4); for
IPv6 the port, the flow information (4), the scope (4) and the address
(16); for a Unix name its length (2) and its bytes. A call that gives one
writes it at the start of an array of at least [`maxAddr`](#val-maxaddr) bytes, and
[`addrAt`](#val-addrat) reads it back.

The data calls move bytes between the system and a slice in place, and
allocate nothing while they do; none of them waits on a non-blocking
socket. The calls that wait -- [`wait`](#val-wait), [`Poller.wait`](#val-poller.wait), [`resolve`](#val-resolve),
[`nameInfo`](#val-nameinfo), [`interfaces`](#val-interfaces), [`icmpEcho`](#val-icmpecho) \-- hold no pointer into the heap.

> **Deviation** `NET_SYS/not-in-the-specification`. The specification's
> [`Socket`](../str/Socket.md) moves no bytes in place, resolves no IPv6 names, waits for many
> sockets only by `select` and sets few options; this structure is Rune's
> own and does not port to other compilers.

## Contents

[Results](#results) &middot;
[Families, kinds, flags and events, as the calls number them](#families-kinds-flags-and-events-as-the-calls-number-them) &middot;
[Sockets](#sockets) &middot;
[Options](#options) &middot;
[Waiting](#waiting) &middot;
[Names](#names) &middot;
[The Basis's sockets, and the collector](#the-basiss-sockets-and-the-collector)

## Interface

<pre>
signature NET_SYS =
sig
  val <a href="#val-again">again</a> : int -&gt; bool
  val <a href="#val-error">error</a> : int -&gt; OS.syserror
  val <a href="#val-check">check</a> : string * int -&gt; int
  val <a href="#val-inet">inet</a> : int
  val <a href="#val-inet6">inet6</a> : int
  val <a href="#val-unix">unix</a> : int
  val <a href="#val-stream">stream</a> : int
  val <a href="#val-dgram">dgram</a> : int
  val <a href="#val-raw">raw</a> : int
  val <a href="#val-seqpacket">seqpacket</a> : int
  val <a href="#val-peek">peek</a> : int
  val <a href="#val-oob">oob</a> : int
  val <a href="#val-dontroute">dontRoute</a> : int
  val <a href="#val-waitall">waitAll</a> : int
  val <a href="#val-dontwait">dontWait</a> : int
  val <a href="#val-readable">readable</a> : int
  val <a href="#val-writable">writable</a> : int
  val <a href="#val-priority">priority</a> : int
  val <a href="#val-hangup">hangup</a> : int
  val <a href="#val-failed">failed</a> : int
  val <a href="#val-maxaddr">maxAddr</a> : int
  val <a href="#val-addrat">addrAt</a> : Word8Array.array * int -&gt; string
  val <a href="#val-socket">socket</a> : int * int * int * bool -&gt; int
  val <a href="#val-socketpair">socketPair</a> : int * int * bool -&gt; int * int
  val <a href="#val-nonblocking">nonBlocking</a> : int * bool option -&gt; int
  val <a href="#val-bind">bind</a> : int * string -&gt; int
  val <a href="#val-listen">listen</a> : int * int -&gt; int
  val <a href="#val-connect">connect</a> : int * string -&gt; int
  val <a href="#val-connectresult">connectResult</a> : int -&gt; int
  val <a href="#val-accept">accept</a> : int * bool * Word8Array.array -&gt; int
  val <a href="#val-recv">recv</a> : int * Word8ArraySlice.slice * int -&gt; int
  val <a href="#val-send">send</a> : int * Word8VectorSlice.slice * int -&gt; int
  val <a href="#val-sendarr">sendArr</a> : int * Word8ArraySlice.slice * int -&gt; int
  val <a href="#val-sendv">sendv</a> : int * Word8VectorSlice.slice list * int -&gt; int
  val <a href="#val-recvfrom">recvFrom</a> : int * Word8ArraySlice.slice * int * Word8Array.array -&gt; int
  val <a href="#val-sendto">sendTo</a> : int * Word8VectorSlice.slice * int * string -&gt; int
  val <a href="#val-sendarrto">sendArrTo</a> : int * Word8ArraySlice.slice * int * string -&gt; int
  val <a href="#val-recvmsg">recvMsg</a> : int * Word8ArraySlice.slice * int * Word8Array.array -&gt; int
  val <a href="#val-sendmsg">sendMsg</a> : int * Word8VectorSlice.slice list * int * string -&gt; int
  val <a href="#val-recvbatch">recvBatch</a> : int * Word8Array.array * (int * int) list * int * Word8Array.array -&gt; int
  val <a href="#val-sendbatch">sendBatch</a> : int * (string * Word8VectorSlice.slice) list * int -&gt; int
  val <a href="#val-shutdown">shutdown</a> : int * int -&gt; int
  val <a href="#val-close">close</a> : int -&gt; int
  val <a href="#val-localaddr">localAddr</a> : int * Word8Array.array -&gt; int
  val <a href="#val-peeraddr">peerAddr</a> : int * Word8Array.array -&gt; int
  val <a href="#val-sendfile">sendFile</a> : int * int * Position.int * int -&gt; int
  structure <a href="#str-opt">Opt</a> :
  sig
    val <a href="#val-opt.reuseaddr">reuseAddr</a> : int
    val <a href="#val-opt.reuseport">reusePort</a> : int
    val <a href="#val-opt.keepalive">keepAlive</a> : int
    val <a href="#val-opt.keepidle">keepIdle</a> : int
    val <a href="#val-opt.keepinterval">keepInterval</a> : int
    val <a href="#val-opt.keepcount">keepCount</a> : int
    val <a href="#val-opt.sendbuffer">sendBuffer</a> : int
    val <a href="#val-opt.receivebuffer">receiveBuffer</a> : int
    val <a href="#val-opt.broadcast">broadcast</a> : int
    val <a href="#val-opt.linger">linger</a> : int
    val <a href="#val-opt.error">error</a> : int
    val <a href="#val-opt.kind">kind</a> : int
    val <a href="#val-opt.bindtodevice">bindToDevice</a> : int
    val <a href="#val-opt.nodelay">noDelay</a> : int
    val <a href="#val-opt.usertimeout">userTimeout</a> : int
    val <a href="#val-opt.notsentlowwater">notSentLowWater</a> : int
    val <a href="#val-opt.cork">cork</a> : int
    val <a href="#val-opt.fastopen">fastOpen</a> : int
    val <a href="#val-opt.v6only">v6Only</a> : int
    val <a href="#val-opt.ttl">ttl</a> : int
    val <a href="#val-opt.trafficclass">trafficClass</a> : int
    val <a href="#val-opt.dontfragment">dontFragment</a> : int
    val <a href="#val-opt.mtu">mtu</a> : int
    val <a href="#val-opt.multicastttl">multicastTtl</a> : int
    val <a href="#val-opt.multicastloop">multicastLoop</a> : int
    val <a href="#val-opt.multicastinterface">multicastInterface</a> : int
    val <a href="#val-opt.join">join</a> : int
    val <a href="#val-opt.leave">leave</a> : int
    val <a href="#val-opt.receivepacketinfo">receivePacketInfo</a> : int
    val <a href="#val-opt.receivetrafficclass">receiveTrafficClass</a> : int
    val <a href="#val-opt.receivehoplimit">receiveHopLimit</a> : int
    val <a href="#val-opt.udpsegment">udpSegment</a> : int
    val <a href="#val-opt.udpgro">udpGro</a> : int
    val <a href="#val-opt.tcpinfo">tcpInfo</a> : int
    val <a href="#val-opt.receivelowwater">receiveLowWater</a> : int
    val <a href="#val-opt.oobinline">oobInline</a> : int
    val <a href="#val-opt.dontroute">dontRoute</a> : int
    val <a href="#val-opt.debug">debug</a> : int
    val <a href="#val-opt.nread">nread</a> : int
    val <a href="#val-opt.atmark">atMark</a> : int
    val <a href="#val-opt.domain">domain</a> : int
    val <a href="#val-opt.exclusiveaddruse">exclusiveAddrUse</a> : int
    val <a href="#val-opt.peercredentials">peerCredentials</a> : int
    val <a href="#val-opt.acceptconn">acceptConn</a> : int
  end
  val <a href="#val-getopt">getOpt</a> : int * int -&gt; int
  val <a href="#val-setopt">setOpt</a> : int * int * int -&gt; int
  val <a href="#val-setoptbytes">setOptBytes</a> : int * int * string -&gt; int
  val <a href="#val-getoptbytes">getOptBytes</a> : int * int * Word8Array.array -&gt; int
  val <a href="#val-wait">wait</a> : int * int * Time.time option -&gt; int
  structure <a href="#str-poller">Poller</a> :
  sig
    val <a href="#val-poller.create">create</a> : bool -&gt; int
    val <a href="#val-poller.control">control</a> : int * int * int * int -&gt; int
    val <a href="#val-poller.wait">wait</a> : int * Word8Array.array * Time.time option -&gt; int
    val <a href="#val-poller.close">close</a> : int -&gt; int
    val <a href="#val-poller.backend">backend</a> : int -&gt; string
  end
  exception <a href="#exn-resolver">Resolver</a> of int
  type <a href="#type-resolved">resolved</a> = {<a href="#fld-resolved.kind">kind</a> : int, <a href="#fld-resolved.protocol">protocol</a> : int, <a href="#fld-resolved.address">address</a> : string}
  val <a href="#val-resolve">resolve</a> : {<a href="#fld-resolve.host">host</a> : string, <a href="#fld-resolve.service">service</a> : string, <a href="#fld-resolve.family">family</a> : int, <a href="#fld-resolve.kind">kind</a> : int, <a href="#fld-resolve.flags">flags</a> : int}
                -&gt; {canonical : string option, results : resolved list}
  val <a href="#val-nameinfo">nameInfo</a> : string * int -&gt; string * string
  type <a href="#type-interface">interface</a> = {<a href="#fld-interface.name">name</a> : string, <a href="#fld-interface.index">index</a> : int, <a href="#fld-interface.flags">flags</a> : int, <a href="#fld-interface.mtu">mtu</a> : int, <a href="#fld-interface.hardware">hardware</a> : string,
                    <a href="#fld-interface.addresses">addresses</a> : (int * string) list}
  val <a href="#val-interfaces">interfaces</a> : unit -&gt; interface list
  val <a href="#val-interfaceindex">interfaceIndex</a> : string -&gt; int
  val <a href="#val-interfacename">interfaceName</a> : int -&gt; string
  val <a href="#val-icmpecho">icmpEcho</a> : string * string * Time.time option * Word8Array.array -&gt; int
  val <a href="#val-fromsocket">fromSocket</a> : ('af, 'sock_type) Socket.sock -&gt; int
  val <a href="#val-tosocket">toSocket</a> : int -&gt; ('af, 'sock_type) Socket.sock
  val <a href="#val-iodesc">ioDesc</a> : int -&gt; OS.IO.iodesc
  val <a href="#val-stablebytes">stableBytes</a> : unit -&gt; int option
end
</pre>

## Results

### <a name="val-again"></a>`again`

```sml
val again : int -> bool
```

`again r` is whether the call that returned `r` would have had to wait:
`EAGAIN` (or `EWOULDBLOCK`), or a connection still being made
(`EINPROGRESS`).

**Example** `again 0 = false`

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `count`

</details>

### <a name="val-error"></a>`error`

```sml
val error : int -> OS.syserror
```

`error r` is the error a negative result names.

**Raises** [`Domain`](../sig/GENERAL.md#exn-domain) when `r` is not negative.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `count` (raises)

</details>

### <a name="val-check"></a>`check`

```sml
val check : string * int -> int
```

`check (name, r)` is `r` when it is not negative.

**Raises** [`OS.SysErr`](../sig/OS.md#exn-syserr) with `error r`, its message beginning with `name`,
when it is.

**Example** `check ("a call", 3) = 3`

<details><summary>Tests (2)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `count` &middot; `failure` (raises)

</details>

## Families, kinds, flags and events, as the calls number them

### <a name="val-inet"></a>`inet`

```sml
val inet : int
```

The domain of IPv4.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-socket's-domain`

</details>

### <a name="val-inet6"></a>`inet6`

```sml
val inet6 : int
```

The domain of IPv6.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-socket's-domain`

</details>

### <a name="val-unix"></a>`unix`

```sml
val unix : int
```

The domain of names in the file system (and Linux's abstract ones).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-pair's-domain`

</details>

### <a name="val-stream"></a>`stream`

```sml
val stream : int
```

The kind of a stream socket.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-socket's-kind`

</details>

### <a name="val-dgram"></a>`dgram`

```sml
val dgram : int
```

The kind of a datagram socket.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-socket's-kind`

</details>

### <a name="val-raw"></a>`raw`

```sml
val raw : int
```

The kind of a raw socket.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `distinct`

</details>

### <a name="val-seqpacket"></a>`seqpacket`

```sml
val seqpacket : int
```

The kind of a socket of records, in order and whole.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-pair's-kind`

</details>

### <a name="val-peek"></a>`peek`

```sml
val peek : int
```

A receive's flag: look at what has come without taking it.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-bytes-stay`

</details>

### <a name="val-oob"></a>`oob`

```sml
val oob : int
```

A flag: the out-of-band byte.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-flag-bit`

</details>

### <a name="val-dontroute"></a>`dontRoute`

```sml
val dontRoute : int
```

A send's flag: to a host on a network of this machine's alone.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-flag-bit`

</details>

### <a name="val-waitall"></a>`waitAll`

```sml
val waitAll : int
```

A receive's flag: the whole of what is asked for, waiting for it.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-whole`

</details>

### <a name="val-dontwait"></a>`dontWait`

```sml
val dontWait : int
```

A flag: this call does not wait, whatever the socket's mode.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-blocking-socket-does-not-wait`

</details>

### <a name="val-readable"></a>`readable`

```sml
val readable : int
```

An event: there is something to read, or the end of the stream.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `after-a-send`

</details>

### <a name="val-writable"></a>`writable`

```sml
val writable : int
```

An event: there is room to write.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-fresh-pair`

</details>

### <a name="val-priority"></a>`priority`

```sml
val priority : int
```

An event: an out-of-band byte waits.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `an-event-bit`

</details>

### <a name="val-hangup"></a>`hangup`

```sml
val hangup : int
```

An event seen: the other end has gone.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-peer-gone`

</details>

### <a name="val-failed"></a>`failed`

```sml
val failed : int
```

An event seen: the socket has an error waiting.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `an-event-bit`

</details>

### <a name="val-maxaddr"></a>`maxAddr`

```sml
val maxAddr : int
```

The longest an address of the layer's encoding is, in bytes.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `holds-a-path`

</details>

### <a name="val-addrat"></a>`addrAt`

```sml
val addrAt : Word8Array.array * int -> string
```

`addrAt (a, i)` is the address of the layer's encoding at `i` of `a`.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) when `a` does not hold a whole one there.

<details><summary>Tests (2)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `each-family` &middot; `Subscript-cut` (raises)

</details>

## Sockets

### <a name="val-socket"></a>`socket`

```sml
val socket : int * int * int * bool -> int
```

`socket (domain, kind, protocol, nonBlocking)` is a new socket, closed on
exec, non-blocking where asked. `protocol` is IANA's number, or 0 for
the kind's own.

<details><summary>Tests (2)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `closed-on-exec` &middot; `non-blocking-where-asked`

</details>

### <a name="val-socketpair"></a>`socketPair`

```sml
val socketPair : int * int * bool -> int * int
```

`socketPair (domain, kind, nonBlocking)` is two sockets connected to
each other.

**Raises** [`OS.SysErr`](../sig/OS.md#exn-syserr) where the system makes none.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `connected`

</details>

### <a name="val-nonblocking"></a>`nonBlocking`

```sml
val nonBlocking : int * bool option -> int
```

`nonBlocking (h, mode)` puts `h` in non-blocking mode (`SOME true`) or
takes it out (`SOME false`), or leaves it (`NONE`): 1 or 0, what it was.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `what-it-was`

</details>

### <a name="val-bind"></a>`bind`

```sml
val bind : int * string -> int
```

`bind (h, addr)` gives `h` the address `addr`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `address-in-use`

</details>

### <a name="val-listen"></a>`listen`

```sml
val listen : int * int -> int
```

`listen (h, backlog)` lets `h` keep `backlog` connections waiting.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `accepts-connections`

</details>

### <a name="val-connect"></a>`connect`

```sml
val connect : int * string -> int
```

`connect (h, addr)` connects `h` to `addr`; [`again`](#val-again) of the result where
the connection goes on, which [`connectResult`](#val-connectresult) then ends.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `tcp-loopback`

</details>

### <a name="val-connectresult"></a>`connectResult`

```sml
val connectResult : int -> int
```

`connectResult h` is 0 where the connection `h` began was made, and its
error where it was not.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `refused`

</details>

### <a name="val-accept"></a>`accept`

```sml
val accept : int * bool * Word8Array.array -> int
```

`accept (h, nonBlocking, peer)` is a connection waiting on `h`, closed on
exec and non-blocking where asked; the peer's address is written at the
start of `peer`.

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) where `peer` is shorter than [`maxAddr`](#val-maxaddr).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `Subscript-short-address` (raises)

</details>

### <a name="val-recv"></a>`recv`

```sml
val recv : int * Word8ArraySlice.slice * int -> int
```

`recv (h, slice, flags)` reads into `slice` in place: the bytes read, 0
at the end of the stream.

<details><summary>Tests (2)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `in-place-loopback` &middot; `Subscript-outside` (raises)

</details>

### <a name="val-send"></a>`send`

```sml
val send : int * Word8VectorSlice.slice * int -> int
```

`send (h, slice, flags)` writes the bytes of `slice`: how many went. A
peer that has gone is `EPIPE`, never a signal.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-peer-gone`

</details>

### <a name="val-sendarr"></a>`sendArr`

```sml
val sendArr : int * Word8ArraySlice.slice * int -> int
```

`sendArr (h, slice, flags)` is [`send`](#val-send) from an array's slice.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `from-an-array`

</details>

### <a name="val-sendv"></a>`sendv`

```sml
val sendv : int * Word8VectorSlice.slice list * int -> int
```

`sendv (h, slices, flags)` writes the slices in order in one call: how
many bytes went. At most 1024 slices.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `gathered`

</details>

### <a name="val-recvfrom"></a>`recvFrom`

```sml
val recvFrom : int * Word8ArraySlice.slice * int * Word8Array.array -> int
```

`recvFrom (h, slice, flags, from)` reads one datagram into `slice` and
its source's address into `from`: the bytes read.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-source`

</details>

### <a name="val-sendto"></a>`sendTo`

```sml
val sendTo : int * Word8VectorSlice.slice * int * string -> int
```

`sendTo (h, slice, flags, addr)` sends one datagram to `addr`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `one-datagram`

</details>

### <a name="val-sendarrto"></a>`sendArrTo`

```sml
val sendArrTo : int * Word8ArraySlice.slice * int * string -> int
```

`sendArrTo (h, slice, flags, addr)` is [`sendTo`](#val-sendto) from an array's slice.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `from-an-array`

</details>

### <a name="val-recvmsg"></a>`recvMsg`

```sml
val recvMsg : int * Word8ArraySlice.slice * int * Word8Array.array -> int
```

`recvMsg (h, slice, flags, meta)` is [`recvFrom`](#val-recvfrom) that also writes into
`meta` what the socket was asked to tell.

That is two bytes of its length, the source's address, then records of a
type, a length and a value (docs/bytecode.md, `net_recvmsg`).

**Raises** [`Subscript`](../sig/GENERAL.md#exn-subscript) where `meta` is shorter than `maxAddr + 2`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-source-in-meta`

</details>

### <a name="val-sendmsg"></a>`sendMsg`

```sml
val sendMsg : int * Word8VectorSlice.slice list * int * string -> int
```

`sendMsg (h, slices, flags, meta)` sends the slices as one datagram, with
the destination's address and the records of `meta`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `gathered-to-an-address`

</details>

### <a name="val-recvbatch"></a>`recvBatch`

```sml
val recvBatch : int * Word8Array.array * (int * int) list * int * Word8Array.array -> int
```

`recvBatch (h, a, runs, flags, meta)` receives up to one datagram into
each run `(offset, length)` of `a`: how many came.

It is one call where the system can. `meta` gets each one's length (4
bytes), whether it was cut (1) and its source's address. At most 64
runs.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `two-datagrams`

</details>

### <a name="val-sendbatch"></a>`sendBatch`

```sml
val sendBatch : int * (string * Word8VectorSlice.slice) list * int -> int
```

`sendBatch (h, datagrams, flags)` sends each slice to its address (the
family 0: the socket's peer): how many went. At most 64.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `each-to-its-address`

</details>

### <a name="val-shutdown"></a>`shutdown`

```sml
val shutdown : int * int -> int
```

`shutdown (h, how)` stops receiving (0), sending (1) or both (2).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-end-for-the-peer`

</details>

### <a name="val-close"></a>`close`

```sml
val close : int -> int
```

`close h` closes `h`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `twice`

</details>

### <a name="val-localaddr"></a>`localAddr`

```sml
val localAddr : int * Word8Array.array -> int
```

`localAddr (h, out)` writes the address of `h` at the start of `out`: its
length.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-peer's-peerAddr`

</details>

### <a name="val-peeraddr"></a>`peerAddr`

```sml
val peerAddr : int * Word8Array.array -> int
```

`peerAddr (h, out)` writes the address at the other end.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `not-connected`

</details>

### <a name="val-sendfile"></a>`sendFile`

```sml
val sendFile : int * int * Position.int * int -> int
```

`sendFile (h, fd, offset, n)` sends up to `n` bytes of the file `fd` from
`offset` by the system's own copy: how many went; `ENOSYS` where the
system has no such copy.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-bytes-or-ENOSYS`

</details>

## Options

### <a name="str-opt"></a>`Opt`

The options of a socket, by Rune's numbers, which the layer turns into
the system's own: `ENOPROTOOPT` where the system has no such option.

A value is an `int`: 0 or 1 for a switch, seconds for `keepIdle` and
`keepInterval`, milliseconds for `userTimeout`, an interface's index for
`multicastInterface`.

#### <a name="val-opt.reuseaddr"></a>`reuseAddr`

```sml
val reuseAddr : int
```

Bind an address that a closed connection still holds (POSIX's
SO\_REUSEADDR; on Windows, whose sockets do so already, remembered).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.reuseport"></a>`reusePort`

```sml
val reusePort : int
```

Several sockets bind one address and share what comes (Linux).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set-or-none`

</details>

#### <a name="val-opt.keepalive"></a>`keepAlive`

```sml
val keepAlive : int
```

Probe a connection that is idle.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.keepidle"></a>`keepIdle`

```sml
val keepIdle : int
```

The seconds idle before the first probe.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `seconds`

</details>

#### <a name="val-opt.keepinterval"></a>`keepInterval`

```sml
val keepInterval : int
```

The seconds between probes.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `seconds`

</details>

#### <a name="val-opt.keepcount"></a>`keepCount`

```sml
val keepCount : int
```

The probes unanswered before the connection is dropped.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `probes`

</details>

#### <a name="val-opt.sendbuffer"></a>`sendBuffer`

```sml
val sendBuffer : int
```

The bytes the system buffers for sending.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `at-least`

</details>

#### <a name="val-opt.receivebuffer"></a>`receiveBuffer`

```sml
val receiveBuffer : int
```

The bytes the system buffers for receiving.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `at-least`

</details>

#### <a name="val-opt.broadcast"></a>`broadcast`

```sml
val broadcast : int
```

Send datagrams to a broadcast address.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.linger"></a>`linger`

```sml
val linger : int
```

SO\_LINGER: read, 0 when off and the seconds plus 1 when on; set, the
seconds, a negative number turning it off.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `seconds-plus-one`

</details>

#### <a name="val-opt.error"></a>`error`

```sml
val error : int
```

The error waiting on the socket, read and cleared: its number, 0 for
none.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `none-waiting`

</details>

#### <a name="val-opt.kind"></a>`kind`

```sml
val kind : int
```

The socket's kind (read only).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `read-only`

</details>

#### <a name="val-opt.bindtodevice"></a>`bindToDevice`

```sml
val bindToDevice : int
```

Send only from this device (Linux; [`setOptBytes`](#val-setoptbytes), the device's name).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `as-bytes`

</details>

#### <a name="val-opt.nodelay"></a>`noDelay`

```sml
val noDelay : int
```

Send small writes at once (TCP\_NODELAY).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.usertimeout"></a>`userTimeout`

```sml
val userTimeout : int
```

The milliseconds sent data may go unacknowledged before the
connection is dropped.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `milliseconds`

</details>

#### <a name="val-opt.notsentlowwater"></a>`notSentLowWater`

```sml
val notSentLowWater : int
```

The bytes not yet sent below which the socket is writable (Linux).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `bytes`

</details>

#### <a name="val-opt.cork"></a>`cork`

```sml
val cork : int
```

Hold back partial segments (TCP\_CORK, TCP\_NOPUSH).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.fastopen"></a>`fastOpen`

```sml
val fastOpen : int
```

The queue of connections that bring data in their SYN (TCP Fast Open).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-listener's-queue`

</details>

#### <a name="val-opt.v6only"></a>`v6Only`

```sml
val v6Only : int
```

An IPv6 socket that does not take IPv4.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `both-ways`

</details>

#### <a name="val-opt.ttl"></a>`ttl`

```sml
val ttl : int
```

The hop limit of what is sent (IP\_TTL, IPV6\_UNICAST\_HOPS).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `hops`

</details>

#### <a name="val-opt.trafficclass"></a>`trafficClass`

```sml
val trafficClass : int
```

The traffic class of what is sent, with its ECN bits (IP\_TOS,
IPV6\_TCLASS).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `with-ECN`

</details>

#### <a name="val-opt.dontfragment"></a>`dontFragment`

```sml
val dontFragment : int
```

Send datagrams that may not be fragmented.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set-or-none`

</details>

#### <a name="val-opt.mtu"></a>`mtu`

```sml
val mtu : int
```

The path's MTU, of a connected socket (read only).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `of-a-connected-socket`

</details>

#### <a name="val-opt.multicastttl"></a>`multicastTtl`

```sml
val multicastTtl : int
```

The hop limit of multicast datagrams sent.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `hops`

</details>

#### <a name="val-opt.multicastloop"></a>`multicastLoop`

```sml
val multicastLoop : int
```

Hear one's own multicast datagrams.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `off`

</details>

#### <a name="val-opt.multicastinterface"></a>`multicastInterface`

```sml
val multicastInterface : int
```

The interface multicast datagrams go out on, by index.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-default`

</details>

#### <a name="val-opt.join"></a>`join`

```sml
val join : int
```

Join a group ([`setOptBytes`](#val-setoptbytes): the interface (4 bytes), the group's
address, then a source's or the family 0).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-group`

</details>

#### <a name="val-opt.leave"></a>`leave`

```sml
val leave : int
```

Leave one, likewise.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-group-joined`

</details>

#### <a name="val-opt.receivepacketinfo"></a>`receivePacketInfo`

```sml
val receivePacketInfo : int
```

Tell, of each datagram, the address it was sent to and the
interface it came in on ([`recvMsg`](#val-recvmsg)).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.receivetrafficclass"></a>`receiveTrafficClass`

```sml
val receiveTrafficClass : int
```

Tell each datagram's traffic class.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set-or-none`

</details>

#### <a name="val-opt.receivehoplimit"></a>`receiveHopLimit`

```sml
val receiveHopLimit : int
```

Tell each datagram's hop limit.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.udpsegment"></a>`udpSegment`

```sml
val udpSegment : int
```

The size of the segments a send is cut into by the system (GSO).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `bytes`

</details>

#### <a name="val-opt.udpgro"></a>`udpGro`

```sml
val udpGro : int
```

Let the system join datagrams that come together (GRO).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.tcpinfo"></a>`tcpInfo`

```sml
val tcpInfo : int
```

What the system says of a connection ([`getOptBytes`](#val-getoptbytes)).

That is the round trip and its variance in microseconds, 4 bytes each,
the congestion window in bytes, 8, the segment's size, 4, and the
segments sent again, 4.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `of-a-connection`

</details>

#### <a name="val-opt.receivelowwater"></a>`receiveLowWater`

```sml
val receiveLowWater : int
```

The bytes a receive waits for.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `bytes`

</details>

#### <a name="val-opt.oobinline"></a>`oobInline`

```sml
val oobInline : int
```

Out-of-band bytes come in the stream.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.dontroute"></a>`dontRoute`

```sml
val dontRoute : int
```

Send without routing.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `set`

</details>

#### <a name="val-opt.debug"></a>`debug`

```sml
val debug : int
```

The system's debugging of the socket.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `read`

</details>

#### <a name="val-opt.nread"></a>`nread`

```sml
val nread : int
```

The bytes that can be read at once (read only).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `what-waits`

</details>

#### <a name="val-opt.atmark"></a>`atMark`

```sml
val atMark : int
```

Whether the next byte is the out-of-band mark (read only).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `no-mark`

</details>

#### <a name="val-opt.domain"></a>`domain`

```sml
val domain : int
```

The socket's domain, as [`inet`](#val-inet), [`inet6`](#val-inet6) or [`unix`](#val-unix) (read only).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `read-only`

</details>

#### <a name="val-opt.exclusiveaddruse"></a>`exclusiveAddrUse`

```sml
val exclusiveAddrUse : int
```

No other socket may bind the address (Windows).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `Windows'`

</details>

#### <a name="val-opt.peercredentials"></a>`peerCredentials`

```sml
val peerCredentials : int
```

The peer's process, user and group (Linux; [`getOptBytes`](#val-getoptbytes), 4 bytes
each).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `this-process`

</details>

#### <a name="val-opt.acceptconn"></a>`acceptConn`

```sml
val acceptConn : int
```

Whether the socket listens (read only).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `not-yet`

</details>

### <a name="val-getopt"></a>`getOpt`

```sml
val getOpt : int * int -> int
```

`getOpt (h, opt)` is the value of `opt` on `h`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `an-unknown-option`

</details>

### <a name="val-setopt"></a>`setOpt`

```sml
val setOpt : int * int * int -> int
```

`setOpt (h, opt, v)` sets it.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-closed-socket`

</details>

### <a name="val-setoptbytes"></a>`setOptBytes`

```sml
val setOptBytes : int * int * string -> int
```

`setOptBytes (h, opt, v)` sets an option whose value is a record.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `not-a-record-option`

</details>

### <a name="val-getoptbytes"></a>`getOptBytes`

```sml
val getOptBytes : int * int * Word8Array.array -> int
```

`getOptBytes (h, opt, out)` reads one into `out`: its length.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `not-a-record-option`

</details>

## Waiting

### <a name="val-wait"></a>`wait`

```sml
val wait : int * int * Time.time option -> int
```

`wait (h, events, limit)` waits until `h` is ready for the `events` or
`limit` passes: the events seen; 0 at the limit.

The events asked for are [`readable`](#val-readable), [`writable`](#val-writable) and [`priority`](#val-priority); those
seen may also be [`hangup`](#val-hangup) and [`failed`](#val-failed). A limit `NONE` is no limit.

**Raises** [`SML90.Interrupt`](../sig/SML90.md#exn-interrupt) where the user's interrupt, caught
([`Runtime.catchInterrupt`](../sig/RUNTIME.md#val-catchinterrupt)), ends the wait.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `the-limit`

</details>

### <a name="str-poller"></a>`Poller`

A set of sockets waited on together: epoll on Linux, `poll` elsewhere in
POSIX, `WSAPoll` on Windows.

What it reports is level-triggered: a socket is reported at every wait
while it is ready. A set belongs to the process that made it: after a
fork, the child's calls fail with `EBADF`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `two-backends`

</details>

#### <a name="val-poller.create"></a>`create`

```sml
val create : bool -> int
```

`create portable` is a new set: with `portable`, the `poll` one.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-set`

</details>

#### <a name="val-poller.control"></a>`control`

```sml
val control : int * int * int * int -> int
```

`control (p, h, events, token)` watches `h` for `events` under `token`
(not negative); `events` 0 stops watching it.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `forget`

</details>

#### <a name="val-poller.wait"></a>`wait`

```sml
val wait : int * Word8Array.array * Time.time option -> int
```

`wait (p, out, limit)` waits until a socket of `p` is ready or `limit`
passes: how many are.

It writes into `out` a record of 8 bytes for each one ready: its
token, then its events, big-endian. A socket that another fiber has
`p` watch meanwhile is waited for as well, and where one closes `p`
the wait is over and fails with `EBADF`.

**Raises** [`SML90.Interrupt`](../sig/SML90.md#exn-interrupt) as [`NetSys.wait`](#val-wait) raises it.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `level-triggered`

</details>

#### <a name="val-poller.close"></a>`close`

```sml
val close : int -> int
```

`close p` frees `p`.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `twice`

</details>

#### <a name="val-poller.backend"></a>`backend`

```sml
val backend : int -> string
```

`backend p` is "epoll", "poll" or "wsapoll".

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-name`

</details>

## Names

### <a name="exn-resolver"></a>`Resolver`

```sml
exception Resolver of int
```

What the resolver says when it has no answer, by a number.

1 no such name, 2 try again, 3 failed, 4 the family, 5 the service, 6
out of memory, 7 the flags, 8 the kind, 9 another reason.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `no-such-name` (raises)

</details>

### <a name="type-resolved"></a>`resolved`

```sml
type resolved = {kind : int, protocol : int, address : string}
```

An answer of the resolver: a socket's kind, its protocol and the
address.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolved.kind"></a>`kind` | `int` |  |
| <a name="fld-resolved.protocol"></a>`protocol` | `int` |  |
| <a name="fld-resolved.address"></a>`address` | `string` |  |

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : {host : string, service : string, family : int, kind : int, flags : int}
              -> {canonical : string option, results : resolved list}
```

`resolve {host, service, family, kind, flags}` is what getaddrinfo
answers, in its order. The calling fiber waits for it, and no other.

`family` is 0 any, 1 IPv4, 2 IPv6; `kind` 0 any, 1 stream, 2 datagram;
`flags` the sum of 1 (passive), 2 (a numeric host), 4 (a numeric
service), 8 (the families the machine has) and 16 (the canonical
name).

**Raises** [`Resolver`](#exn-resolver), or [`OS.SysErr`](../sig/OS.md#exn-syserr) where the system failed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolve.host"></a>`host` | `string` |  |
| <a name="fld-resolve.service"></a>`service` | `string` |  |
| <a name="fld-resolve.family"></a>`family` | `int` |  |
| <a name="fld-resolve.kind"></a>`kind` | `int` |  |
| <a name="fld-resolve.flags"></a>`flags` | `int` |  |

<details><summary>Tests (2)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `numeric` &middot; `Resolver-name-for-number` (raises)

</details>

### <a name="val-nameinfo"></a>`nameInfo`

```sml
val nameInfo : string * int -> string * string
```

`nameInfo (addr, flags)` is the host and the service of an address, as
getnameinfo gives them.

`flags` is the sum of 1 (a numeric host), 2 (a numeric service), 4 (a
name, or failure), 8 (a datagram's service) and 16 (no domain for a
local host).

**Raises** [`Resolver`](#exn-resolver), or [`OS.SysErr`](../sig/OS.md#exn-syserr).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `numeric`

</details>

### <a name="type-interface"></a>`interface`

```sml
type interface = {name : string, index : int, flags : int, mtu : int, hardware : string,
                  addresses : (int * string) list}
```

An interface of the machine.

That is its name, its index, its flags (the sum of 1 up, 2 running, 4
loopback, 8 multicast, 16 point-to-point and 32 broadcast), its MTU (0
unknown), its hardware address and its addresses, each with the length
of its prefix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-interface.name"></a>`name` | `string` |  |
| <a name="fld-interface.index"></a>`index` | `int` |  |
| <a name="fld-interface.flags"></a>`flags` | `int` |  |
| <a name="fld-interface.mtu"></a>`mtu` | `int` |  |
| <a name="fld-interface.hardware"></a>`hardware` | `string` |  |
| <a name="fld-interface.addresses"></a>`addresses` | `(int * string) list` |  |

### <a name="val-interfaces"></a>`interfaces`

```sml
val interfaces : unit -> interface list
```

`interfaces ()` is the machine's interfaces.

**Raises** [`OS.SysErr`](../sig/OS.md#exn-syserr) where the system will not say.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `loopback`

</details>

### <a name="val-interfaceindex"></a>`interfaceIndex`

```sml
val interfaceIndex : string -> int
```

`interfaceIndex name` is the index of an interface, 0 where there is
none.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `of-each-interface`

</details>

### <a name="val-interfacename"></a>`interfaceName`

```sml
val interfaceName : int -> string
```

`interfaceName i` is its name, "" where there is none.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `of-each-index`

</details>

### <a name="val-icmpecho"></a>`icmpEcho`

```sml
val icmpEcho : string * string * Time.time option * Word8Array.array -> int
```

`icmpEcho (addr, payload, limit, out)` is an echo of ICMP to `addr` made
by the system itself (Windows): the length written to `out`.

`out` gets the round trip in microseconds (4 bytes), the hop limit (1)
and the address that answered. `ENOSYS` where a program makes the echo
with a socket.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `Windows'-or-ENOSYS`

</details>

## The Basis's sockets, and the collector

### <a name="val-fromsocket"></a>`fromSocket`

```sml
val fromSocket : ('af, 'sock_type) Socket.sock -> int
```

`fromSocket s` is the handle of a socket of the Basis.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `same-handle`

</details>

### <a name="val-tosocket"></a>`toSocket`

```sml
val toSocket : int -> ('af, 'sock_type) Socket.sock
```

`toSocket h` is the Basis's socket of a handle, whose family and kind
the caller vouches for.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `fromSocket's-inverse`

</details>

### <a name="val-iodesc"></a>`ioDesc`

```sml
val ioDesc : int -> OS.IO.iodesc
```

`ioDesc h` is the descriptor of `h`, for [`OS.IO`](../str/OS.IO.md).

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `a-socket`

</details>

### <a name="val-stablebytes"></a>`stableBytes`

```sml
val stableBytes : unit -> int option
```

`stableBytes ()` is the least length of a byte array that the collector
never moves, or `NONE` where any may move.

Such an array is one a completion of the system could write into after
the call that began it returns.

<details><summary>Tests (1)</summary>

For `NetSys`, in [tests/basis/netsys.sml](../../../../tests/basis/netsys.sml): `positive-or-none`

</details>

## See also

[`SOCKET`](../sig/SOCKET.md), [`INET6_SOCK`](../sig/INET6_SOCK.md), [`NET_HOST_DB`](../sig/NET_HOST_DB.md), [`OS_IO`](../sig/OS_IO.md), [`SHM`](../sig/SHM.md)

---

<sub>Generated by runedoc from lib/basis/netsys\_sig.sml; do not edit.</sub>
