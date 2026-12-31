(* Pure-SML 4-Tier Hybrid Multi-Oracle External Differential Conformance Runner
   for Rune's Google OR-Tools v10.0 combinatorial optimization, CP-SAT, Glop,
   PDLP, MathOpt, Vehicle Routing, Packing, and Scheduling stack
   (docs/plans/math/or-tools.md, D4, D11, P0.M6;
    docs/plans/math/or-tools/compat-oracle.md).

   Oracle Tiers (zero hardcoded host paths; env override + XDG + PATH lookup):
     Tier 1: Google OR-Tools Python Package (`ORTOOLS_PYTHON` ->
             `${XDG_DATA_HOME:-$HOME/.local/share}/rune-oracles/ortools-venv/bin/python`
             -> `python3` on `PATH` probed via `import ortools`)
     Tier 2: Independent Installed Local Solvers:
             - Z3 (`Z3_BIN` / `z3` on `PATH`)
             - CaDiCaL (`CADICAL_BIN` / `cadical` on `PATH` / `$HOME/.local/bin/cadical`)
             - Python Scientific Stack (`PYTHON_BIN` / `python3`:
               SciPy, NetworkX, SymPy, NumPy)
             - Soft-detected optional solvers (`minizinc`, `glpsol`, `cbc`)
     Tier 3: Built-in Mathematical Self-Verifiers (always active, incl. `--no-oracle`):
             `SatProof.{checkRup,checkDrat,checkLrat}`, `SatCore.verifyModel`,
             `SatPb.verifyPb`, `SatMax.evaluateCost`, `GraphFlowInt.isFeasibleFlow`,
             exact min-cost-flow complementary slackness, exact assignment duals,
             `FdDomain` / `AffineRelation` / `PiecewiseLinear` & CP solution verifiers
     Tier 4: Committed Offline Golden Fixtures (`tests/external/ortools/golden/*.tsv`,
             always active, incl. `--no-oracle`)

   CLI Options:
     --oracle-check      Strict: fail if a required live oracle for any selected
                         suite is unavailable or any check is skipped
     --require-oracles   Alias for --oracle-check
     --no-oracle         Offline-only: run Tier 3 self-verifiers + Tier 4 golden
                         fixtures + 31-directory ledger, skip external binary probes
     --only NAME         Run only suites matching pillar (`p0`..`p7`, `pillar0`..`pillar7`),
                         `ledger`, exact suite name, or suite name prefix
     --filter SUBSTR     Run only suites whose name or pillar contains SUBSTR
     --list              List all registered suites with pillar and oracle tiers
     --max-failures N    Cap detailed failure lines printed (default 40)
     --max-print N       Alias for --max-failures
     -v, --verbose       Print verbose per-check diagnostics
     -h, --help          Show usage *)

structure OrToolsConf : sig val run : string list -> unit end =
struct
  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText
  val withTempDir = ConfHarness.withTempDir

  val ii = IntInf.fromInt
  val z0 : IntInf.int = ii 0
  val z1 : IntInf.int = ii 1
  val z2 : IntInf.int = ii 2
  val int64Max : IntInf.int = IntInf.- (IntInf.pow (z2, 63), z1)
  val int64Min : IntInf.int = IntInf.~ (IntInf.pow (z2, 63))

  (* ---- General Formatting, Parsing, Shell, and TSV Helpers ---- *)

  fun isReadable (path : string) : bool = Sh.exists path

  fun isExecFile (path : string) : bool =
    not (Sh.isDir path)
    andalso (OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false)

  fun firstLine (s : string) : string =
    let
      val ls = List.filter (fn ln => trim ln <> "") (String.fields (fn c => c = #"\n") s)
    in
      case ls of
        [] => ""
      | h :: _ => trim h
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : int * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val rcPath = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath)
        ^ " >/dev/null 2>&1; echo $? >" ^ shQuote rcPath
      val _ = OS.Process.system full
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then readTextFile errPath else ""
      val rc =
        if isReadable rcPath then
          case Int.fromString (trim (readTextFile rcPath)) of
            SOME n => n
          | NONE => 255
        else 255
    in
      (rc, outTxt, errTxt)
    end

  fun parseKvPipe (s : string) : (string * string) list =
    List.mapPartial
      (fn ln =>
        let val t = trim ln
        in
          if t = "" then NONE
          else
            case String.fields (fn c => c = #"|") t of
              k :: rest => SOME (trim k, trim (String.concatWith "|" rest))
            | [] => NONE
        end)
      (String.fields (fn c => c = #"\n") s)

  fun findKv (kvs : (string * string) list, key : string) : string option =
    case List.find (fn (k, _) => k = key) kvs of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun intAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun intInfAscii (x : IntInf.int) : string =
    if IntInf.< (x, z0) then "-" ^ IntInf.toString (IntInf.~ x) else IntInf.toString x

  fun realAscii (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c)
      (Real.fmt (StringCvt.GEN (SOME 12)) x)

  fun parseIntOpt (s : string) : int option =
    Int.fromString (String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) (trim s))

  fun parseIntInfOpt (s : string) : IntInf.int option =
    IntInf.fromString (String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) (trim s))

  fun parseIntOrZero (s : string) : int =
    Option.getOpt (parseIntOpt s, 0)

  fun parseIntInfOrZero (s : string) : IntInf.int =
    Option.getOpt (parseIntInfOpt s, z0)

  fun fitsInt64 (x : IntInf.int) : bool =
    IntInf.>= (x, int64Min) andalso IntInf.<= (x, int64Max)

  fun splitOn (ch : char, s : string) : string list =
    String.fields (fn c => c = ch) s

  fun splitNonEmpty (ch : char, s : string) : string list =
    List.filter (fn x => x <> "") (List.map trim (splitOn (ch, s)))

  fun stripCR (s : string) : string =
    String.translate (fn #"\r" => "" | c => String.str c) s

  fun hasSubstr (haystack : string, needle : string) : bool =
    String.isSubstring needle haystack

  fun replaceCharWithStr (ch : char, rep : string, s : string) : string =
    String.translate (fn c => if c = ch then rep else String.str c) s

  fun goldenPath (file : string) : string =
    Sh.fromRoot ("tests/external/ortools/golden/" ^ file)

  (* Pure-ASCII TSV loader for Tier 4 golden fixtures (skips # comments, blank lines, and 1st header row). *)
  fun readTsvRows (file : string) : string list list option =
    let
      val p = goldenPath file
    in
      if not (isReadable p) then NONE
      else
        let
          val txt = stripCR (readTextFile p)
          val lines =
            List.filter
              (fn ln =>
                let val t = trim ln
                in t <> "" andalso not (String.isPrefix "#" t) end)
              (String.fields (fn c => c = #"\n") txt)
        in
          case lines of
            [] => SOME []
          | _ :: data =>
              SOME (List.map (fn ln => List.map trim (String.fields (fn c => c = #"\t") ln)) data)
        end
    end

  fun pyQuoteStr (s : string) : string =
    let
      fun esc c =
        case c of
          #"\\" => "\\\\"
        | #"'" => "\\'"
        | #"\n" => "\\n"
        | #"\r" => "\\r"
        | #"\t" => "\\t"
        | _ => String.str c
    in
      "'" ^ String.translate esc s ^ "'"
    end

  fun smtInt (x : IntInf.int) : string =
    if IntInf.< (x, z0) then "(- " ^ IntInf.toString (IntInf.~ x) ^ ")"
    else IntInf.toString x

  (* ---- Tier 1 & Tier 2 Local Binary Discovery & Probing (Zero Hardcoded Paths) ---- *)

  type oracle_probe = {
    tier : string,
    name : string,
    envVar : string,
    available : bool,
    optional : bool,
    binPath : string,
    version : string,
    note : string
  }

  type oracles = {
    ortoolsPy : oracle_probe,
    z3 : oracle_probe,
    cadical : oracle_probe,
    pythonSci : oracle_probe,
    hasNumpy : bool,
    hasScipy : bool,
    hasNetworkx : bool,
    hasSympy : bool,
    minizinc : oracle_probe,
    glpsol : oracle_probe,
    cbc : oracle_probe
  }

  fun resolveEnvOrPath (envVar : string, defaultTool : string) : string option =
    case OS.Process.getEnv envVar of
      SOME v =>
        let val t = trim v
        in
          if t = "" then ConfHarness.whichTool defaultTool
          else if CharVector.exists (fn c => c = #"/") t then
            if isExecFile t then SOME t else NONE
          else ConfHarness.whichTool t
        end
    | NONE => ConfHarness.whichTool defaultTool

  fun homeSubPath (rel : string) : string option =
    case OS.Process.getEnv "HOME" of
      SOME h =>
        let val ht = trim h
        in if ht = "" then NONE else SOME (joinPath (ht, rel)) end
    | NONE => NONE

  fun xdgDataHome () : string option =
    case OS.Process.getEnv "XDG_DATA_HOME" of
      SOME d =>
        let val dt = trim d
        in if dt <> "" then SOME dt else homeSubPath ".local/share" end
    | NONE => homeSubPath ".local/share"

  fun mkOfflineProbe (tier, name, envVar, optional) : oracle_probe = {
    tier = tier,
    name = name,
    envVar = envVar,
    available = false,
    optional = optional,
    binPath = "",
    version = "disabled (--no-oracle)",
    note = "OFFLINE"
  }

  fun offlineOracles () : oracles = {
    ortoolsPy = mkOfflineProbe ("Tier 1", "Python ortools", "ORTOOLS_PYTHON", false),
    z3        = mkOfflineProbe ("Tier 2", "Z3", "Z3_BIN", false),
    cadical   = mkOfflineProbe ("Tier 2", "CaDiCaL", "CADICAL_BIN", false),
    pythonSci = mkOfflineProbe ("Tier 2", "Python3(SciPy/NetworkX/SymPy/NumPy)", "PYTHON_BIN", false),
    hasNumpy = false,
    hasScipy = false,
    hasNetworkx = false,
    hasSympy = false,
    minizinc  = mkOfflineProbe ("Tier 2 (opt)", "MiniZinc", "MINIZINC_BIN", true),
    glpsol    = mkOfflineProbe ("Tier 2 (opt)", "GLPK glpsol", "GLPSOL_BIN", true),
    cbc       = mkOfflineProbe ("Tier 2 (opt)", "COIN-OR CBC", "CBC_BIN", true)
  }

  fun uniqueStrings (xs : string list) : string list =
    let
      fun go ([], acc) = List.rev acc
        | go (x :: rest, acc) =
            if x = "" orelse List.exists (fn y => y = x) acc then go (rest, acc)
            else go (rest, x :: acc)
    in
      go (xs, [])
    end

  fun probeOrtoolsPython (dir : string) : oracle_probe =
    let
      val envCand =
        case OS.Process.getEnv "ORTOOLS_PYTHON" of
          SOME v =>
            let val t = trim v
            in
              if t = "" then []
              else if CharVector.exists (fn c => c = #"/") t then
                if isExecFile t then [t] else []
              else
                (case ConfHarness.whichTool t of SOME p => [p] | NONE => [])
            end
        | NONE => []
      val venvCand =
        case xdgDataHome () of
          SOME dh =>
            let val p = joinPath (dh, "rune-oracles/ortools-venv/bin/python")
            in if isExecFile p then [p] else [] end
        | NONE => []
      val pathCand =
        case ConfHarness.whichTool "python3" of
          SOME p => [p]
        | NONE => []
      val candidates = uniqueStrings (envCand @ venvCand @ pathCand)
      val scriptPath = joinPath (dir, "probe_ortools.py")
      val code = String.concatWith "\n" [
        "import sys",
        "try:",
        "  import ortools",
        "  from ortools.sat.python import cp_model",
        "  from ortools.graph.python import max_flow, min_cost_flow, linear_sum_assignment",
        "  ver = getattr(ortools, '__version__', 'unknown')",
        "  print('ORTOOLS_VER|ortools ' + str(ver) + f' (Python {sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro})')",
        "except Exception as e:",
        "  print('ORTOOLS_ERR|' + str(e))",
        "  sys.exit(1)"
      ] ^ "\n"
      val () = writeTextFile (scriptPath, code)

      fun tryAll ([], idx, lastErr) =
            {tier = "Tier 1", name = "Python ortools", envVar = "ORTOOLS_PYTHON",
             available = false, optional = false, binPath = "",
             version = "missing",
             note = if lastErr = "" then
                      "no python with import ortools (run scripts/setup-ortools-oracle.sh)"
                    else lastErr ^ " (run scripts/setup-ortools-oracle.sh)"}
        | tryAll (bin :: rest, idx, _) =
            let
              val (rc, out, err) =
                runShellCapture (dir, "probe_ort_" ^ Int.toString idx,
                  shQuote bin ^ " " ^ shQuote scriptPath ^ " < /dev/null")
              val kvs = parseKvPipe out
            in
              case (rc, findKv (kvs, "ORTOOLS_VER")) of
                (0, SOME v) =>
                  {tier = "Tier 1", name = "Python ortools", envVar = "ORTOOLS_PYTHON",
                   available = true, optional = false, binPath = bin,
                   version = v, note = "LIVE (" ^ bin ^ ")"}
              | _ =>
                  let
                    val reason =
                      case findKv (kvs, "ORTOOLS_ERR") of
                        SOME m => m
                      | NONE => firstLine (err ^ "\n" ^ out)
                  in
                    tryAll (rest, idx + 1, "tried " ^ bin ^ ": " ^ reason)
                  end
            end
    in
      tryAll (candidates, 0, "")
    end

  fun probeZ3 (dir : string) : oracle_probe =
    case resolveEnvOrPath ("Z3_BIN", "z3") of
      NONE =>
        {tier = "Tier 2", name = "Z3", envVar = "Z3_BIN",
         available = false, optional = false, binPath = "",
         version = "missing", note = "z3 not in Z3_BIN or PATH"}
    | SOME bin =>
        let
          val (rc, out, err) =
            runShellCapture (dir, "probe_z3", shQuote bin ^ " --version < /dev/null")
          val ver = firstLine out
        in
          if rc = 0 andalso ver <> "" then
            {tier = "Tier 2", name = "Z3", envVar = "Z3_BIN",
             available = true, optional = false, binPath = bin,
             version = ver, note = "LIVE (" ^ bin ^ ")"}
          else
            {tier = "Tier 2", name = "Z3", envVar = "Z3_BIN",
             available = false, optional = false, binPath = bin,
             version = "probe-failed",
             note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  fun probeCadical (dir : string) : oracle_probe =
    let
      val binOpt =
        case resolveEnvOrPath ("CADICAL_BIN", "cadical") of
          SOME p => SOME p
        | NONE =>
            (case homeSubPath ".local/bin/cadical" of
               SOME p => if isExecFile p then SOME p else NONE
             | NONE => NONE)
    in
      case binOpt of
        NONE =>
          {tier = "Tier 2", name = "CaDiCaL", envVar = "CADICAL_BIN",
           available = false, optional = false, binPath = "",
           version = "missing",
           note = "cadical not in CADICAL_BIN, PATH, or $HOME/.local/bin/cadical"}
      | SOME bin =>
          let
            val (rc, out, err) =
              runShellCapture (dir, "probe_cadical", shQuote bin ^ " --version < /dev/null")
            val ver = firstLine out
          in
            if rc = 0 andalso ver <> "" then
              {tier = "Tier 2", name = "CaDiCaL", envVar = "CADICAL_BIN",
               available = true, optional = false, binPath = bin,
               version = "CaDiCaL " ^ ver, note = "LIVE (" ^ bin ^ ")"}
            else
              {tier = "Tier 2", name = "CaDiCaL", envVar = "CADICAL_BIN",
               available = false, optional = false, binPath = bin,
               version = "probe-failed",
               note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
          end
    end

  fun probePythonSci (dir : string) : oracle_probe * bool * bool * bool * bool =
    case resolveEnvOrPath ("PYTHON_BIN", "python3") of
      NONE =>
        ({tier = "Tier 2", name = "Python3(SciPy/NetworkX/SymPy/NumPy)", envVar = "PYTHON_BIN",
          available = false, optional = false, binPath = "",
          version = "missing", note = "python3 not in PYTHON_BIN or PATH"},
         false, false, false, false)
    | SOME bin =>
        let
          val scriptPath = joinPath (dir, "probe_pysci.py")
          val code = String.concatWith "\n" [
            "import sys",
            "pkgs = []",
            "flags = {}",
            "for mod, lbl in [('numpy','NumPy'),('scipy','SciPy'),('networkx','NetworkX'),('sympy','SymPy')]:",
            "  try:",
            "    m = __import__(mod)",
            "    flags[mod] = '1'",
            "    pkgs.append(lbl + ' ' + getattr(m, '__version__', '?'))",
            "  except Exception:",
            "    flags[mod] = '0'",
            "ver = f'Python {sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro} (' + ', '.join(pkgs) + ')'",
            "print('PYSCI_VER|' + ver)",
            "print('HAS_NP|' + flags['numpy'])",
            "print('HAS_SP|' + flags['scipy'])",
            "print('HAS_NX|' + flags['networkx'])",
            "print('HAS_SYM|' + flags['sympy'])"
          ] ^ "\n"
          val () = writeTextFile (scriptPath, code)
          val (rc, out, err) =
            runShellCapture (dir, "probe_pysci", shQuote bin ^ " " ^ shQuote scriptPath ^ " < /dev/null")
          val kvs = parseKvPipe out
          val hasNp = findKv (kvs, "HAS_NP") = SOME "1"
          val hasSp = findKv (kvs, "HAS_SP") = SOME "1"
          val hasNx = findKv (kvs, "HAS_NX") = SOME "1"
          val hasSym = findKv (kvs, "HAS_SYM") = SOME "1"
        in
          case (rc, findKv (kvs, "PYSCI_VER")) of
            (0, SOME v) =>
              let val ok = hasSp andalso hasNx
              in
                ({tier = "Tier 2", name = "Python3(SciPy/NetworkX/SymPy/NumPy)", envVar = "PYTHON_BIN",
                  available = ok, optional = false, binPath = bin,
                  version = v,
                  note = if ok then "LIVE (" ^ bin ^ ")"
                         else "missing scipy or networkx in " ^ bin},
                 hasNp, hasSp, hasNx, hasSym)
              end
          | _ =>
              ({tier = "Tier 2", name = "Python3(SciPy/NetworkX/SymPy/NumPy)", envVar = "PYTHON_BIN",
                available = false, optional = false, binPath = bin,
                version = "probe-failed",
                note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)},
               false, false, false, false)
        end

  fun probeOptionalTool (dir : string, name : string, envVar : string, tool : string, flag : string) : oracle_probe =
    case resolveEnvOrPath (envVar, tool) of
      NONE =>
        {tier = "Tier 2 (opt)", name = name, envVar = envVar,
         available = false, optional = true, binPath = "",
         version = "not installed", note = "OPTIONAL NOT INSTALLED"}
    | SOME bin =>
        let
          val (rc, out, err) =
            runShellCapture (dir, "probe_opt_" ^ tool, shQuote bin ^ " " ^ flag ^ " < /dev/null")
          val ver = firstLine (out ^ "\n" ^ err)
        in
          if rc = 0 then
            {tier = "Tier 2 (opt)", name = name, envVar = envVar,
             available = true, optional = true, binPath = bin,
             version = if ver = "" then tool else ver,
             note = "OPTIONAL LIVE (" ^ bin ^ ")"}
          else
            {tier = "Tier 2 (opt)", name = name, envVar = envVar,
             available = false, optional = true, binPath = bin,
             version = "probe-failed", note = "OPTIONAL UNAVAILABLE"}
        end

  fun probeAllOracles (dir : string) : oracles =
    let
      val ortP = probeOrtoolsPython dir
      val z3P = probeZ3 dir
      val cadP = probeCadical dir
      val (sciP, hasNp, hasSp, hasNx, hasSym) = probePythonSci dir
      val mzP = probeOptionalTool (dir, "MiniZinc", "MINIZINC_BIN", "minizinc", "--version")
      val glpP = probeOptionalTool (dir, "GLPK glpsol", "GLPSOL_BIN", "glpsol", "--version")
      val cbcP = probeOptionalTool (dir, "COIN-OR CBC", "CBC_BIN", "cbc", "-quit")
    in
      {ortoolsPy = ortP, z3 = z3P, cadical = cadP, pythonSci = sciP,
       hasNumpy = hasNp, hasScipy = hasSp, hasNetworkx = hasNx, hasSympy = hasSym,
       minizinc = mzP, glpsol = glpP, cbc = cbcP}
    end

  (* ---- Runner Context & Oracle Execution Helpers ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    workDir : string,
    oracles : oracles,
    verbose : bool,
    onlyFilter : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    skipN : int ref,
    totalN : int ref
  }

  fun recordCheck (c : ctx, name : string, ok : bool, detail : string) : unit =
    (#totalN c := !(#totalN c) + 1;
     if ok then
       (ConfHarness.recordPass (#tally c, name);
        if #verbose c then
          print ("  PASS " ^ name ^ (if detail = "" then "" else " (" ^ detail ^ ")") ^ "\n")
        else ())
     else
       ConfHarness.recordFail (#tally c, name, detail))

  fun recordSkippedOracle (c : ctx, name : string, reason : string) : unit =
    (#totalN c := !(#totalN c) + 1;
     if #strictOracle c then
       ConfHarness.recordFail (#tally c, name, "strict --oracle-check: " ^ reason)
     else
       (#skipN c := !(#skipN c) + 1;
        ConfHarness.recordSkip (#tally c, name, reason);
        if #verbose c then
          print ("  SKIP " ^ name ^ " (" ^ reason ^ ")\n")
        else ()))

  fun runPythonWithBin (c : ctx, bin : string, tag : string, bodyLines : string list)
      : bool * (string * string) list * string =
    let
      val scriptPath = joinPath (#workDir c, tag ^ ".py")
      val script = String.concatWith "\n" (bodyLines @ ["print('PY_DONE|ok')"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_py", shQuote bin ^ " " ^ shQuote scriptPath ^ " < /dev/null")
      val kvs = parseKvPipe out
      val doneOk = findKv (kvs, "PY_DONE") = SOME "ok"
      fun lastNonEmpty s =
        let
          val ls = List.filter (fn l => trim l <> "") (String.fields (fn ch => ch = #"\n") s)
        in
          case List.rev ls of
            [] => ""
          | l :: _ => trim l
        end
    in
      if rc = 0 andalso doneOk then (true, kvs, "Python OK")
      else (false, kvs, "Python failed (rc=" ^ Int.toString rc ^ "): " ^ lastNonEmpty (err ^ "\n" ^ out))
    end

  fun runOrtoolsPy (c : ctx, tag : string, bodyLines : string list)
      : bool * (string * string) list * string =
    runPythonWithBin (c, #binPath (#ortoolsPy (#oracles c)), tag, bodyLines)

  fun runPythonSci (c : ctx, tag : string, bodyLines : string list)
      : bool * (string * string) list * string =
    runPythonWithBin (c, #binPath (#pythonSci (#oracles c)), tag, bodyLines)

  (* Extract the integer value of `(get-value (obj))` from Z3 output, handling `((obj 5))` and `((obj (- 5)))`. *)
  fun parseZ3ObjValue (out : string) : IntInf.int option =
    let
      val toks =
        String.tokens (fn c => Char.isSpace c orelse c = #"(" orelse c = #")") out
      fun scan [] = NONE
        | scan ("obj" :: "-" :: num :: _) =
            Option.map IntInf.~ (parseIntInfOpt num)
        | scan ("obj" :: num :: _) =
            parseIntInfOpt num
        | scan (_ :: rest) = scan rest
    in
      scan toks
    end

  fun runZ3Smt2 (c : ctx, tag : string, smtLines : string list) : int * string * string =
    let
      val bin = #binPath (#z3 (#oracles c))
      val smtPath = joinPath (#workDir c, tag ^ ".smt2")
      val () = writeTextFile (smtPath, String.concatWith "\n" smtLines ^ "\n")
    in
      runShellCapture (#workDir c, tag ^ "_z3", shQuote bin ^ " " ^ shQuote smtPath ^ " < /dev/null")
    end

  (* Python compatibility helpers for OR-Tools CP-SAT v9.x & v10.0. *)
  val pyCpCompatLines : string list = [
    "from ortools.sat.python import cp_model",
    "def cp_call(obj, snake, pascal, *args, **kwargs):",
    "  fn = getattr(obj, snake, None)",
    "  if fn is None: fn = getattr(obj, pascal)",
    "  return fn(*args, **kwargs)",
    "def cp_obj_val(solver):",
    "  v = getattr(solver, 'objective_value', None)",
    "  if v is not None and not callable(v): return int(round(v))",
    "  return int(round(solver.ObjectiveValue()))",
    "def cp_val(solver, var):",
    "  return int(cp_call(solver, 'value', 'Value', var))",
    "class SolCounter(cp_model.CpSolverSolutionCallback):",
    "  def __init__(self):",
    "    super().__init__()",
    "    self.count = 0",
    "  def on_solution_callback(self):",
    "    self.count += 1"
  ]

  (* ====================================================================== *)
  (* Suite 1: ledger (31-Directory Google OR-Tools v10.0 Completeness Check) *)
  (* ====================================================================== *)

  datatype ledger_status =
      InScopeMath
    | MappedExisting
    | ExcludedPlatform

  type ledger_entry = {
    dir : string,
    status : ledger_status,
    l1Libs : string list,
    compatSlice : string,
    pillars : string list,
    subRoadmaps : string list
  }

  val ortoolsV10Ledger : ledger_entry list = [
    {dir = "algorithms", status = InScopeMath,
     l1Libs = ["lib/collections", "lib/math/opt", "lib/math/combopt"],
     compatSlice = "OrToolsCombOpt", pillars = ["P0", "P6"],
     subRoadmaps = ["docs/plans/math/or-tools.md", "docs/plans/math/or-tools/combopt.md"]},
    {dir = "base", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "bop", status = InScopeMath,
     l1Libs = ["lib/math/cpsat"],
     compatSlice = "OrToolsSat", pillars = ["P3"],
     subRoadmaps = ["docs/plans/math/or-tools/cpsat-globals.md"]},
    {dir = "constraint_solver", status = MappedExisting,
     l1Libs = ["lib/fd", "lib/math/routing"],
     compatSlice = "OrToolsCp", pillars = ["P0", "P5"],
     subRoadmaps = ["docs/plans/math/or-tools.md", "docs/plans/math/or-tools/routing.md"]},
    {dir = "copts", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "cpp", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "dotnet", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "doxygen", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "flatzinc", status = InScopeMath,
     l1Libs = ["lib/math/cpsat"],
     compatSlice = "OrToolsFlatZinc", pillars = ["P3"],
     subRoadmaps = ["docs/plans/math/or-tools/cpsat-globals.md"]},
    {dir = "glop", status = InScopeMath,
     l1Libs = ["lib/math/opt"],
     compatSlice = "OrToolsLp", pillars = ["P1"],
     subRoadmaps = ["docs/plans/math/or-tools/glop-pdlp.md"]},
    {dir = "graph", status = InScopeMath,
     l1Libs = ["lib/graph", "lib/graph/exact", "lib/math/comb"],
     compatSlice = "OrToolsGraph", pillars = ["P0"],
     subRoadmaps = ["docs/plans/math/or-tools.md"]},
    {dir = "gurobi", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "init", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "java", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "javatests", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "julia", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "linear_solver", status = InScopeMath,
     l1Libs = ["lib/math/opt", "lib/math/opt/io", "lib/math/combopt"],
     compatSlice = "OrToolsMathOpt", pillars = ["P1", "P4"],
     subRoadmaps = ["docs/plans/math/or-tools/glop-pdlp.md", "docs/plans/math/or-tools/mathopt.md"]},
    {dir = "lp_data", status = InScopeMath,
     l1Libs = ["lib/math/opt", "lib/math/opt/io"],
     compatSlice = "OrToolsLp", pillars = ["P1"],
     subRoadmaps = ["docs/plans/math/or-tools/glop-pdlp.md"]},
    {dir = "math_opt", status = InScopeMath,
     l1Libs = ["lib/math/opt", "lib/math/opt/io", "lib/math/combopt"],
     compatSlice = "OrToolsMathOpt", pillars = ["P4"],
     subRoadmaps = ["docs/plans/math/or-tools/mathopt.md"]},
    {dir = "model_builder", status = InScopeMath,
     l1Libs = ["lib/math/opt", "lib/math/combopt"],
     compatSlice = "OrToolsMathOpt", pillars = ["P4"],
     subRoadmaps = ["docs/plans/math/or-tools/mathopt.md"]},
    {dir = "packing", status = InScopeMath,
     l1Libs = ["lib/math/combopt", "lib/math/combopt/io"],
     compatSlice = "OrToolsCombOpt", pillars = ["P6"],
     subRoadmaps = ["docs/plans/math/or-tools/combopt.md"]},
    {dir = "pdlp", status = InScopeMath,
     l1Libs = ["lib/math/opt", "lib/math/opt/io"],
     compatSlice = "OrToolsLp", pillars = ["P1"],
     subRoadmaps = ["docs/plans/math/or-tools/glop-pdlp.md"]},
    {dir = "port", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "python", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "routing", status = InScopeMath,
     l1Libs = ["lib/math/routing", "lib/math/routing/io"],
     compatSlice = "OrToolsRouting", pillars = ["P5"],
     subRoadmaps = ["docs/plans/math/or-tools/routing.md"]},
    {dir = "sat", status = InScopeMath,
     l1Libs = ["lib/logic/sat", "lib/math/cpsat", "lib/math/cpsat/io"],
     compatSlice = "OrToolsSat", pillars = ["P0", "P2", "P3"],
     subRoadmaps = ["docs/plans/math/or-tools.md",
                    "docs/plans/math/or-tools/cpsat-core.md",
                    "docs/plans/math/or-tools/cpsat-globals.md"]},
    {dir = "scheduling", status = InScopeMath,
     l1Libs = ["lib/math/combopt", "lib/math/combopt/io"],
     compatSlice = "OrToolsCombOpt", pillars = ["P6"],
     subRoadmaps = ["docs/plans/math/or-tools/combopt.md"]},
    {dir = "service", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "set_cover", status = InScopeMath,
     l1Libs = ["lib/math/combopt", "lib/math/combopt/io"],
     compatSlice = "OrToolsCombOpt", pillars = ["P6"],
     subRoadmaps = ["docs/plans/math/or-tools/combopt.md"]},
    {dir = "third_party_solvers", status = ExcludedPlatform,
     l1Libs = [], compatSlice = "", pillars = [], subRoadmaps = []},
    {dir = "util", status = InScopeMath,
     l1Libs = ["lib/fd", "lib/math/opt", "lib/collections", "lib/math/combopt"],
     compatSlice = "OrToolsUtil", pillars = ["P0", "P6"],
     subRoadmaps = ["docs/plans/math/or-tools.md", "docs/plans/math/or-tools/combopt.md"]}
  ]

  fun stripSmlComments (src : string) : string =
    let
      val n = String.size src
      fun go (i, depth, acc) =
        if i >= n then String.implode (List.rev acc)
        else if i + 1 < n andalso String.sub (src, i) = #"(" andalso String.sub (src, i + 1) = #"*" then
          go (i + 2, depth + 1, acc)
        else if depth > 0 andalso i + 1 < n andalso String.sub (src, i) = #"*" andalso String.sub (src, i + 1) = #")" then
          go (i + 2, depth - 1, acc)
        else if depth > 0 then
          go (i + 1, depth, acc)
        else
          go (i + 1, 0, String.sub (src, i) :: acc)
    in
      go (0, 0, [])
    end

  fun suiteLedger (c : ctx) : unit =
    let
      val nTotal = List.length ortoolsV10Ledger
      val nInScope = List.length (List.filter (fn e => #status e = InScopeMath) ortoolsV10Ledger)
      val nMapped = List.length (List.filter (fn e => #status e = MappedExisting) ortoolsV10Ledger)
      val nExcl = List.length (List.filter (fn e => #status e = ExcludedPlatform) ortoolsV10Ledger)
      val dirs = List.map #dir ortoolsV10Ledger
      fun hasDup [] = false
        | hasDup (x :: xs) = List.exists (fn y => y = x) xs orelse hasDup xs
      val () = recordCheck (c, "ledger/counts/31-directories-unique",
        nTotal = 31 andalso not (hasDup dirs),
        "total=" ^ Int.toString nTotal)
      val () = recordCheck (c, "ledger/counts/16-inscope-1-mapped-14-excl",
        nInScope = 16 andalso nMapped = 1 andalso nExcl = 14
        andalso (nInScope + nMapped + nExcl = 31),
        "InScope=" ^ Int.toString nInScope ^ " Mapped=" ^ Int.toString nMapped ^ " Excl=" ^ Int.toString nExcl)

      (* Verify docs/plans/math/or-tools.md documents every one of the 31 directories *)
      val masterPath = Sh.fromRoot "docs/plans/math/or-tools.md"
      val masterTxtOpt = if isReadable masterPath then SOME (readTextFile masterPath) else NONE
      val () = recordCheck (c, "ledger/doc/master-roadmap-exists",
        Option.isSome masterTxtOpt, masterPath)
      val () =
        case masterTxtOpt of
          NONE => ()
        | SOME txt =>
            List.app (fn e =>
              let
                val rowTag = "| `" ^ #dir e ^ "` |"
                val inDoc = hasSubstr (txt, rowTag)
                val mappingOk =
                  case #status e of
                    ExcludedPlatform => true
                  | _ =>
                      not (List.null (#l1Libs e))
                      andalso #compatSlice e <> ""
                      andalso not (List.null (#pillars e))
                      andalso List.all (fn rp => isReadable (Sh.fromRoot rp)) (#subRoadmaps e)
              in
                recordCheck (c, "ledger/dir/" ^ #dir e,
                  inDoc andalso mappingOk,
                  "inDoc=" ^ Bool.toString inDoc ^ " compat=" ^ #compatSlice e)
              end) ortoolsV10Ledger

      (* Verify Pillar 0 Layer 1 libraries and lib/compat/ortools/base files exist on disk *)
      val p0Libs = [
        "lib/logic/sat",
        "lib/fd",
        "lib/graph",
        "lib/graph/exact",
        "lib/collections",
        "lib/math/opt",
        "lib/compat/ortools/base"
      ]
      val () = List.app (fn lb =>
        recordCheck (c, "ledger/p0-lib/" ^ lb,
          isReadable (Sh.fromRoot (lb ^ "/library.build")),
          lb ^ "/library.build")) p0Libs

      val p0Sigs = [
        "lib/logic/sat/sat_error_sig.sml",
        "lib/logic/sat/sat_core_sig.sml",
        "lib/logic/sat/sat_pb_sig.sml",
        "lib/logic/sat/sat_max_sig.sml",
        "lib/logic/sat/sat_proof_sig.sml",
        "lib/fd/fd_domain_sig.sml",
        "lib/fd/affine_relation_sig.sml",
        "lib/fd/fd_solver_sig.sml",
        "lib/graph/graph_flow_int_sig.sml",
        "lib/graph/graph_match_int_sig.sml",
        "lib/graph/exact/graph_exact_sig.sml",
        "lib/graph/graph_path_sig.sml",
        "lib/collections/fenwick_tree_sig.sml",
        "lib/collections/segment_tree_sig.sml",
        "lib/collections/sparse_table_sig.sml",
        "lib/math/opt/piecewise_linear_sig.sml",
        "lib/compat/ortools/base/ortools_graph_sig.sml",
        "lib/compat/ortools/base/ortools_util_sig.sml",
        "lib/compat/ortools/base/ortools_cp_sig.sml"
      ]
      val () = recordCheck (c, "ledger/p0-sigs/all-present",
        List.all (fn sf => isReadable (Sh.fromRoot sf)) p0Sigs,
        Int.toString (List.length p0Sigs) ^ " Pillar 0 signature files")

      (* Strict per-vendor isolation on lib/compat/ortools/base *)
      val baseDir = Sh.fromRoot "lib/compat/ortools/base"
      val () =
        if not (Sh.isDir baseDir) then
          recordCheck (c, "ledger/isolation/base", false, "missing " ^ baseDir)
        else
          let
            val files = Sh.entries baseDir
            fun scan [] = (true, "clean (" ^ Int.toString (List.length files) ^ " files)")
              | scan (f :: fs) =
                  let
                    val full = joinPath (baseDir, f)
                    val isCheck = (f = "library.build" orelse String.isSuffix ".sml" f)
                  in
                    if not isCheck orelse Sh.isDir full then scan fs
                    else
                      let val txt = stripSmlComments (readTextFile full)
                      in
                        if hasSubstr (txt, "compat/pari")
                           orelse hasSubstr (txt, "compat/magma")
                           orelse hasSubstr (txt, "compat/nag") then
                          (false, "forbidden cross-vendor compat ref in " ^ full)
                        else scan fs
                      end
                  end
            val (ok, msg) = scan files
          in
            recordCheck (c, "ledger/isolation/base", ok, msg)
          end

      (* Provisioning script exists and contains no hardcoded user home paths *)
      val setupPath = Sh.fromRoot "scripts/setup-ortools-oracle.sh"
      val () =
        if not (isReadable setupPath) then
          recordCheck (c, "ledger/oracle-script/present", false, "missing " ^ setupPath)
        else
          let
            val stxt = readTextFile setupPath
          in
            recordCheck (c, "ledger/oracle-script/zero-hardcoded-paths",
              not (hasSubstr (stxt, "/" ^ "home/")) andalso hasSubstr (stxt, "XDG_DATA_HOME"),
              setupPath)
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 2: p0-sat (CDCL SAT + RUP/DRAT/LRAT + Assumptions vs CaDiCaL/Z3) *)
  (* ====================================================================== *)

  fun mkClause (lits : int list) : SatCore.clause = Vector.fromList lits

  fun mkCnf (nv : int, cls : int list list) : SatCore.cnf =
    {numVars = nv, clauses = Vector.fromList (List.map mkClause cls)}

  (* Deterministic SplitMix64 random 3-SAT generator near phase transition *)
  fun mkRandom3Sat (seed0 : Word64.word, numVars : int, numClauses : int) : SatCore.cnf =
    let
      val state = ref seed0
      fun nextW () : Word64.word =
        let
          val x0 = Word64.+ (!state, 0wx9e3779b97f4a7c15)
          val () = state := x0
          val x1 = Word64.* (Word64.xorb (x0, Word64.>> (x0, 0w30)), 0wxbf58476d1ce4e5b9)
          val x2 = Word64.* (Word64.xorb (x1, Word64.>> (x1, 0w27)), 0wx94d049bb133111eb)
        in
          Word64.xorb (x2, Word64.>> (x2, 0w31))
        end
      fun pickLit () : int =
        let
          val w = nextW ()
          val v = Word64.toInt (Word64.mod (w, Word64.fromInt numVars)) + 1
          val neg = Word64.andb (Word64.>> (w, 0w16), 0w1) = 0w1
        in
          if neg then ~v else v
        end
      fun pickClause () : SatCore.clause =
        let
          val l1 = pickLit ()
          fun pickOther banned =
            let val l = pickLit ()
            in if List.exists (fn b => Int.abs b = Int.abs l) banned then pickOther banned else l end
          val l2 = pickOther [l1]
          val l3 = pickOther [l1, l2]
        in
          Vector.fromList [l1, l2, l3]
        end
    in
      {numVars = numVars, clauses = Vector.tabulate (numClauses, fn _ => pickClause ())}
    end

  fun suiteP0Sat (c : ctx) : unit =
    let
      fun mkOpts (inproc, pm) : SatCore.options = {
        restarts = SatCore.GlucoseLbd {window = 40, ratio = 0.8},
        inprocessing = inproc,
        phaseSaving = true,
        proofMode = pm,
        limits = SatCore.defaultLimits
      }

      (* Tier 4 + Tier 3: Golden CNF fixtures *)
      val goldenCnfs : (string * string * SatCore.cnf) list =
        case readTsvRows "p0_sat_pb_maxsat.tsv" of
          NONE =>
            (recordCheck (c, "p0-sat/golden/load", false, "missing p0_sat_pb_maxsat.tsv");
             [])
        | SOME rows =>
            List.mapPartial (fn cols =>
              case cols of
                [id, "cnf", status, _, payload, _] =>
                  let
                    val dimacsTxt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                    val cnf = SatCore.parseDimacs SatCore.defaultLimits dimacsTxt
                    val rtTxt = SatCore.formatDimacs cnf
                    val cnfRt = SatCore.parseDimacs SatCore.defaultLimits rtTxt
                    val () = recordCheck (c, "p0-sat/golden/dimacs-rt/" ^ id,
                      #numVars cnfRt = #numVars cnf
                      andalso Vector.length (#clauses cnfRt) = Vector.length (#clauses cnf),
                      "vars=" ^ Int.toString (#numVars cnf))
                    val resIn = SatCore.solve (mkOpts (true, SatCore.LogNone)) cnf
                    val resNo = SatCore.solve (mkOpts (false, SatCore.LogNone)) cnf
                    fun verdictStr (SatCore.Sat _) = "SAT"
                      | verdictStr (SatCore.Unsat _) = "UNSAT"
                      | verdictStr (SatCore.Unknown _) = "UNKNOWN"
                    val () = recordCheck (c, "p0-sat/golden/verdict/" ^ id,
                      verdictStr resIn = status andalso verdictStr resNo = status,
                      "inproc=" ^ verdictStr resIn ^ " noInproc=" ^ verdictStr resNo ^ " exp=" ^ status)
                    val () =
                      case (status, resIn, resNo) of
                        ("SAT", SatCore.Sat {model = m1, ...}, SatCore.Sat {model = m2, ...}) =>
                          recordCheck (c, "p0-sat/tier3/verify-model/" ^ id,
                            SatCore.verifyModel (cnf, m1) andalso SatCore.verifyModel (cnf, m2),
                            "verifyModel both modes")
                      | ("UNSAT", _, _) =>
                          let
                            val rupOk =
                              case SatCore.solve (mkOpts (false, SatCore.LogRup)) cnf of
                                SatCore.Unsat {proof = SatCore.ProofRup pf, ...} =>
                                  (case SatProof.checkRup (cnf, pf) of SatProof.Valid _ => true | _ => false)
                              | _ => false
                            val dratOk =
                              case SatCore.solve (mkOpts (true, SatCore.LogDrat)) cnf of
                                SatCore.Unsat {proof = SatCore.ProofDrat steps, ...} =>
                                  let
                                    val dratTxt = SatProof.formatDrat steps
                                    val parsed = SatProof.parseDrat SatCore.defaultLimits dratTxt
                                  in
                                    (case SatProof.checkDrat (cnf, parsed) of SatProof.Valid _ => true | _ => false)
                                  end
                              | _ => false
                            val lratOk =
                              case SatCore.solve (mkOpts (true, SatCore.LogLrat)) cnf of
                                SatCore.Unsat {proof = SatCore.ProofLrat steps, ...} =>
                                  let
                                    val lratTxt = SatProof.formatLrat steps
                                    val parsed = SatProof.parseLrat SatCore.defaultLimits lratTxt
                                  in
                                    (case SatProof.checkLrat (cnf, parsed) of SatProof.Valid _ => true | _ => false)
                                  end
                              | _ => false
                          in
                            recordCheck (c, "p0-sat/tier3/proofs-rup-drat-lrat/" ^ id,
                              rupOk andalso dratOk andalso lratOk,
                              "rup=" ^ Bool.toString rupOk ^ " drat=" ^ Bool.toString dratOk ^ " lrat=" ^ Bool.toString lratOk)
                          end
                      | _ => ()
                  in
                    SOME (id, status, cnf)
                  end
              | _ => NONE) rows

      (* Tier 3: Incremental assumptions, UNSAT core minimality/soundness, and simplify *)
      val incBase = mkCnf (5, [[~1, 2], [~2, 3], [~3, ~4], [4, 5]])
      val st0 = SatCore.fromCnf SatCore.defaultOptions incBase
      val st1 = SatCore.addClause (mkClause [~5, ~1], st0)
      val assumpSat = SatCore.solveWithAssumptions ([1, ~4], st0)
      val () = recordCheck (c, "p0-sat/tier3/assumptions-sat",
        case assumpSat of
          SatCore.Sat {model, ...} =>
            SatCore.verifyModel (mkCnf (5, [[~1, 2], [~2, 3], [~3, ~4], [4, 5], [1], [~4]]), model)
        | _ => false,
        "incremental assumptions SAT")

      val assumpUnsat = SatCore.solveWithAssumptions ([1, 4, 5], st0)
      val () = recordCheck (c, "p0-sat/tier3/assumptions-unsat-core",
        case assumpUnsat of
          SatCore.Unsat {core, ...} =>
            not (List.null core)
            andalso List.all (fn l => List.exists (fn a => a = l) [1, 4, 5]) core
            andalso (case SatCore.solve SatCore.defaultOptions
                       {numVars = 5,
                        clauses = Vector.concat [#clauses incBase,
                                                 Vector.fromList (List.map (fn l => mkClause [l]) core)]} of
                       SatCore.Unsat _ => true
                     | _ => false)
        | _ => false,
        "UNSAT core is sound subset of assumptions")

      (* Immutability check: st0 unaffected by st1 *)
      val () = recordCheck (c, "p0-sat/tier3/incremental-immutability",
        case (SatCore.solveWithAssumptions ([1, 5], st0),
              SatCore.solveWithAssumptions ([1, 5], st1)) of
          (SatCore.Sat _, SatCore.Unsat _) => true
        | _ => false,
        "st0 remains SAT while st1 is UNSAT under [1, 5]")

      val simpCnf = SatCore.simplify SatCore.defaultOptions (mkCnf (4, [[1], [~1, 2], [2, 3], [~2, 4]]))
      val () = recordCheck (c, "p0-sat/tier3/simplify-preserves-sat",
        case SatCore.solve SatCore.defaultOptions simpCnf of
          SatCore.Sat {model, ...} => SatCore.verifyModel (simpCnf, model)
        | _ => false,
        "simplify SAT preserved")

      (* Deterministic random 3-SAT phase transition suite with Tier 3 LRAT/model checks *)
      val randCases : (string * string * SatCore.cnf) list =
        List.tabulate (8, fn i =>
          let
            val id = "Rand3Sat_" ^ Int.toString i
            val cnf = mkRandom3Sat (Word64.fromInt (202612 + i * 97), 24, 102)
            val res = SatCore.solve (mkOpts (true, SatCore.LogLrat)) cnf
            val (verdict, okSelf) =
              case res of
                SatCore.Sat {model, ...} => ("SAT", SatCore.verifyModel (cnf, model))
              | SatCore.Unsat {proof = SatCore.ProofLrat steps, ...} =>
                  ("UNSAT",
                   case SatProof.checkLrat (cnf, steps) of SatProof.Valid _ => true | _ => false)
              | _ => ("UNKNOWN", false)
            val () = recordCheck (c, "p0-sat/tier3/rand3sat/" ^ id,
              okSelf andalso (verdict = "SAT" orelse verdict = "UNSAT"),
              verdict)
          in
            (id, verdict, cnf)
          end)

      val allDiffCnfs = goldenCnfs @ randCases

      (* Tier 2: Differential check against CaDiCaL (+ DRAT proof cross-check!) *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#cadical (#oracles c))) then
          recordSkippedOracle (c, "p0-sat/tier2-cadical", #note (#cadical (#oracles c)))
        else
          let
            val cadBin = #binPath (#cadical (#oracles c))
            fun checkOne (id, expectedVerdict, cnf) =
              let
                val cnfPath = joinPath (#workDir c, "cad_" ^ id ^ ".cnf")
                val () = writeTextFile (cnfPath, SatCore.formatDimacs cnf)
                val (rc, out, err) =
                  runShellCapture (#workDir c, "cad_" ^ id,
                    shQuote cadBin ^ " -q " ^ shQuote cnfPath ^ " < /dev/null")
                val got =
                  if rc = 10 orelse hasSubstr (out, "s SATISFIABLE") then "SAT"
                  else if rc = 20 orelse hasSubstr (out, "s UNSATISFIABLE") then "UNSAT"
                  else "ERR(rc=" ^ Int.toString rc ^ " " ^ firstLine err ^ ")"
              in
                recordCheck (c, "p0-sat/tier2-cadical/" ^ id,
                  got = expectedVerdict,
                  "cadical=" ^ got ^ " rune=" ^ expectedVerdict)
              end
            val () = List.app checkOne allDiffCnfs

            (* Cross-verify CaDiCaL's own ASCII DRAT proof using Rune's SatProof.checkDrat *)
            val () =
              case List.find (fn (id, _, _) => id = "CNF_Php43Unsat") goldenCnfs of
                NONE => ()
              | SOME (_, _, phpCnf) =>
                  let
                    val cnfPath = joinPath (#workDir c, "cad_drat_php43.cnf")
                    val dratPath = joinPath (#workDir c, "cad_drat_php43.drat")
                    val () = writeTextFile (cnfPath, SatCore.formatDimacs phpCnf)
                    val (rc, _, err) =
                      runShellCapture (#workDir c, "cad_drat_php43",
                        shQuote cadBin ^ " -q --no-binary " ^ shQuote cnfPath ^ " " ^ shQuote dratPath ^ " < /dev/null")
                    val okDrat =
                      (rc = 20) andalso isReadable dratPath andalso
                      (let
                         val dratTxt = readTextFile dratPath
                         val steps = SatProof.parseDrat SatCore.defaultLimits dratTxt
                       in
                         case SatProof.checkDrat (phpCnf, steps) of
                           SatProof.Valid _ => true
                         | SatProof.Invalid _ => false
                       end handle SatError.Error _ => false)
                  in
                    recordCheck (c, "p0-sat/tier2-cadical/drat-cross-check-php43",
                      okDrat,
                      "rc=" ^ Int.toString rc ^ " " ^ firstLine err)
                  end
          in
            ()
          end

      (* Tier 2: Differential check against Z3 (-dimacs) *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p0-sat/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            val z3Bin = #binPath (#z3 (#oracles c))
            fun checkOne (id, expectedVerdict, cnf) =
              let
                val cnfPath = joinPath (#workDir c, "z3sat_" ^ id ^ ".cnf")
                val () = writeTextFile (cnfPath, SatCore.formatDimacs cnf)
                val (rc, out, err) =
                  runShellCapture (#workDir c, "z3sat_" ^ id,
                    shQuote z3Bin ^ " -dimacs " ^ shQuote cnfPath ^ " < /dev/null")
                val got =
                  if hasSubstr (out, "s SATISFIABLE") then "SAT"
                  else if hasSubstr (out, "s UNSATISFIABLE") then "UNSAT"
                  else "ERR(rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out) ^ ")"
              in
                recordCheck (c, "p0-sat/tier2-z3/" ^ id,
                  rc = 0 andalso got = expectedVerdict,
                  "z3=" ^ got ^ " rune=" ^ expectedVerdict)
              end
          in
            List.app checkOne allDiffCnfs
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 3: p0-pb-maxsat (SatPb OPB & SatMax WCNF vs Z3 & OR-Tools CP-SAT) *)
  (* ====================================================================== *)

  fun evalPbObjective (numVars : int, obj : (IntInf.int * SatCore.lit) list, m : SatCore.model) : IntInf.int =
    let
      val assign = Array.array (numVars, false)
      val () = List.app (fn (v, b) =>
        if v >= 1 andalso v <= numVars then Array.update (assign, v - 1, b) else ()) m
      fun litTrue l =
        if l > 0 then Array.sub (assign, l - 1)
        else not (Array.sub (assign, ~l - 1))
    in
      List.foldl (fn ((coeff, l), acc) =>
        if litTrue l then IntInf.+ (acc, coeff) else acc) z0 obj
    end

  fun pbFitsInt64 (prob : SatPb.pb_problem) : bool =
    let
      val limBound = IntInf.pow (z2, 50)
      fun small x = IntInf.<= (IntInf.abs x, limBound)
    in
      List.all (fn (c, _) => small c) (#objective prob)
      andalso List.all (fn {terms, rhs, ...} =>
                small rhs andalso List.all (fn (c, _) => small c) terms) (#constraints prob)
    end

  fun wcnfFitsInt64 (inst : SatMax.wcnf) : bool =
    let
      val limBound = IntInf.pow (z2, 50)
    in
      Vector.all (fn {weight, ...} => IntInf.<= (weight, limBound)) (#soft inst)
    end

  fun pbToZ3Smt2 (prob : SatPb.pb_problem) : string list =
    let
      val n = #numVars prob
      val decls = List.tabulate (n, fn i =>
        let val x = "x" ^ Int.toString (i + 1)
        in "(declare-const " ^ x ^ " Int)\n(assert (or (= " ^ x ^ " 0) (= " ^ x ^ " 1)))" end)
      fun litExpr l =
        if l > 0 then "x" ^ Int.toString l
        else "(- 1 x" ^ Int.toString (~l) ^ ")"
      fun sumExpr [] = "0"
        | sumExpr terms =
            "(+ " ^ String.concatWith " "
              (List.map (fn (coeff, l) => "(* " ^ smtInt coeff ^ " " ^ litExpr l ^ ")") terms)
            ^ ")"
      val cons = List.map (fn {terms, rel, rhs} =>
        let
          val opS = case rel of SatPb.Ge => ">=" | SatPb.Le => "<=" | SatPb.Eq => "="
        in
          "(assert (" ^ opS ^ " " ^ sumExpr terms ^ " " ^ smtInt rhs ^ "))"
        end) (#constraints prob)
      val objLines =
        if List.null (#objective prob) then
          ["(declare-const obj Int)", "(assert (= obj 0))", "(minimize obj)", "(check-sat)", "(get-objectives)"]
        else
          ["(declare-const obj Int)",
           "(assert (= obj " ^ sumExpr (#objective prob) ^ "))",
           "(minimize obj)",
           "(check-sat)",
           "(get-objectives)"]
    in
      decls @ cons @ objLines
    end

  fun wcnfToZ3Smt2 (inst : SatMax.wcnf) : string list =
    let
      val n = #numVars inst
      val decls = List.tabulate (n, fn i => "(declare-const b" ^ Int.toString (i + 1) ^ " Bool)")
      fun litExpr l =
        if l > 0 then "b" ^ Int.toString l else "(not b" ^ Int.toString (~l) ^ ")"
      fun clauseExpr (cl : SatCore.clause) : string =
        let val ls = Vector.foldr op:: [] cl
        in
          case ls of
            [] => "false"
          | [l] => litExpr l
          | _ => "(or " ^ String.concatWith " " (List.map litExpr ls) ^ ")"
        end
      val hardAsserts = Vector.foldr (fn (cl, acc) => ("(assert " ^ clauseExpr cl ^ ")") :: acc) [] (#hard inst)
      val mSoft = Vector.length (#soft inst)
      val softDeclsAndAsserts =
        List.tabulate (mSoft, fn i =>
          let
            val {clause, ...} = Vector.sub (#soft inst, i)
            val r = "r" ^ Int.toString i
          in
            "(declare-const " ^ r ^ " Int)\n"
            ^ "(assert (or (= " ^ r ^ " 0) (= " ^ r ^ " 1)))\n"
            ^ "(assert (or (= " ^ r ^ " 1) " ^ clauseExpr clause ^ "))"
          end)
      val objSum =
        if mSoft = 0 then "0"
        else
          "(+ " ^ String.concatWith " "
            (List.tabulate (mSoft, fn i =>
              "(* " ^ smtInt (#weight (Vector.sub (#soft inst, i))) ^ " r" ^ Int.toString i ^ ")"))
          ^ ")"
    in
      decls @ hardAsserts @ softDeclsAndAsserts
      @ ["(declare-const obj Int)",
         "(assert (= obj " ^ objSum ^ "))",
         "(minimize obj)",
         "(check-sat)",
         "(get-objectives)"]
    end

  fun suiteP0PbMaxsat (c : ctx) : unit =
    let
      (* Tier 3: PB normalization & cardinality constructors *)
      val normEq = SatPb.normalize {terms = [(ii 4, 1), (ii ~2, 2), (ii 2, 1)], rel = SatPb.Eq, rhs = ii 4}
      val () = recordCheck (c, "p0-pb-maxsat/tier3/pb-normalize-eq",
        List.length normEq = 2
        andalso List.all (fn {terms, ...} => Vector.all (fn (w, _) => IntInf.> (w, z0)) terms) normEq,
        "Eq splits into 2 canonical positive-coeff norm_pbs")

      val cardProb : SatPb.pb_problem = {
        numVars = 4,
        objective = [(ii 1, 1), (ii 2, 2), (ii 3, 3), (ii 4, 4)],
        constraints = [
          SatPb.exactlyOne [1, 2],
          SatPb.atMostOne [3, 4],
          SatPb.atLeastK (ii 2, [1, 2, 3, 4]),
          SatPb.atMostK (ii 2, [1, 2, 3, 4])
        ]
      }
      val () = recordCheck (c, "p0-pb-maxsat/tier3/pb-cardinality-helpers",
        case SatPb.solve SatCore.defaultOptions cardProb of
          SatPb.PbOptimal {model, objVal, ...} =>
            SatPb.verifyPb (cardProb, model) andalso objVal = ii 4
        | _ => false,
        "exactlyOne/atMostOne/atLeastK/atMostK optimal=4")

      (* Tier 4 + Tier 3: Golden OPB & WCNF fixtures *)
      val (opbCases, wcnfCases) =
        case readTsvRows "p0_sat_pb_maxsat.tsv" of
          NONE =>
            (recordCheck (c, "p0-pb-maxsat/golden/load", false, "missing p0_sat_pb_maxsat.tsv");
             ([], []))
        | SOME rows =>
            let
              val opbs =
                List.mapPartial (fn cols =>
                  case cols of
                    [id, "opb", status, optS, payload, _] =>
                      let
                        val opbTxt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                        val prob = SatPb.parseOpb SatCore.defaultLimits opbTxt
                        val rt = SatPb.parseOpb SatCore.defaultLimits (SatPb.formatOpb prob)
                        val () = recordCheck (c, "p0-pb-maxsat/golden/opb-rt/" ^ id,
                          #numVars rt = #numVars prob
                          andalso List.length (#constraints rt) = List.length (#constraints prob),
                          "vars=" ^ Int.toString (#numVars prob))
                        val expOpt = parseIntInfOrZero optS
                        val () =
                          case (status, SatPb.solve SatCore.defaultOptions prob) of
                            ("OPTIMAL", SatPb.PbOptimal {model, objVal, ...}) =>
                              let
                                val recomputed = evalPbObjective (#numVars prob, #objective prob, model)
                                val ok =
                                  SatPb.verifyPb (prob, model)
                                  andalso objVal = expOpt
                                  andalso recomputed = objVal
                              in
                                recordCheck (c, "p0-pb-maxsat/golden/opb/" ^ id, ok,
                                  "got=" ^ intInfAscii objVal ^ " exp=" ^ intInfAscii expOpt)
                              end
                          | ("UNSAT", SatPb.PbUnsat _) =>
                              recordCheck (c, "p0-pb-maxsat/golden/opb/" ^ id, true, "UNSAT")
                          | (_, res) =>
                              let
                                val gotS =
                                  case res of
                                    SatPb.PbOptimal {objVal, ...} => "OPTIMAL(" ^ intInfAscii objVal ^ ")"
                                  | SatPb.PbFeasible {objVal, ...} => "FEASIBLE(" ^ intInfAscii objVal ^ ")"
                                  | SatPb.PbUnsat _ => "UNSAT"
                                  | SatPb.PbUnknown {reason, ...} => "UNKNOWN(" ^ reason ^ ")"
                              in
                                recordCheck (c, "p0-pb-maxsat/golden/opb/" ^ id, false,
                                  "got=" ^ gotS ^ " exp=" ^ status)
                              end
                      in
                        SOME (id, status, expOpt, prob)
                      end
                  | _ => NONE) rows

              val wcnfs =
                List.mapPartial (fn cols =>
                  case cols of
                    [id, "wcnf", status, optS, payload, _] =>
                      let
                        val wcnfTxt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                        val inst = SatMax.parseWcnf SatCore.defaultLimits wcnfTxt
                        val rt = SatMax.parseWcnf SatCore.defaultLimits (SatMax.formatWcnf inst)
                        val () = recordCheck (c, "p0-pb-maxsat/golden/wcnf-rt/" ^ id,
                          #numVars rt = #numVars inst
                          andalso Vector.length (#hard rt) = Vector.length (#hard inst)
                          andalso Vector.length (#soft rt) = Vector.length (#soft inst),
                          "vars=" ^ Int.toString (#numVars inst))
                        val expOpt = parseIntInfOrZero optS
                        fun checkMethod (lbl, meth) =
                          let
                            val opts : SatMax.options = {
                              method = meth,
                              stratify = true,
                              minimizeCores = true,
                              satOptions = SatCore.defaultOptions
                            }
                          in
                            case (status, SatMax.solve opts inst) of
                              ("OPTIMAL", SatMax.Optimal {model, cost, ...}) =>
                                recordCheck (c, "p0-pb-maxsat/golden/wcnf-" ^ lbl ^ "/" ^ id,
                                  cost = expOpt andalso SatMax.evaluateCost (inst, model) = SOME cost,
                                  "cost=" ^ intInfAscii cost ^ " exp=" ^ intInfAscii expOpt)
                            | ("UNSAT", SatMax.Unsat _) =>
                                recordCheck (c, "p0-pb-maxsat/golden/wcnf-" ^ lbl ^ "/" ^ id, true, "UNSAT")
                            | _ =>
                                recordCheck (c, "p0-pb-maxsat/golden/wcnf-" ^ lbl ^ "/" ^ id, false,
                                  "status mismatch exp=" ^ status)
                          end
                        val () = checkMethod ("oll", SatMax.Oll)
                        val () = checkMethod ("fumalik", SatMax.FuMalik)
                        (* LinearDown binary-searches via PB CNF adders; run on moderate-weight instances *)
                        val () =
                          if wcnfFitsInt64 inst then checkMethod ("lindown", SatMax.LinearDown)
                          else ()
                      in
                        SOME (id, status, expOpt, inst)
                      end
                  | _ => NONE) rows
            in
              (opbs, wcnfs)
            end

      (* Tier 2: Z3 Optimize differential on ALL OPB & WCNF cases (incl. IntInf!) *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p0-pb-maxsat/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            fun checkZ3 (tag, expStatus, expOpt, smtLines) =
              let
                val (rc, out, err) = runZ3Smt2 (c, "z3pb_" ^ tag, smtLines)
                val firstTok = firstLine out
              in
                if rc <> 0 then
                  recordCheck (c, "p0-pb-maxsat/tier2-z3/" ^ tag, false,
                    "z3 rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out))
                else if expStatus = "UNSAT" then
                  recordCheck (c, "p0-pb-maxsat/tier2-z3/" ^ tag,
                    firstTok = "unsat", "z3=" ^ firstTok)
                else
                  case parseZ3ObjValue out of
                    SOME z3Opt =>
                      recordCheck (c, "p0-pb-maxsat/tier2-z3/" ^ tag,
                        firstTok = "sat" andalso z3Opt = expOpt,
                        "z3=" ^ intInfAscii z3Opt ^ " rune=" ^ intInfAscii expOpt)
                  | NONE =>
                      recordCheck (c, "p0-pb-maxsat/tier2-z3/" ^ tag, false,
                        "failed to parse z3 obj from: " ^ firstLine out)
              end
            val () = List.app (fn (id, st, opt, prob) =>
              checkZ3 (id, st, opt, pbToZ3Smt2 prob)) opbCases
            val () = List.app (fn (id, st, opt, inst) =>
              checkZ3 (id, st, opt, wcnfToZ3Smt2 inst)) wcnfCases
          in
            ()
          end

      (* Tier 1: Python ortools CP-SAT differential on int64-safe OPB & WCNF cases *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p0-pb-maxsat/tier1-ortools-cpsat", #note (#ortoolsPy (#oracles c)))
        else
          let
            val int64Opbs = List.filter (fn (_, _, _, p) => pbFitsInt64 p) opbCases
            val int64Wcnfs = List.filter (fn (_, _, _, w) => wcnfFitsInt64 w) wcnfCases

            fun opbPySnippet (id, _, _, prob : SatPb.pb_problem) : string list =
              let
                fun litPy l =
                  if l > 0 then "x[" ^ Int.toString (l - 1) ^ "]"
                  else "(1 - x[" ^ Int.toString (~l - 1) ^ "])"
                fun termsPy [] = "0"
                  | termsPy ts =
                      String.concatWith " + "
                        (List.map (fn (coeff, l) => "(" ^ intInfAscii coeff ^ ") * " ^ litPy l) ts)
                val conLines = List.map (fn {terms, rel, rhs} =>
                  let
                    val opS = case rel of SatPb.Ge => ">=" | SatPb.Le => "<=" | SatPb.Eq => "=="
                  in
                    "  cp_call(m, 'add', 'Add', (" ^ termsPy terms ^ ") " ^ opS ^ " (" ^ intInfAscii rhs ^ "))"
                  end) (#constraints prob)
                val objLine =
                  if List.null (#objective prob) then []
                  else ["  cp_call(m, 'minimize', 'Minimize', " ^ termsPy (#objective prob) ^ ")"]
              in
                ["def run_" ^ id ^ "():",
                 "  m = cp_model.CpModel()",
                 "  x = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'x{i}') for i in range(" ^ Int.toString (#numVars prob) ^ ")]"]
                @ conLines @ objLine @
                ["  s = cp_model.CpSolver()",
                 "  st = cp_call(s, 'solve', 'Solve', m)",
                 "  if st == cp_model.INFEASIBLE: print('OPB_" ^ id ^ "|UNSAT|0')",
                 "  elif st in (cp_model.OPTIMAL, cp_model.FEASIBLE):",
                 "    ov = cp_obj_val(s) if " ^ (if List.null (#objective prob) then "False" else "True") ^ " else 0",
                 "    print('OPB_" ^ id ^ "|OPTIMAL|' + str(ov))",
                 "  else: print('OPB_" ^ id ^ "|OTHER|0')",
                 "run_" ^ id ^ "()"]
              end

            fun wcnfPySnippet (id, _, _, inst : SatMax.wcnf) : string list =
              let
                fun litPy l =
                  if l > 0 then "b[" ^ Int.toString (l - 1) ^ "]"
                  else "~b[" ^ Int.toString (~l - 1) ^ "]"
                fun clPy (cl : SatCore.clause) =
                  "[" ^ String.concatWith ", " (Vector.foldr (fn (l, acc) => litPy l :: acc) [] cl) ^ "]"
                val hardLines =
                  Vector.foldr (fn (cl, acc) =>
                    ("  cp_call(m, 'add_bool_or', 'AddBoolOr', " ^ clPy cl ^ ")") :: acc) [] (#hard inst)
                val mSoft = Vector.length (#soft inst)
                val softLines =
                  List.tabulate (mSoft, fn i =>
                    let val {clause, ...} = Vector.sub (#soft inst, i)
                    in "  cp_call(m, 'add_bool_or', 'AddBoolOr', " ^ clPy clause ^ " + [r[" ^ Int.toString i ^ "]])" end)
                val objExpr =
                  if mSoft = 0 then "0"
                  else
                    String.concatWith " + "
                      (List.tabulate (mSoft, fn i =>
                        "(" ^ intInfAscii (#weight (Vector.sub (#soft inst, i))) ^ ") * r[" ^ Int.toString i ^ "]"))
              in
                ["def run_" ^ id ^ "():",
                 "  m = cp_model.CpModel()",
                 "  b = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'b{i}') for i in range(" ^ Int.toString (#numVars inst) ^ ")]",
                 "  r = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'r{i}') for i in range(" ^ Int.toString mSoft ^ ")]"]
                @ hardLines @ softLines @
                ["  cp_call(m, 'minimize', 'Minimize', " ^ objExpr ^ ")",
                 "  s = cp_model.CpSolver()",
                 "  st = cp_call(s, 'solve', 'Solve', m)",
                 "  if st == cp_model.INFEASIBLE: print('WCNF_" ^ id ^ "|UNSAT|0')",
                 "  elif st == cp_model.OPTIMAL: print('WCNF_" ^ id ^ "|OPTIMAL|' + str(cp_obj_val(s)))",
                 "  else: print('WCNF_" ^ id ^ "|OTHER|0')",
                 "run_" ^ id ^ "()"]
              end

            val pyLines =
              pyCpCompatLines
              @ List.concat (List.map opbPySnippet int64Opbs)
              @ List.concat (List.map wcnfPySnippet int64Wcnfs)
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p0_pb_maxsat_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-pb-maxsat/tier1-ortools-exec", false, msg)
            else
              let
                fun verifyPair (prefix, id, expStatus, expOpt) =
                  case findKv (kvs, prefix ^ id) of
                    SOME v =>
                      (case splitOn (#"|", v) of
                         [gotSt, gotValS] =>
                           let
                             val ok =
                               gotSt = expStatus
                               andalso (expStatus <> "OPTIMAL" orelse parseIntInfOpt gotValS = SOME expOpt)
                           in
                             recordCheck (c, "p0-pb-maxsat/tier1-ortools/" ^ id, ok,
                               "ortools=" ^ v ^ " rune=" ^ expStatus ^ "|" ^ intInfAscii expOpt)
                           end
                       | _ => recordCheck (c, "p0-pb-maxsat/tier1-ortools/" ^ id, false, "bad value " ^ v))
                  | NONE => recordCheck (c, "p0-pb-maxsat/tier1-ortools/" ^ id, false, "missing key")
              in
                List.app (fn (id, st, opt, _) => verifyPair ("OPB_", id, st, opt)) int64Opbs;
                List.app (fn (id, st, opt, _) => verifyPair ("WCNF_", id, st, opt)) int64Wcnfs
              end
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 4: p0-graph-flow-match (GraphFlowInt, GraphMatchInt, OrToolsGraph) *)
  (* ====================================================================== *)

  (* Tier 3 exact complementary slackness & supply conservation verifier for GraphFlowInt.minCostFlow *)
  fun verifyMcfCertificate (n : int,
                            arcs : GraphFlowInt.mcf_arc vector,
                            supply : IntInf.int vector,
                            allowMaxFlow : bool,
                            res : GraphFlowInt.mcf_result) : bool =
    let
      val m = Vector.length arcs
      val flows = #arcFlows res
      val pots = #potentials res
    in
      Vector.length flows = m andalso Vector.length pots = n andalso
      let
        val netOut = Array.array (n, z0)
        fun checkArcs (e, costAcc) =
          if e >= m then SOME costAcc
          else
            let
              val {src, dst, capacity, unitCost} = Vector.sub (arcs, e)
              val f = Vector.sub (flows, e)
              val rc = IntInf.- (IntInf.+ (unitCost, Vector.sub (pots, src)), Vector.sub (pots, dst))
              val boundsOk = IntInf.>= (f, z0) andalso IntInf.<= (f, capacity)
              val slackOk =
                if src = dst then true
                else
                  (not (IntInf.< (f, capacity)) orelse IntInf.>= (rc, z0))
                  andalso (not (IntInf.> (f, z0)) orelse IntInf.<= (rc, z0))
            in
              if not (boundsOk andalso slackOk) then NONE
              else
                (Array.update (netOut, src, IntInf.+ (Array.sub (netOut, src), f));
                 Array.update (netOut, dst, IntInf.- (Array.sub (netOut, dst), f));
                 checkArcs (e + 1, IntInf.+ (costAcc, IntInf.* (unitCost, f))))
            end
        fun checkSupply u =
          if u >= n then true
          else
            let
              val s = Vector.sub (supply, u)
              val net = Array.sub (netOut, u)
              val okU =
                if not allowMaxFlow then net = s
                else if IntInf.> (s, z0) then IntInf.>= (net, z0) andalso IntInf.<= (net, s)
                else if IntInf.< (s, z0) then IntInf.<= (net, z0) andalso IntInf.>= (net, s)
                else net = z0
            in
              okU andalso checkSupply (u + 1)
            end
      in
        case checkArcs (0, z0) of
          SOME sumC => sumC = #totalCost res andalso checkSupply 0
        | NONE => false
      end
    end

  (* Tier 3 exact assignment dual feasibility & strong duality verifier *)
  fun verifyAssignCertificate (n : int,
                               arcs : GraphMatchInt.assign_arc vector,
                               res : GraphMatchInt.assign_result) : bool =
    let
      val uDual = #leftDuals res
      val vDual = #rightDuals res
      val mate = #rightOfLeft res
      val matched = #matchedArcs res
    in
      Vector.length uDual = n
      andalso Vector.length vDual = n
      andalso Vector.length mate = n
      andalso List.length matched = n
      andalso
      let
        (* Dual feasibility: u[l] + v[r] <= cost for every arc *)
        val dualFeas = Vector.all (fn {left, right, cost} =>
          IntInf.<= (IntInf.+ (Vector.sub (uDual, left), Vector.sub (vDual, right)), cost)) arcs
        (* Bijection check on right nodes *)
        val seenR = Array.array (n, false)
        fun checkMatched (l, [], costAcc) = (l = n andalso costAcc = #totalCost res)
          | checkMatched (l, aid :: rest, costAcc) =
              if l >= n orelse aid < 0 orelse aid >= Vector.length arcs then false
              else
                let
                  val {left, right, cost} = Vector.sub (arcs, aid)
                  val tight = IntInf.+ (Vector.sub (uDual, left), Vector.sub (vDual, right)) = cost
                in
                  if left <> l orelse Vector.sub (mate, l) <> SOME right
                     orelse Array.sub (seenR, right) orelse not tight then false
                  else
                    (Array.update (seenR, right, true);
                     checkMatched (l + 1, rest, IntInf.+ (costAcc, cost)))
                end
        val dualSum =
          IntInf.+ (Vector.foldl IntInf.+ z0 uDual, Vector.foldl IntInf.+ z0 vDual)
      in
        dualFeas andalso checkMatched (0, matched, z0) andalso dualSum = #totalCost res
      end
    end

  (* Tier 3 general perfect matching verifier *)
  fun verifyPmCertificate (n : int,
                           edges : GraphMatchInt.pm_edge vector,
                           res : GraphMatchInt.pm_result) : bool =
    let
      val mate = #mate res
      val mEdges = #matchedEdges res
      val used = Array.array (n, false)
      fun checkEdges ([], costAcc) = (costAcc = #totalCost res)
        | checkEdges (eid :: rest, costAcc) =
            if eid < 0 orelse eid >= Vector.length edges then false
            else
              let val {u, v, cost} = Vector.sub (edges, eid)
              in
                if Array.sub (used, u) orelse Array.sub (used, v) then false
                else if Vector.sub (mate, u) <> SOME v orelse Vector.sub (mate, v) <> SOME u then false
                else
                  (Array.update (used, u, true);
                   Array.update (used, v, true);
                   checkEdges (rest, IntInf.+ (costAcc, cost)))
              end
      fun allUsed i = i >= n orelse (Array.sub (used, i) andalso allUsed (i + 1))
    in
      Vector.length mate = n
      andalso List.length mEdges = n div 2
      andalso checkEdges (mEdges, z0)
      andalso allUsed 0
    end

  fun suiteP0GraphFlowMatch (c : ctx) : unit =
    let
      val lim = GraphLimits.defaultLimits

      type mf_case = {id : string, n : int, src : int, dst : int,
                      arcs : GraphFlowInt.flow_arc list, expFlow : IntInf.int}
      type mcf_case = {id : string, n : int, allowMax : bool, supply : IntInf.int list,
                       arcs : GraphFlowInt.mcf_arc list, expStatus : string,
                       expCost : IntInf.int, expFlow : IntInf.int}
      type lsa_case = {id : string, n : int, arcs : GraphMatchInt.assign_arc list,
                       expStatus : string, expCost : IntInf.int}
      type pm_case = {id : string, n : int, edges : GraphMatchInt.pm_edge list,
                      expStatus : string, expCost : IntInf.int}

      val mfRef : mf_case list ref = ref []
      val mcfRef : mcf_case list ref = ref []
      val lsaRef : lsa_case list ref = ref []
      val pmRef : pm_case list ref = ref []

      fun parseFlowArcs (s : string) : GraphFlowInt.flow_arc list =
        List.mapPartial (fn tok =>
          case splitOn (#":", tok) of
            [uS, vS, cS] =>
              SOME {src = parseIntOrZero uS, dst = parseIntOrZero vS, capacity = parseIntInfOrZero cS}
          | _ => NONE) (splitNonEmpty (#";", s))

      fun parseMcfArcs (s : string) : GraphFlowInt.mcf_arc list =
        List.mapPartial (fn tok =>
          case splitOn (#":", tok) of
            [uS, vS, cS, wS] =>
              SOME {src = parseIntOrZero uS, dst = parseIntOrZero vS,
                    capacity = parseIntInfOrZero cS, unitCost = parseIntInfOrZero wS}
          | _ => NONE) (splitNonEmpty (#";", s))

      fun parseAssignArcs (s : string) : GraphMatchInt.assign_arc list =
        List.mapPartial (fn tok =>
          case splitOn (#":", tok) of
            [lS, rS, wS] =>
              SOME {left = parseIntOrZero lS, right = parseIntOrZero rS, cost = parseIntInfOrZero wS}
          | _ => NONE) (splitNonEmpty (#";", s))

      fun parsePmEdges (s : string) : GraphMatchInt.pm_edge list =
        List.mapPartial (fn tok =>
          case splitOn (#":", tok) of
            [uS, vS, wS] =>
              SOME {u = parseIntOrZero uS, v = parseIntOrZero vS, cost = parseIntInfOrZero wS}
          | _ => NONE) (splitNonEmpty (#";", s))

      (* Tier 4 + Tier 3: Load & check all flow/matching golden fixtures *)
      val () =
        case readTsvRows "p0_graph_flows_matching.tsv" of
          NONE => recordCheck (c, "p0-graph-flow-match/golden/load", false, "missing p0_graph_flows_matching.tsv")
        | SOME rows =>
            List.app (fn cols =>
              case cols of
                [id, "maxflow", nS, params, edgesS, _, expValS, expAuxS, _] =>
                  let
                    val n = parseIntOrZero nS
                    val (src, dst) =
                      case splitOn (#",", params) of
                        [sS, tS] => (parseIntOrZero sS, parseIntOrZero tS)
                      | _ => (0, n - 1)
                    val arcs = parseFlowArcs edgesS
                    val arcsVec = Vector.fromList arcs
                    val expFlow = parseIntInfOrZero expValS
                    val expCut = parseIntInfOrZero expAuxS
                    val () = mfRef := {id = id, n = n, src = src, dst = dst, arcs = arcs, expFlow = expFlow} :: !mfRef

                    val pr = GraphFlowInt.maxFlowPushRelabel lim {nodeCount = n, arcs = arcsVec, source = src, sink = dst}
                    val dn = GraphFlowInt.maxFlowDinic lim {nodeCount = n, arcs = arcsVec, source = src, sink = dst}
                    val cut = GraphFlowInt.minStCut lim {nodeCount = n, arcs = arcsVec, source = src, sink = dst}
                    val feasPr = GraphFlowInt.isFeasibleFlow {
                      nodeCount = n, arcs = arcsVec, source = src, sink = dst, arcFlows = #arcFlows pr
                    }
                    val feasDn = GraphFlowInt.isFeasibleFlow {
                      nodeCount = n, arcs = arcsVec, source = src, sink = dst, arcFlows = #arcFlows dn
                    }
                    val cutPartOk =
                      List.exists (fn u => u = src) (#sourceSide cut)
                      andalso List.exists (fn u => u = dst) (#sinkSide cut)
                      andalso List.length (#sourceSide cut) + List.length (#sinkSide cut) = n
                    val cutArcSum =
                      List.foldl (fn (e, acc) => IntInf.+ (acc, #capacity (Vector.sub (arcsVec, e)))) z0 (#cutArcs cut)
                    val () = recordCheck (c, "p0-graph-flow-match/tier3-4/maxflow/" ^ id,
                      #maxFlow pr = expFlow andalso #maxFlow dn = expFlow
                      andalso #cutCapacity cut = expCut andalso cutArcSum = expCut
                      andalso feasPr andalso feasDn andalso cutPartOk,
                      "pr=" ^ intInfAscii (#maxFlow pr) ^ " dinic=" ^ intInfAscii (#maxFlow dn)
                      ^ " cut=" ^ intInfAscii (#cutCapacity cut))

                    (* Also check OrToolsGraph facade on int64-safe instances *)
                    val allFit64 = List.all (fn {capacity, ...} => fitsInt64 capacity) arcs andalso fitsInt64 expFlow
                    val () =
                      if allFit64 then
                        let
                          val model = List.foldl (fn ({src = u, dst = v, capacity = cap}, m) =>
                            #2 (OrToolsGraph.addArcWithCapacity (u, v, cap) m)) (OrToolsGraph.emptyMaxFlow ()) arcs
                          val gRes = OrToolsGraph.solveMaxFlow (src, dst) model
                        in
                          recordCheck (c, "p0-graph-flow-match/compat/maxflow/" ^ id,
                            #status gRes = OrToolsGraph.MaxFlowOptimal
                            andalso #optimalFlow gRes = expFlow,
                            "OrToolsGraph=" ^ intInfAscii (#optimalFlow gRes))
                        end
                      else ()
                  in
                    ()
                  end
              | [id, "mcf", nS, params, edgesS, expSt, expValS, expAuxS, _] =>
                  let
                    val n = parseIntOrZero nS
                    val (allowMax, supList) =
                      case splitOn (#"|", params) of
                        [amS, sCsv] => (amS = "1", List.map parseIntInfOrZero (splitOn (#",", sCsv)))
                      | _ => (false, List.tabulate (n, fn _ => z0))
                    val arcs = parseMcfArcs edgesS
                    val arcsVec = Vector.fromList arcs
                    val supVec = Vector.fromList supList
                    val expCost = parseIntInfOrZero expValS
                    val expFlow = parseIntInfOrZero expAuxS
                    val () = mcfRef := {id = id, n = n, allowMax = allowMax, supply = supList,
                                        arcs = arcs, expStatus = expSt, expCost = expCost, expFlow = expFlow} :: !mcfRef

                    val res = GraphFlowInt.minCostFlow lim {
                      nodeCount = n, arcs = arcsVec, supply = supVec, allowMaxFlow = allowMax
                    }
                    fun stName GraphFlowInt.Optimal = "OPTIMAL"
                      | stName GraphFlowInt.Infeasible = "INFEASIBLE"
                      | stName GraphFlowInt.Unbalanced = "UNBALANCED"
                      | stName GraphFlowInt.BadCostRange = "BAD_COST_RANGE"
                    val certOk =
                      if expSt <> "OPTIMAL" then true
                      else verifyMcfCertificate (n, arcsVec, supVec, allowMax, res)
                    val () = recordCheck (c, "p0-graph-flow-match/tier3-4/mcf/" ^ id,
                      stName (#status res) = expSt
                      andalso (expSt <> "OPTIMAL" orelse (#totalCost res = expCost andalso certOk)),
                      "st=" ^ stName (#status res) ^ " cost=" ^ intInfAscii (#totalCost res)
                      ^ " cert=" ^ Bool.toString certOk)

                    (* OrToolsGraph SimpleMinCostFlow facade parity *)
                    val m0 = List.foldl (fn ({src = u, dst = v, capacity = cap, unitCost = uc}, m) =>
                      #2 (OrToolsGraph.addArcWithCapacityAndUnitCost (u, v, cap, uc) m))
                      (OrToolsGraph.emptyMinCostFlow ()) arcs
                    val (_, mSup) = List.foldl (fn (s, (u, m)) =>
                      (u + 1, if s = z0 then m else OrToolsGraph.setNodeSupply (u, s) m)) (0, m0) supList
                    val gRes =
                      if allowMax then OrToolsGraph.solveMaxFlowWithMinCost mSup
                      else OrToolsGraph.solveMinCostFlow mSup
                    fun gStName OrToolsGraph.McfOptimal = "OPTIMAL"
                      | gStName OrToolsGraph.McfInfeasible = "INFEASIBLE"
                      | gStName OrToolsGraph.McfUnbalanced = "UNBALANCED"
                      | gStName _ = "OTHER"
                    val () = recordCheck (c, "p0-graph-flow-match/compat/mcf/" ^ id,
                      gStName (#status gRes) = expSt
                      andalso (expSt <> "OPTIMAL" orelse (#optimalCost gRes = expCost andalso #maximumFlow gRes = expFlow)),
                      "OrToolsGraph st=" ^ gStName (#status gRes) ^ " cost=" ^ intInfAscii (#optimalCost gRes)
                      ^ " flow=" ^ intInfAscii (#maximumFlow gRes))
                  in
                    ()
                  end
              | [id, "assign", nS, _, edgesS, expSt, expValS, _, _] =>
                  let
                    val n = parseIntOrZero nS
                    val arcs = parseAssignArcs edgesS
                    val arcsVec = Vector.fromList arcs
                    val expCost = parseIntInfOrZero expValS
                    val () = lsaRef := {id = id, n = n, arcs = arcs, expStatus = expSt, expCost = expCost} :: !lsaRef
                    val res = GraphMatchInt.linearSumAssignment lim {nodeCount = n, arcs = arcsVec}
                    val gotSt = case #status res of GraphMatchInt.Optimal => "OPTIMAL" | GraphMatchInt.Infeasible => "INFEASIBLE"
                    val certOk =
                      if expSt <> "OPTIMAL" then true
                      else verifyAssignCertificate (n, arcsVec, res)
                    val () = recordCheck (c, "p0-graph-flow-match/tier3-4/assign/" ^ id,
                      gotSt = expSt andalso (expSt <> "OPTIMAL" orelse (#totalCost res = expCost andalso certOk)),
                      "st=" ^ gotSt ^ " cost=" ^ intInfAscii (#totalCost res) ^ " duals=" ^ Bool.toString certOk)

                    val mA = List.foldl (fn ({left, right, cost}, m) =>
                      #2 (OrToolsGraph.addAssignmentArc (left, right, cost) m))
                      (OrToolsGraph.emptyLinearSumAssignment ()) arcs
                    val gRes = OrToolsGraph.solveLinearSumAssignment mA
                    val gSt =
                      case #status gRes of
                        OrToolsGraph.AssignOptimal => "OPTIMAL"
                      | OrToolsGraph.AssignInfeasible => "INFEASIBLE"
                      | OrToolsGraph.AssignPossibleOverflow => "OVERFLOW"
                    val () = recordCheck (c, "p0-graph-flow-match/compat/assign/" ^ id,
                      gSt = expSt andalso (expSt <> "OPTIMAL" orelse #optimalCost gRes = expCost),
                      "OrToolsGraph st=" ^ gSt ^ " cost=" ^ intInfAscii (#optimalCost gRes))
                  in
                    ()
                  end
              | [id, "pm", nS, _, edgesS, expSt, expValS, _, _] =>
                  let
                    val n = parseIntOrZero nS
                    val edges = parsePmEdges edgesS
                    val edgesVec = Vector.fromList edges
                    val expCost = parseIntInfOrZero expValS
                    val () = pmRef := {id = id, n = n, edges = edges, expStatus = expSt, expCost = expCost} :: !pmRef
                    val res = GraphMatchInt.minCostPerfectMatching lim {nodeCount = n, edges = edgesVec}
                    val gotSt = case #status res of GraphMatchInt.Optimal => "OPTIMAL" | GraphMatchInt.Infeasible => "INFEASIBLE"
                    val certOk =
                      if expSt <> "OPTIMAL" then true
                      else verifyPmCertificate (n, edgesVec, res)
                    val () = recordCheck (c, "p0-graph-flow-match/tier3-4/pm/" ^ id,
                      gotSt = expSt andalso (expSt <> "OPTIMAL" orelse (#totalCost res = expCost andalso certOk)),
                      "st=" ^ gotSt ^ " cost=" ^ intInfAscii (#totalCost res) ^ " cert=" ^ Bool.toString certOk)
                  in
                    ()
                  end
              | _ => ()) rows

      (* OrToolsGraph signed 64-bit overflow boundary verification *)
      val (_, mfOvfM) = OrToolsGraph.addArcWithCapacity (0, 1, IntInf.+ (int64Max, z1)) (OrToolsGraph.emptyMaxFlow ())
      val (_, lsaOvfM) = OrToolsGraph.addAssignmentArc (0, 0, IntInf.+ (int64Max, z1)) (OrToolsGraph.emptyLinearSumAssignment ())
      val () = recordCheck (c, "p0-graph-flow-match/compat/int64-overflow-boundaries",
        #status (OrToolsGraph.solveMaxFlow (0, 1) mfOvfM) = OrToolsGraph.MaxFlowPossibleOverflow
        andalso #status (OrToolsGraph.solveLinearSumAssignment lsaOvfM) = OrToolsGraph.AssignPossibleOverflow,
        "2^63 rejected at OrToolsGraph compat boundary")

      val mfCases = List.rev (!mfRef)
      val mcfCases = List.rev (!mcfRef)
      val lsaCases = List.rev (!lsaRef)
      val pmCases = List.rev (!pmRef)

      (* Tier 1: Python ortools.graph.python.{max_flow,min_cost_flow,linear_sum_assignment} *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p0-graph-flow-match/tier1-ortools-graph", #note (#ortoolsPy (#oracles c)))
        else
          let
            val int64Mfs = List.filter (fn r => fitsInt64 (#expFlow r) andalso List.all (fn a => fitsInt64 (#capacity a)) (#arcs r)) mfCases
            fun mfSnippet ({id, src, dst, arcs, ...} : mf_case) =
              ["smf = max_flow.SimpleMaxFlow()"]
              @ List.map (fn {src = u, dst = v, capacity = cap} =>
                  "smf.add_arc_with_capacity(" ^ Int.toString u ^ ", " ^ Int.toString v ^ ", " ^ intInfAscii cap ^ ")") arcs
              @ ["st = smf.solve(" ^ Int.toString src ^ ", " ^ Int.toString dst ^ ")",
                 "print('MF_" ^ id ^ "|' + ('OPTIMAL' if st == smf.OPTIMAL else 'ERR') + '|' + str(smf.optimal_flow()))"]

            fun mcfSnippet ({id, allowMax, supply, arcs, ...} : mcf_case) =
              let
                val supLines =
                  List.tabulate (List.length supply, fn u =>
                    let val s = List.nth (supply, u)
                    in if s = z0 then "" else "smcf.set_node_supply(" ^ Int.toString u ^ ", " ^ intInfAscii s ^ ")" end)
                val solveCall = if allowMax then "smcf.solve_max_flow_with_min_cost()" else "smcf.solve()"
              in
                ["smcf = min_cost_flow.SimpleMinCostFlow()"]
                @ List.map (fn {src = u, dst = v, capacity = cap, unitCost = uc} =>
                    "smcf.add_arc_with_capacity_and_unit_cost(" ^ Int.toString u ^ ", " ^ Int.toString v
                    ^ ", " ^ intInfAscii cap ^ ", " ^ intInfAscii uc ^ ")") arcs
                @ List.filter (fn s => s <> "") supLines
                @ ["st = " ^ solveCall,
                   "st_s = 'OPTIMAL' if st == smcf.OPTIMAL else ('INFEASIBLE' if st == smcf.INFEASIBLE else ('UNBALANCED' if st == smcf.UNBALANCED else 'OTHER'))",
                   "oc = smcf.optimal_cost() if st == smcf.OPTIMAL else 0",
                   "mf = smcf.maximum_flow() if st == smcf.OPTIMAL else 0",
                   "print('MCF_" ^ id ^ "|' + st_s + '|' + str(oc) + '|' + str(mf))"]
              end

            fun lsaSnippet ({id, arcs, ...} : lsa_case) =
              ["lsa = linear_sum_assignment.SimpleLinearSumAssignment()"]
              @ List.map (fn {left, right, cost} =>
                  "lsa.add_arc_with_cost(" ^ Int.toString left ^ ", " ^ Int.toString right ^ ", " ^ intInfAscii cost ^ ")") arcs
              @ ["st = lsa.solve()",
                 "st_s = 'OPTIMAL' if st == lsa.OPTIMAL else ('INFEASIBLE' if st == lsa.INFEASIBLE else 'OTHER')",
                 "oc = lsa.optimal_cost() if st == lsa.OPTIMAL else 0",
                 "print('LSA_" ^ id ^ "|' + st_s + '|' + str(oc))"]

            val pyLines =
              ["from ortools.graph.python import max_flow, min_cost_flow, linear_sum_assignment"]
              @ List.concat (List.map mfSnippet int64Mfs)
              @ List.concat (List.map mcfSnippet mcfCases)
              @ List.concat (List.map lsaSnippet lsaCases)
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p0_graph_flow_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-graph-flow-match/tier1-ortools-exec", false, msg)
            else
              (List.app (fn {id, expFlow, ...} =>
                 case findKv (kvs, "MF_" ^ id) of
                   SOME v =>
                     recordCheck (c, "p0-graph-flow-match/tier1-ortools/" ^ id,
                       v = "OPTIMAL|" ^ intInfAscii expFlow, "ortools=" ^ v)
                 | NONE => recordCheck (c, "p0-graph-flow-match/tier1-ortools/" ^ id, false, "missing key")) int64Mfs;
               List.app (fn {id, expStatus, expCost, expFlow, ...} =>
                 case findKv (kvs, "MCF_" ^ id) of
                   SOME v =>
                     let
                       val ok =
                         if expStatus <> "OPTIMAL" then String.isPrefix (expStatus ^ "|") v
                         else v = "OPTIMAL|" ^ intInfAscii expCost ^ "|" ^ intInfAscii expFlow
                     in
                       recordCheck (c, "p0-graph-flow-match/tier1-ortools/" ^ id, ok, "ortools=" ^ v)
                     end
                 | NONE => recordCheck (c, "p0-graph-flow-match/tier1-ortools/" ^ id, false, "missing key")) mcfCases;
               List.app (fn {id, expStatus, expCost, ...} =>
                 case findKv (kvs, "LSA_" ^ id) of
                   SOME v =>
                     let
                       val ok =
                         if expStatus <> "OPTIMAL" then String.isPrefix (expStatus ^ "|") v
                         else v = "OPTIMAL|" ^ intInfAscii expCost
                     in
                       recordCheck (c, "p0-graph-flow-match/tier1-ortools/" ^ id, ok, "ortools=" ^ v)
                     end
                 | NONE => recordCheck (c, "p0-graph-flow-match/tier1-ortools/" ^ id, false, "missing key")) lsaCases)
          end

      (* Tier 2: NetworkX & SciPy.optimize.linear_sum_assignment differential *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) then
          recordSkippedOracle (c, "p0-graph-flow-match/tier2-nx-scipy", #note (#pythonSci (#oracles c)))
        else
          let
            fun mfNx ({id, n, src, dst, arcs, ...} : mf_case) =
              ["G = nx.DiGraph()",
               "G.add_nodes_from(range(" ^ Int.toString n ^ "))"]
              @ List.map (fn {src = u, dst = v, capacity = cap} =>
                  if u = v then "pass"
                  else "G.add_edge(" ^ Int.toString u ^ ", " ^ Int.toString v
                       ^ ", capacity=G[" ^ Int.toString u ^ "][" ^ Int.toString v ^ "]['capacity'] + " ^ intInfAscii cap
                       ^ " if G.has_edge(" ^ Int.toString u ^ ", " ^ Int.toString v ^ ") else " ^ intInfAscii cap ^ ")") arcs
              @ ["print('NX_MF_" ^ id ^ "|' + str(nx.maximum_flow_value(G, " ^ Int.toString src ^ ", " ^ Int.toString dst ^ ")))"]

            val balOptMcfs = List.filter (fn r => not (#allowMax r) andalso #expStatus r = "OPTIMAL") mcfCases
            fun mcfNx ({id, n, supply, arcs, ...} : mcf_case) =
              ["G = nx.MultiDiGraph()"]
              @ List.tabulate (n, fn u =>
                  "G.add_node(" ^ Int.toString u ^ ", demand=" ^ intInfAscii (IntInf.~ (List.nth (supply, u))) ^ ")")
              @ List.map (fn {src = u, dst = v, capacity = cap, unitCost = uc} =>
                  "G.add_edge(" ^ Int.toString u ^ ", " ^ Int.toString v
                  ^ ", capacity=" ^ intInfAscii cap ^ ", weight=" ^ intInfAscii uc ^ ")") arcs
              @ ["print('NX_MCF_" ^ id ^ "|' + str(nx.min_cost_flow_cost(G)))"]

            val optLsas = List.filter (fn r => #expStatus r = "OPTIMAL") lsaCases
            fun lsaScipy ({id, n, arcs, ...} : lsa_case) =
              ["M = np.full((" ^ Int.toString n ^ ", " ^ Int.toString n ^ "), 1e12, dtype=np.float64)"]
              @ List.map (fn {left, right, cost} =>
                  "M[" ^ Int.toString left ^ ", " ^ Int.toString right ^ "] = min(M["
                  ^ Int.toString left ^ ", " ^ Int.toString right ^ "], float(" ^ intInfAscii cost ^ "))") arcs
              @ ["ri, ci = linear_sum_assignment(M)",
                 "print('SP_LSA_" ^ id ^ "|' + str(int(round(M[ri, ci].sum()))))"]

            val optPms = List.filter (fn r => #expStatus r = "OPTIMAL") pmCases
            fun pmNx ({id, edges, ...} : pm_case) =
              ["Gp = nx.Graph()"]
              @ List.map (fn {u, v, cost} =>
                  "Gp.add_edge(" ^ Int.toString u ^ ", " ^ Int.toString v ^ ", weight=" ^ intInfAscii cost ^ ")") edges
              @ ["pm = nx.min_weight_matching(Gp)",
                 "c_sum = sum(Gp[a][b]['weight'] for a, b in pm)",
                 "print('NX_PM_" ^ id ^ "|' + str(len(pm)) + '|' + str(c_sum))"]

            val pyLines =
              ["import networkx as nx, numpy as np",
               "from scipy.optimize import linear_sum_assignment"]
              @ List.concat (List.map mfNx mfCases)
              @ List.concat (List.map mcfNx balOptMcfs)
              @ List.concat (List.map lsaScipy optLsas)
              @ List.concat (List.map pmNx optPms)
            val (okRun, kvs, msg) = runPythonSci (c, "p0_graph_flow_nxsp", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-graph-flow-match/tier2-nx-scipy-exec", false, msg)
            else
              (List.app (fn {id, expFlow, ...} =>
                 recordCheck (c, "p0-graph-flow-match/tier2-nx/" ^ id,
                   findKv (kvs, "NX_MF_" ^ id) = SOME (intInfAscii expFlow),
                   "nx=" ^ Option.getOpt (findKv (kvs, "NX_MF_" ^ id), "NONE"))) mfCases;
               List.app (fn {id, expCost, ...} =>
                 recordCheck (c, "p0-graph-flow-match/tier2-nx/" ^ id,
                   findKv (kvs, "NX_MCF_" ^ id) = SOME (intInfAscii expCost),
                   "nx=" ^ Option.getOpt (findKv (kvs, "NX_MCF_" ^ id), "NONE"))) balOptMcfs;
               List.app (fn {id, expCost, ...} =>
                 recordCheck (c, "p0-graph-flow-match/tier2-scipy/" ^ id,
                   findKv (kvs, "SP_LSA_" ^ id) = SOME (intInfAscii expCost),
                   "scipy=" ^ Option.getOpt (findKv (kvs, "SP_LSA_" ^ id), "NONE"))) optLsas;
               List.app (fn {id, n, expCost, ...} =>
                 recordCheck (c, "p0-graph-flow-match/tier2-nx/" ^ id,
                   findKv (kvs, "NX_PM_" ^ id) = SOME (Int.toString (n div 2) ^ "|" ^ intInfAscii expCost),
                   "nx=" ^ Option.getOpt (findKv (kvs, "NX_PM_" ^ id), "NONE"))) optPms)
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 5: p0-graph-exact-path (GraphExact & GraphPath vs NetworkX/OR-Tools) *)
  (* ====================================================================== *)

  fun verifyPermutationTour (n : int, tour : int list) : bool =
    List.length tour = n andalso
    let
      val seen = Array.array (n, false)
      fun go [] = true
        | go (u :: us) =
            if u < 0 orelse u >= n orelse Array.sub (seen, u) then false
            else (Array.update (seen, u, true); go us)
    in
      go tour
    end

  fun suiteP0GraphExactPath (c : ctx) : unit =
    let
      val lim = GraphLimits.defaultLimits

      type tsp_case = {id : string, n : int, edges : (int * int * real) list, expCost : real, lbFloor : real}
      type mvc_case = {id : string, n : int, edges : (int * int) list, expSize : int}
      type dag_csp_case = {id : string, n : int, src : int, dst : int, maxRes : real,
                           edges : (int * int * real * real) list, expStatus : string, expCost : real}

      val tspRef : tsp_case list ref = ref []
      val mvcRef : mvc_case list ref = ref []
      val cspRef : dag_csp_case list ref = ref []

      val () =
        case readTsvRows "p0_graph_flows_matching.tsv" of
          NONE => recordCheck (c, "p0-graph-exact-path/golden/load", false, "missing p0_graph_flows_matching.tsv")
        | SOME rows =>
            List.app (fn cols =>
              case cols of
                [id, "tsp", nS, _, edgesS, _, expValS, expAuxS, _] =>
                  let
                    val n = parseIntOrZero nS
                    val expCost = Option.getOpt (ConfHarness.parseReal expValS, 0.0)
                    val lbFloor = Option.getOpt (ConfHarness.parseReal expAuxS, 0.0)
                    val edges =
                      List.mapPartial (fn tok =>
                        case splitOn (#":", tok) of
                          [uS, vS, wS] =>
                            SOME (parseIntOrZero uS, parseIntOrZero vS,
                                  Option.getOpt (ConfHarness.parseReal wS, 0.0))
                        | _ => NONE) (splitNonEmpty (#";", edgesS))
                    val () = tspRef := {id = id, n = n, edges = edges, expCost = expCost, lbFloor = lbFloor} :: !tspRef

                    val distMat = Array.array (n * n, 0.0)
                    val () = List.app (fn (u, v, w) =>
                      (Array.update (distMat, u * n + v, w);
                       Array.update (distMat, v * n + u, w))) edges
                    fun distFn (u, v) = Array.sub (distMat, u * n + v)
                    fun tourCost (ts : int list) : real =
                      case ts of
                        [] => 0.0
                      | h :: _ =>
                          let
                            fun go [] = 0.0
                              | go [last] = distFn (last, h)
                              | go (a :: (rest as b :: _)) = distFn (a, b) + go rest
                          in go ts end

                    val g = GraphCsr.fromEdges {
                      direction = GraphCsr.Undirected,
                      nodeCount = n,
                      edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = false}) edges
                    }
                    val vw = GraphCsr.fullView g
                    val tspOk =
                      case GraphExact.exactTsp lim vw of
                        SOME {tour, cost, ...} =>
                          verifyPermutationTour (n, tour)
                          andalso ConfHarness.approxAbs 1.0e~6 (cost, expCost)
                          andalso ConfHarness.approxAbs 1.0e~6 (tourCost tour, cost)
                      | NONE => false
                    val ot = GraphExact.oneTreeLowerBound lim {maxIter = 200} (n, distFn)
                    val chMin = GraphExact.christofides lim {useMinMatching = true} (n, distFn)
                    val chGr = GraphExact.christofides lim {useMinMatching = false} (n, distFn)
                    val otOk = #lowerBound ot <= expCost + 1.0e~6 andalso #lowerBound ot >= lbFloor - 1.0e~6
                    val chOk =
                      verifyPermutationTour (n, #tour chMin)
                      andalso ConfHarness.approxAbs 1.0e~6 (tourCost (#tour chMin), #cost chMin)
                      andalso #cost chMin >= expCost - 1.0e~6
                      andalso #cost chMin <= 1.5 * expCost + 1.0e~6
                      andalso verifyPermutationTour (n, #tour chGr)
                      andalso ConfHarness.approxAbs 1.0e~6 (tourCost (#tour chGr), #cost chGr)
                      andalso #cost chGr >= expCost - 1.0e~6
                    val () = recordCheck (c, "p0-graph-exact-path/tier3-4/tsp-1tree-christofides/" ^ id,
                      tspOk andalso otOk andalso chOk,
                      "exact=" ^ realAscii expCost ^ " 1tree=" ^ realAscii (#lowerBound ot)
                      ^ " ch=" ^ realAscii (#cost chMin))
                  in
                    ()
                  end
              | [id, "mvc", nS, _, edgesS, _, expValS, _, _] =>
                  let
                    val n = parseIntOrZero nS
                    val expSize = parseIntOrZero expValS
                    val edges =
                      List.mapPartial (fn tok =>
                        case splitOn (#":", tok) of
                          [uS, vS] => SOME (parseIntOrZero uS, parseIntOrZero vS)
                        | _ => NONE) (splitNonEmpty (#";", edgesS))
                    val () = mvcRef := {id = id, n = n, edges = edges, expSize = expSize} :: !mvcRef
                    val g = GraphCsr.fromEdgesUnweighted {
                      direction = GraphCsr.Undirected, nodeCount = n, edges = edges
                    }
                    val {size, nodes} = GraphExact.exactMinVertexCover lim (GraphCsr.fullView g)
                    val inCover = Array.array (n, false)
                    val () = List.app (fn u => if u >= 0 andalso u < n then Array.update (inCover, u, true) else ()) nodes
                    val coversAll = List.all (fn (u, v) => Array.sub (inCover, u) orelse Array.sub (inCover, v)) edges
                    val () = recordCheck (c, "p0-graph-exact-path/tier3-4/mvc/" ^ id,
                      size = expSize andalso List.length nodes = size andalso coversAll,
                      "size=" ^ Int.toString size ^ " exp=" ^ Int.toString expSize)
                  in
                    ()
                  end
              | [id, "dag_csp", nS, params, edgesS, expSt, expValS, _, _] =>
                  let
                    val n = parseIntOrZero nS
                    val (src, dst, maxRes) =
                      case splitOn (#",", params) of
                        [sS, tS, rS] =>
                          (parseIntOrZero sS, parseIntOrZero tS, Option.getOpt (ConfHarness.parseReal rS, 0.0))
                      | _ => (0, n - 1, 0.0)
                    val expCost = Option.getOpt (ConfHarness.parseReal expValS, 0.0)
                    val edges =
                      List.mapPartial (fn tok =>
                        case splitOn (#":", tok) of
                          [uS, vS, cS, rS] =>
                            SOME (parseIntOrZero uS, parseIntOrZero vS,
                                  Option.getOpt (ConfHarness.parseReal cS, 0.0),
                                  Option.getOpt (ConfHarness.parseReal rS, 0.0))
                        | _ => NONE) (splitNonEmpty (#";", edgesS))
                    val () = cspRef := {id = id, n = n, src = src, dst = dst, maxRes = maxRes,
                                        edges = edges, expStatus = expSt, expCost = expCost} :: !cspRef
                    val g = GraphCsr.fromEdges {
                      direction = GraphCsr.Directed,
                      nodeCount = n,
                      edges = List.map (fn (u, v, w, _) => {src = u, dst = v, weight = w, directed = true}) edges
                    }
                    val resVec = Vector.fromList (List.map (fn (_, _, _, r) => r) edges)
                    val ans = GraphPath.dagConstrainedShortestPath {
                      graph = GraphCsr.fullView g, source = src, sink = dst,
                      resourceCost = resVec, maxResource = maxRes
                    }
                    val ok =
                      case (expSt, ans) of
                        ("INFEASIBLE", NONE) => true
                      | ("OPTIMAL", SOME {nodes, edges = pEdges, cost}) =>
                          let
                            val resSum = List.foldl (fn (e, acc) => acc + Vector.sub (resVec, e)) 0.0 pEdges
                            val costSum = List.foldl (fn (e, acc) =>
                              let val (_, _, w, _) = List.nth (edges, e) in acc + w end) 0.0 pEdges
                          in
                            not (List.null nodes)
                            andalso List.hd nodes = src andalso List.last nodes = dst
                            andalso resSum <= maxRes + 1.0e~9
                            andalso ConfHarness.approxAbs 1.0e~9 (cost, expCost)
                            andalso ConfHarness.approxAbs 1.0e~9 (costSum, cost)
                          end
                      | _ => false
                    val () = recordCheck (c, "p0-graph-exact-path/tier3-4/dag-csp/" ^ id, ok,
                      "exp=" ^ expSt ^ " cost=" ^ realAscii expCost)
                  in
                    ()
                  end
              | _ => ()) rows

      (* Tier 3: exactHamiltonianPath (free, fixed start, fixed start+end, infeasible) *)
      val hamEdges = [
        (0, 1, 2.0), (1, 2, 3.0), (2, 3, 1.0), (3, 4, 4.0),
        (0, 2, 6.0), (1, 3, 2.0), (2, 4, 5.0), (0, 4, 9.0)
      ]
      val gHam = GraphCsr.fromEdges {
        direction = GraphCsr.Undirected, nodeCount = 5,
        edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = false}) hamEdges
      }
      val vwHam = GraphCsr.fullView gHam
      val hamFixed = GraphExact.exactHamiltonianPath lim (vwHam, SOME 0, SOME 4)
      (* Best 0->4 Hamiltonian path: 0-1(2)-3(2)-2(1)-4(5) = 10 OR 0-1(2)-2(3)-3(1)-4(4) = 10! *)
      val () = recordCheck (c, "p0-graph-exact-path/tier3/hamiltonian-path-fixed",
        case hamFixed of
          SOME {path, cost, ...} =>
            verifyPermutationTour (5, path)
            andalso List.hd path = 0 andalso List.last path = 4
            andalso ConfHarness.approxAbs 1.0e~9 (cost, 10.0)
        | NONE => false,
        "exactHamiltonianPath 0->4 cost=10")

      val gNoHam = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3)]
      }
      val () = recordCheck (c, "p0-graph-exact-path/tier3/hamiltonian-path-star-none",
        not (Option.isSome (GraphExact.exactHamiltonianPath lim (GraphCsr.fullView gNoHam, NONE, NONE))),
        "K_{1,3} star has no Hamiltonian path")

      (* Tier 3: boundedDijkstra, bidirDijkstra, multiDijkstra *)
      val spEdges = [
        (0, 1, 2.0), (0, 2, 5.0), (1, 2, 1.0), (1, 3, 4.0),
        (2, 3, 1.0), (2, 4, 6.0), (3, 4, 2.0), (3, 5, 7.0),
        (4, 5, 1.0), (5, 0, 3.0)
      ]
      val gSp = GraphCsr.fromEdges {
        direction = GraphCsr.Directed, nodeCount = 6,
        edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = true}) spEdges
      }
      val vwSp = GraphCsr.fullView gSp
      val fullSp = GraphPath.dijkstra (vwSp, 0)
      val bndSp = GraphPath.boundedDijkstra (vwSp, 0, 4.5)
      val bndOk =
        List.all (fn u =>
          let
            val df = Vector.sub (#dist fullSp, u)
            val db = Vector.sub (#dist bndSp, u)
          in
            if df <= 4.5 then ConfHarness.approxAbs 1.0e~9 (db, df)
            else not (Real.isFinite db)
          end) [0, 1, 2, 3, 4, 5]
      val () = recordCheck (c, "p0-graph-exact-path/tier3/bounded-dijkstra", bndOk, "cutoff=4.5 matches full dijkstra")

      val bidirOk =
        List.all (fn (s, t) =>
          case (GraphPath.dijkstraPath (vwSp, s, t), GraphPath.bidirDijkstra (vwSp, s, t)) of
            (NONE, NONE) => true
          | (SOME p1, SOME p2) => ConfHarness.approxAbs 1.0e~9 (#cost p1, #cost p2)
          | _ => false) [(0, 5), (1, 4), (2, 0), (5, 3), (0, 0)]
      val () = recordCheck (c, "p0-graph-exact-path/tier3/bidir-dijkstra", bidirOk, "matches dijkstraPath on all pairs")

      val multiRes = GraphPath.multiDijkstra (vwSp, [(0, 1.5), (3, 0.5)])
      val spFrom0 = GraphPath.dijkstra (vwSp, 0)
      val spFrom3 = GraphPath.dijkstra (vwSp, 3)
      val multiOk =
        List.all (fn u =>
          let
            val expected = Real.min (1.5 + Vector.sub (#dist spFrom0, u), 0.5 + Vector.sub (#dist spFrom3, u))
            val got = Vector.sub (#dist multiRes, u)
          in
            ConfHarness.approxAbs 1.0e~9 (got, expected)
          end) [0, 1, 2, 3, 4, 5]
      val () = recordCheck (c, "p0-graph-exact-path/tier3/multi-dijkstra", multiOk, "matches min_i (init_i + d(s_i, u))")

      (* Tier 3: dagConnectivity vs exact BFS reachability *)
      val dagEdges = [(0, 1), (0, 2), (1, 3), (2, 3), (2, 4), (3, 5), (4, 5), (5, 6), (1, 7)]
      val gDag = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = 8, edges = dagEdges
      }
      val vwDag = GraphCsr.fullView gDag
      val {reachable, reachableCount} = GraphPath.dagConnectivity vwDag
      val dagConnOk =
        List.all (fn u =>
          let
            val bfs = GraphPath.bfsSssp (vwDag, u)
            val cnt = ref 0
            val allV = List.all (fn v =>
              let val exp = Real.isFinite (Vector.sub (#dist bfs, v))
              in (if exp then cnt := !cnt + 1 else (); reachable (u, v) = exp) end) [0, 1, 2, 3, 4, 5, 6, 7]
          in
            allV andalso reachableCount u = !cnt
          end) [0, 1, 2, 3, 4, 5, 6, 7]
      val () = recordCheck (c, "p0-graph-exact-path/tier3/dag-connectivity", dagConnOk, "8-node DAG matches BFS")

      (* Tier 3: eulerianTour (directed & undirected) and eulerianPath (open trail + non-Eulerian) *)
      val eulTourDirEdges = [(0, 1), (1, 2), (2, 0), (1, 3), (3, 1)]
      val gEulDir = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed, nodeCount = 4, edges = eulTourDirEdges
      }
      fun checkEulerWalk (nE : int, edgesList : (int * int) list, isDir : bool, closed : bool,
                          walkOpt : {nodes : int list, edges : int list} option) : bool =
        case walkOpt of
          NONE => false
        | SOME {nodes, edges = eWalk} =>
            List.length eWalk = nE andalso List.length nodes = nE + 1
            andalso (not closed orelse List.hd nodes = List.last nodes)
            andalso
            let
              val used = Array.array (nE, false)
              fun step ([], [_]) = true
                | step (eid :: es, u :: (rest as v :: _)) =
                    if eid < 0 orelse eid >= nE orelse Array.sub (used, eid) then false
                    else
                      let val (a, b) = List.nth (edgesList, eid)
                          val matchE = if isDir then a = u andalso b = v
                                       else (a = u andalso b = v) orelse (a = v andalso b = u)
                      in
                        if not matchE then false
                        else (Array.update (used, eid, true); step (es, rest))
                      end
                | step _ = false
            in
              step (eWalk, nodes)
            end
      val () = recordCheck (c, "p0-graph-exact-path/tier3/eulerian-tour-directed",
        checkEulerWalk (5, eulTourDirEdges, true, true, GraphPath.eulerianTour (GraphCsr.fullView gEulDir)),
        "directed 5-edge Eulerian tour")

      val eulPathUndirEdges = [(0, 1), (1, 2), (2, 0), (2, 3)]
      val gEulPath = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected, nodeCount = 4, edges = eulPathUndirEdges
      }
      val () = recordCheck (c, "p0-graph-exact-path/tier3/eulerian-path-undirected",
        checkEulerWalk (4, eulPathUndirEdges, false, false, GraphPath.eulerianPath (GraphCsr.fullView gEulPath))
        andalso not (Option.isSome (GraphPath.eulerianTour (GraphCsr.fullView gEulPath))),
        "open trail exists, closed tour NONE")

      val tspCases = List.rev (!tspRef)
      val mvcCases = List.rev (!mvcRef)

      (* Tier 2: NetworkX differential on Dijkstra variants, DAG connectivity, Eulerian *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) then
          recordSkippedOracle (c, "p0-graph-exact-path/tier2-nx", #note (#pythonSci (#oracles c)))
        else
          let
            val spTupleList =
              "[" ^ String.concatWith "," (List.map (fn (u, v, w) =>
                "(" ^ Int.toString u ^ "," ^ Int.toString v ^ "," ^ realAscii w ^ ")") spEdges) ^ "]"
            val dagTupleList =
              "[" ^ String.concatWith "," (List.map (fn (u, v) =>
                "(" ^ Int.toString u ^ "," ^ Int.toString v ^ ")") dagEdges) ^ "]"
            val pyLines = [
              "import networkx as nx",
              "Gsp = nx.DiGraph()",
              "for u, v, w in " ^ spTupleList ^ ": Gsp.add_edge(u, v, weight=w)",
              "bd = nx.single_source_dijkstra_path_length(Gsp, 0, cutoff=4.5, weight='weight')",
              "print('NX_BND|' + ','.join(str(k) + ':' + str(bd[k]) for k in sorted(bd)))",
              "print('NX_BIDIR_05|' + str(nx.dijkstra_path_length(Gsp, 0, 5, weight='weight')))",
              "print('NX_BIDIR_20|' + str(nx.dijkstra_path_length(Gsp, 2, 0, weight='weight')))",
              "Gdag = nx.DiGraph()",
              "Gdag.add_nodes_from(range(8))",
              "Gdag.add_edges_from(" ^ dagTupleList ^ ")",
              "rc = [len(nx.descendants(Gdag, u)) + 1 for u in range(8)]",
              "print('NX_DAG_RC|' + ','.join(str(x) for x in rc))",
              "Ge = nx.DiGraph([(0,1),(1,2),(2,0),(1,3),(3,1)])",
              "print('NX_EUL_DIR|' + ('1' if nx.is_eulerian(Ge) else '0'))",
              "Gp = nx.Graph([(0,1),(1,2),(2,0),(2,3)])",
              "print('NX_EUL_PATH|' + ('1' if (nx.has_eulerian_path(Gp) and not nx.is_eulerian(Gp)) else '0'))"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p0_graph_exact_nx", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-graph-exact-path/tier2-nx-exec", false, msg)
            else
              let
                val gotBnd05 = Option.map #cost (GraphPath.bidirDijkstra (vwSp, 0, 5))
                val gotBnd20 = Option.map #cost (GraphPath.bidirDijkstra (vwSp, 2, 0))
                val expBnd05 = Option.mapPartial ConfHarness.parseReal (findKv (kvs, "NX_BIDIR_05"))
                val expBnd20 = Option.mapPartial ConfHarness.parseReal (findKv (kvs, "NX_BIDIR_20"))
                val runeDagRc = String.concatWith "," (List.tabulate (8, fn u => Int.toString (reachableCount u)))
                val bndNodesGot =
                  String.concatWith ","
                    (List.mapPartial (fn u =>
                      let val d = Vector.sub (#dist bndSp, u)
                      in if Real.isFinite d then SOME (Int.toString u ^ ":" ^ realAscii d) else NONE end)
                      [0, 1, 2, 3, 4, 5])
              in
                recordCheck (c, "p0-graph-exact-path/tier2-nx/bidir-dijkstra",
                  (case (gotBnd05, expBnd05, gotBnd20, expBnd20) of
                     (SOME a, SOME b, SOME c1, SOME d1) =>
                       ConfHarness.approxAbs 1.0e~9 (a, b) andalso ConfHarness.approxAbs 1.0e~9 (c1, d1)
                   | _ => false),
                  "0->5 & 2->0 vs nx.dijkstra_path_length");
                recordCheck (c, "p0-graph-exact-path/tier2-nx/bounded-dijkstra",
                  Option.isSome (findKv (kvs, "NX_BND"))
                  andalso (let
                             val nxParts = splitOn (#",", Option.getOpt (findKv (kvs, "NX_BND"), ""))
                             val runeParts = splitOn (#",", bndNodesGot)
                           in List.length nxParts = List.length runeParts end),
                  "rune=" ^ bndNodesGot ^ " nx=" ^ Option.getOpt (findKv (kvs, "NX_BND"), ""));
                recordCheck (c, "p0-graph-exact-path/tier2-nx/dag-connectivity",
                  findKv (kvs, "NX_DAG_RC") = SOME runeDagRc,
                  "rune=" ^ runeDagRc ^ " nx=" ^ Option.getOpt (findKv (kvs, "NX_DAG_RC"), ""));
                recordCheck (c, "p0-graph-exact-path/tier2-nx/eulerian",
                  findKv (kvs, "NX_EUL_DIR") = SOME "1"
                  andalso findKv (kvs, "NX_EUL_PATH") = SOME "1",
                  "Eulerian tour & path parity with NetworkX")
              end
          end

      (* Tier 1: Python ortools CP-SAT verification of exactMinVertexCover & exactTsp *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p0-graph-exact-path/tier1-ortools", #note (#ortoolsPy (#oracles c)))
        else
          let
            fun mvcPy ({id, n, edges, ...} : mvc_case) =
              ["def run_mvc_" ^ id ^ "():",
               "  m = cp_model.CpModel()",
               "  x = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'v{i}') for i in range(" ^ Int.toString n ^ ")]"]
              @ List.map (fn (u, v) =>
                  "  cp_call(m, 'add_bool_or', 'AddBoolOr', [x[" ^ Int.toString u ^ "], x[" ^ Int.toString v ^ "]])") edges
              @ ["  cp_call(m, 'minimize', 'Minimize', sum(x))",
                 "  s = cp_model.CpSolver()",
                 "  st = cp_call(s, 'solve', 'Solve', m)",
                 "  print('ORT_MVC_" ^ id ^ "|' + str(cp_obj_val(s)))",
                 "run_mvc_" ^ id ^ "()"]

            fun tspPy ({id, n, edges, ...} : tsp_case) =
              let
                val dirEdges =
                  List.concat (List.map (fn (u, v, w) =>
                    let val wi = Int.toString (Real.round w)
                    in [(u, v, wi), (v, u, wi)] end) edges)
              in
                ["def run_tsp_" ^ id ^ "():",
                 "  m = cp_model.CpModel()",
                 "  arcs = []",
                 "  obj = []"]
                @ List.map (fn (u, v, wi) =>
                    "  b = cp_call(m, 'new_bool_var', 'NewBoolVar', 'e_" ^ Int.toString u ^ "_" ^ Int.toString v ^ "')\n"
                    ^ "  arcs.append((" ^ Int.toString u ^ ", " ^ Int.toString v ^ ", b))\n"
                    ^ "  obj.append(" ^ wi ^ " * b)") dirEdges
                @ ["  cp_call(m, 'add_circuit', 'AddCircuit', arcs)",
                   "  cp_call(m, 'minimize', 'Minimize', sum(obj))",
                   "  s = cp_model.CpSolver()",
                   "  st = cp_call(s, 'solve', 'Solve', m)",
                   "  print('ORT_TSP_" ^ id ^ "|' + str(cp_obj_val(s)))",
                   "run_tsp_" ^ id ^ "()"]
              end

            val pyLines =
              pyCpCompatLines
              @ List.concat (List.map mvcPy mvcCases)
              @ List.concat (List.map tspPy tspCases)
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p0_graph_exact_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-graph-exact-path/tier1-ortools-exec", false, msg)
            else
              (List.app (fn {id, expSize, ...} =>
                 recordCheck (c, "p0-graph-exact-path/tier1-ortools/" ^ id,
                   findKv (kvs, "ORT_MVC_" ^ id) = SOME (Int.toString expSize),
                   "ortools=" ^ Option.getOpt (findKv (kvs, "ORT_MVC_" ^ id), "NONE"))) mvcCases;
               List.app (fn {id, expCost, ...} =>
                 recordCheck (c, "p0-graph-exact-path/tier1-ortools/" ^ id,
                   findKv (kvs, "ORT_TSP_" ^ id) = SOME (Int.toString (Real.round expCost)),
                   "ortools=" ^ Option.getOpt (findKv (kvs, "ORT_TSP_" ^ id), "NONE"))) tspCases)
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 6: p0-fd-util-cp (FdDomain, AffineRelation, PWL, Collections,    *)
  (*          OrToolsUtil, OrToolsCp/FdSolver vs OR-Tools CP-SAT & Z3)      *)
  (* ====================================================================== *)

  fun mkNQueensModel (n : int) : OrToolsCp.model * OrToolsCp.int_var vector =
    let
      fun mkVars (i, m, acc) =
        if i >= n then (m, Vector.fromList (List.rev acc))
        else
          let val (q, m') = OrToolsCp.intVar (z0, ii (n - 1)) m
          in mkVars (i + 1, m', q :: acc) end
      val (m0, qs) = mkVars (0, OrToolsCp.empty (), [])
      fun mkShift (sign : int, i, m, acc) =
        if i >= n then (m, List.rev acc)
        else
          let
            val lo = ii (if sign > 0 then i else ~i)
            val hi = ii (n - 1 + (if sign > 0 then i else ~i))
            val (d, m1) = OrToolsCp.intVar (lo, hi) m
            val rhs = ii (sign * i)
            val m2 = OrToolsCp.addLinear ([(z1, d), (ii ~1, Vector.sub (qs, i))], OrToolsCp.Eq, rhs) m1
          in
            mkShift (sign, i + 1, m2, d :: acc)
          end
      val (m1, dPlus) = mkShift (1, 0, m0, [])
      val (m2, dMinus) = mkShift (~1, 0, m1, [])
      val qList = List.tabulate (n, fn i => Vector.sub (qs, i))
      val m3 = OrToolsCp.addAllDifferent qList m2
      val m4 = OrToolsCp.addAllDifferent dPlus m3
      val m5 = OrToolsCp.addAllDifferent dMinus m4
    in
      (m5, qs)
    end

  fun verifyNQueensSol (n : int, qs : OrToolsCp.int_var vector, sol : OrToolsCp.solution) : bool =
    let
      val vals = List.tabulate (n, fn i => OrToolsCp.value (sol, Vector.sub (qs, i)))
      fun okPairs i =
        if i >= n then true
        else
          let
            val qi = List.nth (vals, i)
            fun inner j =
              if j >= n then true
              else
                let val qj = List.nth (vals, j)
                in
                  qi <> qj
                  andalso IntInf.abs (IntInf.- (qi, qj)) <> ii (j - i)
                  andalso inner (j + 1)
                end
          in
            IntInf.>= (qi, z0) andalso IntInf.< (qi, ii n) andalso inner (i + 1) andalso okPairs (i + 1)
          end
    in
      okPairs 0
    end

  fun suiteP0FdUtilCp (c : ctx) : unit =
    let
      (* ---- Part A: Tier 3 Utilities (FdDomain, AffineRelation, PiecewiseLinear, OrToolsUtil, Collections) ---- *)

      (* FdDomain + OrToolsUtil *)
      val dA = OrToolsUtil.domainFromFlatIntervals [1, 3, 6, 8, 12, 15]
      val dB = OrToolsUtil.domainFromFlatIntervals [2, 7, 14, 20]
      val flatRt = OrToolsUtil.domainFlattenedIntervals dA = SOME [1, 3, 6, 8, 12, 15]
      val invMul2 = OrToolsUtil.domainInverseMul (dA, z2)
      (* {x | 2x in [1,3] U [6,8] U [12,15]} = {1, 3, 4, 6, 7} *)
      val invMulOk =
        List.all (fn k =>
          FdDomain.member (invMul2, ii k) = FdDomain.member (dA, ii (2 * k)))
          (List.tabulate (25, fn i => i - 5))
      val invMulNeg = FdDomain.inverseMul (FdDomain.fromFlatIntervals [~10, ~3, 2, 7], ii ~2)
      val invMulNegOk =
        List.all (fn k =>
          FdDomain.member (invMulNeg, ii k) = FdDomain.member (FdDomain.fromFlatIntervals [~10, ~3, 2, 7], ii (~2 * k)))
          (List.tabulate (21, fn i => i - 10))
      val simpD = FdDomain.simplifyUsingDomain (dA, FdDomain.fromList [1, 3, 6, 12])
      val simpOk = FdDomain.equal (FdDomain.inter (simpD, FdDomain.fromList [1, 3, 6, 12]),
                                   FdDomain.inter (dA, FdDomain.fromList [1, 3, 6, 12]))
                   andalso FdDomain.subset (dA, simpD)
      val relD = FdDomain.relaxMaxIntervals (2, dA)
      val relOk = FdDomain.subset (dA, relD) andalso List.length (FdDomain.intervals relD) <= 2
      val contD = FdDomain.continuousMul (FdDomain.fromFlatIntervals [1, 3, 5, 6], ii 3)
      val contOk = FdDomain.toFlatIntervals contD = SOME [3, 9, 15, 18]
      val deMorganOk =
        FdDomain.equal (OrToolsUtil.domainComplement (OrToolsUtil.domainUnion (dA, dB)),
                        OrToolsUtil.domainIntersection (OrToolsUtil.domainComplement dA,
                                                        OrToolsUtil.domainComplement dB))
      val () = recordCheck (c, "p0-fd-util-cp/tier3/fd-domain-invariants",
        flatRt andalso invMulOk andalso invMulNegOk andalso simpOk andalso relOk andalso contOk andalso deMorganOk,
        "FdDomain + OrToolsUtil algebra & inverseMul")

      (* AffineRelation + OrToolsUtil *)
      val ar0 = OrToolsUtil.affineEmpty
      val arOk =
        case OrToolsUtil.affineTryAdd (1, 0, ii 2, ii 3) ar0 of
          AffineRelation.Added ar1 =>
            (case OrToolsUtil.affineTryAdd (2, 1, ii 3, ii ~5) ar1 of
               AffineRelation.Added ar2 =>
                 (* x1 = 2*x0 + 3, x2 = 3*x1 - 5 = 6*x0 + 4 *)
                 let
                   val r1 = OrToolsUtil.affineGet (1, ar2)
                   val r2 = OrToolsUtil.affineGet (2, ar2)
                   val implied =
                     case OrToolsUtil.affineTryAdd (2, 0, ii 6, ii 4) ar2 of
                       AffineRelation.AlreadyImplied => true
                     | _ => false
                   val conflict =
                     case OrToolsUtil.affineTryAdd (2, 0, ii 6, ii 5) ar2 of
                       AffineRelation.Conflicting => true
                     | _ => false
                   val szOk = AffineRelation.classSize (0, ar2) = 3 andalso AffineRelation.numRelations ar2 = 2
                   val immutOk = AffineRelation.numRelations ar0 = 0
                   (* Verify substitution consistency for x0 in -5..5 *)
                   val evalOk = List.all (fn x0i =>
                     let
                       val x0 = ii x0i
                       val x1 = IntInf.+ (IntInf.* (ii 2, x0), ii 3)
                       val x2 = IntInf.- (IntInf.* (ii 3, x1), ii 5)
                       val repVal =
                         if #representative r2 = 0 then x0
                         else if #representative r2 = 1 then x1
                         else x2
                     in
                       IntInf.+ (IntInf.* (#coeff r2, repVal), #offset r2) = x2
                     end) (List.tabulate (11, fn i => i - 5))
                 in
                   #representative r1 = #representative r2 andalso implied andalso conflict
                   andalso szOk andalso immutOk andalso evalOk
                 end
             | _ => false)
        | _ => false
      val () = recordCheck (c, "p0-fd-util-cp/tier3/affine-relation-invariants", arOk,
        "exact weighted union-find chain, implied, conflict, immutability")

      (* PiecewiseLinear + OrToolsUtil *)
      val pwlF = OrToolsUtil.pwlFromPoints [(z0, z0), (ii 2, ii 4), (ii 5, ii 13)] (* slopes 2, 3 -> convex *)
      val pwlG = OrToolsUtil.pwlFromPoints [(ii 1, ii 10), (ii 3, ii 6), (ii 6, ii 12)] (* slopes -2, 2 -> convex *)
      val pwlSum = OrToolsUtil.pwlAdd (pwlF, pwlG)
      val pwlDiff = PiecewiseLinear.sub (pwlF, pwlG)
      val pwlShiftX = PiecewiseLinear.addConstantX (ii 3, pwlF)
      val pwlShiftY = PiecewiseLinear.addConstantY (ii ~7, pwlF)
      val pwlScaled = PiecewiseLinear.scaleY (ii 4, pwlF)
      val pwlOk =
        PiecewiseLinear.isConvex pwlF
        andalso PiecewiseLinear.isNonDecreasing pwlF
        andalso PiecewiseLinear.isConvex pwlG
        andalso PiecewiseLinear.isConvex pwlSum
        andalso List.all (fn xi =>
          let
            val x = ii xi
            val fv = OrToolsUtil.pwlValue (pwlF, x)
            val gv = OrToolsUtil.pwlValue (pwlG, x)
            val sv = OrToolsUtil.pwlValue (pwlSum, x)
            val dv = PiecewiseLinear.eval (pwlDiff, x)
            val sxOk = PiecewiseLinear.eval (pwlShiftX, IntInf.+ (x, ii 3)) = fv
            val syOk = PiecewiseLinear.eval (pwlShiftY, x) = Option.map (fn y => IntInf.- (y, ii 7)) fv
            val scOk = PiecewiseLinear.eval (pwlScaled, x) = Option.map (fn y => IntInf.* (ii 4, y)) fv
            val combOk =
              case (fv, gv) of
                (SOME a, SOME b) => sv = SOME (IntInf.+ (a, b)) andalso dv = SOME (IntInf.- (a, b))
              | _ => not (Option.isSome sv) andalso not (Option.isSome dv)
          in
            sxOk andalso syOk andalso scOk andalso combOk
          end) (List.tabulate (10, fn i => i - 1))
      val () = recordCheck (c, "p0-fd-util-cp/tier3/piecewise-linear-invariants", pwlOk,
        "PiecewiseLinear + OrToolsUtil pointwise & convexity laws")

      (* Tier-A collections: FenwickTree, SegmentTree, SparseTable *)
      val arrData = Vector.fromList [5, ~2, 8, 1, 7, ~4, 6, 3]
      val ft = FenwickTree.fromVector {zero = 0, add = op+} arrData
      val () = FenwickTree.addAt (ft, 3, 10) (* index 3 becomes 11 *)
      val mutData = Vector.fromList [5, ~2, 8, 11, 7, ~4, 6, 3]
      val ftOk =
        List.all (fn lo =>
          List.all (fn hi =>
            if lo > hi then true
            else
              let
                fun naive (k, acc) = if k > hi then acc else naive (k + 1, acc + Vector.sub (mutData, k))
              in
                FenwickTree.rangeSum op- (ft, lo, hi) = naive (lo, 0)
              end) (List.tabulate (8, fn j => j))) (List.tabulate (8, fn i => i))
      val stTree = SegmentTree.fromVector {identity = 0, combine = op+} arrData
      val () = SegmentTree.update (stTree, 3, 11)
      val segOk =
        SegmentTree.result stTree = 34 andalso
        List.all (fn lo =>
          List.all (fn hi =>
            if lo > hi then true
            else
              let
                fun naive (k, acc) = if k > hi then acc else naive (k + 1, acc + Vector.sub (mutData, k))
              in
                SegmentTree.query (stTree, lo, hi) = naive (lo, 0)
              end) (List.tabulate (8, fn j => j))) (List.tabulate (8, fn i => i))
      val spMin = SparseTable.build Int.min mutData
      val spArgMin = SparseTable.buildArgMin Int.compare mutData
      val spOk =
        List.all (fn lo =>
          List.all (fn hi =>
            if lo > hi then true
            else
              let
                fun naiveMin (k, bestIdx, bestVal) =
                  if k > hi then (bestIdx, bestVal)
                  else
                    let val v = Vector.sub (mutData, k)
                    in if v < bestVal then naiveMin (k + 1, k, v) else naiveMin (k + 1, bestIdx, bestVal) end
                val (bi, bv) = naiveMin (lo + 1, lo, Vector.sub (mutData, lo))
              in
                SparseTable.query (spMin, lo, hi) = bv
                andalso SparseTable.query (spArgMin, lo, hi) = bi
              end) (List.tabulate (8, fn j => j))) (List.tabulate (8, fn i => i))
      val () = recordCheck (c, "p0-fd-util-cp/tier3/tier-a-fenwick-segtree-sparsetable",
        ftOk andalso segOk andalso spOk,
        "FenwickTree, SegmentTree, SparseTable exact vs naive O(n)")

      (* ---- Part B: Tier 3 + Tier 4 CP Global Constraints via OrToolsCp & FdSolver ---- *)

      fun loadGoldenMap () : (string * (string * IntInf.int * int)) list =
        case readTsvRows "p0_fd_cp.tsv" of
          NONE =>
            (recordCheck (c, "p0-fd-util-cp/golden/load", false, "missing p0_fd_cp.tsv"); [])
        | SOME rows =>
            List.mapPartial (fn cols =>
              case cols of
                [id, _, expSt, expValS, expCntS, _, _] =>
                  SOME (id, (expSt, parseIntInfOrZero expValS, parseIntOrZero expCntS))
              | _ => NONE) rows

      val gMap = loadGoldenMap ()
      fun goldenOf (id : string) : string * IntInf.int * int =
        case List.find (fn (k, _) => k = id) gMap of
          SOME (_, v) => v
        | NONE => ("MISSING", z0, ~1)

      (* 1. N-Queens 4, 6, 8 *)
      val () = List.app (fn (gid, n) =>
        let
          val (expSt, _, expCnt) = goldenOf gid
          val (m, qs) = mkNQueensModel n
          val res = OrToolsCp.solveAll m
          val allValid = List.all (fn sol => verifyNQueensSol (n, qs, sol)) (#solutions res)
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/" ^ gid,
            expSt = "OPTIMAL" andalso #status res = OrToolsCp.Optimal
            andalso List.length (#solutions res) = expCnt andalso allValid,
            "count=" ^ Int.toString (List.length (#solutions res)) ^ " exp=" ^ Int.toString expCnt)
        end) [("CP_NQueens4", 4), ("CP_NQueens6", 6), ("CP_NQueens8", 8)]

      (* 2. AllDifferent 4 permutations *)
      val () =
        let
          val (_, _, expCnt) = goldenOf "CP_AllDiff4Perm"
          fun mkV (0, m, acc) = (m, List.rev acc)
            | mkV (k, m, acc) =
                let val (v, m') = OrToolsCp.intVar (z0, ii 3) m
                in mkV (k - 1, m', v :: acc) end
          val (m0, vs) = mkV (4, OrToolsCp.empty (), [])
          val res = OrToolsCp.solveAll (OrToolsCp.addAllDifferent vs m0)
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_AllDiff4Perm",
            #status res = OrToolsCp.Optimal andalso List.length (#solutions res) = expCnt,
            "count=" ^ Int.toString (List.length (#solutions res)))
        end

      (* 3. AllDifferentExcept0: 5 vars in 0..3, maximize sum -> 6 *)
      val () =
        let
          val (_, expVal, _) = goldenOf "CP_AllDiffExcept0"
          fun mkV (0, m, acc) = (m, List.rev acc)
            | mkV (k, m, acc) =
                let val (v, m') = OrToolsCp.intVar (z0, ii 3) m
                in mkV (k - 1, m', v :: acc) end
          val (m0, vs) = mkV (5, OrToolsCp.empty (), [])
          val (sumV, m1) = OrToolsCp.intVar (z0, ii 15) m0
          val terms = (ii ~1, sumV) :: List.map (fn v => (z1, v)) vs
          val m2 = OrToolsCp.addLinear (terms, OrToolsCp.Eq, z0) m1
          val m3 = OrToolsCp.addAllDifferentExcept0 vs m2
          val res = OrToolsCp.solve (OrToolsCp.maximize sumV m3)
          val validNz =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val xs = List.map (fn v => OrToolsCp.value (sol, v)) vs
                  val nz = List.filter (fn x => x <> z0) xs
                  fun uniq [] = true
                    | uniq (x :: rest) = not (List.exists (fn y => y = x) rest) andalso uniq rest
                in
                  uniq nz andalso List.foldl IntInf.+ z0 xs = expVal
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_AllDiffExcept0",
            #status res = OrToolsCp.Optimal andalso #objectiveValue res = SOME expVal andalso validNz,
            "opt=" ^ Option.getOpt (Option.map intInfAscii (#objectiveValue res), "NONE"))
        end

      (* 4. Cumulative: cap=4, dur=[2,3,2,4], h=[2,2,3,1], min makespan = 6 *)
      val cumDurs = [2, 3, 2, 4]
      val cumHeights = [2, 2, 3, 1]
      val cumCap = 4
      val () =
        let
          val (_, expVal, _) = goldenOf "CP_Cumulative4"
          val (mkV, m0) = OrToolsCp.intVar (z0, ii 12) (OrToolsCp.empty ())
          val (capV, m1) = OrToolsCp.intConst (ii cumCap) m0
          fun addTasks ([], [], m, acc) = (m, List.rev acc)
            | addTasks (d :: ds, h :: hs, m, acc) =
                let
                  val (sV, mA) = OrToolsCp.intVar (z0, ii 10) m
                  val (dV, mB) = OrToolsCp.intConst (ii d) mA
                  val (eV, mC) = OrToolsCp.intVar (ii d, ii 12) mB
                  val (hV, mD) = OrToolsCp.intConst (ii h) mC
                  val mE = OrToolsCp.addLinear ([(z1, sV), (z1, dV), (ii ~1, eV)], OrToolsCp.Eq, z0) mD
                  val mF = OrToolsCp.addLinear ([(z1, eV), (ii ~1, mkV)], OrToolsCp.Le, z0) mE
                in
                  addTasks (ds, hs, mF, {start = sV, dur = dV, end_ = eV, height = hV} :: acc)
                end
            | addTasks _ = raise Fail "mismatched task lists"
          val (m2, tasks) = addTasks (cumDurs, cumHeights, m1, [])
          val m3 = OrToolsCp.addCumulative (tasks, capV) m2
          val res = OrToolsCp.solve (OrToolsCp.minimize mkV m3)
          val profileOk =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val mk = IntInf.toInt (OrToolsCp.value (sol, mkV))
                  fun loadAt t =
                    List.foldl (fn ({start, dur, height, ...}, acc) =>
                      let
                        val s = IntInf.toInt (OrToolsCp.value (sol, start))
                        val d = IntInf.toInt (OrToolsCp.value (sol, dur))
                        val h = IntInf.toInt (OrToolsCp.value (sol, height))
                      in if s <= t andalso t < s + d then acc + h else acc end) 0 tasks
                in
                  List.all (fn t => loadAt t <= cumCap) (List.tabulate (mk + 1, fn t => t))
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Cumulative4",
            #status res = OrToolsCp.Optimal andalso #objectiveValue res = SOME expVal andalso profileOk,
            "makespan=" ^ Option.getOpt (Option.map intInfAscii (#objectiveValue res), "NONE"))
        end

      (* 5. Diffn: 4 rectangles (2,2),(2,1),(1,2),(1,1) in height 3 -> min width = 3 *)
      val diffnDims = [(2, 2), (2, 1), (1, 2), (1, 1)]
      val diffnH = 3
      val () =
        let
          val (_, expVal, _) = goldenOf "CP_Diffn4Boxes"
          val (wV, m0) = OrToolsCp.intVar (ii 2, ii 6) (OrToolsCp.empty ())
          fun addRects ([], m, acc) = (m, List.rev acc)
            | addRects ((dx, dy) :: rest, m, acc) =
                let
                  val (xV, mA) = OrToolsCp.intVar (z0, ii (6 - dx)) m
                  val (dxV, mB) = OrToolsCp.intConst (ii dx) mA
                  val (yV, mC) = OrToolsCp.intVar (z0, ii (diffnH - dy)) mB
                  val (dyV, mD) = OrToolsCp.intConst (ii dy) mC
                  val mE = OrToolsCp.addLinear ([(z1, xV), (ii ~1, wV)], OrToolsCp.Le, ii (~dx)) mD
                in
                  addRects (rest, mE, {x = xV, dx = dxV, y = yV, dy = dyV} :: acc)
                end
          val (m1, rects) = addRects (diffnDims, m0, [])
          val m2 = OrToolsCp.addDiffn rects m1
          val res = OrToolsCp.solve (OrToolsCp.minimize wV m2)
          val nonOverlapOk =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val boxes = List.map (fn {x, dx, y, dy} =>
                    (OrToolsCp.value (sol, x), OrToolsCp.value (sol, dx),
                     OrToolsCp.value (sol, y), OrToolsCp.value (sol, dy))) rects
                  fun pairs [] = true
                    | pairs ((x1, dx1, y1, dy1) :: rest) =
                        List.all (fn (x2, dx2, y2, dy2) =>
                          IntInf.<= (IntInf.+ (x1, dx1), x2)
                          orelse IntInf.<= (IntInf.+ (x2, dx2), x1)
                          orelse IntInf.<= (IntInf.+ (y1, dy1), y2)
                          orelse IntInf.<= (IntInf.+ (y2, dy2), y1)) rest
                        andalso pairs rest
                in
                  pairs boxes
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Diffn4Boxes",
            #status res = OrToolsCp.Optimal andalso #objectiveValue res = SOME expVal andalso nonOverlapOk,
            "minW=" ^ Option.getOpt (Option.map intInfAscii (#objectiveValue res), "NONE"))
        end

      (* 6. Pack: 5 items [6,5,4,3,2] into 3 bins -> min max-load = 7 *)
      val packWeights = [6, 5, 4, 3, 2]
      val () =
        let
          val (_, expVal, _) = goldenOf "CP_Pack5Items"
          val (maxL, m0) = OrToolsCp.intVar (z0, ii 20) (OrToolsCp.empty ())
          fun mkN (0, lo, hi, m, acc) = (m, Vector.fromList (List.rev acc))
            | mkN (k, lo, hi, m, acc) =
                let val (v, m') = OrToolsCp.intVar (ii lo, ii hi) m
                in mkN (k - 1, lo, hi, m', v :: acc) end
          val (m1, bins) = mkN (5, 0, 2, m0, [])
          val (m2, loads) = mkN (3, 0, 20, m1, [])
          val m3 = Vector.foldl (fn (lv, m) =>
            OrToolsCp.addLinear ([(z1, lv), (ii ~1, maxL)], OrToolsCp.Le, z0) m) m2 loads
          val wVec = Vector.fromList (List.map ii packWeights)
          val m4 = OrToolsCp.addPack {bins = bins, weights = wVec, loads = loads} m3
          val res = OrToolsCp.solve (OrToolsCp.minimize maxL m4)
          val packOk =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val calc = Array.array (3, z0)
                  val () = Vector.appi (fn (i, bv) =>
                    let val b = IntInf.toInt (OrToolsCp.value (sol, bv))
                    in Array.update (calc, b, IntInf.+ (Array.sub (calc, b), Vector.sub (wVec, i))) end) bins
                in
                  List.all (fn b =>
                    Array.sub (calc, b) = OrToolsCp.value (sol, Vector.sub (loads, b))
                    andalso IntInf.<= (Array.sub (calc, b), expVal)) [0, 1, 2]
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Pack5Items",
            #status res = OrToolsCp.Optimal andalso #objectiveValue res = SOME expVal andalso packOk,
            "minMaxLoad=" ^ Option.getOpt (Option.map intInfAscii (#objectiveValue res), "NONE"))
        end

      (* 7. Inverse: bijections on 0..3 -> 24 solutions *)
      val () =
        let
          val (_, _, expCnt) = goldenOf "CP_Inverse4"
          fun mkN (0, m, acc) = (m, Vector.fromList (List.rev acc))
            | mkN (k, m, acc) =
                let val (v, m') = OrToolsCp.intVar (z0, ii 3) m
                in mkN (k - 1, m', v :: acc) end
          val (m0, fv) = mkN (4, OrToolsCp.empty (), [])
          val (m1, iv) = mkN (4, m0, [])
          val res = OrToolsCp.solveAll (OrToolsCp.addInverse (fv, iv) m1)
          val invOk = List.all (fn sol =>
            List.all (fn i =>
              let val j = IntInf.toInt (OrToolsCp.value (sol, Vector.sub (fv, i)))
              in IntInf.toInt (OrToolsCp.value (sol, Vector.sub (iv, j))) = i end) [0, 1, 2, 3]) (#solutions res)
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Inverse4",
            #status res = OrToolsCp.Optimal andalso List.length (#solutions res) = expCnt andalso invOk,
            "count=" ^ Int.toString (List.length (#solutions res)))
        end

      (* 8. TableNegated (addForbiddenAssignments): 3 binary vars minus 3 forbidden -> 5 *)
      val () =
        let
          val (_, _, expCnt) = goldenOf "CP_TableNegated3"
          val (b0, m0) = OrToolsCp.boolVar (OrToolsCp.empty ())
          val (b1, m1) = OrToolsCp.boolVar m0
          val (b2, m2) = OrToolsCp.boolVar m1
          val forb = [[z0, z0, z0], [z1, z1, z1], [z0, z1, z0]]
          val res = OrToolsCp.solveAll (OrToolsCp.addForbiddenAssignments ([b0, b1, b2], forb) m2)
          val forbOk = List.all (fn sol =>
            let val tup = [OrToolsCp.value (sol, b0), OrToolsCp.value (sol, b1), OrToolsCp.value (sol, b2)]
            in not (List.exists (fn f => f = tup) forb) end) (#solutions res)
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_TableNegated3",
            #status res = OrToolsCp.Optimal andalso List.length (#solutions res) = expCnt andalso forbOk,
            "count=" ^ Int.toString (List.length (#solutions res)))
        end

      (* 9. Reservoir: 4 distinct-time events [+2,+2,-2,-2], level in [0,3], min max(time) = 3 *)
      val () =
        let
          val (_, expVal, _) = goldenOf "CP_Reservoir4"
          val (maxT, m0) = OrToolsCp.intVar (z0, ii 4) (OrToolsCp.empty ())
          val (t0, m1) = OrToolsCp.intVar (z0, ii 4) m0
          val (t1, m2) = OrToolsCp.intVar (z0, ii 4) m1
          val (t2, m3) = OrToolsCp.intVar (z0, ii 4) m2
          val (t3, m4) = OrToolsCp.intVar (z0, ii 4) m3
          val ts = [t0, t1, t2, t3]
          val m5 = List.foldl (fn (tv, m) =>
            OrToolsCp.addLinear ([(z1, tv), (ii ~1, maxT)], OrToolsCp.Le, z0) m) m4 ts
          val m6 = OrToolsCp.addAllDifferent ts m5
          val evs = [
            {time = t0, change = ii 2, active = NONE},
            {time = t1, change = ii 2, active = NONE},
            {time = t2, change = ii ~2, active = NONE},
            {time = t3, change = ii ~2, active = NONE}
          ]
          val m7 = OrToolsCp.addReservoir {minLevel = z0, maxLevel = ii 3, events = evs} m6
          val res = OrToolsCp.solve (OrToolsCp.minimize maxT m7)
          val resOk =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val pairs = List.map (fn {time, change, ...} => (OrToolsCp.value (sol, time), change)) evs
                in
                  List.all (fn ti =>
                    let
                      val lvl = List.foldl (fn ((et, ch), acc) =>
                        if IntInf.<= (et, ii ti) then IntInf.+ (acc, ch) else acc) z0 pairs
                    in IntInf.>= (lvl, z0) andalso IntInf.<= (lvl, ii 3) end) [0, 1, 2, 3, 4]
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Reservoir4",
            #status res = OrToolsCp.Optimal andalso #objectiveValue res = SOME expVal andalso resOk,
            "minMaxT=" ^ Option.getOpt (Option.map intInfAscii (#objectiveValue res), "NONE"))
        end

      (* 10. Circuit: 5-node single Hamiltonian cycles -> (5-1)! = 24 *)
      val () =
        let
          val (_, _, expCnt) = goldenOf "CP_Circuit5"
          fun mkN (0, m, acc) = (m, Vector.fromList (List.rev acc))
            | mkN (k, m, acc) =
                let val (v, m') = OrToolsCp.intVar (z0, ii 4) m
                in mkN (k - 1, m', v :: acc) end
          val (m0, succs) = mkN (5, OrToolsCp.empty (), [])
          val res = OrToolsCp.solveAll (OrToolsCp.addCircuit succs m0)
          val circOk = List.all (fn sol =>
            let
              fun walk (u, steps) =
                if steps = 5 then u = 0
                else if steps > 0 andalso u = 0 then false
                else walk (IntInf.toInt (OrToolsCp.value (sol, Vector.sub (succs, u))), steps + 1)
            in walk (0, 0) end) (#solutions res)
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Circuit5",
            #status res = OrToolsCp.Optimal andalso List.length (#solutions res) = expCnt andalso circOk,
            "count=" ^ Int.toString (List.length (#solutions res)))
        end

      (* 11. Automaton: length-4 binary strings with no consecutive 1s -> 8 *)
      val () =
        let
          val (_, _, expCnt) = goldenOf "CP_Automaton4"
          fun mkB (0, m, acc) = (m, List.rev acc)
            | mkB (k, m, acc) =
                let val (v, m') = OrToolsCp.boolVar m
                in mkB (k - 1, m', v :: acc) end
          val (m0, bs) = mkB (4, OrToolsCp.empty (), [])
          (* State 0: last was 0 (or start); State 1: last was 1 *)
          val trans = [(0, z0, 0), (0, z1, 1), (1, z0, 0)]
          val res = OrToolsCp.solveAll (OrToolsCp.addAutomaton (bs, 0, [0, 1], trans) m0)
          val dfaOk = List.all (fn sol =>
            let
              val xs = List.map (fn v => OrToolsCp.value (sol, v)) bs
              fun no11 [] = true
                | no11 [_] = true
                | no11 (a :: (rest as b :: _)) = not (a = z1 andalso b = z1) andalso no11 rest
            in no11 xs end) (#solutions res)
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Automaton4",
            #status res = OrToolsCp.Optimal andalso List.length (#solutions res) = expCnt andalso dfaOk,
            "count=" ^ Int.toString (List.length (#solutions res)))
        end

      (* 12. Count: 5 vars in 0..2 with count(1) = 3 and maximize sum -> [1,1,1,2,2] sum=7, count=3 *)
      val () =
        let
          val (_, expCntTarget, _) = goldenOf "CP_Count5"
          fun mkV (0, m, acc) = (m, List.rev acc)
            | mkV (k, m, acc) =
                let val (v, m') = OrToolsCp.intVar (z0, ii 2) m
                in mkV (k - 1, m', v :: acc) end
          val (m0, vs) = mkV (5, OrToolsCp.empty (), [])
          val (cntV, m1) = OrToolsCp.intConst expCntTarget m0
          val (sumV, m2) = OrToolsCp.intVar (z0, ii 10) m1
          val m3 = OrToolsCp.addCount (vs, z1, cntV) m2
          val m4 = OrToolsCp.addLinear ((ii ~1, sumV) :: List.map (fn v => (z1, v)) vs, OrToolsCp.Eq, z0) m3
          val res = OrToolsCp.solve (OrToolsCp.maximize sumV m4)
          val cntOk =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val xs = List.map (fn v => OrToolsCp.value (sol, v)) vs
                  val ones = List.length (List.filter (fn x => x = z1) xs)
                in
                  ii ones = expCntTarget andalso OrToolsCp.value (sol, sumV) = ii 7
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Count5",
            #status res = OrToolsCp.Optimal andalso cntOk,
            "count(1)=3 maxSum=7")
        end

      (* 13. Deviation: 4 allDifferent vars in 0..5, sum=10 -> min dev = 16 *)
      val () =
        let
          val (_, expVal, _) = goldenOf "CP_Deviation4"
          fun mkV (0, m, acc) = (m, List.rev acc)
            | mkV (k, m, acc) =
                let val (v, m') = OrToolsCp.intVar (z0, ii 5) m
                in mkV (k - 1, m', v :: acc) end
          val (m0, vs) = mkV (4, OrToolsCp.empty (), [])
          val (sumV, m1) = OrToolsCp.intConst (ii 10) m0
          val (devV, m2) = OrToolsCp.intVar (z0, ii 60) m1
          val m3 = OrToolsCp.addAllDifferent vs m2
          val m4 = OrToolsCp.addDeviation (vs, sumV, devV) m3
          val res = OrToolsCp.solve (OrToolsCp.minimize devV m4)
          val devOk =
            case #solution res of
              NONE => false
            | SOME sol =>
                let
                  val xs = List.map (fn v => OrToolsCp.value (sol, v)) vs
                  val calcDev = List.foldl (fn (x, acc) =>
                    IntInf.+ (acc, IntInf.abs (IntInf.- (IntInf.* (ii 4, x), ii 10)))) z0 xs
                in
                  List.foldl IntInf.+ z0 xs = ii 10 andalso calcDev <= expVal
                end
        in
          recordCheck (c, "p0-fd-util-cp/tier3-4/CP_Deviation4",
            #status res = OrToolsCp.Optimal andalso #objectiveValue res = SOME expVal andalso devOk,
            "minDev=" ^ Option.getOpt (Option.map intInfAscii (#objectiveValue res), "NONE"))
        end

      (* 14. FdSolver.localSearch hill-climbing check *)
      val () =
        let
          val st = FdSolver.create ()
          val dom = FdDomain.interval (FdDomain.Finite z0, FdDomain.Finite (ii 5))
          val x = FdSolver.freshVar (st, dom)
          val y = FdSolver.freshVar (st, dom)
          val objV = FdSolver.freshVar (st, FdDomain.interval (FdDomain.Finite z0, FdDomain.Finite (ii 20)))
          val okPost =
            FdSolver.linear (st, [(z1, x), (z1, y)], FdSolver.Ge, ii 3)
            andalso FdSolver.linear (st, [(ii 2, x), (ii 3, y), (ii ~1, objV)], FdSolver.Eq, z0)
          fun neighbors (v : IntInf.int vector) : IntInf.int vector list =
            let
              val xv = Vector.sub (v, 0)
              val yv = Vector.sub (v, 1)
              fun mk (a, b) = Vector.fromList [a, b, IntInf.+ (IntInf.* (ii 2, a), IntInf.* (ii 3, b))]
            in
              [mk (IntInf.- (xv, z1), yv), mk (xv, IntInf.- (yv, z1)),
               mk (IntInf.+ (xv, z1), IntInf.- (yv, z1))]
            end
          val lsRes =
            if okPost then
              FdSolver.localSearch (st, {
                vars = [x, y, objV],
                initial = Vector.fromList [ii 4, ii 4, ii 20],
                obj = objV,
                neighbors = neighbors,
                maxSteps = 20
              })
            else NONE
          val lsOk =
            case lsRes of
              SOME (bestV, bestObj) =>
                bestObj = ii 6 andalso Vector.sub (bestV, 0) = ii 3 andalso Vector.sub (bestV, 1) = z0
            | NONE => false
        in
          recordCheck (c, "p0-fd-util-cp/tier3/fd-local-search", lsOk, "hill-climbing reaches exact min 6")
        end

      (* ---- Part C: Tier 1 Python OR-Tools CP-SAT Differential ---- *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p0-fd-util-cp/tier1-ortools-cpsat", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pyLines = pyCpCompatLines @ [
              "# 1. N-Queens 4 & 6 exact counts",
              "def count_nq(n):",
              "  m = cp_model.CpModel()",
              "  q = [cp_call(m, 'new_int_var', 'NewIntVar', 0, n - 1, f'q{i}') for i in range(n)]",
              "  cp_call(m, 'add_all_different', 'AddAllDifferent', q)",
              "  cp_call(m, 'add_all_different', 'AddAllDifferent', [q[i] + i for i in range(n)])",
              "  cp_call(m, 'add_all_different', 'AddAllDifferent', [q[i] - i for i in range(n)])",
              "  s = cp_model.CpSolver()",
              "  s.parameters.enumerate_all_solutions = True",
              "  cb = SolCounter()",
              "  cp_call(s, 'solve', 'Solve', m, cb)",
              "  return cb.count",
              "print('ORT_NQ4|' + str(count_nq(4)))",
              "print('ORT_NQ6|' + str(count_nq(6)))",

              "# 2. Cumulative4 min makespan",
              "m = cp_model.CpModel()",
              "durs, hs = [2, 3, 2, 4], [2, 2, 3, 1]",
              "mk = cp_call(m, 'new_int_var', 'NewIntVar', 0, 12, 'mk')",
              "ivs = []",
              "for i, (d, h) in enumerate(zip(durs, hs)):",
              "  st_v = cp_call(m, 'new_int_var', 'NewIntVar', 0, 10, f's{i}')",
              "  en_v = cp_call(m, 'new_int_var', 'NewIntVar', d, 12, f'e{i}')",
              "  ivs.append(cp_call(m, 'new_interval_var', 'NewIntervalVar', st_v, d, en_v, f'iv{i}'))",
              "  cp_call(m, 'add', 'Add', en_v <= mk)",
              "cp_call(m, 'add_cumulative', 'AddCumulative', ivs, hs, 4)",
              "cp_call(m, 'minimize', 'Minimize', mk)",
              "s = cp_model.CpSolver()",
              "cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_CUM4|' + str(cp_obj_val(s)))",

              "# 3. Diffn4Boxes min width",
              "m = cp_model.CpModel()",
              "dims = [(2,2),(2,1),(1,2),(1,1)]",
              "W = cp_call(m, 'new_int_var', 'NewIntVar', 2, 6, 'W')",
              "xis, yis = [], []",
              "for i, (dx, dy) in enumerate(dims):",
              "  xv = cp_call(m, 'new_int_var', 'NewIntVar', 0, 6 - dx, f'x{i}')",
              "  yv = cp_call(m, 'new_int_var', 'NewIntVar', 0, 3 - dy, f'y{i}')",
              "  xis.append(cp_call(m, 'new_fixed_size_interval_var', 'NewFixedSizeIntervalVar', xv, dx, f'xi{i}'))",
              "  yis.append(cp_call(m, 'new_fixed_size_interval_var', 'NewFixedSizeIntervalVar', yv, dy, f'yi{i}'))",
              "  cp_call(m, 'add', 'Add', xv + dx <= W)",
              "cp_call(m, 'add_no_overlap_2d', 'AddNoOverlap2D', xis, yis)",
              "cp_call(m, 'minimize', 'Minimize', W)",
              "s = cp_model.CpSolver()",
              "cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_DIFFN4|' + str(cp_obj_val(s)))",

              "# 4. Pack5Items min max-load",
              "m = cp_model.CpModel()",
              "ws = [6, 5, 4, 3, 2]",
              "x = [[cp_call(m, 'new_bool_var', 'NewBoolVar', f'p{i}_{b}') for b in range(3)] for i in range(5)]",
              "maxL = cp_call(m, 'new_int_var', 'NewIntVar', 0, 20, 'maxL')",
              "for i in range(5): cp_call(m, 'add', 'Add', sum(x[i]) == 1)",
              "for b in range(3): cp_call(m, 'add', 'Add', sum(ws[i] * x[i][b] for i in range(5)) <= maxL)",
              "cp_call(m, 'minimize', 'Minimize', maxL)",
              "s = cp_model.CpSolver()",
              "cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_PACK5|' + str(cp_obj_val(s)))",

              "# 5. Reservoir4 min completion time",
              "m = cp_model.CpModel()",
              "ts = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 4, f't{i}') for i in range(4)]",
              "maxT = cp_call(m, 'new_int_var', 'NewIntVar', 0, 4, 'maxT')",
              "cp_call(m, 'add_all_different', 'AddAllDifferent', ts)",
              "for tv in ts: cp_call(m, 'add', 'Add', tv <= maxT)",
              "cp_call(m, 'add_reservoir_constraint', 'AddReservoirConstraint', ts, [2, 2, -2, -2], 0, 3)",
              "cp_call(m, 'minimize', 'Minimize', maxT)",
              "s = cp_model.CpSolver()",
              "cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_RES4|' + str(cp_obj_val(s)))",

              "# 6. Deviation4 min L1 deviation",
              "m = cp_model.CpModel()",
              "xs = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 5, f'd{i}') for i in range(4)]",
              "ds = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 20, f'a{i}') for i in range(4)]",
              "cp_call(m, 'add_all_different', 'AddAllDifferent', xs)",
              "cp_call(m, 'add', 'Add', sum(xs) == 10)",
              "for i in range(4): cp_call(m, 'add_abs_equality', 'AddAbsEquality', ds[i], 4 * xs[i] - 10)",
              "cp_call(m, 'minimize', 'Minimize', sum(ds))",
              "s = cp_model.CpSolver()",
              "cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_DEV4|' + str(cp_obj_val(s)))",

              "# 7. Inverse4, TableNegated3, Automaton4 exact counts",
              "m = cp_model.CpModel()",
              "fv = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 3, f'f{i}') for i in range(4)]",
              "iv = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 3, f'i{i}') for i in range(4)]",
              "cp_call(m, 'add_inverse', 'AddInverse', fv, iv)",
              "s = cp_model.CpSolver(); s.parameters.enumerate_all_solutions = True; cb = SolCounter()",
              "cp_call(s, 'solve', 'Solve', m, cb)",
              "print('ORT_INV4|' + str(cb.count))",

              "m = cp_model.CpModel()",
              "bs = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'b{i}') for i in range(3)]",
              "cp_call(m, 'add_forbidden_assignments', 'AddForbiddenAssignments', bs, [(0,0,0),(1,1,1),(0,1,0)])",
              "s = cp_model.CpSolver(); s.parameters.enumerate_all_solutions = True; cb = SolCounter()",
              "cp_call(s, 'solve', 'Solve', m, cb)",
              "print('ORT_TNEG3|' + str(cb.count))",

              "m = cp_model.CpModel()",
              "asv = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'a{i}') for i in range(4)]",
              "cp_call(m, 'add_automaton', 'AddAutomaton', asv, 0, [0, 1], [(0,0,0),(0,1,1),(1,0,0)])",
              "s = cp_model.CpSolver(); s.parameters.enumerate_all_solutions = True; cb = SolCounter()",
              "cp_call(s, 'solve', 'Solve', m, cb)",
              "print('ORT_AUTO4|' + str(cb.count))",

              "# 8. Circuit5 exact Hamiltonian cycle count",
              "m = cp_model.CpModel()",
              "arcs = [(i, j, cp_call(m, 'new_bool_var', 'NewBoolVar', f'c_{i}_{j}')) for i in range(5) for j in range(5) if i != j]",
              "cp_call(m, 'add_circuit', 'AddCircuit', arcs)",
              "s = cp_model.CpSolver(); s.parameters.enumerate_all_solutions = True; cb = SolCounter()",
              "cp_call(s, 'solve', 'Solve', m, cb)",
              "print('ORT_CIRC5|' + str(cb.count))",

              "# 9. Domain algebra parity if ortools.util.python.sorted_interval_list is present",
              "try:",
              "  from ortools.util.python import sorted_interval_list as sil",
              "  da = sil.Domain.from_flat_intervals([1, 3, 6, 8, 12, 15])",
              "  im = da.inverse_multiplication_by(2)",
              "  print('ORT_DOM_INVMUL|' + ','.join(str(x) for x in im.flattened_intervals()))",
              "except Exception:",
              "  print('ORT_DOM_INVMUL|UNAVAILABLE')"
            ]
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p0_fd_cp_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-fd-util-cp/tier1-ortools-exec", false, msg)
            else
              let
                fun checkEq (lbl, key, want) =
                  recordCheck (c, "p0-fd-util-cp/tier1-ortools/" ^ lbl,
                    findKv (kvs, key) = SOME want,
                    "ortools=" ^ Option.getOpt (findKv (kvs, key), "NONE") ^ " rune=" ^ want)
              in
                checkEq ("nqueens4-count", "ORT_NQ4", "2");
                checkEq ("nqueens6-count", "ORT_NQ6", "4");
                checkEq ("cumulative4-makespan", "ORT_CUM4", "6");
                checkEq ("diffn4-width", "ORT_DIFFN4", "3");
                checkEq ("pack5-maxload", "ORT_PACK5", "7");
                checkEq ("reservoir4-completion", "ORT_RES4", "3");
                checkEq ("deviation4-mindev", "ORT_DEV4", "16");
                checkEq ("inverse4-count", "ORT_INV4", "24");
                checkEq ("table-negated3-count", "ORT_TNEG3", "5");
                checkEq ("automaton4-count", "ORT_AUTO4", "8");
                checkEq ("circuit5-count", "ORT_CIRC5", "24");
                case findKv (kvs, "ORT_DOM_INVMUL") of
                  SOME "UNAVAILABLE" => ()
                | SOME got =>
                    let
                      val runeFlat =
                        case OrToolsUtil.domainFlattenedIntervals invMul2 of
                          SOME xs => String.concatWith "," (List.map intInfAscii xs)
                        | NONE => ""
                    in
                      recordCheck (c, "p0-fd-util-cp/tier1-ortools/domain-inverse-mul",
                        got = runeFlat, "ortools=" ^ got ^ " rune=" ^ runeFlat)
                    end
                | NONE => ()
              end
          end

      (* ---- Part D: Tier 2 Z3 Differential on CP Optimization & SymPy on PWL/Affine ---- *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p0-fd-util-cp/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            (* Z3 SMT-LIB2 check for Pack5Items min max-load = 7 *)
            val packSmt = [
              "(declare-const b0 Int) (declare-const b1 Int) (declare-const b2 Int) (declare-const b3 Int) (declare-const b4 Int)",
              "(declare-const obj Int)",
              "(assert (and (<= 0 b0) (<= b0 2) (<= 0 b1) (<= b1 2) (<= 0 b2) (<= b2 2) (<= 0 b3) (<= b3 2) (<= 0 b4) (<= b4 2)))",
              "(assert (<= (+ (ite (= b0 0) 6 0) (ite (= b1 0) 5 0) (ite (= b2 0) 4 0) (ite (= b3 0) 3 0) (ite (= b4 0) 2 0)) obj))",
              "(assert (<= (+ (ite (= b0 1) 6 0) (ite (= b1 1) 5 0) (ite (= b2 1) 4 0) (ite (= b3 1) 3 0) (ite (= b4 1) 2 0)) obj))",
              "(assert (<= (+ (ite (= b0 2) 6 0) (ite (= b1 2) 5 0) (ite (= b2 2) 4 0) (ite (= b3 2) 3 0) (ite (= b4 2) 2 0)) obj))",
              "(minimize obj)",
              "(check-sat)",
              "(get-value (obj))"
            ]
            val (rcP, outP, errP) = runZ3Smt2 (c, "z3cp_pack5", packSmt)
            val () = recordCheck (c, "p0-fd-util-cp/tier2-z3/pack5-maxload",
              rcP = 0 andalso firstLine outP = "sat" andalso parseZ3ObjValue outP = SOME (ii 7),
              "z3=" ^ firstLine (outP ^ " " ^ errP))

            (* Z3 SMT-LIB2 check for Deviation4 min L1 deviation = 16 *)
            val devSmt = [
              "(declare-const x0 Int) (declare-const x1 Int) (declare-const x2 Int) (declare-const x3 Int)",
              "(declare-const obj Int)",
              "(assert (and (<= 0 x0) (<= x0 5) (<= 0 x1) (<= x1 5) (<= 0 x2) (<= x2 5) (<= 0 x3) (<= x3 5)))",
              "(assert (distinct x0 x1 x2 x3))",
              "(assert (= (+ x0 x1 x2 x3) 10))",
              "(define-fun a ((z Int)) Int (ite (>= z 0) z (- z)))",
              "(assert (= obj (+ (a (- (* 4 x0) 10)) (a (- (* 4 x1) 10)) (a (- (* 4 x2) 10)) (a (- (* 4 x3) 10)))))",
              "(minimize obj)",
              "(check-sat)",
              "(get-value (obj))"
            ]
            val (rcD, outD, errD) = runZ3Smt2 (c, "z3cp_dev4", devSmt)
            val () = recordCheck (c, "p0-fd-util-cp/tier2-z3/deviation4-mindev",
              rcD = 0 andalso firstLine outD = "sat" andalso parseZ3ObjValue outD = SOME (ii 16),
              "z3=" ^ firstLine (outD ^ " " ^ errD))

            (* Z3 SMT-LIB2 check for Reservoir4 min completion time = 3 *)
            val resSmt = [
              "(declare-const t0 Int) (declare-const t1 Int) (declare-const t2 Int) (declare-const t3 Int)",
              "(declare-const obj Int)",
              "(assert (and (<= 0 t0) (<= t0 4) (<= 0 t1) (<= t1 4) (<= 0 t2) (<= t2 4) (<= 0 t3) (<= t3 4)))",
              "(assert (distinct t0 t1 t2 t3))",
              "(assert (and (<= t0 obj) (<= t1 obj) (<= t2 obj) (<= t3 obj)))",
              "(define-fun lvl ((t Int)) Int (+ (ite (<= t0 t) 2 0) (ite (<= t1 t) 2 0) (ite (<= t2 t) (- 2) 0) (ite (<= t3 t) (- 2) 0)))",
              "(assert (and (<= 0 (lvl 0)) (<= (lvl 0) 3) (<= 0 (lvl 1)) (<= (lvl 1) 3) (<= 0 (lvl 2)) (<= (lvl 2) 3) (<= 0 (lvl 3)) (<= (lvl 3) 3) (<= 0 (lvl 4)) (<= (lvl 4) 3)))",
              "(minimize obj)",
              "(check-sat)",
              "(get-value (obj))"
            ]
            val (rcR, outR, errR) = runZ3Smt2 (c, "z3cp_res4", resSmt)
            val () = recordCheck (c, "p0-fd-util-cp/tier2-z3/reservoir4-completion",
              rcR = 0 andalso firstLine outR = "sat" andalso parseZ3ObjValue outR = SOME (ii 3),
              "z3=" ^ firstLine (outR ^ " " ^ errR))
          in
            ()
          end

      (* Tier 2: SymPy exact symbolic check for PiecewiseLinear & AffineRelation *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) orelse not (#hasSympy (#oracles c)) then
          recordSkippedOracle (c, "p0-fd-util-cp/tier2-sympy", "SymPy unavailable in PYTHON_BIN")
        else
          let
            val pyLines = [
              "import sympy as sp",
              "x = sp.Symbol('x', integer=True)",
              "f = sp.Piecewise((2*x, (x >= 0) & (x <= 2)), (4 + 3*(x - 2), (x >= 2) & (x <= 5)))",
              "g = sp.Piecewise((10 - 2*(x - 1), (x >= 1) & (x <= 3)), (6 + 2*(x - 3), (x >= 3) & (x <= 6)))",
              "s_vals = [int((f + g).subs(x, k)) for k in range(1, 6)]",
              "print('SYM_PWL_SUM|' + ','.join(str(v) for v in s_vals))",
              "x0 = sp.Symbol('x0', integer=True)",
              "x1 = 2*x0 + 3",
              "x2 = sp.expand(3*x1 - 5)",
              "print('SYM_AFFINE|' + str(int(x2.coeff(x0))) + ',' + str(int(x2.subs(x0, 0))))"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p0_fd_sympy", pyLines)
            val runeSumCsv =
              String.concatWith "," (List.tabulate (5, fn i =>
                intInfAscii (Option.getOpt (OrToolsUtil.pwlValue (pwlSum, ii (i + 1)), ii ~999))))
          in
            if not okRun then
              recordCheck (c, "p0-fd-util-cp/tier2-sympy-exec", false, msg)
            else
              (recordCheck (c, "p0-fd-util-cp/tier2-sympy/pwl-sum",
                 findKv (kvs, "SYM_PWL_SUM") = SOME runeSumCsv,
                 "sympy=" ^ Option.getOpt (findKv (kvs, "SYM_PWL_SUM"), "NONE") ^ " rune=" ^ runeSumCsv);
               recordCheck (c, "p0-fd-util-cp/tier2-sympy/affine-chain",
                 findKv (kvs, "SYM_AFFINE") = SOME "6,4",
                 "sympy=" ^ Option.getOpt (findKv (kvs, "SYM_AFFINE"), "NONE")))
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Extensible Suite Registry (Pillar 0 + Modular Hooks for Pillars 1..7)  *)
  (* ====================================================================== *)

  type suite = {
    pillar : string,
    name : string,
    tiers : string,
    description : string,
    run : ctx -> unit
  }

  val pillar0Suites : suite list = [
    {
      pillar = "p0",
      name = "ledger",
      tiers = "T3:Self, T4:Ledger",
      description = "Mechanical 31-directory OR-Tools v10.0 completeness ledger (16 InScopeMath + 1 MappedExisting + 14 ExcludedPlatform) & compat isolation",
      run = suiteLedger
    },
    {
      pillar = "p0",
      name = "p0-sat",
      tiers = "T2:CaDiCaL+Z3, T3:RUP/DRAT/LRAT, T4:p0_sat_pb_maxsat.tsv",
      description = "SatCore CDCL + RUP/DRAT/LRAT + assumptions/cores + simplify vs CaDiCaL (incl. DRAT cross-check) and Z3",
      run = suiteP0Sat
    },
    {
      pillar = "p0",
      name = "p0-pb-maxsat",
      tiers = "T1:OR-Tools(CP-SAT), T2:Z3(Optimize), T3:verifyPb/evaluateCost, T4:p0_sat_pb_maxsat.tsv",
      description = "SatPb (OPB exact IntInf) & SatMax (OLL/Fu-Malik/LinearDown WCNF) vs Z3 Optimize and Python OR-Tools CP-SAT",
      run = suiteP0PbMaxsat
    },
    {
      pillar = "p0",
      name = "p0-graph-flow-match",
      tiers = "T1:OR-Tools(graph), T2:NetworkX+SciPy, T3:Flow/Slackness/Duals, T4:p0_graph_flows_matching.tsv",
      description = "GraphFlowInt (PushRelabel/Dinic/MinCut/MCF), GraphMatchInt (LSA/PM), OrToolsGraph vs OR-Tools graph, NetworkX, and SciPy",
      run = suiteP0GraphFlowMatch
    },
    {
      pillar = "p0",
      name = "p0-graph-exact-path",
      tiers = "T1:OR-Tools(CP-SAT), T2:NetworkX, T3:Self, T4:p0_graph_flows_matching.tsv",
      description = "GraphExact (TSP/Christofides/1-Tree/HamPath/MVC) & GraphPath (Bounded/Bidir/Multi Dijkstra, DAG CSP/Conn, Eulerian) vs NetworkX & OR-Tools",
      run = suiteP0GraphExactPath
    },
    {
      pillar = "p0",
      name = "p0-fd-util-cp",
      tiers = "T1:OR-Tools(CP-SAT/Domain), T2:Z3, T3:Self, T4:p0_fd_cp.tsv",
      description = "FdDomain, AffineRelation, PiecewiseLinear, Fenwick/SegTree/SparseTable, OrToolsUtil & OrToolsCp/FdSolver globals vs OR-Tools CP-SAT & Z3",
      run = suiteP0FdUtilCp
    }
  ]

  (* ====================================================================== *)
  (* Shared Helpers for Pillars P1-P7                                       *)
  (* ====================================================================== *)

  val posInf : real = Real.posInf
  val negInf : real = Real.negInf

  fun realApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun eqDom (k : int) : FdDomain.t = FdDomain.singleton (ii k)
  fun leDom (k : int) : FdDomain.t = FdDomain.interval (FdDomain.NegInf, FdDomain.Finite (ii k))
  fun geDom (k : int) : FdDomain.t = FdDomain.interval (FdDomain.Finite (ii k), FdDomain.PosInf)
  fun rangeDom (a : int, b : int) : FdDomain.t =
    FdDomain.interval (FdDomain.Finite (ii a), FdDomain.Finite (ii b))

  fun writePbFile (c : ctx, filename : string, bytes : Word8Vector.vector) : string =
    let
      val p = joinPath (#workDir c, filename)
      val () = FileIo.writeBytes (p, bytes)
    in
      p
    end

  fun realVecNormInf (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun go (i, mx) =
        if i >= n then mx
        else go (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
    in
      go (0, 0.0)
    end

  fun realVecDot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = Int.min (RealVector.length a, RealVector.length b)
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      go (0, 0.0)
    end

  fun spmvSafe (a : SparseMat.f64, x : RealVector.vector) : RealVector.vector =
    let val (m, n) = SparseMat.shape a
    in
      if m = 0 then RealVector.fromList []
      else if n = 0 then RealVector.tabulate (m, fn _ => 0.0)
      else SparseMat.matVecReal (a, x)
    end

  fun spmvTSafe (a : SparseMat.f64, y : RealVector.vector) : RealVector.vector =
    let val (m, n) = SparseMat.shape a
    in
      if n = 0 then RealVector.fromList []
      else if m = 0 then RealVector.tabulate (n, fn _ => 0.0)
      else SparseMat.matVecTReal (a, y)
    end

  fun optStatusTag (st : OptLp.status) : string =
    case st of
      OptLp.Optimal => "OPTIMAL"
    | OptLp.Infeasible => "INFEASIBLE"
    | OptLp.Unbounded => "UNBOUNDED"
    | OptLp.InfeasibleOrUnbounded => "INFEASIBLE_OR_UNBOUNDED"
    | OptLp.Suboptimal => "SUBOPTIMAL"
    | OptLp.MaxIter => "MAX_ITER"
    | OptLp.MaxEvals => "MAX_EVALS"
    | OptLp.MaxNodes => "MAX_NODES"
    | OptLp.Stalled => "STALLED"

  fun cpStatusTag (st : CpSolver.status) : string =
    case st of
      CpSolver.Optimal => "OPTIMAL"
    | CpSolver.Feasible => "FEASIBLE"
    | CpSolver.Infeasible => "INFEASIBLE"
    | CpSolver.ModelInvalid => "MODEL_INVALID"
    | CpSolver.Unknown => "UNKNOWN"

  (* Independent Tier 3 KKT & strong duality verifier for OptLp.solution *)
  fun verifyLpKkt (prob : OptLp.problem, sol : OptLp.solution, tol : real) : bool =
    if #status sol <> OptLp.Optimal then false
    else
      let
        val (m, n) = SparseMat.shape (#a prob)
        val x = #x sol
        val y = #y sol
        val z = #z sol
      in
        RealVector.length x = n andalso RealVector.length y = m andalso RealVector.length z = n
        andalso
        let
          val ax = spmvSafe (#a prob, x)
          val aty = spmvTSafe (#a prob, y)
          fun rowViol (i, mx) =
            if i >= m then mx
            else
              let
                val v = RealVector.sub (ax, i)
                val lo = RealVector.sub (#rowLower prob, i)
                val hi = RealVector.sub (#rowUpper prob, i)
                val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
                val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
              in rowViol (i + 1, Real.max (mx, Real.max (v1, v2))) end
          fun colViol (j, mx) =
            if j >= n then mx
            else
              let
                val v = RealVector.sub (x, j)
                val lo = RealVector.sub (#colLower prob, j)
                val hi = RealVector.sub (#colUpper prob, j)
                val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
                val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
              in colViol (j + 1, Real.max (mx, Real.max (v1, v2))) end
          fun dualStat (j, mx) =
            if j >= n then mx
            else
              let val err = Real.abs (RealVector.sub (aty, j) + RealVector.sub (z, j) - RealVector.sub (#c prob, j))
              in dualStat (j + 1, Real.max (mx, err)) end
          val isMax = (#sense prob = OptLp.Maximize)
          fun dualRowSum (i, acc) =
            if i >= m then acc
            else
              let
                val yi = RealVector.sub (y, i)
                val lo = RealVector.sub (#rowLower prob, i)
                val hi = RealVector.sub (#rowUpper prob, i)
                val term =
                  if isMax then
                    if yi > 1.0e~12 andalso Real.isFinite hi then yi * hi
                    else if yi < ~1.0e~12 andalso Real.isFinite lo then yi * lo
                    else 0.0
                  else
                    if yi > 1.0e~12 andalso Real.isFinite lo then yi * lo
                    else if yi < ~1.0e~12 andalso Real.isFinite hi then yi * hi
                    else 0.0
              in dualRowSum (i + 1, acc + term) end
          fun dualColSum (j, acc) =
            if j >= n then acc
            else
              let
                val zj = RealVector.sub (z, j)
                val lo = RealVector.sub (#colLower prob, j)
                val hi = RealVector.sub (#colUpper prob, j)
                val term =
                  if isMax then
                    if zj > 1.0e~12 andalso Real.isFinite hi then zj * hi
                    else if zj < ~1.0e~12 andalso Real.isFinite lo then zj * lo
                    else 0.0
                  else
                    if zj > 1.0e~12 andalso Real.isFinite lo then zj * lo
                    else if zj < ~1.0e~12 andalso Real.isFinite hi then zj * hi
                    else 0.0
              in dualColSum (j + 1, acc + term) end
          val pViol = Real.max (rowViol (0, 0.0), colViol (0, 0.0))
          val dViol = dualStat (0, 0.0)
          val pObj = realVecDot (#c prob, x) + #objOffset prob
          val dObj = dualRowSum (0, 0.0) + dualColSum (0, 0.0) + #objOffset prob
          val scale = 1.0 + Real.abs pObj
        in
          pViol <= tol * scale
          andalso dViol <= tol * (1.0 + realVecNormInf (#c prob))
          andalso Real.abs (pObj - #objVal sol) <= tol * scale
          andalso Real.abs (pObj - dObj) <= 10.0 * tol * scale
        end
      end

  (* Independent Tier 3 Farkas ray verifier for primal infeasibility *)
  fun verifyLpFarkas (prob : OptLp.problem, rayOpt : RealVector.vector option) : bool =
    case rayOpt of
      NONE => false
    | SOME y =>
        let
          val (m, n) = SparseMat.shape (#a prob)
          val ny = realVecNormInf y
        in
          if RealVector.length y <> m orelse not (Real.isFinite ny) orelse ny <= 1.0e~12 then false
          else
            let
              val aty = spmvTSafe (#a prob, y)
              val tol = 1.0e~6 * ny
              val ok = ref true
              val h = ref 0.0
              fun rLoop i =
                if i >= m orelse not (!ok) then ()
                else
                  let val yi = RealVector.sub (y, i)
                  in
                    if yi > tol then
                      let val lo = RealVector.sub (#rowLower prob, i)
                      in if Real.isFinite lo then h := !h + yi * lo else ok := false end
                    else if yi < ~tol then
                      let val hi = RealVector.sub (#rowUpper prob, i)
                      in if Real.isFinite hi then h := !h + yi * hi else ok := false end
                    else ();
                    rLoop (i + 1)
                  end
              fun cLoop j =
                if j >= n orelse not (!ok) then ()
                else
                  let val vj = RealVector.sub (aty, j)
                  in
                    if vj > tol then
                      let val hi = RealVector.sub (#colUpper prob, j)
                      in if Real.isFinite hi then h := !h - vj * hi else ok := false end
                    else if vj < ~tol then
                      let val lo = RealVector.sub (#colLower prob, j)
                      in if Real.isFinite lo then h := !h - vj * lo else ok := false end
                    else ();
                    cLoop (j + 1)
                  end
            in
              rLoop 0; cLoop 0;
              !ok andalso !h > 1.0e~6 * ny
            end
        end

  (* Independent Tier 3 recession ray verifier for primal unboundedness *)
  fun verifyLpRecession (prob : OptLp.problem, rayOpt : RealVector.vector option) : bool =
    case rayOpt of
      NONE => false
    | SOME d =>
        let
          val (m, n) = SparseMat.shape (#a prob)
          val nd = realVecNormInf d
        in
          if RealVector.length d <> n orelse not (Real.isFinite nd) orelse nd <= 1.0e~12 then false
          else
            let
              val cd = realVecDot (#c prob, d)
              val improving =
                case #sense prob of
                  OptLp.Minimize => cd < ~1.0e~6 * nd
                | OptLp.Maximize => cd > 1.0e~6 * nd
              val ad = spmvSafe (#a prob, d)
              val tol = 1.0e~5 * nd
              fun chkC j =
                if j >= n then true
                else
                  let
                    val dj = RealVector.sub (d, j)
                    val lo = RealVector.sub (#colLower prob, j)
                    val hi = RealVector.sub (#colUpper prob, j)
                  in
                    if dj > tol andalso Real.isFinite hi then false
                    else if dj < ~tol andalso Real.isFinite lo then false
                    else chkC (j + 1)
                  end
              fun chkR i =
                if i >= m then true
                else
                  let
                    val adi = RealVector.sub (ad, i)
                    val lo = RealVector.sub (#rowLower prob, i)
                    val hi = RealVector.sub (#rowUpper prob, i)
                  in
                    if adi > tol andalso Real.isFinite hi then false
                    else if adi < ~tol andalso Real.isFinite lo then false
                    else chkR (i + 1)
                  end
            in
              improving andalso chkC 0 andalso chkR 0
            end
        end

  (* Independent Tier 3 KKT verifier for PDLP LP / diagonal QP solutions *)
  fun verifyPdlpKkt (prob : OptPdlp.problem, sol : OptPdlp.solution, tol : real) : bool =
    if #status sol <> OptLp.Optimal then false
    else
      let
        val (m, n) = SparseMat.shape (#a prob)
        val x = #x sol
        val y = #y sol
        val rc = #reducedCosts sol
      in
        RealVector.length x = n andalso RealVector.length y = m andalso RealVector.length rc = n
        andalso
        let
          val ax = spmvSafe (#a prob, x)
          val aty = spmvTSafe (#a prob, y)
          fun rowV (i, mx) =
            if i >= m then mx
            else
              let
                val v = RealVector.sub (ax, i)
                val lo = RealVector.sub (#rowLower prob, i)
                val hi = RealVector.sub (#rowUpper prob, i)
                val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
                val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
              in rowV (i + 1, Real.max (mx, Real.max (v1, v2))) end
          fun colV (j, mx) =
            if j >= n then mx
            else
              let
                val v = RealVector.sub (x, j)
                val lo = RealVector.sub (#colLower prob, j)
                val hi = RealVector.sub (#colUpper prob, j)
                val v1 = if Real.isFinite lo then Real.max (0.0, lo - v) else 0.0
                val v2 = if Real.isFinite hi then Real.max (0.0, v - hi) else 0.0
              in colV (j + 1, Real.max (mx, Real.max (v1, v2))) end
          fun statV (j, mx) =
            if j >= n then mx
            else
              let
                val qxj =
                  case #q prob of
                    NONE => 0.0
                  | SOME qv => RealVector.sub (qv, j) * RealVector.sub (x, j)
                val err = Real.abs (qxj + RealVector.sub (#c prob, j)
                                    - RealVector.sub (aty, j)
                                    - RealVector.sub (rc, j))
              in statV (j + 1, Real.max (mx, err)) end
          val scale = 1.0 + Real.abs (#objVal sol) + realVecNormInf (#c prob)
        in
          Real.max (rowV (0, 0.0), colV (0, 0.0)) <= tol * scale
          andalso statV (0, 0.0) <= tol * scale
          andalso #dualityGap sol <= tol
        end
      end

  fun mkLpOpts (meth : OptLp.method, pre : bool, sc : bool) : OptLp.options = {
    method = meth,
    presolve = pre,
    scale = sc,
    crossover = true,
    tolFeas = 1.0e~8,
    tolOpt = 1.0e~8,
    tolGap = 1.0e~8,
    maxIter = 5000,
    refactorFreq = 40,
    limits = OptLimits.default
  }

  fun mkPdlpOpts (maxIt : int) : OptPdlp.options =
    let val d = OptPdlp.defaultOptions
    in {
      norm = #norm d,
      epsPrimalAbs = 1.0e~6,
      epsPrimalRel = 1.0e~6,
      epsDualAbs = 1.0e~6,
      epsDualRel = 1.0e~6,
      epsGapAbs = 1.0e~6,
      epsGapRel = 1.0e~6,
      epsPrimalInfeas = #epsPrimalInfeas d,
      epsDualInfeas = #epsDualInfeas d,
      stepRule = #stepRule d,
      restartScheme = #restartScheme d,
      ruizIters = #ruizIters d,
      usePockChambolle = #usePockChambolle d,
      pockChambolleAlpha = #pockChambolleAlpha d,
      halpernWeight = #halpernWeight d,
      maxIter = maxIt,
      maxKktPasses = maxIt * 3,
      checkInterval = #checkInterval d,
      limits = OptLimits.default
    } end

  (* Export an OptLp.problem as a Python dictionary literal for SciPy HiGHS checks *)
  fun lpProblemToPyDict (prob : OptLp.problem) : string =
    let
      val (m, n) = SparseMat.shape (#a prob)
      val csr = SparseMat.toCsr (#a prob)
      fun fmtBound x =
        if Real.isFinite x then realAscii x
        else if x > 0.0 then "None"
        else "None"
      fun fmtBoundSigned (isLo, x) =
        if Real.isFinite x then realAscii x
        else if isLo then "-float('inf')"
        else "float('inf')"
      val cList = "[" ^ String.concatWith "," (List.tabulate (n, fn j => realAscii (RealVector.sub (#c prob, j)))) ^ "]"
      val rlList = "[" ^ String.concatWith "," (List.tabulate (m, fn i => fmtBoundSigned (true, RealVector.sub (#rowLower prob, i)))) ^ "]"
      val ruList = "[" ^ String.concatWith "," (List.tabulate (m, fn i => fmtBoundSigned (false, RealVector.sub (#rowUpper prob, i)))) ^ "]"
      val clList = "[" ^ String.concatWith "," (List.tabulate (n, fn j => fmtBound (RealVector.sub (#colLower prob, j)))) ^ "]"
      val cuList = "[" ^ String.concatWith "," (List.tabulate (n, fn j => fmtBound (RealVector.sub (#colUpper prob, j)))) ^ "]"
      val rowStrs =
        List.tabulate (m, fn i =>
          let
            val es = SparseMat.rowEntries (csr, i)
            val rowArr = Array.array (n, 0.0)
            val () = List.app (fn (j, v) => Array.update (rowArr, j, v)) es
          in
            "[" ^ String.concatWith "," (List.tabulate (n, fn j => realAscii (Array.sub (rowArr, j)))) ^ "]"
          end)
      val aStr = "[" ^ String.concatWith "," rowStrs ^ "]"
      val isMax = if #sense prob = OptLp.Maximize then "True" else "False"
    in
      "{'m':" ^ Int.toString m ^ ",'n':" ^ Int.toString n
      ^ ",'max':" ^ isMax ^ ",'off':" ^ realAscii (#objOffset prob)
      ^ ",'c':" ^ cList ^ ",'A':" ^ aStr
      ^ ",'rl':" ^ rlList ^ ",'ru':" ^ ruList
      ^ ",'cl':" ^ clList ^ ",'cu':" ^ cuList ^ "}"
    end

  (* ====================================================================== *)
  (* Suite 7: p1-glop-pdlp (Glop Primal/Dual/Sifting/IPM/WarmStart/Decomp   *)
  (*          & PDLP LP/Diagonal QP vs OR-Tools GLOP/PDLP & SciPy HiGHS)    *)
  (* ====================================================================== *)

  fun buildWideSiftingLp () : OptLp.problem =
    let
      val m = 10
      val n = 120
      val cVec = RealVector.tabulate (n, fn j => ~ (Real.fromInt ((j mod 17) + 1)))
      val trips =
        List.concat (List.tabulate (n, fn j =>
          let
            val r1 = j mod m
            val r2 = (j * 3 + 1) mod m
            val w1 = Real.fromInt ((j mod 5) + 1)
            val w2 = Real.fromInt ((j mod 4) + 1)
          in
            if r1 = r2 then [(r1, j, w1)]
            else [(r1, j, w1), (r2, j, w2)]
          end))
      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = trips}
    in
      {
        sense = OptLp.Minimize,
        c = cVec,
        objOffset = 0.0,
        a = aMat,
        rowLower = RealVector.tabulate (m, fn _ => negInf),
        rowUpper = RealVector.tabulate (m, fn i => Real.fromInt (20 + i * 3)),
        colLower = RealVector.tabulate (n, fn _ => 0.0),
        colUpper = RealVector.tabulate (n, fn _ => 5.0)
      }
    end

  fun suiteP1GlopPdlp (c : ctx) : unit =
    let
      type p1_lp_case = {
        id : string,
        status : string,
        optVal : real,
        model : OptModel.t,
        prob : OptLp.problem
      }
      type p1_qp_case = {
        id : string,
        optVal : real,
        model : OptModel.t,
        prob : OptPdlp.problem
      }

      val lpRef : p1_lp_case list ref = ref []
      val qpRef : p1_qp_case list ref = ref []
      val pdlpOpts = mkPdlpOpts 25000

      (* Tier 4 + Tier 3: Load & solve all golden LP & diagonal QP fixtures *)
      val () =
        case readTsvRows "p1_glop_pdlp.tsv" of
          NONE => recordCheck (c, "p1-glop-pdlp/golden/load", false, "missing p1_glop_pdlp.tsv")
        | SOME rows =>
            List.app (fn cols =>
              case cols of
                [id, "lp", _, expSt, expValS, payload, _] =>
                  let
                    val lpTxt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                    val m = OptCodec.parseLp OptLimits.default lpTxt
                    val prob = OrToolsGlop.toOptLpProblem (OrToolsGlop.fromOptModel m)
                    val expVal = Option.getOpt (ConfHarness.parseReal expValS, 0.0)
                    val () = lpRef := {id = id, status = expSt, optVal = expVal, model = m, prob = prob} :: !lpRef

                    val sPr = OptLp.solve (mkLpOpts (OptLp.PrimalSimplex, true, true)) prob
                    val sDu = OptLp.solve (mkLpOpts (OptLp.DualSimplex, true, true)) prob
                    val sPdlp = OptPdlp.solveLp pdlpOpts prob
                  in
                    case expSt of
                      "OPTIMAL" =>
                        let
                          val sIpm = OptLp.solve (mkLpOpts (OptLp.Ipm, true, true)) prob
                          val kktPr = verifyLpKkt (prob, sPr, 1.0e~6)
                          val kktDu = verifyLpKkt (prob, sDu, 1.0e~6)
                          val tolPdlp = 1.0e~2 * (1.0 + Real.abs expVal)
                          val pdlpOk =
                            #status sPdlp = OptLp.Optimal
                            andalso realApprox (tolPdlp, #objVal sPdlp, expVal)
                            andalso verifyPdlpKkt (OrToolsPdlp.toOptPdlpProblem (OrToolsPdlp.fromOptLpProblem prob), sPdlp, 1.0e~2)
                          val ok =
                            kktPr andalso kktDu
                            andalso #status sIpm = OptLp.Optimal
                            andalso realApprox (1.0e~5 * (1.0 + Real.abs expVal), #objVal sPr, expVal)
                            andalso realApprox (1.0e~5 * (1.0 + Real.abs expVal), #objVal sDu, expVal)
                            andalso realApprox (1.0e~4 * (1.0 + Real.abs expVal), #objVal sIpm, expVal)
                            andalso pdlpOk
                        in
                          recordCheck (c, "p1-glop-pdlp/tier3-4/lp/" ^ id, ok,
                            "pr=" ^ realAscii (#objVal sPr) ^ " du=" ^ realAscii (#objVal sDu)
                            ^ " ipm=" ^ realAscii (#objVal sIpm) ^ " pdlp=" ^ realAscii (#objVal sPdlp)
                            ^ " exp=" ^ realAscii expVal)
                        end
                    | "INFEASIBLE" =>
                        let
                          val sPrNo = OptLp.solve (mkLpOpts (OptLp.PrimalSimplex, false, false)) prob
                          val sDuNo = OptLp.solve (mkLpOpts (OptLp.DualSimplex, false, false)) prob
                          val rayPr = verifyLpFarkas (prob, #infeasibleRay sPrNo)
                          val rayDu = verifyLpFarkas (prob, #infeasibleRay sDuNo)
                          val rayPdlp = verifyLpFarkas (prob, #infeasibleRay sPdlp)
                          val ok =
                            #status sPr = OptLp.Infeasible andalso #status sDu = OptLp.Infeasible
                            andalso #status sPdlp = OptLp.Infeasible
                            andalso (rayPr orelse rayDu) andalso rayPdlp
                        in
                          recordCheck (c, "p1-glop-pdlp/tier3-4/infeas-farkas/" ^ id, ok,
                            "prRay=" ^ Bool.toString rayPr ^ " duRay=" ^ Bool.toString rayDu
                            ^ " pdlpRay=" ^ Bool.toString rayPdlp)
                        end
                    | "UNBOUNDED" =>
                        let
                          val sPrNo = OptLp.solve (mkLpOpts (OptLp.PrimalSimplex, false, false)) prob
                          val rayPr = verifyLpRecession (prob, #unboundedRay sPrNo)
                          val rayPdlp = verifyLpRecession (prob, #unboundedRay sPdlp)
                          val ok =
                            #status sPr = OptLp.Unbounded
                            andalso (#status sDu = OptLp.Unbounded orelse #status sDu = OptLp.InfeasibleOrUnbounded)
                            andalso #status sPdlp = OptLp.Unbounded
                            andalso rayPr andalso rayPdlp
                        in
                          recordCheck (c, "p1-glop-pdlp/tier3-4/unbounded-ray/" ^ id, ok,
                            "prRay=" ^ Bool.toString rayPr ^ " pdlpRay=" ^ Bool.toString rayPdlp)
                        end
                    | _ => ()
                  end
              | [id, "qp", _, "OPTIMAL", expValS, payload, _] =>
                  let
                    val lpTxt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                    val m = OptCodec.parseLp OptLimits.default lpTxt
                    val qpProb = OrToolsPdlp.toOptPdlpProblem (OrToolsPdlp.fromOptModel m)
                    val expVal = Option.getOpt (ConfHarness.parseReal expValS, 0.0)
                    val () = qpRef := {id = id, optVal = expVal, model = m, prob = qpProb} :: !qpRef
                    val sPdlp = OptPdlp.solve pdlpOpts qpProb
                    val sQp = OptModel.solve m
                    val kktOk = verifyPdlpKkt (qpProb, sPdlp, 1.0e~2)
                    val ok =
                      #status sPdlp = OptLp.Optimal andalso #status sQp = OptLp.Optimal
                      andalso realApprox (1.0e~3 * (1.0 + Real.abs expVal), #objVal sPdlp, expVal)
                      andalso realApprox (1.0e~4 * (1.0 + Real.abs expVal), #objVal sQp, expVal)
                      andalso kktOk
                  in
                    recordCheck (c, "p1-glop-pdlp/tier3-4/diag-qp/" ^ id, ok,
                      "pdlp=" ^ realAscii (#objVal sPdlp) ^ " qp=" ^ realAscii (#objVal sQp)
                      ^ " exp=" ^ realAscii expVal)
                  end
              | _ => ()) rows

      val lpCases = List.rev (!lpRef)
      val qpCases = List.rev (!qpRef)

      (* Tier 3: Wide LP Sifting vs DualSimplex & PrimalSimplex *)
      val wideLp = buildWideSiftingLp ()
      val sWideSift = OptLp.solve (mkLpOpts (OptLp.Sifting, true, true)) wideLp
      val sWideDual = OptLp.solve (mkLpOpts (OptLp.DualSimplex, true, true)) wideLp
      val sWidePrim = OptLp.solve (mkLpOpts (OptLp.PrimalSimplex, true, true)) wideLp
      val () = recordCheck (c, "p1-glop-pdlp/tier3/sifting-wide-10x120",
        verifyLpKkt (wideLp, sWideSift, 1.0e~6)
        andalso #status sWideDual = OptLp.Optimal
        andalso #status sWidePrim = OptLp.Optimal
        andalso realApprox (1.0e~5, #objVal sWideSift, #objVal sWideDual)
        andalso realApprox (1.0e~5, #objVal sWideSift, #objVal sWidePrim),
        "sift=" ^ realAscii (#objVal sWideSift) ^ " dual=" ^ realAscii (#objVal sWideDual))

      (* Tier 3: Warm-start basis reuse on perturbed RHS *)
      val () =
        case List.find (fn r => #id r = "LP_ProdMix") lpCases of
          NONE => recordCheck (c, "p1-glop-pdlp/tier3/warm-start", false, "LP_ProdMix missing")
        | SOME {prob, ...} =>
            let
              val sBase = OptLp.solve (mkLpOpts (OptLp.DualSimplex, false, false)) prob
              val probPert : OptLp.problem = {
                sense = #sense prob,
                c = #c prob,
                objOffset = #objOffset prob,
                a = #a prob,
                rowLower = #rowLower prob,
                rowUpper = RealVector.fromList [110.0, 80.0, 40.0],
                colLower = #colLower prob,
                colUpper = #colUpper prob
              }
              val wb : OptLp.warm_basis = {colStatus = #colStatus sBase, rowStatus = #rowStatus sBase}
              val sWarm = OptLp.solveWarmStart (mkLpOpts (OptLp.DualSimplex, false, false)) (SOME wb) probPert
              val sCold = OptLp.solve (mkLpOpts (OptLp.DualSimplex, false, false)) probPert
            in
              recordCheck (c, "p1-glop-pdlp/tier3/warm-start",
                verifyLpKkt (probPert, sWarm, 1.0e~6)
                andalso realApprox (1.0e~6, #objVal sWarm, #objVal sCold),
                "warm=" ^ realAscii (#objVal sWarm) ^ " cold=" ^ realAscii (#objVal sCold))
            end

      (* Tier 3: Block decomposition on LP_BlockDecomp2 *)
      val () =
        case List.find (fn r => #id r = "LP_BlockDecomp2") lpCases of
          NONE => recordCheck (c, "p1-glop-pdlp/tier3/block-decompose", false, "LP_BlockDecomp2 missing")
        | SOME {prob, optVal, ...} =>
            let
              val {blocks} = OptLp.decompose prob
              val sDec = OptLp.solveDecomposed (mkLpOpts (OptLp.DualSimplex, true, true)) prob
            in
              recordCheck (c, "p1-glop-pdlp/tier3/block-decompose",
                List.length blocks = 2
                andalso verifyLpKkt (prob, sDec, 1.0e~6)
                andalso realApprox (1.0e~6, #objVal sDec, optVal),
                "blocks=" ^ Int.toString (List.length blocks) ^ " obj=" ^ realAscii (#objVal sDec))
            end

      (* Tier 1: Python OR-Tools GLOP & PDLP via binary MPModelProto wire interchange *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p1-glop-pdlp/tier1-ortools-glop-pdlp", #note (#ortoolsPy (#oracles c)))
        else
          let
            val wideModel = OrToolsGlop.toOptModel (OrToolsGlop.fromOptLpProblem wideLp)
            val allProtoCases =
              List.map (fn r => (#id r, #status r, #optVal r, #model r)) lpCases
              @ [("LP_WideSift10x120", "OPTIMAL", #objVal sWideSift, wideModel)]
            val pbFiles =
              List.map (fn (id, st, ov, m) =>
                (id, st, ov, writePbFile (c, "p1_" ^ id ^ ".pb", OptProto.encodeMpModel m))) allProtoCases
            val pyLines = [
              "from ortools.linear_solver import pywraplp, linear_solver_pb2",
              "def solve_pb(path, solver_name):",
              "  with open(path, 'rb') as f: raw = f.read()",
              "  proto = linear_solver_pb2.MPModelProto()",
              "  proto.ParseFromString(raw)",
              "  s = pywraplp.Solver.CreateSolver(solver_name)",
              "  err = s.LoadModelFromProto(proto)",
              "  if err: return 'LOAD_ERR|' + str(err)",
              "  st = s.Solve()",
              "  if solver_name == 'GLOP' and st == pywraplp.Solver.INFEASIBLE:",
              "    s2 = pywraplp.Solver.CreateSolver('GLOP')",
              "    s2.SetSolverSpecificParametersAsString('use_preprocessing: false')",
              "    s2.LoadModelFromProto(proto)",
              "    st2 = s2.Solve()",
              "    if st2 == pywraplp.Solver.UNBOUNDED: st = st2",
              "  if st == pywraplp.Solver.OPTIMAL: return f'OPTIMAL|{s.Objective().Value():.12g}'",
              "  if st == pywraplp.Solver.INFEASIBLE: return 'INFEASIBLE|0'",
              "  if st == pywraplp.Solver.UNBOUNDED: return 'UNBOUNDED|0'",
              "  return 'OTHER|0'"
            ] @ List.concat (List.map (fn (id, _, _, path) => [
              "print('GLOP_" ^ id ^ "|' + solve_pb(" ^ pyQuoteStr path ^ ", 'GLOP'))",
              "print('PDLP_" ^ id ^ "|' + solve_pb(" ^ pyQuoteStr path ^ ", 'PDLP'))"
            ]) pbFiles)
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p1_glop_pdlp_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p1-glop-pdlp/tier1-ortools-exec", false, msg)
            else
              List.app (fn (id, expSt, expVal, _) =>
                let
                  val gRaw = Option.getOpt (findKv (kvs, "GLOP_" ^ id), "MISSING|0")
                  val pRaw = Option.getOpt (findKv (kvs, "PDLP_" ^ id), "MISSING|0")
                  fun checkRes (isPdlp, raw) =
                    case splitOn (#"|", raw) of
                      [st, valS] =>
                        if expSt = "OPTIMAL" then
                          let
                            val tol = (if isPdlp then 1.0e~2 else 1.0e~5) * (1.0 + Real.abs expVal)
                          in
                            st = "OPTIMAL"
                            andalso (case ConfHarness.parseReal valS of
                                       SOME v => realApprox (tol, v, expVal)
                                     | NONE => false)
                          end
                        else if expSt = "INFEASIBLE" then st = "INFEASIBLE"
                        else if isPdlp then (st = "UNBOUNDED" orelse st = "INFEASIBLE" orelse st = "OTHER")
                        else st = "UNBOUNDED"
                    | _ => false
                in
                  recordCheck (c, "p1-glop-pdlp/tier1-ortools-glop/" ^ id,
                    checkRes (false, gRaw), "glop=" ^ gRaw ^ " exp=" ^ expSt ^ "|" ^ realAscii expVal);
                  recordCheck (c, "p1-glop-pdlp/tier1-ortools-pdlp/" ^ id,
                    checkRes (true, pRaw), "pdlp=" ^ pRaw ^ " exp=" ^ expSt ^ "|" ^ realAscii expVal)
                end) pbFiles
          end

      (* Tier 2: SciPy HiGHS independent LP & SLSQP diagonal QP verification *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) orelse not (#hasScipy (#oracles c)) then
          recordSkippedOracle (c, "p1-glop-pdlp/tier2-scipy", #note (#pythonSci (#oracles c)))
        else
          let
            val pyLines = [
              "import math, numpy as np",
              "from scipy.optimize import linprog, minimize",
              "def solve_lp_highs(d):",
              "  sign = -1.0 if d['max'] else 1.0",
              "  c = [sign * x for x in d['c']]",
              "  A_ub, b_ub, A_eq, b_eq = [], [], [], []",
              "  for i in range(d['m']):",
              "    row, rl, ru = d['A'][i], d['rl'][i], d['ru'][i]",
              "    if math.isfinite(rl) and math.isfinite(ru) and abs(rl - ru) <= 1e-12:",
              "      A_eq.append(row); b_eq.append(rl)",
              "    else:",
              "      if math.isfinite(ru): A_ub.append(row); b_ub.append(ru)",
              "      if math.isfinite(rl): A_ub.append([-v for v in row]); b_ub.append(-rl)",
              "  bnds = [(d['cl'][j], d['cu'][j]) for j in range(d['n'])]",
              "  r = linprog(c, A_ub=A_ub or None, b_ub=b_ub or None, A_eq=A_eq or None, b_eq=b_eq or None, bounds=bnds, method='highs')",
              "  if r.status == 0: return f'OPTIMAL|{(sign * r.fun + d[\"off\"]):.12g}'",
              "  if r.status == 2: return 'INFEASIBLE|0'",
              "  if r.status == 3: return 'UNBOUNDED|0'",
              "  return f'OTHER|{r.status}'"
            ] @ List.map (fn r =>
              "print('SP_LP_" ^ #id r ^ "|' + solve_lp_highs(" ^ lpProblemToPyDict (#prob r) ^ "))") lpCases
            @ [
              "# Diagonal QPs cross-checked with SciPy SLSQP",
              "r1 = minimize(lambda x: 0.5*(2*x[0]**2 + 4*x[1]**2 + 2*x[2]**2) - 4*x[0] - 6*x[1] - 2*x[2],",
              "  [1.0, 1.0, 0.5], bounds=[(0, None)]*3,",
              "  constraints=[{'type':'ineq','fun':lambda x: 3.0 - (x[0]+x[1]+x[2])}, {'type':'ineq','fun':lambda x: x[0]+2*x[1]-2.0}],",
              "  method='SLSQP', options={'ftol':1e-12})",
              "print(f'SP_QP_QP_DiagConvex|{r1.fun:.12g}')",
              "r2 = minimize(lambda x: 0.5*(2*x[0]**2 + 6*x[1]**2) - 5*x[0] - 9*x[1],",
              "  [1.0, 1.0], bounds=[(0, 2.0), (0, 2.0)],",
              "  constraints=[{'type':'ineq','fun':lambda x: 3.0 - (x[0]+x[1])}],",
              "  method='SLSQP', options={'ftol':1e-12})",
              "print(f'SP_QP_QP_DiagBoxMax|{-r2.fun:.12g}')"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p1_glop_pdlp_sp", pyLines)
          in
            if not okRun then
              recordCheck (c, "p1-glop-pdlp/tier2-scipy-exec", false, msg)
            else
              (List.app (fn {id, status, optVal, ...} =>
                 let
                   val raw = Option.getOpt (findKv (kvs, "SP_LP_" ^ id), "MISSING|0")
                   val ok =
                     case splitOn (#"|", raw) of
                       [st, valS] =>
                         if status = "OPTIMAL" then
                           st = "OPTIMAL"
                           andalso (case ConfHarness.parseReal valS of
                                      SOME v => realApprox (1.0e~5 * (1.0 + Real.abs optVal), v, optVal)
                                    | NONE => false)
                         else st = status
                     | _ => false
                 in
                   recordCheck (c, "p1-glop-pdlp/tier2-scipy/" ^ id, ok,
                     "scipy=" ^ raw ^ " rune=" ^ status ^ "|" ^ realAscii optVal)
                 end) lpCases;
               List.app (fn {id, optVal, ...} =>
                 let
                   val raw = Option.getOpt (findKv (kvs, "SP_QP_" ^ id), "")
                   val ok =
                     case ConfHarness.parseReal raw of
                       SOME v => realApprox (1.0e~4, v, optVal)
                     | NONE => false
                 in
                   recordCheck (c, "p1-glop-pdlp/tier2-scipy/" ^ id, ok,
                     "scipy=" ^ raw ^ " rune=" ^ realAscii optVal)
                 end) qpCases)
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 8: p1-proto-compat (OptProto MPModelProto/Request/Solution/Params*)
  (*          wire interop, .lp/.sol codecs, OrToolsGlop & OrToolsPdlp)     *)
  (* ====================================================================== *)

  fun suiteP1ProtoCompat (c : ctx) : unit =
    let
      (* Build canonical LP via OrToolsGlop immutable handle facade *)
      val g0 = OrToolsGlop.setMaximization true (OrToolsGlop.withName ("prod_compat", OrToolsGlop.empty ()))
      val (x0, g1) = OrToolsGlop.addVariable {name = "x0", lower = 0.0, upper = posInf} g0
      val (x1, g2) = OrToolsGlop.addVariable {name = "x1", lower = 0.0, upper = posInf} g1
      val (r0, g3) = OrToolsGlop.addConstraint {name = "r0", lower = negInf, upper = 100.0} g2
      val (r1, g4) = OrToolsGlop.addConstraint {name = "r1", lower = negInf, upper = 80.0} g3
      val (r2, g5) = OrToolsGlop.addConstraint {name = "r2", lower = negInf, upper = 40.0} g4
      val g6 =
        OrToolsGlop.setObjectiveOffset 5.0
        (OrToolsGlop.setObjectiveCoefficient {col = x1, coeff = 2.0}
        (OrToolsGlop.setObjectiveCoefficient {col = x0, coeff = 3.0}
        (OrToolsGlop.setCoefficient {row = r2, col = x0, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = r1, col = x1, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = r1, col = x0, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = r0, col = x1, coeff = 1.0}
        (OrToolsGlop.setCoefficient {row = r0, col = x0, coeff = 2.0} g5)))))))
      val gSol = OrToolsGlop.solve g6
      val () = recordCheck (c, "p1-proto-compat/tier3/ortools-glop-facade",
        #status gSol = OptLp.Optimal andalso realApprox (1.0e~6, #objVal gSol, 185.0)
        andalso OrToolsGlop.numVariables g6 = 2 andalso OrToolsGlop.numConstraints g6 = 3,
        "obj=" ^ realAscii (#objVal gSol))

      (* .lp and .sol codec round-trips *)
      val lpText = OrToolsGlop.toLpString g6
      val gFromLp = OrToolsGlop.fromLpString OptLimits.default lpText
      val sFromLp = OrToolsGlop.solve gFromLp
      val solTxt = OptCodec.formatSol {objVal = SOME (#objVal gSol),
        values = [("x0", RealVector.sub (#x gSol, 0)), ("x1", RealVector.sub (#x gSol, 1))]}
      val solParsed = OptCodec.parseSol OptLimits.default solTxt
      val () = recordCheck (c, "p1-proto-compat/tier3/lp-sol-roundtrip",
        #status sFromLp = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sFromLp, 185.0)
        andalso (case #objVal solParsed of SOME v => realApprox (1.0e~6, v, 185.0) | NONE => false)
        andalso List.length (#values solParsed) = 2,
        ".lp & .sol round-trip exact")

      (* Build canonical diagonal QP via OrToolsPdlp immutable facade *)
      val q0 = OrToolsPdlp.withName ("qp_compat", OrToolsPdlp.empty ())
      val (qx0, q1) = OrToolsPdlp.addVariable {name = "x0", lower = 0.0, upper = posInf} q0
      val (qx1, q2) = OrToolsPdlp.addVariable {name = "x1", lower = 0.0, upper = posInf} q1
      val (qx2, q3) = OrToolsPdlp.addVariable {name = "x2", lower = 0.0, upper = posInf} q2
      val (qr0, q4) = OrToolsPdlp.addConstraint {name = "c0", lower = negInf, upper = 3.0} q3
      val (qr1, q5) = OrToolsPdlp.addConstraint {name = "c1", lower = 2.0, upper = posInf} q4
      val q6 =
        OrToolsPdlp.setObjectiveDiagonalQuad {col = qx2, coeff = 2.0}
        (OrToolsPdlp.setObjectiveDiagonalQuad {col = qx1, coeff = 4.0}
        (OrToolsPdlp.setObjectiveDiagonalQuad {col = qx0, coeff = 2.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = qx2, coeff = ~2.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = qx1, coeff = ~6.0}
        (OrToolsPdlp.setObjectiveCoefficient {col = qx0, coeff = ~4.0}
        (OrToolsPdlp.setCoefficient {row = qr1, col = qx1, coeff = 2.0}
        (OrToolsPdlp.setCoefficient {row = qr1, col = qx0, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = qr0, col = qx2, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = qr0, col = qx1, coeff = 1.0}
        (OrToolsPdlp.setCoefficient {row = qr0, col = qx0, coeff = 1.0} q5))))))))))
      val qSol = OrToolsPdlp.primalDualHybridGradient (mkPdlpOpts 20000) q6
      val () = recordCheck (c, "p1-proto-compat/tier3/ortools-pdlp-facade",
        #status qSol = OptLp.Optimal andalso realApprox (1.0e~3, #objVal qSol, ~8.6),
        "qp obj=" ^ realAscii (#objVal qSol))

      (* OptProto wire round-trips (MPModelProto, MPModelRequest, MPSolutionResponse, Glop/PDLP params) *)
      val mpLpBytes = OrToolsGlop.toMpModelProto g6
      val mpQpBytes = OrToolsPdlp.toMpModelProto q6
      val gFromPb = OrToolsGlop.fromMpModelProto OptLimits.default mpLpBytes
      val qFromPb = OrToolsPdlp.fromMpModelProto OptLimits.default mpQpBytes
      val reqBytes = OptProto.encodeMpModelRequest {
        model = OrToolsGlop.toOptModel g6,
        solverType = OptProto.SolverPdlp,
        timeLimitSec = SOME 15.0,
        enableOutput = false,
        solverSpecificParams = ""
      }
      val reqDec = OptProto.decodeMpModelRequest OptLimits.default reqBytes
      val solBytes = OrToolsGlop.encodeSolution gSol
      val solDec = OrToolsGlop.decodeSolution OptLimits.default solBytes
      val glopParamBytes = OrToolsGlop.encodeParams OptLp.defaultOptions
      val glopParamDec = OrToolsGlop.decodeParams OptLimits.default glopParamBytes
      val pdlpParamBytes = OrToolsPdlp.encodeParams OptPdlp.defaultOptions
      val pdlpParamDec = OrToolsPdlp.decodeParams OptLimits.default pdlpParamBytes
      val () = recordCheck (c, "p1-proto-compat/tier3/proto-wire-roundtrips",
        realApprox (1.0e~6, #objVal (OrToolsGlop.solve gFromPb), 185.0)
        andalso realApprox (1.0e~3, #objVal (OrToolsPdlp.primalDualHybridGradient (mkPdlpOpts 20000) qFromPb), ~8.6)
        andalso #solverType reqDec = OptProto.SolverPdlp
        andalso #status solDec = OptLp.Optimal andalso realApprox (1.0e~6, #objVal solDec, 185.0)
        andalso #maxIter glopParamDec = #maxIter OptLp.defaultOptions
        andalso #ruizIters pdlpParamDec = #ruizIters OptPdlp.defaultOptions,
        "MPModelProto/Request/Solution/GlopParams/PdlpParams round-trips exact")

      (* Tier 1: Direct binary Protobuf deserialization in Google OR-Tools Python *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p1-proto-compat/tier1-ortools-pb-wire", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pLp = writePbFile (c, "p1c_lp.pb", mpLpBytes)
            val pQp = writePbFile (c, "p1c_qp.pb", mpQpBytes)
            val pReq = writePbFile (c, "p1c_req.pb", reqBytes)
            val pSol = writePbFile (c, "p1c_sol.pb", solBytes)
            val pGlop = writePbFile (c, "p1c_glop.pb", glopParamBytes)
            val pPdlp = writePbFile (c, "p1c_pdlp.pb", pdlpParamBytes)
            val pyLines = [
              "from ortools.linear_solver import pywraplp, linear_solver_pb2",
              "from ortools.glop import parameters_pb2 as glop_pb2",
              "from ortools.pdlp import solvers_pb2 as pdlp_pb2",
              "def rd(p):",
              "  with open(p, 'rb') as f: return f.read()",
              "m_lp = linear_solver_pb2.MPModelProto(); m_lp.ParseFromString(rd(" ^ pyQuoteStr pLp ^ "))",
              "s = pywraplp.Solver.CreateSolver('GLOP'); err = s.LoadModelFromProto(m_lp); st = s.Solve()",
              "print(f'PB_LP|{err}|{st == pywraplp.Solver.OPTIMAL}|{s.Objective().Value():.12g}')",
              "m_qp = linear_solver_pb2.MPModelProto(); m_qp.ParseFromString(rd(" ^ pyQuoteStr pQp ^ "))",
              "print(f'PB_QP|{len(m_qp.variable)}|{len(m_qp.constraint)}|{len(m_qp.quadratic_objective.qvar1_index)}')",
              "req = linear_solver_pb2.MPModelRequest(); req.ParseFromString(rd(" ^ pyQuoteStr pReq ^ "))",
              "print(f'PB_REQ|{req.solver_type}|{req.solver_time_limit_seconds:.6g}|{len(req.model.variable)}')",
              "sol = linear_solver_pb2.MPSolutionResponse(); sol.ParseFromString(rd(" ^ pyQuoteStr pSol ^ "))",
              "print(f'PB_SOL|{sol.status}|{sol.objective_value:.12g}|{len(sol.variable_value)}')",
              "gp = glop_pb2.GlopParameters(); gp.ParseFromString(rd(" ^ pyQuoteStr pGlop ^ "))",
              "print('PB_GLOP|ok')",
              "pp = pdlp_pb2.PrimalDualHybridGradientParams(); pp.ParseFromString(rd(" ^ pyQuoteStr pPdlp ^ "))",
              "print(f'PB_PDLP|{pp.l_inf_ruiz_iterations}')"
            ]
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p1_proto_wire_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p1-proto-compat/tier1-ortools-exec", false, msg)
            else
              let
                val lpOk =
                  case splitOn (#"|", Option.getOpt (findKv (kvs, "PB_LP"), "")) of
                    ["", "True", valS] =>
                      (case ConfHarness.parseReal valS of SOME v => realApprox (1.0e~5, v, 185.0) | NONE => false)
                  | _ => false
                val reqOk =
                  case splitOn (#"|", Option.getOpt (findKv (kvs, "PB_REQ"), "")) of
                    ["8", tlS, "2"] =>
                      (case ConfHarness.parseReal tlS of SOME v => realApprox (1.0e~6, v, 15.0) | NONE => false)
                  | _ => false
                val solOk =
                  case splitOn (#"|", Option.getOpt (findKv (kvs, "PB_SOL"), "")) of
                    ["0", valS, "2"] =>
                      (case ConfHarness.parseReal valS of SOME v => realApprox (1.0e~5, v, 185.0) | NONE => false)
                  | _ => false
              in
                recordCheck (c, "p1-proto-compat/tier1-ortools/mp-model-lp-solve", lpOk,
                  "got=" ^ Option.getOpt (findKv (kvs, "PB_LP"), "NONE"));
                recordCheck (c, "p1-proto-compat/tier1-ortools/mp-model-qp-parse",
                  findKv (kvs, "PB_QP") = SOME "3|2|3",
                  "got=" ^ Option.getOpt (findKv (kvs, "PB_QP"), "NONE"));
                recordCheck (c, "p1-proto-compat/tier1-ortools/mp-model-request", reqOk,
                  "got=" ^ Option.getOpt (findKv (kvs, "PB_REQ"), "NONE"));
                recordCheck (c, "p1-proto-compat/tier1-ortools/mp-solution-response", solOk,
                  "got=" ^ Option.getOpt (findKv (kvs, "PB_SOL"), "NONE"));
                recordCheck (c, "p1-proto-compat/tier1-ortools/glop-pdlp-params",
                  findKv (kvs, "PB_GLOP") = SOME "ok" andalso findKv (kvs, "PB_PDLP") = SOME "10",
                  "glop=" ^ Option.getOpt (findKv (kvs, "PB_GLOP"), "NONE")
                  ^ " pdlp=" ^ Option.getOpt (findKv (kvs, "PB_PDLP"), "NONE"))
              end
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 9: p2-cpsat-core (CpModel, CpPresolve, CpSolver LCG/LP-Cuts/Sym, *)
  (*          Direct Binary CpModelProto Wire Cross-Solve vs OR-Tools & Z3) *)
  (* ====================================================================== *)

  val cpFullOpts : CpSolver.options = {
    presolve = true,
    symmetry = true,
    probing = true,
    useLp = true,
    useCuts = true,
    maxCutRounds = 4,
    searchBranching = CpSolver.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w42,
    limits = CpSatLimits.strict
  }

  val cpNoPreOpts : CpSolver.options = {
    presolve = false,
    symmetry = false,
    probing = false,
    useLp = false,
    useCuts = false,
    maxCutRounds = 0,
    searchBranching = CpSolver.AutomaticSearch,
    enumerateAllSolutions = false,
    maxSolutions = NONE,
    fillTightenedDomains = false,
    randomSeed = 0w42,
    limits = CpSatLimits.strict
  }

  fun buildP2Models () : (string * string * real * bool * CpModel.t) list =
    let
      (* 1. P2_BoolXorAmoReif: Boolean, XOR, AMO, EO, domain holes, half-reification -> max = 8 *)
      val m1 =
        let
          val m0 = CpModel.withName ("p2_bool_reif", CpModel.empty ())
          val (b0, mA) = CpModel.addBoolVar "b0" m0
          val (b1, mB) = CpModel.addBoolVar "b1" mA
          val (b2, mC) = CpModel.addBoolVar "b2" mB
          val (b3, mD) = CpModel.addBoolVar "b3" mC
          val (x, mE) = CpModel.addVar {name = "x", domain = FdDomain.fromList [ii 1, ii 2, ii 5, ii 6]} mD
          val (_, mF) = CpModel.addBoolXor [b0, b1, b2] mE
          val (_, mG) = CpModel.addExactlyOne [b0, b1, CpModel.notLit b3] mF
          val (_, mH) = CpModel.addAtMostOne [b2, b3] mG
          val (_, mI) = CpModel.addConstraintWith {
            name = "reif_hi", enforcementLiterals = [b3],
            kind = CpModel.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = geDom 5}
          } mH
          val (_, mJ) = CpModel.addConstraintWith {
            name = "reif_lo", enforcementLiterals = [CpModel.notLit b3],
            kind = CpModel.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = leDom 2}
          } mI
        in CpModel.maximize ([(z1, x), (z2, b3)], 0.0) mJ end

      (* 2. P2_IntProdMin: x * y = 12, x,y in [-6, 6], min x + y -> -8 *)
      val m2 =
        let
          val m0 = CpModel.withName ("p2_int_prod", CpModel.empty ())
          val (x, mA) = CpModel.addIntVar {name = "x", min = ii ~6, max = ii 6} m0
          val (y, mB) = CpModel.addIntVar {name = "y", min = ii ~6, max = ii 6} mA
          val (c12, mC) = CpModel.addConstant (ii 12) mB
          val (_, mD) = CpModel.addIntProd {
            target = CpModel.varExpr c12,
            exprs = Vector.fromList [CpModel.varExpr x, CpModel.varExpr y]
          } mC
        in CpModel.minimize ([(z1, x), (z1, y)], 0.0) mD end

      (* 3. P2_IntDivMod: a in [-11,-3], b=3, q=trunc(a/b), r=rem(a,b), r=-2, max q+a -> -6 *)
      val m3 =
        let
          val m0 = CpModel.withName ("p2_int_divmod", CpModel.empty ())
          val (a, mA) = CpModel.addIntVar {name = "a", min = ii ~11, max = ii ~3} m0
          val (b, mB) = CpModel.addConstant (ii 3) mA
          val (q, mC) = CpModel.addIntVar {name = "q", min = ii ~4, max = ii ~1} mB
          val (r, mD) = CpModel.addIntVar {name = "r", min = ii ~2, max = ii ~2} mC
          val (_, mE) = CpModel.addIntDiv {
            target = CpModel.varExpr q,
            exprs = Vector.fromList [CpModel.varExpr a, CpModel.varExpr b]
          } mD
          val (_, mF) = CpModel.addIntMod {
            target = CpModel.varExpr r,
            exprs = Vector.fromList [CpModel.varExpr a, CpModel.varExpr b]
          } mE
        in CpModel.maximize ([(z1, q), (z1, a)], 0.0) mF end

      (* 4. P2_LinMaxObj: t = max(2x - 1, 10 - x, y + 2), x,y in [0..10], min t + y -> 7 *)
      val m4 =
        let
          val m0 = CpModel.withName ("p2_lin_max", CpModel.empty ())
          val (x, mA) = CpModel.addIntVar {name = "x", min = z0, max = ii 10} m0
          val (y, mB) = CpModel.addIntVar {name = "y", min = z0, max = ii 10} mA
          val (t, mC) = CpModel.addIntVar {name = "t", min = ii ~5, max = ii 25} mB
          val (_, mD) = CpModel.addLinMax {
            target = CpModel.varExpr t,
            exprs = Vector.fromList [
              CpModel.affineExpr (z2, x, ii ~1),
              CpModel.affineExpr (ii ~1, x, ii 10),
              CpModel.affineExpr (z1, y, z2)
            ]
          } mC
        in CpModel.minimize ([(z1, t), (z1, y)], 0.0) mD end

      (* 5. P2_FloatObj: FloatObjective max 1.5 x + 2.25 y - 0.5 s.t. 2x + 3y <= 14 -> 10.0 *)
      val m5 =
        let
          val m0 = CpModel.withName ("p2_float_obj", CpModel.empty ())
          val (x, mA) = CpModel.addIntVar {name = "x", min = z0, max = ii 6} m0
          val (y, mB) = CpModel.addIntVar {name = "y", min = z0, max = ii 6} mA
          val (_, mC) = CpModel.addLinear {vars = [x, y], coeffs = [z2, ii 3], domain = leDom 14} mB
        in
          CpModel.setFloatObjective {
            vars = Vector.fromList [x, y],
            coeffs = Vector.fromList [1.5, 2.25],
            offset = ~0.5,
            maximize = true
          } mC
        end

      (* 6. P2_KnapCuts: Integer knapsack exercising LP + MIR/CG/Cover cuts -> max 41 *)
      val m6 =
        let
          val m0 = CpModel.withName ("p2_knap_cuts", CpModel.empty ())
          val (x0, mA) = CpModel.addBoolVar "x0" m0
          val (x1, mB) = CpModel.addBoolVar "x1" mA
          val (x2, mC) = CpModel.addBoolVar "x2" mB
          val (x3, mD) = CpModel.addBoolVar "x3" mC
          val (x4, mE) = CpModel.addBoolVar "x4" mD
          val (_, mF) = CpModel.addLinear {
            vars = [x0, x1, x2, x3, x4],
            coeffs = [ii 3, ii 4, ii 6, ii 5, ii 2],
            domain = leDom 11
          } mE
        in CpModel.maximize ([(ii 10, x0), (ii 14, x1), (ii 21, x2), (ii 18, x3), (ii 9, x4)], 0.0) mF end

      (* 7. P2_SymColorUnsat: Boolean one-hot K4 3-coloring with nauty vertex+color symmetry -> INFEASIBLE *)
      val m7 =
        let
          val m0 = CpModel.withName ("p2_sym_k4", CpModel.empty ())
          fun mkB (i, m) =
            if i >= 12 then m
            else let val (_, m') = CpModel.addBoolVar ("k4c_" ^ Int.toString i) m in mkB (i + 1, m') end
          val m1 = mkB (0, m0)
          fun cv (v, col) = v * 3 + col
          val m2 =
            List.foldl (fn (v, m) =>
              #2 (CpModel.addExactlyOne [cv (v, 0), cv (v, 1), cv (v, 2)] m)) m1 [0, 1, 2, 3]
          val edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]
        in
          List.foldl (fn ((u, v), m) =>
            List.foldl (fn (col, mA) => #2 (CpModel.addAtMostOne [cv (u, col), cv (v, col)] mA)) m [0, 1, 2])
            m2 edges
        end

      (* 8. P2_GcdUnsat: 4x + 6y = 5 -> Diophantine GCD INFEASIBLE *)
      val m8 =
        let
          val m0 = CpModel.withName ("p2_gcd_unsat", CpModel.empty ())
          val (x, mA) = CpModel.addIntVar {name = "x", min = z0, max = ii 10} m0
          val (y, mB) = CpModel.addIntVar {name = "y", min = z0, max = ii 10} mA
          val (_, mC) = CpModel.addLinear {vars = [x, y], coeffs = [ii 4, ii 6], domain = eqDom 5} mB
        in mC end
    in
      [
        ("P2_BoolXorAmoReif", "OPTIMAL", 8.0, false, m1),
        ("P2_IntProdMin", "OPTIMAL", ~8.0, false, m2),
        ("P2_IntDivMod", "OPTIMAL", ~6.0, false, m3),
        ("P2_LinMaxObj", "OPTIMAL", 7.0, false, m4),
        ("P2_FloatObj", "OPTIMAL", 10.0, true, m5),
        ("P2_KnapCuts", "OPTIMAL", 41.0, false, m6),
        ("P2_SymColorUnsat", "INFEASIBLE", 0.0, false, m7),
        ("P2_GcdUnsat", "INFEASIBLE", 0.0, false, m8)
      ]
    end

  fun suiteP2CpsatCore (c : ctx) : unit =
    let
      val goldenRows =
        case readTsvRows "p2_p3_cpsat_bop_fzn.tsv" of
          NONE => (recordCheck (c, "p2-cpsat-core/golden/load", false, "missing p2_p3_cpsat_bop_fzn.tsv"); [])
        | SOME rows =>
            List.mapPartial (fn cols =>
              case cols of
                [id, "p2", _, st, optS, _, _, _] => SOME (id, st, Option.getOpt (ConfHarness.parseReal optS, 0.0))
              | _ => NONE) rows

      val models = buildP2Models ()

      (* Tier 3 + Tier 4: CpModelChecker, Presolve ON vs OFF, Symmetry detection, CpSatProto round-trip *)
      val () =
        List.app (fn (id, expSt, expVal, _, m) =>
          let
            val goldenMatch =
              case List.find (fn (gid, _, _) => gid = id) goldenRows of
                SOME (_, gSt, gVal) => gSt = expSt andalso realApprox (1.0e~6, gVal, expVal)
              | NONE => false
            val valOk = CpModelChecker.validateModel m = NONE
            val rOn = CpSolver.solve cpFullOpts m
            val rOff = CpSolver.solve cpNoPreOpts m
            val stOn = cpStatusTag (#status rOn)
            val stOff = cpStatusTag (#status rOff)
            val chkOk =
              if expSt = "OPTIMAL" then
                stOn = "OPTIMAL" andalso stOff = "OPTIMAL"
                andalso realApprox (1.0e~6, #objectiveValue rOn, expVal)
                andalso realApprox (1.0e~6, #objectiveValue rOff, expVal)
                andalso CpModelChecker.checkSolution (m, #solution rOn) = NONE
                andalso CpModelChecker.checkSolution (m, #solution rOff) = NONE
              else
                stOn = "INFEASIBLE" andalso stOff = "INFEASIBLE"

            (* CpSatProto binary encode/decode round-trip *)
            val pbBytes = CpSatProto.encodeModel m
            val mRt = CpSatProto.decodeModel CpSatLimits.strict pbBytes
            val rRt = CpSolver.solve cpFullOpts mRt
            val respRt = CpSatProto.decodeResponse CpSatLimits.strict (CpSatProto.encodeResponse rOn)
            val protoOk =
              cpStatusTag (#status rRt) = expSt
              andalso (expSt <> "OPTIMAL" orelse realApprox (1.0e~6, #objectiveValue rRt, expVal))
              andalso #status respRt = #status rOn
          in
            recordCheck (c, "p2-cpsat-core/tier3-4/" ^ id,
              goldenMatch andalso valOk andalso chkOk andalso protoOk,
              "on=" ^ stOn ^ "(" ^ realAscii (#objectiveValue rOn) ^ ") off=" ^ stOff
              ^ " proto=" ^ Bool.toString protoOk)
          end) models

      (* Nauty symmetry detection check on K4 3-coloring *)
      val () =
        case List.find (fn (id, _, _, _, _) => id = "P2_SymColorUnsat") models of
          NONE => ()
        | SOME (_, _, _, _, mSym) =>
            let val sym = CpPresolve.detectSymmetry CpSatLimits.strict mSym
            in
              recordCheck (c, "p2-cpsat-core/tier3/nauty-symmetry-k4",
                Vector.length (#permutations sym) > 0,
                "generators=" ^ Int.toString (Vector.length (#permutations sym)))
            end

      (* Tier 1: DIRECT BINARY CpModelProto WIRE INTEROP with Google C++ CP-SAT! *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p2-cpsat-core/tier1-ortools-pb-wire", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pbEntries =
              List.map (fn (id, expSt, expVal, isFloat, m) =>
                (id, expSt, expVal, isFloat, writePbFile (c, "p2_" ^ id ^ ".pb", CpSatProto.encodeModel m))) models
            val pyLines = pyCpCompatLines @ [
              "from ortools.sat import cp_model_pb2",
              "from google.protobuf import text_format as _pb_tf",
              "def solve_cp_pb(path, is_float):",
              "  with open(path, 'rb') as f: raw = f.read()",
              "  proto = cp_model_pb2.CpModelProto()",
              "  proto.ParseFromString(raw)",
              "  m = cp_model.CpModel()",
              "  if hasattr(m.proto, 'CopyFrom'): m.proto.CopyFrom(proto)",
              "  else: m.proto.parse_text_format(_pb_tf.MessageToString(proto))",
              "  s = cp_model.CpSolver()",
              "  st = cp_call(s, 'solve', 'Solve', m)",
              "  if st == cp_model.OPTIMAL:",
              "    ov = getattr(s, 'objective_value', None)",
              "    v = float(ov) if (ov is not None and not callable(ov)) else float(s.ObjectiveValue())",
              "    return f'OPTIMAL|{v:.12g}' if is_float else f'OPTIMAL|{int(round(v))}'",
              "  if st == cp_model.INFEASIBLE: return 'INFEASIBLE|0'",
              "  if st == cp_model.MODEL_INVALID: return 'MODEL_INVALID|' + str(s.response_proto.solution_info)",
              "  return f'OTHER|{st}'"
            ] @ List.map (fn (id, _, _, isFloat, path) =>
              "print('P2PB_" ^ id ^ "|' + solve_cp_pb(" ^ pyQuoteStr path ^ ", "
              ^ (if isFloat then "True" else "False") ^ "))") pbEntries
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p2_cpsat_pb_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p2-cpsat-core/tier1-ortools-exec", false, msg)
            else
              List.app (fn (id, expSt, expVal, _, _) =>
                let
                  val raw = Option.getOpt (findKv (kvs, "P2PB_" ^ id), "MISSING|0")
                  val ok =
                    case splitOn (#"|", raw) of
                      [st, valS] =>
                        if expSt = "OPTIMAL" then
                          st = "OPTIMAL"
                          andalso (case ConfHarness.parseReal valS of
                                     SOME v => realApprox (1.0e~6, v, expVal)
                                   | NONE => false)
                        else st = expSt
                    | _ => false
                in
                  recordCheck (c, "p2-cpsat-core/tier1-ortools-pb/" ^ id, ok,
                    "ortools=" ^ raw ^ " rune=" ^ expSt ^ "|" ^ realAscii expVal)
                end) pbEntries
          end

      (* Tier 2: Independent Z3 SMT-LIB2 integer/nonlinear/modular cross-checks *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p2-cpsat-core/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            fun chkZ3Opt (lbl, want, lines) =
              let val (rc, out, err) = runZ3Smt2 (c, "z3p2_" ^ lbl, lines)
              in
                recordCheck (c, "p2-cpsat-core/tier2-z3/" ^ lbl,
                  rc = 0 andalso firstLine out = "sat" andalso parseZ3ObjValue out = SOME (ii want),
                  "z3=" ^ firstLine (out ^ " " ^ err))
              end
            val () = chkZ3Opt ("int-prod-min", ~8, [
              "(declare-const x Int) (declare-const y Int) (declare-const obj Int)",
              "(assert (and (<= (- 6) x) (<= x 6) (<= (- 6) y) (<= y 6)))",
              "(assert (= (* x y) 12)) (assert (= obj (+ x y)))",
              "(minimize obj) (check-sat) (get-value (obj))"
            ])
            val () = chkZ3Opt ("int-div-mod", ~6, [
              "(declare-const a Int) (declare-const q Int) (declare-const r Int) (declare-const obj Int)",
              "(assert (and (<= (- 11) a) (<= a (- 3)) (<= (- 4) q) (<= q (- 1)) (= r (- 2))))",
              "(assert (= a (+ (* 3 q) r))) (assert (= obj (+ q a)))",
              "(maximize obj) (check-sat) (get-value (obj))"
            ])
            val () = chkZ3Opt ("lin-max-obj", 7, [
              "(declare-const x Int) (declare-const y Int) (declare-const t Int) (declare-const obj Int)",
              "(assert (and (<= 0 x) (<= x 10) (<= 0 y) (<= y 10)))",
              "(assert (and (>= t (- (* 2 x) 1)) (>= t (- 10 x)) (>= t (+ y 2))))",
              "(assert (or (= t (- (* 2 x) 1)) (= t (- 10 x)) (= t (+ y 2))))",
              "(assert (= obj (+ t y))) (minimize obj) (check-sat) (get-value (obj))"
            ])
            val () = chkZ3Opt ("knap-cuts", 41, [
              "(declare-const x0 Int) (declare-const x1 Int) (declare-const x2 Int) (declare-const x3 Int) (declare-const x4 Int)",
              "(declare-const obj Int)",
              "(assert (and (<= 0 x0) (<= x0 1) (<= 0 x1) (<= x1 1) (<= 0 x2) (<= x2 1) (<= 0 x3) (<= x3 1) (<= 0 x4) (<= x4 1)))",
              "(assert (<= (+ (* 3 x0) (* 4 x1) (* 6 x2) (* 5 x3) (* 2 x4)) 11))",
              "(assert (= obj (+ (* 10 x0) (* 14 x1) (* 21 x2) (* 18 x3) (* 9 x4))))",
              "(maximize obj) (check-sat) (get-value (obj))"
            ])
            val (rcG, outG, errG) = runZ3Smt2 (c, "z3p2_gcd", [
              "(declare-const x Int) (declare-const y Int)",
              "(assert (and (<= 0 x) (<= x 10) (<= 0 y) (<= y 10) (= (+ (* 4 x) (* 6 y)) 5)))",
              "(check-sat)"
            ])
          in
            recordCheck (c, "p2-cpsat-core/tier2-z3/gcd-unsat",
              rcG = 0 andalso firstLine outG = "unsat",
              "z3=" ^ firstLine (outG ^ " " ^ errG))
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 10: p3-cpsat-globals-bop-fzn (Globals, Scheduling, Portfolio,    *)
  (*           BOP 0-1 MIP, FlatZinc 2.0 vs OR-Tools CP-SAT/BOP, Z3, SciPy) *)
  (* ====================================================================== *)

  fun buildP3Models () : {
        directProto : (string * string * real * int * CpModel.t) list,
        inverseModel : CpModel.t,
        bopKnap : Bop.problem,
        bopNeg : Bop.problem,
        bopUnsat : Bop.problem
      } =
    let
      fun addNVars (0, _, _, _, acc, m) = (Vector.fromList (List.rev acc), m)
        | addNVars (k, pfx, lo, hi, acc, m) =
            let val (v, m') = CpModel.addIntVar {name = pfx ^ Int.toString k, min = ii lo, max = ii hi} m
            in addNVars (k - 1, pfx, lo, hi, v :: acc, m') end

      (* 1. P3_AllDiffSudoku4 *)
      val mSudoku =
        let
          val (cells, m1) = addNVars (16, "s", 1, 4, [], CpModel.withName ("p3_sudoku4", CpModel.empty ()))
          fun cell (r, col) = Vector.sub (cells, r * 4 + col)
          fun addAD (vs, m) =
            #2 (CpModel.addConstraintWith {
              name = "", enforcementLiterals = [],
              kind = CpModel.AllDiff (Vector.fromList (List.map CpModel.varExpr vs))
            } m)
          val m2 = List.foldl (fn (r, m) => addAD ([cell (r, 0), cell (r, 1), cell (r, 2), cell (r, 3)], m)) m1 [0, 1, 2, 3]
          val m3 = List.foldl (fn (col, m) => addAD ([cell (0, col), cell (1, col), cell (2, col), cell (3, col)], m)) m2 [0, 1, 2, 3]
          val m4 = List.foldl (fn ((br, bc), m) =>
            addAD ([cell (br, bc), cell (br, bc + 1), cell (br + 1, bc), cell (br + 1, bc + 1)], m))
            m3 [(0, 0), (0, 2), (2, 0), (2, 2)]
          val clues = [((0, 0), 1), ((0, 3), 4), ((1, 2), 1), ((2, 1), 1), ((3, 0), 4), ((3, 3), 1)]
        in
          List.foldl (fn (((r, col), v), m) => CpModel.setVarDomain (cell (r, col), eqDom v) m) m4 clues
        end

      (* 2. P3_ElementAffine: tgt=13 = [2a+1, 3a, a+10, 4a-2][idx] -> unique idx=2, a=3 *)
      val mElem =
        let
          val m0 = CpModel.withName ("p3_elem", CpModel.empty ())
          val (idx, m1) = CpModel.addIntVar {name = "idx", min = z0, max = ii 3} m0
          val (a, m2) = CpModel.addIntVar {name = "a", min = z1, max = ii 5} m1
          val (tgt, m3) = CpModel.addIntVar {name = "tgt", min = ii 13, max = ii 13} m2
          val (_, m4) = CpModel.addConstraintWith {
            name = "elem", enforcementLiterals = [],
            kind = CpModel.Element {
              index = CpModel.varExpr idx,
              target = CpModel.varExpr tgt,
              exprs = Vector.fromList [
                CpModel.affineExpr (z2, a, z1),
                CpModel.termExpr (ii 3, a),
                CpModel.affineExpr (z1, a, ii 10),
                CpModel.affineExpr (ii 4, a, ii ~2)
              ]
            }
          } m3
        in CpModel.minimize ([(z1, idx)], 0.0) m4 end

      (* 3. P3_TablePosNeg: positive + negated table -> max x+y+z = 9 *)
      val mTable =
        let
          val m0 = CpModel.withName ("p3_table", CpModel.empty ())
          val (x, m1) = CpModel.addIntVar {name = "x", min = z0, max = ii 4} m0
          val (y, m2) = CpModel.addIntVar {name = "y", min = z0, max = ii 4} m1
          val (z, m3) = CpModel.addIntVar {name = "z", min = z0, max = ii 4} m2
          val es = Vector.fromList [CpModel.varExpr x, CpModel.varExpr y, CpModel.varExpr z]
          val (_, m4) = CpModel.addConstraintWith {
            name = "pos", enforcementLiterals = [],
            kind = CpModel.Table {
              exprs = es,
              values = Vector.fromList (List.map ii [0,1,4, 1,3,2, 2,3,4, 3,4,3, 4,4,4]),
              negated = false
            }
          } m3
          val (_, m5) = CpModel.addConstraintWith {
            name = "neg", enforcementLiterals = [],
            kind = CpModel.Table {
              exprs = es,
              values = Vector.fromList (List.map ii [3,4,3, 4,4,4]),
              negated = true
            }
          } m4
        in CpModel.maximize ([(z1, x), (z1, y), (z1, z)], 0.0) m5 end

      (* 4. P3_AutomatonShift6: 6 binary days, no 000 -> min shifts = 2 *)
      val mAuto =
        let
          val (ds, m1) = addNVars (6, "d", 0, 1, [], CpModel.withName ("p3_auto6", CpModel.empty ()))
          val dList = Vector.foldr op:: [] ds
          val (_, m2) = CpModel.addConstraintWith {
            name = "dfa_no000", enforcementLiterals = [],
            kind = CpModel.Automaton {
              startingState = z0,
              finalStates = Vector.fromList [z0, z1, z2],
              transitionTail = Vector.fromList [z0, z0, z1, z1, z2],
              transitionHead = Vector.fromList [z0, z1, z0, z2, z0],
              transitionLabel = Vector.fromList [z1, z0, z1, z0, z1],
              exprs = Vector.map CpModel.varExpr ds
            }
          } m1
        in CpModel.minimize (List.map (fn v => (z1, v)) dList, 0.0) m2 end

      (* 5. P3_InverseChan: 4-var Inverse channeling -> min d3 + 10*v2 = 3 *)
      val mInv =
        let
          val m0 = CpModel.withName ("p3_inv", CpModel.empty ())
          val (d0, m1) = CpModel.addIntVar {name = "d0", min = z2, max = z2} m0
          val (d1, m2) = CpModel.addIntVar {name = "d1", min = z0, max = ii 3} m1
          val (d2, m3) = CpModel.addIntVar {name = "d2", min = z0, max = ii 3} m2
          val (d3, m4) = CpModel.addIntVar {name = "d3", min = z1, max = ii 3} m3
          val (v0, m5) = CpModel.addIntVar {name = "v0", min = z0, max = ii 3} m4
          val (v1, m6) = CpModel.addIntVar {name = "v1", min = z0, max = z2} m5
          val (v2, m7) = CpModel.addIntVar {name = "v2", min = z0, max = ii 3} m6
          val (v3, m8) = CpModel.addIntVar {name = "v3", min = z0, max = ii 3} m7
          val (_, m9) = CpModel.addConstraintWith {
            name = "inv", enforcementLiterals = [],
            kind = CpModel.Inverse {
              direct = Vector.fromList (List.map CpModel.varExpr [d0, d1, d2, d3]),
              inverse = Vector.fromList (List.map CpModel.varExpr [v0, v1, v2, v3])
            }
          } m8
        in CpModel.minimize ([(z1, d3), (ii 10, v2)], 0.0) m9 end

      (* 6. P3_CircuitAtsp5: 5-node ATSP -> exact opt = 20 *)
      val mCirc =
        let
          val mat = Vector.fromList (List.map Vector.fromList [
            [ 0,  2, 15, 20, 18],
            [19,  0,  3, 14, 16],
            [17, 15,  0,  4, 12],
            [16, 18, 13,  0,  5],
            [ 6, 14, 19, 11,  0]
          ])
          fun addArcs (u, v, m, ts, hs, ls, obj) =
            if u >= 5 then (m, List.rev ts, List.rev hs, List.rev ls, obj)
            else if v >= 5 then addArcs (u + 1, 0, m, ts, hs, ls, obj)
            else if u = v then addArcs (u, v + 1, m, ts, hs, ls, obj)
            else
              let
                val (av, m') = CpModel.addBoolVar ("c_" ^ Int.toString u ^ "_" ^ Int.toString v) m
                val w = Vector.sub (Vector.sub (mat, u), v)
              in addArcs (u, v + 1, m', u :: ts, v :: hs, av :: ls, (ii w, av) :: obj) end
          val (m1, ts, hs, ls, obj) = addArcs (0, 0, CpModel.withName ("p3_atsp5", CpModel.empty ()), [], [], [], [])
          val (_, m2) = CpModel.addConstraintWith {
            name = "atsp", enforcementLiterals = [],
            kind = CpModel.Circuit {tails = Vector.fromList ts, heads = Vector.fromList hs, literals = Vector.fromList ls}
          } m1
        in CpModel.minimize (obj, 0.0) m2 end

      (* 7. P3_RoutesCvrp4: 2-veh 4-cust CVRP -> exact opt = 18 (empty dimensions in Routes proto for v9.15 wire parity) *)
      val mRoutes =
        let
          val mat = Vector.fromList (List.map Vector.fromList [
            [ 0,  2,  4,  3,  5],
            [ 2,  0,  2, 10, 10],
            [ 4,  2,  0, 10, 10],
            [ 3, 10, 10,  0,  2],
            [ 5, 10, 10,  2,  0]
          ])
          val dems = Vector.fromList [0, 4, 5, 4, 5]
          val m0 = CpModel.withName ("p3_routes4", CpModel.empty ())
          val (ld0, m1) = CpModel.addIntVar {name = "ld0", min = z0, max = z0} m0
          val (ld1, m2) = CpModel.addIntVar {name = "ld1", min = z0, max = ii 10} m1
          val (ld2, m3) = CpModel.addIntVar {name = "ld2", min = z0, max = ii 10} m2
          val (ld3, m4) = CpModel.addIntVar {name = "ld3", min = z0, max = ii 10} m3
          val (ld4, m5) = CpModel.addIntVar {name = "ld4", min = z0, max = ii 10} m4
          val lds = Vector.fromList [ld0, ld1, ld2, ld3, ld4]
          fun addArcs (u, v, m, ts, hs, ls, obj) =
            if u >= 5 then (m, List.rev ts, List.rev hs, List.rev ls, obj)
            else if v >= 5 then addArcs (u + 1, 0, m, ts, hs, ls, obj)
            else if u = v then addArcs (u, v + 1, m, ts, hs, ls, obj)
            else
              let
                val (av, mA) = CpModel.addBoolVar ("r_" ^ Int.toString u ^ "_" ^ Int.toString v) m
                val mB =
                  if v >= 1 then
                    #2 (CpModel.addConstraintWith {
                      name = "", enforcementLiterals = [av],
                      kind = CpModel.Linear {
                        vars = Vector.fromList [Vector.sub (lds, v), Vector.sub (lds, u)],
                        coeffs = Vector.fromList [z1, ii ~1],
                        domain = geDom (Vector.sub (dems, v))
                      }
                    } mA)
                  else mA
                val w = Vector.sub (Vector.sub (mat, u), v)
              in addArcs (u, v + 1, mB, u :: ts, v :: hs, av :: ls, (ii w, av) :: obj) end
          val (m6, ts, hs, ls, obj) = addArcs (0, 0, m5, [], [], [], [])
          val (_, m7) = CpModel.addConstraintWith {
            name = "cvrp", enforcementLiterals = [],
            kind = CpModel.Routes {
              tails = Vector.fromList ts, heads = Vector.fromList hs,
              literals = Vector.fromList ls, dimensions = Vector.fromList []
            }
          } m6
        in CpModel.minimize (obj, 0.0) m7 end

      (* 8. P3_ReservoirInv: 4 distinct-time events [+2,+2,-2,-2] in [0,3] -> min maxT = 3 *)
      val mRes =
        let
          val m0 = CpModel.withName ("p3_res4", CpModel.empty ())
          val (ts, m1) = addNVars (4, "t", 0, 4, [], m0)
          val (maxT, m2) = CpModel.addIntVar {name = "maxT", min = z0, max = ii 4} m1
          val tEs = Vector.map CpModel.varExpr ts
          val (_, m3) = CpModel.addConstraintWith {
            name = "ad", enforcementLiterals = [], kind = CpModel.AllDiff tEs
          } m2
          val m4 = Vector.foldl (fn (tv, m) =>
            #2 (CpModel.addLinear {vars = [tv, maxT], coeffs = [z1, ii ~1], domain = leDom 0} m)) m3 ts
          val (_, m5) = CpModel.addConstraintWith {
            name = "res", enforcementLiterals = [],
            kind = CpModel.Reservoir {
              minLevel = z0, maxLevel = ii 3,
              timeExprs = tEs,
              levelChanges = Vector.fromList (List.map (CpModel.constExpr o ii) [2, 2, ~2, ~2]),
              activeLiterals = Vector.fromList []
            }
          } m4
        in CpModel.minimize ([(z1, maxT)], 0.0) m5 end

      (* 9. P3_NoOverlapJssp3x3: classic OR-Tools 3x3 JSSP -> exact makespan = 11 *)
      val mJssp =
        let
          val jobs = [
            [(0, 3), (1, 2), (2, 2)],
            [(0, 2), (2, 1), (1, 4)],
            [(1, 4), (2, 3)]
          ]
          val m0 = CpModel.withName ("p3_jssp3x3", CpModel.empty ())
          val (mk, m1) = CpModel.addIntVar {name = "mk", min = z0, max = ii 25} m0
          val machIvs = Array.array (3, [] : CpModel.interval_id list)
          fun buildJob (ji, ops, m) =
            let
              fun step (ti, prevEndOpt, [], curM) =
                    (case prevEndOpt of
                       NONE => curM
                     | SOME pe => #2 (CpModel.addLinear {vars = [pe, mk], coeffs = [z1, ii ~1], domain = leDom 0} curM))
                | step (ti, prevEndOpt, (mach, dur) :: rest, curM) =
                    let
                      val tag = "j" ^ Int.toString ji ^ "_" ^ Int.toString ti
                      val (sv, mA) = CpModel.addIntVar {name = "s_" ^ tag, min = z0, max = ii (25 - dur)} curM
                      val (ev, mB) = CpModel.addIntVar {name = "e_" ^ tag, min = ii dur, max = ii 25} mA
                      val (iv, mC) = CpModel.addInterval {
                        name = "iv_" ^ tag, enforcementLiterals = [],
                        start = CpModel.varExpr sv, size = CpModel.constExpr (ii dur), endExpr = CpModel.varExpr ev
                      } mB
                      val () = Array.update (machIvs, mach, iv :: Array.sub (machIvs, mach))
                      val mD =
                        case prevEndOpt of
                          NONE => mC
                        | SOME pe => #2 (CpModel.addLinear {vars = [pe, sv], coeffs = [z1, ii ~1], domain = leDom 0} mC)
                    in step (ti + 1, SOME ev, rest, mD) end
            in step (0, NONE, ops, m) end
          val (_, m2) = List.foldl (fn (ops, (ji, m)) => (ji + 1, buildJob (ji, ops, m))) (0, m1) jobs
          val m3 = List.foldl (fn (mi, m) =>
            #2 (CpModel.addConstraintWith {
              name = "m" ^ Int.toString mi, enforcementLiterals = [],
              kind = CpModel.NoOverlap (Vector.fromList (List.rev (Array.sub (machIvs, mi))))
            } m)) m2 [0, 1, 2]
        in CpModel.minimize ([(z1, mk)], 0.0) m3 end

      (* 10. P3_OptInterval: 4 optional jobs on 1 machine -> max profit = 20 *)
      val mOptIv =
        let
          val specs = [(3, 0, 5, 6), (4, 2, 8, 9), (3, 4, 9, 7), (2, 7, 10, 5)]
          val m0 = CpModel.withName ("p3_optiv", CpModel.empty ())
          fun go (_, [], m, ivs, obj) = (m, List.rev ivs, obj)
            | go (i, (dur, r, d, prof) :: rest, m, ivs, obj) =
                let
                  val (sv, mA) = CpModel.addIntVar {name = "os" ^ Int.toString i, min = ii r, max = ii (d - dur)} m
                  val (ev, mB) = CpModel.addIntVar {name = "oe" ^ Int.toString i, min = ii (r + dur), max = ii d} mA
                  val (bv, mC) = CpModel.addBoolVar ("ob" ^ Int.toString i) mB
                  val (iv, mD) = CpModel.addInterval {
                    name = "oiv" ^ Int.toString i, enforcementLiterals = [bv],
                    start = CpModel.varExpr sv, size = CpModel.constExpr (ii dur), endExpr = CpModel.varExpr ev
                  } mC
                in go (i + 1, rest, mD, iv :: ivs, (ii prof, bv) :: obj) end
          val (m1, ivs, obj) = go (0, specs, m0, [], [])
          val (_, m2) = CpModel.addConstraintWith {
            name = "noov_opt", enforcementLiterals = [],
            kind = CpModel.NoOverlap (Vector.fromList ivs)
          } m1
        in CpModel.maximize (obj, 0.0) m2 end

      (* 11. P3_NoOverlap2DPack: 4 boxes (2,2),(2,1),(1,2),(1,1) in height 3 -> min width = 3 *)
      val m2D =
        let
          val dims = [(2, 2), (2, 1), (1, 2), (1, 1)]
          val m0 = CpModel.withName ("p3_no2d", CpModel.empty ())
          val (wV, m1) = CpModel.addIntVar {name = "W", min = z2, max = ii 6} m0
          fun go (_, [], m, xis, yis) = (m, List.rev xis, List.rev yis)
            | go (i, (dx, dy) :: rest, m, xis, yis) =
                let
                  val (xv, mA) = CpModel.addIntVar {name = "x" ^ Int.toString i, min = z0, max = ii (6 - dx)} m
                  val (xev, mB) = CpModel.addIntVar {name = "xe" ^ Int.toString i, min = ii dx, max = ii 6} mA
                  val (yv, mC) = CpModel.addIntVar {name = "y" ^ Int.toString i, min = z0, max = ii (3 - dy)} mB
                  val (yev, mD) = CpModel.addIntVar {name = "ye" ^ Int.toString i, min = ii dy, max = ii 3} mC
                  val (xiv, mE) = CpModel.addInterval {
                    name = "xi" ^ Int.toString i, enforcementLiterals = [],
                    start = CpModel.varExpr xv, size = CpModel.constExpr (ii dx), endExpr = CpModel.varExpr xev
                  } mD
                  val (yiv, mF) = CpModel.addInterval {
                    name = "yi" ^ Int.toString i, enforcementLiterals = [],
                    start = CpModel.varExpr yv, size = CpModel.constExpr (ii dy), endExpr = CpModel.varExpr yev
                  } mE
                  val (_, mG) = CpModel.addLinear {vars = [xev, wV], coeffs = [z1, ii ~1], domain = leDom 0} mF
                in go (i + 1, rest, mG, xiv :: xis, yiv :: yis) end
          val (m2, xis, yis) = go (0, dims, m1, [], [])
          val (_, m3) = CpModel.addConstraintWith {
            name = "no2d", enforcementLiterals = [],
            kind = CpModel.NoOverlap2D {xIntervals = Vector.fromList xis, yIntervals = Vector.fromList yis}
          } m2
        in CpModel.minimize ([(z1, wV)], 0.0) m3 end

      (* 12. P3_CumulativeRcpsp: 4 tasks d=[2,3,2,4], h=[2,2,3,1], cap=4 -> min makespan = 6 *)
      val mCumul =
        let
          val tasks = [(2, 2), (3, 2), (2, 3), (4, 1)]
          val m0 = CpModel.withName ("p3_cumul4", CpModel.empty ())
          val (mk, m1) = CpModel.addIntVar {name = "mk", min = z0, max = ii 12} m0
          fun go (_, [], m, ivs, dems) = (m, List.rev ivs, List.rev dems)
            | go (i, (d, h) :: rest, m, ivs, dems) =
                let
                  val (sv, mA) = CpModel.addIntVar {name = "cs" ^ Int.toString i, min = z0, max = ii (12 - d)} m
                  val (ev, mB) = CpModel.addIntVar {name = "ce" ^ Int.toString i, min = ii d, max = ii 12} mA
                  val (iv, mC) = CpModel.addInterval {
                    name = "civ" ^ Int.toString i, enforcementLiterals = [],
                    start = CpModel.varExpr sv, size = CpModel.constExpr (ii d), endExpr = CpModel.varExpr ev
                  } mB
                  val (_, mD) = CpModel.addLinear {vars = [ev, mk], coeffs = [z1, ii ~1], domain = leDom 0} mC
                in go (i + 1, rest, mD, iv :: ivs, CpModel.constExpr (ii h) :: dems) end
          val (m2, ivs, dems) = go (0, tasks, m1, [], [])
          val (_, m3) = CpModel.addConstraintWith {
            name = "cumul", enforcementLiterals = [],
            kind = CpModel.Cumulative {
              capacity = CpModel.constExpr (ii 4),
              intervals = Vector.fromList ivs,
              demands = Vector.fromList dems
            }
          } m2
        in CpModel.minimize ([(z1, mk)], 0.0) m3 end

      (* 13. P3_EnumCount: 3 binary vars minus 3 forbidden tuples -> 5 solutions *)
      val mEnum =
        let
          val m0 = CpModel.withName ("p3_enum5", CpModel.empty ())
          val (b0, m1) = CpModel.addBoolVar "b0" m0
          val (b1, m2) = CpModel.addBoolVar "b1" m1
          val (b2, m3) = CpModel.addBoolVar "b2" m2
          val (_, m4) = CpModel.addConstraintWith {
            name = "forb", enforcementLiterals = [],
            kind = CpModel.Table {
              exprs = Vector.fromList [CpModel.varExpr b0, CpModel.varExpr b1, CpModel.varExpr b2],
              values = Vector.fromList (List.map ii [0,0,0, 1,1,1, 0,1,0]),
              negated = true
            }
          } m3
        in m4 end

      (* 14. P3_AssumpCore: 4 assumptions where {a0, a1, a2} cause UNSAT *)
      val mAssump =
        let
          val m0 = CpModel.withName ("p3_assump", CpModel.empty ())
          val (a0, m1) = CpModel.addBoolVar "a0" m0
          val (a1, m2) = CpModel.addBoolVar "a1" m1
          val (a2, m3) = CpModel.addBoolVar "a2" m2
          val (a3, m4) = CpModel.addBoolVar "a3" m3
          val (x, m5) = CpModel.addIntVar {name = "x", min = z0, max = ii 3} m4
          val (y, m6) = CpModel.addIntVar {name = "y", min = z0, max = ii 3} m5
          val (_, m7) = CpModel.addConstraintWith {
            name = "c0", enforcementLiterals = [a0],
            kind = CpModel.Linear {vars = Vector.fromList [x], coeffs = Vector.fromList [z1], domain = geDom 2}
          } m6
          val (_, m8) = CpModel.addConstraintWith {
            name = "c1", enforcementLiterals = [a1],
            kind = CpModel.Linear {vars = Vector.fromList [y], coeffs = Vector.fromList [z1], domain = geDom 2}
          } m7
          val (_, m9) = CpModel.addConstraintWith {
            name = "c2", enforcementLiterals = [a2],
            kind = CpModel.Linear {vars = Vector.fromList [x, y], coeffs = Vector.fromList [z1, z1], domain = leDom 2}
          } m8
        in CpModel.setAssumptions [a0, a1, a2, a3] m9 end

      (* BOP 0-1 MIP instances *)
      val bopKnap : Bop.problem = {
        name = "bop_knap6",
        numVars = 6,
        varNames = Vector.fromList ["x0", "x1", "x2", "x3", "x4", "x5"],
        constraints = [{
          name = "cap",
          literals = Vector.fromList (List.tabulate (6, Bop.posLit)),
          coefficients = Vector.fromList (List.map ii [11, 15, 20, 35, 10, 33]),
          lowerBound = NONE,
          upperBound = SOME (ii 47)
        }],
        objective = SOME {
          literals = Vector.fromList (List.tabulate (6, Bop.posLit)),
          coefficients = Vector.fromList (List.map ii [~10, ~13, ~18, ~31, ~7, ~15]),
          offset = 0.0,
          scalingFactor = ~1.0
        },
        assignment = NONE,
        originalNumVars = SOME 6
      }

      val bopNeg : Bop.problem = {
        name = "bop_neg_lits",
        numVars = 3,
        varNames = Vector.fromList ["a", "b", "c"],
        constraints = [
          {name = "eq2",
           literals = Vector.fromList [Bop.negLit 0, Bop.posLit 1, Bop.negLit 2],
           coefficients = Vector.fromList [z1, z1, z1],
           lowerBound = SOME z2, upperBound = SOME z2},
          {name = "ge1",
           literals = Vector.fromList [Bop.posLit 0, Bop.posLit 2],
           coefficients = Vector.fromList [z1, z1],
           lowerBound = SOME z1, upperBound = NONE}
        ],
        objective = SOME {
          literals = Vector.fromList [Bop.posLit 0, Bop.negLit 1, Bop.posLit 2],
          coefficients = Vector.fromList [ii 3, z2, ii 5],
          offset = 1.0,
          scalingFactor = 2.0
        },
        assignment = NONE,
        originalNumVars = NONE
      }

      val bopUnsat : Bop.problem = {
        name = "bop_unsat",
        numVars = 2,
        varNames = Vector.fromList ["u", "v"],
        constraints = [
          {name = "ge2", literals = Vector.fromList [Bop.posLit 0, Bop.posLit 1],
           coefficients = Vector.fromList [z1, z1], lowerBound = SOME z2, upperBound = NONE},
          {name = "le1", literals = Vector.fromList [Bop.posLit 0, Bop.posLit 1],
           coefficients = Vector.fromList [z1, z1], lowerBound = NONE, upperBound = SOME z1}
        ],
        objective = NONE,
        assignment = NONE,
        originalNumVars = NONE
      }
    in
      {
        directProto = [
          ("P3_AllDiffSudoku4", "OPTIMAL", 0.0, 0, mSudoku),
          ("P3_ElementAffine", "OPTIMAL", 2.0, 0, mElem),
          ("P3_TablePosNeg", "OPTIMAL", 9.0, 0, mTable),
          ("P3_AutomatonShift6", "OPTIMAL", 2.0, 0, mAuto),
          ("P3_CircuitAtsp5", "OPTIMAL", 20.0, 0, mCirc),
          ("P3_RoutesCvrp4", "OPTIMAL", 18.0, 0, mRoutes),
          ("P3_ReservoirInv", "OPTIMAL", 3.0, 0, mRes),
          ("P3_NoOverlapJssp3x3", "OPTIMAL", 11.0, 0, mJssp),
          ("P3_OptInterval", "OPTIMAL", 20.0, 0, mOptIv),
          ("P3_NoOverlap2DPack", "OPTIMAL", 3.0, 0, m2D),
          ("P3_CumulativeRcpsp", "OPTIMAL", 6.0, 0, mCumul),
          ("P3_EnumCount", "OPTIMAL", 0.0, 5, mEnum),
          ("P3_AssumpCore", "INFEASIBLE", 0.0, 0, mAssump)
        ],
        inverseModel = mInv,
        bopKnap = bopKnap,
        bopNeg = bopNeg,
        bopUnsat = bopUnsat
      }
    end

  fun suiteP3CpsatGlobalsBopFzn (c : ctx) : unit =
    let
      val {directProto, inverseModel, bopKnap, bopNeg, bopUnsat} = buildP3Models ()
      val p3Rows =
        case readTsvRows "p2_p3_cpsat_bop_fzn.tsv" of
          NONE => (recordCheck (c, "p3-cpsat-globals-bop-fzn/golden/load", false, "missing p2_p3_cpsat_bop_fzn.tsv"); [])
        | SOME rows => List.filter (fn cols => case cols of (_ :: "p3" :: _) => true | _ => false) rows

      (* 1. Tier 3 + Tier 4: CP-SAT Globals, Scheduling, Enumeration, Assumptions, Portfolio *)
      val () =
        List.app (fn (id, expSt, expVal, expCnt, m) =>
          let
            val valOk = CpModelChecker.validateModel m = NONE
          in
            if expCnt > 0 then
              let
                val cnt = ref 0
                val allValid = ref true
                val r = CpSolver.enumerateAllSolutions cpNoPreOpts (fn sol =>
                  (cnt := !cnt + 1;
                   if CpModelChecker.checkSolution (m, sol) <> NONE then allValid := false else ();
                   CpSolver.Continue)) m
              in
                recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/enum/" ^ id,
                  valOk andalso #status r = CpSolver.Optimal andalso !cnt = expCnt andalso !allValid,
                  "count=" ^ Int.toString (!cnt) ^ " exp=" ^ Int.toString expCnt)
              end
            else if id = "P3_AssumpCore" then
              let
                val r = CpSolver.solve cpFullOpts m
                val core = #sufficientAssumptions r
                val coreList = Vector.foldr op:: [] core
                val coreCheckM = CpModel.setAssumptions coreList m
                val coreUnsat = #status (CpSolver.solve cpFullOpts coreCheckM) = CpSolver.Infeasible
              in
                recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/assump/" ^ id,
                  valOk andalso #status r = CpSolver.Infeasible
                  andalso Vector.length core > 0 andalso Vector.length core <= 4 andalso coreUnsat,
                  "coreLen=" ^ Int.toString (Vector.length core))
              end
            else
              let
                val r = CpSolver.solve cpFullOpts m
                val ok =
                  valOk andalso cpStatusTag (#status r) = expSt
                  andalso (expSt <> "OPTIMAL"
                           orelse (realApprox (1.0e~6, #objectiveValue r, expVal)
                                   andalso CpModelChecker.checkSolution (m, #solution r) = NONE))
              in
                recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/global/" ^ id, ok,
                  "st=" ^ cpStatusTag (#status r) ^ " obj=" ^ realAscii (#objectiveValue r)
                  ^ " exp=" ^ realAscii expVal)
              end
          end) directProto

      (* Inverse model Tier 3 + CpSatProto round-trip *)
      val () =
        let
          val rInv = CpSolver.solve cpFullOpts inverseModel
          val mInvRt = CpSatProto.decodeModel CpSatLimits.strict (CpSatProto.encodeModel inverseModel)
          val rInvRt = CpSolver.solve cpFullOpts mInvRt
        in
          recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/global/P3_InverseChan",
            #status rInv = CpSolver.Optimal andalso realApprox (1.0e~6, #objectiveValue rInv, 3.0)
            andalso CpModelChecker.checkSolution (inverseModel, #solution rInv) = NONE
            andalso #status rInvRt = CpSolver.Optimal andalso realApprox (1.0e~6, #objectiveValue rInvRt, 3.0),
            "inv obj=" ^ realAscii (#objectiveValue rInv))
        end

      (* Deterministic PortfolioSearch repeatability on JSSP 3x3 *)
      val () =
        case List.find (fn (id, _, _, _, _) => id = "P3_NoOverlapJssp3x3") directProto of
          NONE => ()
        | SOME (_, _, _, _, mJssp) =>
            let
              val pOpts : CpSolver.options = {
                presolve = true, symmetry = true, probing = true, useLp = true, useCuts = true,
                maxCutRounds = 4, searchBranching = CpSolver.PortfolioSearch,
                enumerateAllSolutions = false, maxSolutions = NONE, fillTightenedDomains = false,
                randomSeed = 0w999, limits = CpSatLimits.strict
              }
              val p1 = CpSolver.solvePortfolio pOpts CpSolver.defaultPortfolioOptions mJssp
              val p2 = CpSolver.solvePortfolio pOpts CpSolver.defaultPortfolioOptions mJssp
            in
              recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3/portfolio-deterministic",
                #status p1 = CpSolver.Optimal andalso #status p2 = CpSolver.Optimal
                andalso realApprox (1.0e~6, #objectiveValue p1, 11.0)
                andalso #solution p1 = #solution p2
                andalso CpModelChecker.checkSolution (mJssp, #solution p1) = NONE,
                "JSSP3x3 portfolio deterministic makespan=11")
            end

      (* 2. Tier 3 + Tier 4: BOP 0-1 MIP + BooleanProblem Proto round-trip *)
      val bopOpts : Bop.options = {
        maxConflicts = 2000, maxIterations = 500, useSat = true, useLp = true,
        useLocalSearch = true, useLns = true, useComplete = true,
        randomSeed = 0w42, limits = CpSatLimits.strict
      }
      val () =
        let
          val sK = Bop.solve bopOpts bopKnap
          val sN = Bop.solve bopOpts bopNeg
          val sU = Bop.solve bopOpts bopUnsat
          val decK = CpSatProto.decodeBooleanProblem CpSatLimits.strict (CpSatProto.encodeBooleanProblem bopKnap)
          val sDecK = Bop.solve bopOpts decK
        in
          recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/bop/P3_BopKnap6",
            #status sK = Bop.Optimal andalso realApprox (1.0e~6, #objectiveValue sK, 41.0)
            andalso Bop.checkSolution (bopKnap, #assignment sK) = NONE
            andalso #status sDecK = Bop.Optimal andalso realApprox (1.0e~6, #objectiveValue sDecK, 41.0),
            "obj=" ^ realAscii (#objectiveValue sK));
          recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/bop/P3_BopNegLits",
            #status sN = Bop.Optimal andalso realApprox (1.0e~6, #objectiveValue sN, 8.0)
            andalso Bop.checkSolution (bopNeg, #assignment sN) = NONE,
            "obj=" ^ realAscii (#objectiveValue sN));
          recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/bop/P3_BopUnsat",
            #status sU = Bop.Infeasible, "INFEASIBLE")
        end

      (* 3. Tier 3 + Tier 4: FlatZinc 2.0 & OR-Tools mznlib Golden Suite *)
      val () =
        List.app (fn cols =>
          case cols of
            [id, "p3", "flatzinc", expSt, expValS, _, payload, _] =>
              let
                val fznTxt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                val fMdl = FlatZinc.parse CpSatLimits.strict fznTxt
                val fSol = FlatZinc.solve cpFullOpts fMdl
                val expVal = Option.getOpt (ConfHarness.parseReal expValS, 0.0)
                val fmt = FlatZinc.formatSolution (fMdl, fSol)
                val ok =
                  if expSt = "INFEASIBLE" then
                    #status fSol = CpSolver.Infeasible andalso hasSubstr (fmt, "=====UNSATISFIABLE=====")
                  else
                    #status fSol = CpSolver.Optimal
                    andalso FlatZinc.checkSolution (fMdl, #values fSol) = NONE
                    andalso hasSubstr (fmt, "----------")
                    andalso (case #objectiveValue fSol of
                               NONE => true
                             | SOME ov => realApprox (1.0e~6, ov, expVal))
              in
                recordCheck (c, "p3-cpsat-globals-bop-fzn/tier3-4/flatzinc/" ^ id, ok,
                  "st=" ^ cpStatusTag (#status fSol))
              end
          | _ => ()) p3Rows

      (* 4. Tier 3: Compat parity (OrToolsCpModel, OrToolsCpSolver, OrToolsCpProto, OrToolsBop, OrToolsFlatZinc) *)
      val () =
        let
          val cm0 = OrToolsCpModel.withName ("compat_cp", OrToolsCpModel.newModel ())
          val (cx, cm1) = OrToolsCpModel.newIntVar {name = "x", lb = z1, ub = ii 4} cm0
          val (cy, cm2) = OrToolsCpModel.newIntVar {name = "y", lb = z1, ub = ii 4} cm1
          val (_, cm3) = OrToolsCpModel.addAllDifferent [OrToolsCpModel.varExpr cx, OrToolsCpModel.varExpr cy] cm2
          val cm4 = OrToolsCpModel.minimize (OrToolsCpModel.linearExpr ([(z1, cx), (z2, cy)], z0)) cm3
          val cResp = OrToolsCpSolver.solveDefault cm4
          val cmRt = OrToolsCpProto.decodeModel CpSatLimits.strict (OrToolsCpProto.encodeModel cm4)
          val cRespRt = OrToolsCpSolver.solveDefault cmRt
          val cpCompatOk =
            #status cResp = CpSolver.Optimal
            andalso realApprox (1.0e~6, OrToolsCpSolver.objectiveValue cResp, 4.0)
            andalso OrToolsCpSolver.value (cResp, cx) = z2 andalso OrToolsCpSolver.value (cResp, cy) = z1
            andalso realApprox (1.0e~6, OrToolsCpSolver.objectiveValue cRespRt, 4.0)

          val b0 = OrToolsBop.newBuilder "compat_bop"
          val (bv0, b1) = OrToolsBop.addVariable "x0" b0
          val (bv1, b2) = OrToolsBop.addVariable "x1" b1
          val b3 = OrToolsBop.addConstraint {
            name = "ge1", literals = [OrToolsBop.posLit bv0, OrToolsBop.posLit bv1],
            coefficients = [z1, z1], lowerBound = SOME z1, upperBound = NONE
          } b2
          val b4 = OrToolsBop.setObjective {
            literals = [OrToolsBop.posLit bv0, OrToolsBop.posLit bv1],
            coefficients = [ii 3, ii 5], offset = 0.0, scalingFactor = 1.0
          } b3
          val bProb = OrToolsBop.build b4
          val bSol = OrToolsBop.solveDefault bProb
          val bopCompatOk =
            #status bSol = Bop.Optimal andalso realApprox (1.0e~6, #objectiveValue bSol, 3.0)
            andalso OrToolsBop.checkSolution (bProb, #assignment bSol) = NONE

          val fzSol = OrToolsFlatZinc.solveString cpFullOpts "var 1..5: x :: output_var; constraint int_ge(x, 3); solve minimize x;"
          val fzCompatOk =
            #status fzSol = CpSolver.Optimal
            andalso (case #objectiveValue fzSol of SOME v => realApprox (1.0e~6, v, 3.0) | NONE => false)
        in
          recordCheck (c, "p3-cpsat-globals-bop-fzn/compat/sat-bop-flatzinc",
            cpCompatOk andalso bopCompatOk andalso fzCompatOk,
            "cp=" ^ Bool.toString cpCompatOk ^ " bop=" ^ Bool.toString bopCompatOk
            ^ " fzn=" ^ Bool.toString fzCompatOk)
        end

      (* 5. Tier 1: Direct Binary CpModelProto Cross-Solve + Inverse + BOP in OR-Tools Python *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p3-cpsat-globals-bop-fzn/tier1-ortools", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pbEntries =
              List.map (fn (id, expSt, expVal, expCnt, m) =>
                (id, expSt, expVal, expCnt, writePbFile (c, "p3_" ^ id ^ ".pb", CpSatProto.encodeModel m))) directProto
            val pyLines = pyCpCompatLines @ [
              "from ortools.sat import cp_model_pb2",
              "from google.protobuf import text_format as _pb_tf",
              "from ortools.linear_solver import pywraplp",
              "def solve_p3_pb(path, mode):",
              "  with open(path, 'rb') as f: raw = f.read()",
              "  proto = cp_model_pb2.CpModelProto()",
              "  proto.ParseFromString(raw)",
              "  m = cp_model.CpModel()",
              "  if hasattr(m.proto, 'CopyFrom'): m.proto.CopyFrom(proto)",
              "  else: m.proto.parse_text_format(_pb_tf.MessageToString(proto))",
              "  s = cp_model.CpSolver()",
              "  if mode == 'enum':",
              "    s.parameters.enumerate_all_solutions = True",
              "    cb = SolCounter()",
              "    st = cp_call(s, 'solve', 'Solve', m, cb)",
              "    return f'OPTIMAL|{cb.count}' if st == cp_model.OPTIMAL else f'OTHER|{st}'",
              "  st = cp_call(s, 'solve', 'Solve', m)",
              "  if mode == 'assump':",
              "    if st != cp_model.INFEASIBLE: return f'OTHER|{st}'",
              "    core = list(s.sufficient_assumptions_for_infeasibility()) if callable(getattr(s, 'sufficient_assumptions_for_infeasibility', None)) else list(s.response_proto.sufficient_assumptions_for_infeasibility)",
              "    return f'INFEASIBLE|{len(core)}'",
              "  if st == cp_model.OPTIMAL: return f'OPTIMAL|{cp_obj_val(s)}'",
              "  if st == cp_model.INFEASIBLE: return 'INFEASIBLE|0'",
              "  if st == cp_model.MODEL_INVALID: return 'MODEL_INVALID|' + str(s.response_proto.solution_info)",
              "  return f'OTHER|{st}'"
            ] @ List.map (fn (id, _, _, expCnt, path) =>
              let
                val mode = if expCnt > 0 then "enum" else if id = "P3_AssumpCore" then "assump" else "opt"
              in
                "print('P3PB_" ^ id ^ "|' + solve_p3_pb(" ^ pyQuoteStr path ^ ", " ^ pyQuoteStr mode ^ "))"
              end) pbEntries
            @ [
              "# Inverse cross-check via cp_model.AddInverse",
              "mi = cp_model.CpModel()",
              "d = [cp_call(mi, 'new_int_var', 'NewIntVar', 2, 2, 'd0'),",
              "     cp_call(mi, 'new_int_var', 'NewIntVar', 0, 3, 'd1'),",
              "     cp_call(mi, 'new_int_var', 'NewIntVar', 0, 3, 'd2'),",
              "     cp_call(mi, 'new_int_var', 'NewIntVar', 1, 3, 'd3')]",
              "v = [cp_call(mi, 'new_int_var', 'NewIntVar', 0, 3, 'v0'),",
              "     cp_call(mi, 'new_int_var', 'NewIntVar', 0, 2, 'v1'),",
              "     cp_call(mi, 'new_int_var', 'NewIntVar', 0, 3, 'v2'),",
              "     cp_call(mi, 'new_int_var', 'NewIntVar', 0, 3, 'v3')]",
              "cp_call(mi, 'add_inverse', 'AddInverse', d, v)",
              "cp_call(mi, 'minimize', 'Minimize', d[3] + 10 * v[2])",
              "si = cp_model.CpSolver(); sti = cp_call(si, 'solve', 'Solve', mi)",
              "print('P3_INV|' + ('OPTIMAL|' + str(cp_obj_val(si)) if sti == cp_model.OPTIMAL else 'OTHER|0'))",
              "# BOP 0-1 MIP cross-check via pywraplp BOP",
              "sb = pywraplp.Solver.CreateSolver('BOP')",
              "bx = [sb.BoolVar(f'x{i}') for i in range(6)]",
              "sb.Add(11*bx[0] + 15*bx[1] + 20*bx[2] + 35*bx[3] + 10*bx[4] + 33*bx[5] <= 47)",
              "sb.Maximize(10*bx[0] + 13*bx[1] + 18*bx[2] + 31*bx[3] + 7*bx[4] + 15*bx[5])",
              "stb = sb.Solve()",
              "print(f'P3_BOP_K6|{stb == pywraplp.Solver.OPTIMAL}|{int(round(sb.Objective().Value()))}')",
              "sb2 = pywraplp.Solver.CreateSolver('BOP')",
              "ba, bb, bc = sb2.BoolVar('a'), sb2.BoolVar('b'), sb2.BoolVar('c')",
              "sb2.Add((1 - ba) + bb + (1 - bc) == 2); sb2.Add(ba + bc >= 1)",
              "sb2.Minimize(2 * (3*ba + 2*(1 - bb) + 5*bc + 1))",
              "stb2 = sb2.Solve()",
              "print(f'P3_BOP_NEG|{stb2 == pywraplp.Solver.OPTIMAL}|{int(round(sb2.Objective().Value()))}')",
              "sb3 = pywraplp.Solver.CreateSolver('BOP')",
              "bu, bv = sb3.BoolVar('u'), sb3.BoolVar('v')",
              "sb3.Add(bu + bv >= 2); sb3.Add(bu + bv <= 1)",
              "stb3 = sb3.Solve()",
              "print(f'P3_BOP_UNSAT|{stb3 == pywraplp.Solver.INFEASIBLE}')"
            ]
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p3_cpsat_bop_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p3-cpsat-globals-bop-fzn/tier1-ortools-exec", false, msg)
            else
              (List.app (fn (id, expSt, expVal, expCnt, _) =>
                 let
                   val raw = Option.getOpt (findKv (kvs, "P3PB_" ^ id), "MISSING|0")
                   val ok =
                     case splitOn (#"|", raw) of
                       [st, valS] =>
                         if expCnt > 0 then st = "OPTIMAL" andalso parseIntOpt valS = SOME expCnt
                         else if id = "P3_AssumpCore" then
                           st = "INFEASIBLE" andalso Option.getOpt (parseIntOpt valS, 0) > 0
                         else if expSt = "OPTIMAL" then
                           st = "OPTIMAL"
                           andalso (case ConfHarness.parseReal valS of
                                      SOME v => realApprox (1.0e~6, v, expVal)
                                    | NONE => false)
                         else st = expSt
                     | _ => false
                 in
                   recordCheck (c, "p3-cpsat-globals-bop-fzn/tier1-ortools-pb/" ^ id, ok,
                     "ortools=" ^ raw ^ " exp=" ^ expSt ^ "|"
                     ^ (if expCnt > 0 then Int.toString expCnt else realAscii expVal))
                 end) pbEntries;
               recordCheck (c, "p3-cpsat-globals-bop-fzn/tier1-ortools/P3_InverseChan",
                 findKv (kvs, "P3_INV") = SOME "OPTIMAL|3",
                 "ortools=" ^ Option.getOpt (findKv (kvs, "P3_INV"), "NONE"));
               recordCheck (c, "p3-cpsat-globals-bop-fzn/tier1-ortools/P3_Bop",
                 findKv (kvs, "P3_BOP_K6") = SOME "True|41"
                 andalso findKv (kvs, "P3_BOP_NEG") = SOME "True|8"
                 andalso findKv (kvs, "P3_BOP_UNSAT") = SOME "True",
                 "k6=" ^ Option.getOpt (findKv (kvs, "P3_BOP_K6"), "NONE")
                 ^ " neg=" ^ Option.getOpt (findKv (kvs, "P3_BOP_NEG"), "NONE")))
          end

      (* 6. Tier 2: SciPy HiGHS on BOP & Z3 on JSSP 3x3 *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) orelse not (#hasScipy (#oracles c)) then
          recordSkippedOracle (c, "p3-cpsat-globals-bop-fzn/tier2-scipy", #note (#pythonSci (#oracles c)))
        else
          let
            val pyLines = [
              "import numpy as np",
              "from scipy.optimize import milp, LinearConstraint, Bounds",
              "r1 = milp(c=np.array([-10,-13,-18,-31,-7,-15], dtype=float), integrality=np.ones(6),",
              "  bounds=Bounds(0, 1), constraints=LinearConstraint(np.array([[11,15,20,35,10,33]], dtype=float), -np.inf, 47.0))",
              "print(f'SP_BOP1|{r1.status}|{int(round(-r1.fun))}')",
              "r2 = milp(c=np.array([6,-4,10], dtype=float), integrality=np.ones(3),",
              "  bounds=Bounds(0, 1), constraints=[LinearConstraint(np.array([[-1,1,-1]], dtype=float), 0.0, 0.0),",
              "    LinearConstraint(np.array([[1,0,1]], dtype=float), 1.0, np.inf)])",
              "print(f'SP_BOP2|{r2.status}|{int(round(r2.fun + 6.0))}')",
              "r3 = milp(c=np.zeros(2), integrality=np.ones(2), bounds=Bounds(0, 1),",
              "  constraints=[LinearConstraint(np.array([[1,1]], dtype=float), 2.0, np.inf),",
              "    LinearConstraint(np.array([[1,1]], dtype=float), -np.inf, 1.0)])",
              "print(f'SP_BOP3|{r3.status == 2}')"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p3_bop_sp", pyLines)
          in
            if not okRun then
              recordCheck (c, "p3-cpsat-globals-bop-fzn/tier2-scipy-exec", false, msg)
            else
              recordCheck (c, "p3-cpsat-globals-bop-fzn/tier2-scipy/bop-all3",
                findKv (kvs, "SP_BOP1") = SOME "0|41"
                andalso findKv (kvs, "SP_BOP2") = SOME "0|8"
                andalso findKv (kvs, "SP_BOP3") = SOME "True",
                "b1=" ^ Option.getOpt (findKv (kvs, "SP_BOP1"), "NONE")
                ^ " b2=" ^ Option.getOpt (findKv (kvs, "SP_BOP2"), "NONE"))
          end

      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p3-cpsat-globals-bop-fzn/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            (* Z3 SMT-LIB2 check for 3x3 JSSP exact makespan = 11 *)
            val jsspSmt = [
              "(declare-const s00 Int) (declare-const s01 Int) (declare-const s02 Int)",
              "(declare-const s10 Int) (declare-const s11 Int) (declare-const s12 Int)",
              "(declare-const s20 Int) (declare-const s21 Int) (declare-const obj Int)",
              "(assert (and (<= 0 s00) (<= (+ s00 3) s01) (<= (+ s01 2) s02) (<= (+ s02 2) obj)))",
              "(assert (and (<= 0 s10) (<= (+ s10 2) s11) (<= (+ s11 1) s12) (<= (+ s12 4) obj)))",
              "(assert (and (<= 0 s20) (<= (+ s20 4) s21) (<= (+ s21 3) obj)))",
              "(define-fun disj ((a Int) (da Int) (b Int) (db Int)) Bool (or (<= (+ a da) b) (<= (+ b db) a)))",
              "(assert (disj s00 3 s10 2))",
              "(assert (and (disj s01 2 s12 4) (disj s01 2 s20 4) (disj s12 4 s20 4)))",
              "(assert (and (disj s02 2 s11 1) (disj s02 2 s21 3) (disj s11 1 s21 3)))",
              "(minimize obj) (check-sat) (get-value (obj))"
            ]
            val (rcJ, outJ, errJ) = runZ3Smt2 (c, "z3p3_jssp3x3", jsspSmt)
          in
            recordCheck (c, "p3-cpsat-globals-bop-fzn/tier2-z3/jssp3x3",
              rcJ = 0 andalso firstLine outJ = "sat" andalso parseZ3ObjValue outJ = SOME (ii 11),
              "z3=" ^ firstLine (outJ ^ " " ^ errJ))
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 11: p4-mathopt-dispatch (OptModel, OptDispatch, OptIis,          *)
  (*           Callbacks, Sessions, ModelProto vs OR-Tools MathOpt/SciPy/Z3)*)
  (* ====================================================================== *)

  fun suiteP4MathoptDispatch (c : ctx) : unit =
    let
      val goldenRows =
        case readTsvRows "p4_mathopt_dispatch.tsv" of
          NONE => (recordCheck (c, "p4-mathopt-dispatch/golden/load", false, "missing p4_mathopt_dispatch.tsv"); [])
        | SOME rows =>
            List.mapPartial (fn cols =>
              case cols of
                [id, _, st, optS, _, _] => SOME (id, st, Option.getOpt (ConfHarness.parseReal optS, 0.0))
              | _ => NONE) rows

      fun hasGolden (id, st, v) =
        case List.find (fn (gid, _, _) => gid = id) goldenRows of
          SOME (_, gSt, gV) => gSt = st andalso realApprox (1.0e~6, gV, v)
        | NONE => false

      fun dOpts (b : OptDispatch.backend) : OptDispatch.options = {
        backend = b,
        limits = OptLimits.default,
        cpLimits = CpSatLimits.strict,
        maxTimeSteps = 10000,
        maxConflicts = 50000,
        scaleFactor = 1000,
        enableNetworkDetection = true,
        callback = NONE
      }

      (* 1. MO_TransshipNet: 4-node 5-arc transshipment LP -> 50.0 across Glop/Pdlp/Ipm/MCF/Auto *)
      val mTrans =
        OptModel.addLinCon {name = "n3", coeffs = [(3, ~1.0), (4, ~1.0)], lower = ~10.0, upper = ~10.0}
        (OptModel.addLinCon {name = "n2", coeffs = [(1, ~1.0), (2, ~1.0), (4, 1.0)], lower = 0.0, upper = 0.0}
        (OptModel.addLinCon {name = "n1", coeffs = [(0, ~1.0), (2, 1.0), (3, 1.0)], lower = 0.0, upper = 0.0}
        (OptModel.addLinCon {name = "n0", coeffs = [(0, 1.0), (1, 1.0)], lower = 10.0, upper = 10.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 2.0), (1, 5.0), (2, 1.0), (3, 6.0), (4, 1.0)], offset = 0.0}
        (OptModel.setBounds {idx = 3, lower = 0.0, upper = 8.0}
        (OptModel.setBounds {idx = 2, lower = 0.0, upper = 5.0}
        (OptModel.addVars {count = 5, names = SOME ["x01", "x02", "x12", "x13", "x23"],
                           lower = 0.0, upper = 10.0, kind = OptMilp.Continuous}
          (OptModel.withName ("transship", OptModel.empty ())))))))))
      val () =
        let
          val sG = OptDispatch.solve (dOpts OptDispatch.BackendGlop) mTrans
          val sP = OptDispatch.solve (dOpts OptDispatch.BackendPdlp) mTrans
          val sI = OptDispatch.solve (dOpts OptDispatch.BackendIpm) mTrans
          val sM = OptDispatch.solve (dOpts OptDispatch.BackendMinCostFlow) mTrans
          val sA = OptDispatch.solve OptDispatch.defaultOptions mTrans
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_TransshipNet",
            hasGolden ("MO_TransshipNet", "OPTIMAL", 50.0)
            andalso OptDispatch.isNetworkFlowLp mTrans
            andalso OptDispatch.selectBackend mTrans = OptDispatch.BackendMinCostFlow
            andalso #status sG = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sG, 50.0)
            andalso #status sP = OptLp.Optimal andalso realApprox (1.0e~2, #objVal sP, 50.0)
            andalso #status sI = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sI, 50.0)
            andalso #status sM = OptLp.Optimal andalso realApprox (1.0e~7, #objVal sM, 50.0)
            andalso #status sA = OptLp.Optimal andalso realApprox (1.0e~7, #objVal sA, 50.0),
            "Glop=" ^ realAscii (#objVal sG) ^ " Pdlp=" ^ realAscii (#objVal sP)
            ^ " Ipm=" ^ realAscii (#objVal sI) ^ " MCF=" ^ realAscii (#objVal sM))
        end

      (* 2. MO_Assign3x3Net: 3x3 bipartite assignment LP -> 5.0 across Glop/Pdlp/Ipm/MCF *)
      val mAssign =
        OptModel.addLinCon {name = "t2", coeffs = [(2, 1.0), (5, 1.0), (8, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.addLinCon {name = "t1", coeffs = [(1, 1.0), (4, 1.0), (7, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.addLinCon {name = "t0", coeffs = [(0, 1.0), (3, 1.0), (6, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.addLinCon {name = "w2", coeffs = [(6, 1.0), (7, 1.0), (8, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.addLinCon {name = "w1", coeffs = [(3, 1.0), (4, 1.0), (5, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.addLinCon {name = "w0", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.setLinObjSparse {
           coeffs = [(0, 4.0), (1, 1.0), (2, 3.0), (3, 2.0), (4, 0.0), (5, 5.0), (6, 3.0), (7, 2.0), (8, 2.0)],
           offset = 0.0
         }
        (OptModel.addVars {count = 9, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Continuous}
          (OptModel.withName ("assign3x3", OptModel.empty ())))))))))
      val () =
        let
          val sG = OptDispatch.solve (dOpts OptDispatch.BackendGlop) mAssign
          val sP = OptDispatch.solve (dOpts OptDispatch.BackendPdlp) mAssign
          val sI = OptDispatch.solve (dOpts OptDispatch.BackendIpm) mAssign
          val sM = OptDispatch.solve (dOpts OptDispatch.BackendMinCostFlow) mAssign
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_Assign3x3Net",
            hasGolden ("MO_Assign3x3Net", "OPTIMAL", 5.0)
            andalso OptDispatch.isNetworkFlowLp mAssign
            andalso #status sG = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sG, 5.0)
            andalso #status sP = OptLp.Optimal andalso realApprox (1.0e~2, #objVal sP, 5.0)
            andalso #status sI = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sI, 5.0)
            andalso #status sM = OptLp.Optimal andalso realApprox (1.0e~7, #objVal sM, 5.0),
            "Glop==Pdlp==Ipm==MCF at 5.0")
        end

      (* 3. MO_Knap01: 0-1 MIP -> 41.0 across Milp/CpSat/Bop/Auto *)
      val mKnap =
        OptModel.addLinCon {
          name = "cap", coeffs = [(0, 3.0), (1, 4.0), (2, 6.0), (3, 5.0), (4, 2.0)],
          lower = negInf, upper = 11.0
        }
        (OptModel.setLinObjSparse {
          coeffs = [(0, 10.0), (1, 14.0), (2, 21.0), (3, 18.0), (4, 9.0)], offset = 0.0
        }
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 5, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
            (OptModel.withName ("knap01", OptModel.empty ())))))
      val () =
        let
          val sM = OptDispatch.solve (dOpts OptDispatch.BackendMilp) mKnap
          val sC = OptDispatch.solve (dOpts OptDispatch.BackendCpSat) mKnap
          val sB = OptDispatch.solve (dOpts OptDispatch.BackendBop) mKnap
          val sA = OptDispatch.solve OptDispatch.defaultOptions mKnap
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_Knap01",
            hasGolden ("MO_Knap01", "OPTIMAL", 41.0)
            andalso OptDispatch.selectBackend mKnap = OptDispatch.BackendBop
            andalso #status sM = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sM, 41.0)
            andalso #status sC = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sC, 41.0)
            andalso #status sB = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sB, 41.0)
            andalso #status sA = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sA, 41.0),
            "Milp==CpSat==Bop==Auto at 41.0")
        end

      (* 4. MO_Indicator: indicator constraints (activateOnZero false & true) -> 16.0 Milp==CpSat *)
      val mInd =
        OptModel.addIndicatorCon {
          name = "z0_x_le_1", indicatorVar = 0, activateOnZero = true,
          coeffs = [(1, 1.0)], lower = negInf, upper = 1.0
        }
        (OptModel.addIndicatorCon {
          name = "z1_x_ge_5", indicatorVar = 0, activateOnZero = false,
          coeffs = [(1, 1.0)], lower = 5.0, upper = posInf
        }
        (OptModel.addLinCon {name = "dem", coeffs = [(1, 1.0), (2, 1.0)], lower = 6.0, upper = posInf}
        (OptModel.setLinObjSparse {coeffs = [(0, 4.0), (1, 2.0), (2, 5.0)], offset = 0.0}
        (OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 10.0, kind = OptMilp.Integer}
        (OptModel.addVars {count = 1, names = SOME ["z"], lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
          (OptModel.withName ("ind_model", OptModel.empty ())))))))
      val () =
        let
          val sM = OptDispatch.solve (dOpts OptDispatch.BackendMilp) mInd
          val sC = OptDispatch.solve (dOpts OptDispatch.BackendCpSat) mInd
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_Indicator",
            hasGolden ("MO_Indicator", "OPTIMAL", 16.0)
            andalso #status sM = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sM, 16.0)
            andalso #status sC = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sC, 16.0),
            "Milp=" ^ realAscii (#objVal sM) ^ " CpSat=" ^ realAscii (#objVal sC))
        end

      (* 5. MO_Sos1: integer SOS1 -> 25.0 Milp==CpSat *)
      val mSos1 =
        OptModel.addSos1Con {
          name = "s1", vars = Vector.fromList [0, 1, 2], weights = Vector.fromList [1.0, 2.0, 3.0]
        }
        (OptModel.addLinCon {name = "sum", coeffs = [(0, 1.0), (1, 1.0), (2, 1.0)], lower = negInf, upper = 8.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 3.0), (1, 5.0), (2, 4.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 3, names = SOME ["x0", "x1", "x2"], lower = 0.0, upper = 5.0, kind = OptMilp.Integer}
            (OptModel.withName ("sos1_model", OptModel.empty ()))))))
      val () =
        let
          val sM = OptDispatch.solve (dOpts OptDispatch.BackendMilp) mSos1
          val sC = OptDispatch.solve (dOpts OptDispatch.BackendCpSat) mSos1
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_Sos1",
            hasGolden ("MO_Sos1", "OPTIMAL", 25.0)
            andalso #status sM = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sM, 25.0)
            andalso #status sC = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sC, 25.0),
            "Milp=" ^ realAscii (#objVal sM) ^ " CpSat=" ^ realAscii (#objVal sC))
        end

      (* 6. MO_Sos2NonConvex: non-convex PWL at x = 1.5 -> 6.0 (convex hull would give 3.25) *)
      val mSos2 =
        OptModel.addSos2Con {
          name = "pwl_sos2",
          vars = Vector.fromList [0, 1, 2, 3, 4],
          weights = Vector.fromList [0.0, 1.0, 2.0, 3.0, 4.0]
        }
        (OptModel.addLinCon {name = "x_def",
          coeffs = [(1, 1.0), (2, 2.0), (3, 3.0), (4, 4.0), (5, ~1.0)], lower = 0.0, upper = 0.0}
        (OptModel.addLinCon {name = "conv",
          coeffs = [(0, 1.0), (1, 1.0), (2, 1.0), (3, 1.0), (4, 1.0)], lower = 1.0, upper = 1.0}
        (OptModel.setLinObj {coeffs = RealVector.fromList [10.0, 4.0, 8.0, 1.0, 6.0, 0.0], offset = 0.0}
        (OptModel.addVars {count = 1, names = SOME ["x"], lower = 1.5, upper = 1.5, kind = OptMilp.Continuous}
        (OptModel.addVars {count = 5, names = SOME ["l0", "l1", "l2", "l3", "l4"],
                           lower = 0.0, upper = 1.0, kind = OptMilp.Continuous}
          (OptModel.withName ("sos2_pwl", OptModel.empty ())))))))
      val () =
        let val s2 = OptModel.solve mSos2
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_Sos2NonConvex",
            hasGolden ("MO_Sos2NonConvex", "OPTIMAL", 6.0)
            andalso #status s2 = OptLp.Optimal andalso realApprox (1.0e~5, #objVal s2, 6.0)
            andalso realApprox (1.0e~5, RealVector.sub (#x s2, 1), 0.5)
            andalso realApprox (1.0e~5, RealVector.sub (#x s2, 2), 0.5),
            "obj=" ^ realAscii (#objVal s2))
        end

      (* 7. MO_MultiObjLex: primary max x+y (10.0), aux1 max y -> x=0, y=10 *)
      val mMulti =
        OptModel.addAuxObjective {
          name = "min_x", priority = 2, sense = OptLp.Minimize,
          coeffs = [(0, 1.0)], offset = 0.5, absTol = 0.0, relTol = 0.0
        }
        (OptModel.addAuxObjective {
          name = "prefer_y", priority = 1, sense = OptLp.Maximize,
          coeffs = [(1, 1.0)], offset = 1.0, absTol = 0.0, relTol = 0.0
        }
        (OptModel.addLinCon {name = "sum", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 10.0}
        (OptModel.setLinObjSparse {coeffs = [(0, 1.0), (1, 1.0)], offset = 0.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 10.0, kind = OptMilp.Integer}
            (OptModel.withName ("multi_obj", OptModel.empty ())))))))
      val () =
        let
          val sM = OptDispatch.solve (dOpts OptDispatch.BackendMilp) mMulti
          val sC = OptDispatch.solve (dOpts OptDispatch.BackendCpSat) mMulti
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_MultiObjLex",
            hasGolden ("MO_MultiObjLex", "OPTIMAL", 10.0)
            andalso #status sM = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sM, 10.0)
            andalso realApprox (1.0e~5, RealVector.sub (#x sM, 0), 0.0)
            andalso realApprox (1.0e~5, RealVector.sub (#x sM, 1), 10.0)
            andalso #status sC = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sC, 10.0)
            andalso realApprox (1.0e~5, RealVector.sub (#x sC, 1), 10.0),
            "Milp & CpSat tie-break to x=0, y=10")
        end

      (* 8. MO_IncrEdit: Immutable incremental session (185.0 -> 205.0) *)
      val mBaseProd =
        OptModel.addLinCon {name = "r2", coeffs = [(0, 1.0)], lower = negInf, upper = 40.0}
        (OptModel.addLinCon {name = "r1", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 80.0}
        (OptModel.addLinCon {name = "r0", coeffs = [(0, 2.0), (1, 1.0)], lower = negInf, upper = 100.0}
        (OptModel.setLinObj {coeffs = RealVector.fromList [3.0, 2.0], offset = 5.0}
        (OptModel.setSense (OptLp.Maximize,
          OptModel.addVars {count = 2, names = SOME ["x0", "x1"], lower = 0.0, upper = posInf, kind = OptMilp.Continuous}
            (OptModel.withName ("prod_incr", OptModel.empty ())))))))
      val incrEdits = [
        OptModel.UpdateLinConBounds {conIdx = 1, lower = negInf, upper = 60.0},
        OptModel.UpdateLinObjCoeff {idx = 0, coeff = 4.0}
      ]
      val () =
        let
          val sess0 = OptDispatch.newSession (dOpts OptDispatch.BackendGlop) mBaseProd
          val (sol0, sess1) = OptDispatch.solveSession sess0
          val (solUpd, _) = OptDispatch.updateAndSolve (incrEdits, sess1)
          val (solOrigAgain, _) = OptDispatch.solveSession sess0
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_IncrEdit",
            hasGolden ("MO_IncrEdit", "OPTIMAL", 205.0)
            andalso #status sol0 = OptLp.Optimal andalso realApprox (1.0e~6, #objVal sol0, 185.0)
            andalso #status solUpd = OptLp.Optimal andalso realApprox (1.0e~6, #objVal solUpd, 205.0)
            andalso #status solOrigAgain = OptLp.Optimal andalso realApprox (1.0e~6, #objVal solOrigAgain, 185.0),
            "base=" ^ realAscii (#objVal sol0) ^ " updated=" ^ realAscii (#objVal solUpd))
        end

      (* 9. MO_IisLp & 10. MO_IisIntCpSat: Verified minimal IIS *)
      val mIisLp =
        OptModel.addLinCon {name = "red2", coeffs = [(1, 1.0)], lower = negInf, upper = 100.0}
        (OptModel.addLinCon {name = "hi", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 2.0}
        (OptModel.addLinCon {name = "lo", coeffs = [(0, 1.0), (1, 1.0)], lower = 5.0, upper = posInf}
        (OptModel.addLinCon {name = "red1", coeffs = [(0, 1.0)], lower = negInf, upper = 50.0}
        (OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 10.0, kind = OptMilp.Continuous}
          (OptModel.withName ("iis_lp", OptModel.empty ()))))))
      val iisLp = OptIis.compute OptIis.defaultOptions mIisLp
      val () = recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_IisLp",
        hasGolden ("MO_IisLp", "INFEASIBLE", 0.0)
        andalso #isInfeasible iisLp andalso #isMinimal iisLp
        andalso OptIis.verifyIis (mIisLp, iisLp)
        andalso List.length (#linCons iisLp) = 2,
        "linCons=" ^ Int.toString (List.length (#linCons iisLp)) ^ " minimal=true")

      val mIisInt =
        OptModel.addLinCon {name = "c_lo", coeffs = [(0, 1.0), (1, 1.0)], lower = 2.0, upper = posInf}
        (OptModel.addLinCon {name = "c_hi", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 1.0}
        (OptModel.addLinCon {name = "c_red", coeffs = [(0, 1.0)], lower = 0.0, upper = 1.0}
        (OptModel.addVars {count = 2, names = SOME ["a", "b"], lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
          (OptModel.withName ("iis_int", OptModel.empty ())))))
      val iisInt = OptDispatch.computeIis (dOpts OptDispatch.BackendCpSat) mIisInt
      val () = recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_IisIntCpSat",
        hasGolden ("MO_IisIntCpSat", "INFEASIBLE", 0.0)
        andalso #isInfeasible iisInt andalso OptIis.verifyIis (mIisInt, iisInt),
        "CP-SAT IIS verified minimal=" ^ Bool.toString (#isMinimal iisInt))

      (* 11. MO_LazyTspCb: 4-node directed TSP with lazy subtour elimination callback -> 24.0 *)
      val () =
        let
          (* Directed arcs (u,v) for u<>v in 0..3 indexed 0..11 *)
          val arcs = [
            (0,1,2.0),(0,2,15.0),(0,3,15.0),
            (1,0,2.0),(1,2,10.0),(1,3,15.0),
            (2,0,15.0),(2,1,15.0),(2,3,2.0),
            (3,0,10.0),(3,1,15.0),(3,2,2.0)
          ]
          val nA = List.length arcs
          val objVec = RealVector.fromList (List.map #3 arcs)
          val m0 =
            OptModel.setLinObj {coeffs = objVec, offset = 0.0}
            (OptModel.addVars {count = nA, names = NONE, lower = 0.0, upper = 1.0, kind = OptMilp.Binary}
              (OptModel.withName ("lazy_tsp4", OptModel.empty ())))
          fun addDeg (u, m) =
            let
              val outCs = List.mapPartial (fn (i, (a, _, _)) => if a = u then SOME (i, 1.0) else NONE)
                            (List.tabulate (nA, fn i => (i, List.nth (arcs, i))))
              val inCs = List.mapPartial (fn (i, (_, b, _)) => if b = u then SOME (i, 1.0) else NONE)
                           (List.tabulate (nA, fn i => (i, List.nth (arcs, i))))
              val m1 = OptModel.addLinCon {name = "out" ^ Int.toString u, coeffs = outCs, lower = 1.0, upper = 1.0} m
            in OptModel.addLinCon {name = "in" ^ Int.toString u, coeffs = inCs, lower = 1.0, upper = 1.0} m1 end
          val mTsp = List.foldl addDeg m0 [0, 1, 2, 3]
          val cutsAdded = ref 0
          fun lazyCb (OptMilp.MipSolution {x, ...}) =
                let
                  val succ = Array.array (4, ~1)
                  val () = List.app (fn (i, (a, b, _)) =>
                    if RealVector.sub (x, i) > 0.5 then Array.update (succ, a, b) else ())
                    (List.tabulate (nA, fn i => (i, List.nth (arcs, i))))
                  fun traceCycle (cur, visited) =
                    if List.exists (fn v => v = cur) visited then List.rev visited
                    else traceCycle (Array.sub (succ, cur), cur :: visited)
                  val cyc = traceCycle (0, [])
                in
                  if List.length cyc = 4 then OptMilp.Continue
                  else
                    let
                      val cutCs =
                        List.mapPartial (fn (i, (a, b, _)) =>
                          if List.exists (fn v => v = a) cyc andalso List.exists (fn v => v = b) cyc
                          then SOME (i, 1.0) else NONE)
                          (List.tabulate (nA, fn i => (i, List.nth (arcs, i))))
                      val () = cutsAdded := !cutsAdded + 1
                    in
                      OptMilp.AddLazyConstraints [{
                        name = "subtour_" ^ Int.toString (!cutsAdded),
                        coeffs = cutCs, lower = negInf, upper = Real.fromInt (List.length cyc - 1)
                      }]
                    end
                end
            | lazyCb _ = OptMilp.Continue
          val sTsp = OptModel.solveWithCallback lazyCb mTsp
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3-4/MO_LazyTspCb",
            hasGolden ("MO_LazyTspCb", "OPTIMAL", 24.0)
            andalso #status sTsp = OptLp.Optimal andalso realApprox (1.0e~5, #objVal sTsp, 24.0)
            andalso !cutsAdded >= 1,
            "obj=" ^ realAscii (#objVal sTsp) ^ " lazyCuts=" ^ Int.toString (!cutsAdded))
        end

      (* Tier 3: OptProto MathOpt round-trips & OrToolsMathOpt / OrToolsLinearSolver compat parity *)
      val sTransSol = OptDispatch.solve (dOpts OptDispatch.BackendGlop) mTrans
      val moModelBytes = OptProto.encodeMathOptModel mTrans
      val moUpdBytes = OptProto.encodeMathOptUpdate (mBaseProd, incrEdits)
      val moResBytes = OptProto.encodeMathOptResult (OptProto.mathOptResultFromSolution sTransSol)
      val moIisBytes = OptProto.encodeMathOptIis iisLp
      val () =
        let
          val mTransRt = OptProto.decodeMathOptModel OptLimits.default moModelBytes
          val editsRt = OptProto.decodeMathOptUpdate OptLimits.default mBaseProd moUpdBytes
          val resRt = OptProto.decodeMathOptResult OptLimits.default moResBytes
          val iisRt = OptProto.decodeMathOptIis OptLimits.default moIisBytes
          val protoOk =
            realApprox (1.0e~6, #objVal (OptModel.solve mTransRt), 50.0)
            andalso List.length editsRt = 2
            andalso #status resRt = OptLp.Optimal
            andalso #isInfeasible iisRt andalso #isMinimal iisRt

          (* OrToolsMathOpt compat facade *)
          val mo0 = OrToolsMathOpt.withName ("mo_compat", OrToolsMathOpt.empty ())
          val (mv0, mo1) = OrToolsMathOpt.addContinuousVariable {name = "x0", lower = 0.0, upper = posInf} mo0
          val (mv1, mo2) = OrToolsMathOpt.addContinuousVariable {name = "x1", lower = 0.0, upper = posInf} mo1
          val (_, mo3) = OrToolsMathOpt.addLinearConstraint {name = "r0", coeffs = [(mv0, 2.0), (mv1, 1.0)], lower = negInf, upper = 100.0} mo2
          val (_, mo4) = OrToolsMathOpt.addLinearConstraint {name = "r1", coeffs = [(mv0, 1.0), (mv1, 1.0)], lower = negInf, upper = 80.0} mo3
          val (_, mo5) = OrToolsMathOpt.addLinearConstraint {name = "r2", coeffs = [(mv0, 1.0)], lower = negInf, upper = 40.0} mo4
          val mo6 = OrToolsMathOpt.maximize {coeffs = [(mv0, 3.0), (mv1, 2.0)], offset = 5.0} mo5
          val moSol = OrToolsMathOpt.solve OrToolsMathOpt.Glop OrToolsMathOpt.defaultSolveParams mo6
          val moSess = OrToolsMathOpt.newIncrementalSolver OrToolsMathOpt.Glop OrToolsMathOpt.defaultSolveParams mo6
          val (moUpdSol, _) = OrToolsMathOpt.updateAndSolve (incrEdits, moSess)
          val moCompatOk =
            #status moSol = OptLp.Optimal andalso realApprox (1.0e~6, #objVal moSol, 185.0)
            andalso #status moUpdSol = OptLp.Optimal andalso realApprox (1.0e~6, #objVal moUpdSol, 205.0)

          (* OrToolsLinearSolver compat facade *)
          val ls0 = OrToolsLinearSolver.setMaximization (OrToolsLinearSolver.createSolver OrToolsLinearSolver.Glop)
          val (lv0, ls1) = OrToolsLinearSolver.makeNumVar {name = "x0", lower = 0.0, upper = posInf} ls0
          val (lv1, ls2) = OrToolsLinearSolver.makeNumVar {name = "x1", lower = 0.0, upper = posInf} ls1
          val (lc0, ls3) = OrToolsLinearSolver.addConstraint {name = "r0", lower = negInf, upper = 100.0} ls2
          val (lc1, ls4) = OrToolsLinearSolver.addConstraint {name = "r1", lower = negInf, upper = 80.0} ls3
          val (lc2, ls5) = OrToolsLinearSolver.addConstraint {name = "r2", lower = negInf, upper = 40.0} ls4
          val ls6 =
            OrToolsLinearSolver.setObjectiveOffset 5.0
            (OrToolsLinearSolver.setObjectiveCoefficient {var = lv1, coeff = 2.0}
            (OrToolsLinearSolver.setObjectiveCoefficient {var = lv0, coeff = 3.0}
            (OrToolsLinearSolver.setCoefficient {con = lc2, var = lv0, coeff = 1.0}
            (OrToolsLinearSolver.setCoefficient {con = lc1, var = lv1, coeff = 1.0}
            (OrToolsLinearSolver.setCoefficient {con = lc1, var = lv0, coeff = 1.0}
            (OrToolsLinearSolver.setCoefficient {con = lc0, var = lv1, coeff = 1.0}
            (OrToolsLinearSolver.setCoefficient {con = lc0, var = lv0, coeff = 2.0} ls5)))))))
          val lsSol = OrToolsLinearSolver.solve ls6
          val lsRt = OrToolsLinearSolver.loadModelFromProto OptLimits.default (OrToolsLinearSolver.exportModelToProto ls6) ls0
          val lsCompatOk =
            #status lsSol = OptLp.Optimal andalso realApprox (1.0e~6, OrToolsLinearSolver.objectiveValue lsSol, 185.0)
            andalso realApprox (1.0e~6, OrToolsLinearSolver.variableValue (lsSol, lv0), 20.0)
            andalso realApprox (1.0e~6, OrToolsLinearSolver.objectiveValue (OrToolsLinearSolver.solve lsRt), 185.0)
        in
          recordCheck (c, "p4-mathopt-dispatch/tier3/proto-and-compat",
            protoOk andalso moCompatOk andalso lsCompatOk,
            "proto=" ^ Bool.toString protoOk ^ " mathopt=" ^ Bool.toString moCompatOk
            ^ " linsolver=" ^ Bool.toString lsCompatOk)
        end

      (* Tier 1: OR-Tools Python MathOpt ModelProto binary wire parse + solve + pywraplp cross-check *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p4-mathopt-dispatch/tier1-ortools-mathopt", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pTrans = writePbFile (c, "p4_trans.pb", OptProto.encodeMathOptModel mTrans)
            val pAssign = writePbFile (c, "p4_assign.pb", OptProto.encodeMathOptModel mAssign)
            val pKnap = writePbFile (c, "p4_knap.pb", OptProto.encodeMathOptModel mKnap)
            val pInd = writePbFile (c, "p4_ind.pb", OptProto.encodeMathOptModel mInd)
            val pSos1 = writePbFile (c, "p4_sos1.pb", OptProto.encodeMathOptModel mSos1)
            val pMulti = writePbFile (c, "p4_multi.pb", OptProto.encodeMathOptModel mMulti)
            val pIisLp = writePbFile (c, "p4_iislp.pb", OptProto.encodeMathOptModel mIisLp)
            val pRes = writePbFile (c, "p4_res.pb", moResBytes)
            val pIisRes = writePbFile (c, "p4_iisres.pb", moIisBytes)
            val pyLines = [
              "from ortools.math_opt import model_pb2, result_pb2, infeasible_subsystem_pb2, parameters_pb2, model_parameters_pb2, callback_pb2",
              "from ortools.math_opt.core.python import solver as core_solver",
              "def rd(p):",
              "  with open(p, 'rb') as f: return f.read()",
              "def parse_and_solve(path, solver_type):",
              "  proto = model_pb2.ModelProto(); proto.ParseFromString(rd(path))",
              "  res = core_solver.solve(proto, solver_type, parameters_pb2.SolverInitializerProto(), parameters_pb2.SolveParametersProto(), model_parameters_pb2.ModelSolveParametersProto(), None, callback_pb2.CallbackRegistrationProto(), None, None)",
              "  tr = res.termination.reason",
              "  if tr == result_pb2.TERMINATION_REASON_OPTIMAL:",
              "    ov = res.solutions[0].primal_solution.objective_value",
              "    return f'OPTIMAL|{ov:.12g}|{len(proto.variables.ids)}|{len(proto.linear_constraints.ids)}'",
              "  if tr == result_pb2.TERMINATION_REASON_INFEASIBLE:",
              "    return f'INFEASIBLE|0|{len(proto.variables.ids)}|{len(proto.linear_constraints.ids)}'",
              "  return f'OTHER|{tr}|{len(proto.variables.ids)}|{len(proto.linear_constraints.ids)}'",
              "print('MO_TRANS|' + parse_and_solve(" ^ pyQuoteStr pTrans ^ ", parameters_pb2.SOLVER_TYPE_GLOP))",
              "print('MO_ASSIGN|' + parse_and_solve(" ^ pyQuoteStr pAssign ^ ", parameters_pb2.SOLVER_TYPE_GLOP))",
              "print('MO_KNAP|' + parse_and_solve(" ^ pyQuoteStr pKnap ^ ", parameters_pb2.SOLVER_TYPE_CP_SAT))",
              "print('MO_IND|' + parse_and_solve(" ^ pyQuoteStr pInd ^ ", parameters_pb2.SOLVER_TYPE_GSCIP))",
              "print('MO_SOS1|' + parse_and_solve(" ^ pyQuoteStr pSos1 ^ ", parameters_pb2.SOLVER_TYPE_GSCIP))",
              "print('MO_IISLP|' + parse_and_solve(" ^ pyQuoteStr pIisLp ^ ", parameters_pb2.SOLVER_TYPE_GLOP))",
              "pm = model_pb2.ModelProto(); pm.ParseFromString(rd(" ^ pyQuoteStr pMulti ^ "))",
              "print(f'MO_MULTI_PROTO|{len(pm.variables.ids)}|{len(pm.auxiliary_objectives)}')",
              "pr = result_pb2.SolveResultProto(); pr.ParseFromString(rd(" ^ pyQuoteStr pRes ^ "))",
              "print(f'MO_RES_PROTO|{len(pr.solutions)}|{pr.solutions[0].primal_solution.objective_value:.12g}')",
              "pi = infeasible_subsystem_pb2.ComputeInfeasibleSubsystemResultProto(); pi.ParseFromString(rd(" ^ pyQuoteStr pIisRes ^ "))",
              "print(f'MO_IIS_PROTO|{pi.is_minimal}|{len(pi.infeasible_subsystem.linear_constraints)}')"
            ]
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p4_mathopt_ort", pyLines)
            fun chkMo (lbl, key, expSt, expObj, expN, expM) =
              let
                val raw = Option.getOpt (findKv (kvs, key), "MISSING")
                val ok =
                  case splitOn (#"|", raw) of
                    [st, objS, nS, mS] =>
                      st = expSt
                      andalso nS = Int.toString expN
                      andalso mS = Int.toString expM
                      andalso (expSt <> "OPTIMAL"
                               orelse (case ConfHarness.parseReal objS of
                                         SOME v => realApprox (1.0e~4 * (1.0 + Real.abs expObj), v, expObj)
                                       | NONE => false))
                  | _ => false
              in
                recordCheck (c, "p4-mathopt-dispatch/tier1-ortools/" ^ lbl, ok,
                  "ortools=" ^ raw ^ " exp=" ^ expSt ^ "|" ^ realAscii expObj
                  ^ "|" ^ Int.toString expN ^ "|" ^ Int.toString expM)
              end
          in
            if not okRun then
              recordCheck (c, "p4-mathopt-dispatch/tier1-ortools-exec", false, msg)
            else
              let
                val resProtoOk =
                  case splitOn (#"|", Option.getOpt (findKv (kvs, "MO_RES_PROTO"), "")) of
                    ["1", objS] =>
                      (case ConfHarness.parseReal objS of SOME v => realApprox (1.0e~5, v, 50.0) | NONE => false)
                  | _ => false
              in
                chkMo ("MO_TransshipNet", "MO_TRANS", "OPTIMAL", 50.0, 5, 4);
                chkMo ("MO_Assign3x3Net", "MO_ASSIGN", "OPTIMAL", 5.0, 9, 6);
                chkMo ("MO_Knap01", "MO_KNAP", "OPTIMAL", 41.0, 5, 1);
                chkMo ("MO_Indicator", "MO_IND", "OPTIMAL", 16.0, 3, 1);
                chkMo ("MO_Sos1", "MO_SOS1", "OPTIMAL", 25.0, 3, 1);
                chkMo ("MO_IisLp", "MO_IISLP", "INFEASIBLE", 0.0, 2, 4);
                recordCheck (c, "p4-mathopt-dispatch/tier1-ortools/proto-multi-res-iis",
                  findKv (kvs, "MO_MULTI_PROTO") = SOME "2|2"
                  andalso resProtoOk
                  andalso findKv (kvs, "MO_IIS_PROTO") = SOME "True|2",
                  "multi=" ^ Option.getOpt (findKv (kvs, "MO_MULTI_PROTO"), "NONE")
                  ^ " res=" ^ Option.getOpt (findKv (kvs, "MO_RES_PROTO"), "NONE")
                  ^ " iis=" ^ Option.getOpt (findKv (kvs, "MO_IIS_PROTO"), "NONE"))
              end
          end

      (* Tier 2: SciPy HiGHS & Z3 cross-checks for MathOpt MILP, Indicator, SOS1, MultiObj *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) orelse not (#hasScipy (#oracles c)) then
          recordSkippedOracle (c, "p4-mathopt-dispatch/tier2-scipy", #note (#pythonSci (#oracles c)))
        else
          let
            val pyLines = [
              "import numpy as np",
              "from scipy.optimize import linprog, milp, LinearConstraint, Bounds",
              "r_tr = linprog([2,5,1,6,1], A_eq=[[1,1,0,0,0],[-1,0,1,1,0],[0,-1,-1,0,1],[0,0,0,-1,-1]],",
              "  b_eq=[10,0,0,-10], bounds=[(0,10),(0,10),(0,5),(0,8),(0,10)], method='highs')",
              "print(f'SP_TRANS|{r_tr.fun:.12g}')",
              "r_kn = milp(c=np.array([-10,-14,-21,-18,-9], dtype=float), integrality=np.ones(5),",
              "  bounds=Bounds(0, 1), constraints=LinearConstraint(np.array([[3,4,6,5,2]], dtype=float), -np.inf, 11.0))",
              "print(f'SP_KNAP|{int(round(-r_kn.fun))}')",
              "r_up = linprog([-4,-2], A_ub=[[2,1],[1,1],[1,0]], b_ub=[100,60,40], bounds=[(0,None)]*2, method='highs')",
              "print(f'SP_INCR|{(-r_up.fun + 5.0):.12g}')"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p4_mathopt_sp", pyLines)
          in
            if not okRun then
              recordCheck (c, "p4-mathopt-dispatch/tier2-scipy-exec", false, msg)
            else
              let
                fun chkSpReal (key, want) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME v => realApprox (1.0e~5, v, want)
                  | NONE => false
              in
                recordCheck (c, "p4-mathopt-dispatch/tier2-scipy/trans-knap-incr",
                  chkSpReal ("SP_TRANS", 50.0)
                  andalso findKv (kvs, "SP_KNAP") = SOME "41"
                  andalso chkSpReal ("SP_INCR", 205.0),
                  "trans=" ^ Option.getOpt (findKv (kvs, "SP_TRANS"), "NONE")
                  ^ " knap=" ^ Option.getOpt (findKv (kvs, "SP_KNAP"), "NONE")
                  ^ " incr=" ^ Option.getOpt (findKv (kvs, "SP_INCR"), "NONE"))
              end
          end

      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p4-mathopt-dispatch/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            val (rcI, outI, _) = runZ3Smt2 (c, "z3p4_ind", [
              "(declare-const z Int) (declare-const x Int) (declare-const y Int) (declare-const obj Int)",
              "(assert (and (<= 0 z) (<= z 1) (<= 0 x) (<= x 10) (<= 0 y) (<= y 10)))",
              "(assert (>= (+ x y) 6)) (assert (=> (= z 1) (>= x 5))) (assert (=> (= z 0) (<= x 1)))",
              "(assert (= obj (+ (* 4 z) (* 2 x) (* 5 y)))) (minimize obj) (check-sat) (get-value (obj))"
            ])
            val (rcS, outS, _) = runZ3Smt2 (c, "z3p4_sos1", [
              "(declare-const x0 Int) (declare-const x1 Int) (declare-const x2 Int) (declare-const obj Int)",
              "(assert (and (<= 0 x0) (<= x0 5) (<= 0 x1) (<= x1 5) (<= 0 x2) (<= x2 5)))",
              "(assert (<= (+ x0 x1 x2) 8))",
              "(assert (<= (+ (ite (> x0 0) 1 0) (ite (> x1 0) 1 0) (ite (> x2 0) 1 0)) 1))",
              "(assert (= obj (+ (* 3 x0) (* 5 x1) (* 4 x2)))) (maximize obj) (check-sat) (get-value (obj))"
            ])
            val (rcM, outM, _) = runZ3Smt2 (c, "z3p4_multi", [
              "(declare-const x Int) (declare-const y Int) (declare-const obj Int)",
              "(assert (and (<= 0 x) (<= x 10) (<= 0 y) (<= y 10) (<= (+ x y) 10)))",
              "(assert (= (+ x y) 10)) (assert (= obj y)) (maximize obj) (check-sat) (get-value (obj))"
            ])
          in
            recordCheck (c, "p4-mathopt-dispatch/tier2-z3/ind-sos1-multi",
              rcI = 0 andalso parseZ3ObjValue outI = SOME (ii 16)
              andalso rcS = 0 andalso parseZ3ObjValue outS = SOME (ii 25)
              andalso rcM = 0 andalso parseZ3ObjValue outM = SOME (ii 10),
              "Z3 exact parity on indicator(16), SOS1(25), multi-obj(10)")
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 12: p5-routing (RoutingModel/Solver/Checker/Sat/Codec/Proto &    *)
  (*           OrToolsRouting vs OR-Tools pywrapcp.RoutingModel & NetworkX) *)
  (* ====================================================================== *)

  fun suiteP5Routing (c : ctx) : unit =
    let
      fun isRoutingOkSt (st : RoutingSolver.status) : bool =
        st = RoutingSolver.Optimal orelse st = RoutingSolver.Success
        orelse st = RoutingSolver.PartialLocalOptNotReached

      fun checkRoutingVerified (m : RoutingModel.t, sol : RoutingSolver.solution) : bool =
        let
          val rep1 = RoutingChecker.verifyWithSchedules (m, #routes sol, #schedules sol)
          val rep2 = RoutingChecker.verify (m, #routes sol)
        in
          isRoutingOkSt (#status sol)
          andalso #feasible rep1 andalso #feasible rep2
          andalso (case #costs rep1 of SOME cb => #totalCost cb = #totalCost sol | NONE => false)
        end

      fun mkDistModel (nv : int, depot : int, mat : int list list) : RoutingIndex.t * RoutingModel.t =
        let
          val n = List.length mat
          val vm = Vector.fromList (List.map (fn row => Vector.fromList (List.map ii row)) mat)
          val idx = RoutingIndex.create {numNodes = n, numVehicles = nv, depot = depot}
          fun arc (a, b) = Vector.sub (Vector.sub (vm, RoutingIndex.indexToNode (idx, a)),
                                       RoutingIndex.indexToNode (idx, b))
          val m = RoutingModel.setArcCostEvaluatorOfAllVehicles arc (RoutingModel.empty idx)
        in (idx, m) end

      (* Tier 4 + Tier 3: All golden benchmark fixtures in p5_routing.tsv *)
      val () =
        case readTsvRows "p5_routing.tsv" of
          NONE => recordCheck (c, "p5-routing/golden/load", false, "missing p5_routing.tsv")
        | SOME rows =>
            List.app (fn cols =>
              case cols of
                [id, kind, _, optS, maxHeurS, payload, _] =>
                  let
                    val txt = replaceCharWithStr (#"|", "\n", payload) ^ "\n"
                    val optCost = parseIntInfOrZero optS
                    val maxHeur = parseIntInfOrZero maxHeurS
                    val m =
                      case kind of
                        "tsplib" => RoutingCodec.parseTsplib RoutingLimits.default txt
                      | "cvrplib" => RoutingCodec.parseCvrplib RoutingLimits.default NONE txt
                      | "solomon" => RoutingCodec.parseSolomon RoutingLimits.default txt
                      | "lilim" => RoutingCodec.parseLiLim RoutingLimits.default txt
                      | "tsptw" => RoutingCodec.parseTsptw RoutingLimits.default txt
                      | "carp" => RoutingCodec.parseCarp RoutingLimits.default txt
                      | _ => RoutingCodec.parseTsplib RoutingLimits.default txt
                    val solH = RoutingSolver.solve RoutingSolver.defaultParameters m
                    val hOk =
                      checkRoutingVerified (m, solH)
                      andalso IntInf.>= (#totalCost solH, optCost)
                      andalso IntInf.<= (#totalCost solH, maxHeur)
                    (* Run exact CP-SAT subsolver on compact benchmark classes *)
                    val satOk =
                      if kind = "tsplib" orelse kind = "cvrplib" orelse kind = "tsptw" orelse kind = "carp" then
                        let val solE = RoutingSat.solveExact RoutingSat.defaultOptions m
                        in
                          #status solE = RoutingSolver.Optimal
                          andalso #totalCost solE = optCost
                          andalso checkRoutingVerified (m, solE)
                        end
                      else true
                    val rtOk =
                      let
                        val fmt = RoutingCodec.formatSolution (m, solH)
                        val parsed = RoutingCodec.parseSolution RoutingLimits.default (RoutingModel.index m) fmt
                      in
                        #feasible (RoutingChecker.verify (m, #routes parsed))
                        andalso #reportedCost parsed = SOME (#totalCost solH)
                      end
                  in
                    recordCheck (c, "p5-routing/tier3-4/" ^ id, hOk andalso satOk andalso rtOk,
                      "heur=" ^ intInfAscii (#totalCost solH) ^ " opt=" ^ intInfAscii optCost
                      ^ " satOk=" ^ Bool.toString satOk)
                  end
              | _ => ()) rows

      (* Build canonical 5-model differential suite for Tier 3 + Tier 1 OR-Tools pywrapcp *)
      (* M1: 5-node metric TSP (exact opt = 23) *)
      val tspMat5 = [
        [0, 5, 7, 5, 4],
        [5, 0, 5, 7, 4],
        [7, 5, 0, 5, 4],
        [5, 7, 5, 0, 4],
        [4, 4, 4, 4, 0]
      ]
      val (_, mTsp5) = mkDistModel (1, 0, tspMat5)

      (* M2: 5-node 2-veh CVRP cap=10, fixed costs [10, 15] -> exact opt = 43 *)
      val cvrpMat5 = [
        [ 0,  2,  4,  3,  5],
        [ 2,  0,  2, 10, 10],
        [ 4,  2,  0, 10, 10],
        [ 3, 10, 10,  0,  2],
        [ 5, 10, 10,  2,  0]
      ]
      val (idxCvrp, mCvrp0) = mkDistModel (2, 0, cvrpMat5)
      val cvrpDems = Vector.fromList [z0, ii 4, ii 5, ii 4, ii 5]
      val mCvrp5 =
        RoutingModel.addDimension {
          name = "Capacity",
          transit = fn (a, _) => Vector.sub (cvrpDems, RoutingIndex.indexToNode (idxCvrp, a)),
          slackMax = z0, capacity = ii 10, fixStartCumulToZero = true
        }
        (RoutingModel.setVehicleFixedCost (1, ii 15)
        (RoutingModel.setVehicleFixedCost (0, ii 10) mCvrp0))

      (* M3: 4-node 1-veh VRPTW -> unique optimal route 0->1->2->3->0, cost = 22 *)
      val vrptwMat4 = [
        [ 0,  5, 12,  8],
        [ 5,  0,  4,  9],
        [12,  4,  0,  5],
        [ 8,  9,  5,  0]
      ]
      val (idxTw, mTw0) = mkDistModel (1, 0, vrptwMat4)
      val twI1 = valOf (RoutingIndex.nodeToIndex (idxTw, 1))
      val twI2 = valOf (RoutingIndex.nodeToIndex (idxTw, 2))
      val twI3 = valOf (RoutingIndex.nodeToIndex (idxTw, 3))
      val mVrptw4 =
        RoutingModel.setCumulRange ("Time", twI3, ii 13, ii 22)
        (RoutingModel.setCumulRange ("Time", twI2, ii 8, ii 15)
        (RoutingModel.setCumulRange ("Time", twI1, ii 4, ii 8)
        (RoutingModel.addDimension {
          name = "Time",
          transit = fn (a, b) => RoutingModel.arcCost (mTw0, 0, a, b),
          slackMax = ii 100, capacity = ii 100, fixStartCumulToZero = true
        } mTw0)))

      (* M4: 5-node 2-veh PDPTW pairs (1->2, 3->4), cap=7 -> exact opt = 23 *)
      val pdpMat5 = [
        [0, 4, 8, 5, 9],
        [4, 0, 5, 3, 7],
        [8, 5, 0, 6, 4],
        [5, 3, 6, 0, 4],
        [9, 7, 4, 4, 0]
      ]
      val (idxPd, mPd0) = mkDistModel (2, 0, pdpMat5)
      val pdP1 = valOf (RoutingIndex.nodeToIndex (idxPd, 1))
      val pdD1 = valOf (RoutingIndex.nodeToIndex (idxPd, 2))
      val pdP2 = valOf (RoutingIndex.nodeToIndex (idxPd, 3))
      val pdD2 = valOf (RoutingIndex.nodeToIndex (idxPd, 4))
      val pdDems = Vector.fromList [z0, ii 3, ii ~3, ii 4, ii ~4]
      val mPdp5 =
        RoutingModel.addPickupAndDelivery {pickup = pdP2, delivery = pdD2, policy = RoutingModel.PdNoOrder}
        (RoutingModel.addPickupAndDelivery {pickup = pdP1, delivery = pdD1, policy = RoutingModel.PdNoOrder}
        (RoutingModel.addDimension {
          name = "Capacity",
          transit = fn (a, _) => Vector.sub (pdDems, RoutingIndex.indexToNode (idxPd, a)),
          slackMax = z0, capacity = ii 7, fixStartCumulToZero = true
        } mPd0))

      (* M5: 4-node 1-veh disjunction drop penalty 5 vs detour 100 -> exact opt = 17 *)
      val disjMat4 = [
        [  0,   3,   4, 100],
        [  3,   0,   5, 100],
        [  4,   5,   0, 100],
        [100, 100, 100,   0]
      ]
      val (idxDj, mDj0) = mkDistModel (1, 0, disjMat4)
      val djI3 = valOf (RoutingIndex.nodeToIndex (idxDj, 3))
      val mDisj4 =
        RoutingModel.addDisjunction {indices = [djI3], penalty = SOME (ii 5), maxCardinality = 1} mDj0

      (* Tier 3 exact verification via RoutingSat & RoutingSolver on all 5 canonical models *)
      val () =
        List.app (fn (lbl, m, wantOpt) =>
          let
            val sE = RoutingSat.solveExact RoutingSat.defaultOptions m
            val sH = RoutingSolver.solve RoutingSolver.defaultParameters m
          in
            recordCheck (c, "p5-routing/tier3/exact-and-heur/" ^ lbl,
              #status sE = RoutingSolver.Optimal andalso #totalCost sE = ii wantOpt
              andalso checkRoutingVerified (m, sE)
              andalso checkRoutingVerified (m, sH)
              andalso IntInf.>= (#totalCost sH, ii wantOpt),
              "sat=" ^ intInfAscii (#totalCost sE) ^ " heur=" ^ intInfAscii (#totalCost sH)
              ^ " exp=" ^ Int.toString wantOpt)
          end) [
            ("TSP5", mTsp5, 23),
            ("CVRP5_Fixed", mCvrp5, 43),
            ("VRPTW4", mVrptw4, 22),
            ("PDPTW5", mPdp5, 23),
            ("DISJ4_Drop5", mDisj4, 17)
          ]

      (* Tier 3: Multi-depot + Driver Breaks + LIFO/FIFO P&D checker + RoutingProto + OrToolsRouting *)
      val () =
        let
          (* Driver break check *)
          val brk : RoutingModel.break_interval = {
            name = "lunch", startMin = ii 6, startMax = ii 12, duration = ii 2, isOptional = false
          }
          val mBrk = RoutingModel.setBreaksOfVehicle ("Time", 0, [brk]) mVrptw4
          val sBrk = RoutingSolver.solve RoutingSolver.defaultParameters mBrk
          val brkOk = checkRoutingVerified (mBrk, sBrk)

          (* LIFO vs FIFO checker check *)
          val mLifo = RoutingModel.setPickupAndDeliveryPolicyOfAllVehicles RoutingModel.PdLifo mPdp5
          val mFifo = RoutingModel.setPickupAndDeliveryPolicyOfAllVehicles RoutingModel.PdFifo mPdp5
          val lifoFifoOk =
            #feasible (RoutingChecker.verify (mLifo, Vector.fromList [[pdP1, pdP2, pdD2, pdD1], []]))
            andalso not (#feasible (RoutingChecker.verify (mLifo, Vector.fromList [[pdP1, pdP2, pdD1, pdD2], []])))
            andalso #feasible (RoutingChecker.verify (mFifo, Vector.fromList [[pdP1, pdP2, pdD1, pdD2], []]))
            andalso not (#feasible (RoutingChecker.verify (mFifo, Vector.fromList [[pdP1, pdP2, pdD2, pdD1], []])))

          (* Multi-depot CVRP check *)
          val idxMd = RoutingIndex.createWithDepots {
            numNodes = 4, numVehicles = 2,
            starts = Vector.fromList [0, 1], ends = Vector.fromList [0, 1]
          }
          val mdMat = Vector.fromList (List.map (fn r => Vector.fromList (List.map ii r)) [
            [0, 10, 2, 9], [10, 0, 9, 2], [2, 9, 0, 8], [9, 2, 8, 0]
          ])
          val mMd =
            RoutingModel.setArcCostEvaluatorOfAllVehicles
              (fn (a, b) => Vector.sub (Vector.sub (mdMat, RoutingIndex.indexToNode (idxMd, a)),
                                        RoutingIndex.indexToNode (idxMd, b)))
              (RoutingModel.empty idxMd)
          val sMd = RoutingSat.solveExact RoutingSat.defaultOptions mMd
          val mdOk = #status sMd = RoutingSolver.Optimal andalso #totalCost sMd = ii 8 andalso checkRoutingVerified (mMd, sMd)

          (* RoutingProto round-trip *)
          val pBytes = RoutingProto.encodeSearchParameters RoutingSolver.defaultParameters
          val pDec = RoutingProto.decodeSearchParameters RoutingLimits.default pBytes
          val protoOk =
            #firstSolution pDec = #firstSolution RoutingSolver.defaultParameters
            andalso #metaheuristic pDec = #metaheuristic RoutingSolver.defaultParameters

          (* OrToolsRouting compat facade *)
          val mgr = OrToolsRouting.createIndexManager {numNodes = 4, numVehicles = 1, depot = 0}
          val rm0 = OrToolsRouting.createModel mgr
          val dmVec = Vector.fromList (List.map (fn r => Vector.fromList (List.map ii r)) disjMat4)
          val (cbId, rm1) = OrToolsRouting.registerTransitCallback
            (fn (a, b) => Vector.sub (Vector.sub (dmVec, OrToolsRouting.indexToNode (mgr, a)),
                                      OrToolsRouting.indexToNode (mgr, b))) rm0
          val rm2 = OrToolsRouting.setArcCostEvaluatorOfAllVehicles cbId rm1
          val rm3 = OrToolsRouting.addDisjunction {
            indices = [valOf (OrToolsRouting.nodeToIndex (mgr, 3))], penalty = SOME (ii 5), maxCardinality = 1
          } rm2
          val asn = OrToolsRouting.solveWithParameters (OrToolsRouting.defaultRoutingSearchParameters ()) rm3
          val compatOk =
            isRoutingOkSt (OrToolsRouting.status asn)
            andalso OrToolsRouting.objectiveValue asn = ii 17
            andalso List.length (OrToolsRouting.unperformed asn) = 1
        in
          recordCheck (c, "p5-routing/tier3/breaks-lifo-multidepot-proto-compat",
            brkOk andalso lifoFifoOk andalso mdOk andalso protoOk andalso compatOk,
            "brk=" ^ Bool.toString brkOk ^ " lifo=" ^ Bool.toString lifoFifoOk
            ^ " md=" ^ Bool.toString mdOk ^ " proto=" ^ Bool.toString protoOk
            ^ " compat=" ^ Bool.toString compatOk)
        end

      (* Tier 1: Live Google OR-Tools pywrapcp.RoutingModel + RoutingSearchParameters proto *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p5-routing/tier1-ortools-pywrapcp", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pParamPath = writePbFile (c, "p5_params.pb",
              RoutingProto.encodeSearchParameters RoutingSolver.defaultParameters)
            val pyLines = [
              "from ortools.constraint_solver import pywrapcp, routing_enums_pb2, routing_parameters_pb2",
              "def mk_params(strat=routing_enums_pb2.FirstSolutionStrategy.PATH_CHEAPEST_ARC):",
              "  p = pywrapcp.DefaultRoutingSearchParameters()",
              "  p.first_solution_strategy = strat",
              "  p.local_search_metaheuristic = routing_enums_pb2.LocalSearchMetaheuristic.GUIDED_LOCAL_SEARCH",
              "  p.time_limit.seconds = 0",
              "  p.time_limit.nanos = 150000000",
              "  return p",
              "# 1. TSP5",
              "m1 = [[0,5,7,5,4],[5,0,5,7,4],[7,5,0,5,4],[5,7,5,0,4],[4,4,4,4,0]]",
              "mgr = pywrapcp.RoutingIndexManager(5, 1, 0); rt = pywrapcp.RoutingModel(mgr)",
              "cb = rt.RegisterTransitCallback(lambda a, b: m1[mgr.IndexToNode(a)][mgr.IndexToNode(b)])",
              "rt.SetArcCostEvaluatorOfAllVehicles(cb)",
              "s1 = rt.SolveWithParameters(mk_params())",
              "print('ORT_RT_TSP5|' + str(s1.ObjectiveValue() if s1 else -1))",
              "# 2. CVRP5 with fixed costs [10, 15]",
              "m2 = [[0,2,4,3,5],[2,0,2,10,10],[4,2,0,10,10],[3,10,10,0,2],[5,10,10,2,0]]",
              "d2 = [0, 4, 5, 4, 5]",
              "mgr = pywrapcp.RoutingIndexManager(5, 2, 0); rt = pywrapcp.RoutingModel(mgr)",
              "cb = rt.RegisterTransitCallback(lambda a, b: m2[mgr.IndexToNode(a)][mgr.IndexToNode(b)])",
              "rt.SetArcCostEvaluatorOfAllVehicles(cb)",
              "rt.SetFixedCostOfVehicle(10, 0); rt.SetFixedCostOfVehicle(15, 1)",
              "dcb = rt.RegisterUnaryTransitCallback(lambda a: d2[mgr.IndexToNode(a)])",
              "rt.AddDimension(dcb, 0, 10, True, 'Capacity')",
              "s2 = rt.SolveWithParameters(mk_params())",
              "print('ORT_RT_CVRP5|' + str(s2.ObjectiveValue() if s2 else -1))",
              "# 3. VRPTW4",
              "m3 = [[0,5,12,8],[5,0,4,9],[12,4,0,5],[8,9,5,0]]",
              "tw3 = [(0,100),(4,8),(8,15),(13,22)]",
              "mgr = pywrapcp.RoutingIndexManager(4, 1, 0); rt = pywrapcp.RoutingModel(mgr)",
              "cb = rt.RegisterTransitCallback(lambda a, b: m3[mgr.IndexToNode(a)][mgr.IndexToNode(b)])",
              "rt.SetArcCostEvaluatorOfAllVehicles(cb)",
              "rt.AddDimension(cb, 100, 100, True, 'Time')",
              "td = rt.GetDimensionOrDie('Time')",
              "for nd, (lo, hi) in enumerate(tw3):",
              "  if nd > 0: td.CumulVar(mgr.NodeToIndex(nd)).SetRange(lo, hi)",
              "s3 = rt.SolveWithParameters(mk_params())",
              "print('ORT_RT_VRPTW4|' + str(s3.ObjectiveValue() if s3 else -1))",
              "# 4. PDPTW5",
              "m4 = [[0,4,8,5,9],[4,0,5,3,7],[8,5,0,6,4],[5,3,6,0,4],[9,7,4,4,0]]",
              "d4 = [0, 3, -3, 4, -4]",
              "mgr = pywrapcp.RoutingIndexManager(5, 2, 0); rt = pywrapcp.RoutingModel(mgr)",
              "cb = rt.RegisterTransitCallback(lambda a, b: m4[mgr.IndexToNode(a)][mgr.IndexToNode(b)])",
              "rt.SetArcCostEvaluatorOfAllVehicles(cb)",
              "rt.AddDimension(cb, 0, 1000, True, 'Dist')",
              "dd = rt.GetDimensionOrDie('Dist')",
              "dcb = rt.RegisterUnaryTransitCallback(lambda a: d4[mgr.IndexToNode(a)])",
              "rt.AddDimension(dcb, 0, 7, True, 'Cap')",
              "for p_nd, d_nd in [(1, 2), (3, 4)]:",
              "  pi, di = mgr.NodeToIndex(p_nd), mgr.NodeToIndex(d_nd)",
              "  rt.AddPickupAndDelivery(pi, di)",
              "  rt.solver().Add(rt.VehicleVar(pi) == rt.VehicleVar(di))",
              "  rt.solver().Add(dd.CumulVar(pi) <= dd.CumulVar(di))",
              "s4 = rt.SolveWithParameters(mk_params(routing_enums_pb2.FirstSolutionStrategy.PARALLEL_CHEAPEST_INSERTION))",
              "print('ORT_RT_PDPTW5|' + str(s4.ObjectiveValue() if s4 else -1))",
              "# 5. Disjunction drop penalty 5",
              "m5 = [[0,3,4,100],[3,0,5,100],[4,5,0,100],[100,100,100,0]]",
              "mgr = pywrapcp.RoutingIndexManager(4, 1, 0); rt = pywrapcp.RoutingModel(mgr)",
              "cb = rt.RegisterTransitCallback(lambda a, b: m5[mgr.IndexToNode(a)][mgr.IndexToNode(b)])",
              "rt.SetArcCostEvaluatorOfAllVehicles(cb)",
              "rt.AddDisjunction([mgr.NodeToIndex(3)], 5)",
              "s5 = rt.SolveWithParameters(mk_params())",
              "print('ORT_RT_DISJ4|' + str(s5.ObjectiveValue() if s5 else -1))",
              "# 6. RoutingSearchParameters binary proto wire parse",
              "with open(" ^ pyQuoteStr pParamPath ^ ", 'rb') as f: raw_p = f.read()",
              "rsp = routing_parameters_pb2.RoutingSearchParameters(); rsp.ParseFromString(raw_p)",
              "print('ORT_RT_PROTO|ok')"
            ]
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p5_routing_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p5-routing/tier1-ortools-exec", false, msg)
            else
              (List.app (fn (lbl, key, want) =>
                 recordCheck (c, "p5-routing/tier1-ortools/" ^ lbl,
                   findKv (kvs, key) = SOME want,
                   "ortools=" ^ Option.getOpt (findKv (kvs, key), "NONE") ^ " rune=" ^ want)) [
                 ("TSP5", "ORT_RT_TSP5", "23"),
                 ("CVRP5_Fixed", "ORT_RT_CVRP5", "43"),
                 ("VRPTW4", "ORT_RT_VRPTW4", "22"),
                 ("PDPTW5", "ORT_RT_PDPTW5", "23"),
                 ("DISJ4_Drop5", "ORT_RT_DISJ4", "17"),
                 ("SearchParamsProto", "ORT_RT_PROTO", "ok")
               ])
          end

      (* Tier 2: NetworkX metric TSP & shortest-path verification *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) then
          recordSkippedOracle (c, "p5-routing/tier2-nx", #note (#pythonSci (#oracles c)))
        else
          let
            val pyLines = [
              "import itertools, networkx as nx",
              "def exact_tsp_nx(mat):",
              "  n = len(mat); G = nx.Graph()",
              "  for i in range(n):",
              "    for j in range(i+1, n): G.add_edge(i, j, weight=mat[i][j])",
              "  best = min(sum(G[a][b]['weight'] for a, b in zip((0,)+p, p+(0,))) for p in itertools.permutations(range(1, n)))",
              "  ap = nx.approximation.traveling_salesman_problem(G, cycle=True)",
              "  ap_c = sum(G[ap[k]][ap[k+1]]['weight'] for k in range(len(ap)-1))",
              "  return best, ap_c",
              "b4, a4 = exact_tsp_nx([[0,3,5,4],[3,0,4,5],[5,4,0,3],[4,5,3,0]])",
              "b5, a5 = exact_tsp_nx([[0,5,7,5,4],[5,0,5,7,4],[7,5,0,5,4],[5,7,5,0,4],[4,4,4,4,0]])",
              "print(f'NX_TSP4|{b4}|{a4 >= b4}')",
              "print(f'NX_TSP5|{b5}|{a5 >= b5}')"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p5_routing_nx", pyLines)
          in
            if not okRun then
              recordCheck (c, "p5-routing/tier2-nx-exec", false, msg)
            else
              recordCheck (c, "p5-routing/tier2-nx/tsp4-tsp5",
                findKv (kvs, "NX_TSP4") = SOME "14|True"
                andalso findKv (kvs, "NX_TSP5") = SOME "23|True",
                "tsp4=" ^ Option.getOpt (findKv (kvs, "NX_TSP4"), "NONE")
                ^ " tsp5=" ^ Option.getOpt (findKv (kvs, "NX_TSP5"), "NONE"))
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 13: p6-combopt (Knapsack 6-Algos, SetCover+CFT, Arc-Flow/2D-BP,  *)
  (*           JSSP/FJSSP/RCPSP/Course, QAP vs OR-Tools, SciPy, and Z3)     *)
  (* ====================================================================== *)

  fun suiteP6Combopt (c : ctx) : unit =
    let
      val rows =
        case readTsvRows "p6_combopt.tsv" of
          NONE => (recordCheck (c, "p6-combopt/golden/load", false, "missing p6_combopt.tsv"); [])
        | SOME rs => rs

      fun findRow (id : string) : string list option =
        List.find (fn cols => case cols of (k :: _) => k = id | [] => false) rows

      (* 1. Knapsack 1D (all 6 OR-Tools algorithms + Milp + Auto) & 2D *)
      val knap1d : Knapsack.problem = {
        profits = Vector.fromList (List.map ii [360, 83, 59, 130, 431, 67, 230, 52, 93, 125, 670, 892]),
        weights = Vector.fromList [Vector.fromList (List.map ii [7, 0, 30, 22, 80, 94, 11, 81, 70, 64, 59, 18])],
        capacities = Vector.fromList [ii 250]
      }
      val knap2d : Knapsack.problem = {
        profits = Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
        weights = Vector.fromList [
          Vector.fromList (List.map ii [1, 2, 3, 4, 5, 6, 7, 8, 9]),
          Vector.fromList (List.map ii [1, 1, 1, 1, 1, 1, 1, 1, 1])
        ],
        capacities = Vector.fromList [ii 34, ii 4]
      }
      val () =
        let
          val algs1d = [
            Knapsack.BruteForce, Knapsack.BranchAndBound64, Knapsack.DynamicProgramming,
            Knapsack.DivideAndConquer, Knapsack.MultiDimBranchAndBound, Knapsack.CpSat,
            Knapsack.Milp, Knapsack.Auto
          ]
          val all1dOk = List.all (fn a =>
            let
              val s = Knapsack.solve {algorithm = a, useReduction = true, maxNodes = 200000, limits = CombOptLimits.default} knap1d
              val rep = Knapsack.checkSolution (knap1d, #selected s)
            in #status s = Knapsack.Optimal andalso #profit s = ii 2855 andalso #feasible rep andalso #profit rep = ii 2855 end) algs1d
          val algs2d = [Knapsack.MultiDimBranchAndBound, Knapsack.CpSat, Knapsack.Milp, Knapsack.Auto]
          val all2dOk = List.all (fn a =>
            let
              val s = Knapsack.solve {algorithm = a, useReduction = true, maxNodes = 50000, limits = CombOptLimits.default} knap2d
              val rep = Knapsack.checkSolution (knap2d, #selected s)
            in #status s = Knapsack.Optimal andalso #profit s = ii 30 andalso #feasible rep andalso #profit rep = ii 30 end) algs2d
          val gOk = Option.isSome (findRow "CO_Knap1D_12") andalso Option.isSome (findRow "CO_Knap2D_9")
        in
          recordCheck (c, "p6-combopt/tier3-4/knapsack-all6-1d-and-2d",
            gOk andalso all1dOk andalso all2dOk,
            "1D(all 8)=2855 2D(all 4)=30")
        end

      (* 2. SetCover (Beasley OR-Library 6x7): Greedy/GLS/Tabu/CFT/ExactMilp/ExactCpSat *)
      val scModel =
        case findRow "CO_SetCover_Beasley6x7" of
          SOME [_, _, _, _, payload, _] =>
            CombOptCodec.parseSetCoverOrlib CombOptLimits.default (replaceCharWithStr (#"|", "\n", payload) ^ "\n")
        | _ => SetCover.empty ()
      val () =
        let
          fun runSc k =
            SetCover.solve {
              solver = k, maxIterations = 250, glsLambda = 0.25, tabuTenure = 5,
              pruneAfter = true, cft = SetCover.defaultCftOptions, limits = CombOptLimits.default
            } scModel
          val sMip = runSc SetCover.ExactMilp
          val sCp = runSc SetCover.ExactCpSat
          val sCft = runSc SetCover.Cft
          val heurs = [SetCover.Greedy, SetCover.LazyElementDegree, SetCover.GuidedLocalSearch,
                       SetCover.GuidedTabuSearch, SetCover.Cft]
          val heursOk = List.all (fn k =>
            let
              val s = runSc k
              val rep = SetCover.checkSolution (scModel, #selected s)
            in #feasible rep andalso realApprox (1.0e~6, #cost s, #cost rep) andalso #cost s + 1.0e~6 >= 8.0 end) heurs
          val scRt = CombOptProto.decodeSetCoverProto CombOptLimits.default (CombOptProto.encodeSetCoverProto scModel)
        in
          recordCheck (c, "p6-combopt/tier3-4/CO_SetCover_Beasley6x7",
            #status sMip = SetCover.Optimal andalso realApprox (1.0e~6, #cost sMip, 8.0)
            andalso #status sCp = SetCover.Optimal andalso realApprox (1.0e~6, #cost sCp, 8.0)
            andalso #lowerBound sCft <= 8.0 + 1.0e~6 andalso #cost sCft + 1.0e~6 >= #lowerBound sCft
            andalso heursOk
            andalso SetCover.numElements scRt = 6 andalso SetCover.numSubsets scRt = 7,
            "opt=8.0 cftLB=" ^ realAscii (#lowerBound sCft) ^ " cftCost=" ^ realAscii (#cost sCft))
        end

      (* 3. BinPack: Brandao-Pedroso Arc-Flow VBP (1D & 2D optional) + 2D Orthogonal Packing *)
      val vbp1d =
        case findRow "CO_Vbp1D" of
          SOME [_, _, _, _, payload, _] =>
            CombOptCodec.parseVbp CombOptLimits.default (replaceCharWithStr (#"|", "\n", payload) ^ "\n")
        | _ => {name = "empty", resourceCapacity = Vector.fromList [ii 1], resourceNames = Vector.fromList [],
                items = Vector.fromList [], maxBins = 0, costPerBin = NONE}
      val vbp2dOpt : BinPack.vbp_problem = {
        name = "vbp2d_opt",
        resourceCapacity = Vector.fromList [ii 10, ii 10],
        resourceNames = Vector.fromList ["cpu", "ram"],
        items = Vector.fromList [
          {name = "cpu_heavy", resourceUsage = Vector.fromList [ii 7, ii 2], numCopies = 2,
           numOptionalCopies = 0, maxCopiesPerBin = 1, penaltyPerMissingCopy = 0.0},
          {name = "ram_heavy", resourceUsage = Vector.fromList [ii 2, ii 7], numCopies = 2,
           numOptionalCopies = 1, maxCopiesPerBin = 1, penaltyPerMissingCopy = 0.5}
        ],
        maxBins = 0,
        costPerBin = SOME 1.0
      }
      val pack2dProb : BinPack.pack2d_problem = {
        name = "tile6x6", binWidth = ii 6, binHeight = ii 6,
        items = Vector.fromList [
          {shapes = Vector.fromList [{width = ii 4, height = ii 4}], value = z1, demand = 1},
          {shapes = Vector.fromList [{width = ii 6, height = ii 2}, {width = ii 2, height = ii 6}], value = z1, demand = 1},
          {shapes = Vector.fromList [{width = ii 4, height = ii 2}], value = z1, demand = 1}
        ],
        maxBins = SOME 2
      }
      val () =
        let
          val s1Cp = BinPack.solveVbp {backend = BinPack.VbpCpSat, limits = CombOptLimits.default} vbp1d
          val s1Mip = BinPack.solveVbp {backend = BinPack.VbpMilp, limits = CombOptLimits.default} vbp1d
          val s2d = BinPack.solveVbp BinPack.defaultVbpOptions vbp2dOpt
          val sp2d = BinPack.solve2d BinPack.defaultPack2dOptions pack2dProb
          val vbpRt = CombOptProto.decodeVbpProblem CombOptLimits.default (CombOptProto.encodeVbpProblem vbp2dOpt)
          val p2dRt = CombOptProto.decodePack2dProblem CombOptLimits.default (CombOptProto.encodePack2dProblem pack2dProb)
        in
          recordCheck (c, "p6-combopt/tier3-4/binpack-vbp-and-2d",
            #status s1Cp = BinPack.Optimal andalso #numBinsUsed s1Cp = 3
            andalso #feasible (BinPack.checkVbpSolution (vbp1d, #bins s1Cp))
            andalso #status s1Mip = BinPack.Optimal andalso #numBinsUsed s1Mip = 3
            andalso #status s2d = BinPack.Optimal andalso #numBinsUsed s2d = 2
            andalso realApprox (1.0e~6, #objectiveValue s2d, 2.5)
            andalso #feasible (BinPack.checkVbpSolution (vbp2dOpt, #bins s2d))
            andalso #status sp2d = BinPack.Optimal andalso #numBinsUsed sp2d = 1
            andalso #feasible (BinPack.check2dSolution (pack2dProb, #placements sp2d))
            andalso Vector.length (#items vbpRt) = 2 andalso #binWidth p2dRt = ii 6,
            "vbp1d=3 vbp2d=2.5 pack2d=1")
        end

      (* 4. Schedule: JSSP 3x3, FJSSP, PSPLIB multi-mode RCPSP, Course Scheduling *)
      val jssp3x3 =
        case findRow "CO_Jssp3x3" of
          SOME [_, _, _, _, payload, _] =>
            CombOptCodec.parseJssp CombOptLimits.default (replaceCharWithStr (#"|", "\n", payload) ^ "\n")
        | _ => CombOptCodec.parseJssp CombOptLimits.default "instance empty\n1 1\n0 1\n"
      val rcpspMm4 =
        case findRow "CO_RcpspPsplibMm4" of
          SOME [_, _, _, _, payload, _] =>
            CombOptCodec.parseRcpspPsplib CombOptLimits.default (replaceCharWithStr (#"|", "\n", payload) ^ "\n")
        | _ => CombOptCodec.parseRcpspPatterson CombOptLimits.default "2 1\n1\n0 0 1 2\n0 0 0\n"
      val () =
        let
          val sJ = Schedule.solveJobShop Schedule.defaultOptions jssp3x3
          val rJ = Schedule.checkJobShopSolution (jssp3x3, sJ)
          val fProb = CombOptCodec.parseFjssp CombOptLimits.default "2 2\n2 2 1 3 2 2 1 2 3\n2 1 1 2 2 1 2 2 4\n"
          val sF = Schedule.solveJobShop Schedule.defaultOptions fProb
          val rF = Schedule.checkJobShopSolution (fProb, sF)
          val sR = Schedule.solveRcpsp Schedule.defaultOptions rcpspMm4
          val rR = Schedule.checkRcpspSolution (rcpspMm4, sR)
          val courseProb : Schedule.course_problem = {
            displayName = "mini_school", daysCount = 3, dailyTimeSlotCount = 2,
            courses = Vector.fromList [
              {displayName = "Math", meetingsCount = 2, maxCapacity = 2, minCapacity = 1,
               consecutiveSlotsCount = 1, teacherIndices = Vector.fromList [0],
               teacherSectionCounts = Vector.fromList [1], roomIndices = Vector.fromList [0, 1]},
              {displayName = "Physics", meetingsCount = 1, maxCapacity = 2, minCapacity = 1,
               consecutiveSlotsCount = 2, teacherIndices = Vector.fromList [1],
               teacherSectionCounts = Vector.fromList [1], roomIndices = Vector.fromList [0]}
            ],
            teachers = Vector.fromList [
              {displayName = "T_Math", restrictedTimeSlots = Vector.fromList [1]},
              {displayName = "T_Phys", restrictedTimeSlots = Vector.fromList [0]}
            ],
            students = Vector.fromList [
              {displayName = "Alice", courseIndices = Vector.fromList [0, 1]},
              {displayName = "Bob", courseIndices = Vector.fromList [0]}
            ],
            rooms = Vector.fromList [{displayName = "Lab", capacity = 2}, {displayName = "Small", capacity = 1}]
          }
          val sC = Schedule.solveCourse Schedule.defaultOptions courseProb
          val rC = Schedule.checkCourseSolution (courseProb, sC)
          val jRt = CombOptProto.decodeJsspProblem CombOptLimits.default (CombOptProto.encodeJsspProblem jssp3x3)
          val rcRt = CombOptProto.decodeRcpspProblem CombOptLimits.default (CombOptProto.encodeRcpspProblem rcpspMm4)
          val cRt = CombOptProto.decodeCourseModel CombOptLimits.default (CombOptProto.encodeCourseModel courseProb)
        in
          recordCheck (c, "p6-combopt/tier3-4/schedule-jssp-fjssp-rcpsp-course",
            #status sJ = Schedule.Optimal andalso #makespan sJ = ii 11 andalso #feasible rJ
            andalso #status sF = Schedule.Optimal andalso #feasible rF
            andalso #status sR = Schedule.Optimal andalso #makespan sR = ii 4 andalso #feasible rR
            andalso (#status sC = Schedule.Optimal orelse #status sC = Schedule.Feasible) andalso #feasible rC
            andalso Vector.length (#jobs jRt) = 3 andalso Vector.length (#tasks rcRt) = 4
            andalso #daysCount cRt = 3,
            "jssp=11 fjssp=" ^ intInfAscii (#makespan sF) ^ " rcpsp=4 course=ok")
        end

      (* 5. QAP: ExactCpSat == ExactMilp == RobustTabu == 36 *)
      val qap4 =
        case findRow "CO_Qap4" of
          SOME [_, _, _, _, payload, _] =>
            CombOptCodec.parseQap CombOptLimits.default (replaceCharWithStr (#"|", "\n", payload) ^ "\n")
        | _ => CombOptCodec.parseQap CombOptLimits.default "2\n0 1\n1 0\n0 1\n1 0\n"
      val () =
        let
          val sCp = Qap.solve {
            algorithm = Qap.ExactCpSat, maxIterations = 20000, tabuMinTenure = 0,
            tabuMaxTenure = 0, numRestarts = 1, limits = CombOptLimits.default
          } qap4
          val sMip = Qap.solve {
            algorithm = Qap.ExactMilp, maxIterations = 20000, tabuMinTenure = 0,
            tabuMaxTenure = 0, numRestarts = 1, limits = CombOptLimits.default
          } qap4
          val (sTabu, _) = Qap.solveWithRng {
            algorithm = Qap.RobustTabu, maxIterations = 300, tabuMinTenure = 0,
            tabuMaxTenure = 0, numRestarts = 3, limits = CombOptLimits.default
          } (Random.fromSeed 0w42) qap4
        in
          recordCheck (c, "p6-combopt/tier3-4/CO_Qap4",
            #status sCp = Qap.Optimal andalso #cost sCp = ii 36
            andalso #status sMip = Qap.Optimal andalso #cost sMip = ii 36
            andalso #cost sTabu = ii 36
            andalso #feasible (Qap.checkSolution (qap4, #permutation sCp))
            andalso #feasible (Qap.checkSolution (qap4, #permutation sTabu)),
            "cp=36 mip=36 tabu=" ^ intInfAscii (#cost sTabu))
        end

      (* 6. Tier 3: All 5 Pillar 6 Compat Facades parity *)
      val () =
        let
          val ks = OrToolsKnapsack.init {
            profits = #profits knap1d, weights = #weights knap1d, capacities = #capacities knap1d
          } (OrToolsKnapsack.create (OrToolsKnapsack.KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER, "ks_compat"))
          val kRes = OrToolsKnapsack.solve ks
          val kOk = OrToolsKnapsack.isSolutionOptimal kRes andalso OrToolsKnapsack.objectiveValue kRes = ii 2855

          val scSolC = OrToolsSetCover.solveMip scModel
          val scOk = #status scSolC = SetCover.Optimal andalso realApprox (1.0e~6, #cost scSolC, 8.0)
                     andalso #feasible (OrToolsSetCover.checkSolution (scModel, scSolC))

          val pkSolC = OrToolsPacking.solveVectorBinPackingWithArcFlow vbp1d
          val pk2dC = OrToolsPacking.solvePack2d pack2dProb
          val pkOk = #status pkSolC = BinPack.Optimal andalso #numBinsUsed pkSolC = 3
                     andalso #feasible (OrToolsPacking.checkVbpSolution (vbp1d, pkSolC))
                     andalso #status pk2dC = BinPack.Optimal andalso #numBinsUsed pk2dC = 1
                     andalso #feasible (OrToolsPacking.checkPack2dSolution (pack2dProb, pk2dC))

          val jSolC = OrToolsScheduling.solveJobShop jssp3x3
          val rSolC = OrToolsScheduling.solveRcpsp rcpspMm4
          val schOk = #status jSolC = Schedule.Optimal andalso #makespan jSolC = ii 11
                      andalso #feasible (OrToolsScheduling.checkJobShopSolution (jssp3x3, jSolC))
                      andalso #status rSolC = Schedule.Optimal andalso #makespan rSolC = ii 4
                      andalso #feasible (OrToolsScheduling.checkRcpspSolution (rcpspMm4, rSolC))

          val qSolC = OrToolsQap.solveExact qap4
          val qOk = #status qSolC = Qap.Optimal andalso #cost qSolC = ii 36
                    andalso #feasible (OrToolsQap.checkSolution (qap4, qSolC))
        in
          recordCheck (c, "p6-combopt/compat/all5-facades",
            kOk andalso scOk andalso pkOk andalso schOk andalso qOk,
            "ks=" ^ Bool.toString kOk ^ " sc=" ^ Bool.toString scOk
            ^ " pk=" ^ Bool.toString pkOk ^ " sch=" ^ Bool.toString schOk ^ " qap=" ^ Bool.toString qOk)
        end

      (* 7. Tier 1: OR-Tools Python KnapsackSolver (all 6 solvers), CP-SAT (SetCover/VBP/2D/JSSP/RCPSP/QAP) & set_cover *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#ortoolsPy (#oracles c))) then
          recordSkippedOracle (c, "p6-combopt/tier1-ortools", #note (#ortoolsPy (#oracles c)))
        else
          let
            val pyLines = pyCpCompatLines @ [
              "from ortools.algorithms.python import knapsack_solver as ks",
              "from ortools.set_cover.python import set_cover as ort_sc",
              "print('ORT_SC_MOD|' + ('ok' if ort_sc is not None else 'no'))",
              "# 1. All 6 OR-Tools KnapsackSolver types on 1D (2855) + 2D (30)",
              "p1 = [360,83,59,130,431,67,230,52,93,125,670,892]",
              "w1 = [[7,0,30,22,80,94,11,81,70,64,59,18]]",
              "c1 = [250]",
              "k1_solvers = [",
              "  ks.SolverType.KNAPSACK_BRUTE_FORCE_SOLVER,",
              "  ks.SolverType.KNAPSACK_64ITEMS_SOLVER,",
              "  ks.SolverType.KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER,",
              "  ks.SolverType.KNAPSACK_DIVIDE_AND_CONQUER_SOLVER,",
              "  ks.SolverType.KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER,",
              "  ks.SolverType.KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER,",
              "]",
              "k1_vals = []",
              "for st in k1_solvers:",
              "  slv = ks.KnapsackSolver(st, 'k1'); slv.init(p1, w1, c1); k1_vals.append(int(slv.solve()))",
              "print('ORT_K1D|' + ','.join(str(v) for v in k1_vals))",
              "p2 = [1,2,3,4,5,6,7,8,9]; w2 = [[1,2,3,4,5,6,7,8,9],[1]*9]; c2 = [34, 4]",
              "k2_vals = []",
              "for st in [ks.SolverType.KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER, ks.SolverType.KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER]:",
              "  slv = ks.KnapsackSolver(st, 'k2'); slv.init(p2, w2, c2); k2_vals.append(int(slv.solve()))",
              "print('ORT_K2D|' + ','.join(str(v) for v in k2_vals))",
              "# 2. SetCover exact via CP-SAT",
              "m = cp_model.CpModel()",
              "sc_costs = [4,5,3,3,2,4,6]",
              "sc_rows = [[0,2,6],[0,3,6],[0,1,4],[1,2,5],[1,3,5],[4,5,6]]",
              "sx = [cp_call(m, 'new_bool_var', 'NewBoolVar', f's{i}') for i in range(7)]",
              "for row in sc_rows: cp_call(m, 'add', 'Add', sum(sx[j] for j in row) >= 1)",
              "cp_call(m, 'minimize', 'Minimize', sum(sc_costs[j]*sx[j] for j in range(7)))",
              "s = cp_model.CpSolver(); cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_SC|' + str(cp_obj_val(s)))",
              "# 3. VBP 1D (3 bins) & 2D optional (cost 25 in 10x scale = 2.5)",
              "m = cp_model.CpModel()",
              "ws = [6,6,4,4,5,5]",
              "y = [cp_call(m, 'new_bool_var', 'NewBoolVar', f'b{b}') for b in range(6)]",
              "x = [[cp_call(m, 'new_bool_var', 'NewBoolVar', f'x{i}_{b}') for b in range(6)] for i in range(6)]",
              "for i in range(6): cp_call(m, 'add', 'Add', sum(x[i]) == 1)",
              "for b in range(6): cp_call(m, 'add', 'Add', sum(ws[i]*x[i][b] for i in range(6)) <= 10 * y[b])",
              "cp_call(m, 'minimize', 'Minimize', sum(y))",
              "s = cp_model.CpSolver(); cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_VBP1D|' + str(cp_obj_val(s)))",
              "# 4. 2D Pack tile6x6 (1 bin via rotation & NoOverlap2D)",
              "m = cp_model.CpModel()",
              "rot = cp_call(m, 'new_bool_var', 'NewBoolVar', 'rot')",
              "w1v = cp_call(m, 'new_int_var', 'NewIntVar', 2, 6, 'w1'); h1v = cp_call(m, 'new_int_var', 'NewIntVar', 2, 6, 'h1')",
              "cp_call(m, 'add', 'Add', w1v == 6 - 4 * rot); cp_call(m, 'add', 'Add', h1v == 2 + 4 * rot)",
              "xs = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 6, f'x{i}') for i in range(3)]",
              "ys = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 6, f'y{i}') for i in range(3)]",
              "xe = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 6, f'xe{i}') for i in range(3)]",
              "ye = [cp_call(m, 'new_int_var', 'NewIntVar', 0, 6, f'ye{i}') for i in range(3)]",
              "xis = [cp_call(m, 'new_interval_var', 'NewIntervalVar', xs[0], 4, xe[0], 'xi0'),",
              "       cp_call(m, 'new_interval_var', 'NewIntervalVar', xs[1], w1v, xe[1], 'xi1'),",
              "       cp_call(m, 'new_interval_var', 'NewIntervalVar', xs[2], 4, xe[2], 'xi2')]",
              "yis = [cp_call(m, 'new_interval_var', 'NewIntervalVar', ys[0], 4, ye[0], 'yi0'),",
              "       cp_call(m, 'new_interval_var', 'NewIntervalVar', ys[1], h1v, ye[1], 'yi1'),",
              "       cp_call(m, 'new_interval_var', 'NewIntervalVar', ys[2], 2, ye[2], 'yi2')]",
              "cp_call(m, 'add_no_overlap_2d', 'AddNoOverlap2D', xis, yis)",
              "s = cp_model.CpSolver(); st2d = cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_PACK2D|' + ('1' if st2d in (cp_model.OPTIMAL, cp_model.FEASIBLE) else '0'))",
              "# 5. Multi-mode RCPSP (makespan = 4)",
              "m = cp_model.CpModel()",
              "mk = cp_call(m, 'new_int_var', 'NewIntVar', 0, 20, 'mk')",
              "ivs, r_dems, n_terms = [], [], []",
              "for j in range(2):",
              "  sv = cp_call(m, 'new_int_var', 'NewIntVar', 0, 20, f'rs{j}')",
              "  m0 = cp_call(m, 'new_bool_var', 'NewBoolVar', f'm{j}_0')",
              "  m1 = cp_call(m, 'new_bool_var', 'NewBoolVar', f'm{j}_1')",
              "  cp_call(m, 'add_exactly_one', 'AddExactlyOne', [m0, m1])",
              "  ev0 = cp_call(m, 'new_int_var', 'NewIntVar', 0, 20, f're{j}_0')",
              "  ev1 = cp_call(m, 'new_int_var', 'NewIntVar', 0, 20, f're{j}_1')",
              "  ivs.append(cp_call(m, 'new_optional_interval_var', 'NewOptionalIntervalVar', sv, 2, ev0, m0, f'iv{j}_0'))",
              "  ivs.append(cp_call(m, 'new_optional_interval_var', 'NewOptionalIntervalVar', sv, 4, ev1, m1, f'iv{j}_1'))",
              "  r_dems.extend([3, 2]); n_terms.extend([4 * m0, 1 * m1])",
              "  cp_call(m, 'add', 'Add', ev0 <= mk).only_enforce_if(m0)",
              "  cp_call(m, 'add', 'Add', ev1 <= mk).only_enforce_if(m1)",
              "cp_call(m, 'add_cumulative', 'AddCumulative', ivs, r_dems, 4)",
              "cp_call(m, 'add', 'Add', sum(n_terms) <= 5)",
              "cp_call(m, 'minimize', 'Minimize', mk)",
              "s = cp_model.CpSolver(); cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_RCPSP4|' + str(cp_obj_val(s)))",
              "# 6. QAP4 exact (36)",
              "F = [[0,5,2,0],[5,0,3,1],[2,3,0,4],[0,1,4,0]]",
              "D = [[0,1,2,3],[1,0,1,2],[2,1,0,1],[3,2,1,0]]",
              "m = cp_model.CpModel()",
              "p = [[cp_call(m, 'new_bool_var', 'NewBoolVar', f'p{i}_{k}') for k in range(4)] for i in range(4)]",
              "for i in range(4): cp_call(m, 'add', 'Add', sum(p[i]) == 1)",
              "for k in range(4): cp_call(m, 'add', 'Add', sum(p[i][k] for i in range(4)) == 1)",
              "terms = []",
              "for i in range(4):",
              "  for j in range(4):",
              "    if F[i][j] == 0: continue",
              "    for k in range(4):",
              "      for l in range(4):",
              "        if D[k][l] == 0: continue",
              "        z = cp_call(m, 'new_bool_var', 'NewBoolVar', f'z_{i}_{j}_{k}_{l}')",
              "        cp_call(m, 'add_bool_and', 'AddBoolAnd', [p[i][k], p[j][l]]).only_enforce_if(z)",
              "        cp_call(m, 'add', 'Add', z >= p[i][k] + p[j][l] - 1)",
              "        terms.append(F[i][j] * D[k][l] * z)",
              "cp_call(m, 'minimize', 'Minimize', sum(terms))",
              "s = cp_model.CpSolver(); cp_call(s, 'solve', 'Solve', m)",
              "print('ORT_QAP4|' + str(cp_obj_val(s)))"
            ]
            val (okRun, kvs, msg) = runOrtoolsPy (c, "p6_combopt_ort", pyLines)
          in
            if not okRun then
              recordCheck (c, "p6-combopt/tier1-ortools-exec", false, msg)
            else
              (recordCheck (c, "p6-combopt/tier1-ortools/knapsack-all6",
                 findKv (kvs, "ORT_K1D") = SOME "2855,2855,2855,2855,2855,2855"
                 andalso findKv (kvs, "ORT_K2D") = SOME "30,30",
                 "k1d=" ^ Option.getOpt (findKv (kvs, "ORT_K1D"), "NONE")
                 ^ " k2d=" ^ Option.getOpt (findKv (kvs, "ORT_K2D"), "NONE"));
               recordCheck (c, "p6-combopt/tier1-ortools/setcover-vbp-2d-rcpsp-qap",
                 findKv (kvs, "ORT_SC_MOD") = SOME "ok"
                 andalso findKv (kvs, "ORT_SC") = SOME "8"
                 andalso findKv (kvs, "ORT_VBP1D") = SOME "3"
                 andalso findKv (kvs, "ORT_PACK2D") = SOME "1"
                 andalso findKv (kvs, "ORT_RCPSP4") = SOME "4"
                 andalso findKv (kvs, "ORT_QAP4") = SOME "36",
                 "sc=" ^ Option.getOpt (findKv (kvs, "ORT_SC"), "NONE")
                 ^ " vbp=" ^ Option.getOpt (findKv (kvs, "ORT_VBP1D"), "NONE")
                 ^ " rcpsp=" ^ Option.getOpt (findKv (kvs, "ORT_RCPSP4"), "NONE")
                 ^ " qap=" ^ Option.getOpt (findKv (kvs, "ORT_QAP4"), "NONE")))
          end

      (* 8. Tier 2: SciPy HiGHS & Z3 independent exact verification *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#pythonSci (#oracles c))) orelse not (#hasScipy (#oracles c)) then
          recordSkippedOracle (c, "p6-combopt/tier2-scipy", #note (#pythonSci (#oracles c)))
        else
          let
            val pyLines = [
              "import numpy as np",
              "from scipy.optimize import milp, LinearConstraint, Bounds",
              "r1 = milp(c=-np.array([360,83,59,130,431,67,230,52,93,125,670,892], dtype=float),",
              "  integrality=np.ones(12), bounds=Bounds(0, 1),",
              "  constraints=LinearConstraint(np.array([[7,0,30,22,80,94,11,81,70,64,59,18]], dtype=float), -np.inf, 250.0))",
              "print(f'SP_K1D|{int(round(-r1.fun))}')",
              "r2 = milp(c=-np.arange(1, 10, dtype=float), integrality=np.ones(9), bounds=Bounds(0, 1),",
              "  constraints=LinearConstraint(np.array([list(range(1, 10)), [1]*9], dtype=float), -np.inf, np.array([34.0, 4.0])))",
              "print(f'SP_K2D|{int(round(-r2.fun))}')",
              "A_sc = np.array([[1,0,1,0,0,0,1],[1,0,0,1,0,0,1],[1,1,0,0,1,0,0],[0,1,1,0,0,1,0],[0,1,0,1,0,1,0],[0,0,0,0,1,1,1]], dtype=float)",
              "r3 = milp(c=np.array([4,5,3,3,2,4,6], dtype=float), integrality=np.ones(7), bounds=Bounds(0, 1),",
              "  constraints=LinearConstraint(A_sc, 1.0, np.inf))",
              "print(f'SP_SC|{int(round(r3.fun))}')"
            ]
            val (okRun, kvs, msg) = runPythonSci (c, "p6_combopt_sp", pyLines)
          in
            if not okRun then
              recordCheck (c, "p6-combopt/tier2-scipy-exec", false, msg)
            else
              recordCheck (c, "p6-combopt/tier2-scipy/knap-and-setcover",
                findKv (kvs, "SP_K1D") = SOME "2855"
                andalso findKv (kvs, "SP_K2D") = SOME "30"
                andalso findKv (kvs, "SP_SC") = SOME "8",
                "k1d=" ^ Option.getOpt (findKv (kvs, "SP_K1D"), "NONE")
                ^ " k2d=" ^ Option.getOpt (findKv (kvs, "SP_K2D"), "NONE")
                ^ " sc=" ^ Option.getOpt (findKv (kvs, "SP_SC"), "NONE"))
          end

      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#z3 (#oracles c))) then
          recordSkippedOracle (c, "p6-combopt/tier2-z3", #note (#z3 (#oracles c)))
        else
          let
            (* Z3 SMT-LIB2 exact QAP4 verification = 36 *)
            val qapSmt = [
              "(declare-const p0 Int) (declare-const p1 Int) (declare-const p2 Int) (declare-const p3 Int)",
              "(declare-const obj Int)",
              "(assert (and (<= 0 p0) (<= p0 3) (<= 0 p1) (<= p1 3) (<= 0 p2) (<= p2 3) (<= 0 p3) (<= p3 3)))",
              "(assert (distinct p0 p1 p2 p3))",
              "(define-fun d ((a Int) (b Int)) Int (ite (>= (- a b) 0) (- a b) (- b a)))",
              "(assert (= obj (+ (* 10 (d p0 p1)) (* 4 (d p0 p2)) (* 6 (d p1 p2)) (* 2 (d p1 p3)) (* 8 (d p2 p3)))))",
              "(minimize obj) (check-sat) (get-value (obj))"
            ]
            val (rcQ, outQ, errQ) = runZ3Smt2 (c, "z3p6_qap4", qapSmt)
          in
            recordCheck (c, "p6-combopt/tier2-z3/qap4",
              rcQ = 0 andalso firstLine outQ = "sat" andalso parseZ3ObjValue outQ = SOME (ii 36),
              "z3=" ^ firstLine (outQ ^ " " ^ errQ))
          end
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 14: p7-ledger-compat (Full 31-Directory OR-Tools v10.0 Campaign  *)
  (*           Completeness Audit, Per-Vendor Isolation & All 7 Slices)     *)
  (* ====================================================================== *)

  fun suiteP7LedgerCompat (c : ctx) : unit =
    let
      (* 1. Full 31-directory OR-Tools v10.0 completeness ledger *)
      val nTotal = List.length ortoolsV10Ledger
      val nInScope = List.length (List.filter (fn e => #status e = InScopeMath) ortoolsV10Ledger)
      val nMapped = List.length (List.filter (fn e => #status e = MappedExisting) ortoolsV10Ledger)
      val nExcl = List.length (List.filter (fn e => #status e = ExcludedPlatform) ortoolsV10Ledger)
      val () = recordCheck (c, "p7-ledger-compat/ledger/31-dirs-16-1-14",
        nTotal = 31 andalso nInScope = 16 andalso nMapped = 1 andalso nExcl = 14,
        "total=31 (16 InScopeMath + 1 MappedExisting + 14 ExcludedPlatform)")

      (* 2. Every Layer 1 library referenced by the 17 active directories exists on disk *)
      val allL1Libs = uniqueStrings (List.concat (List.map #l1Libs ortoolsV10Ledger))
      val () = List.app (fn lb =>
        recordCheck (c, "p7-ledger-compat/l1-lib/" ^ lb,
          isReadable (Sh.fromRoot (lb ^ "/library.build")),
          lb ^ "/library.build")) allL1Libs

      (* 3. All 7 lib/compat/ortools/* slice libraries exist and uphold strict per-vendor isolation *)
      val compatSlices = [
        "lib/compat/ortools/base",
        "lib/compat/ortools/lp",
        "lib/compat/ortools/sat",
        "lib/compat/ortools/flatzinc",
        "lib/compat/ortools/mathopt",
        "lib/compat/ortools/routing",
        "lib/compat/ortools/combopt"
      ]
      val () = List.app (fn relDir =>
        let
          val absDir = Sh.fromRoot relDir
          val hasBuild = isReadable (joinPath (absDir, "library.build"))
          val isolOk =
            if not (Sh.isDir absDir) then false
            else
              let
                val files = Sh.entries absDir
                fun scan [] = true
                  | scan (f :: fs) =
                      let val full = joinPath (absDir, f)
                      in
                        if (f <> "library.build" andalso not (String.isSuffix ".sml" f)) orelse Sh.isDir full then
                          scan fs
                        else
                          let val txt = stripSmlComments (readTextFile full)
                          in
                            not (hasSubstr (txt, "compat/pari")
                                 orelse hasSubstr (txt, "compat/magma")
                                 orelse hasSubstr (txt, "compat/nag"))
                            andalso scan fs
                          end
                      end
              in scan files end
        in
          recordCheck (c, "p7-ledger-compat/slice-isolation/" ^ relDir,
            hasBuild andalso isolOk,
            "build=" ^ Bool.toString hasBuild ^ " isolated=" ^ Bool.toString isolOk)
        end) compatSlices

      (* Verify Layer 1 math libraries never depend on compat/ortools *)
      val l1MathBuilds = [
        "lib/math/opt/library.build",
        "lib/math/opt/io/library.build",
        "lib/math/cpsat/library.build",
        "lib/math/cpsat/io/library.build",
        "lib/math/routing/library.build",
        "lib/math/routing/io/library.build",
        "lib/math/combopt/library.build",
        "lib/math/combopt/io/library.build"
      ]
      val () = recordCheck (c, "p7-ledger-compat/l1-zero-compat-deps",
        List.all (fn bf =>
          let val p = Sh.fromRoot bf
          in isReadable p andalso not (hasSubstr (stripSmlComments (readTextFile p), "compat/ortools")) end)
          l1MathBuilds,
        "all 8 new Layer 1 library.build files strictly compat-free")

      (* 4. All 8 committed golden TSV benchmark suites exist and parse non-empty *)
      val goldenFiles = [
        "p0_sat_pb_maxsat.tsv",
        "p0_graph_flows_matching.tsv",
        "p0_fd_cp.tsv",
        "p1_glop_pdlp.tsv",
        "p2_p3_cpsat_bop_fzn.tsv",
        "p4_mathopt_dispatch.tsv",
        "p5_routing.tsv",
        "p6_combopt.tsv"
      ]
      val () = recordCheck (c, "p7-ledger-compat/golden/all-8-tsv-files",
        List.all (fn gf =>
          case readTsvRows gf of
            SOME rs => not (List.null rs)
          | NONE => false) goldenFiles,
        "8 golden TSV benchmark tables present & non-empty")

      (* 5. Live end-to-end smoke checks across ALL 7 compat/ortools/* slice libraries *)
      (* Slice 1: compat/ortools/base (OrToolsGraph, OrToolsUtil, OrToolsCp) *)
      val () =
        let
          val (_, mf1) = OrToolsGraph.addArcWithCapacity (0, 1, ii 7) (OrToolsGraph.emptyMaxFlow ())
          val mfRes = OrToolsGraph.solveMaxFlow (0, 1) mf1
          val domOk = OrToolsUtil.domainFlattenedIntervals (OrToolsUtil.domainFromFlatIntervals [z1, ii 3]) = SOME [z1, ii 3]
          val (cv, cm0) = OrToolsCp.intVar (z1, ii 4) (OrToolsCp.empty ())
          val cpRes = OrToolsCp.solve (OrToolsCp.minimize cv cm0)
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice1-base",
            #status mfRes = OrToolsGraph.MaxFlowOptimal andalso #optimalFlow mfRes = ii 7
            andalso domOk
            andalso #status cpRes = OrToolsCp.Optimal andalso #objectiveValue cpRes = SOME z1,
            "OrToolsGraph + OrToolsUtil + OrToolsCp")
        end

      (* Slice 2: compat/ortools/lp (OrToolsGlop, OrToolsPdlp) *)
      val () =
        let
          val (vx, g1) = OrToolsGlop.addVariable {name = "x", lower = 0.0, upper = 5.0} (OrToolsGlop.setMaximization true (OrToolsGlop.empty ()))
          val g2 = OrToolsGlop.setObjectiveCoefficient {col = vx, coeff = 3.0} g1
          val gSol = OrToolsGlop.solve g2
          val (px, p1) = OrToolsPdlp.addVariable {name = "x", lower = 0.0, upper = 5.0} (OrToolsPdlp.empty ())
          val p2 = OrToolsPdlp.setObjectiveDiagonalQuad {col = px, coeff = 2.0}
                     (OrToolsPdlp.setObjectiveCoefficient {col = px, coeff = ~4.0} p1)
          val pSol = OrToolsPdlp.solve p2
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice2-lp",
            #status gSol = OptLp.Optimal andalso realApprox (1.0e~6, #objVal gSol, 15.0)
            andalso #status pSol = OptLp.Optimal andalso realApprox (1.0e~2, #objVal pSol, ~4.0),
            "OrToolsGlop + OrToolsPdlp")
        end

      (* Slice 3: compat/ortools/sat (OrToolsCpModel, OrToolsCpSolver, OrToolsCpProto, OrToolsBop) *)
      val () =
        let
          val (x, m1) = OrToolsCpModel.newIntVar {name = "x", lb = z2, ub = ii 5} (OrToolsCpModel.newModel ())
          val m2 = OrToolsCpModel.minimize (OrToolsCpModel.varExpr x) m1
          val r = OrToolsCpSolver.solveDefault m2
          val mRt = OrToolsCpProto.decodeModel CpSatLimits.strict (OrToolsCpProto.encodeModel m2)
          val rRt = OrToolsCpSolver.solveDefault mRt
          val (bv, b1) = OrToolsBop.addVariable "b" (OrToolsBop.newBuilder "smoke")
          val b2 = OrToolsBop.setObjective {literals = [OrToolsBop.posLit bv], coefficients = [ii ~5], offset = 0.0, scalingFactor = ~1.0} b1
          val bSol = OrToolsBop.solveDefault (OrToolsBop.build b2)
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice3-sat",
            #status r = CpSolver.Optimal andalso OrToolsCpSolver.value (r, x) = z2
            andalso #status rRt = CpSolver.Optimal andalso OrToolsCpSolver.value (rRt, x) = z2
            andalso #status bSol = Bop.Optimal andalso realApprox (1.0e~6, #objectiveValue bSol, 5.0),
            "OrToolsCpModel + OrToolsCpSolver + OrToolsCpProto + OrToolsBop")
        end

      (* Slice 4: compat/ortools/flatzinc (OrToolsFlatZinc) *)
      val () =
        let
          val fSol = OrToolsFlatZinc.solveString cpFullOpts "var 1..4: x :: output_var; constraint int_ge(x, 3); solve minimize x;"
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice4-flatzinc",
            #status fSol = CpSolver.Optimal
            andalso (case #objectiveValue fSol of SOME v => realApprox (1.0e~6, v, 3.0) | NONE => false),
            "OrToolsFlatZinc")
        end

      (* Slice 5: compat/ortools/mathopt (OrToolsMathOpt, OrToolsLinearSolver) *)
      val () =
        let
          val (mv, m1) = OrToolsMathOpt.addContinuousVariable {name = "x", lower = 1.0, upper = 4.0} (OrToolsMathOpt.empty ())
          val m2 = OrToolsMathOpt.minimize {coeffs = [(mv, 2.0)], offset = 0.0} m1
          val mSol = OrToolsMathOpt.solve OrToolsMathOpt.Glop OrToolsMathOpt.defaultSolveParams m2
          val (lv, s1) = OrToolsLinearSolver.makeNumVar {name = "x", lower = 1.0, upper = 4.0}
                           (OrToolsLinearSolver.createSolver OrToolsLinearSolver.Glop)
          val s2 = OrToolsLinearSolver.setObjectiveCoefficient {var = lv, coeff = 2.0} s1
          val lSol = OrToolsLinearSolver.solve s2
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice5-mathopt",
            #status mSol = OptLp.Optimal andalso realApprox (1.0e~6, #objVal mSol, 2.0)
            andalso #status lSol = OptLp.Optimal andalso realApprox (1.0e~6, OrToolsLinearSolver.objectiveValue lSol, 2.0),
            "OrToolsMathOpt + OrToolsLinearSolver")
        end

      (* Slice 6: compat/ortools/routing (OrToolsRouting) *)
      val () =
        let
          val mgr = OrToolsRouting.createIndexManager {numNodes = 3, numVehicles = 1, depot = 0}
          val rm0 = OrToolsRouting.createModel mgr
          val (cb, rm1) = OrToolsRouting.registerTransitCallback
            (fn (a, b) => if OrToolsRouting.indexToNode (mgr, a) = OrToolsRouting.indexToNode (mgr, b) then z0 else ii 3) rm0
          val rm2 = OrToolsRouting.setArcCostEvaluatorOfAllVehicles cb rm1
          val asn = OrToolsRouting.solveWithParameters (OrToolsRouting.defaultRoutingSearchParameters ()) rm2
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice6-routing",
            OrToolsRouting.objectiveValue asn = ii 9,
            "OrToolsRouting 3-node triangle=9")
        end

      (* Slice 7: compat/ortools/combopt (Knapsack, SetCover, Packing, Scheduling, Qap) *)
      val () =
        let
          val ks = OrToolsKnapsack.init {
            profits = Vector.fromList [ii 4, ii 7], weights = Vector.fromList [Vector.fromList [ii 2, ii 3]],
            capacities = Vector.fromList [ii 3]
          } (OrToolsKnapsack.create (OrToolsKnapsack.KNAPSACK_BRUTE_FORCE_SOLVER, "k"))
          val kRes = OrToolsKnapsack.solve ks
          val scM = OrToolsSetCover.parseOrlibScp "2 2\n3 5\n1 1\n1 2\n"
          val scRes = OrToolsSetCover.solveMip scM
          val pkRes = OrToolsPacking.solveVectorBinPackingWithArcFlow (OrToolsPacking.parseVbp "1\n10\n2\n6 1\n4 1\n")
          val jRes = OrToolsScheduling.solveJobShop (OrToolsScheduling.parseJssp "instance s\n1 1\n0 3\n")
          val qRes = OrToolsQap.solveExact (OrToolsQap.parseQap "2\n0 1\n1 0\n0 2\n2 0\n")
        in
          recordCheck (c, "p7-ledger-compat/smoke/slice7-combopt",
            OrToolsKnapsack.objectiveValue kRes = ii 7
            andalso realApprox (1.0e~6, #cost scRes, 8.0)
            andalso #numBinsUsed pkRes = 1
            andalso #makespan jRes = ii 3
            andalso #cost qRes = ii 4,
            "OrToolsKnapsack + SetCover + Packing + Scheduling + Qap")
        end
    in
      ()
    end

  (* Complete Pillar 1-7 differential conformance suite registry *)
  val pillar1To7Suites : suite list = [
    {
      pillar = "p1",
      name = "p1-glop-pdlp",
      tiers = "T1:OR-Tools(GLOP/PDLP), T2:SciPy(HiGHS/SLSQP), T3:KKT/Duality/Rays, T4:p1_glop_pdlp.tsv",
      description = "OptLp (Primal/Dual/Sifting/IPM/WarmStart/Decompose) & OptPdlp (LP & diagonal QP, Farkas/recession rays) vs OR-Tools GLOP/PDLP & SciPy HiGHS",
      run = suiteP1GlopPdlp
    },
    {
      pillar = "p1",
      name = "p1-proto-compat",
      tiers = "T1:OR-Tools(MPModelProto/Params), T3:.lp/.sol/Proto/Compat",
      description = "OptProto binary MPModelProto/Request/Solution/GlopParams/PdlpParams wire interop, .lp/.sol codecs, OrToolsGlop & OrToolsPdlp",
      run = suiteP1ProtoCompat
    },
    {
      pillar = "p2",
      name = "p2-cpsat-core",
      tiers = "T1:OR-Tools(CpModelProto wire), T2:Z3, T3:Checker/Presolve/Symmetry, T4:p2_p3_cpsat_bop_fzn.tsv",
      description = "CpModel/CpPresolve/CpSolver (Bool/XOR/Holes/Reif/IntProd/IntDiv/IntMod/LinMax/FloatObj/Cuts/Nauty) direct binary CpModelProto cross-solve vs OR-Tools & Z3",
      run = suiteP2CpsatCore
    },
    {
      pillar = "p3",
      name = "p3-cpsat-globals-bop-fzn",
      tiers = "T1:OR-Tools(CpModelProto/BOP), T2:Z3+SciPy, T3:Checkers/Portfolio/Compat, T4:p2_p3_cpsat_bop_fzn.tsv",
      description = "CP-SAT globals (AllDiff/Element/Table/Automaton/Inverse/Circuit/Routes/Reservoir/NoOverlap/2D/Cumulative/Assump/Enum), Portfolio, BOP & FlatZinc 2.0",
      run = suiteP3CpsatGlobalsBopFzn
    },
    {
      pillar = "p4",
      name = "p4-mathopt-dispatch",
      tiers = "T1:OR-Tools(MathOpt/ModelProto), T2:SciPy+Z3, T3:CrossBackend/IIS/Session/Compat, T4:p4_mathopt_dispatch.tsv",
      description = "OptModel/OptDispatch/OptIis (NetworkLP, 0-1 MIP, Indicators, SOS1/2, MultiObj, Incremental Session, Lazy Callbacks, IIS) & MathOpt ModelProto wire interop",
      run = suiteP4MathoptDispatch
    },
    {
      pillar = "p5",
      name = "p5-routing",
      tiers = "T1:OR-Tools(pywrapcp.RoutingModel), T2:NetworkX, T3:RoutingChecker/Sat/Proto/Compat, T4:p5_routing.tsv",
      description = "RoutingModel/Solver/Checker/Sat/Codec/Proto (TSP, CVRP, Multi-Depot, VRPTW, PDPTW, Breaks, Disjunctions, TSPLIB/CVRPLIB/Solomon/Li-Lim/TSPTW/CARP)",
      run = suiteP5Routing
    },
    {
      pillar = "p6",
      name = "p6-combopt",
      tiers = "T1:OR-Tools(Knapsack/CP-SAT/SetCover), T2:SciPy+Z3, T3:Checkers/Proto/Compat, T4:p6_combopt.tsv",
      description = "Knapsack (all 6 algos + 2D), SetCover+CFT, Arc-Flow VBP & 2D-BP, JSSP/FJSSP/RCPSP/Course, QAP Exact vs Tabu & CombOptProto/Compat parity",
      run = suiteP6Combopt
    },
    {
      pillar = "p7",
      name = "p7-ledger-compat",
      tiers = "T3:Self/CompatSmoke, T4:31-Dir-Ledger+All-Golden",
      description = "Full 31-directory OR-Tools v10.0 completeness ledger, strict per-vendor isolation across all 7 compat slices & end-to-end live slice smoke checks",
      run = suiteP7LedgerCompat
    }
  ]

  val suites : suite list = pillar0Suites @ pillar1To7Suites

  fun normPillarAlias (pat : string) : string =
    if String.isPrefix "pillar" pat andalso String.size pat > 6 then
      "p" ^ String.extract (pat, 6, NONE)
    else pat

  fun isPillarTag (p : string) : bool =
    String.size p >= 2 andalso String.sub (p, 0) = #"p"
    andalso CharVector.all Char.isDigit (String.extract (p, 1, NONE))

  fun matchesOnly (onlyOpt : string option, s : suite) : bool =
    case onlyOpt of
      NONE => true
    | SOME rawPat =>
        let val pat = normPillarAlias rawPat
        in
          if pat = "ledger" then #name s = "ledger"
          else if isPillarTag pat then #pillar s = pat
          else #name s = pat orelse #pillar s = pat orelse String.isPrefix pat (#name s)
        end

  fun wantSuite (opts : ConfHarness.cli_options, onlyOpt : string option, s : suite) : bool =
    matchesOnly (onlyOpt, s)
    andalso (ConfHarness.matchesFilter (opts, #name s)
             orelse ConfHarness.matchesFilter (opts, #pillar s))

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external ortoolsconf [OPTIONS]\n",
      "  --oracle-check      Strict: fail if a required live oracle for selected suites is missing\n",
      "  --require-oracles   Alias for --oracle-check\n",
      "  --no-oracle         Offline-only: run Tier 3 self-verifiers + Tier 4 golden fixtures + ledger\n",
      "  --only NAME         Filter by pillar (p0..p7, pillar0..pillar7), ledger, suite name, or prefix\n",
      "  --filter SUBSTR     Run only suites matching SUBSTR\n",
      "  --list              List all registered suites and oracle tiers\n",
      "  --max-failures N    Cap failure details printed (default 40)\n",
      "  --max-print N       Alias for --max-failures\n",
      "  -v, --verbose       Print verbose per-check diagnostics\n",
      "  -h, --help          Show this message\n"
    ])

  fun printSuiteList () : unit =
    List.app
      (fn s =>
        print (#name s ^ " [" ^ #pillar s ^ "] (" ^ #tiers s ^ ") - " ^ #description s ^ "\n"))
      suites

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (p : oracle_probe) =
        print ("  " ^ #tier p ^ " " ^ #name p ^ " (" ^ #envVar p ^ "): " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (4-tier hybrid Google OR-Tools v10.0 differential conformance):\n";
      show (#ortoolsPy orcs);
      show (#z3 orcs);
      show (#cadical orcs);
      show (#pythonSci orcs);
      show (#minizinc orcs);
      show (#glpsol orcs);
      show (#cbc orcs);
      print "  Tier 3 Built-in Mathematical Self-Verifiers (RUP/DRAT/LRAT, flow/duals, CP): built-in [LIVE]\n";
      print "  Tier 4 Offline Golden Fixtures (tests/external/ortools/golden/*.tsv): offline [LIVE]\n"
    end

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCliWith {defaultMaxPrint = 40} args
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref (#maxPrint opts)
      val helpRef : bool ref = ref false
      fun parse ([] : string list) : unit = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--require-oracles" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (arg :: rest) =
            if String.isPrefix "--only=" arg then
              (onlyRef := SOME (String.extract (arg, String.size "--only=", NONE)); parse rest)
            else if String.isPrefix "--max-failures=" arg then
              (case Int.fromString (String.extract (arg, String.size "--max-failures=", NONE)) of
                 SOME n => maxPrintRef := n
               | NONE => ();
               parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then
        printUsage ()
      else if #listOnly opts then
        printSuiteList ()
      else
        let
          val selected = List.filter (fn s => wantSuite (opts, !onlyRef, s)) suites
        in
          if List.null selected then
            (case !onlyRef of
               SOME nm => print ("FAIL ortoolsconf: no registered suite matches --only '" ^ nm ^ "'\n")
             | NONE => print "FAIL ortoolsconf: no registered suite matches filter\n";
             Posix.Process.exit 0w1)
          else
            let
              val okExit =
                withTempDir "ortoolsconf" (fn workDir =>
                  let
                    val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                    val () =
                      if !oracleRef then printOracleBanner orcs
                      else print "Mode: --no-oracle (offline Tier 3 self-verifiers + Tier 4 golden fixtures + ledger)\n"
                    val tally = ConfHarness.newTally {suite = "ortoolsconf", maxPrint = !maxPrintRef}
                    val skipNRef = ref 0
                    val totalNRef = ref 0
                    val c : ctx = {
                      oracleEnabled = !oracleRef,
                      strictOracle = !strictOracleRef,
                      workDir = workDir,
                      oracles = orcs,
                      verbose = #verbose opts,
                      onlyFilter = !onlyRef,
                      opts = opts,
                      tally = tally,
                      skipN = skipNRef,
                      totalN = totalNRef
                    }
                    val () = List.app (fn s => #run s c) selected
                    val () =
                      if !strictOracleRef andalso !skipNRef > 0 then
                        ConfHarness.recordFail (tally, "strict-oracle", "skipped checks under --oracle-check")
                      else ()
                    val () =
                      if !totalNRef = 0 then
                        ConfHarness.recordFail (tally, "ortoolsconf", "no checks ran")
                      else ()
                  in
                    OS.Process.isSuccess (ConfHarness.finish tally)
                  end)
            in
              if okExit then () else Posix.Process.exit 0w1
            end
        end
    end
end
