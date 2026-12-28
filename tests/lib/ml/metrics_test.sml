(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlMetrics (classification, regression, clustering, ranking,
   calibration, and composable scorers). *)
structure MlMetricsTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun i64Vec xs = Tensor.fromList TensorDtype.i64 ([List.length xs], List.map Int64.fromInt xs)
  fun f64Vec xs = Tensor.fromList TensorDtype.f64 ([List.length xs], xs)

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun testClassificationMetrics () =
    let
      val yt = i64Vec [0, 1, 2, 0, 1, 2]
      val yp = i64Vec [0, 2, 1, 0, 0, 1]
      val cm = MlMetrics.confusionMatrix {yTrue = yt, yPred = yp, labels = NONE}
      (* True 0: [2, 0, 0], True 1: [1, 0, 1], True 2: [0, 2, 0] *)
      val acc = MlMetrics.accuracy {yTrue = yt, yPred = yp, sampleWeight = NONE}
      val accW = MlMetrics.accuracy {
        yTrue = yt, yPred = yp,
        sampleWeight = SOME (f64Vec [2.0, 1.0, 1.0, 2.0, 1.0, 1.0])
      }
      val bal = MlMetrics.balancedAccuracy {yTrue = yt, yPred = yp, sampleWeight = NONE}
      val precMac = MlMetrics.precision {average = MlMetrics.AvgMacro, yTrue = yt, yPred = yp}
      val recMac = MlMetrics.recall {average = MlMetrics.AvgMacro, yTrue = yt, yPred = yp}
      val f1Mac = MlMetrics.f1 {average = MlMetrics.AvgMacro, yTrue = yt, yPred = yp}
      val f2Mac = MlMetrics.fbeta {beta = 2.0, average = MlMetrics.AvgMacro, yTrue = yt, yPred = yp}
      val jaccMac = MlMetrics.jaccardScore {average = MlMetrics.AvgMacro, yTrue = yt, yPred = yp}
      val rep = MlMetrics.classificationReport {yTrue = yt, yPred = yp}
      val mcc = MlMetrics.matthewsCorrcoef {yTrue = yt, yPred = yp}
      val kappa = MlMetrics.cohenKappa {yTrue = yt, yPred = yp}
      val ham = MlMetrics.hammingLoss {yTrue = yt, yPred = yp}

      (* Binary ROC / PR / LogLoss / Brier *)
      val yBin = i64Vec [0, 0, 1, 1]
      val sBin = f64Vec [0.1, 0.4, 0.35, 0.8]
      val roc = MlMetrics.rocCurve {yTrue = yBin, yScore = sBin}
      val auc = MlMetrics.rocAuc {yTrue = yBin, yScore = sBin}
      val pr = MlMetrics.prCurve {yTrue = yBin, yScore = sBin}
      val ap = MlMetrics.averagePrecision {yTrue = yBin, yScore = sBin}
      val ll1 = MlMetrics.logLoss {eps = 1.0e~15, yTrue = yBin, yProba = sBin}
      val ll2 = MlMetrics.logLoss {
        eps = 1.0e~15, yTrue = yBin,
        yProba = Tensor.fromList TensorDtype.f64 ([4, 2], [
          0.9, 0.1,
          0.6, 0.4,
          0.65, 0.35,
          0.2, 0.8
        ])
      }
      val brier = MlMetrics.brierScore {yTrue = yBin, yProb = sBin}

      (* Multiclass ROC AUC & Top-K *)
      val yMulti = i64Vec [0, 1, 2, 0, 1, 2]
      val pMulti = Tensor.fromList TensorDtype.f64 ([6, 3], [
        0.8, 0.1, 0.1,
        0.2, 0.7, 0.1,
        0.1, 0.3, 0.6,
        0.7, 0.2, 0.1,
        0.3, 0.5, 0.2,
        0.1, 0.2, 0.7
      ])
      val aucOvr = MlMetrics.rocAucMulticlass {
        multiClass = MlMetrics.RocOvr, average = MlMetrics.AvgMacro,
        yTrue = yMulti, yProba = pMulti
      }
      val aucOvo = MlMetrics.rocAucMulticlass {
        multiClass = MlMetrics.RocOvo, average = MlMetrics.AvgWeighted,
        yTrue = yMulti, yProba = pMulti
      }
      val top1 = MlMetrics.topKAccuracy {k = 1, yTrue = yMulti, yScore = pMulti}
      val top2 = MlMetrics.topKAccuracy {k = 2, yTrue = yMulti, yScore = pMulti}
    in
      check ("confusionMatrix",
        Tensor.toList (#labels cm) = List.map Int64.fromInt [0, 1, 2]
        andalso Tensor.toList (#matrix cm) = List.map Int64.fromInt [2, 0, 0, 1, 0, 1, 0, 2, 0]);
      check ("accuracy, weighted accuracy, balancedAccuracy, hammingLoss",
        approx (1.0e~12, acc, 2.0 / 6.0)
        andalso approx (1.0e~12, accW, 4.0 / 8.0)
        andalso approx (1.0e~12, bal, 1.0 / 3.0)
        andalso approx (1.0e~12, ham, 4.0 / 6.0));
      check ("precision, recall, f1, fbeta, jaccard",
        (* Class 0: TP=2, FP=1, FN=0 => P=2/3, R=1, F1=4/5, J=2/3; Class 1,2: 0 *)
        approx (1.0e~12, precMac, (2.0 / 3.0) / 3.0)
        andalso approx (1.0e~12, recMac, 1.0 / 3.0)
        andalso approx (1.0e~12, f1Mac, (4.0 / 5.0) / 3.0)
        andalso f2Mac > f1Mac
        andalso approx (1.0e~12, jaccMac, (2.0 / 3.0) / 3.0));
      check ("classificationReport",
        #totalSupport rep = 6
        andalso approx (1.0e~12, #accuracy rep, acc)
        andalso approx (1.0e~12, #f1 (#macroAvg rep), f1Mac));
      check ("mcc and cohenKappa",
        approx (1.0e~12, mcc, 0.0)
        andalso approx (1.0e~12, kappa, 0.0));
      check ("rocCurve, rocAuc, prCurve, averagePrecision",
        Tensor.shape (#fpr roc) = Tensor.shape (#tpr roc)
        andalso approx (1.0e~12, auc, 0.75)
        andalso Tensor.size (#precision pr) = Tensor.size (#thresholds pr) + 1
        andalso approx (1.0e~12, ap, 0.833333333333));
      check ("logLoss and brierScore",
        approx (1.0e~12, ll1, ll2)
        andalso approx (1.0e~12, brier, (0.01 + 0.16 + 0.4225 + 0.04) / 4.0));
      check ("multiclass rocAuc and topKAccuracy",
        approx (1.0e~12, aucOvr, 1.0)
        andalso approx (1.0e~12, aucOvo, 1.0)
        andalso approx (1.0e~12, top1, 1.0)
        andalso approx (1.0e~12, top2, 1.0));
      Expect.raises ("rocAuc single class raises",
        isMlErr MlError.InvalidLabel,
        fn () => MlMetrics.rocAuc {yTrue = i64Vec [1, 1, 1], yScore = f64Vec [0.1, 0.2, 0.3]})
    end

  fun testMetricEdgeCases () =
    let
      (* AvgBinary all-negative vs all-positive *)
      val allZero = i64Vec [0, 0, 0]
      val allOne = i64Vec [1, 1, 1]
      val precZero = MlMetrics.precision {average = MlMetrics.AvgBinary, yTrue = allZero, yPred = allZero}
      val recZero = MlMetrics.recall {average = MlMetrics.AvgBinary, yTrue = allZero, yPred = allZero}
      val f1Zero = MlMetrics.f1 {average = MlMetrics.AvgBinary, yTrue = allZero, yPred = allZero}
      val jaccZero = MlMetrics.jaccardScore {average = MlMetrics.AvgBinary, yTrue = allZero, yPred = allZero}
      val f1One = MlMetrics.f1 {average = MlMetrics.AvgBinary, yTrue = allOne, yPred = allOne}

      (* Tied scores in ROC AUC and Average Precision (oracle-verified against sklearn) *)
      val ytTies = i64Vec [0, 1, 0, 1, 1, 0]
      val ysTies = f64Vec [0.8, 0.8, 0.5, 0.5, 0.5, 0.2]
      val aucTies = MlMetrics.rocAuc {yTrue = ytTies, yScore = ysTies}
      val apTies = MlMetrics.averagePrecision {yTrue = ytTies, yScore = ysTies}
      val ysConst = f64Vec [0.5, 0.5, 0.5, 0.5, 0.5, 0.5]
      val aucConst = MlMetrics.rocAuc {yTrue = ytTies, yScore = ysConst}
      val apConst = MlMetrics.averagePrecision {yTrue = ytTies, yScore = ysConst}

      (* Unnormalized and zero rows in 2-D logLoss *)
      val llUnnorm = MlMetrics.logLoss {
        eps = 1.0e~15,
        yTrue = i64Vec [0, 1],
        yProba = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 3.0, 3.0, 1.0])
      }
      val llZeroRow = MlMetrics.logLoss {
        eps = 1.0e~15,
        yTrue = i64Vec [0],
        yProba = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0])
      }

      (* topKAccuracy 1-D with {-1, 1} labels *)
      val top1PM = MlMetrics.topKAccuracy {
        k = 1,
        yTrue = i64Vec [~1, 1, ~1, 1],
        yScore = f64Vec [~0.8, 0.9, 0.2, ~0.1]
      }

      (* MCC / Kappa exact binary & degenerate single-class *)
      val mccBin = MlMetrics.matthewsCorrcoef {
        yTrue = i64Vec [1, 1, 1, 1, 0, 0, 0],
        yPred = i64Vec [1, 1, 1, 0, 1, 0, 0]
      }
      val mccZero = MlMetrics.matthewsCorrcoef {yTrue = allZero, yPred = allZero}
      val kappaZero = MlMetrics.cohenKappa {yTrue = allZero, yPred = allZero}

      (* r2, explainedVariance, rmse on constant 0.1, large-offset, and extreme-scale *)
      val yConst01 = f64Vec [0.1, 0.1, 0.1]
      val yConstOff = f64Vec [0.1, 0.1, 0.2]
      val r2ConstExact = MlMetrics.r2 {yTrue = yConst01, yPred = yConst01, sampleWeight = NONE}
      val r2ConstWrong = MlMetrics.r2 {yTrue = yConst01, yPred = yConstOff, sampleWeight = NONE}
      val evConstWrong = MlMetrics.explainedVariance {yTrue = yConst01, yPred = yConstOff}
      val yBig = f64Vec [1.0e12, 1.0e12 + 1.0, 1.0e12 + 2.0]
      val ypBig = f64Vec [1.0e12, 1.0e12 + 1.0, 1.0e12 + 2.0]
      val r2Big = MlMetrics.r2 {yTrue = yBig, yPred = ypBig, sampleWeight = NONE}
      val yHuge = f64Vec [1.0e200, 2.0e200, 3.0e200]
      val ypHuge = f64Vec [1.0e200, 2.0e200, 2.0e200]
      val r2Huge = MlMetrics.r2 {yTrue = yHuge, yPred = ypHuge, sampleWeight = NONE}
      val rmseHuge = MlMetrics.rmse {yTrue = f64Vec [1.0e200, 2.0e200], yPred = f64Vec [0.0, 0.0], sampleWeight = NONE}

      (* Clustering edge cases: singleton cluster & zero vector with DistCosine *)
      val xSing = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        1.0, 0.0,
        1.0, 0.1,
        10.0, 10.0
      ])
      val silSing = MlMetrics.silhouetteSamples {
        metric = Tensor.DistCosine, x = xSing, labels = i64Vec [0, 1, 1, 2]
      }
      val singLbls = i64Vec [0, 1, 2]
      val ariSing = MlMetrics.adjustedRandScore {labelsTrue = singLbls, labelsPred = singLbls}
      val amiSing = MlMetrics.adjustedMutualInfo {labelsTrue = singLbls, labelsPred = singLbls}
      val fmSing = MlMetrics.fowlkesMallows {labelsTrue = singLbls, labelsPred = singLbls}
      val ariAnti = MlMetrics.adjustedRandScore {labelsTrue = i64Vec [0, 0, 1, 1], labelsPred = i64Vec [0, 1, 0, 1]}
      val amiAnti = MlMetrics.adjustedMutualInfo {labelsTrue = i64Vec [0, 0, 1, 1], labelsPred = i64Vec [0, 1, 0, 1]}
      val ndcgZero = MlMetrics.ndcgScore {k = NONE, yTrue = f64Vec [0.0, 0.0, 0.0], yScore = f64Vec [0.9, 0.5, 0.1]}
    in
      check ("AvgBinary single-class all-zero returns 0.0 and all-one returns 1.0",
        approx (1.0e~12, precZero, 0.0)
        andalso approx (1.0e~12, recZero, 0.0)
        andalso approx (1.0e~12, f1Zero, 0.0)
        andalso approx (1.0e~12, jaccZero, 0.0)
        andalso approx (1.0e~12, f1One, 1.0));
      check ("rocAuc and averagePrecision handle tied scores exactly",
        approx (1.0e~12, aucTies, 11.0 / 18.0)
        andalso approx (1.0e~12, apTies, 17.0 / 30.0)
        andalso approx (1.0e~12, aucConst, 0.5)
        andalso approx (1.0e~12, apConst, 0.5));
      check ("logLoss normalizes positive rows and guards all-zero row",
        approx (1.0e~12, llUnnorm, Math.ln 4.0)
        andalso approx (1.0e~12, llZeroRow, Math.ln 2.0));
      check ("topKAccuracy 1-D works with {-1, 1} labels",
        approx (1.0e~12, top1PM, 0.5));
      check ("MCC and Cohen kappa exact binary and degenerate single-class",
        approx (1.0e~12, mccBin, 5.0 / 12.0)
        andalso approx (1.0e~12, mccZero, 0.0)
        andalso approx (1.0e~12, kappaZero, 1.0));
      check ("r2, explainedVariance, rmse handle constant 0.1, 1e12 offset, and 1e200 scale",
        approx (1.0e~12, r2ConstExact, 1.0)
        andalso approx (1.0e~12, r2ConstWrong, 0.0)
        andalso approx (1.0e~12, evConstWrong, 0.0)
        andalso approx (1.0e~12, r2Big, 1.0)
        andalso approx (1.0e~12, r2Huge, 0.5)
        andalso Real.isFinite rmseHuge
        andalso approx (1.0e~12, rmseHuge / 1.0e200, Math.sqrt 2.5));
      check ("silhouette singleton and DistCosine zero-vector, ARI/AMI/FM/NDCG edge cases",
        approx (1.0e~12, Tensor.get (silSing, [0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (silSing, [3]), 0.0)
        andalso Real.isFinite (Tensor.get (silSing, [1]))
        andalso approx (1.0e~12, ariSing, 1.0)
        andalso approx (1.0e~12, amiSing, 1.0)
        andalso approx (1.0e~12, fmSing, 0.0)
        andalso approx (1.0e~12, ariAnti, ~0.5)
        andalso approx (1.0e~10, amiAnti, ~0.5)
        andalso approx (1.0e~12, ndcgZero, 0.0));
      Expect.raises ("ndcgScore rejects negative relevance",
        isMlErr MlError.InvalidInput,
        fn () => MlMetrics.ndcgScore {k = NONE, yTrue = f64Vec [~1.0, 2.0], yScore = f64Vec [0.5, 0.8]})
    end

  fun testRegressionMetrics () =
    let
      val yt = f64Vec [3.0, ~0.5, 2.0, 7.0]
      val yp = f64Vec [2.5, 0.0, 2.0, 8.0]
      val mseV = MlMetrics.mse {yTrue = yt, yPred = yp, sampleWeight = NONE}
      val rmseV = MlMetrics.rmse {yTrue = yt, yPred = yp, sampleWeight = NONE}
      val maeV = MlMetrics.mae {yTrue = yt, yPred = yp, sampleWeight = NONE}
      val mapeV = MlMetrics.mape {yTrue = f64Vec [1.0, 2.0, 4.0], yPred = f64Vec [1.5, 2.0, 3.0]}
      val medAe = MlMetrics.medianAbsoluteError {yTrue = yt, yPred = yp}
      val maxErr = MlMetrics.maxError {yTrue = yt, yPred = yp}
      val r2V = MlMetrics.r2 {yTrue = yt, yPred = yp, sampleWeight = NONE}
      val expVar = MlMetrics.explainedVariance {yTrue = yt, yPred = yp}
      val pinball = MlMetrics.meanPinballLoss {alpha = 0.5, yTrue = yt, yPred = yp}
      val huber = MlMetrics.huberLoss {delta = 0.75, yTrue = yt, yPred = yp}
      val poisson = MlMetrics.meanPoissonDeviance {
        yTrue = f64Vec [0.0, 2.0, 4.0],
        yPred = f64Vec [1.0, 2.0, 4.0]
      }
    in
      check ("mse, rmse, mae, medAe, maxError",
        approx (1.0e~12, mseV, 0.375)
        andalso approx (1.0e~12, rmseV, Math.sqrt 0.375)
        andalso approx (1.0e~12, maeV, 0.5)
        andalso approx (1.0e~12, medAe, 0.5)
        andalso approx (1.0e~12, maxErr, 1.0));
      check ("mape, r2, explainedVariance",
        approx (1.0e~12, mapeV, (0.5 + 0.0 + 0.25) / 3.0)
        andalso approx (1.0e~12, r2V, 0.9486081370449679)
        andalso approx (1.0e~12, expVar, 0.9571734475374732));
      check ("pinball(0.5) = 0.5 * mae, huber, poissonDeviance",
        approx (1.0e~12, pinball, 0.5 * maeV)
        andalso approx (1.0e~12, huber, (0.125 + 0.125 + 0.0 + 0.75 * (1.0 - 0.375)) / 4.0)
        andalso approx (1.0e~12, poisson, 2.0 / 3.0));
      Expect.raises ("poissonDeviance rejects negative yTrue",
        isMlErr MlError.InvalidInput,
        fn () => MlMetrics.meanPoissonDeviance {yTrue = f64Vec [~1.0], yPred = f64Vec [1.0]})
    end

  fun testClusteringMetrics () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.0, 0.0,
        0.1, 0.0,
        0.0, 0.1,
        10.0, 10.0,
        10.1, 10.0,
        10.0, 10.1
      ])
      val lblTrue = i64Vec [0, 0, 0, 1, 1, 1]
      val lblPerm = i64Vec [7, 7, 7, 3, 3, 3]
      val lblBad = i64Vec [0, 1, 0, 1, 0, 1]
      val silGood = MlMetrics.silhouetteScore {metric = Tensor.DistEuclidean, x = x, labels = lblTrue}
      val silBad = MlMetrics.silhouetteScore {metric = Tensor.DistEuclidean, x = x, labels = lblBad}
      val chGood = MlMetrics.calinskiHarabasz {x = x, labels = lblTrue}
      val dbGood = MlMetrics.daviesBouldin {x = x, labels = lblTrue}
      val ariSame = MlMetrics.adjustedRandScore {labelsTrue = lblTrue, labelsPred = lblPerm}
      val nmiSame = MlMetrics.normalizedMutualInfo {labelsTrue = lblTrue, labelsPred = lblPerm}
      val amiSame = MlMetrics.adjustedMutualInfo {labelsTrue = lblTrue, labelsPred = lblPerm}
      val hcvSame = MlMetrics.homogeneityCompletenessVMeasure {labelsTrue = lblTrue, labelsPred = lblPerm}
      val fmSame = MlMetrics.fowlkesMallows {labelsTrue = lblTrue, labelsPred = lblPerm}
      val lblPartial = i64Vec [0, 0, 1, 1, 2, 2]
      val ariPartial = MlMetrics.adjustedRandScore {labelsTrue = lblTrue, labelsPred = lblPartial}
      val amiPartial = MlMetrics.adjustedMutualInfo {labelsTrue = lblTrue, labelsPred = lblPartial}
    in
      check ("silhouetteScore good vs bad",
        silGood > 0.98 andalso silBad < 0.0);
      check ("calinskiHarabasz and daviesBouldin",
        chGood > 1000.0 andalso dbGood < 0.02);
      check ("ARI, NMI, AMI, V-measure, FM = 1.0 under label permutation",
        approx (1.0e~12, ariSame, 1.0)
        andalso approx (1.0e~12, nmiSame, 1.0)
        andalso approx (1.0e~12, amiSame, 1.0)
        andalso approx (1.0e~12, #homogeneity hcvSame, 1.0)
        andalso approx (1.0e~12, #completeness hcvSame, 1.0)
        andalso approx (1.0e~12, #vMeasure hcvSame, 1.0)
        andalso approx (1.0e~12, fmSame, 1.0));
      check ("partial ARI and AMI in (-1, 1)",
        ariPartial > 0.0 andalso ariPartial < 1.0
        andalso amiPartial > 0.0 andalso amiPartial < 1.0)
    end

  fun testRankingCalibrationAndScorers () =
    let
      val yRel = f64Vec [10.0, 0.0, 0.0, 1.0, 5.0]
      val yScr = f64Vec [0.1, 0.2, 0.3, 4.0, 70.0]
      val ndcgFull = MlMetrics.ndcgScore {k = NONE, yTrue = yRel, yScore = yScr}
      val ndcg3 = MlMetrics.ndcgScore {k = SOME 3, yTrue = yRel, yScore = yScr}
      val ndcgTie = MlMetrics.ndcgScore {
        k = NONE,
        yTrue = f64Vec [1.0, 0.0],
        yScore = f64Vec [0.5, 0.5]
      }
      val ap3 = MlMetrics.averagePrecisionAtK {
        k = 3,
        yTrue = i64Vec [1, 0, 1, 0],
        yScore = f64Vec [0.9, 0.8, 0.7, 0.1]
      }
      val mrr = MlMetrics.mrrScore {
        yTrue = Tensor.fromList TensorDtype.i64 ([2, 3], List.map Int64.fromInt [0, 1, 0, 0, 0, 1]),
        yScore = Tensor.fromList TensorDtype.f64 ([2, 3], [0.9, 0.8, 0.1, 0.2, 0.4, 0.9])
      }
      val yCal = i64Vec [0, 0, 1, 1]
      val pCal = f64Vec [0.1, 0.2, 0.8, 0.9]
      val curveU = MlMetrics.calibrationCurve {nBins = 2, strategy = "uniform", yTrue = yCal, yProb = pCal}
      val curveQ = MlMetrics.calibrationCurve {nBins = 2, strategy = "quantile", yTrue = yCal, yProb = pCal}
      val ece = MlMetrics.expectedCalibrationError {nBins = 2, yTrue = yCal, yProb = pCal}
      val mce = MlMetrics.maxCalibrationError {nBins = 2, yTrue = yCal, yProb = pCal}

      (* Scorers *)
      val sAcc = #score MlMetrics.accuracyScorer {yTrue = yCal, yPred = yCal, yProba = NONE}
      val sBal = #score MlMetrics.balancedAccuracyScorer {yTrue = yCal, yPred = yCal, yProba = NONE}
      val sF1 = #score MlMetrics.f1MacroScorer {yTrue = yCal, yPred = yCal, yProba = NONE}
      val sAuc = #score MlMetrics.rocAucScorer {yTrue = yCal, yPred = yCal, yProba = SOME pCal}
      val sNll = #score MlMetrics.negLogLossScorer {yTrue = yCal, yPred = yCal, yProba = SOME pCal}
      val ytR = f64Vec [1.0, 2.0, 3.0]
      val ypR = f64Vec [1.0, 2.0, 4.0]
      val sR2 = #score MlMetrics.r2Scorer {yTrue = ytR, yPred = ypR}
      val sNegMse = #score MlMetrics.negMseScorer {yTrue = ytR, yPred = ypR}
      val sNegRmse = #score MlMetrics.negRmseScorer {yTrue = ytR, yPred = ypR}
      val sNegMae = #score MlMetrics.negMaeScorer {yTrue = ytR, yPred = ypR}
    in
      check ("ndcgScore and tie handling",
        ndcgFull > 0.6 andalso ndcgFull < 1.0
        andalso ndcg3 > 0.4 andalso ndcg3 < 1.0
        andalso approx (1.0e~12, ndcgTie, 0.5 * (1.0 + 1.0 / (Math.ln 3.0 / Math.ln 2.0))));
      check ("averagePrecisionAtK and mrrScore",
        approx (1.0e~12, ap3, (1.0 + 2.0 / 3.0) / 2.0)
        andalso approx (1.0e~12, mrr, 0.75));
      check ("calibrationCurve, ECE, MCE",
        Tensor.toList (#counts curveU) = List.map Int64.fromInt [2, 2]
        andalso Tensor.toList (#counts curveQ) = List.map Int64.fromInt [2, 2]
        andalso approx (1.0e~12, ece, 0.15)
        andalso approx (1.0e~12, mce, 0.15));
      check ("composable scorers",
        approx (1.0e~12, sAcc, 1.0)
        andalso approx (1.0e~12, sBal, 1.0)
        andalso approx (1.0e~12, sF1, 1.0)
        andalso approx (1.0e~12, sAuc, 1.0)
        andalso sNll < 0.0
        andalso approx (1.0e~12, sR2, 0.5)
        andalso approx (1.0e~12, sNegMse, ~ (1.0 / 3.0))
        andalso approx (1.0e~12, sNegRmse, ~ (Math.sqrt (1.0 / 3.0)))
        andalso approx (1.0e~12, sNegMae, ~ (1.0 / 3.0)))
    end

  val tests =
    Test.describe "ml/metrics"
      [Test.it "classification" testClassificationMetrics,
       Test.it "edge-cases-and-oracle-ties" testMetricEdgeCases,
       Test.it "regression" testRegressionMetrics,
       Test.it "clustering" testClusteringMetrics,
       Test.it "ranking-calibration-scorers" testRankingCalibrationAndScorers]
end

structure MlMetricsTestsMain =
  Main (struct val name = "ml/metrics" val tests = MlMetricsTests.tests end)
val () = MlMetricsTestsMain.main ()
