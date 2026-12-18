(* XML source positions and structured errors (delegating to `SourcePos`). *)

(* Implements: XML_POS *)
structure XmlPos :> XML_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | WellFormedness
    | Namespace
    | Validity
    | Encoding
    | Normalization
    | Limit
    | ExternalEntity
    | Serialization

  type error = error_category SourcePos.diagnostic

  exception XmlError of error

  val start = SourcePos.start
  val emptySpan = SourcePos.emptySpan
  val spanAt = SourcePos.spanAt
  val spanBetween = SourcePos.spanBetween

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | WellFormedness => "WellFormedness"
    | Namespace => "Namespace"
    | Validity => "Validity"
    | Encoding => "Encoding"
    | Normalization => "Normalization"
    | Limit => "Limit"
    | ExternalEntity => "ExternalEntity"
    | Serialization => "Serialization"

  val formatPos = SourcePos.formatPos
  fun formatError e = SourcePos.formatDiagnostic categoryName e
  fun formatErrorWithSource (src, e) = SourcePos.formatDiagnosticWithSource categoryName (src, e)
end
