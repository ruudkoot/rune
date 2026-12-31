(* runedoc, the documentation generator: the command line.
   docs/plans/docgen.md is the plan. *)
structure DocMain =
struct
  (* many lines, so into the block of stdOut: print would write each *)
  fun println s = TextIO.output (TextIO.stdOut, s ^ "\n")
  fun eprintln s = TextIO.output (TextIO.stdErr, s ^ "\n")

  exception Usage of string
  exception RenderFailed of string

  val usage =
    "usage: runedoc --library NAME --out DIR [--check] [--title TEXT]\n\
    \               [--render] [--artifacts-dir DIR] [--existing-manifest FILE]\n\
    \               [--rune PATH] [--runevm PATH]\n\
    \       runedoc --overview DIR [--check]\n\
    \               --library-page NAME [REL]...\n\
    \       runedoc --library NAME --examples DIR\n\
    \       runedoc --library NAME --laws DIR\n\
    \       runedoc --library NAME --artifacts-program FILE [--existing-manifest FILE]\n\
    \       runedoc (--page | --dump-ir | --lint) FILE...\n\
    \  --library NAME  document the library LIBDIR/NAME, which has a library.build;\n\
    \                  a NAME that begins with / or . is the directory itself.\n\
    \                  A library other than LIBDIR/basis is read on top of it,\n\
    \                  after the libraries its build file requires\n\
    \  --basis-docs DIR  for a library on top of LIBDIR/basis: where its pages\n\
    \                  are, from DIR of --out, for the links to what it names\n\
    \                  of the basis library (without it, those are plain code)\n\
    \  --library-docs NAME DIR  as --basis-docs, for the library NAME that this\n\
    \                  one is written on (# library: NAME); repeatable\n\
    \  --out DIR       write the documentation there, and remove the pages\n\
    \                  that are no longer generated\n\
    \  --check         write nothing: fail if DIR is not what would be written\n\
    \  --title TEXT    the title of the pages when the library has no README.md.\n\
    \                  A README.md that begins with a heading names the library,\n\
    \                  and that heading is the title; TEXT then has to be the same\n\
    \  --overview DIR  write DIR/README.md, DIR/depends.md and DIR/index/*.md, the\n\
    \                  overview, library dependency graph and global identifier index\n\
    \                  of the libraries named with --library-page, grouped by the\n\
    \                  Area of each library's README.md, and stop; with --check,\n\
    \                  fail if they are not what would be written. A library's row\n\
    \                  is the heading of that file and its first paragraph\n\
    \  --library-page NAME [REL]\n\
    \                  one library of that overview: NAME as --library takes it,\n\
    \                  and REL the directory of its pages under DIR (NAME, when\n\
    \                  REL is left out). Its name is the heading of its README.md.\n\
    \                  Repeat it, in the order the overview lists the libraries\n\
    \                  within an area\n\
    \  --conventions REL  link the conventions page to REL, and do not write\n\
    \                  conventions.md in the library's own tree\n\
    \  --emit-conventions  also write that page at REL (the Basis Library writes\n\
    \                  the one copy, docs/lib/conventions.md)\n\
    \  --tests DIR     the test suite whose checks the pages list (its labels\n\
    \                  name the members they check)\n\
    \  --annotations FILE  what others say about the members, as lines\n\
    \                  `label-glob | whom it is about | text`; shown with the\n\
    \                  members that have a check with such a label\n\
    \  --law-skips FILE  the laws that do not hold, or are not tested, as\n\
    \                  lines `label-glob | FAILS or UNTESTED | why`, where\n\
    \                  the glob matches a law's label at a structure; each is\n\
    \                  marked on its page\n\
    \  --examples DIR  write the examples of the comments, claims of type bool,\n\
    \                  as a program for each signature, and stop\n\
    \  --laws DIR      write the laws of the comments as a program for each\n\
    \                  signature, holding each at every structure that\n\
    \                  implements it, and stop; compile one with\n\
    \                  rune --library test/property/basis --library test/property\n\
    \  --artifacts-program FILE  emit a batched SML + .build figure renderer\n\
    \                  program at FILE when the library declares figures, and stop\n\
    \  --artifacts-dir DIR  read rendered artifacts (`artifacts.tsv` and `fig/`)\n\
    \                  from DIR when building or checking documentation\n\
    \  --existing-manifest FILE  reuse unchanged artifacts from FILE (`artifacts.tsv`)\n\
    \                  whose `(id, kind, source_hash)` and `.svg` bytes match\n\
    \  --render        compile and execute the batched figure renderer via `rune`\n\
    \                  and `runevm` before writing documentation\n\
    \  --rune PATH     path to the `rune` compiler executable (with `--render`)\n\
    \  --runevm PATH   path to the `runevm` executable (with `--render`)\n\
    \  --labels        print the checks of the suite of --tests and stop\n\
    \  --check-coverage  with --library and --tests: every value and exception\n\
    \                  that a signature specifies has a check for every\n\
    \                  structure that implements it\n\
    \  --page      print the pages of the signatures that the files declare\n\
    \  --dump-ir   print what is extracted from the files (the intermediate\n\
    \              representation, in the text form the tests compare)\n\
    \  --lint      check the comments of the files: every comment is in the\n\
    \              language of doc comments, and those that document\n\
    \              something say it in the way the generator can use\n\
    \  --palette DIR  write the palette of the roles as palette.css and\n\
    \              palette.json (for an editor's theme) to DIR, and stop; with\n\
    \              --check, fail if they are not what would be written\n\
    \  --color=WHEN  colour the diagnostics: always, never or auto (the\n\
    \              default: when the standard error is a terminal)\n\
    \  --diagnostics=full|short  show the source lines of a diagnostic, or\n\
    \              its first line only (the default: full on a terminal)\n\
    \  --diagnostics-json FILE  also write the diagnostics to FILE as JSON\n\
    \  --unicode[=ENC]  read the files as rune --unicode[=ENC] reads its inputs,\n\
    \              so that their names may be Unicode (docs/units.md, Source modes)\n\
    \  --lib DIR   the directory of the libraries (the wrappers pass it)\n\
    \  --version   print the version\n\
    \  --help      print this text\n"

  val progName : string ref = ref ""
  val libDir : string option ref = ref NONE
  val inputs : string list ref = ref []
  val dumpIR = ref false
  val page = ref false
  val library : string option ref = ref NONE
  val out : string option ref = ref NONE
  val basisDocs : string option ref = ref NONE
  val libraryDocs : (string * string) list ref = ref []
  val title : string option ref = ref NONE
  val check = ref false
  val tests : string option ref = ref NONE
  val annotations : string option ref = ref NONE
  val lawSkips : string option ref = ref NONE
  val examples : string option ref = ref NONE
  val lawsDir : string option ref = ref NONE
  val artifactsProgram : string option ref = ref NONE
  val artifactsDir : string option ref = ref NONE
  val existingManifest : string option ref = ref NONE
  val render = ref false
  val runePath : string option ref = ref NONE
  val runevmPath : string option ref = ref NONE
  val labels = ref false
  val checkCoverage = ref false
  val lint = ref false
  val palette : string option ref = ref NONE
  val overview : string option ref = ref NONE
  val libraryPages : (string * string) list ref = ref []
  val conventionsHref : string option ref = ref NONE
  val emitConventions = ref false
  val color = ref Color.WhenTerminal
  val diagnostics : bool option ref = ref NONE
  val diagnosticsJson : string option ref = ref NONE
  val showHelp = ref false
  val showVersion = ref false

  fun parse (args : string list) : unit =
    case args of
      [] => ()
    | "--lib" :: dir :: rest => (libDir := SOME dir; DocElab.libRoot := SOME dir; parse rest)
    | "--lib" :: [] => raise Usage "--lib needs a directory"
    | "--dump-ir" :: rest => (dumpIR := true; parse rest)
    | "--page" :: rest => (page := true; parse rest)
    | "--check" :: rest => (check := true; parse rest)
    | "--library" :: name :: rest => (library := SOME name; parse rest)
    | "--out" :: dir :: rest => (out := SOME dir; parse rest)
    | "--basis-docs" :: dir :: rest => (basisDocs := SOME dir; parse rest)
    | "--library-docs" :: name :: dir :: rest => (libraryDocs := !libraryDocs @ [(name, dir)]; parse rest)
    | "--title" :: text :: rest => (title := SOME text; parse rest)
    | "--tests" :: dir :: rest => (tests := SOME dir; parse rest)
    | "--annotations" :: file :: rest => (annotations := SOME file; parse rest)
    | "--law-skips" :: file :: rest => (lawSkips := SOME file; parse rest)
    | "--examples" :: dir :: rest => (examples := SOME dir; parse rest)
    | "--laws" :: dir :: rest => (lawsDir := SOME dir; parse rest)
    | "--artifacts-program" :: file :: rest => (artifactsProgram := SOME file; parse rest)
    | ["--artifacts-program"] => raise Usage "--artifacts-program needs a file"
    | "--artifacts-dir" :: dir :: rest => (artifactsDir := SOME dir; parse rest)
    | ["--artifacts-dir"] => raise Usage "--artifacts-dir needs a directory"
    | "--existing-manifest" :: file :: rest => (existingManifest := SOME file; parse rest)
    | ["--existing-manifest"] => raise Usage "--existing-manifest needs a file"
    | "--render" :: rest => (render := true; parse rest)
    | "--rune" :: p :: rest => (runePath := SOME p; parse rest)
    | ["--rune"] => raise Usage "--rune needs a path"
    | "--runevm" :: p :: rest => (runevmPath := SOME p; parse rest)
    | ["--runevm"] => raise Usage "--runevm needs a path"
    | "--labels" :: rest => (labels := true; parse rest)
    | "--check-coverage" :: rest => (checkCoverage := true; parse rest)
    | "--lint" :: rest => (lint := true; parse rest)
    | "--palette" :: dir :: rest => (palette := SOME dir; parse rest)
    | "--overview" :: dir :: rest => (overview := SOME dir; parse rest)
    | "--overview" :: [] => raise Usage "--overview needs a directory"
    | "--library-page" :: name :: rest =>
        let
          val (rel, rest') =
            case rest of
              r :: rs => if String.size r > 0 andalso String.sub (r, 0) = #"-" then (name, rest) else (r, rs)
            | [] => (name, [])
        in
          libraryPages := !libraryPages @ [(name, rel)];
          parse rest'
        end
    | "--library-page" :: _ => raise Usage "--library-page needs a library"
    | "--conventions" :: rel :: rest => (conventionsHref := SOME rel; parse rest)
    | "--conventions" :: [] => raise Usage "--conventions needs the path of the page"
    | "--emit-conventions" :: rest => (emitConventions := true; parse rest)
    | "--diagnostics-json" :: file :: rest => (diagnosticsJson := SOME file; parse rest)
    | "--diagnostics=full" :: rest => (diagnostics := SOME true; parse rest)
    | "--diagnostics=short" :: rest => (diagnostics := SOME false; parse rest)
    | "--version" :: rest => (showVersion := true; parse rest)
    | "--help" :: rest => (showHelp := true; parse rest)
    | "-h" :: rest => (showHelp := true; parse rest)
    | "--unicode" :: rest => (DocSource.mode := Source.Unicode Source.Utf8; parse rest)
    | arg :: rest =>
        if String.isPrefix "--unicode=" arg then
          (case Source.modeNamed (String.extract (arg, 2, NONE)) of
             SOME m => (DocSource.mode := m; parse rest)
           | NONE => raise Usage ("--unicode=ENC takes utf8 or latin1, not " ^ String.extract (arg, 10, NONE)))
        else if String.isPrefix "--color=" arg then
          (case Color.choiceNamed (String.extract (arg, 8, NONE)) of
             SOME c => (color := c; parse rest)
           | NONE => raise Usage ("--color takes always, never or auto, not " ^ String.extract (arg, 8, NONE)))
        else if String.isPrefix "-" arg then raise Usage ("unknown option " ^ arg)
        else (inputs := !inputs @ [arg]; parse rest)

  fun load (path : string) : DocIR.module list =
    DocExtract.file path
    handle IO.Io _ => raise Usage ("cannot read " ^ path)

  (* --lint: what extraction has to say about a file, and the grammar of
     every comment in it, also of those that document nothing. *)
  fun lintFile (path : string) : unit =
    let
      val modules = load path
      fun lintDoc (doc : DocIR.doc) =
        List.app (fn DocText.Artifact {code, span, ...} =>
                      (let
                         val (prog, _) = Parser.parseTokensWith (Lexer.tokenize (Source.fromString ("<figure>", "val it = (" ^ code ^ ")")), Fixity.initial)
                         val bads = DocArtifacts.lintProgram prog
                       in
                         List.app (fn bad =>
                                     DocDiag.error (span, "figure uses non-deterministic or impure `" ^ bad ^ "`, which is forbidden in documentation figures"))
                                  bads
                       end
                       handle Error.CompileError _ => ())
                   | _ => ())
                 doc
      fun lintItems items =
        List.app (fn DocIR.Prose d => lintDoc d
                   | DocIR.Item (DocIR.Entry e) =>
                       (lintDoc (#doc e);
                        case #body e of SOME inner => lintItems inner | NONE => ())
                   | _ => ())
                 items
      fun lintMod m =
        case m of
          DocIR.Signature {doc, body, ...} => (lintDoc doc; lintItems body)
        | DocIR.Struct {doc, subs, ...} => (lintDoc doc; List.app lintMod subs)
        | DocIR.Functor {doc, ...} => lintDoc doc
        | DocIR.Decl {doc, ...} => lintDoc doc
      val () = List.app lintMod modules
      val src = DocSource.load path
      fun gap i =
        List.app (fn {start, stop} =>
                    ignore (DocText.parse (fn why => DocDiag.error ({file = DocSource.name src, start = start, stop = stop}, why))
                                          (DocComments.textOf (src, start, stop))))
                 (DocSource.commentsBefore (src, i))
      fun loop i = if i >= DocSource.numTokens src then () else (gap i; loop (i + 1))
    in
      loop 0
    end

  (* Diagnostics go to the standard error, in source order; an error among
     them fails the run after everything has been reported. *)
  fun report () : OS.Process.status =
    (List.app eprintln (DocDiag.lines ());
     if DocDiag.numErrors () > 0 then OS.Process.failure else OS.Process.success)

  (* --page: the pages of the signatures of some files, which can refer to
     each other and to nothing else. *)
  fun pages (paths : string list) : unit =
    let
      val modules = List.concat (List.map load paths)
      val (claims, index, _, envAt) = DocSite.envOf (modules, "", [], [], NONE, [])
      val () = DocClaims.checkNames (#signatures index) claims
      val env = envAt "../"
    in
      List.app (fn DocIR.Signature s => print (DocPage.signaturePage (env, "Library") s ^ "\n") | _ => ()) modules;
      DocSite.verify (env, NONE)
    end

  (* The directory of the library NAME: LIBDIR/NAME, or NAME itself when it
     is an absolute host path or begins with . (as the compiler reads
     --library). *)
  fun directoryOf (name : string) : string =
    if BasisManifest.isLibraryPath name then name
    else case !libDir of SOME d => BasisManifest.libraryDir (d, name) | NONE => raise Usage "no library directory (use --lib DIR)"

  (* What a library other than the Basis Library is written on: LIBDIR/basis,
     if it is there, and the libraries its build file requires, with those
     they require, in the order they are elaborated. *)
  fun preludeOf (dir : string) : DocElab.prelude =
    case !libDir of
      NONE => {root = NONE, basis = NONE, libraries = []}
    | SOME d =>
        let
          val basis = d ^ "/basis"
          fun real p = OS.FileSys.fullPath p handle OS.SysErr _ => p
          val libraries =
            List.filter (fn l => real l <> real dir)
                        (LibraryIndex.libraries (d, DocElab.requiresOf dir))
            handle BasisManifest.Usage why => raise Usage why
        in
          if real basis = real dir then {root = NONE, basis = NONE, libraries = []}
          else if OS.FileSys.access (basis ^ "/library.build", [OS.FileSys.A_READ])
          then {root = SOME d, basis = SOME basis, libraries = libraries}
          else {root = SOME d, basis = NONE, libraries = libraries}
        end

  fun resolveTool (override : string option, toolName : string) : string * bool =
    case override of
      SOME p => (p, not (String.isSubstring "/" p))
    | NONE =>
        let
          val inv = case !progName of "" => CommandLine.name () | s => s
          val rawDir = OS.Path.dir inv
          val dir = if rawDir = "" then "." else rawDir
          val sibling = OS.Path.concat (dir, toolName)
          val installed = OS.Path.mkCanonical (OS.Path.concat (dir, "../../bin/" ^ toolName))
          fun isExec p = OS.FileSys.access (p, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false
        in
          if isExec sibling then (sibling, false)
          else if isExec installed then (installed, false)
          else (toolName, true)
        end

  fun makeTempDir () : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => if d <> "" then d else "/tmp"
        | NONE => "/tmp"
      val pid = Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
      fun try i =
        let val p = OS.Path.concat (base, "runedoc-render-" ^ pid ^ "-" ^ Int.toString i)
        in (OS.FileSys.mkDir p; p)
           handle OS.SysErr _ => if i < 100 then try (i + 1) else raise RenderFailed ("cannot create temporary directory under " ^ base)
        end
    in
      try 0
    end

  fun removeTree (path : string) : unit =
    let
      val isDir = OS.FileSys.isDir path handle OS.SysErr _ => false
      val isLink = OS.FileSys.isLink path handle OS.SysErr _ => false
    in
      if isDir andalso not isLink then
        let
          val d = OS.FileSys.openDir path
          fun entries acc =
            case OS.FileSys.readDir d of
              SOME n => entries (n :: acc)
            | NONE => (OS.FileSys.closeDir d; acc)
          val names = entries [] handle ex => (OS.FileSys.closeDir d; raise ex)
        in
          List.app (fn n => removeTree (OS.Path.concat (path, n))) names;
          (OS.FileSys.rmDir path handle OS.SysErr _ => ())
        end
      else
        (OS.FileSys.remove path handle OS.SysErr _ => ())
    end
    handle OS.SysErr _ => ()

  fun runChild {program : string, search : bool, args : string list, label : string} : {stdout : string, stderr : string} =
    let
      fun closeQuiet fd = (Posix.IO.close fd handle OS.SysErr _ => ())
      fun setNonBlock fd =
        let val (flags, _) = Posix.IO.getfl fd
        in Posix.IO.setfl (fd, Posix.IO.O.flags [flags, Posix.IO.O.nonblock]) end
      fun fdNum fd = SysWord.toInt (Posix.FileSys.fdToWord fd)
      val {infd = outR, outfd = outW} = Posix.IO.pipe ()
      val {infd = errR, outfd = errW} = Posix.IO.pipe ()
        handle ex => (closeQuiet outR; closeQuiet outW; raise ex)
      val devNull =
        Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
        handle ex => (List.app closeQuiet [outR, outW, errR, errW]; raise ex)
      val () =
        (List.app (fn fd => Posix.IO.setfd (fd, Posix.IO.FD.cloexec)) [outR, outW, errR, errW, devNull];
         setNonBlock outR;
         setNonBlock errR)
        handle ex => (List.app closeQuiet [devNull, outR, outW, errR, errW]; raise ex)
      val pid =
        Subprocess.spawn
          {program = program,
           args = program :: args,
           env = NONE,
           search = search,
           dir = NONE,
           stdin = SOME (fdNum devNull),
           stdout = SOME (fdNum outW),
           stderr = SOME (fdNum errW),
           group = false,
           limits = Subprocess.unlimited}
        handle ex => (List.app closeQuiet [devNull, outR, outW, errR, errW];
                      raise RenderFailed (label ^ " failed to start (" ^ program ^ "): " ^ exnMessage ex))
      val () = List.app closeQuiet [devNull, outW, errW]
      val outChunks = ref ([] : string list)
      val errChunks = ref ([] : string list)
      val outOpen = ref true
      val errOpen = ref true
      fun readOne (fd, openRef, chunksRef) =
        if not (!openRef) then false
        else
          let val v = Posix.IO.readVec (fd, 65536)
          in
            if Word8Vector.length v = 0 then (openRef := false; true)
            else (chunksRef := Byte.bytesToString v :: !chunksRef; true)
          end
          handle OS.SysErr (_, SOME e) =>
            if e = Posix.Error.again orelse e = Posix.Error.intr then false
            else (openRef := false; false)
      fun drain () =
        if not (!outOpen) andalso not (!errOpen) then ()
        else
          let
            val p1 = readOne (outR, outOpen, outChunks)
            val p2 = readOne (errR, errOpen, errChunks)
          in
            if not p1 andalso not p2 andalso (!outOpen orelse !errOpen) then
              OS.Process.sleep (Time.fromMilliseconds 2)
            else ();
            drain ()
          end
      val () =
        drain ()
        handle ex => (closeQuiet outR; closeQuiet errR;
                      ignore (Subprocess.wait (SOME pid) handle OS.SysErr _ => raise ex);
                      raise ex)
      val () = (closeQuiet outR; closeQuiet errR)
      val {status, ...} = Subprocess.wait (SOME pid)
      val outStr = String.concat (List.rev (!outChunks))
      val errStr = String.concat (List.rev (!errChunks))
    in
      case status of
        Posix.Process.W_EXITED => {stdout = outStr, stderr = errStr}
      | Posix.Process.W_EXITSTATUS w =>
          raise RenderFailed (label ^ " failed (exit " ^ Int.toString (Word8.toInt w) ^ ")"
                              ^ (if errStr <> "" then ":\n" ^ errStr else if outStr <> "" then ":\n" ^ outStr else ""))
      | Posix.Process.W_SIGNALED s =>
          raise RenderFailed (label ^ " terminated by signal " ^ SysWord.toString (Posix.Signal.toWord s)
                              ^ (if errStr <> "" then ":\n" ^ errStr else ""))
      | Posix.Process.W_STOPPED s =>
          raise RenderFailed (label ^ " stopped by signal " ^ SysWord.toString (Posix.Signal.toWord s)
                              ^ (if errStr <> "" then ":\n" ^ errStr else ""))
    end

  fun renderArtifacts (name : string, lib : string, prelude : DocElab.prelude, tmpDir : string) : string option =
    let
      val smlPath = OS.Path.concat (tmpDir, "render.sml")
      val emitted =
        DocSite.artifactsProgram
          {dir = lib, prelude = prelude, outFile = smlPath, libDir = !libDir,
           library = name, existingManifest = !existingManifest}
        handle BasisManifest.Usage why => raise Usage why
    in
      if DocDiag.numErrors () > 0 then NONE
      else
        case emitted of
          NONE =>
            (case !existingManifest of
               SOME mf => SOME (case OS.Path.dir mf of "" => "." | d => d)
             | NONE => !artifactsDir)
        | SOME {buildFile, ...} =>
            let
              val (runeExe, runeSearch) = resolveTool (!runePath, "rune")
              val (vmExe, vmSearch) = resolveTool (!runevmPath, "runevm")
              val cacheDir = OS.Path.concat (tmpDir, "cache")
              val rbcPath = OS.Path.concat (tmpDir, "render.rbc")
              val outRenderDir = OS.Path.concat (tmpDir, "out")
              val libArgs = case !libDir of SOME d => ["--lib", d] | NONE => []
              val _ =
                runChild
                  {program = runeExe,
                   search = runeSearch,
                   args = libArgs @ ["--units", "--cache-dir", cacheDir, "--build", buildFile, "-o", rbcPath],
                   label = "rune"}
              val manifestArgs =
                case !existingManifest of
                  SOME f => ["--existing-manifest", f]
                | NONE => []
              val _ =
                runChild
                  {program = vmExe,
                   search = vmSearch,
                   args = ["--heap-size", "134217728", rbcPath, "--out", outRenderDir] @ manifestArgs,
                   label = "runevm"}
            in
              SOME outRenderDir
            end
    end

  fun generate (name : string) : OS.Process.status =
    let
      val lib = directoryOf name
      val dir = case !out of SOME d => d | NONE => raise Usage "no output directory (use --out DIR)"
      val href = case !conventionsHref of SOME h => h | NONE => "conventions.md"
      val prelude = preludeOf lib
      fun buildSite resolvedArtifactsDir =
        let
          val files = DocSite.build {dir = lib, prelude = prelude, out = dir, tests = !tests, annotations = !annotations, lawSkips = !lawSkips,
                                     title = !title, basisDocs = !basisDocs,
                                     libraryDocs = List.map (fn (n, d) => (directoryOf n, d)) (!libraryDocs),
                                     basisLibrary = name = "basis",
                                     artifactsDir = resolvedArtifactsDir,
                                     shared = {href = href, emit = !emitConventions orelse not (isSome (!conventionsHref))}}
                      handle BasisManifest.Usage why => raise Usage why
          val status = report ()
        in
          if not (OS.Process.isSuccess status) then status
          else if !check then
            (case DocSite.check (dir, files) of
               [] => (println ("runedoc: " ^ dir ^ " is up to date (" ^ Int.toString (List.length files) ^ " files)"); status)
             | differences => (List.app eprintln differences;
                               eprintln ("runedoc: " ^ dir ^ " is not what the sources give (run `make docs`)");
                               OS.Process.failure))
          else (DocSite.write (dir, files);
                println ("runedoc: wrote " ^ Int.toString (List.length files) ^ " files to " ^ dir); status)
        end
    in
      if not (!render) then
        let
          val resolved =
            case !artifactsDir of
              SOME d => SOME d
            | NONE => if !check then SOME dir else NONE
        in
          buildSite resolved
        end
      else
        let
          val tmpDir = makeTempDir ()
        in
          (let
             val resolvedArtifactsDir = renderArtifacts (name, lib, prelude, tmpDir)
           in
             if DocDiag.numErrors () > 0 then report ()
             else (DocDiag.reset (); buildSite resolvedArtifactsDir)
           end
           before removeTree tmpDir)
          handle ex => (removeTree tmpDir; raise ex)
        end
    end

  (* The arbitraries of lib/test/property and of its Basis instances,
     lib/test/property/basis, where the library directory has them: what the
     variables of laws are resolved against (quickcheck M7). *)
  fun readInstances () : unit =
    case !libDir of
      NONE => ()
    | SOME d =>
        (DocElab.instanceStructures :=
           SOME (List.filter (fn n => String.isSuffix "Arb" n)
                             (List.concat (List.map #provides (DocElab.entriesOf (d ^ "/test/property")
                                                                @ DocElab.entriesOf (d ^ "/test/property/basis"))))))
        handle _ => ()

  (* --palette: the roles' styles for HTML and for an editor *)
  fun writePalette (dir : string) : OS.Process.status =
    let
      val files = [("palette.css", Color.css ()), ("palette.json", Color.editorTheme ())]
      fun read path = FileIo.readText path handle IO.Io _ => ""
      fun write (name, text) = FileIo.writeText (dir ^ "/" ^ name, text)
    in
      if !check then
        case List.filter (fn (name, text) => read (dir ^ "/" ^ name) <> text) files of
          [] => (println ("runedoc: " ^ dir ^ " has the palette"); OS.Process.success)
        | stale => (List.app (fn (name, _) => eprintln ("runedoc: " ^ dir ^ "/" ^ name ^ " is not the palette")) stale;
                    eprintln "runedoc: run `make docs`"; OS.Process.failure)
      else
        ((OS.FileSys.mkDir dir handle OS.SysErr _ => ());
         List.app write files;
         println ("runedoc: wrote the palette to " ^ dir); OS.Process.success)
    end

  (* --overview: DIR/README.md (one row per --library-page), DIR/depends.md
     (dependency graph across all listed libraries), and DIR/index/*.md (one
     global index over all listed libraries). Unlike a library's tree, this
     leaves the libraries' pages beside them untouched and prunes stale files
     only inside DIR/index/. *)
  fun writeOverview (dir : string) : OS.Process.status =
    let
      val pages = !libraryPages
      val () = if List.null pages then raise Usage "--overview needs --library-page NAME" else ()
      val {readme, depends, index} =
        DocSite.overviewIn (SOME dir)
          (List.map (fn (name, rel) => {name = name, dir = directoryOf name, rel = rel}) pages)
        handle BasisManifest.Usage why => raise Usage why
      val status = report ()
      val readmePath = dir ^ "/README.md"
      val dependsPath = dir ^ "/depends.md"
      val indexDir = dir ^ "/index"
      val totalFiles = 2 + List.length index
    in
      if not (OS.Process.isSuccess status) then status
      else if !check then
        let
          val readmeDiff =
            case DocSite.readFile readmePath of
              NONE => [readmePath ^ " is missing"]
            | SOME t => if t = readme then [] else [readmePath ^ " is out of date"]
          val dependsDiff =
            case DocSite.readFile dependsPath of
              NONE => [dependsPath ^ " is missing"]
            | SOME t => if t = depends then [] else [dependsPath ^ " is out of date"]
          val differences = readmeDiff @ dependsDiff @ DocSite.check (indexDir, index)
        in
          case differences of
            [] => (println ("runedoc: " ^ dir ^ " overview is up to date (" ^ Int.toString totalFiles ^ " files)");
                   OS.Process.success)
          | _ => (List.app eprintln differences;
                  eprintln ("runedoc: " ^ dir ^ " overview is not what the sources give (run `make docs`)");
                  OS.Process.failure)
        end
      else
        (DocSite.makeDirs dir;
         DocSite.writeAtomic (readmePath, readme);
         DocSite.writeAtomic (dependsPath, depends);
         if List.null index then
           if DocSite.isDir indexDir then
             (DocSite.write (indexDir, []);
              (OS.FileSys.rmDir indexDir handle OS.SysErr _ => ()))
           else ()
         else
           DocSite.write (indexDir, index);
         println ("runedoc: wrote " ^ Int.toString totalFiles ^ " overview files to " ^ dir);
         OS.Process.success)
    end

  fun run () : OS.Process.status =
    case !palette of
      SOME dir => writePalette dir
    | NONE =>
        case !overview of
          SOME dir => writeOverview dir
        | NONE => (readInstances (); run' ())

  and run' () : OS.Process.status =
    if !labels then
      (case !tests of
         SOME dir => (print (DocTests.tsv (DocTests.suite dir)); report ())
       | NONE => raise Usage "--labels needs the suite (use --tests DIR)")
    else if !checkCoverage then
      (case (!library, !tests, !libDir) of
         (SOME name, SOME suite, _) =>
           let
             val n = DocSite.checkCoverage {dir = directoryOf name, tests = suite}
                     handle BasisManifest.Usage why => raise Usage why
             val status = report ()
           in
             if OS.Process.isSuccess status
             then println ("runedoc: every specified member has a check (" ^ Int.toString n ^ " members of structures)")
             else ();
             status
           end
       | _ => raise Usage "--check-coverage needs --library NAME and --tests DIR")
    else if isSome (!lawsDir) then
      (case !library of
         SOME name =>
           let
             val dir = valOf (!lawsDir)
             val lib = directoryOf name
             val files = DocSite.laws {dir = lib, prelude = preludeOf lib} handle BasisManifest.Usage why => raise Usage why
             val status = report ()
           in
             if OS.Process.isSuccess status
             then (DocSite.write (dir, files);
                   println ("runedoc: wrote " ^ Int.toString (List.length (List.filter (fn (n, _) => String.isSuffix ".sml" n) files))
                            ^ " programs of laws to " ^ dir ^ ", with their alternative entries ("
                            ^ Int.toString (List.length (List.filter (fn (n, _) => String.isSuffix ".alt" n) files)) ^ " files)"))
             else ();
             status
           end
       | _ => raise Usage "--laws needs --library NAME")
    else if isSome (!artifactsProgram) then
      (case !library of
         SOME name =>
           let
             val file = valOf (!artifactsProgram)
             val lib = directoryOf name
             val emitted =
               DocSite.artifactsProgram
                 {dir = lib, prelude = preludeOf lib, outFile = file, libDir = !libDir,
                  library = name, existingManifest = !existingManifest}
               handle BasisManifest.Usage why => raise Usage why
             val status = report ()
           in
             if OS.Process.isSuccess status then
               (case emitted of
                  NONE => ()
                | SOME {smlFile, buildFile} =>
                    println ("runedoc: wrote " ^ smlFile ^ " and " ^ buildFile))
             else ();
             status
           end
       | NONE => raise Usage "--artifacts-program needs --library NAME")
    else if isSome (!examples) then
      (case !library of
         SOME name =>
           let
             val dir = valOf (!examples)
             val files = DocSite.examples {dir = directoryOf name} handle BasisManifest.Usage why => raise Usage why
             val status = report ()
           in
             if OS.Process.isSuccess status
             then (DocSite.write (dir, files);
                   println ("runedoc: wrote " ^ Int.toString (List.length files) ^ " programs to " ^ dir))
             else ();
             status
           end
       | _ => raise Usage "--examples needs --library NAME")
    else
    case !library of
      SOME name => generate name
    | NONE =>
        (if !render then raise Usage "--render needs --library NAME" else ();
         if List.null (!inputs) then raise Usage "no input files" else ();
         if !dumpIR then List.app (fn path => print (DocIR.dump (path, load path))) (!inputs)
         else if !page then pages (!inputs)
         else if !lint then List.app lintFile (!inputs)
         else raise Usage "nothing to do (use --library, --page, --dump-ir or --lint)";
         report ())

  fun main (name : string, args : string list) : OS.Process.status =
    let val status = main' (name, args)
    in Diagnostic.finish (OS.Process.isSuccess status); status end

  and main' (name : string, args : string list) : OS.Process.status =
    (progName := name;
     parse args;
     Diagnostic.install {color = !color, full = !diagnostics, json = !diagnosticsJson};
     if !showHelp then (print usage; OS.Process.success)
     else if !showVersion then (println ("runedoc " ^ Config.version); OS.Process.success)
     else run ())
    handle Usage msg => (eprintln ("runedoc: " ^ msg); eprintln "try 'runedoc --help'"; OS.Process.failure)
         | RenderFailed msg => (eprintln ("runedoc: " ^ msg); OS.Process.failure)
         | Error.CompileError (sp, msg) => (eprintln (!Error.show ("error", sp, msg)); OS.Process.failure)
         | Error.Bug msg => (eprintln ("runedoc: " ^ msg); OS.Process.failure)
         | IO.Io {name, ...} => (eprintln ("runedoc: I/O error on " ^ name); OS.Process.failure)
end
