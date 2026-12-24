(* libraries: test/unit collections random tensor math/float math/stats autograd stats *)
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

  val tests =
    Test.describe "stats/survival_tsa"
      [Test.it "survival-nonparam-and-cox" testSurvivalNonParamAndCox,
       Test.it "survival-finegray-aft-frailty" testFineGrayAftAndFrailty,
       Test.it "state-space-kalman-rts-dk-structural-ms" testStateSpace,
       Test.it "time-series-diag-arima-var-garch" testTimeSeriesDiagnosticsAndModels,
       Test.it "gate2-regressions" testGate2Regressions]
end

structure StatsSurvivalTsaTestsMain =
  Main (struct val name = "stats/survival_tsa" val tests = StatsSurvivalTsaTests.tests end)
val () = StatsSurvivalTsaTestsMain.main ()
