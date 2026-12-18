# signature HTTP3

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP3**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/http/http3\_sig.sml](../../../../lib/http/http3_sig.sml) |

## Synopsis

```sml
signature HTTP3
structure Http3 :> HTTP3
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Http3`](../str/Http3.md) | Http3: Pure sans-I/O RFC 9114 HTTP/3 protocol engine over QuicConn (docs/plans/lib/http.md, M7). | [lib/http/http3.sml](../../../../lib/http/http3.sml) |

Pure sans-I/O RFC 9114 HTTP/3 protocol engine over [`QuicConn`](../../quic/str/QuicConn.md): control
stream (`SETTINGS`, `GOAWAY`), QPACK encoder/decoder unidirectional streams,
request/response bidirectional stream `HEADERS`/`DATA`/trailers framing, and
strict pseudo-header validation.

## Interface

<pre>
signature HTTP3 =
sig
  val <a href="#val-errnoerror">errNoError</a> : IntInf.int
  val <a href="#val-errgeneralprotocolerror">errGeneralProtocolError</a> : IntInf.int
  val <a href="#val-errinternalerror">errInternalError</a> : IntInf.int
  val <a href="#val-errstreamcreationerror">errStreamCreationError</a> : IntInf.int
  val <a href="#val-errclosedcriticalstream">errClosedCriticalStream</a> : IntInf.int
  val <a href="#val-errframeunexpected">errFrameUnexpected</a> : IntInf.int
  val <a href="#val-errframeerror">errFrameError</a> : IntInf.int
  val <a href="#val-errexcessiveload">errExcessiveLoad</a> : IntInf.int
  val <a href="#val-erriderror">errIdError</a> : IntInf.int
  val <a href="#val-errsettingserror">errSettingsError</a> : IntInf.int
  val <a href="#val-errmissingsettings">errMissingSettings</a> : IntInf.int
  val <a href="#val-errrequestrejected">errRequestRejected</a> : IntInf.int
  val <a href="#val-errrequestcancelled">errRequestCancelled</a> : IntInf.int
  val <a href="#val-errrequestincomplete">errRequestIncomplete</a> : IntInf.int
  val <a href="#val-errmessageerror">errMessageError</a> : IntInf.int
  val <a href="#val-errconnecterror">errConnectError</a> : IntInf.int
  val <a href="#val-errversionfallback">errVersionFallback</a> : IntInf.int
  val <a href="#val-errqpackdecompressionfailed">errQpackDecompressionFailed</a> : IntInf.int
  datatype <a href="#type-event">event</a> =
      <a href="#con-requesthead">RequestHead</a> of {
        <a href="#fld-requesthead.streamid">streamId</a> : QuicTypes.stream_id,
        <a href="#fld-requesthead.method">method</a> : HttpTypes.method,
        <a href="#fld-requesthead.scheme">scheme</a> : string,
        <a href="#fld-requesthead.authority">authority</a> : string,
        <a href="#fld-requesthead.target">target</a> : string,
        <a href="#fld-requesthead.headers">headers</a> : HttpTypes.headers,
        <a href="#fld-requesthead.endstream">endStream</a> : bool
      }
    | <a href="#con-responsehead">ResponseHead</a> of {
        <a href="#fld-responsehead.streamid">streamId</a> : QuicTypes.stream_id,
        <a href="#fld-responsehead.status">status</a> : HttpTypes.status,
        <a href="#fld-responsehead.headers">headers</a> : HttpTypes.headers,
        <a href="#fld-responsehead.endstream">endStream</a> : bool
      }
    | <a href="#con-datachunk">DataChunk</a> of {<a href="#fld-datachunk.streamid">streamId</a> : QuicTypes.stream_id, <a href="#fld-datachunk.data">data</a> : Word8Vector.vector, <a href="#fld-datachunk.endstream">endStream</a> : bool}
    | <a href="#con-trailers">Trailers</a> of {<a href="#fld-trailers.streamid">streamId</a> : QuicTypes.stream_id, <a href="#fld-trailers.headers">headers</a> : HttpTypes.headers}
    | <a href="#con-streamreset">StreamReset</a> of {<a href="#fld-streamreset.streamid">streamId</a> : QuicTypes.stream_id, <a href="#fld-streamreset.errorcode">errorCode</a> : IntInf.int}
    | <a href="#con-goaway">GoAway</a> of {<a href="#fld-goaway.streamid">streamId</a> : QuicTypes.stream_id}
  type <a href="#type-session">session</a>
  val <a href="#val-newclient">newClient</a> : QuicConn.conn * HttpLimits.limits -&gt; session
  val <a href="#val-newserver">newServer</a> : QuicConn.conn * HttpLimits.limits -&gt; session
  val <a href="#val-ensurecontrolstreams">ensureControlStreams</a> : session -&gt; unit
  val <a href="#val-onquicevent">onQuicEvent</a> : session * QuicConn.event -&gt; event list
  val <a href="#val-openrequest">openRequest</a> : session * HttpTypes.request * {<a href="#fld-openrequest.endstream">endStream</a> : bool} -&gt; QuicTypes.stream_id
  val <a href="#val-sendresponsehead">sendResponseHead</a> : session * QuicTypes.stream_id * HttpTypes.response * {<a href="#fld-sendresponsehead.endstream">endStream</a> : bool} -&gt; unit
  val <a href="#val-senddata">sendData</a> : session * QuicTypes.stream_id * Word8Vector.vector * {<a href="#fld-senddata.endstream">endStream</a> : bool} -&gt; unit
  val <a href="#val-sendtrailers">sendTrailers</a> : session * QuicTypes.stream_id * HttpTypes.headers -&gt; unit
  val <a href="#val-sendgoaway">sendGoAway</a> : session * QuicTypes.stream_id -&gt; unit
end
</pre>

### <a name="val-errnoerror"></a>`errNoError`

```sml
val errNoError : IntInf.int
```

`H3_NO_ERROR` (`0x100`): graceful closure.

### <a name="val-errgeneralprotocolerror"></a>`errGeneralProtocolError`

```sml
val errGeneralProtocolError : IntInf.int
```

`H3_GENERAL_PROTOCOL_ERROR` (`0x101`): general HTTP/3 protocol violation.

### <a name="val-errinternalerror"></a>`errInternalError`

```sml
val errInternalError : IntInf.int
```

`H3_INTERNAL_ERROR` (`0x102`): internal HTTP/3 error.

### <a name="val-errstreamcreationerror"></a>`errStreamCreationError`

```sml
val errStreamCreationError : IntInf.int
```

`H3_STREAM_CREATION_ERROR` (`0x103`): duplicate or illegal critical unidirectional stream.

### <a name="val-errclosedcriticalstream"></a>`errClosedCriticalStream`

```sml
val errClosedCriticalStream : IntInf.int
```

`H3_CLOSED_CRITICAL_STREAM` (`0x104`): peer closed control or QPACK critical stream.

### <a name="val-errframeunexpected"></a>`errFrameUnexpected`

```sml
val errFrameUnexpected : IntInf.int
```

`H3_FRAME_UNEXPECTED` (`0x105`): frame not permitted on this stream type or state.

### <a name="val-errframeerror"></a>`errFrameError`

```sml
val errFrameError : IntInf.int
```

`H3_FRAME_ERROR` (`0x106`): malformed HTTP/3 frame encoding.

### <a name="val-errexcessiveload"></a>`errExcessiveLoad`

```sml
val errExcessiveLoad : IntInf.int
```

`H3_EXCESSIVE_LOAD` (`0x107`): peer exceeded HTTP/3 load or body limits.

### <a name="val-erriderror"></a>`errIdError`

```sml
val errIdError : IntInf.int
```

`H3_ID_ERROR` (`0x108`): invalid or exceeded stream or push ID.

### <a name="val-errsettingserror"></a>`errSettingsError`

```sml
val errSettingsError : IntInf.int
```

`H3_SETTINGS_ERROR` (`0x109`): invalid or forbidden HTTP/3 `SETTINGS` parameter.

### <a name="val-errmissingsettings"></a>`errMissingSettings`

```sml
val errMissingSettings : IntInf.int
```

`H3_MISSING_SETTINGS` (`0x10a`): control stream did not begin with `SETTINGS`.

### <a name="val-errrequestrejected"></a>`errRequestRejected`

```sml
val errRequestRejected : IntInf.int
```

`H3_REQUEST_REJECTED` (`0x10b`): request rejected before application processing.

### <a name="val-errrequestcancelled"></a>`errRequestCancelled`

```sml
val errRequestCancelled : IntInf.int
```

`H3_REQUEST_CANCELLED` (`0x10c`): client cancelled request.

### <a name="val-errrequestincomplete"></a>`errRequestIncomplete`

```sml
val errRequestIncomplete : IntInf.int
```

`H3_REQUEST_INCOMPLETE` (`0x10d`): request stream terminated before complete message.

### <a name="val-errmessageerror"></a>`errMessageError`

```sml
val errMessageError : IntInf.int
```

`H3_MESSAGE_ERROR` (`0x10e`): malformed HTTP/3 message headers or pseudo-headers.

### <a name="val-errconnecterror"></a>`errConnectError`

```sml
val errConnectError : IntInf.int
```

`H3_CONNECT_ERROR` (`0x10f`): `CONNECT` tunnel error.

### <a name="val-errversionfallback"></a>`errVersionFallback`

```sml
val errVersionFallback : IntInf.int
```

`H3_VERSION_FALLBACK` (`0x110`): retry request over HTTP/1.1.

### <a name="val-errqpackdecompressionfailed"></a>`errQpackDecompressionFailed`

```sml
val errQpackDecompressionFailed : IntInf.int
```

`QPACK_DECOMPRESSION_FAILED` (`0x200`): QPACK decoding or blocked-streams limit failure.

### <a name="type-event"></a>`event`

```sml
datatype event =
    RequestHead of {
      streamId : QuicTypes.stream_id,
      method : HttpTypes.method,
      scheme : string,
      authority : string,
      target : string,
      headers : HttpTypes.headers,
      endStream : bool
    }
  | ResponseHead of {
      streamId : QuicTypes.stream_id,
      status : HttpTypes.status,
      headers : HttpTypes.headers,
      endStream : bool
    }
  | DataChunk of {streamId : QuicTypes.stream_id, data : Word8Vector.vector, endStream : bool}
  | Trailers of {streamId : QuicTypes.stream_id, headers : HttpTypes.headers}
  | StreamReset of {streamId : QuicTypes.stream_id, errorCode : IntInf.int}
  | GoAway of {streamId : QuicTypes.stream_id}
```

Events produced by the sans-I/O HTTP/3 session.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-requesthead"></a>`RequestHead` | `{ streamId : QuicTypes.stream_id, method : HttpTypes.method, scheme : string, authority : string, target : string, headers : HttpTypes.headers, endStream : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.streamid"></a>`streamId` | `QuicTypes.stream_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.method"></a>`method` | `HttpTypes.method` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.scheme"></a>`scheme` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.authority"></a>`authority` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.target"></a>`target` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.headers"></a>`headers` | `HttpTypes.headers` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-requesthead.endstream"></a>`endStream` | `bool` |  |
| <a name="con-responsehead"></a>`ResponseHead` | `{ streamId : QuicTypes.stream_id, status : HttpTypes.status, headers : HttpTypes.headers, endStream : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.streamid"></a>`streamId` | `QuicTypes.stream_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.status"></a>`status` | `HttpTypes.status` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.headers"></a>`headers` | `HttpTypes.headers` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-responsehead.endstream"></a>`endStream` | `bool` |  |
| <a name="con-datachunk"></a>`DataChunk` | `{streamId : QuicTypes.stream_id, data : Word8Vector.vector, endStream : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datachunk.streamid"></a>`streamId` | `QuicTypes.stream_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datachunk.data"></a>`data` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-datachunk.endstream"></a>`endStream` | `bool` |  |
| <a name="con-trailers"></a>`Trailers` | `{streamId : QuicTypes.stream_id, headers : HttpTypes.headers}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-trailers.streamid"></a>`streamId` | `QuicTypes.stream_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-trailers.headers"></a>`headers` | `HttpTypes.headers` |  |
| <a name="con-streamreset"></a>`StreamReset` | `{streamId : QuicTypes.stream_id, errorCode : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamreset.streamid"></a>`streamId` | `QuicTypes.stream_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-streamreset.errorcode"></a>`errorCode` | `IntInf.int` |  |
| <a name="con-goaway"></a>`GoAway` | `{streamId : QuicTypes.stream_id}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-goaway.streamid"></a>`streamId` | `QuicTypes.stream_id` |  |

### <a name="type-session"></a>`session`

```sml
type session
```

Mutable sans-I/O HTTP/3 session layered over a [`QuicConn.conn`](../../quic/sig/QUIC_CONN.md#type-conn).

### <a name="val-newclient"></a>`newClient`

```sml
val newClient : QuicConn.conn * HttpLimits.limits -> session
```

`newClient (qconn, limits)` initializes an HTTP/3 client session over `qconn`, opening Control and QPACK streams once established.

### <a name="val-newserver"></a>`newServer`

```sml
val newServer : QuicConn.conn * HttpLimits.limits -> session
```

`newServer (qconn, limits)` initializes an HTTP/3 server session over `qconn`.

### <a name="val-ensurecontrolstreams"></a>`ensureControlStreams`

```sml
val ensureControlStreams : session -> unit
```

`ensureControlStreams sess` ensures local Control, QPACK Encoder, and QPACK Decoder unidirectional streams have been opened and `SETTINGS` queued.

### <a name="val-onquicevent"></a>`onQuicEvent`

```sml
val onQuicEvent : session * QuicConn.event -> event list
```

`onQuicEvent (sess, ev)` feeds a [`QuicConn.event`](../../quic/sig/QUIC_CONN.md#type-event) into `sess`, reading QUIC stream data and returning decoded HTTP/3 events.

### <a name="val-openrequest"></a>`openRequest`

```sml
val openRequest : session * HttpTypes.request * {endStream : bool} -> QuicTypes.stream_id
```

`openRequest (sess, req, {endStream})` allocates a QUIC bidirectional stream and writes the HTTP/3 `HEADERS` frame, returning the stream ID.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openrequest.endstream"></a>`endStream` | `bool` |  |

### <a name="val-sendresponsehead"></a>`sendResponseHead`

```sml
val sendResponseHead : session * QuicTypes.stream_id * HttpTypes.response * {endStream : bool} -> unit
```

`sendResponseHead (sess, streamId, resp, {endStream})` writes an HTTP/3 `HEADERS` frame on `streamId`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sendresponsehead.endstream"></a>`endStream` | `bool` |  |

### <a name="val-senddata"></a>`sendData`

```sml
val sendData : session * QuicTypes.stream_id * Word8Vector.vector * {endStream : bool} -> unit
```

`sendData (sess, streamId, data, {endStream})` writes an HTTP/3 `DATA` frame (or `FIN`) on `streamId`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-senddata.endstream"></a>`endStream` | `bool` |  |

### <a name="val-sendtrailers"></a>`sendTrailers`

```sml
val sendTrailers : session * QuicTypes.stream_id * HttpTypes.headers -> unit
```

`sendTrailers (sess, streamId, trailers)` writes trailing HTTP/3 `HEADERS` with `FIN` on `streamId`.

### <a name="val-sendgoaway"></a>`sendGoAway`

```sml
val sendGoAway : session * QuicTypes.stream_id -> unit
```

`sendGoAway (sess, lastStreamId)` sends an HTTP/3 `GOAWAY` frame on the local control stream.

## See also

[`HTTP_QPACK`](../sig/HTTP_QPACK.md), `QUIC_CONN`, [`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md), [`HTTP_SERVER`](../sig/HTTP_SERVER.md)

---

<sub>Generated by runedoc from lib/http/http3\_sig.sml; do not edit.</sub>
