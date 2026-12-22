(* Planted faults for the native-host adapter: a PASS before a crash or
   timeout must not pass, and a session can exit 0 after a static error.
   These use fake compiler executables, so make check needs no extra host. *)
structure HostChecks =
struct
  open Sh
  fun one () =
    let
      val dir = run ^ "/host-checks"
      val () = mkdirs dir
      val source=dir ^ "/source with spaces.sml"
      val ()=write (source,"structure Input = struct val answer=42 end\n")
      fun check (name, ok) = if ok then () else say ("FAIL host-adapter: " ^ name ^ "\n")
      fun script (name, text) =
        let val file = dir ^ "/" ^ name
            val () = write (file, "#!/bin/sh\n" ^ text ^ "\n")
            val () = Posix.FileSys.chmod (file, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr])
        in file end
      fun build (host, text, timeout) =
        Hosts.build {host = {name = host, program = script ("compiler with spaces", text), library = "library with spaces"},
                     name = "program", sources = [source], dir = dir ^ "/build with spaces",
                     runDir = root, timeout = timeout, memory = 256}
      val pass = build ("smlnj-legacy", "test -r tests/lib/unicode/GraphemeBreakTest.txt || exit 10\n"
                        ^ "printf 'Standard ML fake\n[opening x]\nPASS suite\nval x = 1\n'", 5)
      val () = check ("SML/NJ session output", #built pass andalso #status pass = 0
                     andalso Hosts.libraryOutput "smlnj-legacy" (#output pass) = "PASS suite\n")
      val poly = build ("polyml", "printf '%s\\n' \"$@\" > " ^ quote (dir ^ "/poly.args")
                        ^ "\nprintf 'val x = 1\nPASS suite\n> '\n", 5)
      val () = check ("Poly/ML session output", #built poly andalso #status poly = 0
                     andalso Hosts.libraryOutput "polyml" (#output poly) = "PASS suite\n")
      val () = check ("Poly/ML quoted source path", String.isSubstring "source with spaces.sml\";" (read (dir ^ "/build with spaces/program.use")))
      val () = check ("Poly/ML heap budget", lines (read (dir ^ "/poly.args")) = ["-q", "--maxheap", "256"])
      val err = build ("smlnj32", "printf 'input.sml:1.1 Error: planted\nPASS suite\n'", 5)
      val () = check ("static error with status 0", not (#built err) andalso #status err = 0)
      val sigWrap = build ("smlnj-dev", "printf '                               onError:string -> exn, startOff:int}\nPASS suite\n'", 5)
      val () = check ("SML/NJ wrapped signature field onError is not an error", #built sigWrap andalso #status sigWrap = 0)
      val err = build ("polyml", "printf 'input.sml:1: error: planted\nPASS suite\n'", 5)
      val () = check ("Poly/ML static error with status 0", not (#built err))
      val nonzero = build ("smlnj-dev", "printf 'PASS suite\n'; exit 7", 5)
      val () = check ("PASS before a failing exit", #status nonzero = 7)
      val crash = build ("smlnj-legacy", "printf 'PASS suite\n'; kill -SEGV $$", 5)
      val () = check ("PASS before a crash", #status crash = 139)
      val timeout = build ("smlnj-dev", "printf 'PASS suite\n'; exec sleep 30", 1)
      val () = check ("PASS before a timeout", #status timeout = 124)
      val leak = build ("smlnj-dev", "sleep 30 &\nprintf 'PASS suite\n'", 5)
      val () = check ("PASS before a leaked process", #status leak = 125)
      val floodFile = dir ^ "/flood"
      val flood = execLimited {addressSpace = SOME (64 * 1024 * 1024), cpuTime = NONE, fileSize = SOME 4096, core = SOME 0}
        (fn e => e) {cmd = [script ("flood", "exec yes FLOOD")], dir = NONE, stdin = "", stdout = floodFile ^ ".out",
                     stderr = floodFile ^ ".err", timeout = 5}
      val () = check ("output flood capped", flood <> 0 andalso OS.FileSys.fileSize (floodFile ^ ".out") = 4096)
      fun rejects (r : Hosts.result) = not (LibHosts.accepts "props" {built = #built r, status = #status r, output = #output r} "" "")
      val () = check ("bad process outcome cannot pass the suite", List.all rejects [err, nonzero, crash, timeout, leak])
      val compiled =
        "test \"$SML_LIB\" = 'library with spaces' || exit 9\n"
        ^ "cat > \"$2\" <<'PROGRAM'\n#!/bin/sh\n"
        ^ "test -z \"${FORCE_COLOR-}${CLICOLOR_FORCE-}\" || exit 8\nprintf 'PASS suite\\n'\nPROGRAM\nchmod +x \"$2\""
      val native = build ("mlkit", compiled, 5)
      val () = check ("MLKit build and executable", #built native andalso #status native = 0 andalso #output native = "PASS suite\n")
      val () = check ("MLKit inputs are private snapshots",
        same (source,dir ^ "/build with spaces/inputs/0-source with spaces.sml") andalso
        String.isSubstring "0-source with spaces.sml\"" (read (dir ^ "/build with spaces/program.mlb")))
      val rejected = build ("mlton", "exit 3", 5)
      val () = check ("compiler exit checked", not (#built rejected) andalso #status rejected = 3)
      val () = check ("PASS required", not (LibHosts.outputOK "props" "" "" ""))
      val () = check ("FAIL after PASS", not (LibHosts.outputOK "props" "PASS a\nFAIL b\n" "" ""))
      val () = check ("KAT oracle", LibHosts.outputOK "kat" "noise\nseed 7\n" "seed 7\n" ""
                     andalso not (LibHosts.outputOK "kat" "seed 8\n" "seed 7\n" ""))
      val () = check ("fingerprint oracle", LibHosts.outputOK "core" "PASS a\nfingerprint ABC\n" "" "ABC"
                     andalso not (LibHosts.outputOK "core" "PASS a\nfingerprint ABD\n" "" "ABC"))
      val selectors = read "tests/lib/ffi/model/generate.smlnj.expected"
      fun known host built status output = LibHosts.generatorHostBug host "ffi.model.generate"
        {built = built, status = status, output = output}
      val () = check ("exact SML/NJ selector defect", known "smlnj-dev" true 1 selectors)
      val () = check ("selector defect rejects leading failure", not (known "smlnj-dev" true 1 ("FAIL extra\n" ^ selectors)))
      val () = check ("selector defect rejects leading skip", not (known "smlnj-dev" true 1 ("SKIP extra\n" ^ selectors)))
      val () = check ("selector defect rejects leading summary", not (known "smlnj-dev" true 1 ("SUMMARY extra\n" ^ selectors)))
      val () = check ("selector defect rejects another failure", not (known "smlnj-dev" true 1 (selectors ^ "FAIL extra\n")))
      val () = check ("selector defect rejects crash", not (known "smlnj-dev" true 139 selectors))
      val () = check ("selector defect rejects build error", not (known "smlnj32" false 1 selectors))
      val () = check ("selector defect rejects missing verdict", not (known "smlnj-legacy" true 1 "FAIL duplicate\n"))
      val () = check ("exact MLKit region defect", known "mlkit" true 139 "")
      val () = check ("region defect rejects partial execution", not (known "mlkit" true 139 "PASS earlier\n"))
      val () = check ("region defect rejects timeout", not (known "mlkit" true 124 ""))
      val () = check ("region defect rejects build error", not (known "mlkit" false 139 ""))
      val ls = Expectations.parse ("deviations", "native:mlton | random.* | HOST-BUG | planted\n"
                  ^ "native:mlton | unit.* | HOST-FLAKY | intermittent\nnative:polyml | other | HOST-BUG | another host\n")
      val () = check ("matching failure uses deviation", null (LibHosts.unused ls "mlton" ["random.kat"]))
      val () = check ("stale strict deviation", length (LibHosts.unused ls "mlton" []) = 1)
      val () = check ("another host's deviation", null (LibHosts.unused ls "smlnj32" []))
      val () = check ("library inventory", length LibHosts.tests = 116)
      val () = check ("C frontend host coverage", List.exists (fn t : LibHosts.test =>
        #label t = "language.c.frontend" andalso #libraries t = ["unit", "collections", "binary", "io", "unicode", "language/c"]
        andalso #source t = "tests/lib/language/c/frontend.sml") LibHosts.tests)
      val () = check ("C target host coverage", List.exists (fn t : LibHosts.test =>
        #label t = "language.c.target" andalso #libraries t = ["unit", "collections", "binary", "io", "unicode", "language/c"]
        andalso #source t = "tests/lib/language/c/target.sml") LibHosts.tests)
      val () = check ("FFI model host coverage", List.exists (fn t : LibHosts.test =>
        #label t = "ffi.model.policy"
        andalso #libraries t = "unit" :: Hosts.ffiModel
        andalso #source t = "tests/lib/ffi/model/policy.sml") LibHosts.tests)
      val () = check ("C preprocessor host coverage", List.exists (fn t : LibHosts.test =>
        #label t = "language.cpp.cpp" andalso #libraries t = ["unit", "collections", "binary", "io", "unicode", "language/c", "language/cpp"]
        andalso #source t = "tests/lib/language/cpp/cpp.sml") LibHosts.tests)
      (* The hosts have no library.build: a host's source list names each
         library after those its library.build requires or is written on.
         lib/json came to require collections, unicode, pretty and regex,
         and the lists of the FFI model's shims and -no_ri controls named
         none of them: eleven host tests failed in the nightly (run
         49044353196) on "Undefined structure: CharBuf" *)
      fun uncomment s =
        let fun go (#"(" :: #"*" :: r, d, acc) = go (r, d + 1, acc)
              | go (#"*" :: #")" :: r, d, acc) = if d > 0 then go (r, d - 1, acc) else go (r, d, #")" :: #"*" :: acc)
              | go (c :: r, d, acc) = go (r, d, if d > 0 then acc else c :: acc)
              | go ([], _, acc) = String.implode (rev acc)
        in go (String.explode s, 0, []) end
      fun dependencies library =
        let val file = "lib/" ^ library ^ "/library.build"
            fun names ("end" :: rest) = scan rest
              | names (n :: rest) = n :: names rest
              | names [] = []
            and scan (w :: rest) = if w = "requires" orelse w = "libraries" then names rest else scan rest
              | scan [] = []
        in if OS.FileSys.access (file, []) then scan (String.tokens Char.isSpace (uncomment (read file))) else [] end
      (* LibHosts.files: unit and property stand for the test libraries *)
      fun named "unit" = ["random", "test/property", "collections", "test/unit"]
        | named "property" = ["random", "test/property", "test/property/basis"]
        | named library = [library]
      fun misordered libraries =
        let fun go (_, []) = []
              | go (seen, l :: rest) =
                  List.mapPartial (fn d => if List.exists (fn s => s = d) seen then NONE
                                           else SOME ("names " ^ l ^ " but not before it " ^ d ^ ", which lib/" ^ l
                                                      ^ "/library.build requires"))
                    (dependencies l)
                  @ go (seen @ named l, rest)
        in go ([], libraries) end
      fun ordered (what, libraries) = List.app (fn m => say ("FAIL host-adapter: " ^ what ^ " " ^ m ^ "\n")) (misordered libraries)
      val () = check ("the FFI model's requirements read", dependencies "json" = ["collections", "unicode", "pretty", "source", "io"]
                      andalso dependencies "ffi/model" = ["collections", "json", "language/c"])
      val () = check ("the shims' former list refused", not (null (misordered ["unicode", "json", "language/c", "ffi/model"])))
      val () = ordered ("Hosts.ffiModel", Hosts.ffiModel)
      val () = List.app (fn t : LibHosts.test => ordered ("lib-hosts " ^ #label t, #libraries t)) LibHosts.tests
      val () = check ("C analysis host coverage", List.exists (fn t : LibHosts.test =>
        #label t = "language.c.analysis" andalso #source t = "tests/lib/language/c/analysis.sml") LibHosts.tests)
      val () = check ("target profile host coverage", List.exists (fn t : LibHosts.test =>
        #label t = "ffi.model.target" andalso #source t = "tests/lib/ffi/model/target.sml") LibHosts.tests)

      (* What a library test reads, the key of its output names
         (LibHosts.readsOf; the testing-time roadmap's M5): an edit of a
         file it reads that left its key as it was would judge last night's
         output again instead of a new one *)
      val keyed = List.map (fn t : LibHosts.test => (#label t, LibHosts.readsOf (#label t, #source t))) LibHosts.tests
      fun filesOf label =
        case List.find (fn (l, _) => l = label) keyed of
          SOME (_, r) => List.map (HostOutputs.relative []) (#files r) | NONE => []
      fun wordsOf label = case List.find (fn (l, _) => l = label) keyed of SOME (_, r) => #words r | NONE => []
      fun keys (label, path) = List.exists (fn f => f = path) (filesOf label)
      fun below p = List.map (HostOutputs.relative []) (HostOutputs.tree (fromRoot (OS.Path.mkCanonical p)))
      (* every file below each path a string of its source names in the tree *)
      val () = List.app (fn t : LibHosts.test =>
        let
          val text = read (fromRoot (#source t))
          val paths = List.filter (fn s => HostOutputs.inTree s andalso exists (fromRoot s))
                        (HostOutputs.strings text)
          val missed = List.filter (fn p => not (List.all (fn f => keys (#label t, f)) (below p))) paths
          (* a compiler's session on lib finds libraries by paths it makes *)
          val session = String.isSubstring "lib=SOME\"lib\"" (String.translate (fn c => if Char.isSpace c then "" else str c) text)
        in
          List.app (fn p => say ("FAIL host-adapter: lib-hosts " ^ #label t ^ " names " ^ p ^ ", which its key leaves out\n")) missed;
          if session andalso not (List.exists (fn (l, _) => l = #label t) LibHosts.reads)
          then say ("FAIL host-adapter: lib-hosts " ^ #label t ^ " opens a compiler's session on lib, and LibHosts.reads names none of its reads\n")
          else ()
        end) LibHosts.tests
      (* what a trace of each test's run on Poly/ML found it read (strace
         -f, 2026-12-13): the paths the compiler's sessions on lib made, and
         some of the data of those that read data *)
      val traced =
        [("compiler.api", ["lib/json/library.build", "lib/jsonrpc/library.build", "lib/test/unit/library.build", "library.build"]),
         ("compiler.analysis", ["examples/virtual/table/main.sml", "examples/virtual/table/rune.workspace", "examples/virtual/table/tree.build",
                                "examples/virtual/table/libraries/table-tree/library.build", "lib/basis/library.build",
                                "lib/basis/list.sml", "library.build"]),
         ("digest.digest", ["tests/lib/digest/python.txt"]),
         ("json.suite", ["tests/lib/json/parsing/i_number_huge_exp.json"]),
         ("language.c.frontend", ["tests/ffi/preprocess.h"]),
         ("unicode.case-fold", ["tests/lib/unicode/CaseFolding.txt", "tests/lib/unicode/SpecialCasing.txt"]),
         ("unicode.code-point", ["tests/lib/unicode/PropertyValueAliases.txt", "tests/lib/unicode/UnicodeData.txt"]),
         ("unicode.graphemes", ["tests/lib/unicode/GraphemeBreakTest.txt"]),
         ("unicode.identifier", ["tests/lib/unicode/DerivedCoreProperties.txt", "tests/lib/unicode/confusables.txt"]),
         ("unicode.normalize", ["tests/lib/unicode/NormalizationTest.txt"]),
         ("unicode.security", ["tests/lib/unicode/IdentifierStatus.txt", "tests/lib/unicode/ScriptExtensions.txt",
                               "tests/lib/unicode/Scripts.txt"])]
      val () = List.app (fn (label, paths) => List.app (fn p =>
        if keys (label, p) then ()
        else say ("FAIL host-adapter: lib-hosts " ^ label ^ " reads " ^ p ^ ", which its key leaves out\n")) paths) traced
      (* the libraries a session on lib looks for and does not find
         (lib/scoped, lib/table: compiler.analysis's projects) come with
         their names; lib/cache is the libraries' cache, which no key names *)
      val () = check ("a session on lib keys the libraries installed", List.all (fn label =>
        List.exists (fn w => String.isPrefix "libraries " w andalso String.isSubstring " json " w
                             andalso not (String.isSubstring " cache " w)) (wordsOf label)
        andalso not (List.exists (String.isPrefix "lib/cache/") (filesOf label))) ["compiler.api", "compiler.analysis"])
      (* the strings that name the tree's files, planted *)
      val planted = dir ^ "/named.sml"
      val () = write (planted, String.concat (List.map (fn s => "val _ = \"" ^ s ^ "\"\n")
        ["examples/virtual/table", "docs/testing.md", "tests/lib/unicode/", "lib", "tests", "/etc/passwd", "../README.md",
         "lib/no-such-library"]) ^ "(* \"lib/json\" *)\n")
      val named = List.map (HostOutputs.relative []) (HostOutputs.named planted)
      fun has p = List.exists (fn f => f = p) named
      val () = check ("strings name the tree's files", has "examples/virtual/table/main.sml" andalso has "docs/testing.md"
        andalso has "tests/lib/unicode/UnicodeData.txt"
        andalso not (List.exists (fn f => String.isPrefix "lib/" f orelse String.isPrefix "/" f
                                          orelse String.isSubstring "//" f orelse f = "README.md") named))
      (* a key changes with a file's bytes and with its coming *)
      val file = dir ^ "/read.txt"
      fun keyOf () = HostOutputs.key {words = ["planted"], files = [("read.txt", file)]} (dir ^ "/planted-key")
      val () = OS.FileSys.remove file handle OS.SysErr _ => ()
      val absent = keyOf ()
      val () = write (file, "one\n")
      val one = keyOf ()
      val () = write (file, "two\n")
      val two = keyOf ()
      val () = check ("a key follows what is read", absent <> one andalso one <> two andalso keyOf () = two)
    in () end

  fun command ["host-adapter-checks"] = SOME one
    | command _ = NONE
  val tree = Test.tag "check" (Test.tag "quick" (Test.tag "component:hosts"
    (Test.describe "runner" [LibHosts.job ("host-adapter", ["host-adapter-checks"], [], 256)])))
end
