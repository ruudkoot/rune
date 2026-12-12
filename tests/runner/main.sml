(* Repository test inventory over lib/test/runner. Standard ML owns cases,
   dependencies, limits and verdicts, including independent C fixture runs.
   make check-tools builds every shared subject before scheduling begins.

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

  val make =
    Test.describe "make"
      [some ("check-docs-generated", ["docs"], ["doc"]),
       alone ("test-lsp-protocol", [], ["lsp"]),
       alone ("test-compiler-state", [], ["compiler"]),
       alone ("test-lsp-bench", [], ["lsp"]),
       (* the oracle's focus and store runs (tests/lsp/README.md), each
          about 700 to 900 s of CPU: nightly, since what they answer is the
          walk's byte for byte (the testing-time roadmap's E6), and the walk
          is make check's, in parts (lspOracle below) *)
       target ("test-lsp-oracle-focus", 3600, {cpus = 1, memory = 2000, pools = [], after = [], tags = ["nightly", "campaign-only"],
                                              components = ["lsp"]}),
       target ("test-lsp-oracle-store", 3600, {cpus = 1, memory = 2000, pools = [], after = [], tags = ["nightly", "campaign-only"],
                                              components = ["lsp"]}),
       (* the scale target (D28): what the load cannot move in make check,
          its times in the tag measure *)
       step ("test-lsp-scale", {cpus = 1, memory = 4000, pools = [], after = []}, [],
             ["lsp"]),
       timing ("test-lsp-scale-times", 3600, 4000, ["lsp"]),
       target ("test-lsp-scale-oracle", 7200, {cpus = 1, memory = 6000, pools = [], after = [], tags = ["nightly"],
                                               components = ["lsp"]}),
       Test.requires ["oracle-corpora"]
         (target ("test-lsp-oracle-corpora", 21600, {cpus = 1, memory = 16000, pools = [], after = [], tags = ["nightly"],
                                                     components = ["lsp"]})),
       alone ("bench-coverage", [], ["perf"]),
       alone ("check-isa", [], ["isa"]),
       alone ("check-codecs", [], ["compiler"])]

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
     checks before it, 120 to 210 s. Its records are the run's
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
       env = NONE, dir = NONE, stdin = NONE, timeout = Time.fromSeconds 3600, cap = 0, cpus = 1, memory = 3200, pools = [],
       exclusive = false, after = [], judge = oracleJudge} : Run.command Test.tree
  val lspOracle =
    Test.tag "check"
      (Components.tag ["lsp"]
        (Test.describe "lsp-oracle"
           [Test.describe "walk" (ListPair.map walkPart (walkParts, List.map SOME (List.tl walkParts) @ [NONE]))]))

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
     {name = "windows", probe = "bin/rune-windows directory && command -v x86_64-w64-mingw32-gcc",
      hint = "Windows under WSL with interop (RUNE_WINDOWS_DIR names a directory there) and mingw-w64 (apt: gcc-mingw-w64-x86-64 gcc-mingw-w64-i686)"}]
    @ List.map (fn h => {name = h, probe = "test -x bin/rune-" ^ h, hint = "run: make hosts, then make " ^ h}) Lang.hosts
    @ [{name = "oracle-corpora", probe = "test -r \"$RUNE_ORACLE_HOL4\" && test -r \"$RUNE_ORACLE_MLTON\"",
        hint = "set RUNE_ORACLE_HOL4 and RUNE_ORACLE_MLTON to the build files of tests/lsp/README.md, Keeping what is computed"}]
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
        hint = "install NumPy, SciPy and Matplotlib for python3 (apt: python3-numpy python3-scipy python3-matplotlib)"}]
    @ Hosts.capabilities @ Native.capabilities @ Heap.capabilities @ ScenarioJobs.capabilities @ GMPJobs.capabilities @ TerminalJobs.capabilities
    @ [{name = "grep-pcre", probe = "printf LIST | grep -P '^LIST$'", hint = "GNU grep with PCRE for LAWS_PROGRAMS"}]
    @ HsLang.capabilities @ HsSyntax.capabilities @ HsOracles.capabilities @ HsLazyPorts.capabilities @ PlChecks.capabilities @ ScmChecks.capabilities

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
     nightly (tests/runner/oracles.sml) *)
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

  val expected =
    Test.describe "expectations"
      [gcNightly, levelsNightly,
       expectations ("opt-skip", "tests/opt-skip.txt", ["lang"], SOME Lang.langPrograms),
       expectations ("basis-deviations", "tests/basis/deviations.txt", ["basis"], NONE),
       expectations ("windows-skip", "tests/windows-skip.txt", ["windows", "lang"], SOME Lang.langPrograms),
       expectations ("portability-skip", "tests/portability-skip.txt", ["lang"], SOME Lang.langPrograms),
       expectations ("escape-skip", "tests/escape-skip.txt", ["lang"], SOME Lang.langPrograms),
       expectations ("mlton-skip", "tests/external/mlton-skip.txt", ["hosts"], NONE),
       expectations ("lib-deviations", "tests/lib/deviations.txt", ["hosts"], NONE),
       expectations ("quarantine", "tests/runner/quarantine.txt", ["build"], NONE)]

  val matrixFaults = Test.tag "check" (Test.tag "quick" (Components.tag ["basis", "hosts"]
      (Test.requires ["grep-pcre"] (Test.describe "runner" [LibHosts.job ("matrix-controller-faults", ["matrix-controller-faults"], [], 300)]))))
  val checkRequirements = List.foldl (fn (tag, tree) => Test.tag tag tree)
    (Test.describe "runner" [LibHosts.job ("check-requirements", ["check-requirements"], [], 300)])
    ["check", "quick", "component:build"]
  (* the runner's command line runs nothing it was not asked to (Inventory.cli) *)
  val cliCheck = Test.tag "check" (Test.tag "quick" (Components.tag ["runner"]
    (Test.describe "runner" [LibHosts.job ("cli", ["runner-cli"], [], 500)])))
  (* the map of the tree's paths to components holds: every path git
     tracks in one, every test in one it names (docs/testing.md,
     Components) *)
  val componentsCheck = Test.tag "check" (Test.tag "quick" (Components.tag ["build", "runner"]
    (Test.describe "runner" [LibHosts.job ("components", ["components"], [], 1500)])))
  (* the levels hold: milestone within campaign within nightly, and
     milestone within its budget (docs/testing.md, Levels) *)
  val levelsCheck = Test.tag "check" (Test.tag "quick" (Components.tag ["build", "runner"]
    (Test.describe "runner" [LibHosts.job ("levels", ["levels"], [], 1500)])))
  (* the levels' rule (docs/testing.md, Levels; Levels.kind): to the level
     milestone, the compiles of tests/lang and tests/errors and its default
     way are always in the base, the differential checks and the stack's
     way (`test`) go with their program (a check's cheap part, P@compiles,
     too), tests/lang's other ways are named or out, and every other test
     is small *)
  val differential = ["levels", "units", "units-stack", "positions", "register"]
  fun levelKind path =
    case String.fields (fn c => c = #"/") path of
      "lang" :: way :: program :: _ =>
        if way = "register" orelse way = "typecheck" then Levels.Always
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
    Test.describe "" [make, lspOracle, expected, Lang.tests (), Components.tag ["basis"] Basis.tree, Laws.tree, LibHosts.tree, HostChecks.tree, BuildChecks.tree, Migration.tree, Components.tag ["opt-native"] Native.tree, Heap.tree, HostLaws.tree (), matrixFaults, checkRequirements, cliCheck, componentsCheck, levelsCheck, DocChecks.tree, Mutants.tree (), Matrix.tree (), Matrix.faults, Components.tag ["perf"] (Benchmarks.tree ()), Components.tag ["build"] (ScenarioJobs.tree ()), Components.tag ["basis"] IntInfJobs.tree, Components.tag ["perf"] MeasurementJobs.tree, Components.tag ["basis"] GMPJobs.tree, WindowsJobs.tree (), WindowsJobs.faults, Oracles.tree, Tools.tree, PlChecks.tree (), ScmChecks.tree (), HsCore.tree (), TerminalJobs.tree, Protocols.tree, Components.tag ["runtime"] Portability.tree, Components.tag ["ffi"] ForeignModelJobs.tree, Components.tag ["ffi"] FfiJobs.tree, Components.tag ["runner"] Canary.tests, CompilerMutants.tree (), HsLang.tree (), HsRoundTrip.tree (), HsConformance.tree (), HsSyntax.tree (), HsNames.tree (), HsMutants.tree (), HsMeta.tree (), HsGen.tree (), HsReduce.tree (), HsInterpVm.tree (), HsOracles.tree (), HsLibrary.tree (), HsPerf.tree (), HsLintJobs.tree (), HsRhcCorpus.tree (), HsLazyPorts.tree (), HsCorpusRun.tree (), HsUnits.tree (), Thunks.tree, HsSnapshotJobs.tree (), HsIfaceJobs.tree (), HsDesugarJobs.tree (), HsSimplifyJobs.tree (), HsSimplifyFigures.tree (), Scale.tree ()]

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
                  | NONE => Cli.mainWith {tests = Inventory.tests (), capabilities = Inventory.capabilities,
                                            quarantine = "tests/runner/quarantine.txt",
                                            components = "tests/runner/components.tsv",
                                            levels = {file = "tests/runner/levels.tsv", rules = Inventory.levelRules}}
