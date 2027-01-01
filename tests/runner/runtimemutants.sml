(* Mutants of the concurrent runtime: which test sees which rule of its C,
   or of the native code that runs on it, left out (docs/testing.md, Mutants
   of the runtime). The table is tests/concurrency/mutants.tsv, a row a
   rule. It ties the rule to the configurations of the protocol models that
   fail without it and, once the rule is in the runtime, to one exact edit of
   the C, or of the native back end, that leaves it out and to the run that
   must see that.

   `check` holds the table to the tree, without a compiler: the text of each
   edit is in its file exactly once, the configurations and the litmus tests
   that a row names are there and fail, and every seed of a model has a row.
   `compile` has the C compiler read each edited runtime. `one` builds the
   VM of one mutant and runs it: a mutant is killed where one of the row's
   runs goes wrong, which none may on the VM without the edit. The program
   may be the C test of operations that wait (IoTests), which is then built
   of the edited runtime, under a sanitizer or, for a rule of Windows'
   sources (the tier `windows`), for Windows, and has no VM; or that of the
   stop (Workers.stop), which has none either. An edit of the
   back end (lib/native) is one of the compiler, which is built with it and
   compiles the program that the VM, as it is, then runs.

   A rule of the libraries of lib/concurrent (the tier `library`) is of
   Standard ML as well: a suite of theirs is compiled over the edited library,
   and runs on the VM as it is. So is one of the REPL's session (the tier
   `repl`), which is built with the edit and typed a transcript. *)
structure RuntimeMutants =
struct
  open Sh
  exception Failed = Models.Failed
  val need = Models.need

  type mutant = {id : string, rule : string, state : string, model : string, file : string, text : string, replacement : string,
                 tier : string, runs : string, run : string, note : string}
  val file = "tests/concurrency/mutants.tsv"
  (* the tiers of tests for workers, in their order (docs/testing.md), and
     the suite as it is run on one worker *)
  val tiers = ["workers", "heap", "jit", "native", "tsan", "asan", "queues", "directed", "knob", "suite", "io", "windows", "library", "repl"]

  (* a text of the table, where a line break is \n, a tab \t and a backslash \\ *)
  fun unescape s =
    let
      fun go (#"\\" :: #"n" :: cs) = #"\n" :: go cs
        | go (#"\\" :: #"t" :: cs) = #"\t" :: go cs
        | go (#"\\" :: #"\\" :: cs) = #"\\" :: go cs
        | go (#"\\" :: _) = raise Failed (file ^ ": a backslash before something else: " ^ s)
        | go (c :: cs) = c :: go cs
        | go [] = []
    in implode (go (explode s)) end

  fun mutant [id, rule, state, model, file, text, replacement, tier, runs, run, note] : mutant =
        {id = id, rule = rule, state = state, model = model, file = file, text = unescape text, replacement = unescape replacement,
         tier = tier, runs = runs, run = run, note = note}
    | mutant _ = raise Failed file
  fun mutants () =
    List.map mutant (Models.rows (file, ["mutant", "rule", "state", "model", "file", "text", "replacement", "tier", "runs", "run", "note"]))

  (* a rule that waits for its milestone has no edit yet *)
  fun waits (m : mutant) = String.isPrefix "M" (#state m)
  fun killed (m : mutant) = #state m = "killed"
  (* the level that a row's program is compiled at, where it says one *)
  fun leveled (m : mutant) =
    case String.tokens (fn c => c = #" ") (#run m) of
      first :: rest => if String.isPrefix "-O" first then ([first], rest) else ([], first :: rest)
    | [] => ([], [])
  fun program m =
    case #2 (leveled m) of
      p :: options =>
        let fun says w = List.exists (String.isPrefix w) options
        in
          (* a rule of several workers is broken in the interpreter, unless the row names the engine *)
          (OS.Path.base p, if says "--workers=" andalso not (says "--jit" orelse says "--native") then "--jit=off" :: options else options)
        end
    | [] => raise Failed (#id m ^ ": no run")
  (* a mutant with a run of its own; what a model alone sees has none *)
  fun runnable (m : mutant) = #run m <> "-"
  val ioTest = "tests/runtime/io_test"
  (* the scheduler's queues and its idle protocol: their C test, the part
     that a run names; or, of them and of the parks, GenMC, on the scenarios
     that it names (SchedulerTests) *)
  val schedulerTest = "tests/runtime/scheduler_test"
  val schedulerTiers = [("queues", ["order", "queues", "once"]), ("directed", ["park"]), ("knob", ["knob"])]
  fun ofScheduler (m : mutant) = #1 (program m) = schedulerTest
  fun genmcHarness (m : mutant) = if runnable m then SchedulerTests.harnessOf (#1 (program m)) else NONE
  val byGenmc = Option.isSome o genmcHarness
  (* the stop of several workers, and the minor collection that they do together (Workers.directed) *)
  val directedTests = ["tests/runtime/stop_test", "tests/runtime/collectors_test"]
  fun directed (m : mutant) = List.exists (fn t => #1 (program m) = t) directedTests
  fun inC (m : mutant) = ofScheduler m orelse directed m orelse #1 (program m) = ioTest
  fun inLibrary (m : mutant) = #tier m = "library"
  fun inRepl (m : mutant) = #tier m = "repl"
  (* one of the compiler: its native back end *)
  fun inCompiler (m : mutant) = String.isSuffix ".sml" (#file m) andalso not (inLibrary m) andalso not (inRepl m)
  (* what a mutant's sources are built into, under the name it has unedited;
     for the compiler's, the VM that runs what it makes *)
  fun built (m : mutant) =
    if inRepl m then "bin/rune-repl.img" else
    if byGenmc m then "bin/rune-test" else if ofScheduler m then "build/scheduler_test" else
    if directed m then "build/" ^ OS.Path.file (#1 (program m)) else
    case (#tier m, inC m) of
      ("tsan", true) => "build/io_test-tsan"
    | ("windows", _) => "build/io_test.exe"
    | ("tsan", false) => "bin/runevm-tsan"
    | ("asan", false) => "bin/runevm-asan"
    | ("knob", false) => "bin/runevm-knob"
    | (_, true) => "build/io_test-asan"
    | (_, false) => "bin/runevm"

  (* the text of a file with the one edit *)
  fun edited (m : mutant, source) =
    case Models.split (#text m, source) of
      [before', after'] => before' ^ #replacement m ^ after'
    | pieces => raise Failed (#id m ^ ": its text is " ^ Int.toString (length pieces - 1) ^ " times in " ^ #file m ^ ", not once")

  (* one row against the tree: `read` gives a file of the runtime *)
  fun row (configurations : Models.configuration list, verdicts) read (m : mutant) =
    let
      fun ok (c, why) = need (c, #id m ^ ": " ^ why)
      fun seen name =
        case String.tokens (fn c => c = #" ") name of
          ["litmus", test] =>
            ok (List.exists (fn [t, "allowed", _] => t = test | _ => false) verdicts, "no litmus test that allows its outcome: " ^ test)
        | [model, c] =>
            ok (List.exists (fn d => #model d = model andalso #name d = c andalso #what d <> "defaults" andalso #verdict d <> "holds")
                            configurations, "no configuration of a model that fails: " ^ name)
        | _ => ok (false, "not a model and a configuration: " ^ name)
      val models = if #model m = "-" then [] else Models.split (", ", #model m)
      val edit = [#file m, #text m, #replacement m]
      (* a rule that only a model holds, or that the runtime has no place for *)
      val unmade = #state m = "model" orelse #state m = "equivalent" andalso List.all (fn f => f = "-") (#run m :: edit)
    in
      List.app seen models;
      ok (#tier m = "-" orelse List.exists (fn t => t = #tier m) tiers, "no tier " ^ #tier m);
      ok (#tier m <> "-" orelse not (null models), "neither a tier nor a model that sees it");
      if waits m then
        (ok (Option.isSome (Int.fromString (String.extract (#state m, 1, NONE))), "no milestone: " ^ #state m);
         ok (List.all (fn f => f = "-") (#run m :: #runs m :: edit), "it waits for its milestone and has an edit"))
      else
        (ok (List.exists (fn s => s = #state m) ["killed", "model", "survives", "equivalent"], "no state " ^ #state m);
         ok (killed m orelse #note m <> "-", #state m ^ " without a reason");
         ok (#state m <> "model" orelse not (null models), "no model sees it");
         if unmade andalso #file m = "-" then ()
         else (ok (List.all (fn f => f <> "-") edit, "no edit"); ignore (edited (m, read (#file m))));
         if runnable m then
           (ok (getOpt (Int.fromString (#runs m), 0) > 0, "how many runs? " ^ #runs m);
            if inLibrary m <> String.isPrefix "lib/concurrent/" (#file m) then ok (false, "a library's rule is of the tier library: " ^ #file m)
            else if inLibrary m then ok (exists (fromRoot (#1 (program m) ^ ".sml")), "no suite: " ^ #1 (program m))
            else if inRepl m <> String.isPrefix "src/repl/" (#file m) then ok (false, "a rule of the REPL is of the tier repl: " ^ #file m)
            else if inRepl m then
              ok (exists (fromRoot (#1 (program m) ^ ".in")) andalso exists (fromRoot (#1 (program m) ^ ".expected")),
                  "no transcript with what the REPL says: " ^ #1 (program m))
            else if byGenmc m then ok (#tier m = "queues" andalso not (null (#2 (program m))), "GenMC is of the tier queues, on scenarios: " ^ #run m)
            else if ofScheduler m then
              ok (List.exists (fn (t, parts) => t = #tier m andalso List.exists (fn p => [p] = List.take (#2 (program m) @ [""], 1)) parts) schedulerTiers,
                  "not a part of its tier: " ^ #run m)
            else if #tier m = "io" orelse #tier m = "windows" orelse #1 (program m) = ioTest then
              ok (#1 (program m) = ioTest, "not the test of its tier: " ^ #run m)
            else if directed m then ok (#tier m = "directed", "not the tier of its test: " ^ #tier m)
            else ok (exists (fromRoot (#1 (program m) ^ ".sml")) andalso exists (fromRoot (#1 (program m) ^ ".expected")),
                     "no program with what it prints: " ^ #1 (program m)))
         else ok (unmade, "nothing runs it"))
    end

  fun check () =
    let
      val configurations = Models.configurations ()
      val tables = (configurations, Models.verdicts ())
      val all = mutants ()
      val () = Models.distinct (file, List.map #id all)
      fun source f = read (fromRoot f)
      val () = List.app (row tables source) all
      val named = List.concat (List.map (fn m => Models.split (", ", #model m)) all)
      fun seed (c : Models.configuration) =
        need (#what c <> "seed" orelse List.exists (fn n => n = #model c ^ " " ^ #name c) named,
              file ^ " has no row for the seed " ^ #model c ^ " " ^ #name c)
      val () = List.app seed configurations
      (* the control of this check: rows it must refuse *)
      val good : mutant = case List.filter killed all of m :: _ => m | [] => raise Failed (file ^ " has no mutant that is killed")
      val was = source (#file good)
      fun refused (what, read, {state, model, tier, run} : {state : string, model : string, tier : string, run : string}) =
        let
          val m = {id = #id good, rule = #rule good, state = state, model = model, file = #file good, text = #text good,
                   replacement = #replacement good, tier = tier, runs = #runs good, run = run, note = "-"} : mutant
        in
          case (row tables read m; NONE) handle Failed why => SOME why of
            SOME _ => ()
          | NONE => raise Failed ("the check of " ^ file ^ " accepts a mutant " ^ what)
        end
      val as' = {state = "killed", model = #model good, tier = #tier good, run = #run good}
      val () = row tables source good
      val () = refused ("whose text is gone", fn _ => edited (good, was), as')
      val () = refused ("whose text is there twice", fn _ => was ^ #text good, as')
      val () = refused ("of a configuration that holds", source, {state = "killed", model = "Stop dekker-3w", tier = #tier good, run = #run good})
      val () = refused ("of no configuration", source, {state = "killed", model = "Stop nothing", tier = #tier good, run = #run good})
      val () = refused ("of no tier", source, {state = "killed", model = #model good, tier = "nightly", run = #run good})
      val () = refused ("that nothing runs", source, {state = "killed", model = #model good, tier = #tier good, run = "-"})
      val () = refused ("that survives for no reason", source, {state = "survives", model = #model good, tier = #tier good, run = #run good})
      val () = refused ("that waits and has an edit", source, {state = "M5", model = #model good, tier = #tier good, run = #run good})
    in
      say (Int.toString (length all) ^ " mutants, " ^ Int.toString (length (List.filter waits all)) ^ " of them of a milestone to come\n")
    end

  (* ---- a mutant's VM *)
  fun find id = case List.find (fn m => #id m = id) (mutants ()) of SOME m => m | NONE => raise Failed (file ^ " has no mutant " ^ id)

  (* its sources: a copy of the runtime with the edit *)
  fun sources (dir, m : mutant) =
    let
      val () = (rmTree dir; mkdirs dir)
      val code = exec {cmd = ["cp", "-R", fromRoot "runtime", dir ^ "/runtime"], dir = NONE, stdin = "", stdout = dir ^ "/cp.log",
                       stderr = dir ^ "/cp.log", timeout = 60}
      val () = need (code = 0, #id m ^ ": the runtime is not copied: " ^ firstNonEmpty (dir ^ "/cp.log"))
    in write (dir ^ "/" ^ #file m, edited (m, read (fromRoot (#file m)))) end

  (* a target of the Makefile's part for a mutant, whose compiler and flags
     are the VM's own *)
  fun make (dir, m : mutant, args) =
    let
      val log = dir ^ "/make.log"
      val code = execEnv (unsetEnv ["MAKEFLAGS", "MFLAGS", "MAKELEVEL"])
                   {cmd = [env ("MAKE", "make"), "--no-print-directory", "MUTANT=" ^ dir] @ args, dir = SOME root, stdin = "",
                    stdout = log, stderr = log, timeout = 1800}
      val said = List.filter (String.isSubstring "error") (lines (read log))
    in need (code = 0, #id m ^ " does not compile: " ^ (case said of l :: _ => l | [] => "see " ^ log)) end

  (* the compiler with an edit of its native back end *)
  fun compilerOf (dir, m : mutant) =
    let
      val plan = dir ^ "/files"
      val status = exec {cmd = ["sh", "scripts/plan-files.sh", "rune.plan"], dir = SOME root, stdin = "", stdout = plan, stderr = dir ^ "/plan.err",
                         timeout = 60}
      val () = need (status = 0, "scripts/plan-files.sh: " ^ firstNonEmpty (dir ^ "/plan.err"))
      val edit = {file = #file m, old = #text m, new = #replacement m}
    in
      case CompilerMutants.buildFrom {id = #id m, edits = [edit], srcs = String.tokens Char.isSpace (read plan), dir = dir ^ "/compiler",
                                      out = "rune.rbc"} of
        (SOME rbc, _) => rbc
      | (NONE, why) => raise Failed (#id m ^ ": " ^ why)
    end
    handle CompilerMutants.Failed why => raise Failed why

  (* a suite of lib/concurrent (tests/lib/concurrent/PART/NAME.sml) compiled
     over the libraries in the directory lib: its part, and what its first line
     names. Its status *)
  fun suiteCompiled (lib, levels, src, rbc, log) =
    let
      val first = case lines (read src) of l :: _ => l | [] => ""
      val named = case String.tokens Char.isSpace first of "(*" :: "libraries:" :: rest => List.filter (fn w => w <> "*)") rest | _ => []
      (* a program beside the parts' folders names every library that it uses *)
      val part = case OS.Path.file (OS.Path.dir src) of "concurrent" => [] | p => ["concurrent/" ^ p]
    in
      exec {cmd = [fromRoot "bin/runevm", fromRoot "bin/rune.rbc", "--lib", lib] @ levels
                  @ List.concat (List.map (fn l => ["--library", l]) (part @ named)) @ [src, "-o", rbc],
            dir = SOME root, stdin = "", stdout = log, stderr = log, timeout = 600}
    end
  (* the libraries with the edit: lib/concurrent is a copy, the rest links *)
  fun editedLibrary (dir, m : mutant) =
    let
      val () = (rmTree dir; mkdirs (dir ^ "/lib"))
      val others = List.filter (fn l => l <> "concurrent") (entries (fromRoot "lib"))
      fun must cmd = need (exec {cmd = cmd, dir = NONE, stdin = "", stdout = dir ^ "/cp.log", stderr = dir ^ "/cp.log", timeout = 60} = 0,
                           #id m ^ ": the libraries are not copied: " ^ firstNonEmpty (dir ^ "/cp.log"))
      val () = must (["ln", "-s"] @ List.map (fn l => fromRoot ("lib/" ^ l)) others @ [dir ^ "/lib/"])
      val () = must ["cp", "-R", fromRoot "lib/concurrent", dir ^ "/lib/concurrent"]
    in write (dir ^ "/" ^ #file m, edited (m, read (fromRoot (#file m)))) end

  (* the image of the REPL with the edit, made in dir as the Makefile makes
     bin/rune-repl.img: its loader finds the library and the documentation
     two directories above its units *)
  fun replOf (dir, m : mutant) =
    let
      val () = (rmTree dir; List.app (fn d => mkdirs (dir ^ "/" ^ d)) ["bin", OS.Path.dir (#file m)])
      val () = write (dir ^ "/" ^ #file m, edited (m, read (fromRoot (#file m))))
      val log = dir ^ "/build.log" and plan = dir ^ "/files"
      fun must (cmd, out) =
        need (exec {cmd = cmd, dir = SOME root, stdin = "", stdout = out, stderr = log, timeout = 600} = 0,
              #id m ^ ": the REPL is not built: " ^ firstNonEmpty log)
      val () = List.app (fn d => must (["ln", "-s", fromRoot d, dir ^ "/" ^ d], log)) ["lib", "docs"]
      val () = must (["sh", "scripts/plan-files.sh", "rune-repl.plan"], plan)
      val srcs = List.map (fn f => if f = #file m then dir ^ "/" ^ f else f) (String.tokens Char.isSpace (read plan))
      val units = dir ^ "/bin/rune-repl.units"
      val image = dir ^ "/bin/rune-repl.img"
    in
      must (["bin/rune", "--allow-prim", "--units", "--basis", "all", "--emit-units", units, "-o", dir ^ "/bin/rune-repl.rbc"] @ srcs, log);
      must (["bin/runevm", "--heap-size", "67108864", "bin/rune-repl.load.rbc", units ^ "/units", "--make-image", image], log);
      image
    end

  fun compile () =
    let
      (* this system's compiler sees nothing of Windows' sources, and Rune's
         takes a minute to compile: such an edit is compiled where it is run,
         and so is a library's *)
      val all = List.filter (fn m => #file m <> "-" andalso #tier m <> "windows" andalso not (inCompiler m) andalso not (inLibrary m)
                                     andalso not (inRepl m)) (mutants ())
      fun one (m : mutant) =
        let
          val dir = run ^ "/concurrency/compiled/" ^ #id m
          val () = sources (dir, m)
          (* a header may be any file's *)
          val srcs = if String.isSuffix ".c" (#file m) then ["MUTANT_SRCS=" ^ #file m] else []
        in make (dir, m, srcs @ ["mutant-compiles"]); rmTree dir end
        handle Failed why => say ("FAIL " ^ why ^ "\n")
    in List.app one all; say (Int.toString (length all) ^ " mutants compile\n") end

  (* a mutant that GenMC is asked about, beside the runtime it was made from *)
  fun oneByGenmc (m : mutant) =
    let
      val id = #id m
      val dir = run ^ "/concurrency/mutants/" ^ id
      val asked = (valOf (genmcHarness m), #2 (program m))
      val () = sources (dir, m)
      val () = List.app mkdirs [dir ^ "/control", dir ^ "/mutant"]
      val () = case SchedulerTests.genmcFinds (fromRoot "runtime", dir ^ "/control", #1 asked, #2 asked) of
                 NONE => ()
               | SOME why => raise Failed (id ^ ": the runtime without the edit goes wrong: " ^ why)
    in
      case SchedulerTests.genmcFinds (dir ^ "/runtime", dir ^ "/mutant", #1 asked, #2 asked) of
        SOME why => say (id ^ " is killed by GenMC: scenario " ^ why ^ "\n")
      | NONE => raise Failed (id ^ " is not killed by GenMC: " ^ #rule m)
    end

  (* a mutant built and run beside the VM it was made from *)
  fun oneBuilt id =
    let
      val m = find id
      val () = need (runnable m, id ^ " has no run")
      val dir = run ^ "/concurrency/mutants/" ^ id
      val (base, options) = program m
      val inC = inC m
      val (levels, _) = leveled m
      fun ofRuntime () =
        let
          val vm = if inCompiler m then fromRoot (built m)
                   else (sources (dir, m); make (dir, m, [dir ^ "/" ^ OS.Path.file (built m)]); dir ^ "/" ^ OS.Path.file (built m))
          (* the program, which --native among a run's options has made with its image *)
          fun compile (compiler, side) =
            let
              val out = dir ^ "/" ^ side ^ ".rbc" and log = dir ^ "/" ^ side ^ ".log"
              val native = if List.exists (fn o' => o' = "--native") options then ["--native"] else []
              val status = exec {cmd = compiler @ levels @ ["--allow-prim"] @ native @ ["-o", out, fromRoot (base ^ ".sml")], dir = SOME root,
                                 stdin = "", stdout = log, stderr = log, timeout = 300}
            in need (status = 0, base ^ ".sml does not compile: " ^ firstNonEmpty log); out end
          val made = if inC then "" else (mkdirs dir; compile ([fromRoot "bin/rune"], "program"))
          val edited = if inCompiler m then compile (CompilerMutants.compiler (compilerOf (dir, m)), "edited") else made
          fun args program = if inC then [] else [program] @ words (fromRoot (base ^ ".args"))
        in {control = (fromRoot (built m), args made), mutant = (vm, args edited)} end
      fun ofLibrary () =
        let
          val () = editedLibrary (dir, m)
          fun side (name, lib) =
            let val rbc = dir ^ "/" ^ name ^ ".rbc" and log = dir ^ "/" ^ name ^ ".log"
            in
              need (suiteCompiled (lib, levels, fromRoot (base ^ ".sml"), rbc, log) = 0, id ^ ": the " ^ name ^ " does not compile: " ^ firstNonEmpty log);
              (fromRoot "bin/runevm", [rbc])
            end
        in {control = side ("control", fromRoot "lib"), mutant = side ("mutant", dir ^ "/lib")} end
      (* a transcript, typed to the REPL's image *)
      fun ofRepl () =
        let fun typed image = (fromRoot "bin/runevm", ["--heap-size", "67108864", "--restore", image, "--", "--no-init"])
        in {control = typed (fromRoot (built m)), mutant = typed (replOf (dir, m))} end
      val {control, mutant} = if inLibrary m then ofLibrary () else if inRepl m then ofRepl () else ofRuntime ()
      (* Two fibers of a library come to one thing at some slices and not at
         others, and any change to it moves these: so each run after the first
         has turns an instruction longer *)
      fun later k opt =
        case if (inLibrary m orelse inRepl m) andalso String.isPrefix "--slice=" opt then Int.fromString (String.extract (opt, 8, NONE)) else NONE of
          SOME n => if n = 0 then opt else "--slice=" ^ Int.toString (n + k - 1)
        | NONE => opt
      (* what is wrong with a run, if anything *)
      fun wrong (side, (vm, args)) k =
        let
          val here = dir ^ "/" ^ side ^ "-" ^ Int.toString k
          val () = mkdirs here
          (* what the REPL says goes to both its streams, in one order, and
             what it is typed names files of the tree *)
          (* (the VM with the knob is given another seed each time) *)
          val status = execEnv (setEnv ("TSAN_OPTIONS", "log_path='" ^ here ^ "/tsan'") o (if #tier m = "asan" then setEnv LangChecks.asanOptions else fn e => e) o (if inRepl m then setEnv ("RUNE_CACHE", "") else fn e => e)
                                o (if #tier m = "knob" then setEnv ("RUNE_KNOB", Int.toString k) else fn e => e))
                         {cmd = [vm] @ List.map (later k) options @ args, dir = SOME (if inRepl m then root else here),
                          stdin = if inRepl m then fromRoot (base ^ ".in") else "", stdout = here ^ "/out",
                          stderr = here ^ (if inRepl m then "/out" else "/err"), timeout = if inLibrary m orelse inRepl m then 60 else if #tier m = "knob" then 120 else 300}
          fun failed () = List.find (fn l => String.isPrefix "FAIL" l) (lines (read (here ^ "/out")))
        in
          case LangChecks.tsanReports (here ^ "/err") of
            (report, _) :: _ => SOME report
          | [] =>
              if status = 124 then SOME "it does not end"
              else if #tier m = "asan" andalso isSome (LangChecks.asanReport (here ^ "/err")) then LangChecks.asanReport (here ^ "/err")
              else if inLibrary m andalso isSome (failed ()) then failed ()
              else if status <> 0 then
                SOME ("exit " ^ Int.toString status ^ " " ^ firstNonEmpty (if inC andalso firstNonEmpty (here ^ "/err") = "" then here ^ "/out" else here ^ "/err"))
              else if inC orelse inLibrary m then NONE
              else if not (same (here ^ "/out", fromRoot (base ^ ".expected"))) then SOME "another output"
              else NONE
        end
      val runs = valOf (Int.fromString (#runs m))
      (* the runs made while there are to be more, and what was wrong with the
         last; of a run that was right nothing is kept *)
      fun first more side =
        let
          fun go k = if not (more k) then (k - 1, NONE)
                     else case wrong side k of
                       NONE => (rmTree (dir ^ "/" ^ #1 side ^ "-" ^ Int.toString k); go (k + 1))
                     | why => (k, why)
        in go 1 end
      (* A row has many runs where a fault shows by the processors' timing
         alone. How often it does so is the machine's: one that 39 runs of 40
         show on one machine none of 40 did on GitHub's, so such a mutant is
         tried on for as long as that takes, up to five minutes. *)
      val since = Time.now ()
      fun tried k = k <= runs orelse killed m andalso runs >= 10 andalso Time.< (Time.- (Time.now (), since), Time.fromSeconds 300)
      val (made, seen) = first tried ("mutant", mutant)
      (* What the mutant was seen in has to be right without the edit, the same
         runs of it, and five where that took fewer. *)
      val controls = Int.max (Int.min (runs, 5), if isSome seen then made else 0)
      val () = case #2 (first (fn k => k <= controls) ("control", control)) of
                 NONE => ()
               | SOME why => raise Failed (id ^ ": the " ^ (if inLibrary m then "library" else "VM") ^ " without the edit goes wrong: " ^ why)
    in
      case (seen, killed m) of
        (SOME why, true) => say (id ^ " is killed in run " ^ Int.toString made ^ ": " ^ why ^ "\n")
      | (NONE, false) => say (id ^ " " ^ #state m ^ "\n")
      | (NONE, true) => raise Failed (id ^ " is not killed in " ^ Int.toString made ^ " runs: " ^ #rule m)
      | (SOME why, false) => raise Failed (id ^ " is listed as " ^ #state m ^ " and is killed: " ^ why)
    end
  fun one id = let val m = find id in if byGenmc m then oneByGenmc m else oneBuilt id end
end
