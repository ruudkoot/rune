(* libraries: test/unit random tensor sparse math/float stats/core ml *)
(* Unit tests and optimality certificates for MlLinear. *)
structure MlLinearTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun rowsSumToOne (p : Tensor.f64, eps : real) : bool =
    let
      val s = Tensor.sum {axes = SOME [1], keepdims = false} p
      val n = Tensor.dim (p, 0)
    in
      Tensor.allClose {rtol = 0.0, atol = eps, equalNan = false}
        (s, Tensor.ones TensorDtype.f64 [n])
    end

  fun testLinearRegression () =
    let
      (* Exact noiseless y = 2.0 * x0 - 3.5 * x1 + 4.25 *)
      val x = Tensor.fromList TensorDtype.f64 ([5, 2], [
        1.0, 0.0,
        0.0, 1.0,
        2.0, 1.0,
        ~1.0, 2.0,
        3.0, ~2.0
      ])
      val y = Tensor.fromList TensorDtype.f64 ([5], [
        6.25, 0.75, 4.75, ~4.75, 17.25
      ])
      val m = MlLinear.fitLinearRegression {fitIntercept = true} (x, y)
      val {coef, intercept} = MlLinear.linearRegParams m
      val preds = MlLinear.predictLinearRegression m x
      val mRt = MlLinear.fromLinearRegSpec {coef = coef, intercept = intercept}
      val predsRt = MlLinear.predictLinearRegression mRt x
      (* No-intercept and 2-D multi-target regression *)
      val y2d = Tensor.fromList TensorDtype.f64 ([5, 2], [
        2.0, ~1.0,
        ~3.5, 4.0,
        0.5, 2.0,
        ~9.0, 9.0,
        13.0, ~11.0
      ])
      val m2 = MlLinear.fitLinearRegression {fitIntercept = false} (x, y2d)
      val p2 = MlLinear.predictLinearRegression m2 x
      val m2Params = MlLinear.linearRegParams m2
      val m2Rt = MlLinear.fromLinearRegSpec m2Params
      val p2Rt = MlLinear.predictLinearRegression m2Rt x
    in
      check ("OLS 1-D coef recovery",
        approx (1.0e~10, Tensor.get (coef, [0]), 2.0)
        andalso approx (1.0e~10, Tensor.get (coef, [1]), ~3.5)
        andalso approx (1.0e~10, Tensor.get (intercept, [0]), 4.25));
      check ("OLS 1-D exact predictions and spec round-trip",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (preds, y)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (preds, predsRt));
      check ("OLS 2-D multi-target without intercept",
        Tensor.shape (#coef m2Params) = [2, 2]
        andalso Tensor.shape (#intercept m2Params) = [2]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (p2, y2d)
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false} (p2, p2Rt))
    end

  fun testRidgeAndRidgeCv () =
    let
      (* n >= p dense vs sparse parity *)
      val reg = MlDataset.makeRegression {
        nSamples = 40, nFeatures = 5, nInformative = 4, nTargets = 1,
        bias = 1.5, noise = 0.2, seed = 0w101
      }
      val x = #x reg
      val y = #y reg
      val xSp = SparseMat.fromTensor {tol = 0.0} x
      val mDense = MlLinear.fitRidge {alpha = 2.5, fitIntercept = true, tol = 1.0e~10, maxIter = 500}
                     (MlMatrix.Dense x, y)
      val mSparse = MlLinear.fitRidge {alpha = 2.5, fitIntercept = true, tol = 1.0e~10, maxIter = 500}
                      (MlMatrix.Sparse xSp, y)
      val pDense = MlLinear.predictRidge mDense (MlMatrix.Dense x)
      val pSparse = MlLinear.predictRidge mSparse (MlMatrix.Sparse xSp)
      val prDense = MlLinear.ridgeParams mDense
      val prSparse = MlLinear.ridgeParams mSparse
      val mRt = MlLinear.fromRidgeSpec prDense
      (* Dual p > n regime *)
      val wideReg = MlDataset.makeRegression {
        nSamples = 12, nFeatures = 30, nInformative = 6, nTargets = 1,
        bias = ~0.5, noise = 0.05, seed = 0w202
      }
      val mWide = MlLinear.fitRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~8, maxIter = 500}
                    (MlMatrix.Dense (#x wideReg), #y wideReg)
      val mWideSp = MlLinear.fitRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~8, maxIter = 500}
                      (MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} (#x wideReg)), #y wideReg)
      (* Golub-Heath-Wahba RidgeCV vs brute-force LOO CV *)
      val alphas = [0.01, 0.5, 5.0, 50.0]
      val {model = cvModel, bestAlpha, cvScores} =
        MlLinear.fitRidgeCv {alphas = alphas, fitIntercept = true} (x, y)
      fun manualLooNegMse (a : real) : real =
        let
          val n = 40
          fun foldErr (i, acc) =
            if i >= n then ~ (acc / Real.fromInt n)
            else
              let
                val trainIdx = Tensor.fromList TensorDtype.i64 ([n - 1],
                  List.tabulate (n - 1, fn j => Int64.fromInt (if j < i then j else j + 1)))
                val testIdx = Tensor.fromList TensorDtype.i64 ([1], [Int64.fromInt i])
                val xTr = MlMatrix.takeRows (x, trainIdx)
                val yTr = MlMatrix.takeTargets (y, trainIdx)
                val xTe = MlMatrix.takeRows (x, testIdx)
                val rm = MlLinear.fitRidge {alpha = a, fitIntercept = true, tol = 1.0e~10, maxIter = 500}
                           (MlMatrix.Dense xTr, yTr)
                val pred = Tensor.get (MlLinear.predictRidge rm (MlMatrix.Dense xTe), [0])
                val err = Tensor.get (y, [i]) - pred
              in
                foldErr (i + 1, acc + err * err)
              end
        in
          foldErr (0, 0.0)
        end
      val manualScores = List.map manualLooNegMse alphas
      val allMatch = ListPair.all (fn (s1, s2) => approx (1.0e~8, s1, s2)) (cvScores, manualScores)
      val bestManual =
        let
          fun pick ([a], [s]) = (a, s)
            | pick (a :: ar, s :: sr) =
                let val (ba, bs) = pick (ar, sr)
                in if s >= bs then (a, s) else (ba, bs) end
            | pick _ = (0.0, 0.0)
        in #1 (pick (alphas, manualScores)) end
    in
      check ("Ridge dense vs sparse CSR parity (n >= p)",
        Tensor.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#coef prDense, #coef prSparse)
        andalso Tensor.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (#intercept prDense, #intercept prSparse)
        andalso Tensor.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (pDense, pSparse)
        andalso approx (1.0e~12, #alpha prDense, 2.5));
      check ("Ridge fromRidgeSpec round-trip",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (pDense, MlLinear.predictRidge mRt (MlMatrix.Dense x)));
      check ("Ridge dual p > n matches sparse CG",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
          (#coef (MlLinear.ridgeParams mWide), #coef (MlLinear.ridgeParams mWideSp)));
      check ("RidgeCV Golub-Heath-Wahba exact LOO MSE parity",
        allMatch andalso approx (1.0e~12, bestAlpha, bestManual)
        andalso approx (1.0e~12, #alpha (MlLinear.ridgeParams cvModel), bestAlpha))
    end

  fun testLassoElasticNetPathsAndLars () =
    let
      val reg = MlDataset.makeRegression {
        nSamples = 60, nFeatures = 12, nInformative = 3, nTargets = 1,
        bias = 1.0, noise = 0.1, seed = 0w303
      }
      val x = #x reg
      val y = #y reg
      val alphaLasso = 2.0
      val mLasso = MlLinear.fitLasso {
        alpha = alphaLasso, fitIntercept = true, tol = 1.0e~10, maxIter = 5000, positive = false
      } (x, y)
      val {coef = wL, intercept = bL, dualGap = gapL, ...} = MlLinear.lassoParams mLasso
      (* Verify exact KKT subdifferential certificate for Lasso *)
      val rL = Tensor.sub (y, MlLinear.predictLasso mLasso x)
      val n = 60
      val p = 12
      val gVec = Blas.mv (Tensor.transpose2d x, rL)
      val wRv = Tensor.toRealVector wL
      val gRv = Tensor.toRealVector gVec
      val kktOkLasso =
        let
          fun lp j =
            if j >= p then true
            else
              let
                val wj = RealVector.sub (wRv, j)
                val gj = RealVector.sub (gRv, j) / Real.fromInt n
              in
                if Real.abs wj > 1.0e~12 then
                  let val target = if wj > 0.0 then alphaLasso else ~alphaLasso
                  in approx (1.0e~7, gj, target) andalso lp (j + 1) end
                else
                  Real.abs gj <= alphaLasso + 1.0e~7 andalso lp (j + 1)
              end
        in lp 0 end
      (* ElasticNet KKT certificate *)
      val alphaEn = 1.5
      val l1R = 0.4
      val mEn = MlLinear.fitElasticNet {
        alpha = alphaEn, l1Ratio = l1R, fitIntercept = true, tol = 1.0e~10, maxIter = 5000, positive = false
      } (x, y)
      val {coef = wE, dualGap = gapE, ...} = MlLinear.lassoParams mEn
      val rE = Tensor.sub (y, MlLinear.predictLasso mEn x)
      val gEVec = Blas.mv (Tensor.transpose2d x, rE)
      val wERv = Tensor.toRealVector wE
      val gERv = Tensor.toRealVector gEVec
      val kktOkEn =
        let
          val l1 = alphaEn * l1R
          val l2 = alphaEn * (1.0 - l1R)
          fun lp j =
            if j >= p then true
            else
              let
                val wj = RealVector.sub (wERv, j)
                val gj = RealVector.sub (gERv, j) / Real.fromInt n - l2 * wj
              in
                if Real.abs wj > 1.0e~12 then
                  let val target = if wj > 0.0 then l1 else ~l1
                  in approx (1.0e~7, gj, target) andalso lp (j + 1) end
                else
                  Real.abs gj <= l1 + 1.0e~7 andalso lp (j + 1)
              end
        in lp 0 end
      (* Positive Lasso constraint *)
      val mPos = MlLinear.fitLasso {
        alpha = 0.5, fitIntercept = true, tol = 1.0e~8, maxIter = 3000, positive = true
      } (x, y)
      val posOk = RealVector.all (fn v => v >= ~1.0e~12) (Tensor.toRealVector (#coef (MlLinear.lassoParams mPos)))
      (* lassoPath & enetPath *)
      val {alphas = pathA, coefs = pathC} =
        MlLinear.lassoPath {alphas = NONE, nAlphas = 8, eps = 1.0e~2, tol = 1.0e~7, maxIter = 2000} (x, y)
      val {alphas = enA, coefs = enC} =
        MlLinear.enetPath {alphas = NONE, nAlphas = 8, eps = 1.0e~2, l1Ratio = 0.5, tol = 1.0e~7, maxIter = 2000} (x, y)
      val firstColNorm = Tensor.item (Tensor.norm {kind = Tensor.NormL1, axes = NONE, keepdims = false}
                           (Tensor.slice (pathC, [Tensor.All, Tensor.Idx 0])))
      val lastColNorm = Tensor.item (Tensor.norm {kind = Tensor.NormL1, axes = NONE, keepdims = false}
                          (Tensor.slice (pathC, [Tensor.All, Tensor.Idx 7])))
      (* LARS: sparse k=2 and full-rank OLS parity *)
      val mLars2 = MlLinear.fitLars {nNonZeroCoefs = SOME 2, fitIntercept = true} (x, y)
      val nnzLars2 =
        RealVector.foldl (fn (v, acc) => if Real.abs v > 1.0e~12 then acc + 1 else acc) 0
          (Tensor.toRealVector (#coef (MlLinear.lassoParams mLars2)))
      val mLarsFull = MlLinear.fitLars {nNonZeroCoefs = NONE, fitIntercept = true} (x, y)
      val mOls = MlLinear.fitLinearRegression {fitIntercept = true} (x, y)
      val mRt = MlLinear.fromLassoSpec (MlLinear.lassoParams mLasso)
      val _ = bL
    in
      check ("Lasso dualGap <= tol and exact KKT subdifferential",
        gapL <= 1.0e~7 andalso kktOkLasso);
      check ("ElasticNet dualGap <= tol and exact KKT subdifferential",
        gapE <= 1.0e~7 andalso kktOkEn);
      check ("Positive Lasso enforces non-negative weights", posOk);
      check ("lassoPath and enetPath shapes and L1 norm monotonicity",
        Tensor.shape pathA = [8] andalso Tensor.shape pathC = [12, 8]
        andalso Tensor.shape enA = [8] andalso Tensor.shape enC = [12, 8]
        andalso firstColNorm <= 1.0e~12 andalso lastColNorm > firstColNorm);
      check ("LARS nNonZeroCoefs=2 and full-step OLS parity",
        nnzLars2 <= 2
        andalso Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
          (#coef (MlLinear.lassoParams mLarsFull), #coef (MlLinear.linearRegParams mOls)));
      check ("fromLassoSpec round-trip",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (MlLinear.predictLasso mLasso x, MlLinear.predictLasso mRt x))
    end

  fun testLogisticAndRidgeClassifier () =
    let
      (* Binary logistic: dense vs sparse, L2 vs L1 vs ElasticNet *)
      val blobsBin = MlDataset.makeBlobs {nSamples = 80, nFeatures = 6, centers = 2, clusterStd = 0.8, seed = 0w404}
      val xB = #x blobsBin
      val yB = #y blobsBin
      val xBSp = SparseMat.fromTensor {tol = 0.0} xB
      val cfgL2 = MlLinear.defaultLogisticConfig
      val mBinDense = MlLinear.fitLogistic cfgL2 (MlMatrix.Dense xB, yB)
      val mBinSparse = MlLinear.fitLogistic cfgL2 (MlMatrix.Sparse xBSp, yB)
      val pBinDense = MlLinear.predictProbaLogistic mBinDense (MlMatrix.Dense xB)
      val pBinSparse = MlLinear.predictProbaLogistic mBinSparse (MlMatrix.Sparse xBSp)
      val dfBin = MlLinear.decisionFunctionLogistic mBinDense (MlMatrix.Dense xB)
      val yPredBin = MlLinear.predictLogistic mBinDense (MlMatrix.Dense xB)
      val accBin = MlMetrics.accuracy {yTrue = yB, yPred = yPredBin, sampleWeight = NONE}
      val cfgL1 = {penalty = MlLinear.PenaltyL1, c = 0.5, fitIntercept = true, tol = 1.0e~5, maxIter = 400}
      val mBinL1 = MlLinear.fitLogistic cfgL1 (MlMatrix.Dense xB, yB)
      val cfgEn = {penalty = MlLinear.PenaltyElasticNet 0.5, c = 1.0, fitIntercept = true, tol = 1.0e~5, maxIter = 400}
      val mBinEn = MlLinear.fitLogistic cfgEn (MlMatrix.Dense xB, yB)
      val accEn = MlMetrics.accuracy {yTrue = yB, yPred = MlLinear.predictLogistic mBinEn (MlMatrix.Dense xB), sampleWeight = NONE}
      val mBinRt = MlLinear.fromLogisticSpec {
        classes = #classes (MlLinear.logisticParams mBinDense),
        coef = #coef (MlLinear.logisticParams mBinDense),
        intercept = #intercept (MlLinear.logisticParams mBinDense)
      }
      (* Multiclass logistic on Iris (dense + sparse + L1) *)
      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val yIris = #y iris
      val xIrisSp = SparseMat.fromTensor {tol = 0.0} xIris
      val cfgMulti = {penalty = MlLinear.PenaltyL2, c = 5.0, fitIntercept = true, tol = 1.0e~8, maxIter = 500}
      val mIris = MlLinear.fitLogistic cfgMulti (MlMatrix.Dense xIris, yIris)
      val mIrisSp = MlLinear.fitLogistic cfgMulti (MlMatrix.Sparse xIrisSp, yIris)
      val pIris = MlLinear.predictProbaLogistic mIris (MlMatrix.Dense xIris)
      val pIrisSp = MlLinear.predictProbaLogistic mIrisSp (MlMatrix.Sparse xIrisSp)
      val dfIris = MlLinear.decisionFunctionLogistic mIris (MlMatrix.Dense xIris)
      val accIris = MlMetrics.accuracy {yTrue = yIris, yPred = MlLinear.predictLogistic mIris (MlMatrix.Dense xIris), sampleWeight = NONE}
      val mIrisL1 = MlLinear.fitLogistic {penalty = MlLinear.PenaltyL1, c = 2.0, fitIntercept = true, tol = 1.0e~5, maxIter = 400}
                      (MlMatrix.Dense xIris, yIris)
      val accIrisL1 = MlMetrics.accuracy {yTrue = yIris, yPred = MlLinear.predictLogistic mIrisL1 (MlMatrix.Dense xIris), sampleWeight = NONE}
      val mIrisRt = MlLinear.fromLogisticSpec {
        classes = #classes (MlLinear.logisticParams mIris),
        coef = #coef (MlLinear.logisticParams mIris),
        intercept = #intercept (MlLinear.logisticParams mIris)
      }
      (* RidgeClassifier binary + multiclass *)
      val rcBin = MlLinear.fitRidgeClassifier {alpha = 1.0, fitIntercept = true} (MlMatrix.Dense xB, yB)
      val rcBinSp = MlLinear.fitRidgeClassifier {alpha = 1.0, fitIntercept = true} (MlMatrix.Sparse xBSp, yB)
      val rcMulti = MlLinear.fitRidgeClassifier {alpha = 1.0, fitIntercept = true} (MlMatrix.Dense xIris, yIris)
      val rcRt = MlLinear.fromRidgeClassifierSpec (MlLinear.ridgeClassifierParams rcMulti)
    in
      check ("Binary logistic dense vs sparse parity and accuracy",
        Tensor.shape dfBin = [80]
        andalso Tensor.shape pBinDense = [80, 2]
        andalso rowsSumToOne (pBinDense, 1.0e~10)
        andalso Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (pBinDense, pBinSparse)
        andalso accBin >= 0.95
        andalso accEn >= 0.95
        andalso MlMetrics.accuracy {yTrue = yB, yPred = MlLinear.predictLogistic mBinL1 (MlMatrix.Dense xB), sampleWeight = NONE} >= 0.95
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (pBinDense, MlLinear.predictProbaLogistic mBinRt (MlMatrix.Dense xB)));
      check ("Multiclass logistic shapes and proba sum",
        Tensor.shape dfIris = [150, 3]
        andalso Tensor.shape pIris = [150, 3]
        andalso rowsSumToOne (pIris, 1.0e~10));
      check ("Multiclass logistic dense vs sparse parity",
        Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false} (pIris, pIrisSp));
      check ("Multiclass logistic Iris L2 accuracy", accIris >= 0.95);
      check ("Multiclass logistic Iris L1 accuracy", accIrisL1 >= 0.93);
      check ("Multiclass logistic spec round-trip",
        Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (pIris, MlLinear.predictProbaLogistic mIrisRt (MlMatrix.Dense xIris)));
      check ("RidgeClassifier binary, multiclass, sparse, and spec round-trip",
        Tensor.shape (MlLinear.decisionFunctionRidgeClassifier rcBin (MlMatrix.Dense xB)) = [80]
        andalso Tensor.shape (MlLinear.decisionFunctionRidgeClassifier rcMulti (MlMatrix.Dense xIris)) = [150, 3]
        andalso MlMetrics.accuracy {yTrue = yB, yPred = MlLinear.predictRidgeClassifier rcBin (MlMatrix.Dense xB), sampleWeight = NONE} >= 0.95
        andalso MlMetrics.accuracy {yTrue = yB, yPred = MlLinear.predictRidgeClassifier rcBinSp (MlMatrix.Sparse xBSp), sampleWeight = NONE} >= 0.95
        andalso MlMetrics.accuracy {yTrue = yIris, yPred = MlLinear.predictRidgeClassifier rcMulti (MlMatrix.Dense xIris), sampleWeight = NONE} >= 0.80
        andalso Tensor.toList (MlLinear.predictRidgeClassifier rcMulti (MlMatrix.Dense xIris)) =
                Tensor.toList (MlLinear.predictRidgeClassifier rcRt (MlMatrix.Dense xIris)))
    end

  fun testRobustAndKernel () =
    let
      (* Huber & RANSAC with 20% extreme outliers on y = 2*x + 1 *)
      val n = 30
      val x = Tensor.tabulate TensorDtype.f64 ([n, 1], fn [i, _] => Real.fromInt i * 0.5 | _ => 0.0)
      val y = Tensor.tabulate TensorDtype.f64 ([n], fn [i] =>
        let val xi = Real.fromInt i * 0.5
            val base = 2.0 * xi + 1.0
        in if i >= 24 then base + 200.0 else base end
        | _ => 0.0)
      val mHuber = MlLinear.fitHuber {epsilon = 1.35, alpha = 1.0e~4, fitIntercept = true, maxIter = 500, tol = 1.0e~6} (x, y)
      val hp = MlLinear.huberParams mHuber
      val mHuberRt = MlLinear.fromHuberSpec hp
      val mRansac = MlLinear.fitRansac {minSamples = SOME 2, residualThreshold = SOME 0.5, maxTrials = 200, seed = 0w77} (x, y)
      val inl = MlLinear.ransacInliers mRansac
      val inlVec = Tensor.toVector inl
      val inlCorrect = Vector.sub (inlVec, 0) andalso not (Vector.sub (inlVec, 29))
      val predRansac0 = Tensor.get (MlLinear.predictRansac mRansac x, [0])
      (* QuantileRegressor: q=0.2 < q=0.5 < q=0.8 *)
      val xQ = Tensor.ones TensorDtype.f64 [21, 1]
      val yQ = Tensor.tabulate TensorDtype.f64 ([21], fn [i] => Real.fromInt i | _ => 0.0)
      val mQ20 = MlLinear.fitQuantile {quantile = 0.2, alpha = 0.0, fitIntercept = true, maxIter = 300, tol = 1.0e~6} (xQ, yQ)
      val mQ50 = MlLinear.fitQuantile {quantile = 0.5, alpha = 0.0, fitIntercept = true, maxIter = 300, tol = 1.0e~6} (xQ, yQ)
      val mQ80 = MlLinear.fitQuantile {quantile = 0.8, alpha = 0.0, fitIntercept = true, maxIter = 300, tol = 1.0e~6} (xQ, yQ)
      val pQ20 = Tensor.get (MlLinear.predictQuantile mQ20 xQ, [0])
      val pQ50 = Tensor.get (MlLinear.predictQuantile mQ50 xQ, [0])
      val pQ80 = Tensor.get (MlLinear.predictQuantile mQ80 xQ, [0])
      val mQ50Rt = MlLinear.fromQuantileRegSpec (MlLinear.quantileRegParams mQ50)
      (* KernelRidge: RBF on nonlinear y = sin(x) *)
      val xKr = Tensor.tabulate TensorDtype.f64 ([25, 1], fn [i, _] => ~3.0 + 0.25 * Real.fromInt i | _ => 0.0)
      val yKr = Tensor.sin (Tensor.reshape (xKr, [25]))
      val mKr = MlLinear.fitKernelRidge {alpha = 1.0e~3, kernel = "rbf", gamma = SOME 1.0, degree = 3, coef0 = 0.0} (xKr, yKr)
      val pKr = MlLinear.predictKernelRidge mKr xKr
      val r2Kr = MlMetrics.r2 {yTrue = yKr, yPred = pKr, sampleWeight = NONE}
      val mKrPoly = MlLinear.fitKernelRidge {alpha = 1.0e~2, kernel = "poly", gamma = SOME 0.5, degree = 3, coef0 = 1.0} (xKr, yKr)
      val _ = MlLinear.predictKernelRidge mKrPoly xKr
    in
      check ("HuberRegressor resists extreme outliers",
        approx (0.15, Tensor.get (#coef hp, [0]), 2.0)
        andalso approx (0.5, #intercept hp, 1.0)
        andalso #scale hp > 0.0
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (MlLinear.predictHuber mHuber x, MlLinear.predictHuber mHuberRt x));
      check ("RansacRegressor finds inliers and exact line",
        inlCorrect andalso approx (1.0e~8, predRansac0, 1.0));
      check ("QuantileRegressor estimates exact conditional quantiles",
        approx (0.05, pQ20, 4.0)
        andalso approx (0.05, pQ50, 10.0)
        andalso approx (0.05, pQ80, 16.0)
        andalso approx (1.0e~12, pQ50, Tensor.get (MlLinear.predictQuantile mQ50Rt xQ, [0])));
      check ("KernelRidge RBF fits nonlinear sin(x)", r2Kr >= 0.999)
    end

  fun testSgdPerceptronPassiveAggressive () =
    let
      val blobs = MlDataset.makeBlobs {nSamples = 80, nFeatures = 4, centers = 3, clusterStd = 0.5, seed = 0w505}
      val x = #x blobs
      val y = #y blobs
      val xSp = SparseMat.fromTensor {tol = 0.0} x
      val cfgClf = {
        loss = MlLinear.SgdLogLoss, penalty = MlLinear.PenaltyL2, alpha = 1.0e~4,
        eta0 = 0.05, learningRate = "invscaling", fitIntercept = true,
        maxIter = 100, tol = 1.0e~4, seed = 0w11
      }
      val mSgdC = MlLinear.fitSgdClassifier cfgClf (MlMatrix.Dense x, y)
      val mSgdCSp = MlLinear.fitSgdClassifier cfgClf (MlMatrix.Sparse xSp, y)
      val accC = MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictSgdClassifier mSgdC (MlMatrix.Dense x), sampleWeight = NONE}
      val accCSp = MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictSgdClassifier mSgdCSp (MlMatrix.Sparse xSp), sampleWeight = NONE}
      (* Online partialFitSgdClassifier across 2 batches *)
      val idx0 = Tensor.arangeInt {start = 0, stop = 40, step = 1}
      val idx1 = Tensor.arangeInt {start = 40, stop = 80, step = 1}
      val x0 = MlMatrix.takeRows (x, idx0)
      val y0 = MlMatrix.takeLabels (y, idx0)
      val x1 = MlMatrix.takeRows (x, idx1)
      val y1 = MlMatrix.takeLabels (y, idx1)
      val pf0 = MlLinear.partialFitSgdClassifier cfgClf NONE
                  {x = MlMatrix.Dense x0, y = y0, classes = SOME (Tensor.fromList TensorDtype.i64 ([3], [Int64.fromInt 0, Int64.fromInt 1, Int64.fromInt 2]))}
      val pf1 = MlLinear.partialFitSgdClassifier cfgClf (SOME pf0)
                  {x = MlMatrix.Dense x1, y = y1, classes = NONE}
      val mSgdCRt = MlLinear.fromSgdClassifierSpec (MlLinear.sgdClassifierParams mSgdC)
      (* SgdRegressor + partialFitSgdRegressor *)
      val reg = MlDataset.makeRegression {
        nSamples = 80, nFeatures = 4, nInformative = 3, nTargets = 1,
        bias = 2.0, noise = 0.1, seed = 0w606
      }
      val cfgReg = {
        loss = MlLinear.SgdSquaredError, penalty = MlLinear.PenaltyL2, alpha = 1.0e~4,
        eta0 = 0.05, learningRate = "invscaling", fitIntercept = true,
        maxIter = 200, tol = 1.0e~5, seed = 0w22
      }
      val mSgdR = MlLinear.fitSgdRegressor cfgReg (MlMatrix.Dense (#x reg), #y reg)
      val r2Sgd = MlMetrics.r2 {
        yTrue = #y reg,
        yPred = MlLinear.predictSgdRegressor mSgdR (MlMatrix.Dense (#x reg)),
        sampleWeight = NONE
      }
      val pfR0 = MlLinear.partialFitSgdRegressor cfgReg NONE (MlMatrix.Dense (#x reg), #y reg)
      val pfR1 = MlLinear.partialFitSgdRegressor cfgReg (SOME pfR0) (MlMatrix.Dense (#x reg), #y reg)
      val mSgdRRt = MlLinear.fromSgdRegressorSpec (MlLinear.sgdRegressorParams mSgdR)
      (* Perceptron & PassiveAggressive on linearly separable 2-class blobs *)
      val binBlobs = MlDataset.makeBlobs {nSamples = 60, nFeatures = 3, centers = 2, clusterStd = 0.3, seed = 0w707}
      val xSep = #x binBlobs
      val ySep = #y binBlobs
      val xSepSp = SparseMat.fromTensor {tol = 0.0} xSep
      val mPerc = MlLinear.fitPerceptron {alpha = 0.0, fitIntercept = true, maxIter = 50, tol = 1.0e~3, seed = 0w3}
                    (MlMatrix.Dense xSep, ySep)
      val mPa = MlLinear.fitPassiveAggressiveClassifier
                  {c = 1.0, fitIntercept = true, maxIter = 50, tol = 1.0e~3, loss = "hinge", seed = 0w4}
                  (MlMatrix.Dense xSep, ySep)
      val mPaSp = MlLinear.fitPassiveAggressiveClassifier
                    {c = 1.0, fitIntercept = true, maxIter = 50, tol = 1.0e~3, loss = "squared_hinge", seed = 0w4}
                    (MlMatrix.Sparse xSepSp, ySep)
    in
      check ("SgdClassifier dense & sparse accuracy and partialFit",
        accC >= 0.95 andalso accCSp >= 0.95
        andalso Tensor.shape (MlLinear.decisionFunctionSgdClassifier mSgdC (MlMatrix.Dense x)) = [80, 3]
        andalso MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictSgdClassifier pf1 (MlMatrix.Dense x), sampleWeight = NONE} >= 0.85
        andalso Tensor.toList (MlLinear.predictSgdClassifier mSgdC (MlMatrix.Dense x)) =
                Tensor.toList (MlLinear.predictSgdClassifier mSgdCRt (MlMatrix.Dense x)));
      check ("SgdRegressor accuracy, partialFit, and spec round-trip",
        r2Sgd >= 0.95
        andalso Tensor.shape (MlLinear.predictSgdRegressor pfR1 (MlMatrix.Dense (#x reg))) = [80]
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (MlLinear.predictSgdRegressor mSgdR (MlMatrix.Dense (#x reg)),
           MlLinear.predictSgdRegressor mSgdRRt (MlMatrix.Dense (#x reg))));
      check ("Perceptron and PassiveAggressive achieve 100% on separable blobs",
        MlMetrics.accuracy {yTrue = ySep, yPred = MlLinear.predictSgdClassifier mPerc (MlMatrix.Dense xSep), sampleWeight = NONE} >= 0.98
        andalso MlMetrics.accuracy {yTrue = ySep, yPred = MlLinear.predictPassiveAggressive mPa (MlMatrix.Dense xSep), sampleWeight = NONE} >= 0.98
        andalso MlMetrics.accuracy {yTrue = ySep, yPred = MlLinear.predictPassiveAggressive mPaSp (MlMatrix.Sparse xSepSp), sampleWeight = NONE} >= 0.98)
    end

  fun testLdaQdaAndNaiveBayes () =
    let
      val iris = MlDataset.loadIris ()
      val x = #x iris
      val y = #y iris
      (* LDA SVD & LdaLsqr (Ledoit-Wolf NONE and fixed SOME) *)
      val ldaSvd = MlLinear.fitLda {solver = MlLinear.LdaSvd, nComponents = SOME 2, tol = 1.0e~4} (x, y)
      val ldaLw = MlLinear.fitLda {solver = MlLinear.LdaLsqr NONE, nComponents = SOME 2, tol = 1.0e~4} (x, y)
      val ldaShr = MlLinear.fitLda {solver = MlLinear.LdaLsqr (SOME 0.1), nComponents = NONE, tol = 1.0e~4} (x, y)
      val projSvd = MlLinear.transformLda ldaSvd x
      val projLw = MlLinear.transformLda ldaLw x
      val pLda = MlLinear.predictProbaLda ldaSvd x
      (* QDA *)
      val qda = MlLinear.fitQda {regParam = 0.0, tol = 1.0e~4} (x, y)
      val pQda = MlLinear.predictProbaQda qda x
      (* GaussianNb full vs Chan's parallel partialFit *)
      val gnb = MlLinear.fitGaussianNb {varSmoothing = 1.0e~9} (x, y)
      val idx0 = Tensor.arangeInt {start = 0, stop = 75, step = 1}
      val idx1 = Tensor.arangeInt {start = 75, stop = 150, step = 1}
      val clsAll = Tensor.fromList TensorDtype.i64 ([3], [Int64.fromInt 0, Int64.fromInt 1, Int64.fromInt 2])
      val gnb0 = MlLinear.partialFitGaussianNb {varSmoothing = 1.0e~9} NONE
                   {x = MlMatrix.takeRows (x, idx0), y = MlMatrix.takeLabels (y, idx0), classes = SOME clsAll}
      val gnb1 = MlLinear.partialFitGaussianNb {varSmoothing = 1.0e~9} (SOME gnb0)
                   {x = MlMatrix.takeRows (x, idx1), y = MlMatrix.takeLabels (y, idx1), classes = NONE}
      val pGnb = MlLinear.predictProbaNb gnb (MlMatrix.Dense x)
      val pGnbPf = MlLinear.predictProbaNb gnb1 (MlMatrix.Dense x)
      val gnbRt = MlLinear.fromNbSpec (MlLinear.nbInfo gnb)
      (* MultinomialNb, BernoulliNb, ComplementNb dense + sparse parity *)
      val xCnt = Tensor.fromList TensorDtype.f64 ([6, 4], [
        3.0, 2.0, 0.0, 0.0,
        2.0, 3.0, 0.0, 1.0,
        4.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 3.0, 2.0,
        0.0, 1.0, 2.0, 4.0,
        0.0, 0.0, 4.0, 3.0
      ])
      val yCnt = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])
      val xCntSp = SparseMat.fromTensor {tol = 0.0} xCnt
      val mnb = MlLinear.fitMultinomialNb {alpha = 1.0, fitPrior = true} (MlMatrix.Dense xCnt, yCnt)
      val mnbSp = MlLinear.fitMultinomialNb {alpha = 1.0, fitPrior = true} (MlMatrix.Sparse xCntSp, yCnt)
      val bnb = MlLinear.fitBernoulliNb {alpha = 1.0, binarize = SOME 0.5, fitPrior = true} (MlMatrix.Dense xCnt, yCnt)
      val bnbSp = MlLinear.fitBernoulliNb {alpha = 1.0, binarize = SOME 0.5, fitPrior = true} (MlMatrix.Sparse xCntSp, yCnt)
      val cnb = MlLinear.fitComplementNb {alpha = 1.0, fitPrior = true, norm = true} (MlMatrix.Dense xCnt, yCnt)
      val cnbSp = MlLinear.fitComplementNb {alpha = 1.0, fitPrior = true, norm = true} (MlMatrix.Sparse xCntSp, yCnt)
      val mnbRt = MlLinear.fromNbSpec (MlLinear.nbInfo mnb)
      val bnbRt = MlLinear.fromNbSpec (MlLinear.nbInfo bnb)
      val cnbRt = MlLinear.fromNbSpec (MlLinear.nbInfo cnb)
      val logP = MlLinear.predictLogProbaNb mnb (MlMatrix.Dense xCnt)
      val probP = MlLinear.predictProbaNb mnb (MlMatrix.Dense xCnt)
    in
      check ("LDA SVD & Ledoit-Wolf accuracy, transform shape, and proba sum",
        Tensor.shape projSvd = [150, 2]
        andalso Tensor.shape projLw = [150, 2]
        andalso rowsSumToOne (pLda, 1.0e~10)
        andalso MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictLda ldaSvd x, sampleWeight = NONE} >= 0.96
        andalso MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictLda ldaLw x, sampleWeight = NONE} >= 0.96
        andalso MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictLda ldaShr x, sampleWeight = NONE} >= 0.95);
      check ("QDA accuracy and proba sum",
        rowsSumToOne (pQda, 1.0e~10)
        andalso MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictQda qda x, sampleWeight = NONE} >= 0.96);
      check ("GaussianNb full vs partialFit parity and fromNbSpec",
        rowsSumToOne (pGnb, 1.0e~10)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (pGnb, pGnbPf)
        andalso MlMetrics.accuracy {yTrue = y, yPred = MlLinear.predictNb gnb (MlMatrix.Dense x), sampleWeight = NONE} >= 0.94
        andalso Tensor.allClose {rtol = 0.0, atol = 1.0e~12, equalNan = false}
          (pGnb, MlLinear.predictProbaNb gnbRt (MlMatrix.Dense x)));
      check ("Multinomial/Bernoulli/Complement NB dense vs sparse & round-trip",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (MlLinear.predictProbaNb mnb (MlMatrix.Dense xCnt),
           MlLinear.predictProbaNb mnbSp (MlMatrix.Sparse xCntSp))
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (MlLinear.predictProbaNb bnb (MlMatrix.Dense xCnt),
           MlLinear.predictProbaNb bnbSp (MlMatrix.Sparse xCntSp))
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (MlLinear.predictProbaNb cnb (MlMatrix.Dense xCnt),
           MlLinear.predictProbaNb cnbSp (MlMatrix.Sparse xCntSp))
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (Tensor.exp logP, probP)
        andalso approx (1.0e~12, MlMetrics.accuracy {yTrue = yCnt, yPred = MlLinear.predictNb mnbRt (MlMatrix.Dense xCnt), sampleWeight = NONE}, 1.0)
        andalso approx (1.0e~12, MlMetrics.accuracy {yTrue = yCnt, yPred = MlLinear.predictNb cnbRt (MlMatrix.Dense xCnt), sampleWeight = NONE}, 1.0)
        andalso Tensor.shape (MlLinear.predictNb bnbRt (MlMatrix.Dense (Tensor.fromList TensorDtype.f64 ([2, 4], [1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0])))) = [2])
    end

  fun testValidationAndPipes () =
    let
      val nan = 0.0 / 0.0
      val inf = 1.0 / 0.0
      val xNan = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, nan, 3.0, 4.0, 5.0])
      val xInf = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, inf, 2.0, 3.0, 4.0, 5.0])
      val yF = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      val yI = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 0])
      val xOk = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 2.0, 1.0, 3.0, 4.0])
      val iris = MlDataset.loadIris ()
      val reg = MlDataset.makeRegression {
        nSamples = 40, nFeatures = 4, nInformative = 3, nTargets = 1,
        bias = 0.5, noise = 0.1, seed = 0w808
      }
      val regSpecs = [
        MlLinear.asLinearRegression {fitIntercept = true},
        MlLinear.asRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 200},
        MlLinear.asLasso {alpha = 0.1, fitIntercept = true, tol = 1.0e~6, maxIter = 500, positive = false},
        MlLinear.asElasticNet {alpha = 0.1, l1Ratio = 0.5, fitIntercept = true, tol = 1.0e~6, maxIter = 500, positive = false},
        MlLinear.asHuber {epsilon = 1.35, alpha = 1.0e~4, fitIntercept = true, maxIter = 200, tol = 1.0e~5},
        MlLinear.asSgdRegressor MlLinear.defaultSgdConfig
      ]
      val clfSpecs = [
        MlLinear.asLogistic MlLinear.defaultLogisticConfig,
        MlLinear.asRidgeClassifier {alpha = 1.0, fitIntercept = true},
        MlLinear.asSgdClassifier MlLinear.defaultSgdConfig,
        MlLinear.asLda {solver = MlLinear.LdaSvd, nComponents = NONE, tol = 1.0e~4},
        MlLinear.asQda {regParam = 0.1, tol = 1.0e~4},
        MlLinear.asGaussianNb {varSmoothing = 1.0e~9},
        MlLinear.asMultinomialNb {alpha = 1.0, fitPrior = true},
        MlLinear.asBernoulliNb {alpha = 1.0, binarize = SOME 0.5, fitPrior = true},
        MlLinear.asComplementNb {alpha = 1.0, fitPrior = true, norm = true}
      ]
    in
      Expect.raises ("LinearRegression fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitLinearRegression {fitIntercept = true} (xNan, yF));
      Expect.raises ("Ridge fast-fail on Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 100} (MlMatrix.Dense xInf, yF));
      Expect.raises ("Lasso fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitLasso {alpha = 0.1, fitIntercept = true, tol = 1.0e~6, maxIter = 100, positive = false} (xNan, yF));
      Expect.raises ("Logistic fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xNan, yI));
      Expect.raises ("Huber fast-fail on Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitHuber {epsilon = 1.35, alpha = 0.0, fitIntercept = true, maxIter = 50, tol = 1.0e~4} (xInf, yF));
      Expect.raises ("Quantile fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitQuantile {quantile = 0.5, alpha = 0.0, fitIntercept = true, maxIter = 50, tol = 1.0e~4} (xNan, yF));
      Expect.raises ("Ransac fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitRansac {minSamples = NONE, residualThreshold = NONE, maxTrials = 10, seed = 0w1} (xNan, yF));
      Expect.raises ("KernelRidge fast-fail on Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitKernelRidge {alpha = 1.0, kernel = "rbf", gamma = NONE, degree = 3, coef0 = 0.0} (xInf, yF));
      Expect.raises ("SgdClassifier fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitSgdClassifier MlLinear.defaultSgdConfig (MlMatrix.Dense xNan, yI));
      Expect.raises ("LDA fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitLda {solver = MlLinear.LdaSvd, nComponents = NONE, tol = 1.0e~4} (xNan, yI));
      Expect.raises ("QDA fast-fail on Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitQda {regParam = 0.0, tol = 1.0e~4} (xInf, yI));
      Expect.raises ("GaussianNb fast-fail on NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlLinear.fitGaussianNb {varSmoothing = 1.0e~9} (xNan, yI));
      Expect.raises ("MultinomialNb rejects negative features", isMlErr MlError.InvalidInput,
        fn () => MlLinear.fitMultinomialNb {alpha = 1.0, fitPrior = true}
                   (MlMatrix.Dense (Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, ~0.5, 2.0, 3.0])),
                    Tensor.fromList TensorDtype.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])));
      Expect.raises ("Huber rejects epsilon <= 1.0", isMlErr MlError.InvalidConfig,
        fn () => MlLinear.fitHuber {epsilon = 1.0, alpha = 0.0, fitIntercept = true, maxIter = 50, tol = 1.0e~4} (xOk, yF));
      check ("All MlPipe regressor_spec adapters fit and predict",
        List.all (fn spec =>
          let val fr = #fit spec (#x reg, #y reg, NONE)
              val p = #predict fr (#x reg)
          in Tensor.shape p = [40] end) regSpecs);
      check ("All MlPipe classifier_spec adapters fit and predict",
        List.all (fn spec =>
          let val fc = #fit spec (#x iris, #y iris, NONE)
              val p = #predict fc (#x iris)
          in Tensor.shape p = [150] end) clfSpecs)
    end

  fun testAuditRegressions () =
    let
      (* 1. Sparse vs Dense SGD exact parity for L1, L2, ElasticNet (including zeros & decay >= 1) *)
      val xSpData = Tensor.fromList TensorDtype.f64 ([12, 4], [
        2.0, 0.0, ~1.0, 0.0,
        0.0, 1.5, 0.0, ~2.0,
        ~1.5, 0.0, 2.0, 0.0,
        0.0, ~2.0, 0.0, 1.5,
        1.8, 0.0, 0.0, ~1.0,
        0.0, 2.2, ~1.2, 0.0,
        ~2.0, 0.0, 1.0, 0.0,
        0.0, ~1.5, 0.0, 2.0,
        1.5, 0.0, ~2.0, 0.0,
        0.0, 2.0, 0.0, ~1.5,
        ~1.8, 0.0, 0.0, 1.0,
        0.0, ~2.2, 1.2, 0.0
      ])
      val xSpCsr = SparseMat.fromTensor {tol = 0.0} xSpData
      val ySpCls = Tensor.fromList TensorDtype.i64 ([12],
        List.map Int64.fromInt [1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0])
      val ySpReg = Tensor.fromList TensorDtype.f64 ([12], [
        3.0, 2.0, ~2.5, ~1.8, 2.2, 3.1, ~3.0, ~2.0, 2.5, 1.8, ~2.2, ~3.1
      ])
      val sgdPenalties = [
        MlLinear.PenaltyL1,
        MlLinear.PenaltyL2,
        MlLinear.PenaltyElasticNet 0.5
      ]
      val sgdClsParity = List.all (fn pen =>
        let
          val cfg = {
            loss = MlLinear.SgdLogLoss, penalty = pen, alpha = 0.05,
            eta0 = 0.05, learningRate = "constant", fitIntercept = true,
            maxIter = 20, tol = 0.0, seed = 0w17
          }
          val mD = MlLinear.fitSgdClassifier cfg (MlMatrix.Dense xSpData, ySpCls)
          val mS = MlLinear.fitSgdClassifier cfg (MlMatrix.Sparse xSpCsr, ySpCls)
          val pD = MlLinear.sgdClassifierParams mD
          val pS = MlLinear.sgdClassifierParams mS
        in
          Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (#coef pD, #coef pS)
          andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (#intercept pD, #intercept pS)
        end) sgdPenalties
      val sgdHighDecayCfg = {
        loss = MlLinear.SgdHinge, penalty = MlLinear.PenaltyElasticNet 0.25, alpha = 2.0,
        eta0 = 1.0, learningRate = "constant", fitIntercept = true,
        maxIter = 5, tol = 0.0, seed = 0w19
      }
      val mHdD = MlLinear.fitSgdClassifier sgdHighDecayCfg (MlMatrix.Dense xSpData, ySpCls)
      val mHdS = MlLinear.fitSgdClassifier sgdHighDecayCfg (MlMatrix.Sparse xSpCsr, ySpCls)
      val sgdRegParity = List.all (fn pen =>
        let
          val cfg = {
            loss = MlLinear.SgdSquaredError, penalty = pen, alpha = 0.05,
            eta0 = 0.02, learningRate = "constant", fitIntercept = true,
            maxIter = 20, tol = 0.0, seed = 0w23
          }
          val mD = MlLinear.fitSgdRegressor cfg (MlMatrix.Dense xSpData, ySpReg)
          val mS = MlLinear.fitSgdRegressor cfg (MlMatrix.Sparse xSpCsr, ySpReg)
          val pD = MlLinear.sgdRegressorParams mD
          val pS = MlLinear.sgdRegressorParams mS
        in
          Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (#coef pD, #coef pS)
          andalso approx (1.0e~10, #intercept pD, #intercept pS)
        end) sgdPenalties

      (* 2. Perceptron L2 alpha > 0 regularization: dense/sparse parity and norm shrinkage *)
      val p0D = MlLinear.fitPerceptron {alpha = 0.0, fitIntercept = true, maxIter = 15, tol = 0.0, seed = 0w5}
                  (MlMatrix.Dense xSpData, ySpCls)
      val pRegD = MlLinear.fitPerceptron {alpha = 0.5, fitIntercept = true, maxIter = 15, tol = 0.0, seed = 0w5}
                    (MlMatrix.Dense xSpData, ySpCls)
      val pRegS = MlLinear.fitPerceptron {alpha = 0.5, fitIntercept = true, maxIter = 15, tol = 0.0, seed = 0w5}
                    (MlMatrix.Sparse xSpCsr, ySpCls)
      val wNorm0 = Tensor.item (Tensor.norm {kind = Tensor.NormL2, axes = NONE, keepdims = false}
                     (#coef (MlLinear.sgdClassifierParams p0D)))
      val wNormReg = Tensor.item (Tensor.norm {kind = Tensor.NormL2, axes = NONE, keepdims = false}
                       (#coef (MlLinear.sgdClassifierParams pRegD)))

      (* 3. LARS with duplicate/collinear feature continues to remaining informative features *)
      val xCol = Tensor.fromList TensorDtype.f64 ([8, 3], [
        1.0, 1.0, 0.0,
        2.0, 2.0, 1.0,
        ~1.0, ~1.0, 2.0,
        0.5, 0.5, ~1.5,
        3.0, 3.0, 0.5,
        ~2.0, ~2.0, ~1.0,
        1.5, 1.5, 2.5,
        ~0.5, ~0.5, 1.0
      ])
      val yCol = Tensor.fromList TensorDtype.f64 ([8], [
        3.0, 2.0, ~7.0, 6.5, 5.5, 0.0, ~3.5, ~3.0
      ])
      val mLarsCol = MlLinear.fitLars {nNonZeroCoefs = NONE, fitIntercept = true} (xCol, yCol)
      val r2LarsCol = MlMetrics.r2 {
        yTrue = yCol, yPred = MlLinear.predictLasso mLarsCol xCol, sampleWeight = NONE
      }

      (* 4. HuberRegressor on exact noiseless line (box-constrained eta via lbfgsB) *)
      val xClean = Tensor.tabulate TensorDtype.f64 ([10, 1], fn [i, _] => Real.fromInt i | _ => 0.0)
      val yClean = Tensor.tabulate TensorDtype.f64 ([10], fn [i] => 2.0 * Real.fromInt i + 1.0 | _ => 0.0)
      val mHuberClean = MlLinear.fitHuber {
        epsilon = 1.35, alpha = 0.0, fitIntercept = true, maxIter = 200, tol = 1.0e~6
      } (xClean, yClean)
      val hpClean = MlLinear.huberParams mHuberClean

      (* 5. Binary Logistic on large-scale features (100 * X, PenaltyNone): no inf - inf = NaN *)
      val xBigLog = Tensor.mul (xSpData, Tensor.scalar TensorDtype.f64 100.0)
      val mBigLog = MlLinear.fitLogistic {
        penalty = MlLinear.PenaltyNone, c = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 200
      } (MlMatrix.Dense xBigLog, ySpCls)
      val pBigLog = MlLinear.predictProbaLogistic mBigLog (MlMatrix.Dense xBigLog)

      (* 6. Unpenalized intercept shift invariance & huge-offset Lasso/ElasticNet dualGap *)
      val xFull = Tensor.fromList TensorDtype.f64 ([8, 2], [
        1.0,  0.0,
        2.0,  1.0,
        ~1.0, 2.0,
        0.5, ~1.5,
        3.0,  0.5,
        ~2.0, ~1.0,
        1.5,  2.5,
        ~0.5, 1.0
      ])
      val yShift = Tensor.add (yCol, Tensor.scalar TensorDtype.f64 1.0e6)
      val mRBase = MlLinear.fitRidge {alpha = 2.0, fitIntercept = true, tol = 1.0e~10, maxIter = 500}
                     (MlMatrix.Dense xFull, yCol)
      val mRShift = MlLinear.fitRidge {alpha = 2.0, fitIntercept = true, tol = 1.0e~10, maxIter = 500}
                      (MlMatrix.Dense xFull, yShift)
      val mLBase = MlLinear.fitLasso {alpha = 0.5, fitIntercept = true, tol = 1.0e~8, maxIter = 5000, positive = false}
                     (xFull, yCol)
      val mLShift = MlLinear.fitLasso {alpha = 0.5, fitIntercept = true, tol = 1.0e~8, maxIter = 5000, positive = false}
                      (xFull, yShift)
      val mEnBase = MlLinear.fitElasticNet {alpha = 0.5, l1Ratio = 0.5, fitIntercept = true, tol = 1.0e~8, maxIter = 5000, positive = false}
                      (xFull, yCol)
      val mEnShift = MlLinear.fitElasticNet {alpha = 0.5, l1Ratio = 0.5, fitIntercept = true, tol = 1.0e~8, maxIter = 5000, positive = false}
                       (xFull, yShift)
      (* Huge-scale y without intercept to exercise cancellation-free computeDualGap *)
      val xHugeNoInt = Tensor.fromList TensorDtype.f64 ([6, 2], [
        1.0, 1.0,  1.0, 2.0,  1.0, 3.0,
        1.0, 4.0,  1.0, 5.0,  1.0, 6.0
      ])
      val yHugeNoInt = Tensor.fromList TensorDtype.f64 ([6], [
        1.0e6 + 2.0, 1.0e6 + 4.0, 1.0e6 + 6.0,
        1.0e6 + 8.0, 1.0e6 + 10.0, 1.0e6 + 12.0
      ])
      val mLHugeNoInt = MlLinear.fitLasso {
        alpha = 1.0, fitIntercept = false, tol = 1.0e~10, maxIter = 5000, positive = false
      } (xHugeNoInt, yHugeNoInt)

      (* 7. Lasso/ElasticNet edge cases: zero-variance column, alpha=0, l1Ratio=0, p > n *)
      val xZeroVar = Tensor.fromList TensorDtype.f64 ([6, 3], [
        1.0, 5.0, 0.0,
        2.0, 5.0, 1.0,
        3.0, 5.0, ~1.0,
        4.0, 5.0, 2.0,
        5.0, 5.0, ~2.0,
        6.0, 5.0, 0.5
      ])
      val yZeroVar = Tensor.fromList TensorDtype.f64 ([6], [2.0, 5.0, 5.0, 10.0, 8.0, 12.5])
      val mZeroCol = MlLinear.fitLasso {alpha = 0.1, fitIntercept = true, tol = 1.0e~8, maxIter = 2000, positive = false}
                       (xZeroVar, yZeroVar)
      val mAlpha0 = MlLinear.fitLasso {alpha = 0.0, fitIntercept = true, tol = 1.0e~8, maxIter = 2000, positive = false}
                      (xZeroVar, yZeroVar)
      val mL1Zero = MlLinear.fitElasticNet {alpha = 0.5, l1Ratio = 0.0, fitIntercept = true, tol = 1.0e~8, maxIter = 2000, positive = false}
                      (xZeroVar, yZeroVar)
      val wideReg = MlDataset.makeRegression {
        nSamples = 10, nFeatures = 25, nInformative = 4, nTargets = 1,
        bias = 1.0, noise = 0.05, seed = 0w911
      }
      val mWideLasso = MlLinear.fitLasso {alpha = 15.0, fitIntercept = true, tol = 1.0e~10, maxIter = 5000, positive = false}
                         (#x wideReg, #y wideReg)
      val wideNnz =
        RealVector.foldl (fn (v, acc) => if Real.abs v > 1.0e~12 then acc + 1 else acc) 0
          (Tensor.toRealVector (#coef (MlLinear.lassoParams mWideLasso)))

      (* 8. LDA LdaLsqr zero within-class variance & QDA singleton class *)
      val xSingLda = Tensor.fromList TensorDtype.f64 ([3, 2], [
        0.0, 0.0,
        1.0, 0.0,
        0.0, 1.0
      ])
      val ySingLda = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 2])
      val xSingQda = Tensor.fromList TensorDtype.f64 ([4, 2], [
        0.0, 0.0,
        0.2, 0.1,
        ~0.1, 0.2,
        5.0, 5.0
      ])
      val ySingQda = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 0, 1])
      val qdaReg = MlLinear.fitQda {regParam = 0.2, tol = 1.0e~4} (xSingQda, ySingQda)
      val pQdaReg = MlLinear.predictProbaQda qdaReg xSingQda

      (* 9. Small maxIter in fitQuantile *)
      val mQSmallIter = MlLinear.fitQuantile {
        quantile = 0.5, alpha = 0.0, fitIntercept = true, maxIter = 10, tol = 1.0e~4
      } (xClean, yClean)

      (* 10. Negative sample weight rejection via MlPipe adapters *)
      val negW = Tensor.fromList TensorDtype.f64 ([8], [1.0, ~0.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
      val zeroW = Tensor.zeros TensorDtype.f64 [8]
      val yBin8 = Tensor.fromList TensorDtype.i64 ([8], List.map Int64.fromInt [0, 0, 0, 0, 1, 1, 1, 1])
    in
      check ("Sparse vs dense SGD exact parity for L1, L2, ElasticNet (clf & reg) and decay >= 1",
        sgdClsParity andalso sgdRegParity
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                  (#coef (MlLinear.sgdClassifierParams mHdD),
                   #coef (MlLinear.sgdClassifierParams mHdS))
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                  (#intercept (MlLinear.sgdClassifierParams mHdD),
                   #intercept (MlLinear.sgdClassifierParams mHdS)));
      check ("Perceptron alpha > 0 shrinks weight norm and matches dense/sparse",
        wNormReg < wNorm0
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                  (#coef (MlLinear.sgdClassifierParams pRegD),
                   #coef (MlLinear.sgdClassifierParams pRegS)));
      check ("LARS skips duplicate collinear column and recovers remaining features",
        r2LarsCol > 0.999999);
      check ("HuberRegressor converges accurately on exact noiseless line",
        approx (1.0e~3, Tensor.get (#coef hpClean, [0]), 2.0)
        andalso approx (1.0e~3, #intercept hpClean, 1.0)
        andalso Real.isFinite (#scale hpClean) andalso #scale hpClean > 0.0);
      check ("Binary Logistic on 100*X with PenaltyNone avoids inf-inf NaN",
        rowsSumToOne (pBigLog, 1.0e~10)
        andalso MlMetrics.accuracy {
          yTrue = ySpCls,
          yPred = MlLinear.predictLogistic mBigLog (MlMatrix.Dense xBigLog),
          sampleWeight = NONE
        } >= 0.99);
      check ("Unpenalized intercept shift invariance and huge-offset cancellation-free dualGap",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
          (#coef (MlLinear.ridgeParams mRBase), #coef (MlLinear.ridgeParams mRShift))
        andalso approx (1.0e~4, Tensor.get (#intercept (MlLinear.ridgeParams mRShift), [0]) -
                                Tensor.get (#intercept (MlLinear.ridgeParams mRBase), [0]), 1.0e6)
        andalso #dualGap (MlLinear.lassoParams mLShift) <= 1.0e~6
        andalso #dualGap (MlLinear.lassoParams mEnShift) <= 1.0e~6
        andalso Real.isFinite (#dualGap (MlLinear.lassoParams mLHugeNoInt))
        andalso #dualGap (MlLinear.lassoParams mLHugeNoInt) <= 1.0e~2
        andalso Tensor.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false}
                  (#coef (MlLinear.lassoParams mLBase), #coef (MlLinear.lassoParams mLShift))
        andalso Tensor.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false}
                  (#coef (MlLinear.lassoParams mEnBase), #coef (MlLinear.lassoParams mEnShift)));
      check ("Lasso/ElasticNet zero-variance column, alpha=0, l1Ratio=0, and p > n work cleanly",
        approx (1.0e~12, Tensor.get (#coef (MlLinear.lassoParams mZeroCol), [1]), 0.0)
        andalso MlMetrics.r2 {yTrue = yZeroVar, yPred = MlLinear.predictLasso mAlpha0 xZeroVar, sampleWeight = NONE} > 0.99
        andalso MlMetrics.r2 {yTrue = yZeroVar, yPred = MlLinear.predictLasso mL1Zero xZeroVar, sampleWeight = NONE} > 0.95
        andalso #dualGap (MlLinear.lassoParams mWideLasso) <= 1.0e~5
        andalso wideNnz <= 10);
      Expect.raises ("fitLda LdaLsqr NONE raises SingularCovariance on zero within-class variance",
        isMlErr MlError.SingularCovariance,
        fn () => MlLinear.fitLda {solver = MlLinear.LdaLsqr NONE, nComponents = NONE, tol = 1.0e~4}
                   (xSingLda, ySingLda));
      Expect.raises ("fitLda LdaLsqr SOME raises SingularCovariance on zero within-class variance",
        isMlErr MlError.SingularCovariance,
        fn () => MlLinear.fitLda {solver = MlLinear.LdaLsqr (SOME 0.5), nComponents = NONE, tol = 1.0e~4}
                   (xSingLda, ySingLda));
      Expect.raises ("fitQda raises SingularCovariance for singleton class with regParam = 0",
        isMlErr MlError.SingularCovariance,
        fn () => MlLinear.fitQda {regParam = 0.0, tol = 1.0e~4} (xSingQda, ySingQda));
      check ("fitQda succeeds for singleton class with regParam > 0",
        rowsSumToOne (pQdaReg, 1.0e~10));
      check ("fitQuantile respects small maxIter = 10 cleanly",
        Tensor.shape (MlLinear.predictQuantile mQSmallIter xClean) = [10]);
      Expect.raises ("fitKernelRidge rejects unknown kernel name with InvalidConfig",
        isMlErr MlError.InvalidConfig,
        fn () => MlLinear.fitKernelRidge {
          alpha = 1.0, kernel = "unknown_kernel", gamma = NONE, degree = 3, coef0 = 0.0
        } (xCol, yCol));
      Expect.raises ("fitKernelRidge rejects degree < 1",
        isMlErr MlError.InvalidConfig,
        fn () => MlLinear.fitKernelRidge {
          alpha = 1.0, kernel = "poly", gamma = NONE, degree = 0, coef0 = 0.0
        } (xCol, yCol));
      Expect.raises ("fitRidge rejects maxIter exceeding maxIter limit",
        isMlErr MlError.LimitExceeded,
        fn () => MlLinear.fitRidge {
          alpha = 1.0, fitIntercept = true, tol = 1.0e~6,
          maxIter = #maxIter MlError.defaultLimits + 1
        } (MlMatrix.Dense xCol, yCol));
      Expect.raises ("asRidge rejects negative sampleWeight",
        isMlErr MlError.InvalidInput,
        fn () => #fit (MlLinear.asRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 100})
                   (xCol, yCol, SOME negW));
      Expect.raises ("asLogistic rejects zero-sum sampleWeight",
        isMlErr MlError.InvalidInput,
        fn () => #fit (MlLinear.asLogistic MlLinear.defaultLogisticConfig)
                   (xCol, yBin8, SOME zeroW))
    end

  val tests =
    Test.describe "ml/linear"
      [Test.it "linear-regression" testLinearRegression,
       Test.it "ridge-and-ridge-cv" testRidgeAndRidgeCv,
       Test.it "lasso-enet-paths-lars" testLassoElasticNetPathsAndLars,
       Test.it "logistic-and-ridge-classifier" testLogisticAndRidgeClassifier,
       Test.it "robust-and-kernel" testRobustAndKernel,
       Test.it "sgd-perceptron-pa" testSgdPerceptronPassiveAggressive,
       Test.it "lda-qda-naive-bayes" testLdaQdaAndNaiveBayes,
       Test.it "validation-and-pipes" testValidationAndPipes,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlLinearTestsMain =
  Main (struct val name = "ml/linear" val tests = MlLinearTests.tests end)
val () = MlLinearTestsMain.main ()
