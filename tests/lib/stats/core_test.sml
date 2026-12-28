(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
(* Unit tests for StatsError, StatsDataset, and StatsDist. *)
structure StatsCoreTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun pureRelApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * Real.abs b

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testStatsError () =
    let
      val lim = StatsLimits.default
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
      val codesOk = List.all (fn (c, s) => StatsError.codeToString c = s) codes
    in
      check ("codeToString all 15 codes", codesOk);
      check ("format",
        StatsError.format {code = StatsError.EmptyData, message = "empty"} = "[EmptyData] empty");
      check ("defaultLimits",
        #maxSamples lim = 10000000
        andalso #maxFeatures lim = 1000000
        andalso #maxGroups lim = 1000000
        andalso #maxChains lim = 64
        andalso #maxDraws lim = 1000000
        andalso #maxTreeDepth lim = 16
        andalso #maxFormulaDepth lim = 64
        andalso #maxFormulaTerms lim = 1024
        andalso #maxLag lim = 10000
        andalso #maxOrder lim = 100
        andalso #maxIter lim = 100000
        andalso #maxExactStates lim = 1000000
        andalso #maxBytes lim = IntInf.fromInt 536870912
        andalso #maxJsonDepth lim = 512);
      Expect.raises ("fail raises StatsError.Error",
        isStatsErr StatsError.InvalidDistribution,
        fn () => StatsError.fail (StatsError.InvalidDistribution, "bad dist"))
    end

  fun testNistAndClassicDatasets () =
    let
      val norris = StatsDataset.nistNorris ()
      val pontius = StatsDataset.nistPontius ()
      val longley = StatsDataset.nistLongley ()
      val filip = StatsDataset.nistFilip ()
      val wampler1 = StatsDataset.nistWampler1 ()
      val atm = StatsDataset.nistAtmWtAg ()

      val ansc = StatsDataset.anscombe ()
      val lung = StatsDataset.lungSurvival ()
      val vet = StatsDataset.veteranSurvival ()
      val air = StatsDataset.airPassengers ()
      val nile = StatsDataset.nileFlow ()
      val schools = StatsDataset.eightSchools ()
      val radon = StatsDataset.radonSubset ()
    in
      check ("NIST reg shapes and cert metadata",
        Tensor.shape (#x norris) = [36, 2] andalso Vector.length (#beta norris) = 2
        andalso Tensor.shape (#x pontius) = [40, 3] andalso Vector.length (#beta pontius) = 3
        andalso Tensor.shape (#x longley) = [16, 7] andalso Vector.length (#beta longley) = 7
        andalso Tensor.shape (#x filip) = [82, 11] andalso Vector.length (#beta filip) = 11
        andalso Tensor.shape (#x wampler1) = [21, 6] andalso Vector.length (#beta wampler1) = 6
        andalso approx (1.0e~12, #rSquared wampler1, 1.0));
      check ("NIST AtmWtAg ANOVA",
        Vector.length (#groups atm) = 2
        andalso Tensor.shape (#y atm) = [48]
        andalso #betweenDF atm = 1
        andalso #withinDF atm = 46
        andalso #fStat atm > 15.0);
      check ("Anscombe 4 quartets",
        Vector.length (#quartets ansc) = 4
        andalso Tensor.shape (#x (Vector.sub (#quartets ansc, 0))) = [11]
        andalso Tensor.shape (#y (Vector.sub (#quartets ansc, 3))) = [11]);
      check ("Survival datasets lung & veteran",
        Tensor.shape (#time lung) = [228]
        andalso Vector.length (#phEcog lung) = 228
        andalso Tensor.shape (#time vet) = [137]
        andalso Vector.length (#celltype vet) = 137);
      check ("Time series datasets airPassengers & nileFlow",
        Tensor.shape (#values air) = [144] andalso #freq air = 12 andalso #startYear air = 1949
        andalso Tensor.shape (#values nile) = [100] andalso #startYear nile = 1871);
      check ("Hierarchical datasets eightSchools & radonSubset",
        Tensor.shape (#y schools) = [8] andalso Vector.length (#names schools) = 8
        andalso Tensor.shape (#logRadon radon) = [50] andalso Vector.length (#countyNames radon) = 10)
    end

  fun testSyntheticGenerators () =
    let
      val lin1 = StatsDataset.makeLinearInference {
        nSamples = 40, nFeatures = 4, noiseStd = 0.5, colinear = 0.3, seed = 0w42
      }
      val lin2 = StatsDataset.makeLinearInference {
        nSamples = 40, nFeatures = 4, noiseStd = 0.5, colinear = 0.3, seed = 0w42
      }
      val glmG = StatsDataset.makeGlmData {family = "gaussian", nSamples = 30, nFeatures = 3, seed = 0w1}
      val glmB = StatsDataset.makeGlmData {family = "binomial", nSamples = 30, nFeatures = 3, seed = 0w2}
      val glmP = StatsDataset.makeGlmData {family = "poisson", nSamples = 30, nFeatures = 3, seed = 0w3}
      val glmGam = StatsDataset.makeGlmData {family = "gamma", nSamples = 30, nFeatures = 3, seed = 0w4}
      val glmNb = StatsDataset.makeGlmData {family = "negbin", nSamples = 30, nFeatures = 3, seed = 0w5}
      val mix = StatsDataset.makeMixedData {
        nGroups = 6, nPerGroup = 8, nFeatures = 2, randomSlope = true,
        tau0 = 0.8, tau1 = 0.3, sigma = 0.4, seed = 0w7
      }
      val surv = StatsDataset.makeSurvivalData {
        nSamples = 50, nFeatures = 3, censorRate = 0.25,
        baselineRate = 0.2, baselineShape = 1.5, seed = 0w9
      }
      val arima = StatsDataset.makeArimaSeries {
        n = 60, ar = Vector.fromList [0.6], ma = Vector.fromList [~0.3],
        d = 0, sigma = 0.8, mean = 1.5, seed = 0w11
      }
      val garch = StatsDataset.makeGarchSeries {
        n = 80, omega = 0.05, alpha = Vector.fromList [0.1], beta = Vector.fromList [0.8],
        mu = 0.0, seed = 0w13
      }
      val varS = StatsDataset.makeVarSeries {n = 50, nVars = 2, lags = 2, seed = 0w17}
    in
      check ("makeLinearInference deterministic & shapes",
        Tensor.shape (#x lin1) = [40, 4]
        andalso Tensor.shape (#y lin1) = [40]
        andalso Tensor.shape (#beta lin1) = [4]
        andalso Tensor.allClose {rtol = 0.0, atol = 0.0, equalNan = false} (#y lin1, #y lin2));
      check ("makeGlmData all 5 families",
        Tensor.shape (#y glmG) = [30]
        andalso Tensor.shape (#y glmB) = [30]
        andalso Tensor.shape (#y glmP) = [30]
        andalso Tensor.shape (#y glmGam) = [30]
        andalso Tensor.shape (#y glmNb) = [30]
        andalso List.all (fn y => Real.== (y, 0.0) orelse Real.== (y, 1.0)) (Tensor.toList (#y glmB))
        andalso List.all (fn y => y > 0.0) (Tensor.toList (#y glmGam)));
      check ("makeMixedData shapes",
        Tensor.shape (#x mix) = [48, 2]
        andalso Tensor.shape (#y mix) = [48]
        andalso Tensor.shape (#group mix) = [48]
        andalso Tensor.shape (#bTrue mix) = [6, 2]);
      check ("makeSurvivalData shapes & positive times",
        Tensor.shape (#x surv) = [50, 3]
        andalso Tensor.shape (#time surv) = [50]
        andalso List.all (fn t => t > 0.0) (Tensor.toList (#time surv))
        andalso List.all (fn e => e = Int64.fromInt 0 orelse e = Int64.fromInt 1) (Tensor.toList (#event surv)));
      check ("makeArimaSeries, makeGarchSeries, makeVarSeries shapes",
        Tensor.shape (#y arima) = [60]
        andalso Tensor.shape (#innovations arima) = [60]
        andalso Tensor.shape (#y garch) = [80]
        andalso List.all (fn s => s > 0.0) (Tensor.toList (#sigma garch))
        andalso Tensor.shape (#y varS) = [50, 2]
        andalso List.length (#coefs varS) = 2
        andalso Tensor.shape (#cov varS) = [2, 2]);
      Expect.raises ("makeGarchSeries non-stationary raises",
        isStatsErr StatsError.NonStationary,
        fn () => StatsDataset.makeGarchSeries {
          n = 20, omega = 0.1, alpha = Vector.fromList [0.5], beta = Vector.fromList [0.6],
          mu = 0.0, seed = 0w1
        });
      Expect.raises ("makeArimaSeries rejects unit-root AR(1)",
        isStatsErr StatsError.NonStationary,
        fn () => StatsDataset.makeArimaSeries {
          n = 10, ar = Vector.fromList [1.0], ma = Vector.fromList [],
          d = 0, sigma = 1.0, mean = 0.0, seed = 0w1
        });
      Expect.raises ("makeArimaSeries rejects explosive AR(2)",
        isStatsErr StatsError.NonStationary,
        fn () => StatsDataset.makeArimaSeries {
          n = 10, ar = Vector.fromList [0.5, 0.5], ma = Vector.fromList [],
          d = 0, sigma = 1.0, mean = 0.0, seed = 0w1
        });
      let
        val arMean = StatsDataset.makeArimaSeries {
          n = 400, ar = Vector.fromList [0.6], ma = Vector.fromList [],
          d = 0, sigma = 0.5, mean = 5.0, seed = 0w29
        }
        val yMean = RealVector.foldl (op +) 0.0 (Tensor.toRealVector (#y arMean)) / 400.0
      in
        check ("makeArimaSeries stationary mean equals spec mean (not intercept)",
          approx (0.5, yMean, 5.0))
      end;
      Expect.raises ("makeLinearInference rejects matrix byte-limit bomb",
        isStatsErr StatsError.LimitExceeded,
        fn () => StatsDataset.makeLinearInference {
          nSamples = 100000, nFeatures = 100000, noiseStd = 1.0, colinear = 0.0, seed = 0w1
        })
    end

  fun testExtendedUnivariateDists () =
    let
      val contDists = [
        ("NoncentralChiSquare", StatsDist.NoncentralChiSquare {df = 4.0, ncp = 2.5}, 5.0),
        ("NoncentralT", StatsDist.NoncentralT {df = 6.0, ncp = 1.2}, 1.5),
        ("NoncentralF", StatsDist.NoncentralF {df1 = 3.0, df2 = 10.0, ncp = 2.0}, 2.5),
        ("GEV", StatsDist.GEV {loc = 0.0, scale = 1.0, shape = 0.2}, 0.8),
        ("GPD", StatsDist.GPD {loc = 0.0, scale = 1.0, shape = 0.15}, 1.2),
        ("SkewNormal", StatsDist.SkewNormal {loc = 0.0, scale = 1.0, alpha = 2.0}, 0.7),
        ("VonMises", StatsDist.VonMises {mu = 0.0, kappa = 2.0}, 0.5),
        ("LogLogistic", StatsDist.LogLogistic {alpha = 2.0, beta = 3.0}, 2.0),
        ("BetaPrime", StatsDist.BetaPrime {alpha = 2.0, beta = 3.0}, 0.8)
      ]
      val discDists = [
        ("BetaBinomial", StatsDist.BetaBinomial {n = 10, alpha = 2.0, beta = 3.0}, 4),
        ("ZeroInflatedPoisson", StatsDist.ZeroInflatedPoisson {pi0 = 0.25, lambda = 3.0}, 2),
        ("ZeroInflatedNegBin", StatsDist.ZeroInflatedNegBin {pi0 = 0.2, r = 3.0, p = 0.4}, 3)
      ]
      val g0 = Random.fromSeed 0w99
      val (contOk, g1) =
        List.foldl (fn ((name, d, x), (okAcc, g)) =>
          let
            val p = StatsDist.extPdf d x
            val lp = StatsDist.extLogPdf d x
            val c = StatsDist.extCdf d x
            val s = StatsDist.extSf d x
            val q = StatsDist.extQuantile d c
            val (draws, g') = StatsDist.extSampleN d (10, g)
            val mOpt = StatsDist.extMean d
            val vOpt = StatsDist.extVariance d
            val thisOk =
              p > 0.0 andalso approx (1.0e~12, Math.ln p, lp)
              andalso c >= 0.0 andalso c <= 1.0
              andalso approx (1.0e~12, c + s, 1.0)
              andalso approx (1.0e~5, q, x)
              andalso RealVector.length draws = 10
              andalso Option.isSome mOpt andalso Option.isSome vOpt
          in
            (okAcc andalso thisOk, g')
          end) (true, g0) contDists
      val (discOk, _) =
        List.foldl (fn ((_, d, k), (okAcc, g)) =>
          let
            val pmf = StatsDist.extPmf d k
            val lpmf = StatsDist.extLogPmf d k
            val c = StatsDist.extCdf d (Real.fromInt k)
            val s = StatsDist.extSf d (Real.fromInt k)
            val q = StatsDist.extQuantile d (c - 1.0e~6)
            val (draw1, g') = StatsDist.extSample d g
            val mOpt = StatsDist.extMean d
            val vOpt = StatsDist.extVariance d
            val thisOk =
              pmf > 0.0 andalso approx (1.0e~12, Math.ln pmf, lpmf)
              andalso approx (1.0e~12, c + s, 1.0)
              andalso Real.isFinite draw1
              andalso q >= 0.0
              andalso Option.isSome mOpt andalso Option.isSome vOpt
          in
            (okAcc andalso thisOk, g')
          end) (true, g1) discDists
    in
      check ("All 9 continuous extended families", contOk);
      check ("All 3 discrete extended families", discOk);
      check ("NoncentralChiSquare mean/var exact",
        approx (1.0e~12, Option.valOf (StatsDist.extMean (StatsDist.NoncentralChiSquare {df = 4.0, ncp = 3.0})), 7.0)
        andalso approx (1.0e~12, Option.valOf (StatsDist.extVariance (StatsDist.NoncentralChiSquare {df = 4.0, ncp = 3.0})), 20.0));
      Expect.raises ("Invalid NoncentralChiSquare df <= 0",
        isStatsErr StatsError.InvalidDistribution,
        fn () => StatsDist.extPdf (StatsDist.NoncentralChiSquare {df = 0.0, ncp = 1.0}) 1.0);
      (* Regression: discrete extended & base distributions handle +/-inf and huge finite x without Overflow *)
      let
        val zip = StatsDist.ZeroInflatedPoisson {pi0 = 0.2, lambda = 3.0}
        val bb = StatsDist.BetaBinomial {n = 10, alpha = 2.0, beta = 3.0}
        val zinb = StatsDist.ZeroInflatedNegBin {pi0 = 0.1, r = 2.0, p = 0.5}
        val nctNeg = StatsDist.NoncentralT {df = 10.0, ncp = ~8.0}
        val ncx2Huge = StatsDist.NoncentralChiSquare {df = 5.0, ncp = 2.5e6}
        val ncfHuge = StatsDist.NoncentralF {df1 = 4.0, df2 = 20.0, ncp = 2.5e6}
        val gevTinyPos = StatsDist.GEV {loc = 0.0, scale = 1.0, shape = 1.0e~7}
        val gevTinyNeg = StatsDist.GEV {loc = 0.0, scale = 1.0, shape = ~1.0e~7}
        val llHugeBeta = StatsDist.LogLogistic {alpha = 2.0, beta = 1.0e6}
      in
        check ("Discrete extended CDF/SF/PDF safe on +/-inf and 1e20",
          approx (1.0e~14, StatsDist.extCdf zip Real.negInf, 0.0)
          andalso approx (1.0e~14, StatsDist.extCdf zip Real.posInf, 1.0)
          andalso approx (1.0e~14, StatsDist.extSf zip 1.0e20, 0.0)
          andalso approx (1.0e~14, StatsDist.extPdf zip 1.0e20, 0.0)
          andalso approx (1.0e~14, StatsDist.extCdf bb Real.negInf, 0.0)
          andalso approx (1.0e~14, StatsDist.extCdf bb Real.posInf, 1.0)
          andalso approx (1.0e~14, StatsDist.extCdf zinb 1.0e20, 1.0));
        check ("NoncentralT opposite-sign large-|ncp| zero cancellation",
          approx (1.0e~6, StatsDist.extLogPdf nctNeg 1.0, ~40.0425307573)
          andalso pureRelApprox (1.0e~4, StatsDist.extSf nctNeg 1.0, 7.235360e~19));
        check ("NoncentralChiSquare & NoncentralF huge ncp Sankaran/Patnaik parity",
          approx (1.0e~8, StatsDist.extCdf ncx2Huge (2.5e6 + 5.0), 0.500126156527)
          andalso approx (1.0e~8, StatsDist.extCdf ncfHuge ((4.0 + 2.5e6) / 4.0 * 0.9), 0.3285770416167077)
          andalso approx (1.0e~8, StatsDist.extSf ncfHuge ((4.0 + 2.5e6) / 4.0 * 0.9), 0.6714229583833279));
        check ("GEV small-shape Taylor & LogLogistic huge-beta variance zero cancellation",
          approx (1.0e~6, Option.valOf (StatsDist.extMean gevTinyPos), 0.5772157638)
          andalso approx (1.0e~6, Option.valOf (StatsDist.extVariance gevTinyPos), 1.6449344972)
          andalso approx (1.0e~6, Option.valOf (StatsDist.extVariance gevTinyNeg), 1.6449336365)
          andalso pureRelApprox (1.0e~8, Option.valOf (StatsDist.extVariance llHugeBeta),
                                 4.0 * Math.pi * Math.pi / (3.0 * 1.0e12)))
      end
    end

  fun testCombinatorsInfoAndFitting () =
    let
      val stdNorm = StatsDist.BaseContinuous (Dist.Normal {mu = 0.0, sigma = 1.0})
      val truncSpec = {dist = stdNorm, lower = SOME 0.0, upper = NONE}
      val censSpec = {dist = stdNorm, lower = SOME ~1.0, upper = SOME 1.0}
      val mixSpec = {
        weights = Vector.fromList [0.3, 0.7],
        components = Vector.fromList [
          StatsDist.BaseContinuous (Dist.Normal {mu = ~2.0, sigma = 1.0}),
          StatsDist.BaseContinuous (Dist.Normal {mu = 2.0, sigma = 1.0})
        ]
      }
      val truncC = StatsDist.Truncated truncSpec
      val censC = StatsDist.Censored censSpec
      val mixC = StatsDist.Mixture mixSpec
      val g0 = Random.fromSeed 0w2025
      val (tDraws, g1) = StatsDist.truncSampleN truncSpec (20, g0)
      val (cDraws, g2) = StatsDist.censorSampleN censSpec (20, g1)
      val (mDraws, g3) = StatsDist.mixtureSampleN mixSpec (20, g2)

      (* Entropy & KL *)
      val hNorm = StatsDist.entropy stdNorm
      val klNorm = StatsDist.klDivergence (
        stdNorm,
        StatsDist.BaseContinuous (Dist.Normal {mu = 1.0, sigma = 1.0}))

      (* MLE & MoM fitting *)
      val (normSample, g4) = Dist.sampleN (Dist.Normal {mu = 3.5, sigma = 1.2}) (300, g3)
      val (gammaSample, _) = Dist.sampleN (Dist.GammaDist {shape = 2.5, rate = 1.5}) (300, g4)
      val mleN = StatsDist.mleFit "normal" normSample
      val momN = StatsDist.momFit "normal" normSample
      val mleG = StatsDist.mleFit "gamma" gammaSample
      val momG = StatsDist.momFit "gamma" gammaSample

      (* Deep-tail Truncated Normal [20, 25] *)
      val deepTruncSpec = {dist = stdNorm, lower = SOME 20.0, upper = SOME 25.0}
      val deepLogPdf21 = StatsDist.truncLogPdf deepTruncSpec 21.0
      val deepCdf21 = StatsDist.truncCdf deepTruncSpec 21.0
      val deepSf21 = StatsDist.truncSf deepTruncSpec 21.0
      val deepQ50 = StatsDist.truncQuantile deepTruncSpec 0.5
      val (deepDraw1, gDeep1) = StatsDist.truncSample deepTruncSpec g3
      val (deepDraws, _) = StatsDist.truncSampleN deepTruncSpec (12, gDeep1)
    in
      check ("Truncated half-normal equivalence",
        approx (1.0e~12, StatsDist.truncPdf truncSpec 1.0, 2.0 * Dist.pdf (Dist.Normal {mu = 0.0, sigma = 1.0}) 1.0)
        andalso approx (1.0e~12, StatsDist.combCdf truncC 0.0, 0.0)
        andalso approx (1.0e~10, StatsDist.combQuantile truncC 0.5, StatsDist.truncQuantile truncSpec 0.5)
        andalso RealVector.all (fn v => v >= 0.0) tDraws);
      check ("Truncated deep-tail Normal [20, 25]",
        Real.isFinite deepLogPdf21
        andalso Real.isFinite deepCdf21
        andalso Real.isFinite deepSf21
        andalso Real.isFinite deepQ50
        andalso Real.isFinite deepDraw1
        andalso approx (1.0e~6, deepLogPdf21, ~17.5017831621)
        andalso relApprox (1.0e~5, deepSf21, 1.1908953e~9)
        andalso approx (1.0e~12, deepCdf21 + deepSf21, 1.0)
        andalso deepQ50 > 20.0 andalso deepQ50 < 25.0
        andalso approx (1.0e~6, StatsDist.truncCdf deepTruncSpec deepQ50, 0.5)
        andalso deepDraw1 >= 20.0 andalso deepDraw1 <= 25.0
        andalso RealVector.length deepDraws = 12
        andalso RealVector.all (fn v => Real.isFinite v andalso v >= 20.0 andalso v <= 25.0) deepDraws);
      check ("Censored bounds, point mass, & exact variance",
        approx (1.0e~12, StatsDist.censorCdf censSpec 0.0, Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}) 0.0)
        andalso approx (1.0e~12, StatsDist.combCdf censC 1.0, 1.0)
        andalso approx (1.0e~10, Option.valOf (StatsDist.combVariance censC), 0.516058550961713)
        andalso RealVector.all (fn v => v >= ~1.0 andalso v <= 1.0) cDraws);
      check ("MLE Gamma exact full Hessian-inverse SEs (not diagonal reciprocal)",
        let
          val gXs = RealVector.fromList [0.8, 1.1, 1.4, 1.6, 1.9, 2.2, 2.5, 3.0, 3.6, 4.5]
          val fit = StatsDist.mleFit "gamma" gXs
        in
          #converged fit
          andalso approx (1.0e~5, Vector.sub (#params fit, 0), 4.176183075)
          andalso approx (1.0e~5, Vector.sub (#params fit, 1), 1.847868628)
          andalso approx (1.0e~3, Vector.sub (#se fit, 0), 1.79802797)
          andalso approx (1.0e~3, Vector.sub (#se fit, 1), 0.84541335)
        end);
      check ("MLE Cauchy robust median/IQR init resists extreme outlier",
        let
          val cXs = RealVector.fromList [1.2, 1.8, 2.0, 2.1, 2.3, 2.5, 2.9, 1.0e6]
          val fit = StatsDist.mleFit "cauchy" cXs
        in
          #converged fit
          andalso approx (1.0e~4, Vector.sub (#params fit, 0), 2.135461457)
          andalso approx (1.0e~4, Vector.sub (#params fit, 1), 0.354240885)
          andalso approx (1.0e~2, Vector.sub (#se fit, 0), 0.17947092)
          andalso approx (1.0e~2, Vector.sub (#se fit, 1), 0.17568995)
        end);
      check ("Mixture mean/var/quantile/sample",
        approx (1.0e~12, Option.valOf (StatsDist.mixtureMean mixSpec), 0.8)
        andalso approx (1.0e~12, Option.valOf (StatsDist.combVariance mixC), 1.0 + 0.3 * 7.84 + 0.7 * 1.44)
        andalso approx (1.0e~5, StatsDist.mixtureCdf mixSpec (StatsDist.mixtureQuantile mixSpec 0.4), 0.4)
        andalso RealVector.length mDraws = 20);
      check ("Entropy and KL divergence",
        approx (1.0e~12, hNorm, 0.5 * Math.ln (2.0 * Math.pi * Math.e))
        andalso approx (1.0e~12, klNorm, 0.5));
      check ("MLE and MoM recovery",
        #converged mleN andalso #converged mleG
        andalso approx (0.25, Vector.sub (#params mleN, 0), 3.5)
        andalso approx (0.25, Vector.sub (#params momN, 1), 1.2)
        andalso approx (0.6, Vector.sub (#params mleG, 0), 2.5)
        andalso approx (0.6, Vector.sub (#params momG, 1), 1.5))
    end

  fun testMultivariateAndCopulas () =
    let
      val chol2 = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 0.5, Math.sqrt 0.75])
      val mean2 = Tensor.fromList TensorDtype.f64 ([2], [1.0, ~1.0])
      val x2 = Tensor.fromList TensorDtype.f64 ([2], [1.2, ~0.8])
      val alpha3 = Tensor.fromList TensorDtype.f64 ([3], [2.0, 3.0, 4.0])
      val p3 = Tensor.fromList TensorDtype.f64 ([3], [0.2, 0.3, 0.5])
      val cnt3 = Tensor.fromList TensorDtype.f64 ([3], [2.0, 3.0, 5.0])
      val spd2 = Tensor.fromList TensorDtype.f64 ([2, 2], [2.0, 0.5, 0.5, 1.5])
      val rowC = Tensor.identity TensorDtype.f64 2
      val colC = Tensor.identity TensorDtype.f64 2
      val m22 = Tensor.zeros TensorDtype.f64 [2, 2]
      val lkjL = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 0.3, Math.sqrt (1.0 - 0.09)])

      val mvSpecs = [
        (StatsDist.MvNormal {mean = mean2, chol = chol2}, x2),
        (StatsDist.MvStudentT {df = 5.0, mean = mean2, chol = chol2}, x2),
        (StatsDist.Dirichlet {alpha = alpha3}, p3),
        (StatsDist.Multinomial {n = 10, probs = p3}, cnt3),
        (StatsDist.DirichletMultinomial {n = 10, alpha = alpha3}, cnt3),
        (StatsDist.Wishart {df = 5.0, scaleChol = chol2}, spd2),
        (StatsDist.InvWishart {df = 6.0, scaleChol = chol2}, spd2),
        (StatsDist.LkjCholesky {dim = 2, eta = 2.0}, lkjL),
        (StatsDist.MatrixNormal {mean = m22, rowChol = rowC, colChol = colC}, m22)
      ]
      val g0 = Random.fromSeed 0w77
      val (mvOk, g1) =
        List.foldl (fn ((d, pt), (okAcc, g)) =>
          let
            val lp = StatsDist.mvLogPdf d pt
            val p = StatsDist.mvPdf d pt
            val (s1, g') = StatsDist.mvSample d g
            val (sN, g'') = StatsDist.mvSampleN d (4, g')
            val mOpt = StatsDist.mvMean d
            val cOpt = StatsDist.mvCov d
            val expectMean = case d of StatsDist.LkjCholesky _ => true | _ => Option.isSome mOpt
            val expectCov =
              case d of
                StatsDist.Wishart _ => true
              | StatsDist.InvWishart _ => true
              | StatsDist.LkjCholesky _ => true
              | _ => Option.isSome cOpt
            val thisOk =
              Real.isFinite lp andalso p > 0.0 andalso relApprox (1.0e~12, Math.exp lp, p)
              andalso Tensor.shape s1 = Tensor.shape pt
              andalso hd (Tensor.shape sN) = 4
              andalso expectMean
              andalso expectCov
          in
            (okAcc andalso thisOk, g'')
          end) (true, g0) mvSpecs

      (* Copulas *)
      val corr2 = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.5, 0.5, 1.0])
      val uPt = Tensor.fromList TensorDtype.f64 ([2], [0.4, 0.7])
      val copulas = [
        StatsDist.GaussianCopula {corr = corr2},
        StatsDist.TCopula {df = 5.0, corr = corr2},
        StatsDist.Clayton {theta = 2.0},
        StatsDist.Gumbel {theta = 2.0},
        StatsDist.Frank {theta = 3.0}
      ]
      val (copOk, g2) =
        List.foldl (fn (c, (okAcc, g)) =>
          let
            val lp = StatsDist.copulaLogPdf c uPt
            val p = StatsDist.copulaPdf c uPt
            val cdf = StatsDist.copulaCdf c uPt
            val (uS, g') = StatsDist.sampleCopula c (30, g)
            val tau = StatsDist.thetaToTau c
            val thisOk =
              Real.isFinite lp andalso p > 0.0 andalso relApprox (1.0e~12, Math.exp lp, p)
              andalso cdf >= 0.0 andalso cdf <= 1.0
              andalso Tensor.shape uS = [30, 2]
              andalso tau > ~1.0 andalso tau < 1.0
          in
            (okAcc andalso thisOk, g')
          end) (true, g1) copulas
      val (uClay, _) = StatsDist.sampleCopula (StatsDist.Clayton {theta = 2.0}) (120, g2)
      val fitClay = StatsDist.fitCopula StatsDist.CopulaClayton uClay
      val fittedTau = StatsDist.thetaToTau fitClay

      (* Frank copula negative/large-theta parity & stability *)
      val frankThetaPos = StatsDist.tauToTheta (StatsDist.CopulaFrank, 0.99)
      val frankThetaNeg = StatsDist.tauToTheta (StatsDist.CopulaFrank, ~0.99)
      val frankTauNeg10 = StatsDist.thetaToTau (StatsDist.Frank {theta = ~10.0})
      val u37 = Tensor.fromList TensorDtype.f64 ([2], [0.3, 0.7])
      val lpFrank800 = StatsDist.copulaLogPdf (StatsDist.Frank {theta = 800.0}) u37
      val cdfFrank800 = StatsDist.copulaCdf (StatsDist.Frank {theta = 800.0}) u37
      val lpFrankNeg800 = StatsDist.copulaLogPdf (StatsDist.Frank {theta = ~800.0}) u37
      val cdfFrankNeg800 = StatsDist.copulaCdf (StatsDist.Frank {theta = ~800.0}) u37
    in
      check ("All 9 multivariate families", mvOk);
      check ("All 5 copula families", copOk);
      check ("tauToTheta / thetaToTau Clayton & Gumbel",
        approx (1.0e~12, StatsDist.tauToTheta (StatsDist.CopulaClayton, 0.5), 2.0)
        andalso approx (1.0e~12, StatsDist.tauToTheta (StatsDist.CopulaGumbel, 0.5), 2.0)
        andalso approx (0.2, fittedTau, 0.5));
      check ("Frank tauToTheta/thetaToTau negative symmetry & large-|theta|",
        approx (1.0e~6, frankThetaNeg, ~frankThetaPos)
        andalso approx (1.0e~5, frankThetaNeg, ~398.3482453)
        andalso frankTauNeg10 > ~1.0 andalso frankTauNeg10 < 1.0
        andalso approx (1.0e~9, frankTauNeg10, ~0.665777386272)
        andalso Real.isFinite lpFrank800 andalso Real.isFinite cdfFrank800
        andalso Real.isFinite lpFrankNeg800 andalso Real.isFinite cdfFrankNeg800
        andalso approx (1.0e~8, lpFrank800, ~313.3153882723321)
        andalso approx (1.0e~12, cdfFrank800, 0.3)
        andalso approx (1.0e~8, lpFrankNeg800, 5.298317366548036)
        andalso approx (1.0e~10, cdfFrankNeg800, 0.0008664339756999317));
      (* Regression: Wishart/InvWishart reject non-symmetric matrices with -inf; Frank sampling stable at |theta|=50 *)
      let
        val asym2 = Tensor.fromList TensorDtype.f64 ([2, 2], [2.0, 9.0, 0.0, 2.0])
        val wAsym = StatsDist.mvLogPdf (StatsDist.Wishart {df = 5.0, scaleChol = chol2}) asym2
        val iwAsym = StatsDist.mvLogPdf (StatsDist.InvWishart {df = 6.0, scaleChol = chol2}) asym2
        val (fPos50, gF) = StatsDist.sampleCopula (StatsDist.Frank {theta = 50.0}) (40, g2)
        val (fNeg50, _) = StatsDist.sampleCopula (StatsDist.Frank {theta = ~50.0}) (40, gF)
        val fPosV = Tensor.toRealVector fPos50
        val fNegV = Tensor.toRealVector fNeg50
      in
        check ("Wishart & InvWishart return -inf for non-symmetric matrices",
          Real.== (wAsym, Real.negInf) andalso Real.== (iwAsym, Real.negInf));
        check ("Frank sampleCopula stable without cancellation at theta = +/-50",
          RealVector.all (fn u => Real.isFinite u andalso u > 0.0 andalso u < 1.0) fPosV
          andalso RealVector.all (fn u => Real.isFinite u andalso u > 0.0 andalso u < 1.0) fNegV
          andalso RealVector.exists (fn u => u < 0.99) fPosV)
      end
    end

  val tests =
    Test.describe "stats/core"
      [Test.it "stats-error" testStatsError,
       Test.it "nist-and-classic-datasets" testNistAndClassicDatasets,
       Test.it "synthetic-generators" testSyntheticGenerators,
       Test.it "extended-univariate-dists" testExtendedUnivariateDists,
       Test.it "combinators-info-and-fitting" testCombinatorsInfoAndFitting,
       Test.it "multivariate-and-copulas" testMultivariateAndCopulas]
end

structure StatsCoreTestsMain =
  Main (struct val name = "stats/core" val tests = StatsCoreTests.tests end)
val () = StatsCoreTestsMain.main ()
