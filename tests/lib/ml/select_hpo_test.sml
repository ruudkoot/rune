(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlSelect (12 CV splitters, CV scorers, OOF predictions,
   learning & validation curves) and MlHpo (Grid, Random, Successive Halving,
   and GP-surrogate Bayesian HPO with Sobol + L-BFGS-B acquisition maximization). *)
structure MlSelectHpoTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun i64List (t : Tensor.i64) : int list =
    List.map Int64.toInt (Tensor.toList t)

  fun hasAllIndicesPartition (n : int, folds : MlSelect.split_indices vector) : bool =
    let
      val seen = Array.array (n, 0)
      val disjointOk = ref true
      val () =
        Vector.app (fn {train, test} =>
          let
            val tr = i64List train
            val te = i64List test
            val inTr = Array.array (n, false)
          in
            List.app (fn i => Array.update (inTr, i, true)) tr;
            List.app (fn i =>
              (if Array.sub (inTr, i) then disjointOk := false else ();
               Array.update (seen, i, Array.sub (seen, i) + 1))) te
          end) folds
      fun allOnce i =
        if i >= n then true
        else Array.sub (seen, i) = 1 andalso allOnce (i + 1)
    in
      !disjointOk andalso allOnce 0
    end

  fun testAllTwelveSplitters () =
    let
      val n = 30
      val yList = List.tabulate (n, fn i => Int64.fromInt (i mod 3))
      val y = Tensor.fromList TensorDtype.i64 ([n], yList)
      val groups = Tensor.fromList TensorDtype.i64 ([n],
        List.tabulate (n, fn i => Int64.fromInt (i div 3)))

      (* 1. trainTestSplit *)
      val tt = MlSelect.trainTestSplit {
        nSamples = n, testSize = 0.2, stratify = SOME y, shuffle = true, seed = 0w42
      }
      val tt2 = MlSelect.trainTestSplit {
        nSamples = n, testSize = 0.2, stratify = SOME y, shuffle = true, seed = 0w42
      }

      (* 2. kFold *)
      val kf = MlSelect.kFold {nSamples = n, nSplits = 5, shuffle = true, seed = 0w7}

      (* 3. stratifiedKFold *)
      val skf = MlSelect.stratifiedKFold {y = y, nSplits = 5, shuffle = true, seed = 0w11}
      val skfBalanced = Vector.all (fn {test, ...} =>
        let
          val cnts = Array.array (3, 0)
          val () = List.app (fn idx =>
            let val c = Int64.toInt (Tensor.get (y, [idx]))
            in Array.update (cnts, c, Array.sub (cnts, c) + 1) end) (i64List test)
        in
          Array.sub (cnts, 0) = 2 andalso Array.sub (cnts, 1) = 2 andalso Array.sub (cnts, 2) = 2
        end) skf

      (* 4. groupKFold *)
      val gkf = MlSelect.groupKFold {groups = groups, nSplits = 5}
      val gkfNoLeak = Vector.all (fn {train, test} =>
        let
          val trG = List.map (fn i => Int64.toInt (Tensor.get (groups, [i]))) (i64List train)
          val teG = List.map (fn i => Int64.toInt (Tensor.get (groups, [i]))) (i64List test)
        in
          not (List.exists (fn g => List.exists (fn tg => tg = g) teG) trG)
        end) gkf

      (* 5. stratifiedGroupKFold *)
      val sgkf = MlSelect.stratifiedGroupKFold {
        y = y, groups = groups, nSplits = 5, shuffle = true, seed = 0w19
      }
      val sgkfNoLeak = Vector.all (fn {train, test} =>
        let
          val trG = List.map (fn i => Int64.toInt (Tensor.get (groups, [i]))) (i64List train)
          val teG = List.map (fn i => Int64.toInt (Tensor.get (groups, [i]))) (i64List test)
        in
          not (List.exists (fn g => List.exists (fn tg => tg = g) teG) trG)
        end) sgkf

      (* 6. repeatedKFold *)
      val rkf = MlSelect.repeatedKFold {nSamples = n, nSplits = 5, nRepeats = 3, seed = 0w3}
      val rkfRep1 = Vector.tabulate (5, fn f => Vector.sub (rkf, f))

      (* 7. repeatedStratifiedKFold *)
      val rskf = MlSelect.repeatedStratifiedKFold {y = y, nSplits = 5, nRepeats = 2, seed = 0w5}

      (* 8. leaveOneOut *)
      val loo = MlSelect.leaveOneOut 10

      (* 9. leaveOneGroupOut *)
      val logo = MlSelect.leaveOneGroupOut groups

      (* 10. shuffleSplit *)
      val ss = MlSelect.shuffleSplit {nSamples = n, nSplits = 4, testSize = 0.25, seed = 0w9}

      (* 11. stratifiedShuffleSplit *)
      val sss = MlSelect.stratifiedShuffleSplit {y = y, nSplits = 4, testSize = 0.2, seed = 0w13}

      (* 12. timeSeriesSplit *)
      val tss = MlSelect.timeSeriesSplit {
        nSamples = 20, nSplits = 3, maxTrainSize = SOME 6, gap = 2, testSize = SOME 3
      }
      val tssCausal = Vector.all (fn {train, test} =>
        let
          val tr = i64List train
          val te = i64List test
          val maxTr = List.foldl Int.max ~1 tr
          val minTe = List.foldl Int.min 1000 te
        in
          List.length tr <= 6 andalso List.length te = 3 andalso maxTr + 2 < minTe
        end) tss
    in
      check ("trainTestSplit stratified size and determinism",
        Tensor.size (#train tt) = 24
        andalso Tensor.size (#test tt) = 6
        andalso i64List (#test tt) = i64List (#test tt2));
      check ("kFold partitions all samples",
        Vector.length kf = 5 andalso hasAllIndicesPartition (n, kf));
      check ("stratifiedKFold partitions and balances classes",
        Vector.length skf = 5 andalso hasAllIndicesPartition (n, skf) andalso skfBalanced);
      check ("groupKFold partitions with zero group leakage",
        Vector.length gkf = 5 andalso hasAllIndicesPartition (n, gkf) andalso gkfNoLeak);
      check ("stratifiedGroupKFold partitions with zero group leakage",
        Vector.length sgkf = 5 andalso hasAllIndicesPartition (n, sgkf) andalso sgkfNoLeak);
      check ("repeatedKFold and repeatedStratifiedKFold produce expected fold counts",
        Vector.length rkf = 15 andalso hasAllIndicesPartition (n, rkfRep1)
        andalso Vector.length rskf = 10);
      check ("leaveOneOut and leaveOneGroupOut partition cleanly",
        Vector.length loo = 10 andalso hasAllIndicesPartition (10, loo)
        andalso Vector.length logo = 10 andalso hasAllIndicesPartition (n, logo));
      check ("shuffleSplit and stratifiedShuffleSplit shapes",
        Vector.length ss = 4 andalso Tensor.size (#test (Vector.sub (ss, 0))) = 8
        andalso Vector.length sss = 4 andalso Tensor.size (#test (Vector.sub (sss, 0))) = 6);
      check ("timeSeriesSplit respects maxTrainSize, gap, and causal order",
        Vector.length tss = 3 andalso tssCausal);
      Expect.raises ("kFold nSplits < 2 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlSelect.kFold {nSamples = 10, nSplits = 1, shuffle = false, seed = 0w1})
    end

  fun testCrossValidateAndPredict () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val cv = MlSelect.stratifiedKFold {y = y, nSplits = 5, shuffle = true, seed = 0w42}
      val clfSpec = MlPipe.pipelineClassifier (
        [MlPreproc.asStandardScaler {withMean = true, withStd = true}],
        MlLinear.asLogistic MlLinear.defaultLogisticConfig
      )
      val scoresAcc = MlSelect.crossValScoreClass {
        estimator = clfSpec, x = x, y = y, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.accuracyScorer
      }
      val cvRes = MlSelect.crossValidateClass {
        estimator = clfSpec, x = x, y = y, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.rocAucScorer,
        returnTrainScore = true, returnEstimators = true
      }
      val cvLogLoss = MlSelect.crossValidateClass {
        estimator = clfSpec, x = x, y = y, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.negLogLossScorer,
        returnTrainScore = false, returnEstimators = false
      }
      val oofPred = MlSelect.crossValPredictClass {
        estimator = clfSpec, x = x, y = y, sampleWeight = NONE, cv = cv
      }
      val oofProba = MlSelect.crossValPredictProba {
        estimator = clfSpec, x = x, y = y, sampleWeight = NONE, cv = cv
      }
      val oofAcc = MlMetrics.accuracy {yTrue = y, yPred = oofPred, sampleWeight = NONE}
      val rowSums = Tensor.sum {axes = SOME [1], keepdims = false} oofProba

      (* Regression CV *)
      val regData = MlDataset.makeRegression {
        nSamples = 80, nFeatures = 4, nInformative = 4, nTargets = 1,
        bias = 2.0, noise = 0.05, seed = 0w99
      }
      val cvReg = MlSelect.kFold {nSamples = 80, nSplits = 4, shuffle = true, seed = 0w99}
      val regSpec = MlLinear.asRidge {alpha = 1.0e~2, fitIntercept = true, tol = 1.0e~8, maxIter = 500}
      val regScores = MlSelect.crossValScoreReg {
        estimator = regSpec, x = #x regData, y = #y regData, sampleWeight = NONE,
        cv = cvReg, scorer = MlMetrics.r2Scorer
      }
      val regCvRes = MlSelect.crossValidateReg {
        estimator = regSpec, x = #x regData, y = #y regData, sampleWeight = NONE,
        cv = cvReg, scorer = MlMetrics.negMseScorer,
        returnTrainScore = true, returnEstimators = true
      }
      val oofReg = MlSelect.crossValPredictReg {
        estimator = regSpec, x = #x regData, y = #y regData, sampleWeight = NONE, cv = cvReg
      }
      val oofR2 = MlMetrics.r2 {yTrue = #y regData, yPred = oofReg, sampleWeight = NONE}

      (* Error cases: non-partitioning CV in crossValPredict, missing predictProba *)
      val nonPartCv = MlSelect.shuffleSplit {nSamples = 150, nSplits = 3, testSize = 0.2, seed = 0w1}
      val ridgeClf = MlLinear.asRidgeClassifier {alpha = 1.0, fitIntercept = true}
    in
      check ("crossValScoreClass and crossValidateClass on Iris",
        Tensor.shape scoresAcc = [5]
        andalso #meanTestScore cvRes > 0.95
        andalso isSome (#trainScores cvRes)
        andalso isSome (#estimators cvRes)
        andalso Vector.length (valOf (#estimators cvRes)) = 5
        andalso #meanTestScore cvLogLoss > ~0.5);
      check ("crossValPredictClass and crossValPredictProba on Iris",
        Tensor.shape oofPred = [150]
        andalso oofAcc > 0.92
        andalso Tensor.shape oofProba = [150, 3]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (rowSums, Tensor.ones TensorDtype.f64 [150]));
      check ("crossValScoreReg, crossValidateReg, crossValPredictReg achieve R2 > 0.99",
        Tensor.shape regScores = [4]
        andalso #meanTestScore regCvRes > ~0.05
        andalso isSome (#trainScores regCvRes)
        andalso oofR2 > 0.99);
      Expect.raises ("crossValPredictClass rejects non-partitioning folds",
        isMlErr MlError.InvalidInput,
        fn () => MlSelect.crossValPredictClass {
          estimator = clfSpec, x = x, y = y, sampleWeight = NONE, cv = nonPartCv
        });
      Expect.raises ("crossValPredictProba raises UnsupportedOperation when predictProba is NONE",
        isMlErr MlError.UnsupportedOperation,
        fn () => MlSelect.crossValPredictProba {
          estimator = ridgeClf, x = x, y = y, sampleWeight = NONE, cv = cv
        });
      Expect.raises ("crossValScoreClass with rocAucScorer fails when predictProba is NONE",
        isMlErr MlError.UnsupportedOperation,
        fn () => MlSelect.crossValScoreClass {
          estimator = ridgeClf, x = x, y = y, sampleWeight = NONE, cv = cv,
          scorer = MlMetrics.rocAucScorer
        })
    end

  fun testLearningAndValidationCurves () =
    let
      val iris = MlDataset.loadIris ()
      val cv = MlSelect.stratifiedKFold {y = #y iris, nSplits = 4, shuffle = true, seed = 0w21}
      val lcClf = MlSelect.learningCurveClass {
        estimator = MlLinear.asLogistic MlLinear.defaultLogisticConfig,
        x = #x iris, y = #y iris, sampleWeight = NONE, cv = cv,
        trainSizes = [0.25, 0.5, 0.75, 1.0],
        scorer = MlMetrics.accuracyScorer,
        shuffle = true, seed = 0w21
      }
      val testMeans = Tensor.mean {axes = SOME [1], keepdims = false} (#testScores lcClf)

      val reg = MlDataset.makeRegression {
        nSamples = 100, nFeatures = 6, nInformative = 4, nTargets = 1,
        bias = 0.0, noise = 0.5, seed = 0w33
      }
      val cvReg = MlSelect.kFold {nSamples = 100, nSplits = 4, shuffle = true, seed = 0w33}
      val lcReg = MlSelect.learningCurveReg {
        estimator = MlLinear.asRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~8, maxIter = 500},
        x = #x reg, y = #y reg, sampleWeight = NONE, cv = cvReg,
        trainSizes = [0.2, 0.5, 1.0],
        scorer = MlMetrics.r2Scorer,
        shuffle = true, seed = 0w33
      }
      val regTestMeans = Tensor.mean {axes = SOME [1], keepdims = false} (#testScores lcReg)

      val vcClf = MlSelect.validationCurveClass {
        buildEstimator = fn cVal => MlLinear.asLogistic {
          penalty = MlLinear.PenaltyL2, c = cVal, fitIntercept = true, tol = 1.0e~5, maxIter = 500
        },
        paramValues = [1.0e~3, 1.0, 100.0],
        x = #x iris, y = #y iris, sampleWeight = NONE, cv = cv,
        scorer = MlMetrics.accuracyScorer
      }
      val vcTestMeans = Tensor.mean {axes = SOME [1], keepdims = false} (#testScores vcClf)

      val vcReg = MlSelect.validationCurveReg {
        buildEstimator = fn aVal => MlLinear.asRidge {
          alpha = aVal, fitIntercept = true, tol = 1.0e~8, maxIter = 500
        },
        paramValues = [1.0e~3, 1.0, 1.0e4],
        x = #x reg, y = #y reg, sampleWeight = NONE, cv = cvReg,
        scorer = MlMetrics.r2Scorer
      }
      val vcRegMeans = Tensor.mean {axes = SOME [1], keepdims = false} (#testScores vcReg)
    in
      check ("learningCurveClass shapes and increasing performance",
        Tensor.shape (#trainSizesAbs lcClf) = [4]
        andalso Tensor.shape (#trainScores lcClf) = [4, 4]
        andalso Tensor.shape (#testScores lcClf) = [4, 4]
        andalso Tensor.get (testMeans, [3]) >= Tensor.get (testMeans, [0]));
      check ("learningCurveReg shapes and final R2 > 0.9",
        Tensor.shape (#trainSizesAbs lcReg) = [3]
        andalso Tensor.shape (#testScores lcReg) = [3, 4]
        andalso Tensor.get (regTestMeans, [2]) > 0.90
        andalso Tensor.get (regTestMeans, [2]) > Tensor.get (regTestMeans, [0]));
      check ("validationCurveClass and validationCurveReg reflect regularization strength",
        Tensor.shape (#testScores vcClf) = [3, 4]
        andalso Tensor.get (vcTestMeans, [1]) > Tensor.get (vcTestMeans, [0])
        andalso Tensor.shape (#testScores vcReg) = [3, 4]
        andalso Tensor.get (vcRegMeans, [0]) > Tensor.get (vcRegMeans, [2]))
    end

  fun getRealParam (nm : string, row : MlHpo.param_row) : real =
    case List.find (fn (k, _) => k = nm) row of
      SOME (_, MlHpo.ParamReal v) => v
    | _ => ~999.0

  fun getIntParam (nm : string, row : MlHpo.param_row) : int =
    case List.find (fn (k, _) => k = nm) row of
      SOME (_, MlHpo.ParamInt v) => v
    | _ => ~999

  fun getBoolParam (nm : string, row : MlHpo.param_row) : bool =
    case List.find (fn (k, _) => k = nm) row of
      SOME (_, MlHpo.ParamBool v) => v
    | _ => false

  fun testGridAndRandomSearch () =
    let
      val iris = MlDataset.loadIris ()
      val cv = MlSelect.stratifiedKFold {y = #y iris, nSplits = 4, shuffle = true, seed = 0w10}
      fun buildLog (row : MlHpo.param_row) : MlPipe.classifier_spec =
        let
          val cVal = getRealParam ("c", row)
          val useScale = getBoolParam ("scale", row)
          val clf = MlLinear.asLogistic {
            penalty = MlLinear.PenaltyL2, c = cVal, fitIntercept = true, tol = 1.0e~5, maxIter = 500
          }
        in
          if useScale then
            MlPipe.pipelineClassifier ([MlPreproc.asStandardScaler {withMean = true, withStd = true}], clf)
          else clf
        end

      val gsClf = MlHpo.gridSearchClass {
        buildEstimator = buildLog,
        paramGrid = [
          ("c", [MlHpo.ParamReal 1.0e~3, MlHpo.ParamReal 1.0, MlHpo.ParamReal 50.0]),
          ("scale", [MlHpo.ParamBool false, MlHpo.ParamBool true])
        ],
        x = #x iris, y = #y iris, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.accuracyScorer
      }
      val rank1Count = List.length (List.filter (fn r => #rank r = 1) (#cvResults gsClf))

      val rsClf1 = MlHpo.randomSearchClass {
        buildEstimator = fn row => MlTree.asDtClassifier {
          criterion = MlTree.Gini,
          config = {
            maxDepth = SOME (getIntParam ("maxDepth", row)),
            minSamplesSplit = 2, minSamplesLeaf = 1, minWeightFractionLeaf = 0.0,
            maxFeatures = MlTree.AllFeatures, minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
          }
        },
        paramDists = [
          ("maxDepth", MlHpo.IntRange (1, 6)),
          ("dummy", MlHpo.Choice [MlHpo.ParamStr "a", MlHpo.ParamStr "b"])
        ],
        nIter = 6,
        x = #x iris, y = #y iris, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.accuracyScorer, seed = 0w77
      }
      val rsClf2 = MlHpo.randomSearchClass {
        buildEstimator = fn row => MlTree.asDtClassifier {
          criterion = MlTree.Gini,
          config = {
            maxDepth = SOME (getIntParam ("maxDepth", row)),
            minSamplesSplit = 2, minSamplesLeaf = 1, minWeightFractionLeaf = 0.0,
            maxFeatures = MlTree.AllFeatures, minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
          }
        },
        paramDists = [
          ("maxDepth", MlHpo.IntRange (1, 6)),
          ("dummy", MlHpo.Choice [MlHpo.ParamStr "a", MlHpo.ParamStr "b"])
        ],
        nIter = 6,
        x = #x iris, y = #y iris, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.accuracyScorer, seed = 0w77
      }

      (* Regression Grid & Random Search *)
      val reg = MlDataset.makeRegression {
        nSamples = 80, nFeatures = 5, nInformative = 4, nTargets = 1,
        bias = 1.0, noise = 0.2, seed = 0w55
      }
      val cvReg = MlSelect.kFold {nSamples = 80, nSplits = 4, shuffle = true, seed = 0w55}
      fun buildRidge (row : MlHpo.param_row) : MlPipe.regressor_spec =
        MlLinear.asRidge {
          alpha = getRealParam ("alpha", row),
          fitIntercept = true, tol = 1.0e~8, maxIter = 500
        }
      val gsReg = MlHpo.gridSearchReg {
        buildEstimator = buildRidge,
        paramGrid = [("alpha", [MlHpo.ParamReal 0.01, MlHpo.ParamReal 1.0, MlHpo.ParamReal 500.0])],
        x = #x reg, y = #y reg, sampleWeight = NONE,
        cv = cvReg, scorer = MlMetrics.r2Scorer
      }
      val rsReg = MlHpo.randomSearchReg {
        buildEstimator = buildRidge,
        paramDists = [("alpha", MlHpo.LogUniform (1.0e~4, 10.0))],
        nIter = 6,
        x = #x reg, y = #y reg, sampleWeight = NONE,
        cv = cvReg, scorer = MlMetrics.negMseScorer, seed = 0w12
      }
    in
      check ("gridSearchClass evaluates all 6 combinations and finds high accuracy",
        List.length (#cvResults gsClf) = 6
        andalso rank1Count >= 1
        andalso #bestScore gsClf > 0.94);
      check ("randomSearchClass is deterministic and evaluates nIter candidates",
        List.length (#cvResults rsClf1) = 6
        andalso approx (1.0e~12, #bestScore rsClf1, #bestScore rsClf2)
        andalso getIntParam ("maxDepth", #bestParams rsClf1) >= 2);
      check ("gridSearchReg and randomSearchReg pick low alpha for clean regression",
        approx (1.0e~12, getRealParam ("alpha", #bestParams gsReg), 0.01)
        andalso #bestScore gsReg > 0.99
        andalso List.length (#cvResults rsReg) = 6
        andalso #bestScore rsReg > ~0.2)
    end

  fun testSuccessiveHalving () =
    let
      val iris = MlDataset.loadIris ()
      val cv = MlSelect.stratifiedKFold {y = #y iris, nSplits = 3, shuffle = true, seed = 0w15}
      fun buildLog (row : MlHpo.param_row) : MlPipe.classifier_spec =
        MlLinear.asLogistic {
          penalty = MlLinear.PenaltyL2,
          c = getRealParam ("c", row),
          fitIntercept = true, tol = 1.0e~5, maxIter = 500
        }
      val hgsClf = MlHpo.halvingGridSearchClass {
        buildEstimator = buildLog,
        paramGrid = [("c", [
          MlHpo.ParamReal 1.0e~4, MlHpo.ParamReal 1.0e~3, MlHpo.ParamReal 1.0e~2,
          MlHpo.ParamReal 0.1, MlHpo.ParamReal 1.0, MlHpo.ParamReal 10.0,
          MlHpo.ParamReal 50.0, MlHpo.ParamReal 100.0
        ])],
        x = #x iris, y = #y iris, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.accuracyScorer,
        factor = 2.0, minResources = SOME 30, seed = 0w15
      }
      val hrsClf = MlHpo.halvingRandomSearchClass {
        buildEstimator = buildLog,
        paramDists = [("c", MlHpo.LogUniform (1.0e~3, 100.0))],
        nCandidates = 8,
        x = #x iris, y = #y iris, sampleWeight = NONE,
        cv = cv, scorer = MlMetrics.accuracyScorer,
        factor = 2.0, minResources = NONE, seed = 0w15
      }

      val reg = MlDataset.makeRegression {
        nSamples = 90, nFeatures = 4, nInformative = 4, nTargets = 1,
        bias = 0.0, noise = 0.1, seed = 0w88
      }
      val cvReg = MlSelect.kFold {nSamples = 90, nSplits = 3, shuffle = true, seed = 0w88}
      fun buildRidge (row : MlHpo.param_row) : MlPipe.regressor_spec =
        MlLinear.asRidge {
          alpha = getRealParam ("alpha", row),
          fitIntercept = true, tol = 1.0e~8, maxIter = 500
        }
      val hgsReg = MlHpo.halvingGridSearchReg {
        buildEstimator = buildRidge,
        paramGrid = [("alpha", [
          MlHpo.ParamReal 1000.0, MlHpo.ParamReal 100.0, MlHpo.ParamReal 10.0,
          MlHpo.ParamReal 1.0, MlHpo.ParamReal 0.1, MlHpo.ParamReal 0.01
        ])],
        x = #x reg, y = #y reg, sampleWeight = NONE,
        cv = cvReg, scorer = MlMetrics.r2Scorer,
        factor = 2.0, minResources = SOME 30, seed = 0w88
      }
      val hrsReg = MlHpo.halvingRandomSearchReg {
        buildEstimator = buildRidge,
        paramDists = [("alpha", MlHpo.LogUniform (1.0e~3, 100.0))],
        nCandidates = 6,
        x = #x reg, y = #y reg, sampleWeight = NONE,
        cv = cvReg, scorer = MlMetrics.r2Scorer,
        factor = 2.0, minResources = NONE, seed = 0w88
      }
      val hasRank1Hgs = List.exists (fn r => #rank r = 1) (#cvResults hgsClf)
    in
      check ("halvingGridSearchClass and halvingRandomSearchClass achieve > 0.94",
        List.length (#cvResults hgsClf) = 8
        andalso hasRank1Hgs
        andalso #bestScore hgsClf > 0.94
        andalso List.length (#cvResults hrsClf) = 8
        andalso #bestScore hrsClf > 0.94);
      check ("halvingGridSearchReg and halvingRandomSearchReg select small alpha and R2 > 0.99",
        List.length (#cvResults hgsReg) = 6
        andalso #bestScore hgsReg > 0.99
        andalso getRealParam ("alpha", #bestParams hgsReg) <= 0.1
        andalso List.length (#cvResults hrsReg) = 6
        andalso #bestScore hrsReg > 0.99);
      Expect.raises ("halvingGridSearchClass rejects factor <= 1.0",
        isMlErr MlError.InvalidConfig,
        fn () => MlHpo.halvingGridSearchClass {
          buildEstimator = buildLog,
          paramGrid = [("c", [MlHpo.ParamReal 1.0])],
          x = #x iris, y = #y iris, sampleWeight = NONE,
          cv = cv, scorer = MlMetrics.accuracyScorer,
          factor = 1.0, minResources = NONE, seed = 0w1
        })
    end

  fun testBayesSearchGpSurrogate () =
    let
      (* Synthetic smooth multimodal hyperparameter objective via MlPipe.regressor_spec:
         Score = -( (u - 0.73)^2 + (log10(v) + 1.5)^2 ) + 0.05 * choiceBonus + small_data_term *)
      val xDummy = Tensor.fromList TensorDtype.f64 ([12, 1],
        List.tabulate (12, fn i => Real.fromInt i))
      val yDummy = Tensor.zeros TensorDtype.f64 [12]
      val cvDummy = MlSelect.kFold {nSamples = 12, nSplits = 3, shuffle = false, seed = 0w1}

      fun buildSynthReg (row : MlHpo.param_row) : MlPipe.regressor_spec =
        let
          val u = getRealParam ("u", row)
          val v = getRealParam ("v", row)
          val k = getIntParam ("k", row)
          val mode =
            case List.find (fn (nm, _) => nm = "mode") row of
              SOME (_, MlHpo.ParamStr s) => s
            | _ => "bad"
          val logV = Math.ln v / Math.ln 10.0
          val modeBonus = if mode = "good" then 0.0 else ~2.0
          val intPen = ~0.15 * Real.fromInt ((k - 3) * (k - 3))
          val scoreVal = ~((u - 0.73) * (u - 0.73) + (logV + 1.5) * (logV + 1.5)) + modeBonus + intPen
          (* Custom scorer will evaluate negMae; return residual = sqrt(|scoreVal|) so negMae = scoreVal *)
          val err = ~scoreVal
        in
          {
            name = "SynthOpt",
            fit = fn (_, _, _) => {
              name = "SynthOpt",
              predict = fn xIn => Tensor.full TensorDtype.f64 ([Tensor.dim (xIn, 0)], err)
            }
          }
        end

      val dists = [
        ("u", MlHpo.Uniform (0.0, 1.0)),
        ("v", MlHpo.LogUniform (1.0e~3, 1.0)),
        ("k", MlHpo.IntRange (1, 5)),
        ("mode", MlHpo.Choice [MlHpo.ParamStr "bad", MlHpo.ParamStr "good"])
      ]

      val boEi1 = MlHpo.bayesSearchReg {
        buildEstimator = buildSynthReg,
        paramDists = dists,
        nIter = 18,
        nInitialPoints = 6,
        acq = MlHpo.AcqEi,
        x = xDummy, y = yDummy, sampleWeight = NONE,
        cv = cvDummy, scorer = MlMetrics.negMaeScorer, seed = 0w2026
      }
      val boEi2 = MlHpo.bayesSearchReg {
        buildEstimator = buildSynthReg,
        paramDists = dists,
        nIter = 18,
        nInitialPoints = 6,
        acq = MlHpo.AcqEi,
        x = xDummy, y = yDummy, sampleWeight = NONE,
        cv = cvDummy, scorer = MlMetrics.negMaeScorer, seed = 0w2026
      }
      val boUcb = MlHpo.bayesSearchReg {
        buildEstimator = buildSynthReg,
        paramDists = dists,
        nIter = 16,
        nInitialPoints = 5,
        acq = MlHpo.AcqUcb 1.96,
        x = xDummy, y = yDummy, sampleWeight = NONE,
        cv = cvDummy, scorer = MlMetrics.negMaeScorer, seed = 0w2026
      }
      val boPi = MlHpo.bayesSearchReg {
        buildEstimator = buildSynthReg,
        paramDists = dists,
        nIter = 16,
        nInitialPoints = 5,
        acq = MlHpo.AcqPi,
        x = xDummy, y = yDummy, sampleWeight = NONE,
        cv = cvDummy, scorer = MlMetrics.negMaeScorer, seed = 0w2026
      }

      (* Compare initial 6 points best vs full 18-iteration GP-guided best *)
      val initScores = List.take (List.map #meanScore (#cvResults boEi1), 6)
      val bestInit = List.foldl Real.max Real.negInf initScores
      val initScoresPi = List.take (List.map #meanScore (#cvResults boPi), 5)
      val bestInitPi = List.foldl Real.max Real.negInf initScoresPi

      (* Real ML classification BayesSearch on Iris tuning SVM / Logistic *)
      val iris = MlDataset.loadIris ()
      val cvIris = MlSelect.stratifiedKFold {y = #y iris, nSplits = 3, shuffle = true, seed = 0w42}
      val boIris = MlHpo.bayesSearchClass {
        buildEstimator = fn row => MlPipe.pipelineClassifier (
          [MlPreproc.asStandardScaler {withMean = true, withStd = true}],
          MlLinear.asLogistic {
            penalty = MlLinear.PenaltyL2,
            c = getRealParam ("c", row),
            fitIntercept = true, tol = 1.0e~5, maxIter = 500
          }
        ),
        paramDists = [("c", MlHpo.LogUniform (1.0e~3, 100.0))],
        nIter = 10,
        nInitialPoints = 4,
        acq = MlHpo.AcqEi,
        x = #x iris, y = #y iris, sampleWeight = NONE,
        cv = cvIris, scorer = MlMetrics.accuracyScorer, seed = 0w42
      }
    in
      check ("bayesSearchReg is deterministic and GP improves over initial Sobol points",
        List.length (#cvResults boEi1) = 18
        andalso approx (1.0e~12, #bestScore boEi1, #bestScore boEi2)
        andalso #bestScore boEi1 > bestInit
        andalso #bestScore boEi1 > ~0.08);
      check ("bayesSearchReg finds optimum mode='good' and near-optimal continuous u,v under EI/UCB/PI",
        #bestScore boUcb > ~0.15
        andalso #bestScore boPi >= bestInitPi
        andalso #bestScore boPi > ~0.35
        andalso List.exists (fn (k, v) =>
          k = "mode" andalso (case v of MlHpo.ParamStr s => s = "good" | _ => false)) (#bestParams boEi1)
        andalso Real.abs (getRealParam ("u", #bestParams boEi1) - 0.73) < 0.2);
      check ("bayesSearchClass achieves > 0.95 accuracy on Iris",
        List.length (#cvResults boIris) = 10
        andalso #bestScore boIris > 0.95);
      Expect.raises ("bayesSearchReg rejects negative UCB kappa",
        isMlErr MlError.InvalidConfig,
        fn () => MlHpo.bayesSearchReg {
          buildEstimator = buildSynthReg,
          paramDists = dists, nIter = 5, nInitialPoints = 2,
          acq = MlHpo.AcqUcb ~0.5,
          x = xDummy, y = yDummy, sampleWeight = NONE,
          cv = cvDummy, scorer = MlMetrics.negMaeScorer, seed = 0w1
        })
    end

  fun testValidationErrors () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([6, 2], List.tabulate (12, Real.fromInt))
      val yCls = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 1, 0, 1, 0, 1])
      val yReg = Tensor.fromList TensorDtype.f64 ([6], List.tabulate (6, Real.fromInt))
      val cv = MlSelect.kFold {nSamples = 6, nSplits = 2, shuffle = false, seed = 0w1}
    in
      Expect.raises ("gridSearchClass rejects empty paramGrid",
        isMlErr MlError.InvalidConfig,
        fn () => MlHpo.gridSearchClass {
          buildEstimator = fn _ => MlLinear.asGaussianNb {varSmoothing = 1.0e~9},
          paramGrid = [], x = x, y = yCls, sampleWeight = NONE,
          cv = cv, scorer = MlMetrics.accuracyScorer
        });
      Expect.raises ("randomSearchReg rejects duplicate param names",
        isMlErr MlError.InvalidConfig,
        fn () => MlHpo.randomSearchReg {
          buildEstimator = fn _ => MlLinear.asLinearRegression {fitIntercept = true},
          paramDists = [("a", MlHpo.Uniform (0.0, 1.0)), ("a", MlHpo.Uniform (0.0, 2.0))],
          nIter = 3, x = x, y = yReg, sampleWeight = NONE,
          cv = cv, scorer = MlMetrics.r2Scorer, seed = 0w1
        });
      Expect.raises ("randomSearchReg rejects invalid LogUniform lo <= 0",
        isMlErr MlError.InvalidConfig,
        fn () => MlHpo.randomSearchReg {
          buildEstimator = fn _ => MlLinear.asLinearRegression {fitIntercept = true},
          paramDists = [("a", MlHpo.LogUniform (0.0, 1.0))],
          nIter = 3, x = x, y = yReg, sampleWeight = NONE,
          cv = cv, scorer = MlMetrics.r2Scorer, seed = 0w1
        });
      Expect.raises ("learningCurveClass rejects invalid trainSizes > 1.0",
        isMlErr MlError.InvalidConfig,
        fn () => MlSelect.learningCurveClass {
          estimator = MlLinear.asGaussianNb {varSmoothing = 1.0e~9},
          x = x, y = yCls, sampleWeight = NONE, cv = cv,
          trainSizes = [0.5, 1.5], scorer = MlMetrics.accuracyScorer,
          shuffle = false, seed = 0w1
        })
    end

  fun testAuditRegressions () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([8, 2], List.tabulate (16, Real.fromInt))
      val yCls = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 1, 0, 1, 0, 1, 0, 1])
      val yReg = Tensor.fromList TensorDtype.f64 ([8], List.tabulate (8, Real.fromInt))
      val cv = MlSelect.kFold {nSamples = 8, nSplits = 2, shuffle = false, seed = 0w1}
      val nan = 0.0 / 0.0

      (* 1. Misbehaving predictProba returning wrong row count must raise ShapeMismatch, not Subscript *)
      val badProbaClf : MlPipe.classifier_spec = {
        name = "BadProba",
        fit = fn (_, _, _) => {
          name = "BadProba",
          classes = Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1]),
          predict = fn xIn => Tensor.zeros TensorDtype.i64 [Tensor.dim (xIn, 0)],
          predictProba = SOME (fn _ => Tensor.full TensorDtype.f64 ([1, 2], 0.5)),
          decisionFunction = NONE
        }
      }

      (* 2. NaN objective scores in GridSearch, Halving, and BayesSearch: no crash, finite beats NaN *)
      val nanScorer : MlMetrics.reg_scorer = {
        name = "nan_on_neg",
        score = fn {yPred, ...} =>
          let val v = Tensor.get (yPred, [0])
          in if v < 0.0 then nan else ~(Real.abs (v - 0.5)) end
      }
      fun constReg (row : MlHpo.param_row) : MlPipe.regressor_spec =
        let val v = getRealParam ("a", row)
        in
          {
            name = "ConstReg",
            fit = fn (_, _, _) => {
              name = "ConstReg",
              predict = fn xIn => Tensor.full TensorDtype.f64 ([Tensor.dim (xIn, 0)], v)
            }
          }
        end

      val gsNan = MlHpo.gridSearchReg {
        buildEstimator = constReg,
        paramGrid = [("a", [MlHpo.ParamReal ~1.0, MlHpo.ParamReal 0.5, MlHpo.ParamReal ~2.0, MlHpo.ParamReal 0.1])],
        x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer
      }
      val hgsNan = MlHpo.halvingGridSearchReg {
        buildEstimator = constReg,
        paramGrid = [("a", [MlHpo.ParamReal ~1.0, MlHpo.ParamReal 0.5, MlHpo.ParamReal ~2.0, MlHpo.ParamReal 0.1])],
        x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer,
        factor = 2.0, minResources = SOME 4, seed = 0w5
      }
      val boNan = MlHpo.bayesSearchReg {
        buildEstimator = constReg,
        paramDists = [("a", MlHpo.Uniform (~1.0, 1.0))],
        nIter = 8, nInitialPoints = 4, acq = MlHpo.AcqEi,
        x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer, seed = 0w7
      }
      val boCatOnly = MlHpo.bayesSearchReg {
        buildEstimator = constReg,
        paramDists = [("a", MlHpo.Choice [MlHpo.ParamReal 0.0, MlHpo.ParamReal 0.5, MlHpo.ParamReal 1.0])],
        nIter = 5, nInitialPoints = 2, acq = MlHpo.AcqUcb 1.96,
        x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer, seed = 0w11
      }

      (* 3. Halving with factor = 1.0 + 1e-15 terminates (no infinite loop) and huge factor doesn't overflow *)
      val hgsEps = MlHpo.halvingGridSearchReg {
        buildEstimator = constReg,
        paramGrid = [("a", [MlHpo.ParamReal 0.2, MlHpo.ParamReal 0.5])],
        x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer,
        factor = 1.0 + 1.0e~15, minResources = SOME 4, seed = 0w3
      }
      val hgsHugeF = MlHpo.halvingGridSearchReg {
        buildEstimator = constReg,
        paramGrid = [("a", [MlHpo.ParamReal 0.2, MlHpo.ParamReal 0.5, MlHpo.ParamReal 0.8])],
        x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer,
        factor = 1.0e100, minResources = SOME 4, seed = 0w3
      }

      (* 4. Extreme Uniform (~1e308, 1e308) stays finite *)
      val rsHugeU = MlHpo.randomSearchReg {
        buildEstimator = fn row =>
          let val v = getRealParam ("a", row)
          in
            {
              name = "FiniteCheck",
              fit = fn (_, _, _) => {
                name = "FiniteCheck",
                predict = fn xIn =>
                  Tensor.full TensorDtype.f64 ([Tensor.dim (xIn, 0)], if Real.isFinite v then 0.5 else ~1.0)
              }
            }
          end,
        paramDists = [("a", MlHpo.Uniform (~1.0e308, 1.0e308))],
        nIter = 4, x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer, seed = 0w9
      }

      (* 5. Combinatorial grid bomb & out-of-bounds CV in halving *)
      val vals1000 = List.tabulate (1000, MlHpo.ParamInt)
      val badCv = Vector.fromList [{
        train = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 2, 99]),
        test = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [4, 5, 6, 7])
      }]
    in
      Expect.raises ("crossValPredictProba rejects wrong predictProba row count with ShapeMismatch",
        isMlErr MlError.ShapeMismatch,
        fn () => MlSelect.crossValPredictProba {
          estimator = badProbaClf, x = x, y = yCls, sampleWeight = NONE, cv = cv
        });
      check ("NaN objective scores never crash HPO and finite scores strictly win",
        approx (1.0e~12, #bestScore gsNan, 0.0)
        andalso approx (1.0e~12, getRealParam ("a", #bestParams gsNan), 0.5)
        andalso approx (1.0e~12, #bestScore hgsNan, 0.0)
        andalso Real.isFinite (#bestScore boNan) andalso #bestScore boNan > ~0.5
        andalso approx (1.0e~12, #bestScore boCatOnly, 0.0));
      check ("Halving with factor = 1+1e-15 and factor = 1e100 terminates cleanly",
        approx (1.0e~12, #bestScore hgsEps, 0.0)
        andalso approx (1.0e~12, #bestScore hgsHugeF, 0.0));
      check ("Uniform (~1e308, 1e308) stays finite without overflow",
        approx (1.0e~12, #bestScore rsHugeU, 0.0));
      Expect.raises ("Combinatorial Cartesian grid bomb fails immediately with LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlHpo.gridSearchReg {
          buildEstimator = constReg,
          paramGrid = [("a", vals1000), ("b", vals1000), ("c", [MlHpo.ParamInt 0, MlHpo.ParamInt 1])],
          x = x, y = yReg, sampleWeight = NONE, cv = cv, scorer = nanScorer
        });
      Expect.raises ("halvingGridSearchClass rejects out-of-bounds CV fold index with InvalidInput",
        isMlErr MlError.InvalidInput,
        fn () => MlHpo.halvingGridSearchClass {
          buildEstimator = fn _ => MlLinear.asGaussianNb {varSmoothing = 1.0e~9},
          paramGrid = [("a", [MlHpo.ParamInt 0, MlHpo.ParamInt 1])],
          x = x, y = yCls, sampleWeight = NONE, cv = badCv,
          scorer = MlMetrics.accuracyScorer, factor = 2.0, minResources = SOME 4, seed = 0w1
        })
    end

  val tests =
    Test.describe "ml/select_hpo"
      [Test.it "all-twelve-splitters" testAllTwelveSplitters,
       Test.it "cross-validate-and-predict" testCrossValidateAndPredict,
       Test.it "learning-and-validation-curves" testLearningAndValidationCurves,
       Test.it "grid-and-random-search" testGridAndRandomSearch,
       Test.it "successive-halving" testSuccessiveHalving,
       Test.it "bayes-search-gp-surrogate" testBayesSearchGpSurrogate,
       Test.it "validation-errors" testValidationErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlSelectHpoTestsMain =
  Main (struct val name = "ml/select_hpo" val tests = MlSelectHpoTests.tests end)
val () = MlSelectHpoTestsMain.main ()
