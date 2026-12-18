# signature TLS_LOOP

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_LOOP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_loop\_sig.sml](../../../../lib/tls/tls_loop_sig.sml) |

## Synopsis

```sml
signature TLS_LOOP
structure TlsLoop :> TLS_LOOP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsLoop`](../str/TlsLoop.md) | TlsLoop: Non-blocking concurrent TLS 1.3 and TLS 1.2 driver over NetLoop and TlsEngine, 100% deterministic under SimNet (docs/plans/lib/tls.md, M9). | [lib/tls/tls\_loop.sml](../../../../lib/tls/tls_loop.sml) |

Non-blocking concurrent TLS 1.3 and TLS 1.2 client and server driver built
over [`NetLoop`](../../net/str/NetLoop.md) and [`TlsEngine`](../str/TlsEngine.md) (docs/plans/lib/net.md, D12;
docs/plans/lib/tls.md, M9).

Enables high-concurrency single-threaded HTTPS/1.1 and HTTP/2 servers and
multi-peer clients today, and runs deterministically inside `lib/net/sim`
(`SimNet`).

## Interface

<pre>
signature TLS_LOOP =
sig
  type <a href="#type-conn">conn</a>
  datatype 'a <a href="#type-outcome">outcome</a> =
      <a href="#con-done">Done</a> of 'a
    | <a href="#con-netfailed">NetFailed</a> of NetError.error
    | <a href="#con-tlsfailed">TlsFailed</a> of TlsError.error
  val <a href="#val-upgradeclient">upgradeClient</a> : NetLoop.loop * TlsConfig.client_config * {
    <a href="#fld-upgradeclient.host">host</a> : string option,
    <a href="#fld-upgradeclient.conn">conn</a> : NetConn.conn,
    <a href="#fld-upgradeclient.deadline">deadline</a> : NetDeadline.t
  } * (conn outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-upgradeserver">upgradeServer</a> : NetLoop.loop * TlsConfig.server_config * {
    <a href="#fld-upgradeserver.conn">conn</a> : NetConn.conn,
    <a href="#fld-upgradeserver.deadline">deadline</a> : NetDeadline.t
  } * (conn outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-accept">accept</a> : NetLoop.loop * TlsConfig.server_config * NetConn.listener * {
    <a href="#fld-accept.handshakedeadline">handshakeDeadline</a> : NetDeadline.t
  } * (conn outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-accepteach">acceptEach</a> : NetLoop.loop * TlsConfig.server_config * NetConn.listener * {
    <a href="#fld-accepteach.handshaketimeout">handshakeTimeout</a> : Time.time
  } * (conn outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-connect">connect</a> : NetLoop.loop * TlsConfig.client_config * {
    <a href="#fld-connect.host">host</a> : string option,
    <a href="#fld-connect.remote">remote</a> : SockAddr.t,
    <a href="#fld-connect.deadline">deadline</a> : NetDeadline.t,
    <a href="#fld-connect.settings">settings</a> : SockOpt.setting list
  } * (conn outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-connecthost">connectHost</a> : NetLoop.loop * TlsConfig.client_config * {
    <a href="#fld-connecthost.host">host</a> : string,
    <a href="#fld-connecthost.port">port</a> : int,
    <a href="#fld-connecthost.resolver">resolver</a> : NetResolver.resolver,
    <a href="#fld-connecthost.deadline">deadline</a> : NetDeadline.t
  } * (conn outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-read">read</a> : NetLoop.loop * conn * Word8ArraySlice.slice * (int outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-write">write</a> : NetLoop.loop * conn * Word8VectorSlice.slice list * (unit outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-shutdownwrite">shutdownWrite</a> : NetLoop.loop * conn * (unit outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-close">close</a> : conn -&gt; unit
  val <a href="#val-abort">abort</a> : conn -&gt; unit
  val <a href="#val-isclosed">isClosed</a> : conn -&gt; bool
  val <a href="#val-peersentclosenotify">peerSentCloseNotify</a> : conn -&gt; bool
  val <a href="#val-setreaddeadline">setReadDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-setwritedeadline">setWriteDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-setdeadline">setDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-localaddr">localAddr</a> : conn -&gt; SockAddr.t
  val <a href="#val-peeraddr">peerAddr</a> : conn -&gt; SockAddr.t
  val <a href="#val-connectioninfo">connectionInfo</a> : conn -&gt; TlsTypes.connection_info
  val <a href="#val-keyupdate">keyUpdate</a> : NetLoop.loop * conn * {<a href="#fld-keyupdate.requestpeerupdate">requestPeerUpdate</a> : bool} * (unit outcome -&gt; unit) -&gt; NetLoop.ticket
  val <a href="#val-exportkeyingmaterial">exportKeyingMaterial</a> : conn * {<a href="#fld-exportkeyingmaterial.label">label</a> : string, <a href="#fld-exportkeyingmaterial.context">context</a> : Word8Vector.vector option, <a href="#fld-exportkeyingmaterial.length">length</a> : int} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-conn"></a>`conn`

```sml
type conn
```

A non-blocking TLS connection driven by a [`NetLoop.loop`](../../net/sig/NET_LOOP.md#type-loop).

### <a name="type-outcome"></a>`outcome`

```sml
datatype 'a outcome =
    Done of 'a
  | NetFailed of NetError.error
  | TlsFailed of TlsError.error
```

Completion result preserving both transport ([`NetError.error`](../../net/sig/NET_ERROR.md#type-error)) and TLS/PKI ([`TlsError.error`](../sig/TLS_ERROR.md#type-error)) diagnostics.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-done"></a>`Done` | `'a` |  |
| <a name="con-netfailed"></a>`NetFailed` | `NetError.error` |  |
| <a name="con-tlsfailed"></a>`TlsFailed` | `TlsError.error` |  |

### <a name="val-upgradeclient"></a>`upgradeClient`

```sml
val upgradeClient : NetLoop.loop * TlsConfig.client_config * {
  host : string option,
  conn : NetConn.conn,
  deadline : NetDeadline.t
} * (conn outcome -> unit) -> NetLoop.ticket
```

`upgradeClient (loop, cfg, {host, conn, deadline}, k)` runs a non-blocking client TLS handshake over an existing [`NetConn.conn`](../../net/sig/NET_CONN.md#type-conn).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upgradeclient.host"></a>`host` | `string option` |  |
| <a name="fld-upgradeclient.conn"></a>`conn` | `NetConn.conn` |  |
| <a name="fld-upgradeclient.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-upgradeserver"></a>`upgradeServer`

```sml
val upgradeServer : NetLoop.loop * TlsConfig.server_config * {
  conn : NetConn.conn,
  deadline : NetDeadline.t
} * (conn outcome -> unit) -> NetLoop.ticket
```

`upgradeServer (loop, cfg, {conn, deadline}, k)` runs a non-blocking server TLS handshake over an accepted [`NetConn.conn`](../../net/sig/NET_CONN.md#type-conn).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upgradeserver.conn"></a>`conn` | `NetConn.conn` |  |
| <a name="fld-upgradeserver.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-accept"></a>`accept`

```sml
val accept : NetLoop.loop * TlsConfig.server_config * NetConn.listener * {
  handshakeDeadline : NetDeadline.t
} * (conn outcome -> unit) -> NetLoop.ticket
```

`accept (loop, cfg, listener, {handshakeDeadline}, k)` accepts one TCP connection on `listener` and completes its TLS handshake asynchronously.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-accept.handshakedeadline"></a>`handshakeDeadline` | `NetDeadline.t` |  |

### <a name="val-accepteach"></a>`acceptEach`

```sml
val acceptEach : NetLoop.loop * TlsConfig.server_config * NetConn.listener * {
  handshakeTimeout : Time.time
} * (conn outcome -> unit) -> NetLoop.ticket
```

`acceptEach (loop, cfg, listener, {handshakeTimeout}, k)` accepts incoming TCP connections and runs concurrent TLS handshakes until cancelled.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-accepteach.handshaketimeout"></a>`handshakeTimeout` | `Time.time` |  |

### <a name="val-connect"></a>`connect`

```sml
val connect : NetLoop.loop * TlsConfig.client_config * {
  host : string option,
  remote : SockAddr.t,
  deadline : NetDeadline.t,
  settings : SockOpt.setting list
} * (conn outcome -> unit) -> NetLoop.ticket
```

`connect (loop, cfg, {host, remote, deadline, settings}, k)` connects TCP to `remote` and completes the TLS handshake asynchronously.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connect.host"></a>`host` | `string option` |  |
| <a name="fld-connect.remote"></a>`remote` | `SockAddr.t` |  |
| <a name="fld-connect.deadline"></a>`deadline` | `NetDeadline.t` |  |
| <a name="fld-connect.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-connecthost"></a>`connectHost`

```sml
val connectHost : NetLoop.loop * TlsConfig.client_config * {
  host : string,
  port : int,
  resolver : NetResolver.resolver,
  deadline : NetDeadline.t
} * (conn outcome -> unit) -> NetLoop.ticket
```

`connectHost (loop, cfg, {host, port, resolver, deadline}, k)` resolves `host`, races addresses, and completes the TLS handshake verifying `host`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connecthost.host"></a>`host` | `string` |  |
| <a name="fld-connecthost.port"></a>`port` | `int` |  |
| <a name="fld-connecthost.resolver"></a>`resolver` | `NetResolver.resolver` |  |
| <a name="fld-connecthost.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-read"></a>`read`

```sml
val read : NetLoop.loop * conn * Word8ArraySlice.slice * (int outcome -> unit) -> NetLoop.ticket
```

`read (loop, c, slice, k)` reads decrypted application bytes into `slice`, calling `k` with `Done n` (`0` at clean EOF), [`NetFailed`](#con-netfailed), or [`TlsFailed`](#con-tlsfailed).

### <a name="val-write"></a>`write`

```sml
val write : NetLoop.loop * conn * Word8VectorSlice.slice list * (unit outcome -> unit) -> NetLoop.ticket
```

`write (loop, c, slices, k)` encrypts and writes all slices in order, calling `k` when flushed to the transport.

### <a name="val-shutdownwrite"></a>`shutdownWrite`

```sml
val shutdownWrite : NetLoop.loop * conn * (unit outcome -> unit) -> NetLoop.ticket
```

`shutdownWrite (loop, c, k)` flushes a TLS `close_notify` alert and half-closes writing on the underlying socket.

### <a name="val-close"></a>`close`

```sml
val close : conn -> unit
```

`close c` immediately fails pending operations with `Closed` and closes the underlying TCP connection (idempotent).

### <a name="val-abort"></a>`abort`

```sml
val abort : conn -> unit
```

`abort c` resets the underlying TCP connection without waiting for `close_notify`.

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : conn -> bool
```

`isClosed c` is `true` once `c` has been closed.

### <a name="val-peersentclosenotify"></a>`peerSentCloseNotify`

```sml
val peerSentCloseNotify : conn -> bool
```

`peerSentCloseNotify c` is `true` iff the peer delivered a TLS `close_notify` alert.

### <a name="val-setreaddeadline"></a>`setReadDeadline`

```sml
val setReadDeadline : conn * NetDeadline.t -> unit
```

`setReadDeadline (c, d)` sets the read deadline on `c`'s underlying socket.

### <a name="val-setwritedeadline"></a>`setWriteDeadline`

```sml
val setWriteDeadline : conn * NetDeadline.t -> unit
```

`setWriteDeadline (c, d)` sets the write deadline on `c`'s underlying socket.

### <a name="val-setdeadline"></a>`setDeadline`

```sml
val setDeadline : conn * NetDeadline.t -> unit
```

`setDeadline (c, d)` sets both read and write deadlines on `c`.

### <a name="val-localaddr"></a>`localAddr`

```sml
val localAddr : conn -> SockAddr.t
```

`localAddr c` returns the local socket address of `c`.

### <a name="val-peeraddr"></a>`peerAddr`

```sml
val peerAddr : conn -> SockAddr.t
```

`peerAddr c` returns the peer socket address of `c`.

### <a name="val-connectioninfo"></a>`connectionInfo`

```sml
val connectionInfo : conn -> TlsTypes.connection_info
```

`connectionInfo c` returns the negotiated TLS parameters and peer certificates.

### <a name="val-keyupdate"></a>`keyUpdate`

```sml
val keyUpdate : NetLoop.loop * conn * {requestPeerUpdate : bool} * (unit outcome -> unit) -> NetLoop.ticket
```

`keyUpdate (loop, c, {requestPeerUpdate}, k)` initiates a TLS 1.3 `KeyUpdate` and flushes it asynchronously.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keyupdate.requestpeerupdate"></a>`requestPeerUpdate` | `bool` |  |

### <a name="val-exportkeyingmaterial"></a>`exportKeyingMaterial`

```sml
val exportKeyingMaterial : conn * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
```

`exportKeyingMaterial (c, {label, context, length})` derives RFC 8446 / RFC 5705 exporter keying material.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportkeyingmaterial.label"></a>`label` | `string` |  |
| <a name="fld-exportkeyingmaterial.context"></a>`context` | `Word8Vector.vector option` |  |
| <a name="fld-exportkeyingmaterial.length"></a>`length` | `int` |  |

## See also

[`TLS`](../sig/TLS.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), `NET_LOOP`, `SIM_NET`

---

<sub>Generated by runedoc from lib/tls/tls\_loop\_sig.sml; do not edit.</sub>
