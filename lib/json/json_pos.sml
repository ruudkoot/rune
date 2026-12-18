(* Source positions, spans, and structured diagnostics for lib/json,
   delegating generic position/span/caret rendering to SourcePos (lib/source). *)

(* Implements: JSON_POS *)
structure JsonPos :> JSON_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | DuplicateKey
    | DialectError
    | Limit
    | Pointer
    | Patch
    | PatchTestFailed
    | Path
    | Canonical
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  exception JsonError of error

  val start : pos = SourcePos.start
  val emptySpan : span = SourcePos.emptySpan

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Utf8 => "Utf8"
    | DuplicateKey => "DuplicateKey"
    | DialectError => "DialectError"
    | Limit => "Limit"
    | Pointer => "Pointer"
    | Patch => "Patch"
    | PatchTestFailed => "PatchTestFailed"
    | Path => "Path"
    | Canonical => "Canonical"
    | Serialization => "Serialization"
    | Io => "Io"

  val formatPos = SourcePos.formatPos
  val formatError = SourcePos.formatDiagnostic categoryName
  val formatErrorWithSource = SourcePos.formatDiagnosticWithSource categoryName
end
