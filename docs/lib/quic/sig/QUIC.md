# signature QUIC

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_sig.sml](../../../../lib/quic/quic_sig.sml) |

## Synopsis

```sml
signature QUIC
structure Quic :> QUIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Quic`](../str/Quic.md) | Quic: Direct-style (`Udp`) and event-loop (`NetLoop`) QUIC client and server drivers over sans-I/O [`QuicConn`](../str/QuicConn.md) (docs/plans/lib/http.md, M3). | [lib/quic/quic.sml](../../../../lib/quic/quic.sml) |

Direct-style ([`Udp`](../../net/str/Udp.md)) and event-loop ([`NetLoop`](../../net/str/NetLoop.md)) QUIC client and server
drivers built over the sans-I/O [`QuicConn`](../str/QuicConn.md) core, compatible with both OS UDP
sockets and deterministic `SimNet`.

## Contents

[Direct-Style Client](#direct-style-client) &middot;
[Event-Loop Client and Multi-Connection Server](#event-loop-client-and-multi-connection-server)

## Interface

<pre>
signature QUIC =
sig
  type <a href="#type-client">client</a>
  type <a href="#type-loop_conn">loop_conn</a>
  type <a href="#type-server">server</a>
  val <a href="#val-connect">connect</a> : {
    <a href="#fld-connect.remote">remote</a> : SockAddr.t,
    <a href="#fld-connect.host">host</a> : string option,
    <a href="#fld-connect.tls">tls</a> : TlsConfig.client_config,
    <a href="#fld-connect.version">version</a> : Word32.word,
    <a href="#fld-connect.transportparams">transportParams</a> : QuicTypes.transport_params,
    <a href="#fld-connect.deadline">deadline</a> : NetDeadline.t
  } -&gt; client
  val <a href="#val-connecthost">connectHost</a> : {
    <a href="#fld-connecthost.host">host</a> : string,
    <a href="#fld-connecthost.port">port</a> : int,
    <a href="#fld-connecthost.resolver">resolver</a> : NetResolver.resolver,
    <a href="#fld-connecthost.tls">tls</a> : TlsConfig.client_config,
    <a href="#fld-connecthost.version">version</a> : Word32.word,
    <a href="#fld-connecthost.transportparams">transportParams</a> : QuicTypes.transport_params,
    <a href="#fld-connecthost.deadline">deadline</a> : NetDeadline.t
  } -&gt; client
  val <a href="#val-clientconn">clientConn</a> : client -&gt; QuicConn.conn
  val <a href="#val-clientlocaladdr">clientLocalAddr</a> : client -&gt; SockAddr.t
  val <a href="#val-flush">flush</a> : client -&gt; unit
  val <a href="#val-step">step</a> : client * NetDeadline.t -&gt; QuicConn.event list
  val <a href="#val-readstreamall">readStreamAll</a> : client * QuicTypes.stream_id * {<a href="#fld-readstreamall.maxbytes">maxBytes</a> : int, <a href="#fld-readstreamall.deadline">deadline</a> : NetDeadline.t} -&gt; Word8Vector.vector
  val <a href="#val-tostream">toStream</a> : client * QuicTypes.stream_id -&gt; NetStream.stream
  val <a href="#val-closeclient">closeClient</a> : client * {<a href="#fld-closeclient.isapp">isApp</a> : bool, <a href="#fld-closeclient.errorcode">errorCode</a> : IntInf.int, <a href="#fld-closeclient.reason">reason</a> : string} -&gt; unit
  val <a href="#val-loopconn">loopConn</a> : loop_conn -&gt; QuicConn.conn
  val <a href="#val-looppeer">loopPeer</a> : loop_conn -&gt; SockAddr.t
  val <a href="#val-loopflush">loopFlush</a> : loop_conn -&gt; unit
  val <a href="#val-loopclose">loopClose</a> : loop_conn * {<a href="#fld-loopclose.isapp">isApp</a> : bool, <a href="#fld-loopclose.errorcode">errorCode</a> : IntInf.int, <a href="#fld-loopclose.reason">reason</a> : string} -&gt; unit
  val <a href="#val-loopconnect">loopConnect</a> : NetLoop.loop * {
    <a href="#fld-loopconnect.remote">remote</a> : SockAddr.t,
    <a href="#fld-loopconnect.host">host</a> : string option,
    <a href="#fld-loopconnect.tls">tls</a> : TlsConfig.client_config,
    <a href="#fld-loopconnect.version">version</a> : Word32.word,
    <a href="#fld-loopconnect.transportparams">transportParams</a> : QuicTypes.transport_params,
    <a href="#fld-loopconnect.onevent">onEvent</a> : loop_conn * QuicConn.event -&gt; unit
  } -&gt; loop_conn
  val <a href="#val-listen">listen</a> : NetLoop.loop * {
    <a href="#fld-listen.addr">addr</a> : SockAddr.t,
    <a href="#fld-listen.tls">tls</a> : TlsConfig.server_config,
    <a href="#fld-listen.versions">versions</a> : Word32.word list,
    <a href="#fld-listen.transportparams">transportParams</a> : QuicTypes.transport_params,
    <a href="#fld-listen.requireretry">requireRetry</a> : bool,
    <a href="#fld-listen.onconn">onConn</a> : loop_conn -&gt; (loop_conn * QuicConn.event -&gt; unit)
  } -&gt; server
  val <a href="#val-serveraddr">serverAddr</a> : server -&gt; SockAddr.t
  val <a href="#val-closeserver">closeServer</a> : server -&gt; unit
end
</pre>

### <a name="type-client"></a>`client`

```sml
type client
```

Direct-style blocking QUIC client over a connected [`Udp.socket`](../../net/sig/UDP.md#type-socket).

### <a name="type-loop_conn"></a>`loop_conn`

```sml
type loop_conn
```

Event-loop-driven QUIC client or accepted server connection on a [`NetLoop.loop`](../../net/sig/NET_LOOP.md#type-loop).

### <a name="type-server"></a>`server`

```sml
type server
```

Multi-connection UDP QUIC server running on a [`NetLoop.loop`](../../net/sig/NET_LOOP.md#type-loop).

## Direct-Style Client

### <a name="val-connect"></a>`connect`

```sml
val connect : {
  remote : SockAddr.t,
  host : string option,
  tls : TlsConfig.client_config,
  version : Word32.word,
  transportParams : QuicTypes.transport_params,
  deadline : NetDeadline.t
} -> client
```

`connect spec` binds a UDP socket to `remote`, completes the QUIC-TLS 1.3 handshake by `deadline`, and returns the established [`client`](#type-client).

**Raises** [`QuicTypes.QuicError`](../sig/QUIC_TYPES.md#exn-quicerror) or [`NetError.Error`](../../net/sig/NET_ERROR.md#exn-error) on handshake failure or timeout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connect.remote"></a>`remote` | `SockAddr.t` |  |
| <a name="fld-connect.host"></a>`host` | `string option` |  |
| <a name="fld-connect.tls"></a>`tls` | `TlsConfig.client_config` |  |
| <a name="fld-connect.version"></a>`version` | `Word32.word` |  |
| <a name="fld-connect.transportparams"></a>`transportParams` | `QuicTypes.transport_params` |  |
| <a name="fld-connect.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-connecthost"></a>`connectHost`

```sml
val connectHost : {
  host : string,
  port : int,
  resolver : NetResolver.resolver,
  tls : TlsConfig.client_config,
  version : Word32.word,
  transportParams : QuicTypes.transport_params,
  deadline : NetDeadline.t
} -> client
```

`connectHost spec` resolves `host` via `resolver` and connects over QUIC to `port` by `deadline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connecthost.host"></a>`host` | `string` |  |
| <a name="fld-connecthost.port"></a>`port` | `int` |  |
| <a name="fld-connecthost.resolver"></a>`resolver` | `NetResolver.resolver` |  |
| <a name="fld-connecthost.tls"></a>`tls` | `TlsConfig.client_config` |  |
| <a name="fld-connecthost.version"></a>`version` | `Word32.word` |  |
| <a name="fld-connecthost.transportparams"></a>`transportParams` | `QuicTypes.transport_params` |  |
| <a name="fld-connecthost.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-clientconn"></a>`clientConn`

```sml
val clientConn : client -> QuicConn.conn
```

`clientConn cli` exposes the underlying [`QuicConn.conn`](../sig/QUIC_CONN.md#type-conn) for stream and datagram operations.

### <a name="val-clientlocaladdr"></a>`clientLocalAddr`

```sml
val clientLocalAddr : client -> SockAddr.t
```

`clientLocalAddr cli` returns the local UDP socket address bound by `cli`.

### <a name="val-flush"></a>`flush`

```sml
val flush : client -> unit
```

`flush cli` transmits all queued outbound QUIC datagrams from `cli`.

### <a name="val-step"></a>`step`

```sml
val step : client * NetDeadline.t -> QuicConn.event list
```

`step (cli, deadline)` flushes outbound packets, handles the next incoming datagram or RFC 9002 timer up to `deadline`, and returns connection events.

### <a name="val-readstreamall"></a>`readStreamAll`

```sml
val readStreamAll : client * QuicTypes.stream_id * {maxBytes : int, deadline : NetDeadline.t} -> Word8Vector.vector
```

`readStreamAll (cli, sid, {maxBytes, deadline})` drives `cli` until stream `sid` finishes (`FIN`) or exceeds `maxBytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readstreamall.maxbytes"></a>`maxBytes` | `int` |  |
| <a name="fld-readstreamall.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-tostream"></a>`toStream`

```sml
val toStream : client * QuicTypes.stream_id -> NetStream.stream
```

`toStream (cli, sid)` projects stream `sid` on `cli` as a [`NetStream.stream`](../../net/sig/NET_STREAM.md#type-stream).

### <a name="val-closeclient"></a>`closeClient`

```sml
val closeClient : client * {isApp : bool, errorCode : IntInf.int, reason : string} -> unit
```

`closeClient (cli, spec)` queues and transmits `CONNECTION_CLOSE` and closes the UDP socket.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closeclient.isapp"></a>`isApp` | `bool` |  |
| <a name="fld-closeclient.errorcode"></a>`errorCode` | `IntInf.int` |  |
| <a name="fld-closeclient.reason"></a>`reason` | `string` |  |

## Event-Loop Client and Multi-Connection Server

### <a name="val-loopconn"></a>`loopConn`

```sml
val loopConn : loop_conn -> QuicConn.conn
```

`loopConn lc` exposes the underlying sans-I/O [`QuicConn.conn`](../sig/QUIC_CONN.md#type-conn) of `lc`.

### <a name="val-looppeer"></a>`loopPeer`

```sml
val loopPeer : loop_conn -> SockAddr.t
```

`loopPeer lc` returns the current peer UDP address of `lc` (updated on active connection migration).

### <a name="val-loopflush"></a>`loopFlush`

```sml
val loopFlush : loop_conn -> unit
```

`loopFlush lc` schedules immediate transmission of pending outbound datagrams and re-arms the RFC 9002 timer for `lc`.

### <a name="val-loopclose"></a>`loopClose`

```sml
val loopClose : loop_conn * {isApp : bool, errorCode : IntInf.int, reason : string} -> unit
```

`loopClose (lc, spec)` sends `CONNECTION_CLOSE` on `lc` and cancels its loop timer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loopclose.isapp"></a>`isApp` | `bool` |  |
| <a name="fld-loopclose.errorcode"></a>`errorCode` | `IntInf.int` |  |
| <a name="fld-loopclose.reason"></a>`reason` | `string` |  |

### <a name="val-loopconnect"></a>`loopConnect`

```sml
val loopConnect : NetLoop.loop * {
  remote : SockAddr.t,
  host : string option,
  tls : TlsConfig.client_config,
  version : Word32.word,
  transportParams : QuicTypes.transport_params,
  onEvent : loop_conn * QuicConn.event -> unit
} -> loop_conn
```

`loopConnect (lp, spec)` initiates a non-blocking QUIC client connection on `lp`, invoking `onEvent` as handshake, stream, and datagram events arrive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loopconnect.remote"></a>`remote` | `SockAddr.t` |  |
| <a name="fld-loopconnect.host"></a>`host` | `string option` |  |
| <a name="fld-loopconnect.tls"></a>`tls` | `TlsConfig.client_config` |  |
| <a name="fld-loopconnect.version"></a>`version` | `Word32.word` |  |
| <a name="fld-loopconnect.transportparams"></a>`transportParams` | `QuicTypes.transport_params` |  |
| <a name="fld-loopconnect.onevent"></a>`onEvent` | `loop_conn * QuicConn.event -> unit` |  |

### <a name="val-listen"></a>`listen`

```sml
val listen : NetLoop.loop * {
  addr : SockAddr.t,
  tls : TlsConfig.server_config,
  versions : Word32.word list,
  transportParams : QuicTypes.transport_params,
  requireRetry : bool,
  onConn : loop_conn -> (loop_conn * QuicConn.event -> unit)
} -> server
```

`listen (lp, spec)` binds a UDP QUIC server on `addr`, demultiplexing connections by DCID with optional stateless Retry validation and active connection migration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listen.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listen.tls"></a>`tls` | `TlsConfig.server_config` |  |
| <a name="fld-listen.versions"></a>`versions` | `Word32.word list` |  |
| <a name="fld-listen.transportparams"></a>`transportParams` | `QuicTypes.transport_params` |  |
| <a name="fld-listen.requireretry"></a>`requireRetry` | `bool` |  |
| <a name="fld-listen.onconn"></a>`onConn` | `loop_conn -> (loop_conn * QuicConn.event -> unit)` |  |

### <a name="val-serveraddr"></a>`serverAddr`

```sml
val serverAddr : server -> SockAddr.t
```

`serverAddr srv` returns the local UDP address bound by `srv`.

### <a name="val-closeserver"></a>`closeServer`

```sml
val closeServer : server -> unit
```

`closeServer srv` stops receiving datagrams, cancels active timers, and closes the server's UDP socket.

## See also

[`QUIC_CONN`](../sig/QUIC_CONN.md), `UDP`, `NET_LOOP`

---

<sub>Generated by runedoc from lib/quic/quic\_sig.sml; do not edit.</sub>
