(* Source positions and structured errors for HTML5 (delegating to `SourcePos`). *)

(* Implements: HTML_POS *)
structure HtmlPos :> HTML_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Tokenize
    | TreeBuild
    | Encoding
    | Validation
    | Limit
    | Serialization

  type error = error_category SourcePos.diagnostic

  exception HtmlError of error

  val start = SourcePos.start
  val emptySpan = SourcePos.emptySpan
  val spanAt = SourcePos.spanAt
  val spanBetween = SourcePos.spanBetween

  fun categoryName c =
    case c of
        Tokenize => "Tokenize"
      | TreeBuild => "TreeBuild"
      | Encoding => "Encoding"
      | Validation => "Validation"
      | Limit => "Limit"
      | Serialization => "Serialization"

  val formatPos = SourcePos.formatPos
  fun formatError e = SourcePos.formatDiagnostic categoryName e
  fun formatErrorWithSource (src, e) = SourcePos.formatDiagnosticWithSource categoryName (src, e)
end
