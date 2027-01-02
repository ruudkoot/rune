(* Repository test inventory over lib/test/runner. Standard ML owns cases,
   dependencies, limits and verdicts, including independent C fixture runs.
   Each test names the targets of make it needs (Test.needs), which the
   runner makes before the first test that needs them starts.

   The remaining Make adapters generate/check documentation, audit benchmark
   coverage and verify ISA tables through their SML tools. Matrix MLKit jobs
   retain their shared cache pool; each other worker owns its output tree. *)
structure Inventory =
struct
  val processors = Runtime.processors ()
  (* the CPUs of a step of the pool lang, of another step that keeps many
     busy, and of a step with -j of its own that keeps a few *)
  val wide = Int.max (1, processors * 3 div 4)
  val half = Int.max (1, processors div 2)
  val few = Int.max (1, Int.min (4, processors div 4))

  (* the lines of a file that say what failed, the last 15 of them, or the
     file's last lines *)
  fun lines file =
    let val s = TextIO.openIn file
    in String.fields (fn c => c = #"\n") (TextIO.inputAll s) before TextIO.closeIn s end
    handle IO.Io _ => []
  fun last (n, xs) = List.drop (xs, Int.max (0, length xs - n))
  fun failing xs =
    List.filter (fn l => String.isPrefix "FAIL" l orelse String.isSubstring " FAIL" l orelse String.isSubstring "Error" l
                         orelse String.isSubstring "error:" l orelse String.isPrefix "*** " l) xs

  (* a step passes when its make exits with 0; otherwise the reason is what
     its output says failed *)
  fun judge (r : Supervisor.result, files as {stdout, stderr}) =
    case Run.exitZero (r, files) of
      NONE => NONE
    | SOME (verdict, reason) =>
        let
          val said = last (15, failing (lines stdout @ lines stderr))
          val head = case String.fields (fn c => c = #"\n") reason of l :: _ => l | [] => reason
        in
          if null said then SOME (verdict, reason)
          else SOME (verdict, head ^ "\n" ^ String.concatWith "\n" said)
        end

  (* a make of a target: a test of the tier check with `tags` besides, of
     the components `components` and of the build, which runs it *)
  fun target (name, seconds, {cpus, memory, pools, after, tags, components}) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.it name
         {program = "/bin/sh",
          args = ["sh", "-c", "exec \"${MAKE:-make}\" --no-print-directory " ^ name ^ " JOBS=\"$RUNE_TEST_CPUS\""],
          env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = cpus,
          memory = memory, pools = pools, exclusive = false, after = after,
          judge = judge} : Run.command Test.tree)
      (tags @ List.map (fn c => "component:" ^ c) ("build" :: components))

  (* a make of a target that measures time: in the tag measure, which no
     tier holds (docs/testing.md, Tiers), and alone on the machine, as
     every timing is *)
  fun timing (name, seconds, memory, components) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.it name
         {program = "/bin/sh",
          args = ["sh", "-c", "exec \"${MAKE:-make}\" --no-print-directory " ^ name ^ " JOBS=\"$RUNE_TEST_CPUS\""],
          env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = 1,
          memory = memory, pools = [], exclusive = true, after = [], judge = judge} : Run.command Test.tree)
      ("measure" :: List.map (fn c => "component:" ^ c) ("build" :: components))

  fun step (name, {cpus, memory, pools, after}, tags, components) =
    target (name, 3600, {cpus = cpus, memory = memory, pools = pools, after = after, tags = "check" :: tags,
                         components = components})
  fun alone (name, tags, components) = step (name, {cpus = 1, memory = 500, pools = [], after = []}, tags, components)
  fun some (name, tags, components) = step (name, {cpus = few, memory = 500, pools = [], after = []}, tags, components)

  (* the programs the scale targets read, made by bin/rune-lsp-fixture.rbc *)
  val scaleFixtures = ["build/lsp/scale/plan/fixture.json", "build/lsp/scale/f100k/fixture.json"]

  (* a program of the tree that a make step ran, run by the runner itself
     (testing-time M8): the shell's words, in the tree, with the targets
     they need made, of the tier check (`tier`: of a host's suite, in
     hostProgram) with `tags` besides and of the components `components` *)
  fun programOf tier (name, script, needs, tags, components) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.needs needs
         (Test.it name
            {program = "/bin/sh", args = ["sh", "-c", script], env = NONE, dir = SOME ".", stdin = NONE,
             timeout = Time.fromSeconds 1800, cap = 0, cpus = 1, memory = 500, pools = [], exclusive = false, after = [],
             judge = judge} : Run.command Test.tree))
      (tier @ tags @ List.map (fn c => "component:" ^ c) components)
  val program = programOf ["check"]
  fun hostProgram host x = Test.requires [host] (programOf (Lang.hostTags host) x)

  (* a bytecode program of bin/ on bin/runevm, and on it again with every
     function compiled (`-jit`) *)
  fun onVM (name, rbc, args, tags, components) =
    program (name, "exec bin/runevm bin/" ^ rbc ^ args, ["bin/runevm", "bin/" ^ rbc], tags, components)
  fun bothVMs (name, rbc, tags, components) =
    [onVM (name, rbc, "", tags, components),
     program (name ^ "-jit", "exec bin/runevm --jit=all bin/" ^ rbc, ["bin/runevm", "bin/" ^ rbc], tags, components)]

  (* what make test-lsp-protocol ran, each program a test: the tags are
     make's targets, which run them now *)
  val lspComponents = ["lsp"]
  fun lspTags t = ["test-lsp-protocol", t]
  val lsp =
    Test.describe "lsp"
      ([program ("protocol-check", "exec bin/rune-lsp-protocol --check", ["bin/rune-lsp-protocol"],
                 lspTags "check-lsp-protocol", lspComponents),
        onVM ("tests", "rune-lsp-tests.rbc", "", ["test-lsp-protocol"], lspComponents),
        Test.needs ["bin/runelsp", "bin/runelsp.rbc", "bin/rune-lsp-protocol"]
          (onVM ("wire", "rune-lsp-wire-tests.rbc", "", ["test-lsp-protocol"], lspComponents)),
        Test.needs ["bin/runelsp", "bin/runelsp.rbc"]
          (onVM ("semantic", "rune-lsp-semantic-tests.rbc", " bin/runevm bin/runelsp.rbc", ["test-lsp-protocol"], lspComponents)),
        program ("project-replay",
                 "mkdir -p \"$RUNE_TEST_RUN\"/lsp && exec bin/runevm bin/rune-lsp-project-replay.rbc \"$RUNE_TEST_ROOT\"/bin/runevm "
                 ^ "\"$RUNE_TEST_ROOT\"/bin/runelsp.rbc \"$RUNE_TEST_ROOT\" \"$RUNE_TEST_RUN\"/lsp/project-replay.json",
                 ["bin/runevm", "bin/runelsp", "bin/runelsp.rbc", "bin/rune-lsp-project-replay.rbc"], lspTags "test-lsp-replay", lspComponents),
        onVM ("seconds", "rune-lsp-seconds-tests.rbc", "", lspTags "test-lsp-seconds", lspComponents),
        onVM ("worker-wire", "rune-lsp-worker-wire-tests.rbc", "", lspTags "test-lsp-worker", lspComponents),
        Test.needs ["bin/rune-lsp-worker-echo.rbc"]
          (Test.describe "" (List.map (fn (name, jit) =>
             program (name, "exec bin/runevm " ^ jit ^ "bin/rune-lsp-worker-process-tests.rbc bin/runevm bin/rune-lsp-worker-echo.rbc",
                      ["bin/runevm", "bin/rune-lsp-worker-process-tests.rbc"], lspTags "test-lsp-worker", lspComponents))
             [("worker-process", ""), ("worker-process-jit", "--jit=all ")])),
        Test.needs ["bin/rune-lsp-analysis-worker.rbc"]
          (Test.describe "" [onVM ("worker-analysis", "rune-lsp-worker-analysis-tests.rbc", " bin/runevm bin/rune-lsp-analysis-worker.rbc",
                                   lspTags "test-lsp-worker", lspComponents),
                             onVM ("jobs", "rune-lsp-jobs-tests.rbc", " bin/runevm bin/rune-lsp-analysis-worker.rbc",
                                   lspTags "test-lsp-worker", lspComponents)])]
       @ bothVMs ("documents", "rune-lsp-documents-tests.rbc", lspTags "test-lsp-documents", lspComponents)
       @ bothVMs ("workspace", "rune-lsp-workspace-tests.rbc", lspTags "test-lsp-workspace", lspComponents)
       @ bothVMs ("controller", "rune-lsp-controller-tests.rbc", lspTags "test-lsp-workspace", lspComponents)
       @ bothVMs ("compiler-syntax", "rune-compiler-syntax-tests.rbc", lspTags "test-lsp-syntax", lspComponents)
       @ bothVMs ("syntax", "rune-lsp-syntax-tests.rbc", lspTags "test-lsp-syntax", lspComponents)
       @ bothVMs ("compiler-analysis", "rune-compiler-analysis-tests.rbc", lspTags "test-lsp-analysis", lspComponents)
       @ bothVMs ("service", "rune-lsp-service-tests.rbc", lspTags "test-lsp-service", lspComponents)
       @ [program ("bench-self-test", "exec bin/rune-lsp-bench --self-test", ["bin/rune-lsp-bench", "bin/rune"], ["test-lsp-bench"], ["lsp"]),
          onVM ("bench", "rune-lsp-bench-tests.rbc", "", ["test-lsp-bench"], ["lsp"])])

  (* what make test-compiler-state ran *)
  val stateComponents = ["compiler"]
  val compilerState =
    Test.describe "compiler-state"
      ([program ("audit", "exec bin/rune-compiler-state-audit --self-test lib/compiler/*.sml lib/compiler/*/*.sml",
                 ["bin/rune-compiler-state-audit"], ["test-compiler-state"], stateComponents)]
       @ bothVMs ("model", "rune-compiler-state-model.rbc", ["test-compiler-state"], stateComponents)
       @ bothVMs ("duplicate", "rune-compiler-state-duplicate.rbc", ["test-compiler-state"], stateComponents)
       @ bothVMs ("tests", "rune-compiler-state-tests.rbc", ["test-compiler-state"], stateComponents)
       @ [onVM ("witness", "rune-compiler-witness-tests.rbc", "", ["test-compiler-state"], stateComponents)]
       @ bothVMs ("store", "rune-compiler-store-tests.rbc", ["test-compiler-state"], stateComponents))

  (* what make check-isa ran: the tables of src/isa, by the tool as Rune
     builds it, and as MLton does in MLton's host suite *)
  val isa =
    Test.describe "isa"
      [program ("rune", "bin/runevm-stack bin/runeisa.rbc --root . --check && exec bin/runevm-stack bin/runeisa.rbc --test",
                ["bin/runevm-stack", "bin/runeisa.rbc"], ["check-isa"], ["isa"]),
       hostProgram "mlton"
         ("mlton", "bin/runeisa-mlton --root . --check && exec bin/runeisa-mlton --test", ["bin/runeisa-mlton"],
          ["check-isa"], ["isa"])]

  val make =
    Test.describe ""
     [lsp, compilerState, isa,
      (* what make bench-coverage ran *)
      Test.describe "benchmarks"
        [program ("coverage", "exec bin/runevm build/bench-coverage.rbc --check", ["bin/runevm", "build/bench-coverage.rbc"],
                  ["bench-coverage"], ["perf"])],
     (* make's own steps, each with what its target needs made first, so
        that two steps that run at once never make one file *)
     Test.describe "make"
      [Test.needs ["bin/rune", "bin/rune-stack", "bin/runedoc"]
         (some ("check-docs-generated", ["docs"], ["doc"])),
       (* the oracle's focus and store runs (tests/lsp/README.md), each
          about 700 to 900 s of CPU: nightly, since what they answer is the
          walk's byte for byte (the testing-time roadmap's E6), and the walk
          is make check's, in parts (lspOracle below) *)
       target ("test-lsp-oracle-focus", 3600, {cpus = 1, memory = 4500, pools = [], after = [], tags = ["nightly", "campaign-only"],
                                              components = ["lsp"]}),
       target ("test-lsp-oracle-store", 3600, {cpus = 1, memory = 4500, pools = [], after = [], tags = ["nightly", "campaign-only"],
                                              components = ["lsp"]}),
       (* the scale target (D28): what the load cannot move in make check,
          its times in the tag measure; it and the oracle's nightly run each
          remake the one store build/lsp/scale/store, so they share the pool
          lsp-scale and never run at once (the times run alone) *)
       Test.needs (scaleFixtures @ ["bin/rune", "bin/rune-lsp-plan-bench.rbc", "bin/rune-lsp-oracle.rbc"])
         (step ("test-lsp-scale", {cpus = 1, memory = 4000, pools = ["lsp-scale"], after = []}, [], ["lsp"])),
       Test.needs (scaleFixtures @ ["bin/rune", "bin/runelsp", "bin/runelsp.rbc", "bin/rune-lsp-replay.rbc", "bin/rune-lsp-plan-bench.rbc",
                                    "bin/rune-lsp-oracle.rbc"])
         (timing ("test-lsp-scale-times", 3600, 4000, ["lsp"])),
       Test.needs ["build/lsp/scale/f100k/fixture.json", "bin/rune", "bin/rune-lsp-oracle.rbc"]
         (target ("test-lsp-scale-oracle", 7200, {cpus = 1, memory = 6000, pools = ["lsp-scale"], after = [], tags = ["nightly"],
                                                  components = ["lsp"]})),
       (Test.requires ["oracle-corpora"] o Test.needs ["bin/rune", "bin/runevm", "bin/rune-lsp-oracle.rbc"])
         (target ("test-lsp-oracle-corpora", 21600, {cpus = 1, memory = 16000, pools = [], after = [], tags = ["nightly"],
                                                     components = ["lsp"]})),
       Test.needs ["bin/rune-codecs", "bin/rune", "bin/runevm"]
         (alone ("check-codecs", [], ["compiler"]))]]

  (* what make check-tools built that no other test runs, each a test that
     it builds (the runner's make makes it first; testing-time M8): the
     builder compiled by Rune, the server's contexts tool, the VMs of the JIT
     and of its optimiser, and the benchmarks' counter *)
  val built =
    Test.describe "built"
      (List.map (fn (target, component) =>
                   Test.tag "check" (Test.tag ("component:" ^ component)
                     (Test.needs [target]
                        (Test.it (OS.Path.file target)
                           {program = "/bin/sh", args = ["sh", "-c", "test -e " ^ target], env = NONE, dir = SOME ".",
                            stdin = NONE, timeout = Time.fromSeconds 60, cap = 0, cpus = 1, memory = 100, pools = [],
                            exclusive = false, after = [], judge = judge} : Run.command Test.tree))))
         [("bin/rune-build.rbc", "build"), ("bin/rune-lsp-contexts.rbc", "lsp"), ("bin/runevm-jit", "runtime/jit"),
          ("bin/runevm-opt", "runtime/jit"), ("build/bench-counts.rbc", "perf")])

  (* The oracle's walk on the compiler's own build (make
     test-lsp-oracle-walk, tests/lsp/README.md) in parts that run at once,
     `lsp-oracle/walk/FROM`: each compares the checks of the scenarios of
     tests/lsp/oracle/rune.tsv from FROM until the next part's, after the
     kept context's own checks of those before (--from, --until), so that
     each check has the history it has in the whole walk; together they
     compare every check the walk does, and each requires the paths its own
     scenarios take, together the walk's. One job of the whole was 900 s of
     CPU and the longest job of make check (the testing-time roadmap's E1).
     A part is two scenarios, six checks or so, each a fresh analysis of the
     whole build (20 to 30 s), and with its first analysis and the kept
     checks before it, 80 to 210 s. Its heap grows to the 4 GB it may have,
     and the program to 4.5 GB. Its records are the run's
     lsp-oracle/walk-FROM.jsonl *)
  val walkParts =
    [("cold", "placed,walked,cutoff"),
     ("leaf-add", "placed,walked,rebound,cutoff"),
     ("mid-body", "placed,cutoff"),
     ("mid-comment-start", "placed,walked,rebound,cutoff"),
     ("mid-datatype", "placed,walked,rebound,cutoff"),
     ("mid-syntax", "placed,failed"),
     ("leaf-type", "placed,failed"),
     ("cancelled-datatype", "walked,rebound,cancelled,query")]
  fun oracleJudge (r : Supervisor.result, files as {stdout, stderr}) =
    case Run.exitZero (r, files) of
      NONE => NONE
    | SOME (verdict, reason) =>
        let val said = last (15, List.filter (fn l => String.isPrefix "ORACLE" l orelse String.isSubstring "DIFFERS" l
                                                       orelse String.isPrefix "rune-lsp-oracle:" l) (lines stdout @ lines stderr))
        in SOME (verdict, String.concatWith "\n" (reason :: said)) end
  fun walkPart ((from, required), until) =
    Test.it from
      {program = "/bin/sh",
       args = ["sh", "-c", "r=\"$RUNE_TEST_ROOT\"; mkdir -p \"$RUNE_TEST_RUN\"/lsp-oracle;"
                           ^ " exec \"$r\"/bin/runevm --jit=opt --heap-limit 4294967296 \"$r\"/bin/rune-lsp-oracle.rbc"
                           ^ " --lib \"$r\"/lib --build \"$r\"/rune.build --scenarios \"$r\"/tests/lsp/oracle/rune.tsv"
                           ^ " --out \"$RUNE_TEST_RUN\"/lsp-oracle/walk-" ^ from ^ ".jsonl"
                           ^ " --from " ^ from ^ (case until of SOME (next, _) => " --until " ^ next | NONE => "")
                           ^ " --require " ^ required],
       env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 3600, cap = 0, cpus = 1, memory = 4500, pools = [],
       exclusive = false, after = [], judge = oracleJudge} : Run.command Test.tree
  (* The same on four files of a line each, over a store of their own that a
     compile of them makes, from which the units come that no edit touches:
     and again with a line more above the structure, when its unit comes from
     the store too, and the alias's as it was written before; and again with
     the alias made of another structure of one interface, which its client's
     sidecar was not written under *)
  val oracleAlias =
    Test.needs ["bin/rune"]
      (Test.it "alias"
        {program = "/bin/sh",
         args = ["sh", "-c", "r=\"$RUNE_TEST_ROOT\"; o=\"$r\"/tests/lsp/oracle; d=\"$RUNE_TEST_RUN\"/lsp-oracle; mkdir -p \"$d\";"
                             ^ " cp -r \"$o\"/alias \"$d\"/ && for i in 1 2 3; do"
                             ^ " [ $i = 3 ] && echo 'structure S = B' > \"$d\"/alias/alias.sml;"
                             ^ " \"$r\"/bin/rune --units --build \"$d\"/alias/alias.build --cache-dir \"$d\"/alias/store -o \"$d\"/alias/alias.rbc"
                             ^ " && \"$r\"/bin/runevm --jit=opt \"$r\"/bin/rune-lsp-oracle.rbc --lib \"$r\"/lib --build \"$d\"/alias/alias.build"
                             ^ " --scenarios \"$o\"/alias.tsv --out \"$d\"/alias-$i.jsonl --focus --store \"$d\"/alias/store"
                             ^ " --require stored,byneed,loaded || exit 1;"
                             ^ " { echo '(* a line more *)'; cat \"$o\"/alias/defines.sml; } > \"$d\"/alias/defines.sml; done"],
         env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 300, cap = 0, cpus = 1, memory = 1000, pools = [],
         exclusive = false, after = [], judge = oracleJudge} : Run.command Test.tree)
  val lspOracle =
    Test.tag "check"
      ((Components.tag ["lsp"] o Test.needs ["bin/runevm", "bin/rune-lsp-oracle.rbc"])
        (Test.describe "lsp-oracle"
           [Test.describe "walk" (ListPair.map walkPart (walkParts, List.map SOME (List.tl walkParts) @ [NONE])), oracleAlias]))

  (* what tests require of the machine (D18; docs/testing.md, Requirements),
     with scripts/doctor.sh's hints *)
  val capabilities =
    [{name = "python3", probe = "command -v python3", hint = "install python3 (apt, dnf: python3; pacman, brew: python)"},
     {name = "cc", probe = "command -v ${CC:-cc}", hint = "install a C compiler (apt: build-essential; dnf: gcc; pacman: base-devel; brew: gcc)"},
     {name = "sdl3", probe = "test -r \"${RUNE_SDL_NATIVE_LIBRARY:-build/deps/sdl/native/install/lib/libSDL3.so.0}\"", hint = "provision pinned SDL3 or set RUNE_SDL_NATIVE_LIBRARY; docs/ffi/sdl.md"},
     {name = "sdl3-windows32", probe = "test -r \"${RUNE_SDL_WINDOWS32_LIBRARY:-build/deps/sdl/windows32/install/bin/SDL3.dll}\"", hint = "provision pinned Windows32 SDL3 or set RUNE_SDL_WINDOWS32_LIBRARY"},
     {name = "sdl3-windows64", probe = "test -r \"${RUNE_SDL_WINDOWS64_LIBRARY:-build/deps/sdl/windows64/install/bin/SDL3.dll}\"", hint = "provision pinned Windows64 SDL3 or set RUNE_SDL_WINDOWS64_LIBRARY"},
     {name = "libffi", probe = "pkg-config --exists libffi", hint = "install libffi headers and pkg-config for the independent FFI oracle"},
     {name = "ffi-runtime", probe = if RuneForeign.available() then "true" else "false",
      hint = "build the Rune VMs with FFI=yes for native foreign execution"},
     {name = "ffi-linux32", probe = "test -r \"${FFI_LINUX32_PREFIX:-build/deps/libffi/linux32/install}/rune-ffi-dependency.json\" && test -x bin/runevm-ffi32 && test -x bin/runevm-stack-ffi32", hint = "make ffi-libffi-linux32 ffi-portability; native32 execution needs an unrestricted host"},
     {name = "ffi-aarch64", probe = "command -v qemu-aarch64 && test -r \"${FFI_AARCH64_PREFIX:-build/deps/libffi/aarch64/install}/rune-ffi-dependency.json\" && test -x bin/runevm-ffi-aarch64.bin && test -x bin/runevm-stack-ffi-aarch64.bin", hint = "make ffi-libffi-aarch64 ffi-portability; install Clang, target sysroot/binutils and qemu-user"},
     {name = "ffi-ppc64", probe = "command -v qemu-ppc64 && test -r \"${FFI_PPC64_PREFIX:-build/deps/libffi/ppc64/install}/rune-ffi-dependency.json\" && test -x bin/runevm-ffi-ppc64.bin && test -x bin/runevm-stack-ffi-ppc64.bin", hint = "make ffi-libffi-ppc64 ffi-portability; install Clang, target sysroot/binutils and qemu-user"},
     (* the Windows VMs make foreign calls only when built over a provisioned
        libffi; build/foreign-winNN-selected holds the flags they were built with *)
     {name = "ffi-windows32", probe = "grep -qF -- -DRUNE_FFI=1 build/foreign-win32-selected",
      hint = "provision libffi for 32-bit Windows, then build the Windows VMs over it: make ffi-libffi-windows32 windows (docs/ffi/release.md)"},
     {name = "ffi-windows64", probe = "grep -qF -- -DRUNE_FFI=1 build/foreign-win64-selected",
      hint = "provision libffi for 64-bit Windows, then build the Windows VMs over it: make ffi-libffi-windows64 windows (docs/ffi/release.md)"},
     {name = "clang", probe = "command -v ${CLANG:-clang}", hint = "install Clang for independent C frontend comparisons"},
     (* clang's ThreadSanitizer: its runtime library and the terabytes it maps, as scripts/doctor.sh's scope tsan *)
     {name = "tsan", probe = "d=$(mktemp -d) && echo 'int main(void) { return 0; }' > \"$d/t.c\" && ${TSAN_CC:-clang} -fsanitize=thread -pthread -o \"$d/t\" \"$d/t.c\" && \"$d/t\"; r=$?; rm -rf \"$d\"; test $r = 0",
      hint = "install clang with its sanitizers' runtime (apt: clang; dnf, pacman: clang compiler-rt), or name one in TSAN_CC"},
     {name = "windows-sdk", probe = "test -d \"$RUNEFFI_WINDOWS_SDK/um\" && test -d \"$RUNEFFI_MSVC_INCLUDE\"",
      hint = "set RUNEFFI_WINDOWS_SDK and RUNEFFI_MSVC_INCLUDE as described in ffi/win32/README.md"},
     (* registered with the kernel too: a fork by a VM under qemu is an exec
        of its own binary, which hangs where the kernel cannot start it *)
     {name = "qemu", probe = "{ command -v qemu-ppc64 || command -v qemu-ppc64-static; } && [ -e /proc/sys/fs/binfmt_misc/qemu-ppc64 ] && [ -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ]",
      hint = "install qemu-user (apt, dnf: qemu-user) and register it: sudo sh -c 'cat /usr/lib/binfmt.d/qemu-ppc64.conf > /proc/sys/fs/binfmt_misc/register' (and qemu-aarch64.conf)"},
     {name = "windows", probe = "bin/rune-test windows-directory && command -v x86_64-w64-mingw32-gcc",
      hint = "Windows under WSL with interop (RUNE_WINDOWS_DIR names a directory there) and mingw-w64 (apt: gcc-mingw-w64-x86-64 gcc-mingw-w64-i686)"}]
    (* a host, whose build of Rune a test needs (Test.needs bin/rune-HOST) *)
    @ List.map (fn h => {name = h, probe = "test -x " ^ Sh.quote (#program (Hosts.get h)), hint = "run: make hosts HOSTS=" ^ h}) Lang.hosts
    @ [{name = "oracle-corpora", probe = "test -r \"$RUNE_ORACLE_HOL4\" && test -r \"$RUNE_ORACLE_MLTON\"",
        hint = "set RUNE_ORACLE_HOL4 and RUNE_ORACLE_MLTON to the build files of tests/lsp/README.md, Keeping what is computed"}]
    @ [{name = "mlton-sources", probe = "test -r \"${MLTON_SOURCES:-corpus/mlton/mlton}/mlton/mlton-rune.txt\"",
        hint = "bin/rune-build setup-mlton DIR (with make hosts HOSTS=mlton), then set MLTON_SOURCES=DIR"}]
    @ [{name = "perf", probe = "${PERF:-perf} stat -x, -e instructions:u true 2>&1 | grep -q '^[0-9]'",
        hint = "a perf that counts instructions:u here (Ubuntu: linux-tools-$(uname -r); no virtual machine without the processor's counters; PERF names one)"}]
    @ [{name = "strace", probe = "command -v strace", hint = "install strace (apt, dnf, pacman: strace)"}]
    @ [{name = "netns", probe = "unshare -rnm true && command -v tc && command -v ip",
        hint = "Linux with unprivileged user namespaces (sysctl kernel.unprivileged_userns_clone=1; Ubuntu: kernel.apparmor_restrict_unprivileged_userns=0) and iproute2 (apt: iproute2)"}]
    @ [{name="jupyter-client",probe="python3 -c 'import jupyter_client, zmq'",
        hint="install jupyter_client and pyzmq for python3 (Ubuntu: python3-jupyter-client python3-zmq)"}]
    (* the other systems of the libraries' host suites (Tools.hostLibSuites) *)
    @ [{name = "pillow", probe = "python3 -c 'import PIL.Image, PIL.ImageOps'",
        hint = "install Pillow for python3 (apt: python3-pil)"},
       {name = "lcms2", probe = "python3 -c 'import ctypes; ctypes.CDLL(\"liblcms2.so.2\")'",
        hint = "install Little CMS 2 (apt: liblcms2-2); its CMYK oracle reads ghostscript's default_cmyk.icc (apt: libgs-common)"},
       {name = "imagemagick", probe = "command -v convert && command -v identify",
        hint = "install ImageMagick (apt: imagemagick)"},
       {name = "matplotlib", probe = "python3 -c 'import numpy, scipy.stats, matplotlib'",
        hint = "install NumPy, SciPy and Matplotlib for python3 (apt: python3-numpy python3-scipy python3-matplotlib)"},
       (* what tests/lib/opentype/diff_oracles.sml and tests/lib/svg/diff_oracles.sml
          look for before they compare *)
       {name = "fonttools", probe = "test -r /usr/share/fonts && /usr/bin/python3 -c 'import ctypes, fontTools.ttLib; ctypes.CDLL(\"libfreetype.so.6\")'",
        hint = "install fontTools and FreeType for python3, and fonts under /usr/share/fonts "
               ^ "(apt: python3-fonttools libfreetype6 libharfbuzz0b fonts-dejavu fonts-liberation fonts-urw-base35)"},
       (* Java 19 or later: before 19 the bounds of a curve took in its
          control points (JDK-8176501), and Batik's are then not the curve's *)
       {name = "batik", probe = "test -r /usr/share/java/batik-all.jar && test -x /usr/bin/javac && test -x /usr/bin/java"
                                ^ " && /usr/bin/java -XshowSettings:properties -version 2>&1"
                                ^ " | awk '/^ *java.specification.version = / { v = $3 } END { exit !(v >= 19) }'",
        hint = "install Apache Batik and a JDK of Java 19 or later as /usr/bin/java and /usr/bin/javac "
               ^ "(apt: libbatik-java default-jdk; update-alternatives --set java and javac where an older JDK is the default)"},
       {name = "librsvg", probe = "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"librsvg-2.so.2\"); ctypes.CDLL(\"libcairo.so.2\")'",
        hint = "install librsvg and Cairo (apt: librsvg2-2 libcairo2)"},
       {name = "xmllint", probe = "test -x /usr/bin/xmllint", hint = "install xmllint (apt: libxml2-utils)"}]
    @ Hosts.capabilities @ Native.capabilities @ Heap.capabilities @ ScenarioJobs.capabilities @ GMPJobs.capabilities @ TerminalJobs.capabilities @ Models.capabilities @ SchedulerTests.capabilities @ Topology.capabilities
    @ [{name = "grep-pcre", probe = "printf LIST | grep -P '^LIST$'", hint = "GNU grep with PCRE for LAWS_PROGRAMS"}]
    @ HsLang.capabilities @ HsSyntax.capabilities @ HsOracles.capabilities @ HsLazyPorts.capabilities @ PlChecks.capabilities @ ScmChecks.capabilities @ ClChecks.capabilities @ HsOracles2010.capabilities @ HsFfiJobs.capabilities

  (* each file of expectations read by the one engine (docs/testing.md,
     Expectations): it parses, and its skips name programs that are there.
     The command does nothing; the judge reads the file *)
  fun expectations (name, file, components, paths) =
    Test.tag "check"
      (Components.tag components
        (Test.it name
           {program = "/bin/sh", args = ["sh", "-c", "true"], env = NONE, dir = SOME ".", stdin = NONE,
            timeout = Time.fromSeconds 60, cap = 0, cpus = 1, memory = 10, pools = [], exclusive = false, after = [],
            judge = fn _ =>
              let
                val ls = Expectations.read file
                val stale = case paths of
                              NONE => []
                            | SOME ps => Expectations.stale (ls, {ways = [], paths = ps, used = [], today = "0000-00-00"})
              in
                case stale of
                  [] => NONE
                | _ => SOME ("FAIL", "stale: " ^ String.concatWith "\n  " (List.map Expectations.describe stale))
              end
              handle Expectations.Parse m => SOME ("FAIL", m)} : Run.command Test.tree))

  (* a list of programs that a suite runs nightly names programs there are,
     the way it names: tests/lang/gc-nightly.txt those of tests/lang
     (tests/runner/lang.sml), tests/lang/levels-nightly.txt those of
     tests/lang and tests/perf in levels, units or units-stack, compiles or
     nightly (tests/runner/oracles.sml); tests/native-left.txt programs that
     aot, levels or native-left makes native (tests/runner/nativeleft.sml); and
     tests/lib/quick.txt, the tier quick's smoke test of each library, tests
     of lib, one a library (tests/runner/tools.sml) *)
  fun listed (name, file, components, stale) =
    Test.tag "check"
      (Components.tag components
        (Test.it name
           {program = "/bin/sh", args = ["sh", "-c", "true"], env = NONE, dir = SOME ".", stdin = NONE,
            timeout = Time.fromSeconds 60, cap = 0, cpus = 1, memory = 10, pools = [], exclusive = false, after = [],
            judge = fn _ => case stale () of [] => NONE | bad => SOME ("FAIL", file ^ ": " ^ String.concatWith "\n  " bad)}
           : Run.command Test.tree))
  val gcNightly =
    listed ("gc-nightly", "tests/lang/gc-nightly.txt", ["lang"], fn () =>
      List.map (fn n => "not a program of tests/lang: " ^ n)
        (List.filter (fn n => not (List.exists (fn p => p = n) Lang.langPrograms)) Lang.gcNightly))
  val levelsNightly =
    listed ("levels-nightly", "tests/lang/levels-nightly.txt", ["lang", "perf"], fn () =>
      List.mapPartial (fn (suite, n) =>
                         if not (List.exists (fn s => s = suite) ["levels", "units", "units-stack"]) then SOME ("not a suite: " ^ suite)
                         else if not (List.exists (fn src => Oracles.name src = n) Oracles.langPerf)
                         then SOME ("not a program of tests/lang or tests/perf: " ^ n)
                         else NONE)
                      Oracles.heavy)
  val nativeLeft =
    listed ("native-left", NativeLeft.file, ["compiler"], fn () =>
      let
        val programs = List.map NativeLeft.nameOf ("tests/register/dead-roots.sml" :: Oracles.langPerf @ Oracles.aotSrcs @ Oracles.fiberSrcs)
                       @ List.map (fn k => "fibers/" ^ k) Fibers.leftPrograms @ List.map (ExampleProjects.name o #build) Tools.leftExamples
      in
        List.mapPartial (fn {program = n, ...} : NativeLeft.line =>
                           if List.exists (fn p => p = n) programs then NONE else SOME ("not a program of levels, aot or native-left: " ^ n))
                        (NativeLeft.lines ())
      end
      handle NativeLeft.Bad why => [why])
  val libQuick =
    listed ("lib-quick", "tests/lib/quick.txt", ["build"], fn () =>
      let
        val paths = List.map #path (Test.leaves Tools.tree)
        fun library n = case String.tokens (fn c => c = #"/") n of
                          [_] => n
                        | ps => String.concatWith "/" (List.take (ps, length ps - 1))
        fun second (n, (seen, bad)) =
          if List.exists (fn l => l = library n) seen then (seen, bad @ ["a second test of " ^ library n ^ ": " ^ n])
          else (library n :: seen, bad)
      in
        List.mapPartial (fn n => if List.exists (fn p => p = "lib/" ^ n) paths then NONE else SOME ("not a test of lib: " ^ n))
                        Tools.libQuick
        @ #2 (List.foldl second ([], []) Tools.libQuick)
      end)

  val expected =
    Test.describe "expectations"
      [gcNightly, levelsNightly, nativeLeft, libQuick,
       expectations ("native-skip", "tests/native-skip.txt", ["lang"], SOME Lang.langPrograms),
       expectations ("basis-deviations", "tests/basis/deviations.txt", ["basis"], NONE),
       expectations ("windows-skip", "tests/windows-skip.txt", ["windows", "lang"], SOME Lang.langPrograms),
       expectations ("portability-skip", "tests/portability-skip.txt", ["lang"], SOME Lang.langPrograms),
       expectations ("escape-skip", "tests/escape-skip.txt", ["lang"], SOME Lang.langPrograms),
       expectations ("mlton-skip", "tests/external/mlton-skip.txt", ["hosts"], NONE),
       expectations ("lib-deviations", "tests/lib/deviations.txt", ["hosts"], NONE),
       expectations ("quarantine", "tests/runner/quarantine.txt", ["build"], NONE)]

  (* MLton's compiler, 606 files that are not Rune's own, made by bin/rune at
     both levels and run (MLtonMade; docs/testing.md, MLton made by Rune):
     -O2 with every pass linted. No host's test: it needs MLton's sources
     and no MLton *)
  val mltonMade =
    Test.tag "nightly" (Components.tag ["compiler"] (Test.requires ["mlton-sources"]
      (Test.needs ["bin/rune-external", "bin/rune.rbc", "bin/runevm"] (Test.describe "mlton-made"
        (List.map (fn (name, args, seconds, memory) =>
           Test.it name
             {program = Sh.fromRoot "bin/rune-external", args = "rune-external" :: "mlton-made" :: args,
              env = NONE, dir = SOME Sh.root, stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = 1, memory = memory,
              pools = [], exclusive = false, after = [], judge = Run.exitZero} : Run.command Test.tree)
           [("O1", ["-O1"], 3600, 7500), ("O2", ["--lint", "2", "-O2"], 7200, 11500)])))))

  val matrixFaults = Test.tag "check" (Components.tag ["basis", "hosts"]
      (Test.requires ["grep-pcre"] (Test.describe "runner" [LibHosts.job ("matrix-controller-faults", ["matrix-controller-faults"], [], 300)])))
  (* a filtered run makes what its tests need and no more (testing-time's
     M8): what a dry run of heap/* and of one program of tests/lang on the
     VM of gcbits would make; the VM that a program runs on in an oracle and
     in a way of rhc's; and the frozen Basis, for those that count on its
     units *)
  val dryRunNeeds =
    Test.tag "check" (Components.tag ["runner"] (Test.describe "runner"
      [Test.it "dry-run-needs"
        {program = "/bin/sh",
         args = ["sh", "-c",
                 "t=\"$RUNE_TEST_ROOT\"/bin/rune-test; cd \"$RUNE_TEST_ROOT\" || exit 1\n"
                 ^ "made () { sed -n 's/^make \\([^ ]*\\)  (.*/\\1/p' | tr '\\n' ' '; }\n"
                 ^ "h=$(\"$t\" run --dry-run 'heap/*' | made) || exit 1\n"
                 ^ "case \" $h\" in *' bin/rune-heap-check '*) ;; *) echo \"FAIL heap/* would not make bin/rune-heap-check: $h\";; esac\n"
                 ^ "case \" $h\" in *' bin/rhc '*) echo \"FAIL heap/* would make bin/rhc: $h\";; esac\n"
                 ^ "g=$(\"$t\" run --dry-run 'lang/register-gcbits/basis.array_ops' | made) || exit 1\n"
                 ^ "test \"$g\" = 'bin/rune bin/runevm-gcbits ' || echo \"FAIL lang/register-gcbits/basis.array_ops would make $g\"\n"
                 ^ "l=$(\"$t\" run --dry-run levels/tak | made) || exit 1\n"
                 ^ "case \" $l\" in *' bin/rune-stack '*'bin/runevm-stack '*) ;; *) echo \"FAIL levels/tak would not make the stack's compiler and VM: $l\";; esac\n"
                 ^ "s=$(\"$t\" run --dry-run hs/lang/test/cls.fixity.inclass | made) || exit 1\n"
                 ^ "case \" $s\" in *' bin/runevm-stack '*) ;; *) echo \"FAIL hs/lang/test/cls.fixity.inclass would not make the stack VM: $s\";; esac\n"
                 ^ "set -- incremental/S1 cache-random/compiler compiler-mutants/cache-C8 scenarios/dist/frozen\n"
                 ^ "c=$(\"$t\" run --dry-run \"$@\") || exit 1\n"
                 ^ "for f; do echo \"$c\" | grep \"^run $f .* lib/cache/indexes[ )]\" > /dev/null || echo \"FAIL $f does not need lib/cache/indexes\"; done\n"],
         env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 300, cap = 0, cpus = 1, memory = 300,
         pools = [], exclusive = false, after = [], judge = Sh.failLines} : Run.command Test.tree]))
  (* the run's make (Run.prepare), in a tree of its own (--root) whose
     Makefile makes the two targets of lang/register-gcbits/basis.array_ops
     (as runner/dry-run-needs has them): one made while the other's recipe
     has half a line out, as MLKit writes "[reading source file: F" and "]"
     apart, is made all the same; and one make could not make is said with
     the error of its recipe, not the end of make's output, the other's 30
     lines after it (nightly 49151800718: bin/runeffi beside MLKit's build). The test of that tree then fails, which is
     not looked at. *)
  val makeReport =
    Test.tag "check" (Components.tag ["runner"] (Test.describe "runner"
      [Test.it "make-report"
        {program = "/bin/sh",
         args = ["sh", "-c",
                 "t=\"$RUNE_TEST_ROOT\"/bin/rune-test\n"
                 ^ "run () { mkdir -p \"$1/bin\" && (cd \"$RUNE_TEST_ROOT\" && \"$t\" run --root \"$1\" --out \"$1/out\" --history \"$1/history.tsv\" -j 2 'lang/register-gcbits/basis.array_ops') > \"$1/run.out\" 2>&1; }\n"
                 ^ "said () { tr '\\n' '|' < \"$1/run.out\" | cut -c 1-1500; }\n"
                 ^ "a=$PWD/made; mkdir -p \"$a/bin\" || exit 1\n"
                 ^ "printf '#!/bin/sh\\nexit 1\\n' > \"$a/bin/rune\"\n"
                 ^ "printf '%s\\n' 'bin/runevm-gcbits: ; @printf \"[reading source file:\\tx\"; sleep 4; printf \"]\\n\"; touch $@' 'bin/rune: | later' 'later: ; @sleep 1' '.PHONY: later' > \"$a/Makefile\"\n"
                 ^ "run \"$a\"\n"
                 ^ "grep -q '^rune-test: made in' \"$a/run.out\" || echo \"FAIL a target made while another recipe had half a line out was not taken as made: $(said \"$a\")\"\n"
                 ^ "b=$PWD/failed; mkdir -p \"$b\" || exit 1\n"
                 ^ "printf '%s\\n' 'bin/runevm-gcbits: ; @sleep 3; i=0; while [ $$i -lt 30 ]; do i=$$((i+1)); echo \"noise $$i\"; done; touch $@' 'bin/rune: ; @echo \"compiling the compiler\"; echo \"rune.sml:1.1 Error: the error itself\" >&2; exit 3' > \"$b/Makefile\"\n"
                 ^ "run \"$b\"\n"
                 ^ "grep -q '^rune-test: make could not make bin/rune;' \"$b/run.out\" && grep -q 'the error itself' \"$b/run.out\" && grep -q '\\*\\*\\* \\[Makefile:2: bin/rune\\] Error 3' \"$b/run.out\" || echo \"FAIL a target make could not make was not said with its recipe's error: $(said \"$b\")\"\n"],
         env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 300, cap = 0, cpus = 1, memory = 300,
         pools = [], exclusive = false, after = [], judge = Sh.failLines} : Run.command Test.tree]))
  val checkRequirements = List.foldl (fn (tag, tree) => Test.tag tag tree)
    (Test.describe "runner" [LibHosts.job ("check-requirements", ["check-requirements"], [], 300)])
    ["check", "quick", "component:build"]
  (* the runner's command line runs nothing it was not asked to (Inventory.cli);
     not quick's: 3.8 to 5.8 s of CPU by the load (2026-12-13), past its 5 s *)
  val cliCheck = Test.tag "check" (Components.tag ["runner"]
    (Test.describe "runner" [LibHosts.job ("cli", ["runner-cli"], [], 500)]))
  (* what the inventory lists tests from (Cli.mainWith's listed): a test
     that reads the whole inventory in a nested bin/rune-test needs it made *)
  val inventoryMade = ["build/basis-examples/.done", "build/laws/.done"]
  (* the map of the tree's paths to components holds: every path git
     tracks in one, every test in one it names (docs/testing.md,
     Components) *)
  val componentsCheck = Test.tag "check" (Components.tag ["build", "runner"]
    (Test.describe "runner" [Test.needs inventoryMade (LibHosts.job ("components", ["components"], [], 1500))]))
  (* the levels hold: milestone within campaign within nightly, and
     milestone within its budget (docs/testing.md, Levels); not quick's:
     3.9 to 5.5 s of CPU by the load (2026-12-13), past its 5 s *)
  val levelsCheck = Test.tag "check" (Components.tag ["build", "runner"]
    (Test.describe "runner" [Test.needs inventoryMade (LibHosts.job ("levels", ["levels"], [], 1500))]))
  (* the pull-request check's shards of the level campaign hold each test
     once and are balanced (docs/testing.md, CI; .github/workflows/check.yml) *)
  val shardsCheck = Test.tag "check" (Components.tag ["build", "runner"]
    (Test.describe "runner" [Test.needs inventoryMade (LibHosts.job ("shards", ["shards", "--level", "campaign", "--count", "12"], [], 1500))]))
  (* the levels' rule (docs/testing.md, Levels; Levels.kind): to the level
     milestone, the compiles of tests/lang and tests/errors, its default way
     and native code's are always in the base, the differential checks and the stack's
     way (`test`) go with their program (a check's cheap part, P@compiles,
     too), tests/lang's other ways are named or out, and every other test
     is small *)
  val differential = ["levels", "units", "units-stack", "positions", "register"]
  fun levelKind path =
    case String.fields (fn c => c = #"/") path of
      "lang" :: way :: program :: _ =>
        if way = "register" orelse way = "native" orelse way = "typecheck" then Levels.Always
        else if way = "test" then Levels.Way program
        else Levels.Other
    | [suite, name] =>
        if List.exists (fn d => d = suite) differential andalso not (String.isPrefix "@" name)
        then Levels.Check (hd (String.fields (fn c => c = #"@") name))
        else if suite = "jit" andalso (String.isPrefix "tests_lang_" name orelse String.isPrefix "tests_perf_" name)
        then Levels.Check (String.extract (name, 11, NONE))
        else if suite = "compile" orelse suite = "errors" then Levels.Always
        else Levels.Small
    | suite :: _ => if suite = "compile" orelse suite = "errors" then Levels.Always else Levels.Small
    | [] => Levels.Small
  (* a host's test: one that needs a compiler other than Rune's, by the
     capability of a host (Lang.hosts, Hosts.capabilities) or a tag
     host:NAME *)
  fun levelHost {tags, requires} =
    List.exists (fn r => List.exists (fn h => h = r) Lang.hosts orelse String.isPrefix "host:" r) requires
    orelse List.exists (fn t => String.isPrefix "host:" t) tags
  val levelRules = {kind = levelKind, host = levelHost} : Levels.rules
  (* built when asked, not when the runner starts: a command of a job
     (bin/rune-test hs-roundtrip-one ...) needs none of it *)
  fun tests () =
    Test.describe "" [make, built, lspOracle, mltonMade, expected, Lang.tests (), Concurrency.tree, VMState.tree (), VMFiles.tree, IoTests.tree (), Components.tag ["basis"] (Basis.tree ()), Laws.tree (), LibHosts.tree, HostChecks.tree, BuildChecks.tree, BuildChecks.tools (), Migration.tree, Components.tag ["native"] Native.tree, Heap.tree, HostLaws.tree (), matrixFaults, checkRequirements, dryRunNeeds, makeReport, cliCheck, componentsCheck, levelsCheck, shardsCheck, DocChecks.tree, Mutants.tree (), Matrix.tree (), Matrix.faults, Components.tag ["perf"] (Benchmarks.tree ()), Components.tag ["build"] (ScenarioJobs.tree ()), Components.tag ["basis"] IntInfJobs.tree, Components.tag ["perf"] MeasurementJobs.tree, Components.tag ["basis"] GMPJobs.tree, WindowsJobs.tree (), WindowsJobs.faults, Oracles.tree, Tools.tree, PlChecks.tree (), ScmChecks.tree (), ClChecks.tree (), HsCore.tree (), TerminalJobs.tree, Protocols.tree, Components.tag ["runtime"] Portability.tree, Components.tag ["runtime"] Topology.tree, Components.tag ["ffi"] ForeignModelJobs.tree, Components.tag ["ffi"] FfiJobs.tree, Components.tag ["runner"] Canary.tests, CompilerMutants.tree (), HsLang.tree (), HsRoundTrip.tree (), HsConformance.tree (), HsSyntax.tree (), HsNames.tree (), HsMutants.tree (), HsMeta.tree (), HsGen.tree (), HsReduce.tree (), HsInterpVm.tree (), HsOracles.tree (), HsOracles2010.tree (), HsLibrary.tree (), HsPerf.tree (), HsLintJobs.tree (), HsRhcCorpus.tree (), HsRhcCorpus2010.tree (), HsLazyPorts.tree (), HsCorpusRun.tree (), HsUnits.tree (), Thunks.tree, Fibers.tree, Fibers.leftTree, NativeLines.tree, Concurrent.tree, HsSnapshotJobs.tree (), HsIfaceJobs.tree (), HsDesugarJobs.tree (), HsSimplifyJobs.tree (), HsSimplifyFigures.tree (), HsStanding.tree (), HsLanguageJobs.tree (), HsGuards.tree (), HsFfiJobs.tree (), Scale.tree ()]

  fun requirements () =
    let val rows = Test.leaves (tests ())
        fun need (ok, why) = if ok then () else raise Fail ("check requirements: " ^ why)
        fun meta name = case List.find (fn {path, ...} => path = name) rows of
            SOME {meta, ...} => meta | NONE => raise Fail ("missing inventory case: " ^ name)
        fun has tag (m : Test.meta) = List.exists (fn t => t = tag) (#tags m)
        val check = TestFilter.parse "tag:check"
        val checked = List.filter (fn {path, meta, ...} => TestFilter.matches check {path = path, tags = #tags meta}) rows
        val nativeWindows = List.filter (fn {meta, ...} =>
              List.exists (fn name => name = "windows" orelse name = "windows-installer") (#requires meta)) checked
        val () = need (null nativeWindows, "portable tier selects native Windows: " ^ String.concatWith "," (List.map #path nativeWindows))
        val windows = meta "scenarios/dist/windows"
        val () = List.app (fn tag => need (has tag windows, "Windows installer lost its " ^ tag ^ " selection"))
                   ["test-dist", "test-windows", "nightly", "windows", "vm"]
        val () = need (List.exists (fn name => name = "windows-installer") (#requires windows), "Windows installer lost its capability")
        val () = List.app (fn name => need (has "check" (meta ("scenarios/dist/" ^ name)), "portable distribution case left check: " ^ name))
                   ["prepare", "archives", "metadata", "installer", "binaries", "faults"]
        (* D6 of docs/plans/testing/testing-time.md: make check and the
           levels below the nightly need no system but Rune, so that no test
           of check is a host's (levelHost): each is in its host suite. A
           test that has a host's build made is in a host suite too, or a
           level without the hosts would build the host's. *)
        fun hostBuild target =
          target = "host-builds"
          orelse List.exists (fn h => target = h orelse List.exists (fn p => String.isPrefix (p ^ h) target)
                                                       ["bin/rune-", "bin/runeisa-", "bin/runeffi-", "bin/runedoc-"])
                   Lang.hosts
        fun inSuite (m : Test.meta) = levelHost {tags = #tags m, requires = #requires m}
        fun some rows = Int.toString (length rows) ^ ", as "
                        ^ String.concatWith ", " (List.map #path (List.take (rows, Int.min (3, length rows))))
        val hosted = List.filter (fn {meta, ...} => inSuite meta) checked
        val () = need (null hosted, "tests of check need a host: " ^ some hosted)
        val building = List.filter (fn {meta, ...} => List.exists hostBuild (#needs meta) andalso not (inSuite meta)) rows
        val () = need (null building, "tests outside the hosts' suites have a host's build made: " ^ some building)
        val () = List.app (fn name => let val m = meta ("kernel/" ^ name)
                   in need (has "check" m andalso List.exists (fn name => name = "jupyter-client") (#requires m), "notebook peer lost its check requirement") end)
                   ["notebook-pipe", "notebook-connection"]
        val dir = Sh.run ^ "/check-requirements"
        val () = Sh.mkdirs (dir ^ "/bin")
        val python = dir ^ "/bin/python3"
        val () = Sh.write (python, "#!/bin/sh\nexit 1\n")
        val () = Posix.FileSys.chmod (python, Posix.FileSys.S.irwxu)
        val status = Children.exec Subprocess.unlimited (Sh.setEnv ("PATH", dir ^ "/bin:" ^ Sh.env ("PATH", "")))
             {cmd = ["sh", Sh.fromRoot "scripts/doctor.sh", "--quiet", "--scope", "check"], dir = SOME Sh.root,
              stdin = "", stdout = dir ^ "/doctor.out", stderr = dir ^ "/doctor.err", timeout = 30}
        val diagnostic = Sh.read (dir ^ "/doctor.out")
        val () = need (status = 1 andalso String.isSubstring "jupyter-client" diagnostic andalso String.isSubstring "cannot import" diagnostic,
                       "doctor accepted a Python without the independent notebook peer")
    in Sh.say "PASS portable check inventory, the hosts in their suites and missing notebook peer preflight\n" end

  (* the runner's command line, on the two tests of the display fixture
     (tests/runner/displayfixture.sml, Cli.main): no words, --help or -h
     anywhere, and an option it does not know run nothing *)
  fun cli () =
    let
      fun need (ok, why) = if ok then () else raise Fail ("runner cli: " ^ why)
      val dir = Sh.run ^ "/runner-cli"
      val () = (Sh.rmTree dir; Sh.mkdirs dir)
      val vm = Sh.fromRoot "bin/runevm"
      val rbc = dir ^ "/display.rbc"
      val compiled = Sh.exec {cmd = [Sh.fromRoot "bin/rune", "--library", "test/runner", "--library", "test/unit",
                                     Sh.fromRoot "tests/runner/displayfixture.sml", "-o", rbc],
                              dir = SOME Sh.root, stdin = "", stdout = dir ^ "/compile.log", stderr = dir ^ "/compile.log", timeout = 300}
      val () = need (compiled = 0, "the fixture does not compile: " ^ Sh.firstNonEmpty (dir ^ "/compile.log"))
      (* each in a directory of its own, where a run would leave tests/out
         and build/test-history.tsv *)
      fun invoke (name, args) =
        let
          val here = dir ^ "/" ^ name
          val () = Sh.mkdirs here
          val status = Sh.execEnv (Sh.setEnv ("DISPLAY_VM", vm) o Sh.setEnv ("DISPLAY_PAYLOAD", rbc))
                         {cmd = [vm, rbc] @ args, dir = SOME here, stdin = "", stdout = here ^ "/out", stderr = here ^ "/err", timeout = 60}
          val ran = Sh.exists (here ^ "/tests/out") orelse Sh.exists (here ^ "/build")
        in {status = status, out = Sh.read (here ^ "/out"), err = Sh.read (here ^ "/err"), ran = ran} end
      fun refused (name, args, status, stream, text) =
        let val r = invoke (name, args)
        in
          need (#status r = status, String.concatWith " " ("rune-test" :: args) ^ " ended " ^ Int.toString (#status r)
                                    ^ ", not " ^ Int.toString status);
          need (String.isSubstring text (if stream = "out" then #out r else #err r),
                String.concatWith " " ("rune-test" :: args) ^ " did not say " ^ text);
          need (not (#ran r), String.concatWith " " ("rune-test" :: args) ^ " ran tests")
        end
      val () = refused ("nothing", [], 2, "err", "usage: rune-test")
      val () = refused ("run-help", ["run", "--help"], 0, "out", "usage: rune-test")
      val () = refused ("h", ["-h"], 0, "out", "usage: rune-test")
      val () = refused ("filter-help", ["run", "display/*", "-j", "1", "--help"], 0, "out", "usage: rune-test")
      val () = refused ("unknown", ["run", "display/*", "--bogus"], 2, "err", "no option --bogus")
      val () = refused ("unknown-j", ["run", "-j8"], 2, "err", "no option -j8")
      (* and what it knows still works *)
      val listed = invoke ("list", ["list", "--tier", "nothing-has", "-j", "1"])
      val () = need (#status listed = 0 andalso String.isSubstring "0 tests" (#out listed), "list with options it knows failed")
      val passes = invoke ("run", ["run", "display/passes", "-j", "1", "--keep"])
      val () = need (#status passes = 0 andalso #ran passes, "run display/passes did not run and pass")
    in Sh.say "PASS runner command line: no words, --help, -h and unknown options run nothing\n" end
end

(* laws-one RBC STRUCTURE is the command of a job of the laws
   (tests/runner/laws.sml); every other command is the runner's *)
val () =
  case CommandLine.arguments () of
    ["laws-one", rbc, st] => Laws.one (rbc, st)
  | ["matrix-controller-faults"] => MatrixFaults.one ()
  | ["check-requirements"] => Inventory.requirements ()
  | ["runner-cli"] => Inventory.cli ()
  | args =>
      case BuildChecks.command args of SOME action => action () | NONE =>
      case Workers.command args of SOME action => action () | NONE =>
      case Concurrency.command args of SOME action => action () | NONE =>
      case VMState.command args of SOME action => action () | NONE =>
      case VMFiles.command args of SOME action => action () | NONE =>
      case PlChecks.command args of SOME action => action () | NONE =>
      case ScmChecks.command args of SOME action => action () | NONE =>
      case ClChecks.command args of SOME action => action () | NONE =>
      case Scale.command args of SOME action => action () | NONE =>
      case Gate.command args of SOME action => action () | NONE =>
      case HsOracles.command args of SOME action => action () | NONE =>
      case HsOracles2010.command args of SOME action => action () | NONE =>
      case HsRhcCorpus.command args of SOME action => action () | NONE =>
      case HsRhcCorpus2010.command args of SOME action => action () | NONE =>
      case HsLazyPorts.command args of SOME action => action () | NONE =>
      case HsCorpusRun.command args of SOME action => action () | NONE =>
      case HsChecks.command args of SOME action => action () | NONE =>
      case CompilerMutants.command args of SOME action => action () | NONE =>
      case Guard.command args of SOME action => action () | NONE =>
      case HsSyntax.command args of SOME action => action () | NONE =>
      case HsNames.command args of SOME action => action () | NONE =>
      case HsLibrary.command args of SOME action => action () | NONE =>
      case HsMutants.command args of SOME action => action () | NONE =>
      case HsMeta.command args of SOME action => action () | NONE =>
      case HsGen.command args of SOME action => action () | NONE =>
      case HsReduce.command args of SOME action => action () | NONE =>
      case HsInterpVm.command args of SOME action => action () | NONE =>
      case HsDesugarJobs.command args of SOME action => action () | NONE =>
      case HsSimplifyJobs.command args of SOME action => action () | NONE =>
      case HsSimplifyFigures.command args of SOME action => action () | NONE =>
      case HsPerf.command args of SOME action => action () | NONE =>
      case HsGuards.command args of SOME action => action () | NONE =>
      case HsLintJobs.command args of SOME action => action () | NONE =>
      case HsSnapshotJobs.command args of SOME action => action () | NONE =>
      case HsIfaceJobs.command args of SOME action => action () | NONE =>
      case HsStanding.command args of SOME action => action () | NONE =>
      case WindowsJobs.command args of SOME action => action () | NONE =>
      case TerminalJobs.command args of SOME action => action () | NONE =>
      case Benchmarks.command args of SOME action => action () | NONE =>
      case ScenarioJobs.command args of SOME action => action () | NONE =>
      case HostLaws.command args of
        SOME f => f ()
      | NONE =>
      case Native.command args of
        SOME f => f ()
      | NONE =>
      case Heap.command args of
        SOME f => f ()
      | NONE =>
      case Topology.command args of
        SOME f => f ()
      | NONE =>
      case Migration.command args of
        SOME f => f ()
      | NONE =>
      case HostChecks.command args of
        SOME f => f ()
      | NONE =>
      case LibHosts.command args of
        SOME f => f ()
      | NONE =>
      case Oracles.command args of
        SOME f => f ()
      | NONE =>
      case Thunks.command args of
        SOME f => f ()
      | NONE =>
      case Fibers.command args of
        SOME f => f ()
      | NONE =>
      case NativeLines.command args of
        SOME f => f ()
      | NONE =>
      case Concurrent.command args of
        SOME f => f ()
      | NONE =>
      case HsLang.command args of
        SOME f => f ()
      | NONE =>
      case HsRoundTrip.command args of
        SOME f => f ()
      | NONE =>
      case HsConformance.command args of
        SOME f => f ()
      | NONE =>
          case Tools.command args of
            SOME f => f ()
          | NONE =>
          case HsCore.command args of
            SOME f => f ()
          | NONE =>
          case HsUnits.command args of
            SOME f => f ()
          | NONE =>
          case HsLanguageJobs.command args of
            SOME f => f ()
          | NONE =>
          case HsFfiJobs.command args of
            SOME f => f ()
          | NONE => case Protocols.command args of
                      SOME f => f ()
                    | NONE =>
                  case Portability.command args of
                    SOME f => f ()
                  | NONE => Cli.mainWith {tests = Inventory.tests, capabilities = Inventory.capabilities,
                                            quarantine = "tests/runner/quarantine.txt",
                                            components = "tests/runner/components.tsv",
                                            levels = {file = "tests/runner/levels.tsv", rules = Inventory.levelRules},
                                            (* the Makefile's targets that run a rule every time:
                                               every phony target with a recipe that a file names
                                               (the distribution's VMs on the GMPs their rules
                                               build, which build-gmp makes only when not fresh) *)
                                            forced = ["FORCE", "gmp-force", "foreign-select", "foreign-win-select",
                                                      "gmp-dep-dist-native", "gmp-dep-portability", "gmp-dep-windows"],
                                            (* what the inventory reads to know its tests *)
                                            listed = ["build/basis-examples/.done", "build/laws/.done"]}
