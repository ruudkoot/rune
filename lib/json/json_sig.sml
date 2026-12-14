(* JSON (RFC 8259) with opt-in JSONC and JSON5 dialects, NDJSON and RFC 7464
   sequences, RFC 8785 JCS canonicalization, `lib/pretty` layout, exact decimal
   semantic equality, and typed accessors.

   Default reading (`decode` and `parse`) is strict RFC 8259 in UTF-8: no
   comments, no trailing commas, no single quotes, no NaN, and no lone
   surrogates. Numbers preserve their exact lexical spelling in `Number of
   string`, and objects preserve source member order.

   Area: Data formats *)
signature JSON =
sig
  (* A JSON value. *)
  datatype value =
      Null
    | Bool of bool
    | Number of string             (* as written: `-? int frac? exp?` of the RFC's grammar *)
    | String of string             (* UTF-8 *)
    | Array of value list
    | Object of (string * value) list

  (* Semantic syntax roles for `lib/pretty`-annotated JSON rendering. *)
  datatype role =
      KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | NullRole
    | CommentRole
    | PunctRole

  (* What `decode` raises: the byte offset where the text stops being JSON,
     and what is wrong there. *)
  exception Syntax of int * string

  (* How deeply arrays and objects may nest in a text `decode` reads.

     Example: `Json.maxDepth = 512` *)
  val maxDepth : int

  (* ---- Core RFC 8259 decoding & encoding (existing API, 100% preserved) ---- *)

  (* `decode s` is the value the JSON text `s` is.

     Raises: `Syntax` if `s` is not one JSON value with only blanks around
     it, or nests deeper than `maxDepth`.

     Example: `Json.decode " [1, \"two\", null] " = Json.Array [Json.Number "1", Json.String "two", Json.Null]` *)
  val decode : string -> value

  (* `encode v` is `v` written as compact JSON text: no blank between
     tokens, `"`, `\` and the control characters escaped, the rest of the
     UTF-8 of strings left as it is.

     A byte of a string that is not part of its UTF-8 is written as the
     character of the same number, `\u00XX`, as Latin-1 would read it: JSON
     text holds characters, not bytes, and so a file name or a message in
     another encoding can still be written.

     Raises: `Domain` if a `Number` is not a number of the RFC's grammar.

     Example: `Json.encode (Json.Object [("a", Json.Array [Json.Bool true, Json.String "\n"])]) = "{\"a\":[true,\"\\n\"]}"`

     Example: `Json.encode (Json.String "caf\233") = "\"caf\\u00E9\""` *)
  val encode : value -> string

  (* `encodeIndented n v` is `v` written as JSON text with each element and
     member on a line of its own, indented by `n` blanks a level.

     Raises: `Domain` where `encode` would.

     Example: `Json.encodeIndented 2 (Json.Array [Json.Null]) = "[\n  null\n]"` *)
  val encodeIndented : int -> value -> string

  (* `int i` is the number `i`.

     Example: `Json.int ~3 = Json.Number "-3"` *)
  val int : int -> value

  (* `intInf i` is the integer `i`, without a host-width restriction.

     Example: `Json.intInf (IntInf.fromInt ~3) = Json.Number "-3"` *)
  val intInf : IntInf.int -> value

  (* `toInt v` is the integer `v` is, when it is a `Number` with no
     fraction or exponent that fits an `int`; `NONE` otherwise.

     Example: `Json.toInt (Json.Number "-42") = SOME ~42 andalso Json.toInt (Json.Number "4.2") = NONE` *)
  val toInt : value -> int option

  (* `toIntInf v` is the integer of a number with no fraction or exponent.

     Example: `Json.toIntInf (Json.Number "2147483647") = IntInf.fromString "2147483647"` *)
  val toIntInf : value -> IntInf.int option

  (* `member (name, v)` is the value of the first member called `name` of
     the object `v`, or `NONE` when `v` is not an object or has none.

     Example: `Json.member ("b", Json.Object [("a", Json.Null), ("b", Json.Bool false)]) = SOME (Json.Bool false)` *)
  val member : string * value -> value option

  (* ---- Extended parsing (rich `JsonPos` errors, JSONC/JSON5, NDJSON/7464) ---- *)

  (* `parse s` parses a single strict RFC 8259 JSON value with rich `JsonPos` errors.

     Raises: `JsonPos.JsonError` on syntax, UTF-8, or limit errors.

     Example: `Json.equal (Json.parse "{\"a\":1.0}", Json.Object [("a", Json.Number "1")])` *)
  val parse : string -> value

  (* `parseWith cfg s` parses a single value from `s` under `cfg` (RFC 8259, JSONC, or JSON5). *)
  val parseWith : JsonConfig.config -> string -> value

  (* `parseBytes cfg bytes` parses a single value from UTF-8 `bytes` under `cfg`. *)
  val parseBytes : JsonConfig.config -> Word8Vector.vector -> value

  (* `parseFile cfg path` reads and parses a JSON/JSONC/JSON5 file from `path`. *)
  val parseFile : JsonConfig.config -> string -> value

  (* `parseLines cfg s` parses an NDJSON / JSON Lines string into a value list. *)
  val parseLines : JsonConfig.config -> string -> value list

  (* `parseSeq cfg s` parses an RFC 7464 JSON Text Sequence (`0x1E` RS-delimited). *)
  val parseSeq : JsonConfig.config -> string -> value list

  (* ---- Extended encoding, RFC 8785 JCS, `lib/pretty` & atomic file writing ---- *)

  (* `encodeWith opts v` encodes `v` under explicit emission options `opts`. *)
  val encodeWith : JsonConfig.emit_config -> value -> string

  (* `encodeCanonical v` encodes `v` per RFC 8785 (JSON Canonicalization Scheme).

     Sorts object keys by UTF-16 code units and formats numbers per ECMAScript
     shortest-decimal rules. Raises `JsonPos.JsonError` (`Canonical`) on
     non-finite JSON5 numbers.

     Example: `Json.encodeCanonical (Json.Object [("b", Json.Number "1.00"), ("a", Json.Number "-0.0")]) = "{\"a\":0,\"b\":1}"` *)
  val encodeCanonical : value -> string

  (* `encodeLines vs` encodes `vs` as newline-delimited NDJSON. *)
  val encodeLines : value list -> string

  (* `encodeSeq vs` encodes `vs` as an RFC 7464 `0x1E` JSON Text Sequence. *)
  val encodeSeq : value list -> string

  (* `writeFile opts path v` atomically writes `v` to `path` via a sibling
     temporary file, `BinIO.flushOut`, and `OS.FileSys.rename`. *)
  val writeFile : JsonConfig.emit_config -> string -> value -> unit

  (* `toDoc opts v` builds a syntax-annotated `Pretty.doc` for `v`. *)
  val toDoc : JsonConfig.emit_config -> value -> role Pretty.doc

  (* `pretty width v` renders `v` laid out cleanly at column width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith opts width v` renders `v` under `opts` at column width `width`. *)
  val prettyWith : JsonConfig.emit_config -> int -> value -> string

  (* ---- Exact decimal semantic equality, ordering & typed accessors ---- *)

  (* `equalNumber (a, b)` compares two JSON numeric lexemes exactly in decimal.

     Example: `Json.equalNumber ("1.00", "1e0") andalso Json.equalNumber ("-0.0", "0")` *)
  val equalNumber : string * string -> bool

  (* `compareNumber (a, b)` orders two JSON numeric lexemes exactly in decimal. *)
  val compareNumber : string * string -> order

  (* `equal (a, b)` tests semantic JSON equality (exact decimal number equality
     and key-order-independent object equality). *)
  val equal : value * value -> bool

  (* `compare (a, b)` defines a strict total semantic order over `value`. *)
  val compare : value * value -> order

  (* `isNull v` is `true` iff `v` is `Null`. *)
  val isNull : value -> bool

  (* `toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`. *)
  val toBool : value -> bool option

  (* `toReal v` parses `Number s` as IEEE-754 `real`, or `NONE`. *)
  val toReal : value -> real option

  (* `toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`. *)
  val toStringVal : value -> string option

  (* `toArray v` returns `SOME xs` if `v` is `Array xs`, or `NONE`. *)
  val toArray : value -> value list option

  (* `toObject v` returns `SOME ms` if `v` is `Object ms`, or `NONE`. *)
  val toObject : value -> (string * value) list option

  (* `getField (k, v)` looks up member `k` in object `v`, or `NONE`. *)
  val getField : string * value -> value option

  (* `getIndex (i, v)` returns element `i` (0-based) of array `v`, or `NONE`. *)
  val getIndex : int * value -> value option

  (* `getIn (ks, v)` walks nested object keys `ks` inside `v`. *)
  val getIn : string list * value -> value option

  (* `keys v` returns member names in source order if `v` is `Object`, else `[]`. *)
  val keys : value -> string list
end
