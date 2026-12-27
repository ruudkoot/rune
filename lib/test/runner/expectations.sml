(* Expectations: the one format of deviations and skips, and what each
   category means. *)
structure Expectations :> EXPECTATIONS =
struct
  datatype meaning = Strict | Lenient | Skip | Quarantine
  type line = {file : string, number : int, way : string, path : string, label : string option,
               category : string, reason : string}
  exception Parse of string

  val meanings =
    List.map (fn c => (c, Strict)) ["RUNE-DEV", "HOST-BUG", "WIDTH", "SPEC-AMBIGUOUS", "WINDOWS", "EMULATED", "FAILS"]
    @ List.map (fn c => (c, Lenient)) ["HOST-FLAKY", "FLAKY"]
    @ List.map (fn c => (c, Skip)) ["HOST-ABSENT", "HOST-HANG", "XC1-NA", "XC2-NA", "UNTESTED", "UNSUPPORTED"]
    @ [("QUARANTINE", Quarantine)]

  fun meaning c = Option.map #2 (List.find (fn (k, _) => k = c) meanings)

  fun trim s = Substring.string (Substring.dropl Char.isSpace (Substring.dropr Char.isSpace (Substring.full s)))

  fun isLeapYear y = (y mod 4 = 0 andalso y mod 100 <> 0) orelse (y mod 400 = 0)

  fun daysInMonth (y, m) =
    case m of
      1 => 31 | 2 => if isLeapYear y then 29 else 28 | 3 => 31 | 4 => 30
    | 5 => 31 | 6 => 30 | 7 => 31 | 8 => 31 | 9 => 30 | 10 => 31 | 11 => 30 | 12 => 31
    | _ => 0

  fun isValidDate d =
    size d = 10
    andalso String.sub (d, 4) = #"-"
    andalso String.sub (d, 7) = #"-"
    andalso CharVector.all Char.isDigit (String.substring (d, 0, 4))
    andalso CharVector.all Char.isDigit (String.substring (d, 5, 2))
    andalso CharVector.all Char.isDigit (String.substring (d, 8, 2))
    andalso (case (Int.fromString (String.substring (d, 0, 4)),
                   Int.fromString (String.substring (d, 5, 2)),
                   Int.fromString (String.substring (d, 8, 2))) of
               (SOME y, SOME m, SOME day) => m >= 1 andalso m <= 12 andalso day >= 1 andalso day <= daysInMonth (y, m)
             | _ => false)

  (* the date a quarantine lasts until: its reason's "until YYYY-MM-DD" *)
  fun until reason =
    let val r = trim reason
    in
      if String.isPrefix "until " r andalso size r >= 16 then
        let
          val d = String.substring (r, 6, 10)
          val delimOk = size r = 16 orelse String.sub (r, 16) = #":" orelse Char.isSpace (String.sub (r, 16))
        in if delimOk andalso isValidDate d then SOME d else NONE end
      else NONE
    end

  fun parse (file, text) =
    let
      fun one (number, raw) =
        let
          val raw' = if String.isSuffix "\r" raw then String.substring (raw, 0, size raw - 1) else raw
          val l = trim (hd (String.fields (fn c => c = #"#") raw'))
        in
          if l = "" then NONE
          else
            (* a line whose second field is a category names no way: every way *)
            case (fn fs as (_ :: c :: _) => if isSome (meaning c) then "*" :: fs else fs | fs => fs)
                   (List.map trim (String.fields (fn c => c = #"|") l)) of
              way :: target :: category :: rest =>
                let
                  val where' = file ^ ":" ^ Int.toString number
                  (* PATH::LABEL *)
                  val (path, label) =
                    case CharVector.findi (fn (i, c) => c = #":" andalso i + 1 < size target
                                                        andalso String.sub (target, i + 1) = #":") target of
                      SOME (i, _) => (String.substring (target, 0, i), SOME (String.extract (target, i + 2, NONE)))
                    | NONE => (target, NONE)
                  val reason = String.concatWith "|" rest
                in
                  case meaning category of
                    NONE => raise Parse (where' ^ ": no category " ^ category)
                  | SOME Quarantine =>
                      if isSome (until reason) then ()
                      else raise Parse (where' ^ ": a quarantine says until when: until YYYY-MM-DD: why")
                  | SOME _ => ();
                  if way = "" orelse path = "" then raise Parse (where' ^ ": a way and a path are wanted") else ();
                  (case label of SOME "" => raise Parse (where' ^ ": an empty label after :: is not allowed") | _ => ());
                  SOME {file = file, number = number, way = way, path = path, label = label, category = category,
                        reason = trim reason}
                end
            | _ => raise Parse (file ^ ":" ^ Int.toString number ^ ": WAY | PATH | CATEGORY | reason is wanted")
        end
      val lines = String.fields (fn c => c = #"\n") text
    in
      List.mapPartial (fn x => x) (ListPair.map one (List.tabulate (length lines, fn i => i + 1), lines))
    end

  fun read file =
    let
      val textOpt =
        let
          val s = TextIO.openIn file
          val t = TextIO.inputAll s handle e => (TextIO.closeIn s handle _ => (); raise e)
          val () = TextIO.closeIn s
        in SOME t end
        handle IO.Io _ => NONE
    in
      case textOpt of
        NONE => []
      | SOME text => parse (file, text)
    end

  val glob = Glob.matches

  fun matches ({way, path, label, ...} : line) {way = w, path = p, label = l} =
    glob (way, w) andalso glob (path, p)
    andalso (case (label, l) of
               (NONE, _) => true
             | (SOME g, SOME x) => glob (g, x)
             | (SOME _, NONE) => false)

  fun find (ls, t) = List.find (fn l => matches l t) ls

  fun skipped (ls, {way, path}) =
    List.find (fn l => meaning (#category l) = SOME Skip andalso not (isSome (#label l))
                       andalso matches l {way = way, path = path, label = NONE}) ls

  datatype outcome = Pass | Fail | Expected of line | Unexpected of line | Flaky of line
                   | Quarantined of line | Expired of line

  fun judge (ls, {way, path, label, passed, today}) =
    case find (List.filter (fn l => meaning (#category l) <> SOME Skip) ls, {way = way, path = path, label = label}) of
      NONE => if passed then Pass else Fail
    | SOME l =>
        case meaning (#category l) of
          SOME Strict => if passed then Unexpected l else Expected l
        | SOME Lenient => Flaky l
        | SOME Quarantine =>
            if passed then Pass
            else if (case until (#reason l) of SOME d => today <= d | NONE => false) then Quarantined l
            else Expired l
        | _ => if passed then Pass else Fail

  fun failing Fail = true
    | failing (Unexpected _) = true
    | failing (Expired _) = true
    | failing _ = false

  fun stale (ls, {ways, paths, used, today}) =
    let
      fun lineKey (l : line) = #file l ^ ":" ^ Int.toString (#number l)
      val usedSet = List.foldl (fn (u, s) => StringSet.add (s, lineKey u)) StringSet.empty used
    in
      List.filter
        (fn l =>
           case meaning (#category l) of
             SOME Strict => List.exists (fn w => Glob.matches (#way l, w)) ways
                            andalso not (StringSet.member (usedSet, lineKey l))
           | SOME Skip => not (List.exists (fn p => Glob.matches (#path l, p)) paths)
           | SOME Quarantine => (case until (#reason l) of SOME d => today > d | NONE => true)
           | _ => false)
        ls
    end

  fun describe ({file, number, way, path, label, category, reason} : line) =
    file ^ ":" ^ Int.toString number ^ ": " ^ way ^ " | " ^ path ^ (case label of SOME x => "::" ^ x | NONE => "")
    ^ " | " ^ category ^ " | " ^ reason
end
