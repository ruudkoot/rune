# signature HTTP1

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP1**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/http/http1\_sig.sml](../../../../lib/http/http1_sig.sml) |

## Synopsis

```sml
signature HTTP1
structure Http1 :> HTTP1
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Http1`](../str/Http1.md) | Http1: Pure sans-I/O RFC 9112 HTTP/1.1 incremental parser and wire serializer with strict request-smuggling defenses and 1-byte chunk invariance (docs/plans/lib/http.md, M5). | [lib/http/http1.sml](../../../../lib/http/http1.sml) |

Pure sans-I/O RFC 9112 HTTP/1.1 incremental parser and wire serializer with
strict request-smuggling defenses (`CL+TE`, conflicting `Content-Length`,
`obs-fold`, bare LF/CR, space before `:`) and 1-byte chunk invariance.

## Interface

<pre>
signature HTTP1 =
sig
  type <a href="#type-request_head">request_head</a> = {
    <a href="#fld-request_head.method">method</a> : HttpTypes.method,
    <a href="#fld-request_head.target">target</a> : string,
    <a href="#fld-request_head.version">version</a> : HttpTypes.version,
    <a href="#fld-request_head.headers">headers</a> : HttpTypes.headers,
    <a href="#fld-request_head.keepalive">keepAlive</a> : bool
  }
  type <a href="#type-response_head">response_head</a> = {
    <a href="#fld-response_head.version">version</a> : HttpTypes.version,
    <a href="#fld-response_head.status">status</a> : HttpTypes.status,
    <a href="#fld-response_head.reason">reason</a> : string,
    <a href="#fld-response_head.headers">headers</a> : HttpTypes.headers,
    <a href="#fld-response_head.keepalive">keepAlive</a> : bool
  }
  datatype 'h <a href="#type-event">event</a> =
      <a href="#con-head">Head</a> of 'h
    | <a href="#con-bodychunk">BodyChunk</a> of Word8Vector.vector
    | <a href="#con-trailers">Trailers</a> of HttpTypes.headers
    | <a href="#con-messagedone">MessageDone</a>
  type <a href="#type-request_parser">request_parser</a>
  type <a href="#type-response_parser">response_parser</a>
  val <a href="#val-newrequestparser">newRequestParser</a> : HttpLimits.limits -&gt; request_parser
  val <a href="#val-feedrequest">feedRequest</a> : request_parser * Word8VectorSlice.slice -&gt; request_head event list
  val <a href="#val-newresponseparser">newResponseParser</a> : HttpLimits.limits * {<a href="#fld-newresponseparser.requestmethod">requestMethod</a> : HttpTypes.method} -&gt; response_parser
  val <a href="#val-feedresponse">feedResponse</a> : response_parser * Word8VectorSlice.slice -&gt; response_head event list
  val <a href="#val-eofresponse">eofResponse</a> : response_parser -&gt; response_head event list
  val <a href="#val-serializerequesthead">serializeRequestHead</a> : HttpTypes.request -&gt; Word8Vector.vector
  val <a href="#val-serializeresponsehead">serializeResponseHead</a> : HttpTypes.response -&gt; Word8Vector.vector
  val <a href="#val-encodechunk">encodeChunk</a> : Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-finalchunk">finalChunk</a> : HttpTypes.headers option -&gt; Word8Vector.vector
end
</pre>

### <a name="type-request_head"></a>`request_head`

```sml
type request_head = {
  method : HttpTypes.method,
  target : string,
  version : HttpTypes.version,
  headers : HttpTypes.headers,
  keepAlive : bool
}
```

Parsed HTTP/1.x request head.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-request_head.method"></a>`method` | `HttpTypes.method` |  |
| <a name="fld-request_head.target"></a>`target` | `string` |  |
| <a name="fld-request_head.version"></a>`version` | `HttpTypes.version` |  |
| <a name="fld-request_head.headers"></a>`headers` | `HttpTypes.headers` |  |
| <a name="fld-request_head.keepalive"></a>`keepAlive` | `bool` |  |

### <a name="type-response_head"></a>`response_head`

```sml
type response_head = {
  version : HttpTypes.version,
  status : HttpTypes.status,
  reason : string,
  headers : HttpTypes.headers,
  keepAlive : bool
}
```

Parsed HTTP/1.x response head.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-response_head.version"></a>`version` | `HttpTypes.version` |  |
| <a name="fld-response_head.status"></a>`status` | `HttpTypes.status` |  |
| <a name="fld-response_head.reason"></a>`reason` | `string` |  |
| <a name="fld-response_head.headers"></a>`headers` | `HttpTypes.headers` |  |
| <a name="fld-response_head.keepalive"></a>`keepAlive` | `bool` |  |

### <a name="type-event"></a>`event`

```sml
datatype 'h event =
    Head of 'h
  | BodyChunk of Word8Vector.vector
  | Trailers of HttpTypes.headers
  | MessageDone
```

Incremental events produced by [`feedRequest`](#val-feedrequest) and [`feedResponse`](#val-feedresponse).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-head"></a>`Head` | `'h` |  |
| <a name="con-bodychunk"></a>`BodyChunk` | `Word8Vector.vector` |  |
| <a name="con-trailers"></a>`Trailers` | `HttpTypes.headers` |  |
| <a name="con-messagedone"></a>`MessageDone` |  |  |

### <a name="type-request_parser"></a>`request_parser`

```sml
type request_parser
```

Stateful incremental HTTP/1.1 request parser (reusable across keep-alive requests).

### <a name="type-response_parser"></a>`response_parser`

```sml
type response_parser
```

Stateful incremental HTTP/1.1 response parser (reusable across keep-alive responses).

### <a name="val-newrequestparser"></a>`newRequestParser`

```sml
val newRequestParser : HttpLimits.limits -> request_parser
```

`newRequestParser limits` allocates a sans-I/O HTTP/1.1 request parser enforcing `limits`.

### <a name="val-feedrequest"></a>`feedRequest`

```sml
val feedRequest : request_parser * Word8VectorSlice.slice -> request_head event list
```

`feedRequest (p, slice)` feeds arbitrary incoming bytes into `p` (1-byte chunk invariant) and returns parsed events.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`RequestSmuggling`, `InvalidHeader`, `InvalidFraming`, `LimitExceeded`) on wire violations.

### <a name="val-newresponseparser"></a>`newResponseParser`

```sml
val newResponseParser : HttpLimits.limits * {requestMethod : HttpTypes.method} -> response_parser
```

`newResponseParser (limits, {requestMethod})` allocates a sans-I/O HTTP/1.1 response parser knowing `requestMethod` (e.g. `HEAD` has no response body).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newresponseparser.requestmethod"></a>`requestMethod` | `HttpTypes.method` |  |

### <a name="val-feedresponse"></a>`feedResponse`

```sml
val feedResponse : response_parser * Word8VectorSlice.slice -> response_head event list
```

`feedResponse (p, slice)` feeds incoming response bytes into `p` and returns parsed events.

### <a name="val-eofresponse"></a>`eofResponse`

```sml
val eofResponse : response_parser -> response_head event list
```

`eofResponse p` signals transport EOF to `p` (completing close-delimited responses or raising `UnexpectedEof` if truncated).

### <a name="val-serializerequesthead"></a>`serializeRequestHead`

```sml
val serializeRequestHead : HttpTypes.request -> Word8Vector.vector
```

`serializeRequestHead req` formats an RFC 9112 request line + headers (injecting `Host` if absent and framing `Content-Length` or `Transfer-Encoding: chunked`).

### <a name="val-serializeresponsehead"></a>`serializeResponseHead`

```sml
val serializeResponseHead : HttpTypes.response -> Word8Vector.vector
```

`serializeResponseHead resp` formats an RFC 9112 status line + headers.

### <a name="val-encodechunk"></a>`encodeChunk`

```sml
val encodeChunk : Word8Vector.vector -> Word8Vector.vector
```

`encodeChunk bytes` encodes a single RFC 9112 chunked transfer-coding chunk (`<hex>\r\n<data>\r\n`).

### <a name="val-finalchunk"></a>`finalChunk`

```sml
val finalChunk : HttpTypes.headers option -> Word8Vector.vector
```

`finalChunk trailersOpt` encodes the terminating `0\r\n` chunk with optional trailer fields and final `\r\n`.

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md), [`HTTP_CLIENT`](../sig/HTTP_CLIENT.md), [`HTTP_SERVER`](../sig/HTTP_SERVER.md)

---

<sub>Generated by runedoc from lib/http/http1\_sig.sml; do not edit.</sub>
