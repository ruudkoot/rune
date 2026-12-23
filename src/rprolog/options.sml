(* rprolog's command line (docs/plans/language/prolog.md, M10 and M15;
   docs/plans/language/prolog-repl.md, M3): parses ISO/SWI feature flags,
   query/execution options, interactive REPL options, front-end dump flags,
   separate-compilation store/snapshot controls, and shared Rune
   MidPipeline / Pass settings. *)
structure RprologOptions =
struct
  exception Usage of string

  val validExtensions : string list = [
    "attvar", "chr", "clp", "clpb", "clpfd", "clpq", "clpr",
    "delimited", "rationals", "swi-dicts", "swi-strings", "tabling"
  ]

  val swiExtensions : string list = [
    "attvar", "chr", "clpb", "clpfd", "clpq", "clpr",
    "delimited", "rationals", "swi-dicts", "swi-strings", "tabling"
  ]

  (* Valid stage names for `--dump-after=STAGE`. *)
  val stages : string list =
    ["wam", "wamtmid"] @ MidPipeline.stageNames MidPipeline.standardPasses @ ["native"]

  type options = {
    files : string list,
    readWam : string list,
    programArgs : string list,
    output : string option,
    goal : string option,
    allSolutions : bool,
    strictIso : bool,
    moduleMode : PlModule.module_mode,
    extensions : string list,
    occursCheck : PlTerm.occurs_check,
    unknown : PlCompile.unknown_mode,
    enableDirectCalls : bool,
    checkOnly : bool,
    parseOnly : bool,
    printSrc : bool,
    printCanonical : bool,
    dumpTokens : bool,
    dumpAst : bool,
    dumpWam : bool,
    dumpIface : bool,
    dumpUsages : bool,
    steps : int option,
    shareDir : string option,
    supportDir : string option,
    standalone : bool,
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
    "usage: rprolog [OPTION...] [FILE.pl...] [-g GOAL] [--all-solutions] [-o OUT.rbc] [-- ARG...]\n\
    \       rprolog [OPTION...] --read-wam FILE.wam... [-o OUT.rbc]\n\
    \       rprolog --prune-store DIR | --identity | --version | --help\n\
    \\n\
    \rprolog is an ISO Prolog compiler and interactive top-level (ISO/IEC 13211-1..4)\n\
    \with opt-in SWI-Prolog parity extensions targeting Rune's Mid back end.\n\
    \Strict ISO Prolog is active by default.\n\
    \\n\
    \Interactive REPL:\n\
    \  -i, --repl               enter interactive REPL (after loading files / -g GOAL)\n\
    \  -q, --quiet              suppress startup banner and informational messages\n\
    \  --basic                  line-at-a-time mode without raw terminal editing or ANSI\n\
    \  --color=WHEN             colorize REPL output: auto (default), always, or never\n\
    \  --no-init                skip loading ~/.config/rprolog/init.pl\n\
    \  --history=FILE           override history file (~/.local/state/rprolog/history)\n\
    \  --no-history             disable reading and writing REPL history\n\
    \  --keys=MODE              line-editing keymap: emacs (default) or vi\n\
    \\n\
    \Execution & compilation:\n\
    \  -o FILE.rbc              compile to Rune bytecode via WAM-lite -> Mid\n\
    \  -g GOAL, --goal GOAL     execute GOAL after initialization/1 (or bake as entry with -o)\n\
    \  --all-solutions          backtrack through all solutions of -g GOAL\n\
    \  --read-wam FILE          read WAM-lite S-expression text and run or compile it\n\
    \  --steps=N                instruction budget for WamInterp execution\n\
    \  -- ARG...                pass remaining arguments to the Prolog program\n\
    \\n\
    \Language standard & extensions:\n\
    \  --strict-iso             enforce strict ISO 13211-1..4 with all extensions off (default)\n\
    \  --modules=iso|quintus    select ISO 13211-2:2000 (default) or Quintus/SWI modules\n\
    \  --ext=LIST               enable comma-separated extensions:\n\
    \                           delimited, attvar, tabling, chr, clp, clpb, clpq, clpr,\n\
    \                           clpfd, swi-strings, swi-dicts, rationals\n\
    \  --extensions=swi         enable --modules=quintus and all SWI-parity extensions\n\
    \  --occurs-check=MODE      initial ISO occurs_check flag: false (default), true, error\n\
    \  --unknown=MODE           undefined predicate handling: error (default) or fail\n\
    \  --no-direct              disable shift-free DirectCall specialization\n\
    \\n\
    \Inspection & diagnostics:\n\
    \  --parse-only             parse input Prolog file(s) and stop\n\
    \  --check-only             resolve, expand, compile to WAM-lite, run WamLint, and stop\n\
    \  --print                  pretty-print parsed file(s) with active operators\n\
    \  --print-canonical        print parsed file(s) in ISO write_canonical form\n\
    \  --dump-tokens            print lexed tokens with spans\n\
    \  --dump-ast               print structural Prolog AST\n\
    \  --dump-wam               print compiled WAM-lite S-expression IR\n\
    \  --dump-iface             print resolved module interfaces and fingerprints\n\
    \  --dump-usages            print per-unit dependency usages\n\
    \  --dump-after=STAGE       dump stage output: wam, wamtmid, mid, lower, registers, stack, all\n\
    \  --pass-stats             print stage timing and IR sizes to stderr\n\
    \  --lint[=LEVEL]           check level: off, 0..3 (bare --lint is 2; honors RUNE_LINT)\n\
    \  --fuel=N                 limit middle-end optimization rewrites to N\n\
    \  -O0 to -O4               Mid optimization level (default: -O1; docs/ir.md)\n" ^
    MidOptions.help 27 ^
    "\
    \  --target=registers|stack target VM bytecode (default: registers)\n" ^
    BackendCli.nativeHelp 27 ^
    "\
    \\n\
    \Libraries, support layer & separate compilation store:\n\
    \  --share DIR              directory containing Prolog stdlib (iso/, ext/)\n\
    \  --support DIR            directory containing frozen SML support layer (registers/, stack/)\n\
    \  --standalone             compile without SML support layer (pure WAM kernels)\n\
    \  --stdlib DIR             directory containing precompiled stdlib (.rbl/.rbu/.pli)\n\
    \  --no-stdlib              compile without precompiled stdlib bases or boot layer\n\
    \  --emit-stdlib DIR        precompile Prolog stdlib units and base_*.rbl into DIR\n\
    \  --store DIR              read-write unit store directory (default .rprolog; honors RPROLOG_STORE)\n\
    \  --no-store               do not read or write an overlay store (layers/snapshot only)\n\
    \  --layer DIR              add read-only store layer (repeatable)\n\
    \  --snapshot DIR           read-only precompiled library snapshot (bin/rprolog.layer)\n\
    \  --whole                  bypass store and layers, compiling all units fresh\n\
    \  --verify-store           recompile every unit/link and verify byte-identity with store\n\
    \  --show-units             report compiled vs cached status per unit to stderr\n\
    \  --prune-store DIR        remove entries of other compiler identities from DIR\n\
    \  --identity               print compiler identity digest\n\
    \  --version                print version and identity\n\
    \  --help                   print this help message\n"

  val after = BackendCli.after
  val splitOnDoubleDash = BackendCli.splitOnDoubleDash
  val splitCsv = BackendCli.splitCsv

  fun count (name : string, least : int, s : string) : int =
    case BackendCli.count (least, s) of
      SOME n => n
    | NONE =>
        if String.size s > 0 andalso CharVector.all Char.isDigit s then
          raise Usage (name ^ " takes an integer >= " ^ Int.toString least ^ ": " ^ s)
        else
          raise Usage (name ^ " takes an integer: " ^ s)

  fun sortUniqueStrings (xs : string list) : string list =
    ListSort.sortUnique String.compare xs

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun expandExtToken (tok : string) : string list =
    if tok = "clp" then ["clpb", "clpfd", "clpq", "clpr"]
    else if member (tok, validExtensions) then [tok]
    else raise Usage ("unknown extension in --ext: " ^ tok ^ " (valid: " ^ String.concatWith ", " validExtensions ^ ")")

  fun hasExt (opts : options, name : string) : bool =
    if name = "clp" then
      member ("clpb", #extensions opts) orelse member ("clpq", #extensions opts)
      orelse member ("clpr", #extensions opts) orelse member ("clpfd", #extensions opts)
    else member (name, #extensions opts)

  (* Whether attributed variables and wakeup dispatch should be active. *)
  fun needsAttvar (opts : options) : bool =
    hasExt (opts, "attvar") orelse hasExt (opts, "chr") orelse hasExt (opts, "clp")
    orelse hasExt (opts, "tabling")

  (* Whether SWI-mode runtime flags/extensions should be enabled. *)
  fun isSwiRuntime (opts : options) : bool =
    not (#strictIso opts) orelse not (null (#extensions opts))

  fun canonicalExtString (opts : options) : string =
    if null (#extensions opts) then "none"
    else String.concatWith "," (#extensions opts)

  fun moduleModeString (m : PlModule.module_mode) : string =
    case m of
      PlModule.Iso13211_2 => "iso"
    | PlModule.Quintus => "quintus"

  fun occursCheckString (oc : PlTerm.occurs_check) : string =
    case oc of
      PlTerm.OccursFalse => "false"
    | PlTerm.OccursTrue => "true"
    | PlTerm.OccursError => "error"

  fun unknownModeString (u : PlCompile.unknown_mode) : string =
    case u of
      PlCompile.UnknownError => "error"
    | PlCompile.UnknownFail => "fail"

  fun withExtensions (opts : options, exts : string list, mode : PlModule.module_mode, strict : bool) : options =
    {files = #files opts,
     readWam = #readWam opts,
     programArgs = #programArgs opts,
     output = #output opts,
     goal = #goal opts,
     allSolutions = #allSolutions opts,
     strictIso = strict,
     moduleMode = mode,
     extensions = sortUniqueStrings exts,
     occursCheck = #occursCheck opts,
     unknown = #unknown opts,
     enableDirectCalls = #enableDirectCalls opts,
     checkOnly = #checkOnly opts,
     parseOnly = #parseOnly opts,
     printSrc = #printSrc opts,
     printCanonical = #printCanonical opts,
     dumpTokens = #dumpTokens opts,
     dumpAst = #dumpAst opts,
     dumpWam = #dumpWam opts,
     dumpIface = #dumpIface opts,
     dumpUsages = #dumpUsages opts,
     steps = #steps opts,
     shareDir = #shareDir opts,
     supportDir = #supportDir opts,
     standalone = #standalone opts,
     stdlibDir = #stdlibDir opts,
     noStdlib = #noStdlib opts,
     emitStdlib = #emitStdlib opts,
     store = #store opts,
     noStore = #noStore opts,
     layers = #layers opts,
     snapshot = #snapshot opts,
     whole = #whole opts,
     verifyStore = #verifyStore opts,
     showUnits = #showUnits opts,
     pruneStore = #pruneStore opts,
     identity = #identity opts,
     version = #version opts,
     help = #help opts,
     repl = #repl opts,
     quiet = #quiet opts,
     basic = #basic opts,
     color = #color opts,
     noInit = #noInit opts,
     historyFile = #historyFile opts,
     noHistory = #noHistory opts,
     keys = #keys opts}

  fun forReplBoot (opts : options) : options =
    {files = [],
     readWam = [],
     programArgs = #programArgs opts,
     output = NONE,
     goal = NONE,
     allSolutions = false,
     strictIso = #strictIso opts,
     moduleMode = #moduleMode opts,
     extensions = #extensions opts,
     occursCheck = #occursCheck opts,
     unknown = #unknown opts,
     enableDirectCalls = #enableDirectCalls opts,
     checkOnly = false,
     parseOnly = false,
     printSrc = false,
     printCanonical = false,
     dumpTokens = false,
     dumpAst = false,
     dumpWam = false,
     dumpIface = false,
     dumpUsages = false,
     steps = #steps opts,
     shareDir = #shareDir opts,
     supportDir = #supportDir opts,
     standalone = #standalone opts,
     stdlibDir = #stdlibDir opts,
     noStdlib = #noStdlib opts,
     emitStdlib = NONE,
     store = #store opts,
     noStore = #noStore opts,
     layers = #layers opts,
     snapshot = #snapshot opts,
     whole = #whole opts,
     verifyStore = false,
     showUnits = #showUnits opts,
     pruneStore = NONE,
     identity = false,
     version = false,
     help = false,
     repl = #repl opts,
     quiet = #quiet opts,
     basic = #basic opts,
     color = #color opts,
     noInit = #noInit opts,
     historyFile = #historyFile opts,
     noHistory = #noHistory opts,
     keys = #keys opts}

  (* Build the PlParser.state matching `opts` without leaking extensions in strict ISO mode. *)
  fun parserState (opts : options) : PlParser.state =
    if #strictIso opts andalso null (#extensions opts) andalso #moduleMode opts = PlModule.Iso13211_2 then
      PlParser.strictIsoState
    else
      let
        val swiStrings = hasExt (opts, "swi-strings")
        val swiDicts = hasExt (opts, "swi-dicts")
        val rationals = hasExt (opts, "rationals")
        val hasSwiOps =
          not (#strictIso opts) orelse #moduleMode opts = PlModule.Quintus
          orelse hasExt (opts, "tabling") orelse hasExt (opts, "attvar")
          orelse hasExt (opts, "delimited") orelse hasExt (opts, "clp")
          orelse hasExt (opts, "chr") orelse swiStrings orelse swiDicts orelse rationals
        val ops0 = PlOp.iso
        val ops1 = if hasSwiOps then PlOp.merge (ops0, PlOp.swiExt) else ops0
        val ops2 = if swiDicts then PlOp.merge (ops1, PlOp.dictExt) else ops1
        val ops3 = if rationals then PlOp.merge (ops2, PlOp.rationalExt) else ops2
        val ops4 = if hasExt (opts, "clpfd") then PlOp.merge (ops3, PlOp.clpfdExt) else ops3
        val ops5 = if hasExt (opts, "chr") then PlOp.merge (ops4, PlOp.chrExt) else ops4
        val lexCfg : PlLexer.config = {
          doubleQuotes = if swiStrings then PlLexer.DQSwiString else PlLexer.DQCodes,
          backQuotes = PlLexer.BQCodes,
          characterEscapes = true,
          charConversion = false,
          charConvTable = PlLexer.emptyCharConv,
          rationals = rationals,
          swiStrings = swiStrings,
          swiDicts = swiDicts,
          unicodeIdentifiers = not (#strictIso opts) orelse swiStrings orelse swiDicts
        }
      in
        {ops = ops5, lexer = lexCfg}
      end

  fun parseColor (w : string) : Color.choice =
    case Color.choiceNamed w of
      SOME c => c
    | NONE => raise Usage ("--color takes auto, always, or never: " ^ w)

  fun parseKeys (w : string) : LineEdit.keys =
    case w of
      "emacs" => LineEdit.Emacs
    | "vi" => LineEdit.Vi
    | _ => raise Usage ("--keys takes emacs or vi: " ^ w)

  fun parse (rawArgs : string list) : options =
    let
      val (args, progArgs) = splitOnDoubleDash rawArgs
      val files = ref []
      val readWam = ref []
      val output = ref NONE
      val goal = ref NONE
      val allSolutions = ref false
      val strictIso = ref true
      val moduleMode = ref PlModule.Iso13211_2
      val extensions = ref []
      val occursCheck = ref PlTerm.OccursFalse
      val unknown = ref PlCompile.UnknownError
      val enableDirectCalls = ref true
      val checkOnly = ref false
      val parseOnly = ref false
      val printSrc = ref false
      val printCanonical = ref false
      val dumpTokens = ref false
      val dumpAst = ref false
      val dumpWam = ref false
      val dumpIface = ref false
      val dumpUsages = ref false
      val steps = ref NONE
      val shareDir = ref NONE
      val supportDir = ref NONE
      val standalone = ref false
      val stdlibDir = ref NONE
      val noStdlib = ref false
      val emitStdlib = ref NONE
      val storeOpts = StoreCli.newStoreOpts ()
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
          val expanded = List.concat (List.map expandExtToken toks)
        in
          strictIso := false;
          extensions := sortUniqueStrings (!extensions @ expanded)
        end

      fun go [] = ()
        | go ("-i" :: rest) = (repl := true; go rest)
        | go ("--repl" :: rest) = (repl := true; go rest)
        | go ("-q" :: rest) = (quiet := true; go rest)
        | go ("--quiet" :: rest) = (quiet := true; go rest)
        | go ("--basic" :: rest) = (basic := true; go rest)
        | go ("--color" :: w :: rest) = (color := parseColor w; go rest)
        | go ["--color"] = raise Usage "--color takes auto, always, or never"
        | go ("--no-init" :: rest) = (noInit := true; go rest)
        | go ("--history" :: f :: rest) = (historyFile := SOME f; go rest)
        | go ["--history"] = raise Usage "--history takes a file"
        | go ("--no-history" :: rest) = (noHistory := true; go rest)
        | go ("--keys" :: m :: rest) = (keys := parseKeys m; go rest)
        | go ["--keys"] = raise Usage "--keys takes emacs or vi"
        | go ("-o" :: file :: rest) = (output := SOME file; go rest)
        | go ["-o"] = raise Usage "-o takes an output file"
        | go ("-g" :: g :: rest) = (goal := SOME g; go rest)
        | go ["-g"] = raise Usage "-g takes a Prolog goal"
        | go ("--goal" :: g :: rest) = (goal := SOME g; go rest)
        | go ["--goal"] = raise Usage "--goal takes a Prolog goal"
        | go ("--all-solutions" :: rest) = (allSolutions := true; go rest)
        | go ("--strict-iso" :: rest) =
            (strictIso := true;
             moduleMode := PlModule.Iso13211_2;
             extensions := [];
             go rest)
        | go ("--modules=iso" :: rest) = (moduleMode := PlModule.Iso13211_2; go rest)
        | go ("--modules=quintus" :: rest) = (moduleMode := PlModule.Quintus; go rest)
        | go ("--extensions=swi" :: rest) =
            (strictIso := false;
             moduleMode := PlModule.Quintus;
             extensions := swiExtensions;
             go rest)
        | go ("--extensions=iso" :: rest) =
            (strictIso := true;
             moduleMode := PlModule.Iso13211_2;
             extensions := [];
             go rest)
        | go ("--occurs-check=false" :: rest) = (occursCheck := PlTerm.OccursFalse; go rest)
        | go ("--occurs-check=true" :: rest) = (occursCheck := PlTerm.OccursTrue; go rest)
        | go ("--occurs-check=error" :: rest) = (occursCheck := PlTerm.OccursError; go rest)
        | go ("--unknown=error" :: rest) = (unknown := PlCompile.UnknownError; go rest)
        | go ("--unknown=fail" :: rest) = (unknown := PlCompile.UnknownFail; go rest)
        | go ("--no-direct" :: rest) = (enableDirectCalls := false; go rest)
        | go ("--check-only" :: rest) = (checkOnly := true; go rest)
        | go ("--parse-only" :: rest) = (parseOnly := true; go rest)
        | go ("--print" :: rest) = (printSrc := true; go rest)
        | go ("--print-canonical" :: rest) = (printCanonical := true; go rest)
        | go ("--dump-tokens" :: rest) = (dumpTokens := true; go rest)
        | go ("--dump-ast" :: rest) = (dumpAst := true; go rest)
        | go ("--dump-wam" :: rest) = (dumpWam := true; go rest)
        | go ("--dump-iface" :: rest) = (dumpIface := true; go rest)
        | go ("--dump-usages" :: rest) = (dumpUsages := true; go rest)
        | go ("--pass-stats" :: rest) = (Pass.stats := true; go rest)
        | go ("--share" :: d :: rest) = (shareDir := SOME d; go rest)
        | go ["--share"] = raise Usage "--share takes a directory"
        | go ("--support" :: d :: rest) = (supportDir := SOME d; go rest)
        | go ["--support"] = raise Usage "--support takes a directory"
        | go ("--standalone" :: rest) = (standalone := true; go rest)
        | go ("--stdlib" :: d :: rest) = (stdlibDir := SOME d; noStdlib := false; go rest)
        | go ["--stdlib"] = raise Usage "--stdlib takes a directory"
        | go ("--no-stdlib" :: rest) = (noStdlib := true; go rest)
        | go ("--emit-stdlib" :: d :: rest) = (emitStdlib := SOME d; go rest)
        | go ["--emit-stdlib"] = raise Usage "--emit-stdlib takes a directory"
        | go ("--read-wam" :: f :: rest) = (readWam := !readWam @ [f]; go rest)
        | go ["--read-wam"] = raise Usage "--read-wam takes a file"
        | go ("--identity" :: rest) = (identity := true; go rest)
        | go ("--version" :: rest) = (version := true; go rest)
        | go ("--help" :: rest) = (help := true; go rest)
        | go ("-h" :: rest) = (help := true; go rest)
        | go (arg :: rest) =
            (case after ("--color=", arg) of
               SOME w => (color := parseColor w; go rest)
             | NONE =>
             case after ("--history=", arg) of
               SOME f => (historyFile := SOME f; go rest)
             | NONE =>
             case after ("--keys=", arg) of
               SOME m => (keys := parseKeys m; go rest)
             | NONE =>
             case after ("--goal=", arg) of
               SOME g => (goal := SOME g; go rest)
             | NONE =>
             case after ("--ext=", arg) of
               SOME s => (addExts s; go rest)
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
             case after ("--stdlib=", arg) of
               SOME d => (stdlibDir := SOME d; noStdlib := false; go rest)
             | NONE =>
             case after ("--emit-stdlib=", arg) of
               SOME d => (emitStdlib := SOME d; go rest)
             | NONE =>
             case after ("--modules=", arg) of
               SOME m => raise Usage ("--modules takes iso or quintus: " ^ m)
             | NONE =>
             case after ("--extensions=", arg) of
               SOME e => raise Usage ("--extensions takes swi or iso: " ^ e)
             | NONE =>
             case after ("--occurs-check=", arg) of
               SOME m => raise Usage ("--occurs-check takes false, true, or error: " ^ m)
             | NONE =>
             case after ("--unknown=", arg) of
               SOME m => raise Usage ("--unknown takes error or fail: " ^ m)
             | NONE =>
             case StoreCli.step StoreCli.defaultConfig storeOpts (arg :: rest) of
               BackendCli.Handled rest' => go rest'
             | BackendCli.Refused msg => raise Usage msg
             | BackendCli.Other =>
                 case BackendCli.step BackendCli.defaultConfig (arg :: rest) of
                   BackendCli.Handled rest' => go rest'
                 | BackendCli.Refused msg => raise Usage msg
                 | BackendCli.Other =>
                     if String.isPrefix "-" arg then raise Usage ("unknown option: " ^ arg)
                     else (files := !files @ [arg]; go rest))
      val () = go args
      val () = Option.app (fn why => raise Usage why) (BackendCli.nativeUsage (!output))
      val () = if !CompilerSettings.native andalso Option.isSome (!emitStdlib)
               then raise Usage "--native makes native code of a program: not with --emit-stdlib" else ()
      val stSnap = StoreCli.snapshotOpts storeOpts
    in
      {files = !files,
       readWam = !readWam,
       programArgs = progArgs,
       output = !output,
       goal = !goal,
       allSolutions = !allSolutions,
       strictIso = !strictIso,
       moduleMode = !moduleMode,
       extensions = !extensions,
       occursCheck = !occursCheck,
       unknown = !unknown,
       enableDirectCalls = !enableDirectCalls,
       checkOnly = !checkOnly,
       parseOnly = !parseOnly,
       printSrc = !printSrc,
       printCanonical = !printCanonical,
       dumpTokens = !dumpTokens,
       dumpAst = !dumpAst,
       dumpWam = !dumpWam,
       dumpIface = !dumpIface,
       dumpUsages = !dumpUsages,
       steps = !steps,
       shareDir = !shareDir,
       supportDir = !supportDir,
       standalone = !standalone,
       stdlibDir = !stdlibDir,
       noStdlib = !noStdlib,
       emitStdlib = !emitStdlib,
       store = #store stSnap,
       noStore = #noStore stSnap,
       layers = #layers stSnap,
       snapshot = #snapshot stSnap,
       whole = #whole stSnap,
       verifyStore = #verifyStore stSnap,
       showUnits = #showUnits stSnap,
       pruneStore = #pruneStore stSnap,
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
