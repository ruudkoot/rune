(* libraries: test/unit random tensor math/float stats/core ml *)
(* Unit tests for MlGp: composable kernels, GPR, Laplace GPC, and MlPipe adapters. *)
structure MlGpTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun scalarF64 (v : real) : Tensor.f64 = Tensor.scalar TensorDtype.f64 v

  fun testKernelsAndEval () =
    let
      val x = Tensor.fromList TensorDtype.f64 ([3, 2], [
        0.0, 0.0,
        1.0, 0.0,
        0.0, 2.0
      ])
      val y = Tensor.fromList TensorDtype.f64 ([2, 2], [
        0.0, 0.0,
        1.0, 2.0
      ])

      (* RBF scalar & ARD *)
      val kRbf = MlGp.Rbf {lengthScale = scalarF64 2.0, bounds = NONE}
      val mRbf = MlGp.evalKernel kRbf (x, y)
      (* d(x0, y0)=0 -> 1; d(x1, y0)=1 -> exp(-1/8); d(x2, y1)=1 -> exp(-1/8) *)
      val kRbfArd = MlGp.Rbf {
        lengthScale = Tensor.fromList TensorDtype.f64 ([2], [1.0, 2.0]),
        bounds = NONE
      }
      val mRbfArd = MlGp.evalKernel kRbfArd (x, y)
      (* x2=(0,2), y0=(0,0): scaled diff = (0, 1) -> r^2 = 1 -> exp(-0.5) *)

      (* Matern nu = 0.5, 1.5, 2.5 *)
      val kMat05 = MlGp.Matern {nu = 0.5, lengthScale = scalarF64 1.0, bounds = NONE}
      val kMat15 = MlGp.Matern {nu = 1.5, lengthScale = scalarF64 1.0, bounds = NONE}
      val kMat25 = MlGp.Matern {nu = 2.5, lengthScale = scalarF64 1.0, bounds = NONE}
      val mMat05 = MlGp.evalKernel kMat05 (x, y)
      val mMat15 = MlGp.evalKernel kMat15 (x, y)
      val mMat25 = MlGp.evalKernel kMat25 (x, y)

      (* RationalQuadratic *)
      val kRq = MlGp.RationalQuadratic {lengthScale = scalarF64 1.0, alpha = 2.0, bounds = NONE}
      val mRq = MlGp.evalKernel kRq (x, y)
      (* x1=(1,0), y0=(0,0): r^2=1 -> (1 + 1/4)^(-2) = 0.64 *)

      (* ExpSineSquared *)
      val xPer = Tensor.fromList TensorDtype.f64 ([3, 1], [0.0, 2.0, 1.0])
      val yPer = Tensor.fromList TensorDtype.f64 ([1, 1], [0.0])
      val kPer = MlGp.ExpSineSquared {lengthScale = 1.0, periodicity = 2.0}
      val mPer = MlGp.evalKernel kPer (xPer, yPer)
      (* d=2, period=2 -> sin(pi) = 0 -> exp(0) = 1.0; d=1 -> sin(pi/2)=1 -> exp(-2) *)

      (* DotProduct, White, Constant, Sum, Product *)
      val kDot = MlGp.DotProduct {sigma0 = 2.0}
      val mDot = MlGp.evalKernel kDot (x, y)
      val kWhite = MlGp.White {noiseLevel = 0.25, bounds = NONE}
      val mWhite = MlGp.evalKernel kWhite (x, y)
      val kConst = MlGp.Constant {constantValue = 3.0, bounds = NONE}
      val mConst = MlGp.evalKernel kConst (x, y)
      val kSum = MlGp.Sum (kConst, kRbf)
      val kProd = MlGp.Product (kConst, kRbf)
      val mSum = MlGp.evalKernel kSum (x, y)
      val mProd = MlGp.evalKernel kProd (x, y)
    in
      check ("RBF scalar values",
        Tensor.shape mRbf = [3, 2]
        andalso approx (1.0e~12, Tensor.get (mRbf, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (mRbf, [1, 0]), Math.exp (~0.125))
        andalso approx (1.0e~12, Tensor.get (mRbf, [2, 1]), Math.exp (~0.125)));
      check ("RBF ARD values",
        approx (1.0e~12, Tensor.get (mRbfArd, [2, 0]), Math.exp (~0.5))
        andalso approx (1.0e~12, Tensor.get (mRbfArd, [1, 0]), Math.exp (~0.5)));
      check ("Matern nu=0.5, 1.5, 2.5 closed-form values",
        approx (1.0e~12, Tensor.get (mMat05, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (mMat05, [1, 0]), Math.exp (~1.0))
        andalso approx (1.0e~12, Tensor.get (mMat15, [1, 0]),
          (1.0 + Math.sqrt 3.0) * Math.exp (~ (Math.sqrt 3.0)))
        andalso approx (1.0e~12, Tensor.get (mMat25, [1, 0]),
          (1.0 + Math.sqrt 5.0 + 5.0 / 3.0) * Math.exp (~ (Math.sqrt 5.0))));
      check ("RationalQuadratic value",
        approx (1.0e~12, Tensor.get (mRq, [1, 0]), 0.64));
      check ("ExpSineSquared periodicity",
        approx (1.0e~12, Tensor.get (mPer, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (mPer, [1, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (mPer, [2, 0]), Math.exp (~2.0)));
      check ("DotProduct, White, Constant",
        approx (1.0e~12, Tensor.get (mDot, [0, 0]), 4.0)
        andalso approx (1.0e~12, Tensor.get (mDot, [2, 1]), 8.0)
        andalso approx (1.0e~12, Tensor.get (mWhite, [0, 0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (mConst, [2, 1]), 3.0));
      check ("Sum and Product composition",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (mSum, Tensor.add (mConst, mRbf))
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (mProd, Tensor.mul (mConst, mRbf)));
      Expect.raises ("Invalid Matern nu raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGp.evalKernel (MlGp.Matern {nu = 1.0, lengthScale = scalarF64 1.0, bounds = NONE}) (x, y));
      Expect.raises ("Feature mismatch raises ShapeMismatch",
        isMlErr MlError.ShapeMismatch,
        fn () => MlGp.evalKernel kRbf (x, xPer));
      Expect.raises ("ARD dimension mismatch raises ShapeMismatch",
        isMlErr MlError.ShapeMismatch,
        fn () => MlGp.evalKernel (MlGp.Rbf {
          lengthScale = Tensor.fromList TensorDtype.f64 ([3], [1.0, 1.0, 1.0]),
          bounds = NONE
        }) (x, y))
    end

  fun testGprInterpolationAndOptimization () =
    let
      (* Smooth 1-D function y = sin(x) *)
      val n = 12
      val xsList = List.tabulate (n, fn i => 0.5 * Real.fromInt i)
      val ysList = List.map Math.sin xsList
      val xTr = Tensor.fromList TensorDtype.f64 ([n, 1], xsList)
      val yTr = Tensor.fromList TensorDtype.f64 ([n], ysList)

      (* Fixed suboptimal hyperparameters vs optimized hyperparameters *)
      val kFixed = MlGp.Product (
        MlGp.Constant {constantValue = 1.0, bounds = SOME (1.0, 1.0)},
        MlGp.Rbf {lengthScale = scalarF64 0.1, bounds = SOME (0.1, 0.1)}
      )
      val kOpt = MlGp.Product (
        MlGp.Constant {constantValue = 1.0, bounds = NONE},
        MlGp.Rbf {lengthScale = scalarF64 0.1, bounds = NONE}
      )
      val cfgFixed = {
        kernel = kFixed, alpha = 1.0e~8, nRestartsOptimizer = 0,
        normalizeY = false, seed = 0w1
      }
      val cfgOpt = {
        kernel = kOpt, alpha = 1.0e~8, nRestartsOptimizer = 2,
        normalizeY = false, seed = 0w1
      }
      val mFixed = MlGp.fitGpr cfgFixed (xTr, yTr)
      val mOpt = MlGp.fitGpr cfgOpt (xTr, yTr)
      val lmlFixed = MlGp.gprLogMarginalLikelihood mFixed
      val lmlOpt = MlGp.gprLogMarginalLikelihood mOpt

      (* Evaluate on training points and test points *)
      val predTr = MlGp.predictGpr {returnStd = true, returnCov = true} mOpt xTr
      val xTe = Tensor.fromList TensorDtype.f64 ([5, 1], [0.25, 1.25, 2.75, 4.25, 12.0])
      val predTe = MlGp.predictGpr {returnStd = true, returnCov = true} mOpt xTe
      val yTeTrue = Tensor.fromList TensorDtype.f64 ([4], [
        Math.sin 0.25, Math.sin 1.25, Math.sin 2.75, Math.sin 4.25
      ])
      val predTeIn = Tensor.slice (#mean predTe, [Tensor.Range {start = SOME 0, stop = SOME 4, step = SOME 1}])
      val stdTe = valOf (#std predTe)
      val covTe = valOf (#cov predTe)
      val stdTr = valOf (#std predTr)

      (* Check std == sqrt(diag(cov)) *)
      val covDiagStd = Tensor.tabulate TensorDtype.f64 ([5], fn coords =>
        let val i = List.hd coords
        in Math.sqrt (Real.max (0.0, Tensor.get (covTe, [i, i]))) end)

      (* Optimality certificate: perturbing fitted lengthScale by +/- 1e-3 does not increase LML *)
      val (optConstVal, optLsVal) =
        case MlGp.gprKernel mOpt of
          MlGp.Product (MlGp.Constant {constantValue, ...}, MlGp.Rbf {lengthScale, ...}) =>
            (constantValue, Tensor.item lengthScale)
        | _ => (1.0, 1.0)
      fun fixedLml (cVal : real, lVal : real) : real =
        MlGp.gprLogMarginalLikelihood (MlGp.fitGpr {
          kernel = MlGp.Product (
            MlGp.Constant {constantValue = cVal, bounds = SOME (cVal, cVal)},
            MlGp.Rbf {lengthScale = scalarF64 lVal, bounds = SOME (lVal, lVal)}
          ),
          alpha = 1.0e~8, nRestartsOptimizer = 0, normalizeY = false, seed = 0w1
        } (xTr, yTr))
      val epsPerturb = 1.0e~3
      val lmlAtOpt = fixedLml (optConstVal, optLsVal)
      val lmlPlusLs = fixedLml (optConstVal, optLsVal * (1.0 + epsPerturb))
      val lmlMinusLs = fixedLml (optConstVal, optLsVal * (1.0 - epsPerturb))
      val lmlPlusC = fixedLml (optConstVal * (1.0 + epsPerturb), optLsVal)
      val lmlMinusC = fixedLml (optConstVal * (1.0 - epsPerturb), optLsVal)

      (* normalizeY = true on shifted & scaled targets *)
      val yScaled = Tensor.add (
        Tensor.mul (yTr, scalarF64 100.0),
        scalarF64 500.0)
      val mNorm = MlGp.fitGpr {
        kernel = kOpt, alpha = 1.0e~8, nRestartsOptimizer = 1,
        normalizeY = true, seed = 0w7
      } (xTr, yScaled)
      val infoNorm = MlGp.gprInfo mNorm
      val predNorm = MlGp.predictGpr {returnStd = true, returnCov = false} mNorm xTr

      (* fromGprSpec round-trip *)
      val mRestored = MlGp.fromGprSpec infoNorm
      val predRestored = MlGp.predictGpr {returnStd = true, returnCov = true} mRestored xTe

      (* sampleGpr *)
      val samples1 = MlGp.sampleGpr mOpt {x = xTe, nSamples = 4, seed = 0w99}
      val samples2 = MlGp.sampleGpr mOpt {x = xTe, nSamples = 4, seed = 0w99}
      val samplesMany = MlGp.sampleGpr mOpt {x = xTe, nSamples = 400, seed = 0w123}
      val sampleMean = Tensor.mean {axes = SOME [1], keepdims = false} samplesMany
    in
      check ("L-BFGS-B strictly improves LML over bad initial params",
        Real.isFinite lmlOpt andalso lmlOpt > lmlFixed + 1.0);
      check ("L-BFGS-B reaches local maximum of LML wrt Constant and lengthScale",
        approx (1.0e~10, lmlAtOpt, lmlOpt)
        andalso lmlAtOpt >= lmlPlusLs - 1.0e~9
        andalso lmlAtOpt >= lmlMinusLs - 1.0e~9
        andalso lmlAtOpt >= lmlPlusC - 1.0e~9
        andalso lmlAtOpt >= lmlMinusC - 1.0e~9);
      check ("GPR interpolates training targets with tiny std",
        Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (#mean predTr, yTr)
        andalso Tensor.get (stdTr, [0]) < 1.0e~3);
      check ("GPR predicts interior sine points accurately and std grows outside data",
        Tensor.allClose {rtol = 1.0e~2, atol = 1.0e~2, equalNan = false} (predTeIn, yTeTrue)
        andalso Tensor.get (stdTe, [4]) > Tensor.get (stdTe, [1]) * 5.0
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (stdTe, covDiagStd));
      check ("normalizeY tracks mean/std and recovers scaled targets",
        #yMean infoNorm > 400.0
        andalso #yStd infoNorm > 10.0
        andalso Tensor.allClose {rtol = 1.0e~3, atol = 1.0e~1, equalNan = false} (#mean predNorm, yScaled));
      check ("fromGprSpec round-trip matches LML and predictions",
        approx (1.0e~10, MlGp.gprLogMarginalLikelihood mRestored, MlGp.gprLogMarginalLikelihood mNorm)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (#mean (MlGp.predictGpr {returnStd = false, returnCov = false} mNorm xTe),
           #mean predRestored));
      check ("sampleGpr is deterministic and matches posterior mean empirically",
        Tensor.shape samples1 = [5, 4]
        andalso Tensor.allClose {rtol = 0.0, atol = 0.0, equalNan = false} (samples1, samples2)
        andalso Tensor.allClose {rtol = 0.25, atol = 0.25, equalNan = false} (sampleMean, #mean predTe))
    end

  fun testAllKernelOptimizersAndArd () =
    let
      (* 2-D ARD recovery: f(x0, x1) = sin(2 * x0) + 0.0 * x1 (irrelevant feature x1) *)
      val g0 = Random.fromSeed 0w77
      val (x2d, _) = Tensor.randUniform {low = ~2.0, high = 2.0} [24, 2] g0
      val y2d = Tensor.fromRealVector ([24], RealVector.tabulate (24, fn i =>
        Math.sin (2.0 * Tensor.get (x2d, [i, 0]))))
      val kArd = MlGp.Sum (
        MlGp.Product (
          MlGp.Constant {constantValue = 1.0, bounds = NONE},
          MlGp.Matern {
            nu = 1.5,
            lengthScale = Tensor.fromList TensorDtype.f64 ([2], [1.0, 1.0]),
            bounds = SOME (0.05, 50.0)
          }
        ),
        MlGp.White {noiseLevel = 0.01, bounds = SOME (1.0e~5, 1.0)}
      )
      val mArd = MlGp.fitGpr {
        kernel = kArd, alpha = 1.0e~8, nRestartsOptimizer = 1,
        normalizeY = false, seed = 0w55
      } (x2d, y2d)
      val lsArd =
        case MlGp.gprKernel mArd of
          MlGp.Sum (MlGp.Product (_, MlGp.Matern {lengthScale, ...}), _) => lengthScale
        | _ => Tensor.zeros TensorDtype.f64 [2]

      (* Test Matern 0.5, Matern 2.5, RationalQuadratic, ExpSineSquared, DotProduct optimization *)
      val x1 = Tensor.fromList TensorDtype.f64 ([10, 1],
        List.tabulate (10, fn i => 0.4 * Real.fromInt i))
      val y1 = Tensor.fromList TensorDtype.f64 ([10],
        List.tabulate (10, fn i =>
          let val x = 0.4 * Real.fromInt i in Math.cos (2.0 * x) + 0.3 * x end))
      val kernels = [
        MlGp.Matern {nu = 0.5, lengthScale = scalarF64 0.5, bounds = NONE},
        MlGp.Matern {nu = 2.5, lengthScale = scalarF64 0.5, bounds = NONE},
        MlGp.RationalQuadratic {lengthScale = scalarF64 0.5, alpha = 1.0, bounds = NONE},
        MlGp.Sum (MlGp.ExpSineSquared {lengthScale = 1.0, periodicity = 2.5},
                  MlGp.DotProduct {sigma0 = 1.0})
      ]
      val fittedOk = List.all (fn k =>
        let
          val m = MlGp.fitGpr {
            kernel = k, alpha = 1.0e~6, nRestartsOptimizer = 0,
            normalizeY = false, seed = 0w3
          } (x1, y1)
          val {mean, std, ...} = MlGp.predictGpr {returnStd = true, returnCov = false} m x1
        in
          Real.isFinite (MlGp.gprLogMarginalLikelihood m)
          andalso Tensor.allClose {rtol = 1.0e~2, atol = 1.0e~2, equalNan = false} (mean, y1)
          andalso isSome std
        end) kernels

      (* Duplicate training rows with alpha = 0.0 -> tests adaptive Cholesky jitter fallback *)
      val xDup = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        0.0, 0.0,
        1.0, 1.0,
        2.0, 2.0
      ])
      val yDup = Tensor.fromList TensorDtype.f64 ([4], [1.0, 1.0, 2.0, 3.0])
      val mDup = MlGp.fitGpr {
        kernel = MlGp.Rbf {lengthScale = scalarF64 1.0, bounds = SOME (1.0, 1.0)},
        alpha = 0.0, nRestartsOptimizer = 0, normalizeY = false, seed = 0w1
      } (xDup, yDup)
      val predDup = MlGp.predictGpr {returnStd = true, returnCov = false} mDup xDup
    in
      check ("ARD learns much longer lengthScale for irrelevant feature",
        Tensor.get (lsArd, [1]) > 2.0 * Tensor.get (lsArd, [0]));
      check ("All kernel families optimize cleanly via analytical gradients", fittedOk);
      check ("Adaptive Cholesky jitter handles exact rank-deficient duplicate rows",
        Tensor.allClose {rtol = 1.0e~3, atol = 1.0e~3, equalNan = false} (#mean predDup, yDup))
    end

  fun testGpcLaplaceAndPipe () =
    let
      (* Binary moons dataset *)
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {
        nSamples = 50, noise = 0.08, shuffle = true, seed = 0w12
      }
      val cfgBin = {
        kernel = MlGp.Product (
          MlGp.Constant {constantValue = 1.0, bounds = NONE},
          MlGp.Rbf {lengthScale = scalarF64 1.0, bounds = NONE}
        ),
        maxIterPredict = 100,
        nRestartsOptimizer = 0,
        seed = 0w12
      }
      val gpcBin = MlGp.fitGpc cfgBin (xMoons, yMoons)
      val predBin = MlGp.predictGpc gpcBin xMoons
      val probaBin = MlGp.predictProbaGpc gpcBin xMoons
      val accBin = MlMetrics.accuracy {yTrue = yMoons, yPred = predBin, sampleWeight = NONE}
      val rowSumsBin = Tensor.sum {axes = SOME [1], keepdims = false} probaBin

      (* Multiclass OvR with non-contiguous Int64 labels (-1, 5, 10) *)
      val {x = xBlobs, y = yBlobs0, ...} = MlDataset.makeBlobs {
        nSamples = 45, nFeatures = 3, centers = 3, clusterStd = 0.4, seed = 0w33
      }
      val yBlobs = Tensor.fromVector TensorDtype.i64 ([45], Vector.map (fn v =>
        case Int64.toInt v of
          0 => Int64.fromInt ~1
        | 1 => Int64.fromInt 5
        | _ => Int64.fromInt 10) (Tensor.toVector yBlobs0))
      val gpcMulti = MlGp.fitGpc cfgBin (xBlobs, yBlobs)
      val predMulti = MlGp.predictGpc gpcMulti xBlobs
      val probaMulti = MlGp.predictProbaGpc gpcMulti xBlobs
      val accMulti = MlMetrics.accuracy {yTrue = yBlobs, yPred = predMulti, sampleWeight = NONE}
      val rowSumsMulti = Tensor.sum {axes = SOME [1], keepdims = false} probaMulti

      (* MlPipe adapters *)
      val regSpec = MlGp.asGpr MlGp.defaultGprConfig
      val xReg = Tensor.fromList TensorDtype.f64 ([8, 1], [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5])
      val yReg = Tensor.fromList TensorDtype.f64 ([8], [0.0, 0.25, 1.0, 2.25, 4.0, 6.25, 9.0, 12.25])
      val fReg = #fit regSpec (xReg, yReg, NONE)
      val r2Reg = MlMetrics.r2 {yTrue = yReg, yPred = #predict fReg xReg, sampleWeight = NONE}

      val clfSpec = MlGp.asGpc MlGp.defaultGpcConfig
      val fClf = #fit clfSpec (xBlobs, yBlobs, NONE)
      val accPipe = MlMetrics.accuracy {yTrue = yBlobs, yPred = #predict fClf xBlobs, sampleWeight = NONE}
    in
      check ("Binary Laplace GPC achieves > 0.90 accuracy and valid probabilities",
        accBin > 0.90
        andalso Tensor.shape probaBin = [50, 2]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (rowSumsBin, Tensor.ones TensorDtype.f64 [50]));
      check ("Multiclass OvR Laplace GPC preserves custom labels and > 0.95 accuracy",
        accMulti > 0.95
        andalso Tensor.shape probaMulti = [45, 3]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (rowSumsMulti, Tensor.ones TensorDtype.f64 [45]));
      check ("MlPipe asGpr and asGpc adapters work seamlessly",
        r2Reg > 0.99 andalso accPipe > 0.95 andalso isSome (#predictProba fClf));
      Expect.raises ("GPC with single class raises InvalidLabel",
        isMlErr MlError.InvalidLabel,
        fn () => MlGp.fitGpc cfgBin (xReg, Tensor.zeros TensorDtype.i64 [8]))
    end

  fun testNonFiniteFastFail () =
    let
      val nan = 0.0 / 0.0
      val inf = 1.0 / 0.0
      val xGood = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val xNan = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, nan, 3.0, 4.0, 5.0, 6.0])
      val xInf = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, inf, 4.0, 5.0, 6.0])
      val yGood = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      val yNan = Tensor.fromList TensorDtype.f64 ([3], [1.0, nan, 3.0])
      val yCls = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 0])
      val mGpr = MlGp.fitGpr MlGp.defaultGprConfig (xGood, yGood)
      val mGpc = MlGp.fitGpc MlGp.defaultGpcConfig (xGood, yCls)
    in
      Expect.raises ("fitGpr rejects NaN in X",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.fitGpr MlGp.defaultGprConfig (xNan, yGood));
      Expect.raises ("fitGpr rejects Inf in X",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.fitGpr MlGp.defaultGprConfig (xInf, yGood));
      Expect.raises ("fitGpr rejects NaN in y",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.fitGpr MlGp.defaultGprConfig (xGood, yNan));
      Expect.raises ("predictGpr rejects NaN in X",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.predictGpr {returnStd = false, returnCov = false} mGpr xNan);
      Expect.raises ("fitGpc rejects NaN in X",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.fitGpc MlGp.defaultGpcConfig (xNan, yCls));
      Expect.raises ("predictProbaGpc rejects Inf in X",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.predictProbaGpc mGpc xInf)
    end

  fun testAuditRegressions () =
    let
      val nan = 0.0 / 0.0
      val xSmall = Tensor.fromList TensorDtype.f64 ([3, 1], [0.0, 1.0, 2.0])
      val ySmall = Tensor.fromList TensorDtype.f64 ([3], [0.0, 1.0, 0.5])
      val yClsSmall = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 0])

      (* RationalQuadratic accuracy for tiny distance / huge alpha via ln1p *)
      val xRq1 = Tensor.fromList TensorDtype.f64 ([2, 1], [0.0, 1.0e~4])
      val kRqHuge = MlGp.RationalQuadratic {
        lengthScale = scalarF64 1.0, alpha = 1.0e6, bounds = NONE
      }
      val mRqHuge = MlGp.evalKernel kRqHuge (xRq1, xRq1)
      (* As alpha -> inf, (1 + r^2 / (2 alpha))^(-alpha) -> exp(-0.5 r^2) *)
      val expectedRq = Math.exp (~0.5 * 1.0e~8)

      (* Exact normalizeY unscaling of mean, std, and cov *)
      val xTr = Tensor.fromList TensorDtype.f64 ([6, 1], [0.0, 0.5, 1.0, 1.5, 2.0, 2.5])
      val yBase = Tensor.fromList TensorDtype.f64 ([6], [0.2, 0.8, 1.4, 0.9, 0.3, ~0.4])
      val yScaled = Tensor.add (Tensor.mul (yBase, scalarF64 10.0), scalarF64 50.0)
      val xTe = Tensor.fromList TensorDtype.f64 ([3, 1], [0.25, 1.25, 3.5])
      val kFixed = MlGp.Rbf {lengthScale = scalarF64 1.0, bounds = SOME (1.0, 1.0)}
      val gprBase = MlGp.fitGpr {
        kernel = kFixed, alpha = 1.0e~4, nRestartsOptimizer = 0,
        normalizeY = true, seed = 0w1
      } (xTr, yBase)
      val gprScaled = MlGp.fitGpr {
        kernel = kFixed, alpha = 1.0e~4, nRestartsOptimizer = 0,
        normalizeY = true, seed = 0w1
      } (xTr, yScaled)
      val pBase = MlGp.predictGpr {returnStd = true, returnCov = true} gprBase xTe
      val pScaled = MlGp.predictGpr {returnStd = true, returnCov = true} gprScaled xTe
      val expectedMean = Tensor.add (Tensor.mul (#mean pBase, scalarF64 10.0), scalarF64 50.0)
      val expectedStd = Tensor.mul (valOf (#std pBase), scalarF64 10.0)
      val expectedCov = Tensor.mul (valOf (#cov pBase), scalarF64 100.0)

      (* Fixed-bounds d=0 snapping when initial constantValue differs from fixed bound *)
      val gprSnapped = MlGp.fitGpr {
        kernel = MlGp.Constant {constantValue = 2.0, bounds = SOME (0.5, 0.5)},
        alpha = 1.0e~2, nRestartsOptimizer = 0, normalizeY = false, seed = 0w1
      } (xSmall, ySmall)
      val snappedVal =
        case MlGp.gprKernel gprSnapped of
          MlGp.Constant {constantValue, ...} => constantValue
        | _ => ~1.0

      (* GPC with tiny maxIterPredict = 1 preserves exact fHat = K * aHat and finite probabilities *)
      val gpcIter1 = MlGp.fitGpc {
        kernel = MlGp.Rbf {lengthScale = scalarF64 1.0, bounds = SOME (1.0, 1.0)},
        maxIterPredict = 1,
        nRestartsOptimizer = 0,
        seed = 0w5
      } (xSmall, yClsSmall)
      val probaIter1 = MlGp.predictProbaGpc gpcIter1 xSmall
      val sumsIter1 = Tensor.sum {axes = SOME [1], keepdims = false} probaIter1
    in
      Expect.raises ("Matern nu = NaN raises NonFiniteInput instead of falling through",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.evalKernel (MlGp.Matern {
          nu = nan, lengthScale = scalarF64 1.0, bounds = NONE
        }) (xSmall, xSmall));
      Expect.raises ("ExpSineSquared periodicity <= 0 raises InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlGp.evalKernel (MlGp.ExpSineSquared {
          lengthScale = 1.0, periodicity = 0.0
        }) (xSmall, xSmall));
      Expect.raises ("ExpSineSquared periodicity = NaN raises NonFiniteInput",
        isMlErr MlError.NonFiniteInput,
        fn () => MlGp.evalKernel (MlGp.ExpSineSquared {
          lengthScale = 1.0, periodicity = nan
        }) (xSmall, xSmall));
      check ("RationalQuadratic with tiny r and huge alpha avoids cancellation",
        approx (1.0e~12, Tensor.get (mRqHuge, [0, 1]), expectedRq));
      check ("normalizeY unscales mean, std, and cov consistently",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (#mean pScaled, expectedMean)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (valOf (#std pScaled), expectedStd)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (valOf (#cov pScaled), expectedCov));
      check ("Fixed-bounds d=0 snaps initial value to fixed bound",
        approx (1.0e~12, snappedVal, 0.5));
      check ("GPC with maxIterPredict = 1 produces finite valid probabilities",
        Tensor.shape probaIter1 = [3, 2]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (sumsIter1, Tensor.ones TensorDtype.f64 [3]));
      Expect.raises ("fitGpr rejects nRestartsOptimizer exceeding maxIter limit",
        isMlErr MlError.LimitExceeded,
        fn () => MlGp.fitGpr {
          kernel = kFixed, alpha = 1.0e~4,
          nRestartsOptimizer = #maxIter MlError.defaultLimits + 1,
          normalizeY = false, seed = 0w1
        } (xSmall, ySmall));
      Expect.raises ("fitGpc rejects maxIterPredict exceeding maxIter limit",
        isMlErr MlError.LimitExceeded,
        fn () => MlGp.fitGpc {
          kernel = kFixed,
          maxIterPredict = #maxIter MlError.defaultLimits + 1,
          nRestartsOptimizer = 0,
          seed = 0w1
        } (xSmall, yClsSmall))
    end

  val tests =
    Test.describe "ml/gp"
      [Test.it "kernels-and-eval" testKernelsAndEval,
       Test.it "gpr-interpolation-and-optimization" testGprInterpolationAndOptimization,
       Test.it "all-kernel-optimizers-and-ard" testAllKernelOptimizersAndArd,
       Test.it "gpc-laplace-and-pipe" testGpcLaplaceAndPipe,
       Test.it "non-finite-fast-fail" testNonFiniteFastFail,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlGpTestsMain =
  Main (struct val name = "ml/gp" val tests = MlGpTests.tests end)
val () = MlGpTestsMain.main ()
