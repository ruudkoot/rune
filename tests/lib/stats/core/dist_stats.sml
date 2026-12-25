(* libraries: test/unit unicode math/float stats/core *)
(* Unit tests for StatsError, StatsLimits, Dist (continuous families), and Stats
   (Welford summary, Hyndman-Fan R1..R9 quantiles, Tukey notched boxplots,
   histograms, 1D/2D KDE, ECDF + DKW band, Q-Q plots, OLS/polyFit CI/PI,
   Cleveland LOESS, correlations, covariance matrices, and correlation matrices). *)
structure StatsCoreDistStatsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun isStatsErr (expected : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expected
    | _ => false

  fun statsErrorAndLimits () =
    let
      val codes = [
        (StatsError.InvalidConfig, "InvalidConfig"),
        (StatsError.InvalidInput, "InvalidInput"),
        (StatsError.ShapeMismatch, "ShapeMismatch"),
        (StatsError.NonFiniteInput, "NonFiniteInput"),
        (StatsError.EmptyData, "EmptyData"),
        (StatsError.InsufficientData, "InsufficientData"),
        (StatsError.RankDeficient, "RankDeficient"),
        (StatsError.SingularMatrix, "SingularMatrix"),
        (StatsError.ConvergenceFailure, "ConvergenceFailure"),
        (StatsError.NonStationary, "NonStationary"),
        (StatsError.InvalidFormula, "InvalidFormula"),
        (StatsError.InvalidDistribution, "InvalidDistribution"),
        (StatsError.LimitExceeded, "LimitExceeded"),
        (StatsError.InvalidFormat, "InvalidFormat"),
        (StatsError.UnsupportedOperation, "UnsupportedOperation")
      ]
      val def = StatsLimits.default
      val str = StatsLimits.strict
      val unl = StatsLimits.unlimited
      val badIntLim : StatsLimits.t = {
        maxSamples = 0,
        maxFeatures = #maxFeatures def,
        maxGroups = #maxGroups def,
        maxChains = #maxChains def,
        maxDraws = #maxDraws def,
        maxTreeDepth = #maxTreeDepth def,
        maxFormulaDepth = #maxFormulaDepth def,
        maxFormulaTerms = #maxFormulaTerms def,
        maxLag = #maxLag def,
        maxOrder = #maxOrder def,
        maxIter = #maxIter def,
        maxExactStates = #maxExactStates def,
        maxBytes = #maxBytes def,
        maxJsonDepth = #maxJsonDepth def
      }
      val badBytesLim : StatsLimits.t = {
        maxSamples = #maxSamples def,
        maxFeatures = #maxFeatures def,
        maxGroups = #maxGroups def,
        maxChains = #maxChains def,
        maxDraws = #maxDraws def,
        maxTreeDepth = #maxTreeDepth def,
        maxFormulaDepth = #maxFormulaDepth def,
        maxFormulaTerms = #maxFormulaTerms def,
        maxLag = #maxLag def,
        maxOrder = #maxOrder def,
        maxIter = #maxIter def,
        maxExactStates = #maxExactStates def,
        maxBytes = IntInf.fromInt ~1,
        maxJsonDepth = #maxJsonDepth def
      }
    in
      check ("StatsError.codeToString all 15 codes",
        List.all (fn (c, s) => StatsError.codeToString c = s) codes);
      check ("StatsError.format",
        StatsError.format {code = StatsError.EmptyData, message = "empty"} = "[EmptyData] empty");
      Expect.raises ("StatsError.fail raises Error",
        isStatsErr StatsError.InvalidDistribution,
        fn () => StatsError.fail (StatsError.InvalidDistribution, "bad dist"));
      check ("StatsLimits.default exact values",
        #maxSamples def = 10000000
        andalso #maxFeatures def = 1000000
        andalso #maxGroups def = 1000000
        andalso #maxChains def = 64
        andalso #maxDraws def = 1000000
        andalso #maxTreeDepth def = 16
        andalso #maxFormulaDepth def = 64
        andalso #maxFormulaTerms def = 1024
        andalso #maxLag def = 10000
        andalso #maxOrder def = 100
        andalso #maxIter def = 100000
        andalso #maxExactStates def = 1000000
        andalso #maxBytes def = IntInf.fromInt 536870912
        andalso #maxJsonDepth def = 512);
      check ("StatsLimits.strict tight bounds <= default",
        #maxSamples str < #maxSamples def
        andalso IntInf.<= (#maxBytes str, IntInf.fromInt 2097152));
      check ("StatsLimits.unlimited >= default",
        #maxSamples unl >= #maxSamples def
        andalso IntInf.>= (#maxBytes unl, #maxBytes def));
      StatsLimits.validate def;
      StatsLimits.validate str;
      StatsLimits.validate unl;
      check ("StatsLimits.validate succeeds on default/strict/unlimited", true);
      Expect.raises ("StatsLimits.validate rejects maxSamples = 0",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsLimits.validate badIntLim);
      Expect.raises ("StatsLimits.validate rejects maxBytes < 0",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsLimits.validate badBytesLim)
    end

  fun distAllTenFamilies () =
    let
      val families : (string * Dist.t * real list) list = [
        ("Normal", Dist.Normal {mu = 2.5, sigma = 1.8}, [0.001, 0.1, 0.5, 0.9, 0.999]),
        ("Uniform", Dist.Uniform {a = ~3.0, b = 5.0}, [0.0, 0.25, 0.5, 0.75, 1.0]),
        ("StudentT df=1", Dist.StudentT {df = 1.0}, [0.05, 0.25, 0.5, 0.75, 0.95]),
        ("StudentT df=2", Dist.StudentT {df = 2.0}, [0.05, 0.25, 0.5, 0.75, 0.95]),
        ("StudentT df=7", Dist.StudentT {df = 7.0}, [0.001, 0.025, 0.5, 0.975, 0.999]),
        ("ChiSquare df=5", Dist.ChiSquare {df = 5.0}, [0.01, 0.25, 0.5, 0.95, 0.99]),
        ("FisherF (4, 12)", Dist.FisherF {df1 = 4.0, df2 = 12.0}, [0.05, 0.25, 0.5, 0.95, 0.99]),
        ("Exponential rate=2.5", Dist.Exponential {rate = 2.5}, [0.01, 0.25, 0.5, 0.9, 0.999]),
        ("Gamma (0.4, 2.0)", Dist.GammaDist {shape = 0.4, rate = 2.0}, [0.05, 0.25, 0.5, 0.9, 0.99]),
        ("Gamma (6.5, 1.5)", Dist.GammaDist {shape = 6.5, rate = 1.5}, [0.01, 0.25, 0.5, 0.95, 0.999]),
        ("Beta (0.5, 0.5)", Dist.BetaDist {alpha = 0.5, beta = 0.5}, [0.05, 0.25, 0.5, 0.75, 0.95]),
        ("Beta (2.5, 5.0)", Dist.BetaDist {alpha = 2.5, beta = 5.0}, [0.01, 0.25, 0.5, 0.9, 0.99]),
        ("LogNormal", Dist.LogNormal {muLog = 0.5, sigmaLog = 0.8}, [0.01, 0.25, 0.5, 0.9, 0.99]),
        ("Weibull (1.8, 3.0)", Dist.Weibull {shape = 1.8, scale = 3.0}, [0.01, 0.25, 0.5, 0.9, 0.99])
      ]
      val stdN = Dist.Normal {mu = 0.0, sigma = 1.0}
    in
      List.app (fn (name, d, ps) =>
        List.app (fn p =>
          let
            val x = Dist.quantile d p
            val c = Dist.cdf d x
            val s = Dist.sf d x
            val pv = Dist.pdf d x
            val lpv = Dist.logPdf d x
          in
            check (name ^ " cdf(quantile p) = p", approx (1.0e~12, c, p));
            check (name ^ " cdf + sf = 1", approx (1.0e~14, c + s, 1.0));
            check (name ^ " exp(logPdf) = pdf",
              if Real.isFinite lpv then approxRel (1.0e~13, 1.0e~15, Math.exp lpv, pv) else true)
          end) ps) families;
      check ("Normal extreme tail qnorm(1e-12)",
        approxRel (1.0e~14, 0.0, Dist.quantile stdN 1.0e~12, ~7.034483825301131));
      check ("Normal extreme tail cdf(qnorm(1e-12))",
        approxRel (1.0e~13, 0.0, Dist.cdf stdN (Dist.quantile stdN 1.0e~12), 1.0e~12));
      check ("Normal extreme tail sf(qnorm(1-1e-12))",
        let val pHi = 1.0 - 1.0e~12
        in approxRel (1.0e~13, 0.0, Dist.sf stdN (Dist.quantile stdN pHi), 1.0 - pHi) end);
      check ("StudentT df=1 mean/var NONE",
        not (Option.isSome (Dist.mean (Dist.StudentT {df = 1.0})))
        andalso not (Option.isSome (Dist.variance (Dist.StudentT {df = 1.0}))));
      check ("StudentT df=2 mean=0 var=NONE",
        approx (0.0, Option.valOf (Dist.mean (Dist.StudentT {df = 2.0})), 0.0)
        andalso not (Option.isSome (Dist.variance (Dist.StudentT {df = 2.0}))));
      check ("FisherF df2=2 mean/var NONE",
        not (Option.isSome (Dist.mean (Dist.FisherF {df1 = 3.0, df2 = 2.0})))
        andalso not (Option.isSome (Dist.variance (Dist.FisherF {df1 = 3.0, df2 = 4.0}))));
      check ("Gamma mean/var",
        approx (1.0e~14, Option.valOf (Dist.mean (Dist.GammaDist {shape = 6.0, rate = 2.0})), 3.0)
        andalso approx (1.0e~14, Option.valOf (Dist.variance (Dist.GammaDist {shape = 6.0, rate = 2.0})), 1.5));
      Expect.raises ("Invalid sigma raises StatsError InvalidDistribution",
        isStatsErr StatsError.InvalidDistribution,
        fn () => Dist.pdf (Dist.Normal {mu = 0.0, sigma = 0.0}) 0.0);
      Expect.raises ("Invalid p raises StatsError InvalidInput",
        isStatsErr StatsError.InvalidInput,
        fn () => Dist.quantile stdN 1.1)
    end

  fun statsSummaryQuantilesBoxplot () =
    let
      (* Welford shift invariance on 1e9 + [1, 2, 3, 4, 5] *)
      val shifted = Vector.fromList [1.0e9 + 1.0, 1.0e9 + 2.0, 1.0e9 + 3.0, 1.0e9 + 4.0, 1.0e9 + 5.0]
      val sShift = Stats.summarize shifted
      val xs = Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0]
      val qTypes = [Stats.R1, Stats.R2, Stats.R3, Stats.R4, Stats.R5, Stats.R6, Stats.R7, Stats.R8, Stats.R9]
      val boxData = Vector.fromList [~20.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 35.0]
      val bp = Stats.boxplot boxData
      val expNotchHalf = 1.58 * (#q75 bp - #q25 bp) / Math.sqrt 11.0
    in
      check ("Welford shifted variance = 2.5", approx (1.0e~12, #variance sShift, 2.5));
      check ("Welford shifted sd", approx (1.0e~12, #sd sShift, Math.sqrt 2.5));
      check ("Welford shifted mad = 1.0", approx (1.0e~12, #mad sShift, 1.0));
      check ("Welford shifted skewness = 0", approx (1.0e~12, #skewness sShift, 0.0));
      List.app (fn qt =>
        let
          val qs = Stats.quantiles qt (xs, Vector.fromList [0.0, 0.25, 0.5, 0.75, 1.0])
        in
          check ("quantile bounds & monotone",
            approx (1.0e~14, Vector.sub (qs, 0), 1.0)
            andalso approx (1.0e~14, Vector.sub (qs, 4), 10.0)
            andalso Vector.sub (qs, 1) <= Vector.sub (qs, 2)
            andalso Vector.sub (qs, 2) <= Vector.sub (qs, 3))
        end) qTypes;
      check ("R7 median = 5.5", approx (1.0e~14, Stats.quantile Stats.R7 (xs, 0.5), 5.5));
      check ("boxplot whiskers retract to in-fence points",
        approx (1.0e~14, #loWhisker bp, 1.0) andalso approx (1.0e~14, #hiWhisker bp, 9.0));
      check ("boxplot outliers",
        Vector.length (#outliers bp) = 2
        andalso approx (1.0e~14, Vector.sub (#outliers bp, 0), ~20.0)
        andalso approx (1.0e~14, Vector.sub (#outliers bp, 1), 35.0));
      check ("boxplot 1.58*IQR/sqrt(n) notches",
        approx (1.0e~13, #notchLo bp, #median bp - expNotchHalf)
        andalso approx (1.0e~13, #notchHi bp, #median bp + expNotchHalf))
    end

  fun statsHistKdeEcdfQq () =
    let
      (* Bimodal sample around -4 and +4 *)
      val bimodal = Vector.tabulate (60, fn i =>
        let
          val k = i mod 30
          val offset = (Real.fromInt k - 14.5) * 0.08
        in
          if i < 30 then ~4.0 + offset else 4.0 + offset
        end)
      val rules = [
        Stats.FreedmanDiaconis,
        Stats.Scott,
        Stats.Sturges,
        Stats.Doane,
        Stats.FixedBins 8,
        Stats.ExplicitEdges (Vector.fromList [~6.0, ~2.0, 0.0, 2.0, 6.0])
      ]
      val kernels = [
        Stats.GaussianKernel,
        Stats.EpanechnikovKernel,
        Stats.TriangularKernel,
        Stats.CosineKernel
      ]
      val kdeSilv = Stats.kde1d {kernel = Stats.GaussianKernel, bandwidth = Stats.Silverman, gridSize = 200, range = NONE} bimodal
      val kdeSj = Stats.kde1d {kernel = Stats.GaussianKernel, bandwidth = Stats.SheatherJones, gridSize = 200, range = NONE} bimodal
      val kdeScott = Stats.kde1d {kernel = Stats.GaussianKernel, bandwidth = Stats.ScottBw, gridSize = 200, range = NONE} bimodal

      fun trapArea (xs : real vector, ys : real vector) =
        let
          val n = Vector.length xs
          fun loop (i, acc) =
            if i >= n - 1 then acc
            else
              let
                val dx = Vector.sub (xs, i + 1) - Vector.sub (xs, i)
                val avg = 0.5 * (Vector.sub (ys, i) + Vector.sub (ys, i + 1))
              in
                loop (i + 1, acc + dx * avg)
              end
        in
          loop (0, 0.0)
        end

      (* 2D KDE integral check *)
      val x2 = Vector.tabulate (25, fn i => Real.fromInt (i mod 5) * 0.5)
      val y2 = Vector.tabulate (25, fn i => Real.fromInt (i div 5) * 0.5)
      val k2 = Stats.kde2d {gridX = 35, gridY = 35, xRange = NONE, yRange = NONE} (x2, y2)
      val dx2 = Vector.sub (#xs k2, 1) - Vector.sub (#xs k2, 0)
      val dy2 = Vector.sub (#ys k2, 1) - Vector.sub (#ys k2, 0)
      val vol2 = Vector.foldl (fn (v, acc) => acc + v) 0.0 (#z k2) * dx2 * dy2

      (* ECDF & Q-Q *)
      val ec = Stats.ecdf (Vector.fromList [3.0, 1.0, 2.0, 2.0, 5.0])
      val qq = Stats.qqNormal (Vector.tabulate (40, fn i =>
        Dist.quantile (Dist.Normal {mu = 10.0, sigma = 2.0}) ((Real.fromInt i + 0.5) / 40.0)))
      val qqExp = Stats.qqDist (Dist.Exponential {rate = 1.0})
        (Vector.fromList [0.1, 0.3, 0.6, 1.1, 1.8, 2.9])
    in
      List.app (fn r =>
        let
          val h = Stats.histogram r bimodal
          val cntSum = Vector.foldl (op +) 0 (#counts h)
          val nBins = Vector.length (#counts h)
          val area =
            List.foldl (fn (i, acc) =>
              acc + Vector.sub (#densities h, i) * (Vector.sub (#edges h, i + 1) - Vector.sub (#edges h, i)))
              0.0 (List.tabulate (nBins, fn i => i))
        in
          check ("histogram counts sum = n", cntSum = 60);
          check ("histogram densities integrate to 1", approx (1.0e~12, area, 1.0))
        end) rules;
      List.app (fn k =>
        let
          val kd = Stats.kde1d {kernel = k, bandwidth = Stats.FixedBw 0.8, gridSize = 250, range = NONE} bimodal
          val area = trapArea (#xs kd, #densities kd)
        in
          check ("kde1d kernel integrates to ~1", approx (0.02, area, 1.0))
        end) kernels;
      check ("SheatherJones tighter than Silverman on bimodal", #bw kdeSj < #bw kdeSilv);
      check ("ScottBw positive", #bw kdeScott > 0.0);
      check ("kde2d integrates to ~1", approx (0.05, vol2, 1.0));
      check ("ecdf unique xs and monotone ps",
        Vector.length (#xs ec) = 4
        andalso approx (1.0e~14, Vector.sub (#ps ec, 1), 0.6)
        andalso approx (1.0e~14, Vector.sub (#ps ec, 3), 1.0)
        andalso approx (1.0e~14, #dkwBand95 ec, Math.sqrt (Math.ln 40.0 / 10.0)));
      check ("qqNormal recovers mu=10, sigma=2",
        approx (0.01, #intercept qq, 10.0) andalso approx (0.08, #slope qq, 2.0));
      check ("qqNormal 95% envelope wraps line",
        List.all (fn i =>
          Vector.sub (#ci95Lo qq, i) < Vector.sub (#ci95Hi qq, i))
          (List.tabulate (40, fn i => i)));
      check ("qqDist exponential finite positive slope", #slope qqExp > 0.0)
    end

  fun statsOlsPolyLoessCorr () =
    let
      (* OLS with noise *)
      val xs = Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
      val ys = Vector.fromList [3.1, 4.9, 7.2, 8.8, 11.1, 13.0, 14.8, 17.1]
      val fit = Stats.ols (xs, ys)
      val pr = #predict fit 4.5

      (* PolyFit degree 3 exact *)
      val px = Vector.tabulate (15, fn i => ~3.0 + 0.5 * Real.fromInt i)
      val py = Vector.map (fn x => 1.5 - 2.0 * x + 0.5 * x * x + 0.25 * x * x * x) px
      val pf = Stats.polyFit 3 (px, py)
      val pfPred = #predict pf 1.25

      (* Cleveland LOESS with gross outlier: robustIters = 2 rejects outlier *)
      val lx = Vector.tabulate (41, fn i => Real.fromInt i * 0.15)
      val lyClean = Vector.map Math.sin lx
      val lyOutlier = Vector.tabulate (41, fn i =>
        if i = 20 then Math.sin (Vector.sub (lx, i)) + 25.0
        else Vector.sub (lyClean, i))
      val lNonRob = Stats.loess {span = 0.35, degree = 1, robustIters = 0} (lx, lyOutlier)
      val lRob = Stats.loess {span = 0.35, degree = 1, robustIters = 3} (lx, lyOutlier)
      val lQuad = Stats.loess {span = 0.4, degree = 2, robustIters = 2} (lx, lyClean)
      val xMid = Vector.sub (lx, 20)
      val yTrue = Math.sin xMid
      val errNonRob = Real.abs (#mean (#eval lNonRob xMid) - yTrue)
      val errRob = Real.abs (#mean (#eval lRob xMid) - yTrue)
      val qEval = #eval lQuad xMid

      (* Correlations & covariance/correlation matrices *)
      val c1 = Vector.fromList [1.0, 2.0, 2.0, 4.0, 5.0]
      val c2 = Vector.fromList [2.0, 4.0, 5.0, 8.0, 10.0]
      val c3 = Vector.fromList [5.0, 4.0, 3.0, 2.0, 1.0]
      val cov = Stats.covMatrix (Vector.fromList [c1, c2])
      val cor = Stats.corMatrix (Vector.fromList [c1, c2, c3])
      val r12 = Stats.corPearson (c1, c2)
      val r13 = Stats.corPearson (c1, c3)
      val r23 = Stats.corPearson (c2, c3)
      val nanVal = 0.0 / 0.0
    in
      check ("OLS slope near 2", approx (0.05, #slope fit, 2.0));
      check ("OLS R^2 > 0.99", #rSquared fit > 0.99 andalso #adjRSquared fit <= #rSquared fit);
      check ("OLS CI narrower than PI",
        #pi95Lo pr < #ci95Lo pr andalso #ci95Lo pr < #mean pr
        andalso #mean pr < #ci95Hi pr andalso #ci95Hi pr < #pi95Hi pr);
      check ("OLS slope p-value tiny", #slopePValue fit < 1.0e~6);
      check ("polyFit exact cubic coeffs",
        approx (1.0e~12, Vector.sub (#coeffs pf, 0), 1.5)
        andalso approx (1.0e~12, Vector.sub (#coeffs pf, 1), ~2.0)
        andalso approx (1.0e~12, Vector.sub (#coeffs pf, 2), 0.5)
        andalso approx (1.0e~12, Vector.sub (#coeffs pf, 3), 0.25));
      check ("polyFit exact predict",
        approx (1.0e~12, #mean pfPred, 1.5 - 2.0 * 1.25 + 0.5 * 1.25 * 1.25 + 0.25 * 1.25 * 1.25 * 1.25));
      check ("LOESS robust rejects +25 outlier", errRob < 0.15 andalso errRob < 0.1 * errNonRob);
      check ("LOESS quadratic smooth sin", approx (0.02, #mean qEval, yTrue) andalso #se qEval >= 0.0);
      check ("corPearson in [0.95, 1]",
        r12 > 0.95 andalso r12 <= 1.0);
      check ("corSpearman with ties > 0.95",
        let val r = Stats.corSpearman (c1, c2) in r > 0.95 andalso r <= 1.0 end);
      check ("covMatrix symmetric and diag = variance",
        approx (1.0e~14, RealVector.sub (Vector.sub (cov, 0), 1), RealVector.sub (Vector.sub (cov, 1), 0))
        andalso approx (1.0e~14, RealVector.sub (Vector.sub (cov, 0), 0), #variance (Stats.summarize c1))
        andalso approx (1.0e~14, RealVector.sub (Vector.sub (cov, 1), 1), #variance (Stats.summarize c2)));
      check ("corMatrix diag = 1, symmetric, matches corPearson",
        Vector.length cor = 3
        andalso Real.== (RealVector.sub (Vector.sub (cor, 0), 0), 1.0)
        andalso Real.== (RealVector.sub (Vector.sub (cor, 1), 1), 1.0)
        andalso Real.== (RealVector.sub (Vector.sub (cor, 2), 2), 1.0)
        andalso Real.== (RealVector.sub (Vector.sub (cor, 0), 1), RealVector.sub (Vector.sub (cor, 1), 0))
        andalso Real.== (RealVector.sub (Vector.sub (cor, 0), 2), RealVector.sub (Vector.sub (cor, 2), 0))
        andalso Real.== (RealVector.sub (Vector.sub (cor, 1), 2), RealVector.sub (Vector.sub (cor, 2), 1))
        andalso approx (1.0e~14, RealVector.sub (Vector.sub (cor, 0), 1), r12)
        andalso approx (1.0e~14, RealVector.sub (Vector.sub (cor, 0), 2), r13)
        andalso approx (1.0e~14, RealVector.sub (Vector.sub (cor, 1), 2), r23));
      Expect.raises ("corMatrix empty raises EmptyData",
        isStatsErr StatsError.EmptyData,
        fn () => Stats.corMatrix (Vector.fromList []));
      Expect.raises ("corMatrix n < 2 raises InsufficientData",
        isStatsErr StatsError.InsufficientData,
        fn () => Stats.corMatrix (Vector.fromList [Vector.fromList [1.0], Vector.fromList [2.0]]));
      Expect.raises ("corMatrix mismatched lengths raises ShapeMismatch",
        isStatsErr StatsError.ShapeMismatch,
        fn () => Stats.corMatrix (Vector.fromList [Vector.fromList [1.0, 2.0], Vector.fromList [1.0]]));
      Expect.raises ("corMatrix NaN raises NonFiniteInput",
        isStatsErr StatsError.NonFiniteInput,
        fn () => Stats.corMatrix (Vector.fromList [Vector.fromList [1.0, nanVal], Vector.fromList [1.0, 2.0]]));
      Expect.raises ("corMatrix zero variance raises InvalidInput",
        isStatsErr StatsError.InvalidInput,
        fn () => Stats.corMatrix (Vector.fromList [c1, Vector.fromList [3.0, 3.0, 3.0, 3.0, 3.0]]))
    end

  val tests =
    Test.describe "stats/core/dist_stats"
      [Test.it "stats-error-and-limits" statsErrorAndLimits,
       Test.it "dist-all-ten-families" distAllTenFamilies,
       Test.it "stats-summary-quantiles-boxplot" statsSummaryQuantilesBoxplot,
       Test.it "stats-hist-kde-ecdf-qq" statsHistKdeEcdfQq,
       Test.it "stats-ols-poly-loess-corr" statsOlsPolyLoessCorr]
end

structure StatsCoreDistStatsTestsMain =
  Main (struct val name = "stats/core/dist_stats" val tests = StatsCoreDistStatsTests.tests end)
val () = StatsCoreDistStatsTestsMain.main ()
