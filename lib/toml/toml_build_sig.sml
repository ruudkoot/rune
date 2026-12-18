(* Validating SML '97 combinators for constructing TOML values and styled
   tables/documents guaranteed to serialize as valid TOML 1.1.0 / 1.0.0.

   Every combinator validates UTF-8 strings, duplicate table keys, and temporal
   year bounds eagerly.

   Area: Data formats *)
signature TOML_BUILD =
sig
  (* ---- Toml.value combinators ---- *)

  (* `bool b` constructs `Toml.Bool b`. *)
  val bool : bool -> Toml.value

  (* `int n` constructs `Toml.Int (IntInf.fromInt n)`. *)
  val int : int -> Toml.value

  (* `intInf n` constructs `Toml.Int n`. *)
  val intInf : IntInf.int -> Toml.value

  (* `real x` constructs `Toml.Float x`. *)
  val real : real -> Toml.value

  (* `str s` constructs a validated UTF-8 `Toml.String s`.

     Raises: `TomlPos.TomlError` (`Utf8`) if `s` is ill-formed UTF-8. *)
  val str : string -> Toml.value

  (* `offsetDateTime dt` constructs `Toml.OffsetDateTime dt`. *)
  val offsetDateTime : TomlDateTime.offset_datetime -> Toml.value

  (* `localDateTime dt` constructs `Toml.LocalDateTime dt`. *)
  val localDateTime : TomlDateTime.local_datetime -> Toml.value

  (* `localDate d` constructs `Toml.LocalDate d` after checking `0000..9999`. *)
  val localDate : TomlDateTime.local_date -> Toml.value

  (* `localTime t` constructs `Toml.LocalTime t`. *)
  val localTime : TomlDateTime.local_time -> Toml.value

  (* `array vs` constructs `Toml.Array vs`. *)
  val array : Toml.value list -> Toml.value

  (* `field (k, v)` creates a validated single-entry table fragment `[(k, v)]`.

     Raises: `TomlPos.TomlError` (`Utf8`) if `k` is ill-formed UTF-8. *)
  val field : string * Toml.value -> Toml.table

  (* `optField (k, vo)` creates `[(k, v)]` when `vo = SOME v`, or `[]`. *)
  val optField : string * Toml.value option -> Toml.table

  (* `table fragments` builds a `Toml.Table` by concatenating fragments and
     rejecting duplicate keys.

     Raises: `TomlPos.TomlError` (`DuplicateKey`) on repeated keys.

     Example: `case Toml.getField ("name", TomlBuild.table [TomlBuild.field ("name", TomlBuild.str "rune")]) of SOME v => Toml.equal (v, Toml.String "rune") | NONE => false` *)
  val table : Toml.table list -> Toml.value

  (* `arrayOfTables tables` constructs a `Toml.Array` of table values. *)
  val arrayOfTables : Toml.table list list -> Toml.value

  (* ---- Key & quoting helpers ---- *)

  (* `isBareKey s` is `true` iff `s` is non-empty and consists solely of ASCII
     letters, digits, `_`, and `-`.

     Example: `TomlBuild.isBareKey "serde_json-2" andalso not (TomlBuild.isBareKey "a.b")` *)
  val isBareKey : string -> bool

  (* `formatKey s` emits `s` as a bare key when legal, else as a properly
     escaped basic quoted key.

     Example: `TomlBuild.formatKey "a.b" = "\"a.b\""` *)
  val formatKey : string -> string

  (* `formatDottedKey ks` joins key segments `ks` with `.` using `formatKey`. *)
  val formatDottedKey : string list -> string
end
