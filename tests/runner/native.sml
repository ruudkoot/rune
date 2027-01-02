(* The tests of native code (rune --native) that no oracle has: what an
   executable says of itself to debuggers and the tools that read it, and the
   files generated for the back end. Its programs' runs are the oracles' aot
   and exe (tests/runner/oracles.sml), its suites the ways native-cycles,
   stress-native and register-asan-native of tests/lang (Lang) and
   rune:native of the Basis Library's (Basis). *)
structure Native =
struct
  open Sh
  fun tagged tags tree = List.foldl (fn (tag, tree) => Test.tag tag tree) tree tags
  fun prepareAsan () =
    let
      (* Private shadow roots can provide the source/build tools by symlink.
         Build at the actual source root, never regenerate through that alias. *)
      val source = OS.Path.dir (OS.FileSys.realPath (fromRoot "rune.build"))
      val dir = NativeChecks.directory "prepare-asan"
      val status = NativeChecks.execute (unsetEnv ["MAKEFLAGS", "MFLAGS", "MAKELEVEL"]) dir "make"
                     ["make", "--no-print-directory", "-C", source, "JOBS=1", "vm-asan"] ""
    in NativeChecks.require (status = 0, "cannot build sanitizer prerequisites") end
  (* the Basis Library suite with a collection at every GC_STRESS_BASIS-th
     allocation, on the stack VM and in native code. Only the tested VM is
     stressed; the compiler runs on the ordinary one. *)
  fun stressBasis native =
    let
      val dir = NativeChecks.directory (if native then "basis-native-stress" else "basis-stress")
      val wrapper = dir ^ "/vm"
      val stress = env ("GC_STRESS_BASIS", "1009")
      val (vm, options, variable, config) =
        if native then ("bin/runevm", " --nursery 4096 --nursery-max 0 --gc-stress ", "RUNEVM_NATIVE", "rune:native")
        else ("bin/runevm-stack", " --nursery 0 --gc-stress ", "RUNEVM", "rune")
      val () = write (wrapper, "#!/bin/sh\nexec " ^ quote (fromRoot vm) ^ options ^ stress ^ " \"$@\"\n")
      val () = Posix.FileSys.chmod (wrapper, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr])
      val envf = unsetEnv ["MAKEFLAGS", "MFLAGS", "MAKELEVEL"]
          o setEnv ("RUNE", fromRoot "bin/rune-stack") o setEnv ("RUNE_MATRIX_TIMEOUT", "900")
          o setEnv ("RUNE_MATRIX_RUN", dir ^ "/work") o setEnv (variable, wrapper)
      val status = Children.exec {addressSpace = NONE, cpuTime = NONE, fileSize = SOME (128 * 1024 * 1024), core = SOME 0} envf
        {cmd = [fromRoot "bin/rune-matrix", "-j", env ("RUNE_TEST_CPUS", "1"), "--configs", config],
         dir = SOME root, stdin = "", stdout = dir ^ "/matrix.out", stderr = dir ^ "/matrix.err", timeout = 0}
    in NativeChecks.require (status = 0, "Basis stress selection failed; see " ^ dir) end
  fun basisJob native =
    let val name = if native then "native" else "stack"
    (* what the matrix's run inside needs (made by this test's run: a
       run that makes nothing makes nothing inside either) *)
    in (Test.resources {cpus = Runtime.processors (), memory = 4000}
        o Test.needs ["bin/rune", "bin/rune-matrix", "bin/rune-stack", "bin/runevm", "bin/runevm-stack"])
      (Test.it name {program = "/bin/sh", args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test native-basis-stress " ^ name],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 3600,
       cap = 0, cpus = 1, memory = 4000, pools = ["lang", "matrix"], exclusive = false, after = [], judge = failLines}) end
  fun command ["native-exe-faults"] = SOME (NativeChecks.protect "exe-faults" NativeFaults.exe)
    | command ["native-exe-faults", "backtraces"] = SOME (NativeChecks.protect "exe-faults" NativeFaults.backtraces)
    | command ["native-prepare-asan"] = SOME (NativeChecks.protect "prepare-asan" prepareAsan)
    | command ["native-basis-stress", "stack"] = SOME (NativeChecks.protect "basis-stress" (fn () => stressBasis false))
    | command ["native-basis-stress", "native"] = SOME (NativeChecks.protect "basis-native-stress" (fn () => stressBasis true))
    | command args = NativeChecks.command args
  (* the native back end's files and the libraries it reads that a front
     end's do not, for a test program of a front end's library that makes
     native code as rprolog, rscheme and rlisp do (MidNative) *)
  val backendLibraries = List.concat (List.map (fn l => ["--library", l]) ["x64", "aarch64", "binfmt", "native", "link"])
  val backendSources =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of
                               [f] => if String.isSuffix ".sml" f then SOME ("lib/native/backend/" ^ f) else NONE
                             | _ => NONE)
                    (lines (read (fromRoot "lib/native/backend/backend.build")))
  (* a native executable (--native -o PROG) run with the heap's limit *)
  fun limited (heapLimit, exe) = ["env", "RUNEVM_OPTIONS=--heap-limit " ^ heapLimit, exe]
  (* the debug information of native executables (rune
     --native -o PROG; NativeChecks.exeDebug, exeDebugger and
     exeBacktraces), whose runs are the oracle exe's (tests/runner/oracles.sml) *)
  val exeMade = ["bin/rune-native-check", "bin/rune", "bin/runevm", "build/librunevm.a", "build/native-link.txt"]
  fun exeJob (name, args, memory) =
    (Test.requires ["native-host"] o Test.needs exeMade) (Test.it name {program = "/bin/sh",
      args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-native-check " ^ String.concatWith " " (List.map quote args)],
      env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 1800,
      cap = 0, cpus = 1, memory = memory, pools = [], exclusive = false, after = [],
      judge = failLines}) : Run.command Test.tree
  fun exeDebug (name, src, memory) = Test.requires ["readelf", "nm", "addr2line", "llvm-dwarfdump"]
                                                   (exeJob (name, ["native-exe-debug", src], memory))
  (* and of those for AArch64 (M21), read here by its binutils *)
  fun exeJobA64 (name, command, args, memory) =
    Test.needs ["bin/rune-native-check", "bin/rune", "bin/runevm", "build/aarch64-linux/librunevm.a", "build/aarch64-linux/native-link.txt"]
      (Test.it name {program = "/bin/sh",
         args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-native-check " ^ String.concatWith " " (command :: "--aarch64" :: List.map quote args)],
         env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 1800,
         cap = 0, cpus = 1, memory = memory, pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree)
  fun exeDebugA64 (name, src, memory) =
    Test.requires ["readelf", "aarch64-binutils", "llvm-dwarfdump"] (exeJobA64 (name, "native-exe-debug", [src], memory))
  (* random programs, natively and as bytecode (bin/rune-random;
     docs/testing.md, Random programs), which exits 0 where none failed *)
  fun random (name, args, seconds) =
    Test.requires ["native-host"] (Test.needs ["bin/rune-random", "bin/rune", "bin/runevm"]
      (Test.it name {program = "/bin/sh",
         args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-random " ^ String.concatWith " " args ^ " --out \"$RUNE_TEST_RUN/native-random/" ^ name ^ "\""],
         env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds,
         cap = 0, cpus = 1, memory = 1500, pools = [], exclusive = false, after = [], judge = Run.exitZero} : Run.command Test.tree))
  val exe =
    let
      fun named prefix src = (prefix ^ OS.Path.base (OS.Path.file src), src, 1000)
      (* the programs of tests/lang whose symbols a catalogued fault got wrong
         (G16, tests/guard/faults.tsv), which the milestone keeps *)
      val (faulted, others) =
        List.partition (fn src => List.exists (fn n => src = "tests/lang/mod.dynamic." ^ n ^ ".sml") ["functor_export", "functor_virtual"])
                       (glob ("tests/lang", ".sml"))
    in
      Test.describe "exe"
        [Test.tag "check" (Test.describe "debug"
           (List.map (exeDebug o named "example.") ["examples/hello.sml", "examples/nqueens.sml", "tests/opt/prims.sml"]
            @ List.map (exeDebug o named "aot.") (glob ("tests/aot", ".sml"))
            @ List.map (exeDebug o named "lang.") faulted)),
         (Test.tag "campaign-only" o Test.tag "nightly") (Test.describe "debug"
            (exeDebug ("@compiler", "rune.build", 3000) :: List.map (exeDebug o named "lang.") others)),
          (Test.tag "campaign-only" o Test.tag "nightly" o Test.tag "test-portability" o Test.tag "portability") (Test.describe "debug-aarch64"
            (exeDebugA64 ("@compiler", "rune.build", 3000)
             :: List.map (exeDebugA64 o named "example.") ["examples/hello.sml", "examples/nqueens.sml", "tests/opt/prims.sml"]
             @ List.map (exeDebugA64 o named "aot.") (glob ("tests/aot", ".sml")))),
         Test.tag "check" (Test.describe "debuggers"
           (List.map (fn name => Test.requires [name] (exeJob (name, ["native-exe-debugger", name], 1000))) ["gdb", "lldb"])),
         (Test.tag "campaign-only" o Test.tag "nightly") (Test.describe "backtraces"
           (List.map (fn name => Test.requires [name] (exeJob (name, ["native-exe-backtraces", name], 1000))) ["gdb", "lldb"]
            @ [(Test.requires ["native-host", "gdb"] o Test.needs exeMade) (LibHosts.job ("faults", ["native-exe-faults", "backtraces"], [], 1000))])),
         (Test.tag "campaign-only" o Test.tag "nightly" o Test.tag "test-portability" o Test.tag "portability") (Test.describe "backtraces-aarch64"
           (List.map (fn name => Test.requires [name, "aarch64-binutils", "qemu"] (exeJobA64 (name, "native-exe-backtraces", [name], 1000)))
                     ["gdb-multiarch", "lldb"])),
         (Test.tag "check" o Test.requires ["native-host", "readelf", "nm", "addr2line", "llvm-dwarfdump", "gdb"] o Test.needs exeMade)
           (LibHosts.job ("faults", ["native-exe-faults"], [], 1000))]
    end
  val capabilities =
    [{name = "native-host", probe = "test \"$(uname -s) $(uname -m)\" = 'Linux x86_64'",
      hint = "these tests run native code here: Linux on x86-64 (windows/exe and aot-aarch64 are the other targets)"},
     {name = "llvm-dwarfdump", probe = "command -v llvm-dwarfdump || { for d in /usr/bin/llvm-dwarfdump-*; do test ! -x \"$d\" || exit 0; done; exit 1; }",
      hint = "install LLVM tools for DWARF file, line and column checks"}]
    @ List.map (fn name => {name = name, probe = "command -v " ^ name,
                           hint = "install " ^ name ^ " for native debug checks"}) ["readelf", "nm", "objdump", "addr2line", "gdb", "gdb-multiarch", "lldb"]
    @ [{name = "aarch64-binutils", probe = "command -v aarch64-linux-gnu-nm && command -v aarch64-linux-gnu-objdump && command -v aarch64-linux-gnu-addr2line",
        hint = "install binutils-aarch64-linux-gnu to read AArch64's native executables"}]
    @ [{name = "llvm-readobj", probe = "command -v llvm-readobj",
        hint = "install LLVM tools to read a native executable's headers (rune --native -o PROG)"}]
  val tree = Test.describe "native"
    [tagged ["test-register", "test-register-native", "component:native", "component:compiler"] exe,
     (* lib/native's files that make templates writes are what the generator writes *)
     tagged ["check", "check-templates", "test-register-native", "component:native"]
       ((Test.requires ["native-host"] o Test.needs ["bin/rune-native-check", "bin/runenative-templates"])
          (LibHosts.job ("templates", ["native-templates"], [], 200))),
     (* switches of ten thousand cases, and what is said of their tables *)
     tagged ["check", "test-register-native", "component:native"]
       (Test.requires ["readelf"] (exeJob ("switches", ["native-switches"], 1500))),
     tagged ["campaign-only", "nightly", "test-portability", "portability", "component:native"]
       (Test.requires ["readelf", "qemu", "aarch64-binutils"] (exeJobA64 ("switches-aarch64", "native-switches", [], 1500))),
     (* calls of more arguments than the room a frame has above it unasked *)
     tagged ["check", "test-register-native", "component:native"] (exeJob ("room", ["native-room"], 300)),
     tagged ["campaign-only", "nightly", "test-portability", "portability", "component:native"]
       (Test.requires ["qemu"] (exeJobA64 ("room-aarch64", "native-room", [], 300))),
     (* frames of more slots than the word of a sync has room for *)
     tagged ["check", "test-register-native", "component:native"] (exeJob ("frames", ["native-frames"], 1500)),
     tagged ["campaign-only", "nightly", "test-portability", "portability", "component:native"]
       (Test.requires ["qemu"] (exeJobA64 ("frames-aarch64", "native-frames", [], 1500))),
     (* a constructor numbered past the 16 bits of an object's header *)
     tagged ["check", "test-register-native", "component:native"] (exeJob ("far-tag", ["native-far-tag"], 300)),
     (* the JIT's switches, by the same rule as native code's *)
     tagged ["check", "test-register-jit", "test-register-native", "component:native", "component:runtime/jit"]
       (Test.requires ["objdump"] (exeJob ("switches-jit", ["native-switches-jit"], 300))),
     tagged ["campaign-only", "nightly", "test-portability", "portability", "component:native", "component:runtime/jit"]
       (Test.requires ["qemu", "aarch64-binutils"]
          (Test.needs ["bin/runevm-aarch64"] (exeJobA64 ("switches-jit-aarch64", "native-switches-jit", [], 300)))),
     (* no test that a datatype answers, on either machine *)
     tagged ["check", "test-register-native", "component:native"]
       (Test.requires ["objdump"] (exeJob ("constructors", ["native-constructors"], 300))),
     tagged ["campaign-only", "nightly", "test-portability", "portability", "component:native"]
       (Test.requires ["qemu", "aarch64-binutils"] (exeJobA64 ("constructors-aarch64", "native-constructors", [], 300))),
     (* no division left by a constant, on either machine *)
     tagged ["check", "test-register-native", "component:native"]
       (Test.requires ["objdump"] (exeJob ("divisions", ["native-divisions"], 300))),
     tagged ["campaign-only", "nightly", "test-portability", "portability", "component:native"]
       (Test.requires ["qemu", "aarch64-binutils"] (exeJobA64 ("divisions-aarch64", "native-divisions", [], 300))),
     (* the steps of such a division against IntInf's, and what the back end's verifier refuses of the switches' tables *)
     tagged ["check", "test-register-native", "component:native"]
       ((Test.requires ["native-host"] o Test.needs ["bin/runevm", "bin/rune-native-verify-tests.rbc"])
          (Test.it "verify" {program = "/bin/sh",
             args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/runevm \"$RUNE_TEST_ROOT\"/bin/rune-native-verify-tests.rbc"],
             env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 600,
             cap = 0, cpus = 1, memory = 500, pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree)),
     (* twenty seeds for good, and a fault that they are to find *)
     tagged ["check", "test-register-native", "component:native", "component:compiler"]
       (Test.describe "random"
          (random ("@planted", ["planted", "--seed", "6", "--size", "2"], 1800)
           :: List.tabulate (20, fn k => let val seed = Int.toString (k + 1) in random (seed, ["check", "--seed", seed], 1800) end))),
     (* the day's, in no level: what a pull request is held to is the same
        from one day to the next *)
     tagged ["random-day", "component:native", "component:compiler"]
       (Test.describe "random-day"
          (List.map (fn k => random (k, ["check", "--day", k, "--seconds", "3000"], 7200)) ["1", "2"])),
     tagged ["nightly", "vm", "test-register-asan"]
       (Test.describe "prepare" [LibHosts.jobIn ["build"] ("asan", ["native-prepare-asan"], [], 1000)]),
     tagged ["nightly", "vm", "test-stress"]
       (Test.describe "basis-stress" [basisJob false, Test.requires ["native-host"] (basisJob true)])]
end
