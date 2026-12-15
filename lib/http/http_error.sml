(* HttpError: Structured HTTP error categories and formatting (docs/plans/lib/http.md, M4).

   Implements: HTTP_ERROR *)
structure HttpError :> HTTP_ERROR =
struct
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

  type error = {
    kind : kind,
    code : string,
    message : string
  }

  exception Error of error

  fun fail (kind, code, message) =
    raise Error {kind = kind, code = code, message = message}

  fun toString ({code, message, ...} : error) : string =
    "[" ^ code ^ "] " ^ message
end
