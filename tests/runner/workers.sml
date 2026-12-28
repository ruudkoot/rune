(* Programs with fibers on several workers (runevm --workers=N; docs/runtime.md,
   Workers; docs/testing.md, The tiers of tests for workers): what each prints
   is a property that no schedule changes, and each is run several times, since
   no two schedules are the same.

   The benchmark suite's programs with fibers are such, on every argument line
   (examples/benchmarks/README.md); and of tests/fibers those in `programs`.
   The others there wait for a later milestone, or say in which order the
   fibers of one worker run: `listed` holds the lists to the folder, so that a
   new program is put into one of them. *)
structure Workers =
struct
  open Sh
  fun fail (k, what) = say ("FAIL workers." ^ k ^ ": " ^ what ^ "\n")

  val programs =
    ["cells", "cycle", "dead", "deep", "parked", "results", "stacks", "waits", "errnos", "handed",
     "alone", "asks", "behind", "child", "cutfiles", "early", "endcut", "endings", "exitcut", "inside", "interrupts", "lines", "looks",
     "naps", "pipes", "shared", "sleeps", "sockets", "closes"]
  (* The order of one worker is what these are about, or count on: which of two
     fibers that are both ready prints first (basic, rounding, behind_end),
     reads first what comes to both (ready, polls, streams) or has a stream's
     lock first (locks); channels made of plain refs, as the fibers of one
     worker may have them (channel); and callbacks between which no other fiber
     runs (callbacks) *)
  val ofOneWorker = ["basic", "rounding", "behind_end", "ready", "polls", "streams", "locks", "channel", "callbacks"]
  (* A program with suspensions has one worker until the concurrent-runtime
     roadmap's M17 *)
  val lazily = ["abandoned", "both", "cafs", "cuts", "forks", "graph", "held", "images", "lazy", "lazyagain", "lazygraph", "lazyrings", "linked_lazy",
                "rings", "selectors", "spins", "thunkdead", "thunkfirst", "thunkorder", "thunks"]
  (* a process forked or replaced, which takes one worker yet; a --slice of
     their own; and what the tests of one worker give options and arguments *)
  val otherwise = ["children", "leavings", "pins"] @ ["caught", "full", "numbers"] @ ["backend", "damaged", "ends", "engines", "linked"]

  fun listed () =
    let
      val there = List.mapPartial (fn f => if String.isSuffix ".sml" f then SOME (OS.Path.base f) else NONE) (entries (fromRoot "tests/fibers"))
      val lists = programs @ ofOneWorker @ lazily @ otherwise
      fun times k = length (List.filter (fn x => x = k) lists)
    in
      List.app (fn k => if times k = 1 then () else fail (k, "in " ^ Int.toString (times k) ^ " of the lists of tests/runner/workers.sml, and not in one")) there;
      List.app (fn k => if List.exists (fn x => x = k) there then () else fail (k, "listed, and not in tests/fibers")) lists
    end

  (* the collections of a tier: a name, the options, how many runs *)
  fun ways "workers" = [("plain", [], 2), ("small", ["--heap-size", "65536", "--nursery", "65536"], 4)]
    | ways "heap" = [("minor", ["--gc-verify", "--gc-stress", "5"], 2),
                     ("full", ["--gc-verify", "--gc-stress", "7", "--gc-stress-full", "--heap-size", "65536", "--nursery", "65536"], 2)]
    | ways _ = [("small", ["--heap-size", "65536", "--nursery", "65536"], 1)]
  (* a program of the suite goes through its rounds under the stress of a
     collection at every fifth allocation for minutes, one with megabytes of
     live data (msort-list-fibers) at every hundredth *)
  fun suiteWays "heap" = [("minor", ["--gc-verify", "--gc-stress", "997"], 2), ("full", ["--gc-verify", "--gc-stress", "9973", "--gc-stress-full"], 2)]
    | suiteWays tier = ways tier
  fun vmOf tier = if tier = "tsan" then "bin/runevm-tsan" else "bin/runevm"

  (* prog on n workers in each of the ways: `judge` has the run's name, its
     status and its files. Under the thread sanitizer the reports go to files
     of the test's own directory (LangChecks.tsanOptions), which its judge
     reads *)
  fun runs (tier, n, dir, prog, input, ways, judge) =
    List.app (fn (w, opts, times) =>
      List.app (fn i =>
        let
          val name = w ^ "-" ^ Int.toString (i + 1)
          val d = dir ^ "/" ^ name
          val () = scratch d
          val out = d ^ "/stdout" and err = d ^ "/stderr"
          val status = exec {cmd = [fromRoot (vmOf tier), "--workers=" ^ Int.toString n] @ opts @ [prog], dir = SOME d, stdin = input,
                             stdout = out, stderr = err, timeout = if tier = "workers" then 60 else 600}
        in judge (Int.toString n ^ " workers, " ^ name, status, out, err) end)
        (List.tabulate (times, fn i => i))) ways

  fun compiled (k, dir, args) =
    let
      val rbc = dir ^ "/" ^ k ^ ".rbc" and err = dir ^ "/" ^ k ^ ".cerr"
      val status = exec {cmd = [fromRoot "bin/rune", "--lint", "-O2"] @ args @ ["-o", rbc], dir = SOME root, stdin = "", stdout = err, stderr = err,
                         timeout = 600}
    in if status = 0 then SOME rbc else (fail (k, "does not compile: " ^ firstLine err); NONE) end

  fun one (tier, n) k =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      val expected = fromRoot ("tests/fibers/" ^ k ^ ".expected")
      fun judge (what, status, out, err) =
        if status = 124 then fail (k, what ^ ": it does not end")
        else if status <> 0 then fail (k, what ^ ": exit " ^ Int.toString status ^ ": " ^ firstNonEmpty err)
        else if not (same (out, expected)) then fail (k, what ^ ": prints otherwise: " ^ difference (expected, out))
        else ()
    in
      case compiled (k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc => runs (tier, n, dir, rbc, "", ways tier, judge)
      | NONE => ()
    end

  (* a program of the suite, on each of its argument lines, or on the
     smallest where the run is a long one *)
  fun suite (tier, n) name =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ name
      val () = scratch dir
      val rows = List.filter (fn r => #name r = name) Fibers.catalogue
      fun path file = "examples/benchmarks/" ^ file
      fun profile rbc (r : BenchCatalog.entry) =
        let
          val input = dir ^ "/" ^ #profile r ^ ".in"
          val expected = read (fromRoot (path (#expected r)))
          val () = write (input, name ^ "\n" ^ String.concatWith " " (#args r) ^ "\n" ^ expected)
          val wanted = "RESULT " ^ expected ^ "PASS " ^ name ^ "\nSUMMARY 1 checks, 0 failed\n"
          fun judge (what, status, out, err) =
            let val what = #profile r ^ ", " ^ what
            in
              if status = 124 then fail (name, what ^ ": it does not end")
              else if status <> 0 then fail (name, what ^ ": exit " ^ Int.toString status ^ ": " ^ firstNonEmpty err)
              else if read out <> wanted then fail (name, what ^ ": prints " ^ String.toString (read out))
              else ()
            end
        in runs (tier, n, dir ^ "/" ^ #profile r, rbc, input, suiteWays tier, judge) end
    in
      case compiled (name, dir, List.map path (#sources (hd rows))) of
        SOME rbc => List.app (fn r => if tier = "workers" orelse #profile r = "smoke" then profile rbc r else ()) rows
      | NONE => ()
    end

  (* ---- the tests *)
  fun job tsan (name, args, vm, cpus) =
    Test.needs ["bin/rune", vm]
      (Test.it name
         (if tsan then
            {program = "/bin/sh", args = ["sh", "-c", LangChecks.tsanOptions ^ "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " args],
             env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 3600, cap = 0, cpus = cpus, memory = 2000, pools = [], exclusive = false,
             after = [], judge = LangChecks.tsanJudge failLines}
          else
            {program = fromRoot "bin/rune-test", args = "rune-test" :: args, env = NONE, dir = NONE, stdin = NONE,
             timeout = Time.fromSeconds 3600, cap = 0, cpus = cpus, memory = 1000, pools = [], exclusive = false, after = [],
             judge = failLines}) : Run.command Test.tree)
  (* a tier at n workers *)
  fun tests (tier, n) =
    let fun each what k = job (tier = "tsan") (k, ["workers-" ^ what, tier, Int.toString n, k], vmOf tier, n)
    in [Test.describe "fibers" (List.map (each "one") programs), Test.describe "suite" (List.map (each "suite") Fibers.suitePrograms)] end
  fun at tier n = Test.describe (Int.toString n) (tests (tier, n))
  val lists = Test.tag "check" (job false ("listed", ["workers-listed"], "bin/runevm", 1))

  (* the stop's own test: each rule by the schedule of the seed that breaks
     it, and then workers that stop one another (tests/runtime/stop_test.c) *)
  fun stop (name, program, tsan) =
    Test.needs [program]
      (Test.it name {program = "/bin/sh",
                     args = ["sh", "-c", (if tsan then LangChecks.tsanOptions else "") ^ "exec \"$RUNE_TEST_ROOT\"/" ^ program],
                     env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 600, cap = 0, cpus = 4, memory = if tsan then 1000 else 100,
                     pools = [], exclusive = false, after = [],
                     judge = if tsan then LangChecks.tsanJudge failLines else failLines} : Run.command Test.tree)

  fun command ["workers-listed"] = SOME listed
    | command [what, tier, n, k] =
        (case (what, Int.fromString n) of
           ("workers-one", SOME n) => SOME (fn () => one (tier, n) k)
         | ("workers-suite", SOME n) => SOME (fn () => suite (tier, n) k)
         | _ => NONE)
    | command _ = NONE
end
