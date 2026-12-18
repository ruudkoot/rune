(* High-level TOML 1.1.0 / 1.0.0 data values, parsing, encoding, `lib/pretty`
   syntax-annotated layout, `lib/json` interoperability, and native `toml-test`
   tagged-JSON codecs.

   Tables preserve key insertion order, integers are arbitrary-precision
   `IntInf.int`, floats are IEEE-754 `real`, and all four TOML temporal types
   bridge directly to `lib/calendar` via `TomlDateTime`. Because `value`
   contains `real`, deterministic total `equal` and `compare` functions are
   provided explicitly.

   Area: Data formats *)
signature TOML =
sig
  (* A resolved TOML data value. *)
  datatype value =
      Bool of bool
    | Int of IntInf.int
    | Float of real
    | String of string
    | OffsetDateTime of TomlDateTime.offset_datetime
    | LocalDateTime of TomlDateTime.local_datetime
    | LocalDate of TomlDateTime.local_date
    | LocalTime of TomlDateTime.local_time
    | Array of value list
    | Table of (string * value) list

  (* Alias for a TOML table's ordered key-value entries. *)
  type table = (string * value) list

  (* Policy governing `Json.Null` when converting from `lib/json` to TOML. *)
  datatype null_policy =
      RejectNull        (* Raise `TomlPos.TomlError` (`Serialization`) on any `Json.Null`. *)
    | OmitNullFields    (* Omit object fields whose value is `Json.Null`; reject null array items. *)
    | NullAsEmptyString (* Convert `Json.Null` to `Toml.String ""`. *)

  (* Semantic syntax roles for `lib/pretty`-annotated TOML rendering. *)
  datatype role =
      TableHeaderRole
    | KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | DateTimeRole
    | CommentRole
    | PunctRole

  (* ---- Parsing ---- *)

  (* `parse s` parses a TOML 1.1.0 document from `s` under `TomlConfig.default`,
     returning the root `Table` value.

     Raises: `TomlPos.TomlError` on syntax, UTF-8, provenance, date-time, or
     limit errors.

     Example: `Toml.equal (Toml.parse "port = 8080\n", Toml.Table [("port", Toml.Int (IntInf.fromInt 8080))])` *)
  val parse : string -> value

  (* `parseWith cfg s` parses a TOML document from `s` under `cfg`. *)
  val parseWith : TomlConfig.config -> string -> value

  (* `parseTable cfg s` parses a TOML document under `cfg` and returns its root
     table entries directly. *)
  val parseTable : TomlConfig.config -> string -> table

  (* `parseBytes cfg bytes` parses a TOML document from UTF-8 `bytes`. *)
  val parseBytes : TomlConfig.config -> Word8Vector.vector -> value

  (* `parseFile cfg path` reads and parses a TOML document from `path`. *)
  val parseFile : TomlConfig.config -> string -> value

  (* ---- Encoding, atomic file writing, and Pretty layout ---- *)

  (* `encode v` encodes a root `Table` value `v` as a UTF-8 TOML 1.1.0 string
     using `TomlConfig.defaultEmit`.

     Raises: `TomlPos.TomlError` (`Serialization`) if `v` is not a `Table` or
     contains ill-formed UTF-8 strings or duplicate keys.

     Example: `Toml.equal (Toml.parse (Toml.encode (Toml.Table [("a", Toml.Bool true)])), Toml.Table [("a", Toml.Bool true)])` *)
  val encode : value -> string

  (* `encodeWith opts v` encodes `v` under explicit emission options `opts`. *)
  val encodeWith : TomlConfig.emit_config -> value -> string

  (* `encodeTable opts tbl` encodes top-level table entries `tbl` under `opts`. *)
  val encodeTable : TomlConfig.emit_config -> table -> string

  (* `writeFile opts path v` atomically writes `v` to `path` via sibling temp
     file and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : TomlConfig.emit_config -> string -> value -> unit

  (* `toDoc opts v` builds a syntax-annotated `Pretty.doc` for `v`. *)
  val toDoc : TomlConfig.emit_config -> value -> role Pretty.doc

  (* `pretty width v` renders `v` laid out cleanly at column width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith opts width v` renders `v` under `opts` at column width `width`. *)
  val prettyWith : TomlConfig.emit_config -> int -> value -> string

  (* ---- JSON (RFC 8259) and official toml-test tagged-JSON bridges ---- *)

  (* `toJson v` converts `v` into a plain `Json.value` (ISO-formatting temporal
     values as strings and mapping non-finite floats to `Json.Null`). *)
  val toJson : value -> Json.value

  (* `toJsonStrict v` converts `v` into a `Json.value`, raising
     `TomlPos.TomlError` (`Serialization`) on non-finite floats or temporal
     values that have no native JSON type. *)
  val toJsonStrict : value -> Json.value

  (* `fromJson policy j` converts a `Json.value` into a `Toml.value` under
     `policy` (preserving integer vs. float distinction from `Json.Number`). *)
  val fromJson : null_policy -> Json.value -> value

  (* `fromJsonStrict j` converts a root `Json.Object` with no `Json.Null`
     descendants into a `Toml.value`.

     Raises: `TomlPos.TomlError` (`Serialization`) if `j` is not a `Json.Object`
     or contains any `Json.Null`. *)
  val fromJsonStrict : Json.value -> value

  (* `toTaggedJson v` converts `v` into the official `toml-test` v2 tagged JSON
     representation (`{"type": "...", "value": "..."}` leaves). *)
  val toTaggedJson : value -> Json.value

  (* `fromTaggedJson j` decodes an official `toml-test` v2 tagged JSON document
     into a `Toml.value`.

     Raises: `TomlPos.TomlError` (`Syntax` or `DateTimeError`) on invalid
     tagged-JSON structure or values. *)
  val fromTaggedJson : Json.value -> value

  (* ---- Total equality, ordering, and typed accessors ---- *)

  (* `equal (a, b)` tests deterministic structural TOML value equality.

     Treats `NaN = NaN`, distinguishes `Int` from `Float`, compares temporal
     kinds and offset styles strictly, and ignores table key order. *)
  val equal : value * value -> bool

  (* `equalSemantic (a, b)` tests `toml-test` semantic value equivalence.

     Compares `OffsetDateTime` by UTC instant, treats `NaN = NaN` and
     `-0.0 = +0.0`, and ignores table key order. *)
  val equalSemantic : value * value -> bool

  (* `compare (a, b)` defines a strict total order over all TOML values. *)
  val compare : value * value -> order

  (* `toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`. *)
  val toBool : value -> bool option

  (* `toInt v` returns `SOME n` if `v` is `Int i` fitting in `int`, or `NONE`. *)
  val toInt : value -> int option

  (* `toIntInf v` returns `SOME i` if `v` is `Int i`, or `NONE`. *)
  val toIntInf : value -> IntInf.int option

  (* `toReal v` returns `SOME x` if `v` is `Float x`, or `NONE`. *)
  val toReal : value -> real option

  (* `toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`. *)
  val toStringVal : value -> string option

  (* `toOffsetDateTime v` returns `SOME dt` if `v` is `OffsetDateTime dt`, or `NONE`. *)
  val toOffsetDateTime : value -> TomlDateTime.offset_datetime option

  (* `toLocalDateTime v` returns `SOME dt` if `v` is `LocalDateTime dt`, or `NONE`. *)
  val toLocalDateTime : value -> TomlDateTime.local_datetime option

  (* `toLocalDate v` returns `SOME d` if `v` is `LocalDate d`, or `NONE`. *)
  val toLocalDate : value -> TomlDateTime.local_date option

  (* `toLocalTime v` returns `SOME t` if `v` is `LocalTime t`, or `NONE`. *)
  val toLocalTime : value -> TomlDateTime.local_time option

  (* `toArray v` returns `SOME xs` if `v` is `Array xs`, or `NONE`. *)
  val toArray : value -> value list option

  (* `toTable v` returns `SOME kvs` if `v` is `Table kvs`, or `NONE`. *)
  val toTable : value -> table option

  (* `getField (k, v)` looks up key `k` in table `v`, or `NONE`. *)
  val getField : string * value -> value option

  (* `getIndex (i, v)` returns element `i` (0-based) of array `v`, or `NONE`. *)
  val getIndex : int * value -> value option

  (* `getIn (ks, v)` walks nested table keys `ks` inside `v`. *)
  val getIn : string list * value -> value option

  (* `keys v` returns the key names in insertion order if `v` is a `Table`, or `[]`. *)
  val keys : value -> string list
end
