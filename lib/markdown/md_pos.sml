(* Markdown source positions, structured errors, and lint warnings,
   delegating generic position/span/caret formatting to SourcePos (lib/source). *)

(* Implements: MD_POS *)
structure MdPos :> MD_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_category =
      Syntax
    | Frontmatter
    | Utf8
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  type error = error_category SourcePos.diagnostic

  datatype warning_kind =
      BrokenRefLink
    | DuplicateLinkDef
    | UnusedLinkDef
    | BrokenFootnoteRef
    | DuplicateFootnoteDef
    | SkippedHeadingLevel
    | UnclosedFence
    | EmptyLinkTarget

  type warning = {
    kind : warning_kind,
    code : string,
    message : string,
    span : span
  }

  exception MdError of error

  val start : pos = SourcePos.start
  val emptySpan : span = SourcePos.emptySpan

  val formatPos = SourcePos.formatPos

  fun formatSourcePos ({startPos, endPos, ...} : span) =
    formatPos startPos ^ "-" ^ formatPos endPos

  fun categoryName c =
    case c of
      Syntax => "Syntax"
    | Frontmatter => "Frontmatter"
    | Utf8 => "Utf8"
    | Limit => "Limit"
    | Path => "Path"
    | Patch => "Patch"
    | Serialization => "Serialization"
    | Io => "Io"

  fun warningName k =
    case k of
      BrokenRefLink => "BrokenRefLink"
    | DuplicateLinkDef => "DuplicateLinkDef"
    | UnusedLinkDef => "UnusedLinkDef"
    | BrokenFootnoteRef => "BrokenFootnoteRef"
    | DuplicateFootnoteDef => "DuplicateFootnoteDef"
    | SkippedHeadingLevel => "SkippedHeadingLevel"
    | UnclosedFence => "UnclosedFence"
    | EmptyLinkTarget => "EmptyLinkTarget"

  val formatError = SourcePos.formatDiagnostic categoryName

  val formatErrorWithSource = SourcePos.formatDiagnosticWithSource categoryName

  fun formatWarning ({kind, code, message, span} : warning) =
    let
      val src = case #source span of SOME s => s ^ ":" | NONE => ""
    in
      src ^ formatPos (#startPos span) ^ ": warning [" ^ warningName kind ^ "/" ^ code ^ "] " ^ message
    end
end
