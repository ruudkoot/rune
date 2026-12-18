(* Source positions, spans, and structured diagnostics for lib/toml,
   delegating generic position/span/caret rendering to SourcePos (lib/source). *)

(* Implements: TOML_POS *)
structure TomlPos :> TOML_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | ControlChar
    | DuplicateKey
    | TableRedefinition
    | ImmutableInlineTable
    | VersionError
    | IntegerOverflow
    | DateTimeError
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  exception TomlError of error

  val start : pos = SourcePos.start
  val emptySpan : span = SourcePos.emptySpan

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Utf8 => "Utf8"
    | ControlChar => "ControlChar"
    | DuplicateKey => "DuplicateKey"
    | TableRedefinition => "TableRedefinition"
    | ImmutableInlineTable => "ImmutableInlineTable"
    | VersionError => "VersionError"
    | IntegerOverflow => "IntegerOverflow"
    | DateTimeError => "DateTimeError"
    | Limit => "Limit"
    | Path => "Path"
    | Patch => "Patch"
    | Serialization => "Serialization"
    | Io => "Io"

  val formatPos = SourcePos.formatPos
  val formatError = SourcePos.formatDiagnostic categoryName
  val formatErrorWithSource = SourcePos.formatDiagnosticWithSource categoryName
end
