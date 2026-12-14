(* Validating SML '97 creation combinators over `Json.value`.

   Validates UTF-8 strings, finite numbers, RFC 8259 numeric grammar, and
   duplicate object keys eagerly.

   Area: Data formats *)
signature JSON_BUILD =
sig
  (* The JSON `null` value. *)
  val null : Json.value

  (* `bool b` constructs `Json.Bool b`. *)
  val bool : bool -> Json.value

  (* `int n` constructs `Json.int n`. *)
  val int : int -> Json.value

  (* `intInf n` constructs `Json.intInf n`. *)
  val intInf : IntInf.int -> Json.value

  (* `real x` formats finite IEEE-754 `x` as `Json.Number`.

     Raises: `JsonPos.JsonError` (`Serialization`) if `x` is `NaN` or infinite. *)
  val real : real -> Json.value

  (* `number s` validates `s` against RFC 8259 number grammar and returns `Json.Number s`. *)
  val number : string -> Json.value

  (* `str s` constructs a validated UTF-8 `Json.String s`.

     Raises: `JsonPos.JsonError` (`Utf8`) if `s` is ill-formed UTF-8. *)
  val str : string -> Json.value

  (* `array vs` constructs `Json.Array vs`. *)
  val array : Json.value list -> Json.value

  (* `field (k, v)` creates a validated single-member object fragment `[(k, v)]`. *)
  val field : string * Json.value -> (string * Json.value) list

  (* `optField (k, vo)` creates `[(k, v)]` when `vo = SOME v`, or `[]`. *)
  val optField : string * Json.value option -> (string * Json.value) list

  (* `object fragments` builds a `Json.Object` rejecting duplicate keys.

     Raises: `JsonPos.JsonError` (`DuplicateKey`) on repeated keys.

     Example: `Json.member ("ok", JsonBuild.object [JsonBuild.field ("ok", JsonBuild.bool true)]) = SOME (Json.Bool true)` *)
  val object : (string * Json.value) list list -> Json.value

  (* `objectRaw entries` builds a `Json.Object` preserving raw entry order. *)
  val objectRaw : (string * Json.value) list -> Json.value
end
