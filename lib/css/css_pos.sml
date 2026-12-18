(* Implements: CSS_POS *)
structure CssPos :> CSS_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Syntax
    | Selector
    | Media
    | Limit
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  exception CssError of error

  val start = SourcePos.start
  val emptySpan = SourcePos.emptySpan

  fun categoryName c =
    case c of
        Lexical => "Lexical"
      | Syntax => "Syntax"
      | Selector => "Selector"
      | Media => "Media"
      | Limit => "Limit"
      | Serialization => "Serialization"
      | Io => "Io"

  val formatPos = SourcePos.formatPos
  fun formatError e = SourcePos.formatDiagnostic categoryName e
  fun formatErrorWithSource (src, e) = SourcePos.formatDiagnosticWithSource categoryName (src, e)
end
