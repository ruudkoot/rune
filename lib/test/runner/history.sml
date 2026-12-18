(* The history of runs: a table by path, read and written as TSV.

   Implements: TEST_HISTORY *)
structure TestHistory :> TEST_HISTORY =
struct
  type entry = {path : string, walls : real list, passed : bool, flips : int, verdicts : bool list}

  (* the runs a record keeps: wall times and verdicts *)
  val window = 5

  type history = entry StringMap.map

  val empty : history = StringMap.empty

  fun find (h, p) = StringMap.find (h, p)

  fun insert (h, e : entry) = StringMap.insert (h, #path e, e)

  fun entries h = StringMap.values h

  fun record (h, {path, wall, passed}) =
    case find (h, path) of
      NONE => insert (h, {path = path, walls = [wall], passed = passed, flips = 0, verdicts = [passed]})
    | SOME {walls, passed = earlier, flips, verdicts, ...} =>
        insert (h, {path = path, walls = List.take (wall :: walls, Int.min (window, 1 + length walls)), passed = passed,
                    flips = if earlier = passed then flips else flips + 1,
                    verdicts = List.take (passed :: verdicts, Int.min (window, 1 + length verdicts))})

  fun cost (h, p) =
    case find (h, p) of
      SOME {walls = w :: ws, ...} => SOME (List.foldl Real.max w ws)
    | _ => NONE

  fun failedLast (h, p) = case find (h, p) of SOME {passed, ...} => not passed | NONE => false

  fun shaky ({passed, verdicts, ...} : entry) =
    let fun changed (a :: (rest as b :: _)) = a <> b orelse changed rest
          | changed _ = false
    in not passed orelse changed verdicts end

  fun bit b = if b then "1" else "0"

  (* path, walls joined by commas, 1 or 0, flips, and the verdicts as 1 or
     0 joined by commas, newest first *)
  fun line ({path, walls, passed, flips, verdicts} : entry) =
    path ^ "\t" ^ String.concatWith "," (List.map (Real.fmt (StringCvt.FIX (SOME 3))) walls) ^ "\t"
    ^ bit passed ^ "\t" ^ Int.toString flips ^ "\t" ^ String.concatWith "," (List.map bit verdicts) ^ "\n"

  (* a line of before the verdicts has four fields: its last verdict alone *)
  fun parse l =
    let
      fun entry (path, walls, passed, flips, verdicts) =
        case (List.mapPartial Real.fromString (String.tokens (fn c => c = #",") walls), Int.fromString flips) of
          (ws, SOME f) =>
            let val last = passed = "1"
                val vs = List.map (fn v => v = "1") (String.tokens (fn c => c = #",") verdicts)
            in SOME {path = path, walls = ws, passed = last, flips = f,
                     verdicts = if null vs then [last] else List.take (vs, Int.min (window, length vs))} end
        | _ => NONE
    in
      case String.fields (fn c => c = #"\t") l of
        [path, walls, passed, flips] => entry (path, walls, passed, flips, "")
      | [path, walls, passed, flips, verdicts] => entry (path, walls, passed, flips, verdicts)
      | _ => NONE
    end

  fun read file =
    let
      val s = TextIO.openIn file
      fun go h = case TextIO.inputLine s of
                   NONE => h
                 | SOME l => go (case parse (String.substring (l, 0, size l - 1)) of SOME e => insert (h, e) | NONE => h)
    in go empty before TextIO.closeIn s end
    handle IO.Io _ => empty

  fun write (file, h) =
    let
      val tmp = file ^ ".new"
      val s = TextIO.openOut tmp
    in
      List.app (fn e => TextIO.output (s, line e)) (entries h);
      TextIO.closeOut s;
      OS.FileSys.rename {old = tmp, new = file}
    end
end
