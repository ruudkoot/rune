(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlTree (CART classification/regression, CCP pruning,
   Random Forest, Extra-Trees, AdaBoost, from*Spec validation, and MlPipe adapters). *)
structure MlTreeTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun isNonDecreasing (t : Tensor.f64) : bool =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous t)
      val n = RealVector.length rv
      fun lp i =
        if i >= n then true
        else RealVector.sub (rv, i) >= RealVector.sub (rv, i - 1) - 1.0e~12 andalso lp (i + 1)
    in
      lp 1
    end

  fun rowsSumToOne (p : Tensor.f64) : bool =
    case Tensor.shape p of
      [m, k] =>
        let
          val rv = Tensor.toRealVector (Tensor.contiguous p)
          fun chkRow r =
            if r >= m then true
            else
              let
                fun sumC (c, s) =
                  if c >= k then s
                  else
                    let val v = RealVector.sub (rv, r * k + c)
                    in
                      if not (Real.isFinite v) orelse v < ~1.0e~15 then ~1.0
                      else sumC (c + 1, s + v)
                    end
                val s = sumC (0, 0.0)
              in
                approx (1.0e~11, s, 1.0) andalso chkRow (r + 1)
              end
        in
          chkRow 0
        end
    | _ => false

  fun testConfigAndValidationErrors () =
    let
      val xSmall = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        0.0, 1.0,
        1.0, 0.0,
        1.0, 1.0
      ])
      val yCls = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 1, 0])
      val yReg = Tensor.fromList TensorDtype.f64 ([4], [0.0, 1.0, 1.0, 2.0])
      val yNeg = Tensor.fromList TensorDtype.f64 ([4], [1.0, ~0.5, 2.0, 3.0])
      val nan = 0.0 / 0.0
      val xNan = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, nan, 2.0, 3.0])
      val cfgBadDepth = {
        maxDepth = SOME ~1, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
      }
      val cfgTooDeep = {
        maxDepth = SOME 100, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
      }
      val cfgOobNoBoot = {
        nEstimators = 5, tree = MlTree.defaultTreeConfig,
        bootstrap = false, oobScore = true, maxSamples = NONE
      }
      val dt = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
        {x = xSmall, y = yCls, sampleWeight = NONE}
    in
      Expect.raises ("negative maxDepth raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlTree.fitDtClassifier {criterion = MlTree.Gini, config = cfgBadDepth}
          {x = xSmall, y = yCls, sampleWeight = NONE});
      Expect.raises ("maxDepth > maxTreeDepth raises LimitExceeded",
        isMlErr MlError.LimitExceeded,
        fn () => MlTree.fitDtClassifier {criterion = MlTree.Gini, config = cfgTooDeep}
          {x = xSmall, y = yCls, sampleWeight = NONE});
      Expect.raises ("oobScore with bootstrap=false raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlTree.fitRfClassifier {criterion = MlTree.Gini, config = cfgOobNoBoot} (xSmall, yCls));
      Expect.raises ("PoissonCrit rejects negative y",
        isMlErr MlError.InvalidInput,
        fn () => MlTree.fitDtRegressor {criterion = MlTree.PoissonCrit, config = MlTree.defaultTreeConfig}
          {x = xSmall, y = yNeg, sampleWeight = NONE});
      Expect.raises ("fitDtClassifier rejects NaN in x",
        isMlErr MlError.NonFiniteInput,
        fn () => MlTree.fitDtClassifier {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
          {x = xNan, y = Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1]), sampleWeight = NONE});
      Expect.raises ("predictDtClassifier rejects wrong feature count",
        isMlErr MlError.ShapeMismatch,
        fn () => MlTree.predictDtClassifier dt (Tensor.zeros TensorDtype.f64 [2, 3]));
      Expect.raises ("AdaBoostRegressor invalid loss raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlTree.fitAdaBoostRegressor
          {nEstimators = 5, learningRate = 1.0, maxDepth = 1, loss = "huber", seed = 0w1}
          (xSmall, yReg))
    end

  fun testDecisionTreeClassifier () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris

      val dtGini = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
      val dtEnt = MlTree.fitDtClassifier
        {criterion = MlTree.Entropy, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
      val dtLog = MlTree.fitDtClassifier
        {criterion = MlTree.LogLossCrit, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}

      val probaG = MlTree.predictProbaDt dtGini x
      val predG = MlTree.predictDtClassifier dtGini x
      val accG = MlMetrics.accuracy {yTrue = y, yPred = predG, sampleWeight = NONE}
      val accE = MlMetrics.accuracy {yTrue = y, yPred = MlTree.predictDtClassifier dtEnt x, sampleWeight = NONE}
      val accL = MlMetrics.accuracy {yTrue = y, yPred = MlTree.predictDtClassifier dtLog x, sampleWeight = NONE}

      val infoG = MlTree.dtClassifierTree dtGini
      val impG = MlTree.dtClassifierImportances dtGini
      val impSum = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} impG)

      (* Irrelevant features should receive 0.0 importance on deterministic axis threshold *)
      val xSynth = Tensor.fromList TensorDtype.f64 ([6, 3], [
        1.0, 10.0, 5.0,
        2.0, 20.0, 6.0,
        3.0, 30.0, 7.0,
        8.0, 10.0, 5.0,
        9.0, 20.0, 6.0,
        10.0, 30.0, 7.0
      ])
      val ySynth = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      val dtSynth = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
        {x = xSynth, y = ySynth, sampleWeight = NONE}
      val impSynth = MlTree.dtClassifierImportances dtSynth

      (* Sample weights test: conflicting points at identical x *)
      val xW = Tensor.fromList TensorDtype.f64 ([4, 1], [0.0, 0.0, 1.0, 1.0])
      val yW = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 0, 1])
      val wHeavy = Tensor.fromList TensorDtype.f64 ([4], [10.0, 1.0, 1.0, 10.0])
      val dtWeighted = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
        {x = xW, y = yW, sampleWeight = SOME wHeavy}
      val predWeighted = MlTree.predictDtClassifier dtWeighted (Tensor.fromList TensorDtype.f64 ([2, 1], [0.0, 1.0]))

      (* CCP pruning path and ccpAlpha pruning *)
      val path = MlTree.ccpPruningPathClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig} (x, y)
      val cfgPruned = {
        maxDepth = NONE, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.1, seed = 0w42
      }
      val dtPruned = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = cfgPruned}
        {x = x, y = y, sampleWeight = NONE}
      val nUnpruned = Vector.length (#feature (#tree infoG))
      val nPruned = Vector.length (#feature (#tree (MlTree.dtClassifierTree dtPruned)))

      (* Round-trip fromDtClassifierSpec *)
      val dtRound = MlTree.fromDtClassifierSpec infoG
      val predRound = MlTree.predictDtClassifier dtRound x

      (* Deterministic seed tie-breaking check *)
      val dtEnt2 = MlTree.fitDtClassifier
        {criterion = MlTree.Entropy, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
    in
      check ("DT Gini/Entropy/LogLoss fit Iris perfectly",
        approx (1.0e~12, accG, 1.0)
        andalso approx (1.0e~12, accE, 1.0)
        andalso approx (1.0e~12, accL, 1.0));
      check ("predictProbaDt sums to 1 and dtClassifierImportances sums to 1",
        rowsSumToOne probaG
        andalso Tensor.shape impG = [4]
        andalso approx (1.0e~12, impSum, 1.0)
        andalso Vector.sub (#nNodeSamples (#tree infoG), 0) = 150
        andalso approx (1.0e~12, RealVector.sub (#weightedSamples (#tree infoG), 0), 150.0));
      check ("irrelevant features have zero importance on clean split",
        approx (1.0e~12, Tensor.get (impSynth, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (impSynth, [1]), 0.0)
        andalso approx (1.0e~12, Tensor.get (impSynth, [2]), 0.0));
      check ("sampleWeight steers split and leaf label",
        Tensor.toList predWeighted = [Int64.fromInt 0, Int64.fromInt 1]);
      check ("CCP pruning path is monotonic and ccpAlpha reduces tree size",
        isNonDecreasing (#ccpAlphas path)
        andalso isNonDecreasing (#impurities path)
        andalso approx (1.0e~12, Tensor.get (#ccpAlphas path, [0]), 0.0)
        andalso nPruned < nUnpruned andalso nPruned >= 3);
      check ("fromDtClassifierSpec round-trip and seed determinism",
        Tensor.toList predRound = Tensor.toList predG
        andalso #feature (#tree (MlTree.dtClassifierTree dtEnt))
                = #feature (#tree (MlTree.dtClassifierTree dtEnt2)))
    end

  fun testDecisionTreeRegressor () =
    let
      val reg = MlDataset.makeFriedman1 {nSamples = 120, nFeatures = 6, noise = 0.05, seed = 0w11}
      val x = #x reg
      val y = #y reg
      val dtMse = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
      val dtFr = MlTree.fitDtRegressor
        {criterion = MlTree.FriedmanMse, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
      val dtMae = MlTree.fitDtRegressor
        {criterion = MlTree.AbsoluteError, config = MlTree.defaultTreeConfig}
        {x = x, y = y, sampleWeight = NONE}
      val r2Mse = MlMetrics.r2 {yTrue = y, yPred = MlTree.predictDtRegressor dtMse x, sampleWeight = NONE}
      val r2Fr = MlMetrics.r2 {yTrue = y, yPred = MlTree.predictDtRegressor dtFr x, sampleWeight = NONE}
      val r2Mae = MlMetrics.r2 {yTrue = y, yPred = MlTree.predictDtRegressor dtMae x, sampleWeight = NONE}

      (* Exact weighted median check on depth-0 AbsoluteError stump *)
      val xStump = Tensor.fromList TensorDtype.f64 ([5, 1], [1.0, 2.0, 3.0, 4.0, 5.0])
      val ySkew = Tensor.fromList TensorDtype.f64 ([5], [1.0, 2.0, 3.0, 4.0, 100.0])
      val cfgDepth0 = {
        maxDepth = SOME 0, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w1
      }
      val dtMed = MlTree.fitDtRegressor
        {criterion = MlTree.AbsoluteError, config = cfgDepth0}
        {x = xStump, y = ySkew, sampleWeight = NONE}
      val predMed = MlTree.predictDtRegressor dtMed (Tensor.fromList TensorDtype.f64 ([1, 1], [2.5]))

      (* PoissonCrit on non-negative count targets *)
      val xPois = Tensor.fromList TensorDtype.f64 ([8, 1], [0.0, 0.2, 0.4, 0.6, 2.0, 2.2, 2.4, 2.6])
      val yPois = Tensor.fromList TensorDtype.f64 ([8], [0.0, 1.0, 1.0, 2.0, 10.0, 12.0, 11.0, 13.0])
      val dtPois = MlTree.fitDtRegressor
        {criterion = MlTree.PoissonCrit, config = MlTree.defaultTreeConfig}
        {x = xPois, y = yPois, sampleWeight = NONE}
      val r2Pois = MlMetrics.r2 {yTrue = yPois, yPred = MlTree.predictDtRegressor dtPois xPois, sampleWeight = NONE}

      (* CCP path + pruning + round-trip *)
      val pathR = MlTree.ccpPruningPathRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig} (x, y)
      val cfgPruneR = {
        maxDepth = NONE, minSamplesSplit = 2, minSamplesLeaf = 1,
        minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
        minImpurityDecrease = 0.0, ccpAlpha = 1.0, seed = 0w11
      }
      val dtPrunedR = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError, config = cfgPruneR}
        {x = x, y = y, sampleWeight = NONE}
      val infoR = MlTree.dtRegressorTree dtMse
      val dtRoundR = MlTree.fromDtRegressorSpec infoR
      val impR = MlTree.dtRegressorImportances dtMse
    in
      check ("DT Regressor MSE/FriedmanMse/MAE fit Friedman1",
        approx (1.0e~12, r2Mse, 1.0)
        andalso approx (1.0e~12, r2Fr, 1.0)
        andalso approx (1.0e~12, r2Mae, 1.0));
      check ("AbsoluteError depth-0 stump predicts exact median (3.0)",
        approx (1.0e~12, Tensor.get (predMed, [0]), 3.0));
      check ("PoissonCrit fits non-negative count targets", r2Pois > 0.99);
      check ("DT Regressor CCP pruning path, importances, and round-trip",
        isNonDecreasing (#ccpAlphas pathR)
        andalso isNonDecreasing (#impurities pathR)
        andalso Vector.length (#feature (#tree (MlTree.dtRegressorTree dtPrunedR)))
                < Vector.length (#feature (#tree infoR))
        andalso approx (1.0e~12, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} impR), 1.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlTree.predictDtRegressor dtMse x, MlTree.predictDtRegressor dtRoundR x))
    end

  fun testRandomForestAndExtraTrees () =
    let
      val wine = MlDataset.loadWine ()
      val rfCfg = {
        nEstimators = 25,
        tree = {
          maxDepth = SOME 8, minSamplesSplit = 2, minSamplesLeaf = 1,
          minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
          minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w77
        },
        bootstrap = true,
        oobScore = true,
        maxSamples = NONE
      }
      val rfClf = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = rfCfg} (#x wine, #y wine)
      val rfProba = MlTree.predictProbaRf rfClf (#x wine)
      val rfAcc = MlMetrics.accuracy {yTrue = #y wine, yPred = MlTree.predictRfClassifier rfClf (#x wine), sampleWeight = NONE}
      val rfOob = MlTree.rfClassifierOobScore rfClf
      val rfImp = MlTree.rfClassifierImportances rfClf
      val rfInfo = MlTree.rfClassifierTrees rfClf
      val rfRound = MlTree.fromRfClassifierSpec {
        classes = #classes rfInfo, nFeatures = #nFeatures rfInfo,
        trees = #trees rfInfo, oobScore = rfOob
      }

      val reg = MlDataset.makeFriedman1 {nSamples = 150, nFeatures = 8, noise = 0.2, seed = 0w55}
      val rfRegCfg = {
        nEstimators = 25,
        tree = {
          maxDepth = SOME 10, minSamplesSplit = 2, minSamplesLeaf = 1,
          minWeightFractionLeaf = 0.0, maxFeatures = MlTree.FractionFeatures 0.5,
          minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w88
        },
        bootstrap = true,
        oobScore = true,
        maxSamples = SOME 0.9
      }
      val rfReg = MlTree.fitRfRegressor {criterion = MlTree.SquaredError, config = rfRegCfg} (#x reg, #y reg)
      val rfR2 = MlMetrics.r2 {yTrue = #y reg, yPred = MlTree.predictRfRegressor rfReg (#x reg), sampleWeight = NONE}
      val rfRegOob = MlTree.rfRegressorOobScore rfReg
      val rfRegImp = MlTree.rfRegressorImportances rfReg
      val rfRegRound = MlTree.fromRfRegressorSpec {
        nFeatures = #nFeatures (MlTree.rfRegressorTrees rfReg),
        trees = #trees (MlTree.rfRegressorTrees rfReg),
        oobScore = rfRegOob
      }

      (* ExtraTrees classifier & regressor *)
      val etCfg = {
        nEstimators = 25,
        tree = {
          maxDepth = SOME 10, minSamplesSplit = 2, minSamplesLeaf = 1,
          minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
          minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w99
        },
        bootstrap = false,
        oobScore = false,
        maxSamples = NONE
      }
      val etClf = MlTree.fitEtClassifier {criterion = MlTree.Entropy, config = etCfg} (#x wine, #y wine)
      val etAcc = MlMetrics.accuracy {yTrue = #y wine, yPred = MlTree.predictEtClassifier etClf (#x wine), sampleWeight = NONE}
      val etProba = MlTree.predictProbaEt etClf (#x wine)
      val etInfo = MlTree.etClassifierTrees etClf
      val etRound = MlTree.fromEtClassifierSpec etInfo

      val etReg = MlTree.fitEtRegressor {criterion = MlTree.SquaredError, config = etCfg} (#x reg, #y reg)
      val etR2 = MlMetrics.r2 {yTrue = #y reg, yPred = MlTree.predictEtRegressor etReg (#x reg), sampleWeight = NONE}
      val etRegRound = MlTree.fromEtRegressorSpec (MlTree.etRegressorTrees etReg)
    in
      check ("RandomForestClassifier on Wine achieves high train & OOB accuracy",
        rfAcc > 0.98
        andalso rowsSumToOne rfProba
        andalso (case rfOob of SOME s => s > 0.90 | NONE => false)
        andalso approx (1.0e~12, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} rfImp), 1.0)
        andalso Tensor.toList (MlTree.predictRfClassifier rfClf (#x wine))
                = Tensor.toList (MlTree.predictRfClassifier rfRound (#x wine)));
      check ("RandomForestRegressor on Friedman1 achieves high R2, OOB, and ranks informative features",
        rfR2 > 0.90
        andalso (case rfRegOob of SOME s => s > 0.55 | NONE => false)
        andalso approx (1.0e~12, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} rfRegImp), 1.0)
        andalso Tensor.get (rfRegImp, [3]) > Tensor.get (rfRegImp, [7])
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlTree.predictRfRegressor rfReg (#x reg), MlTree.predictRfRegressor rfRegRound (#x reg)));
      check ("ExtraTreesClassifier and ExtraTreesRegressor fit and round-trip",
        etAcc > 0.98
        andalso rowsSumToOne etProba
        andalso approx (1.0e~12, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (MlTree.etClassifierImportances etClf)), 1.0)
        andalso Tensor.toList (MlTree.predictEtClassifier etClf (#x wine))
                = Tensor.toList (MlTree.predictEtClassifier etRound (#x wine))
        andalso etR2 > 0.85
        andalso approx (1.0e~12, Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (MlTree.etRegressorImportances etReg)), 1.0)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlTree.predictEtRegressor etReg (#x reg), MlTree.predictEtRegressor etRegRound (#x reg)))
    end

  fun testAdaBoostAndSpecValidation () =
    let
      val moons = MlDataset.makeMoons {nSamples = 120, noise = 0.12, shuffle = true, seed = 0w31}
      val adaCfg = {nEstimators = 30, learningRate = 0.8, maxDepth = 1, seed = 0w31}
      val adaClf = MlTree.fitAdaBoostClassifier adaCfg (#x moons, #y moons)
      val adaPred = MlTree.predictAdaBoostClassifier adaClf (#x moons)
      val adaProba = MlTree.predictProbaAdaBoost adaClf (#x moons)
      val adaAcc = MlMetrics.accuracy {yTrue = #y moons, yPred = adaPred, sampleWeight = NONE}
      val adaInfo = MlTree.adaBoostClassifierInfo adaClf
      val adaRound = MlTree.fromAdaBoostClassifierSpec adaInfo

      (* Multiclass AdaBoost on Iris *)
      val iris = MlDataset.loadIris ()
      val adaIris = MlTree.fitAdaBoostClassifier
        {nEstimators = 40, learningRate = 1.0, maxDepth = 1, seed = 0w42}
        (#x iris, #y iris)
      val adaIrisAcc = MlMetrics.accuracy {
        yTrue = #y iris, yPred = MlTree.predictAdaBoostClassifier adaIris (#x iris), sampleWeight = NONE
      }

      (* AdaBoostRegressor across linear, square, exponential *)
      val reg = MlDataset.makeFriedman1 {nSamples = 100, nFeatures = 5, noise = 0.1, seed = 0w21}
      val dtSingle3 = MlTree.fitDtRegressor {
        criterion = MlTree.SquaredError,
        config = {
          maxDepth = SOME 3, minSamplesSplit = 2, minSamplesLeaf = 1,
          minWeightFractionLeaf = 0.0, maxFeatures = MlTree.AllFeatures,
          minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w21
        }
      } {x = #x reg, y = #y reg, sampleWeight = NONE}
      val r2Single3 = MlMetrics.r2 {
        yTrue = #y reg, yPred = MlTree.predictDtRegressor dtSingle3 (#x reg), sampleWeight = NONE
      }
      val adaRegLin = MlTree.fitAdaBoostRegressor
        {nEstimators = 30, learningRate = 0.8, maxDepth = 3, loss = "linear", seed = 0w21}
        (#x reg, #y reg)
      val adaRegSq = MlTree.fitAdaBoostRegressor
        {nEstimators = 30, learningRate = 0.8, maxDepth = 3, loss = "square", seed = 0w21}
        (#x reg, #y reg)
      val adaRegExp = MlTree.fitAdaBoostRegressor
        {nEstimators = 30, learningRate = 0.8, maxDepth = 3, loss = "exponential", seed = 0w21}
        (#x reg, #y reg)
      val adaRegD4 = MlTree.fitAdaBoostRegressor
        {nEstimators = 40, learningRate = 0.8, maxDepth = 4, loss = "exponential", seed = 0w21}
        (#x reg, #y reg)
      val r2Lin = MlMetrics.r2 {yTrue = #y reg, yPred = MlTree.predictAdaBoostRegressor adaRegLin (#x reg), sampleWeight = NONE}
      val r2Sq = MlMetrics.r2 {yTrue = #y reg, yPred = MlTree.predictAdaBoostRegressor adaRegSq (#x reg), sampleWeight = NONE}
      val r2Exp = MlMetrics.r2 {yTrue = #y reg, yPred = MlTree.predictAdaBoostRegressor adaRegExp (#x reg), sampleWeight = NONE}
      val r2D4 = MlMetrics.r2 {yTrue = #y reg, yPred = MlTree.predictAdaBoostRegressor adaRegD4 (#x reg), sampleWeight = NONE}
      val adaRegInfo = MlTree.adaBoostRegressorInfo adaRegLin
      val adaRegRound = MlTree.fromAdaBoostRegressorSpec adaRegInfo

      (* Single-class classifier and constant-target regressor edge cases *)
      val xOne = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val yOneCls = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [7, 7, 7])
      val yConstReg = Tensor.fromList TensorDtype.f64 ([3], [5.5, 5.5, 5.5])
      val adaOne = MlTree.fitAdaBoostClassifier adaCfg (xOne, yOneCls)
      val adaConst = MlTree.fitAdaBoostRegressor
        {nEstimators = 10, learningRate = 1.0, maxDepth = 2, loss = "linear", seed = 0w1}
        (xOne, yConstReg)

      (* Adversarial from*Spec validation checks *)
      val cyclicTree : MlTree.cart_tree = {
        feature = Vector.fromList [0],
        threshold = RealVector.fromList [0.5],
        leftChild = Vector.fromList [0],
        rightChild = Vector.fromList [0],
        impurity = RealVector.fromList [0.5],
        nNodeSamples = Vector.fromList [10],
        weightedSamples = RealVector.fromList [10.0],
        value = Tensor.ones TensorDtype.f64 [1, 1]
      }
      val dagTree : MlTree.cart_tree = {
        feature = Vector.fromList [0, ~2],
        threshold = RealVector.fromList [0.5, 0.0],
        leftChild = Vector.fromList [1, ~1],
        rightChild = Vector.fromList [1, ~1],
        impurity = RealVector.fromList [0.5, 0.0],
        nNodeSamples = Vector.fromList [10, 5],
        weightedSamples = RealVector.fromList [10.0, 5.0],
        value = Tensor.ones TensorDtype.f64 [2, 1]
      }
      val badFeatTree : MlTree.cart_tree = {
        feature = Vector.fromList [2, ~2, ~2],
        threshold = RealVector.fromList [0.5, 0.0, 0.0],
        leftChild = Vector.fromList [1, ~1, ~1],
        rightChild = Vector.fromList [2, ~1, ~1],
        impurity = RealVector.fromList [0.5, 0.0, 0.0],
        nNodeSamples = Vector.fromList [10, 5, 5],
        weightedSamples = RealVector.fromList [10.0, 5.0, 5.0],
        value = Tensor.ones TensorDtype.f64 [3, 1]
      }
      val validLeaf : MlTree.cart_tree = {
        feature = Vector.fromList [~2],
        threshold = RealVector.fromList [0.0],
        leftChild = Vector.fromList [~1],
        rightChild = Vector.fromList [~1],
        impurity = RealVector.fromList [0.0],
        nNodeSamples = Vector.fromList [5],
        weightedSamples = RealVector.fromList [5.0],
        value = Tensor.ones TensorDtype.f64 [1, 1]
      }
    in
      check ("AdaBoostClassifier achieves strong accuracy on Moons & Iris and round-trips",
        adaAcc > 0.88
        andalso adaIrisAcc > 0.90
        andalso rowsSumToOne adaProba
        andalso Tensor.toList adaPred = Tensor.toList (MlTree.predictAdaBoostClassifier adaRound (#x moons)));
      check ("AdaBoostRegressor linear/square/exponential improve over single tree and round-trip",
        r2Lin > r2Single3 + 0.08
        andalso r2Sq > r2Single3 + 0.08
        andalso r2Exp > r2Single3 + 0.08
        andalso r2Lin > 0.80 andalso r2Sq > 0.80 andalso r2Exp > 0.80
        andalso r2D4 > 0.90
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlTree.predictAdaBoostRegressor adaRegLin (#x reg),
           MlTree.predictAdaBoostRegressor adaRegRound (#x reg)));
      check ("AdaBoost single-class and constant-target edge cases",
        Tensor.toList (MlTree.predictAdaBoostClassifier adaOne xOne) = Tensor.toList yOneCls
        andalso rowsSumToOne (MlTree.predictProbaAdaBoost adaOne xOne)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlTree.predictAdaBoostRegressor adaConst xOne, yConstReg));
      Expect.raises ("fromDtRegressorSpec rejects cyclic cart_tree",
        isMlErr MlError.InvalidInput,
        fn () => MlTree.fromDtRegressorSpec {nFeatures = 2, tree = cyclicTree});
      Expect.raises ("fromDtRegressorSpec rejects shared DAG cart_tree",
        isMlErr MlError.InvalidInput,
        fn () => MlTree.fromDtRegressorSpec {nFeatures = 2, tree = dagTree});
      Expect.raises ("fromDtRegressorSpec rejects out-of-bounds feature index",
        isMlErr MlError.InvalidInput,
        fn () => MlTree.fromDtRegressorSpec {nFeatures = 2, tree = badFeatTree});
      Expect.raises ("fromRfRegressorSpec rejects non-finite oobScore",
        isMlErr MlError.NonFiniteInput,
        fn () => MlTree.fromRfRegressorSpec {
          nFeatures = 2, trees = Vector.fromList [validLeaf], oobScore = SOME (0.0 / 0.0)
        });
      Expect.raises ("fromAdaBoostRegressorSpec rejects empty trees",
        isMlErr MlError.EmptyData,
        fn () => MlTree.fromAdaBoostRegressorSpec {
          nFeatures = 2, trees = Vector.fromList [], estimatorWeights = RealVector.fromList []
        });
      Expect.raises ("fromAdaBoostRegressorSpec rejects negative estimatorWeight",
        isMlErr MlError.InvalidInput,
        fn () => MlTree.fromAdaBoostRegressorSpec {
          nFeatures = 2, trees = Vector.fromList [validLeaf], estimatorWeights = RealVector.fromList [~0.5]
        })
    end

  fun testMlPipeAdapters () =
    let
      val iris = MlDataset.loadIris ()
      val xC = #x iris
      val yC = #y iris
      val clfSpecs = [
        MlTree.asDtClassifier {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig},
        MlTree.asRfClassifier {criterion = MlTree.Gini, config = {
          nEstimators = 15, tree = MlTree.defaultTreeConfig,
          bootstrap = true, oobScore = false, maxSamples = NONE
        }},
        MlTree.asEtClassifier {criterion = MlTree.Entropy, config = {
          nEstimators = 15, tree = MlTree.defaultTreeConfig,
          bootstrap = false, oobScore = false, maxSamples = NONE
        }},
        MlTree.asAdaBoostClassifier {nEstimators = 20, learningRate = 1.0, maxDepth = 1, seed = 0w7}
      ]
      val voterC = MlPipe.votingClassifier {
        estimators = clfSpecs, voting = MlPipe.SoftVote, weights = NONE
      }
      val fittedVoterC = #fit voterC (xC, yC, NONE)
      val accVoter = MlMetrics.accuracy {yTrue = yC, yPred = #predict fittedVoterC xC, sampleWeight = NONE}

      val reg = MlDataset.makeFriedman1 {nSamples = 80, nFeatures = 5, noise = 0.05, seed = 0w9}
      val xR = #x reg
      val yR = #y reg
      val regSpecs = [
        MlTree.asDtRegressor {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig},
        MlTree.asRfRegressor {criterion = MlTree.SquaredError, config = {
          nEstimators = 15, tree = MlTree.defaultTreeConfig,
          bootstrap = true, oobScore = false, maxSamples = NONE
        }},
        MlTree.asEtRegressor {criterion = MlTree.SquaredError, config = {
          nEstimators = 15, tree = MlTree.defaultTreeConfig,
          bootstrap = false, oobScore = false, maxSamples = NONE
        }},
        MlTree.asAdaBoostRegressor {nEstimators = 20, learningRate = 0.8, maxDepth = 3, loss = "linear", seed = 0w9}
      ]
      val voterR = MlPipe.votingRegressor {estimators = regSpecs, weights = NONE}
      val fittedVoterR = #fit voterR (xR, yR, NONE)
      val r2Voter = MlMetrics.r2 {yTrue = yR, yPred = #predict fittedVoterR xR, sampleWeight = NONE}
    in
      check ("MlPipe classifier adapters compose in SoftVote votingClassifier",
        accVoter > 0.96 andalso isSome (#predictProba fittedVoterC));
      check ("MlPipe regressor adapters compose in votingRegressor",
        r2Voter > 0.95)
    end

  fun testAuditRegressions () =
    let
      (* 1. Zero-weight samples must not cause 0/0 = NaN or +Inf splits *)
      val xZeroW = Tensor.fromList TensorDtype.f64 ([6, 1], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val yZeroWReg = Tensor.fromList TensorDtype.f64 ([6], [100.0, 1.0, 1.0, 10.0, 10.0, 200.0])
      val yZeroWCls = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [1, 0, 0, 1, 1, 0])
      val wZero = Tensor.fromList TensorDtype.f64 ([6], [0.0, 1.0, 1.0, 1.0, 1.0, 0.0])
      val dtMseZW = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
        {x = xZeroW, y = yZeroWReg, sampleWeight = SOME wZero}
      val dtMaeZW = MlTree.fitDtRegressor
        {criterion = MlTree.AbsoluteError, config = MlTree.defaultTreeConfig}
        {x = xZeroW, y = yZeroWReg, sampleWeight = SOME wZero}
      val dtPoisZW = MlTree.fitDtRegressor
        {criterion = MlTree.PoissonCrit, config = MlTree.defaultTreeConfig}
        {x = xZeroW, y = yZeroWReg, sampleWeight = SOME wZero}
      val dtClsZW = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
        {x = xZeroW, y = yZeroWCls, sampleWeight = SOME wZero}
      val xProbeZW = Tensor.fromList TensorDtype.f64 ([2, 1], [2.5, 4.5])
      val pMseZW = MlTree.predictDtRegressor dtMseZW xProbeZW
      val pMaeZW = MlTree.predictDtRegressor dtMaeZW xProbeZW
      val pPoisZW = MlTree.predictDtRegressor dtPoisZW xProbeZW
      val pClsZW = MlTree.predictDtClassifier dtClsZW xProbeZW

      (* 2. Small-scale features (1e-13) and small-scale targets (1e-7) + CCP path *)
      val xTiny = Tensor.fromList TensorDtype.f64 ([6, 1], [
        1.0e~13, 2.0e~13, 3.0e~13, 7.0e~13, 8.0e~13, 9.0e~13
      ])
      val yTiny = Tensor.fromList TensorDtype.f64 ([6], [
        1.0e~7, 1.0e~7, 1.0e~7, 5.0e~7, 5.0e~7, 5.0e~7
      ])
      val dtTiny = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
        {x = xTiny, y = yTiny, sampleWeight = NONE}
      val pTiny = MlTree.predictDtRegressor dtTiny xTiny
      val pathTiny = MlTree.ccpPruningPathRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig} (xTiny, yTiny)

      (* 3. Extreme large negative/positive features: overflow-free midpoint & ExtraTrees *)
      val xHuge = Tensor.fromList TensorDtype.f64 ([4, 1], [
        ~1.5e308, ~1.2e308, 1.2e308, 1.5e308
      ])
      val yHuge = Tensor.fromList TensorDtype.f64 ([4], [0.0, 0.0, 10.0, 10.0])
      val dtHuge = MlTree.fitDtRegressor
        {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
        {x = xHuge, y = yHuge, sampleWeight = NONE}
      val etHuge = MlTree.fitEtRegressor {
        criterion = MlTree.SquaredError,
        config = {
          nEstimators = 5, tree = MlTree.defaultTreeConfig,
          bootstrap = false, oobScore = false, maxSamples = NONE
        }
      } (xHuge, yHuge)
      val pDtHuge = MlTree.predictDtRegressor dtHuge xHuge
      val pEtHuge = MlTree.predictEtRegressor etHuge xHuge

      (* 4. Tied feature values never split; single-sample OOB returns NONE; stump importances = 0 *)
      val xTied = Tensor.fromList TensorDtype.f64 ([4, 1], [3.0, 3.0, 3.0, 3.0])
      val yTied = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 0, 1])
      val dtTied = MlTree.fitDtClassifier
        {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
        {x = xTied, y = yTied, sampleWeight = NONE}
      val impTied = MlTree.dtClassifierImportances dtTied
      val rfOne = MlTree.fitRfRegressor {
        criterion = MlTree.SquaredError,
        config = {
          nEstimators = 5, tree = MlTree.defaultTreeConfig,
          bootstrap = true, oobScore = true, maxSamples = NONE
        }
      } (Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]),
         Tensor.fromList TensorDtype.f64 ([1], [4.2]))

      (* 5. Weighted MlPipe adapters respect sampleWeight on conflicting points *)
      val xConf = Tensor.fromList TensorDtype.f64 ([4, 1], [0.0, 0.0, 1.0, 1.0])
      val yConf = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 0, 1])
      val wConf = Tensor.fromList TensorDtype.f64 ([4], [20.0, 1.0, 1.0, 20.0])
      val rfSpecW = MlTree.asRfClassifier {
        criterion = MlTree.Gini,
        config = {
          nEstimators = 10, tree = MlTree.defaultTreeConfig,
          bootstrap = false, oobScore = false, maxSamples = NONE
        }
      }
      val fittedRfW = #fit rfSpecW (xConf, yConf, SOME wConf)
      val predRfW = #predict fittedRfW (Tensor.fromList TensorDtype.f64 ([2, 1], [0.0, 1.0]))
    in
      check ("Zero-weight samples do not corrupt MSE/MAE/Poisson/Gini splits",
        approx (1.0e~12, Tensor.get (pMseZW, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (pMseZW, [1]), 10.0)
        andalso approx (1.0e~12, Tensor.get (pMaeZW, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (pMaeZW, [1]), 10.0)
        andalso approx (1.0e~12, Tensor.get (pPoisZW, [0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (pPoisZW, [1]), 10.0)
        andalso Tensor.toList pClsZW = [Int64.fromInt 0, Int64.fromInt 1]);
      check ("Small-scale features (1e-13) and targets (1e-7) split accurately with valid CCP path",
        approx (1.0e~12, Tensor.get (pTiny, [0]), 1.0e~7)
        andalso approx (1.0e~12, Tensor.get (pTiny, [5]), 5.0e~7)
        andalso Tensor.size (#ccpAlphas pathTiny) >= 2
        andalso isNonDecreasing (#ccpAlphas pathTiny));
      check ("Extreme +/-1.5e308 features avoid midpoint/interpolation overflow",
        approx (1.0e~12, Tensor.get (pDtHuge, [0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (pDtHuge, [3]), 10.0)
        andalso Real.isFinite (Tensor.get (pEtHuge, [0]))
        andalso Real.isFinite (Tensor.get (pEtHuge, [3])));
      check ("Tied features do not split, stump importances = 0, single-sample OOB = NONE",
        Vector.length (#feature (#tree (MlTree.dtClassifierTree dtTied))) = 1
        andalso approx (1.0e~12, Tensor.get (impTied, [0]), 0.0)
        andalso not (Option.isSome (MlTree.rfRegressorOobScore rfOne)));
      check ("MlPipe asRfClassifier honors sampleWeight",
        Tensor.toList predRfW = [Int64.fromInt 0, Int64.fromInt 1])
    end

  val tests =
    Test.describe "ml/tree"
      [Test.it "config-and-validation" testConfigAndValidationErrors,
       Test.it "decision-tree-classifier" testDecisionTreeClassifier,
       Test.it "decision-tree-regressor" testDecisionTreeRegressor,
       Test.it "random-forest-and-extra-trees" testRandomForestAndExtraTrees,
       Test.it "adaboost-and-spec-validation" testAdaBoostAndSpecValidation,
       Test.it "mlpipe-adapters" testMlPipeAdapters,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlTreeTestsMain =
  Main (struct val name = "ml/tree" val tests = MlTreeTests.tests end)
val () = MlTreeTestsMain.main ()