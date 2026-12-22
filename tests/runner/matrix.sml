(* Matrix ways in the existing inventory. Public CLI selection is carried in
   the environment; only producer jobs resolve tools and prepare libraries. *)
structure Matrix =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun integer key fallback = case Int.fromString (env (key, fallback)) of SOME n =>
                (need (n > 0, key ^ " must be positive"); n) | NONE => raise Failed (key ^ " must be an integer")
  fun timing () = env ("RUNE_MATRIX_TIMING", "0") = "1" orelse env ("RUNE_MATRIX_PERF", "0") = "1"
  fun selectedSpecs () = MatrixModel.expand (env ("RUNE_MATRIX_CONFIGS", "all"))
  fun selectedTests () =
    let val filter = env ("RUNE_MATRIX_FILTER", "")
        val names = if env ("RUNE_MATRIX_PROGRAM_LIST", "") <> "" then ["program"]
          else if env ("RUNE_MATRIX_PERF", "0") = "1" then List.map (OS.Path.base o OS.Path.file) (glob (fromRoot "tests/perf", ".expected"))
          else List.map basename (List.filter (fn path => not (List.exists (fn name => OS.Path.file path = name) ["harness.sml", "finish.sml"]))
                                    (glob (fromRoot "tests/basis", ".sml")))
    in List.filter (fn name => if env ("RUNE_MATRIX_ONE", "") <> "" then name = env ("RUNE_MATRIX_ONE", "") else String.isSubstring filter name) names end
  fun testsFor spec = MatrixModel.testsOf (spec, selectedTests ())
  (* the host of a configuration of a host, native:HOST and xc1:HOST, whose
     tests are of the host's suite (and so flaky: docs/testing.md, Flaky
     tests) *)
  fun hostOf spec = case String.fields (fn c => c = #":") spec of
        [kind, name] => if kind = "native" orelse kind = "xc1" then SOME name else NONE
      | _ => NONE
  fun output () =
    case OS.Process.getEnv "RUNE_MATRIX_OUT" of SOME path => fromRoot path | NONE =>
      case OS.Process.getEnv "RUNE_MATRIX_RUN" of SOME path => fromRoot path ^ "/matrix" | NONE => fromRoot "tests/out/matrix"
  fun modelFile spec = run ^ "/matrix-model/" ^ MatrixSuite.path spec ^ ".tsv"
  fun config spec =
    let val file = modelFile spec
        val () = need (exists file, "matrix resolution producer did not complete: " ^ spec)
        val rows = lines (read file)
    in case rows of [row] => MatrixModel.parseRow (timing ()) row | _ => raise Failed "invalid matrix resolution record" end
  fun directory config = output () ^ "/" ^ MatrixSuite.path (#id (config : MatrixModel.config))
  fun prepare spec () =
    let val file = modelFile spec
        val () = mkdirs (OS.Path.dir file)
        val () = MatrixLoad.remove file
        val config = MatrixModel.resolve {timing = timing (), directory = run ^ "/matrix-resolution"} spec
        val dir = directory config
        val () = MatrixPrepare.prepare config dir
        val () = MatrixSuite.outputBase config dir
    in MatrixPrepare.atomic (file, MatrixModel.row config); say ("PREPARED " ^ #id config ^ "\n") end
  (* A host's collect whose record has a failure that no deviation
     explains runs the test once more, at once, and keeps the second record,
     with what the first did not explain in TEST.again: a host that loses a
     result now and then (SML/NJ 110.99.9 a real in a collection,
     docs/bugreport/smlnj/GC/real-corrupted-on-64-bit) runs again, which the
     runner's retry of a flaky test does not do, as it runs again the
     compare that failed and not the collect (the testing-time roadmap's
     defect 47); the compare and the report then read the second record.
     The compare says FLAKY when the second run explains all. *)
  fun again c test = directory c ^ "/" ^ test ^ ".again"
  (* A host's record of a test is kept (HostOutputs, where RUNE_HOST_OUTPUTS
     names a directory; the testing-time roadmap's M5) when its first run's
     record is explained: every failure by a deviation, none by a line
     HOST-FLAKY, and none a run out of its time. A collect with a kept
     record of its key takes it instead of running the host, and its
     compare judges it as any; a kept record that today's deviations do
     not explain is not taken: the host runs, as the first run, and its
     record replaces the kept one where it is explained. A collect run
     again (above) is never kept; a run under RUNE_MATRIX_REFRESH
     (bin/rune-matrix --refresh) takes no kept record: it runs the host,
     and keeps as any *)
  fun unkeepable c test =
    let val file = directory c ^ "/" ^ test ^ ".result"
        val results = lines (read file)
        val deviations = Expectations.read (fromRoot "tests/basis/deviations.txt")
        fun flaky line = case MatrixSuite.explain deviations (#id c, MatrixSuite.label line) of
              SOME (r, _) => #category r = "HOST-FLAKY" | NONE => false
    in if not (null (MatrixSuite.compare deviations (#id c) test file)) then SOME "a failure that no deviation explains"
       else case List.find (String.isSubstring " -- timed out after ") results of
              SOME line => SOME ("it ran out of its time: " ^ line)
            | NONE => Option.map (fn line => "a line HOST-FLAKY explains " ^ line)
                        (List.find flaky (MatrixSuite.failures (#id c) test results)) end
  fun collect spec test () =
    let val c = config spec
        val dir = directory c
        val perf = env ("RUNE_MATRIX_PERF", "0") = "1"
        val host = isSome (hostOf spec)
        val keyed = host andalso not perf andalso HostOutputs.enabled ()
        val name = "matrix/" ^ MatrixSuite.path spec ^ "/collect/" ^ test
        fun once find = if perf then (MatrixPerf.collect c dir test; MatrixSuite.Ran NONE)
                        else MatrixSuite.collectWith {find = find, keyed = keyed} c dir test
        fun unexplainedNow () = if perf orelse not host then [] else
              MatrixSuite.compare (Expectations.read (fromRoot "tests/basis/deviations.txt")) (#id c) test (dir ^ "/" ^ test ^ ".result")
        val () = MatrixLoad.remove (again c test)
        val first = once (env ("RUNE_MATRIX_REFRESH", "0") = "0")
        val first = case first of
              MatrixSuite.Reused k =>
                if null (unexplainedNow ()) then (HostOutputs.note ("reused", name); say ("REUSED the record kept under " ^ k ^ "\n"); first)
                else (HostOutputs.note ("refused", name);
                      say ("REFUSED the record kept under " ^ k ^ ", which today's deviations do not explain: running the host\n");
                      once false)
            | MatrixSuite.Ran _ => first
        val unexplained = unexplainedNow ()
        val () = case first of
              MatrixSuite.Ran (SOME k) =>
                (HostOutputs.note ("ran", name);
                 case if null unexplained then unkeepable c test else SOME "its first run did not explain all: collected again" of
                   NONE => (HostOutputs.keep (k, [("outcome", dir ^ "/" ^ test ^ ".outcome"), ("time", dir ^ "/" ^ test ^ ".time")]);
                            HostOutputs.note ("kept", name))
                 | SOME why => HostOutputs.noteWhy ("unkept", name, why ^ "\n"))
            | _ => ()
        val () = if null unexplained then () else
              (MatrixPrepare.atomic (again c test, String.concat (List.map (fn line => line ^ "\n") unexplained));
               say ("COLLECTING AGAIN " ^ #id c ^ " " ^ test ^ ", whose first run did not explain:\n"
                    ^ String.concat (List.map (fn line => "  " ^ line ^ "\n") unexplained));
               ignore (once false))
    in say ("COLLECTED " ^ #id c ^ " " ^ test ^ "\n") end
  fun compare spec test () =
    let val c = config spec
        val file = directory c ^ "/" ^ test ^ ".result"
        val deviations = Expectations.read (fromRoot "tests/basis/deviations.txt")
        val unexplained = MatrixSuite.compare deviations (#id c) test file
        val () = List.app (fn line => say (line ^ "\n")) unexplained
        val results = lines (read file)
        val () = if null unexplained andalso not (null results) andalso
                       List.all (fn line => String.isPrefix "ABSENT " line orelse String.isPrefix "NA " line) results
                 then say ("UNAVAILABLE " ^ String.concatWith ", " results ^ "\n")
                 else if null unexplained andalso exists (again c test) then
                   say ("FLAKY collected again, which explained what the first run did not: "
                        ^ String.concatWith "; " (lines (read (again c test))) ^ "\n")
                 else ()
    in () end
  fun stale spec () =
    let val c = config spec
        val configs = if spec = "rune" orelse not (List.exists (fn s => s = "rune") (selectedSpecs ())) then [c] else [config "rune", c]
        val stale = MatrixSuite.stale (Expectations.read (fromRoot "tests/basis/deviations.txt")) configs
                           (testsFor spec) directory (env ("RUNE_MATRIX_FILTER", "") <> "")
    in List.app (fn line => if String.isPrefix (#id c ^ " ") line then say ("FAIL matrix stale deviation: " ^ line ^ "\n") else ()) stale end
  fun program spec () =
    let val c = config spec
        val sources = List.map fromRoot (MatrixProgram.readList (fromRoot (env ("RUNE_MATRIX_PROGRAM_LIST", ""))))
        val input = fromRoot (env ("RUNE_MATRIX_PROGRAM_INPUT", "/dev/null"))
        val dataRoot = fromRoot (env ("RUNE_MATRIX_PROGRAM_DATA", ""))
        val list = env ("RUNE_MATRIX_PROGRAM_DATA_LIST", "")
        val data = if list = "" then [] else List.map (fn name =>
                 (need (MatrixLoad.dataPath name, "invalid program data path " ^ name); (dataRoot ^ "/" ^ name, name)))
                   (MatrixProgram.readList (fromRoot list))
    in MatrixProgram.run {config = c, directory = directory c, sources = sources, input = input, data = data,
            timeout = integer "RUNE_MATRIX_TIMEOUT" "120", memoryKiB = integer "RUNE_MATRIX_MEMORY" "4194304"} end
  fun supplements configs tests =
    let fun dropped (c : MatrixModel.config) = if MatrixLoad.kind c <> "xc1" then "" else
          String.concat (List.map (fn line => case String.fields (fn ch => ch = #"\t") line of
              [file,why] => "| " ^ #id c ^ " | " ^ file ^ " | " ^ why ^ " |\n"
             | _ => raise Failed "malformed dropped library record") (lines (read (directory c ^ "/basis.dropped"))))
        fun duration c test = case String.tokens Char.isSpace (read (directory c ^ "/" ^ test ^ ".time")) of
              [total,first,wait] => (case (Real.fromString total,Real.fromString first,Real.fromString wait) of
                 (SOME total,SOME first,SOME wait) => (total,Real.max (0.0,total-first-wait))
               | _ => raise Failed "invalid matrix timing record")
            | _ => raise Failed ("missing matrix timing record: " ^ #id c ^ " " ^ test)
        val timingRows = ref [] : string list ref
        fun timing (c : MatrixModel.config) =
          let val samples = List.map (fn test => (test,duration c test)) (MatrixModel.testsOf (#spec c,tests))
              val total = List.foldl (fn ((_,(total,_)),acc) => total+acc) 0.0 samples
              val fallback = List.foldl (fn ((_,(_,fallback)),acc) => fallback+acc) 0.0 samples
              val () = timingRows := List.map (fn (test,(total,_)) => #id c ^ "\t" ^ test ^ "\t" ^ Real.fmt (StringCvt.FIX (SOME 3)) total) samples @ !timingRows
              val probe = case String.tokens Char.isSpace (read (directory c ^ "/basis.time")) of
                   [state,loads,seconds] =>
                     (if MatrixLoad.kind c="xc1" orelse MatrixLoad.kind c="xc2" then
                        timingRows := (#id c ^ "\t@probe\t" ^ seconds) :: !timingRows else ();
                      state ^ " " ^ loads ^ " loads, " ^ seconds ^ " s") | _ => ""
          in "| " ^ #id c ^ " | " ^ Real.fmt (StringCvt.FIX (SOME 1)) total ^ " | "
                  ^ Real.fmt (StringCvt.FIX (SOME 1)) fallback ^ " | " ^ probe ^ " |\n" end
        val timing = String.concat (List.map timing configs)
        val old = lines (read (output () ^ "/timings.tsv"))
        fun identity line = case String.fields (fn c => c = #"\t") line of config :: test :: _ => config ^ "\t" ^ test | _ => ""
        val fresh = !timingRows
        val kept = List.filter (fn old => not (List.exists (fn row => identity old = identity row) fresh)) old
        val () = MatrixPrepare.atomic (output () ^ "/timings.tsv",String.concat (List.map (fn row => row ^ "\n") (sort (fresh @ kept))))
    in "\n## Files of lib/basis that a host does not load (xc1)\n\n| Configuration | File | First error |\n|---|---|---|\n"
           ^ String.concat (List.map dropped configs)
           ^ "\n## Timing\n\n| Configuration | Work s | Fallback s | Preparation |\n|---|---:|---:|---|\n" ^ timing
           ^ "\nThe runner receipt records wall time, CPU use, job-slot utilization and slowest cases. Producer dependencies replace probe waiting.\n" end
  (* what the collects of the hosts' configurations did with the outputs
     kept (HostOutputs), as this run noted it: none where none are kept *)
  fun keptOutputs specs =
    if not (HostOutputs.enabled ()) then "" else
    let fun count spec what =
          let val prefix = "matrix__" ^ MatrixSuite.path spec ^ "__collect__"
          in Int.toString (length (List.filter (String.isPrefix prefix) (entries (run ^ "/host-outputs/" ^ what)))) end
        fun row spec = "| " ^ spec ^ " | " ^ String.concatWith " | " (List.map (count spec) ["reused", "ran", "kept", "unkept", "refused"]) ^ " |\n"
    in "\n## Host outputs kept\n\nThe records each collect took from the outputs kept (`RUNE_HOST_OUTPUTS`, docs/testing.md, Hosts) "
       ^ "and judged again, those it ran the host for, kept or not (RUN/host-outputs/unkept/ says why), and the kept records it refused, "
       ^ "which today's deviations did not explain.\n\n"
       ^ "| Configuration | Reused | Ran | Kept | Not kept | Refused |\n|---|---:|---:|---:|---:|---:|\n"
       ^ String.concat (List.map row (List.filter (isSome o hostOf) specs)) end
  (* the configurations a report explains: every one selected, or one
     host's; and rune's, which says what a host did not run *)
  fun reported only =
    let val specs = selectedSpecs ()
    in case only of NONE => (specs, [])
        | SOME host => (List.filter (fn spec => hostOf spec = SOME host) specs,
                        List.filter (fn spec => spec = "rune") specs) end
  fun report only =
    let val (specs, reference) = reported only
        val configs = List.map config specs
        val reference = List.map config reference
        val tests = selectedTests ()
        val deviations = Expectations.read (fromRoot "tests/basis/deviations.txt")
        val rows = ref [] : string list ref
        val explained = ref [] : string list ref
        val unexplained = ref [] : string list ref
        fun one (c : MatrixModel.config) test =
          if not (List.exists (fn t => t = test) (testsFor (#spec c))) then () else
          let val id = #id c
              val file = directory c ^ "/" ^ test ^ ".result"
              val () = need (exists file, "missing matrix result " ^ file)
              val results = lines (read file)
              val failures = MatrixSuite.failures id test results
              val checks = MatrixSuite.checks (String.concatWith "\n" results)
              val pass = length (List.filter (String.isPrefix "PASS ") checks)
              val skip = length (List.filter (String.isPrefix "SKIP ") checks)
              val bad = MatrixSuite.compare deviations id test file
              val good = List.filter (fn line => not (List.exists (fn b => b = line) bad)) failures
              fun explanation line = case MatrixSuite.explain deviations (id, MatrixSuite.label line) of SOME (r, _) =>
                      "| " ^ id ^ " | " ^ MatrixSuite.label line ^ " | " ^ #category r ^ " | " ^ #reason r ^ " |\n"
                   | _ => raise Failed "lost matrix failure explanation"
              val () = explained := List.map explanation good @ !explained
              val () = unexplained := List.map (fn line => id ^ " " ^ line) bad @ !unexplained
              val notRun = List.filter (fn line => String.isPrefix "ABSENT " line orelse String.isPrefix "NA " line) results
              val fields = [id, test, Int.toString (length checks), Int.toString pass, Int.toString (length good),
                            Int.toString (length bad), Int.toString skip, String.concatWith ", " notRun]
          in rows := ("| " ^ String.concatWith " | " fields ^ " |\n") :: !rows end
        val () = List.app (fn c => List.app (one c) tests) configs
        val stale = List.filter (fn line => List.exists (fn c : MatrixModel.config => String.isPrefix (#id c ^ " ") line) configs)
                      (MatrixSuite.stale deviations (reference @ configs) tests directory (env ("RUNE_MATRIX_FILTER", "") <> ""))
        val file = output () ^ "/report" ^ (case only of SOME host => "-" ^ host | NONE => "")
                   ^ (if env ("RUNE_MATRIX_FILTER", "") = "" then "" else "-" ^ env ("RUNE_MATRIX_FILTER", "")) ^ ".md"
        val () = need (MatrixLoad.dataPath (OS.Path.file file), "invalid matrix report name")
        val text = "# Basis Library suite" ^ (case only of SOME host => " on " ^ host | NONE => "") ^ "\n\n| Configuration | Test | Checks | Pass | Explained | Unexplained | Skipped | Not run |\n"
                   ^ "|---|---|---|---|---|---|---|---|\n" ^ String.concat (List.rev (!rows))
                   ^ "\n## Explained deviations\n\n| Configuration | Check | Category | Reason |\n|---|---|---|---|\n"
                   ^ String.concat (sort (!explained)) ^ "\n## Unexplained failures\n\n"
                   ^ String.concat (List.map (fn line => "    " ^ line ^ "\n") (List.rev (!unexplained)))
                   ^ "\n## Stale deviations\n\n" ^ String.concat (List.map (fn line => "    " ^ line ^ "\n") stale)
                   ^ supplements configs tests ^ keptOutputs specs
        val () = MatrixPrepare.atomic (file, text)
        val () = List.app (fn line => say ("FAIL matrix stale deviation: " ^ line ^ "\n")) stale
        val () = List.app (fn line => say ("FAIL matrix unexplained: " ^ line ^ "\n")) (List.rev (!unexplained))
    in say ("report: " ^ file ^ "\n") end
  fun finalReport only () = if env ("RUNE_MATRIX_PERF", "0") = "1" then
          MatrixPerf.report (List.map config (#1 (reported only))) (selectedTests ()) directory else report only
  fun error (MatrixLoad.Failed text)=text | error (MatrixPrepare.Failed text)=text
    | error (MatrixSuite.Failed text)=text | error (MatrixProgram.Failed text)=text
    | error (MatrixPerf.Failed text)=text | error (MatrixModel.Invalid text)=text
    | error (Failed text)=text | error e=General.exnMessage e
  fun protect f () = f () handle e => (say ("FAIL matrix controller: " ^ error e ^ "\n"); Posix.Process.exit 0w1)
  fun command ["matrix-cache-fixture", mode] = SOME (protect (MatrixCacheFaults.fixture mode))
    | command ["matrix-cache-faults"] = SOME (protect MatrixCacheFaults.one)
    | command ["matrix-prepare", spec] = SOME (protect (prepare spec))
    | command ["matrix-collect", spec, test] = SOME (protect (collect spec test))
    | command ["matrix-compare", spec, test] = SOME (protect (compare spec test))
    | command ["matrix-program", spec] = SOME (protect (program spec))
    | command ["matrix-stale", spec] = SOME (protect (stale spec))
    | command ["matrix-report"] = SOME (protect (finalReport NONE))
    | command ["matrix-report", host] = SOME (protect (finalReport (SOME host)))
    | command ["matrix-recovery-fixture"] = SOME (protect MatrixExecutionFaults.fixture)
    | command ["matrix-execution-faults"] = SOME (protect MatrixExecutionFaults.one)
    | command _ = NONE
  fun job (name, args, after, memory, pools, seconds, judge) =
    Test.needs ["bin/rune-matrix", "bin/rune", "bin/runevm", "bin/rune-stack", "bin/runevm-stack"] (Test.it name {program = "/bin/sh",
    args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-matrix " ^ String.concatWith " " (List.map quote args)],
    env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = 1,
    memory = memory, pools = pools, exclusive = env ("RUNE_MATRIX_PERF", "0") = "1", after = after, judge = judge} : Run.command Test.tree)
  (* a compare's verdict: a failure; SKIP, when the host has none of what
     the test asks for; FLAKY, when its collect ran it again (collect) *)
  fun unavailable (result, files) = case failLines (result, files) of SOME why => SOME why | NONE =>
       if String.isPrefix "UNAVAILABLE " (read (#stdout files)) then SOME ("SKIP", firstNonEmpty (#stdout files))
       else if String.isPrefix "FLAKY " (read (#stdout files)) then SOME ("FLAKY", firstNonEmpty (#stdout files)) else NONE
  fun tree () =
    let val specs = selectedSpecs ()
        val () = need (List.all MatrixModel.validSpec specs, "invalid matrix configuration")
        val () = need (length specs = length (MatrixProbe.unique specs), "duplicate matrix selection")
        val tests = selectedTests ()
        val programMode = env ("RUNE_MATRIX_PROGRAM_LIST", "") <> ""
        val perf = env ("RUNE_MATRIX_PERF", "0") = "1"
        val custom = isSome (OS.Process.getEnv "RUNE_MATRIX_CONFIGS")
        val () = need (not (null tests), "matrix selection has no matching programs")
        val memory = Int.max (500, integer "RUNE_MATRIX_MEMORY" "4194304" div 1024)
        fun required spec = case hostOf spec of NONE => [] | SOME name => ["host:" ^ name]
        (* A configuration's jobs take no pool, MLKit's no more than the
           others': each compiles in a directory of its own (TEST.dir, with
           MLKit's caches), the sources it lists copied there but for xc1's
           library, which the prepare compiled and the collects only read,
           as they read MLKit's own (the cache of its default mode, which
           its release ships) *)
        fun group spec =
          let val name = MatrixSuite.path spec
              val tests = testsFor spec
              val after = ["matrix/" ^ name ^ "/prepare"]
              val nodes = if programMode then [job ("program", ["matrix-program", spec], after, memory, [], 7200, failLines)] else
                List.concat (List.map (fn test =>
                  job ("collect/" ^ test, ["matrix-collect", spec, test], after, memory, [], 7200, failLines)
                    :: (if perf then [] else [job ("compare/" ^ test, ["matrix-compare", spec, test], ["matrix/" ^ name ^ "/collect/" ^ test], 200, [], 60, unavailable)])) tests)
              val nodes = nodes @ (if programMode orelse perf then [] else
                [job ("stale", ["matrix-stale", spec], List.map (fn test => "matrix/" ^ name ^ "/collect/" ^ test) tests
                    @ (if spec = "rune" orelse not (List.exists (fn s => s = "rune") specs) then [] else
                        List.map (fn test => "matrix/rune/collect/" ^ test) tests), 200, [], 120, failLines)])
              val tags = if custom then ["matrix-selected"] else ["nightly", "matrix"]
                         @ (if spec = "rune" orelse String.isPrefix "xc1:" spec then ["library", "matrix-quick"] else [])
          in List.foldl (fn (tag, tree) => Test.tag tag tree)
             (HostSuites.suites (required spec) (Test.requires (required spec) (Test.describe name
                (job ("prepare", ["matrix-prepare", spec], [], memory, [], 14400, failLines) :: nodes)))) tags end
        fun collects specs = List.concat (List.map (fn spec => List.map (fn test => "matrix/" ^ MatrixSuite.path spec ^ "/collect/" ^ test) tests) specs)
        (* the report: of a selection (bin/rune-matrix) one, of every
           configuration; of the inventory one a host, matrix/report/HOST,
           of the host's suite, which waits for its collects and rune's
           (what a host did not run) and for no other host's, so that each
           host's job of the nightly has its own. The reports take turns:
           each rewrites timings.tsv *)
        fun hostReport host =
          let val (mine, reference) = reported (SOME host)
          in HostSuites.suite host (job (host, ["matrix-report", host], collects (reference @ mine), 500, ["matrix-report"], 120, failLines)) end
        val hosts = List.foldr (fn (h, rest) => h :: List.filter (fn x => x <> h) rest) [] (List.mapPartial hostOf specs)
        val final = if programMode then []
          else if custom then [Test.tag "matrix-selected" (job ("report", ["matrix-report"], collects specs, 500, [], 120, failLines))]
          else if null hosts then []
          else [Test.tag "nightly" (Test.tag "matrix" (Test.describe "report" (List.map hostReport hosts)))]
    in Test.tag "component:basis" (Test.describe "matrix" (List.map group specs @ final)) end
  (* the cache's faults compile with Rune's compiler
     (tests/runner/matrixcachefaults.sml): no host is needed to test the
     matrix's cache. Of quick only the execution faults (docs/testing.md,
     Tiers) *)
  val faults = Test.tag "check" (Test.tag "component:basis"
       (Test.describe "runner" [Test.tag "quick" (job ("matrix-execution-faults", ["matrix-execution-faults"], [], 1500, [], 180, failLines)),
        job ("matrix-cache-faults", ["matrix-cache-faults"], [], 1500, [], 180, failLines)]))
end
