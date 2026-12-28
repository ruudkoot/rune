(* libraries: test/unit collections color geom2d font image draw viz plot tensor math/float stats/core stats stats/plot svg svg/draw png *)
(* Black-box acceptance and regression tests for `lib/stats/plot`:
   `StatsPlotTheme` (`publication`, `dark`, `bayesplotTheme`, `withPlotTheme`,
   `withSizePt`) and all 22 `StatsPlot` figure constructors rendered to SVG & PNG. *)
structure StatsPlotTests =
struct
  val check = Expect.that

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun isAnyStatsErr (ex : exn) : bool =
    case ex of
      StatsError.Error _ => true
    | _ => false

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle StatsError.Error info => Expect.fail (StatsError.format info)

  fun verifyFigure (book : FontBook.t, name : string, fig : Plot.figure) : bool =
    let
      val sc = Plot.toDraw book fig
      val svgDoc = SvgDraw.fromDraw sc
      val svgStr = Svg.toString svgDoc
      val hasSvg = String.isSubstring "<svg" svgStr andalso String.size svgStr > 100
      val img = Plot.toImage (book, {dpi = 48.0, supersample = 1}) fig
      val pngBytes = Png.encode img
      val pngOk =
        Image.width img > 20 andalso Image.height img > 20
        andalso Word8Vector.length pngBytes > 32
        andalso Word8Vector.sub (pngBytes, 0) = 0wx89
        andalso Word8Vector.sub (pngBytes, 1) = 0wx50
    in
      if not (#widthPt sc > 0.0 andalso #heightPt sc > 0.0 andalso hasSvg andalso pngOk) then
        (Expect.fail (name ^ ": invalid scene/SVG/PNG output"); false)
      else true
    end

  fun testThemes () =
    let
      val pub = StatsPlotTheme.publication
      val drk = StatsPlotTheme.dark
      val bayes = StatsPlotTheme.bayesplotTheme
      val pubResized = StatsPlotTheme.withSizePt (500.0, 320.0) pub
      val pubClassic = StatsPlotTheme.withPlotTheme PlotTheme.classic pub
    in
      check ("publication theme palettes & colormaps",
        Vector.length (#palette pub) >= 6
        andalso List.length (#sequentialCmap pub) >= 2
        andalso List.length (#divergingCmap pub) >= 2
        andalso #ciFillAlpha pub > 0.0 andalso #ciFillAlpha pub < 1.0
        andalso Real.== (#widthPt (#plotTheme pubResized), 500.0)
        andalso Real.== (#heightPt (#plotTheme pubResized), 320.0)
        andalso #showTopRightSpines (#plotTheme pubClassic));
      check ("dark theme has dark background",
        Color.luminance (#background (#base (#plotTheme drk))) < 0.1);
      check ("bayesplotTheme has distinct divergence and highlight colors",
        not (Color.approxEqual 0.01 (#divergenceColor bayes, #highlightColor bayes)))
    end

  fun testAll22Plots () =
    let
      val book = FontBook.default ()
      val opts = StatsPlot.defaultOpts
      val darkOpts : StatsPlot.plot_opts = {
        title = SOME "Dark Theme Plot",
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 360.0,
        heightPt = 240.0,
        theme = StatsPlotTheme.dark
      }
      val bayesOpts : StatsPlot.plot_opts = {
        title = NONE,
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 380.0,
        heightPt = 260.0,
        theme = StatsPlotTheme.bayesplotTheme
      }

      (* 1-4: Regression, Forest, Caterpillar, GAM *)
      val linD = StatsDataset.makeLinearInference {
        nSamples = 30, nFeatures = 2, noiseStd = 0.3, colinear = 0.1, seed = 0w5
      }
      val xOls = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [30, 1], #x linD]
      val olsFit = Regression.fitOls {
        x = xOls, y = #y linD, weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1", "x2"]),
        covType = Regression.CovHC1, alpha = 0.05
      }
      val figDiag = StatsPlot.regressionDiagnostics4Panel opts olsFit
      val figForest = StatsPlot.coefForestPlot darkOpts {
        rows = Regression.coefTable olsFit,
        dropIntercept = true,
        nullValue = 0.0
      }

      val mixD = StatsDataset.makeMixedData {
        nGroups = 8, nPerGroup = 5, nFeatures = 1,
        randomSlope = false, tau0 = 0.9, tau1 = 0.0, sigma = 0.4, seed = 0w9
      }
      val lmerFit = MixedEffects.fitLmer {
        reml = true, x = #x mixD, y = #y mixD,
        random = [MixedEffects.RandomIntercept {name = "site", group = #group mixD}],
        weights = NONE, offset = NONE, featureNames = NONE,
        maxIter = 200, tol = 1.0e~6, alpha = 0.05
      }
      val reBlk = Vector.sub (MixedEffects.randomEffects lmerFit, 0)
      val figCat = StatsPlot.caterpillarPlot opts {
        block = reBlk, colIdx = 0, zCrit = 1.96, maxDisplay = SOME 6
      }

      val gx = Tensor.linspace {start = 0.0, stop = 1.0, num = 24, endpoint = true}
      val gy = Tensor.fromRealVector ([24], RealVector.tabulate (24, fn i =>
        let val x = Real.fromInt i / 23.0
        in Math.sin (3.14159 * x) + 0.05 * Real.fromInt ((i mod 5) - 2) end))
      val gamFit = Gam.fitGam {
        family = Glm.FamGaussian, link = Glm.LinkCanonical,
        y = gy, xParametric = NONE, parametricNames = NONE,
        smooths = [Gam.Cubic {name = "s(x)", x = gx, k = 6}],
        weights = NONE, offset = NONE, criterion = Gam.CritReml,
        fixedLambda = NONE, maxIter = 50, tol = 1.0e~6, alpha = 0.05
      }
      val figGam = StatsPlot.gamSmoothPlot opts {
        fit = gamFit, smoothIdx = 0,
        xGrid = Tensor.linspace {start = 0.0, stop = 1.0, num = 30, endpoint = true},
        xParametricNew = NONE, otherSmooths = NONE,
        rugX = SOME gx, zCrit = 1.96
      }

      (* 5-6: Event Study & RDD *)
      val nUnits = 10
      val nPeriods = 6
      val nEs = nUnits * nPeriods
      val unitIds = Tensor.fromList TensorDtype.i64 ([nEs], List.tabulate (nEs, fn idx => Int64.fromInt (idx div nPeriods)))
      val timeIds = Tensor.fromList TensorDtype.i64 ([nEs], List.tabulate (nEs, fn idx => Int64.fromInt (idx mod nPeriods)))
      val treated = Tensor.fromList TensorDtype.i64 ([nEs], List.tabulate (nEs, fn idx => Int64.fromInt (if idx div nPeriods < 5 then 1 else 0)))
      val treatTime = Tensor.fromList TensorDtype.i64 ([nEs], List.tabulate (nEs, fn idx => Int64.fromInt (if idx div nPeriods < 5 then 3 else 999)))
      val yEs = Tensor.fromRealVector ([nEs], RealVector.tabulate (nEs, fn idx =>
        let
          val u = idx div nPeriods
          val t = idx mod nPeriods
          val eff = if u < 5 andalso t >= 3 then 1.5 else 0.0
          val noise = 0.1 * Real.fromInt ((u * 3 + t) mod 5 - 2)
        in
          Real.fromInt u * 0.2 + Real.fromInt t * 0.3 + eff + noise
        end))
      val esRes = Causal.eventStudy {
        y = yEs, unitIds = unitIds, timeIds = timeIds,
        treated = treated, treatTime = treatTime, covariates = NONE,
        refPeriod = ~1, minRelTime = SOME (~3), maxRelTime = SOME 2,
        cluster = NONE, alpha = 0.05
      }
      val figEs = StatsPlot.eventStudyPlot opts esRes

      val nRdd = 60
      val runRdd = Tensor.fromRealVector ([nRdd], RealVector.tabulate (nRdd, fn i =>
        ~1.0 + 2.0 * Real.fromInt i / Real.fromInt (nRdd - 1)))
      val yRdd = Tensor.fromRealVector ([nRdd], RealVector.tabulate (nRdd, fn i =>
        let val x = ~1.0 + 2.0 * Real.fromInt i / Real.fromInt (nRdd - 1)
            val jump = if x >= 0.0 then 2.0 else 0.0
        in 1.0 + 0.8 * x + jump + 0.08 * Real.fromInt ((i mod 5) - 2) end))
      val rddRes = Causal.rddSharp {
        y = yRdd, running = runRdd, cutoff = 0.0,
        kernel = Causal.KernelTriangular, bandwidth = Causal.BwFixed 0.6, alpha = 0.05
      }
      val figRdd = StatsPlot.rddPlot opts {
        y = yRdd, running = runRdd, cutoff = 0.0, result = rddRes, nBins = 12
      }

      (* 7-9: Survival Plots (KM, Competing Risks, Schoenfeld) *)
      val survD = StatsDataset.makeSurvivalData {
        nSamples = 40, nFeatures = 2, censorRate = 0.2,
        baselineRate = 0.1, baselineShape = 1.2, seed = 0w13
      }
      val tA = Tensor.slice (#time survD, [Tensor.Range {start = SOME 0, stop = SOME 20, step = NONE}])
      val eA = Tensor.slice (#event survD, [Tensor.Range {start = SOME 0, stop = SOME 20, step = NONE}])
      val tB = Tensor.slice (#time survD, [Tensor.Range {start = SOME 20, stop = SOME 40, step = NONE}])
      val eB = Tensor.slice (#event survD, [Tensor.Range {start = SOME 20, stop = SOME 40, step = NONE}])
      val kmA = Survival.kaplanMeier {time = tA, event = eA, entry = NONE, weights = NONE, confLevel = 0.95}
      val kmB = Survival.kaplanMeier {time = tB, event = eB, entry = NONE, weights = NONE, confLevel = 0.95}
      val figKm = StatsPlot.kaplanMeierPlot opts {
        curves = [("Treatment", kmA), ("Control", kmB)],
        showCi = true, showCensorTicks = true, pValue = SOME 0.042, showRiskTable = true
      }

      val crTime = Tensor.fromRealVector ([12], RealVector.fromList [
        1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0
      ])
      val crEvent = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt [
        1, 2, 0, 1, 2, 1, 0, 2, 1, 1, 0, 2
      ])
      val ajFit = Survival.aalenJohansen {
        time = crTime, event = crEvent, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val figCr = StatsPlot.competingRisksPlot opts {
        fit = ajFit,
        causeNames = SOME (Vector.fromList ["Relapse", "Death"]),
        showCi = true
      }

      val coxFit = Survival.fitCoxPh {
        time = #time survD, event = #event survD, x = #x survD,
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE,
        robust = false, tieMethod = Survival.TieEfron, ridge = 0.0,
        featureNames = SOME (Vector.fromList ["x0", "x1"]),
        alpha = 0.05, maxIter = 50, tol = 1.0e~8
      }
      val zphRes = Survival.coxZph {transform = Survival.ZphKm} coxFit
      val figZph = StatsPlot.schoenfeldPlot opts {
        zph = zphRes, varIdx = 0, showSmooth = true
      }

      (* 10-14: Time Series & Volatility Plots *)
      val arD = StatsDataset.makeArimaSeries {
        n = 80, ar = Vector.fromList [0.6], ma = Vector.fromList [],
        d = 0, sigma = 0.5, mean = 0.0, seed = 0w21
      }
      val figCorr = StatsPlot.correlogramPlot opts {
        y = #y arD, maxLag = 12, alpha = 0.05, pacfMethod = "yw"
      }

      val ap = #values (StatsDataset.airPassengers ())
      val stlRes = TimeSeries.stl {
        period = 12, sWindow = SOME 13, tWindow = NONE, lWindow = NONE,
        sDegree = 0, tDegree = 1, lDegree = 1, inner = 2, outer = 0, robust = false
      } ap
      val figStl = StatsPlot.stlPlot opts {
        observed = #observed stlRes,
        trend = #trend stlRes,
        seasonal = #seasonal stlRes,
        resid = #resid stlRes
      }

      val arFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 0}, trend = true} (#y arD)
      val arFc = TimeSeries.forecastArima {horizon = 8, alpha = 0.05, exogFuture = NONE} arFit
      val figFan = StatsPlot.forecastFanPlot opts {
        history = #y arD, mean = #mean arFc, se = #se arFc
      }

      val varD = StatsDataset.makeVarSeries {n = 60, nVars = 2, lags = 1, seed = 0w23}
      val varFit = TimeSeries.fitVar {
        lags = SOME 1, maxLag = 2, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE
      } (#y varD)
      val irfRes = TimeSeries.irf {
        horizon = 6, orthogonalized = true, cumulative = false,
        bootstrapReps = 20, alpha = 0.05, seed = 0w24
      } varFit
      val figIrf = StatsPlot.irfGridPlot opts {
        irf = #irf irfRes,
        ciLo = SOME (#ciLo irfRes),
        ciHi = SOME (#ciHi irfRes),
        varNames = SOME (Vector.fromList ["y1", "y2"])
      }

      val gaD = StatsDataset.makeGarchSeries {
        n = 120, omega = 0.1, alpha = Vector.fromList [0.15],
        beta = Vector.fromList [0.75], mu = 0.0, seed = 0w27
      }
      val gaFit = TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovNormal,
        p = 1, q = 1, meanOrder = 0, includeMean = true
      } (#y gaD)
      val gaFc = TimeSeries.forecastGarch {horizon = 6} gaFit
      val figVol = StatsPlot.volatilityPlot opts {
        returns = #y gaD,
        volatility = TimeSeries.garchVolatility gaFit,
        forecastVol = SOME (#volatility gaFc)
      }

      (* 15-22: Bayesian MCMC & ArviZ/Bayesplot Plots *)
      val idata : Mcmc.inference_data = {
        nChains = 2,
        nDraws = 40,
        posterior = [
          ("mu", Tensor.tabulate TensorDtype.f64 ([2, 40], fn idx =>
            case idx of
              [c, d] => 1.0 + 0.15 * Math.sin (Real.fromInt (d + c * 3)) + 0.02 * Real.fromInt (d mod 5)
            | _ => 0.0)),
          ("sigma", Tensor.tabulate TensorDtype.f64 ([2, 40], fn idx =>
            case idx of
              [c, d] => 0.8 + 0.1 * Math.cos (Real.fromInt (d + c * 2)) + 0.01 * Real.fromInt (d mod 7)
            | _ => 0.8))
        ],
        logLikelihood = SOME (Tensor.tabulate TensorDtype.f64 ([2, 40, 6], fn idx =>
          case idx of
            [c, d, i] => ~1.2 - 0.05 * Real.fromInt ((d + i + c) mod 5)
          | _ => ~1.2)),
        posteriorPredictive = [],
        sampleStats = SOME {
          lp = Tensor.tabulate TensorDtype.f64 ([2, 40], fn idx =>
            case idx of [c, d] => ~5.0 - 0.1 * Real.fromInt ((d + c) mod 6) | _ => ~5.0),
          divergent = Tensor.tabulate TensorDtype.bool ([2, 40], fn idx =>
            case idx of [c, d] => c = 0 andalso (d = 7 orelse d = 23) | _ => false),
          energy = Tensor.tabulate TensorDtype.f64 ([2, 40], fn idx =>
            case idx of [c, d] => 6.0 + 0.4 * Math.sin (Real.fromInt (d + c)) | _ => 6.0),
          treeDepth = Tensor.full TensorDtype.i64 ([2, 40], Int64.fromInt 3),
          acceptStat = Tensor.full TensorDtype.f64 ([2, 40], 0.88),
          stepSize = Tensor.fromList TensorDtype.f64 ([2], [0.15, 0.16])
        }
      }
      val summaries = McmcDiag.summarize {hdiProb = 0.90} idata
      val loo = McmcDiag.psisLoo idata
      val yObs = Tensor.fromList TensorDtype.f64 ([8], [0.1, 0.4, 0.8, 1.0, 1.2, 1.5, 1.9, 2.2])
      val yRep = Tensor.tabulate TensorDtype.f64 ([12, 8], fn idx =>
        case idx of
          [s, i] => Real.fromInt i * 0.28 + 0.05 * Real.fromInt ((s mod 5) - 2)
        | _ => 0.0)

      val figTrace = StatsPlot.tracePlot bayesOpts {idata = idata, params = NONE, maxParams = 4}
      val figRank = StatsPlot.rankHistPlot bayesOpts {idata = idata, param = "mu", nBins = 8}
      val figRidge = StatsPlot.posteriorRidgePlot bayesOpts {idata = idata, params = NONE, overlap = 0.4, maxParams = 4}
      val figPostForest = StatsPlot.posteriorForestPlot bayesOpts {summaries = summaries, maxDisplay = SOME 4, refValue = SOME 0.0}
      val figPair = StatsPlot.pairDivergencePlot bayesOpts {idata = idata, params = NONE, maxParams = 4}
      val figEnergy = StatsPlot.energyBfmiPlot bayesOpts {idata = idata}
      val figPpc = StatsPlot.ppcOverlayPlot bayesOpts {yObs = yObs, yRep = yRep, maxDraws = 10}
      val figPareto = StatsPlot.paretoKPlot bayesOpts {loo = loo}
    in
      check ("1. regressionDiagnostics4Panel SVG+PNG", verifyFigure (book, "regressionDiagnostics4Panel", figDiag));
      check ("2. coefForestPlot SVG+PNG", verifyFigure (book, "coefForestPlot", figForest));
      check ("3. caterpillarPlot SVG+PNG", verifyFigure (book, "caterpillarPlot", figCat));
      check ("4. gamSmoothPlot SVG+PNG", verifyFigure (book, "gamSmoothPlot", figGam));
      check ("5. eventStudyPlot SVG+PNG", verifyFigure (book, "eventStudyPlot", figEs));
      check ("6. rddPlot SVG+PNG", verifyFigure (book, "rddPlot", figRdd));
      check ("7. kaplanMeierPlot SVG+PNG", verifyFigure (book, "kaplanMeierPlot", figKm));
      check ("8. competingRisksPlot SVG+PNG", verifyFigure (book, "competingRisksPlot", figCr));
      check ("9. schoenfeldPlot SVG+PNG", verifyFigure (book, "schoenfeldPlot", figZph));
      check ("10. correlogramPlot SVG+PNG", verifyFigure (book, "correlogramPlot", figCorr));
      check ("11. stlPlot SVG+PNG", verifyFigure (book, "stlPlot", figStl));
      check ("12. forecastFanPlot SVG+PNG", verifyFigure (book, "forecastFanPlot", figFan));
      check ("13. irfGridPlot SVG+PNG", verifyFigure (book, "irfGridPlot", figIrf));
      check ("14. volatilityPlot SVG+PNG", verifyFigure (book, "volatilityPlot", figVol));
      check ("15. tracePlot SVG+PNG", verifyFigure (book, "tracePlot", figTrace));
      check ("16. rankHistPlot SVG+PNG", verifyFigure (book, "rankHistPlot", figRank));
      check ("17. posteriorRidgePlot SVG+PNG", verifyFigure (book, "posteriorRidgePlot", figRidge));
      check ("18. posteriorForestPlot SVG+PNG", verifyFigure (book, "posteriorForestPlot", figPostForest));
      check ("19. pairDivergencePlot SVG+PNG", verifyFigure (book, "pairDivergencePlot", figPair));
      check ("20. energyBfmiPlot SVG+PNG", verifyFigure (book, "energyBfmiPlot", figEnergy));
      check ("21. ppcOverlayPlot SVG+PNG", verifyFigure (book, "ppcOverlayPlot", figPpc));
      check ("22. paretoKPlot SVG+PNG", verifyFigure (book, "paretoKPlot", figPareto))
    end

  fun testValidationErrors () =
    let
      val opts = StatsPlot.defaultOpts
      val badOpts : StatsPlot.plot_opts = {
        title = NONE, xLabel = NONE, yLabel = NONE,
        widthPt = ~10.0, heightPt = 100.0, theme = StatsPlotTheme.publication
      }
      val nan = 0.0 / 0.0
      val idataNoStats : Mcmc.inference_data = {
        nChains = 1, nDraws = 10,
        posterior = [("mu", Tensor.ones TensorDtype.f64 [1, 10])],
        logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
      }
    in
      Expect.raises ("negative widthPt rejected", isStatsErr StatsError.InvalidConfig,
        fn () => StatsPlot.coefForestPlot badOpts {
          rows = Vector.fromList [], dropIntercept = false, nullValue = 0.0
        });
      Expect.raises ("coefForestPlot empty rows rejected", isAnyStatsErr,
        fn () => StatsPlot.coefForestPlot opts {
          rows = Vector.fromList [], dropIntercept = false, nullValue = 0.0
        });
      Expect.raises ("kaplanMeierPlot empty curves rejected", isAnyStatsErr,
        fn () => StatsPlot.kaplanMeierPlot opts {
          curves = [], showCi = true, showCensorTicks = false, pValue = NONE, showRiskTable = false
        });
      Expect.raises ("stlPlot shape mismatch rejected", isStatsErr StatsError.ShapeMismatch,
        fn () => StatsPlot.stlPlot opts {
          observed = Tensor.ones TensorDtype.f64 [10],
          trend = Tensor.ones TensorDtype.f64 [9],
          seasonal = Tensor.ones TensorDtype.f64 [10],
          resid = Tensor.ones TensorDtype.f64 [10]
        });
      Expect.raises ("forecastFanPlot negative se rejected", isAnyStatsErr,
        fn () => StatsPlot.forecastFanPlot opts {
          history = Tensor.ones TensorDtype.f64 [5],
          mean = Tensor.ones TensorDtype.f64 [2],
          se = Tensor.fromList TensorDtype.f64 ([2], [0.1, ~0.5])
        });
      Expect.raises ("rankHistPlot nBins < 2 rejected", isAnyStatsErr,
        fn () => StatsPlot.rankHistPlot opts {idata = idataNoStats, param = "mu", nBins = 1});
      Expect.raises ("pairDivergencePlot < 2 params rejected", isAnyStatsErr,
        fn () => StatsPlot.pairDivergencePlot opts {idata = idataNoStats, params = NONE, maxParams = 4});
      Expect.raises ("energyBfmiPlot missing sampleStats rejected", isAnyStatsErr,
        fn () => StatsPlot.energyBfmiPlot opts {idata = idataNoStats});
      Expect.raises ("paretoKPlot non-finite rejected", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsPlot.paretoKPlot opts {
          loo = {
            elpdLoo = ~1.0, se = 0.2, pLoo = 0.3, looIc = 2.0,
            paretoK = Tensor.fromList TensorDtype.f64 ([2], [0.1, nan]),
            badKCount = 0,
            pointwiseElpd = Tensor.fromList TensorDtype.f64 ([2], [~0.5, ~0.5])
          }
        });
      Expect.raises ("correlogramPlot constant series rejected cleanly", isStatsErr StatsError.InvalidInput,
        fn () => StatsPlot.correlogramPlot opts {
          y = Tensor.full TensorDtype.f64 ([12], 5.0),
          maxLag = 3, alpha = 0.05, pacfMethod = "yw"
        });
      Expect.raises ("tracePlot NaN draw rejected", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsPlot.tracePlot opts {
          idata = {
            nChains = 1, nDraws = 3,
            posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 3], [1.0, nan, 2.0]))],
            logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
          },
          params = NONE, maxParams = 2
        });
      Expect.raises ("stlPlot Inf trend rejected", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsPlot.stlPlot opts {
          observed = Tensor.ones TensorDtype.f64 [4],
          trend = Tensor.fromList TensorDtype.f64 ([4], [1.0, 1.0 / 0.0, 1.0, 1.0]),
          seasonal = Tensor.zeros TensorDtype.f64 [4],
          resid = Tensor.zeros TensorDtype.f64 [4]
        })
    end

  fun testEdgeCasesAndHardening () =
    let
      val book = FontBook.default ()
      val opts = StatsPlot.defaultOpts
      val nan = 0.0 / 0.0

      (* 1. OLS with an exact h_ii = 1.0 leverage point (indicator column with a single 1) *)
      val xLev = Tensor.fromList TensorDtype.f64 ([8, 3], [
        1.0, 0.0, 1.0,
        1.0, 1.0, 0.0,
        1.0, 2.0, 0.0,
        1.0, 3.0, 0.0,
        1.0, 4.0, 0.0,
        1.0, 5.0, 0.0,
        1.0, 6.0, 0.0,
        1.0, 7.0, 0.0
      ])
      val yLev = Tensor.fromList TensorDtype.f64 ([8], [5.0, 1.2, 1.9, 3.1, 3.9, 5.2, 6.1, 6.8])
      val olsLev = Regression.fitOls {
        x = xLev, y = yLev, weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x", "flag"]),
        covType = Regression.CovClassical, alpha = 0.05
      }
      val figDiagLev = StatsPlot.regressionDiagnostics4Panel opts olsLev

      (* 2. Exact noiseless OLS fit (residuals = 0) *)
      val xExact = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 0.0, 1.0, 1.0, 1.0, 2.0, 1.0, 3.0, 1.0, 4.0, 1.0, 5.0
      ])
      val yExact = Tensor.fromList TensorDtype.f64 ([6], [2.0, 4.0, 6.0, 8.0, 10.0, 12.0])
      val olsExact = Regression.fitOls {
        x = xExact, y = yExact, weights = NONE,
        featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val figDiagExact = StatsPlot.regressionDiagnostics4Panel opts olsExact

      (* 3. Correlogram with maxLag = 1 and strongly autocorrelated series (Bartlett CI > 1) *)
      val trendY = Tensor.fromRealVector ([24], RealVector.tabulate (24, fn i => Real.fromInt i))
      val figCorrLag1 = StatsPlot.correlogramPlot opts {
        y = trendY, maxLag = 1, alpha = 0.05, pacfMethod = "yw"
      }
      val figCorrHigh = StatsPlot.correlogramPlot opts {
        y = trendY, maxLag = 8, alpha = 0.05, pacfMethod = "yw"
      }

      (* 4. Kaplan-Meier: all-censored, tied times, and NaN CI bounds *)
      val tAllCens = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 2.0, 4.0])
      val eAllCens = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 0, 0])
      val kmAllCens = Survival.kaplanMeier {
        time = tAllCens, event = eAllCens, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val kmNanCi : Survival.km_fit = {
        times = #times kmAllCens,
        nRisk = #nRisk kmAllCens,
        nEvent = #nEvent kmAllCens,
        nCensor = #nCensor kmAllCens,
        survival = Tensor.fromList TensorDtype.f64 ([3], [0.75, 0.5, 0.0]),
        se = #se kmAllCens,
        ciLo = Tensor.fromList TensorDtype.f64 ([3], [0.3, 0.1, nan]),
        ciHi = Tensor.fromList TensorDtype.f64 ([3], [0.95, 0.85, nan]),
        median = #median kmAllCens,
        medianCi = #medianCi kmAllCens,
        nTotal = #nTotal kmAllCens,
        nEvents = 3,
        confLevel = 0.95
      }
      val figKmEdge = StatsPlot.kaplanMeierPlot opts {
        curves = [("AllCensored", kmAllCens), ("NanCI", kmNanCi)],
        showCi = true, showCensorTicks = true, pValue = NONE, showRiskTable = true
      }

      (* 5. MCMC constant chains at large magnitude 1e12, single chain, single draw, constant energy *)
      val idataConstLarge : Mcmc.inference_data = {
        nChains = 1, nDraws = 10,
        posterior = [
          ("bigConst", Tensor.full TensorDtype.f64 ([1, 10], 1.0e12)),
          ("zeroConst", Tensor.full TensorDtype.f64 ([1, 10], 0.0))
        ],
        logLikelihood = NONE, posteriorPredictive = [],
        sampleStats = SOME {
          lp = Tensor.full TensorDtype.f64 ([1, 10], ~2.0),
          divergent = Tensor.full TensorDtype.bool ([1, 10], false),
          energy = Tensor.full TensorDtype.f64 ([1, 10], 5.0),
          treeDepth = Tensor.full TensorDtype.i64 ([1, 10], Int64.fromInt 2),
          acceptStat = Tensor.full TensorDtype.f64 ([1, 10], 0.9),
          stepSize = Tensor.fromList TensorDtype.f64 ([1], [0.1])
        }
      }
      val idataSingleDraw : Mcmc.inference_data = {
        nChains = 1, nDraws = 1,
        posterior = [("mu", Tensor.full TensorDtype.f64 ([1, 1], 3.5))],
        logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
      }
      val figTraceConst = StatsPlot.tracePlot opts {idata = idataConstLarge, params = NONE, maxParams = 2}
      val figTraceSingle = StatsPlot.tracePlot opts {idata = idataSingleDraw, params = NONE, maxParams = 2}
      val figRankConst = StatsPlot.rankHistPlot opts {idata = idataConstLarge, param = "bigConst", nBins = 4}
      val figRidgeConst = StatsPlot.posteriorRidgePlot opts {
        idata = idataConstLarge, params = NONE, overlap = 0.3, maxParams = 2
      }
      val figRidgeSingle = StatsPlot.posteriorRidgePlot opts {
        idata = idataSingleDraw, params = NONE, overlap = 0.3, maxParams = 2
      }
      val figPairConst = StatsPlot.pairDivergencePlot opts {idata = idataConstLarge, params = NONE, maxParams = 2}
      val figEnergyConst = StatsPlot.energyBfmiPlot opts {idata = idataConstLarge}

      (* 6. PPC overlay where draw 0 is constant and draw 1 has spread -> y_rep legend still present *)
      val yObs = Tensor.fromList TensorDtype.f64 ([5], [1.0, 2.0, 3.0, 4.0, 5.0])
      val yRepMixed = Tensor.fromList TensorDtype.f64 ([2, 5], [
        2.0, 2.0, 2.0, 2.0, 2.0,
        0.9, 2.1, 2.9, 4.2, 4.8
      ])
      val figPpcMixed = StatsPlot.ppcOverlayPlot opts {yObs = yObs, yRep = yRepMixed, maxDraws = 2}
      val cfPpc = Plot.compile book figPpcMixed
      val hasYRepLegend = Vector.exists (fn (_, h) =>
        case h of Plot.HitLegendItem {series = "y_rep", ...} => true | _ => false) (#hits cfPpc)

      (* 7. StatsPlotTheme.withSizePt NaN/negative sanitization *)
      val safeTh = StatsPlotTheme.withSizePt (nan, ~10.0) StatsPlotTheme.publication
    in
      check ("regressionDiagnostics4Panel h_ii = 1.0 safe", verifyFigure (book, "diag-lev1", figDiagLev));
      check ("regressionDiagnostics4Panel exact noiseless fit safe", verifyFigure (book, "diag-exact", figDiagExact));
      check ("correlogramPlot maxLag = 1 band renders", verifyFigure (book, "corr-lag1", figCorrLag1));
      check ("correlogramPlot high-autocorr clipped cleanly", verifyFigure (book, "corr-high", figCorrHigh));
      check ("kaplanMeierPlot all-censored, tied times, and NaN CIs", verifyFigure (book, "km-edge", figKmEdge));
      check ("tracePlot constant large chain", verifyFigure (book, "trace-const", figTraceConst));
      check ("tracePlot single chain single draw", verifyFigure (book, "trace-single", figTraceSingle));
      check ("rankHistPlot constant chain", verifyFigure (book, "rank-const", figRankConst));
      check ("posteriorRidgePlot constant 1e12 chain safe KDE", verifyFigure (book, "ridge-const", figRidgeConst));
      check ("posteriorRidgePlot single draw safe KDE", verifyFigure (book, "ridge-single", figRidgeSingle));
      check ("pairDivergencePlot constant chains safe", verifyFigure (book, "pair-const", figPairConst));
      check ("energyBfmiPlot constant energy safe", verifyFigure (book, "energy-const", figEnergyConst));
      check ("ppcOverlayPlot labels y_rep even when draw 0 is constant",
        hasYRepLegend andalso verifyFigure (book, "ppc-mixed", figPpcMixed));
      check ("StatsPlotTheme.withSizePt sanitizes NaN/negative",
        Real.isFinite (#widthPt (#plotTheme safeTh)) andalso #widthPt (#plotTheme safeTh) >= 40.0
        andalso #heightPt (#plotTheme safeTh) >= 40.0)
    end

  val tests =
    Test.describe "stats/plot"
      [Test.it "themes" (fn () => wrapDiag testThemes),
       Test.it "all-22-plots" (fn () => wrapDiag testAll22Plots),
       Test.it "validation-errors" (fn () => wrapDiag testValidationErrors),
       Test.it "edge-cases-and-hardening" (fn () => wrapDiag testEdgeCasesAndHardening)]
end

structure StatsPlotTestsMain =
  Main (struct val name = "stats/plot" val tests = StatsPlotTests.tests end)
val () = StatsPlotTestsMain.main ()
