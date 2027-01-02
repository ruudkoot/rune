(* Fibers (docs/runtime.md, Fibers; docs/plans/concurrent-runtime, M7), and
   the suspensions they evaluate and wait for (docs/ir.md, Suspensions; M10): the
   programs of tests/fibers over the primitives (--allow-prim), each a job
   `fibers/NAME`, which prints a line FAIL for what it finds.

   Each program is compiled to the register bytecode at -O0, -O1 and -O2,
   with the lint, and each build runs on runevm in every way that the
   kernels of suspensions run (Thunks.registerWays: interpreted, in every
   mode of the JIT, checked, under the collectors' stresses, on the VM whose
   collector sets the header's bits and on the census VM) and in each of
   `collections` interpreted, at tier 1, at tier 2 and under the
   invalidations of --jit-stress. Every run prints the program's
   `.expected`, and every run of a build counts the same instructions,
   bytes and objects. They run under --slice=0 (docs/runtime.md, Turns), where
   fibers switch at the places where they give way and at no other: their
   figures, or their counts, are of that order. `monitor` is what a clock
   does beside, which is what a program has by default, and
   concurrency/tsan/fibers the same under the thread sanitizer (`tsan`).

   The programs of `waiting` (M11) wait for what comes from outside -- times,
   pipes, children, sockets -- so what a run counts depends on when that
   comes and is not compared. They run in every way at -O1 and in every
   engine at the other levels and, on each engine, with each backend of
   operations that wait that the system gives (--io=NAME). `interrupts`, which takes seconds for each run, runs in
   `modes` alone, and `io` holds --io and RUNEVM_IO to what they say. `looks`,
   which times how long it computes, runs where turns end by a count and by
   the clock, with each backend. `behind` waits for nothing but itself to
   read, and `lines` for a file on the disk, so that one schedule is what each
   has in every engine, and they are of `slices` too, those of native code
   as well; but they are over Posix
   and OS, which count at their start what the system has. Those of `disks`
   run at -O1 with each backend on each engine, where turns end by the clock;
   and that no turn hangs on a disk under the fixed schedule is fixedreads's,
   of `slices` alone.

   `native/NAME` is a program in native code (docs/native.md, Fibers), at
   each level and with half of its functions left to the JIT: as it is, and at
   each of `slices`, which count native code's polls, under every collection,
   which has to change nothing that a run prints or counts; and by the clock.

   Beside that: `ends`, the ways a program with fibers is over, in native
   code too, as `first` is; `engines`, what the primitives do on the VM that
   runs no fibers, the stack VM; `images`, that an image holds one fiber with what is its
   own, restored by the program itself and by `runevm --restore`, that a
   program of more saves none, and that one whose fiber somebody wrote over
   is refused (`damaged`); `deep` with a
   recursion of a million calls, on a stack given a limit too; `first`, a
   suspension that the program evaluates before its first spawn, with what
   becomes of those that wait for it, and a ring of fibers that wait for
   each other; `linked`, a program that grows by the unit with its first
   suspensions, linked.sml loaded before linked_lazy.sml. `slices/NAME` is
   the oracle `jit` for programs with fibers (docs/testing.md, Fibers): the
   program under the deterministic schedule at each of `slices`, where every
   mode of the JIT has to print, count and switch as the interpreter does;
   and those of `ordered`, `behind` and `lines`, which print what holds in
   every order, print it there too. `turns` is these at the shortest slices under every
   collection. `on/MACHINE` is the programs, or `engines`, on the VMs of other
   machines.

   The benchmark suite's programs with fibers (examples/benchmarks/README.md,
   Concurrent programs), which are over the structures Fiber and Atomic, are
   each a job `fibers/suite/NAME`: compiled at -O1 and -O2, a build prints on
   each of the three profiles what the form without fibers prints, and counts
   the same in every mode of the JIT and in small heaps; and on the smallest
   profile under the collectors' stresses. So it does at each of `slices`, on
   the two smaller profiles (`suiteTurns`). And so do its builds of native
   code (`nativeSuite`). *)
structure Fibers =
struct
  open Sh

  val ordered = ["thunkorder", "graph", "lazygraph", "rings", "lazyrings", "lazyagain", "abandoned", "numbers", "caught", "handed"]
  val programs = ["basic", "channel", "stacks", "slips", "cycle", "results", "deep", "dead", "rounding", "parked", "waits", "cells",
                  "thunks", "selectors", "lazy", "held", "thunkdead", "cafs", "both", "cuts", "cutwaits", "errnos", "shows", "readers"] @ ordered
  (* of these a fiber is busy until the others are done: on Windows, where a
     fiber waits for the write of each print, for as long as that takes, so
     that what they count there is the clock's *)
  val busy = ["rings", "lazyrings"]
  val everywhere = ["sleeps", "asks", "lookups", "pipes", "child", "sockets", "receives", "behind", "lines", "inside"]   (* on Windows as well *)
  (* An interrupt of these ends a call of a helper's by a signal, which qemu does
     not send: there the helper is left in the call. leftlocks shows what that
     is on this machine, and begins itself again for it *)
  val cut = ["cutcalls", "leftlocks", "terminals"]
  val waiting = cut @ "children" :: "namedpipes" :: "filelocks" :: "helpers" :: "sendfiles" :: "forks" :: "forkers" :: "heirs" :: "unbegun" :: "outside" :: "early" :: "alone" :: "streams" :: "cutfiles" :: "leavings" :: "endings" :: "exitcut" :: "endcut" :: "behind_end" :: "shared" :: "polls" :: "pins" :: "locks" :: "ready" :: "longer" :: "bound" :: everywhere
  (* What waits for a disk: by the clock, since under the fixed schedule that is
     done in place, and one build, since each run takes the disk's time *)
  val disks = ["wholereads", "diskreads", "syncs"]
  val sent = List.filter (fn k => not (List.exists (fn c => c = k) cut))
  fun source k = "tests/fibers/" ^ k ^ ".sml"
  fun fail (k, what) = say ("FAIL fibers." ^ k ^ ": " ^ what ^ "\n")

  val builds = [("O0", ["-O0"]), ("O1", []), ("O2", ["-O2"])]
  (* the collections: a small nursery and heap; a minor one, a full one, a
     step of a cycle at every allocation; the compaction; and the copier
     alone, without a nursery *)
  val collections =
    [("small", ["--heap-size", "65536", "--nursery", "8192"]),
     ("minor", ["--gc-stress", "1"]),
     ("full", ["--gc-stress", "2", "--gc-stress-full"]),
     ("copy", ["--nursery", "0", "--old-space", "copy", "--gc-stress", "2"]),
     ("compact", ["--gc-compact", "--gc-stress", "5"]),
     ("cycles", ["--gc", "low-pause", "--gc-stress", "1", "--gc-stress-cycles"]),
     ("low", ["--gc", "low-pause", "--heap-size", "65536", "--nursery", "8192"])]
  (* n times as many allocations to a collection of the stress *)
  fun fewer n ("--gc-stress" :: k :: rest) = "--gc-stress" :: Int.toString (n * valOf (Int.fromString k)) :: fewer n rest
    | fewer n (x :: rest) = x :: fewer n rest
    | fewer _ [] = []
  val engines = [("off", ["--jit=off"]), ("one", ["--jit=all"]), ("two", ["--jit=all", "--jit-tier=2"]),
                 ("stress", ["--jit=baseline", "--jit-calls=1", "--jit-work=1", "--jit-stress=5"])]
  (* no turn ends but where a fiber says so (above) *)
  val calm = "--slice=0"
  val ways =
    List.map (fn (w, vm, opts) => (w, vm, calm :: opts))
    (Thunks.registerWays
    @ List.concat (List.map (fn (c, copts) => List.map (fn (e, eopts) => (c ^ "-" ^ e, "bin/runevm", "--gc-verify" :: copts @ eopts)) engines)
                            collections))

  fun compileTo made env (k, dir, (b, opts)) =
    let
      val rbc = dir ^ "/" ^ made b
      val err = dir ^ "/" ^ b ^ ".cerr"
      val status = execEnv env {cmd = ["bin/rune", "--allow-prim", "--lint"] @ opts @ [source k, "-o", rbc], dir = NONE,
                         stdin = "", stdout = err, stderr = err, timeout = 600}
    in
      if status = 0 then SOME rbc else (fail (k, b ^ " does not compile: " ^ firstLine err); NONE)
    end
  val compileIn = compileTo (fn b => b ^ ".rbc")
  val compile = compileIn (fn e => e)

  fun checkWith file k b (w, (code, out, err)) =
    let val expected = fromRoot ("tests/fibers/" ^ file)
    in
      if code <> 0 then fail (k, b ^ " " ^ w ^ ": exit " ^ Int.toString code ^ ": " ^ firstNonEmpty err)
      else if not (same (out, expected)) then fail (k, b ^ " " ^ w ^ ": prints otherwise: " ^ difference (expected, out))
      else ()
    end

  fun check k = checkWith (k ^ ".expected") k

  (* k in every one of ways, its files in the directory where *)
  fun inWays (ways, whence) k =
    let
      val dir = run ^ "/fibers/" ^ whence
      val () = scratch dir
      fun build (b, opts) =
        case compile (k, dir, (b, opts)) of
          NONE => ()
        | SOME rbc =>
            let
              val runs = List.map (fn (w, vm, opts) => (w, Thunks.runIn (dir, b ^ "-" ^ w, vm, opts, rbc, []))) ways
              val () = List.app (check k b) runs
              val counts = List.map (fn (w, (_, _, err)) => (w, countOf err)) runs
            in
              case counts of
                (w0, c0) :: rest =>
                  List.app (fn (w, c) => if c = c0 then () else fail (k, b ^ ": counts " ^ c0 ^ " " ^ w0 ^ ", " ^ c ^ " " ^ w)) rest
              | [] => ()
            end
    in List.app build builds end
  fun ordinary k = inWays (ways, k) k

  (* the deterministic schedule (runevm --slice): without preemption, and
     the slices that every program with fibers is held to (D60) *)
  val slices = [2, 3, 7, 50, 1000, 100000]
  fun sliced n = "--slice=" ^ Int.toString n

  (* k at every slice in every mode of the oracle `jit`: what a run prints,
     its counts and its switches are the interpreter's. at: the slices; args:
     more of it than its .expected has; holds: what each prints, where that
     is the same in every order *)
  fun inSlices (k, at, args, holds) =
    let
      val dir = run ^ "/fibers/slices-" ^ k
      val () = scratch dir
      fun build (b, opts) =
        case compile (k, dir, (b, opts)) of
          NONE => ()
        | SOME rbc =>
            let
              fun one n =
                let
                  fun once (w, jit, _) =
                    let val (code, out, err) = Thunks.runIn (dir, b ^ "-" ^ Int.toString n ^ "-" ^ w, "bin/runevm", sliced n :: jit, rbc, args)
                    in (w, (code, read out, read err)) end
                  val runs = List.map once Oracles.jitModes
                  fun say (w, what) = fail (k, b ^ " " ^ sliced n ^ " " ^ w ^ ": " ^ what)
                  val (w0, (c0, o0, e0)) = hd runs
                in
                  (case holds of
                     SOME s => if c0 = 0 andalso o0 = s then () else say (w0, "exit " ^ Int.toString c0 ^ ", prints " ^ String.toString o0 ^ ": " ^ String.toString e0)
                   | NONE => if c0 <> 0 orelse String.isSubstring "runevm: fibers: " e0 then () else say (w0, "does not say what its fibers did: " ^ String.toString e0));
                  List.app (fn (w, (c, o', e)) =>
                              if c <> c0 then say (w, "exit " ^ Int.toString c ^ ", and " ^ Int.toString c0 ^ " " ^ w0 ^ ": " ^ String.toString e)
                              else if o' <> o0 then say (w, "prints " ^ String.toString o' ^ ", and " ^ String.toString o0 ^ " " ^ w0)
                              else if e <> e0 then say (w, "says " ^ String.toString e ^ ", and " ^ String.toString e0 ^ " " ^ w0)
                              else ()) (tl runs)
                end
            in List.app one at end
    in List.app build (List.filter (fn (b, _) => b <> "O0") builds) end
  fun sliceOne k =
    let val expected = read (fromRoot ("tests/fibers/" ^ k ^ ".expected"))
    in
      if k = "results" then inSlices (k, 0 :: slices, ["200"], SOME "results in globals: 7200 checks, 0 wrong\n")
      else if k = "spins" orelse k = "callbacks" then inSlices (k, slices, [], SOME expected)   (* which never end without *)
      else inSlices (k, 0 :: slices, [], if List.exists (fn x => x = k) ("errnos" :: "behind" :: "lines" :: ordered) then SOME expected else NONE)
    end

  (* where the schedule is the least like a program's own: a turn at every
     poll and at every second or third, every engine as it is and with a
     cycle at every allocation, the interpreter with the other collections
     too; those of native code's own rules with a seventh of the stress *)
  fun turns () =
    let
      fun way (s, c, copts) (e, eopts) = (s ^ "-" ^ c ^ "-" ^ e, "bin/runevm", "--gc-verify" :: ("--slice=" ^ s) :: copts @ eopts)
      fun each (s, collections) =
        List.map (way (s, "plain", [])) engines
        @ List.concat (List.map (fn (c, copts) => List.map (way (s, c, copts)) (if c = "cycles" then engines else [("off", ["--jit=off"])])) collections)
      fun one k =
        let val stress = if k = "numbers" orelse k = "caught" then List.map (fn (c, copts) => (c, fewer 7 copts)) collections else collections
        in List.app (fn s => inWays (each (s, stress), "turns-" ^ s ^ "-" ^ k) k) ["2", "3"] end
    in List.app one ordered end

  (* one run that ends in a way of its own: its status, what it prints, and
     what its messages say, in their order *)
  fun ending (k, dir, w, vm, opts, rbc, args, status, printed, messages) =
    let
      val (code, out, err) = Thunks.runIn (dir, w, vm, opts, rbc, args)
      fun inOrder ([], _) = NONE
        | inOrder (m :: ms, s) =
            let val (_, rest) = Substring.position m s
            in if Substring.isEmpty rest then SOME m else inOrder (ms, Substring.triml (size m) rest) end
    in
      if code <> status then fail (k, w ^ ": exit " ^ Int.toString code ^ " where " ^ Int.toString status ^ " is wanted: " ^ firstNonEmpty err)
      else if read out <> printed then fail (k, w ^ ": prints " ^ String.toString (read out))
      else case inOrder (messages, Substring.full (read err)) of
             SOME m => fail (k, w ^ ": its messages do not say " ^ m ^ ": " ^ String.toString (read err))
           | NONE => ()
    end

  fun calmly l = List.map (fn (w, opts) => (w, calm :: opts)) l
  val modes =
    calmly (engines @ [("deopt", ["--jit=all", "--jit-tier=2", "--deopt-stress=1"]), ("verify", ["--gc-verify", "--gc-stress", "1"]),
                       ("low", ["--gc", "low-pause", "--gc-stress", "1", "--gc-stress-cycles"])])

  (* native code (docs/native.md, Fibers): a program compiled by rune --native
     at each level, and at -O1 with every other function left to the JIT, the
     one half and the other, whose fibers park in frames of both *)
  val nativeBuilds =
    [("N0", fn e => e, ["-O0"]), ("N1", fn e => e, []), ("N2", fn e => e, ["-O2"]),
     ("N1-odd", setEnv ("RUNE_NATIVE_ONLY", "odd"), []), ("N1-even", setEnv ("RUNE_NATIVE_ONLY", "even"), [])]
  val nativeModes =
    List.map (fn (w, opts) => (w, "--native" :: calm :: opts))
      [("native", []), ("native-verify", ["--gc-verify", "--gc-stress", "1"]), ("native-low", ["--gc", "low-pause", "--gc-stress", "1", "--gc-stress-cycles"])]
  (* a run's counts but the instructions: native code counts none, and
     what the others run of a program may differ by a collection's *)
  fun counted e =
    let
      fun line l =
        case String.fields (fn c => c = #",") l of
          first :: rest => if String.isPrefix "runevm: count: " first then String.concatWith "," rest else l
        | [] => l
    in String.concatWith "\n" (List.map line (String.fields (fn c => c = #"\n") e)) end
  (* each build of program k in dir, with the modes it runs in *)
  fun compiled (k, dir) =
    List.mapPartial (fn b => Option.map (fn rbc => (#1 b, rbc, modes)) (compile (k, dir, b))) builds
    @ List.mapPartial (fn (b, env, opts) => Option.map (fn rbc => (b, rbc, nativeModes)) (compileIn env (k, dir, (b, "--native" :: opts)))) nativeBuilds

  (* a program whose counts are not compared: at -O1 in the ways given, at
     the other levels in every engine. What waits is the runtime's, and is
     the same whatever the compiler made *)
  fun waits (k, ways) =
    let
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
    in
      List.app (fn b =>
                  case compile (k, dir, b) of
                    SOME rbc => List.app (fn (w, vm, opts) => check k (#1 b) (w, Thunks.runIn (dir, #1 b ^ "-" ^ w, vm, opts, rbc, [])))
                                         (if #1 b = "O1" then ways else List.map (fn (w, opts) => (w, "bin/runevm", opts)) (calmly engines))
                  | NONE => ()) builds
    end

  (* a run of cmd: its status, and what it writes *)
  fun run' (dir, name, cmd) =
    let
      val out = dir ^ "/" ^ name ^ ".out" and err = dir ^ "/" ^ name ^ ".err"
      val code = exec {cmd = cmd, dir = NONE, stdin = "", stdout = out, stderr = err, timeout = 120}
    in (code, read out, read err) end
  val vm = fromRoot "bin/runevm"
  (* the backends this system gives, by their names; a VM that refuses one says so and starts nothing *)
  fun backends dir =
    List.filter (fn b => #1 (run' (dir, "has-" ^ b, [vm, "--io=" ^ b, fromRoot "bin/rune.rbc", "--version"])) = 0) ["uring", "epoll"]

  (* --io, RUNEVM_IO and the default: what the program says it has, and what a
     name does that this system has not, or refuses *)
  fun io () =
    let
      val k = "backend"
      val dir = run ^ "/fibers/io"
      val () = scratch dir
      val filter = fromRoot "build/io_test"
      fun env vars = "/usr/bin/env" :: vars
      fun one rbc (name, cmd, status, printed, messages) =
        let val (code, out, err) = run' (dir, name, cmd @ [rbc])
        in
          if code <> status then fail ("io", name ^ ": exit " ^ Int.toString code ^ " where " ^ Int.toString status ^ " is wanted: " ^ err)
          else if not (List.exists (fn p => p = out) printed) then fail ("io", name ^ ": prints " ^ String.toString out)
          else List.app (fn m => if String.isSubstring m err then () else fail ("io", name ^ ": does not say " ^ m ^ ": " ^ err)) messages
        end
    in
      case compile (k, dir, ("O1", [])) of
        NONE => ()
      | SOME rbc =>
          let
            val rings = List.exists (fn b => b = "uring") (backends dir)
            fun says b = [b ^ ", and it slept\n"]
            val names = "this system has uring and epoll"
          in
            List.app (one rbc)
              ([("default", env ["-u", "RUNEVM_IO", vm], 0, if rings then says "uring" else says "epoll", []),
                ("epoll", [vm, "--io=epoll"], 0, says "epoll", []),
                ("epoll-stats", [vm, "--io=epoll", "--stats"], 0, says "epoll", ["operations that wait: epoll"]),
                ("variable", env ["RUNEVM_IO=epoll", vm], 0, says "epoll", []),
                ("option-first", env ["RUNEVM_IO=nosuch", vm, "--io=epoll"], 0, says "epoll", []),
                ("unknown", [vm, "--io=nosuch"], 2, [""], ["--io=nosuch: " ^ names]),
                ("empty", [vm, "--io="], 2, [""], ["--io=: " ^ names]),
                ("another-system's", [vm, "--io=port"], 2, [""], ["--io=port: " ^ names]),
                ("unknown-variable", env ["RUNEVM_IO=nosuch", vm], 2, [""], ["RUNEVM_IO=nosuch: " ^ names]),
                (* a system that refuses the ring: only the default takes another *)
                ("refused-default", [filter, "--ringless", vm], 0, says "epoll", []),
                ("refused", [filter, "--ringless", vm, "--io=uring"], 2, [""], ["--io=uring: not to be had here: "]),
                ("refused-variable", env ["RUNEVM_IO=uring", filter, "--ringless", vm], 2, [""], ["RUNEVM_IO=uring: not to be had here: "]),
                ("refused-epoll", [filter, "--ringless", vm, "--io=epoll"], 0, says "epoll", [])]
               @ (if rings then [("uring", [vm, "--io=uring"], 0, says "uring", []), ("uring-variable", env ["RUNEVM_IO=uring", vm], 0, says "uring", [])]
                  else []))
          end;
      (* a native executable: RUNEVM_OPTIONS alone *)
      let
        val exe = dir ^ "/native" and err = dir ^ "/native.cerr"
        val status = exec {cmd = ["bin/rune", "--allow-prim", "--native", source k, "-o", exe], dir = NONE, stdin = "", stdout = err, stderr = err,
                           timeout = 600}
        fun native (name, vars, status, printed, messages) =
          one exe (name, env vars, status, printed, messages)
      in
        if status <> 0 then fail ("io", "the native executable: " ^ firstLine err)
        else List.app native
               [("native", ["RUNEVM_OPTIONS=--io=epoll", "RUNEVM_IO=nosuch"], 0, ["epoll, and it slept\n"], []),
                ("native-unknown", ["RUNEVM_OPTIONS=--io=nosuch"], 2, [""], ["--io=nosuch: this system has uring and epoll"])]
      end
    end

  fun ends () =
    let
      val k = "ends"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
      val cases =
        [("return", 0, "begins\nruns\nreturns\n", []),
         ("exit", 0, "begins\nexits\n", []),
         ("atexit", 0, "begins\nreturns\na fiber of the exit's\nat the exit\n", []),
         ("once", 1, "begins\nanother exits\nan action\nthe first returns\nthe third exits\nits end\n", []),
         ("nested", 1, "begins\nan action exits\nthe first action\n", []),
         ("uncaught", 1, "begins\n", ["uncaught exception Lost", "fails"]),
         ("caught", 0, "begins\nlost 7\n", []),
         ("cut", 1, "begins\n", ["uncaught exception Lost", "wait", "<fiber start>"]),
         ("interrupt", 128 + 2, "begins\n", []),
         ("first", 2, "begins\n", ["deadlock: no fiber can run", "wait"]),
         ("spawned", 2, "begins\n", ["deadlock: no fiber can run", "wait"]),
         ("ended", 2, "begins\nover\n", ["deadlock: no fiber can run", "wait"])]
    in
      List.app (fn (b, rbc, modes) =>
                  List.app (fn (w, opts) =>
                              List.app (fn (what, status, printed, messages) =>
                                          ending (k, dir, b ^ "-" ^ w ^ "-" ^ what, "bin/runevm", opts, rbc, [what], status, printed, messages))
                                       cases)
                           modes)
               (compiled (k, dir))
    end

  fun first () =
    let
      val k = "first"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
      val cases =
        [("evaluates", [], 0, "evaluates: 10, 9 10; later: 9 10\n", []),
         ("raises", ["raises"], 0, "evaluates: Boom 3, raised Loop raised Loop; later: raised Loop raised Loop\n", []),
         ("left", ["left"], 0, "left: Boom 1, raised Loop; later: raised Loop\n", []),
         ("ring", ["ring"], 0, "raised Loop\nraised Loop\na ring: 1 fibers; later: raised Loop\n", [])]
    in
      List.app (fn (b, rbc, modes) =>
                  List.app (fn (w, opts) =>
                              List.app (fn (what, args, status, printed, messages) =>
                                          ending (k, dir, b ^ "-" ^ w ^ "-" ^ what, "bin/runevm", opts, rbc, args, status, printed, messages))
                                       cases)
                           modes)
               (compiled ("thunkfirst", dir))
    end

  (* the units of two files, loaded one after another by
     tests/units/load.sml: the code compiled before the second is there is
     for a program without suspensions. And loaded by the same in native
     code, which is made for fibers since it can take in what spawns them: the
     units' own code is the JIT's *)
  fun linked () =
    let
      val k = "linked"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
      fun make (what, args) =
        let val err = dir ^ "/" ^ what ^ ".cerr"
        in
          exec {cmd = ["bin/rune", "--allow-prim", "--lint"] @ args @ ["-o", dir ^ "/" ^ what ^ ".rbc"], dir = NONE,
                stdin = "", stdout = err, stderr = err, timeout = 600} = 0
          orelse (fail (k, what ^ " does not compile: " ^ firstLine err); false)
        end
      val printed = read (fromRoot "tests/fibers/linked.expected")
      fun units b = List.map fromRoot (lines (read (dir ^ "/" ^ b ^ ".units/units")))
    in
      if make ("load", ["tests/units/load.sml"]) andalso make ("load-native", ["--native", "tests/units/load.sml"]) then
        List.app (fn (b, opts) =>
                    if make (b, ["--units", "--no-cache", "--emit-units", dir ^ "/" ^ b ^ ".units"] @ opts @ [source k, "tests/fibers/linked_lazy.sml"]) then
                      List.app (fn (load, modes) =>
                                  List.app (fn (w, vopts) => ending (k, dir, b ^ "-" ^ w, "bin/runevm", vopts, dir ^ load, units b, 0, printed, [])) modes)
                               [("/load.rbc", modes), ("/load-native.rbc", nativeModes)]
                    else ())
                 builds
      else ()
    end

  (* the VM that runs no fibers *)
  fun engineless () =
    let
      val k = "engines"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
      val printed = read (fromRoot "tests/fibers/engines.expected")
      fun one (b, vm, opts) =
        case compile (k, dir, b) of
          SOME rbc =>
            (ending (k, dir, #1 b ^ "-alone", vm, opts, rbc, [], 0, printed, []);
             ending (k, dir, #1 b ^ "-waits", vm, opts, rbc, ["waits"], 2, printed, ["deadlock: no fiber can run"]))
        | NONE => ()
    in
      List.app one [(("S0", ["--target=stack", "-O0"]), "bin/runevm-stack", []), (("S2", ["--target=stack", "-O2"]), "bin/runevm-stack", [])]
    end

  (* an image whose fiber somebody wrote over: what it is known by, the wait
     it has begun, the value that was given to that and what is to be done at
     its end, which lie on either side of the number that the program keeps
     as the fiber's own, each a tag and eight bytes *)
  fun damaged () =
    let
      val k = "damaged"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
      fun at opts = exec {cmd = [vm] @ opts, dir = SOME dir, stdin = "", stdout = dir ^ "/stdout", stderr = dir ^ "/stderr", timeout = 60}
      fun bytes (0, _) = "" | bytes (i, n) = str (Char.chr (n mod 256)) ^ bytes (i - 1, n div 256)
    in
      case compile (k, dir, ("O1", [])) of
        NONE => ()
      | SOME rbc =>
          if at [rbc] <> 0 orelse read (dir ^ "/stdout") <> "saved\n" then fail (k, "no image: " ^ firstNonEmpty (dir ^ "/stderr"))
          else
            let
              val image = CachePlant.binary (dir ^ "/damaged.img")
              val (before', rest) = Substring.position (bytes (8, 2 * 987654321 + 1)) (Substring.full image)
              val own = Substring.size before' - 1
              fun part (p, n) = String.substring (image, own + 9 * p, n)
              val object = ~1 and local' = 0 and wait = 1 and value = 2 and ends = 3
              (* nine bytes from byte i on *)
              fun writtenAt (name, i, new) =
                let val file = "written-" ^ name ^ ".img"
                in CachePlant.writeBinary (dir ^ "/" ^ file) (String.substring (image, 0, i) ^ new ^ String.extract (image, i + 9, NONE)); file end
              fun refusedFile why (name, file) =
                let val code = at ["--restore", file]
                in
                  if code = 2 andalso read (dir ^ "/stdout") = "" andalso String.isSubstring why (read (dir ^ "/stderr")) then ()
                  else fail (k, name ^ ": exit " ^ Int.toString code ^ ", prints " ^ String.toString (read (dir ^ "/stdout")) ^ ": " ^ firstNonEmpty (dir ^ "/stderr"))
                end
              fun refused why (name, p, new) = refusedFile why (name, writtenAt (name, own + 9 * p, new))
              (* where the mark at the image's end begins, which it begins with too *)
              val mark =
                let val last = String.size image - 64
                in last + Substring.size (#1 (Substring.position "runevm image" (Substring.extract (image, last, NONE)))) end
              val nowhere = String.implode (List.tabulate (8, fn _ => #"\255"))
            in
              if Substring.isEmpty rest then fail (k, "the fiber's own value is not in the image")
              else
                (if at ["--restore", "damaged.img"] = 0 andalso read (dir ^ "/stdout") = "restored, true, given\n" then ()
                 else fail (k, "the image as it was written: " ^ firstNonEmpty (dir ^ "/stderr"));
                 List.app (refused "a bad fiber in the image")
                   [("object-string", object, part (value, 9)), ("object-number", object, part (local', 9)), ("object-nothing", object, part (value, 1) ^ nowhere),
                    ("object-of-none", object, part (wait, 9)), ("wait-string", wait, part (value, 9)), ("wait-number", wait, part (local', 9)),
                    ("wait-nothing", wait, part (value, 1) ^ nowhere), ("ends-string", ends, part (value, 9))];
                 refused "the heap of the image is not sound" ("object-outside", object, part (value, 1) ^ bytes (8, 1000000008));
                 (* what an uncaught exception leaves to be run: the last value, before the mark that an image begins and ends with *)
                 refusedFile "a bad function in the image" ("uncaught-string", writtenAt ("uncaught-string", mark - 9, part (value, 9))))
            end
    end

  fun images () =
    let
      val k = "images"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
    in
      List.app
        (fn b =>
           case compile (k, dir, b) of
             NONE => ()
           | SOME rbc =>
               List.app (fn (w, opts) =>
                           let
                             val name = #1 b ^ "-" ^ w
                             fun again (n, status, printed) =
                               let
                                 val d = dir ^ "/run-" ^ name
                                 val out = d ^ "/stdout-" ^ Int.toString n and err = d ^ "/stderr-" ^ Int.toString n
                                 val code = exec {cmd = [vm] @ opts @ ["--restore", "fibers-" ^ Int.toString n ^ ".img"], dir = SOME d, stdin = "",
                                                  stdout = out, stderr = err, timeout = 900}
                               in
                                 if code = status andalso read out = printed then ()
                                 else fail (k, name ^ ": image " ^ Int.toString n ^ ": exit " ^ Int.toString code ^ ", prints " ^ String.toString (read out) ^ ": " ^ firstNonEmpty err)
                               end
                           in
                             ending (k, dir, name, "bin/runevm", opts, rbc, [], 0, read (fromRoot "tests/fibers/images.expected"), []);
                             List.app again
                               [(1, 0, "  restored: true, its own, given, its interrupt masked there, one more there, an alarm false\n"),
                                (2, 0, "  restored: a new one says 2, and is the other: false\n"),
                                (3, 0, "  restored: it raises Loop\n  another there has nothing\n  once it is evaluated, 5 and 5\n"),
                                (4, 128 + 2, ""),
                                (5, 0, "  restored: caught\n")]
                           end)
                        (modes @ [("slices", ["--slice=7"]), ("clock", [])]))
        builds;
      damaged ()
    end

  (* a recursion of a million calls, whose stack of tens of megabytes grows
     by copying; and one that no stack holds, under a limit *)
  fun deep () =
    let
      val () = ordinary "deep"
      val dir = run ^ "/fibers/deep/long"
      val () = scratch dir
    in
      case compile ("deep", dir, ("O1", [])) of
        SOME rbc =>
          List.app (fn (w, opts) =>
                      (ending ("deep", dir, w, "bin/runevm", opts, rbc, ["1000000"], 0, read (fromRoot "tests/fibers/deep.expected"), []);
                       ending ("deep", dir, w ^ "-limit", "bin/runevm", ["--stack-size", "4194304"] @ opts, rbc, ["1000000"], 2, "",
                               ["stack overflow: the stack would exceed 4194304 bytes"])))
                   (calmly engines)
      | NONE => ()
    end

  (* what a clock does (runtime/monitor.c): programs that hold in every
     order, with a turn ended every tenth of a millisecond, every one and
     after the quantum that there is where nothing is said. Where that is
     never, those of `turning` are not over in two seconds, as they are in
     some milliseconds anywhere else. A program that prints what goes by the
     order has, in NAME.clock, what it prints in every one with the argument
     "clock" *)
  val turning = ["spins", "naps", "callbacks"]
  val anywhere = turning @ ["results", "cells", "selectors", "thunkdead", "cafs", "errnos", "asks", "forks"] @ ordered
  val quanta = [("short", ["--quantum=100"]), ("one", ["--quantum=1000"]), ("own", [])]
  fun clocked k = if exists (fromRoot ("tests/fibers/" ^ k ^ ".clock")) then (k ^ ".clock", ["clock"]) else (k ^ ".expected", [])
  fun monitor () =
    let
      val dir = run ^ "/fibers/monitor"
      val () = scratch dir
      fun each k =
        let val (file, args) = clocked k in
        List.app (fn (b, opts) =>
                    case compile (k, dir, (k ^ "-" ^ b, opts)) of
                      NONE => ()
                    | SOME rbc =>
                        (List.app (fn (q, qopts) =>
                                     List.app (fn (w, wopts) => checkWith file k (b ^ " " ^ q) (w, Thunks.runIn (dir, k ^ "-" ^ b ^ "-" ^ q ^ "-" ^ w, "bin/runevm", qopts @ wopts, rbc, args)))
                                              (engines @ [("verify", ["--gc-verify", "--gc-stress", "3", "--jit=all", "--jit-tier=2"]),
                                                          ("low", ["--gc", "low-pause", "--gc-stress", "3", "--gc-stress-cycles"])]))
                                  quanta;
                         if not (List.exists (fn t => t = k) turning) then ()
                         else List.app (fn (w, opts) =>
                                          let
                                            val d = dir ^ "/never-" ^ b ^ "-" ^ w
                                            val () = scratch d
                                            val code = exec {cmd = [vm] @ opts @ [rbc], dir = NONE, stdin = "", stdout = d ^ "/stdout", stderr = d ^ "/stderr", timeout = 2}
                                          in if code = 0 then fail (k, b ^ " " ^ w ^ ": its turns end by themselves") else () end)
                                       [("quantum", ["--quantum=0"]), ("slice", [calm])]))
                 (tl builds)
        end
      (* an alarm in the child of a fork, which has a monitor for that alone *)
      val k = "childalarm"
    in
      List.app each anywhere;
      case compile (k, dir, (k, [])) of
        NONE => ()
      | SOME rbc => List.app (fn (w, wopts) => check k "own" (w, Thunks.runIn (dir, k ^ "-" ^ w, "bin/runevm", wopts, rbc, []))) engines
    end

  (* what a turn that a poll ends looks at first, whose calls fail *)
  fun looks () =
    let
      val k = "looks"
      val dir = run ^ "/fibers/" ^ k
      val () = scratch dir
      fun each b =
        case compile (k, dir, b) of
          NONE => ()
        | SOME rbc =>
            List.app (fn io =>
                        List.app (fn (s, sopts) =>
                                    List.app (fn (w, wopts) =>
                                                let val name = #1 b ^ "-" ^ io ^ "-" ^ s ^ "-" ^ w
                                                in check k (#1 b ^ " " ^ io ^ " " ^ s) (w, Thunks.runIn (dir, name, "bin/runevm", ("--io=" ^ io) :: sopts @ wopts, rbc, [])) end)
                                             engines)
                                 (List.map (fn n => (Int.toString n, [sliced n])) [2, 7, 50] @ quanta))
                     (backends dir)
    in List.app each (tl builds) end

  (* where native code runs. Here and on AArch64, whose VM is this machine's
     or qemu's, it is an image beside the bytecode, which the VM runs; on
     Windows an executable, on Windows' disk, that has its options from its
     environment. `target` is what `rune` is asked for; `made` names what it
     makes; `ran` runs that in the directory dir with stdin in and gives its
     status *)
  type place = {target : string, made : string -> string,
                ran : {dir : string, opts : string list, prog : string, args : string list, stdin : string} -> int}
  fun onVM (target, vm) : place =
    {target = target, made = fn b => b ^ ".rbc",
     ran = fn {dir, opts, prog, args, stdin} =>
             exec {cmd = [fromRoot vm, "--native"] @ opts @ ["--count", prog] @ args, dir = SOME dir, stdin = stdin,
                   stdout = dir ^ "/stdout", stderr = dir ^ "/stderr", timeout = 900}}
  val here = onVM ("--native", "bin/runevm")
  fun onWindows () : place =
    let
      val stages = WindowsDir.directory () ^ "/fibers/native"
      val at = setEnv ("WSLENV", "RUNEVM_OPTIONS:RUNEVM_NAME:" ^ env ("WSLENV", "")) o setEnv ("RUNEVM_NAME", "prog.rbc")
    in
      {target = "--native=x86_64-windows", made = fn b => b ^ ".exe",
       ran = fn {dir, opts, prog, args, stdin} =>
               let
                 (* (the run's own number, or two runs of the tests have one place) *)
                 val stage = stages ^ "/" ^ SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
                 val () = mkdirs stage
                 val exe = stage ^ "/" ^ OS.Path.file prog
                 val () = MatrixLoad.copy (prog, exe)
                 val () = Posix.FileSys.chmod (exe, Posix.FileSys.S.flags [Posix.FileSys.S.irwxu]) handle OS.SysErr _ => ()
                 val status = WindowsDir.reached ("fibers/" ^ OS.Path.file dir) (dir ^ "/stdout", dir ^ "/stderr") (fn () =>
                   execEnv (at o setEnv ("RUNEVM_OPTIONS", String.concatWith " " (opts @ ["--count"])))
                           {cmd = exe :: args, dir = SOME stage, stdin = stdin, stdout = dir ^ "/stdout", stderr = dir ^ "/stderr", timeout = 900})
               in rmTree stage; status end}
    end
  fun placed "aarch64-native" = onVM ("--native=aarch64-linux", "bin/runevm-aarch64")
    | placed "windows-native" = onWindows ()
    | placed m = raise Fail ("no machine " ^ m)

  (* native code: each build of a program runs with no turn but a fiber's own
     and at each of `slices`, which native code counts in its polls: under
     every collection a run prints, allocates and switches the same. Then with
     turns that a clock ends. Those of `waiting` have turns of the clock's
     alone, as they have in the other engines (monitor), but for `behind` and
     `lines`, which are held to what they print; and `naps` sleeps, so
     that how often it switches is the machine's. On another machine it is
     the builds at -O1 alone, whole and by halves, at fewer slices. *)
  val nativePrograms = programs @ turning @ waiting @ ["interrupts"]
  fun nativelyAt {name, place : place, builds, slices, rarer} k =
    let
      val dir = run ^ "/fibers/" ^ name ^ "-" ^ k
      val () = scratch dir
      val expected = read (fromRoot ("tests/fibers/" ^ k ^ ".expected"))
      val (inEvery, clock) = let val (file, args) = clocked k in (read (fromRoot ("tests/fibers/" ^ file)), args) end
      fun member l = List.exists (fn x => x = k) l
      (* on Windows not how often it switched: a fiber does so for the write
         of a print that is not over at once *)
      fun held e =
        if name <> "windows-native" then counted e
        else String.concatWith "\n" (List.filter (not o String.isPrefix "runevm: fibers: ") (String.fields (fn c => c = #"\n") (counted e)))
      val outside = member (waiting @ ["interrupts"])   (* (what a run counts is not its own) *)
      val itself = member ["behind", "lines"]
      (* every collector with the heap checked, and as many allocations to a
         collection of the stress as `collections` says, times n: what it says
         at -O1, more at the other levels and in the halves, the most at -O0,
         which allocates the most, and where a clock ends the turns; more
         again for those that wait, which do so for longer the longer they
         take, and many more for those of `turning`, which compute for as long
         as their turns are, and for forkers, whose fibers do for as long as its
         children take; and `rarer` times that where the machine is another,
         which qemu may be *)
      fun alone n =
        let val n = if member ("forkers" :: turning) then 997 else if outside then 3 * n else n
        in List.map (fn (c, opts) => (c, "--gc-verify" :: fewer (rarer * n) opts)) collections end
      fun build (b, env, opts) =
        let val part = String.size b > 2   (* (a half of its functions is native) *)
        in
        if k = "cafs" andalso b = "N0" then ()
        else
        case compileTo (#made place) env (k, dir, (b, #target place :: opts)) of
          NONE => ()
        | SOME prog =>
            let
              fun runs args (w, opts) =
                let val d = dir ^ "/run-" ^ b ^ "-" ^ w
                    val () = scratch d
                    val code = #ran place {dir = d, opts = opts, prog = prog, args = args, stdin = ""}
                in (w, (code, read (d ^ "/stdout"), read (d ^ "/stderr"))) end
              val once = runs []
              fun say (w, what) = fail (k, b ^ " " ^ w ^ ": " ^ what)
              fun printsAs text (w, (code, out, err)) =
                if code <> 0 then say (w, "exit " ^ Int.toString code ^ ": " ^ String.toString err)
                else if out <> text then say (w, "prints " ^ String.toString out)
                else ()
              val prints = printsAs expected
              fun alike [] = ()
                | alike ((w0, (c0, o0, e0)) :: rest) =
                    List.app (fn (w, (c, o', e)) =>
                                if c <> c0 then say (w, "exit " ^ Int.toString c ^ ", and " ^ Int.toString c0 ^ " " ^ w0 ^ ": " ^ String.toString e)
                                else if o' <> o0 then say (w, "prints " ^ String.toString o' ^ ", and " ^ String.toString o0 ^ " " ^ w0)
                                else if held e <> held e0 then say (w, "says " ^ String.toString e ^ ", and " ^ String.toString e0 ^ " " ^ w0)
                                else ()) rest
              (* every collection where turns are shortest and where there are
                 none, a small heap elsewhere *)
              fun at n = List.map (fn (c, copts) => once (Int.toString n ^ "-" ^ c, sliced n :: copts))
                                  (("plain", []) :: (let val ways = alone (if b = "N1" then 1 else if b = "N0" then 11 else 5)
                                                     in if n = 0 orelse n = 2 orelse n = 7 then ways else [hd ways] end))
              fun turned n =
                let val runs = at n
                in
                  if n = 0 orelse member (ordered @ turning @ ["errnos", "cells", "selectors", "thunkdead", "cuts", "cutwaits", "parked", "cycle", "deep"]) orelse itself
                  then List.app prints runs else ();
                  if outside orelse k = "naps" orelse name = "windows-native" andalso member busy then () else alike runs
                end
            in
              if member turning then () else turned 0;
              if outside andalso not itself then () else List.app turned (if part then [2, 7] else slices);
              if not (member anywhere) then ()
              else List.app (fn (q, qopts) => List.app (fn (w, opts) => printsAs inEvery (runs clock (q ^ "-" ^ w, qopts @ opts)))
                                                       (("plain", []) :: (if outside orelse part then [] else alone 11))) quanta
            end
        end
    in List.app build builds end
  val natively = nativelyAt {name = "native", place = here, builds = nativeBuilds, slices = slices, rarer = 1}
  fun nativelyOn m =
    nativelyAt {name = m, place = placed m, builds = List.filter (fn (b, _, _) => String.isPrefix "N1" b) nativeBuilds, slices = [2, 7, 50],
                rarer = 7}

  (* how much of a program runs without native code (NativeLeft): made at the
     default level and run once by itself, a turn ending at every third poll,
     so that it counts the same each time, and never for one of `programs` that
     is not of `anywhere`, which may count on no turn to end by itself. Not of
     one that wants arguments, or more programs than itself, or that ends in an
     error, nor of one that says what the VM is to be given, which the oracle
     aot makes native and runs *)
  val leftPrograms =
    List.filter (fn k => not (List.exists (fn o' => o' = k) ["damaged", "ends", "images", "linked_lazy", "worlds"]
                              orelse List.exists (fn src => src = source k) Oracles.fiberSrcs))
                (List.map basename (glob ("tests/fibers", ".sml")))
  fun leftCommand k = ["bin/rune", "--allow-prim", "--native", source k]
  fun leftTurns k =
    let fun among l = List.exists (fn x => x = k) l
    in [if among programs andalso not (among anywhere) then calm else sliced 3] end
  fun left k =
    let
      val dir = run ^ "/native-left/fibers." ^ k
      val () = scratch dir
      fun f x = dir ^ "/" ^ x
      fun bad what = say ("FAIL native-left.fibers." ^ k ^ ": " ^ what ^ "\n")
    in
      if not (NativeLeft.compilingTo (leftCommand k @ ["-o", f "prog.rbc"], f "cerr"))
      then bad ("does not compile: " ^ NativeLeft.firstOwn (f "cerr"))
      else
        let val code = exec {cmd = [vm, "--native"] @ leftTurns k @ NativeLeft.running @ ["prog.rbc"], dir = SOME dir, stdin = "", stdout = f "out", stderr = f "err", timeout = 300}
        in
          if code <> 0 then bad ("exit " ^ Int.toString code ^ ": " ^ firstNonEmpty (f "err"))
          else case NativeLeft.wrong {program = "fibers/" ^ k, level = "O1", compile = read (f "cerr"), run = SOME (read (f "err")), stale = true} of
                 NONE => ()
               | SOME why => bad why
        end
    end

  (* the suite's programs: the rows of its catalogue that carry the tag *)
  val catalogue = List.filter BenchCatalog.fibers (BenchCatalog.load (fromRoot "examples/benchmarks/manifest.tsv"))
  val suitePrograms = List.map #name (List.filter (fn r => #profile r = "smoke") catalogue)
  val suiteWays =
    ("default", []) :: engines
    @ [("small", ["--gc-verify", "--heap-size", "65536", "--nursery", "8192"]),
       ("small2", ["--gc-verify", "--heap-size", "65536", "--nursery", "8192", "--jit=all", "--jit-tier=2"]),
       ("low", ["--gc", "low-pause", "--heap-size", "65536", "--nursery", "8192"]),
       ("low2", ["--gc", "low-pause", "--heap-size", "65536", "--nursery", "8192", "--jit=all", "--jit-tier=2"])]
  (* a prime number of allocations between two collections, so that they do
     not keep step with a program's rounds *)
  val suiteStresses =
    List.concat (List.map (fn (e, eopts) =>
      [("minor-" ^ e, "--gc-stress" :: "7" :: eopts),
       ("full-" ^ e, "--gc-stress" :: "997" :: "--gc-stress-full" :: eopts),
       ("compact-" ^ e, "--gc-compact" :: "--gc-stress" :: "211" :: eopts),
       ("cycles-" ^ e, "--gc" :: "low-pause" :: "--gc-stress" :: "7" :: "--gc-stress-cycles" :: eopts)])
      [("off", ["--jit=off"]), ("two", ["--jit=all", "--jit-tier=2"])])
  (* how each profile is run at each slice: the smallest in every engine and
     under collections that fall in the middle of turns, the normal one, on
     which a program has its own numbers of fibers and rounds, interpreted and
     compiled *)
  fun suiteTurns "smoke" = engines @ List.filter (fn (w, _) => w <> "full-off" andalso w <> "compact-off") suiteStresses
    | suiteTurns "normal" = [("off", ["--jit=off"]), ("two", ["--jit=all", "--jit-tier=2"])]
    | suiteTurns _ = []
  (* the same of native code, which has one engine: its ways, its stresses, its turns *)
  fun natives l = List.mapPartial (fn (w, opts) => if String.isSuffix "-off" w orelse not (List.exists (String.isPrefix "--jit") opts)
                                                   then SOME (w, List.filter (fn x => x <> "--jit=off") opts) else NONE) l
  fun nativeSuite place =
    {ways = natives suiteWays, stresses = natives suiteStresses, said = counted, place = SOME place, slices = slices,
     turns = fn "smoke" => natives (("plain", []) :: suiteStresses) | "normal" => natives [("plain", [])] | _ => []}
  fun suiteIn (whence, builds) name =
    let
      val dir = run ^ "/fibers/" ^ whence ^ "-" ^ name
      val () = scratch dir
      val rows = List.filter (fn r => #name r = name) catalogue
      fun path file = "examples/benchmarks/" ^ file
      fun build (b, env, opts, {ways, stresses, turns, said, place, slices}) =
        let
          val prog = dir ^ "/" ^ (case place of SOME (p : place) => #made p b | NONE => b ^ ".rbc")
          val err = dir ^ "/" ^ b ^ ".cerr"
          val status = execEnv env {cmd = ["bin/rune", "--lint"] @ (case place of SOME p => [#target p] | NONE => []) @ opts
                                          @ List.map path (#sources (hd rows)) @ ["-o", prog], dir = NONE,
                                    stdin = "", stdout = err, stderr = err, timeout = 600}
          fun profile (r : BenchCatalog.entry) =
            let
              val input = dir ^ "/" ^ #profile r ^ ".in"
              val expected = read (fromRoot (path (#expected r)))
              val () = write (input, name ^ "\n" ^ String.concatWith " " (#args r) ^ "\n" ^ expected)
              val wanted = "RESULT " ^ expected ^ "PASS " ^ name ^ "\nSUMMARY 1 checks, 0 failed\n"
              fun once' (n, slice) (w, opts) =
                let
                  val what = b ^ " " ^ #profile r ^ " " ^ n ^ " " ^ w
                  val d = dir ^ "/run-" ^ b ^ "-" ^ #profile r ^ "-" ^ n ^ "-" ^ w
                  val () = scratch d
                  val code =
                    case place of
                      SOME p => #ran p {dir = d, opts = slice @ opts, prog = prog, args = [], stdin = input}
                    | NONE => exec {cmd = [vm] @ slice @ opts @ ["--count", prog], dir = SOME d, stdin = input,
                                    stdout = d ^ "/stdout", stderr = d ^ "/stderr", timeout = 900}
                in
                  if code <> 0 then fail (name, what ^ ": exit " ^ Int.toString code ^ ": " ^ firstNonEmpty (d ^ "/stderr"))
                  else if read (d ^ "/stdout") <> wanted then fail (name, what ^ ": prints " ^ String.toString (read (d ^ "/stdout")))
                  else ();
                  (what, read (d ^ "/stderr"))
                end
              fun once n = once' (Int.toString n, [sliced n])
              (* standard error is the counts and the switches, after what is
                 of the schedule, which no engine and no collection moves *)
              fun alike (n, ways) =
                case List.map (once n) ways of
                  (w0, e0) :: rest =>
                    List.app (fn (w, e) => if said e = said e0 then ()
                                           else fail (name, w ^ ": says " ^ String.toString e ^ ", and " ^ w0 ^ " " ^ String.toString e0)) rest
                | [] => ()
            in
              alike (0, if #profile r = "smoke" then ways @ stresses else ways);
              (* by a clock: right as well, and counted otherwise each time *)
              List.app (fn (q, qopts) => List.app (fn (w, opts) => ignore (once' (q, qopts) (w, opts))) (turns (#profile r))) quanta;
              List.app (fn n => alike (n, turns (#profile r))) slices
            end
        in if status = 0 then List.app profile rows else fail (name, b ^ " does not compile: " ^ firstLine err) end
    in List.app build builds end
  val suite =
    let val vms = {ways = suiteWays, stresses = suiteStresses, turns = suiteTurns, said = fn e => e, place = NONE, slices = slices}
        fun same e = e
    in suiteIn ("suite", [("O1", same, [], vms), ("O2", same, ["-O2"], vms),
                          ("N1", same, [], nativeSuite here), ("N2", same, ["-O2"], nativeSuite here)]) end
  (* its native code on another machine: every argument line, at fewer slices,
     and the smallest under the collectors' stresses. On Windows the output is
     a pipe, for which the fiber that prints waits: how far the others get
     meanwhile, of a program that ends without them (sieve-fibers), is the
     machine's, so that what a run counts is not held. (With its output in a
     file there, twelve runs count the same; into the pipe they had six
     counts.) *)
  fun suiteOn m =
    let val {ways, stresses, said, place, turns, ...} = nativeSuite (placed m)
        val said = if m = "windows-native" then (fn _ => "") else said
        fun some l = List.filter (fn (w, _) => List.exists (fn x => x = w) ["default", "small", "plain", "minor-off", "cycles-off"]) l
    in suiteIn (m ^ "-suite", [("N1", fn e => e, [], {ways = some ways, stresses = some stresses, said = said, place = place,
                                                      turns = some o turns, slices = [2, 7, 50]}),
                               ("N1-odd", setEnv ("RUNE_NATIVE_ONLY", "odd"), [],
                                {ways = some ways, stresses = some stresses, said = said, place = place, turns = fn _ => [], slices = []})]) end

  fun one k =
    if List.exists (fn w => w = k) waiting then
      let
        val dir = run ^ "/fibers/" ^ k ^ "-has"
        val () = scratch dir
      in
        (* (the other fibers of forkers compute for as long as its children take) *)
        waits (k, (if k = "forkers" then List.map (fn (w, vm, opts) => (w, vm, fewer 997 opts)) ways else ways)
                  @ (if k <> "forks" then []
                          (* where the system has no fork the child is an image's *)
                          else List.map (fn (e, opts) => ("emulated-" ^ e, "bin/runevm", "--emulate-fork" :: opts)) modes)
                  @ List.concat (List.map (fn b => List.map (fn (e, opts) => (b ^ "-" ^ e, "bin/runevm", ("--io=" ^ b) :: opts)) (calmly engines)) (backends dir)))
      end
    else if List.exists (fn d => d = k) disks then
      let
        val dir = run ^ "/fibers/" ^ k
        val () = scratch dir
        fun on rbc b = List.app (fn (e, opts) => check k "O1" (b ^ "-" ^ e, Thunks.runIn (dir, b ^ "-" ^ e, "bin/runevm", ("--io=" ^ b) :: opts, rbc, []))) engines
      in Option.app (fn rbc => List.app (on rbc) (backends dir)) (compile (k, dir, ("O1", []))) end
    else case k of "interrupts" => waits (k, List.map (fn (w, opts) => (w, "bin/runevm", opts)) modes) | "io" => io () | "ends" => ends () | "first" => first () | "linked" => linked () | "turns" => turns () | "monitor" => monitor () | "engines" => engineless () | "images" => images () | "looks" => looks () | "deep" => deep () | _ => ordinary k

  (* on the VM of another machine, from a build at -O2: one that runs fibers
     runs every program, interpreted and in the JIT, and counts what runevm
     here counts, and those named that wait, whose counts are not compared;
     one that runs none says what `engines` says. A VM for Windows runs on
     Windows' disk (WindowsDir). *)
  datatype machine = Runs of string list | Refuses of string list
  val machines =
    [("aarch64", ("bin/runevm-aarch64", Runs (sent waiting @ ["interrupts"]))), ("32", ("bin/runevm32", Refuses [])), ("ppc64", ("bin/runevm-ppc64", Refuses [])),
     ("stack-ppc64", ("bin/runevm-stack-ppc64", Refuses ["--target=stack"])),
     ("windows", ("bin/runevm.exe", Runs everywhere)), ("windows-32", ("bin/runevm32.exe", Refuses [])),
     ("windows-stack", ("bin/runevm-stack.exe", Refuses ["--target=stack"]))]
  fun elsewhere m =
    let
      val (vm, runs) = case List.find (fn (n, _) => n = m) machines of SOME (_, r) => r | NONE => raise Fail ("no machine " ^ m)
      val dir = run ^ "/fibers/on-" ^ m
      val () = scratch dir
      val windows = String.isSuffix ".exe" vm
      val stage = if windows then WindowsDir.directory () ^ "/fibers/" ^ m else dir
      val () = if windows then (rmTree stage; mkdirs stage) else ()
      val program = if windows then WindowsDir.program (WindowsDir.directory ()) (fromRoot vm) else fromRoot vm
      val plain = String.translate (fn #"\r" => "" | c => str c)
      (* a run's status, output and messages, the count its last. Where it is
         compared an IntInf is SML's, here and there: whether GMP does it is
         each VM's *)
      val counted = ["--intinf=sml"]
      fun go (name, opts, rbc, args) =
        let
          val stdout = dir ^ "/" ^ name ^ ".out" and stderr = dir ^ "/" ^ name ^ ".err"
          fun start () = exec {cmd = [program] @ opts @ ["--count", OS.Path.file rbc] @ args, dir = SOME stage, stdin = "",
                               stdout = stdout, stderr = stderr, timeout = 1500}
          val status = if windows then WindowsDir.reached (m ^ "/" ^ name) (stdout, stderr) start else start ()
        in (status, plain (read stdout), stderr) end
      fun build (k, opts) =
        let val d = dir ^ "/" ^ k
            val () = mkdirs d
        in
          Option.map (fn rbc => let val there = stage ^ "/" ^ k ^ ".rbc" in MatrixLoad.copy (rbc, there); there end) (compile (k, d, ("O2", "-O2" :: opts)))
        end
      val stresses = [("minor", ["--gc-verify", "--gc-stress", "1", "--jit=all", "--jit-tier=2"]),
                      ("full", ["--gc-verify", "--gc-stress", "2", "--gc-stress-full", "--jit=all"])]
      fun whole (counts, ways) k =
        case build (k, []) of
          NONE => ()
        | SOME rbc =>
            let
              val printed = read (fromRoot ("tests/fibers/" ^ k ^ ".expected"))
              (* what the counts are held to, and whose it is: this machine's
                 VM's, but on Windows, where a fiber waits for the write of
                 each print, some steps more than here, the first way's *)
              val first = ref (if counts andalso not windows
                               then SOME ("here", countOf (#3 (Thunks.runIn (dir ^ "/" ^ k, "here", "bin/runevm", calm :: "--jit=off" :: counted, dir ^ "/" ^ k ^ "/O2.rbc", []))))
                               else NONE)
              val counts = counts andalso not (windows andalso List.exists (fn b => b = k) busy)
            in
              List.app (fn (w, opts) =>
                          let val (status, out, err) = go (k ^ "-" ^ w, if counts then counted @ opts else opts, rbc, [])
                          in
                            if status <> 0 then fail (k, m ^ " " ^ w ^ ": exit " ^ Int.toString status ^ ": " ^ firstNonEmpty err)
                            else if out <> printed then fail (k, m ^ " " ^ w ^ ": prints otherwise: " ^ String.toString out)
                            else if not counts then ()
                            else
                              case !first of
                                NONE => first := SOME (w, plain (countOf err))
                              | SOME (w0, count) =>
                                  if plain (countOf err) = count then ()
                                  else fail (k, m ^ " " ^ w ^ ": counts " ^ countOf err ^ ", and " ^ w0 ^ " " ^ count)
                          end)
                       ways
            end
      fun none opts =
        case build ("engines", opts) of
          NONE => ()
        | SOME rbc =>
            let
              val printed = read (fromRoot "tests/fibers/engines.expected")
              fun ends (w, args, wanted, says) =
                let val (status, out, err) = go ("engines-" ^ w, [], rbc, args)
                in
                  if status = wanted andalso out = printed andalso String.isSubstring says (read err) then ()
                  else fail ("engines", m ^ " " ^ w ^ ": exit " ^ Int.toString status ^ ", prints " ^ String.toString out ^ ": " ^ firstNonEmpty err)
                end
            in ends ("alone", [], 0, ""); ends ("waits", ["waits"], 2, "deadlock: no fiber can run") end
    in
      case runs of
        (* (lazyagain calls C where the VM has the foreign functions, and counts more there) *)
        Runs outside => (List.app (fn k => whole (k <> "lazyagain", calmly (engines @ stresses)) k) programs; List.app (whole (false, calmly engines)) outside;
                         List.app (whole (false, engines)) ["spins", "thunkorder"])   (* and by the clock *)
      | Refuses opts => none opts
    end

  fun command ["fibers-one", k] = SOME (fn () => one k)
    | command ["fibers-slices", k] = SOME (fn () => sliceOne k)
    | command ["fibers-native", k] = SOME (fn () => natively k)
    | command ["fibers-native", "--on", m, k] = SOME (fn () => nativelyOn m k)
    | command ["fibers-left", k] = SOME (fn () => left k)
    | command ["fibers-suite", name] = SOME (fn () => suite name)
    | command ["fibers-suite", "--on", m, name] = SOME (fn () => suiteOn m name)
    | command ["fibers-on", m] = SOME (fn () => elsewhere m)
    | command _ = NONE

  (* the monitor and the worker under the thread sanitizer (Concurrency.tsan
     holds these): no word between them that is not written and read as one
     that threads share *)
  fun tsan () =
    Test.describe "fibers" (List.map (fn k =>
      Test.needs ["bin/rune", "bin/runevm-tsan"]
        (Test.it k {program = "/bin/sh",
                    args = ["sh", "-c", LangChecks.tsanOptions
                      ^ "d=$PWD; cd \"$RUNE_TEST_ROOT\" && bin/rune --allow-prim " ^ source k ^ " -o \"$d/" ^ k ^ ".rbc\" || exit 1; "
                      ^ "for o in --jit=off \"--jit=all --jit-tier=2\"; do for q in 100 10000; do "
                      ^ "bin/runevm-tsan --quantum=$q $o \"$d/" ^ k ^ ".rbc\" | cmp - tests/fibers/" ^ k ^ ".expected "
                      ^ "|| echo \"FAIL fibers." ^ k ^ ": prints otherwise at $q $o\"; done; done"],
                    env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 1800, cap = 0, cpus = 2, memory = 1000,
                    pools = [], exclusive = false, after = [], judge = LangChecks.tsanJudge failLines} : Run.command Test.tree))
      ["spins", "graph", "naps"])

  (* the runtime's C under the address sanitizer, interpreted and at tier 2:
     what is read after it is freed, and what is never freed. The child of a
     fork leaves its parent's helpers what they wait at (io_fork_child), so
     of the programs that fork no leak is looked for *)
  fun asan k =
    Test.needs ["bin/rune", "bin/runevm-asan"]
      (Test.it k {program = "/bin/sh",
                  args = ["sh", "-c",
                    (if List.exists (fn x => x = k) ["children", "forks", "leavings"] then "ASAN_OPTIONS=detect_leaks=0; export ASAN_OPTIONS; " else "")
                    ^ "d=$PWD; cd \"$RUNE_TEST_ROOT\" && bin/rune --allow-prim " ^ source k ^ " -o \"$d/" ^ k ^ ".rbc\" || exit 1; "
                    ^ "for o in --jit=off \"--jit=all --jit-tier=2\"; do "
                    ^ "bin/runevm-asan " ^ (if List.exists (fn d => d = k) disks then "" else calm ^ " ") ^ "$o \"$d/" ^ k ^ ".rbc\" > \"$d/out\" 2> \"$d/err\"; "
                    ^ "cmp \"$d/out\" tests/fibers/" ^ k ^ ".expected || echo \"FAIL fibers." ^ k ^ ": prints otherwise with $o\"; "
                    ^ "if grep Sanitizer \"$d/err\"; then echo \"FAIL fibers." ^ k ^ ": the sanitizer reports with $o\"; cat \"$d/err\" >&2; fi; done"],
                  env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 1800, cap = 0, cpus = 1, memory = 1000,
                  pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree)

  (* native code on another machine: each program that runs there, and each of the suite *)
  fun nativeOn (m, needs, tools, programs) =
    let fun job (n, args) = Test.requires tools (Test.needs needs (Oracles.job (n, args, [], 1, 1000, 3600)))
    in Test.describe m
         (List.map (fn k => job (k, ["fibers-native", "--on", m, k])) programs
          @ [Test.describe "suite" (List.map (fn name => job (name, ["fibers-suite", "--on", m, name])) suitePrograms)])
    end

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
  fun on (m, tools) =
    let val vm = #1 (#2 (valOf (List.find (fn (n, _) => n = m) machines)))
    in Test.requires tools (Test.needs [vm] (Oracles.job (m, ["fibers-on", m], [], 1, 1000, 3600))) end
  val leftTree =
    tagged ["check", "test-register-native", "component:native", "component:runtime"]
      (Test.requires ["native-host"]
         (Test.describe "native-left" (List.map (fn k => Oracles.job ("fibers." ^ k, ["fibers-left", k], [], 1, 1000, 900)) leftPrograms)))
  val tree =
    tagged ["component:runtime", "component:runtime/register", "component:runtime/jit", "component:runtime/gc"]
      (Test.describe "fibers"
        [tagged ["check", "test-register", "test-register-jit"]
           (Test.describe ""
              (List.map (fn k => Oracles.job (k, ["fibers-one", k], [], 1, 1000, 3600)) (programs @ waiting @ disks @ ["ends", "engines", "images", "first", "linked", "turns", "monitor", "looks", "interrupts"])
               @ [Test.describe "slices" (List.map (fn k => Oracles.job (k, ["fibers-slices", k], [], 1, 1000, 3600)) ("spins" :: "callbacks" :: "behind" :: "lines" :: "fixedreads" :: programs))]
               @ [tagged ["test-register-native", "component:native"]
                    (Test.requires ["native-host"]
                       (Test.describe "native" (List.map (fn k => Oracles.job (k, ["fibers-native", k], [], 1, 1000, 3600)) nativePrograms)))]
               @ [Test.needs ["build/io_test", "build/librunevm.a", "build/native-link.txt"] (Oracles.job ("io", ["fibers-one", "io"], [], 1, 1000, 3600)),
                  Test.tag "component:perf"
                    (Test.describe "suite" (List.map (fn name => Oracles.job (name, ["fibers-suite", name], [], 1, 1000, 3600)) suitePrograms))])),
         tagged ["vm", "nightly", "test-register-asan"] (Test.describe "asan" (List.map asan (programs @ waiting @ disks))),
         tagged ["vm", "nightly", "portability", "test-portability"]
           (Test.describe "on" (List.map on [("aarch64", ["qemu"]), ("32", []), ("ppc64", ["qemu"]), ("stack-ppc64", ["qemu"])]
                                @ [nativeOn ("aarch64-native", ["bin/runevm-aarch64"], ["qemu"], sent nativePrograms)])),
         tagged ["vm", "nightly", "windows", "test-windows", "component:windows"]
           (Test.describe "on" (List.map on [("windows", ["windows"]), ("windows-32", ["windows"]), ("windows-stack", ["windows"])]
                                @ [nativeOn ("windows-native", ["build/x86_64-windows/librunevm.a", "build/x86_64-windows/native-link.txt"], ["windows"],
                                             programs @ turning @ everywhere)]))])
end
