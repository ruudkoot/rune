(* The tests of a concurrent runtime that no other suite has
   (docs/testing.md, Tests of the concurrent runtime).

   ThreadSanitizer: a race planted in a VM of its own must be reported, so
   that a clean run of the other VM says something, and the C tests of the
   runtime (tests/runtime) run clean under it; tests/lang runs under it in
   the ways register-tsan and register-tsan-opt (Lang), the foreign
   functions in ffi/runtime-tsan (FfiJobs).

   The protocol models and the litmus tests (Models), the table of seeded
   faults and the mutants it makes (RuntimeMutants), and the tiers of tests
   for workers, of which those with nothing to run yet are pending until the
   milestone of docs/plans/concurrent-runtime/concurrent-runtime.md that
   brings it. *)
structure Concurrency =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  (* ---- ThreadSanitizer *)
  (* an environment whose reports go to files tsan.PID in `dir` *)
  fun tsanEnv dir = setEnv ("TSAN_OPTIONS", "log_path='" ^ dir ^ "/tsan'")

  (* the VM with the race planted (tests/concurrency/planted_race.c) reports
     it, with one side in the runtime's own C and the other the planted
     reader's, and ends with the sanitizer's exit status; the VM without it
     runs the same program with no report. On each engine. *)
  fun plantedRace () =
    let
      val dir = run ^ "/concurrency/planted-race"
      val () = (rmTree dir; mkdirs dir)
      val rbc = dir ^ "/hello.rbc"
      val () = need (exec {cmd = [fromRoot "bin/rune", "-o", rbc, fromRoot "examples/hello.sml"], dir = SOME root, stdin = "",
                           stdout = dir ^ "/compile.log", stderr = dir ^ "/compile.log", timeout = 300} = 0,
                     "examples/hello.sml does not compile: " ^ firstNonEmpty (dir ^ "/compile.log"))
      fun on (vm, name, options) =
        let
          val here = dir ^ "/" ^ name
          val () = mkdirs here
          val status = execEnv (tsanEnv here) {cmd = [fromRoot vm] @ options @ [rbc], dir = SOME here, stdin = "", stdout = here ^ "/out",
                                               stderr = here ^ "/err", timeout = 300}
          val report = String.concat (List.map (fn f => if String.isPrefix "tsan." f then read (here ^ "/" ^ f) else "") (entries here))
        in (status, report, List.map #1 (LangChecks.tsanReports (here ^ "/err"))) end
      fun engine (name, options) =
        let
          val (status, report, reports) = on ("bin/runevm-tsan-race", "race-" ^ name, options)
          val () = need (status = 66 andalso not (null reports), name ^ ": no report of the planted race, exit " ^ Int.toString status)
          val () = need (List.all (String.isSubstring "data race") reports, name ^ ": not a data race: " ^ String.concatWith "; " reports)
          val () = need (String.isSubstring "/runtime/heap.c" report andalso String.isSubstring "reader" report,
                         name ^ ": the report does not name the allocator and the planted reader:\n" ^ report)
          val (status, _, reports) = on ("bin/runevm-tsan", "clean-" ^ name, options)
        in need (status = 0 andalso null reports, name ^ ": the VM without the race: exit " ^ Int.toString status ^ " " ^ String.concatWith "; " reports) end
      val () = List.app engine [("interpreted", ["--jit=off"]), ("compiled", ["--jit=all", "--jit-tier=2"])]
    in say "PASS the planted race is reported on each engine, and nothing without it\n" end

  fun shell (name, script, needs, memory, judge) =
    Test.needs needs
      (Test.it name {program = "/bin/sh", args = ["sh", "-c", script], env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 1800,
                     cap = 0, cpus = 1, memory = memory, pools = [], exclusive = false, after = [], judge = judge} : Run.command Test.tree)
  val inRoot = "cd \"$RUNE_TEST_ROOT\" && "

  (* a test whose subject comes with a milestone *)
  fun pending (name, milestone, what) =
    Test.pending ("waits for " ^ milestone ^ ": " ^ what) (shell (name, "exit 1", [], 10, failLines))

  val tsan =
    Test.requires ["tsan"] (tagged ["test-tsan", "vm", "nightly"] (Test.describe "tsan"
      ([shell ("planted-race", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test concurrency-planted-race",
              ["bin/rune", "bin/runevm-tsan", "bin/runevm-tsan-race"], 600, failLines),
       (* the C test of the heap's hooks, on the runtime's objects *)
       shell ("heap", LangChecks.tsanOptions ^ inRoot ^ "exec build/heap_test-tsan", ["build/heap_test-tsan"], 600,
              LangChecks.tsanJudge failLines),
       (* and that of a field that threads share *)
       shell ("cells", LangChecks.tsanOptions ^ inRoot ^ "exec build/cells_test-tsan", ["build/cells_test-tsan"], 600,
              LangChecks.tsanJudge failLines),
       (* the loader's and the options' refusals (VMChecks) *)
       shell ("refusals", LangChecks.tsanOptions ^ "d=$PWD; " ^ inRoot
                          ^ "exec bin/rune-windows vm --vm bin/runevm-tsan --def runtime/register/regs.def --out \"$d/vm\"",
              ["bin/rune-windows", "bin/runevm-tsan"], 600, LangChecks.tsanJudge failLines),
       (* several VMs of one process (VMState) *)
       VMState.tsan (),
       (* operations that wait, on contexts of several threads (IoTests) *)
       IoTests.tsan (),
       (* the scheduler's queues and its idle protocol *)
       SchedulerTests.tsan,
       (* fibers, whose turns another thread ends (Fibers) *)
       Fibers.tsan ()]
       (* the stop, the collection by several, and programs on several workers (Workers) *)
       @ Workers.directed true @ [Test.describe "workers" (Workers.tests ("tsan", 4))])))

  (* ---- the tiers of tests for workers, in the order in which a change is
     held to them (docs/testing.md, The tiers of tests for workers) *)
  val tiers =
    [(* programs on 2, 4 and 8 workers, with a small nursery too, each output a property *)
     tagged ["vm", "nightly"] (Test.describe "workers" (List.map (Workers.at "workers") [2, 4, 8] @ [Workers.lists])),
     (* a few of them once on each engine, for the level milestone *)
     tagged ["vm", "nightly"] (Test.describe "slice" (List.map (fn t => Workers.thin t 4) ["workers", "jit", "native"])),
     (* the heap checked at every collection, under the collector's stress *)
     tagged ["vm", "nightly"] (Test.describe "heap" (List.map (Workers.at "heap") [2, 4])),
     (* the same two of compiled code: the JIT's, and native code made ahead of time *)
     tagged ["vm", "nightly"] (Test.describe "jit" (List.map (Workers.at "jit") [2, 4, 8])),
     tagged ["vm", "nightly"] (Test.describe "jitheap" [Workers.at "jitheap" 4]),
     tagged ["vm", "nightly"] (Test.describe "native" (List.map (Workers.at "native") [2, 4])),
     tagged ["vm", "nightly"] (Test.describe "nativeheap" [Workers.at "nativeheap" 4]),
     tsan,
     (* what is read after it is freed, in a cycle of the low-pause collector that several mark *)
     tagged ["vm", "nightly", "test-register-asan"] (Test.requires ["cc"] (Test.describe "asan" Workers.asan)),
     tagged ["vm", "nightly"] (Test.describe "queues"
       SchedulerTests.queues),
     tagged ["vm", "nightly"] (Test.describe "directed"
        (List.map (Test.tag "check")
           ((* the counterexamples of models/Stop.tla, and threads that stop one another; and a minor collection by several *)
            Workers.directed false
            (* those of models/Park.tla and Ring.tla *)
            @ [SchedulerTests.directed]))),
     (* beside the plain runs of workers/*, and counted by itself *)
     Test.tag "nightly" (Test.describe "knob"
       [SchedulerTests.knob,
        Test.describe "workers" (Workers.tests ("knob", 4))]),
     (* the first tier's on Windows, whose waits are another backend's *)
     tagged ["vm", "nightly", "windows", "test-windows", "component:windows"]
       (Test.requires ["windows"] (Test.describe "windows" (List.map (Workers.at "windows") [2, 4])))]

  (* ---- the protocol models (Models) *)
  fun ourselves (name, args, memory, cpus) =
    Test.needs ["bin/rune-test"]
      (Test.it name {program = fromRoot "bin/rune-test", args = "rune-test" :: args, env = NONE, dir = NONE, stdin = NONE,
                     timeout = Time.fromSeconds 7200, cap = 0, cpus = cpus, memory = memory, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)
  val models =
    Test.tag "nightly" (Test.describe "models"
      (List.map (fn m => Test.requires ["tlc"] (ourselves (m, ["concurrency-model", m], 5000, 2))) ["Park", "Ring", "Stop", "Thunk", "Owner", "Claim", "Mark"]
       @ [Test.requires ["spin", "cc"] (ourselves ("Suspend", ["concurrency-model", "Suspend"], 600, 1)),
          Test.requires ["herd7"] (ourselves ("litmus", ["concurrency-litmus"], 300, 1))]))
  val tables = Test.tag "check" (ourselves ("tables", ["concurrency-tables"], 100, 1))

  (* ---- the mutants of the runtime (RuntimeMutants); a table that does not
     parse has none, and is `tables`' failure *)
  val mutants =
    let
      val all = List.filter RuntimeMutants.runnable (RuntimeMutants.mutants () handle Models.Failed _ => [])
      fun one (m : RuntimeMutants.mutant) =
        (* the build's name, for the supervisor, which gives a sanitizer's job
           the address space it reserves *)
        Test.requires (if RuntimeMutants.byGenmc m then ["genmc"]
                       else case #tier m of "tsan" => ["cc", "tsan"] | "windows" => ["windows"] | _ => ["cc"])
          (Test.needs ["bin/rune", RuntimeMutants.built m]
             (ourselves (#id m, ["concurrency-mutant", #id m, RuntimeMutants.built m], 600, 1)))
    in
      [Test.tag "nightly" (Test.describe "mutants" (List.map one all)),
       Test.tag "check" (Test.requires ["cc"] (Test.needs ["bin/runevm"] (ourselves ("mutants-compile", ["concurrency-mutants-compile"], 300, 1))))]
    end

  val tree = tagged ["component:runtime"] (Test.describe "concurrency" (tiers @ [SchedulerTests.builds, models, tables] @ mutants))

  fun protect f () = f () handle Failed why => say ("FAIL " ^ why ^ "\n") | Models.Failed why => say ("FAIL " ^ why ^ "\n")
  fun command ["concurrency-planted-race"] = SOME (protect plantedRace)
    | command ("concurrency-model" :: name :: configurations) = SOME (protect (fn () => Models.model (name, configurations)))
    | command ("concurrency-litmus" :: tests) = SOME (protect (fn () => Models.litmus tests))
    | command ("concurrency-genmc" :: scenarios) = SOME (protect (fn () => SchedulerTests.genmcAll scenarios))
    | command ["concurrency-tables"] = SOME (fn () => (protect Models.tables (); protect RuntimeMutants.check ()))
    | command ("concurrency-mutant" :: id :: _) = SOME (protect (fn () => RuntimeMutants.one id))
    | command ["concurrency-mutants-compile"] = SOME (protect RuntimeMutants.compile)
    | command _ = NONE
end
