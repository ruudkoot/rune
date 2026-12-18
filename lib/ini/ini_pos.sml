(* Source positions, spans, and structured diagnostics for lib/ini,
   delegating generic position/span/caret rendering to SourcePos (lib/source). *)

(* Implements: INI_POS *)
structure IniPos :> INI_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | Encoding
    | DuplicateSection
    | DuplicateKey
    | MissingSectionHeader
    | InvalidSectionName
    | InvalidKeyName
    | InterpolationCycle
    | InterpolationSyntax
    | InterpolationMissing
    | TypeMismatch
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  exception IniError of error

  val start : pos = SourcePos.start
  val emptySpan : span = SourcePos.emptySpan

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | Syntax => "Syntax"
    | Utf8 => "Utf8"
    | Encoding => "Encoding"
    | DuplicateSection => "DuplicateSection"
    | DuplicateKey => "DuplicateKey"
    | MissingSectionHeader => "MissingSectionHeader"
    | InvalidSectionName => "InvalidSectionName"
    | InvalidKeyName => "InvalidKeyName"
    | InterpolationCycle => "InterpolationCycle"
    | InterpolationSyntax => "InterpolationSyntax"
    | InterpolationMissing => "InterpolationMissing"
    | TypeMismatch => "TypeMismatch"
    | Limit => "Limit"
    | Path => "Path"
    | Patch => "Patch"
    | Serialization => "Serialization"
    | Io => "Io"

  val formatPos = SourcePos.formatPos
  val formatError = SourcePos.formatDiagnostic categoryName
  val formatErrorWithSource = SourcePos.formatDiagnosticWithSource categoryName
end
