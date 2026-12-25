(* The command line: list, run, explain, stats, slow, components, levels,
   shards, doctor. *)
structure Cli :> CLI =
struct
  fun say s = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)
  exception Usage of string

  (* the value of an option, and the words that are not options *)
  fun option (name, args) =
    let fun go (a :: v :: rest) = if a = name then SOME v else go (v :: rest) | go _ = NONE in go args end
  fun flag (name, args) = List.exists (fn a => a = name) args
  val valued = ["--level", "--tier", "--profile", "-j", "--mem", "--root", "--out", "--history", "--since", "--changed",
                "--repeat", "--over", "--component", "--seed", "--shard", "--count", "--set"]
  fun words args =
    let
      fun go (a :: v :: rest) = if List.exists (fn x => x = a) valued then go rest
                                else if String.isPrefix "-" a then go (v :: rest) else a :: go (v :: rest)
        | go [a] = if String.isPrefix "-" a then [] else [a]
        | go [] = []
    in go args end

  (* the options that take no value (--affected, --changed HEAD by
     normalize); an option in neither list is a mistake *)
  val flags = ["--accept", "--affected", "--dry-run", "--failed", "--informed", "--keep", "--needs", "--no-build",
               "--strict", "--tsv", "--under-load", "--until-fail", "--write"]
  (* the first word that is an option of neither, past the values of those that take one *)
  fun unknownOption args =
    let
      fun known a = List.exists (fn x => x = a) (valued @ flags)
      fun go (a :: rest) =
            if List.exists (fn x => x = a) valued then go (if null rest then [] else tl rest)
            else if size a > 1 andalso String.isPrefix "-" a andalso not (known a) then SOME a
            else go rest
        | go [] = NONE
    in go args end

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

  fun number (name, args, default) =
    case option (name, args) of
      NONE => default
    | SOME v => (case Int.fromString v of SOME n => n | NONE => raise Usage (name ^ " wants a number"))

  (* a time in seconds, as a whole number where it is one *)
  fun seconds t =
    let val r = Time.toReal t
    in (if Real.== (r, Real.realFloor r) then Real.fmt (StringCvt.FIX (SOME 0)) r else Time.toString t) ^ " s" end

  (* the processors this program may use less the machine's load, but at
     least half of them: the load is a minute's mean, which still counts
     the work that has just ended (the tools make check builds first), and
     on a busy machine it alone would leave a run a single processor *)
  fun freeProcessors () =
    let
      val s = TextIO.openIn "/proc/loadavg"
      val load = case TextIO.inputLine s of
                   SOME l => (case String.tokens Char.isSpace l of x :: _ => getOpt (Real.fromString x, 0.0) | [] => 0.0)
                 | NONE => 0.0
      val () = TextIO.closeIn s
      val n = Runtime.processors ()
    in Int.max (Int.max (1, n div 2), n - Real.round load) end
    handle IO.Io _ => Runtime.processors ()

  (* the megabytes the machine has free, or 8000 where it does not say *)
  fun freeMemory () =
    let
      val s = TextIO.openIn "/proc/meminfo"
      fun go () = case TextIO.inputLine s of
                    NONE => 8000
                  | SOME l => (case String.tokens Char.isSpace l of
                                 ["MemAvailable:", kb, _] => getOpt (Int.fromString kb, 8000000) div 1024
                               | _ => go ())
    in go () before TextIO.closeIn s end
    handle IO.Io _ => 8000

  (* the lines of a file, without empty ones *)
  fun fileLines file =
    let val s = TextIO.openIn file
    in List.filter (fn l => l <> "") (String.tokens (fn c => c = #"\n") (TextIO.inputAll s)) before TextIO.closeIn s end
    handle IO.Io _ => raise Usage ("cannot read " ^ file)

  (* the lines a command of git prints, or `Usage why` when it fails *)
  fun git (command, why) =
    let
      val tmp = OS.FileSys.tmpName ()
      val ok = OS.Process.isSuccess (OS.Process.system ("{ " ^ command ^ "; } > " ^ tmp ^ " 2> /dev/null"))
      val paths = if ok then fileLines tmp else []
    in (OS.FileSys.remove tmp handle OS.SysErr _ => ()); if ok then paths else raise Usage why end

  (* the paths that changed since a revision, in the work tree and not yet
     known to git, by git *)
  fun changedSince rev =
    git ("git diff --name-only '" ^ rev ^ "' -- && git ls-files --others --exclude-standard",
         "git cannot say what changed since " ^ rev)

  (* whether a word names a file, and whether git knows it as a commit *)
  fun isFile w = (OS.FileSys.access (w, []) andalso not (OS.FileSys.isDir w)) handle OS.SysErr _ => false
  fun isRevision w =
    not (List.exists (fn c => c = #"'") (String.explode w))
    andalso OS.Process.isSuccess (OS.Process.system ("git rev-parse --verify --quiet '" ^ w ^ "^{commit}' > /dev/null 2>&1"))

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
          let val smoke = List.exists (fn p => Components.owners (map, p) = ["build"]) changed
          in
            say ("changed: " ^ Int.toString (length changed) ^ " paths, in the components "
                 ^ String.concatWith "," components ^ (if smoke then ", and the level milestone" else "") ^ "\n");
            List.filter (fn t => List.exists (fn c => has (components, c)) (componentsOf t)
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
      val untagged = List.filter (fn t => null (componentsOf t)) tests
      val unknown = List.concat (List.map (fn t => List.mapPartial (fn c => if has (names, c) then NONE else SOME (#path t, c))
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
  fun load () =
    List.tabulate (Runtime.processors (), fn _ =>
      Subprocess.spawn {program = "/bin/sh", args = ["sh", "-c", "while :; do :; done"], env = NONE, search = false,
                        dir = NONE, stdin = NONE, stdout = NONE, stderr = NONE, group = true, limits = Subprocess.unlimited})
  fun unload pids =
    List.app (fn p => ((Subprocess.kill (p, Posix.Signal.kill); ignore (Subprocess.wait (SOME p))) handle OS.SysErr _ => ())) pids

  (* the distinct words of xs, sorted *)
  fun distinct xs =
    let fun go (a :: (rest as b :: _)) = if a = b then go rest else a :: go rest | go l = l
    in go (ListSort.sort String.compare xs) end

  (* the seed of the level milestone's window: --seed, or the number of
     commits HEAD has, or 0 outside git *)
  fun seedOf args =
    case option ("--seed", args) of
      SOME v => (case Int.fromString v of SOME n => n | NONE => raise Usage "--seed wants a number")
    | NONE => (case git ("git rev-list --count HEAD", "") of [l] => getOpt (Int.fromString l, 0) | _ => 0)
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
      val () = case unknownOption rest of SOME a => raise Usage ("no option " ^ a ^ " (rune-test --help)") | NONE => ()
      (* the level: --level, or --tier or --profile, its old names *)
      val level = case option ("--level", rest) of
                    SOME l => SOME l
                  | NONE => (case option ("--tier", rest) of NONE => option ("--profile", rest) | t => t)
      (* each word a filter, and the tests of any of them *)
      val filterText = String.concatWith " | " (List.map (fn w => "(" ^ w ^ ")") (words rest))
      val filter =
        TestFilter.parse (case level of
                            NONE => filterText
                          | SOME l => if filterText = "" then Levels.select l
                                      else "(" ^ filterText ^ ") & (" ^ Levels.select l ^ ")")
        handle TestFilter.Parse m => raise Usage ("the filter: " ^ m)
      val root = getOpt (option ("--root", rest), ".")
      val () = Run.accept := flag ("--accept", rest)
      val history = getOpt (option ("--history", rest), "build/test-history.tsv")
      (* the levels of the tests, by the file of the levels and the seed *)
      val record = if levelsFile = "" then Levels.empty
                   else Levels.read levelsFile handle Fail why => raise Usage why
      val seed = seedOf rest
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
            case option ("--set", rest) of
              NONE => selected
            | SOME file =>
                let val named = Run.index (Vector.fromList (List.filter (fn l => not (String.isPrefix "#" l)) (fileLines file)))
                in List.filter (fn {path, ...} => isSome (named path)) selected end
          (* the tests of the components --component names, and of what
             changed since the revision --changed names (or in the paths its
             file lists) *)
          val selected =
            case option ("--component", rest) of
              NONE => selected
            | SOME text =>
                let
                  val names = String.tokens (fn c => c = #",") text
                  val known = Components.names (theMap ())
                in
                  case List.find (fn n => not (has (known, n))) names of
                    SOME n => raise Usage ("no component " ^ n ^ " in " ^ mapFile)
                  | NONE => List.filter (fn t => List.exists (fn c => has (names, c)) (componentsOf t)) selected
                end
          val selected =
            case option ("--changed", rest) of
              NONE => selected
            | SOME w => changedTests (theMap (), mapFile, selected, if isFile w then fileLines w else changedSince w)
          val selected =
            if flag ("--failed", rest) then
              let val h = TestHistory.read history
              in List.filter (fn {path, ...} => TestHistory.failedLast (h, path)) selected end
            else selected
          (* the level quick, informed by the history: and every test that
             failed last time or whose verdict changed among its last five
             runs (TestHistory.shaky) *)
          val selected =
            if level = SOME "quick" orelse flag ("--informed", rest) then
              let
                val h = TestHistory.read history
                val shaky = List.map #path (List.filter TestHistory.shaky (TestHistory.entries h))
              in
                selected @ List.filter (fn {path, ...} => List.exists (fn p => p = path) shaky
                                                          andalso not (List.exists (fn {path = q, ...} => q = path) selected)) all
              end
            else selected
          (* and the tests they wait for, and those they wait for: a test runs
             with what it needs *)
          val selected =
            let
              val allV = Vector.fromList all
              val find = Run.index (Vector.map #path allV)
              val chosen = Array.array (Vector.length allV, false)
              fun choose i =
                if Array.sub (chosen, i) then ()
                else (Array.update (chosen, i, true);
                      List.app (fn p => case find p of SOME j => choose j | NONE => ())
                               (#after (#leaf (Vector.sub (allV, i)) : Run.command)))
              val () = List.app (fn {path, ...} => case find path of SOME i => choose i | NONE => ()) selected
              (* the tests that run in every run: the canaries *)
              val () = if command = "run" then
                         Vector.appi (fn (i, {meta, ...}) => if List.exists (fn t => t = "always") (#tags meta) then choose i else ())
                                     allV
                       else ()
            in Vector.foldri (fn (i, x, acc) => if Array.sub (chosen, i) then x :: acc else acc) [] allV end
        in
          (all, selected)
        end
      (* the tests of check in the levels milestone and campaign must be
         complete: what they lack is an error *)
      fun strict tags = flag ("--strict", rest) orelse (case level of SOME l => Levels.strict (l, tags) | NONE => false)
      (* the make of the targets the tests need: the make that started the
         runner, or make; none with --no-build, or in a test of a run in
         this tree that makes nothing (RUNE_TEST_NO_BUILD, Run.command) *)
      val inherited = case OS.Process.getEnv "RUNE_TEST_NO_BUILD" of
                          NONE => false
                        | SOME dir => (OS.FileSys.fullPath dir = OS.FileSys.fullPath root) handle OS.SysErr _ => false
      val make = {command = case OS.Process.getEnv "MAKE" of SOME m => if m = "" then "make" else m | NONE => "make",
                  forced = forced, build = not (flag ("--no-build", rest) orelse inherited)}
      (* the shards of a selection, balanced by the CPU the file of the
         levels predicts, which is the same in every job of a workflow *)
      val after = #after : Run.command -> string list
      fun shards (all, whole) count =
        Shards.split {count = count, cost = Levels.cost {rules = rules, record = record, after = after} all, after = after}
                     whole
      (* --shard I/N: the I-th of N shards, each test with what it waits for *)
      val shard =
        case option ("--shard", rest) of
          NONE => NONE
        | SOME text => SOME (Shards.parse text handle Fail m => raise Usage m)
      fun sharded (all, selected) =
        case shard of
          NONE => (all, selected)
        | SOME {index, count} => (all, List.nth (shards (all, selected) count, index - 1))
      val tree = tests ()
      val (all, whole) = selection tree
      val (all, selected) = sharded (all, whole)
      (* a run that builds makes first what the inventory lists tests from
         and its tests (of its shard) need, and reads the inventory again *)
      val (all, selected) =
        if command <> "run" orelse not (#build make) orelse flag ("--dry-run", rest) then (all, selected)
        else
          case List.filter (fn t => List.exists (fn l => l = t) listed)
                           (distinct (List.concat (List.map (fn {meta, ...} => #needs meta) selected))) of
            [] => (all, selected)
          | first => if Run.makeFirst {make = make, root = root, cpus = number ("-j", rest, freeProcessors ()), targets = first}
                     then sharded (selection (tests ()))
                     else (all, selected)
      (* a run's events, for stats and slow: the run the word names, or the
         last that has ended, its tests' tags and edges from the inventory
         where its events lack them *)
      fun measured () =
        let
          val run = case words rest of [] => NONE | [r] => SOME r | _ => raise Usage (command ^ " takes one run")
          val events = Costs.find {out = getOpt (option ("--out", rest), "tests/out/r"), run = run}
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
          val stale = Run.stale {make = make, root = root, targets = targets, log = log}
          val () = OS.FileSys.remove log handle OS.SysErr _ => ()
        in
          say ("dry run of " ^ Int.toString (length selected) ^ " tests: nothing is made or run. "
               ^ Int.toString (length targets) ^ " targets needed, " ^ Int.toString (length stale)
               ^ " of them missing or out of date" ^ (if #build make then ", which the run would make ("
                                                    ^ #command make ^ " -k):\n"
                                                    else "; the run would not make them (--no-build):\n"));
          List.app (fn t => say ("make " ^ t ^ (if List.exists (fn x => x = t) stale then "  (missing or out of date)"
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
                                 ^ (if flag ("--needs", rest) then
                                      (case #needs meta of [] => "" | ns => "  needs " ^ String.concatWith " " ns)
                                      ^ (case #requires meta of [] => "" | rs => "  requires " ^ String.concatWith " " rs)
                                    else "")
                                                  ^ "\n")) selected;
           say (Int.toString (length selected) ^ " tests\n"))
      | "run" =>
          if flag ("--dry-run", rest) then dryRun () else
          let
            (* a run that make started says how to run it without make *)
            val () = case OS.Process.getEnv "MAKELEVEL" of
                       SOME _ => say ("rune-test: make runs bin/rune-test " ^ String.concatWith " " args ^ "\n")
                     | NONE => ()
            val lines = if quarantine = "" then [] else Expectations.read quarantine
            fun once () =
              Run.run {tests = List.map (fn {path, meta, leaf} => (path, meta, leaf)) selected, root = root,
                       out = getOpt (option ("--out", rest), "tests/out/r"), history = history,
                       cpus = number ("-j", rest, freeProcessors ()), memory = number ("--mem", rest, freeMemory ()),
                       keep = flag ("--keep", rest), reader = Report.reader (), capabilities = capabilities,
                       strict = fn {tags, ...} => strict tags,
                       quarantine = lines,
                       about = [("level", getOpt (level, "")), ("filter", filterText), ("seed", Int.toString seed),
                                ("shard", getOpt (option ("--shard", rest), ""))],
                       make = make}
            (* --repeat N runs the selection N times; --until-fail until a run
               fails, at most N times (100 when N is not given) *)
            val untilFail = flag ("--until-fail", rest)
            val times = number ("--repeat", rest, if untilFail then 100 else 1)
            val busy = if flag ("--under-load", rest) then load () else []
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
            fun top (key, xs) =
              List.take (List.foldl (fn (x, acc) =>
                                       let fun ins [] = [x] | ins (y :: ys) = if key x >= key y then x :: y :: ys else y :: ins ys
                                       in ins acc end) [] xs, Int.min (10, length xs))
          in
            say (Costs.stats {events = events, read = read, tsv = flag ("--tsv", rest)});
            if flag ("--tsv", rest) then ()
            else
              (say ("\nFlakiest in the history " ^ history ^ " (changes of verdict):\n");
               case top (fn e => real (#flips e), List.filter (fn e => #flips e > 0) es) of
                 [] => say "  none\n"
               | flaky => List.app (fn e => say ("  " ^ #path e ^ " " ^ Int.toString (#flips e) ^ "\n")) flaky)
          end
      | "slow" =>
          let
            val (events, read) = measured ()
            val over = case option ("--over", rest) of
                         NONE => NONE
                       | SOME v => (case Real.fromString v of
                                      SOME s => SOME s
                                    | NONE => raise Usage "--over wants a number of seconds")
          in say (Costs.slow {events = events, read = read, over = over, tsv = flag ("--tsv", rest)}) end
      | "components" =>
          OS.Process.exit (if checkComponents (theMap (), mapFile, selected) then OS.Process.success else OS.Process.failure)
      | "levels" =>
          let
            val () = if levelsFile = "" then raise Usage "these tests have no file of levels" else ()
            (* --write: the file made anew, its CPU from the runs the words
               name (the last that has ended when none), a later run's over
               an earlier's *)
            val record =
              if not (flag ("--write", rest)) then record
              else
                let
                  val out = getOpt (option ("--out", rest), "tests/out/r")
                  val runs = case words rest of [] => [NONE] | ws => List.map SOME ws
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
            val tagged = if flag ("--write", rest)
                         then Levels.tag {rules = rules, record = record, seed = seed, after = after} (Test.leaves tree)
                         else all
            val {text, ok} = Levels.report {rules = rules, record = record, seed = seed, after = after, tests = tagged}
          in say text; OS.Process.exit (if ok then OS.Process.success else OS.Process.failure) end
      | "shards" =>
          let
            val count = number ("--count", rest, 8)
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
