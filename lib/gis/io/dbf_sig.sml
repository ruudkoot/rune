(* dBase III/IV/V (`.dbf`) tabular reader, writer, and O(1)-memory row streamer
   with `.cpg` and LDID character encoding support via `lib/encoding`.

   Area: Geospatial and GIS

   See also: `SHAPEFILE`, `GIS_LIMITS`, `ENCODING` *)
signature DBF =
sig
  (* Supported dBase field types. *)
  datatype field_type =
      CharField     (* `'C'` fixed-width character string. *)
    | NumericField  (* `'N'` decimal integer or fixed-point number. *)
    | FloatField    (* `'F'` ASCII floating-point number. *)
    | LogicalField  (* `'L'` single-byte boolean (`T`/`F`/`?`). *)
    | DateField     (* `'D'` 8-byte `YYYYMMDD` calendar date. *)
    | MemoField     (* `'M'` 10-byte block pointer into optional `.dbt` memo file. *)

  (* Schema descriptor for one dBase column. *)
  type field_desc = {
    name : string,
    fieldType : field_type,
    length : int,
    decimals : int
  }

  (* Typed cell value decoded from or encoded into a dBase record. *)
  datatype value =
      DbfNull
    | DbfString of string
    | DbfInt of IntInf.int
    | DbfFloat of real
    | DbfBool of bool
    | DbfDate of {year : int, month : int, day : int}
    | DbfMemo of string

  (* Header metadata of a dBase table. *)
  type header = {
    version : int,
    lastUpdate : {year : int, month : int, day : int},
    recordCount : int,
    headerBytes : int,
    recordBytes : int,
    ldid : Word8.word,
    encoding : Encoding.scheme,
    fields : field_desc vector
  }

  (* A single dBase table row with deletion flag and column-aligned values. *)
  type row = {
    deleted : bool,
    values : value vector
  }

  (* Complete in-memory dBase table. *)
  type table = {
    header : header,
    rows : row vector
  }

  (* Options for reading a `.dbf` file with optional `.cpg` codepage and `.dbt` memo source. *)
  type read_options = {
    limits : GisLimits.limits,
    cpg : string option,
    defaultEncoding : Encoding.scheme,
    includeDeleted : bool,
    memo : ByteSource.source option
  }

  (* Options for writing a `.dbf` file. *)
  type write_options = {
    encoding : Encoding.scheme,
    version : int,
    lastUpdate : {year : int, month : int, day : int} option,
    memoSink : ByteSink.sink option
  }

  (* Default read options using `GisLimits.defaults`, `Encoding.Windows1252` fallback, skipping deleted rows.

     Example: `not (#includeDeleted Dbf.defaultReadOptions)` *)
  val defaultReadOptions : read_options

  (* Default write options using `Encoding.Utf8` and dBase III version `0x03`.

     Example: `#version Dbf.defaultWriteOptions = 0x03` *)
  val defaultWriteOptions : write_options

  (* ---- Codepage and LDID mapping ---- *)

  (* `parseCodepage text` resolves a `.cpg` codepage string (e.g. `"UTF-8"`, `"CP1252"`, `"SJIS"`) to `Encoding.scheme`.

     Example: `Dbf.parseCodepage "UTF-8" = SOME Encoding.Utf8 andalso Dbf.parseCodepage "CP1252" = SOME Encoding.Windows1252` *)
  val parseCodepage : string -> Encoding.scheme option

  (* `codepageName enc` returns the canonical `.cpg` identifier string for `enc`.

     Example: `Dbf.codepageName Encoding.Utf8 = "UTF-8"` *)
  val codepageName : Encoding.scheme -> string

  (* `schemeFromLdid b` maps a dBase header LDID byte `b` to an `Encoding.scheme`, or `NONE` if unset/unknown.

     Example: `Dbf.schemeFromLdid 0wx03 = SOME Encoding.Windows1252` *)
  val schemeFromLdid : Word8.word -> Encoding.scheme option

  (* `schemeToLdid enc` returns the dBase LDID byte for `enc` (`0wx00` when represented via `.cpg` such as UTF-8).

     Example: `Dbf.schemeToLdid Encoding.Windows1252 = 0wx03` *)
  val schemeToLdid : Encoding.scheme -> Word8.word

  (* ---- Schema and value helpers ---- *)

  (* `makeField (name, ftype, len, dec)` validates and constructs a `field_desc`.

     Raises: `GisError.GisError` with `FormatError` on invalid field name, length, or decimal count.

     Example: `#length (Dbf.makeField ("NAME", Dbf.CharField, 32, 0)) = 32` *)
  val makeField : string * field_type * int * int -> field_desc

  (* `rowToAssoc (fields, r)` pairs column names with cell values for row `r`. *)
  val rowToAssoc : field_desc vector * row -> (string * value) list

  (* `valueToJson v` converts a `Dbf.value` to its corresponding `Json.value`. *)
  val valueToJson : value -> Json.value

  (* `equalValue (a, b)` compares two `Dbf.value` values using `Real.==` for floats.

     Example: `Dbf.equalValue (Dbf.DbfFloat 1.5, Dbf.DbfFloat 1.5)` *)
  val equalValue : value * value -> bool

  (* ---- Whole-table decoding and encoding ---- *)

  (* `decode bytes` decodes a `.dbf` byte vector using `defaultReadOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `let val fs = Vector.fromList [Dbf.makeField ("ID", Dbf.NumericField, 5, 0)] val bytes = Dbf.encode (fs, [{deleted = false, values = Vector.fromList [Dbf.DbfInt (IntInf.fromInt 42)]}]) val t = Dbf.decode bytes in Vector.length (#rows t) = 1 end` *)
  val decode : Word8Vector.vector -> table

  (* `decodeWith opts bytes` decodes a `.dbf` byte vector under explicit `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeWith : read_options -> Word8Vector.vector -> table

  (* `readSource opts src` reads an entire `.dbf` table from `ByteSource.source` `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readSource : read_options -> ByteSource.source -> table

  (* `encode (fields, rows)` encodes `fields` and `rows` into a `.dbf` byte vector using `defaultWriteOptions`.

     Raises: `GisError.GisError` with `FormatError` on schema or value mismatch. *)
  val encode : field_desc vector * row list -> Word8Vector.vector

  (* `encodeWith opts (fields, rows)` encodes `fields` and `rows` into a `.dbf` byte vector under `opts`.

     Raises: `GisError.GisError` with `FormatError` on schema or value mismatch. *)
  val encodeWith : write_options -> field_desc vector * row list -> Word8Vector.vector

  (* `writeToSink opts sink (fields, rows)` writes `fields` and `rows` to `sink`.

     Raises: `GisError.GisError` with `FormatError` on schema or value mismatch. *)
  val writeToSink : write_options -> ByteSink.sink -> field_desc vector * row list -> unit

  (* ---- O(1)-memory streaming reader and writer ---- *)

  (* Pull-based constant-memory `.dbf` row reader. *)
  type reader

  (* Push-based constant-memory `.dbf` row writer. *)
  type writer

  (* `openReader opts src` parses the `.dbf` header from `src` and verifies table size bounds before reading rows.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openReader : read_options -> ByteSource.source -> reader

  (* `readerHeader r` returns the parsed header metadata of `r`. *)
  val readerHeader : reader -> header

  (* `nextRow r` reads and decodes the next row from `r`, or `NONE` at EOF.

     Raises: `GisError.GisError` with `FormatError` if record bytes are malformed. *)
  val nextRow : reader -> row option

  (* `readRowAt (r, index)` seeks directly to 0-based record `index` in `r` and decodes it.

     Raises: `GisError.GisError` with `FormatError` if `index` is out of range or `r` is closed. *)
  val readRowAt : reader * int -> row

  (* `foldRows opts src f init` folds `f` left-to-right over every row in `src` in O(1) memory.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val foldRows : read_options -> ByteSource.source -> (row * 'a -> 'a) -> 'a -> 'a

  (* `closeReader r` marks `r` closed (idempotent; does not close caller's `ByteSource.source`). *)
  val closeReader : reader -> unit

  (* `openWriter opts sink fields` writes the `.dbf` header and field descriptors to `sink`.

     Raises: `GisError.GisError` with `FormatError` on invalid schema. *)
  val openWriter : write_options -> ByteSink.sink -> field_desc vector -> writer

  (* `writeRow (w, r)` encodes and appends row `r` to `w`.

     Raises: `GisError.GisError` with `FormatError` if `w` is closed or row length mismatches schema. *)
  val writeRow : writer * row -> unit

  (* `closeWriter w` appends the `0x1A` EOF marker, backpatches `recordCount` if `sink` is seekable, and flushes. *)
  val closeWriter : writer -> unit
end
