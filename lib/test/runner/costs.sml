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

  (* ---- A line of JSON: an object of strings, numbers and arrays of them,
     as Report writes it; what else it holds is read and passed over *)
  datatype json = Str of string | Num of real | Arr of json list | Obj of (string * json) list | Other
  exception Bad

  fun parse line =
    let
      val n = size line
      fun at i = if i < n then String.sub (line, i) else raise Bad
      fun ws i = if i < n andalso Char.isSpace (String.sub (line, i)) then ws (i + 1) else i
      fun hex i = case StringCvt.scanString (Int.scan StringCvt.HEX) (String.substring (line, i, 4)) of
                    SOME k => k
                  | NONE => raise Bad
      (* a string from the character after its quote: the plain run of it as
         a substring, the escapes one by one *)
      fun str i =
        let
          fun plain j = if j >= n then raise Bad
                        else case String.sub (line, j) of #"\"" => j | #"\\" => j | _ => plain (j + 1)
          fun go (j, acc) =
            let val k = plain j
                val acc = String.substring (line, j, k - j) :: acc
            in
              if String.sub (line, k) = #"\"" then (String.concat (rev acc), k + 1)
              else case at (k + 1) of
                     #"u" => let val c = hex (k + 2)
                             in go (k + 6, (if c < 256 then String.str (Char.chr c) else "?") :: acc) end
                   | #"n" => go (k + 2, "\n" :: acc)
                   | #"t" => go (k + 2, "\t" :: acc)
                   | #"r" => go (k + 2, "\r" :: acc)
                   | #"b" => go (k + 2, "\b" :: acc)
                   | #"f" => go (k + 2, "\f" :: acc)
                   | c => go (k + 2, String.str c :: acc)
            end
        in go (i, []) end
      fun number i =
        let
          fun go j = if j < n andalso Char.contains "+-.eE0123456789" (String.sub (line, j)) then go (j + 1) else j
          val j = go i
        in case Real.fromString (String.substring (line, i, j - i)) of SOME r => (Num r, j) | NONE => raise Bad end
      fun word (w, i) = if String.isPrefix w (String.extract (line, i, NONE)) then (Other, i + size w) else raise Bad
      fun value i =
        let val i = ws i
        in
          case at i of
            #"\"" => let val (s, j) = str (i + 1) in (Str s, j) end
          | #"[" => array (i + 1)
          | #"{" => object (i + 1)
          | #"t" => word ("true", i)
          | #"f" => word ("false", i)
          | #"n" => word ("null", i)
          | _ => number i
        end
      and array i =
        let
          val i = ws i
          fun more (acc, i) =
            let val (v, j) = value i
                val j = ws j
            in case at j of
                 #"," => more (v :: acc, j + 1)
               | #"]" => (Arr (rev (v :: acc)), j + 1)
               | _ => raise Bad
            end
        in if at i = #"]" then (Arr [], i + 1) else more ([], i) end
      and object i =
        let
          val i = ws i
          fun field (acc, i) =
            let
              val i = ws i
              val (k, j) = if at i = #"\"" then str (i + 1) else raise Bad
              val j = ws j
              val (v, j) = if at j = #":" then value (j + 1) else raise Bad
              val j = ws j
            in case at j of
                 #"," => field ((k, v) :: acc, j + 1)
               | #"}" => (Obj (rev ((k, v) :: acc)), j + 1)
               | _ => raise Bad
            end
        in if at i = #"}" then (Obj [], i + 1) else field ([], i) end
      val i = ws 0
      val (v, j) = if at i = #"{" then object (i + 1) else raise Bad
    in
      if ws j = n then SOME v else NONE
    end
    handle Bad => NONE | Subscript => NONE

  fun event line =
    case parse line of
      SOME (Obj fields) =>
        let
          fun get k = Option.map #2 (List.find (fn (x, _) => x = k) fields)
          fun num k = case get k of SOME (Num r) => r | _ => 0.0
          fun strs (Arr vs) = SOME (List.mapPartial (fn Str s => SOME s | _ => NONE) vs)
            | strs _ = NONE
        in
          case get "path" of
            SOME (Str path) =>
              SOME {path = path, verdict = (case get "verdict" of SOME (Str v) => v | _ => ""),
                    wall = num "wall", cpu = num "user" + num "system",
                    suite = (case get "suite" of SOME (Str s) => SOME s | _ => NONE),
                    tags = (case get "tags" of SOME a => strs a | NONE => NONE)}
          | _ => NONE
        end
    | _ => NONE

  (* ---- Runs and their events *)
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun exists p = OS.FileSys.access (p, [])
  fun entries path =
    let
      val d = OS.FileSys.openDir path
      fun go acc = case OS.FileSys.readDir d of NONE => acc | SOME n => go (n :: acc)
    in go [] before OS.FileSys.closeDir d end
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
      val tests = go [] before TextIO.closeIn s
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
    in ListSort.sort byCpu (StringMap.listItems m) end

  fun unique xs = List.foldr (fn (x, acc) => if List.exists (fn y => y = x) acc then acc else x :: acc) [] xs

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
      (* the longest chain that ends with a test, and the test before it in
         that chain; ~1.0 not yet known, ~2.0 on the way (an edge that would
         close a cycle counts for nothing) *)
      val finish = Array.array (n, ~1.0)
      val prev = Array.array (n, NONE : int option)
      fun chain i =
        let val f = Array.sub (finish, i)
        in
          if f >= 0.0 then f
          else if f < ~1.5 then 0.0
          else
            (Array.update (finish, i, ~2.0);
             let
               val (best, from) = List.foldl (fn (d, (b, w)) => let val c = chain d in if c > b then (c, SOME d) else (b, w) end)
                                             (0.0, NONE) (Vector.sub (preds, i))
               val f = #wall (Vector.sub (v, i)) + best
             in Array.update (finish, i, f); Array.update (prev, i, from); f end)
        end
      val (wall, last) = List.foldl (fn (i, (b, w)) => let val c = chain i in if c > b then (c, SOME i) else (b, w) end)
                                    (0.0, NONE) (List.tabulate (n, fn i => i))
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
  fun fix (d, r) = Real.fmt (StringCvt.FIX (SOME d)) r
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
      val line = go NONE before TextIO.closeIn s
      fun processors l =
        case String.fields (fn c => c = #"%") l of
          [_, tail] => (case String.tokens (fn c => c = #" " orelse c = #")") tail of
                          ["of", k] => Int.fromString k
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
               SOME k => "  against the run's CPU over its " ^ Int.toString k ^ " processors: "
                         ^ fix (1, cpu / real k) ^ " s each\n"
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
          SOME s => [("over", (if Real.== (s, Real.realFloor s) then fix (0, s) else fix (1, s)) ^ " s or more of CPU",
                      ListSort.sort byCost (List.filter (fn t : test => #cpu t >= s) tests))]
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
