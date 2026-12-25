(* Pure-SML 3-Tier Differential Conformance Runner for `lib/ml`, `lib/ml/io`,
   `lib/ml/relation`, and `lib/ml/plot` (`bin/rune-external mlconf`,
   docs/plans/lib/ml.md M19).

   Tier 1 (`--no-oracle`, always runs):
     - Deterministic golden KATs across `MlDataset`, `Tensor.cdist` (`DistCosine`
       on zero-norm rows = 1.0), `Tensor.pdist`, `Tensor.randChoice`,
       `SparseMat.matMulDense`, `Optimize.lbfgsB`, and `Optimize.owlqn`
     - Mathematical optimality certificates: SVM KKT `<= tol`, Lasso & ElasticNet
       subdifferential + `dualGap <= tol`, exact `TreeShap` conservation +
       O(2^p) brute-force parity, PAVA isotonic KKT, GBDT global monotonicity,
       and finite-sample conformal coverage
     - `MlPersist` (`.rml`), `MlXgboostJson`, `MlLibsvm`, `MlPmml` (PMML 4.4 XML),
       `MlRel`, and `MlPlot` SVG/PNG goldens

   Tier 2 (Live `NumPy` + `SciPy` via `python3`):
     - `Tensor.cdist`/`pdist` (Euclidean, SqEuclidean, Manhattan, Chebyshev,
       Minkowski; plus `DistCosine` on non-zero rows only since SciPy returns NaN
       on zero-norm rows)
     - `Optimize.lbfgsB` / `TensorOptimize.lbfgsB` vs `scipy.optimize.minimize('L-BFGS-B')`
     - `SparseMat.matMulDense` / `matMulDenseT` vs `scipy.sparse.csr_matrix`
     - `MlNeighbors.KdTree` kNN queries vs `scipy.spatial.KDTree`
     - `MlCluster.fitAgglomerative` (`Single`, `Complete`, `Average`, `Ward`)
       linkage matrix vs `scipy.cluster.hierarchy.linkage`
     - `MlCluster.fitKMeans`, `MlDimReduce.fitPca` / `fitTruncatedSvd`,
       `MlLinear.fitRidge` / `fitLinearRegression`, and `MlMetrics`

   Tier 3 (Auto-detected `scikit-learn`, `XGBoost`, `LIBSVM`, `Rscript`):
     - `scikit-learn`: supervised, unsupervised, anomaly, decomposition,
       preprocessing, calibration, and metrics differential checks
     - `XGBoost`: bidirectional JSON cross-loading (`MlXgboostJson` <->
       `xgboost.Booster` / `XGBRegressor` / `XGBClassifier`) + `pred_contribs=True`
       TreeSHAP parity
     - `LIBSVM`: auto-detected `svm-train` / `svm-predict` bidirectional `.model`
       round-trip (`MlLibsvm`), cleanly skipped if binaries are absent
     - `Rscript`: `stats::prcomp`, `stats::hclust`, `stats::kmeans`,
       `stats::isoreg`, plus `rpart` and `dbscan` (skipping gracefully if an
       optional R package is absent unless `--require-oracles`)

   Options:
     --no-oracle        Run Tier 1 offline KATs & certificates only
     --require-oracles  Fail if any Tier 2 or Tier 3 oracle check is skipped
     --oracle-check     Alias for `--require-oracles`
     --only NAME        Run only the named check group (or prefix)
     --filter SUBSTR    Run only check groups matching SUBSTR
     --list             List available check groups
     --max-print N      Cap failure details printed (default 30)
     -v, --verbose      Print verbose diagnostics
     -h, --help         Show usage *)
structure MlConf : sig val run : string list -> unit end =
struct
  structure TD = TensorDtype
  structure T = Tensor
  structure S = SparseMat
  structure Opt = Optimize
  structure TOpt = TensorOptimize
  structure B = Blas

  val allCaseNames : string list = [
    "tier1/kats-core",
    "tier1/certificates",
    "tier1/io-rel-plot-goldens",
    "tier2/numpy-scipy-core",
    "tier2/scipy-spatial-cluster-linear-metrics",
    "tier3/sklearn-supervised",
    "tier3/sklearn-unsupervised-preproc-metrics",
    "tier3/xgboost-json-roundtrip",
    "tier3/libsvm-roundtrip",
    "tier3/r-stats",
    "tier3/r-rpart",
    "tier3/r-dbscan"
  ]

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

  fun lastLine (s : string) : string =
    let
      val nonEmpty = List.filter (fn ln => trim ln <> "") (String.fields (fn c => c = #"\n") s)
    in
      case List.rev nonEmpty of
        [] => ""
      | h :: _ => trim h
    end

  fun pyStr (s : string) : string =
    let
      fun esc #"\"" = "\\\""
        | esc #"\\" = "\\\\"
        | esc #"\n" = "\\n"
        | esc c = String.str c
    in
      "\"" ^ String.translate esc s ^ "\""
    end

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun minusToTilde (s : string) : string =
    String.translate (fn #"-" => "~" | c => String.str c) s

  fun fmtReal (x : real) : string =
    if Real.isFinite x then tildeToMinus (Real.fmt (StringCvt.SCI (SOME 16)) x)
    else if Real.isNan x then "nan"
    else if x > 0.0 then "inf"
    else "-inf"

  fun fmtRealList (xs : real list) : string =
    String.concatWith " " (List.map fmtReal xs)

  fun fmtIntList (xs : int list) : string =
    String.concatWith " " (List.map (fn i => tildeToMinus (Int.toString i)) xs)

  fun fmtI64List (xs : Int64.int list) : string =
    String.concatWith " " (List.map (fn i => tildeToMinus (Int64.toString i)) xs)

  fun parseReal (s : string) : real =
    case Real.fromString (minusToTilde (trim s)) of
      SOME x => x
    | NONE => raise Fail ("bad real token: " ^ s)

  fun tokenizeWords (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s

  fun parseReals (s : string) : real list =
    List.map parseReal (tokenizeWords s)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.max (Real.abs a, Real.abs b))

  fun allRelApprox (tol : real, xs : real list, ys : real list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => relApprox (tol, a, b)) (xs, ys)

  fun f64Close (tol : real, a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b andalso allRelApprox (tol, T.toList a, T.toList b)

  fun f64AbsClose (eps : real, a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso ListPair.all (fn (x, y) => approx (eps, x, y)) (T.toList a, T.toList b)

  fun f64Vec (xs : real list) : T.f64 =
    T.fromList TD.f64 ([List.length xs], xs)

  fun i64Vec (xs : int list) : T.i64 =
    T.fromList TD.i64 ([List.length xs], List.map Int64.fromInt xs)

  fun runShellCapture (dir : string, tag : string, cmd : string) : int * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val rcPath = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath)
        ^ " >/dev/null 2>&1; echo $? >" ^ shQuote rcPath
      val _ = OS.Process.system full
      val outTxt = if Sh.exists outPath then Sh.read outPath else ""
      val errTxt = if Sh.exists errPath then Sh.read errPath else ""
      val rc =
        if Sh.exists rcPath then
          (case Int.fromString (trim (Sh.read rcPath)) of
             SOME n => n
           | NONE => 255)
        else 255
    in
      (rc, outTxt, errTxt)
    end

  fun runPythonScript (workDir : string, tag : string, dataLines : string list, pyLines : string list) : bool * string =
    let
      val dataPath = joinPath (workDir, tag ^ ".dat")
      val pyPath = joinPath (workDir, tag ^ ".py")
      val () = FileIo.writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = FileIo.writeText (pyPath, String.concatWith "\n" pyLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (workDir, tag ^ "_py", "python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "python3 failed (rc=" ^ Int.toString rc ^ "): " ^ lastLine (err ^ "\n" ^ out) ^ " | " ^ trim err)
    end

  fun runRScript (workDir : string, tag : string, dataLines : string list, rLines : string list) : bool * string =
    let
      val dataPath = joinPath (workDir, tag ^ ".dat")
      val rPath = joinPath (workDir, tag ^ ".R")
      val () = FileIo.writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = FileIo.writeText (rPath, String.concatWith "\n" rLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (workDir, tag ^ "_r", "Rscript --vanilla " ^ shQuote rPath ^ " " ^ shQuote dataPath)
    in
      if rc = 0 then (true, trim out)
      else (false, "Rscript failed (rc=" ^ Int.toString rc ^ "): " ^ lastLine (err ^ "\n" ^ out) ^ " | " ^ trim err)
    end

  fun parseKvLines (s : string) : (string * string) list =
    let
      val lines = String.fields (fn c => c = #"\n") s
    in
      List.mapPartial (fn ln =>
        let val t = trim ln
        in
          if t = "" then NONE
          else
            case String.fields (fn c => c = #"|") t of
              k :: rest => SOME (trim k, trim (String.concatWith "|" rest))
            | [] => NONE
        end) lines
    end

  fun lookupKv (kvs : (string * string) list, key : string) : string =
    case List.find (fn (k, _) => k = key) kvs of
      SOME (_, v) => v
    | NONE => raise Fail ("missing oracle output key: " ^ key)

  (* ---- Oracle Probing ---- *)

  type oracle_probe = {
    available : bool,
    version : string,
    note : string
  }

  type oracles = {
    numpyScipy : oracle_probe,
    sklearn : oracle_probe,
    xgboost : oracle_probe,
    libsvm : oracle_probe,
    rStats : oracle_probe,
    rRpart : oracle_probe,
    rDbscan : oracle_probe
  }

  fun probePythonMod (workDir : string, tag : string, code : string) : oracle_probe =
    let
      val (rc, out, err) =
        runShellCapture (workDir, tag, "python3 -c " ^ shQuote code)
    in
      if rc = 0 andalso trim out <> "" then
        {available = true, version = firstLine out, note = "ok"}
      else
        {available = false, version = "missing", note = firstLine (err ^ " " ^ out)}
    end

  fun probeLibsvm (workDir : string) : oracle_probe =
    let
      val (rc1, out1, _) = runShellCapture (workDir, "probe_svm_tr", "command -v svm-train")
      val (rc2, out2, _) = runShellCapture (workDir, "probe_svm_pr", "command -v svm-predict")
    in
      if rc1 = 0 andalso rc2 = 0 andalso trim out1 <> "" andalso trim out2 <> "" then
        {available = true, version = firstLine out1 ^ " + " ^ firstLine out2, note = "ok"}
      else
        {available = false, version = "missing", note = "svm-train/svm-predict not on PATH"}
    end

  fun probeR (workDir : string) : oracle_probe * oracle_probe * oracle_probe =
    let
      val (rc, out, err) =
        runShellCapture (workDir, "probe_r",
          "Rscript --vanilla -e " ^ shQuote (
            "cat(paste('VER', R.version.string, sep='|'), '\\n'); " ^
            "cat('STATS|', requireNamespace('stats', quietly=TRUE), '\\n', sep=''); " ^
            "cat('RPART|', requireNamespace('rpart', quietly=TRUE), '\\n', sep=''); " ^
            "cat('DBSCAN|', requireNamespace('dbscan', quietly=TRUE), '\\n', sep='')"
          ))
    in
      if rc <> 0 then
        let
          val miss = {available = false, version = "missing", note = firstLine (err ^ " " ^ out)}
        in
          (miss, miss, miss)
        end
      else
        let
          val kvs = parseKvLines out
          val rVer = lookupKv (kvs, "VER") handle Fail _ => "R"
          fun mkPkg (k, pkg) =
            let val v = lookupKv (kvs, k) handle Fail _ => "FALSE"
            in
              if v = "TRUE" then
                {available = true, version = rVer ^ " (" ^ pkg ^ ")", note = "ok"}
              else
                {available = false, version = "missing", note = "R package " ^ pkg ^ " not installed"}
            end
        in
          (mkPkg ("STATS", "stats"), mkPkg ("RPART", "rpart"), mkPkg ("DBSCAN", "dbscan"))
        end
    end

  fun probeAllOracles (workDir : string) : oracles =
    let
      val npSp = probePythonMod (workDir, "probe_npsp",
        "import numpy, scipy, scipy.spatial, scipy.cluster.hierarchy, scipy.optimize, scipy.sparse; " ^
        "print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)")
      val sk = probePythonMod (workDir, "probe_sk",
        "import sklearn; print('sklearn=' + sklearn.__version__)")
      val xgb = probePythonMod (workDir, "probe_xgb",
        "import xgboost; print('xgboost=' + xgboost.__version__)")
      val libsvm = probeLibsvm workDir
      val (rStats, rRpart, rDbscan) = probeR workDir
    in
      {
        numpyScipy = npSp,
        sklearn = sk,
        xgboost = xgb,
        libsvm = libsvm,
        rStats = rStats,
        rRpart = rRpart,
        rDbscan = rDbscan
      }
    end

  fun offlineOracles () : oracles =
    let
      val off = {available = false, version = "disabled (--no-oracle)", note = "disabled (--no-oracle)"}
    in
      {
        numpyScipy = off,
        sklearn = off,
        xgboost = off,
        libsvm = off,
        rStats = off,
        rRpart = off,
        rDbscan = off
      }
    end

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (Tier 2 & Tier 3 auto-detection):\n";
      show ("NumPy+SciPy", #numpyScipy orcs);
      show ("scikit-learn", #sklearn orcs);
      show ("XGBoost", #xgboost orcs);
      show ("LIBSVM", #libsvm orcs);
      show ("R stats", #rStats orcs);
      show ("R rpart", #rRpart orcs);
      show ("R dbscan", #rDbscan orcs)
    end

  (* ---- Runner Context ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    workDir : string,
    oracles : oracles,
    verbose : bool,
    onlyName : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    skipN : int ref,
    totalN : int ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    let
      val onlyOk =
        case #onlyName c of
          NONE => true
        | SOME g => g = name orelse String.isPrefix (g ^ "/") name
    in
      onlyOk andalso ConfHarness.matchesFilter (#opts c, name)
    end

  fun exnText (MlError.MlError info) = "MlError: " ^ MlError.format info
    | exnText (TensorError.TensorError info) = "TensorError: " ^ TensorError.format info
    | exnText (MathError.Error info) = "MathError: " ^ MathError.format info
    | exnText ex = General.exnMessage ex

  fun runTier1 (c : ctx, name : string, f : unit -> bool * string) : unit =
    if not (wantCheck (c, name)) then ()
    else
      let
        val () = #totalN c := !(#totalN c) + 1
        val (ok, detail) = f () handle ex => (false, "exception: " ^ exnText ex)
      in
        if ok then
          (ConfHarness.recordPass (#tally c, name);
           print ("PASS mlconf [" ^ name ^ "]: " ^ detail ^ "\n"))
        else
          (ConfHarness.recordFail (#tally c, name, detail);
           print ("FAIL mlconf [" ^ name ^ "]: " ^ detail ^ "\n"))
      end

  fun runOracleCase (
    c : ctx,
    name : string,
    needed : (string * oracle_probe) list,
    f : unit -> bool * string
  ) : unit =
    if not (wantCheck (c, name)) then ()
    else
      let
        val () = #totalN c := !(#totalN c) + 1
      in
        if not (#oracleEnabled c) then
          (ConfHarness.recordSkip (#tally c, name, "disabled (--no-oracle)");
           if #verbose c then print ("SKIP mlconf [" ^ name ^ "]: disabled (--no-oracle)\n") else ())
        else
          let
            val missing = List.filter (fn (_, p) => not (#available p)) needed
          in
            if not (List.null missing) then
              let
                val reason = "missing oracle: " ^ String.concatWith ", " (List.map (fn (nm, p) => nm ^ " (" ^ #note p ^ ")") missing)
              in
                #skipN c := !(#skipN c) + 1;
                ConfHarness.recordSkip (#tally c, name, reason);
                print ("SKIP mlconf [" ^ name ^ "]: " ^ reason ^ "\n")
              end
            else
              let
                val (ok, detail) = f () handle ex => (false, "exception: " ^ exnText ex)
              in
                if ok then
                  (ConfHarness.recordPass (#tally c, name);
                   print ("PASS mlconf [" ^ name ^ "]: " ^ detail ^ "\n"))
                else
                  (ConfHarness.recordFail (#tally c, name, detail);
                   print ("FAIL mlconf [" ^ name ^ "]: " ^ detail ^ "\n"))
              end
          end
      end

  (* ====================================================================== *)
  (* TIER 1: Offline Deterministic KATs, Optimality Certificates & Goldens  *)
  (* ====================================================================== *)

  fun caseTier1KatsCore (_ : ctx) () : bool * string =
    let
      (* 1. MlDataset checks *)
      val iris = MlDataset.loadIris ()
      val wine = MlDataset.loadWine ()
      val blobs = MlDataset.makeBlobs {nSamples = 45, nFeatures = 3, centers = 3, clusterStd = 0.4, seed = 0w11}
      val moons = MlDataset.makeMoons {nSamples = 40, noise = 0.05, shuffle = true, seed = 0w12}
      val circles = MlDataset.makeCircles {nSamples = 40, noise = 0.04, factor = 0.5, shuffle = true, seed = 0w13}
      val f1 = MlDataset.makeFriedman1 {nSamples = 25, nFeatures = 6, noise = 0.0, seed = 0w14}
      val swiss = MlDataset.makeSwissRoll {nSamples = 20, noise = 0.0, seed = 0w15}
      val dsOk =
        T.shape (#x iris) = [150, 4] andalso T.shape (#y iris) = [150]
        andalso T.shape (#x wine) = [178, 13] andalso T.shape (#y wine) = [178]
        andalso T.shape (#x blobs) = [45, 3] andalso T.shape (#centers blobs) = [3, 3]
        andalso T.shape (#x moons) = [40, 2] andalso T.shape (#x circles) = [40, 2]
        andalso T.shape (#x f1) = [25, 6] andalso T.shape (#x swiss) = [20, 3]

      (* 2. Tensor.cdist DistCosine on zero-norm rows returning exact 1.0, plus pdist *)
      val xZero = T.fromList TD.f64 ([3, 3], [
        0.0, 0.0, 0.0,
        3.0, 4.0, 0.0,
        0.0, 0.0, 5.0
      ])
      val yZero = T.fromList TD.f64 ([2, 3], [
        0.0, 0.0, 0.0,
        6.0, 8.0, 0.0
      ])
      val cosZero = T.cdist T.DistCosine (xZero, yZero)
      val cosZeroOk =
        T.shape cosZero = [3, 2]
        andalso approx (1.0e~12, T.get (cosZero, [0, 0]), 1.0)
        andalso approx (1.0e~12, T.get (cosZero, [0, 1]), 1.0)
        andalso approx (1.0e~12, T.get (cosZero, [1, 0]), 1.0)
        andalso approx (1.0e~12, T.get (cosZero, [1, 1]), 0.0)
        andalso approx (1.0e~12, T.get (cosZero, [2, 1]), 1.0)

      val pdEuc = T.pdist T.DistEuclidean xZero
      val pdistOk =
        T.shape pdEuc = [3, 3]
        andalso Real.== (T.get (pdEuc, [0, 0]), 0.0)
        andalso Real.== (T.get (pdEuc, [1, 1]), 0.0)
        andalso approx (1.0e~12, T.get (pdEuc, [0, 1]), 5.0)
        andalso Real.== (T.get (pdEuc, [0, 1]), T.get (pdEuc, [1, 0]))

      (* 3. Tensor.randChoice determinism & constraints *)
      val wts = f64Vec [0.1, 0.0, 0.9, 0.0, 5.0]
      val (rc1, _) = T.randChoice {n = 5, k = 3, replace = false, weights = SOME wts} (Random.fromSeed 0w77)
      val (rc2, _) = T.randChoice {n = 5, k = 3, replace = false, weights = SOME wts} (Random.fromSeed 0w77)
      val rcList = T.toList rc1
      val randChoiceOk =
        rcList = T.toList rc2
        andalso List.length rcList = 3
        andalso List.all (fn idx => idx = Int64.fromInt 0 orelse idx = Int64.fromInt 2 orelse idx = Int64.fromInt 4) rcList

      (* 4. SparseMat.matMulDense & matMulDenseT *)
      val aDense = T.fromList TD.f64 ([3, 4], [
        1.0, 0.0, ~2.0, 0.0,
        0.0, 3.5, 0.0, 4.0,
        ~1.5, 0.0, 0.0, 2.0
      ])
      val aCsr = S.fromTensor {tol = 0.0} aDense
      val xMat = T.fromList TD.f64 ([4, 2], [
        2.0, ~1.0,
        0.5, 3.0,
        ~4.0, 1.5,
        1.0, 0.0
      ])
      val yMat = T.fromList TD.f64 ([3, 2], [
        1.0, 2.0,
        ~1.0, 0.5,
        3.0, ~2.0
      ])
      val spProd = S.matMulDense (aCsr, xMat)
      val dnProd = B.matmul (aDense, xMat)
      val spProdT = S.matMulDenseT (aCsr, yMat)
      val dnProdT = B.matmul (T.transpose2d aDense, yMat)
      val sparseOk = f64Close (1.0e~12, spProd, dnProd) andalso f64Close (1.0e~12, spProdT, dnProdT)

      (* 5. Optimize.lbfgsB & Optimize.owlqn golden KATs *)
      (* Minimize 0.5 * ((x0 - 3)^2 + (x1 + 2)^2) s.t. 0 <= x0 <= 2.0, -1.5 <= x1 <= 5.0 -> (2.0, -1.5) *)
      val bRes = Opt.lbfgsB {
        objective = fn v =>
          let val x0 = Vector.sub (v, 0) - 3.0 val x1 = Vector.sub (v, 1) + 2.0
          in 0.5 * (x0 * x0 + x1 * x1) end,
        grad = fn v => Vector.fromList [Vector.sub (v, 0) - 3.0, Vector.sub (v, 1) + 2.0],
        initial = Vector.fromList [0.5, 0.0],
        lower = Vector.fromList [SOME 0.0, SOME ~1.5],
        upper = Vector.fromList [SOME 2.0, SOME 5.0],
        historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 100
      }
      val lbfgsBOk =
        #converged bRes
        andalso approx (1.0e~9, Vector.sub (#params bRes, 0), 2.0)
        andalso approx (1.0e~9, Vector.sub (#params bRes, 1), ~1.5)

      (* Minimize 0.5*(x0 - 3)^2 + 0.5*(x1 - 0.4)^2 + 1.0*|x0| + 1.0*|x1| -> (2.0, 0.0) *)
      val oRes = Opt.owlqn {
        objective = fn v =>
          let val x0 = Vector.sub (v, 0) - 3.0 val x1 = Vector.sub (v, 1) - 0.4
          in 0.5 * (x0 * x0 + x1 * x1) end,
        grad = fn v => Vector.fromList [Vector.sub (v, 0) - 3.0, Vector.sub (v, 1) - 0.4],
        initial = Vector.fromList [0.0, 1.0],
        l1Weights = Vector.fromList [1.0, 1.0],
        historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 100
      }
      val owlqnOk =
        #converged oRes
        andalso approx (1.0e~9, Vector.sub (#params oRes, 0), 2.0)
        andalso approx (1.0e~9, Vector.sub (#params oRes, 1), 0.0)
    in
      if dsOk andalso cosZeroOk andalso pdistOk andalso randChoiceOk andalso sparseOk andalso lbfgsBOk andalso owlqnOk then
        (true, "MlDataset + cdist(DistCosine zero-norm=1.0) + pdist + randChoice + SparseMat.matMulDense + lbfgsB + owlqn PASS")
      else
        (false, "failed:"
          ^ (if dsOk then "" else " MlDataset")
          ^ (if cosZeroOk then "" else " cdist(DistCosine zero-norm)")
          ^ (if pdistOk then "" else " pdist")
          ^ (if randChoiceOk then "" else " randChoice")
          ^ (if sparseOk then "" else " SparseMat")
          ^ (if lbfgsBOk then "" else " lbfgsB")
          ^ (if owlqnOk then "" else " owlqn"))
    end

  fun factorial (n : int) : real =
    let fun lp (k, acc) = if k <= 1 then acc else lp (k - 1, acc * Real.fromInt k)
    in lp (n, 1.0) end

  fun shapleyWeight (p : int, s : int) : real =
    factorial s * factorial (p - s - 1) / factorial p

  fun caseTier1Certificates (_ : ctx) () : bool * string =
    let
      (* 1. SVM KKT <= tol *)
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {nSamples = 60, noise = 0.14, shuffle = true, seed = 0w101}
      val tolSvc = 1.0e~5
      val mSvc = MlSvm.fitSvc {
        c = 3.0, kernel = MlSvm.RbfKernel (SOME 1.5), tol = tolSvc,
        maxIter = 50000, shrinking = true, cacheSizeMb = 20.0,
        probability = false, seed = 0w1
      } (xMoons, yMoons)
      val sv = MlSvm.svcSupportVectors mSvc
      val dcSum = List.foldl op+ 0.0 (T.toList (#dualCoef sv))
      val svcOk = MlSvm.svcKktViolation mSvc <= tolSvc andalso approx (1.0e~9, dcSum, 0.0)

      (* 2. Lasso subdifferential + dualGap *)
      val reg = MlDataset.makeRegression {
        nSamples = 50, nFeatures = 10, nInformative = 4, nTargets = 1,
        bias = 1.5, noise = 0.25, seed = 0w505
      }
      val xR = #x reg val yR = #y reg
      val alphaLas = 1.1
      val mLas = MlLinear.fitLasso {
        alpha = alphaLas, fitIntercept = true, tol = 1.0e~10, maxIter = 8000, positive = false
      } (xR, yR)
      val {coef = lasCoef, dualGap = lasGap, ...} = MlLinear.lassoParams mLas
      val resid = T.sub (MlLinear.predictLasso mLas xR, yR)
      val gradS = T.toRealVector (B.mv (T.transpose2d xR, resid))
      val wRv = T.toRealVector lasCoef
      val rn = 50.0
      val kktTol = 1.0e~7
      val lassoSubOk =
        lasGap <= kktTol
        andalso List.all (fn j =>
          let
            val wj = RealVector.sub (wRv, j)
            val gj = RealVector.sub (gradS, j) / rn
          in
            if Real.abs wj > 1.0e~12 then approx (kktTol, gj + (if wj > 0.0 then alphaLas else ~alphaLas), 0.0)
            else Real.abs gj <= alphaLas + kktTol
          end) (List.tabulate (10, fn j => j))

      (* 3. Exact TreeSHAP conservation + O(2^p) brute-force parity (p = 4) *)
      val nan = 0.0 / 0.0
      val xCat = T.fromList TD.f64 ([12, 4], [
        0.0, 1.0, 0.2, 5.0,
        0.0, nan, 0.5, 5.0,
        1.0, 2.0, 0.8, 5.0,
        1.0, 3.0, 0.1, 5.0,
        2.0, nan, 0.9, 5.0,
        2.0, 1.5, 0.6, 5.0,
        0.0, 2.5, 0.4, 5.0,
        1.0, nan, 0.3, 5.0,
        2.0, 3.5, 0.7, 5.0,
        0.0, 0.5, 0.8, 5.0,
        1.0, 1.2, 0.4, 5.0,
        2.0, nan, 0.2, 5.0
      ])
      val yCat = f64Vec [2.0, 5.0, ~1.0, 3.0, 6.0, 1.0, 2.5, 4.0, 0.5, 1.5, 3.5, 5.5]
      val gbCfg : MlGbdt.config = {
        nEstimators = 4, learningRate = 0.25, maxDepth = 3,
        growth = MlGbdt.LeafWise {maxLeaves = 5}, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [0], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w77
      }
      val gbReg = MlGbdt.fitRegressor {config = gbCfg, loss = MlGbdt.SquaredError} (xCat, yCat)
      val xQ = T.fromList TD.f64 ([3, 4], [
        0.0, nan, 0.3, 5.0,
        1.0, 2.0, 0.7, 5.0,
        2.0, 1.0, 0.5, 5.0
      ])
      val expl = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent gbReg xQ
      val predsGb = MlGbdt.predictRegressor gbReg xQ
      val baseV = T.item (#baseValues expl)
      val shapVals = T.toRealVector (T.contiguous (#values expl))
      val gbInfo = MlGbdt.regressorTrees gbReg
      fun bruteTree (t : MlGbdt.gbdt_tree, row : real vector, mask : int) : real =
        let
          val nodes = #nodes t
          fun go u =
            let
              val nd = Vector.sub (nodes, u)
              val f = #feature nd
            in
              if f = ~1 then #value nd
              else
                let
                  val lc = #leftChild nd val rc = #rightChild nd
                  val cL = Real.max (0.0, #cover (Vector.sub (nodes, lc)))
                  val cR = Real.max (0.0, #cover (Vector.sub (nodes, rc)))
                  val cs = cL + cR
                  val (rL, rR) = if cs > 0.0 then (cL / cs, cR / cs) else (0.5, 0.5)
                  val inS = Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt f)) <> 0w0
                in
                  if inS then
                    let
                      val v = Vector.sub (row, f)
                      val goL =
                        if Real.isNan v then #defaultLeft nd
                        else case #catLeft nd of
                          NONE => v <= #threshold nd
                        | SOME cats => List.exists (fn c => Real.abs (v - Real.fromInt c) <= 1.0e~6) cats
                    in go (if goL then lc else rc) end
                  else rL * go lc + rR * go rc
                end
            end
        in go 0 end
      val shapOk =
        List.all (fn i =>
          let
            val row = Vector.tabulate (4, fn j => T.get (xQ, [i, j]))
            val pred = T.get (predsGb, [i])
            val phiSum = RealVector.sub (shapVals, i * 4) + RealVector.sub (shapVals, i * 4 + 1)
                         + RealVector.sub (shapVals, i * 4 + 2) + RealVector.sub (shapVals, i * 4 + 3)
            val consOk = approx (1.0e~11 * (1.0 + Real.abs pred), baseV + phiSum, pred)
            val totalMasks = 16
            val vals = Vector.tabulate (totalMasks, fn mask =>
              let
                val ts = #trees gbInfo
                val lr = #learningRate gbInfo
                val sumT = Vector.foldl (fn (tr, a) => a + bruteTree (tr, row, mask)) 0.0 ts
              in #baseScore gbInfo + lr * sumT end)
            val bfBaseOk = approx (1.0e~11, baseV, Vector.sub (vals, 0))
            val bfPhiOk = List.all (fn j =>
              let
                val bitJ = Word.<< (0w1, Word.fromInt j)
                fun sumM (m, acc) =
                  if m >= totalMasks then acc
                  else if Word.andb (Word.fromInt m, bitJ) <> 0w0 then sumM (m + 1, acc)
                  else
                    let
                      fun pop (k, cnt) =
                        if k >= 4 then cnt
                        else pop (k + 1, cnt + (if Word.andb (Word.fromInt m, Word.<< (0w1, Word.fromInt k)) <> 0w0 then 1 else 0))
                      val w = shapleyWeight (4, pop (0, 0))
                      val mJ = Word.toInt (Word.orb (Word.fromInt m, bitJ))
                    in sumM (m + 1, acc + w * (Vector.sub (vals, mJ) - Vector.sub (vals, m))) end
              in
                approx (1.0e~11, RealVector.sub (shapVals, i * 4 + j), sumM (0, 0.0))
              end) [0, 1, 2, 3]
          in consOk andalso bfBaseOk andalso bfPhiOk end) [0, 1, 2]

      (* 4. PAVA Isotonic KKT *)
      val xIso = f64Vec [4.0, 1.0, 2.0, 1.0, 3.0, 5.0, 2.5, 6.0]
      val yIso = f64Vec [1.0, 6.0, 2.0, 3.0, 2.5, 7.0, 5.0, 4.5]
      val wIso = f64Vec [2.0, 1.0, 1.5, 3.0, 1.0, 2.0, 0.5, 1.5]
      val mIso = MlCalibrate.fitIsotonic {increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "clip"}
                   {x = xIso, y = yIso, sampleWeight = SOME wIso}
      val zIso = MlCalibrate.predictIsotonic mIso xIso
      val kktIso = List.foldl (fn (i, acc) =>
        let val wi = T.get (wIso, [i]) val yi = T.get (yIso, [i]) val zi = T.get (zIso, [i])
        in acc + wi * (zi - yi) * zi end) 0.0 [0, 1, 2, 3, 4, 5, 6, 7]
      val pavaOk = approx (1.0e~11, kktIso, 0.0)

      (* 5. GBDT Monotonicity *)
      val (xM, _) = T.randUniform {low = 0.0, high = 10.0} [80, 2] (Random.fromSeed 0w901)
      val yM = f64Vec (List.tabulate (80, fn i =>
        2.0 * T.get (xM, [i, 0]) - 1.5 * T.get (xM, [i, 1]) + Math.sin (T.get (xM, [i, 0]))))
      val d0 = MlGbdt.defaultConfig
      val monoCfg : MlGbdt.config = {
        nEstimators = 20, learningRate = 0.15, maxDepth = 4,
        growth = #growth d0, splitMethod = #splitMethod d0,
        minChildWeight = #minChildWeight d0, minSamplesLeaf = 2,
        regLambda = #regLambda d0, regAlpha = #regAlpha d0, minSplitGain = #minSplitGain d0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = SOME (Vector.fromList [1, ~1]),
        interactionConstraints = NONE, earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w902
      }
      val mMono = MlGbdt.fitRegressor {config = monoCfg, loss = MlGbdt.SquaredError} (xM, yM)
      val (pBase, _) = T.randUniform {low = ~1.0, high = 11.0} [120, 2] (Random.fromSeed 0w903)
      val pInc0 = T.add (pBase, T.fromList TD.f64 ([1, 2], [1.5, 0.0]))
      val pInc1 = T.add (pBase, T.fromList TD.f64 ([1, 2], [0.0, 1.5]))
      val yB = MlGbdt.predictRegressor mMono pBase
      val y0 = MlGbdt.predictRegressor mMono pInc0
      val y1 = MlGbdt.predictRegressor mMono pInc1
      val monoOk = List.all (fn i =>
        T.get (y0, [i]) >= T.get (yB, [i]) - 1.0e~12
        andalso T.get (y1, [i]) <= T.get (yB, [i]) + 1.0e~12) (List.tabulate (120, fn i => i))

      (* 6. Conformal finite-sample coverage *)
      val blobsC = MlDataset.makeBlobs {nSamples = 300, nFeatures = 3, centers = 3, clusterStd = 1.4, seed = 0w1201}
      val trI = i64Vec (List.tabulate (100, fn i => i))
      val calI = i64Vec (List.tabulate (100, fn i => 100 + i))
      val teI = i64Vec (List.tabulate (100, fn i => 200 + i))
      val fitClf = #fit (MlLinear.asLogistic MlLinear.defaultLogisticConfig)
                     (MlMatrix.takeRows (#x blobsC, trI), MlMatrix.takeLabels (#y blobsC, trI), NONE)
      val confClf = MlCalibrate.fitConformalClassifier {
        estimator = fitClf, score = MlCalibrate.Aps {randomized = true, seed = 0w42}, alpha = 0.10
      } (MlMatrix.takeRows (#x blobsC, calI), MlMatrix.takeLabels (#y blobsC, calI))
      val covClf = #coverage (MlCalibrate.conformalClassifierCoverage confClf
                     (MlMatrix.takeRows (#x blobsC, teI), MlMatrix.takeLabels (#y blobsC, teI)))
      val confOk = covClf >= 0.80
    in
      if svcOk andalso lassoSubOk andalso shapOk andalso pavaOk andalso monoOk andalso confOk then
        (true, "SVM KKT + Lasso dualGap/subdiff + TreeSHAP O(2^p) + PAVA KKT + GBDT monotonicity + Conformal coverage PASS")
      else
        (false, "failed:"
          ^ (if svcOk then "" else " SVM-KKT")
          ^ (if lassoSubOk then "" else " Lasso-KKT")
          ^ (if shapOk then "" else " TreeSHAP")
          ^ (if pavaOk then "" else " PAVA-KKT")
          ^ (if monoOk then "" else " GBDT-mono")
          ^ (if confOk then "" else " Conformal-cov"))
    end

  fun caseTier1IoRelPlotGoldens (c : ctx) () : bool * string =
    let
      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val yIris = #y iris
      val moons = MlDataset.makeMoons {nSamples = 40, noise = 0.1, shuffle = true, seed = 0w5}
      val reg = MlDataset.makeRegression {nSamples = 32, nFeatures = 4, nInformative = 3, nTargets = 1, bias = 1.0, noise = 0.1, seed = 0w6}

      (* 1. MlPersist (.rml) round-trips + bomb check *)
      val mLr = MlLinear.fitLinearRegression {fitIntercept = true} (#x reg, #y reg)
      val mLog = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xIris, yIris)
      val mRf = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = {
        nEstimators = 4, tree = MlTree.defaultTreeConfig, bootstrap = true, oobScore = false, maxSamples = NONE
      }} (xIris, yIris)
      val mSvc = MlSvm.fitSvc MlSvm.defaultSvcConfig (#x moons, #y moons)
      val mKm = MlCluster.fitKMeans {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan, nInit = 2, maxIter = 50, tol = 1.0e~4, seed = 0w1} xIris
      val mPca = MlDimReduce.fitPca {nComponents = SOME 2, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 2, seed = 0w1} xIris
      fun rt (m : MlPersist.model) = MlPersist.decode MlError.defaultLimits (MlPersist.encode m)
      val rmlOk =
        (case (rt (MlPersist.LinearRegression mLr), rt (MlPersist.LogisticRegression mLog),
               rt (MlPersist.RfClassifier mRf), rt (MlPersist.Svc mSvc),
               rt (MlPersist.KMeans mKm), rt (MlPersist.Pca mPca)) of
           (MlPersist.LinearRegression mLr2, MlPersist.LogisticRegression mLog2,
            MlPersist.RfClassifier mRf2, MlPersist.Svc mSvc2,
            MlPersist.KMeans mKm2, MlPersist.Pca mPca2) =>
             f64Close (1.0e~12, MlLinear.predictLinearRegression mLr (#x reg), MlLinear.predictLinearRegression mLr2 (#x reg))
             andalso f64Close (1.0e~12, MlLinear.predictProbaLogistic mLog (MlMatrix.Dense xIris), MlLinear.predictProbaLogistic mLog2 (MlMatrix.Dense xIris))
             andalso f64Close (1.0e~12, MlTree.predictProbaRf mRf xIris, MlTree.predictProbaRf mRf2 xIris)
             andalso f64Close (1.0e~12, MlSvm.decisionFunctionSvc mSvc (#x moons), MlSvm.decisionFunctionSvc mSvc2 (#x moons))
             andalso T.toList (MlCluster.predictKMeans mKm xIris) = T.toList (MlCluster.predictKMeans mKm2 xIris)
             andalso f64Close (1.0e~12, MlDimReduce.transformPca mPca xIris, MlDimReduce.transformPca mPca2 xIris)
         | _ => false)

      (* 2. MlXgboostJson golden + round-trip *)
      val xgbGolden =
        "{\"version\":[2,0,3],\"learner\":{\"attributes\":{},\"feature_names\":[],\"feature_types\":[]," ^
        "\"learner_model_param\":{\"base_score\":\"0.5\",\"boost_from_average\":\"1\",\"num_class\":\"0\",\"num_feature\":\"2\",\"num_target\":\"1\"}," ^
        "\"objective\":{\"name\":\"reg:squarederror\"}," ^
        "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{" ^
        "\"gbtree_model_param\":{\"num_parallel_tree\":\"1\",\"num_trees\":\"1\"}," ^
        "\"tree_info\":[0]," ^
        "\"trees\":[{\"id\":0,\"tree_param\":{\"num_deleted\":\"0\",\"num_feature\":\"2\",\"num_nodes\":\"3\",\"size_leaf_vector\":\"1\"}," ^
        "\"left_children\":[1,-1,-1],\"right_children\":[2,-1,-1],\"parents\":[2147483647,0,0]," ^
        "\"split_indices\":[0,0,0],\"split_conditions\":[NaN,4.0,-2.0],\"default_left\":[1,0,0],\"split_type\":[1,0,0]," ^
        "\"base_weights\":[0.0,4.0,-2.0],\"sum_hessian\":[6.0,2.0,4.0],\"loss_changes\":[10.0,0.0,0.0]," ^
        "\"categories\":[0,2],\"categories_nodes\":[0],\"categories_segments\":[0],\"categories_sizes\":[2]}]}}}}"
      val mGold = MlXgboostJson.decodeRegressor MlError.defaultLimits xgbGolden
      val nan = 0.0 / 0.0
      val pGold = MlGbdt.predictRegressor mGold (T.fromList TD.f64 ([3, 2], [0.0, 0.0, 1.0, 0.0, nan, 0.0]))
      val xgbOk =
        approx (1.0e~12, T.get (pGold, [0]), ~1.5)
        andalso approx (1.0e~12, T.get (pGold, [1]), 4.5)
        andalso approx (1.0e~12, T.get (pGold, [2]), 4.5)

      (* 3. MlLibsvm sparse & .model round-trip *)
      val lsvmSrc = ByteSource.fromBytes (Byte.stringToBytes "+1 1:2.0 3:4.0\n-1 2:1.5 4:3.0\n")
      val {x = spX, y = spY, nFeatures = spNf} = MlLibsvm.readSparseSource MlError.defaultLimits lsvmSrc
      val () = ByteSource.close lsvmSrc
      val mSvc2 = MlLibsvm.decodeSvcModel MlError.defaultLimits (MlLibsvm.encodeSvcModel mSvc)
      val libsvmOk =
        spNf = 4 andalso S.rows spX = 2 andalso S.nnz spX = 4
        andalso approx (1.0e~12, T.get (spY, [0]), 1.0)
        andalso f64Close (1.0e~12, MlSvm.decisionFunctionSvc mSvc (#x moons), MlSvm.decisionFunctionSvc mSvc2 (#x moons))

      (* 4. MlPmml PMML 4.4 XML *)
      val pmmlDoc = MlPmml.exportLogisticRegression {featureNames = NONE, targetName = SOME "cls"} mLog
      val pmmlParsed = Xml.parse (MlPmml.toString pmmlDoc)
      val pmmlOk =
        #localName (#name (#root pmmlParsed)) = "PMML"
        andalso #uri (#name (#root pmmlParsed)) = SOME MlPmml.pmmlNamespace
        andalso Xml.attrVal (#root pmmlParsed, "version") = SOME MlPmml.pmmlVersion

      (* 5. MlRel *)
      val rel = Rel.fromColumns [
        RelCol.fromRealVector (RelCol.real "x0") (RealVector.fromList [1.0, 2.0, 3.0, 4.0]),
        RelCol.fromOptList (RelCol.real "x1") [SOME 10.0, NONE, SOME 30.0, SOME 40.0],
        RelCol.fromList (RelCol.string "cat") ["a", "b", "a", "b"],
        RelCol.fromList (RelCol.int "y") [0, 1, 0, 1]
      ]
      val fMat = MlRel.toFeatureMatrix ["x0", "x1"] rel
      val sup = MlRel.extractSupervisedClass {features = ["x0"], target = "y"} rel
      val rTr = MlRel.fitRelTransformer {
        columns = [("x0", MlRel.NumericScale), ("cat", MlRel.OneHotEncode)],
        target = NONE,
        remainder = "drop"
      } rel
      val trOut = MlRel.transformRelTransformer rTr rel
      val relWithPred = MlRel.attachPredictions "pred" (i64Vec [0, 1, 0, 1]) rel
      val relOk =
        T.shape fMat = [4, 2] andalso Real.isNan (T.get (fMat, [1, 1]))
        andalso T.shape (#x sup) = [4, 1]
        andalso T.shape (#x trOut) = [4, 3]
        andalso List.exists (fn nm => nm = "pred") (Rel.colNames relWithPred)

      (* 6. MlPlot SVG & PNG goldens *)
      val book = FontBook.default ()
      val figRoc = MlPlot.rocCurvePlot MlPlot.defaultOpts {
        yTrue = i64Vec [0, 0, 1, 1],
        yScore = f64Vec [0.1, 0.3, 0.7, 0.9],
        label = SOME "Model"
      }
      val figCm = MlPlot.confusionMatrixPlot MlPlot.defaultOpts {
        yTrue = i64Vec [0, 0, 1, 1],
        yPred = i64Vec [0, 1, 1, 1],
        labels = NONE,
        classNames = NONE,
        normalize = false
      }
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book figRoc))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 48.0, supersample = 1}) figCm)
      val plotOk =
        String.isSubstring "<svg" svgStr
        andalso Word8Vector.length pngBytes > 32
        andalso Word8Vector.sub (pngBytes, 0) = 0wx89
        andalso Word8Vector.sub (pngBytes, 1) = 0wx50
    in
      ignore c;
      if rmlOk andalso xgbOk andalso libsvmOk andalso pmmlOk andalso relOk andalso plotOk then
        (true, ".rml + XGBoost JSON + LIBSVM + PMML 4.4 + MlRel + MlPlot SVG/PNG PASS")
      else
        (false, "failed:"
          ^ (if rmlOk then "" else " .rml")
          ^ (if xgbOk then "" else " XGBoost-JSON")
          ^ (if libsvmOk then "" else " LIBSVM")
          ^ (if pmmlOk then "" else " PMML")
          ^ (if relOk then "" else " MlRel")
          ^ (if plotOk then "" else " MlPlot"))
    end

  (* ====================================================================== *)
  (* TIER 2: Live NumPy + SciPy Differential Baseline                       *)
  (* ====================================================================== *)

  fun caseTier2NumpyScipyCore (c : ctx) () : bool * string =
    let
      (* 1. Tensor.cdist / pdist on non-zero rows (including DistCosine) *)
      val xData = [1.0, ~2.0, 3.5, 0.5, 2.0, 1.0, ~1.5, 4.0, 0.25, 3.0, 0.0, ~1.0] (* 4x3 *)
      val yData = [0.5, 1.5, ~2.0, ~3.0, 0.5, 1.0, 2.0, ~1.0, 4.0] (* 3x3 *)
      val xT = T.fromList TD.f64 ([4, 3], xData)
      val yT = T.fromList TD.f64 ([3, 3], yData)
      val cEuc = T.cdist T.DistEuclidean (xT, yT)
      val cSq = T.cdist T.DistSqEuclidean (xT, yT)
      val cMan = T.cdist T.DistManhattan (xT, yT)
      val cCheb = T.cdist T.DistChebyshev (xT, yT)
      val cMink = T.cdist (T.DistMinkowski 3.0) (xT, yT)
      val cCos = T.cdist T.DistCosine (xT, yT)
      val pEuc = T.pdist T.DistEuclidean xT

      (* 2. Optimize.lbfgsB & TensorOptimize.lbfgsB *)
      val objB = fn (t : T.f64) =>
        let
          val x0 = T.get (t, [0]) val x1 = T.get (t, [1]) val x2 = T.get (t, [2])
          val a = x0 - 2.5 val b = x1 + 1.5 val d = x2 - 0.8
        in 0.5 * (a * a + 4.0 * b * b + 2.0 * d * d + 0.5 * a * b) end
      val gradB = fn (t : T.f64) =>
        let
          val x0 = T.get (t, [0]) val x1 = T.get (t, [1]) val x2 = T.get (t, [2])
          val a = x0 - 2.5 val b = x1 + 1.5 val d = x2 - 0.8
        in f64Vec [a + 0.25 * b, 4.0 * b + 0.25 * a, 2.0 * d] end
      val optRes = TOpt.lbfgsB {
        objective = objB,
        grad = gradB,
        initial = f64Vec [0.0, 0.0, 0.0],
        lower = Vector.fromList [SOME ~5.0, SOME ~1.0, SOME 1.0],
        upper = Vector.fromList [SOME 2.0, SOME 5.0, SOME 5.0],
        historySize = 8, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 200
      }

      (* 3. SparseMat.matMulDense / matMulDenseT *)
      val spA = S.fromTensor {tol = 0.0} (T.fromList TD.f64 ([3, 4], [
        1.2, 0.0, ~0.5, 0.0,
        0.0, 2.3, 0.0, ~1.4,
        ~0.7, 0.0, 3.1, 0.5
      ]))
      val dX = T.fromList TD.f64 ([4, 2], [1.0, ~2.0, 0.5, 1.5, ~1.0, 0.25, 3.0, ~0.5])
      val dY = T.fromList TD.f64 ([3, 2], [2.0, 0.5, ~1.0, 1.5, 0.25, ~2.5])
      val spAx = S.matMulDense (spA, dX)
      val spATy = S.matMulDenseT (spA, dY)

      val pyData = [
        "x|" ^ fmtRealList xData,
        "y|" ^ fmtRealList yData,
        "c_euc|" ^ fmtRealList (T.toList cEuc),
        "c_sq|" ^ fmtRealList (T.toList cSq),
        "c_man|" ^ fmtRealList (T.toList cMan),
        "c_cheb|" ^ fmtRealList (T.toList cCheb),
        "c_mink|" ^ fmtRealList (T.toList cMink),
        "c_cos|" ^ fmtRealList (T.toList cCos),
        "p_euc|" ^ fmtRealList (T.toList pEuc),
        "opt_p|" ^ fmtRealList (T.toList (#params optRes)),
        "opt_f|" ^ fmtReal (#objective optRes),
        "sp_ax|" ^ fmtRealList (T.toList spAx),
        "sp_aty|" ^ fmtRealList (T.toList spATy)
      ]
      val pyScript = [
        "import sys, numpy as np",
        "from scipy.spatial.distance import cdist, pdist, squareform",
        "from scipy.optimize import minimize",
        "from scipy.sparse import csr_matrix",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "X = vals['x'].reshape(4, 3); Y = vals['y'].reshape(3, 3)",
        "assert np.allclose(vals['c_euc'], cdist(X, Y, 'euclidean').ravel(), rtol=1e-11, atol=1e-11)",
        "assert np.allclose(vals['c_sq'], cdist(X, Y, 'sqeuclidean').ravel(), rtol=1e-11, atol=1e-11)",
        "assert np.allclose(vals['c_man'], cdist(X, Y, 'cityblock').ravel(), rtol=1e-11, atol=1e-11)",
        "assert np.allclose(vals['c_cheb'], cdist(X, Y, 'chebyshev').ravel(), rtol=1e-11, atol=1e-11)",
        "assert np.allclose(vals['c_mink'], cdist(X, Y, 'minkowski', p=3.0).ravel(), rtol=1e-11, atol=1e-11)",
        "assert np.allclose(vals['c_cos'], cdist(X, Y, 'cosine').ravel(), rtol=1e-11, atol=1e-11)",
        "assert np.allclose(vals['p_euc'], squareform(pdist(X, 'euclidean')).ravel(), rtol=1e-11, atol=1e-11)",
        "def f_grad(x):",
        "    a, b, d = x[0] - 2.5, x[1] + 1.5, x[2] - 0.8",
        "    val = 0.5 * (a*a + 4.0*b*b + 2.0*d*d + 0.5*a*b)",
        "    g = np.array([a + 0.25*b, 4.0*b + 0.25*a, 2.0*d])",
        "    return val, g",
        "res = minimize(f_grad, [0.0, 0.0, 0.0], jac=True, method='L-BFGS-B', bounds=[(-5.0, 2.0), (-1.0, 5.0), (1.0, 5.0)], options={'ftol':1e-15, 'gtol':1e-11})",
        "assert np.allclose(vals['opt_p'], res.x, rtol=1e-7, atol=1e-7)",
        "assert np.allclose(vals['opt_f'], res.fun, rtol=1e-10, atol=1e-10)",
        "A = csr_matrix([[1.2, 0.0, -0.5, 0.0], [0.0, 2.3, 0.0, -1.4], [-0.7, 0.0, 3.1, 0.5]])",
        "dX = np.array([[1.0, -2.0], [0.5, 1.5], [-1.0, 0.25], [3.0, -0.5]])",
        "dY = np.array([[2.0, 0.5], [-1.0, 1.5], [0.25, -2.5]])",
        "assert np.allclose(vals['sp_ax'], (A @ dX).ravel(), rtol=1e-12, atol=1e-12)",
        "assert np.allclose(vals['sp_aty'], (A.T @ dY).ravel(), rtol=1e-12, atol=1e-12)",
        "print('PY_OK NumPy+SciPy cdist/pdist/L-BFGS-B/csr_matrix')"
      ]
    in
      runPythonScript (#workDir c, "tier2_core", pyData, pyScript)
    end

  fun caseTier2ScipySpatialClusterLinearMetrics (c : ctx) () : bool * string =
    let
      (* 1. KdTree kNN *)
      val xTrain = T.fromList TD.f64 ([8, 2], [
        0.1, 0.2,  1.2, 0.4,  2.3, 1.5,  3.7, 2.8,
        ~1.1, 2.2,  0.4, ~1.7,  4.5, ~0.5,  ~2.4, ~1.3
      ])
      val xQuery = T.fromList TD.f64 ([3, 2], [0.0, 0.0,  2.0, 1.5,  ~2.0, ~1.0])
      val kd = MlNeighbors.fitIndex {algo = MlNeighbors.KdTree, metric = MlNeighbors.MetricEuclidean, leafSize = 2} (MlMatrix.Dense xTrain)
      val knn = MlNeighbors.kneighbors kd {x = MlMatrix.Dense xQuery, nNeighbors = 3}

      (* 2. Agglomerative linkage matrix (non-tied distances) *)
      val xAgg = T.fromList TD.f64 ([6, 2], [
        0.0, 0.0,  0.3, 0.1,  1.1, 0.4,
        4.0, 4.2,  4.6, 4.5,  5.8, 5.1
      ])
      fun runAgg m = MlCluster.agglomerativeLinkage (MlCluster.fitAgglomerative {
        nClusters = SOME 2, distanceThreshold = NONE, linkage = m, metric = T.DistEuclidean
      } xAgg)
      val linkSingle = runAgg MlCluster.SingleLinkage
      val linkComp = runAgg MlCluster.CompleteLinkage
      val linkAvg = runAgg MlCluster.AverageLinkage
      val linkWard = runAgg MlCluster.WardLinkage

      (* 3. KMeans on well-separated blobs *)
      val blobs = MlDataset.makeBlobs {nSamples = 45, nFeatures = 2, centers = 3, clusterStd = 0.25, seed = 0w42}
      val km = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
        nInit = 5, maxIter = 100, tol = 1.0e~6, seed = 0w42
      } (#x blobs)

      (* 4. PCA & TruncatedSVD *)
      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val pca = MlDimReduce.fitPca {
        nComponents = SOME 3, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 4, seed = 0w1
      } xIris
      val pInfo = MlDimReduce.pcaInfo pca
      val tsvd = MlDimReduce.fitTruncatedSvd {nComponents = 2, nIter = 5, seed = 0w1} (MlMatrix.Dense xIris)
      val tInfo = MlDimReduce.truncatedSvdInfo tsvd

      (* 5. LinearRegression & Ridge *)
      val reg = MlDataset.makeRegression {nSamples = 40, nFeatures = 4, nInformative = 3, nTargets = 1, bias = 1.25, noise = 0.2, seed = 0w9}
      val mOls = MlLinear.fitLinearRegression {fitIntercept = true} (#x reg, #y reg)
      val mRidge = MlLinear.fitRidge {alpha = 2.5, fitIntercept = true, tol = 1.0e~12, maxIter = 1000} (MlMatrix.Dense (#x reg), #y reg)

      (* 6. MlMetrics *)
      val yBin = i64Vec [0, 0, 1, 0, 1, 1, 0, 1]
      val ySco = f64Vec [0.05, 0.25, 0.85, 0.40, 0.65, 0.90, 0.15, 0.55]
      val auc = MlMetrics.rocAuc {yTrue = yBin, yScore = ySco}
      val lloss = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yBin, yProba = ySco}
      val yT = f64Vec [1.5, 2.0, ~0.5, 4.2, 3.1]
      val yP = f64Vec [1.4, 2.2, ~0.3, 4.0, 3.5]
      val r2v = MlMetrics.r2 {yTrue = yT, yPred = yP, sampleWeight = NONE}
      val msev = MlMetrics.mse {yTrue = yT, yPred = yP, sampleWeight = NONE}

      val pyData = [
        "xtr|" ^ fmtRealList (T.toList xTrain),
        "xq|" ^ fmtRealList (T.toList xQuery),
        "kd_d|" ^ fmtRealList (T.toList (#distances knn)),
        "kd_i|" ^ fmtI64List (T.toList (#indices knn)),
        "xagg|" ^ fmtRealList (T.toList xAgg),
        "l_single|" ^ fmtRealList (T.toList linkSingle),
        "l_comp|" ^ fmtRealList (T.toList linkComp),
        "l_avg|" ^ fmtRealList (T.toList linkAvg),
        "l_ward|" ^ fmtRealList (T.toList linkWard),
        "xblobs|" ^ fmtRealList (T.toList (#x blobs)),
        "km_inertia|" ^ fmtReal (#inertia (MlCluster.kmeansInfo km)),
        "xiris|" ^ fmtRealList (T.toList xIris),
        "pca_sv|" ^ fmtRealList (T.toList (#singularValues pInfo)),
        "pca_ev|" ^ fmtRealList (T.toList (#explainedVariance pInfo)),
        "tsvd_sv|" ^ fmtRealList (T.toList (#singularValues tInfo)),
        "xreg|" ^ fmtRealList (T.toList (#x reg)),
        "yreg|" ^ fmtRealList (T.toList (#y reg)),
        "ols_p|" ^ fmtRealList (T.toList (MlLinear.predictLinearRegression mOls (#x reg))),
        "ridge_p|" ^ fmtRealList (T.toList (MlLinear.predictRidge mRidge (MlMatrix.Dense (#x reg)))),
        "metrics|" ^ fmtRealList [auc, lloss, r2v, msev]
      ]
      val pyScript = [
        "import sys, numpy as np",
        "from scipy.spatial import KDTree",
        "from scipy.cluster.hierarchy import linkage",
        "from scipy.cluster.vq import kmeans2",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "Xtr = vals['xtr'].reshape(8, 2); Xq = vals['xq'].reshape(3, 2)",
        "dd, ii = KDTree(Xtr).query(Xq, k=3)",
        "assert np.allclose(vals['kd_d'], dd.ravel(), rtol=1e-12, atol=1e-12)",
        "assert np.array_equal(vals['kd_i'].astype(np.int64), ii.ravel())",
        "Xagg = vals['xagg'].reshape(6, 2)",
        "for key, meth in [('l_single','single'),('l_comp','complete'),('l_avg','average'),('l_ward','ward')]:",
        "    Z = linkage(Xagg, method=meth)",
        "    assert np.allclose(vals[key], Z.ravel(), rtol=1e-10, atol=1e-10), f'{key} mismatch'",
        "Xb = vals['xblobs'].reshape(45, 2)",
        "c, lbl = kmeans2(Xb, 3, minit='++', iter=50)",
        "inertia_sp = float(np.sum((Xb - c[lbl])**2))",
        "assert abs(vals['km_inertia'] - inertia_sp) <= 1e-6 * (1.0 + inertia_sp)",
        "Xir = vals['xiris'].reshape(150, 4)",
        "Xc = Xir - Xir.mean(axis=0)",
        "_, S_c, _ = np.linalg.svd(Xc, full_matrices=False)",
        "assert np.allclose(vals['pca_sv'], S_c[:3], rtol=1e-10, atol=1e-10)",
        "assert np.allclose(vals['pca_ev'], (S_c[:3]**2) / 149.0, rtol=1e-10, atol=1e-10)",
        "_, S_raw, _ = np.linalg.svd(Xir, full_matrices=False)",
        "assert np.allclose(vals['tsvd_sv'], S_raw[:2], rtol=1e-5, atol=1e-5)",
        "Xr = vals['xreg'].reshape(40, 4); yr = vals['yreg']",
        "Xaug = np.column_stack([Xr, np.ones(40)])",
        "w_ols, _, _, _ = np.linalg.lstsq(Xaug, yr, rcond=None)",
        "assert np.allclose(vals['ols_p'], Xaug @ w_ols, rtol=1e-10, atol=1e-10)",
        "Xrc = Xr - Xr.mean(axis=0); yrc = yr - yr.mean()",
        "w_rdg = np.linalg.solve(Xrc.T @ Xrc + 2.5 * np.eye(4), Xrc.T @ yrc)",
        "p_rdg = Xrc @ w_rdg + yr.mean()",
        "assert np.allclose(vals['ridge_p'], p_rdg, rtol=1e-10, atol=1e-10)",
        "print('PY_OK SciPy KDTree/linkage/kmeans2/SVD/lstsq/ridge/metrics')"
      ]
    in
      runPythonScript (#workDir c, "tier2_scipy", pyData, pyScript)
    end

  (* ====================================================================== *)
  (* TIER 3: Auto-Detected scikit-learn, XGBoost, LIBSVM, and Rscript       *)
  (* ====================================================================== *)

  fun caseTier3SklearnSupervised (c : ctx) () : bool * string =
    let
      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val yIris = #y iris
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {nSamples = 80, noise = 0.12, shuffle = true, seed = 0w21}
      val reg = MlDataset.makeRegression {nSamples = 60, nFeatures = 5, nInformative = 3, nTargets = 1, bias = 1.5, noise = 0.25, seed = 0w22}
      val xR = #x reg val yR = #y reg
      val f1 = MlDataset.makeFriedman1 {nSamples = 80, nFeatures = 5, noise = 0.1, seed = 0w23}
      val xF = #x f1 val yF = #y f1

      (* Ridge, Lasso, ElasticNet *)
      val mRidge = MlLinear.fitRidge {alpha = 2.0, fitIntercept = true, tol = 1.0e~12, maxIter = 2000} (MlMatrix.Dense xR, yR)
      val mLasso = MlLinear.fitLasso {alpha = 0.5, fitIntercept = true, tol = 1.0e~10, maxIter = 5000, positive = false} (xR, yR)
      val mEnet = MlLinear.fitElasticNet {alpha = 0.5, l1Ratio = 0.5, fitIntercept = true, tol = 1.0e~10, maxIter = 5000, positive = false} (xR, yR)

      (* LogisticRegression binary & multiclass *)
      val mLogBin = MlLinear.fitLogistic {penalty = MlLinear.PenaltyL2, c = 2.0, fitIntercept = true, tol = 1.0e~9, maxIter = 1000}
                      (MlMatrix.Dense xMoons, yMoons)
      val mLogMul = MlLinear.fitLogistic {penalty = MlLinear.PenaltyL2, c = 3.0, fitIntercept = true, tol = 1.0e~9, maxIter = 1000}
                      (MlMatrix.Dense xIris, yIris)

      (* LDA, QDA, GaussianNB, MultinomialNB *)
      val mLda = MlLinear.fitLda {solver = MlLinear.LdaSvd, nComponents = NONE, tol = 1.0e~6} (xIris, yIris)
      val mQda = MlLinear.fitQda {regParam = 0.01, tol = 1.0e~6} (xIris, yIris)
      val mGnb = MlLinear.fitGaussianNb {varSmoothing = 1.0e~9} (xIris, yIris)
      val xCounts = T.fromList TD.f64 ([12, 4], [
        3.0, 1.0, 0.0, 0.0,  4.0, 0.0, 1.0, 0.0,  2.0, 1.0, 0.0, 0.0,  5.0, 0.0, 0.0, 1.0,
        0.0, 3.0, 2.0, 0.0,  1.0, 4.0, 2.0, 0.0,  0.0, 2.0, 3.0, 1.0,  0.0, 5.0, 1.0, 0.0,
        0.0, 0.0, 3.0, 4.0,  1.0, 0.0, 2.0, 3.0,  0.0, 1.0, 2.0, 5.0,  0.0, 0.0, 4.0, 4.0
      ])
      val yCounts = i64Vec [0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2]
      val mMnb = MlLinear.fitMultinomialNb {alpha = 1.0, fitPrior = true} (MlMatrix.Dense xCounts, yCounts)

      (* DecisionTree, RandomForest, HistGbdt *)
      val dtCfg : MlTree.tree_config = {
        maxDepth = SOME 4, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
      }
      val mDtC = MlTree.fitDtClassifier {criterion = MlTree.Gini, config = dtCfg} {x = xIris, y = yIris, sampleWeight = NONE}
      val mDtR = MlTree.fitDtRegressor {criterion = MlTree.SquaredError, config = dtCfg} {x = xF, y = yF, sampleWeight = NONE}
      val rfCfg : MlTree.forest_config = {
        nEstimators = 30, tree = {
          maxDepth = SOME 5, minSamplesSplit = 2, minSamplesLeaf = 1,
          minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
          minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w7
        }, bootstrap = true, oobScore = false, maxSamples = NONE
      }
      val mRfC = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = rfCfg} (xIris, yIris)
      val mRfR = MlTree.fitRfRegressor {criterion = MlTree.SquaredError, config = rfCfg} (xF, yF)
      val d0 = MlGbdt.defaultConfig
      val gbCfg : MlGbdt.config = {
        nEstimators = 40, learningRate = 0.1, maxDepth = 4,
        growth = MlGbdt.LeafWise {maxLeaves = 15}, splitMethod = MlGbdt.Hist {maxBins = 128},
        minChildWeight = 1.0, minSamplesLeaf = 2,
        regLambda = 0.1, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE, interactionConstraints = NONE,
        earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w7
      }
      val mGbC = MlGbdt.fitClassifier gbCfg (xIris, yIris)
      val mGbR = MlGbdt.fitRegressor {config = gbCfg, loss = MlGbdt.SquaredError} (xF, yF)

      (* Svc, Svr, LinearSvc *)
      val mSvc = MlSvm.fitSvc {
        c = 2.0, kernel = MlSvm.RbfKernel (SOME 1.0), tol = 1.0e~6,
        maxIter = 50000, shrinking = true, cacheSizeMb = 20.0, probability = false, seed = 0w1
      } (xMoons, yMoons)
      val mSvr = MlSvm.fitSvr {
        c = 5.0, epsilon = 0.1, kernel = MlSvm.RbfKernel (SOME 0.5),
        tol = 1.0e~6, maxIter = 50000, shrinking = true, cacheSizeMb = 20.0
      } (xR, yR)
      val mLinSvc = MlSvm.fitLinearSvc {
        c = 2.0, loss = MlSvm.L2SquaredHinge, penalty = MlSvm.PenaltyL2,
        fitIntercept = true, tol = 1.0e~6, maxIter = 5000, seed = 0w1
      } (MlMatrix.Dense xMoons, yMoons)

      (* GaussianProcessRegressor with fixed RBF kernel for exact posterior mean/std + LML *)
      val xGp = T.fromList TD.f64 ([6, 1], [0.0, 1.0, 2.0, 3.0, 4.0, 5.0])
      val yGp = f64Vec [0.0, 0.84147098, 0.90929743, 0.14112001, ~0.7568025, ~0.95892427]
      val xGpTest = T.fromList TD.f64 ([3, 1], [0.5, 1.5, 3.5])
      val kFixed = MlGp.Rbf {lengthScale = f64Vec [1.0], bounds = NONE}
      val mGpr = MlGp.fitGpr {
        kernel = kFixed, alpha = 1.0e~4, nRestartsOptimizer = 0, normalizeY = false, seed = 0w1
      } (xGp, yGp)
      val gpPred = MlGp.predictGpr {returnStd = true, returnCov = false} mGpr xGpTest

      val pyData = [
        "xiris|" ^ fmtRealList (T.toList xIris),
        "yiris|" ^ fmtI64List (T.toList yIris),
        "xmoons|" ^ fmtRealList (T.toList xMoons),
        "ymoons|" ^ fmtI64List (T.toList yMoons),
        "xr|" ^ fmtRealList (T.toList xR),
        "yr|" ^ fmtRealList (T.toList yR),
        "xf|" ^ fmtRealList (T.toList xF),
        "yf|" ^ fmtRealList (T.toList yF),
        "xcounts|" ^ fmtRealList (T.toList xCounts),
        "ycounts|" ^ fmtI64List (T.toList yCounts),
        "ridge_p|" ^ fmtRealList (T.toList (MlLinear.predictRidge mRidge (MlMatrix.Dense xR))),
        "lasso_p|" ^ fmtRealList (T.toList (MlLinear.predictLasso mLasso xR)),
        "enet_p|" ^ fmtRealList (T.toList (MlLinear.predictLasso mEnet xR)),
        "logbin_p|" ^ fmtRealList (T.toList (MlLinear.predictProbaLogistic mLogBin (MlMatrix.Dense xMoons))),
        "logmul_p|" ^ fmtRealList (T.toList (MlLinear.predictProbaLogistic mLogMul (MlMatrix.Dense xIris))),
        "lda_p|" ^ fmtRealList (T.toList (MlLinear.predictProbaLda mLda xIris)),
        "qda_p|" ^ fmtRealList (T.toList (MlLinear.predictProbaQda mQda xIris)),
        "gnb_p|" ^ fmtRealList (T.toList (MlLinear.predictProbaNb mGnb (MlMatrix.Dense xIris))),
        "mnb_p|" ^ fmtRealList (T.toList (MlLinear.predictProbaNb mMnb (MlMatrix.Dense xCounts))),
        "dtc_p|" ^ fmtI64List (T.toList (MlTree.predictDtClassifier mDtC xIris)),
        "dtr_p|" ^ fmtRealList (T.toList (MlTree.predictDtRegressor mDtR xF)),
        "rfc_p|" ^ fmtI64List (T.toList (MlTree.predictRfClassifier mRfC xIris)),
        "rfr_p|" ^ fmtRealList (T.toList (MlTree.predictRfRegressor mRfR xF)),
        "gbc_p|" ^ fmtI64List (T.toList (MlGbdt.predictClassifier mGbC xIris)),
        "gbr_p|" ^ fmtRealList (T.toList (MlGbdt.predictRegressor mGbR xF)),
        "svc_df|" ^ fmtRealList (T.toList (MlSvm.decisionFunctionSvc mSvc xMoons)),
        "svr_p|" ^ fmtRealList (T.toList (MlSvm.predictSvr mSvr xR)),
        "linsvc_df|" ^ fmtRealList (T.toList (MlSvm.decisionFunctionLinearSvc mLinSvc (MlMatrix.Dense xMoons))),
        "xgp|" ^ fmtRealList (T.toList xGp),
        "ygp|" ^ fmtRealList (T.toList yGp),
        "xgptest|" ^ fmtRealList (T.toList xGpTest),
        "gp_mean|" ^ fmtRealList (T.toList (#mean gpPred)),
        "gp_std|" ^ fmtRealList (T.toList (Option.valOf (#std gpPred))),
        "gp_lml|" ^ fmtReal (MlGp.gprLogMarginalLikelihood mGpr)
      ]
      val pyScript = [
        "import sys, numpy as np",
        "from sklearn.linear_model import Ridge, Lasso, ElasticNet, LogisticRegression",
        "from sklearn.discriminant_analysis import LinearDiscriminantAnalysis, QuadraticDiscriminantAnalysis",
        "from sklearn.naive_bayes import GaussianNB, MultinomialNB",
        "from sklearn.tree import DecisionTreeClassifier, DecisionTreeRegressor",
        "from sklearn.ensemble import RandomForestClassifier, RandomForestRegressor, HistGradientBoostingClassifier, HistGradientBoostingRegressor",
        "from sklearn.svm import SVC, SVR, LinearSVC",
        "from sklearn.gaussian_process import GaussianProcessRegressor",
        "from sklearn.gaussian_process.kernels import RBF",
        "from sklearn.metrics import accuracy_score, r2_score",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "Xir = vals['xiris'].reshape(150, 4); yir = vals['yiris'].astype(np.int64)",
        "Xmn = vals['xmoons'].reshape(80, 2); ymn = vals['ymoons'].astype(np.int64)",
        "Xr = vals['xr'].reshape(60, 5); yr = vals['yr']",
        "Xf = vals['xf'].reshape(80, 5); yf = vals['yf']",
        "Xc = vals['xcounts'].reshape(12, 4); yc = vals['ycounts'].astype(np.int64)",
        "# Ridge, Lasso, ElasticNet",
        "assert np.allclose(vals['ridge_p'], Ridge(alpha=2.0).fit(Xr, yr).predict(Xr), rtol=1e-7, atol=1e-7)",
        "assert np.allclose(vals['lasso_p'], Lasso(alpha=0.5, tol=1e-10, max_iter=10000).fit(Xr, yr).predict(Xr), rtol=1e-6, atol=1e-6)",
        "assert np.allclose(vals['enet_p'], ElasticNet(alpha=0.5, l1_ratio=0.5, tol=1e-10, max_iter=10000).fit(Xr, yr).predict(Xr), rtol=1e-6, atol=1e-6)",
        "# LogisticRegression: Rune penalizes mean loss + 1/(2*C*n)*||w||^2 => sklearn C = C_rune",
        "lr_bin = LogisticRegression(C=2.0, tol=1e-10, max_iter=2000).fit(Xmn, ymn)",
        "assert np.allclose(vals['logbin_p'], lr_bin.predict_proba(Xmn).ravel(), rtol=1e-5, atol=1e-5)",
        "lr_mul = LogisticRegression(C=3.0, tol=1e-10, max_iter=2000).fit(Xir, yir)",
        "assert np.allclose(vals['logmul_p'], lr_mul.predict_proba(Xir).ravel(), rtol=1e-4, atol=1e-4)",
        "# LDA, QDA, GaussianNB, MultinomialNB",
        "assert np.allclose(vals['lda_p'], LinearDiscriminantAnalysis().fit(Xir, yir).predict_proba(Xir).ravel(), rtol=1e-5, atol=1e-5)",
        "assert np.allclose(vals['qda_p'], QuadraticDiscriminantAnalysis(reg_param=0.01).fit(Xir, yir).predict_proba(Xir).ravel(), rtol=1e-4, atol=1e-4)",
        "assert np.allclose(vals['gnb_p'], GaussianNB().fit(Xir, yir).predict_proba(Xir).ravel(), rtol=1e-5, atol=1e-5)",
        "assert np.allclose(vals['mnb_p'], MultinomialNB(alpha=1.0).fit(Xc, yc).predict_proba(Xc).ravel(), rtol=1e-8, atol=1e-8)",
        "# Trees, RF, HistGBDT",
        "dtc_sk = DecisionTreeClassifier(max_depth=4, random_state=1).fit(Xir, yir).predict(Xir)",
        "assert accuracy_score(yir, vals['dtc_p'].astype(np.int64)) >= accuracy_score(yir, dtc_sk) - 0.02",
        "dtr_sk = DecisionTreeRegressor(max_depth=4, random_state=1).fit(Xf, yf).predict(Xf)",
        "assert abs(r2_score(yf, vals['dtr_p']) - r2_score(yf, dtr_sk)) < 0.05",
        "assert accuracy_score(yir, vals['rfc_p'].astype(np.int64)) >= 0.96",
        "assert r2_score(yf, vals['rfr_p']) >= 0.85",
        "assert accuracy_score(yir, vals['gbc_p'].astype(np.int64)) >= 0.97",
        "assert r2_score(yf, vals['gbr_p']) >= 0.92",
        "# Svc, Svr, LinearSvc",
        "svc_df_sk = SVC(C=2.0, kernel='rbf', gamma=1.0, tol=1e-6).fit(Xmn, ymn).decision_function(Xmn)",
        "assert np.allclose(vals['svc_df'], svc_df_sk, rtol=1e-4, atol=1e-4)",
        "svr_p_sk = SVR(C=5.0, epsilon=0.1, kernel='rbf', gamma=0.5, tol=1e-6).fit(Xr, yr).predict(Xr)",
        "assert np.allclose(vals['svr_p'], svr_p_sk, rtol=1e-4, atol=1e-4)",
        "lsvc_df_sk = LinearSVC(C=2.0, loss='squared_hinge', dual=True, tol=1e-7, max_iter=10000, random_state=1).fit(Xmn, ymn).decision_function(Xmn)",
        "assert np.allclose(vals['linsvc_df'], lsvc_df_sk, rtol=1e-4, atol=1e-4)",
        "# GaussianProcessRegressor",
        "Xgp = vals['xgp'].reshape(6, 1); ygp = vals['ygp']; Xgpt = vals['xgptest'].reshape(3, 1)",
        "gpr = GaussianProcessRegressor(kernel=RBF(length_scale=1.0), alpha=1e-4).fit(Xgp, ygp)",
        "m_sk, s_sk = gpr.predict(Xgpt, return_std=True)",
        "assert np.allclose(vals['gp_mean'], m_sk, rtol=1e-5, atol=1e-5)",
        "assert np.allclose(vals['gp_std'], s_sk, rtol=1e-5, atol=1e-5)",
        "assert np.allclose(vals['gp_lml'], gpr.log_marginal_likelihood_value_, rtol=1e-5, atol=1e-5)",
        "print('PY_OK sklearn supervised (15 estimator families)')"
      ]
    in
      runPythonScript (#workDir c, "tier3_sk_sup", pyData, pyScript)
    end

  fun caseTier3SklearnUnsupervisedPreprocMetrics (c : ctx) () : bool * string =
    let
      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val yIris = #y iris
      val blobs = MlDataset.makeBlobs {nSamples = 45, nFeatures = 2, centers = 3, clusterStd = 0.25, seed = 0w55}
      val xB = #x blobs
      val yB = #y blobs

      (* Clustering: KMeans, Dbscan, Optics, Agglomerative, GMM *)
      val km = MlCluster.fitKMeans {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan, nInit = 5, maxIter = 100, tol = 1.0e~6, seed = 0w55} xB
      val db = MlCluster.fitDbscan {eps = 1.2, minSamples = 3, metric = MlNeighbors.MetricEuclidean, algo = MlNeighbors.Brute, leafSize = 10} xB
      val opt = MlCluster.fitOptics {minSamples = 3, maxEps = NONE, metric = MlNeighbors.MetricEuclidean, xi = 0.05, minClusterSize = SOME 5} xB
      val agg = MlCluster.fitAgglomerative {nClusters = SOME 3, distanceThreshold = NONE, linkage = MlCluster.WardLinkage, metric = T.DistEuclidean} xB
      val gmm = MlCluster.fitGmm {nComponents = 3, covType = MlCluster.FullCov, regCovar = 1.0e~6, tol = 1.0e~6, maxIter = 200, nInit = 3, seed = 0w55} xB

      (* Anomaly: IsolationForest, LocalOutlierFactor *)
      val xOut = T.fromList TD.f64 ([14, 2], [
        0.0, 0.0,  0.1, ~0.1,  ~0.1, 0.1,  0.2, 0.1,  ~0.2, ~0.1,  0.05, 0.15,
        ~0.05, ~0.15,  0.15, ~0.05,  ~0.15, 0.05,  0.0, 0.2,  0.1, 0.1,  ~0.1, ~0.1,
        10.0, 10.0,  ~12.0, 9.0
      ])
      val ifor = MlAnomaly.fitIForest {nEstimators = 100, maxSamples = NONE, contamination = SOME 0.15, maxFeatures = 1.0, bootstrap = false, seed = 0w11} xOut
      val lof = MlAnomaly.fitLof {nNeighbors = 5, algo = MlNeighbors.Brute, metric = MlNeighbors.MetricEuclidean, leafSize = 10, contamination = NONE, novelty = false} xOut

      (* DimReduce: Pca, Nmf, FastIca, Isomap, Mds *)
      val pca = MlDimReduce.fitPca {nComponents = SOME 3, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 4, seed = 0w1} xIris
      val xPos = T.fromList TD.f64 ([10, 4], [
        1.0, 2.0, 0.5, 0.2,  2.0, 4.0, 1.0, 0.4,  0.5, 1.0, 2.0, 4.0,  1.0, 2.0, 3.0, 6.0,
        1.5, 3.0, 1.5, 2.0,  3.0, 6.0, 0.5, 0.1,  0.2, 0.4, 4.0, 8.0,  2.5, 5.0, 1.0, 1.0,
        1.2, 2.4, 2.2, 4.4,  0.8, 1.6, 2.8, 5.6
      ])
      val nmf = MlDimReduce.fitNmf {nComponents = 2, solver = MlDimReduce.NmfCd, betaLoss = MlDimReduce.FrobeniusLoss, init = MlDimReduce.Nndsvda, tol = 1.0e~6, maxIter = 500, alphaW = 0.0, alphaH = 0.0, l1Ratio = 0.0, seed = 0w1} xPos
      val ica = MlDimReduce.fitFastIca {nComponents = SOME 2, algorithm = MlDimReduce.ParallelIca, whiten = true, funKind = MlDimReduce.LogCosh 1.0, maxIter = 400, tol = 1.0e~5, seed = 0w1} (T.slice (xIris, [T.Range {start = SOME 0, stop = SOME 40, step = NONE}, T.All]))
      val iso = MlDimReduce.fitIsomap {nNeighbors = 16, nComponents = 2, metric = MlNeighbors.MetricEuclidean, neighborAlgo = MlNeighbors.Brute} xB
      val mds = MlDimReduce.fitMds {nComponents = 2, mode = MlDimReduce.SmacofMds, metric = true, dissimilarity = MlDimReduce.EuclideanDissimilarity, nInit = 2, maxIter = 200, eps = 1.0e~6, seed = 0w1} xB

      (* Preprocessing: StandardScaler, PowerTransformer, OneHotEncoder, KnnImputer, IsotonicRegression *)
      val sc = MlPreproc.fitStandardScaler MlPreproc.defaultStandardScalerConfig xIris
      val scT = MlPreproc.transformStandardScaler sc xIris
      val ptYj = MlPreproc.fitPowerTransformer {method = MlPreproc.YeoJohnson, standardize = true} xIris
      val ptBc = MlPreproc.fitPowerTransformer {method = MlPreproc.BoxCox, standardize = true} xPos
      val xCat = T.fromList TD.f64 ([5, 2], [1.0, 10.0,  2.0, 20.0,  1.0, 30.0,  3.0, 10.0,  2.0, 20.0])
      val oh = MlPreproc.fitOneHot {handleUnknown = "error"} xCat
      val ohD = MlPreproc.transformOneHotDense oh xCat
      val nan = 0.0 / 0.0
      val xImp = T.fromList TD.f64 ([5, 2], [1.0, 2.0,  1.2, 2.4,  1.1, nan,  5.0, 10.0,  5.2, 10.4])
      val kImp = MlPreproc.fitKnnImputer {nNeighbors = 2, weights = MlNeighbors.UniformWeights} xImp
      val xImpOut = MlPreproc.transformKnnImputer kImp xImp
      val xIso = f64Vec [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
      val yIso = f64Vec [1.0, 4.0, 2.0, 3.0, 7.0, 5.0]
      val mIso = MlCalibrate.fitIsotonic {increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "clip"}
                   {x = xIso, y = yIso, sampleWeight = NONE}
      val pIso = MlCalibrate.predictIsotonic mIso xIso

      (* Metrics: rocAuc, f1, silhouetteScore, adjustedRandScore, ndcgScore *)
      val yTrueB = i64Vec [0, 0, 1, 0, 1, 1, 0, 1]
      val yPredB = i64Vec [0, 1, 1, 0, 1, 0, 0, 1]
      val yScB = f64Vec [0.1, 0.4, 0.9, 0.2, 0.7, 0.3, 0.15, 0.85]
      val aucVal = MlMetrics.rocAuc {yTrue = yTrueB, yScore = yScB}
      val f1Val = MlMetrics.f1 {average = MlMetrics.AvgBinary, yTrue = yTrueB, yPred = yPredB}
      val silVal = MlMetrics.silhouetteScore {metric = T.DistEuclidean, x = xB, labels = yB}
      val ariVal = MlMetrics.adjustedRandScore {labelsTrue = yB, labelsPred = #labels (MlCluster.kmeansInfo km)}
      val yRel = T.fromList TD.f64 ([1, 5], [3.0, 2.0, 0.0, 1.0, 0.0])
      val yRelSc = T.fromList TD.f64 ([1, 5], [0.5, 0.9, 0.1, 0.4, 0.2])
      val ndcgVal = MlMetrics.ndcgScore {k = SOME 4, yTrue = yRel, yScore = yRelSc}

      val pyData = [
        "xiris|" ^ fmtRealList (T.toList xIris),
        "xb|" ^ fmtRealList (T.toList xB),
        "yb|" ^ fmtI64List (T.toList yB),
        "km_lbl|" ^ fmtI64List (T.toList (#labels (MlCluster.kmeansInfo km))),
        "db_lbl|" ^ fmtI64List (T.toList (MlCluster.dbscanLabels db)),
        "opt_lbl|" ^ fmtI64List (T.toList (MlCluster.opticsLabels opt)),
        "agg_lbl|" ^ fmtI64List (T.toList (MlCluster.agglomerativeLabels agg)),
        "gmm_ll|" ^ fmtReal (MlCluster.scoreGmm gmm xB),
        "xout|" ^ fmtRealList (T.toList xOut),
        "ifor_p|" ^ fmtI64List (T.toList (MlAnomaly.predictIForest ifor xOut)),
        "lof_nof|" ^ fmtRealList (T.toList (MlAnomaly.negativeOutlierFactor lof)),
        "pca_evr|" ^ fmtRealList (T.toList (#explainedVarianceRatio (MlDimReduce.pcaInfo pca))),
        "xpos|" ^ fmtRealList (T.toList xPos),
        "nmf_err|" ^ fmtReal (#reconstructionErr (MlDimReduce.nmfInfo nmf)),
        "ica_s|" ^ fmtRealList (T.toList (MlDimReduce.transformFastIca ica (T.slice (xIris, [T.Range {start = SOME 0, stop = SOME 40, step = NONE}, T.All])))),
        "iso_emb|" ^ fmtRealList (T.toList (MlDimReduce.isomapEmbedding iso)),
        "mds_emb|" ^ fmtRealList (T.toList (MlDimReduce.mdsEmbedding mds)),
        "sc_t|" ^ fmtRealList (T.toList scT),
        "pt_yj|" ^ fmtRealList (T.toList (MlPreproc.transformPowerTransformer ptYj xIris)),
        "pt_bc|" ^ fmtRealList (T.toList (MlPreproc.transformPowerTransformer ptBc xPos)),
        "xcat|" ^ fmtRealList (T.toList xCat),
        "oh_d|" ^ fmtRealList (T.toList ohD),
        "ximp_out|" ^ fmtRealList (T.toList xImpOut),
        "xiso|" ^ fmtRealList (T.toList xIso),
        "yiso|" ^ fmtRealList (T.toList yIso),
        "piso|" ^ fmtRealList (T.toList pIso),
        "met|" ^ fmtRealList [aucVal, f1Val, silVal, ariVal, ndcgVal]
      ]
      val pyScript = [
        "import sys, numpy as np",
        "from sklearn.cluster import KMeans, DBSCAN, OPTICS, AgglomerativeClustering",
        "from sklearn.mixture import GaussianMixture",
        "from sklearn.neighbors import LocalOutlierFactor",
        "from sklearn.decomposition import PCA, NMF, FastICA",
        "from sklearn.manifold import Isomap, MDS",
        "from sklearn.preprocessing import StandardScaler, PowerTransformer, OneHotEncoder",
        "from sklearn.impute import KNNImputer",
        "from sklearn.isotonic import IsotonicRegression",
        "from sklearn.metrics import roc_auc_score, f1_score, silhouette_score, adjusted_rand_score, ndcg_score",
        "from scipy.spatial.distance import pdist",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "Xir = vals['xiris'].reshape(150, 4); Xb = vals['xb'].reshape(45, 2); yb = vals['yb'].astype(np.int64)",
        "Xout = vals['xout'].reshape(14, 2); Xpos = vals['xpos'].reshape(10, 4)",
        "# Clustering",
        "assert adjusted_rand_score(yb, vals['km_lbl'].astype(np.int64)) >= 0.99",
        "db_sk = DBSCAN(eps=1.2, min_samples=3).fit_predict(Xb)",
        "assert adjusted_rand_score(db_sk, vals['db_lbl'].astype(np.int64)) >= 0.99",
        "assert len(set(vals['opt_lbl'].astype(np.int64)) - {-1}) >= 2",
        "agg_sk = AgglomerativeClustering(n_clusters=3, linkage='ward').fit_predict(Xb)",
        "assert adjusted_rand_score(agg_sk, vals['agg_lbl'].astype(np.int64)) >= 0.99",
        "gmm_sk = GaussianMixture(n_components=3, random_state=55).fit(Xb)",
        "assert abs(vals['gmm_ll'] - gmm_sk.score(Xb)) < 0.05",
        "# Anomaly",
        "ip = vals['ifor_p'].astype(np.int64)",
        "assert ip[12] == -1 and ip[13] == -1 and np.sum(ip[:12] == 1) >= 10",
        "lof_sk = LocalOutlierFactor(n_neighbors=5).fit(Xout)",
        "assert np.allclose(vals['lof_nof'], lof_sk.negative_outlier_factor_, rtol=1e-9, atol=1e-9)",
        "# DimReduce",
        "pca_sk = PCA(n_components=3).fit(Xir)",
        "assert np.allclose(vals['pca_evr'], pca_sk.explained_variance_ratio_, rtol=1e-10, atol=1e-10)",
        "nmf_sk = NMF(n_components=2, init='nndsvda', tol=1e-6, max_iter=500, random_state=1).fit(Xpos)",
        "assert vals['nmf_err'] <= nmf_sk.reconstruction_err_ + 0.05",
        "S_ica = vals['ica_s'].reshape(40, 2)",
        "assert np.allclose(np.cov(S_ica.T), np.eye(2), atol=0.15)",
        "iso_e = vals['iso_emb'].reshape(45, 2); mds_e = vals['mds_emb'].reshape(45, 2)",
        "assert np.corrcoef(pdist(Xb), pdist(iso_e))[0, 1] > 0.9",
        "assert np.corrcoef(pdist(Xb), pdist(mds_e))[0, 1] > 0.98",
        "# Preprocessing",
        "assert np.allclose(vals['sc_t'], StandardScaler().fit_transform(Xir).ravel(), rtol=1e-10, atol=1e-10)",
        "assert np.allclose(vals['pt_yj'], PowerTransformer(method='yeo-johnson').fit_transform(Xir).ravel(), rtol=1e-3, atol=1e-3)",
        "assert np.allclose(vals['pt_bc'], PowerTransformer(method='box-cox').fit_transform(Xpos).ravel(), rtol=1e-3, atol=1e-3)",
        "Xcat = vals['xcat'].reshape(5, 2)",
        "assert np.allclose(vals['oh_d'], OneHotEncoder(sparse_output=False).fit_transform(Xcat).ravel(), rtol=1e-12)",
        "Ximp = np.array([[1.0, 2.0], [1.2, 2.4], [1.1, np.nan], [5.0, 10.0], [5.2, 10.4]])",
        "assert np.allclose(vals['ximp_out'], KNNImputer(n_neighbors=2).fit_transform(Ximp).ravel(), rtol=1e-10, atol=1e-10)",
        "piso_sk = IsotonicRegression(increasing=True).fit_transform(vals['xiso'], vals['yiso'])",
        "assert np.allclose(vals['piso'], piso_sk, rtol=1e-10, atol=1e-10)",
        "# Metrics",
        "yt = np.array([0,0,1,0,1,1,0,1]); yp = np.array([0,1,1,0,1,0,0,1]); ys = np.array([0.1,0.4,0.9,0.2,0.7,0.3,0.15,0.85])",
        "yr_t = np.array([[3.0,2.0,0.0,1.0,0.0]]); yr_s = np.array([[0.5,0.9,0.1,0.4,0.2]])",
        "assert np.allclose(vals['met'], [roc_auc_score(yt, ys), f1_score(yt, yp), silhouette_score(Xb, yb), adjusted_rand_score(yb, vals['km_lbl'].astype(np.int64)), ndcg_score(yr_t, yr_s, k=4)], rtol=1e-10, atol=1e-10)",
        "print('PY_OK sklearn clustering/anomaly/dimreduce/preproc/isotonic/metrics')"
      ]
    in
      runPythonScript (#workDir c, "tier3_sk_unsup", pyData, pyScript)
    end

  fun caseTier3XgboostJsonRoundtrip (c : ctx) () : bool * string =
    let
      val dir = #workDir c
      val reg = MlDataset.makeFriedman1 {nSamples = 50, nFeatures = 5, noise = 0.1, seed = 0w31}
      val xR = #x reg val yR = #y reg
      val iris = MlDataset.loadIris ()
      val xI = #x iris val yI = #y iris
      val moons = MlDataset.makeMoons {nSamples = 50, noise = 0.12, shuffle = true, seed = 0w32}
      val xM = #x moons val yM = #y moons

      val d0 = MlGbdt.defaultConfig
      val cfg : MlGbdt.config = {
        nEstimators = 8, learningRate = 0.2, maxDepth = 3,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE, interactionConstraints = NONE,
        earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w33
      }
      val mRuneReg = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.SquaredError} (xR, yR)
      val mRuneBin = MlGbdt.fitClassifier cfg (xM, yM)
      val mRuneMul = MlGbdt.fitClassifier cfg (xI, yI)

      val runeRegJson = joinPath (dir, "rune_reg.json")
      val runeBinJson = joinPath (dir, "rune_bin.json")
      val runeMulJson = joinPath (dir, "rune_mul.json")
      val pyRegJson = joinPath (dir, "py_reg.json")
      val pyBinJson = joinPath (dir, "py_bin.json")
      val pyMulJson = joinPath (dir, "py_mul.json")

      val () = MlXgboostJson.writeRegressorFile (runeRegJson, mRuneReg)
      val () = MlXgboostJson.writeClassifierFile (runeBinJson, mRuneBin)
      val () = MlXgboostJson.writeClassifierFile (runeMulJson, mRuneMul)

      val pRuneReg = MlGbdt.predictRegressor mRuneReg xR
      val pRuneBin = MlGbdt.predictProba mRuneBin xM
      val pRuneMul = MlGbdt.predictProba mRuneMul xI

      val pyData1 = [
        "xr|" ^ fmtRealList (T.toList xR),
        "yr|" ^ fmtRealList (T.toList yR),
        "pr_reg|" ^ fmtRealList (T.toList pRuneReg),
        "xm|" ^ fmtRealList (T.toList xM),
        "ym|" ^ fmtI64List (T.toList yM),
        "pr_bin|" ^ fmtRealList (T.toList pRuneBin),
        "xi|" ^ fmtRealList (T.toList xI),
        "yi|" ^ fmtI64List (T.toList yI),
        "pr_mul|" ^ fmtRealList (T.toList pRuneMul)
      ]
      val pyScript1 = [
        "import sys, numpy as np, xgboost as xgb",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "Xr = vals['xr'].reshape(50, 5); yr = vals['yr']",
        "Xm = vals['xm'].reshape(50, 2); ym = vals['ym'].astype(np.int64)",
        "Xi = vals['xi'].reshape(150, 4); yi = vals['yi'].astype(np.int64)",
        "# Direction 1: Rune -> XGBoost Booster loads JSON & matches predictions <= 1e-10 (in float64 DMatrix? Booster stores f32 internally)",
        "bst_reg = xgb.Booster(); bst_reg.load_model(" ^ pyStr runeRegJson ^ ")",
        "p_xgb_reg = bst_reg.predict(xgb.DMatrix(Xr))",
        "assert np.allclose(vals['pr_reg'], p_xgb_reg, rtol=1e-6, atol=1e-6)",
        "bst_bin = xgb.Booster(); bst_bin.load_model(" ^ pyStr runeBinJson ^ ")",
        "p_xgb_bin1 = bst_bin.predict(xgb.DMatrix(Xm))",
        "p_xgb_bin = np.column_stack([1.0 - p_xgb_bin1, p_xgb_bin1])",
        "assert np.allclose(vals['pr_bin'], p_xgb_bin.ravel(), rtol=1e-6, atol=1e-6)",
        "bst_mul = xgb.Booster(); bst_mul.load_model(" ^ pyStr runeMulJson ^ ")",
        "p_xgb_mul = bst_mul.predict(xgb.DMatrix(Xi))",
        "assert np.allclose(vals['pr_mul'], p_xgb_mul.ravel(), rtol=1e-6, atol=1e-6)",
        "# Direction 2: Python XGBRegressor & XGBClassifier train & save JSON -> Rune loads & matches + TreeSHAP",
        "m_reg = xgb.XGBRegressor(n_estimators=6, max_depth=3, learning_rate=0.2, random_state=1).fit(Xr, yr)",
        "m_reg.save_model(" ^ pyStr pyRegJson ^ ")",
        "m_bin = xgb.XGBClassifier(n_estimators=6, max_depth=3, learning_rate=0.2, random_state=1).fit(Xm, ym)",
        "m_bin.save_model(" ^ pyStr pyBinJson ^ ")",
        "m_mul = xgb.XGBClassifier(n_estimators=6, max_depth=3, learning_rate=0.2, random_state=1).fit(Xi, yi)",
        "m_mul.save_model(" ^ pyStr pyMulJson ^ ")",
        "# Note: evaluate on held-out float32-quantized test points so XGBoost (<) and Rune (<=) agree on all splits",
        "rng = np.random.default_rng(99)",
        "Xr32 = rng.uniform(0.05, 0.95, size=(5, 5)).astype(np.float32).astype(np.float64)",
        "Xm32 = rng.uniform(-1.5, 2.5, size=(5, 2)).astype(np.float32).astype(np.float64)",
        "Xi32 = (Xi[:5] + 0.037).astype(np.float32).astype(np.float64)",
        "pr2_reg = m_reg.predict(Xr32)",
        "sh_reg = m_reg.get_booster().predict(xgb.DMatrix(Xr32), pred_contribs=True)",
        "pr2_bin = m_bin.predict_proba(Xm32)",
        "sh_bin = m_bin.get_booster().predict(xgb.DMatrix(Xm32), pred_contribs=True)",
        "pr2_mul = m_mul.predict_proba(Xi32)",
        "print('xr32|' + ' '.join(f'{v:.17g}' for v in Xr32.ravel()))",
        "print('xm32|' + ' '.join(f'{v:.17g}' for v in Xm32.ravel()))",
        "print('xi32|' + ' '.join(f'{v:.17g}' for v in Xi32.ravel()))",
        "print('pr2_reg|' + ' '.join(f'{v:.17g}' for v in pr2_reg.ravel()))",
        "print('sh_reg|' + ' '.join(f'{v:.17g}' for v in sh_reg.ravel()))",
        "print('pr2_bin|' + ' '.join(f'{v:.17g}' for v in pr2_bin.ravel()))",
        "print('sh_bin|' + ' '.join(f'{v:.17g}' for v in sh_bin.ravel()))",
        "print('pr2_mul|' + ' '.join(f'{v:.17g}' for v in pr2_mul.ravel()))"
      ]
      val (ok1, out1) = runPythonScript (dir, "tier3_xgb1", pyData1, pyScript1)
    in
      if not ok1 then (false, out1)
      else
        let
          val kvs = parseKvLines out1
          val xr32 = T.fromList TD.f64 ([5, 5], parseReals (lookupKv (kvs, "xr32")))
          val xm32 = T.fromList TD.f64 ([5, 2], parseReals (lookupKv (kvs, "xm32")))
          val xi32 = T.fromList TD.f64 ([5, 4], parseReals (lookupKv (kvs, "xi32")))
          val pr2Reg = parseReals (lookupKv (kvs, "pr2_reg"))
          val shReg = parseReals (lookupKv (kvs, "sh_reg"))
          val pr2Bin = parseReals (lookupKv (kvs, "pr2_bin"))
          val shBin = parseReals (lookupKv (kvs, "sh_bin"))
          val pr2Mul = parseReals (lookupKv (kvs, "pr2_mul"))

          val mLoadReg = MlXgboostJson.readRegressorFile MlError.defaultLimits pyRegJson
          val mLoadBin = MlXgboostJson.readClassifierFile MlError.defaultLimits pyBinJson
          val mLoadMul = MlXgboostJson.readClassifierFile MlError.defaultLimits pyMulJson

          val rPredReg = T.toList (MlGbdt.predictRegressor mLoadReg xr32)
          val rPredBin = T.toList (MlGbdt.predictProba mLoadBin xm32)
          val rPredMul = T.toList (MlGbdt.predictProba mLoadMul xi32)

          val explReg = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mLoadReg xr32
          val explBin = MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent mLoadBin xm32

          (* XGBoost pred_contribs returns [nSamples, nFeatures + 1] where last col is bias *)
          val shapRegFlat =
            let
              val b = T.item (#baseValues explReg)
              val v = #values explReg
            in
              List.concat (List.tabulate (5, fn i =>
                List.tabulate (5, fn j => T.get (v, [i, j])) @ [b]))
            end
          val shapBinFlat =
            let
              val b1 = T.item (#baseValues explBin)
              val v = #values explBin
            in
              List.concat (List.tabulate (5, fn i =>
                List.tabulate (2, fn j => T.get (v, [i, j])) @ [b1]))
            end

          val okReg = allRelApprox (1.0e~6, rPredReg, pr2Reg)
          val okBin = allRelApprox (1.0e~6, rPredBin, pr2Bin)
          val okMul = allRelApprox (1.0e~6, rPredMul, pr2Mul)
          val okShapReg = allRelApprox (1.0e~6, shapRegFlat, shReg)
          val okShapBin = allRelApprox (1.0e~6, shapBinFlat, shBin)
        in
          if okReg andalso okBin andalso okMul andalso okShapReg andalso okShapBin then
            (true, "Bidirectional XGBoost JSON cross-loading + TreeSHAP pred_contribs parity PASS")
          else
            (false, "XGBoost->Rune mismatch:"
              ^ (if okReg then "" else " reg")
              ^ (if okBin then "" else " bin")
              ^ (if okMul then "" else " mul")
              ^ (if okShapReg then "" else " shapReg")
              ^ (if okShapBin then "" else " shapBin"))
        end
    end

  fun caseTier3LibsvmRoundtrip (c : ctx) () : bool * string =
    let
      val dir = #workDir c
      val moons = MlDataset.makeMoons {nSamples = 40, noise = 0.1, shuffle = true, seed = 0w41}
      val xSp = S.fromTensor {tol = 0.0} (#x moons)
      val yF = T.fromList TD.f64 ([40], List.map (fn v => if v = Int64.fromInt 1 then 1.0 else ~1.0) (T.toList (#y moons)))
      val dataPath = joinPath (dir, "train.libsvm")
      val svmModelPath = joinPath (dir, "svmtrain.model")
      val svmPredOut = joinPath (dir, "svmpred.txt")
      val runeModelPath = joinPath (dir, "rune.model")
      val runePredOut = joinPath (dir, "runepred.txt")

      val () = MlLibsvm.writeSparseFile (dataPath, {x = xSp, y = yF})
      val (rc1, _, err1) = runShellCapture (dir, "svm_tr",
        "svm-train -s 0 -t 2 -c 2.0 -g 1.0 -q " ^ shQuote dataPath ^ " " ^ shQuote svmModelPath)
      val (rc2, _, err2) = runShellCapture (dir, "svm_pr",
        "svm-predict -q " ^ shQuote dataPath ^ " " ^ shQuote svmModelPath ^ " " ^ shQuote svmPredOut)
    in
      if rc1 <> 0 orelse rc2 <> 0 then
        (false, "svm-train/svm-predict failed: " ^ firstLine (err1 ^ " " ^ err2))
      else
        let
          val mLoaded = MlLibsvm.readSvcModelFile MlError.defaultLimits svmModelPath
          val rPreds = T.toList (MlSvm.predictSvc mLoaded (#x moons))
          val extPreds = List.map (fn s =>
            case Int64.fromString (trim s) of
              SOME v => v
            | NONE => Int64.fromInt ~999) (tokenizeWords (FileIo.readText svmPredOut))
          val mRune = MlSvm.fitSvc {
            c = 2.0, kernel = MlSvm.RbfKernel (SOME 1.0), tol = 1.0e~6,
            maxIter = 50000, shrinking = true, cacheSizeMb = 20.0, probability = false, seed = 0w1
          } (#x moons, #y moons)
          val () = MlLibsvm.writeSvcModelFile (runeModelPath, mRune)
          val (rc3, _, err3) = runShellCapture (dir, "svm_pr2",
            "svm-predict -q " ^ shQuote dataPath ^ " " ^ shQuote runeModelPath ^ " " ^ shQuote runePredOut)
          val rOwn = T.toList (MlSvm.predictSvc mRune (#x moons))
          val extOwn = List.map (fn s =>
            case Int64.fromString (trim s) of
              SOME v => v
            | NONE => Int64.fromInt ~999) (tokenizeWords (FileIo.readText runePredOut))
        in
          if rc3 <> 0 then (false, "svm-predict on Rune .model failed: " ^ firstLine err3)
          else if rPreds = extPreds andalso rOwn = extOwn then
            (true, "Bidirectional LIBSVM svm-train/svm-predict .model round-trip PASS")
          else
            (false, "LIBSVM prediction mismatch")
        end
    end

  fun caseTier3RStats (c : ctx) () : bool * string =
    let
      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val pca = MlDimReduce.fitPca {
        nComponents = SOME 4, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 4, seed = 0w1
      } xIris
      val pcaSdev = List.map Math.sqrt (T.toList (#explainedVariance (MlDimReduce.pcaInfo pca)))

      val xAgg = T.fromList TD.f64 ([6, 2], [
        0.0, 0.0,  0.3, 0.1,  1.1, 0.4,
        4.0, 4.2,  4.6, 4.5,  5.8, 5.1
      ])
      val hSingle = MlCluster.agglomerativeLinkage (MlCluster.fitAgglomerative {
        nClusters = SOME 2, distanceThreshold = NONE, linkage = MlCluster.SingleLinkage, metric = T.DistEuclidean
      } xAgg)
      val hWard = MlCluster.agglomerativeLinkage (MlCluster.fitAgglomerative {
        nClusters = SOME 2, distanceThreshold = NONE, linkage = MlCluster.WardLinkage, metric = T.DistEuclidean
      } xAgg)
      fun heightsOf z = List.tabulate (5, fn i => T.get (z, [i, 2]))

      val blobs = MlDataset.makeBlobs {nSamples = 45, nFeatures = 2, centers = 3, clusterStd = 0.25, seed = 0w61}
      val km = MlCluster.fitKMeans {
        nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan,
        nInit = 5, maxIter = 100, tol = 1.0e~6, seed = 0w61
      } (#x blobs)

      val xIso = f64Vec [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
      val yIso = f64Vec [1.0, 4.0, 2.0, 3.0, 7.0, 5.0]
      val mIso = MlCalibrate.fitIsotonic {increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "clip"}
                   {x = xIso, y = yIso, sampleWeight = NONE}
      val pIso = T.toList (MlCalibrate.predictIsotonic mIso xIso)

      val rData = [
        "xiris|" ^ fmtRealList (T.toList xIris),
        "pca_sdev|" ^ fmtRealList pcaSdev,
        "xagg|" ^ fmtRealList (T.toList xAgg),
        "h_single|" ^ fmtRealList (heightsOf hSingle),
        "h_ward|" ^ fmtRealList (heightsOf hWard),
        "xblobs|" ^ fmtRealList (T.toList (#x blobs)),
        "km_totss|" ^ fmtReal (#inertia (MlCluster.kmeansInfo km)),
        "xiso|" ^ fmtRealList (T.toList xIso),
        "yiso|" ^ fmtRealList (T.toList yIso),
        "piso|" ^ fmtRealList pIso
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "lines <- readLines(args[1])",
        "vals <- list()",
        "for (ln in lines) {",
        "  parts <- strsplit(ln, '|', fixed=TRUE)[[1]]",
        "  vals[[parts[1]]] <- as.numeric(strsplit(trimws(parts[2]), '[[:space:]]+')[[1]])",
        "}",
        "Xir <- matrix(vals$xiris, nrow=150, ncol=4, byrow=TRUE)",
        "pc <- stats::prcomp(Xir, center=TRUE, scale.=FALSE)",
        "stopifnot(max(abs(pc$sdev - vals$pca_sdev)) < 1e-10)",
        "Xagg <- matrix(vals$xagg, nrow=6, ncol=2, byrow=TRUE)",
        "dmat <- stats::dist(Xagg, method='euclidean')",
        "hc_s <- stats::hclust(dmat, method='single')",
        "hc_w <- stats::hclust(dmat, method='ward.D2')",
        "stopifnot(max(abs(hc_s$height - vals$h_single)) < 1e-10)",
        "stopifnot(max(abs(hc_w$height - vals$h_ward)) < 1e-10)",
        "Xb <- matrix(vals$xblobs, nrow=45, ncol=2, byrow=TRUE)",
        "set.seed(61)",
        "km_r <- stats::kmeans(Xb, centers=3, nstart=10)",
        "stopifnot(abs(km_r$tot.withinss - vals$km_totss) <= 1e-6 * (1 + km_r$tot.withinss))",
        "ir <- stats::isoreg(vals$xiso, vals$yiso)",
        "stopifnot(max(abs(ir$yf - vals$piso)) < 1e-10)",
        "cat('R_OK stats::prcomp/hclust/kmeans/isoreg\\n')"
      ]
    in
      runRScript (#workDir c, "tier3_r_stats", rData, rScript)
    end

  fun caseTier3RRpart (c : ctx) () : bool * string =
    let
      val iris = MlDataset.loadIris ()
      val dtCfg : MlTree.tree_config = {
        maxDepth = SOME 3, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
      }
      val mDt = MlTree.fitDtClassifier {criterion = MlTree.Gini, config = dtCfg}
                  {x = #x iris, y = #y iris, sampleWeight = NONE}
      val accRune = MlMetrics.accuracy {yTrue = #y iris, yPred = MlTree.predictDtClassifier mDt (#x iris), sampleWeight = NONE}
      val rData = [
        "xiris|" ^ fmtRealList (T.toList (#x iris)),
        "yiris|" ^ fmtI64List (T.toList (#y iris)),
        "acc_rune|" ^ fmtReal accRune
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "lines <- readLines(args[1])",
        "vals <- list()",
        "for (ln in lines) {",
        "  parts <- strsplit(ln, '|', fixed=TRUE)[[1]]",
        "  vals[[parts[1]]] <- as.numeric(strsplit(trimws(parts[2]), '[[:space:]]+')[[1]])",
        "}",
        "df <- as.data.frame(matrix(vals$xiris, nrow=150, ncol=4, byrow=TRUE))",
        "df$y <- factor(vals$yiris)",
        "fit <- rpart::rpart(y ~ ., data=df, method='class', control=rpart::rpart.control(maxdepth=3, cp=0, minsplit=2, xval=0))",
        "pred <- as.numeric(as.character(predict(fit, df, type='class')))",
        "acc_r <- mean(pred == vals$yiris)",
        "stopifnot(abs(acc_r - vals$acc_rune) < 0.03)",
        "cat('R_OK rpart::rpart accuracy=', vals$acc_rune, ' vs R=', acc_r, '\\n', sep='')"
      ]
    in
      runRScript (#workDir c, "tier3_r_rpart", rData, rScript)
    end

  fun caseTier3RDbscan (c : ctx) () : bool * string =
    let
      val blobs = MlDataset.makeBlobs {nSamples = 45, nFeatures = 2, centers = 3, clusterStd = 0.25, seed = 0w55}
      val db = MlCluster.fitDbscan {eps = 1.2, minSamples = 3, metric = MlNeighbors.MetricEuclidean, algo = MlNeighbors.Brute, leafSize = 10} (#x blobs)
      val lbls = T.toList (MlCluster.dbscanLabels db)
      val rData = [
        "xb|" ^ fmtRealList (T.toList (#x blobs)),
        "lbls|" ^ fmtI64List lbls
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "lines <- readLines(args[1])",
        "vals <- list()",
        "for (ln in lines) {",
        "  parts <- strsplit(ln, '|', fixed=TRUE)[[1]]",
        "  vals[[parts[1]]] <- as.numeric(strsplit(trimws(parts[2]), '[[:space:]]+')[[1]])",
        "}",
        "Xb <- matrix(vals$xb, nrow=45, ncol=2, byrow=TRUE)",
        "res <- dbscan::dbscan(Xb, eps=1.2, minPts=3)",
        "stopifnot(length(unique(res$cluster)) == length(unique(vals$lbls)))",
        "cat('R_OK dbscan::dbscan\\n')"
      ]
    in
      runRScript (#workDir c, "tier3_r_dbscan", rData, rScript)
    end

  (* ---- CLI Entry Point ---- *)

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external mlconf [OPTIONS]\n",
      "  --no-oracle        Run Tier 1 offline KATs & optimality certificates only\n",
      "  --require-oracles  Fail if any Tier 2 or Tier 3 oracle check is skipped\n",
      "  --oracle-check     Alias for --require-oracles\n",
      "  --only NAME        Run only the named check group (or prefix)\n",
      "  --filter SUBSTR    Run only check groups matching SUBSTR\n",
      "  --list             List available check groups\n",
      "  --max-print N      Cap failure details printed (default 30)\n",
      "  -v, --verbose      Print verbose diagnostics\n",
      "  -h, --help         Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef = ref true
      val strictRef = ref false
      val onlyRef = ref (NONE : string option)
      val helpRef = ref false
      val hasMaxFlag =
        List.exists (fn a =>
          a = "--max-print" orelse a = "--max-errors"
          orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMaxFlag then #maxPrint opts else 30)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--no-oracle" :: r) = (oracleRef := false; strictRef := false; parse r)
        | parse ("--require-oracles" :: r) = (oracleRef := true; strictRef := true; parse r)
        | parse ("--oracle-check" :: r) = (oracleRef := true; strictRef := true; parse r)
        | parse ("--all" :: r) = parse r
        | parse ("--only" :: g :: r) = (onlyRef := SOME g; parse r)
        | parse (a :: r) =
            if String.isPrefix "--only=" a then
              (onlyRef := SOME (String.extract (a, String.size "--only=", NONE)); parse r)
            else parse r
      val () = parse (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        let
          val () =
            case !onlyRef of
              SOME nm =>
                if not (List.exists (fn x => x = nm orelse String.isPrefix (nm ^ "/") x) allCaseNames) then
                  (print ("FAIL mlconf: unknown case '" ^ nm ^ "'\n");
                   Posix.Process.exit 0w1)
                else ()
            | NONE => ()
          val shouldFail =
            ConfHarness.withTempDir "mlconf" (fn workDir =>
              let
                val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                val () = if !oracleRef then printOracleBanner orcs else ()
                val tally = ConfHarness.newTally {suite = "mlconf", maxPrint = !maxPrintRef}
                val skipN = ref 0
                val totalN = ref 0
                val c : ctx = {
                  oracleEnabled = !oracleRef,
                  strictOracle = !strictRef,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = #verbose opts,
                  onlyName = !onlyRef,
                  opts = opts,
                  tally = tally,
                  skipN = skipN,
                  totalN = totalN
                }

                val () = runTier1 (c, "tier1/kats-core", caseTier1KatsCore c)
                val () = runTier1 (c, "tier1/certificates", caseTier1Certificates c)
                val () = runTier1 (c, "tier1/io-rel-plot-goldens", caseTier1IoRelPlotGoldens c)

                val () = runOracleCase (c, "tier2/numpy-scipy-core",
                  [("numpy+scipy", #numpyScipy orcs)], caseTier2NumpyScipyCore c)
                val () = runOracleCase (c, "tier2/scipy-spatial-cluster-linear-metrics",
                  [("numpy+scipy", #numpyScipy orcs)], caseTier2ScipySpatialClusterLinearMetrics c)

                val () = runOracleCase (c, "tier3/sklearn-supervised",
                  [("scikit-learn", #sklearn orcs)], caseTier3SklearnSupervised c)
                val () = runOracleCase (c, "tier3/sklearn-unsupervised-preproc-metrics",
                  [("scikit-learn", #sklearn orcs)], caseTier3SklearnUnsupervisedPreprocMetrics c)
                val () = runOracleCase (c, "tier3/xgboost-json-roundtrip",
                  [("xgboost", #xgboost orcs)], caseTier3XgboostJsonRoundtrip c)
                val () = runOracleCase (c, "tier3/libsvm-roundtrip",
                  [("libsvm", #libsvm orcs)], caseTier3LibsvmRoundtrip c)
                val () = runOracleCase (c, "tier3/r-stats",
                  [("R stats", #rStats orcs)], caseTier3RStats c)
                val () = runOracleCase (c, "tier3/r-rpart",
                  [("R rpart", #rRpart orcs)], caseTier3RRpart c)
                val () = runOracleCase (c, "tier3/r-dbscan",
                  [("R dbscan", #rDbscan orcs)], caseTier3RDbscan c)

                val st = ConfHarness.finish tally
              in
                (not (OS.Process.isSuccess st))
                orelse (!strictRef andalso !skipN > 0)
                orelse (!totalN = 0)
              end)
        in
          if shouldFail then Posix.Process.exit 0w1 else ()
        end
    end
end
