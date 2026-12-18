# signature QUIC_CONN

[QUIC](../README.md) &rsaquo; Networking and protocols &rsaquo; **QUIC_CONN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/quic/quic\_conn\_sig.sml](../../../../lib/quic/quic_conn_sig.sml) |

## Synopsis

```sml
signature QUIC_CONN
structure QuicConn :> QUIC_CONN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuicConn`](../str/QuicConn.md) | QuicConn: Pure sans-I/O RFC 9000 / 9001 / 9002 / 9369 / 9221 QUIC connection state machine (docs/plans/lib/http.md, M3). | [lib/quic/quic\_conn.sml](../../../../lib/quic/quic_conn.sml) |

Pure sans-I/O RFC 9000 / 9001 / 9002 / 9369 / 9221 QUIC connection state
machine (zero sockets, explicit monotonic clock instants, explicit
[`CryptoRandom.source`](../../crypto/sig/CRYPTO_RANDOM.md#type-source), bounded buffers).

## Interface

<pre>
signature QUIC_CONN =
sig
  type <a href="#type-conn">conn</a>
  datatype <a href="#type-event">event</a> =
      <a href="#con-handshakecomplete">HandshakeComplete</a> of TlsTypes.connection_info
    | <a href="#con-streamreadable">StreamReadable</a> of QuicTypes.stream_id
    | <a href="#con-streamfinished">StreamFinished</a> of QuicTypes.stream_id
    | <a href="#con-streamreset">StreamReset</a> of QuicTypes.stream_id * IntInf.int
    | <a href="#con-stopsending">StopSending</a> of QuicTypes.stream_id * IntInf.int
    | <a href="#con-datagramreceived">DatagramReceived</a> of Word8Vector.vector
    | <a href="#con-closed">Closed</a> of {<a href="#fld-closed.isapp">isApp</a> : bool, <a href="#fld-closed.errorcode">errorCode</a> : IntInf.int, <a href="#fld-closed.reason">reason</a> : string}
  type <a href="#type-client_config">client_config</a> = {
    <a href="#fld-client_config.tls">tls</a> : TlsConfig.client_config,
    <a href="#fld-client_config.host">host</a> : string option,
    <a href="#fld-client_config.version">version</a> : Word32.word,
    <a href="#fld-client_config.transportparams">transportParams</a> : QuicTypes.transport_params,
    <a href="#fld-client_config.rng">rng</a> : CryptoRandom.source
  }
  type <a href="#type-server_config">server_config</a> = {
    <a href="#fld-server_config.tls">tls</a> : TlsConfig.server_config,
    <a href="#fld-server_config.version">version</a> : Word32.word,
    <a href="#fld-server_config.transportparams">transportParams</a> : QuicTypes.transport_params,
    <a href="#fld-server_config.rng">rng</a> : CryptoRandom.source,
    <a href="#fld-server_config.addrvalidated">addrValidated</a> : bool
  }
  val <a href="#val-newclient">newClient</a> : client_config -&gt; conn
  val <a href="#val-newserver">newServer</a> : server_config * {<a href="#fld-newserver.clientdcid">clientDcid</a> : Word8Vector.vector, <a href="#fld-newserver.clientscid">clientScid</a> : Word8Vector.vector} -&gt; conn
  val <a href="#val-localcid">localCid</a> : conn -&gt; Word8Vector.vector
  val <a href="#val-remotecid">remoteCid</a> : conn -&gt; Word8Vector.vector
  val <a href="#val-version">version</a> : conn -&gt; Word32.word
  val <a href="#val-feeddatagram">feedDatagram</a> : conn * Word8Vector.vector * Time.time -&gt; unit
  val <a href="#val-polldatagrams">pollDatagrams</a> : conn * Time.time -&gt; Word8Vector.vector list
  val <a href="#val-nexttimeout">nextTimeout</a> : conn -&gt; Time.time option
  val <a href="#val-ontimeout">onTimeout</a> : conn * Time.time -&gt; unit
  val <a href="#val-openbidistream">openBidiStream</a> : conn -&gt; QuicTypes.stream_id
  val <a href="#val-openunistream">openUniStream</a> : conn -&gt; QuicTypes.stream_id
  val <a href="#val-writestream">writeStream</a> : conn * QuicTypes.stream_id * Word8Vector.vector * bool -&gt; unit
  val <a href="#val-readstream">readStream</a> : conn * QuicTypes.stream_id * int -&gt; Word8Vector.vector * bool
  val <a href="#val-resetstream">resetStream</a> : conn * QuicTypes.stream_id * IntInf.int -&gt; unit
  val <a href="#val-stopsending">stopSending</a> : conn * QuicTypes.stream_id * IntInf.int -&gt; unit
  val <a href="#val-senddatagram">sendDatagram</a> : conn * Word8Vector.vector -&gt; unit
  val <a href="#val-recvdatagram">recvDatagram</a> : conn -&gt; Word8Vector.vector option
  val <a href="#val-sendpathchallenge">sendPathChallenge</a> : conn * Word8Vector.vector -&gt; unit
  val <a href="#val-initiatekeyupdate">initiateKeyUpdate</a> : conn -&gt; unit
  val <a href="#val-pollevents">pollEvents</a> : conn -&gt; event list
  val <a href="#val-close">close</a> : conn * {<a href="#fld-close.isapp">isApp</a> : bool, <a href="#fld-close.errorcode">errorCode</a> : IntInf.int, <a href="#fld-close.reason">reason</a> : string} -&gt; unit
  val <a href="#val-isclosed">isClosed</a> : conn -&gt; bool
  val <a href="#val-isestablished">isEstablished</a> : conn -&gt; bool
  val <a href="#val-connectioninfo">connectionInfo</a> : conn -&gt; TlsTypes.connection_info option
  val <a href="#val-peertransportparams">peerTransportParams</a> : conn -&gt; QuicTypes.transport_params option
  val <a href="#val-bytessentunvalidated">bytesSentUnvalidated</a> : conn -&gt; int
  val <a href="#val-authenticatedpackets">authenticatedPackets</a> : conn -&gt; int
  val <a href="#val-poppathresponses">popPathResponses</a> : conn -&gt; Word8Vector.vector list
end
</pre>

### <a name="type-conn"></a>`conn`

```sml
type conn
```

Mutable sans-I/O QUIC client or server connection state.

### <a name="type-event"></a>`event`

```sml
datatype event =
    HandshakeComplete of TlsTypes.connection_info
  | StreamReadable of QuicTypes.stream_id
  | StreamFinished of QuicTypes.stream_id
  | StreamReset of QuicTypes.stream_id * IntInf.int
  | StopSending of QuicTypes.stream_id * IntInf.int
  | DatagramReceived of Word8Vector.vector
  | Closed of {isApp : bool, errorCode : IntInf.int, reason : string}
```

Connection lifecycle events drained via [`pollEvents`](#val-pollevents).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-handshakecomplete"></a>`HandshakeComplete` | `TlsTypes.connection_info` |  |
| <a name="con-streamreadable"></a>`StreamReadable` | `QuicTypes.stream_id` |  |
| <a name="con-streamfinished"></a>`StreamFinished` | `QuicTypes.stream_id` |  |
| <a name="con-streamreset"></a>`StreamReset` | `QuicTypes.stream_id * IntInf.int` |  |
| <a name="con-stopsending"></a>`StopSending` | `QuicTypes.stream_id * IntInf.int` |  |
| <a name="con-datagramreceived"></a>`DatagramReceived` | `Word8Vector.vector` |  |
| <a name="con-closed"></a>`Closed` | `{isApp : bool, errorCode : IntInf.int, reason : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-closed.isapp"></a>`isApp` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-closed.errorcode"></a>`errorCode` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-closed.reason"></a>`reason` | `string` |  |

### <a name="type-client_config"></a>`client_config`

```sml
type client_config = {
  tls : TlsConfig.client_config,
  host : string option,
  version : Word32.word,
  transportParams : QuicTypes.transport_params,
  rng : CryptoRandom.source
}
```

Client connection configuration for [`newClient`](#val-newclient).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-client_config.tls"></a>`tls` | `TlsConfig.client_config` |  |
| <a name="fld-client_config.host"></a>`host` | `string option` |  |
| <a name="fld-client_config.version"></a>`version` | `Word32.word` |  |
| <a name="fld-client_config.transportparams"></a>`transportParams` | `QuicTypes.transport_params` |  |
| <a name="fld-client_config.rng"></a>`rng` | `CryptoRandom.source` |  |

### <a name="type-server_config"></a>`server_config`

```sml
type server_config = {
  tls : TlsConfig.server_config,
  version : Word32.word,
  transportParams : QuicTypes.transport_params,
  rng : CryptoRandom.source,
  addrValidated : bool
}
```

Server connection configuration for [`newServer`](#val-newserver).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-server_config.tls"></a>`tls` | `TlsConfig.server_config` |  |
| <a name="fld-server_config.version"></a>`version` | `Word32.word` |  |
| <a name="fld-server_config.transportparams"></a>`transportParams` | `QuicTypes.transport_params` |  |
| <a name="fld-server_config.rng"></a>`rng` | `CryptoRandom.source` |  |
| <a name="fld-server_config.addrvalidated"></a>`addrValidated` | `bool` |  |

### <a name="val-newclient"></a>`newClient`

```sml
val newClient : client_config -> conn
```

`newClient cfg` initializes a client QUIC connection and queues the Initial `ClientHello`.

### <a name="val-newserver"></a>`newServer`

```sml
val newServer : server_config * {clientDcid : Word8Vector.vector, clientScid : Word8Vector.vector} -> conn
```

`newServer (cfg, {clientDcid, clientScid})` initializes a server QUIC connection from the client's first Initial header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newserver.clientdcid"></a>`clientDcid` | `Word8Vector.vector` |  |
| <a name="fld-newserver.clientscid"></a>`clientScid` | `Word8Vector.vector` |  |

### <a name="val-localcid"></a>`localCid`

```sml
val localCid : conn -> Word8Vector.vector
```

`localCid c` returns this endpoint's active Source Connection ID.

### <a name="val-remotecid"></a>`remoteCid`

```sml
val remoteCid : conn -> Word8Vector.vector
```

`remoteCid c` returns the peer's active Destination Connection ID.

### <a name="val-version"></a>`version`

```sml
val version : conn -> Word32.word
```

`version c` returns the active QUIC wire version (`quicVersion1` or `quicVersion2`).

### <a name="val-feeddatagram"></a>`feedDatagram`

```sml
val feedDatagram : conn * Word8Vector.vector * Time.time -> unit
```

`feedDatagram (c, datagram, now)` decrypts and processes all coalesced QUIC packets inside `datagram` at monotonic instant `now`.

### <a name="val-polldatagrams"></a>`pollDatagrams`

```sml
val pollDatagrams : conn * Time.time -> Word8Vector.vector list
```

`pollDatagrams (c, now)` produces all outgoing UDP datagrams ready to transmit at monotonic instant `now`, obeying cwnd and 3x anti-amplification limits.

### <a name="val-nexttimeout"></a>`nextTimeout`

```sml
val nextTimeout : conn -> Time.time option
```

`nextTimeout c` returns the earliest monotonic deadline (RFC 9002 loss/PTO or idle timeout) requiring [`onTimeout`](#val-ontimeout).

### <a name="val-ontimeout"></a>`onTimeout`

```sml
val onTimeout : conn * Time.time -> unit
```

`onTimeout (c, now)` handles expired RFC 9002 loss/PTO or idle timers at monotonic instant `now`.

### <a name="val-openbidistream"></a>`openBidiStream`

```sml
val openBidiStream : conn -> QuicTypes.stream_id
```

`openBidiStream c` allocates the next locally-initiated bidirectional stream ID.

**Raises** [`QuicTypes.QuicError`](../sig/QUIC_TYPES.md#exn-quicerror) (`STREAM_LIMIT_ERROR`) if the peer's bidirectional stream limit is exhausted.

### <a name="val-openunistream"></a>`openUniStream`

```sml
val openUniStream : conn -> QuicTypes.stream_id
```

`openUniStream c` allocates the next locally-initiated unidirectional stream ID.

**Raises** [`QuicTypes.QuicError`](../sig/QUIC_TYPES.md#exn-quicerror) (`STREAM_LIMIT_ERROR`) if the peer's unidirectional stream limit is exhausted.

### <a name="val-writestream"></a>`writeStream`

```sml
val writeStream : conn * QuicTypes.stream_id * Word8Vector.vector * bool -> unit
```

`writeStream (c, sid, data, fin)` appends `data` (and optional `FIN`) to stream `sid`'s outbound buffer.

### <a name="val-readstream"></a>`readStream`

```sml
val readStream : conn * QuicTypes.stream_id * int -> Word8Vector.vector * bool
```

`readStream (c, sid, maxBytes)` reads up to `maxBytes` contiguous received bytes from stream `sid`, returning `(bytes, finished)`.

### <a name="val-resetstream"></a>`resetStream`

```sml
val resetStream : conn * QuicTypes.stream_id * IntInf.int -> unit
```

`resetStream (c, sid, appErrorCode)` abruptly terminates sending on stream `sid` via `RESET_STREAM`.

### <a name="val-stopsending"></a>`stopSending`

```sml
val stopSending : conn * QuicTypes.stream_id * IntInf.int -> unit
```

`stopSending (c, sid, appErrorCode)` requests the peer stop transmitting on stream `sid` via `STOP_SENDING`.

### <a name="val-senddatagram"></a>`sendDatagram`

```sml
val sendDatagram : conn * Word8Vector.vector -> unit
```

`sendDatagram (c, data)` queues an unreliable RFC 9221 `DATAGRAM` frame for transmission.

### <a name="val-recvdatagram"></a>`recvDatagram`

```sml
val recvDatagram : conn -> Word8Vector.vector option
```

`recvDatagram c` pops the next received RFC 9221 datagram, if any.

### <a name="val-sendpathchallenge"></a>`sendPathChallenge`

```sml
val sendPathChallenge : conn * Word8Vector.vector -> unit
```

`sendPathChallenge (c, data8)` queues an 8-byte RFC 9000 `PATH_CHALLENGE` frame (for path validation / connection migration).

### <a name="val-initiatekeyupdate"></a>`initiateKeyUpdate`

```sml
val initiateKeyUpdate : conn -> unit
```

`initiateKeyUpdate c` initiates an RFC 9001 section 6 1-RTT key phase update.

### <a name="val-pollevents"></a>`pollEvents`

```sml
val pollEvents : conn -> event list
```

`pollEvents c` drains all queued connection events in FIFO order.

### <a name="val-close"></a>`close`

```sml
val close : conn * {isApp : bool, errorCode : IntInf.int, reason : string} -> unit
```

`close (c, {isApp, errorCode, reason})` transitions the connection to closing state and queues a `CONNECTION_CLOSE` frame.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-close.isapp"></a>`isApp` | `bool` |  |
| <a name="fld-close.errorcode"></a>`errorCode` | `IntInf.int` |  |
| <a name="fld-close.reason"></a>`reason` | `string` |  |

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : conn -> bool
```

`isClosed c` returns `true` once the connection is closing or closed.

### <a name="val-isestablished"></a>`isEstablished`

```sml
val isEstablished : conn -> bool
```

`isEstablished c` returns `true` once the TLS 1.3 QUIC handshake is complete.

### <a name="val-connectioninfo"></a>`connectionInfo`

```sml
val connectionInfo : conn -> TlsTypes.connection_info option
```

`connectionInfo c` returns `SOME info` once the QUIC-TLS handshake completes.

### <a name="val-peertransportparams"></a>`peerTransportParams`

```sml
val peerTransportParams : conn -> QuicTypes.transport_params option
```

`peerTransportParams c` returns the peer's decoded transport parameters once received.

### <a name="val-bytessentunvalidated"></a>`bytesSentUnvalidated`

```sml
val bytesSentUnvalidated : conn -> int
```

`bytesSentUnvalidated c` returns total bytes sent while peer address validation was incomplete (for 3x anti-amplification testing).

### <a name="val-authenticatedpackets"></a>`authenticatedPackets`

```sml
val authenticatedPackets : conn -> int
```

`authenticatedPackets c` returns the count of newly authenticated QUIC packets accepted on `c`.

### <a name="val-poppathresponses"></a>`popPathResponses`

```sml
val popPathResponses : conn -> Word8Vector.vector list
```

`popPathResponses c` drains all `PATH_RESPONSE` 8-byte tokens received on `c` since the last call.

## See also

[`QUIC`](../sig/QUIC.md), [`QUIC_TYPES`](../sig/QUIC_TYPES.md), [`QUIC_FRAME`](../sig/QUIC_FRAME.md), [`QUIC_PACKET`](../sig/QUIC_PACKET.md), [`QUIC_RECOVERY`](../sig/QUIC_RECOVERY.md)

---

<sub>Generated by runedoc from lib/quic/quic\_conn\_sig.sml; do not edit.</sub>
