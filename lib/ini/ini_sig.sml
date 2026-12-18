(* High-level multi-dialect INI data model, parsing, dialect-aware lookups,
   interpolation, typed getters, `lib/pretty` layout, `lib/json` bridge,
   diff/merge, and atomic file persistence.

   Preserves section order and multi-valued key order while supporting
   dialect-specific case folding, `[section "subsection"]`, Freedesktop
   localized keys `Key[locale]`, systemd empty-reset, Git typed values, and
   Python `BasicInterpolation` / `ExtendedInterpolation`.

   Area: Data formats *)
signature INI =
sig
  (* A logical section identifier (`Root` for entries before the first `[section]`,
     or `Section` with optional Git-style `subsection`). Pure `eqtype`. *)
  datatype section_key =
      Root
    | Section of {name : string, subsection : string option}

  (* A single key-value entry in an INI section. Pure `eqtype`.

     Preserves original key spelling, optional PHP array key suffix, raw value,
     and decoded value (`NONE` for valueless keys under `ValuelessAsNone`). *)
  type entry = {
    key : string,
    arrayKey : IniStream.array_key option,
    value : string option,
    rawValue : string option
  }

  (* A section paired with its ordered entries. Pure `eqtype`. *)
  type section = {
    header : section_key,
    entries : entry list
  }

  (* Policy mapping an INI document into `Json.value`. *)
  datatype json_multi_policy =
      JsonLastValue    (* Map each key to its last string value (or `Json.Null` if valueless). *)
    | JsonArrayOnMulti (* Emit a JSON string for single values and a JSON array for multi-values. *)
    | JsonAlwaysArray  (* Always emit a JSON array of values for every key. *)

  (* Semantic syntax roles for `lib/pretty`-annotated INI rendering. *)
  datatype role =
      SectionRole
    | SubsectionRole
    | KeyRole
    | DelimiterRole
    | ValueRole
    | CommentRole
    | PunctRole

  (* Structural differences produced by `Ini.diff`. Pure `eqtype`. *)
  datatype diff_entry =
      AddedSection of section_key
    | RemovedSection of section_key
    | AddedKey of section_key * string * string list
    | RemovedKey of section_key * string * string list
    | ChangedKey of section_key * string * string list * string list

  (* A parsed INI document retaining its active `IniConfig.config` semantics,
     ordered sections, and ordered entries. *)
  type document

  (* ---- Parsing & empty construction ---- *)

  (* `empty cfg` creates an empty INI document governed by `cfg`. *)
  val empty : IniConfig.config -> document

  (* `parse s` parses a UTF-8 INI document from `s` under `IniConfig.default`.

     Raises: `IniPos.IniError` on lexical, syntax, UTF-8, duplicate, or limit errors.

     Example: `Ini.get (Ini.parse "[db]\nhost = localhost\n", Ini.sec "db", "host") = SOME "localhost"` *)
  val parse : string -> document

  (* `parseWith cfg s` parses an INI document from `s` under `cfg`. *)
  val parseWith : IniConfig.config -> string -> document

  (* `parseBytes cfg bytes` parses an INI document from encoded `bytes`
     (auto-detecting UTF-8/UTF-16/UTF-32 BOM or using `cfg`'s encoding). *)
  val parseBytes : IniConfig.config -> Word8Vector.vector -> document

  (* `parseFile cfg path` reads and parses an INI document from `path`. *)
  val parseFile : IniConfig.config -> string -> document

  (* `configOf d` returns the `IniConfig.config` governing `d`. *)
  val configOf : document -> IniConfig.config

  (* ---- Section key helpers ---- *)

  (* `sec name` constructs `Section {name = name, subsection = NONE}`. *)
  val sec : string -> section_key

  (* `subsec (name, sub)` constructs `Section {name = name, subsection = SOME sub}`. *)
  val subsec : string * string -> section_key

  (* ---- Dialect-aware inspection & lookup ---- *)

  (* `sections d` returns all section keys in document order. *)
  val sections : document -> section_key list

  (* `toList d` returns every section and its ordered entries. *)
  val toList : document -> section list

  (* `hasSection (d, s)` is `true` iff section `s` exists in `d` (honoring `d`'s case rules). *)
  val hasSection : document * section_key -> bool

  (* `entries (d, s)` returns the ordered entries of section `s` (or `[]` if absent). *)
  val entries : document * section_key -> entry list

  (* `keys (d, s)` returns the distinct key names in section `s` in first-seen order. *)
  val keys : document * section_key -> string list

  (* `hasKey (d, s, k)` is `true` iff key `k` exists in section `s` (or `[DEFAULT]` if enabled). *)
  val hasKey : document * section_key * string -> bool

  (* `get (d, s, k)` returns the effective string value of `(s, k)`, or `NONE`.

     Uses the last occurrence for multi-valued keys, consults `[DEFAULT]` when
     enabled, and applies `IniInterp` when interpolation is enabled in `d`.

     Raises: `IniPos.IniError` on interpolation cycle/syntax/missing errors. *)
  val get : document * section_key * string -> string option

  (* `getRaw (d, s, k)` returns the raw uninterpolated entry value (`SOME NONE`
     for a valueless key, `SOME (SOME v)` for a valued key, `NONE` if absent). *)
  val getRaw : document * section_key * string -> string option option

  (* `getAll (d, s, k)` returns every value bound to `(s, k)` in document order. *)
  val getAll : document * section_key * string -> string list

  (* `getOr (d, s, k, fallback)` returns `v` if `get (d, s, k) = SOME v`, else `fallback`. *)
  val getOr : document * section_key * string * string -> string

  (* `resolveWith opts d` returns a new document with every entry interpolated
     eagerly under `opts` (useful for freezing Python `Basic`/`Extended` configs). *)
  val resolveWith : IniInterp.options -> document -> document

  (* ---- Typed value getters (dialect-aware) ---- *)

  (* `getBool (d, s, k)` parses a dialect-aware boolean at `(s, k)`.

     In `Freedesktop` mode accepts strictly `"true"` / `"false"`. In other
     dialects accepts case-insensitive `"true"`/`"yes"`/`"on"`/`"1"` and
     `"false"`/`"no"`/`"off"`/`"0"` (plus PHP `"none"` and Git empty = `false`).

     Raises: `IniPos.IniError` (`TypeMismatch`) if present but not a valid boolean. *)
  val getBool : document * section_key * string -> bool option

  (* `getInt (d, s, k)` parses a signed decimal/hex/octal `int` at `(s, k)`.

     Raises: `IniPos.IniError` (`TypeMismatch`) if present but unparseable or out of range. *)
  val getInt : document * section_key * string -> int option

  (* `getIntInf (d, s, k)` parses an arbitrary-precision signed `IntInf.int`. *)
  val getIntInf : document * section_key * string -> IntInf.int option

  (* `getGitInt (d, s, k)` parses a Git integer with optional `k`/`m`/`g`
     (1024^1 / 1024^2 / 1024^3) unit suffix as `IntInf.int`. *)
  val getGitInt : document * section_key * string -> IntInf.int option

  (* `getReal (d, s, k)` parses an IEEE-754 floating-point number at `(s, k)`. *)
  val getReal : document * section_key * string -> real option

  (* `getList sep (d, s, k)` splits the value at `(s, k)` by separator `sep`
     (honoring `\<sep>` escape in `Freedesktop` mode and trimming items). *)
  val getList : char -> document * section_key * string -> string list option

  (* `getLocalized (d, s, k, locale)` looks up a localized Freedesktop key.

     Follows Desktop Entry section 5 fallback order (`lang_COUNTRY@MOD` ->
     `lang_COUNTRY` -> `lang@MOD` -> `lang` -> unlocalized `k`), stripping any
     `.ENCODING` suffix. *)
  val getLocalized : document * section_key * string * string -> string option

  (* ---- Pure functional document updates, merge & diff ---- *)

  (* `set (d, s, k, v)` sets `(s, k)` to `SOME v` (replacing existing entries for `k`). *)
  val set : document * section_key * string * string -> document

  (* `setAll (d, s, k, vs)` replaces all entries for `(s, k)` with multi-values `vs`. *)
  val setAll : document * section_key * string * string list -> document

  (* `add (d, s, k, v)` appends an entry `(k, SOME v)` to section `s`. *)
  val add : document * section_key * string * string -> document

  (* `remove (d, s, k)` removes every entry for key `k` in section `s`. *)
  val remove : document * section_key * string -> document

  (* `removeSection (d, s)` removes section `s` entirely. *)
  val removeSection : document * section_key -> document

  (* `merge (base, overlay)` merges `overlay` onto `base` (overlay sections and
     keys override or append according to `base`'s config). *)
  val merge : document * document -> document

  (* `diff (oldDoc, newDoc)` lists structural differences between two documents. *)
  val diff : document * document -> diff_entry list

  (* ---- Encoding, atomic file writing & Pretty layout ---- *)

  (* `encode d` encodes `d` using `IniConfig.emitFor (IniConfig.dialectOf (configOf d))`. *)
  val encode : document -> string

  (* `encodeWith opts d` encodes `d` under explicit emission options `opts`. *)
  val encodeWith : IniConfig.emit_config -> document -> string

  (* `toBytes opts d` encodes `d` into bytes under `#encoding opts` (with optional BOM). *)
  val toBytes : IniConfig.emit_config -> document -> Word8Vector.vector

  (* `writeFile opts path d` atomically writes `d` to `path` via sibling temp
     file and atomic rename (`FileIo.writeBytesAtomic`). *)
  val writeFile : IniConfig.emit_config -> string -> document -> unit

  (* `toDoc opts d` constructs a syntax-annotated `Pretty.doc` for `d`. *)
  val toDoc : IniConfig.emit_config -> document -> role Pretty.doc

  (* `pretty width d` renders `d` laid out at column width `width`. *)
  val pretty : int -> document -> string

  (* `prettyWith opts width d` renders `d` under `opts` at width `width`. *)
  val prettyWith : IniConfig.emit_config -> int -> document -> string

  (* ---- Bidirectional `lib/json` bridge ---- *)

  (* `toJson policy d` converts `d` into a two-level `Json.value` object.

     Maps section names (using `"section.subsection"` for Git subsections and
     `""` for root entries) to key-value objects under `policy`. *)
  val toJson : json_multi_policy -> document -> Json.value

  (* `fromJson cfg j` constructs an `Ini.document` governed by `cfg` from a
     two-level `Json.Object` (section -> key -> scalar or array of scalars).

     Raises: `IniPos.IniError` (`Serialization`) if `j` is not a valid INI shape. *)
  val fromJson : IniConfig.config -> Json.value -> document

  (* ---- Deterministic equality & total ordering ---- *)

  (* `equal (a, b)` tests semantic document equality honoring `a`'s case rules. *)
  val equal : document * document -> bool

  (* `compare (a, b)` defines a deterministic total order over INI documents. *)
  val compare : document * document -> order
end
