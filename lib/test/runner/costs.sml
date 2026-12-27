(* What a run cost: its events read back, summed per suite and per tag,
   its critical path, and its tests held to the limits. *)
structure Costs :> COSTS =
struct
  fun suite {path, tags} =
    case List.find (fn t => String.isPrefix "suite:" t) tags of
      SOME t => String.extract (t, size "suite:", NONE)
    | NONE => case String.fields (fn c => c = #"/") path of first :: _ => first | [] => path

  fun reason tags =
    Option.map (fn t => String.extract (t, size "slow:", NONE)) (List.find (fn t => String.isPrefix "slow:" t) tags)

  type event = {path : string, verdict : string, wall : real, cpu : real, suite : string option,
                tags : string list option}
  type test = {path : string, verdict : string, wall : real, cpu : real, suite : string,
               tags : string list option, after : string list}
  type total = {name : string, tests : int, cpu : real, wall : real}

  fun cleanReal (r : real) : real =
    if Real.isFinite r andalso r >= 0.0 then r else 0.0

  (* ---- A line of JSON, as Report writes it *)
  fun event line =
    (case Json.decode line of
       Json.Object fields =>
         let
           fun get k = Option.map #2 (List.find (fn (x, _) => x = k) fields)
           fun num k =
             case get k of
               SOME (Json.Number s) => cleanReal (getOpt (Real.fromString s, 0.0))
             | _ => 0.0
           fun strs (Json.Array vs) = SOME (List.mapPartial (fn Json.String s => SOME s | _ => NONE) vs)
             | strs _ = NONE
         in
           case get "path" of
             SOME (Json.String path) =>
               SOME {path = path, verdict = (case get "verdict" of SOME (Json.String v) => v | _ => ""),
                     wall = num "wall", cpu = num "user" + num "system",
                     suite = (case get "suite" of SOME (Json.String s) => SOME s | _ => NONE),
                     tags = (case get "tags" of SOME a => strs a | NONE => NONE)}
           | _ => NONE
         end
     | _ => NONE)
    handle JsonPos.JsonError _ => NONE

  (* ---- Runs and their events *)
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun exists p = OS.FileSys.access (p, [])
  fun entries path =
    let
      val d = OS.FileSys.openDir path
      fun go acc = case OS.FileSys.readDir d of NONE => acc | SOME n => go (n :: acc)
      val res = go [] handle e => (OS.FileSys.closeDir d handle _ => (); raise e)
      val () = OS.FileSys.closeDir d
    in res end
    handle OS.SysErr _ => []

  fun find {out, run} =
    case run of
      SOME r =>
        if isDir r then r ^ "/events.jsonl"
        else if exists r then r
        else if isDir (out ^ "/" ^ r) then out ^ "/" ^ r ^ "/events.jsonl"
        else raise Fail ("no run " ^ r ^ " (a file of events, a run's directory, or one under " ^ out ^ ")")
    | NONE =>
        let
          (* the runs' directories are named by when they began *)
          val ended = List.filter (fn n => size n > 15 andalso Char.isDigit (String.sub (n, 0))
                                           andalso exists (out ^ "/" ^ n ^ "/summary.md")
                                           andalso exists (out ^ "/" ^ n ^ "/events.jsonl"))
                                  (entries out)
        in
          case ListSort.sort (fn (a, b) => String.compare (b, a)) ended of
            last :: _ => out ^ "/" ^ last ^ "/events.jsonl"
          | [] => raise Fail ("no run under " ^ out ^ " has ended")
        end

  fun read {events, inventory} =
    let
      val s = TextIO.openIn events handle IO.Io _ => raise Fail ("cannot read " ^ events)
      val inventoried = ref 0
      fun complete ({path, verdict, wall, cpu, suite = s, tags} : event) : test =
        let
          val known = inventory path
          val tags = case (tags, known) of
                       (SOME t, _) => SOME t
                     | (NONE, SOME {tags, ...}) => (inventoried := !inventoried + 1; SOME tags)
                     | (NONE, NONE) => NONE
        in
          {path = path, verdict = verdict, wall = wall, cpu = cpu,
           suite = (case s of SOME x => x | NONE => suite {path = path, tags = getOpt (tags, [])}),
           tags = tags, after = (case known of SOME {after, ...} => after | NONE => [])}
        end
      fun go acc = case TextIO.inputLine s of
                     NONE => rev acc
                   | SOME l => go (case event l of SOME e => complete e :: acc | NONE => acc)
      val tests = go [] handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in
      {tests = tests, inventoried = !inventoried}
    end

  (* ---- Sums *)
  fun byCpu (a : total, b : total) =
    if #cpu a > #cpu b then LESS else if #cpu b > #cpu a then GREATER else String.compare (#name a, #name b)

  fun sums (names : test -> string list) tests =
    let
      fun add (m, name, t : test) =
        StringMap.insert (m, name,
          case StringMap.find (m, name) of
            NONE => {name = name, tests = 1, cpu = #cpu t, wall = #wall t}
          | SOME {tests = k, cpu, wall, ...} => {name = name, tests = k + 1, cpu = cpu + #cpu t, wall = wall + #wall t})
      val m = List.foldl (fn (t, m) => List.foldl (fn (name, m) => add (m, name, t)) m (names t)) StringMap.empty tests
    in ListSort.sort byCpu (StringMap.values m) end

  fun unique xs =
    case xs of
      [] => []
    | [_] => xs
    | _ =>
        let
          fun go ([], _, revAcc) = rev revAcc
            | go (x :: rest, seen, revAcc) =
                if StringSet.member (seen, x) then go (rest, seen, revAcc)
                else go (rest, StringSet.add (seen, x), x :: revAcc)
        in go (xs, StringSet.empty, []) end

  val bySuite = sums (fn (t : test) => [#suite t])
  val byTag = sums (fn (t : test) =>
                      case Option.map (List.filter (fn x => not (String.isPrefix "component:" x))) (#tags t) of
                        NONE => ["(unknown)"]
                      | SOME [] => ["(none)"]
                      | SOME ts => unique ts)
  val byComponent = sums (fn (t : test) =>
                            case Option.map Components.ofTags (#tags t) of
                              NONE => ["(unknown)"]
                            | SOME [] => ["(none)"]
                            | SOME cs => unique cs)

  fun criticalPath (tests : test list) =
    let
      val v = Vector.fromList tests
      val n = Vector.length v
      val index = Vector.foldli (fn (i, t : test, m) => StringMap.insert (m, #path t, i)) StringMap.empty v
      val preds = Vector.map (fn t : test => List.mapPartial (fn p => StringMap.find (index, p)) (#after t)) v
      (* 0 = unvisited, 1 = on active stack (cycle edge ignored), 2 = done *)
      val mark = Array.array (n, 0)
      val finish = Array.array (n, 0.0)
      val prev = Array.array (n, NONE : int option)
      fun runStack [] = ()
        | runStack ((i, [], best, from) :: up) =
            let val f = cleanReal (#wall (Vector.sub (v, i))) + best
            in
              Array.update (finish, i, f);
              Array.update (prev, i, from);
              Array.update (mark, i, 2);
              case up of
                [] => ()
              | (p, rest, pb, pf) :: more =>
                  if f > pb then runStack ((p, rest, f, SOME i) :: more)
                  else runStack ((p, rest, pb, pf) :: more)
            end
        | runStack ((i, d :: rest, best, from) :: up) =
            (case Array.sub (mark, d) of
               2 =>
                 let val c = Array.sub (finish, d)
                 in
                   if c > best then runStack ((i, rest, c, SOME d) :: up)
                   else runStack ((i, rest, best, from) :: up)
                 end
             | 1 => runStack ((i, rest, best, from) :: up)
             | _ =>
                 (Array.update (mark, d, 1);
                  runStack ((d, Vector.sub (preds, d), 0.0, NONE) :: (i, rest, best, from) :: up)))
      fun computeAll i =
        if i >= n then ()
        else
          (if Array.sub (mark, i) = 0 then
             (Array.update (mark, i, 1);
              runStack [(i, Vector.sub (preds, i), 0.0, NONE)])
           else ();
           computeAll (i + 1))
      val () = computeAll 0
      val (wall, last) =
        let
          fun go (i, b, w) =
            if i >= n then (b, w)
            else
              let val c = Array.sub (finish, i)
              in if c > b then go (i + 1, c, SOME i) else go (i + 1, b, w) end
        in go (0, 0.0, NONE) end
      fun back (NONE, acc) = acc
        | back (SOME i, acc) = back (Array.sub (prev, i), #path (Vector.sub (v, i)) :: acc)
    in
      {wall = wall, tests = back (last, [])}
    end

  (* ---- The limits (D10), in seconds of CPU: a test of `level` of
     `reasoned` or more says why, none of `most` or more is of `level`,
     none of `smoke` or more is of the level quick (D1: under a minute in
     all), and one of `night` or more is of no level of `day` *)
  datatype breach = Night | Most | Quick | Unexplained | Unknown
  val level = "milestone"
  val reasoned = 10.0
  val most = 60.0
  val smoke = 5.0
  val night = 300.0
  val day = ["quick", "milestone"]
  (* the levels a report names *)
  val levels = day @ ["campaign", "nightly"]

  fun has (tags, t) = List.exists (fn x => x = t) tags

  fun breach ({cpu, tags, ...} : test) =
    case tags of
      NONE => if cpu >= reasoned then SOME Unknown else NONE
    | SOME tags =>
        if cpu >= night andalso List.exists (fn d => has (tags, d)) day then SOME Night
        else if cpu >= most andalso has (tags, level) then SOME Most
        else if cpu >= smoke andalso has (tags, "quick") then SOME Quick
        else if cpu >= reasoned andalso has (tags, level) andalso not (isSome (reason tags)) then SOME Unexplained
        else NONE

  (* ---- Text *)
  fun fix (d, r) = Real.fmt (StringCvt.FIX (SOME d)) (cleanReal r)
  fun right (w, s) = StringCvt.padLeft #" " w s
  fun left (w, s) = StringCvt.padRight #" " w s
  fun percent (a, b) = if b > 0.0 then fix (1, 100.0 * a / b) else "-"
  fun plural (k, what) = Int.toString k ^ " " ^ what ^ (if k = 1 then "" else "s")
  fun sum f xs = List.foldl (fn (x, s) => s + f x) 0.0 xs

  (* what the summary beside the events says of the run, and on how many
     processors it ran: its line RESULT, which ends "(B% of N)" *)
  fun result events =
    let
      val file = OS.Path.concat (OS.Path.dir events, "summary.md")
      val s = TextIO.openIn file
      fun go last = case TextIO.inputLine s of
                      NONE => last
                    | SOME l => go (if String.isPrefix "RESULT:" l
                                    then SOME (if String.isSuffix "\n" l then String.substring (l, 0, size l - 1) else l)
                                    else last)
      val line = go NONE handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
      fun processors l =
        case String.fields (fn c => c = #"%") l of
          [_, tail] => (case String.tokens (fn c => c = #" " orelse c = #")") tail of
                          ["of", k] =>
                            (case Int.fromString k of
                               SOME n => if n > 0 then SOME n else NONE
                             | NONE => NONE)
                        | _ => NONE)
        | _ => NONE
    in (line, Option.mapPartial processors line) end
    handle IO.Io _ => (NONE, NONE) | OS.Path.Path => (NONE, NONE)

  (* where the tags came from *)
  fun provenance ({tests, inventoried}, what) =
    let
      val unknown = length (List.filter (fn t : test => not (isSome (#tags t))) tests)
      val total = length tests
    in
      if inventoried = 0 andalso unknown = 0 then ""
      else "  " ^ what ^ " from today's inventory for " ^ Int.toString inventoried ^ " of the "
           ^ Int.toString total ^ " tests, whose events carry none"
           ^ (if unknown = 0 then "" else "; " ^ plural (unknown, "test") ^ " not in it, " ^ what ^ " unknown")
           ^ "\n"
    end

  fun table (title, key, rows : total list, whole) =
    let
      val wide = List.foldl (fn (r, w) => Int.max (w, size (#name r))) (size key) rows
      fun line (name, tests, cpu, share, wall) =
        "  " ^ left (wide, name) ^ right (8, tests) ^ right (12, cpu) ^ right (8, share) ^ right (12, wall) ^ "\n"
      fun row ({name, tests, cpu, wall} : total) =
        line (name, Int.toString tests, fix (1, cpu), percent (cpu, whole), fix (1, wall))
    in
      title ^ "\n" ^ line (key, "tests", "CPU s", "CPU %", "wall s") ^ String.concat (List.map row rows)
    end

  fun tsvRow fields = String.concatWith "\t" fields ^ "\n"
  fun tsvTotal (kind, whole) ({name, tests, cpu, wall} : total) =
    tsvRow [kind, name, Int.toString tests, fix (3, cpu), if whole > 0.0 then fix (4, cpu / whole) else "",
            fix (3, wall)]

  fun stats {events, read as {tests, inventoried = _}, tsv} =
    let
      val cpu = sum #cpu tests
      val whole = {name = "(total)", tests = length tests, cpu = cpu, wall = sum #wall tests}
      val suites = bySuite tests
      val tags = byTag tests
      val components = byComponent tests
      val path as {wall = pathWall, tests = chain} = criticalPath tests
      val byPath = List.foldl (fn (t : test, m) => StringMap.insert (m, #path t, t)) StringMap.empty tests
      val links = List.mapPartial (fn p => StringMap.find (byPath, p)) chain
    in
      if tsv then
        tsvRow ["table", "name", "tests", "cpu_s", "cpu_share", "wall_s"]
        ^ String.concat (List.map (tsvTotal ("suite", cpu)) (suites @ [whole]))
        ^ String.concat (List.map (tsvTotal ("component", cpu)) components)
        ^ String.concat (List.map (tsvTotal ("tag", cpu)) tags)
        ^ String.concat (List.map (fn t : test => tsvTotal ("critical", 0.0)
                                                    {name = #path t, tests = 1, cpu = #cpu t, wall = #wall t}) links)
        ^ tsvTotal ("critical", 0.0) {name = "(total)", tests = length links, cpu = sum #cpu links, wall = #wall path}
      else
        let
          val (line, processors) = result events
        in
          "rune-test stats: " ^ events ^ "\n"
          ^ "  " ^ plural (length tests, "test") ^ ", " ^ fix (1, cpu) ^ " s of CPU, " ^ fix (1, #wall whole)
          ^ " s of wall in all\n"
          ^ provenance (read, "suites, components and tags")
          ^ (case line of SOME l => "  " ^ l ^ "\n" | NONE => "")
          ^ "\n" ^ table ("By suite:", "suite", suites @ [whole], cpu)
          ^ "\n" ^ table ("By component (a test counts under each of its components):", "component", components, cpu)
          ^ "\n" ^ table ("By tag (a test counts under each of its tags but its components):", "tag", tags, cpu)
          ^ "\nCritical path, the longest chain of tests that wait for one another (its edges today's inventory's): "
          ^ fix (1, pathWall) ^ " s of wall, " ^ plural (length chain, "test") ^ "\n"
          ^ String.concat (List.map (fn t : test => "  " ^ right (10, fix (1, #wall t)) ^ "  " ^ #path t ^ "\n") links)
          ^ (case processors of
               SOME k => if k > 0 then
                           "  against the run's CPU over its " ^ Int.toString k ^ " processors: "
                           ^ fix (1, cpu / real k) ^ " s each\n"
                         else ""
             | NONE => "")
        end
    end

  fun describe Night = "300 s or more of CPU, in quick or milestone"
    | describe Most = "60 s or more of CPU, in milestone"
    | describe Quick = "5 s or more of CPU, in quick"
    | describe Unexplained = "10 s or more of CPU, in milestone, without a reason"
    | describe Unknown = "10 s or more of CPU, its levels unknown (not in today's inventory)"
  fun word Night = "night"
    | word Most = "most"
    | word Quick = "quick"
    | word Unexplained = "unexplained"
    | word Unknown = "unknown"

  fun slow {events, read as {tests, inventoried = _}, over, tsv} =
    let
      val whole = sum #cpu tests
      fun byCost (a : test, b : test) =
        if #cpu a > #cpu b then LESS else if #cpu b > #cpu a then GREATER else String.compare (#path a, #path b)
      val groups =
        case over of
          SOME s =>
            let
              val sClean = cleanReal s
              val lbl =
                if Real.isFinite sClean andalso Real.== (sClean, Real.realFloor sClean)
                then fix (0, sClean) else fix (1, sClean)
            in [("over", lbl ^ " s or more of CPU",
                 ListSort.sort byCost (List.filter (fn t : test => #cpu t >= sClean) tests))] end
        | NONE =>
            List.map (fn b => (word b, describe b, ListSort.sort byCost (List.filter (fn t => breach t = SOME b) tests)))
                     [Night, Most, Quick, Unexplained, Unknown]
      fun levelsOf (t : test) = case #tags t of
                                  NONE => "?"
                                | SOME tags => String.concatWith "," (List.filter (fn l => has (tags, l)) levels)
      fun why (t : test) = case #tags t of SOME tags => getOpt (reason tags, "") | NONE => ""
      val listed = List.concat (List.map #3 groups)
    in
      if tsv then
        tsvRow ["breach", "path", "cpu_s", "wall_s", "levels", "reason"]
        ^ String.concat (List.map (fn (w, _, ts) =>
                                     String.concat (List.map (fn t => tsvRow [w, #path t, fix (3, #cpu t), fix (3, #wall t),
                                                                              levelsOf t, why t]) ts))
                                  groups)
      else
        "rune-test slow: " ^ events ^ "\n"
        ^ provenance (read, "levels")
        ^ String.concat
            (List.map (fn (_, title, ts) =>
                         if null ts then ""
                         else "\n" ^ title ^ ": " ^ plural (length ts, "test") ^ ", " ^ fix (1, sum #cpu ts) ^ " s\n"
                              ^ "  " ^ right (10, "CPU s") ^ right (10, "wall s") ^ "  test [levels]: reason\n"
                              ^ String.concat (List.map (fn t =>
                                                           "  " ^ right (10, fix (1, #cpu t)) ^ right (10, fix (1, #wall t))
                                                           ^ "  " ^ #path t ^ " [" ^ levelsOf t ^ "]"
                                                           ^ (case why t of "" => "" | r => ": " ^ r) ^ "\n") ts))
                      groups)
        ^ "\n" ^ plural (length listed, "test") ^ (case over of SOME _ => "" | NONE => " break a limit") ^ ", "
        ^ fix (1, sum #cpu listed) ^ " s of CPU, " ^ percent (sum #cpu listed, whole) ^ " % of the run's "
        ^ fix (1, whole) ^ " s\n"
    end
end
