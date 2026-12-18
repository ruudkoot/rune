# signature HTTP_BODY

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_BODY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_body\_sig.sml](../../../../lib/http/http_body_sig.sml) |

## Synopsis

```sml
signature HTTP_BODY
structure HttpBody :> HTTP_BODY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpBody`](../str/HttpBody.md) | HttpBody: Content-Encoding (gzip/deflate/br/zstd), URL form/query, multipart, Server-Sent Events, Basic/Bearer Auth, RFC 9110 preconditions, and Range slicing (docs/plans/lib/http.md, M4). | [lib/http/http\_body.sml](../../../../lib/http/http_body.sml) |

HTTP content-coding (`gzip`, `deflate`, `br`, `zstd`), URL query and
`application/x-www-form-urlencoded` codecs, `multipart/form-data`,
Server-Sent Events (`text/event-stream`), HTTP `Basic`/`Bearer` auth
helpers, RFC 9110 conditional preconditions, and `Range` slicing.

## Contents

[Content-Encoding (\`gzip\`, \`deflate\`, \`br\`, \`zstd\`)](#content-encoding-gzip-deflate-br-zstd) &middot;
[URL Query &amp; \`application/x-www-form-urlencoded\`](#url-query--applicationx-www-form-urlencoded) &middot;
[\`multipart/form-data\` (RFC 7578)](#multipartform-data-rfc-7578) &middot;
[Server-Sent Events (\`text/event-stream\`)](#server-sent-events-textevent-stream) &middot;
[HTTP Authentication Helpers](#http-authentication-helpers) &middot;
[RFC 9110 Preconditions &amp; Byte-Range Slicing](#rfc-9110-preconditions--byte-range-slicing)

## Interface

<pre>
signature HTTP_BODY =
sig
  datatype <a href="#type-content_encoding">content_encoding</a> = <a href="#con-identity">Identity</a> | <a href="#con-gzip">Gzip</a> | <a href="#con-deflate">Deflate</a> | <a href="#con-br">Br</a> | <a href="#con-zstd">Zstd</a>
  type <a href="#type-multipart_part">multipart_part</a> = {
    <a href="#fld-multipart_part.name">name</a> : string,
    <a href="#fld-multipart_part.filename">filename</a> : string option,
    <a href="#fld-multipart_part.contenttype">contentType</a> : string option,
    <a href="#fld-multipart_part.headers">headers</a> : HttpTypes.headers,
    <a href="#fld-multipart_part.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-sse_event">sse_event</a> = {
    <a href="#fld-sse_event.eventtype">eventType</a> : string option,
    <a href="#fld-sse_event.data">data</a> : string,
    <a href="#fld-sse_event.id">id</a> : string option,
    <a href="#fld-sse_event.retryms">retryMs</a> : int option
  }
  type <a href="#type-sse_reader">sse_reader</a>
  datatype <a href="#type-precondition_result">precondition_result</a> =
      <a href="#con-proceed">Proceed</a>
    | <a href="#con-notmodified304">NotModified304</a>
    | <a href="#con-preconditionfailed412">PreconditionFailed412</a>
  val <a href="#val-encodingtostring">encodingToString</a> : content_encoding -&gt; string
  val <a href="#val-encodingfromstring">encodingFromString</a> : string -&gt; content_encoding option
  val <a href="#val-negotiateencoding">negotiateEncoding</a> : string -&gt; content_encoding
  val <a href="#val-compressbytes">compressBytes</a> : content_encoding * Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decompressbytes">decompressBytes</a> : {<a href="#fld-decompressbytes.encoding">encoding</a> : content_encoding, <a href="#fld-decompressbytes.maxbytes">maxBytes</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodebodystream">decodeBodyStream</a> : {<a href="#fld-decodebodystream.encoding">encoding</a> : content_encoding, <a href="#fld-decodebodystream.maxbytes">maxBytes</a> : int} -&gt; HttpTypes.body -&gt; HttpTypes.body
  val <a href="#val-parsequery">parseQuery</a> : string -&gt; (string * string) list
  val <a href="#val-encodequery">encodeQuery</a> : (string * string) list -&gt; string
  val <a href="#val-encodemultipart">encodeMultipart</a> : {<a href="#fld-encodemultipart.boundary">boundary</a> : string, <a href="#fld-encodemultipart.parts">parts</a> : multipart_part list} -&gt; Word8Vector.vector
  val <a href="#val-parsemultipart">parseMultipart</a> : {<a href="#fld-parsemultipart.boundary">boundary</a> : string, <a href="#fld-parsemultipart.body">body</a> : Word8Vector.vector, <a href="#fld-parsemultipart.maxparts">maxParts</a> : int} -&gt; multipart_part list
  val <a href="#val-extractboundary">extractBoundary</a> : string -&gt; string option
  val <a href="#val-formatsseevent">formatSseEvent</a> : sse_event -&gt; string
  val <a href="#val-newssereader">newSseReader</a> : unit -&gt; sse_reader
  val <a href="#val-feedsse">feedSse</a> : sse_reader * string -&gt; sse_event list
  val <a href="#val-basicauthheader">basicAuthHeader</a> : {<a href="#fld-basicauthheader.user">user</a> : string, <a href="#fld-basicauthheader.password">password</a> : string} -&gt; string
  val <a href="#val-parsebasicauth">parseBasicAuth</a> : string -&gt; {<a href="#fld-parsebasicauth.user">user</a> : string, <a href="#fld-parsebasicauth.password">password</a> : string} option
  val <a href="#val-bearerauthheader">bearerAuthHeader</a> : string -&gt; string
  val <a href="#val-parsebearerauth">parseBearerAuth</a> : string -&gt; string option
  val <a href="#val-checkpreconditions">checkPreconditions</a> : {
    <a href="#fld-checkpreconditions.method">method</a> : HttpTypes.method,
    <a href="#fld-checkpreconditions.headers">headers</a> : HttpTypes.headers,
    <a href="#fld-checkpreconditions.etag">etag</a> : string option,
    <a href="#fld-checkpreconditions.lastmodified">lastModified</a> : DateTime.instant option
  } -&gt; precondition_result
  val <a href="#val-applybyterange">applyByteRange</a> : {<a href="#fld-applybyterange.rangeheader">rangeHeader</a> : string, <a href="#fld-applybyterange.totallength">totalLength</a> : IntInf.int} -&gt; (IntInf.int * IntInf.int) option
end
</pre>

### <a name="type-content_encoding"></a>`content_encoding`

```sml
datatype content_encoding = Identity | Gzip | Deflate | Br | Zstd
```

Supported HTTP `Content-Encoding` algorithms (RFC 9110 / RFC 7932 / RFC 8878).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-identity"></a>`Identity` |  |  |
| <a name="con-gzip"></a>`Gzip` |  |  |
| <a name="con-deflate"></a>`Deflate` |  |  |
| <a name="con-br"></a>`Br` |  |  |
| <a name="con-zstd"></a>`Zstd` |  |  |

### <a name="type-multipart_part"></a>`multipart_part`

```sml
type multipart_part = {
  name : string,
  filename : string option,
  contentType : string option,
  headers : HttpTypes.headers,
  data : Word8Vector.vector
}
```

Parsed or constructed `multipart/form-data` part.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multipart_part.name"></a>`name` | `string` |  |
| <a name="fld-multipart_part.filename"></a>`filename` | `string option` |  |
| <a name="fld-multipart_part.contenttype"></a>`contentType` | `string option` |  |
| <a name="fld-multipart_part.headers"></a>`headers` | `HttpTypes.headers` |  |
| <a name="fld-multipart_part.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-sse_event"></a>`sse_event`

```sml
type sse_event = {
  eventType : string option,
  data : string,
  id : string option,
  retryMs : int option
}
```

Server-Sent Event (`text/event-stream`) record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sse_event.eventtype"></a>`eventType` | `string option` |  |
| <a name="fld-sse_event.data"></a>`data` | `string` |  |
| <a name="fld-sse_event.id"></a>`id` | `string option` |  |
| <a name="fld-sse_event.retryms"></a>`retryMs` | `int option` |  |

### <a name="type-sse_reader"></a>`sse_reader`

```sml
type sse_reader
```

Incremental Server-Sent Events parser state.

### <a name="type-precondition_result"></a>`precondition_result`

```sml
datatype precondition_result =
    Proceed
  | NotModified304
  | PreconditionFailed412
```

RFC 9110 conditional request evaluation outcome.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-proceed"></a>`Proceed` |  |  |
| <a name="con-notmodified304"></a>`NotModified304` |  |  |
| <a name="con-preconditionfailed412"></a>`PreconditionFailed412` |  |  |

## Content-Encoding (\`gzip\`, \`deflate\`, \`br\`, \`zstd\`)

### <a name="val-encodingtostring"></a>`encodingToString`

```sml
val encodingToString : content_encoding -> string
```

`encodingToString enc` returns the canonical HTTP token (`"identity"`, `"gzip"`, `"deflate"`, `"br"`, `"zstd"`).

**Example** `HttpBody.encodingToString HttpBody.Br = "br"`

### <a name="val-encodingfromstring"></a>`encodingFromString`

```sml
val encodingFromString : string -> content_encoding option
```

`encodingFromString s` parses an HTTP `Content-Encoding` token case-insensitively (`"x-gzip"` maps to [`Gzip`](#con-gzip)).

### <a name="val-negotiateencoding"></a>`negotiateEncoding`

```sml
val negotiateEncoding : string -> content_encoding
```

`negotiateEncoding acceptEncoding` picks the highest-priority mutually supported encoding from an `Accept-Encoding` header.

### <a name="val-compressbytes"></a>`compressBytes`

```sml
val compressBytes : content_encoding * Word8Vector.vector -> Word8Vector.vector
```

`compressBytes (enc, data)` compresses `data` with `enc`.

### <a name="val-decompressbytes"></a>`decompressBytes`

```sml
val decompressBytes : {encoding : content_encoding, maxBytes : int} -> Word8Vector.vector -> Word8Vector.vector
```

`decompressBytes {encoding, maxBytes} data` decompresses `data` under strict output and window bomb caps.

For [`Deflate`](#con-deflate), decodes RFC 1950 ZLIB with raw RFC 1951 fallback.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`LimitExceeded` or `DecompressionError`) on bomb cap breach or corrupt input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompressbytes.encoding"></a>`encoding` | `content_encoding` |  |
| <a name="fld-decompressbytes.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-decodebodystream"></a>`decodeBodyStream`

```sml
val decodeBodyStream : {encoding : content_encoding, maxBytes : int} -> HttpTypes.body -> HttpTypes.body
```

`decodeBodyStream {encoding, maxBytes} body` wraps `body` in a constant-memory streaming decoder enforcing `maxBytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodebodystream.encoding"></a>`encoding` | `content_encoding` |  |
| <a name="fld-decodebodystream.maxbytes"></a>`maxBytes` | `int` |  |

## URL Query &amp; \`application/x-www-form-urlencoded\`

### <a name="val-parsequery"></a>`parseQuery`

```sml
val parseQuery : string -> (string * string) list
```

`parseQuery s` decodes a URL query or `application/x-www-form-urlencoded` string (`+` \-\> space, `%XX` hex decode).

**Example** `HttpBody.parseQuery "a=1&b=hello+world%21" = [("a", "1"), ("b", "hello world!")]`

### <a name="val-encodequery"></a>`encodeQuery`

```sml
val encodeQuery : (string * string) list -> string
```

`encodeQuery pairs` encodes `(key, value)` pairs as `application/x-www-form-urlencoded`.

**Example** `HttpBody.encodeQuery [("k", "a b")] = "k=a%20b"`

## \`multipart/form-data\` (RFC 7578)

### <a name="val-encodemultipart"></a>`encodeMultipart`

```sml
val encodeMultipart : {boundary : string, parts : multipart_part list} -> Word8Vector.vector
```

`encodeMultipart {boundary, parts}` serializes `parts` into a `multipart/form-data` payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodemultipart.boundary"></a>`boundary` | `string` |  |
| <a name="fld-encodemultipart.parts"></a>`parts` | `multipart_part list` |  |

### <a name="val-parsemultipart"></a>`parseMultipart`

```sml
val parseMultipart : {boundary : string, body : Word8Vector.vector, maxParts : int} -> multipart_part list
```

`parseMultipart {boundary, body, maxParts}` parses a `multipart/form-data` payload enforcing `maxParts`.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`InvalidFraming` or `LimitExceeded`) on malformed boundaries or excess parts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsemultipart.boundary"></a>`boundary` | `string` |  |
| <a name="fld-parsemultipart.body"></a>`body` | `Word8Vector.vector` |  |
| <a name="fld-parsemultipart.maxparts"></a>`maxParts` | `int` |  |

### <a name="val-extractboundary"></a>`extractBoundary`

```sml
val extractBoundary : string -> string option
```

`extractBoundary contentType` extracts the `boundary=...` parameter from a `multipart/*` `Content-Type` header.

## Server-Sent Events (\`text/event-stream\`)

### <a name="val-formatsseevent"></a>`formatSseEvent`

```sml
val formatSseEvent : sse_event -> string
```

`formatSseEvent ev` serializes `ev` into RFC/WHATWG `text/event-stream` wire lines ending with `\n\n`.

### <a name="val-newssereader"></a>`newSseReader`

```sml
val newSseReader : unit -> sse_reader
```

`newSseReader ()` creates a stateful incremental SSE stream parser.

### <a name="val-feedsse"></a>`feedSse`

```sml
val feedSse : sse_reader * string -> sse_event list
```

`feedSse (r, chunk)` feeds UTF-8 bytes into `r` and returns all complete [`sse_event`](#type-sse_event)s delimited so far.

## HTTP Authentication Helpers

### <a name="val-basicauthheader"></a>`basicAuthHeader`

```sml
val basicAuthHeader : {user : string, password : string} -> string
```

`basicAuthHeader {user, password}` builds `"Basic <base64>"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-basicauthheader.user"></a>`user` | `string` |  |
| <a name="fld-basicauthheader.password"></a>`password` | `string` |  |

### <a name="val-parsebasicauth"></a>`parseBasicAuth`

```sml
val parseBasicAuth : string -> {user : string, password : string} option
```

`parseBasicAuth headerVal` decodes a `"Basic ..."` `Authorization` header into `{user, password}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsebasicauth.user"></a>`user` | `string` |  |
| <a name="fld-parsebasicauth.password"></a>`password` | `string` |  |

### <a name="val-bearerauthheader"></a>`bearerAuthHeader`

```sml
val bearerAuthHeader : string -> string
```

`bearerAuthHeader token` builds `"Bearer " ^ token`.

### <a name="val-parsebearerauth"></a>`parseBearerAuth`

```sml
val parseBearerAuth : string -> string option
```

`parseBearerAuth headerVal` extracts the token from a `"Bearer ..."` `Authorization` header.

## RFC 9110 Preconditions &amp; Byte-Range Slicing

### <a name="val-checkpreconditions"></a>`checkPreconditions`

```sml
val checkPreconditions : {
  method : HttpTypes.method,
  headers : HttpTypes.headers,
  etag : string option,
  lastModified : DateTime.instant option
} -> precondition_result
```

`checkPreconditions spec` evaluates `If-Match`, `If-Unmodified-Since`, `If-None-Match`, and `If-Modified-Since` per RFC 9110 section 13.2.2.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkpreconditions.method"></a>`method` | `HttpTypes.method` |  |
| <a name="fld-checkpreconditions.headers"></a>`headers` | `HttpTypes.headers` |  |
| <a name="fld-checkpreconditions.etag"></a>`etag` | `string option` |  |
| <a name="fld-checkpreconditions.lastmodified"></a>`lastModified` | `DateTime.instant option` |  |

### <a name="val-applybyterange"></a>`applyByteRange`

```sml
val applyByteRange : {rangeHeader : string, totalLength : IntInf.int} -> (IntInf.int * IntInf.int) option
```

`applyByteRange {rangeHeader, totalLength}` resolves the first single byte range against `totalLength`, returning `SOME (start, endIncl)` or [`NONE`](../../net/sig/NET_DEADLINE.md#val-never).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applybyterange.rangeheader"></a>`rangeHeader` | `string` |  |
| <a name="fld-applybyterange.totallength"></a>`totalLength` | `IntInf.int` |  |

## See also

[`HTTP_TYPES`](../sig/HTTP_TYPES.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md)

---

<sub>Generated by runedoc from lib/http/http\_body\_sig.sml; do not edit.</sub>
