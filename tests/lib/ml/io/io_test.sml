(* libraries: test/unit collections binary unicode io json xml tensor tensor/io sparse math/float stats/core ml ml/io *)
(* Comprehensive unit and bomb-resistance tests for lib/ml/io:
   MlPersist (.rml across all 45 model variants + header/source inspection + bomb bounds),
   MlXgboostJson (regressor, binary/multiclass classifier, NaN & categorical splits, limits),
   MlLibsvm (streaming sparse reader/writer, svm-train .model round-trips, bomb bounds),
   and MlPmml (DMG PMML 4.4 XML export & XML parser validation). *)
structure MlIoTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun tensorApprox (eps : real, a : Tensor.f64, b : Tensor.f64) : bool =
    if Tensor.shape a <> Tensor.shape b then false
    else
      let
        val av = Tensor.toRealVector (Tensor.contiguous a)
        val bv = Tensor.toRealVector (Tensor.contiguous b)
        val n = RealVector.length av
        fun lp i =
          if i >= n then true
          else approx (eps, RealVector.sub (av, i), RealVector.sub (bv, i)) andalso lp (i + 1)
      in
        lp 0
      end

  fun tensorI64Eq (a : Tensor.i64, b : Tensor.i64) : bool =
    Tensor.shape a = Tensor.shape b andalso Tensor.toList a = Tensor.toList b

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun withTempDir (name : string) (f : string -> unit) : unit =
    let
      val pid = Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
      val dir = "/tmp/rune_ml_io_" ^ name ^ "_" ^ pid
    in
      FileIo.removeTree dir;
      FileIo.mkdirs dir;
      (f dir handle ex => (FileIo.removeTree dir; raise ex));
      FileIo.removeTree dir
    end

  fun setMaxBytes (lim : MlError.limits, b : IntInf.int) : MlError.limits = {
    maxSamples = #maxSamples lim,
    maxFeatures = #maxFeatures lim,
    maxClasses = #maxClasses lim,
    maxTrees = #maxTrees lim,
    maxTreeDepth = #maxTreeDepth lim,
    maxNodes = #maxNodes lim,
    maxSupportVectors = #maxSupportVectors lim,
    maxBins = #maxBins lim,
    maxClusters = #maxClusters lim,
    maxComponents = #maxComponents lim,
    maxIter = #maxIter lim,
    maxBytes = b,
    maxJsonDepth = #maxJsonDepth lim,
    maxPmmlDepth = #maxPmmlDepth lim
  }

  fun setMaxJsonDepth (lim : MlError.limits, d : int) : MlError.limits = {
    maxSamples = #maxSamples lim,
    maxFeatures = #maxFeatures lim,
    maxClasses = #maxClasses lim,
    maxTrees = #maxTrees lim,
    maxTreeDepth = #maxTreeDepth lim,
    maxNodes = #maxNodes lim,
    maxSupportVectors = #maxSupportVectors lim,
    maxBins = #maxBins lim,
    maxClusters = #maxClusters lim,
    maxComponents = #maxComponents lim,
    maxIter = #maxIter lim,
    maxBytes = #maxBytes lim,
    maxJsonDepth = d,
    maxPmmlDepth = #maxPmmlDepth lim
  }

  fun setSmallTreeLimits (lim : MlError.limits, mt : int, md : int, mn : int) : MlError.limits = {
    maxSamples = #maxSamples lim,
    maxFeatures = #maxFeatures lim,
    maxClasses = #maxClasses lim,
    maxTrees = mt,
    maxTreeDepth = md,
    maxNodes = mn,
    maxSupportVectors = #maxSupportVectors lim,
    maxBins = #maxBins lim,
    maxClusters = #maxClusters lim,
    maxComponents = #maxComponents lim,
    maxIter = #maxIter lim,
    maxBytes = #maxBytes lim,
    maxJsonDepth = #maxJsonDepth lim,
    maxPmmlDepth = #maxPmmlDepth lim
  }

  fun setSparseLimits (lim : MlError.limits, ms : int, mf : int) : MlError.limits = {
    maxSamples = ms,
    maxFeatures = mf,
    maxClasses = #maxClasses lim,
    maxTrees = #maxTrees lim,
    maxTreeDepth = #maxTreeDepth lim,
    maxNodes = #maxNodes lim,
    maxSupportVectors = #maxSupportVectors lim,
    maxBins = #maxBins lim,
    maxClusters = #maxClusters lim,
    maxComponents = #maxComponents lim,
    maxIter = #maxIter lim,
    maxBytes = #maxBytes lim,
    maxJsonDepth = #maxJsonDepth lim,
    maxPmmlDepth = #maxPmmlDepth lim
  }

  fun setSvmLimits (lim : MlError.limits, mc : int, msv : int, mf : int) : MlError.limits = {
    maxSamples = #maxSamples lim,
    maxFeatures = mf,
    maxClasses = mc,
    maxTrees = #maxTrees lim,
    maxTreeDepth = #maxTreeDepth lim,
    maxNodes = #maxNodes lim,
    maxSupportVectors = msv,
    maxBins = #maxBins lim,
    maxClusters = #maxClusters lim,
    maxComponents = #maxComponents lim,
    maxIter = #maxIter lim,
    maxBytes = #maxBytes lim,
    maxJsonDepth = #maxJsonDepth lim,
    maxPmmlDepth = #maxPmmlDepth lim
  }

  (* ---- 1. MlPersist: All 45 Model Variants Round-Trip ---- *)

  fun roundTrip (m : MlPersist.model) : MlPersist.model =
    let
      val bytes = MlPersist.encode m
      val hdr = MlPersist.inspectHeader MlError.defaultLimits bytes
      val () = check ("header version and modelType " ^ MlPersist.modelTypeName m,
        #version hdr = MlPersist.formatVersion
        andalso #modelType hdr = MlPersist.modelTypeName m)
    in
      MlPersist.decode MlError.defaultLimits bytes
    end

  fun testPersistLinearAndPreproc () =
    let
      val xReg = Tensor.fromList TensorDtype.f64 ([8, 2], [
        1.0, 2.0,  2.0, 1.0,  3.0, 4.0,  4.0, 3.0,
        5.0, 6.0,  6.0, 5.0,  7.0, 8.0,  8.0, 7.0
      ])
      val yReg1 = Tensor.fromList TensorDtype.f64 ([8], [5.1, 4.9, 11.2, 10.8, 17.1, 16.9, 23.0, 22.8])
      val yReg2 = Tensor.fromList TensorDtype.f64 ([8, 2], [
        5.1, 1.0,  4.9, 2.0,  11.2, 3.0,  10.8, 4.0,
        17.1, 5.0, 16.9, 6.0, 23.0, 7.0,  22.8, 8.0
      ])
      val xPos = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.2, 2.3,  2.1, 3.4,  3.5, 4.1,
        4.2, 5.5,  5.1, 6.2,  6.4, 7.3
      ])
      val xCls = Tensor.fromList TensorDtype.f64 ([8, 2], [
        0.1, 0.2,  0.2, 0.4,  0.3, 0.1,  0.4, 0.3,
        2.1, 2.2,  2.3, 2.4,  2.2, 2.0,  2.5, 2.1
      ])
      val yBin = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 0, 0, 0, 1, 1, 1, 1])
      val xMul = Tensor.fromList TensorDtype.f64 ([9, 2], [
        0.0, 0.1,  0.2, 0.0,  0.1, 0.2,
        2.0, 2.1,  2.2, 2.0,  2.1, 2.3,
        4.0, 0.1,  4.2, 0.0,  4.1, 0.2
      ])
      val yMul = Tensor.fromList TensorDtype.i64 ([9], List.map Int64.fromInt [0, 0, 0, 1, 1, 1, 2, 2, 2])
      val xCnt = Tensor.fromList TensorDtype.f64 ([6, 2], [
        3.0, 0.0,  2.0, 1.0,  4.0, 0.0,
        0.0, 3.0,  1.0, 4.0,  0.0, 2.0
      ])
      val yCnt = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])

      val mLr1 = MlLinear.fitLinearRegression {fitIntercept = true} (xReg, yReg1)
      val mLr2 = MlLinear.fitLinearRegression {fitIntercept = true} (xReg, yReg2)
      val mRidge = MlLinear.fitRidge {alpha = 0.5, fitIntercept = true, tol = 1.0e~6, maxIter = 500}
                     (MlMatrix.Dense xReg, yReg1)
      val mLasso = MlLinear.fitLasso {alpha = 0.1, fitIntercept = true, tol = 1.0e~6, maxIter = 1000, positive = false}
                     (xReg, yReg1)
      val mLogBin = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xCls, yBin)
      val mLogMul = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xMul, yMul)
      val mRC = MlLinear.fitRidgeClassifier {alpha = 1.0, fitIntercept = true} (MlMatrix.Dense xCls, yBin)
      val mHub = MlLinear.fitHuber {epsilon = 1.35, alpha = 0.01, fitIntercept = true, maxIter = 200, tol = 1.0e~5}
                   (xReg, yReg1)
      val mQuant = MlLinear.fitQuantile {quantile = 0.5, alpha = 0.01, fitIntercept = true, maxIter = 200, tol = 1.0e~4}
                     (xReg, yReg1)
      val mSgdC = MlLinear.fitSgdClassifier MlLinear.defaultSgdConfig (MlMatrix.Dense xCls, yBin)
      val mSgdR = MlLinear.fitSgdRegressor
                    {loss = MlLinear.SgdSquaredError, penalty = MlLinear.PenaltyL2, alpha = 0.01,
                     eta0 = 0.01, learningRate = "invscaling", fitIntercept = true, maxIter = 50,
                     tol = 1.0e~4, seed = 0w7}
                    (MlMatrix.Dense xReg, yReg1)
      val mNbG = MlLinear.fitGaussianNb {varSmoothing = 1.0e~9} (xCls, yBin)
      val mNbM = MlLinear.fitMultinomialNb {alpha = 1.0, fitPrior = true} (MlMatrix.Dense xCnt, yCnt)
      val xBinCnt = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 0.0,  1.0, 1.0,  1.0, 0.0,
        0.0, 1.0,  1.0, 1.0,  0.0, 1.0
      ])
      val mNbB = MlLinear.fitBernoulliNb {alpha = 1.0, binarize = NONE, fitPrior = true} (MlMatrix.Dense xBinCnt, yCnt)
      val mNbC = MlLinear.fitComplementNb {alpha = 1.0, fitPrior = true, norm = true} (MlMatrix.Dense xCnt, yCnt)

      val mStd = MlPreproc.fitStandardScaler MlPreproc.defaultStandardScalerConfig xReg
      val mMM = MlPreproc.fitMinMaxScaler MlPreproc.defaultMinMaxScalerConfig xReg
      val mRob = MlPreproc.fitRobustScaler MlPreproc.defaultRobustScalerConfig xReg
      val mMaxA = MlPreproc.fitMaxAbsScaler (MlMatrix.Dense xReg)
      val mQTrans = MlPreproc.fitQuantileTransformer {nQuantiles = 4, outputDistribution = "uniform", seed = 0w1} xReg
      val mPTrans = MlPreproc.fitPowerTransformer {method = MlPreproc.BoxCox, standardize = true} xPos
      val lblVec = Vector.fromList ["cat", "dog", "bird", "cat"]
      val mLE = MlPreproc.fitLabelEncoder lblVec
      val xCat = Tensor.fromList TensorDtype.f64 ([4, 2], [1.0, 10.0,  2.0, 20.0,  1.0, 20.0,  3.0, 10.0])
      val mOH = MlPreproc.fitOneHot {handleUnknown = "error"} xCat
      val mOrd = MlPreproc.fitOrdinalEncoder {handleUnknown = "error", unknownValue = NONE} xCat
      val nanVal = 0.0 / 0.0
      val xImp = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, nanVal,  3.0, 4.0,  nanVal, 6.0])
      val mImp = MlPreproc.fitSimpleImputer {strategy = MlPreproc.ImputeMean} xImp
    in
      (case roundTrip (MlPersist.LinearRegression mLr1) of
         MlPersist.LinearRegression m2 =>
           check ("LinearRegression 1D parity", tensorApprox (1.0e~12, MlLinear.predictLinearRegression mLr1 xReg, MlLinear.predictLinearRegression m2 xReg))
       | _ => check ("LinearRegression 1D tag", false));
      (case roundTrip (MlPersist.LinearRegression mLr2) of
         MlPersist.LinearRegression m2 =>
           check ("LinearRegression 2D parity", tensorApprox (1.0e~12, MlLinear.predictLinearRegression mLr2 xReg, MlLinear.predictLinearRegression m2 xReg))
       | _ => check ("LinearRegression 2D tag", false));
      (case roundTrip (MlPersist.Ridge mRidge) of
         MlPersist.Ridge m2 =>
           check ("Ridge parity", tensorApprox (1.0e~12, MlLinear.predictRidge mRidge (MlMatrix.Dense xReg), MlLinear.predictRidge m2 (MlMatrix.Dense xReg)))
       | _ => check ("Ridge tag", false));
      (case roundTrip (MlPersist.Lasso mLasso) of
         MlPersist.Lasso m2 =>
           check ("Lasso parity", tensorApprox (1.0e~12, MlLinear.predictLasso mLasso xReg, MlLinear.predictLasso m2 xReg))
       | _ => check ("Lasso tag", false));
      (case roundTrip (MlPersist.LogisticRegression mLogBin) of
         MlPersist.LogisticRegression m2 =>
           check ("LogisticRegression binary parity",
             tensorApprox (1.0e~12, MlLinear.predictProbaLogistic mLogBin (MlMatrix.Dense xCls), MlLinear.predictProbaLogistic m2 (MlMatrix.Dense xCls)))
       | _ => check ("LogisticRegression binary tag", false));
      (case roundTrip (MlPersist.LogisticRegression mLogMul) of
         MlPersist.LogisticRegression m2 =>
           check ("LogisticRegression multi parity",
             tensorApprox (1.0e~12, MlLinear.predictProbaLogistic mLogMul (MlMatrix.Dense xMul), MlLinear.predictProbaLogistic m2 (MlMatrix.Dense xMul)))
       | _ => check ("LogisticRegression multi tag", false));
      (case roundTrip (MlPersist.RidgeClassifier mRC) of
         MlPersist.RidgeClassifier m2 =>
           check ("RidgeClassifier parity",
             tensorI64Eq (MlLinear.predictRidgeClassifier mRC (MlMatrix.Dense xCls), MlLinear.predictRidgeClassifier m2 (MlMatrix.Dense xCls)))
       | _ => check ("RidgeClassifier tag", false));
      (case roundTrip (MlPersist.Huber mHub) of
         MlPersist.Huber m2 =>
           check ("Huber parity", tensorApprox (1.0e~12, MlLinear.predictHuber mHub xReg, MlLinear.predictHuber m2 xReg))
       | _ => check ("Huber tag", false));
      (case roundTrip (MlPersist.Quantile mQuant) of
         MlPersist.Quantile m2 =>
           check ("Quantile parity", tensorApprox (1.0e~12, MlLinear.predictQuantile mQuant xReg, MlLinear.predictQuantile m2 xReg))
       | _ => check ("Quantile tag", false));
      (case roundTrip (MlPersist.SgdClassifier mSgdC) of
         MlPersist.SgdClassifier m2 =>
           check ("SgdClassifier parity",
             tensorApprox (1.0e~12, MlLinear.decisionFunctionSgdClassifier mSgdC (MlMatrix.Dense xCls), MlLinear.decisionFunctionSgdClassifier m2 (MlMatrix.Dense xCls)))
       | _ => check ("SgdClassifier tag", false));
      (case roundTrip (MlPersist.SgdRegressor mSgdR) of
         MlPersist.SgdRegressor m2 =>
           check ("SgdRegressor parity",
             tensorApprox (1.0e~12, MlLinear.predictSgdRegressor mSgdR (MlMatrix.Dense xReg), MlLinear.predictSgdRegressor m2 (MlMatrix.Dense xReg)))
       | _ => check ("SgdRegressor tag", false));
      List.app (fn (nm, nb) =>
        case roundTrip (MlPersist.Nb nb) of
          MlPersist.Nb m2 =>
            let val inp = MlMatrix.Dense (if nm = "gaussian" then xCls else if nm = "bernoulli" then xBinCnt else xCnt)
            in check ("Nb " ^ nm ^ " parity", tensorApprox (1.0e~12, MlLinear.predictProbaNb nb inp, MlLinear.predictProbaNb m2 inp)) end
        | _ => check ("Nb " ^ nm ^ " tag", false))
        [("gaussian", mNbG), ("multinomial", mNbM), ("bernoulli", mNbB), ("complement", mNbC)];
      (case roundTrip (MlPersist.StandardScaler mStd) of
         MlPersist.StandardScaler m2 =>
           check ("StandardScaler parity", tensorApprox (1.0e~12, MlPreproc.transformStandardScaler mStd xReg, MlPreproc.transformStandardScaler m2 xReg))
       | _ => check ("StandardScaler tag", false));
      (case roundTrip (MlPersist.MinMaxScaler mMM) of
         MlPersist.MinMaxScaler m2 =>
           check ("MinMaxScaler parity", tensorApprox (1.0e~12, MlPreproc.transformMinMaxScaler mMM xReg, MlPreproc.transformMinMaxScaler m2 xReg))
       | _ => check ("MinMaxScaler tag", false));
      (case roundTrip (MlPersist.RobustScaler mRob) of
         MlPersist.RobustScaler m2 =>
           check ("RobustScaler parity", tensorApprox (1.0e~12, MlPreproc.transformRobustScaler mRob xReg, MlPreproc.transformRobustScaler m2 xReg))
       | _ => check ("RobustScaler tag", false));
      (case roundTrip (MlPersist.MaxAbsScaler mMaxA) of
         MlPersist.MaxAbsScaler m2 =>
           check ("MaxAbsScaler parity",
             tensorApprox (1.0e~12,
               MlMatrix.toDense (MlPreproc.transformMaxAbsScaler mMaxA (MlMatrix.Dense xReg)),
               MlMatrix.toDense (MlPreproc.transformMaxAbsScaler m2 (MlMatrix.Dense xReg))))
       | _ => check ("MaxAbsScaler tag", false));
      (case roundTrip (MlPersist.QuantileTransformer mQTrans) of
         MlPersist.QuantileTransformer m2 =>
           check ("QuantileTransformer parity", tensorApprox (1.0e~12, MlPreproc.transformQuantileTransformer mQTrans xReg, MlPreproc.transformQuantileTransformer m2 xReg))
       | _ => check ("QuantileTransformer tag", false));
      (case roundTrip (MlPersist.PowerTransformer mPTrans) of
         MlPersist.PowerTransformer m2 =>
           check ("PowerTransformer parity", tensorApprox (1.0e~12, MlPreproc.transformPowerTransformer mPTrans xPos, MlPreproc.transformPowerTransformer m2 xPos))
       | _ => check ("PowerTransformer tag", false));
      (case roundTrip (MlPersist.LabelEncoder mLE) of
         MlPersist.LabelEncoder m2 =>
           check ("LabelEncoder parity", tensorI64Eq (MlPreproc.encodeLabels mLE lblVec, MlPreproc.encodeLabels m2 lblVec))
       | _ => check ("LabelEncoder tag", false));
      (case roundTrip (MlPersist.OneHotEncoder mOH) of
         MlPersist.OneHotEncoder m2 =>
           check ("OneHotEncoder parity", tensorApprox (1.0e~12, MlPreproc.transformOneHotDense mOH xCat, MlPreproc.transformOneHotDense m2 xCat))
       | _ => check ("OneHotEncoder tag", false));
      (case roundTrip (MlPersist.OrdinalEncoder mOrd) of
         MlPersist.OrdinalEncoder m2 =>
           check ("OrdinalEncoder parity", tensorApprox (1.0e~12, MlPreproc.transformOrdinalEncoder mOrd xCat, MlPreproc.transformOrdinalEncoder m2 xCat))
       | _ => check ("OrdinalEncoder tag", false));
      (case roundTrip (MlPersist.SimpleImputer mImp) of
         MlPersist.SimpleImputer m2 =>
           check ("SimpleImputer parity", tensorApprox (1.0e~12, MlPreproc.transformSimpleImputer mImp xImp, MlPreproc.transformSimpleImputer m2 xImp))
       | _ => check ("SimpleImputer tag", false))
    end

  fun testPersistTreesSvmGpClusterDimCalib () =
    let
      val {x = xIris, y = yIris, ...} = MlDataset.loadIris ()
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {nSamples = 40, noise = 0.1, shuffle = true, seed = 0w9}
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {nSamples = 40, nFeatures = 4, nInformative = 3, nTargets = 1, noise = 0.1, bias = 1.0, seed = 0w3}
      val xPos = Tensor.add (Tensor.abs xReg, Tensor.scalar TensorDtype.f64 0.5)

      val fCfg : MlTree.forest_config = {
        nEstimators = 5,
        tree = MlTree.defaultTreeConfig,
        bootstrap = true,
        oobScore = true,
        maxSamples = NONE
      }
      val fCfgNoOob : MlTree.forest_config = {
        nEstimators = 5,
        tree = MlTree.defaultTreeConfig,
        bootstrap = false,
        oobScore = false,
        maxSamples = NONE
      }
      val mDtC = MlTree.fitDtClassifier {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
                   {x = xIris, y = yIris, sampleWeight = NONE}
      val mDtR = MlTree.fitDtRegressor {criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig}
                   {x = xReg, y = yReg, sampleWeight = NONE}
      val mRfC = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = fCfg} (xIris, yIris)
      val mRfR = MlTree.fitRfRegressor {criterion = MlTree.SquaredError, config = fCfg} (xReg, yReg)
      val mEtC = MlTree.fitEtClassifier {criterion = MlTree.Gini, config = fCfgNoOob} (xIris, yIris)
      val mEtR = MlTree.fitEtRegressor {criterion = MlTree.SquaredError, config = fCfgNoOob} (xReg, yReg)
      val mAdaC = MlTree.fitAdaBoostClassifier {nEstimators = 5, learningRate = 1.0, maxDepth = 1, seed = 0w5} (xMoons, yMoons)
      val mAdaR = MlTree.fitAdaBoostRegressor {nEstimators = 5, learningRate = 1.0, maxDepth = 2, loss = "linear", seed = 0w5} (xReg, yReg)

      val gCfg : MlGbdt.config = {
        nEstimators = 4, learningRate = 0.1, maxDepth = 3,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE, interactionConstraints = NONE,
        earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w11
      }
      val mGbC = MlGbdt.fitClassifier gCfg (xIris, yIris)
      val mGbR = MlGbdt.fitRegressor {config = gCfg, loss = MlGbdt.SquaredError} (xReg, yReg)

      val mSvc = MlSvm.fitSvc {
        c = 1.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 5000,
        shrinking = true, cacheSizeMb = 50.0, probability = true, seed = 0w4
      } (xIris, yIris)
      val mSvr = MlSvm.fitSvr MlSvm.defaultSvrConfig (xReg, yReg)
      val mLinSvc = MlSvm.fitLinearSvc MlSvm.defaultLinearConfig (MlMatrix.Dense xIris, yIris)
      val mLinSvr = MlSvm.fitLinearSvr {c = 1.0, epsilon = 0.1, fitIntercept = true, tol = 1.0e~4, maxIter = 1000, seed = 0w4}
                      (MlMatrix.Dense xReg, yReg)

      val xGp = Tensor.fromList TensorDtype.f64 ([6, 2], [0.0, 0.0,  0.5, 0.5,  1.0, 0.0,  0.0, 1.0,  1.5, 1.5,  2.0, 1.0])
      val yGp = Tensor.fromList TensorDtype.f64 ([6], [0.1, 0.4, 0.8, 0.2, 1.1, 1.5])
      val kGp = MlGp.Sum (
        MlGp.Product (MlGp.Constant {constantValue = 1.0, bounds = SOME (0.1, 10.0)},
                      MlGp.Matern {nu = 2.5, lengthScale = Tensor.fromList TensorDtype.f64 ([2], [1.0, 1.0]), bounds = SOME (0.1, 10.0)}),
        MlGp.White {noiseLevel = 0.05, bounds = SOME (1.0e~4, 1.0)})
      val mGpr = MlGp.fitGpr {kernel = kGp, alpha = 1.0e~8, nRestartsOptimizer = 0, normalizeY = true, seed = 0w3} (xGp, yGp)

      val mKm = MlCluster.fitKMeans {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan, nInit = 2, maxIter = 50, tol = 1.0e~4, seed = 0w1} xIris
      val mGmm = MlCluster.fitGmm {nComponents = 3, covType = MlCluster.FullCov, regCovar = 1.0e~4, tol = 1.0e~3, maxIter = 50, nInit = 1, seed = 0w2} xIris
      val mIf = MlAnomaly.fitIForest {nEstimators = 5, maxSamples = SOME 16, contamination = SOME 0.1, maxFeatures = 1.0, bootstrap = false, seed = 0w6} xIris
      val mEe = MlAnomaly.fitEllipticEnvelope {contamination = 0.1, supportFraction = NONE, assumeCentered = false, seed = 0w6} xIris

      val mPca = MlDimReduce.fitPca {nComponents = SOME 2, svdSolver = MlDimReduce.FullSvd, whiten = true, iteratedPower = 2, seed = 0w1} xIris
      val mSvd = MlDimReduce.fitTruncatedSvd {nComponents = 2, nIter = 3, seed = 0w1} (MlMatrix.Dense xIris)
      val mNmf = MlDimReduce.fitNmf {nComponents = 2, solver = MlDimReduce.NmfCd, betaLoss = MlDimReduce.FrobeniusLoss, init = MlDimReduce.Nndsvda, tol = 1.0e~4, maxIter = 200, alphaW = 0.0, alphaH = 0.0, l1Ratio = 0.0, seed = 0w1} xPos

      val isoX = Tensor.fromList TensorDtype.f64 ([5], [0.0, 1.0, 2.0, 3.0, 4.0])
      val isoY = Tensor.fromList TensorDtype.f64 ([5], [0.1, 0.2, 0.5, 0.8, 0.9])
      val mIso = MlCalibrate.fitIsotonic {increasing = true, yMin = SOME 0.0, yMax = SOME 1.0, outOfBounds = "clip"}
                   {x = isoX, y = isoY, sampleWeight = NONE}
      val mPlatt = MlCalibrate.fitPlatt {
        scores = Tensor.fromList TensorDtype.f64 ([6], [~2.0, ~1.0, ~0.5, 0.5, 1.0, 2.0]),
        y = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      }
      val mTemp = MlCalibrate.fitTemperature {
        logits = Tensor.fromList TensorDtype.f64 ([4, 3], [2.0, 0.1, 0.0,  0.1, 2.0, 0.0,  0.0, 0.1, 2.0,  1.5, 0.5, 0.1]),
        y = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 2, 0])
      }
    in
      (case roundTrip (MlPersist.DtClassifier mDtC) of
         MlPersist.DtClassifier m2 => check ("DtClassifier parity", tensorApprox (1.0e~12, MlTree.predictProbaDt mDtC xIris, MlTree.predictProbaDt m2 xIris))
       | _ => check ("DtClassifier tag", false));
      (case roundTrip (MlPersist.DtRegressor mDtR) of
         MlPersist.DtRegressor m2 => check ("DtRegressor parity", tensorApprox (1.0e~12, MlTree.predictDtRegressor mDtR xReg, MlTree.predictDtRegressor m2 xReg))
       | _ => check ("DtRegressor tag", false));
      (case roundTrip (MlPersist.RfClassifier mRfC) of
         MlPersist.RfClassifier m2 => check ("RfClassifier parity", tensorApprox (1.0e~12, MlTree.predictProbaRf mRfC xIris, MlTree.predictProbaRf m2 xIris))
       | _ => check ("RfClassifier tag", false));
      (case roundTrip (MlPersist.RfRegressor mRfR) of
         MlPersist.RfRegressor m2 => check ("RfRegressor parity", tensorApprox (1.0e~12, MlTree.predictRfRegressor mRfR xReg, MlTree.predictRfRegressor m2 xReg))
       | _ => check ("RfRegressor tag", false));
      (case roundTrip (MlPersist.EtClassifier mEtC) of
         MlPersist.EtClassifier m2 => check ("EtClassifier parity", tensorApprox (1.0e~12, MlTree.predictProbaEt mEtC xIris, MlTree.predictProbaEt m2 xIris))
       | _ => check ("EtClassifier tag", false));
      (case roundTrip (MlPersist.EtRegressor mEtR) of
         MlPersist.EtRegressor m2 => check ("EtRegressor parity", tensorApprox (1.0e~12, MlTree.predictEtRegressor mEtR xReg, MlTree.predictEtRegressor m2 xReg))
       | _ => check ("EtRegressor tag", false));
      (case roundTrip (MlPersist.AdaBoostClassifier mAdaC) of
         MlPersist.AdaBoostClassifier m2 => check ("AdaBoostClassifier parity", tensorApprox (1.0e~12, MlTree.predictProbaAdaBoost mAdaC xMoons, MlTree.predictProbaAdaBoost m2 xMoons))
       | _ => check ("AdaBoostClassifier tag", false));
      (case roundTrip (MlPersist.AdaBoostRegressor mAdaR) of
         MlPersist.AdaBoostRegressor m2 => check ("AdaBoostRegressor parity", tensorApprox (1.0e~12, MlTree.predictAdaBoostRegressor mAdaR xReg, MlTree.predictAdaBoostRegressor m2 xReg))
       | _ => check ("AdaBoostRegressor tag", false));
      (case roundTrip (MlPersist.HistGbdtClassifier mGbC) of
         MlPersist.HistGbdtClassifier m2 => check ("HistGbdtClassifier parity", tensorApprox (1.0e~12, MlGbdt.predictProba mGbC xIris, MlGbdt.predictProba m2 xIris))
       | _ => check ("HistGbdtClassifier tag", false));
      (case roundTrip (MlPersist.HistGbdtRegressor mGbR) of
         MlPersist.HistGbdtRegressor m2 => check ("HistGbdtRegressor parity", tensorApprox (1.0e~12, MlGbdt.predictRegressor mGbR xReg, MlGbdt.predictRegressor m2 xReg))
       | _ => check ("HistGbdtRegressor tag", false));
      (case roundTrip (MlPersist.Svc mSvc) of
         MlPersist.Svc m2 => check ("Svc parity", tensorApprox (1.0e~12, MlSvm.predictProbaSvc mSvc xIris, MlSvm.predictProbaSvc m2 xIris))
       | _ => check ("Svc tag", false));
      (case roundTrip (MlPersist.Svr mSvr) of
         MlPersist.Svr m2 => check ("Svr parity", tensorApprox (1.0e~12, MlSvm.predictSvr mSvr xReg, MlSvm.predictSvr m2 xReg))
       | _ => check ("Svr tag", false));
      (case roundTrip (MlPersist.LinearSvc mLinSvc) of
         MlPersist.LinearSvc m2 => check ("LinearSvc parity", tensorApprox (1.0e~12, MlSvm.decisionFunctionLinearSvc mLinSvc (MlMatrix.Dense xIris), MlSvm.decisionFunctionLinearSvc m2 (MlMatrix.Dense xIris)))
       | _ => check ("LinearSvc tag", false));
      (case roundTrip (MlPersist.LinearSvr mLinSvr) of
         MlPersist.LinearSvr m2 => check ("LinearSvr parity", tensorApprox (1.0e~12, MlSvm.predictLinearSvr mLinSvr (MlMatrix.Dense xReg), MlSvm.predictLinearSvr m2 (MlMatrix.Dense xReg)))
       | _ => check ("LinearSvr tag", false));
      (case roundTrip (MlPersist.Gpr mGpr) of
         MlPersist.Gpr m2 =>
           let
             val p1 = MlGp.predictGpr {returnStd = true, returnCov = false} mGpr xGp
             val p2 = MlGp.predictGpr {returnStd = true, returnCov = false} m2 xGp
           in
             check ("Gpr mean/std parity",
               tensorApprox (1.0e~12, #mean p1, #mean p2)
               andalso tensorApprox (1.0e~12, valOf (#std p1), valOf (#std p2)))
           end
       | _ => check ("Gpr tag", false));
      (case roundTrip (MlPersist.KMeans mKm) of
         MlPersist.KMeans m2 => check ("KMeans parity", tensorI64Eq (MlCluster.predictKMeans mKm xIris, MlCluster.predictKMeans m2 xIris))
       | _ => check ("KMeans tag", false));
      (case roundTrip (MlPersist.Gmm mGmm) of
         MlPersist.Gmm m2 => check ("Gmm parity", tensorApprox (1.0e~12, MlCluster.predictProbaGmm mGmm xIris, MlCluster.predictProbaGmm m2 xIris))
       | _ => check ("Gmm tag", false));
      (case roundTrip (MlPersist.IForest mIf) of
         MlPersist.IForest m2 => check ("IForest parity", tensorApprox (1.0e~12, MlAnomaly.decisionFunctionIForest mIf xIris, MlAnomaly.decisionFunctionIForest m2 xIris))
       | _ => check ("IForest tag", false));
      (case roundTrip (MlPersist.EllipticEnvelope mEe) of
         MlPersist.EllipticEnvelope m2 => check ("EllipticEnvelope parity", tensorApprox (1.0e~12, MlAnomaly.decisionFunctionEllipticEnvelope mEe xIris, MlAnomaly.decisionFunctionEllipticEnvelope m2 xIris))
       | _ => check ("EllipticEnvelope tag", false));
      (case roundTrip (MlPersist.Pca mPca) of
         MlPersist.Pca m2 => check ("Pca parity", tensorApprox (1.0e~12, MlDimReduce.transformPca mPca xIris, MlDimReduce.transformPca m2 xIris))
       | _ => check ("Pca tag", false));
      (case roundTrip (MlPersist.TruncatedSvd mSvd) of
         MlPersist.TruncatedSvd m2 => check ("TruncatedSvd parity", tensorApprox (1.0e~12, MlDimReduce.transformTruncatedSvd mSvd (MlMatrix.Dense xIris), MlDimReduce.transformTruncatedSvd m2 (MlMatrix.Dense xIris)))
       | _ => check ("TruncatedSvd tag", false));
      (case roundTrip (MlPersist.Nmf mNmf) of
         MlPersist.Nmf m2 => check ("Nmf parity", tensorApprox (1.0e~12, MlDimReduce.transformNmf mNmf xPos, MlDimReduce.transformNmf m2 xPos))
       | _ => check ("Nmf tag", false));
      (case roundTrip (MlPersist.Isotonic mIso) of
         MlPersist.Isotonic m2 => check ("Isotonic parity", tensorApprox (1.0e~12, MlCalibrate.predictIsotonic mIso isoX, MlCalibrate.predictIsotonic m2 isoX))
       | _ => check ("Isotonic tag", false));
      (case roundTrip (MlPersist.Platt mPlatt) of
         MlPersist.Platt m2 =>
           let val sc = Tensor.fromList TensorDtype.f64 ([3], [~1.0, 0.0, 1.0])
           in check ("Platt parity", tensorApprox (1.0e~12, MlCalibrate.predictPlatt mPlatt sc, MlCalibrate.predictPlatt m2 sc)) end
       | _ => check ("Platt tag", false));
      (case roundTrip (MlPersist.Temperature mTemp) of
         MlPersist.Temperature m2 =>
           let val lg = Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 0.2, 0.1,  0.1, 2.0, 0.3])
           in check ("Temperature parity", tensorApprox (1.0e~12, MlCalibrate.predictTemperature mTemp lg, MlCalibrate.predictTemperature m2 lg)) end
       | _ => check ("Temperature tag", false))
    end

  fun testPersistFileAndBombs () =
    withTempDir "persist" (fn dir =>
      let
        val {x, y, ...} = MlDataset.loadIris ()
        val fCfg : MlTree.forest_config = {
          nEstimators = 3, tree = MlTree.defaultTreeConfig,
          bootstrap = false, oobScore = false, maxSamples = NONE
        }
        val mRf = MlTree.fitRfClassifier {criterion = MlTree.Gini, config = fCfg} (x, y)
        val path = dir ^ "/rf.rml"
        val () = MlPersist.writeFile (path, MlPersist.RfClassifier mRf)
        val hdr = MlPersist.inspectFile MlError.defaultLimits path
        val loaded = MlPersist.readFile MlError.defaultLimits path
        val rawBytes = MlPersist.encode (MlPersist.RfClassifier mRf)

        (* Craft a lying .rml bomb claiming n_features = 1000000000 in JSON *)
        val fakeMeta = Byte.stringToBytes
          "{\"format\":\"rml\",\"model_type\":\"LinearRegression\",\"params\":{\"n_features\":1000000000},\"version\":1}"
        val bombHdr = Word8Array.array (24, 0w0)
        val () =
          (Word8Array.update (bombHdr, 0, Word8.fromInt (Char.ord #"R"));
           Word8Array.update (bombHdr, 1, Word8.fromInt (Char.ord #"M"));
           Word8Array.update (bombHdr, 2, Word8.fromInt (Char.ord #"L"));
           Word8Array.update (bombHdr, 3, Word8.fromInt (Char.ord #"1"));
           Binary.setU32LE (bombHdr, 4, Word32.fromInt 1);
           Binary.setU64LE (bombHdr, 8, IntInf.fromInt (Word8Vector.length fakeMeta));
           Binary.setU64LE (bombHdr, 16, IntInf.fromInt 0))
        val bombBytes = Word8Vector.concat [Word8Array.vector bombHdr, fakeMeta]

        (* Deeply nested JSON (> maxJsonDepth = 4) *)
        val deepMeta = Byte.stringToBytes
          "{\"format\":\"rml\",\"model_type\":\"LabelEncoder\",\"params\":{\"classes\":[[[[[\"a\"]]]]]},\"version\":1}"
        val deepHdr = Word8Array.array (24, 0w0)
        val () =
          (Word8Array.update (deepHdr, 0, Word8.fromInt (Char.ord #"R"));
           Word8Array.update (deepHdr, 1, Word8.fromInt (Char.ord #"M"));
           Word8Array.update (deepHdr, 2, Word8.fromInt (Char.ord #"L"));
           Word8Array.update (deepHdr, 3, Word8.fromInt (Char.ord #"1"));
           Binary.setU32LE (deepHdr, 4, Word32.fromInt 1);
           Binary.setU64LE (deepHdr, 8, IntInf.fromInt (Word8Vector.length deepMeta));
           Binary.setU64LE (deepHdr, 16, IntInf.fromInt 0))
        val deepBytes = Word8Vector.concat [Word8Array.vector deepHdr, deepMeta]

        (* Cyclic tree constructed in safetensors inside .rml *)
        val cyclicMeta = Byte.stringToBytes
          "{\"format\":\"rml\",\"model_type\":\"DtRegressor\",\"params\":{\"n_features\":2,\"n_nodes\":1,\"n_trees\":1},\"version\":1}"
        val cyclicSt = TensorSafetensors.encode {
          metadata = [],
          tensors = [
            ("tree_node_counts", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 1]))),
            ("tree_feature", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 0]))),
            ("tree_threshold", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1], [1.0]))),
            ("tree_left_child", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 0]))),
            ("tree_right_child", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 0]))),
            ("tree_impurity", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1], [0.0]))),
            ("tree_n_samples", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 1]))),
            ("tree_w_samples", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1], [1.0]))),
            ("tree_value", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1, 1], [0.5])))
          ]
        }
        val cycHdr = Word8Array.array (24, 0w0)
        val () =
          (Word8Array.update (cycHdr, 0, Word8.fromInt (Char.ord #"R"));
           Word8Array.update (cycHdr, 1, Word8.fromInt (Char.ord #"M"));
           Word8Array.update (cycHdr, 2, Word8.fromInt (Char.ord #"L"));
           Word8Array.update (cycHdr, 3, Word8.fromInt (Char.ord #"1"));
           Binary.setU32LE (cycHdr, 4, Word32.fromInt 1);
           Binary.setU64LE (cycHdr, 8, IntInf.fromInt (Word8Vector.length cyclicMeta));
           Binary.setU64LE (cycHdr, 16, IntInf.fromInt (Word8Vector.length cyclicSt)))
        val cycBytes = Word8Vector.concat [Word8Array.vector cycHdr, cyclicMeta, cyclicSt]
      in
        check ("inspectFile matches RfClassifier",
          #version hdr = 1 andalso #modelType hdr = "RfClassifier" andalso not (List.null (#tensors hdr)));
        (case loaded of
           MlPersist.RfClassifier m2 =>
             check ("readFile RfClassifier parity", tensorApprox (1.0e~12, MlTree.predictProbaRf mRf x, MlTree.predictProbaRf m2 x))
         | _ => check ("readFile RfClassifier tag", false));
        Expect.raises ("rejects bad magic", isMlErr MlError.InvalidFormat,
          fn () => MlPersist.decode MlError.defaultLimits (Byte.stringToBytes "BAD!00000000000000000000"));
        Expect.raises ("rejects maxBytes limit", isMlErr MlError.LimitExceeded,
          fn () => MlPersist.decode (setMaxBytes (MlError.defaultLimits, IntInf.fromInt 32)) rawBytes);
        Expect.raises ("rejects tree limit in inspectHeader before decode", isMlErr MlError.LimitExceeded,
          fn () => MlPersist.inspectHeader (setSmallTreeLimits (MlError.defaultLimits, 2, 64, 1000)) rawBytes);
        Expect.raises ("rejects n_features bomb pre-allocation", isMlErr MlError.LimitExceeded,
          fn () => MlPersist.decode MlError.defaultLimits bombBytes);
        Expect.raises ("rejects deep JSON nesting", isMlErr MlError.LimitExceeded,
          fn () => MlPersist.decode (setMaxJsonDepth (MlError.defaultLimits, 4)) deepBytes);
        Expect.raises ("rejects cyclic .rml tree", isMlErr MlError.InvalidFormat,
          fn () => MlPersist.decode MlError.defaultLimits cycBytes)
      end)

  (* ---- 2. MlXgboostJson Tests ---- *)

  fun testXgboostJson () =
    withTempDir "xgb" (fn dir =>
      let
        (* Mixed numeric + categorical + NaN regressor and binary/multiclass classifiers *)
        val nanVal = 0.0 / 0.0
        val xCat = Tensor.fromList TensorDtype.f64 ([8, 2], [
          0.0, 1.0,  1.0, 2.0,  2.0, nanVal,  0.0, 3.0,
          1.0, 0.5,  2.0, 1.5,  0.0, 2.5,     1.0, nanVal
        ])
        val yReg = Tensor.fromList TensorDtype.f64 ([8], [1.0, 5.0, 2.0, 1.2, 4.8, 2.3, 1.1, 5.1])
        val yBin = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 1, 0, 0, 1, 0, 0, 1])

        val cfg : MlGbdt.config = {
          nEstimators = 6, learningRate = 0.25, maxDepth = 3,
          growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
          minChildWeight = 0.5, minSamplesLeaf = 1,
          regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
          subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
          categoricalFeatures = [0], monotonicConstraints = NONE, interactionConstraints = NONE,
          earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w42
        }
        val mReg = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.SquaredError} (xCat, yReg)
        val regJson = MlXgboostJson.encodeRegressor mReg
        val mReg2 = MlXgboostJson.decodeRegressor MlError.defaultLimits regJson

        val yPos = Tensor.fromList TensorDtype.f64 ([8], [1.0, 4.0, 2.0, 1.5, 5.0, 2.5, 1.2, 4.5])
        val mPois = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.Poisson} (xCat, yPos)
        val mPois2 = MlXgboostJson.decodeRegressor MlError.defaultLimits (MlXgboostJson.encodeRegressor mPois)

        val mBin = MlGbdt.fitClassifier cfg (xCat, yBin)
        val binJson = MlXgboostJson.encodeClassifier mBin
        val mBin2 = MlXgboostJson.decodeClassifier MlError.defaultLimits binJson

        val {x = xIris, y = yIris, ...} = MlDataset.loadIris ()
        val cfgIris : MlGbdt.config = {
          nEstimators = 5, learningRate = 0.2, maxDepth = 3,
          growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Hist {maxBins = 64},
          minChildWeight = 1.0, minSamplesLeaf = 1,
          regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
          subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
          categoricalFeatures = [], monotonicConstraints = NONE, interactionConstraints = NONE,
          earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w7
        }
        val mMul = MlGbdt.fitClassifier cfgIris (xIris, yIris)
        val mulPath = dir ^ "/iris_xgb.json"
        val () = MlXgboostJson.writeClassifierFile (mulPath, mMul)
        val mMul2 = MlXgboostJson.readClassifierFile MlError.defaultLimits mulPath

        (* TreeSHAP invariance check across XGBoost JSON round-trip *)
        val xClean = Tensor.fromList TensorDtype.f64 ([4, 2], [0.0, 1.0,  1.0, 2.0,  2.0, 1.5,  0.0, 3.0])
        val s1 = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mReg xClean
        val s2 = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mReg2 xClean

        (* Official XGBoost 2.0 categorical JSON golden payload (with NaN split_condition) *)
        val xgbCatGolden =
          "{\"version\":[2,0,3],\"learner\":{\"attributes\":{},\"feature_names\":[],\"feature_types\":[]," ^
          "\"learner_model_param\":{\"base_score\":\"0.5\",\"boost_from_average\":\"1\",\"num_class\":\"0\",\"num_feature\":\"2\",\"num_target\":\"1\"}," ^
          "\"objective\":{\"name\":\"reg:squarederror\"}," ^
          "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{" ^
          "\"gbtree_model_param\":{\"num_parallel_tree\":\"1\",\"num_trees\":\"1\"}," ^
          "\"tree_info\":[0]," ^
          "\"trees\":[{\"id\":0,\"tree_param\":{\"num_deleted\":\"0\",\"num_feature\":\"2\",\"num_nodes\":\"3\",\"size_leaf_vector\":\"1\"}," ^
          "\"left_children\":[1,-1,-1],\"right_children\":[2,-1,-1],\"parents\":[2147483647,0,0]," ^
          "\"split_indices\":[0,0,0],\"split_conditions\":[NaN,4.0,-2.0],\"default_left\":[1,0,0],\"split_type\":[1,0,0]," ^
          "\"base_weights\":[0.0,4.0,-2.0],\"sum_hessian\":[6.0,2.0,4.0],\"loss_changes\":[10.0,0.0,0.0]," ^
          "\"categories\":[0,2],\"categories_nodes\":[0],\"categories_segments\":[0],\"categories_sizes\":[2]}]}}}}"
        val mGold = MlXgboostJson.decodeRegressor MlError.defaultLimits xgbCatGolden
        val xGold = Tensor.fromList TensorDtype.f64 ([3, 2], [0.0, 0.0,  1.0, 0.0,  nanVal, 0.0])
        val yGoldPred = MlGbdt.predictRegressor mGold xGold

        (* Non-round 17-digit baseScore + exact 0.0 leaf/loss float lexemes *)
        val yOffset = Tensor.fromList TensorDtype.f64 ([8], [14.568590559161986, 15.1, 14.0, 14.2, 15.3, 14.8, 14.1, 14.47])
        val mOff = MlGbdt.fitRegressor {config = cfg, loss = MlGbdt.SquaredError} (xCat, yOffset)
        val offJsonStr = MlXgboostJson.encodeRegressor mOff
        val mOff2 = MlXgboostJson.decodeRegressor MlError.defaultLimits offJsonStr
        val offParsed = Json.parse offJsonStr
        val offLmp = valOf (Json.getIn (["learner", "learner_model_param"], offParsed))
        val offBsStr = valOf (Option.mapPartial Json.toStringVal (Json.getField ("base_score", offLmp)))
        val offTrees = valOf (Option.mapPartial Json.toArray (Json.getIn (["learner", "gradient_booster", "model", "trees"], offParsed)))
        fun allFloatTokens (treeObj : Json.value, field : string) : bool =
          case Option.mapPartial Json.toArray (Json.getField (field, treeObj)) of
            NONE => false
          | SOME xs =>
              List.all (fn Json.Number s => CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s
                         | _ => false) xs
        val floatTokensOk =
          List.all (fn t =>
            allFloatTokens (t, "base_weights")
            andalso allFloatTokens (t, "loss_changes")
            andalso allFloatTokens (t, "split_conditions")
            andalso allFloatTokens (t, "sum_hessian")) offTrees

        (* Cyclic XGBoost tree bomb *)
        val cycJson =
          "{\"version\":[2,0,0],\"learner\":{\"learner_model_param\":{\"base_score\":\"0.5\",\"num_class\":\"0\",\"num_feature\":\"2\"}," ^
          "\"objective\":{\"name\":\"reg:squarederror\"}," ^
          "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{\"gbtree_model_param\":{\"num_trees\":\"1\"},\"tree_info\":[0]," ^
          "\"trees\":[{\"tree_param\":{\"num_nodes\":\"3\"},\"left_children\":[1,0,-1],\"right_children\":[2,2,-1]," ^
          "\"split_indices\":[0,1,0],\"split_conditions\":[1.0,2.0,0.5],\"default_left\":[0,0,0]}]}}}}"
      in
        check ("XGBoost JSON regressor parity with NaN+cat",
          tensorApprox (1.0e~12, MlGbdt.predictRegressor mReg xCat, MlGbdt.predictRegressor mReg2 xCat));
        check ("XGBoost JSON Poisson parity",
          tensorApprox (1.0e~12, MlGbdt.predictRegressor mPois xCat, MlGbdt.predictRegressor mPois2 xCat));
        check ("XGBoost JSON binary classifier parity",
          tensorApprox (1.0e~12, MlGbdt.predictProba mBin xCat, MlGbdt.predictProba mBin2 xCat));
        check ("XGBoost JSON multiclass classifier parity",
          tensorApprox (1.0e~12, MlGbdt.predictProba mMul xIris, MlGbdt.predictProba mMul2 xIris));
        check ("TreeSHAP parity across XGBoost JSON round-trip",
          tensorApprox (1.0e~11, #values s1, #values s2));
        check ("XGBoost 2.0 categorical RIGHT routing + default_left semantics",
          approx (1.0e~12, Tensor.get (yGoldPred, [0]), ~1.5)   (* cat 0 in [0,2] -> right leaf -2.0 + 0.5 = -1.5 *)
          andalso approx (1.0e~12, Tensor.get (yGoldPred, [1]), 4.5) (* cat 1 not in [0,2] -> left leaf 4.0 + 0.5 = 4.5 *)
          andalso approx (1.0e~12, Tensor.get (yGoldPred, [2]), 4.5)); (* NaN with default_left=1 -> left leaf 4.0 + 0.5 = 4.5 *)
        check ("XGBoost JSON float array tokens and short base_score",
          floatTokensOk
          andalso String.size offBsStr <= 12
          andalso tensorApprox (1.0e~12, MlGbdt.predictRegressor mOff xCat, MlGbdt.predictRegressor mOff2 xCat));
        Expect.raises ("rejects cyclic XGBoost JSON tree", isMlErr MlError.InvalidFormat,
          fn () => MlXgboostJson.decodeRegressor MlError.defaultLimits cycJson);
        Expect.raises ("rejects XGBoost JSON maxTreeDepth", isMlErr MlError.LimitExceeded,
          fn () => MlXgboostJson.decodeClassifier (setSmallTreeLimits (MlError.defaultLimits, 100, 0, 1000)) binJson);
        Expect.raises ("rejects XGBoost JSON maxJsonDepth", isMlErr MlError.LimitExceeded,
          fn () => MlXgboostJson.decodeRegressor (setMaxJsonDepth (MlError.defaultLimits, 3)) regJson)
      end)

  (* ---- 3. MlLibsvm Tests ---- *)

  fun testLibsvmSparseAndModels () =
    withTempDir "libsvm" (fn dir =>
      let
        val libsvmText =
          "+1 1:2.5 3:4.0\r\n" ^
          "\n" ^
          "-1 2:1.25 4:3.5 \n" ^
          "0 1:0.5 4:1.0\n"
        val src = ByteSource.fromBytes (Byte.stringToBytes libsvmText)
        val {x, y, nFeatures} = MlLibsvm.readSparseSource MlError.defaultLimits src
        val () = ByteSource.close src
        val sparsePath = dir ^ "/data.libsvm"
        val () = MlLibsvm.writeSparseFile (sparsePath, {x = x, y = y})
        val {x = x2, y = y2, nFeatures = nf2} = MlLibsvm.readSparseFile MlError.defaultLimits sparsePath

        (* Multi-chunk streaming test over 2500 rows *)
        val manyRows = String.concat (List.tabulate (2500, fn i =>
          Int.toString (i mod 3) ^ " 1:" ^ Real.toString (Real.fromInt i * 0.5) ^ " 5:1.0\n"))
        val srcMany = ByteSource.fromBytes (Byte.stringToBytes manyRows)
        val {x = xMany, y = yMany, nFeatures = nfMany} = MlLibsvm.readSparseSource MlError.defaultLimits srcMany
        val () = ByteSource.close srcMany

        (* SVC binary with probability=true, SVC multiclass, and SVR *)
        val {x = xMoons, y = yMoons} = MlDataset.makeMoons {nSamples = 36, noise = 0.1, shuffle = true, seed = 0w2}
        val {x = xIris, y = yIris, ...} = MlDataset.loadIris ()
        val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {nSamples = 30, nFeatures = 3, nInformative = 2, nTargets = 1, noise = 0.1, bias = 0.5, seed = 0w5}

        val mSvcBin = MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.RbfKernel (SOME 0.5), tol = 1.0e~3, maxIter = 5000,
          shrinking = true, cacheSizeMb = 50.0, probability = true, seed = 0w3
        } (xMoons, yMoons)
        val svcBinTxt = MlLibsvm.encodeSvcModel mSvcBin
        val mSvcBin2 = MlLibsvm.decodeSvcModel MlError.defaultLimits svcBinTxt

        val mSvcMul = MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.PolyKernel {degree = 2, gamma = SOME 0.25, coef0 = 1.0},
          tol = 1.0e~3, maxIter = 5000, shrinking = true, cacheSizeMb = 50.0, probability = true, seed = 0w3
        } (xIris, yIris)
        val svcMulPath = dir ^ "/iris.model"
        val () = MlLibsvm.writeSvcModelFile (svcMulPath, mSvcMul)
        val mSvcMul2 = MlLibsvm.readSvcModelFile MlError.defaultLimits svcMulPath

        val mSvr = MlSvm.fitSvr MlSvm.defaultSvrConfig (xReg, yReg)
        val svrPath = dir ^ "/reg.model"
        val () = MlLibsvm.writeSvrModelFile (svrPath, mSvr)
        val mSvr2 = MlLibsvm.readSvrModelFile MlError.defaultLimits svrPath

        (* Unsorted label order in external LIBSVM .model (label 0 1 instead of 1 0) *)
        val extBinModel =
          "svm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv 2\nrho 0.5\nlabel 0 1\nnr_sv 1 1\nSV\n" ^
          "1.0 1:1.0 2:0.0 \n" ^
          "-1.0 1:-1.0 2:0.0 \n"
        val mExt = MlLibsvm.decodeSvcModel MlError.defaultLimits extBinModel
        val xProbe = Tensor.fromList TensorDtype.f64 ([2, 2], [2.0, 0.0,  ~2.0, 0.0])
        val pExt = MlLibsvm.decodeSvcModel MlError.defaultLimits extBinModel
      in
        check ("LIBSVM sparse dimensions and 0-based indices",
          nFeatures = 4 andalso nf2 = 4
          andalso SparseMat.rows x = 3 andalso SparseMat.nnz x = 6
          andalso tensorApprox (1.0e~12, SparseMat.toTensor x, SparseMat.toTensor x2)
          andalso tensorApprox (1.0e~12, y, y2));
        check ("LIBSVM streaming 2500 rows",
          SparseMat.rows xMany = 2500 andalso nfMany = 5 andalso Tensor.size yMany = 2500);
        check ("LIBSVM binary SVC .model parity",
          tensorApprox (1.0e~12, MlSvm.decisionFunctionSvc mSvcBin xMoons, MlSvm.decisionFunctionSvc mSvcBin2 xMoons)
          andalso tensorApprox (1.0e~12, MlSvm.predictProbaSvc mSvcBin xMoons, MlSvm.predictProbaSvc mSvcBin2 xMoons));
        check ("LIBSVM multiclass SVC .model parity",
          tensorApprox (1.0e~12, MlSvm.decisionFunctionSvc mSvcMul xIris, MlSvm.decisionFunctionSvc mSvcMul2 xIris)
          andalso tensorApprox (1.0e~12, MlSvm.predictProbaSvc mSvcMul xIris, MlSvm.predictProbaSvc mSvcMul2 xIris));
        check ("LIBSVM SVR .model parity",
          tensorApprox (1.0e~12, MlSvm.predictSvr mSvr xReg, MlSvm.predictSvr mSvr2 xReg));
        check ("LIBSVM external ascending label 0 1 sign mapping",
          Tensor.toList (MlSvm.predictSvc pExt xProbe) = [Int64.fromInt 0, Int64.fromInt 1]
          andalso ignore mExt = ());

        (* Streaming bomb & invalid format checks *)
        Expect.raises ("rejects 0-based index in LIBSVM stream", isMlErr MlError.InvalidFormat,
          fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 0:1.0\n")));
        Expect.raises ("rejects negative index in LIBSVM stream", isMlErr MlError.InvalidFormat,
          fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 -1:1.0\n")));
        Expect.raises ("rejects non-increasing index in LIBSVM stream", isMlErr MlError.InvalidFormat,
          fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 3:1.0 2:2.0\n")));
        Expect.raises ("rejects duplicate index in LIBSVM stream", isMlErr MlError.InvalidFormat,
          fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 2:1.0 2:2.0\n")));
        Expect.raises ("rejects feature index > maxFeatures pre-allocation", isMlErr MlError.LimitExceeded,
          fn () => MlLibsvm.readSparseSource (setSparseLimits (MlError.defaultLimits, 100, 10))
                     (ByteSource.fromBytes (Byte.stringToBytes "1 2000000000:1.0\n")));
        Expect.raises ("rejects sample count > maxSamples", isMlErr MlError.LimitExceeded,
          fn () => MlLibsvm.readSparseSource (setSparseLimits (MlError.defaultLimits, 2, 100))
                     (ByteSource.fromBytes (Byte.stringToBytes "1 1:1.0\n0 1:2.0\n1 1:3.0\n")));
        Expect.raises ("rejects non-finite value in LIBSVM stream", isMlErr MlError.NonFiniteInput,
          fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 1:NaN\n")));
        Expect.raises ("rejects empty LIBSVM stream", isMlErr MlError.EmptyData,
          fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "\n  \n")));
        Expect.raises ("rejects SVM .model maxSupportVectors", isMlErr MlError.LimitExceeded,
          fn () => MlLibsvm.decodeSvcModel (setSvmLimits (MlError.defaultLimits, 100, 1, 100)) svcBinTxt);
        let
          val svRows10 = String.concat (List.tabulate (10, fn i =>
            (if i < 5 then "1.0 " else "-1.0 ") ^ "1000:1.0 \n"))
          val sparseBombSvc =
            "svm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv 10\nrho 0.0\nlabel 0 1\nnr_sv 5 5\nSV\n" ^ svRows10
          val sparseBombSvr =
            "svm_type epsilon_svr\nkernel_type linear\nnr_class 2\ntotal_sv 10\nrho 0.0\nSV\n" ^ svRows10
          val bombLim = setMaxBytes (setSvmLimits (MlError.defaultLimits, 100, 100, 10000), IntInf.fromInt 10000)
        in
          Expect.raises ("rejects SVC .model totalSV * nFeat * 8 > maxBytes pre-allocation",
            isMlErr MlError.LimitExceeded,
            fn () => MlLibsvm.decodeSvcModel bombLim sparseBombSvc);
          Expect.raises ("rejects SVR .model totalSV * nFeat * 8 > maxBytes pre-allocation",
            isMlErr MlError.LimitExceeded,
            fn () => MlLibsvm.decodeSvrModel bombLim sparseBombSvr)
        end
      end)

  (* ---- 4. MlPmml Tests ---- *)

  fun checkPmmlDoc (label : string, doc : Xml.document, expectedChildTag : string) : unit =
    let
      val xmlStr = MlPmml.toString doc
      val parsed = Xml.parse xmlStr
      val root = #root parsed
      val rootName = #name root
      val kids = Xml.childElements root
      val hasExpected = List.exists (fn e => #localName (#name e) = expectedChildTag) kids
      val hasDict = List.exists (fn e => #localName (#name e) = "DataDictionary") kids
    in
      check (label ^ " PMML 4.4 namespace, version, and " ^ expectedChildTag,
        #localName rootName = "PMML"
        andalso #uri rootName = SOME MlPmml.pmmlNamespace
        andalso Xml.attrVal (root, "version") = SOME MlPmml.pmmlVersion
        andalso hasDict
        andalso hasExpected)
    end

  fun testPmmlExports () =
    withTempDir "pmml" (fn dir =>
      let
        val {x = xIris, y = yIris, ...} = MlDataset.loadIris ()
        val {x = xMoons, y = yMoons} = MlDataset.makeMoons {nSamples = 30, noise = 0.1, shuffle = true, seed = 0w1}
        val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {nSamples = 30, nFeatures = 4, nInformative = 2, nTargets = 1, noise = 0.1, bias = 0.0, seed = 0w1}
        val fNames4 = SOME (Vector.fromList ["f0", "f1", "f2", "f3"])
        val fNames2 = SOME (Vector.fromList ["x0", "x1"])

        val mLr = MlLinear.fitLinearRegression {fitIntercept = true} (xReg, yReg)
        val mLogBin = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xMoons, yMoons)
        val mLogMul = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xIris, yIris)
        val mDt = MlTree.fitDtClassifier {criterion = MlTree.Gini, config = MlTree.defaultTreeConfig}
                    {x = xIris, y = yIris, sampleWeight = NONE}
        val mRf = MlTree.fitRfClassifier {criterion = MlTree.Gini,
                    config = {nEstimators = 3, tree = MlTree.defaultTreeConfig, bootstrap = false, oobScore = false, maxSamples = NONE}}
                    (xIris, yIris)
        val mGb = MlGbdt.fitClassifier {
          nEstimators = 3, learningRate = 0.2, maxDepth = 2,
          growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
          minChildWeight = 1.0, minSamplesLeaf = 1,
          regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
          subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
          categoricalFeatures = [], monotonicConstraints = NONE, interactionConstraints = NONE,
          earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w1
        } (xIris, yIris)
        val mSvc = MlSvm.fitSvc MlSvm.defaultSvcConfig (xMoons, yMoons)
        val mKm = MlCluster.fitKMeans {nClusters = 3, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan, nInit = 1, maxIter = 20, tol = 1.0e~3, seed = 0w1} xIris
        val mNbG = MlLinear.fitGaussianNb {varSmoothing = 1.0e~9} (xIris, yIris)
        val mNbM = MlLinear.fitMultinomialNb {alpha = 1.0, fitPrior = true}
                     (MlMatrix.Dense (Tensor.add (Tensor.abs xIris, Tensor.scalar TensorDtype.f64 0.1)), yIris)

        val dLr = MlPmml.exportLinearRegression {featureNames = fNames4, targetName = SOME "y"} mLr
        val dLogBin = MlPmml.exportLogisticRegression {featureNames = fNames2, targetName = SOME "cls"} mLogBin
        val dLogMul = MlPmml.exportLogisticRegression {featureNames = fNames4, targetName = SOME "species"} mLogMul
        val dDt = MlPmml.exportDecisionTree {featureNames = fNames4, targetName = SOME "species"} mDt
        val dRf = MlPmml.exportRandomForest {featureNames = fNames4, targetName = SOME "species"} mRf
        val dGb = MlPmml.exportGbdt {featureNames = fNames4, targetName = SOME "species"} mGb
        val dSvc = MlPmml.exportSvc {featureNames = fNames2, targetName = SOME "cls"} mSvc
        val dKm = MlPmml.exportKMeans {featureNames = fNames4} mKm
        val dNbG = MlPmml.exportNaiveBayes {featureNames = fNames4, targetName = SOME "species"} mNbG
        val dNbM = MlPmml.exportNaiveBayes {featureNames = fNames4, targetName = SOME "species"} mNbM

        val pmmlPath = dir ^ "/iris_dt.pmml"
        val () = MlPmml.writeFile (pmmlPath, dDt)
        val parsedFile = Xml.parseFile XmlConfig.default pmmlPath
      in
        checkPmmlDoc ("LinearRegression", dLr, "RegressionModel");
        checkPmmlDoc ("LogisticRegression binary", dLogBin, "RegressionModel");
        checkPmmlDoc ("LogisticRegression multi", dLogMul, "RegressionModel");
        checkPmmlDoc ("DecisionTree", dDt, "TreeModel");
        checkPmmlDoc ("RandomForest", dRf, "MiningModel");
        checkPmmlDoc ("Gbdt", dGb, "MiningModel");
        checkPmmlDoc ("Svc", dSvc, "SupportVectorMachineModel");
        checkPmmlDoc ("KMeans", dKm, "ClusteringModel");
        checkPmmlDoc ("NaiveBayes Gaussian", dNbG, "NaiveBayesModel");
        checkPmmlDoc ("NaiveBayes Multinomial", dNbM, "NaiveBayesModel");
        check ("writeFile PMML round-trip", #localName (#name (#root parsedFile)) = "PMML");
        Expect.raises ("rejects mismatched featureNames length", isMlErr MlError.ShapeMismatch,
          fn () => MlPmml.exportLinearRegression {featureNames = SOME (Vector.fromList ["only_one"]), targetName = NONE} mLr)
      end)

  fun testHardeningRegressions () =
    let
      (* 1. MlPersist: OneHotEncoder ignore & OrdinalEncoder use_encoded_value round-trip *)
      val xCat = Tensor.fromList TensorDtype.f64 ([4, 2], [1.0, 10.0,  2.0, 20.0,  1.0, 20.0,  3.0, 10.0])
      val xUnseen = Tensor.fromList TensorDtype.f64 ([2, 2], [99.0, 10.0,  2.0, 999.0])
      val mOhIgn = MlPreproc.fitOneHot {handleUnknown = "ignore"} xCat
      val mOrdUnk = MlPreproc.fitOrdinalEncoder {handleUnknown = "use_encoded_value", unknownValue = SOME ~7.5} xCat
      val () =
        (case roundTrip (MlPersist.OneHotEncoder mOhIgn) of
           MlPersist.OneHotEncoder m2 =>
             check ("OneHotEncoder handleUnknown=ignore parity",
               tensorApprox (1.0e~12, MlPreproc.transformOneHotDense mOhIgn xUnseen, MlPreproc.transformOneHotDense m2 xUnseen))
         | _ => check ("OneHotEncoder ignore tag", false))
      val () =
        (case roundTrip (MlPersist.OrdinalEncoder mOrdUnk) of
           MlPersist.OrdinalEncoder m2 =>
             check ("OrdinalEncoder use_encoded_value parity",
               tensorApprox (1.0e~12, MlPreproc.transformOrdinalEncoder mOrdUnk xUnseen, MlPreproc.transformOrdinalEncoder m2 xUnseen))
         | _ => check ("OrdinalEncoder unk tag", false))

      fun buildRmlBytes (metaStr : string, stBytes : Word8Vector.vector) : Word8Vector.vector =
        let
          val metaBytes = Byte.stringToBytes metaStr
          val hdr = Word8Array.array (24, 0w0)
        in
          Word8Array.update (hdr, 0, Word8.fromInt (Char.ord #"R"));
          Word8Array.update (hdr, 1, Word8.fromInt (Char.ord #"M"));
          Word8Array.update (hdr, 2, Word8.fromInt (Char.ord #"L"));
          Word8Array.update (hdr, 3, Word8.fromInt (Char.ord #"1"));
          Binary.setU32LE (hdr, 4, Word32.fromInt 1);
          Binary.setU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes));
          Binary.setU64LE (hdr, 16, IntInf.fromInt (Word8Vector.length stBytes));
          Word8Vector.concat [Word8Array.vector hdr, metaBytes, stBytes]
        end

      (* Duplicate JSON key in .rml metadata *)
      val dupKeyRml =
        buildRmlBytes (
          "{\"format\":\"rml\",\"model_type\":\"LabelEncoder\",\"params\":{\"n_classes\":1,\"n_classes\":2,\"classes\":[\"a\"]},\"version\":1}",
          Word8Vector.fromList [])

      (* Lying params.n_features=1 with coef tensor shape [10] exceeding maxFeatures=4 *)
      val lyingCoefSt = TensorSafetensors.encode {
        metadata = [],
        tensors = [
          ("coef", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [10])),
          ("intercept", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [1]))
        ]
      }
      val lyingCoefRml =
        buildRmlBytes (
          "{\"format\":\"rml\",\"model_type\":\"LinearRegression\",\"params\":{\"n_features\":1},\"version\":1}",
          lyingCoefSt)

      (* Half-leaf / unreachable node in .rml CART tree *)
      val orphanTreeSt = TensorSafetensors.encode {
        metadata = [],
        tensors = [
          ("tree_node_counts", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 2]))),
          ("tree_feature", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [~1, ~1]))),
          ("tree_threshold", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([2], [0.0, 0.0]))),
          ("tree_left_child", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [~1, ~1]))),
          ("tree_right_child", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [~1, ~1]))),
          ("tree_impurity", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([2], [0.0, 0.0]))),
          ("tree_n_samples", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [1, 1]))),
          ("tree_w_samples", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([2], [1.0, 1.0]))),
          ("tree_value", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([2, 1], [0.5, 0.5])))
        ]
      }
      val orphanTreeRml =
        buildRmlBytes (
          "{\"format\":\"rml\",\"model_type\":\"DtRegressor\",\"params\":{\"n_features\":2,\"n_nodes\":2,\"n_trees\":1},\"version\":1}",
          orphanTreeSt)

      (* Non-monotonic gbdt_cat_offsets amplification bomb *)
      val catBombSt = TensorSafetensors.encode {
        metadata = [],
        tensors = [
          ("base_score", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1], [0.0]))),
          ("learning_rate", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([1], [1.0]))),
          ("gbdt_node_counts", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt 3]))),
          ("gbdt_feature", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, ~1, ~1]))),
          ("gbdt_threshold", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([3], [0.0, 0.0, 0.0]))),
          ("gbdt_default_left", DynTensor.U8 (Tensor.fromList TensorDtype.u8 ([3], [0w1, 0w0, 0w0]))),
          ("gbdt_left_child", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [1, ~1, ~1]))),
          ("gbdt_right_child", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [2, ~1, ~1]))),
          ("gbdt_gain", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([3], [1.0, 0.0, 0.0]))),
          ("gbdt_cover", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([3], [2.0, 1.0, 1.0]))),
          ("gbdt_value", DynTensor.F64 (Tensor.fromList TensorDtype.f64 ([3], [0.0, 1.0, 2.0]))),
          ("gbdt_has_cat", DynTensor.U8 (Tensor.fromList TensorDtype.u8 ([3], [0w1, 0w0, 0w1]))),
          ("gbdt_cat_offsets", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 2, 0, 2]))),
          ("gbdt_cat_values", DynTensor.I64 (Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [0, 1])))
        ]
      }
      val catBombRml =
        buildRmlBytes (
          "{\"format\":\"rml\",\"model_type\":\"HistGbdtRegressor\",\"params\":{\"loss\":{\"kind\":\"squared_error\"},\"n_features\":2,\"n_nodes\":3,\"n_trees\":1},\"version\":1}",
          catBombSt)

      (* 2. MlXgboostJson: 1.e5 parsing, trailing garbage, duplicate keys, overlapping cat segments, Poisson underflow *)
      fun xgbRegWithBs (bs : string) : string =
        "{\"version\":[2,0,3],\"learner\":{\"learner_model_param\":{\"base_score\":\"" ^ bs ^
        "\",\"num_class\":\"0\",\"num_feature\":\"2\"},\"objective\":{\"name\":\"reg:squarederror\"}," ^
        "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{\"gbtree_model_param\":{\"num_trees\":\"1\"}," ^
        "\"tree_info\":[0],\"trees\":[{\"tree_param\":{\"num_nodes\":\"1\"},\"left_children\":[-1],\"right_children\":[-1]," ^
        "\"split_indices\":[0],\"split_conditions\":[0.0],\"default_left\":[0]}]}}}}"
      val mXgb1e5 = MlXgboostJson.decodeRegressor MlError.defaultLimits (xgbRegWithBs "1.e5")
      val xProbe2 = Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0])
      val xgbDupKey =
        "{\"learner\":{\"learner_model_param\":{\"base_score\":\"0.5\",\"base_score\":\"1.5\",\"num_class\":\"0\",\"num_feature\":\"2\"}," ^
        "\"objective\":{\"name\":\"reg:squarederror\"},\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{" ^
        "\"gbtree_model_param\":{\"num_trees\":\"1\"},\"trees\":[{\"tree_param\":{\"num_nodes\":\"1\"}," ^
        "\"left_children\":[-1],\"right_children\":[-1],\"split_indices\":[0],\"split_conditions\":[0.0],\"default_left\":[0]}]}}}}"
      val xgbOverlapCat =
        "{\"learner\":{\"learner_model_param\":{\"base_score\":\"0.5\",\"num_class\":\"0\",\"num_feature\":\"2\"}," ^
        "\"objective\":{\"name\":\"reg:squarederror\"},\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{" ^
        "\"gbtree_model_param\":{\"num_trees\":\"1\"},\"trees\":[{\"tree_param\":{\"num_nodes\":\"5\"}," ^
        "\"left_children\":[1,3,-1,-1,-1],\"right_children\":[2,4,-1,-1,-1],\"split_indices\":[0,1,0,0,0]," ^
        "\"split_conditions\":[NaN,NaN,1.0,2.0,3.0],\"default_left\":[0,0,0,0,0],\"split_type\":[1,1,0,0,0]," ^
        "\"categories\":[0,1],\"categories_nodes\":[0,1],\"categories_segments\":[0,0],\"categories_sizes\":[2,2]}]}}}}"
      val mPoisExtreme = MlGbdt.fromRegressorSpec {
        baseScore = ~1000.0,
        trees = Vector.fromList [{nodes = Vector.fromList [{
          feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
          leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = 1000.5
        }]}],
        nFeatures = 2,
        learningRate = 1.0,
        loss = MlGbdt.Poisson
      }
      val mPoisExtreme2 = MlXgboostJson.decodeRegressor MlError.defaultLimits (MlXgboostJson.encodeRegressor mPoisExtreme)

      (* 3. MlLibsvm: 1.e5 parsing, strict syntax rejections, multi-chunk single long line, duplicate header, nr_sv overflow *)
      val src1e5 = ByteSource.fromBytes (Byte.stringToBytes "1.e2 1:1.e5 2:2.\n")
      val {x = x1e5, y = y1e5, nFeatures = nf1e5} = MlLibsvm.readSparseSource MlError.defaultLimits src1e5
      val () = ByteSource.close src1e5
      val longPairs = String.concatWith " " (List.tabulate (8000, fn i => Int.toString (i + 1) ^ ":1.0"))
      val longLineSrc = ByteSource.fromBytes (Byte.stringToBytes ("1 " ^ longPairs ^ "\n"))
      val {x = xLong, nFeatures = nfLong, ...} = MlLibsvm.readSparseSource MlError.defaultLimits longLineSrc
      val () = ByteSource.close longLineSrc
      val dupHdrSvc =
        "svm_type c_svc\nsvm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv 2\nrho 0\nlabel 0 1\nnr_sv 1 1\nSV\n1.0 1:1.0\n-1.0 1:2.0\n"
      val overflowNrSv =
        "svm_type c_svc\nkernel_type linear\nnr_class 2\ntotal_sv 2\nrho 0\nlabel 0 1\nnr_sv 1073741823 1073741823\nSV\n1.0 1:1.0\n-1.0 1:2.0\n"
      val badPrecompSvc =
        "svm_type c_svc\nkernel_type precomputed\nnr_class 2\ntotal_sv 2\nrho 0\nlabel 0 1\nnr_sv 1 1\nSV\n1.0 0:1.5\n-1.0 0:2\n"

      (* 4. MlPmml: duplicate names, target collision, illegal XML char, GBDT margin collision *)
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {nSamples = 20, nFeatures = 2, nInformative = 2, nTargets = 1, noise = 0.1, bias = 0.0, seed = 0w1}
      val mLr = MlLinear.fitLinearRegression {fitIntercept = true} (xReg, yReg)
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {nSamples = 20, noise = 0.1, shuffle = true, seed = 0w1}
      val mGbBin = MlGbdt.fitClassifier {
        nEstimators = 2, learningRate = 0.2, maxDepth = 2,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = NONE, interactionConstraints = NONE,
        earlyStoppingRounds = NONE, valFraction = 0.1, seed = 0w1
      } (xMoons, yMoons)
      val dGbCollide = MlPmml.exportGbdt {
        featureNames = SOME (Vector.fromList ["gbdt_margin", "x1"]),
        targetName = SOME "cls"
      } mGbBin
    in
      Expect.raises ("MlPersist rejects duplicate JSON keys", isMlErr MlError.InvalidFormat,
        fn () => MlPersist.decode MlError.defaultLimits dupKeyRml);
      Expect.raises ("MlPersist enforces maxFeatures on coef pre-decode", isMlErr MlError.LimitExceeded,
        fn () => MlPersist.inspectHeader (setSparseLimits (MlError.defaultLimits, 1000, 4)) lyingCoefRml);
      Expect.raises ("MlPersist rejects unreachable CART tree nodes", isMlErr MlError.InvalidFormat,
        fn () => MlPersist.decode MlError.defaultLimits orphanTreeRml);
      Expect.raises ("MlPersist rejects non-monotonic gbdt_cat_offsets bomb", isMlErr MlError.InvalidFormat,
        fn () => MlPersist.decode MlError.defaultLimits catBombRml);
      check ("MlXgboostJson parses 1.e5 base_score exactly",
        approx (1.0e~9, Tensor.get (MlGbdt.predictRegressor mXgb1e5 xProbe2, [0]), 100000.0));
      Expect.raises ("MlXgboostJson rejects trailing garbage in base_score", isMlErr MlError.InvalidFormat,
        fn () => MlXgboostJson.decodeRegressor MlError.defaultLimits (xgbRegWithBs "0.5abc"));
      Expect.raises ("MlXgboostJson rejects SML tilde in base_score", isMlErr MlError.InvalidFormat,
        fn () => MlXgboostJson.decodeRegressor MlError.defaultLimits (xgbRegWithBs "~0.5"));
      Expect.raises ("MlXgboostJson rejects duplicate JSON keys", isMlErr MlError.InvalidFormat,
        fn () => MlXgboostJson.decodeRegressor MlError.defaultLimits xgbDupKey);
      Expect.raises ("MlXgboostJson rejects overlapping categories segments", isMlErr MlError.InvalidFormat,
        fn () => MlXgboostJson.decodeRegressor MlError.defaultLimits xgbOverlapCat);
      check ("MlXgboostJson Poisson extreme negative baseScore round-trips",
        tensorApprox (1.0e~9, MlGbdt.predictRegressor mPoisExtreme xProbe2, MlGbdt.predictRegressor mPoisExtreme2 xProbe2));
      check ("MlLibsvm parses 1.e5 and 2. accurately",
        nf1e5 = 2 andalso approx (1.0e~9, Tensor.get (y1e5, [0]), 100.0)
        andalso approx (1.0e~9, Tensor.get (SparseMat.toTensor x1e5, [0, 0]), 100000.0)
        andalso approx (1.0e~9, Tensor.get (SparseMat.toTensor x1e5, [0, 1]), 2.0));
      check ("MlLibsvm streams multi-chunk single line",
        SparseMat.rows xLong = 1 andalso nfLong = 8000 andalso SparseMat.nnz xLong = 8000);
      Expect.raises ("MlLibsvm rejects trailing garbage in real token", isMlErr MlError.InvalidFormat,
        fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 1:1.5abc\n")));
      Expect.raises ("MlLibsvm rejects SML tilde in real token", isMlErr MlError.InvalidFormat,
        fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 1:~1.5\n")));
      Expect.raises ("MlLibsvm rejects +-1.5 sign sequence", isMlErr MlError.InvalidFormat,
        fn () => MlLibsvm.readSparseSource MlError.defaultLimits (ByteSource.fromBytes (Byte.stringToBytes "1 1:+-1.5\n")));
      Expect.raises ("MlLibsvm rejects duplicate header key", isMlErr MlError.InvalidFormat,
        fn () => MlLibsvm.decodeSvcModel MlError.defaultLimits dupHdrSvc);
      Expect.raises ("MlLibsvm rejects nr_sv sum overflow without Overflow exn", isMlErr MlError.InvalidFormat,
        fn () => MlLibsvm.decodeSvcModel MlError.defaultLimits overflowNrSv);
      Expect.raises ("MlLibsvm rejects fractional precomputed SV index", isMlErr MlError.InvalidFormat,
        fn () => MlLibsvm.decodeSvcModel MlError.defaultLimits badPrecompSvc);
      Expect.raises ("MlPmml rejects duplicate featureNames", isMlErr MlError.InvalidInput,
        fn () => MlPmml.exportLinearRegression {featureNames = SOME (Vector.fromList ["a", "a"]), targetName = NONE} mLr);
      Expect.raises ("MlPmml rejects targetName colliding with featureName", isMlErr MlError.InvalidInput,
        fn () => MlPmml.exportLinearRegression {featureNames = SOME (Vector.fromList ["a", "target"]), targetName = NONE} mLr);
      Expect.raises ("MlPmml rejects illegal XML control char in featureName", isMlErr MlError.InvalidInput,
        fn () => MlPmml.exportLinearRegression {featureNames = SOME (Vector.fromList ["a\000b", "c"]), targetName = NONE} mLr);
      Expect.raises ("MlPmml rejects invalid UTF-8 in targetName", isMlErr MlError.InvalidInput,
        fn () => MlPmml.exportLinearRegression {featureNames = NONE, targetName = SOME "\255"} mLr);
      checkPmmlDoc ("Gbdt with gbdt_margin feature name", dGbCollide, "MiningModel")
    end

  val tests =
    Test.describe "ml/io"
      [Test.it "persist-linear-and-preproc" testPersistLinearAndPreproc,
       Test.it "persist-trees-svm-gp-cluster-dim-calib" testPersistTreesSvmGpClusterDimCalib,
       Test.it "persist-file-and-bombs" testPersistFileAndBombs,
       Test.it "xgboost-json" testXgboostJson,
       Test.it "libsvm-sparse-and-models" testLibsvmSparseAndModels,
       Test.it "pmml-exports" testPmmlExports,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure MlIoTestsMain =
  Main (struct val name = "ml/io" val tests = MlIoTests.tests end)
val () = MlIoTestsMain.main ()
