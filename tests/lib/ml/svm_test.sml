(* libraries: test/unit random tensor sparse math/float stats/core ml *)
(* Unit tests for MlSvm (LIBSVM SMO Svc/NuSvc/Svr/NuSvr/OneClassSvm across
   all 5 kernels + Platt calibration + KKT certificates, LIBLINEAR LinearSvc/
   LinearSvr over dense & sparse CSR, from*Spec round-trips, NonFiniteInput
   fast-fail, and MlPipe adapters). *)
structure MlSvmTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  val nanVal : real = 0.0 / 0.0
  val infVal : real = 1.0 / 0.0

  fun testSvcBinaryAndAllKernels () =
    let
      (* Linearly separable 2D dataset *)
      val xLin = Tensor.fromList TensorDtype.f64 ([8, 2], [
        ~2.0, ~1.5,
        ~1.5, ~2.0,
        ~1.0, ~1.2,
        ~2.5, ~0.5,
         2.0,  1.5,
         1.5,  2.0,
         1.0,  1.2,
         2.5,  0.5
      ])
      val yLin = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 0, 0, 0, 1, 1, 1, 1])
      val cfgLin = {
        c = 10.0, kernel = MlSvm.LinearKernel, tol = 1.0e~4, maxIter = 10000,
        shrinking = true, cacheSizeMb = 50.0, probability = false, seed = 0w11
      }
      val mLin = MlSvm.fitSvc cfgLin (xLin, yLin)
      val predLin = MlSvm.predictSvc mLin xLin
      val decLin = MlSvm.decisionFunctionSvc mLin xLin
      val kktLin = MlSvm.svcKktViolation mLin
      val svInfo = MlSvm.svcSupportVectors mLin

      (* Shrinking disabled vs enabled parity *)
      val mNoShrink = MlSvm.fitSvc {
        c = 10.0, kernel = MlSvm.LinearKernel, tol = 1.0e~4, maxIter = 10000,
        shrinking = false, cacheSizeMb = 50.0, probability = false, seed = 0w11
      } (xLin, yLin)
      val decNoShrink = MlSvm.decisionFunctionSvc mNoShrink xLin

      (* Tiny LRU cache forcing evictions vs large cache *)
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {
        nSamples = 80, noise = 0.08, shuffle = true, seed = 0w42
      }
      val mRbfBig = MlSvm.fitSvc {
        c = 5.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~4, maxIter = 20000,
        shrinking = true, cacheSizeMb = 50.0, probability = false, seed = 0w1
      } (xMoons, yMoons)
      val mRbfTinyCache = MlSvm.fitSvc {
        c = 5.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~4, maxIter = 20000,
        shrinking = true, cacheSizeMb = 0.0001, probability = false, seed = 0w1
      } (xMoons, yMoons)
      val accRbf = MlMetrics.accuracy {
        yTrue = yMoons, yPred = MlSvm.predictSvc mRbfBig xMoons, sampleWeight = NONE
      }
      val svRbf = MlSvm.svcSupportVectors mRbfBig
      val gammaResolvedOk =
        case #kernel svRbf of
          MlSvm.RbfKernel (SOME g) => Real.isFinite g andalso g > 0.0
        | _ => false

      (* PolyKernel on concentric circles *)
      val {x = xCirc, y = yCirc} = MlDataset.makeCircles {
        nSamples = 80, noise = 0.05, factor = 0.4, shuffle = true, seed = 0w7
      }
      val mPoly = MlSvm.fitSvc {
        c = 10.0, kernel = MlSvm.PolyKernel {degree = 2, gamma = NONE, coef0 = 1.0},
        tol = 1.0e~3, maxIter = 20000, shrinking = true, cacheSizeMb = 10.0,
        probability = false, seed = 0w7
      } (xCirc, yCirc)
      val accPoly = MlMetrics.accuracy {
        yTrue = yCirc, yPred = MlSvm.predictSvc mPoly xCirc, sampleWeight = NONE
      }

      (* SigmoidKernel *)
      val mSig = MlSvm.fitSvc {
        c = 1.0, kernel = MlSvm.SigmoidKernel {gamma = SOME 0.2, coef0 = 0.0},
        tol = 1.0e~3, maxIter = 10000, shrinking = true, cacheSizeMb = 10.0,
        probability = false, seed = 0w9
      } (xLin, yLin)

      (* PrecomputedKernel parity with LinearKernel *)
      val gramTrain = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.Trans,
        alpha = 1.0, a = xLin, b = xLin, beta = 0.0, c = NONE
      }
      val mPre = MlSvm.fitSvc {
        c = 10.0, kernel = MlSvm.PrecomputedKernel, tol = 1.0e~4, maxIter = 10000,
        shrinking = true, cacheSizeMb = 10.0, probability = false, seed = 0w11
      } (gramTrain, yLin)
      val predPre = MlSvm.predictSvc mPre gramTrain
      val decPre = MlSvm.decisionFunctionSvc mPre gramTrain
    in
      check ("LinearKernel Svc classifies separable data 100% and satisfies KKT",
        Tensor.toList predLin = Tensor.toList yLin
        andalso kktLin <= 1.0e~4
        andalso Tensor.get (decLin, [0]) < 0.0
        andalso Tensor.get (decLin, [4]) > 0.0);
      check ("LinearKernel shrinking vs no-shrinking parity",
        Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (decLin, decNoShrink));
      check ("svcSupportVectors metadata shapes are valid",
        Tensor.shape (#classes svInfo) = [2]
        andalso Tensor.shape (#nSupport svInfo) = [2]
        andalso #1 (case Tensor.shape (#dualCoef svInfo) of [r, c] => (r, c) | _ => (0, 0)) = 1
        andalso Tensor.shape (#intercept svInfo) = [1]);
      check ("RbfKernel resolves gamma, solves moons > 95%, and tiny cache matches big cache",
        gammaResolvedOk
        andalso accRbf >= 0.95
        andalso MlSvm.svcKktViolation mRbfBig <= 1.0e~4
        andalso Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
                  (MlSvm.decisionFunctionSvc mRbfBig xMoons,
                   MlSvm.decisionFunctionSvc mRbfTinyCache xMoons));
      check ("PolyKernel degree=2 solves concentric circles > 95%",
        accPoly >= 0.95 andalso MlSvm.svcKktViolation mPoly <= 1.0e~3);
      check ("SigmoidKernel satisfies KKT tolerance",
        MlSvm.svcKktViolation mSig <= 1.0e~3);
      check ("PrecomputedKernel matches LinearKernel predictions and decision values",
        Tensor.toList predPre = Tensor.toList predLin
        andalso Tensor.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (decPre, decLin))
    end

  fun testSvcMulticlassAndPlatt () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val mNoProb = MlSvm.fitSvc {
        c = 2.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 50000,
        shrinking = true, cacheSizeMb = 50.0, probability = false, seed = 0w101
      } (x, y)
      val mProb = MlSvm.fitSvc {
        c = 2.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 50000,
        shrinking = true, cacheSizeMb = 50.0, probability = true, seed = 0w101
      } (x, y)
      val preds = MlSvm.predictSvc mProb x
      val acc = MlMetrics.accuracy {yTrue = y, yPred = preds, sampleWeight = NONE}
      val dec = MlSvm.decisionFunctionSvc mProb x
      val probs = MlSvm.predictProbaSvc mProb x
      val rowSums = Tensor.sum {axes = SOME [1], keepdims = false} probs
      val ones150 = Tensor.ones TensorDtype.f64 [150]
      val sv = MlSvm.svcSupportVectors mProb

      (* Binary Platt probabilities *)
      val {x = xBin, y = yBin, ...} = MlDataset.makeBlobs {
        nSamples = 60, nFeatures = 3, centers = 2, clusterStd = 0.7, seed = 0w55
      }
      val mBinProb = MlSvm.fitSvc {
        c = 1.0, kernel = MlSvm.LinearKernel, tol = 1.0e~3, maxIter = 20000,
        shrinking = true, cacheSizeMb = 20.0, probability = true, seed = 0w55
      } (xBin, yBin)
      val probsBin = MlSvm.predictProbaSvc mBinProb xBin
      val col1 = Tensor.slice (probsBin, [Tensor.All, Tensor.Idx 1])
      val auc = MlMetrics.rocAuc {yTrue = yBin, yScore = col1}
    in
      check ("Iris multiclass OvO SVC achieves > 95% accuracy and KKT <= tol",
        acc >= 0.95 andalso MlSvm.svcKktViolation mProb <= 1.0e~3);
      check ("Iris OvO shapes: decision [150, 3], dualCoef [2, totalSV], intercept [3]",
        Tensor.shape dec = [150, 3]
        andalso (case Tensor.shape (#dualCoef sv) of
                   [2, tsv] => tsv = Tensor.size (#supportIdx sv)
                 | _ => false)
        andalso Tensor.shape (#intercept sv) = [3]
        andalso Tensor.shape (#nSupport sv) = [3]
        andalso isSome (#probA sv)
        andalso isSome (#probB sv));
      check ("Iris predictProbaSvc [150, 3] rows sum to 1.0",
        Tensor.shape probs = [150, 3]
        andalso Tensor.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (rowSums, ones150));
      check ("Binary Platt predictProbaSvc yields ROC AUC > 0.95",
        Tensor.shape probsBin = [60, 2] andalso auc > 0.95);
      Expect.raises ("predictProbaSvc without probability=true raises UnsupportedOperation",
        isMlErr MlError.UnsupportedOperation,
        fn () => MlSvm.predictProbaSvc mNoProb x)
    end

  fun testNuSvcAndOneClass () =
    let
      val {x = xBlobs, y = yBlobs, ...} = MlDataset.makeBlobs {
        nSamples = 75, nFeatures = 3, centers = 3, clusterStd = 0.5, seed = 0w88
      }
      val mNu = MlSvm.fitNuSvc {
        nu = 0.2, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3,
        maxIter = 20000, shrinking = true, cacheSizeMb = 20.0
      } (xBlobs, yBlobs)
      val accNu = MlMetrics.accuracy {
        yTrue = yBlobs, yPred = MlSvm.predictNuSvc mNu xBlobs, sampleWeight = NONE
      }

      (* OneClassSvm: Gaussian inliers near origin vs distant outliers *)
      val (xIn, _) = Tensor.randNormal {mean = 0.0, std = 0.3} [40, 2] (Random.fromSeed 0w19)
      val mOc = MlSvm.fitOneClassSvm {
        nu = 0.1, kernel = MlSvm.RbfKernel (SOME 0.5), tol = 1.0e~4,
        maxIter = 20000, shrinking = true, cacheSizeMb = 10.0
      } xIn
      val inPreds = MlSvm.predictOneClass mOc xIn
      val inList = Tensor.toList inPreds
      val nInliers = List.length (List.filter (fn v => v = Int64.fromInt 1) inList)
      val xOut = Tensor.fromList TensorDtype.f64 ([3, 2], [
        10.0, 10.0,
        ~10.0, 8.0,
        9.0, ~9.0
      ])
      val outPreds = Tensor.toList (MlSvm.predictOneClass mOc xOut)
      val outDec = MlSvm.decisionFunctionOneClass mOc xOut

      (* Degenerate nu = 1.0 edge case *)
      val mOcFull = MlSvm.fitOneClassSvm {
        nu = 1.0, kernel = MlSvm.RbfKernel (SOME 0.5), tol = 1.0e~4,
        maxIter = 1000, shrinking = true, cacheSizeMb = 10.0
      } xIn
      val decFull = MlSvm.decisionFunctionOneClass mOcFull xOut
    in
      check ("NuSvc solves 3-class blobs > 95%", accNu >= 0.95);
      Expect.raises ("NuSvc infeasible nu raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () =>
          let
            val xImb = Tensor.fromList TensorDtype.f64 ([10, 1], [
              0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 5.0, 5.1
            ])
            val yImb = Tensor.fromList TensorDtype.i64 ([10], List.map Int64.fromInt [
              0, 0, 0, 0, 0, 0, 0, 0, 1, 1
            ])
          in
            MlSvm.fitNuSvc {
              nu = 0.8, kernel = MlSvm.LinearKernel, tol = 1.0e~3,
              maxIter = 1000, shrinking = true, cacheSizeMb = 5.0
            } (xImb, yImb)
          end);
      check ("OneClassSvm marks >= 75% of training inliers +1 and all distant outliers ~1",
        nInliers >= 30
        andalso outPreds = [Int64.fromInt ~1, Int64.fromInt ~1, Int64.fromInt ~1]
        andalso Tensor.get (outDec, [0]) < 0.0);
      check ("OneClassSvm nu=1.0 produces finite decision scores",
        Real.isFinite (Tensor.get (decFull, [0])))
    end

  fun testSvrAndNuSvr () =
    let
      (* Nonlinear y = sin(x) *)
      val xGrid = Tensor.reshape (Tensor.linspace {start = ~3.0, stop = 3.0, num = 40, endpoint = true}, [40, 1])
      val ySin = Tensor.sin (Tensor.reshape (xGrid, [40]))
      val mSvr = MlSvm.fitSvr {
        c = 10.0, epsilon = 0.05, kernel = MlSvm.RbfKernel (SOME 0.5),
        tol = 1.0e~4, maxIter = 50000, shrinking = true, cacheSizeMb = 20.0
      } (xGrid, ySin)
      val predSin = MlSvm.predictSvr mSvr xGrid
      val r2Sin = MlMetrics.r2 {yTrue = ySin, yPred = predSin, sampleWeight = NONE}

      (* Linear SVR vs PrecomputedKernel parity *)
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 35, nFeatures = 3, nInformative = 3, nTargets = 1,
        bias = 2.5, noise = 0.01, seed = 0w23
      }
      val mSvrLin = MlSvm.fitSvr {
        c = 20.0, epsilon = 0.01, kernel = MlSvm.LinearKernel,
        tol = 1.0e~4, maxIter = 500000, shrinking = true, cacheSizeMb = 20.0
      } (xReg, yReg)
      val gramReg = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.Trans,
        alpha = 1.0, a = xReg, b = xReg, beta = 0.0, c = NONE
      }
      val mSvrPre = MlSvm.fitSvr {
        c = 20.0, epsilon = 0.01, kernel = MlSvm.PrecomputedKernel,
        tol = 1.0e~4, maxIter = 500000, shrinking = true, cacheSizeMb = 20.0
      } (gramReg, yReg)
      val r2Lin = MlMetrics.r2 {yTrue = yReg, yPred = MlSvm.predictSvr mSvrLin xReg, sampleWeight = NONE}

      (* Constant zero-SV edge case *)
      val yConst = Tensor.full TensorDtype.f64 ([10], 5.0)
      val xConst = Tensor.ones TensorDtype.f64 [10, 2]
      val mConst = MlSvm.fitSvr {
        c = 1.0, epsilon = 0.1, kernel = MlSvm.LinearKernel,
        tol = 1.0e~4, maxIter = 1000, shrinking = true, cacheSizeMb = 5.0
      } (xConst, yConst)
      val svConst = MlSvm.svrSupportVectors mConst
      val predConst = MlSvm.predictSvr mConst xConst

      (* NuSvr *)
      val mNuSvr = MlSvm.fitNuSvr {
        c = 20.0, nu = 0.5, kernel = MlSvm.LinearKernel,
        tol = 1.0e~4, maxIter = 500000, shrinking = true, cacheSizeMb = 20.0
      } (xReg, yReg)
      val r2Nu = MlMetrics.r2 {yTrue = yReg, yPred = MlSvm.predictNuSvr mNuSvr xReg, sampleWeight = NONE}
    in
      check ("RBF Svr fits sin(x) with R2 > 0.98 and KKT <= tol",
        r2Sin > 0.98 andalso MlSvm.svrKktViolation mSvr <= 1.0e~4);
      check ("Linear SVR R2 > 0.99", r2Lin > 0.99);
      check ("Linear and Precomputed SVR KKT <= 1e-4",
        MlSvm.svrKktViolation mSvrLin <= 1.0e~4
        andalso MlSvm.svrKktViolation mSvrPre <= 1.0e~4);
      check ("Linear vs Precomputed SVR parity",
        Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false}
          (MlSvm.predictSvr mSvrLin xReg, MlSvm.predictSvr mSvrPre gramReg));
      check ("Constant target SVR handles 0 support vectors cleanly",
        Tensor.size (#supportIdx svConst) = 0
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (predConst, yConst));
      check ("NuSvr fits linear regression with R2 > 0.98",
        r2Nu > 0.98)
    end

  fun testLinearSvcAndLinearSvrDenseSparse () =
    let
      val {x = xBin, y = yBin, ...} = MlDataset.makeBlobs {
        nSamples = 60, nFeatures = 4, centers = 2, clusterStd = 0.6, seed = 0w31
      }
      val xBinCsr = SparseMat.fromTensor {tol = 0.0} xBin
      val cfgs = [
        ("L1Hinge/L2", MlSvm.L1Hinge, MlSvm.PenaltyL2),
        ("L2SqHinge/L2", MlSvm.L2SquaredHinge, MlSvm.PenaltyL2),
        ("L2SqHinge/L1", MlSvm.L2SquaredHinge, MlSvm.PenaltyL1),
        ("L1Hinge/L1", MlSvm.L1Hinge, MlSvm.PenaltyL1)
      ]
      val () = List.app (fn (nm, loss, pen) =>
        let
          val cfg = {
            c = 2.0, loss = loss, penalty = pen, fitIntercept = true,
            tol = 1.0e~4, maxIter = 5000, seed = 0w31
          }
          val mD = MlSvm.fitLinearSvc cfg (MlMatrix.Dense xBin, yBin)
          val mS = MlSvm.fitLinearSvc cfg (MlMatrix.Sparse xBinCsr, yBin)
          val accD = MlMetrics.accuracy {
            yTrue = yBin, yPred = MlSvm.predictLinearSvc mD (MlMatrix.Dense xBin), sampleWeight = NONE
          }
          val accS = MlMetrics.accuracy {
            yTrue = yBin, yPred = MlSvm.predictLinearSvc mS (MlMatrix.Sparse xBinCsr), sampleWeight = NONE
          }
          val decD = MlSvm.decisionFunctionLinearSvc mD (MlMatrix.Dense xBin)
          val decS = MlSvm.decisionFunctionLinearSvc mS (MlMatrix.Sparse xBinCsr)
        in
          check ("LinearSvc " ^ nm ^ " high accuracy dense & sparse parity",
            accD >= 0.95 andalso accS >= 0.95
            andalso Tensor.allClose {rtol = 1.0e~3, atol = 1.0e~3, equalNan = false} (decD, decS))
        end) cfgs

      (* OvR Multiclass LinearSvc *)
      val {x = xMulti, y = yMulti, ...} = MlDataset.makeBlobs {
        nSamples = 90, nFeatures = 4, centers = 3, clusterStd = 0.5, seed = 0w44
      }
      val xMultiCsr = SparseMat.fromTensor {tol = 0.0} xMulti
      val mMulti = MlSvm.fitLinearSvc MlSvm.defaultLinearConfig (MlMatrix.Dense xMulti, yMulti)
      val mMultiS = MlSvm.fitLinearSvc MlSvm.defaultLinearConfig (MlMatrix.Sparse xMultiCsr, yMulti)
      val lp = MlSvm.linearSvcParams mMulti

      (* LinearSvr dense vs sparse *)
      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 60, nFeatures = 5, nInformative = 4, nTargets = 1,
        bias = 3.0, noise = 0.0, seed = 0w61
      }
      val xRegCsr = SparseMat.fromTensor {tol = 0.0} xReg
      val svrCfg = {c = 50.0, epsilon = 0.001, fitIntercept = true, tol = 1.0e~5, maxIter = 10000, seed = 0w61}
      val mSvrD = MlSvm.fitLinearSvr svrCfg (MlMatrix.Dense xReg, yReg)
      val mSvrS = MlSvm.fitLinearSvr svrCfg (MlMatrix.Sparse xRegCsr, yReg)
      val pSvrD = MlSvm.predictLinearSvr mSvrD (MlMatrix.Dense xReg)
      val pSvrS = MlSvm.predictLinearSvr mSvrS (MlMatrix.Sparse xRegCsr)
      val r2Svr = MlMetrics.r2 {yTrue = yReg, yPred = pSvrD, sampleWeight = NONE}
    in
      check ("Multiclass OvR LinearSvc shapes and accuracy",
        Tensor.shape (#coef lp) = [3, 4]
        andalso Tensor.shape (#intercept lp) = [3]
        andalso MlMetrics.accuracy {
          yTrue = yMulti, yPred = MlSvm.predictLinearSvc mMulti (MlMatrix.Dense xMulti), sampleWeight = NONE
        } >= 0.95
        andalso Tensor.allClose {rtol = 1.0e~3, atol = 1.0e~3, equalNan = false}
                  (MlSvm.decisionFunctionLinearSvc mMulti (MlMatrix.Dense xMulti),
                   MlSvm.decisionFunctionLinearSvc mMultiS (MlMatrix.Sparse xMultiCsr)));
      check ("LinearSvr R2 > 0.999 and dense/sparse parity",
        r2Svr > 0.999
        andalso Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (pSvrD, pSvrS))
    end

  fun testFromSpecRoundTripsAndValidation () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val mSvc = MlSvm.fitSvc {
        c = 1.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 30000,
        shrinking = true, cacheSizeMb = 20.0, probability = true, seed = 0w5
      } (x, y)
      val svcSpec = MlSvm.svcSupportVectors mSvc
      val mSvc2 = MlSvm.fromSvcSpec svcSpec

      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 30, nFeatures = 3, nInformative = 3, nTargets = 1,
        bias = 1.0, noise = 0.1, seed = 0w12
      }
      val mSvr = MlSvm.fitSvr MlSvm.defaultSvrConfig (xReg, yReg)
      val mSvr2 = MlSvm.fromSvrSpec (MlSvm.svrSupportVectors mSvr)

      val mLinSvc = MlSvm.fitLinearSvc MlSvm.defaultLinearConfig (MlMatrix.Dense x, y)
      val mLinSvc2 = MlSvm.fromLinearSvcSpec (MlSvm.linearSvcParams mLinSvc)

      val mLinSvr = MlSvm.fitLinearSvr {
        c = 10.0, epsilon = 0.05, fitIntercept = true, tol = 1.0e~4, maxIter = 5000, seed = 0w12
      } (MlMatrix.Dense xReg, yReg)
      val mLinSvr2 = MlSvm.fromLinearSvrSpec (MlSvm.linearSvrParams mLinSvr)
    in
      check ("fromSvcSpec round-trips predictions, decisions, and probabilities exactly",
        Tensor.toList (MlSvm.predictSvc mSvc x) = Tensor.toList (MlSvm.predictSvc mSvc2 x)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                  (MlSvm.decisionFunctionSvc mSvc x, MlSvm.decisionFunctionSvc mSvc2 x)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                  (MlSvm.predictProbaSvc mSvc x, MlSvm.predictProbaSvc mSvc2 x));
      check ("fromSvrSpec round-trips predictions exactly",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlSvm.predictSvr mSvr xReg, MlSvm.predictSvr mSvr2 xReg));
      check ("fromLinearSvcSpec and fromLinearSvrSpec round-trip exactly",
        Tensor.toList (MlSvm.predictLinearSvc mLinSvc (MlMatrix.Dense x)) =
          Tensor.toList (MlSvm.predictLinearSvc mLinSvc2 (MlMatrix.Dense x))
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                  (MlSvm.predictLinearSvr mLinSvr (MlMatrix.Dense xReg),
                   MlSvm.predictLinearSvr mLinSvr2 (MlMatrix.Dense xReg)));
      Expect.raises ("fromSvcSpec rejects unresolved RbfKernel NONE",
        isMlErr MlError.InvalidInput,
        fn () => MlSvm.fromSvcSpec {
          supportIdx = #supportIdx svcSpec,
          supportVectors = #supportVectors svcSpec,
          dualCoef = #dualCoef svcSpec,
          intercept = #intercept svcSpec,
          classes = #classes svcSpec,
          nSupport = #nSupport svcSpec,
          kernel = MlSvm.RbfKernel NONE,
          probA = NONE,
          probB = NONE
        });
      Expect.raises ("fromLinearSvrSpec rejects NaN intercept",
        isMlErr MlError.NonFiniteInput,
        fn () => MlSvm.fromLinearSvrSpec {
          coef = Tensor.ones TensorDtype.f64 [3],
          intercept = nanVal
        })
    end

  fun testNonFiniteAndInvalidInputs () =
    let
      val xNan = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0,
        nanVal, 1.0,
        ~1.0, ~2.0,
        ~2.0, ~1.0
      ])
      val xInf = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0,
        infVal, 1.0,
        ~1.0, ~2.0,
        ~2.0, ~1.0
      ])
      val yCls = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 1, 1])
      val yReg = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0])
      val yOne = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [1, 1, 1, 1])
      val xOk = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0, 2.0, 1.0, ~1.0, ~2.0, ~2.0, ~1.0
      ])
    in
      Expect.raises ("fitSvc NaN raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput, fn () => MlSvm.fitSvc MlSvm.defaultSvcConfig (xNan, yCls));
      Expect.raises ("fitSvc Inf raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput, fn () => MlSvm.fitSvc MlSvm.defaultSvcConfig (xInf, yCls));
      Expect.raises ("fitNuSvc NaN raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput, fn () => MlSvm.fitNuSvc {
          nu = 0.5, kernel = MlSvm.LinearKernel, tol = 1.0e~3,
          maxIter = 1000, shrinking = true, cacheSizeMb = 10.0
        } (xNan, yCls));
      Expect.raises ("fitSvr NaN raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput, fn () => MlSvm.fitSvr MlSvm.defaultSvrConfig (xNan, yReg));
      Expect.raises ("fitNuSvr Inf raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput, fn () => MlSvm.fitNuSvr {
          c = 1.0, nu = 0.5, kernel = MlSvm.LinearKernel, tol = 1.0e~3,
          maxIter = 1000, shrinking = true, cacheSizeMb = 10.0
        } (xInf, yReg));
      Expect.raises ("fitOneClassSvm NaN raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput, fn () => MlSvm.fitOneClassSvm {
          nu = 0.5, kernel = MlSvm.LinearKernel, tol = 1.0e~3,
          maxIter = 1000, shrinking = true, cacheSizeMb = 10.0
        } xNan);
      Expect.raises ("fitLinearSvc NaN raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput,
        fn () => MlSvm.fitLinearSvc MlSvm.defaultLinearConfig (MlMatrix.Dense xNan, yCls));
      Expect.raises ("fitLinearSvr Inf raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput,
        fn () => MlSvm.fitLinearSvr {
          c = 1.0, epsilon = 0.1, fitIntercept = true, tol = 1.0e~4, maxIter = 1000, seed = 0w0
        } (MlMatrix.Dense xInf, yReg));
      Expect.raises ("fitSvc single class raises InvalidLabel",
        isMlErr MlError.InvalidLabel, fn () => MlSvm.fitSvc MlSvm.defaultSvcConfig (xOk, yOne));
      Expect.raises ("fitSvc non-square PrecomputedKernel raises ShapeMismatch",
        isMlErr MlError.ShapeMismatch, fn () => MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.PrecomputedKernel, tol = 1.0e~3,
          maxIter = 1000, shrinking = true, cacheSizeMb = 10.0, probability = false, seed = 0w0
        } (xOk, yCls))
    end

  fun testMlPipeAdapters () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      val centerStage : MlPipe.transformer_spec = {
        name = "Center",
        fit = fn (xIn, _, _) =>
          let val mu = Tensor.mean {axes = SOME [0], keepdims = true} xIn
          in
            {name = "Center", transform = fn z => Tensor.sub (z, mu), inverseTransform = NONE}
          end
      }
      val svcPipe = MlPipe.pipelineClassifier ([centerStage], MlSvm.asSvc {
        c = 2.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 30000,
        shrinking = true, cacheSizeMb = 20.0, probability = true, seed = 0w7
      })
      val fSvc = #fit svcPipe (x, y, NONE)
      val fNuSvc = #fit (MlSvm.asNuSvc {
        nu = 0.25, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3,
        maxIter = 20000, shrinking = true, cacheSizeMb = 20.0
      }) (x, y, NONE)
      val fLinSvc = #fit (MlSvm.asLinearSvc MlSvm.defaultLinearConfig) (x, y, NONE)

      val {x = xReg, y = yReg, ...} = MlDataset.makeRegression {
        nSamples = 40, nFeatures = 3, nInformative = 3, nTargets = 1,
        bias = 1.0, noise = 0.05, seed = 0w91
      }
      val fSvr = #fit (MlSvm.asSvr {
        c = 10.0, epsilon = 0.01, kernel = MlSvm.LinearKernel,
        tol = 1.0e~4, maxIter = 30000, shrinking = true, cacheSizeMb = 10.0
      }) (xReg, yReg, NONE)
      val fNuSvr = #fit (MlSvm.asNuSvr {
        c = 10.0, nu = 0.5, kernel = MlSvm.LinearKernel,
        tol = 1.0e~4, maxIter = 30000, shrinking = true, cacheSizeMb = 10.0
      }) (xReg, yReg, NONE)
      val fLinSvr = #fit (MlSvm.asLinearSvr {
        c = 50.0, epsilon = 0.01, fitIntercept = true, tol = 1.0e~4, maxIter = 5000, seed = 0w91
      }) (xReg, yReg, NONE)

      val fOc = #fit (MlSvm.asOneClassSvm {
        nu = 0.1, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3,
        maxIter = 10000, shrinking = true, cacheSizeMb = 10.0
      }) x
    in
      check ("MlPipe classifier adapters fit and predict accurately",
        MlMetrics.accuracy {yTrue = y, yPred = #predict fSvc x, sampleWeight = NONE} >= 0.95
        andalso isSome (#predictProba fSvc)
        andalso isSome (#decisionFunction fSvc)
        andalso MlMetrics.accuracy {yTrue = y, yPred = #predict fNuSvc x, sampleWeight = NONE} >= 0.90
        andalso MlMetrics.accuracy {yTrue = y, yPred = #predict fLinSvc x, sampleWeight = NONE} >= 0.85);
      check ("MlPipe regressor adapters fit and predict with high R2",
        MlMetrics.r2 {yTrue = yReg, yPred = #predict fSvr xReg, sampleWeight = NONE} > 0.98
        andalso MlMetrics.r2 {yTrue = yReg, yPred = #predict fNuSvr xReg, sampleWeight = NONE} > 0.98
        andalso MlMetrics.r2 {yTrue = yReg, yPred = #predict fLinSvr xReg, sampleWeight = NONE} > 0.98);
      check ("MlPipe asOneClassSvm produces valid predictions and scores",
        Tensor.shape (#predict fOc x) = [150]
        andalso Tensor.shape (#decisionFunction fOc x) = [150])
    end

  fun testAuditRegressions () =
    let
      (* Asymmetric precomputed Gram matrix must be rejected across Svc/Svr/OneClassSvm *)
      val asymK = Tensor.fromList TensorDtype.f64 ([4, 4], [
        1.0, 0.5, 0.1, 0.0,
        0.1, 1.0, 0.2, 0.0,
        0.1, 0.2, 1.0, 0.3,
        0.0, 0.0, 0.3, 1.0
      ])
      val y4Cls = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 1, 1])
      val y4Reg = Tensor.fromList TensorDtype.f64 ([4], [1.0, 1.5, ~1.0, ~1.5])

      (* Huge cacheSizeMb must not trigger Real.floor Overflow or OOM *)
      val xSmall = Tensor.fromList TensorDtype.f64 ([6, 2], [
        ~2.0, ~1.0, ~1.5, ~2.0, ~1.0, ~1.5,
         2.0,  1.0,  1.5,  2.0,  1.0,  1.5
      ])
      val ySmall = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      val mNormCache = MlSvm.fitSvc {
        c = 1.0, kernel = MlSvm.RbfKernel (SOME 0.5), tol = 1.0e~4, maxIter = 5000,
        shrinking = true, cacheSizeMb = 10.0, probability = false, seed = 0w3
      } (xSmall, ySmall)
      val mHugeCache = MlSvm.fitSvc {
        c = 1.0, kernel = MlSvm.RbfKernel (SOME 0.5), tol = 1.0e~4, maxIter = 5000,
        shrinking = true, cacheSizeMb = 1.0e18, probability = false, seed = 0w3
      } (xSmall, ySmall)

      (* 4-class SVC with probability = true tests Wu-Lin-Weng iterative pairwise coupling *)
      val {x = x4, y = y4, ...} = MlDataset.makeBlobs {
        nSamples = 80, nFeatures = 4, centers = 4, clusterStd = 0.6, seed = 0w71
      }
      val m4Prob = MlSvm.fitSvc {
        c = 2.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~3, maxIter = 30000,
        shrinking = true, cacheSizeMb = 20.0, probability = true, seed = 0w71
      } (x4, y4)
      val p4 = MlSvm.predictProbaSvc m4Prob x4
      val rowSums4 = Tensor.sum {axes = SOME [1], keepdims = false} p4
      val p4Rv = Tensor.toRealVector (Tensor.contiguous p4)
      val p4InUnit =
        let
          val m = RealVector.length p4Rv
          fun lp i =
            if i >= m then true
            else
              let val v = RealVector.sub (p4Rv, i)
              in Real.isFinite v andalso v >= 0.0 andalso v <= 1.0 andalso lp (i + 1) end
        in lp 0 end
      val probArgmax = Tensor.argmax {axis = SOME 1, keepdims = false} p4
      val acc4Prob = MlMetrics.accuracy {yTrue = y4, yPred = probArgmax, sampleWeight = NONE}

      (* L1-regularized L1-hinge primal solver on overlapping data *)
      val {x = xOv, y = yOv, ...} = MlDataset.makeBlobs {
        nSamples = 60, nFeatures = 4, centers = 2, clusterStd = 1.8, seed = 0w99
      }
      val mL1Primal = MlSvm.fitLinearSvc {
        c = 1.0, loss = MlSvm.L1Hinge, penalty = MlSvm.PenaltyL1,
        fitIntercept = true, tol = 1.0e~4, maxIter = 5000, seed = 0w99
      } (MlMatrix.Dense xOv, yOv)
      val decL1 = MlSvm.decisionFunctionLinearSvc mL1Primal (MlMatrix.Dense xOv)
      val decL1Rv = Tensor.toRealVector (Tensor.contiguous decL1)
      val decL1Finite =
        let
          fun lp i =
            if i >= RealVector.length decL1Rv then true
            else Real.isFinite (RealVector.sub (decL1Rv, i)) andalso lp (i + 1)
        in lp 0 end
    in
      Expect.raises ("fitSvc rejects asymmetric PrecomputedKernel",
        isMlErr MlError.InvalidInput,
        fn () => MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.PrecomputedKernel, tol = 1.0e~3, maxIter = 1000,
          shrinking = true, cacheSizeMb = 10.0, probability = false, seed = 0w0
        } (asymK, y4Cls));
      Expect.raises ("fitSvr rejects asymmetric PrecomputedKernel",
        isMlErr MlError.InvalidInput,
        fn () => MlSvm.fitSvr {
          c = 1.0, epsilon = 0.1, kernel = MlSvm.PrecomputedKernel, tol = 1.0e~3,
          maxIter = 1000, shrinking = true, cacheSizeMb = 10.0
        } (asymK, y4Reg));
      Expect.raises ("fitOneClassSvm rejects asymmetric PrecomputedKernel",
        isMlErr MlError.InvalidInput,
        fn () => MlSvm.fitOneClassSvm {
          nu = 0.5, kernel = MlSvm.PrecomputedKernel, tol = 1.0e~3,
          maxIter = 1000, shrinking = true, cacheSizeMb = 10.0
        } asymK);
      check ("Huge cacheSizeMb = 1e18 avoids Overflow and matches normal cache",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlSvm.decisionFunctionSvc mNormCache xSmall,
           MlSvm.decisionFunctionSvc mHugeCache xSmall));
      check ("4-class Wu-Lin-Weng probabilities are in [0, 1], sum to 1, and achieve >= 95% acc",
        Tensor.shape p4 = [80, 4]
        andalso p4InUnit
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (rowSums4, Tensor.ones TensorDtype.f64 [80])
        andalso acc4Prob >= 0.95);
      Expect.raises ("PolyKernel rejects degree = 0",
        isMlErr MlError.InvalidConfig,
        fn () => MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.PolyKernel {degree = 0, gamma = NONE, coef0 = 0.0},
          tol = 1.0e~3, maxIter = 1000, shrinking = true, cacheSizeMb = 10.0,
          probability = false, seed = 0w0
        } (xSmall, ySmall));
      Expect.raises ("RbfKernel rejects gamma <= 0",
        isMlErr MlError.InvalidConfig,
        fn () => MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.RbfKernel (SOME 0.0),
          tol = 1.0e~3, maxIter = 1000, shrinking = true, cacheSizeMb = 10.0,
          probability = false, seed = 0w0
        } (xSmall, ySmall));
      Expect.raises ("RbfKernel rejects gamma = NaN",
        isMlErr MlError.InvalidConfig,
        fn () => MlSvm.fitSvc {
          c = 1.0, kernel = MlSvm.RbfKernel (SOME nanVal),
          tol = 1.0e~3, maxIter = 1000, shrinking = true, cacheSizeMb = 10.0,
          probability = false, seed = 0w0
        } (xSmall, ySmall));
      check ("L1-hinge L1-penalty primal solver converges to finite scores on overlapping data",
        decL1Finite andalso MlMetrics.accuracy {
          yTrue = yOv,
          yPred = MlSvm.predictLinearSvc mL1Primal (MlMatrix.Dense xOv),
          sampleWeight = NONE
        } >= 0.80)
    end

  val tests =
    Test.describe "ml/svm"
      [Test.it "svc-binary-and-all-kernels" testSvcBinaryAndAllKernels,
       Test.it "svc-multiclass-and-platt" testSvcMulticlassAndPlatt,
       Test.it "nu-svc-and-one-class" testNuSvcAndOneClass,
       Test.it "svr-and-nu-svr" testSvrAndNuSvr,
       Test.it "linear-svc-and-linear-svr-dense-sparse" testLinearSvcAndLinearSvrDenseSparse,
       Test.it "from-spec-round-trips-and-validation" testFromSpecRoundTripsAndValidation,
       Test.it "non-finite-and-invalid-inputs" testNonFiniteAndInvalidInputs,
       Test.it "ml-pipe-adapters" testMlPipeAdapters,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlSvmTestsMain =
  Main (struct val name = "ml/svm" val tests = MlSvmTests.tests end)
val () = MlSvmTestsMain.main ()
