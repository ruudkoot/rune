(* Unified HTTP/1.1, HTTP/2, and HTTP/3 request, response, status, method,
   RFC 9110 validated headers, streaming bodies, and structured header helpers.

   Area: Networking and protocols

   See also: `HTTP_ERROR`, `HTTP_LIMITS`, `HTTP_COOKIE`, `HTTP_BODY` *)
signature HTTP_TYPES =
sig
  (* HTTP wire protocol version. *)
  datatype version = Http10 | Http11 | Http2 | Http3

  (* Standard and extension HTTP request methods (RFC 9110 section 9). *)
  datatype method =
      Get | Head | Post | Put | Delete | Connect | Options | Trace | Patch
    | CustomMethod of string

  (* Numeric HTTP status code (`100`..`599`). *)
  type status = int

  (* Case-insensitive, order-preserving HTTP header collection with strict RFC 9110 field validation. *)
  type headers

  (* Streaming-first HTTP message body (`Empty`, in-memory `Bytes`, or incremental `Stream`). *)
  datatype body =
      Empty
    | Bytes of Word8Vector.vector
    | Stream of {
        length : IntInf.int option,
        read : int -> Word8Vector.vector,
        close : unit -> unit
      }

  (* Unified HTTP request representation across HTTP/1.1, HTTP/2, and HTTP/3. *)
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

  (* Unified HTTP response representation across HTTP/1.1, HTTP/2, and HTTP/3. *)
  type response = {
    version : version,
    status : status,
    reason : string,
    headers : headers,
    body : body,
    trailers : headers option ref
  }

  (* Parsed RFC 7838 `Alt-Svc` advertisement entry. *)
  type alt_svc = {
    protocol : string,
    host : string option,
    port : int,
    maxAgeSec : int
  }

  (* Parsed RFC 9110 `Range: bytes=...` single-range specifier. *)
  datatype byte_range =
      RangeSpan of IntInf.int * IntInf.int
    | RangeFrom of IntInf.int
    | RangeSuffix of IntInf.int

  (* ---- Version, Method, and Status Helpers ---- *)

  (* `versionToString v` formats `v` (`"HTTP/1.0"`, `"HTTP/1.1"`, `"HTTP/2"`, `"HTTP/3"`).

     Example: `HttpTypes.versionToString HttpTypes.Http3 = "HTTP/3"` *)
  val versionToString : version -> string

  (* `methodToString m` formats `m` as its uppercase RFC 9110 token (`"GET"`, `"POST"`, ...).

     Example: `HttpTypes.methodToString HttpTypes.Post = "POST"` *)
  val methodToString : method -> string

  (* `methodFromString s` parses an RFC 9110 method token, rejecting invalid token characters.

     Raises: `HttpError.Error` (`InvalidHeader`) on invalid token characters. *)
  val methodFromString : string -> method

  (* `isSafeMethod m` returns `true` for RFC 9110 safe methods (`GET`, `HEAD`, `OPTIONS`, `TRACE`).

     Example: `HttpTypes.isSafeMethod HttpTypes.Get andalso not (HttpTypes.isSafeMethod HttpTypes.Post)` *)
  val isSafeMethod : method -> bool

  (* `isIdempotentMethod m` returns `true` for RFC 9110 idempotent methods (`GET`, `HEAD`, `OPTIONS`, `TRACE`, `PUT`, `DELETE`). *)
  val isIdempotentMethod : method -> bool

  (* `reasonPhrase code` returns the standard RFC 9110 English reason phrase for `code`.

     Example: `HttpTypes.reasonPhrase 404 = "Not Found"` *)
  val reasonPhrase : status -> string

  (* `101 Switching Protocols` *)
  val statusSwitchingProtocols : status
  (* `200 OK` *)
  val statusOk : status
  (* `201 Created` *)
  val statusCreated : status
  (* `204 No Content` *)
  val statusNoContent : status
  (* `206 Partial Content` *)
  val statusPartialContent : status
  (* `301 Moved Permanently` *)
  val statusMovedPermanently : status
  (* `302 Found` *)
  val statusFound : status
  (* `303 See Other` *)
  val statusSeeOther : status
  (* `304 Not Modified` *)
  val statusNotModified : status
  (* `307 Temporary Redirect` *)
  val statusTemporaryRedirect : status
  (* `308 Permanent Redirect` *)
  val statusPermanentRedirect : status
  (* `400 Bad Request` *)
  val statusBadRequest : status
  (* `401 Unauthorized` *)
  val statusUnauthorized : status
  (* `403 Forbidden` *)
  val statusForbidden : status
  (* `404 Not Found` *)
  val statusNotFound : status
  (* `405 Method Not Allowed` *)
  val statusMethodNotAllowed : status
  (* `408 Request Timeout` *)
  val statusRequestTimeout : status
  (* `409 Conflict` *)
  val statusConflict : status
  (* `410 Gone` *)
  val statusGone : status
  (* `411 Length Required` *)
  val statusLengthRequired : status
  (* `412 Precondition Failed` *)
  val statusPreconditionFailed : status
  (* `413 Content Too Large` *)
  val statusPayloadTooLarge : status
  (* `414 URI Too Long` *)
  val statusUriTooLong : status
  (* `415 Unsupported Media Type` *)
  val statusUnsupportedMediaType : status
  (* `416 Range Not Satisfiable` *)
  val statusRangeNotSatisfiable : status
  (* `429 Too Many Requests` *)
  val statusTooManyRequests : status
  (* `431 Request Header Fields Too Large` *)
  val statusRequestHeaderFieldsTooLarge : status
  (* `500 Internal Server Error` *)
  val statusInternalServerError : status
  (* `501 Not Implemented` *)
  val statusNotImplemented : status
  (* `502 Bad Gateway` *)
  val statusBadGateway : status
  (* `503 Service Unavailable` *)
  val statusServiceUnavailable : status
  (* `504 Gateway Timeout` *)
  val statusGatewayTimeout : status
  (* `505 HTTP Version Not Supported` *)
  val statusHttpVersionNotSupported : status

  (* ---- RFC 9110 Validated Headers ---- *)

  (* `isValidFieldName s` checks that `s` is a non-empty RFC 9110 `token` (`tchar+`).

     Example: `HttpTypes.isValidFieldName "Content-Type" andalso not (HttpTypes.isValidFieldName "Bad Header")` *)
  val isValidFieldName : string -> bool

  (* `isValidFieldValue s` checks that `s` contains no CR (`\r`), LF (`\n`), or NUL (`\0`) bytes (header injection defense).

     Example: `HttpTypes.isValidFieldValue "text/plain" andalso not (HttpTypes.isValidFieldValue "a\r\nb")` *)
  val isValidFieldValue : string -> bool

  (* Empty header collection. *)
  val emptyHeaders : headers

  (* `headersFromList pairs` constructs validated headers from `(name, value)` pairs.

     Raises: `HttpError.Error` (`InvalidHeader`) if any name or value fails RFC 9110 validation. *)
  val headersFromList : (string * string) list -> headers

  (* `headersToList h` returns all `(name, value)` pairs in insertion order. *)
  val headersToList : headers -> (string * string) list

  (* `getHeader (h, name)` returns the first header value matching `name` case-insensitively. *)
  val getHeader : headers * string -> string option

  (* `getAllHeaders (h, name)` returns all values matching `name` case-insensitively in order. *)
  val getAllHeaders : headers * string -> string list

  (* `hasHeader (h, name)` returns `true` iff at least one header matches `name` case-insensitively. *)
  val hasHeader : headers * string -> bool

  (* `setHeader (h, name, value)` replaces all occurrences of `name` with a single `(name, value)` pair. *)
  val setHeader : headers * string * string -> headers

  (* `addHeader (h, name, value)` appends `(name, value)` without removing existing headers with the same name. *)
  val addHeader : headers * string * string -> headers

  (* `removeHeader (h, name)` removes all occurrences of `name` case-insensitively. *)
  val removeHeader : headers * string -> headers

  (* `mergeHeaders (base, extra)` appends all entries of `extra` onto `base`. *)
  val mergeHeaders : headers * headers -> headers

  (* ---- Structured Header Helpers ---- *)

  (* `parseAccept headerVal` parses an RFC 9110 `Accept` or `Accept-Encoding` header into `(token, qMillis)` sorted by descending quality weight (`0..1000`). *)
  val parseAccept : string -> (string * int) list

  (* `parseByteRange headerVal` parses an RFC 9110 `Range: bytes=...` header into byte range specifiers. *)
  val parseByteRange : string -> byte_range list option

  (* `parseAltSvc headerVal` parses an RFC 7838 `Alt-Svc` header into `alt_svc` entries. *)
  val parseAltSvc : string -> alt_svc list

  (* `formatAltSvc alt` formats an RFC 7838 `Alt-Svc` value (e.g. `h3=":443"; ma=86400`).

     Example: `HttpTypes.formatAltSvc {protocol = "h3", host = NONE, port = 443, maxAgeSec = 86400} = "h3=\":443\"; ma=86400"` *)
  val formatAltSvc : alt_svc -> string

  (* `parseCacheControl headerVal` parses comma-separated RFC 9111 `Cache-Control` `(directive, valueOpt)` pairs in lowercase. *)
  val parseCacheControl : string -> (string * string option) list

  (* `etagMatches {strong, a, b}` compares two RFC 9110 entity-tags using strong (`strong = true`) or weak (`strong = false`) comparison. *)
  val etagMatches : {strong : bool, a : string, b : string} -> bool

  (* ---- Request, Response, and Bounded Body Helpers ---- *)

  (* `makeRequest {method, url, headers, body}` parses `url` via `Uri.parse` and constructs a `request`.

     Raises: `HttpError.Error` (`InvalidUri`) on malformed or non-HTTP(S) URLs. *)
  val makeRequest : {method : method, url : string, headers : headers, body : body} -> request

  (* `makeResponse {status, headers, body}` constructs an HTTP/1.1 response with the default reason phrase for `status`. *)
  val makeResponse : {status : status, headers : headers, body : body} -> response

  (* `textBody s` wraps UTF-8 string `s` in `Bytes`. *)
  val textBody : string -> body

  (* `jsonBody v` encodes JSON value `v` to UTF-8 `Bytes`. *)
  val jsonBody : Json.value -> body

  (* `textResponse (status, text)` creates a `text/plain; charset=utf-8` response. *)
  val textResponse : status * string -> response

  (* `jsonResponse (status, v)` creates an `application/json; charset=utf-8` response. *)
  val jsonResponse : status * Json.value -> response

  (* `bytesResponse (status, contentType, bytes)` creates a binary response with `Content-Type` and `Content-Length`. *)
  val bytesResponse : status * string * Word8Vector.vector -> response

  (* `bodyLength b` returns `SOME n` if the exact byte length of `b` is known up front (`Empty`, `Bytes`, or fixed-length `Stream`). *)
  val bodyLength : body -> IntInf.int option

  (* `readBodyBytes {maxBytes} b` materializes `b` into a byte vector enforcing `maxBytes`, closing any `Stream` on exit.

     Raises: `HttpError.Error` (`LimitExceeded`) if `b` exceeds `maxBytes`. *)
  val readBodyBytes : {maxBytes : int} -> body -> Word8Vector.vector

  (* `readBodyText {maxBytes} b` materializes `b` as a string enforcing `maxBytes`. *)
  val readBodyText : {maxBytes : int} -> body -> string

  (* `readBodyJson {maxBytes} b` materializes `b` and parses it as JSON enforcing `maxBytes`. *)
  val readBodyJson : {maxBytes : int} -> body -> Json.value

  (* `closeBody b` releases any underlying stream resources held by `b`. *)
  val closeBody : body -> unit
end
