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

  datatype pframe = FNot | FParen | FAnd of filter | FOr of filter

  fun parse s =
    let
      fun atom w =
        if String.isPrefix "tag:" w then Tag (String.extract (w, 4, NONE))
        else if String.isPrefix "way:" w then Tag w
        else if hasWildcard w then Wild w
        else Substr w
      fun expectUnary ("!" :: ts, fs) = expectUnary (ts, FNot :: fs)
        | expectUnary ("(" :: ts, fs) = expectUnary (ts, FParen :: fs)
        | expectUnary ([], _) = raise Parse "the filter ends too early"
        | expectUnary (w :: ts, fs) =
            if w = ")" orelse w = "&" orelse w = "|" then raise Parse ("an unexpected " ^ w)
            else reduceUnary (atom w, ts, fs)
      and reduceUnary (e, ts, FNot :: fs) = reduceUnary (Not e, ts, fs)
        | reduceUnary (e, ts, FAnd lhs :: fs) = reduceUnary (And (lhs, e), ts, fs)
        | reduceUnary (e, "&" :: ts, fs) = expectUnary (ts, FAnd e :: fs)
        | reduceUnary (e, ts, fs) = reduceOr (e, ts, fs)
      and reduceOr (e, ts, FOr lhs :: fs) = reduceOr (Or (lhs, e), ts, fs)
        | reduceOr (e, "|" :: ts, fs) = expectUnary (ts, FOr e :: fs)
        | reduceOr (e, ")" :: ts, FParen :: fs) = reduceUnary (e, ts, fs)
        | reduceOr (_, _, FParen :: _) = raise Parse "a ( without its )"
        | reduceOr (e, [], []) = e
        | reduceOr (_, t :: _, []) = raise Parse ("an unexpected " ^ t)
        | reduceOr (_, _, _) = raise Parse "the filter ends too early"
    in
      case tokens s of
        [] => All
      | ts => expectUnary (ts, [])
    end

  datatype mcont = KNot | KAnd of filter | KOr of filter

  fun matches f (info : {path : string, tags : string list}) =
    let
      fun eval (All, ks) = apply (true, ks)
        | eval (Substr p, ks) = apply (String.isSubstring p (#path info), ks)
        | eval (Wild p, ks) = apply (matchWild (p, #path info), ks)
        | eval (Tag t, ks) = apply (List.exists (fn x => x = t) (#tags info), ks)
        | eval (Not a, ks) = eval (a, KNot :: ks)
        | eval (And (a, b), ks) = eval (a, KAnd b :: ks)
        | eval (Or (a, b), ks) = eval (a, KOr b :: ks)
      and apply (v, []) = v
        | apply (v, KNot :: ks) = apply (not v, ks)
        | apply (true, KAnd b :: ks) = eval (b, ks)
        | apply (false, KAnd _ :: ks) = apply (false, ks)
        | apply (true, KOr _ :: ks) = apply (true, ks)
        | apply (false, KOr b :: ks) = eval (b, ks)
    in
      eval (f, [])
    end
end
