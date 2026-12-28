(* libraries: test/unit collections unicode calendar tensor math/float stats/core relation stats stats/relation *)
(* Black-box acceptance and regression tests for `lib/stats/relation` (`StatsRel`):
   Wilkinson formula materialization, custom contrasts, splines/poly/I/offset,
   DropNa/FailNa, mixedModelData, survivalData, panelData, timeSeriesColumn +
   CalendarSeries integration, formula model wrappers, and broom-style
   tidy/glance/augment tables. *)
structure StatsRelTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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

  fun testModelMatrixAndContrasts () =
    let
      val rel = Rel.fromColumns [
        RelCol.fromRealVector (RelCol.real "y") (RealVector.fromList [2.0, 4.1, 6.2, 8.0, 10.1, 12.2, 14.0, 16.1]),
        RelCol.fromRealVector (RelCol.real "x") (RealVector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]),
        RelCol.fromList (RelCol.int "kint") [1, 2, 3, 4, 5, 6, 7, 8],
        RelCol.fromList (RelCol.int64 "ki64") (List.map Int64.fromInt [2, 4, 6, 8, 10, 12, 14, 16]),
        RelCol.fromList (RelCol.bool "flag") [false, true, false, true, false, true, false, true],
        RelCol.fromList (RelCol.string "grp") ["A", "B", "C", "A", "B", "C", "A", "B"],
        RelCol.fromRealVector (RelCol.real "off") (RealVector.fromList [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8])
      ]

      (* Numeric types + offset + no-intercept + I() *)
      val mmNum = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ x + kint + ki64 + flag + I(x^2 + 1.0) + offset(off) - 1",
        contrasts = [],
        naAction = StatsRel.FailNa
      } rel

      (* Interactions: *, :, /, ^ and wildcard '.' *)
      val mmInter = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ x * flag + (kint + ki64)^2",
        contrasts = [],
        naAction = StatsRel.FailNa
      } rel

      val mmDot = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ .",
        contrasts = [],
        naAction = StatsRel.FailNa
      } (Rel.fromColumns [
        RelCol.fromList (RelCol.real "y") [1.0, 2.0, 3.0, 4.0],
        RelCol.fromList (RelCol.real "u") [0.5, 1.0, 1.5, 2.0],
        RelCol.fromList (RelCol.int "v") [10, 20, 30, 40]
      ])

      (* Categorical contrasts: Treatment (default & custom ref), Sum, Helmert, Poly, Diff *)
      val mmTreatC = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ grp",
        contrasts = [("grp", StatsFormula.ContrastTreatment (SOME "C"))],
        naAction = StatsRel.FailNa
      } rel
      val mmSum = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ grp",
        contrasts = [("grp", StatsFormula.ContrastSum)],
        naAction = StatsRel.FailNa
      } rel
      val mmHelmert = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ grp",
        contrasts = [("grp", StatsFormula.ContrastHelmert)],
        naAction = StatsRel.FailNa
      } rel
      val mmPoly = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ grp",
        contrasts = [("grp", StatsFormula.ContrastPoly)],
        naAction = StatsRel.FailNa
      } rel
      val mmDiff = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ grp",
        contrasts = [("grp", StatsFormula.ContrastDiff)],
        naAction = StatsRel.FailNa
      } rel

      (* Polynomial and spline basis terms *)
      val mmBasis = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ poly(x, 2) + bs(x, df=4) + ns(x, df=3)",
        contrasts = [],
        naAction = StatsRel.FailNa
      } rel

      (* Sum contrast column sums over balanced levels [0,1,2]: sum of rows 0,1,2 equals 0 *)
      val sumCol1 = Tensor.get (#x mmSum, [0, 1]) + Tensor.get (#x mmSum, [1, 1]) + Tensor.get (#x mmSum, [2, 1])
      val sumCol2 = Tensor.get (#x mmSum, [0, 2]) + Tensor.get (#x mmSum, [1, 2]) + Tensor.get (#x mmSum, [2, 2])

      (* Row 2 ("C") under Treatment(ref="C") must be [1.0, 0.0, 0.0] *)
      val treatCRow2 = [
        Tensor.get (#x mmTreatC, [2, 0]),
        Tensor.get (#x mmTreatC, [2, 1]),
        Tensor.get (#x mmTreatC, [2, 2])
      ]
    in
      check ("numeric modelMatrix shapes, I(), and offset",
        Option.isSome (#y mmNum)
        andalso Option.isSome (#offset mmNum)
        andalso Tensor.shape (valOf (#y mmNum)) = [8]
        andalso Tensor.shape (#x mmNum) = [8, 5]
        andalso Tensor.shape (valOf (#offset mmNum)) = [8]
        andalso approx (1.0e~12, Tensor.get (#x mmNum, [2, 4]), 10.0)
        andalso approx (1.0e~12, Tensor.get (valOf (#offset mmNum), [3]), 0.4)
        andalso Tensor.toList (#keptRows mmNum) = List.tabulate (8, Int64.fromInt));
      check ("interaction and wildcard '.' expansion",
        Tensor.shape (#x mmInter) = [8, 7]
        andalso Tensor.shape (#x mmDot) = [4, 3]);
      check ("contrasts (Treatment ref, Sum, Helmert, Poly, Diff)",
        Tensor.shape (#x mmTreatC) = [8, 3]
        andalso approx (1.0e~12, List.nth (treatCRow2, 0), 1.0)
        andalso approx (1.0e~12, List.nth (treatCRow2, 1), 0.0)
        andalso approx (1.0e~12, List.nth (treatCRow2, 2), 0.0)
        andalso approx (1.0e~12, sumCol1, 0.0)
        andalso approx (1.0e~12, sumCol2, 0.0)
        andalso Tensor.shape (#x mmHelmert) = [8, 3]
        andalso Tensor.shape (#x mmPoly) = [8, 3]
        andalso Tensor.shape (#x mmDiff) = [8, 3]);
      check ("poly/bs/ns basis expansion",
        Tensor.shape (#x mmBasis) = [8, 1 + 2 + 4 + 3]
        andalso Vector.length (#featureNames mmBasis) = 10)
    end

  fun testNaHandling () =
    let
      val nan = 0.0 / 0.0
      val relNa = Rel.fromColumns [
        RelCol.fromOptList (RelCol.real "y") [SOME 1.0, NONE, SOME 3.0, SOME 4.0, SOME 5.0],
        RelCol.fromList (RelCol.real "x") [1.0, 2.0, nan, 4.0, 5.0],
        RelCol.fromOptList (RelCol.string "g") [SOME "a", SOME "b", SOME "a", NONE, SOME "b"]
      ]
      val mmDrop = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ x + g",
        contrasts = [],
        naAction = StatsRel.DropNa
      } relNa
      val relAllMissing = Rel.fromColumns [
        RelCol.fromOptList (RelCol.real "y") [NONE, SOME 2.0],
        RelCol.fromOptList (RelCol.real "x") [SOME 1.0, NONE]
      ]
    in
      check ("DropNa drops NONE and NaN rows and preserves keptRows",
        Tensor.shape (#x mmDrop) = [2, 3]
        andalso Tensor.toList (#keptRows mmDrop) = [Int64.fromInt 0, Int64.fromInt 4]
        andalso approx (1.0e~12, Tensor.get (valOf (#y mmDrop), [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (valOf (#y mmDrop), [1]), 5.0));
      Expect.raises ("FailNa rejects missing/NaN rows", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsRel.modelMatrix {
          formula = StatsFormula.parse "y ~ x + g",
          contrasts = [],
          naAction = StatsRel.FailNa
        } relNa);
      Expect.raises ("DropNa leaving zero rows raises EmptyData", isStatsErr StatsError.EmptyData,
        fn () => StatsRel.modelMatrix {
          formula = StatsFormula.parse "y ~ x",
          contrasts = [],
          naAction = StatsRel.DropNa
        } relAllMissing);
      Expect.raises ("missing column raises InvalidInput", isStatsErr StatsError.InvalidInput,
        fn () => StatsRel.modelMatrix {
          formula = StatsFormula.parse "y ~ nonexistent",
          contrasts = [],
          naAction = StatsRel.DropNa
        } relNa)
    end

  fun testSpecializedExtractors () =
    let
      val relMix = Rel.fromColumns [
        RelCol.fromList (RelCol.real "y") [1.1, 2.0, 2.9, 1.5, 2.4, 3.3, 0.8, 1.9],
        RelCol.fromList (RelCol.real "x") [0.0, 1.0, 2.0, 0.0, 1.0, 2.0, 0.0, 1.0],
        RelCol.fromList (RelCol.string "site") ["S1", "S1", "S1", "S2", "S2", "S2", "S3", "S3"],
        RelCol.fromList (RelCol.string "ward") ["W1", "W1", "W2", "W1", "W1", "W2", "W1", "W2"]
      ]
      val mixOut = StatsRel.mixedModelData {
        formula = StatsFormula.parse "y ~ x + (1 + x | site) + (1 | site/ward)",
        contrasts = [],
        naAction = StatsRel.FailNa
      } relMix

      val relSurv = Rel.fromColumns [
        RelCol.fromList (RelCol.real "t0") [0.0, 0.0, 1.0, 0.5, 0.0, 2.0],
        RelCol.fromList (RelCol.real "t1") [3.0, 5.0, 4.0, 6.0, 2.5, 7.0],
        RelCol.fromList (RelCol.int "ev") [1, 0, 1, 1, 0, 1],
        RelCol.fromList (RelCol.real "age") [50.0, 60.0, 55.0, 65.0, 45.0, 70.0]
      ]
      val surv2 = StatsRel.survivalData {
        formula = StatsFormula.parse "Surv(t1, ev) ~ age",
        contrasts = [],
        naAction = StatsRel.FailNa
      } relSurv
      val surv3 = StatsRel.survivalData {
        formula = StatsFormula.parse "Surv(t0, t1, ev) ~ age",
        contrasts = [],
        naAction = StatsRel.FailNa
      } relSurv

      val relPanel = Rel.fromColumns [
        RelCol.fromList (RelCol.real "y") [10.0, 12.0, 20.0, 22.0, 30.0, 33.0],
        RelCol.fromList (RelCol.real "x") [1.0, 2.0, 1.0, 2.0, 1.0, 2.0],
        RelCol.fromList (RelCol.string "firm") ["F1", "F1", "F2", "F2", "F3", "F3"],
        RelCol.fromList (RelCol.int "year") [2020, 2021, 2020, 2021, 2020, 2021]
      ]
      val pnl = StatsRel.panelData {
        formula = StatsFormula.parse "y ~ x",
        entityCol = "firm",
        timeCol = SOME "year",
        contrasts = [],
        naAction = StatsRel.FailNa
      } relPanel

      (* Time series with KDate + CalendarSeries + KInstant *)
      val d1 = CivilDate.fromYmd {year = 2025, month = 1, day = 15}
      val d2 = CivilDate.fromYmd {year = 2025, month = 1, day = 5}
      val d3 = CivilDate.fromYmd {year = 2025, month = 2, day = 10}
      val relTs = Rel.fromColumns [
        RelCol.fromList (RelCol.date "dt") [d1, d2, d3],
        RelCol.fromList (RelCol.real "val") [20.0, 10.0, 30.0]
      ]
      val tsDate = StatsRel.timeSeriesColumn {
        timeCol = "dt",
        valueCol = "val",
        naAction = StatsRel.FailNa
      } relTs
      val timedVec = valOf (#timed tsDate)
      val monthly = CalendarSeries.aggregateByBucket {
        system = CalendarSystem.Gregorian,
        grain = CalendarSystem.GrainMonth,
        reduce = fn xs =>
          Vector.foldl (fn (x, acc) => acc + #value x) 0.0 xs
      } timedVec
      val relFromCal = StatsRel.fromCalendarTimed {dateCol = "date", valueCol = "val"} timedVec

      val relInst = Rel.fromColumns [
        RelCol.fromList (RelCol.instant "ts") [
          DateTime.instantFromEpochSeconds (IntInf.fromInt 200, 0),
          DateTime.instantFromEpochSeconds (IntInf.fromInt 100, 0)
        ],
        RelCol.fromList (RelCol.real "v") [2.0, 1.0]
      ]
      val tsInst = StatsRel.timeSeriesColumn {timeCol = "ts", valueCol = "v", naAction = StatsRel.FailNa} relInst
    in
      check ("mixedModelData extracts fixed + random terms",
        Tensor.shape (#x mixOut) = [8, 2]
        andalso List.length (#random mixOut) >= 2);
      check ("survivalData 2-arg and 3-arg Surv",
        not (Option.isSome (#startTime surv2))
        andalso Option.isSome (#startTime surv3)
        andalso Tensor.shape (#time surv3) = [6]
        andalso Tensor.shape (#event surv3) = [6]
        andalso Tensor.shape (#x surv3) = [6, 2]);
      check ("panelData extracts entityIds, timeIds, entityLabels",
        Tensor.shape (#x pnl) = [6, 2]
        andalso Tensor.shape (#entityIds pnl) = [6]
        andalso Option.isSome (#timeIds pnl)
        andalso Vector.length (#entityLabels pnl) = 3);
      check ("timeSeriesColumn sorts KDate and integrates with CalendarSeries",
        approx (1.0e~12, Tensor.get (#values tsDate, [0]), 10.0)
        andalso approx (1.0e~12, Tensor.get (#values tsDate, [1]), 20.0)
        andalso approx (1.0e~12, Tensor.get (#values tsDate, [2]), 30.0)
        andalso Tensor.toList (#order tsDate) = [Int64.fromInt 1, Int64.fromInt 0, Int64.fromInt 2]
        andalso Vector.length monthly = 2
        andalso approx (1.0e~12, #2 (Vector.sub (monthly, 0)), 30.0)
        andalso Rel.nrows relFromCal = 3);
      check ("timeSeriesColumn sorts KInstant",
        approx (1.0e~12, Tensor.get (#values tsInst, [0]), 1.0)
        andalso Option.isSome (#timed tsInst));
      Expect.raises ("survivalData rejects non-Surv formula", isStatsErr StatsError.InvalidFormula,
        fn () => StatsRel.survivalData {
          formula = StatsFormula.parse "t1 ~ age",
          contrasts = [],
          naAction = StatsRel.FailNa
        } relSurv)
    end

  fun testModelWrappersAndBroom () =
    let
      (* OLS & GLM & GAM relation *)
      val n = 24
      val xs = List.tabulate (n, fn i => Real.fromInt i / 4.0)
      val ysOls = List.map (fn x => 1.5 + 2.0 * x) xs
      val ysBin = List.tabulate (n, fn i => if i >= 12 then 1.0 else 0.0)
      val ysGam = List.map (fn x => 1.0 + Math.sin x) xs
      val ws = List.tabulate (n, fn _ => 1.0)
      val relReg = Rel.fromColumns [
        RelCol.fromList (RelCol.real "y") ysOls,
        RelCol.fromList (RelCol.real "y_bin") ysBin,
        RelCol.fromList (RelCol.real "y_gam") ysGam,
        RelCol.fromList (RelCol.real "x") xs,
        RelCol.fromList (RelCol.real "w") ws
      ]

      val olsFit = StatsRel.lmRel {
        formula = StatsFormula.parse "y ~ x",
        contrasts = [],
        naAction = StatsRel.FailNa,
        weights = SOME "w",
        covType = Regression.CovHC1,
        alpha = 0.05
      } relReg

      val glmFit = StatsRel.glmRel {
        formula = StatsFormula.parse "y_bin ~ x",
        family = Glm.FamBinomial,
        link = Glm.LinkCanonical,
        contrasts = [],
        naAction = StatsRel.FailNa,
        trials = NONE,
        weights = NONE,
        covType = Regression.CovClassical,
        maxIter = 50,
        tol = 1.0e~8,
        alpha = 0.05
      } relReg

      val gamFit = StatsRel.gamRel {
        formula = StatsFormula.parse "y_gam ~ s(x, k=6, bs=\"cr\")",
        family = Glm.FamGaussian,
        link = Glm.LinkCanonical,
        contrasts = [],
        naAction = StatsRel.FailNa,
        weights = NONE,
        criterion = Gam.CritReml,
        maxIter = 50,
        tol = 1.0e~6,
        alpha = 0.05
      } relReg

      (* Mixed-effects relation (lmer & glmer) *)
      val mixD = StatsDataset.makeMixedData {
        nGroups = 6, nPerGroup = 6, nFeatures = 1,
        randomSlope = false, tau0 = 0.8, tau1 = 0.0, sigma = 0.4, seed = 0w17
      }
      val nMix = Tensor.size (#y mixD)
      val relMix = Rel.fromColumns [
        RelCol.fromRealVector (RelCol.real "y") (Tensor.toRealVector (#y mixD)),
        RelCol.fromVector (RelCol.real "x") (Vector.tabulate (nMix, fn i => Tensor.get (#x mixD, [i, 0]))),
        RelCol.fromVector (RelCol.int64 "grp") (Tensor.toVector (#group mixD)),
        RelCol.fromVector (RelCol.real "y_bin") (Vector.tabulate (nMix, fn i =>
          if Tensor.get (#y mixD, [i]) > 0.0 then 1.0 else 0.0))
      ]

      val lmerFit = StatsRel.lmerRel {
        formula = StatsFormula.parse "y ~ x + (1 | grp)",
        contrasts = [],
        naAction = StatsRel.FailNa,
        reml = true,
        weights = NONE,
        maxIter = 200,
        tol = 1.0e~6,
        alpha = 0.05
      } relMix

      val glmerFit = StatsRel.glmerRel {
        formula = StatsFormula.parse "y_bin ~ x + (1 | grp)",
        family = Glm.FamBinomial,
        link = Glm.LinkCanonical,
        nAgq = 1,
        contrasts = [],
        naAction = StatsRel.FailNa,
        trials = NONE,
        weights = NONE,
        maxIter = 100,
        tol = 1.0e~5,
        alpha = 0.05
      } relMix

      (* Survival relation (coxPhRel & kmRel) *)
      val survD = StatsDataset.makeSurvivalData {
        nSamples = 40, nFeatures = 2, censorRate = 0.25,
        baselineRate = 0.1, baselineShape = 1.2, seed = 0w23
      }
      val relSurv = Rel.fromColumns [
        RelCol.fromRealVector (RelCol.real "time") (Tensor.toRealVector (#time survD)),
        RelCol.fromVector (RelCol.int64 "event") (Tensor.toVector (#event survD)),
        RelCol.fromVector (RelCol.real "x0") (Vector.tabulate (40, fn i => Tensor.get (#x survD, [i, 0]))),
        RelCol.fromVector (RelCol.real "x1") (Vector.tabulate (40, fn i => Tensor.get (#x survD, [i, 1]))),
        RelCol.fromVector (RelCol.string "arm") (Vector.tabulate (40, fn i => if i < 20 then "A" else "B"))
      ]

      val coxFit = StatsRel.coxPhRel {
        formula = StatsFormula.parse "Surv(time, event) ~ x0 + x1",
        contrasts = [],
        naAction = StatsRel.FailNa,
        strata = NONE,
        weights = NONE,
        cluster = NONE,
        robust = false,
        tieMethod = Survival.TieEfron,
        ridge = 0.0,
        alpha = 0.05,
        maxIter = 50,
        tol = 1.0e~8
      } relSurv

      val kmCurves = StatsRel.kmRel {
        formula = StatsFormula.parse "Surv(time, event) ~ arm",
        naAction = StatsRel.FailNa,
        weights = NONE,
        confLevel = 0.95
      } relSurv

      val aftFit = Survival.fitAft {
        dist = Survival.AftWeibull,
        time = #time survD,
        event = #event survD,
        x = #x survD,
        offset = NONE,
        weights = NONE,
        featureNames = NONE,
        alpha = 0.05,
        maxIter = 100,
        tol = 1.0e~8
      }

      (* TimeSeries & MCMC for remaining tidy/glance *)
      val arD = StatsDataset.makeArimaSeries {
        n = 60, ar = Vector.fromList [0.6], ma = Vector.fromList [],
        d = 0, sigma = 0.5, mean = 1.0, seed = 0w31
      }
      val arFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 0}, trend = true} (#y arD)

      val gaD = StatsDataset.makeGarchSeries {
        n = 120, omega = 0.1, alpha = Vector.fromList [0.15],
        beta = Vector.fromList [0.75], mu = 0.0, seed = 0w37
      }
      val gaFit = TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovNormal,
        p = 1, q = 1, meanOrder = 0, includeMean = true
      } (#y gaD)

      val idata : Mcmc.inference_data = {
        nChains = 2,
        nDraws = 40,
        posterior = [
          ("mu", Tensor.tabulate TensorDtype.f64 ([2, 40], fn idx =>
            case idx of [c, d] => Real.fromInt (d mod 7) * 0.1 + Real.fromInt c * 0.02 | _ => 0.0))
        ],
        logLikelihood = NONE,
        posteriorPredictive = [],
        sampleStats = NONE
      }

      (* broom tidy / glance / augment *)
      val tOls = StatsRel.tidyOls olsFit
      val tGlm = StatsRel.tidyGlm glmFit
      val tGam = StatsRel.tidyGam gamFit
      val tLmer = StatsRel.tidyLmer MixedEffects.DfSatterthwaite lmerFit
      val tCox = StatsRel.tidyCoxPh coxFit
      val tAft = StatsRel.tidyAft aftFit
      val tArima = StatsRel.tidyArima arFit
      val tGarch = StatsRel.tidyGarch gaFit
      val tMcmc = StatsRel.tidyMcmc {hdiProb = 0.90} idata

      val gOls = StatsRel.glanceOls olsFit
      val gGlm = StatsRel.glanceGlm glmFit
      val gGam = StatsRel.glanceGam gamFit
      val gLmer = StatsRel.glanceLmer lmerFit
      val gCox = StatsRel.glanceCoxPh coxFit
      val gAft = StatsRel.glanceAft aftFit
      val gArima = StatsRel.glanceArima arFit
      val gGarch = StatsRel.glanceGarch gaFit

      val aOls = StatsRel.augmentOls olsFit relReg
      val aGlm = StatsRel.augmentGlm glmFit relReg
      val aLmer = StatsRel.augmentLmer lmerFit relMix
    in
      check ("lmRel recovers y = 1.5 + 2.0*x",
        approx (1.0e~8, Tensor.get (Regression.params olsFit, [0]), 1.5)
        andalso approx (1.0e~8, Tensor.get (Regression.params olsFit, [1]), 2.0));
      check ("glmRel, gamRel, lmerRel, glmerRel, coxPhRel, kmRel succeed",
        #converged (Glm.summary glmFit)
        andalso #converged (Gam.summary gamFit)
        andalso #converged (MixedEffects.summaryLmer lmerFit)
        andalso #n (MixedEffects.glmerSummary glmerFit) = nMix
        andalso #converged (Survival.coxSummary coxFit)
        andalso Vector.length kmCurves = 2);
      check ("broom tidy* tables populated with expected columns",
        Rel.nrows tOls = 2 andalso Rel.hasCol (tOls, "term") andalso Rel.hasCol (tOls, "estimate")
        andalso Rel.nrows tGlm = 2 andalso Rel.hasCol (tGlm, "p_value")
        andalso Rel.nrows tGam >= 2
        andalso Rel.nrows tLmer >= 2
        andalso Rel.nrows tCox = 2
        andalso Rel.nrows tAft >= 2
        andalso Rel.nrows tArima >= 1
        andalso Rel.nrows tGarch >= 3
        andalso Rel.nrows tMcmc = 1 andalso Rel.hasCol (tMcmc, "r_hat"));
      check ("broom glance* single-row summaries",
        Rel.nrows gOls = 1 andalso Rel.nrows gGlm = 1
        andalso Rel.nrows gGam = 1 andalso Rel.nrows gLmer = 1
        andalso Rel.nrows gCox = 1 andalso Rel.nrows gAft = 1
        andalso Rel.nrows gArima = 1 andalso Rel.nrows gGarch = 1);
      check ("broom augment* attaches .fitted/.resid columns",
        Rel.nrows aOls = n andalso Rel.hasCol (aOls, ".fitted") andalso Rel.hasCol (aOls, ".resid")
        andalso Rel.nrows aGlm = n andalso Rel.hasCol (aGlm, ".pearson_resid") andalso Rel.hasCol (aGlm, ".deviance_resid")
        andalso Rel.nrows aLmer = nMix andalso Rel.hasCol (aLmer, ".fitted") andalso Rel.hasCol (aLmer, ".resid"));
      Expect.raises ("augmentOls row mismatch raises ShapeMismatch", isAnyStatsErr,
        fn () => StatsRel.augmentOls olsFit (Rel.limit 2 relReg))
    end

  fun testFormulaAndHardeningRegressions () =
    let
      val relCat = Rel.fromColumns [
        RelCol.fromList (RelCol.real "y") [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        RelCol.fromList (RelCol.real "x") [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        RelCol.fromList (RelCol.string "a") ["A1", "A1", "A1", "A2", "A2", "A2"],
        RelCol.fromList (RelCol.string "b") ["B1", "B2", "B3", "B1", "B2", "B3"],
        RelCol.fromList (RelCol.real "r") [10.0, 2.0, 0.0, ~0.0, 2.0, 10.0],
        RelCol.fromList (RelCol.real "off") [0.1, 0.2, 0.3, 0.4, 0.5, 0.6]
      ]

      val mmNest = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ a / b",
        contrasts = [], naAction = StatsRel.FailNa
      } relCat
      val mmCellNoIc = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ a : b - 1",
        contrasts = [], naAction = StatsRel.FailNa
      } relCat
      val mmSlopeByGrp = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ x : b",
        contrasts = [], naAction = StatsRel.FailNa
      } relCat
      val mmMainAndSlope = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ x + x : b",
        contrasts = [], naAction = StatsRel.FailNa
      } relCat
      val mmCrossNoIc = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ a * b - 1",
        contrasts = [], naAction = StatsRel.FailNa
      } relCat
      val mmRealFac = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y ~ factor(r) - 1",
        contrasts = [], naAction = StatsRel.FailNa
      } relCat

      (* kmRel colliding string values in multi-column strata *)
      val relKmCollide = Rel.fromColumns [
        RelCol.fromList (RelCol.real "time") [1.0, 2.0, 3.0, 4.0],
        RelCol.fromList (RelCol.int "event") [1, 1, 1, 1],
        RelCol.fromList (RelCol.string "a") ["x, b=y", "x, b=y", "x", "x"],
        RelCol.fromList (RelCol.string "b") ["z", "z", "y, b=z", "y, b=z"]
      ]
      val kmColl = StatsRel.kmRel {
        formula = StatsFormula.parse "Surv(time, event) ~ a + b",
        naAction = StatsRel.FailNa,
        weights = NONE,
        confLevel = 0.95
      } relKmCollide

      val d0 = CivilDate.fromYmd {year = 2025, month = 1, day = 1}
    in
      check ("Chambers-Hastie nested a / b produces 6 full-rank columns",
        Tensor.shape (#x mmNest) = [6, 6]);
      check ("Chambers-Hastie a : b - 1 produces all 6 cell indicators",
        Tensor.shape (#x mmCellNoIc) = [6, 6]);
      check ("Chambers-Hastie x : b (without main x) gives slope for every level of b",
        Tensor.shape (#x mmSlopeByGrp) = [6, 4]
        andalso approx (1.0e~12, Tensor.get (#x mmSlopeByGrp, [0, 1]), 1.0)
        andalso approx (1.0e~12, Tensor.get (#x mmSlopeByGrp, [1, 2]), 2.0)
        andalso approx (1.0e~12, Tensor.get (#x mmSlopeByGrp, [2, 3]), 3.0));
      check ("Chambers-Hastie x + x : b gives 4 columns (1 + x + 2 contrasts)",
        Tensor.shape (#x mmMainAndSlope) = [6, 4]);
      check ("Chambers-Hastie a * b - 1 gives 6 columns",
        Tensor.shape (#x mmCrossNoIc) = [6, 6]);
      check ("factor(KReal) sorts numerically (0 < 2 < 10) and collapses -0.0 with 0.0",
        Tensor.shape (#x mmRealFac) = [6, 3]
        andalso #featureNames mmRealFac = Vector.fromList ["r_0", "r_2", "r_10"]);
      check ("kmRel distinguishes colliding multi-column string strata",
        Vector.length kmColl = 2);
      Expect.raises ("ContrastTreatment rejects non-level '0abc' instead of parsing prefix 0",
        isStatsErr StatsError.InvalidInput,
        fn () => StatsRel.modelMatrix {
          formula = StatsFormula.parse "y ~ b",
          contrasts = [("b", StatsFormula.ContrastTreatment (SOME "0abc"))],
          naAction = StatsRel.FailNa
        } relCat);
      Expect.raises ("duplicate contrasts column raises InvalidConfig",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsRel.modelMatrix {
          formula = StatsFormula.parse "y ~ b",
          contrasts = [("b", StatsFormula.ContrastSum), ("b", StatsFormula.ContrastHelmert)],
          naAction = StatsRel.FailNa
        } relCat);
      Expect.raises ("lmRel rejects offset(...) instead of silently dropping it",
        isStatsErr StatsError.InvalidFormula,
        fn () => StatsRel.lmRel {
          formula = StatsFormula.parse "y ~ x + offset(off)",
          contrasts = [], naAction = StatsRel.FailNa, weights = NONE,
          covType = Regression.CovClassical, alpha = 0.05
        } relCat);
      Expect.raises ("fromCalendarTimed rejects empty column name",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsRel.fromCalendarTimed {dateCol = "", valueCol = "v"}
                   (Vector.fromList [{date = d0, value = 1.0}]))
    end

  val tests =
    Test.describe "stats/relation"
      [Test.it "model-matrix-and-contrasts" (fn () => wrapDiag testModelMatrixAndContrasts),
       Test.it "na-handling" (fn () => wrapDiag testNaHandling),
       Test.it "specialized-extractors" (fn () => wrapDiag testSpecializedExtractors),
       Test.it "model-wrappers-and-broom" (fn () => wrapDiag testModelWrappersAndBroom),
       Test.it "formula-and-hardening-regressions" (fn () => wrapDiag testFormulaAndHardeningRegressions)]
end

structure StatsRelTestsMain =
  Main (struct val name = "stats/relation" val tests = StatsRelTests.tests end)
val () = StatsRelTestsMain.main ()
