(* High-level YAML 1.2.2 / 1.1 data values, parsing, encoding, `lib/pretty`
   syntax-annotated layout, and strict RFC 8259 `lib/json` interoperability.

   Mapping keys may be arbitrary YAML values (preserving source order), integers
   are arbitrary-precision `IntInf.int`, binary blobs use `Word8Vector.vector`,
   and YAML 1.1 timestamps bridge cleanly to `lib/calendar`. Because `value`
   contains IEEE-754 `real`, total deterministic `equal` and `compare` functions
   are provided explicitly.

   Area: Data formats *)
signature YAML =
sig
  (* A YAML 1.1 `!!timestamp` value backed by `lib/calendar`. *)
  datatype timestamp =
      Date of CivilDate.t
    | PlainDateTime of DateTime.plain
    | ZonedDateTime of {instant : DateTime.instant, offsetSec : int}

  (* A resolved YAML data value. *)
  datatype value =
      Null
    | Bool of bool
    | Int of IntInf.int
    | Float of real
    | String of string
    | Bytes of Word8Vector.vector
    | Timestamp of timestamp
    | Seq of value list
    | Map of (value * value) list

  (* Semantic syntax roles for `lib/pretty`-annotated YAML rendering. *)
  datatype role =
      KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | NullRole
    | TagRole
    | AnchorRole
    | AliasRole
    | CommentRole
    | PunctRole
    | DirectiveRole

  (* ---- Parsing ---- *)

  (* `parse s` parses a single YAML 1.2.2 document from `s` under `YamlConfig.default`.

     Raises: `YamlPos.YamlError` on syntax, schema, cyclic-alias, duplicate-key,
     multi-document, or limit errors.

     Example: `Yaml.equal (Yaml.parse "a: 1\nb: true\n", Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1)), (Yaml.String "b", Yaml.Bool true)])` *)
  val parse : string -> value

  (* `parseWith cfg s` parses a single YAML document from `s` under `cfg`. *)
  val parseWith : YamlConfig.config -> string -> value

  (* `parseAll s` parses all documents in multi-document YAML stream `s`. *)
  val parseAll : string -> value list

  (* `parseAllWith cfg s` parses all documents in `s` under `cfg`. *)
  val parseAllWith : YamlConfig.config -> string -> value list

  (* `parseBytes cfg bytes` parses a single YAML document from raw `bytes`. *)
  val parseBytes : YamlConfig.config -> Word8Vector.vector -> value

  (* `parseAllBytes cfg bytes` parses all YAML documents from raw `bytes`. *)
  val parseAllBytes : YamlConfig.config -> Word8Vector.vector -> value list

  (* `parseFile cfg path` parses a single YAML document from file `path`. *)
  val parseFile : YamlConfig.config -> string -> value

  (* `parseAllFile cfg path` parses all YAML documents from file `path`. *)
  val parseAllFile : YamlConfig.config -> string -> value list

  (* `fromNode cfg doc` resolves a `YamlNode.document` into a `value`,
     applying schema resolution, bounded alias expansion, and opt-in `<<` merges. *)
  val fromNode : YamlConfig.config -> YamlNode.document -> value

  (* `toNode v` converts `v` into a clean `YamlNode.node` with optimal styles. *)
  val toNode : value -> YamlNode.node

  (* ---- Encoding, atomic file writing, and Pretty layout ---- *)

  (* `encode v` encodes `v` as a UTF-8 YAML 1.2.2 string using `YamlConfig.defaultEmit`.

     Example: `Yaml.equal (Yaml.parse (Yaml.encode (Yaml.String "true")), Yaml.String "true")` *)
  val encode : value -> string

  (* `encodeWith opts v` encodes `v` using explicit emission options `opts`. *)
  val encodeWith : YamlConfig.emit_config -> value -> string

  (* `encodeAll vs` encodes a list of documents separated by `---` markers. *)
  val encodeAll : value list -> string

  (* `encodeAllWith opts vs` encodes `vs` under explicit emission options `opts`. *)
  val encodeAllWith : YamlConfig.emit_config -> value list -> string

  (* `writeFile opts path v` atomically writes `v` to `path` via temp file
     and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : YamlConfig.emit_config -> string -> value -> unit

  (* `writeAllFile opts path vs` atomically writes multi-document stream `vs` to `path`. *)
  val writeAllFile : YamlConfig.emit_config -> string -> value list -> unit

  (* `toDoc opts v` builds a syntax-annotated `Pretty.doc` for `v`. *)
  val toDoc : YamlConfig.emit_config -> value -> role Pretty.doc

  (* `pretty width v` renders `v` laid out cleanly at column width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith opts width v` renders `v` under `opts` at column width `width`. *)
  val prettyWith : YamlConfig.emit_config -> int -> value -> string

  (* ---- JSON (RFC 8259) interoperability over lib/json ---- *)

  (* `fromJson j` converts a `Json.value` losslessly into a `Yaml.value`.

     Example: `Yaml.equal (Yaml.fromJson (Json.Bool true), Yaml.Bool true)` *)
  val fromJson : Json.value -> value

  (* `toJson v` converts `v` into a `Json.value`.

     Stringifies non-string keys, Base64-encodes `Bytes`, ISO-formats
     `Timestamp`, and maps non-finite floats to `Json.Null`. *)
  val toJson : value -> Json.value

  (* `toJsonStrict v` converts `v` into a `Json.value` strictly.

     Raises: `YamlPos.YamlError` (`Serialization`) on non-string mapping keys,
     non-finite floats, `Bytes`, or `Timestamp` values. *)
  val toJsonStrict : value -> Json.value

  (* ---- Total equality, ordering, and typed accessors ---- *)

  (* `equal (a, b)` is deterministic YAML value equality (`NaN = NaN`, exact
     `IntInf` vs `Float` distinction, ordered mapping equality). *)
  val equal : value * value -> bool

  (* `compare (a, b)` defines a strict total order over all YAML values. *)
  val compare : value * value -> order

  (* `isNull v` is `true` iff `v` is `Null`. *)
  val isNull : value -> bool

  (* `toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`. *)
  val toBool : value -> bool option

  (* `toInt v` returns `SOME n` if `v` is `Int i` fitting in `int`, or `NONE`. *)
  val toInt : value -> int option

  (* `toIntInf v` returns `SOME i` if `v` is `Int i`, or `NONE`. *)
  val toIntInf : value -> IntInf.int option

  (* `toReal v` returns `SOME x` if `v` is `Float x` (or exact `Int` convertible to `real`), or `NONE`. *)
  val toReal : value -> real option

  (* `toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`. *)
  val toStringVal : value -> string option

  (* `toBytes v` returns `SOME b` if `v` is `Bytes b`, or `NONE`. *)
  val toBytes : value -> Word8Vector.vector option

  (* `toTimestamp v` returns `SOME ts` if `v` is `Timestamp ts`, or `NONE`. *)
  val toTimestamp : value -> timestamp option

  (* `toSeq v` returns `SOME xs` if `v` is `Seq xs`, or `NONE`. *)
  val toSeq : value -> value list option

  (* `toMap v` returns `SOME kvs` if `v` is `Map kvs`, or `NONE`. *)
  val toMap : value -> (value * value) list option

  (* `getField (k, v)` looks up string key `k` in mapping `v`. *)
  val getField : string * value -> value option

  (* `getKey (k, v)` looks up arbitrary YAML key `k` in mapping `v` via `equal`. *)
  val getKey : value * value -> value option

  (* `getIndex (i, v)` returns element `i` (0-based) of sequence `v`, or `NONE`. *)
  val getIndex : int * value -> value option

  (* `getIn (ks, v)` walks nested string mapping keys `ks` inside `v`. *)
  val getIn : string list * value -> value option

  (* `keys v` returns the list of keys if `v` is a `Map`, or `[]` otherwise. *)
  val keys : value -> value list
end
