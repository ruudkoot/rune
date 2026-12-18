# signature HTTP2

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/http/http2\_sig.sml](../../../../lib/http/http2_sig.sml) |

## Synopsis

```sml
signature HTTP2
structure Http2 :> HTTP2
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Http2`](../str/Http2.md) | Http2: Pure sans-I/O RFC 9113 HTTP/2 connection and stream engine with HPACK, CONTINUATION assembly, connection/stream flow control, RFC 8441 Extended CONNECT, and CVE-2023-44487 Rapid Reset defense (docs/plans/lib/http.md, M6). | [lib/http/http2.sml](../../../../lib/http/http2.sml) |

Pure sans-I/O RFC 9113 HTTP/2 connection and stream engine with complete
HPACK header compression, `CONTINUATION` assembly, connection/stream flow
control, RFC 8441 Extended `CONNECT`, and CVE-2023-44487 Rapid Reset flood
protection.

## Interface

<pre>
signature HTTP2 =
sig
  val <a href="#val-errnoerror">errNoError</a> : IntInf.int
  val <a href="#val-errprotocolerror">errProtocolError</a> : IntInf.int
  val <a href="#val-errinternalerror">errInternalError</a> : IntInf.int
  val <a href="#val-errflowcontrolerror">errFlowControlError</a> : IntInf.int
  val <a href="#val-errsettingstimeout">errSettingsTimeout</a> : IntInf.int
  val <a href="#val-errstreamclosed">errStreamClosed</a> : IntInf.int
  val <a href="#val-errframesizeerror">errFrameSizeError</a> : IntInf.int
  val <a href="#val-errrefusedstream">errRefusedStream</a> : IntInf.int
  val <a href="#val-errcancel">errCancel</a> : IntInf.int
  val <a href="#val-errcompressionerror">errCompressionError</a> : IntInf.int
  val <a href="#val-errconnecterror">errConnectError</a> : IntInf.int
  val <a href="#val-errenhanceyourcalm">errEnhanceYourCalm</a> : IntInf.int
  val <a href="#val-errinadequatesecurity">errInadequateSecurity</a> : IntInf.int
  val <a href="#val-errhttp11required">errHttp11Required</a> : IntInf.int
  val <a href="#val-clientpreface">clientPreface</a> : Word8Vector.vector
  datatype <a href="#type-event">event</a> =
      <a href="#con-requesthead">RequestHead</a> of {
        <a href="#fld-requesthead.streamid">streamId</a> : int,
        <a href="#fld-requesthead.method">method</a> : HttpTypes.method,
        <a href="#fld-requesthead.scheme">scheme</a> : string,
        <a href="#fld-requesthead.authority">authority</a> : string,
        <a href="#fld-requesthead.target">target</a> : string,
        <a href="#fld-requesthead.protocol">protocol</a> : string option,
        <a href="#fld-requesthead.headers">headers</a> : HttpTypes.headers,
        <a href="#fld-requesthead.endstream">endStream</a> : bool
      }
    | <a href="#con-responsehead">ResponseHead</a> of {
        <a href="#fld-responsehead.streamid">streamId</a> : int,
        <a href="#fld-responsehead.status">status</a> : HttpTypes.status,
        <a href="#fld-responsehead.headers">headers</a> : HttpTypes.headers,
        <a href="#fld-responsehead.endstream">endStream</a> : bool
      }
    | <a href="#con-datachunk">DataChunk</a> of {<a href="#fld-datachunk.streamid">streamId</a> : int, <a href="#fld-datachunk.data">data</a> : Word8Vector.vector, <a href="#fld-datachunk.endstream">endStream</a> : bool}
    | <a href="#con-trailers">Trailers</a> of {<a href="#fld-trailers.streamid">streamId</a> : int, <a href="#fld-trailers.headers">headers</a> : HttpTypes.headers}
    | <a href="#con-streamreset">StreamReset</a> of {<a href="#fld-streamreset.streamid">streamId</a> : int, <a href="#fld-streamreset.errorcode">errorCode</a> : IntInf.int}
    | <a href="#con-goaway">GoAway</a> of {<a href="#fld-goaway.laststreamid">lastStreamId</a> : int, <a href="#fld-goaway.errorcode">errorCode</a> : IntInf.int, <a href="#fld-goaway.debugdata">debugData</a> : Word8Vector.vector}
    | <a href="#con-pingack">PingAck</a> of Word8Vector.vector
    | <a href="#con-settingsack">SettingsAck</a>
  type <a href="#type-conn">conn</a>
  val <a href="#val-newclient">newClient</a> : HttpLimits.limits -&gt; conn
  val <a href="#val-newserver">newServer</a> : HttpLimits.limits -&gt; conn
  val <a href="#val-feed">feed</a> : conn * Word8VectorSlice.slice -&gt; event list
  val <a href="#val-takeoutput">takeOutput</a> : conn -&gt; Word8Vector.vector
  val <a href="#val-openrequest">openRequest</a> : conn * HttpTypes.request * {<a href="#fld-openrequest.protocol">protocol</a> : string option, <a href="#fld-openrequest.endstream">endStream</a> : bool} -&gt; int
  val <a href="#val-sendresponsehead">sendResponseHead</a> : conn * int * HttpTypes.response * {<a href="#fld-sendresponsehead.endstream">endStream</a> : bool} -&gt; unit
  val <a href="#val-senddata">sendData</a> : conn * int * Word8Vector.vector * {<a href="#fld-senddata.endstream">endStream</a> : bool} -&gt; unit
  val <a href="#val-sendtrailers">sendTrailers</a> : conn * int * HttpTypes.headers -&gt; unit
  val <a href="#val-resetstream">resetStream</a> : conn * int * IntInf.int -&gt; unit
  val <a href="#val-sendping">sendPing</a> : conn * Word8Vector.vector -&gt; unit
  val <a href="#val-sendgoaway">sendGoAway</a> : conn * IntInf.int * string -&gt; unit
  val <a href="#val-peersupportsextendedconnect">peerSupportsExtendedConnect</a> : conn -&gt; bool
  val <a href="#val-isclosed">isClosed</a> : conn -&gt; bool
end
</pre>

### <a name="val-errnoerror"></a>`errNoError`

```sml
val errNoError : IntInf.int
```

`NO_ERROR` (`0x0`): graceful shutdown.

### <a name="val-errprotocolerror"></a>`errProtocolError`

```sml
val errProtocolError : IntInf.int
```

`PROTOCOL_ERROR` (`0x1`): protocol violation.

### <a name="val-errinternalerror"></a>`errInternalError`

```sml
val errInternalError : IntInf.int
```

`INTERNAL_ERROR` (`0x2`): internal implementation error.

### <a name="val-errflowcontrolerror"></a>`errFlowControlError`

```sml
val errFlowControlError : IntInf.int
```

`FLOW_CONTROL_ERROR` (`0x3`): flow-control limits exceeded.

### <a name="val-errsettingstimeout"></a>`errSettingsTimeout`

```sml
val errSettingsTimeout : IntInf.int
```

`SETTINGS_TIMEOUT` (`0x4`): `SETTINGS` acknowledgment not timely.

### <a name="val-errstreamclosed"></a>`errStreamClosed`

```sml
val errStreamClosed : IntInf.int
```

`STREAM_CLOSED` (`0x5`): frame received for half-closed stream.

### <a name="val-errframesizeerror"></a>`errFrameSizeError`

```sml
val errFrameSizeError : IntInf.int
```

`FRAME_SIZE_ERROR` (`0x6`): frame length invalid or exceeds `SETTINGS_MAX_FRAME_SIZE`.

### <a name="val-errrefusedstream"></a>`errRefusedStream`

```sml
val errRefusedStream : IntInf.int
```

`REFUSED_STREAM` (`0x7`): stream refused prior to processing.

### <a name="val-errcancel"></a>`errCancel`

```sml
val errCancel : IntInf.int
```

`CANCEL` (`0x8`): stream cancelled by sender.

### <a name="val-errcompressionerror"></a>`errCompressionError`

```sml
val errCompressionError : IntInf.int
```

`COMPRESSION_ERROR` (`0x9`): HPACK decompression state error.

### <a name="val-errconnecterror"></a>`errConnectError`

```sml
val errConnectError : IntInf.int
```

`CONNECT_ERROR` (`0xa`): TCP connection for `CONNECT` failed.

### <a name="val-errenhanceyourcalm"></a>`errEnhanceYourCalm`

```sml
val errEnhanceYourCalm : IntInf.int
```

`ENHANCE_YOUR_CALM` (`0xb`): peer generating excessive load or Rapid Reset flood.

### <a name="val-errinadequatesecurity"></a>`errInadequateSecurity`

```sml
val errInadequateSecurity : IntInf.int
```

`INADEQUATE_SECURITY` (`0xc`): transport TLS parameters fail RFC 9113 requirements.

### <a name="val-errhttp11required"></a>`errHttp11Required`

```sml
val errHttp11Required : IntInf.int
```

`HTTP_1_1_REQUIRED` (`0xd`): endpoint requires HTTP/1.1 instead of HTTP/2.

### <a name="val-clientpreface"></a>`clientPreface`

```sml
val clientPreface : Word8Vector.vector
```

The 24-byte RFC 9113 HTTP/2 client connection preface (`"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"`).

### <a name="type-event"></a>`event`

```sml
datatype event =
    RequestHead of {
      streamId : int,
      method : HttpTypes.method,
      scheme : string,
      authority : string,
      target : string,
      protocol : string option,
      headers : HttpTypes.headers,
      endStream : bool
    }
  | ResponseHead of {
      streamId : int,
      status : HttpTypes.status,
      headers : HttpTypes.headers,
      endStream : bool
    }
  | DataChunk of {streamId : int, data : Word8Vector.vector, endStream : bool}
  | Trailers of {streamId : int, headers : HttpTypes.headers}
  | StreamReset of {streamId : int, errorCode : IntInf.int}
  | GoAway of {lastStreamId : int, errorCode : IntInf.int, debugData : Word8Vector.vector}
  | PingAck of Word8Vector.vector
  | SettingsAck
```

Events produced by the sans-I/O HTTP/2 engine.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-requesthead"></a>`RequestHead` | `{ streamId : int, method : HttpTypes.method, scheme : string, authority : string, target : string, protocol : string option, headers : HttpTypes.headers, endStream : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.streamid"></a>`streamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.method"></a>`method` | `HttpTypes.method` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.scheme"></a>`scheme` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.authority"></a>`authority` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.protocol"></a>`protocol` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.headers"></a>`headers` | `HttpTypes.headers` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.endstream"></a>`endStream` | `bool` |  |
| <a name="con-responsehead"></a>`ResponseHead` | `{ streamId : int, status : HttpTypes.status, headers : HttpTypes.headers, endStream : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.streamid"></a>`streamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.status"></a>`status` | `HttpTypes.status` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.headers"></a>`headers` | `HttpTypes.headers` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.endstream"></a>`endStream` | `bool` |  |
| <a name="con-datachunk"></a>`DataChunk` | `{streamId : int, data : Word8Vector.vector, endStream : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datachunk.streamid"></a>`streamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datachunk.data"></a>`data` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datachunk.endstream"></a>`endStream` | `bool` |  |
| <a name="con-trailers"></a>`Trailers` | `{streamId : int, headers : HttpTypes.headers}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-trailers.streamid"></a>`streamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-trailers.headers"></a>`headers` | `HttpTypes.headers` |  |
| <a name="con-streamreset"></a>`StreamReset` | `{streamId : int, errorCode : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamreset.streamid"></a>`streamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamreset.errorcode"></a>`errorCode` | `IntInf.int` |  |
| <a name="con-goaway"></a>`GoAway` | `{lastStreamId : int, errorCode : IntInf.int, debugData : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-goaway.laststreamid"></a>`lastStreamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-goaway.errorcode"></a>`errorCode` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-goaway.debugdata"></a>`debugData` | `Word8Vector.vector` |  |
| <a name="con-pingack"></a>`PingAck` | `Word8Vector.vector` |  |
| <a name="con-settingsack"></a>`SettingsAck` |  |  |

### <a name="type-conn"></a>`conn`

```sml
type conn
```

Mutable sans-I/O HTTP/2 client or server connection state.

### <a name="val-newclient"></a>`newClient`

```sml
val newClient : HttpLimits.limits -> conn
```

`newClient limits` creates a client HTTP/2 connection and queues the 24-byte connection preface + initial `SETTINGS`.

### <a name="val-newserver"></a>`newServer`

```sml
val newServer : HttpLimits.limits -> conn
```

`newServer limits` creates a server HTTP/2 connection expecting the client preface and queuing initial `SETTINGS` (with `SETTINGS_ENABLE_CONNECT_PROTOCOL = 1`).

### <a name="val-feed"></a>`feed`

```sml
val feed : conn * Word8VectorSlice.slice -> event list
```

`feed (c, slice)` feeds incoming TCP/TLS bytes into `c` (1-byte chunk invariant) and returns parsed events.

### <a name="val-takeoutput"></a>`takeOutput`

```sml
val takeOutput : conn -> Word8Vector.vector
```

`takeOutput c` drains all queued outbound HTTP/2 wire bytes from `c`.

### <a name="val-openrequest"></a>`openRequest`

```sml
val openRequest : conn * HttpTypes.request * {protocol : string option, endStream : bool} -> int
```

`openRequest (c, req, {protocol, endStream})` allocates the next client odd stream ID, sends `HEADERS` (and `CONTINUATION` if needed), and returns the stream ID.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openrequest.protocol"></a>`protocol` | `string option` |  |
| <a name="fld-openrequest.endstream"></a>`endStream` | `bool` |  |

### <a name="val-sendresponsehead"></a>`sendResponseHead`

```sml
val sendResponseHead : conn * int * HttpTypes.response * {endStream : bool} -> unit
```

`sendResponseHead (c, streamId, resp, {endStream})` sends HTTP/2 response `HEADERS` on `streamId`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sendresponsehead.endstream"></a>`endStream` | `bool` |  |

### <a name="val-senddata"></a>`sendData`

```sml
val sendData : conn * int * Word8Vector.vector * {endStream : bool} -> unit
```

`sendData (c, streamId, data, {endStream})` queues `DATA` frames respecting connection and stream flow-control windows and peer `MAX_FRAME_SIZE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-senddata.endstream"></a>`endStream` | `bool` |  |

### <a name="val-sendtrailers"></a>`sendTrailers`

```sml
val sendTrailers : conn * int * HttpTypes.headers -> unit
```

`sendTrailers (c, streamId, trailers)` sends trailing `HEADERS` with `END_STREAM` on `streamId`.

### <a name="val-resetstream"></a>`resetStream`

```sml
val resetStream : conn * int * IntInf.int -> unit
```

`resetStream (c, streamId, errorCode)` sends `RST_STREAM` for `streamId`.

### <a name="val-sendping"></a>`sendPing`

```sml
val sendPing : conn * Word8Vector.vector -> unit
```

`sendPing (c, opaque8)` sends an 8-byte HTTP/2 `PING` frame.

### <a name="val-sendgoaway"></a>`sendGoAway`

```sml
val sendGoAway : conn * IntInf.int * string -> unit
```

`sendGoAway (c, errorCode, debugMsg)` sends a `GOAWAY` frame and stops accepting new streams.

### <a name="val-peersupportsextendedconnect"></a>`peerSupportsExtendedConnect`

```sml
val peerSupportsExtendedConnect : conn -> bool
```

`peerSupportsExtendedConnect c` returns `true` if the peer advertised `SETTINGS_ENABLE_CONNECT_PROTOCOL = 1` (RFC 8441).

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : conn -> bool
```

`isClosed c` returns `true` once `GOAWAY` has been sent or received.

## See also

[`HTTP_HPACK`](../sig/HTTP_HPACK.md), [`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md), [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md), [`HTTP_SERVER`](../sig/HTTP_SERVER.md)

---

<sub>Generated by runedoc from lib/http/http2\_sig.sml; do not edit.</sub>
