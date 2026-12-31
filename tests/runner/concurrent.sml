(* The libraries of lib/concurrent under many schedules (docs/testing.md,
   Tests of the concurrent runtime).

   `lib/concurrent/...` runs each of their suites once, as any library's: by
   the clock, on the default VM. What a suite says is to hold in every order
   that its fibers may run in, and `concurrent/PART/NAME` is that suite at -O0,
   -O1 and -O2 at each of `slices` (docs/runtime.md, Turns), from one where a
   turn ends at almost every call to one where fibers run till they wait, in
   every engine; at -O2 at each of `resonant` too; under collections in the
   middle of turns; and by clocks. So it is in native code at -O1, whose slices
   count polls (docs/native.md, Fibers). One
   that says when something is to come (the names `Time`) runs with each
   backend of operations that wait beside, and one that asks for more than the
   heap may hold (it names `--heap-limit`) under such a limit. It prints the
   same each time, but for a test that a suite leaves out at -O0 and says so
   (sync/caught).

   `concurrent/waiting` counts what a fiber does that waits for a lock whose
   holder lost its turn (tests/lib/concurrent/waiting.sml), and
   `concurrent/handlers` sees that a handler comes to its mask though an
   interrupt waits (tests/lib/concurrent/handlers.sml).

   `concurrent/examples/NAME` is a program of examples/concurrent, which has to
   print examples/concurrent/NAME.expected in every one of these orders, on
   each backend, and `concurrent/on/windows/NAME` the same on Windows.
   `concurrent/examples/stop/NAME` stops a server among them by Ctrl-C with a
   client in the middle of a connection. *)
structure Concurrent =
struct
  open Sh

  fun fail (k, what) = say ("FAIL concurrent." ^ k ^ ": " ^ what ^ "\n")
  val folder = "tests/lib/concurrent"
  (* PART/NAME *)
  val suites =
    List.concat (List.map (fn part => List.map (fn s => part ^ "/" ^ basename s) (glob (folder ^ "/" ^ part, ".sml")))
                          (List.filter (fn d => isDir (folder ^ "/" ^ d)) (sort (entries folder))))
    handle _ => []

  val slices = [0, 2, 3, 7, 50, 1000]
  (* about as long as what a fiber does under a lock: one whose turns all end
     there keeps the lock from everybody else, as a scope did that was
     interrupted at each turn (scope/interrupted) *)
  val resonant = List.tabulate (12, fn i => 40 + i)
  fun sliced n = "--slice=" ^ Int.toString n
  val engines = [("off", ["--jit=off"]), ("two", ["--jit=all", "--jit-tier=2"]),
                 ("stress", ["--jit=baseline", "--jit-calls=1", "--jit-work=1", "--jit-stress=5"])]
  (* a collection at every allocation; the heap checked at every hundredth;
     a step of a cycle that marks at every third *)
  val collections =
    [("minor", ["--gc-stress", "1", "--jit=off"]), ("verify", ["--gc-verify", "--gc-stress", "101", "--jit=all", "--jit-tier=2"]),
     ("cycles", ["--gc", "low-pause", "--gc-stress", "3", "--gc-stress-cycles", "--jit=all", "--jit-tier=2"])]
  (* less than such a suite asks for, and more than it needs *)
  val limited = ["--heap-limit", "6500000"]
  val clocks = [("short", ["--quantum=100"]), ("own", [])]
  fun across (l, r) = List.concat (List.map (fn (a, x) => List.map (fn (b, y) => (a ^ "-" ^ b, x @ y)) r) l)
  fun at ns = List.map (fn n => (Int.toString n, [sliced n])) ns
  val always = across (at slices, engines)
  val more = across (at [7, 50], collections) @ across (clocks, engines)
  (* native code, which has no options of the JIT's *)
  fun natively ways = List.map (fn (w, opts) => (w, "--native" :: List.filter (not o String.isPrefix "--jit") opts)) ways
  val native = natively (at slices @ across (at [7, 50], collections) @ clocks)

  fun suite k =
    let
      val src = fromRoot (folder ^ "/" ^ k ^ ".sml")
      val dir = run ^ "/concurrent/" ^ String.translate (fn #"/" => "-" | c => str c) k
      val () = scratch dir
      val timed = String.isSubstring "Time." (read src)
      val backends = if timed then List.map (fn b => (b, ["--io=" ^ b])) (Fibers.backends dir) else []
      val bounded = if String.isSubstring "--heap-limit" (read src) then [("limit", limited)] else []
      val wanted = ref NONE
      (* a test left out counts as one that passed: the first to print, at -O1,
         leaves out none *)
      fun told printed =
        List.mapPartial (fn l => if String.isPrefix "SUMMARY " l then NONE
                                 else if String.isPrefix "SKIP " l then SOME ("PASS " ^ hd (String.fields (fn c => c = #":") (String.extract (l, 5, NONE))))
                                 else SOME l) (lines printed)
      fun check (rbc, may) (w, opts) =
        let
          val (code, out, err) = Thunks.runIn (dir, w, "bin/runevm", opts, rbc, [])
          val printed = read out
          val wrong = List.filter (fn l => not (String.isPrefix "PASS " l orelse String.isPrefix "SUMMARY " l orelse may andalso String.isPrefix "SKIP " l)) (lines printed)
        in
          if code <> 0 orelse not (null wrong) then
            fail (k, w ^ " (" ^ String.concatWith " " opts ^ "): exit " ^ Int.toString code ^ ": "
                     ^ String.concatWith "; " (List.take (wrong, Int.min (3, length wrong))) ^ " " ^ firstNonEmpty err)
          else
            case !wanted of
              NONE => if String.isPrefix "PASS " printed then wanted := SOME (told printed) else fail (k, w ^ ": it has no test")
            | SOME s => if s = told printed then () else fail (k, w ^ ": prints otherwise: " ^ String.toString printed)
        end
      fun build (b, opts, ways) =
        let
          val rbc = dir ^ "/" ^ b ^ ".rbc" and err = dir ^ "/" ^ b ^ ".cerr"
          val status = RuntimeMutants.suiteCompiled (fromRoot "lib", "--lint" :: opts, src, rbc, err)
        in
          if status <> 0 then fail (k, b ^ " does not compile: " ^ firstLine err)
          else List.app (fn (w, opts) => check (rbc, b = "O0") (b ^ "-" ^ w, opts)) ways
        end
    in
      List.app build
        [("O1", [], always @ more @ across (backends, across (at [0, 2, 50] @ clocks, engines)) @ across (bounded, across (at [0, 7], engines))),
         ("N1", ["--native"], native @ natively (across (backends, at [0, 2] @ clocks) @ across (bounded, at [0, 7]))),
         ("O0", ["-O0"], always),
         ("O2", ["-O2"], always @ across (at resonant, [("off", ["--jit=off"])]))]
    end

  (* Of N calls that the holder makes, each may end its turn. Whoever wants the
     lock has as many turns meanwhile, and gives each away once it has looked: so
     it does no more than a fiber that yields, and no more turns end because
     they were used up. The control is one that looks alone, of which that is
     not so. *)
  fun waiting () =
    let
      val k = "waiting"
      val dir = run ^ "/concurrent/" ^ k
      val () = scratch dir
      val rbc = dir ^ "/waiting.rbc" and err = dir ^ "/waiting.cerr"
      val n = "20000"
      val status = exec {cmd = ["bin/rune", "--lint", "--library", "concurrent/lock", folder ^ "/waiting.sml", "-o", rbc], dir = NONE,
                         stdin = "", stdout = err, stderr = err, timeout = 600}
      fun number w = getOpt (Int.fromString w, ~1)
      (* the instructions, and the turns that ended because they were used up *)
      fun counted (s, how) =
        let val (code, out, err) = Thunks.runIn (dir, how ^ "-" ^ Int.toString s, "bin/runevm", ["--jit=off", sliced s], rbc, [how, n])
        in
          if code = 0 andalso read out = n ^ "\n" then
            case List.map (String.tokens Char.isSpace) (lines (read err)) of
              ["runevm:", "count:", i, _, _, _, _, _] :: ["runevm:", "fibers:", _, _, _, _, e, "at", _, _, _, _, _] :: _ => (number i, number e)
            | _ => (fail (k, how ^ ": says no counts: " ^ String.toString (read err)); (~1, ~1))
          else (fail (k, how ^ " " ^ sliced s ^ ": exit " ^ Int.toString code ^ ": " ^ firstNonEmpty err); (~1, ~1))
        end
      fun one s =
        let
          val (i, e) = counted (s, "lock") and (i0, e0) = counted (s, "yields") and (_, e1) = counted (s, "spins")
          fun says (what, a, b) = fail (k, sliced s ^ ": " ^ what ^ ": " ^ Int.toString a ^ ", and " ^ Int.toString b ^ " where the fiber yields")
        in
          if i > i0 + i0 div 50 then says ("instructions", i, i0) else ();
          if e > e0 + e0 div 50 + 2 then says ("turns used up", e, e0) else ();
          if e1 < e0 + e0 div 4 then says ("the control uses up no more turns", e1, e0) else ()
        end
    in if status <> 0 then fail (k, "does not compile: " ^ firstLine err) else List.app one [2, 7, 50, 1000] end

  (* From -O1 on, whole and in units, each handler does what it is there for. At
     -O0 none does, which shows that the program sees it. *)
  fun handlers () =
    let
      val k = "handlers"
      val dir = run ^ "/concurrent/" ^ k
      val () = scratch dir
      fun build (b, opts, verdict) =
        let
          val rbc = dir ^ "/" ^ b ^ ".rbc" and err = dir ^ "/" ^ b ^ ".cerr"
          fun check (w, opts) =
            let
              val (code, out, err) = Thunks.runIn (dir, b ^ "-" ^ w, "bin/runevm", opts, rbc, [])
              val said = List.map (String.tokens Char.isSpace) (lines (read out))
            in
              if code = 0 andalso said = List.map (fn n => [verdict, "handlers/" ^ n]) ["masked", "mutex", "mvar", "scope"] then ()
              else fail (k, b ^ "-" ^ w ^ ": exit " ^ Int.toString code ^ ", and not " ^ verdict ^ " for each: " ^ String.toString (read out) ^ firstNonEmpty err)
            end
        in
          if RuntimeMutants.suiteCompiled (fromRoot "lib", "--lint" :: opts, fromRoot (folder ^ "/handlers.sml"), rbc, err) <> 0 then
            fail (k, b ^ " does not compile: " ^ firstLine err)
          else List.app check engines
        end
    in
      List.app build [("O1", [], "PASS"), ("O2", ["-O2"], "PASS"), ("units", ["--units", "--no-cache"], "PASS"), ("O0", ["-O0"], "FAIL")]
    end

  (* the examples that say what they are to print *)
  val examples = List.map (fn f => OS.Path.base (OS.Path.file f)) (glob (fromRoot "examples/concurrent", ".expected")) handle _ => []
  (* (what an executable for Windows prints where it is something else) *)
  fun wantedOf (k, w) =
    let val file = fromRoot ("examples/concurrent/" ^ k ^ ".expected")
    in read (if w = "exe" andalso exists (file ^ "-exe") then file ^ "-exe" else file) end
  fun exampleBuilt (k, prog, opts) =
    case ExampleProjects.find ("examples/concurrent/" ^ k ^ ".build") of
      NONE => (fail (k, "tests/runner/exampleprojects.sml has no such example"); false)
    | SOME project =>
        let val err = prog ^ ".cerr"
        in
          exec {cmd = [fromRoot "bin/rune", "--lint"] @ opts @ ExampleProjects.arguments project @ ["-o", prog], dir = SOME root,
                stdin = "", stdout = err, stderr = err, timeout = 600} = 0
          orelse (fail (k, OS.Path.file prog ^ " does not compile: " ^ firstLine err); false)
        end
  fun exampleSays (k, kind, w, opts) (code, out, err) =
    if code <> 0 then fail (k, w ^ " (" ^ String.concatWith " " opts ^ "): exit " ^ Int.toString code ^ ": " ^ err)
    else if out <> wantedOf (k, kind) then fail (k, w ^ " (" ^ String.concatWith " " opts ^ "): prints otherwise: " ^ String.toString out)
    else ()
  fun example k =
    let
      val dir = run ^ "/concurrent/example-" ^ k
      val () = scratch dir
      val backends = List.map (fn b => (b, ["--io=" ^ b])) (Fibers.backends dir)
      val ways = across (backends, across (at slices @ clocks, engines)) @ across (at [7, 50], collections)
      fun build (b, opts, ways) =
        let val prog = dir ^ "/" ^ b ^ ".rbc"
        in
          if exampleBuilt (k, prog, opts) then
            List.app (fn (w, opts) => let val (code, out, err) = Thunks.runIn (dir, b ^ "-" ^ w, "bin/runevm", opts, prog, [])
                                      in exampleSays (k, "", b ^ "-" ^ w, opts) (code, read out, firstNonEmpty err) end) ways
          else ()
        end
    in
      List.app build
        [("O1", [], ways), ("O2", ["--whole", "-O2"], ways),
         ("N1", ["--whole", "--native"], natively (across (backends, at slices @ clocks) @ across (at [7, 50], collections)))]
    end

  (* on Windows, whose one backend is its completion port: interpreted, in the
     JIT and as an executable *)
  fun exampleOnWindows k =
    let
      val dir = run ^ "/concurrent/windows-" ^ k
      val () = scratch dir
      val stage = WindowsDir.directory () ^ "/concurrent/" ^ k
      val () = (rmTree stage; mkdirs stage)
      val plain = String.translate (fn #"\r" => "" | c => str c)
      val ways = across (at [0, 2, 50] @ clocks, List.filter (fn (w, _) => w <> "stress") engines)
      fun go (w, opts, start) =
        let
          val out = dir ^ "/" ^ w ^ ".out" and err = dir ^ "/" ^ w ^ ".err"
          val code = WindowsDir.reached ("concurrent/" ^ k ^ "-" ^ w) (out, err) (fn () => start (out, err))
        in exampleSays (k, "", w, opts) (code, plain (read out), firstNonEmpty err) end
      val vm = WindowsDir.program (WindowsDir.directory ()) (fromRoot "bin/runevm.exe")
      val () =
        if exampleBuilt (k, dir ^ "/O1.rbc", []) then
          (MatrixLoad.copy (dir ^ "/O1.rbc", stage ^ "/O1.rbc");
           List.app (fn (w, opts) => go ("O1-" ^ w, opts, fn (out, err) =>
                       exec {cmd = vm :: opts @ ["O1.rbc"], dir = SOME stage, stdin = "", stdout = out, stderr = err, timeout = 300})) ways)
        else ()
      val {target, made, ran} = Fibers.placed "windows-native"
      val prog = dir ^ "/" ^ made "N1"
      val () =
        if exampleBuilt (k, prog, ["--whole", target]) then
          List.app (fn (w, opts) =>
                      let val d = dir ^ "/run-N1-" ^ w val () = scratch d
                          val code = ran {dir = d, opts = opts, prog = prog, args = [], stdin = ""}
                      in exampleSays (k, "exe", "N1-" ^ w, opts) (code, plain (read (d ^ "/stdout")), firstNonEmpty (d ^ "/stderr")) end)
                   (at [0, 2, 50] @ clocks)
        else ()
    in rmTree stage end

  (* A server, `NAME serve`, in a process of its own, and a client here: what it
     asks is answered, and as Ctrl-C comes its connection ends and the server says
     that it stopped. *)
  val servers = [("echo", ("a line\n", "a line\n")), ("web", ("GET / HTTP/1.1\r\nHost: here\r\n\r\n", "HTTP/1.1 200 OK\r\n"))]
  fun stop k =
    let
      val dir = run ^ "/concurrent/stop-" ^ k
      val prog = dir ^ "/O1.rbc"
      val (question, answer) = #2 (valOf (List.find (fn (name, _) => name = k) servers))
      val () = scratch dir
      fun must (true, _) = () | must (false, what) = raise Fail what
      fun one (w, opts) =
        let
          val out = dir ^ "/" ^ w ^ ".out"
          val file = Posix.FileSys.creat (out, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr])
          val fd = SysWord.toInt (Posix.FileSys.fdToWord file)
          val pid = Subprocess.spawn {program = fromRoot "bin/runevm", args = "runevm" :: opts @ [prog, "serve"], env = NONE, search = false, dir = NONE,
                                      stdin = NONE, stdout = SOME fd, stderr = SOME fd, group = true, limits = Subprocess.unlimited}
          val () = Posix.IO.close file
          val ended = ref false
          (* what p gives within half a minute *)
          fun within p =
            let
              val last = Time.+ (Runtime.clock (), Time.fromSeconds 30)
              fun look () =
                case p () of
                  SOME x => SOME x
                | NONE => if Time.> (Runtime.clock (), last) then NONE else (OS.Process.sleep (Time.fromMilliseconds 10); look ())
            in look () end
          (* the port is the last number of the line that the server begins with *)
          fun port () =
            let val said = read out
            in
              if String.isPrefix "listening on " said andalso String.isSuffix "\n" said
              then Int.fromString (List.last (String.tokens (not o Char.isDigit) said))
              else NONE
            end
          fun talk () =
            let
              val port = case within port of SOME n => n | NONE => raise Fail "it names no port"
              val client : Socket.active INetSock.stream_sock = INetSock.TCP.socket ()
              fun hear () =
                (must (not (null (#rds (Socket.select {rds = [Socket.sockDesc client], wrs = [], exs = [], timeout = SOME (Time.fromSeconds 30)}))), "it does not answer");
                 Byte.bytesToString (Socket.recvVec (client, 4096)))
              val () = Socket.connect (client, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), port))
              val _ = Socket.sendVec (client, Word8VectorSlice.full (Byte.stringToBytes question))
              val () = must (String.isPrefix answer (hear ()), "the answer is another")
              val () = Subprocess.kill (pid, Posix.Signal.int)
              val () = must (hear () = "", "the connection does not end")
              val () = Socket.close client
              val status = within (fn () => Option.map #status (Subprocess.poll (SOME pid)))
              val () = ended := isSome status
            in
              must (status = SOME Posix.Process.W_EXITED, "it does not end with 0");
              must (List.last (lines (read out)) = "stopped", "it does not say that it stopped")
            end
        in
          talk () handle e => fail (k, w ^ ": " ^ exnText e ^ ": " ^ String.toString (read out));
          if !ended then () else ((Subprocess.kill (pid, Posix.Signal.kill); ignore (Subprocess.wait (SOME pid))) handle OS.SysErr _ => ())
        end
    in
      if exampleBuilt (k, prog, []) then
        List.app one (across (List.map (fn b => (b, ["--io=" ^ b])) (Fibers.backends dir), across (at [2, 50] @ clocks, engines)))
      else ()
    end

  fun command ["concurrent-suite", k] = SOME (fn () => suite k)
    | command ["concurrent-example", "--stop", k] = SOME (fn () => stop k)
    | command ["concurrent-example", "--on", "windows", k] = SOME (fn () => exampleOnWindows k)
    | command ["concurrent-example", k] = SOME (fn () => example k)
    | command ["concurrent-waiting"] = SOME waiting
    | command ["concurrent-handlers"] = SOME handlers
    | command _ = NONE

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
  val tree =
    Test.describe "concurrent"
      [tagged ["check", "test-lib", "component:runtime"]
         (Test.describe ""
            (List.map (fn k => Test.tag ("component:concurrent/" ^ OS.Path.dir k) (Oracles.job (k, ["concurrent-suite", k], [], 1, 600, 1800))) suites
             @ [Test.tag "component:concurrent/lock" (Oracles.job ("waiting", ["concurrent-waiting"], [], 1, 600, 600)),
                Test.tag "component:concurrent/lock" (Oracles.job ("handlers", ["concurrent-handlers"], [], 1, 600, 600)),
                Test.tag "component:concurrent/scope"
                  (Test.describe "examples"
                     (List.map (fn k => Oracles.job (k, ["concurrent-example", k], [], 1, 600, 1800)) examples
                      @ [Test.describe "stop"
                           (List.map (fn (k, _) => Oracles.job (k, ["concurrent-example", "--stop", k], [], 1, 600, 1800)) servers)]))])),
       tagged ["vm", "nightly", "windows", "test-windows", "component:windows"]
         (Test.requires ["windows"]
            (Test.needs ["bin/runevm.exe", "build/x86_64-windows/librunevm.a", "build/x86_64-windows/native-link.txt"]
               (Test.describe "on"
                  [Test.describe "windows" (List.map (fn k => Oracles.job (k, ["concurrent-example", "--on", "windows", k], [], 1, 600, 3600)) examples)])))]
end
