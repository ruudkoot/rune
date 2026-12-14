(* Minimal internal JSON emitter for compiler diagnostics (`--diagnostics-json`)
   and editor palette output (`Color.editorTheme`), keeping `lib/compiler` free
   of a dependency on `lib/json`. Byte-for-byte identical to `Json.encode` and
   `Json.encodeIndented`. *)
structure JsonEmit =
struct
  datatype t =
      Null
    | Bool of bool
    | Int of int
    | Str of string
    | Arr of t list
    | Obj of (string * t) list

  fun escape str =
    let
      fun hex b = "\\u00" ^ StringCvt.padLeft #"0" 2 (Int.fmt StringCvt.HEX b)
      fun esc c =
        case c of
          #"\"" => "\\\"" | #"\\" => "\\\\" | #"\n" => "\\n" | #"\r" => "\\r"
        | #"\t" => "\\t" | #"\b" => "\\b" | #"\f" => "\\f"
        | c => if ord c < 0x20 then hex (ord c) else String.str c
      val n = size str
      fun pieces (i, acc) =
        if i >= n then String.concat (rev acc)
        else
          let val c = String.sub (str, i)
          in
            if ord c < 0x80 then pieces (i + 1, esc c :: acc)
            else
              case Utf8.decode (str, i) of
                SOME (_, k) => pieces (i + k, String.substring (str, i, k) :: acc)
              | NONE => pieces (i + 1, hex (ord c) :: acc)
          end
    in
      "\"" ^ (if Utf8.isValid str then String.translate esc str else pieces (0, [])) ^ "\""
    end

  fun formatInt i =
    (if i < 0 then "-" ^ Int.toString (~ i) else Int.toString i)
    handle Overflow => "-" ^ String.extract (Int.toString i, 1, NONE)

  fun write indent v =
    let
      fun line (SOME (step, level)) = "\n" ^ CharVector.tabulate (step * level, fn _ => #" ")
        | line NONE = ""
      fun deeper (SOME (step, level)) = SOME (step, level + 1)
        | deeper NONE = NONE
      val colon = if isSome indent then ": " else ":"
      fun many (opening, closing, items, f) =
        case items of
          [] => opening ^ closing
        | _ => opening ^ String.concatWith "," (map (fn x => line (deeper indent) ^ f x) items)
               ^ line indent ^ closing
    in
      case v of
        Null => "null"
      | Bool true => "true"
      | Bool false => "false"
      | Int i => formatInt i
      | Str s => escape s
      | Arr vs => many ("[", "]", vs, write (deeper indent))
      | Obj ms => many ("{", "}", ms, fn (k, x) => escape k ^ colon ^ write (deeper indent) x)
    end

  val encode = write NONE
  fun encodeIndented step = write (SOME (step, 0))
end
