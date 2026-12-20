(* Structured error codes, spans, and exceptions for `lib/dot`.

   Implements: DOT_ERROR *)
structure DotError :> DOT_ERROR =
struct
  datatype error_code =
      LexError
    | ParseError
    | HtmlError
    | AttrError
    | XdotError
    | DocError
    | GraphError
    | LimitExceeded
    | InvalidArgument

  exception DotError of {
    code : error_code,
    message : string,
    span : SourcePos.span option
  }

  fun codeToString LexError = "LexError"
    | codeToString ParseError = "ParseError"
    | codeToString HtmlError = "HtmlError"
    | codeToString AttrError = "AttrError"
    | codeToString XdotError = "XdotError"
    | codeToString DocError = "DocError"
    | codeToString GraphError = "GraphError"
    | codeToString LimitExceeded = "LimitExceeded"
    | codeToString InvalidArgument = "InvalidArgument"

  fun format {code, message, span} =
    case span of
      NONE => codeToString code ^ ": " ^ message
    | SOME sp => SourcePos.formatSpan sp ^ ": " ^ codeToString code ^ ": " ^ message

  fun fail (code, message) =
    raise DotError {code = code, message = message, span = NONE}

  fun failAt (code, message, sp) =
    raise DotError {code = code, message = message, span = SOME sp}
end
