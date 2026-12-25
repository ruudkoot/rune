(* The tests of a concurrent runtime that no other suite has
   (docs/testing.md, Tests of the concurrent runtime).

   ThreadSanitizer: a race planted in a VM of its own must be reported, so
   that a clean run of the other VM says something, and the C tests of the
   runtime (tests/runtime) run clean under it; tests/lang runs under it in
   the ways register-tsan and register-tsan-opt (Lang), the foreign
   functions in ffi/runtime-tsan (FfiJobs). *)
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

  val tsan =
    Test.requires ["tsan"] (tagged ["test-tsan", "vm", "nightly"] (Test.describe "tsan"
      [shell ("planted-race", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test concurrency-planted-race",
              ["bin/rune", "bin/runevm-tsan", "bin/runevm-tsan-race"], 600, failLines),
       (* the C test of the heap's hooks, on the runtime's objects *)
       shell ("heap", LangChecks.tsanOptions ^ inRoot ^ "exec build/heap_test-tsan", ["build/heap_test-tsan"], 600,
              LangChecks.tsanJudge failLines),
       (* the loader's and the options' refusals (VMChecks) *)
       shell ("refusals", LangChecks.tsanOptions ^ "d=$PWD; " ^ inRoot
                          ^ "exec bin/rune-windows vm --vm bin/runevm-tsan --def runtime/register/regs.def --out \"$d/vm\"",
              ["bin/rune-windows", "bin/runevm-tsan"], 600, LangChecks.tsanJudge failLines)]))

  val tree = tagged ["component:runtime"] (Test.describe "concurrency" [tsan])

  fun command ["concurrency-planted-race"] = SOME (fn () => plantedRace () handle Failed why => say ("FAIL " ^ why ^ "\n"))
    | command _ = NONE
end
