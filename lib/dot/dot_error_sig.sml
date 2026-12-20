(* Structured error codes, spans, and exceptions for `lib/dot`.

   Area: Data formats *)
signature DOT_ERROR =
sig
  (* Machine-readable classification for DOT lexing, parsing, attribute, and conversion errors. *)
  datatype error_code =
      LexError         (* Malformed token, unterminated string, or unbalanced HTML string. *)
    | ParseError       (* Unexpected token or grammar violation in DOT input. *)
    | HtmlError        (* Malformed HTML-like label, mismatched tag, or unknown entity. *)
    | AttrError        (* Invalid or out-of-range Graphviz attribute value. *)
    | XdotError        (* Malformed xdot drawing operation stream. *)
    | DocError         (* Invalid CST edit target or document mismatch. *)
    | GraphError       (* Incompatible graph topology or conversion failure. *)
    | LimitExceeded    (* Input exceeded configured `DotLimits.limits` resource caps. *)
    | InvalidArgument  (* Caller supplied negative limits or invalid configuration. *)

  (* Raised on DOT lexing, parsing, attribute, xdot, CST, or limit errors. *)
  exception DotError of {
    code : error_code,
    message : string,
    span : SourcePos.span option
  }

  (* `codeToString c` formats `c` as its canonical constructor name.

     Example: `DotError.codeToString DotError.ParseError = "ParseError"` *)
  val codeToString : error_code -> string

  (* `format err` formats a `DotError` payload with optional source position.

     Example: `DotError.format {code = DotError.LexError, message = "bad", span = NONE} = "LexError: bad"` *)
  val format : {code : error_code, message : string, span : SourcePos.span option} -> string

  (* `fail (c, msg)` raises `DotError {code = c, message = msg, span = NONE}`.

     Raises: `DotError` always. *)
  val fail : error_code * string -> 'a

  (* `failAt (c, msg, sp)` raises `DotError {code = c, message = msg, span = SOME sp}`.

     Raises: `DotError` always. *)
  val failAt : error_code * string * SourcePos.span -> 'a
end
