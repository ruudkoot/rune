(* The history of runs: a table by path, read and written as TSV. *)
structure History :> HISTORY =
struct
  type entry = {path : string, walls : real list, passed : bool, flips : int}

  type history = entry StringMap.map

  val empty : history = StringMap.empty

  fun find (h, p) = StringMap.find (h, p)

  fun insert (h, e : entry) = StringMap.insert (h, #path e, e)

  fun entries h = StringMap.listItems h

  fun record (h, {path, wall, passed}) =
    case find (h, path) of
      NONE => insert (h, {path = path, walls = [wall], passed = passed, flips = 0})
    | SOME {walls, passed = earlier, flips, ...} =>
        insert (h, {path = path, walls = List.take (wall :: walls, Int.min (5, 1 + length walls)), passed = passed,
                    flips = if earlier = passed then flips else flips + 1})

  fun cost (h, p) =
    case find (h, p) of
      SOME {walls = w :: ws, ...} => SOME (List.foldl Real.max w ws)
    | _ => NONE

  fun failedLast (h, p) = case find (h, p) of SOME {passed, ...} => not passed | NONE => false

  (* path, walls joined by commas, 1 or 0, flips *)
  fun line ({path, walls, passed, flips} : entry) =
    path ^ "\t" ^ String.concatWith "," (List.map (Real.fmt (StringCvt.FIX (SOME 3))) walls) ^ "\t"
    ^ (if passed then "1" else "0") ^ "\t" ^ Int.toString flips ^ "\n"

  fun parse l =
    case String.fields (fn c => c = #"\t") l of
      [path, walls, passed, flips] =>
        (case (List.mapPartial Real.fromString (String.tokens (fn c => c = #",") walls), Int.fromString flips) of
           (ws, SOME f) => SOME {path = path, walls = ws, passed = passed = "1", flips = f}
         | _ => NONE)
    | _ => NONE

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
