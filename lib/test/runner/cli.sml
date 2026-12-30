(* The command line: list, run, explain, stats, slow, components, levels,
   shards, doctor. *)
structure Cli :> CLI =
struct
  fun say s = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)
  exception Usage of string

  fun trim s = Substring.string (Substring.dropl Char.isSpace (Substring.dropr Char.isSpace (Substring.full s)))

  fun shQuote s =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  val valuedList = ["--level", "--tier", "--profile", "-j", "--mem", "--root", "--out", "--history", "--since", "--changed",
                    "--repeat", "--over", "--component", "--seed", "--shard", "--count", "--set"]
  val flagsList = ["--accept", "--affected", "--dry-run", "--failed", "--informed", "--keep", "--needs", "--no-build",
                   "--strict", "--tsv", "--under-load", "--until-fail", "--write"]
  val valuedSet = StringSet.fromList valuedList
  val flagsSet = StringSet.fromList flagsList

  (* single-pass option parser: distinguishes option values from flags/positionals
     and rejects missing option values and unknown options *)
  fun parseRest args =
    let
      fun go ([], opts, fls, posRev) = {opts = opts, flags = fls, words = rev posRev}
        | go (a :: rest, opts, fls, posRev) =
            if StringSet.member (valuedSet, a) then
              case rest of
                [] => raise Usage (a ^ " wants a value")
              | v :: more => go (more, StringMap.insert (opts, a, v), fls, posRev)
            else if StringSet.member (flagsSet, a) then
              go (rest, opts, StringSet.add (fls, a), posRev)
            else if size a > 1 andalso String.isPrefix "-" a then
              raise Usage ("no option " ^ a ^ " (rune-test --help)")
            else
              go (rest, opts, fls, a :: posRev)
    in go (args, StringMap.empty, StringSet.empty, []) end

  val usage = String.concatWith "\n"
    ["usage: rune-test COMMAND [FILTER...] [OPTION...]",
     "  list [FILTER...]          the tests and their tags (--needs: and what each needs); nothing runs",
     "  run [FILTER...]           the tests the filters and --level select (every test without either),",
     "                            after a make of the targets they need (--no-build: none, a test whose",
     "                            target is out of date fails; --dry-run: what it would make and run)",
     "  explain FILTER...         each test's command, directory and needs",
     "  stats [RUN] [--tsv]       what a run cost",
     "  slow [RUN] [--over S]     the tests of a run over the limits on a test's CPU",
     "  components [FILTER...]    the map of components, and what is wrong with it",
     "  levels [--write [RUN...]] the levels, and what is wrong with them; --write makes the file anew",
     "  shards [FILTER...]        the selection in --count N shards (8), and what is wrong with them",
     "  doctor [FILTER...]        the capabilities the tests require, probed",
     "  guard PART [OPTION...]    the coverage guard: coverage, coverage-nightly, mutants, faults, check, sets (docs/testing.md)",
     "options: --level L (--tier L, --profile L), --seed N, -j N, --mem MB, --keep, --failed, --accept,",
     "  --strict, --informed, --component NAME[,NAME], --changed [REV|FILE], --affected, --since REV,",
     "  --repeat N, --until-fail, --under-load, --root DIR, --out DIR, --history FILE, --tsv, --over S,",
     "  --write, --no-build, --dry-run, --needs, --shard I/N, --count N, --set FILE, --help (-h)",
     "(docs/testing.md, lib/test/runner/cli_sig.sml)"]

  fun number (name, opts, default) =
    case StringMap.find (opts, name) of
      NONE => default
    | SOME v =>
        ((case Int.fromString v of SOME n => n | NONE => raise Usage (name ^ " wants a number"))
         handle Overflow => raise Usage (name ^ " wants a smaller number"))

  (* guard against stack overflow on deeply nested filter expressions *)
  val maxFilterDepth = 256
  fun checkFilterDepth s =
    let
      val n = size s
      fun go (i, parenDepth, bangRun) =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #"(" then
              let val d = parenDepth + 1
              in if d + bangRun > maxFilterDepth then raise Usage "the filter nests too deeply"
                 else go (i + 1, d, 0) end
            else if c = #")" then go (i + 1, Int.max (0, parenDepth - 1), 0)
            else if c = #"!" then
              let val b = bangRun + 1
              in if parenDepth + b > maxFilterDepth then raise Usage "the filter nests too deeply"
                 else go (i + 1, parenDepth, b) end
            else if Char.isSpace c then go (i + 1, parenDepth, bangRun)
            else go (i + 1, parenDepth, 0)
          end
    in go (0, 0, 0) end

  (* a time in seconds, as a whole number where it is one *)
  fun seconds t =
    let val r = Time.toReal t
    in (if Real.isFinite r andalso Real.== (r, Real.realFloor r)
        then Real.fmt (StringCvt.FIX (SOME 0)) r else Time.toString t) ^ " s" end

  (* the processors this program may use less the machine's load, but at
     least half of them: the load is a minute's mean, which still counts
     the work that has just ended (the tools make check builds first), and
     on a busy machine it alone would leave a run a single processor *)
  fun freeProcessors () =
    let
      val n = Int.max (1, Runtime.processors ())
      val s = TextIO.openIn "/proc/loadavg"
      val lineOpt = TextIO.inputLine s handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
      val load = case lineOpt of
                   SOME l => (case String.tokens Char.isSpace l of x :: _ => getOpt (Real.fromString x, 0.0) | [] => 0.0)
                 | NONE => 0.0
      val busy = if Real.isFinite load andalso load > 0.0 then
                   if load >= real n then n else Real.round load
                 else 0
    in Int.max (Int.max (1, n div 2), n - busy) end
    handle IO.Io _ => Int.max (1, Runtime.processors ())

  (* the megabytes the machine has free, or 8000 where it does not say *)
  fun freeMemory () =
    let
      val s = TextIO.openIn "/proc/meminfo"
      fun go () = case TextIO.inputLine s of
                    NONE => 8000
                  | SOME l => (case String.tokens Char.isSpace l of
                                 ["MemAvailable:", kb, _] =>
                                   ((getOpt (Int.fromString kb, 8000000) div 1024) handle Overflow => 8000)
                               | _ => go ())
      val res = go () handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in res end
    handle IO.Io _ => 8000

  (* the lines of a file, without empty ones, stripping optional CR *)
  fun fileLines file =
    let
      val s = TextIO.openIn file
      val txt = TextIO.inputAll s handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
      fun clean l = if String.isSuffix "\r" l then String.substring (l, 0, size l - 1) else l
    in List.filter (fn l => l <> "") (List.map clean (String.tokens (fn c => c = #"\n") txt)) end
    handle IO.Io _ => raise Usage ("cannot read " ^ file)

  (* the lines a command of git prints, or `Usage why` when it fails *)
  fun git (command, why) =
    let
      val tmp = OS.FileSys.tmpName ()
      val ok = OS.Process.isSuccess (OS.Process.system ("{ " ^ command ^ "; } > " ^ shQuote tmp ^ " 2> /dev/null"))
      val paths = (if ok then fileLines tmp else [])
                  handle e => (OS.FileSys.remove tmp handle OS.SysErr _ => (); raise e)
    in (OS.FileSys.remove tmp handle OS.SysErr _ => ()); if ok then paths else raise Usage why end

  (* the paths that changed since a revision, in the work tree and not yet
     known to git, by git *)
  fun changedSince rev =
    git ("git diff --name-only " ^ shQuote rev ^ " -- && git ls-files --others --exclude-standard",
         "git cannot say what changed since " ^ rev)

  (* whether a word names a file, and whether git knows it as a commit *)
  fun isFile w = (OS.FileSys.access (w, []) andalso not (OS.FileSys.isDir w)) handle OS.SysErr _ => false
  fun isRevision w =
    OS.Process.isSuccess (OS.Process.system ("git rev-parse --verify --quiet " ^ shQuote (w ^ "^{commit}") ^ " > /dev/null 2>&1"))

  (* the command line with the value of --changed said: the word after it
     when that is a file or a revision, else HEAD; --affected is
     --changed HEAD, and --since REV is --changed REV *)
  fun normalize args =
    let
      fun go ("--changed" :: w :: rest) =
            if not (String.isPrefix "-" w) andalso (isFile w orelse isRevision w) then "--changed" :: w :: go rest
            else "--changed" :: "HEAD" :: go (w :: rest)
        | go ["--changed"] = ["--changed", "HEAD"]
        | go ("--affected" :: rest) = "--changed" :: "HEAD" :: go rest
        | go ("--since" :: w :: rest) = "--changed" :: w :: go rest
        | go (a :: rest) = a :: go rest
        | go [] = []
    in go args end

  fun has (xs, x) = List.exists (fn y => y = x) xs
  fun componentsOf ({meta, ...} : {path : string, meta : Test.meta, leaf : 'a}) = Components.ofTags (#tags meta)

  (* the tests of the components a change touched, by the map `map`, with
     the level milestone when a changed path is the build's; every test
     when a changed path is in no component, or the build files cannot be
     planned *)
  fun changedTests (map, mapFile, tests : {path : string, meta : Test.meta, leaf : 'a} list, changed) =
    let
      val plans = ref NONE
      fun usersOf path =
        case Components.library path of
          NONE => []
        | SOME dir =>
            let
              val ps = case !plans of
                         SOME ps => ps
                       | NONE => let val ps = Components.plans () in plans := SOME ps; ps end
            in Components.users (map, ps) dir end
    in
      case Components.touched {map = map, changed = changed, users = usersOf} of
        {unmapped = p :: _, ...} =>
          (say ("changed: " ^ p ^ " is in no component of " ^ mapFile ^ ", so every test is\n"); tests)
      | {components, ...} =>
          let
            val compSet = StringSet.fromList components
            val smoke = List.exists (fn p => Components.owners (map, p) = ["build"]) changed
          in
            say ("changed: " ^ Int.toString (length changed) ^ " paths, in the components "
                 ^ String.concatWith "," components ^ (if smoke then ", and the level milestone" else "") ^ "\n");
            List.filter (fn t => List.exists (fn c => StringSet.member (compSet, c)) (componentsOf t)
                                 orelse (smoke andalso has (#tags (#meta t), "milestone"))) tests
          end
    end
    handle Fail m => (say ("changed: " ^ m ^ ", so every test is\n"); tests)

  (* what is wrong with the map for the paths git tracks, and the tests
     that name no component or one the map does not: a line FAIL each,
     after the paths and tests of each component *)
  fun checkComponents (map, mapFile, tests : {path : string, meta : Test.meta, leaf : 'a} list) =
    let
      val tracked = git ("git ls-files", "git cannot list the tracked paths")
      val {unmapped, ambiguous, unused} = Components.check (map, tracked)
      val names = Components.names map
      val nameSet = StringSet.fromList names
      val untagged = List.filter (fn t => null (componentsOf t)) tests
      val unknown = List.concat (List.map (fn t => List.mapPartial (fn c => if StringSet.member (nameSet, c) then NONE else SOME (#path t, c))
                                                                   (componentsOf t)) tests)
      fun tally (keys, m) = List.foldl (fn (k, m) => StringMap.insert (m, k, 1 + getOpt (StringMap.find (m, k), 0))) m keys
      val paths = List.foldl (fn (p, m) => case Components.owners (map, p) of [c] => tally ([c], m) | _ => m) StringMap.empty tracked
      val tested = List.foldl (fn (t, m) => tally (componentsOf t, m)) StringMap.empty tests
      fun count c = (getOpt (StringMap.find (paths, c), 0), getOpt (StringMap.find (tested, c), 0))
      val wide = List.foldl (fn (c, w) => Int.max (w, size c)) 9 names
      val problems = length unmapped + length ambiguous + length unused + length untagged + length unknown
    in
      say (StringCvt.padRight #" " wide "component" ^ StringCvt.padLeft #" " 8 "paths" ^ StringCvt.padLeft #" " 8 "tests" ^ "\n");
      List.app (fn c => let val (p, t) = count c
                        in say (StringCvt.padRight #" " wide c ^ StringCvt.padLeft #" " 8 (Int.toString p)
                                ^ StringCvt.padLeft #" " 8 (Int.toString t) ^ "\n") end) names;
      List.app (fn p => say ("FAIL unmapped: " ^ p ^ " matches no line of " ^ mapFile ^ "\n")) unmapped;
      List.app (fn (p, gs) => say ("FAIL ambiguous: " ^ p ^ " matches " ^ String.concatWith " and " gs ^ "\n")) ambiguous;
      List.app (fn g => say ("FAIL unused: " ^ g ^ " matches no tracked path\n")) unused;
      List.app (fn t => say ("FAIL untagged: " ^ #path t ^ " names no component\n")) untagged;
      List.app (fn (p, c) => say ("FAIL unknown: " ^ p ^ " names " ^ c ^ ", which " ^ mapFile ^ " does not\n")) unknown;
      say ("components: " ^ Int.toString (length names) ^ " components, " ^ Int.toString (length tracked) ^ " paths, "
           ^ Int.toString (length tests) ^ " tests, " ^ Int.toString problems ^ " problems\n");
      problems = 0
    end

  (* every processor kept busy beside a run, to find what time makes fail:
     the busy processes, a group each *)
  fun unload pids =
    List.app (fn p => ((Subprocess.kill (p, Posix.Signal.kill); ignore (Subprocess.wait (SOME p))) handle OS.SysErr _ => ())) pids

  fun load () =
    let
      val n = Int.max (1, Runtime.processors ())
      fun go (0, pids) = pids
        | go (k, pids) =
            let
              val p = Subprocess.spawn {program = "/bin/sh", args = ["sh", "-c", "while :; do :; done"], env = NONE, search = false,
                                        dir = NONE, stdin = NONE, stdout = NONE, stderr = NONE, group = true, limits = Subprocess.unlimited}
                      handle e => (unload pids; raise e)
            in go (k - 1, p :: pids) end
    in go (n, []) end

  (* the distinct words of xs, sorted *)
  fun distinct xs = ListSort.sortUnique String.compare xs

  (* the seed of the level milestone's window: --seed, or the number of
     commits HEAD has, or 0 outside git *)
  fun seedOf opts =
    case StringMap.find (opts, "--seed") of
      SOME v =>
        ((case Int.fromString v of SOME n => n | NONE => raise Usage "--seed wants a number")
         handle Overflow => raise Usage "--seed wants a smaller number")
    | NONE => (case git ("git rev-list --count HEAD", "") of [l] => (getOpt (Int.fromString l, 0) handle Overflow => 0) | _ => 0)
              handle Usage _ => 0

  fun mainWith {tests, capabilities, quarantine, components = mapFile, levels = {file = levelsFile, rules}, forced, listed} =
    let
      val raw = CommandLine.arguments ()
      (* --help or -h anywhere, the usage and nothing run; no words at all, the
         same, a mistake *)
      val () = if List.exists (fn a => a = "--help" orelse a = "-h") raw then (say (usage ^ "\n"); OS.Process.exit OS.Process.success)
               else if null raw then raise Usage ("no command\n" ^ usage)
               else ()
      val args = normalize raw
      val (command, rest) = case args of c :: r => (c, r) | [] => raise Usage ("no command\n" ^ usage)
      val {opts, flags, words = posWords} = parseRest rest
      fun opt name = StringMap.find (opts, name)
      fun hasFlag name = StringSet.member (flags, name)
      (* the level: --level, or --tier or --profile, its old names *)
      val level = case opt "--level" of
                    SOME l => SOME l
                  | NONE => (case opt "--tier" of NONE => opt "--profile" | t => t)
      val takesFilter = has (["list", "run", "explain", "components", "shards", "doctor"], command)
      (* each word a filter, and the tests of any of them (only for commands that take filters) *)
      val filterText =
        if takesFilter then String.concatWith " | " (List.map (fn w => "(" ^ w ^ ")") posWords)
        else ""
      val filterExpr =
        if not takesFilter then ""
        else
          case level of
            NONE => filterText
          | SOME l => if filterText = "" then Levels.select l
                      else "(" ^ filterText ^ ") & (" ^ Levels.select l ^ ")"
      val filter =
        if not takesFilter then TestFilter.all
        else
          (checkFilterDepth filterExpr;
           TestFilter.parse filterExpr
           handle TestFilter.Parse m => raise Usage ("the filter: " ^ m))
      val root = getOpt (opt "--root", ".")
      val () = Run.accept := hasFlag "--accept"
      val history = getOpt (opt "--history", "build/test-history.tsv")
      (* the levels of the tests, by the file of the levels and the seed *)
      val record = if levelsFile = "" then Levels.empty
                   else Levels.read levelsFile handle Fail why => raise Usage why
      val seed = seedOf opts
      (* the map of components, read when a command needs it *)
      val map = ref NONE
      fun theMap () =
        case !map of
          SOME m => m
        | NONE =>
            if mapFile = "" then raise Usage "these tests have no map of components"
            else let val m = Components.read mapFile handle Fail why => raise Usage why in map := SOME m; m end
      (* the inventory's tests, with their levels, and those the command line
         selects *)
      fun selection (tree : Run.command Test.tree) =
        let
          val all = Levels.tag {rules = rules, record = record, seed = seed, after = #after : Run.command -> string list}
                               (Test.leaves tree)
          val selected = List.filter (fn {path, meta, ...} => TestFilter.matches filter {path = path, tags = #tags meta}) all
          (* of those, the tests a file names by path (--set FILE), a set that
             thousands of filters would name slowly *)
          val selected =
            case opt "--set" of
              NONE => selected
            | SOME file =>
                let
                  val setLines =
                    List.filter (fn l => l <> "" andalso not (String.isPrefix "#" l))
                                (List.map trim (fileLines file))
                  val named = Run.index (Vector.fromList setLines)
                in List.filter (fn {path, ...} => isSome (named path)) selected end
          (* the tests of the components --component names, and of what
             changed since the revision --changed names (or in the paths its
             file lists) *)
          val selected =
            case opt "--component" of
              NONE => selected
            | SOME text =>
                let
                  val names = List.filter (fn s => s <> "") (List.map trim (String.tokens (fn c => c = #",") text))
                  val () = if null names then raise Usage "--component wants at least one component name" else ()
                  val knownSet = StringSet.fromList (Components.names (theMap ()))
                in
                  case List.find (fn n => not (StringSet.member (knownSet, n))) names of
                    SOME n => raise Usage ("no component " ^ n ^ " in " ^ mapFile)
                  | NONE =>
                      let val wanted = StringSet.fromList names
                      in List.filter (fn t => List.exists (fn c => StringSet.member (wanted, c)) (componentsOf t)) selected end
                end
          val selected =
            case opt "--changed" of
              NONE => selected
            | SOME w => changedTests (theMap (), mapFile, selected, if isFile w then fileLines w else changedSince w)
          val selected =
            if hasFlag "--failed" then
              let val h = TestHistory.read history
              in List.filter (fn {path, ...} => TestHistory.failedLast (h, path)) selected end
            else selected
          (* the level quick, informed by the history: and every test that
             failed last time or whose verdict changed among its last five
             runs (TestHistory.shaky) *)
          val selected =
            if level = SOME "quick" orelse hasFlag "--informed" then
              let
                val h = TestHistory.read history
                val shakySet =
                  List.foldl (fn (e, s) => if TestHistory.shaky e then StringSet.add (s, #path e) else s)
                             StringSet.empty (TestHistory.entries h)
                val selSet = List.foldl (fn ({path, ...}, s) => StringSet.add (s, path)) StringSet.empty selected
                val extra =
                  List.filter (fn {path, ...} => StringSet.member (shakySet, path)
                                                 andalso not (StringSet.member (selSet, path))) all
              in
                selected @ extra
              end
            else selected
          (* and the tests they wait for, and those they wait for: iterative DFS *)
          val selected =
            let
              val allV = Vector.fromList all
              val find = Run.index (Vector.map #path allV)
              val chosen = Array.array (Vector.length allV, false)
              val initStack = ref ([] : int list)
              fun push i =
                if Array.sub (chosen, i) then ()
                else (Array.update (chosen, i, true); initStack := i :: !initStack)
              val () = List.app (fn {path, ...} => case find path of SOME i => push i | NONE => ()) selected
              (* the tests that run in every run: the canaries *)
              val () = if command = "run" then
                         Vector.appi (fn (i, {meta, ...}) => if List.exists (fn t => t = "always") (#tags meta) then push i else ())
                                     allV
                       else ()
              fun walk [] = ()
                | walk (i :: stack) =
                    let
                      val nextStack =
                        List.foldl (fn (p, stk) =>
                                      case find p of
                                        SOME j => if Array.sub (chosen, j) then stk
                                                  else (Array.update (chosen, j, true); j :: stk)
                                      | NONE => stk)
                                   stack (#after (#leaf (Vector.sub (allV, i)) : Run.command))
                    in walk nextStack end
              val () = walk (!initStack)
            in Vector.foldri (fn (i, x, acc) => if Array.sub (chosen, i) then x :: acc else acc) [] allV end
        in
          (all, selected)
        end
      (* the tests of check in the levels milestone and campaign must be
         complete: what they lack is an error *)
      fun strict tags = hasFlag "--strict" orelse (case level of SOME l => Levels.strict (l, tags) | NONE => false)
      (* the make of the targets the tests need: the make that started the
         runner, or make; none with --no-build, or in a test of a run in
         this tree that makes nothing (RUNE_TEST_NO_BUILD, Run.command) *)
      val inherited = case OS.Process.getEnv "RUNE_TEST_NO_BUILD" of
                          NONE => false
                        | SOME dir => (OS.FileSys.fullPath dir = OS.FileSys.fullPath root) handle OS.SysErr _ => false
      val make = {command = case OS.Process.getEnv "MAKE" of SOME m => if m = "" then "make" else m | NONE => "make",
                  forced = forced, build = not (hasFlag "--no-build" orelse inherited)}
      (* the shards of a selection, balanced by the CPU the file of the
         levels predicts, which is the same in every job of a workflow *)
      val after = #after : Run.command -> string list
      fun shards (all, whole) count =
        Shards.split {count = count, cost = Levels.cost {rules = rules, record = record, after = after} all, after = after}
                     whole
      (* --shard I/N: the I-th of N shards, each test with what it waits for *)
      val shard =
        case opt "--shard" of
          NONE => NONE
        | SOME text => SOME (Shards.parse text handle Fail m => raise Usage m)
      fun sharded (all, selected) =
        case shard of
          NONE => (all, selected)
        | SOME {index, count} => (all, List.nth (shards (all, selected) count, index - 1))
      fun cpusArg () =
        let val c = number ("-j", opts, freeProcessors ())
        in if c < 1 then raise Usage "-j wants a positive number of processors" else c end
      fun memArg () =
        let val m = number ("--mem", opts, freeMemory ())
        in if m < 0 then raise Usage "--mem wants a non-negative number of megabytes" else m end
      val tree = tests ()
      val (all, whole) = selection tree
      val (all, selected) = sharded (all, whole)
      (* a run that builds makes first what the inventory lists tests from
         and its tests (of its shard) need, and reads the inventory again *)
      val (all, selected) =
        if command <> "run" orelse not (#build make) orelse hasFlag "--dry-run" then (all, selected)
        else
          case List.filter (fn t => List.exists (fn l => l = t) listed)
                           (distinct (List.concat (List.map (fn {meta, ...} => #needs meta) selected))) of
            [] => (all, selected)
          | first => if Run.makeFirst {make = make, root = root, cpus = cpusArg (), targets = first}
                     then sharded (selection (tests ()))
                     else (all, selected)
      (* a run's events, for stats and slow: the run the word names, or the
         last that has ended, its tests' tags and edges from the inventory
         where its events lack them *)
      fun measured () =
        let
          val run = case posWords of [] => NONE | [r] => SOME r | _ => raise Usage (command ^ " takes one run")
          val events = Costs.find {out = getOpt (opt "--out", "tests/out/r"), run = run}
                       handle Fail m => raise Usage m
          val known = List.foldl (fn ({path, meta, leaf = c : Run.command}, m) =>
                                    StringMap.insert (m, path, {tags = #tags meta, after = #after c}))
                                 StringMap.empty all
        in
          (events, Costs.read {events = events, inventory = fn p => StringMap.find (known, p)} handle Fail m => raise Usage m)
        end
      (* a dry run: what a run would make and run, and nothing made or run *)
      fun dryRun () =
        let
          val runnable = List.filter (fn {meta, ...} => not (isSome (#pending meta))) selected
          val lacking = List.map (fn {path, meta, ...} => (path, meta, Requirements.missing (capabilities, #requires meta)))
                                 runnable
          val targets = distinct (List.concat (List.map (fn (_, meta : Test.meta, l) => if null l then #needs meta else [])
                                                        lacking))
          val log = OS.FileSys.tmpName ()
          val staleList = Run.stale {make = make, root = root, targets = targets, log = log}
                          handle e => (OS.FileSys.remove log handle OS.SysErr _ => (); raise e)
          val () = OS.FileSys.remove log handle OS.SysErr _ => ()
          val staleSet = StringSet.fromList staleList
        in
          say ("dry run of " ^ Int.toString (length selected) ^ " tests: nothing is made or run. "
               ^ Int.toString (length targets) ^ " targets needed, " ^ Int.toString (length staleList)
               ^ " of them missing or out of date" ^ (if #build make then ", which the run would make ("
                                                    ^ #command make ^ " -k):\n"
                                                    else "; the run would not make them (--no-build):\n"));
          List.app (fn t => say ("make " ^ t ^ (if StringSet.member (staleSet, t) then "  (missing or out of date)"
                                                 else "  (up to date)") ^ "\n"))
                   targets;
          List.app (fn {path, meta, ...} => case #pending meta of
                                              SOME why => say ("skip " ^ path ^ "  (pending: " ^ why ^ ")\n")
                                            | NONE => ())
                   selected;
          List.app (fn (path, meta : Test.meta, l) =>
                      say ((case l of
                              [] => "run " ^ path ^ (case #needs meta of [] => "" | ns => "  (needs " ^ String.concatWith " " ns ^ ")")
                            | _ => (if strict (#tags meta) then "error " else "skip ") ^ path ^ "  (requires "
                                   ^ String.concatWith "; " (List.map (fn (c, hint) => c ^ ": " ^ hint) l) ^ ")")
                           ^ "\n"))
                   lacking
        end
    in
      case command of
        "list" =>
          (List.app (fn {path, meta, ...} =>
                       say (path ^ (case #tags meta of
                                      [] => ""
                                    | ts => "  [" ^ String.concatWith "," ts ^ "]")
                                 ^ (if hasFlag "--needs" then
                                      (case #needs meta of [] => "" | ns => "  needs " ^ String.concatWith " " ns)
                                      ^ (case #requires meta of [] => "" | rs => "  requires " ^ String.concatWith " " rs)
                                    else "")
                                 ^ "\n")) selected;
           say (Int.toString (length selected) ^ " tests\n"))
      | "run" =>
          if hasFlag "--dry-run" then dryRun () else
          let
            val cpus = cpusArg ()
            val mem = memArg ()
            val untilFail = hasFlag "--until-fail"
            val times = number ("--repeat", opts, if untilFail then 100 else 1)
            val () = if times < 1 then raise Usage "--repeat wants a positive number" else ()
            (* a run that make started says how to run it without make *)
            val () = case OS.Process.getEnv "MAKELEVEL" of
                       SOME _ => say ("rune-test: make runs bin/rune-test " ^ String.concatWith " " args ^ "\n")
                     | NONE => ()
            val lines =
              if quarantine = "" then []
              else Expectations.read quarantine handle Expectations.Parse m => raise Usage m
            fun once () =
              Run.run {tests = List.map (fn {path, meta, leaf} => (path, meta, leaf)) selected, root = root,
                       out = getOpt (opt "--out", "tests/out/r"), history = history,
                       cpus = cpus, memory = mem,
                       keep = hasFlag "--keep", reader = Report.reader (), capabilities = capabilities,
                       strict = fn {tags, ...} => strict tags,
                       quarantine = lines,
                       about = [("level", getOpt (level, "")), ("filter", filterText), ("seed", Int.toString seed),
                                ("shard", getOpt (opt "--shard", ""))],
                       make = make}
            (* --repeat N runs the selection N times; --until-fail until a run
               fails, at most N times (100 when N is not given) *)
            val busy = if hasFlag "--under-load" then load () else []
            fun go (k, allOk) =
              if k > times then allOk
              else
                let
                  val () = if times > 1 then say ("run " ^ Int.toString k ^ " of " ^ Int.toString times ^ "\n") else ()
                  val ok = once () handle e => (unload busy; raise e)
                in if not ok andalso untilFail then false else go (k + 1, allOk andalso ok) end
            val ok = go (1, true)
          in unload busy; OS.Process.exit (if ok then OS.Process.success else OS.Process.failure) end
      | "explain" =>
          List.app (fn {path, meta, leaf = c : Run.command} =>
                      say (path ^ "\n  command: " ^ String.concatWith " " (#args c)
                           ^ "\n  directory: " ^ getOpt (#dir c, "(its own)")
                           ^ "\n  tags: " ^ String.concatWith "," (#tags meta)
                           ^ "\n  cpus: " ^ Int.toString (getOpt (#cpus meta, #cpus c))
                           ^ ", memory: " ^ Int.toString (getOpt (#memory meta, #memory c)) ^ " MB"
                           ^ "\n  pools: " ^ String.concatWith "," (#pools c)
                           ^ (if #exclusive c then "\n  exclusive" else "")
                           ^ "\n  after: " ^ String.concatWith "," (#after c)
                           ^ "\n  requires: " ^ String.concatWith "," (#requires meta)
                           ^ "\n  needs: " ^ String.concatWith " " (#needs meta)
                           ^ "\n  timeout: " ^ seconds (getOpt (#timeout meta, #timeout c)) ^ "\n"))
                   selected
      | "stats" =>
          let
            val (events, read) = measured ()
            val es = TestHistory.entries (TestHistory.read history)
            val flakyAll =
              ListSort.sort (fn (a : TestHistory.entry, b : TestHistory.entry) =>
                               case Int.compare (#flips b, #flips a) of
                                 EQUAL => String.compare (#path a, #path b)
                               | other => other)
                            (List.filter (fn e => #flips e > 0) es)
            val flakyTop = List.take (flakyAll, Int.min (10, length flakyAll))
          in
            say (Costs.stats {events = events, read = read, tsv = hasFlag "--tsv"});
            if hasFlag "--tsv" then ()
            else
              (say ("\nFlakiest in the history " ^ history ^ " (changes of verdict):\n");
               case flakyTop of
                 [] => say "  none\n"
               | flaky => List.app (fn e => say ("  " ^ #path e ^ " " ^ Int.toString (#flips e) ^ "\n")) flaky)
          end
      | "slow" =>
          let
            val (events, read) = measured ()
            val over = case opt "--over" of
                         NONE => NONE
                       | SOME v => (case Real.fromString v of
                                      SOME s =>
                                        if Real.isFinite s andalso s >= 0.0 then SOME s
                                        else raise Usage "--over wants a non-negative finite number of seconds"
                                    | NONE => raise Usage "--over wants a number of seconds")
          in say (Costs.slow {events = events, read = read, over = over, tsv = hasFlag "--tsv"}) end
      | "components" =>
          OS.Process.exit (if checkComponents (theMap (), mapFile, selected) then OS.Process.success else OS.Process.failure)
      | "levels" =>
          let
            val () = if levelsFile = "" then raise Usage "these tests have no file of levels" else ()
            (* --write: the file made anew, its CPU from the runs the words
               name (the last that has ended when none), a later run's over
               an earlier's *)
            val record =
              if not (hasFlag "--write") then record
              else
                let
                  val out = getOpt (opt "--out", "tests/out/r")
                  val runs = case posWords of [] => [NONE] | ws => List.map SOME ws
                  val files = List.map (fn run => Costs.find {out = out, run = run} handle Fail m => raise Usage m) runs
                  val known = List.foldl (fn ({path, meta, leaf = c : Run.command}, m) =>
                                            StringMap.insert (m, path, {tags = #tags meta, after = #after c}))
                                         StringMap.empty all
                  val cpus =
                    List.foldl (fn (file, m) =>
                                  List.foldl (fn (t : Costs.test, m) =>
                                                if #verdict t = "SKIP" then m else StringMap.insert (m, #path t, #cpu t))
                                             m (#tests (Costs.read {events = file, inventory = fn p => StringMap.find (known, p)}
                                                        handle Fail msg => raise Usage msg)))
                               StringMap.empty files
                  val {text, dropped} = Levels.write {rules = rules, record = record, after = #after : Run.command -> string list,
                                                      tests = all,
                                                      cpu = fn p => StringMap.find (cpus, p),
                                                      source = String.concatWith ", " files}
                  val () = FileIo.writeTextAtomic (levelsFile, text)
                in
                  List.app (fn d => say ("dropped: " ^ d ^ "\n")) dropped;
                  say ("levels: wrote " ^ levelsFile ^ " from " ^ Int.toString (StringMap.size cpus)
                       ^ " tests measured\n");
                  Levels.read levelsFile handle Fail why => raise Usage why
                end
            (* the tests tagged by the file as it is now *)
            val after = #after : Run.command -> string list
            val tagged = if hasFlag "--write"
                         then Levels.tag {rules = rules, record = record, seed = seed, after = after} (Test.leaves tree)
                         else all
            val {text, ok} = Levels.report {rules = rules, record = record, seed = seed, after = after, tests = tagged}
          in say text; OS.Process.exit (if ok then OS.Process.success else OS.Process.failure) end
      | "shards" =>
          let
            val count = number ("--count", opts, 8)
            val () = if count < 1 then raise Usage "--count wants a number of shards, 1 or more" else ()
            val cost = Levels.cost {rules = rules, record = record, after = after} all
            val parts = shards (all, whole) count
            val always = List.filter (fn {meta, ...} : {path : string, meta : Test.meta, leaf : Run.command} =>
                                        has (#tags meta, "always")) whole
            (* each test of the selection in one shard, a canary in all *)
            val seen = List.foldl (fn (part, m) =>
                                     List.foldl (fn ({path, ...}, m) =>
                                                   StringMap.insert (m, path, 1 + getOpt (StringMap.find (m, path), 0)))
                                                m part)
                                  StringMap.empty parts
            val wrong = List.filter (fn {path, meta, ...} =>
                                       StringMap.find (seen, path) <> SOME (if has (#tags meta, "always") then count else 1))
                                    whole
            val loads = List.map (fn part => List.foldl (fn ({path, meta, ...}, c) =>
                                                            if has (#tags meta, "always") then c else c + cost path) 0.0 part)
                                 parts
            val mean = List.foldl op+ 0.0 loads / real count
            val heaviest = List.foldl Real.max 0.0 loads
            val over = if mean > 0.0 then (heaviest / mean - 1.0) * 100.0 else 0.0
            val fix = Real.fmt (StringCvt.FIX (SOME 1))
            val ok = null wrong andalso over <= 10.0
          in
            say "shard   tests       CPU s\n";
            List.app (fn ((k, part), load) =>
                        say (StringCvt.padLeft #" " 5 (Int.toString k) ^ StringCvt.padLeft #" " 8 (Int.toString (length part))
                             ^ StringCvt.padLeft #" " 12 (fix load) ^ "\n"))
                     (ListPair.zip (ListPair.zip (List.tabulate (count, fn k => k + 1), parts), loads));
            List.app (fn {path, ...} => say ("FAIL shards: " ^ path ^ " is not in one shard\n")) wrong;
            if over > 10.0 then say ("FAIL shards: the heaviest is " ^ fix over ^ " % over the mean, more than 10 %\n") else ();
            say ("shards: " ^ Int.toString count ^ " of " ^ Int.toString (length whole - length always) ^ " tests and "
                 ^ Int.toString (length always) ^ " canaries in each, the heaviest " ^ fix over ^ " % over the mean of "
                 ^ fix mean ^ " s\n");
            OS.Process.exit (if ok then OS.Process.success else OS.Process.failure)
          end
      | "doctor" =>
          let
            val (_, neededRev) =
              List.foldl (fn ({meta, ...}, acc) =>
                            List.foldl (fn (r, (seen, out)) =>
                                          if StringSet.member (seen, r) then (seen, out)
                                          else (StringSet.add (seen, r), r :: out))
                                       acc (#requires meta))
                         (StringSet.empty, []) selected
            val needed = List.rev neededRev
            val missing = Requirements.missing (capabilities, needed)
          in
            List.app (fn r => case List.find (fn (m, _) => m = r) missing of
                                SOME (_, hint) => say ("  missing  " ^ r ^ ": " ^ hint ^ "\n")
                              | NONE => say ("  ok       " ^ r ^ "\n"))
                     needed;
            say ("doctor: " ^ Int.toString (length needed) ^ " capabilities for " ^ Int.toString (length selected) ^ " tests, "
                 ^ Int.toString (length missing) ^ " missing\n");
            OS.Process.exit (if null missing then OS.Process.success else OS.Process.failure)
          end
      | _ => raise Usage ("no command " ^ command ^ " (list, run, explain, stats, slow, components, levels, shards, doctor)")
    end
    handle Usage m => (TextIO.output (TextIO.stdErr, "rune-test: " ^ m ^ "\n"); TextIO.flushOut TextIO.stdErr;
                       Posix.Process.exit 0w2)

  fun main tree = mainWith {tests = fn () => tree, capabilities = [], quarantine = "", components = "",
                            levels = {file = "", rules = Levels.noRules}, forced = [], listed = []}
end
