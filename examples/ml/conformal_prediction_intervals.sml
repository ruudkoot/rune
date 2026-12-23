(* Standalone Rune-only example: Distribution-free Conformal Prediction:
   CqrConformalRegressor over quantile HistGbdtRegressor models and
   SplitConformalClassifier (APS) over LogisticRegression, verifying finite-sample
   ~90% coverage on held-out test splits. *)
structure ConformalPredictionIntervalsExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("conformal_prediction_intervals failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun makeHeteroscedasticData (n : int, seed : Word64.word) : Tensor.f64 * Tensor.f64 =
    let
      fun gen (i, g, xAcc, yAcc) =
        if i >= n then
          (Tensor.fromList TensorDtype.f64 ([n, 3], List.rev xAcc),
           Tensor.fromList TensorDtype.f64 ([n], List.rev yAcc))
        else
          let
            val (u0, g1) = Random.real g
            val (u1, g2) = Random.real g1
            val (u2, g3) = Random.real g2
            val (n1, g4) = Random.real g3
            val (n2, g5) = Random.real g4
            val x0 = 4.0 * u0 - 2.0
            val x1 = 4.0 * u1 - 2.0
            val x2 = 4.0 * u2 - 2.0
            val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, n1)))
                    * Math.cos (6.283185307179586 * n2)
            val noiseScale = 0.25 + 0.75 * Real.abs x0
            val y = 2.0 * x0 - 1.2 * x1 + 0.5 * x2 * x2 + noiseScale * z
          in
            gen (i + 1, g5, x2 :: x1 :: x0 :: xAcc, y :: yAcc)
          end
    in
      gen (0, Random.fromSeed seed, [], [])
    end

  fun sliceRows (x : Tensor.f64, startIdx : int, stopIdx : int) : Tensor.f64 =
    Tensor.slice (x, [Tensor.Range {start = SOME startIdx, stop = SOME stopIdx, step = NONE}, Tensor.All])

  fun slice1d (y : Tensor.f64, startIdx : int, stopIdx : int) : Tensor.f64 =
    Tensor.slice (y, [Tensor.Range {start = SOME startIdx, stop = SOME stopIdx, step = NONE}])

  fun slice1dI64 (y : Tensor.i64, startIdx : int, stopIdx : int) : Tensor.i64 =
    Tensor.slice (y, [Tensor.Range {start = SOME startIdx, stop = SOME stopIdx, step = NONE}])

  fun main () : unit =
    let
      (* 1. CQR Conformal Regression with Quantile HistGbdtRegressor *)
      val (xReg, yReg) = makeHeteroscedasticData (450, 0w77)
      val xTrR = sliceRows (xReg, 0, 200)
      val yTrR = slice1d (yReg, 0, 200)
      val xCalR = sliceRows (xReg, 200, 300)
      val yCalR = slice1d (yReg, 200, 300)
      val xTeR = sliceRows (xReg, 300, 450)
      val yTeR = slice1d (yReg, 300, 450)

      val dCfg = MlGbdt.defaultConfig
      val qCfg : MlGbdt.config = {
        nEstimators = 40,
        learningRate = 0.1,
        maxDepth = 3,
        growth = MlGbdt.DepthWise,
        splitMethod = MlGbdt.Hist {maxBins = 64},
        minChildWeight = #minChildWeight dCfg,
        minSamplesLeaf = 3,
        regLambda = 1.0,
        regAlpha = 0.0,
        minSplitGain = 0.0,
        subsample = 1.0,
        colsampleByTree = 1.0,
        colsampleByLevel = 1.0,
        categoricalFeatures = [],
        monotonicConstraints = NONE,
        interactionConstraints = NONE,
        earlyStoppingRounds = NONE,
        valFraction = #valFraction dCfg,
        seed = 0w42
      }
      val lowSpec = MlGbdt.asRegressor {config = qCfg, loss = MlGbdt.Quantile 0.05}
      val highSpec = MlGbdt.asRegressor {config = qCfg, loss = MlGbdt.Quantile 0.95}
      val lowFit = (#fit lowSpec) (xTrR, yTrR, NONE)
      val highFit = (#fit highSpec) (xTrR, yTrR, NONE)

      val cqr = MlCalibrate.fitCqrRegressor {
        lowerEstimator = lowFit,
        upperEstimator = highFit,
        alpha = 0.10
      } (xCalR, yCalR)

      val {pred = cqrPred, lower = cqrLo, upper = cqrHi} = MlCalibrate.predictIntervalCqr cqr xTeR
      val nTestR = Tensor.dim (xTeR, 0)
      val (covered, widthSum) =
        let
          fun lp (i, covCnt, wSum) =
            if i >= nTestR then (covCnt, wSum)
            else
              let
                val yt = Tensor.get (yTeR, [i])
                val lo = Tensor.get (cqrLo, [i])
                val hi = Tensor.get (cqrHi, [i])
                val _ = Tensor.get (cqrPred, [i])
                val () = need (lo <= hi + 1.0e~12, "CQR lower > upper at index " ^ Int.toString i)
                val hit = if yt >= lo andalso yt <= hi then 1 else 0
              in
                lp (i + 1, covCnt + hit, wSum + (hi - lo))
              end
        in
          lp (0, 0, 0.0)
        end
      val cqrCov = Real.fromInt covered / Real.fromInt nTestR
      val avgWidth = widthSum / Real.fromInt nTestR
      val () = need (cqrCov >= 0.80 andalso cqrCov <= 0.99,
                     "CQR empirical coverage outside [0.80, 0.99]: " ^ fmt3 cqrCov)
      val () = need (avgWidth > 0.0 andalso Real.isFinite avgWidth, "CQR interval width invalid")

      (* 2. Split Conformal Classification (APS) *)
      val {x = xCls, y = yCls} = MlDataset.makeClassification {
        nSamples = 360,
        nFeatures = 6,
        nInformative = 4,
        nRedundant = 1,
        nClasses = 3,
        classSep = 1.2,
        flipY = 0.05,
        seed = 0w91
      }
      val xTrC = sliceRows (xCls, 0, 160)
      val yTrC = slice1dI64 (yCls, 0, 160)
      val xCalC = sliceRows (xCls, 160, 260)
      val yCalC = slice1dI64 (yCls, 160, 260)
      val xTeC = sliceRows (xCls, 260, 360)
      val yTeC = slice1dI64 (yCls, 260, 360)

      val logSpec = MlLinear.asLogistic MlLinear.defaultLogisticConfig
      val logFit = (#fit logSpec) (xTrC, yTrC, NONE)
      val confClf = MlCalibrate.fitConformalClassifier {
        estimator = logFit,
        score = MlCalibrate.Aps {randomized = true, seed = 0w55},
        alpha = 0.10
      } (xCalC, yCalC)

      val sets = MlCalibrate.predictSetConformal confClf xTeC
      val () = need (Tensor.shape sets = [100, 3], "expected [100, 3] conformal prediction sets")
      val {coverage = clsCov, avgSetSize, qHat} = MlCalibrate.conformalClassifierCoverage confClf (xTeC, yTeC)
      val () = need (clsCov >= 0.82 andalso clsCov <= 1.0,
                     "APS conformal coverage too low: " ^ fmt3 clsCov)
      val () = need (avgSetSize > 0.5 andalso avgSetSize <= 3.0 andalso Real.isFinite qHat,
                     "APS average set size invalid: " ^ fmt3 avgSetSize)

      val () = print "=== Conformal Prediction (CQR & Split APS) ===\n"
      val () = print ("  CQR Regression (target=0.90): coverage=" ^ fmt3 cqrCov
        ^ ", avgWidth=" ^ fmt3 avgWidth ^ "\n")
      val () = print ("  APS Classification (target=0.90): coverage=" ^ fmt3 clsCov
        ^ ", avgSetSize=" ^ fmt3 avgSetSize ^ ", qHat=" ^ fmt3 qHat ^ "\n")
      val () = print "conformal_prediction_intervals OK!\n"
    in
      ()
    end

  val () = main ()
end
