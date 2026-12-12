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

  (* a make of a target: a test of the tier check with `tags` besides, that
     covers the paths `covers` names (for --affected; a step that covers
     none is selected by every change) *)
  fun target (name, seconds, {cpus, memory, pools, after, tags, covers}) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.it name
         {program = "/bin/sh",
          args = ["sh", "-c", "exec \"${MAKE:-make}\" --no-print-directory " ^ name ^ " JOBS=\"$RUNE_TEST_CPUS\""],
          env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = cpus,
          memory = memory, pools = pools, exclusive = false, after = after,
          judge = judge} : Run.command Test.tree)
      (tags @ List.map (fn g => "covers:" ^ g) covers)

  (* a make of a target that measures time: in the tag measure, which no
     tier holds (docs/testing.md, Tiers), and alone on the machine, as
     every timing is *)
  fun timing (name, seconds, memory, covers) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.it name
         {program = "/bin/sh",
          args = ["sh", "-c", "exec \"${MAKE:-make}\" --no-print-directory " ^ name ^ " JOBS=\"$RUNE_TEST_CPUS\""],
          env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds seconds, cap = 0, cpus = 1,
          memory = memory, pools = [], exclusive = true, after = [], judge = judge} : Run.command Test.tree)
      ("measure" :: List.map (fn g => "covers:" ^ g) covers)

  fun step (name, {cpus, memory, pools, after}, tags, covers) =
    target (name, 3600, {cpus = cpus, memory = memory, pools = pools, after = after, tags = "check" :: tags, covers = covers})
  fun lang (name, more, after, covers) =
    step (name, {cpus = wide, memory = 2000, pools = "lang" :: more, after = after}, [], covers)
  fun alone (name, tags, covers) = step (name, {cpus = 1, memory = 500, pools = [], after = []}, tags, covers)
  fun some (name, tags, covers) = step (name, {cpus = few, memory = 500, pools = [], after = []}, tags, covers)

  (* the programs the scale targets read, made by bin/rune-lsp-fixture.rbc *)
  val scaleFixtures = ["build/lsp/scale/plan/fixture.json", "build/lsp/scale/f100k/fixture.json"]

  (* what reads the programs of tests/lang, and what reads tests/perf's *)
  val langFiles = ["tests/lang/*", "tests/errors/*", "tests/opt-skip.txt"]
  val perfFiles = ["tests/perf/*"]

  (* a program of the tree that a make step ran, run by the runner itself
     (testing-time M8): the shell's words, in the tree, with the targets
     they need made, of the tier check with `tags` besides *)
  fun program (name, script, needs, tags, covers) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.needs needs
         (Test.it name
            {program = "/bin/sh", args = ["sh", "-c", script], env = NONE, dir = SOME ".", stdin = NONE,
             timeout = Time.fromSeconds 1800, cap = 0, cpus = 1, memory = 500, pools = [], exclusive = false, after = [],
             judge = judge} : Run.command Test.tree))
      ("check" :: tags @ List.map (fn g => "covers:" ^ g) covers)

  (* a bytecode program of bin/ on bin/runevm, and on it again with every
     function compiled (`-jit`) *)
  fun onVM (name, rbc, args, tags, covers) =
    program (name, "exec bin/runevm bin/" ^ rbc ^ args, ["bin/runevm", "bin/" ^ rbc], tags, covers)
  fun bothVMs (name, rbc, tags, covers) =
    [onVM (name, rbc, "", tags, covers),
     program (name ^ "-jit", "exec bin/runevm --jit=all bin/" ^ rbc, ["bin/runevm", "bin/" ^ rbc], tags, covers)]

  (* what make test-lsp-protocol ran, each program a test: the tags are
     make's targets, which run them now *)
  val lspFiles = ["src/lsp/*", "lib/lsp/*", "lib/jsonrpc/*", "tests/lsp/*", "tools/lsp/*", "runelsp.build"]
  fun lspTags t = ["test-lsp-protocol", t]
  val lsp =
    Test.describe "lsp"
      ([program ("protocol-check", "exec bin/rune-lsp-protocol --check", ["bin/rune-lsp-protocol"],
                 lspTags "check-lsp-protocol", lspFiles),
        onVM ("tests", "rune-lsp-tests.rbc", "", ["test-lsp-protocol"], lspFiles),
        onVM ("wire", "rune-lsp-wire-tests.rbc", "", ["test-lsp-protocol"], lspFiles),
        Test.needs ["bin/runelsp", "bin/runelsp.rbc"]
          (onVM ("semantic", "rune-lsp-semantic-tests.rbc", " bin/runevm bin/runelsp.rbc", ["test-lsp-protocol"], lspFiles)),
        program ("project-replay",
                 "mkdir -p \"$RUNE_TEST_RUN\"/lsp && exec bin/runevm bin/rune-lsp-project-replay.rbc \"$RUNE_TEST_ROOT\"/bin/runevm "
                 ^ "\"$RUNE_TEST_ROOT\"/bin/runelsp.rbc \"$RUNE_TEST_ROOT\" \"$RUNE_TEST_RUN\"/lsp/project-replay.json",
                 ["bin/runevm", "bin/runelsp", "bin/runelsp.rbc", "bin/rune-lsp-project-replay.rbc"], lspTags "test-lsp-replay", lspFiles),
        onVM ("seconds", "rune-lsp-seconds-tests.rbc", "", lspTags "test-lsp-seconds", lspFiles),
        onVM ("worker-wire", "rune-lsp-worker-wire-tests.rbc", "", lspTags "test-lsp-worker", lspFiles),
        Test.needs ["bin/rune-lsp-worker-echo.rbc"]
          (Test.describe "" (List.map (fn (name, jit) =>
             program (name, "exec bin/runevm " ^ jit ^ "bin/rune-lsp-worker-process-tests.rbc bin/runevm bin/rune-lsp-worker-echo.rbc",
                      ["bin/runevm", "bin/rune-lsp-worker-process-tests.rbc"], lspTags "test-lsp-worker", lspFiles))
             [("worker-process", ""), ("worker-process-jit", "--jit=all ")])),
        Test.needs ["bin/rune-lsp-analysis-worker.rbc"]
          (Test.describe "" [onVM ("worker-analysis", "rune-lsp-worker-analysis-tests.rbc", " bin/runevm bin/rune-lsp-analysis-worker.rbc",
                                   lspTags "test-lsp-worker", lspFiles),
                             onVM ("jobs", "rune-lsp-jobs-tests.rbc", " bin/runevm bin/rune-lsp-analysis-worker.rbc",
                                   lspTags "test-lsp-worker", lspFiles)])]
       @ bothVMs ("documents", "rune-lsp-documents-tests.rbc", lspTags "test-lsp-documents", lspFiles)
       @ bothVMs ("workspace", "rune-lsp-workspace-tests.rbc", lspTags "test-lsp-workspace", lspFiles)
       @ bothVMs ("controller", "rune-lsp-controller-tests.rbc", lspTags "test-lsp-workspace", lspFiles)
       @ bothVMs ("compiler-syntax", "rune-compiler-syntax-tests.rbc", lspTags "test-lsp-syntax", lspFiles)
       @ bothVMs ("syntax", "rune-lsp-syntax-tests.rbc", lspTags "test-lsp-syntax", lspFiles)
       @ bothVMs ("compiler-analysis", "rune-compiler-analysis-tests.rbc", lspTags "test-lsp-analysis", lspFiles)
       @ bothVMs ("service", "rune-lsp-service-tests.rbc", lspTags "test-lsp-service", lspFiles)
       @ [program ("bench-self-test", "exec bin/rune-lsp-bench --self-test", ["bin/rune-lsp-bench", "bin/rune"], ["test-lsp-bench"],
                   ["tools/lsp/*", "tests/lsp/*"]),
          onVM ("bench", "rune-lsp-bench-tests.rbc", "", ["test-lsp-bench"], ["tools/lsp/*", "tests/lsp/*"])])

  (* what make test-compiler-state ran *)
  val stateFiles = ["lib/compiler/*", "tests/lib/compiler/*", "tests/compiler/*", "tools/compiler/*"]
  val compilerState =
    Test.describe "compiler-state"
      ([program ("audit", "exec bin/rune-compiler-state-audit --self-test lib/compiler/*.sml lib/compiler/*/*.sml",
                 ["bin/rune-compiler-state-audit"], ["test-compiler-state"], stateFiles)]
       @ bothVMs ("model", "rune-compiler-state-model.rbc", ["test-compiler-state"], stateFiles)
       @ bothVMs ("duplicate", "rune-compiler-state-duplicate.rbc", ["test-compiler-state"], stateFiles)
       @ bothVMs ("tests", "rune-compiler-state-tests.rbc", ["test-compiler-state"], stateFiles)
       @ [onVM ("witness", "rune-compiler-witness-tests.rbc", "", ["test-compiler-state"], stateFiles)]
       @ bothVMs ("store", "rune-compiler-store-tests.rbc", ["test-compiler-state"], stateFiles))

  (* what make check-isa ran: the tables of src/isa, by the tool as Rune
     builds it and as MLton does *)
  val isa =
    Test.describe "isa"
      [program ("rune", "bin/runevm-stack bin/runeisa.rbc --root . --check && exec bin/runevm-stack bin/runeisa.rbc --test",
                ["bin/runevm-stack", "bin/runeisa.rbc"], ["check-isa"], []),
       Test.requires ["mlton"]
         (program ("mlton", "bin/runeisa-mlton --root . --check && exec bin/runeisa-mlton --test", ["bin/runeisa-mlton"],
                   ["check-isa"], []))]

  val make =
    Test.describe ""
     [lsp, compilerState, isa,
      (* what make bench-coverage ran *)
      Test.describe "benchmarks"
        [program ("coverage", "exec bin/runevm build/bench-coverage.rbc --check", ["bin/runevm", "build/bench-coverage.rbc"],
                  ["bench-coverage"], ["examples/benchmarks/*", "tests/benchmarks/*"])],
     (* make's own steps, each with what its target needs made first, so
        that two steps that run at once never make one file *)
     Test.describe "make"
      [Test.needs ["bin/rune", "bin/rune-stack", "bin/runedoc"]
         (some ("check-docs-generated", ["docs"], ["*.md", "docs/*", "tests/basis/*", "lib/random/*", "lib/test/property/*"])),
       (* the oracle's three runs, three jobs (tests/lsp/README.md): each
          about 700 to 900 s of CPU, its peak memory measured *)
       step ("test-lsp-oracle-walk", {cpus = 1, memory = 3200, pools = [], after = []}, [],
             ["lib/compiler/api/*", "lib/compiler/driver/unitbasis.sml", "tools/lsp/*", "tests/lsp/oracle/*"]),
       step ("test-lsp-oracle-focus", {cpus = 1, memory = 2000, pools = [], after = []}, [],
             ["lib/compiler/api/*", "lib/compiler/driver/unitbasis.sml", "tools/lsp/*", "tests/lsp/oracle/*"]),
       step ("test-lsp-oracle-store", {cpus = 1, memory = 2000, pools = [], after = []}, [],
             ["lib/compiler/api/*", "lib/compiler/driver/unitbasis.sml", "tools/lsp/*", "tests/lsp/oracle/*"]),
       (* the scale target (D28): what the load cannot move in make check,
          its times in the tag measure *)
       Test.needs (scaleFixtures @ ["bin/rune", "bin/rune-lsp-plan-bench.rbc", "bin/rune-lsp-oracle.rbc"])
         (step ("test-lsp-scale", {cpus = 1, memory = 4000, pools = [], after = []}, [],
                ["src/lsp/*", "lib/compiler/api/*", "lib/compiler/driver/unitbasis.sml", "tools/lsp/*", "tests/lsp/oracle/*"])),
       Test.needs (scaleFixtures @ ["bin/rune", "bin/runelsp", "bin/runelsp.rbc", "bin/rune-lsp-replay.rbc", "bin/rune-lsp-plan-bench.rbc",
                                    "bin/rune-lsp-oracle.rbc"])
         (timing ("test-lsp-scale-times", 3600, 4000, ["src/lsp/*", "lib/compiler/api/*", "tools/lsp/*", "tests/lsp/oracle/*"])),
       Test.needs ["build/lsp/scale/f100k/fixture.json", "bin/rune", "bin/rune-lsp-oracle.rbc"]
         (target ("test-lsp-scale-oracle", 7200, {cpus = 1, memory = 6000, pools = [], after = [], tags = ["nightly"],
                                                  covers = ["src/lsp/*", "lib/compiler/api/*", "tools/lsp/*", "tests/lsp/oracle/*"]})),
       (Test.requires ["oracle-corpora"] o Test.needs ["bin/rune", "bin/runevm", "bin/rune-lsp-oracle.rbc"])
         (target ("test-lsp-oracle-corpora", 21600, {cpus = 1, memory = 16000, pools = [], after = [], tags = ["nightly"],
                                                     covers = ["lib/compiler/api/*", "tools/lsp/*", "tests/lsp/oracle/*"]})),
       Test.needs ["bin/rune-codecs", "bin/rune", "bin/runevm"]
         (alone ("check-codecs", [], ["tools/codecs/*", "lib/compiler/driver/unitbasis.sml", "lib/compiler/core/midcodec.sml",
                                      "lib/compiler/driver/unitmid.sml"]))]]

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
     {name = "windows-sdk", probe = "test -d \"$RUNEFFI_WINDOWS_SDK/um\" && test -d \"$RUNEFFI_MSVC_INCLUDE\"",
      hint = "set RUNEFFI_WINDOWS_SDK and RUNEFFI_MSVC_INCLUDE as described in ffi/win32/README.md"},
     (* registered with the kernel too: a fork by a VM under qemu is an exec
        of its own binary, which hangs where the kernel cannot start it *)
     {name = "qemu", probe = "{ command -v qemu-ppc64 || command -v qemu-ppc64-static; } && [ -e /proc/sys/fs/binfmt_misc/qemu-ppc64 ] && [ -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ]",
      hint = "install qemu-user (apt, dnf: qemu-user) and register it: sudo sh -c 'cat /usr/lib/binfmt.d/qemu-ppc64.conf > /proc/sys/fs/binfmt_misc/register' (and qemu-aarch64.conf)"},
     {name = "windows", probe = "bin/rune-test windows-directory && command -v x86_64-w64-mingw32-gcc",
      hint = "Windows under WSL with interop (RUNE_WINDOWS_DIR names a directory there) and mingw-w64 (apt: gcc-mingw-w64-x86-64 gcc-mingw-w64-i686)"}]
    (* a host, whose build of Rune a test needs (Test.needs bin/rune-HOST) *)
    @ List.map (fn h => {name = h, probe = "test -x " ^ Sh.quote (#program (Hosts.get h)), hint = "run: make hosts"}) Lang.hosts
    @ [{name = "oracle-corpora", probe = "test -r \"$RUNE_ORACLE_HOL4\" && test -r \"$RUNE_ORACLE_MLTON\"",
        hint = "set RUNE_ORACLE_HOL4 and RUNE_ORACLE_MLTON to the build files of tests/lsp/README.md, Keeping what is computed"}]
    @ [{name="jupyter-client",probe="python3 -c 'import jupyter_client, zmq'",
        hint="install jupyter_client and pyzmq for python3 (Ubuntu: python3-jupyter-client python3-zmq)"}]
    @ Hosts.capabilities @ Native.capabilities @ Heap.capabilities @ ScenarioJobs.capabilities @ GMPJobs.capabilities @ TerminalJobs.capabilities
    @ [{name = "grep-pcre", probe = "printf LIST | grep -P '^LIST$'", hint = "GNU grep with PCRE for LAWS_PROGRAMS"}]
    @ HsLang.capabilities @ HsSyntax.capabilities @ HsOracles.capabilities @ HsLazyPorts.capabilities @ PlChecks.capabilities @ ScmChecks.capabilities

  (* each file of expectations read by the one engine (docs/testing.md,
     Expectations): it parses, and its skips name programs that are there.
     The command does nothing; the judge reads the file *)
  fun expectations (name, file, paths) =
    Test.tag "check"
      (Test.tag ("covers:" ^ file)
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

  val expected =
    Test.describe "expectations"
      [expectations ("opt-skip", "tests/opt-skip.txt", SOME Lang.langPrograms),
       expectations ("basis-deviations", "tests/basis/deviations.txt", NONE),
       expectations ("windows-skip", "tests/windows-skip.txt", SOME Lang.langPrograms),
       expectations ("portability-skip", "tests/portability-skip.txt", SOME Lang.langPrograms),
       expectations ("escape-skip", "tests/escape-skip.txt", SOME Lang.langPrograms),
       expectations ("mlton-skip", "tests/external/mlton-skip.txt", NONE),
       expectations ("lib-deviations", "tests/lib/deviations.txt", NONE),
       expectations ("quarantine", "tests/runner/quarantine.txt", NONE)]

  val matrixFaults = Test.tag "check" (Test.tag "quick" (Test.tag "covers:tests/runner/matrix*.sml"
    (Test.tag "covers:tests/runner/hostlaws.sml" (Test.tag "covers:tests/runner/smlscan.sml"
      (Test.requires ["grep-pcre"] (Test.describe "runner" [LibHosts.job ("matrix-controller-faults", ["matrix-controller-faults"], [], 300)]))))))
  (* a filtered run makes what its tests need and no more (testing-time's
     M8): what a dry run of heap/* and of one program of tests/lang on the
     VM of gcbits would make *)
  val dryRunNeeds =
    Test.tag "covers:lib/test/runner/*" (Test.tag "covers:tests/runner/heap.sml" (Test.tag "covers:tests/runner/lang.sml"
      (Test.it "dry-run-needs"
        {program = "/bin/sh",
         args = ["sh", "-c",
                 "t=\"$RUNE_TEST_ROOT\"/bin/rune-test; cd \"$RUNE_TEST_ROOT\" || exit 1\n"
                 ^ "made () { sed -n 's/^make \\([^ ]*\\)  (.*/\\1/p' | tr '\\n' ' '; }\n"
                 ^ "h=$(\"$t\" run --dry-run 'heap/*' | made) || exit 1\n"
                 ^ "case \" $h\" in *' bin/rune-heap-check '*) ;; *) echo \"FAIL heap/* would not make bin/rune-heap-check: $h\";; esac\n"
                 ^ "case \" $h\" in *' bin/rhc '*) echo \"FAIL heap/* would make bin/rhc: $h\";; esac\n"
                 ^ "g=$(\"$t\" run --dry-run 'lang/register-gcbits/basis.array_ops' | made) || exit 1\n"
                 ^ "test \"$g\" = 'bin/rune bin/runevm-gcbits ' || echo \"FAIL lang/register-gcbits/basis.array_ops would make $g\"\n"],
         env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 300, cap = 0, cpus = 1, memory = 300,
         pools = [], exclusive = false, after = [], judge = Sh.failLines} : Run.command Test.tree)))
  val checkRequirements = List.foldl (fn (tag, tree) => Test.tag tag tree)
    (Test.describe "runner" [LibHosts.job ("check-requirements", ["check-requirements"], [], 300), dryRunNeeds])
    ["check", "quick", "covers:tests/runner/scenariojobs.sml", "covers:scripts/doctor.sh"]
  (* These inputs can change every produced program or the machinery that
     judges it. Give every leaf their coverage, even when a narrower group
     also names the same file (for example Basis docs or JIT dump checks). *)
  val broadInputs = ["src/*", "lib/compiler/*", "runtime/*", "lib/basis/*", "lib/test/runner/*",
                     "Makefile", "tools/builder/*", "tools/generate/*", "scripts/*"]
  (* built when asked, not when the runner starts: a command of a job
     (bin/rune-test hs-roundtrip-one ...) needs none of it *)
  fun tests () = List.foldl (fn (path, tree) => Test.tag ("covers:" ^ path) tree)
    (Test.describe "" [make, expected, Lang.tests (), Basis.tree (), Laws.tree (), LibHosts.tree, HostChecks.tree, BuildChecks.tree, Migration.tree, Native.tree, Heap.tree, HostLaws.tree (), matrixFaults, checkRequirements, DocChecks.tree, Mutants.tree (), Matrix.tree (), Matrix.faults, Benchmarks.tree (), ScenarioJobs.tree (), IntInfJobs.tree, MeasurementJobs.tree, GMPJobs.tree, WindowsJobs.tree (), WindowsJobs.faults, Oracles.tree, Tools.tree, PlChecks.tree (), ScmChecks.tree (), HsCore.tree (), TerminalJobs.tree, Protocols.tree, Portability.tree, ForeignModelJobs.tree, FfiJobs.tree, Canary.tests, CompilerMutants.tree (), HsLang.tree (), HsRoundTrip.tree (), HsConformance.tree (), HsSyntax.tree (), HsNames.tree (), HsMutants.tree (), HsMeta.tree (), HsGen.tree (), HsReduce.tree (), HsInterpVm.tree (), HsOracles.tree (), HsLibrary.tree (), HsPerf.tree (), HsLintJobs.tree (), HsRhcCorpus.tree (), HsLazyPorts.tree (), HsCorpusRun.tree (), HsUnits.tree (), Thunks.tree, HsSnapshotJobs.tree (), HsIfaceJobs.tree (), HsDesugarJobs.tree (), HsSimplifyJobs.tree (), HsSimplifyFigures.tree (), Scale.tree ()]) broadInputs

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
    in Sh.say "PASS portable check inventory and missing notebook peer preflight\n" end
end

(* laws-one RBC STRUCTURE is the command of a job of the laws
   (tests/runner/laws.sml); every other command is the runner's *)
val () =
  case CommandLine.arguments () of
    ["laws-one", rbc, st] => Laws.one (rbc, st)
  | ["matrix-controller-faults"] => MatrixFaults.one ()
  | ["check-requirements"] => Inventory.requirements ()
  | args =>
      case BuildChecks.command args of SOME action => action () | NONE =>
      case PlChecks.command args of SOME action => action () | NONE =>
      case ScmChecks.command args of SOME action => action () | NONE =>
      case Scale.command args of SOME action => action () | NONE =>
      case Gate.command args of SOME action => action () | NONE =>
      case HsOracles.command args of SOME action => action () | NONE =>
      case HsRhcCorpus.command args of SOME action => action () | NONE =>
      case HsLazyPorts.command args of SOME action => action () | NONE =>
      case HsCorpusRun.command args of SOME action => action () | NONE =>
      case HsChecks.command args of SOME action => action () | NONE =>
      case CompilerMutants.command args of SOME action => action () | NONE =>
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
      case HsLintJobs.command args of SOME action => action () | NONE =>
      case HsSnapshotJobs.command args of SOME action => action () | NONE =>
      case HsIfaceJobs.command args of SOME action => action () | NONE =>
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
          | NONE => case Protocols.command args of
                      SOME f => f ()
                    | NONE =>
                  case Portability.command args of
                    SOME f => f ()
                  | NONE => Cli.mainWith {tests = Inventory.tests, capabilities = Inventory.capabilities,
                                            quarantine = "tests/runner/quarantine.txt",
                                            (* the Makefile's targets that run a rule every time *)
                                            forced = ["FORCE", "gmp-force", "foreign-select"],
                                            (* what the inventory reads to know its tests *)
                                            listed = ["build/basis-examples/.done", "build/laws/.done"]}
