(* Tier 5 external Scheme conformance, differential oracle, and benchmark runner
   (`bin/rune-external scmconf`; docs/plans/language/scheme.md, M29).

   Supports:
     --conformance      validate conformance.tsv/deviations.tsv/readings.md and
                        run IEEE 1178, R4RS, R5RS, R7RS-small, R6RS, and SRFI
                        conformance suites (plus --dir CORPUS when given)
     --oracles          run live differential comparisons against chezscheme,
                        plt-r5rs, plt-r6rs, guile, and chibi-scheme (skipping
                        cleanly when an optional tool is absent)
     --bench            run Scheme benchmark corpora when present (e.g.
                        tests/scm/experiments/r7rs_benchmarks and ref_scheme.scm;
                        skipping cleanly when optional corpora are absent)
     --all              run all categories (default when none selected)
     --only=NAME        run only cases matching NAME

   Every VM invocation enforces --heap-limit 536870912 and an explicit timeout. *)
structure ScmConf =
struct
  structure S = Sh

  exception Usage of string

  val heapLimit = "536870912"

  type config = {
    conformance : bool,
    oracles : bool,
    bench : bool,
    only : string option,
    listOnly : bool,
    dir : string,
    out : string,
    rscheme : string,
    chez : string,
    pltR5rs : string,
    pltR6rs : string,
    guile : string,
    chibi : string,
    mode : string,
    modeExplicit : bool,
    timeout : int,
    help : bool
  }

  val usageText =
    String.concatWith "\n"
      ["usage: rune-external scmconf [OPTIONS] [DIR]",
       "",
       "External Scheme conformance, differential oracle, and benchmark runner (Tier 5).",
       "",
       "Selection:",
       "  --conformance             run conformance table audit and standard suites",
       "  --oracles                 run live differential checks against installed Schemes",
       "  --bench                   run Scheme benchmark suites when present",
       "  --all                     run all categories (default)",
       "  --only=NAME               run only matching case(s)",
       "  --list                    list available case names and exit",
       "",
       "Options:",
       "  --dir DIR                 external Scheme corpus directory or .scm file",
       "  --out DIR                 scratch/output directory (default: tests/out/scmconf)",
       "  --rscheme PATH            rscheme wrapper or .rbc (default: bin/rscheme)",
       "  --mode NAME               interp | compiled | both (default: both)",
       "  --timeout N               per-run timeout in seconds (default: 300)",
       "  --chez PATH               Chez Scheme executable override",
       "  --plt-r5rs PATH           Racket plt-r5rs executable override",
       "  --plt-r6rs PATH           Racket plt-r6rs executable override",
       "  --guile PATH              GNU Guile executable override",
       "  --chibi PATH              Chibi Scheme executable override",
       "  -h, --help                print this help and exit",
       ""]

  val allCases : (string * string) list = [
    ("conformance", "conformance-audit"),
    ("conformance", "ieee-suite"),
    ("conformance", "r4rs-suite"),
    ("conformance", "r5rs-suite"),
    ("conformance", "r7rs-suite"),
    ("conformance", "r6rs-suite"),
    ("conformance", "srfi-suite"),
    ("conformance", "external-corpus"),
    ("oracles", "oracle-r5rs-diff"),
    ("oracles", "oracle-r7rs-guile"),
    ("oracles", "oracle-r7rs-chibi"),
    ("oracles", "oracle-r6rs-diff"),
    ("oracles", "oracle-srfi-guile"),
    ("oracles", "oracle-srfi-chibi"),
    ("bench", "bench-ref-scheme"),
    ("bench", "bench-r7rs-benchmarks")
  ]

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isWs (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isWs (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if j <= i then "" else String.substring (s, i, j - i)
    end

  fun splitLinesRaw (text : string) : string list =
    let
      val raw = String.fields (fn c => c = #"\n") text
      fun stripCr s =
        if String.size s > 0 andalso String.sub (s, String.size s - 1) = #"\r" then
          String.substring (s, 0, String.size s - 1)
        else s
      val cleaned = List.map stripCr raw
    in
      case List.rev cleaned of
        "" :: rest => List.rev rest
      | _ => cleaned
    end

  fun cleanEnv (e : string list) : string list =
    S.setEnv ("RSCHEME_STORE", "") (S.unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e)

  fun execTool (workDir : string, tag : string, cwdOpt : string option, cmd : string list, timeoutSec : int)
      : {status : int, stdout : string, stderr : string} =
    let
      val outF = workDir ^ "/" ^ tag ^ ".stdout"
      val errF = workDir ^ "/" ^ tag ^ ".stderr"
      val status = S.execEnv cleanEnv
        {cmd = cmd, dir = cwdOpt, stdin = "", stdout = outF, stderr = errF, timeout = timeoutSec}
    in
      {status = status, stdout = S.read outF, stderr = S.read errF}
    end

  fun probeBinary (candidate : string, fallbacks : string list) : string =
    let
      fun accessible p =
        (OS.FileSys.access (p, [OS.FileSys.A_EXEC])) handle OS.SysErr _ => false
      fun findOnPath name =
        let
          val pathEnv = S.env ("PATH", "")
          val dirs = String.fields (fn c => c = #":") pathEnv
          fun go [] = NONE
            | go (d :: ds) =
                let val p = if d = "" then name else d ^ "/" ^ name in
                  if accessible p then SOME p else go ds
                end
        in
          if CharVector.exists (fn c => c = #"/") name then
            if accessible name then SOME name else NONE
          else
            go dirs
        end
      fun tryAll [] = ""
        | tryAll (p :: ps) =
            if p = "" then tryAll ps
            else
              case findOnPath p of
                SOME hit => hit
              | NONE => tryAll ps
    in
      tryAll (candidate :: fallbacks)
    end

  fun after (prefix : string, s : string) : string option =
    if String.isPrefix prefix s then SOME (String.extract (s, String.size prefix, NONE))
    else NONE

  fun parseArgs (args : string list) : config =
    let
      val confRef = ref false
      val oraclesRef = ref false
      val benchRef = ref false
      val allRef = ref false
      val onlyRef : string option ref = ref NONE
      val listRef = ref false
      val dirRef = ref ""
      val outRef = ref (S.fromRoot "tests/out/scmconf")
      val rschemeRef = ref (S.fromRoot "bin/rscheme")
      val chezRef = ref ""
      val pltR5Ref = ref ""
      val pltR6Ref = ref ""
      val guileRef = ref ""
      val chibiRef = ref ""
      val modeRef = ref "both"
      val modeExplicitRef = ref false
      val timeoutRef = ref 300
      val helpRef = ref false

      fun checkInt (flag, v) =
        case Int.fromString v of
          SOME n => if n > 0 then n else raise Usage (flag ^ " requires a positive integer")
        | NONE => raise Usage (flag ^ " requires a positive integer, got: " ^ v)

      fun checkMode v =
        if member (v, ["interp", "compiled", "both"]) then v
        else raise Usage ("--mode must be interp, compiled, or both (got: " ^ v ^ ")")

      fun go [] = ()
        | go ("-h" :: rest) = (helpRef := true; go rest)
        | go ("--help" :: rest) = (helpRef := true; go rest)
        | go ("--conformance" :: rest) = (confRef := true; go rest)
        | go ("--oracles" :: rest) = (oraclesRef := true; go rest)
        | go ("--bench" :: rest) = (benchRef := true; go rest)
        | go ("--all" :: rest) = (allRef := true; go rest)
        | go ("--list" :: rest) = (listRef := true; go rest)
        | go ("--only" :: v :: rest) = (onlyRef := SOME v; go rest)
        | go ["--only"] = raise Usage "--only requires a case name"
        | go ("--dir" :: v :: rest) = (dirRef := S.fromRoot v; go rest)
        | go ["--dir"] = raise Usage "--dir requires a path"
        | go ("--out" :: v :: rest) = (outRef := S.fromRoot v; go rest)
        | go ["--out"] = raise Usage "--out requires a directory"
        | go ("--rscheme" :: v :: rest) = (rschemeRef := S.fromRoot v; go rest)
        | go ["--rscheme"] = raise Usage "--rscheme requires a path"
        | go ("--chez" :: v :: rest) = (chezRef := v; go rest)
        | go ("--plt-r5rs" :: v :: rest) = (pltR5Ref := v; go rest)
        | go ("--plt-r6rs" :: v :: rest) = (pltR6Ref := v; go rest)
        | go ("--guile" :: v :: rest) = (guileRef := v; go rest)
        | go ("--chibi" :: v :: rest) = (chibiRef := v; go rest)
        | go ("--mode" :: v :: rest) = (modeRef := checkMode v; modeExplicitRef := true; go rest)
        | go ["--mode"] = raise Usage "--mode requires interp, compiled, or both"
        | go ("--timeout" :: v :: rest) = (timeoutRef := checkInt ("--timeout", v); go rest)
        | go ["--timeout"] = raise Usage "--timeout requires a positive integer"
        | go (a :: rest) =
            (case after ("--only=", a) of
               SOME v => (if v = "" then raise Usage "--only= requires a non-empty name" else onlyRef := SOME v; go rest)
             | NONE =>
             case after ("--dir=", a) of
               SOME v => (dirRef := S.fromRoot v; go rest)
             | NONE =>
             case after ("--out=", a) of
               SOME v => (outRef := S.fromRoot v; go rest)
             | NONE =>
             case after ("--rscheme=", a) of
               SOME v => (rschemeRef := S.fromRoot v; go rest)
             | NONE =>
             case after ("--mode=", a) of
               SOME v => (modeRef := checkMode v; modeExplicitRef := true; go rest)
             | NONE =>
             case after ("--timeout=", a) of
               SOME v => (timeoutRef := checkInt ("--timeout=", v); go rest)
             | NONE =>
             case after ("--chez=", a) of
               SOME v => (chezRef := v; go rest)
             | NONE =>
             case after ("--plt-r5rs=", a) of
               SOME v => (pltR5Ref := v; go rest)
             | NONE =>
             case after ("--plt-r6rs=", a) of
               SOME v => (pltR6Ref := v; go rest)
             | NONE =>
             case after ("--guile=", a) of
               SOME v => (guileRef := v; go rest)
             | NONE =>
             case after ("--chibi=", a) of
               SOME v => (chibiRef := v; go rest)
             | NONE =>
               if String.isPrefix "-" a then
                 raise Usage ("unknown or incomplete option: " ^ a)
               else if !dirRef = "" then
                 (dirRef := S.fromRoot a; go rest)
               else
                 raise Usage ("unexpected extra argument: " ^ a))

      val () = go args
      val anyCat = !confRef orelse !oraclesRef orelse !benchRef
      val doAll = !allRef orelse not anyCat
    in
      {conformance = doAll orelse !confRef,
       oracles = doAll orelse !oraclesRef,
       bench = doAll orelse !benchRef,
       only = !onlyRef,
       listOnly = !listRef,
       dir = !dirRef,
       out = !outRef,
       rscheme = !rschemeRef,
       chez = !chezRef,
       pltR5rs = !pltR5Ref,
       pltR6rs = !pltR6Ref,
       guile = !guileRef,
       chibi = !chibiRef,
       mode = !modeRef,
       modeExplicit = !modeExplicitRef,
       timeout = !timeoutRef,
       help = !helpRef}
    end

  fun wantCase (cfg : config, cat : string, name : string) : bool =
    let
      val catOk =
        case cat of
          "conformance" => #conformance cfg
        | "oracles" => #oracles cfg
        | "bench" => #bench cfg
        | _ => false
      val onlyOk =
        case #only cfg of
          NONE => true
        | SOME target =>
            if List.exists (fn (_, n) => n = target) allCases then name = target
            else String.isSubstring target name
    in
      catOk andalso onlyOk
    end

  fun rschemeCmd (cfg : config, extraArgs : string list) : string list =
    if String.isSuffix ".rbc" (#rscheme cfg) then
      let
        val share = S.fromRoot "share/rscheme"
        val support = S.fromRoot "bin/rscheme.support.layer"
        val evalSup = S.fromRoot "bin/rscheme.eval.layer"
        val snapshot = S.fromRoot "bin/rscheme.layer"
        val base = [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, #rscheme cfg]
        val shareArgs = if S.isDir share then ["--share", share] else []
        val supArgs = if S.isDir support then ["--support", support] else []
        val evalArgs = if S.isDir evalSup then ["--eval-support", evalSup] else []
        val snapArgs = if S.isDir snapshot then ["--snapshot", snapshot] else []
      in
        base @ shareArgs @ supArgs @ evalArgs @ snapArgs @ ["--no-store"] @ extraArgs
      end
    else
      [#rscheme cfg, "--no-store"] @ extraArgs

  datatype verdict =
      VPass of string
    | VFail of string
    | VSkip of string

  datatype ('a, 'b) outcome = OkOut of 'a | ErrOut of 'b

  (* ---- Conformance audit (tests/scm/conformance.tsv, deviations.tsv, readings.md) ---- *)

  val confHeader =
    ["id", "section", "statement", "class", "test", "how", "source", "status", "reading", "deviation", "test_files"]
  val devHeader = ["id", "ground", "pin", "note"]
  val validClasses = ["lex", "syntax", "expand", "core", "dynamic", "arith", "unicode", "io", "library", "record", "ext"]
  val validTests = ["accept", "reject", "run", "none"]
  val validSources = ["hand", "generated", "corpus"]
  val validGrounds = ["wrong", "contradictory", "ambiguous", "conceded by the Standard"]

  fun goodId (id : string) : bool =
    String.size id > 0
    andalso Char.isLower (String.sub (id, 0))
    andalso CharVector.all (fn c => Char.isLower c orelse Char.isDigit c orelse c = #"." orelse c = #"_") id

  fun parseReadings (path : string) : string list =
    let
      fun oneLine line =
        case String.tokens Char.isSpace line of
          "###" :: tag :: _ =>
            if String.size tag >= 3 andalso String.sub (tag, 0) = #"R" andalso String.isSuffix "." tag then
              let val num = String.substring (tag, 1, String.size tag - 2) in
                if CharVector.all Char.isDigit num then SOME ("R" ^ num) else NONE
              end
            else NONE
        | _ => NONE
    in
      List.mapPartial oneLine (splitLinesRaw (S.read path))
    end

  fun runConformanceAudit () : verdict =
    let
      val errors : string list ref = ref []
      fun need (ok : bool, msg : string) : unit =
        if ok then () else errors := msg :: !errors

      val confPath = S.fromRoot "tests/scm/conformance.tsv"
      val devPath = S.fromRoot "tests/scm/deviations.tsv"
      val readPath = S.fromRoot "tests/scm/readings.md"
    in
      if not (S.exists confPath) orelse not (S.exists devPath) orelse not (S.exists readPath) then
        VSkip "tests/scm/conformance.tsv, deviations.tsv, or readings.md not present"
      else
        let
          val readings = parseReadings readPath
          val () = need (not (null readings), "tests/scm/readings.md defines no ### Rn. headings")

          val devLines = splitLinesRaw (S.read devPath)
          val devRows : (string * string * string * string) list ref = ref []
          val () =
            case devLines of
              [] => need (false, "tests/scm/deviations.tsv is empty")
            | hdr :: body =>
                let
                  val () = need (String.fields (fn c => c = #"\t") hdr = devHeader,
                                 "tests/scm/deviations.tsv header mismatch")
                  fun checkDev (idx, line) =
                    if line = "" then ()
                    else
                      case String.fields (fn c => c = #"\t") line of
                        [id, ground, pin, note] =>
                          (need (goodId id, "deviations.tsv line " ^ Int.toString idx ^ ": bad id " ^ id);
                           need (member (ground, validGrounds),
                                 "deviations.tsv line " ^ Int.toString idx ^ ": invalid ground " ^ ground);
                           need (pin <> "" andalso S.exists (S.fromRoot pin),
                                 "deviations.tsv line " ^ Int.toString idx ^ ": missing pin " ^ pin);
                           need (note <> "", "deviations.tsv line " ^ Int.toString idx ^ ": empty note");
                           devRows := (id, ground, pin, note) :: !devRows)
                      | _ => need (false, "deviations.tsv line " ^ Int.toString idx ^ ": expected 4 columns")
                  fun walk (_, []) = ()
                    | walk (i, l :: ls) = (checkDev (i, l); walk (i + 1, ls))
                in
                  walk (2, body)
                end

          val confLines = splitLinesRaw (S.read confPath)
          val seenIds : string list ref = ref []
          val usedReadings : string list ref = ref []
          val supportedCount = ref 0
          val deferredCount = ref 0
          val rowDevIds : string list ref = ref []

          val () =
            case confLines of
              [] => need (false, "tests/scm/conformance.tsv is empty")
            | hdr :: body =>
                let
                  val () = need (String.fields (fn c => c = #"\t") hdr = confHeader,
                                 "tests/scm/conformance.tsv header mismatch")
                  val () = need (List.length body >= 150,
                                 "tests/scm/conformance.tsv has only " ^ Int.toString (List.length body) ^ " rows")
                  fun checkRow (idx, line) =
                    let
                      val loc = "conformance.tsv line " ^ Int.toString idx
                      val cols = String.fields (fn c => c = #"\t") line
                    in
                      case cols of
                        [id, sec, stmt, cls, testk, how, src, status, reading, dev, testFiles] =>
                          (need (goodId id, loc ^ ": bad id '" ^ id ^ "'");
                           need (not (member (id, !seenIds)), loc ^ ": duplicate id " ^ id);
                           seenIds := id :: !seenIds;
                           need (sec <> "", loc ^ " (" ^ id ^ "): empty section");
                           need (stmt <> "", loc ^ " (" ^ id ^ "): empty statement");
                           need (member (cls, validClasses), loc ^ " (" ^ id ^ "): invalid class " ^ cls);
                           need (member (testk, validTests), loc ^ " (" ^ id ^ "): invalid test kind " ^ testk);
                           need (how <> "", loc ^ " (" ^ id ^ "): empty how");
                           need (member (src, validSources), loc ^ " (" ^ id ^ "): invalid source " ^ src);
                           if status = "Supported" then supportedCount := !supportedCount + 1
                           else if status = "Deferred" then deferredCount := !deferredCount + 1
                           else need (false, loc ^ " (" ^ id ^ "): invalid or Planned status " ^ status);
                           List.app (fn r =>
                             (need (member (r, readings), loc ^ " (" ^ id ^ "): unknown reading " ^ r);
                              if member (r, !usedReadings) then () else usedReadings := r :: !usedReadings))
                             (String.tokens Char.isSpace reading);
                           if dev <> "" then
                             (rowDevIds := id :: !rowDevIds;
                              need (List.exists (fn (did, _, _, _) => did = id) (!devRows),
                                    loc ^ " (" ^ id ^ "): deviation not listed in deviations.tsv"))
                           else ();
                           let val fileToks = String.tokens Char.isSpace testFiles in
                             if status = "Supported" andalso testk <> "none" then
                               need (not (null fileToks), loc ^ " (" ^ id ^ "): Supported row has empty test_files")
                             else ();
                             List.app (fn p =>
                               need (S.exists (S.fromRoot p), loc ^ " (" ^ id ^ "): missing test file " ^ p))
                               fileToks
                           end)
                      | _ =>
                          need (false, loc ^ ": expected " ^ Int.toString (List.length confHeader)
                                ^ " columns, got " ^ Int.toString (List.length cols))
                    end
                  fun walk (_, []) = ()
                    | walk (i, l :: ls) = (checkRow (i, l); walk (i + 1, ls))
                in
                  walk (2, body)
                end

          val () =
            List.app (fn (did, _, _, _) =>
              (need (member (did, !seenIds), "deviations.tsv id " ^ did ^ " not in conformance.tsv");
               need (member (did, !rowDevIds), "deviations.tsv id " ^ did ^ " lacks deviation column in conformance.tsv")))
              (!devRows)

          val () =
            List.app (fn r =>
              need (member (r, !usedReadings), "tests/scm/readings.md heading " ^ r ^ " is not referenced by conformance.tsv"))
              readings
        in
          case List.rev (!errors) of
            [] =>
              VPass (Int.toString (List.length (!seenIds)) ^ " rows (Supported="
                     ^ Int.toString (!supportedCount) ^ ", Deferred=" ^ Int.toString (!deferredCount)
                     ^ "), " ^ Int.toString (List.length readings) ^ " readings, "
                     ^ Int.toString (List.length (!devRows)) ^ " deviations")
          | err :: _ => VFail err
        end
    end

  (* ---- Running Scheme files under ScmInterp and compiled runevm ---- *)

  fun runSchemeProg (cfg : config, workDir : string, tag : string, flags : string list,
                     relOrAbs : string, useRootCwd : bool, requirePass : bool)
      : (string, string) outcome =
    let
      val srcAbs = S.fromRoot relOrAbs
    in
      if not (S.exists srcAbs) then ErrOut ("missing source " ^ relOrAbs)
      else
        let
          val runDir = if useRootCwd then NONE else SOME (workDir ^ "/run_" ^ tag)
          val () = case runDir of SOME d => S.mkdirs d | NONE => ()

          val interpOpt =
            if #mode cfg = "interp" orelse #mode cfg = "both" then
              SOME (execTool (workDir, tag ^ "_interp", runDir, rschemeCmd (cfg, flags @ [srcAbs]), #timeout cfg))
            else NONE

          val compOpt =
            if #mode cfg = "compiled" orelse #mode cfg = "both" then
              let
                val rbc = workDir ^ "/" ^ tag ^ ".rbc"
                val cRes = execTool (workDir, tag ^ "_compile", NONE,
                                     rschemeCmd (cfg, flags @ ["-O2", srcAbs, "-o", rbc]), #timeout cfg)
              in
                if #status cRes = 124 then
                  SOME {status = 124, stdout = "", stderr = "__COMPILE_TIMEOUT__"}
                else if #status cRes <> 0 then
                  SOME {status = #status cRes, stdout = "",
                        stderr = "compile failed: " ^ S.firstNonEmpty (workDir ^ "/" ^ tag ^ "_compile.stderr")}
                else
                  SOME (execTool (workDir, tag ^ "_vm", runDir,
                                  [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, rbc], #timeout cfg))
              end
            else NONE

          fun checkRes (lbl, res : {status : int, stdout : string, stderr : string}) : string option =
            if #status res = 124 then
              if #stderr res = "__COMPILE_TIMEOUT__" then
                SOME ("rscheme compile timed out (" ^ Int.toString (#timeout cfg) ^ "s)")
              else
                SOME (lbl ^ " timed out (" ^ Int.toString (#timeout cfg) ^ "s)")
            else if #status res <> 0 then SOME (lbl ^ " exited " ^ Int.toString (#status res) ^ ": " ^ trim (#stderr res))
            else
              let
                val failLs = List.filter (fn l => String.isPrefix "FAIL" l) (S.lines (#stdout res))
              in
                if not (null failLs) then SOME (lbl ^ " reported: " ^ hd failLs)
                else if requirePass andalso not (List.exists (fn l => String.isPrefix "PASS" l) (S.lines (#stdout res))) then
                  SOME (lbl ^ " missing PASS line")
                else NONE
              end
        in
          case (interpOpt, compOpt) of
            (SOME ir, SOME cr) =>
              (case checkRes ("ScmInterp", ir) of
                 SOME e => ErrOut e
               | NONE =>
                   (case checkRes ("runevm", cr) of
                      SOME e => ErrOut e
                    | NONE =>
                        if #stdout ir <> #stdout cr then
                          ErrOut ("ScmInterp and runevm outputs differ on " ^ relOrAbs)
                        else OkOut (#stdout ir)))
          | (SOME ir, NONE) =>
              (case checkRes ("ScmInterp", ir) of SOME e => ErrOut e | NONE => OkOut (#stdout ir))
          | (NONE, SOME cr) =>
              (case checkRes ("runevm", cr) of SOME e => ErrOut e | NONE => OkOut (#stdout cr))
          | (NONE, NONE) => ErrOut "no execution mode selected"
        end
    end

  fun runSuiteBatch (cfg : config, suiteTag : string, requirePass : bool,
                     items : (string * string list * string * bool) list) : verdict =
    let
      val workDir = #out cfg ^ "/" ^ suiteTag
      val () = S.rmTree workDir
      val () = S.mkdirs workDir
      val missing = List.filter (fn (_, _, path, _) => not (S.exists (S.fromRoot path))) items
    in
      if not (null missing) then
        VSkip ("corpus files not present (e.g. " ^ #3 (hd missing) ^ ")")
      else
        let
          fun one (tag, flags, path, rootCwd) =
            case runSchemeProg (cfg, workDir, tag, flags, path, rootCwd, requirePass) of
              OkOut _ => NONE
            | ErrOut err => SOME (tag ^ ": " ^ err)
          val errs = List.mapPartial one items
        in
          case errs of
            [] => (S.rmTree workDir;
                   VPass (Int.toString (List.length items) ^ " programs, mode=" ^ #mode cfg))
          | e :: _ => VFail e
        end
    end

  (* ---- External --dir corpus discovery ---- *)

  fun discoverSchemeFiles (dir : string) : (string * string) list =
    if not (S.isDir dir) then
      if S.exists dir andalso String.isSuffix ".scm" dir then
        [(OS.Path.file dir, dir)]
      else []
    else
      let
        fun ignored name =
          String.isPrefix "." name orelse name = "MLB" orelse name = "__pycache__" orelse name = "reject"
        fun walk (base, relPrefix) =
          let
            val names = S.sort (S.entries base)
            fun one name =
              if ignored name then []
              else
                let
                  val full = base ^ "/" ^ name
                  val rel = if relPrefix = "" then name else relPrefix ^ "/" ^ name
                in
                  if S.isDir full then walk (full, rel)
                  else if String.isSuffix ".scm" name then [(rel, full)]
                  else []
                end
          in
            List.concat (List.map one names)
          end
      in
        walk (dir, "")
      end

  fun runExternalCorpus (cfg : config) : verdict =
    if #dir cfg = "" then
      VSkip "no --dir DIR specified"
    else if not (S.exists (#dir cfg)) then
      VSkip ("corpus path not present: " ^ #dir cfg)
    else
      let
        val files = discoverSchemeFiles (#dir cfg)
      in
        if null files then
          VSkip ("no .scm files under " ^ #dir cfg)
        else
          let
            val workDir = #out cfg ^ "/external_corpus"
            val () = S.rmTree workDir
            val () = S.mkdirs workDir
            val ran = ref 0
            fun one (rel, full) =
              let
                val tag = String.translate (fn c => if Char.isAlphaNum c orelse c = #"_" orelse c = #"-" then String.str c else "_") rel
                val expFile =
                  if String.isSuffix ".scm" full then String.substring (full, 0, String.size full - 4) ^ ".expected"
                  else full ^ ".expected"
                val flags =
                  if String.isSubstring "r6rs" rel then ["--language=r6rs"]
                  else if String.isSubstring "r5rs" rel then ["--language=r5rs"]
                  else if String.isSubstring "r4rs" rel then ["--language=r4rs"]
                  else if String.isSubstring "ieee" rel then ["--language=ieee"]
                  else ["--language=r7rs-small"]
              in
                case runSchemeProg (cfg, workDir, tag, flags, full, false, false) of
                  ErrOut err => SOME (rel ^ ": " ^ err)
                | OkOut got =>
                    (ran := !ran + 1;
                     if S.exists expFile then
                       let val exp = S.read expFile in
                         if got = exp then NONE else SOME (rel ^ ": output differs from " ^ expFile)
                       end
                     else NONE)
              end
            val errs = List.mapPartial one files
          in
            case errs of
              [] => (S.rmTree workDir; VPass (Int.toString (!ran) ^ " files from " ^ #dir cfg))
            | e :: _ => VFail e
          end
      end

  (* ---- Differential oracle checks ---- *)

  fun runR5rsDiff (cfg : config, pltR5 : string, guile : string, chez : string) : verdict =
    let
      val relPath = "tests/scm/r5rs/diff_legacy.scm"
      val absPath = S.fromRoot relPath
    in
      if not (S.exists absPath) then VSkip ("missing " ^ relPath)
      else
        let
          val workDir = #out cfg ^ "/oracle_r5rs"
          val () = S.rmTree workDir
          val () = S.mkdirs workDir
        in
          case runSchemeProg (cfg, workDir, "rscheme", ["--language=r5rs"], relPath, false, false) of
            ErrOut err => VFail err
          | OkOut rsOut =>
              let
                val used : string list ref = ref []
                val skipped : string list ref = ref []
                val errOpt : string option ref = ref NONE

                fun scmStr (s : string) : string =
                  "\"" ^ String.translate (fn #"\\" => "\\\\" | #"\"" => "\\\"" | c => String.str c) s ^ "\""

                val () =
                  if pltR5 = "" then skipped := "plt-r5rs" :: !skipped
                  else
                    let val r = execTool (workDir, "plt_r5rs", NONE, [pltR5, absPath], #timeout cfg) in
                      if #status r <> 0 then errOpt := SOME ("plt-r5rs exited " ^ Int.toString (#status r) ^ ": " ^ trim (#stderr r))
                      else if #stdout r <> rsOut then errOpt := SOME "output differs from plt-r5rs"
                      else used := "plt-r5rs" :: !used
                    end

                val () =
                  if Option.isSome (!errOpt) then ()
                  else if guile = "" then skipped := "guile" :: !skipped
                  else
                    let
                      val r = execTool (workDir, "guile", NONE,
                                        [guile, "--no-auto-compile", "-q", "-c",
                                         "(use-modules (ice-9 r5rs)) (read-enable (quote case-insensitive)) (load " ^ scmStr absPath ^ ")"],
                                        #timeout cfg)
                    in
                      if #status r <> 0 then errOpt := SOME ("guile exited " ^ Int.toString (#status r) ^ ": " ^ trim (#stderr r))
                      else if #stdout r <> rsOut then errOpt := SOME "output differs from guile"
                      else used := "guile" :: !used
                    end

                val () =
                  if Option.isSome (!errOpt) then ()
                  else if chez = "" then skipped := "chezscheme" :: !skipped
                  else
                    let
                      val chezIn = workDir ^ "/chez.in"
                      val () = S.write (chezIn, "(case-sensitive #f) (load " ^ scmStr absPath ^ ")\n")
                      val outF = workDir ^ "/chez.stdout"
                      val errF = workDir ^ "/chez.stderr"
                      val code = S.execEnv cleanEnv
                        {cmd = [chez, "-q"], dir = NONE, stdin = chezIn, stdout = outF, stderr = errF, timeout = #timeout cfg}
                      val out = S.read outF
                    in
                      if code <> 0 then errOpt := SOME ("chezscheme exited " ^ Int.toString code ^ ": " ^ trim (S.read errF))
                      else if out <> rsOut then errOpt := SOME "output differs from chezscheme"
                      else used := "chezscheme" :: !used
                    end
              in
                case !errOpt of
                  SOME e => VFail e
                | NONE =>
                    if null (!used) then VSkip "no R5RS oracles installed (plt-r5rs, guile, chezscheme)"
                    else (S.rmTree workDir;
                          VPass ("mode=" ^ #mode cfg ^ ", oracles=" ^ String.concatWith "+" (List.rev (!used))
                                 ^ (if null (!skipped) then "" else ", absent=" ^ String.concatWith "," (List.rev (!skipped)))))
              end
        end
    end

  fun runSingleOracleDiff (cfg : config, tag : string, flags : string list, relPath : string,
                           oracleName : string, oracleBin : string, oracleCmd : string -> string list) : verdict =
    let
      val absPath = S.fromRoot relPath
    in
      if not (S.exists absPath) then VSkip ("missing " ^ relPath)
      else if oracleBin = "" then VSkip (oracleName ^ " not installed")
      else
        let
          val workDir = #out cfg ^ "/" ^ tag
          val () = S.rmTree workDir
          val () = S.mkdirs workDir
        in
          case runSchemeProg (cfg, workDir, "rscheme", flags, relPath, false, false) of
            ErrOut err => VFail err
          | OkOut rsOut =>
              let
                val oDir = workDir ^ "/run_oracle"
                val () = S.mkdirs oDir
                val r = execTool (workDir, "oracle", SOME oDir, oracleCmd absPath, #timeout cfg)
              in
                if #status r <> 0 then
                  VFail (oracleName ^ " exited " ^ Int.toString (#status r) ^ ": " ^ trim (#stderr r))
                else if #stdout r <> rsOut then
                  VFail ("output differs from " ^ oracleName)
                else
                  (S.rmTree workDir; VPass ("mode=" ^ #mode cfg ^ ", oracle=" ^ oracleName))
              end
        end
    end

  fun runR6rsDiff (cfg : config, chez : string, pltR6 : string, guile : string) : verdict =
    let
      val relPath = "tests/scm/r6rs/diff_r6rs.scm"
      val absPath = S.fromRoot relPath
    in
      if not (S.exists absPath) then VSkip ("missing " ^ relPath)
      else
        let
          val workDir = #out cfg ^ "/oracle_r6rs"
          val () = S.rmTree workDir
          val () = S.mkdirs workDir
        in
          case runSchemeProg (cfg, workDir, "rscheme", ["--language=r6rs"], relPath, false, false) of
            ErrOut err => VFail err
          | OkOut rsOut =>
              let
                val used : string list ref = ref []
                val skipped : string list ref = ref []
                val errOpt : string option ref = ref NONE
                fun checkOne (name, bin, cmdFn) =
                  if Option.isSome (!errOpt) then ()
                  else if bin = "" then skipped := name :: !skipped
                  else
                    let
                      val oDir = workDir ^ "/run_" ^ name
                      val () = S.mkdirs oDir
                      val r = execTool (workDir, name, SOME oDir, cmdFn absPath, #timeout cfg)
                    in
                      if #status r <> 0 then errOpt := SOME (name ^ " exited " ^ Int.toString (#status r) ^ ": " ^ trim (#stderr r))
                      else if #stdout r <> rsOut then errOpt := SOME ("output differs from " ^ name)
                      else used := name :: !used
                    end
              in
                checkOne ("chezscheme", chez, fn p => [chez, "--program", p]);
                checkOne ("plt-r6rs", pltR6, fn p => [pltR6, p]);
                checkOne ("guile", guile, fn p => [guile, "--no-auto-compile", "-q", "--r6rs", p]);
                case !errOpt of
                  SOME e => VFail e
                | NONE =>
                    if null (!used) then VSkip "no R6RS oracles installed (chezscheme, plt-r6rs, guile)"
                    else (S.rmTree workDir;
                          VPass ("mode=" ^ #mode cfg ^ ", oracles=" ^ String.concatWith "+" (List.rev (!used))
                                 ^ (if null (!skipped) then "" else ", absent=" ^ String.concatWith "," (List.rev (!skipped)))))
              end
        end
    end

  (* ---- Benchmark checks ---- *)

  fun benchConfig (cfg : config) : config =
    if #modeExplicit cfg then cfg
    else {
      conformance = #conformance cfg,
      oracles = #oracles cfg,
      bench = #bench cfg,
      only = #only cfg,
      listOnly = #listOnly cfg,
      dir = #dir cfg,
      out = #out cfg,
      rscheme = #rscheme cfg,
      chez = #chez cfg,
      pltR5rs = #pltR5rs cfg,
      pltR6rs = #pltR6rs cfg,
      guile = #guile cfg,
      chibi = #chibi cfg,
      mode = "compiled",
      modeExplicit = false,
      timeout = #timeout cfg,
      help = #help cfg
    }

  fun runBenchRefScheme (cfg0 : config, chez : string, pltR6 : string, guile : string) : verdict =
    let
      val cfg = benchConfig cfg0
      val relPath = "tests/scm/experiments/ref_scheme.scm"
      val absPath = S.fromRoot relPath
    in
      if not (S.exists absPath) then VSkip ("missing " ^ relPath)
      else
        let
          val workDir = #out cfg ^ "/bench_ref"
          val () = S.rmTree workDir
          val () = S.mkdirs workDir
        in
          case runSchemeProg (cfg, workDir, "rscheme", ["--language=r6rs"], relPath, false, false) of
            ErrOut err => VFail err
          | OkOut rsOut =>
              if not (String.isSubstring "checksum=5792180" rsOut) then
                VFail ("unexpected checksum output: " ^ trim rsOut)
              else
                let
                  val used : string list ref = ref []
                  val errOpt : string option ref = ref NONE
                  fun checkOracle (name, bin, cmd) =
                    if Option.isSome (!errOpt) orelse bin = "" then ()
                    else
                      let val r = execTool (workDir, name, NONE, cmd, #timeout cfg) in
                        if #status r <> 0 then errOpt := SOME (name ^ " exited " ^ Int.toString (#status r))
                        else if not (String.isSubstring "checksum=5792180" (#stdout r)) then
                          errOpt := SOME (name ^ " checksum mismatch")
                        else used := name :: !used
                      end
                in
                  checkOracle ("chezscheme", chez, [chez, "--program", absPath]);
                  checkOracle ("plt-r6rs", pltR6, [pltR6, absPath]);
                  checkOracle ("guile", guile, [guile, "--no-auto-compile", "-q", "--r6rs", absPath]);
                  case !errOpt of
                    SOME e => VFail e
                  | NONE =>
                      (S.rmTree workDir;
                       VPass ("checksum=5792180, mode=" ^ #mode cfg
                              ^ (if null (!used) then "" else ", oracles=" ^ String.concatWith "+" (List.rev (!used)))))
                end
        end
    end

  fun runBenchR7rsBenchmarks (cfg0 : config) : verdict =
    let
      val cfg = benchConfig cfg0
      val benchDir = S.fromRoot "tests/scm/experiments/r7rs_benchmarks"
    in
      if not (S.isDir benchDir) then
        VSkip "tests/scm/experiments/r7rs_benchmarks not present"
      else
        let
          val files = discoverSchemeFiles benchDir
        in
          if null files then
            VSkip "no .scm benchmark files under tests/scm/experiments/r7rs_benchmarks"
          else
            let
              val workDir = #out cfg ^ "/bench_r7rs"
              val () = S.rmTree workDir
              val () = S.mkdirs workDir
              val ran = ref 0
              fun one (rel, full) =
                let
                  val tag = String.translate (fn c => if Char.isAlphaNum c orelse c = #"_" orelse c = #"-" then String.str c else "_") rel
                  val expFile = String.substring (full, 0, String.size full - 4) ^ ".expected"
                in
                  case runSchemeProg (cfg, workDir, tag, ["--language=r7rs-small"], full, false, false) of
                    ErrOut err => SOME (rel ^ ": " ^ err)
                  | OkOut got =>
                      (ran := !ran + 1;
                       if S.exists expFile then
                         if got = S.read expFile then NONE else SOME (rel ^ ": output differs from " ^ expFile)
                       else NONE)
                end
              val errs = List.mapPartial one files
            in
              case errs of
                [] => (S.rmTree workDir; VPass (Int.toString (!ran) ^ " benchmarks, mode=" ^ #mode cfg))
              | e :: _ => VFail e
            end
        end
    end

  fun main (args : string list) : unit =
    let
      val cfg = parseArgs args
    in
      if #help cfg then
        S.say usageText
      else if #listOnly cfg then
        List.app (fn (cat, name) => S.say (name ^ " (" ^ cat ^ ")\n")) allCases
      else
        let
          val () = if S.exists (#rscheme cfg) then () else raise Usage ("rscheme not found: " ^ #rscheme cfg)
          val () = S.mkdirs (#out cfg)

          val chezBin = probeBinary (#chez cfg, ["chezscheme", "/usr/bin/chezscheme"])
          val pltR5Bin = probeBinary (#pltR5rs cfg, ["plt-r5rs", "/usr/bin/plt-r5rs"])
          val pltR6Bin = probeBinary (#pltR6rs cfg, ["plt-r6rs", "/usr/bin/plt-r6rs"])
          val guileBin = probeBinary (#guile cfg, ["guile", "/usr/bin/guile"])
          val chibiBin = probeBinary (#chibi cfg, ["chibi-scheme", "/usr/bin/chibi-scheme"])

          val passCount = ref 0
          val failCount = ref 0
          val skipCount = ref 0

          fun runOne (cat : string, name : string, f : unit -> verdict) : unit =
            if not (wantCase (cfg, cat, name)) then ()
            else
              case f () of
                VPass detail =>
                  (passCount := !passCount + 1;
                   S.say ("PASS scmconf [" ^ name ^ "]: " ^ detail ^ "\n"))
              | VFail reason =>
                  (failCount := !failCount + 1;
                   S.say ("FAIL scmconf [" ^ name ^ "]: " ^ reason ^ "\n"))
              | VSkip reason =>
                  (skipCount := !skipCount + 1;
                   S.say ("SKIP scmconf [" ^ name ^ "]: " ^ reason ^ "\n"))

          val () = runOne ("conformance", "conformance-audit", runConformanceAudit)
          val () = runOne ("conformance", "ieee-suite", fn () =>
            runSuiteBatch (cfg, "ieee", true,
              [("core_forms", ["--language=ieee"], "tests/scm/ieee/core_forms.scm", false),
               ("data_types", ["--language=ieee"], "tests/scm/ieee/data_types.scm", false),
               ("numeric_tower", ["--language=ieee"], "tests/scm/ieee/numeric_tower.scm", false),
               ("io_and_syntax", ["--language=ieee"], "tests/scm/ieee/io_and_syntax.scm", false)]))
          val () = runOne ("conformance", "r4rs-suite", fn () =>
            runSuiteBatch (cfg, "r4rs", true,
              [("core_and_data", ["--language=r4rs"], "tests/scm/r4rs/core_and_data.scm", false),
               ("macros_ext", ["--language=r4rs", "--ext=r4rs-macros"], "tests/scm/r4rs/macros_ext.scm", false),
               ("r4rstest", ["--language=r4rs"], "tests/scm/r4rs/r4rstest.scm", false)]))
          val () = runOne ("conformance", "r5rs-suite", fn () =>
            runSuiteBatch (cfg, "r5rs", true,
              [("core_r5rs", ["--language=r5rs"], "tests/scm/r5rs/core_r5rs.scm", false),
               ("macros_r5rs", ["--language=r5rs"], "tests/scm/r5rs/macros_r5rs.scm", false),
               ("control_eval_r5rs", ["--language=r5rs"], "tests/scm/r5rs/control_eval_r5rs.scm", true),
               ("r5rstest", ["--language=r5rs"], "tests/scm/r5rs/r5rstest.scm", false)]))
          val () = runOne ("conformance", "r7rs-suite", fn () =>
            runSuiteBatch (cfg, "r7rs", true,
              [("r7rs_tests", ["--language=r7rs-small"], "tests/scm/r7rs/r7rs_tests.scm", false)]))
          val () = runOne ("conformance", "r6rs-suite", fn () =>
            runSuiteBatch (cfg, "r6rs", true,
              [("plt_larceny_r6rs", ["--language=r6rs", "-I", S.fromRoot "tests/scm/r6rs/plt_larceny_r6rs"],
                "tests/scm/r6rs/plt_larceny_r6rs/main.scm", false)]))
          val () = runOne ("conformance", "srfi-suite", fn () =>
            runSuiteBatch (cfg, "srfi", false,
              [("srfi_r7rs", ["--language=r7rs-small", "--ext=srfi"], "tests/scm/srfi/srfi_all_r7rs.scm", false),
               ("srfi_r6rs", ["--language=r6rs", "--ext=srfi"], "tests/scm/srfi/srfi_all_r6rs.scm", false)]))
          val () = runOne ("conformance", "external-corpus", fn () => runExternalCorpus cfg)

          val () = runOne ("oracles", "oracle-r5rs-diff", fn () =>
            runR5rsDiff (cfg, pltR5Bin, guileBin, chezBin))
          val () = runOne ("oracles", "oracle-r7rs-guile", fn () =>
            runSingleOracleDiff (cfg, "oracle_r7rs_guile", ["--language=r7rs-small"],
              "tests/scm/r7rs/diff_r7rs.scm", "guile --r7rs", guileBin,
              fn p => [guileBin, "--no-auto-compile", "-q", "--r7rs", p]))
          val () = runOne ("oracles", "oracle-r7rs-chibi", fn () =>
            runSingleOracleDiff (cfg, "oracle_r7rs_chibi", ["--language=r7rs-small"],
              "tests/scm/r7rs/diff_r7rs.scm", "chibi-scheme", chibiBin,
              fn p => [chibiBin, p]))
          val () = runOne ("oracles", "oracle-r6rs-diff", fn () =>
            runR6rsDiff (cfg, chezBin, pltR6Bin, guileBin))
          val () = runOne ("oracles", "oracle-srfi-guile", fn () =>
            runSingleOracleDiff (cfg, "oracle_srfi_guile", ["--language=r7rs-small", "--ext=srfi"],
              "tests/scm/srfi/srfi_diff_guile.scm", "guile --r7rs", guileBin,
              fn p => [guileBin, "--no-auto-compile", "-q", "--r7rs", p]))
          val () = runOne ("oracles", "oracle-srfi-chibi", fn () =>
            runSingleOracleDiff (cfg, "oracle_srfi_chibi", ["--language=r7rs-small", "--ext=srfi"],
              "tests/scm/srfi/srfi_diff_chibi.scm", "chibi-scheme", chibiBin,
              fn p => [chibiBin, p]))

          val () = runOne ("bench", "bench-ref-scheme", fn () =>
            runBenchRefScheme (cfg, chezBin, pltR6Bin, guileBin))
          val () = runOne ("bench", "bench-r7rs-benchmarks", fn () =>
            runBenchR7rsBenchmarks cfg)

          val total = !passCount + !failCount + !skipCount
          val () =
            if total = 0 then
              raise Usage "no scmconf cases matched selection"
            else ()
          val status = if !failCount = 0 then "PASS" else "FAIL"
        in
          S.say ("SUMMARY scmconf: " ^ Int.toString (!passCount) ^ " pass, "
                 ^ Int.toString (!failCount) ^ " fail, "
                 ^ Int.toString (!skipCount) ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          S.say (status ^ " scmconf: " ^ Int.toString (!passCount) ^ " pass, "
                 ^ Int.toString (!failCount) ^ " fail, "
                 ^ Int.toString (!skipCount) ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if !failCount > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
