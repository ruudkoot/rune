(* libraries: test/unit collections random tensor math/float stats/core ml *)
(* Unit tests for MlCalibrate (exact O(n) PAVA isotonic regression, Lin-Lin-Weng
   Platt scaling, temperature scaling, CalibratedClassifierCV, TunedThresholdClassifier,
   and distribution-free Split & CQR Conformal Prediction). *)
structure MlCalibrateTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun f64Vec (xs : real list) : Tensor.f64 =
    Tensor.fromList TensorDtype.f64 ([List.length xs], xs)

  fun i64Vec (xs : int list) : Tensor.i64 =
    Tensor.fromList TensorDtype.i64 ([List.length xs], List.map Int64.fromInt xs)

  (* ---- 1. Isotonic Regression: Exact PAVA KKT, Ties, Weights, Bounds & Round-Trip ---- *)

  fun testIsotonicPavaKkt () =
    let
      (* Unsorted with ties, weights, and zero-weight entry *)
      val x = f64Vec [3.0, 1.0, 2.0, 1.0, 4.0, 5.0, 2.5, 6.0]
      val y = f64Vec [1.0, 5.0, 2.0, 3.0, 2.5, 6.0, 99.0, 5.5]
      val w = f64Vec [2.0, 1.0, 1.5, 3.0, 1.0, 2.0, 0.0, 1.5]
      val cfg = {increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "clip"}
      val model = MlCalibrate.fitIsotonic cfg {x = x, y = y, sampleWeight = SOME w}
      val z = MlCalibrate.predictIsotonic model x

      (* Verify monotonicity wrt sorted x *)
      val n = Tensor.size x
      val pairs = Array.tabulate (n, fn i =>
        (Tensor.get (x, [i]), Tensor.get (y, [i]), Tensor.get (w, [i]), Tensor.get (z, [i])))
      val () = ArraySort.sort (fn ((x1, _, _, _), (x2, _, _, _)) => Real.compare (x1, x2)) pairs

      val monotoneOk =
        let
          fun lp i =
            if i >= n then true
            else
              let
                val (xp, _, _, zp) = Array.sub (pairs, i - 1)
                val (xc, _, _, zc) = Array.sub (pairs, i)
              in
                if Real.== (xp, xc) then
                  Real.abs (zp - zc) <= 1.0e~12 andalso lp (i + 1)
                else
                  zp <= zc + 1.0e~12 andalso lp (i + 1)
              end
        in
          lp 1
        end

      (* Exact KKT projection condition: sum_i w_i (z_i - y_i) z_i = 0 *)
      val kktEq =
        let
          fun lp (i, acc) =
            if i >= n then acc
            else
              let val (_, yi, wi, zi) = Array.sub (pairs, i)
              in lp (i + 1, acc + wi * (zi - yi) * zi) end
        in
          lp (0, 0.0)
        end

      (* Prefix dual feasibility: for every cut k, sum_{i <= k} w_i (y_i - z_i) >= 0 *)
      val kktDualOk =
        let
          fun lp (i, prefixSum) =
            if i >= n then true
            else
              let
                val (xi, yi, wi, zi) = Array.sub (pairs, i)
                val ps' = prefixSum + wi * (yi - zi)
                val atTieEnd =
                  i + 1 >= n orelse not (Real.== (#1 (Array.sub (pairs, i + 1)), xi))
              in
                (if atTieEnd then ps' >= ~1.0e~12 else true) andalso lp (i + 1, ps')
              end
        in
          lp (0, 0.0)
        end

      (* Decreasing mode + clamping + interpolation + outOfBounds *)
      val xDec = f64Vec [0.0, 1.0, 2.0, 3.0]
      val yDec = f64Vec [3.0, 4.0, 2.0, 1.0]
      val mDec = MlCalibrate.fitIsotonic {
        increasing = false, yMin = SOME 1.2, yMax = SOME 3.2, outOfBounds = "clip"
      } {x = xDec, y = yDec, sampleWeight = NONE}
      val pDec = MlCalibrate.predictIsotonic mDec (f64Vec [~1.0, 0.5, 1.5, 2.5, 5.0])
      (* Blocks: [0..1] avg = 3.5 -> clamped to 3.2; [2] = 2.0; [3] = 1.0 -> clamped to 1.2 *)
      val pDecOk =
        approx (1.0e~12, Tensor.get (pDec, [0]), 3.2)
        andalso approx (1.0e~12, Tensor.get (pDec, [1]), 3.2)
        andalso approx (1.0e~12, Tensor.get (pDec, [2]), 2.6)
        andalso approx (1.0e~12, Tensor.get (pDec, [3]), 1.6)
        andalso approx (1.0e~12, Tensor.get (pDec, [4]), 1.2)

      (* outOfBounds = "nan" and "raise" *)
      val mNan = MlCalibrate.fitIsotonic {
        increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "nan"
      } {x = f64Vec [1.0, 2.0, 3.0], y = f64Vec [1.0, 2.0, 3.0], sampleWeight = NONE}
      val pNan = MlCalibrate.predictIsotonic mNan (f64Vec [0.5, 2.0, 3.5])

      val mRaise = MlCalibrate.fitIsotonic {
        increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "raise"
      } {x = f64Vec [1.0, 2.0, 3.0], y = f64Vec [1.0, 2.0, 3.0], sampleWeight = NONE}

      (* Spec round-trip *)
      val spec = MlCalibrate.isotonicThresholds model
      val modelRt = MlCalibrate.fromIsotonicSpec spec
      val zRt = MlCalibrate.predictIsotonic modelRt x
    in
      check ("PAVA satisfies monotonicity and ties", monotoneOk);
      check ("PAVA satisfies exact KKT optimality sum w(z-y)z = 0", approx (1.0e~11, kktEq, 0.0));
      check ("PAVA satisfies prefix dual KKT condition", kktDualOk);
      check ("decreasing isotonic with yMin/yMax clamping and linear interp", pDecOk);
      check ("outOfBounds = nan produces NaN outside range",
        Real.isNan (Tensor.get (pNan, [0]))
        andalso approx (1.0e~12, Tensor.get (pNan, [1]), 2.0)
        andalso Real.isNan (Tensor.get (pNan, [2])));
      Expect.raises ("outOfBounds = raise fails on out-of-range x",
        isMlErr MlError.InvalidInput,
        fn () => MlCalibrate.predictIsotonic mRaise (f64Vec [0.5]));
      check ("fromIsotonicSpec round-trips predictions identically",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (z, zRt))
    end

  (* ---- 2. Platt Scaling & Temperature Scaling ECE / NLL Reduction ---- *)

  fun testPlattAndTemperatureScaling () =
    let
      (* Platt scaling: unscaled/miscalibrated decision scores f *)
      val n = 120
      val scoresList = List.tabulate (n, fn i =>
        let
          val t = (Real.fromInt i / Real.fromInt (n - 1)) * 6.0 - 3.0
        in
          4.0 * t + 1.5
        end)
      val yList = List.tabulate (n, fn i =>
        let
          val t = (Real.fromInt i / Real.fromInt (n - 1)) * 6.0 - 3.0
          val pTrue = 1.0 / (1.0 + Math.exp (~t))
          val (u, _) = Random.real (Random.fromSeed (Word64.fromInt (i + 100)))
        in
          if u < pTrue then 1 else 0
        end)
      val scores = f64Vec scoresList
      val yBin = i64Vec yList

      val rawProba = f64Vec (List.map (fn s =>
        if s >= 0.0 then 1.0 / (1.0 + Math.exp (~s))
        else let val e = Math.exp s in e / (1.0 + e) end) scoresList)
      val rawNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yBin, yProba = rawProba}
      val rawEce = MlMetrics.expectedCalibrationError {nBins = 10, yTrue = yBin, yProb = rawProba}

      val platt = MlCalibrate.fitPlatt {scores = scores, y = yBin}
      val calProba = MlCalibrate.predictPlatt platt scores
      val calNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yBin, yProba = calProba}
      val calEce = MlMetrics.expectedCalibrationError {nBins = 10, yTrue = yBin, yProb = calProba}

      (* Check Lin-Lin-Weng regularized KKT optimality: g1 ~ 0 and g2 ~ 0 *)
      val {a, b, classes = pCls} = MlCalibrate.plattParams platt
      val nPos = List.foldl (fn (v, acc) => acc + v) 0 yList
      val nNeg = n - nPos
      val hiT = Real.fromInt (nPos + 1) / Real.fromInt (nPos + 2)
      val loT = 1.0 / Real.fromInt (nNeg + 2)
      val (g1, g2) =
        let
          fun lp (i, s1, s2) =
            if i >= n then (s1, s2)
            else
              let
                val fi = Tensor.get (scores, [i])
                val pi = Tensor.get (calProba, [i])
                val ti = if Int64.toInt (Tensor.get (yBin, [i])) = 1 then hiT else loT
                val d = ti - pi
              in
                lp (i + 1, s1 + fi * d, s2 + d)
              end
        in
          lp (0, 0.0, 0.0)
        end

      val plattRt = MlCalibrate.fromPlattSpec {a = a, b = b, classes = pCls}
      val calProbaRt = MlCalibrate.predictPlatt plattRt scores

      (* Temperature scaling: 3-class overconfident logits (scaled up by 5.0) *)
      val m = 150
      val g0 = Random.fromSeed 0w777
      val (logitRows, yMulti) =
        let
          fun gen (i, g, lAcc, yAcc) =
            if i >= m then (List.concat (List.rev lAcc), List.rev yAcc)
            else
              let
                val c = i mod 3
                val (z0, g1) = Random.real g
                val (z1, g2) = Random.real g1
                val (z2, g3) = Random.real g2
                val base0 = (z0 - 0.5) * 1.2 + (if c = 0 then 1.5 else 0.0)
                val base1 = (z1 - 0.5) * 1.2 + (if c = 1 then 1.5 else 0.0)
                val base2 = (z2 - 0.5) * 1.2 + (if c = 2 then 1.5 else 0.0)
                (* Overconfident logits *)
                val row = [5.0 * base0, 5.0 * base1, 5.0 * base2]
                val (u, g4) = Random.real g3
                (* Flip 15% labels to ensure finite optimal T > 1 *)
                val yLbl = if u < 0.15 then (c + 1) mod 3 else c
              in
                gen (i + 1, g4, row :: lAcc, yLbl :: yAcc)
              end
        in
          gen (0, g0, [], [])
        end
      val logits = Tensor.fromList TensorDtype.f64 ([m, 3], logitRows)
      val yMultiT = i64Vec yMulti
      val rawMultiProba = Tensor.softmax {axis = 1} logits
      val rawMultiNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yMultiT, yProba = rawMultiProba}

      val tempModel = MlCalibrate.fitTemperature {logits = logits, y = yMultiT}
      val {temperature, classes = tCls} = MlCalibrate.temperatureParam tempModel
      val calMultiProba = MlCalibrate.predictTemperature tempModel logits
      val calMultiNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yMultiT, yProba = calMultiProba}
      val rowSums = Tensor.sum {axes = SOME [1], keepdims = false} calMultiProba

      val tempRt = MlCalibrate.fromTemperatureSpec {temperature = temperature, classes = tCls}
      val calMultiRt = MlCalibrate.predictTemperature tempRt logits
    in
      check ("Platt reduces NLL and ECE significantly",
        calNll < rawNll - 0.05 andalso calEce < rawEce - 0.05);
      check ("Platt satisfies Lin-Lin-Weng smoothed-target optimality",
        Real.abs g1 < 1.0e~4 andalso Real.abs g2 < 1.0e~4);
      check ("fromPlattSpec round-trip matches",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (calProba, calProbaRt));
      check ("Temperature scaling finds T > 1.5 and reduces NLL",
        temperature > 1.5 andalso calMultiNll < rawMultiNll - 0.1);
      check ("Temperature scaling probabilities sum to 1 and round-trip",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (rowSums, Tensor.ones TensorDtype.f64 [m])
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (calMultiProba, calMultiRt))
    end

  (* ---- 3. CalibratedClassifierCV & TunedThresholdClassifier ---- *)

  fun testCalibratedClassifierAndTunedThreshold () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val sp = MlSelect.trainTestSplit {
        nSamples = 150, testSize = 0.3, stratify = SOME y, shuffle = true, seed = 0w42
      }
      val xTr = MlMatrix.takeRows (x, #train sp)
      val yTr = MlMatrix.takeLabels (y, #train sp)
      val xTe = MlMatrix.takeRows (x, #test sp)
      val yTe = MlMatrix.takeLabels (y, #test sp)

      val baseSpec = MlLinear.asGaussianNb {varSmoothing = 1.0e~9}
      val baseFitted = #fit baseSpec (xTr, yTr, NONE)
      val baseProba = (valOf (#predictProba baseFitted)) xTe
      val baseNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yTe, yProba = baseProba}

      val calSig = MlCalibrate.fitCalibratedClassifier {
        estimator = baseSpec, method = "sigmoid", cv = 3, seed = 0w11
      } (xTr, yTr)
      val pSig = MlCalibrate.predictProbaCalibratedClassifier calSig xTe
      val predSig = MlCalibrate.predictCalibratedClassifier calSig xTe
      val accSig = MlMetrics.accuracy {yTrue = yTe, yPred = predSig, sampleWeight = NONE}
      val nllSig = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yTe, yProba = pSig}

      val calIso = MlCalibrate.fitCalibratedClassifier {
        estimator = MlSvm.asLinearSvc MlSvm.defaultLinearConfig,
        method = "isotonic", cv = 3, seed = 0w19
      } (xTr, yTr)
      val pIso = MlCalibrate.predictProbaCalibratedClassifier calIso xTe
      val predIso = MlCalibrate.predictCalibratedClassifier calIso xTe
      val accIso = MlMetrics.accuracy {yTrue = yTe, yPred = predIso, sampleWeight = NONE}
      val nllIso = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yTe, yProba = pIso}

      (* Pipe composition with crossValScoreClass *)
      val pipeCal = MlCalibrate.asCalibratedClassifier {
        estimator = baseSpec, method = "sigmoid", cv = 3, seed = 0w7
      }
      val cvFolds = MlSelect.stratifiedKFold {y = y, nSplits = 3, shuffle = true, seed = 0w5}
      val cvScores = MlSelect.crossValScoreClass {
        estimator = pipeCal, x = x, y = y, sampleWeight = NONE,
        cv = cvFolds, scorer = MlMetrics.accuracyScorer
      }

      (* Overconfident GaussianNB on correlated/redundant features: calibration reduces logLoss *)
      val corr = MlDataset.makeClassification {
        nSamples = 300, nFeatures = 10, nInformative = 2, nRedundant = 8,
        nClasses = 2, classSep = 1.0, flipY = 0.05, seed = 0w88
      }
      val spCorr = MlSelect.trainTestSplit {
        nSamples = 300, testSize = 0.35, stratify = SOME (#y corr), shuffle = true, seed = 0w88
      }
      val xCTr = MlMatrix.takeRows (#x corr, #train spCorr)
      val yCTr = MlMatrix.takeLabels (#y corr, #train spCorr)
      val xCTe = MlMatrix.takeRows (#x corr, #test spCorr)
      val yCTe = MlMatrix.takeLabels (#y corr, #test spCorr)
      val nbFitted = #fit baseSpec (xCTr, yCTr, NONE)
      val nbProba = (valOf (#predictProba nbFitted)) xCTe
      val nbNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yCTe, yProba = nbProba}
      val nbCalSig = MlCalibrate.fitCalibratedClassifier {
        estimator = baseSpec, method = "sigmoid", cv = 4, seed = 0w88
      } (xCTr, yCTr)
      val nbCalProba = MlCalibrate.predictProbaCalibratedClassifier nbCalSig xCTe
      val nbCalNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yCTe, yProba = nbCalProba}

      (* TunedThresholdClassifier on imbalanced binary classification *)
      val imbFull = MlDataset.makeClassification {
        nSamples = 400, nFeatures = 4, nInformative = 3, nRedundant = 0,
        nClasses = 2, classSep = 1.2, flipY = 0.05, seed = 0w123
      }
      val imbIdx =
        let
          val nTot = 400
          val yFull = #y imbFull
          fun pick (i, c0, c1, acc) =
            if i >= nTot then List.rev acc
            else
              let val cls = Int64.toInt (Tensor.get (yFull, [i]))
              in
                if cls = 0 andalso c0 < 170 then pick (i + 1, c0 + 1, c1, Int64.fromInt i :: acc)
                else if cls = 1 andalso c1 < 30 then pick (i + 1, c0, c1 + 1, Int64.fromInt i :: acc)
                else pick (i + 1, c0, c1, acc)
              end
          val picked = pick (0, 0, 0, [])
        in
          Tensor.fromList TensorDtype.i64 ([List.length picked], picked)
        end
      val imb = {
        x = MlMatrix.takeRows (#x imbFull, imbIdx),
        y = MlMatrix.takeLabels (#y imbFull, imbIdx)
      }
      val nImb = Tensor.size (#y imb)
      val spImb = MlSelect.trainTestSplit {
        nSamples = nImb, testSize = 0.3, stratify = SOME (#y imb), shuffle = true, seed = 0w123
      }
      val xImbTr = MlMatrix.takeRows (#x imb, #train spImb)
      val yImbTr = MlMatrix.takeLabels (#y imb, #train spImb)
      val xImbTe = MlMatrix.takeRows (#x imb, #test spImb)
      val yImbTe = MlMatrix.takeLabels (#y imb, #test spImb)

      val logSpec = MlLinear.asLogistic MlLinear.defaultLogisticConfig
      val logFitted = #fit logSpec (xImbTr, yImbTr, NONE)
      val defaultPred = #predict logFitted xImbTe
      val defaultBalAcc = MlMetrics.balancedAccuracy {
        yTrue = yImbTe, yPred = defaultPred, sampleWeight = NONE
      }

      val tuned = MlCalibrate.fitTunedThreshold {
        estimator = logSpec,
        scorer = MlMetrics.balancedAccuracyScorer,
        cv = 4,
        nThresholds = 51,
        seed = 0w99
      } (xImbTr, yImbTr)
      val tunedInfo = MlCalibrate.tunedThresholdInfo tuned
      val tunedPred = MlCalibrate.predictTunedThreshold tuned xImbTe
      val tunedBalAcc = MlMetrics.balancedAccuracy {
        yTrue = yImbTe, yPred = tunedPred, sampleWeight = NONE
      }
      val pipeTuned = MlCalibrate.asTunedThreshold {
        estimator = logSpec, scorer = MlMetrics.f1MacroScorer,
        cv = 3, nThresholds = 21, seed = 0w55
      }
      val fittedPipeTuned = #fit pipeTuned (xImbTr, yImbTr, NONE)
    in
      check ("CalibratedClassifierCV sigmoid improves accuracy on Iris and reduces overconfident NLL",
        accSig > 0.90 andalso nllSig < 0.35 andalso nbCalNll < nbNll
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (Tensor.sum {axes = SOME [1], keepdims = false} pSig,
           Tensor.ones TensorDtype.f64 [Tensor.size yTe]));
      check ("CalibratedClassifierCV isotonic on LinearSVC (decisionFunction only) works",
        accIso > 0.85 andalso nllIso < 0.8
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (Tensor.sum {axes = SOME [1], keepdims = false} pIso,
           Tensor.ones TensorDtype.f64 [Tensor.size yTe]));
      check ("asCalibratedClassifier works in crossValScoreClass",
        Tensor.shape cvScores = [3] andalso Tensor.get (cvScores, [0]) > 0.85);
      check ("TunedThresholdClassifier shifts threshold < 0.5 and improves balanced accuracy",
        #threshold tunedInfo < 0.5
        andalso #bestScore tunedInfo > 0.70
        andalso tunedBalAcc >= defaultBalAcc
        andalso Tensor.size (#predict fittedPipeTuned xImbTe) = Tensor.size yImbTe)
    end

  (* ---- 4. Split Conformal Classifier (LAC, APS, RAPS) Finite-Sample Coverage ---- *)

  fun testConformalClassifier () =
    let
      val data = MlDataset.makeClassification {
        nSamples = 450, nFeatures = 6, nInformative = 5, nRedundant = 0,
        nClasses = 3, classSep = 1.4, flipY = 0.02, seed = 0w314
      }
      val x = #x data
      val y = #y data
      val xTr = Tensor.slice (x, [Tensor.Range {start = SOME 0, stop = SOME 150, step = NONE}, Tensor.All])
      val yTr = Tensor.slice (y, [Tensor.Range {start = SOME 0, stop = SOME 150, step = NONE}])
      val xCal = Tensor.slice (x, [Tensor.Range {start = SOME 150, stop = SOME 300, step = NONE}, Tensor.All])
      val yCal = Tensor.slice (y, [Tensor.Range {start = SOME 150, stop = SOME 300, step = NONE}])
      val xTe = Tensor.slice (x, [Tensor.Range {start = SOME 300, stop = SOME 450, step = NONE}, Tensor.All])
      val yTe = Tensor.slice (y, [Tensor.Range {start = SOME 300, stop = SOME 450, step = NONE}])

      val fitted = #fit (MlLinear.asLogistic MlLinear.defaultLogisticConfig) (xTr, yTr, NONE)

      val alpha = 0.10
      val confLac = MlCalibrate.fitConformalClassifier {
        estimator = fitted, score = MlCalibrate.Lac, alpha = alpha
      } (xCal, yCal)
      val covLac = MlCalibrate.conformalClassifierCoverage confLac (xTe, yTe)
      val maskLac = MlCalibrate.predictSetConformal confLac xTe

      val confApsDet = MlCalibrate.fitConformalClassifier {
        estimator = fitted,
        score = MlCalibrate.Aps {randomized = false, seed = 0w1},
        alpha = alpha
      } (xCal, yCal)
      val covApsDet = MlCalibrate.conformalClassifierCoverage confApsDet (xTe, yTe)

      val confApsRand1 = MlCalibrate.fitConformalClassifier {
        estimator = fitted,
        score = MlCalibrate.Aps {randomized = true, seed = 0w42},
        alpha = alpha
      } (xCal, yCal)
      val confApsRand2 = MlCalibrate.fitConformalClassifier {
        estimator = fitted,
        score = MlCalibrate.Aps {randomized = true, seed = 0w42},
        alpha = alpha
      } (xCal, yCal)
      val covApsRand = MlCalibrate.conformalClassifierCoverage confApsRand1 (xTe, yTe)
      val maskRand1 = MlCalibrate.predictSetConformal confApsRand1 xTe
      val maskRand2 = MlCalibrate.predictSetConformal confApsRand2 xTe

      val confRaps = MlCalibrate.fitConformalClassifier {
        estimator = fitted,
        score = MlCalibrate.Raps {kReg = 1, lamReg = 0.15, randomized = false, seed = 0w9},
        alpha = alpha
      } (xCal, yCal)
      val covRaps = MlCalibrate.conformalClassifierCoverage confRaps (xTe, yTe)

      (* Finite-sample small-m edge case: m = 5, alpha = 0.1 -> ceil(6*0.9)=6 > 5 -> qHat = +inf -> full sets *)
      val xTiny = Tensor.slice (xCal, [Tensor.Range {start = SOME 0, stop = SOME 5, step = NONE}, Tensor.All])
      val yTiny = Tensor.slice (yCal, [Tensor.Range {start = SOME 0, stop = SOME 5, step = NONE}])
      val confTiny = MlCalibrate.fitConformalClassifier {
        estimator = fitted, score = MlCalibrate.Lac, alpha = 0.10
      } (xTiny, yTiny)
      val covTiny = MlCalibrate.conformalClassifierCoverage confTiny (xTe, yTe)
    in
      check ("LAC conformal sets have shape [150, 3] and >= 0.84 coverage",
        Tensor.shape maskLac = [150, 3]
        andalso #coverage covLac >= 0.84
        andalso #avgSetSize covLac >= 0.9);
      check ("APS deterministic achieves >= 0.85 coverage",
        #coverage covApsDet >= 0.85 andalso #avgSetSize covApsDet >= 1.0);
      check ("APS randomized is deterministic for fixed seed and achieves valid coverage",
        #coverage covApsRand >= 0.83
        andalso Tensor.toList maskRand1 = Tensor.toList maskRand2);
      check ("RAPS achieves valid coverage with bounded set sizes",
        #coverage covRaps >= 0.84 andalso #avgSetSize covRaps <= #avgSetSize covApsDet + 0.25);
      check ("tiny calibration set triggers qHat = +Inf and 100% full-set coverage",
        not (Real.isFinite (#qHat covTiny))
        andalso approx (1.0e~12, #coverage covTiny, 1.0)
        andalso approx (1.0e~12, #avgSetSize covTiny, 3.0))
    end

  (* ---- 5. Split Conformal Regressor & CQR Conformal Regressor ---- *)

  fun testConformalRegressorAndCqr () =
    let
      (* Heteroscedastic regression: y = 2*x0 + (0.2 + 1.2 * |x0|) * noise *)
      val nTot = 450
      val g0 = Random.fromSeed 0w2026
      val (xRows, yList) =
        let
          fun lp (i, g, xAcc, yAcc) =
            if i >= nTot then (List.rev xAcc, List.rev yAcc)
            else
              let
                val (u1, g1) = Random.real g
                val (u2, g2) = Random.real g1
                val (u3, g3) = Random.real g2
                val x0 = u1 * 4.0 - 2.0
                val x1 = u2 * 2.0 - 1.0
                (* Approximate zero-mean noise in [-1, 1] *)
                val eps = (u3 - 0.5) * 2.0
                val yVal = 2.0 * x0 + 0.5 * x1 + (0.2 + 1.2 * Real.abs x0) * eps
              in
                lp (i + 1, g3, x1 :: x0 :: xAcc, yVal :: yAcc)
              end
        in
          lp (0, g0, [], [])
        end
      val x = Tensor.fromList TensorDtype.f64 ([nTot, 2], xRows)
      val y = f64Vec yList

      val xTr = Tensor.slice (x, [Tensor.Range {start = SOME 0, stop = SOME 150, step = NONE}, Tensor.All])
      val yTr = Tensor.slice (y, [Tensor.Range {start = SOME 0, stop = SOME 150, step = NONE}])
      val xCal = Tensor.slice (x, [Tensor.Range {start = SOME 150, stop = SOME 300, step = NONE}, Tensor.All])
      val yCal = Tensor.slice (y, [Tensor.Range {start = SOME 150, stop = SOME 300, step = NONE}])
      val xTe = Tensor.slice (x, [Tensor.Range {start = SOME 300, stop = SOME 450, step = NONE}, Tensor.All])
      val yTe = Tensor.slice (y, [Tensor.Range {start = SOME 300, stop = SOME 450, step = NONE}])

      fun empiricalCov (lo : Tensor.f64, hi : Tensor.f64, yTrue : Tensor.f64) : real =
        let
          val m = Tensor.size yTrue
          fun lp (i, hits) =
            if i >= m then Real.fromInt hits / Real.fromInt m
            else
              let
                val yi = Tensor.get (yTrue, [i])
                val li = Tensor.get (lo, [i])
                val ui = Tensor.get (hi, [i])
              in
                lp (i + 1, hits + (if yi >= li andalso yi <= ui then 1 else 0))
              end
        in
          lp (0, 0)
        end

      val alpha = 0.10

      (* SplitConformalRegressor *)
      val regFitted = #fit (MlLinear.asLinearRegression {fitIntercept = true}) (xTr, yTr, NONE)
      val splitReg = MlCalibrate.fitConformalRegressor {
        estimator = regFitted, alpha = alpha
      } (xCal, yCal)
      val ivSplit = MlCalibrate.predictIntervalConformal splitReg xTe
      val covSplit = empiricalCov (#lower ivSplit, #upper ivSplit, yTe)
      val splitOrdered =
        let
          val m = Tensor.size yTe
          fun lp i =
            if i >= m then true
            else
              Tensor.get (#lower ivSplit, [i]) <= Tensor.get (#pred ivSplit, [i])
              andalso Tensor.get (#pred ivSplit, [i]) <= Tensor.get (#upper ivSplit, [i])
              andalso lp (i + 1)
        in
          lp 0
        end

      (* CqrConformalRegressor using quantile GBDT at 0.05 and 0.95 *)
      val baseCfg = MlGbdt.defaultConfig
      val gbdtCfg = {
        nEstimators = 30,
        learningRate = 0.1,
        maxDepth = 3,
        growth = #growth baseCfg,
        splitMethod = #splitMethod baseCfg,
        minChildWeight = #minChildWeight baseCfg,
        minSamplesLeaf = 5,
        regLambda = #regLambda baseCfg,
        regAlpha = #regAlpha baseCfg,
        minSplitGain = #minSplitGain baseCfg,
        subsample = #subsample baseCfg,
        colsampleByTree = #colsampleByTree baseCfg,
        colsampleByLevel = #colsampleByLevel baseCfg,
        categoricalFeatures = [],
        monotonicConstraints = NONE,
        interactionConstraints = NONE,
        earlyStoppingRounds = NONE,
        valFraction = 0.1,
        seed = 0w42
      }
      val loFitted = #fit (MlGbdt.asRegressor {config = gbdtCfg, loss = MlGbdt.Quantile 0.05}) (xTr, yTr, NONE)
      val hiFitted = #fit (MlGbdt.asRegressor {config = gbdtCfg, loss = MlGbdt.Quantile 0.95}) (xTr, yTr, NONE)
      val cqrReg = MlCalibrate.fitCqrRegressor {
        lowerEstimator = loFitted, upperEstimator = hiFitted, alpha = alpha
      } (xCal, yCal)
      val ivCqr = MlCalibrate.predictIntervalCqr cqrReg xTe
      val covCqr = empiricalCov (#lower ivCqr, #upper ivCqr, yTe)
      val cqrWidths =
        let
          val m = Tensor.size yTe
          fun lp (i, innerSum, innerCnt, outerSum, outerCnt) =
            if i >= m then
              (innerSum / Real.fromInt innerCnt, outerSum / Real.fromInt outerCnt)
            else
              let
                val x0 = Real.abs (Tensor.get (xTe, [i, 0]))
                val w = Tensor.get (#upper ivCqr, [i]) - Tensor.get (#lower ivCqr, [i])
              in
                if x0 < 0.6 then lp (i + 1, innerSum + w, innerCnt + 1, outerSum, outerCnt)
                else if x0 > 1.3 then lp (i + 1, innerSum, innerCnt, outerSum + w, outerCnt + 1)
                else lp (i + 1, innerSum, innerCnt, outerSum, outerCnt)
              end
        in
          lp (0, 0.0, 0, 0.0, 0)
        end
    in
      check ("SplitConformalRegressor produces ordered intervals and ~90% coverage",
        splitOrdered andalso covSplit >= 0.83);
      check ("CqrConformalRegressor produces adaptive heteroscedastic intervals and ~90% coverage",
        covCqr >= 0.83 andalso #2 cqrWidths > #1 cqrWidths)
    end

  (* ---- 6. Validation & Error Checks ---- *)

  fun testValidationErrors () =
    let
      val x1d = f64Vec [1.0, 2.0, 3.0]
      val y1d = f64Vec [1.0, 2.0, 3.0]
      val ySingle = i64Vec [0, 0, 0]
      val yMulti = i64Vec [0, 1, 2]
      val x2d = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val dummyNoProba : MlPipe.fitted_classifier = {
        name = "DummyNoProba",
        classes = i64Vec [0, 1],
        predict = fn x => Tensor.zeros TensorDtype.i64 [Tensor.dim (x, 0)],
        predictProba = NONE,
        decisionFunction = NONE
      }
    in
      Expect.raises ("fitIsotonic rejects invalid outOfBounds",
        isMlErr MlError.InvalidConfig,
        fn () => MlCalibrate.fitIsotonic {
          increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "bad"
        } {x = x1d, y = y1d, sampleWeight = NONE});
      Expect.raises ("fitIsotonic rejects yMin > yMax",
        isMlErr MlError.InvalidConfig,
        fn () => MlCalibrate.fitIsotonic {
          increasing = true, yMin = SOME 2.0, yMax = SOME 1.0, outOfBounds = "clip"
        } {x = x1d, y = y1d, sampleWeight = NONE});
      Expect.raises ("fromIsotonicSpec rejects non-monotonic yThresholds",
        isMlErr MlError.InvalidInput,
        fn () => MlCalibrate.fromIsotonicSpec {
          xThresholds = f64Vec [1.0, 2.0, 3.0],
          yThresholds = f64Vec [1.0, 3.0, 2.0],
          increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "clip"
        });
      Expect.raises ("fitPlatt rejects single-class y",
        isMlErr MlError.InvalidLabel,
        fn () => MlCalibrate.fitPlatt {scores = x1d, y = ySingle});
      Expect.raises ("fitPlatt rejects 3-class y",
        isMlErr MlError.InvalidLabel,
        fn () => MlCalibrate.fitPlatt {scores = x1d, y = yMulti});
      Expect.raises ("fromTemperatureSpec rejects T <= 0",
        isMlErr MlError.InvalidConfig,
        fn () => MlCalibrate.fromTemperatureSpec {temperature = 0.0, classes = i64Vec [0, 1]});
      Expect.raises ("fitCalibratedClassifier rejects invalid method",
        isMlErr MlError.InvalidConfig,
        fn () => MlCalibrate.fitCalibratedClassifier {
          estimator = MlLinear.asGaussianNb {varSmoothing = 1.0e~9},
          method = "beta", cv = 2, seed = 0w1
        } (x2d, i64Vec [0, 1, 0]));
      Expect.raises ("fitTunedThreshold rejects non-binary y",
        isMlErr MlError.InvalidLabel,
        fn () => MlCalibrate.fitTunedThreshold {
          estimator = MlLinear.asGaussianNb {varSmoothing = 1.0e~9},
          scorer = MlMetrics.accuracyScorer, cv = 2, nThresholds = 11, seed = 0w1
        } (x2d, yMulti));
      Expect.raises ("fitConformalClassifier rejects alpha >= 1.0",
        isMlErr MlError.InvalidConfig,
        fn () => MlCalibrate.fitConformalClassifier {
          estimator = dummyNoProba, score = MlCalibrate.Lac, alpha = 1.0
        } (x2d, i64Vec [0, 1, 0]));
      Expect.raises ("fitConformalClassifier rejects missing predictProba",
        isMlErr MlError.UnsupportedOperation,
        fn () => MlCalibrate.fitConformalClassifier {
          estimator = dummyNoProba, score = MlCalibrate.Lac, alpha = 0.1
        } (x2d, i64Vec [0, 1, 0]))
    end

  (* ---- 7. Audit Regression Tests ---- *)

  fun testAuditRegressions () =
    let
      (* 1-D binary temperature scaling: positive logits must map to P(y=1) > 0.5,
         T > 1 on overconfident logits, exact 1-D NLL gradient optimality, and round-trip. *)
      val nBin = 120
      val logits1dList = List.tabulate (nBin, fn i =>
        let val t = (Real.fromInt i / Real.fromInt (nBin - 1)) * 4.0 - 2.0
        in 5.0 * t end)
      val yBinList = List.tabulate (nBin, fn i =>
        let
          val t = (Real.fromInt i / Real.fromInt (nBin - 1)) * 4.0 - 2.0
          val pTrue = 1.0 / (1.0 + Math.exp (~t))
          val (u, _) = Random.real (Random.fromSeed (Word64.fromInt (i + 500)))
        in
          if u < pTrue then 1 else 0
        end)
      val logits1d = f64Vec logits1dList
      val yBin = i64Vec yBinList
      val rawBinProba = f64Vec (List.map (fn z =>
        if z >= 0.0 then 1.0 / (1.0 + Math.exp (~z))
        else let val e = Math.exp z in e / (1.0 + e) end) logits1dList)
      val rawBinNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yBin, yProba = rawBinProba}

      val temp1d = MlCalibrate.fitTemperature {logits = logits1d, y = yBin}
      val tp1d = MlCalibrate.temperatureParam temp1d
      val cal1dProba = MlCalibrate.predictTemperature temp1d logits1d
      val cal1dNll = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yBin, yProba = cal1dProba}
      val temp1dRt = MlCalibrate.fromTemperatureSpec tp1d
      val cal1dRt = MlCalibrate.predictTemperature temp1dRt logits1d

      (* Check 1-D orientation: negative logit -> P(y=1) < 0.5, positive logit -> P(y=1) > 0.5 *)
      val pNeg1d = Tensor.get (cal1dProba, [0])
      val pPos1d = Tensor.get (cal1dProba, [nBin - 1])

      (* Exact optimality condition: sum_i (sigmoid(z_i / T) - y_i) * z_i = 0 *)
      val grad1d =
        let
          fun lp (i, acc) =
            if i >= nBin then acc
            else
              let
                val zi = Tensor.get (logits1d, [i])
                val p1 = Tensor.get (cal1dProba, [i])
                val yi = Real.fromInt (Int64.toInt (Tensor.get (yBin, [i])))
              in
                lp (i + 1, acc + (p1 - yi) * zi)
              end
        in
          lp (0, 0.0)
        end

      (* Shift invariance of 2-D temperature scaling under huge constant offset (+1e6) *)
      val logits2d = Tensor.fromList TensorDtype.f64 ([12, 3], [
        4.0, 0.0, ~2.0,  3.5, 0.5, ~1.5,  ~1.0, 4.0, 0.0,  ~1.5, 3.5, 0.5,
        ~2.0, 0.0, 4.0,  ~1.0, 0.5, 3.5,   3.0, 1.0, ~1.0,  0.0, 3.0, 1.0,
        ~1.0, 0.0, 3.0,   4.0, 0.0, ~2.0,  ~1.0, 4.0, 0.0,  ~2.0, 0.0, 4.0
      ])
      val logits2dShift = Tensor.add (logits2d, Tensor.scalar TensorDtype.f64 1.0e6)
      val y2d = i64Vec [0, 0, 1, 1, 2, 2, 1, 2, 0, 0, 1, 2]
      val tmBase = MlCalibrate.fitTemperature {logits = logits2d, y = y2d}
      val tmShift = MlCalibrate.fitTemperature {logits = logits2dShift, y = y2d}
      val pBase2d = MlCalibrate.predictTemperature tmBase logits2d
      val pShift2d = MlCalibrate.predictTemperature tmShift logits2dShift

      (* Non-randomized APS & RAPS exact tie boundary: cumBefore = qHat must NOT include next class *)
      val fixedProbaEst : MlPipe.fitted_classifier = {
        name = "FixedProba3",
        classes = i64Vec [0, 1, 2],
        predict = fn x => Tensor.zeros TensorDtype.i64 [Tensor.dim (x, 0)],
        predictProba = SOME (fn x =>
          let
            val m = Tensor.dim (x, 0)
            val rows = List.concat (List.tabulate (m, fn _ => [0.8, 0.2, 0.0]))
          in
            Tensor.fromList TensorDtype.f64 ([m, 3], rows)
          end),
        decisionFunction = NONE
      }
      val xTie = Tensor.zeros TensorDtype.f64 [10, 2]
      val yTie = i64Vec [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val xOne = Tensor.zeros TensorDtype.f64 [1, 2]
      val confApsTie = MlCalibrate.fitConformalClassifier {
        estimator = fixedProbaEst,
        score = MlCalibrate.Aps {randomized = false, seed = 0w1},
        alpha = 0.2
      } (xTie, yTie)
      val maskApsTie = MlCalibrate.predictSetConformal confApsTie xOne
      val confRapsTie = MlCalibrate.fitConformalClassifier {
        estimator = fixedProbaEst,
        score = MlCalibrate.Raps {kReg = 1, lamReg = 0.1, randomized = false, seed = 0w1},
        alpha = 0.2
      } (xTie, yTie)
      val maskRapsTie = MlCalibrate.predictSetConformal confRapsTie xOne

      (* CQR on tiny calibration set (qHat = +Inf): pred midpoint must stay finite, not NaN *)
      val constLo : MlPipe.fitted_regressor = {
        name = "ConstLo",
        predict = fn x => Tensor.full TensorDtype.f64 ([Tensor.dim (x, 0)], 1.0)
      }
      val constHi : MlPipe.fitted_regressor = {
        name = "ConstHi",
        predict = fn x => Tensor.full TensorDtype.f64 ([Tensor.dim (x, 0)], 3.0)
      }
      val cqrTiny = MlCalibrate.fitCqrRegressor {
        lowerEstimator = constLo, upperEstimator = constHi, alpha = 0.1
      } (Tensor.zeros TensorDtype.f64 [5, 2], f64Vec [1.5, 2.0, 2.5, 1.8, 2.2])
      val ivCqrTiny = MlCalibrate.predictIntervalCqr cqrTiny xOne

      (* Conformal classifier with unsorted custom classes & NaN-returning predictProba *)
      val unsortedEst : MlPipe.fitted_classifier = {
        name = "UnsortedClasses",
        classes = i64Vec [20, 10, 30],
        predict = fn x => Tensor.full TensorDtype.i64 ([Tensor.dim (x, 0)], Int64.fromInt 10),
        predictProba = SOME (fn x =>
          let
            val m = Tensor.dim (x, 0)
            val rows = List.concat (List.tabulate (m, fn _ => [0.1, 0.8, 0.1]))
          in
            Tensor.fromList TensorDtype.f64 ([m, 3], rows)
          end),
        decisionFunction = NONE
      }
      val confUnsorted = MlCalibrate.fitConformalClassifier {
        estimator = unsortedEst, score = MlCalibrate.Lac, alpha = 0.2
      } (Tensor.zeros TensorDtype.f64 [10, 2],
         i64Vec [10, 10, 10, 10, 10, 10, 10, 10, 10, 10])
      val covUnsorted = MlCalibrate.conformalClassifierCoverage confUnsorted
        (xOne, i64Vec [10])

      val nanProbaEst : MlPipe.fitted_classifier = {
        name = "NanProba",
        classes = i64Vec [0, 1],
        predict = fn x => Tensor.zeros TensorDtype.i64 [Tensor.dim (x, 0)],
        predictProba = SOME (fn x =>
          let
            val m = Tensor.dim (x, 0)
            val nanV = Real.posInf / Real.posInf
          in
            Tensor.full TensorDtype.f64 ([m, 2], nanV)
          end),
        decisionFunction = NONE
      }

      (* Isotonic huge-span interpolation avoiding x1 - x0 = +Inf overflow *)
      val isoSpan = MlCalibrate.fitIsotonic {
        increasing = true, yMin = NONE, yMax = NONE, outOfBounds = "clip"
      } {x = f64Vec [~1.0e308, 1.0e308], y = f64Vec [0.0, 1.0], sampleWeight = NONE}
      val isoSpanPred = MlCalibrate.predictIsotonic isoSpan (f64Vec [0.0])

      (* TunedThresholdClassifier tolerating NaN scorer values on degenerate thresholds *)
      val nanScorer : MlMetrics.class_scorer = {
        name = "nanOnConstant",
        needsProba = false,
        score = fn {yTrue, yPred, ...} =>
          let
            val n = Tensor.size yPred
            val first = Tensor.get (yPred, [0])
            fun allSame i =
              if i >= n then true
              else if Tensor.get (yPred, [i]) = first then allSame (i + 1)
              else false
          in
            if allSame 1 then Real.posInf / Real.posInf
            else MlMetrics.accuracy {yTrue = yTrue, yPred = yPred, sampleWeight = NONE}
          end
      }
      val ttX = Tensor.fromList TensorDtype.f64 ([12, 2], [
        ~3.0, 0.1, ~2.5, ~0.2, ~2.0, 0.3, ~1.5, ~0.1, ~1.0, 0.2, ~0.5, ~0.3,
         0.5, 0.2,  1.0, ~0.1,  1.5, 0.3,  2.0, ~0.2,  2.5, 0.1,  3.0, ~0.3
      ])
      val ttY = i64Vec [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1]
      val ttModel = MlCalibrate.fitTunedThreshold {
        estimator = MlLinear.asLogistic MlLinear.defaultLogisticConfig,
        scorer = nanScorer,
        cv = 3,
        nThresholds = 11,
        seed = 0w7
      } (ttX, ttY)
      val ttInfo = MlCalibrate.tunedThresholdInfo ttModel
    in
      check ("1-D binary temperature scaling preserves orientation, reduces NLL, and satisfies grad=0",
        Tensor.shape cal1dProba = [nBin]
        andalso #temperature tp1d > 1.5
        andalso pNeg1d < 0.5 andalso pPos1d > 0.5
        andalso cal1dNll < rawBinNll - 0.1
        andalso Real.abs grad1d < 1.0e~6
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (cal1dProba, cal1dRt));
      check ("2-D temperature scaling is shift-invariant under +1e6 offset",
        approx (1.0e~6, #temperature (MlCalibrate.temperatureParam tmBase),
                #temperature (MlCalibrate.temperatureParam tmShift))
        andalso Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false}
          (pBase2d, pShift2d));
      check ("APS exact tie boundary does not include next class",
        Tensor.toList maskApsTie = [true, false, false]);
      check ("RAPS exact tie boundary does not include next class",
        Tensor.toList maskRapsTie = [true, false, false]);
      check ("CQR tiny calibration set returns finite midpoint with +/-Inf bounds",
        approx (1.0e~12, Tensor.get (#pred ivCqrTiny, [0]), 2.0)
        andalso Real.== (Tensor.get (#lower ivCqrTiny, [0]), Real.negInf)
        andalso Real.== (Tensor.get (#upper ivCqrTiny, [0]), Real.posInf));
      check ("Conformal classifier handles unsorted custom classes accurately",
        approx (1.0e~12, #coverage covUnsorted, 1.0)
        andalso approx (1.0e~12, #avgSetSize covUnsorted, 1.0));
      Expect.raises ("fitConformalClassifier rejects NaN predictProba with NonFiniteInput",
        isMlErr MlError.NonFiniteInput,
        fn () => MlCalibrate.fitConformalClassifier {
          estimator = nanProbaEst, score = MlCalibrate.Lac, alpha = 0.1
        } (xTie, yTie));
      check ("Isotonic huge-span interpolation avoids overflow",
        approx (1.0e~12, Tensor.get (isoSpanPred, [0]), 0.5));
      check ("TunedThresholdClassifier ignores NaN thresholds and selects finite score",
        Real.isFinite (#bestScore ttInfo) andalso #bestScore ttInfo > 0.7);
      Expect.raises ("fitTunedThreshold rejects nThresholds exceeding maxIter limit",
        isMlErr MlError.LimitExceeded,
        fn () => MlCalibrate.fitTunedThreshold {
          estimator = MlLinear.asLogistic MlLinear.defaultLogisticConfig,
          scorer = MlMetrics.accuracyScorer,
          cv = 2,
          nThresholds = #maxIter MlError.defaultLimits + 1,
          seed = 0w1
        } (ttX, ttY))
    end

  val tests =
    Test.describe "ml/calibrate"
      [Test.it "isotonic-pava-kkt" testIsotonicPavaKkt,
       Test.it "platt-and-temperature-scaling" testPlattAndTemperatureScaling,
       Test.it "calibrated-classifier-and-tuned-threshold" testCalibratedClassifierAndTunedThreshold,
       Test.it "conformal-classifier-lac-aps-raps" testConformalClassifier,
       Test.it "conformal-regressor-and-cqr" testConformalRegressorAndCqr,
       Test.it "validation-errors" testValidationErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlCalibrateTestsMain =
  Main (struct val name = "ml/calibrate" val tests = MlCalibrateTests.tests end)
val () = MlCalibrateTestsMain.main ()
