(* HTML source positions, spans, and structured diagnostics. *)

(* Implements: HTML_POS *)
structure HtmlPos :> HTML_POS =
struct
  type pos = {byteOffset : int, line : int, column : int}
  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Tokenize
    | TreeBuild
    | Encoding
    | Limit
    | Serialization
    | Validation

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span
  }

  exception HtmlError of error

  val start : pos = {byteOffset = 0, line = 1, column = 1}

  fun formatPos ({line, column, ...} : pos) =
    Int.toString line ^ ":" ^ Int.toString column

  fun categoryName c =
    case c of
      Tokenize => "Tokenize"
    | TreeBuild => "TreeBuild"
    | Encoding => "Encoding"
    | Limit => "Limit"
    | Serialization => "Serialization"
    | Validation => "Validation"

  fun formatError ({category, code, message, span} : error) =
    let
      val src = case #source span of SOME s => s ^ ":" | NONE => ""
    in
      src ^ formatPos (#startPos span) ^ ": [" ^ categoryName category ^ "/" ^ code ^ "] " ^ message
    end
end
