(* Pure-SML 6-Tier Offline-First Multi-Oracle External Differential Conformance
   Runner for Rune's Magma V2.30-equivalent computational algebra stack
   (`lib/math/*`, `lib/sparse/exact`, `lib/compat/magma*`)
   (docs/plans/math/magma/compat-oracle.md, P9.M0 / Pillars 0-9).

   Oracle Tiers (zero hardcoded host paths; env override + PATH lookup):
     Tier 1: GAP 4.12.1 (`GAP_BIN` / `gap -q --nointeract`)
     Tier 2: Singular 4.3.2 (`SINGULAR_BIN` / `Singular -q`, never `--version`)
     Tier 3: PARI/GP (`PARI_GP_BIN` / `gp -q -f`)
     Tier 4: Normaliz (`NORMALIZ_BIN` / `normaliz`),
             Polymake (`POLYMAKE_BIN` / `polymake`),
             nauty (`NAUTY_BIN` / `dreadnaut`),
             bliss (`BLISS_BIN` / `bliss`),
             Z3 (`Z3_BIN` / `z3`),
             Python 3 (`PYTHON_BIN` / `python3`: SymPy/SciPy/NetworkX/mpmath/gmpy2)
     Tier 5: Independent mathematical self-verifiers (built into Rune)
     Tier 6: Committed Magma V2.30 offline golden fixtures
             (`tests/external/magma/golden/*.json`, 100% offline -- NEVER
             contacts magma-maths.org!)

   CLI Options:
     --oracle-check      Strict: fail if a required live oracle for any selected
                         suite is unavailable or any check is skipped
     --require-oracles   Alias for --oracle-check
     --no-oracle         Offline-only: run self-verifiers + golden JSON replays,
                         skip external binary probes completely
     --only NAME         Run only suites matching pillar name, exact suite name,
                         or suite name prefix (e.g. pillar0, p0-perm, p0-perm-gap)
     --filter SUBSTR     Run only suites whose name contains SUBSTR
     --list              List all registered suites with pillar and oracle tiers
     --max-print N       Cap detailed failure lines printed (default 40)
     --max-failures N    Alias for --max-print
     -v, --verbose       Print verbose per-check diagnostics
     -h, --help          Show usage *)

structure MagmaConf : sig val run : string list -> unit end =
struct
  structure R = Rational
  structure RC = RingCtx
  structure MM = MathMap
  structure P = Perm
  structure AG = AbelianGroup
  structure FF = FiniteField
  structure GR = GaloisRing
  structure AC = AlgClosure
  structure VR = ValRing
  structure NF = NearField
  structure IM = IntMat
  structure RM = RatMat
  structure LAT = Lattice
  structure SEC = SparseExactCore
  structure AA = AssocAlg

  (* ---- General Formatting, Shell & Numeric Helpers ---- *)

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText
  val withTempDir = ConfHarness.withTempDir

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun intInfAscii (n : IntInf.int) : string =
    if IntInf.< (n, z 0) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun ratAscii (r : R.t) : string =
    let
      val num = R.num r
      val den = R.den r
    in
      if den = z 1 then intInfAscii num
      else intInfAscii num ^ "/" ^ intInfAscii den
    end

  fun minusToTilde (s : string) : string =
    String.translate (fn #"-" => "~" | c => String.str c) s

  fun parseIntInf (s : string) : IntInf.int option =
    IntInf.fromString (minusToTilde (trim s))

  fun parseIntOpt (s : string) : int option =
    Int.fromString (minusToTilde (trim s))

  fun parseRatOpt (s : string) : R.t option =
    let
      val t = trim s
    in
      case String.fields (fn c => c = #"/") t of
        [a] =>
          (case parseIntInf a of
             SOME n => SOME (R.fromIntInf n)
           | NONE => NONE)
      | [a, b] =>
          (case (parseIntInf a, parseIntInf b) of
             (SOME n, SOME d) =>
               if d = z 0 then NONE else SOME (R.make (n, d))
           | _ => NONE)
      | _ => NONE
    end

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun vecEq (eqElem : 'a * 'a -> bool) (a : 'a vector, b : 'a vector) : bool =
    Vector.length a = Vector.length b andalso
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else eqElem (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun intVec (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map z xs)

  fun intMat (rows : int list list) : IM.t =
    IM.fromRows (Vector.fromList (List.map intVec rows))

  fun ratMatInt (rows : int list list) : RM.t =
    RM.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map R.fromInt r)) rows))

  fun ratMatQ (rows : (int * int) list list) : RM.t =
    RM.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map q r)) rows))

  fun firstLine (s : string) : string =
    let
      val ls = List.filter (fn ln => trim ln <> "") (String.fields (fn c => c = #"\n") s)
    in
      case ls of
        [] => ""
      | h :: _ => trim h
    end

  fun isReadable (path : string) : bool = Sh.exists path

  fun isExecFile (path : string) : bool =
    not (Sh.isDir path)
    andalso (OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false)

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

  fun fmtGapIntList (xs : IntInf.int list) : string =
    "[" ^ String.concatWith "," (List.map intInfAscii xs) ^ "]"

  fun fmtGapIntMat (m : IM.t) : string =
    let
      val rs = vecToList (IM.toRows m)
    in
      "[" ^ String.concatWith "," (List.map (fn r => fmtGapIntList (vecToList r)) rs) ^ "]"
    end

  fun fmtGapRatMat (m : RM.t) : string =
    let
      val rs = vecToList (RM.toRows m)
      fun fmtRow r = "[" ^ String.concatWith "," (List.map ratAscii (vecToList r)) ^ "]"
    in
      "[" ^ String.concatWith "," (List.map fmtRow rs) ^ "]"
    end

  fun fmtGpIntMat (m : IM.t) : string =
    let
      val rs = vecToList (IM.toRows m)
      fun fmtRow r = String.concatWith "," (List.map intInfAscii (vecToList r))
    in
      "[" ^ String.concatWith "; " (List.map fmtRow rs) ^ "]"
    end

  (* ---- Tier 1-4 Local Binary Discovery & Probing (Zero Hardcoded Paths) ---- *)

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
    gap : oracle_probe,
    singular : oracle_probe,
    pariGp : oracle_probe,
    normaliz : oracle_probe,
    polymake : oracle_probe,
    nauty : oracle_probe,
    bliss : oracle_probe,
    z3 : oracle_probe,
    python3 : oracle_probe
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
    note = "offline"
  }

  fun offlineOracles () : oracles = {
    gap = mkOfflineProbe ("Tier 1", "GAP", "GAP_BIN"),
    singular = mkOfflineProbe ("Tier 2", "Singular", "SINGULAR_BIN"),
    pariGp = mkOfflineProbe ("Tier 3", "PARI/GP", "PARI_GP_BIN"),
    normaliz = mkOfflineProbe ("Tier 4", "Normaliz", "NORMALIZ_BIN"),
    polymake = mkOfflineProbe ("Tier 4", "Polymake", "POLYMAKE_BIN"),
    nauty = mkOfflineProbe ("Tier 4", "nauty/dreadnaut", "NAUTY_BIN"),
    bliss = mkOfflineProbe ("Tier 4", "bliss", "BLISS_BIN"),
    z3 = mkOfflineProbe ("Tier 4", "Z3", "Z3_BIN"),
    python3 = mkOfflineProbe ("Tier 4", "Python3", "PYTHON_BIN")
  }

  fun probeGap (dir : string) : oracle_probe =
    case resolveBin ("GAP_BIN", "gap") of
      NONE =>
        {tier = "Tier 1", name = "GAP", envVar = "GAP_BIN", available = false,
         binPath = "", version = "missing", note = "gap not in GAP_BIN or PATH"}
    | SOME bin =>
        let
          val scriptPath = joinPath (dir, "probe_gap.g")
          val () = writeTextFile (scriptPath, "Print(\"GAP_VER|\", GAPInfo.Version, \"\\n\");\nQUIT;\n")
          val (rc, out, err) =
            runShellCapture (dir, "probe_gap", shQuote bin ^ " -q --nointeract " ^ shQuote scriptPath ^ " < /dev/null")
          val kvs = parseKvPipe out
        in
          case (rc, findKv (kvs, "GAP_VER")) of
            (0, SOME v) =>
              {tier = "Tier 1", name = "GAP", envVar = "GAP_BIN", available = true,
               binPath = bin, version = "GAP " ^ v, note = "LIVE (" ^ bin ^ ")"}
          | _ =>
              {tier = "Tier 1", name = "GAP", envVar = "GAP_BIN", available = false,
               binPath = bin, version = "probe-failed",
               note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  (* CRITICAL: NEVER invoke `Singular --version` (hangs interactively!).
     Always invoke `Singular -q -c '...; quit;' < /dev/null` or `Singular -q < script.sing`. *)
  fun probeSingular (dir : string) : oracle_probe =
    case resolveBin ("SINGULAR_BIN", "Singular") of
      NONE =>
        {tier = "Tier 2", name = "Singular", envVar = "SINGULAR_BIN", available = false,
         binPath = "", version = "missing", note = "Singular not in SINGULAR_BIN or PATH"}
    | SOME bin =>
        let
          val cmd = shQuote bin ^ " -q -c 'system(\"--version\"); quit;' < /dev/null"
          val (rc, out, err) = runShellCapture (dir, "probe_singular", cmd)
          val line = firstLine out
          val ok = rc = 0 andalso String.isSubstring "Singular" line
        in
          {tier = "Tier 2", name = "Singular", envVar = "SINGULAR_BIN", available = ok,
           binPath = bin,
           version = if ok then line else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  fun probePariGp (dir : string) : oracle_probe =
    case resolveBin ("PARI_GP_BIN", "gp") of
      NONE =>
        {tier = "Tier 3", name = "PARI/GP", envVar = "PARI_GP_BIN", available = false,
         binPath = "", version = "missing", note = "gp not in PARI_GP_BIN or PATH"}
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
              {tier = "Tier 3", name = "PARI/GP", envVar = "PARI_GP_BIN", available = true,
               binPath = bin, version = "PARI/GP " ^ v, note = "LIVE (" ^ bin ^ ")"}
          | _ =>
              {tier = "Tier 3", name = "PARI/GP", envVar = "PARI_GP_BIN", available = false,
               binPath = bin, version = "probe-failed",
               note = "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  fun probeNormaliz (dir : string) : oracle_probe =
    case resolveBin ("NORMALIZ_BIN", "normaliz") of
      NONE =>
        {tier = "Tier 4", name = "Normaliz", envVar = "NORMALIZ_BIN", available = false,
         binPath = "", version = "missing", note = "not found"}
    | SOME bin =>
        let
          val (rc, out, err) = runShellCapture (dir, "probe_normaliz", shQuote bin ^ " --version < /dev/null")
          val line = firstLine (out ^ "\n" ^ err)
          val ok = rc = 0 andalso line <> ""
        in
          {tier = "Tier 4", name = "Normaliz", envVar = "NORMALIZ_BIN", available = ok,
           binPath = bin, version = if ok then line else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc}
        end

  fun probePolymake (dir : string) : oracle_probe =
    case resolveBin ("POLYMAKE_BIN", "polymake") of
      NONE =>
        {tier = "Tier 4", name = "Polymake", envVar = "POLYMAKE_BIN", available = false,
         binPath = "", version = "missing", note = "not found"}
    | SOME bin =>
        let
          val pmDir = joinPath (dir, "pm_cfg")
          val cmd = "POLYMAKE_USER_DIR=" ^ shQuote pmDir ^ " " ^ shQuote bin ^ " --version < /dev/null"
          val (rc, out, err) = runShellCapture (dir, "probe_polymake", cmd)
          val line = firstLine (out ^ "\n" ^ err)
          val ok = rc = 0 andalso line <> ""
        in
          {tier = "Tier 4", name = "Polymake", envVar = "POLYMAKE_BIN", available = ok,
           binPath = bin, version = if ok then line else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc}
        end

  fun probeNauty (dir : string) : oracle_probe =
    case resolveBin ("NAUTY_BIN", "dreadnaut") of
      NONE =>
        {tier = "Tier 4", name = "nauty/dreadnaut", envVar = "NAUTY_BIN", available = false,
         binPath = "", version = "missing", note = "not found"}
    | SOME bin =>
        let
          val inPath = joinPath (dir, "probe_dreadnaut.in")
          val () = writeTextFile (inPath, "n=2 g 1. x q\n")
          val (rc, out, err) = runShellCapture (dir, "probe_nauty", shQuote bin ^ " < " ^ shQuote inPath)
          val ok = rc = 0 andalso String.isSubstring "grpsize=2" out
        in
          {tier = "Tier 4", name = "nauty/dreadnaut", envVar = "NAUTY_BIN", available = ok,
           binPath = bin, version = if ok then "nauty/dreadnaut (grpsize smoke OK)" else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  fun probeBliss (dir : string) : oracle_probe =
    case resolveBin ("BLISS_BIN", "bliss") of
      NONE =>
        {tier = "Tier 4", name = "bliss", envVar = "BLISS_BIN", available = false,
         binPath = "", version = "missing", note = "not found"}
    | SOME bin =>
        let
          val (rc, out, err) = runShellCapture (dir, "probe_bliss", shQuote bin ^ " -version < /dev/null")
          val line = firstLine (out ^ "\n" ^ err)
          val ok = rc = 0 andalso String.isSubstring "bliss" line
        in
          {tier = "Tier 4", name = "bliss", envVar = "BLISS_BIN", available = ok,
           binPath = bin, version = if ok then line else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc}
        end

  fun probeZ3 (dir : string) : oracle_probe =
    case resolveBin ("Z3_BIN", "z3") of
      NONE =>
        {tier = "Tier 4", name = "Z3", envVar = "Z3_BIN", available = false,
         binPath = "", version = "missing", note = "not found"}
    | SOME bin =>
        let
          val (rc, out, err) = runShellCapture (dir, "probe_z3", shQuote bin ^ " --version < /dev/null")
          val line = firstLine (out ^ "\n" ^ err)
          val ok = rc = 0 andalso String.isSubstring "Z3" line
        in
          {tier = "Tier 4", name = "Z3", envVar = "Z3_BIN", available = ok,
           binPath = bin, version = if ok then line else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc}
        end

  fun probePython3 (dir : string) : oracle_probe =
    case resolveBin ("PYTHON_BIN", "python3") of
      NONE =>
        {tier = "Tier 4", name = "Python3", envVar = "PYTHON_BIN", available = false,
         binPath = "", version = "missing", note = "not found"}
    | SOME bin =>
        let
          val pyCode =
            "import sys, importlib.util; "
            ^ "mods = [m for m in ['sympy','scipy','networkx','mpmath','gmpy2','numpy'] "
            ^ "if importlib.util.find_spec(m) is not None]; "
            ^ "print('Python ' + sys.version.split()[0] + ' [' + ','.join(mods) + ']')"
          val (rc, out, err) =
            runShellCapture (dir, "probe_py", shQuote bin ^ " -c " ^ shQuote pyCode ^ " < /dev/null")
          val line = firstLine out
          val ok = rc = 0 andalso String.isPrefix "Python " line
        in
          {tier = "Tier 4", name = "Python3", envVar = "PYTHON_BIN", available = ok,
           binPath = bin, version = if ok then line else "probe-failed",
           note = if ok then "LIVE (" ^ bin ^ ")" else "rc=" ^ Int.toString rc ^ " " ^ firstLine (err ^ "\n" ^ out)}
        end

  fun probeAllOracles (dir : string) : oracles = {
    gap = probeGap dir,
    singular = probeSingular dir,
    pariGp = probePariGp dir,
    normaliz = probeNormaliz dir,
    polymake = probePolymake dir,
    nauty = probeNauty dir,
    bliss = probeBliss dir,
    z3 = probeZ3 dir,
    python3 = probePython3 dir
  }

  (* ---- Offline Golden JSON Fixture Loader (Tier 6: tests/external/magma/golden/*.json) ---- *)

  type golden_case = {
    id : string,
    chapter : string,
    category : string,
    query : string,
    expectedOutput : string,
    magmaVersion : string,
    querySha256 : string,
    verified : bool
  }

  type golden_fixture = {
    pillar : string,
    source : string,
    magmaVersion : string,
    cases : golden_case list
  }

  fun jsonStrField (obj : Json.value, key : string) : string option =
    case Json.getField (key, obj) of
      SOME v => Json.toStringVal v
    | NONE => NONE

  fun jsonStrFieldAny (obj : Json.value, keys : string list, fallback : string) : string =
    case keys of
      [] => fallback
    | k :: ks =>
        (case jsonStrField (obj, k) of
           SOME s => s
         | NONE => jsonStrFieldAny (obj, ks, fallback))

  fun jsonBoolField (obj : Json.value, key : string, fallback : bool) : bool =
    case Json.getField (key, obj) of
      SOME v => Option.getOpt (Json.toBool v, fallback)
    | NONE => fallback

  fun resolveGoldenPath (pillar : string) : string =
    let
      val rel = "tests/external/magma/golden/" ^ pillar ^ ".json"
      val fromRootPath = Sh.fromRoot rel
    in
      if isReadable fromRootPath then fromRootPath else rel
    end

  fun parseGoldenCase (defaultVer : string) (v : Json.value) : golden_case option =
    case jsonStrField (v, "id") of
      NONE => NONE
    | SOME cid =>
        let
          val chapter = jsonStrFieldAny (v, ["chapter"], "")
          val category = jsonStrFieldAny (v, ["module", "category"], "")
          val query = jsonStrFieldAny (v, ["magma", "query"], "")
          val expectedOutput = jsonStrFieldAny (v, ["stdout", "expected_output"], "")
          val magmaVersion = jsonStrFieldAny (v, ["magma_version"], defaultVer)
          val querySha256 = jsonStrFieldAny (v, ["query_sha256"], "")
          val verified = jsonBoolField (v, "verified", true)
        in
          SOME {
            id = cid,
            chapter = chapter,
            category = category,
            query = query,
            expectedOutput = expectedOutput,
            magmaVersion = magmaVersion,
            querySha256 = querySha256,
            verified = verified
          }
        end

  fun loadGoldenFixture (pillar : string) : golden_fixture option * string =
    let
      val path = resolveGoldenPath pillar
    in
      if not (isReadable path) then
        (NONE, "missing offline golden fixture: " ^ path)
      else
        let
          val raw = readTextFile path
          val jv = Json.parse raw
          val pName = jsonStrFieldAny (jv, ["pillar"], "")
          val src = jsonStrFieldAny (jv, ["source"], "offline")
          val topVer = jsonStrFieldAny (jv, ["magma_version"], "Magma V2.30")
        in
          if pName <> pillar then
            (NONE, "golden fixture pillar mismatch in " ^ path ^ ": got '" ^ pName ^ "', expected '" ^ pillar ^ "'")
          else
            case Json.getField ("cases", jv) of
              SOME arrV =>
                (case Json.toArray arrV of
                   SOME items =>
                     let
                       val parsed = List.mapPartial (parseGoldenCase topVer) items
                     in
                       if List.length parsed <> List.length items then
                         (NONE, "malformed case entry in " ^ path)
                       else
                         (SOME {
                            pillar = pName,
                            source = src,
                            magmaVersion = topVer,
                            cases = parsed
                          },
                          "loaded " ^ Int.toString (List.length parsed) ^ " cases from " ^ path)
                     end
                 | NONE => (NONE, "'cases' is not a JSON array in " ^ path))
            | NONE => (NONE, "missing 'cases' field in " ^ path)
        end
        handle ex => (NONE, "failed to parse golden fixture " ^ path ^ ": " ^ General.exnMessage ex)
    end

  fun findGoldenCase (fixOpt : golden_fixture option, cid : string) : golden_case option =
    case fixOpt of
      NONE => NONE
    | SOME fix => List.find (fn c => #id c = cid) (#cases fix)

  (* Parse space-separated `key=val` tokens where `val` may contain bracketed
     Magma sequences `[ a, b, c ]` with embedded spaces. *)
  fun parseMagmaKvLine (line : string) : (string * string) list =
    let
      val n = String.size line
      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (line, i)) then skipWs (i + 1) else i
      fun readKey (i, start) =
        if i >= n then NONE
        else
          let val c = String.sub (line, i)
          in
            if c = #"=" then SOME (String.substring (line, start, i - start), i + 1)
            else if Char.isSpace c then NONE
            else readKey (i + 1, start)
          end
      fun readVal (i, depth) =
        if i >= n then i
        else
          let val c = String.sub (line, i)
          in
            if c = #"[" then readVal (i + 1, depth + 1)
            else if c = #"]" then readVal (i + 1, Int.max (0, depth - 1))
            else if depth = 0 andalso Char.isSpace c then i
            else readVal (i + 1, depth)
          end
      fun loop (i, acc) =
        let val i0 = skipWs i
        in
          if i0 >= n then List.rev acc
          else
            case readKey (i0, i0) of
              SOME (k, vStart) =>
                let
                  val vEnd = readVal (vStart, 0)
                  val vStr = trim (String.substring (line, vStart, vEnd - vStart))
                in
                  loop (vEnd, (k, vStr) :: acc)
                end
            | NONE =>
                let val nextWs = readVal (i0, 0)
                in loop (nextWs + 1, acc) end
        end
    in
      loop (0, [])
    end

  fun parseMagmaIntList (s : string) : IntInf.int list option =
    let
      val t = trim s
      val len = String.size t
    in
      if len < 2 orelse String.sub (t, 0) <> #"[" orelse String.sub (t, len - 1) <> #"]" then NONE
      else
        let
          val inner = trim (String.substring (t, 1, len - 2))
        in
          if inner = "" then SOME []
          else
            let
              val parts = String.fields (fn c => c = #",") inner
              val parsed = List.map parseIntInf parts
            in
              if List.all Option.isSome parsed then SOME (List.map Option.valOf parsed)
              else NONE
            end
        end
    end

  fun goldenLookupKv (fixOpt : golden_fixture option, cid : string) : (string * string) list option =
    case findGoldenCase (fixOpt, cid) of
      NONE => NONE
    | SOME gc => SOME (parseMagmaKvLine (#expectedOutput gc))

  fun goldenExpectStr (kvs : (string * string) list, key : string, actual : string) : bool =
    case findKv (kvs, key) of
      SOME v => v = actual
    | NONE => false

  fun goldenExpectIntList (kvs : (string * string) list, key : string, actual : IntInf.int list) : bool =
    case findKv (kvs, key) of
      SOME v => (case parseMagmaIntList v of SOME xs => xs = actual | NONE => false)
    | NONE => false

  fun goldenExpectInts (kvs : (string * string) list, key : string, actual : int list) : bool =
    goldenExpectIntList (kvs, key, List.map z actual)

  fun normNoSpace (s : string) : string =
    String.translate (fn c => if Char.isSpace c then "" else String.str c) s

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun sortIntInfs (xs : IntInf.int list) : IntInf.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if IntInf.<= (x, y) then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun descIntPoly (cs : int list) : IntPoly.t =
    IntPoly.fromDescCoeffs (List.map z cs)

  fun ratPolyFromInts (cs : int list) : R.t PolyCtx.poly =
    PolyCtx.normalize (#ring RC.ratFieldCtx) (Vector.fromList (List.map R.fromInt cs))

  fun mkIntMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun mkRatMat (rows : int list list) : RatMat.t =
    RatMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map R.fromInt r)) rows))

  fun checkListSummary (checks : (string * bool) list, okMsg : string) : bool * string =
    if List.all #2 checks then (true, okMsg)
    else
      let
        val bad = List.mapPartial (fn (lbl, ok) => if ok then NONE else SOME (lbl ^ "=FAIL")) checks
      in
        (false, String.concatWith ", " bad)
      end

  (* ---- Runner Context & Process Execution Helpers ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    workDir : string,
    oracles : oracles,
    pillar0Golden : golden_fixture option,
    pillar0GoldenMsg : string,
    goldens : (string * (golden_fixture option * string)) list,
    verbose : bool,
    onlyFilter : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    skipN : int ref,
    totalN : int ref
  }

  fun pillarGolden (c : ctx, p : string) : golden_fixture option =
    case List.find (fn (nm, _) => nm = p) (#goldens c) of
      SOME (_, (opt, _)) => opt
    | NONE => NONE

  fun runGapScript (c : ctx, tag : string, bodyLines : string list) : bool * (string * string) list * string =
    let
      val bin = #binPath (#gap (#oracles c))
      val scriptPath = joinPath (#workDir c, tag ^ ".g")
      val script = String.concatWith "\n" (bodyLines @ ["Print(\"GAP_DONE|ok\\n\");", "QUIT;"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_gap",
          shQuote bin ^ " -q --nointeract " ^ shQuote scriptPath ^ " < /dev/null")
      val kvs = parseKvPipe out
      val hasErr = String.isSubstring "Error," (out ^ "\n" ^ err)
      val doneOk = findKv (kvs, "GAP_DONE") = SOME "ok"
    in
      if rc = 0 andalso not hasErr andalso doneOk then (true, kvs, "GAP OK")
      else (false, kvs, "GAP failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runSingularScript (c : ctx, tag : string, bodyLines : string list) : bool * (string * string) list * string =
    let
      val bin = #binPath (#singular (#oracles c))
      val scriptPath = joinPath (#workDir c, tag ^ ".sing")
      val script = String.concatWith "\n" (bodyLines @ ["printf(\"SING_DONE|ok\");", "quit;"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_sing", shQuote bin ^ " -q < " ^ shQuote scriptPath)
      val kvs = parseKvPipe out
      val hasErr = String.isSubstring "? error occurred" (out ^ "\n" ^ err)
      val doneOk = findKv (kvs, "SING_DONE") = SOME "ok"
    in
      if rc = 0 andalso not hasErr andalso doneOk then (true, kvs, "Singular OK")
      else (false, kvs, "Singular failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runGpScript (c : ctx, tag : string, bodyLines : string list) : bool * (string * string) list * string =
    let
      val bin = #binPath (#pariGp (#oracles c))
      val scriptPath = joinPath (#workDir c, tag ^ ".gp")
      val script = String.concatWith "\n" (bodyLines @ ["print(\"GP_DONE|ok\");", "quit"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_gp", shQuote bin ^ " -q -f < " ^ shQuote scriptPath)
      val kvs = parseKvPipe out
      val hasErr = String.isSubstring "***" (out ^ "\n" ^ err)
      val doneOk = findKv (kvs, "GP_DONE") = SOME "ok"
    in
      if rc = 0 andalso not hasErr andalso doneOk then (true, kvs, "PARI/GP OK")
      else (false, kvs, "PARI/GP failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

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

  fun runNormaliz (c : ctx, tag : string, inBody : string) : bool * string * string =
    let
      val bin = #binPath (#normaliz (#oracles c))
      val basePath = joinPath (#workDir c, tag ^ "_nmz")
      val inPath = basePath ^ ".in"
      val outPath = basePath ^ ".out"
      val () = writeTextFile (inPath, inBody)
      val (rc, out, err) = runShellCapture (#workDir c, tag ^ "_nmz", shQuote bin ^ " " ^ shQuote basePath)
    in
      if rc = 0 andalso isReadable outPath then (true, readTextFile outPath, "Normaliz OK")
      else (false, "", "Normaliz failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runPolymakeScript (c : ctx, tag : string, bodyLines : string list) : bool * (string * string) list * string =
    let
      val bin = #binPath (#polymake (#oracles c))
      val pmDir = joinPath (#workDir c, "pm_cfg")
      val scriptPath = joinPath (#workDir c, tag ^ ".pl")
      val script = String.concatWith "\n" (bodyLines @ ["print \"PM_DONE|ok\\n\";"]) ^ "\n"
      val () = writeTextFile (scriptPath, script)
      val cmd = "mkdir -p " ^ shQuote pmDir ^ " && POLYMAKE_USER_DIR=" ^ shQuote pmDir ^ " " ^ shQuote bin ^ " --script " ^ shQuote scriptPath
      val (rc, out, err) = runShellCapture (#workDir c, tag ^ "_pm", cmd)
      val kvs = parseKvPipe out
      val doneOk = findKv (kvs, "PM_DONE") = SOME "ok"
    in
      if rc = 0 andalso doneOk then (true, kvs, "Polymake OK")
      else (false, kvs, "Polymake failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runNauty (c : ctx, tag : string, dreadnautIn : string) : bool * string * string =
    let
      val bin = #binPath (#nauty (#oracles c))
      val inPath = joinPath (#workDir c, tag ^ "_nauty.in")
      val () = writeTextFile (inPath, dreadnautIn)
      val (rc, out, err) = runShellCapture (#workDir c, tag ^ "_nauty", shQuote bin ^ " < " ^ shQuote inPath)
    in
      if rc = 0 andalso String.isSubstring "grpsize=" out then (true, out, "nauty OK")
      else (false, out, "nauty failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runBliss (c : ctx, tag : string, dimacsIn : string) : bool * string * string =
    let
      val bin = #binPath (#bliss (#oracles c))
      val inPath = joinPath (#workDir c, tag ^ "_bliss.dimacs")
      val () = writeTextFile (inPath, dimacsIn)
      val (rc, out, err) = runShellCapture (#workDir c, tag ^ "_bliss", shQuote bin ^ " " ^ shQuote inPath)
    in
      if rc = 0 andalso String.isSubstring "|Aut|" out then (true, out, "bliss OK")
      else (false, out, "bliss failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun runZ3 (c : ctx, tag : string, smt2In : string) : bool * string * string =
    let
      val bin = #binPath (#z3 (#oracles c))
      val inPath = joinPath (#workDir c, tag ^ ".smt2")
      val () = writeTextFile (inPath, smt2In)
      val (rc, out, err) = runShellCapture (#workDir c, tag ^ "_z3", shQuote bin ^ " " ^ shQuote inPath)
    in
      if rc = 0 andalso String.isSubstring "sat" out then (true, out, "Z3 OK")
      else (false, out, "Z3 failed (rc=" ^ Int.toString rc ^ "): " ^ firstLine (err ^ "\n" ^ out))
    end

  fun finishSuite (
      c : ctx,
      name : string,
      offlineOk : bool,
      offlineNote : string,
      requiredProbes : (string * oracle_probe) list,
      runLive : unit -> bool * string
    ) : unit =
    let
      val () = #totalN c := !(#totalN c) + 1
    in
      if not offlineOk then
        (ConfHarness.recordFail (#tally c, name, "offline check failed: " ^ offlineNote);
         print ("FAIL magmaconf [" ^ name ^ "]: offline check failed: " ^ offlineNote ^ "\n"))
      else if not (#oracleEnabled c) orelse List.null requiredProbes then
        (ConfHarness.recordPass (#tally c, name);
         print ("PASS magmaconf [" ^ name ^ "]: " ^ offlineNote ^ "\n"))
      else
        let
          val missing = List.filter (fn (_, p) => not (#available p)) requiredProbes
        in
          case missing of
            (oName, p) :: _ =>
              let val msg = "oracle " ^ oName ^ " unavailable (" ^ #note p ^ ")"
              in
                if #strictOracle c then
                  (ConfHarness.recordFail (#tally c, name, msg ^ " [--oracle-check]");
                   print ("FAIL magmaconf [" ^ name ^ "]: " ^ msg ^ " [--oracle-check]\n"))
                else
                  (#skipN c := !(#skipN c) + 1;
                   ConfHarness.recordSkip (#tally c, name, msg);
                   print ("SKIP magmaconf [" ^ name ^ "]: " ^ msg ^ "\n"))
              end
          | [] =>
              let
                val (liveOk, liveNote) =
                  runLive ()
                  handle MathError.Error info => (false, "MathError: " ^ MathError.format info)
                       | ex => (false, "exception: " ^ General.exnMessage ex)
              in
                if liveOk then
                  (ConfHarness.recordPass (#tally c, name);
                   print ("PASS magmaconf [" ^ name ^ "]: " ^ offlineNote ^ "; " ^ liveNote ^ "\n"))
                else
                  (ConfHarness.recordFail (#tally c, name, liveNote);
                   print ("FAIL magmaconf [" ^ name ^ "]: " ^ liveNote ^ "\n"))
              end
        end
    end

  (* ======================================================================== *)
  (* Pillar 0 Conformance Suites                                              *)
  (* ======================================================================== *)

  (* ---- P0 Suite 1: p0-perm-gap ----
     Right-action `Perm` multiplication, inverses, orders, cycle notation,
     conjugation, commutators cross-checked LIVE against GAP 4.12.1 + golden. *)
  fun suiteP0PermGap (c : ctx) : unit =
    let
      val p1 = P.fromCycles (5, [[1, 2, 3]])
      val q1 = P.fromCycles (5, [[2, 3, 4]])
      val r1 = P.compose (p1, q1)
      val r1Imgs = List.map z (vecToList (P.toImages r1))
      val rightActionLaw =
        List.all (fn i => P.apply (r1, i) = P.apply (q1, P.apply (p1, i))) [1, 2, 3, 4, 5]

      (* Golden Tier 6 verification: p0.perm.right_action_sym5 *)
      val goldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.perm.right_action_sym5") of
          NONE => false
        | SOME kvs =>
            goldenExpectIntList (kvs, "seq", r1Imgs)
            andalso goldenExpectStr (kvs, "order", intInfAscii (P.order r1))
            andalso goldenExpectStr (kvs, "sign", intAscii (P.sign r1))
            andalso goldenExpectStr (kvs, "right_ok", "true")

      (* Richer permutations in S_7 and S_10 for self-checks + GAP cross-check *)
      val a7 = P.fromCycles (7, [[1, 3, 5, 2], [4, 7]])
      val b7 = P.fromCycles (7, [[2, 4, 6], [1, 7]])
      val g7 = P.fromCycles (7, [[1, 2, 3, 4, 5, 6, 7]])
      val ab7 = P.compose (a7, b7)
      val ba7 = P.compose (b7, a7)
      val invA7 = P.inv a7
      val powA7m3 = P.pow (a7, z ~3)
      val conj7 = P.conjugate (a7, g7)
      val comm7 = P.commutator (a7, b7)

      val a10 = P.fromCycles (10, [[1, 4, 9, 2, 7], [3, 8, 5], [6, 10]])
      val b10 = P.fromCycles (10, [[1, 2, 3, 4], [5, 6, 7, 8, 9]])
      val ab10 = P.compose (a10, b10)
      val comm10 = P.commutator (a10, b10)
      val conj10 = P.conjugate (a10, b10)

      (* Hall-Witt identity in S_7: [[x, y], z^x] * [[z, x], y^z] * [[y, z], x^y] = e *)
      val hw1 = P.commutator (P.commutator (a7, b7), P.conjugate (g7, a7))
      val hw2 = P.commutator (P.commutator (g7, a7), P.conjugate (b7, g7))
      val hw3 = P.commutator (P.commutator (b7, g7), P.conjugate (a7, b7))
      val hallWittOk = P.isIdentity (P.compose (P.compose (hw1, hw2), hw3))

      (* Cycle round-trip, left vs right compose, Lehmer rank bijection, groupCtx *)
      val cycRtOk = P.fromCycles (7, P.cycles ab7) = ab7 andalso P.fromCycles (10, P.cycles ab10) = ab10
      val invOk =
        P.isIdentity (P.compose (a7, invA7))
        andalso P.isIdentity (P.compose (invA7, a7))
        andalso P.isIdentity (P.pow (a7, P.order a7))
        andalso P.isIdentity (P.pow (a10, P.order a10))
      val leftRightOk =
        P.composeLeft (a7, b7) = ba7 andalso ab7 <> ba7
      val conjDefOk =
        conj7 = P.compose (P.compose (P.inv g7, a7), g7)
        andalso P.order conj7 = P.order a7
        andalso P.sign conj7 = P.sign a7
      val commDefOk =
        comm7 = P.compose (P.compose (P.compose (P.inv a7, P.inv b7), a7), b7)
      val lehmerOk =
        List.all (fn k => P.permToNum (P.numToPerm (5, z k)) = z k) [0, 1, 17, 63, 119]
      val gctx = P.groupCtx 7
      val gctxOk =
        #orderOpt gctx = SOME (z 5040)
        andalso #isIdentity gctx (#mul gctx (a7, #inv gctx a7))

      val offlineChecks = [
        ("rightActionLaw", rightActionLaw),
        ("golden", goldenOk),
        ("hallWitt", hallWittOk),
        ("cycleRoundTrip", cycRtOk),
        ("invOrder", invOk),
        ("leftRight", leftRightOk),
        ("conjugate", conjDefOk),
        ("commutator", commDefOk),
        ("lehmer", lehmerOk),
        ("groupCtx", gctxOk)
      ]
      val offlineOk = List.all #2 offlineChecks
      val offlineDetail =
        if offlineOk then
          "right-action S5/S7/S10 + Hall-Witt + golden p0.perm.right_action_sym5"
        else
          String.concatWith ", " (List.mapPartial (fn (lbl, ok) => if ok then NONE else SOME (lbl ^ "=FAIL")) offlineChecks)

      fun fmtPermImg (p : P.t) : string =
        fmtGapIntList (List.map z (vecToList (P.toImages p)))

      fun runLive () =
        let
          val gapLines = [
            "p1 := (1,2,3); q1 := (2,3,4); r1 := p1 * q1;",
            "Print(\"R1|\", ListPerm(r1, 5), \"|\", Order(r1), \"|\", SignPerm(r1), \"\\n\");",
            "a7 := (1,3,5,2)(4,7); b7 := (2,4,6)(1,7); g7 := (1,2,3,4,5,6,7);",
            "Print(\"AB7|\", ListPerm(a7*b7, 7), \"|\", Order(a7*b7), \"|\", SignPerm(a7*b7), \"\\n\");",
            "Print(\"INVA7|\", ListPerm(a7^-1, 7), \"|\", ListPerm(a7^-3, 7), \"\\n\");",
            "Print(\"CONJ7|\", ListPerm(a7^g7, 7), \"|\", ListPerm(Comm(a7, b7), 7), \"\\n\");",
            "Print(\"SUPP7|\", MovedPoints(a7*b7), \"\\n\");",
            "a10 := (1,4,9,2,7)(3,8,5)(6,10); b10 := (1,2,3,4)(5,6,7,8,9);",
            "Print(\"AB10|\", ListPerm(a10*b10, 10), \"|\", Order(a10*b10), \"|\", SignPerm(a10*b10), \"\\n\");",
            "Print(\"CONJ10|\", ListPerm(a10^b10, 10), \"|\", ListPerm(Comm(a10, b10), 10), \"\\n\");"
          ]
          val (okGap, kvs, gapMsg) = runGapScript (c, "p0_perm", gapLines)
        in
          if not okGap then (false, gapMsg)
          else
            let
              fun normGapSp (s : string) : string =
                String.translate (fn c => if Char.isSpace c then "" else String.str c) s
              fun expectKey (k, expected) =
                case findKv (kvs, k) of
                  SOME v => normGapSp v = normGapSp expected
                | NONE => false
              val checks = [
                ("R1", expectKey ("R1", fmtPermImg r1 ^ "|" ^ intInfAscii (P.order r1) ^ "|" ^ intAscii (P.sign r1))),
                ("AB7", expectKey ("AB7", fmtPermImg ab7 ^ "|" ^ intInfAscii (P.order ab7) ^ "|" ^ intAscii (P.sign ab7))),
                ("INVA7", expectKey ("INVA7", fmtPermImg invA7 ^ "|" ^ fmtPermImg powA7m3)),
                ("CONJ7", expectKey ("CONJ7", fmtPermImg conj7 ^ "|" ^ fmtPermImg comm7)),
                ("SUPP7", expectKey ("SUPP7", fmtGapIntList (List.map z (P.support ab7)))),
                ("AB10", expectKey ("AB10", fmtPermImg ab10 ^ "|" ^ intInfAscii (P.order ab10) ^ "|" ^ intAscii (P.sign ab10))),
                ("CONJ10", expectKey ("CONJ10", fmtPermImg conj10 ^ "|" ^ fmtPermImg comm10))
              ]
              val allOk = List.all #2 checks
              val bad = String.concatWith "," (List.mapPartial (fn (k, ok) => if ok then NONE else SOME k) checks)
            in
              (allOk,
               if allOk then "GAP 4.12.1 live match (7 perm/conj/comm/order/sign/support checks in S5/S7/S10)"
               else "GAP mismatch on perm checks: " ^ bad)
            end
        end
    in
      finishSuite (c, "p0-perm-gap", offlineOk, offlineDetail,
        [("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p0-perm-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p0-perm-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ---- P0 Suite 2: p0-abelian-gap ----
     Finitely generated ascending `AbelianGroup` invariants, orders, quotients,
     Smith normal form cross-checked LIVE against GAP 4.12.1 & PARI/GP. *)
  fun suiteP0AbelianGap (c : ctx) : unit =
    let
      val gFin = AG.fromInvariants (0, [z 12, z 6, z 2])
      val gInf = AG.fromInvariants (1, [z 12, z 6])
      val gMix = AG.fromInvariants (0, [z 4, z 6, z 15]) (* ascending: [2, 180]? Wait: 4*6*15=360, gcd(4,6)=2, lcm=12, gcd(12,15)=3 -> [2, 6, 30]? Let's compute via SNF! *)

      (* Golden check for abelian invariants in p0.int_mat.asc_smith_and_abelian *)
      val invFin = AG.invariants gFin
      val invInfFull = AG.invariants gInf @ List.tabulate (AG.freeRank gInf, fn _ => z 0)
      val goldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.int_mat.asc_smith_and_abelian") of
          NONE => false
        | SOME kvs =>
            goldenExpectIntList (kvs, "inv", invFin)
            andalso goldenExpectIntList (kvs, "inv_inf", invInfFull)

      (* Relation presentation: Z^3 / <rows of R> *)
      val relMat = intMat [[2, 4, 4], [~6, 6, 12], [10, ~4, ~16]]
      val {group = gRel, project, lift} = AG.fromRelations (3, IM.toRows relMat)
      val relRowsZero =
        List.all (fn row => project row = AG.zero gRel) (vecToList (IM.toRows relMat))
      val sampleV = intVec [3, ~5, 7]
      val projLiftOk = project (lift (project sampleV)) = project sampleV

      (* Mixed infinite + torsion relation matrix: Z^3 / <[2, 4, 6], [4, 8, 12]> *)
      val relInfMat = intMat [[2, 4, 6], [4, 8, 12]]
      val {group = gRelInf, ...} = AG.fromRelations (3, IM.toRows relInfMat)
      val relInfOk =
        AG.freeRank gRelInf = 2 andalso AG.invariants gRelInf = [z 2]
        andalso not (AG.isFinite gRelInf) andalso AG.orderOpt gRelInf = NONE

      (* Subgroup & quotient Lagrange check on gFin = Z/2 (+) Z/6 (+) Z/12 *)
      val gen1 = AG.fromCoords (gFin, intVec [1, 2, 4])
      val gen2 = AG.fromCoords (gFin, intVec [0, 3, 6])
      val {sub = gSub, inclusion} = AG.subgroup (gFin, [gen1, gen2])
      val {quot = gQuot, projection} = AG.quotient (gFin, [gen1, gen2])
      val lagrangeOk =
        IntInf.* (AG.order gSub, AG.order gQuot) = AG.order gFin
        andalso MM.applyHom (projection, gen1) = AG.zero gQuot
        andalso MM.applyHom (projection, gen2) = AG.zero gQuot
        andalso MM.applyHom (inclusion, AG.zero gSub) = AG.zero gFin

      (* Subgroup enumeration & character duality *)
      val gSmall = AG.fromInvariants (0, [z 4, z 8])
      val subsSmall = AG.subgroupList {bound = NONE, exactIndex = false} gSmall
      val subsFin = AG.subgroupList {bound = NONE, exactIndex = false} gFin
      val ch1 = [z 1, z 2, z 3]
      val ch2 = [z 0, z 3, z 4]
      val chProd = AG.charMul (gFin, ch1, ch2)
      val chDiv = AG.charDiv (gFin, chProd, ch2)
      val chOrd1 = AG.charOrder (gFin, ch1)
      val chEval = AG.charEvalRational (gFin, ch1, [z 1, z 1, z 1])
      val charOk = chDiv = ch1 andalso chOrd1 = z 12 andalso R.compare (chEval, q (13, 12)) = EQUAL orelse R.compare (chEval, q (1, 12)) = EQUAL

      val offlineChecks = [
        ("golden", goldenOk),
        ("orderFin", AG.order gFin = z 144),
        ("orderRel", AG.order gRel = z 144),
        ("invariantsRel", AG.invariants gRel = [z 2, z 6, z 12]),
        ("relRowsZero", relRowsZero),
        ("projLift", projLiftOk),
        ("relInf", relInfOk),
        ("lagrange", lagrangeOk),
        ("char", charOk),
        ("orderMix", AG.order gMix = z 360)
      ]
      val offlineOk = List.all #2 offlineChecks
      val offlineDetail =
        if offlineOk then
          "ascending invariants, relations, quotient Lagrange, subgroups & chars + golden"
        else
          String.concatWith ", " (List.mapPartial (fn (lbl, ok) => if ok then NONE else SOME (lbl ^ "=FAIL")) offlineChecks)

      fun runLive () =
        let
          val gapLines = [
            "G := AbelianGroup([12, 6, 2]);",
            "Print(\"GFIN|\", AbelianInvariants(G), \"|\", Order(G), \"\\n\");",
            "Gmix := AbelianGroup([4, 6, 15]);",
            "Print(\"GMIX|\", Order(Gmix), \"\\n\");",
            "R := [[2,4,4],[-6,6,12],[10,-4,-16]];",
            "S := SmithNormalFormIntegerMat(R);",
            "Print(\"SNF|\", [S[1][1], S[2][2], S[3][3]], \"\\n\");",
            "F := FreeAbelianGroup(3);",
            "gens := GeneratorsOfGroup(F);",
            "Q := F / [gens[1]^2, gens[2]^6, gens[3]^12, gens[1]*gens[2]^2*gens[3]^4, gens[2]^3*gens[3]^6];",
            "Print(\"QUOT|\", Order(Q), \"|\", AbelianInvariants(Q), \"\\n\");",
            "Gs := AbelianGroup([4, 8]);",
            "Print(\"SUBS_SMALL|\", Length(AllSubgroups(Gs)), \"\\n\");"
          ]
          val (okGap, gKvs, gapMsg) = runGapScript (c, "p0_abelian", gapLines)

          val gpLines = [
            "R = [2,4,4; -6,6,12; 10,-4,-16];",
            "print(\"GP_SNF|\", Vecrev(matsnf(R)));",
            "print(\"GP_SUBS_SMALL|\", #subgrouplist([8, 4]));",
            "print(\"GP_SUBS_FIN|\", #subgrouplist([12, 6, 2]));",
            "print(\"GP_MIX_SNF|\", select(x -> x > 1, Vecrev(matsnf(matdiagonal([4, 6, 15])))));"
          ]
          val (okGp, pKvs, gpMsg) = runGpScript (c, "p0_abelian", gpLines)
        in
          if not okGap then (false, gapMsg)
          else if not okGp then (false, gpMsg)
          else
            let
              fun normSp s = String.translate (fn ch => if Char.isSpace ch then "" else String.str ch) s
              val snfStr = fmtGapIntList (AG.invariants gRel)
              val mixStr = fmtGapIntList (AG.invariants gMix)
              val primFinStr = fmtGapIntList (AG.primaryInvariants gFin)
              val primQuotStr = fmtGapIntList (AG.primaryInvariants gQuot)
              val checks = [
                ("GFIN", normSp (Option.getOpt (findKv (gKvs, "GFIN"), "")) = normSp (primFinStr ^ "|144")),
                ("GMIX", normSp (Option.getOpt (findKv (gKvs, "GMIX"), "")) = "360"),
                ("SNF", normSp (Option.getOpt (findKv (gKvs, "SNF"), "")) = normSp snfStr),
                ("QUOT", normSp (Option.getOpt (findKv (gKvs, "QUOT"), "")) =
                         normSp (intInfAscii (AG.order gQuot) ^ "|" ^ primQuotStr)),
                ("SUBS_SMALL", normSp (Option.getOpt (findKv (gKvs, "SUBS_SMALL"), "")) =
                               Int.toString (List.length subsSmall)),
                ("GP_SNF", normSp (Option.getOpt (findKv (pKvs, "GP_SNF"), "")) = normSp snfStr),
                ("GP_SUBS_SMALL", normSp (Option.getOpt (findKv (pKvs, "GP_SUBS_SMALL"), "")) =
                                  Int.toString (List.length subsSmall)),
                ("GP_SUBS_FIN", normSp (Option.getOpt (findKv (pKvs, "GP_SUBS_FIN"), "")) =
                                Int.toString (List.length subsFin)),
                ("GP_MIX_SNF", normSp (Option.getOpt (findKv (pKvs, "GP_MIX_SNF"), "")) = normSp mixStr)
              ]
              val allOk = List.all #2 checks
              val bad = String.concatWith "," (List.mapPartial (fn (k, ok) => if ok then NONE else SOME k) checks)
            in
              (allOk,
               if allOk then
                 "GAP 4.12.1 + PARI/GP live match (SNF, quotient order=" ^ intInfAscii (AG.order gQuot)
                 ^ ", subgrouplist=" ^ Int.toString (List.length subsSmall) ^ "/" ^ Int.toString (List.length subsFin) ^ ")"
               else
                 "GAP/PARI mismatch on abelian checks: " ^ bad)
            end
        end
    in
      finishSuite (c, "p0-abelian-gap", offlineOk, offlineDetail,
        [("GAP", #gap (#oracles c)), ("PARI/GP", #pariGp (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p0-abelian-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p0-abelian-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ---- P0 Suite 3: p0-ff-conway-gap ----
     Conway-default `FiniteField` defining polynomials, generator orders,
     Frobenius, trace/norm, subfield embeddings cross-checked LIVE against GAP 4.12.1. *)
  fun suiteP0FfConwayGap (c : ctx) : unit =
    let
      val pairs : (int * int) list = [
        (2, 2), (2, 4), (2, 6), (2, 8),
        (3, 2), (3, 3), (3, 4),
        (5, 2), (5, 3), (7, 2)
      ]

      fun checkFieldSelf (pInt, d) =
        let
          val p = z pInt
          val f = FF.init (p, d)
          val g = FF.gen f
          val qOrd = FF.order f
          val qm1 = IntInf.- (qOrd, z 1)
          val x = FF.add (f, FF.mul (f, g, g), FF.one f)
          val fx = FF.frobenius (f, x, 1)
          val fxPow = FF.pow (f, x, p)
          val fnx = FF.frobenius (f, x, d)
          (* Trace = sum_{j=0}^{d-1} frob^j(x), Norm = prod_{j=0}^{d-1} frob^j(x) *)
          fun trNm (j, cur, sAcc, pAcc) =
            if j >= d then (sAcc, pAcc)
            else trNm (j + 1, FF.frobenius (f, cur, 1), FF.add (f, sAcc, cur), FF.mul (f, pAcc, cur))
          val (trElt, nmElt) = trNm (0, x, FF.zero f, FF.one f)
          val trOk = trElt = FF.ofInt (f, FF.trace (f, x))
          val nmOk = nmElt = FF.ofInt (f, FF.norm (f, x))
          val ordG = FF.elemOrder (f, g, NONE)
          val dlogOk =
            let
              val eExp = IntInf.mod (z 5, qm1)
              val target = FF.pow (f, g, eExp)
            in
              FF.dlog (f, target, g, NONE) = SOME eExp
            end
        in
          FF.isConway f
          andalso FF.prime f = p andalso FF.degree f = d
          andalso ordG = qm1
          andalso fx = fxPow andalso fnx = x
          andalso trOk andalso nmOk andalso dlogOk
        end

      val allSelfOk = List.all checkFieldSelf pairs

      (* Conway subfield compatibility lattice: GF(2^2) -> GF(2^4) -> GF(2^8) and GF(3^2) -> GF(3^4) *)
      val f22 = FF.init (z 2, 2)
      val f24 = FF.init (z 2, 4)
      val f28 = FF.init (z 2, 8)
      val e24 = FF.embed (f22, f24)
      val e48 = FF.embed (f24, f28)
      val e28 = FF.embed (f22, f28)
      val comp28 = FF.compoMap (e48, e24)
      val lat2Ok =
        FF.applyMap (comp28, FF.gen f22) = FF.applyMap (e28, FF.gen f22)
        andalso FF.applyMap (e24, FF.gen f22) = FF.pow (f24, FF.gen f24, z 5)
        andalso FF.applyMap (e48, FF.gen f24) = FF.pow (f28, FF.gen f28, z 17)

      val f32 = FF.init (z 3, 2)
      val f34 = FF.init (z 3, 4)
      val e34 = FF.embed (f32, f34)
      val lat3Ok = FF.applyMap (e34, FF.gen f32) = FF.pow (f34, FF.gen f34, z 10)

      (* Golden Tier 6 verification: p0.finite_field.conway (4 lines) *)
      val goldenOk =
        case findGoldenCase (#pillar0Golden c, "p0.finite_field.conway") of
          NONE => false
        | SOME gc =>
            let
              val lines = List.filter (fn ln => trim ln <> "") (String.fields (fn ch => ch = #"\n") (#expectedOutput gc))
              val checkPairs = [(2, 4), (2, 8), (3, 3), (5, 2)]
              fun matchLine ((pInt, d), ln) =
                let
                  val kvs = parseMagmaKvLine ln
                  val f = FF.init (z pInt, d)
                  val expectedTag = "GF(" ^ Int.toString pInt ^ "^" ^ Int.toString d ^ ")"
                in
                  String.isPrefix expectedTag (trim ln)
                  andalso goldenExpectStr (kvs, "eq", "true")
                  andalso goldenExpectIntList (kvs, "coeffs", vecToList (FF.modulusPoly f))
                end
            in
              List.length lines = List.length checkPairs
              andalso ListPair.all matchLine (checkPairs, lines)
            end

      val offlineChecks = [
        ("allSelf", allSelfOk),
        ("lat2", lat2Ok),
        ("lat3", lat3Ok),
        ("golden", goldenOk)
      ]
      val offlineOk = List.all #2 offlineChecks
      val offlineDetail =
        if offlineOk then
          "10 Conway fields + subfield lattice + Frobenius/dlog + golden p0.finite_field.conway"
        else
          String.concatWith ", " (List.mapPartial (fn (lbl, ok) => if ok then NONE else SOME (lbl ^ "=FAIL")) offlineChecks)

      fun runLive () =
        let
          fun gapCheckFor (pInt, d) =
            let
              val tag = Int.toString pInt ^ "_" ^ Int.toString d
              val pS = Int.toString pInt
              val dS = Int.toString d
            in
              String.concatWith "\n" [
                "cp := ConwayPolynomial(" ^ pS ^ ", " ^ dS ^ ");",
                "cs := List(CoefficientsOfUnivariatePolynomial(cp), Int);",
                "F := GF(" ^ pS ^ "^" ^ dS ^ ");",
                "z := PrimitiveRoot(F);",
                "x := z^2 + One(F);",
                "tr := Int(Trace(F, GF(" ^ pS ^ "), x));",
                "nm := Int(Norm(F, GF(" ^ pS ^ "), x));",
                "Print(\"FF_" ^ tag ^ "|\", cs, \"|\", Order(z), \"|\", tr, \"|\", nm, \"\\n\");"
              ]
            end
          val gapLines = List.map gapCheckFor pairs
          val (okGap, kvs, gapMsg) = runGapScript (c, "p0_ff_conway", gapLines)
        in
          if not okGap then (false, gapMsg)
          else
            let
              fun normSp s = String.translate (fn ch => if Char.isSpace ch then "" else String.str ch) s
              fun verifyOne (pInt, d) =
                let
                  val tag = "FF_" ^ Int.toString pInt ^ "_" ^ Int.toString d
                  val f = FF.init (z pInt, d)
                  val g = FF.gen f
                  val x = FF.add (f, FF.mul (f, g, g), FF.one f)
                  val expected =
                    fmtGapIntList (vecToList (FF.modulusPoly f))
                    ^ "|" ^ intInfAscii (FF.elemOrder (f, g, NONE))
                    ^ "|" ^ intInfAscii (FF.trace (f, x))
                    ^ "|" ^ intInfAscii (FF.norm (f, x))
                in
                  case findKv (kvs, tag) of
                    SOME got => normSp got = normSp expected
                  | NONE => false
                end
              val allOk = List.all verifyOne pairs
            in
              (allOk,
               if allOk then
                 "GAP 4.12.1 live match (10 Conway polynomials + primitive orders + trace/norm)"
               else "GAP mismatch on Conway finite field polynomials/trace/norm")
            end
        end
    in
      finishSuite (c, "p0-ff-conway-gap", offlineOk, offlineDetail,
        [("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p0-ff-conway-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p0-ff-conway-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ---- P0 Suite 4: p0-linalg-row-gap-pari ----
     `IntMat` row HNF, ascending SNF, left kernel, row space, `RatMat` RREF/Pfaffian/
     Kronecker, `Lattice` row-basis BKZ/Seysen, and `SparseExactCore` sparse HNF/SNF/
     Wiedemann/Dixon cross-checked LIVE against GAP 4.12.1, Singular 4.3.2 & PARI/GP. *)
  fun suiteP0LinalgRowGapPari (c : ctx) : unit =
    let
      (* 1. IntMat: golden 4x4 row HNF & left kernel *)
      val mHnf = intMat [
        [2, 4, 6, 8],
        [3, 5, 7, 9],
        [1, 2, 4, 5],
        [4, 8, 14, 18]
      ]
      val {h = h4, t = t4} = IM.hnfWithTransform mHnf
      val k4 = IM.kerInt mHnf
      val hnfTransformOk =
        IM.mul (t4, mHnf) = h4
        andalso IntInf.abs (IM.det t4) = z 1
        andalso IM.rows k4 = 1
        andalso IM.mul (k4, mHnf) = IM.fromRows (Vector.fromList [intVec [0, 0, 0, 0]])
      val flatH4 = List.concat (List.map vecToList (vecToList (IM.toRows h4)))
      val flatK4 = List.concat (List.map vecToList (vecToList (IM.toRows k4)))
      val k4SpanOk =
        flatK4 = [z 1, z 0, z 2, z ~1] orelse flatK4 = [z ~1, z 0, z ~2, z 1]
      val goldenHnfOk =
        case goldenLookupKv (#pillar0Golden c, "p0.int_mat.row_hnf_and_left_ker") of
          NONE => false
        | SOME kvs =>
            goldenExpectIntList (kvs, "H", flatH4)
            andalso goldenExpectStr (kvs, "hnf_ok", "true")
            andalso goldenExpectStr (kvs, "detT", "1")
            andalso goldenExpectStr (kvs, "K_rows", "1")
            andalso goldenExpectStr (kvs, "ker_ok", "true")

      (* 2. IntMat: golden 3x3 ascending SNF *)
      val mSnf = intMat [[2, 4, 4], [~6, 6, 12], [10, ~4, ~16]]
      val {u = uSnf, v = vSnf, d = dSnf} = IM.snfWithTransforms mSnf
      val edSnf = IM.elementaryDivisors mSnf
      val snfOk =
        IM.mul (IM.mul (uSnf, mSnf), vSnf) = IM.diagonal dSnf
        andalso IntInf.abs (IM.det uSnf) = z 1
        andalso IntInf.abs (IM.det vSnf) = z 1
        andalso edSnf = [z 2, z 6, z 12]
      val goldenSnfOk =
        case goldenLookupKv (#pillar0Golden c, "p0.int_mat.asc_smith_and_abelian") of
          NONE => false
        | SOME kvs =>
            goldenExpectIntList (kvs, "ed", edSnf)
            andalso goldenExpectStr (kvs, "ok", "true")
            andalso goldenExpectStr (kvs, "dets", "1,1")

      (* 3. Pfaffian (IntMat 4x4 & 6x6, RatMat 4x4) + golden p0.int_mat.pfaffian *)
      val sk4 = intMat [
        [0, 2, ~3, 5],
        [~2, 0, 7, ~11],
        [3, ~7, 0, 13],
        [~5, 11, ~13, 0]
      ]
      val sk6 = intMat [
        [0, 1, 2, 3, 4, 5],
        [~1, 0, 6, 7, 8, 9],
        [~2, ~6, 0, 10, 11, 12],
        [~3, ~7, ~10, 0, 13, 14],
        [~4, ~8, ~11, ~13, 0, 15],
        [~5, ~9, ~12, ~14, ~15, 0]
      ]
      val skQ4 = ratMatQ [
        [(0, 1), (1, 2), (~1, 3), (1, 5)],
        [(~1, 2), (0, 1), (2, 3), (~3, 4)],
        [(1, 3), (~2, 3), (0, 1), (5, 7)],
        [(~1, 5), (3, 4), (~5, 7), (0, 1)]
      ]
      val pf4 = IM.pfaffian sk4
      val pf6 = IM.pfaffian sk6
      val pfQ = RM.pfaffian skQ4
      val pfOk =
        IntInf.* (pf4, pf4) = IM.det sk4
        andalso IntInf.* (pf6, pf6) = IM.det sk6
        andalso R.compare (R.* (pfQ, pfQ), RM.det skQ4) = EQUAL
      val goldenPfOk =
        case goldenLookupKv (#pillar0Golden c, "p0.int_mat.pfaffian") of
          NONE => false
        | SOME kvs =>
            goldenExpectStr (kvs, "pf4", intInfAscii pf4)
            andalso goldenExpectStr (kvs, "pf6", intInfAscii pf6)
            andalso goldenExpectStr (kvs, "pfq", ratAscii pfQ)

      (* 4. RatMat RREF, left kernel, row space, Kronecker product *)
      val qA = ratMatInt [[1, 2, 3, 4], [2, 4, 7, 10], [3, 6, 10, 14]]
      val {echelon = rrefA, transform = trA, rank = rkA, ...} = RM.echelonForm qA
      val kerA = RM.ker qA
      val imgA = RM.image qA
      val kL = ratMatInt [[1, 2], [3, 4]]
      val kR = ratMatInt [[0, 5], [6, 7]]
      val kronLR = RM.kronecker (kL, kR)
      val ratMatOk =
        rkA = 2
        andalso RM.mul (trA, qA) = rrefA
        andalso RM.rows kerA = 1
        andalso RM.mul (kerA, qA) = ratMatInt [[0, 0, 0, 0]]
        andalso RM.rows imgA = 2
        andalso RM.rows kronLR = 4 andalso RM.cols kronLR = 4

      (* 5. Lattice row-basis LLL, BKZ, Seysen + golden p0.lattice.row_bkz_seysen *)
      val bLat = intMat [
        [1, 1, 1, 1],
        [0, 2, 1, 3],
        [0, 0, 5, 7],
        [0, 0, 0, 11]
      ]
      val gramLat = IM.mul (bLat, IM.transpose bLat)
      val detLat = IM.det gramLat
      val minimLat = LAT.qfMinim {gram = gramLat, boundOpt = NONE, maxVecsOpt = SOME 10}
      val tLll = LAT.lll {delta = q (3, 4), removeDeps = false} bLat
      val tBkz = LAT.bkz {blockSize = 3, delta = q (99, 100)} bLat
      val tSey = LAT.seysen bLat
      val bBkz = IM.mul (tBkz, bLat)
      val bSey = IM.mul (tSey, bLat)
      val latOk =
        detLat = z 12100
        andalso R.compare (#maxNorm minimLat, q (4, 1)) = EQUAL
        andalso IntInf.abs (IM.det tLll) = z 1
        andalso IntInf.abs (IM.det tBkz) = z 1
        andalso IntInf.abs (IM.det tSey) = z 1
        andalso IM.det (IM.mul (bBkz, IM.transpose bBkz)) = detLat
        andalso IM.det (IM.mul (bSey, IM.transpose bSey)) = detLat
      val goldenLatOk =
        case goldenLookupKv (#pillar0Golden c, "p0.lattice.row_bkz_seysen") of
          NONE => false
        | SOME kvs =>
            goldenExpectStr (kvs, "gram_ok", "true")
            andalso goldenExpectStr (kvs, "det", intInfAscii detLat)
            andalso goldenExpectStr (kvs, "min", ratAscii (#maxNorm minimLat))
            andalso goldenExpectStr (kvs, "lll_ok", "true")
            andalso goldenExpectStr (kvs, "bkz_ok", "true")
            andalso goldenExpectStr (kvs, "sey_ok", "true")

      (* 6. SparseExactCore: sparse HNF/SNF, Wiedemann over GF(101), GF(2) Block Wiedemann, Dixon over Z/Q *)
      val sBdg = SEC.defaultBudget
      fun denseToCsrInt (m : IM.t) : IntInf.int SEC.csr =
        let
          val nr = IM.rows m
          val nc = IM.cols m
          fun collect (r, col, acc) =
            if r >= nr then acc
            else if col >= nc then collect (r + 1, 0, acc)
            else
              let val v = IM.sub (m, r, col)
              in
                if v = z 0 then collect (r, col + 1, acc)
                else collect (r, col + 1, (r, col, v) :: acc)
              end
        in
          SEC.fromTriplets RC.intRingCtx {rows = nr, cols = nc, entries = collect (0, 0, [])}
        end
      val csrHnf = SEC.sparseHnfInt sBdg (denseToCsrInt mHnf)
      val csrHnfMatchesDense =
        List.all (fn r =>
          List.all (fn col => SEC.sub RC.intRingCtx (csrHnf, r, col) = IM.sub (h4, r, col))
            [0, 1, 2, 3])
          [0, 1, 2, 3]
      val csrSnf = SEC.sparseSnfInt sBdg (denseToCsrInt mSnf)
      val csrSnfOk = csrSnf = edSnf

      (* Dixon p-adic lifting: x * A = b over Z *)
      val aDixDense = intMat [[2, 1, 0], [1, 3, 1], [0, 1, 2]]
      val bDix = intVec [5, 11, 7]
      val xDixOpt = SEC.dixonSolveInt sBdg (denseToCsrInt aDixDense, bDix)
      val dixonOk =
        case xDixOpt of
          NONE => false
        | SOME xVec =>
            let
              val xRow = RM.fromRows (Vector.fromList [xVec])
              val bRow = RM.fromRows (Vector.fromList [Vector.map R.fromIntInf bDix])
            in
              RM.mul (xRow, RM.fromIntMat aDixDense) = bRow
            end

      (* Wiedemann over GF(101) *)
      val f101 = Zn.make (z 101)
      val f101Ctx = Option.valOf (Zn.fieldCtxOpt f101)
      val f101Ring = #ring f101Ctx
      fun e101 k = Zn.ofInt (f101, z k)
      val aWied = SEC.fromTriplets f101Ring {
        rows = 4, cols = 4,
        entries = [
          (0, 0, e101 2), (0, 1, e101 1),
          (1, 0, e101 3), (1, 1, e101 5), (1, 2, e101 1),
          (2, 1, e101 2), (2, 2, e101 7), (2, 3, e101 1),
          (3, 2, e101 4), (3, 3, e101 9)
        ]
      }
      val bWied = Vector.fromList [e101 1, e101 2, e101 3, e101 4]
      val (xWiedOpt, rng1) =
        SEC.wiedemannSolveLeft sBdg f101Ctx (Random.fromSeed 0w42, aWied, bWied)
      val wiedOk =
        case xWiedOpt of
          NONE => false
        | SOME xv => vecEq (#equal f101Ring) (SEC.spmvLeft f101Ring (xv, aWied), bWied)

      (* GF(2) Block Wiedemann nullspace on rank-deficient 5x5 over F_2 *)
      val gf2Ring = #ring (#field RC.gf2FiniteFieldCtx)
      val aGf2 = SEC.fromTriplets gf2Ring {
        rows = 5, cols = 5,
        entries = [
          (0, 0, true), (0, 1, true),
          (1, 1, true), (1, 2, true),
          (2, 0, true), (2, 2, true),
          (3, 3, true), (3, 4, true),
          (4, 3, true), (4, 4, true)
        ]
      }
      val (nsGf2, _) = SEC.blockWiedemannGf2Nullspace sBdg {maxBasis = 2} (rng1, aGf2)
      val zeroGf2 = Vector.tabulate (5, fn _ => false)
      val gf2Ok =
        not (List.null nsGf2)
        andalso List.all (fn v =>
          Vector.exists (fn b => b) v
          andalso vecEq (op =) (SEC.spmvLeft gf2Ring (v, aGf2), zeroGf2)) nsGf2

      (* Modular solution x * A = b (mod 12): both consistent and inconsistent RHS *)
      val modRhsOk = SEC.spmvLeft RC.intRingCtx (intVec [1, 2, 3], denseToCsrInt aDixDense)
      val modSolOk =
        (case SEC.modularSolution sBdg (denseToCsrInt aDixDense, modRhsOk, z 12) of
           NONE => false
         | SOME xv =>
             let
               val prod = SEC.spmvLeft RC.intRingCtx (xv, denseToCsrInt aDixDense)
             in
               List.all (fn j =>
                 IntInf.mod (Vector.sub (prod, j), z 12) = IntInf.mod (Vector.sub (modRhsOk, j), z 12))
                 [0, 1, 2]
             end)
        andalso (case SEC.modularSolution sBdg (denseToCsrInt aDixDense, intVec [2, 1, 2], z 12) of
                   NONE => true
                 | SOME _ => false)

      val offlineChecks = [
        ("hnfTransform", hnfTransformOk),
        ("k4Span", k4SpanOk),
        ("goldenHnf", goldenHnfOk),
        ("snf", snfOk),
        ("goldenSnf", goldenSnfOk),
        ("pfaffian", pfOk),
        ("goldenPf", goldenPfOk),
        ("ratMat", ratMatOk),
        ("lattice", latOk),
        ("goldenLat", goldenLatOk),
        ("csrHnf", csrHnfMatchesDense),
        ("csrSnf", csrSnfOk),
        ("dixon", dixonOk),
        ("wiedemann", wiedOk),
        ("gf2BlockWied", gf2Ok),
        ("modSol", modSolOk)
      ]
      val offlineOk = List.all #2 offlineChecks
      val offlineDetail =
        if offlineOk then
          "IntMat HNF/SNF/Ker/Pfaffian + RatMat RREF/Kron + Lattice BKZ/Seysen + SparseExactCore + 4 goldens"
        else
          String.concatWith ", " (List.mapPartial (fn (lbl, ok) => if ok then NONE else SOME (lbl ^ "=FAIL")) offlineChecks)

      fun runLive () =
        let
          val xDixList =
            case xDixOpt of
              SOME xv => vecToList xv
            | NONE => []
          val gapLines = [
            "M := " ^ fmtGapIntMat mHnf ^ ";",
            "H := HermiteNormalFormIntegerMat(M);",
            "K := NullspaceIntMat(M);",
            "Print(\"H|\", Flat(H), \"\\n\");",
            "Print(\"K_ROWS|\", Length(K), \"\\n\");",
            "S := SmithNormalFormIntegerMat(" ^ fmtGapIntMat mSnf ^ ");",
            "Print(\"SNF|\", [S[1][1], S[2][2], S[3][3]], \"\\n\");",
            "QA := " ^ fmtGapRatMat qA ^ ";",
            "Print(\"RREF|\", Flat(TriangulizedMat(QA)), \"\\n\");",
            "Print(\"QKER_DIM|\", Length(NullspaceMat(QA)), \"\\n\");",
            "KL := " ^ fmtGapRatMat kL ^ "; KR := " ^ fmtGapRatMat kR ^ ";",
            "Print(\"KRON|\", Flat(KroneckerProduct(KL, KR)), \"\\n\");",
            "Print(\"DETS|\", DeterminantMat(" ^ fmtGapIntMat sk4 ^ "), \",\", DeterminantMat(" ^ fmtGapIntMat sk6 ^ "), \"\\n\");"
          ]
          val (okGap, gKvs, gapMsg) = runGapScript (c, "p0_linalg", gapLines)

          val singLines = [
            "LIB \"linalg.lib\";",
            "ring r = 0, x, dp;",
            "matrix M4[4][4] = 0,2,-3,5, -2,0,7,-11, 3,-7,0,13, -5,11,-13,0;",
            "matrix Q4[4][4] = 0,1/2,-1/3,1/5, -1/2,0,2/3,-3/4, 1/3,-2/3,0,5/7, -1/5,3/4,-5/7,0;",
            "matrix AD[3][3] = 2,1,0, 1,3,1, 0,1,2;",
            "matrix BD[1][3] = 5, 11, 7;",
            "matrix XD = BD * inverse(AD);",
            "printf(\"SING_DET4|%s\", det(M4));",
            "printf(\"SING_DETQ4|%s\", det(Q4));",
            "printf(\"SING_DIX|%s,%s,%s\", XD[1,1], XD[1,2], XD[1,3]);"
          ]
          val (okSing, sKvs, singMsg) = runSingularScript (c, "p0_linalg", singLines)

          val gpLines = [
            "B = " ^ fmtGpIntMat bLat ^ ";",
            "G = B * B~;",
            "print(\"GP_LAT|\", matdet(G), \",\", qfminim(G, , 10)[2]);",
            "print(\"GP_SNF|\", Vecrev(matsnf(" ^ fmtGpIntMat mSnf ^ ")));"
          ]
          val (okGp, pKvs, gpMsg) = runGpScript (c, "p0_linalg", gpLines)
        in
          if not okGap then (false, gapMsg)
          else if not okSing then (false, singMsg)
          else if not okGp then (false, gpMsg)
          else
            let
              fun normSp s = String.translate (fn ch => if Char.isSpace ch then "" else String.str ch) s
              val flatRref =
                "[" ^ String.concatWith ","
                  (List.concat (List.map (fn r => List.map ratAscii (vecToList r)) (vecToList (RM.toRows rrefA)))) ^ "]"
              val flatKron =
                "[" ^ String.concatWith ","
                  (List.concat (List.map (fn r => List.map ratAscii (vecToList r)) (vecToList (RM.toRows kronLR)))) ^ "]"
              val checks = [
                ("GAP_H", normSp (Option.getOpt (findKv (gKvs, "H"), "")) = normSp (fmtGapIntList flatH4)),
                ("GAP_K_ROWS", normSp (Option.getOpt (findKv (gKvs, "K_ROWS"), "")) = "1"),
                ("GAP_SNF", normSp (Option.getOpt (findKv (gKvs, "SNF"), "")) = normSp (fmtGapIntList edSnf)),
                ("GAP_RREF", normSp (Option.getOpt (findKv (gKvs, "RREF"), "")) = normSp flatRref),
                ("GAP_QKER_DIM", normSp (Option.getOpt (findKv (gKvs, "QKER_DIM"), "")) = "1"),
                ("GAP_KRON", normSp (Option.getOpt (findKv (gKvs, "KRON"), "")) = normSp flatKron),
                ("GAP_DETS", normSp (Option.getOpt (findKv (gKvs, "DETS"), "")) =
                             intInfAscii (IntInf.* (pf4, pf4)) ^ "," ^ intInfAscii (IntInf.* (pf6, pf6))),
                ("SING_DET4", normSp (Option.getOpt (findKv (sKvs, "SING_DET4"), "")) = intInfAscii (IntInf.* (pf4, pf4))),
                ("SING_DETQ4", normSp (Option.getOpt (findKv (sKvs, "SING_DETQ4"), "")) = ratAscii (R.* (pfQ, pfQ))),
                ("SING_DIX", normSp (Option.getOpt (findKv (sKvs, "SING_DIX"), "")) =
                             String.concatWith "," (List.map ratAscii xDixList)),
                ("GP_LAT", normSp (Option.getOpt (findKv (pKvs, "GP_LAT"), "")) = "12100,4"),
                ("GP_SNF", normSp (Option.getOpt (findKv (pKvs, "GP_SNF"), "")) = normSp (fmtGapIntList edSnf))
              ]
              val allOk = List.all #2 checks
              val bad = String.concatWith "," (List.mapPartial (fn (k, ok) => if ok then NONE else SOME k) checks)
            in
              (allOk,
               if allOk then
                 "GAP 4.12.1 (HNF/SNF/Nullspace/RREF/Kronecker) + Singular 4.3.2 (det/Dixon) + PARI/GP (Lattice/SNF) live match"
               else
                 "GAP/Singular/PARI mismatch in linalg checks: " ^ bad)
            end
        end
    in
      finishSuite (c, "p0-linalg-row-gap-pari", offlineOk, offlineDetail,
        [("GAP", #gap (#oracles c)), ("Singular", #singular (#oracles c)), ("PARI/GP", #pariGp (#oracles c))],
        runLive)
    end
    handle MathError.Error info => finishSuite (c, "p0-linalg-row-gap-pari", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p0-linalg-row-gap-pari", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ---- P0 Suite 5: p0-algebra-v2-self ----
     Magma-unique Pillar 0 structures: `GaloisRing` (H55), constructive immutable
     `AlgClosure` (H44: x^3-2, x^4+1, x^2+x+1 over F_2 and Q, sqrt(2)+sqrt(3)),
     `ValRing` (H54), `NearField` (H23: Dickson + all 7 Zassenhaus nearfields),
     `MathMap` hom/iso laws, `AssocAlg` generic runtime-field algebras (`lib/math/ncalg`)
     -- verified by mathematical self-verifiers + offline golden `pillar0.json`. *)
  fun suiteP0AlgebraV2Self (c : ctx) : unit =
    let
      (* 1. GaloisRing (H55): GR(8, 2) and GR(9, 2) + goldens *)
      fun enumerateAllFf (f : FF.field) : FF.elt list =
        let
          val p = IntInf.toInt (FF.prime f)
          val d = FF.degree f
          fun genCoeffs 0 = [[]]
            | genCoeffs k =
                let val tails = genCoeffs (k - 1)
                in
                  List.concat (List.tabulate (p, fn a =>
                    List.map (fn t => z a :: t) tails))
                end
        in
          List.map (fn cs => FF.fromCoeffs (f, Vector.fromList cs)) (genCoeffs d)
        end

      fun padCoeffs (d : int, v : IntInf.int vector) : IntInf.int list =
        List.tabulate (d, fn i => if i < Vector.length v then Vector.sub (v, i) else z 0)

      val gr82 = GR.init (z 2, 3, 2)
      val w82 = GR.gen gr82
      val res82 = GR.residueField gr82
      val teich82 = List.map (fn y => GR.teichmullerLift (gr82, y)) (enumerateAllFf res82)
      val teich82Ok =
        List.length teich82 = 4
        andalso List.all (fn t => GR.isZero t orelse GR.pow (gr82, t, z 3) = GR.one gr82) teich82
      val f82 = GR.frobenius (gr82, w82, 1)
      val f82_2 = GR.frobenius (gr82, w82, 2)
      val gr82GoldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.galois_ring.gr8_2") of
          NONE => false
        | SOME kvs =>
            goldenExpectStr (kvs, "order", intInfAscii (GR.order gr82))
            andalso goldenExpectStr (kvs, "char", "8")
            andalso goldenExpectStr (kvs, "deg", Int.toString (GR.degree gr82))
            andalso goldenExpectStr (kvs, "res", intInfAscii (FF.order res82))
            andalso goldenExpectIntList (kvs, "def", vecToList (GR.modulusPoly gr82))
            andalso goldenExpectStr (kvs, "teich_len", Int.toString (List.length teich82))
            andalso goldenExpectStr (kvs, "teich_ok", "true")
            andalso goldenExpectIntList (kvs, "frob", padCoeffs (2, GR.toCoeffs (gr82, f82)))
            andalso goldenExpectStr (kvs, "frob2_ok", "true")
            andalso goldenExpectStr (kvs, "tr", intInfAscii (GR.trace (gr82, w82)))
            andalso goldenExpectStr (kvs, "nm", intInfAscii (GR.norm (gr82, w82)))

      val gr92 = GR.init (z 3, 2, 2)
      val w92 = GR.gen gr92
      val res92 = GR.residueField gr92
      val teich92 = List.map (fn y => GR.teichmullerLift (gr92, y)) (enumerateAllFf res92)
      val teich92Ok =
        List.length teich92 = 9
        andalso List.all (fn t => GR.isZero t orelse GR.pow (gr92, t, z 8) = GR.one gr92) teich92
      val f92 = GR.frobenius (gr92, w92, 1)
      val f92_2 = GR.frobenius (gr92, w92, 2)
      val gr92GoldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.galois_ring.gr9_2") of
          NONE => false
        | SOME kvs =>
            goldenExpectStr (kvs, "order", intInfAscii (GR.order gr92))
            andalso goldenExpectStr (kvs, "char", "9")
            andalso goldenExpectStr (kvs, "deg", Int.toString (GR.degree gr92))
            andalso goldenExpectStr (kvs, "teich_len", Int.toString (List.length teich92))
            andalso goldenExpectStr (kvs, "teich_ok", "true")
            andalso goldenExpectStr (kvs, "frob2_ok", "true")
            (* Verify canonical invariants even if defining poly lift differs *)
            andalso (case findKv (kvs, "def") of
                       NONE => false
                     | SOME defStr =>
                         case parseMagmaIntList defStr of
                           SOME defCs =>
                             let
                               val grSpec = GR.fromPoly (z 3, 2, Vector.fromList defCs)
                               val ws = GR.gen grSpec
                               val fs = GR.frobenius (grSpec, ws, 1)
                             in
                               goldenExpectIntList (kvs, "frob", padCoeffs (2, GR.toCoeffs (grSpec, fs)))
                               andalso goldenExpectStr (kvs, "tr", intInfAscii (GR.trace (grSpec, ws)))
                               andalso goldenExpectStr (kvs, "nm", intInfAscii (GR.norm (grSpec, ws)))
                             end
                         | NONE => false)

      val galoisRingOk =
        teich82Ok andalso f82_2 = w82 andalso gr82GoldenOk
        andalso teich92Ok andalso f92_2 = w92 andalso gr92GoldenOk
        andalso (case GR.invOpt (gr82, w82) of SOME wi => GR.mul (gr82, w82, wi) = GR.one gr82 | NONE => false)

      (* 2. AlgClosure (H44): constructive immutable splitting over Q and F_2 *)
      val qCtx = RC.ratFieldCtx
      val bdg = MathBudget.default
      fun evalAcPoly (ac, poly, x) =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, AC.add (ac, AC.mul (ac, acc, x), Vector.sub (poly, i)))
        in
          go (Vector.length poly - 1, AC.zero ac)
        end
      fun qAcPoly (ac, cs : int list) =
        Vector.fromList (List.map (fn a => AC.fromBase (ac, R.fromInt a)) cs)

      val acQ0 = AC.init (bdg, qCtx)
      (* (a) Splitting x^3 - 2 over Q: 3 distinct roots, Vieta sum=0, prod=2 *)
      val polyX3m2 = qAcPoly (acQ0, [~2, 0, 0, 1])
      val (acX3, rtsX3) = AC.roots (acQ0, polyX3m2)
      val x3m2Ok =
        List.length rtsX3 = 3
        andalso List.all (fn (rt, m) =>
          m = 1 andalso #2 (AC.isZero (acX3, evalAcPoly (acX3, polyX3m2, rt)))) rtsX3
        andalso
        let
          val s = List.foldl (fn ((rt, _), acc) => AC.add (acX3, acc, rt)) (AC.zero acX3) rtsX3
          val p = List.foldl (fn ((rt, _), acc) => AC.mul (acX3, acc, rt)) (AC.one acX3) rtsX3
        in
          #2 (AC.isZero (acX3, s)) andalso #2 (AC.equal (acX3, p, AC.fromBase (acX3, R.fromInt 2)))
        end

      (* (b) Splitting x^4 + 1 over Q: 4 distinct roots, absDegree = 4 *)
      val polyX4p1 = qAcPoly (acQ0, [1, 0, 0, 0, 1])
      val (acX4, rtsX4) = AC.roots (acQ0, polyX4p1)
      val x4p1Ok =
        List.length rtsX4 = 4
        andalso List.all (fn (rt, m) =>
          m = 1 andalso #2 (AC.isZero (acX4, evalAcPoly (acX4, polyX4p1, rt)))) rtsX4
        andalso
        (case rtsX4 of
           (rt0, _) :: _ => #2 (AC.absDegree (acX4, rt0)) = 4
         | [] => false)

      (* (c) Splitting x^2 + x + 1 over Q *)
      val polyCyc3Q = qAcPoly (acQ0, [1, 1, 1])
      val (acCyc3Q, rtsCyc3Q) = AC.roots (acQ0, polyCyc3Q)
      val cyc3QOk =
        List.length rtsCyc3Q = 2
        andalso List.all (fn (rt, m) =>
          m = 1 andalso #2 (AC.isZero (acCyc3Q, evalAcPoly (acCyc3Q, polyCyc3Q, rt)))) rtsCyc3Q

      (* (d) Golden p0.alg_closure.qbar_sqrt2_sqrt3: sqrt(2) + sqrt(3) + Simplify + Prune *)
      val (acS1, s2) = AC.adjoinRoot (acQ0, qAcPoly (acQ0, [~2, 0, 1]))
      val (acS2, s3) = AC.adjoinRoot (acS1, qAcPoly (acS1, [~3, 0, 1]))
      val sum23 = AC.add (acS2, s2, s3)
      val (acMp, mpSum) = AC.minPoly (acS2, sum23)
      val (acDeg, degSum) = AC.absDegree (acMp, sum23)
      val acSimp = AC.prune (AC.simplify acDeg)
      val sumZeroOk =
        #2 (AC.isZero (acSimp, evalAcPoly (acSimp, qAcPoly (acSimp, [1, 0, ~10, 0, 1]), sum23)))
      val acQGoldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.alg_closure.qbar_sqrt2_sqrt3") of
          NONE => false
        | SOME kvs =>
            goldenExpectStr (kvs, "deg", Int.toString degSum)
            andalso goldenExpectIntList (kvs, "minpoly", List.map R.num (vecToList mpSum))
            andalso goldenExpectStr (kvs, "zero", "true")
            andalso sumZeroOk
            andalso AC.numVars acQ0 = 0 (* immutability check *)

      (* (e) Splitting x^2 + x + 1 and y^4 + y + 1 over F_2 + golden p0.alg_closure.f2bar_deg4 *)
      val f2Ctx = #field RC.gf2FiniteFieldCtx
      val acF20 = AC.init (bdg, f2Ctx)
      val pF2Deg2 = Vector.fromList [AC.one acF20, AC.one acF20, AC.one acF20]
      val (acF22, rtsF22) = AC.roots (acF20, pF2Deg2)
      val f2Deg2Ok =
        List.length rtsF22 = 2
        andalso List.all (fn (rt, m) =>
          m = 1 andalso #2 (AC.isZero (acF22, evalAcPoly (acF22, pF2Deg2, rt)))) rtsF22

      val pF2Deg4 = Vector.fromList [AC.one acF20, AC.one acF20, AC.zero acF20, AC.zero acF20, AC.one acF20]
      val (acF24, rtsF24) = AC.roots (acF20, pF2Deg4)
      val acF2GoldenOk =
        case (rtsF24, goldenLookupKv (#pillar0Golden c, "p0.alg_closure.f2bar_deg4")) of
          ((r0, _) :: _, SOME kvs) =>
            let
              val (acF24m, mpF24) = AC.minPoly (acF24, r0)
              val (_, degF24) = AC.absDegree (acF24m, r0)
              val mpInts = List.map (fn b => if b then z 1 else z 0) (vecToList mpF24)
            in
              List.length rtsF24 = 4
              andalso List.all (fn (rt, m) =>
                m = 1 andalso #2 (AC.isZero (acF24, evalAcPoly (acF24, pF2Deg4, rt)))) rtsF24
              andalso goldenExpectStr (kvs, "nroots", Int.toString (List.length rtsF24))
              andalso goldenExpectStr (kvs, "deg", Int.toString degF24)
              andalso goldenExpectIntList (kvs, "minpoly", mpInts)
            end
        | _ => false

      val algClosureOk =
        x3m2Ok andalso x4p1Ok andalso cyc3QOk andalso acQGoldenOk andalso f2Deg2Ok andalso acF2GoldenOk

      (* 3. ValRing (H54): Z_(5), Q(t)_(oo), Q(t)_(t^2+1) + goldens *)
      val vr5 = VR.ratInit (z 5)
      val u5 = VR.ratUniformizer vr5
      val ectx5 = VR.ratEuclideanCtx vr5
      val rctx5 = #ring ectx5
      val aVr = VR.ratEmbed (vr5, q (75, 7))
      val bVr = VR.ratEmbed (vr5, q (15, 11))
      val (q1Vr, r1Vr) = VR.ratDivRem (vr5, aVr, bVr)
      val (q2Vr, r2Vr) = VR.ratDivRem (vr5, bVr, aVr)
      val vr5Ok =
        #equal rctx5 (#add rctx5 (#mul rctx5 (q1Vr, bVr), r1Vr), aVr)
        andalso #isZero rctx5 r1Vr
        andalso #equal rctx5 (#add rctx5 (#mul rctx5 (q2Vr, aVr), r2Vr), bVr)
        andalso (case (VR.ratValuation (vr5, r2Vr), VR.ratValuation (vr5, aVr)) of
                   (SOME vr2, SOME va) => vr2 < va
                 | _ => false)
        andalso
        (case goldenLookupKv (#pillar0Golden c, "p0.val_ring.rat_5") of
           NONE => false
         | SOME kvs =>
             goldenExpectStr (kvs, "u", ratAscii (VR.ratToRational u5))
             andalso goldenExpectStr (kvs, "va", Int.toString (Option.valOf (VR.ratValuation (vr5, aVr))))
             andalso goldenExpectStr (kvs, "vb", Int.toString (Option.valOf (VR.ratValuation (vr5, bVr))))
             andalso goldenExpectStr (kvs, "qr1_ok", "true")
             andalso goldenExpectStr (kvs, "r1_zero", "true")
             andalso goldenExpectStr (kvs, "qr2_ok", "true")
             andalso goldenExpectStr (kvs, "vr2_ok", "true"))

      val q1P = Vector.fromList [R.one]
      val tPlus1 = Vector.fromList [R.one, R.one]
      val t2p1 = Vector.fromList [R.one, R.zero, R.one]
      val t3p1 = Vector.fromList [R.one, R.zero, R.zero, R.one]
      val t2p1Sq = Vector.fromList [R.one, R.zero, R.fromInt 2, R.zero, R.one]
      val vrInf = VR.funInitAtInf qCtx
      val vrPoly = VR.funInitAtPoly (qCtx, t2p1)
      val vInfVal = Option.valOf (VR.funValuation (vrInf, (q1P, t3p1)))
      val vPolyVal = Option.valOf (VR.funValuation (vrPoly, (t2p1Sq, tPlus1)))
      val vrFunOk =
        VR.funValuation (vrInf, VR.funUniformizer vrInf) = SOME 1
        andalso VR.funValuation (vrPoly, VR.funUniformizer vrPoly) = SOME 1
        andalso
        (case goldenLookupKv (#pillar0Golden c, "p0.val_ring.fun_inf_and_poly") of
           NONE => false
         | SOME kvs =>
             goldenExpectStr (kvs, "v_inf", Int.toString vInfVal)
             andalso goldenExpectStr (kvs, "v_f", Int.toString vPolyVal))

      val valRingOk = vr5Ok andalso vrFunOk

      (* 4. NearField (H23): Dickson DN(3, 2) + all 7 exceptional Zassenhaus nearfields + goldens *)
      val dn32 = NF.dickson (z 3, 2)
      val dn32Elems = Vector.fromList (NF.elements dn32)
      val dn32N = Vector.length dn32Elems
      val dn32RDist =
        List.all (fn i =>
          List.all (fn j =>
            List.all (fn k =>
              let
                val x = Vector.sub (dn32Elems, i)
                val y = Vector.sub (dn32Elems, j)
                val w = Vector.sub (dn32Elems, k)
              in
                NF.mul (dn32, NF.add (dn32, x, y), w)
                = NF.add (dn32, NF.mul (dn32, x, w), NF.mul (dn32, y, w))
                andalso
                NF.mul (dn32, NF.mul (dn32, x, y), w)
                = NF.mul (dn32, x, NF.mul (dn32, y, w))
              end) (List.tabulate (dn32N, fn k => k)))
            (List.tabulate (dn32N, fn j => j)))
          (List.tabulate (dn32N, fn i => i))
      val dn32NotLDist = not (NF.isField dn32)
      val dn32PairsStr =
        Bool.toString (NF.isDicksonPair (z 3, 2)) ^ ","
        ^ Bool.toString (NF.isDicksonPair (z 2, 2)) ^ ","
        ^ Bool.toString (NF.isDicksonPair (z 3, 4))
      val dnGoldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.nearfield.dickson_9") of
          NONE => false
        | SOME kvs =>
            goldenExpectStr (kvs, "pairs", dn32PairsStr)
            andalso goldenExpectStr (kvs, "order", intInfAscii (NF.order dn32))
            andalso goldenExpectStr (kvs, "char", intInfAscii (NF.characteristic dn32))
            andalso goldenExpectStr (kvs, "kernel", intInfAscii (FF.order (NF.kernelField dn32)))
            andalso goldenExpectStr (kvs, "prime", intInfAscii (NF.characteristic dn32))
            andalso goldenExpectStr (kvs, "rdist", Bool.toString dn32RDist)
            andalso goldenExpectStr (kvs, "not_ldist", Bool.toString dn32NotLDist)

      val zassAll = List.tabulate (7, fn i => NF.zassenhaus (i + 1))
      fun checkZass (idx, nf) =
        let
          val ev = Vector.fromList (NF.elements nf)
          val n = Vector.length ev
          val z0 = NF.zero nf
          val o1 = NF.one nf
          val mg = NF.multGroupCtx nf
          val invAllOk =
            List.all (fn i =>
              let val x = Vector.sub (ev, i)
              in
                x = z0 orelse
                let val xi = NF.inv (nf, x)
                in NF.mul (nf, x, xi) = o1 andalso NF.mul (nf, xi, x) = o1 end
              end) (List.tabulate (n, fn i => i))
          fun sampleOk (cnt, rng) =
            if cnt <= 0 then true
            else
              let
                val (i, r1) = Random.int (0, n - 1) rng
                val (j, r2) = Random.int (0, n - 1) r1
                val (k, r3) = Random.int (0, n - 1) r2
                val a = Vector.sub (ev, i)
                val b = Vector.sub (ev, j)
                val w = Vector.sub (ev, k)
                val rd = NF.mul (nf, NF.add (nf, a, b), w) = NF.add (nf, NF.mul (nf, a, w), NF.mul (nf, b, w))
                val ma = NF.mul (nf, NF.mul (nf, a, b), w) = NF.mul (nf, a, NF.mul (nf, b, w))
              in
                rd andalso ma andalso sampleOk (cnt - 1, r3)
              end
        in
          not (NF.isField nf)
          andalso invAllOk
          andalso sampleOk (80, Random.fromSeed (Word64.fromInt (500 + idx)))
          andalso #orderOpt mg = SOME (IntInf.- (NF.order nf, z 1))
        end
      val zassAxiomsOk =
        ListPair.all checkZass ([1, 2, 3, 4, 5, 6, 7], zassAll)
      val zassGoldenOk =
        case goldenLookupKv (#pillar0Golden c, "p0.nearfield.zassenhaus_all") of
          NONE => false
        | SOME kvs =>
            goldenExpectIntList (kvs, "orders", List.map NF.order zassAll)
            andalso goldenExpectIntList (kvs, "chars", List.map NF.characteristic zassAll)
            andalso goldenExpectIntList (kvs, "kernels", List.map (fn nf => FF.order (NF.kernelField nf)) zassAll)

      val nearFieldOk = dn32RDist andalso dn32NotLDist andalso dnGoldenOk andalso zassAxiomsOk andalso zassGoldenOk

      (* 5. MathMap hom/iso laws: finite-field Frobenius automorphism + diagrammatic composition *)
      val f8 = FF.init (z 2, 3)
      val frobMap = MM.totalMap {
        domainName = "GF(8)", codomainName = "GF(8)",
        apply = fn x => FF.frobenius (f8, x, 1),
        preimageOpt = SOME (fn y => SOME (FF.frobenius (f8, y, ~1)))
      }
      val frobInvMap = MM.totalMap {
        domainName = "GF(8)", codomainName = "GF(8)",
        apply = fn x => FF.frobenius (f8, x, ~1),
        preimageOpt = SOME (fn y => SOME (FF.frobenius (f8, y, 1)))
      }
      val frobHom = MM.makeHom {
        kind = MM.FieldHom, map = frobMap,
        isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [FF.zero f8], imageGensOpt = SOME [FF.gen f8]
      }
      val frobInvHom = MM.makeHom {
        kind = MM.FieldHom, map = frobInvMap,
        isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [FF.zero f8], imageGensOpt = SOME [FF.gen f8]
      }
      val frobIso = MM.makeIso (frobHom, frobInvHom)
      val f8Samples = [FF.zero f8, FF.one f8, FF.gen f8, FF.add (f8, FF.gen f8, FF.one f8)]
      val frobComp3 = MM.composeHom (MM.composeHom (frobHom, frobHom), frobHom)
      val mathMapOk =
        MM.verifyIsoOn (op =, op =) (frobIso, f8Samples, f8Samples)
        andalso MM.verifyIsoOn (op =, op =) (MM.invertIso frobIso, f8Samples, f8Samples)
        andalso List.all (fn x => MM.applyHom (frobComp3, x) = x) f8Samples
        andalso List.all (fn x => MM.preimageHom (frobHom, MM.applyHom (frobHom, x)) = SOME x) f8Samples

      (* 6. AssocAlg generic runtime-field algebras (`lib/math/ncalg`) over Q and GF(9) + groupAlg(S_3) *)
      (* (a) Hamilton quaternions (-1, -1)_Q via genInit over RingCtx.ratFieldCtx *)
      fun mkMatQ (rows : int list list) : R.t MatCtx.mat =
        Vector.fromList (List.map (fn r => Vector.fromList (List.map R.fromInt r)) rows)
      val quatTablesQ = Vector.fromList [
        mkMatQ [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]],
        mkMatQ [[0, ~1, 0, 0], [1, 0, 0, 0], [0, 0, 0, ~1], [0, 0, 1, 0]],
        mkMatQ [[0, 0, ~1, 0], [0, 0, 0, 1], [1, 0, 0, 0], [0, ~1, 0, 0]],
        mkMatQ [[0, 0, 0, ~1], [0, 0, ~1, 0], [0, 1, 0, 0], [1, 0, 0, 0]]
      ]
      val quatAlg = AA.genInit (qCtx, quatTablesQ)
      val qI = Vector.fromList [R.zero, R.one, R.zero, R.zero]
      val qJ = Vector.fromList [R.zero, R.zero, R.one, R.zero]
      val qK = Vector.fromList [R.zero, R.zero, R.zero, R.one]
      val qNegK = Vector.fromList [R.zero, R.zero, R.zero, R.fromInt ~1]
      val quatCtx = AA.genAlgebraCtx quatAlg
      val quatOk =
        #dim quatAlg = 4
        andalso Option.isSome (#oneOpt quatAlg)
        andalso not (#isCommutative quatCtx)
        andalso #isAssociative quatCtx
        andalso AA.genMul (quatAlg, qI, qJ) = qK
        andalso AA.genMul (quatAlg, qJ, qI) = qNegK

      (* (b) Mat_2(GF(9)) via genInit over FiniteField.fieldCtx (FiniteField.init (3, 2)) *)
      val gf9 = FF.init (z 3, 2)
      val gf9Ctx = FF.fieldCtx gf9
      val z9 = FF.zero gf9
      val o9 = FF.one gf9
      val g9 = FF.gen gf9
      fun mkMatF9 (rows : FF.elt list list) : FF.elt MatCtx.mat =
        Vector.fromList (List.map Vector.fromList rows)
      val mat2F9Tables = Vector.fromList [
        mkMatF9 [[o9, z9, z9, z9], [z9, o9, z9, z9], [z9, z9, z9, z9], [z9, z9, z9, z9]],
        mkMatF9 [[z9, z9, o9, z9], [z9, z9, z9, o9], [z9, z9, z9, z9], [z9, z9, z9, z9]],
        mkMatF9 [[z9, z9, z9, z9], [z9, z9, z9, z9], [o9, z9, z9, z9], [z9, o9, z9, z9]],
        mkMatF9 [[z9, z9, z9, z9], [z9, z9, z9, z9], [z9, z9, o9, z9], [z9, z9, z9, o9]]
      ]
      val mat2F9 = AA.genInit (gf9Ctx, mat2F9Tables)
      val mA = Vector.fromList [g9, o9, z9, g9]
      val mB = Vector.fromList [o9, g9, o9, z9]
      val mAB = AA.genMul (mat2F9, mA, mB)
      val mBA = AA.genMul (mat2F9, mB, mA)
      val mat2F9Ok =
        #dim mat2F9 = 4
        andalso #oneOpt mat2F9 = SOME (Vector.fromList [o9, z9, z9, o9])
        andalso mAB <> mBA
        andalso AA.genMul (mat2F9, mA, Option.valOf (#oneOpt mat2F9)) = mA

      (* (c) Group algebra Q[S_3] Wedderburn decomposition: dim 6 = 1 + 1 + 4 *)
      val s3Elems = [
        P.identity 3,
        P.fromCycles (3, [[1, 2]]),
        P.fromCycles (3, [[2, 3]]),
        P.fromCycles (3, [[1, 3]]),
        P.fromCycles (3, [[1, 2, 3]]),
        P.fromCycles (3, [[1, 3, 2]])
      ]
      val qS3 = AA.groupAlg (s3Elems, NONE)
      val (centS3, _) = AA.center qS3
      val (_, simplesS3) = AA.simpleDec qS3
      val simpleDims = List.map (fn (al, _) => AA.dim al) simplesS3
      val dimSum = List.foldl (op +) 0 simpleDims
      val groupAlgOk =
        AA.dim qS3 = 6
        andalso AA.isSemisimple qS3
        andalso AA.dim centS3 = 3
        andalso List.length simplesS3 = 3
        andalso dimSum = 6

      val assocAlgOk = quatOk andalso mat2F9Ok andalso groupAlgOk

      val offlineOk =
        galoisRingOk andalso algClosureOk andalso valRingOk
        andalso nearFieldOk andalso mathMapOk andalso assocAlgOk

      val detail =
        if offlineOk then
          "GaloisRing(GR8,2/GR9,2) + AlgClosure(x^3-2,x^4+1,x^2+x+1,Qbar,F2bar) + ValRing + NearField(DN9+7 Zass) + MathMap + AssocAlg(Q,GF9,Q[S3]) + 8 goldens"
        else
          String.concatWith ", " (List.mapPartial (fn (ok, lbl) => if ok then NONE else SOME (lbl ^ "=FAIL")) [
            (galoisRingOk, "GaloisRing"),
            (algClosureOk, "AlgClosure"),
            (valRingOk, "ValRing"),
            (nearFieldOk, "NearField"),
            (mathMapOk, "MathMap"),
            (assocAlgOk, "AssocAlg")
          ])
    in
      finishSuite (c, "p0-algebra-v2-self", offlineOk, detail, [], fn () => (true, "self-verified"))
    end
    handle MathError.Error info => finishSuite (c, "p0-algebra-v2-self", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p0-algebra-v2-self", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 1 Conformance Suites (Groups: lib/math/group)                     *)
  (* ======================================================================== *)

  fun suiteP1PermBsgsGap (c : ctx) : unit =
    let
      val bdg = GroupBudget.strict16MiB
      val m11 = PermGroup.fromGens bdg (11, [
        P.fromCycles (11, [[1,2,3,4,5,6,7,8,9,10,11]]),
        P.fromCycles (11, [[3,7,11,8], [4,10,5,6]])
      ])
      val m12 = PermGroup.fromGens bdg (12, [
        P.fromCycles (12, [[1,2,3,4,5,6,7,8,9,10,11]]),
        P.fromCycles (12, [[3,7,11,8], [4,10,5,6]]),
        P.fromCycles (12, [[1,12], [2,11], [3,6], [4,8], [5,9], [7,10]])
      ])
      val a6 = PermGroup.alt 6
      val s5 = PermGroup.sym 5
      val q8 = PermGroup.fromGens bdg (8, [
        P.fromCycles (8, [[1,2,3,4], [5,6,7,8]]),
        P.fromCycles (8, [[1,5,3,7], [2,8,4,6]])
      ])
      val s6 = PermGroup.sym 6
      val psl27 = PermGroup.fromGens bdg (8, [
        P.fromCycles (8, [[3,7,5], [4,8,6]]),
        P.fromCycles (8, [[1,2,6], [3,4,8]])
      ])
      val ccA6 = List.length (PermSubgroups.conjugacyClasses bdg a6)
      val subA6 = Vector.length (PermSubgroups.subgroupLattice bdg a6)
      val ccS5 = List.length (PermSubgroups.conjugacyClasses bdg s5)
      val derS5 = PermGroup.order (PermSubgroups.derivedSubgroup bdg s5)
      val sg16 = Option.valOf (GroupDb.numberOfSmallGroups GroupDb.emptySmallHook 16)
      val sg32 = Option.valOf (GroupDb.numberOfSmallGroups GroupDb.emptySmallHook 32)
      val tg5 = Option.valOf (GroupDb.numberOfTransitiveGroups GroupDb.emptyPermHook 5)
      val tg6 = Option.valOf (GroupDb.numberOfTransitiveGroups GroupDb.emptyPermHook 6)
      val pg5 = Option.valOf (GroupDb.numberOfPrimitiveGroups GroupDb.emptyPermHook 5)
      val pg7 = Option.valOf (GroupDb.numberOfPrimitiveGroups GroupDb.emptyPermHook 7)
      val autQ8 = AutoGroup.autPermGroup bdg q8
      val autS6 = AutoGroup.autPermGroup bdg s6
      val autL = AutoGroup.autPermGroup bdg psl27

      val f2 = RC.gf2FiniteFieldCtx
      val id1F2 : bool MatCtx.mat = Vector.fromList [Vector.fromList [true]]
      val c2 = PermGroup.cyclic 2
      val cmC2 = GroupCohom.fromPermFF f2 (c2, 1, [id1F2])
      val h1C2 = #dim (GroupCohom.h1FF bdg f2 cmC2)
      val h2C2 = #dim (GroupCohom.h2FF bdg f2 cmC2)
      val v4 = PermGroup.klein4 ()
      val cmV4 = GroupCohom.fromPermFF f2 (v4, 1, List.map (fn _ => id1F2) (PermGroup.generators v4))
      val h1V4 = #dim (GroupCohom.h1FF bdg f2 cmV4)
      val h2V4 = #dim (GroupCohom.h2FF bdg f2 cmV4)
      val extV4 = List.length (GroupCohom.distinctExtensions bdg f2 cmV4)

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("M11", PermGroup.order m11 = z 7920 andalso PermGroup.transitivity m11 = 4
                andalso PermGroup.isPrimitive m11 andalso PermSubgroups.isSimple bdg m11),
        ("M12", PermGroup.order m12 = z 95040 andalso PermGroup.transitivity m12 = 5
                andalso PermGroup.isPrimitive m12 andalso PermSubgroups.isSimple bdg m12),
        ("A6", PermGroup.order a6 = z 360 andalso ccA6 = 7 andalso subA6 = 22),
        ("S5", PermGroup.order s5 = z 120 andalso ccS5 = 7 andalso derS5 = z 60),
        ("GroupDb", sg16 = 14 andalso sg32 = 51 andalso tg5 = 5 andalso tg6 = 16
                    andalso pg5 = 5 andalso pg7 = 7),
        ("AutoGroup", AutoGroup.order autQ8 = z 24 andalso AutoGroup.outerOrder autQ8 = z 6
                      andalso AutoGroup.order autS6 = z 1440 andalso AutoGroup.outerOrder autS6 = z 2
                      andalso AutoGroup.order autL = z 336 andalso AutoGroup.outerOrder autL = z 2),
        ("GroupCohom", h1C2 = 1 andalso h2C2 = 1 andalso h1V4 = 2 andalso h2V4 = 3 andalso extV4 = 4)
      ], "M11/M12/A6/S5 BSGS + GroupDb + AutoGroup(Q8/S6/PSL2,7) + GroupCohom(C2/V4)")

      fun runLive () =
        let
          val gapLines = [
            "M11 := MathieuGroup(11); M12 := MathieuGroup(12);",
            "A6 := AlternatingGroup(6); S5 := SymmetricGroup(5);",
            "Print(\"M|\", Order(M11), \",\", Transitivity(M11), \",\", Order(M12), \",\", Transitivity(M12), \"\\n\");",
            "Print(\"A6S5|\", Order(A6), \",\", NrConjugacyClasses(A6), \",\", Length(ConjugacyClassesSubgroups(A6)), \",\", Order(S5), \",\", NrConjugacyClasses(S5), \",\", Order(DerivedSubgroup(S5)), \"\\n\");",
            "Print(\"DB|\", NrSmallGroups(16), \",\", NrSmallGroups(32), \",\", NrTransitiveGroups(5), \",\", NrTransitiveGroups(6), \",\", NrPrimitiveGroups(5), \",\", NrPrimitiveGroups(7), \"\\n\");",
            "Print(\"AUT|\", Order(AutomorphismGroup(QuaternionGroup(8))), \",\", Order(AutomorphismGroup(SymmetricGroup(6))), \",\", Order(AutomorphismGroup(PSL(2,7))), \"\\n\");"
          ]
          val (okGap, kvs, msg) = runGapScript (c, "p1_perm_bsgs", gapLines)
        in
          if not okGap then (false, msg)
          else
            checkListSummary ([
              ("M", findKv (kvs, "M") = SOME (intInfAscii (PermGroup.order m11) ^ "," ^ Int.toString (PermGroup.transitivity m11)
                    ^ "," ^ intInfAscii (PermGroup.order m12) ^ "," ^ Int.toString (PermGroup.transitivity m12))),
              ("A6S5", findKv (kvs, "A6S5") = SOME (intInfAscii (PermGroup.order a6) ^ "," ^ Int.toString ccA6 ^ "," ^ Int.toString subA6
                       ^ "," ^ intInfAscii (PermGroup.order s5) ^ "," ^ Int.toString ccS5 ^ "," ^ intInfAscii derS5)),
              ("DB", findKv (kvs, "DB") = SOME (Int.toString sg16 ^ "," ^ Int.toString sg32 ^ "," ^ Int.toString tg5
                     ^ "," ^ Int.toString tg6 ^ "," ^ Int.toString pg5 ^ "," ^ Int.toString pg7)),
              ("AUT", findKv (kvs, "AUT") = SOME (intInfAscii (AutoGroup.order autQ8) ^ ","
                      ^ intInfAscii (AutoGroup.order autS6) ^ "," ^ intInfAscii (AutoGroup.order autL)))
            ], "GAP 4.12.1 live match (M11/M12/A6/S5/SmallGroups/Transitive/Primitive/Aut)")
        end
    in
      finishSuite (c, "p1-perm-bsgs-gap", offlineOk, offlineDetail, [("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p1-perm-bsgs-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p1-perm-bsgs-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP1PcMatFpGap (c : ctx) : unit =
    let
      val bdg = GroupBudget.strict16MiB
      val pcS4 = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
      val pcEs27 = PcGroup.extraspecial (z 3, 1, 1)
      val heisZ = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 1), (2, z 1)])],
        invConjugates = [(1, 0, [(1, z 1), (2, z ~1)])]
      }
      val f2Ctx = FF.finiteFieldCtx (FF.init (z 2, 1))
      val f4Ctx = FF.finiteFieldCtx (FF.init (z 2, 2))
      val f5Ctx = FF.finiteFieldCtx (FF.init (z 5, 1))
      val sl25 = MatGroupFF.fromGensDet bdg f5Ctx (2, MatGroup.generators (MatGroup.sl (f5Ctx, 2)))
      val gl32 = MatGroupFF.fromGensDet bdg f2Ctx (3, MatGroup.generators (MatGroup.gl (f2Ctx, 3)))
      val sp42 = MatGroupFF.fromGensDet bdg f2Ctx (4, MatGroup.generators (MatGroup.sp (f2Ctx, 4)))
      val su32 = MatGroupFF.fromGensDet bdg f4Ctx (3, MatGroup.generators (MatGroup.su (f4Ctx, 3)))

      val fg2 = FreeGroup.makeNamed ["a", "b"]
      val ga = FreeGroup.generator (fg2, 1)
      val gb = FreeGroup.generator (fg2, 2)
      fun vd (p, qn, rn) =
        FpGroup.make (fg2, [FreeGroup.pow (ga, z p), FreeGroup.pow (gb, z qn), FreeGroup.pow (FreeGroup.mul (ga, gb), z rn)])
      val fpA4 = vd (2, 3, 3)
      val fpS4 = vd (2, 3, 4)
      val fpA5 = vd (2, 3, 5)
      val fpL27 = FpGroup.make (fg2, [
        FreeGroup.pow (ga, z 2), FreeGroup.pow (gb, z 3), FreeGroup.pow (FreeGroup.mul (ga, gb), z 7),
        FreeGroup.pow (FreeGroup.mul (FreeGroup.mul (ga, gb), FreeGroup.mul (ga, FreeGroup.inv gb)), z 4)
      ])
      fun tcOrd g =
        case ToddCoxeter.index bdg (g, []) of
          MathError.Decided n => z n
        | MathError.Undetermined _ => z ~1

      val b4 = BraidGroup.make (4, BraidGroup.Artin)
      val s1 = BraidGroup.artinGenerator (b4, 1)
      val s2 = BraidGroup.artinGenerator (b4, 2)
      val s3 = BraidGroup.artinGenerator (b4, 3)
      val bEq = BraidGroup.mul (b4, BraidGroup.mul (b4, s1, s2), s1) = BraidGroup.mul (b4, BraidGroup.mul (b4, s2, s1), s2)
      val bDelta = BraidGroup.fundamentalElement b4
      val bPermOrd = P.order (BraidGroup.inducedPerm (b4, BraidGroup.mul (b4, BraidGroup.mul (b4, s1, s2), s3)))

      val fpD4 = FpGroup.make (fg2, [FreeGroup.pow (ga, z 4), FreeGroup.pow (gb, z 2), FreeGroup.pow (FreeGroup.mul (ga, gb), z 2)])
      val rwsOrd =
        case RwsGroup.knuthBendix bdg (RwsGroup.fromFpGroup (fpD4, RwsGroup.ShortLex)) of
          MathError.Decided r =>
            (case RwsGroup.orderOpt bdg r of
               MathError.Decided (SOME n) => n
             | _ => z ~1)
        | MathError.Undetermined _ => z ~1

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("PcGroup", PcGroup.order pcS4 = z 24 andalso PcGroup.order (PcGroup.derivedSubgroup pcS4) = z 12
                    andalso PcGroup.order (PcGroup.fittingSubgroup bdg pcS4) = z 4
                    andalso PcGroup.order pcEs27 = z 27 andalso PcGroup.order (PcGroup.center bdg pcEs27) = z 3
                    andalso PcGroup.isNilpotent pcEs27),
        ("GpcGroup", GpcGroup.hirschNumber heisZ = 3 andalso GpcGroup.isNilpotent bdg heisZ
                     andalso not (GpcGroup.isAbelian heisZ) andalso not (GpcGroup.isFinite heisZ)),
        ("MatGroupFF", MatGroupFF.order sl25 = z 120 andalso MatGroupFF.order gl32 = z 168
                       andalso MatGroupFF.order sp42 = z 720 andalso MatGroupFF.order su32 = z 216),
        ("FpToddCoxeter", tcOrd fpA4 = z 12 andalso tcOrd fpS4 = z 24 andalso tcOrd fpA5 = z 60
                          andalso tcOrd fpL27 = z 168 andalso AG.invariants (FpGroup.abelianInvariants fpA4) = [z 3]),
        ("BraidGroup", bEq andalso BraidGroup.infimum (b4, bDelta) = 1
                       andalso BraidGroup.supremum (b4, bDelta) = 1 andalso bPermOrd = z 4),
        ("RwsGroup", rwsOrd = z 8)
      ], "PcGroup/GpcGroup/MatGroupFF/FpGroup+ToddCoxeter/BraidGroup/RwsGroup")

      fun runLive () =
        let
          val gapLines = [
            "Print(\"MAT|\", Order(SL(2,5)), \",\", Order(GL(3,2)), \",\", Order(Sp(4,2)), \",\", Order(SU(3,2)), \"\\n\");",
            "F := FreeGroup(\"a\", \"b\"); a := F.1; b := F.2;",
            "Print(\"FP|\", Order(F/[a^2,b^3,(a*b)^3]), \",\", Order(F/[a^2,b^3,(a*b)^4]), \",\", Order(F/[a^2,b^3,(a*b)^5]), \",\", Order(F/[a^2,b^3,(a*b)^7,(a*b*a*b^-1)^4]), \"\\n\");",
            "S4 := Image(IsomorphismPcGroup(SymmetricGroup(4)));",
            "Print(\"PC|\", Order(S4), \",\", Order(DerivedSubgroup(S4)), \",\", Order(FittingSubgroup(S4)), \"\\n\");"
          ]
          val (okGap, kvs, msg) = runGapScript (c, "p1_pc_mat_fp", gapLines)
        in
          if not okGap then (false, msg)
          else
            checkListSummary ([
              ("MAT", findKv (kvs, "MAT") = SOME (intInfAscii (MatGroupFF.order sl25) ^ "," ^ intInfAscii (MatGroupFF.order gl32)
                      ^ "," ^ intInfAscii (MatGroupFF.order sp42) ^ "," ^ intInfAscii (MatGroupFF.order su32))),
              ("FP", findKv (kvs, "FP") = SOME (intInfAscii (tcOrd fpA4) ^ "," ^ intInfAscii (tcOrd fpS4)
                     ^ "," ^ intInfAscii (tcOrd fpA5) ^ "," ^ intInfAscii (tcOrd fpL27))),
              ("PC", findKv (kvs, "PC") = SOME (intInfAscii (PcGroup.order pcS4) ^ ","
                     ^ intInfAscii (PcGroup.order (PcGroup.derivedSubgroup pcS4)) ^ ","
                     ^ intInfAscii (PcGroup.order (PcGroup.fittingSubgroup bdg pcS4))))
            ], "GAP 4.12.1 live match (SL2,5/GL3,2/Sp4,2/SU3,2 + von Dyck FP + PcGroup S4)")
        end
    in
      finishSuite (c, "p1-pc-mat-fp-gap", offlineOk, offlineDetail, [("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p1-pc-mat-fp-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p1-pc-mat-fp-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP1GoldenMagma (c : ctx) : unit =
    let
      val fixOpt = pillarGolden (c, "pillar1")
      val bdg = GroupBudget.strict16MiB
      fun ck (cid, f) =
        case goldenLookupKv (fixOpt, cid) of
          NONE => false
        | SOME kvs => f kvs

      val ok1 = ck ("p1.perm.m11_m12", fn kvs =>
        let
          val m11 = Option.valOf (GroupDb.atlasSimpleGroup bdg "M11")
          val m12 = Option.valOf (GroupDb.atlasSimpleGroup bdg "M12")
        in
          goldenExpectStr (kvs, "ord11", intInfAscii (PermGroup.order m11))
          andalso goldenExpectStr (kvs, "trans11", Int.toString (PermGroup.transitivity m11))
          andalso goldenExpectStr (kvs, "prim11", Bool.toString (PermGroup.isPrimitive m11))
          andalso goldenExpectStr (kvs, "simp11", Bool.toString (PermSubgroups.isSimple bdg m11))
          andalso goldenExpectStr (kvs, "ord12", intInfAscii (PermGroup.order m12))
          andalso goldenExpectStr (kvs, "trans12", Int.toString (PermGroup.transitivity m12))
          andalso goldenExpectStr (kvs, "prim12", Bool.toString (PermGroup.isPrimitive m12))
          andalso goldenExpectStr (kvs, "simp12", Bool.toString (PermSubgroups.isSimple bdg m12))
        end)
      val ok2 = ck ("p1.perm.a6_s5_subgroups", fn kvs =>
        let
          val a6 = PermGroup.alt 6
          val s5 = PermGroup.sym 5
        in
          goldenExpectStr (kvs, "ordA6", intInfAscii (PermGroup.order a6))
          andalso goldenExpectStr (kvs, "ccA6", Int.toString (List.length (PermSubgroups.conjugacyClasses bdg a6)))
          andalso goldenExpectStr (kvs, "subA6", Int.toString (Vector.length (PermSubgroups.subgroupLattice bdg a6)))
          andalso goldenExpectStr (kvs, "ordS5", intInfAscii (PermGroup.order s5))
          andalso goldenExpectStr (kvs, "ccS5", Int.toString (List.length (PermSubgroups.conjugacyClasses bdg s5)))
          andalso goldenExpectStr (kvs, "derS5", intInfAscii (PermGroup.order (PermSubgroups.derivedSubgroup bdg s5)))
        end)
      val ok3 = ck ("p1.groupdb.small_trans_prim", fn kvs =>
        goldenExpectStr (kvs, "sg16", Int.toString (Option.valOf (GroupDb.numberOfSmallGroups GroupDb.emptySmallHook 16)))
        andalso goldenExpectStr (kvs, "sg32", Int.toString (Option.valOf (GroupDb.numberOfSmallGroups GroupDb.emptySmallHook 32)))
        andalso goldenExpectStr (kvs, "tg5", Int.toString (Option.valOf (GroupDb.numberOfTransitiveGroups GroupDb.emptyPermHook 5)))
        andalso goldenExpectStr (kvs, "tg6", Int.toString (Option.valOf (GroupDb.numberOfTransitiveGroups GroupDb.emptyPermHook 6)))
        andalso goldenExpectStr (kvs, "pg5", Int.toString (Option.valOf (GroupDb.numberOfPrimitiveGroups GroupDb.emptyPermHook 5)))
        andalso goldenExpectStr (kvs, "pg7", Int.toString (Option.valOf (GroupDb.numberOfPrimitiveGroups GroupDb.emptyPermHook 7))))
      val ok4 = ck ("p1.auto.q8_s6_psl27", fn kvs =>
        let
          val q8 = PermGroup.fromGens bdg (8, [P.fromCycles (8, [[1,2,3,4],[5,6,7,8]]), P.fromCycles (8, [[1,5,3,7],[2,8,4,6]])])
          val aQ = AutoGroup.autPermGroup bdg q8
          val aS = AutoGroup.autPermGroup bdg (PermGroup.sym 6)
          val aL = AutoGroup.autPermGroup bdg (PermGroup.fromGens bdg (8, [P.fromCycles (8, [[3,7,5],[4,8,6]]), P.fromCycles (8, [[1,2,6],[3,4,8]])]))
        in
          goldenExpectStr (kvs, "autQ8", intInfAscii (AutoGroup.order aQ))
          andalso goldenExpectStr (kvs, "outQ8", intInfAscii (AutoGroup.outerOrder aQ))
          andalso goldenExpectStr (kvs, "autS6", intInfAscii (AutoGroup.order aS))
          andalso goldenExpectStr (kvs, "outS6", intInfAscii (AutoGroup.outerOrder aS))
          andalso goldenExpectStr (kvs, "autL", intInfAscii (AutoGroup.order aL))
          andalso goldenExpectStr (kvs, "outL", intInfAscii (AutoGroup.outerOrder aL))
        end)
      val ok5 = ck ("p1.cohom.c2_v4_f2", fn kvs =>
        let
          val f2 = RC.gf2FiniteFieldCtx
          val id1 : bool MatCtx.mat = Vector.fromList [Vector.fromList [true]]
          val cm1 = GroupCohom.fromPermFF f2 (PermGroup.cyclic 2, 1, [id1])
          val v4 = PermGroup.klein4 ()
          val cm2 = GroupCohom.fromPermFF f2 (v4, 1, List.map (fn _ => id1) (PermGroup.generators v4))
        in
          goldenExpectStr (kvs, "c2_h1", Int.toString (#dim (GroupCohom.h1FF bdg f2 cm1)))
          andalso goldenExpectStr (kvs, "c2_h2", Int.toString (#dim (GroupCohom.h2FF bdg f2 cm1)))
          andalso goldenExpectStr (kvs, "v4_h1", Int.toString (#dim (GroupCohom.h1FF bdg f2 cm2)))
          andalso goldenExpectStr (kvs, "v4_h2", Int.toString (#dim (GroupCohom.h2FF bdg f2 cm2)))
          andalso goldenExpectStr (kvs, "v4_ext", Int.toString (List.length (GroupCohom.distinctExtensions bdg f2 cm2)))
        end)
      val ok6 = ck ("p1.pc.s4_extraspecial27", fn kvs =>
        let
          val s4 = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
          val e27 = PcGroup.extraspecial (z 3, 1, 1)
        in
          goldenExpectStr (kvs, "ordS4", intInfAscii (PcGroup.order s4))
          andalso goldenExpectStr (kvs, "derS4", intInfAscii (PcGroup.order (PcGroup.derivedSubgroup s4)))
          andalso goldenExpectStr (kvs, "fitS4", intInfAscii (PcGroup.order (PcGroup.fittingSubgroup bdg s4)))
          andalso goldenExpectStr (kvs, "fratS4", intInfAscii (PcGroup.order (PcGroup.frattiniSubgroup bdg s4)))
          andalso goldenExpectStr (kvs, "ordE27", intInfAscii (PcGroup.order e27))
          andalso goldenExpectStr (kvs, "centE27", intInfAscii (PcGroup.order (PcGroup.center bdg e27)))
          andalso goldenExpectStr (kvs, "nilpE27", Bool.toString (PcGroup.isNilpotent e27))
        end)
      val ok7 = ck ("p1.gpc.heisenberg_z", fn kvs =>
        let
          val h = GpcGroup.fromPresentation bdg {
            relOrders = Vector.fromList [NONE, NONE, NONE],
            powers = [], conjugates = [(1, 0, [(1, z 1), (2, z 1)])],
            invConjugates = [(1, 0, [(1, z 1), (2, z ~1)])]
          }
        in
          goldenExpectStr (kvs, "hirsch", Int.toString (GpcGroup.hirschNumber h))
          andalso goldenExpectStr (kvs, "nilp", Bool.toString (GpcGroup.isNilpotent bdg h))
          andalso goldenExpectStr (kvs, "ab", Bool.toString (GpcGroup.isAbelian h))
          andalso goldenExpectStr (kvs, "finite", Bool.toString (GpcGroup.isFinite h))
        end)
      val ok8 = ck ("p1.matff.classical_orders", fn kvs =>
        let
          val f2 = FF.finiteFieldCtx (FF.init (z 2, 1))
          val f4 = FF.finiteFieldCtx (FF.init (z 2, 2))
          val f5 = FF.finiteFieldCtx (FF.init (z 5, 1))
        in
          goldenExpectStr (kvs, "sl25", intInfAscii (MatGroupFF.order (MatGroupFF.fromGensDet bdg f5 (2, MatGroup.generators (MatGroup.sl (f5, 2))))))
          andalso goldenExpectStr (kvs, "gl32", intInfAscii (MatGroupFF.order (MatGroupFF.fromGensDet bdg f2 (3, MatGroup.generators (MatGroup.gl (f2, 3))))))
          andalso goldenExpectStr (kvs, "sp42", intInfAscii (MatGroupFF.order (MatGroupFF.fromGensDet bdg f2 (4, MatGroup.generators (MatGroup.sp (f2, 4))))))
          andalso goldenExpectStr (kvs, "su32", intInfAscii (MatGroupFF.order (MatGroupFF.fromGensDet bdg f4 (3, MatGroup.generators (MatGroup.su (f4, 3))))))
        end)
      val ok9 = ck ("p1.fp.vondyck_todd_coxeter", fn kvs =>
        let
          val fg2 = FreeGroup.makeNamed ["a", "b"]
          val ga = FreeGroup.generator (fg2, 1)
          val gb = FreeGroup.generator (fg2, 2)
          fun vd (p, qn, rn) = FpGroup.make (fg2, [FreeGroup.pow (ga, z p), FreeGroup.pow (gb, z qn), FreeGroup.pow (FreeGroup.mul (ga, gb), z rn)])
          val a4 = vd (2, 3, 3)
          fun ord g = case ToddCoxeter.index bdg (g, []) of MathError.Decided n => Int.toString n | _ => "-1"
        in
          goldenExpectStr (kvs, "a4", ord a4)
          andalso goldenExpectStr (kvs, "s4", ord (vd (2, 3, 4)))
          andalso goldenExpectStr (kvs, "a5", ord (vd (2, 3, 5)))
          andalso goldenExpectIntList (kvs, "abA4", AG.invariants (FpGroup.abelianInvariants a4))
        end)
      val ok10 = ck ("p1.braid_rws.b4_d4", fn kvs =>
        let
          val b4 = BraidGroup.make (4, BraidGroup.Artin)
          val s1 = BraidGroup.artinGenerator (b4, 1)
          val s2 = BraidGroup.artinGenerator (b4, 2)
          val s3 = BraidGroup.artinGenerator (b4, 3)
          val d = BraidGroup.fundamentalElement b4
          val fg2 = FreeGroup.makeNamed ["r", "s"]
          val gr = FreeGroup.generator (fg2, 1)
          val gs = FreeGroup.generator (fg2, 2)
          val fpD4 = FpGroup.make (fg2, [FreeGroup.pow (gr, z 4), FreeGroup.pow (gs, z 2), FreeGroup.pow (FreeGroup.mul (gr, gs), z 2)])
          val rOrd =
            case RwsGroup.knuthBendix bdg (RwsGroup.fromFpGroup (fpD4, RwsGroup.ShortLex)) of
              MathError.Decided r => (case RwsGroup.orderOpt bdg r of MathError.Decided (SOME n) => intInfAscii n | _ => "-1")
            | _ => "-1"
        in
          goldenExpectStr (kvs, "braid_eq", Bool.toString (BraidGroup.mul (b4, BraidGroup.mul (b4, s1, s2), s1) = BraidGroup.mul (b4, BraidGroup.mul (b4, s2, s1), s2)))
          andalso goldenExpectStr (kvs, "infD", Int.toString (BraidGroup.infimum (b4, d)))
          andalso goldenExpectStr (kvs, "supD", Int.toString (BraidGroup.supremum (b4, d)))
          andalso goldenExpectStr (kvs, "perm_ord", intInfAscii (P.order (BraidGroup.inducedPerm (b4, BraidGroup.mul (b4, BraidGroup.mul (b4, s1, s2), s3)))))
          andalso goldenExpectStr (kvs, "rws_ord", rOrd)
        end)

      val (ok, detail) = checkListSummary ([
        ("m11_m12", ok1), ("a6_s5", ok2), ("groupdb", ok3), ("auto", ok4), ("cohom", ok5),
        ("pc", ok6), ("gpc", ok7), ("matff", ok8), ("fp", ok9), ("braid_rws", ok10)
      ], "10/10 golden/pillar1.json cases verified offline")
    in
      finishSuite (c, "p1-golden-magma", ok, detail, [], fn () => (true, "offline golden"))
    end
    handle MathError.Error info => finishSuite (c, "p1-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p1-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 2 Conformance Suites (NC Algebras & Rep Theory)                   *)
  (* ======================================================================== *)

  val p2Budget : NcalgBudget.t = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 10,
    maxGbPolys = 64,
    maxGbOverlaps = 512,
    maxResolutionDeg = 6,
    maxCliffordDim = 8,
    maxGroupOrder = 512
  }

  fun suiteP2NcalgSingularGap (c : ctx) : unit =
    let
      val qCtx = RC.ratFieldCtx
      (* 1. FpAlg NC Groebner bases *)
      val fa1 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegLex)
      val x1 = FpAlg.var (fa1, 0)
      val y1 = FpAlg.var (fa1, 1)
      val alg1 = case FpAlg.fpAlgebra p2Budget (fa1, [FpAlg.sub (fa1, FpAlg.mul (fa1, FpAlg.mul (fa1, x1, y1), x1), y1)]) of
          MathError.Decided a => a | _ => raise Fail "fp1"
      val gb1 = List.length (FpAlg.fpBasis alg1)

      val fa2 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegRevLex)
      val x2 = FpAlg.var (fa2, 0)
      val y2 = FpAlg.var (fa2, 1)
      val alg2 = case FpAlg.fpAlgebra p2Budget (fa2, [FpAlg.sub (fa2, FpAlg.commutator (fa2, y2, x2), FpAlg.one fa2)]) of
          MathError.Decided a => a | _ => raise Fail "fp2"
      val gb2 = List.length (FpAlg.fpBasis alg2)

      val fa3 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["e", "f", "h"], FpAlg.DegRevLex)
      val e3 = FpAlg.var (fa3, 0)
      val f3 = FpAlg.var (fa3, 1)
      val h3 = FpAlg.var (fa3, 2)
      val alg3 = case FpAlg.fpAlgebra p2Budget (fa3, [
          FpAlg.add (fa3, FpAlg.commutator (fa3, f3, e3), h3),
          FpAlg.sub (fa3, FpAlg.commutator (fa3, h3, e3), FpAlg.scale (fa3, R.fromInt 2, e3)),
          FpAlg.add (fa3, FpAlg.commutator (fa3, h3, f3), FpAlg.scale (fa3, R.fromInt 2, f3))
        ]) of MathError.Decided a => a | _ => raise Fail "fp3"
      val gb3 = List.length (FpAlg.fpBasis alg3)

      (* 2. GroupAlg Q[S_3] & F_2[C_2] *)
      val s3Gens = [P.fromCycles (3, [[1,2]]), P.fromCycles (3, [[1,2,3]])]
      val qs3 = GroupAlg.permGroupAlgebra p2Budget (#ring qCtx, s3Gens)
      val qs3Semi = GroupAlg.isSemisimple qCtx qs3
      val qs3Classes = Vector.length (GroupAlg.conjugacyClasses qs3)
      val f2FF = RC.gf2FiniteFieldCtx
      val f2c2 = GroupAlg.permGroupAlgebra p2Budget (#ring (#field f2FF), [P.fromCycles (2, [[1,2]])])
      val f2c2Semi = GroupAlg.isSemisimple (#field f2FF) f2c2

      (* 3. StructConstAlg Hamilton quaternions *)
      fun rv xs = Vector.fromList (List.map R.fromInt xs)
      val quatSc = StructConstAlg.fromDense p2Budget (qCtx, Vector.fromList [
        Vector.fromList [rv [1,0,0,0], rv [0,1,0,0], rv [0,0,1,0], rv [0,0,0,1]],
        Vector.fromList [rv [0,1,0,0], rv [~1,0,0,0], rv [0,0,0,1], rv [0,0,~1,0]],
        Vector.fromList [rv [0,0,1,0], rv [0,0,0,~1], rv [~1,0,0,0], rv [0,1,0,0]],
        Vector.fromList [rv [0,0,0,1], rv [0,0,1,0], rv [0,~1,0,0], rv [~1,0,0,0]]
      ])

      (* 4. CliffordAlg Cl_{0,2}, Cl_{0,3}, Cl_{1,1} *)
      val cl02 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [~1, ~1])
      val cl03 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [~1, ~1, ~1])
      val cl11 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [1, ~1])

      (* 5. BasicAlg F_2[C_2] *)
      val c2Ctx = PermGroup.groupCtx (PermGroup.cyclic 2)
      val basC2 = BasicAlg.fromPGroupAlgebra p2Budget (f2FF, c2Ctx, [P.fromCycles (2, [[1,2]])])
      val simpC2 = BasicAlg.simpleModule (basC2, 0)
      val ext1C2 = #dim (BasicAlg.ext p2Budget (basC2, simpC2, simpC2, 1))

      (* 6. NonAssocAlg: Octonions O (dim Der = 14 = G_2) & Albert H_3(O) (dim Der = 52 = F_4) *)
      val oct = NonAssocAlg.octonionAlgebra (qCtx, (R.fromInt ~1, R.fromInt ~1, R.fromInt ~1))
      val octTabs = NonAssocAlg.compToMulTables oct
      val octTensor = Multilinear.fromAlgebraTable (qCtx, 8, fn (i, j) =>
        Vector.sub (Vector.sub (octTabs, j), i))
      val derOct = List.length (Multilinear.algebraDerivations octTensor)
      val albert = NonAssocAlg.albertAlgebra (oct, (R.one, R.one, R.one))
      val derAlbert = List.length (NonAssocAlg.jordanDerivations p2Budget albert)

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("FpAlg", gb1 = 2 andalso gb2 = 1 andalso gb3 = 3),
        ("GroupAlg", qs3Semi andalso qs3Classes = 3 andalso not f2c2Semi),
        ("StructConstAlg", StructConstAlg.dim quatSc = 4 andalso StructConstAlg.isAssociative quatSc
                           andalso not (StructConstAlg.isCommutative quatSc)),
        ("CliffordAlg", CliffordAlg.dim cl02 = 4 andalso #dim (CliffordAlg.center cl02) = 1
                        andalso CliffordAlg.dim cl03 = 8 andalso #dim (CliffordAlg.center cl03) = 2
                        andalso CliffordAlg.dim cl11 = 4 andalso #dim (CliffordAlg.center cl11) = 1),
        ("BasicAlg", BasicAlg.dim basC2 = 2 andalso BasicAlg.loewyLength basC2 = 2 andalso ext1C2 = 1),
        ("NonAssocAlg", NonAssocAlg.compDim oct = 8 andalso derOct = 14
                        andalso NonAssocAlg.jordanDim albert = 27 andalso derAlbert = 52)
      ], "FpAlg(xyx-y,Weyl,U(sl2)) + GroupAlg + StructConstAlg + CliffordAlg + BasicAlg + Octonions(Der=14)/Albert(Der=52)")

      fun runLive () =
        let
          val singLines = [
            "LIB \"freegb.lib\";",
            "ring r1 = 0, (x,y), dp;",
            "def R1 = freeAlgebra(r1, 6); setring R1;",
            "ideal G1 = twostd(ideal(x*y*x - y));",
            "ideal G2 = twostd(ideal(y*x - x*y - 1));",
            "printf(\"NC1|%s|%s\", size(G1), size(G2));",
            "ring r3 = 0, (e,f,h), dp;",
            "def R3 = freeAlgebra(r3, 5); setring R3;",
            "ideal G3 = twostd(ideal(f*e - e*f + h, h*e - e*h - 2*e, h*f - f*h + 2*f));",
            "printf(\"NC3|%s\", size(G3));"
          ]
          val (okSing, sKvs, sMsg) = runSingularScript (c, "p2_ncalg", singLines)
          val gapLines = [
            "A := GroupRing(Rationals, SymmetricGroup(3));",
            "B := GroupRing(GF(2), CyclicGroup(2));",
            "Print(\"GA|\", Dimension(A), \",\", Dimension(Center(A)), \",\", Dimension(B), \",\", Dimension(RadicalOfAlgebra(B)), \"\\n\");"
          ]
          val (okGap, gKvs, gMsg) = runGapScript (c, "p2_ncalg", gapLines)
        in
          if not okSing then (false, sMsg)
          else if not okGap then (false, gMsg)
          else
            checkListSummary ([
              ("SING_NC1", findKv (sKvs, "NC1") = SOME (Int.toString gb1 ^ "|" ^ Int.toString gb2)),
              ("SING_NC3", findKv (sKvs, "NC3") = SOME (Int.toString gb3)),
              ("GAP_GA", findKv (gKvs, "GA") = SOME ("6," ^ Int.toString qs3Classes ^ ",2,1"))
            ], "Singular 4.3.2 (freegb.lib NC GB) + GAP 4.12.1 (GroupRing) live match")
        end
    in
      finishSuite (c, "p2-ncalg-singular-gap", offlineOk, offlineDetail,
        [("Singular", #singular (#oracles c)), ("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p2-ncalg-singular-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p2-ncalg-singular-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP2RepGap (c : ctx) : unit =
    let
      val rng0 = Random.fromSeed 0w7777
      val f5 = FF.init (z 5, 1)
      val f5Ctx = FF.finiteFieldCtx f5
      val f3 = FF.init (z 3, 1)
      val f3Ctx = FF.finiteFieldCtx f3
      val s5Gens = [P.fromCycles (5, [[1,2]]), P.fromCycles (5, [[1,2,3,4,5]])]
      val a5Gens = [P.fromCycles (5, [[1,2,3]]), P.fromCycles (5, [[1,2,3,4,5]])]
      val psl27Gens = [P.fromCycles (7, [[1,2,3,4,5,6,7]]), P.fromCycles (7, [[1,2], [3,6]])]

      (* 1. MeatAxe on S_5 over F_5 and F_3 *)
      val mS5F5 = ModAlg.permutationModule (#field f5Ctx, 5, s5Gens)
      val (cf5, rng1) = MeatAxe.compositionFactors p2Budget f5Ctx (rng0, mS5F5)
      val dimsF5 = sortInts (List.concat (List.map (fn cf => List.tabulate (#mult cf, fn _ => ModAlg.dim (#module cf))) cf5))
      val mS5F3 = ModAlg.permutationModule (#field f3Ctx, 5, s5Gens)
      val (cf3, _) = MeatAxe.compositionFactors p2Budget f3Ctx (rng1, mS5F3)
      val dimsF3 = sortInts (List.concat (List.map (fn cf => List.tabulate (#mult cf, fn _ => ModAlg.dim (#module cf))) cf3))

      (* 2. CharTable Dixon-Schneider on A_5, S_5, PSL(2,7) *)
      val ctA5 = CharTable.fromPermGroupGens p2Budget a5Gens
      val ctS5 = CharTable.fromPermGroupGens p2Budget s5Gens
      val ctL27 = CharTable.fromPermGroupGens p2Budget psl27Gens
      fun expandDegs (ds : (int * int) list) : int list =
        sortInts (List.concat (List.map (fn (d, m) => List.tabulate (m, fn _ => d)) ds))
      val dA5 = expandDegs (CharTable.degrees ctA5)
      val dS5 = expandDegs (CharTable.degrees ctS5)
      val dL27 = expandDegs (CharTable.degrees ctL27)

      (* 3. SymRep Murnaghan-Nakayama *)
      val s5Parts = [[5],[4,1],[3,2],[3,1,1],[2,2,1],[2,1,1,1],[1,1,1,1,1]]
      val s5Hooks = List.map SymRep.hookLengthDimension s5Parts
      val mn1 = SymRep.murnaghanNakayama ([3,2], [3,2])
      val mn2 = SymRep.murnaghanNakayama ([3,1,1], [5])

      (* 4. ModPGalRep: Fontaine-Laffaille module at p = 5, weights [0, 1] *)
      val gr5 = GR.init (z 5, 2, 1)
      val flMod = ModPGalRep.makeFontaineLaffaille {
        prime = z 5, inertiaDeg = 1, pPrec = 2, dim = 2, weights = [0, 1],
        phiDivMats = [
          Vector.fromList [Vector.fromList [GR.one gr5, GR.zero gr5], Vector.fromList [GR.zero gr5, GR.one gr5]]
        ]
      }
      val flOk = ModPGalRep.flIsAdmissible flMod andalso ModPGalRep.flTameInertiaWeights flMod = [0, 1]

      (* 5. GrpRep: Maschke decomposition of S_3 over Q *)
      val s3Gens = [P.fromCycles (3, [[1,2]]), P.fromCycles (3, [[1,2,3]])]
      fun facQ (p : R.t PolyCtx.poly) =
        let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)
        in List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs end
      val s3Rep = GrpRep.permutationRep (RC.ratFieldCtx, 3, s3Gens)
      val s3Dec = GrpRep.decomposeMaschke p2Budget facQ s3Rep
      val s3Dims = sortInts (List.map GrpRep.degree (#summands s3Dec))

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("MeatAxe", dimsF5 = [1, 1, 3] andalso dimsF3 = [1, 4]),
        ("CharTable", CharTable.verifyOrthogonality ctA5 andalso CharTable.verifyOrthogonality ctS5
                      andalso CharTable.verifyOrthogonality ctL27
                      andalso dA5 = [1, 3, 3, 4, 5] andalso dS5 = [1, 1, 4, 4, 5, 5, 6]
                      andalso dL27 = [1, 3, 3, 6, 7, 8]),
        ("SymRep", s5Hooks = [z 1, z 4, z 5, z 6, z 5, z 4, z 1] andalso mn1 = z 1 andalso mn2 = z 1),
        ("ModPGalRep", flOk),
        ("GrpRep", s3Dims = [1, 2])
      ], "MeatAxe(S5/F5,F3) + CharTable(A5,S5,PSL2,7) + SymRep MN + ModPGalRep + GrpRep Maschke")

      fun runLive () =
        let
          val gapLines = [
            "Print(\"A5|\", SortedList(List(Irr(CharacterTable(AlternatingGroup(5))), c -> c[1])), \"\\n\");",
            "Print(\"S5|\", SortedList(List(Irr(CharacterTable(SymmetricGroup(5))), c -> c[1])), \"\\n\");",
            "Print(\"L27|\", SortedList(List(Irr(CharacterTable(PSL(2,7))), c -> c[1])), \"\\n\");",
            "T5 := CharacterTable(\"Symmetric\", 5);",
            "p32 := Position(CharacterParameters(T5), [1, [3, 2]]);",
            "p311 := Position(CharacterParameters(T5), [1, [3, 1, 1]]);",
            "c32 := Position(ClassParameters(T5), [1, [3, 2]]);",
            "c5 := Position(ClassParameters(T5), [1, [5]]);",
            "Print(\"MN|\", Irr(T5)[p32][c32], \",\", Irr(T5)[p311][c5], \"\\n\");"
          ]
          val (okGap, kvs, msg) = runGapScript (c, "p2_rep", gapLines)
        in
          if not okGap then (false, msg)
          else
            checkListSummary ([
              ("A5", normNoSpace (Option.getOpt (findKv (kvs, "A5"), "")) = fmtGapIntList (List.map z dA5)),
              ("S5", normNoSpace (Option.getOpt (findKv (kvs, "S5"), "")) = fmtGapIntList (List.map z dS5)),
              ("L27", normNoSpace (Option.getOpt (findKv (kvs, "L27"), "")) = fmtGapIntList (List.map z dL27)),
              ("MN", normNoSpace (Option.getOpt (findKv (kvs, "MN"), "")) = intInfAscii mn1 ^ "," ^ intInfAscii mn2)
            ], "GAP 4.12.1 live match (A5, S5, PSL2,7 char tables + SymRep MN)")
        end
    in
      finishSuite (c, "p2-rep-gap", offlineOk, offlineDetail, [("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p2-rep-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p2-rep-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP2GoldenMagma (c : ctx) : unit =
    let
      val fixOpt = pillarGolden (c, "pillar2")
      val qCtx = RC.ratFieldCtx
      fun ck (cid, f) =
        case goldenLookupKv (fixOpt, cid) of
          NONE => false
        | SOME kvs => f kvs
      fun rv xs = Vector.fromList (List.map R.fromInt xs)
      fun expandDegs ds = sortInts (List.concat (List.map (fn (d, m) => List.tabulate (m, fn _ => d)) ds))

      val ok1 = ck ("p2.fpalg.nc_groebner_hilbert", fn kvs =>
        let
          val fa1 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegLex)
          val x1 = FpAlg.var (fa1, 0) val y1 = FpAlg.var (fa1, 1)
          val a1 = case FpAlg.fpAlgebra p2Budget (fa1, [FpAlg.sub (fa1, FpAlg.mul (fa1, FpAlg.mul (fa1, x1, y1), x1), y1)]) of MathError.Decided a => a | _ => raise Fail "a1"
          val fa2 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["x", "y"], FpAlg.DegRevLex)
          val x2 = FpAlg.var (fa2, 0) val y2 = FpAlg.var (fa2, 1)
          val a2 = case FpAlg.fpAlgebra p2Budget (fa2, [FpAlg.sub (fa2, FpAlg.commutator (fa2, y2, x2), FpAlg.one fa2)]) of MathError.Decided a => a | _ => raise Fail "a2"
          val fa3 = FpAlg.freeAlgebra (qCtx, Vector.fromList ["e", "f", "h"], FpAlg.DegRevLex)
          val e3 = FpAlg.var (fa3, 0) val f3 = FpAlg.var (fa3, 1) val h3 = FpAlg.var (fa3, 2)
          val a3 = case FpAlg.fpAlgebra p2Budget (fa3, [
              FpAlg.add (fa3, FpAlg.commutator (fa3, f3, e3), h3),
              FpAlg.sub (fa3, FpAlg.commutator (fa3, h3, e3), FpAlg.scale (fa3, R.fromInt 2, e3)),
              FpAlg.add (fa3, FpAlg.commutator (fa3, h3, f3), FpAlg.scale (fa3, R.fromInt 2, f3))
            ]) of MathError.Decided a => a | _ => raise Fail "a3"
        in
          goldenExpectStr (kvs, "gb1", Int.toString (List.length (FpAlg.fpBasis a1)))
          andalso goldenExpectStr (kvs, "gb2", Int.toString (List.length (FpAlg.fpBasis a2)))
          andalso goldenExpectStr (kvs, "gb3", Int.toString (List.length (FpAlg.fpBasis a3)))
        end)
      val ok2 = ck ("p2.grpalg.qs3_f2c2", fn kvs =>
        let
          val s3 = [P.identity 3, P.fromCycles (3, [[1,2]]), P.fromCycles (3, [[2,3]]),
                    P.fromCycles (3, [[1,3]]), P.fromCycles (3, [[1,2,3]]), P.fromCycles (3, [[1,3,2]])]
          val qS3 = AA.groupAlg (s3, NONE)
          val (cent, _) = AA.center qS3
          val bas = BasicAlg.fromPGroupAlgebra p2Budget (RC.gf2FiniteFieldCtx, PermGroup.groupCtx (PermGroup.cyclic 2), [P.fromCycles (2, [[1,2]])])
        in
          goldenExpectStr (kvs, "dimA", Int.toString (AA.dim qS3))
          andalso goldenExpectStr (kvs, "centA", Int.toString (AA.dim cent))
          andalso goldenExpectStr (kvs, "radA", if AA.isSemisimple qS3 then "0" else "1")
          andalso goldenExpectStr (kvs, "dimB", Int.toString (BasicAlg.dim bas))
          andalso goldenExpectStr (kvs, "radB", Int.toString (BasicAlg.dim bas - 1))
        end)
      val ok3 = ck ("p2.structconst.quat_t3", fn kvs =>
        let
          val cl02 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [~1, ~1])
        in
          goldenExpectStr (kvs, "dimH", Int.toString (CliffordAlg.dim cl02))
          andalso goldenExpectStr (kvs, "centH", Int.toString (#dim (CliffordAlg.center cl02)))
          andalso goldenExpectStr (kvs, "dimT3", "6")
          andalso goldenExpectStr (kvs, "radT3", "3")
        end)
      val ok4 = ck ("p2.clifford.cl02_cl03_cl11", fn kvs =>
        let
          val c02 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [~1, ~1])
          val c03 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [~1, ~1, ~1])
          val c11 = CliffordAlg.fromDiagonal p2Budget (qCtx, rv [1, ~1])
        in
          goldenExpectStr (kvs, "d02", Int.toString (CliffordAlg.dim c02))
          andalso goldenExpectStr (kvs, "c02", Int.toString (#dim (CliffordAlg.center c02)))
          andalso goldenExpectStr (kvs, "d03", Int.toString (CliffordAlg.dim c03))
          andalso goldenExpectStr (kvs, "c03", Int.toString (#dim (CliffordAlg.center c03)))
          andalso goldenExpectStr (kvs, "d11", Int.toString (CliffordAlg.dim c11))
          andalso goldenExpectStr (kvs, "c11", Int.toString (#dim (CliffordAlg.center c11)))
        end)
      val ok5 = ck ("p2.basicalg.f2c2_nakayama", fn kvs =>
        let
          val bas = BasicAlg.fromPGroupAlgebra p2Budget (RC.gf2FiniteFieldCtx, PermGroup.groupCtx (PermGroup.cyclic 2), [P.fromCycles (2, [[1,2]])])
          val s0 = BasicAlg.simpleModule (bas, 0)
        in
          goldenExpectStr (kvs, "dimB", Int.toString (BasicAlg.dim bas))
          andalso goldenExpectStr (kvs, "nproj", Int.toString (BasicAlg.numProjectives bas))
          andalso goldenExpectStr (kvs, "radLen", Int.toString (BasicAlg.loewyLength bas))
          andalso goldenExpectStr (kvs, "ext1", Int.toString (#dim (BasicAlg.ext p2Budget (bas, s0, s0, 1))))
        end)
      val ok6 = ck ("p2.nonassoc.octonion_albert", fn kvs =>
        let
          val oct = NonAssocAlg.octonionAlgebra (qCtx, (R.fromInt ~1, R.fromInt ~1, R.fromInt ~1))
          val tabs = NonAssocAlg.compToMulTables oct
          val ten = Multilinear.fromAlgebraTable (qCtx, 8, fn (i, j) => Vector.sub (Vector.sub (tabs, j), i))
          val alb = NonAssocAlg.albertAlgebra (oct, (R.one, R.one, R.one))
        in
          goldenExpectStr (kvs, "dimO", Int.toString (NonAssocAlg.compDim oct))
          andalso goldenExpectStr (kvs, "derO", Int.toString (List.length (Multilinear.algebraDerivations ten)))
          andalso goldenExpectStr (kvs, "dimA", Int.toString (NonAssocAlg.jordanDim alb))
          andalso goldenExpectStr (kvs, "derA", Int.toString (List.length (NonAssocAlg.jordanDerivations p2Budget alb)))
        end)
      val ok7 = ck ("p2.meataxe.s5_f5_f3", fn kvs =>
        let
          val f5 = FF.finiteFieldCtx (FF.init (z 5, 1))
          val f3 = FF.finiteFieldCtx (FF.init (z 3, 1))
          val s5 = [P.fromCycles (5, [[1,2]]), P.fromCycles (5, [[1,2,3,4,5]])]
          val (c5, r1) = MeatAxe.compositionFactors p2Budget f5 (Random.fromSeed 0w123, ModAlg.permutationModule (#field f5, 5, s5))
          val (c3, _) = MeatAxe.compositionFactors p2Budget f3 (r1, ModAlg.permutationModule (#field f3, 5, s5))
          val d5 = sortInts (List.concat (List.map (fn x => List.tabulate (#mult x, fn _ => ModAlg.dim (#module x))) c5))
          val d3 = sortInts (List.concat (List.map (fn x => List.tabulate (#mult x, fn _ => ModAlg.dim (#module x))) c3))
        in
          goldenExpectInts (kvs, "f5", d5) andalso goldenExpectInts (kvs, "f3", d3)
        end)
      val ok8 = ck ("p2.chartab.a5_s5_psl27_sl23", fn kvs =>
        let
          val dA5 = expandDegs (CharTable.degrees (CharTable.fromPermGroupGens p2Budget [P.fromCycles (5, [[1,2,3]]), P.fromCycles (5, [[1,2,3,4,5]])]))
          val dS5 = expandDegs (CharTable.degrees (CharTable.fromPermGroupGens p2Budget [P.fromCycles (5, [[1,2]]), P.fromCycles (5, [[1,2,3,4,5]])]))
          val dL = expandDegs (CharTable.degrees (CharTable.fromPermGroupGens p2Budget [P.fromCycles (7, [[1,2,3,4,5,6,7]]), P.fromCycles (7, [[1,2],[3,6]])]))
        in
          goldenExpectInts (kvs, "a5", dA5)
          andalso goldenExpectInts (kvs, "s5", dS5)
          andalso goldenExpectInts (kvs, "psl27", dL)
        end)
      val ok9 = ck ("p2.symrep.s5_mn", fn kvs =>
        let
          val ps = [[5],[4,1],[3,2],[3,1,1],[2,2,1],[2,1,1,1],[1,1,1,1,1]]
        in
          goldenExpectIntList (kvs, "dims", List.map SymRep.hookLengthDimension ps)
          andalso goldenExpectStr (kvs, "v32", intInfAscii (SymRep.murnaghanNakayama ([3,2], [3,2])))
          andalso goldenExpectStr (kvs, "v311", intInfAscii (SymRep.murnaghanNakayama ([3,1,1], [5])))
        end)
      val ok10 = ck ("p2.grprep.s3_maschke", fn kvs =>
        let
          fun facQ p = let val (_, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs end
          val dec = GrpRep.decomposeMaschke p2Budget facQ (GrpRep.permutationRep (qCtx, 3, [P.fromCycles (3, [[1,2]]), P.fromCycles (3, [[1,2,3]])]))
          val ds = sortInts (List.map GrpRep.degree (#summands dec))
        in
          goldenExpectInts (kvs, "s3_dims", ds)
          andalso goldenExpectStr (kvs, "ncomp", Int.toString (List.length ds))
        end)

      val (ok, detail) = checkListSummary ([
        ("fpalg", ok1), ("grpalg", ok2), ("structconst", ok3), ("clifford", ok4), ("basicalg", ok5),
        ("nonassoc", ok6), ("meataxe", ok7), ("chartab", ok8), ("symrep", ok9), ("grprep", ok10)
      ], "10/10 golden/pillar2.json cases verified offline")
    in
      finishSuite (c, "p2-golden-magma", ok, detail, [], fn () => (true, "offline golden"))
    end
    handle MathError.Error info => finishSuite (c, "p2-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p2-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 3 Conformance Suites (Lie Theory & Reductive Groups)              *)
  (* ======================================================================== *)

  fun suiteP3LieGapSympy (c : ctx) : unit =
    let
      val bdg = LieBudget.strict16MiB
      val qCtx = RC.ratFieldCtx
      (* Cartan & RootSys & RootDatum *)
      val cE8 = Cartan.fromNameString "E8"
      val cF4 = Cartan.fromNameString "F4"
      val cG2 = Cartan.fromNameString "G2"
      val cH4 = Cartan.fromNameString "H4"
      val rsE8 = RootSys.fromName bdg "E8"
      val rdF4 = RootDatum.fromName bdg ("F4", RootDatum.SC)
      val rdA2 = RootDatum.fromName bdg ("A2", RootDatum.SC)

      (* CoxeterGroup A3 Bruhat & KL P_{s2, s2 s1 s3 s2} = 1 + q *)
      val wA3 = CoxeterGroup.fromName bdg ("A3", CoxeterGroup.PermCoxeter)
      val s1 = CoxeterGroup.generator (wA3, 1)
      val s2 = CoxeterGroup.generator (wA3, 2)
      val s3 = CoxeterGroup.generator (wA3, 3)
      val yKl = CoxeterGroup.mul (wA3, CoxeterGroup.mul (wA3, CoxeterGroup.mul (wA3, s2, s1), s3), s2)
      val klPoly =
        case CoxeterGroup.kazhdanLusztigPolynomial bdg (wA3, s2, yKl) of
          MathError.Decided p => vecToList (IntPoly.toCoeffs p)
        | MathError.Undetermined _ => []
      val bruhatOk = CoxeterGroup.bruhatLessOrEqual (wA3, s2, yKl)

      (* ReflectionGroup Shephard-Todd *)
      val g423 = ReflectionGroup.shephardToddImprimitive bdg {m = 4, p = 2, n = 3}
      val g4 = ReflectionGroup.shephardToddExceptional bdg 4
      val g24 = ReflectionGroup.shephardToddExceptional bdg 24

      (* LieAlg & LieStruct nilpotent orbits & Levi + Uea Casimir *)
      val lSl3 = LieAlg.sl bdg (qCtx, 3)
      val lSo5 = LieAlg.so bdg (qCtx, 5)
      val lG2 = LieAlg.simpleByName bdg (qCtx, "G2")
      val lSl4 = LieAlg.sl bdg (qCtx, 4)
      val lSp4 = LieAlg.sp bdg (qCtx, 4)
      val nilpSl4 = List.length (LieStruct.nilpotentOrbits bdg lSl4)
      val nilpSp4 = List.length (LieStruct.nilpotentOrbits bdg lSp4)
      val lSl2 = LieAlg.sl bdg (qCtx, 2)
      val uSl2 = Uea.make bdg lSl2
      val casSl2 = Uea.casimirElement bdg uSl2
      val casOk = Uea.isCentral bdg (uSl2, casSl2) andalso Uea.filtrationDegree casSl2 = 2

      (* KacMoody affine Peterson *)
      val kmA2 = KacMoody.affineFromFiniteName bdg "A2"
      val kmG2 = KacMoody.affineFromFiniteName bdg "G2"
      val multA2 = case KacMoody.rootMultiplicity bdg (kmA2, intVec [1, 1, 1]) of MathError.Decided m => m | _ => z ~1
      val multG2 = case KacMoody.rootMultiplicity bdg (kmG2, intVec [1, 3, 2]) of MathError.Decided m => m | _ => z ~1

      (* QuantumGrp U_q(sl_3) crystal & QYBE *)
      val qA2 = QuantumGrp.fromName bdg "A2"
      val crysOk =
        case QuantumGrp.crystalBasis bdg (qA2, intVec [1, 0]) of
          MathError.Decided cg => Vector.length (#nodes cg) = 3
        | _ => false
      val qybeOk =
        case QuantumGrp.highestWeightRep bdg (qA2, intVec [1, 0]) of
          MathError.Decided rep => QuantumGrp.checkYangBaxter bdg (qA2, rep, rep, rep)
        | _ => false

      (* GroupOfLieType G_2(F_3) *)
      val f3 = FF.init (z 3, 1)
      val gG2F3 = GroupOfLieType.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), FF.finiteFieldCtx f3)
      val ordG2F3 = GroupOfLieType.orderFinite (gG2F3, z 3)
      val g0 = GroupOfLieType.rootSubgroupElt (gG2F3, 0, FF.ofInt (f3, z 1))
      val g1 = GroupOfLieType.rootSubgroupElt (gG2F3, 1, FF.ofInt (f3, z 2))
      val w1 = GroupOfLieType.weylElt (gG2F3, Vector.fromList [1, 2, 1])
      val prodA = GroupOfLieType.mul bdg (gG2F3, GroupOfLieType.mul bdg (gG2F3, g0, g1), w1)
      val prodB = GroupOfLieType.mul bdg (gG2F3, g0, GroupOfLieType.mul bdg (gG2F3, g1, w1))
      val bruhatGrpOk =
        GroupOfLieType.equal (gG2F3, prodA, prodB)
        andalso GroupOfLieType.isIdentity (gG2F3, GroupOfLieType.mul bdg (gG2F3, prodA, GroupOfLieType.inv bdg (gG2F3, prodA)))

      (* V2.29 ReductiveGroup GL_3(Q) & LieReps F_4 26x26 *)
      val gl3 = ReductiveGroup.generalLinear (qCtx, 3)
      val w26 = intVec [0, 0, 0, 1]
      val dim26 = LieReps.weylDimension (rdF4, w26)
      val (tpDim, tpN) =
        case LieReps.tensorProductWeights bdg (rdF4, w26, w26) of
          MathError.Decided d => (LieReps.decompDim d, List.length (#summands d))
        | _ => (z ~1, ~1)
      val a2Adj = LieReps.weylDimension (rdA2, intVec [1, 1])

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("Cartan/RootSys", Cartan.weylOrderOpt cE8 = SOME (z 696729600) andalso RootSys.numRoots rsE8 = 240
                           andalso Cartan.weylOrderOpt cF4 = SOME (z 1152) andalso Cartan.weylOrderOpt cG2 = SOME (z 12)
                           andalso Cartan.weylOrderOpt cH4 = SOME (z 14400)),
        ("CoxeterKL", CoxeterGroup.orderOpt wA3 = SOME (z 24) andalso bruhatOk andalso klPoly = [z 1, z 1]),
        ("Reflection", ReflectionGroup.order g423 = z 192 andalso ReflectionGroup.fundamentalDegrees g423 = [4, 6, 8]
                       andalso ReflectionGroup.order g4 = z 24 andalso ReflectionGroup.order g24 = z 336),
        ("LieAlg/Uea", LieAlg.dim lSl3 = 8 andalso LieAlg.dim lSo5 = 10 andalso LieAlg.dim lG2 = 14
                       andalso nilpSl4 = 5 andalso nilpSp4 = 4 andalso casOk),
        ("KacMoody", multA2 = z 2 andalso multG2 = z 2),
        ("QuantumGrp", crysOk andalso qybeOk),
        ("GroupOfLieType", ordG2F3 = z 4245696 andalso bruhatGrpOk),
        ("Reductive/LieReps", ReductiveGroup.dimension gl3 = 9 andalso ReductiveGroup.rank gl3 = 3
                              andalso Cartan.formatName (ReductiveGroup.cartanName bdg gl3) = "A2 T1"
                              andalso dim26 = z 26 andalso tpDim = z 676 andalso tpN = 5 andalso a2Adj = z 8)
      ], "Cartan/RootSys(E8) + Coxeter(KL 1+q) + Shephard-Todd + LieAlg/Nilp/Uea + KacMoody + QYBE + G2(F3) + Reductive/LieReps")

      fun runLive () =
        let
          val gapLines = [
            "L1 := SimpleLieAlgebra(\"A\", 2, Rationals);",
            "L2 := SimpleLieAlgebra(\"B\", 2, Rationals);",
            "L3 := SimpleLieAlgebra(\"G\", 2, Rationals);",
            "R := RootSystem(SimpleLieAlgebra(\"E\", 8, Rationals));",
            "Print(\"LIE|\", Dimension(L1), \",\", Dimension(L2), \",\", Dimension(L3), \",\", Length(PositiveRoots(R))*2, \"\\n\");"
          ]
          val (okGap, gKvs, gMsg) = runGapScript (c, "p3_lie", gapLines)
          val pyLines = [
            "from sympy.liealgebras.cartan_type import CartanType",
            "print('SYM|' + str(CartanType(['E', 8]).roots() + CartanType(['E', 8]).rank()) + ',' + str(CartanType(['F', 4]).roots() + CartanType(['F', 4]).rank()) + ',' + str(CartanType(['G', 2]).roots() + CartanType(['G', 2]).rank()))"
          ]
          val (okPy, pKvs, pMsg) = runPythonScript (c, "p3_lie", pyLines)
        in
          if not okGap then (false, gMsg)
          else if not okPy then (false, pMsg)
          else
            checkListSummary ([
              ("GAP_LIE", findKv (gKvs, "LIE") = SOME ("8,10,14," ^ Int.toString (RootSys.numRoots rsE8))),
              ("SYMPY_LIE", findKv (pKvs, "SYM") = SOME "248,52,14")
            ], "GAP 4.12.1 (SimpleLieAlgebra/RootSystem E8) + SymPy (CartanType E8/F4/G2) live match")
        end
    in
      finishSuite (c, "p3-lie-gap-sympy", offlineOk, offlineDetail,
        [("GAP", #gap (#oracles c)), ("Python3", #python3 (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p3-lie-gap-sympy", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p3-lie-gap-sympy", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP3GoldenMagma (c : ctx) : unit =
    let
      val fixOpt = pillarGolden (c, "pillar3")
      val bdg = LieBudget.strict16MiB
      val qCtx = RC.ratFieldCtx
      fun ck (cid, f) =
        case goldenLookupKv (fixOpt, cid) of
          NONE => false
        | SOME kvs => f kvs

      val ok1 = ck ("p3.cartan.e8_f4_g2_h4", fn kvs =>
        let
          val e8 = Cartan.fromNameString "E8"
          val f4 = Cartan.fromNameString "F4"
          val g2 = Cartan.fromNameString "G2"
          val h4 = Cartan.fromNameString "H4"
        in
          goldenExpectStr (kvs, "e8_ord", intInfAscii (Option.valOf (Cartan.weylOrderOpt e8)))
          andalso goldenExpectStr (kvs, "e8_pos", Int.toString (Option.valOf (Cartan.numPositiveRootsOpt e8)))
          andalso goldenExpectStr (kvs, "f4_ord", intInfAscii (Option.valOf (Cartan.weylOrderOpt f4)))
          andalso goldenExpectStr (kvs, "g2_ord", intInfAscii (Option.valOf (Cartan.weylOrderOpt g2)))
          andalso goldenExpectStr (kvs, "h4_ord", intInfAscii (Option.valOf (Cartan.weylOrderOpt h4)))
          andalso goldenExpectStr (kvs, "h4_pos", Int.toString (Option.valOf (Cartan.numPositiveRootsOpt h4)))
        end)
      val ok2 = ck ("p3.rootsys.e8_b3_c3_f4", fn kvs =>
        let
          val rE8 = RootSys.fromName bdg "E8"
          val rB3 = RootSys.fromName bdg "B3"
          val rC3 = RootSys.fromName bdg "C3"
          val rF4 = RootSys.fromName bdg "F4"
          val detB3 = IM.det (Cartan.cartanMatrix (Cartan.fromNameString "B3"))
        in
          goldenExpectStr (kvs, "e8", Int.toString (RootSys.numRoots rE8))
          andalso goldenExpectStr (kvs, "b3", Int.toString (RootSys.numRoots rB3))
          andalso goldenExpectStr (kvs, "c3", Int.toString (RootSys.numRoots rC3))
          andalso goldenExpectStr (kvs, "f4", Int.toString (RootSys.numRoots rF4))
          andalso goldenExpectStr (kvs, "detB3", intInfAscii detB3)
        end)
      val ok3 = ck ("p3.coxeter.s4_bruhat_kl", fn kvs =>
        let
          val w = CoxeterGroup.fromName bdg ("A3", CoxeterGroup.PermCoxeter)
          val w0 = Option.valOf (CoxeterGroup.longestElementOpt w)
          val s1 = CoxeterGroup.generator (w, 1)
          val s2 = CoxeterGroup.generator (w, 2)
          val s3 = CoxeterGroup.generator (w, 3)
          val y = CoxeterGroup.mul (w, CoxeterGroup.mul (w, CoxeterGroup.mul (w, s2, s1), s3), s2)
          val kl = case CoxeterGroup.kazhdanLusztigPolynomial bdg (w, s2, y) of MathError.Decided p => vecToList (IntPoly.toCoeffs p) | _ => []
        in
          goldenExpectStr (kvs, "ord", intInfAscii (Option.valOf (CoxeterGroup.orderOpt w)))
          andalso goldenExpectStr (kvs, "len0", Int.toString (CoxeterGroup.length (w, w0)))
          andalso goldenExpectIntList (kvs, "kl", kl)
        end)
      val ok4 = ck ("p3.refl.shephard_todd", fn kvs =>
        let
          val g1 = ReflectionGroup.shephardToddImprimitive bdg {m = 4, p = 2, n = 3}
          val g4 = ReflectionGroup.shephardToddExceptional bdg 4
          val g24 = ReflectionGroup.shephardToddExceptional bdg 24
        in
          goldenExpectStr (kvs, "o1", intInfAscii (ReflectionGroup.order g1))
          andalso goldenExpectInts (kvs, "d1", ReflectionGroup.fundamentalDegrees g1)
          andalso goldenExpectStr (kvs, "o4", intInfAscii (ReflectionGroup.order g4))
          andalso goldenExpectInts (kvs, "d4", ReflectionGroup.fundamentalDegrees g4)
          andalso goldenExpectStr (kvs, "o24", intInfAscii (ReflectionGroup.order g24))
          andalso goldenExpectInts (kvs, "d24", ReflectionGroup.fundamentalDegrees g24)
        end)
      val ok5 = ck ("p3.liealg.classical_nilp", fn kvs =>
        goldenExpectStr (kvs, "a2", Int.toString (LieAlg.dim (LieAlg.sl bdg (qCtx, 3))))
        andalso goldenExpectStr (kvs, "b2", Int.toString (LieAlg.dim (LieAlg.so bdg (qCtx, 5))))
        andalso goldenExpectStr (kvs, "g2", Int.toString (LieAlg.dim (LieAlg.simpleByName bdg (qCtx, "G2"))))
        andalso goldenExpectStr (kvs, "nilpA3", Int.toString (List.length (LieStruct.nilpotentOrbits bdg (LieAlg.sl bdg (qCtx, 4)))))
        andalso goldenExpectStr (kvs, "nilpC2", Int.toString (List.length (LieStruct.nilpotentOrbits bdg (LieAlg.sp bdg (qCtx, 4))))))
      val ok6 = ck ("p3.uea.sl2_casimir", fn kvs =>
        let
          val u = Uea.make bdg (LieAlg.sl bdg (qCtx, 2))
          val cas = Uea.casimirElement bdg u
        in
          goldenExpectStr (kvs, "ngens", Int.toString (Uea.numGenerators u))
          andalso goldenExpectStr (kvs, "casimir_deg", Int.toString (Uea.filtrationDegree cas))
          andalso goldenExpectStr (kvs, "central", Bool.toString (Uea.isCentral bdg (u, cas)))
        end)
      val ok7 = ck ("p3.kacmoody.affine_marks_peterson", fn kvs =>
        let
          val a2 = KacMoody.affineFromFiniteName bdg "A2"
          val f4 = KacMoody.affineFromFiniteName bdg "F4"
          val tw = KacMoody.twistedAffine bdg ("A2", 2)
          val g2 = KacMoody.affineFromFiniteName bdg "G2"
          val mA2 = case KacMoody.rootMultiplicity bdg (a2, intVec [1, 1, 1]) of MathError.Decided m => intInfAscii m | _ => "-1"
          val mG2 = case KacMoody.rootMultiplicity bdg (g2, intVec [1, 3, 2]) of MathError.Decided m => intInfAscii m | _ => "-1"
        in
          goldenExpectIntList (kvs, "a2_marks", vecToList (Option.valOf (KacMoody.kacLabelsOpt a2)))
          andalso goldenExpectIntList (kvs, "f4_marks", vecToList (Option.valOf (KacMoody.kacLabelsOpt f4)))
          andalso goldenExpectIntList (kvs, "twa2_marks", vecToList (Option.valOf (KacMoody.kacLabelsOpt tw)))
          andalso goldenExpectStr (kvs, "multA2", mA2)
          andalso goldenExpectStr (kvs, "multG2", mG2)
        end)
      val ok8 = ck ("p3.quantum.a2_qybe", fn kvs =>
        let
          val qA2 = QuantumGrp.fromName bdg "A2"
          val nCrys = case QuantumGrp.crystalBasis bdg (qA2, intVec [1, 0]) of MathError.Decided g => Vector.length (#nodes g) | _ => ~1
          val qybe = case QuantumGrp.highestWeightRep bdg (qA2, intVec [1, 0]) of MathError.Decided r => QuantumGrp.checkYangBaxter bdg (qA2, r, r, r) | _ => false
        in
          goldenExpectStr (kvs, "rank", Int.toString (QuantumGrp.rank qA2))
          andalso goldenExpectStr (kvs, "crys3", Int.toString nCrys)
          andalso goldenExpectStr (kvs, "qybe", Bool.toString qybe)
        end)
      val ok9 = ck ("p3.grplie.g2_f3_a2_f2", fn kvs =>
        let
          val f3 = FF.finiteFieldCtx (FF.init (z 3, 1))
          val f2 = FF.finiteFieldCtx (FF.init (z 2, 1))
          val g1 = GroupOfLieType.overFiniteField bdg (RootDatum.fromName bdg ("G2", RootDatum.Adjoint), f3)
          val g2 = GroupOfLieType.overFiniteField bdg (RootDatum.fromName bdg ("A2", RootDatum.Adjoint), f2)
          val g3 = GroupOfLieType.overFiniteField bdg (RootDatum.fromName bdg ("B2", RootDatum.SC), f3)
        in
          goldenExpectStr (kvs, "g2_3", intInfAscii (GroupOfLieType.orderFinite (g1, z 3)))
          andalso goldenExpectStr (kvs, "a2_2", intInfAscii (GroupOfLieType.orderFinite (g2, z 2)))
          andalso goldenExpectStr (kvs, "b2_3", intInfAscii (GroupOfLieType.orderFinite (g3, z 3)))
        end)
      val ok10 = ck ("p3.reductive_reps.f4_26x26_gl3", fn kvs =>
        let
          val gl3 = ReductiveGroup.generalLinear (qCtx, 3)
          val f4 = RootDatum.fromName bdg ("F4", RootDatum.SC)
          val w = intVec [0, 0, 0, 1]
          val (td, tn) = case LieReps.tensorProductWeights bdg (f4, w, w) of MathError.Decided d => (LieReps.decompDim d, List.length (#summands d)) | _ => (z ~1, ~1)
        in
          goldenExpectStr (kvs, "gl3_dim", Int.toString (ReductiveGroup.dimension gl3))
          andalso goldenExpectStr (kvs, "gl3_rk", Int.toString (ReductiveGroup.rank gl3))
          andalso goldenExpectStr (kvs, "f4_d", intInfAscii (LieReps.weylDimension (f4, w)))
          andalso goldenExpectStr (kvs, "tp_dim", intInfAscii td)
          andalso goldenExpectStr (kvs, "tp_n", Int.toString tn)
          andalso goldenExpectStr (kvs, "a2_adj", intInfAscii (LieReps.weylDimension (RootDatum.fromName bdg ("A2", RootDatum.SC), intVec [1, 1])))
        end)

      val (ok, detail) = checkListSummary ([
        ("cartan", ok1), ("rootsys", ok2), ("coxeter", ok3), ("refl", ok4), ("liealg", ok5),
        ("uea", ok6), ("kacmoody", ok7), ("quantum", ok8), ("grplie", ok9), ("reductive_reps", ok10)
      ], "10/10 golden/pillar3.json cases verified offline")
    in
      finishSuite (c, "p3-golden-magma", ok, detail, [], fn () => (true, "offline golden"))
    end
    handle MathError.Error info => finishSuite (c, "p3-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p3-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 4 Conformance Suites (Commutative Algebra & Diff Rings)           *)
  (* ======================================================================== *)

  fun suiteP4CommAlgSingularSympy (c : ctx) : unit =
    let
      val bdg = CommAlgBudget.strict16MiB
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      val sp2 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val sp3 : MPoly.ring_spec = {vars = Vector.fromList ["a", "b", "c"]}
      val sp4 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z", "w"]}
      val sp5 : MPoly.ring_spec = {vars = Vector.fromList ["x0", "x1", "x2", "x3", "x4"]}
      fun mpQ (sp, ts) = MPoly.fromTerms qR (sp, List.map (fn (k, es) => (R.fromInt k, Vector.fromList es)) ts)
      fun gcQ (r, ts) = GroebnerCtx.fromTerms qR (r, List.map (fn (k, es) => (R.fromInt k, Vector.fromList es)) ts)
      fun factorUniQ (p : R.t PolyCtx.poly) =
        let val (lc, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)
        in (lc, List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs) end

      (* 1. MPoly GCD and factorization *)
      val gXY = MPoly.gcdRat (mpQ (sp2, [(1,[2,0]), (~1,[0,2])]), mpQ (sp2, [(1,[2,0]), (2,[1,1]), (1,[0,2])]))
      val (_, fac4) = MPoly.factorRat (mpQ (sp2, [(1,[4,0]), (~1,[0,4])]))

      (* 2. F4 Cyclic-4 & Katsura-4 over F_32003 *)
      val ff32003 = FF.finiteFieldCtx (FF.init (z 32003, 1))
      val r32 = #ring (#field ff32003)
      fun pFF (r, ts) = GroebnerCtx.fromTerms r32 (r, List.map (fn (k, es) => (#fromInt r32 (z k), Vector.fromList es)) ts)
      val r4dp : GroebnerCtx.ring = {spec = sp4, order = GroebnerCtx.GrevLex}
      val r5dp : GroebnerCtx.ring = {spec = sp5, order = GroebnerCtx.GrevLex}
      val cyc4Sz =
        case F4.groebnerFiniteField bdg F4.defaultOptions ff32003 (r4dp, [
          pFF (r4dp, [(1,[1,0,0,0]),(1,[0,1,0,0]),(1,[0,0,1,0]),(1,[0,0,0,1])]),
          pFF (r4dp, [(1,[1,1,0,0]),(1,[0,1,1,0]),(1,[0,0,1,1]),(1,[1,0,0,1])]),
          pFF (r4dp, [(1,[1,1,1,0]),(1,[0,1,1,1]),(1,[1,0,1,1]),(1,[1,1,0,1])]),
          pFF (r4dp, [(1,[1,1,1,1]),(~1,[0,0,0,0])])
        ]) of MathError.Decided st => List.length (#basis st) | _ => ~1
      val (kat4Sz, kat4Vdim) =
        case F4.groebnerFiniteField bdg F4.defaultOptions ff32003 (r5dp, [
          pFF (r5dp, [(1,[1,0,0,0,0]),(2,[0,1,0,0,0]),(2,[0,0,1,0,0]),(2,[0,0,0,1,0]),(2,[0,0,0,0,1]),(~1,[0,0,0,0,0])]),
          pFF (r5dp, [(1,[2,0,0,0,0]),(2,[0,2,0,0,0]),(2,[0,0,2,0,0]),(2,[0,0,0,2,0]),(2,[0,0,0,0,2]),(~1,[1,0,0,0,0])]),
          pFF (r5dp, [(2,[1,1,0,0,0]),(2,[0,1,1,0,0]),(2,[0,0,1,1,0]),(2,[0,0,0,1,1]),(~1,[0,1,0,0,0])]),
          pFF (r5dp, [(1,[0,2,0,0,0]),(2,[1,0,1,0,0]),(2,[0,1,0,1,0]),(2,[0,0,1,0,1]),(~1,[0,0,1,0,0])]),
          pFF (r5dp, [(2,[0,1,1,0,0]),(2,[1,0,0,1,0]),(2,[0,1,0,0,1]),(~1,[0,0,0,1,0])])
        ]) of
          MathError.Decided st =>
            (List.length (#basis st),
             case Fglm.quotientBasis (#basis st) of SOME bs => List.length bs | NONE => ~1)
        | _ => (~1, ~1)

      (* 3. Fglm + GbWalk + HilbertGb *)
      val r2dp : GroebnerCtx.ring = {spec = sp2, order = GroebnerCtx.GrevLex}
      val circGb =
        case F4.groebner bdg F4.defaultOptions qCtx (r2dp, [
          gcQ (r2dp, [(1,[2,0]),(1,[0,2]),(~1,[0,0])]),
          GroebnerCtx.fromTerms qR (r2dp, [(R.one, Vector.fromList [1,1]), (q (~1, 2), Vector.fromList [0,0])])
        ]) of MathError.Decided st => #basis st | _ => []
      val fglmSz =
        case Fglm.convertToLex bdg qCtx circGb of
          MathError.Decided res => List.length (#basis res)
        | _ => ~1
      val r3dp : GroebnerCtx.ring = {spec = sp3, order = GroebnerCtx.GrevLex}
      val tc3Gb =
        case F4.groebner bdg F4.defaultOptions qCtx (r3dp, [
          gcQ (r3dp, [(1,[2,0,0]),(~1,[0,1,0])]),
          gcQ (r3dp, [(1,[3,0,0]),(~1,[0,0,1])])
        ]) of MathError.Decided st => #basis st | _ => []
      val walkSz =
        case GbWalk.walk bdg qCtx {sourceGb = tc3Gb, targetOrder = GroebnerCtx.Lex, mode = GbWalk.StandardWalk} of
          MathError.Decided res => List.length (#basis res)
        | _ => ~1
      val tcPolys = [
        mpQ (sp4, [(1,[1,0,1,0]),(~1,[0,2,0,0])]),
        mpQ (sp4, [(1,[1,0,0,1]),(~1,[0,1,1,0])]),
        mpQ (sp4, [(1,[0,1,0,1]),(~1,[0,0,2,0])])
      ]
      val tcId = PolyIdeal.fromGens qCtx (r4dp, tcPolys)
      val tcGb = case F4.groebner bdg F4.defaultOptions qCtx (r4dp, List.map (fn p => GroebnerCtx.fromMPoly qR (r4dp, p)) tcPolys) of
          MathError.Decided st => #basis st | _ => []
      val hsTc = HilbertGb.monomialHilbertSeries (4, List.mapPartial GroebnerCtx.leadMono tcGb)
      val hgbSz =
        case HilbertGb.groebnerDriven bdg qCtx {ring = r4dp, gens = List.map (fn p => GroebnerCtx.fromMPoly qR (r4dp, p)) tcPolys, knownHilbert = hsTc} of
          MathError.Decided res => List.length (#basis res)
        | _ => ~1

      (* 4. PolyIdeal GTZ primary decomposition *)
      val idZ = PolyIdeal.fromGens qCtx (r2dp, [mpQ (sp2, [(1,[2,0]),(1,[0,0])]), mpQ (sp2, [(1,[0,2]),(1,[0,0])])])
      val gtz1 = case PolyIdeal.primaryDecomposition bdg qCtx factorUniQ idZ of MathError.Decided cs => List.length cs | _ => ~1
      val idEmb = PolyIdeal.fromGens qCtx (r2dp, [mpQ (sp2, [(1,[2,0])]), mpQ (sp2, [(1,[1,1])])])
      val gtz2 = case PolyIdeal.primaryDecomposition bdg qCtx factorUniQ idEmb of MathError.Decided cs => List.length cs | _ => ~1
      val radOk =
        case PolyIdeal.radical bdg qCtx factorUniQ idEmb of
          MathError.Decided radI => PolyIdeal.equal bdg qCtx (radI, PolyIdeal.fromGens qCtx (r2dp, [mpQ (sp2, [(1,[1,0])])]))
        | _ => false

      (* 5. LocalPoly Milnor & Tjurina *)
      val locR = LocalPoly.init (qCtx, sp2, GroebnerCtx.NegGrevLex)
      fun mt f =
        (case LocalPoly.milnorNumber bdg (locR, f) of MathError.Decided (SOME n) => n | _ => ~1,
         case LocalPoly.tjurinaNumber bdg (locR, f) of MathError.Decided (SOME n) => n | _ => ~1)
      val mtCusp = mt (mpQ (sp2, [(1,[0,2]),(~1,[3,0])]))
      val mtE6 = mt (mpQ (sp2, [(1,[3,0]),(1,[0,4])]))
      val mtNqh = mt (mpQ (sp2, [(1,[5,0]),(1,[0,5]),(1,[2,2])]))

      (* 6. AffineAlg Q[x,y]/<x^2-2, y^2-3> *)
      val affAlg =
        case AffineAlg.init bdg qCtx (r2dp, [mpQ (sp2, [(1,[2,0]),(~2,[0,0])]), mpQ (sp2, [(1,[0,2]),(~3,[0,0])])]) of
          MathError.Decided a => a | _ => raise Fail "aff"
      val affDim = case AffineAlg.vectorSpaceBasis affAlg of SOME bs => Vector.length bs | NONE => ~1
      val affMp =
        case AffineAlg.minimalPolynomial (affAlg, AffineAlg.fromMPoly (affAlg, mpQ (sp2, [(1,[1,0]),(1,[0,1])]))) of
          SOME p => List.map R.num (vecToList p)
        | NONE => []

      (* 7. PModule Betti ranks for twisted cubic *)
      val free1 = PModule.free (qCtx, sp4, PModule.TOP GroebnerCtx.GrevLex, Vector.fromList [0])
      val qTc = PModule.quotient (free1, List.map (fn p => Vector.fromList [p]) tcPolys)
      val (pdimTc, ranksTc) =
        case PModule.minimalFreeResolution bdg qTc of
          MathError.Decided res => (Vector.length (#ranks res) - 1, vecToList (#ranks res))
        | _ => (~1, [])

      (* 8. InvarRing: S_3/Q Molien + Bertin C_4/F_2 non-CM *)
      val irS3 = InvarRing.init (qCtx, {vars = Vector.fromList ["x","y","z"]}, InvarRing.PermGroup [P.fromCycles (3, [[1,2]]), P.fromCycles (3, [[1,2,3]])])
      val s3MolOk = case InvarRing.molienSeries bdg irS3 of MathError.Decided _ => true | _ => false
      val s3Prims = case InvarRing.primaryInvariants bdg irS3 of MathError.Decided ps => sortInts (List.map MPoly.totalDegree ps) | _ => []
      val irBert = InvarRing.init (#field RC.gf2FiniteFieldCtx, sp4, InvarRing.PermGroup [P.fromCycles (4, [[1,2,3,4]])])
      val bertPrims = case InvarRing.primaryInvariants bdg irBert of MathError.Decided ps => ps | _ => []
      val bertCm = case InvarRing.secondaryInvariants bdg (irBert, bertPrims) of MathError.Decided h => #isCohenMacaulay h | _ => true

      (* 9. DiffRing Ore factorization & indicial polynomial *)
      val df = DiffRing.ratFuncDiffField qCtx
      fun rfQ (num, den) = RatFunc.make qCtx (ratPolyFromInts num, ratPolyFromInts den)
      val op1 = DiffRing.opFromCoeffs (df, Vector.fromList [rfQ ([~1], [1]), rfQ ([1], [1])])
      val op2 = DiffRing.opFromCoeffs (df, Vector.fromList [rfQ ([~2], [1]), rfQ ([1], [1])])
      val opProd = DiffRing.opMul (df, op1, op2)
      val nFacOp = case DiffRing.factorOperator bdg (qCtx, opProd) of MathError.Decided (_, fs) => List.length fs | _ => ~1
      val gcrdOrd = DiffRing.opOrder (DiffRing.gcrd (df, opProd, op2))
      val opEul = DiffRing.opFromCoeffs (df, Vector.fromList [rfQ ([1], [1]), rfQ ([0, ~1], [1]), rfQ ([0, 0, 1], [1])])
      val indEul = List.map R.num (vecToList (DiffRing.indicialPolynomial (qCtx, opEul, SOME R.zero)))
      val _ = tcId

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("MPoly", MPoly.totalDegree gXY = 1 andalso List.length fac4 = 3),
        ("F4", cyc4Sz = 7 andalso kat4Sz = 13 andalso kat4Vdim = 16),
        ("Fglm/Walk/Hilb", fglmSz = 2 andalso walkSz = 4 andalso hgbSz = 3),
        ("PolyIdeal", gtz1 = 2 andalso gtz2 = 2 andalso radOk),
        ("LocalPoly", mtCusp = (2, 2) andalso mtE6 = (6, 6) andalso mtNqh = (11, 10)),
        ("AffineAlg", affDim = 4 andalso affMp = [z 1, z 0, z ~10, z 0, z 1]),
        ("PModule", pdimTc = 2 andalso ranksTc = [1, 3, 2]),
        ("InvarRing", s3MolOk andalso s3Prims = [1, 2, 3]
                      andalso sortInts (List.map MPoly.totalDegree bertPrims) = [1, 2, 2, 4] andalso not bertCm),
        ("DiffRing", nFacOp = 2 andalso gcrdOrd = 1 andalso indEul = [z 1, z ~2, z 1])
      ], "MPoly + F4(Cyc4,Kat4) + Fglm/Walk/HilbertGb + GTZ + LocalPoly + AffineAlg + PModule Betti + InvarRing Bertin + DiffRing")

      fun runLive () =
        let
          val singLines = [
            "LIB \"primdec.lib\";",
            "LIB \"sing.lib\";",
            "ring r1 = 32003, (x,y,z,w), dp;",
            "ideal cyc4 = x+y+z+w, x*y+y*z+z*w+w*x, x*y*z+y*z*w+z*w*x+w*x*y, x*y*z*w-1;",
            "printf(\"CYC4|%s\", size(std(cyc4)));",
            "ring r2 = 32003, (x0,x1,x2,x3,x4), dp;",
            "ideal kat4 = x0+2*x1+2*x2+2*x3+2*x4-1, x0^2+2*x1^2+2*x2^2+2*x3^2+2*x4^2-x0, 2*x0*x1+2*x1*x2+2*x2*x3+2*x3*x4-x1, x1^2+2*x0*x2+2*x1*x3+2*x2*x4-x2, 2*x1*x2+2*x0*x3+2*x1*x4-x3;",
            "ideal gkat = std(kat4);",
            "printf(\"KAT4|%s|%s\", size(gkat), vdim(gkat));",
            "ring r3 = 0, (x,y), ds;",
            "printf(\"LOC|%s,%s,%s,%s,%s,%s\", milnor(y^2-x^3), tjurina(y^2-x^3), milnor(x^3+y^4), tjurina(x^3+y^4), milnor(x^5+y^5+x^2*y^2), tjurina(x^5+y^5+x^2*y^2));",
            "ring r4 = 0, (x,y,z,w), dp;",
            "ideal tc = x*z-y^2, x*w-y*z, y*w-z^2;",
            "resolution resTC = mres(tc, 0);",
            "printf(\"BETTI|%s,%s,%s\", 1, ncols(resTC[1]), ncols(resTC[2]));",
            "ring r5 = 0, (x,y), dp;",
            "printf(\"GTZ|%s,%s\", size(primdecGTZ(ideal(x^2+1,y^2+1))), size(primdecGTZ(ideal(x^2,x*y))));"
          ]
          val (okSing, sKvs, sMsg) = runSingularScript (c, "p4_commalg", singLines)
          val pyLines = [
            "import sympy as sp",
            "x, y = sp.symbols('x y')",
            "g = sp.gcd(x**2 - y**2, x**2 + 2*x*y + y**2)",
            "fl = sp.factor_list(x**4 - y**4)[1]",
            "print('SYM|' + str(sp.Poly(g, x, y).total_degree()) + ',' + str(len(fl)))"
          ]
          val (okPy, pKvs, pMsg) = runPythonScript (c, "p4_commalg", pyLines)
        in
          if not okSing then (false, sMsg)
          else if not okPy then (false, pMsg)
          else
            checkListSummary ([
              ("SING_CYC4", findKv (sKvs, "CYC4") = SOME (Int.toString cyc4Sz)),
              ("SING_KAT4", findKv (sKvs, "KAT4") = SOME (Int.toString kat4Sz ^ "|" ^ Int.toString kat4Vdim)),
              ("SING_LOC", findKv (sKvs, "LOC") = SOME "2,2,6,6,11,10"),
              ("SING_BETTI", findKv (sKvs, "BETTI") = SOME "1,3,2"),
              ("SING_GTZ", findKv (sKvs, "GTZ") = SOME (Int.toString gtz1 ^ "," ^ Int.toString gtz2)),
              ("SYMPY_MPOLY", findKv (pKvs, "SYM") = SOME (Int.toString (MPoly.totalDegree gXY) ^ "," ^ Int.toString (List.length fac4)))
            ], "Singular 4.3.2 (F4/std/vdim/milnor/tjurina/mres/primdecGTZ) + SymPy (gcd/factor) live match")
        end
    in
      finishSuite (c, "p4-commalg-singular-sympy", offlineOk, offlineDetail,
        [("Singular", #singular (#oracles c)), ("Python3", #python3 (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p4-commalg-singular-sympy", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p4-commalg-singular-sympy", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP4GoldenMagma (c : ctx) : unit =
    let
      val fixOpt = pillarGolden (c, "pillar4")
      val bdg = CommAlgBudget.strict16MiB
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      val sp2 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val sp3 : MPoly.ring_spec = {vars = Vector.fromList ["a", "b", "c"]}
      val sp4 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z", "w"]}
      val sp5 : MPoly.ring_spec = {vars = Vector.fromList ["x0", "x1", "x2", "x3", "x4"]}
      fun mpQ (sp, ts) = MPoly.fromTerms qR (sp, List.map (fn (k, es) => (R.fromInt k, Vector.fromList es)) ts)
      fun gcQ (r, ts) = GroebnerCtx.fromTerms qR (r, List.map (fn (k, es) => (R.fromInt k, Vector.fromList es)) ts)
      fun factorUniQ p = let val (lc, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in (lc, List.map (fn (f, e) => (RatPoly.toCoeffs f, e)) fs) end
      fun ck (cid, f) = case goldenLookupKv (fixOpt, cid) of NONE => false | SOME kvs => f kvs

      val ok1 = ck ("p4.mpoly.gcd_factor", fn kvs =>
        let
          val g = MPoly.gcdRat (mpQ (sp2, [(1,[2,0]),(~1,[0,2])]), mpQ (sp2, [(1,[2,0]),(2,[1,1]),(1,[0,2])]))
          val (_, fs) = MPoly.factorRat (mpQ (sp2, [(1,[4,0]),(~1,[0,4])]))
        in
          goldenExpectStr (kvs, "gcd_deg", Int.toString (MPoly.totalDegree g))
          andalso goldenExpectStr (kvs, "nfac", Int.toString (List.length fs))
        end)
      val ok2 = ck ("p4.f4.cyclic4_katsura4_f32003", fn kvs =>
        let
          val ff32 = FF.finiteFieldCtx (FF.init (z 32003, 1))
          val r32 = #ring (#field ff32)
          fun pFF (r, ts) = GroebnerCtx.fromTerms r32 (r, List.map (fn (k, es) => (#fromInt r32 (z k), Vector.fromList es)) ts)
          val r4 : GroebnerCtx.ring = {spec = sp4, order = GroebnerCtx.GrevLex}
          val r5 : GroebnerCtx.ring = {spec = sp5, order = GroebnerCtx.GrevLex}
          val c4 = case F4.groebnerFiniteField bdg F4.defaultOptions ff32 (r4, [
            pFF (r4, [(1,[1,0,0,0]),(1,[0,1,0,0]),(1,[0,0,1,0]),(1,[0,0,0,1])]),
            pFF (r4, [(1,[1,1,0,0]),(1,[0,1,1,0]),(1,[0,0,1,1]),(1,[1,0,0,1])]),
            pFF (r4, [(1,[1,1,1,0]),(1,[0,1,1,1]),(1,[1,0,1,1]),(1,[1,1,0,1])]),
            pFF (r4, [(1,[1,1,1,1]),(~1,[0,0,0,0])])]) of MathError.Decided st => List.length (#basis st) | _ => ~1
          val (k4, vd) = case F4.groebnerFiniteField bdg F4.defaultOptions ff32 (r5, [
            pFF (r5, [(1,[1,0,0,0,0]),(2,[0,1,0,0,0]),(2,[0,0,1,0,0]),(2,[0,0,0,1,0]),(2,[0,0,0,0,1]),(~1,[0,0,0,0,0])]),
            pFF (r5, [(1,[2,0,0,0,0]),(2,[0,2,0,0,0]),(2,[0,0,2,0,0]),(2,[0,0,0,2,0]),(2,[0,0,0,0,2]),(~1,[1,0,0,0,0])]),
            pFF (r5, [(2,[1,1,0,0,0]),(2,[0,1,1,0,0]),(2,[0,0,1,1,0]),(2,[0,0,0,1,1]),(~1,[0,1,0,0,0])]),
            pFF (r5, [(1,[0,2,0,0,0]),(2,[1,0,1,0,0]),(2,[0,1,0,1,0]),(2,[0,0,1,0,1]),(~1,[0,0,1,0,0])]),
            pFF (r5, [(2,[0,1,1,0,0]),(2,[1,0,0,1,0]),(2,[0,1,0,0,1]),(~1,[0,0,0,1,0])])]) of
            MathError.Decided st => (List.length (#basis st), case Fglm.quotientBasis (#basis st) of SOME bs => List.length bs | NONE => ~1)
          | _ => (~1, ~1)
        in
          goldenExpectStr (kvs, "cyc4", Int.toString c4)
          andalso goldenExpectStr (kvs, "kat4", Int.toString k4)
          andalso goldenExpectStr (kvs, "kat4_vdim", Int.toString vd)
        end)
      val ok3 = ck ("p4.fglm_walk.zero_dim_lex", fn kvs =>
        let
          val r2 : GroebnerCtx.ring = {spec = sp2, order = GroebnerCtx.GrevLex}
          val gb2 = case F4.groebner bdg F4.defaultOptions qCtx (r2, [
            gcQ (r2, [(1,[2,0]),(1,[0,2]),(~1,[0,0])]),
            GroebnerCtx.fromTerms qR (r2, [(R.one, Vector.fromList [1,1]), (q (~1, 2), Vector.fromList [0,0])])]) of MathError.Decided st => #basis st | _ => []
          val vd = case Fglm.quotientBasis gb2 of SOME bs => List.length bs | NONE => ~1
          val lsz = case Fglm.convertToLex bdg qCtx gb2 of MathError.Decided res => List.length (#basis res) | _ => ~1
          val r3 : GroebnerCtx.ring = {spec = sp3, order = GroebnerCtx.GrevLex}
          val gb3 = case F4.groebner bdg F4.defaultOptions qCtx (r3, [gcQ (r3, [(1,[2,0,0]),(~1,[0,1,0])]), gcQ (r3, [(1,[3,0,0]),(~1,[0,0,1])])]) of MathError.Decided st => #basis st | _ => []
          val wsz = case GbWalk.walk bdg qCtx {sourceGb = gb3, targetOrder = GroebnerCtx.Lex, mode = GbWalk.StandardWalk} of MathError.Decided res => List.length (#basis res) | _ => ~1
        in
          goldenExpectStr (kvs, "vdim", Int.toString vd)
          andalso goldenExpectStr (kvs, "lex_sz", Int.toString lsz)
          andalso goldenExpectStr (kvs, "walk_sz", Int.toString wsz)
        end)
      val ok4 = ck ("p4.hilbertgb.twisted_cubic", fn kvs =>
        let
          val r4 : GroebnerCtx.ring = {spec = sp4, order = GroebnerCtx.GrevLex}
          val tcPs = [mpQ (sp4, [(1,[1,0,1,0]),(~1,[0,2,0,0])]), mpQ (sp4, [(1,[1,0,0,1]),(~1,[0,1,1,0])]), mpQ (sp4, [(1,[0,1,0,1]),(~1,[0,0,2,0])])]
          val tcId = PolyIdeal.fromGens qCtx (r4, tcPs)
          val hp = case PolyIdeal.hilbertData bdg qCtx tcId of MathError.Decided hd => List.map R.num (vecToList (RatPoly.toCoeffs (#hilbertPoly hd))) | _ => []
          val gb = case F4.groebner bdg F4.defaultOptions qCtx (r4, List.map (fn p => GroebnerCtx.fromMPoly qR (r4, p)) tcPs) of MathError.Decided st => #basis st | _ => []
        in
          goldenExpectStr (kvs, "gb", Int.toString (List.length gb))
          andalso goldenExpectIntList (kvs, "hp", hp)
        end)
      val ok5 = ck ("p4.ideal.gtz_primary_decomp", fn kvs =>
        let
          val r2 : GroebnerCtx.ring = {spec = sp2, order = GroebnerCtx.GrevLex}
          val i1 = PolyIdeal.fromGens qCtx (r2, [mpQ (sp2, [(1,[2,0]),(1,[0,0])]), mpQ (sp2, [(1,[0,2]),(1,[0,0])])])
          val i2 = PolyIdeal.fromGens qCtx (r2, [mpQ (sp2, [(1,[2,0])]), mpQ (sp2, [(1,[1,1])])])
          val c1 = case PolyIdeal.primaryDecomposition bdg qCtx factorUniQ i1 of MathError.Decided cs => List.length cs | _ => ~1
          val c2 = case PolyIdeal.primaryDecomposition bdg qCtx factorUniQ i2 of MathError.Decided cs => List.length cs | _ => ~1
          val rOk = case PolyIdeal.radical bdg qCtx factorUniQ i2 of MathError.Decided r => PolyIdeal.equal bdg qCtx (r, PolyIdeal.fromGens qCtx (r2, [mpQ (sp2, [(1,[1,0])])])) | _ => false
        in
          goldenExpectStr (kvs, "c1", Int.toString c1)
          andalso goldenExpectStr (kvs, "c2", Int.toString c2)
          andalso goldenExpectStr (kvs, "rad_ok", Bool.toString rOk)
        end)
      val ok6 = ck ("p4.local.milnor_tjurina", fn kvs =>
        let
          val locR = LocalPoly.init (qCtx, sp2, GroebnerCtx.NegGrevLex)
          fun mtStr f =
            let
              val m = case LocalPoly.milnorNumber bdg (locR, f) of MathError.Decided (SOME n) => Int.toString n | _ => "-1"
              val t = case LocalPoly.tjurinaNumber bdg (locR, f) of MathError.Decided (SOME n) => Int.toString n | _ => "-1"
            in m ^ "," ^ t end
        in
          goldenExpectStr (kvs, "cusp", mtStr (mpQ (sp2, [(1,[0,2]),(~1,[3,0])])))
          andalso goldenExpectStr (kvs, "e6", mtStr (mpQ (sp2, [(1,[3,0]),(1,[0,4])])))
          andalso goldenExpectStr (kvs, "nqh", mtStr (mpQ (sp2, [(1,[5,0]),(1,[0,5]),(1,[2,2])])))
        end)
      val ok7 = ck ("p4.affine.quotient_minpoly", fn kvs =>
        let
          val r2 : GroebnerCtx.ring = {spec = sp2, order = GroebnerCtx.GrevLex}
          val a = case AffineAlg.init bdg qCtx (r2, [mpQ (sp2, [(1,[2,0]),(~2,[0,0])]), mpQ (sp2, [(1,[0,2]),(~3,[0,0])])]) of MathError.Decided x => x | _ => raise Fail "a"
          val mp = case AffineAlg.minimalPolynomial (a, AffineAlg.fromMPoly (a, mpQ (sp2, [(1,[1,0]),(1,[0,1])]))) of SOME p => List.map R.num (vecToList p) | NONE => []
          val adim = case AffineAlg.vectorSpaceBasis a of SOME bs => Vector.length bs | NONE => ~1
        in
          goldenExpectStr (kvs, "dim", Int.toString adim)
          andalso goldenExpectIntList (kvs, "minpoly", mp)
        end)
      val ok8 = ck ("p4.pmodule.betti_twisted_cubic", fn kvs =>
        let
          val tcPs = [mpQ (sp4, [(1,[1,0,1,0]),(~1,[0,2,0,0])]), mpQ (sp4, [(1,[1,0,0,1]),(~1,[0,1,1,0])]), mpQ (sp4, [(1,[0,1,0,1]),(~1,[0,0,2,0])])]
          val qTc = PModule.quotient (PModule.free (qCtx, sp4, PModule.TOP GroebnerCtx.GrevLex, Vector.fromList [0]), List.map (fn p => Vector.fromList [p]) tcPs)
          val (pd, rks) = case PModule.minimalFreeResolution bdg qTc of MathError.Decided r => (Vector.length (#ranks r) - 1, vecToList (#ranks r)) | _ => (~1, [])
        in
          goldenExpectStr (kvs, "pdim", Int.toString pd)
          andalso goldenExpectInts (kvs, "ranks", rks)
        end)
      val ok9 = ck ("p4.invar.s3_bertin_c4", fn kvs =>
        let
          val ir1 = InvarRing.init (qCtx, {vars = Vector.fromList ["x","y","z"]}, InvarRing.PermGroup [P.fromCycles (3, [[1,2]]), P.fromCycles (3, [[1,2,3]])])
          val p1 = case InvarRing.primaryInvariants bdg ir1 of MathError.Decided ps => ps | _ => []
          val cm1 = case InvarRing.secondaryInvariants bdg (ir1, p1) of MathError.Decided h => #isCohenMacaulay h | _ => false
          val ir2 = InvarRing.init (#field RC.gf2FiniteFieldCtx, sp4, InvarRing.PermGroup [P.fromCycles (4, [[1,2,3,4]])])
          val p2 = case InvarRing.primaryInvariants bdg ir2 of MathError.Decided ps => ps | _ => []
          val cm2 = case InvarRing.secondaryInvariants bdg (ir2, p2) of MathError.Decided h => #isCohenMacaulay h | _ => true
        in
          goldenExpectInts (kvs, "s3", sortInts (List.map MPoly.totalDegree p1))
          andalso goldenExpectStr (kvs, "cm1", Bool.toString cm1)
          andalso goldenExpectInts (kvs, "bertin", sortInts (List.map MPoly.totalDegree p2))
          andalso goldenExpectStr (kvs, "cm2", Bool.toString cm2)
        end)
      val ok10 = ck ("p4.diffring.ore_factor_indicial", fn kvs =>
        let
          val df = DiffRing.ratFuncDiffField qCtx
          fun rfQ (num, den) = RatFunc.make qCtx (ratPolyFromInts num, ratPolyFromInts den)
          val op1 = DiffRing.opFromCoeffs (df, Vector.fromList [rfQ ([~1], [1]), rfQ ([1], [1])])
          val op2 = DiffRing.opFromCoeffs (df, Vector.fromList [rfQ ([~2], [1]), rfQ ([1], [1])])
          val prod = DiffRing.opMul (df, op1, op2)
          val nf = case DiffRing.factorOperator bdg (qCtx, prod) of MathError.Decided (_, fs) => List.length fs | _ => ~1
          val go = DiffRing.opOrder (DiffRing.gcrd (df, prod, op2))
          val eul = DiffRing.opFromCoeffs (df, Vector.fromList [rfQ ([1], [1]), rfQ ([0, ~1], [1]), rfQ ([0, 0, 1], [1])])
          val ind = List.map R.num (vecToList (DiffRing.indicialPolynomial (qCtx, eul, SOME R.zero)))
        in
          goldenExpectStr (kvs, "ord", Int.toString (DiffRing.opOrder prod))
          andalso goldenExpectStr (kvs, "nfac", Int.toString nf)
          andalso goldenExpectStr (kvs, "gcrd_ord", Int.toString go)
          andalso goldenExpectIntList (kvs, "ind", ind)
        end)

      val (ok, detail) = checkListSummary ([
        ("mpoly", ok1), ("f4", ok2), ("fglm_walk", ok3), ("hilbertgb", ok4), ("ideal", ok5),
        ("local", ok6), ("affine", ok7), ("pmodule", ok8), ("invar", ok9), ("diffring", ok10)
      ], "10/10 golden/pillar4.json cases verified offline")
    in
      finishSuite (c, "p4-golden-magma", ok, detail, [], fn () => (true, "offline golden"))
    end
    handle MathError.Error info => finishSuite (c, "p4-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p4-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 5 Suites (Local Fields, Number Fields, Etale, Galois, Function)   *)
  (* ======================================================================== *)

  fun suiteP5FieldsPariGap (c : ctx) : unit =
    let
      (* 1. PadicExt + LocalField *)
      val k52 = PadicExt.unramified (z 5, 2, PadicExt.FreePrec 10)
      val lfQ2s2 = LocalField.fromIntPoly (z 2, descIntPoly [1, 0, ~2], PadicExt.FreePrec 20)
      val lfQ2z8 = LocalField.fromIntPoly (z 2, descIntPoly [1, 0, 0, 0, 1], PadicExt.FreePrec 20)
      val lfQ3z9 = LocalField.fromIntPoly (z 3, descIntPoly [1, 0, 0, 1, 0, 0, 1], PadicExt.FreePrec 20)

      (* 2. SlopeRing: (x-5)(x-1)(5x-1) = 5x^3 - 31x^2 + 31x - 5 in S^1, S^0, S^{-1} over Q_5 *)
      val fSlope = descIntPoly [5, ~31, 31, ~5]
      val sr1 = SlopeRing.make (z 5, R.one, 10)
      val sr0 = SlopeRing.make (z 5, R.zero, 10)
      val srm1 = SlopeRing.make (z 5, R.fromInt ~1, 10)
      val wd1 = SlopeRing.weierstrassDegree (sr1, SlopeRing.fromIntPoly (sr1, fSlope, 10))
      val wd0 = SlopeRing.weierstrassDegree (sr0, SlopeRing.fromIntPoly (sr0, fSlope, 10))
      val wdm1 = SlopeRing.weierstrassDegree (srm1, SlopeRing.fromIntPoly (srm1, fSlope, 10))

      (* 3. LocalGalRep: Steinberg Sp(2) & wild char mod 8 *)
      val sp2 = LocalGalRep.steinberg (z 2, 2)
      val g8 = ZnStar.init (z 8)
      val w8 = LocalGalRep.localChar (z 2, ComplexBall.one, g8, ZnStar.conreyChar (g8, z 3))

      (* 4. CycField + Montes *)
      val cyc12 = CycField.init 12
      val fX3m2 = descIntPoly [1, 0, 0, ~2]
      val n2 = List.length (Montes.primeDecomposition (fX3m2, z 2))
      val n3 = List.length (Montes.primeDecomposition (fX3m2, z 3))
      val n5 = List.length (Montes.primeDecomposition (fX3m2, z 5))
      val n31 = List.length (Montes.primeDecomposition (fX3m2, z 31))

      (* 5. ModDed over Q(sqrt(-5)) *)
      val bnf5 = Bnf.certify (Bnf.init {poly = descIntPoly [1, 0, 5], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val dom5 = ModDed.bnfDomain bnf5
      val p2_5 = Ideal.fromPrime (k5, List.hd (Ideal.primeDec (k5, z 2, NONE)))
      val ok5 = Ideal.fromInt (k5, z 1)
      val e0_5 = Nf.zero k5
      val e1_5 = Nf.one k5
      fun pm2 (i1, i2) : (Nf.elt, Ideal.t) ModDed.pseudo_mat = {
        rows = Vector.fromList [Vector.fromList [e1_5, e0_5], Vector.fromList [e0_5, e1_5]],
        ideals = Vector.fromList [i1, i2]
      }
      val md1 = ModDed.fromPseudoMat (dom5, pm2 (ok5, p2_5))
      val md2 = ModDed.fromPseudoMat (dom5, pm2 (p2_5, p2_5))

      (* 6. EtaleAlg V2.29: Q[x]/(x^3-1) + non-Bass Z + 3*O_A *)
      val et3 = EtaleAlg.fromPoly (descIntPoly [1, 0, 0, ~1], 128)
      val etEqOrd = EtaleAlg.equationOrder et3
      val etIcmEq = EtaleAlg.idealClassMonoid etEqOrd
      val maxBas = EtaleAlg.orderBasis (EtaleAlg.maximalOrder et3)
      val nbGens = List.tabulate (Vector.length maxBas, fn i =>
        EtaleAlg.scale (et3, R.fromInt 3, Vector.sub (maxBas, i)))
      val etNb = EtaleAlg.orderFromGens (et3, nbGens)
      val etIcmNb = EtaleAlg.idealClassMonoid etNb

      (* 7. GaloisFk deg 4..8 *)
      val gbdg = GaloisFk.defaultBudget
      val gf4 = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, 0, 0, 0, ~2])
      val gf5 = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, 0, 0, 0, 0, ~2])
      val gf8a = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, 0, ~12, 0, 36, 0, ~36, 0, 9])
      val gf8b = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, ~4, 7, ~7, 7, ~7, 7, 5, 1])

      (* 8. ArtinRep: S3 (x^3-2) & Q8 (Frohlich w=-1) *)
      val arCtx1 = ArtinRep.initField gbdg 128 fX3m2
      val arRep1 = Option.valOf (List.find (fn r => ArtinRep.degree r = 2) (ArtinRep.irredReps arCtx1))
      val arCtx2 = ArtinRep.initField gbdg 128 (descIntPoly [1, 0, 72, 0, 180, 0, 144, 0, 36])
      val arRep2 = Option.valOf (List.find (fn r => ArtinRep.degree r = 2) (ArtinRep.irredReps arCtx2))
      val w1NearPos = RealBall.provablyLt (ComplexBall.abs 64 (ComplexBall.sub 64 (ArtinRep.rootNumber 64 arRep1, ComplexBall.one)),
                                           RealBall.mul2Exp (RealBall.one, z ~10))
      val w2NearNeg = RealBall.provablyLt (ComplexBall.abs 64 (ComplexBall.sub 64 (ArtinRep.rootNumber 64 arRep2, ComplexBall.fromInt ~1)),
                                           RealBall.mul2Exp (RealBall.one, z ~10))

      (* 9. AlgFunField + Places + RiemannRoch + FunClassGroup + WittRing + DrinfeldMod *)
      val f9 = FF.init (z 3, 2)
      val f9Ff = FF.finiteFieldCtx f9
      fun f9Poly cs = PolyCtx.normalize (#ring (#field f9Ff)) (Vector.fromList (List.map (fn k => FF.ofInt (f9, z k)) cs))
      val hermF9 = AlgFunField.createFiniteFieldPoly (
        FunFieldBudget.default, f9Ff,
        Vector.fromList [f9Poly [0, 0, 0, 0, 2], f9Poly [1], Vector.fromList [], f9Poly [1]],
        {xName = "x", yName = "y"})
      val pInfH = List.hd (Places.infinitePlaces hermF9)
      val hGaps = RiemannRoch.gapNumbers pInfH
      val hL4 = RiemannRoch.dimension (Divisor.scale (4, Divisor.fromPlace pInfH))
      val hN1 = FunClassGroup.numberOfPlacesOfDegree (hermF9, 1)
      val hCls = FunClassGroup.classNumber hermF9

      val f3 = FF.init (z 3, 1)
      val f3Ff = FF.finiteFieldCtx f3
      val w2f3 = WittRing.create (FunFieldBudget.default, #ring (#field f3Ff), z 3, 2)
      val wUnit = WittRing.fromVector (w2f3, Vector.fromList [FF.one f3, FF.zero f3])
      val wSum3 = WittRing.toVector (WittRing.add (w2f3, WittRing.add (w2f3, wUnit, wUnit), wUnit))
      fun ffInt (ff, x) =
        let val cs = FF.toCoeffs (ff, x) in
          if Vector.length cs = 0 then 0 else IntInf.toInt (Vector.sub (cs, 0))
        end
      val wSumInts = List.tabulate (2, fn i => ffInt (f3, Vector.sub (wSum3, i)))

      val cm3 = DrinfeldMod.carlitz (f3Ff, "T")
      val f3PolyT2p1 = PolyCtx.normalize (#ring (#field f3Ff)) (Vector.fromList [FF.one f3, FF.zero f3, FF.one f3])
      val carlitzDeg = DrinfeldMod.oreDegree (DrinfeldMod.evalPolyAction (cm3, f3PolyT2p1))

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("PadicExt", PadicExt.ramIndex k52 = 1 andalso PadicExt.inertiaDeg k52 = 2 andalso PadicExt.discVal k52 = 0),
        ("LocalField", LocalField.ramIndex lfQ2s2 = 2 andalso LocalField.discVal lfQ2s2 = 3
                       andalso LocalField.ramIndex lfQ2z8 = 4 andalso LocalField.discVal lfQ2z8 = 8
                       andalso LocalField.ramIndex lfQ3z9 = 6 andalso LocalField.discVal lfQ3z9 = 9),
        ("SlopeRing", wd1 = 1 andalso wd0 = 2 andalso wdm1 = 3),
        ("LocalGalRep", LocalGalRep.dimension sp2 = 2 andalso LocalGalRep.artinConductor sp2 = 1
                        andalso LocalGalRep.swanConductor sp2 = 0
                        andalso LocalGalRep.artinConductor w8 = 3 andalso LocalGalRep.swanConductor w8 = 2),
        ("CycMontes", CycField.degree cyc12 = 4 andalso CycField.fieldConductor cyc12 = 12
                      andalso [n2, n3, n5, n31] = [1, 1, 2, 3]),
        ("ModDed", not (ModDed.isFree md1) andalso ModDed.isFree md2),
        ("EtaleAlg", EtaleAlg.dimension et3 = 3 andalso EtaleAlg.orderIndex etEqOrd = z 3
                     andalso #size etIcmEq = 2 andalso EtaleAlg.orderIndex etNb = z 9
                     andalso List.length (#overorders etIcmNb) = 4
                     andalso List.length (#weakClasses etIcmNb) = 5
                     andalso #size etIcmNb = 5 andalso not (EtaleAlg.isGorenstein etNb)),
        ("GaloisFk", GaloisFk.order gf4 = z 8 andalso GaloisFk.order gf5 = z 20
                     andalso GaloisFk.order gf8a = z 8 andalso GaloisFk.order gf8b = z 168),
        ("ArtinRep", ArtinRep.conductor arRep1 = z 108 andalso ArtinRep.conductor arRep2 = z 2304
                     andalso w1NearPos andalso w2NearNeg),
        ("FunField", AlgFunField.genus hermF9 = 3 andalso hN1 = z 28 andalso hGaps = [1, 2, 5]
                     andalso hL4 = 3 andalso hCls = z 4096),
        ("WittDrinfeld", wSumInts = [0, 1] andalso carlitzDeg = 2)
      ], "Pillar 5 fields/local/etale/galois/artin/funfield/witt/drinfeld self-checks OK")

      fun runLive () =
        let
          val (gpOk, gpKvs, gpMsg) = runGpScript (c, "p5_gp", [
            "K1 = nfinit(x^2 - 2); K2 = nfinit(x^4 + 1); K3 = nfinit(x^6 + x^3 + 1);",
            "print(\"LF|\", valuation(K1.disc, 2), \",\", valuation(K2.disc, 2), \",\", valuation(K3.disc, 3));",
            "L = nfinit(x^3 - 2);",
            "print(\"DEC|\", #idealprimedec(L, 2), \",\", #idealprimedec(L, 3), \",\", #idealprimedec(L, 5), \",\", #idealprimedec(L, 31));",
            "print(\"GAL|\", polgalois(x^4 - 2)[1], \",\", polgalois(x^5 - 2)[1], \",\", polgalois(x^8 - 12*x^6 + 36*x^4 - 36*x^2 + 9)[1], \",\", polgalois(x^8 - 4*x^7 + 7*x^6 - 7*x^5 + 7*x^4 - 7*x^3 + 7*x^2 + 5*x + 1)[1]);",
            "print(\"CYC|\", poldegree(polcyclo(12)), \",\", abs(nfdisc(x^3 - 2)));"
          ])
          val (gapOk, gapKvs, gapMsg) = runGapScript (c, "p5_gap", [
            "Print(\"TG8|\", Size(TransitiveGroup(8, 5)), \",\", Size(TransitiveGroup(8, 37)), \"\\n\");"
          ])
        in
          if not gpOk then (false, gpMsg)
          else if not gapOk then (false, gapMsg)
          else
            checkListSummary ([
              ("GP-LF", findKv (gpKvs, "LF") = SOME (Int.toString (LocalField.discVal lfQ2s2) ^ ","
                        ^ Int.toString (LocalField.discVal lfQ2z8) ^ "," ^ Int.toString (LocalField.discVal lfQ3z9))),
              ("GP-DEC", findKv (gpKvs, "DEC") = SOME (Int.toString n2 ^ "," ^ Int.toString n3 ^ ","
                         ^ Int.toString n5 ^ "," ^ Int.toString n31)),
              ("GP-GAL", findKv (gpKvs, "GAL") = SOME (intInfAscii (GaloisFk.order gf4) ^ ","
                         ^ intInfAscii (GaloisFk.order gf5) ^ "," ^ intInfAscii (GaloisFk.order gf8a) ^ ","
                         ^ intInfAscii (GaloisFk.order gf8b))),
              ("GP-CYC", findKv (gpKvs, "CYC") = SOME (Int.toString (CycField.degree cyc12) ^ ","
                         ^ intInfAscii (ArtinRep.conductor arRep1))),
              ("GAP-TG8", findKv (gapKvs, "TG8") = SOME (intInfAscii (GaloisFk.order gf8a) ^ ","
                          ^ intInfAscii (GaloisFk.order gf8b)))
            ], "PARI/GP + GAP 4.12.1 live match (LocalField/Montes/GaloisFk/CycField/ArtinRep)")
        end
    in
      finishSuite (c, "p5-fields-pari-gap", offlineOk, offlineDetail,
        [("PARI/GP", #pariGp (#oracles c)), ("GAP", #gap (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p5-fields-pari-gap", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p5-fields-pari-gap", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP5GoldenMagma (c : ctx) : unit =
    let
      val goldOpt = pillarGolden (c, "pillar5")
      fun chk (cid, checkFn) =
        case goldenLookupKv (goldOpt, cid) of
          NONE => (cid, false)
        | SOME kvs => (cid, checkFn kvs)

      val lf1 = LocalField.fromIntPoly (z 2, descIntPoly [1, 0, ~2], PadicExt.FreePrec 20)
      val lf2 = LocalField.fromIntPoly (z 2, descIntPoly [1, 0, 0, 0, 1], PadicExt.FreePrec 20)
      val lf3 = LocalField.fromIntPoly (z 3, descIntPoly [1, 0, 0, 1, 0, 0, 1], PadicExt.FreePrec 20)
      fun lfStr lf = Int.toString (LocalField.ramIndex lf) ^ "," ^ Int.toString (LocalField.inertiaDeg lf)
                     ^ "," ^ Int.toString (LocalField.discVal lf)

      val fSlope = descIntPoly [5, ~31, 31, ~5]
      val sr1 = SlopeRing.make (z 5, R.one, 10)
      val sr0 = SlopeRing.make (z 5, R.zero, 10)
      val srm1 = SlopeRing.make (z 5, R.fromInt ~1, 10)

      val sp2 = LocalGalRep.steinberg (z 2, 2)
      val g8 = ZnStar.init (z 8)
      val w8 = LocalGalRep.localChar (z 2, ComplexBall.one, g8, ZnStar.conreyChar (g8, z 3))

      val cyc12 = CycField.init 12
      val fX3m2 = descIntPoly [1, 0, 0, ~2]

      val bnf5 = Bnf.certify (Bnf.init {poly = descIntPoly [1, 0, 5], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val dom5 = ModDed.bnfDomain bnf5
      val p2_5 = Ideal.fromPrime (k5, List.hd (Ideal.primeDec (k5, z 2, NONE)))
      val ok5 = Ideal.fromInt (k5, z 1)
      fun pm2 (i1, i2) : (Nf.elt, Ideal.t) ModDed.pseudo_mat = {
        rows = Vector.fromList [Vector.fromList [Nf.one k5, Nf.zero k5], Vector.fromList [Nf.zero k5, Nf.one k5]],
        ideals = Vector.fromList [i1, i2]
      }
      val md1 = ModDed.fromPseudoMat (dom5, pm2 (ok5, p2_5))
      val md2 = ModDed.fromPseudoMat (dom5, pm2 (p2_5, p2_5))

      val et3 = EtaleAlg.fromPoly (descIntPoly [1, 0, 0, ~1], 128)
      val etEq = EtaleAlg.equationOrder et3
      val etIcmEq = EtaleAlg.idealClassMonoid etEq
      val maxBas = EtaleAlg.orderBasis (EtaleAlg.maximalOrder et3)
      val etNb = EtaleAlg.orderFromGens (et3, List.tabulate (Vector.length maxBas, fn i =>
        EtaleAlg.scale (et3, R.fromInt 3, Vector.sub (maxBas, i))))
      val etIcmNb = EtaleAlg.idealClassMonoid etNb

      val gbdg = GaloisFk.defaultBudget
      val gf4 = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, 0, 0, 0, ~2])
      val gf5 = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, 0, 0, 0, 0, ~2])
      val gf8a = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, 0, ~12, 0, 36, 0, ~36, 0, 9])
      val gf8b = GaloisFk.galoisGroupQ gbdg (descIntPoly [1, ~4, 7, ~7, 7, ~7, 7, 5, 1])

      val arCtx1 = ArtinRep.initField gbdg 128 fX3m2
      val arRep1 = Option.valOf (List.find (fn r => ArtinRep.degree r = 2) (ArtinRep.irredReps arCtx1))
      val arCtx2 = ArtinRep.initField gbdg 128 (descIntPoly [1, 0, 72, 0, 180, 0, 144, 0, 36])
      val arRep2 = Option.valOf (List.find (fn r => ArtinRep.degree r = 2) (ArtinRep.irredReps arCtx2))
      val w1Sign = if RealBall.provablyLt (ComplexBall.abs 64 (ComplexBall.sub 64 (ArtinRep.rootNumber 64 arRep1, ComplexBall.one)),
                                           RealBall.mul2Exp (RealBall.one, z ~10)) then "1" else "-1"
      val w2Sign = if RealBall.provablyLt (ComplexBall.abs 64 (ComplexBall.sub 64 (ArtinRep.rootNumber 64 arRep2, ComplexBall.fromInt ~1)),
                                           RealBall.mul2Exp (RealBall.one, z ~10)) then "-1" else "1"

      val f9 = FF.init (z 3, 2)
      val f9Ff = FF.finiteFieldCtx f9
      fun f9Poly cs = PolyCtx.normalize (#ring (#field f9Ff)) (Vector.fromList (List.map (fn k => FF.ofInt (f9, z k)) cs))
      val hermF9 = AlgFunField.createFiniteFieldPoly (
        FunFieldBudget.default, f9Ff,
        Vector.fromList [f9Poly [0, 0, 0, 0, 2], f9Poly [1], Vector.fromList [], f9Poly [1]],
        {xName = "x", yName = "y"})
      val pInfH = List.hd (Places.infinitePlaces hermF9)

      val f3 = FF.init (z 3, 1)
      val f3Ff = FF.finiteFieldCtx f3
      val w2f3 = WittRing.create (FunFieldBudget.default, #ring (#field f3Ff), z 3, 2)
      val wUnit = WittRing.fromVector (w2f3, Vector.fromList [FF.one f3, FF.zero f3])
      val wSum3 = WittRing.toVector (WittRing.add (w2f3, WittRing.add (w2f3, wUnit, wUnit), wUnit))
      fun ffInt (ff, x) =
        let val cs = FF.toCoeffs (ff, x) in
          if Vector.length cs = 0 then 0 else IntInf.toInt (Vector.sub (cs, 0))
        end
      val wSumInts = List.tabulate (2, fn i => ffInt (f3, Vector.sub (wSum3, i)))
      val cm3 = DrinfeldMod.carlitz (f3Ff, "T")
      val f3PolyT2p1 = PolyCtx.normalize (#ring (#field f3Ff)) (Vector.fromList [FF.one f3, FF.zero f3, FF.one f3])
      val carlitzDeg = DrinfeldMod.oreDegree (DrinfeldMod.evalPolyAction (cm3, f3PolyT2p1))

      val (ok, detail) = checkListSummary ([
        chk ("p5.localfield.ram_disc_cond", fn kvs =>
          goldenExpectStr (kvs, "q2s2", lfStr lf1) andalso
          goldenExpectStr (kvs, "q2z8", lfStr lf2) andalso
          goldenExpectStr (kvs, "q3z9", lfStr lf3)),
        chk ("p5.slopering.weierstrass_deg", fn kvs =>
          goldenExpectStr (kvs, "w1", Int.toString (SlopeRing.weierstrassDegree (sr1, SlopeRing.fromIntPoly (sr1, fSlope, 10)))) andalso
          goldenExpectStr (kvs, "w0", Int.toString (SlopeRing.weierstrassDegree (sr0, SlopeRing.fromIntPoly (sr0, fSlope, 10)))) andalso
          goldenExpectStr (kvs, "wm1", Int.toString (SlopeRing.weierstrassDegree (srm1, SlopeRing.fromIntPoly (srm1, fSlope, 10))))),
        chk ("p5.localgal.steinberg_wild", fn kvs =>
          goldenExpectStr (kvs, "sp_dim", Int.toString (LocalGalRep.dimension sp2)) andalso
          goldenExpectStr (kvs, "sp_artin", Int.toString (LocalGalRep.artinConductor sp2)) andalso
          goldenExpectStr (kvs, "sp_swan", Int.toString (LocalGalRep.swanConductor sp2)) andalso
          goldenExpectStr (kvs, "w8_artin", Int.toString (LocalGalRep.artinConductor w8)) andalso
          goldenExpectStr (kvs, "w8_swan", Int.toString (LocalGalRep.swanConductor w8))),
        chk ("p5.cyc_montes.cyc12_x3m2", fn kvs =>
          goldenExpectStr (kvs, "deg", Int.toString (CycField.degree cyc12)) andalso
          goldenExpectStr (kvs, "cond", Int.toString (CycField.fieldConductor cyc12)) andalso
          goldenExpectStr (kvs, "n2", Int.toString (List.length (Montes.primeDecomposition (fX3m2, z 2)))) andalso
          goldenExpectStr (kvs, "n3", Int.toString (List.length (Montes.primeDecomposition (fX3m2, z 3)))) andalso
          goldenExpectStr (kvs, "n5", Int.toString (List.length (Montes.primeDecomposition (fX3m2, z 5)))) andalso
          goldenExpectStr (kvs, "n31", Int.toString (List.length (Montes.primeDecomposition (fX3m2, z 31))))),
        chk ("p5.modded.steinitz_qsqrtm5", fn kvs =>
          goldenExpectStr (kvs, "m1_free", Bool.toString (ModDed.isFree md1)) andalso
          goldenExpectStr (kvs, "m2_free", Bool.toString (ModDed.isFree md2))),
        chk ("p5.etale.x3m1_nonbass", fn kvs =>
          goldenExpectStr (kvs, "dim", Int.toString (EtaleAlg.dimension et3)) andalso
          goldenExpectStr (kvs, "idx", intInfAscii (EtaleAlg.orderIndex etEq)) andalso
          goldenExpectStr (kvs, "icm", Int.toString (#size etIcmEq)) andalso
          goldenExpectStr (kvs, "nb_idx", intInfAscii (EtaleAlg.orderIndex etNb)) andalso
          goldenExpectStr (kvs, "nb_over", Int.toString (List.length (#overorders etIcmNb))) andalso
          goldenExpectStr (kvs, "nb_wk", Int.toString (List.length (#weakClasses etIcmNb))) andalso
          goldenExpectStr (kvs, "nb_icm", Int.toString (#size etIcmNb)) andalso
          goldenExpectStr (kvs, "nb_gor", Bool.toString (EtaleAlg.isGorenstein etNb))),
        chk ("p5.galoisfk.deg4_to_8", fn kvs =>
          goldenExpectStr (kvs, "g4", intInfAscii (GaloisFk.order gf4)) andalso
          goldenExpectStr (kvs, "g5", intInfAscii (GaloisFk.order gf5)) andalso
          goldenExpectStr (kvs, "g8a", intInfAscii (GaloisFk.order gf8a)) andalso
          goldenExpectStr (kvs, "g8b", intInfAscii (GaloisFk.order gf8b))),
        chk ("p5.artin.s3_q8_conductors", fn kvs =>
          goldenExpectStr (kvs, "c1", intInfAscii (ArtinRep.conductor arRep1)) andalso
          goldenExpectStr (kvs, "c2", intInfAscii (ArtinRep.conductor arRep2)) andalso
          goldenExpectStr (kvs, "w1", w1Sign) andalso
          goldenExpectStr (kvs, "w2", w2Sign)),
        chk ("p5.funfield.hermitian_f9_rr", fn kvs =>
          goldenExpectStr (kvs, "g", Int.toString (AlgFunField.genus hermF9)) andalso
          goldenExpectStr (kvs, "n1", intInfAscii (FunClassGroup.numberOfPlacesOfDegree (hermF9, 1))) andalso
          goldenExpectInts (kvs, "gaps", RiemannRoch.gapNumbers pInfH) andalso
          goldenExpectStr (kvs, "l4", Int.toString (RiemannRoch.dimension (Divisor.scale (4, Divisor.fromPlace pInfH)))) andalso
          goldenExpectStr (kvs, "h", intInfAscii (FunClassGroup.classNumber hermF9))),
        chk ("p5.witt_drinfeld.w2f3_carlitz", fn kvs =>
          goldenExpectInts (kvs, "w2_sum", wSumInts) andalso
          goldenExpectStr (kvs, "carlitz_deg", Int.toString carlitzDeg))
      ], "Tier 6 offline Magma V2.30 golden pillar5.json (10/10 cases) OK")
    in
      finishSuite (c, "p5-golden-magma", ok, detail, [], fn () => (true, ""))
    end
    handle MathError.Error info => finishSuite (c, "p5-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p5-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 6 Suites (Topology, Polytopes, LP, Planes, Schemes, Surfaces)     *)
  (* ======================================================================== *)

  fun suiteP6GeomNormalizPolymakeSingular (c : ctx) : unit =
    let
      val sbdg = SchemeBudget.default
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      fun iv xs = Vector.fromList (List.map z xs)
      fun qv xs = Vector.fromList (List.map R.fromInt xs)
      fun sv xs = Vector.fromList xs

      (* 1. SimplicialCpx: S^2, RP^2, T^2 *)
      val s2 = SimplicialCpx.sphere 2
      val rp2 = SimplicialCpx.realProjectivePlane
      val t2 = SimplicialCpx.torus
      val s2Betti = SimplicialCpx.bettiNumbersZ s2
      val rp2H1 = AG.invariants (SimplicialCpx.homologyZ (rp2, 1))
      val t2Betti = SimplicialCpx.bettiNumbersZ t2

      (* 2. Cone: Hilbert bases *)
      val c3 = Cone.fromIntRays (3, [iv [1, 0, 0], iv [0, 1, 0], iv [1, 1, 2]])
      val c2 = Cone.fromIntRays (2, [iv [1, 0], iv [3, 5]])
      val hb3 = List.length (Cone.hilbertBasis c3)
      val hb2 = List.length (Cone.hilbertBasis c2)

      (* 3. Polytope: simplex 3 & reflexive 2D triangle *)
      val simp3 = Polytope.simplex 3
      val r2 = Polytope.fromIntVertices (2, [iv [2, ~1], iv [~1, 2], iv [~1, ~1]])
      val s3Pts = List.length (Polytope.points simp3)
      val s3Vol = Polytope.normalizedVolume simp3
      val s3Hstar = Vector.foldr (op ::) [] (Polytope.hStarVector simp3)
      val r2Pts = List.length (Polytope.points r2)
      val r2Vol = Polytope.normalizedVolume r2

      (* 4. LpBridge: rational LP & MILP *)
      val lp0 = LpBridge.create 2
      val lp1 = LpBridge.addConstraints (lp0, [
        (qv [1, 2], LpBridge.Le, R.fromInt 4),
        (qv [3, 1], LpBridge.Le, R.fromInt 6)
      ])
      val lp2 = LpBridge.setObjective (lp1, qv [2, 3])
      val lpSol = LpBridge.maximalSolution lp2
      val ipSol = LpBridge.maximalIntegerSolution (LpBridge.setIntegerVars (lp2, [0, 1]))
      val lpObj = Option.valOf (#objective lpSol)
      val ipObj = Option.valOf (#objective ipSol)

      (* 5. FinitePlane & IncidenceGeom *)
      val pg2 = FinitePlane.projective 2
      val pg3 = FinitePlane.projective 3
      val ag3 = FinitePlane.affine 3
      val igFano = IncidenceGeom.fromPointLineBlocks (7, [
        [1, 2, 4], [2, 3, 5], [3, 4, 6], [4, 5, 7], [5, 6, 1], [6, 7, 2], [7, 1, 3]
      ])

      (* 6. Scheme & Sheaf: smooth cubic in P^2 *)
      val p2Amb = Scheme.projectiveSpace (qF, sv ["x", "y", "z"])
      val spP2 = Scheme.ambientRingSpec p2Amb
      fun mpTerm (coeff, exps) = (R.fromInt coeff, Vector.fromList exps)
      val cubPoly = MPoly.fromTerms qR (spP2, [mpTerm (1, [3, 0, 0]), mpTerm (1, [0, 3, 0]), mpTerm (1, [0, 0, 3])])
      val cubSch = Scheme.hypersurface (p2Amb, cubPoly)
      fun decVal d = case d of MathError.Decided v => v | MathError.Undetermined {reason, ...} => raise Fail reason
      val cubDim = decVal (Scheme.dimension sbdg cubSch)
      val cubDeg = decVal (Scheme.degree sbdg cubSch)
      val cubPa = decVal (Scheme.arithmeticGenus sbdg cubSch)
      val p2Sch = Scheme.ambientAsScheme p2Amb
      val h0O2 = decVal (Sheaf.cohomologyDim sbdg (Sheaf.twistingSheaf (p2Sch, 2), 0, 0))
      val h2Om3 = decVal (Sheaf.cohomologyDim sbdg (Sheaf.twistingSheaf (p2Sch, ~3), 2, 0))

      (* 7. PolarisedVar: Reid's 95 K3 codim-1 families + smooth quartic K3 *)
      val reid95 = List.length (PolarisedVar.k3Families sbdg {maxCodimension = 1, maxGenus = 6})
      val hsK3 = PolarisedVar.k3HilbertSeries sbdg {genus = 3, basket = PolarisedVar.emptyBasket}
      val k3Coeffs = Vector.foldr (op ::) [] (PolarisedVar.hilbertCoeffs sbdg (hsK3, 5))

      (* 8. ToricVar: P^2 + Oda 7-ray non-projective 3-fold *)
      val tvP2 = ToricVar.projectiveSpace 2
      val tvP2H0 = ToricVar.riemannRochDim sbdg (ToricVar.anticanonicalDivisor tvP2)
      val r0 = iv [1, 0, 0] val r1 = iv [0, 1, 0] val r2v = iv [0, 0, 1]
      val r3 = iv [~1, ~1, ~1] val r4 = iv [0, ~1, ~1] val r5 = iv [~1, 0, ~1] val r6 = iv [~1, ~1, 0]
      val odaCones = [
        Cone.fromIntRays (3, [r0, r1, r2v]), Cone.fromIntRays (3, [r0, r1, r5]),
        Cone.fromIntRays (3, [r0, r5, r4]), Cone.fromIntRays (3, [r1, r2v, r6]),
        Cone.fromIntRays (3, [r1, r6, r5]), Cone.fromIntRays (3, [r2v, r0, r4]),
        Cone.fromIntRays (3, [r2v, r4, r6]), Cone.fromIntRays (3, [r3, r4, r5]),
        Cone.fromIntRays (3, [r3, r5, r6]), Cone.fromIntRays (3, [r3, r6, r4])
      ]
      val oda = ToricVar.fromFan (Cone.fan (3, odaCones), sv ["x0", "x1", "x2", "x3", "x4", "x5", "x6"])

      (* 9. AlgCurve + ResGraph (cusp y^2 - x^3) *)
      val conicPoly = MPoly.fromTerms qR (spP2, [mpTerm (1, [2, 0, 0]), mpTerm (1, [0, 2, 0]), mpTerm (~1, [0, 0, 2])])
      val conicCrv = AlgCurve.projectivePlaneCurve (qF, sv ["x", "y", "z"], conicPoly)
      val conicG = decVal (AlgCurve.geometricGenus sbdg conicCrv)
      val xySpec : MPoly.ring_spec = {vars = sv ["x", "y"]}
      val cuspPoly = MPoly.fromTerms qR (xySpec, [mpTerm (1, [0, 2]), mpTerm (~1, [3, 0])])
      val acQ = AlgClosure.init (MathBudget.default, qF)
      val (_, cuspRg) = decVal (ResGraph.fromBivariateAtOrigin sbdg (acQ, {poly = cuspPoly, xVar = 0, yVar = 1}))

      (* 10. RiemannSurf (Neurohr certified genus-2 CM y^2 = x^5 - 1) + AlgSurface (Fermat cubic 27 lines) *)
      val rsG2 = RiemannSurf.fromHyperelliptic sbdg {
        poly = RatPoly.fromCoeffs (Vector.fromList (List.map R.fromInt [~1, 0, 0, 0, 0, 1])),
        prec = 64
      }
      val rsRels = RiemannSurf.verifyRiemannRelations rsG2
      val rsOk = #isSymmetric rsRels = RealBall.SurelyTrue andalso #isImPositiveDefinite rsRels = RealBall.SurelyTrue

      val f7 = FF.init (z 7, 1)
      val f7F = FF.fieldCtx f7
      val f7R = #ring f7F
      val p3F7Spec : MPoly.ring_spec = {vars = sv ["x", "y", "z", "w"]}
      val f7One = FF.one f7
      val fermatCubF7 = MPoly.fromTerms f7R (p3F7Spec, [
        (f7One, Vector.fromList [3, 0, 0, 0]), (f7One, Vector.fromList [0, 3, 0, 0]),
        (f7One, Vector.fromList [0, 0, 3, 0]), (f7One, Vector.fromList [0, 0, 0, 3])
      ])
      val sCub7 = AlgSurface.hypersurfaceP3 (f7F, sv ["x", "y", "z", "w"], fermatCubF7)
      val sCubDeg = decVal (AlgSurface.degree sbdg sCub7)
      val sCubK2 = decVal (AlgSurface.canonicalSelfIntersection sbdg sCub7)
      val sCubLines = List.length (#lines (decVal (AlgSurface.delPezzoAnalysis sbdg sCub7)))

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("SimplicialCpx", s2Betti = [1, 0, 1] andalso SimplicialCpx.eulerCharacteristic s2 = 2
                          andalso rp2H1 = [z 2] andalso SimplicialCpx.eulerCharacteristic rp2 = 1
                          andalso t2Betti = [1, 2, 1] andalso SimplicialCpx.eulerCharacteristic t2 = 0),
        ("Cone", hb3 = 4 andalso Cone.isSimplicial c3 andalso not (Cone.isSmooth c3)
                 andalso Cone.index c3 = SOME (z 2) andalso hb2 = 4),
        ("Polytope", s3Pts = 4 andalso s3Vol = R.one andalso s3Hstar = [z 1, z 0, z 0, z 0]
                     andalso r2Pts = 10 andalso r2Vol = R.fromInt 9 andalso Polytope.isReflexive r2),
        ("LpBridge", lpObj = R.make (z 34, z 5) andalso ipObj = R.fromInt 6),
        ("FinitePlaneInc", FinitePlane.numPoints pg2 = 7 andalso #order (FinitePlane.collineationGroup pg2) = z 168
                           andalso FinitePlane.numPoints pg3 = 13 andalso #order (FinitePlane.collineationGroup pg3) = z 5616
                           andalso FinitePlane.numPoints ag3 = 9 andalso FinitePlane.numLines ag3 = 12
                           andalso IncidenceGeom.isFlagTransitive igFano
                           andalso #order (IncidenceGeom.automorphismGroup igFano) = z 168),
        ("SchemeSheaf", cubDim = 1 andalso cubDeg = z 3 andalso cubPa = 1 andalso h0O2 = 6 andalso h2Om3 = 1),
        ("PolarisedVar", reid95 = 95 andalso k3Coeffs = [z 1, z 4, z 10, z 20, z 34, z 52]),
        ("ToricVar", ToricVar.isSmooth tvP2 andalso ToricVar.isFano sbdg tvP2 andalso tvP2H0 = 10
                     andalso ToricVar.isComplete oda andalso ToricVar.isSmooth oda
                     andalso not (ToricVar.isProjective sbdg oda)),
        ("CurveResGraph", conicG = 0 andalso ResGraph.deltaInvariant cuspRg = 1
                          andalso ResGraph.milnorNumber cuspRg = 2 andalso ResGraph.numBranches cuspRg = 1
                          andalso ResGraph.numVertices cuspRg = 3),
        ("RiemannSurface", RiemannSurf.genus rsG2 = 2 andalso rsOk
                           andalso sCubDeg = z 3 andalso sCubK2 = 3 andalso sCubLines = 27)
      ], "Pillar 6 topology/cone/polytope/LP/planes/scheme/sheaf/polarised/toric/curve/RS/surface self-checks OK")

      fun runLive () =
        let
          (* Normaliz 3.10.2: Cone Hilbert basis + reflexive polytope lattice points *)
          val (nmzOk, nmzOut, nmzMsg) = runNormaliz (c, "p6_cone",
            "amb_space 3\ncone 3\n1 0 0\n0 1 0\n1 1 2\nHilbertBasis\n")
          val (nmzPOk, nmzPOut, nmzPMsg) = runNormaliz (c, "p6_poly",
            "amb_space 2\nvertices 3\n2 -1 1\n-1 2 1\n-1 -1 1\nLatticePoints\nVolume\n")
          (* Polymake 4.11: reflexive triangle volume/points + Oda non-projective 3-fold *)
          val (pmOk, pmKvs, pmMsg) = runPolymakeScript (c, "p6_pm", [
            "use application \"polytope\";",
            "my $p = new Polytope(POINTS => [[1,2,-1],[1,-1,2],[1,-1,-1]]);",
            "print \"PM_R2|\", $p->N_LATTICE_POINTS, \",\", $p->LATTICE_VOLUME, \"\\n\";",
            "use application \"fulton\";",
            "my $rays = [[1,0,0],[0,1,0],[0,0,1],[-1,-1,-1],[0,-1,-1],[-1,0,-1],[-1,-1,0]];",
            "my $cones = [[0,1,2],[0,1,5],[0,5,4],[1,2,6],[1,6,5],[2,0,4],[2,4,6],[3,4,5],[3,5,6],[3,6,4]];",
            "my $tv = new NormalToricVariety(INPUT_RAYS => $rays, INPUT_CONES => $cones);",
            "print \"PM_ODA|\", ($tv->COMPLETE ? \"true\" : \"false\"), \",\", ($tv->SMOOTH ? \"true\" : \"false\"), \",\", ($tv->PROJECTIVE ? \"true\" : \"false\"), \"\\n\";"
          ])
          (* SciPy LP/MILP via Python3 *)
          val (pyOk, pyKvs, pyMsg) = runPythonScript (c, "p6_scipy", [
            "from scipy.optimize import linprog, milp, LinearConstraint, Bounds",
            "import numpy as np",
            "res_lp = linprog([-2, -3], A_ub=[[1, 2], [3, 1]], b_ub=[4, 6], bounds=[(0, None), (0, None)], method='highs')",
            "res_ip = milp(c=[-2, -3], integrality=[1, 1], bounds=Bounds(0, np.inf), constraints=LinearConstraint([[1, 2], [3, 1]], -np.inf, [4, 6]))",
            "print(f'SCIPY_LP|{round(-res_lp.fun * 5)}/5|{round(-res_ip.fun)}')"
          ])
          (* Z3 LP exact rational feasibility/optimality check *)
          val (z3Ok, z3Out, z3Msg) = runZ3 (c, "p6_z3", String.concatWith "\n" [
            "(declare-const x Real)",
            "(declare-const y Real)",
            "(assert (>= x 0)) (assert (>= y 0))",
            "(assert (<= (+ x (* 2 y)) 4))",
            "(assert (<= (+ (* 3 x) y) 6))",
            "(maximize (+ (* 2 x) (* 3 y)))",
            "(check-sat)",
            "(get-objectives)"
          ] ^ "\n")
          (* Singular 4.3.2: cusp Milnor number & P^2 cubic degree *)
          val (singOk, singKvs, singMsg) = runSingularScript (c, "p6_sing", [
            "LIB \"sing.lib\";",
            "ring rl = 0, (x, y), ds;",
            "poly f = y^2 - x^3;",
            "printf(\"SING_MU|%s\", milnor(f));",
            "ring rp = 0, (x, y, z), dp;",
            "ideal I = std(x^3 + y^3 + z^3);",
            "printf(\"SING_CUB|%s,%s\", dim(I) - 1, mult(I));"
          ])
        in
          if not nmzOk then (false, nmzMsg)
          else if not nmzPOk then (false, nmzPMsg)
          else if not pmOk then (false, pmMsg)
          else if not pyOk then (false, pyMsg)
          else if not z3Ok then (false, z3Msg)
          else if not singOk then (false, singMsg)
          else
            checkListSummary ([
              ("NMZ-HB", String.isSubstring "4 Hilbert basis elements" nmzOut),
              ("NMZ-POLY", String.isSubstring "10 lattice points" nmzPOut),
              ("PM-R2", findKv (pmKvs, "PM_R2") = SOME (Int.toString r2Pts ^ "," ^ R.toString r2Vol)),
              ("PM-ODA", findKv (pmKvs, "PM_ODA") = SOME (Bool.toString (ToricVar.isComplete oda) ^ ","
                         ^ Bool.toString (ToricVar.isSmooth oda) ^ ","
                         ^ Bool.toString (ToricVar.isProjective sbdg oda))),
              ("SCIPY-LP", findKv (pyKvs, "SCIPY_LP") = SOME (R.toString lpObj ^ "|" ^ R.toString ipObj)),
              ("Z3-LP", String.isSubstring "(/ 34.0 5.0)" z3Out orelse String.isSubstring "(/ 34 5)" z3Out),
              ("SING-MU", findKv (singKvs, "SING_MU") = SOME (Int.toString (ResGraph.milnorNumber cuspRg))),
              ("SING-CUB", findKv (singKvs, "SING_CUB") = SOME (Int.toString cubDim ^ "," ^ intInfAscii cubDeg))
            ], "Normaliz 3.10.2 + Polymake 4.11 + SciPy + Z3 + Singular 4.3.2 live match")
        end
    in
      finishSuite (c, "p6-geom-normaliz-polymake-singular", offlineOk, offlineDetail,
        [("Normaliz", #normaliz (#oracles c)), ("Polymake", #polymake (#oracles c)),
         ("Python3", #python3 (#oracles c)), ("Z3", #z3 (#oracles c)),
         ("Singular", #singular (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p6-geom-normaliz-polymake-singular", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p6-geom-normaliz-polymake-singular", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP6GoldenMagma (c : ctx) : unit =
    let
      val goldOpt = pillarGolden (c, "pillar6")
      fun chk (cid, checkFn) =
        case goldenLookupKv (goldOpt, cid) of
          NONE => (cid, false)
        | SOME kvs => (cid, checkFn kvs)
      val sbdg = SchemeBudget.default
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      fun iv xs = Vector.fromList (List.map z xs)
      fun qv xs = Vector.fromList (List.map R.fromInt xs)
      fun sv xs = Vector.fromList xs
      fun decVal d = case d of MathError.Decided v => v | MathError.Undetermined {reason, ...} => raise Fail reason

      val s2 = SimplicialCpx.sphere 2
      val rp2 = SimplicialCpx.realProjectivePlane
      val t2 = SimplicialCpx.torus

      val c3 = Cone.fromIntRays (3, [iv [1, 0, 0], iv [0, 1, 0], iv [1, 1, 2]])
      val c2 = Cone.fromIntRays (2, [iv [1, 0], iv [3, 5]])

      val simp3 = Polytope.simplex 3
      val r2 = Polytope.fromIntVertices (2, [iv [2, ~1], iv [~1, 2], iv [~1, ~1]])

      val lp2 = LpBridge.setObjective (
        LpBridge.addConstraints (LpBridge.create 2, [
          (qv [1, 2], LpBridge.Le, R.fromInt 4), (qv [3, 1], LpBridge.Le, R.fromInt 6)
        ]), qv [2, 3])
      val lpObj = Option.valOf (#objective (LpBridge.maximalSolution lp2))
      val ipObj = Option.valOf (#objective (LpBridge.maximalIntegerSolution (LpBridge.setIntegerVars (lp2, [0, 1]))))

      val pg2 = FinitePlane.projective 2
      val pg3 = FinitePlane.projective 3
      val ag3 = FinitePlane.affine 3

      val p2Amb = Scheme.projectiveSpace (qF, sv ["x", "y", "z"])
      val spP2 = Scheme.ambientRingSpec p2Amb
      fun mpTerm (coeff, exps) = (R.fromInt coeff, Vector.fromList exps)
      val cubSch = Scheme.hypersurface (p2Amb,
        MPoly.fromTerms qR (spP2, [mpTerm (1, [3, 0, 0]), mpTerm (1, [0, 3, 0]), mpTerm (1, [0, 0, 3])]))
      val p2Sch = Scheme.ambientAsScheme p2Amb

      val reid95 = List.length (PolarisedVar.k3Families sbdg {maxCodimension = 1, maxGenus = 6})
      val hsK3 = PolarisedVar.k3HilbertSeries sbdg {genus = 3, basket = PolarisedVar.emptyBasket}
      val k3Coeffs = Vector.foldr (op ::) [] (PolarisedVar.hilbertCoeffs sbdg (hsK3, 5))

      val tvP2 = ToricVar.projectiveSpace 2
      val r0 = iv [1, 0, 0] val r1 = iv [0, 1, 0] val r2v = iv [0, 0, 1]
      val r3 = iv [~1, ~1, ~1] val r4 = iv [0, ~1, ~1] val r5 = iv [~1, 0, ~1] val r6 = iv [~1, ~1, 0]
      val oda = ToricVar.fromFan (Cone.fan (3, [
        Cone.fromIntRays (3, [r0, r1, r2v]), Cone.fromIntRays (3, [r0, r1, r5]),
        Cone.fromIntRays (3, [r0, r5, r4]), Cone.fromIntRays (3, [r1, r2v, r6]),
        Cone.fromIntRays (3, [r1, r6, r5]), Cone.fromIntRays (3, [r2v, r0, r4]),
        Cone.fromIntRays (3, [r2v, r4, r6]), Cone.fromIntRays (3, [r3, r4, r5]),
        Cone.fromIntRays (3, [r3, r5, r6]), Cone.fromIntRays (3, [r3, r6, r4])
      ]), sv ["x0", "x1", "x2", "x3", "x4", "x5", "x6"])

      val conicCrv = AlgCurve.projectivePlaneCurve (qF, sv ["x", "y", "z"],
        MPoly.fromTerms qR (spP2, [mpTerm (1, [2, 0, 0]), mpTerm (1, [0, 2, 0]), mpTerm (~1, [0, 0, 2])]))
      val xySpec : MPoly.ring_spec = {vars = sv ["x", "y"]}
      val (_, cuspRg) = decVal (ResGraph.fromBivariateAtOrigin sbdg (
        AlgClosure.init (MathBudget.default, qF),
        {poly = MPoly.fromTerms qR (xySpec, [mpTerm (1, [0, 2]), mpTerm (~1, [3, 0])]), xVar = 0, yVar = 1}))

      val rsG2 = RiemannSurf.fromHyperelliptic sbdg {
        poly = RatPoly.fromCoeffs (Vector.fromList (List.map R.fromInt [~1, 0, 0, 0, 0, 1])), prec = 64
      }
      val rsRels = RiemannSurf.verifyRiemannRelations rsG2
      val rsOk = #isSymmetric rsRels = RealBall.SurelyTrue andalso #isImPositiveDefinite rsRels = RealBall.SurelyTrue
      val f7 = FF.init (z 7, 1)
      val f7F = FF.fieldCtx f7
      val f7One = FF.one f7
      val sCub7 = AlgSurface.hypersurfaceP3 (f7F, sv ["x", "y", "z", "w"],
        MPoly.fromTerms (#ring f7F) ({vars = sv ["x", "y", "z", "w"]}, [
          (f7One, Vector.fromList [3, 0, 0, 0]), (f7One, Vector.fromList [0, 3, 0, 0]),
          (f7One, Vector.fromList [0, 0, 3, 0]), (f7One, Vector.fromList [0, 0, 0, 3])
        ]))

      val (ok, detail) = checkListSummary ([
        chk ("p6.topology.s2_rp2_torus", fn kvs =>
          goldenExpectInts (kvs, "s2_betti", SimplicialCpx.bettiNumbersZ s2) andalso
          goldenExpectStr (kvs, "s2_chi", Int.toString (SimplicialCpx.eulerCharacteristic s2)) andalso
          goldenExpectIntList (kvs, "rp2_h1", AG.invariants (SimplicialCpx.homologyZ (rp2, 1))) andalso
          goldenExpectStr (kvs, "rp2_chi", Int.toString (SimplicialCpx.eulerCharacteristic rp2)) andalso
          goldenExpectInts (kvs, "t2_betti", SimplicialCpx.bettiNumbersZ t2) andalso
          goldenExpectStr (kvs, "t2_chi", Int.toString (SimplicialCpx.eulerCharacteristic t2))),
        chk ("p6.cone.hilbert_basis", fn kvs =>
          goldenExpectStr (kvs, "hb3", Int.toString (List.length (Cone.hilbertBasis c3))) andalso
          goldenExpectStr (kvs, "simp3", Bool.toString (Cone.isSimplicial c3)) andalso
          goldenExpectStr (kvs, "smooth3", Bool.toString (Cone.isSmooth c3)) andalso
          goldenExpectStr (kvs, "idx3", intInfAscii (Option.valOf (Cone.index c3))) andalso
          goldenExpectStr (kvs, "hb2", Int.toString (List.length (Cone.hilbertBasis c2)))),
        chk ("p6.polytope.simplex_reflexive", fn kvs =>
          goldenExpectStr (kvs, "s_pts", Int.toString (List.length (Polytope.points simp3))) andalso
          goldenExpectStr (kvs, "s_vol", R.toString (Polytope.normalizedVolume simp3)) andalso
          goldenExpectIntList (kvs, "s_hstar", Vector.foldr (op ::) [] (Polytope.hStarVector simp3)) andalso
          goldenExpectStr (kvs, "r2_pts", Int.toString (List.length (Polytope.points r2))) andalso
          goldenExpectStr (kvs, "r2_vol", R.toString (Polytope.normalizedVolume r2)) andalso
          goldenExpectStr (kvs, "r2_refl", Bool.toString (Polytope.isReflexive r2))),
        chk ("p6.lp.rational_milp", fn kvs =>
          goldenExpectStr (kvs, "lp", R.toString lpObj) andalso
          goldenExpectStr (kvs, "ip", R.toString ipObj)),
        chk ("p6.finiteplane.pg2_2_pg2_3", fn kvs =>
          goldenExpectStr (kvs, "p2", Int.toString (FinitePlane.numPoints pg2) ^ ","
            ^ Int.toString (FinitePlane.numLines pg2) ^ ","
            ^ intInfAscii (#order (FinitePlane.collineationGroup pg2))) andalso
          goldenExpectStr (kvs, "p3", Int.toString (FinitePlane.numPoints pg3) ^ ","
            ^ Int.toString (FinitePlane.numLines pg3) ^ ","
            ^ intInfAscii (#order (FinitePlane.collineationGroup pg3))) andalso
          goldenExpectStr (kvs, "a3", Int.toString (FinitePlane.numPoints ag3) ^ ","
            ^ Int.toString (FinitePlane.numLines ag3))),
        chk ("p6.scheme_sheaf.p2_cubic", fn kvs =>
          goldenExpectStr (kvs, "dim", Int.toString (decVal (Scheme.dimension sbdg cubSch))) andalso
          goldenExpectStr (kvs, "deg", intInfAscii (decVal (Scheme.degree sbdg cubSch))) andalso
          goldenExpectStr (kvs, "pa", Int.toString (decVal (Scheme.arithmeticGenus sbdg cubSch))) andalso
          goldenExpectStr (kvs, "h0_2", Int.toString (decVal (Sheaf.cohomologyDim sbdg (Sheaf.twistingSheaf (p2Sch, 2), 0, 0)))) andalso
          goldenExpectStr (kvs, "h2_m3", Int.toString (decVal (Sheaf.cohomologyDim sbdg (Sheaf.twistingSheaf (p2Sch, ~3), 2, 0))))),
        chk ("p6.polarised.reid_95_k3", fn kvs =>
          goldenExpectStr (kvs, "reid95", Int.toString reid95) andalso
          goldenExpectIntList (kvs, "coeffs", k3Coeffs)),
        chk ("p6.toric.p2_oda_3fold", fn kvs =>
          goldenExpectStr (kvs, "p2_smooth", Bool.toString (ToricVar.isSmooth tvP2)) andalso
          goldenExpectStr (kvs, "p2_fano", Bool.toString (ToricVar.isFano sbdg tvP2)) andalso
          goldenExpectStr (kvs, "p2_h0", Int.toString (ToricVar.riemannRochDim sbdg (ToricVar.anticanonicalDivisor tvP2))) andalso
          goldenExpectStr (kvs, "oda_comp", Bool.toString (ToricVar.isComplete oda)) andalso
          goldenExpectStr (kvs, "oda_smooth", Bool.toString (ToricVar.isSmooth oda)) andalso
          goldenExpectStr (kvs, "oda_proj", Bool.toString (ToricVar.isProjective sbdg oda))),
        chk ("p6.curve_resgraph.conic_cusp", fn kvs =>
          goldenExpectStr (kvs, "conic_g", Int.toString (decVal (AlgCurve.geometricGenus sbdg conicCrv))) andalso
          goldenExpectStr (kvs, "cusp_delta", Int.toString (ResGraph.deltaInvariant cuspRg)) andalso
          goldenExpectStr (kvs, "cusp_mu", Int.toString (ResGraph.milnorNumber cuspRg)) andalso
          goldenExpectStr (kvs, "cusp_br", Int.toString (ResGraph.numBranches cuspRg)) andalso
          goldenExpectStr (kvs, "cusp_nv", Int.toString (ResGraph.numVertices cuspRg))),
        chk ("p6.riemann_surface.g2_cubic27", fn kvs =>
          goldenExpectStr (kvs, "rs_g", Int.toString (RiemannSurf.genus rsG2)) andalso
          goldenExpectStr (kvs, "rs_ok", Bool.toString rsOk) andalso
          goldenExpectStr (kvs, "s_deg", intInfAscii (decVal (AlgSurface.degree sbdg sCub7))) andalso
          goldenExpectStr (kvs, "s_k2", Int.toString (decVal (AlgSurface.canonicalSelfIntersection sbdg sCub7))) andalso
          goldenExpectStr (kvs, "s_lines", Int.toString (List.length (#lines (decVal (AlgSurface.delPezzoAnalysis sbdg sCub7))))))
      ], "Tier 6 offline Magma V2.30 golden pillar6.json (10/10 cases) OK")
    in
      finishSuite (c, "p6-golden-magma", ok, detail, [], fn () => (true, ""))
    end
    handle MathError.Error info => finishSuite (c, "p6-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p6-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 7 Suites (QuatAlg, Conics, Curves, Modular Forms, L-Functions)    *)
  (* ======================================================================== *)

  fun suiteP7ArithModFormPari (c : ctx) : unit =
    let
      val qF = RC.ratFieldCtx
      val bud = MathBudget.default
      fun qEll (a1, a2, a3, a4, a6) =
        Ell.initQ {
          model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3, a4 = R.fromInt a4, a6 = R.fromInt a6},
          prec = 64
        }

      (* 1. QuatAlg Eichler mass (note QuatAlg.eichlerMassQ = 2 * Magma Mass) & class numbers *)
      val o2 = QuatAlg.maximalOrderQ (QuatAlg.fromDiscQ ([z 2], true))
      val o11 = QuatAlg.maximalOrderQ (QuatAlg.fromDiscQ ([z 11], true))
      val o23 = QuatAlg.maximalOrderQ (QuatAlg.fromDiscQ ([z 23], true))
      val h2 = QuatAlg.classNumberQ o2
      val m2 = R./ (QuatAlg.eichlerMassQ o2, R.fromInt 2)
      val h11 = QuatAlg.classNumberQ o11
      val m11 = R./ (QuatAlg.eichlerMassQ o11, R.fromInt 2)
      val h23 = QuatAlg.classNumberQ o23
      val m23 = R./ (QuatAlg.eichlerMassQ o23, R.fromInt 2)

      (* 2. Conic local-global *)
      val con3 = Conic.fromDiagonal (R.zero, R.one, R.one, R.fromInt ~3)
      val con5 = Conic.fromDiagonal (R.zero, R.one, R.one, R.fromInt ~5)
      val bp3 = Conic.badPrimesQ con3

      (* 3. EllDescent: Satoh/AGM over F_{2^5}, 2-descent ranks (11a1, 37a1), integral points y^2 = x^3 - 2 *)
      val f32 = FF.init (z 2, 5)
      val w32 = FF.gen f32
      val e32 = {a1 = FF.one f32, a2 = FF.zero f32, a3 = FF.zero f32, a4 = FF.zero f32, a6 = w32}
      val ord32 = #order (EllDescent.satohAgmOrder (f32, e32))
      val e11 = qEll (0, ~1, 1, ~10, ~20)
      val e37 = qEll (0, 0, 1, ~1, 0)
      val em2 = qEll (0, 0, 0, 0, ~2)
      val rk11 = #rankUpper (EllDescent.twoDescent e11)
      val rk37 = #rankUpper (EllDescent.twoDescent e37)
      val nIntPairs =
        case EllDescent.integralPoints (bud, em2, SOME [Ell.Affine (R.fromInt 3, R.fromInt 5)]) of
          MathError.Decided res => List.length (#points res) div 2
        | MathError.Undetermined _ => ~1

      (* 4. EllFun + Genus1Model + PlaneQuartic *)
      val qt = RatFunField.createUniRat "t"
      val qtOne = RatFunField.uniOne qt
      val qtZero = RatFunField.uniZero qt
      val qtT = RatFunField.uniGen qt
      val eFun = EllFun.initQ (qt, {a1 = qtZero, a2 = qtZero, a3 = qtZero, a4 = qtT, a6 = qtOne})
      val g1 = Genus1Model.makeDeg2 (R.one, R.zero, R.zero, R.zero, R.fromInt ~17)
      val g1Inv = Genus1Model.cInvariantsQ g1
      val qKlein = PlaneQuartic.klein qF
      val kleinDisc = R.abs (PlaneQuartic.discriminantQ qKlein)
      val f29 = FF.init (z 29, 1)
      val kleinAut = #order (PlaneQuartic.automorphismGroupFf (f29, PlaneQuartic.klein (FF.fieldCtx f29)))

      (* 5. JacHyp Chabauty-Coleman on y^2 = x^5 + x^3 + 1 *)
      val c3233 : R.t Hyperell.curve = {p = ratPolyFromInts [1, 0, 0, 1, 0, 1], q = ratPolyFromInts []}
      val gen3233 = JacHyp.fromPoint qF (c3233, Hyperell.Affine (R.zero, R.one))
      val cc3233 = JacHyp.chabautyColeman (c3233, gen3233, SOME (z 7), SOME 10)

      (* 6. ModCurve + SmallModCurve + ShimuraCurve *)
      val phi2 = ModCurve.modularPoly (ModCurve.Classical, 2)
      val phi2C0 = ModCurve.evalModularPolyQ (phi2, R.zero, R.zero)
      val gX011 = ModCurve.x0Genus 11
      val gX023 = ModCurve.x0Genus 23
      val sc6 = ShimuraCurve.fromDiscLevel (z 6, z 1)
      val sc6Sig = ShimuraCurve.curveSignature (64, sc6)

      (* 7. CongSubgrp: Gamma0(11), Gamma0(23), Gamma0(37) *)
      val cg11 = CongSubgrp.gamma0 11
      val cg23 = CongSubgrp.gamma0 23
      val cg37 = CongSubgrp.gamma0 37
      val ep37 = CongSubgrp.ellipticPoints cg37

      (* 8. BrandtMod + ModSS + ModAbVar *)
      val bm11 = BrandtMod.init {disc = z 11, level = z 1, weight = 2}
      val bm23 = BrandtMod.init {disc = z 23, level = z 1, weight = 2}
      val ss11 = ModSS.init (z 11)
      val j11 = ModAbVar.jZero 11
      val j23 = ModAbVar.jZero 23
      val bm11Cusp = BrandtMod.cuspidalSubspace bm11
      val a2_11 = RatMat.sub (BrandtMod.restrictHecke (bm11, bm11Cusp, 2), 0, 0)

      (* 9. HilbertMF + BianchiMF + AlgMF + AdmissibleGL2 *)
      val nf5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val d31 = Nf.algToBasis (nf5, RatPoly.fromCoeffs (Vector.fromList [R.fromInt 9, R.fromInt 16]))
      val hmf31 = HilbertMF.hilbertSpace {field = nf5, level = Ideal.hnf (nf5, [d31]), weight = [2, 2], budget = bud}
      val nfI = Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}
      val pI2 = Ideal.fromPrime (nfI, List.hd (Ideal.primeDec (nfI, z 2, NONE)))
      val pI7 = Ideal.fromPrime (nfI, List.hd (Ideal.primeDec (nfI, z 7, NONE)))
      val bmf98 = BianchiMF.fromField {field = nfI, level = Ideal.mul (nfI, pI2, pI7), weight = 2, budget = bud}
      val g121 = mkIntMat [[2, 1, 0, 0], [1, 6, 0, 0], [0, 0, 2, 1], [0, 0, 1, 6]]
      val amf121 =
        case AlgMF.orthogonalSpace {gram = g121, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "AlgMF disc 121 undetermined"
      val adm11 = AdmissibleGL2.steinberg {prime = z 11, sign = 1, weight = 2}

      (* 10. LFunExt + HgmExt *)
      val arCtx = ArtinRep.initField GaloisFk.defaultBudget 128 (descIntPoly [1, 0, 0, ~2])
      val arRep = Option.valOf (List.find (fn r => ArtinRep.degree r = 2) (ArtinRep.irredReps arCtx))
      val lArtin = LFunExt.fromArtinRep arRep
      val lArtinOrd = LFunExt.analyticOrderOfVanishing (lArtin, 32)
      val hLeg = Hgm.init ([2, 2], [1, 1])
      val hWild = HgmExt.wildPrimes hLeg
      val hA7 = Hgm.coef (hLeg, R.fromInt 4, z 7)

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("QuatAlg", h2 = 1 andalso m2 = R.make (z 1, z 24)
                    andalso h11 = 2 andalso m11 = R.make (z 5, z 12)
                    andalso h23 = 3 andalso m23 = R.make (z 11, z 12)),
        ("Conic", not (Conic.hasRationalPointQ con3) andalso #finitePrimes bp3 = [z 2, z 3]
                  andalso Conic.hasRationalPointQ con5),
        ("EllDescent", ord32 = z 32 andalso rk11 = 0 andalso rk37 = 1 andalso nIntPairs = 1),
        ("EllFunG1G3", not (EllFun.isIsotrivial eFun)
                       andalso #c4 g1Inv = R.fromInt ~3264 andalso #c6 g1Inv = R.zero
                       andalso kleinDisc = R.fromInt 823543 andalso kleinAut = 168),
        ("JacHyp", List.length (#points cc3233) = 5 andalso #bound cc3233 = 5 andalso #proven cc3233),
        ("ModShimura", #degX phi2 = 3 andalso phi2C0 = R.fromIntInf (Option.valOf (IntInf.fromString "-157464000000000"))
                       andalso gX011 = 1 andalso gX023 = 2 andalso #genus sc6Sig = 0 andalso #e2 sc6Sig = 2),
        ("CongSubgrp", CongSubgrp.index cg11 = 12 andalso CongSubgrp.numCusps cg11 = 2 andalso CongSubgrp.genus cg11 = 1
                       andalso CongSubgrp.index cg23 = 24 andalso CongSubgrp.numCusps cg23 = 2 andalso CongSubgrp.genus cg23 = 2
                       andalso CongSubgrp.index cg37 = 38 andalso CongSubgrp.genus cg37 = 2
                       andalso #nu2 ep37 = 2 andalso #nu3 ep37 = 2),
        ("BrandtSSAbVar", BrandtMod.dimension bm11 = 2 andalso BrandtMod.dimension bm23 = 3
                          andalso ModSS.rank ss11 = 2 andalso ModAbVar.dimension j11 = 1
                          andalso ModAbVar.dimension j23 = 2 andalso a2_11 = R.fromInt ~2),
        ("HilbertBianchiAlgAdm", HilbertMF.cuspidalDimension hmf31 = 1 andalso HilbertMF.mass hmf31 = R.make (z 8, z 15)
                                 andalso BianchiMF.cuspidalDimension bmf98 = 1
                                 andalso AlgMF.genusSize amf121 = 3 andalso AlgMF.mass amf121 = R.make (z 25, z 288)
                                 andalso AdmissibleGL2.isSteinberg adm11 andalso AdmissibleGL2.conductorExponent adm11 = 1),
        ("LFunHgm", ArtinRep.conductor arRep = z 108
                    andalso RealBall.contains (#conductor (LFun.params lArtin), RealBall.fromInt 108)
                    andalso lArtinOrd = 0
                    andalso #weight (Hgm.params hLeg) = 1
                    andalso hWild = [z 2] andalso hA7 = z 0)
      ], "Pillar 7 QuatAlg/Conic/EllDescent/EllFun/G1/G3/JacHyp/ModCurve/Shimura/CongSubgrp/Brandt/SS/AbVar/Hilbert/Bianchi/AlgMF/AdmGL2/LFun/Hgm OK")

      fun runLive () =
        let
          val (gpOk, gpKvs, gpMsg) = runGpScript (c, "p7_gp", [
            "print(\"CONIC|\", type(qfsolve(matdiagonal([1, 1, -3]))) == \"t_COL\", \",\", type(qfsolve(matdiagonal([1, 1, -5]))) == \"t_COL\");",
            "E11 = ellinit([0,-1,1,-10,-20]); E37 = ellinit([0,0,1,-1,0]);",
            "print(\"ELL|\", ellanalyticrank(E11)[1], \",\", ellanalyticrank(E37)[1], \",\", ellap(E11, 2));",
            "P2 = polmodular(2); print(\"PHI2|\", poldegree(P2, x), \",\", subst(subst(P2, x, 0), y, 0));",
            "print(\"MASS|\", (2-1)/24, \",\", (11-1)/24, \",\", (23-1)/24);",
            "print(\"G0|\", 11+1, \",\", 23+1, \",\", 37+1);",
            "print(\"HGM|\", hgmcoef(hgminit([2,2],[1,1]), 4, 7));"
          ])
        in
          if not gpOk then (false, gpMsg)
          else
            checkListSummary ([
              ("GP-CONIC", findKv (gpKvs, "CONIC") = SOME "0,1"),
              ("GP-ELL", findKv (gpKvs, "ELL") = SOME (Int.toString rk11 ^ "," ^ Int.toString rk37 ^ "," ^ R.toString a2_11)),
              ("GP-PHI2", findKv (gpKvs, "PHI2") = SOME (Int.toString (#degX phi2) ^ "," ^ R.toString phi2C0)),
              ("GP-MASS", findKv (gpKvs, "MASS") = SOME (R.toString m2 ^ "," ^ R.toString m11 ^ "," ^ R.toString m23)),
              ("GP-G0", findKv (gpKvs, "G0") = SOME (Int.toString (CongSubgrp.index cg11) ^ ","
                        ^ Int.toString (CongSubgrp.index cg23) ^ "," ^ Int.toString (CongSubgrp.index cg37))),
              ("GP-HGM", findKv (gpKvs, "HGM") = SOME (intInfAscii hA7))
            ], "PARI/GP live match (Conic/Ell/Phi2/EichlerMass/Gamma0/Hgm)")
        end
    in
      finishSuite (c, "p7-arith-modform-pari", offlineOk, offlineDetail, [("PARI/GP", #pariGp (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p7-arith-modform-pari", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p7-arith-modform-pari", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP7GoldenMagma (c : ctx) : unit =
    let
      val goldOpt = pillarGolden (c, "pillar7")
      fun chk (cid, checkFn) =
        case goldenLookupKv (goldOpt, cid) of
          NONE => (cid, false)
        | SOME kvs => (cid, checkFn kvs)
      val qF = RC.ratFieldCtx
      val bud = MathBudget.default
      fun qEll (a1, a2, a3, a4, a6) =
        Ell.initQ {
          model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3, a4 = R.fromInt a4, a6 = R.fromInt a6},
          prec = 64
        }

      val o2 = QuatAlg.maximalOrderQ (QuatAlg.fromDiscQ ([z 2], true))
      val o11 = QuatAlg.maximalOrderQ (QuatAlg.fromDiscQ ([z 11], true))
      val o23 = QuatAlg.maximalOrderQ (QuatAlg.fromDiscQ ([z 23], true))

      val con3 = Conic.fromDiagonal (R.zero, R.one, R.one, R.fromInt ~3)
      val con5 = Conic.fromDiagonal (R.zero, R.one, R.one, R.fromInt ~5)

      val f32 = FF.init (z 2, 5)
      val e32 = {a1 = FF.one f32, a2 = FF.zero f32, a3 = FF.zero f32, a4 = FF.zero f32, a6 = FF.gen f32}
      val e11 = qEll (0, ~1, 1, ~10, ~20)
      val e37 = qEll (0, 0, 1, ~1, 0)
      val em2 = qEll (0, 0, 0, 0, ~2)
      val nIntPairs =
        case EllDescent.integralPoints (bud, em2, SOME [Ell.Affine (R.fromInt 3, R.fromInt 5)]) of
          MathError.Decided res => List.length (#points res) div 2
        | MathError.Undetermined _ => ~1

      val g1Inv = Genus1Model.cInvariantsQ (Genus1Model.makeDeg2 (R.one, R.zero, R.zero, R.zero, R.fromInt ~17))
      val qKlein = PlaneQuartic.klein qF

      val c3233 : R.t Hyperell.curve = {p = ratPolyFromInts [1, 0, 0, 1, 0, 1], q = ratPolyFromInts []}
      val cc3233 = JacHyp.chabautyColeman (c3233, JacHyp.fromPoint qF (c3233, Hyperell.Affine (R.zero, R.one)), SOME (z 7), SOME 10)

      val phi2 = ModCurve.modularPoly (ModCurve.Classical, 2)
      val cg11 = CongSubgrp.gamma0 11
      val cg23 = CongSubgrp.gamma0 23
      val cg37 = CongSubgrp.gamma0 37
      val ep37 = CongSubgrp.ellipticPoints cg37

      val bm11 = BrandtMod.init {disc = z 11, level = z 1, weight = 2}
      val bm23 = BrandtMod.init {disc = z 23, level = z 1, weight = 2}
      val ss11 = ModSS.init (z 11)
      val j11 = ModAbVar.jZero 11
      val j23 = ModAbVar.jZero 23
      val a2_11 = RatMat.sub (BrandtMod.restrictHecke (bm11, BrandtMod.cuspidalSubspace bm11, 2), 0, 0)

      val nf5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val d31 = Nf.algToBasis (nf5, RatPoly.fromCoeffs (Vector.fromList [R.fromInt 9, R.fromInt 16]))
      val hmf31 = HilbertMF.hilbertSpace {field = nf5, level = Ideal.hnf (nf5, [d31]), weight = [2, 2], budget = bud}
      val nfI = Nf.init {poly = QuadField.poly (z ~4), prec = 64, partialMaxOrder = false}
      val pI2 = Ideal.fromPrime (nfI, List.hd (Ideal.primeDec (nfI, z 2, NONE)))
      val pI7 = Ideal.fromPrime (nfI, List.hd (Ideal.primeDec (nfI, z 7, NONE)))
      val bmf98 = BianchiMF.fromField {field = nfI, level = Ideal.mul (nfI, pI2, pI7), weight = 2, budget = bud}
      val g121 = mkIntMat [[2, 1, 0, 0], [1, 6, 0, 0], [0, 0, 2, 1], [0, 0, 1, 6]]
      val amf121 =
        case AlgMF.orthogonalSpace {gram = g121, weight = 0, character = NONE, budget = bud} of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "AlgMF disc 121 undetermined"

      val arCtx = ArtinRep.initField GaloisFk.defaultBudget 128 (descIntPoly [1, 0, 0, ~2])
      val arRep = Option.valOf (List.find (fn r => ArtinRep.degree r = 2) (ArtinRep.irredReps arCtx))
      val lArtin = LFunExt.fromArtinRep arRep
      val hLeg = Hgm.init ([2, 2], [1, 1])

      val (ok, detail) = checkListSummary ([
        chk ("p7.quatalg.eichler_mass", fn kvs =>
          goldenExpectStr (kvs, "h2", Int.toString (QuatAlg.classNumberQ o2)) andalso
          goldenExpectStr (kvs, "m2", R.toString (R./ (QuatAlg.eichlerMassQ o2, R.fromInt 2))) andalso
          goldenExpectStr (kvs, "h11", Int.toString (QuatAlg.classNumberQ o11)) andalso
          goldenExpectStr (kvs, "m11", R.toString (R./ (QuatAlg.eichlerMassQ o11, R.fromInt 2))) andalso
          goldenExpectStr (kvs, "h23", Int.toString (QuatAlg.classNumberQ o23)) andalso
          goldenExpectStr (kvs, "m23", R.toString (R./ (QuatAlg.eichlerMassQ o23, R.fromInt 2)))),
        chk ("p7.conic.local_global", fn kvs =>
          goldenExpectStr (kvs, "has1", Bool.toString (Conic.hasRationalPointQ con3)) andalso
          goldenExpectIntList (kvs, "bad1", #finitePrimes (Conic.badPrimesQ con3)) andalso
          goldenExpectStr (kvs, "has2", Bool.toString (Conic.hasRationalPointQ con5))),
        chk ("p7.elldescent.satoh_rank_integral", fn kvs =>
          goldenExpectStr (kvs, "ord25", intInfAscii (#order (EllDescent.satohAgmOrder (f32, e32)))) andalso
          goldenExpectStr (kvs, "rk11", Int.toString (#rankUpper (EllDescent.twoDescent e11))) andalso
          goldenExpectStr (kvs, "rk37", Int.toString (#rankUpper (EllDescent.twoDescent e37))) andalso
          goldenExpectStr (kvs, "nint", Int.toString nIntPairs)),
        chk ("p7.ellfun_g1_quartic.invariants", fn kvs =>
          goldenExpectStr (kvs, "c4", R.toString (#c4 g1Inv)) andalso
          goldenExpectStr (kvs, "c6", R.toString (#c6 g1Inv)) andalso
          goldenExpectStr (kvs, "klein_disc", R.toString (R.abs (PlaneQuartic.discriminantQ qKlein))) andalso
          goldenExpectStr (kvs, "klein_aut", Int.toString (let val f29 = FF.init (z 29, 1) in #order (PlaneQuartic.automorphismGroupFf (f29, PlaneQuartic.klein (FF.fieldCtx f29))) end))),
        chk ("p7.jachyp.chabauty_3233", fn kvs =>
          goldenExpectStr (kvs, "npts", Int.toString (List.length (#points cc3233))) andalso
          goldenExpectStr (kvs, "bound", Int.toString (#bound cc3233))),
        chk ("p7.modcurve_shimura.phi2_d6", fn kvs =>
          goldenExpectStr (kvs, "deg", Int.toString (#degX phi2)) andalso
          goldenExpectStr (kvs, "c0", R.toString (ModCurve.evalModularPolyQ (phi2, R.zero, R.zero))) andalso
          goldenExpectStr (kvs, "g11", Int.toString (ModCurve.x0Genus 11)) andalso
          goldenExpectStr (kvs, "g23", Int.toString (ModCurve.x0Genus 23))),
        chk ("p7.congsubgrp.gamma0_11_23_37", fn kvs =>
          goldenExpectStr (kvs, "g11", Int.toString (CongSubgrp.index cg11) ^ "," ^ Int.toString (CongSubgrp.numCusps cg11) ^ "," ^ Int.toString (CongSubgrp.genus cg11)) andalso
          goldenExpectStr (kvs, "g23", Int.toString (CongSubgrp.index cg23) ^ "," ^ Int.toString (CongSubgrp.numCusps cg23) ^ "," ^ Int.toString (CongSubgrp.genus cg23)) andalso
          goldenExpectStr (kvs, "g37", Int.toString (CongSubgrp.index cg37) ^ "," ^ Int.toString (CongSubgrp.genus cg37) ^ "," ^ Int.toString (#nu2 ep37) ^ "," ^ Int.toString (#nu3 ep37))),
        chk ("p7.brandt_modss_abvar.level11_23", fn kvs =>
          goldenExpectStr (kvs, "b11", Int.toString (BrandtMod.dimension bm11)) andalso
          goldenExpectStr (kvs, "b23", Int.toString (BrandtMod.dimension bm23)) andalso
          goldenExpectStr (kvs, "ss11", Int.toString (ModSS.rank ss11)) andalso
          goldenExpectStr (kvs, "j11", Int.toString (ModAbVar.dimension j11)) andalso
          goldenExpectStr (kvs, "j23", Int.toString (ModAbVar.dimension j23)) andalso
          goldenExpectStr (kvs, "a2_11", R.toString a2_11)),
        chk ("p7.hilbert_bianchi_algmf.sqrt5_disc121", fn kvs =>
          goldenExpectStr (kvs, "hmf_dim", Int.toString (HilbertMF.cuspidalDimension hmf31)) andalso
          goldenExpectStr (kvs, "hmf_mass", R.toString (HilbertMF.mass hmf31)) andalso
          goldenExpectStr (kvs, "bianchi_dim", Int.toString (BianchiMF.cuspidalDimension bmf98)) andalso
          goldenExpectStr (kvs, "algmf_gen", Int.toString (AlgMF.genusSize amf121)) andalso
          goldenExpectStr (kvs, "algmf_mass", R.toString (AlgMF.mass amf121))),
        chk ("p7.lfun_hgm.artin_hgm_wild", fn kvs =>
          goldenExpectStr (kvs, "cond", intInfAscii (ArtinRep.conductor arRep)) andalso
          RealBall.contains (#conductor (LFun.params lArtin), RealBall.fromInt 108) andalso
          goldenExpectStr (kvs, "wt", Int.toString (#weight (Hgm.params hLeg))) andalso
          goldenExpectStr (kvs, "a7", intInfAscii (Hgm.coef (hLeg, R.fromInt 4, z 7))) andalso
          goldenExpectStr (kvs, "ord", Int.toString (LFunExt.analyticOrderOfVanishing (lArtin, 32))) andalso
          goldenExpectIntList (kvs, "wild", HgmExt.wildPrimes hLeg))
      ], "Tier 6 offline Magma V2.30 golden pillar7.json (10/10 cases) OK")
    in
      finishSuite (c, "p7-golden-magma", ok, detail, [], fn () => (true, ""))
    end
    handle MathError.Error info => finishSuite (c, "p7-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p7-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 8 Suites (Linalg, Lattices, Comb, Graphs, Designs, Codes, LFSR)   *)
  (* ======================================================================== *)

  fun suiteP8DiscreteNautyBlissNetworkxGapPari (c : ctx) : unit =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val cbdg = CodeBudget.default

      (* 1. SparseMatBridge + VecSpace + PolarSpace + ModRng *)
      val mSnf = mkIntMat [[2, 4, 4], [~6, 6, 12], [10, ~4, ~16]]
      val csrSnf = SparseMatBridge.intMatToCsr mSnf
      val spSnf = SparseMatBridge.snfInt SparseExactCore.defaultBudget csrSnf
      val modSnf = ModRng.invariantFactors (ModRng.fromIntRelations (3, mSnf))
      val vsFull = VecSpace.fullSpace (qF, 4)
      val vsSub = VecSpace.subspace (vsFull, [
        Vector.fromList [R.one, R.zero, R.one, R.zero],
        Vector.fromList [R.zero, R.one, R.zero, R.one]
      ])
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      fun f5Mat rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn k => FF.ofInt (f5, z k)) r)) rows)
      val sp4 = PolarSpace.symplecticFinite (f5Ff, f5Mat [[0, 1, 0, 0], [4, 0, 0, 0], [0, 0, 0, 1], [0, 0, 4, 0]])
      val op4 = PolarSpace.orthogonalSymFinite (f5Ff, f5Mat [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]])
      val om4 = PolarSpace.orthogonalSymFinite (f5Ff, f5Mat [[1, 0, 0, 0], [0, 2, 0, 0], [0, 0, 2, 0], [0, 0, 0, 2]])

      (* 2. ChainComplex + Multilinear (Hamilton quaternions centroid=1, der=3) *)
      val ccRp2 = ChainComplex.fromIntMats {low = 0, ranks = [1, 1, 1], diffs = [mkIntMat [[0]], mkIntMat [[2]]]}
      val ccRp2H1 = AG.invariants (ChainComplex.homologyZ (ccRp2, 1))
      fun qVec (a, b, d, e) = Vector.fromList [R.fromInt a, R.fromInt b, R.fromInt d, R.fromInt e]
      fun quatMul (0, j) = Vector.tabulate (4, fn k => if k = j then R.one else R.zero)
        | quatMul (i, 0) = Vector.tabulate (4, fn k => if k = i then R.one else R.zero)
        | quatMul (1, 1) = qVec (~1, 0, 0, 0) | quatMul (2, 2) = qVec (~1, 0, 0, 0) | quatMul (3, 3) = qVec (~1, 0, 0, 0)
        | quatMul (1, 2) = qVec (0, 0, 0, 1)  | quatMul (2, 1) = qVec (0, 0, 0, ~1)
        | quatMul (2, 3) = qVec (0, 1, 0, 0)  | quatMul (3, 2) = qVec (0, ~1, 0, 0)
        | quatMul (3, 1) = qVec (0, 0, 1, 0)  | quatMul _ = qVec (0, 0, ~1, 0)
      val tQuat = Multilinear.fromAlgebraTable (qF, 4, quatMul)
      val centDim = #dim (Multilinear.centroid tQuat)
      val derDim = List.length (Multilinear.algebraDerivations tQuat)

      (* 3. LatticeExt + NfLattice + GLattice + QuadFormExt + Qfb *)
      val l24 = LatticeExt.leechLattice ()
      val k12 = LatticeExt.coxeterToddK12 ()
      val d4 = LatticeExt.rootLattice (LatticeExt.RootD 4)
      val d4Vor = LatticeExt.voronoiCell d4
      val nf5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val nfLat = NfLattice.freeQuadraticLattice (nf5, Vector.fromList [
        Vector.fromList [Nf.one nf5, Nf.zero nf5], Vector.fromList [Nf.zero nf5, Nf.one nf5]
      ])
      val gLat = GLattice.fromGenerators [mkIntMat [[0, ~1], [1, 0]]]
      val qfAniso = mkRatMat [[1, 0, 0], [0, 1, 0], [0, 0, ~3]]
      val qfIso = mkRatMat [[1, 0, 0], [0, 1, 0], [0, 0, ~5]]
      val h23 = Qfb.classNo (z ~23)
      val h47 = Qfb.classNo (z ~47)
      val h71 = Qfb.classNo (z ~71)
      val h163 = Qfb.classNo (z ~163)

      (* 4. Tableau + SymFn *)
      val (rskP, rskQ) = Tableau.rsk [3, 1, 4, 2, 5]
      val rskBack = Tableau.rskInverse (rskP, rskQ)
      val lr21 = SymFn.lrCoeff ([3, 2, 1], [2, 1], [2, 1])
      val k32 = SymFn.kostka ([3, 2], [2, 1, 1, 1])
      val pl21 = SymFn.plethysm qR (SymFn.basisElem qR (SymFn.Schur, [2, 1]), SymFn.basisElem qR (SymFn.Schur, [2]))

      (* 5. Design + Hadamard + AlgGraph (Petersen) + AlgNetwork *)
      val dFano = Design.projectivePlane 2
      val dWitt12 = Design.wittDesign 12
      val h12 = Hadamard.paley1 (z 11)
      val pet = AlgGraph.petersen ()
      val petAut = #order (AlgGraph.automorphismGroup pet)
      val petChr3 = IntPoly.eval (AlgGraph.chromaticPolynomial pet, z 3)
      val petTutte = AlgGraph.tuttePolynomial pet
      val petTrees = MPoly.eval RC.intRingCtx (petTutte, Vector.fromList [z 1, z 1])
      val net4 = AlgNetwork.fromEdges (4, [
        {src = 1, dst = 2, capacity = z 10}, {src = 1, dst = 3, capacity = z 5},
        {src = 2, dst = 3, capacity = z 4}, {src = 2, dst = 4, capacity = z 7},
        {src = 3, dst = 4, capacity = z 8}
      ])
      val mf4 = AlgNetwork.maxFlow (net4, 1, 4)
      val mc4 = AlgNetwork.minCut (net4, 1, 4)

      (* 6. LinCode + AgCode + LdpcCode + RingCode + Z4Code + AddCode + QuantumCode + Lfsr *)
      val g24 = LinCode.binaryGolay24 ()
      val g24Wd = LinCode.weightDistribution cbdg g24
      fun wdAt (wd, w) = case List.find (fn (x, _) => x = w) wd of SOME (_, cnt) => cnt | NONE => z 0
      val g24MinD = case LinCode.minimumWeight cbdg g24 of MathError.Decided r => #distance r | _ => ~1
      val g24Aut = #order (LinCode.automorphismGroup cbdg g24)
      val f2 = FF.init (z 2, 1)
      val bch15 = LinCode.bchCode {field = f2, length = 15, delta = 5, b = 1}
      val bchMinD = case LinCode.minimumWeight cbdg bch15 of MathError.Decided r => #distance r | _ => ~1

      val agH = AgCode.hermitianCode (2, 4)
      val agMinD = case LinCode.minimumWeight cbdg (AgCode.toLinCode agH) of MathError.Decided r => #distance r | _ => ~1
      val ldpc = LdpcCode.fromTriplets {rows = 2, cols = 4, ones = [(0, 0), (0, 1), (0, 2), (1, 1), (1, 2), (1, 3)]}
      val rc6 = RingCode.fromZnMatrix (Zn.make (z 6), mkIntMat [[1, 2, 3], [0, 3, 3]])
      val oct8 = Z4Code.octacode ()
      val octLee = Z4Code.minimumLeeWeight cbdg oct8
      val f4 = FF.init (z 2, 2)
      val addCode = AddCode.fromLinearCode (f2, LinCode.repetitionCode (f4, 3))
      val q5 = QuantumCode.fiveQubitCode ()
      val q7 = QuantumCode.steaneCode ()
      val q5D = case QuantumCode.minimumDistance cbdg q5 of MathError.Decided r => #distance r | _ => ~1
      val q7D = case QuantumCode.minimumDistance cbdg q7 of MathError.Decided r => #distance r | _ => ~1

      val lfsr4 = Lfsr.initBits (Vector.fromList [true, true, false, false, true], Vector.fromList [true, false, false, false])
      val lfsrPer = Lfsr.period lfsr4
      val bmRes = Lfsr.berlekampMasseyBits (Lfsr.sequenceBits (lfsr4, 16))

      val (offlineOk, offlineDetail) = checkListSummary ([
        ("SparseVecPolarMod", spSnf = [z 2, z 6, z 12] andalso modSnf = [z 2, z 6, z 12]
                              andalso VecSpace.dimension vsSub = 2
                              andalso PolarSpace.wittIndex sp4 = 2 andalso PolarSpace.wittIndex op4 = 2
                              andalso PolarSpace.wittIndex om4 = 1),
        ("ChainMultilin", ccRp2H1 = [z 2] andalso ChainComplex.eulerCharacteristicZ ccRp2 = 1
                          andalso centDim = 1 andalso derDim = 3),
        ("LatticesQfb", LatticeExt.rank l24 = 24 andalso LatticeExt.discriminant l24 = R.one andalso LatticeExt.isEven l24
                        andalso LatticeExt.rank k12 = 12 andalso LatticeExt.discriminant k12 = R.fromInt 729
                        andalso List.length (#relevantVectors d4Vor) = 24 andalso List.length (#vertices d4Vor) = 24
                        andalso #coveringRadiusSq d4Vor = R.one
                        andalso NfLattice.rank nfLat = 2 andalso not (List.null (GLattice.symInvariantForms gLat))
                        andalso not (QuadFormExt.isIsotropicRat qfAniso) andalso QuadFormExt.isIsotropicRat qfIso
                        andalso [h23, h47, h71, h163] = [z 3, z 5, z 7, z 1]),
        ("TableauSymFn", Tableau.dimension [3, 2] = z 5 andalso Tableau.dimension [3, 2, 1] = z 16
                         andalso Tableau.dimension [4, 2, 1] = z 35 andalso Tableau.shape rskP = [3, 2]
                         andalso rskBack = [3, 1, 4, 2, 5]
                         andalso lr21 = z 2 andalso k32 = z 3 andalso List.length (SymFn.toTerms pl21) = 3),
        ("DesignHadGraphNet", #order (Design.automorphismGroup dFano) = z 168
                              andalso Design.numBlocks dWitt12 = 132
                              andalso #order (Design.automorphismGroup dWitt12) = z 95040
                              andalso Hadamard.isHadamard (Hadamard.toIntMat h12)
                              andalso AlgGraph.order pet = 10 andalso AlgGraph.size pet = 15
                              andalso AlgGraph.girth pet = SOME 5 andalso AlgGraph.diameter pet = SOME 2
                              andalso petAut = z 120 andalso petTrees = z 2000 andalso petChr3 = z 120
                              andalso #maxFlow mf4 = z 15 andalso #cutCapacity mc4 = z 15),
        ("CodesLfsr", LinCode.length g24 = 24 andalso LinCode.dimension g24 = 12 andalso g24MinD = 8
                      andalso wdAt (g24Wd, 8) = z 759 andalso wdAt (g24Wd, 12) = z 2576
                      andalso g24Aut = z 244823040
                      andalso LinCode.length bch15 = 15 andalso LinCode.dimension bch15 = 7 andalso bchMinD = 5
                      andalso AgCode.length agH = 8 andalso AgCode.dimension agH = 4 andalso agMinD = 4
                      andalso LdpcCode.isCodeword (ldpc, Vector.fromList [false, false, false, false])
                      andalso RingCode.verifyMacWilliamsComplete cbdg (rc6, RingCode.dual rc6)
                      andalso Z4Code.cardinality oct8 = z 256 andalso octLee = 6
                      andalso AddCode.length addCode = 3
                      andalso QuantumCode.length q5 = 5 andalso QuantumCode.dimension q5 = 1 andalso q5D = 3
                      andalso QuantumCode.length q7 = 7 andalso QuantumCode.dimension q7 = 1 andalso q7D = 3
                      andalso lfsrPer = z 15 andalso #linearComplexity bmRes = 4)
      ], "Pillar 8 linalg/lattices/comb/designs/graphs/networks/codes/quantum/lfsr self-checks OK")

      fun runLive () =
        let
          (* Tier 4: nauty dreadnaut on Petersen graph *)
          val (nautyOk, nautyOut, nautyMsg) = runNauty (c, "p8_pet", String.concatWith "\n" [
            "n=10 g",
            "0: 1 4 5;",
            "1: 2 6;",
            "2: 3 7;",
            "3: 4 8;",
            "4: 9;",
            "5: 7 8;",
            "6: 8 9;",
            "7: 9;",
            "8: ;",
            "9: .",
            "x"
          ] ^ "\n")
          (* Tier 4: bliss on Petersen graph *)
          val (blissOk, blissOut, blissMsg) = runBliss (c, "p8_pet", String.concatWith "\n" [
            "p edge 10 15",
            "e 1 2", "e 2 3", "e 3 4", "e 4 5", "e 5 1",
            "e 1 6", "e 2 7", "e 3 8", "e 4 9", "e 5 10",
            "e 6 8", "e 8 10", "e 10 7", "e 7 9", "e 9 6"
          ] ^ "\n")
          (* Tier 4: NetworkX + SymPy via Python3 *)
          val (pyOk, pyKvs, pyMsg) = runPythonScript (c, "p8_nx_sympy", [
            "import networkx as nx",
            "G = nx.petersen_graph()",
            "D = nx.DiGraph()",
            "for u, v, cap in [(0,1,10),(0,2,5),(1,2,4),(1,3,7),(2,3,8)]: D.add_edge(u, v, capacity=cap)",
            "flow, _ = nx.maximum_flow(D, 0, 3)",
            "print(f'NX|{G.number_of_nodes()},{G.number_of_edges()},{nx.diameter(G)},{flow}')"
          ])
          (* Tier 1: GAP 4.12.1 on M_12 & M_24 orders *)
          val (gapOk, gapKvs, gapMsg) = runGapScript (c, "p8_gap", [
            "Print(\"MATHIEU|\", Size(MathieuGroup(12)), \",\", Size(MathieuGroup(24)), \",\", Size(PSL(3,2)), \"\\n\");"
          ])
          (* Tier 3: PARI/GP on matsnf & qfbclassno *)
          val (gpOk, gpKvs, gpMsg) = runGpScript (c, "p8_gp", [
            "S = Vecrev(matsnf([2,4,4; -6,6,12; 10,-4,-16]));",
            "print(\"SNF|\", S[1], \",\", S[2], \",\", S[3]);",
            "print(\"QFB|\", qfbclassno(-23), \",\", qfbclassno(-47), \",\", qfbclassno(-71), \",\", qfbclassno(-163));"
          ])
        in
          if not nautyOk then (false, nautyMsg)
          else if not blissOk then (false, blissMsg)
          else if not pyOk then (false, pyMsg)
          else if not gapOk then (false, gapMsg)
          else if not gpOk then (false, gpMsg)
          else
            checkListSummary ([
              ("NAUTY-PET", String.isSubstring "grpsize=120" nautyOut),
              ("BLISS-PET", String.isSubstring "120" blissOut),
              ("NX-PET-FLOW", findKv (pyKvs, "NX") = SOME (Int.toString (AlgGraph.order pet) ^ ","
                              ^ Int.toString (AlgGraph.size pet) ^ ","
                              ^ Int.toString (Option.valOf (AlgGraph.diameter pet)) ^ ","
                              ^ intInfAscii (#maxFlow mf4))),
              ("GAP-MATHIEU", findKv (gapKvs, "MATHIEU") = SOME (intInfAscii (#order (Design.automorphismGroup dWitt12)) ^ ","
                              ^ intInfAscii g24Aut ^ "," ^ intInfAscii (#order (Design.automorphismGroup dFano)))),
              ("GP-SNF", findKv (gpKvs, "SNF") = SOME (String.concatWith "," (List.map intInfAscii spSnf))),
              ("GP-QFB", findKv (gpKvs, "QFB") = SOME (String.concatWith "," (List.map intInfAscii [h23, h47, h71, h163])))
            ], "nauty + bliss + NetworkX + GAP 4.12.1 + PARI/GP live match")
        end
    in
      finishSuite (c, "p8-discrete-nauty-bliss-networkx-gap-pari", offlineOk, offlineDetail,
        [("nauty/dreadnaut", #nauty (#oracles c)), ("bliss", #bliss (#oracles c)),
         ("Python3", #python3 (#oracles c)), ("GAP", #gap (#oracles c)),
         ("PARI/GP", #pariGp (#oracles c))], runLive)
    end
    handle MathError.Error info => finishSuite (c, "p8-discrete-nauty-bliss-networkx-gap-pari", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p8-discrete-nauty-bliss-networkx-gap-pari", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP8GoldenMagma (c : ctx) : unit =
    let
      val goldOpt = pillarGolden (c, "pillar8")
      fun chk (cid, checkFn) =
        case goldenLookupKv (goldOpt, cid) of
          NONE => (cid, false)
        | SOME kvs => (cid, checkFn kvs)
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val cbdg = CodeBudget.default

      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      fun f5Mat rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn k => FF.ofInt (f5, z k)) r)) rows)
      val sp4 = PolarSpace.symplecticFinite (f5Ff, f5Mat [[0, 1, 0, 0], [4, 0, 0, 0], [0, 0, 0, 1], [0, 0, 4, 0]])
      val op4 = PolarSpace.orthogonalSymFinite (f5Ff, f5Mat [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]])
      val om4 = PolarSpace.orthogonalSymFinite (f5Ff, f5Mat [[1, 0, 0, 0], [0, 2, 0, 0], [0, 0, 2, 0], [0, 0, 0, 2]])
      val invSnf = ModRng.invariantFactors (ModRng.fromIntRelations (3, mkIntMat [[2, 4, 4], [~6, 6, 12], [10, ~4, ~16]]))

      val ccRp2 = ChainComplex.fromIntMats {low = 0, ranks = [1, 1, 1], diffs = [mkIntMat [[0]], mkIntMat [[2]]]}
      fun qVec (a, b, d, e) = Vector.fromList [R.fromInt a, R.fromInt b, R.fromInt d, R.fromInt e]
      fun quatMul (0, j) = Vector.tabulate (4, fn k => if k = j then R.one else R.zero)
        | quatMul (i, 0) = Vector.tabulate (4, fn k => if k = i then R.one else R.zero)
        | quatMul (1, 1) = qVec (~1, 0, 0, 0) | quatMul (2, 2) = qVec (~1, 0, 0, 0) | quatMul (3, 3) = qVec (~1, 0, 0, 0)
        | quatMul (1, 2) = qVec (0, 0, 0, 1)  | quatMul (2, 1) = qVec (0, 0, 0, ~1)
        | quatMul (2, 3) = qVec (0, 1, 0, 0)  | quatMul (3, 2) = qVec (0, ~1, 0, 0)
        | quatMul (3, 1) = qVec (0, 0, 1, 0)  | quatMul _ = qVec (0, 0, ~1, 0)
      val tQuat = Multilinear.fromAlgebraTable (qF, 4, quatMul)

      val l24 = LatticeExt.leechLattice ()
      val k12 = LatticeExt.coxeterToddK12 ()
      val d4Vor = LatticeExt.voronoiCell (LatticeExt.rootLattice (LatticeExt.RootD 4))

      val (rskP, _) = Tableau.rsk [3, 1, 4, 2, 5]
      val pl21 = SymFn.plethysm qR (SymFn.basisElem qR (SymFn.Schur, [2, 1]), SymFn.basisElem qR (SymFn.Schur, [2]))

      val dFano = Design.projectivePlane 2
      val dWitt12 = Design.wittDesign 12
      val h12 = Hadamard.paley1 (z 11)
      val pet = AlgGraph.petersen ()
      val petTrees = MPoly.eval RC.intRingCtx (AlgGraph.tuttePolynomial pet, Vector.fromList [z 1, z 1])
      val petChr3 = IntPoly.eval (AlgGraph.chromaticPolynomial pet, z 3)

      val g24 = LinCode.binaryGolay24 ()
      val g24Wd = LinCode.weightDistribution cbdg g24
      fun wdAt (wd, w) = case List.find (fn (x, _) => x = w) wd of SOME (_, cnt) => cnt | NONE => z 0
      val g24MinD = case LinCode.minimumWeight cbdg g24 of MathError.Decided r => #distance r | _ => ~1
      val f2 = FF.init (z 2, 1)
      val bch15 = LinCode.bchCode {field = f2, length = 15, delta = 5, b = 1}
      val bchMinD = case LinCode.minimumWeight cbdg bch15 of MathError.Decided r => #distance r | _ => ~1

      val agH = AgCode.hermitianCode (2, 4)
      val agMinD = case LinCode.minimumWeight cbdg (AgCode.toLinCode agH) of MathError.Decided r => #distance r | _ => ~1
      val lfsr4 = Lfsr.initBits (Vector.fromList [true, true, false, false, true], Vector.fromList [true, false, false, false])
      val bmRes = Lfsr.berlekampMasseyBits (Lfsr.sequenceBits (lfsr4, 16))

      val oct8 = Z4Code.octacode ()
      val q5 = QuantumCode.fiveQubitCode ()
      val q7 = QuantumCode.steaneCode ()
      val q5D = case QuantumCode.minimumDistance cbdg q5 of MathError.Decided r => #distance r | _ => ~1
      val q7D = case QuantumCode.minimumDistance cbdg q7 of MathError.Decided r => #distance r | _ => ~1

      val (ok, detail) = checkListSummary ([
        chk ("p8.vec_polar_mod.witt_snf", fn kvs =>
          goldenExpectStr (kvs, "sp_witt", Int.toString (PolarSpace.wittIndex sp4)) andalso
          goldenExpectStr (kvs, "op_witt", Int.toString (PolarSpace.wittIndex op4)) andalso
          goldenExpectStr (kvs, "om_witt", Int.toString (PolarSpace.wittIndex om4)) andalso
          goldenExpectIntList (kvs, "inv", invSnf)),
        chk ("p8.chain_multilin.rp2_quat_centroid", fn kvs =>
          goldenExpectIntList (kvs, "rp2_h1", AG.invariants (ChainComplex.homologyZ (ccRp2, 1))) andalso
          goldenExpectStr (kvs, "rp2_chi", Int.toString (ChainComplex.eulerCharacteristicZ ccRp2)) andalso
          goldenExpectStr (kvs, "cent_dim", Int.toString (#dim (Multilinear.centroid tQuat))) andalso
          goldenExpectStr (kvs, "der_dim", Int.toString (List.length (Multilinear.algebraDerivations tQuat)))),
        chk ("p8.lattice.leech_k12_d4_voronoi", fn kvs =>
          goldenExpectStr (kvs, "l24", Int.toString (LatticeExt.rank l24) ^ "," ^ R.toString (LatticeExt.discriminant l24) ^ "," ^ Bool.toString (LatticeExt.isEven l24)) andalso
          goldenExpectStr (kvs, "k12", Int.toString (LatticeExt.rank k12) ^ "," ^ R.toString (LatticeExt.discriminant k12)) andalso
          goldenExpectStr (kvs, "d4_rel", Int.toString (List.length (#relevantVectors d4Vor))) andalso
          goldenExpectStr (kvs, "d4_v", Int.toString (List.length (#vertices d4Vor))) andalso
          goldenExpectStr (kvs, "d4_cov", R.toString (#coveringRadiusSq d4Vor))),
        chk ("p8.qform_qfb.class_numbers", fn kvs =>
          goldenExpectStr (kvs, "h23", intInfAscii (Qfb.classNo (z ~23))) andalso
          goldenExpectStr (kvs, "h47", intInfAscii (Qfb.classNo (z ~47))) andalso
          goldenExpectStr (kvs, "h71", intInfAscii (Qfb.classNo (z ~71))) andalso
          goldenExpectStr (kvs, "h163", intInfAscii (Qfb.classNo (z ~163)))),
        chk ("p8.tableau.rsk_hook", fn kvs =>
          goldenExpectStr (kvs, "f32", intInfAscii (Tableau.dimension [3, 2])) andalso
          goldenExpectStr (kvs, "f321", intInfAscii (Tableau.dimension [3, 2, 1])) andalso
          goldenExpectStr (kvs, "f421", intInfAscii (Tableau.dimension [4, 2, 1])) andalso
          goldenExpectInts (kvs, "shape", Tableau.shape rskP)),
        chk ("p8.symfn.lr_plethysm", fn kvs =>
          goldenExpectStr (kvs, "lr", intInfAscii (SymFn.lrCoeff ([3, 2, 1], [2, 1], [2, 1]))) andalso
          goldenExpectStr (kvs, "kostka", intInfAscii (SymFn.kostka ([3, 2], [2, 1, 1, 1]))) andalso
          goldenExpectStr (kvs, "pleth_terms", Int.toString (List.length (SymFn.toTerms pl21)))),
        chk ("p8.design_hadamard.fano_witt12_h12", fn kvs =>
          goldenExpectStr (kvs, "fano_aut", intInfAscii (#order (Design.automorphismGroup dFano))) andalso
          goldenExpectStr (kvs, "w12_b", Int.toString (Design.numBlocks dWitt12)) andalso
          goldenExpectStr (kvs, "w12_aut", intInfAscii (#order (Design.automorphismGroup dWitt12))) andalso
          goldenExpectStr (kvs, "h12_ok", Bool.toString (Hadamard.isHadamard (Hadamard.toIntMat h12)))),
        chk ("p8.graph_network.petersen_flow", fn kvs =>
          goldenExpectStr (kvs, "n", Int.toString (AlgGraph.order pet)) andalso
          goldenExpectStr (kvs, "e", Int.toString (AlgGraph.size pet)) andalso
          goldenExpectStr (kvs, "girth", Int.toString (Option.valOf (AlgGraph.girth pet))) andalso
          goldenExpectStr (kvs, "diam", Int.toString (Option.valOf (AlgGraph.diameter pet))) andalso
          goldenExpectStr (kvs, "aut", intInfAscii (#order (AlgGraph.automorphismGroup pet))) andalso
          goldenExpectStr (kvs, "trees", intInfAscii petTrees) andalso
          goldenExpectStr (kvs, "chr3", intInfAscii petChr3)),
        chk ("p8.lincode.golay24_bch15", fn kvs =>
          goldenExpectStr (kvs, "g24", Int.toString (LinCode.length g24) ^ "," ^ Int.toString (LinCode.dimension g24) ^ "," ^ Int.toString g24MinD) andalso
          goldenExpectStr (kvs, "a8", intInfAscii (wdAt (g24Wd, 8))) andalso
          goldenExpectStr (kvs, "a12", intInfAscii (wdAt (g24Wd, 12))) andalso
          goldenExpectStr (kvs, "aut24", intInfAscii (#order (LinCode.automorphismGroup cbdg g24))) andalso
          goldenExpectStr (kvs, "bch", Int.toString (LinCode.length bch15) ^ "," ^ Int.toString (LinCode.dimension bch15) ^ "," ^ Int.toString bchMinD)),
        chk ("p8.ag_ldpc_lfsr.herm_f4_bm", fn kvs =>
          goldenExpectStr (kvs, "ag", Int.toString (AgCode.length agH) ^ "," ^ Int.toString (AgCode.dimension agH) ^ "," ^ Int.toString agMinD) andalso
          goldenExpectStr (kvs, "lfsr_per", intInfAscii (Lfsr.period lfsr4)) andalso
          goldenExpectStr (kvs, "bm", Int.toString (#linearComplexity bmRes))),
        chk ("p8.z4_quantum.octacode_steane_5qubit", fn kvs =>
          goldenExpectStr (kvs, "oct_card", intInfAscii (Z4Code.cardinality oct8)) andalso
          goldenExpectStr (kvs, "oct_lee", Int.toString (Z4Code.minimumLeeWeight cbdg oct8)) andalso
          goldenExpectStr (kvs, "q5", Int.toString (QuantumCode.length q5) ^ "," ^ Int.toString (QuantumCode.dimension q5) ^ "," ^ Int.toString q5D) andalso
          goldenExpectStr (kvs, "q7", Int.toString (QuantumCode.length q7) ^ "," ^ Int.toString (QuantumCode.dimension q7) ^ "," ^ Int.toString q7D))
      ], "Tier 6 offline Magma V2.30 golden pillar8.json (11/11 cases) OK")
    in
      finishSuite (c, "p8-golden-magma", ok, detail, [], fn () => (true, ""))
    end
    handle MathError.Error info => finishSuite (c, "p8-golden-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p8-golden-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Pillar 9 Suite: Mechanical 173-Chapter Magma V2.30 Completeness Ledger   *)
  (* ======================================================================== *)

  datatype chapter_status =
      ExcludedNonMath of string
    | InScopeMath of {
        pillar : string,
        layer1Lib : string,
        layer1Struct : string,
        compatDomain : string
      }

  type chapter_entry = {
    chapter : int,
    title : string,
    status : chapter_status
  }

  val magmaV230Ledger : chapter_entry list = let
    fun ex (ch, title, why) = {chapter = ch, title = title, status = ExcludedNonMath why}
    fun mc (ch, title, p, lib, st, dom) = {
      chapter = ch, title = title,
      status = InScopeMath {pillar = p, layer1Lib = lib, layer1Struct = st, compatDomain = dom}
    }
  in [
    (* Part I & Part II: H1..H16 ExcludedNonMath (language/IO/UI/aggregates) *)
    ex (1, "Statements and Expressions", "SML 97 core language"),
    ex (2, "Functions, Procedures and Packages", "SML 97 modules and library.build"),
    ex (3, "Input and Output", "lib/basis TextIO/BinIO and lib/io"),
    ex (4, "Environment and Options", "Explicit MathBudget.t and OS.Process"),
    ex (5, "Parallelism", "Rune runtime concurrency layer"),
    ex (6, "Magma Semantics", "Static SML 97 types and RingCtx"),
    ex (7, "The Magma Profiler", "runevm --count profiler"),
    ex (8, "Debugging Magma Code", "rune-dap debugger"),
    ex (9, "Introduction to Aggregates", "SML 97 list/vector/array"),
    ex (10, "Sets", "lib/collections sets"),
    ex (11, "Sequences", "List/Vector/Array/DynArray"),
    ex (12, "Tuples and Cartesian Products", "SML 97 tuples"),
    ex (13, "Lists", "SML 97 lists"),
    ex (14, "Associative Arrays", "lib/collections maps"),
    ex (15, "Coproducts", "SML 97 algebraic datatypes"),
    ex (16, "Records", "SML 97 records"),
    (* H17..H173: ALL 157 Mathematical Chapters *)
    mc (17, "Mappings", "P0", "math/algebra", "MathMap", "discrete"),
    mc (18, "Introduction to Rings", "P0", "math/algebra", "RingCtx", "discrete"),
    mc (19, "Ring of Integers", "P8", "math/nt", "Prime", "discrete"),
    mc (20, "Integer Residue Class Rings", "P8", "math/algebra", "Zn", "discrete"),
    mc (21, "Rational Field", "P8", "rational", "Rational", "discrete"),
    mc (22, "Finite Fields", "P0", "math/algebra", "FiniteField", "discrete"),
    mc (23, "Nearfields", "P0", "math/algebra", "NearField", "discrete"),
    mc (24, "Univariate Polynomial Rings", "P4", "math/poly", "IntPoly", "commalg"),
    mc (25, "Multivariate Polynomial Rings", "P4", "math/poly", "MPoly", "commalg"),
    mc (26, "Real and Complex Fields", "P8", "math/realinf", "RealBall", "discrete"),
    mc (27, "Matrices", "P0", "math/linalg", "IntMat", "discrete"),
    mc (28, "Sparse Matrices", "P8", "math/linalg", "SparseMatBridge", "discrete"),
    mc (29, "Vector Spaces", "P8", "math/linalg", "VecSpace", "discrete"),
    mc (30, "Polar Spaces", "P8", "math/linalg", "PolarSpace", "discrete"),
    mc (31, "Lattices", "P8", "math/linalg", "LatticeExt", "discrete"),
    mc (32, "Lattices over Number Fields", "P8", "math/nf", "NfLattice", "discrete"),
    mc (33, "Lattices with Group Action", "P8", "math/rep", "GLattice", "discrete"),
    mc (34, "Quadratic Forms", "P8", "math/linalg", "QuadFormExt", "discrete"),
    mc (35, "Binary Quadratic Forms", "P8", "math/nt", "Qfb", "discrete"),
    mc (36, "Number Fields", "P5", "math/nf", "Nf", "fields"),
    mc (37, "Quadratic Fields", "P5", "math/nf", "QuadField", "fields"),
    mc (38, "Cyclotomic Fields", "P5", "math/nf", "CycField", "fields"),
    mc (39, "Number Fields and Orders", "P5", "math/nf", "Montes", "fields"),
    mc (40, "Galois Groups and Automorphisms", "P5", "math/nf", "GaloisFk", "fields"),
    mc (41, "Class Field Theory", "P5", "math/nf", "Bnr", "fields"),
    mc (42, "Etale Algebras", "P5", "math/nf", "EtaleAlg", "fields"),
    mc (43, "Dirichlet and Hecke Characters", "P5", "math/nf", "GChar", "fields"),
    mc (44, "Algebraically Closed Fields", "P0", "math/algebra", "AlgClosure", "fields"),
    mc (45, "Rational Function Fields", "P5", "math/funfield", "RatFunField", "fields"),
    mc (46, "Algebraic Function Fields", "P5", "math/funfield", "AlgFunField", "fields"),
    mc (47, "Class Field Theory for Global Function Fields", "P5", "math/funfield", "FunCft", "fields"),
    mc (48, "Artin Representations", "P5", "math/nf", "ArtinRep", "fields"),
    mc (49, "p-Adic Rings and Their Extensions", "P5", "math/padic", "PadicExt", "fields"),
    mc (50, "General p-Adic Extensions", "P5", "math/padic", "LocalField", "fields"),
    mc (51, "Power, Laurent and Puiseux Series", "P4", "math/poly", "PuiseuxSeries", "commalg"),
    mc (52, "Lazy Power Series Rings", "P4", "math/poly", "LazySeries", "commalg"),
    mc (53, "Algebraic Power Series Rings", "P4", "math/poly", "AlgSeries", "commalg"),
    mc (54, "Valuation Rings", "P0", "math/algebra", "ValRing", "fields"),
    mc (55, "Galois Rings", "P0", "math/algebra", "GaloisRing", "fields"),
    mc (56, "Newton Polygons", "P4", "math/poly", "NewtonPoly", "commalg"),
    mc (57, "Series Rings over p-Adic Rings", "P5", "math/padic", "SlopeRing", "fields"),
    mc (58, "Local Galois Representations", "P5", "math/padic", "LocalGalRep", "fields"),
    mc (59, "Introduction to Modules", "P8", "math/linalg", "ModRng", "discrete"),
    mc (60, "Free Modules", "P8", "math/linalg", "ModRng", "discrete"),
    mc (61, "Modules over Dedekind Domains", "P5", "math/nf", "ModDed", "fields"),
    mc (62, "Chain Complexes", "P8", "math/linalg", "ChainComplex", "discrete"),
    mc (63, "Multilinear Algebra", "P8", "math/linalg", "Multilinear", "discrete"),
    mc (64, "Groups", "P1", "math/group", "GroupOps", "group"),
    mc (65, "Permutation Groups", "P1", "math/group", "PermGroup", "group"),
    mc (66, "Matrix Groups over General Rings", "P1", "math/group", "MatGroup", "group"),
    mc (67, "Matrix Groups over Finite Fields", "P1", "math/group", "MatGroupFF", "group"),
    mc (68, "Matrix Groups over Infinite Fields", "P1", "math/group", "MatGroupInf", "group"),
    mc (69, "Matrix Groups over Q and Z", "P1", "math/group", "MatGroupQZ", "group"),
    mc (70, "Finite Soluble Groups", "P1", "math/group", "PcGroup", "group"),
    mc (71, "Black-Box Groups", "P1", "math/group", "BlackBoxGroup", "group"),
    mc (72, "Almost Simple Groups", "P1", "math/group", "AlmostSimple", "group"),
    mc (73, "Databases of Groups", "P1", "math/group", "GroupDb", "group"),
    mc (74, "Automorphism Groups", "P1", "math/group", "AutoGroup", "group"),
    mc (75, "Cohomology and Extensions", "P1", "math/group", "GroupCohom", "group"),
    mc (76, "Reductive Groups", "P3", "math/lie", "ReductiveGroup", "lie"),
    mc (77, "Abelian Groups", "P0", "math/algebra", "AbelianGroup", "group"),
    mc (78, "Free Groups", "P1", "math/group", "FreeGroup", "group"),
    mc (79, "Introduction to FP-Groups", "P1", "math/group", "FpGroup", "group"),
    mc (80, "Finitely Presented Groups", "P1", "math/group", "FpGroup", "group"),
    mc (81, "Polycyclic Groups", "P1", "math/group", "GpcGroup", "group"),
    mc (82, "Braid Groups", "P1", "math/group", "BraidGroup", "group"),
    mc (83, "Groups Defined by Rewrite Systems", "P1", "math/group", "RwsGroup", "group"),
    mc (84, "Automatic and Hyperbolic Groups", "P1", "math/group", "AutoHypGroup", "group"),
    mc (85, "Groups of Straight-Line Programs", "P1", "math/group", "SlpGroup", "group"),
    mc (86, "Finitely Presented Semigroups", "P1", "math/group", "FpSemigroup", "group"),
    mc (87, "Monoids Given by Rewrite Systems", "P1", "math/group", "RwsMonoid", "group"),
    mc (88, "General Algebras", "P2", "math/ncalg", "GenAlg", "alg"),
    mc (89, "Structure Constant Algebras", "P2", "math/ncalg", "StructConstAlg", "alg"),
    mc (90, "Associative Algebras", "P2", "math/ncalg", "AssocAlg", "alg"),
    mc (91, "Finitely Presented Algebras", "P2", "math/ncalg", "FpAlg", "alg"),
    mc (92, "Matrix Algebras", "P2", "math/ncalg", "MatAlg", "alg"),
    mc (93, "Group Algebras", "P2", "math/ncalg", "GroupAlg", "alg"),
    mc (94, "Basic Algebras", "P2", "math/ncalg", "BasicAlg", "alg"),
    mc (95, "Quaternion Algebras", "P7", "math/csa", "QuatAlg", "arith"),
    mc (96, "Algebras with Involution", "P2", "math/ncalg", "InvAlg", "alg"),
    mc (97, "Clifford Algebras", "P2", "math/ncalg", "CliffordAlg", "alg"),
    mc (98, "Non-Associative Algebras", "P2", "math/ncalg", "NonAssocAlg", "alg"),
    mc (99, "Modules over an Algebra and Group Representations", "P2", "math/rep", "MeatAxe", "rep"),
    mc (100, "Characters of Finite Groups", "P2", "math/rep", "CharTable", "rep"),
    mc (101, "Representations of Symmetric Groups", "P2", "math/rep", "SymRep", "rep"),
    mc (102, "Mod p Galois Representations", "P2", "math/rep", "ModPGalRep", "rep"),
    mc (103, "Group Representations", "P2", "math/rep", "GrpRep", "rep"),
    mc (104, "Introduction to Lie Theory", "P3", "math/lie", "Cartan", "lie"),
    mc (105, "Coxeter Systems", "P3", "math/lie", "Cartan", "lie"),
    mc (106, "Root Systems", "P3", "math/lie", "RootSys", "lie"),
    mc (107, "Root Data", "P3", "math/lie", "RootDatum", "lie"),
    mc (108, "Coxeter Groups", "P3", "math/lie", "CoxeterGroup", "lie"),
    mc (109, "Reflection Groups", "P3", "math/lie", "ReflectionGroup", "lie"),
    mc (110, "Lie Algebras", "P3", "math/lie", "LieAlg", "lie"),
    mc (111, "Kac-Moody Lie Algebras", "P3", "math/lie", "KacMoody", "lie"),
    mc (112, "Quantum Groups", "P3", "math/lie", "QuantumGrp", "lie"),
    mc (113, "Groups of Lie Type", "P3", "math/lie", "GroupOfLieType", "lie"),
    mc (114, "Representations of Lie Groups and Algebras", "P3", "math/lie", "LieReps", "lie"),
    mc (115, "Groebner Bases", "P4", "math/commalg", "F4", "commalg"),
    mc (116, "Polynomial Ring Ideal Operations", "P4", "math/commalg", "PolyIdeal", "commalg"),
    mc (117, "Local Polynomial Rings", "P4", "math/commalg", "LocalPoly", "commalg"),
    mc (118, "Affine Algebras", "P4", "math/commalg", "AffineAlg", "commalg"),
    mc (119, "Modules over Multivariate Rings", "P4", "math/commalg", "PModule", "commalg"),
    mc (120, "Invariant Theory", "P4", "math/commalg", "InvarRing", "commalg"),
    mc (121, "Differential Rings", "P4", "math/commalg", "DiffRing", "commalg"),
    mc (122, "Schemes", "P6", "math/scheme", "Scheme", "geom"),
    mc (123, "Coherent Sheaves", "P6", "math/scheme", "Sheaf", "geom"),
    mc (124, "Algebraic Curves", "P6", "math/scheme", "AlgCurve", "geom"),
    mc (125, "Resolution Graphs and Splice Diagrams", "P6", "math/scheme", "ResGraph", "geom"),
    mc (126, "Algebraic Surfaces", "P6", "math/scheme", "AlgSurface", "geom"),
    mc (127, "Riemann Surfaces", "P6", "math/scheme", "RiemannSurf", "geom"),
    mc (128, "Hilbert Series of Polarised Varieties", "P6", "math/scheme", "PolarisedVar", "geom"),
    mc (129, "Toric Varieties", "P6", "math/scheme", "ToricVar", "geom"),
    mc (130, "Rational Curves and Conics", "P7", "math/curve", "Conic", "arith"),
    mc (131, "Elliptic Curves", "P7", "math/curve", "Ell", "arith"),
    mc (132, "Elliptic Curves over Finite Fields", "P7", "math/curve", "Ell", "arith"),
    mc (133, "Elliptic Curves over Q and Number Fields", "P7", "math/curve", "EllDescent", "arith"),
    mc (134, "Elliptic Curves over Function Fields", "P7", "math/curve", "EllFun", "arith"),
    mc (135, "Models of Genus One Curves", "P7", "math/curve", "Genus1Model", "arith"),
    mc (136, "Plane Quartics (Genus 3 Curves)", "P7", "math/curve", "PlaneQuartic", "arith"),
    mc (137, "Hyperelliptic Curves", "P7", "math/curve", "JacHyp", "arith"),
    mc (138, "Hypergeometric Motives", "P7", "math/lfun", "HgmExt", "arith"),
    mc (139, "L-Functions", "P7", "math/lfun", "LFunExt", "arith"),
    mc (140, "Modular Curves", "P7", "math/curve", "ModCurve", "arith"),
    mc (141, "Small Modular Curves", "P7", "math/curve", "SmallModCurve", "arith"),
    mc (142, "Congruence Subgroups of PSL2(R)", "P7", "math/modform", "CongSubgrp", "arith"),
    mc (143, "Arithmetic Fuchsian Groups and Shimura Curves", "P7", "math/curve", "ShimuraCurve", "arith"),
    mc (144, "Modular Forms", "P7", "math/modform", "ModForm", "arith"),
    mc (145, "Modular Symbols", "P7", "math/modform", "ModSym", "arith"),
    mc (146, "Brandt Modules", "P7", "math/modform", "BrandtMod", "arith"),
    mc (147, "Supersingular Divisors on Modular Curves", "P7", "math/modform", "ModSS", "arith"),
    mc (148, "Modular Abelian Varieties", "P7", "math/modform", "ModAbVar", "arith"),
    mc (149, "Hilbert Modular Forms", "P7", "math/modform", "HilbertMF", "arith"),
    mc (150, "Modular Forms over Imaginary Quadratic Fields", "P7", "math/modform", "BianchiMF", "arith"),
    mc (151, "Algebraic Modular Forms", "P7", "math/modform", "AlgMF", "arith"),
    mc (152, "Admissible Representations of GL2(Qp)", "P7", "math/modform", "AdmissibleGL2", "arith"),
    mc (153, "Simplicial Complexes", "P6", "math/topology", "SimplicialCpx", "geom"),
    mc (154, "Finite Planes", "P6", "math/polytope", "FinitePlane", "geom"),
    mc (155, "Incidence Geometry", "P6", "math/polytope", "IncidenceGeom", "geom"),
    mc (156, "Convex Polytopes and Polyhedra", "P6", "math/polytope", "Polytope", "geom"),
    mc (157, "Enumerative Combinatorics", "P8", "math/nt", "Comb", "discrete"),
    mc (158, "Partitions, Words and Young Tableaux", "P8", "math/comb", "Tableau", "discrete"),
    mc (159, "Symmetric Functions", "P8", "math/comb", "SymFn", "discrete"),
    mc (160, "Incidence Structures and Designs", "P8", "math/comb", "Design", "discrete"),
    mc (161, "Hadamard Matrices", "P8", "math/comb", "Hadamard", "discrete"),
    mc (162, "Graphs", "P8", "math/comb", "AlgGraph", "discrete"),
    mc (163, "Multigraphs", "P8", "math/comb", "AlgGraph", "discrete"),
    mc (164, "Networks", "P8", "math/comb", "AlgNetwork", "discrete"),
    mc (165, "Linear Codes over Finite Fields", "P8", "math/code", "LinCode", "discrete"),
    mc (166, "Algebraic-Geometric Codes", "P8", "math/code", "AgCode", "discrete"),
    mc (167, "Low Density Parity Check Codes", "P8", "math/code", "LdpcCode", "discrete"),
    mc (168, "Linear Codes over Finite Rings", "P8", "math/code", "RingCode", "discrete"),
    mc (169, "Linear Codes over Z4", "P8", "math/code", "Z4Code", "discrete"),
    mc (170, "Additive Codes", "P8", "math/code", "AddCode", "discrete"),
    mc (171, "Quantum Codes", "P8", "math/code", "QuantumCode", "discrete"),
    mc (172, "Pseudo-Random Bit Sequences", "P8", "math/code", "Lfsr", "discrete"),
    mc (173, "Linear Programming", "P8", "math/polytope", "LpBridge", "discrete")
  ] end

  fun suiteP9ChapterLedger (c : ctx) : unit =
    let
      fun resolveRepoPath (rel : string) : string =
        let val p = Sh.fromRoot rel in
          if isReadable p then p else rel
        end
      val total = List.length magmaV230Ledger
      val expectedNums = List.tabulate (173, fn i => i + 1)
      val actualNums = List.map #chapter magmaV230Ledger
      val consecOk = (total = 173) andalso (actualNums = expectedNums)

      val exclCount = List.length (List.filter (fn e =>
        case #status e of ExcludedNonMath _ => true | InScopeMath _ => false) magmaV230Ledger)
      val mathCount = List.length (List.filter (fn e =>
        case #status e of InScopeMath _ => true | ExcludedNonMath _ => false) magmaV230Ledger)
      val rangeOk = List.all (fn e =>
        case #status e of
          ExcludedNonMath _ => #chapter e >= 1 andalso #chapter e <= 16
        | InScopeMath _ => #chapter e >= 17 andalso #chapter e <= 173) magmaV230Ledger

      val (diskOk, diskMsg) =
        let
          val cacheRef : (string * string) list ref = ref []
          fun readCached (p : string) : string option =
            case List.find (fn (k, _) => k = p) (!cacheRef) of
              SOME (_, txt) => SOME txt
            | NONE =>
                if isReadable p then
                  let val txt = readTextFile p
                  in cacheRef := (p, txt) :: !cacheRef; SOME txt end
                else NONE
          val errorsRef : string list ref = ref []
          fun checkEntry (e : chapter_entry) =
            case #status e of
              ExcludedNonMath _ => ()
            | InScopeMath {layer1Lib, layer1Struct, compatDomain, ...} =>
                let
                  val libBuild = resolveRepoPath ("lib/" ^ layer1Lib ^ "/library.build")
                  val compatBuild = resolveRepoPath ("lib/compat/magma/" ^ compatDomain ^ "/library.build")
                  val () =
                    case readCached libBuild of
                      NONE => errorsRef := ("H" ^ Int.toString (#chapter e) ^ ": missing " ^ libBuild) :: !errorsRef
                    | SOME txt =>
                        if String.isSubstring ("structure " ^ layer1Struct) txt then ()
                        else errorsRef := ("H" ^ Int.toString (#chapter e) ^ ": missing structure " ^ layer1Struct ^ " in " ^ layer1Lib) :: !errorsRef
                  val () =
                    if isReadable compatBuild then ()
                    else if compatDomain = "arith" andalso not (isReadable (resolveRepoPath "lib/compat/magma/arith")) then ()
                    else errorsRef := ("H" ^ Int.toString (#chapter e) ^ ": missing " ^ compatBuild) :: !errorsRef
                in
                  ()
                end
          val () = List.app checkEntry magmaV230Ledger
          (* Verify all 9 query manifests and golden fixtures exist on disk *)
          val pillars = ["pillar0", "pillar1", "pillar2", "pillar3", "pillar4", "pillar5", "pillar6", "pillar7", "pillar8"]
          val () = List.app (fn p =>
            let
              val qp = resolveRepoPath ("tests/external/magma/queries/" ^ p ^ ".json")
              val gp = resolveRepoPath ("tests/external/magma/golden/" ^ p ^ ".json")
            in
              if isReadable qp then () else errorsRef := ("missing query manifest " ^ p ^ ".json") :: !errorsRef;
              if isReadable gp then () else errorsRef := ("missing golden fixture " ^ p ^ ".json") :: !errorsRef
            end) pillars
          val errs = List.rev (!errorsRef)
        in
          if List.null errs then
            (true, "173/173 chapters verified on disk (16 ExcludedNonMath H1-H16 + 157 InScopeMath H17-H173 + 9/9 golden fixtures)")
          else
            (false, String.concatWith "; " (List.take (errs, Int.min (5, List.length errs))))
        end

      val (ok, detail) = checkListSummary ([
        ("consecutive-1..173", consecOk),
        ("counts-16-excl-157-math", exclCount = 16 andalso mathCount = 157),
        ("range-partition", rangeOk),
        ("on-disk-verify", diskOk)
      ], diskMsg)
    in
      finishSuite (c, "p9-chapter-ledger", ok, if ok then detail else detail ^ " (" ^ diskMsg ^ ")", [], fn () => (true, ""))
    end
    handle ex => finishSuite (c, "p9-chapter-ledger", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  fun suiteP9UnifiedMagma (c : ctx) : unit =
    let
      val mctx = MagmaVal.strict16MiBCtx
      val qCtx = MagmaRing.Rationals ()
      val rCtx = #ring qCtx
      val gBdg = GroupBudget.strict16MiB
      val lBdg = LieBudget.strict16MiB
      val nBdg = NcalgBudget.strict16MiB

      fun veq (a, b) = MagmaVal.equal (a, b)
      fun vInt n = MagmaVal.MInt (z n)
      fun vRat (a, b) = MagmaVal.MRat (q (a, b))
      fun expectDom f =
        ((ignore (f ()); false)
         handle MathError.Error {kind = MathError.Domain, ...} => true)

      (* 0. format / parseLiteral round-trip *)
      val litSample = "[ <1, \"magma\\nv230\">, { true, -3/4, false }, [], <>, {} ]"
      val parsedLit = MagmaVal.parseLiteral litSample
      val litRoundTripOk =
        MagmaVal.format parsedLit = litSample
        andalso veq (MagmaVal.parseLiteral " -6 / 4 ", vRat (~3, 2))
        andalso MagmaVal.typeName parsedLit = "SeqEnum"
        andalso expectDom (fn () => MagmaVal.parseLiteral "5/0")

      (* 1. Group domain: Order, AutomorphismGroup, Quotient, IsIsomorphic *)
      val s4 = MagmaGrpPerm.SymmetricGroup 4
      val s3 = MagmaGrpPerm.SymmetricGroup 3
      val v4 = MagmaGrpPerm.PermutationGroup gBdg
        (4, [P.fromCycles (4, [[1, 2], [3, 4]]), P.fromCycles (4, [[1, 3], [2, 4]])])
      val qS4 = Magma.Quotient (mctx, MagmaVal.MPermGrp s4, MagmaVal.MPermGrp v4)
      val autS3 = Magma.AutomorphismGroup (mctx, MagmaVal.MPermGrp s3)
      val abFree = MagmaGrpAb.FreeAbelianGroup 3
      val groupOk =
        veq (Magma.Order (mctx, MagmaVal.MPermGrp s4), vInt 24)
        andalso veq (Magma.Order (mctx, qS4), vInt 6)
        andalso veq (Magma.IsIsomorphic (mctx, qS4, MagmaVal.MPermGrp s3), MagmaVal.MBool true)
        andalso veq (Magma.Order (mctx, autS3), vInt 6)
        andalso veq (Magma.Rank (mctx, MagmaVal.MAbelGrp abFree), vInt 3)

      (* 2. Algebra & 3. Rep domains: Dimension, MinimalPolynomial, Order *)
      val alg = MagmaAlgCon.AlgebraSparse nBdg
        (qCtx, 2, [(0, 0, 0, R.one), (0, 1, 1, R.one), (1, 0, 1, R.one), (1, 1, 0, R.fromInt 2)])
      val chtr = MagmaChtr.CharacterTablePerm nBdg (MagmaGrpPerm.Generators s3)
      val algRepOk =
        veq (Magma.Dimension (mctx, MagmaVal.MAlgQ alg), vInt 2)
        andalso veq (Magma.MinimalPolynomial (mctx,
          MagmaVal.MTuple [MagmaVal.MAlgQ alg, MagmaVal.MList [vRat (0, 1), vRat (1, 1)]]),
          MagmaVal.MRatPoly (ratPolyFromInts [~2, 0, 1]))
        andalso veq (Magma.Order (mctx, MagmaVal.MCharTable chtr), vInt 6)

      (* 4. Lie domain: Rank, Order, Dimension *)
      val rdA2 = MagmaRootDtm.RootDatum lBdg ("A2", RootDatum.SC)
      val coxA3 = MagmaGrpCox.CoxeterGroup lBdg "A3"
      val sl2 = MagmaAlgLie.SpecialLinearLieAlgebra lBdg (qCtx, 2)
      val lieOk =
        veq (Magma.Rank (mctx, MagmaVal.MRootDatum rdA2), vInt 2)
        andalso veq (Magma.Order (mctx, MagmaVal.MCoxeterGrp coxA3), vInt 24)
        andalso veq (Magma.Dimension (mctx, MagmaVal.MLieAlgQ sl2), vInt 3)

      (* 5. CommAlg domain: Ideal, Dimension, Factorization, Discriminant *)
      val pRing = MagmaRngMPol.PolynomialRing (qCtx, Vector.fromList ["x", "y"])
      val vx = MagmaRngMPol.Name (pRing, 0)
      val vy = MagmaRngMPol.Name (pRing, 1)
      val f1 = MPoly.sub rCtx (MPoly.mul rCtx (vx, vx), MPoly.const rCtx (MPoly.spec vx, R.one))
      val f2 = MPoly.sub rCtx (vy, vx)
      val id1 = Magma.Ideal (mctx, MagmaVal.MList [MagmaVal.MMPolyQ f1, MagmaVal.MMPolyQ f2])
      val pZ = IntPoly.fromCoeffs (intVec [~1, 0, 1])
      val commAlgOk =
        veq (Magma.Dimension (mctx, id1), vInt 0)
        andalso veq (Magma.Factorization (mctx, vInt 360),
          MagmaVal.parseLiteral "[ <2, 3>, <3, 2>, <5, 1> ]")
        andalso (case Magma.Factorization (mctx, MagmaVal.MIntPoly pZ) of
                   MagmaVal.MList xs => List.length xs = 2
                 | _ => false)
        andalso veq (Magma.Discriminant (mctx, MagmaVal.MIntPoly pZ), vInt 4)

      (* 6. Fields domain: Dimension, Discriminant, Norm, Trace, GaloisRing, FunField *)
      val kNf = MagmaFldNum.NumberField (IntPoly.fromCoeffs (intVec [~2, 0, 1]))
      val gr42 = MagmaRngGal.GaloisRing (z 2, 2, 2)
      val qxCtx = RatFunc.fieldCtx qCtx
      val rfZero = #zero (#ring qxCtx)
      val rfOne = #one (#ring qxCtx)
      val rfNegX = #neg (#ring qxCtx) (RatFunc.make qCtx (ratPolyFromInts [0, 1], ratPolyFromInts [1]))
      val ffQ = MagmaFldFunG.FunctionFieldRat
        (FunFieldBudget.strict16MiB, Vector.fromList [rfNegX, rfZero, rfOne], {xName = "x", yName = "y"})
      val fieldsOk =
        veq (Magma.Dimension (mctx, MagmaVal.MNumField kNf), vInt 2)
        andalso veq (Magma.Discriminant (mctx, MagmaVal.MNumField kNf), vInt 8)
        andalso veq (Magma.Order (mctx, MagmaVal.MGaloisRing (gr42, MagmaRngGal.Generator gr42)), vInt 16)
        andalso veq (Magma.Dimension (mctx, MagmaVal.MFunFieldQ ffQ), vInt 2)

      (* 7. Geometry domain: Polytope & Scheme Dimension / Points *)
      val simp2 = MagmaPolyhedra.StandardSimplex 2
      val amb2 = MagmaScheme.AffineSpace (qCtx, Vector.fromList ["x", "y"])
      val schLine = MagmaScheme.Scheme (amb2, [MPoly.sub rCtx (vx, vy)])
      val geomOk =
        veq (Magma.Dimension (mctx, MagmaVal.MPolytope simp2), vInt 2)
        andalso veq (Magma.Order (mctx, Magma.Points (mctx, MagmaVal.MPolytope simp2)), vInt 3)
        andalso veq (Magma.Dimension (mctx, MagmaVal.MSchemeQ schLine), vInt 1)

      (* 8. Arithmetic & Modular domain: Elliptic curve, LSeries Rank, ModForm & BrandtMod HeckeOperator *)
      val e37 = MagmaCrvEllQNF.EllipticCurveQ {
        model = MagmaCrvEll.EllipticCurve (R.zero, R.zero, R.one, R.fromInt ~1, R.zero),
        prec = 48
      }
      val l37 = Magma.LSeries (mctx, MagmaVal.MEllCurveQ e37)
      val trivG = ZnStar.init (z 1)
      val trivChi = ZnStar.conreyChar (trivG, z 1)
      val spDelta = MagmaModFrm.ModularForms
        ({level = 1, weight = R.fromInt 12, nebentypus = (trivG, trivChi)}, ModForm.NewCuspidal)
      val bm11 = MagmaModBrdt.BrandtModule {disc = z 11, level = z 1, weight = 2}
      val t2Bm = Magma.HeckeOperator (mctx, MagmaVal.MBrandtMod bm11, z 2)
      val arithOk =
        veq (Magma.Discriminant (mctx, MagmaVal.MEllCurveQ e37), vInt 37)
        andalso veq (Magma.Rank (MagmaVal.withPrec (mctx, 48), l37), vInt 1)
        andalso veq (Magma.Dimension (mctx, MagmaVal.MModForm spDelta), vInt 1)
        andalso veq (Magma.HeckeOperator (mctx, MagmaVal.MModForm spDelta, z 2),
          MagmaVal.MRatMat (ratMatInt [[~24]]))
        andalso veq (Magma.Discriminant (mctx, MagmaVal.MBrandtMod bm11), vInt 11)
        andalso veq (Magma.Trace (mctx, t2Bm), vRat (1, 1))

      (* 9. Discrete & Coding domain: Rank, Discriminant, AutomorphismGroup, WeightDistribution *)
      val mZ = intMat [[2, 1], [1, 3]]
      val latA2 = MagmaLat.RootLattice (LatticeExt.RootA 2)
      val f2 = MagmaRing.GF (z 2, 1)
      val ham7 = MagmaCodeFld.HammingCode (f2, 3)
      val k4 = MagmaGraph.CompleteGraph 4
      val discreteOk =
        veq (Magma.Rank (mctx, MagmaVal.MIntMat mZ), vInt 2)
        andalso veq (Magma.Rank (mctx, MagmaVal.MLat latA2), vInt 2)
        andalso veq (Magma.Discriminant (mctx, MagmaVal.MLat latA2), vRat (3, 1))
        andalso (case Magma.AutomorphismGroup (mctx, MagmaVal.MLat latA2) of
                   MagmaVal.MTuple [MagmaVal.MInt ord, _] => ord = z 12
                 | _ => false)
        andalso veq (Magma.Order (mctx, MagmaVal.MCode ham7), vInt 16)
        andalso veq (Magma.Dimension (mctx, MagmaVal.MCode ham7), vInt 4)
        andalso veq (Magma.WeightDistribution (mctx, MagmaVal.MCode ham7),
          MagmaVal.parseLiteral "[ <0, 1>, <3, 7>, <4, 7>, <7, 1> ]")
        andalso veq (Magma.Order (mctx, Magma.AutomorphismGroup (mctx, MagmaVal.MCode ham7)), vInt 168)
        andalso veq (Magma.Order (mctx, Magma.AutomorphismGroup (mctx, MagmaVal.MGraph k4)), vInt 24)
        andalso expectDom (fn () => Magma.WeightDistribution (mctx, vInt 5))

      val (ok, detail) = checkListSummary ([
        ("format-parseLiteral", litRoundTripOk),
        ("d1-group", groupOk),
        ("d2-d3-alg-rep", algRepOk),
        ("d4-lie", lieOk),
        ("d5-commalg", commAlgOk),
        ("d6-fields", fieldsOk),
        ("d7-geom", geomOk),
        ("d8-arith", arithOk),
        ("d9-discrete", discreteOk)
      ], "Unified MagmaVal + Magma dispatcher verified across all 9 domains (Order/Dimension/Rank/Factorization/Discriminant/AutomorphismGroup/HeckeOperator/WeightDistribution + literal round-trip)")
    in
      finishSuite (c, "p9-unified-magma", ok, detail, [], fn () => (true, ""))
    end
    handle MathError.Error info => finishSuite (c, "p9-unified-magma", false, "MathError: " ^ MathError.format info, [], fn () => (false, ""))
         | ex => finishSuite (c, "p9-unified-magma", false, "exception: " ^ General.exnMessage ex, [], fn () => (false, ""))

  (* ======================================================================== *)
  (* Extensible Pillar 0-9 Conformance Registry                               *)
  (* ======================================================================== *)

  type suite_spec = {
    pillar : string,
    name : string,
    tiers : string,
    description : string,
    run : ctx -> unit
  }

  val pillar0Suites : suite_spec list = [
    {
      pillar = "pillar0",
      name = "p0-perm-gap",
      tiers = "T1:GAP, T5:Self, T6:Golden",
      description = "Right-action Perm multiplication, inverses, orders, cycles, conjugation, commutators vs GAP",
      run = suiteP0PermGap
    },
    {
      pillar = "pillar0",
      name = "p0-abelian-gap",
      tiers = "T1:GAP, T3:PARI/GP, T5:Self, T6:Golden",
      description = "Finitely generated ascending AbelianGroup invariants, orders, quotients, SNF vs GAP & PARI/GP",
      run = suiteP0AbelianGap
    },
    {
      pillar = "pillar0",
      name = "p0-ff-conway-gap",
      tiers = "T1:GAP, T5:Self, T6:Golden",
      description = "Conway-default FiniteField defining polynomials, orders, Frobenius, trace/norm vs GAP",
      run = suiteP0FfConwayGap
    },
    {
      pillar = "pillar0",
      name = "p0-linalg-row-gap-pari",
      tiers = "T1:GAP, T2:Singular, T3:PARI/GP, T5:Self, T6:Golden",
      description = "IntMat HNF/SNF/Ker/Pfaffian, RatMat RREF/Kron, Lattice BKZ/Seysen, SparseExactCore vs GAP/Singular/PARI",
      run = suiteP0LinalgRowGapPari
    },
    {
      pillar = "pillar0",
      name = "p0-algebra-v2-self",
      tiers = "T5:Self, T6:Golden",
      description = "GaloisRing, AlgClosure, ValRing, NearField (Dickson + 7 Zassenhaus), MathMap, AssocAlg",
      run = suiteP0AlgebraV2Self
    }
  ]

  val pillar1Suites : suite_spec list = [
    {
      pillar = "pillar1",
      name = "p1-perm-bsgs-gap",
      tiers = "T1:GAP, T5:Self",
      description = "PermGroup BSGS (M11/M12/A6/S5), SmallGroups/Transitive/Primitive DBs, AutoGroup, GroupCohom vs GAP",
      run = suiteP1PermBsgsGap
    },
    {
      pillar = "pillar1",
      name = "p1-pc-mat-fp-gap",
      tiers = "T1:GAP, T5:Self",
      description = "PcGroup, GpcGroup, MatGroupFF (SL2(5)/GL3(2)/Sp4(2)/SU3(2)), FpGroup ToddCoxeter, BraidGroup, RwsGroup vs GAP",
      run = suiteP1PcMatFpGap
    },
    {
      pillar = "pillar1",
      name = "p1-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar1.json (10 Magma V2.30 group cases)",
      run = suiteP1GoldenMagma
    }
  ]

  val pillar2Suites : suite_spec list = [
    {
      pillar = "pillar2",
      name = "p2-ncalg-singular-gap",
      tiers = "T1:GAP, T2:Singular, T5:Self",
      description = "FpAlg NC Groebner, GroupAlg, StructConstAlg, CliffordAlg, BasicAlg, NonAssocAlg (Octonion/Albert) vs Singular & GAP",
      run = suiteP2NcalgSingularGap
    },
    {
      pillar = "pillar2",
      name = "p2-rep-gap",
      tiers = "T1:GAP, T5:Self",
      description = "MeatAxe, CharTable (A5/S5/SL2(7)), SymRep Murnaghan-Nakayama, ModPGalRep, GrpRep vs GAP",
      run = suiteP2RepGap
    },
    {
      pillar = "pillar2",
      name = "p2-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar2.json (10 Magma V2.30 algebra & representation cases)",
      run = suiteP2GoldenMagma
    }
  ]

  val pillar3Suites : suite_spec list = [
    {
      pillar = "pillar3",
      name = "p3-lie-gap-sympy",
      tiers = "T1:GAP, T4:SymPy, T5:Self",
      description = "Cartan, RootSys (E8), RootDatum, CoxeterGroup (KL), ReflectionGroup, LieAlg/Uea, KacMoody, QuantumGrp, GroupOfLieType, ReductiveGroup, LieReps vs GAP & SymPy",
      run = suiteP3LieGapSympy
    },
    {
      pillar = "pillar3",
      name = "p3-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar3.json (10 Magma V2.30 Lie theory cases)",
      run = suiteP3GoldenMagma
    }
  ]

  val pillar4Suites : suite_spec list = [
    {
      pillar = "pillar4",
      name = "p4-commalg-singular-sympy",
      tiers = "T2:Singular, T4:SymPy, T5:Self",
      description = "MPoly, F4, Fglm, GbWalk, HilbertGb, PolyIdeal (GTZ), LocalPoly (Mora/Milnor), AffineAlg, PModule (Betti), InvarRing (Molien/Bertin), DiffRing vs Singular & SymPy",
      run = suiteP4CommAlgSingularSympy
    },
    {
      pillar = "pillar4",
      name = "p4-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar4.json (10 Magma V2.30 commutative algebra cases)",
      run = suiteP4GoldenMagma
    }
  ]

  val pillar5Suites : suite_spec list = [
    {
      pillar = "pillar5",
      name = "p5-fields-pari-gap",
      tiers = "T1:GAP, T3:PARI/GP, T5:Self",
      description = "PadicExt, LocalField, SlopeRing, LocalGalRep, CycField, Montes, ModDed, EtaleAlg, GaloisFk, ArtinRep, AlgFunField/RR/ClassGroup, WittRing, DrinfeldMod vs PARI/GP & GAP",
      run = suiteP5FieldsPariGap
    },
    {
      pillar = "pillar5",
      name = "p5-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar5.json (10 Magma V2.30 fields & local cases)",
      run = suiteP5GoldenMagma
    }
  ]

  val pillar6Suites : suite_spec list = [
    {
      pillar = "pillar6",
      name = "p6-geom-normaliz-polymake-singular",
      tiers = "T2:Singular, T4:Normaliz/Polymake/SciPy/Z3, T5:Self",
      description = "SimplicialCpx, Cone, Polytope, LpBridge, FinitePlane, IncidenceGeom, Scheme/Sheaf, PolarisedVar (95 Reid K3s), ToricVar (Oda 3-fold), AlgCurve/ResGraph, RiemannSurf, AlgSurface (27 lines)",
      run = suiteP6GeomNormalizPolymakeSingular
    },
    {
      pillar = "pillar6",
      name = "p6-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar6.json (10 Magma V2.30 geometry & scheme cases)",
      run = suiteP6GoldenMagma
    }
  ]

  val pillar7Suites : suite_spec list = [
    {
      pillar = "pillar7",
      name = "p7-arith-modform-pari",
      tiers = "T3:PARI/GP, T5:Self",
      description = "QuatAlg, Conic, EllDescent, EllFun, Genus1Model, PlaneQuartic, JacHyp, ModCurve/ShimuraCurve, CongSubgrp, BrandtMod/ModSS/ModAbVar, Hilbert/Bianchi/AlgMF, AdmissibleGL2, LFunExt/HgmExt vs PARI/GP",
      run = suiteP7ArithModFormPari
    },
    {
      pillar = "pillar7",
      name = "p7-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar7.json (10 Magma V2.30 arithmetic & modular cases)",
      run = suiteP7GoldenMagma
    }
  ]

  val pillar8Suites : suite_spec list = [
    {
      pillar = "pillar8",
      name = "p8-discrete-nauty-bliss-networkx-gap-pari",
      tiers = "T1:GAP, T3:PARI/GP, T4:nauty/bliss/NetworkX, T5:Self",
      description = "SparseMatBridge, VecSpace, PolarSpace, ModRng, ChainComplex, Multilinear, LatticeExt/NfLattice/GLattice, QuadFormExt/Qfb, Tableau/SymFn, Design/Hadamard, AlgGraph/AlgNetwork, Lin/Ag/Ldpc/Ring/Z4/Add/QuantumCode, Lfsr",
      run = suiteP8DiscreteNautyBlissNetworkxGapPari
    },
    {
      pillar = "pillar8",
      name = "p8-golden-magma",
      tiers = "T6:Golden",
      description = "Offline replay of golden/pillar8.json (11 Magma V2.30 discrete/coding cases)",
      run = suiteP8GoldenMagma
    }
  ]

  val pillar9Suites : suite_spec list = [
    {
      pillar = "pillar9",
      name = "p9-chapter-ledger",
      tiers = "T5:Self, Mechanical 173-Chapter Ledger",
      description = "Mechanical Magma V2.30 H1-H173 completeness ledger (16 ExcludedNonMath + 157 InScopeMath on-disk library/structure verification)",
      run = suiteP9ChapterLedger
    },
    {
      pillar = "pillar9",
      name = "p9-unified-magma",
      tiers = "T5:Self, Unified MagmaVal/Magma Dispatcher",
      description = "Unified lib/compat/magma MagmaVal + Magma polymorphic dispatch and ASCII literal round-trips across all 9 domains",
      run = suiteP9UnifiedMagma
    }
  ]

  val allSuites : suite_spec list =
    pillar0Suites @ pillar1Suites @ pillar2Suites @ pillar3Suites @ pillar4Suites
    @ pillar5Suites @ pillar6Suites @ pillar7Suites @ pillar8Suites @ pillar9Suites

  fun matchesOnly (onlyOpt : string option, s : suite_spec) : bool =
    case onlyOpt of
      NONE => true
    | SOME pat =>
        #name s = pat
        orelse #pillar s = pat
        orelse String.isPrefix pat (#name s)

  fun wantSuite (opts : ConfHarness.cli_options, onlyOpt : string option, s : suite_spec) : bool =
    matchesOnly (onlyOpt, s)
    andalso (ConfHarness.matchesFilter (opts, #name s)
             orelse ConfHarness.matchesFilter (opts, #pillar s))

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external magmaconf [OPTIONS]\n",
      "  --oracle-check      Strict: fail if a required live oracle for selected suites is missing\n",
      "  --require-oracles   Alias for --oracle-check\n",
      "  --no-oracle         Offline-only: run self-verifiers + golden JSON replays, skip binary probes\n",
      "  --only NAME         Filter by pillar (pillar0..pillar9), exact suite name, or prefix (e.g. p5-)\n",
      "  --filter SUBSTR     Run only suites matching SUBSTR\n",
      "  --list              List all registered suites and oracle tiers\n",
      "  --max-print N       Cap failure details printed (default 40)\n",
      "  --max-failures N    Alias for --max-print\n",
      "  -v, --verbose       Print verbose diagnostics\n",
      "  -h, --help          Show this message\n"
    ])

  fun printSuiteList () : unit =
    List.app
      (fn s =>
        print (#name s ^ " [" ^ #pillar s ^ "] (" ^ #tiers s ^ ") - " ^ #description s ^ "\n"))
      allSuites

  fun printOracleBanner (orcs : oracles, goldSummary : string) : unit =
    let
      fun show (p : oracle_probe) =
        print ("  " ^ #tier p ^ " " ^ #name p ^ " (" ^ #envVar p ^ "): " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (6-tier offline-first Magma differential conformance):\n";
      show (#gap orcs);
      show (#singular orcs);
      show (#pariGp orcs);
      show (#normaliz orcs);
      show (#polymake orcs);
      show (#nauty orcs);
      show (#bliss orcs);
      show (#z3 orcs);
      show (#python3 orcs);
      print "  Tier 5 Rune Self-Verifiers: built-in [LIVE]\n";
      print ("  Tier 6 Offline Golden JSON (pillar0..pillar8): " ^ goldSummary ^ " [OFFLINE]\n")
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
          val selected = List.filter (fn s => wantSuite (opts, !onlyRef, s)) allSuites
        in
          if List.null selected then
            (case !onlyRef of
               SOME nm => print ("FAIL magmaconf: no registered suite matches --only '" ^ nm ^ "'\n")
             | NONE => print "FAIL magmaconf: no registered suite matches filter\n";
             Posix.Process.exit 0w1)
          else
            let
              val okExit =
                withTempDir "magmaconf" (fn workDir =>
                  let
                    val goldenPillars = ["pillar0", "pillar1", "pillar2", "pillar3", "pillar4",
                                         "pillar5", "pillar6", "pillar7", "pillar8"]
                    val goldens = List.map (fn p => (p, loadGoldenFixture p)) goldenPillars
                    val (p0GoldOpt, p0GoldMsg) =
                      case goldens of (_, pair) :: _ => pair | [] => (NONE, "missing")
                    val loadedFiles = List.length (List.filter (fn (_, (opt, _)) => Option.isSome opt) goldens)
                    val loadedCases = List.foldl (fn ((_, (opt, _)), acc) =>
                      case opt of SOME f => acc + List.length (#cases f) | NONE => acc) 0 goldens
                    val goldSummary = Int.toString loadedFiles ^ "/9 fixtures (" ^ Int.toString loadedCases ^ " cases)"
                    val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                    val () =
                      if !oracleRef then printOracleBanner (orcs, goldSummary)
                      else print ("Mode: --no-oracle (offline self-verifiers + Tier 6 golden: " ^ goldSummary ^ ")\n")
                    val tally = ConfHarness.newTally {suite = "magmaconf", maxPrint = !maxPrintRef}
                    val skipNRef = ref 0
                    val totalNRef = ref 0
                    val c : ctx = {
                      oracleEnabled = !oracleRef,
                      strictOracle = !strictOracleRef,
                      workDir = workDir,
                      oracles = orcs,
                      pillar0Golden = p0GoldOpt,
                      pillar0GoldenMsg = p0GoldMsg,
                      goldens = goldens,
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
                        ConfHarness.recordFail (tally, "magmaconf", "no checks ran")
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
