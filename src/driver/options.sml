(* Command line options. *)
structure Options =
struct
  val output : string option ref = ref NONE
  val inputs = CompilerSettings.inputs
  val noPrelude = ref false
  val basisAll = ref false         (* --basis all: every file of the basis library *)
  val basisView : string option ref = ref NONE  (* --basis-view NAME: the view of the basis library (D12) *)
  val basisDeps = ref false        (* --basis-deps: print the files that would be loaded *)
  val basisCheck = ref false       (* --basis-check: verify the Basis Library's index *)
  val allowPrim = ref false
  val orPatterns = ref false
  (* --unicode, --unicode=ENC: the mode of the input files; the libraries are
     read in the default (Source.mode) *)
  val sourceMode = ref Source.Ascii
  val defaultInt64 = ref false     (* --default-type=int64 *)
  val defaultWord64 = ref false    (* --default-type=word64 *)
  (* No default: every bin/rune* is a wrapper that passes --lib. *)
  val libDir = CompilerSettings.libDir
  val libraries : string list ref = ref []     (* --library NAME: libraries besides the basis *)
  val dumpTokens = ref false
  val lexCount = ref 0                         (* --lex-count N: lex the inputs N times (bin/rune-measure lex-corpus) *)
  val dumpAst = ref false
  val dumpWitnesses = ref false                (* --dump-witnesses: what the elaborator recorded of the nodes *)
  val typecheckOnly = ref false
  val units = ref false                        (* --units: a unit per file, linked (docs/units.md) *)
  val emitUnits : string option ref = ref NONE (* --emit-units DIR: each unit's file there too *)
  val cacheDir = CompilerSettings.cacheDir      (* --cache-dir DIR: the cache of units (UnitCache) *)
  val noCache = CompilerSettings.noCache        (* --no-cache: compile every unit *)
  val cacheTrim = ref false                    (* --cache-trim: trim the store now (UnitStore.trim) *)
  val explainRebuild = ref false               (* --explain-rebuild: say why each unit was compiled *)
  val verifyCache = CompilerSettings.verifyCache (* --verify-cache: compile each unit found, and compare *)
  val jobs = ref 1                             (* -j N: units compiled by up to N child processes (Parallel) *)
  val wholeFromUnits = ref false               (* --whole: with --units, one program of the units' Mid *)
  val deps = ref false                         (* --deps: the files' order, by what they declare and use *)
  val depsDot = ref false                      (* --deps-dot: the same as a graph in DOT *)
  val depsUses = ref false                     (* --deps-uses: the module names each input uses *)
  val includeDirs : string list ref = ref []   (* -I DIR: where an entry point's files are looked for *)
  val build : string option ref = ref NONE     (* --build FILE: compile what a build file says (docs/build.md) *)
  val buildList = ref false                    (* --build-list: print the build's closure in order *)
  (* --no-inline-functors: none inlined across units (M6b) *)
  val noInlineFunctors = ref false
  val plan = ref false                         (* --plan: print the plan's text *)
  val indexLibrary : string option ref = ref NONE (* --basis-index DIR: the index of DIR/library.build *)
  val noWarnings = ref false
  val color = ref Color.WhenTerminal           (* --color=WHEN (docs/diagnostics.md) *)
  val diagnostics : bool option ref = ref NONE (* --diagnostics=full|short: SOME true, SOME false *)
  val diagnosticsJson : string option ref = ref NONE (* --diagnostics-json FILE *)
  val showVersion = ref false
  val showHelp = ref false
  val readMid : string option ref = ref NONE   (* --read-mid FILE: a Mid program, not SML *)
  val midRoundTrip = CompilerSettings.midRoundTrip (* --mid-roundtrip: check MidText against itself *)
  val target = CompilerSettings.target         (* --target=T: the bytecode made (Target) *)
  val native = CompilerSettings.native         (* --native: native code beside the program (lib/native) *)
  val nativeTarget = CompilerSettings.nativeTarget (* --native=TARGET: for which machine *)
  val runtimeDir = CompilerSettings.runtimeDir (* --runtime: what a native executable is linked with *)

  val usage =
    "usage: rune [options] file.sml ...\n\
    \\n\
    \Compile Standard ML source files to Rune bytecode (run with runevm).\n\
    \\n\
    \  -o FILE           write bytecode to FILE (default: first input with .rbc)\n\
    \  --lib DIR         directory containing the basis library, in DIR/basis\n\
    \                    (required unless --no-prelude)\n\
    \  --library NAME    compile the library LIBDIR/NAME (a directory with a\n\
    \                    library.build) and those it names, after the basis library\n\
    \                    and before the inputs; NAME is a path if it begins with\n\
    \                    / or .; NAME#VIEW sees that view of it; NAME (structure\n\
    \                    A as B, ...) renames what it imports, as a build file's\n\
    \                    libraries do (docs/build.md, Clashes); repeatable\n\
    \  --no-prelude      do not compile the basis library before the inputs\n\
    \  --basis MODE      demand (default): compile the files of the basis library\n\
    \                    that the inputs name, and what those need; all: every file\n\
    \  --basis-view NAME see the basis library through its view NAME, seals loaded\n\
    \                    after the libraries, which see it whole; a build file's\n\
    \                    `view NAME` says the same (docs/build.md, Views of the\n\
    \                    Basis Library)\n\
    \  --basis-deps      print the library files the inputs load, and exit\n\
    \  --basis-check     check what the basis library's index, and those of\n\
    \                    --library, say each file provides and requires against\n\
    \                    the sources, and exit\n\
    \  --allow-prim      allow the _prim extension in the inputs\n\
    \  --int-bits=N      the precision of int and word on the VM: 63 (default), or\n\
    \                    64 for a VM built with -DRUNE_INT64\n\
    \  --or-patterns     allow or-patterns (p1 | p2), which are not Standard ML\n\
    \  --unicode[=ENC]   read the input files as Unicode text in the encoding ENC:\n\
    \                    utf8 (the default) or latin1 (docs/units.md, Source modes)\n\
    \  --no-unicode-lints  do not warn of what UTS #39 finds in names and comments:\n\
    \                    restricted characters, mixed scripts, lookalikes\n\
    \  --default-type=T  in the input files, the type of an int or word constant or\n\
    \                    operator that its declaration leaves open: int (default)\n\
    \                    or int64, word (default) or word64\n\
    \  --functor-budget=N the Mid nodes the copies of a top-level application of\n\
    \                    a functor, and of those in them, may hold (1000000 by\n\
    \                    default; 0 makes none: every application a call of the\n\
    \                    functor's function, docs/ir.md); every functor is\n\
    \                    compiled once (--functors= and --datatype-tags= are gone)\n\
    \  --no-inline-functors none of the functors and functions the libraries'\n\
    \                    build files mark (`inline functor`, `inline val`)\n\
    \                    inlined across units (docs/build.md)\n\
    \  --flex-records=M  what must determine a flexible record's labels\n\
    \                    (docs/language.md): binding, declaration,\n\
    \                    topdec-monomorphic, topdec (default) or program\n\
    \  --overloading=M   what must determine an overloaded operator's or\n\
    \                    constant's type before it defaults (docs/language.md):\n\
    \                    binding, declaration (default), toplevel or topdec\n\
    \  --free-tyvars=M   what becomes of a type variable a top-level declaration\n\
    \                    leaves free (docs/language.md): refuse (default),\n\
    \                    monotype, dummy, later or later-monotype\n\
    \  --units         compile every file, of the basis library too, as a unit\n\
    \                    of its own after the files before it, and link them\n\
    \                    (docs/units.md)\n\
    \  --emit-units DIR  with --units, write each unit's code (.rbu) and basis\n\
    \                    (.rbi) into DIR too, and DIR/units, their names in\n\
    \                    order; `rune -o P.rbc` given those files links them\n\
    \  --cache-dir DIR   with --units, keep each unit compiled in the cache in DIR\n\
    \                    and take it from there when nothing it was compiled from\n\
    \                    changed (default: $RUNE_CACHE, else .rune in the\n\
    \                    workspace, by the rune.workspace above the build file or\n\
    \                    the first input, else beside that file; docs/units.md)\n\
    \  --no-cache        with --units, compile every unit\n\
    \  --cache-trim      remove from the store what no compile took for longer\n\
    \                    than --cache-max-age DAYS (default 7), then the least\n\
    \                    recently taken past --cache-max-size SIZE (bytes, or\n\
    \                    with K, M, G or T; default 4G); a compile in units does\n\
    \                    so after its work, at most once a day (none: no limit)\n\
    \  --explain-rebuild with --units, say of each unit whether it was taken from\n\
    \                    the cache, or why it was compiled\n\
    \  --verify-cache    with --units, compile each unit the cache has too, and\n\
    \                    fail where the cache's is not what compiling it gives\n\
    \  -j N, --jobs N    with --units and the cache, compile units in up to N\n\
    \                    processes at once, each unit after the ones it uses\n\
    \                    (docs/units.md, Parallel builds)\n\
    \  --serve           answer requests on stdin, one JSON-RPC message a line:\n\
    \                    the diagnostics of a buffer, the type at an offset (a\n\
    \                    prototype; src/driver/serve.sml)\n\
    \  --whole           with --units, make one program of the units' Mid, with\n\
    \                    the passes of a whole program, and not link their code\n\
    \  --deps            print the files in an order where each comes after the\n\
    \                    files declaring the modules it uses, and warn of each\n\
    \                    unit that is not well-formed; with --build, the build's\n\
    \                    (docs/units.md)\n\
    \  --deps-dot        the same, as a graph in DOT\n\
    \  --deps-uses       print the module names the inputs use, one per line\n\
    \  -I DIR            with one input, an entry point: compile before it the files\n\
    \                    of its directory and of each -I DIR that it needs\n\
    \  --build FILE      compile in units what the build file FILE says, after the\n\
    \                    steps it declares (docs/build.md); --build-list prints its\n\
    \                    closure in order\n\
    \  --plan            print the plan of what the rest of the command line says,\n\
    \                    a build file's or the files and libraries given, as text\n\
    \                    any program can read (docs/build.md, The plan); given a\n\
    \                    FILE.plan, read it and print it again\n\
    \  --path NAME=DIR   the path variable $(NAME) of build files, a relative DIR\n\
    \                    from the directory of the build file given\n\
    \  --basis-index DIR print the index of the library in DIR, what its files\n\
    \                    provide and require, made again from DIR/library.build\n\
    \  --typecheck-only  stop after type checking\n\
    \  --type-work=N     type traversal budget per top-level declaration (50000000)\n\
    \  --match-work=N    pattern-analysis budget per match (100000000)\n\
    \  --no-warnings     do not print warnings (nonexhaustive or redundant matches)\n\
    \  --color=WHEN      colour the diagnostics: auto (the default: on a terminal,\n\
    \                    as NO_COLOR, FORCE_COLOR and TERM say), always or never\n\
    \  --diagnostics=M   short: the line file:line:col: error: msg alone; full:\n\
    \                    the lines of source under it too (default: full on a\n\
    \                    terminal, short elsewhere; docs/diagnostics.md)\n\
    \  --diagnostics-json FILE  write every diagnostic to FILE as JSON as well\n\
    \  --dump-tokens     print the tokens of the input files and stop\n\
    \  --lex-count N     lex the input files N times, print how many tokens and\n\
    \                    bytes they have, and stop (bin/rune-measure lex-corpus)\n\
    \  --dump-ast        print the parsed program\n\
    \  --dump-witnesses  print what the elaborator recorded of the input files'\n\
    \                    nodes, the choices typing made (Witness), after it ends\n\
    \  --dump-lambda     print the intermediate representation (--dump-after=translate)\n\
    \  --dump-code       print the generated bytecode (--dump-after=registers, or\n\
    \                    stack with --target=stack)\n\
    \  -O0 to -O4        the optimisation level (default -O1; docs/ir.md, The\n\
    \                    optimisation levels): -O0 the fastest compile; -O1 the\n\
    \                    passes cheap for their gain; -O2 within 4 times -O1's\n\
    \                    compile time and 2 times its code; -O3 within 16 and 4\n\
    \                    times; -O4 past -O3's budget, or experimental\n" ^
    "                    With --units -O1 goes without " ^ String.concatWith ", " (MidPipeline.droppedInUnits 1) ^ ", and -O2 and up\n" ^
    "                    without " ^ String.concatWith ", " (List.filter (fn n => not (List.exists (fn m => m = n) (MidPipeline.droppedInUnits 1)))
                                                                         (MidPipeline.droppedInUnits 2)) ^ " too (docs/units.md)\n\
    \  --passes=P,...    run these optional passes, whatever the level\n" ^
    MidPipeline.withPassesHelp (20, Pipeline.byRequest ()) ^
    MidOptions.help 20 ^
    "\
    \  --dump-before=P   print what the pass P is given (all: every pass)\n\
    \  --dump-after=P    print what the pass P makes (all: every pass)\n\
    \  --lint            check what every pass makes: --lint=2 (docs/ir.md, Levels)\n\
    \  --lint=LEVEL      the checks of the level and those below: 0, always on\n\
    \                    (the default); 1, the boundaries between representations;\n\
    \                    2, every pass; 3, and Mid read back after each; off, not\n\
    \                    those of 0 (RUNE_LINT=LEVEL too)\n\
    \  --fuel=N          make no more than N rewrites (bin/rune-measure bisect-fuel)\n\
    \  --pass-stats      print the size and the time of every stage, and of every\n\
    \                    check (--lint) at every depth, and the total\n\
    \  --pass-stats=elab  and of each top-level declaration's elaboration: its\n\
    \                    time by context and operation, and its counters\n\
    \  --pass-stats=hash  and the bytes hashed, by the part of the compile and\n\
    \                    the place, and the fingerprints' memo's hits\n\
    \  --pass-stats=expand  and the functors' applications the expansion copied,\n\
    \                    those it left calls, and the most it copied for one\n\
    \  --pass-stats=count  and the instructions each stage and check ran and the\n\
    \                    bytes it allocated, where the runtime counts them\n\
    \  --pass-stats=loopify  and the functions Simplify put where they are\n\
    \                    called as loops, and those it left functions, by why\n\
    \  --read-mid FILE   read a Mid program as --dump-after=mid prints it, and\n\
    \                    make and check it as the pass mid would; with -o, its\n\
    \                    bytecode too, as a whole program's\n\
    \  --mid-roundtrip   check that Mid printed, read and printed again is the same\n\
    \  --check-casts     check at run time that a cast whose result is no\n\
    \                    suspension is given what is evaluated (any_check), for\n\
    \                    testing a front end that makes suspensions (docs/ir.md,\n\
    \                    Suspensions); the code is what it is without it elsewhere\n\
    \  --target=T        the bytecode to make: registers (runevm's, the default,\n\
    \                    from -O1) or stack (runevm-stack's)\n\
    \  --native          also make native code of the program's functions, in a\n\
    \                    file beside it (P.nat for P.rbc), which runevm --native\n\
    \                    runs; of a whole program's register bytecode alone;\n\
    \                    with -o PROG, not P.rbc, an executable of both,\n\
    \                    linked with the register VM\n\
    \  --native=TARGET   the same for another machine than this one: TARGET is\n\
    \                    x86_64-linux, x86_64-windows or aarch64-linux\n\
    \  --runtime DIR     the runtime such an executable is linked with\n\
    \                    (librunevm.a, native-link.txt: make native-runtime),\n\
    \                    for another TARGET than x86_64-linux in DIR/TARGET\n\
    \                    (make native-runtime-windows, native-runtime-aarch64);\n\
    \                    LIB/../build by default\n\
    \  --version         print the version and exit\n\
    \  --help            print this message\n"

  exception Usage of string

  (* The message for an input that cannot be read: `--unicode latin1`
     reads latin1 as an input, since --unicode takes its encoding only
     after an = (docs/plans/utf8.md, D1); and the Config a checkout's
     build files list, which make writes (docs/building.md, The compiler's
     identity), and which a checkout that make has not run in lacks *)
  fun cannotRead (path : string) : string =
    let fun is p = path = p orelse String.isSuffix ("/" ^ p) path
    in
      "cannot read " ^ path
      ^ (if path = "utf8" orelse path = "latin1" then " (did you mean --unicode=" ^ path ^ "?)"
         else if is "build/config.sml" orelse is "lib/compiler/config.sml"
         then " (run make, or sh scripts/gen-version.sh, which writes it)"
         else "")
    end

  (* An option of the form --name=value, as (--name, value). *)
  fun valued (a : string) : (string * string) option =
    if String.isPrefix "--" a then
      case CharVector.findi (fn (_, c) => c = #"=") a of
        SOME (i, _) => SOME (String.substring (a, 0, i), String.extract (a, i + 1, NONE))
      | NONE => NONE
    else NONE

  (* --overloading=MODE and --free-tyvars=MODE: the mode named, or the
     message that lists them (rune's options and rune-repl's) *)
  fun overloadingMode (m : string) : Elaborate.overloadMode =
    case Elaborate.overloadModeOf m of
      SOME mode => mode
    | NONE => raise Usage ("--overloading: binding, declaration, toplevel or topdec, not " ^ m)
  fun freeTyvarsMode (m : string) : Elaborate.freeMode =
    case Elaborate.freeModeOf m of
      SOME mode => mode
    | NONE => raise Usage ("--free-tyvars: refuse, monotype, dummy, later or later-monotype, not " ^ m)

  (* A name --passes, --with-passes, --dump-before or --dump-after gives, which a compile
     must have: an optional pass of the pipeline, or a stage -- the
     driver's front end (Main), the pipeline's, the native back end's
     (with --native), Emit's -- or all *)
  fun stages () : string list = ["lex", "select", "parse", "elaborate"] @ Pipeline.stageNames () @ ["native", "emit", "all"]
  fun known (option : string, what : string, names : string list) (name : string) : string =
    if List.exists (fn n => n = name) names then name
    else raise Usage (option ^ " requires " ^ what ^ " of " ^ String.concatWith ", " names ^ ", not " ^ name)

  (* --flex-records=MODE, --overloading=MODE and --free-tyvars=MODE, before
     the options of fixed spelling *)
  fun parse (args : string list) : unit =
    case args of
      arg :: rest =>
        if String.isPrefix "--flex-records=" arg then
          let val m = String.extract (arg, size "--flex-records=", NONE)
          in
            case Elaborate.flexModeOf m of
              SOME mode => (Elaborate.flexRecords := mode; parse rest)
            | NONE => raise Usage ("--flex-records: binding, declaration, topdec-monomorphic, topdec or program, not " ^ m)
          end
        else if String.isPrefix "--overloading=" arg then
          (Elaborate.overloading := overloadingMode (String.extract (arg, size "--overloading=", NONE)); parse rest)
        else if String.isPrefix "--free-tyvars=" arg then
          (Elaborate.freeTyvars := freeTyvarsMode (String.extract (arg, size "--free-tyvars=", NONE)); parse rest)
        else parse' args
    | [] => ()
  and parse' (args : string list) : unit =
    case args of
      [] => ()
    | "-o" :: f :: rest => (output := SOME f; parse rest)
    | ["-o"] => raise Usage "-o requires an argument"
    | "--lib" :: d :: rest => (libDir := SOME d; parse rest)
    | ["--lib"] => raise Usage "--lib requires an argument"
    | "--library" :: n :: rest =>
        (libraries := !libraries @ [BuildFile.importText n handle BuildFile.Error why => raise Usage why]; parse rest)
    | ["--library"] => raise Usage "--library requires a name"
    | "--no-prelude" :: rest => (noPrelude := true; parse rest)
    | "--basis" :: "all" :: rest => (basisAll := true; parse rest)
    | "--basis" :: "demand" :: rest => (basisAll := false; parse rest)
    | "--basis" :: _ => raise Usage "--basis requires all or demand"
    | "--basis-view" :: v :: rest =>
        if BasisManifest.identifier v then (basisView := SOME v; parse rest) else raise Usage ("not the name of a view: " ^ v)
    | ["--basis-view"] => raise Usage "--basis-view requires the name of a view"
    | "--basis-deps" :: rest => (basisDeps := true; parse rest)
    | "--basis-check" :: rest => (basisCheck := true; parse rest)
    | "--allow-prim" :: rest => (allowPrim := true; parse rest)
    | "--int-bits=63" :: rest => (Overload.setIntBits 63; Target.intBits := 63; parse rest)
    | "--int-bits=64" :: rest => (Overload.setIntBits 64; Target.intBits := 64; parse rest)
    | "--or-patterns" :: rest => (orPatterns := true; parse rest)
    | "--unicode" :: rest => (sourceMode := Source.Unicode Source.Utf8; parse rest)
    | "--no-unicode-lints" :: rest => (Lexer.lints := false; parse rest)
    | "--default-type=int" :: rest => (defaultInt64 := false; parse rest)
    | "--default-type=int64" :: rest => (defaultInt64 := true; parse rest)
    | "--default-type=word" :: rest => (defaultWord64 := false; parse rest)
    | "--default-type=word64" :: rest => (defaultWord64 := true; parse rest)

    | "--units" :: rest => (units := true; parse rest)
    | "--emit-units" :: d :: rest => (emitUnits := SOME d; parse rest)
    | ["--emit-units"] => raise Usage "--emit-units requires a directory"
    | "--cache-dir" :: d :: rest => (cacheDir := SOME d; parse rest)
    | ["--cache-dir"] => raise Usage "--cache-dir requires a directory"
    | "--no-cache" :: rest => (noCache := true; parse rest)
    | "--cache-trim" :: rest => (cacheTrim := true; parse rest)
    | "--cache-max-age" :: d :: rest => (StorePolicy.maxAge := maxAgeOf d; parse rest)
    | ["--cache-max-age"] => raise Usage "--cache-max-age requires a number of days, or none"
    | "--cache-max-size" :: n :: rest => (StorePolicy.maxSize := maxSizeOf n; parse rest)
    | ["--cache-max-size"] => raise Usage "--cache-max-size requires a size, or none"
    | "--explain-rebuild" :: rest => (explainRebuild := true; parse rest)
    | "--verify-cache" :: rest => (verifyCache := true; parse rest)
    | "-j" :: n :: rest => (jobs := jobCount n; parse rest)
    | "--jobs" :: n :: rest => (jobs := jobCount n; parse rest)
    | "--whole" :: rest => (wholeFromUnits := true; parse rest)
    | "--native" :: rest => (native := true; parse rest)
    | "--runtime" :: d :: rest => (runtimeDir := SOME d; parse rest)
    | ["--runtime"] => raise Usage "--runtime requires a directory"
    | "--deps" :: rest => (deps := true; parse rest)
    | "--deps-dot" :: rest => (depsDot := true; parse rest)
    | "--deps-uses" :: rest => (depsUses := true; parse rest)
    | "-I" :: d :: rest => (includeDirs := !includeDirs @ [d]; parse rest)
    | "--build" :: f :: rest => (build := SOME f; units := true; parse rest)
    | ["--build"] => raise Usage "--build requires a build file"
    | "--build-list" :: f :: rest => (build := SOME f; buildList := true; parse rest)
    | "--plan" :: rest => (plan := true; parse rest)
    | "--basis-index" :: d :: rest => (indexLibrary := SOME d; parse rest)
    | "--path" :: v :: rest =>
        (case String.fields (fn c => c = #"=") v of
           name :: (dir as _ :: _) => (BuildFile.variables := StringMap.insert (!BuildFile.variables, name, String.concatWith "=" dir);
                                       parse rest)
         | _ => raise Usage "--path requires NAME=DIR")
    | ["-I"] => raise Usage "-I requires a directory"
    (* no code made, and so no copy of a functor's body (Elaborate.makesCode) *)
    | "--typecheck-only" :: rest => (typecheckOnly := true; Elaborate.makesCode := false; parse rest)
    | "--no-warnings" :: rest => (noWarnings := true; parse rest)
    | "--no-inline-functors" :: rest => (noInlineFunctors := true; Elaborate.inlineFunctors := StringMap.empty; parse rest)
    | "--diagnostics-json" :: f :: rest => (diagnosticsJson := SOME f; parse rest)
    | ["--diagnostics-json"] => raise Usage "--diagnostics-json requires a file"
    | "--dump-tokens" :: rest => (dumpTokens := true; parse rest)
    | "--lex-count" :: k :: rest =>
        (case Int.fromString k of
           SOME c => if c >= 1 then (lexCount := c; parse rest) else raise Usage "--lex-count requires a number, at least 1"
         | NONE => raise Usage "--lex-count requires a number, at least 1")
    | ["--lex-count"] => raise Usage "--lex-count requires a number, at least 1"
    | "--dump-ast" :: rest => (dumpAst := true; parse rest)
    | "--dump-witnesses" :: rest => (dumpWitnesses := true; parse rest)
    | "--dump-lambda" :: rest => (Pass.dumpAfter := !Pass.dumpAfter @ ["translate"]; parse rest)
    | "--dump-code" :: rest => (Pass.dumpAfter := !Pass.dumpAfter @ ["stack", "registers"]; parse rest)
    | "-O0" :: rest => (Pass.level := 0; parse rest)
    | "-O1" :: rest => (Pass.level := 1; parse rest)
    | "-O2" :: rest => (Pass.level := 2; parse rest)
    | "-O3" :: rest => (Pass.level := 3; parse rest)
    | "-O4" :: rest => (Pass.level := 4; parse rest)
    | "--lint" :: rest => (Pass.lintGiven := SOME 2; parse rest)
    | "--read-mid" :: f :: rest => (readMid := SOME f; parse rest)
    | ["--read-mid"] => raise Usage "--read-mid requires a file"
    | "--mid-roundtrip" :: rest => (midRoundTrip := true; parse rest)
    | "--check-casts" :: rest => (Lower.checkCasts := true; parse rest)
    | "--pass-stats" :: rest => (Pass.stats := true; parse rest)
    | "--version" :: rest => (showVersion := true; parse rest)
    | "--help" :: rest => (showHelp := true; parse rest)
    | "-h" :: rest => (showHelp := true; parse rest)
    | a :: rest =>
        (case valued a of
           SOME ("--passes", v) =>
             (Pass.only := SOME (List.map (known ("--passes=P,...", "an optional pass", Pipeline.optionalNames ()))
                                          (List.filter (fn n => n <> "") (String.fields (fn c => c = #",") v)));
              parse rest)
         | SOME ("--with-passes", v) =>
             (Pass.also := !Pass.also @ List.map (known ("--with-passes=P,...", "an optional pass", Pipeline.optionalNames () @ ["all"]))
                                                 (List.filter (fn n => n <> "") (String.fields (fn c => c = #",") v));
              parse rest)
         | SOME ("--pass-stats", "elab") => (Pass.stats := true; ElabStats.enable (); parse rest)
         | SOME ("--pass-stats", "hash") => (Pass.stats := true; Pickle.counting := true; parse rest)
         | SOME ("--pass-stats", "expand") => (Pass.stats := true; Expand.stats := true; parse rest)
         | SOME ("--pass-stats", "count") => (Pass.stats := true; Pass.counting := true; parse rest)
         | SOME ("--pass-stats", "loopify") => (Pass.stats := true; Simplify.loopStats := true; parse rest)
         | SOME ("--pass-stats", _) => raise Usage "--pass-stats= requires elab, hash, expand, loopify or count"
         | SOME ("--lint", v) =>
             if List.exists (fn l => l = v) ["off", "0", "1", "2", "3"] then (Pass.lintGiven := Pass.levelOf v; parse rest)
             else raise Usage "--lint= requires off, 0, 1, 2 or 3"
         | SOME ("--dump-before", v) =>
             (Pass.dumpBefore := !Pass.dumpBefore @ [known ("--dump-before=P", "a stage", stages ()) v]; parse rest)
         | SOME ("--dump-after", v) =>
             (Pass.dumpAfter := !Pass.dumpAfter @ [known ("--dump-after=P", "a stage", stages ()) v]; parse rest)
         | SOME ("--target", v) =>
             if v = "stack" orelse v = "registers" then (target := v; parse rest)
             else raise Usage "--target requires stack or registers"
         | SOME ("--native", v) =>
             if List.exists (fn t => t = v) CompilerSettings.nativeTargets then (native := true; nativeTarget := SOME v; parse rest)
             else raise Usage ("--native=TARGET requires " ^ String.concatWith " or " CompilerSettings.nativeTargets ^ ", not " ^ v)
         | SOME ("--unicode", v) =>
             (case Source.modeNamed ("unicode=" ^ v) of
                SOME m => (sourceMode := m; parse rest)
              | NONE => raise Usage ("--unicode=ENC requires utf8 or latin1, not " ^ v))
         | SOME ("--color", v) =>
             (case Color.choiceNamed v of
                SOME c => (color := c; parse rest)
              | NONE => raise Usage "--color requires auto, always or never")
         | SOME ("--diagnostics", "full") => (diagnostics := SOME true; parse rest)
         | SOME ("--diagnostics", "short") => (diagnostics := SOME false; parse rest)
         | SOME ("--diagnostics", _) => raise Usage "--diagnostics requires short or full"
         | SOME ("--fuel", v) =>
             (case Int.fromString v of
                SOME n => if n >= 0 then (Pass.fuel := SOME n; parse rest) else raise Usage "--fuel requires a number"
              | NONE => raise Usage "--fuel requires a number")
         | SOME ("--functor-budget", v) =>
             (case Int.fromString v of
                SOME n => if n >= 0 then (Expand.budget := n; parse rest) else raise Usage "--functor-budget requires a number"
              | NONE => raise Usage "--functor-budget requires a number")
         | SOME ("--type-work", v) => (Types.workLimit := workCount ("--type-work", v); parse rest)
         | SOME ("--match-work", v) => (Exhaust.workLimit := workCount ("--match-work", v); parse rest)
         | _ =>
             (* the settings of Mid's optional optimisations (MidOptions) *)
             case MidOptions.option a of
               MidOptions.Set => parse rest
             | MidOptions.Refused why => raise Usage why
             | MidOptions.Other =>
                 if String.isPrefix "-" a andalso a <> "-" then raise Usage ("unknown option: " ^ a)
                 else (inputs := !inputs @ [a]; parse rest))
  (* what the options decide together, once all are read: the list's tags
     in the compiler's tables of the initial basis *)
  and settle () : unit = Ty.bindBuiltins ()
  and jobCount text =
    case Int.fromString text of
      SOME n => if n >= 1 then n else raise Usage "-j requires a number of jobs, at least 1"
    | NONE => raise Usage "-j requires a number of jobs, at least 1"
  (* --cache-max-age DAYS: a whole number of days, at most 36500, or none *)
  and maxAgeOf text =
    if text = "none" then NONE
    else
      let fun bad () = raise Usage "--cache-max-age requires a whole number of days, at most 36500, or none"
      in
        if text = "" orelse not (CharVector.all Char.isDigit text) orelse size text > 5 then bad ()
        else case Int.fromString text of
               SOME n => if n <= 36500 then SOME (Time.fromSeconds (LargeInt.* (Int.toLarge n, Int.toLarge 86400))) else bad ()
             | NONE => bad ()
      end
  (* --cache-max-size SIZE: bytes, or with K, M, G or T after the number,
     of 1024 each to the one before, at most a petabyte; or none *)
  and maxSizeOf text =
    if text = "none" then NONE
    else
      let
        fun bad () = raise Usage "--cache-max-size requires a whole number of bytes, with K, M, G or T after it or not, or none"
        val (digits, scale) =
          case List.rev (String.explode text) of
            c :: rest => if Char.isDigit c then (text, 0)
                         else (case Char.toUpper c of #"K" => (String.implode (List.rev rest), 1) | #"M" => (String.implode (List.rev rest), 2)
                                                    | #"G" => (String.implode (List.rev rest), 3) | #"T" => (String.implode (List.rev rest), 4)
                                                    | _ => bad ())
          | [] => bad ()
        val () = if digits = "" orelse not (CharVector.all Char.isDigit digits) orelse size digits > 16 then bad () else ()
        val k = LargeInt.fromInt 1024
        val n = List.foldl (fn (c, n) => LargeInt.+ (LargeInt.* (n, LargeInt.fromInt 10), LargeInt.fromInt (Char.ord c - Char.ord #"0")))
                           (LargeInt.fromInt 0) (String.explode digits)
        fun times (n, 0) = n
          | times (n, j) = times (LargeInt.* (n, k), j - 1)
        val n = times (n, scale)
      in if LargeInt.> (n, times (LargeInt.fromInt 1, 5)) then bad () else SOME n end
  and workCount (option, text) =
    let
      fun bad () = raise Usage (option ^ " requires a positive integer at most 1000000000")
      fun digit (c, n) =
        if not (Char.isDigit c) then bad ()
        else let val d = Char.ord c - Char.ord #"0"
             in if n > (1000000000 - d) div 10 then bad () else n * 10 + d end
      val n = List.foldl digit 0 (String.explode text)
    in if n = 0 then bad () else n end
end
