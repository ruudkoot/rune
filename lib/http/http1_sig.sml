(* Pure sans-I/O RFC 9112 HTTP/1.1 incremental parser and wire serializer with
   strict request-smuggling defenses (`CL+TE`, conflicting `Content-Length`,
   `obs-fold`, bare LF/CR, space before `:`) and 1-byte chunk invariance.

   Area: Networking and protocols

   See also: `HTTP_TYPES`, `HTTP_LIMITS`, `HTTP_CLIENT`, `HTTP_SERVER` *)
signature HTTP1 =
sig
  (* Parsed HTTP/1.x request head. *)
  type request_head = {
    method : HttpTypes.method,
    target : string,
    version : HttpTypes.version,
    headers : HttpTypes.headers,
    keepAlive : bool
  }

  (* Parsed HTTP/1.x response head. *)
  type response_head = {
    version : HttpTypes.version,
    status : HttpTypes.status,
    reason : string,
    headers : HttpTypes.headers,
    keepAlive : bool
  }

  (* Incremental events produced by `feedRequest` and `feedResponse`. *)
  datatype 'h event =
      Head of 'h
    | BodyChunk of Word8Vector.vector
    | Trailers of HttpTypes.headers
    | MessageDone

  (* Stateful incremental HTTP/1.1 request parser (reusable across keep-alive requests). *)
  type request_parser

  (* Stateful incremental HTTP/1.1 response parser (reusable across keep-alive responses). *)
  type response_parser

  (* `newRequestParser limits` allocates a sans-I/O HTTP/1.1 request parser enforcing `limits`. *)
  val newRequestParser : HttpLimits.limits -> request_parser

  (* `feedRequest (p, slice)` feeds arbitrary incoming bytes into `p` (1-byte chunk invariant) and returns parsed events.

     Raises: `HttpError.Error` (`RequestSmuggling`, `InvalidHeader`, `InvalidFraming`, `LimitExceeded`) on wire violations. *)
  val feedRequest : request_parser * Word8VectorSlice.slice -> request_head event list

  (* `newResponseParser (limits, {requestMethod})` allocates a sans-I/O HTTP/1.1 response parser knowing `requestMethod` (e.g. `HEAD` has no response body). *)
  val newResponseParser : HttpLimits.limits * {requestMethod : HttpTypes.method} -> response_parser

  (* `feedResponse (p, slice)` feeds incoming response bytes into `p` and returns parsed events. *)
  val feedResponse : response_parser * Word8VectorSlice.slice -> response_head event list

  (* `eofResponse p` signals transport EOF to `p` (completing close-delimited responses or raising `UnexpectedEof` if truncated). *)
  val eofResponse : response_parser -> response_head event list

  (* `serializeRequestHead req` formats an RFC 9112 request line + headers (injecting `Host` if absent and framing `Content-Length` or `Transfer-Encoding: chunked`). *)
  val serializeRequestHead : HttpTypes.request -> Word8Vector.vector

  (* `serializeResponseHead resp` formats an RFC 9112 status line + headers. *)
  val serializeResponseHead : HttpTypes.response -> Word8Vector.vector

  (* `encodeChunk bytes` encodes a single RFC 9112 chunked transfer-coding chunk (`<hex>\r\n<data>\r\n`). *)
  val encodeChunk : Word8Vector.vector -> Word8Vector.vector

  (* `finalChunk trailersOpt` encodes the terminating `0\r\n` chunk with optional trailer fields and final `\r\n`. *)
  val finalChunk : HttpTypes.headers option -> Word8Vector.vector
end
