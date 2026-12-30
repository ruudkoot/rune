(* Validating SML '97 creation combinators for TOML values (M5). *)

(* Implements: TOML_BUILD *)
structure TomlBuild :> TOML_BUILD =
struct
  fun bool b = Toml.Bool b
  fun int n = Toml.Int (IntInf.fromInt n)
  fun intInf n = Toml.Int n
  fun real x = Toml.Float x

  fun str s =
    (TomlEmitter.validateUtf8 s; Toml.String s)

  fun offsetDateTime dt =
    let
      val _ = TomlDateTime.formatOffsetDateTime dt
    in
      Toml.OffsetDateTime dt
    end

  fun localDateTime dt =
    let
      val _ = TomlDateTime.formatLocalDateTime dt
    in
      Toml.LocalDateTime dt
    end

  fun localDate d =
    let
      val _ = TomlDateTime.formatLocalDate d
    in
      Toml.LocalDate d
    end

  fun localTime t = Toml.LocalTime t
  fun array vs = Toml.Array vs

  fun field (k, v) =
    (TomlEmitter.validateUtf8 k; [(k, v)])

  fun optField (_, NONE) = []
    | optField (k, SOME v) = field (k, v)

  fun table frags =
    let
      val all = List.concat frags
      fun check (seen, []) = ()
        | check (seen, (k, _) :: rest) =
            (TomlEmitter.validateUtf8 k;
             case StringMap.find (seen, k) of
               SOME () =>
                 raise TomlPos.TomlError {
                   category = TomlPos.DuplicateKey,
                   code = "B001",
                   message = "duplicate key in TomlBuild.table: " ^ k,
                   span = TomlPos.emptySpan,
                   context = NONE
                 }
             | NONE => check (StringMap.insert (seen, k, ()), rest))
      val () = check (StringMap.empty, all)
    in
      Toml.Table all
    end

  fun arrayOfTables ts =
    Toml.Array (List.map table ts)

  val isBareKey = TomlEmitter.isBareKey
  val formatKey = TomlEmitter.formatKey
  val formatDottedKey = TomlEmitter.formatDottedKey
end
