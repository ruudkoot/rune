(* The command line: list, run, explain, stats, slow, doctor. *)
structure Cli :> CLI =
struct
  fun say s = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)
  exception Usage of string

  (* the value of an option, and the words that are not options *)
  fun option (name, args) =
    let fun go (a :: v :: rest) = if a = name then SOME v else go (v :: rest) | go _ = NONE in go args end
  fun flag (name, args) = List.exists (fn a => a = name) args
  val valued = ["--tier", "--profile", "-j", "--mem", "--root", "--out", "--history", "--since", "--changed", "--repeat",
                "--over"]
  fun words args =
    let
      fun go (a :: v :: rest) = if List.exists (fn x => x = a) valued then go rest
                                else if String.isPrefix "-" a then go (v :: rest) else a :: go (v :: rest)
        | go [a] = if String.isPrefix "-" a then [] else [a]
        | go [] = []
    in go args end

  fun number (name, args, default) =
    case option (name, args) of
      NONE => default
    | SOME v => (case Int.fromString v of SOME n => n | NONE => raise Usage (name ^ " wants a number"))

  (* a time in seconds, as a whole number where it is one *)
  fun seconds t =
    let val r = Time.toReal t
    in (if Real.== (r, Real.realFloor r) then Real.fmt (StringCvt.FIX (SOME 0)) r else Time.toString t) ^ " s" end

  (* the processors of the machine less its load from outside, but at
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

  (* the paths that changed since a revision, in the work tree and not yet
     known to git, by git *)
  fun changedSince rev =
    let
      val tmp = OS.FileSys.tmpName ()
      val ok = OS.Process.isSuccess (OS.Process.system ("{ git diff --name-only '" ^ rev ^ "' -- && git ls-files --others --exclude-standard; } > "
                                                         ^ tmp ^ " 2> /dev/null"))
      val paths = if ok then fileLines tmp else raise Usage ("git cannot say what changed since " ^ rev)
    in (OS.FileSys.remove tmp handle OS.SysErr _ => ()); paths end

  (* the tests that cover a changed path, by their tags covers:GLOB; every
     test when a path is covered by none *)
  fun affected (all : {path : string, meta : Test.meta, leaf : 'a} list, changed) =
    let
      fun covers ({meta, ...} : {path : string, meta : Test.meta, leaf : 'a}) =
        List.mapPartial (fn t => if String.isPrefix "covers:" t then SOME (String.extract (t, size "covers:", NONE)) else NONE)
                        (#tags meta)
      (* every glob once, and the globs that match a changed path *)
      val globs = List.foldl (fn (g, acc) => if List.exists (fn x => x = g) acc then acc else g :: acc) []
                             (List.concat (List.map covers all))
      val parsed = List.map (fn g => (g, TestFilter.parse g)) globs
      fun matching p = List.mapPartial (fn (g, f) => if TestFilter.matches f {path = p, tags = []} then SOME g else NONE) parsed
      val per = List.map (fn p => (p, matching p)) changed
    in
      case List.find (fn (_, gs) => null gs) per of
        SOME (p, _) => (say ("affected: " ^ p ^ " is covered by no test, so every test is\n"); all)
      | NONE =>
          let val hit = List.concat (List.map #2 per)
          in
            say ("affected: " ^ Int.toString (length changed) ^ " paths changed\n");
            List.filter (fn x => List.exists (fn g => List.exists (fn h => h = g) hit) (covers x)) all
          end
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

  fun mainWith {tests, capabilities, quarantine, forced, listed} =
    let
      val args = CommandLine.arguments ()
      val (command, rest) = case args of c :: r => (c, r) | [] => ("run", [])
      (* each word a filter, and the tests of any of them *)
      val filterText = String.concatWith " | " (List.map (fn w => "(" ^ w ^ ")") (words rest))
      val filter =
        TestFilter.parse (case (case option ("--tier", rest) of NONE => option ("--profile", rest) | t => t) of
                            NONE => filterText
                          | SOME t => if filterText = "" then "tag:" ^ t else "(" ^ filterText ^ ") & tag:" ^ t)
        handle TestFilter.Parse m => raise Usage ("the filter: " ^ m)
      val root = getOpt (option ("--root", rest), ".")
      val () = Run.accept := flag ("--accept", rest)
      val history = getOpt (option ("--history", rest), "build/test-history.tsv")
      (* the inventory's tests, and those the command line selects *)
      fun selection (tree : Run.command Test.tree) =
        let
          val all = Test.leaves tree
          val selected = List.filter (fn {path, meta, ...} => TestFilter.matches filter {path = path, tags = #tags meta}) all
          val selected =
            case (option ("--changed", rest), option ("--since", rest), flag ("--affected", rest)) of
              (SOME file, _, _) => affected (selected, fileLines file)
            | (NONE, SOME rev, _) => affected (selected, changedSince rev)
            | (NONE, NONE, true) => affected (selected, changedSince "HEAD")
            | (NONE, NONE, false) => selected
          val selected =
            if flag ("--failed", rest) then
              let val h = History.read history
              in List.filter (fn {path, ...} => History.failedLast (h, path)) selected end
            else selected
          (* the tier quick, informed by the history: and every test that failed
             last time or whose verdict has changed between runs *)
          val selected =
            if option ("--tier", rest) = SOME "quick" orelse flag ("--informed", rest) then
              let
                val h = History.read history
                val shaky = List.map #path (List.filter (fn {flips, passed, ...} : History.entry => flips > 0 orelse not passed)
                                                        (History.entries h))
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
      (* the make of the targets the tests need: the make that started the
         runner, or make *)
      val make = {command = case OS.Process.getEnv "MAKE" of SOME m => if m = "" then "make" else m | NONE => "make",
                  forced = forced, build = not (flag ("--no-build", rest))}
      val (all, selected) = selection (tests ())
      (* a run that builds makes first what the inventory lists tests from
         and its tests need, and reads the inventory again *)
      val (all, selected) =
        if command <> "run" orelse not (#build make) orelse flag ("--dry-run", rest) then (all, selected)
        else
          case List.filter (fn t => List.exists (fn l => l = t) listed)
                           (distinct (List.concat (List.map (fn {meta, ...} => #needs meta) selected))) of
            [] => (all, selected)
          | first => if Run.makeFirst {make = make, root = root, cpus = number ("-j", rest, freeProcessors ()), targets = first}
                     then selection (tests ())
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
                                    StringMap.insert (m, path, {tags = List.filter (fn t => not (String.isPrefix "covers:" t))
                                                                                   (#tags meta),
                                                                after = #after c}))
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
          val strict = option ("--tier", rest) = SOME "check" orelse flag ("--strict", rest)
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
                            | _ => (if strict then "error " else "skip ") ^ path ^ "  (requires "
                                   ^ String.concatWith "; " (List.map (fn (c, hint) => c ^ ": " ^ hint) l) ^ ")")
                           ^ "\n"))
                   lacking
        end
    in
      case command of
        "list" =>
          (List.app (fn {path, meta, ...} =>
                       say (path ^ (case List.filter (fn t => not (String.isPrefix "covers:" t)) (#tags meta) of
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
                       (* the tier check must be complete: what it lacks is an error *)
                       strict = option ("--tier", rest) = SOME "check" orelse flag ("--strict", rest),
                       quarantine = lines, make = make}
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
            val es = History.entries (History.read history)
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
      | "doctor" =>
          let
            val needed = List.foldl (fn ({meta, ...}, acc) =>
                                       List.foldl (fn (r, acc) => if List.exists (fn x => x = r) acc then acc else acc @ [r]) acc
                                                  (#requires meta))
                                    [] selected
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
      | _ => raise Usage ("no command " ^ command ^ " (list, run, explain, stats, slow, doctor)")
    end
    handle Usage m => (TextIO.output (TextIO.stdErr, "rune-test: " ^ m ^ "\n"); TextIO.flushOut TextIO.stdErr;
                       Posix.Process.exit 0w2)

  fun main tree = mainWith {tests = fn () => tree, capabilities = [], quarantine = "", forced = [], listed = []}
end
