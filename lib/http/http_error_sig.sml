(* Structured HTTP/1.1, HTTP/2, HTTP/3, WebSocket, and client/server error
   classification.

   Area: Networking and protocols

   See also: `HTTP_LIMITS`, `HTTP_TYPES` *)
signature HTTP_ERROR =
sig
  (* Machine-distinguishable category of an HTTP failure. *)
  datatype kind =
      InvalidUri
    | InvalidHeader
    | InvalidFraming
    | RequestSmuggling
    | ProtocolError
    | HpackError
    | QpackError
    | StreamError of IntInf.int
    | ConnectionError of IntInf.int
    | LimitExceeded
    | DecompressionError
    | TooManyRedirects
    | WebSocketError
    | TimedOut
    | UnexpectedEof
    | Closed
    | Unsupported

  (* Full HTTP error payload with category, stable short code, and human-readable message. *)
  type error = {
    kind : kind,
    code : string,
    message : string
  }

  (* Raised on HTTP wire framing, header validation, protocol, decompression, redirect, or limit errors. *)
  exception Error of error

  (* `fail (kind, code, message)` raises `Error {kind = kind, code = code, message = message}`. *)
  val fail : kind * string * string -> 'a

  (* `toString err` formats `err` as a diagnostic string (`"[CODE] message"`).

     Example: `HttpError.toString {kind = HttpError.InvalidHeader, code = "HTTP-HDR", message = "bad"} = "[HTTP-HDR] bad"` *)
  val toString : error -> string
end
