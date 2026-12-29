(* The history of runs: a table by path, read and written as TSV.

   Implements: TEST_HISTORY *)
structure TestHistory :> TEST_HISTORY =
struct
  type entry = {path : string, walls : real list, passed : bool, flips : int, verdicts : bool list}

  (* the runs a record keeps: wall times and verdicts *)
  val window = 5

  type history = entry StringMap.map

  val empty : history = StringMap.empty

  fun cleanWall (w : real) : real =
    if Real.isFinite w andalso w >= 0.0 then w else 0.0

  fun find (h, p) = StringMap.find (h, p)

  fun insert (h, e : entry) = StringMap.insert (h, #path e, e)

  fun entries h = StringMap.values h

  fun record (h, {path, wall, passed}) =
    let val w = cleanWall wall
    in
      case find (h, path) of
        NONE => insert (h, {path = path, walls = [w], passed = passed, flips = 0, verdicts = [passed]})
      | SOME {walls, passed = earlier, flips, verdicts, ...} =>
          insert (h, {path = path, walls = List.take (w :: walls, Int.min (window, 1 + length walls)), passed = passed,
                      flips = if earlier = passed then flips else flips + 1,
                      verdicts = List.take (passed :: verdicts, Int.min (window, 1 + length verdicts))})
    end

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
    path ^ "\t" ^ String.concatWith "," (List.map (fn w => Real.fmt (StringCvt.FIX (SOME 3)) (cleanWall w)) walls) ^ "\t"
    ^ bit passed ^ "\t" ^ Int.toString flips ^ "\t" ^ String.concatWith "," (List.map bit verdicts) ^ "\n"

  fun chomp s =
    let
      val n = size s
      val n1 = if n > 0 andalso String.sub (s, n - 1) = #"\n" then n - 1 else n
      val n2 = if n1 > 0 andalso String.sub (s, n1 - 1) = #"\r" then n1 - 1 else n1
    in if n2 = n then s else String.substring (s, 0, n2) end

  (* a line of before the verdicts has four fields: its last verdict alone *)
  fun parse l =
    let
      fun entry (path, walls, passed, flips, verdicts) =
        if path = "" then NONE
        else
          case (List.mapPartial (fn tok => case Real.fromString tok of
                                             SOME r => if Real.isFinite r andalso r >= 0.0 then SOME r else NONE
                                           | NONE => NONE)
                                (String.tokens (fn c => c = #",") walls),
                Int.fromString flips) of
            (ws, SOME f) =>
              if f < 0 then NONE
              else
                let val last = passed = "1"
                    val vs = List.map (fn v => v = "1") (String.tokens (fn c => c = #",") verdicts)
                in SOME {path = path, walls = List.take (ws, Int.min (window, length ws)), passed = last, flips = f,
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
                 | SOME l => go (case parse (chomp l) of SOME e => insert (h, e) | NONE => h)
      val h = go empty handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in h end
    handle IO.Io _ => empty

  fun write (file, h) =
    FileIo.writeTextAtomic (file, String.concat (List.map line (entries h)))
end
