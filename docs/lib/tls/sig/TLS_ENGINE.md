# signature TLS_ENGINE

[Transport Layer Security](../README.md) &rsaquo; Networking and protocols &rsaquo; **TLS_ENGINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/tls/tls\_engine\_sig.sml](../../../../lib/tls/tls_engine_sig.sml) |

## Synopsis

```sml
signature TLS_ENGINE
structure TlsEngine :> TLS_ENGINE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TlsEngine`](../str/TlsEngine.md) | TlsEngine: Unified pure sans-I/O TLS 1.3 + TLS 1.2 protocol engine over TlsRecord, TlsHs13, and TlsHs12 (docs/plans/lib/tls.md, M5-M6). | [lib/tls/tls\_engine.sml](../../../../lib/tls/tls_engine.sml) |

Pure sans-I/O TLS 1.3 (RFC 8446) and TLS 1.2 PFS+AEAD (RFC 5246) protocol
state machine with zero socket or system-call dependencies
(docs/plans/lib/net.md, D12; docs/plans/lib/tls.md, D2).

Drives direct-style [`Tls`](../str/Tls.md), non-blocking [`TlsLoop`](../str/TlsLoop.md), and deterministic
`SimNet` or scripted tests through one unified state machine.

## Interface

<pre>
signature TLS_ENGINE =
sig
  type <a href="#type-engine">engine</a>
  val <a href="#val-newclient">newClient</a> : TlsConfig.client_config * {<a href="#fld-newclient.host">host</a> : string option} -&gt; engine
  val <a href="#val-newserver">newServer</a> : TlsConfig.server_config -&gt; engine
  val <a href="#val-feedwire">feedWire</a> : engine * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-takewire">takeWire</a> : engine -&gt; Word8Vector.vector
  val <a href="#val-haswireout">hasWireOut</a> : engine -&gt; bool
  val <a href="#val-wantwireread">wantWireRead</a> : engine -&gt; bool
  val <a href="#val-writeapp">writeApp</a> : engine * Word8VectorSlice.slice -&gt; int
  val <a href="#val-writeearlydata">writeEarlyData</a> : engine * Word8VectorSlice.slice -&gt; int
  val <a href="#val-takeapp">takeApp</a> : engine * int -&gt; Word8Vector.vector
  val <a href="#val-takeearlydata">takeEarlyData</a> : engine * int -&gt; Word8Vector.vector
  val <a href="#val-availableapp">availableApp</a> : engine -&gt; int
  val <a href="#val-ishandshaking">isHandshaking</a> : engine -&gt; bool
  val <a href="#val-isestablished">isEstablished</a> : engine -&gt; bool
  val <a href="#val-isclosed">isClosed</a> : engine -&gt; bool
  val <a href="#val-peersentclosenotify">peerSentCloseNotify</a> : engine -&gt; bool
  val <a href="#val-haspartialdata">hasPartialData</a> : engine -&gt; bool
  val <a href="#val-connectioninfo">connectionInfo</a> : engine -&gt; TlsTypes.connection_info option
  val <a href="#val-sendclosenotify">sendCloseNotify</a> : engine -&gt; unit
  val <a href="#val-requestkeyupdate">requestKeyUpdate</a> : engine * {<a href="#fld-requestkeyupdate.requestpeerupdate">requestPeerUpdate</a> : bool} -&gt; unit
  val <a href="#val-requestposthandshakeauth">requestPostHandshakeAuth</a> : engine -&gt; unit
  val <a href="#val-exportkeyingmaterial">exportKeyingMaterial</a> : engine * {<a href="#fld-exportkeyingmaterial.label">label</a> : string, <a href="#fld-exportkeyingmaterial.context">context</a> : Word8Vector.vector option, <a href="#fld-exportkeyingmaterial.length">length</a> : int} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-engine"></a>`engine`

```sml
type engine
```

Mutable sans-I/O TLS client or server protocol engine.

### <a name="val-newclient"></a>`newClient`

```sml
val newClient : TlsConfig.client_config * {host : string option} -> engine
```

`newClient (cfg, {host})` creates a client TLS engine and immediately queues the initial `ClientHello` for [`takeWire`](#val-takewire).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newclient.host"></a>`host` | `string option` |  |

### <a name="val-newserver"></a>`newServer`

```sml
val newServer : TlsConfig.server_config -> engine
```

`newServer cfg` creates a server TLS engine awaiting the peer's `ClientHello`.

### <a name="val-feedwire"></a>`feedWire`

```sml
val feedWire : engine * Word8VectorSlice.slice -> unit
```

`feedWire (e, slice)` feeds encrypted/plaintext TLS record bytes received from the transport, advancing the handshake or decrypting application data.

**Raises** [`TlsError.Error`](../sig/TLS_ERROR.md#exn-error) after queuing any fatal outgoing alert into [`takeWire`](#val-takewire).

### <a name="val-takewire"></a>`takeWire`

```sml
val takeWire : engine -> Word8Vector.vector
```

`takeWire e` drains all pending outbound TLS record bytes (handshake flights, alerts, encrypted application data) ready to send on the transport.

### <a name="val-haswireout"></a>`hasWireOut`

```sml
val hasWireOut : engine -> bool
```

`hasWireOut e` is `true` iff `takeWire e` has unsent outbound bytes queued.

### <a name="val-wantwireread"></a>`wantWireRead`

```sml
val wantWireRead : engine -> bool
```

`wantWireRead e` is `true` iff `e` needs additional peer bytes to advance the handshake or deliver application data.

### <a name="val-writeapp"></a>`writeApp`

```sml
val writeApp : engine * Word8VectorSlice.slice -> int
```

`writeApp (e, slice)` encrypts `slice` into bounded TLS records (respecting `record_size_limit` and auto-rotating keys before AEAD limits), returning bytes accepted.

### <a name="val-writeearlydata"></a>`writeEarlyData`

```sml
val writeEarlyData : engine * Word8VectorSlice.slice -> int
```

`writeEarlyData (e, slice)` encrypts opt-in TLS 1.3 0-RTT early data on a resuming client before `ServerHello` arrives.

### <a name="val-takeapp"></a>`takeApp`

```sml
val takeApp : engine * int -> Word8Vector.vector
```

`takeApp (e, maxBytes)` drains up to `maxBytes` of decrypted application plaintext.

### <a name="val-takeearlydata"></a>`takeEarlyData`

```sml
val takeEarlyData : engine * int -> Word8Vector.vector
```

`takeEarlyData (e, maxBytes)` drains up to `maxBytes` of decrypted server-side 0-RTT early data (kept distinct from 1-RTT [`takeApp`](#val-takeapp)).

### <a name="val-availableapp"></a>`availableApp`

```sml
val availableApp : engine -> int
```

`availableApp e` returns the number of decrypted 1-RTT application bytes currently buffered.

### <a name="val-ishandshaking"></a>`isHandshaking`

```sml
val isHandshaking : engine -> bool
```

`isHandshaking e` is `true` while the initial TLS handshake has not yet completed and `e` is not closed/failed.

### <a name="val-isestablished"></a>`isEstablished`

```sml
val isEstablished : engine -> bool
```

`isEstablished e` is `true` once the TLS handshake has completed and verified the peer.

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : engine -> bool
```

`isClosed e` is `true` once [`sendCloseNotify`](#val-sendclosenotify) was sent and peer `close_notify` received, or a fatal error/alert terminated `e`.

### <a name="val-peersentclosenotify"></a>`peerSentCloseNotify`

```sml
val peerSentCloseNotify : engine -> bool
```

`peerSentCloseNotify e` is `true` iff the peer delivered a clean TLS `close_notify` alert.

### <a name="val-haspartialdata"></a>`hasPartialData`

```sml
val hasPartialData : engine -> bool
```

`hasPartialData e` is `true` iff incomplete record or handshake bytes remain buffered in `e`.

### <a name="val-connectioninfo"></a>`connectionInfo`

```sml
val connectionInfo : engine -> TlsTypes.connection_info option
```

`connectionInfo e` returns `SOME info` once established, or [`NONE`](../../net/sig/NET_DEADLINE.md#val-never) during handshake.

### <a name="val-sendclosenotify"></a>`sendCloseNotify`

```sml
val sendCloseNotify : engine -> unit
```

`sendCloseNotify e` queues a TLS `close_notify` warning alert (idempotent).

### <a name="val-requestkeyupdate"></a>`requestKeyUpdate`

```sml
val requestKeyUpdate : engine * {requestPeerUpdate : bool} -> unit
```

`requestKeyUpdate (e, {requestPeerUpdate})` initiates an RFC 8446 section 4.6.3 TLS 1.3 `KeyUpdate` (rotating write keys immediately).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-requestkeyupdate.requestpeerupdate"></a>`requestPeerUpdate` | `bool` |  |

### <a name="val-requestposthandshakeauth"></a>`requestPostHandshakeAuth`

```sml
val requestPostHandshakeAuth : engine -> unit
```

`requestPostHandshakeAuth e` sends a server-side RFC 8446 section 4.6.2 post-handshake `CertificateRequest` (forbidden when ALPN is `"h2"`).

### <a name="val-exportkeyingmaterial"></a>`exportKeyingMaterial`

```sml
val exportKeyingMaterial : engine * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector
```

`exportKeyingMaterial (e, {label, context, length})` derives `length` bytes of RFC 8446 / RFC 5705 keying material (e.g. RFC 9266 `tls-exporter`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportkeyingmaterial.label"></a>`label` | `string` |  |
| <a name="fld-exportkeyingmaterial.context"></a>`context` | `Word8Vector.vector option` |  |
| <a name="fld-exportkeyingmaterial.length"></a>`length` | `int` |  |

## See also

[`TLS_CONFIG`](../sig/TLS_CONFIG.md), [`TLS`](../sig/TLS.md), [`TLS_LOOP`](../sig/TLS_LOOP.md), [`TLS_QUIC`](../sig/TLS_QUIC.md)

---

<sub>Generated by runedoc from lib/tls/tls\_engine\_sig.sml; do not edit.</sub>
