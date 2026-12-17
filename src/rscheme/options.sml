(* Command-line option parser for rscheme (docs/plans/language/scheme.md, D2,
   D6, D10, D12, M9, M24, M26): parses Scheme standard/phasing/extension flags,
   evaluation/compilation options, front-end inspection dumps, separate
   compilation store/layer controls, interactive REPL flags, and shared Rune
   MidPipeline / Pass settings. *)
structure ScmOptions =
struct
  exception Usage of string

  val supportedSrfis : int list = [
    1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151
  ]

  (* Valid stage names for `--dump-after=STAGE`. *)
  val stages : string list =
    ["core", "scmopt", "scmtomid"] @ MidPipeline.stageNames MidPipeline.standardPasses

  type options = {
    files : string list,
    evalExprs : string list,
    readCore : string list,
    programArgs : string list,
    output : string option,
    std : ScmDialect.std,
    phasing : ScmDialect.phasing,
    exts : ScmDialect.ext_flags,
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
    "usage: rscheme [OPTION...] [FILE.scm...] [-e EXPR] [-o OUT.rbc] [-- ARG...]\n\
    \       rscheme [OPTION...] --read-core FILE.core... [-o OUT.rbc]\n\
    \       rscheme --prune-store DIR | --identity | --version | --help\n\
    \\n\
    \rscheme is a multi-standard Scheme compiler and interpreter supporting\n\
    \IEEE 1178-1990, R4RS, R5RS, R6RS, and R7RS-small (default: r7rs-small)\n\
    \targeting Rune's Mid back end.\n\
    \\n\
    \Interactive REPL:\n\
    \  -i, --repl                enter interactive REPL (after loading files / -e EXPR)\n\
    \  -q, --quiet               suppress startup banner and informational messages\n\
    \  --basic                   line-at-a-time mode without raw terminal editing or ANSI\n\
    \  --color[=WHEN]            colorize output: auto (default), always, or never\n\
    \  --no-init                 skip loading ~/.config/rscheme/init.scm\n\
    \  --history=FILE            override history file (~/.local/state/rscheme/history)\n\
    \  --no-history              disable reading and writing REPL history\n\
    \  --keys=MODE               line-editing keymap: emacs (default) or vi\n\
    \\n\
    \Execution & compilation:\n\
    \  -e EXPR, --eval=EXPR      evaluate Scheme expression EXPR (repeatable)\n\
    \  -o FILE.rbc               compile to Rune bytecode via ScmCore -> Mid\n\
    \  --read-core FILE          read ScmCore S-expression text and run or compile it\n\
    \  --steps=N                 step budget for ScmInterp execution\n\
    \  -- ARG...                 pass remaining arguments to the Scheme program\n\
    \\n\
    \Language standard, phasing & extensions:\n\
    \  --language=STD            select standard: ieee, r4rs, r5rs, r6rs, r7rs-small (default)\n\
    \  --phasing=MODE            R6RS phasing: explicit (default) or implicit\n\
    \  --ext=LIST                enable comma-separated extensions:\n\
    \                            r4rs-macros, srfi, srfi-N (1,2,6,8,9,11,13,14,16,\n\
    \                            26,27,28,39,48,69,95,111,151)\n\
    \  -I DIR, --lib-dir=DIR     add library search directory (repeatable)\n\
    \\n\
    \Inspection & diagnostics:\n\
    \  --parse-only              lex and parse input(s) and stop\n\
    \  --expand-only             expand input(s), run ScmExpandLint, and stop\n\
    \  --check-only              expand, lower to ScmCore, run ScmCoreLint, and stop\n\
    \  --print                   print parsed datum(s)\n\
    \  --dump-tokens             print lexed tokens with source spans\n\
    \  --dump-ast                print parsed spanned datums\n\
    \  --dump-expanded           print macro-expanded Scheme syntax forms\n\
    \  --dump-core               print ScmCore S-expression IR\n\
    \  --dump-after=STAGE        dump stage: core, scmopt, scmtomid, mid, lower,\n\
    \                            registers, stack, or all\n\
    \  --pass-stats              print stage timing and IR sizes to stderr\n\
    \  --lint[=LEVEL]            check level: off, 0..3 (bare --lint is 2; honors RUNE_LINT)\n\
    \  --fuel=N                  limit middle-end optimization rewrites to N\n\
    \  -O0, -O1, -O2             Mid optimization level (default: -O1)\n" ^
    MidOptions.help 28 ^
    "\
    \  --target=registers|stack  target VM bytecode (default: registers)\n\
    \\n\
    \Libraries, support layer & separate compilation store:\n\
    \  --share DIR               directory containing Scheme stdlib\n\
    \  --support DIR             directory containing frozen SML support layer\n\
    \  --eval-support DIR        directory containing on-demand eval support layer\n\
    \  --store DIR               read-write unit store directory (default .rscheme;\n\
    \                            honors RSCHEME_STORE)\n\
    \  --no-store                do not read or write an overlay store\n\
    \  --layer DIR               add read-only store layer (repeatable)\n\
    \  --snapshot DIR            read-only precompiled library snapshot\n\
    \  --whole                   bypass store and layers, compiling all units fresh\n\
    \  --verify-store            recompile every unit/link and verify byte-identity\n\
    \  --show-units              report compiled vs cached status per unit to stderr\n\
    \  --prune-store DIR         remove entries of other compiler identities from DIR\n\
    \  --identity                print compiler identity digest\n\
    \  --version                 print version and identity\n\
    \  --help                    print this help message\n"

  fun after (prefix : string, s : string) : string option =
    if String.isPrefix prefix s then SOME (String.extract (s, String.size prefix, NONE))
    else NONE

  fun count (name : string, least : int, s : string) : int =
    case Int.fromString s of
      SOME n =>
        if n >= least andalso String.size s > 0 andalso CharVector.all Char.isDigit s then n
        else raise Usage (name ^ " takes an integer >= " ^ Int.toString least ^ ": " ^ s)
    | NONE => raise Usage (name ^ " takes an integer: " ^ s)

  fun sortUniqueInts (xs : int list) : int list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if x = y then y :: ys
            else if x < y then x :: y :: ys
            else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun isSupportedSrfi (n : int) : bool =
    List.exists (fn m => m = n) supportedSrfis

  fun splitOnDoubleDash (args : string list) : string list * string list =
    let
      fun go (pre, []) = (List.rev pre, [])
        | go (pre, "--" :: rest) = (List.rev pre, rest)
        | go (pre, a :: rest) = go (a :: pre, rest)
    in
      go ([], args)
    end

  fun splitCsv (s : string) : string list =
    List.filter (fn x => x <> "") (String.fields (fn c => c = #",") s)

  fun parseStd (s : string) : ScmDialect.std =
    case ScmDialect.parseStd s of
      SOME st => st
    | NONE => raise Usage ("--language takes ieee, r4rs, r5rs, r6rs, or r7rs-small: " ^ s)

  fun parsePhasing (s : string) : ScmDialect.phasing =
    case s of
      "explicit" => ScmDialect.Explicit
    | "implicit" => ScmDialect.Implicit
    | _ => raise Usage ("--phasing takes explicit or implicit: " ^ s)

  fun parseColor (w : string) : Color.choice =
    case Color.choiceNamed w of
      SOME c => c
    | NONE => raise Usage ("--color takes auto, always, or never: " ^ w)

  fun parseKeys (w : string) : LineEdit.keys =
    case w of
      "emacs" => LineEdit.Emacs
    | "vi" => LineEdit.Vi
    | _ => raise Usage ("--keys takes emacs or vi: " ^ w)

  fun parseExtToken (tok : string, srfiAcc : int list, r4Mac : bool) : int list * bool =
    if tok = "r4rs-macros" then (srfiAcc, true)
    else if tok = "srfi" then (sortUniqueInts (srfiAcc @ supportedSrfis), r4Mac)
    else if String.isPrefix "srfi-" tok then
      let val numStr = String.extract (tok, 5, NONE) in
        case Int.fromString numStr of
          SOME n =>
            if String.size numStr > 0 andalso CharVector.all Char.isDigit numStr andalso isSupportedSrfi n then
              (sortUniqueInts (n :: srfiAcc), r4Mac)
            else
              raise Usage ("unsupported SRFI in --ext: " ^ tok)
        | NONE => raise Usage ("invalid SRFI specification in --ext: " ^ tok)
      end
    else
      raise Usage ("unknown extension in --ext: " ^ tok)

  fun dialectConfig (opts : options) : ScmDialect.config = {
    std = #std opts,
    phasing = #phasing opts,
    exts = #exts opts
  }

  fun canonicalExtString (opts : options) : string =
    let
      val {srfi, r4rsMacros} = #exts opts
      val r4Part = if r4rsMacros then ["r4rs-macros"] else []
      val srfiParts = List.map (fn n => "srfi-" ^ Int.toString n) srfi
      val all = r4Part @ srfiParts
    in
      if null all then "none"
      else String.concatWith "," all
    end

  fun parse (rawArgs : string list) : options =
    let
      val (args, progArgs) = splitOnDoubleDash rawArgs
      val files = ref []
      val evalExprs = ref []
      val readCore = ref []
      val output = ref NONE
      val std = ref ScmDialect.R7rsSmall
      val phasing = ref ScmDialect.Explicit
      val srfiExts = ref []
      val r4rsMacros = ref false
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
      val store = ref NONE
      val noStore = ref false
      val layers = ref []
      val snapshot = ref NONE
      val whole = ref false
      val verifyStore = ref false
      val showUnits = ref false
      val pruneStore = ref NONE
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
          fun step (tok, (sfs, r4m)) = parseExtToken (tok, sfs, r4m)
          val (sfs', r4m') = List.foldl step (!srfiExts, !r4rsMacros) toks
        in
          srfiExts := sfs';
          r4rsMacros := r4m'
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
        | go ("-e" :: expr :: rest) = (evalExprs := !evalExprs @ [expr]; go rest)
        | go ["-e"] = raise Usage "-e takes a Scheme expression"
        | go ("--eval" :: expr :: rest) = (evalExprs := !evalExprs @ [expr]; go rest)
        | go ["--eval"] = raise Usage "--eval takes a Scheme expression"
        | go ("-I" :: d :: rest) = (libDirs := !libDirs @ [d]; go rest)
        | go ["-I"] = raise Usage "-I takes a directory"
        | go ("--lib-dir" :: d :: rest) = (libDirs := !libDirs @ [d]; go rest)
        | go ["--lib-dir"] = raise Usage "--lib-dir takes a directory"
        | go ("--language" :: s :: rest) = (std := parseStd s; go rest)
        | go ["--language"] = raise Usage "--language takes ieee, r4rs, r5rs, r6rs, or r7rs-small"
        | go ("--phasing" :: m :: rest) = (phasing := parsePhasing m; go rest)
        | go ["--phasing"] = raise Usage "--phasing takes explicit or implicit"
        | go ("--ext" :: s :: rest) = (addExts s; go rest)
        | go ["--ext"] = raise Usage "--ext takes a comma-separated extension list"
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
        | go ("--dump-after" :: s :: rest) =
            let val ss = splitCsv s in
              if null ss then raise Usage "--dump-after takes a stage name"
              else (Pass.dumpAfter := !Pass.dumpAfter @ ss; go rest)
            end
        | go ["--dump-after"] = raise Usage "--dump-after takes a stage name"
        | go ("--pass-stats" :: rest) = (Pass.stats := true; go rest)
        | go ("--pass-stats=count" :: rest) = (Pass.stats := true; Pass.counting := true; go rest)
        | go ("--lint" :: rest) = (Pass.lintGiven := SOME 2; go rest)
        | go ("--fuel" :: n :: rest) = (Pass.fuel := SOME (count ("--fuel", 0, n)); go rest)
        | go ["--fuel"] = raise Usage "--fuel takes an integer"
        | go ("-O0" :: rest) = (Pass.level := 0; go rest)
        | go ("-O1" :: rest) = (Pass.level := 1; go rest)
        | go ("-O2" :: rest) = (Pass.level := 2; go rest)
        | go ("--target=registers" :: rest) = (CompilerSettings.target := "registers"; go rest)
        | go ("--target=stack" :: rest) = (CompilerSettings.target := "stack"; go rest)
        | go ("--share" :: d :: rest) = (shareDir := SOME d; go rest)
        | go ["--share"] = raise Usage "--share takes a directory"
        | go ("--support" :: d :: rest) = (supportDir := SOME d; go rest)
        | go ["--support"] = raise Usage "--support takes a directory"
        | go ("--eval-support" :: d :: rest) = (evalSupportDir := SOME d; go rest)
        | go ["--eval-support"] = raise Usage "--eval-support takes a directory"
        | go ("--store" :: d :: rest) = (store := SOME d; go rest)
        | go ["--store"] = raise Usage "--store takes a directory"
        | go ("--no-store" :: rest) = (noStore := true; go rest)
        | go ("--layer" :: d :: rest) = (layers := !layers @ [d]; go rest)
        | go ["--layer"] = raise Usage "--layer takes a directory"
        | go ("--snapshot" :: d :: rest) = (snapshot := SOME d; go rest)
        | go ["--snapshot"] = raise Usage "--snapshot takes a directory"
        | go ("--whole" :: rest) = (whole := true; go rest)
        | go ("--verify-store" :: rest) = (verifyStore := true; go rest)
        | go ("--show-units" :: rest) = (showUnits := true; go rest)
        | go ("--prune-store" :: d :: rest) = (pruneStore := SOME d; go rest)
        | go ["--prune-store"] = raise Usage "--prune-store takes a directory"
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
             case after ("--eval=", arg) of
               SOME e => (evalExprs := !evalExprs @ [e]; go rest)
             | NONE =>
             case after ("-e=", arg) of
               SOME e => (evalExprs := !evalExprs @ [e]; go rest)
             | NONE =>
             case after ("-o=", arg) of
               SOME f => (output := SOME f; go rest)
             | NONE =>
             case after ("--lib-dir=", arg) of
               SOME d => (libDirs := !libDirs @ [d]; go rest)
             | NONE =>
             case after ("-I=", arg) of
               SOME d => (libDirs := !libDirs @ [d]; go rest)
             | NONE =>
             case after ("--language=", arg) of
               SOME s => (std := parseStd s; go rest)
             | NONE =>
             case after ("--phasing=", arg) of
               SOME m => (phasing := parsePhasing m; go rest)
             | NONE =>
             case after ("--ext=", arg) of
               SOME s => (addExts s; go rest)
             | NONE =>
             case after ("--read-core=", arg) of
               SOME f => (readCore := !readCore @ [f]; go rest)
             | NONE =>
             case after ("--lint=", arg) of
               SOME l =>
                 (case Pass.levelOf l of
                    SOME n =>
                      if l = "off" orelse (String.size l > 0 andalso CharVector.all Char.isDigit l andalso n >= 0 andalso n <= 3) then
                        (Pass.lintGiven := SOME n; go rest)
                      else raise Usage ("--lint takes off or 0 to 3: " ^ l)
                  | NONE => raise Usage "--lint= takes a level (off or 0..3)")
             | NONE =>
             case after ("--dump-after=", arg) of
               SOME s =>
                 let val ss = splitCsv s in
                   if null ss then raise Usage "--dump-after= takes a stage name"
                   else (Pass.dumpAfter := !Pass.dumpAfter @ ss; go rest)
                 end
             | NONE =>
             case after ("--fuel=", arg) of
               SOME n => (Pass.fuel := SOME (count ("--fuel", 0, n)); go rest)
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
             case after ("--store=", arg) of
               SOME d => (store := SOME d; go rest)
             | NONE =>
             case after ("--layer=", arg) of
               SOME d => (layers := !layers @ [d]; go rest)
             | NONE =>
             case after ("--snapshot=", arg) of
               SOME d => (snapshot := SOME d; go rest)
             | NONE =>
             case after ("--prune-store=", arg) of
               SOME d => (pruneStore := SOME d; go rest)
             | NONE =>
             case after ("--target=", arg) of
               SOME t => raise Usage ("--target takes registers or stack: " ^ t)
             | NONE =>
             (* the settings of Mid's optional optimisations (MidOptions) *)
             case MidOptions.option arg of
               MidOptions.Set => go rest
             | MidOptions.Refused why => raise Usage why
             | MidOptions.Other =>
               if String.isPrefix "-I" arg andalso String.size arg > 2 then
                 (libDirs := !libDirs @ [String.extract (arg, 2, NONE)]; go rest)
               else if String.isPrefix "-" arg then
                 raise Usage ("unknown option: " ^ arg)
               else
                 (files := !files @ [arg]; go rest))
    in
      go args;
      {files = !files,
       evalExprs = !evalExprs,
       readCore = !readCore,
       programArgs = progArgs,
       output = !output,
       std = !std,
       phasing = !phasing,
       exts = {srfi = !srfiExts, r4rsMacros = !r4rsMacros},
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
       store = !store,
       noStore = !noStore,
       layers = !layers,
       snapshot = !snapshot,
       whole = !whole,
       verifyStore = !verifyStore,
       showUnits = !showUnits,
       pruneStore = !pruneStore,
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
