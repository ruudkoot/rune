(* Command-line option parser for rlisp (docs/plans/language/lisp.md, D1,
   D2, D14, M9): parses ANSI Common Lisp dialect and opt-in extension flags,
   evaluation/compilation options, front-end inspection dumps, separate
   compilation store/layer controls, interactive REPL flags, and shared Rune
   MidPipeline / Pass settings. *)
structure ClOptions =
struct
  exception Usage of string

  (* Valid stage names for `--dump-after=STAGE`. *)
  val stages : string list =
    ["core", "clopt", "cltomid"] @ MidPipeline.stageNames MidPipeline.standardPasses @ ["native"]

  type options = {
    files : string list,
    evalExprs : string list,
    readCore : string list,
    programArgs : string list,
    output : string option,
    compileFile : bool,
    dialect : ClLibrary.dialect,
    exts : ClLibrary.ext_flags,
    libDirs : string list,
    checkOnly : bool,
    parseOnly : bool,
    expandOnly : bool,
    printSrc : bool,
    dumpTokens : bool,
    dumpAst : bool,
    dumpExpanded : bool,
    dumpCore : bool,
    steps : int option,
    shareDir : string option,
    supportDir : string option,
    evalSupportDir : string option,
    stdlibDir : string option,
    noStdlib : bool,
    emitStdlib : string option,
    store : string option,
    noStore : bool,
    layers : string list,
    snapshot : string option,
    whole : bool,
    verifyStore : bool,
    showUnits : bool,
    pruneStore : string option,
    identity : bool,
    version : bool,
    help : bool,
    repl : bool,
    quiet : bool,
    basic : bool,
    color : Color.choice,
    noInit : bool,
    historyFile : string option,
    noHistory : bool,
    keys : LineEdit.keys
  }

  val usage : string =
    "usage: rlisp [OPTION...] [FILE.lisp...] [-e EXPR] [-o OUT.rbc] [-- ARG...]\n\
    \       rlisp [OPTION...] --compile-file FILE.lisp [-o OUT.rlf]\n\
    \       rlisp [OPTION...] --read-core FILE.core... [-o OUT.rbc]\n\
    \       rlisp --prune-store DIR | --identity | --version | --help\n\
    \\n\
    \rlisp is an ANSI Common Lisp (INCITS 226-1994) compiler and interpreter\n\
    \targeting Rune's Mid back end in 100% direct style.\n\
    \\n\
    \Interactive REPL:\n\
    \  -i, --repl                enter interactive REPL (after loading files / -e EXPR)\n\
    \  -q, --quiet               suppress startup banner and informational messages\n\
    \  --basic                   line-at-a-time mode without raw terminal editing or ANSI\n\
    \  --color[=WHEN]            colorize output: auto (default), always, or never\n\
    \  --no-init                 skip loading ~/.config/rlisp/init.lisp\n\
    \  --history=FILE            override history file (~/.local/state/rlisp/history)\n\
    \  --no-history              disable reading and writing REPL history\n\
    \  --keys=MODE               line-editing keymap: emacs (default) or vi\n\
    \\n\
    \Execution & compilation:\n\
    \  -e EXPR, --eval=EXPR      evaluate Common Lisp expression EXPR (repeatable)\n\
    \  -o FILE                   write compiled .rbc bytecode (or .rlf with --compile-file)\n\
    \  --compile-file            compile FILE.lisp to a portable .rlf FASL unit\n\
    \  --read-core FILE          read ClCore S-expression text and run or compile it\n\
    \  --steps=N                 step budget for ClInterp execution\n\
    \  -- ARG...                 pass remaining arguments to the Lisp program\n\
    \\n\
    \Language dialect & opt-in extensions:\n\
    \  --language=DIALECT        select dialect: ansi (default)\n\
    \  --ext=LIST                enable comma-separated opt-in extensions:\n\
    \                            mop, gray-streams, pln, extensible-sequences, os\n\
    \  --extensions=modern       enable all five modern Common Lisp extensions\n\
    \  -I DIR, --lib-dir=DIR     add library search directory (repeatable)\n\
    \\n\
    \Inspection & diagnostics:\n\
    \  --parse-only              read input(s) and stop\n\
    \  --expand-only             expand input(s), run ClExpandLint, and stop\n\
    \  --check-only              expand, lower to ClCore, run ClCoreLint, and stop\n\
    \  --print                   print parsed datum(s)\n\
    \  --dump-tokens             print read nodes with source spans\n\
    \  --dump-ast                print parsed spanned datums\n\
    \  --dump-expanded           print macro-expanded ClCore forms\n\
    \  --dump-core               print ClCore S-expression IR\n\
    \  --dump-after=STAGE        dump stage: core, clopt, cltomid, mid, lower,\n\
    \                            registers, stack, or all\n\
    \  --pass-stats              print stage timing and IR sizes to stderr\n\
    \  --lint[=LEVEL]            check level: off, 0..3 (bare --lint is 2; honors RUNE_LINT)\n\
    \  --fuel=N                  limit middle-end optimization rewrites to N\n\
    \  --passes=P,...            run only these optional Mid passes\n" ^
    MidPipeline.withPassesHelp (28, MidPipeline.byRequest MidPipeline.standardPasses) ^
    "\
    \  --int-bits=63|64          target immediate integer bit width (default: 63)\n\
    \  -O0 to -O4                Mid optimization level (default: -O1; docs/ir.md)\n" ^
    MidOptions.help 28 ^
    "\
    \  --target=registers|stack  target VM bytecode (default: registers)\n" ^
    BackendCli.nativeHelp 28 ^
    "\
    \\n\
    \Libraries, support layers & separate compilation store:\n\
    \  --share DIR               directory containing Common Lisp stdlib\n\
    \  --support DIR             directory containing frozen SML support layer\n\
    \  --eval-support DIR        directory containing on-demand eval support layer\n\
    \  --stdlib DIR              directory containing precompiled .rbu stdlib layer\n\
    \  --no-stdlib               do not read a precompiled .rbu stdlib layer\n\
    \  --emit-stdlib DIR         emit precompiled .rbu/.cli stdlib layer to DIR\n\
    \  --store DIR               read-write unit store directory (default .rlisp;\n\
    \                            honors RLISP_STORE)\n\
    \  --no-store                do not read or write an overlay store\n\
    \  --layer DIR               add read-only store layer (repeatable)\n\
    \  --snapshot DIR            read-only precompiled library snapshot\n\
    \  --no-snapshot             ignore any snapshot layer\n\
    \  --whole                   bypass store and layers, compiling all units fresh\n\
    \  --verify-store            recompile every unit/link and verify byte-identity\n\
    \  --show-units              report compiled vs cached status per unit to stderr\n\
    \  --prune-store DIR         remove entries of other compiler identities from DIR\n\
    \  --identity                print compiler identity digest\n\
    \  --version                 print version and identity\n\
    \  --help                    print this help message\n"

  val after = BackendCli.after
  val splitOnDoubleDash = BackendCli.splitOnDoubleDash
  val splitCsv = BackendCli.splitCsv
  val validPasses = BackendCli.validPasses

  fun count (name : string, least : int, s : string) : int =
    case BackendCli.count (least, s) of
      SOME n => n
    | NONE => raise Usage (name ^ " takes an integer >= " ^ Int.toString least ^ ": " ^ s)

  fun parseDialect (s : string) : ClLibrary.dialect =
    case ClLibrary.parseDialect s of
      SOME d => d
    | NONE => raise Usage ("--language takes ansi: " ^ s)

  fun parseColor (w : string) : Color.choice =
    case Color.choiceNamed w of
      SOME c => c
    | NONE => raise Usage ("--color takes auto, always, or never: " ^ w)

  fun parseKeys (w : string) : LineEdit.keys =
    case w of
      "emacs" => LineEdit.Emacs
    | "vi" => LineEdit.Vi
    | _ => raise Usage ("--keys takes emacs or vi: " ^ w)

  fun parseExtensionsPreset (s : string, _ : ClLibrary.ext_flags) : ClLibrary.ext_flags =
    case String.map Char.toLower s of
      "modern" => ClLibrary.modernExts
    | "none" => ClLibrary.defaultExts
    | _ => raise Usage ("--extensions takes modern or none: " ^ s)

  fun libraryConfig (opts : options) : ClLibrary.config = {
    dialect = #dialect opts,
    exts = #exts opts
  }

  fun parse (rawArgs : string list) : options =
    let
      val (args, progArgs) = splitOnDoubleDash rawArgs
      val files = ref []
      val evalExprs = ref []
      val readCore = ref []
      val output = ref NONE
      val compileFile = ref false
      val dialect = ref ClLibrary.Ansi
      val exts = ref ClLibrary.defaultExts
      val libDirs = ref []
      val checkOnly = ref false
      val parseOnly = ref false
      val expandOnly = ref false
      val printSrc = ref false
      val dumpTokens = ref false
      val dumpAst = ref false
      val dumpExpanded = ref false
      val dumpCore = ref false
      val steps = ref NONE
      val shareDir = ref NONE
      val supportDir = ref NONE
      val evalSupportDir = ref NONE
      val stdlibDir = ref NONE
      val noStdlib = ref false
      val emitStdlib = ref NONE
      val storeOpts = StoreCli.newStoreOpts ()
      val backendCfg : BackendCli.config = {
        allowPasses = SOME validPasses,
        allowIntBits = true,
        onIntBits = NONE,
        allowCheckCasts = false,
        allowMidRoundTrip = false,
        allowDumpBefore = false,
        allowTwoArg = true
      }
      val identity = ref false
      val version = ref false
      val help = ref false
      val repl = ref false
      val quiet = ref false
      val basic = ref false
      val color = ref Color.WhenTerminal
      val noInit = ref false
      val historyFile = ref NONE
      val noHistory = ref false
      val keys = ref LineEdit.Emacs

      fun addExts listStr =
        let
          val toks = splitCsv listStr
          val () = if null toks then raise Usage "--ext= requires at least one extension name" else ()
          fun step (tok, acc) =
            case ClLibrary.parseExt tok of
              SOME e => ClLibrary.enableExt (acc, e)
            | NONE => raise Usage ("unknown extension in --ext: " ^ tok)
        in
          exts := List.foldl step (!exts) toks
        end

      fun go [] = ()
        | go ("-i" :: rest) = (repl := true; go rest)
        | go ("--repl" :: rest) = (repl := true; go rest)
        | go ("-q" :: rest) = (quiet := true; go rest)
        | go ("--quiet" :: rest) = (quiet := true; go rest)
        | go ("--basic" :: rest) = (basic := true; go rest)
        | go ("--color" :: w :: rest) =
            (case Color.choiceNamed w of
               SOME c => (color := c; go rest)
             | NONE => (color := Color.Always; go (w :: rest)))
        | go ["--color"] = (color := Color.Always)
        | go ("--no-init" :: rest) = (noInit := true; go rest)
        | go ("--history" :: f :: rest) = (historyFile := SOME f; go rest)
        | go ["--history"] = raise Usage "--history takes a file"
        | go ("--no-history" :: rest) = (noHistory := true; go rest)
        | go ("--keys" :: m :: rest) = (keys := parseKeys m; go rest)
        | go ["--keys"] = raise Usage "--keys takes emacs or vi"
        | go ("-o" :: file :: rest) = (output := SOME file; go rest)
        | go ["-o"] = raise Usage "-o takes an output file"
        | go ("--compile-file" :: rest) = (compileFile := true; go rest)
        | go ("-e" :: expr :: rest) = (evalExprs := !evalExprs @ [expr]; go rest)
        | go ["-e"] = raise Usage "-e takes a Common Lisp expression"
        | go ("--eval" :: expr :: rest) = (evalExprs := !evalExprs @ [expr]; go rest)
        | go ["--eval"] = raise Usage "--eval takes a Common Lisp expression"
        | go ("-I" :: d :: rest) = (libDirs := !libDirs @ [d]; go rest)
        | go ["-I"] = raise Usage "-I takes a directory"
        | go ("--lib-dir" :: d :: rest) = (libDirs := !libDirs @ [d]; go rest)
        | go ["--lib-dir"] = raise Usage "--lib-dir takes a directory"
        | go ("--language" :: s :: rest) = (dialect := parseDialect s; go rest)
        | go ["--language"] = raise Usage "--language takes ansi"
        | go ("--ext" :: s :: rest) = (addExts s; go rest)
        | go ["--ext"] = raise Usage "--ext takes a comma-separated extension list"
        | go ("--extensions" :: s :: rest) = (exts := parseExtensionsPreset (s, !exts); go rest)
        | go ["--extensions"] = raise Usage "--extensions takes modern"
        | go ("--check-only" :: rest) = (checkOnly := true; go rest)
        | go ("--parse-only" :: rest) = (parseOnly := true; go rest)
        | go ("--expand-only" :: rest) = (expandOnly := true; go rest)
        | go ("--print" :: rest) = (printSrc := true; go rest)
        | go ("--dump-tokens" :: rest) = (dumpTokens := true; go rest)
        | go ("--dump-ast" :: rest) = (dumpAst := true; go rest)
        | go ("--dump-expanded" :: rest) = (dumpExpanded := true; go rest)
        | go ("--dump-core" :: rest) = (dumpCore := true; go rest)
        | go ("--read-core" :: f :: rest) = (readCore := !readCore @ [f]; go rest)
        | go ["--read-core"] = raise Usage "--read-core takes a file"
        | go ("--share" :: d :: rest) = (shareDir := SOME d; go rest)
        | go ["--share"] = raise Usage "--share takes a directory"
        | go ("--support" :: d :: rest) = (supportDir := SOME d; go rest)
        | go ["--support"] = raise Usage "--support takes a directory"
        | go ("--eval-support" :: d :: rest) = (evalSupportDir := SOME d; go rest)
        | go ["--eval-support"] = raise Usage "--eval-support takes a directory"
        | go ("--stdlib" :: d :: rest) = (stdlibDir := SOME d; noStdlib := false; go rest)
        | go ["--stdlib"] = raise Usage "--stdlib takes a directory"
        | go ("--no-stdlib" :: rest) = (noStdlib := true; stdlibDir := NONE; go rest)
        | go ("--emit-stdlib" :: d :: rest) = (emitStdlib := SOME d; go rest)
        | go ["--emit-stdlib"] = raise Usage "--emit-stdlib takes a directory"
        | go ("--identity" :: rest) = (identity := true; go rest)
        | go ("--version" :: rest) = (version := true; go rest)
        | go ("--help" :: rest) = (help := true; go rest)
        | go ("-h" :: rest) = (help := true; go rest)
        | go (xs as (arg :: rest)) =
            (case StoreCli.step StoreCli.defaultConfig storeOpts xs of
               BackendCli.Handled rest' => go rest'
             | BackendCli.Refused msg => raise Usage msg
             | BackendCli.Other =>
             case BackendCli.step backendCfg xs of
               BackendCli.Handled rest' => go rest'
             | BackendCli.Refused msg => raise Usage msg
             | BackendCli.Other =>
             case after ("--color=", arg) of
               SOME w => (color := parseColor w; go rest)
             | NONE =>
             case after ("--history=", arg) of
               SOME f => (historyFile := SOME f; go rest)
             | NONE =>
             case after ("--keys=", arg) of
               SOME m => (keys := parseKeys m; go rest)
             | NONE =>
             case after ("--eval=", arg) of
               SOME e => (evalExprs := !evalExprs @ [e]; go rest)
             | NONE =>
             case after ("-e=", arg) of
               SOME e => (evalExprs := !evalExprs @ [e]; go rest)
             | NONE =>
             case after ("-o=", arg) of
               SOME f => (output := SOME f; go rest)
             | NONE =>
             case after ("--compile-file=", arg) of
               SOME f => (compileFile := true; files := !files @ [f]; go rest)
             | NONE =>
             case after ("--lib-dir=", arg) of
               SOME d => (libDirs := !libDirs @ [d]; go rest)
             | NONE =>
             case after ("-I=", arg) of
               SOME d => (libDirs := !libDirs @ [d]; go rest)
             | NONE =>
             case after ("--language=", arg) of
               SOME s => (dialect := parseDialect s; go rest)
             | NONE =>
             case after ("--ext=", arg) of
               SOME s => (addExts s; go rest)
             | NONE =>
             case after ("--extensions=", arg) of
               SOME s => (exts := parseExtensionsPreset (s, !exts); go rest)
             | NONE =>
             case after ("--read-core=", arg) of
               SOME f => (readCore := !readCore @ [f]; go rest)
             | NONE =>
             case after ("--steps=", arg) of
               SOME n => (steps := SOME (count ("--steps", 1, n)); go rest)
             | NONE =>
             case after ("--share=", arg) of
               SOME d => (shareDir := SOME d; go rest)
             | NONE =>
             case after ("--support=", arg) of
               SOME d => (supportDir := SOME d; go rest)
             | NONE =>
             case after ("--eval-support=", arg) of
               SOME d => (evalSupportDir := SOME d; go rest)
             | NONE =>
             case after ("--stdlib=", arg) of
               SOME d => (stdlibDir := SOME d; noStdlib := false; go rest)
             | NONE =>
             case after ("--emit-stdlib=", arg) of
               SOME d => (emitStdlib := SOME d; go rest)
             | NONE =>
               if String.isPrefix "-I" arg andalso String.size arg > 2 then
                 (libDirs := !libDirs @ [String.extract (arg, 2, NONE)]; go rest)
               else if String.isPrefix "-" arg then
                 raise Usage ("unknown option: " ^ arg)
               else
                 (files := !files @ [arg]; go rest))
      val () = go args
      val () = Option.app (fn why => raise Usage why) (BackendCli.nativeUsage (!output))
      val () = if !CompilerSettings.native andalso (!compileFile orelse Option.isSome (!emitStdlib))
               then raise Usage "--native makes native code of a program: not with --compile-file or --emit-stdlib" else ()
      val storeSnap = StoreCli.snapshotOpts storeOpts
    in
      {files = !files,
       evalExprs = !evalExprs,
       readCore = !readCore,
       programArgs = progArgs,
       output = !output,
       compileFile = !compileFile,
       dialect = !dialect,
       exts = !exts,
       libDirs = !libDirs,
       checkOnly = !checkOnly,
       parseOnly = !parseOnly,
       expandOnly = !expandOnly,
       printSrc = !printSrc,
       dumpTokens = !dumpTokens,
       dumpAst = !dumpAst,
       dumpExpanded = !dumpExpanded,
       dumpCore = !dumpCore,
       steps = !steps,
       shareDir = !shareDir,
       supportDir = !supportDir,
       evalSupportDir = !evalSupportDir,
       stdlibDir = !stdlibDir,
       noStdlib = !noStdlib,
       emitStdlib = !emitStdlib,
       store = #store storeSnap,
       noStore = #noStore storeSnap,
       layers = #layers storeSnap,
       snapshot = #snapshot storeSnap,
       whole = #whole storeSnap,
       verifyStore = #verifyStore storeSnap,
       showUnits = #showUnits storeSnap,
       pruneStore = #pruneStore storeSnap,
       identity = !identity,
       version = !version,
       help = !help,
       repl = !repl,
       quiet = !quiet,
       basic = !basic,
       color = !color,
       noInit = !noInit,
       historyFile = !historyFile,
       noHistory = !noHistory,
       keys = !keys}
    end
end
