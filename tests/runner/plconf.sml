(* Tier 5 external Prolog compliance & benchmark corpus runner
   (`bin/rune-external plconf`; docs/plans/language/prolog.md, M27).

   Discovers `.pl` corpus programs under `--dir DIR`, executes each through
   `rprolog` (`WamInterp`, compiled `.rbc`, or both) under `--heap-limit
   536870912` and an explicit timeout, and verifies outputs against sidecar
   `.expected` files or live differential oracles (`swipl`, `gprolog`). *)
structure PlConf =
struct
  structure S = Sh

  exception Usage of string

  val heapLimit = "536870912"

  type config = {
    dir : string,
    out : string,
    rprolog : string,
    swipl : string,
    gprolog : string,
    timeout : int,
    suite : string,
    mode : string,
    one : string,
    goal : string option,
    help : bool
  }

  val usageText =
    String.concatWith "\n"
      ["usage: rune-external plconf [OPTIONS] [DIR]",
       "",
       "External Prolog compliance and benchmark corpus runner (Tier 5).",
       "",
       "Options:",
       "  --dir DIR                 corpus directory or single .pl file (required)",
       "  --out DIR                 output/scratch directory (default: tests/out/plconf)",
       "  --rprolog PATH            rprolog.rbc or wrapper executable (default: bin/rprolog.rbc)",
       "  --swipl PATH              SWI-Prolog executable for live differential oracle",
       "  --gprolog PATH            GNU Prolog executable for live ISO differential oracle",
       "  --timeout N               per-run timeout in seconds (default: 30)",
       "  --suite NAME              iso | dcg | aquarius | swi | all (default: all)",
       "  --mode NAME               interp | compiled | both (default: both)",
       "  --one NAME                run only the matching test name/basename",
       "  --goal GOAL               explicit entry goal (otherwise auto-detected)",
       "  -h, --help                print this help and exit",
       ""]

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

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") s

  fun cleanEnv (e : string list) : string list =
    S.setEnv ("RPROLOG_STORE", "") (S.unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE"] e)

  fun execTool (outDir : string, tag : string, cmd : string list, timeoutSec : int)
      : {status : int, stdout : string, stderr : string} =
    let
      val outF = outDir ^ "/" ^ tag ^ ".stdout"
      val errF = outDir ^ "/" ^ tag ^ ".stderr"
      val status = S.execEnv cleanEnv
        {cmd = cmd, dir = NONE, stdin = "", stdout = outF, stderr = errF, timeout = timeoutSec}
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

  fun parseArgs (args : string list) : config =
    let
      val dirRef = ref ""
      val outRef = ref (S.fromRoot "tests/out/plconf")
      val rplRef = ref (S.fromRoot "bin/rprolog.rbc")
      val swiplRef = ref ""
      val gprologRef = ref ""
      val timeoutRef = ref 30
      val suiteRef = ref "all"
      val modeRef = ref "both"
      val oneRef = ref ""
      val goalRef : string option ref = ref NONE
      val helpRef = ref false

      fun checkInt (flag, v) =
        case Int.fromString v of
          SOME n => if n > 0 then n else raise Usage (flag ^ " requires a positive integer")
        | NONE => raise Usage (flag ^ " requires a positive integer, got: " ^ v)

      fun go [] = ()
        | go ("-h" :: rest) = (helpRef := true; go rest)
        | go ("--help" :: rest) = (helpRef := true; go rest)
        | go ("--dir" :: v :: rest) = (dirRef := S.fromRoot v; go rest)
        | go ("--out" :: v :: rest) = (outRef := S.fromRoot v; go rest)
        | go ("--rprolog" :: v :: rest) = (rplRef := S.fromRoot v; go rest)
        | go ("--swipl" :: v :: rest) = (swiplRef := v; go rest)
        | go ("--gprolog" :: v :: rest) = (gprologRef := v; go rest)
        | go ("--timeout" :: v :: rest) = (timeoutRef := checkInt ("--timeout", v); go rest)
        | go ("--suite" :: v :: rest) =
            if List.exists (fn s => s = v) ["iso", "dcg", "aquarius", "swi", "all"] then
              (suiteRef := v; go rest)
            else
              raise Usage ("--suite must be iso, dcg, aquarius, swi, or all (got: " ^ v ^ ")")
        | go ("--mode" :: v :: rest) =
            if List.exists (fn s => s = v) ["interp", "compiled", "both"] then
              (modeRef := v; go rest)
            else
              raise Usage ("--mode must be interp, compiled, or both (got: " ^ v ^ ")")
        | go ("--one" :: v :: rest) = (oneRef := v; go rest)
        | go ("--goal" :: v :: rest) = (goalRef := SOME v; go rest)
        | go (a :: rest) =
            if String.isPrefix "-" a then
              raise Usage ("unknown or incomplete option: " ^ a)
            else if !dirRef = "" then
              (dirRef := S.fromRoot a; go rest)
            else
              raise Usage ("unexpected extra argument: " ^ a)

      val () = go args
    in
      {dir = !dirRef,
       out = !outRef,
       rprolog = !rplRef,
       swipl = !swiplRef,
       gprolog = !gprologRef,
       timeout = !timeoutRef,
       suite = !suiteRef,
       mode = !modeRef,
       one = !oneRef,
       goal = !goalRef,
       help = !helpRef}
    end

  fun discoverFiles (dir : string) : (string * string) list =
    if not (S.isDir dir) then
      if S.exists dir andalso String.isSuffix ".pl" dir then
        [(OS.Path.file dir, dir)]
      else []
    else
      let
        fun ignored name =
          String.isPrefix "." name orelse name = "reject" orelse name = "MLB" orelse name = "__pycache__"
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
                  else if String.isSuffix ".pl" name then [(rel, full)]
                  else []
                end
          in
            List.concat (List.map one names)
          end
      in
        walk (dir, "")
      end

  fun stripExtension (rel : string) : string =
    if String.isSuffix ".pl" rel then
      String.substring (rel, 0, String.size rel - 3)
    else rel

  fun filterBySuite (suite : string, items : (string * string) list) : (string * string) list =
    if suite = "all" then items
    else
      let
        val matches =
          List.filter (fn (rel, _) =>
            String.isPrefix (suite ^ "/") rel orelse String.isSubstring ("/" ^ suite ^ "/") rel
            orelse String.isSubstring suite rel) items
      in
        if null matches then items else matches
      end

  fun filterByOne (one : string, items : (string * string) list) : (string * string) list =
    if one = "" then items
    else
      List.filter (fn (rel, _) =>
        let
          val noExt = stripExtension rel
          val file = OS.Path.file rel
          val base = stripExtension file
        in
          rel = one orelse noExt = one orelse file = one orelse base = one
        end) items

  fun looksLikeSwi (suite : string, rel : string, src : string) : bool =
    suite = "swi"
    orelse String.isPrefix "swi/" rel
    orelse String.isSubstring "/swi/" rel
    orelse String.isSubstring "ext/" rel
    orelse String.isSubstring ":- use_module(" src
    orelse String.isSubstring ":- table" src
    orelse String.isSubstring ":- chr_constraint" src

  datatype entry_kind =
      EntryInit
    | EntryGoal of string
    | EntryNone

  fun detectEntry (cfgGoal : string option, plPath : string, src : string) : entry_kind =
    case cfgGoal of
      SOME g => EntryGoal g
    | NONE =>
        let
          val goalFile = stripExtension plPath ^ ".goal"
        in
          if S.exists goalFile then
            let val g = trim (S.read goalFile) in
              if g <> "" then EntryGoal g else EntryInit
            end
          else
            let
              val ls = List.map trim (splitLines src)
              val codeLines = List.filter (fn l => l <> "" andalso not (String.isPrefix "%" l)) ls
              val hasInit = List.exists (fn l => String.isPrefix ":- initialization(" l) codeLines
              fun definesPred pred =
                List.exists (fn l =>
                  String.isPrefix (pred ^ " :-") l
                  orelse String.isPrefix (pred ^ ":-") l
                  orelse l = (pred ^ ".")) codeLines
              val candidates = ["main", "diff_main", "diff_swi_main", "run_all", "top", "bench", "test"]
            in
              if hasInit then EntryInit
              else
                case List.find definesPred candidates of
                  SOME g => EntryGoal g
                | NONE => EntryNone
            end
        end

  fun extractBetween (text : string, startMarker : string, endMarker : string) : string option =
    let
      val ls = splitLines text
      fun findStart [] = NONE
        | findStart (l :: rest) =
            if trim l = startMarker then collect (rest, [startMarker])
            else findStart rest
      and collect ([], _) = NONE
        | collect (l :: rest, acc) =
            if trim l = endMarker then
              SOME (String.concatWith "\n" (List.rev (endMarker :: acc)) ^ "\n")
            else collect (rest, l :: acc)
    in
      findStart ls
    end

  fun normalizeOutput (raw : string) : string =
    case extractBetween (raw, "BEGIN_DIFF", "END_DIFF") of
      SOME blk => blk
    | NONE =>
        (case extractBetween (raw, "BEGIN_SWI_DIFF", "END_SWI_DIFF") of
           SOME blk => blk
         | NONE => raw)

  fun normalizeGprologOutput (raw : string) : string =
    case extractBetween (raw, "BEGIN_DIFF", "END_DIFF") of
      SOME blk => blk
    | NONE =>
        let
          val ls = splitLines raw
          fun dropBanner [] = ls
            | dropBanner (l :: rest) =
                if String.isPrefix "| ?- " l then rest else dropBanner rest
          val body = dropBanner ls
        in
          String.concatWith "\n" body
        end

  fun rprologCmd (cfg : config, extraArgs : string list) : string list =
    if String.isSuffix ".rbc" (#rprolog cfg) then
      let
        val share = S.fromRoot "share/rprolog"
        val support = S.fromRoot "bin/rprolog.support.layer"
        val snapshot = S.fromRoot "bin/rprolog.layer"
        val base = [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, #rprolog cfg]
        val shareArgs = if S.isDir share then ["--share", share] else []
        val supportArgs = if S.isDir support then ["--support", support] else []
        val snapArgs = if S.isDir snapshot then ["--snapshot", snapshot] else []
      in
        base @ shareArgs @ supportArgs @ snapArgs @ ["--no-store"] @ extraArgs
      end
    else
      [#rprolog cfg, "--no-store"] @ extraArgs

  fun sanitizeTag (rel : string) : string =
    String.translate (fn c => if Char.isAlphaNum c orelse c = #"_" orelse c = #"-" then String.str c else "_") rel

  fun prologQuoteAtom (s : string) : string =
    "'" ^ String.translate (fn #"'" => "''" | #"\\" => "\\\\" | c => String.str c) s ^ "'"

  datatype verdict =
      VPass of string
    | VFail of string
    | VSkip of string

  fun runOne (cfg : config, swiplBin : string, gprologBin : string, rel : string, plPath : string) : verdict =
    let
      val src = S.read plPath
      val entry = detectEntry (#goal cfg, plPath, src)
    in
      case entry of
        EntryNone => VSkip "no entry goal or initialization/1"
      | _ =>
          let
            val tag = sanitizeTag rel
            val workDir = #out cfg ^ "/" ^ tag
            val () = S.rmTree workDir
            val () = S.mkdirs workDir
            val swiMode = looksLikeSwi (#suite cfg, rel, src)
            val modeFlags = if swiMode then ["--extensions=swi"] else ["--strict-iso"]
            val goalArgs =
              case entry of
                EntryGoal g => ["-g", g]
              | _ => []
            val baseArgs = modeFlags @ [plPath] @ goalArgs

            val expectedFile = stripExtension plPath ^ ".expected"
            val hasExpected = S.exists expectedFile

            (* Run rprolog WamInterp if requested *)
            val interpResOpt =
              if #mode cfg = "interp" orelse #mode cfg = "both" then
                SOME (execTool (workDir, "interp", rprologCmd (cfg, baseArgs), #timeout cfg))
              else NONE

            (* Compile & run .rbc via runevm --heap-limit 536870912 if requested *)
            val compiledResOpt =
              if #mode cfg = "compiled" orelse #mode cfg = "both" then
                let
                  val rbc = workDir ^ "/prog.rbc"
                  val cRes = execTool (workDir, "compile", rprologCmd (cfg, baseArgs @ ["-o", rbc]), #timeout cfg)
                in
                  if #status cRes <> 0 then
                    SOME {status = #status cRes, stdout = "",
                          stderr = "compile failed: " ^ S.firstNonEmpty (workDir ^ "/compile.stderr")}
                  else
                    SOME (execTool (workDir, "compiled",
                            [S.fromRoot "bin/runevm", "--heap-limit", heapLimit, rbc], #timeout cfg))
                end
              else NONE

            fun checkStatus (label, res : {status : int, stdout : string, stderr : string}) : string option =
              if #status res = 124 then SOME (label ^ " timed out (" ^ Int.toString (#timeout cfg) ^ "s)")
              else if #status res <> 0 then
                SOME (label ^ " exited " ^ Int.toString (#status res) ^ ": " ^ trim (#stderr res))
              else NONE

            val primaryCheck =
              case (interpResOpt, compiledResOpt) of
                (SOME ir, SOME cr) =>
                  (case checkStatus ("WamInterp", ir) of
                     SOME e => SOME e
                   | NONE =>
                       (case checkStatus ("compiled", cr) of
                          SOME e => SOME e
                        | NONE =>
                            if #stdout ir <> #stdout cr then
                              SOME "WamInterp stdout differs from compiled runevm stdout"
                            else NONE))
              | (SOME ir, NONE) => checkStatus ("WamInterp", ir)
              | (NONE, SOME cr) => checkStatus ("compiled", cr)
              | (NONE, NONE) => SOME "no execution mode selected"
          in
            case primaryCheck of
              SOME err => VFail err
            | NONE =>
                let
                  val gotRaw =
                    case interpResOpt of
                      SOME ir => #stdout ir
                    | NONE => (case compiledResOpt of SOME cr => #stdout cr | NONE => "")
                  val gotNorm = normalizeOutput gotRaw
                in
                  if hasExpected then
                    let val exp = S.read expectedFile in
                      if gotRaw = exp orelse gotNorm = normalizeOutput exp then
                        VPass ("mode=" ^ #mode cfg ^ ", oracle=expected")
                      else
                        VFail ("output differs from " ^ expectedFile)
                    end
                  else
                    (* Live differential comparison against swipl and (for ISO) gprolog *)
                    let
                      val oraclesUsed : string list ref = ref []
                      val diffErr : string option ref = ref NONE

                      val () =
                        if swiplBin <> "" then
                          let
                            val dqPrefix = if swiMode then "" else "set_prolog_flag(double_quotes, codes), "
                            val swiGoal =
                              case entry of
                                EntryGoal g =>
                                  dqPrefix ^ "consult(" ^ prologQuoteAtom plPath ^ "), (" ^ g ^ "), halt."
                              | _ =>
                                  dqPrefix ^ "consult(" ^ prologQuoteAtom plPath ^ "), halt."
                            val rSwi = execTool (workDir, "swipl", [swiplBin, "-q", "-g", swiGoal], #timeout cfg)
                          in
                            if #status rSwi = 124 then
                              diffErr := SOME "swipl timed out"
                            else if #status rSwi <> 0 then
                              diffErr := SOME ("swipl exited " ^ Int.toString (#status rSwi) ^ ": " ^ trim (#stderr rSwi))
                            else
                              let val swiNorm = normalizeOutput (#stdout rSwi) in
                                if gotNorm = swiNorm then
                                  oraclesUsed := "swipl" :: !oraclesUsed
                                else
                                  diffErr := SOME "output differs from swipl"
                              end
                          end
                        else ()

                      val () =
                        if not (Option.isSome (!diffErr)) andalso not swiMode andalso gprologBin <> "" then
                          let
                            val gpCmd =
                              case entry of
                                EntryGoal g =>
                                  [gprologBin, "--consult-file", plPath, "--query-goal", g ^ ", halt"]
                              | _ =>
                                  [gprologBin, "--consult-file", plPath, "--query-goal", "halt"]
                            val rGp = execTool (workDir, "gprolog", gpCmd, #timeout cfg)
                          in
                            if #status rGp = 0 then
                              let val gpNorm = normalizeGprologOutput (#stdout rGp) in
                                if gotNorm = gpNorm then
                                  oraclesUsed := "gprolog" :: !oraclesUsed
                                else
                                  diffErr := SOME "output differs from gprolog"
                              end
                            else
                              (* GNU Prolog lacks Unicode >255 and unbounded IntInf (R4/R12);
                                 if swipl already agreed, record gprolog-na rather than false fail. *)
                              if not (null (!oraclesUsed)) then ()
                              else diffErr := SOME ("gprolog exited " ^ Int.toString (#status rGp))
                          end
                        else ()
                    in
                      case !diffErr of
                        SOME err => VFail err
                      | NONE =>
                          if null (!oraclesUsed) then
                            VPass ("mode=" ^ #mode cfg ^ ", oracle=self")
                          else
                            VPass ("mode=" ^ #mode cfg ^ ", oracles=" ^ String.concatWith "+" (List.rev (!oraclesUsed)))
                    end
                end
          end
    end

  fun main (args : string list) : unit =
    let
      val cfg = parseArgs args
    in
      if #help cfg then
        S.say usageText
      else
        let
          val () = if #dir cfg = "" then raise Usage "missing --dir DIR (try --help)" else ()
          val () = if S.exists (#dir cfg) then () else raise Usage ("corpus path does not exist: " ^ #dir cfg)
          val () = if S.exists (#rprolog cfg) then () else raise Usage ("rprolog not found: " ^ #rprolog cfg)
          val () = S.mkdirs (#out cfg)
          val swiplBin = probeBinary (#swipl cfg, ["swipl", "/usr/bin/swipl"])
          val gprologBin = probeBinary (#gprolog cfg, ["gprolog", "/usr/bin/gprolog"])
          val allItems = discoverFiles (#dir cfg)
          val suiteItems = filterBySuite (#suite cfg, allItems)
          val selected = filterByOne (#one cfg, suiteItems)
          val () = if null selected then raise Usage ("no .pl corpus files matched under " ^ #dir cfg) else ()

          val passCount = ref 0
          val failCount = ref 0
          val skipCount = ref 0

          fun runItem (rel, plPath) =
            case runOne (cfg, swiplBin, gprologBin, rel, plPath) of
              VPass info =>
                (passCount := !passCount + 1;
                 S.say ("PASS " ^ rel ^ " (" ^ info ^ ")\n"))
            | VFail reason =>
                (failCount := !failCount + 1;
                 S.say ("FAIL " ^ rel ^ ": " ^ reason ^ "\n"))
            | VSkip reason =>
                (skipCount := !skipCount + 1;
                 S.say ("SKIP " ^ rel ^ ": " ^ reason ^ "\n"))

          val () = List.app runItem selected
          val total = !passCount + !failCount + !skipCount
          val () =
            S.say ("plconf: " ^ Int.toString total ^ " total, "
                   ^ Int.toString (!passCount) ^ " pass, "
                   ^ Int.toString (!failCount) ^ " fail, "
                   ^ Int.toString (!skipCount) ^ " skip\n")
        in
          if !failCount > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
