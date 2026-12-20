(* Source positions and structured diagnostics for RFC 4180 CSV/TSV parsing.

   Implements: CSV_POS *)
structure CsvPos :> CSV_POS =
struct
  type pos = SourcePos.pos
  type span = SourcePos.span

  datatype error_kind =
      SyntaxError
    | LimitError
    | IoError

  type error_info = {
    kind : error_kind,
    code : string,
    message : string,
    span : span
  }

  exception CsvError of error_info

  fun kindToString SyntaxError = "SyntaxError"
    | kindToString LimitError = "LimitError"
    | kindToString IoError = "IoError"

  fun formatError ({kind, code, message, span} : error_info) : string =
    SourcePos.formatDiagnostic kindToString
      {category = kind, code = code, message = message, span = span, context = NONE}
end
