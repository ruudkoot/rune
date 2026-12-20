(* Source positions and structured diagnostics for RFC 4180 CSV/TSV parsing.

   Area: Data formats *)
signature CSV_POS =
sig
  (* Alias to `SourcePos.pos`. *)
  type pos = SourcePos.pos

  (* Alias to `SourcePos.span`. *)
  type span = SourcePos.span

  (* CSV error categories. *)
  datatype error_kind =
      SyntaxError (* Malformed CSV syntax, quoting, or configuration. *)
    | LimitError  (* Configured row, field, cell, or input byte limit exceeded. *)
    | IoError     (* File or stream I/O failure. *)

  (* Structured CSV diagnostic payload. *)
  type error_info = {
    kind : error_kind,  (* Error classification. *)
    code : string,      (* Short diagnostic code, e.g. `"CSV-SYNTAX-QUOTE"`. *)
    message : string,   (* Human-readable diagnostic message. *)
    span : span         (* Source location where the error occurred. *)
  }

  (* Raised on malformed CSV input or violated resource limits. *)
  exception CsvError of error_info

  (* `formatError err` renders `err` with its source span, category, and code.

     Example: `let val p = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = 1, column = 1} in String.isSubstring "SyntaxError" (CsvPos.formatError {kind = CsvPos.SyntaxError, code = "E1", message = "bad", span = {source = NONE, startPos = p, endPos = p}}) end` *)
  val formatError : error_info -> string
end
