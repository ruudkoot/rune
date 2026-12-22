(* Structured error codes, positions, and exceptions for `lib/graphio`.

   Area: Data formats *)
signature GRAPH_IO_ERROR =
sig
  (* Machine-readable classification of graph format I/O errors. *)
  datatype error_code =
      SyntaxError        (* Malformed input syntax, unexpected token, or truncated record. *)
    | ValidationError    (* Invalid configuration, limit, or semantic constraint violation. *)
    | LimitExceeded      (* Input size, nesting depth, node, edge, or attribute count exceeded cap. *)
    | UnsupportedFeature (* Input uses an unsupported format variant or feature. *)
    | IoError            (* Underlying file or stream read/write failure. *)

  (* Structured error payload carrying code, format name, message, and optional position. *)
  type error_info = {
    code : error_code,
    format : string,
    message : string,
    pos : SourcePos.pos option
  }

  (* Raised on decoding, encoding, validation, or resource-limit failures in `lib/graphio`. *)
  exception GraphIoError of error_info

  (* `codeToString c` formats `c` as its canonical constructor name.

     Example: `codeToString LimitExceeded = "LimitExceeded"` *)
  val codeToString : error_code -> string

  (* `formatError info` formats `info` as a single human-readable diagnostic string.

     Example: `formatError {code = SyntaxError, format = "GML", message = "bad key", pos = NONE} = "[GML/SyntaxError] bad key"` *)
  val formatError : error_info -> string

  (* `fail (code, format, msg)` raises `GraphIoError` with `pos = NONE`.

     Raises: `GraphIoError` always. *)
  val fail : error_code * string * string -> 'a

  (* `failAt (code, format, msg, p)` raises `GraphIoError` with `pos = SOME p`.

     Raises: `GraphIoError` always. *)
  val failAt : error_code * string * string * SourcePos.pos -> 'a
end
