(* Standalone Rune-only example: Time-Series Changepoints, VARMA Modeling,
   Unscented Kalman Tracking & Circulant-Embedding fBm (NAG G13 / G05):
     - Piecewise-stationary 3-regime series with simultaneous mean & variance
       shifts -> Killick-Fearnhead-Eckley exact O(n) PELT segmentation
       (Changepoint.pelt) cross-verified against exact O(n^2) Optimal
       Partitioning (Changepoint.optimalPartitioning)
     - Bivariate VARMA(1, 1) path simulation (StatsSim.simulateVarma), exact
       state-space Gaussian MLE fitting (TimeSeries.fitVarma), and multi-step
       forecasting (TimeSeries.forecastVarma)
     - Nonlinear damped pendulum tracking via Unscented Kalman Filter
       (StateSpace.ukfFilter) with noisy sine/cosine sensor observations,
       verifying substantial tracking RMSE reduction over raw observations
     - Exact Davies-Harte circulant-embedding fractional Brownian motion
       simulation (StatsSim.simulateFbm) for persistent (H=0.75) and
       anti-persistent (H=0.30) Hurst regimes, verifying Hurst scaling law and
       increment autocorrelation signs
     - Optional --out DIR (or --out=DIR) writes report.md and results.json. *)
structure TimeSeriesChangepointsExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("time_series_changepoints failed: " ^ msg)

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun fmtSci (prec : int) (x : real) : string =
    let
      val s = Real.fmt (StringCvt.SCI (SOME prec)) x
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  fun drawNormalEng (eng : RandomEngine.state) : real * RandomEngine.state =
    let
      val (u1, eng1) = RandomEngine.realOpen eng
      val (u2, eng2) = RandomEngine.real eng1
      val z = Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
    in
      (z, eng2)
    end

  fun drawNormalsEng (n : int, eng : RandomEngine.state) : RealVector.vector * RandomEngine.state =
    let
      fun go (0, acc, st) = (RealVector.fromList (List.rev acc), st)
        | go (k, acc, st) =
            let val (z, st') = drawNormalEng st
            in go (k - 1, z :: acc, st') end
    in
      go (n, [], eng)
    end

  fun intVecToList (v : int vector) : int list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun fmtIntList (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  (* Estimate Hurst exponent H via OLS slope of log(E[(B(t+lag*dt)-B(t))^2]) vs log(lag*dt) *)
  fun analyzeFbmPaths (paths : Tensor.f64, nPaths : int, nSteps : int, horizon : real) : {
    maxInitAbs : real,
    terminalVar : real,
    estHurst : real,
    lag1Corr : real
  } =
    let
      val dt = horizon / Real.fromInt nSteps
      val maxInitAbs =
        let
          fun go (p, acc) =
            if p >= nPaths then acc
            else go (p + 1, Real.max (acc, Real.abs (Tensor.get (paths, [p, 0]))))
        in go (0, 0.0) end

      val terminalVar =
        let
          fun sumTerm (p, s1, s2) =
            if p >= nPaths then
              let val m = s1 / Real.fromInt nPaths
              in s2 / Real.fromInt nPaths - m * m end
            else
              let val x = Tensor.get (paths, [p, nSteps])
              in sumTerm (p + 1, s1 + x, s2 + x * x) end
        in sumTerm (0, 0.0, 0.0) end

      fun meanSqIncrement (lag : int) : real =
        let
          val mPts = nSteps - lag
          val totalCount = Real.fromInt (nPaths * mPts)
          fun lpP (p, acc) =
            if p >= nPaths then acc / totalCount
            else
              let
                fun lpT (t, a2) =
                  if t >= mPts then a2
                  else
                    let val d = Tensor.get (paths, [p, t + lag]) - Tensor.get (paths, [p, t])
                    in lpT (t + 1, a2 + d * d) end
              in lpP (p + 1, lpT (0, acc)) end
        in lpP (0, 0.0) end

      val lags = [1, 2, 4, 8, 16]
      val pairs = List.map (fn l =>
        (Math.ln (Real.fromInt l * dt), Math.ln (Real.max (1.0e~18, meanSqIncrement l)))) lags
      val kLags = Real.fromInt (List.length pairs)
      val meanX = List.foldl (fn ((x, _), a) => x + a) 0.0 pairs / kLags
      val meanY = List.foldl (fn ((_, y), a) => y + a) 0.0 pairs / kLags
      val num = List.foldl (fn ((x, y), a) => (x - meanX) * (y - meanY) + a) 0.0 pairs
      val den = List.foldl (fn ((x, _), a) => (x - meanX) * (x - meanX) + a) 0.0 pairs
      val estHurst = 0.5 * (num / den)

      (* Lag-1 increment autocorrelation: exact value is 0.5 * (2^(2H) - 2) *)
      val lag1Corr =
        let
          fun lpP (p, sxy, sx2, sy2) =
            if p >= nPaths then sxy / Math.sqrt (Real.max (1.0e~18, sx2 * sy2))
            else
              let
                fun lpT (t, cxy, cx2, cy2) =
                  if t >= nSteps - 1 then (cxy, cx2, cy2)
                  else
                    let
                      val d1 = Tensor.get (paths, [p, t + 1]) - Tensor.get (paths, [p, t])
                      val d2 = Tensor.get (paths, [p, t + 2]) - Tensor.get (paths, [p, t + 1])
                    in lpT (t + 1, cxy + d1 * d2, cx2 + d1 * d1, cy2 + d2 * d2) end
                val (cxy, cx2, cy2) = lpT (0, sxy, sx2, sy2)
              in lpP (p + 1, cxy, cx2, cy2) end
        in lpP (0, 0.0, 0.0, 0.0) end
    in
      {maxInitAbs = maxInitAbs, terminalVar = terminalVar,
       estHurst = estHurst, lag1Corr = lag1Corr}
    end

  (* ---- I/O & CLI helpers ---- *)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val eng0 = RandomEngine.init (RandomEngine.Pcg64, 0w20261230)

      (* ================================================================== *)
      (* 1. Piecewise-Stationary Series -> PELT & Optimal Partitioning      *)
      (* ================================================================== *)
      val segLen = 80
      val nCpSeries = 3 * segLen
      val (zCp, eng1) = drawNormalsEng (nCpSeries, eng0)
      val cpSeries = RealVector.tabulate (nCpSeries, fn i =>
        let val z = RealVector.sub (zCp, i) in
          if i < segLen then 0.0 + 0.25 * z
          else if i < 2 * segLen then 2.6 + 0.90 * z
          else 0.4 + 0.20 * z
        end)

      val peltSpec = {
        limits = StatsLimits.default,
        cost = Changepoint.NormalMeanVar,
        penalty = Changepoint.Bic,
        minSegLen = 10
      }
      val peltRes = Changepoint.pelt peltSpec cpSeries
      val opRes = Changepoint.optimalPartitioning peltSpec cpSeries

      val peltCps = intVecToList (#changepoints peltRes)
      val opCps = intVecToList (#changepoints opRes)
      val peltVsOpCostErr = Real.abs (#totalCost peltRes - #totalCost opRes)

      val () = need (peltCps = opCps andalso peltVsOpCostErr < 1.0e~10,
                     "PELT disagreed with exact Optimal Partitioning")
      val () = need (#nChangepoints peltRes = 2,
                     "expected 2 changepoints, got " ^ fmtIntList peltCps)
      val (cp1, cp2) =
        case peltCps of
          [a, b] => (a, b)
        | _ => raise Fail ("expected 2 changepoints, got " ^ fmtIntList peltCps)
      val () = need (Int.abs (cp1 - segLen) <= 1 andalso Int.abs (cp2 - 2 * segLen) <= 1,
                     "recovered changepoints drifted from true [80, 160]: " ^ fmtIntList peltCps)

      (* ================================================================== *)
      (* 2. Bivariate VARMA(1, 1) Simulation, MLE Fitting & Forecasting     *)
      (* ================================================================== *)
      val trueAr = Tensor.fromRealVector ([1, 2, 2], rv [0.65, 0.15, ~0.10, 0.55])
      val trueMa = Tensor.fromRealVector ([1, 2, 2], rv [0.30, ~0.10, 0.12, 0.25])
      val trueCov = Tensor.fromRealVector ([2, 2], rv [0.20, 0.08, 0.08, 0.16])
      val simVarma = StatsSim.simulateVarma {
        limits = StatsLimits.default,
        n = 96,
        burnIn = 24,
        mu = rv [0.5, ~0.3],
        ar = SOME trueAr,
        ma = SOME trueMa,
        cov = trueCov,
        engine = eng1
      }
      val eng2 = #engine simVarma
      val varmaFit = TimeSeries.fitVarma {
        limits = StatsLimits.default,
        p = 1,
        q = 1,
        maxIter = 15
      } (#y simVarma)
      val varmaFc = TimeSeries.forecastVarma {horizon = 5} varmaFit

      (* Verify residual variance < raw signal variance and forecast MSE grows *)
      fun colVariance (mat : Tensor.f64, col : int) : real =
        let
          val nr =
            case Tensor.shape mat of
              [r, _] => r
            | _ => raise Fail "expected 2D matrix"
          val nf = Real.fromInt nr
          fun lp (i, s1, s2) =
            if i >= nr then
              let val m = s1 / nf in s2 / nf - m * m end
            else
              let val v = Tensor.get (mat, [i, col])
              in lp (i + 1, s1 + v, s2 + v * v) end
        in lp (0, 0.0, 0.0) end

      val rawVar0 = colVariance (#y simVarma, 0)
      val resVar0 = colVariance (#residuals varmaFit, 0)
      val fcVarH1 = Tensor.get (#cov varmaFc, [0, 0, 0])
      val fcVarH5 = Tensor.get (#cov varmaFc, [4, 0, 0])

      val () = need (Real.isFinite (#logLik varmaFit) andalso Real.isFinite (#aic varmaFit),
                     "VARMA fit produced non-finite logLik/AIC")
      val () = need (resVar0 < 0.70 * rawVar0,
                     "VARMA residuals did not explain signal variance")
      val () = need (fcVarH1 > 0.0 andalso fcVarH5 >= fcVarH1 - 1.0e~10,
                     "VARMA forecast variance did not remain positive / non-decreasing")

      (* ================================================================== *)
      (* 3. Unscented Kalman Filter Nonlinear Pendulum State Tracking       *)
      (* ================================================================== *)
      val dtUkf = 0.12
      val nUkf = 100
      val qProc = 0.002
      val sigmaObs = 0.22
      val hObsVar = sigmaObs * sigmaObs

      fun pendulumStep (x : RealVector.vector, _ : int) : RealVector.vector =
        let
          val th = RealVector.sub (x, 0)
          val om = RealVector.sub (x, 1)
        in
          rv [th + dtUkf * om, om + dtUkf * (~1.2 * Math.sin th - 0.12 * om)]
        end

      fun sensorObs (x : RealVector.vector, _ : int) : RealVector.vector =
        let val th = RealVector.sub (x, 0)
        in rv [Math.sin th, Math.cos th] end

      val (trueStates, obsList, eng3) =
        let
          fun sim (t, xCur, stAcc, obsAcc, rng) =
            if t >= nUkf then (Vector.fromList (List.rev stAcc), List.rev obsAcc, rng)
            else
              let
                val (z1, r1) = drawNormalEng rng
                val (z2, r2) = drawNormalEng r1
                val (e1, r3) = drawNormalEng r2
                val (e2, r4) = drawNormalEng r3
                val xNextBase = pendulumStep (xCur, t)
                val xNext = rv [
                  RealVector.sub (xNextBase, 0) + Math.sqrt qProc * z1,
                  RealVector.sub (xNextBase, 1) + Math.sqrt qProc * z2
                ]
                val yBase = sensorObs (xNext, t)
                val yObs = [
                  RealVector.sub (yBase, 0) + sigmaObs * e1,
                  RealVector.sub (yBase, 1) + sigmaObs * e2
                ]
              in
                sim (t + 1, xNext, xNext :: stAcc, yObs :: obsAcc, r4)
              end
        in
          sim (0, rv [1.1, 0.0], [], [], eng2)
        end

      val yUkfTensor = Tensor.fromRealVector ([nUkf, 2], rv (List.concat obsList))
      val ukfRes = StateSpace.ukfFilter {
        transFn = pendulumStep,
        obsFn = sensorObs,
        Q = Tensor.fromRealVector ([2, 2], rv [qProc, 0.0, 0.0, qProc]),
        H = Tensor.fromRealVector ([2, 2], rv [hObsVar, 0.0, 0.0, hObsVar]),
        a1 = Tensor.fromRealVector ([2], rv [1.0, 0.0]),
        P1 = Tensor.fromRealVector ([2, 2], rv [0.25, 0.0, 0.0, 0.25]),
        alpha = 0.2,
        beta = 2.0,
        kappa = 0.0
      } yUkfTensor

      val (ukfThetaRmse, rawThetaRmse, minDetP) =
        let
          fun go (t, sUkf, sRaw, minD) =
            if t >= nUkf then
              (Math.sqrt (sUkf / Real.fromInt nUkf),
               Math.sqrt (sRaw / Real.fromInt nUkf),
               minD)
            else
              let
                val thTrue = RealVector.sub (Vector.sub (trueStates, t), 0)
                val thHat = Tensor.get (#filteredStates ukfRes, [t, 0])
                val ySin = Tensor.get (yUkfTensor, [t, 0])
                val yCos = Tensor.get (yUkfTensor, [t, 1])
                val thRaw = Math.atan2 (ySin, yCos)
                val p00 = Tensor.get (#filteredCov ukfRes, [t, 0, 0])
                val p01 = Tensor.get (#filteredCov ukfRes, [t, 0, 1])
                val p11 = Tensor.get (#filteredCov ukfRes, [t, 1, 1])
                val det = p00 * p11 - p01 * p01
                val eU = thHat - thTrue
                val eR = thRaw - thTrue
              in
                go (t + 1, sUkf + eU * eU, sRaw + eR * eR, Real.min (minD, det))
              end
        in go (0, 0.0, 0.0, 1.0e30) end

      val () = need (Real.isFinite (#logLik ukfRes) andalso minDetP > 0.0,
                     "UKF produced non-finite likelihood or non-PD covariance")
      val () = need (ukfThetaRmse < 0.65 * rawThetaRmse andalso ukfThetaRmse < 0.14,
                     "UKF tracking RMSE did not significantly improve over raw sensor: ukf="
                     ^ fmtReal 4 ukfThetaRmse ^ " vs raw=" ^ fmtReal 4 rawThetaRmse)

      (* ================================================================== *)
      (* 4. Circulant-Embedding Fractional Brownian Motion (H=0.75 & 0.30)  *)
      (* ================================================================== *)
      val fbmN = 128
      val fbmPaths = 64
      val (fbmHighPaths, eng4) = StatsSim.simulateFbm {
        limits = StatsLimits.default,
        n = fbmN,
        hurst = 0.75,
        horizon = 1.0,
        nPaths = fbmPaths,
        engine = eng3
      }
      val (fbmLowPaths, _) = StatsSim.simulateFbm {
        limits = StatsLimits.default,
        n = fbmN,
        hurst = 0.30,
        horizon = 1.0,
        nPaths = fbmPaths,
        engine = eng4
      }
      val highStats = analyzeFbmPaths (fbmHighPaths, fbmPaths, fbmN, 1.0)
      val lowStats = analyzeFbmPaths (fbmLowPaths, fbmPaths, fbmN, 1.0)

      val () = need (#maxInitAbs highStats < 1.0e~12 andalso #maxInitAbs lowStats < 1.0e~12,
                     "fBm paths must start at 0")
      val () = need (#terminalVar highStats > 0.60 andalso #terminalVar highStats < 1.50
                     andalso #terminalVar lowStats > 0.60 andalso #terminalVar lowStats < 1.50,
                     "fBm terminal variance Var(B_H(1)) out of expected range around 1.0")
      val () = need (Real.abs (#estHurst highStats - 0.75) < 0.06
                     andalso Real.abs (#estHurst lowStats - 0.30) < 0.06,
                     "fBm empirical Hurst exponent scaling check failed")
      val () = need (#lag1Corr highStats > 0.25 andalso #lag1Corr lowStats < ~0.10,
                     "fBm increment persistence/anti-persistence sign check failed")

      (* ================================================================== *)
      (* 5. JSON & Markdown Report Export                                   *)
      (* ================================================================== *)
      val segJson = Json.Array (List.tabulate (Vector.length (#segments peltRes), fn i =>
        let val s = Vector.sub (#segments peltRes, i) in
          Json.Object [
            ("startIdx", Json.int (#startIdx s)),
            ("endIdx", Json.int (#endIdx s)),
            ("length", Json.int (#length s)),
            ("mean", jsonReal (#mean s)),
            ("variance", jsonReal (#variance s))
          ]
        end))

      val reportJson = Json.Object [
        ("example", Json.String "time_series_changepoints"),
        ("pelt", Json.Object [
          ("seriesLength", Json.int nCpSeries),
          ("trueChangepoints", Json.Array [Json.int segLen, Json.int (2 * segLen)]),
          ("detectedChangepoints", Json.Array (List.map Json.int peltCps)),
          ("exactOpMatch", Json.Bool (peltCps = opCps)),
          ("peltVsOpCostDiff", jsonReal peltVsOpCostErr),
          ("totalCost", jsonReal (#totalCost peltRes)),
          ("segments", segJson)
        ]),
        ("varma", Json.Object [
          ("order", Json.Array [Json.int 1, Json.int 1]),
          ("logLik", jsonReal (#logLik varmaFit)),
          ("aic", jsonReal (#aic varmaFit)),
          ("bic", jsonReal (#bic varmaFit)),
          ("converged", Json.Bool (#converged varmaFit)),
          ("rawVarCol0", jsonReal rawVar0),
          ("residVarCol0", jsonReal resVar0),
          ("forecastVarH1", jsonReal fcVarH1),
          ("forecastVarH5", jsonReal fcVarH5)
        ]),
        ("ukf", Json.Object [
          ("steps", Json.int nUkf),
          ("rawSensorAngleRmse", jsonReal rawThetaRmse),
          ("ukfFilteredAngleRmse", jsonReal ukfThetaRmse),
          ("rmseReductionRatio", jsonReal (ukfThetaRmse / rawThetaRmse)),
          ("logLik", jsonReal (#logLik ukfRes)),
          ("minCovDeterminant", jsonReal minDetP)
        ]),
        ("fbm", Json.Object [
          ("nSteps", Json.int fbmN),
          ("nPaths", Json.int fbmPaths),
          ("persistentH075", Json.Object [
            ("trueHurst", jsonReal 0.75),
            ("estimatedHurst", jsonReal (#estHurst highStats)),
            ("terminalVar", jsonReal (#terminalVar highStats)),
            ("lag1IncrementCorr", jsonReal (#lag1Corr highStats))
          ]),
          ("antipersistentH030", Json.Object [
            ("trueHurst", jsonReal 0.30),
            ("estimatedHurst", jsonReal (#estHurst lowStats)),
            ("terminalVar", jsonReal (#terminalVar lowStats)),
            ("lag1IncrementCorr", jsonReal (#lag1Corr lowStats))
          ])
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Time-Series Changepoints, VARMA, UKF Tracking & Circulant-Embedding fBm\n\n",
        "## 1. Exact PELT Changepoint Segmentation (`Changepoint.pelt`)\n",
        "- True regime shifts: `[80, 160]` (mean+variance jumps); detected: `", fmtIntList peltCps, "`\n",
        "- Exact DP (`optimalPartitioning`) match: true (cost diff = ", fmtSci 2 peltVsOpCostErr, ")\n\n",
        "## 2. Bivariate VARMA(1, 1) Modeling (`TimeSeries.fitVarma`)\n",
        "- LogLik = ", fmtReal 3 (#logLik varmaFit), ", AIC = ", fmtReal 3 (#aic varmaFit),
        ", BIC = ", fmtReal 3 (#bic varmaFit), "\n",
        "- Signal variance -> residual variance (col 0): ", fmtReal 4 rawVar0,
        " -> ", fmtReal 4 resVar0, "\n",
        "- Forecast MSE growth (col 0): h=1 ", fmtReal 4 fcVarH1,
        " -> h=5 ", fmtReal 4 fcVarH5, "\n\n",
        "## 3. Unscented Kalman Filter Nonlinear Pendulum Tracking (`StateSpace.ukfFilter`)\n",
        "- Raw noisy sensor angle RMSE = ", fmtReal 5 rawThetaRmse, " rad\n",
        "- UKF filtered angle RMSE = ", fmtReal 5 ukfThetaRmse,
        " rad (", fmtReal 2 (rawThetaRmse / ukfThetaRmse), "x noise reduction)\n\n",
        "## 4. Circulant-Embedding Fractional Brownian Motion (`StatsSim.simulateFbm`)\n",
        "- H=0.75 (persistent): estH=", fmtReal 4 (#estHurst highStats),
        ", Var(B(1))=", fmtReal 4 (#terminalVar highStats),
        ", lag-1 incr corr=", fmtReal 4 (#lag1Corr highStats), "\n",
        "- H=0.30 (anti-persistent): estH=", fmtReal 4 (#estHurst lowStats),
        ", Var(B(1))=", fmtReal 4 (#terminalVar lowStats),
        ", lag-1 incr corr=", fmtReal 4 (#lag1Corr lowStats), "\n"
      ]

      val (jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pJson)
            val s2 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size jsonText andalso s2 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2)
          end)
    in
      print "=== Time-Series Changepoints, VARMA, UKF & Circulant-Embedding fBm ===\n";
      print ("  PELT (NormalMV): detected=" ^ fmtIntList peltCps
             ^ " (true=[80, 160]) opMatch=true costDiff=" ^ fmtSci 2 peltVsOpCostErr ^ "\n");
      print ("  VARMA(1,1):      logLik=" ^ fmtReal 2 (#logLik varmaFit)
             ^ " var0=" ^ fmtReal 4 rawVar0 ^ "->" ^ fmtReal 4 resVar0
             ^ " fcVar(h1->h5)=" ^ fmtReal 4 fcVarH1 ^ "->" ^ fmtReal 4 fcVarH5 ^ "\n");
      print ("  UKF Pendulum:    rawRMSE=" ^ fmtReal 4 rawThetaRmse
             ^ " ukfRMSE=" ^ fmtReal 4 ukfThetaRmse
             ^ " (" ^ fmtReal 2 (rawThetaRmse / ukfThetaRmse) ^ "x gain)\n");
      print ("  fBm Circulant:   H=0.75->est " ^ fmtReal 3 (#estHurst highStats)
             ^ " (rho1=" ^ fmtReal 3 (#lag1Corr highStats) ^ ");"
             ^ " H=0.30->est " ^ fmtReal 3 (#estHurst lowStats)
             ^ " (rho1=" ^ fmtReal 3 (#lag1Corr lowStats) ^ ")\n");
      print ("  Artifacts:       results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  Saved:           " ^ dir ^ " (results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: time_series_changepoints [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = TimeSeriesChangepointsExample.main ()
