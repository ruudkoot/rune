# signature TLS

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_sig.sml](../../../../lib/tls/tls_sig.sml) |

## Synopsis

```sml
signature TLS
structure Tls :> TLS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tls`](../str/Tls.md) | Tls: Direct-style TLS 1.3 and TLS 1.2 connections and listeners over NetStream, NetConn, and Tcp (docs/plans/lib/tls.md, M8). | [lib/tls/tls.sml](../../../../lib/tls/tls.sml) |

Direct-style TLS 1.3 and TLS 1.2 client and server connections and listeners
integrating seamlessly with `lib/net` ([`NetStream`](../../net/str/NetStream.md), [`NetConn`](../../net/str/NetConn.md), [`Tcp`](../../net/str/Tcp.md),
[`NetDeadline`](../../net/str/NetDeadline.md), [`NetResolver`](../../net/str/NetResolver.md), [`SockOpt`](../../net/str/SockOpt.md)).

[`clientStream`](#val-clientstream)/[`serverStream`](#val-serverstream) layer TLS over any [`NetStream.stream`](../../net/sig/NET_STREAM.md#type-stream) (TCP,
Unix sockets, HTTP `CONNECT` tunnels, STARTTLS, [`NetStream.scripted`](../../net/sig/NET_STREAM.md#val-scripted),
`SimNet`), and [`toStream`](#val-tostream) projects any TLS connection back to a
[`NetStream.stream`](../../net/sig/NET_STREAM.md#type-stream) so higher-level protocols (`lib/http`) are written once
over [`NetStream.stream`](../../net/sig/NET_STREAM.md#type-stream) (docs/plans/lib/net.md, D11).

## Contents

[Stream &amp; Connection Wrapping](#stream--connection-wrapping) &middot;
[Direct TCP Client &amp; Server Convenience](#direct-tcp-client--server-convenience) &middot;
[Handshake, I/O, Shutdown &amp; Inspection](#handshake-io-shutdown--inspection)

## Interface

<pre>
signature TLS =
sig
  type <a href="#type-conn">conn</a>
  type <a href="#type-listener">listener</a>
  val <a href="#val-clientstream">clientStream</a> : TlsConfig.client_config * {<a href="#fld-clientstream.host">host</a> : string option, <a href="#fld-clientstream.stream">stream</a> : NetStream.stream} -&gt; conn
  val <a href="#val-serverstream">serverStream</a> : TlsConfig.server_config * NetStream.stream -&gt; conn
  val <a href="#val-clientconn">clientConn</a> : TlsConfig.client_config * {<a href="#fld-clientconn.host">host</a> : string option, <a href="#fld-clientconn.conn">conn</a> : NetConn.conn} -&gt; conn
  val <a href="#val-serverconn">serverConn</a> : TlsConfig.server_config * NetConn.conn -&gt; conn
  val <a href="#val-tostream">toStream</a> : conn -&gt; NetStream.stream
  val <a href="#val-connect">connect</a> : TlsConfig.client_config * {
    <a href="#fld-connect.host">host</a> : string option,
    <a href="#fld-connect.remote">remote</a> : SockAddr.t,
    <a href="#fld-connect.deadline">deadline</a> : NetDeadline.t
  } -&gt; conn
  val <a href="#val-connecthost">connectHost</a> : TlsConfig.client_config * {<a href="#fld-connecthost.host">host</a> : string, <a href="#fld-connecthost.port">port</a> : int} -&gt; conn
  val <a href="#val-connecthost-prime">connectHost'</a> : TlsConfig.client_config * {
    <a href="#fld-connecthost-prime.host">host</a> : string,
    <a href="#fld-connecthost-prime.port">port</a> : int,
    <a href="#fld-connecthost-prime.resolver">resolver</a> : NetResolver.resolver,
    <a href="#fld-connecthost-prime.family">family</a> : NetResolver.family,
    <a href="#fld-connecthost-prime.deadline">deadline</a> : NetDeadline.t,
    <a href="#fld-connecthost-prime.attemptdelay">attemptDelay</a> : Time.time,
    <a href="#fld-connecthost-prime.settings">settings</a> : SockOpt.setting list
  } -&gt; conn
  val <a href="#val-listen">listen</a> : TlsConfig.server_config * SockAddr.t -&gt; listener
  val <a href="#val-listen-prime">listen'</a> : TlsConfig.server_config * {
    <a href="#fld-listen-prime.addr">addr</a> : SockAddr.t,
    <a href="#fld-listen-prime.backlog">backlog</a> : int,
    <a href="#fld-listen-prime.settings">settings</a> : SockOpt.setting list
  } -&gt; listener
  val <a href="#val-listenany">listenAny</a> : TlsConfig.server_config * int -&gt; listener
  val <a href="#val-wraplistener">wrapListener</a> : TlsConfig.server_config * NetConn.listener -&gt; listener
  val <a href="#val-accept">accept</a> : listener -&gt; conn
  val <a href="#val-accept-prime">accept'</a> : listener * NetDeadline.t -&gt; conn
  val <a href="#val-listeneraddresses">listenerAddresses</a> : listener -&gt; SockAddr.t list
  val <a href="#val-closelistener">closeListener</a> : listener -&gt; unit
  val <a href="#val-handshake">handshake</a> : conn -&gt; unit
  val <a href="#val-handshake-prime">handshake'</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-read">read</a> : conn * Word8ArraySlice.slice -&gt; int
  val <a href="#val-readvec">readVec</a> : conn * int -&gt; Word8Vector.vector
  val <a href="#val-readexactly">readExactly</a> : conn * Word8ArraySlice.slice -&gt; unit
  val <a href="#val-write">write</a> : conn * Word8VectorSlice.slice list -&gt; int
  val <a href="#val-writeall">writeAll</a> : conn * Word8VectorSlice.slice list -&gt; unit
  val <a href="#val-writestring">writeString</a> : conn * string -&gt; unit
  val <a href="#val-writeearlydata">writeEarlyData</a> : conn * Word8VectorSlice.slice -&gt; int
  val <a href="#val-readearlydata">readEarlyData</a> : conn * int -&gt; Word8Vector.vector
  val <a href="#val-shutdownwrite">shutdownWrite</a> : conn -&gt; unit
  val <a href="#val-close">close</a> : conn -&gt; unit
  val <a href="#val-isclosed">isClosed</a> : conn -&gt; bool
  val <a href="#val-peersentclosenotify">peerSentCloseNotify</a> : conn -&gt; bool
  val <a href="#val-setreaddeadline">setReadDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-setwritedeadline">setWriteDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-setdeadline">setDeadline</a> : conn * NetDeadline.t -&gt; unit
  val <a href="#val-getreaddeadline">getReadDeadline</a> : conn -&gt; NetDeadline.t
  val <a href="#val-getwritedeadline">getWriteDeadline</a> : conn -&gt; NetDeadline.t
  val <a href="#val-localaddr">localAddr</a> : conn -&gt; SockAddr.t option
  val <a href="#val-peeraddr">peerAddr</a> : conn -&gt; SockAddr.t option
  val <a href="#val-connectioninfo">connectionInfo</a> : conn -&gt; TlsTypes.connection_info
  val <a href="#val-keyupdate">keyUpdate</a> : conn * {<a href="#fld-keyupdate.requestpeerupdate">requestPeerUpdate</a> : bool} -&gt; unit
  val <a href="#val-requestposthandshakeauth">requestPostHandshakeAuth</a> : conn -&gt; unit
  val <a href="#val-exportkeyingmaterial">exportKeyingMaterial</a> : conn * {<a href="#fld-exportkeyingmaterial.label">label</a> : string, <a href="#fld-exportkeyingmaterial.context">context</a> : Word8Vector.vector option, <a href="#fld-exportkeyingmaterial.length">length</a> : int} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-conn"></a>`conn`

```sml
type conn
```

A direct-style TLS client or server connection.

### <a name="type-listener"></a>`listener`

```sml
type listener
```

A TLS server listener accepting and upgrading incoming TCP connections.

## Stream &amp; Connection Wrapping

### <a name="val-clientstream"></a>`clientStream`

```sml
val clientStream : TlsConfig.client_config * {host : string option, stream : NetStream.stream} -> conn
```

`clientStream (cfg, {host, stream})` wraps `stream` as a TLS client connection (handshake runs on [`handshake`](#val-handshake) or first I/O).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clientstream.host"></a>`host` | `string option` |  |
| <a name="fld-clientstream.stream"></a>`stream` | `NetStream.stream` |  |

### <a name="val-serverstream"></a>`serverStream`

```sml
val serverStream : TlsConfig.server_config * NetStream.stream -> conn
```

`serverStream (cfg, stream)` wraps `stream` as a TLS server connection.

### <a name="val-clientconn"></a>`clientConn`

```sml
val clientConn : TlsConfig.client_config * {host : string option, conn : NetConn.conn} -> conn
```

`clientConn (cfg, {host, conn})` wraps an existing [`NetConn.conn`](../../net/sig/NET_CONN.md#type-conn) as a TLS client connection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clientconn.host"></a>`host` | `string option` |  |
| <a name="fld-clientconn.conn"></a>`conn` | `NetConn.conn` |  |

### <a name="val-serverconn"></a>`serverConn`

```sml
val serverConn : TlsConfig.server_config * NetConn.conn -> conn
```

`serverConn (cfg, conn)` wraps an existing [`NetConn.conn`](../../net/sig/NET_CONN.md#type-conn) as a TLS server connection.

### <a name="val-tostream"></a>`toStream`

```sml
val toStream : conn -> NetStream.stream
```

`toStream c` projects `c` as a [`NetStream.stream`](../../net/sig/NET_STREAM.md#type-stream) for [`NetStream.Reader`](../../net/str/NetStream.Reader.md)/`Writer`, [`BinIO`](../../basis/str/BinIO.md)/[`TextIO`](../../basis/str/TextIO.md), and `lib/http`.

## Direct TCP Client &amp; Server Convenience

### <a name="val-connect"></a>`connect`

```sml
val connect : TlsConfig.client_config * {
  host : string option,
  remote : SockAddr.t,
  deadline : NetDeadline.t
} -> conn
```

`connect (cfg, {host, remote, deadline})` connects TCP to `remote` (with `TCP_NODELAY`) and completes the TLS handshake by `deadline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connect.host"></a>`host` | `string option` |  |
| <a name="fld-connect.remote"></a>`remote` | `SockAddr.t` |  |
| <a name="fld-connect.deadline"></a>`deadline` | `NetDeadline.t` |  |

### <a name="val-connecthost"></a>`connectHost`

```sml
val connectHost : TlsConfig.client_config * {host : string, port : int} -> conn
```

`connectHost (cfg, {host, port})` dials `host:port` via RFC 8305 Happy Eyeballs v2 and completes the TLS handshake verifying `host`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connecthost.host"></a>`host` | `string` |  |
| <a name="fld-connecthost.port"></a>`port` | `int` |  |

### <a name="val-connecthost-prime"></a>`connectHost'`

```sml
val connectHost' : TlsConfig.client_config * {
  host : string,
  port : int,
  resolver : NetResolver.resolver,
  family : NetResolver.family,
  deadline : NetDeadline.t,
  attemptDelay : Time.time,
  settings : SockOpt.setting list
} -> conn
```

`connectHost' (cfg, spec)` is [`connectHost`](#val-connecthost) with explicit resolver, address family, deadline, attempt delay, and socket options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-connecthost-prime.host"></a>`host` | `string` |  |
| <a name="fld-connecthost-prime.port"></a>`port` | `int` |  |
| <a name="fld-connecthost-prime.resolver"></a>`resolver` | `NetResolver.resolver` |  |
| <a name="fld-connecthost-prime.family"></a>`family` | `NetResolver.family` |  |
| <a name="fld-connecthost-prime.deadline"></a>`deadline` | `NetDeadline.t` |  |
| <a name="fld-connecthost-prime.attemptdelay"></a>`attemptDelay` | `Time.time` |  |
| <a name="fld-connecthost-prime.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-listen"></a>`listen`

```sml
val listen : TlsConfig.server_config * SockAddr.t -> listener
```

`listen (cfg, addr)` creates a TLS TCP listener on `addr`.

### <a name="val-listen-prime"></a>`listen'`

```sml
val listen' : TlsConfig.server_config * {
  addr : SockAddr.t,
  backlog : int,
  settings : SockOpt.setting list
} -> listener
```

`listen' (cfg, {addr, backlog, settings})` creates a TLS TCP listener with explicit backlog and socket options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-listen-prime.addr"></a>`addr` | `SockAddr.t` |  |
| <a name="fld-listen-prime.backlog"></a>`backlog` | `int` |  |
| <a name="fld-listen-prime.settings"></a>`settings` | `SockOpt.setting list` |  |

### <a name="val-listenany"></a>`listenAny`

```sml
val listenAny : TlsConfig.server_config * int -> listener
```

`listenAny (cfg, port)` listens on all addresses of the machine on `port`.

### <a name="val-wraplistener"></a>`wrapListener`

```sml
val wrapListener : TlsConfig.server_config * NetConn.listener -> listener
```

`wrapListener (cfg, tcpListener)` wraps an existing [`NetConn.listener`](../../net/sig/NET_CONN.md#type-listener) with TLS server configuration `cfg`.

### <a name="val-accept"></a>`accept`

```sml
val accept : listener -> conn
```

`accept l` accepts the next TCP connection on `l` and completes the TLS handshake.

### <a name="val-accept-prime"></a>`accept'`

```sml
val accept' : listener * NetDeadline.t -> conn
```

`accept' (l, deadline)` accepts and completes the TLS handshake no later than `deadline`.

### <a name="val-listeneraddresses"></a>`listenerAddresses`

```sml
val listenerAddresses : listener -> SockAddr.t list
```

`listenerAddresses l` returns the socket addresses `l` listens on.

### <a name="val-closelistener"></a>`closeListener`

```sml
val closeListener : listener -> unit
```

`closeListener l` closes `l` (idempotent).

## Handshake, I/O, Shutdown &amp; Inspection

### <a name="val-handshake"></a>`handshake`

```sml
val handshake : conn -> unit
```

`handshake c` completes the TLS handshake if not yet established, using `c`'s current deadlines.

### <a name="val-handshake-prime"></a>`handshake'`

```sml
val handshake' : conn * NetDeadline.t -> unit
```

`handshake' (c, deadline)` completes the TLS handshake by `deadline`, restoring `c`'s prior deadlines afterward.

### <a name="val-read"></a>`read`

```sml
val read : conn * Word8ArraySlice.slice -> int
```

`read (c, slice)` reads at least one decrypted byte into `slice`, or `0` at clean end-of-stream.

### <a name="val-readvec"></a>`readVec`

```sml
val readVec : conn * int -> Word8Vector.vector
```

`readVec (c, n)` reads up to `n` decrypted bytes (empty vector at end-of-stream).

### <a name="val-readexactly"></a>`readExactly`

```sml
val readExactly : conn * Word8ArraySlice.slice -> unit
```

`readExactly (c, slice)` fills all of `slice` with decrypted bytes, raising [`NetError.UnexpectedEnd`](../../net/sig/NET_ERROR.md#con-unexpectedend) on early EOF.

### <a name="val-write"></a>`write`

```sml
val write : conn * Word8VectorSlice.slice list -> int
```

`write (c, slices)` encrypts and sends all slices in order, returning total plaintext bytes written.

### <a name="val-writeall"></a>`writeAll`

```sml
val writeAll : conn * Word8VectorSlice.slice list -> unit
```

`writeAll (c, slices)` encrypts and sends all slices in order.

### <a name="val-writestring"></a>`writeString`

```sml
val writeString : conn * string -> unit
```

`writeString (c, text)` encrypts and sends all bytes of `text`.

### <a name="val-writeearlydata"></a>`writeEarlyData`

```sml
val writeEarlyData : conn * Word8VectorSlice.slice -> int
```

`writeEarlyData (c, slice)` sends opt-in TLS 1.3 0-RTT early data prior to completing the handshake.

### <a name="val-readearlydata"></a>`readEarlyData`

```sml
val readEarlyData : conn * int -> Word8Vector.vector
```

`readEarlyData (c, maxBytes)` reads server-side decrypted 0-RTT early data received during handshake.

### <a name="val-shutdownwrite"></a>`shutdownWrite`

```sml
val shutdownWrite : conn -> unit
```

`shutdownWrite c` sends a TLS `close_notify` alert and half-closes writing while keeping reads open.

### <a name="val-close"></a>`close`

```sml
val close : conn -> unit
```

`close c` sends `close_notify` (best-effort) and closes the underlying stream (idempotent).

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

`setReadDeadline (c, d)` sets the read deadline on `c` and its underlying stream.

### <a name="val-setwritedeadline"></a>`setWriteDeadline`

```sml
val setWriteDeadline : conn * NetDeadline.t -> unit
```

`setWriteDeadline (c, d)` sets the write deadline on `c` and its underlying stream.

### <a name="val-setdeadline"></a>`setDeadline`

```sml
val setDeadline : conn * NetDeadline.t -> unit
```

`setDeadline (c, d)` sets both read and write deadlines on `c`.

### <a name="val-getreaddeadline"></a>`getReadDeadline`

```sml
val getReadDeadline : conn -> NetDeadline.t
```

`getReadDeadline c` returns the current read deadline on `c`.

### <a name="val-getwritedeadline"></a>`getWriteDeadline`

```sml
val getWriteDeadline : conn -> NetDeadline.t
```

`getWriteDeadline c` returns the current write deadline on `c`.

### <a name="val-localaddr"></a>`localAddr`

```sml
val localAddr : conn -> SockAddr.t option
```

`localAddr c` returns the local socket address if backed by a [`NetConn.conn`](../../net/sig/NET_CONN.md#type-conn).

### <a name="val-peeraddr"></a>`peerAddr`

```sml
val peerAddr : conn -> SockAddr.t option
```

`peerAddr c` returns the peer socket address if backed by a [`NetConn.conn`](../../net/sig/NET_CONN.md#type-conn).

### <a name="val-connectioninfo"></a>`connectionInfo`

```sml
val connectionInfo : conn -> TlsTypes.connection_info
```

`connectionInfo c` returns negotiated TLS parameters and peer certificates (completing handshake first if needed).

### <a name="val-keyupdate"></a>`keyUpdate`

```sml
val keyUpdate : conn * {requestPeerUpdate : bool} -> unit
```

`keyUpdate (c, {requestPeerUpdate})` triggers an RFC 8446 section 4.6.3 TLS 1.3 `KeyUpdate` and flushes it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keyupdate.requestpeerupdate"></a>`requestPeerUpdate` | `bool` |  |

### <a name="val-requestposthandshakeauth"></a>`requestPostHandshakeAuth`

```sml
val requestPostHandshakeAuth : conn -> unit
```

`requestPostHandshakeAuth c` sends a server-side RFC 8446 section 4.6.2 post-handshake `CertificateRequest`.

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

[`TLS_CONFIG`](../sig/TLS_CONFIG.md), [`TLS_LOOP`](../sig/TLS_LOOP.md), [`TLS_ENGINE`](../sig/TLS_ENGINE.md), `NET_STREAM`, `TCP`

---

<sub>Generated by runedoc from lib/tls/tls\_sig.sml; do not edit.</sub>
