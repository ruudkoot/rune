(* What the VM is given besides a program: its options, where a world is
   carried on as where a program starts, and the files that it reads. The
   program is tests/runtime/vmfiles.sml, whose first argument says what it
   does, where a scenario names no other. *)
structure VMFiles =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun protect f () = f () handle Failed why => say ("FAIL " ^ why ^ "\n")
  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  (* a run in the directory of a test: its status, its output and its errors *)
  fun runs dir =
    let
      val n = ref 0
      fun at cmd =
        let
          val () = n := !n + 1
          val name = dir ^ "/run" ^ Int.toString (!n)
          val status = exec {cmd = cmd, dir = SOME dir, stdin = "", stdout = name ^ ".out", stderr = name ^ ".err", timeout = 120}
        in {status = status, out = read (name ^ ".out"), err = read (name ^ ".err"), name = name} end
      (* one that ends well and prints this *)
      fun prints (what, want, cmd) =
        let val r as {status, out, err, ...} = at cmd
        in
          need (status = 0 andalso out = want ^ "\n",
                what ^ ": status " ^ Int.toString status ^ ", " ^ String.toString out ^ ", " ^ String.toString (String.substring (err, 0, Int.min (200, size err))));
          r
        end
    in {at = at, prints = prints} end
  fun fresh name =
    let val dir = run ^ "/vm-files/" ^ name in rmTree dir; mkdirs dir; dir end
  fun compiledOf (source, dir, options) =
    let
      val out = dir ^ "/prog.rbc"
      val status = exec {cmd = [fromRoot "bin/rune"] @ options @ ["-o", out, source], dir = SOME root, stdin = "",
                         stdout = dir ^ "/compile.log", stderr = dir ^ "/compile.log", timeout = 300}
    in need (status = 0, source ^ " does not compile: " ^ firstNonEmpty (dir ^ "/compile.log")); out end
  fun compiled (dir, options) = compiledOf ("tests/runtime/vmfiles.sml", dir, options)
  (* the number before a word in the lines that --stats and --count print *)
  fun before' word text =
    let
      fun go (n :: w :: rest) = if String.isPrefix word w then IntInf.fromString n else go (w :: rest)
        | go _ = NONE
    in go (String.tokens Char.isSpace text) end
  fun number (word, text) =
    case before' word text of SOME n => n | NONE => raise Failed ("no number of " ^ word ^ " in " ^ String.toString text)

  (* ---- the options that a world is carried on with *)
  fun options () =
    let
      val dir = fresh "options"
      val {at, prints} = runs dir
      val vm = fromRoot "bin/runevm"
      val prog = compiled (dir, [])
      val () = ignore (prints ("a world saved", "saved", [vm, prog, "world", "w.img"]))
      fun restored (what, options) = #err (prints (what, "restored 100000", vm :: options @ ["--restore", "w.img"]))
      val () = need (restored ("restored", []) = "", "a world carried on says something of its own")
      val plain = number ("collections", restored ("--stats --restore", ["--stats"]))
      val stressed = restored ("--gc-stress --restore", ["--stats", "--gc-stress", "1000"])
      val () = need (number ("collections", stressed) > plain + 50, "--gc-stress does nothing to a world carried on: " ^ String.toString stressed)
      val sized = restored ("--heap-size --restore", ["--stats", "--heap-size", "50331648"])
      val () = need (String.isSubstring "semispace 50331648 bytes" sized, "--heap-size does nothing to a world carried on: " ^ String.toString sized)
      val counted = number ("instructions", restored ("--count --restore", ["--count"]))
      val () = need (counted > 100000, "a world carried on counts " ^ IntInf.toString counted ^ " instructions")

      (* the instructions of a world that the process that saved it carries
         on are that world's: none of the 100,000 turns between, in every engine *)
      fun again (vm, options, prog) =
        number ("instructions", #err (prints (String.concatWith " " (OS.Path.file vm :: options), "restored", vm :: "--count" :: options @ [prog, "count", "c.img"])))
      val loop = again (vm, ["--jit=off"], prog)
      val () = need (loop < 100000, "Runtime.restore keeps the count of what it leaves: " ^ IntInf.toString loop)
      val () = need (again (vm, ["--jit=all"], prog) = loop andalso again (vm, [], prog) = loop, "the engines count a restored world differently")
      val () = need (again (fromRoot "bin/runevm-stack", [], compiled (dir, ["--target=stack"])) < 100000, "Runtime.restore keeps the count of what it leaves, in the stack VM")
    in say "PASS the options of a world carried on\n" end

  (* ---- a world carried on by a program that native code runs *)
  fun native () =
    let
      val dir = fresh "native"
      val {prints, ...} = runs dir
      val vm = fromRoot "bin/runevm"
      val prog = compiled (dir, ["--native"])
      val () = ignore (prints ("a world saved", "saved", [vm, prog, "again", "w.img"]))
      (* it is bytecode, and may be saved as any *)
      val () = ignore (prints ("carried on", "saved again", [vm, "--native", prog, "restore", "w.img"]))
      val () = ignore (prints ("and again", "restored again", [vm, "--restore", "w.img.2"]))
    in say "PASS a world that a native program carries on\n" end

  (* ---- what the VM is refused, or finds in its surroundings *)
  fun surroundings () =
    let
      val dir = fresh "surroundings"
      val {at, prints} = runs dir
      val vm = fromRoot "bin/runevm"
      val prog = compiled (dir, [])
      (* memory that the system does not give is an exception where the heap
         has no nursery too, whose collections are left out: one that finds
         no room for what it copies ends the program *)
      fun small options = ["/bin/sh", "-c", "ulimit -v 300000; exec \"$@\"", "sh", vm] @ options @ [prog, "arrays"]
      val () = ignore (prints ("300 MB of address space", "Size", small []))
      val () = ignore (prints ("300 MB of address space, --nursery 0", "Size", small ["--heap-size", "1000000000", "--nursery", "0"]))
      (* a time zone of 72 characters, forty times *)
      val zone = String.concat (List.tabulate (9, fn _ => "ABCDEFGH"))
      val () = ignore (prints ("a long time zone", "72 true", ["/usr/bin/env", "TZ=<" ^ zone ^ ">0", vm, prog, "zone"]))
      (* the collections' log has the slots of the stack once, whatever collects the old space *)
      fun slots options =
        let val r = prints ("--gc-log", "10000", vm :: options @ ["--gc-log", "log", prog, "live"])
            val l = lines (read (dir ^ "/log"))
            val names = case List.find (String.isPrefix "# seq ") l of SOME s => tl (String.tokens Char.isSpace s) | NONE => raise Failed "a log without a head"
            val row = case List.find (fn s => s <> "" andalso not (String.isPrefix "#" s)) l of SOME s => String.tokens Char.isSpace s | NONE => raise Failed "a log without a collection"
            fun of' name = case List.find (fn (n, _) => n = name) (ListPair.zip (names, row)) of SOME (_, v) => v | NONE => raise Failed ("no " ^ name ^ " in the log")
        in ignore r; of' "slots" ^ " " ^ of' "live_slots" ^ " " ^ of' "frames" end
      val () = need (slots ["--old-space", "compact"] = slots [], "the log counts the stack's slots twice where the old space is compacted")
      (* perf's map of a process, by its number: a child's is its own *)
      val {status, out, err, ...} = at [vm, "--jit-perf-map", prog, "fork"]
      val maps = List.map (fn n => "/tmp/perf-" ^ n ^ ".map") (String.tokens Char.isSpace out)
      val () = need (status = 0 andalso length maps = 2, "a program that forks: status " ^ Int.toString status ^ ", " ^ String.toString err)
      fun has (map, name) = List.exists (String.isSuffix (":" ^ name)) (lines (read map))
      val said = List.map (fn m => (has (m, "both"), has (m, "childOnly"))) maps handle IO.Io _ => []
      val () = List.app (fn m => OS.FileSys.remove m handle OS.SysErr _ => ()) maps
      val () = need (said = [(true, false), (true, true)], "the map of a forked child is not its own")
    in say "PASS what the VM finds around it\n" end

  (* ---- a stack of so many bytes, whose end the program catches: it comes at
     the call that passes it, in either VM *)
  fun limit () =
    let
      val dir = fresh "limit"
      val {prints, ...} = runs dir
      fun one (vm, options) =
        ignore (prints (vm ^ " --stack-size", "within within within within within within",
                        [fromRoot vm, "--stack-size", "65536", compiledOf ("tests/runtime/stacklimit.sml", dir, options)]))
    in one ("bin/runevm-stack", ["--target=stack"]); one ("bin/runevm", []); say "PASS the end of the stack\n" end

  (* ---- the debugger's hook that raises, and is called again *)
  fun hook () =
    let
      val dir = fresh "hook"
      val {prints, ...} = runs dir
      val prog = compiledOf ("tests/runtime/debughook.sml", dir, ["--allow-prim"])
    in ignore (prints ("a hook that raises", "escaped, 1 call\nmine, 2 calls\nmine, 3 calls", [fromRoot "bin/runevm", prog])); say "PASS the debugger's hook\n" end

  (* ---- a callback from C that the debugger looks at, called by each engine *)
  fun callback () =
    let
      val dir = fresh "callback"
      val {prints, ...} = runs dir
      val prog = compiledOf ("tests/runtime/debugcallback.sml", dir, ["-O0", "--allow-prim"])
      fun at lines = String.concat (List.map (fn (event, line) => "; " ^ event ^ " at " ^ line) lines)
      fun breaks n = List.tabulate (n, fn _ => ("1", "24"))
      val want = String.concatWith "\n"
        ["no debug mode: 1 3 5 7 9; 7 calls",
         "debug mode: 1 3 5 7 9; 7 calls",
         "a breakpoint: 1 3 5 7 9; 7 calls" ^ at (breaks 7),
         "steps: 1 3 5 7 9; 7 calls" ^ at (breaks 1 @ [("2", "25"), ("2", "34")] @ breaks 6),
         "out of the callback: 1 3 5 7 9; 7 calls" ^ at (breaks 3 @ [("2", "34"), ("2", "39")]),
         "a raise: Mine; 1 calls; 4 at 25",
         "an exception: Mine; 1 calls"]
      fun one options = ignore (prints (String.concatWith " " ("a callback in debug mode" :: options), want, fromRoot "bin/runevm" :: options @ [prog]))
    in
      List.app one [[], ["--jit=off"], ["--jit=all", "--jit-tier=2"], ["--gc-stress", "5", "--nursery", "4096"]];
      say "PASS a callback that the debugger looks at\n"
    end

  (* ---- foreign memory of more bytes than the heap has room for *)
  fun foreign () =
    let
      val dir = fresh "foreign"
      val {prints, ...} = runs dir
      val vm = fromRoot "bin/runevm"
      val prog = compiledOf ("tests/runtime/foreignread.sml", dir, ["--library", "ffi/runtime"])
      val () = ignore (prints ("foreign memory read", "40000000", [vm, prog]))
      val () = ignore (prints ("and with --heap-limit", "RuneForeign.Error", [vm, "--heap-limit", "20000000", prog]))
    in say "PASS foreign memory and the heap's limit\n" end

  (* ---- the census VM, which has no nursery whatever it is told *)
  fun census () =
    let
      val dir = fresh "census"
      val {prints, at} = runs dir
      val vm = fromRoot "bin/runevm-census"
      val prog = compiled (dir, [])
      (* its table of the calls has the representations of the last kinds too *)
      val () = mkdirs (dir ^ "/trace")
      val () = ignore (prints ("--census-dir", "CAFEBABE00000065", [vm, "--census-dir", "trace", prog, "wide"]))
      val () = need (List.exists (String.isPrefix "CALLK\tWORD\tWORD64\t") (lines (read (dir ^ "/trace/census.txt"))),
                     "the census does not count a call that is given a word of 64 bits as one")
      (* it has no nursery in a world carried on either *)
      val () = ignore (prints ("a world saved", "saved", [vm, prog, "world", "w.img"]))
      val () = ignore (prints ("a world carried on", "restored 100000", [vm, "--restore", "w.img"]))
      val r = at [vm, "--census-dir", "trace", "--restore", "w.img"]
      val () = need (#status r = 2 andalso String.isSubstring "--census-dir" (#err r), "--census-dir with --restore: " ^ String.toString (#err r))
    in say "PASS the census VM's worlds\n" end

  (* ---- files that no compiler makes (VMCrafted) *)
  fun crafted f = f () handle VMCrafted.Failed why => raise Failed why | BytecodeFixture.Bad why => raise Failed why
  fun bytecode () =
    crafted (fn () => VMCrafted.run {vms = [("bin/runevm", true), ("bin/runevm-stack", false)], directory = fresh "bytecode"})
  fun images (name, vms) () =
    let
      val dir = fresh name
      fun one (vm, options) =
        let
          val directory = dir ^ "/" ^ OS.Path.file vm
          val () = mkdirs directory
        in crafted (fn () => VMCrafted.images {vm = vm, prog = compiled (directory, options), directory = directory}) end
    in List.app one vms end
  fun mutants () =
    let
      val dir = fresh "mutants-asan"
      fun one (vm, options) =
        let
          val directory = dir ^ "/" ^ OS.Path.file vm
          val () = mkdirs directory
        in crafted (fn () => VMCrafted.mutants {vm = vm, prog = compiled (directory, options), directory = directory, n = 500}) end
    in one ("bin/runevm-asan", []); one ("bin/runevm-stack-asan", ["--target=stack"]) end
  (* what the VM asks of the C library by an older version in every other build
     (runtime/sys/glibc_floor.h), called where the sanitizer's library has it
     too: strtol by a child that is started anew, the scanfs by the sizes of
     the process *)
  fun library () =
    let
      val dir = fresh "library-asan"
      (* the sanitizer's own line, where there is one *)
      fun found err = case List.find (String.isSubstring "ERROR: ") (lines err) of
          SOME l => l
        | NONE => String.toString (String.substring (err, 0, Int.min (200, size err)))
      fun one (vm, options) =
        let
          val directory = dir ^ "/" ^ OS.Path.file vm
          val () = mkdirs directory
          val {at, ...} = runs directory
          val prog = compiled (directory, options)
          val {status, out, err, ...} = at ["timeout", "60", fromRoot vm, "--emulate-fork", prog, "fork"]
          val () = need (status = 0 andalso length (String.tokens Char.isSpace out) = 2,
                         vm ^ ", a child started anew: status " ^ Int.toString status ^ ", " ^ found err)
          val {status, err, ...} = at ["/usr/bin/env", "RUNE_MEMSTAT=1", fromRoot vm, "--stats", prog, "live"]
        in need (status = 0 andalso String.isSubstring "runevm: memstat: VmPeak " err,
                 vm ^ ", the sizes of the process: status " ^ Int.toString status ^ ", " ^ found err) end
    in one ("bin/runevm-asan", []); one ("bin/runevm-stack-asan", ["--target=stack"]); say "PASS the C library under the address sanitizer\n" end
  fun natives () =
    let val dir = fresh "native-tables"
    in crafted (fn () => VMCrafted.natives {vm = "bin/runevm", prog = compiled (dir, ["--native"]), directory = dir}) end
  fun unit () =
    let
      val dir = fresh "unit"
      val prog = compiled (dir, [])
      val status = exec {cmd = [fromRoot "bin/rune", "--units", "--no-cache", "--emit-units", dir ^ "/files", "-o", dir ^ "/hello.rbc", "examples/hello.sml"],
                         dir = SOME root, stdin = "", stdout = dir ^ "/units.log", stderr = dir ^ "/units.log", timeout = 300}
      val () = need (status = 0, "examples/hello.sml is not compiled in units: " ^ firstNonEmpty (dir ^ "/units.log"))
      val files = List.map (fn file => if String.isPrefix "/" file then file else fromRoot file)
                           (List.filter (fn s => s <> "") (lines (read (dir ^ "/files/units"))))
      val (earlier, file) = (List.take (files, List.length files - 1), List.last files)
    in crafted (fn () => VMCrafted.unit {vm = "bin/runevm", prog = prog, earlier = earlier, file = file, output = "Hello, world!\n", directory = dir}) end

  (* ---- the inventory: each scenario, what it needs and its memory in MB *)
  val scenarios =
    ("options", options, ["bin/runevm", "bin/runevm-stack"], 200) ::
    ("native", native, ["bin/runevm"], 200) ::
    ("surroundings", surroundings, ["bin/runevm"], 300) ::
    ("limit", limit, ["bin/runevm", "bin/runevm-stack"], 200) ::
    ("hook", hook, ["bin/runevm"], 200) ::
    ("callback", callback, ["bin/runevm"], 200) ::
    ("foreign", foreign, ["bin/runevm"], 300) ::
    ("census", census, ["bin/runevm-census"], 200) ::
    ("bytecode", bytecode, ["bin/runevm", "bin/runevm-stack"], 200) ::
    ("images", images ("images", [("bin/runevm", []), ("bin/runevm-stack", ["--target=stack"])]), ["bin/runevm", "bin/runevm-stack"], 200) ::
    ("images-32", images ("images-32", [("bin/runevm32", []), ("bin/runevm-stack32", ["--target=stack"])]), ["bin/runevm32", "bin/runevm-stack32"], 200) ::
    ("images-ppc64", images ("images-ppc64", [("bin/runevm-ppc64", []), ("bin/runevm-stack-ppc64", ["--target=stack"])]),
     ["bin/runevm-ppc64", "bin/runevm-stack-ppc64"], 300) ::
    (* (by this name the runner sees a sanitizer's, whose address space it does not bound) *)
    ("mutants-asan", mutants, ["bin/runevm-asan", "bin/runevm-stack-asan"], 1000) ::
    ("library-asan", library, ["bin/runevm-asan", "bin/runevm-stack-asan"], 1000) ::
    ("native-tables", natives, ["bin/runevm"], 200) ::
    ("unit", unit, ["bin/runevm"], 200) ::
    []
  fun ourselves (name, _, needs, memory) =
    Test.needs (["bin/rune-test", "bin/rune"] @ needs)
      (Test.it name {program = fromRoot "bin/rune-test", args = ["rune-test", "vm-files", name], env = NONE, dir = NONE, stdin = NONE,
                     timeout = Time.fromSeconds (if name = "mutants-asan" then 1200 else 300), cap = 0, cpus = 1, memory = memory, pools = [], exclusive = false, after = [],
                     judge = failLines} : Run.command Test.tree)
  (* those of the level campaign: they compile natively or in units, run for minutes, or need another machine's VM *)
  fun level "images-32" = ["nightly", "campaign-only", "vm", "portability", "test-portability"]
    | level "images-ppc64" = level "images-32"
    | level "mutants-asan" = ["nightly", "campaign-only", "vm"]
    | level "library-asan" = level "mutants-asan"
    | level "unit" = ["nightly", "campaign-only"]
    | level "native-tables" = ["nightly", "campaign-only"]
    | level _ = ["check"]
  fun required (name, t) = if name = "images-ppc64" then Test.requires ["qemu"] t else t
  val tree =
    tagged ["component:runtime"] (Test.describe "vm-files" (List.map (fn s => tagged (level (#1 s)) (required (#1 s, ourselves s))) scenarios))
  fun command ["vm-files", name] =
        Option.map (fn (_, scenario, _, _) => protect scenario) (List.find (fn (n, _, _, _) => n = name) scenarios)
    | command _ = NONE
end
