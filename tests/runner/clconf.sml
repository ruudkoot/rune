(* Tier 5 external ANSI Common Lisp conformance, differential oracle, and
   benchmark runner (`bin/rune-external clconf`; docs/plans/language/lisp.md,
   M33; docs/rlisp.md).

   Supports:
     --conformance      validate tests/cl/conformance.tsv/deviations.tsv/
                        readings.md (--strict), run ANSI/CLOS/MOP/ext suites,
                        and run Paul Dietz's ansi-test corpus (--dir DIR,
                        defaulting to corpus/ansi-test or $RUNE_CL_ANSI_TEST)
     --oracles          run live differential comparisons against sbcl, clisp
                        (-ansi), and optional ecl (skipping cleanly when absent)
     --bench            run Gabriel Common Lisp benchmark suite when present
                        under tests/cl/experiments/ (skipping cleanly if absent)
     --all              run all categories (default when none selected)
     --only=NAME        run only cases matching NAME

   Every VM invocation enforces --heap-limit 536870912 and an explicit timeout,
   with RLISP_STORE="" cleared in child environments. *)
structure ClConf =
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
    rlisp : string,
    sbcl : string,
    clisp : string,
    ecl : string,
    mode : string,
    modeExplicit : bool,
    timeout : int,
    timeoutExplicit : bool,
    jobs : int,
    help : bool
  }

  val usageText =
    String.concatWith "\n"
      ["usage: rune-external clconf [OPTIONS] [DIR]",
       "",
       "External Common Lisp conformance, differential oracle, and benchmark runner (Tier 5).",
       "",
       "Selection:",
       "  --conformance             run conformance table audit, CL suites, and ansi-test",
       "  --oracles                 run live differential checks against installed CLs",
       "  --bench                   run Gabriel Common Lisp benchmark suite when present",
       "  --all                     run all categories (default)",
       "  --only=NAME               run only matching case(s)",
       "  --list                    list available case names and exit",
       "",
       "Options:",
       "  --dir DIR                 Dietz ansi-test directory or external Lisp corpus",
       "                            (default: $RUNE_CL_ANSI_TEST or corpus/ansi-test)",
       "  --out DIR                 scratch/output directory (default: tests/out/clconf)",
       "  --rlisp PATH              rlisp wrapper or .rbc (default: bin/rlisp)",
       "  --mode NAME               interp | compiled | both (default: both; compiled for ansi-test/bench)",
       "  --timeout N               per-run timeout in seconds (default: 300; 1200 for ansi-test shards)",
       "  --jobs N                  parallel worker count for sharded ansi-test (default: auto up to 12)",
       "  --sbcl PATH               SBCL executable override",
       "  --clisp PATH              GNU CLISP executable override",
       "  --ecl PATH                ECL executable override",
       "  -h, --help                print this help and exit",
       ""]

  val allCases : (string * string) list = [
    ("conformance", "conformance-audit"),
    ("conformance", "ansi-suite"),
    ("conformance", "clos-suite"),
    ("conformance", "mop-suite"),
    ("conformance", "ext-suite"),
    ("conformance", "ansi-test"),
    ("oracles", "oracle-ansi-diff"),
    ("oracles", "oracle-clos-diff"),
    ("oracles", "oracle-mop-diff"),
    ("oracles", "oracle-ext-diff"),
    ("oracles", "oracle-ecl-diff"),
    ("bench", "bench-gabriel")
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
    S.setEnv ("RLISP_STORE", "") (S.unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e)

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

  fun defaultCorpusDir () : string =
    case OS.Process.getEnv "RUNE_CL_ANSI_TEST" of
      SOME v => if trim v <> "" then S.fromRoot (trim v) else S.fromRoot "corpus/ansi-test"
    | NONE => S.fromRoot "corpus/ansi-test"

  fun defaultJobs () : int =
    let
      val cpuInfo = S.read "/proc/cpuinfo"
      val cpus = List.length (List.filter (String.isPrefix "processor") (S.lines cpuInfo))
    in
      if cpus <= 0 then 8
      else if cpus <= 2 then cpus
      else Int.min (12, cpus - 2)
    end

  fun parseArgs (args : string list) : config =
    let
      val confRef = ref false
      val oraclesRef = ref false
      val benchRef = ref false
      val allRef = ref false
      val onlyRef : string option ref = ref NONE
      val listRef = ref false
      val dirRef = ref (defaultCorpusDir ())
      val dirSetRef = ref false
      val outRef = ref (S.fromRoot "tests/out/clconf")
      val rlispRef = ref (S.fromRoot "bin/rlisp")
      val sbclRef = ref ""
      val clispRef = ref ""
      val eclRef = ref ""
      val modeRef = ref "both"
      val modeExplicitRef = ref false
      val timeoutRef = ref 300
      val timeoutExplicitRef = ref false
      val jobsRef = ref (defaultJobs ())
      val helpRef = ref false

      fun checkInt (flag, v) =
        case Int.fromString v of
          SOME n => if n > 0 then n else raise Usage (flag ^ " requires a positive integer")
        | NONE => raise Usage (flag ^ " requires a positive integer, got: " ^ v)

      fun checkMode v =
        if member (v, ["interp", "compiled", "both"]) then v
        else raise Usage ("--mode must be interp, compiled, or both (got: " ^ v ^ ")")

      fun parseDir v =
        let val t = trim v in
          if t = "" then "" else S.fromRoot t
        end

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
        | go ("--dir" :: v :: rest) = (dirRef := parseDir v; dirSetRef := true; go rest)
        | go ["--dir"] = raise Usage "--dir requires a path"
        | go ("--out" :: v :: rest) = (outRef := S.fromRoot v; go rest)
        | go ["--out"] = raise Usage "--out requires a directory"
        | go ("--rlisp" :: v :: rest) = (rlispRef := S.fromRoot v; go rest)
        | go ["--rlisp"] = raise Usage "--rlisp requires a path"
        | go ("--sbcl" :: v :: rest) = (sbclRef := v; go rest)
        | go ["--sbcl"] = raise Usage "--sbcl requires a path"
        | go ("--clisp" :: v :: rest) = (clispRef := v; go rest)
        | go ["--clisp"] = raise Usage "--clisp requires a path"
        | go ("--ecl" :: v :: rest) = (eclRef := v; go rest)
        | go ["--ecl"] = raise Usage "--ecl requires a path"
        | go ("--mode" :: v :: rest) = (modeRef := checkMode v; modeExplicitRef := true; go rest)
        | go ["--mode"] = raise Usage "--mode requires interp, compiled, or both"
        | go ("--timeout" :: v :: rest) = (timeoutRef := checkInt ("--timeout", v); timeoutExplicitRef := true; go rest)
        | go ["--timeout"] = raise Usage "--timeout requires a positive integer"
        | go ("--jobs" :: v :: rest) = (jobsRef := checkInt ("--jobs", v); go rest)
        | go ["--jobs"] = raise Usage "--jobs requires a positive integer"
        | go ("-j" :: v :: rest) = (jobsRef := checkInt ("-j", v); go rest)
        | go ["-j"] = raise Usage "-j requires a positive integer"
        | go (a :: rest) =
            (case after ("--only=", a) of
               SOME v => (if v = "" then raise Usage "--only= requires a non-empty name" else onlyRef := SOME v; go rest)
             | NONE =>
             case after ("--dir=", a) of
               SOME v => (dirRef := parseDir v; dirSetRef := true; go rest)
             | NONE =>
             case after ("--out=", a) of
               SOME v => (outRef := S.fromRoot v; go rest)
             | NONE =>
             case after ("--rlisp=", a) of
               SOME v => (rlispRef := S.fromRoot v; go rest)
             | NONE =>
             case after ("--mode=", a) of
               SOME v => (modeRef := checkMode v; modeExplicitRef := true; go rest)
             | NONE =>
             case after ("--timeout=", a) of
               SOME v => (timeoutRef := checkInt ("--timeout=", v); timeoutExplicitRef := true; go rest)
             | NONE =>
             case after ("--jobs=", a) of
               SOME v => (jobsRef := checkInt ("--jobs=", v); go rest)
             | NONE =>
             case after ("--sbcl=", a) of
               SOME v => (sbclRef := v; go rest)
             | NONE =>
             case after ("--clisp=", a) of
               SOME v => (clispRef := v; go rest)
             | NONE =>
             case after ("--ecl=", a) of
               SOME v => (eclRef := v; go rest)
             | NONE =>
               if String.isPrefix "-" a then
                 raise Usage ("unknown or incomplete option: " ^ a)
               else if not (!dirSetRef) then
                 (dirRef := parseDir a; dirSetRef := true; go rest)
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
       rlisp = !rlispRef,
       sbcl = !sbclRef,
       clisp = !clispRef,
       ecl = !eclRef,
       mode = !modeRef,
       modeExplicit = !modeExplicitRef,
       timeout = !timeoutRef,
       timeoutExplicit = !timeoutExplicitRef,
       jobs = !jobsRef,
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

  fun rlispCmd (cfg : config, extraArgs : string list) : string list =
    if String.isSuffix ".rbc" (#rlisp cfg) then
      let
        val share = S.fromRoot "share/rlisp"
        val support = S.fromRoot "bin/rlisp.support.layer"
        val evalSup = S.fromRoot "bin/rlisp.eval.layer"
        val stdlib = S.fromRoot "bin/rlisp.stdlib.layer"
        val snapshot = S.fromRoot "bin/rlisp.layer"
        val base = [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, #rlisp cfg]
        val shareArgs = if S.isDir share then ["--share", share] else []
        val supArgs = if S.isDir support then ["--support", support] else []
        val evalArgs = if S.isDir evalSup then ["--eval-support", evalSup] else []
        val stdArgs = if S.isDir stdlib then ["--stdlib", stdlib] else []
        val snapArgs = if S.isDir snapshot then ["--snapshot", snapshot] else []
      in
        base @ shareArgs @ supArgs @ evalArgs @ stdArgs @ snapArgs @ ["--no-store"] @ extraArgs
      end
    else
      [#rlisp cfg, "--no-store"] @ extraArgs

  datatype verdict =
      VPass of string
    | VFail of string
    | VSkip of string

  datatype ('a, 'b) outcome = OkOut of 'a | ErrOut of 'b

  (* ---- Strict conformance audit (tests/cl/conformance.tsv, deviations.tsv, readings.md) ---- *)

  val confHeader =
    ["id", "chapter", "symbol_or_clause", "class", "test", "how", "source", "status", "reading", "deviation", "test_files"]
  val devHeader = ["id", "ground", "pin", "note"]
  val validClasses =
    ["lex", "eval", "types", "control", "loop", "clos", "struct", "condition",
     "symbol", "package", "arith", "char", "cons", "array", "string", "seq",
     "hash", "path", "file", "stream", "print", "reader", "sys", "env", "mop", "ext"]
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

      val confPath = S.fromRoot "tests/cl/conformance.tsv"
      val devPath = S.fromRoot "tests/cl/deviations.tsv"
      val readPath = S.fromRoot "tests/cl/readings.md"
    in
      if not (S.exists confPath) orelse not (S.exists devPath) orelse not (S.exists readPath) then
        VSkip "tests/cl/conformance.tsv, deviations.tsv, or readings.md not present"
      else
        let
          val readings = parseReadings readPath
          val () = need (not (null readings), "tests/cl/readings.md defines no ### Rn. headings")

          val devLines = splitLinesRaw (S.read devPath)
          val devRows : (string * string * string * string) list ref = ref []
          val () =
            case devLines of
              [] => need (false, "tests/cl/deviations.tsv is empty")
            | hdr :: body =>
                let
                  val () = need (String.fields (fn c => c = #"\t") hdr = devHeader,
                                 "tests/cl/deviations.tsv header mismatch")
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
          val seenChapters : string list ref = ref []
          val usedReadings : string list ref = ref []
          val symCount = ref 0
          val supportedCount = ref 0
          val deferredCount = ref 0
          val rowDevIds : string list ref = ref []

          val () =
            case confLines of
              [] => need (false, "tests/cl/conformance.tsv is empty")
            | hdr :: body =>
                let
                  val () = need (String.fields (fn c => c = #"\t") hdr = confHeader,
                                 "tests/cl/conformance.tsv header mismatch")
                  fun checkRow (idx, line) =
                    let
                      val loc = "conformance.tsv line " ^ Int.toString idx
                      val cols = String.fields (fn c => c = #"\t") line
                    in
                      case cols of
                        [id, chap, symOrClause, cls, testk, how, src, status, reading, dev, testFiles] =>
                          (need (goodId id, loc ^ ": bad id '" ^ id ^ "'");
                           need (not (member (id, !seenIds)), loc ^ ": duplicate id " ^ id);
                           seenIds := id :: !seenIds;
                           if String.isPrefix "cl.sym." id then symCount := !symCount + 1 else ();
                           need (chap <> "", loc ^ " (" ^ id ^ "): empty chapter");
                           if member (chap, !seenChapters) then () else seenChapters := chap :: !seenChapters;
                           need (symOrClause <> "", loc ^ " (" ^ id ^ "): empty symbol_or_clause");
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
                  fun checkChapters i =
                    if i > 26 then ()
                    else
                      let val c = "CLHS " ^ Int.toString i in
                        need (member (c, !seenChapters), "missing ANSI chapter coverage: " ^ c);
                        checkChapters (i + 1)
                      end
                in
                  walk (2, body);
                  need (!symCount = 978,
                        "expected 978 CL symbol rows (cl.sym.*), got " ^ Int.toString (!symCount));
                  checkChapters 1;
                  List.app (fn pfx =>
                    need (List.exists (fn id => String.isPrefix pfx id) (!seenIds),
                          "missing rows with prefix " ^ pfx))
                    ["mop.", "ext.mop.", "ext.gray.", "ext.pln.", "ext.seq.", "ext.os."]
                end

          val () =
            List.app (fn (did, _, _, _) =>
              (need (member (did, !seenIds), "deviations.tsv id " ^ did ^ " not in conformance.tsv");
               need (member (did, !rowDevIds), "deviations.tsv id " ^ did ^ " lacks deviation column in conformance.tsv")))
              (!devRows)

          val () =
            List.app (fn r =>
              need (member (r, !usedReadings), "tests/cl/readings.md heading " ^ r ^ " is not referenced by conformance.tsv"))
              readings
        in
          case List.rev (!errors) of
            [] =>
              VPass (Int.toString (List.length (!seenIds)) ^ " rows (cl.sym="
                     ^ Int.toString (!symCount) ^ ", Supported="
                     ^ Int.toString (!supportedCount) ^ ", Deferred=" ^ Int.toString (!deferredCount)
                     ^ "), " ^ Int.toString (List.length readings) ^ " readings, "
                     ^ Int.toString (List.length (!devRows)) ^ " deviations")
          | err :: _ => VFail err
        end
    end

  (* ---- Running Common Lisp files under ClInterp and compiled runevm ---- *)

  fun runLispProg (cfg : config, workDir : string, tag : string, flags : string list,
                   relOrAbs : string, cwdOpt : string option, requirePass : bool)
      : (string, string) outcome =
    let
      val srcAbs = S.fromRoot relOrAbs
    in
      if not (S.exists srcAbs) then ErrOut ("missing source " ^ relOrAbs)
      else
        let
          val runDir =
            case cwdOpt of
              SOME d => SOME d
            | NONE =>
                let val d = workDir ^ "/run_" ^ tag in
                  S.mkdirs d;
                  SOME d
                end

          val interpOpt =
            if #mode cfg = "interp" orelse #mode cfg = "both" then
              SOME (execTool (workDir, tag ^ "_interp", runDir, rlispCmd (cfg, flags @ [srcAbs]), #timeout cfg))
            else NONE

          val compOpt =
            if #mode cfg = "compiled" orelse #mode cfg = "both" then
              let
                val rbc = workDir ^ "/" ^ tag ^ ".rbc"
                val cRes = execTool (workDir, tag ^ "_compile", NONE,
                                     rlispCmd (cfg, flags @ ["-O2", srcAbs, "-o", rbc]), #timeout cfg)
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
                SOME ("rlisp compile timed out (" ^ Int.toString (#timeout cfg) ^ "s)")
              else
                SOME (lbl ^ " timed out (" ^ Int.toString (#timeout cfg) ^ "s)")
            else if #status res <> 0 then
              SOME (lbl ^ " exited " ^ Int.toString (#status res) ^ ": " ^ trim (#stderr res))
            else
              let
                val ls = S.lines (#stdout res)
                val failLs = List.filter (fn l => String.isPrefix "FAIL" l) ls
              in
                if not (null failLs) then SOME (lbl ^ " reported: " ^ hd failLs)
                else if requirePass andalso not (List.exists (fn l => String.isPrefix "PASS" l orelse String.isSuffix "_PASS" l) ls) then
                  SOME (lbl ^ " missing PASS line")
                else NONE
              end
        in
          case (interpOpt, compOpt) of
            (SOME ir, SOME cr) =>
              (case checkRes ("ClInterp", ir) of
                 SOME e => ErrOut e
               | NONE =>
                   (case checkRes ("runevm", cr) of
                      SOME e => ErrOut e
                    | NONE =>
                        if #stdout ir <> #stdout cr then
                          ErrOut ("ClInterp and runevm outputs differ on " ^ relOrAbs)
                        else OkOut (#stdout ir)))
          | (SOME ir, NONE) =>
              (case checkRes ("ClInterp", ir) of SOME e => ErrOut e | NONE => OkOut (#stdout ir))
          | (NONE, SOME cr) =>
              (case checkRes ("runevm", cr) of SOME e => ErrOut e | NONE => OkOut (#stdout cr))
          | (NONE, NONE) => ErrOut "no execution mode selected"
        end
    end

  fun runSuiteBatch (cfg : config, suiteTag : string, requirePass : bool,
                     items : (string * string list * string) list) : verdict =
    let
      val workDir = #out cfg ^ "/" ^ suiteTag
      val () = S.rmTree workDir
      val () = S.mkdirs workDir
      val missing = List.filter (fn (_, _, path) => not (S.exists (S.fromRoot path))) items
    in
      if not (null missing) then
        VSkip ("corpus files not present (e.g. " ^ #3 (hd missing) ^ ")")
      else
        let
          fun one (tag, flags, path) =
            case runLispProg (cfg, workDir, tag, flags, path, NONE, requirePass) of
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

  (* ---- Paul Dietz ansi-test & external --dir corpus discovery ---- *)

  fun isLispFile (name : string) : bool =
    String.isSuffix ".lisp" name
    orelse String.isSuffix ".lsp" name
    orelse String.isSuffix ".cl" name

  fun stripLispExt (path : string) : string =
    if String.isSuffix ".lisp" path then String.substring (path, 0, String.size path - 5)
    else if String.isSuffix ".lsp" path then String.substring (path, 0, String.size path - 4)
    else if String.isSuffix ".cl" path then String.substring (path, 0, String.size path - 3)
    else path

  fun discoverLispFiles (dir : string) : (string * string) list =
    if not (S.isDir dir) then
      if S.exists dir andalso isLispFile dir then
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
                  else if isLispFile name then [(rel, full)]
                  else []
                end
          in
            List.concat (List.map one names)
          end
      in
        walk (dir, "")
      end

  fun findSummaryLine (prefix : string, out : string) : string option =
    List.find (fn l => String.isPrefix prefix l) (S.lines out)

  fun parseKvInt (line : string, key : string) : int option =
    let
      val pfx = key ^ "="
      val toks = String.tokens Char.isSpace line
    in
      case List.find (String.isPrefix pfx) toks of
        SOME tok => Int.fromString (String.extract (tok, String.size pfx, NONE))
      | NONE => NONE
    end

  (* Heaviest chapters first so long shards (e.g. printer[9/24]) start at t=0. *)
  val ansiChapterSpecs : (string * int) list = [
    ("printer", 24),
    ("types-and-classes", 8),
    ("numbers", 10),
    ("arrays", 6),
    ("sequences", 8),
    ("cons", 6),
    ("characters", 8),
    ("structures", 4),
    ("data-and-control-flow", 4),
    ("objects", 3),
    ("reader", 4),
    ("strings", 3),
    ("streams", 2),
    ("iteration", 2),
    ("symbols", 2),
    ("conditions", 1),
    ("misc", 2),
    ("packages", 1),
    ("eval-and-compile", 1),
    ("pathnames", 1),
    ("environment", 1),
    ("hash-tables", 1),
    ("files", 1),
    ("system-construction", 1)
  ]

  val ansiShardDriverSrc : string =
    String.concatWith "\n"
      ["(in-package :common-lisp-user)",
       "(defun %read-shard-config ()",
       "  (with-open-file (s \"shard_config.lisp\" :direction :input)",
       "    (read s)))",
       "(handler-case",
       "  (let* ((cfg (%read-shard-config))",
       "         (loads (getf cfg :loads))",
       "         (shard-idx (or (getf cfg :shard-idx) 0))",
       "         (shard-mod (or (getf cfg :shard-mod) 1))",
       "         (disable-notes (getf cfg :disable-notes))",
       "         (expected-failures (getf cfg :expected-failures))",
       "         (precompile-only (getf cfg :precompile-only))",
       "         (t0 (get-internal-real-time)))",
       "    (let ((*default-pathname-defaults* (truename #P\"./\")))",
       "      (load \"gclload1.lsp\")",
       "      (let ((*package* (find-package \"CL-TEST\")))",
       "        (dolist (f loads)",
       "          (load f))))",
       "    (let* ((rt-pkg (find-package \"REGRESSION-TEST\"))",
       "           (cl-test-pkg (find-package \"CL-TEST\"))",
       "           (entries-sym (find-symbol \"*ENTRIES*\" rt-pkg))",
       "           (entries-tail-sym (find-symbol \"*ENTRIES-TAIL*\" rt-pkg))",
       "           (entries-tab-sym (find-symbol \"*ENTRIES-TABLE*\" rt-pkg))",
       "           (name-fn (symbol-function (find-symbol \"NAME\" rt-pkg)))",
       "           (do-tests-fn (symbol-function (find-symbol \"DO-TESTS\" rt-pkg)))",
       "           (disable-note-fn (symbol-function (find-symbol \"DISABLE-NOTE\" rt-pkg)))",
       "           (passed-sym (find-symbol \"*PASSED-TESTS*\" rt-pkg))",
       "           (failed-sym (find-symbol \"*FAILED-TESTS*\" rt-pkg))",
       "           (exp-fail-sym (find-symbol \"*EXPECTED-FAILURES*\" rt-pkg))",
       "           (unexp-sym (find-symbol \"*UNEXPECTED-FAILURES*\" rt-pkg))",
       "           (unexp-succ-sym (find-symbol \"*UNEXPECTED-SUCCESSES*\" rt-pkg))",
       "           (all-entries (cdr (symbol-value entries-sym)))",
       "           (total-loaded (length all-entries))",
       "           (t1 (get-internal-real-time)))",
       "      (format t \"~&SHARD_LOADED count=~D load_ms=~D~%\"",
       "              total-loaded",
       "              (round (* 1000 (- t1 t0)) internal-time-units-per-second))",
       "      (finish-output)",
       "      (if precompile-only",
       "          (progn",
       "            (format t \"PRECOMPILE_DONE total=~D~%\" total-loaded)",
       "            (finish-output))",
       "          (progn",
       "            (dolist (n disable-notes)",
       "              (funcall disable-note-fn n nil))",
       "            (let ((kept nil)",
       "                  (idx 0)",
       "                  (types9-mod nil))",
       "              (dolist (e all-entries)",
       "                (let* ((nm (funcall name-fn e))",
       "                       (nm-str (string nm)))",
       "                  (when (string-equal nm-str \"TYPES.9\")",
       "                    (setq types9-mod (mod idx shard-mod)))",
       "                  (let ((in-mod (if (and types9-mod (string-equal nm-str \"TYPES.9A\"))",
       "                                    (= types9-mod shard-idx)",
       "                                    (= (mod idx shard-mod) shard-idx))))",
       "                    (when in-mod",
       "                      (push e kept))))",
       "                (incf idx))",
       "              (setq kept (nreverse kept))",
       "              (let* ((head (cons nil kept))",
       "                     (tab (make-hash-table :test #'equal))",
       "                     (cur head))",
       "                (loop while (cdr cur) do",
       "                  (setf (gethash (funcall name-fn (cadr cur)) tab) cur)",
       "                  (setq cur (cdr cur)))",
       "                (set entries-sym head)",
       "                (set entries-tail-sym cur)",
       "                (set entries-tab-sym tab))",
       "              (let* ((*default-pathname-defaults* (truename #P\"sandbox/\"))",
       "                     (exp-syms",
       "                       (let ((*package* cl-test-pkg))",
       "                         (mapcar (lambda (s)",
       "                                   (if (keywordp s) s (intern (string s) cl-test-pkg)))",
       "                                 expected-failures)))",
       "                     (ok (progn",
       "                           (set exp-fail-sym exp-syms)",
       "                           (funcall do-tests-fn :exit nil)))",
       "                     (passed (symbol-value passed-sym))",
       "                     (failed (symbol-value failed-sym))",
       "                     (unexp (symbol-value unexp-sym))",
       "                     (unexp-succ (symbol-value unexp-succ-sym))",
       "                     (t2 (get-internal-real-time)))",
       "                (format t \"~&SHARD_SUMMARY ok=~S total=~D passed=~D failed=~D unexpected=~D unexpected_success=~D run_ms=~D~%\"",
       "                        ok (+ (length passed) (length failed))",
       "                        (length passed) (length failed) (length unexp) (length unexp-succ)",
       "                        (round (* 1000 (- t2 t1)) internal-time-units-per-second))",
       "                (finish-output)))))))",
       "  (serious-condition (c)",
       "    (format *error-output* \"~&DRIVER_ERROR: ~S [~A]~%\" c c)",
       "    (finish-output *error-output*)",
       "    (error c)))",
       ""]

  fun stripStaleCorpusArtifacts (dir : string) : unit =
    let
      fun walk p =
        List.app (fn name =>
          let val full = p ^ "/" ^ name in
            if name = ".git" then S.rmTree full
            else if S.isDir full then walk full
            else if String.isSuffix ".rlf" name then
              (OS.FileSys.remove full handle OS.SysErr _ => ())
            else ()
          end) (S.entries p)
    in
      walk dir
    end

  fun exitStatusCode (status : Posix.Process.exit_status) : int =
    case status of
      Posix.Process.W_EXITED => 0
    | Posix.Process.W_EXITSTATUS w => Word8.toInt w
    | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
    | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)

  fun spawnClean {cmd : string list, dir : string option, stdout : string, stderr : string} : int * Time.time =
    let
      val mode = Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
                                        Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth]
      val i = Posix.FileSys.openf ("/dev/null", Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
      val out = Posix.FileSys.creat (stdout, mode)
      val err = Posix.FileSys.creat (stderr, mode)
      fun fdNum fd = SysWord.toInt (Posix.FileSys.fdToWord fd)
      val search = not (CharVector.exists (fn c => c = #"/") (hd cmd))
      val program = if search orelse not (Option.isSome dir) then hd cmd else S.fromRoot (hd cmd)
      val pid =
        (Subprocess.spawn {
           program = program, args = cmd,
           env = SOME (cleanEnv (Posix.ProcEnv.environ ())),
           search = search, dir = dir,
           stdin = SOME (fdNum i), stdout = SOME (fdNum out), stderr = SOME (fdNum err),
           group = true, limits = Subprocess.unlimited
         })
        handle e => (Posix.IO.close i; Posix.IO.close out; Posix.IO.close err; raise e)
      val () = (Posix.IO.close i; Posix.IO.close out; Posix.IO.close err)
    in
      (pid, Runtime.clock ())
    end

  fun runShardedAnsiTest (cfg : config, dir : string, presentChapters : (string * int) list) : verdict =
    let
      val ansiMode = if #modeExplicit cfg then #mode cfg else "compiled"
      val shardTimeout = if #timeoutExplicit cfg then #timeout cfg else Int.max (#timeout cfg, 1200)
      val maxJobs = #jobs cfg
      val workDir = #out cfg ^ "/ansi_test"
      val () = S.rmTree workDir
      val () = S.mkdirs workDir
      val driverSrcPath = workDir ^ "/shard_driver.lisp"
      val driverRbcPath = workDir ^ "/shard_driver.rbc"
      val baseCore = workDir ^ "/base_core"
      val () = S.write (driverSrcPath, ansiShardDriverSrc)

      val cpStatus = S.exec {cmd = ["cp", "-a", dir, baseCore], dir = NONE, stdin = "",
                             stdout = "", stderr = workDir ^ "/cp_base.stderr", timeout = 120}
    in
      if cpStatus <> 0 then
        VFail ("failed to copy ansi-test corpus into scratch: " ^ S.firstNonEmpty (workDir ^ "/cp_base.stderr"))
      else
        let
          val () = stripStaleCorpusArtifacts baseCore
          val () = S.mkdirs (baseCore ^ "/sandbox")
          val () = S.rmTree (baseCore ^ "/sandbox/scratch")
          val runCompiled = ansiMode = "compiled" orelse ansiMode = "both"
          val compileErr =
            if runCompiled then
              let
                val cRes = execTool (workDir, "driver_compile", NONE,
                                     rlispCmd (cfg, ["--language=ansi", "-O2", driverSrcPath, "-o", driverRbcPath]),
                                     Int.max (#timeout cfg, 300))
              in
                if #status cRes <> 0 then
                  SOME ("shard driver compile failed (exit " ^ Int.toString (#status cRes) ^ "): "
                        ^ S.firstNonEmpty (workDir ^ "/driver_compile.stderr"))
                else NONE
              end
            else NONE
        in
          case compileErr of
            SOME e => VFail e
          | NONE =>
              let
                val shardCmd =
                  if runCompiled then
                    [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, driverRbcPath]
                  else
                    rlispCmd (cfg, ["--language=ansi", driverSrcPath])
                val () = S.write (baseCore ^ "/shard_config.lisp", "(:mode :chapters :loads nil :precompile-only t)\n")
                val preRes = execTool (workDir, "precompile_core", SOME baseCore, shardCmd, Int.max (#timeout cfg, 300))
              in
                if #status preRes <> 0 then
                  VFail ("gclload1 precompile failed (exit " ^ Int.toString (#status preRes) ^ "): "
                         ^ trim (#stderr preRes))
                else
                  let
                    val shards : {seq : int, ch : string, idx : int, modulo : int, label : string} list =
                      let
                        fun expand (_, [], acc) = List.rev acc
                          | expand (n, (ch, m) :: rest, acc) =
                              let
                                fun sub (k, n', a) =
                                  if k >= m then expand (n', rest, a)
                                  else
                                    let
                                      val lbl =
                                        if m = 1 then ch
                                        else ch ^ "[" ^ Int.toString k ^ "/" ^ Int.toString m ^ "]"
                                    in
                                      sub (k + 1, n' + 1,
                                           {seq = n', ch = ch, idx = k, modulo = m, label = lbl} :: a)
                                    end
                              in
                                sub (0, n, acc)
                              end
                      in
                        expand (0, presentChapters, [])
                      end

                    val totalShards = List.length shards
                    type active_job = {
                      spec : {seq : int, ch : string, idx : int, modulo : int, label : string},
                      pid : int,
                      start : Time.time,
                      shardDir : string,
                      outF : string,
                      errF : string
                    }

                    val loadedByCh : (string * int) list ref = ref []
                    val totRan = ref 0
                    val totPassed = ref 0
                    val totFailed = ref 0
                    val totUnexp = ref 0
                    val totUnexpSucc = ref 0
                    val incomplete = ref 0
                    val doneShards = ref 0
                    val failures : string list ref = ref []

                    fun recordChLoaded (ch : string, n : int) =
                      if List.exists (fn (c, _) => c = ch) (!loadedByCh) then ()
                      else loadedByCh := (ch, n) :: !loadedByCh

                    fun launchOne (spec as {seq, ch, idx, modulo, label}) : active_job option =
                      let
                        val shardDir = workDir ^ "/s_" ^ Int.toString seq
                        val outF = workDir ^ "/s_" ^ Int.toString seq ^ ".stdout"
                        val errF = workDir ^ "/s_" ^ Int.toString seq ^ ".stderr"
                        val cpSt = S.exec {cmd = ["cp", "-a", baseCore, shardDir], dir = NONE, stdin = "",
                                           stdout = "", stderr = errF, timeout = 120}
                      in
                        if cpSt <> 0 then
                          (incomplete := !incomplete + 1;
                           failures := (label ^ ": cp failed") :: !failures;
                           NONE)
                        else
                          let
                            val () = if ch = "streams" then S.mkdirs (shardDir ^ "/sandbox/scratch") else ()
                            val cfgText =
                              "(:mode :chapters :loads (\"" ^ ch ^ "/load.lsp\")"
                              ^ " :shard-idx " ^ Int.toString idx
                              ^ " :shard-mod " ^ Int.toString modulo
                              ^ " :disable-notes (:NO-FLOATING-POINT-UNDERFLOW-BY-DEFAULT :MAKE-CONDITION-WITH-COMPOUND-NAME)"
                              ^ " :expected-failures (\"SUBTYPEP-COMPLEX.8\"))\n"
                            val () = S.write (shardDir ^ "/shard_config.lisp", cfgText)
                            val (pid, st) = spawnClean {cmd = shardCmd, dir = SOME shardDir, stdout = outF, stderr = errF}
                          in
                            SOME {spec = spec, pid = pid, start = st, shardDir = shardDir, outF = outF, errF = errF}
                          end
                      end

                    fun finishOne (job : active_job, code : int) : unit =
                      let
                        val lbl = #label (#spec job)
                        val ch = #ch (#spec job)
                        val stdout = S.read (#outF job)
                        val stderr = S.read (#errF job)
                        val () =
                          case findSummaryLine ("SHARD_LOADED ", stdout) of
                            SOME l =>
                              (case parseKvInt (l, "count") of
                                 SOME c => recordChLoaded (ch, c)
                               | NONE => ())
                          | NONE => ()
                        val cleanPass = ref false
                      in
                        if code = 124 then
                          (incomplete := !incomplete + 1;
                           failures := (lbl ^ ": timed out (" ^ Int.toString shardTimeout ^ "s)") :: !failures)
                        else if code <> 0 then
                          (incomplete := !incomplete + 1;
                           failures := (lbl ^ ": exited " ^ Int.toString code ^ ": " ^ trim stderr) :: !failures)
                        else
                          (case findSummaryLine ("SHARD_SUMMARY ", stdout) of
                             NONE =>
                               (incomplete := !incomplete + 1;
                                failures := (lbl ^ ": missing SHARD_SUMMARY") :: !failures)
                           | SOME sumLine =>
                               let
                                 val nTot = getOpt (parseKvInt (sumLine, "total"), 0)
                                 val nPass = getOpt (parseKvInt (sumLine, "passed"), 0)
                                 val nFail = getOpt (parseKvInt (sumLine, "failed"), 0)
                                 val nUnexp = getOpt (parseKvInt (sumLine, "unexpected"), 0)
                                 val nUnexpS = getOpt (parseKvInt (sumLine, "unexpected_success"), 0)
                               in
                                 totRan := !totRan + nTot;
                                 totPassed := !totPassed + nPass;
                                 totFailed := !totFailed + nFail;
                                 totUnexp := !totUnexp + nUnexp;
                                 totUnexpSucc := !totUnexpSucc + nUnexpS;
                                 if nUnexp > 0 orelse nUnexpS > 0 then
                                   let
                                     val badLines =
                                       List.filter (fn l => String.isPrefix "Test " l andalso String.isSuffix " failed" l)
                                                   (S.lines stdout)
                                     val detail =
                                       case badLines of
                                         [] => "unexpected=" ^ Int.toString nUnexp ^ " unexpected_success=" ^ Int.toString nUnexpS
                                       | bs => String.concatWith "; " (List.take (bs, Int.min (5, List.length bs)))
                                   in
                                     failures := (lbl ^ ": " ^ detail) :: !failures
                                   end
                                 else
                                   cleanPass := true
                               end);
                        doneShards := !doneShards + 1;
                        let
                          val elapsedSec = LargeInt.toInt (Time.toSeconds (Time.- (Runtime.clock (), #start job)))
                        in
                          if !cleanPass then
                            (S.rmTree (#shardDir job);
                             if !doneShards mod 10 = 0 orelse !doneShards = totalShards then
                               S.say ("  [ansi-test] " ^ Int.toString (!doneShards) ^ "/"
                                      ^ Int.toString totalShards ^ " shards done (last: " ^ lbl
                                      ^ ", " ^ Int.toString elapsedSec ^ "s)\n")
                             else ())
                          else
                            S.say ("  [ansi-test] FAIL " ^ lbl ^ " (" ^ Int.toString elapsedSec ^ "s)\n")
                        end
                      end

                    fun loop (pending, active : active_job list) : unit =
                      case (pending, active) of
                        ([], []) => ()
                      | (p :: ps, act) =>
                          if List.length act < maxJobs then
                            (case launchOne p of
                               SOME j => loop (ps, j :: act)
                             | NONE => loop (ps, act))
                          else
                            pollStep (pending, act)
                      | ([], act) => pollStep ([], act)

                    and pollStep (pending, active : active_job list) : unit =
                      let
                        val now = Runtime.clock ()
                        fun check (j :: js, still, anyDone) =
                              (case Subprocess.poll (SOME (#pid j)) of
                                 SOME {status, ...} =>
                                   (finishOne (j, exitStatusCode status);
                                    check (js, still, true))
                               | NONE =>
                                   if Time.toSeconds (Time.- (now, #start j)) >= LargeInt.fromInt shardTimeout then
                                     ((Subprocess.kill (#pid j, Posix.Signal.kill) handle OS.SysErr _ => ());
                                      ignore (Subprocess.wait (SOME (#pid j)));
                                      finishOne (j, 124);
                                      check (js, still, true))
                                   else check (js, j :: still, anyDone))
                          | check ([], still, anyDone) = (List.rev still, anyDone)
                        val (still, anyDone) = check (active, [], false)
                      in
                        if not anyDone then OS.Process.sleep (Time.fromMilliseconds 50) else ();
                        loop (pending, still)
                      end

                    val () = loop (shards, [])
                    val totLoaded = List.foldl (fn ((_, c), acc) => acc + c) 0 (!loadedByCh)
                    val disabledCount = Int.max (0, totLoaded - !totRan)
                  in
                    case List.rev (!failures) of
                      [] =>
                        if !totRan = 0 then
                          VFail "ansi-test executed 0 tests across shards"
                        else
                          (S.rmTree workDir;
                           VPass ("ANSI-TEST-SUMMARY loaded=" ^ Int.toString totLoaded
                                  ^ " ran=" ^ Int.toString (!totRan)
                                  ^ " passed=" ^ Int.toString (!totPassed)
                                  ^ " expected_fail=" ^ Int.toString (!totFailed)
                                  ^ " disabled=" ^ Int.toString disabledCount
                                  ^ " unexpected=0 shards=" ^ Int.toString totalShards
                                  ^ " jobs=" ^ Int.toString maxJobs
                                  ^ ", mode=" ^ ansiMode))
                    | errs =>
                        VFail ("ansi-test failed (" ^ Int.toString (!totUnexp) ^ " unexpected, "
                               ^ Int.toString (!incomplete) ^ " incomplete): "
                               ^ String.concatWith " | " (List.take (errs, Int.min (5, List.length errs))))
                  end
              end
        end
    end

  fun runAnsiTest (cfg : config) : verdict =
    let
      val dir = #dir cfg
    in
      if dir = "" then
        VSkip "skipped (--dir empty or corpus absent)"
      else if not (S.exists dir) then
        VSkip ("corpus path not present: " ^ dir)
      else if S.isDir dir andalso S.exists (dir ^ "/init.lsp") andalso S.exists (dir ^ "/doit.lsp") then
        let
          val presentChapters =
            if S.exists (dir ^ "/gclload1.lsp") then
              List.filter (fn (ch, _) => S.exists (dir ^ "/" ^ ch ^ "/load.lsp")) ansiChapterSpecs
            else []
        in
          if not (null presentChapters) then
            runShardedAnsiTest (cfg, dir, presentChapters)
          else
            let
              val workDir = #out cfg ^ "/ansi_test"
              val () = S.rmTree workDir
              val () = S.mkdirs workDir
              val driver = workDir ^ "/run_ansi_test.lisp"
              val driverSrc =
                String.concatWith "\n"
                  ["(in-package :common-lisp-user)",
                   "(load \"init.lsp\")",
                   "(let ((rt-pkg (find-package \"REGRESSION-TEST\"))",
                   "      (cl-test-pkg (find-package \"CL-TEST\")))",
                   "  (unless rt-pkg (error \"ansi-test did not define REGRESSION-TEST\"))",
                   "  (when (and *load-pathname* cl-test-pkg)",
                   "    (let ((rem-fn (symbol-function (find-symbol \"REM-TEST\" rt-pkg))))",
                   "      (dolist (nm '(\"LOAD-PATHNAME.1\" \"LOAD-TRUENAME.1\"))",
                   "        (let ((sym (find-symbol nm cl-test-pkg)))",
                   "          (when sym (funcall rem-fn sym))))))",
                   "  (let* ((do-tests (symbol-function (find-symbol \"DO-TESTS\" rt-pkg)))",
                   "         (passed-sym (find-symbol \"*PASSED-TESTS*\" rt-pkg))",
                   "         (failed-sym (find-symbol \"*FAILED-TESTS*\" rt-pkg))",
                   "         (unexp-sym (find-symbol \"*UNEXPECTED-FAILURES*\" rt-pkg))",
                   "         (ok (funcall do-tests :exit nil))",
                   "         (passed (length (symbol-value passed-sym)))",
                   "         (failed (length (symbol-value failed-sym)))",
                   "         (unexp (length (symbol-value unexp-sym))))",
                   "    (format t \"~%ANSI-TEST-SUMMARY total=~D passed=~D failed=~D unexpected=~D~%\"",
                   "            (+ passed failed) passed failed unexp)",
                   "    (unless ok",
                   "      (error \"ansi-test reported ~D unexpected failure(s)\" unexp))))",
                   ""]
              val () = S.write (driver, driverSrc)
            in
              case runLispProg (cfg, workDir, "dietz", ["--language=ansi"], driver, SOME dir, false) of
                ErrOut err => VFail err
              | OkOut stdout =>
                  let
                    val summary =
                      case findSummaryLine ("ANSI-TEST-SUMMARY ", stdout) of
                        SOME l => l
                      | NONE => "ansi-test completed"
                  in
                    S.rmTree workDir;
                    VPass (summary ^ ", mode=" ^ #mode cfg)
                  end
            end
        end
      else
        let
          val files = discoverLispFiles dir
        in
          if null files then
            VSkip ("no .lisp/.lsp/.cl files under " ^ dir)
          else
            let
              val workDir = #out cfg ^ "/external_corpus"
              val () = S.rmTree workDir
              val () = S.mkdirs workDir
              val ran = ref 0
              fun one (rel, full) =
                let
                  val tag = String.translate (fn c => if Char.isAlphaNum c orelse c = #"_" orelse c = #"-" then String.str c else "_") rel
                  val expFile = stripLispExt full ^ ".expected"
                in
                  case runLispProg (cfg, workDir, tag, ["--language=ansi"], full, NONE, false) of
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
                [] => (S.rmTree workDir; VPass (Int.toString (!ran) ^ " files from " ^ dir))
              | e :: _ => VFail e
            end
        end
    end

  (* ---- Differential oracle checks ---- *)

  fun runMultiOracleFiles (cfg : config, suiteTag : string, rlispFlags : string list,
                           relPaths : string list,
                           oracles : (string * string * (string -> string list)) list) : verdict =
    let
      val missing = List.filter (fn p => not (S.exists (S.fromRoot p))) relPaths
    in
      if not (null missing) then
        VSkip ("missing " ^ hd missing)
      else
        let
          val activeOracles = List.filter (fn (_, bin, _) => bin <> "") oracles
          val absentOracles = List.mapPartial (fn (nm, bin, _) => if bin = "" then SOME nm else NONE) oracles
        in
          if null activeOracles then
            VSkip ("no target oracles installed (" ^ String.concatWith ", " (List.map #1 oracles) ^ ")")
          else
            let
              val workDir = #out cfg ^ "/" ^ suiteTag
              val () = S.rmTree workDir
              val () = S.mkdirs workDir
              val errOpt : string option ref = ref NONE
              val checkedCount = ref 0
              fun checkFile (idx, relPath) =
                if Option.isSome (!errOpt) then ()
                else
                  let
                    val absPath = S.fromRoot relPath
                    val fTag = "f" ^ Int.toString idx
                  in
                    case runLispProg (cfg, workDir, fTag ^ "_rlisp", rlispFlags, relPath, NONE, false) of
                      ErrOut err => errOpt := SOME (relPath ^ ": " ^ err)
                    | OkOut rlOut =>
                        let
                          val () = checkedCount := !checkedCount + 1
                          fun checkOracle (oName, _, cmdFn) =
                            if Option.isSome (!errOpt) then ()
                            else
                              let
                                val oDir = workDir ^ "/run_" ^ fTag ^ "_" ^ oName
                                val () = S.mkdirs oDir
                                val r = execTool (workDir, fTag ^ "_" ^ oName, SOME oDir, cmdFn absPath, #timeout cfg)
                              in
                                if #status r = 124 then
                                  errOpt := SOME (relPath ^ ": " ^ oName ^ " timed out")
                                else if #status r <> 0 then
                                  errOpt := SOME (relPath ^ ": " ^ oName ^ " exited " ^ Int.toString (#status r) ^ ": " ^ trim (#stderr r))
                                else if #stdout r <> rlOut then
                                  errOpt := SOME (relPath ^ ": output differs from " ^ oName)
                                else ()
                              end
                        in
                          List.app checkOracle activeOracles
                        end
                  end
              fun walk (_, []) = ()
                | walk (i, p :: ps) = (checkFile (i, p); walk (i + 1, ps))
            in
              walk (0, relPaths);
              case !errOpt of
                SOME e => VFail e
              | NONE =>
                  (S.rmTree workDir;
                   VPass (Int.toString (!checkedCount) ^ " file(s), mode=" ^ #mode cfg
                          ^ ", oracles=" ^ String.concatWith "+" (List.map #1 activeOracles)
                          ^ (if null absentOracles then "" else ", absent=" ^ String.concatWith "," absentOracles)))
            end
        end
    end

  fun sbclCmd (bin : string) (p : string) : string list =
    [bin, "--noinform", "--non-interactive", "--load", p]

  fun clispCmd (bin : string) (p : string) : string list =
    [bin, "-ansi", "-q", "-norc", p]

  fun eclCmd (bin : string) (p : string) : string list =
    [bin, "-norc", "-shell", p]

  fun runExtDiff (cfg : config, sbclBin : string) : verdict =
    if sbclBin = "" then VSkip "sbcl not installed"
    else
      let
        val items = [
          (["--language=ansi", "--ext=extensible-sequences"], "tests/cl/ext/extensible_sequences.lisp"),
          (["--language=ansi", "--ext=gray-streams"], "tests/cl/ext/gray_streams.lisp"),
          (["--language=ansi", "--ext=os"], "tests/cl/ext/os.lisp"),
          (["--language=ansi", "--ext=pln"], "tests/cl/ext/pln.lisp")
        ]
        val missing = List.filter (fn (_, p) => not (S.exists (S.fromRoot p))) items
      in
        if not (null missing) then VSkip ("missing " ^ #2 (hd missing))
        else
          let
            val workDir = #out cfg ^ "/oracle_ext"
            val () = S.rmTree workDir
            val () = S.mkdirs workDir
            val errOpt : string option ref = ref NONE
            val count = ref 0
            fun checkOne (idx, (flags, relPath)) =
              if Option.isSome (!errOpt) then ()
              else
                let
                  val absPath = S.fromRoot relPath
                  val fTag = "ext" ^ Int.toString idx
                in
                  case runLispProg (cfg, workDir, fTag ^ "_rlisp", flags, relPath, NONE, true) of
                    ErrOut err => errOpt := SOME (relPath ^ ": " ^ err)
                  | OkOut rlOut =>
                      let
                        val oDir = workDir ^ "/run_" ^ fTag ^ "_sbcl"
                        val () = S.mkdirs oDir
                        val r = execTool (workDir, fTag ^ "_sbcl", SOME oDir, sbclCmd sbclBin absPath, #timeout cfg)
                      in
                        if #status r = 124 then
                          errOpt := SOME (relPath ^ ": sbcl timed out")
                        else if #status r <> 0 then
                          errOpt := SOME (relPath ^ ": sbcl exited " ^ Int.toString (#status r) ^ ": " ^ trim (#stderr r))
                        else
                          let
                            val sbLs = S.lines (#stdout r)
                          in
                            if List.exists (String.isPrefix "FAIL") sbLs then
                              errOpt := SOME (relPath ^ ": sbcl reported FAIL")
                            else if not (List.exists (String.isPrefix "PASS") sbLs) then
                              errOpt := SOME (relPath ^ ": sbcl missing PASS line")
                            else
                              count := !count + 1
                          end
                      end
                end
            fun walk (_, []) = ()
              | walk (i, x :: xs) = (checkOne (i, x); walk (i + 1, xs))
          in
            walk (0, items);
            case !errOpt of
              SOME e => VFail e
            | NONE => (S.rmTree workDir; VPass (Int.toString (!count) ^ " file(s), mode=" ^ #mode cfg ^ ", oracle=sbcl"))
          end
      end

  (* ---- Gabriel Common Lisp benchmarks ---- *)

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
      rlisp = #rlisp cfg,
      sbcl = #sbcl cfg,
      clisp = #clisp cfg,
      ecl = #ecl cfg,
      mode = "compiled",
      modeExplicit = false,
      timeout = #timeout cfg,
      timeoutExplicit = #timeoutExplicit cfg,
      jobs = #jobs cfg,
      help = #help cfg
    }

  fun findGabrielDir () : string option =
    let
      val candidates = [
        S.fromRoot "tests/cl/experiments/gabriel",
        S.fromRoot "tests/cl/experiments/e6_gabriel"
      ]
    in
      List.find S.isDir candidates
    end

  fun extractChecksum (out : string) : string option =
    let
      val toks = String.tokens Char.isSpace out
    in
      case List.find (String.isPrefix "checksum=") toks of
        SOME c => SOME c
      | NONE =>
          List.find (fn t =>
            String.isSubstring "=" t andalso
            not (String.isPrefix "=" t) andalso
            not (String.isSuffix "=" t)) toks
    end

  fun runBenchGabriel (cfg0 : config, sbclBin : string, clispBin : string) : verdict =
    let
      val cfg = benchConfig cfg0
    in
      case findGabrielDir () of
        NONE => VSkip "Gabriel benchmark suite not present under tests/cl/experiments"
      | SOME gDir =>
          let
            val files = discoverLispFiles gDir
          in
            if null files then
              VSkip ("no .lisp files under " ^ gDir)
            else
              let
                val workDir = #out cfg ^ "/bench_gabriel"
                val () = S.rmTree workDir
                val () = S.mkdirs workDir
                val ran = ref 0
                fun one (rel, full) =
                  let
                    val tag = String.translate (fn c => if Char.isAlphaNum c orelse c = #"_" orelse c = #"-" then String.str c else "_") rel
                    val expFile = stripLispExt full ^ ".expected"
                  in
                    case runLispProg (cfg, workDir, tag, ["--language=ansi"], full, NONE, false) of
                      ErrOut err => SOME (rel ^ ": " ^ err)
                    | OkOut got =>
                        let
                          val () = ran := !ran + 1
                          val expErr =
                            if S.exists expFile then
                              if got = S.read expFile then NONE else SOME (rel ^ ": output differs from " ^ expFile)
                            else NONE
                        in
                          case expErr of
                            SOME e => SOME e
                          | NONE =>
                              (case extractChecksum got of
                                 NONE => NONE
                               | SOME csum =>
                                   let
                                     val oracleDir = workDir ^ "/oracle_" ^ tag
                                     val () = S.mkdirs oracleDir
                                     fun checkOracle (_, "") = NONE
                                       | checkOracle (nm, bin) =
                                           let
                                             val cmd = if nm = "sbcl" then sbclCmd bin full else clispCmd bin full
                                             val r = execTool (workDir, tag ^ "_" ^ nm, SOME oracleDir, cmd, #timeout cfg)
                                           in
                                             if #status r <> 0 then SOME (rel ^ ": " ^ nm ^ " exited " ^ Int.toString (#status r))
                                             else if not (String.isSubstring csum (#stdout r)) then SOME (rel ^ ": " ^ nm ^ " checksum mismatch")
                                             else NONE
                                           end
                                   in
                                     case checkOracle ("sbcl", sbclBin) of
                                       SOME e => SOME e
                                     | NONE => checkOracle ("clisp", clispBin)
                                   end)
                        end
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
          val () = if S.exists (#rlisp cfg) then () else raise Usage ("rlisp not found: " ^ #rlisp cfg)
          val () = S.mkdirs (#out cfg)

          val sbclBin = probeBinary (#sbcl cfg, ["sbcl", "/usr/bin/sbcl"])
          val clispBin = probeBinary (#clisp cfg, ["clisp", "/usr/bin/clisp"])
          val eclBin = probeBinary (#ecl cfg, ["ecl", "/usr/bin/ecl"])

          val passCount = ref 0
          val failCount = ref 0
          val skipCount = ref 0

          fun runOne (cat : string, name : string, f : unit -> verdict) : unit =
            if not (wantCase (cfg, cat, name)) then ()
            else
              case f () of
                VPass detail =>
                  (passCount := !passCount + 1;
                   S.say ("PASS clconf [" ^ name ^ "]: " ^ detail ^ "\n"))
              | VFail reason =>
                  (failCount := !failCount + 1;
                   S.say ("FAIL clconf [" ^ name ^ "]: " ^ reason ^ "\n"))
              | VSkip reason =>
                  (skipCount := !skipCount + 1;
                   S.say ("SKIP clconf [" ^ name ^ "]: " ^ reason ^ "\n"))

          val () = runOne ("conformance", "conformance-audit", runConformanceAudit)
          val () = runOne ("conformance", "ansi-suite", fn () =>
            runSuiteBatch (cfg, "ansi", false,
              [("ch04_types", ["--language=ansi"], "tests/cl/ansi/ch04_types.lisp"),
               ("ch05_control", ["--language=ansi"], "tests/cl/ansi/ch05_control.lisp"),
               ("ch05_setf", ["--language=ansi"], "tests/cl/ansi/ch05_setf.lisp"),
               ("ch06_loop", ["--language=ansi"], "tests/cl/ansi/ch06_loop.lisp"),
               ("ch09_conditions", ["--language=ansi"], "tests/cl/ansi/ch09_conditions.lisp"),
               ("ch12_numbers", ["--language=ansi"], "tests/cl/ansi/ch12_numbers.lisp"),
               ("ch13_chars", ["--language=ansi"], "tests/cl/ansi/ch13_chars.lisp"),
               ("ch14_conses", ["--language=ansi"], "tests/cl/ansi/ch14_conses.lisp"),
               ("ch15_arrays", ["--language=ansi"], "tests/cl/ansi/ch15_arrays.lisp"),
               ("ch16_strings", ["--language=ansi"], "tests/cl/ansi/ch16_strings.lisp"),
               ("ch17_sequences", ["--language=ansi"], "tests/cl/ansi/ch17_sequences.lisp"),
               ("ch18_hashtables", ["--language=ansi"], "tests/cl/ansi/ch18_hashtables.lisp"),
               ("ch19_pathnames", ["--language=ansi"], "tests/cl/ansi/ch19_pathnames.lisp"),
               ("ch20_files", ["--language=ansi"], "tests/cl/ansi/ch20_files.lisp"),
               ("ch21_streams", ["--language=ansi"], "tests/cl/ansi/ch21_streams.lisp"),
               ("ch22_format", ["--language=ansi"], "tests/cl/ansi/ch22_format.lisp"),
               ("ch22_pprint", ["--language=ansi"], "tests/cl/ansi/ch22_pprint.lisp"),
               ("ch24_25_env", ["--language=ansi"], "tests/cl/ansi/ch24_25_env.lisp"),
               ("strict_ansi", ["--language=ansi"], "tests/cl/ansi/strict_ansi.lisp")]))
          val () = runOne ("conformance", "clos-suite", fn () =>
            runSuiteBatch (cfg, "clos", false,
              [("ch08_defstruct", ["--language=ansi"], "tests/cl/clos/ch08_defstruct.lisp"),
               ("clos_part1", ["--language=ansi"], "tests/cl/clos/clos_part1.lisp"),
               ("clos_part2", ["--language=ansi"], "tests/cl/clos/clos_part2.lisp")]))
          val () = runOne ("conformance", "mop-suite", fn () =>
            runSuiteBatch (cfg, "mop", true,
              [("amop_dispatch", ["--language=ansi", "--ext=mop"], "tests/cl/mop/amop_dispatch.lisp"),
               ("amop_metaobjects", ["--language=ansi", "--ext=mop"], "tests/cl/mop/amop_metaobjects.lisp"),
               ("amop_slots", ["--language=ansi", "--ext=mop"], "tests/cl/mop/amop_slots.lisp")]))
          val () = runOne ("conformance", "ext-suite", fn () =>
            runSuiteBatch (cfg, "ext", true,
              [("extensible_sequences", ["--language=ansi", "--ext=extensible-sequences"], "tests/cl/ext/extensible_sequences.lisp"),
               ("gray_streams", ["--language=ansi", "--ext=gray-streams"], "tests/cl/ext/gray_streams.lisp"),
               ("os", ["--language=ansi", "--ext=os"], "tests/cl/ext/os.lisp"),
               ("pln", ["--language=ansi", "--ext=pln"], "tests/cl/ext/pln.lisp"),
               ("modern", ["--language=ansi", "--extensions=modern"], "tests/cl/ext/modern.lisp")]))
          val () = runOne ("conformance", "ansi-test", fn () => runAnsiTest cfg)

          val () = runOne ("oracles", "oracle-ansi-diff", fn () =>
            runMultiOracleFiles (cfg, "oracle_ansi", ["--language=ansi"],
              ["tests/cl/oracles/smoke_core.lisp",
               "tests/cl/ansi/ch05_control.lisp",
               "tests/cl/ansi/ch05_setf.lisp"],
              [("sbcl", sbclBin, sbclCmd sbclBin),
               ("clisp", clispBin, clispCmd clispBin)]))
          val () = runOne ("oracles", "oracle-clos-diff", fn () =>
            runMultiOracleFiles (cfg, "oracle_clos", ["--language=ansi"],
              ["tests/cl/oracles/smoke_clos_cond.lisp",
               "tests/cl/clos/clos_part1.lisp",
               "tests/cl/clos/clos_part2.lisp"],
              [("sbcl", sbclBin, sbclCmd sbclBin),
               ("clisp", clispBin, clispCmd clispBin)]))
          val () = runOne ("oracles", "oracle-mop-diff", fn () =>
            runMultiOracleFiles (cfg, "oracle_mop", ["--language=ansi", "--ext=mop"],
              ["tests/cl/mop/amop_dispatch.lisp",
               "tests/cl/mop/amop_metaobjects.lisp",
               "tests/cl/mop/amop_slots.lisp"],
              [("sbcl", sbclBin, sbclCmd sbclBin)]))
          val () = runOne ("oracles", "oracle-ext-diff", fn () =>
            runExtDiff (cfg, sbclBin))
          val () = runOne ("oracles", "oracle-ecl-diff", fn () =>
            runMultiOracleFiles (cfg, "oracle_ecl", ["--language=ansi"],
              ["tests/cl/oracles/smoke_core.lisp",
               "tests/cl/oracles/smoke_clos_cond.lisp"],
              [("ecl", eclBin, eclCmd eclBin)]))

          val () = runOne ("bench", "bench-gabriel", fn () =>
            runBenchGabriel (cfg, sbclBin, clispBin))

          val total = !passCount + !failCount + !skipCount
          val () =
            if total = 0 then
              raise Usage "no clconf cases matched selection"
            else ()
          val status = if !failCount = 0 then "PASS" else "FAIL"
        in
          S.say ("SUMMARY clconf: " ^ Int.toString (!passCount) ^ " pass, "
                 ^ Int.toString (!failCount) ^ " fail, "
                 ^ Int.toString (!skipCount) ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          S.say (status ^ " clconf: " ^ Int.toString (!passCount) ^ " pass, "
                 ^ Int.toString (!failCount) ^ " fail, "
                 ^ Int.toString (!skipCount) ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if !failCount > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
