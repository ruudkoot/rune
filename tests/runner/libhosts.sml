(* The libraries on the native hosts' own Basis, M13. Each program is a
   job; a host's final job rejects deviations matching none of its failures.
   HOST-ABSENT here explains a build failure, as in the former shell suite;
   it does not skip the program. HOST-HANG does: a known hang (below). *)
structure LibHosts =
struct
  open Sh

  val random = ["lib/random/random_sig.sml", "lib/random/random.sml"]
  fun unit () = random @ Hosts.portable "test/property" @ Hosts.portable "collections" @ Hosts.portable "test/unit"
  type test = {label : string, libraries : string list, source : string, judge : string}
  val tests =
    [{label = "random.kat", libraries = [], source = "tests/lib/random/kat.sml", judge = "kat"},
     {label = "random.props", libraries = ["unit"], source = "tests/lib/random/props.sml", judge = "props"},
     {label = "property.core", libraries = ["property"], source = "tests/lib/property/core.sml", judge = "core"},
     {label = "property.shrink", libraries = ["property"], source = "tests/lib/property/shrink.sml", judge = "props"},
     {label = "unit.core", libraries = ["unit"], source = "tests/lib/unit/core.sml", judge = "props"}]
    @ List.map (fn (label, libraries, source) => {label = label, libraries = "unit" :: libraries,
                                               source = "tests/lib/" ^ source ^ ".sml", judge = "props"})
      [("collections.collections", ["collections"], "collections/collections"),
       ("collections.props", ["collections"], "collections/props"),
       ("collections.memo_table", ["collections"], "collections/memo_table"),
       ("binary.binary", ["binary"], "binary/binary"),
       ("binary.props", ["binary"], "binary/props"),
       ("source.source", ["unicode", "source"], "source/source"),
       ("source.props", ["unicode", "source"], "source/props"),
       ("checksum.checksum", ["checksum"], "checksum/checksum"),
       ("checksum.props", ["checksum"], "checksum/props"),
       ("io.io", ["binary", "io"], "io/io"),
       ("io.props", ["binary", "io"], "io/props"),
       ("unicode.utf8", ["unicode"], "unicode/utf8"),
       ("unicode.ascii", ["unicode"], "unicode/ascii"),
       ("unicode.graphemes", ["unicode"], "unicode/graphemes"),
       ("unicode.word-break", ["unicode"], "unicode/word_break"),
       ("unicode.sentence-break", ["unicode"], "unicode/sentence_break"),
       ("unicode.normalize", ["unicode"], "unicode/normalize"),
       ("unicode.normalize-props", ["unicode"], "unicode/normalize_props"),
       ("unicode.identifier", ["unicode"], "unicode/identifier"),
       ("unicode.security", ["unicode"], "unicode/security"),
       ("unicode.code-point", ["unicode"], "unicode/code_point"),
       ("unicode.case-fold", ["unicode"], "unicode/case_fold"),
       ("unicode.bidi", ["unicode"], "unicode/bidi"),
       ("unicode.line-break", ["unicode"], "unicode/line_break"),
       ("unicode.script", ["unicode"], "unicode/script"),
       ("unicode.bcp47", ["unicode"], "unicode/bcp47"),
       ("json.suite", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/suite"),
       ("json.roundtrip", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/roundtrip"),
       ("json.dialects", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/dialects"),
       ("json.rfc_suite", ["collections", "unicode", "pretty", "binary", "source", "io", "regex", "json", "json/path"], "json/rfc_suite"),
       ("json.update", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/update"),
       ("json.combinators", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/combinators"),
       ("json.props", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/props"),
       ("json.lines", ["collections", "unicode", "pretty", "binary", "source", "io", "json"], "json/lines"),
       ("idna.punycode", ["unicode", "idna"], "idna/punycode"),
       ("idna.tables", ["unicode", "idna"], "idna/tables"),
       ("idna.idna2008", ["unicode", "idna"], "idna/idna2008"),
       ("idna.security", ["unicode", "idna"], "idna/security"),
       ("idna.uts46", ["unicode", "idna"], "idna/uts46"),
       ("idna.props", ["unicode", "idna"], "idna/props"),
       ("uri.suite", ["unicode", "idna", "net/addr", "uri"], "uri/suite"),
       ("uri.props", ["unicode", "idna", "net/addr", "uri"], "uri/props"),
       ("regex.suite", ["collections", "unicode", "regex"], "regex/suite"),
       ("regex.props", ["collections", "unicode", "regex"], "regex/props"),
       ("markdown.combinators", ["collections", "binary", "unicode", "source", "io", "pretty", "entities", "markdown"], "markdown/combinators"),
       ("markdown.emit", ["collections", "binary", "unicode", "source", "io", "pretty", "entities", "markdown"], "markdown/emit"),
       ("markdown.gfm", ["collections", "binary", "unicode", "source", "io", "pretty", "entities", "markdown"], "markdown/gfm"),
       ("markdown.spec", ["collections", "binary", "unicode", "source", "io", "pretty", "entities", "json", "markdown"], "markdown/spec"),
       ("terminal.key", ["collections", "unicode", "binary", "io", "terminal"], "terminal/key"),
       ("terminal.style", ["collections", "unicode", "binary", "io", "terminal"], "terminal/style"),
       ("terminal.emulator", ["collections", "unicode", "binary", "io", "terminal"], "terminal/emulator"),
       ("terminal.edit", ["collections", "unicode", "binary", "io", "terminal"], "terminal/edit"),
       ("terminal.readkey", ["collections", "unicode", "binary", "io", "terminal"], "terminal/readkey"),
       ("terminal.session", ["collections", "unicode", "binary", "io", "terminal"], "terminal/session"),
       ("terminal.history", ["collections", "unicode", "binary", "io", "terminal"], "terminal/history"),
       ("digest.digest", ["binary", "digest"], "digest/digest"),
       ("jsonrpc.jsonrpc", ["collections", "unicode", "pretty", "binary", "source", "io", "json", "jsonrpc"], "jsonrpc/jsonrpc"),
       ("lsp.protocol", ["collections", "unicode", "pretty", "binary", "source", "io", "idna", "net/addr", "uri", "json", "jsonrpc", "lsp"], "lsp/protocol"),
       ("lsp.position", ["collections", "unicode", "pretty", "binary", "source", "io", "idna", "net/addr", "uri", "json", "jsonrpc", "lsp"], "lsp/position"),
       ("lsp.uri", ["collections", "unicode", "pretty", "binary", "source", "io", "idna", "net/addr", "uri", "json", "jsonrpc", "lsp"], "lsp/uri"),
       ("compiler.state", ["compiler-state"], "compiler/state"),
       ("compiler.api", ["unicode", "compiler"], "compiler/api"),
       ("compiler.syntax", ["unicode", "compiler"], "compiler/syntax"),
       ("compiler.analysis", ["unicode", "compiler"], "compiler/analysis"),
       ("dap.dap", ["collections", "unicode", "pretty", "binary", "source", "io", "json", "jsonrpc", "dap"], "dap/dap"),
       ("pretty.pretty", ["unicode", "pretty"], "pretty/pretty"),
       ("language.c.frontend", ["collections", "binary", "io", "unicode", "language/c"], "language/c/frontend"),
       ("language.c.target", ["collections", "binary", "io", "unicode", "language/c"], "language/c/target"),
       ("language.c.analysis", ["collections", "binary", "io", "unicode", "language/c"], "language/c/analysis"),
       ("language.cpp.cpp", ["collections", "binary", "io", "unicode", "language/c", "language/cpp"], "language/cpp/cpp"),
       ("ffi.marshal.core", ["unicode", "binary", "ffi/marshal"], "ffi/marshal/core"),
       ("ffi.model.shim", Hosts.ffiModel, "ffi/model/shim"),
       ("ffi.model.target", Hosts.ffiModel, "ffi/model/target"),
       ("ffi.model.generate", Hosts.ffiModel, "ffi/model/generate"),
       ("ffi.model.policy", Hosts.ffiModel, "ffi/model/policy"),
       ("ffi.win32.common", ["ffi/win32/common"], "ffi/win32/common/core"),
       ("ffi.win32.values", ["ffi/win32/common"], "ffi/win32/common/values"),
       ("ffi.win32.mock", ["unicode", "ffi/win32/common", "ffi/win32/model", "ffi/win32/mock"], "ffi/win32/mock/core"),
       ("net.addr.ip-addr", ["net/addr"], "net/addr/ip_addr"),
       ("net.addr.sock-addr", ["net/addr"], "net/addr/sock_addr"),
       ("net.addr.host-port", ["net/addr"], "net/addr/host_port"),
       ("net.addr.mac-addr", ["net/addr"], "net/addr/mac_addr"),
       ("net.addr.ip-prefix", ["net/addr"], "net/addr/ip_prefix"),
       ("net.addr.ip-trie", ["net/addr"], "net/addr/ip_trie"),
       ("net.addr.ip-set", ["net/addr"], "net/addr/ip_set"),
       ("net.addr.registry", ["net/addr"], "net/addr/registry"),
       ("net.addr.vectors", ["net/addr"], "net/addr/vectors"),
       ("net.addr.props", ["net/addr"], "net/addr/props"),
       ("encoding.suite", ["unicode", "encoding"], "encoding/suite"),
       ("encoding.whatwg", ["unicode", "encoding"], "encoding/whatwg"),
       ("encoding.props", ["unicode", "encoding"], "encoding/props"),
       ("entities.suite", ["entities"], "entities/suite"),
       ("entities.html5", ["entities"], "entities/html5"),
       ("csv.csv", ["collections", "unicode", "source", "binary", "io", "csv"], "csv/csv"),
       ("csv.props", ["collections", "unicode", "source", "binary", "io", "csv"], "csv/props"),
       ("rational.rational", ["rational"], "rational/rational"),
       ("rational.props", ["test/property/basis", "rational"], "rational/props"),
       ("bdd.bdd", ["collections", "bdd"], "bdd/bdd"),
       ("bdd.props", ["collections", "bdd"], "bdd/props"),
       ("fd.fd", ["collections", "fd"], "fd/fd"),
       ("fd.props", ["collections", "fd"], "fd/props"),
       ("simplex.simplex", ["collections", "rational", "simplex"], "simplex/simplex"),
       ("simplex.props", ["collections", "rational", "simplex"], "simplex/props"),
       ("sexpr.sexpr", ["collections", "unicode", "source", "pretty", "sexpr"], "sexpr/sexpr"),
       ("sexpr.props", ["collections", "unicode", "source", "pretty", "sexpr"], "sexpr/props"),
       ("binfmt.elf_core", ["binary", "unicode", "digest", "binfmt"], "binfmt/elf_core"),
       ("binfmt.pe_core", ["binary", "unicode", "digest", "binfmt"], "binfmt/pe_core"),
       ("binfmt.formats", ["binary", "unicode", "digest", "binfmt"], "binfmt/formats"),
       ("binfmt.dwarf", ["binary", "unicode", "digest", "binfmt"], "binfmt/dwarf"),
       ("x64.forms", ["binary", "digest", "x64"], "x64/forms"),
       ("x64.buffer", ["binary", "x64"], "x64/buffer"),
       ("aarch64.forms", ["binary", "digest", "aarch64"], "aarch64/forms"),
       ("aarch64.buffer", ["binary", "aarch64"], "aarch64/buffer"),
       ("native.image", ["binary", "unicode", "digest", "x64", "aarch64", "binfmt", "native"], "native/image"),
       ("native.asm_a64", ["binary", "unicode", "digest", "x64", "aarch64", "binfmt", "native"], "native/asm_a64"),
       ("native.object", ["binary", "unicode", "digest", "x64", "aarch64", "binfmt", "native"], "native/object"),
       ("link.link", ["binary", "unicode", "digest", "aarch64", "binfmt", "link"], "link/link"),
       ("link.pe_link", ["binary", "unicode", "digest", "aarch64", "binfmt", "link"], "link/pe_link")]
  fun files libraries =
    let
      fun one "unit" = unit ()
        | one "property" = random @ Hosts.portable "test/property" @ Hosts.portable "test/property/basis"
        | one "compiler-state" = ["lib/collections/ord_key_sig.sml", "lib/collections/ord_map_sig.sml", "lib/collections/ord_map.sml", "lib/compiler/util/stamp_table.sml", "lib/compiler/state_sig.sml", "lib/compiler/state.sml"]
        | one lib = Hosts.portable lib
      fun dedup ([], _) = []
        | dedup (f :: fs, seen) =
            if List.exists (fn x => x = f) seen then dedup (fs, seen)
            else f :: dedup (fs, f :: seen)
    in if null libraries then random else dedup (List.concat (List.map one libraries), []) end

  val out = run ^ "/lib-hosts"
  fun location (host, label) = out ^ "/" ^ host ^ "/" ^ label
  val deviations = "tests/lib/deviations.txt"
  fun explains ls host label = Expectations.find (ls, {way = "native:" ^ host, path = label, label = NONE})

  (* A known hang: a line HOST-HANG says that a host's run of the program
     never ends, for a bug of the host's own, and names the host with the
     version make hosts installed, native:HOST@VERSION. The test is not run:
     it is reported as skipped, with the line, and costs nothing, where it
     would wait for its timeout. A host of another version runs it again
     (a hang that remains then fails as a timeout, and its end is judged as
     any run), and the host's @stale fails while a line names a version
     that is not installed. RUNE_HOST_HANGS=run runs the known hangs all the
     same: a run that still times out is explained by its line, and one
     that ends fails, so that the line goes. *)
  val runHangs = env ("RUNE_HOST_HANGS", "") = "run"
  (* the host's version: $RUNE_HOSTS/HOST is a link to HOST-VERSION
     (scripts/fetch-hosts.sh); none for a host its variable names elsewhere *)
  fun installed host =
    let
      val variable = case List.find (fn (n, _, _) => n = host) Hosts.settings of SOME (_, v, _) => v | NONE => ""
      val base = OS.Path.file (OS.FileSys.readLink (Hosts.home ^ "/" ^ host))
      val prefix = host ^ "-"
    in
      if isSome (OS.Process.getEnv variable) orelse not (String.isPrefix prefix base) then NONE
      else SOME (String.extract (base, size prefix, NONE))
    end
    handle OS.SysErr _ => NONE
  fun hangOf ls host label =
    case installed host of
      NONE => NONE
    | SOME v => List.find (fn l : Expectations.line => #category l = "HOST-HANG"
                             andalso Expectations.glob (#way l, "native:" ^ host ^ "@" ^ v)
                             andalso Expectations.glob (#path l, label)) ls
  (* the line as the report gives it: the file's own path and the number *)
  fun place (l : Expectations.line) = deviations ^ ":" ^ Int.toString (#number l)

  fun reference () =
    let
      val () = mkdirs out
      val log = out ^ "/reference.err"
      fun command args stdout = exec {cmd = args, dir = NONE, stdin = "", stdout = stdout, stderr = log, timeout = 60}
    in
      if command [env ("CC", "cc"), "-O2", "-o", out ^ "/random-reference", "tests/lib/random/reference.c"] log = 0
         andalso command [out ^ "/random-reference"] (out ^ "/random-kat.expected") = 0 then ()
      else say ("FAIL random-reference: does not build or run: " ^ firstLine log ^ "\n")
    end

  fun outputOK kind output expected fingerprint =
    let
      val ls = lines output
      fun starts p = List.exists (String.isPrefix p) ls
      val props = starts "PASS" andalso not (starts "FAIL")
      val kat = String.concat (List.map (fn l => l ^ "\n")
                    (List.filter (fn l => List.exists (fn p => String.isPrefix p l) ["seed", "split", "below"]) ls))
      val prints = List.mapPartial (fn l => if String.isPrefix "fingerprint" l then
                     (case String.fields (fn c => c = #" ") l of _ :: f :: _ => SOME f | _ => SOME "") else NONE) ls
    in case kind of
         "kat" => kat = expected
       | "props" => props
       | "core" => props andalso String.concatWith "\n" prints = fingerprint
       | _ => false
    end

  fun accepts kind {built, status, output} expected fingerprint =
    built andalso status = 0 andalso outputOK kind output expected fingerprint

  (* These two new generator deviations have exact observed failure shapes.
     A different assertion, build failure, timeout, or post-PASS crash must
     remain a failure even when a label has a HOST-BUG entry. *)
  fun generatorHostBug host label {built, status, output} =
    if label <> "ffi.model.generate" then true
    else if String.isPrefix "smlnj" host then
      let fun verdict [] = ""
            | verdict (line :: rest) =
                if String.isPrefix "PASS " line then String.concat (List.map (fn s => s ^ "\n") (line :: rest))
                else if List.exists (fn prefix => String.isPrefix prefix line) ["FAIL ", "SKIP ", "SUMMARY ", "  - "] then ""
                else verdict rest
      in built andalso status = 1 andalso verdict (lines output) = read "tests/lib/ffi/model/generate.smlnj.expected" end
    else if host = "mlkit" then built andalso status = 139 andalso output = ""
    else true

  fun generatorNoRegionInference () =
    let
      val host = Hosts.get "mlkit"
      val dir = location ("mlkit", "ffi.model.generate-no-ri")
      val () = mkdirs dir
      val wrapper = OS.FileSys.fullPath dir ^ "/mlkit-no-ri"
      val () = write (wrapper, "#!/bin/sh\nexec " ^ quote (#program host) ^ " -no_ri \"$@\"\n")
      val () = Posix.FileSys.chmod (wrapper, Posix.FileSys.S.flags
        [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr])
      val result = Hosts.build {host = {name = "mlkit", program = wrapper, library = #library host},
        name = "generate-no-ri", sources = files ("unit" :: Hosts.ffiModel)
          @ ["tests/lib/ffi/model/generate.sml"], dir = dir, runDir = root, timeout = 600, memory = 2048}
      val expected = read "tests/lib/ffi/model/generate.smlnj.expected"
      (* The positive comparison still checks every named verdict, in order. *)
      val expected = String.concat (List.map (fn line =>
        if line = "FAIL ffi/model/generate/duplicate narrowed selectors rejected" then "PASS ffi/model/generate/duplicate narrowed selectors rejected\n"
        else if line = "  - duplicate narrowed selectors rejected" then ""
        else if line = "SUMMARY 32 tests, 31 passed, 1 failed, 0 skipped" then "SUMMARY 32 tests, 32 passed, 0 failed, 0 skipped\n"
        else line ^ "\n") (lines expected))
      val () = write (dir ^ "/output", #output result)
    in
      if #built result andalso #status result = 0 andalso #output result = expected then
        say "PASS unchanged generator: 32 checks on MLKit -no_ri\n"
      else say ("FAIL MLKit generator -no_ri control: " ^ #messages result ^ #output result ^ "\n")
    end

  (* The memory a test's build and run may take, in MB (its address space,
     Hosts.build). compiler.syntax's large declaration (E20's reproducer)
     takes SML/NJ 2026.2 to 2.07 GB at its peak, which 2 GiB stopped
     ("unable to allocate minimum size", the nightly of 2026-11-07), and
     MLton's build of it to 2.07 GB too. compiler.analysis, on the same
     libraries, peaks at 1.82 to 1.89 GB resident on SML/NJ 2026.2 and
     2.09 GB on MLton, the latter 6 MB short of 2 GiB; SML/NJ 2026.2 exited with
     status 1 at 1.89 GB in the nightly of 2026-12-08 (run 47978393137)
     and passed the night before on the same commit *)
  fun memoryOf label =
    if label = "compiler.syntax" orelse label = "compiler.analysis" then 3072 else 2048

  (* The seconds a test's build and its run may each take (Hosts.build),
     unless LIB_HOST_TIMEOUT says. The compiler's programs build most of its
     libraries: MLKit took 444 to 532 s for each of the three alone and ran
     past 600 s under a run of -j 8 (2026-12-13), SML/NJ 2026.2's
     compiler.syntax 566 s, CI's hosts job 286 to 300 s (nightly
     49092946586). Twice the slowest seen alone, under the job's 1800 s *)
  fun timeoutOf label =
    case Int.fromString (env ("LIB_HOST_TIMEOUT", "")) of
      SOME s => s
    | NONE => if String.isPrefix "compiler." label then 1200 else 600

  (* The last lines of a session's log, for the line of its failure: the
     runner keeps a failed job's stdout, not its build directory, so what a
     host said last (SML/NJ's "Fatal error -- unable to allocate minimum
     size" or a bogus fault) would go with the directory (the nightlies
     44860744095 and 47978393137) *)
  fun logEnd text =
    let
      val ls = lines text
      val ls = List.drop (ls, Int.max (0, length ls - 5))
      fun clip l = if size l > 200 then String.substring (l, 0, 200) ^ "..." else l
    in if null ls then "" else "; log ends: " ^ String.concatWith " | " (List.map clip ls) end

  (* What a host's build and run of a library test gave, which is kept
     (HostOutputs, where RUNE_HOST_OUTPUTS names a directory; the
     testing-time roadmap's M5) under a key of the host (its version and
     pin), the test's label and limits, what it compiles (the libraries'
     files and its own), what it may read (readsOf, below), the
     environment it reads, and what runs the host (Hosts, this file, the
     runner's library); the judgement below is made again each time, of
     the output kept or new. Kept is an output whose judgement passed or
     was explained, by no line HOST-FLAKY, and that did not run out of its
     time or leave a process behind; a kept output whose judgement fails
     is not taken: the host runs again, and its output replaces the kept
     one where it is kept *)
  type output = {built : bool, status : int, output : string, messages : string}
  val environment = [("terminal.session", ["TERM", "TERM_PROGRAM", "INSIDE_EMACS", "WT_SESSION"])]

  (* What a test reads that no string of its source names, by a path it
     makes as it runs, as a trace of every test's run on Poly/ML found
     (strace -f, 2026-12-13; docs/testing.md, Hosts): a path of the tree,
     every file below it (one that is not there is named as missing, so
     that its coming is a change), or the libraries installed, by which a
     compiler's session on lib (C.session {lib = SOME "lib", ...}) finds a
     library: the names in lib and each library.build below it. Such a
     session asks for library.build at the root as well, and
     compiler.analysis's reads the Basis's files. It reads lib/cache too,
     the frozen layer, which no key names: a record there is believed only
     where every file it was made of is as it was (docs/build.md, A
     library's index), so that what it gives is what those files give.
     runner/host-adapter holds each test's key to the reads traced *)
  datatype read = Path of string | Installed
  val reads = [("compiler.api", [Installed, Path "library.build"]),
               ("compiler.analysis", [Installed, Path "library.build", Path "lib/basis"])]

  (* the libraries installed: the names in lib, and each library.build
     below it, from the root; not lib/cache, the libraries' cache *)
  fun installedLibraries () =
    let
      val names = List.filter (fn n => n <> "cache" andalso not (String.isPrefix "." n)) (sort (entries (fromRoot "lib")))
      val files = List.concat (List.map (fn n => HostOutputs.tree (fromRoot ("lib/" ^ n))) names)
    in (names, List.filter (fn p => OS.Path.file p = "library.build") files) end

  (* what a test whose program is `source` may read, and its key names:
     words, and files from the root (every file of its own directory, each
     file that a string of its source names in the tree, and its reads) *)
  fun readsOf (label, source) =
    let
      fun one (Path p) = ([], HostOutputs.tree (fromRoot p))
        | one Installed = let val (names, files) = installedLibraries () in (["libraries " ^ String.concatWith " " names], files) end
      val declared = List.map one (case List.find (fn (l, _) => l = label) reads of SOME (_, rs) => rs | NONE => [])
    in
      {words = List.concat (List.map #1 declared),
       files = HostOutputs.tree (fromRoot (OS.Path.dir source)) @ HostOutputs.named (fromRoot source)
               @ List.concat (List.map #2 declared)}
    end

  fun outputKey (host, label, sources) =
    let
      val h = Hosts.get host
      val dir = location (host, label)
      val {words = readWords, files = readFiles} = readsOf (label, List.last sources)
      val variables = case List.find (fn (l, _) => l = label) environment of SOME (_, vs) => vs | NONE => []
    in
      Option.map (fn harness =>
        HostOutputs.key {words = ["library", "label " ^ label, "timeout " ^ Int.toString (timeoutOf label),
                                  "memory " ^ Int.toString (memoryOf label), "hangs " ^ env ("RUNE_HOST_HANGS", "")]
                                 @ List.map (fn v => "environment " ^ v ^ "=" ^ env (v, "")) variables
                                 @ readWords
                                 @ HostOutputs.hostWords (h, Hosts.versionLine h dir),
                         files = List.map (fn p => (HostOutputs.relative [] p, p)) (harness @ List.map fromRoot sources @ readFiles)}
                        (dir ^ "/output-key"))
        (HostOutputs.harness {files = ["tests/runner/libhosts.sml"], variables = []})
    end
  fun keptOutput e =
    case String.tokens Char.isSpace (read (e ^ "/status")) of
      [built, status] => (case Int.fromString status of
                            SOME n => SOME {built = built = "built", status = n, output = read (e ^ "/output"),
                                            messages = read (e ^ "/messages")} : output option
                          | NONE => NONE)
    | _ => NONE

  fun one (host, label) =
    let
      val t = case List.find (fn t : test => #label t = label) tests of
                SOME t => t | NONE => raise Fail ("unknown library test: " ^ label)
      val dir = location (host, label)
      val sources = files (#libraries t) @ [#source t]
      fun build () =
        let val r = Hosts.build {host = Hosts.get host, name = label, sources = sources, dir = dir, runDir = root,
                                 timeout = timeoutOf label, memory = memoryOf label}
        in {built = #built r, status = #status r, output = #output r, messages = #messages r} : output end
      (* Shell command substitution strips trailing newlines, not spaces. *)
      val fingerprint = Substring.string (Substring.dropr (fn c => c = #"\n")
                          (Substring.full (read "tests/lib/property/fingerprint.expected")))
      val ls = Expectations.read deviations
      (* the judgement of a build's output: the line it says, none for a
         pass, whether it fails, and whether its output may be kept *)
      fun judge (result : output) =
        let
          val output = Hosts.libraryOutput host (#output result)
          val passed = accepts (#judge t) {built = #built result, status = #status result, output = output}
                                 (read (out ^ "/random-kat.expected"))
                                 fingerprint
          val log = logEnd (if #built result then #output result else #messages result)
          val ended = #status result = 124 orelse #status result = 125
        in
          case hangOf ls host label of
            SOME l =>
              if #built result andalso #status result = 124 then
                {passed = passed, fails = false, keep = false,
                 line = SOME ("EXPLAINED " ^ host ^ " " ^ label ^ ": HOST-HANG: it still hangs (" ^ place l ^ "): " ^ #reason l ^ "\n")}
              else {passed = passed, fails = true, keep = false,
                    line = SOME ("FAIL " ^ host ^ " " ^ label ^ ": the known hang of " ^ place l ^ " has ended: "
                                 ^ (if passed then "it passes" else if not (#built result) then "it does not build"
                                    else "it exited with " ^ Int.toString (#status result))
                                 ^ "; remove the line, or give a failure a line of its own (see " ^ dir ^ ")" ^ log ^ "\n")}
          | NONE =>
          if passed then {passed = true, fails = false, keep = not ended, line = NONE}
          else case explains ls host label of
            SOME l => if generatorHostBug host label {built = #built result, status = #status result, output = output} then
              {passed = false, fails = false, keep = not ended andalso #category l <> "HOST-FLAKY",
               line = SOME ("EXPLAINED " ^ host ^ " " ^ label ^ ": " ^ #category l ^ ": " ^ #reason l ^ "\n")}
            else
              let
                fun hasBogusFault s =
                  String.isSubstring "Fatal error -- bogus fault not in ML" s
                  orelse String.isSubstring "Fatal error -- bogus overflow fault" s
                val isBogusFault =
                  #status result <> 0
                  andalso (hasBogusFault (#output result) orelse hasBogusFault (#messages result))
                val flakyOpt =
                  if isBogusFault then
                    List.find (fn f : Expectations.line =>
                      #category f = "HOST-FLAKY"
                      andalso Expectations.glob (#way f, "native:" ^ host)
                      andalso Expectations.glob (#path f, label)) ls
                  else NONE
              in
                case flakyOpt of
                  SOME fl =>
                    {passed = false, fails = false, keep = false,
                     line = SOME ("EXPLAINED " ^ host ^ " " ^ label ^ ": " ^ #category fl ^ ": " ^ #reason fl ^ "\n")}
                | NONE =>
                    {passed = false, fails = true, keep = false,
                     line = SOME ("FAIL " ^ host ^ " " ^ label ^ ": failure differs from the recorded generator HOST-BUG (see " ^ dir ^ ")" ^ log ^ "\n")}
              end
          | NONE => {passed = false, fails = true, keep = false,
                     line = SOME ("FAIL " ^ host ^ " " ^ label ^ ": "
                         ^ (if #status result = 124 then "ran past its " ^ Int.toString (timeoutOf label) ^ " s (LIB_HOST_TIMEOUT)"
                            else if not (#built result) then "does not build" else if #status result <> 0 then
                              (if #status result = 125 then "left a process behind" else "exited with " ^ Int.toString (#status result))
                              else "the " ^ #judge t ^ " oracle differs")
                         ^ " (see " ^ dir ^ ")" ^ log ^ "\n")}
        end
      val name = "lib-hosts/" ^ host ^ "/" ^ label
      val k = if HostOutputs.enabled () then outputKey (host, label, sources) else NONE
      val kept = case k of NONE => NONE | SOME k => Option.mapPartial keptOutput (HostOutputs.find k)
      val (result, verdict, ran) =
        case kept of
          SOME r =>
            let val v = judge r
            in if not (#fails v) then (HostOutputs.note ("reused", name); say ("REUSED the output kept under " ^ valOf k ^ "\n"); (r, v, false))
               else (HostOutputs.note ("refused", name);
                     say ("REFUSED the output kept under " ^ valOf k ^ ", whose judgement fails: building again\n");
                     let val r = build () in (r, judge r, true) end)
            end
        | NONE => let val r = build () in (r, judge r, true) end
      val () = mkdirs dir
      val () = write (dir ^ "/output", Hosts.libraryOutput host (#output result))
      val () = write (dir ^ "/result", if #passed verdict then "PASS\n" else "FAIL\n")
      val () =
        case k of
          SOME k => if not ran then () else
            (HostOutputs.note ("ran", name);
             if not (#keep verdict) then
               HostOutputs.noteWhy ("unkept", name, case #line verdict of
                   SOME l => l
                 | NONE => "it ran out of its time or left a process behind (status " ^ Int.toString (#status result) ^ ")\n")
             else
               let val status = dir ^ "/kept.status" and output = dir ^ "/kept.output" and messages = dir ^ "/kept.messages"
               in write (status, (if #built result then "built " else "unbuilt ") ^ Int.toString (#status result) ^ "\n");
                  write (output, #output result); write (messages, #messages result);
                  HostOutputs.keep (k, [("status", status), ("output", output), ("messages", messages)]);
                  HostOutputs.note ("kept", name)
               end)
        | NONE => ()
    in
      case #line verdict of SOME l => say l | NONE => ()
    end

  fun unused ls host failed =
    List.filter (fn l : Expectations.line =>
      #category l <> "HOST-FLAKY" andalso Expectations.glob (#way l, "native:" ^ host)
      andalso not (List.exists (fn label => isSome (Expectations.find ([l], {way = "native:" ^ host, path = label, label = NONE}))) failed)) ls

  (* a known hang of the host that names a version other than the one
     installed: its test ran, and the line is left to be carried or removed *)
  fun otherVersion ls host =
    case installed host of
      NONE => []
    | SOME v => List.filter (fn l : Expectations.line => #category l = "HOST-HANG"
                                andalso String.isPrefix ("native:" ^ host ^ "@") (#way l)
                                andalso not (Expectations.glob (#way l, "native:" ^ host ^ "@" ^ v))) ls
  (* a known hang of the host installed that names no program *)
  fun hangsOfNone ls host =
    case installed host of
      NONE => []
    | SOME v => List.filter (fn l : Expectations.line => #category l = "HOST-HANG"
                                andalso Expectations.glob (#way l, "native:" ^ host ^ "@" ^ v)
                                andalso not (List.exists (fn t : test => Expectations.glob (#path l, #label t)) tests)) ls

  fun stale host =
    let
      val failed = List.map #label (List.filter (fn t : test => read (location (host, #label t) ^ "/result") = "FAIL\n") tests)
      val ls = Expectations.read deviations
    in List.app (fn l => say ("FAIL stale " ^ host ^ ": " ^ Expectations.describe l ^ "\n")) (unused ls host failed);
       List.app (fn l => say ("FAIL stale " ^ host ^ ": " ^ Expectations.describe l ^ ": the host installed is "
                              ^ host ^ "-" ^ getOpt (installed host, "?") ^ ", on which the test ran\n"))
                (otherVersion ls host);
       List.app (fn l => say ("FAIL stale " ^ host ^ ": " ^ Expectations.describe l ^ ": it names no program\n"))
                (hangsOfNone ls host) end

  fun command ["lib-host-reference"] = SOME reference
    | command ["lib-host-one", host, label] = SOME (fn () => one (host, label))
    | command ["lib-host-generate-no-ri"] = SOME generatorNoRegionInference
    | command ["lib-host-stale", host] = SOME (fn () => stale host)
    | command _ = NONE

  (* the targets of make a subcommand runs (Test.needs): the native code's
     tools for native-*, which the asan preparations make themselves, the
     collector of the hosts' laws the matrix's controller is faulted in, and
     the compiler and VM of the runner's command line's fixture *)
  fun made args =
    case args of
      ["matrix-controller-faults"] => ["bin/rune", "bin/rune-generate", "bin/rune-laws-hosts"]
    | ["runner-cli"] => ["bin/rune", "bin/runevm"]
    | c :: _ => if String.isPrefix "native-prepare" c then []
                else if String.isPrefix "native-" c then
                  ["bin/rune-native-check"]
                else []
    | [] => []
  fun jobIn pools (name, args, after, memory) =
    Test.needs (made args) (Test.it name {program = "/bin/sh",
                  args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map quote args)],
                  env = NONE, dir = SOME ".", stdin = NONE,
                  timeout = Time.fromSeconds 1800, cap = 0, cpus = 1, memory = memory, pools = pools, exclusive = false,
                  after = after, judge = failLines} : Run.command Test.tree)
  fun job x = jobIn [] x

  (* a known hang is a test pending with its line, unless RUNE_HOST_HANGS=run *)
  fun hangs host label =
    if runHangs then NONE
    else Option.map (fn l => "known hang: " ^ place l ^ ": " ^ #reason l) (hangOf (Expectations.read (fromRoot deviations)) host label)

  val tree = Test.tag "nightly" (Test.tag "library" (Test.tag "test-lib-hosts"
    (Test.tag "component:hosts"
      (Test.describe "lib-hosts"
        (Test.requires ["cc"] (job ("@reference", ["lib-host-reference"], [], 100)) ::
         List.map (fn host => HostSuites.suite host
           (Test.describe host
             (List.map (fn t : test =>
                let val j = job (#label t, ["lib-host-one", host, #label t], ["lib-hosts/@reference"], memoryOf (#label t))
                in case hangs host (#label t) of SOME why => Test.pending why j | NONE => j end) tests
              (* MLKit's builds run side by side, as the other hosts' do:
                 each compiles copies of its sources in a directory of its
                 own (Hosts.build), and MLKit's library in its default mode
                 only reads the cache its release ships. -no_ri's mode, GC,
                 the release lacks: its first build writes that cache into
                 MLKit's library, so -no_ri's builds take turns, the FFI
                 model's among them (the pool matrix) *)
              @ (if host = "mlkit" then [jobIn ["matrix"] ("ffi.model.generate-no-ri", ["lib-host-generate-no-ri"], ["lib-hosts/@reference"], 2048)] else [])
              @ [job ("@stale", ["lib-host-stale", host], List.map (fn t : test => "lib-hosts/" ^ host ^ "/" ^ #label t) tests, 10)])))
           Hosts.names)))))
end
