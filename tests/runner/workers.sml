(* Programs with fibers on several workers (runevm --workers=N; docs/runtime.md,
   Workers; docs/testing.md, The tiers of tests for workers): what each prints
   is a property that no schedule changes, and each is run several times, since
   no two schedules are the same.

   The benchmark suite's programs with fibers are such, on every argument line
   (examples/benchmarks/README.md); so are the suites of lib/concurrent and the
   programs of examples/concurrent; and of
   tests/fibers those in `programs` and `lazily`. The others there say in which order the
   fibers of one worker run: `listed` holds the lists to the folder, so that a
   new program is put into one of them. *)
structure Workers =
struct
  open Sh
  fun fail (k, what) = say ("FAIL workers." ^ k ^ ": " ^ what ^ "\n")

  val programs =
    ["cells", "cycle", "dead", "deep", "parked", "readers", "results", "stacks", "slips", "lent", "waits", "errnos", "handed",
     "alone", "asks", "lookups", "behind", "child", "cutfiles", "early", "endcut", "endings", "exitcut", "inside", "interrupts", "lines", "looks",
     "naps", "pipes", "shared", "shows", "sleeps", "sockets", "receives", "longer", "sendfiles", "wholereads", "diskreads", "syncs",
     "namedpipes", "filelocks", "cutcalls", "leftlocks", "terminals", "helpers", "children", "leavings", "pins", "raised", "closes", "fifo", "foreignwaits", "firstsleep", "filetable", "worlds", "written", "called", "moves", "parks", "polled", "last", "born", "locked", "keeps", "masked", "foreigns", "aside", "passed", "watched", "bound", "paused", "onceonly", "handing", "childalarm", "leftover", "globals", "paths", "newlocks", "comers", "forkers", "heirs", "swaps", "together", "arities", "replaced", "dropped"]
  (* The order of one worker is what these are about, or count on: which of two
     fibers that are both ready prints first (basic, rounding, behind_end),
     reads first what comes to both (ready, polls, streams) or has a stream's
     lock first (locks); channels made of plain refs, as the fibers of one
     worker may have them (channel); callbacks between which no other fiber
     runs (callbacks); how many turns one has (fixedreads); an interrupt for a
     fiber that has given way and does not go on before it comes (cuts); and how
     often fibers waited for a suspension, or which of them evaluated it (lazy,
     thunks, both) *)
  val ofOneWorker = ["basic", "rounding", "behind_end", "ready", "polls", "streams", "locks", "channel", "callbacks", "fixedreads", "cuts", "lazy", "thunks", "both"]
  (* and those of `programs` that Windows does not run, on one worker either:
     about POSIX's processes, signals, FIFOs, datagrams of Unix sockets (longer)
     and files that are cut; and looks, in which a listener's queue is full, so
     that a connection waits: Windows keeps no such promise, it takes one more
     in now and then *)
  val notOnWindows = ["alone", "childalarm", "children", "closes", "comers", "cutcalls", "leftlocks", "cutfiles", "diskreads", "endcut", "endings", "exitcut", "fifo", "filelocks", "foreignwaits", "forks", "forkers", "handing", "heirs", "helpers", "interrupts", "lazystops", "leavings", "longer", "looks", "namedpipes", "outside", "pins", "sendfiles", "syncs", "terminals", "unbegun", "wholereads"]
  (* those that the thread sanitizer is not asked about: a fork takes it a second
     and more, and comers.sml forks three hundred times; and it keeps a signal
     back while the thread is in code that it does not know, as handing.sml's
     first worker is *)
  val notUnderTsan = ["comers", "handing"]
  (* Programs with suspensions, which several workers force at once
     (runtime/fiber.c, Suspensions among several workers) *)
  val lazily = ["claimed", "abandoned", "cafs", "cutwaits", "forks", "graph", "held", "images", "incalls", "lazyagain", "lazycalls", "lazychain", "lazygraph", "lazyrings", "lazystops", "outside", "rings", "selectors",
                "spins", "thunkdead", "thunkfirst", "thunkorder", "unbegun"]
  (* these save images of themselves, which a run with native code refuses on one worker too *)
  val notNative = ["images", "worlds"]
  (* a program that grows, by the units of another (grows, below), and one
     whose collections are counted (skewed); one whose heap has a limit
     (limited); one that ends as it cannot go on (stuck), and one that an
     exception ends (uncaught); one whose functions are compiled once
     (compiles); a --slice of their own; and what the tests of one worker give options and arguments *)
  val otherwise = ["grows", "skew", "room", "alone_waits", "compiles"] @ ["caught", "full", "numbers"] @ ["backend", "damaged", "ends", "engines", "linked", "linked_lazy"]

  fun listed () =
    let
      val there = List.mapPartial (fn f => if String.isSuffix ".sml" f then SOME (OS.Path.base f) else NONE) (entries (fromRoot "tests/fibers"))
      val lists = programs @ lazily @ ofOneWorker @ otherwise
      fun times k = length (List.filter (fn x => x = k) lists)
    in
      List.app (fn k => if times k = 1 then () else fail (k, "in " ^ Int.toString (times k) ^ " of the lists of tests/runner/workers.sml, and not in one")) there;
      List.app (fn k => if List.exists (fn x => x = k) there then () else fail (k, "listed, and not in tests/fibers")) lists;
      List.app (fn k => if List.exists (fn x => x = k) (programs @ lazily) then () else fail (k, "not on Windows, and not of the programs that are right anywhere")) notOnWindows
    end

  (* The engine of a tier. The first ones are the interpreter's, whose loop the
     mutants change and the thread sanitizer sees: "workers", "heap", "tsan",
     "knob". The JIT's are "jit" and, for the heap's checks, "jitheap", and
     those of native code made ahead of time "native" and "nativeheap". Windows
     has the JIT as it is where nobody says, and the interpreter with a small
     heap *)
  fun engine "jitheap" = ["--jit=all", "--jit-tier=2"]
    | engine tier = if String.isPrefix "native" tier then ["--native"] else if tier = "jit" orelse tier = "windows" orelse tier = "asan" then [] else ["--jit=off"]
  fun compiling tier = if String.isPrefix "native" tier then ["--native"] else []
  (* the ways of the heap's tier, once each, are those of the heap's checks on another engine *)
  fun onEngine f tier = if tier = "jitheap" orelse tier = "nativeheap" then List.map (fn (w, opts, _) => (w, opts, 1)) (f "heap") else f tier
  val small = ["--heap-size", "65536", "--nursery", "65536"]
  val several = "--gc-share=0" :: small
  val cycles = ["--gc", "low-pause", "--gc-verify", "--gc-stress", "23", "--gc-stress-cycles"]
  (* the collections of a tier: a name, the options, how many runs. A
     collection of a small nursery is over before another worker is awake: hence
     those that the others are asked to and awaited at (--gc-share=0), as they
     are under --gc-stress *)
  fun ways "workers" = [("plain", [], 2), ("small", small, 2), ("several", several, 2)]
    | ways "heap" = [("minor", ["--gc-verify", "--gc-stress", "5"], 2),
                     ("full", ["--gc-verify", "--gc-stress", "7", "--gc-stress-full"] @ small, 2),
                     ("low", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "7", "--gc-stress-full"] @ small, 1),
                     ("cycles", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "5", "--gc-stress-cycles"], 1),
                     ("paced", ["--gc", "low-pause", "--gc-verify"] @ small, 1)]
    | ways "windows" = [("plain", [], 1), ("small", "--jit=off" :: several, 1)]
    (* compiled when the counters say so, all of it from the start, both tiers;
       code taken away all the while, and a region whose pages are never
       writable while others run in them *)
    | ways "jit" = [("plain", [], 1), ("all", "--jit=all" :: "--jit-tier=2" :: small, 1), ("several", "--jit=all" :: "--jit-tier=2" :: several, 1), ("baseline", "--jit=baseline" :: "--jit-calls=2" :: "--jit-work=2" :: small, 1),
                    ("stress", ["--jit-calls=1", "--jit-work=1", "--jit-stress=7"], 1), ("once", ["--jit-region=once", "--jit-calls=2", "--jit-work=2"], 1),
                    ("leaves", "--jit=all" :: "--jit-tier=2" :: "--deopt-stress=5" :: small, 1)]
    | ways "native" = [("plain", [], 1), ("small", small, 1), ("several", several, 1)]
    (* what is read after it is freed: a fiber, its stack, what is on that. Interpreted, and compiled by tier 2 *)
    | ways "asan" = [("cycles", "--jit=off" :: cycles, 1), ("tier2", "--jit=all" :: "--jit-tier=2" :: cycles, 1)]
    | ways "knob" = [("plain", [], 2), ("small", several, 2)]
    | ways _ = [("small", several, 1)]
  (* a program of the suite goes through its rounds under the stress of a
     collection at every fifth allocation for minutes, one with megabytes of
     live data (msort-list-fibers) at every hundredth *)
  fun suiteWays' "heap" = [("minor", ["--gc-verify", "--gc-stress", "997"], 2), ("full", ["--gc-verify", "--gc-stress", "9973", "--gc-stress-full"], 2),
                           ("low", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "9973", "--gc-stress-full"], 1),
                           ("cycles", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "997", "--gc-stress-cycles"], 1)]
    | suiteWays' tier = ways tier
  val suiteWays = onEngine suiteWays'
  (* written.sml, called.sml, locked.sml and aside.sml say themselves what a
     collection has damaged while a worker was in C or waited: many collections,
     and few of them checked *)
  fun keptWays "heap" = [("minor", ["--gc-stress", "5"], 2), ("each", ["--gc-stress", "1"], 1), ("checked", ["--gc-verify", "--gc-stress", "997"], 1),
                         ("full", ["--gc-stress", "7", "--gc-stress-full", "--heap-size", "65536", "--nursery", "65536"], 1)]
    | keptWays tier = ways tier
  (* what fifo.sml makes while another waits is 200 MB, and born.sml makes
     240,000 fibers, whoever checks the heap: there with fewer collections *)
  fun waysOf' (_, "windows") = ways "windows"
    | waysOf' (_, "asan") = ways "asan"
    | waysOf' ("born", "heap") = waysOf' ("fifo", "heap")
    | waysOf' ("foreignwaits", "heap") = waysOf' ("fifo", "heap")
    | waysOf' ("fifo", "heap") = [("minor", ["--gc-verify", "--gc-stress", "9973"], 1), ("full", ["--gc-verify", "--gc-stress", "99991", "--gc-stress-full"], 1)]
    (* and together.sml has 50,000 objects live to be checked *)
    | waysOf' ("together", "heap") = [("minor", ["--gc-verify", "--gc-stress", "101"], 2), ("full", ["--gc-verify", "--gc-stress", "997", "--gc-stress-full"] @ small, 1)]
    | waysOf' ("written", tier) = keptWays tier
    | waysOf' ("locked", tier) = keptWays tier
    | waysOf' ("aside", tier) = keptWays tier
    (* a large collection before the first spawn begins the workers' threads: here some of it lives when one comes *)
    | waysOf' ("lent", tier) =
        (if tier = "heap" then waysOf' ("together", tier) else ways tier) @ [("early", ["--gc-share=0", "--nursery", "16384", "--nursery-max", "0"], 1)]
    (* with epoll a socket that a fiber connected is one that does not wait,
       and a call in place waits for it before it is made again *)
    | waysOf' ("called", tier) =
        let val l = keptWays tier in l @ List.map (fn (w, opts, n) => (w ^ "-epoll", "--io=epoll" :: opts, n)) (List.filter (fn (w, _, _) => w <> "full") l) end
    (* what comes for one who is away comes otherwise with each backend. (The
       thread sanitizer keeps a signal back while the thread is in code that
       it does not know, and io_uring's way is by one) *)
    | waysOf' ("watched", tier) = let val l = ways tier in (if tier = "tsan" then [] else l) @ [("epoll", "--io=epoll" :: #2 (hd l), 2)] end
    (* what no turn that the clock ends brings *)
    | waysOf' ("handing", tier) =
        List.map (fn (w, opts, n) => (w, "--quantum=0" :: opts, n))
          (if tier = "heap" then [("minor", ["--gc-verify", "--gc-stress", "97"], 2), ("full", ["--gc-verify", "--gc-stress", "97", "--gc-stress-full"] @ small, 1),
                                  ("cycles", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "97", "--gc-stress-cycles"], 1)] else ways tier)
    (* a lock has to be young still as it is given back *)
    | waysOf' ("newlocks", "heap") = [("minor", ["--gc-stress", "23"], 2), ("fewer", ["--gc-stress", "47"], 1), ("checked", ["--gc-verify", "--gc-stress", "97"], 1),
                                     ("full", ["--gc-verify", "--gc-stress", "97", "--gc-stress-full", "--heap-size", "65536", "--nursery", "65536"], 1)]
    (* a third of a million allocations *)
    | waysOf' ("claimed", "heap") = [("minor", ["--gc-verify", "--gc-stress", "47"], 2),
                                    ("full", ["--gc-verify", "--gc-stress", "97", "--gc-stress-full", "--heap-size", "65536", "--nursery", "65536"], 2)]
    | waysOf' ("lazycalls", "heap") = waysOf' ("claimed", "heap")
    (* and half as many, each check of the heap longer *)
    | waysOf' ("swaps", "heap") = [("minor", ["--gc-verify", "--gc-stress", "499"], 2), ("full", ["--gc-verify", "--gc-stress", "97", "--gc-stress-full"] @ small, 2)]
    | waysOf' ("forkers", "heap") = waysOf' ("swaps", "heap")
    | waysOf' ("dropped", "heap") = waysOf' ("replaced", "heap")
    (* here the one who is waited for gets as far as it can between two
       collections, and those who wait ask for them all the time: with one at
       every fifth the first is at its walk for minutes *)
    | waysOf' ("lazychain", "heap") = [("minor", ["--gc-verify", "--gc-stress", "199"], 2), ("full", ["--gc-verify", "--gc-stress", "97", "--gc-stress-full"] @ small, 2),
                                       ("cycles", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "199", "--gc-stress-cycles"] @ small, 1),
                                       ("paced", ["--gc", "low-pause", "--gc-verify"] @ small, 1)]
    (* most of what replaced.sml makes lives, to be checked each time *)
    | waysOf' ("replaced", "heap") = [("minor", ["--gc-verify", "--gc-stress", "997"], 2), ("full", ["--gc-verify", "--gc-stress", "97", "--gc-stress-full"] @ small, 2),
                                      ("cycles", ["--gc", "low-pause", "--gc-verify", "--gc-stress", "499", "--gc-stress-cycles"] @ small, 1),
                                      ("paced", ["--gc", "low-pause", "--gc-verify"] @ small, 1)]
    (* what is lost between a call's arguments and the call shows by itself, and seldom at any one of them: many collections *)
    | waysOf' ("arities", "heap") = [("minor", ["--gc-stress", "7"], 2), ("checked", ["--gc-verify", "--gc-stress", "499"], 1),
                                     ("full", ["--gc-verify", "--gc-stress", "997", "--gc-stress-full"] @ small, 1)]
    (* the CAF tables, which a program with suspensions has, of this one too *)
    | waysOf' ("globals", tier) = List.map (fn (w, opts, n) => (w, "--caf-tables" :: "on" :: opts, n)) (ways tier)
    | waysOf' (_, tier) = ways tier
  (* the programs whose fibers are made, wait and end, or evaluate what others
     do, in a cycle of the low-pause collector that several workers mark: under
     both sanitizers, but for a fork under the thread one *)
  val freed = ["forks", "forkers", "heirs", "stacks", "slips", "parked", "claimed", "lent"]
  val raced = ["forkers", "stacks", "slips", "parked", "claimed", "lent", "parks", "polled", "graph", "lazygraph", "held", "worlds"]
  fun waysOf (k, tier) =
    onEngine (fn tier => waysOf' (k, tier)) tier @ (if tier = "tsan" andalso List.exists (fn r => r = k) raced then [("cycles", cycles, 1)] else [])
  fun vmOf "tsan" = "bin/runevm-tsan"
    | vmOf "asan" = "bin/runevm-asan"
    | vmOf "windows" = "bin/runevm.exe"
    | vmOf "knob" = "bin/runevm-knob"
    | vmOf _ = "bin/runevm"
  (* the seed of a run on the VM with the knob, each another *)
  fun seeded ("knob", w, i) = ["/usr/bin/env", "RUNE_KNOB=" ^ Int.toString (CharVector.foldl (fn (c, m) => (31 * m + Char.ord c) mod 9973) 7 w + i)]
    | seeded _ = []

  (* prog on n workers in each of the ways: `judge` has the run's name, its
     status and its files. Under the thread sanitizer the reports go to files
     of the test's own directory (LangChecks.tsanOptions), which its judge
     reads. On Windows the VM, the program and the directory that it runs in
     are on Windows' disk (WindowsDir), and what it prints is read without the
     carriage returns *)
  fun runsOf (tier, n, dir, prog, args, input, ways, judge) =
    let
      val there = if tier = "windows" then WindowsDir.directory () else ""
      val vm = if tier = "windows" then WindowsDir.program there (fromRoot (vmOf tier)) else fromRoot (vmOf tier)
      fun start (d, cmd, out, err) =
        execEnv (if tier = "asan" then setEnv LangChecks.asanOptions else fn e => e)
             {cmd = cmd, dir = SOME d, stdin = input, stdout = out, stderr = err,
              timeout = if tier = "workers" orelse tier = "jit" orelse tier = "native" then 60 else if tier = "windows" then 240 else 600}
      fun onWindows (d, cmd, out, err) =
        let
          val name = String.extract (d, size (run ^ "/workers/"), NONE)
          val stage = there ^ "/workers/" ^ name
          val () = (rmTree stage; MatrixLoad.copy (prog, stage ^ "/prog.rbc"))
          val status = WindowsDir.reached ("workers/" ^ name) (out, err) (fn () => start (stage, cmd, out, err))
          fun plain f = write (f, String.translate (fn #"\r" => "" | c => str c) (read f))
        in plain out; plain err; rmTree stage; status end
    in
    List.app (fn (w, opts, times) =>
      List.app (fn i =>
        let
          val name = w ^ "-" ^ Int.toString (i + 1)
          val d = dir ^ "/" ^ name
          val () = scratch d
          val out = d ^ "/stdout" and err = d ^ "/stderr"
          fun cmd prog = seeded (tier, w, i) @ vm :: "--workers=" ^ Int.toString n :: engine tier @ opts @ prog :: args
          val status = if tier = "windows" then onWindows (d, cmd "prog.rbc", out, err) else start (d, cmd prog, out, err)
        in judge (Int.toString n ^ " workers, " ^ name, status, out, err) end)
        (List.tabulate (times, fn i => i))) ways
    end

  fun runs (tier, n, dir, prog, input, ways, judge) = runsOf (tier, n, dir, prog, [], input, ways, judge)

  fun compiled (tier, k, dir, args) =
    let
      val rbc = dir ^ "/" ^ k ^ ".rbc" and err = dir ^ "/" ^ k ^ ".cerr"
      val status = exec {cmd = [fromRoot "bin/rune", "--lint", "-O2"] @ compiling tier @ args @ ["-o", rbc], dir = SOME root, stdin = "", stdout = err, stderr = err,
                         timeout = 600}
    in if status = 0 then SOME rbc else (fail (k, "does not compile: " ^ firstLine err); NONE) end

  (* (a report of the address sanitizer may be a fork's child's, whose parent ends well) *)
  fun judged (k, expected) (what, status, out, err) =
    if status = 124 then fail (k, what ^ ": it does not end")
    else if isSome (LangChecks.asanReport err) then fail (k, what ^ ": " ^ valOf (LangChecks.asanReport err))
    else if status <> 0 then fail (k, what ^ ": exit " ^ Int.toString status ^ ": " ^ firstNonEmpty err)
    else if not (same (out, expected)) then fail (k, what ^ ": prints otherwise: " ^ difference (expected, out))
    else ()

  (* (a program whose figures are of an order has what it prints in every one: Fibers.clocked) *)
  fun one (tier, n) k =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      val (expected, args) = Fibers.clocked k
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc => runsOf (tier, n, dir, rbc, args, "", waysOf (k, tier), judged (k, fromRoot ("tests/fibers/" ^ expected)))
      | NONE => ()
    end

  (* The units of cells.sml, the library's among them, loaded one after another
     and run while two fibers read the program's code, its constants and its
     globals, each of which a unit makes longer: what cells.sml prints, and
     then what the two have seen; and those of claimed.sml, whose own is the
     first with suspensions that the program has *)
  fun grows (tier, n) =
    let
      val k = "grows"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      fun by rbc what =
        let
          val expected = dir ^ "/" ^ what ^ ".expected" and units = dir ^ "/" ^ what ^ ".units"
          val () = write (expected, read (fromRoot ("tests/fibers/" ^ what ^ ".expected")) ^ "the others: 0 wrong\n")
        in
          case compiled (tier, what, dir, ["--allow-prim", "--units", "--no-cache", "--emit-units", units, "tests/fibers/" ^ what ^ ".sml"]) of
            SOME _ => runsOf (tier, n, dir ^ "/" ^ what, rbc, List.map fromRoot (lines (read (units ^ "/units"))), "", waysOf (what, tier), judged (k ^ " by " ^ what, expected))
          | NONE => ()
        end
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/grows.sml"]) of
        SOME rbc => List.app (by rbc) ["cells", "claimed"]
      | NONE => ()
    end

  (* a suite of lib/concurrent, PART-NAME: what it checks holds on several
     workers too, and each of its tests ends *)
  val librarySuites = List.map (fn k => String.translate (fn #"/" => "-" | c => str c) k) Concurrent.suites
  fun libraryWays' "heap" = [("minor", ["--gc-verify", "--gc-stress", "101"], 1)]
    | libraryWays' tier = ways tier
  val libraryWays = onEngine libraryWays'
  fun library (tier, n) name =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-lib-" ^ name
      val () = scratch dir
      val rbc = dir ^ "/suite.rbc" and log = dir ^ "/suite.cerr"
      val src = fromRoot (Concurrent.folder ^ "/" ^ String.translate (fn #"-" => "/" | c => str c) name ^ ".sml")
      fun judge (what, status, out, err) =
        let val wrong = List.filter (String.isPrefix "FAIL") (lines (read out))
        in
          if status = 124 then fail (name, what ^ ": it does not end, after " ^ (case List.rev (lines (read out)) of l :: _ => l | [] => "nothing"))
          else if status <> 0 orelse not (null wrong) then
            fail (name, what ^ ": exit " ^ Int.toString status ^ ": " ^ String.concatWith "; " (List.take (wrong, Int.min (3, length wrong))) ^ " " ^ firstNonEmpty err)
          else if String.isSubstring "PASS " (read out) then ()
          else fail (name, what ^ ": it has no test")
        end
    in
      if RuntimeMutants.suiteCompiled (fromRoot "lib", ["--lint", "-O2"] @ compiling tier, src, rbc, log) <> 0 then fail (name, "does not compile: " ^ firstLine log)
      else runs (tier, n, dir, rbc, "", libraryWays tier, judge)
    end

  (* a program of examples/concurrent, among them a server and its clients *)
  fun example (tier, n) k =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-example-" ^ k
      val () = scratch dir
      val rbc = dir ^ "/" ^ k ^ ".rbc"
    in
      if Concurrent.exampleBuilt (k, rbc, "-O2" :: (if String.isPrefix "native" tier then ["--whole", "--native"] else []))
      then runs (tier, n, dir, rbc, "", libraryWays tier, judged (k, fromRoot ("examples/concurrent/" ^ k ^ ".expected")))
      else ()
    end

  (* The trace of what the workers do (runevm --events; docs/runtime.md, The
     events) says what --stats says, and nothing that cannot be. Of the stops:
     one is over before the next is asked for, who asks sees every other worker
     outside once before the world stands, a worker answers between the request
     and that, and the collector runs while the world stands and by who stopped
     it; and their number, the waits and the times stopped are the counters', to
     the nanosecond. Of the fibers: each is made ready once before it runs, and
     runs on one worker at a time *)
  fun traced (n, says) (file, err) =
    let
      fun number s = getOpt (LargeInt.fromString s, ~1) and small s = getOpt (Int.fromString s, ~1)
      (* who stops the world, since when, whom it has seen, and since when the world stands *)
      val stop : {by : int, asked : LargeInt.int, seen : int list, stands : LargeInt.int option} option ref = ref NONE
      val stops = ref 0 and waited = ref (0 : LargeInt.int) and most = ref (0 : LargeInt.int) and stopped = ref (0 : LargeInt.int)
      val collections = ref 0
      (* of each fiber, by its serial: ready, or the worker that runs it *)
      datatype place = Away | Ready | On of int
      val places = Array.array (100000, Away)
      val spawned = Array.array (100000, false)   (* a number is given once, whichever worker spawns *)
      val () = Array.update (places, 0, On 0)
      fun nothing () = ()
      (* why an event cannot be the next, if it cannot, and what holds after it *)
      fun event (at, w, name, about) : string option * (unit -> unit) =
        let
          val t = number at and w = small w
          fun within f = case !stop of SOME s => f s | NONE => (SOME "no stop was asked for", nothing)
          (* the collector's, which has the world stopped where there are others *)
          fun alone act = if n = 1 then (NONE, act) else within (fn {by, stands, ...} => (if by = w andalso isSome stands then NONE else SOME "the world does not stand", act))
          fun fiber f = case about of k :: _ => f (small k) | [] => (SOME "of no fiber", nothing)
          fun runsHere f = case Array.sub (places, f) of
                             On k => if k = w then NONE else SOME "it runs on another"
                           | _ => SOME "it does not run"
          fun now (f, place) () = Array.update (places, f, place)
        in
          case name of
            "stop-asks" => (if isSome (!stop) then SOME "another stop is not over" else NONE,
                            fn () => stop := SOME {by = w, asked = t, seen = [], stands = NONE})
          | "stop-answers" => within (fn {by, seen, stands, ...} =>
              (if by = w orelse isSome stands orelse List.exists (fn k => k = w) seen then SOME "it was not asked, or was outside" else NONE, nothing))
          | "stop-sees" => within (fn {by, asked, seen, stands} =>
              let val k = case about of k :: _ => small k | [] => ~1
              in
                (if by <> w orelse k = by orelse isSome stands orelse List.exists (fn j => j = k) seen then SOME "seen before, or by another" else NONE,
                 fn () => stop := SOME {by = by, asked = asked, seen = k :: seen, stands = stands})
              end)
          | "stop-stands" => within (fn {by, asked, seen, stands} =>
              (if by <> w orelse isSome stands orelse length seen <> n - 1 then SOME "not every other worker was seen" else NONE,
               fn () => (stops := !stops + 1; waited := !waited + (t - asked); most := LargeInt.max (!most, t - asked);
                         stop := SOME {by = by, asked = asked, seen = seen, stands = SOME t})))
          | "stop-ends" => within (fn {by, stands, ...} =>
              (if by <> w then SOME "by another" else if isSome stands then NONE else SOME "the world does not stand",
               fn () => (Option.app (fn s => stopped := !stopped + (t - s)) stands; stop := NONE)))
          | "collects" => alone nothing
          | "collected" => alone (fn () => collections := !collections + 1)
          | "spawns" => fiber (fn f => (if Array.sub (spawned, f) then SOME "another fiber has its number" else NONE, fn () => Array.update (spawned, f, true)))
          | "ready" => fiber (fn f => (if Array.sub (places, f) = Ready then SOME "it is ready already" else NONE, now (f, Ready)))
          | "runs" => fiber (fn f => (if Array.sub (places, f) = Ready then NONE else SOME "it was not ready", now (f, On w)))
          | "leaves" => fiber (fn f => if Array.sub (places, f) = Ready then (NONE, nothing)   (* (which it was made before: a turn, a yield) *)
                                       else (runsHere f, now (f, Away)))
          | "ends" => fiber (fn f => (runsHere f, now (f, Away)))
          | "steals" => fiber (fn f =>
              (if Array.sub (places, f) <> Ready then SOME "it was not ready" else if List.drop (about, 1) = [Int.toString w] then SOME "out of its own queue" else NONE, nothing))
          | "hears" => within (fn {by, stands, ...} =>
              (if by <> w orelse not (isSome stands) then SOME "the world does not stand"
               else case about of
                 [k, _] => if small k = w then SOME "for itself" else NONE
               | _ => SOME "not of a worker, and how much", nothing))
          | _ => (if List.exists (fn x => x = name) ["sleeps", "wakes", "submits", "completes"] then NONE else SOME "of no kind", nothing)
        end
      fun wrong ((at, w, name, about), what) = says ("the event " ^ String.concatWith " " (at :: w :: name :: about) ^ ": " ^ what)
      (* Those of one time, which the clock may give to several workers one after
         the other: in an order that can be, each worker's in its own. What lets
         another go on and is no news of it itself, an answer before it is seen,
         goes first where it can be: it makes no other of them impossible *)
      fun together [] = ()
        | together (es as first :: _) =
            let
              fun heads (_, []) = []
                | heads (had, (e as (_, w, _, _)) :: es) = if List.exists (fn v => v = w) had then heads (had, es) else e :: heads (w :: had, es)
              fun without (_, []) = []
                | without (e, d :: ds) = if d = e then ds else d :: without (e, ds)
              val (before', after) = List.partition (fn (_, _, name, _) => name = "stop-answers" orelse name = "leaves") (heads ([], es))
              val next = case List.find (fn e => not (isSome (#1 (event e)))) (before' @ after) of SOME e => e | NONE => first
              val (why, act) = event next
            in Option.app (fn what => wrong (next, what)) why; act (); together (without (next, es)) end
      fun inTime (_, []) = ()
        | inTime (last, es as (e as (at, _, _, _)) :: _) =
            let
              fun split (es as (d as (t, _, _, _)) :: ds) = if t = at then let val (a, b) = split ds in (d :: a, b) end else ([], es)
                | split [] = ([], [])
              val (now, later) = split es
            in
              if number at < last then wrong (e, "earlier than the one before") else ();
              together now; inTime (number at, later)
            end
      fun parsed l = case String.tokens Char.isSpace l of
                       t :: w :: name :: about => SOME (t, w, name, about)
                     | _ => (says ("the event " ^ l ^ ": not of the form"); NONE)
      val () = inTime (0, List.mapPartial parsed (List.filter (fn l => not (String.isPrefix "#" l)) (lines (read file))))
      val told = List.filter (String.isPrefix ("runevm: " ^ Int.toString n ^ " workers: ")) (lines (read err))
      val counted = "runevm: " ^ Int.toString n ^ " workers: " ^ Int.toString (!stops) ^ " stops, " ^ LargeInt.toString (!waited) ^ " ns until all stood, "
                    ^ LargeInt.toString (!most) ^ " ns at most, " ^ LargeInt.toString (!stopped) ^ " ns stopped"
    in
      if isSome (!stop) then says "a stop that does not end" else ();
      if n = 1 orelse told = [counted] then () else says ("the events add up to " ^ counted ^ ", and --stats says " ^ String.concatWith "; " told);
      if !collections = 0 then says "it has no collection" else ()
    end
  (* and it changes nothing that one worker counts, on each engine *)
  fun counts (dir, name, rbc) =
    let
      val () = scratch dir
      fun counted (w, opts) =
        let
          val err = dir ^ "/" ^ w ^ ".err"
          val status = exec {cmd = [fromRoot "bin/runevm", "--count", "--slice=0"] @ opts @ [rbc], dir = SOME dir, stdin = "", stdout = dir ^ "/" ^ w ^ ".out",
                             stderr = err, timeout = 60}
        in (status, List.filter (String.isPrefix "runevm: count: ") (lines (read err))) end
      fun same (w, opts) =
        let val a = counted (w, opts) and b = counted (w ^ "-traced", ["--events", w ^ ".trace"] @ opts)
        in
          if #1 a <> 0 then fail (name, w ^ ": exit " ^ Int.toString (#1 a))
          else if a = b then () else fail (name, w ^ ": with --events " ^ String.concatWith "; " (#2 b) ^ ", and without it " ^ String.concatWith "; " (#2 a))
        end
    in List.app same [("interpreter", ["--jit=off"]), ("tier2", ["--jit=all", "--jit-tier=2"])] end
  fun events (tier, n) =
    let
      val k = "events"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      fun one name =
        case compiled (tier, name, dir, ["--allow-prim", "tests/fibers/" ^ name ^ ".sml"]) of
          NONE => ()
        | SOME rbc =>
            runsOf (tier, n, dir ^ "/" ^ name, rbc, [], "", [("traced", "--stats" :: "--events" :: "trace" :: small, 2)],
                    fn (what, status, out, err) =>
                      (judged (name, fromRoot ("tests/fibers/" ^ name ^ ".expected")) (what, status, out, err);
                       traced (n, fn s => fail (name, what ^ ": " ^ s)) (OS.Path.dir out ^ "/trace", err)))
      fun counting name = Option.app (fn rbc => counts (dir ^ "/" ^ name ^ "-counts", name, rbc)) (compiled (tier, name, dir, ["--allow-prim", "tests/fibers/" ^ name ^ ".sml"]))
    in
      List.app one ["pipes", "sleeps", "sockets", "waits"];
      if tier = "workers" then List.app counting ["cells", "deep", "results"] else ()
    end

  (* A thin slice of an engine's tier, for the level milestone: a program of
     each kind -- waits, stores into shared cells, suspensions, forks -- once,
     with a small nursery *)
  val sliced = ["cells", "parks", "swaps", "claimed", "forkers"]
  fun slice (tier, n) =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-slice"
      val () = scratch dir
      fun each k =
        case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
          SOME rbc => runs (tier, n, dir ^ "/" ^ k, rbc, "", [("small", (if tier = "jit" then ["--jit=all", "--jit-tier=2"] else []) @ small, 1)],
                            judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected")))
        | NONE => ()
    in List.app each sliced end

  (* together.sml with data enough for a minor collection to be worth the
     others' coming, and what --stats says of it: by default some are asked;
     where they are waited for (--gc-share=0) they come and copy; and with
     --gc-workers no more come than that. And the same of its full
     collections, which --gc-stress-full makes *)
  fun together (tier, n) =
    let
      val k = "together"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k ^ "-counts"
      val () = scratch dir
      fun number l = List.mapPartial Int.fromString (String.tokens (not o Char.isDigit) l)
      fun judge (what, status, out, err) =
        (judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected")) (what, status, out, err);
         case List.map number (List.filter (String.isSubstring (if String.isSubstring "full" what then " full collections by the workers: " else " minor collections by the workers: ")) (lines (read err))) of
           [[collections, asked, to, joined, _, asleep, woken, _, _, theirs, bytes, _, _]] =>
             let
               fun need (c, s) = if c then () else fail (k, what ^ ": " ^ s ^ ": " ^ Int.toString collections ^ " collections, others asked to " ^ Int.toString asked
                                                                  ^ " and came to " ^ Int.toString to ^ ", " ^ Int.toString joined ^ " in all, who copied or marked "
                                                                  ^ Int.toString theirs ^ " of " ^ Int.toString bytes ^ " bytes")
               val way = hd (String.fields (fn c => c = #"-") (List.last (String.tokens (fn c => c = #" ") what)))
             in
               need (collections > 4, "few collections");
               need (theirs <= bytes andalso to <= joined andalso to <= asked andalso joined <= to * (n - 1), "it counts wrong");
               need (asleep <= asked * (n - 1) andalso woken <= asked * (n - 1), Int.toString asleep ^ " asleep, " ^ Int.toString woken ^ " woken");
               case way of
                 "asked" => need (asked > 0, "nobody is asked")
               | "awaited" => need (asked = collections andalso to > 0 andalso theirs > 0, "nobody helps")
               | "two" => need (to > 0 andalso joined = to, "not one helps")
               | _ => need (asked = 0 andalso joined = 0, "others are asked")
             end
         | _ => fail (k, what ^ ": it says nothing of them"))
      val small = ["--stats", "--nursery", "262144", "--nursery-max", "0"]
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc => runsOf (tier, n, dir, rbc, ["5000"], "",
                            [("asked", small, 2), ("awaited", "--gc-share=0" :: small, 2), ("two", "--gc-share=0" :: "--gc-workers=2" :: small, 1),
                             ("alone", "--gc-workers=1" :: small, 1),
                             ("awaited-full", "--gc-share=0" :: "--gc-stress" :: "9973" :: "--gc-stress-full" :: small, 2),
                             ("two-full", "--gc-workers=2" :: "--gc-stress" :: "9973" :: "--gc-stress-full" :: small, 1)], judge)
      | NONE => ()
    end

  (* replaced.sml, of whose data most lives and the rest dies old, under
     --gc low-pause: cycles come where nothing but the heap asks for them, they
     end, some of each is marked beside the fibers, and no full collection is
     made but the program's first. And dropped.sml, whose heap hardly fills:
     there it is the memory of the fibers that asks for a cycle, and nothing for
     a full collection *)
  fun paced (tier, n) =
    let
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-paced"
      val () = scratch dir
      fun judge (k, most) (what, status, out, err) =
        let
          val () = judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected")) (what, status, out, err)
          val kinds = List.mapPartial (fn l => case String.tokens Char.isSpace l of
                                                 "#" :: _ => NONE | _ :: kind :: _ => SOME kind | _ => NONE)
                                      (lines (read (OS.Path.dir err ^ "/collections")))
          fun times l = length (List.filter (fn k => List.exists (fn x => x = k) l) kinds)
          val begun = times ["mark-begin"] and ended = times ["mark-end", "mark-all"] and full = times ["full"]
          val beside = List.mapPartial (fn l => if String.isSubstring " bytes marked beside the fibers" l then LargeInt.fromString (String.extract (l, size "runevm: ", NONE)) else NONE)
                                       (lines (read err))
          fun need (c, s) = if c then () else fail (k, what ^ ": " ^ s ^ ": " ^ Int.toString begun ^ " cycles began, " ^ Int.toString ended ^ " ended, "
                                                             ^ String.concatWith " and " (List.map LargeInt.toString beside) ^ " bytes were marked beside the fibers, and "
                                                             ^ Int.toString full ^ " full collections were made")
        in
          need (begun > 0, "no cycle");
          need (ended = begun orelse ended = begun - 1, "one does not end");
          need (most = 0 orelse length beside = 1 andalso List.all (fn b => b > 0) beside, "nobody marks beside the fibers");
          need (full <= most, "full collections")
        end
      val low = ["--gc", "low-pause", "--stats", "--gc-log", "collections"]
      fun runs (k, most, args, ways) =
        case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
          SOME rbc => runsOf (tier, n, dir, rbc, args, "", ways, judge (k, most))
        | NONE => ()
    in
      runs ("replaced", 1, ["8", "64", "10", "300", "2000"], [("paced", low @ small, 2), ("checked", "--gc-verify" :: low @ small, 1)]);
      runs ("dropped", 0, ["40"], [("dropped", low, 2)])
    end

  (* Half of its fibers allocate four times more slowly than the others, and
     yet no more collections come than the nursery asks for: a stop for each
     time that all of it is used, and at most a tenth more *)
  fun skewed (tier, n) =
    let
      val k = "skew"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      val nursery = 1048576 * n   (* (what --nursery says is one worker's) *)
      fun number l = List.mapPartial Int.fromString (String.tokens (not o Char.isDigit) l)
      fun judge (what, status, out, err) =
        (judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected")) (what, status, out, err);
         case List.map number (List.filter (String.isSubstring " bytes allocated, ") (lines (read err))) of
           [collections :: bytes :: _] =>
             if (collections - 1) * (nursery div 1024) <= bytes div 1024 + bytes div 10240 then ()
             else fail (k, what ^ ": " ^ Int.toString collections ^ " collections of a nursery of " ^ Int.toString nursery ^ " bytes for " ^ Int.toString bytes)
         | _ => fail (k, what ^ ": it says nothing of its collections"))
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc => runs (tier, n, dir, rbc, "", [("skewed", ["--stats", "--nursery", "1048576", "--nursery-max", "0"], 2)], judge)
      | NONE => ()
    end

  (* Its fibers bring each of its functions to the threshold at one moment,
     and it is compiled once *)
  fun compiles (tier, n) =
    let
      val k = "compiles"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      fun judge (what, status, out, err) =
        let val said = List.filter (String.isPrefix "runevm: jit: ") (lines (read err))
        in
          judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected")) (what, status, out, err);
          case List.find (String.isSubstring "compiled that had code") said of
            SOME l => fail (k, what ^ ": " ^ l)
          | NONE => if List.exists (fn l => String.isSubstring " functions compiled " l andalso not (String.isPrefix "runevm: jit: 0 of" l)) said then ()
                    else fail (k, what ^ ": nothing is compiled")
        end
      val soon = ["--jit-stats", "--jit-calls=40", "--jit-work=2000"]
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc => runs (tier, n, dir, rbc, "", [("tiered", soon, 3), ("baseline", "--jit=baseline" :: soon, 3), ("once", "--jit-region=once" :: soon, 2)], judge)
      | NONE => ()
    end

  (* Its heap holds one of the two large things that its fibers make *)
  fun limited (tier, n) =
    let
      val k = "room"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc => runs (tier, n, dir, rbc, "", [("limited", ["--heap-limit", "4194304"], 3)], judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected")))
      | NONE => ()
    end

  (* An exception that a fiber does not handle ends the program as on one
     worker, in the same words, whatever a collection moves as it ends *)
  fun uncaught (tier, n) =
    let
      val k = "ends"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      val alone = ref ""
      fun words (what, status, out, err) =
        if status <> 1 orelse read out <> "begins\n" then (fail (k, what ^ ": exit " ^ Int.toString status ^ ", prints " ^ String.toString (read out)); "")
        else read err
      fun same r = if words r = !alone then () else fail (k, #1 r ^ ": is told otherwise than on one worker: " ^ firstNonEmpty (#4 r))
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc =>
          (runsOf (tier, 1, dir ^ "/one", rbc, ["uncaught"], "", [("plain", [], 1)], fn r => alone := words r);
           if String.isSubstring "uncaught exception Lost 7" (!alone) then () else fail (k, "one worker does not say what ended it");
           runsOf (tier, n, dir ^ "/several", rbc, ["uncaught"], "", ("each", ["--gc-stress", "1"], 2) :: onEngine ways tier, same))
      | NONE => ()
    end

  (* A program whose only fiber waits for ever is told so, as on one worker, in
     the same words and with the same exit, before it has spawned another and
     after all others have ended; and so is the child of a fork *)
  fun stuck (tier, n) =
    let
      val k = "alone_waits"
      val dir = run ^ "/workers/" ^ tier ^ "-" ^ Int.toString n ^ "-" ^ k
      val () = scratch dir
      fun words (what, status, out, err) =
        if status = 124 then (fail (k, what ^ ": it does not end"); "")
        else if status <> 2 orelse read out <> "begins\n" then (fail (k, what ^ ": exit " ^ Int.toString status ^ ", prints " ^ String.toString (read out)); "")
        else read err
      val alone = ref ""
      fun same (what, status, out, err) =
        if words (what, status, out, err) = !alone then () else fail (k, what ^ ": is told otherwise than on one worker: " ^ firstNonEmpty err)
      fun waits (when', n, name, times, judge) =
        runsOf (tier, n, dir ^ "/" ^ name, dir ^ "/" ^ k ^ ".rbc", [when'], "",
                (when', [], times) :: (if n = 1 then [] else [(when' ^ "-checked", ["--gc-verify", "--gc-stress", "1"], 1)]), judge)
      fun told (when', times) =
        (waits (when', 1, "one", 1, fn r => alone := words r);
         if String.isSubstring "deadlock: no fiber can run" (!alone) then () else fail (k, when' ^ ": one worker is not told of a deadlock");
         waits (when', n, "several", times, same))
    in
      case compiled (tier, k, dir, ["--allow-prim", "tests/fibers/" ^ k ^ ".sml"]) of
        SOME rbc =>
          (told ("first", 1);
           told ("last", 10);
           told ("bound", 5);
           told ("bounds", 5);
           runs (tier, n, dir, rbc, "", onEngine ways tier, judged (k, fromRoot ("tests/fibers/" ^ k ^ ".expected"))))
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
      case compiled (tier, name, dir, List.map path (#sources (hd rows))) of
        SOME rbc => List.app (fn r => if tier = "workers" orelse #profile r = "smoke" then profile rbc r else ()) rows
      | NONE => ()
    end

  (* ---- the tests *)
  fun job tsan (name, args, vm, cpus) =
    Test.needs ["bin/rune", vm]
      (Test.it name   (* (among args the tier, for the supervisor, which gives a sanitizer's job the address space it reserves) *)
         (if tsan then
            {program = "/bin/sh", args = ["sh", "-c", LangChecks.tsanOptions ^ "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " args],
             env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 3600, cap = 0, cpus = cpus, memory = 2000, pools = [], exclusive = false,
             after = [], judge = LangChecks.tsanJudge failLines}
          else
            {program = fromRoot "bin/rune-test", args = "rune-test" :: args, env = NONE, dir = NONE, stdin = NONE,
             timeout = Time.fromSeconds 3600, cap = 0, cpus = cpus, memory = 1000, pools = [], exclusive = false, after = [],
             judge = failLines}) : Run.command Test.tree)
  (* a tier at n workers. (On Windows without the units of a program and the
     trace of one, whose paths are Linux's; and native code is made of a whole
     program, not of its units) *)
  fun tests (tier, n) =
    let
      fun each what k = job (tier = "tsan") (k, ["workers-" ^ what, tier, Int.toString n, k], vmOf tier, n)
      val windows = tier = "windows"
      val left = if windows then notOnWindows else if String.isPrefix "native" tier then notNative else if tier = "tsan" then notUnderTsan else []
      val programs = List.filter (fn k => not (List.exists (fn x => x = k) left)) (programs @ lazily)
      (* (it has the C library of Linux call it back) *)
      val suites = if windows then List.filter (fn k => k <> "sync-called") librarySuites else librarySuites
    in
      [Test.describe "fibers" (List.map (each "one") programs @ (if windows then [] else [each "events" "events"])
                               @ (if windows orelse String.isPrefix "native" tier then [] else [each "grows" "grows"])
                               @ (if windows then [] else [each "paced" "paced"])
                               @ [each "skewed" "skew", each "together" "together-counts", each "limited" "room", each "stuck" "alone_waits", each "uncaught" "ends"]
                               @ (if tier = "jit" then [each "compiles" "compiles"] else [])),
       Test.describe "lib" (List.map (each "library") suites),
       Test.describe "examples" (List.map (each "example") Concurrent.examples),
       Test.describe "suite" (List.map (each "suite") Fibers.suitePrograms)]
    end
  (* (what a child leaves is not looked for: Fibers.asan) *)
  val asan = List.map (fn k => job false (k, ["workers-one", "asan", "4", k], vmOf "asan", 4)) freed
  fun at tier n = Test.describe (Int.toString n) (tests (tier, n))
  fun thin tier n = Test.tag "check" (job false (tier, ["workers-slice", tier, Int.toString n, "slice"], vmOf tier, n))
  val lists = Test.tag "check" (job false ("listed", ["workers-listed"], "bin/runevm", 1))

  (* the directed tests in C of what workers do under a stop: of the stop,
     each rule by the schedule of the seed that breaks it, and then workers
     that stop one another (tests/runtime/stop_test.c); and of the
     collections that they do together, of the nursery and of the whole heap
     (tests/runtime/collectors_test.c), in both old spaces that programs are
     given, where one ends too with a collector that has no memory *)
  fun directed tsan =
    let
      fun one (name, test, arguments) =
        let val program = "build/" ^ test ^ (if tsan then "-tsan" else "")
        in
          Test.needs [program]
            (Test.it name {program = "/bin/sh",
                           args = ["sh", "-c", (if tsan then LangChecks.tsanOptions else "")
                                               ^ String.concatWith " " ("exec \"$RUNE_TEST_ROOT\"/" ^ program :: arguments)],
                           env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 600, cap = 0, cpus = 4, memory = if tsan then 1000 else 100,
                           pools = [], exclusive = false, after = [],
                           judge = if tsan then LangChecks.tsanJudge failLines else failLines} : Run.command Test.tree)
        end
    in
      [one ("stop", "stop_test", []),
       Test.describe "collectors"
         [one ("copies", "collectors_test", []), one ("segregated", "collectors_test", ["segfit"]), one ("cycle", "collectors_test", ["cycle"]), one ("beside", "collectors_test", ["beside"]), one ("asked", "collectors_test", ["asked"]), one ("early", "collectors_test", ["early"]), one ("no-memory-helper", "collectors_test", ["helper"]),
          one ("no-memory-stopper", "collectors_test", ["stopper"]), one ("no-memory-full-helper", "collectors_test", ["full-helper"]),
          one ("no-memory-full-stopper", "collectors_test", ["full-stopper"]), one ("no-memory-segregated", "collectors_test", ["segfit", "full-helper"])]]
    end

  fun command ["workers-listed"] = SOME listed
    | command [what, tier, n, k] =
        (case (what, Int.fromString n) of
           ("workers-one", SOME n) => SOME (fn () => one (tier, n) k)
         | ("workers-slice", SOME n) => SOME (fn () => slice (tier, n))
         | ("workers-grows", SOME n) => SOME (fn () => grows (tier, n))
         | ("workers-events", SOME n) => SOME (fn () => events (tier, n))
         | ("workers-skewed", SOME n) => SOME (fn () => skewed (tier, n))
         | ("workers-together", SOME n) => SOME (fn () => together (tier, n))
         | ("workers-paced", SOME n) => SOME (fn () => paced (tier, n))
         | ("workers-compiles", SOME n) => SOME (fn () => compiles (tier, n))
         | ("workers-limited", SOME n) => SOME (fn () => limited (tier, n))
         | ("workers-stuck", SOME n) => SOME (fn () => stuck (tier, n))
         | ("workers-uncaught", SOME n) => SOME (fn () => uncaught (tier, n))
         | ("workers-library", SOME n) => SOME (fn () => library (tier, n) k)
         | ("workers-example", SOME n) => SOME (fn () => example (tier, n) k)
         | ("workers-suite", SOME n) => SOME (fn () => suite (tier, n) k)
         | _ => NONE)
    | command _ = NONE
end
