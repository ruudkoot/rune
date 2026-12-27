(* Validating SML '97 creation combinators over Json.value. *)

(* Implements: JSON_BUILD *)
structure JsonBuild :> JSON_BUILD =
struct
  val null = Json.Null
  fun bool b = Json.Bool b
  val int = Json.int
  val intInf = Json.intInf

  fun fail (cat, code, msg) =
    raise JsonPos.JsonError {
      category = cat,
      code = code,
      message = msg,
      span = JsonPos.emptySpan,
      context = NONE
    }

  fun real x =
    case JsonUtil.formatEs6Real x of
      SOME s => Json.Number s
    | NONE => fail (JsonPos.Serialization, "E_NON_FINITE", "cannot encode NaN or infinite real as RFC 8259 JSON number")

  fun number s =
    if JsonUtil.isValidRfcNumber s then Json.Number s
    else fail (JsonPos.Serialization, "E_INVALID_NUMBER", "invalid RFC 8259 JSON number '" ^ s ^ "'")

  fun checkUtf8 s =
    if Utf8.isValid s then ()
    else fail (JsonPos.Utf8, "E_UTF8", "invalid UTF-8 byte sequence in JSON string")

  fun str s = (checkUtf8 s; Json.String s)

  fun array vs = Json.Array vs

  fun field (k, v) = (checkUtf8 k; [(k, v)])

  fun optField (_, NONE) = []
    | optField (k, SOME v) = field (k, v)

  fun object (frags : (string * Json.value) list list) : Json.value =
    let
      val entries = List.concat frags
      fun check ([], _, acc) = List.rev acc
        | check ((k, v) :: rest, seen, acc) =
            (checkUtf8 k;
             case JsonUtil.StrMap.find (seen, k) of
               SOME () =>
                 fail (JsonPos.DuplicateKey, "E_DUPLICATE_KEY", "duplicate key '" ^ k ^ "' in JsonBuild.object")
             | NONE => check (rest, JsonUtil.StrMap.insert (seen, k, ()), (k, v) :: acc))
    in
      Json.Object (check (entries, JsonUtil.StrMap.empty, []))
    end

  fun objectRaw entries =
    (List.app (fn (k, _) => checkUtf8 k) entries;
     Json.Object entries)
end
