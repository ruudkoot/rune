(* Source positions, spans, and structured diagnostics for lib/sgml
   (delegating to `SourcePos`). *)
structure SgmlPos :> SGML_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Syntax
    | Declaration
    | Dtd
    | Validity
    | Entity
    | Catalog
    | Link
    | Concur
    | Encoding
    | Limit
    | EntityBoundary
    | Serialization

  type error = error_category SourcePos.diagnostic

  exception SgmlError of error

  val start = SourcePos.start
  val emptySpan = SourcePos.emptySpan
  val spanAt = SourcePos.spanAt
  val spanBetween = SourcePos.spanBetween

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Declaration => "Declaration"
    | Dtd => "Dtd"
    | Validity => "Validity"
    | Entity => "Entity"
    | Catalog => "Catalog"
    | Link => "Link"
    | Concur => "Concur"
    | Encoding => "Encoding"
    | Limit => "Limit"
    | EntityBoundary => "EntityBoundary"
    | Serialization => "Serialization"

  val formatPos = SourcePos.formatPos
  fun formatError e = SourcePos.formatDiagnostic categoryName e
  fun formatErrorWithSource (src : string) (e : error) : string =
    SourcePos.formatDiagnosticWithSource categoryName (src, e)
end
