(* Pure-SML 5-Tier Offline-First Multi-Oracle External Differential Conformance
   Runner for Rune's NAG Mark 31.1-equivalent numerical computing stack across
   all Pillars 0-10 (`lib/compat/nag/{base,core,linalg,sparsefft,interp,diffeq,
   pde,opt,stats,finance}`, Layer 1 libraries, and committed published golden
   reference suites under `tests/external/nag/golden/`)
   (docs/plans/math/nag.md, P10.M2; docs/plans/math/nag/compat-oracle.md).

   Oracle Tiers (zero hardcoded host paths; env override + PATH lookup):
     Tier 1: Python 3 Scientific Stack (`PYTHON_BIN` / `python3`:
             NumPy, SciPy, mpmath, PyWavelets, scikit-learn, math.fsum/sumprod)
     Tier 2: R 4.3+ Statistical Stack (`RSCRIPT_BIN` / `Rscript`:
             stats, MASS, survival, cluster, splines)
     Tier 3: High-precision & certified oracles (`PARI_GP_BIN` / `gp`, plus
             Rune's built-in `lib/math/realinf` `RealBall`/`ComplexBall`/`SpecialBall`)
     Tier 4: Independent mathematical self-verifiers (built into Rune)
     Tier 5: Offline published reference fixtures (`tests/external/nag/golden/*.tsv`)

   CLI Options:
     --oracle-check      Strict: fail if a required live oracle for any selected
                         suite is unavailable or any check is skipped
     --require-oracles   Alias for --oracle-check
     --no-oracle         Offline-only: run built-in RealBall + self-verifiers +
                         Tier 5 golden suites, skip external binary probes
     --only NAME         Run only suites matching pillar (`p0`..`p10`, `pillar0`..`pillar10`,
                         `ledger`), exact suite name, or suite name prefix
     --filter SUBSTR     Run only suites whose name or pillar contains SUBSTR
     --list              List all registered suites with pillar and oracle tiers
     --max-failures N    Cap detailed failure lines printed (default 40)
     --max-print N       Alias for --max-failures
     -v, --verbose       Print verbose per-check diagnostics
     -h, --help          Show usage *)

structure NagConf : sig val run : string list -> unit end =
struct
  structure RB = RealBall
  structure CB = ComplexBall
  structure SB = SpecialBall
  structure RC = RealConst
  structure CE = ComplexElem
  structure FC = FloatConst
  structure DA = DotAcc
  structure C = Complex
  structure RE = RandomEngine

  (* ---- General Formatting, Shell, Bit-Level IEEE-754 & Parsing Helpers ---- *)

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText
  val withTempDir = ConfHarness.withTempDir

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

  fun lowerHexChar (n : int) : char =
    if n < 10 then Char.chr (Char.ord #"0" + n)
    else Char.chr (Char.ord #"a" + (n - 10))

  fun byteToHexLower (b : Word8.word) : string =
    let
      val v = Word8.toInt b
    in
      String.implode [lowerHexChar (v div 16), lowerHexChar (v mod 16)]
    end

  (* Exact 16-char lowercase big-endian IEEE-754 binary64 hex encoding. *)
  fun realToHex64 (x : real) : string =
    let
      val bs = PackRealBig.toBytes x
    in
      String.concat (List.tabulate (Word8Vector.length bs, fn i => byteToHexLower (Word8Vector.sub (bs, i))))
    end

  fun word64ToHexLower (w : Word64.word) : string =
    let
      val raw = StringCvt.padLeft #"0" 16 (Word64.fmt StringCvt.HEX w)
    in
      String.map Char.toLower raw
    end

  fun realAscii (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c)
      (Real.fmt (StringCvt.GEN (SOME 17)) x)

  fun intAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun parseIntOpt (s : string) : int option =
    Int.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun parseRealListCsv (s : string) : real list option =
    let
      val t = trim s
    in
      if t = "" then SOME []
      else
        let
          val parts = String.fields (fn c => c = #",") t
          fun go ([], acc) = SOME (List.rev acc)
            | go (p :: ps, acc) =
                (case ConfHarness.parseReal p of
                   SOME x => go (ps, x :: acc)
                 | NONE => NONE)
        in
          go (parts, [])
        end
    end

  fun parseIntListCsv (s : string) : int list option =
    let
      val t = trim s
    in
      if t = "" then SOME []
      else
        let
          val parts = String.fields (fn c => c = #",") t
          fun go ([], acc) = SOME (List.rev acc)
            | go (p :: ps, acc) =
                (case parseIntOpt p of
                   SOME n => go (ps, n :: acc)
                 | NONE => NONE)
        in
          go (parts, [])
        end
    end

  fun realListToHexPy (xs : real list) : string =
    "[" ^ String.concatWith "," (List.map (fn x => "'" ^ realToHex64 x ^ "'") xs) ^ "]"

  fun realListToR (xs : real list) : string =
    "c(" ^ String.concatWith "," (List.map realAscii xs) ^ ")"

  fun approxRelTol (rtol : real, atol : real, actual : real, expected : real) : bool =
    ConfHarness.approxRel {rtol = rtol, atol = atol} (actual, expected)

  fun ulpDiff (actual : real, expected : real) : real =
    if not (Real.isFinite actual andalso Real.isFinite expected) then Real.posInf
    else if Real.== (actual, expected) then 0.0
    else
      let
        val scale = Real.max (Real.abs actual, Real.abs expected)
        val u = FC.ulp scale
      in
        Real.abs (actual - expected) / u
      end

  fun realNearBall (prec : int, maxUlps : real, actual : real, exactBall : RB.t) : bool =
    if not (Real.isFinite actual andalso RB.isFinite exactBall) then false
    else
      let
        val actualBall = RB.fromRealExact actual
        val diff = RB.abs (RB.sub prec (actualBall, exactBall))
        val u = FC.ulp actual
        val tol = RB.fromRealExact (maxUlps * u)
      in
        RB.le (diff, tol) = RB.SurelyTrue
      end

  fun complexNearBall (prec : int, maxUlps : real, actual : C.t, exactBall : CB.t) : bool =
    realNearBall (prec, maxUlps, #re actual, CB.re exactBall)
    andalso realNearBall (prec, maxUlps, #im actual, CB.im exactBall)

  fun realVecNear (tol : real, a : RealVector.vector, b : real list) : bool =
    RealVector.length a = List.length b andalso
    let
      fun go (_, []) = true
        | go (i, y :: ys) =
            ConfHarness.approxAbs tol (RealVector.sub (a, i), y) andalso go (i + 1, ys)
    in
      go (0, b)
    end

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun realVecToList (v : RealVector.vector) : real list =
    List.tabulate (RealVector.length v, fn i => RealVector.sub (v, i))

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun splitOn (ch : char, s : string) : string list =
    String.fields (fn c => c = ch) s

  fun splitCsvNonEmpty (s : string) : string list =
    List.filter (fn x => x <> "" andalso x <> "-")
      (List.map trim (splitOn (#",", s)))

  fun stripCR (s : string) : string =
    String.translate (fn #"\r" => "" | c => String.str c) s

  fun goldenPath (file : string) : string =
    Sh.fromRoot ("tests/external/nag/golden/" ^ file)

  (* Pure-ASCII TSV loader for Tier 5 golden suites (skips # comments, blank lines, and 1st header row). *)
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

  fun parseRealOrZero (s : string) : real =
    case ConfHarness.parseReal s of
      SOME x => x
    | NONE => 0.0

  fun parseIntOrZero (s : string) : int =
    case parseIntOpt s of
      SOME n => n
    | NONE => 0

  fun hasSubstr (haystack : string, needle : string) : bool =
    let
      val hn = String.size haystack
      val nn = String.size needle
      fun go i =
        if i + nn > hn then false
        else if String.substring (haystack, i, nn) = needle then true
        else go (i + 1)
    in
      if nn = 0 then true else go 0
    end

  fun cApprox (rtol : real, atol : real, a : C.t, b : C.t) : bool =
    approxRelTol (rtol, atol, #re a, #re b)
    andalso approxRelTol (rtol, atol, #im a, #im b)

  fun matF64 (rows : int, cols : int, xs : real list) : Tensor.f64 =
    Tensor.fromList TensorDtype.f64 ([rows, cols], xs)

  fun vecF64 (xs : real list) : Tensor.f64 =
    Tensor.fromList TensorDtype.f64 ([List.length xs], xs)

  fun eyeF64 (n : int) : Tensor.f64 =
    Tensor.eye TensorDtype.f64 {rows = n, cols = n, k = 0}

  fun tensorFrobF64 (t : Tensor.f64) : real =
    Math.sqrt (List.foldl (fn (x, acc) => acc + x * x) 0.0 (Tensor.toList t))

  fun tensorFrobC128 (t : Tensor.c128) : real =
    Math.sqrt (List.foldl (fn ({re, im}, acc) => acc + re * re + im * im) 0.0 (Tensor.toList t))

  fun tensorMaxAbsDiffF64 (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val xs = Tensor.toList a
      val ys = Tensor.toList b
    in
      if List.length xs <> List.length ys then Real.posInf
      else
        ListPair.foldl (fn (x, y, m) => Real.max (m, Real.abs (x - y))) 0.0 (xs, ys)
    end

  fun orthErrF64 (q : Tensor.f64) : real =
    let
      val k = case Tensor.shape q of [_, c] => c | _ => 0
      val qtq = Blas.matmul (Tensor.transpose q, q)
    in
      tensorFrobF64 (Tensor.sub (qtq, eyeF64 k))
    end

  fun backErrF64 (a : Tensor.f64, x : Tensor.f64, b : Tensor.f64) : real =
    let
      val r = Tensor.sub (Blas.matmul (a, x), b)
      val denom = Real.max (1.0e~30, tensorFrobF64 a * tensorFrobF64 x + tensorFrobF64 b)
    in
      tensorFrobF64 r / denom
    end

  (* ---- Tier 1-3 Local Binary Discovery & Probing (Zero Hardcoded Paths) ---- *)

  type oracle_probe = {
    tier : string,
    name : string,
    envVar : string,
    available : bool,
    binPath : string,
    version : string,
    note : string
  }

  type oracles = {
    python3 : oracle_probe,
    rscript : oracle_probe,
    pariGp : oracle_probe,
    hasPywt : bool,
    hasSklearn : bool,
    hasRMass : bool,
    hasRSurvival : bool,
    hasRCluster : bool,
    hasRSplines : bool
  }

  fun resolveBin (envVar : string, defaultTool : string) : string option =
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

  fun mkOfflineProbe (tier, name, envVar) : oracle_probe = {
    tier = tier,
    name = name,
    envVar = envVar,
    available = false,
    binPath = "",
    version = "disabled (--no-oracle)",
    note = "OFFLINE"
  }

  fun offlineOracles () : oracles = {
    python3 = mkOfflineProbe ("Tier 1", "Python3(NumPy/SciPy/mpmath/PyWt/sklearn)", "PYTHON_BIN"),
    rscript = mkOfflineProbe ("Tier 2", "Rscript(stats/MASS/survival/cluster/splines)", "RSCRIPT_BIN"),
    pariGp  = mkOfflineProbe ("Tier 3", "PARI/GP", "PARI_GP_BIN"),
    hasPywt = false,
    hasSklearn = false,
    hasRMass = false,
    hasRSurvival = false,
    hasRCluster = false,
    hasRSplines = false
  }

  fun probePython3 (dir : string) : oracle_probe * bool * bool =
    case resolveBin ("PYTHON_BIN", "python3") of
      NONE =>
        ({tier = "Tier 1", name = "Python3(NumPy/SciPy/mpmath/PyWt/sklearn)", envVar = "PYTHON_BIN",
          available = false, binPath = "", version = "missing",
          note = "python3 not in PYTHON_BIN or PATH"}, false, false)
    | SOME bin =>
        let
          val scriptPath = joinPath (dir, "probe_py.py")
          val code = String.concatWith "\n" [
            "import sys, math, numpy, scipy, mpmath",
            "extras = []",
            "has_pywt = '0'",
            "has_sk = '0'",
            "try:",
            "  import pywt",
            "  has_pywt = '1'",
            "  extras.append('pywt ' + pywt.__version__)",
            "except Exception:",
            "  pass",
            "try:",
            "  import sklearn",
            "  has_sk = '1'",
            "  extras.append('sklearn ' + sklearn.__version__)",
            "except Exception:",
            "  pass",
            "ext_s = (', ' + ', '.join(extras)) if extras else ''",
            "ver = f'Python {sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro} (NumPy {numpy.__version__}, SciPy {scipy.__version__}, mpmath {mpmath.__version__}{ext_s})'",
            "print('PY_VER|' + ver)",
            "print('PY_PYWT|' + has_pywt)",
            "print('PY_SKLEARN|' + has_sk)",
            "print('PY_SUMPROD|' + ('1' if hasattr(math, 'sumprod') else '0'))"
          ] ^ "\n"
          val () = writeTextFile (scriptPath, code)
          val (rc, out, err) =
            runShellCapture (dir, "probe_py", shQuote bin ^ " " ^ shQuote scriptPath ^ " < /dev/null")
          val kvs = parseKvPipe out
        in
          case (rc, findKv (kvs, "PY_VER")) of
            (0, SOME v) =>
              ({tier = "Tier 1", name = "Python3(NumPy/SciPy/mpmath/PyWt/sklearn)", envVar = "PYTHON_BIN",
                available = true, binPath = bin, version = v,
                note = "LIVE (" ^ bin ^ ")"},
               findKv (kvs, "PY_PYWT") = SOME "1",
               findKv (kvs, "PY_SKLEARN") = SOME "1")
          | _ =>
              ({tier = "Tier 1", name = "Python3(NumPy/SciPy/mpmath/PyWt/sklearn)", envVar = "PYTHON_BIN",
                available = false, binPath = bin, version = "probe-failed",
                note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)},
               false, false)
        end

  fun probeRscript (dir : string) : oracle_probe * bool * bool * bool * bool =
    case resolveBin ("RSCRIPT_BIN", "Rscript") of
      NONE =>
        ({tier = "Tier 2", name = "Rscript(stats/MASS/survival/cluster/splines)", envVar = "RSCRIPT_BIN",
          available = false, binPath = "", version = "missing",
          note = "Rscript not in RSCRIPT_BIN or PATH"}, false, false, false, false)
    | SOME bin =>
        let
          val scriptPath = joinPath (dir, "probe_r.R")
          val code = String.concatWith "\n" [
            "hasPkg <- function(p) if (requireNamespace(p, quietly=TRUE)) '1' else '0'",
            "m <- hasPkg('MASS'); s <- hasPkg('survival'); c1 <- hasPkg('cluster'); sp <- hasPkg('splines')",
            "pkgs <- c('stats', if(m=='1') 'MASS', if(s=='1') 'survival', if(c1=='1') 'cluster', if(sp=='1') 'splines')",
            "cat('R_VER|', R.version.string, ' [', paste(pkgs, collapse=','), ']\\n', sep='')",
            "cat('R_MASS|', m, '\\n', sep='')",
            "cat('R_SURV|', s, '\\n', sep='')",
            "cat('R_CLUST|', c1, '\\n', sep='')",
            "cat('R_SPL|', sp, '\\n', sep='')"
          ] ^ "\n"
          val () = writeTextFile (scriptPath, code)
          val (rc, out, err) =
            runShellCapture (dir, "probe_r", shQuote bin ^ " --vanilla " ^ shQuote scriptPath ^ " < /dev/null")
          val kvs = parseKvPipe out
        in
          case (rc, findKv (kvs, "R_VER")) of
            (0, SOME v) =>
              ({tier = "Tier 2", name = "Rscript(stats/MASS/survival/cluster/splines)", envVar = "RSCRIPT_BIN",
                available = true, binPath = bin, version = v,
                note = "LIVE (" ^ bin ^ ")"},
               findKv (kvs, "R_MASS") = SOME "1",
               findKv (kvs, "R_SURV") = SOME "1",
               findKv (kvs, "R_CLUST") = SOME "1",
               findKv (kvs, "R_SPL") = SOME "1")
          | _ =>
              ({tier = "Tier 2", name = "Rscript(stats/MASS/survival/cluster/splines)", envVar = "RSCRIPT_BIN",
                available = false, binPath = bin, version = "probe-failed",
                note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)},
               false, false, false, false)
        end

  fun probePariGp (dir : string) : oracle_probe =
    case resolveBin ("PARI_GP_BIN", "gp") of
      NONE =>
        {tier = "Tier 3", name = "PARI/GP", envVar = "PARI_GP_BIN",
         available = false, binPath = "", version = "missing",
         note = "gp not in PARI_GP_BIN or PATH"}
    | SOME bin =>
        let
          val scriptPath = joinPath (dir, "probe_gp.gp")
          val () = writeTextFile (scriptPath, "print(\"GP_VER|\", version());\nquit\n")
          val (rc, out, err) =
            runShellCapture (dir, "probe_gp", shQuote bin ^ " -q -f < " ^ shQuote scriptPath)
          val kvs = parseKvPipe out
        in
          case (rc, findKv (kvs, "GP_VER")) of
            (0, SOME v) =>
              {tier = "Tier 3", name = "PARI/GP", envVar = "PARI_GP_BIN",
               available = true, binPath = bin, version = "PARI/GP " ^ v,
               note = "LIVE (" ^ bin ^ ")"}
          | _ =>
              {tier = "Tier 3", name = "PARI/GP", envVar = "PARI_GP_BIN",
               available = false, binPath = bin, version = "probe-failed",
               note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  fun probeAllOracles (dir : string) : oracles =
    let
      val (pyP, hasPywt, hasSk) = probePython3 dir
      val (rP, hasM, hasS, hasC, hasSp) = probeRscript dir
      val gpP = probePariGp dir
    in
      {python3 = pyP, rscript = rP, pariGp = gpP,
       hasPywt = hasPywt, hasSklearn = hasSk,
       hasRMass = hasM, hasRSurvival = hasS, hasRCluster = hasC, hasRSplines = hasSp}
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

  fun runPythonScript (c : ctx, tag : string, bodyLines : string list) : bool * (string * string) list * string =
    let
      val bin = #binPath (#python3 (#oracles c))
      val scriptPath = joinPath (#workDir c, tag ^ ".py")
      val script = String.concatWith "\n" (bodyLines @ ["print('PY_DONE|ok')"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_py", shQuote bin ^ " " ^ shQuote scriptPath ^ " < /dev/null")
      val kvs = parseKvPipe out
      val doneOk = findKv (kvs, "PY_DONE") = SOME "ok"
    in
      if rc = 0 andalso doneOk then (true, kvs, "Python3 OK")
      else (false, kvs, "Python3 failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runRScript (c : ctx, tag : string, bodyLines : string list) : bool * (string * string) list * string =
    let
      val bin = #binPath (#rscript (#oracles c))
      val scriptPath = joinPath (#workDir c, tag ^ ".R")
      val script = String.concatWith "\n" (bodyLines @ ["cat('R_DONE|ok\\n')"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_r", shQuote bin ^ " --vanilla " ^ shQuote scriptPath ^ " < /dev/null")
      val kvs = parseKvPipe out
      val doneOk = findKv (kvs, "R_DONE") = SOME "ok"
    in
      if rc = 0 andalso doneOk then (true, kvs, "Rscript OK")
      else (false, kvs, "Rscript failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  (* ---- Suite 1: p0-a02-x01-x02 ---- *)

  fun suiteP0A02X01X02 (c : ctx) : unit =
    let
      val prec = 192
      (* Tier 3: Rune certified RealConst / RealBall / ComplexBall checks *)
      val constPairs : (string * real * RB.t) list = [
        ("NagX01.x01aa/pi", NagX01.x01aa, RC.pi prec),
        ("NagX01.x01ab/euler", NagX01.x01ab, RC.eulerGamma prec),
        ("FloatConst.e", FC.e, RC.e prec),
        ("FloatConst.ln2", FC.ln2, RC.ln2 prec),
        ("FloatConst.ln10", FC.ln10, RC.ln10 prec),
        ("FloatConst.catalan", FC.catalan, RC.catalan prec),
        ("FloatConst.sqrt2", FC.sqrt2, RC.sqrt2 prec),
        ("FloatConst.sqrtPi", FC.sqrtPi, RC.sqrtPi prec),
        ("FloatConst.goldenRatio", FC.goldenRatio, RC.goldenRatio prec)
      ]
      val () = List.app (fn (lbl, got, ball) =>
        recordCheck (c, "p0-a02-x01-x02/realball/" ^ lbl,
          realNearBall (prec, 1.0, got, ball),
          "got=" ^ realAscii got ^ " vs RealBall(192b)")) constPairs

      val complexPts : (string * C.t) list = [
        ("q1", {re = 3.0, im = 4.0}),
        ("neg-real", {re = ~4.0, im = 0.0}),
        ("q3", {re = ~2.5, im = ~3.7}),
        ("tiny", {re = 1.0e~12, im = ~2.0e~12}),
        ("q2", {re = ~0.35, im = 1.85})
      ]
      val () = List.app (fn (tag, z) =>
        let
          val zb = CB.rect (RB.fromRealExact (#re z), RB.fromRealExact (#im z))
          val sGot = NagA02.a02aa z
          val sRef = CB.sqrt prec zb
          val aGot = NagA02.a02ab z
          val aRef = CB.abs prec zb
          val eGot = NagA02.nag_complex_expm1 z
          val eRef = CE.expm1 prec zb
          val lGot = NagA02.nag_complex_log1p z
          val lRef = CE.log1p prec zb
        in
          recordCheck (c, "p0-a02-x01-x02/cball/sqrt-" ^ tag,
            complexNearBall (prec, 4.0, sGot, sRef), "a02aa vs ComplexBall.sqrt");
          recordCheck (c, "p0-a02-x01-x02/cball/abs-" ^ tag,
            realNearBall (prec, 4.0, aGot, aRef), "a02ab vs ComplexBall.abs");
          recordCheck (c, "p0-a02-x01-x02/cball/expm1-" ^ tag,
            complexNearBall (prec, 8.0, eGot, eRef), "expm1 vs ComplexElem.expm1");
          recordCheck (c, "p0-a02-x01-x02/cball/log1p-" ^ tag,
            complexNearBall (prec, 8.0, lGot, lRef), "log1p vs ComplexElem.log1p")
        end) complexPts

      (* Complex division vs ComplexBall *)
      val divZ : C.t = {re = 1.7, im = ~2.3}
      val divW : C.t = {re = ~0.9, im = 3.1}
      val divGot = NagA02.a02ac (divZ, divW)
      val divRef = CB.divide prec (CB.rect (RB.fromRealExact (#re divZ), RB.fromRealExact (#im divZ)),
                                   CB.rect (RB.fromRealExact (#re divW), RB.fromRealExact (#im divW)))
      val () = recordCheck (c, "p0-a02-x01-x02/cball/divide",
        complexNearBall (prec, 4.0, divGot, divRef), "a02ac vs ComplexBall.divide")

      (* Tier 4: Self-verifiers for overflow-safe scaling and IEEE-754 X02 laws *)
      val scaledOk =
        approxRelTol (1e~14, 0.0, NagA02.a02ab {re = 3.0e250, im = 4.0e250}, 5.0e250)
        andalso approxRelTol (1e~14, 0.0, NagA02.a02ab {re = 3.0e~250, im = 4.0e~250}, 5.0e~250)
        andalso approxRelTol (1e~14, 0.0,
          NagA02.nag_complex_hypot ({re = 3.0e200, im = 4.0e200}, {re = 0.0, im = 12.0e200}), 13.0e200)
        andalso let val q = NagA02.a02ac ({re = 1.0e250, im = 2.0e250}, {re = 3.0e250, im = ~4.0e250})
                in approxRelTol (1e~14, 0.0, #re q, ~0.2) andalso approxRelTol (1e~14, 0.0, #im q, 0.4) end
      val () = recordCheck (c, "p0-a02-x01-x02/self/scaling-overflow-safe",
        scaledOk, "A02 scaled 1e+/-250 overflow/underflow safety")

      val x02SelfOk =
        Real.== (NagX02.x02aj, 0.5 * FC.machineEps)
        andalso Real.== (1.0 + NagX02.x02aj, 1.0)
        andalso (1.0 + FC.machineEps > 1.0)
        andalso Real.isFinite (1.0 / NagX02.x02am)
        andalso Real.== (FC.ulp 1.0, FC.machineEps)
        andalso Real.== (FC.ulp 0.0, FC.minSubnormalPos)
        andalso NagX02.x02bh = 2 andalso NagX02.x02bj = 53 andalso NagX02.x02be = 15
        andalso NagX02.x02da andalso NagX02.x02dj
      val () = recordCheck (c, "p0-a02-x01-x02/self/ieee754-laws",
        x02SelfOk, "X02 IEEE-754 binary64 laws")

      (* Tier 1: Python mpmath (50 digits) + numpy.finfo(np.float64) *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p0-a02-x01-x02/py-mpmath-finfo", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import struct, numpy as np, mpmath as mp",
              "mp.mp.dps = 50",
              "def fhex(x): return struct.pack('>d', float(x)).hex()",
              "def mpf_hex(x): return fhex(float(x))",
              "fi = np.finfo(np.float64)",
              "print('EPS_HEX|' + fhex(fi.eps))",
              "print('UNIT_HEX|' + fhex(0.5 * fi.eps))",
              "print('TINY_HEX|' + fhex(fi.tiny))",
              "print('MAX_HEX|' + fhex(fi.max))",
              "print('SUBNORM_HEX|' + fhex(np.nextafter(0.0, 1.0)))",
              "print('MINEXP|' + str(int(fi.minexp) + 1))",
              "print('MAXEXP|' + str(int(fi.maxexp)))",
              "print('DIGITS|' + str(int(fi.nmant) + 1))",
              "print('DECDIG|' + str(int(fi.precision)))",
              "print('PI_HEX|' + mpf_hex(mp.pi))",
              "print('EULER_HEX|' + mpf_hex(mp.euler))",
              "print('E_HEX|' + mpf_hex(mp.e))",
              "print('LN2_HEX|' + mpf_hex(mp.log(2)))",
              "print('LN10_HEX|' + mpf_hex(mp.log(10)))",
              "print('CATALAN_HEX|' + mpf_hex(mp.catalan))",
              "z = mp.mpc(-2.5, -3.7)",
              "s = mp.sqrt(z)",
              "print('SQRT_Q3_RE|' + repr(float(s.real)))",
              "print('SQRT_Q3_IM|' + repr(float(s.imag)))",
              "print('ABS_Q3|' + repr(float(abs(z))))",
              "q = mp.mpc(1.7, -2.3) / mp.mpc(-0.9, 3.1)",
              "print('DIV_RE|' + repr(float(q.real)))",
              "print('DIV_IM|' + repr(float(q.imag)))",
              "zt = mp.mpc(1e-12, -2e-12)",
              "em = mp.expm1(zt)",
              "lp = mp.log1p(zt)",
              "print('EXPM1_RE|' + repr(float(em.real)))",
              "print('EXPM1_IM|' + repr(float(em.imag)))",
              "print('LOG1P_RE|' + repr(float(lp.real)))",
              "print('LOG1P_IM|' + repr(float(lp.imag)))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p0_a02_x01_x02", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-a02-x01-x02/py-exec", false, msg)
            else
              let
                fun checkHex (lbl, actual, key) =
                  case findKv (kvs, key) of
                    SOME expH =>
                      let val gotH = realToHex64 actual
                      in recordCheck (c, "p0-a02-x01-x02/py/" ^ lbl, gotH = expH,
                           "got=" ^ gotH ^ " exp=" ^ expH)
                      end
                  | NONE => recordCheck (c, "p0-a02-x01-x02/py/" ^ lbl, false, "missing key " ^ key)
                fun checkIntKv (lbl, actual, key) =
                  case Option.mapPartial parseIntOpt (findKv (kvs, key)) of
                    SOME expN =>
                      recordCheck (c, "p0-a02-x01-x02/py/" ^ lbl, actual = expN,
                        "got=" ^ intAscii actual ^ " exp=" ^ intAscii expN)
                  | NONE => recordCheck (c, "p0-a02-x01-x02/py/" ^ lbl, false, "missing/bad int " ^ key)
                fun checkRealUlp (lbl, actual, key, maxUlp) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME expR =>
                      let val u = ulpDiff (actual, expR)
                      in recordCheck (c, "p0-a02-x01-x02/py/" ^ lbl, u <= maxUlp,
                           "ulpDiff=" ^ realAscii u ^ " got=" ^ realAscii actual ^ " exp=" ^ realAscii expR)
                      end
                  | NONE => recordCheck (c, "p0-a02-x01-x02/py/" ^ lbl, false, "missing/bad real " ^ key)
                val sqQ3 = NagA02.a02aa {re = ~2.5, im = ~3.7}
                val absQ3 = NagA02.a02ab {re = ~2.5, im = ~3.7}
                val emTiny = NagA02.nag_complex_expm1 {re = 1.0e~12, im = ~2.0e~12}
                val lpTiny = NagA02.nag_complex_log1p {re = 1.0e~12, im = ~2.0e~12}
              in
                checkHex ("finfo-eps", FC.machineEps, "EPS_HEX");
                checkHex ("finfo-unitRoundoff-x02aj", NagX02.x02aj, "UNIT_HEX");
                checkHex ("finfo-tiny-x02ak", NagX02.x02ak, "TINY_HEX");
                checkHex ("finfo-max-x02al", NagX02.x02al, "MAX_HEX");
                checkHex ("finfo-subnormal", FC.minSubnormalPos, "SUBNORM_HEX");
                checkIntKv ("finfo-minExp-x02bk", NagX02.x02bk, "MINEXP");
                checkIntKv ("finfo-maxExp-x02bl", NagX02.x02bl, "MAXEXP");
                checkIntKv ("finfo-digits-x02bj", NagX02.x02bj, "DIGITS");
                checkIntKv ("finfo-decimalDigits-x02be", NagX02.x02be, "DECDIG");
                checkHex ("mpmath-pi-x01aa", NagX01.x01aa, "PI_HEX");
                checkHex ("mpmath-euler-x01ab", NagX01.x01ab, "EULER_HEX");
                checkHex ("mpmath-e", FC.e, "E_HEX");
                checkHex ("mpmath-ln2", FC.ln2, "LN2_HEX");
                checkHex ("mpmath-ln10", FC.ln10, "LN10_HEX");
                checkHex ("mpmath-catalan", FC.catalan, "CATALAN_HEX");
                checkRealUlp ("mpmath-sqrt-q3-re", #re sqQ3, "SQRT_Q3_RE", 4.0);
                checkRealUlp ("mpmath-sqrt-q3-im", #im sqQ3, "SQRT_Q3_IM", 4.0);
                checkRealUlp ("mpmath-abs-q3", absQ3, "ABS_Q3", 2.0);
                checkRealUlp ("mpmath-div-re", #re divGot, "DIV_RE", 4.0);
                checkRealUlp ("mpmath-div-im", #im divGot, "DIV_IM", 4.0);
                checkRealUlp ("mpmath-expm1-tiny-re", #re emTiny, "EXPM1_RE", 4.0);
                checkRealUlp ("mpmath-expm1-tiny-im", #im emTiny, "EXPM1_IM", 4.0);
                checkRealUlp ("mpmath-log1p-tiny-re", #re lpTiny, "LOG1P_RE", 4.0);
                checkRealUlp ("mpmath-log1p-tiny-im", #im lpTiny, "LOG1P_IM", 4.0)
              end
          end
    in
      ()
    end

  (* ---- Suite 2: p0-x03-dotacc ---- *)

  fun suiteP0X03DotAcc (c : ctx) : unit =
    let
      (* 1400-bit RealBall covers exponent spans from 1e100 down to minSubnormalPos (2^-1074) exactly. *)
      val prec = 1400
      fun rbSum (xs : real list) : RB.t =
        List.foldl (fn (x, acc) => RB.add prec (acc, RB.fromRealExact x)) RB.zero xs
      fun rbDot (xs : real list, ys : real list) : RB.t =
        ListPair.foldl (fn (x, y, acc) =>
          RB.add prec (acc, RB.mul prec (RB.fromRealExact x, RB.fromRealExact y))) RB.zero (xs, ys)

      val halfUlp1 = Real.fromManExp {man = 1.0, exp = ~53}
      val qtrUlp1  = Real.fromManExp {man = 1.0, exp = ~54}

      val sumCases : (string * real list) list = [
        ("shewchuk-1e100", [1.0, 1.0e100, 1.0, ~1.0e100]),
        ("tie-even-down", [1.0, halfUlp1]),
        ("tie-even-up", [1.0, halfUlp1, qtrUlp1]),
        ("multi-scale-cancel", [1.0e100, 1.0e50, 1.0e16, 0.3, 0.7, ~1.0e100, ~1.0e50, ~1.0e16, 1.0e~20, ~1.0e~20]),
        ("alternating-cancel", [1.0e20, 1.0e10, 0.1, 0.2, ~1.0e20, 0.3, ~1.0e10, ~0.6]),
        ("subnormal-plus-normal", [1.0e30, FC.minSubnormalPos, FC.minSubnormalPos, ~1.0e30])
      ]

      val dotCases : (string * real list * real list) list = [
        ("cancel-1e16", [1.0e16, 1.0, ~1.0e16], [1.0, 3.25, 1.0]),
        ("cancel-1e100", [1.0e100, 1.0, ~1.0e100, 1.0e~100], [1.0, 2.5, 1.0, 4.0]),
        ("dekker-cancel", [1.0e8 + 1.0, ~(1.0e8), 1.0, 0.125], [1.0e8 + 1.0, 1.0e8 + 2.0, 3.0, 8.0]),
        ("tie-dot-up", [1.0, 1.0, 1.0], [1.0, halfUlp1, qtrUlp1]),
        ("ill-cond-6", [1.0e12, 1.0e6, 1.0, ~1.0e12, ~1.0e6, 1.0e~6],
                       [1.0e12, 1.0e6, 7.0, 1.0e12, 1.0e6, 5.0e6])
      ]

      val cDotZ : C.t list = [
        {re = 1.0e100, im = ~1.0e100},
        {re = 2.0, im = 3.0},
        {re = ~1.0e100, im = 1.0e100},
        {re = 0.25, im = ~0.5}
      ]
      val cDotW : C.t list = [
        {re = 1.0, im = 0.0},
        {re = 4.0, im = ~1.0},
        {re = 1.0, im = 0.0},
        {re = 8.0, im = 2.0}
      ]

      (* Tier 3: Rune certified RealBall checks *)
      val () = List.app (fn (tag, xs) =>
        let
          val got = NagX03.nag_real_sum_exact (RealVector.fromList xs)
          val exactB = rbSum xs
        in
          recordCheck (c, "p0-x03-dotacc/realball/sum-" ^ tag,
            realNearBall (prec, 0.51, got, exactB),
            "sumExact=" ^ realAscii got ^ " vs RealBall(1400b)")
        end) sumCases

      val () = List.app (fn (tag, xs, ys) =>
        let
          val got = NagX03.x03aaExact (RealVector.fromList xs, RealVector.fromList ys)
          val exactB = rbDot (xs, ys)
        in
          recordCheck (c, "p0-x03-dotacc/realball/dot-" ^ tag,
            realNearBall (prec, 0.51, got, exactB),
            "x03aaExact=" ^ realAscii got ^ " vs RealBall(1400b)")
        end) dotCases

      val () =
        let
          val gotC = NagX03.x03abExact (Vector.fromList cDotZ, Vector.fromList cDotW)
          val exactCB =
            ListPair.foldl (fn (z, w, acc) =>
              let
                val zb = CB.rect (RB.fromRealExact (#re z), RB.fromRealExact (#im z))
                val wb = CB.rect (RB.fromRealExact (#re w), RB.fromRealExact (#im w))
              in
                CB.add prec (acc, CB.mul prec (zb, wb))
              end) CB.zero (cDotZ, cDotW)
        in
          recordCheck (c, "p0-x03-dotacc/realball/complex-dot-exact",
            complexNearBall (prec, 0.51, gotC, exactCB),
            "x03abExact vs ComplexBall(1400b)")
        end

      (* Tier 4: Self-verifiers for TwoSum, TwoProd, Dot2, DotAdd2, Hermitian *)
      val selfOk =
        let
          val (s, e) = DA.twoSum (1.0e16, 1.0)
          val (p, pe) = DA.twoProd (1.0 + FC.machineEps, 1.0 + FC.machineEps)
          val xs = RealVector.fromList [1.0e16, 1.0, ~1.0e16]
          val ys = RealVector.fromList [1.0, 3.25, 1.0]
          val u = Vector.fromList [{re = 3.0, im = 4.0}, {re = ~1.0, im = 2.0}]
          val h = NagX03.x03abConj (u, u)
        in
          Real.== (s, 1.0e16) andalso Real.== (e, 1.0)
          andalso Real.isFinite p andalso Real.isFinite pe
          andalso Real.== (NagX03.x03aa (xs, ys), 3.25)
          andalso Real.== (NagX03.x03aaAdd (5.0, xs, ys), 8.25)
          andalso Real.== (NagX03.x03aaK (3, xs, ys), 3.25)
          andalso approxRelTol (1e~14, 0.0, #re h, 30.0)
          andalso Real.== (#im h, 0.0)
        end
      val () = recordCheck (c, "p0-x03-dotacc/self/eft-and-dot2", selfOk, "TwoSum/TwoProd/Dot2/Hermitian")

      (* Tier 1: Bit-for-bit Python math.fsum / math.sumprod *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p0-x03-dotacc/py-fsum-sumprod", #note (#python3 (#oracles c)))
        else
          let
            val sumLines = List.map (fn (tag, xs) =>
              "print('SUM_" ^ tag ^ "|' + fhex(math.fsum(from_hex_list(" ^ realListToHexPy xs ^ "))))") sumCases
            val dotLines = List.map (fn (tag, xs, ys) =>
              "print('DOT_" ^ tag ^ "|' + fhex(math.sumprod(from_hex_list(" ^ realListToHexPy xs ^ "), from_hex_list(" ^ realListToHexPy ys ^ "))))") dotCases
            val cReA = List.map #re cDotZ @ List.map (fn z => ~(#im z)) cDotZ
            val cReB = List.map #re cDotW @ List.map #im cDotW
            val cImA = List.map #re cDotZ @ List.map #im cDotZ
            val cImB = List.map #im cDotW @ List.map #re cDotW
            val pyLines =
              [
                "import math, struct",
                "def from_hex_list(hs): return [struct.unpack('>d', bytes.fromhex(h))[0] for h in hs]",
                "def fhex(x): return struct.pack('>d', float(x)).hex()"
              ]
              @ sumLines
              @ dotLines
              @ [
                "print('CDOT_RE|' + fhex(math.sumprod(from_hex_list(" ^ realListToHexPy cReA ^ "), from_hex_list(" ^ realListToHexPy cReB ^ "))))",
                "print('CDOT_IM|' + fhex(math.sumprod(from_hex_list(" ^ realListToHexPy cImA ^ "), from_hex_list(" ^ realListToHexPy cImB ^ "))))"
              ]
            val (okRun, kvs, msg) = runPythonScript (c, "p0_x03_dotacc", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-x03-dotacc/py-exec", false, msg)
            else
              let
                fun checkExactHex (lbl, got, key) =
                  case findKv (kvs, key) of
                    SOME expH =>
                      let val gotH = realToHex64 got
                      in recordCheck (c, "p0-x03-dotacc/py-bitexact/" ^ lbl, gotH = expH,
                           "got=" ^ gotH ^ " (" ^ realAscii got ^ ") exp=" ^ expH)
                      end
                  | NONE => recordCheck (c, "p0-x03-dotacc/py-bitexact/" ^ lbl, false, "missing key " ^ key)
                val gotC = NagX03.x03abExact (Vector.fromList cDotZ, Vector.fromList cDotW)
              in
                List.app (fn (tag, xs) =>
                  checkExactHex ("fsum-" ^ tag, DA.sumExact (RealVector.fromList xs), "SUM_" ^ tag)) sumCases;
                List.app (fn (tag, xs, ys) =>
                  checkExactHex ("sumprod-" ^ tag,
                    NagX03.x03aaExact (RealVector.fromList xs, RealVector.fromList ys),
                    "DOT_" ^ tag)) dotCases;
                checkExactHex ("complex-sumprod-re", #re gotC, "CDOT_RE");
                checkExactHex ("complex-sumprod-im", #im gotC, "CDOT_IM")
              end
          end
    in
      ()
    end

  (* ---- Suite 3: p0-m01-rank ---- *)

  fun suiteP0M01Rank (c : ctx) : unit =
    let
      val cases : (string * real list) list = [
        ("ties", [10.0, 20.0, 20.0, 30.0, 10.0, 20.0, ~5.0, ~5.0]),
        ("all-equal", [4.2, 4.2, 4.2, 4.2]),
        ("distinct-mixed", [3.5, ~1.25, 0.0, 9.75, ~100.0, 0.001]),
        ("rev-ties", [5.0, 4.0, 3.0, 3.0, 2.0, 1.0, 1.0])
      ]

      (* Tier 4: Self-verifiers for NagM01 sort/rank/reorder/invert/check/bsearch *)
      val () = List.app (fn (tag, xs) =>
        let
          val v = Vector.fromList xs
          val pAsc = NagM01.m01da NagM01.Ascending v
          val pInv = NagM01.m01za pAsc
          val sorted = NagM01.m01ca NagM01.Ascending v
          val reordered = NagM01.m01ea (pAsc, v)
          val roundtrip = NagM01.m01ea (pInv, reordered)
          fun vecEqReal (a, b) =
            Vector.length a = Vector.length b andalso
            List.all (fn i => Real.== (Vector.sub (a, i), Vector.sub (b, i)))
              (List.tabulate (Vector.length a, fn i => i))
          val ok =
            NagM01.m01zb pAsc
            andalso NagM01.m01zb pInv
            andalso vecEqReal (reordered, sorted)
            andalso vecEqReal (roundtrip, v)
            andalso (case NagM01.m01nb (sorted, Vector.sub (v, 0)) of SOME _ => true | NONE => false)
        in
          recordCheck (c, "p0-m01-rank/self/" ^ tag, ok, "sort/rank/perm/invert/bsearch invariants")
        end) cases

      (* Tier 2: Live R 4.3 rank(ties.method=...) and order(...) *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#rscript (#oracles c))) then
          recordSkippedOracle (c, "p0-m01-rank/r-rank-order", #note (#rscript (#oracles c)))
        else
          let
            val rLines =
              List.concat (List.map (fn (tag, xs) => [
                "x <- " ^ realListToR xs,
                "cat('ORD_ASC_" ^ tag ^ "|', paste(order(x) - 1L, collapse=','), '\\n', sep='')",
                "cat('ORD_DESC_" ^ tag ^ "|', paste(order(x, decreasing=TRUE) - 1L, collapse=','), '\\n', sep='')",
                "cat('RANK_AVG_" ^ tag ^ "|', paste(format(rank(x, ties.method='average'), digits=17), collapse=','), '\\n', sep='')",
                "cat('RANK_MIN_" ^ tag ^ "|', paste(format(rank(x, ties.method='min'), digits=17), collapse=','), '\\n', sep='')",
                "cat('RANK_MAX_" ^ tag ^ "|', paste(format(rank(x, ties.method='max'), digits=17), collapse=','), '\\n', sep='')",
                "cat('RANK_ORD_" ^ tag ^ "|', paste(format(rank(x, ties.method='first'), digits=17), collapse=','), '\\n', sep='')",
                "cat('RANK_DENSE_" ^ tag ^ "|', paste(format(as.numeric(match(x, sort(unique(x)))), digits=17), collapse=','), '\\n', sep='')"
              ]) cases)
            val (okRun, kvs, msg) = runRScript (c, "p0_m01_rank", rLines)
          in
            if not okRun then
              recordCheck (c, "p0-m01-rank/r-exec", false, msg)
            else
              let
                fun checkIntVec (lbl, got : int vector, key : string) =
                  case Option.mapPartial parseIntListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p0-m01-rank/r/" ^ lbl, vecToList got = exp,
                        "order mismatch for " ^ lbl)
                  | NONE => recordCheck (c, "p0-m01-rank/r/" ^ lbl, false, "missing/bad key " ^ key)
                fun checkRankVec (lbl, got : real vector, key : string) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      let
                        val gotL = vecToList got
                        val ok = List.length gotL = List.length exp andalso
                                 ListPair.all (fn (a, b) => Real.== (a, b)) (gotL, exp)
                      in
                        recordCheck (c, "p0-m01-rank/r/" ^ lbl, ok, "rank mismatch for " ^ lbl)
                      end
                  | NONE => recordCheck (c, "p0-m01-rank/r/" ^ lbl, false, "missing/bad key " ^ key)
              in
                List.app (fn (tag, xs) =>
                  let val v = Vector.fromList xs
                  in
                    checkIntVec ("order-asc-" ^ tag, NagM01.m01da NagM01.Ascending v, "ORD_ASC_" ^ tag);
                    checkIntVec ("order-desc-" ^ tag, NagM01.m01da NagM01.Descending v, "ORD_DESC_" ^ tag);
                    checkRankVec ("rank-average-" ^ tag, Rank.rankReal Rank.Average v, "RANK_AVG_" ^ tag);
                    checkRankVec ("rank-min-" ^ tag, Rank.rankReal Rank.Min v, "RANK_MIN_" ^ tag);
                    checkRankVec ("rank-max-" ^ tag, Rank.rankReal Rank.Max v, "RANK_MAX_" ^ tag);
                    checkRankVec ("rank-ordinal-" ^ tag, Rank.rankReal Rank.Ordinal v, "RANK_ORD_" ^ tag);
                    checkRankVec ("rank-dense-" ^ tag, Rank.rankReal Rank.Dense v, "RANK_DENSE_" ^ tag)
                  end) cases
              end
          end
    in
      ()
    end

  (* ---- Suite 4: p0-g05-prng-qmc ---- *)

  fun suiteP0G05PrngQmc (c : ctx) : unit =
    let
      fun drawWords (0, s, acc) = (List.rev acc, s)
        | drawWords (n, s, acc) =
            let val (w, s') = RE.word64 s
            in drawWords (n - 1, s', w :: acc) end

      (* Tier 4: Self-verifiers for all RandomEngine families, skipAhead, leapfrog, Qmc, LHS *)
      val mt0 = RE.init (RE.Mt19937_64, 0w5489)
      val (mtSkip, _) = RE.word64 (RE.skipAhead (IntInf.fromInt 9999, mt0))
      val () = recordCheck (c, "p0-g05-prng-qmc/self/mt19937_64-10000th-skip",
        mtSkip = 0w9981545732273789042, "MT19937-64 skipAhead(9999) = ISO 10000th")

      val mrg0 = RE.initArray (RE.Mrg32k3a,
        Vector.fromList [0w12345, 0w12345, 0w12345, 0w12345, 0w12345, 0w12345])
      val (mrgSeq, _) = drawWords (50, mrg0, [])
      val (mrgSkip49, _) = RE.word64 (RE.skipAhead (IntInf.fromInt 49, mrg0))
      val jump127 = IntInf.<< (IntInf.fromInt 1, 0w127)
      val mrgStream2 = RE.skipAhead (jump127, mrg0)
      val mrgExp2 = RE.initArray (RE.Mrg32k3a,
        Vector.fromList [0w3692455944, 0w1366884236, 0w2968912127,
                         0w335948734, 0w4161675175, 0w475798818])
      val () = recordCheck (c, "p0-g05-prng-qmc/self/mrg32k3a-skip-and-2^127",
        mrgSkip49 = List.nth (mrgSeq, 49)
        andalso #1 (drawWords (5, mrgStream2, [])) = #1 (drawWords (5, mrgExp2, [])),
        "MRG32k3a skipAhead + L'Ecuyer 2^127 jump")

      val xosh0 = RE.initArray (RE.Xoshiro256pp, Vector.fromList [0w1, 0w2, 0w3, 0w4])
      val jump128 = IntInf.<< (IntInf.fromInt 1, 0w128)
      val (xoshJump, _) = RE.word64 (RE.skipAhead (jump128, xosh0))
      val () = recordCheck (c, "p0-g05-prng-qmc/self/xoshiro256pp-2^128",
        xoshJump = 0wxEC879073673DF437, "Xoshiro256++ 2^128 jump")

      (* Leapfrog & serialization roundtrip on PCG64 *)
      val pcg42 = RE.init (RE.Pcg64, 0w42)
      val (pcg8, _) = drawWords (8, pcg42, [])
      val lf1 = RE.leapfrog {streams = 4, index = 1} pcg42
      val (lf1a, lf1') = RE.word64 lf1
      val (lf1b, _) = RE.word64 lf1'
      val serOk =
        case RE.fromString (RE.toString pcg42) of
          SOME r => #1 (drawWords (4, r, [])) = List.take (pcg8, 4)
        | NONE => false
      val () = recordCheck (c, "p0-g05-prng-qmc/self/pcg64-leapfrog-serialize",
        lf1a = List.nth (pcg8, 1) andalso lf1b = List.nth (pcg8, 5) andalso serOk,
        "PCG64 leapfrog & toString/fromString")

      (* LHS exact stratification check *)
      val (lhsPts, _) = Qmc.latinHypercube {dim = 4, n = 16, centered = false, rng = Random.fromSeed 0w99}
      val lhsOk =
        Vector.length lhsPts = 16 andalso
        List.all (fn j =>
          let
            val seen = Array.array (16, false)
            fun go i =
              if i >= 16 then true
              else
                let
                  val x = RealVector.sub (Vector.sub (lhsPts, i), j)
                  val b = Real.floor (x * 16.0)
                in
                  if x < 0.0 orelse x >= 1.0 orelse b < 0 orelse b >= 16 orelse Array.sub (seen, b) then false
                  else (Array.update (seen, b, true); go (i + 1))
                end
          in
            go 0
          end) [0, 1, 2, 3]
      val () = recordCheck (c, "p0-g05-prng-qmc/self/lhs-stratification",
        lhsOk, "LHS 16x4 exact 1-per-stratum bijection")

      (* 4D QMC integration self-check *)
      val qmcInt =
        let
          val s0 = Qmc.init {sequence = Qmc.Sobol, dim = 4, scrambling = Qmc.Unscrambled, skip = 0}
          val (pts, _) = Qmc.take (1024, s0)
          val halfPi = 0.5 * FC.pi
          fun f pt =
            let
              fun go (j, acc) =
                if j >= 4 then acc
                else go (j + 1, acc * halfPi * Math.sin (FC.pi * RealVector.sub (pt, j)))
            in go (0, 1.0) end
          val sum = Vector.foldl (fn (pt, acc) => acc + f pt) 0.0 pts
        in
          sum / 1024.0
        end
      val () = recordCheck (c, "p0-g05-prng-qmc/self/sobol-4d-integral",
        ConfHarness.approxAbs 0.005 (qmcInt, 1.0),
        "Sobol 4D integral=" ^ realAscii qmcInt ^ " vs 1.0")

      (* Tier 1: Live Python NumPy PCG64DXSM + SciPy qmc.Sobol & qmc.Halton *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p0-g05-prng-qmc/py-pcg64-sobol", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import struct, numpy as np",
              "from scipy.stats import qmc",
              "def fhex(x): return struct.pack('>d', float(x)).hex()",
              "def pcg_from_seed(seed):",
              "    inc = (0x2360ED051FC65DA4 << 64) | 0x4385DF649FCCF645",
              "    mult = 0xDA942042E4DD58B5",
              "    m128 = (1 << 128) - 1",
              "    s = (0 * mult + inc) & m128",
              "    s = ((s + seed) * mult + inc) & m128",
              "    bg = np.random.PCG64DXSM(0)",
              "    bg.state = {'bit_generator': 'PCG64DXSM', 'state': {'state': s, 'inc': inc}, 'has_uint32': 0, 'uinteger': 0}",
              "    return bg",
              "for seed in (42, 1337):",
              "    bg = pcg_from_seed(seed)",
              "    ws = [f'{int(bg.random_raw()):016x}' for _ in range(8)]",
              "    print(f'PCG_{seed}_8|' + ','.join(ws))",
              "    bg.advance(123456789 - 8)",
              "    print(f'PCG_{seed}_ADV|' + f'{int(bg.random_raw()):016x}')",
              "sob10 = qmc.Sobol(d=10, scramble=False)",
              "pts10 = sob10.random(8)",
              "for i in range(8):",
              "    print(f'SOB10_{i}|' + ','.join(fhex(v) for v in pts10[i]))",
              "sob1000 = qmc.Sobol(d=1000, scramble=False)",
              "sob1000.fast_forward(100)",
              "p100 = sob1000.random(1)[0]",
              "probes = [0, 1, 15, 99, 500, 999]",
              "print('SOB1000_100|' + ','.join(fhex(p100[j]) for j in probes))",
              "sob1000.fast_forward(100000 - 101)",
              "p100k = sob1000.random(1)[0]",
              "print('SOB1000_100K|' + ','.join(fhex(p100k[j]) for j in probes))",
              "hal5 = qmc.Halton(d=5, scramble=False)",
              "hpts = hal5.random(8)",
              "for i in range(8):",
              "    print(f'HAL5_{i}|' + ','.join(repr(float(v)) for v in hpts[i]))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p0_g05_prng_qmc", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-g05-prng-qmc/py-exec", false, msg)
            else
              let
                fun checkPcgSeed (seedInt : int) =
                  let
                    val s0 = RE.init (RE.Pcg64, Word64.fromInt seedInt)
                    val (ws, _) = drawWords (8, s0, [])
                    val got8 = String.concatWith "," (List.map word64ToHexLower ws)
                    val (wAdv, _) = RE.word64 (RE.skipAhead (IntInf.fromInt 123456789, s0))
                    val gotAdv = word64ToHexLower wAdv
                    val tag = Int.toString seedInt
                  in
                    recordCheck (c, "p0-g05-prng-qmc/py/pcg64dxsm-seed-" ^ tag ^ "-8words",
                      findKv (kvs, "PCG_" ^ tag ^ "_8") = SOME got8,
                      "PCG64DXSM raw words seed=" ^ tag);
                    recordCheck (c, "p0-g05-prng-qmc/py/pcg64dxsm-seed-" ^ tag ^ "-advance",
                      findKv (kvs, "PCG_" ^ tag ^ "_ADV") = SOME gotAdv,
                      "PCG64DXSM skipAhead(123456789) seed=" ^ tag)
                  end
                val () = (checkPcgSeed 42; checkPcgSeed 1337)

                val (sPts10, _) = Qmc.take (8, Qmc.init {sequence = Qmc.Sobol, dim = 10, scrambling = Qmc.Unscrambled, skip = 0})
                val () = List.app (fn i =>
                  let
                    val pt = Vector.sub (sPts10, i)
                    val gotHex = String.concatWith "," (List.map realToHex64 (realVecToList pt))
                  in
                    recordCheck (c, "p0-g05-prng-qmc/py/sobol-d10-pt" ^ Int.toString i,
                      findKv (kvs, "SOB10_" ^ Int.toString i) = SOME gotHex,
                      "Sobol d=10 point " ^ Int.toString i ^ " bit-exact vs SciPy")
                  end) [0, 1, 2, 3, 4, 5, 6, 7]

                val probes = [0, 1, 15, 99, 500, 999]
                val (p100, _) = Qmc.next (Qmc.init {sequence = Qmc.Sobol, dim = 1000, scrambling = Qmc.Unscrambled, skip = 100})
                val got100 = String.concatWith "," (List.map (fn j => realToHex64 (RealVector.sub (p100, j))) probes)
                val () = recordCheck (c, "p0-g05-prng-qmc/py/sobol-d1000-skip100",
                  findKv (kvs, "SOB1000_100") = SOME got100,
                  "Sobol d=1000 skip=100 bit-exact vs SciPy")

                val (p100k, _) = Qmc.next (Qmc.fastForward (100000,
                  Qmc.init {sequence = Qmc.Sobol, dim = 1000, scrambling = Qmc.Unscrambled, skip = 0}))
                val got100k = String.concatWith "," (List.map (fn j => realToHex64 (RealVector.sub (p100k, j))) probes)
                val () = recordCheck (c, "p0-g05-prng-qmc/py/sobol-d1000-ff100000",
                  findKv (kvs, "SOB1000_100K") = SOME got100k,
                  "Sobol d=1000 fastForward=100000 bit-exact vs SciPy")

                val (hPts5, _) = Qmc.take (8, Qmc.init {sequence = Qmc.Halton, dim = 5, scrambling = Qmc.Unscrambled, skip = 0})
                val () = List.app (fn i =>
                  case Option.mapPartial parseRealListCsv (findKv (kvs, "HAL5_" ^ Int.toString i)) of
                    SOME expL =>
                      recordCheck (c, "p0-g05-prng-qmc/py/halton-d5-pt" ^ Int.toString i,
                        realVecNear (1e~14, Vector.sub (hPts5, i), expL),
                        "Halton d=5 point " ^ Int.toString i ^ " vs SciPy")
                  | NONE =>
                      recordCheck (c, "p0-g05-prng-qmc/py/halton-d5-pt" ^ Int.toString i, false, "missing HAL5"))
                  [0, 1, 2, 3, 4, 5, 6, 7]
              in
                ()
              end
          end
    in
      ()
    end

  (* ---- Suite 5: p0-float-realvec ---- *)

  fun suiteP0FloatRealVec (c : ctx) : unit =
    let
      (* 1. PeriodicCubic spline & Spline.integrate *)
      val nPer = 8
      val perXsL = List.tabulate (nPer + 1, fn i => Real.fromInt i * FC.twoPi / Real.fromInt nPer)
      fun perFn x = Math.sin x + 0.5 * Math.cos (2.0 * x)
      val perYsL = List.tabulate (nPer + 1, fn i =>
        if i = nPer then perFn 0.0 else perFn (List.nth (perXsL, i)))
      val perSpline = Spline.fit Spline.PeriodicCubic (RealVector.fromList perXsL, RealVector.fromList perYsL)
      val perEvalPts = [0.35, 1.4, 2.75, 4.1, 5.9]
      val perVals = List.map (fn x => Spline.eval (perSpline, x)) perEvalPts
      val perDerivs = List.map (fn x => Spline.deriv (perSpline, x)) perEvalPts
      val perD2s = List.map (fn x => Spline.secondDeriv (perSpline, x)) perEvalPts
      val perIntFull = Spline.integrate (perSpline, 0.0, FC.twoPi)
      val perIntSub = Spline.integrate (perSpline, 0.3, 4.7)

      (* Periodic self-verifiers *)
      val perSelfOk =
        ConfHarness.approxAbs 1e~12 (Spline.eval (perSpline, 0.0), Spline.eval (perSpline, FC.twoPi))
        andalso ConfHarness.approxAbs 1e~12 (Spline.deriv (perSpline, 0.0), Spline.deriv (perSpline, FC.twoPi))
        andalso ConfHarness.approxAbs 1e~11 (Spline.secondDeriv (perSpline, 0.0), Spline.secondDeriv (perSpline, FC.twoPi))
        andalso ConfHarness.approxAbs 1e~12 (perIntFull, 0.0)
      val () = recordCheck (c, "p0-float-realvec/self/periodic-cubic-boundary-and-integral",
        perSelfOk, "PeriodicCubic C2 periodicity & zero full-period integral")

      (* NotAKnot & PCHIP splines *)
      val nkXsL = [0.0, 0.4, 1.1, 1.9, 2.5, 3.0]
      val nkYsL = [0.0, 0.85, 1.6, 0.9, ~0.2, 0.5]
      val nkSpline = Spline.fit Spline.NotAKnotCubic (RealVector.fromList nkXsL, RealVector.fromList nkYsL)
      val pchipSpline = Spline.fit Spline.MonotonePchip (RealVector.fromList nkXsL, RealVector.fromList nkYsL)
      val nkEvalPts = [0.2, 0.75, 1.5, 2.2, 2.8]
      val nkVals = List.map (fn x => Spline.eval (nkSpline, x)) nkEvalPts
      val nkInt = Spline.integrate (nkSpline, 0.2, 2.8)
      val pchipVals = List.map (fn x => Spline.eval (pchipSpline, x)) nkEvalPts
      val nkAddOk =
        ConfHarness.approxAbs 1e~13
          (Spline.integrate (nkSpline, 0.2, 1.5) + Spline.integrate (nkSpline, 1.5, 2.8), nkInt)
      val () = recordCheck (c, "p0-float-realvec/self/spline-integrate-additivity",
        nkAddOk, "Spline.integrate additivity on [0.2, 1.5] + [1.5, 2.8]")

      (* 2. Optimize over unboxed RealVector.vector *)
      val brentRes = Optimize.brent {
        f = fn x => x * x * x - 2.0 * x - 5.0,
        a = 2.0, b = 3.0, tol = 1e~13, maxIter = 100
      }
      val brentMinRes = Optimize.brentMin {
        f = fn x => (x - 1.37) * (x - 1.37) + 0.25 * Math.cos (2.0 * x),
        a = 0.0, b = 3.0, tol = 1e~11, maxIter = 200
      }
      fun rosenObj (v : RealVector.vector) : real =
        let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
        in (1.0 - x) * (1.0 - x) + 100.0 * (y - x * x) * (y - x * x) end
      fun rosenGrad (v : RealVector.vector) : RealVector.vector =
        let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
        in RealVector.fromList [~2.0 * (1.0 - x) - 400.0 * x * (y - x * x), 200.0 * (y - x * x)] end
      val lbfgsRes = Optimize.lbfgs {
        objective = rosenObj, grad = rosenGrad,
        initial = RealVector.fromList [~1.2, 1.0],
        historySize = 10, gradTol = 1e~10, stepTol = 1e~12, maxIter = 500
      }
      val lbfgsBRes = Optimize.lbfgsB {
        objective = fn v =>
          let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
          in (x - 1.0) * (x - 1.0) + (y + 2.0) * (y + 2.0) end,
        grad = fn v =>
          let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
          in RealVector.fromList [2.0 * (x - 1.0), 2.0 * (y + 2.0)] end,
        initial = RealVector.fromList [3.0, 0.0],
        lower = Vector.fromList [SOME 2.0, SOME (~1.5)],
        upper = Vector.fromList [SOME 5.0, SOME 4.0],
        historySize = 8, gradTol = 1e~10, stepTol = 1e~12, maxIter = 200
      }
      val lmRes = Optimize.levenbergMarquardt {
        residuals = fn v =>
          let val a = RealVector.sub (v, 0) val b = RealVector.sub (v, 1)
          in RealVector.fromList [a * Math.exp (b * 0.0) - 2.0,
                                  a * Math.exp (b * 1.0) - 2.0 * Math.exp 0.5,
                                  a * Math.exp (b * 2.0) - 2.0 * Math.exp 1.0]
          end,
        initial = RealVector.fromList [1.0, 0.1],
        tol = 1e~11, maxIter = 200
      }
      val optSelfOk =
        #converged brentRes andalso ConfHarness.approxAbs 1e~12 (#value brentRes, 0.0)
        andalso #converged brentMinRes
        andalso #converged lbfgsRes andalso realVecNear (1e~7, #params lbfgsRes, [1.0, 1.0])
        andalso #converged lbfgsBRes andalso realVecNear (1e~8, #params lbfgsBRes, [2.0, ~1.5])
        andalso #converged lmRes andalso realVecNear (1e~8, #params lmRes, [2.0, 0.5])
      val () = recordCheck (c, "p0-float-realvec/self/optimize-realvec",
        optSelfOk, "brent/brentMin/lbfgs/lbfgsB/LM over RealVector")

      (* 3. Ode over unboxed RealVector.vector (Lotka-Volterra RK45 + stiff Rosenbrock23) *)
      val lvSol = Ode.solveIvp {
        method = Ode.DormandPrince45,
        rtol = 1e~9, atol = 1e~11, minStep = 1e~12,
        maxStep = NONE, initialStep = NONE, maxSteps = 50000
      } {
        rhs = fn (_, y) =>
          let val u = RealVector.sub (y, 0) val v = RealVector.sub (y, 1)
          in RealVector.fromList [1.5 * u - u * v, ~3.0 * v + u * v] end,
        t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [10.0, 5.0]
      }
      val lvAt1 = #eval lvSol 1.0
      val lvAt25 = #eval lvSol 2.5
      val lvAt5 = #eval lvSol 5.0
      (* Lotka-Volterra conserved invariant H(u, v) = u + v - 3*ln(u) - 1.5*ln(v) *)
      fun lvInvariant y =
        let val u = RealVector.sub (y, 0) val v = RealVector.sub (y, 1)
        in u + v - 3.0 * Math.ln u - 1.5 * Math.ln v end
      val h0 = lvInvariant (RealVector.fromList [10.0, 5.0])
      val lvSelfOk =
        #status lvSol = Ode.Completed
        andalso ConfHarness.approxAbs 1e~6 (lvInvariant lvAt1, h0)
        andalso ConfHarness.approxAbs 1e~6 (lvInvariant lvAt25, h0)
        andalso ConfHarness.approxAbs 1e~6 (lvInvariant lvAt5, h0)
      val () = recordCheck (c, "p0-float-realvec/self/ode-rk45-lotka-volterra-invariant",
        lvSelfOk, "DormandPrince45 Lotka-Volterra first-integral conservation")

      val stiffSol = Ode.solveIvp {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1e~7, atol = 1e~9, minStep = 1e~12,
        maxStep = NONE, initialStep = NONE, maxSteps = 50000
      } {
        rhs = fn (_, y) =>
          let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
          in RealVector.fromList [~1000.0 * y0 + 999.0 * y1, y0 - 2.0 * y1] end,
        t0 = 0.0, t1 = 2.0, y0 = RealVector.fromList [1.0, 0.0]
      }
      val stiffAt05 = #eval stiffSol 0.5
      val stiffAt2 = #eval stiffSol 2.0
      val () = recordCheck (c, "p0-float-realvec/self/ode-rosenbrock23-stiff",
        #status stiffSol = Ode.Completed
        andalso RealVector.all Real.isFinite stiffAt05
        andalso RealVector.all Real.isFinite stiffAt2,
        "Rosenbrock23Stiff completed cleanly on stiff linear system")

      (* Tier 1: Live Python SciPy CubicSpline(bc_type='periodic'), Pchip, solve_ivp, optimize *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p0-float-realvec/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import math, numpy as np",
              "from scipy.interpolate import CubicSpline, PchipInterpolator",
              "from scipy.integrate import solve_ivp",
              "from scipy.optimize import brentq, minimize_scalar, minimize, least_squares",
              "n = 8",
              "px = np.linspace(0.0, 2.0 * math.pi, n + 1)",
              "py = np.sin(px) + 0.5 * np.cos(2.0 * px)",
              "py[-1] = py[0]",
              "csp = CubicSpline(px, py, bc_type='periodic')",
              "pts = np.array([0.35, 1.4, 2.75, 4.1, 5.9])",
              "print('PER_VAL|' + ','.join(repr(float(v)) for v in csp(pts)))",
              "print('PER_D1|' + ','.join(repr(float(v)) for v in csp(pts, 1)))",
              "print('PER_D2|' + ','.join(repr(float(v)) for v in csp(pts, 2)))",
              "print('PER_INT_FULL|' + repr(float(csp.integrate(0.0, 2.0 * math.pi))))",
              "print('PER_INT_SUB|' + repr(float(csp.integrate(0.3, 4.7))))",
              "nkx = np.array([0.0, 0.4, 1.1, 1.9, 2.5, 3.0])",
              "nky = np.array([0.0, 0.85, 1.6, 0.9, -0.2, 0.5])",
              "csnk = CubicSpline(nkx, nky, bc_type='not-a-knot')",
              "pch = PchipInterpolator(nkx, nky)",
              "npts = np.array([0.2, 0.75, 1.5, 2.2, 2.8])",
              "print('NK_VAL|' + ','.join(repr(float(v)) for v in csnk(npts)))",
              "print('NK_INT|' + repr(float(csnk.integrate(0.2, 2.8))))",
              "print('PCHIP_VAL|' + ','.join(repr(float(v)) for v in pch(npts)))",
              "r_brent = brentq(lambda x: x**3 - 2.0*x - 5.0, 2.0, 3.0, xtol=1e-14, rtol=1e-14)",
              "r_min = minimize_scalar(lambda x: (x - 1.37)**2 + 0.25*math.cos(2.0*x), bounds=(0.0, 3.0), method='bounded', options={'xatol': 1e-13})",
              "r_lbfgsb = minimize(lambda v: (v[0]-1.0)**2 + (v[1]+2.0)**2, [3.0, 0.0], method='L-BFGS-B', bounds=[(2.0, 5.0), (-1.5, 4.0)])",
              "r_lm = least_squares(lambda v: [v[0]*math.exp(v[1]*0.0)-2.0, v[0]*math.exp(v[1]*1.0)-2.0*math.exp(0.5), v[0]*math.exp(v[1]*2.0)-2.0*math.exp(1.0)], [1.0, 0.1], method='lm')",
              "print('OPT_BRENT|' + repr(float(r_brent)))",
              "print('OPT_MIN1D|' + repr(float(r_min.x)))",
              "print('OPT_LBFGSB|' + ','.join(repr(float(v)) for v in r_lbfgsb.x))",
              "print('OPT_LM|' + ','.join(repr(float(v)) for v in r_lm.x))",
              "sol_lv = solve_ivp(lambda t, y: [1.5*y[0] - y[0]*y[1], -3.0*y[1] + y[0]*y[1]], (0.0, 5.0), [10.0, 5.0], method='RK45', t_eval=[1.0, 2.5, 5.0], rtol=1e-11, atol=1e-13)",
              "print('ODE_LV_1|' + repr(float(sol_lv.y[0, 0])) + ',' + repr(float(sol_lv.y[1, 0])))",
              "print('ODE_LV_25|' + repr(float(sol_lv.y[0, 1])) + ',' + repr(float(sol_lv.y[1, 1])))",
              "print('ODE_LV_5|' + repr(float(sol_lv.y[0, 2])) + ',' + repr(float(sol_lv.y[1, 2])))",
              "sol_st = solve_ivp(lambda t, y: [-1000.0*y[0] + 999.0*y[1], y[0] - 2.0*y[1]], (0.0, 2.0), [1.0, 0.0], method='Radau', t_eval=[0.5, 2.0], rtol=1e-11, atol=1e-13)",
              "print('ODE_STIFF_05|' + repr(float(sol_st.y[0, 0])) + ',' + repr(float(sol_st.y[1, 0])))",
              "print('ODE_STIFF_2|' + repr(float(sol_st.y[0, 1])) + ',' + repr(float(sol_st.y[1, 1])))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p0_float_realvec", pyLines)
          in
            if not okRun then
              recordCheck (c, "p0-float-realvec/py-exec", false, msg)
            else
              let
                fun checkRealList (lbl, got : real list, key : string, tol : real) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      let
                        val ok = List.length got = List.length exp andalso
                                 ListPair.all (fn (a, b) => ConfHarness.approxAbs tol (a, b)) (got, exp)
                      in
                        recordCheck (c, "p0-float-realvec/scipy/" ^ lbl, ok, "vs SciPy " ^ key)
                      end
                  | NONE => recordCheck (c, "p0-float-realvec/scipy/" ^ lbl, false, "missing/bad " ^ key)
                fun checkScalar (lbl, got : real, key : string, tol : real) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p0-float-realvec/scipy/" ^ lbl,
                        ConfHarness.approxAbs tol (got, exp),
                        "got=" ^ realAscii got ^ " exp=" ^ realAscii exp)
                  | NONE => recordCheck (c, "p0-float-realvec/scipy/" ^ lbl, false, "missing/bad " ^ key)
              in
                checkRealList ("periodic-cubic-eval", perVals, "PER_VAL", 1e~12);
                checkRealList ("periodic-cubic-deriv", perDerivs, "PER_D1", 1e~11);
                checkRealList ("periodic-cubic-secondDeriv", perD2s, "PER_D2", 1e~10);
                checkScalar ("periodic-cubic-integrate-full", perIntFull, "PER_INT_FULL", 1e~12);
                checkScalar ("periodic-cubic-integrate-sub", perIntSub, "PER_INT_SUB", 1e~12);
                checkRealList ("not-a-knot-eval", nkVals, "NK_VAL", 1e~12);
                checkScalar ("not-a-knot-integrate", nkInt, "NK_INT", 1e~12);
                checkRealList ("pchip-eval", pchipVals, "PCHIP_VAL", 1e~12);
                checkScalar ("optimize-brent", #root brentRes, "OPT_BRENT", 1e~12);
                checkScalar ("optimize-brentMin", #argMin brentMinRes, "OPT_MIN1D", 1e~8);
                checkRealList ("optimize-lbfgsB", realVecToList (#params lbfgsBRes), "OPT_LBFGSB", 1e~7);
                checkRealList ("optimize-lm", realVecToList (#params lmRes), "OPT_LM", 1e~7);
                checkRealList ("ode-rk45-lv-t1", realVecToList lvAt1, "ODE_LV_1", 1e~5);
                checkRealList ("ode-rk45-lv-t2.5", realVecToList lvAt25, "ODE_LV_25", 1e~5);
                checkRealList ("ode-rk45-lv-t5", realVecToList lvAt5, "ODE_LV_5", 1e~5);
                checkRealList ("ode-stiff-t0.5", realVecToList stiffAt05, "ODE_STIFF_05", 1e~4);
                checkRealList ("ode-stiff-t2", realVecToList stiffAt2, "ODE_STIFF_2", 1e~4)
              end
          end
    in
      ()
    end

  (* ---- Suite 6: p1-special-mpmath (S01-S22 & C05 Lambert W) ---- *)

  fun suiteP1SpecialMpmath (c : ctx) : unit =
    let
      (* Tier 5: Offline DLMF / Cody / Amos golden reference vectors (dlmf_special.tsv) *)
      val () =
        case readTsvRows "dlmf_special.tsv" of
          NONE => recordCheck (c, "p1-special-mpmath/golden/load", false, "missing dlmf_special.tsv")
        | SOME rows =>
            let
              val () = recordCheck (c, "p1-special-mpmath/golden/count",
                List.length rows >= 80, "rows=" ^ Int.toString (List.length rows))
              fun evalFn (fnName, a1, a2, a3, a4) : real option =
                case fnName of
                  "log1p" => SOME (NagS.s01ba a1)
                | "expm1" => SOME (Special.expm1 a1)
                | "expIntE1" => SOME (NagS.s13aa a1)
                | "expIntEi" => SOME (NagS.s13ab a1)
                | "sinIntSi" => SOME (NagS.s13ad a1)
                | "cosIntCi" => SOME (NagS.s13ac a1)
                | "sinhIntShi" => SOME (Special.sinhIntShi a1)
                | "coshIntChi" => SOME (Special.coshIntChi a1)
                | "gamma" => SOME (NagS.s14aa a1)
                | "lgamma" => SOME (NagS.s14ab a1)
                | "digamma" => SOME (NagS.s14ae a1)
                | "trigamma" => SOME (NagS.s14af a1)
                | "polygamma" => SOME (NagS.s14ad (Real.round a1, a2))
                | "regGammaP" => SOME (#p (NagS.s14ba (a1, a2)))
                | "regGammaQ" => SOME (#q (NagS.s14ba (a1, a2)))
                | "regBetaI" => SOME (Special.regBetaI (a1, a2, a3))
                | "erf" => SOME (NagS.s15ae a1)
                | "erfc" => SOME (NagS.s15ad a1)
                | "erfcx" => SOME (NagS.s15ag a1)
                | "dawson" => SOME (NagS.s15af a1)
                | "erfi" => SOME (NagS.s15df a1)
                | "owensT" => SOME (NagS.nag_specfun_owens_t (a1, a2))
                | "besselJ0" => SOME (NagS.s17ae a1)
                | "besselJ1" => SOME (NagS.s17af a1)
                | "besselY0" => SOME (NagS.s17ac a1)
                | "besselY1" => SOME (NagS.s17ad a1)
                | "besselJ" => SOME (Special.besselJ (a1, a2))
                | "besselY" => SOME (Special.besselY (a1, a2))
                | "airyAi" => SOME (NagS.s17ag a1)
                | "airyBi" => SOME (NagS.s17ah a1)
                | "airyAiPrime" => SOME (NagS.s17aj a1)
                | "airyBiPrime" => SOME (NagS.s17ak a1)
                | "besselJZero" => SOME (NagS.nag_specfun_bessel_j_zero (a1, Real.round a2))
                | "besselI0" => SOME (NagS.s18ae a1)
                | "besselI" => SOME (NagS.s18ek (a1, a2))
                | "besselIe" => SOME (Special.besselIe (a1, a2))
                | "besselK" => SOME (NagS.s18gk (a1, a2))
                | "besselKe" => SOME (Special.besselKe (a1, a2))
                | "kelvinBer" => SOME (NagS.s19aa a1)
                | "kelvinBei" => SOME (NagS.s19ab a1)
                | "kelvinKer" => SOME (NagS.s19ac a1)
                | "kelvinKei" => SOME (NagS.s19ad a1)
                | "struveH" => SOME (NagS.nag_specfun_struve_h (a1, a2))
                | "struveL" => SOME (NagS.nag_specfun_struve_l (a1, a2))
                | "fresnelS" => SOME (NagS.s20ac a1)
                | "fresnelC" => SOME (NagS.s20ad a1)
                | "ellipK" => SOME (NagS.s21bh a1)
                | "ellipE" => SOME (NagS.s21bj a1)
                | "ellipF" => SOME (NagS.s21be (a1, a2))
                | "ellipEInc" => SOME (NagS.s21bf (a1, a2))
                | "carlsonRf" => SOME (NagS.s21bb (a1, a2, a3))
                | "carlsonRd" => SOME (NagS.s21bc (a1, a2, a3))
                | "carlsonRc" => SOME (NagS.s21ba (a1, a2))
                | "carlsonRj" => SOME (NagS.s21bd (a1, a2, a3, a4))
                | "jacobiSn" => SOME (#sn (NagS.s21ca (a1, a2)))
                | "hyp1f1" => SOME (NagS.s22ba (a1, a2, a3))
                | "hypU" => SOME (NagS.s22bb (a1, a2, a3))
                | "hyp2f1" => SOME (NagS.s22be (a1, a2, a3, a4))
                | "riemannZeta" => SOME (NagS.nag_specfun_riemann_zeta a1)
                | "dilog" => SOME (NagS.nag_specfun_dilog a1)
                | "mathieuA" => SOME (NagS.s22za (Real.round a1, a2))
                | "mathieuB" => SOME (NagS.s22zb (Real.round a1, a2))
                | "lambertW0" => SOME (NagC05.c05ba (NagC05.PrincipalBranch, a1))
                | "lambertWm1" => SOME (NagC05.c05ba (NagC05.LowerBranch, a1))
                | _ => NONE
              fun checkRow cols =
                case cols of
                  [id, _, fnName, s1, s2, s3, s4, sExp, sRtol, sAtol, src] =>
                    let
                      val a1 = parseRealOrZero s1
                      val a2 = parseRealOrZero s2
                      val a3 = parseRealOrZero s3
                      val a4 = parseRealOrZero s4
                      val exp = parseRealOrZero sExp
                      val rtol = parseRealOrZero sRtol
                      val atol = parseRealOrZero sAtol
                    in
                      case evalFn (fnName, a1, a2, a3, a4) of
                        SOME got =>
                          recordCheck (c, "p1-special-mpmath/dlmf/" ^ id,
                            approxRelTol (rtol, atol, got, exp),
                            "got=" ^ realAscii got ^ " exp=" ^ realAscii exp ^ " (" ^ src ^ ")")
                      | NONE =>
                          recordCheck (c, "p1-special-mpmath/dlmf/" ^ id, false, "unknown fn " ^ fnName)
                    end
                | _ => recordCheck (c, "p1-special-mpmath/dlmf/malformed", false, "bad TSV row")
            in
              List.app checkRow rows
            end

      (* Tier 3: Certified 192-bit SpecialBall enclosures *)
      val prec = 192
      val ballChecks : (string * real * RB.t * real) list = [
        ("gamma-3.5", NagS.s14aa 3.5, SB.gammaReal prec (RB.fromRealExact 3.5), 16.0),
        ("digamma-2.25", NagS.s14ae 2.25, SB.digammaReal prec (RB.fromRealExact 2.25), 16.0),
        ("erf-1.25", NagS.s15ae 1.25, SB.erfReal prec (RB.fromRealExact 1.25), 16.0),
        ("erfc-4.0", NagS.s15ad 4.0, SB.erfcReal prec (RB.fromRealExact 4.0), 32.0),
        ("besselJ-2.5-3.0", Special.besselJ (2.5, 3.0),
          SB.besselJReal prec (RB.fromRealExact 2.5, RB.fromRealExact 3.0), 64.0),
        ("besselK-1.0-2.0", NagS.s18gk (1.0, 2.0),
          SB.besselKReal prec (RB.fromRealExact 1.0, RB.fromRealExact 2.0), 64.0),
        ("airyAi-1.5", NagS.s17ag 1.5, SB.airyAiReal prec (RB.fromRealExact 1.5), 64.0),
        ("zeta-3.0", NagS.nag_specfun_riemann_zeta 3.0, SB.zetaReal prec (RB.fromRealExact 3.0), 16.0),
        ("fresnelS-1.5", NagS.s20ac 1.5, SB.fresnelS prec (RB.fromRealExact 1.5), 32.0),
        ("fresnelC-1.5", NagS.s20ad 1.5, SB.fresnelC prec (RB.fromRealExact 1.5), 32.0)
      ]
      val () = List.app (fn (lbl, got, ball, maxUlps) =>
        recordCheck (c, "p1-special-mpmath/realball/" ^ lbl,
          realNearBall (prec, maxUlps, got, ball),
          "got=" ^ realAscii got ^ " vs SpecialBall(192b)")) ballChecks

      (* Tier 4: Wronskian, Legendre, Jacobi, and inverse self-verifiers *)
      val wrBes =
        Special.besselJ (2.3, 3.7) * Special.besselY (3.3, 3.7)
        - Special.besselJ (3.3, 3.7) * Special.besselY (2.3, 3.7)
      val () = recordCheck (c, "p1-special-mpmath/self/wronskian-bessel-JY",
        approxRelTol (1.0e~12, 1.0e~14, wrBes, ~2.0 / (Math.pi * 3.7)),
        "W[J,Y]=" ^ realAscii wrBes)

      val wrMod =
        NagS.s18ek (1.5, 2.4) * NagS.s18gk (2.5, 2.4)
        + NagS.s18ek (2.5, 2.4) * NagS.s18gk (1.5, 2.4)
      val () = recordCheck (c, "p1-special-mpmath/self/wronskian-bessel-IK",
        approxRelTol (1.0e~12, 1.0e~14, wrMod, 1.0 / 2.4),
        "W[I,K]=" ^ realAscii wrMod)

      val wrAiry =
        List.all (fn x =>
          let val w = NagS.s17ag x * NagS.s17ak x - NagS.s17aj x * NagS.s17ah x
          in approxRelTol (1.0e~11, 1.0e~13, w, 1.0 / Math.pi) end)
          [~1.5, 0.0, 1.5]
      val () = recordCheck (c, "p1-special-mpmath/self/wronskian-airy",
        wrAiry, "Ai*Bi' - Ai'*Bi = 1/pi")

      val mLeg = 0.37
      val legRel =
        NagS.s21bj mLeg * NagS.s21bh (1.0 - mLeg)
        + NagS.s21bj (1.0 - mLeg) * NagS.s21bh mLeg
        - NagS.s21bh mLeg * NagS.s21bh (1.0 - mLeg)
      val () = recordCheck (c, "p1-special-mpmath/self/legendre-elliptic-relation",
        approxRelTol (1.0e~13, 1.0e~14, legRel, Math.pi / 2.0),
        "Legendre=" ^ realAscii legRel)

      val je = NagS.s21ca (1.2, 0.6)
      val () = recordCheck (c, "p1-special-mpmath/self/jacobi-elliptic-identities",
        approxRelTol (1.0e~13, 1.0e~14, #sn je * #sn je + #cn je * #cn je, 1.0)
        andalso approxRelTol (1.0e~13, 1.0e~14, 0.6 * #sn je * #sn je + #dn je * #dn je, 1.0),
        "sn^2+cn^2=1 & m*sn^2+dn^2=1")

      val w0 = NagC05.c05ba (NagC05.PrincipalBranch, 1.7)
      val wm1 = NagC05.c05ba (NagC05.LowerBranch, ~0.25)
      val () = recordCheck (c, "p1-special-mpmath/self/inverse-roundtrips",
        approxRelTol (1.0e~13, 1.0e~14, w0 * Math.exp w0, 1.7)
        andalso approxRelTol (1.0e~12, 1.0e~14, wm1 * Math.exp wm1, ~0.25)
        andalso approxRelTol (1.0e~12, 1.0e~14, NagS.s15ae (Special.erfinv 0.73), 0.73)
        andalso approxRelTol (1.0e~12, 1.0e~14, NagS.s15ad (Special.erfcinv 0.15), 0.15),
        "Lambert W & erf/erfc inverses")

      (* Tier 1: Live batched Python mpmath / scipy.special complex & advanced checks *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p1-special-mpmath/py-mpmath", #note (#python3 (#oracles c)))
        else
          let
            val z1 = {re = 1.5, im = 0.8}
            val z2 = {re = 0.4, im = 0.3}
            val cJ = NagS.s17de {nu = 1.5, z = z1, scale = NagS.Unscaled}
            val cK = NagS.s18dc {nu = 1.0, z = z1, scale = NagS.Unscaled}
            val cAi = NagS.s17dg {deriv = false, z = z1, scale = NagS.Unscaled}
            val cW = NagS.s15dd z1
            val cGam = NagS.s14ah {re = 2.5, im = 1.2}
            val c2f1 = NagS.s22bf ({re = 0.5, im = 0.2}, {re = 1.2, im = ~0.3}, {re = 2.1, im = 0.4}, z2)
            val cZeta = NagS.nag_specfun_complex_zeta {re = 2.5, im = 1.5}
            val cYlm = NagS.nag_specfun_spherical_harmonic (2, 1, 0.7, 1.1)
            val mCe = NagS.nag_specfun_mathieu_ce (2, 1.5, 0.6)
            val mSe = NagS.nag_specfun_mathieu_se (2, 1.5, 0.6)
            val cLam = NagC05.c05bb (0, z1)

            val pyLines = [
              "import mpmath as mp",
              "from scipy import special as sp",
              "mp.mp.dps = 40",
              "def fmtc(z): return repr(float(mp.re(z))) + ',' + repr(float(mp.im(z)))",
              "z1 = mp.mpc('1.5', '0.8')",
              "z2 = mp.mpc('0.4', '0.3')",
              "print('CJ|' + fmtc(mp.besselj(mp.mpf('1.5'), z1)))",
              "print('CK|' + fmtc(mp.besselk(mp.mpf('1.0'), z1)))",
              "print('CAI|' + fmtc(mp.airyai(z1)))",
              "w_ref = sp.wofz(1.5 + 0.8j)",
              "print('CW|' + repr(float(w_ref.real)) + ',' + repr(float(w_ref.imag)))",
              "print('CGAM|' + fmtc(mp.gamma(mp.mpc('2.5', '1.2'))))",
              "print('C2F1|' + fmtc(mp.hyp2f1(mp.mpc('0.5','0.2'), mp.mpc('1.2','-0.3'), mp.mpc('2.1','0.4'), z2)))",
              "print('CZETA|' + fmtc(mp.zeta(mp.mpc('2.5', '1.5'))))",
              "print('CYLM|' + fmtc(mp.spherharm(2, 1, mp.mpf('0.7'), mp.mpf('1.1'))))",
              "ce_v, _ = sp.mathieu_cem(2, 1.5, 0.6 * 180.0 / float(mp.pi))",
              "se_v, _ = sp.mathieu_sem(2, 1.5, 0.6 * 180.0 / float(mp.pi))",
              "print('MCE|' + repr(float(ce_v)))",
              "print('MSE|' + repr(float(se_v)))",
              "print('CLAM|' + fmtc(mp.lambertw(z1, 0)))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p1_special_mpmath", pyLines)
          in
            if not okRun then
              recordCheck (c, "p1-special-mpmath/py-exec", false, msg)
            else
              let
                fun checkC (lbl, got : C.t, key : string, tol : real) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME [re, im] =>
                      recordCheck (c, "p1-special-mpmath/mpmath/" ^ lbl,
                        cApprox (tol, tol, got, {re = re, im = im}),
                        "got=(" ^ realAscii (#re got) ^ "," ^ realAscii (#im got) ^ ") vs mpmath")
                  | _ => recordCheck (c, "p1-special-mpmath/mpmath/" ^ lbl, false, "missing " ^ key)
                fun checkR (lbl, got : real, key : string, tol : real) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p1-special-mpmath/scipy/" ^ lbl,
                        approxRelTol (tol, tol, got, exp),
                        "got=" ^ realAscii got ^ " exp=" ^ realAscii exp)
                  | NONE => recordCheck (c, "p1-special-mpmath/scipy/" ^ lbl, false, "missing " ^ key)
              in
                checkC ("cBesselJ", cJ, "CJ", 1.0e~11);
                checkC ("cBesselK", cK, "CK", 1.0e~11);
                checkC ("cAiryAi", cAi, "CAI", 1.0e~11);
                checkC ("faddeeva", cW, "CW", 1.0e~11);
                checkC ("cGamma", cGam, "CGAM", 1.0e~11);
                checkC ("cHyp2f1", c2f1, "C2F1", 1.0e~10);
                checkC ("cZeta", cZeta, "CZETA", 1.0e~11);
                checkC ("sphericalHarmonic", cYlm, "CYLM", 1.0e~11);
                checkR ("mathieuCe", mCe, "MCE", 1.0e~10);
                checkR ("mathieuSe", mSe, "MSE", 1.0e~10);
                checkC ("cLambertW", cLam, "CLAM", 1.0e~11)
              end
          end
    in
      ()
    end

  (* ---- Suite 7: p1-roots-series-quad (C02, C05, C06Series, D01, D04) ---- *)

  fun suiteP1RootsSeriesQuad (c : ctx) : unit =
    let
      (* C02: Wilkinson-8 polynomial zeros, Vieta identities & backward errors *)
      val w8Coeffs = rv [1.0, ~36.0, 546.0, ~4536.0, 22449.0, ~67284.0, 118124.0, ~109584.0, 40320.0]
      val w8Roots = NagC02.c02ag w8Coeffs
      val w8MaxBe =
        Vector.foldl (fn (z, m) => Real.max (m, NagC02.nag_poly_backward_error_real (w8Coeffs, z))) 0.0 w8Roots
      val w8SumRe = Vector.foldl (fn (z, s) => s + #re z) 0.0 w8Roots
      val () = recordCheck (c, "p1-roots-series-quad/self/c02ag-wilkinson8",
        Vector.length w8Roots = 8 andalso w8MaxBe < 1.0e~13
        andalso approxRelTol (1.0e~10, 1.0e~10, w8SumRe, 36.0),
        "maxBE=" ^ realAscii w8MaxBe ^ " sumRe=" ^ realAscii w8SumRe)

      val (q1, q2) = NagC02.c02aj (1.0, ~5.0, 6.0)
      val (cu1, cu2, cu3) = NagC02.c02ak (1.0, ~6.0, 11.0, ~6.0)
      val (qu1, qu2, qu3, qu4) = NagC02.c02al (1.0, ~10.0, 35.0, ~50.0, 24.0)
      val () = recordCheck (c, "p1-roots-series-quad/self/c02aj-ak-al",
        approxRelTol (1.0e~12, 1.0e~12, #re q1 + #re q2, 5.0)
        andalso approxRelTol (1.0e~12, 1.0e~12, #re cu1 + #re cu2 + #re cu3, 6.0)
        andalso approxRelTol (1.0e~11, 1.0e~11, #re qu1 + #re qu2 + #re qu3 + #re qu4, 10.0),
        "quadratic/cubic/quartic Vieta sums")

      (* C05: 1D Brent, pure immutable reverse-comm c05az, & nD Powell hybrid *)
      fun f1d x = x * x * x - 2.0 * x - 5.0
      val rBrent = NagC05.c05ay {f = f1d, a = 2.0, b = 3.0, tol = 1.0e~13, maxIter = 100}
      fun driveC05az step =
        case step of
          NagC05.C05azDone res => res
        | NagC05.C05azNeedEval {x, state} => driveC05az (NagC05.c05azStep (state, f1d x))
      val rRev = driveC05az (NagC05.c05azInit {a = 2.0, b = 3.0, tol = 1.0e~13, maxIter = 100})
      val () = recordCheck (c, "p1-roots-series-quad/self/c05ay-c05az-parity",
        #converged rBrent andalso #converged rRev
        andalso Real.abs (f1d (#root rBrent)) < 1.0e~12
        andalso Real.abs (#root rBrent - #root rRev) < 1.0e~13,
        "root=" ^ realAscii (#root rBrent))

      fun sysF v =
        let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
        in rv [x * x + y * y - 4.0, Math.exp x + y - 1.0] end
      val rSys = NagC05.c05qb {f = sysF, x0 = rv [~1.5, 1.0], tol = 1.0e~12}
      val () = recordCheck (c, "p1-roots-series-quad/self/c05qb-nonlinear-sys",
        #converged rSys andalso #residualNorm rSys < 1.0e~11,
        "resNorm=" ^ realAscii (#residualNorm rSys))

      (* C06Series: Levin u-transform, Chebyshev Clenshaw, Crump/Weeks/Talbot invLaplace *)
      val altTerms = RealVector.tabulate (24, fn k =>
        (if k mod 2 = 0 then 1.0 else ~1.0) / Real.fromInt (k + 1))
      val levinLn2 = NagC06Series.c06ba altTerms
      val chebV = NagC06Series.c06da {coeffs = rv [1.0, 2.0, 3.0], a = ~1.0, b = 1.0, x = 0.5}
      (* T0=1, T1=0.5, T2=2*0.25-1=-0.5 => 1 + 2*0.5 + 3*(-0.5) = 0.5 *)
      fun lapExp1 (s : C.t) : C.t = C.divide (C.one, C.add (s, C.one))
      val rCrump = NagC06Series.c06la {f = lapExp1, t = 1.5, alpha = 0.0, tol = 1.0e~9, maxTerms = 120}
      val rWeeks = NagC06Series.c06lb {f = lapExp1, t = 1.5, sigma = SOME 1.0, b = SOME 2.0, n = 64}
      val rTalbot = NagC06Series.nag_invlaplace_talbot {f = lapExp1, t = 1.5, shift = 0.0, m = 32}
      val expM15 = Math.exp (~1.5)
      val () = recordCheck (c, "p1-roots-series-quad/self/c06series-levin-cheb-laplace",
        approxRelTol (1.0e~12, 1.0e~13, #value levinLn2, Math.ln 2.0)
        andalso approxRelTol (1.0e~13, 1.0e~14, chebV, 0.5)
        andalso approxRelTol (1.0e~7, 1.0e~8, #value rCrump, expM15)
        andalso approxRelTol (1.0e~7, 1.0e~8, #value rWeeks, expM15)
        andalso approxRelTol (1.0e~9, 1.0e~10, #value rTalbot, expM15),
        "Levin/Cheb/Crump/Weeks/Talbot")

      (* D04: High-order Neville derivatives, complex-step, Savitzky-Golay *)
      val dHigh = NagD04.d04aa {f = Math.exp, x = 0.5, maxOrder = 6, step = 0.5}
      val e05 = Math.exp 0.5
      val dHighOk = List.all (fn k =>
        approxRelTol (1.0e~7, 1.0e~8, RealVector.sub (#derivs dHigh, k), e05)) [0, 1, 2, 3, 4, 5]
      val csVal = NagD04.nag_numdiff_complex_step {
        f = fn z => C.divide (C.exp z, C.add (C.mul (C.cos z, C.mul (C.cos z, C.cos z)),
                                              C.mul (C.sin z, C.mul (C.sin z, C.sin z)))),
        x = 0.5, step = NONE
      }
      val sgW = NagD04.nag_numdiff_savgol_weights {
        nodes = rv [~2.0, ~1.0, 0.0, 1.0, 2.0], evalAt = 0.0, polyOrder = 3, derivOrder = 1
      }
      (* For cubic f(t) = t^3 + 2 t^2 - 3 t + 1, f'(0) = -3 *)
      val sgDeriv =
        List.foldl (fn (i, acc) =>
          let val t = Real.fromInt (i - 2)
          in acc + RealVector.sub (sgW, i) * (t * t * t + 2.0 * t * t - 3.0 * t + 1.0) end) 0.0 [0, 1, 2, 3, 4]
      val () = recordCheck (c, "p1-roots-series-quad/self/d04-highorder-cstep-savgol",
        dHighOk andalso approxRelTol (1.0e~12, 1.0e~12, sgDeriv, ~3.0)
        andalso Real.isFinite csVal,
        "d04aa(6), complex-step=" ^ realAscii csVal ^ ", savgol=" ^ realAscii sgDeriv)

      (* D01: Finite, breakpoints, inf, osc, alglog, Cauchy PV, 2D, Genz-Malik 3D, Smolyak, Gill-Miller, rev-comm, Gauss *)
      val qOpts = NagD01.defaultQuadOpts
      val qFin = NagD01.d01aj qOpts (fn x => Math.exp (~x) * Math.sin (3.0 * x), 0.0, 2.0)
      val qBrk = NagD01.d01al qOpts (fn x => Real.abs (x - 0.3), 0.0, 1.0, rv [0.3])
      val qInf = NagD01.d01am qOpts (fn x => Math.exp (~x * x), Integrate.NegInf, Integrate.PosInf)
      val qOsc = NagD01.d01an qOpts {f = fn x => Math.exp (~x), a = 0.0, b = 2.0, omega = 20.0, weight = Integrate.CosWeight}
      val qAlg = NagD01.d01ap qOpts {f = fn _ => 1.0, a = 0.0, b = 1.0, alpha = ~0.5, beta = 0.0, mu = 1, nu = 0}
      val qCau = NagD01.d01aq qOpts {f = fn _ => 1.0, a = 0.0, b = 1.0, c = 0.3}
      val q2d = NagD01.d01da qOpts {f = fn (x, y) => x * y, xMin = 0.0, xMax = 1.0, yMin = fn _ => 0.0, yMax = fn x => x}
      val q3d = NagD01.d01fc NagD01.defaultCubatureOpts {
        f = fn v => Math.exp (~(RealVector.sub (v, 0) + RealVector.sub (v, 1) + RealVector.sub (v, 2))),
        lower = rv [0.0, 0.0, 0.0], upper = rv [1.0, 1.0, 1.0]
      }
      val qSg = NagD01.d01es {
        f = fn v => RealVector.sub (v, 0) * RealVector.sub (v, 0) + RealVector.sub (v, 1) * RealVector.sub (v, 2),
        lower = rv [0.0, 0.0, 0.0], upper = rv [1.0, 1.0, 1.0],
        level = 3, rule = Integrate.NestedClenshawCurtis, maxEval = 5000
      }
      val gmXs = RealVector.tabulate (21, fn i => Real.fromInt i / 20.0)
      val gmYs = RealVector.tabulate (21, fn i => let val x = Real.fromInt i / 20.0 in x * x * x end)
      val qGm = NagD01.d01ga (gmXs, gmYs)
      fun driveD01rk step =
        case step of
          NagD01.D01rkDone r => r
        | NagD01.D01rkNeedEval {x, state} => driveD01rk (NagD01.d01rkStep (state, Math.sin x))
      val qRev = driveD01rk (NagD01.d01rkInit qOpts (Integrate.Finite 0.0, Integrate.Finite Math.pi))
      val {nodes = glN, weights = glW} = NagD01.d01tb (NagD01.GaussLegendre, 8)
      val glPow14 =
        List.foldl (fn (i, s) =>
          let val x = RealVector.sub (glN, i)
          in s + RealVector.sub (glW, i) * Math.pow (x, 14.0) end) 0.0 [0, 1, 2, 3, 4, 5, 6, 7]
      val exact3d = Math.pow (1.0 - Math.exp (~1.0), 3.0)
      val () = recordCheck (c, "p1-roots-series-quad/self/d01-all-quadrature",
        approxRelTol (1.0e~10, 1.0e~11, #value qBrk, 0.29)
        andalso approxRelTol (1.0e~10, 1.0e~11, #value qInf, Math.sqrt Math.pi)
        andalso approxRelTol (1.0e~9, 1.0e~10, #value qAlg, ~4.0)
        andalso approxRelTol (1.0e~10, 1.0e~11, #value qCau, Math.ln (7.0 / 3.0))
        andalso approxRelTol (1.0e~10, 1.0e~11, #value q2d, 0.125)
        andalso approxRelTol (1.0e~7, 1.0e~8, #value q3d, exact3d)
        andalso approxRelTol (1.0e~10, 1.0e~11, #value qSg, 1.0 / 3.0 + 0.25)
        andalso approxRelTol (1.0e~6, 1.0e~7, #value qGm, 0.25)
        andalso approxRelTol (1.0e~10, 1.0e~11, #value qRev, 2.0)
        andalso approxRelTol (1.0e~13, 1.0e~14, glPow14, 2.0 / 15.0),
        "d01al/am/ap/aq/da/fc/es/ga/rk/tb")

      (* Tier 3: RealBall certified checks *)
      val prec = 192
      val () = recordCheck (c, "p1-roots-series-quad/realball/levin-ln2",
        realNearBall (prec, 1.0e4, #value levinLn2, RC.ln2 prec), "Levin vs RealBall ln(2)")
      val () = recordCheck (c, "p1-roots-series-quad/realball/d01am-sqrtpi",
        realNearBall (prec, 1.0e6, #value qInf, RB.sqrt prec (RC.pi prec)), "d01am vs RealBall sqrt(pi)")

      (* Tier 1: Batched Python NumPy/SciPy check *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p1-roots-series-quad/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import math, numpy as np",
              "from scipy import optimize, integrate, signal",
              "roots = np.sort(np.roots([1.0, -36.0, 546.0, -4536.0, 22449.0, -67284.0, 118124.0, -109584.0, 40320.0]).real)",
              "print('W8_MAXERR|' + repr(float(np.max(np.abs(roots - np.arange(1.0, 9.0))))))",
              "r = optimize.root(lambda v: [v[0]**2 + v[1]**2 - 4.0, math.exp(v[0]) + v[1] - 1.0], [-1.5, 1.0], method='hybr', tol=1e-13)",
              "print('SYS_X|' + repr(float(r.x[0])) + ',' + repr(float(r.x[1])))",
              "q_fin, _ = integrate.quad(lambda x: math.exp(-x)*math.sin(3.0*x), 0.0, 2.0, epsabs=1e-13, epsrel=1e-13)",
              "q_osc, _ = integrate.quad(lambda x: math.exp(-x), 0.0, 2.0, weight='cos', wvar=20.0, epsabs=1e-12, epsrel=1e-12)",
              "q_cau, _ = integrate.quad(lambda x: 1.0, 0.0, 1.0, weight='cauchy', wvar=0.3, epsabs=1e-12, epsrel=1e-12)",
              "print('Q_FIN|' + repr(float(q_fin)))",
              "print('Q_OSC|' + repr(float(q_osc)))",
              "print('Q_CAU|' + repr(float(q_cau)))",
              "sg = signal.savgol_coeffs(5, 3, deriv=1, use='dot')",
              "print('SG_W|' + ','.join(repr(float(v)) for v in sg))",
              "h = 1e-30",
              "z = 0.5 + 1j * h",
              "cs = (np.exp(z) / (np.cos(z)**3 + np.sin(z)**3)).imag / h",
              "print('CSTEP|' + repr(float(cs)))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p1_roots_quad", pyLines)
          in
            if not okRun then
              recordCheck (c, "p1-roots-series-quad/py-exec", false, msg)
            else
              let
                fun chkR (lbl, got, key, tol) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p1-roots-series-quad/scipy/" ^ lbl,
                        approxRelTol (tol, tol, got, exp), "got=" ^ realAscii got ^ " exp=" ^ realAscii exp)
                  | NONE => recordCheck (c, "p1-roots-series-quad/scipy/" ^ lbl, false, "missing " ^ key)
              in
                chkR ("d01aj-fin", #value qFin, "Q_FIN", 1.0e~10);
                chkR ("d01an-osc", #value qOsc, "Q_OSC", 1.0e~9);
                chkR ("d01aq-cauchy", #value qCau, "Q_CAU", 1.0e~10);
                chkR ("d04-cstep", csVal, "CSTEP", 1.0e~12);
                (case Option.mapPartial parseRealListCsv (findKv (kvs, "SYS_X")) of
                   SOME [ex, ey] =>
                     recordCheck (c, "p1-roots-series-quad/scipy/c05qb-sys",
                       approxRelTol (1.0e~9, 1.0e~9, RealVector.sub (#x rSys, 0), ex)
                       andalso approxRelTol (1.0e~9, 1.0e~9, RealVector.sub (#x rSys, 1), ey),
                       "vs scipy.optimize.root")
                 | _ => recordCheck (c, "p1-roots-series-quad/scipy/c05qb-sys", false, "missing SYS_X"));
                (case Option.mapPartial parseRealListCsv (findKv (kvs, "SG_W")) of
                   SOME expW =>
                     recordCheck (c, "p1-roots-series-quad/scipy/savgol-weights",
                       realVecNear (1.0e~12, sgW, expW), "vs scipy.signal.savgol_coeffs")
                 | NONE => recordCheck (c, "p1-roots-series-quad/scipy/savgol-weights", false, "missing SG_W"))
              end
          end
    in
      ()
    end

  (* ---- Suite 8: p2-linalg-scipy (F01-F08, F10, F16) ---- *)

  fun suiteP2LinalgScipy (c : ctx) : unit =
    let
      (* F07/F04: Expert linear solve with equilibration, packed & banded Cholesky *)
      val aMat = matF64 (4, 4, [
        10.0, 2.0, ~1.0, 0.5,
         2.0, 8.0,  1.5, ~1.0,
        ~1.0, 1.5,  6.0, 2.0,
         0.5, ~1.0, 2.0, 7.0
      ])
      val bVec = matF64 (4, 1, [1.0, ~2.0, 3.0, 4.0])
      val gesvxRes = NagF07.f07ab {equilibrate = true} (aMat, bVec)
      val beGesvx = backErrF64 (aMat, #solution gesvxRes, bVec)
      val () = recordCheck (c, "p2-linalg-scipy/self/f07ab-gesvx-backward",
        beGesvx < 1.0e~14 andalso #rcond gesvxRes > 0.0,
        "backErr=" ^ realAscii beGesvx ^ " rcond=" ^ realAscii (#rcond gesvxRes))

      val ap = NagF01.f01za {uplo = Lapack.Lower} aMat
      val lp = NagF07.f07gd ap
      val xPack = NagF07.f07ge (lp, bVec)
      val bePack = backErrF64 (aMat, xPack, bVec)
      val () = recordCheck (c, "p2-linalg-scipy/self/f07gd-ge-packed-chol",
        bePack < 1.0e~14, "backErr=" ^ realAscii bePack)

      val slog = NagF03.f03ba aMat
      val logDetSpd = NagF03.f03ae aMat
      val () = recordCheck (c, "p2-linalg-scipy/self/f03-slogdet-spd",
        approxRelTol (1.0e~12, 1.0e~12, Tensor.get (#logabsdet slog, []), logDetSpd),
        "logdet=" ^ realAscii logDetSpd)

      (* F05 & F08: Orthogonality, QR, gglse, ggsvd3, syevr, trsen *)
      val rectA = matF64 (5, 3, [
        1.0, 2.0, ~1.0,
        0.5, ~1.0, 3.0,
        2.0, 0.5, 1.0,
        ~1.0, 3.0, 0.5,
        1.5, ~0.5, 2.0
      ])
      val {q = qGs, rank = rkGs} = NagF05.f05aa {tol = NONE} rectA
      val {q = qQr, r = rQr} = NagF08.f08ae {mode = Lapack.QrReduced} rectA
      val qrRecErr = tensorFrobF64 (Tensor.sub (Blas.matmul (qQr, rQr), rectA))
      val () = recordCheck (c, "p2-linalg-scipy/self/f05-f08-qr-orthogonality",
        rkGs = 3 andalso orthErrF64 qGs < 1.0e~13
        andalso orthErrF64 qQr < 1.0e~13 andalso qrRecErr < 1.0e~13,
        "orthGs=" ^ realAscii (orthErrF64 qGs) ^ " qrErr=" ^ realAscii qrRecErr)

      val bCon = matF64 (1, 3, [1.0, 1.0, 1.0])
      val cRhs = vecF64 [1.0, 2.0, 3.0, 4.0, 5.0]
      val dRhs = vecF64 [1.0]
      val xLse = NagF08.f08za {a = rectA, b = bCon, c = cRhs, d = dRhs}
      val lseConErr = Real.abs (List.foldl op+ 0.0 (Tensor.toList xLse) - 1.0)
      val () = recordCheck (c, "p2-linalg-scipy/self/f08za-gglse-constraint",
        lseConErr < 1.0e~13, "constraintErr=" ^ realAscii lseConErr)

      val bGsvd = matF64 (3, 3, [2.0, 0.0, 1.0, 0.0, 1.5, ~0.5, 1.0, ~0.5, 2.5])
      val gsvdRes = NagF08.f08va (rectA, bGsvd)
      val () = recordCheck (c, "p2-linalg-scipy/self/f08va-ggsvd3-orth",
        orthErrF64 (#u gsvdRes) < 1.0e~12
        andalso orthErrF64 (#v gsvdRes) < 1.0e~12
        andalso orthErrF64 (#q gsvdRes) < 1.0e~12,
        "ggsvd3 U/V/Q orthogonality")

      val syevrRes = NagF08.f08fc {uplo = Lapack.Lower, range = Lapack.EigIndex {il = 0, iu = 1}, abstol = NONE} aMat
      val fullEigh = NagF02.f02fa {uplo = Lapack.Lower} aMat
      val () = recordCheck (c, "p2-linalg-scipy/self/f08fc-syevr-subset",
        approxRelTol (1.0e~12, 1.0e~12, Tensor.get (#values syevrRes, [0]), Tensor.get (#values fullEigh, [0]))
        andalso approxRelTol (1.0e~12, 1.0e~12, Tensor.get (#values syevrRes, [1]), Tensor.get (#values fullEigh, [1])),
        "syevr lowest 2 match f02fa")

      val nonSym = matF64 (3, 3, [0.5, 1.2, ~0.3, ~0.4, 2.0, 0.7, 0.2, ~0.5, ~1.5])
      val schur = NagF08.f08pa nonSym
      val reord = NagF08.f08qa {t = #t schur, z = #z schur, select = fn {re, im = _} => re < 0.0}
      val schurRec = tensorFrobF64 (Tensor.sub (Blas.matmul (Blas.matmul (#z reord, #t reord), Tensor.transpose (#z reord)), nonSym))
      val () = recordCheck (c, "p2-linalg-scipy/self/f08qa-trsen-schur",
        #m reord = 1 andalso schurRec < 1.0e~12 andalso orthErrF64 (#z reord) < 1.0e~12,
        "trsen recErr=" ^ realAscii schurRec)

      (* F01: Matrix functions, Frechet, Sylvester, CARE, DARE *)
      val mFun = matF64 (3, 3, [0.3, ~0.2, 0.1, 0.4, 0.2, ~0.1, ~0.1, 0.3, 0.5])
      val expM = NagF01.f01ec mFun
      val expNeg = NagF01.f01ec (Tensor.sub (Tensor.zeros TensorDtype.f64 [3, 3], mFun))
      val expIdErr = tensorFrobF64 (Tensor.sub (Blas.matmul (expM, expNeg), eyeF64 3))
      val sinM = NagF01.f01em mFun
      val cosM = NagF01.f01el mFun
      val trigIdErr = tensorFrobF64 (Tensor.sub (Tensor.add (Blas.matmul (sinM, sinM), Blas.matmul (cosM, cosM)), eyeF64 3))
      val spd3 = matF64 (3, 3, [4.0, 1.0, 0.5, 1.0, 3.0, 0.2, 0.5, 0.2, 2.5])
      val sqM = NagF01.f01en spd3
      val sqErr =
        let
          val sq2 = Blas.matmul (sqM, sqM)
          val diffRe = ListPair.foldl (fn ({re, im}, a, s) => s + (re - a)*(re - a) + im*im)
            0.0 (Tensor.toList sq2, Tensor.toList spd3)
        in Math.sqrt diffRe end
      val eDir = matF64 (3, 3, [0.1, 0.2, ~0.1, 0.0, 0.3, 0.1, ~0.2, 0.1, 0.2])
      val {frechet = lExp, ...} = NagF01.f01gb (mFun, eDir)
      val hFd = 1.0e~6
      val scaleH = fn s => Tensor.fromList TensorDtype.f64 ([3, 3], List.map (fn x => s * x) (Tensor.toList eDir))
      val fdExp = Tensor.fromList TensorDtype.f64 ([3, 3],
        ListPair.map (fn (a, b) => (a - b) / (2.0 * hFd))
          (Tensor.toList (NagF01.f01ec (Tensor.add (mFun, scaleH hFd))),
           Tensor.toList (NagF01.f01ec (Tensor.sub (mFun, scaleH hFd)))))
      val frechetErr = tensorFrobF64 (Tensor.sub (lExp, fdExp))
      val () = recordCheck (c, "p2-linalg-scipy/self/f01-expm-trig-sqrtm-frechet",
        expIdErr < 1.0e~13 andalso trigIdErr < 1.0e~13 andalso sqErr < 1.0e~13 andalso frechetErr < 1.0e~8,
        "expId=" ^ realAscii expIdErr ^ " frechet=" ^ realAscii frechetErr)

      (* CARE & DARE residuals *)
      val careA = matF64 (2, 2, [0.0, 1.0, ~2.0, ~1.0])
      val careB = matF64 (2, 1, [0.0, 1.0])
      val careQ = eyeF64 2
      val careR = matF64 (1, 1, [1.0])
      val xCare = NagF01.f01ab {a = careA, b = careB, q = careQ, r = careR, s = NONE}
      (* Residual: A^T X + X A - X B R^-1 B^T X + Q = 0 *)
      val careRes = tensorFrobF64 (Tensor.add (
        Tensor.sub (Tensor.add (Blas.matmul (Tensor.transpose careA, xCare), Blas.matmul (xCare, careA)),
                    Blas.matmul (Blas.matmul (xCare, careB), Blas.matmul (Tensor.transpose careB, xCare))),
        careQ))
      val dareA = matF64 (2, 2, [0.8, 0.2, 0.0, 0.9])
      val dareB = matF64 (2, 1, [0.0, 1.0])
      val xDare = NagF01.f01ac {a = dareA, b = dareB, q = careQ, r = careR, s = NONE}
      val btxb = Tensor.get (Blas.matmul (Tensor.transpose dareB, Blas.matmul (xDare, dareB)), [0, 0]) + 1.0
      val btxa = Blas.matmul (Tensor.transpose dareB, Blas.matmul (xDare, dareA))
      val atxb = Blas.matmul (Tensor.transpose dareA, Blas.matmul (xDare, dareB))
      val gainTerm = Tensor.fromList TensorDtype.f64 ([2, 2],
        List.map (fn v => v / btxb) (Tensor.toList (Blas.matmul (atxb, btxa))))
      val dareRes = tensorFrobF64 (Tensor.sub (
        Tensor.add (Tensor.sub (Blas.matmul (Tensor.transpose dareA, Blas.matmul (xDare, dareA)), gainTerm), careQ),
        xDare))
      val () = recordCheck (c, "p2-linalg-scipy/self/f01ab-ac-care-dare",
        careRes < 1.0e~12 andalso dareRes < 1.0e~11,
        "careRes=" ^ realAscii careRes ^ " dareRes=" ^ realAscii dareRes)

      (* F02 QEP backward error *)
      val qM = matF64 (2, 2, [2.0, 0.0, 0.0, 1.0])
      val qC = matF64 (2, 2, [0.5, ~0.2, ~0.2, 0.4])
      val qK = matF64 (2, 2, [3.0, ~1.0, ~1.0, 2.0])
      val qepRes = NagF02.f02jc {m = qM, c = qC, k = qK}
      val maxQepBe = List.foldl Real.max 0.0 (Tensor.toList (#backwardErrors qepRes))
      val () = recordCheck (c, "p2-linalg-scipy/self/f02jc-qep-backward",
        maxQepBe < 1.0e~12, "maxQepBE=" ^ realAscii maxQepBe)

      (* F16 extra-precision dot product & F10 RNLA Eckart-Young *)
      val f16Dot = NagF16.f16ea {prec = Blas.PrecExact}
        (vecF64 [1.0e16, 1.0, ~1.0e16, 2.0], vecF64 [1.0, 1.0, 1.0, 1.0])
      val () = recordCheck (c, "p2-linalg-scipy/self/f16ea-extra-dot",
        approxRelTol (1.0e~14, 1.0e~14, f16Dot, 3.0), "got=" ^ realAscii f16Dot)

      (* Construct rank-3 matrix 16x12 and verify RSVD singular values *)
      val lowRank = matF64 (16, 12,
        List.tabulate (16 * 12, fn idx =>
          let
            val i = Real.fromInt (idx div 12) + 1.0
            val j = Real.fromInt (idx mod 12) + 1.0
          in
            10.0 * Math.sin (0.3 * i) * Math.cos (0.2 * j)
            + 3.0 * Math.cos (0.5 * i) * Math.sin (0.4 * j)
            + 0.8 * Math.sin (0.7 * i + 0.1) * Math.cos (0.6 * j)
          end))
      val exactSvd = NagF02.f02we {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} lowRank
      val (rsvdRes, rng1) = NagF10.f10ca {rank = 3, oversample = 5, powerIter = 2, sketch = RandLinAlg.SketchGaussian}
        lowRank (Random.fromSeed 0w42)
      val rsvdRec = Blas.matmul (Blas.matmul (#u rsvdRes,
        matF64 (3, 3, [Tensor.get (#s rsvdRes, [0]), 0.0, 0.0,
                       0.0, Tensor.get (#s rsvdRes, [1]), 0.0,
                       0.0, 0.0, Tensor.get (#s rsvdRes, [2])])), #vt rsvdRes)
      val rsvdErr = tensorFrobF64 (Tensor.sub (rsvdRec, lowRank))
      val (srdctProj, _) = NagF10.f10da {targetDim = 8} lowRank rng1
      val () = recordCheck (c, "p2-linalg-scipy/self/f10-rsvd-srdct",
        rsvdErr < 1.0e~11
        andalso approxRelTol (1.0e~10, 1.0e~10, Tensor.get (#s rsvdRes, [0]), Tensor.get (#s exactSvd, [0]))
        andalso Tensor.shape srdctProj = [16, 8],
        "rsvdErr=" ^ realAscii rsvdErr)

      (* Tier 1: Batched Python scipy.linalg / numpy.linalg check *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p2-linalg-scipy/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import numpy as np",
              "from scipy import linalg as la",
              "A = np.array([[10.0,2.0,-1.0,0.5],[2.0,8.0,1.5,-1.0],[-1.0,1.5,6.0,2.0],[0.5,-1.0,2.0,7.0]])",
              "b = np.array([1.0,-2.0,3.0,4.0])",
              "print('SOL|' + ','.join(repr(float(v)) for v in la.solve(A, b)))",
              "print('EIGH|' + ','.join(repr(float(v)) for v in la.eigh(A, eigvals_only=True)))",
              "s, ld = np.linalg.slogdet(A)",
              "print('SLOGDET|' + repr(float(ld)))",
              "M = np.array([[0.3,-0.2,0.1],[0.4,0.2,-0.1],[-0.1,0.3,0.5]])",
              "E = np.array([[0.1,0.2,-0.1],[0.0,0.3,0.1],[-0.2,0.1,0.2]])",
              "em, fe = la.expm_frechet(M, E)",
              "print('EXPM|' + ','.join(repr(float(v)) for v in em.ravel()))",
              "print('FRECHET|' + ','.join(repr(float(v)) for v in fe.ravel()))",
              "xc = la.solve_continuous_are(np.array([[0.0,1.0],[-2.0,-1.0]]), np.array([[0.0],[1.0]]), np.eye(2), np.array([[1.0]]))",
              "xd = la.solve_discrete_are(np.array([[0.8,0.2],[0.0,0.9]]), np.array([[0.0],[1.0]]), np.eye(2), np.array([[1.0]]))",
              "print('CARE|' + ','.join(repr(float(v)) for v in xc.ravel()))",
              "print('DARE|' + ','.join(repr(float(v)) for v in xd.ravel()))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p2_linalg_scipy", pyLines)
          in
            if not okRun then
              recordCheck (c, "p2-linalg-scipy/py-exec", false, msg)
            else
              let
                fun chkList (lbl, got : real list, key : string, tol : real) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      let
                        val ok = List.length got = List.length exp
                          andalso ListPair.all (fn (x, y) => approxRelTol (tol, tol, x, y)) (got, exp)
                      in recordCheck (c, "p2-linalg-scipy/scipy/" ^ lbl, ok, "vs scipy.linalg " ^ key) end
                  | NONE => recordCheck (c, "p2-linalg-scipy/scipy/" ^ lbl, false, "missing " ^ key)
              in
                chkList ("solve-gesvx", Tensor.toList (#solution gesvxRes), "SOL", 1.0e~12);
                chkList ("eigh", Tensor.toList (#values fullEigh), "EIGH", 1.0e~12);
                chkList ("expm", Tensor.toList expM, "EXPM", 1.0e~12);
                chkList ("expm-frechet", Tensor.toList lExp, "FRECHET", 1.0e~11);
                chkList ("care", Tensor.toList xCare, "CARE", 1.0e~11);
                chkList ("dare", Tensor.toList xDare, "DARE", 1.0e~10);
                (case Option.mapPartial ConfHarness.parseReal (findKv (kvs, "SLOGDET")) of
                   SOME exp =>
                     recordCheck (c, "p2-linalg-scipy/scipy/slogdet",
                       approxRelTol (1.0e~12, 1.0e~12, logDetSpd, exp), "vs numpy.linalg.slogdet")
                 | NONE => recordCheck (c, "p2-linalg-scipy/scipy/slogdet", false, "missing SLOGDET"))
              end
          end
    in
      ()
    end

  (* ---- Suite 9: p3-sparse-fft-pywt (C06, C09, F11, F12) ---- *)

  fun suiteP3SparseFftPywt (c : ctx) : unit =
    let
      (* F11: 20x20 1D SPD Laplacian + nonsymmetric convection-diffusion *)
      val nSp = 20
      val lapTrips =
        List.concat (List.tabulate (nSp, fn i =>
          (i, i, 2.0)
          :: (if i > 0 then [(i, i - 1, ~1.0)] else [])
          @ (if i + 1 < nSp then [(i, i + 1, ~1.0)] else [])))
      val spLap = SparseMat.fromTriplets TensorDtype.f64 {rows = nSp, cols = nSp, entries = lapTrips}
      val spRhs = vecF64 (List.tabulate (nSp, fn i => Real.fromInt (i + 1) / Real.fromInt nSp))
      val xSpLu = NagF11.f11me SparseLu.defaultOptions (spLap, spRhs)
      val xSpChol = NagF11.f11jb SparseChol.defaultOptions (spLap, spRhs)
      val resLu = tensorFrobF64 (Tensor.sub (NagF11.f11xa (spLap, xSpLu), spRhs)) / tensorFrobF64 spRhs
      val resChol = tensorFrobF64 (Tensor.sub (NagF11.f11xa (spLap, xSpChol), spRhs)) / tensorFrobF64 spRhs

      val preIc = NagF11.f11da SparsePrecond.PrecondIc0 spLap
      val cgRes = NagF11.f11jc SparseKrylov.defaultOptions {
        a = LinearOp.fromSparse spLap, b = spRhs, x0 = NONE, precond = SOME preIc
      }
      val schw = NagF11.f11dd SparsePrecond.defaultSchwarzOptions spLap
      val schwOut = NagF11.f11de (schw, spRhs)

      (* Pure reverse-communication GMRES (f11bd/f11be) on nonsymmetric matrix *)
      val nsTrips =
        List.concat (List.tabulate (nSp, fn i =>
          (i, i, 3.0)
          :: (if i > 0 then [(i, i - 1, ~1.2)] else [])
          @ (if i + 1 < nSp then [(i, i + 1, ~0.8)] else [])))
      val spNs = SparseMat.fromTriplets TensorDtype.f64 {rows = nSp, cols = nSp, entries = nsTrips}
      val gmRes = NagF11.f11db SparseKrylov.defaultOptions {
        a = LinearOp.fromSparse spNs, b = spRhs, x0 = NONE,
        precond = SOME (NagF11.f11da SparsePrecond.PrecondIlu0 spNs)
      }
      fun driveRevF11 act =
        case act of
          SparseKrylovRev.Done res => res
        | SparseKrylovRev.NeedMatVec {state, input} =>
            driveRevF11 (NagF11.f11be state (SparseKrylovRev.MatVecResult (NagF11.f11xa (spNs, input))))
        | SparseKrylovRev.NeedPrecond {state, input} =>
            driveRevF11 (NagF11.f11be state (SparseKrylovRev.PrecondResult input))
        | SparseKrylovRev.Monitor {state, ...} =>
            driveRevF11 (NagF11.f11be state SparseKrylovRev.Continue)
      val revOpts = SparseKrylovRev.defaultOptions SparseKrylovRev.Rgmres
      val revF11 = driveRevF11 (NagF11.f11bd revOpts {b = spRhs, x0 = NONE})
      val () = recordCheck (c, "p3-sparse-fft-pywt/self/f11-direct-krylov-schwarz-rev",
        resLu < 1.0e~13 andalso resChol < 1.0e~13
        andalso #converged cgRes andalso #converged gmRes andalso #converged revF11
        andalso tensorMaxAbsDiffF64 (#solution cgRes, xSpChol) < 1.0e~9
        andalso tensorMaxAbsDiffF64 (#solution revF11, #solution gmRes) < 1.0e~8
        andalso tensorFrobF64 schwOut > 0.0,
        "LU=" ^ realAscii resLu ^ " Chol=" ^ realAscii resChol)

      (* F12: eigsh & FEAST cluster on 1D Laplacian (exact eigs = 2 - 2 cos(k pi / 21)) *)
      val eigOpts0 = NagF12.f12aa
      val eigOpts : SparseEigen.eigsh_options = {
        k = 3, which = SparseEigen.SmallestMag,
        tol = 1.0e~11, maxIter = 500, ncv = NONE,
        mode = #mode eigOpts0, seed = #seed eigOpts0
      }
      val eigRes = NagF12.f12ab eigOpts {a = spLap, b = NONE}
      val exactEig1 = 2.0 - 2.0 * Math.cos (Math.pi / 21.0)
      val exactEig2 = 2.0 - 2.0 * Math.cos (2.0 * Math.pi / 21.0)
      val exactEig3 = 2.0 - 2.0 * Math.cos (3.0 * Math.pi / 21.0)
      val feastRes = NagF12.f12jb NagF12.f12ja {a = spLap, emin = 0.01, emax = 0.30}
      (* Check ||A v - lam v|| on every FEAST eigenpair *)
      val feastAvErr =
        let
          val m = #count feastRes
          val vals = Tensor.toList (#values feastRes)
          fun maxPairErr (j, acc) =
            if j >= m then acc
            else
              let
                val lam = List.nth (vals, j)
                val v = vecF64 (List.tabulate (nSp, fn i => Tensor.get (#vectors feastRes, [i, j])))
                val av = NagF11.f11xa (spLap, v)
                val lv = vecF64 (List.map (fn x => lam * x) (Tensor.toList v))
              in maxPairErr (j + 1, Real.max (acc, tensorFrobF64 (Tensor.sub (av, lv)))) end
        in maxPairErr (0, 0.0) end
      val () = recordCheck (c, "p3-sparse-fft-pywt/self/f12-eigsh-feast",
        approxRelTol (1.0e~9, 1.0e~10, Tensor.get (#values eigRes, [0]), exactEig1)
        andalso approxRelTol (1.0e~9, 1.0e~10, Tensor.get (#values eigRes, [1]), exactEig2)
        andalso approxRelTol (1.0e~9, 1.0e~10, Tensor.get (#values eigRes, [2]), exactEig3)
        andalso #count feastRes = 3 andalso feastAvErr < 1.0e~9,
        "feastCount=" ^ Int.toString (#count feastRes) ^ " ||AV-VD||=" ^ realAscii feastAvErr)

      (* C06: Real/Complex FFT Parseval, DCT-II roundtrip, FGT vs direct *)
      val sig16 = vecF64 (List.tabulate (16, fn i =>
        Math.sin (0.4 * Real.fromInt i) + 0.5 * Math.cos (1.1 * Real.fromInt i)))
      val rfftOut = NagC06.c06pa sig16
      val irfftOut = NagC06.c06pb (SOME 16) rfftOut
      val cSig16 = Tensor.fromList TensorDtype.c128 ([16],
        List.map (fn x => {re = x, im = 0.0}) (Tensor.toList sig16))
      val cfftOut = NagC06.c06pc {forward = true} cSig16
      val energyTime = List.foldl (fn (x, s) => s + x * x) 0.0 (Tensor.toList sig16)
      val energyFreq = List.foldl (fn ({re, im}, s) => s + re * re + im * im) 0.0 (Tensor.toList cfftOut) / 16.0
      val dctOpts : Dct.opts1d = {kind = Dct.Type2, n = NONE, norm = Dct.Ortho, axis = ~1, limits = FftError.defaultLimits}
      val idctOpts : Dct.opts1d = {kind = Dct.Type3, n = NONE, norm = Dct.Ortho, axis = ~1, limits = FftError.defaultLimits}
      val dctOut = NagC06.c06hb dctOpts sig16
      val dctRec = NagC06.c06hb idctOpts dctOut

      val fgtSrc = matF64 (12, 2, List.tabulate (24, fn i => Real.fromInt (i mod 7) * 0.15))
      val fgtWts = vecF64 (List.tabulate (12, fn i => 0.5 + 0.1 * Real.fromInt i))
      val fgtTgt = matF64 (6, 2, List.tabulate (12, fn i => 0.1 + Real.fromInt i * 0.08))
      val fgtFast = NagC06.c06sa (Fgt.defaultOptions {h = 0.5, eps = 1.0e~9}) {
        sources = fgtSrc, weights = fgtWts, targets = fgtTgt
      }
      val fgtDir = NagC06.c06sb {h = 0.5, limits = FftError.defaultLimits} {
        sources = fgtSrc, weights = fgtWts, targets = fgtTgt
      }
      val fgtDiff = tensorMaxAbsDiffF64 (fgtFast, fgtDir)
      val () = recordCheck (c, "p3-sparse-fft-pywt/self/c06-fft-parseval-dct-fgt",
        tensorMaxAbsDiffF64 (sig16, irfftOut) < 1.0e~13
        andalso approxRelTol (1.0e~13, 1.0e~13, energyTime, energyFreq)
        andalso tensorMaxAbsDiffF64 (sig16, dctRec) < 1.0e~13
        andalso fgtDiff < 1.0e~7,
        "parseval=" ^ realAscii (Real.abs (energyTime - energyFreq)) ^ " fgtDiff=" ^ realAscii fgtDiff)

      (* C09: 1D DWT, MODWT, 3D DWT perfect recon, and lossless integer CDF 5/3 lifting *)
      val dwt1 = NagC09.c09ca {wavelet = Wavelet.Db 4, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} sig16
      val rec1 = NagC09.c09cb {wavelet = Wavelet.Db 4, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} {
        cA = SOME (#cA dwt1), cD = SOME (#cD dwt1)
      }
      val modwt1 = NagC09.c09da {wavelet = Wavelet.Db 2, level = SOME 2, limits = FftError.defaultLimits} sig16
      val recModwt = NagC09.c09db {wavelet = Wavelet.Db 2, limits = FftError.defaultLimits} modwt1
      val vol3d = Tensor.fromList TensorDtype.f64 ([4, 4, 4],
        List.tabulate (64, fn i => Math.sin (0.25 * Real.fromInt i) + 0.1 * Real.fromInt (i mod 5)))
      val dwt3 = NagC09.c09fa {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} vol3d
      val rec3 = NagC09.c09fb {wavelet = Wavelet.Haar, mode = Wavelet.Symmetric, limits = FftError.defaultLimits} {
        aaa = SOME (#aaa dwt3), aad = SOME (#aad dwt3), ada = SOME (#ada dwt3), add = SOME (#add dwt3),
        daa = SOME (#daa dwt3), dad = SOME (#dad dwt3), dda = SOME (#dda dwt3), ddd = SOME (#ddd dwt3)
      }
      val intSig = Tensor.fromList TensorDtype.i64 ([16],
        List.tabulate (16, fn i => Int64.fromInt ((i * 17 - 31) mod 97)))
      val lifted = NagC09.c09ha intSig
      val unlifted = NagC09.c09hb lifted
      val intExact = Tensor.toList intSig = Tensor.toList unlifted
      val () = recordCheck (c, "p3-sparse-fft-pywt/self/c09-dwt1-modwt-dwt3-cdf53",
        tensorMaxAbsDiffF64 (sig16, rec1) < 1.0e~12
        andalso tensorMaxAbsDiffF64 (sig16, recModwt) < 1.0e~11
        andalso tensorMaxAbsDiffF64 (vol3d, rec3) < 1.0e~13
        andalso intExact,
        "1D/MODWT/3D recon & exact CDF 5/3 lifting")

      (* Tier 1: Batched Python scipy.sparse.linalg / scipy.fft / pywt *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p3-sparse-fft-pywt/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val usePywt = #hasPywt (#oracles c)
            val pyLines = [
              "import math, numpy as np",
              "from scipy import sparse, fft as spfft",
              "from scipy.sparse import linalg as spla",
              "n = 20",
              "A = sparse.diags([-1.0, 2.0, -1.0], [-1, 0, 1], shape=(n, n), format='csc')",
              "b = np.array([(i + 1) / n for i in range(n)])",
              "x = spla.spsolve(A, b)",
              "ev = np.sort(spla.eigsh(A, k=3, which='SM', return_eigenvectors=False))",
              "print('SPSOLVE|' + ','.join(repr(float(v)) for v in x))",
              "print('EIGSH|' + ','.join(repr(float(v)) for v in ev))",
              "sig = np.array([math.sin(0.4*i) + 0.5*math.cos(1.1*i) for i in range(16)])",
              "rf = spfft.rfft(sig)",
              "print('RFFT_RE|' + ','.join(repr(float(v.real)) for v in rf))",
              "print('RFFT_IM|' + ','.join(repr(float(v.imag)) for v in rf))",
              "dc = spfft.dct(sig, type=2, norm='ortho')",
              "print('DCT2|' + ','.join(repr(float(v)) for v in dc))"
            ] @ (if usePywt then [
              "import pywt",
              "ca, cd = pywt.dwt(sig, 'db4', mode='symmetric')",
              "print('PYWT_CA|' + ','.join(repr(float(v)) for v in ca))",
              "print('PYWT_CD|' + ','.join(repr(float(v)) for v in cd))"
            ] else [])
            val (okRun, kvs, msg) = runPythonScript (c, "p3_sparse_fft_pywt", pyLines)
          in
            if not okRun then
              recordCheck (c, "p3-sparse-fft-pywt/py-exec", false, msg)
            else
              let
                fun chkList (lbl, got : real list, key : string, tol : real) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      let
                        val ok = List.length got = List.length exp
                          andalso ListPair.all (fn (x, y) => approxRelTol (tol, tol, x, y)) (got, exp)
                      in recordCheck (c, "p3-sparse-fft-pywt/py/" ^ lbl, ok, "vs " ^ key) end
                  | NONE => recordCheck (c, "p3-sparse-fft-pywt/py/" ^ lbl, false, "missing " ^ key)
              in
                chkList ("spsolve", Tensor.toList xSpLu, "SPSOLVE", 1.0e~12);
                chkList ("eigsh", Tensor.toList (#values eigRes), "EIGSH", 1.0e~9);
                chkList ("rfft-re", List.map #re (Tensor.toList rfftOut), "RFFT_RE", 1.0e~12);
                chkList ("rfft-im", List.map #im (Tensor.toList rfftOut), "RFFT_IM", 1.0e~12);
                chkList ("dct2", Tensor.toList dctOut, "DCT2", 1.0e~12);
                if usePywt then
                  (chkList ("pywt-db4-cA", Tensor.toList (#cA dwt1), "PYWT_CA", 1.0e~11);
                   chkList ("pywt-db4-cD", Tensor.toList (#cD dwt1), "PYWT_CD", 1.0e~11))
                else
                  recordSkippedOracle (c, "p3-sparse-fft-pywt/pywt", "pywt not installed")
              end
          end
    in
      ()
    end

  (* ---- Suite 10: p4-interp-fit (E01, E02) ---- *)

  fun suiteP4InterpFit (c : ctx) : unit =
    let
      (* E01: Hermite, Cubic, PCHIP, 2D Bicubic, Clough-Tocher, 2D/3D Shepard, RBF *)
      fun poly5 x = x * x * x * x * x - 2.0 * x * x * x + x + 1.0
      fun dpoly5 x = 5.0 * x * x * x * x - 6.0 * x * x + 1.0
      val herm = NagE01.e01ae {
        nodes = Vector.fromList [
          {x = 0.0, derivs = rv [poly5 0.0, dpoly5 0.0]},
          {x = 1.0, derivs = rv [poly5 1.0, dpoly5 1.0]},
          {x = 2.0, derivs = rv [poly5 2.0, dpoly5 2.0]}
        ]
      }
      val hermOk = List.all (fn x => approxRelTol (1.0e~12, 1.0e~12, Interp1d.eval (herm, x), poly5 x))
        [0.25, 0.7, 1.35, 1.85]
      val spXs = rv [0.0, 0.5, 1.2, 2.0, 2.8, 3.5]
      val spYs = rv [0.0, 0.4, 1.1, 1.5, 2.2, 3.0]
      val spCub = NagE01.e01ba (spXs, spYs)
      val spPch = NagE01.e01be (spXs, spYs)
      val evalPts = rv [0.25, 0.85, 1.6, 2.4, 3.15]
      val cubVals = NagE01.e01bf (spCub, evalPts)
      val pchVals = NagE01.e01bf (spPch, evalPts)
      val {values = pchV2, derivs = pchD2} = NagE01.e01bg (spPch, evalPts)
      val cubInt = NagE01.e01bh (spCub, 0.0, 3.5)
      val pchMonotone = RealVector.all (fn d => d >= ~1.0e~12) pchD2
      val () = recordCheck (c, "p4-interp-fit/self/e01-hermite-cubic-pchip",
        hermOk andalso pchMonotone
        andalso Real.== (RealVector.sub (pchVals, 0), RealVector.sub (pchV2, 0))
        andalso Real.isFinite cubInt,
        "Hermite deg-5 exact & PCHIP monotone")

      (* 2D bicubic, Clough-Tocher, 2D & 3D Shepard, RBF exact quadratic/node reproduction *)
      val gx = rv [0.0, 0.5, 1.0, 1.5, 2.0]
      val gy = rv [0.0, 0.5, 1.0, 1.5, 2.0]
      fun quad2 (x, y) = x * x + 2.0 * x * y - y * y + 0.5 * x - y + 1.0
      val gz = matF64 (5, 5, List.tabulate (25, fn idx =>
        quad2 (RealVector.sub (gx, idx div 5), RealVector.sub (gy, idx mod 5))))
      val bicub = NagE01.e01da {xs = gx, ys = gy, zs = gz}
      val bicubVal = InterpGrid.eval (bicub, rv [0.73, 1.27])
      val scatPts2 = [
        (0.0, 0.0), (1.0, 0.0), (2.0, 0.0), (0.0, 1.0), (1.0, 1.0),
        (2.0, 1.0), (0.0, 2.0), (1.0, 2.0), (2.0, 2.0), (0.5, 0.5),
        (1.5, 0.5), (0.5, 1.5), (1.5, 1.5)
      ]
      val scX = rv (List.map #1 scatPts2)
      val scY = rv (List.map #2 scatPts2)
      val scF = rv (List.map quad2 scatPts2)
      val ct2 = NagE01.e01sa {xs = scX, ys = scY, fs = scF}
      val sh2 = NagE01.e01sg {xs = scX, ys = scY, fs = scF, nq = SOME 10, nw = SOME 8}
      val ctVal = NagE01.e01sb (ct2, 0.73, 1.27)
      val sh2Res = NagE01.e01sh (sh2, 0.73, 1.27)
      val scPtsMat = matF64 (List.length scatPts2, 2,
        List.concat (List.map (fn (x, y) => [x, y]) scatPts2))
      val rbf2 = NagE01.e01zm {
        points = scPtsMat, values = scF,
        kernel = InterpScattered.ThinPlateSpline, polyDegree = SOME 1, smoothing = 0.0
      }
      val rbfNodeErr =
        List.foldl (fn ((x, y), m) =>
          Real.max (m, Real.abs (InterpScattered.eval (rbf2, rv [x, y]) - quad2 (x, y)))) 0.0 scatPts2
      val () = recordCheck (c, "p4-interp-fit/self/e01-2d-bicubic-ct-shepard-rbf",
        approxRelTol (1.0e~10, 1.0e~10, bicubVal, quad2 (0.73, 1.27))
        andalso approxRelTol (1.0e~9, 1.0e~9, ctVal, quad2 (0.73, 1.27))
        andalso approxRelTol (1.0e~9, 1.0e~9, #value sh2Res, quad2 (0.73, 1.27))
        andalso approxRelTol (1.0e~8, 1.0e~8, #qx sh2Res, 2.0 * 0.73 + 2.0 * 1.27 + 0.5)
        andalso rbfNodeErr < 1.0e~10,
        "bicubic/CT/Shepard quadratic exact & RBF node err=" ^ realAscii rbfNodeErr)

      (* E02: Chebyshev deriv/intg, Remez equioscillation, B-spline, L1/Linf optimality, Pade *)
      val chebExp = NagE02.e02af {f = Math.exp, a = ~1.0, b = 1.0, degree = 12}
      val chebD = NagE02.e02ah chebExp
      val chebI = NagE02.e02aj (chebExp, Math.exp (~1.0))
      val rem = NagE02.e02al {f = Math.exp, a = ~1.0, b = 1.0, degree = 3, tol = SOME 1.0e~12}
      val remNodes = realVecToList (#referenceNodes rem)
      val remErrs = realVecToList (#referenceErrors rem)
      val remAlt =
        List.length remNodes = 5
        andalso List.all (fn e => approxRelTol (1.0e~5, 1.0e~7, Real.abs e, #maxError rem)) remErrs
        andalso (List.nth (remErrs, 0) * List.nth (remErrs, 1) < 0.0)
        andalso (List.nth (remErrs, 1) * List.nth (remErrs, 2) < 0.0)
        andalso (List.nth (remErrs, 2) * List.nth (remErrs, 3) < 0.0)
        andalso (List.nth (remErrs, 3) * List.nth (remErrs, 4) < 0.0)

      val bsXs = RealVector.tabulate (21, fn i => Real.fromInt i / 20.0)
      val bsYs = RealVector.tabulate (21, fn i => let val x = Real.fromInt i / 20.0 in Math.sin (2.0 * x) + 0.3 * x end)
      val bsFit = NagE02.e02ba {xs = bsXs, ys = bsYs, weights = NONE, interiorKnots = rv [0.25, 0.5, 0.75], degree = 3}
      val bsInt = NagE02.e02bd (bsFit, 0.0, 1.0)
      val exactBsInt = 0.5 * (1.0 - Math.cos 2.0) + 0.15

      (* L1 and Linf discrete fit optimality certificates *)
      val lDesign = matF64 (7, 2, [1.0, 0.0, 1.0, 1.0, 1.0, 2.0, 1.0, 3.0, 1.0, 4.0, 1.0, 5.0, 1.0, 6.0])
      val lRhs = rv [1.0, 2.1, 2.9, 10.0, 5.1, 5.9, 7.0]
      val l1Fit = NagE02.e02ga {design = lDesign, rhs = lRhs}
      val linfFit = NagE02.e02gc {design = lDesign, rhs = lRhs}
      fun evalL1 (a0, a1) =
        List.foldl (fn (i, s) =>
          s + Real.abs (a0 + a1 * Real.fromInt i - RealVector.sub (lRhs, i))) 0.0 [0, 1, 2, 3, 4, 5, 6]
      fun evalLinf (a0, a1) =
        List.foldl (fn (i, m) =>
          Real.max (m, Real.abs (a0 + a1 * Real.fromInt i - RealVector.sub (lRhs, i)))) 0.0 [0, 1, 2, 3, 4, 5, 6]
      val l1c0 = RealVector.sub (#coeffs l1Fit, 0)
      val l1c1 = RealVector.sub (#coeffs l1Fit, 1)
      val l1Opt = List.all (fn (d0, d1) => evalL1 (l1c0 + d0, l1c1 + d1) + 1.0e~10 >= #l1Norm l1Fit)
        [(1.0e~3, 0.0), (~1.0e~3, 0.0), (0.0, 1.0e~3), (0.0, ~1.0e~3)]
      val lic0 = RealVector.sub (#coeffs linfFit, 0)
      val lic1 = RealVector.sub (#coeffs linfFit, 1)
      val liOpt = List.all (fn (d0, d1) => evalLinf (lic0 + d0, lic1 + d1) + 1.0e~10 >= #maxError linfFit)
        [(1.0e~3, 0.0), (~1.0e~3, 0.0), (0.0, 1.0e~3), (0.0, ~1.0e~3)]

      val padeExp = NagE02.e02ra {
        coeffs = rv [1.0, 1.0, 0.5, 1.0/6.0, 1.0/24.0, 1.0/120.0, 1.0/720.0],
        numDeg = 3, denDeg = 3
      }
      val padeVal = NagE02.e02rb (padeExp, 0.5)
      val () = recordCheck (c, "p4-interp-fit/self/e02-cheb-remez-bspline-l1-linf-pade",
        approxRelTol (1.0e~10, 1.0e~11, NagE02.e02ae (chebD, 0.3), Math.exp 0.3)
        andalso approxRelTol (1.0e~10, 1.0e~11, NagE02.e02ae (chebI, 0.3), Math.exp 0.3)
        andalso #converged rem andalso remAlt
        andalso approxRelTol (1.0e~4, 1.0e~5, bsInt, exactBsInt)
        andalso l1Opt andalso liOpt
        andalso approxRelTol (1.0e~7, 1.0e~8, padeVal, Math.exp 0.5),
        "Cheb/Remez-equiosc/BSpline/L1/Linf/Pade[3,3]")

      (* Tier 1: Batched Python scipy.interpolate check *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p4-interp-fit/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val rbfEvalPt = InterpScattered.eval (rbf2, rv [0.73, 1.27])
            val bsEvalPts = [0.1, 0.35, 0.6, 0.9]
            val bsEvalGot = List.map (fn x => NagE02.e02bb (bsFit, x)) bsEvalPts
            val pyLines = [
              "import math, numpy as np",
              "from scipy.interpolate import CubicSpline, PchipInterpolator, LSQUnivariateSpline, RBFInterpolator, pade",
              "xs = np.array([0.0, 0.5, 1.2, 2.0, 2.8, 3.5])",
              "ys = np.array([0.0, 0.4, 1.1, 1.5, 2.2, 3.0])",
              "pts = np.array([0.25, 0.85, 1.6, 2.4, 3.15])",
              "cs = CubicSpline(xs, ys, bc_type='not-a-knot')",
              "pc = PchipInterpolator(xs, ys)",
              "print('CUB|' + ','.join(repr(float(v)) for v in cs(pts)))",
              "print('PCH|' + ','.join(repr(float(v)) for v in pc(pts)))",
              "bxs = np.linspace(0.0, 1.0, 21)",
              "bys = np.sin(2.0 * bxs) + 0.3 * bxs",
              "lsq = LSQUnivariateSpline(bxs, bys, [0.25, 0.5, 0.75], k=3)",
              "print('BSPL|' + ','.join(repr(float(v)) for v in lsq([0.1, 0.35, 0.6, 0.9])))",
              "sc = np.array([[0,0],[1,0],[2,0],[0,1],[1,1],[2,1],[0,2],[1,2],[2,2],[0.5,0.5],[1.5,0.5],[0.5,1.5],[1.5,1.5]], dtype=float)",
              "sf = sc[:,0]**2 + 2*sc[:,0]*sc[:,1] - sc[:,1]**2 + 0.5*sc[:,0] - sc[:,1] + 1.0",
              "rbf = RBFInterpolator(sc, sf, kernel='thin_plate_spline', degree=1, smoothing=0.0)",
              "print('RBF|' + repr(float(rbf([[0.73, 1.27]])[0])))",
              "p, q = pade([1.0, 1.0, 0.5, 1.0/6.0, 1.0/24.0, 1.0/120.0, 1.0/720.0], 3)",
              "print('PADE|' + repr(float(p(0.5) / q(0.5))))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p4_interp_scipy", pyLines)
          in
            if not okRun then
              recordCheck (c, "p4-interp-fit/py-exec", false, msg)
            else
              let
                fun chkL (lbl, got, key, tol) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p4-interp-fit/scipy/" ^ lbl,
                        List.length got = List.length exp
                        andalso ListPair.all (fn (a, b) => approxRelTol (tol, tol, a, b)) (got, exp),
                        "vs scipy " ^ key)
                  | NONE => recordCheck (c, "p4-interp-fit/scipy/" ^ lbl, false, "missing " ^ key)
                fun chkR (lbl, got, key, tol) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p4-interp-fit/scipy/" ^ lbl,
                        approxRelTol (tol, tol, got, exp), "got=" ^ realAscii got ^ " exp=" ^ realAscii exp)
                  | NONE => recordCheck (c, "p4-interp-fit/scipy/" ^ lbl, false, "missing " ^ key)
              in
                chkL ("cubic-notaknot", realVecToList cubVals, "CUB", 1.0e~12);
                chkL ("pchip", realVecToList pchVals, "PCH", 1.0e~12);
                chkL ("lsq-bspline", bsEvalGot, "BSPL", 1.0e~9);
                chkR ("rbf-tps", rbfEvalPt, "RBF", 1.0e~10);
                chkR ("pade-3-3", padeVal, "PADE", 1.0e~12)
              end
          end

      (* Tier 2: Batched R stats::spline / splines::bs check *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#rscript (#oracles c))) then
          recordSkippedOracle (c, "p4-interp-fit/r-splines", #note (#rscript (#oracles c)))
        else if not (#hasRSplines (#oracles c)) then
          recordSkippedOracle (c, "p4-interp-fit/r-splines", "R splines package not installed")
        else
          let
            val bsEvalPts = [0.1, 0.35, 0.6, 0.9]
            val bsEvalGot = List.map (fn x => NagE02.e02bb (bsFit, x)) bsEvalPts
            val rLines = [
              "suppressPackageStartupMessages(library(splines))",
              "bxs <- seq(0, 1, length.out=21)",
              "bys <- sin(2 * bxs) + 0.3 * bxs",
              "fit <- lm(bys ~ bs(bxs, knots=c(0.25, 0.5, 0.75), degree=3, Boundary.knots=c(0, 1)))",
              "pred <- predict(fit, newdata=data.frame(bxs=c(0.1, 0.35, 0.6, 0.9)))",
              "cat('R_BSPL|', paste(sprintf('%.15g', pred), collapse=','), '\\n', sep='')"
            ]
            val (okRun, kvs, msg) = runRScript (c, "p4_interp_r", rLines)
          in
            if not okRun then
              recordCheck (c, "p4-interp-fit/r-exec", false, msg)
            else
              case Option.mapPartial parseRealListCsv (findKv (kvs, "R_BSPL")) of
                SOME exp =>
                  recordCheck (c, "p4-interp-fit/r/bspline-ls",
                    List.length bsEvalGot = List.length exp
                    andalso ListPair.all (fn (a, b) => approxRelTol (1.0e~8, 1.0e~9, a, b)) (bsEvalGot, exp),
                    "vs R splines::bs + lm")
              | NONE => recordCheck (c, "p4-interp-fit/r/bspline-ls", false, "missing R_BSPL")
          end
    in
      ()
    end

  (* ---- Suite 11: p5-diffeq (D02, D05) ---- *)

  fun suiteP5Diffeq (c : ctx) : unit =
    let
      (* Solve Hairer-Wanner stiff benchmarks once and check against Tier 5 golden file *)
      fun robRhs (_, y) =
        let
          val y0 = RealVector.sub (y, 0)
          val y1 = RealVector.sub (y, 1)
          val y2 = RealVector.sub (y, 2)
        in rv [~0.04 * y0 + 1.0e4 * y1 * y2,
               0.04 * y0 - 1.0e4 * y1 * y2 - 3.0e7 * y1 * y1,
               3.0e7 * y1 * y1] end
      fun robJac (_, y) =
        let
          val y1 = RealVector.sub (y, 1)
          val y2 = RealVector.sub (y, 2)
        in matF64 (3, 3, [
          ~0.04, 1.0e4 * y2, 1.0e4 * y1,
           0.04, ~1.0e4 * y2 - 6.0e7 * y1, ~1.0e4 * y1,
           0.0,  6.0e7 * y1, 0.0
        ]) end
      val robSol = NagD02.d02ej {
        rhs = robRhs, jacobian = SOME robJac, t0 = 0.0, t1 = 1000.0,
        y0 = rv [1.0, 0.0, 0.0], tol = 1.0e~8, event = NONE
      }

      fun vdpRhs (_, y) =
        let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
        in rv [y1, 100.0 * ((1.0 - y0 * y0) * y1 - y0)] end
      fun vdpJac (_, y) =
        let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
        in matF64 (2, 2, [0.0, 1.0, 100.0 * (~2.0 * y0 * y1 - 1.0), 100.0 * (1.0 - y0 * y0)]) end
      val vdpSol = NagD02.d02ej {
        rhs = vdpRhs, jacobian = SOME vdpJac, t0 = 0.0, t1 = 2.0,
        y0 = rv [2.0, 0.0], tol = 1.0e~8, event = NONE
      }

      fun hiresRhs (_, y) =
        let
          val y1 = RealVector.sub (y, 0) val y2 = RealVector.sub (y, 1)
          val y3 = RealVector.sub (y, 2) val y4 = RealVector.sub (y, 3)
          val y5 = RealVector.sub (y, 4) val y6 = RealVector.sub (y, 5)
          val y7 = RealVector.sub (y, 6) val y8 = RealVector.sub (y, 7)
        in rv [
          ~1.71 * y1 + 0.43 * y2 + 8.32 * y3 + 0.0007,
          1.71 * y1 - 8.75 * y2,
          ~10.03 * y3 + 0.43 * y4 + 0.035 * y5,
          8.32 * y2 + 1.71 * y3 - 1.12 * y4,
          ~1.745 * y5 + 0.43 * y6 + 0.43 * y7,
          ~280.0 * y6 * y8 + 0.69 * y4 + 1.71 * y5 - 0.43 * y6 + 0.69 * y7,
          280.0 * y6 * y8 - 1.81 * y7,
          ~280.0 * y6 * y8 + 1.81 * y7
        ] end
      val hiresSol = NagD02.d02ej {
        rhs = hiresRhs, jacobian = NONE, t0 = 0.0, t1 = 321.8122,
        y0 = rv [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0057], tol = 1.0e~7, event = NONE
      }

      (* BVPs: Bratu lower branch (y'' + exp(y) = 0, y(0)=y(1)=0) & Troesch (lam=2) *)
      val bvpMesh = RealVector.tabulate (21, fn i => Real.fromInt i / 20.0)
      val bvpOpts = NagD02.d02tv {order = Bvp.Order4, tol = 1.0e~9, maxMeshNodes = 200}
      val bratuSol = NagD02.d02tk bvpOpts {
        rhs = fn (_, y, _) => rv [RealVector.sub (y, 1), ~(Math.exp (RealVector.sub (y, 0)))],
        bc = fn (ya, yb, _) => rv [RealVector.sub (ya, 0), RealVector.sub (yb, 0)],
        xs = bvpMesh,
        yInit = Vector.tabulate (21, fn i =>
          let val x = Real.fromInt i / 20.0 in rv [0.5 * x * (1.0 - x), 0.5 - x] end),
        pInit = rv []
      }
      val troeschSol = NagD02.d02tk bvpOpts {
        rhs = fn (_, y, _) =>
          let val u = RealVector.sub (y, 0)
          in rv [RealVector.sub (y, 1), 2.0 * Math.sinh (2.0 * u)] end,
        bc = fn (ya, yb, _) => rv [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - 1.0],
        xs = bvpMesh,
        yInit = Vector.tabulate (21, fn i =>
          let val x = Real.fromInt i / 20.0 in rv [x, 1.0] end),
        pInit = rv []
      }

      (* Sturm-Liouville Mathieu eigenvalues via d02ka on [0, pi]:
         -y'' + (2 q cos(2x)) y = lambda y
         Even (a_r): y'(0) = 0, y'(pi) = 0 -> alphaA=0, betaA=1, alphaB=0, betaB=1
         Odd  (b_r): y(0) = 0, y(pi) = 0 -> alphaA=1, betaA=0, alphaB=1, betaB=0 *)
      fun solveMathieuSL (even : bool, k : int, q : real) : real =
        let
          val (aA, bA, aB, bB) = if even then (0.0, 1.0, 0.0, 1.0) else (1.0, 0.0, 1.0, 0.0)
          val res = NagD02.d02ka {
            p = fn _ => 1.0,
            q = fn x => 2.0 * q * Math.cos (2.0 * x),
            w = fn _ => 1.0,
            a = 0.0, b = Math.pi,
            alphaA = aA, betaA = bA, alphaB = aB, betaB = bB,
            k = k, tol = 1.0e~10
          }
        in #lambda res end

      (* Tier 5: Check all 12 rows of hairer_wanner_ode.tsv *)
      val () =
        case readTsvRows "hairer_wanner_ode.tsv" of
          NONE => recordCheck (c, "p5-diffeq/golden/load", false, "missing hairer_wanner_ode.tsv")
        | SOME rows =>
            let
              val () = recordCheck (c, "p5-diffeq/golden/count",
                List.length rows = 12, "rows=" ^ Int.toString (List.length rows))
              fun checkRow cols =
                case cols of
                  [id, _, sParam, sExpCsv, sRtol, sAtol, src] =>
                    let
                      val rtol = parseRealOrZero sRtol
                      val atol = parseRealOrZero sAtol
                      val expOpt = parseRealListCsv sExpCsv
                      val gotOpt : real list option =
                        case id of
                          "Robertson_t0p4" => SOME (realVecToList (#eval robSol 0.4))
                        | "Robertson_t40" => SOME (realVecToList (#eval robSol 40.0))
                        | "Robertson_t1000" => SOME (realVecToList (#eval robSol 1000.0))
                        | "VanDerPol100_t1" => SOME (realVecToList (#eval vdpSol 1.0))
                        | "VanDerPol100_t2" => SOME (realVecToList (#eval vdpSol 2.0))
                        | "HIRES_t321" => SOME (realVecToList (#eval hiresSol 321.8122))
                        | "Bratu_lower" =>
                            SOME [RealVector.sub (#y (NagD02.d02tz (bratuSol, 0.5)), 0),
                                  RealVector.sub (#y (NagD02.d02tz (bratuSol, 0.0)), 1)]
                        | "Troesch_lam2" =>
                            SOME [RealVector.sub (#y (NagD02.d02tz (troeschSol, 0.5)), 0),
                                  RealVector.sub (#y (NagD02.d02tz (troeschSol, 0.0)), 1)]
                        | "Mathieu_SL_a0_q1" => SOME [solveMathieuSL (true, 0, parseRealOrZero sParam)]
                        | "Mathieu_SL_a2_q5" => SOME [solveMathieuSL (true, 2, parseRealOrZero sParam)]
                        | "Mathieu_SL_b1_q1" => SOME [solveMathieuSL (false, 0, parseRealOrZero sParam)]
                        | "Mathieu_SL_b2_q5" => SOME [solveMathieuSL (false, 1, parseRealOrZero sParam)]
                        | _ => NONE
                    in
                      case (gotOpt, expOpt) of
                        (SOME got, SOME exp) =>
                          let
                            val ok = List.length got = List.length exp
                              andalso ListPair.all (fn (g, e) => approxRelTol (rtol, atol, g, e)) (got, exp)
                          in
                            recordCheck (c, "p5-diffeq/hw/" ^ id, ok,
                              "got=" ^ String.concatWith "," (List.map realAscii got) ^ " (" ^ src ^ ")")
                          end
                      | _ => recordCheck (c, "p5-diffeq/hw/" ^ id, false, "unmapped or bad expected")
                    end
                | _ => recordCheck (c, "p5-diffeq/hw/malformed", false, "bad TSV row")
            in
              List.app checkRow rows
            end

      (* Tier 4: DOP853 Kepler conservation, Yoshida4 symplectic, DAE Robertson conservation, D05 integral eqs *)
      val dopOpts = NagD02.d02pv {method = Ivp.DOP853, rtol = 1.0e~12, atol = 1.0e~14, initialStep = NONE, maxStep = NONE}
      fun keplerRhs (_, y) =
        let
          val x = RealVector.sub (y, 0) val yy = RealVector.sub (y, 1)
          val vx = RealVector.sub (y, 2) val vy = RealVector.sub (y, 3)
          val r3 = Math.pow (x * x + yy * yy, 1.5)
        in rv [vx, vy, ~x / r3, ~yy / r3] end
      val kepY0 = rv [0.5, 0.0, 0.0, Math.sqrt 3.0]
      val kepSol = NagD02.d02pe dopOpts {rhs = keplerRhs, t0 = 0.0, t1 = 2.0 * Math.pi, y0 = kepY0, events = []}
      fun kepE v =
        let
          val x = RealVector.sub (v, 0) val yy = RealVector.sub (v, 1)
          val vx = RealVector.sub (v, 2) val vy = RealVector.sub (v, 3)
        in 0.5 * (vx * vx + vy * vy) - 1.0 / Math.sqrt (x * x + yy * yy) end
      val kepEnd = #eval kepSol (2.0 * Math.pi)
      val kepDrift = Real.abs (kepE kepEnd - kepE kepY0)

      val hamSol = Ivp.solveHamiltonian {
        dq = fn p => p,
        dp = fn q => rv [~(RealVector.sub (q, 0))],
        t0 = 0.0, t1 = 20.0 * Math.pi,
        q0 = rv [1.0], p0 = rv [0.0],
        step = 0.05, method = Ivp.Yoshida4, limits = NONE
      }
      val hamEnd = #eval hamSol (20.0 * Math.pi)
      val hamE = 0.5 * (RealVector.sub (hamEnd, 0) * RealVector.sub (hamEnd, 0)
                        + RealVector.sub (hamEnd, 1) * RealVector.sub (hamEnd, 1))
      val () = recordCheck (c, "p5-diffeq/self/dop853-yoshida4-conservation",
        kepDrift < 1.0e~9 andalso Real.abs (hamE - 0.5) < 1.0e~7,
        "keplerDrift=" ^ realAscii kepDrift ^ " yoshidaDrift=" ^ realAscii (Real.abs (hamE - 0.5)))

      (* DAE Robertson index-1 formulation algebraic mass balance y0 + y1 + y2 = 1 *)
      val daeOpts = NagD02.d02mv {rtol = 1.0e~8, atol = 1.0e~10, maxOrder = SOME 5, initialStep = NONE, maxStep = NONE}
      val daeSol = NagD02.d02nb daeOpts {
        residual = fn (_, y, yp) =>
          let
            val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1) val y2 = RealVector.sub (y, 2)
            val yp0 = RealVector.sub (yp, 0) val yp1 = RealVector.sub (yp, 1)
          in rv [yp0 - (~0.04 * y0 + 1.0e4 * y1 * y2),
                 yp1 - (0.04 * y0 - 1.0e4 * y1 * y2 - 3.0e7 * y1 * y1),
                 y0 + y1 + y2 - 1.0] end,
        jacobian = NONE, t0 = 0.0, t1 = 40.0,
        y0 = rv [1.0, 0.0, 0.0], yp0 = rv [~0.04, 0.04, 0.0],
        varKinds = SOME (Vector.fromList [Dae.Differential, Dae.Differential, Dae.Algebraic])
      }
      val daeAt40 = #eval daeSol 40.0
      val daeMassErr = Real.abs (RealVector.sub (daeAt40, 0) + RealVector.sub (daeAt40, 1) + RealVector.sub (daeAt40, 2) - 1.0)
      val () = recordCheck (c, "p5-diffeq/self/d02nb-dae-robertson-conservation",
        daeMassErr < 1.0e~9
        andalso approxRelTol (1.0e~3, 1.0e~6, RealVector.sub (daeAt40, 0), 0.7158270687),
        "massErr=" ^ realAscii daeMassErr)

      (* D05: Fredholm 2nd-kind & Abel 1st/2nd-kind integral equations *)
      val fredSol = NagD05.d05aa {
        kernel = fn (x, t) => x * t,
        g = fn x => (5.0 / 6.0) * x,
        lambda = 0.5, a = 0.0, b = 1.0, nodes = 16, tol = 1.0e~12
      }
      val abel2Sol = NagD05.d05ba {
        alpha = 0.5, kernel = fn (_, _) => ~1.0,
        g = fn x => x + (4.0 / 3.0) * x * Math.sqrt x,
        a = 0.0, b = 1.0, order = 4, steps = 40
      }
      val abel1Sol = NagD05.d05bd {
        alpha = 0.5, kernel = fn (_, _) => 1.0,
        g = fn x => 2.0 * Math.sqrt x,
        a = 0.0, b = 1.0, order = 4, steps = 40
      }
      val () = recordCheck (c, "p5-diffeq/self/d05-fredholm-abel",
        approxRelTol (1.0e~11, 1.0e~12, #eval fredSol 0.7, 0.7)
        andalso approxRelTol (1.0e~4, 1.0e~4, #eval abel2Sol 0.5, 0.5)
        andalso approxRelTol (1.0e~3, 1.0e~3, #eval abel1Sol 0.5, 1.0),
        "d05aa/d05ba/d05bd")

      (* Tier 1: Batched Python scipy.integrate check *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p5-diffeq/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import math, numpy as np",
              "from scipy.integrate import solve_ivp, solve_bvp",
              "def kep(t, y):",
              "  r3 = (y[0]**2 + y[1]**2)**1.5",
              "  return [y[2], y[3], -y[0]/r3, -y[1]/r3]",
              "sk = solve_ivp(kep, (0.0, 2.0*math.pi), [0.5, 0.0, 0.0, math.sqrt(3.0)], method='DOP853', rtol=1e-12, atol=1e-14)",
              "print('KEP|' + ','.join(repr(float(v)) for v in sk.y[:, -1]))",
              "def bratu_rhs(x, y): return np.vstack((y[1], -np.exp(y[0])))",
              "def bratu_bc(ya, yb): return np.array([ya[0], yb[0]])",
              "xm = np.linspace(0, 1, 21)",
              "ym = np.vstack((0.5*xm*(1-xm), 0.5 - xm))",
              "sb = solve_bvp(bratu_rhs, bratu_bc, xm, ym, tol=1e-10)",
              "print('BRATU|' + repr(float(sb.sol(0.5)[0])) + ',' + repr(float(sb.sol(0.0)[1])))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p5_diffeq_scipy", pyLines)
          in
            if not okRun then
              recordCheck (c, "p5-diffeq/py-exec", false, msg)
            else
              let
                fun chkL (lbl, got, key, tol) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p5-diffeq/scipy/" ^ lbl,
                        List.length got = List.length exp
                        andalso ListPair.all (fn (a, b) => approxRelTol (tol, tol, a, b)) (got, exp),
                        "vs scipy.integrate " ^ key)
                  | NONE => recordCheck (c, "p5-diffeq/scipy/" ^ lbl, false, "missing " ^ key)
              in
                chkL ("dop853-kepler", realVecToList kepEnd, "KEP", 1.0e~7);
                chkL ("bvp-bratu",
                  [RealVector.sub (#y (NagD02.d02tz (bratuSol, 0.5)), 0),
                   RealVector.sub (#y (NagD02.d02tz (bratuSol, 0.0)), 1)],
                  "BRATU", 1.0e~7)
              end
          end
    in
      ()
    end

  (* ---- Suite 12: p6-pde-mesh (D03, D06, P1/P2 FEM) ---- *)

  fun suiteP6PdeMesh (c : ctx) : unit =
    let
      (* 1. 1D Parabolic MOL (d03pc): heat u_t = u_xx MMS spatial order ~ 2.0 *)
      fun heatErr (nx : int) : real =
        let
          val xs = RealVector.tabulate (nx, fn i => Real.fromInt i / Real.fromInt (nx - 1))
          val pde : Pde1dMol.flux_pde = {
            numPde = 1, geometry = Pde1dMol.Cartesian, pMatrix = NONE,
            flux = fn {ux, ...} => ux,
            source = fn _ => rv [0.0],
            leftBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
            rightBc = Pde1dMol.Dirichlet (fn _ => rv [0.0]),
            coupledOde = NONE
          }
          val opts : Pde1dMol.fd_options = {
            rtol = 1.0e~9, atol = 1.0e~11, initialStep = NONE, maxStep = NONE, limits = NONE
          }
          val sol = NagD03.d03pc opts {
            pde = pde, xs = xs, t0 = 0.0, t1 = 0.1,
            u0 = fn x => rv [Math.sin (Math.pi * x)]
          }
          val decay = Math.exp (~Math.pi * Math.pi * 0.1)
          fun maxE (i, m) =
            if i >= nx then m
            else
              let
                val x = RealVector.sub (xs, i)
                val uGot = RealVector.sub (Vector.sub (#uFinal sol, i), 0)
                val uEx = decay * Math.sin (Math.pi * x)
              in maxE (i + 1, Real.max (m, Real.abs (uGot - uEx))) end
        in maxE (0, 0.0) end
      val hErr21 = heatErr 21
      val hErr41 = heatErr 41
      val hOrder = Math.ln (hErr21 / hErr41) / Math.ln 2.0
      val () = recordCheck (c, "p6-pde-mesh/self/d03pc-1d-mol-order",
        hErr41 < 1.0e~3 andalso hOrder >= 1.85,
        "err21=" ^ realAscii hErr21 ^ " err41=" ^ realAscii hErr41 ^ " order=" ^ realAscii hOrder)

      (* 2. 1D Hyperbolic WENO5 (d03ps): linear advection order >= 4.0 *)
      val advLaw : PdeHyperbolic.conservation_law = {
        numVars = 1,
        flux = fn u => u,
        maxWaveSpeed = fn _ => 1.0,
        roeFlux = NONE, osherFlux = NONE, hllcFlux = NONE,
        source = NONE, diffusion = NONE
      }
      fun wenoErr (nx : int) : real =
        let
          val opts : PdeHyperbolic.options = {
            fluxScheme = PdeHyperbolic.Upwind,
            reconstruction = PdeHyperbolic.Weno5,
            integrator = PdeHyperbolic.SspRk3,
            cfl = 0.3, fixedDt = SOME 5.0e~4, entropyFix = 1.0e~2,
            rtol = 1.0e~8, atol = 1.0e~10, limits = NONE
          }
          val sol = NagD03.d03ps opts {
            law = advLaw, xMin = 0.0, xMax = 1.0, nx = nx, t0 = 0.0, t1 = 0.25,
            u0 = fn x => rv [Math.sin (2.0 * Math.pi * x)],
            leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
          }
          fun maxE (i, m) =
            if i >= nx then m
            else
              let
                val x = RealVector.sub (#xs sol, i)
                val uGot = RealVector.sub (Vector.sub (#uFinal sol, i), 0)
                val uEx = Math.sin (2.0 * Math.pi * (x - 0.25))
              in maxE (i + 1, Real.max (m, Real.abs (uGot - uEx))) end
        in maxE (0, 0.0) end
      val wErr32 = wenoErr 32
      val wErr64 = wenoErr 64
      val wOrder = Math.ln (wErr32 / wErr64) / Math.ln 2.0
      val () = recordCheck (c, "p6-pde-mesh/self/d03ps-weno5-order",
        wErr64 < 1.0e~4 andalso wOrder >= 3.8,
        "err32=" ^ realAscii wErr32 ^ " err64=" ^ realAscii wErr64 ^ " order=" ^ realAscii wOrder)

      (* 3. 1D Euler Sod shock tube: exact Riemann (d03px) & HLLC conservation (d03pf) *)
      val sodL : PdeHyperbolic.euler_state = {rho = 1.0, u = 0.0, p = 1.0}
      val sodR : PdeHyperbolic.euler_state = {rho = 0.125, u = 0.0, p = 0.1}
      val sodEx = NagD03.d03px {gamma = 1.4, left = sodL, right = sodR}
      val sodOpts : PdeHyperbolic.options = {
        fluxScheme = PdeHyperbolic.Hllc,
        reconstruction = PdeHyperbolic.Muscl PdeHyperbolic.VanLeer,
        integrator = PdeHyperbolic.SspRk3,
        cfl = 0.4, fixedDt = NONE, entropyFix = 1.0e~2,
        rtol = 1.0e~6, atol = 1.0e~8, limits = NONE
      }
      val sodSol = NagD03.d03pf sodOpts {
        law = PdeHyperbolic.eulerLaw {gamma = 1.4},
        xMin = 0.0, xMax = 1.0, nx = 80, t0 = 0.0, t1 = 0.15,
        u0 = fn x => PdeHyperbolic.eulerPrimToCons {gamma = 1.4} (if x < 0.5 then sodL else sodR),
        leftBc = PdeHyperbolic.Transmissive, rightBc = PdeHyperbolic.Transmissive
      }
      val sodMassErr = Real.abs (RealVector.sub (#finalMass sodSol, 0) - RealVector.sub (#initialMass sodSol, 0))
      val () = recordCheck (c, "p6-pde-mesh/self/d03pf-px-sod-shock",
        approxRelTol (1.0e~4, 1.0e~5, #pStar sodEx, 0.303130178)
        andalso approxRelTol (1.0e~4, 1.0e~5, #uStar sodEx, 0.92745262)
        andalso sodMassErr < 1.0e~9,
        "pStar=" ^ realAscii (#pStar sodEx) ^ " massErr=" ^ realAscii sodMassErr)

      (* 4. 2D Elliptic (SIP d03eb, Multigrid d03ed, FastPoisson2d) MMS order ~ 2.0 *)
      fun mkEllip2d (n : int) : PdeElliptic.elliptic_2d = {
        xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = n, ny = n,
        a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, c = fn _ => 0.0,
        f = fn (x, y) => 2.0 * Math.pi * Math.pi * Math.sin (Math.pi * x) * Math.sin (Math.pi * y),
        leftBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        rightBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        bottomBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
        topBc = PdeElliptic.Dirichlet2d (fn _ => 0.0)
      }
      fun ellip2dErr (n : int, u : Tensor.f64) : real =
        let
          val h = 1.0 / Real.fromInt (n - 1)
          fun go (j, i, m) =
            if j >= n then m
            else if i >= n then go (j + 1, 0, m)
            else
              let
                val x = Real.fromInt i * h
                val y = Real.fromInt j * h
                val ex = Math.sin (Math.pi * x) * Math.sin (Math.pi * y)
                val got = Tensor.get (u, [j, i])
              in go (j, i + 1, Real.max (m, Real.abs (got - ex))) end
        in go (0, 0, 0.0) end
      val mg17 = NagD03.d03ed PdeElliptic.defaultMgOptions (mkEllip2d 17)
      val mg33 = NagD03.d03ed PdeElliptic.defaultMgOptions (mkEllip2d 33)
      val sip17 = NagD03.d03eb PdeElliptic.defaultSipOptions (mkEllip2d 17)
      val e17 = ellip2dErr (17, #u mg17)
      val e33 = ellip2dErr (33, #u mg33)
      val eOrder2d = Math.ln (e17 / e33) / Math.ln 2.0
      val sipMgDiff = tensorMaxAbsDiffF64 (#u sip17, #u mg17)
      val () = recordCheck (c, "p6-pde-mesh/self/d03eb-ed-2d-elliptic-order",
        #converged mg17 andalso #converged mg33 andalso #converged sip17
        andalso eOrder2d >= 1.9 andalso sipMgDiff < 1.0e~7,
        "order2d=" ^ realAscii eOrder2d ^ " sip-mg=" ^ realAscii sipMgDiff)

      (* 5. 3D Helmholtz FFT (d03fa) MMS order ~ 2.0 *)
      fun helm3dErr (n : int) : real =
        let
          val h = 1.0 / Real.fromInt (n - 1)
          val c0 = 3.0 * Math.pi * Math.pi + 1.0
          val rhs = Tensor.fromList TensorDtype.f64 ([n, n, n],
            List.tabulate (n * n * n, fn idx =>
              let
                val k = idx div (n * n)
                val rem = idx mod (n * n)
                val j = rem div n
                val i = rem mod n
              in
                c0 * Math.sin (Math.pi * Real.fromInt i * h)
                   * Math.sin (Math.pi * Real.fromInt j * h)
                   * Math.sin (Math.pi * Real.fromInt k * h)
              end))
          val res = NagD03.d03fa {
            xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, zMin = 0.0, zMax = 1.0,
            nx = n, ny = n, nz = n, lambda = 1.0,
            xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet, zBc = PdeElliptic.FastDirichlet,
            rhs = rhs,
            xMinFace = NONE, xMaxFace = NONE, yMinFace = NONE, yMaxFace = NONE, zMinFace = NONE, zMaxFace = NONE,
            limits = NONE
          }
          val u = #u res
          fun go (idx, m) =
            if idx >= n * n * n then m
            else
              let
                val k = idx div (n * n)
                val rem = idx mod (n * n)
                val j = rem div n
                val i = rem mod n
                val ex = Math.sin (Math.pi * Real.fromInt i * h)
                       * Math.sin (Math.pi * Real.fromInt j * h)
                       * Math.sin (Math.pi * Real.fromInt k * h)
                val got = Tensor.get (u, [k, j, i])
              in go (idx + 1, Real.max (m, Real.abs (got - ex))) end
        in go (0, 0.0) end
      val e3d9 = helm3dErr 9
      val e3d17 = helm3dErr 17
      val order3d = Math.ln (e3d9 / e3d17) / Math.ln 2.0
      val () = recordCheck (c, "p6-pde-mesh/self/d03fa-3d-helmholtz-order",
        e3d17 < 1.0e~2 andalso order3d >= 1.85,
        "err9=" ^ realAscii e3d9 ^ " err17=" ^ realAscii e3d17 ^ " order=" ^ realAscii order3d)

      (* 6. 2D CDT + Ruppert + Smoothing + CSR Sparsity (D06) on square-with-hole *)
      fun pt (x, y) : Geom2d.point = {x = x, y = y}
      val extSq = Geom2dFemMesh.PolyLoop (Vector.fromList [pt (0.0, 0.0), pt (1.0, 0.0), pt (1.0, 1.0), pt (0.0, 1.0)])
      val holeSq = Geom2dFemMesh.PolyLoop (Vector.fromList [pt (0.35, 0.35), pt (0.65, 0.35), pt (0.65, 0.65), pt (0.35, 0.65)])
      val pslgHole = NagD06.d06ba {
        exterior = extSq, holes = [holeSq], sizing = fn _ => 0.2,
        minEdgeLength = NONE, maxEdgeLength = NONE,
        exteriorMarker = 1, holeMarkers = [2], maxVertices = 2000
      }
      val meshCdt = NagD06.d06aa pslgHole
      val meshRef = NagD06.d06ab {
        minAngleDeg = 26.0, maxArea = SOME 0.025, sizing = NONE,
        maxVertices = 2000, maxTriangles = 4000, allowBoundarySplit = true
      } pslgHole
      val meshSm = NagD06.d06ca Geom2dFemMesh.defaultSmoothOptions meshRef
      val repRef = Geom2dFemMesh.meshQuality meshRef
      val repSm = Geom2dFemMesh.meshQuality meshSm
      val patP1 = NagD06.d06cb Geom2dFemMesh.P1 meshRef
      val patP2 = NagD06.d06cb Geom2dFemMesh.P2 meshRef
      val () = recordCheck (c, "p6-pde-mesh/self/d06-cdt-ruppert-smooth-sparsity",
        #eulerCharacteristic repRef = 0
        andalso #allPositiveOrientation repRef andalso #isConstrainedDelaunay repRef
        andalso #invertedTriangles repRef = 0 andalso #minAngleDeg repRef >= 25.0
        andalso approxRelTol (1.0e~10, 1.0e~10, #totalArea repRef, 0.91)
        andalso #allPositiveOrientation repSm andalso #invertedTriangles repSm = 0
        andalso #numNodes patP1 = #numVertices repRef
        andalso #numNodes patP2 > #numNodes patP1
        andalso Vector.length (#triangles meshCdt) > 0,
        "euler=" ^ Int.toString (#eulerCharacteristic repRef)
        ^ " area=" ^ realAscii (#totalArea repRef)
        ^ " minAng=" ^ realAscii (#minAngleDeg repRef))

      (* 7. 2D P1 & P2 Lagrange FEM MMS convergence order & P2 quadratic exactness *)
      fun mkSqMesh (h : real) =
        let
          val pslg = NagD06.d06ba {
            exterior = extSq, holes = [], sizing = fn _ => h,
            minEdgeLength = NONE, maxEdgeLength = NONE,
            exteriorMarker = 1, holeMarkers = [], maxVertices = 4000
          }
        in
          NagD06.d06ab {
            minAngleDeg = 28.0, maxArea = SOME (0.6 * h * h), sizing = NONE,
            maxVertices = 4000, maxTriangles = 8000, allowBoundarySplit = true
          } pslg
        end
      val mCoarse = mkSqMesh 0.25
      val mFine = mkSqMesh 0.125
      val sinProb : PdeFem2d.elliptic_problem = {
        diffusion = fn _ => PdeFem2d.isotropic 1.0,
        convection = NONE, reaction = NONE,
        source = fn {x, y} => 2.0 * Math.pi * Math.pi * Math.sin (Math.pi * x) * Math.sin (Math.pi * y),
        bcForMarker = fn _ => SOME (PdeFem2d.FemDirichlet (fn _ => 0.0))
      }
      fun uSinEx ({x, y} : Geom2d.point) = Math.sin (Math.pi * x) * Math.sin (Math.pi * y)
      val p1Opts = PdeFem2d.defaultEllipticOptions
      val p2Opts : PdeFem2d.elliptic_options = {
        order = Geom2dFemMesh.P2, quadDegree = 6, solver = PdeFem2d.FemDirect,
        tol = 1.0e~11, maxIter = 500, limits = NONE
      }
      val p1ErrC = PdeFem2d.l2Error (PdeFem2d.solveElliptic p1Opts mCoarse sinProb) uSinEx
      val p1ErrF = PdeFem2d.l2Error (PdeFem2d.solveElliptic p1Opts mFine sinProb) uSinEx
      val p1Ord = Math.ln (p1ErrC / p1ErrF) / Math.ln 2.0
      val p2ErrC = PdeFem2d.l2Error (PdeFem2d.solveElliptic p2Opts mCoarse sinProb) uSinEx
      val p2ErrF = PdeFem2d.l2Error (PdeFem2d.solveElliptic p2Opts mFine sinProb) uSinEx
      val p2Ord = Math.ln (p2ErrC / p2ErrF) / Math.ln 2.0
      val quadProb : PdeFem2d.elliptic_problem = {
        diffusion = fn _ => PdeFem2d.isotropic 1.0,
        convection = NONE, reaction = NONE,
        source = fn _ => ~4.0,
        bcForMarker = fn _ => SOME (PdeFem2d.FemDirichlet (fn {x, y} => x * x + y * y))
      }
      val p2QuadErr = PdeFem2d.l2Error (PdeFem2d.solveElliptic p2Opts mCoarse quadProb) (fn {x, y} => x * x + y * y)
      val () = recordCheck (c, "p6-pde-mesh/self/fem2d-p1-p2-orders",
        p1Ord >= 1.75 andalso p2Ord >= 2.6 andalso p2QuadErr < 1.0e~11,
        "p1Ord=" ^ realAscii p1Ord ^ " p2Ord=" ^ realAscii p2Ord ^ " p2Quad=" ^ realAscii p2QuadErr)

      (* 8. Black-Scholes PDE vs Analytic parity (d03nc vs d03nd vs s30aa) *)
      val bsParams : PdeBlackScholes.market_params = {
        spot = 100.0, strike = 100.0, maturity = 1.0, rate = 0.05, dividend = 0.02, volatility = 0.25
      }
      val bsPdeOpts : PdeBlackScholes.pde_options = {
        scheme = PdeBlackScholes.CrankNicolsonRannacher,
        numSpot = 300, numTime = 300, sMaxFactor = 4.0,
        psorOmega = 1.2, psorTol = 1.0e~10, psorMaxIter = 500, limits = NONE
      }
      val pdeCall = NagD03.d03nc bsPdeOpts {
        kind = PdeBlackScholes.Call, style = PdeBlackScholes.European,
        barrier = PdeBlackScholes.NoBarrier, params = bsParams
      }
      val anaCall = NagD03.d03nd {
        kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier, params = bsParams
      }
      val s30Call = NagS30.s30aa {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val () = recordCheck (c, "p6-pde-mesh/self/d03nc-d03nd-s30aa-parity",
        Real.abs (#price pdeCall - #price anaCall) < 5.0e~3
        andalso approxRelTol (1.0e~12, 1.0e~12, #price anaCall, s30Call),
        "pde=" ^ realAscii (#price pdeCall) ^ " ana=" ^ realAscii (#price anaCall))
    in
      ()
    end

  (* ---- Suite 13: p7-opt-or (E04, E05, H) ---- *)

  fun suiteP7OptOr (c : ctx) : unit =
    let
      (* Helpers for building sparse matrices for OptLp/OptQp/OptMilp/OptNlp *)
      fun spMat (r, cols, entries) =
        SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = cols, entries = entries}
      val nlsOpts = OptNls.defaultOptions
      val nlpOpts : OptNlp.options = {
        method = OptNlp.Sqp, hessianMode = OptNlp.Lbfgs,
        tolFeas = 1.0e~8, tolOpt = 1.0e~8, tolComp = 1.0e~8,
        maxIter = 500, maxFuncEvals = 10000, initMu = 0.1, initTrustRadius = 1.0,
        limits = OptLimits.default
      }
      val qpOpts = OptQp.defaultOptions
      val lpOpts = OptLp.defaultOptions
      val milpOpts = OptMilp.defaultOptions

      fun solveMgh (n, m, x0, evalRes) =
        let
          val sol = NagE04.e04gg nlsOpts {
            n = n, m = m, x0 = rv x0,
            colLower = RealVector.tabulate (n, fn _ => Real.negInf),
            colUpper = RealVector.tabulate (n, fn _ => Real.posInf),
            evalRes = evalRes, evalJac = NONE, evalJacSparse = NONE, jacPattern = NONE
          }
        in (#cost sol, realVecToList (#x sol), #status sol = OptLp.Optimal) end

      (* Solve all 18 certified benchmarks from mgh_hs_opt.tsv *)
      fun solveBench (id : string) : (real * real list * bool) option =
        case id of
          "MGH01_Rosenbrock" =>
            SOME (solveMgh (2, 2, [~1.2, 1.0], fn v =>
              let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
              in rv [10.0 * (y - x * x), 1.0 - x] end))
        | "MGH02_FreudensteinRoth" =>
            SOME (solveMgh (2, 2, [4.0, 3.0], fn v =>
              let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
              in rv [~13.0 + x + ((5.0 - y) * y - 2.0) * y,
                     ~29.0 + x + ((y + 1.0) * y - 14.0) * y] end))
        | "MGH05_Beale" =>
            SOME (solveMgh (2, 3, [1.0, 1.0], fn v =>
              let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
              in rv [1.5 - x * (1.0 - y), 2.25 - x * (1.0 - y * y), 2.625 - x * (1.0 - y * y * y)] end))
        | "MGH07_HelicalValley" =>
            SOME (solveMgh (3, 3, [~1.0, 0.0, 0.0], fn v =>
              let
                val x1 = RealVector.sub (v, 0) val x2 = RealVector.sub (v, 1) val x3 = RealVector.sub (v, 2)
                val theta =
                  if x1 > 0.0 then Math.atan (x2 / x1) / (2.0 * Math.pi)
                  else if x1 < 0.0 then Math.atan (x2 / x1) / (2.0 * Math.pi) + 0.5
                  else if x2 >= 0.0 then 0.25 else ~0.25
              in rv [10.0 * (x3 - 10.0 * theta), 10.0 * (Math.sqrt (x1 * x1 + x2 * x2) - 1.0), x3] end))
        | "MGH13_PowellSingular" =>
            SOME (solveMgh (4, 4, [3.0, ~1.0, 0.0, 1.0], fn v =>
              let
                val x1 = RealVector.sub (v, 0) val x2 = RealVector.sub (v, 1)
                val x3 = RealVector.sub (v, 2) val x4 = RealVector.sub (v, 3)
              in rv [x1 + 10.0 * x2, Math.sqrt 5.0 * (x3 - x4),
                     (x2 - 2.0 * x3) * (x2 - 2.0 * x3),
                     Math.sqrt 10.0 * (x1 - x4) * (x1 - x4)] end))
        | "MGH14_Wood" =>
            SOME (solveMgh (4, 6, [~3.0, ~1.0, ~3.0, ~1.0], fn v =>
              let
                val x1 = RealVector.sub (v, 0) val x2 = RealVector.sub (v, 1)
                val x3 = RealVector.sub (v, 2) val x4 = RealVector.sub (v, 3)
              in rv [10.0 * (x2 - x1 * x1), 1.0 - x1,
                     Math.sqrt 90.0 * (x4 - x3 * x3), 1.0 - x3,
                     Math.sqrt 10.0 * (x2 + x4 - 2.0), (x2 - x4) / Math.sqrt 10.0] end))
        | "HS1" =>
            let
              val s = NagE04.e04uc nlpOpts {
                sense = OptLp.Minimize, n = 2, m = 0, x0 = rv [~2.0, 1.0],
                colLower = rv [Real.negInf, ~1.5], colUpper = rv [Real.posInf, Real.posInf],
                conLower = rv [], conUpper = rv [],
                evalObj = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                  in 100.0 * (y - x * x) * (y - x * x) + (1.0 - x) * (1.0 - x) end,
                evalGrad = NONE, evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
                linA = NONE, linLower = NONE, linUpper = NONE
              }
            in SOME (#objVal s, realVecToList (#x s), #primalRes s < 1.0e~6) end
        | "HS2_global" =>
            let
              val s = NagE04.e04uc nlpOpts {
                sense = OptLp.Minimize, n = 2, m = 0, x0 = rv [0.5, 2.0],
                colLower = rv [Real.negInf, 1.5], colUpper = rv [Real.posInf, Real.posInf],
                conLower = rv [], conUpper = rv [],
                evalObj = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                  in 100.0 * (y - x * x) * (y - x * x) + (1.0 - x) * (1.0 - x) end,
                evalGrad = NONE, evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
                linA = NONE, linLower = NONE, linUpper = NONE
              }
            in SOME (#objVal s, realVecToList (#x s), #primalRes s < 1.0e~6) end
        | "HS6" =>
            let
              val s = NagE04.e04uc nlpOpts {
                sense = OptLp.Minimize, n = 2, m = 1, x0 = rv [~1.2, 1.0],
                colLower = rv [Real.negInf, Real.negInf], colUpper = rv [Real.posInf, Real.posInf],
                conLower = rv [0.0], conUpper = rv [0.0],
                evalObj = fn v => let val x = RealVector.sub (v, 0) in (1.0 - x) * (1.0 - x) end,
                evalGrad = NONE,
                evalCon = SOME (fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                        in rv [10.0 * (y - x * x)] end),
                evalJac = NONE, evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
              }
            in SOME (#objVal s, realVecToList (#x s), #primalRes s < 1.0e~6) end
        | "HS7" =>
            let
              val s = NagE04.e04uc nlpOpts {
                sense = OptLp.Minimize, n = 2, m = 1, x0 = rv [2.0, 2.0],
                colLower = rv [Real.negInf, Real.negInf], colUpper = rv [Real.posInf, Real.posInf],
                conLower = rv [4.0], conUpper = rv [4.0],
                evalObj = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                  in Math.ln (1.0 + x * x) - y end,
                evalGrad = NONE,
                evalCon = SOME (fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                        in rv [(1.0 + x * x) * (1.0 + x * x) + y * y] end),
                evalJac = NONE, evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
              }
            in SOME (#objVal s, realVecToList (#x s), #primalRes s < 1.0e~6) end
        | "HS14" =>
            let
              val s = NagE04.e04uc nlpOpts {
                sense = OptLp.Minimize, n = 2, m = 2, x0 = rv [2.0, 2.0],
                colLower = rv [Real.negInf, Real.negInf], colUpper = rv [Real.posInf, Real.posInf],
                conLower = rv [~1.0, Real.negInf], conUpper = rv [~1.0, 1.0],
                evalObj = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                  in (x - 2.0) * (x - 2.0) + (y - 1.0) * (y - 1.0) end,
                evalGrad = NONE,
                evalCon = SOME (fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
                                        in rv [x - 2.0 * y, 0.25 * x * x + y * y] end),
                evalJac = NONE, evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
              }
            in SOME (#objVal s, realVecToList (#x s), #primalRes s < 1.0e~6) end
        | "HS21" =>
            let
              val s = NagE04.e04nf qpOpts {
                sense = OptLp.Minimize,
                h = spMat (2, 2, [(0, 0, 0.02), (1, 1, 2.0)]),
                c = rv [0.0, 0.0], objOffset = ~100.0,
                a = spMat (1, 2, [(0, 0, 10.0), (0, 1, ~1.0)]),
                rowLower = rv [10.0], rowUpper = rv [Real.posInf],
                colLower = rv [2.0, ~50.0], colUpper = rv [50.0, 50.0]
              }
            in SOME (#objVal s, realVecToList (#x s), #status s = OptLp.Optimal) end
        | "HS35" =>
            let
              val s = NagE04.e04nf qpOpts {
                sense = OptLp.Minimize,
                h = spMat (3, 3, [(0, 0, 4.0), (0, 1, 2.0), (1, 0, 2.0), (1, 1, 4.0),
                                  (0, 2, 2.0), (2, 0, 2.0), (2, 2, 2.0)]),
                c = rv [~8.0, ~6.0, ~4.0], objOffset = 9.0,
                a = spMat (1, 3, [(0, 0, 1.0), (0, 1, 1.0), (0, 2, 2.0)]),
                rowLower = rv [Real.negInf], rowUpper = rv [3.0],
                colLower = rv [0.0, 0.0, 0.0], colUpper = rv [Real.posInf, Real.posInf, Real.posInf]
              }
            in SOME (#objVal s, realVecToList (#x s), #status s = OptLp.Optimal) end
        | "HS71" =>
            let
              val s = NagE04.e04uc nlpOpts {
                sense = OptLp.Minimize, n = 4, m = 2, x0 = rv [1.0, 5.0, 5.0, 1.0],
                colLower = rv [1.0, 1.0, 1.0, 1.0], colUpper = rv [5.0, 5.0, 5.0, 5.0],
                conLower = rv [25.0, 40.0], conUpper = rv [Real.posInf, 40.0],
                evalObj = fn v =>
                  let
                    val x1 = RealVector.sub (v, 0) val x2 = RealVector.sub (v, 1)
                    val x3 = RealVector.sub (v, 2) val x4 = RealVector.sub (v, 3)
                  in x1 * x4 * (x1 + x2 + x3) + x3 end,
                evalGrad = NONE,
                evalCon = SOME (fn v =>
                  let
                    val x1 = RealVector.sub (v, 0) val x2 = RealVector.sub (v, 1)
                    val x3 = RealVector.sub (v, 2) val x4 = RealVector.sub (v, 3)
                  in rv [x1 * x2 * x3 * x4, x1*x1 + x2*x2 + x3*x3 + x4*x4] end),
                evalJac = NONE, evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
              }
            in SOME (#objVal s, realVecToList (#x s), #primalRes s < 1.0e~5) end
        | "LP_Blend2D" =>
            let
              val s = NagE04.e04mf lpOpts {
                sense = OptLp.Minimize, c = rv [~3.0, ~5.0], objOffset = 0.0,
                a = spMat (3, 2, [(0, 0, 1.0), (1, 1, 2.0), (2, 0, 3.0), (2, 1, 2.0)]),
                rowLower = rv [Real.negInf, Real.negInf, Real.negInf],
                rowUpper = rv [4.0, 12.0, 18.0],
                colLower = rv [0.0, 0.0], colUpper = rv [Real.posInf, Real.posInf]
              }
            in SOME (#objVal s, realVecToList (#x s), #status s = OptLp.Optimal) end
        | "LP_Diet3D" =>
            let
              val s = NagE04.e04mf lpOpts {
                sense = OptLp.Minimize, c = rv [2.0, 3.5, 4.0], objOffset = 0.0,
                a = spMat (2, 3, [(0, 0, 1.0), (0, 1, 2.0), (0, 2, 1.0),
                                  (1, 0, 1.0), (1, 1, 1.0), (1, 2, 3.0)]),
                rowLower = rv [10.0, 16.0], rowUpper = rv [Real.posInf, Real.posInf],
                colLower = rv [0.0, 0.0, 0.0], colUpper = rv [Real.posInf, Real.posInf, Real.posInf]
              }
            in SOME (#objVal s, realVecToList (#x s), #status s = OptLp.Optimal) end
        | "MILP_Knap5" =>
            let
              val s = NagH.h02bk milpOpts {
                sense = OptLp.Maximize, c = rv [10.0, 20.0, 30.0, 15.0, 25.0], objOffset = 0.0,
                a = spMat (1, 5, [(0, 0, 2.0), (0, 1, 4.0), (0, 2, 6.0), (0, 3, 5.0), (0, 4, 7.0)]),
                rowLower = rv [Real.negInf], rowUpper = rv [10.0],
                colLower = rv [0.0, 0.0, 0.0, 0.0, 0.0], colUpper = rv [1.0, 1.0, 1.0, 1.0, 1.0],
                varKinds = Vector.tabulate (5, fn _ => OptMilp.Binary)
              }
            in SOME (#bestObj s, realVecToList (#x s), #status s = OptLp.Optimal) end
        | "MILP_Mixed3" =>
            let
              val s = NagH.h02bk milpOpts {
                sense = OptLp.Minimize, c = rv [~5.0, ~4.0, ~3.0], objOffset = 0.0,
                a = spMat (2, 3, [(0, 0, 2.0), (0, 1, 3.0), (0, 2, 1.0),
                                  (1, 0, 4.0), (1, 1, 1.0), (1, 2, 2.0)]),
                rowLower = rv [Real.negInf, Real.negInf], rowUpper = rv [11.0, 12.0],
                colLower = rv [0.0, 0.0, 0.0], colUpper = rv [10.0, 10.0, 10.0],
                varKinds = Vector.fromList [OptMilp.Integer, OptMilp.Integer, OptMilp.Continuous]
              }
            in SOME (#bestObj s, realVecToList (#x s), #status s = OptLp.Optimal) end
        | _ => NONE

      (* Tier 5: Check all 18 rows of mgh_hs_opt.tsv *)
      val () =
        case readTsvRows "mgh_hs_opt.tsv" of
          NONE => recordCheck (c, "p7-opt-or/golden/load", false, "missing mgh_hs_opt.tsv")
        | SOME rows =>
            let
              val () = recordCheck (c, "p7-opt-or/golden/count",
                List.length rows = 18, "rows=" ^ Int.toString (List.length rows))
              fun checkRow cols =
                case cols of
                  [id, _, _, sObj, sXcsv, sObjTol, sXTol, src] =>
                    let
                      val expObj = parseRealOrZero sObj
                      val objTol = parseRealOrZero sObjTol
                      val xTol = parseRealOrZero sXTol
                      val expXOpt = parseRealListCsv sXcsv
                    in
                      case (solveBench id, expXOpt) of
                        (SOME (gotObj, gotX, okSt), SOME expX) =>
                          let
                            val okObj = approxRelTol (objTol, objTol, gotObj, expObj)
                            val okX = List.length gotX = List.length expX
                              andalso ListPair.all (fn (g, e) => approxRelTol (xTol, xTol, g, e)) (gotX, expX)
                          in
                            recordCheck (c, "p7-opt-or/golden/" ^ id,
                              okSt andalso okObj andalso okX,
                              "obj=" ^ realAscii gotObj ^ " exp=" ^ realAscii expObj ^ " (" ^ src ^ ")")
                          end
                      | _ => recordCheck (c, "p7-opt-or/golden/" ^ id, false, "unmapped or bad TSV")
                    end
                | _ => recordCheck (c, "p7-opt-or/golden/malformed", false, "bad TSV row")
            in
              List.app checkRow rows
            end

      (* Tier 4: NOMS handle + strong duality + binary snapshot roundtrip + e04ya + rev-comm + MCS + Transport + TSP *)
      val h0 = NagE04.e04ra 2
      val h1 = NagE04.e04re {coeffs = rv [~3.0, ~5.0], offset = 0.0} h0
      val h2 = NagE04.e04rh {lower = rv [0.0, 0.0], upper = rv [Real.posInf, Real.posInf]} h1
      val h3 = NagE04.e04rj [
        {name = "c1", coeffs = [(0, 1.0)], lower = Real.negInf, upper = 4.0},
        {name = "c2", coeffs = [(1, 2.0)], lower = Real.negInf, upper = 12.0},
        {name = "c3", coeffs = [(0, 3.0), (1, 2.0)], lower = Real.negInf, upper = 18.0}
      ] h2
      val solOrig = NagE04.e04mt h3
      val snap = NagE04.e04sb h3
      val hDec = NagE04.e04sbDecode OptLimits.default snap
      val solDec = NagE04.e04mt hDec
      val () = NagE04.e04rz h3
      val () = recordCheck (c, "p7-opt-or/self/noms-lp-duality-snapshot",
        #status solOrig = OptLp.Optimal andalso #dualityGap solOrig < 1.0e~7
        andalso approxRelTol (1.0e~9, 1.0e~9, #objVal solOrig, ~36.0)
        andalso approxRelTol (1.0e~12, 1.0e~12, #objVal solOrig, #objVal solDec),
        "obj=" ^ realAscii (#objVal solOrig) ^ " gap=" ^ realAscii (#dualityGap solOrig))

      val chkGood = NagE04.e04ya OptAutograd.defaultCheckOptions {
        f = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1) in x*x + 3.0*x*y + y*y*y end,
        grad = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1) in rv [2.0*x + 3.0*y, 3.0*x + 3.0*y*y] end,
        fComplex = NONE
      } (rv [1.5, ~0.7])
      val chkBad = NagE04.e04ya OptAutograd.defaultCheckOptions {
        f = fn v => let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1) in x*x + y*y end,
        grad = fn v => rv [2.0 * RealVector.sub (v, 0), 9.0 * RealVector.sub (v, 1)],
        fComplex = NONE
      } (rv [1.5, 2.0])
      fun driveRevOpt (st, act) =
        case act of
          NagE04.RevDone sol => sol
        | NagE04.RevEvalObjGrad v =>
            let
              val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
              val obj = (x - 2.0) * (x - 2.0) + 4.0 * (y + 1.0) * (y + 1.0)
              val g = rv [2.0 * (x - 2.0), 8.0 * (y + 1.0)]
            in driveRevOpt (NagE04.revStep (st, NagE04.RevObjGrad {obj = obj, grad = g})) end
      val revSol = driveRevOpt (NagE04.revInit {
        x0 = rv [0.0, 0.0], colLower = rv [~5.0, ~5.0], colUpper = rv [5.0, 5.0],
        tol = 1.0e~8, maxIter = 200
      })
      val () = recordCheck (c, "p7-opt-or/self/e04ya-and-rev-comm",
        #ok chkGood andalso not (#ok chkBad)
        andalso approxRelTol (1.0e~7, 1.0e~7, #objVal revSol, 0.0)
        andalso approxRelTol (1.0e~5, 1.0e~5, RealVector.sub (#x revSol, 0), 2.0),
        "e04ya good/bad & rev-comm")

      (* E05 MCS global optimization on 2D quadratic-sine bowl + H03 transport & TSP *)
      val mcsSol = NagE05.e05jb OptGlobal.defaultMcsOptions {
        sense = OptLp.Minimize, lower = rv [~3.0, ~3.0], upper = rv [3.0, 3.0],
        evalObj = fn v =>
          let val x = RealVector.sub (v, 0) - 0.7 val y = RealVector.sub (v, 1) + 0.4
          in x * x + y * y + 0.2 * (1.0 - Math.cos (2.0 * Math.pi * x)) end,
        evalCon = NONE, conLower = NONE, conUpper = NONE
      }
      val trRes = NagH.h03ab {
        supply = rv [20.0, 30.0], demand = rv [15.0, 25.0, 10.0],
        cost = matF64 (2, 3, [2.0, 3.0, 1.0, 5.0, 4.0, 8.0]),
        limits = NONE
      }
      (* Optimal transport: s0->d2(10*1=10), s0->d0(10*2=20), s1->d0(5*5=25), s1->d1(25*4=100) => 155 *)
      val tspDist = matF64 (5, 5, [
        0.0, 2.0, 9.0, 10.0, 7.0,
        1.0, 0.0, 6.0, 4.0, 3.0,
        15.0, 7.0, 0.0, 8.0, 3.0,
        6.0, 3.0, 12.0, 0.0, 11.0,
        9.0, 7.0, 5.0, 6.0, 0.0
      ])
      val tspRes = NagH.h03bb {dist = tspDist, method = SOME OptOr.TspExact, limits = NONE}
      val () = recordCheck (c, "p7-opt-or/self/e05jb-h03ab-h03bb",
        #objVal mcsSol < 1.0e~2
        andalso approxRelTol (1.0e~8, 1.0e~8, #totalCost trRes, 155.0)
        andalso approxRelTol (1.0e~8, 1.0e~8, #cost tspRes, 22.0),
        "mcs=" ^ realAscii (#objVal mcsSol) ^ " tr=" ^ realAscii (#totalCost trRes) ^ " tsp=" ^ realAscii (#cost tspRes))

      (* Tier 1: Batched Python scipy.optimize (linprog, milp, minimize, least_squares) *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p7-opt-or/py-scipy", #note (#python3 (#oracles c)))
        else
          let
            val pyLines = [
              "import numpy as np",
              "from scipy.optimize import linprog, milp, LinearConstraint, Bounds, minimize, least_squares",
              "r_lp = linprog([-3.0, -5.0], A_ub=[[1,0],[0,2],[3,2]], b_ub=[4,12,18], bounds=[(0,None),(0,None)], method='highs')",
              "print('LP_OBJ|' + repr(float(r_lp.fun)))",
              "r_milp = milp(c=[-5.0,-4.0,-3.0], integrality=[1,1,0], bounds=Bounds([0,0,0],[10,10,10]), constraints=LinearConstraint([[2,3,1],[4,1,2]], -np.inf, [11,12]))",
              "print('MILP_OBJ|' + repr(float(r_milp.fun)))",
              "r_beale = least_squares(lambda v: [1.5 - v[0]*(1-v[1]), 2.25 - v[0]*(1-v[1]**2), 2.625 - v[0]*(1-v[1]**3)], [1.0, 1.0], method='trf')",
              "print('BEALE_X|' + repr(float(r_beale.x[0])) + ',' + repr(float(r_beale.x[1])))",
              "r_hs71 = minimize(lambda x: x[0]*x[3]*(x[0]+x[1]+x[2])+x[2], [1,5,5,1], method='SLSQP', bounds=[(1,5)]*4, constraints=[{'type':'ineq','fun':lambda x: x[0]*x[1]*x[2]*x[3]-25.0},{'type':'eq','fun':lambda x: sum(v*v for v in x)-40.0}], options={'ftol':1e-12})",
              "print('HS71_OBJ|' + repr(float(r_hs71.fun)))"
            ]
            val (okRun, kvs, msg) = runPythonScript (c, "p7_opt_scipy", pyLines)
          in
            if not okRun then
              recordCheck (c, "p7-opt-or/py-exec", false, msg)
            else
              let
                fun chkR (lbl, got, key, tol) =
                  case Option.mapPartial ConfHarness.parseReal (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p7-opt-or/scipy/" ^ lbl,
                        approxRelTol (tol, tol, got, exp), "got=" ^ realAscii got ^ " exp=" ^ realAscii exp)
                  | NONE => recordCheck (c, "p7-opt-or/scipy/" ^ lbl, false, "missing " ^ key)
                val (milpGot, _, _) = Option.valOf (solveBench "MILP_Mixed3")
                val (hs71Got, _, _) = Option.valOf (solveBench "HS71")
              in
                chkR ("linprog-highs", #objVal solOrig, "LP_OBJ", 1.0e~8);
                chkR ("milp-highs", milpGot, "MILP_OBJ", 1.0e~6);
                chkR ("nlp-hs71", hs71Got, "HS71_OBJ", 1.0e~5)
              end
          end
    in
      ()
    end

  (* ---- Suite 14: p8-stats-r-nist (G01-G22, NIST StRD, Joe-Kuo Sobol) ---- *)

  fun suiteP8StatsRNist (c : ctx) : unit =
    let
      (* Precompute NIST StRD datasets via Rune *)
      val na1 = NagG01.g01aa (Vector.fromList [10000001.0, 10000002.0, 10000003.0])
      val na4 = NagG01.g01aa (Vector.fromList [
        10000000.1, 10000000.3, 10000000.1, 10000000.3, 10000000.1,
        10000000.3, 10000000.1, 10000000.3, 10000000.1, 10000000.3,
        10000000.2
      ])
      fun fitNist (ds : StatsDataset.nist_reg) =
        let
          val fit = NagG02.g02da {
            x = #x ds, y = #y ds, weights = NONE,
            featureNames = SOME (#featureNames ds),
            covType = Regression.CovClassical, alpha = 0.05
          }
        in (Tensor.toList (Regression.params fit), Regression.summary fit) end
      val (norB, norS) = fitNist (StatsDataset.nistNorris ())
      val (ponB, ponS) = fitNist (StatsDataset.nistPontius ())
      val (lonB, lonS) = fitNist (StatsDataset.nistLongley ())
      val (wamB, _) = fitNist (StatsDataset.nistWampler1 ())
      val (_, filS) = fitNist (StatsDataset.nistFilip ())

      val atmDs = StatsDataset.nistAtmWtAg ()
      val atmGroups = Vector.map (fn v => Vector.fromList (realVecToList v)) (#groups atmDs)
      val atmRes = HypothesisTest.anovaOneWay atmGroups
      (* Compute SSB & SSW from exact group means/residuals *)
      val (atmSSB, atmSSW) =
        let
          val gs = vecToList atmGroups
          val all = List.concat (List.map vecToList gs)
          val gMean = List.foldl op+ 0.0 all / Real.fromInt (List.length all)
          val ssb = List.foldl (fn (g, s) =>
            let val xs = vecToList g val m = List.foldl op+ 0.0 xs / Real.fromInt (List.length xs)
            in s + Real.fromInt (List.length xs) * (m - gMean) * (m - gMean) end) 0.0 gs
          val ssw = List.foldl (fn (g, s) =>
            let val xs = vecToList g val m = List.foldl op+ 0.0 xs / Real.fromInt (List.length xs)
            in s + List.foldl (fn (x, a) => a + (x - m) * (x - m)) 0.0 xs end) 0.0 gs
        in (ssb, ssw) end

      (* NIST StRD Misra1a exact 14-point nonlinear regression: y = b1 * (1 - exp(-b2 * x)) *)
      val misraX = [77.6, 114.9, 141.1, 190.8, 239.9, 289.0, 332.8, 378.4, 434.8, 477.3, 536.8, 593.1, 689.1, 760.0]
      val misraY = [10.07, 14.73, 17.94, 23.93, 29.61, 35.18, 40.02, 44.82, 50.76, 55.05, 61.01, 66.40, 75.47, 81.78]
      val misraSol = NagE04.e04gg OptNls.defaultOptions {
        n = 2, m = 14, x0 = rv [500.0, 0.0001],
        colLower = rv [0.0, 0.0], colUpper = rv [1.0e5, 1.0],
        evalRes = fn v =>
          let val b1 = RealVector.sub (v, 0) val b2 = RealVector.sub (v, 1)
          in rv (ListPair.map (fn (x, y) => b1 * (1.0 - Math.exp (~b2 * x)) - y) (misraX, misraY)) end,
        evalJac = NONE, evalJacSparse = NONE, jacPattern = NONE
      }

      (* Tier 5a: Verify all 28 rows of nist_strd.tsv *)
      val () =
        case readTsvRows "nist_strd.tsv" of
          NONE => recordCheck (c, "p8-stats-r-nist/golden/nist-load", false, "missing nist_strd.tsv")
        | SOME rows =>
            let
              val () = recordCheck (c, "p8-stats-r-nist/golden/nist-count",
                List.length rows = 28, "rows=" ^ Int.toString (List.length rows))
              fun evalNist (ds, metric) : real option =
                case (ds, metric) of
                  ("NumAcc1", "mean") => SOME (#mean na1)
                | ("NumAcc1", "sd") => SOME (#sd na1)
                | ("NumAcc4_shift", "mean") => SOME (#mean na4)
                | ("NumAcc4_shift", "sd") => SOME (#sd na4)
                | ("Norris", "beta0") => SOME (List.nth (norB, 0))
                | ("Norris", "beta1") => SOME (List.nth (norB, 1))
                | ("Norris", "residualSd") => SOME (#sigma norS)
                | ("Norris", "rSquared") => SOME (#rSquared norS)
                | ("Pontius", "beta0") => SOME (List.nth (ponB, 0))
                | ("Pontius", "beta1") => SOME (List.nth (ponB, 1))
                | ("Pontius", "beta2") => SOME (List.nth (ponB, 2))
                | ("Pontius", "rSquared") => SOME (#rSquared ponS)
                | ("Longley", "beta0") => SOME (List.nth (lonB, 0))
                | ("Longley", "beta1") => SOME (List.nth (lonB, 1))
                | ("Longley", "beta2") => SOME (List.nth (lonB, 2))
                | ("Longley", "beta6") => SOME (List.nth (lonB, 6))
                | ("Longley", "residualSd") => SOME (#sigma lonS)
                | ("Longley", "rSquared") => SOME (#rSquared lonS)
                | ("Wampler1", "beta0") => SOME (List.nth (wamB, 0))
                | ("Wampler1", "beta5") => SOME (List.nth (wamB, 5))
                | ("Filip", "residualSd") => SOME (#sigma filS)
                | ("Filip", "rSquared") => SOME (#rSquared filS)
                | ("AtmWtAg", "fStat") => SOME (#statistic atmRes)
                | ("AtmWtAg", "betweenSS") => SOME atmSSB
                | ("AtmWtAg", "withinSS") => SOME atmSSW
                | ("Misra1a", "b1") => SOME (RealVector.sub (#x misraSol, 0))
                | ("Misra1a", "b2") => SOME (RealVector.sub (#x misraSol, 1))
                | ("Misra1a", "rss") => SOME (2.0 * #cost misraSol)
                | _ => NONE
              fun checkRow cols =
                case cols of
                  [ds, _, metric, sExp, sRtol, sAtol, note] =>
                    let
                      val exp = parseRealOrZero sExp
                      val rtol = parseRealOrZero sRtol
                      val atol = parseRealOrZero sAtol
                    in
                      case evalNist (ds, metric) of
                        SOME got =>
                          recordCheck (c, "p8-stats-r-nist/nist/" ^ ds ^ "." ^ metric,
                            approxRelTol (rtol, atol, got, exp),
                            "got=" ^ realAscii got ^ " exp=" ^ realAscii exp ^ " (" ^ note ^ ")")
                      | NONE =>
                          recordCheck (c, "p8-stats-r-nist/nist/" ^ ds ^ "." ^ metric, false, "unmapped metric")
                    end
                | _ => recordCheck (c, "p8-stats-r-nist/nist/malformed", false, "bad TSV row")
            in
              List.app checkRow rows
            end

      (* Tier 5b: Verify all 9 rows of joe_kuo_sobol.tsv bit-exact hex64 (dim 128) *)
      val () =
        case readTsvRows "joe_kuo_sobol.tsv" of
          NONE => recordCheck (c, "p8-stats-r-nist/golden/sobol-load", false, "missing joe_kuo_sobol.tsv")
        | SOME rows =>
            let
              val () = recordCheck (c, "p8-stats-r-nist/golden/sobol-count",
                List.length rows = 9, "rows=" ^ Int.toString (List.length rows))
              fun checkRow cols =
                case cols of
                  [sIdx, sDim, sDimsCsv, sHexCsv] =>
                    let
                      val idx = parseIntOrZero sIdx
                      val dim = parseIntOrZero sDim
                      val dimsOpt = parseIntListCsv sDimsCsv
                      val hexes = splitCsvNonEmpty sHexCsv
                      val st = Qmc.init {
                        sequence = Qmc.Sobol, dim = dim,
                        scrambling = Qmc.Unscrambled, skip = idx
                      }
                      val (pt, _) = Qmc.next st
                    in
                      case dimsOpt of
                        SOME dims =>
                          let
                            val ok = List.length dims = List.length hexes
                              andalso ListPair.all (fn (d, h) => realToHex64 (RealVector.sub (pt, d)) = h) (dims, hexes)
                          in
                            recordCheck (c, "p8-stats-r-nist/sobol/dim" ^ sDim ^ "-idx" ^ sIdx,
                              ok, "bit-exact IEEE-754 hex64 across " ^ Int.toString (List.length dims) ^ " dims")
                          end
                      | NONE => recordCheck (c, "p8-stats-r-nist/sobol/idx" ^ sIdx, false, "bad dims")
                    end
                | _ => recordCheck (c, "p8-stats-r-nist/sobol/malformed", false, "bad TSV row")
            in
              List.app checkRow rows
            end

      (* Tier 4: NCM PSD/unit-diag (g02aa), PELT exact DP equivalence (g13na), G22 formula, G04 DoE, G11 IPF *)
      val badCorr = matF64 (3, 3, [1.0, 0.9, 0.9, 0.9, 1.0, ~0.9, 0.9, ~0.9, 1.0])
      val ncm = NagG02.g02aa {limits = StatsLimits.default, matrix = badCorr, tol = 1.0e~10, maxIter = 200}
      val ncmEigs = #values (NagF02.f02fa {uplo = Lapack.Lower} (#matrix ncm))
      val ncmMinEig = List.foldl Real.min Real.posInf (Tensor.toList ncmEigs)
      val ncmDiagOk = List.all (fn i => Real.abs (Tensor.get (#matrix ncm, [i, i]) - 1.0) < 1.0e~9) [0, 1, 2]
      val () = recordCheck (c, "p8-stats-r-nist/self/g02aa-ncm-psd-unitdiag",
        #converged ncm andalso ncmDiagOk andalso ncmMinEig >= ~1.0e~9,
        "minEig=" ^ realAscii ncmMinEig ^ " frobErr=" ^ realAscii (#frobError ncm))

      val cpSeries = rv (
        List.tabulate (15, fn i => 0.1 * Math.sin (Real.fromInt i))
        @ List.tabulate (15, fn i => 5.0 + 0.1 * Math.cos (Real.fromInt i))
        @ List.tabulate (15, fn i => 1.5 + 0.1 * Math.sin (Real.fromInt i)))
      val cpCfg = {
        limits = StatsLimits.default, cost = Changepoint.NormalMean (SOME 0.1),
        penalty = Changepoint.Bic, minSegLen = 3
      }
      val peltRes = NagG13.g13na cpCfg cpSeries
      val optPartRes = Changepoint.optimalPartitioning cpCfg cpSeries
      val () = recordCheck (c, "p8-stats-r-nist/self/g13na-pelt-exact-dp",
        vecToList (#changepoints peltRes) = vecToList (#changepoints optPartRes)
        andalso approxRelTol (1.0e~11, 1.0e~11, #totalCost peltRes, #totalCost optPartRes)
        andalso Vector.length (#changepoints peltRes) = 2,
        "cps=" ^ String.concatWith "," (List.map Int.toString (vecToList (#changepoints peltRes))))

      val fh0 = NagG22.g22ya {
        limits = StatsLimits.default,
        vars = Vector.fromList [
          {name = "y", kind = StatsFormula.VarNumeric},
          {name = "x", kind = StatsFormula.VarNumeric},
          {name = "grp", kind = StatsFormula.VarFactor {levels = 3, contrast = StatsFormula.ContrastSum}}
        ],
        formula = "y ~ x + grp + x:grp"
      }
      val dm = NagG22.g22za fh0 {
        numeric = [("y", vecF64 [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]),
                   ("x", vecF64 [0.0, 1.0, 0.0, 1.0, 0.0, 1.0])],
        categorical = [("grp", Vector.fromList [0, 0, 1, 1, 2, 2])]
      }
      val lsMat = NagG04.g04ea {n = 4, seed = 0w123}
      val latAnova = NagG04.g04bb {
        y = Vector.fromList [10.0, 14.0, 18.0, 12.0, 16.0, 11.0, 17.0, 12.0, 15.0],
        row = Vector.fromList [0, 0, 0, 1, 1, 1, 2, 2, 2],
        col = Vector.fromList [0, 1, 2, 0, 1, 2, 0, 1, 2],
        treatment = Vector.fromList [0, 1, 2, 1, 2, 0, 2, 0, 1]
      }
      val ipfTbl = NagG11.g11ba {
        dims = Vector.fromList [2, 2],
        observations = Tensor.fromList TensorDtype.i64 ([10, 2],
          List.map Int64.fromInt [0,0, 0,0, 0,0, 0,1, 0,1, 1,0, 1,1, 1,1, 1,1, 1,1])
      }
      val ipfRes = NagG11.g11ca {
        limits = StatsLimits.default, table = ipfTbl, margins = [[0], [1]], maxIter = 100, tol = 1.0e~10
      }
      val () = recordCheck (c, "p8-stats-r-nist/self/g22-g04-g11",
        Tensor.shape (#x dm) = [6, 6]
        andalso Tensor.shape lsMat = [4, 4]
        andalso #residualDf latAnova = 2
        andalso #converged ipfRes andalso #maxMarginDiff ipfRes < 1.0e~9,
        "G22 design [6,6], G04 Latin, G11 IPF marginDiff=" ^ realAscii (#maxMarginDiff ipfRes))

      (* Tier 2: Batched R 4.3+ (stats, MASS, survival, cluster) differential oracle *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#rscript (#oracles c))) then
          recordSkippedOracle (c, "p8-stats-r-nist/r-stats", #note (#rscript (#oracles c)))
        else
          let
            val g01Cdfs = [
              NagG01.g01ea 1.25,
              NagG01.g01eb (1.75, 10.0),
              NagG01.g01ec (8.5, 5.0),
              NagG01.g01ed (2.8, 4.0, 12.0),
              NagG01.g01em {q = 3.5, nGroups = 4, df = 15.0}
            ]
            val g01Quants = [
              NagG01.g01fa 0.9,
              NagG01.g01fb (0.95, 10.0),
              NagG01.g01fc (0.9, 5.0),
              NagG01.g01fd (0.95, 4.0, 12.0),
              NagG01.g01fm {p = 0.95, nGroups = 4, df = 15.0}
            ]
            val pcaData = matF64 (6, 3, [
              1.0, 2.0, 0.5,
              2.1, 3.8, 1.2,
              3.0, 6.2, 1.8,
              4.2, 8.1, 2.1,
              5.1, 9.9, 2.9,
              6.0, 12.1, 3.4
            ])
            val pcaFit = NagG03.g03aa {limits = StatsLimits.default, data = pcaData, nComponents = NONE, standardize = false}
            val pcaSdev = List.map (fn v => Math.sqrt v) (Tensor.toList (#explainedVariance pcaFit))
            val dMat = matF64 (4, 4, [
              0.0, 1.2, 3.5, 4.8,
              1.2, 0.0, 2.9, 4.1,
              3.5, 2.9, 0.0, 1.5,
              4.8, 4.1, 1.5, 0.0
            ])
            val hcFit = NagG03.g03ec {limits = StatsLimits.default, distMatrix = dMat, linkage = StatsMultivar.Complete}
            val wxSamp = Vector.fromList [1.2, ~0.4, 2.5, 0.8, 3.1, ~0.1, 1.9, 2.2]
            val wxRes = NagG08.g08ag {mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = false} wxSamp
            val mwA = Vector.fromList [1.1, 2.3, 3.5, 4.2, 5.0]
            val mwB = Vector.fromList [2.8, 4.9, 6.1, 7.3, 8.2]
            val mwRes = NagG08.g08ah {confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = false} (mwA, mwB)
            val kwRes = NagG08.g08cg (Vector.fromList [
              Vector.fromList [1.0, 2.5, 3.2, 4.1],
              Vector.fromList [5.0, 6.2, 7.1, 8.0],
              Vector.fromList [2.0, 4.5, 6.8, 9.2]
            ])
            val isoY = rv [3.0, 1.0, 2.0, 5.0, 4.0, 7.0, 6.0]
            val isoRes = NagG10.g10za {
              x = rv [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0], y = isoY, weights = NONE, increasing = true
            }
            val hubData = Vector.fromList [1.0, 1.2, 1.4, 1.5, 1.6, 1.8, 2.0, 15.0]
            val hubRes = NagG07.g07db {k = 1.5, maxIter = 100, tol = 1.0e~10} hubData

            val kmTime = vecF64 [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
            val kmEv = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [1, 0, 1, 1, 0, 1, 0, 1])
            val kmFit = NagG12.g12ac {time = kmTime, event = kmEv, entry = NONE, weights = NONE, confLevel = 0.95}
            val coxX = matF64 (8, 1, [0.0, 0.0, 1.0, 1.0, 0.0, 1.0, 0.0, 1.0])
            val coxFit = NagG12.g12ba {
              time = kmTime, event = kmEv, x = coxX,
              startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE,
              robust = false, tieMethod = Survival.TieEfron, ridge = 0.0,
              featureNames = NONE, alpha = 0.05, maxIter = 50, tol = 1.0e~10
            }
            val coxBeta = Tensor.get (Survival.coxParams coxFit, [0])

            val hasMass = #hasRMass (#oracles c)
            val hasSurv = #hasRSurvival (#oracles c)
            val rLines = [
              "cdfs <- c(pnorm(1.25), pt(1.75, 10), pchisq(8.5, 5), pf(2.8, 4, 12), ptukey(3.5, 4, 15))",
              "qs <- c(qnorm(0.9), qt(0.95, 10), qchisq(0.9, 5), qf(0.95, 4, 12), qtukey(0.95, 4, 15))",
              "cat('R_CDF|', paste(sprintf('%.15g', cdfs), collapse=','), '\\n', sep='')",
              "cat('R_Q|', paste(sprintf('%.15g', qs), collapse=','), '\\n', sep='')",
              "X <- matrix(c(1.0,2.0,0.5, 2.1,3.8,1.2, 3.0,6.2,1.8, 4.2,8.1,2.1, 5.1,9.9,2.9, 6.0,12.1,3.4), nrow=6, byrow=TRUE)",
              "pc <- prcomp(X, center=TRUE, scale.=FALSE)",
              "cat('R_PCA|', paste(sprintf('%.15g', pc$sdev), collapse=','), '\\n', sep='')",
              "D <- as.dist(matrix(c(0,1.2,3.5,4.8, 1.2,0,2.9,4.1, 3.5,2.9,0,1.5, 4.8,4.1,1.5,0), nrow=4))",
              "hc <- hclust(D, method='complete')",
              "cat('R_HC|', paste(sprintf('%.15g', hc$height), collapse=','), '\\n', sep='')",
              "wx <- wilcox.test(c(1.2,-0.4,2.5,0.8,3.1,-0.1,1.9,2.2), exact=TRUE, correct=FALSE)",
              "mw <- wilcox.test(c(1.1,2.3,3.5,4.2,5.0), c(2.8,4.9,6.1,7.3,8.2), exact=TRUE, correct=FALSE)",
              "kw <- kruskal.test(list(c(1.0,2.5,3.2,4.1), c(5.0,6.2,7.1,8.0), c(2.0,4.5,6.8,9.2)))",
              "cat('R_NP|', sprintf('%.15g,%.15g,%.15g', wx$p.value, mw$p.value, kw$p.value), '\\n', sep='')",
              "iso <- isoreg(c(1,2,3,4,5,6,7), c(3,1,2,5,4,7,6))",
              "cat('R_ISO|', paste(sprintf('%.15g', iso$yf), collapse=','), '\\n', sep='')"
            ] @ (if hasMass then [
              "suppressPackageStartupMessages(library(MASS))",
              "hb <- hubers(c(1.0, 1.2, 1.4, 1.5, 1.6, 1.8, 2.0, 15.0), k=1.5)",
              "cat('R_HUBER|', sprintf('%.15g,%.15g', hb$mu, hb$s), '\\n', sep='')"
            ] else []) @ (if hasSurv then [
              "suppressPackageStartupMessages(library(survival))",
              "tm <- c(1,2,3,4,5,6,7,8); ev <- c(1,0,1,1,0,1,0,1); gx <- c(0,0,1,1,0,1,0,1)",
              "km <- survfit(Surv(tm, ev) ~ 1)",
              "cat('R_KM|', paste(sprintf('%.15g', km$surv), collapse=','), '\\n', sep='')",
              "cx <- coxph(Surv(tm, ev) ~ gx, ties='efron')",
              "cat('R_COX|', sprintf('%.15g', coef(cx)[1]), '\\n', sep='')"
            ] else [])
            val (okRun, kvs, msg) = runRScript (c, "p8_stats_r", rLines)
          in
            if not okRun then
              recordCheck (c, "p8-stats-r-nist/r-exec", false, msg)
            else
              let
                fun chkL (lbl, got, key, tol) =
                  case Option.mapPartial parseRealListCsv (findKv (kvs, key)) of
                    SOME exp =>
                      recordCheck (c, "p8-stats-r-nist/r/" ^ lbl,
                        List.length got = List.length exp
                        andalso ListPair.all (fn (a, b) => approxRelTol (tol, tol, a, b)) (got, exp),
                        "vs R " ^ key)
                  | NONE => recordCheck (c, "p8-stats-r-nist/r/" ^ lbl, false, "missing " ^ key)
              in
                chkL ("g01-cdfs-ptukey", g01Cdfs, "R_CDF", 1.0e~6);
                chkL ("g01-quantiles-qtukey", g01Quants, "R_Q", 1.0e~5);
                chkL ("g03aa-pca-sdev", pcaSdev, "R_PCA", 1.0e~10);
                chkL ("g03ec-hclust-complete", realVecToList (#heights hcFit), "R_HC", 1.0e~12);
                chkL ("g08-wilcox-mwu-kw", [#pValue wxRes, #pValue mwRes, #pValue kwRes], "R_NP", 1.0e~8);
                chkL ("g10za-isoreg", realVecToList (#yFitted isoRes), "R_ISO", 1.0e~12);
                if hasMass then
                  chkL ("g07db-mass-hubers", [#location hubRes, #scale hubRes], "R_HUBER", 1.0e~4)
                else
                  recordSkippedOracle (c, "p8-stats-r-nist/r-mass", "R MASS not installed");
                if hasSurv then
                  (chkL ("g12ac-kaplan-meier", Tensor.toList (#survival kmFit), "R_KM", 1.0e~10);
                   case Option.mapPartial ConfHarness.parseReal (findKv (kvs, "R_COX")) of
                     SOME exp =>
                       recordCheck (c, "p8-stats-r-nist/r/g12ba-coxph",
                         approxRelTol (1.0e~6, 1.0e~6, coxBeta, exp),
                         "got=" ^ realAscii coxBeta ^ " exp=" ^ realAscii exp)
                   | NONE => recordCheck (c, "p8-stats-r-nist/r/g12ba-coxph", false, "missing R_COX"))
                else
                  recordSkippedOracle (c, "p8-stats-r-nist/r-survival", "R survival not installed")
              end
          end

      (* Tier 1: Batched Python scipy.stats (multivariate_normal.cdf) & sklearn.linear_model.Ridge *)
      val () =
        if not (#oracleEnabled c) then ()
        else if not (#available (#python3 (#oracles c))) then
          recordSkippedOracle (c, "p8-stats-r-nist/py-scipy-sk", #note (#python3 (#oracles c)))
        else
          let
            val bvnGot = NagG01.g01ha {x = 0.7, y = ~0.3, rho = 0.6}
            val ridgeX = matF64 (6, 2, [1.0, 2.0, 2.0, 1.0, 3.0, 4.0, 4.0, 3.0, 5.0, 6.0, 6.0, 5.0])
            val ridgeY = vecF64 [2.5, 3.1, 6.2, 6.8, 9.9, 10.4]
            val ridgeFit = NagG02.g02ka {
              limits = StatsLimits.default, x = ridgeX, y = ridgeY, lambda = 1.5, fitIntercept = true
            }
            val useSk = #hasSklearn (#oracles c)
            val pyLines = [
              "import numpy as np",
              "from scipy.stats import multivariate_normal",
              "bvn = multivariate_normal.cdf([0.7, -0.3], mean=[0.0, 0.0], cov=[[1.0, 0.6], [0.6, 1.0]])",
              "print('BVN|' + repr(float(bvn)))"
            ] @ (if useSk then [
              "from sklearn.linear_model import Ridge",
              "X = np.array([[1,2],[2,1],[3,4],[4,3],[5,6],[6,5]], dtype=float)",
              "y = np.array([2.5, 3.1, 6.2, 6.8, 9.9, 10.4])",
              "m = Ridge(alpha=1.5, fit_intercept=True).fit(X, y)",
              "print('RIDGE|' + ','.join(repr(float(v)) for v in list(m.coef_) + [m.intercept_]))"
            ] else [])
            val (okRun, kvs, msg) = runPythonScript (c, "p8_stats_py", pyLines)
          in
            if not okRun then
              recordCheck (c, "p8-stats-r-nist/py-exec", false, msg)
            else
              (case Option.mapPartial ConfHarness.parseReal (findKv (kvs, "BVN")) of
                 SOME exp =>
                   recordCheck (c, "p8-stats-r-nist/scipy/g01ha-bvn",
                     approxRelTol (1.0e~10, 1.0e~10, bvnGot, exp),
                     "got=" ^ realAscii bvnGot ^ " exp=" ^ realAscii exp)
               | NONE => recordCheck (c, "p8-stats-r-nist/scipy/g01ha-bvn", false, "missing BVN");
               if useSk then
                 case Option.mapPartial parseRealListCsv (findKv (kvs, "RIDGE")) of
                   SOME exp =>
                     let val got = Tensor.toList (#coef ridgeFit) @ [#intercept ridgeFit]
                     in
                       recordCheck (c, "p8-stats-r-nist/sklearn/g02ka-ridge",
                         List.length got = List.length exp
                         andalso ListPair.all (fn (a, b) => approxRelTol (1.0e~9, 1.0e~9, a, b)) (got, exp),
                         "vs sklearn.linear_model.Ridge")
                     end
                 | NONE => recordCheck (c, "p8-stats-r-nist/sklearn/g02ka-ridge", false, "missing RIDGE")
               else
                 recordSkippedOracle (c, "p8-stats-r-nist/sklearn", "scikit-learn not installed"))
          end
    in
      ()
    end

  (* ---- Suite 15: p9-finance-s30 (S30 Option Pricing & Implied Vol) ---- *)

  fun suiteP9FinanceS30 (c : ctx) : unit =
    let
      fun evalHaugRow (id : string) : (real * real list) option =
        case id of
          "BSM_ATM_Call" =>
            let val g = NagS30.s30ab {kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0}
            in SOME (#price g, [#delta g, #gamma g, #vega g, #theta g, #rho g]) end
        | "BSM_ATM_Put" =>
            let val g = NagS30.s30ab {kind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0}
            in SOME (#price g, [#delta g, #gamma g, #vega g, #theta g, #rho g]) end
        | "BSM_Haug_60_65_Call" =>
            let val g = NagS30.s30ab {kind = Instrument.Call, spot = 60.0, strike = 65.0, rate = 0.08, divYield = 0.0, vol = 0.30, expiry = 0.25}
            in SOME (#price g, [#delta g, #gamma g, #vega g, #theta g, #rho g]) end
        | "BSM_Div_Put" =>
            let val g = NagS30.s30ab {kind = Instrument.Put, spot = 100.0, strike = 95.0, rate = 0.10, divYield = 0.05, vol = 0.20, expiry = 0.5}
            in SOME (#price g, [#delta g, #gamma g, #vega g, #theta g, #rho g]) end
        | "AsianGeom_Haug_Put" =>
            SOME (NagS30.s30sa {kind = Instrument.Put, spot = 80.0, strike = 85.0, rate = 0.05, divYield = ~0.03, vol = 0.20, expiry = 0.25}, [])
        | "AsianGeom_ATM_Call" =>
            SOME (NagS30.s30sa {kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.20, expiry = 1.0}, [])
        | "AsianArith_Levy_Call" =>
            SOME (NagS30.nag_opt_asian_arith_price {kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0}, [])
        | "Lookback_Fl_Call" =>
            SOME (NagS30.s30ba {kind = Instrument.Call, spot = 120.0, extremum = 100.0, rate = 0.10, divYield = 0.06, vol = 0.30, expiry = 0.5}, [])
        | "Lookback_Fx_Call" =>
            SOME (NagS30.s30bc {kind = Instrument.Call, spot = 100.0, strike = 95.0, extremum = 100.0, rate = 0.10, divYield = 0.0, vol = 0.25, expiry = 0.5}, [])
        | "Digital_Cash_Put" =>
            SOME (NagS30.s30ca {kind = Instrument.Put, payout = 10.0, spot = 100.0, strike = 80.0, rate = 0.06, divYield = 0.06, vol = 0.35, expiry = 0.75}, [])
        | "Digital_Asset_Put" =>
            SOME (NagS30.s30cc {kind = Instrument.Put, spot = 70.0, strike = 65.0, rate = 0.07, divYield = 0.05, vol = 0.27, expiry = 0.5}, [])
        | "DoubleBarrier_DKO_Call" =>
            SOME (NagS30.nag_opt_double_barrier_price {
              kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
              spot = 100.0, strike = 100.0, lowerBarrier = 50.0, upperBarrier = 150.0,
              rebate = 0.0, monitoringSteps = NONE, rate = 0.10, divYield = 0.0, vol = 0.35, expiry = 0.25
            }, [])
        | "Gap_Haug_Call" =>
            SOME (NagS30.nag_opt_gap_price {
              kind = Instrument.Call, spot = 50.0, payoffStrike = 57.0, triggerStrike = 50.0,
              rate = 0.09, divYield = 0.0, vol = 0.20, expiry = 0.5
            }, [])
        | "Supershare_Haug" =>
            SOME (NagS30.nag_opt_supershare_price {
              spot = 100.0, lowerStrike = 90.0, upperStrike = 110.0,
              rate = 0.10, divYield = 0.10, vol = 0.20, expiry = 0.25
            }, [])
        | "Chooser_Simple_Haug" =>
            SOME (NagS30.nag_opt_chooser_price {
              chooserKind = OptionPricing.SimpleChooser {strike = 50.0, expiry = 0.5},
              spot = 50.0, choiceTime = 0.25, rate = 0.08, divYield = 0.0, vol = 0.25
            }, [])
        | "Compound_CoC_Haug" =>
            SOME (NagS30.nag_opt_compound_price {
              compoundKind = OptionPricing.CallOnCall, spot = 500.0, strike1 = 50.0, strike2 = 520.0,
              expiry1 = 0.25, expiry2 = 0.5, rate = 0.08, divYield = 0.03, vol = 0.35
            }, [])
        | "ForwardStart_Haug" =>
            SOME (NagS30.nag_opt_forward_start_price {
              kind = Instrument.Call, spot = 60.0, strikeRatio = 1.1, startTime = 0.25,
              expiry = 1.0, rate = 0.08, divYield = 0.04, vol = 0.30
            }, [])
        | "Exchange_Margrabe" =>
            SOME (#price (NagS30.nag_opt_exchange_greeks {
              spot1 = 130.0, spot2 = 100.0, quantity1 = 1.0, quantity2 = 1.0,
              divYield1 = 0.0, divYield2 = 0.0, vol1 = 0.20, vol2 = 0.20, corr = 0.5, expiry = 0.5
            }), [])
        | "Spread_Kirk" =>
            SOME (NagS30.nag_opt_spread_price {
              kind = Instrument.Call, method = OptionPricing.Kirk,
              spot1 = 110.0, spot2 = 100.0, strike = 15.0, rate = 0.05,
              divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
            }, [])
        | "Quanto_Haug" =>
            SOME (NagS30.nag_opt_quanto_price {
              kind = Instrument.Call, spot = 100.0, strike = 105.0, fixedFxRate = 1.5,
              domRate = 0.08, forRate = 0.05, forDivYield = 0.04,
              assetVol = 0.20, fxVol = 0.10, fxCorr = 0.30, expiry = 0.5
            }, [])
        | "Heston_Albrecher_ATM" =>
            SOME (NagS30.s30na {
              kind = Instrument.Call, spot = 100.0, strike = 100.0,
              rate = 0.05, divYield = 0.0, expiry = 1.0,
              params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
            }, [])
        | "Heston_OTM_Call" =>
            SOME (NagS30.s30na {
              kind = Instrument.Call, spot = 100.0, strike = 120.0,
              rate = 0.05, divYield = 0.0, expiry = 1.0,
              params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
            }, [])
        | _ => NONE

      (* Tier 5: Check all 22 rows of haug_s30_options.tsv *)
      val () =
        case readTsvRows "haug_s30_options.tsv" of
          NONE => recordCheck (c, "p9-finance-s30/golden/load", false, "missing haug_s30_options.tsv")
        | SOME rows =>
            let
              val () = recordCheck (c, "p9-finance-s30/golden/count",
                List.length rows = 22, "rows=" ^ Int.toString (List.length rows))
              fun checkRow cols =
                case cols of
                  [id, _, _, sPx, sExtra, sTol, src] =>
                    let
                      val expPx = parseRealOrZero sPx
                      val tol = parseRealOrZero sTol
                    in
                      case evalHaugRow id of
                        SOME (gotPx, gotGreeks) =>
                          let
                            val okPx = Real.abs (gotPx - expPx) <= tol
                            val okG =
                              if List.null gotGreeks then true
                              else
                                case parseRealListCsv sExtra of
                                  SOME expG =>
                                    List.length gotGreeks = List.length expG
                                    andalso ListPair.all (fn (a, b) => Real.abs (a - b) <= Real.max (tol, 1.0e~8)) (gotGreeks, expG)
                                | NONE => false
                          in
                            recordCheck (c, "p9-finance-s30/haug/" ^ id,
                              okPx andalso okG,
                              "got=" ^ realAscii gotPx ^ " exp=" ^ realAscii expPx ^ " (" ^ src ^ ")")
                          end
                      | NONE => recordCheck (c, "p9-finance-s30/haug/" ^ id, false, "unmapped Haug row")
                    end
                | _ => recordCheck (c, "p9-finance-s30/haug/malformed", false, "bad TSV row")
            in
              List.app checkRow rows
            end

      (* Tier 4: Put-call parities, Barrier In+Out=Vanilla, American vs Tree, PDE vs Analytic, Jaeckel IV < 1e-12 *)
      val s0 = 100.0 and k0 = 105.0 and r0 = 0.05 and q0 = 0.02 and v0 = 0.25 and t0 = 1.0
      val parityRhs = s0 * Math.exp (~q0 * t0) - k0 * Math.exp (~r0 * t0)
      val bsmPcp =
        NagS30.s30aa {kind = Instrument.Call, spot = s0, strike = k0, rate = r0, divYield = q0, vol = v0, expiry = t0}
        - NagS30.s30aa {kind = Instrument.Put, spot = s0, strike = k0, rate = r0, divYield = q0, vol = v0, expiry = t0}
      val mjp = {vol = 0.18, lambda = 0.6, jumpMean = ~0.08, jumpVol = 0.15}
      val mjPcp =
        NagS30.s30ja {kind = Instrument.Call, spot = s0, strike = k0, rate = r0, divYield = q0, expiry = t0, params = mjp}
        - NagS30.s30ja {kind = Instrument.Put, spot = s0, strike = k0, rate = r0, divYield = q0, expiry = t0, params = mjp}
      val hp : NagS30.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      val hesPcp =
        NagS30.s30na {kind = Instrument.Call, spot = s0, strike = k0, rate = r0, divYield = q0, expiry = t0, params = hp}
        - NagS30.s30na {kind = Instrument.Put, spot = s0, strike = k0, rate = r0, divYield = q0, expiry = t0, params = hp}
      val () = recordCheck (c, "p9-finance-s30/self/put-call-parity-bsm-merton-heston",
        Real.abs (bsmPcp - parityRhs) < 1.0e~11
        andalso Real.abs (mjPcp - parityRhs) < 1.0e~10
        andalso Real.abs (hesPcp - parityRhs) < 1.0e~9,
        "BSM/Merton/Heston put-call parity")

      val vanC = NagS30.s30aa {kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0}
      val barDo = NagS30.s30fa {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strike = 100.0, barrierLevel = 88.0, rebate = 0.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val barDi = NagS30.s30fa {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndIn,
        spot = 100.0, strike = 100.0, barrierLevel = 88.0, rebate = 0.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val () = recordCheck (c, "p9-finance-s30/self/barrier-in-out-parity",
        Real.abs (barDo + barDi - vanC) < 1.0e~11,
        "DO+DI-Van=" ^ realAscii (barDo + barDi - vanC))

      val amPutSpec = {kind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0}
      val euPut = NagS30.s30aa amPutSpec
      val amBs = NagS30.s30qc amPutSpec
      val amBaw = NagS30.nag_opt_amer_baw_price amPutSpec
      val amTree = #price (NagS30.nag_opt_amer_tree {
        kind = Instrument.Put, method = OptionPricing.LeisenReimer, steps = 101, richardson = true,
        spot = 100.0, strike = 100.0, rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0
      })
      val curRes = NagS30.nag_opt_asian_arith_curran {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0
      }
      val () = recordCheck (c, "p9-finance-s30/self/american-tree-and-curran-bounds",
        amBs > euPut andalso Real.abs (amBs - amTree) < 0.05
        andalso Real.abs (amBaw - amTree) < 0.05
        andalso #lowerBound curRes <= #price curRes andalso #price curRes <= #upperBound curRes,
        "BS2002=" ^ realAscii amBs ^ " Tree=" ^ realAscii amTree)

      (* Jaeckel Black-76 & Bachelier Normal IV roundtrip < 1e-12 across moneyness *)
      val ivPairs = [(80.0, 0.20), (100.0, 0.25), (125.0, 0.35), (65.0, 0.60), (150.0, 0.50)]
      val blackIvOk = List.all (fn (k, vol) =>
        let
          val df = Math.exp (~0.05)
          val px = NagS30.s30aa {kind = Instrument.Call, spot = 100.0, strike = k, rate = 0.05, divYield = 0.05, vol = vol, expiry = 1.0}
          val iv = NagS30.nag_opt_implied_vol_black {
            kind = Instrument.Call, forward = 100.0, strike = k,
            discountFactor = df, expiry = 1.0, targetPrice = px
          }
        in Real.abs (iv - vol) < 1.0e~12 end) ivPairs
      val normIvOk = List.all (fn (k, sigmaN) =>
        let
          val fwd = 100.0
          val t = 1.0
          val df = Math.exp (~0.04)
          val std = sigmaN * Math.sqrt t
          val d = (fwd - k) / std
          val nd = 0.5 * NagS.s15ad (~d / Math.sqrt 2.0)
          val pdf = Math.exp (~0.5 * d * d) / Math.sqrt (2.0 * Math.pi)
          val px = df * ((fwd - k) * nd + std * pdf)
          val iv = NagS30.nag_opt_implied_vol_normal {
            kind = Instrument.Call, forward = fwd, strike = k,
            discountFactor = df, expiry = t, targetPrice = px
          }
        in Real.abs (iv - sigmaN) < 1.0e~12 end) [(90.0, 12.0), (100.0, 15.0), (115.0, 20.0)]
      val () = recordCheck (c, "p9-finance-s30/self/jaeckel-black-normal-iv-roundtrip",
        blackIvOk andalso normIvOk, "Black-76 & Bachelier Normal IV roundtrip < 1e-12")
    in
      ()
    end

  (* ---- Suite 16: p10-ledger (51-Chapter Mark 31.1 Completeness & Isolation Verifier) ---- *)

  fun suiteP10Ledger (c : ctx) : unit =
    let
      val () =
        case readTsvRows "chapters_mark31_1.tsv" of
          NONE => recordCheck (c, "p10-ledger/golden/load", false, "missing chapters_mark31_1.tsv")
        | SOME rows =>
            let
              val nTotal = List.length rows
              val nCl = List.length (List.filter (fn cols => List.length cols >= 3 andalso List.nth (cols, 2) = "yes") rows)
              val nInScope = List.length (List.filter (fn cols => List.length cols >= 4 andalso List.nth (cols, 3) = "InScopeMath") rows)
              val nMapped = List.length (List.filter (fn cols => List.length cols >= 4 andalso List.nth (cols, 3) = "MappedExisting") rows)
              val nExcl = List.length (List.filter (fn cols => List.length cols >= 4 andalso List.nth (cols, 3) = "ExcludedPlatform") rows)
              val codes = List.mapPartial (fn cols => case cols of ch :: _ => SOME ch | [] => NONE) rows
              fun hasDup [] = false
                | hasDup (x :: xs) = List.exists (fn y => y = x) xs orelse hasDup xs
              val () = recordCheck (c, "p10-ledger/counts/51-fl-50-cl",
                nTotal = 51 andalso nCl = 50 andalso not (hasDup codes),
                "FL=" ^ Int.toString nTotal ^ " CL=" ^ Int.toString nCl)
              val () = recordCheck (c, "p10-ledger/counts/44-inscope-2-mapped-5-excl",
                nInScope = 44 andalso nMapped = 2 andalso nExcl = 5,
                "InScope=" ^ Int.toString nInScope ^ " Mapped=" ^ Int.toString nMapped ^ " Excl=" ^ Int.toString nExcl)

              (* Verify every InScopeMath / MappedExisting slice, sig file, and Layer 1 library exists on disk *)
              fun checkRow cols =
                case cols of
                  [ch, _, _, status, _, slicesCsv, _, sigsCsv, l1Csv] =>
                    if status = "ExcludedPlatform" then ()
                    else
                      let
                        val slices = splitCsvNonEmpty slicesCsv
                        val sigs = splitCsvNonEmpty sigsCsv
                        val l1s = splitCsvNonEmpty l1Csv
                        val slicesOk =
                          not (List.null slices)
                          andalso List.all (fn sl => isReadable (Sh.fromRoot ("lib/compat/nag/" ^ sl ^ "/library.build"))) slices
                        val sigsOk =
                          not (List.null sigs)
                          andalso List.all (fn sf => isReadable (Sh.fromRoot sf)) sigs
                        val l1Ok =
                          not (List.null l1s)
                          andalso List.all (fn lb => isReadable (Sh.fromRoot (lb ^ "/library.build"))) l1s
                      in
                        recordCheck (c, "p10-ledger/chapter/" ^ ch,
                          slicesOk andalso sigsOk andalso l1Ok,
                          "slices=" ^ slicesCsv ^ " l1=" ^ l1Csv)
                      end
                | _ => recordCheck (c, "p10-ledger/chapter/malformed", false, "bad TSV row")
              val () = List.app checkRow rows

              (* Strip nested SML (* ... *) comments so isolation checks code/requires, not doc prose *)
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

              (* Verify zero references to compat/pari or compat/magma across all 10 lib/compat/nag/* slices *)
              val nagSlices = [
                "base", "core", "linalg", "sparsefft", "interp",
                "diffeq", "pde", "opt", "stats", "finance"
              ]
              fun checkSliceIsolation (sl : string) : bool * string =
                let
                  val dirPath = Sh.fromRoot ("lib/compat/nag/" ^ sl)
                in
                  if not (Sh.isDir dirPath) then (false, "missing dir " ^ dirPath)
                  else
                    let
                      val files = Sh.entries dirPath
                      fun scan [] = (true, "clean (" ^ Int.toString (List.length files) ^ " files)")
                        | scan (f :: fs) =
                            let
                              val full = joinPath (dirPath, f)
                              val isCheck = (f = "library.build" orelse String.isSuffix ".sml" f)
                            in
                              if not isCheck orelse Sh.isDir full then scan fs
                              else
                                let val txt = stripSmlComments (readTextFile full)
                                in
                                  if hasSubstr (txt, "compat/pari") orelse hasSubstr (txt, "compat/magma") then
                                    (false, "forbidden compat/pari or compat/magma ref in " ^ full)
                                  else scan fs
                                end
                            end
                    in scan files end
                end
              val () = List.app (fn sl =>
                let val (ok, msg) = checkSliceIsolation sl
                in recordCheck (c, "p10-ledger/isolation/" ^ sl, ok, msg) end) nagSlices
            in
              ()
            end
    in
      ()
    end

  (* ---- Extensible Suite Registry (Pillars 0..10) ---- *)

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
      name = "p0-a02-x01-x02",
      tiers = "T1:Python(mpmath/NumPy), T3:RealBall/ComplexBall, T4:Self",
      description = "NagA02/Complex, NagX01/NagX02/FloatConst vs mpmath, numpy.finfo, and 192-bit RealBall/ComplexBall",
      run = suiteP0A02X01X02
    },
    {
      pillar = "p0",
      name = "p0-x03-dotacc",
      tiers = "T1:Python(math.fsum/sumprod), T3:RealBall, T4:Self",
      description = "NagX03/DotAcc ill-conditioned cancellation sums & real/complex inner products bit-for-bit vs math.fsum/sumprod and RealBall",
      run = suiteP0X03DotAcc
    },
    {
      pillar = "p0",
      name = "p0-m01-rank",
      tiers = "T2:R(stats), T4:Self",
      description = "NagM01/Rank tie-aware ranking (Average/Min/Max/Dense/Ordinal) & order vs R 4.3 rank/order",
      run = suiteP0M01Rank
    },
    {
      pillar = "p0",
      name = "p0-g05-prng-qmc",
      tiers = "T1:Python(NumPy/SciPy), T4:Self",
      description = "RandomEngine (MT19937-64/PCG64/MRG32k3a/Xoshiro256++/skip-ahead) & Qmc (Sobol/Halton/LHS) vs NumPy PCG64DXSM & SciPy qmc.Sobol",
      run = suiteP0G05PrngQmc
    },
    {
      pillar = "p0",
      name = "p0-float-realvec",
      tiers = "T1:Python(SciPy), T4:Self",
      description = "Spline (PeriodicCubic/NotAKnot/PCHIP/integrate), Optimize, & Ode over RealVector vs SciPy CubicSpline/optimize/solve_ivp",
      run = suiteP0FloatRealVec
    }
  ]

  val pillar1To10Suites : suite list = [
    {
      pillar = "p1",
      name = "p1-special-mpmath",
      tiers = "T1:Python(mpmath/SciPy), T3:SpecialBall, T4:Self, T5:dlmf_special.tsv",
      description = "NagS(S01-S22)/NagC05(Lambert W) vs 83 DLMF golden vectors, 192-bit SpecialBall, Wronskians, and mpmath/scipy.special",
      run = suiteP1SpecialMpmath
    },
    {
      pillar = "p1",
      name = "p1-roots-series-quad",
      tiers = "T1:Python(NumPy/SciPy), T3:RealBall, T4:Self",
      description = "NagC02/NagC05/NagC06Series/NagD01/NagD04 polynomial zeros, rev-comm root/quad, Levin/Laplace, SavGol vs NumPy/SciPy",
      run = suiteP1RootsSeriesQuad
    },
    {
      pillar = "p2",
      name = "p2-linalg-scipy",
      tiers = "T1:Python(SciPy/NumPy), T4:Self",
      description = "NagF01-F08/F10/F16 backward stability, orthogonality, GSVD/Schur/CARE/DARE/QEP/RSVD vs scipy.linalg",
      run = suiteP2LinalgScipy
    },
    {
      pillar = "p3",
      name = "p3-sparse-fft-pywt",
      tiers = "T1:Python(SciPy/PyWavelets), T4:Self",
      description = "NagF11/NagF12/NagC06/NagC09 sparse LU/Chol/Krylov/FEAST, FFT Parseval/DCT/FGT, 1D/MODWT/3D DWT & CDF 5/3 vs SciPy/PyWt",
      run = suiteP3SparseFftPywt
    },
    {
      pillar = "p4",
      name = "p4-interp-fit",
      tiers = "T1:Python(SciPy), T2:R(splines), T4:Self",
      description = "NagE01/NagE02 Hermite/PCHIP/Bicubic/Clough-Tocher/Shepard/RBF/Remez/BSpline/L1/Linf/Pade vs SciPy and R splines",
      run = suiteP4InterpFit
    },
    {
      pillar = "p5",
      name = "p5-diffeq",
      tiers = "T1:Python(SciPy), T4:Self, T5:hairer_wanner_ode.tsv",
      description = "NagD02/NagD05 Robertson/VdP/HIRES/Bratu/Troesch/Mathieu-SL, DOP853/Yoshida4/DAE conservation, Fredholm/Abel vs Hairer-Wanner & SciPy",
      run = suiteP5Diffeq
    },
    {
      pillar = "p6",
      name = "p6-pde-mesh",
      tiers = "T4:Self",
      description = "NagD03/NagD06/PdeFem2d MMS convergence orders (1D MOL, WENO5, 2D/3D Elliptic, P1/P2 FEM), Sod shock, CDT Euler/Delaunay, BS PDE parity",
      run = suiteP6PdeMesh
    },
    {
      pillar = "p7",
      name = "p7-opt-or",
      tiers = "T1:Python(SciPy), T4:Self, T5:mgh_hs_opt.tsv",
      description = "NagE04/NagE05/NagH 6 MGH NLLS + 8 HS NLP/QP + LP/MILP golden optima, NOMS duality/snapshot, MCS, Transport & TSP vs SciPy",
      run = suiteP7OptOr
    },
    {
      pillar = "p8",
      name = "p8-stats-r-nist",
      tiers = "T1:Python(SciPy/sklearn), T2:R(stats/MASS/survival), T4:Self, T5:nist_strd.tsv+joe_kuo_sobol.tsv",
      description = "NagG01-G22 28 NIST StRD metrics, bit-exact dim-128 Joe-Kuo Sobol, NCM PSD, PELT==DP, G22/G04/G11 vs R 4.3 & SciPy/sklearn",
      run = suiteP8StatsRNist
    },
    {
      pillar = "p9",
      name = "p9-finance-s30",
      tiers = "T4:Self, T5:haug_s30_options.tsv",
      description = "NagS30 22 Haug option/Greeks golden vectors, BSM/Merton/Heston put-call parity, Barrier In+Out, American Tree, Jaeckel IV < 1e-12",
      run = suiteP9FinanceS30
    },
    {
      pillar = "p10",
      name = "p10-ledger",
      tiers = "T5:chapters_mark31_1.tsv",
      description = "Mechanical 51 FL / 50 CL Mark 31.1 chapter completeness ledger, slice/sig/Layer-1 presence, and zero compat/pari|magma isolation",
      run = suiteP10Ledger
    }
  ]

  val suites : suite list = pillar0Suites @ pillar1To10Suites

  fun normPillarAlias (pat : string) : string =
    if pat = "ledger" then "p10"
    else if String.isPrefix "pillar" pat andalso String.size pat > 6 then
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
          if isPillarTag pat then #pillar s = pat
          else #name s = pat orelse #pillar s = pat orelse String.isPrefix pat (#name s)
        end

  fun wantSuite (opts : ConfHarness.cli_options, onlyOpt : string option, s : suite) : bool =
    matchesOnly (onlyOpt, s)
    andalso (ConfHarness.matchesFilter (opts, #name s)
             orelse ConfHarness.matchesFilter (opts, #pillar s))

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external nagconf [OPTIONS]\n",
      "  --oracle-check      Strict: fail if a required live oracle for selected suites is missing\n",
      "  --require-oracles   Alias for --oracle-check\n",
      "  --no-oracle         Offline-only: run RealBall + self-verifiers + Tier 5 golden suites\n",
      "  --only NAME         Filter by pillar (p0..p10, pillar0..pillar10, ledger), suite name, or prefix\n",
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
      print "Oracles (5-tier offline-first NAG Mark 31.1 differential conformance):\n";
      show (#python3 orcs);
      show (#rscript orcs);
      show (#pariGp orcs);
      print "  Tier 3 Rune Certified RealBall/ComplexBall/SpecialBall: built-in [LIVE]\n";
      print "  Tier 4 Rune Self-Verifiers: built-in [LIVE]\n";
      print "  Tier 5 Published Golden Suites (tests/external/nag/golden/*.tsv): offline [LIVE]\n"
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
               SOME nm => print ("FAIL nagconf: no registered suite matches --only '" ^ nm ^ "'\n")
             | NONE => print "FAIL nagconf: no registered suite matches filter\n";
             Posix.Process.exit 0w1)
          else
            let
              val okExit =
                withTempDir "nagconf" (fn workDir =>
                  let
                    val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                    val () =
                      if !oracleRef then printOracleBanner orcs
                      else print "Mode: --no-oracle (offline RealBall/ComplexBall + mathematical self-verifiers)\n"
                    val tally = ConfHarness.newTally {suite = "nagconf", maxPrint = !maxPrintRef}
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
                        ConfHarness.recordFail (tally, "nagconf", "no checks ran")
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
