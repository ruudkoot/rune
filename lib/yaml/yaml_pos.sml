(* Source positions, spans, and structured diagnostics for lib/yaml,
   delegating generic position/span/caret rendering to SourcePos (lib/source). *)

(* Implements: YAML_POS *)
structure YamlPos :> YAML_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Syntax
    | Directive
    | Tag
    | Anchor
    | Alias
    | CyclicAlias
    | DuplicateKey
    | Schema
    | Encoding
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  exception YamlError of error

  val start : pos = SourcePos.start
  val emptySpan : span = SourcePos.emptySpan

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Directive => "Directive"
    | Tag => "Tag"
    | Anchor => "Anchor"
    | Alias => "Alias"
    | CyclicAlias => "CyclicAlias"
    | DuplicateKey => "DuplicateKey"
    | Schema => "Schema"
    | Encoding => "Encoding"
    | Limit => "Limit"
    | Path => "Path"
    | Patch => "Patch"
    | Serialization => "Serialization"
    | Io => "Io"

  val formatPos = SourcePos.formatPos
  val formatError = SourcePos.formatDiagnostic categoryName
  val formatErrorWithSource = SourcePos.formatDiagnosticWithSource categoryName
end
