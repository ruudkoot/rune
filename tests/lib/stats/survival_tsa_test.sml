(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
(* Unit tests for Survival, StateSpace, and TimeSeries. *)
structure StatsSurvivalTsaTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testSurvivalNonParamAndCox () =
    let
      val time = Tensor.fromRealVector ([12], RealVector.fromList [
        1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0
      ])
      val event = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt [
        1, 1, 0, 1, 1, 0, 1, 1, 0, 1, 1, 0
      ])
      val entry = Tensor.fromRealVector ([12], RealVector.fromList [
        0.0, 0.0, 0.5, 0.0, 1.0, 0.0, 0.0, 1.5, 0.0, 0.0, 0.0, 0.0
      ])
      val grp = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt [
        0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1
      ])
      val km = Survival.kaplanMeier {
        time = time, event = event, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val kmLt = Survival.kaplanMeier {
        time = time, event = event, entry = SOME entry, weights = NONE, confLevel = 0.95
      }
      val rmstVal = Survival.rmst {tau = 10.0} km
      val na = Survival.nelsonAalen {
        time = time, event = event, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val tb = Survival.turnbullEm {
        left = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 5.0]),
        right = Tensor.fromRealVector ([4], RealVector.fromList [3.0, 4.0, 6.0, Real.posInf]),
        maxIter = 200, tol = 1.0e~9
      }

      (* Competing risks *)
      val evCr = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt [
        1, 2, 0, 1, 2, 0, 1, 1, 0, 2, 1, 2
      ])
      val aj = Survival.aalenJohansen {
        time = time, event = evCr, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val gTestRes = Survival.grayTest {
        time = time, event = evCr, group = grp, cause = 1
      }

      (* survDiff all 5 weights *)
      val sdWeights = [
        Survival.LogRank, Survival.PetoPeto, Survival.GehanWilcoxon,
        Survival.TaroneWare, Survival.FlemingHarrington 1.0
      ]
      val sdOk = List.all (fn w =>
        let val r = Survival.survDiff {time = time, event = event, group = grp, strata = NONE, weight = w}
        in #df r = 1 andalso #pValue r >= 0.0 andalso #pValue r <= 1.0 end) sdWeights

      (* Cox PH (Breslow, Efron, Exact, counting-process, strata, ridge, residuals, coxZph, concordance) *)
      val survDs = StatsDataset.makeSurvivalData {
        nSamples = 60, nFeatures = 2, censorRate = 0.25,
        baselineRate = 0.2, baselineShape = 1.4, seed = 0w42
      }
      val ties = [Survival.TieBreslow, Survival.TieEfron, Survival.TieExact]
      val tiesOk = List.all (fn tm =>
        let
          val f = Survival.fitCoxPh {
            time = #time survDs, event = #event survDs, x = #x survDs,
            startTime = NONE, strata = NONE, offset = NONE, weights = NONE,
            cluster = NONE, robust = true, tieMethod = tm, ridge = 0.0,
            featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~9
          }
          val s = Survival.coxSummary f
        in
          #converged s andalso #concordance s > 0.55
        end) ties

      val startT = Tensor.zeros TensorDtype.f64 [60]
      val strata = Tensor.tabulate TensorDtype.i64 ([60], fn [i] => Int64.fromInt (i mod 2) | _ => Int64.fromInt 0)
      val coxCp = Survival.fitCoxPh {
        time = #time survDs, event = #event survDs, x = #x survDs,
        startTime = SOME startT, strata = SOME strata, offset = NONE, weights = NONE,
        cluster = NONE, robust = true, tieMethod = Survival.TieEfron, ridge = 0.01,
        featureNames = SOME (Vector.fromList ["x1", "x2"]), alpha = 0.05,
        maxIter = 80, tol = 1.0e~9
      }
      val resKinds = [
        Survival.Martingale, Survival.Deviance, Survival.Score,
        Survival.Schoenfeld, Survival.ScaledSchoenfeld
      ]
      val coxResOk = List.all (fn rk =>
        List.all Real.isFinite (Tensor.toList (Survival.coxResiduals rk coxCp))) resKinds
      val zph = Survival.coxZph {transform = Survival.ZphKm} coxCp
      val bh = Survival.baselineHazard coxCp
      val lp = Survival.coxLinearPredictors coxCp
      val cHar = Survival.concordance {method = Survival.HarrellC, strata = NONE, weights = NONE}
        {time = #time survDs, event = #event survDs, riskScore = lp}
      val cUno = Survival.concordance {method = Survival.UnoC NONE, strata = NONE, weights = NONE}
        {time = #time survDs, event = #event survDs, riskScore = lp}
    in
      check ("KM (right-censored & left-truncated), RMST, Nelson-Aalen, Turnbull EM",
        Option.isSome (#median km)
        andalso #nTotal kmLt = 12
        andalso #rmst rmstVal > 0.0
        andalso Tensor.get (#cumHazard na, [0]) > 0.0
        andalso #converged tb);
      check ("Aalen-Johansen CIF & Gray's test",
        Tensor.rank (#cif aj) = 2
        andalso #df gTestRes = 1
        andalso #pValue gTestRes >= 0.0);
      check ("survDiff all 5 weights", sdOk);
      check ("Cox PH Breslow/Efron/Exact, counting-process, residuals, coxZph, Harrell/Uno C",
        tiesOk
        andalso #converged (Survival.coxSummary coxCp)
        andalso coxResOk
        andalso Vector.length (#rows zph) = 2
        andalso Tensor.dim (#times bh, 0) > 0
        andalso #cIndex cHar > 0.5
        andalso #cIndex cUno > 0.5)
    end

  fun testFineGrayAftAndFrailty () =
    let
      val n = 40
      val x = Tensor.tabulate TensorDtype.f64 ([n, 2], fn [i, j] =>
        if j = 0 then (if i mod 2 = 0 then 1.0 else 0.0)
        else Real.fromInt (i mod 5) * 0.3
      | _ => 0.0)
      val time = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        1.0 + 0.4 * Real.fromInt (i mod 10) + (if i mod 2 = 0 then 0.5 else 2.0)
      | _ => 1.0)
      val evBin = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
        Int64.fromInt (if i mod 5 = 0 then 0 else 1)
      | _ => Int64.fromInt 1)
      val evCr = Tensor.tabulate TensorDtype.i64 ([n], fn [i] =>
        Int64.fromInt (if i mod 5 = 0 then 0 else if i mod 3 = 0 then 2 else 1)
      | _ => Int64.fromInt 1)
      val fg = Survival.fitFineGray {
        time = time, event = evCr, cause = 1, x = x,
        strata = NONE, offset = NONE, featureNames = NONE,
        alpha = 0.05, maxIter = 80, tol = 1.0e~7
      }

      val xIc = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [n, 1], x]
      val aftDists = [
        Survival.AftWeibull,
        Survival.AftExponential,
        Survival.AftLogNormal,
        Survival.AftLogLogistic,
        Survival.AftGenGamma
      ]
      val aftOk = List.all (fn d =>
        let
          val f = Survival.fitAft {
            dist = d, time = time, event = evBin, x = xIc,
            offset = NONE, weights = NONE, featureNames = NONE,
            alpha = 0.05, maxIter = 120, tol = 1.0e~7
          }
          val s = Survival.aftSummary f
          val pr = Survival.aftPredict f {xNew = xIc, offsetNew = NONE, p = 0.5}
        in
          #converged s andalso #scale s > 0.0
          andalso Tensor.shape (#medianTime pr) = [n]
        end) aftDists

      val clus = Tensor.tabulate TensorDtype.i64 ([n], fn [i] => Int64.fromInt (i div 5) | _ => Int64.fromInt 0)
      val fr = Survival.fitGammaFrailty {
        time = time, event = evBin, x = x, cluster = clus,
        startTime = NONE, strata = NONE, offset = NONE,
        tieMethod = Survival.TieBreslow, featureNames = NONE,
        alpha = 0.05, maxIter = 60, tol = 1.0e~6
      }
      val frTerms = Survival.frailtyTerms fr
    in
      check ("Fine-Gray competing risks model",
        #converged (Survival.fineGraySummary fg)
        andalso Vector.length (Survival.fineGrayCoefTable fg) = 2);
      check ("AFT all 5 distributions + predict", aftOk);
      check ("Shared Gamma frailty Cox model",
        #converged (Survival.frailtySummary fr)
        andalso #nClusters (Survival.frailtySummary fr) = 8
        andalso Tensor.shape (#frailties frTerms) = [8])
    end

  fun testStateSpace () =
    let
      (* Local-level SSM: compare Joseph Kalman w/ NaN missing obs against exact marginalized MvNormal *)
      val ssm = {
        Z = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        T = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        R = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        Q = StateSpace.TimeInvariant (Tensor.reshape (Tensor.scalar TensorDtype.f64 0.5, [1, 1])),
        H = StateSpace.TimeInvariant (Tensor.reshape (Tensor.scalar TensorDtype.f64 1.0, [1, 1])),
        d = NONE, c = NONE,
        a1 = Tensor.zeros TensorDtype.f64 [1],
        P1 = Tensor.ones TensorDtype.f64 [1, 1],
        diffuse = false
      }
      val nan = 0.0 / 0.0
      val yWithNan = Tensor.fromRealVector ([4, 1], RealVector.fromList [1.2, nan, 2.1, 1.8])
      val kf = StateSpace.kalmanFilter ssm yWithNan

      (* Marginal distribution of observed [y0, y2, y3] at t = 0, 2, 3:
         Var(a_t) = 1.0 + t * 0.5, Cov(a_s, a_t) = 1.0 + min(s,t)*0.5, plus H = I *)
      val times = [0, 2, 3]
      val covObs = Tensor.tabulate TensorDtype.f64 ([3, 3], fn [i, j] =>
        let
          val ti = List.nth (times, i)
          val tj = List.nth (times, j)
          val base = 1.0 + Real.fromInt (Int.min (ti, tj)) * 0.5
        in
          if i = j then base + 1.0 else base
        end
      | _ => 0.0)
      val cholObs = Lapack.cholesky {uplo = Lapack.Lower} covObs
      val yObsVec = Tensor.fromRealVector ([3], RealVector.fromList [1.2, 2.1, 1.8])
      val mvLl = StatsDist.mvLogPdf (StatsDist.MvNormal {mean = Tensor.zeros TensorDtype.f64 [3], chol = cholObs}) yObsVec

      val ssmDiff = {
        Z = #Z ssm, T = #T ssm, R = #R ssm, Q = #Q ssm, H = #H ssm,
        d = NONE, c = NONE, a1 = #a1 ssm, P1 = #P1 ssm, diffuse = true
      }
      val kfDiff = StateSpace.kalmanFilter ssmDiff yWithNan
      val sm = StateSpace.rtsSmooth ssm yWithNan
      val (sim, _) = StateSpace.simulationSmooth ssm yWithNan (5, Random.fromSeed 0w42)

      (* Structural time series *)
      val nile = #values (StatsDataset.nileFlow ())
      val nileSub = Tensor.slice (nile, [Tensor.Range {start = SOME 0, stop = SOME 40, step = NONE}])
      val stLl = StateSpace.fitStructural StateSpace.LocalLevel nileSub
      val stLlt = StateSpace.fitStructural StateSpace.LocalLinearTrend nileSub
      val stSeas = StateSpace.fitStructural (StateSpace.BstsSeasonal 4) nileSub
      val fcSt = StateSpace.forecastStructural stLlt 4

      (* Markov-switching AR *)
      val yMs = Tensor.tabulate TensorDtype.f64 ([50], fn [i] =>
        (if (i div 15) mod 2 = 0 then 0.0 else 4.0) + (if i mod 2 = 0 then 0.3 else ~0.3)
      | _ => 0.0)
      val ms = StateSpace.fitMarkovSwitching (StateSpace.defaultMarkovSpec 2) yMs
    in
      check ("Joseph Kalman w/ NaN matches exact marginalized MvNormal logLik",
        approx (1.0e~10, #logLik kf, mvLl)
        andalso Real.isFinite (#logLik kfDiff)
        andalso #diffuseSteps kfDiff >= 1);
      check ("RTS smoother & Durbin-Koopman simulation smoother",
        Tensor.shape (#smoothedStates sm) = [4, 1]
        andalso Tensor.shape (#states sim) = [5, 4, 1]);
      check ("Structural time series (LocalLevel, LocalLinearTrend, BstsSeasonal) & forecast",
        #converged stLl andalso #converged stLlt andalso #converged stSeas
        andalso Tensor.shape (#mean fcSt) = [4]);
      check ("Markov-switching Hamilton filter + Kim smoother",
        #converged ms
        andalso Tensor.shape (#filteredProbs ms) = [50, 2]
        andalso Tensor.shape (#smoothedProbs ms) = [50, 2])
    end

  fun testTimeSeriesDiagnosticsAndModels () =
    let
      val air = #values (StatsDataset.airPassengers ())
      val air72 = Tensor.slice (air, [Tensor.Range {start = SOME 0, stop = SOME 72, step = NONE}])
      val arimaDs = StatsDataset.makeArimaSeries {
        n = 80, ar = Vector.fromList [0.6], ma = Vector.fromList [~0.2],
        d = 0, sigma = 0.5, mean = 1.0, seed = 0w42
      }
      val yTs = #y arimaDs
      val yTs2 = Tensor.add (yTs, Tensor.scalar TensorDtype.f64 0.5)

      val acfR = TimeSeries.acf {maxLag = 8, alpha = 0.05} yTs
      val pacfR = TimeSeries.pacf {maxLag = 6, alpha = 0.05, method = "yw"} yTs
      val ccfR = TimeSeries.ccf {maxLag = 4, alpha = 0.05} (yTs, yTs2)
      val lb = TimeSeries.ljungBox {lags = [4, 8], fitDf = 0} yTs
      val adf = TimeSeries.adfTest {maxLag = SOME 2, trend = TimeSeries.TrendConst} yTs
      val kpss = TimeSeries.kpssTest {trend = TimeSeries.TrendConst, lags = SOME 2} yTs
      val pp = TimeSeries.phillipsPerron {trend = TimeSeries.TrendConst, lags = SOME 2} yTs
      val za = TimeSeries.zivotAndrews {trend = TimeSeries.TrendConst, trim = 0.15, maxLag = SOME 2} yTs
      val gr = TimeSeries.grangerCausality {maxLag = 2} {x = yTs, y = yTs2}
      val decA = TimeSeries.decompose {period = 12, kind = TimeSeries.Additive} air72
      val decM = TimeSeries.decompose {period = 12, kind = TimeSeries.Multiplicative} air72
      val stlR = TimeSeries.stl {
        period = 12, sWindow = SOME 7, tWindow = NONE, lWindow = NONE,
        sDegree = 0, tDegree = 1, lDegree = 1, inner = 2, outer = 1, robust = true
      } air72
      val hpR = TimeSeries.hpFilter {lambda = 1600.0} yTs
      val pgram = TimeSeries.periodogram {detrend = true, window = SOME "hann"} yTs
      val welch = TimeSeries.welchPsd {nPerSeg = 32, nOverlap = SOME 16, window = "hann"} yTs

      (* ARIMA / SARIMAX / autoArima / ETS *)
      val arimaFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 1}, trend = true} yTs
      val fcArima = TimeSeries.forecastArima {horizon = 5, alpha = 0.05, exogFuture = NONE} arimaFit
      val sarimaxFit = TimeSeries.fitSarimax {
        order = {p = 1, d = 1, q = 0},
        seasonal = {P = 1, D = 1, Q = 0, s = 12},
        exog = NONE, trend = false,
        enforceStationarity = true, enforceInvertibility = true
      } air72
      val autoA = TimeSeries.autoArima {
        maxP = 2, maxD = 1, maxQ = 2, maxSP = 0, maxSD = 0, maxSQ = 0,
        period = 1, exog = NONE, seasonal = false, stepwise = true, ic = "aicc"
      } yTs
      val etsFit = TimeSeries.fitEts {
        error = SOME TimeSeries.EtsAdd, trend = SOME TimeSeries.EtsTrendAdd,
        seasonal = SOME TimeSeries.EtsSeasNone, period = 1, damped = SOME false
      } yTs
      val fcEts = TimeSeries.forecastEts {horizon = 6, alpha = 0.05} etsFit
      val etsSeasFit = TimeSeries.fitEts {
        error = SOME TimeSeries.EtsMul, trend = SOME TimeSeries.EtsTrendAdd,
        seasonal = SOME TimeSeries.EtsSeasMul, period = 12, damped = SOME false
      } air72
      val fcEtsSeas = TimeSeries.forecastEts {horizon = 6, alpha = 0.05} etsSeasFit

      (* VAR / SVAR / IRF / FEVD / Johansen / VECM *)
      val varDs = StatsDataset.makeVarSeries {n = 60, nVars = 2, lags = 1, seed = 0w99}
      val varFit = TimeSeries.fitVar {
        lags = SOME 1, maxLag = 3, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE
      } (#y varDs)
      val fcVar = TimeSeries.forecastVar {horizon = 4, alpha = 0.05, exogFuture = NONE} varFit
      val svarSr = TimeSeries.fitSvar {
        kind = TimeSeries.ShortRun,
        aMask = SOME (Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 1.0, 1.0])),
        bMask = SOME (Tensor.identity TensorDtype.f64 2)
      } varFit
      val svarLr = TimeSeries.fitSvar {
        kind = TimeSeries.LongRun, aMask = NONE, bMask = NONE
      } varFit
      val irfR = TimeSeries.irf {
        horizon = 6, orthogonalized = true, cumulative = false,
        bootstrapReps = 20, alpha = 0.05, seed = 0w1
      } varFit
      val sIrfR = TimeSeries.svarIrf {
        horizon = 6, cumulative = false, bootstrapReps = 20, alpha = 0.05, seed = 0w1
      } svarSr
      val fevdR = TimeSeries.fevd {horizon = 6} varFit

      (* Cointegrated system for Johansen & VECM *)
      val yCoint = Tensor.tabulate TensorDtype.f64 ([60, 2], fn [i, j] =>
        let
          val rw = Real.fromInt i * 0.2 + Math.sin (0.3 * Real.fromInt i)
          val stat = 0.4 * Math.cos (0.5 * Real.fromInt i)
        in
          if j = 0 then rw else 2.0 * rw + stat
        end
      | _ => 0.0)
      val joh = TimeSeries.johansenTest {lags = 2, detOrder = 0} yCoint
      val vecm = TimeSeries.fitVecm {lags = 2, rank = 1, detOrder = 0} yCoint
      val fcVecm = TimeSeries.forecastVecm {horizon = 4, alpha = 0.05} vecm

      (* GARCH / EGARCH / GJR / APARCH & DCC-GARCH *)
      val garchDs = StatsDataset.makeGarchSeries {
        n = 120, omega = 0.05, alpha = Vector.fromList [0.12], beta = Vector.fromList [0.78],
        mu = 0.0, seed = 0w17
      }
      val yG = #y garchDs
      val archLm = TimeSeries.archLmTest {lags = 4} yG
      val garchModels = [
        TimeSeries.Garch, TimeSeries.Egarch,
        TimeSeries.GjrGarch, TimeSeries.Aparch
      ]
      val garchOk = List.all (fn gm =>
        let
          val f = TimeSeries.fitGarch {
            model = gm, dist = TimeSeries.InnovNormal, p = 1, q = 1,
            meanOrder = 0, includeMean = true
          } yG
          val fc = TimeSeries.forecastGarch {horizon = 4} f
        in
          #converged (TimeSeries.garchSummary f)
          andalso Vector.length (TimeSeries.garchQmlCoefTable f) >= 3
          andalso Tensor.shape (#volatility fc) = [4]
        end) garchModels
      val garchT = TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovStudentT, p = 1, q = 1,
        meanOrder = 0, includeMean = false
      } yG

      val yDcc = Tensor.tabulate TensorDtype.f64 ([80, 2], fn [i, j] =>
        if j = 0 then Tensor.get (yG, [i])
        else 0.6 * Tensor.get (yG, [i]) + 0.5 * Tensor.get (yG, [(i + 15) mod 120])
      | _ => 0.0)
      val dcc = TimeSeries.fitDccGarch {
        univariateModel = TimeSeries.Garch, dist = TimeSeries.InnovNormal,
        p = 1, q = 1, dccA = 1, dccB = 1
      } yDcc
      val fcDcc = TimeSeries.forecastDccGarch {horizon = 3} dcc
    in
      check ("ACF, PACF, CCF, Ljung-Box, ADF/KPSS/PP/ZA, Granger, decompose, STL, HP, FFT PSD",
        Tensor.shape (#acf acfR) = [9]
        andalso Tensor.shape (#pacf pacfR) = [6]
        andalso Tensor.shape (#ccf ccfR) = [9]
        andalso Tensor.shape (#pValues lb) = [2]
        andalso #pValue adf < 0.05 andalso #pValue kpss > 0.05
        andalso #pValue pp < 0.05 andalso Real.isFinite (#stat za)
        andalso Tensor.shape (#fStats gr) = [2]
        andalso Tensor.shape (#seasonal decA) = [72]
        andalso Tensor.shape (#seasonal decM) = [72]
        andalso Tensor.shape (#trend stlR) = [72]
        andalso Tensor.shape (#cycle hpR) = [80]
        andalso Tensor.dim (#power pgram, 0) > 10
        andalso Tensor.dim (#power welch, 0) > 5);
      check ("ARIMA & forecast",
        #converged (TimeSeries.arimaSummary arimaFit)
        andalso Tensor.shape (#mean fcArima) = [5]);
      check ("SARIMAX logLik",
        Real.isFinite (#logLik (TimeSeries.arimaSummary sarimaxFit)));
      check ("autoArima",
        #converged (TimeSeries.arimaSummary autoA));
      check ("ETS & forecast",
        #converged (TimeSeries.etsSummary etsFit)
        andalso Tensor.shape (#mean fcEts) = [6]
        andalso Real.isFinite (#aicc (TimeSeries.etsSummary etsSeasFit))
        andalso Tensor.shape (#mean fcEtsSeas) = [6]);
      check ("VAR, SVAR (ShortRun/LongRun), IRF, FEVD, Johansen, VECM",
        #isStable (TimeSeries.varSummary varFit)
        andalso Tensor.shape (#mean fcVar) = [4, 2]
        andalso Tensor.shape (#impact (TimeSeries.svarMats svarSr)) = [2, 2]
        andalso Tensor.shape (#impact (TimeSeries.svarMats svarLr)) = [2, 2]
        andalso Tensor.shape (#irf irfR) = [7, 2, 2]
        andalso Tensor.shape (#irf sIrfR) = [7, 2, 2]
        andalso Tensor.shape fevdR = [6, 2, 2]
        andalso Tensor.shape (#traceStats joh) = [2]
        andalso #rank (TimeSeries.vecmSummary vecm) = 1
        andalso Tensor.shape (#mean fcVecm) = [4, 2]);
      check ("ARCH-LM, GARCH/EGARCH/GJR/APARCH (Normal/t), QML & DCC-GARCH",
        #df archLm = 4
        andalso garchOk
        andalso #converged (TimeSeries.garchSummary garchT)
        andalso #converged (TimeSeries.dccSummary dcc)
        andalso Tensor.shape (TimeSeries.dccCorrelations dcc) = [80, 2, 2]
        andalso Tensor.shape (#covariances fcDcc) = [3, 2, 2])
    end

  fun testGate2Regressions () =
    let
      (* 1. Cox PH TieExact under heavy-tie separation (n=15, 10 tied events at t=2.0, 5 survivors): logLik <= 0.0 *)
      val nCox = 15
      val tCox = Tensor.tabulate TensorDtype.f64 ([nCox], fn [i] => if i < 10 then 2.0 else 5.0 | _ => 2.0)
      val evCox = Tensor.tabulate TensorDtype.i64 ([nCox], fn [i] => Int64.fromInt (if i < 10 then 1 else 0) | _ => Int64.fromInt 0)
      val xCoxSep = Tensor.tabulate TensorDtype.f64 ([nCox, 1], fn [i, _] =>
        if i < 10 then 1.0 + 0.02 * Real.fromInt (i mod 3)
        else 0.02 * Real.fromInt (i mod 2)
      | _ => 0.0)
      val coxTieSep = Survival.fitCoxPh {
        time = tCox, event = evCox, x = xCoxSep,
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE,
        robust = false, tieMethod = Survival.TieExact, ridge = 0.0,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~9
      }
      val xCoxConstSep = Tensor.tabulate TensorDtype.f64 ([nCox, 1], fn [i, _] =>
        if i < 10 then 1.0 else 0.0
      | _ => 0.0)
      val coxTieConst = Survival.fitCoxPh {
        time = tCox, event = evCox, x = xCoxConstSep,
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE,
        robust = false, tieMethod = Survival.TieExact, ridge = 0.0,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~9
      }

      (* 2. SVAR IRF on LongRun (Blanchard-Quah) and non-lower-triangular ShortRun *)
      val varDs = StatsDataset.makeVarSeries {n = 80, nVars = 2, lags = 1, seed = 0w123}
      val varFit = TimeSeries.fitVar {
        lags = SOME 1, maxLag = 2, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE
      } (#y varDs)
      val svarLr = TimeSeries.fitSvar {
        kind = TimeSeries.LongRun, aMask = NONE, bMask = NONE
      } varFit
      val svarSrUpper = TimeSeries.fitSvar {
        kind = TimeSeries.ShortRun,
        aMask = SOME (Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 1.0, 0.0, 1.0])),
        bMask = SOME (Tensor.identity TensorDtype.f64 2)
      } varFit
      val sIrfLr = TimeSeries.svarIrf {
        horizon = 4, cumulative = false, bootstrapReps = 30, alpha = 0.05, seed = 0w11
      } svarLr
      val sIrfSrUpper = TimeSeries.svarIrf {
        horizon = 4, cumulative = false, bootstrapReps = 30, alpha = 0.05, seed = 0w12
      } svarSrUpper
      fun checkIrfBracket (res : {irf : Tensor.f64, ciLo : Tensor.f64, ciHi : Tensor.f64}) : bool =
        let
          fun loop (h, i, j) =
            if h > 4 then true
            else if i >= 2 then loop (h + 1, 0, 0)
            else if j >= 2 then loop (h, i + 1, 0)
            else
              let
                val lo = Tensor.get (#ciLo res, [h, i, j])
                val mid = Tensor.get (#irf res, [h, i, j])
                val hi = Tensor.get (#ciHi res, [h, i, j])
              in
                Real.isFinite lo andalso Real.isFinite mid andalso Real.isFinite hi
                andalso lo <= mid + 1.0e~12 andalso mid <= hi + 1.0e~12
                andalso loop (h, i, j + 1)
              end
        in
          loop (0, 0, 0)
        end

      (* 3. fitSarimax InsufficientData on large seasonal lag and RankDeficient on collinear exog *)
      val y15 = Tensor.tabulate TensorDtype.f64 ([15], fn [i] => Math.sin (0.4 * Real.fromInt i) | _ => 0.0)
      val y30 = Tensor.tabulate TensorDtype.f64 ([30], fn [i] => Math.sin (0.3 * Real.fromInt i) + 0.05 * Real.fromInt i | _ => 0.0)
      val exCol = Tensor.tabulate TensorDtype.f64 ([30, 2], fn [i, j] =>
        let val v = Math.cos (0.2 * Real.fromInt i) in if j = 0 then v else 2.0 * v end
      | _ => 0.0)
      val () = (
        Expect.raises ("fitSarimax rejects nEff <= p + sp*sEff with InsufficientData",
          isStatsErr StatsError.InsufficientData,
          fn () => TimeSeries.fitSarimax {
            order = {p = 1, d = 0, q = 0},
            seasonal = {P = 1, D = 0, Q = 0, s = 14},
            exog = NONE, trend = false,
            enforceStationarity = true, enforceInvertibility = true
          } y15);
        Expect.raises ("fitSarimax rejects strictly collinear exog with RankDeficient",
          isStatsErr StatsError.RankDeficient,
          fn () => TimeSeries.fitSarimax {
            order = {p = 1, d = 0, q = 0},
            seasonal = {P = 0, D = 0, Q = 0, s = 1},
            exog = SOME exCol, trend = false,
            enforceStationarity = true, enforceInvertibility = true
          } y30)
      )

      (* 4. Egarch with InnovSkewT and InnovGed *)
      val garchDs = StatsDataset.makeGarchSeries {
        n = 120, omega = 0.05, alpha = Vector.fromList [0.12], beta = Vector.fromList [0.78],
        mu = 0.0, seed = 0w17
      }
      val yG = #y garchDs
      val egSkewT = TimeSeries.fitGarch {
        model = TimeSeries.Egarch, dist = TimeSeries.InnovSkewT, p = 1, q = 1,
        meanOrder = 0, includeMean = true
      } yG
      val egGed = TimeSeries.fitGarch {
        model = TimeSeries.Egarch, dist = TimeSeries.InnovGed, p = 1, q = 1,
        meanOrder = 0, includeMean = true
      } yG
      val fcSkewT = TimeSeries.forecastGarch {horizon = 5} egSkewT
      val fcGed = TimeSeries.forecastGarch {horizon = 5} egGed
      val sSkewT = TimeSeries.garchSummary egSkewT
      val sGed = TimeSeries.garchSummary egGed
      fun checkForecastOk (fc : {mean : Tensor.f64, variance : Tensor.f64, volatility : Tensor.f64}) : bool =
        Tensor.shape (#volatility fc) = [5]
        andalso List.all Real.isFinite (Tensor.toList (#mean fc))
        andalso List.all (fn v => Real.isFinite v andalso v > 0.0) (Tensor.toList (#variance fc))
        andalso List.all (fn v => Real.isFinite v andalso v > 0.0) (Tensor.toList (#volatility fc))
      (* Verify Skew-T stdResiduals and expectedAbsZ consistency with 1-step EGARCH forecast *)
      val zSkewT = TimeSeries.garchStdResiduals egSkewT
      val volSkewT = TimeSeries.garchVolatility egSkewT
      val nSkew = Tensor.dim (zSkewT, 0)
      val zLast = Tensor.get (zSkewT, [nSkew - 1])
      val sigLast = Tensor.get (volSkewT, [nSkew - 1])
      val tblSkewT = TimeSeries.garchCoefTable egSkewT
      fun findCoef (nm : string) : real =
        case Vector.find (fn r => #name r = nm) tblSkewT of
          SOME r => #estimate r
        | NONE => 0.0
      val omSk = findCoef "omega"
      val alSk = findCoef "alpha1"
      val gaSk = findCoef "gamma1"
      val beSk = findCoef "beta1"
      val nuSk = findCoef "nu"
      val lamSk = findCoef "lambda"
      val lAbs = Real.abs lamSk
      val cSk = Math.exp (Special.lgamma (0.5 * (nuSk + 1.0)) - Special.lgamma (0.5 * nuSk))
                / Math.sqrt (Math.pi * (nuSk - 2.0))
      val m1Half = cSk * ((nuSk - 2.0) / (nuSk - 1.0))
      val aPos = 4.0 * lAbs * m1Half
      val bSk = Math.sqrt (Real.max (1.0e~12, 1.0 + 3.0 * lAbs * lAbs - aPos * aPos))
      val u0 = aPos / (1.0 + lAbs)
      val i1 = m1Half * Math.pow (1.0 + (u0 * u0) / (nuSk - 2.0), ~0.5 * (nuSk - 1.0))
      val sfTail = Dist.sf (Dist.StudentT {df = nuSk}) (u0 * Math.sqrt (nuSk / (nuSk - 2.0)))
      val eAbsZExpected = 2.0 * (1.0 + lAbs) / bSk * ((1.0 + lAbs) * i1 - aPos * sfTail)
      val logH1Pred = omSk + alSk * (Real.abs zLast - eAbsZExpected) + gaSk * zLast + beSk * 2.0 * Math.ln sigLast
      val logH1Fc = Math.ln (Tensor.get (#variance fcSkewT, [0]))
      val zOk =
        List.all Real.isFinite (Tensor.toList zSkewT)
        andalso nuSk > 2.0 andalso lAbs < 1.0
        andalso eAbsZExpected > 0.0 andalso eAbsZExpected < 1.0
        andalso approx (1.0e~10, logH1Fc, logH1Pred)
    in
      check ("fitCoxPh TieExact under heavy-tie separation has logLik <= 0.0",
        Real.isFinite (#logLik (Survival.coxSummary coxTieSep))
        andalso #logLik (Survival.coxSummary coxTieSep) <= 0.0
        andalso Real.isFinite (#logLik (Survival.coxSummary coxTieConst))
        andalso #logLik (Survival.coxSummary coxTieConst) <= 0.0);
      check ("svarIrf LongRun & upper-triangular ShortRun non-collapsed CIs and ciLo <= irf <= ciHi",
        checkIrfBracket sIrfLr
        andalso checkIrfBracket sIrfSrUpper
        andalso Tensor.get (#ciHi sIrfLr, [0, 0, 1]) - Tensor.get (#ciLo sIrfLr, [0, 0, 1]) > 1.0e~6
        andalso Tensor.get (#ciHi sIrfLr, [1, 0, 1]) - Tensor.get (#ciLo sIrfLr, [1, 0, 1]) > 1.0e~6
        andalso Tensor.get (#ciHi sIrfSrUpper, [0, 0, 1]) - Tensor.get (#ciLo sIrfSrUpper, [0, 0, 1]) > 1.0e~6);
      check ("fitGarch Egarch + InnovSkewT and InnovGed converge with finite logLik & forecasts",
        #converged sSkewT andalso Real.isFinite (#logLik sSkewT) andalso Real.isFinite (#persistence sSkewT)
        andalso #converged sGed andalso Real.isFinite (#logLik sGed) andalso Real.isFinite (#persistence sGed)
        andalso checkForecastOk fcSkewT
        andalso checkForecastOk fcGed
        andalso zOk)
    end

  fun testAuditRegressionsStateSpace () =
    let
      val nan = 0.0 / 0.0
      (* 1. Diffuse Kalman filter & RTS smoother with shrinking T = 0.01 across missing obs *)
      val specShrink : StateSpace.ssm_spec = {
        Z = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [1.0])),
        T = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [0.01])),
        R = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [1.0])),
        Q = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [0.0])),
        H = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [1.0])),
        d = NONE,
        c = NONE,
        a1 = Tensor.zeros TensorDtype.f64 [1],
        P1 = Tensor.ones TensorDtype.f64 [1, 1],
        diffuse = true
      }
      val yShrink = Tensor.fromRealVector ([6, 1], RealVector.fromList [nan, nan, nan, nan, 5.0, 6.0])
      val kfShrink = StateSpace.kalmanFilter specShrink yShrink
      val smShrink = StateSpace.rtsSmooth specShrink yShrink

      (* 2. Small-scale diffuse Kalman filter (exact Jacobian scaling invariant at 1e-8 scale) *)
      val sScale = 1.0e~8
      val specUnit : StateSpace.ssm_spec = {
        Z = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        T = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        R = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        Q = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        H = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        d = NONE, c = NONE,
        a1 = Tensor.zeros TensorDtype.f64 [1],
        P1 = Tensor.ones TensorDtype.f64 [1, 1],
        diffuse = true
      }
      val specSmall : StateSpace.ssm_spec = {
        Z = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        T = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        R = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        Q = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [sScale * sScale])),
        H = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 1], RealVector.fromList [sScale * sScale])),
        d = NONE, c = NONE,
        a1 = Tensor.zeros TensorDtype.f64 [1],
        P1 = Tensor.ones TensorDtype.f64 [1, 1],
        diffuse = true
      }
      val yUnit = Tensor.fromRealVector ([4, 1], RealVector.fromList [1.0, 2.0, 3.0, 4.0])
      val ySmall = Tensor.fromRealVector ([4, 1], RealVector.fromList [sScale, 2.0 * sScale, 3.0 * sScale, 4.0 * sScale])
      val kfUnit = StateSpace.kalmanFilter specUnit yUnit
      val kfSmall = StateSpace.kalmanFilter specSmall ySmall

      (* 3. fitStructural LocalLevel conditioning on large constant offset (1e7) *)
      val baseList = List.tabulate (30, fn i =>
        let val x = Real.fromInt i
        in 2.0 + 0.3 * x + 0.8 * Math.sin (0.6 * x) + 0.4 * Math.cos (1.1 * x) end)
      val yStructBase = Tensor.fromRealVector ([30], RealVector.fromList baseList)
      val bigOff = 1.0e7
      val yStructOff = Tensor.fromRealVector ([30], RealVector.fromList (List.map (fn v => v + bigOff) baseList))
      val fitStructBase = StateSpace.fitStructural StateSpace.LocalLevel yStructBase
      val fitStructOff = StateSpace.fitStructural StateSpace.LocalLevel yStructOff
      val lvlMaxDiff =
        let
          fun loop (i, m) =
            if i >= 30 then m
            else
              let
                val d = Real.abs ((Tensor.get (#level fitStructOff, [i]) - bigOff) - Tensor.get (#level fitStructBase, [i]))
              in loop (i + 1, Real.max (m, d)) end
        in loop (0, 0.0) end

      (* 4. fitMarkovSwitching AR(1) on high-mean switching series (true intercepts ~748, ~752 << yMean ~5000) *)
      val msYArr = RealArray.array (80, 5000.0)
      val () =
        let
          fun gen t =
            if t >= 80 then ()
            else
              let
                val c = if t < 40 then 748.0 else 752.0
                val noise = 0.25 * Math.sin (1.7 * Real.fromInt t) + 0.15 * Math.cos (2.9 * Real.fromInt t)
                val yt = c + 0.85 * RealArray.sub (msYArr, t - 1) + noise
              in
                RealArray.update (msYArr, t, yt);
                gen (t + 1)
              end
        in gen 1 end
      val msY = Tensor.fromRealVector ([80], RealArray.vector msYArr)
      val msAr = StateSpace.fitMarkovSwitching {
        kRegimes = 2, arOrder = 1, switchingVariance = false, switchingAr = false,
        maxIter = 80, tol = 1.0e~6
      } msY
      val m0 = Tensor.get (#regimeMeans msAr, [0])
      val m1 = Tensor.get (#regimeMeans msAr, [1])
    in
      check ("Diffuse Kalman & RTS preserve diffuse state across shrinking T and missing NaN obs",
        #diffuseSteps kfShrink = 5
        andalso approx (1.0e~10, Tensor.get (#filteredStates kfShrink, [4, 0]), 5.0)
        andalso approx (1.0e~10, Tensor.get (#smoothedStates smShrink, [4, 0]), 5.06 / 1.0001)
        andalso List.all Real.isFinite (Tensor.toList (#smoothedStates smShrink)));
      check ("Small-scale diffuse Kalman satisfies exact Jacobian log-likelihood scaling",
        #diffuseSteps kfSmall = 1
        andalso Real.isFinite (#logLik kfSmall)
        andalso approx (1.0e~7, #logLik kfSmall, #logLik kfUnit - 3.0 * Math.ln sScale));
      check ("fitStructural LocalLevel is invariant under 1e7 level offset",
        Real.isFinite (#logLik fitStructOff)
        andalso lvlMaxDiff < 5.0e~2
        andalso relApprox (5.0e~2, #obsVar fitStructOff, #obsVar fitStructBase));
      check ("fitMarkovSwitching AR(1) recovers high-mean intercepts outside naive yMean +/- 50*sdY box",
        Real.isFinite (#logLik msAr)
        andalso m0 > 600.0 andalso m0 < 900.0
        andalso m1 > 600.0 andalso m1 < 900.0)
    end

  fun testAuditRegressionsSurvival () =
    let
      (* 1. Extreme-weight KM & Nelson-Aalen valid CIs (no NaN; KM finite in [0,1]; NA moderate finite) *)
      val tExt = Tensor.fromRealVector ([3], RealVector.fromList [1.0, 2.0, 3.0])
      val eExt = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [1, 1, 1])
      val wExt = Tensor.fromRealVector ([3], RealVector.fromList [1.0e~6, 1.0, 1.0e6])
      val wMod = Tensor.fromRealVector ([3], RealVector.fromList [1.0e~3, 1.0, 1.0e3])
      val kmExt = Survival.kaplanMeier {
        time = tExt, event = eExt, entry = NONE, weights = SOME wExt, confLevel = 0.95
      }
      val naExt = Survival.nelsonAalen {
        time = tExt, event = eExt, entry = NONE, weights = SOME wExt, confLevel = 0.95
      }
      val naMod = Survival.nelsonAalen {
        time = tExt, event = eExt, entry = NONE, weights = SOME wMod, confLevel = 0.95
      }
      val kmCiOk =
        List.all (fn v => Real.isFinite v andalso v >= 0.0 andalso v <= 1.0) (Tensor.toList (#ciLo kmExt))
        andalso List.all (fn v => Real.isFinite v andalso v >= 0.0 andalso v <= 1.0) (Tensor.toList (#ciHi kmExt))
      val naCiOk =
        List.all (fn v => Real.isFinite v andalso v >= 0.0) (Tensor.toList (#ciLo naExt))
        andalso List.all (fn v => not (Real.isNan v) andalso v >= 0.0) (Tensor.toList (#ciHi naExt))
        andalso List.all (fn v => Real.isFinite v andalso v >= 0.0) (Tensor.toList (#ciLo naMod))
        andalso List.all (fn v => Real.isFinite v andalso v >= 0.0) (Tensor.toList (#ciHi naMod))

      (* 2. RMST skips negative event times without integrating negative area *)
      val kmNeg = Survival.kaplanMeier {
        time = Tensor.fromRealVector ([3], RealVector.fromList [~2.0, 2.0, 4.0]),
        event = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [1, 1, 1]),
        entry = NONE, weights = NONE, confLevel = 0.95
      }
      val rmstNeg = Survival.rmst {tau = 4.0} kmNeg

      (* 3. Cox PH shift invariance under +600 and -600 offsets (overflow/underflow guard) *)
      val tCox = Tensor.fromRealVector ([12], RealVector.fromList [
        1.0, 2.0, 2.0, 3.0, 4.0, 5.0, 6.0, 6.0, 7.0, 8.0, 9.0, 10.0
      ])
      val eCox = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt [
        1, 1, 1, 0, 1, 1, 1, 1, 0, 1, 0, 1
      ])
      val xCox = Tensor.fromRealVector ([12, 2], RealVector.fromList [
        0.5, 1.0, ~0.3, 0.0, 1.2, 1.0, ~0.8, 0.0, 0.2, 1.0, ~0.1, 0.0,
        0.9, 1.0, ~0.5, 0.0, 0.4, 1.0, ~1.1, 0.0, 0.7, 1.0, ~0.2, 0.0
      ])
      val offPos = Tensor.fromRealVector ([12], RealVector.tabulate (12, fn _ => 600.0))
      val offNeg = Tensor.fromRealVector ([12], RealVector.tabulate (12, fn _ => ~600.0))
      val coxBase = Survival.fitCoxPh {
        time = tCox, event = eCox, x = xCox, startTime = NONE, strata = NONE,
        offset = NONE, weights = NONE, cluster = NONE, robust = false,
        tieMethod = Survival.TieEfron, ridge = 0.0, featureNames = NONE,
        alpha = 0.05, maxIter = 80, tol = 1.0e~10
      }
      val coxPos = Survival.fitCoxPh {
        time = tCox, event = eCox, x = xCox, startTime = NONE, strata = NONE,
        offset = SOME offPos, weights = NONE, cluster = NONE, robust = false,
        tieMethod = Survival.TieEfron, ridge = 0.0, featureNames = NONE,
        alpha = 0.05, maxIter = 80, tol = 1.0e~10
      }
      val coxNeg = Survival.fitCoxPh {
        time = tCox, event = eCox, x = xCox, startTime = NONE, strata = NONE,
        offset = SOME offNeg, weights = NONE, cluster = NONE, robust = false,
        tieMethod = Survival.TieEfron, ridge = 0.0, featureNames = NONE,
        alpha = 0.05, maxIter = 80, tol = 1.0e~10
      }
      val bBase = Survival.coxParams coxBase
      val bPos = Survival.coxParams coxPos
      val bNeg = Survival.coxParams coxNeg

      (* 4. Cox PH rejects non-unit weights with TieExact & handles 0 comparable pairs *)
      val () =
        Expect.raises ("fitCoxPh rejects non-unit weights with TieExact",
          isStatsErr StatsError.InvalidConfig,
          fn () => Survival.fitCoxPh {
            time = tCox, event = eCox, x = xCox, startTime = NONE, strata = NONE,
            offset = NONE, weights = SOME (Tensor.fromRealVector ([12], RealVector.tabulate (12, fn i => if i = 0 then 2.0 else 1.0))),
            cluster = NONE, robust = false, tieMethod = Survival.TieExact, ridge = 0.0,
            featureNames = NONE, alpha = 0.05, maxIter = 50, tol = 1.0e~8
          })
      val coxZeroPairs = Survival.fitCoxPh {
        time = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]),
        event = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 0, 1]),
        x = Tensor.fromRealVector ([4, 1], RealVector.fromList [0.1, 0.2, 0.3, 0.4]),
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE,
        cluster = NONE, robust = false, tieMethod = Survival.TieEfron, ridge = 0.0,
        featureNames = NONE, alpha = 0.05, maxIter = 50, tol = 1.0e~8
      }

      (* 5. Weighted coxZph matches duplicated-row unweighted coxZph *)
      val tZ = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
      val eZ = [1, 1, 0, 1, 1, 1, 0, 1]
      val xZ = [0.2, 0.9, ~0.4, 1.3, ~0.7, 0.5, ~0.1, 1.1]
      val wZ = [2, 1, 2, 1, 2, 1, 2, 1]
      fun repRows ([], [], [], [], accT, accE, accX) = (List.rev accT, List.rev accE, List.rev accX)
        | repRows (t :: ts, e :: es, x :: xs, w :: ws, accT, accE, accX) =
            if w = 2 then repRows (ts, es, xs, ws, t :: t :: accT, e :: e :: accE, x :: x :: accX)
            else repRows (ts, es, xs, ws, t :: accT, e :: accE, x :: accX)
        | repRows _ = ([], [], [])
      val (tDup, eDup, xDup) = repRows (tZ, eZ, xZ, wZ, [], [], [])
      val coxWt = Survival.fitCoxPh {
        time = Tensor.fromRealVector ([8], RealVector.fromList tZ),
        event = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt eZ),
        x = Tensor.fromRealVector ([8, 1], RealVector.fromList xZ),
        startTime = NONE, strata = NONE, offset = NONE,
        weights = SOME (Tensor.fromRealVector ([8], RealVector.fromList (List.map Real.fromInt wZ))),
        cluster = NONE, robust = false, tieMethod = Survival.TieBreslow, ridge = 0.0,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~10
      }
      val coxDup = Survival.fitCoxPh {
        time = Tensor.fromRealVector ([12], RealVector.fromList tDup),
        event = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt eDup),
        x = Tensor.fromRealVector ([12, 1], RealVector.fromList xDup),
        startTime = NONE, strata = NONE, offset = NONE, weights = NONE,
        cluster = NONE, robust = false, tieMethod = Survival.TieBreslow, ridge = 0.0,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~10
      }
      val zphWt = Survival.coxZph {transform = Survival.ZphIdentity} coxWt
      val zphDup = Survival.coxZph {transform = Survival.ZphIdentity} coxDup

      (* 6. Fine-Gray shift invariance under +600 and -600 offsets with tied cause-1 events *)
      val eFg = Tensor.fromList TensorDtype.i64 ([12], List.map Int64.fromInt [
        1, 1, 1, 2, 1, 2, 1, 1, 0, 2, 0, 1
      ])
      val fgBase = Survival.fitFineGray {
        time = tCox, event = eFg, cause = 1, x = xCox, strata = NONE, offset = NONE,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~9
      }
      val fgPos = Survival.fitFineGray {
        time = tCox, event = eFg, cause = 1, x = xCox, strata = NONE, offset = SOME offPos,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~9
      }
      val fgNeg = Survival.fitFineGray {
        time = tCox, event = eFg, cause = 1, x = xCox, strata = NONE, offset = SOME offNeg,
        featureNames = NONE, alpha = 0.05, maxIter = 80, tol = 1.0e~9
      }

      (* 7. Generalized Gamma AFT with censored observations: exact censored score & beats Weibull/LogNormal *)
      val nGg = 30
      val xGg = Tensor.tabulate TensorDtype.f64 ([nGg, 2], fn [i, j] =>
        if j = 0 then 1.0 else Math.sin (0.7 * Real.fromInt i) | _ => 0.0)
      val tGg = Tensor.tabulate TensorDtype.f64 ([nGg], fn [i] =>
        let
          val x1 = Math.sin (0.7 * Real.fromInt i)
          val eps = 0.6 * Math.cos (1.3 * Real.fromInt i) - 0.35 * Real.fromInt (i mod 3)
        in Math.exp (1.2 + 0.5 * x1 + 0.7 * eps) end
      | _ => 1.0)
      val eGg = Tensor.tabulate TensorDtype.i64 ([nGg], fn [i] =>
        Int64.fromInt (if i mod 4 = 3 then 0 else 1) | _ => Int64.fromInt 1)
      val aftW = Survival.fitAft {
        dist = Survival.AftWeibull, time = tGg, event = eGg, x = xGg, offset = NONE,
        weights = NONE, featureNames = NONE, alpha = 0.05, maxIter = 120, tol = 1.0e~8
      }
      val aftLn = Survival.fitAft {
        dist = Survival.AftLogNormal, time = tGg, event = eGg, x = xGg, offset = NONE,
        weights = NONE, featureNames = NONE, alpha = 0.05, maxIter = 120, tol = 1.0e~8
      }
      val aftGg = Survival.fitAft {
        dist = Survival.AftGenGamma, time = tGg, event = eGg, x = xGg, offset = NONE,
        weights = NONE, featureNames = NONE, alpha = 0.05, maxIter = 150, tol = 1.0e~7
      }
      val sAftW = Survival.aftSummary aftW
      val sAftLn = Survival.aftSummary aftLn
      val sAftGg = Survival.aftSummary aftGg

      (* 8. Shared Gamma Frailty exact PPL Schur SE matches R survival::coxph oracle (beta~1.595, se~0.497, theta~2.50) *)
      val clEffs = Vector.fromList [0.25, 0.4, 0.8, 1.3, 2.2, 3.5]
      val tFr = Tensor.tabulate TensorDtype.f64 ([30], fn [i] =>
        let
          val c = i div 5
          val x1 = Math.sin (0.8 * Real.fromInt i + 0.3)
          val raw = 1.5 / (Vector.sub (clEffs, c) * Math.exp (0.6 * x1)) * (0.5 + 0.3 * Real.fromInt (i mod 4))
        in Real.fromInt (Real.round (raw * 1000.0)) / 1000.0 end
      | _ => 1.0)
      val eFr = Tensor.tabulate TensorDtype.i64 ([30], fn [i] =>
        Int64.fromInt (if i mod 5 = 4 then 0 else 1) | _ => Int64.fromInt 1)
      val xFr = Tensor.tabulate TensorDtype.f64 ([30, 1], fn [i, _] =>
        Math.sin (0.8 * Real.fromInt i + 0.3) | _ => 0.0)
      val clFr = Tensor.tabulate TensorDtype.i64 ([30], fn [i] =>
        Int64.fromInt (i div 5 + 1) | _ => Int64.fromInt 1)
      val frFit = Survival.fitGammaFrailty {
        time = tFr, event = eFr, x = xFr, cluster = clFr, startTime = NONE, strata = NONE,
        offset = NONE, tieMethod = Survival.TieEfron, featureNames = NONE, alpha = 0.05,
        maxIter = 100, tol = 1.0e~7
      }
      val frSum = Survival.frailtySummary frFit
      val frRow = Vector.sub (Survival.frailtyCoefTable frFit, 0)
    in
      check ("Extreme-weight KM and Nelson-Aalen produce finite valid CIs", kmCiOk andalso naCiOk);
      check ("RMST skips negative event times (exact RMST = 2.0 on [0, 4])",
        approx (1.0e~12, #rmst rmstNeg, 2.0) andalso Real.isFinite (#se rmstNeg));
      check ("Cox PH Efron is invariant under +600 and -600 constant offsets",
        #converged (Survival.coxSummary coxPos)
        andalso #converged (Survival.coxSummary coxNeg)
        andalso approx (1.0e~8, #logLik (Survival.coxSummary coxPos), #logLik (Survival.coxSummary coxBase))
        andalso approx (1.0e~8, #logLik (Survival.coxSummary coxNeg), #logLik (Survival.coxSummary coxBase))
        andalso approx (1.0e~8, Tensor.get (bPos, [0]), Tensor.get (bBase, [0]))
        andalso approx (1.0e~8, Tensor.get (bNeg, [1]), Tensor.get (bBase, [1])));
      check ("Cox PH handles zero comparable pairs gracefully with concordance = 0.5",
        approx (1.0e~12, #concordance (Survival.coxSummary coxZeroPairs), 0.5));
      check ("Weighted coxZph matches duplicated-row unweighted coxZph",
        approx (1.0e~6, #chisq (#global zphWt), #chisq (#global zphDup))
        andalso approx (1.0e~6, #rho (Vector.sub (#rows zphWt, 0)), #rho (Vector.sub (#rows zphDup, 0))));
      check ("Fine-Gray with ties is invariant under +600 and -600 constant offsets",
        #converged (Survival.fineGraySummary fgPos)
        andalso #converged (Survival.fineGraySummary fgNeg)
        andalso approx (1.0e~7, #logLik (Survival.fineGraySummary fgPos), #logLik (Survival.fineGraySummary fgBase))
        andalso approx (1.0e~7, #logLik (Survival.fineGraySummary fgNeg), #logLik (Survival.fineGraySummary fgBase))
        andalso approx (1.0e~7, Tensor.get (Survival.fineGrayParams fgPos, [0]), Tensor.get (Survival.fineGrayParams fgBase, [0]))
        andalso approx (1.0e~6, Tensor.get (Survival.fineGrayCovParams fgPos, [0, 0]), Tensor.get (Survival.fineGrayCovParams fgBase, [0, 0])));
      check ("AftGenGamma with censored obs achieves tiny scoreNorm and >= Weibull/LogNormal logLik",
        Real.isFinite (#logLik sAftGg)
        andalso #scoreNorm sAftGg < 1.0e~3
        andalso #logLik sAftGg >= Real.max (#logLik sAftW, #logLik sAftLn) - 1.0e~5);
      check ("fitGammaFrailty exact PPL Schur SE and estimates match R survival::coxph oracle",
        approx (5.0e~2, #estimate frRow, 1.5954)
        andalso approx (2.0e~2, #se frRow, 0.4972)
        andalso approx (0.15, #theta frSum, 2.5038)
        andalso #thetaSe frSum > 0.0)
    end

  fun testAuditRegressionsTimeSeries () =
    let
      (* 1. Common-sample AIC makes adfTest and zivotAndrews scale-invariant on non-degenerate series *)
      val yUrStoch = #y (StatsDataset.makeArimaSeries {
        n = 50, ar = Vector.fromList [0.4], ma = Vector.fromList [~0.2],
        d = 0, sigma = 0.6, mean = 1.0, seed = 0w77
      })
      val yUrScaled = Tensor.mul (Tensor.scalar TensorDtype.f64 1000.0, yUrStoch)
      val adf1 = TimeSeries.adfTest {maxLag = NONE, trend = TimeSeries.TrendConst} yUrStoch
      val adf2 = TimeSeries.adfTest {maxLag = NONE, trend = TimeSeries.TrendConst} yUrScaled
      val za1 = TimeSeries.zivotAndrews {trend = TimeSeries.TrendConst, trim = 0.2, maxLag = NONE} yUrStoch
      val za2 = TimeSeries.zivotAndrews {trend = TimeSeries.TrendConst, trim = 0.2, maxLag = NONE} yUrScaled

      (* 2. Phillips-Perron exact Z_tau formula using OLS sDf & KPSS tiny-scale tolerance *)
      val yUr = Tensor.tabulate TensorDtype.f64 ([40], fn [i] =>
        0.5 * Math.sin (0.7 * Real.fromInt i) + 0.3 * Math.cos (1.3 * Real.fromInt i)
        + 0.2 * Real.fromInt (i mod 5 - 2) | _ => 0.0)
      val ppRes = TimeSeries.phillipsPerron {trend = TimeSeries.TrendConstTrend, lags = SOME 3} yUr
      val yTiny = Tensor.mul (Tensor.scalar TensorDtype.f64 1.0e~10, yUr)
      val kpssBase = TimeSeries.kpssTest {trend = TimeSeries.TrendConst, lags = SOME 3} yUr
      val kpssTiny = TimeSeries.kpssTest {trend = TimeSeries.TrendConst, lags = SOME 3} yTiny

      (* 3. STL exact Cleveland dMax when sWindow > n/period matches R stats::stl to 1e-8,
            and zero-residual robust STL keeps unit weights *)
      val yStl = Tensor.tabulate TensorDtype.f64 ([24], fn [i] =>
        let val x = Real.fromInt (i + 1)
        in Math.sin (2.0 * Math.pi * x / 4.0) + 0.1 * x + 0.15 * Math.cos (0.9 * Real.fromInt i) end
      | _ => 0.0)
      val stlFit = TimeSeries.stl {
        period = 4, sWindow = SOME 13, tWindow = SOME 7, lWindow = SOME 5,
        sDegree = 1, tDegree = 1, lDegree = 1, inner = 2, outer = 0, robust = false
      } yStl
      val yStlPure = Tensor.tabulate TensorDtype.f64 ([24], fn [i] =>
        let val x = Real.fromInt (i + 1)
        in Math.sin (2.0 * Math.pi * x / 4.0) + 0.5 * x end
      | _ => 0.0)
      val stlRob = TimeSeries.stl {
        period = 4, sWindow = SOME 7, tWindow = SOME 7, lWindow = SOME 5,
        sDegree = 1, tDegree = 1, lDegree = 1, inner = 2, outer = 4, robust = true
      } yStlPure
      val allWeightsOne = List.all (fn w => approx (1.0e~12, w, 1.0)) (Tensor.toList (#weights stlRob))

      (* 4. Exact Kalman state & finite-sample covariance forecast for MA(2) and ARIMA(0,1,2) *)
      val eMa = Vector.tabulate (30, fn i =>
        Math.sin (1.7 * Real.fromInt i + 0.4) + 0.7 * Math.cos (2.9 * Real.fromInt i - 0.2))
      val yMa = Tensor.tabulate TensorDtype.f64 ([28], fn [t] =>
        1.5 + Vector.sub (eMa, t + 2) + 0.75 * Vector.sub (eMa, t + 1) - 0.35 * Vector.sub (eMa, t) | _ => 0.0)
      val maFit = TimeSeries.fitArima {order = {p = 0, d = 0, q = 2}, trend = true} yMa
      val maSum = TimeSeries.arimaSummary maFit
      val maFc = TimeSeries.forecastArima {horizon = 4, alpha = 0.05, exogFuture = NONE} maFit
      val maTbl = TimeSeries.arimaCoefTable maFit
      fun getArimaCoef nm =
        case Vector.find (fn r => #name r = nm) maTbl of SOME r => #estimate r | NONE => 0.0
      val maMu = getArimaCoef "intercept"
      val ma1 = getArimaCoef "ma.L1"
      val ma2 = getArimaCoef "ma.L2"
      (* Independent Kalman filter check on fitted MA(2) params *)
      val tMa = Tensor.fromRealVector ([3, 3], RealVector.fromList [0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
      val rMa = Tensor.fromRealVector ([3, 1], RealVector.fromList [1.0, ma1, ma2])
      val p1Ma = Tensor.fromRealVector ([3, 3], RealVector.fromList [
        1.0 + ma1 * ma1 + ma2 * ma2, ma1 + ma1 * ma2, ma2,
        ma1 + ma1 * ma2, ma1 * ma1 + ma2 * ma2, ma1 * ma2,
        ma2, ma1 * ma2, ma2 * ma2
      ])
      val kfMa = StateSpace.kalmanFilter {
        Z = StateSpace.TimeInvariant (Tensor.fromRealVector ([1, 3], RealVector.fromList [1.0, 0.0, 0.0])),
        T = StateSpace.TimeInvariant tMa,
        R = StateSpace.TimeInvariant rMa,
        Q = StateSpace.TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]),
        H = StateSpace.TimeInvariant (Tensor.zeros TensorDtype.f64 [1, 1]),
        d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [3], P1 = p1Ma, diffuse = false
      } (Tensor.reshape (Tensor.sub (yMa, Tensor.scalar TensorDtype.f64 maMu), [28, 1]))
      val exactH1Mean = maMu + Tensor.get (#forecastState kfMa, [0])
      val exactH1Se = Math.sqrt (#sigma2 maSum * Tensor.get (#forecastCov kfMa, [0, 0]))

      (* 5. ETS(M, A, A) uses Hyndman Table 2.3 mu*e updates for level and slope *)
      val seas4 = Vector.fromList [20.0, ~10.0, ~20.0, 10.0]
      val yEtsMaa = Tensor.tabulate TensorDtype.f64 ([32], fn [t] =>
        100.0 + 2.0 * Real.fromInt t + Vector.sub (seas4, t mod 4) | _ => 100.0)
      val etsMaa = TimeSeries.fitEts {
        error = SOME TimeSeries.EtsMul,
        trend = SOME TimeSeries.EtsTrendAdd,
        seasonal = SOME TimeSeries.EtsSeasAdd,
        period = 4, damped = SOME false
      } yEtsMaa
      val fcEtsMaa = TimeSeries.forecastEts {horizon = 4, alpha = 0.05} etsMaa
      val etsMaaSum = TimeSeries.etsSummary etsMaa

      (* 6. Blanchard-Quah LongRun SVAR logLik matches reduced-form VAR logLik *)
      val yVar = Tensor.tabulate TensorDtype.f64 ([50, 2], fn [t, c] =>
        let val x = Real.fromInt t
        in if c = 0 then Math.sin (0.4 * x) + 0.3 * Math.cos (0.9 * x)
           else 0.6 * Math.sin (0.4 * x + 0.5) + 0.4 * Math.cos (1.2 * x)
        end
      | _ => 0.0)
      val vFit = TimeSeries.fitVar {lags = SOME 2, maxLag = 4, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE} yVar
      val svLr = TimeSeries.fitSvar {kind = TimeSeries.LongRun, aMask = NONE, bMask = NONE} vFit

      (* 7. Decimal-scale GARCH returns (~1e-3) produce finite positive QML SEs,
            and APARCH persistence/forecast use exact kappa = E[(|Z| - gamma*Z)^delta] *)
      val gDs = StatsDataset.makeGarchSeries {
        n = 150, omega = 0.05, alpha = Vector.fromList [0.10], beta = Vector.fromList [0.80],
        mu = 0.0, seed = 0w29
      }
      val yDec = Tensor.mul (Tensor.scalar TensorDtype.f64 1.0e~3, #y gDs)
      val gDec = TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovNormal, p = 1, q = 1,
        meanOrder = 0, includeMean = true
      } yDec
      val qmlDec = TimeSeries.garchQmlCoefTable gDec
      val qmlDecOk = Vector.all (fn r => Real.isFinite (#se r) andalso #se r > 0.0) qmlDec

      val apFit = TimeSeries.fitGarch {
        model = TimeSeries.Aparch, dist = TimeSeries.InnovNormal, p = 1, q = 1,
        meanOrder = 0, includeMean = true
      } (#y gDs)
      val apSum = TimeSeries.garchSummary apFit
      val apTbl = TimeSeries.garchCoefTable apFit
      fun getAp nm =
        case Vector.find (fn r => #name r = nm) apTbl of SOME r => #estimate r | NONE => 0.0
      val apOm = getAp "omega"
      val apAl = getAp "alpha1"
      val apGa = getAp "gamma1"
      val apBe = getAp "beta1"
      val apDel = getAp "delta"
      val apKappa =
        0.5 * (Math.pow (1.0 - apGa, apDel) + Math.pow (1.0 + apGa, apDel))
        * Math.exp (0.5 * apDel * Math.ln 2.0 + Special.lgamma (0.5 * (apDel + 1.0)) - 0.5 * Math.ln Math.pi)
      val apFc = TimeSeries.forecastGarch {horizon = 3} apFit
      val h1Ap = Tensor.get (#variance apFc, [0])
      val h2Ap = Tensor.get (#variance apFc, [1])
      val h2ApExpected = Math.pow (apOm + (apAl * apKappa + apBe) * Math.pow (h1Ap, 0.5 * apDel), 2.0 / apDel)

      (* 8. DCC-GARCH(1, 2) forecast uses both Q_{n-1} and Q_{n-2} cleanly *)
      val yDcc = Tensor.tabulate TensorDtype.f64 ([80, 2], fn [t, c] =>
        let
          val x = Real.fromInt t
          val s = 0.5 + 0.4 * Math.sin (0.15 * x)
        in
          if c = 0 then s * (Math.sin (1.3 * x) + 0.4 * Math.cos (2.1 * x))
          else s * (0.6 * Math.sin (1.3 * x) + 0.7 * Math.cos (1.9 * x + 0.3))
        end
      | _ => 0.0)
      val dcc12 = TimeSeries.fitDccGarch {
        univariateModel = TimeSeries.Garch, dist = TimeSeries.InnovNormal,
        p = 1, q = 1, dccA = 1, dccB = 2
      } yDcc
      val dccFc12 = TimeSeries.forecastDccGarch {horizon = 4} dcc12
      val dccCorrOk =
        Tensor.shape (#correlations dccFc12) = [4, 2, 2]
        andalso List.all (fn v => Real.isFinite v andalso Real.abs v <= 1.0) (Tensor.toList (#correlations dccFc12))
    in
      check ("adfTest & zivotAndrews common-sample AIC are strictly scale-invariant",
        #usedLag adf1 = #usedLag adf2
        andalso approx (1.0e~9, #stat adf1, #stat adf2)
        andalso #usedLag za1 = #usedLag za2
        andalso #breakIdx za1 = #breakIdx za2
        andalso approx (1.0e~9, #stat za1, #stat za2));
      check ("phillipsPerron uses OLS sDf (exact Z_tau) and kpssTest handles 1e-10 scale",
        approx (1.0e~6, #stat ppRes, ~3.152381065414)
        andalso approx (1.0e~9, #stat kpssTiny, #stat kpssBase));
      check ("STL matches R stats::stl exact Cleveland dMax when sWindow > n/period & resets zero-resid weights",
        approx (1.0e~8, Tensor.get (#seasonal stlFit, [0]), 0.9994379674)
        andalso approx (1.0e~8, Tensor.get (#seasonal stlFit, [1]), 0.0126998487)
        andalso approx (1.0e~8, Tensor.get (#trend stlFit, [0]), 0.2414633770)
        andalso allWeightsOne);
      check ("forecastArima matches exact Kalman state mean and finite-sample covariance SE",
        approx (1.0e~10, Tensor.get (#mean maFc, [0]), exactH1Mean)
        andalso approx (1.0e~10, Tensor.get (#se maFc, [0]), exactH1Se)
        andalso Tensor.get (#se maFc, [0]) > Math.sqrt (#sigma2 maSum) + 1.0e~4);
      check ("ETS(M, A, A) recovers noiseless linear-trend additive-seasonal signal accurately",
        #sigma2 etsMaaSum < 1.0e~4
        andalso approx (0.5, Tensor.get (#mean fcEtsMaa, [0]), 184.0)
        andalso List.all (fn s => Real.isFinite s andalso s >= 0.0) (Tensor.toList (#se fcEtsMaa)));
      check ("LongRun Blanchard-Quah SVAR logLik matches reduced-form VAR logLik exactly",
        approx (1.0e~8, #logLik (TimeSeries.svarMats svLr), #logLik (TimeSeries.varSummary vFit)));
      check ("Decimal-scale GARCH has finite positive QML SEs & APARCH uses exact kappa",
        qmlDecOk
        andalso #persistence apSum < 1.0
        andalso approx (1.0e~10, #persistence apSum, apAl * apKappa + apBe)
        andalso approx (1.0e~10, h2Ap, h2ApExpected));
      check ("DCC-GARCH(1, 2) multi-step forecast produces valid finite correlation matrices",
        dccCorrOk)
    end

  val tests =
    Test.describe "stats/survival_tsa"
      [Test.it "survival-nonparam-and-cox" testSurvivalNonParamAndCox,
       Test.it "survival-finegray-aft-frailty" testFineGrayAftAndFrailty,
       Test.it "state-space-kalman-rts-dk-structural-ms" testStateSpace,
       Test.it "time-series-diag-arima-var-garch" testTimeSeriesDiagnosticsAndModels,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-regressions-state-space" testAuditRegressionsStateSpace,
       Test.it "audit-regressions-survival" testAuditRegressionsSurvival,
       Test.it "audit-regressions-time-series" testAuditRegressionsTimeSeries]
end

structure StatsSurvivalTsaTestsMain =
  Main (struct val name = "stats/survival_tsa" val tests = StatsSurvivalTsaTests.tests end)
val () = StatsSurvivalTsaTestsMain.main ()
