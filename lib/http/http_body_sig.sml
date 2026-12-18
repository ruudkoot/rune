(* HTTP content-coding (`gzip`, `deflate`, `br`, `zstd`), URL query and
   `application/x-www-form-urlencoded` codecs, `multipart/form-data`,
   Server-Sent Events (`text/event-stream`), HTTP `Basic`/`Bearer` auth
   helpers, RFC 9110 conditional preconditions, and `Range` slicing.

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP_LIMITS` *)
signature HTTP_BODY =
sig
  (* Supported HTTP `Content-Encoding` algorithms (RFC 9110 / RFC 7932 / RFC 8878). *)
  datatype content_encoding = Identity | Gzip | Deflate | Br | Zstd

  (* Parsed or constructed `multipart/form-data` part. *)
  type multipart_part = {
    name : string,
    filename : string option,
    contentType : string option,
    headers : HttpTypes.headers,
    data : Word8Vector.vector
  }

  (* Server-Sent Event (`text/event-stream`) record. *)
  type sse_event = {
    eventType : string option,
    data : string,
    id : string option,
    retryMs : int option
  }

  (* Incremental Server-Sent Events parser state. *)
  type sse_reader

  (* RFC 9110 conditional request evaluation outcome. *)
  datatype precondition_result =
      Proceed
    | NotModified304
    | PreconditionFailed412

  (* ---- Content-Encoding (`gzip`, `deflate`, `br`, `zstd`) ---- *)

  (* `encodingToString enc` returns the canonical HTTP token (`"identity"`, `"gzip"`, `"deflate"`, `"br"`, `"zstd"`).

     Example: `HttpBody.encodingToString HttpBody.Br = "br"` *)
  val encodingToString : content_encoding -> string

  (* `encodingFromString s` parses an HTTP `Content-Encoding` token case-insensitively (`"x-gzip"` maps to `Gzip`). *)
  val encodingFromString : string -> content_encoding option

  (* `negotiateEncoding acceptEncoding` picks the highest-priority mutually supported encoding from an `Accept-Encoding` header. *)
  val negotiateEncoding : string -> content_encoding

  (* `compressBytes (enc, data)` compresses `data` with `enc`. *)
  val compressBytes : content_encoding * Word8Vector.vector -> Word8Vector.vector

  (* `decompressBytes {encoding, maxBytes} data` decompresses `data` under strict output and window bomb caps.

     For `Deflate`, decodes RFC 1950 ZLIB with raw RFC 1951 fallback.

     Raises: `HttpError.Error` (`LimitExceeded` or `DecompressionError`) on bomb cap breach or corrupt input. *)
  val decompressBytes : {encoding : content_encoding, maxBytes : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `decodeBodyStream {encoding, maxBytes} body` wraps `body` in a constant-memory streaming decoder enforcing `maxBytes`. *)
  val decodeBodyStream : {encoding : content_encoding, maxBytes : int} -> HttpTypes.body -> HttpTypes.body

  (* ---- URL Query & `application/x-www-form-urlencoded` ---- *)

  (* `parseQuery s` decodes a URL query or `application/x-www-form-urlencoded` string (`+` -> space, `%XX` hex decode).

     Example: `HttpBody.parseQuery "a=1&b=hello+world%21" = [("a", "1"), ("b", "hello world!")]` *)
  val parseQuery : string -> (string * string) list

  (* `encodeQuery pairs` encodes `(key, value)` pairs as `application/x-www-form-urlencoded`.

     Example: `HttpBody.encodeQuery [("k", "a b")] = "k=a%20b"` *)
  val encodeQuery : (string * string) list -> string

  (* ---- `multipart/form-data` (RFC 7578) ---- *)

  (* `encodeMultipart {boundary, parts}` serializes `parts` into a `multipart/form-data` payload. *)
  val encodeMultipart : {boundary : string, parts : multipart_part list} -> Word8Vector.vector

  (* `parseMultipart {boundary, body, maxParts}` parses a `multipart/form-data` payload enforcing `maxParts`.

     Raises: `HttpError.Error` (`InvalidFraming` or `LimitExceeded`) on malformed boundaries or excess parts. *)
  val parseMultipart : {boundary : string, body : Word8Vector.vector, maxParts : int} -> multipart_part list

  (* `extractBoundary contentType` extracts the `boundary=...` parameter from a `multipart/*` `Content-Type` header. *)
  val extractBoundary : string -> string option

  (* ---- Server-Sent Events (`text/event-stream`) ---- *)

  (* `formatSseEvent ev` serializes `ev` into RFC/WHATWG `text/event-stream` wire lines ending with `\n\n`. *)
  val formatSseEvent : sse_event -> string

  (* `newSseReader ()` creates a stateful incremental SSE stream parser. *)
  val newSseReader : unit -> sse_reader

  (* `feedSse (r, chunk)` feeds UTF-8 bytes into `r` and returns all complete `sse_event`s delimited so far. *)
  val feedSse : sse_reader * string -> sse_event list

  (* ---- HTTP Authentication Helpers ---- *)

  (* `basicAuthHeader {user, password}` builds `"Basic <base64>"`. *)
  val basicAuthHeader : {user : string, password : string} -> string

  (* `parseBasicAuth headerVal` decodes a `"Basic ..."` `Authorization` header into `{user, password}`. *)
  val parseBasicAuth : string -> {user : string, password : string} option

  (* `bearerAuthHeader token` builds `"Bearer " ^ token`. *)
  val bearerAuthHeader : string -> string

  (* `parseBearerAuth headerVal` extracts the token from a `"Bearer ..."` `Authorization` header. *)
  val parseBearerAuth : string -> string option

  (* ---- RFC 9110 Preconditions & Byte-Range Slicing ---- *)

  (* `checkPreconditions spec` evaluates `If-Match`, `If-Unmodified-Since`, `If-None-Match`, and `If-Modified-Since` per RFC 9110 section 13.2.2. *)
  val checkPreconditions : {
    method : HttpTypes.method,
    headers : HttpTypes.headers,
    etag : string option,
    lastModified : DateTime.instant option
  } -> precondition_result

  (* `applyByteRange {rangeHeader, totalLength}` resolves the first single byte range against `totalLength`, returning `SOME (start, endIncl)` or `NONE`. *)
  val applyByteRange : {rangeHeader : string, totalLength : IntInf.int} -> (IntInf.int * IntInf.int) option
end
