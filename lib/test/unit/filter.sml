(* The filter language: words, tags and ways, combined. *)
structure TestFilter :> TEST_FILTER =
struct
  datatype filter =
      All
    | Substr of string
    | Wild of string
    | Tag of string
    | Not of filter
    | And of filter * filter
    | Or of filter * filter
  exception Parse of string

  val all = All

  fun tokens s =
    let
      fun flush ([], acc) = acc
        | flush (cur, acc) = implode (rev cur) :: acc
      fun go ([], acc, cur) = rev (flush (cur, acc))
        | go (c :: cs, acc, cur) =
            if Char.isSpace c then go (cs, flush (cur, acc), [])
            else if Char.contains "()!&|" c then go (cs, str c :: flush (cur, acc), [])
            else go (cs, acc, c :: cur)
    in go (explode s, [], []) end

  fun hasWildcard w = CharVector.exists (fn c => c = #"*" orelse c = #"?") w

  fun matchWild (pat, text) =
    let
      val pn = String.size pat
      val tn = String.size text
      fun allStars i =
        i >= pn orelse (String.sub (pat, i) = #"*" andalso allStars (i + 1))
      fun go (i, j, star) =
        if j = tn then allStars i
        else if i < pn andalso String.sub (pat, i) = #"*" then
          go (i + 1, j, SOME (i + 1, j))
        else if i < pn andalso (String.sub (pat, i) = #"?" orelse String.sub (pat, i) = String.sub (text, j)) then
          go (i + 1, j + 1, star)
        else
          case star of
            SOME (si, sj) => go (si, sj + 1, SOME (si, sj + 1))
          | NONE => false
    in
      go (0, 0, NONE)
    end

  fun parse s =
    let
      fun orE ts = orRest (andE ts)
      and orRest (e, "|" :: ts) = let val (e', ts) = andE ts in orRest (Or (e, e'), ts) end
        | orRest r = r
      and andE ts = andRest (unary ts)
      and andRest (e, "&" :: ts) = let val (e', ts) = unary ts in andRest (And (e, e'), ts) end
        | andRest r = r
      and unary ("!" :: ts) = let val (e, ts) = unary ts in (Not e, ts) end
        | unary ("(" :: ts) = (case orE ts of (e, ")" :: ts) => (e, ts) | _ => raise Parse "a ( without its )")
        | unary (w :: ts) =
            if w = ")" orelse w = "&" orelse w = "|" then raise Parse ("an unexpected " ^ w)
            else if String.isPrefix "tag:" w then (Tag (String.extract (w, 4, NONE)), ts)
            else if String.isPrefix "way:" w then (Tag w, ts)
            else if hasWildcard w then (Wild w, ts)
            else (Substr w, ts)
        | unary [] = raise Parse "the filter ends too early"
    in
      case tokens s of
        [] => All
      | ts => (case orE ts of (e, []) => e | (_, t :: _) => raise Parse ("an unexpected " ^ t))
    end

  fun matches f {path, tags} =
    case f of
      All => true
    | Substr p => String.isSubstring p path
    | Wild p => matchWild (p, path)
    | Tag t => List.exists (fn x => x = t) tags
    | Not f => not (matches f {path = path, tags = tags})
    | And (a, b) => matches a {path = path, tags = tags} andalso matches b {path = path, tags = tags}
    | Or (a, b) => matches a {path = path, tags = tags} orelse matches b {path = path, tags = tags}
end
