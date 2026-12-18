# signature HTTP_TYPES

[HTTP](../README.md) &rsaquo; Networking and protocols &rsaquo; **HTTP_TYPES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 78 of 78 entries documented |
| Tests | not listed |
| Source | [lib/http/http\_types\_sig.sml](../../../../lib/http/http_types_sig.sml) |

## Synopsis

```sml
signature HTTP_TYPES
structure HttpTypes :> HTTP_TYPES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HttpTypes`](../str/HttpTypes.md) | HttpTypes: Unified HTTP/1.1, HTTP/2, and HTTP/3 request, response, validated headers, streaming bodies, and RFC 9110 structured header helpers (docs/plans/lib/http.md, M4). | [lib/http/http\_types.sml](../../../../lib/http/http_types.sml) |

Unified HTTP/1.1, HTTP/2, and HTTP/3 request, response, status, method,
RFC 9110 validated headers, streaming bodies, and structured header helpers.

## Contents

[Version, Method, and Status Helpers](#version-method-and-status-helpers) &middot;
[RFC 9110 Validated Headers](#rfc-9110-validated-headers) &middot;
[Structured Header Helpers](#structured-header-helpers) &middot;
[Request, Response, and Bounded Body Helpers](#request-response-and-bounded-body-helpers)

## Interface

<pre>
signature HTTP_TYPES =
sig
  datatype <a href="#type-version">version</a> = <a href="#con-http10">Http10</a> | <a href="#con-http11">Http11</a> | <a href="#con-http2">Http2</a> | <a href="#con-http3">Http3</a>
  datatype <a href="#type-method">method</a> =
      <a href="#con-get">Get</a> | <a href="#con-head">Head</a> | <a href="#con-post">Post</a> | <a href="#con-put">Put</a> | <a href="#con-delete">Delete</a> | <a href="#con-connect">Connect</a> | <a href="#con-options">Options</a> | <a href="#con-trace">Trace</a> | <a href="#con-patch">Patch</a>
    | <a href="#con-custommethod">CustomMethod</a> of string
  type <a href="#type-status">status</a> = int
  type <a href="#type-headers">headers</a>
  datatype <a href="#type-body">body</a> =
      <a href="#con-empty">Empty</a>
    | <a href="#con-bytes">Bytes</a> of Word8Vector.vector
    | <a href="#con-stream">Stream</a> of {
        <a href="#fld-stream.length">length</a> : IntInf.int option,
        <a href="#fld-stream.read">read</a> : int -&gt; Word8Vector.vector,
        <a href="#fld-stream.close">close</a> : unit -&gt; unit
      }
  type <a href="#type-request">request</a> = {
    <a href="#fld-request.version">version</a> : version,
    <a href="#fld-request.method">method</a> : method,
    <a href="#fld-request.scheme">scheme</a> : string,
    <a href="#fld-request.authority">authority</a> : string,
    <a href="#fld-request.target">target</a> : string,
    <a href="#fld-request.headers">headers</a> : headers,
    <a href="#fld-request.body">body</a> : body,
    <a href="#fld-request.trailers">trailers</a> : headers option ref,
    <a href="#fld-request.remoteaddr">remoteAddr</a> : SockAddr.t option,
    <a href="#fld-request.tlsinfo">tlsInfo</a> : TlsTypes.connection_info option
  }
  type <a href="#type-response">response</a> = {
    <a href="#fld-response.version">version</a> : version,
    <a href="#fld-response.status">status</a> : status,
    <a href="#fld-response.reason">reason</a> : string,
    <a href="#fld-response.headers">headers</a> : headers,
    <a href="#fld-response.body">body</a> : body,
    <a href="#fld-response.trailers">trailers</a> : headers option ref
  }
  type <a href="#type-alt_svc">alt_svc</a> = {
    <a href="#fld-alt_svc.protocol">protocol</a> : string,
    <a href="#fld-alt_svc.host">host</a> : string option,
    <a href="#fld-alt_svc.port">port</a> : int,
    <a href="#fld-alt_svc.maxagesec">maxAgeSec</a> : int
  }
  datatype <a href="#type-byte_range">byte_range</a> =
      <a href="#con-rangespan">RangeSpan</a> of IntInf.int * IntInf.int
    | <a href="#con-rangefrom">RangeFrom</a> of IntInf.int
    | <a href="#con-rangesuffix">RangeSuffix</a> of IntInf.int
  val <a href="#val-versiontostring">versionToString</a> : version -&gt; string
  val <a href="#val-methodtostring">methodToString</a> : method -&gt; string
  val <a href="#val-methodfromstring">methodFromString</a> : string -&gt; method
  val <a href="#val-issafemethod">isSafeMethod</a> : method -&gt; bool
  val <a href="#val-isidempotentmethod">isIdempotentMethod</a> : method -&gt; bool
  val <a href="#val-reasonphrase">reasonPhrase</a> : status -&gt; string
  val <a href="#val-statusswitchingprotocols">statusSwitchingProtocols</a> : status
  val <a href="#val-statusok">statusOk</a> : status
  val <a href="#val-statuscreated">statusCreated</a> : status
  val <a href="#val-statusnocontent">statusNoContent</a> : status
  val <a href="#val-statuspartialcontent">statusPartialContent</a> : status
  val <a href="#val-statusmovedpermanently">statusMovedPermanently</a> : status
  val <a href="#val-statusfound">statusFound</a> : status
  val <a href="#val-statusseeother">statusSeeOther</a> : status
  val <a href="#val-statusnotmodified">statusNotModified</a> : status
  val <a href="#val-statustemporaryredirect">statusTemporaryRedirect</a> : status
  val <a href="#val-statuspermanentredirect">statusPermanentRedirect</a> : status
  val <a href="#val-statusbadrequest">statusBadRequest</a> : status
  val <a href="#val-statusunauthorized">statusUnauthorized</a> : status
  val <a href="#val-statusforbidden">statusForbidden</a> : status
  val <a href="#val-statusnotfound">statusNotFound</a> : status
  val <a href="#val-statusmethodnotallowed">statusMethodNotAllowed</a> : status
  val <a href="#val-statusrequesttimeout">statusRequestTimeout</a> : status
  val <a href="#val-statusconflict">statusConflict</a> : status
  val <a href="#val-statusgone">statusGone</a> : status
  val <a href="#val-statuslengthrequired">statusLengthRequired</a> : status
  val <a href="#val-statuspreconditionfailed">statusPreconditionFailed</a> : status
  val <a href="#val-statuspayloadtoolarge">statusPayloadTooLarge</a> : status
  val <a href="#val-statusuritoolong">statusUriTooLong</a> : status
  val <a href="#val-statusunsupportedmediatype">statusUnsupportedMediaType</a> : status
  val <a href="#val-statusrangenotsatisfiable">statusRangeNotSatisfiable</a> : status
  val <a href="#val-statustoomanyrequests">statusTooManyRequests</a> : status
  val <a href="#val-statusrequestheaderfieldstoolarge">statusRequestHeaderFieldsTooLarge</a> : status
  val <a href="#val-statusinternalservererror">statusInternalServerError</a> : status
  val <a href="#val-statusnotimplemented">statusNotImplemented</a> : status
  val <a href="#val-statusbadgateway">statusBadGateway</a> : status
  val <a href="#val-statusserviceunavailable">statusServiceUnavailable</a> : status
  val <a href="#val-statusgatewaytimeout">statusGatewayTimeout</a> : status
  val <a href="#val-statushttpversionnotsupported">statusHttpVersionNotSupported</a> : status
  val <a href="#val-isvalidfieldname">isValidFieldName</a> : string -&gt; bool
  val <a href="#val-isvalidfieldvalue">isValidFieldValue</a> : string -&gt; bool
  val <a href="#val-emptyheaders">emptyHeaders</a> : headers
  val <a href="#val-headersfromlist">headersFromList</a> : (string * string) list -&gt; headers
  val <a href="#val-headerstolist">headersToList</a> : headers -&gt; (string * string) list
  val <a href="#val-getheader">getHeader</a> : headers * string -&gt; string option
  val <a href="#val-getallheaders">getAllHeaders</a> : headers * string -&gt; string list
  val <a href="#val-hasheader">hasHeader</a> : headers * string -&gt; bool
  val <a href="#val-setheader">setHeader</a> : headers * string * string -&gt; headers
  val <a href="#val-addheader">addHeader</a> : headers * string * string -&gt; headers
  val <a href="#val-removeheader">removeHeader</a> : headers * string -&gt; headers
  val <a href="#val-mergeheaders">mergeHeaders</a> : headers * headers -&gt; headers
  val <a href="#val-parseaccept">parseAccept</a> : string -&gt; (string * int) list
  val <a href="#val-parsebyterange">parseByteRange</a> : string -&gt; byte_range list option
  val <a href="#val-parsealtsvc">parseAltSvc</a> : string -&gt; alt_svc list
  val <a href="#val-formataltsvc">formatAltSvc</a> : alt_svc -&gt; string
  val <a href="#val-parsecachecontrol">parseCacheControl</a> : string -&gt; (string * string option) list
  val <a href="#val-etagmatches">etagMatches</a> : {<a href="#fld-etagmatches.strong">strong</a> : bool, <a href="#fld-etagmatches.a">a</a> : string, <a href="#fld-etagmatches.b">b</a> : string} -&gt; bool
  val <a href="#val-makerequest">makeRequest</a> : {<a href="#fld-makerequest.method">method</a> : method, <a href="#fld-makerequest.url">url</a> : string, <a href="#fld-makerequest.headers">headers</a> : headers, <a href="#fld-makerequest.body">body</a> : body} -&gt; request
  val <a href="#val-makeresponse">makeResponse</a> : {<a href="#fld-makeresponse.status">status</a> : status, <a href="#fld-makeresponse.headers">headers</a> : headers, <a href="#fld-makeresponse.body">body</a> : body} -&gt; response
  val <a href="#val-textbody">textBody</a> : string -&gt; body
  val <a href="#val-jsonbody">jsonBody</a> : Json.value -&gt; body
  val <a href="#val-textresponse">textResponse</a> : status * string -&gt; response
  val <a href="#val-jsonresponse">jsonResponse</a> : status * Json.value -&gt; response
  val <a href="#val-bytesresponse">bytesResponse</a> : status * string * Word8Vector.vector -&gt; response
  val <a href="#val-bodylength">bodyLength</a> : body -&gt; IntInf.int option
  val <a href="#val-readbodybytes">readBodyBytes</a> : {<a href="#fld-readbodybytes.maxbytes">maxBytes</a> : int} -&gt; body -&gt; Word8Vector.vector
  val <a href="#val-readbodytext">readBodyText</a> : {<a href="#fld-readbodytext.maxbytes">maxBytes</a> : int} -&gt; body -&gt; string
  val <a href="#val-readbodyjson">readBodyJson</a> : {<a href="#fld-readbodyjson.maxbytes">maxBytes</a> : int} -&gt; body -&gt; Json.value
  val <a href="#val-closebody">closeBody</a> : body -&gt; unit
end
</pre>

### <a name="type-version"></a>`version`

```sml
datatype version = Http10 | Http11 | Http2 | Http3
```

HTTP wire protocol version.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-http10"></a>`Http10` |  |  |
| <a name="con-http11"></a>`Http11` |  |  |
| <a name="con-http2"></a>`Http2` |  |  |
| <a name="con-http3"></a>`Http3` |  |  |

### <a name="type-method"></a>`method`

```sml
datatype method =
    Get | Head | Post | Put | Delete | Connect | Options | Trace | Patch
  | CustomMethod of string
```

Standard and extension HTTP request methods (RFC 9110 section 9).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-get"></a>`Get` |  |  |
| <a name="con-head"></a>`Head` |  |  |
| <a name="con-post"></a>`Post` |  |  |
| <a name="con-put"></a>`Put` |  |  |
| <a name="con-delete"></a>`Delete` |  |  |
| <a name="con-connect"></a>`Connect` |  |  |
| <a name="con-options"></a>`Options` |  |  |
| <a name="con-trace"></a>`Trace` |  |  |
| <a name="con-patch"></a>`Patch` |  |  |
| <a name="con-custommethod"></a>`CustomMethod` | `string` |  |

### <a name="type-status"></a>`status`

```sml
type status = int
```

Numeric HTTP status code (`100`..`599`).

### <a name="type-headers"></a>`headers`

```sml
type headers
```

Case-insensitive, order-preserving HTTP header collection with strict RFC 9110 field validation.

### <a name="type-body"></a>`body`

```sml
datatype body =
    Empty
  | Bytes of Word8Vector.vector
  | Stream of {
      length : IntInf.int option,
      read : int -> Word8Vector.vector,
      close : unit -> unit
    }
```

Streaming-first HTTP message body ([`Empty`](#con-empty), in-memory [`Bytes`](#con-bytes), or incremental [`Stream`](#con-stream)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-empty"></a>`Empty` |  |  |
| <a name="con-bytes"></a>`Bytes` | `Word8Vector.vector` |  |
| <a name="con-stream"></a>`Stream` | `{ length : IntInf.int option, read : int -> Word8Vector.vector, close : unit -> unit }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.length"></a>`length` | `IntInf.int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.read"></a>`read` | `int -> Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.close"></a>`close` | `unit -> unit` |  |

### <a name="type-request"></a>`request`

```sml
type request = {
  version : version,
  method : method,
  scheme : string,
  authority : string,
  target : string,
  headers : headers,
  body : body,
  trailers : headers option ref,
  remoteAddr : SockAddr.t option,
  tlsInfo : TlsTypes.connection_info option
}
```

Unified HTTP request representation across HTTP/1.1, HTTP/2, and HTTP/3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-request.version"></a>`version` | `version` |  |
| <a name="fld-request.method"></a>`method` | `method` |  |
| <a name="fld-request.scheme"></a>`scheme` | `string` |  |
| <a name="fld-request.authority"></a>`authority` | `string` |  |
| <a name="fld-request.target"></a>`target` | `string` |  |
| <a name="fld-request.headers"></a>`headers` | `headers` |  |
| <a name="fld-request.body"></a>`body` | `body` |  |
| <a name="fld-request.trailers"></a>`trailers` | `headers option ref` |  |
| <a name="fld-request.remoteaddr"></a>`remoteAddr` | `SockAddr.t option` |  |
| <a name="fld-request.tlsinfo"></a>`tlsInfo` | `TlsTypes.connection_info option` |  |

### <a name="type-response"></a>`response`

```sml
type response = {
  version : version,
  status : status,
  reason : string,
  headers : headers,
  body : body,
  trailers : headers option ref
}
```

Unified HTTP response representation across HTTP/1.1, HTTP/2, and HTTP/3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-response.version"></a>`version` | `version` |  |
| <a name="fld-response.status"></a>`status` | `status` |  |
| <a name="fld-response.reason"></a>`reason` | `string` |  |
| <a name="fld-response.headers"></a>`headers` | `headers` |  |
| <a name="fld-response.body"></a>`body` | `body` |  |
| <a name="fld-response.trailers"></a>`trailers` | `headers option ref` |  |

### <a name="type-alt_svc"></a>`alt_svc`

```sml
type alt_svc = {
  protocol : string,
  host : string option,
  port : int,
  maxAgeSec : int
}
```

Parsed RFC 7838 `Alt-Svc` advertisement entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alt_svc.protocol"></a>`protocol` | `string` |  |
| <a name="fld-alt_svc.host"></a>`host` | `string option` |  |
| <a name="fld-alt_svc.port"></a>`port` | `int` |  |
| <a name="fld-alt_svc.maxagesec"></a>`maxAgeSec` | `int` |  |

### <a name="type-byte_range"></a>`byte_range`

```sml
datatype byte_range =
    RangeSpan of IntInf.int * IntInf.int
  | RangeFrom of IntInf.int
  | RangeSuffix of IntInf.int
```

Parsed RFC 9110 `Range: bytes=...` single-range specifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rangespan"></a>`RangeSpan` | `IntInf.int * IntInf.int` |  |
| <a name="con-rangefrom"></a>`RangeFrom` | `IntInf.int` |  |
| <a name="con-rangesuffix"></a>`RangeSuffix` | `IntInf.int` |  |

## Version, Method, and Status Helpers

### <a name="val-versiontostring"></a>`versionToString`

```sml
val versionToString : version -> string
```

`versionToString v` formats `v` (`"HTTP/1.0"`, `"HTTP/1.1"`, `"HTTP/2"`, `"HTTP/3"`).

**Example** `HttpTypes.versionToString HttpTypes.Http3 = "HTTP/3"`

### <a name="val-methodtostring"></a>`methodToString`

```sml
val methodToString : method -> string
```

`methodToString m` formats `m` as its uppercase RFC 9110 token (`"GET"`, `"POST"`, ...).

**Example** `HttpTypes.methodToString HttpTypes.Post = "POST"`

### <a name="val-methodfromstring"></a>`methodFromString`

```sml
val methodFromString : string -> method
```

`methodFromString s` parses an RFC 9110 method token, rejecting invalid token characters.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`InvalidHeader`) on invalid token characters.

### <a name="val-issafemethod"></a>`isSafeMethod`

```sml
val isSafeMethod : method -> bool
```

`isSafeMethod m` returns `true` for RFC 9110 safe methods (`GET`, `HEAD`, `OPTIONS`, `TRACE`).

**Example** `HttpTypes.isSafeMethod HttpTypes.Get andalso not (HttpTypes.isSafeMethod HttpTypes.Post)`

### <a name="val-isidempotentmethod"></a>`isIdempotentMethod`

```sml
val isIdempotentMethod : method -> bool
```

`isIdempotentMethod m` returns `true` for RFC 9110 idempotent methods (`GET`, `HEAD`, `OPTIONS`, `TRACE`, `PUT`, `DELETE`).

### <a name="val-reasonphrase"></a>`reasonPhrase`

```sml
val reasonPhrase : status -> string
```

`reasonPhrase code` returns the standard RFC 9110 English reason phrase for `code`.

**Example** `HttpTypes.reasonPhrase 404 = "Not Found"`

### <a name="val-statusswitchingprotocols"></a>`statusSwitchingProtocols`

```sml
val statusSwitchingProtocols : status
```

`101 Switching Protocols`

### <a name="val-statusok"></a>`statusOk`

```sml
val statusOk : status
```

`200 OK`

### <a name="val-statuscreated"></a>`statusCreated`

```sml
val statusCreated : status
```

`201 Created`

### <a name="val-statusnocontent"></a>`statusNoContent`

```sml
val statusNoContent : status
```

`204 No Content`

### <a name="val-statuspartialcontent"></a>`statusPartialContent`

```sml
val statusPartialContent : status
```

`206 Partial Content`

### <a name="val-statusmovedpermanently"></a>`statusMovedPermanently`

```sml
val statusMovedPermanently : status
```

`301 Moved Permanently`

### <a name="val-statusfound"></a>`statusFound`

```sml
val statusFound : status
```

`302 Found`

### <a name="val-statusseeother"></a>`statusSeeOther`

```sml
val statusSeeOther : status
```

`303 See Other`

### <a name="val-statusnotmodified"></a>`statusNotModified`

```sml
val statusNotModified : status
```

`304 Not Modified`

### <a name="val-statustemporaryredirect"></a>`statusTemporaryRedirect`

```sml
val statusTemporaryRedirect : status
```

`307 Temporary Redirect`

### <a name="val-statuspermanentredirect"></a>`statusPermanentRedirect`

```sml
val statusPermanentRedirect : status
```

`308 Permanent Redirect`

### <a name="val-statusbadrequest"></a>`statusBadRequest`

```sml
val statusBadRequest : status
```

`400 Bad Request`

### <a name="val-statusunauthorized"></a>`statusUnauthorized`

```sml
val statusUnauthorized : status
```

`401 Unauthorized`

### <a name="val-statusforbidden"></a>`statusForbidden`

```sml
val statusForbidden : status
```

`403 Forbidden`

### <a name="val-statusnotfound"></a>`statusNotFound`

```sml
val statusNotFound : status
```

`404 Not Found`

### <a name="val-statusmethodnotallowed"></a>`statusMethodNotAllowed`

```sml
val statusMethodNotAllowed : status
```

`405 Method Not Allowed`

### <a name="val-statusrequesttimeout"></a>`statusRequestTimeout`

```sml
val statusRequestTimeout : status
```

`408 Request Timeout`

### <a name="val-statusconflict"></a>`statusConflict`

```sml
val statusConflict : status
```

`409 Conflict`

### <a name="val-statusgone"></a>`statusGone`

```sml
val statusGone : status
```

`410 Gone`

### <a name="val-statuslengthrequired"></a>`statusLengthRequired`

```sml
val statusLengthRequired : status
```

`411 Length Required`

### <a name="val-statuspreconditionfailed"></a>`statusPreconditionFailed`

```sml
val statusPreconditionFailed : status
```

`412 Precondition Failed`

### <a name="val-statuspayloadtoolarge"></a>`statusPayloadTooLarge`

```sml
val statusPayloadTooLarge : status
```

`413 Content Too Large`

### <a name="val-statusuritoolong"></a>`statusUriTooLong`

```sml
val statusUriTooLong : status
```

`414 URI Too Long`

### <a name="val-statusunsupportedmediatype"></a>`statusUnsupportedMediaType`

```sml
val statusUnsupportedMediaType : status
```

`415 Unsupported Media Type`

### <a name="val-statusrangenotsatisfiable"></a>`statusRangeNotSatisfiable`

```sml
val statusRangeNotSatisfiable : status
```

`416 Range Not Satisfiable`

### <a name="val-statustoomanyrequests"></a>`statusTooManyRequests`

```sml
val statusTooManyRequests : status
```

`429 Too Many Requests`

### <a name="val-statusrequestheaderfieldstoolarge"></a>`statusRequestHeaderFieldsTooLarge`

```sml
val statusRequestHeaderFieldsTooLarge : status
```

`431 Request Header Fields Too Large`

### <a name="val-statusinternalservererror"></a>`statusInternalServerError`

```sml
val statusInternalServerError : status
```

`500 Internal Server Error`

### <a name="val-statusnotimplemented"></a>`statusNotImplemented`

```sml
val statusNotImplemented : status
```

`501 Not Implemented`

### <a name="val-statusbadgateway"></a>`statusBadGateway`

```sml
val statusBadGateway : status
```

`502 Bad Gateway`

### <a name="val-statusserviceunavailable"></a>`statusServiceUnavailable`

```sml
val statusServiceUnavailable : status
```

`503 Service Unavailable`

### <a name="val-statusgatewaytimeout"></a>`statusGatewayTimeout`

```sml
val statusGatewayTimeout : status
```

`504 Gateway Timeout`

### <a name="val-statushttpversionnotsupported"></a>`statusHttpVersionNotSupported`

```sml
val statusHttpVersionNotSupported : status
```

`505 HTTP Version Not Supported`

## RFC 9110 Validated Headers

### <a name="val-isvalidfieldname"></a>`isValidFieldName`

```sml
val isValidFieldName : string -> bool
```

`isValidFieldName s` checks that `s` is a non-empty RFC 9110 `token` (`tchar+`).

**Example** `HttpTypes.isValidFieldName "Content-Type" andalso not (HttpTypes.isValidFieldName "Bad Header")`

### <a name="val-isvalidfieldvalue"></a>`isValidFieldValue`

```sml
val isValidFieldValue : string -> bool
```

`isValidFieldValue s` checks that `s` contains no CR (`\r`), LF (`\n`), or NUL (`\0`) bytes (header injection defense).

**Example** `HttpTypes.isValidFieldValue "text/plain" andalso not (HttpTypes.isValidFieldValue "a\r\nb")`

### <a name="val-emptyheaders"></a>`emptyHeaders`

```sml
val emptyHeaders : headers
```

Empty header collection.

### <a name="val-headersfromlist"></a>`headersFromList`

```sml
val headersFromList : (string * string) list -> headers
```

`headersFromList pairs` constructs validated headers from `(name, value)` pairs.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`InvalidHeader`) if any name or value fails RFC 9110 validation.

### <a name="val-headerstolist"></a>`headersToList`

```sml
val headersToList : headers -> (string * string) list
```

`headersToList h` returns all `(name, value)` pairs in insertion order.

### <a name="val-getheader"></a>`getHeader`

```sml
val getHeader : headers * string -> string option
```

`getHeader (h, name)` returns the first header value matching `name` case-insensitively.

### <a name="val-getallheaders"></a>`getAllHeaders`

```sml
val getAllHeaders : headers * string -> string list
```

`getAllHeaders (h, name)` returns all values matching `name` case-insensitively in order.

### <a name="val-hasheader"></a>`hasHeader`

```sml
val hasHeader : headers * string -> bool
```

`hasHeader (h, name)` returns `true` iff at least one header matches `name` case-insensitively.

### <a name="val-setheader"></a>`setHeader`

```sml
val setHeader : headers * string * string -> headers
```

`setHeader (h, name, value)` replaces all occurrences of `name` with a single `(name, value)` pair.

### <a name="val-addheader"></a>`addHeader`

```sml
val addHeader : headers * string * string -> headers
```

`addHeader (h, name, value)` appends `(name, value)` without removing existing headers with the same name.

### <a name="val-removeheader"></a>`removeHeader`

```sml
val removeHeader : headers * string -> headers
```

`removeHeader (h, name)` removes all occurrences of `name` case-insensitively.

### <a name="val-mergeheaders"></a>`mergeHeaders`

```sml
val mergeHeaders : headers * headers -> headers
```

`mergeHeaders (base, extra)` appends all entries of `extra` onto `base`.

## Structured Header Helpers

### <a name="val-parseaccept"></a>`parseAccept`

```sml
val parseAccept : string -> (string * int) list
```

`parseAccept headerVal` parses an RFC 9110 `Accept` or `Accept-Encoding` header into `(token, qMillis)` sorted by descending quality weight (`0..1000`).

### <a name="val-parsebyterange"></a>`parseByteRange`

```sml
val parseByteRange : string -> byte_range list option
```

`parseByteRange headerVal` parses an RFC 9110 `Range: bytes=...` header into byte range specifiers.

### <a name="val-parsealtsvc"></a>`parseAltSvc`

```sml
val parseAltSvc : string -> alt_svc list
```

`parseAltSvc headerVal` parses an RFC 7838 `Alt-Svc` header into [`alt_svc`](#type-alt_svc) entries.

### <a name="val-formataltsvc"></a>`formatAltSvc`

```sml
val formatAltSvc : alt_svc -> string
```

`formatAltSvc alt` formats an RFC 7838 `Alt-Svc` value (e.g. `h3=":443"; ma=86400`).

**Example** `HttpTypes.formatAltSvc {protocol = "h3", host = NONE, port = 443, maxAgeSec = 86400} = "h3=\":443\"; ma=86400"`

### <a name="val-parsecachecontrol"></a>`parseCacheControl`

```sml
val parseCacheControl : string -> (string * string option) list
```

`parseCacheControl headerVal` parses comma-separated RFC 9111 `Cache-Control` `(directive, valueOpt)` pairs in lowercase.

### <a name="val-etagmatches"></a>`etagMatches`

```sml
val etagMatches : {strong : bool, a : string, b : string} -> bool
```

`etagMatches {strong, a, b}` compares two RFC 9110 entity-tags using strong (`strong = true`) or weak (`strong = false`) comparison.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-etagmatches.strong"></a>`strong` | `bool` |  |
| <a name="fld-etagmatches.a"></a>`a` | `string` |  |
| <a name="fld-etagmatches.b"></a>`b` | `string` |  |

## Request, Response, and Bounded Body Helpers

### <a name="val-makerequest"></a>`makeRequest`

```sml
val makeRequest : {method : method, url : string, headers : headers, body : body} -> request
```

`makeRequest {method, url, headers, body}` parses `url` via [`Uri.parse`](../../uri/sig/URI.md#val-parse) and constructs a [`request`](#type-request).

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`InvalidUri`) on malformed or non-HTTP(S) URLs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makerequest.method"></a>`method` | `method` |  |
| <a name="fld-makerequest.url"></a>`url` | `string` |  |
| <a name="fld-makerequest.headers"></a>`headers` | `headers` |  |
| <a name="fld-makerequest.body"></a>`body` | `body` |  |

### <a name="val-makeresponse"></a>`makeResponse`

```sml
val makeResponse : {status : status, headers : headers, body : body} -> response
```

`makeResponse {status, headers, body}` constructs an HTTP/1.1 response with the default reason phrase for `status`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeresponse.status"></a>`status` | `status` |  |
| <a name="fld-makeresponse.headers"></a>`headers` | `headers` |  |
| <a name="fld-makeresponse.body"></a>`body` | `body` |  |

### <a name="val-textbody"></a>`textBody`

```sml
val textBody : string -> body
```

`textBody s` wraps UTF-8 string `s` in [`Bytes`](#con-bytes).

### <a name="val-jsonbody"></a>`jsonBody`

```sml
val jsonBody : Json.value -> body
```

`jsonBody v` encodes JSON value `v` to UTF-8 [`Bytes`](#con-bytes).

### <a name="val-textresponse"></a>`textResponse`

```sml
val textResponse : status * string -> response
```

`textResponse (status, text)` creates a `text/plain; charset=utf-8` response.

### <a name="val-jsonresponse"></a>`jsonResponse`

```sml
val jsonResponse : status * Json.value -> response
```

`jsonResponse (status, v)` creates an `application/json; charset=utf-8` response.

### <a name="val-bytesresponse"></a>`bytesResponse`

```sml
val bytesResponse : status * string * Word8Vector.vector -> response
```

`bytesResponse (status, contentType, bytes)` creates a binary response with `Content-Type` and `Content-Length`.

### <a name="val-bodylength"></a>`bodyLength`

```sml
val bodyLength : body -> IntInf.int option
```

`bodyLength b` returns `SOME n` if the exact byte length of `b` is known up front ([`Empty`](#con-empty), [`Bytes`](#con-bytes), or fixed-length [`Stream`](#con-stream)).

### <a name="val-readbodybytes"></a>`readBodyBytes`

```sml
val readBodyBytes : {maxBytes : int} -> body -> Word8Vector.vector
```

`readBodyBytes {maxBytes} b` materializes `b` into a byte vector enforcing `maxBytes`, closing any [`Stream`](#con-stream) on exit.

**Raises** [`HttpError.Error`](../sig/HTTP_ERROR.md#exn-error) (`LimitExceeded`) if `b` exceeds `maxBytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readbodybytes.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-readbodytext"></a>`readBodyText`

```sml
val readBodyText : {maxBytes : int} -> body -> string
```

`readBodyText {maxBytes} b` materializes `b` as a string enforcing `maxBytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readbodytext.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-readbodyjson"></a>`readBodyJson`

```sml
val readBodyJson : {maxBytes : int} -> body -> Json.value
```

`readBodyJson {maxBytes} b` materializes `b` and parses it as JSON enforcing `maxBytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readbodyjson.maxbytes"></a>`maxBytes` | `int` |  |

### <a name="val-closebody"></a>`closeBody`

```sml
val closeBody : body -> unit
```

`closeBody b` releases any underlying stream resources held by `b`.

## See also

[`HTTP_ERROR`](../sig/HTTP_ERROR.md), [`HTTP_LIMITS`](../sig/HTTP_LIMITS.md), [`HTTP_COOKIE`](../sig/HTTP_COOKIE.md), [`HTTP_BODY`](../sig/HTTP_BODY.md)

---

<sub>Generated by runedoc from lib/http/http\_types\_sig.sml; do not edit.</sub>
