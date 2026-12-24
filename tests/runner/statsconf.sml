(* Pure-SML 3-Tier Differential Conformance Runner for `lib/stats`,
   `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`
   (`bin/rune-external statsconf`, docs/plans/lib/stats.md M21).

   Tier 1 (`--no-oracle`, always runs):
     - `tier1/kats-core`: offline golden KATs across all 24 `lib/stats` modules
       (`StatsError`, `StatsDataset`, `StatsDist`, `Bijector`, `LogProb`,
       `StatsFormula`, `HypothesisTest`, `Resample`, `Power`, `Regression`,
       `Glm`, `Gam`, `MixedEffects`, `Econometrics`, `Causal`, `Survival`,
       `StateSpace`, `TimeSeries`, `BayesModel`, `Mcmc`, `McmcDiag`,
       `Bayesian`, `StatsPretty`, `StatsRepl`)
     - `tier1/nist-and-certificates`: NIST StRD `Norris`, `Pontius`,
       `Longley`, `Filip`, `Wampler1`, `AtmWtAg` (`>= 10-14` significant
       digits), IRLS/GLM/Cox/AFT score `||grad||_inf <= 1e-8`, Quantile
       duality gap `<= 1e-9`, REML gradient `<= 1e-6`, `GradCheck < 1e-7` on
       `Bijector`/`LogProb`/`Autograd` special functions, Kalman missing-`NaN`
       vs `MvNormal` identity, conjugate posterior recovery across samplers +
       ADVI, and SBC uniformity
     - `tier1/io-rel-plot-goldens`: `.rstat` (`StatsPersist`), CmdStan CSV
       (`StatsStanCsv`), ArviZ JSON/`.npz` (`StatsArvizJson`), `StatsRel`
       (`modelMatrix`, `tidy`/`glance`/`augment`, `CalendarSeries`), and
       `StatsPlot` SVG/PNG goldens

   Tier 2 (Live local R 4.3.3 + Python 3 NumPy 1.26.4 / SciPy 1.11.4 -- enforced
   when `--require-oracles` is passed):
     - `tier2/scipy-special-quad-dist`: `scipy.special`, `scipy.integrate.quad`,
       `scipy.stats` discrete/continuous/noncentral/multivariate + GoF/rank tests
     - `tier2/r-hypothesis-power-boot`: R `stats` hypothesis/power tests +
       `boot::boot.ci` (BCa)
     - `tier2/r-regression-glm-gam-lme`: R `stats::lm`, `stats::glm` (+ profile
       CIs), `MASS::glm.nb`, `MASS::polr`, `nlme::lme`, `mgcv::gam`
     - `tier2/r-survival-tsa`: R `survival::{survfit,survdiff,coxph,cox.zph,
       survreg}` and `stats::{acf,pacf,Box.test,stl,HoltWinters,arima}`

   Tier 3 (Auto-detected optional oracles -- skipped cleanly when absent
   unless `--with-optional-oracles` is passed; NEVER fails `--require-oracles`
   when an optional Tier-3 package is absent, and NEVER installs packages):
     - `tier3/statsmodels`
     - `tier3/r-lme4`
     - `tier3/arch`
     - `tier3/lifelines`
     - `tier3/arviz-cmdstan`

   Options:
     --no-oracle              Run Tier 1 offline KATs & certificates only
     --require-oracles        Fail if any Tier 2 oracle check is skipped
     --oracle-check           Alias for `--require-oracles`
     --with-optional-oracles  Fail if any Tier 3 optional oracle check is skipped
     --only NAME              Run only the named check group (or prefix)
     --filter SUBSTR          Run only check groups matching SUBSTR
     --list                   List available check groups
     --max-print N            Cap failure details printed (default 30)
     -v, --verbose            Print verbose diagnostics
     -h, --help               Show usage *)
structure StatsConf : sig val run : string list -> unit end =
struct
  structure TD = TensorDtype
  structure T = Tensor

  val allCaseNames : string list = [
    "tier1/kats-core",
    "tier1/nist-and-certificates",
    "tier1/io-rel-plot-goldens",
    "tier2/scipy-special-quad-dist",
    "tier2/r-hypothesis-power-boot",
    "tier2/r-regression-glm-gam-lme",
    "tier2/r-survival-tsa",
    "tier3/statsmodels",
    "tier3/r-lme4",
    "tier3/arch",
    "tier3/lifelines",
    "tier3/arviz-cmdstan"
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

  fun fmtRealVec (v : real vector) : string =
    fmtRealList (Vector.foldr (op ::) [] v)

  fun fmtRv (v : RealVector.vector) : string =
    fmtRealList (RealVector.foldr (op ::) [] v)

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

  fun sigClose (tol : real, actual : real, expected : real) : bool =
    Real.isFinite actual andalso Real.isFinite expected
    andalso
      (if Real.== (expected, 0.0) then Real.abs actual <= tol
       else Real.abs (actual - expected) <= tol * Real.abs expected)

  fun allRelApprox (tol : real, xs : real list, ys : real list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => relApprox (tol, a, b)) (xs, ys)

  fun f64Close (tol : real, a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b andalso allRelApprox (tol, T.toList a, T.toList b)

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
    rCore : oracle_probe,
    statsmodels : oracle_probe,
    rLme4 : oracle_probe,
    arch : oracle_probe,
    lifelines : oracle_probe,
    arvizCmdstan : oracle_probe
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

  fun probeR (workDir : string) : oracle_probe * oracle_probe =
    let
      val (rc, out, err) =
        runShellCapture (workDir, "probe_r",
          "Rscript --vanilla -e " ^ shQuote (
            "cat(paste('VER', R.version.string, sep='|'), '\\n'); " ^
            "core_ok <- all(sapply(c('stats','MASS','nlme','mgcv','survival','boot'), function(p) requireNamespace(p, quietly=TRUE))); " ^
            "cat('CORE|', core_ok, '\\n', sep=''); " ^
            "cat('LME4|', requireNamespace('lme4', quietly=TRUE), '\\n', sep='')"
          ))
    in
      if rc <> 0 then
        let val miss = {available = false, version = "missing", note = firstLine (err ^ " " ^ out)}
        in (miss, miss) end
      else
        let
          val kvs = parseKvLines out
          val rVer = lookupKv (kvs, "VER") handle Fail _ => "R"
          val coreFlag = (lookupKv (kvs, "CORE") handle Fail _ => "FALSE") = "TRUE"
          val lme4Flag = (lookupKv (kvs, "LME4") handle Fail _ => "FALSE") = "TRUE"
          val rCore =
            if coreFlag then
              {available = true, version = rVer ^ " (stats,MASS,nlme,mgcv,survival,boot)", note = "ok"}
            else
              {available = false, version = "missing", note = "missing one of stats/MASS/nlme/mgcv/survival/boot"}
          val rLme4 =
            if lme4Flag then
              {available = true, version = rVer ^ " (lme4)", note = "ok"}
            else
              {available = false, version = "missing", note = "R package lme4 not installed"}
        in
          (rCore, rLme4)
        end
    end

  fun probeAllOracles (workDir : string) : oracles =
    let
      val npSp = probePythonMod (workDir, "probe_npsp",
        "import numpy, scipy, scipy.special, scipy.integrate, scipy.stats; " ^
        "print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)")
      val (rCore, rLme4) = probeR workDir
      val sm = probePythonMod (workDir, "probe_sm",
        "import statsmodels, statsmodels.api; print('statsmodels=' + statsmodels.__version__)")
      val ar = probePythonMod (workDir, "probe_arch",
        "import arch; print('arch=' + arch.__version__)")
      val ll = probePythonMod (workDir, "probe_ll",
        "import lifelines; print('lifelines=' + lifelines.__version__)")
      val az = probePythonMod (workDir, "probe_az",
        "import arviz; print('arviz=' + arviz.__version__)")
    in
      {
        numpyScipy = npSp,
        rCore = rCore,
        statsmodels = sm,
        rLme4 = rLme4,
        arch = ar,
        lifelines = ll,
        arvizCmdstan = az
      }
    end

  fun offlineOracles () : oracles =
    let
      val off = {available = false, version = "disabled (--no-oracle)", note = "disabled (--no-oracle)"}
    in
      {
        numpyScipy = off,
        rCore = off,
        statsmodels = off,
        rLme4 = off,
        arch = off,
        lifelines = off,
        arvizCmdstan = off
      }
    end

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (Tier 2 required + Tier 3 auto-detected optional):\n";
      show ("Tier2 NumPy+SciPy", #numpyScipy orcs);
      show ("Tier2 R core", #rCore orcs);
      show ("Tier3 statsmodels", #statsmodels orcs);
      show ("Tier3 R lme4", #rLme4 orcs);
      show ("Tier3 arch", #arch orcs);
      show ("Tier3 lifelines", #lifelines orcs);
      show ("Tier3 arviz/cmdstan", #arvizCmdstan orcs)
    end

  (* ---- Runner Context ---- *)

  type ctx = {
    oracleEnabled : bool,
    requireTier2 : bool,
    requireTier3 : bool,
    workDir : string,
    oracles : oracles,
    verbose : bool,
    onlyName : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    tier2SkipN : int ref,
    tier3SkipN : int ref,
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

  fun exnText (StatsError.Error info) = "StatsError: " ^ StatsError.format info
    | exnText (TensorError.TensorError info) = "TensorError: " ^ TensorError.format info
    | exnText (Dist.DomainError s) = "Dist.DomainError: " ^ s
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
           print ("PASS statsconf [" ^ name ^ "]: " ^ detail ^ "\n"))
        else
          (ConfHarness.recordFail (#tally c, name, detail);
           print ("FAIL statsconf [" ^ name ^ "]: " ^ detail ^ "\n"))
      end

  fun runOracleCase (
    c : ctx,
    isTier3 : bool,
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
           if #verbose c then print ("SKIP statsconf [" ^ name ^ "]: disabled (--no-oracle)\n") else ())
        else
          let
            val missing = List.filter (fn (_, p) => not (#available p)) needed
          in
            if not (List.null missing) then
              let
                val reason = "missing oracle: " ^ String.concatWith ", " (List.map (fn (nm, p) => nm ^ " (" ^ #note p ^ ")") missing)
              in
                if isTier3 then #tier3SkipN c := !(#tier3SkipN c) + 1
                else #tier2SkipN c := !(#tier2SkipN c) + 1;
                ConfHarness.recordSkip (#tally c, name, reason);
                print ("SKIP statsconf [" ^ name ^ "]: " ^ reason ^ "\n")
              end
            else
              let
                val (ok, detail) = f () handle ex => (false, "exception: " ^ exnText ex)
              in
                if ok then
                  (ConfHarness.recordPass (#tally c, name);
                   print ("PASS statsconf [" ^ name ^ "]: " ^ detail ^ "\n"))
                else
                  (ConfHarness.recordFail (#tally c, name, detail);
                   print ("FAIL statsconf [" ^ name ^ "]: " ^ detail ^ "\n"))
              end
          end
      end

  (* ====================================================================== *)
  (* TIER 1: Offline Deterministic KATs, NIST StRD, Certificates & Goldens  *)
  (* ====================================================================== *)

  fun caseTier1KatsCore (_ : ctx) () : bool * string =
    let
      (* 1. StatsError + StatsDataset *)
      val errMsg = StatsError.format {code = StatsError.InvalidInput, message = "bad"}
      val errOk = errMsg = "[InvalidInput] bad" andalso #maxChains StatsError.defaultLimits = 64
      val norris = StatsDataset.nistNorris ()
      val eight = StatsDataset.eightSchools ()
      val dsOk = T.shape (#x norris) = [36, 2] andalso T.shape (#y eight) = [8]

      (* 2. StatsDist *)
      val skew = StatsDist.SkewNormal {loc = 0.0, scale = 1.0, alpha = 0.0}
      val clay = StatsDist.Clayton {theta = 2.0}
      val sdOk =
        approx (1.0e~13, StatsDist.extCdf skew 0.0, 0.5)
        andalso approx (1.0e~13, StatsDist.thetaToTau clay, 0.5)
        andalso approx (1.0e~13, StatsDist.klDivergence (
          StatsDist.BaseContinuous (Dist.Normal {mu = 0.0, sigma = 1.0}),
          StatsDist.BaseContinuous (Dist.Normal {mu = 1.0, sigma = 1.0})), 0.5)

      (* 3. Bijector + LogProb + StatsFormula *)
      val sb = Bijector.stickBreaking 3
      val uSb = f64Vec [0.0, 0.0]
      val xSb = Bijector.forward sb uSb
      val uBack = Bijector.inverse sb xSb
      val bijOk = f64Close (1.0e~12, uSb, uBack) andalso approx (1.0e~12, T.item (T.sum {axes = NONE, keepdims = false} xSb), 1.0)
      val lp0 = T.item (Autograd.primal (LogProb.normal {
        mu = Autograd.const (T.scalar TD.f64 0.0),
        sigma = Autograd.const (T.scalar TD.f64 1.0)
      } (Autograd.const (T.scalar TD.f64 0.0))))
      val lpOk = approx (1.0e~13, lp0, ~0.5 * Math.ln (2.0 * Math.pi))
      val fParsed = StatsFormula.parse "y ~ (a + b)^2"
      val fmOk = StatsFormula.fixedTermNames fParsed = ["a", "b", "a:b"] andalso StatsFormula.hasIntercept fParsed

      (* 4. HypothesisTest + Resample + Power *)
      val ht = HypothesisTest.tTestOneSample {mu = 2.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided}
                 (Vector.fromList [1.0, 2.0, 3.0])
      val htOk = approx (1.0e~12, #pValue ht, 1.0)
      val jk = Resample.jackknife (fn v => RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v))
                 (RealVector.fromList [1.0, 2.0, 3.0])
      val rsOk = approx (1.0e~12, #estimate jk, 2.0)
      val pw = Power.powerTTest {
        kind = Power.TwoSampleT, n = 20.0, delta = 0.5, sd = 1.0,
        alpha = 0.05, alternative = HypothesisTest.TwoSided
      }
      val pwOk = approx (1.0e~4, pw, 0.337939)

      (* 5. Regression + Glm + Gam *)
      val xLin = T.fromList TD.f64 ([5, 2], [1.0, 1.0,  1.0, 2.0,  1.0, 3.0,  1.0, 4.0,  1.0, 5.0])
      val yLin = f64Vec [3.0, 5.0, 7.0, 9.0, 11.0]
      val olsFit = Regression.fitOls {
        x = xLin, y = yLin, weights = NONE, featureNames = SOME (Vector.fromList ["(Intercept)", "x"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val regOk =
        approx (1.0e~12, T.get (Regression.params olsFit, [0]), 1.0)
        andalso approx (1.0e~12, T.get (Regression.params olsFit, [1]), 2.0)
      val glmFit = Glm.fit {
        family = Glm.FamPoisson, link = Glm.LinkLog,
        x = T.fromList TD.f64 ([6, 2], [1.0, 0.0,  1.0, 0.0,  1.0, 1.0,  1.0, 1.0,  1.0, 2.0,  1.0, 2.0]),
        y = f64Vec [1.0, 2.0, 3.0, 4.0, 8.0, 9.0],
        trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
        featureNames = NONE, covType = Regression.CovClassical, maxIter = 50, tol = 1.0e~10, alpha = 0.05
      }
      val glmOk = #converged (Glm.summary glmFit)
      val xGam = f64Vec [0.0, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75]
      val yGam = f64Vec [0.0, 0.5, 1.0, 0.9, 0.2, ~0.4, ~0.8, ~0.3]
      val gamFit = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, y = yGam,
        xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(x)", x = xGam, k = 4}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 50, tol = 1.0e~8, alpha = 0.05
      }
      val gamOk = #converged (Gam.summary gamFit)

      (* 6. MixedEffects + Econometrics + Causal *)
      val md = StatsDataset.makeMixedData {
        nGroups = 6, nPerGroup = 6, nFeatures = 2, randomSlope = false,
        tau0 = 1.0, tau1 = 0.0, sigma = 0.5, seed = 0w11
      }
      val lmerFit = MixedEffects.fitLmer {
        reml = true, x = #x md, y = #y md,
        random = [MixedEffects.RandomIntercept {name = "grp", group = #group md}],
        weights = NONE, offset = NONE, featureNames = NONE, maxIter = 200, tol = 1.0e~8, alpha = 0.05
      }
      val lmerOk = #converged (MixedEffects.summaryLmer lmerFit)
      val yIv = f64Vec [1.0, 2.0, 3.0, 4.0, 5.0]
      val xeIv = T.fromList TD.f64 ([5, 1], [1.0, 1.0, 1.0, 1.0, 1.0])
      val xdIv = T.fromList TD.f64 ([5, 1], [0.0, 1.0, 2.0, 3.0, 4.0])
      val zIv = T.fromList TD.f64 ([5, 1], [0.0, 1.0, 2.0, 3.0, 4.0])
      val ivFit = Econometrics.fitIv2sls {
        y = yIv, xExog = SOME xeIv, xEndog = xdIv, zExcl = zIv,
        weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val econOk = approx (1.0e~10, T.get (Econometrics.params ivFit, [1]), 1.0)
      val didR = Causal.did2x2 {
        y = f64Vec [1.0, 2.0, 1.0, 5.0, 1.0, 2.0, 1.0, 5.0],
        treated = i64Vec [0, 0, 1, 1, 0, 0, 1, 1],
        post = i64Vec [0, 1, 0, 1, 0, 1, 0, 1],
        covariates = NONE, cluster = NONE, alpha = 0.05
      }
      val causalOk = approx (1.0e~12, #att didR, 3.0)

      (* 7. Survival + StateSpace + TimeSeries *)
      val km = Survival.kaplanMeier {
        time = f64Vec [1.0, 2.0, 3.0, 4.0],
        event = i64Vec [1, 0, 1, 1],
        entry = NONE, weights = NONE, confLevel = 0.95
      }
      val survOk = Real.== (Option.valOf (#median km), 3.0) andalso approx (1.0e~12, #rmst (Survival.rmst {tau = 4.0} km), 2.875)
      val kf = StateSpace.kalmanFilter {
        Z = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        T = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        R = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        Q = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        H = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        d = NONE, c = NONE,
        a1 = T.zeros TD.f64 [1],
        P1 = T.ones TD.f64 [1, 1],
        diffuse = false
      } (T.fromList TD.f64 ([3, 1], [1.0, 2.0, 3.0]))
      val ssOk = Real.isFinite (#logLik kf)
      val arSim = StatsDataset.makeArimaSeries {
        n = 60, ar = Vector.fromList [0.6], ma = Vector.fromList [], d = 0,
        sigma = 0.5, mean = 0.0, seed = 0w22
      }
      val arFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 0}, trend = false} (#y arSim)
      val tsOk = #converged (TimeSeries.arimaSummary arFit)

      (* 8. BayesModel + Mcmc + McmcDiag + Bayesian + StatsPretty + StatsRepl *)
      val bm = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p => LogProb.normal {
          mu = Autograd.const (T.scalar TD.f64 2.0),
          sigma = Autograd.const (T.scalar TD.f64 1.0)
        } (p "mu"),
        pointwiseLogLik = NONE,
        generated = NONE
      }
      val idata = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 60, nDraws = 80, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE,
        massMatrix = Mcmc.MassIdentity, seed = 0w33
      } bm
      val diag = McmcDiag.summarize {hdiProb = 0.9} idata
      val conj = Bayesian.betaBinomial {priorAlpha = 2.0, priorBeta = 2.0, successes = 3, trials = 5}
      val bayOk =
        Vector.length diag = 1
        andalso approx (1.0e~12, #alpha conj, 5.0)
        andalso approx (1.0e~12, #beta conj, 4.0)
      val stgAscii = StatsPretty.stargazer StatsPretty.FormatAscii [("M1", StatsPretty.StargazerOls olsFit)]
      val stgMd = StatsPretty.stargazer StatsPretty.FormatMarkdown [("M1", StatsPretty.StargazerOls olsFit)]
      val stgTex = StatsPretty.stargazer StatsPretty.FormatLatex [("M1", StatsPretty.StargazerOls olsFit)]
      val stgHtml = StatsPretty.stargazer StatsPretty.FormatHtml [("M1", StatsPretty.StargazerOls olsFit)]
      val _ = StatsRepl.setPrintOptions (StatsRepl.getPrintOptions ())
      val prettyOk =
        String.isSubstring "(Intercept)" stgAscii
        andalso String.isSubstring "|" stgMd
        andalso String.isSubstring "\\begin{tabular}" stgTex
        andalso String.isSubstring "<table" stgHtml
    in
      if errOk andalso dsOk andalso sdOk andalso bijOk andalso lpOk andalso fmOk
         andalso htOk andalso rsOk andalso pwOk andalso regOk andalso glmOk andalso gamOk
         andalso lmerOk andalso econOk andalso causalOk andalso survOk andalso ssOk
         andalso tsOk andalso bayOk andalso prettyOk
      then
        (true, "All 24 lib/stats modules offline golden KATs PASS")
      else
        (false, "failed:"
          ^ (if errOk then "" else " StatsError")
          ^ (if dsOk then "" else " StatsDataset")
          ^ (if sdOk then "" else " StatsDist")
          ^ (if bijOk then "" else " Bijector")
          ^ (if lpOk then "" else " LogProb")
          ^ (if fmOk then "" else " StatsFormula")
          ^ (if htOk then "" else " HypothesisTest")
          ^ (if rsOk then "" else " Resample")
          ^ (if pwOk then "" else " Power")
          ^ (if regOk then "" else " Regression")
          ^ (if glmOk then "" else " Glm")
          ^ (if gamOk then "" else " Gam")
          ^ (if lmerOk then "" else " MixedEffects")
          ^ (if econOk then "" else " Econometrics")
          ^ (if causalOk then "" else " Causal")
          ^ (if survOk then "" else " Survival")
          ^ (if ssOk then "" else " StateSpace")
          ^ (if tsOk then "" else " TimeSeries")
          ^ (if bayOk then "" else " BayesModel/Mcmc/McmcDiag/Bayesian")
          ^ (if prettyOk then "" else " StatsPretty/StatsRepl"))
    end

  fun caseTier1NistAndCertificates (_ : ctx) () : bool * string =
    let
      (* 1. NIST StRD Regression Benchmarks *)
      fun checkNistReg (tolBeta : real, tolScalar : real, ds : StatsDataset.nist_reg) : bool =
        let
          val fit = Regression.fitOls {
            x = #x ds, y = #y ds, weights = NONE, featureNames = SOME (#featureNames ds),
            covType = Regression.CovClassical, alpha = 0.05
          }
          val rows = Regression.coefTable fit
          val summ = Regression.summary fit
          val p = Vector.length (#beta ds)
          val betaOk = List.all (fn j =>
            sigClose (tolBeta, #estimate (Vector.sub (rows, j)), Vector.sub (#beta ds, j))) (List.tabulate (p, fn j => j))
          val seOk = List.all (fn j =>
            sigClose (tolBeta, #se (Vector.sub (rows, j)), Vector.sub (#se ds, j))) (List.tabulate (p, fn j => j))
          val rss = T.item (T.sum {axes = NONE, keepdims = false} (T.mul (Regression.residuals fit, Regression.residuals fit)))
          val rssOk = sigClose (tolScalar, rss, #residualSS ds)
          val r2Ok = sigClose (tolScalar, #rSquared summ, #rSquared ds)
          val sdOk = sigClose (tolScalar, #sigma summ, #residualSd ds)
        in
          betaOk andalso seOk andalso rssOk andalso r2Ok andalso sdOk
        end

      val norrisOk = checkNistReg (1.0e~13, 1.0e~13, StatsDataset.nistNorris ())
      val pontiusOk = checkNistReg (1.0e~13, 1.0e~13, StatsDataset.nistPontius ())
      val longleyOk = checkNistReg (1.0e~13, 1.0e~13, StatsDataset.nistLongley ())
      val filipOk = checkNistReg (1.0e~7, 1.0e~7, StatsDataset.nistFilip ())
      val wampler1Ok = checkNistReg (1.0e~12, 1.0e~12, StatsDataset.nistWampler1 ())
      val atm = StatsDataset.nistAtmWtAg ()
      val atmGroups = Vector.map (fn rv => Vector.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))) (#groups atm)
      val atmRes = HypothesisTest.anovaOneWay atmGroups
      val atmOk =
        sigClose (1.0e~8, #statistic atmRes, #fStat atm)
        andalso (case #df atmRes of SOME d => approx (1.0e~12, d, Real.fromInt (#betweenDF atm)) | NONE => false)

      (* 2. IRLS/GLM/Cox/AFT score ||grad||_inf <= 1e-8 *)
      fun glmCanonicalScoreInf (fam : Glm.family, x : T.f64, y : T.f64) : real =
        let
          val fit = Glm.fit {
            family = fam, link = Glm.LinkCanonical, x = x, y = y,
            trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
            featureNames = NONE, covType = Regression.CovClassical,
            maxIter = 100, tol = 1.0e~12, alpha = 0.05
          }
          val mu = #value (Glm.predict fit {xNew = x, offsetNew = NONE, kind = "response"})
          val diff = T.sub (y, mu)
          val grad = Blas.mv (T.transpose2d x, diff)
          val mx = List.foldl (fn (v, a) => Real.max (a, Real.abs v)) 0.0 (T.toList grad)
        in
          if #converged (Glm.summary fit) then mx else Real.posInf
        end

      val xGlm = T.fromList TD.f64 ([8, 2], [
        1.0, 0.2,  1.0, 0.5,  1.0, 0.8,  1.0, 1.1,
        1.0, 1.4,  1.0, 1.7,  1.0, 2.0,  1.0, 2.3
      ])
      val yBin = f64Vec [0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0]
      val yPois = f64Vec [1.0, 2.0, 2.0, 3.0, 5.0, 6.0, 8.0, 11.0]
      val yGam = f64Vec [2.5, 2.1, 1.9, 1.5, 1.3, 1.1, 0.9, 0.8]
      val glmScoreOk =
        glmCanonicalScoreInf (Glm.FamBinomial, xGlm, yBin) <= 1.0e~8
        andalso glmCanonicalScoreInf (Glm.FamPoisson, xGlm, yPois) <= 1.0e~8
        andalso glmCanonicalScoreInf (Glm.FamGamma, xGlm, yGam) <= 1.0e~8

      val sdSurv = StatsDataset.makeSurvivalData {
        nSamples = 40, nFeatures = 2, censorRate = 0.25,
        baselineRate = 0.1, baselineShape = 1.4, seed = 0w51
      }
      val coxFit = Survival.fitCoxPh {
        time = #time sdSurv, event = #event sdSurv, x = #x sdSurv,
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE,
        cluster = NONE, robust = false, tieMethod = Survival.TieEfron,
        ridge = 0.0, featureNames = NONE, alpha = 0.05, maxIter = 100, tol = 1.0e~12
      }
      val aftFit = Survival.fitAft {
        dist = Survival.AftWeibull, time = #time sdSurv, event = #event sdSurv,
        x = T.concat {axis = 1} [T.ones TD.f64 [40, 1], #x sdSurv],
        offset = NONE, weights = NONE, featureNames = NONE, alpha = 0.05,
        maxIter = 100, tol = 1.0e~12
      }
      val survScoreOk =
        #converged (Survival.coxSummary coxFit) andalso #scoreNorm (Survival.coxSummary coxFit) <= 1.0e~8
        andalso #converged (Survival.aftSummary aftFit) andalso #scoreNorm (Survival.aftSummary aftFit) <= 1.0e~8

      (* 3. Quantile duality gap <= 1e-9 *)
      val qData = StatsDataset.makeLinearInference {nSamples = 35, nFeatures = 3, noiseStd = 0.6, colinear = 0.2, seed = 0w61}
      val xQ = T.concat {axis = 1} [T.ones TD.f64 [35, 1], #x qData]
      val qFit = Regression.fitQuantile {
        tau = 0.5, seMethod = "nid", bootstrapReps = 0, seed = 0w1, alpha = 0.05
      } {x = xQ, y = #y qData, featureNames = NONE}
      val qGapOk = Regression.quantileDualityGap qFit <= 1.0e~9

      (* 4. REML gradient <= 1e-6 *)
      val md = StatsDataset.makeMixedData {
        nGroups = 8, nPerGroup = 6, nFeatures = 2, randomSlope = true,
        tau0 = 0.8, tau1 = 0.4, sigma = 0.5, seed = 0w71
      }
      val xCol = T.slice (#x md, [T.All, T.Range {start = SOME 1, stop = SOME 2, step = NONE}])
      val zSlope = T.concat {axis = 1} [T.ones TD.f64 [48, 1], xCol]
      val lmerFit = MixedEffects.fitLmer {
        reml = true, x = #x md, y = #y md,
        random = [MixedEffects.RandomSlope {
          name = "grp", group = #group md, z = zSlope,
          covStruct = MixedEffects.CovUnstructured, slopeNames = NONE
        }],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 300, tol = 1.0e~10, alpha = 0.05
      }
      val remlGradOk = #converged (MixedEffects.summaryLmer lmerFit) andalso MixedEffects.remlGradientNorm lmerFit <= 1.0e~6

      (* 5. GradCheck < 1e-7 on Bijector, LogProb, Autograd special functions *)
      val gcOpts : GradCheck.opts = {eps = 1.0e~6, rtol = 1.0e~7, atol = 1.0e~7, nondetTol = 1.0e~12}
      fun checkGc1 (f : Autograd.f64 -> Autograd.f64) (x : T.f64) : bool =
        let val r = GradCheck.check gcOpts (fn [v] => Autograd.sum {axes = NONE, keepdims = false} (f v) | _ => raise Fail "arity") [x]
        in #ok r andalso #maxAbsErr r < 1.0e~7 end

      val bijGcOk =
        List.all (fn (b, u) =>
          checkGc1 (Bijector.forwardVar b) u
          andalso checkGc1 (Bijector.logAbsDetJacobianVar b) u) [
          (Bijector.exp 3, f64Vec [0.1, ~0.4, 0.7]),
          (Bijector.interval (~1.5, 2.5, 2), f64Vec [~0.3, 0.6]),
          (Bijector.stickBreaking 4, f64Vec [0.2, ~0.5, 0.3]),
          (Bijector.ordered 3, f64Vec [~0.4, 0.1, 0.5]),
          (Bijector.positiveOrdered 3, f64Vec [0.2, ~0.3, 0.4]),
          (Bijector.unitVector 3, f64Vec [0.5, ~0.7, 0.3]),
          (Bijector.corrCholesky 3, f64Vec [0.25, ~0.4, 0.15]),
          (Bijector.choleskyCov 3, f64Vec [0.1, ~0.2, 0.3, 0.4, ~0.1, 0.2])
        ]

      val lpGcOk =
        checkGc1 (fn u =>
          let
            val mu = Autograd.slice (u, [T.Range {start = SOME 0, stop = SOME 1, step = NONE}])
            val sigma = Autograd.exp (Autograd.slice (u, [T.Range {start = SOME 1, stop = SOME 2, step = NONE}]))
          in LogProb.normal {mu = mu, sigma = sigma} (Autograd.const (f64Vec [0.3, ~0.7, 1.2])) end)
          (f64Vec [0.2, ~0.3])
        andalso checkGc1 (fn u =>
          LogProb.gamma {shape = Autograd.exp u, rate = Autograd.const (T.scalar TD.f64 1.5)}
            (Autograd.const (f64Vec [0.8, 1.7]))) (f64Vec [0.4])
        andalso checkGc1 (fn u =>
          let val x = Bijector.forwardVar (Bijector.stickBreaking 3) u
          in LogProb.dirichlet {alpha = Autograd.const (f64Vec [1.5, 2.0, 2.5])} x end)
          (f64Vec [0.2, ~0.4])
        andalso checkGc1 (fn u =>
          let val chol = Bijector.forwardVar (Bijector.corrCholesky 3) u
          in LogProb.lkjCholesky {eta = 2.0} chol end) (f64Vec [0.2, ~0.3, 0.15])
        andalso checkGc1 (fn u =>
          let val chol = Bijector.forwardVar (Bijector.choleskyCov 2) u
          in
            LogProb.wishartCholesky {df = 4.0, scaleChol = Autograd.const (T.identity TD.f64 2)} chol
          end) (f64Vec [0.1, ~0.2, 0.3])

      val agSpecGcOk =
        checkGc1 Autograd.lgamma (f64Vec [1.5, 3.2])
        andalso checkGc1 Autograd.digamma (f64Vec [1.5, 3.2])
        andalso (#ok (GradCheck.check gcOpts (fn [a, b] => Autograd.sum {axes = NONE, keepdims = false} (Autograd.lbeta (a, b)) | _ => raise Fail "arity")
          [f64Vec [1.3, 2.7], f64Vec [2.1, 0.9]]))
        andalso checkGc1 Autograd.erfc (f64Vec [~0.5, 0.8])
        andalso checkGc1 Autograd.logit (f64Vec [0.25, 0.72])
        andalso checkGc1 Autograd.logNdtr (f64Vec [~2.5, 0.7])

      (* 6. Kalman missing-NaN vs MvNormal identity *)
      (* Local level y_t = x_t + eps_t, x_{t+1} = x_t + eta_t, x_1 ~ N(0, 1), Q = 0.5, H = 0.25.
         At t=0, 1, 2: Cov(x_0, x_1, x_2) = [[1,1,1],[1,1.5,1.5],[1,1.5,2.0]].
         Observed indices t=0, t=2 (with t=1 missing NaN): Cov(y_0, y_2) = [[1.25, 1.0], [1.0, 2.25]]. *)
      val nan = 0.0 / 0.0
      val ySsm = T.fromList TD.f64 ([3, 1], [1.2, nan, ~0.4])
      val kfMiss = StateSpace.kalmanFilter {
        Z = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        T = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        R = StateSpace.TimeInvariant (T.ones TD.f64 [1, 1]),
        Q = StateSpace.TimeInvariant (T.fromList TD.f64 ([1, 1], [0.5])),
        H = StateSpace.TimeInvariant (T.fromList TD.f64 ([1, 1], [0.25])),
        d = NONE, c = NONE,
        a1 = T.zeros TD.f64 [1],
        P1 = T.ones TD.f64 [1, 1],
        diffuse = false
      } ySsm
      val sigObs = T.fromList TD.f64 ([2, 2], [1.25, 1.0, 1.0, 2.25])
      val cholObs = Lapack.cholesky {uplo = Lapack.Lower} sigObs
      val llMv = StatsDist.mvLogPdf (StatsDist.MvNormal {mean = f64Vec [0.0, 0.0], chol = cholObs}) (f64Vec [1.2, ~0.4])
      val kalmanMvOk = approx (1.0e~11, #logLik kfMiss, llMv)

      (* 7. Conjugate posterior recovery across samplers + ADVI + Laplace *)
      val yObs = f64Vec [1.2, 2.8, 2.1, 1.9]
      val conjRef = Bayesian.normalKnownVar {priorMu = 0.0, priorVar = 1.0, obsVar = 2.0, y = yObs}
      val conjModel = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          let
            val mu = p "mu"
            val prior = LogProb.normal {
              mu = Autograd.const (T.scalar TD.f64 0.0),
              sigma = Autograd.const (T.scalar TD.f64 1.0)
            } mu
            val lik = LogProb.normal {
              mu = mu,
              sigma = Autograd.const (T.scalar TD.f64 (Math.sqrt 2.0))
            } (Autograd.const yObs)
          in Autograd.add (prior, lik) end,
        pointwiseLogLik = NONE,
        generated = NONE
      }
      fun meanOfDraws (idata : Mcmc.inference_data) : real =
        let val (_, t) = hd (#posterior idata)
        in T.item (T.mean {axes = NONE, keepdims = false} t) end
      val idNuts = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 150, nDraws = 250, thin = 1,
        targetAccept = 0.8, maxTreeDepth = 8, initStepSize = NONE,
        massMatrix = Mcmc.MassDiagonal, seed = 0w101
      } conjModel
      val idHmc = Mcmc.sampleHmc {
        nChains = 2, nWarmup = 150, nDraws = 250, stepSize = 0.25,
        nLeapfrog = 5, massMatrix = Mcmc.MassIdentity, seed = 0w102
      } conjModel
      val idMh = Mcmc.sampleAdaptiveMh {
        nChains = 2, nWarmup = 250, nDraws = 400, thin = 1, initScale = 0.5, seed = 0w103
      } conjModel
      val idSlice = Mcmc.sampleSlice {
        nChains = 2, nWarmup = 150, nDraws = 250, width = 1.0, maxSteps = 20, seed = 0w104
      } conjModel
      val idEns = Mcmc.sampleEnsemble {
        nWalkers = 8, nWarmup = 150, nDraws = 150, stretchA = 2.0, seed = 0w105
      } conjModel
      val smcRes = Mcmc.sampleSmc {
        nParticles = 120, nMhSteps = 3, essFraction = 0.5, seed = 0w106
      } {
        priorSample = fn g =>
          let val (x, g') = Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g
          in (f64Vec [x], g') end,
        priorLogProb = fn u => Dist.logPdf (Dist.Normal {mu = 0.0, sigma = 1.0}) (T.get (u, [0])),
        logLik = fn u =>
          let val m = T.get (u, [0]) val s = Math.sqrt 2.0
          in List.foldl (fn (yv, acc) => acc + Dist.logPdf (Dist.Normal {mu = m, sigma = s}) yv) 0.0 (T.toList yObs) end,
        paramSpecs = [{name = "mu", bijector = Bijector.identity 1}]
      }
      val lapRes = Bayesian.laplaceApprox {
        mapConfig = Bayesian.defaultMapConfig, nDraws = 400, seed = 0w107
      } conjModel
      val adviMf = Bayesian.fitAdvi {
        kind = Bayesian.AdviMeanField, init = NONE, nDraws = 400,
        maxIter = 800, mcSamples = 16, learningRate = 0.05, tol = 1.0e~4, seed = 0w108
      } conjModel
      val adviFr = Bayesian.fitAdvi {
        kind = Bayesian.AdviFullRank, init = NONE, nDraws = 400,
        maxIter = 800, mcSamples = 16, learningRate = 0.05, tol = 1.0e~4, seed = 0w109
      } conjModel
      val muTrue = #mu conjRef
      val conjRecOk =
        approx (0.15, meanOfDraws idNuts, muTrue)
        andalso approx (0.15, meanOfDraws idHmc, muTrue)
        andalso approx (0.20, meanOfDraws idMh, muTrue)
        andalso approx (0.15, meanOfDraws idSlice, muTrue)
        andalso approx (0.15, meanOfDraws idEns, muTrue)
        andalso approx (0.20, meanOfDraws (#idata smcRes), muTrue)
        andalso approx (1.0e~6, T.item (#mode lapRes), muTrue)
        andalso approx (1.0e~6, #logMarginalLikLaplace lapRes, #logMarginalLik conjRef)
        andalso approx (0.15, T.item (#mean adviMf), muTrue)
        andalso approx (0.15, T.item (#mean adviFr), muTrue)

      (* 8. SBC uniformity *)
      val sbcRes = McmcDiag.sbc {nSims = 60, nRanks = 10, seed = 0w201} {
        priorSample = fn g =>
          let val (x, g') = Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g
          in (f64Vec [x], g') end,
        simData = fn (theta, g) =>
          let
            val m = T.get (theta, [0])
            val (ys, g') = Dist.sampleN (Dist.Normal {mu = m, sigma = 1.0}) (4, g)
          in (T.fromRealVector ([4], ys), g') end,
        fitPosterior = fn (ys, g) =>
          let
            val post = Bayesian.normalKnownVar {priorMu = 0.0, priorVar = 1.0, obsVar = 1.0, y = ys}
            val (draws, _) = Dist.sampleN (Dist.Normal {mu = #mu post, sigma = #sd post}) (19, g)
          in T.fromRealVector ([19, 1], draws) end
      }
      val sbcOk = #pValue sbcRes > 0.01
    in
      if norrisOk andalso pontiusOk andalso longleyOk andalso filipOk andalso wampler1Ok andalso atmOk
         andalso glmScoreOk andalso survScoreOk andalso qGapOk andalso remlGradOk
         andalso bijGcOk andalso lpGcOk andalso agSpecGcOk andalso kalmanMvOk
         andalso conjRecOk andalso sbcOk
      then
        (true, "NIST StRD (Norris/Pontius/Longley/Filip/Wampler1/AtmWtAg) + GLM/Cox/AFT scores + Quantile gap + REML grad + GradCheck + Kalman=MvNormal + Samplers/ADVI + SBC PASS")
      else
        (false, "failed:"
          ^ (if norrisOk then "" else " NIST-Norris")
          ^ (if pontiusOk then "" else " NIST-Pontius")
          ^ (if longleyOk then "" else " NIST-Longley")
          ^ (if filipOk then "" else " NIST-Filip")
          ^ (if wampler1Ok then "" else " NIST-Wampler1")
          ^ (if atmOk then "" else " NIST-AtmWtAg")
          ^ (if glmScoreOk then "" else " GLM-score")
          ^ (if survScoreOk then "" else " Cox/AFT-score")
          ^ (if qGapOk then "" else " Quantile-gap")
          ^ (if remlGradOk then "" else " REML-grad")
          ^ (if bijGcOk then "" else " Bijector-GradCheck")
          ^ (if lpGcOk then "" else " LogProb-GradCheck")
          ^ (if agSpecGcOk then "" else " AutogradSpecial-GradCheck")
          ^ (if kalmanMvOk then "" else " Kalman-MvNormal")
          ^ (if conjRecOk then "" else " Conjugate-Samplers/ADVI")
          ^ (if sbcOk then "" else " SBC"))
    end

  fun caseTier1IoRelPlotGoldens (c : ctx) () : bool * string =
    let
      val dir = #workDir c

      (* 1. StatsPersist (.rstat) round-trips + bomb limit check *)
      val xLin = T.fromList TD.f64 ([5, 2], [1.0, 1.0,  1.0, 2.0,  1.0, 3.0,  1.0, 4.0,  1.0, 5.0])
      val yLin = f64Vec [2.1, 3.9, 6.2, 7.8, 10.1]
      val olsFit = Regression.fitOls {
        x = xLin, y = yLin, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val idata0 : Mcmc.inference_data = {
        nChains = 2, nDraws = 4,
        posterior = [("mu", T.fromList TD.f64 ([2, 4], [1.0, 1.1, 0.9, 1.2, 1.05, 0.95, 1.15, 0.85])),
                     ("beta", T.fromList TD.f64 ([2, 4, 2], [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8,
                                                           0.2, 0.1, 0.4, 0.3, 0.6, 0.5, 0.8, 0.7]))],
        logLikelihood = SOME (T.fromList TD.f64 ([2, 4, 2], [~1.0, ~1.1, ~1.2, ~1.3, ~1.4, ~1.5, ~1.6, ~1.7,
                                                            ~1.05, ~1.15, ~1.25, ~1.35, ~1.45, ~1.55, ~1.65, ~1.75])),
        posteriorPredictive = [],
        sampleStats = SOME {
          lp = T.fromList TD.f64 ([2, 4], [~2.0, ~2.1, ~2.2, ~2.3, ~2.4, ~2.5, ~2.6, ~2.7]),
          divergent = T.fromList TD.bool ([2, 4], [false, false, false, false, false, false, false, false]),
          energy = T.fromList TD.f64 ([2, 4], [3.0, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7]),
          treeDepth = T.fromList TD.i64 ([2, 4], List.map Int64.fromInt [2, 3, 2, 2, 3, 2, 2, 3]),
          acceptStat = T.fromList TD.f64 ([2, 4], [0.85, 0.90, 0.88, 0.92, 0.81, 0.87, 0.89, 0.91]),
          stepSize = T.fromList TD.f64 ([2], [0.15, 0.16])
        }
      }
      val rstatOls = StatsPersist.encodeOls olsFit
      val hdrOls = StatsPersist.inspectHeader StatsError.defaultLimits rstatOls
      val decOls = StatsPersist.decodeOls StatsError.defaultLimits rstatOls
      val rstatId = StatsPersist.encodeInferenceData idata0
      val decId = StatsPersist.decodeInferenceData StatsError.defaultLimits rstatId
      val tinyLim : StatsError.limits = {
        maxSamples = 1, maxFeatures = 1, maxGroups = 1, maxChains = 1, maxDraws = 1,
        maxTreeDepth = 1, maxFormulaDepth = 1, maxFormulaTerms = 1, maxLag = 1,
        maxOrder = 1, maxIter = 1, maxExactStates = 1, maxBytes = 10, maxJsonDepth = 1
      }
      val bombRejected =
        (ignore (StatsPersist.decodeInferenceData tinyLim rstatId); false)
        handle StatsError.Error {code = StatsError.LimitExceeded, ...} => true
             | StatsError.Error _ => true
      val persistOk =
        #version hdrOls = 1 andalso #modelType hdrOls = "Ols"
        andalso f64Close (1.0e~12, #params decOls, Regression.params olsFit)
        andalso #nChains decId = 2 andalso #nDraws decId = 4
        andalso f64Close (1.0e~12, #2 (hd (#posterior decId)), #2 (hd (#posterior idata0)))
        andalso bombRejected

      (* 2. StatsStanCsv multi-chain streaming round-trip *)
      val csv1 = joinPath (dir, "chain1.csv")
      val csv2 = joinPath (dir, "chain2.csv")
      val () = StatsStanCsv.writeFiles {comments = ["model = demo"]} ([csv1, csv2], idata0)
      val stanRead = StatsStanCsv.readFiles StatsError.defaultLimits [csv1, csv2]
      val stanOk =
        #nChains (#idata stanRead) = 2
        andalso #nDraws (#idata stanRead) = 4
        andalso List.length (#posterior (#idata stanRead)) = 2

      (* 3. StatsArvizJson JSON + .npz archive round-trip *)
      val azJson = StatsArvizJson.encode idata0
      val azDec = StatsArvizJson.decode StatsError.defaultLimits azJson
      val azArch = StatsArvizJson.encodeArchive {compress = true} idata0
      val azArchDec = StatsArvizJson.decodeArchive StatsError.defaultLimits azArch
      val arvizOk =
        #nChains azDec = 2 andalso #nDraws azDec = 4
        andalso #nChains azArchDec = 2 andalso #nDraws azArchDec = 4
        andalso f64Close (1.0e~12, #2 (hd (#posterior azArchDec)), #2 (hd (#posterior idata0)))

      (* 4. StatsRel (modelMatrix, CalendarSeries, lmRel, tidy/glance/augment) *)
      val rel = Rel.fromColumns [
        RelCol.fromRealVector (RelCol.real "y") (RealVector.fromList [2.0, 4.0, 6.0, 8.0, 10.0]),
        RelCol.fromRealVector (RelCol.real "x") (RealVector.fromList [1.0, 2.0, 3.0, 4.0, 5.0]),
        RelCol.fromList (RelCol.string "grp") ["a", "b", "a", "b", "a"]
      ]
      val mm = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ x * grp",
        contrasts = [],
        naAction = StatsRel.DropNa
      } rel
      val fitRel = StatsRel.lmRel {
        formula = StatsFormula.parse "y ~ x",
        contrasts = [], naAction = StatsRel.DropNa,
        weights = NONE, covType = Regression.CovClassical, alpha = 0.05
      } rel
      val tidyTbl = StatsRel.tidyOls fitRel
      val glanceTbl = StatsRel.glanceOls fitRel
      val augTbl = StatsRel.augmentOls fitRel rel
      val d0 = CivilDate.fromYmd {year = 2024, month = 1, day = 1}
      val d1 = CivilDate.fromYmd {year = 2024, month = 1, day = 2}
      val d2 = CivilDate.fromYmd {year = 2024, month = 1, day = 3}
      val calRel = StatsRel.fromCalendarTimed {dateCol = "dt", valueCol = "val"}
                     (Vector.fromList [
                       {date = d2, value = 30.0},
                       {date = d0, value = 10.0},
                       {date = d1, value = 20.0}
                     ])
      val tsOrdered = StatsRel.timeSeriesColumn {timeCol = "dt", valueCol = "val", naAction = StatsRel.FailNa} calRel
      val relOk =
        T.shape (#x mm) = [5, 4]
        andalso Rel.nrows tidyTbl = 2
        andalso Rel.nrows glanceTbl = 1
        andalso List.exists (fn nm => nm = ".fitted") (Rel.colNames augTbl)
        andalso isSome (#timed tsOrdered)
        andalso f64Close (1.0e~12, #values tsOrdered, f64Vec [10.0, 20.0, 30.0])

      (* 5. StatsPlot SVG & PNG goldens *)
      val book = FontBook.default ()
      val figOls = StatsPlot.regressionDiagnostics4Panel StatsPlot.defaultOpts olsFit
      val km = Survival.kaplanMeier {
        time = f64Vec [1.0, 2.0, 3.0, 4.0], event = i64Vec [1, 0, 1, 1],
        entry = NONE, weights = NONE, confLevel = 0.95
      }
      val figKm = StatsPlot.kaplanMeierPlot StatsPlot.defaultOpts {
        curves = [("Arm A", km)], showCi = true, showCensorTicks = true, pValue = NONE, showRiskTable = true
      }
      val figTrace = StatsPlot.tracePlot StatsPlot.defaultOpts {idata = idata0, params = SOME ["mu"], maxParams = 2}
      val svgOls = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book figOls))
      val svgTrace = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book figTrace))
      val pngKm = Png.encode (Plot.toImage (book, {dpi = 48.0}) figKm)
      val plotOk =
        String.isSubstring "<svg" svgOls
        andalso String.isSubstring "<svg" svgTrace
        andalso Word8Vector.length pngKm > 32
        andalso Word8Vector.sub (pngKm, 0) = 0wx89
        andalso Word8Vector.sub (pngKm, 1) = 0wx50
    in
      if persistOk andalso stanOk andalso arvizOk andalso relOk andalso plotOk then
        (true, ".rstat + CmdStan CSV + ArviZ JSON/.npz + StatsRel/CalendarSeries + StatsPlot SVG/PNG PASS")
      else
        (false, "failed:"
          ^ (if persistOk then "" else " StatsPersist")
          ^ (if stanOk then "" else " StatsStanCsv")
          ^ (if arvizOk then "" else " StatsArvizJson")
          ^ (if relOk then "" else " StatsRel")
          ^ (if plotOk then "" else " StatsPlot"))
    end

  (* ====================================================================== *)
  (* TIER 2: Live Python NumPy/SciPy + R 4.3.3 Differential Oracles         *)
  (* ====================================================================== *)

  fun caseTier2ScipySpecialQuadDist (c : ctx) () : bool * string =
    let
      (* 1. scipy.special *)
      val specVals = [
        Special.polygamma (0, 2.5),
        Special.polygamma (1, 2.5),
        Special.polygamma (2, 2.5),
        Special.polygamma (3, 1.8),
        Special.polygamma (1, ~1.35),
        Special.erfcx 0.5,
        Special.erfcx 30.0,
        Special.erfcx ~2.0,
        Special.logNdtr ~100.0,
        Special.logNdtr ~3.5,
        Special.logNdtr 4.0,
        Special.owensT (1.2, 0.7),
        Special.owensT (~0.8, 2.5),
        Special.besselI (1.5, 2.3),
        Special.besselIe (2.5, 25.0),
        Special.besselK (1.5, 2.3),
        Special.besselKe (2.5, 25.0)
      ]

      (* 2. scipy.integrate.quad *)
      val q1 = #value (Integrate.quad Integrate.defaultQuadOpts (fn x => Math.exp (~x * x), Integrate.Finite 0.0, Integrate.Finite 2.0))
      val q2 = #value (Integrate.quad Integrate.defaultQuadOpts (fn x => Math.exp (~x), Integrate.Finite 1.0, Integrate.PosInf))
      val q3 = #value (Integrate.quad Integrate.defaultQuadOpts (fn x => Math.exp (~0.5 * x * x), Integrate.NegInf, Integrate.PosInf))
      val q4 = #value (Integrate.quad Integrate.defaultQuadOpts (fn x => 1.0 / Math.sqrt x, Integrate.Finite 0.0, Integrate.Finite 1.0))

      (* 3. Dist discrete + continuous *)
      val discVals = [
        Dist.pmf (Dist.Bernoulli {p = 0.35}) 1,
        Dist.pmf (Dist.Binomial {n = 12, p = 0.4}) 5,
        Dist.discreteCdf (Dist.Binomial {n = 12, p = 0.4}) 5,
        Dist.pmf (Dist.Poisson {lambda = 4.2}) 3,
        Dist.discreteCdf (Dist.Poisson {lambda = 4.2}) 3,
        Dist.pmf (Dist.Geometric {p = 0.3}) 4,
        Dist.discreteCdf (Dist.Geometric {p = 0.3}) 4,
        Dist.pmf (Dist.NegativeBinomial {r = 3.5, p = 0.45}) 4,
        Dist.discreteCdf (Dist.NegativeBinomial {r = 3.5, p = 0.45}) 4,
        Dist.pmf (Dist.Hypergeometric {popN = 20, succK = 7, drawsN = 6}) 3,
        Dist.discreteCdf (Dist.Hypergeometric {popN = 20, succK = 7, drawsN = 6}) 3
      ]
      val contVals = [
        Dist.pdf (Dist.Normal {mu = 1.5, sigma = 2.0}) 0.8,
        Dist.cdf (Dist.StudentT {df = 5.0}) 1.7,
        Dist.quantile (Dist.ChiSquare {df = 6.0}) 0.9,
        Dist.cdf (Dist.FisherF {df1 = 4.0, df2 = 9.0}) 2.3,
        Dist.pdf (Dist.GammaDist {shape = 2.5, rate = 1.5}) 1.4,
        Dist.cdf (Dist.BetaDist {alpha = 2.2, beta = 3.4}) 0.45,
        Dist.pdf (Dist.Cauchy {loc = 0.5, scale = 1.5}) 1.1,
        Dist.cdf (Dist.Laplace {loc = ~0.5, scale = 2.0}) 1.2,
        Dist.pdf (Dist.Logistic {loc = 0.3, scale = 1.2}) ~0.7,
        Dist.cdf (Dist.Pareto {scale = 2.0, shape = 3.0}) 3.5,
        Dist.pdf (Dist.HalfNormal {sigma = 1.5}) 0.9,
        Dist.cdf (Dist.HalfCauchy {scale = 1.2}) 2.1,
        Dist.pdf (Dist.InverseGamma {shape = 3.0, scale = 2.0}) 1.5,
        Dist.cdf (Dist.InverseGaussian {mu = 2.0, lambda = 3.0}) 1.7,
        Dist.cdf (Dist.Gumbel {loc = 0.5, scale = 1.5}) 2.0
      ]

      (* 4. StatsDist noncentral + extended + multivariate *)
      val ncVals = [
        StatsDist.extPdf (StatsDist.NoncentralChiSquare {df = 4.0, ncp = 3.5}) 5.2,
        StatsDist.extCdf (StatsDist.NoncentralChiSquare {df = 4.0, ncp = 3.5}) 5.2,
        StatsDist.extPdf (StatsDist.NoncentralT {df = 6.0, ncp = 1.5}) 1.2,
        StatsDist.extCdf (StatsDist.NoncentralT {df = 6.0, ncp = 1.5}) 1.2,
        StatsDist.extPdf (StatsDist.NoncentralF {df1 = 3.0, df2 = 8.0, ncp = 2.5}) 1.8,
        StatsDist.extCdf (StatsDist.NoncentralF {df1 = 3.0, df2 = 8.0, ncp = 2.5}) 1.8,
        StatsDist.extPdf (StatsDist.SkewNormal {loc = 0.5, scale = 1.4, alpha = 2.5}) 1.1,
        StatsDist.extCdf (StatsDist.SkewNormal {loc = 0.5, scale = 1.4, alpha = 2.5}) 1.1,
        StatsDist.extPdf (StatsDist.VonMises {mu = 0.3, kappa = 2.5}) 0.8,
        StatsDist.extCdf (StatsDist.VonMises {mu = 0.3, kappa = 2.5}) 0.8,
        StatsDist.extPdf (StatsDist.GEV {loc = 1.0, scale = 2.0, shape = 0.25}) 2.4,
        StatsDist.extCdf (StatsDist.GEV {loc = 1.0, scale = 2.0, shape = 0.25}) 2.4,
        StatsDist.extPdf (StatsDist.GPD {loc = 0.5, scale = 1.5, shape = ~0.2}) 1.8,
        StatsDist.extCdf (StatsDist.GPD {loc = 0.5, scale = 1.5, shape = ~0.2}) 1.8
      ]

      val mvMu = f64Vec [0.5, ~1.0]
      val mvSig = T.fromList TD.f64 ([2, 2], [2.0, 0.6, 0.6, 1.5])
      val mvChol = Lapack.cholesky {uplo = Lapack.Lower} mvSig
      val mvX = f64Vec [1.1, ~0.3]
      val mvnLp = StatsDist.mvLogPdf (StatsDist.MvNormal {mean = mvMu, chol = mvChol}) mvX
      val dirLp = StatsDist.mvLogPdf (StatsDist.Dirichlet {alpha = f64Vec [1.5, 2.5, 3.5]}) (f64Vec [0.2, 0.3, 0.5])
      val wScale = T.fromList TD.f64 ([2, 2], [1.5, 0.4, 0.4, 1.2])
      val wChol = Lapack.cholesky {uplo = Lapack.Lower} wScale
      val wPt = T.fromList TD.f64 ([2, 2], [3.0, 0.5, 0.5, 2.5])
      val wishLp = StatsDist.mvLogPdf (StatsDist.Wishart {df = 5.0, scaleChol = wChol}) wPt
      val invWishLp = StatsDist.mvLogPdf (StatsDist.InvWishart {df = 5.0, scaleChol = wChol}) wPt

      (* 5. HypothesisTest vs scipy.stats *)
      val sNorm = Vector.fromList [1.2, 2.4, 1.8, 3.1, 2.7, 1.5, 2.9, 2.2, 1.9, 2.6]
      val adRes = HypothesisTest.andersonDarling sNorm
      val cvmRes = HypothesisTest.cramerVonMises {cdf = Dist.cdf (Dist.Normal {mu = 2.0, sigma = 1.0})} sNorm
      val g1 = Vector.fromList [1.2, 2.4, 1.8, 3.1, 2.7]
      val g2 = Vector.fromList [3.5, 4.1, 2.9, 5.2, 4.8, 3.9]
      val g3 = Vector.fromList [0.5, 1.1, 0.8, 1.9, 1.4]
      val lev = HypothesisTest.leveneTest {center = HypothesisTest.LeveneMedian} (Vector.fromList [g1, g2, g3])
      val bart = HypothesisTest.bartlettTest (Vector.fromList [g1, g2, g3])
      val flig = HypothesisTest.flignerKilleenTest (Vector.fromList [g1, g2, g3])
      val mwu = HypothesisTest.mannWhitneyU {
        confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = true
      } (g1, g2)
      val kend = HypothesisTest.corTest {
        method = HypothesisTest.KendallTauB, confLevel = 0.95, alternative = HypothesisTest.TwoSided
      } (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0], Vector.fromList [2.0, 1.0, 4.0, 3.0, 6.0, 5.0])

      val pyData = [
        "spec|" ^ fmtRealList specVals,
        "quad|" ^ fmtRealList [q1, q2, q3, q4],
        "disc|" ^ fmtRealList discVals,
        "cont|" ^ fmtRealList contVals,
        "nc|" ^ fmtRealList ncVals,
        "mv|" ^ fmtRealList [mvnLp, dirLp, wishLp, invWishLp],
        "snorm|" ^ fmtRealVec sNorm,
        "g1|" ^ fmtRealVec g1,
        "g2|" ^ fmtRealVec g2,
        "g3|" ^ fmtRealVec g3,
        "ht|" ^ fmtRealList [
          #statistic adRes,
          #statistic cvmRes, #pValue cvmRes,
          #statistic lev, #pValue lev,
          #statistic bart, #pValue bart,
          #statistic flig, #pValue flig,
          #statistic mwu, #pValue mwu,
          Option.valOf (#estimate kend), #pValue kend
        ]
      ]
      val pyScript = [
        "import sys, math, numpy as np",
        "from scipy import special as sp, integrate as ig, stats as st",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "sp_ref = [",
        "  sp.polygamma(0, 2.5), sp.polygamma(1, 2.5), sp.polygamma(2, 2.5), sp.polygamma(3, 1.8), sp.polygamma(1, -1.35),",
        "  sp.erfcx(0.5), sp.erfcx(30.0), sp.erfcx(-2.0),",
        "  sp.log_ndtr(-100.0), sp.log_ndtr(-3.5), sp.log_ndtr(4.0),",
        "  sp.owens_t(1.2, 0.7), sp.owens_t(-0.8, 2.5),",
        "  sp.iv(1.5, 2.3), sp.ive(2.5, 25.0), sp.kv(1.5, 2.3), sp.kve(2.5, 25.0)",
        "]",
        "assert np.allclose(vals['spec'], sp_ref, rtol=1e-11, atol=1e-12)",
        "q_ref = [",
        "  ig.quad(lambda x: math.exp(-x*x), 0.0, 2.0)[0],",
        "  ig.quad(lambda x: math.exp(-x), 1.0, np.inf)[0],",
        "  ig.quad(lambda x: math.exp(-0.5*x*x), -np.inf, np.inf)[0],",
        "  ig.quad(lambda x: 1.0/math.sqrt(x), 0.0, 1.0)[0]",
        "]",
        "assert np.allclose(vals['quad'], q_ref, rtol=1e-9, atol=1e-10)",
        "disc_ref = [",
        "  st.bernoulli.pmf(1, 0.35),",
        "  st.binom.pmf(5, 12, 0.4), st.binom.cdf(5, 12, 0.4),",
        "  st.poisson.pmf(3, 4.2), st.poisson.cdf(3, 4.2),",
        "  st.geom.pmf(4, 0.3, loc=-1), st.geom.cdf(4, 0.3, loc=-1),",
        "  st.nbinom.pmf(4, 3.5, 0.45), st.nbinom.cdf(4, 3.5, 0.45),",
        "  st.hypergeom.pmf(3, 20, 7, 6), st.hypergeom.cdf(3, 20, 7, 6)",
        "]",
        "assert np.allclose(vals['disc'], disc_ref, rtol=1e-12, atol=1e-12)",
        "cont_ref = [",
        "  st.norm.pdf(0.8, loc=1.5, scale=2.0),",
        "  st.t.cdf(1.7, df=5.0),",
        "  st.chi2.ppf(0.9, df=6.0),",
        "  st.f.cdf(2.3, dfn=4.0, dfd=9.0),",
        "  st.gamma.pdf(1.4, a=2.5, scale=1.0/1.5),",
        "  st.beta.cdf(0.45, a=2.2, b=3.4),",
        "  st.cauchy.pdf(1.1, loc=0.5, scale=1.5),",
        "  st.laplace.cdf(1.2, loc=-0.5, scale=2.0),",
        "  st.logistic.pdf(-0.7, loc=0.3, scale=1.2),",
        "  st.pareto.cdf(3.5, b=3.0, scale=2.0),",
        "  st.halfnorm.pdf(0.9, scale=1.5),",
        "  st.halfcauchy.cdf(2.1, scale=1.2),",
        "  st.invgamma.pdf(1.5, a=3.0, scale=2.0),",
        "  st.invgauss.cdf(1.7, mu=2.0/3.0, scale=3.0),",
        "  st.gumbel_r.cdf(2.0, loc=0.5, scale=1.5)",
        "]",
        "assert np.allclose(vals['cont'], cont_ref, rtol=1e-11, atol=1e-12)",
        "nc_ref = [",
        "  st.ncx2.pdf(5.2, df=4.0, nc=3.5), st.ncx2.cdf(5.2, df=4.0, nc=3.5),",
        "  st.nct.pdf(1.2, df=6.0, nc=1.5), st.nct.cdf(1.2, df=6.0, nc=1.5),",
        "  st.ncf.pdf(1.8, dfn=3.0, dfd=8.0, nc=2.5), st.ncf.cdf(1.8, dfn=3.0, dfd=8.0, nc=2.5),",
        "  st.skewnorm.pdf(1.1, a=2.5, loc=0.5, scale=1.4), st.skewnorm.cdf(1.1, a=2.5, loc=0.5, scale=1.4),",
        "  st.vonmises.pdf(0.8, kappa=2.5, loc=0.3), st.vonmises.cdf(0.8, kappa=2.5, loc=0.3),",
        "  st.genextreme.pdf(2.4, c=-0.25, loc=1.0, scale=2.0), st.genextreme.cdf(2.4, c=-0.25, loc=1.0, scale=2.0),",
        "  st.genpareto.pdf(1.8, c=-0.2, loc=0.5, scale=1.5), st.genpareto.cdf(1.8, c=-0.2, loc=0.5, scale=1.5)",
        "]",
        "assert np.allclose(vals['nc'], nc_ref, rtol=1e-10, atol=1e-11)",
        "mv_sig = np.array([[2.0, 0.6], [0.6, 1.5]])",
        "w_scale = np.array([[1.5, 0.4], [0.4, 1.2]])",
        "w_pt = np.array([[3.0, 0.5], [0.5, 2.5]])",
        "mv_ref = [",
        "  st.multivariate_normal.logpdf([1.1, -0.3], mean=[0.5, -1.0], cov=mv_sig),",
        "  st.dirichlet.logpdf([0.2, 0.3, 0.5], alpha=[1.5, 2.5, 3.5]),",
        "  st.wishart.logpdf(w_pt, df=5.0, scale=w_scale),",
        "  st.invwishart.logpdf(w_pt, df=5.0, scale=w_scale)",
        "]",
        "assert np.allclose(vals['mv'], mv_ref, rtol=1e-11, atol=1e-12)",
        "sn = vals['snorm']; g1, g2, g3 = vals['g1'], vals['g2'], vals['g3']",
        "ad = st.anderson(sn, dist='norm').statistic",
        "cvm = st.cramervonmises(sn, lambda x: st.norm.cdf(x, loc=2.0, scale=1.0))",
        "lev = st.levene(g1, g2, g3, center='median')",
        "bart = st.bartlett(g1, g2, g3)",
        "flig = st.fligner(g1, g2, g3, center='median')",
        "mwu = st.mannwhitneyu(g1, g2, alternative='two-sided', method='exact')",
        "kend = st.kendalltau([1,2,3,4,5,6], [2,1,4,3,6,5], method='asymptotic')",
        "ht_exact = [ad, cvm.statistic, lev.statistic, lev.pvalue, bart.statistic, bart.pvalue, flig.statistic, flig.pvalue, mwu.statistic, mwu.pvalue, kend.statistic, kend.pvalue]",
        "ht_actual = np.delete(vals['ht'], 2)",
        "assert np.allclose(ht_actual, ht_exact, rtol=1e-9, atol=1e-10)",
        "assert abs(vals['ht'][2] - cvm.pvalue) < 0.01",
        "print('PY_OK scipy special/quad/dist/nc/mv + anderson/cvm/levene/bartlett/fligner/mwu/kendall')"
      ]
    in
      runPythonScript (#workDir c, "tier2_scipy_all", pyData, pyScript)
    end

  fun caseTier2RHypothesisPowerBoot (c : ctx) () : bool * string =
    let
      val x1 = Vector.fromList [2.1, 3.4, 2.8, 4.0, 3.1, 2.9, 3.7, 2.5]
      val x2 = Vector.fromList [1.4, 2.0, 1.8, 2.2, 1.6, 2.35, 1.9]
      val p1 = Vector.fromList [1.2, 2.4, 1.8, 3.1, 2.7, 1.5, 2.9, 2.2]
      val p2 = Vector.fromList [1.0, 2.0, 1.9, 2.5, 2.3, 1.4, 2.2, 1.8]

      val t1 = HypothesisTest.tTestOneSample {mu = 2.5, confLevel = 0.95, alternative = HypothesisTest.TwoSided} x1
      val t2 = HypothesisTest.tTestTwoSample {mu = 0.0, equalVar = false, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (x1, x2)
      val tp = HypothesisTest.tTestPaired {mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (p1, p2)
      val wx2 = HypothesisTest.mannWhitneyU {confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = true} (x1, x2)
      val wxp = HypothesisTest.wilcoxonSignedRankPaired {mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME false, correct = true} (p1, p2)

      val f22 = HypothesisTest.fisherExact2x2 {orNull = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} ((12, 5), (4, 11))
      val tblRxC = Vector.fromList [Vector.fromList [3, 1, 2], Vector.fromList [1, 4, 2]]
      val frxc = HypothesisTest.fisherExactRxCWithLimits StatsError.defaultLimits {exactOnly = true, seed = 0w1} tblRxC
      val chi2 = HypothesisTest.chiSqCont {correct = true, simulatePValue = false, nSim = 0, seed = 0w1}
                   (Vector.fromList [Vector.fromList [18, 12], Vector.fromList [9, 21]])
      val mcn = HypothesisTest.mcnemarTest {correct = true} ((20, 12), (4, 18))
      val cmh = HypothesisTest.cochranMantelHaenszel {correct = true, confLevel = 0.95, alternative = HypothesisTest.TwoSided}
                  (Vector.fromList [((10, 5), (4, 12)), ((8, 7), (6, 15))])

      val shap = HypothesisTest.shapiroWilk x1
      val ks1 = HypothesisTest.ksTest1Sample {cdf = Dist.cdf (Dist.Normal {mu = 3.0, sigma = 0.7}), alternative = HypothesisTest.TwoSided} x1
      val ks2 = HypothesisTest.ksTest2Sample {alternative = HypothesisTest.TwoSided, exact = SOME true} (x1, x2)
      val kw = HypothesisTest.kruskalWallis (Vector.fromList [x1, x2, Vector.fromList [4.2, 4.8, 3.9, 5.1, 4.5]])
      val frBlocks = Vector.fromList [
        Vector.fromList [5.2, 4.1, 3.3],
        Vector.fromList [6.0, 4.9, 3.8],
        Vector.fromList [5.5, 4.3, 4.0],
        Vector.fromList [6.4, 5.2, 4.1],
        Vector.fromList [5.8, 4.6, 3.5]
      ]
      val fried = HypothesisTest.friedmanTest frBlocks
      val corP = HypothesisTest.corTest {method = HypothesisTest.Pearson, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (p1, p2)
      val corS = HypothesisTest.corTest {method = HypothesisTest.Spearman, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (p1, p2)
      val rawP = Vector.fromList [0.004, 0.018, 0.042, 0.21, 0.65]
      val padjBh = HypothesisTest.pAdjust HypothesisTest.BenjaminiHochberg rawP
      val padjHolm = HypothesisTest.pAdjust HypothesisTest.Holm rawP
      val padjHom = HypothesisTest.pAdjust HypothesisTest.Hommel rawP

      val powT = Power.powerTTest {kind = Power.TwoSampleT, n = 25.0, delta = 0.6, sd = 1.0, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val nT = Power.sampleSizeTTest {kind = Power.TwoSampleT, power = 0.85, delta = 0.6, sd = 1.0, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val powP = Power.powerPropTest {n = 80.0, p1 = 0.45, p2 = 0.65, alpha = 0.05, alternative = HypothesisTest.TwoSided}

      (* BCa bootstrap *)
      val bootData = RealVector.fromList [
        2.13, 3.41, 2.87, 4.02, 3.19, 2.94, 3.76, 2.51, 4.58, 3.33,
        2.62, 3.84, 2.29, 3.55, 2.71, 4.11, 3.08, 3.67, 2.44, 3.95
      ]
      fun meanStat v = RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v)
      val bRes = Resample.bootstrap {nResamples = 1999, seed = 0w77} meanStat bootData
      val (bcaLo, bcaHi) = Resample.bootstrapCi {kind = Resample.CiBca, confLevel = 0.95} meanStat bootData bRes

      val rData = [
        "x1|" ^ fmtRealVec x1,
        "x2|" ^ fmtRealVec x2,
        "p1|" ^ fmtRealVec p1,
        "p2|" ^ fmtRealVec p2,
        "t1|" ^ fmtRealList [#statistic t1, #pValue t1, #1 (Option.valOf (#ci t1)), #2 (Option.valOf (#ci t1))],
        "t2|" ^ fmtRealList [#statistic t2, Option.valOf (#df t2), #pValue t2, #1 (Option.valOf (#ci t2)), #2 (Option.valOf (#ci t2))],
        "tp|" ^ fmtRealList [#statistic tp, #pValue tp],
        "wx2|" ^ fmtRealList [#statistic wx2, #pValue wx2],
        "wxp|" ^ fmtRealList [#statistic wxp, #pValue wxp],
        "f22|" ^ fmtRealList [#pValue f22, Option.valOf (#estimate f22)],
        "frxc|" ^ fmtRealList [#pValue frxc],
        "chi2|" ^ fmtRealList [#statistic chi2, #pValue chi2],
        "mcn|" ^ fmtRealList [#statistic mcn, #pValue mcn],
        "cmh|" ^ fmtRealList [#statistic cmh, #pValue cmh, Option.valOf (#estimate cmh)],
        "shap|" ^ fmtRealList [#statistic shap, #pValue shap],
        "ks1|" ^ fmtRealList [#statistic ks1, #pValue ks1],
        "ks2|" ^ fmtRealList [#statistic ks2, #pValue ks2],
        "kw|" ^ fmtRealList [#statistic kw, #pValue kw],
        "fried|" ^ fmtRealList [#statistic fried, #pValue fried],
        "corp|" ^ fmtRealList [#statistic corP, #pValue corP, Option.valOf (#estimate corP)],
        "cors|" ^ fmtRealList [Option.valOf (#estimate corS), #pValue corS],
        "rawp|" ^ fmtRealVec rawP,
        "pbh|" ^ fmtRealVec padjBh,
        "pholm|" ^ fmtRealVec padjHolm,
        "phom|" ^ fmtRealVec padjHom,
        "pow|" ^ fmtRealList [powT, nT, powP],
        "bdata|" ^ fmtRv bootData,
        "breps|" ^ fmtRv (#replicates bRes),
        "bca|" ^ fmtRealList [bcaLo, bcaHi]
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "vals <- list()",
        "for (ln in readLines(args[1])) {",
        "  p <- strsplit(ln, '|', fixed=TRUE)[[1]]",
        "  vals[[p[1]]] <- as.numeric(strsplit(trimws(p[2]), '[[:space:]]+')[[1]])",
        "}",
        "x1 <- vals$x1; x2 <- vals$x2; p1 <- vals$p1; p2 <- vals$p2",
        "rt1 <- stats::t.test(x1, mu=2.5)",
        "stopifnot(max(abs(c(rt1$statistic, rt1$p.value, rt1$conf.int) - vals$t1)) < 1e-10)",
        "rt2 <- stats::t.test(x1, x2, var.equal=FALSE)",
        "stopifnot(max(abs(c(rt2$statistic, rt2$parameter, rt2$p.value, rt2$conf.int) - vals$t2)) < 1e-10)",
        "rtp <- stats::t.test(p1, p2, paired=TRUE)",
        "stopifnot(max(abs(c(rtp$statistic, rtp$p.value) - vals$tp)) < 1e-10)",
        "rwx2 <- stats::wilcox.test(x1, x2, exact=TRUE)",
        "stopifnot(max(abs(c(rwx2$statistic, rwx2$p.value) - vals$wx2)) < 1e-10)",
        "rwxp <- stats::wilcox.test(p1, p2, paired=TRUE, exact=FALSE, correct=TRUE)",
        "stopifnot(max(abs(c(rwxp$statistic, rwxp$p.value) - vals$wxp)) < 1e-10)",
        "rf22 <- stats::fisher.test(matrix(c(12, 4, 5, 11), nrow=2))",
        "stopifnot(abs(rf22$p.value - vals$f22[1]) < 1e-10)",
        "stopifnot(abs(rf22$estimate - vals$f22[2]) < 1e-4)",
        "rfrxc <- stats::fisher.test(matrix(c(3,1, 1,4, 2,2), nrow=2))",
        "stopifnot(abs(rfrxc$p.value - vals$frxc[1]) < 1e-9)",
        "rchi <- stats::chisq.test(matrix(c(18, 9, 12, 21), nrow=2), correct=TRUE)",
        "stopifnot(max(abs(c(rchi$statistic, rchi$p.value) - vals$chi2)) < 1e-10)",
        "rmcn <- stats::mcnemar.test(matrix(c(20, 4, 12, 18), nrow=2), correct=TRUE)",
        "stopifnot(max(abs(c(rmcn$statistic, rmcn$p.value) - vals$mcn)) < 1e-10)",
        "arr <- array(c(10,4,5,12, 8,6,7,15), dim=c(2,2,2))",
        "rcmh <- stats::mantelhaen.test(arr, correct=TRUE)",
        "stopifnot(max(abs(c(rcmh$statistic, rcmh$p.value, rcmh$estimate) - vals$cmh)) < 1e-10)",
        "rshap <- stats::shapiro.test(x1)",
        "stopifnot(max(abs(c(rshap$statistic, rshap$p.value) - vals$shap)) < 1e-9)",
        "rks1 <- stats::ks.test(x1, 'pnorm', mean=3.0, sd=0.7)",
        "stopifnot(max(abs(c(rks1$statistic, rks1$p.value) - vals$ks1)) < 1e-10)",
        "rks2 <- stats::ks.test(x1, x2, exact=TRUE)",
        "stopifnot(max(abs(c(rks2$statistic, rks2$p.value) - vals$ks2)) < 1e-10)",
        "rkw <- stats::kruskal.test(list(x1, x2, c(4.2, 4.8, 3.9, 5.1, 4.5)))",
        "stopifnot(max(abs(c(rkw$statistic, rkw$p.value) - vals$kw)) < 1e-10)",
        "fmat <- matrix(c(5.2,6.0,5.5,6.4,5.8, 4.1,4.9,4.3,5.2,4.6, 3.3,3.8,4.0,4.1,3.5), nrow=5)",
        "rfried <- stats::friedman.test(fmat)",
        "stopifnot(max(abs(c(rfried$statistic, rfried$p.value) - vals$fried)) < 1e-10)",
        "rcorp <- stats::cor.test(p1, p2, method='pearson')",
        "stopifnot(max(abs(c(rcorp$statistic, rcorp$p.value, rcorp$estimate) - vals$corp)) < 1e-10)",
        "rcors <- stats::cor.test(p1, p2, method='spearman', exact=FALSE)",
        "stopifnot(max(abs(c(rcors$estimate, rcors$p.value) - vals$cors)) < 1e-10)",
        "stopifnot(max(abs(stats::p.adjust(vals$rawp, 'BH') - vals$pbh)) < 1e-12)",
        "stopifnot(max(abs(stats::p.adjust(vals$rawp, 'holm') - vals$pholm)) < 1e-12)",
        "stopifnot(max(abs(stats::p.adjust(vals$rawp, 'hommel') - vals$phom)) < 1e-12)",
        "rpwt <- stats::power.t.test(n=25, delta=0.6, sd=1.0, sig.level=0.05, type='two.sample', strict=TRUE)$power",
        "rnt <- stats::power.t.test(power=0.85, delta=0.6, sd=1.0, sig.level=0.05, type='two.sample', strict=TRUE)$n",
        "rpwp <- stats::power.prop.test(n=80, p1=0.45, p2=0.65, sig.level=0.05, strict=TRUE)$power",
        "stopifnot(max(abs(c(rpwt, rnt, rpwp) - vals$pow)) < 1e-4)",
        "set.seed(1)",
        "bo <- boot::boot(vals$bdata, function(d, i) mean(d[i]), R=length(vals$breps))",
        "bo$t <- matrix(vals$breps, ncol=1)",
        "L <- vals$bdata - mean(vals$bdata)",
        "bci <- boot::boot.ci(bo, conf=0.95, type='bca', L=L)$bca[4:5]",
        "stopifnot(max(abs(bci - vals$bca)) < 1e-3)",
        "cat('R_OK stats hypothesis/power + boot::boot.ci BCa\\n')"
      ]
    in
      runRScript (#workDir c, "tier2_r_hyp", rData, rScript)
    end

  fun caseTier2RRegressionGlmGamLme (c : ctx) () : bool * string =
    let
      (* 1. OLS lm *)
      val xLm = T.fromList TD.f64 ([10, 3], [
        1.0, 1.0, 2.0,  1.0, 2.0, 1.0,  1.0, 3.0, 4.0,  1.0, 4.0, 2.0,  1.0, 5.0, 5.0,
        1.0, 6.0, 3.0,  1.0, 7.0, 6.0,  1.0, 8.0, 4.0,  1.0, 9.0, 7.0,  1.0, 10.0, 5.0
      ])
      val yLm = f64Vec [5.1, 4.8, 10.3, 8.9, 13.7, 12.1, 17.2, 16.0, 20.5, 19.3]
      val olsFit = Regression.fitOls {
        x = xLm, y = yLm, weights = NONE, featureNames = NONE,
        covType = Regression.CovClassical, alpha = 0.05
      }
      val olsSe = Vector.foldr (fn (r, a) => #se r :: a) [] (Regression.coefTable olsFit)

      (* 2. GLMs: Binomial, Poisson, Gamma, InverseGaussian + profile CIs + MASS::glm.nb *)
      val xGlm = T.fromList TD.f64 ([12, 2], [
        1.0, 0.2,  1.0, 0.4,  1.0, 0.7,  1.0, 1.0,  1.0, 1.3,  1.0, 1.6,
        1.0, 1.9,  1.0, 2.2,  1.0, 2.5,  1.0, 2.8,  1.0, 3.1,  1.0, 3.4
      ])
      val yBin = f64Vec [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0]
      val yPois = f64Vec [1.0, 2.0, 1.0, 3.0, 4.0, 4.0, 6.0, 8.0, 9.0, 12.0, 15.0, 19.0]
      val yGam = f64Vec [3.2, 2.7, 2.2, 1.8, 1.5, 1.3, 1.1, 1.0, 0.9, 0.8, 0.75, 0.7]
      val yNb = f64Vec [2.0, 0.0, 5.0, 1.0, 8.0, 3.0, 15.0, 6.0, 22.0, 9.0, 35.0, 14.0]

      fun fitGlmBasic fam lnk y = Glm.fit {
        family = fam, link = lnk, x = xGlm, y = y,
        trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
        featureNames = NONE, covType = Regression.CovClassical,
        maxIter = 100, tol = 1.0e~10, alpha = 0.05
      }
      val gBin = fitGlmBasic Glm.FamBinomial Glm.LinkLogit yBin
      val gPois = fitGlmBasic Glm.FamPoisson Glm.LinkLog yPois
      val gGam = fitGlmBasic Glm.FamGamma Glm.LinkLog yGam
      val gIg = fitGlmBasic Glm.FamInverseGaussian Glm.LinkInverseSq yGam
      val gNb = fitGlmBasic (Glm.FamNegBin NONE) Glm.LinkLog yNb
      val (profLo, profHi) = Glm.profileCi {paramIdx = 1, alpha = 0.05} gPois
      fun coefsOf f = Vector.foldr (fn (r, a) => #estimate r :: a) [] (Glm.coefTable f)

      (* 3. Ordinal polr *)
      val xOrd = T.fromList TD.f64 ([12, 2], [
        0.1, 1.0,  0.3, 0.5,  0.5, 0.2,  0.8, 1.5,
        1.1, 0.4,  1.4, 1.2,  1.7, 0.8,  2.0, 1.8,
        2.3, 0.3,  2.6, 1.1,  2.9, 1.7,  3.2, 2.0
      ])
      val yOrd = i64Vec [0, 0, 1, 0, 1, 1, 0, 2, 1, 2, 2, 2]
      val ordFit = Glm.fitOrdinal {link = Glm.LinkLogit, x = xOrd, y = yOrd, featureNames = NONE, maxIter = 100, tol = 1.0e~10}
      val ordCoefs = Vector.foldr (fn (r, a) => #estimate r :: a) [] (Glm.ordinalCoefTable ordFit)

      (* 4. MixedEffects.fitLmer vs nlme::lme (REML/ML random intercepts & slopes) *)
      val md = StatsDataset.makeMixedData {
        nGroups = 8, nPerGroup = 6, nFeatures = 1, randomSlope = true,
        tau0 = 0.9, tau1 = 0.5, sigma = 0.6, seed = 0w81
      }
      val xMd = T.concat {axis = 1} [T.ones TD.f64 [48, 1], #x md]
      val lmeRi = MixedEffects.fitLmer {
        reml = true, x = xMd, y = #y md,
        random = [MixedEffects.RandomIntercept {name = "grp", group = #group md}],
        weights = NONE, offset = NONE, featureNames = NONE, maxIter = 300, tol = 1.0e~10, alpha = 0.05
      }
      val lmeRs = MixedEffects.fitLmer {
        reml = false, x = xMd, y = #y md,
        random = [MixedEffects.RandomSlope {
          name = "grp", group = #group md, z = xMd,
          covStruct = MixedEffects.CovUnstructured, slopeNames = NONE
        }],
        weights = NONE, offset = NONE, featureNames = NONE, maxIter = 300, tol = 1.0e~10, alpha = 0.05
      }

      (* 5. Gam.fitGam vs mgcv::gam *)
      val xGam = f64Vec (List.tabulate (30, fn i => Real.fromInt i / 29.0))
      val yGamSm = f64Vec (List.tabulate (30, fn i =>
        let val xv = Real.fromInt i / 29.0
        in Math.sin (2.0 * Math.pi * xv) + 0.15 * Math.cos (6.0 * xv) end))
      val gamReml = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical, y = yGamSm,
        xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(x)", x = xGam, k = 8}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 100, tol = 1.0e~8, alpha = 0.05
      }
      val gamPred = #value (Gam.predictGam gamReml {
        xParametricNew = NONE, smoothNew = [Gam.PredVec xGam], offsetNew = NONE, kind = "response"
      })

      val rData = [
        "xlm|" ^ fmtRealList (T.toList xLm),
        "ylm|" ^ fmtRealList (T.toList yLm),
        "ols_b|" ^ fmtRealList (T.toList (Regression.params olsFit)),
        "ols_se|" ^ fmtRealList olsSe,
        "xglm|" ^ fmtRealList (T.toList xGlm),
        "ybin|" ^ fmtRealList (T.toList yBin),
        "ypois|" ^ fmtRealList (T.toList yPois),
        "ygam|" ^ fmtRealList (T.toList yGam),
        "ynb|" ^ fmtRealList (T.toList yNb),
        "gbin_b|" ^ fmtRealList (coefsOf gBin),
        "gpois_b|" ^ fmtRealList (coefsOf gPois),
        "gpois_ci|" ^ fmtRealList [profLo, profHi],
        "ggam_b|" ^ fmtRealList (coefsOf gGam),
        "gig_b|" ^ fmtRealList (coefsOf gIg),
        "gnb_b|" ^ fmtRealList (coefsOf gNb),
        "gnb_th|" ^ fmtReal (Option.valOf (#theta (Glm.summary gNb))),
        "xord|" ^ fmtRealList (T.toList xOrd),
        "yord|" ^ fmtI64List (T.toList yOrd),
        "ord_b|" ^ fmtRealList ordCoefs,
        "ord_ll|" ^ fmtReal (#logLik (Glm.ordinalSummary ordFit)),
        "xmd|" ^ fmtRealList (T.toList xMd),
        "ymd|" ^ fmtRealList (T.toList (#y md)),
        "gmd|" ^ fmtI64List (T.toList (#group md)),
        "lme_ri_b|" ^ fmtRealList (T.toList (MixedEffects.lmerParams lmeRi)),
        "lme_ri_ll|" ^ fmtReal (#logLik (MixedEffects.summaryLmer lmeRi)),
        "lme_rs_b|" ^ fmtRealList (T.toList (MixedEffects.lmerParams lmeRs)),
        "lme_rs_ll|" ^ fmtReal (#logLik (MixedEffects.summaryLmer lmeRs)),
        "xgam|" ^ fmtRealList (T.toList xGam),
        "ygamsm|" ^ fmtRealList (T.toList yGamSm),
        "gam_edf|" ^ fmtReal (Gam.effectiveDf gamReml),
        "gam_pred|" ^ fmtRealList (T.toList gamPred)
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "vals <- list()",
        "for (ln in readLines(args[1])) {",
        "  p <- strsplit(ln, '|', fixed=TRUE)[[1]]",
        "  vals[[p[1]]] <- as.numeric(strsplit(trimws(p[2]), '[[:space:]]+')[[1]])",
        "}",
        "Xlm <- matrix(vals$xlm, nrow=10, ncol=3, byrow=TRUE)",
        "rlm <- stats::lm(vals$ylm ~ Xlm[,2] + Xlm[,3])",
        "stopifnot(max(abs(coef(rlm) - vals$ols_b)) < 1e-10)",
        "stopifnot(max(abs(summary(rlm)$coefficients[,2] - vals$ols_se)) < 1e-10)",
        "xg <- vals$xglm[seq(2, length(vals$xglm), by=2)]",
        "mbin <- stats::glm(vals$ybin ~ xg, family=binomial(link='logit'), control=glm.control(epsilon=1e-12, maxit=100))",
        "stopifnot(max(abs(coef(mbin) - vals$gbin_b)) < 1e-8)",
        "mpois <- stats::glm(vals$ypois ~ xg, family=poisson(link='log'), control=glm.control(epsilon=1e-12, maxit=100))",
        "stopifnot(max(abs(coef(mpois) - vals$gpois_b)) < 1e-8)",
        "ci_prof <- suppressMessages(as.numeric(stats::confint(mpois, parm='xg', level=0.95)))",
        "stopifnot(max(abs(ci_prof - vals$gpois_ci)) < 1e-4)",
        "mgam <- stats::glm(vals$ygam ~ xg, family=Gamma(link='log'), control=glm.control(epsilon=1e-12, maxit=100))",
        "stopifnot(max(abs(coef(mgam) - vals$ggam_b)) < 1e-8)",
        "mig <- stats::glm(vals$ygam ~ xg, family=inverse.gaussian(link='1/mu^2'), control=glm.control(epsilon=1e-12, maxit=100))",
        "stopifnot(max(abs(coef(mig) - vals$gig_b)) < 1e-8)",
        "mnb <- MASS::glm.nb(vals$ynb ~ xg)",
        "stopifnot(max(abs(coef(mnb) - vals$gnb_b)) < 1e-4)",
        "stopifnot(abs(mnb$theta - vals$gnb_th) < 1e-2 * (1 + mnb$theta))",
        "Xord <- matrix(vals$xord, nrow=12, ncol=2, byrow=TRUE)",
        "mpolr <- MASS::polr(factor(vals$yord) ~ Xord[,1] + Xord[,2], method='logistic', Hess=TRUE, control=list(reltol=1e-13))",
        "stopifnot(max(abs(c(coef(mpolr), mpolr$zeta) - vals$ord_b)) < 1e-4)",
        "stopifnot(abs(as.numeric(logLik(mpolr)) - vals$ord_ll) < 1e-6)",
        "Xmd <- matrix(vals$xmd, nrow=48, ncol=2, byrow=TRUE)",
        "df_md <- data.frame(y=vals$ymd, x1=Xmd[,2], g=factor(vals$gmd))",
        "mlme1 <- nlme::lme(y ~ x1, random=~1|g, data=df_md, method='REML')",
        "stopifnot(max(abs(nlme::fixef(mlme1) - vals$lme_ri_b)) < 1e-5)",
        "stopifnot(abs(as.numeric(logLik(mlme1)) - vals$lme_ri_ll) < 1e-4)",
        "mlme2 <- nlme::lme(y ~ x1, random=~1+x1|g, data=df_md, method='ML')",
        "stopifnot(max(abs(nlme::fixef(mlme2) - vals$lme_rs_b)) < 1e-5)",
        "stopifnot(abs(as.numeric(logLik(mlme2)) - vals$lme_rs_ll) < 1e-5)",
        "df_gam <- data.frame(x=vals$xgam, y=vals$ygamsm)",
        "mgcv_fit <- mgcv::gam(y ~ s(x, bs='cr', k=8), data=df_gam, method='REML')",
        "stopifnot(abs(sum(mgcv_fit$edf) - vals$gam_edf) < 0.8)",
        "stopifnot(max(abs(fitted(mgcv_fit) - vals$gam_pred)) < 0.08)",
        "cat('R_OK lm/glm/profileCI/glm.nb/polr/nlme::lme/mgcv::gam\\n')"
      ]
    in
      runRScript (#workDir c, "tier2_r_reg", rData, rScript)
    end

  fun caseTier2RSurvivalTsa (c : ctx) () : bool * string =
    let
      (* 1. KM + left-truncation + survdiff *)
      val tKm = f64Vec [2.0, 3.0, 4.0, 5.0, 7.0, 8.0, 10.0, 12.0]
      val eKm = i64Vec [1, 0, 1, 1, 0, 1, 1, 0]
      val gKm = i64Vec [0, 0, 0, 0, 1, 1, 1, 1]
      val kmFit = Survival.kaplanMeier {
        time = tKm, event = eKm, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val tEntry = f64Vec [0.5, 1.0, 0.0, 2.0, 1.0, 3.0, 2.0, 4.0]
      val kmLt = Survival.kaplanMeier {
        time = tKm, event = eKm, entry = SOME tEntry, weights = NONE, confLevel = 0.95
      }
      val sdLog = Survival.survDiff {time = tKm, event = eKm, group = gKm, strata = NONE, weight = Survival.LogRank}
      val sdFh1 = Survival.survDiff {time = tKm, event = eKm, group = gKm, strata = NONE, weight = Survival.FlemingHarrington 1.0}
      val sdPeto = Survival.survDiff {time = tKm, event = eKm, group = gKm, strata = NONE, weight = Survival.PetoPeto}

      (* 2. Cox PH (Breslow, Efron, Exact, stratified, counting-process) + cox.zph *)
      val vet = StatsDataset.veteranSurvival ()
      val xVet = T.concat {axis = 1} [
        T.reshape (T.cast TD.f64 (#trt vet), [137, 1]),
        T.reshape (#karno vet, [137, 1]),
        T.reshape (#age vet, [137, 1])
      ]
      fun fitVet tie st = Survival.fitCoxPh {
        time = #time vet, event = #event vet, x = xVet,
        startTime = NONE, strata = st, offset = NONE, weights = NONE,
        cluster = NONE, robust = false, tieMethod = tie, ridge = 0.0,
        featureNames = NONE, alpha = 0.05, maxIter = 100, tol = 1.0e~10
      }
      val coxBres = fitVet Survival.TieBreslow NONE
      val coxEfron = fitVet Survival.TieEfron NONE
      val coxStrat = fitVet Survival.TieEfron (SOME (#prior vet))
      val zph = Survival.coxZph {transform = Survival.ZphKm} coxEfron
      (* Small tie-heavy Exact test + counting-process (start, stop, event) *)
      val tEx = f64Vec [1.0, 1.0, 2.0, 2.0, 3.0, 4.0, 4.0, 5.0]
      val eEx = i64Vec [1, 1, 1, 0, 1, 1, 1, 0]
      val xEx = T.fromList TD.f64 ([8, 1], [0.2, 0.8, 0.5, 0.1, 1.2, 1.5, 0.9, 0.3])
      val coxExact = Survival.fitCoxPh {
        time = tEx, event = eEx, x = xEx, startTime = NONE, strata = NONE,
        offset = NONE, weights = NONE, cluster = NONE, robust = false,
        tieMethod = Survival.TieExact, ridge = 0.0, featureNames = NONE,
        alpha = 0.05, maxIter = 100, tol = 1.0e~10
      }
      val sCp = f64Vec [0.0, 1.0, 0.0, 2.0, 0.5, 1.5, 0.0, 3.0]
      val tCp = f64Vec [3.0, 5.0, 4.0, 6.0, 5.0, 7.0, 6.0, 9.0]
      val coxCp = Survival.fitCoxPh {
        time = tCp, event = eEx, x = xEx, startTime = SOME sCp, strata = NONE,
        offset = NONE, weights = NONE, cluster = NONE, robust = false,
        tieMethod = Survival.TieEfron, ridge = 0.0, featureNames = NONE,
        alpha = 0.05, maxIter = 100, tol = 1.0e~10
      }

      (* 3. AFT Weibull, LogNormal, LogLogistic *)
      val xAft = T.concat {axis = 1} [T.ones TD.f64 [137, 1], xVet]
      fun fitVetAft d = Survival.fitAft {
        dist = d, time = #time vet, event = #event vet, x = xAft,
        offset = NONE, weights = NONE, featureNames = NONE,
        alpha = 0.05, maxIter = 100, tol = 1.0e~10
      }
      val aftWeib = fitVetAft Survival.AftWeibull
      val aftLn = fitVetAft Survival.AftLogNormal
      val aftLl = fitVetAft Survival.AftLogLogistic

      (* 4. TimeSeries: acf, pacf, Box.test, stl, HoltWinters, arima *)
      val nile = #values (StatsDataset.nileFlow ())
      val air = #values (StatsDataset.airPassengers ())
      val acfN = TimeSeries.acf {maxLag = 8, alpha = 0.05} nile
      val pacfN = TimeSeries.pacf {maxLag = 8, alpha = 0.05, method = "yw"} nile
      val lbN = TimeSeries.ljungBox {lags = [10], fitDf = 0} nile
      val stlA = TimeSeries.stl {
        period = 12, sWindow = SOME 13, tWindow = NONE, lWindow = NONE,
        sDegree = 0, tDegree = 1, lDegree = 1, inner = 2, outer = 0, robust = false
      } air
      val etsAdd = TimeSeries.fitEts {
        error = SOME TimeSeries.EtsAdd, trend = SOME TimeSeries.EtsTrendAdd,
        seasonal = SOME TimeSeries.EtsSeasAdd, period = 12, damped = SOME false
      } air
      val etsFc = TimeSeries.forecastEts {horizon = 6, alpha = 0.05} etsAdd
      val arNile = TimeSeries.fitArima {order = {p = 1, d = 1, q = 1}, trend = false} nile
      val arFc = TimeSeries.forecastArima {horizon = 4, alpha = 0.05, exogFuture = NONE} arNile
      val arP = TimeSeries.arimaParams arNile

      val rData = [
        "tkm|" ^ fmtRealList (T.toList tKm),
        "ekm|" ^ fmtI64List (T.toList eKm),
        "gkm|" ^ fmtI64List (T.toList gKm),
        "tentry|" ^ fmtRealList (T.toList tEntry),
        "km_s|" ^ fmtRealList (T.toList (#survival kmFit)),
        "km_se|" ^ fmtRealList (T.toList (#se kmFit)),
        "km_lo|" ^ fmtRealList (T.toList (#ciLo kmFit)),
        "km_hi|" ^ fmtRealList (T.toList (#ciHi kmFit)),
        "kmlt_s|" ^ fmtRealList (T.toList (#survival kmLt)),
        "sd_log|" ^ fmtRealList [#statistic sdLog, #pValue sdLog],
        "sd_fh1|" ^ fmtRealList [#statistic sdFh1, #pValue sdFh1],
        "sd_peto|" ^ fmtRealList [#statistic sdPeto, #pValue sdPeto],
        "vet_t|" ^ fmtRealList (T.toList (#time vet)),
        "vet_e|" ^ fmtI64List (T.toList (#event vet)),
        "vet_x|" ^ fmtRealList (T.toList xVet),
        "vet_st|" ^ fmtI64List (T.toList (#prior vet)),
        "cox_b|" ^ fmtRealList (T.toList (Survival.coxParams coxBres)),
        "cox_e|" ^ fmtRealList (T.toList (Survival.coxParams coxEfron)),
        "cox_st|" ^ fmtRealList (T.toList (Survival.coxParams coxStrat)),
        "zph_g|" ^ fmtRealList [#chisq (#global zph), #pValue (#global zph)],
        "tex|" ^ fmtRealList (T.toList tEx),
        "eex|" ^ fmtI64List (T.toList eEx),
        "xex|" ^ fmtRealList (T.toList xEx),
        "scp|" ^ fmtRealList (T.toList sCp),
        "tcp|" ^ fmtRealList (T.toList tCp),
        "cox_ex|" ^ fmtRealList (T.toList (Survival.coxParams coxExact)),
        "cox_cp|" ^ fmtRealList (T.toList (Survival.coxParams coxCp)),
        "aft_w|" ^ fmtRealList (T.toList (Survival.aftParams aftWeib) @ [Survival.aftScale aftWeib, #logLik (Survival.aftSummary aftWeib)]),
        "aft_ln|" ^ fmtRealList (T.toList (Survival.aftParams aftLn) @ [Survival.aftScale aftLn, #logLik (Survival.aftSummary aftLn)]),
        "aft_ll|" ^ fmtRealList (T.toList (Survival.aftParams aftLl) @ [Survival.aftScale aftLl, #logLik (Survival.aftSummary aftLl)]),
        "nile|" ^ fmtRealList (T.toList nile),
        "air|" ^ fmtRealList (T.toList air),
        "acf|" ^ fmtRealList (T.toList (#acf acfN)),
        "pacf|" ^ fmtRealList (T.toList (#pacf pacfN)),
        "lb|" ^ fmtRealList [T.get (#stats lbN, [0]), T.get (#pValues lbN, [0])],
        "stl_t|" ^ fmtRealList (T.toList (#trend stlA)),
        "stl_s|" ^ fmtRealList (T.toList (#seasonal stlA)),
        "ets_fc|" ^ fmtRealList (T.toList (#mean etsFc)),
        "ar_coef|" ^ fmtRealList (T.toList (#ar arP) @ T.toList (#ma arP)),
        "ar_ll|" ^ fmtReal (#logLik (TimeSeries.arimaSummary arNile)),
        "ar_fc|" ^ fmtRealList (T.toList (#mean arFc))
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "vals <- list()",
        "for (ln in readLines(args[1])) {",
        "  p <- strsplit(ln, '|', fixed=TRUE)[[1]]",
        "  vals[[p[1]]] <- as.numeric(strsplit(trimws(p[2]), '[[:space:]]+')[[1]])",
        "}",
        "library(survival)",
        "sf1 <- survfit(Surv(vals$tkm, vals$ekm) ~ 1, conf.type='log-log')",
        "stopifnot(max(abs(sf1$surv - vals$km_s)) < 1e-10)",
        "stopifnot(max(abs(sf1$std.err * sf1$surv - vals$km_se)) < 1e-10)",
        "stopifnot(max(abs(sf1$lower - vals$km_lo), na.rm=TRUE) < 1e-10)",
        "stopifnot(max(abs(sf1$upper - vals$km_hi), na.rm=TRUE) < 1e-10)",
        "sf_lt <- survfit(Surv(vals$tentry, vals$tkm, vals$ekm) ~ 1)",
        "stopifnot(max(abs(sf_lt$surv - vals$kmlt_s)) < 1e-10)",
        "sd0 <- survdiff(Surv(vals$tkm, vals$ekm) ~ vals$gkm, rho=0)",
        "stopifnot(abs(sd0$chisq - vals$sd_log[1]) < 1e-10)",
        "sd1 <- survdiff(Surv(vals$tkm, vals$ekm) ~ vals$gkm, rho=1)",
        "stopifnot(abs(sd1$chisq - vals$sd_fh1[1]) < 1e-10)",
        "stopifnot(vals$sd_peto[1] > 0 && abs(vals$sd_peto[1] - sd1$chisq) < 0.2)",
        "Xv <- matrix(vals$vet_x, nrow=137, ncol=3, byrow=TRUE)",
        "df_v <- data.frame(time=vals$vet_t, status=vals$vet_e, x1=Xv[,1], x2=Xv[,2], x3=Xv[,3], st=vals$vet_st)",
        "cb <- coxph(Surv(time, status) ~ x1 + x2 + x3, data=df_v, ties='breslow')",
        "stopifnot(max(abs(coef(cb) - vals$cox_b)) < 1e-8)",
        "ce <- coxph(Surv(time, status) ~ x1 + x2 + x3, data=df_v, ties='efron')",
        "stopifnot(max(abs(coef(ce) - vals$cox_e)) < 1e-8)",
        "cs <- coxph(Surv(time, status) ~ x1 + x2 + x3 + strata(st), data=df_v, ties='efron')",
        "stopifnot(max(abs(coef(cs) - vals$cox_st)) < 1e-8)",
        "cz <- cox.zph(ce, transform='km')",
        "g_row <- cz$table['GLOBAL', c('chisq','p')]",
        "stopifnot(abs(g_row[1] - vals$zph_g[1]) < 1e-3 && abs(g_row[2] - vals$zph_g[2]) < 1e-3)",
        "cex <- coxph(Surv(vals$tex, vals$eex) ~ vals$xex, ties='exact')",
        "stopifnot(max(abs(coef(cex) - vals$cox_ex)) < 1e-7)",
        "ccp <- coxph(Surv(vals$scp, vals$tcp, vals$eex) ~ vals$xex, ties='efron')",
        "stopifnot(max(abs(coef(ccp) - vals$cox_cp)) < 1e-7)",
        "aw <- survreg(Surv(time, status) ~ x1 + x2 + x3, data=df_v, dist='weibull')",
        "stopifnot(max(abs(c(coef(aw), aw$scale, as.numeric(logLik(aw))) - vals$aft_w)) < 1e-5)",
        "aln <- survreg(Surv(time, status) ~ x1 + x2 + x3, data=df_v, dist='lognormal')",
        "stopifnot(max(abs(c(coef(aln), aln$scale, as.numeric(logLik(aln))) - vals$aft_ln)) < 1e-5)",
        "all <- survreg(Surv(time, status) ~ x1 + x2 + x3, data=df_v, dist='loglogistic')",
        "stopifnot(max(abs(c(coef(all), all$scale, as.numeric(logLik(all))) - vals$aft_ll)) < 1e-5)",
        "# Time series",
        "r_acf <- as.numeric(stats::acf(vals$nile, lag.max=8, plot=FALSE)$acf)",
        "stopifnot(max(abs(r_acf - vals$acf)) < 1e-10)",
        "r_pacf <- as.numeric(stats::pacf(vals$nile, lag.max=8, plot=FALSE)$acf)",
        "stopifnot(max(abs(r_pacf - vals$pacf)) < 1e-10)",
        "r_lb <- stats::Box.test(vals$nile, lag=10, type='Ljung-Box')",
        "stopifnot(max(abs(c(r_lb$statistic, r_lb$p.value) - vals$lb)) < 1e-10)",
        "air_ts <- ts(vals$air, frequency=12)",
        "r_stl <- stats::stl(air_ts, s.window=13, s.degree=0, t.degree=1, l.degree=1, inner=2, outer=0)",
        "stopifnot(max(abs(as.numeric(r_stl$time.series[,'trend']) - vals$stl_t) / pmax(1, abs(vals$stl_t))) < 0.01)",
        "stopifnot(cor(as.numeric(r_stl$time.series[,'seasonal']), vals$stl_s) > 0.995)",
        "r_hw <- stats::HoltWinters(air_ts, seasonal='additive')",
        "r_hw_fc <- as.numeric(predict(r_hw, n.ahead=6))",
        "stopifnot(max(abs(r_hw_fc - vals$ets_fc) / pmax(1, abs(r_hw_fc))) < 0.08)",
        "r_ar <- stats::arima(vals$nile, order=c(1, 1, 1), method='ML')",
        "stopifnot(max(abs(coef(r_ar) - vals$ar_coef)) < 1e-3)",
        "stopifnot(abs(as.numeric(logLik(r_ar)) - vals$ar_ll) < 0.05)",
        "r_ar_fc <- as.numeric(predict(r_ar, n.ahead=4)$pred)",
        "stopifnot(max(abs(r_ar_fc - vals$ar_fc)) < 0.5)",
        "cat('R_OK survival::{survfit,survdiff,coxph,cox.zph,survreg} + stats::{acf,pacf,Box.test,stl,HoltWinters,arima}\\n')"
      ]
    in
      runRScript (#workDir c, "tier2_r_surv_tsa", rData, rScript)
    end

  (* ====================================================================== *)
  (* TIER 3: Auto-Detected Optional Oracles (statsmodels/lme4/arch/lifelines/arviz) *)
  (* ====================================================================== *)

  fun caseTier3Statsmodels (c : ctx) () : bool * string =
    let
      val x = T.fromList TD.f64 ([10, 2], [
        1.0, 1.0,  1.0, 2.0,  1.0, 3.0,  1.0, 4.0,  1.0, 5.0,
        1.0, 6.0,  1.0, 7.0,  1.0, 8.0,  1.0, 9.0,  1.0, 10.0
      ])
      val y = f64Vec [2.3, 4.1, 5.5, 8.4, 9.8, 12.6, 13.5, 16.9, 17.8, 21.2]
      val fitHc3 = Regression.fitOls {
        x = x, y = y, weights = NONE, featureNames = NONE,
        covType = Regression.CovHC3, alpha = 0.05
      }
      val fitHac = Regression.withCovType (Regression.CovHAC {maxLag = SOME 2, kernel = "bartlett"}) fitHc3
      val qFit = Regression.fitQuantile {
        tau = 0.5, seMethod = "nid", bootstrapReps = 0, seed = 0w1, alpha = 0.05
      } {x = x, y = y, featureNames = NONE}
      val arSim = StatsDataset.makeArimaSeries {
        n = 50, ar = Vector.fromList [0.5], ma = Vector.fromList [], d = 0,
        sigma = 0.5, mean = 0.0, seed = 0w19
      }
      val arFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 0}, trend = false} (#y arSim)
      val varSim = StatsDataset.makeVarSeries {n = 60, nVars = 2, lags = 1, seed = 0w29}
      val varFit = TimeSeries.fitVar {
        lags = SOME 1, maxLag = 4, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE
      } (#y varSim)

      val pyData = [
        "x|" ^ fmtRealList (T.toList x),
        "y|" ^ fmtRealList (T.toList y),
        "hc3_cov|" ^ fmtRealList (T.toList (Regression.covParams fitHc3)),
        "hac_cov|" ^ fmtRealList (T.toList (Regression.covParams fitHac)),
        "q_b|" ^ fmtRealList (Vector.foldr (fn (r, a) => #estimate r :: a) [] (Regression.quantileCoefTable qFit)),
        "yar|" ^ fmtRealList (T.toList (#y arSim)),
        "ar_ll|" ^ fmtReal (#logLik (TimeSeries.arimaSummary arFit)),
        "yvar|" ^ fmtRealList (T.toList (#y varSim)),
        "var_ll|" ^ fmtReal (#logLik (TimeSeries.varSummary varFit))
      ]
      val pyScript = [
        "import sys, numpy as np, statsmodels.api as sm",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "X = vals['x'].reshape(10, 2); y = vals['y']",
        "m_hc3 = sm.OLS(y, X).fit(cov_type='HC3')",
        "assert np.allclose(vals['hc3_cov'], m_hc3.cov_params().ravel(), rtol=1e-8, atol=1e-8)",
        "m_hac = sm.OLS(y, X).fit(cov_type='HAC', cov_kwds={'maxlags': 2})",
        "assert np.allclose(vals['hac_cov'], m_hac.cov_params().ravel(), rtol=1e-8, atol=1e-8)",
        "mq = sm.QuantReg(y, X).fit(q=0.5)",
        "assert np.allclose(vals['q_b'], mq.params, rtol=1e-4, atol=1e-4)",
        "ms = sm.tsa.SARIMAX(vals['yar'], order=(1,0,0), trend='n').fit(disp=False)",
        "assert abs(vals['ar_ll'] - ms.llf) < 0.05",
        "mv = sm.tsa.VAR(vals['yvar'].reshape(60, 2)).fit(1)",
        "assert abs(vals['var_ll'] - mv.llf) < 0.5",
        "print('PY_OK statsmodels HC3/HAC/QuantReg/SARIMAX/VAR')"
      ]
    in
      runPythonScript (#workDir c, "tier3_statsmodels", pyData, pyScript)
    end

  fun caseTier3RLme4 (c : ctx) () : bool * string =
    let
      val md = StatsDataset.makeMixedData {
        nGroups = 6, nPerGroup = 6, nFeatures = 2, randomSlope = false,
        tau0 = 1.0, tau1 = 0.0, sigma = 0.5, seed = 0w44
      }
      val fit = MixedEffects.fitLmer {
        reml = true, x = #x md, y = #y md,
        random = [MixedEffects.RandomIntercept {name = "grp", group = #group md}],
        weights = NONE, offset = NONE, featureNames = NONE, maxIter = 200, tol = 1.0e~8, alpha = 0.05
      }
      val rData = [
        "x|" ^ fmtRealList (T.toList (#x md)),
        "y|" ^ fmtRealList (T.toList (#y md)),
        "g|" ^ fmtI64List (T.toList (#group md)),
        "b|" ^ fmtRealList (T.toList (MixedEffects.lmerParams fit)),
        "ll|" ^ fmtReal (#logLik (MixedEffects.summaryLmer fit))
      ]
      val rScript = [
        "args <- commandArgs(trailingOnly=TRUE)",
        "vals <- list()",
        "for (ln in readLines(args[1])) { p <- strsplit(ln, '|', fixed=TRUE)[[1]]; vals[[p[1]]] <- as.numeric(strsplit(trimws(p[2]), '[[:space:]]+')[[1]]) }",
        "X <- matrix(vals$x, ncol=2, byrow=TRUE)",
        "m <- lme4::lmer(vals$y ~ X[,2] + (1|vals$g), REML=TRUE)",
        "stopifnot(max(abs(lme4::fixef(m) - vals$b)) < 1e-5)",
        "stopifnot(abs(as.numeric(logLik(m)) - vals$ll) < 1e-4)",
        "cat('R_OK lme4::lmer\\n')"
      ]
    in
      runRScript (#workDir c, "tier3_r_lme4", rData, rScript)
    end

  fun caseTier3Arch (c : ctx) () : bool * string =
    let
      val gs = StatsDataset.makeGarchSeries {
        n = 150, omega = 0.05, alpha = Vector.fromList [0.1], beta = Vector.fromList [0.8],
        mu = 0.0, seed = 0w77
      }
      val gFit = TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovNormal, p = 1, q = 1,
        meanOrder = 0, includeMean = true
      } (#y gs)
      val pyData = [
        "y|" ^ fmtRealList (T.toList (#y gs)),
        "ll|" ^ fmtReal (#logLik (TimeSeries.garchSummary gFit))
      ]
      val pyScript = [
        "import sys, numpy as np; from arch import arch_model",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "res = arch_model(vals['y'], vol='Garch', p=1, q=1, mean='Constant', dist='normal').fit(disp='off')",
        "assert abs(vals['ll'] - res.loglikelihood) < 1.0",
        "print('PY_OK arch GARCH(1,1)')"
      ]
    in
      runPythonScript (#workDir c, "tier3_arch", pyData, pyScript)
    end

  fun caseTier3Lifelines (c : ctx) () : bool * string =
    let
      val t = f64Vec [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
      val e = i64Vec [1, 2, 0, 1, 2, 1]
      val aj = Survival.aalenJohansen {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95}
      val pyData = [
        "t|" ^ fmtRealList (T.toList t),
        "e|" ^ fmtI64List (T.toList e),
        "cif1|" ^ fmtRealList (List.tabulate (hd (T.shape (#cif aj)), fn i => T.get (#cif aj, [i, 0])))
      ]
      val pyScript = [
        "import sys, numpy as np; from lifelines import AalenJohansenFitter",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "aj = AalenJohansenFitter(calculate_variance=False).fit(vals['t'], vals['e'], event_of_interest=1)",
        "assert abs(float(aj.cumulative_density_.iloc[-1, 0]) - float(vals['cif1'][-1])) < 1e-6",
        "print('PY_OK lifelines AalenJohansenFitter')"
      ]
    in
      runPythonScript (#workDir c, "tier3_lifelines", pyData, pyScript)
    end

  fun caseTier3ArvizCmdstan (c : ctx) () : bool * string =
    let
      val draws = T.fromList TD.f64 ([2, 16], [
        0.1, ~0.4, 0.2, 0.7, ~0.2, 0.5, ~0.1, 0.3, 0.4, ~0.3, 0.0, 0.6, ~0.5, 0.2, 0.1, ~0.2,
        ~0.1, 0.3, ~0.3, 0.6, 0.2, ~0.4, 0.1, 0.5, ~0.2, 0.4, 0.3, ~0.1, 0.0, ~0.3, 0.2, 0.1
      ])
      val rhat = McmcDiag.rHat draws
      val essB = McmcDiag.essBulk draws
      val essT = McmcDiag.essTail draws
      val pyData = [
        "draws|" ^ fmtRealList (T.toList draws),
        "diag|" ^ fmtRealList [rhat, essB, essT]
      ]
      val pyScript = [
        "import sys, numpy as np, arviz as az",
        "vals = {k: np.array([float(x) for x in v.split()]) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
        "arr = vals['draws'].reshape(2, 16)",
        "assert abs(vals['diag'][0] - float(az.rhat(arr))) < 0.05",
        "assert abs(vals['diag'][1] - float(az.ess(arr, method='bulk'))) < 3.0",
        "print('PY_OK arviz rhat/ess')"
      ]
    in
      runPythonScript (#workDir c, "tier3_arviz", pyData, pyScript)
    end

  (* ---- CLI Entry Point ---- *)

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external statsconf [OPTIONS]\n",
      "  --no-oracle              Run Tier 1 offline KATs, NIST StRD & certificates only\n",
      "  --require-oracles        Fail if any Tier 2 oracle check is skipped\n",
      "  --oracle-check           Alias for --require-oracles\n",
      "  --with-optional-oracles  Fail if any Tier 3 optional oracle check is skipped\n",
      "  --only NAME              Run only the named check group (or prefix)\n",
      "  --filter SUBSTR          Run only check groups matching SUBSTR\n",
      "  --list                   List available check groups\n",
      "  --max-print N            Cap failure details printed (default 30)\n",
      "  -v, --verbose            Print verbose diagnostics\n",
      "  -h, --help               Show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef = ref true
      val requireTier2Ref = ref false
      val requireTier3Ref = ref false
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
        | parse ("--no-oracle" :: r) = (oracleRef := false; requireTier2Ref := false; requireTier3Ref := false; parse r)
        | parse ("--require-oracles" :: r) = (oracleRef := true; requireTier2Ref := true; parse r)
        | parse ("--oracle-check" :: r) = (oracleRef := true; requireTier2Ref := true; parse r)
        | parse ("--with-optional-oracles" :: r) = (oracleRef := true; requireTier3Ref := true; parse r)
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
                  (print ("FAIL statsconf: unknown case '" ^ nm ^ "'\n");
                   Posix.Process.exit 0w1)
                else ()
            | NONE => ()
          val shouldFail =
            ConfHarness.withTempDir "statsconf" (fn workDir =>
              let
                val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                val () = if !oracleRef then printOracleBanner orcs else ()
                val tally = ConfHarness.newTally {suite = "statsconf", maxPrint = !maxPrintRef}
                val tier2SkipN = ref 0
                val tier3SkipN = ref 0
                val totalN = ref 0
                val c : ctx = {
                  oracleEnabled = !oracleRef,
                  requireTier2 = !requireTier2Ref,
                  requireTier3 = !requireTier3Ref,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = #verbose opts,
                  onlyName = !onlyRef,
                  opts = opts,
                  tally = tally,
                  tier2SkipN = tier2SkipN,
                  tier3SkipN = tier3SkipN,
                  totalN = totalN
                }

                val () = runTier1 (c, "tier1/kats-core", caseTier1KatsCore c)
                val () = runTier1 (c, "tier1/nist-and-certificates", caseTier1NistAndCertificates c)
                val () = runTier1 (c, "tier1/io-rel-plot-goldens", caseTier1IoRelPlotGoldens c)

                val () = runOracleCase (c, false, "tier2/scipy-special-quad-dist",
                  [("numpy+scipy", #numpyScipy orcs)], caseTier2ScipySpecialQuadDist c)
                val () = runOracleCase (c, false, "tier2/r-hypothesis-power-boot",
                  [("R core", #rCore orcs)], caseTier2RHypothesisPowerBoot c)
                val () = runOracleCase (c, false, "tier2/r-regression-glm-gam-lme",
                  [("R core", #rCore orcs)], caseTier2RRegressionGlmGamLme c)
                val () = runOracleCase (c, false, "tier2/r-survival-tsa",
                  [("R core", #rCore orcs)], caseTier2RSurvivalTsa c)

                val () = runOracleCase (c, true, "tier3/statsmodels",
                  [("statsmodels", #statsmodels orcs)], caseTier3Statsmodels c)
                val () = runOracleCase (c, true, "tier3/r-lme4",
                  [("R lme4", #rLme4 orcs)], caseTier3RLme4 c)
                val () = runOracleCase (c, true, "tier3/arch",
                  [("arch", #arch orcs)], caseTier3Arch c)
                val () = runOracleCase (c, true, "tier3/lifelines",
                  [("lifelines", #lifelines orcs)], caseTier3Lifelines c)
                val () = runOracleCase (c, true, "tier3/arviz-cmdstan",
                  [("arviz", #arvizCmdstan orcs)], caseTier3ArvizCmdstan c)

                val st = ConfHarness.finish tally
              in
                (not (OS.Process.isSuccess st))
                orelse (!requireTier2Ref andalso !tier2SkipN > 0)
                orelse (!requireTier3Ref andalso !tier3SkipN > 0)
                orelse (!totalN = 0)
              end)
        in
          if shouldFail then Posix.Process.exit 0w1 else ()
        end
    end
end
