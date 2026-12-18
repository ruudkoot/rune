(* Strict RFC 4180 CSV and TSV parser, serializer, streaming row fold,
   zero-copy byte-slice column scanner, and automatic column-type inference.

   Area: Text and terminals *)
signature CSV =
sig
  (* ---- Types & Exceptions ---- *)

  (* Inferred primitive column type for schema-free CSV ingestion. *)
  datatype inferred_type =
      TInt       (* 63-bit immediate integer (`int`). *)
    | TInt64     (* 64-bit signed integer (`Int64.int`). *)
    | TReal      (* IEEE-754 binary64 floating-point (`real`). *)
    | TBool      (* Boolean (`true`/`false`, `1`/`0`). *)
    | TDate      (* ISO-8601 civil date (`YYYY-MM-DD`). *)
    | TString    (* UTF-8 or raw byte string fallback. *)

  (* Inferred column descriptor produced by `inferSchema`. *)
  type inferred_col = {
    name : string,        (* Column header name or synthetic `col_N`. *)
    colType : inferred_type, (* Widest non-null type seen across sampled rows. *)
    nullable : bool       (* `true` if any sampled cell matched a missing sentinel. *)
  }

  (* Configurable RFC 4180 parser and DoS-limit options. *)
  type options = {
    delim : char,               (* Field separator, e.g. `#","` or `#"\t"`. *)
    quote : char,               (* Field quote character, typically `#"\""`. *)
    hasHeader : bool,           (* `true` when the first non-empty record is a header. *)
    trimWhitespace : bool,      (* Trim leading/trailing ASCII whitespace outside quotes. *)
    missingTokens : string list, (* Tokens recognized as missing during inference/typed scan. *)
    maxRows : int,              (* Maximum data rows allowed before raising `CsvError`. *)
    maxFields : int,            (* Maximum fields per row allowed before raising `CsvError`. *)
    maxCellBytes : int          (* Maximum byte length of a single cell. *)
  }

  (* Parsed table consisting of optional header names and data rows. *)
  type table = {
    headers : string vector,    (* Column headers (empty vector when `hasHeader = false`). *)
    rows : string vector vector (* Rectangular or ragged row payload. *)
  }

  (* Raised on malformed quoting, truncated escape, or DoS limit violations. *)
  exception CsvError of string

  (* ---- Default Options ---- *)

  (* Standard RFC 4180 comma-separated options with headers enabled and bounded limits. *)
  val defaultOptions : options

  (* Tab-separated (`#"\t"`) options with headers enabled and bounded limits. *)
  val tsvOptions : options

  (* ---- Parsing & Streaming ---- *)

  (* `parseString opts text` parses all CSV records in `text` under `opts`.

     Raises: `CsvError` on malformed input or if row, field, or cell limits are exceeded. *)
  val parseString : options -> string -> table

  (* `parseFile opts path` reads and parses the CSV file at `path` under `opts`.

     Raises: `CsvError` on malformed input or limit violations; `IO.Io` if `path` cannot be read. *)
  val parseFile : options -> string -> table

  (* `foldString opts f init text` streams records from `text` without materializing all rows, passing `(headers, rowIdx, fields, acc)` to `f`.

     Raises: `CsvError` on malformed input or limit violations. *)
  val foldString : options -> (string vector * int * string vector * 'a -> 'a) -> 'a -> string -> 'a

  (* `foldFile opts f init path` streams records directly from the file at `path`, passing `(headers, rowIdx, fields, acc)` to `f`.

     Raises: `CsvError` on malformed input or limit violations; `IO.Io` on file errors. *)
  val foldFile : options -> (string vector * int * string vector * 'a -> 'a) -> 'a -> string -> 'a

  (* `scanSlices opts f init text` performs single-pass zero-copy `Substring.substring` scanning over `text` for high-throughput typed column ingest.

     Raises: `CsvError` on malformed input or limit violations. *)
  val scanSlices : options -> (int * Substring.substring vector * 'a -> 'a) -> 'a -> string -> 'a

  (* ---- Schema Inference & Serialization ---- *)

  (* `inferSchema {options, sampleRows} text` inspects up to `sampleRows` rows of `text` and infers column names, widest primitive types, and nullability.

     Raises: `CsvError` on malformed input or if `sampleRows < 0`. *)
  val inferSchema : {options : options, sampleRows : int} -> string -> inferred_col list

  (* `isMissing opts s` is `true` iff `s` matches one of `#missingTokens opts`. *)
  val isMissing : options -> string -> bool

  (* `toString opts tbl` serializes `tbl` as RFC 4180 CSV text using `#delim opts`, `#quote opts`, and `#hasHeader opts`. *)
  val toString : options -> table -> string

  (* `toFile opts path tbl` writes `tbl` as RFC 4180 CSV text to `path`.

     Raises: `IO.Io` if `path` cannot be written. *)
  val toFile : options -> string -> table -> unit
end
