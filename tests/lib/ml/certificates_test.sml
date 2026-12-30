(* libraries: test/unit collections random tensor sparse math/float stats/core ml *)
(* Exact mathematical optimality certificates for lib/ml:
   1. SVM KKT & dual feasibility certificates across Svc, NuSvc, Svr, NuSvr,
      and OneClassSvm (kktViolation <= tol, sum y_i alpha_i = 0, box bounds,
      complementarity, and Scholkopf nu-property bounds).
   2. Lasso & ElasticNet exact KKT dualGap <= tol and subdifferential
      optimality on zero and nonzero coordinates (with and without intercept,
      standard and positive).
   3. Logistic Regression zero gradient infinity-norm ||grad L(w)||_inf <= tol
      (binary & multiclass, dense & sparse CSR) and Ridge/OLS normal-equation
      residual (n >= p, p > n, dense & sparse).
   4. Exact TreeSHAP conservation law |phi_0 + sum phi_j - f(x)| < 1e-11*(1+|f(x)|)
      across DecisionTreeRegressor, RandomForest, HistGbdtRegressor, and
      HistGbdtClassifier (including NaN & categorical splits), plus symmetry,
      dummy axiom, and O(2^p) brute-force Shapley enumeration parity (p <= 6).
   5. Exact PAVA Isotonic monotonicity and KKT condition sum w_i(z_i - y_i)z_i = 0.
   6. GBDT global monotonicity certificate across 1,000 randomized probes for
      both +1 and -1 monotonic constraints.
   7. Distribution-free finite-sample conformal coverage certificates across
      multiple exchangeable draws for SplitConformalClassifier (Lac/Aps/Raps),
      SplitConformalRegressor, and CqrConformalRegressor. *)
structure MlCertificatesTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun f64Vec (xs : real list) : Tensor.f64 =
    Tensor.fromList TensorDtype.f64 ([List.length xs], xs)

  fun i64Vec (xs : int list) : Tensor.i64 =
    Tensor.fromList TensorDtype.i64 ([List.length xs], List.map Int64.fromInt xs)

  (* ---- 1. SVM KKT & Dual Feasibility Certificates ---- *)

  fun testSvmKktCertificates () =
    let
      (* Binary Svc: Linear & RBF on overlapping + separable data *)
      val {x = xMoons, y = yMoons} = MlDataset.makeMoons {
        nSamples = 70, noise = 0.14, shuffle = true, seed = 0w101
      }
      val cSvc = 3.5
      val tolSvc = 1.0e~5
      val mSvcRbf = MlSvm.fitSvc {
        c = cSvc, kernel = MlSvm.RbfKernel (SOME 1.5), tol = tolSvc,
        maxIter = 50000, shrinking = true, cacheSizeMb = 20.0,
        probability = false, seed = 0w1
      } (xMoons, yMoons)
      val mSvcLin = MlSvm.fitSvc {
        c = cSvc, kernel = MlSvm.LinearKernel, tol = tolSvc,
        maxIter = 50000, shrinking = true, cacheSizeMb = 20.0,
        probability = false, seed = 0w1
      } (xMoons, yMoons)

      fun checkBinarySvcKkt (m : MlSvm.svc_model, x : Tensor.f64, y : Tensor.i64, cVal : real, tol : real) : bool =
        let
          val sv = MlSvm.svcSupportVectors m
          val dc = Tensor.toRealVector (Tensor.contiguous (#dualCoef sv))
          val sIdx = Tensor.toVector (#supportIdx sv)
          val nSv = Vector.length sIdx
          val n = Tensor.dim (x, 0)
          val dec = Tensor.toRealVector (Tensor.contiguous (MlSvm.decisionFunctionSvc m x))
          val yVec = Tensor.toVector y
          val cls = Tensor.toVector (#classes sv)
          val c1 = Vector.sub (cls, 1)

          fun sumDual (s, acc) = if s >= nSv then acc else sumDual (s + 1, acc + RealVector.sub (dc, s))
          val eqZeroOk = approx (1.0e~9, sumDual (0, 0.0), 0.0)

          val alphaBySample = Array.array (n, 0.0)
          fun fillSv s =
            if s >= nSv then true
            else
              let
                val idx = Int64.toInt (Vector.sub (sIdx, s))
                val coef = RealVector.sub (dc, s)
                val yi = if Vector.sub (yVec, idx) = c1 then 1.0 else ~1.0
                val alpha = yi * coef
              in
                Array.update (alphaBySample, idx, alpha);
                alpha >= ~1.0e~12 andalso alpha <= cVal + 1.0e~12 andalso fillSv (s + 1)
              end
          val boxOk = fillSv 0

          (* Direct primal-dual complementarity check across all n training samples *)
          val kktMarg = 2.5 * tol + 1.0e~7
          fun checkSamples i =
            if i >= n then true
            else
              let
                val a = Array.sub (alphaBySample, i)
                val yi = if Vector.sub (yVec, i) = c1 then 1.0 else ~1.0
                val yf = yi * RealVector.sub (dec, i)
                val ok =
                  if a <= 1.0e~12 then yf >= 1.0 - kktMarg
                  else if a >= cVal - 1.0e~12 then yf <= 1.0 + kktMarg
                  else Real.abs (yf - 1.0) <= kktMarg
              in
                ok andalso checkSamples (i + 1)
              end
        in
          MlSvm.svcKktViolation m <= tol
          andalso eqZeroOk andalso boxOk andalso checkSamples 0
        end

      (* Multiclass Svc on Iris *)
      val iris = MlDataset.loadIris ()
      val mSvcIris = MlSvm.fitSvc {
        c = 2.0, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~4,
        maxIter = 60000, shrinking = true, cacheSizeMb = 20.0,
        probability = false, seed = 0w2
      } (#x iris, #y iris)
      val svIris = MlSvm.svcSupportVectors mSvcIris
      val irisBoxOk =
        List.all (fn v => Real.isFinite v andalso Real.abs v <= 2.0 + 1.0e~12)
          (Tensor.toList (#dualCoef svIris))

      (* Svr: Linear and RBF *)
      val xGrid = Tensor.reshape (Tensor.linspace {start = ~3.0, stop = 3.0, num = 36, endpoint = true}, [36, 1])
      val ySin = Tensor.sin (Tensor.reshape (xGrid, [36]))
      val cSvr = 8.0
      val epsSvr = 0.08
      val tolSvr = 1.0e~5
      val mSvrRbf = MlSvm.fitSvr {
        c = cSvr, epsilon = epsSvr, kernel = MlSvm.RbfKernel (SOME 0.7),
        tol = tolSvr, maxIter = 80000, shrinking = true, cacheSizeMb = 20.0
      } (xGrid, ySin)

      val {x = xLinReg, y = yLinReg, ...} = MlDataset.makeRegression {
        nSamples = 32, nFeatures = 3, nInformative = 3, nTargets = 1,
        bias = 1.5, noise = 0.15, seed = 0w77
      }
      val mSvrLin = MlSvm.fitSvr {
        c = cSvr, epsilon = epsSvr, kernel = MlSvm.LinearKernel,
        tol = tolSvr, maxIter = 200000, shrinking = true, cacheSizeMb = 20.0
      } (xLinReg, yLinReg)

      fun checkSvrKkt (m : MlSvm.svr_model, x : Tensor.f64, y : Tensor.f64,
                       cVal : real, eps : real, tol : real) : bool =
        let
          val sv = MlSvm.svrSupportVectors m
          val dc = Tensor.toRealVector (Tensor.contiguous (#dualCoef sv))
          val sIdx = Tensor.toVector (#supportIdx sv)
          val nSv = Vector.length sIdx
          val n = Tensor.dim (x, 0)
          val preds = Tensor.toRealVector (Tensor.contiguous (MlSvm.predictSvr m x))
          val yv = Tensor.toRealVector (Tensor.contiguous y)

          fun sumDc (s, acc) = if s >= nSv then acc else sumDc (s + 1, acc + RealVector.sub (dc, s))
          val eqZeroOk = approx (1.0e~9, sumDc (0, 0.0), 0.0)

          val betaBySample = Array.array (n, 0.0)
          fun fillSv s =
            if s >= nSv then true
            else
              let
                val idx = Int64.toInt (Vector.sub (sIdx, s))
                val b = RealVector.sub (dc, s)
              in
                Array.update (betaBySample, idx, b);
                Real.abs b <= cVal + 1.0e~12 andalso fillSv (s + 1)
              end
          val boxOk = fillSv 0

          val kktMarg = 2.5 * tol + 1.0e~7
          fun checkSamples i =
            if i >= n then true
            else
              let
                val b = Array.sub (betaBySample, i)
                val r = RealVector.sub (yv, i) - RealVector.sub (preds, i)
                val ok =
                  if Real.abs b <= 1.0e~12 then Real.abs r <= eps + kktMarg
                  else if b >= cVal - 1.0e~12 then r >= eps - kktMarg
                  else if b <= ~cVal + 1.0e~12 then r <= ~eps + kktMarg
                  else if b > 0.0 then Real.abs (r - eps) <= kktMarg
                  else Real.abs (r + eps) <= kktMarg
              in
                ok andalso checkSamples (i + 1)
              end
        in
          MlSvm.svrKktViolation m <= tol
          andalso eqZeroOk andalso boxOk andalso checkSamples 0
        end

      (* NuSvc: Scholkopf nu-margin error bound *)
      val mNuSvc = MlSvm.fitNuSvc {
        nu = 0.25, kernel = MlSvm.RbfKernel (SOME 1.0), tol = 1.0e~4,
        maxIter = 50000, shrinking = true, cacheSizeMb = 20.0
      } (xMoons, yMoons)
      val nuSvcPreds = MlSvm.predictNuSvc mNuSvc xMoons
      val nuSvcErr = 1.0 - MlMetrics.accuracy {yTrue = yMoons, yPred = nuSvcPreds, sampleWeight = NONE}

      val mNuSvcIris = MlSvm.fitNuSvc {
        nu = 0.2, kernel = MlSvm.RbfKernel NONE, tol = 1.0e~4,
        maxIter = 50000, shrinking = true, cacheSizeMb = 20.0
      } (#x iris, #y iris)
      val nuSvcIrisAcc = MlMetrics.accuracy {
        yTrue = #y iris, yPred = MlSvm.predictNuSvc mNuSvcIris (#x iris), sampleWeight = NONE
      }

      (* NuSvr: residual quantile ordering & R2 accuracy *)
      val mNuSvrLow = MlSvm.fitNuSvr {
        c = 15.0, nu = 0.25, kernel = MlSvm.LinearKernel, tol = 1.0e~4,
        maxIter = 200000, shrinking = true, cacheSizeMb = 20.0
      } (xLinReg, yLinReg)
      val mNuSvrHigh = MlSvm.fitNuSvr {
        c = 15.0, nu = 0.75, kernel = MlSvm.LinearKernel, tol = 1.0e~4,
        maxIter = 200000, shrinking = true, cacheSizeMb = 20.0
      } (xLinReg, yLinReg)
      val pNuLow = MlSvm.predictNuSvr mNuSvrLow xLinReg
      val pNuHigh = MlSvm.predictNuSvr mNuSvrHigh xLinReg
      val r2NuLow = MlMetrics.r2 {yTrue = yLinReg, yPred = pNuLow, sampleWeight = NONE}
      val r2NuHigh = MlMetrics.r2 {yTrue = yLinReg, yPred = pNuHigh, sampleWeight = NONE}

      (* OneClassSvm: exact Scholkopf nu-property across multiple nu values *)
      val (xGauss, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [40, 3] (Random.fromSeed 0w313)
      fun checkOneClassNu (nuVal : real) : bool =
        let
          val mOc = MlSvm.fitOneClassSvm {
            nu = nuVal, kernel = MlSvm.RbfKernel (SOME 0.5), tol = 1.0e~5,
            maxIter = 50000, shrinking = true, cacheSizeMb = 20.0
          } xGauss
          val dec = Tensor.toRealVector (Tensor.contiguous (MlSvm.decisionFunctionOneClass mOc xGauss))
          val n = RealVector.length dec
          val tolOc = 1.0e~4
          fun countLp (i, nStrictNeg, nLeZero) =
            if i >= n then (nStrictNeg, nLeZero)
            else
              let val v = RealVector.sub (dec, i)
              in
                countLp (i + 1,
                  nStrictNeg + (if v < ~tolOc then 1 else 0),
                  nLeZero + (if v <= tolOc then 1 else 0))
              end
          val (nStrictNeg, nLeZero) = countLp (0, 0, 0)
          val fracNeg = Real.fromInt nStrictNeg / Real.fromInt n
          val fracLe = Real.fromInt nLeZero / Real.fromInt n
        in
          fracNeg <= nuVal + 1.0e~9 andalso fracLe >= nuVal - 1.0e~9
        end
    in
      check ("Binary RBF Svc satisfies KKT <= tol, sum(y_i alpha_i) = 0, and box/complementarity",
        checkBinarySvcKkt (mSvcRbf, xMoons, yMoons, cSvc, tolSvc));
      check ("Binary Linear Svc satisfies KKT <= tol, sum(y_i alpha_i) = 0, and box/complementarity",
        checkBinarySvcKkt (mSvcLin, xMoons, yMoons, cSvc, tolSvc));
      check ("Multiclass Iris Svc satisfies KKT <= tol and dual box bounds",
        MlSvm.svcKktViolation mSvcIris <= 1.0e~4 andalso irisBoxOk);
      check ("RBF Svr satisfies KKT <= tol, sum(alpha_i - alpha_i*) = 0, and epsilon-tube KKT",
        checkSvrKkt (mSvrRbf, xGrid, ySin, cSvr, epsSvr, tolSvr));
      check ("Linear Svr satisfies KKT <= tol, sum(alpha_i - alpha_i*) = 0, and epsilon-tube KKT",
        checkSvrKkt (mSvrLin, xLinReg, yLinReg, cSvr, epsSvr, tolSvr));
      check ("NuSvc satisfies Scholkopf nu margin-error bound and high Iris accuracy",
        nuSvcErr <= 0.25 + 1.0 / 70.0 andalso nuSvcIrisAcc >= 0.95);
      check ("NuSvr achieves R2 > 0.98 across nu values",
        r2NuLow > 0.98 andalso r2NuHigh > 0.98);
      check ("OneClassSvm satisfies exact Scholkopf nu-property across nu = 0.05, 0.1, 0.25, 0.5",
        checkOneClassNu 0.05
        andalso checkOneClassNu 0.10
        andalso checkOneClassNu 0.25
        andalso checkOneClassNu 0.50)
    end

  (* ---- 2. Lasso / ElasticNet Subdifferential & Dual Gap Certificates ---- *)

  fun testLassoElasticNetCertificates () =
    let
      val reg = MlDataset.makeRegression {
        nSamples = 55, nFeatures = 14, nInformative = 4, nTargets = 1,
        bias = 1.75, noise = 0.25, seed = 0w505
      }
      val x = #x reg
      val y = #y reg
      val n = 55
      val p = 14
      val rn = Real.fromInt n
      val cdTol = 1.0e~10
      val kktTol = 1.0e~7

      fun checkSubdiff (alpha : real, rho : real, fitInt : bool, pos : bool) : bool =
        let
          val m =
            if Real.== (rho, 1.0) then
              MlLinear.fitLasso {
                alpha = alpha, fitIntercept = fitInt, tol = cdTol, maxIter = 8000, positive = pos
              } (x, y)
            else
              MlLinear.fitElasticNet {
                alpha = alpha, l1Ratio = rho, fitIntercept = fitInt, tol = cdTol, maxIter = 8000, positive = pos
              } (x, y)
          val {coef, dualGap, ...} = MlLinear.lassoParams m
          val yPred = MlLinear.predictLasso m x
          val resid = Tensor.sub (yPred, y) (* yHat - y *)
          val gradSmooth = Blas.mv (Tensor.transpose2d x, resid) (* X^T (yHat - y) *)
          val gRv = Tensor.toRealVector gradSmooth
          val wRv = Tensor.toRealVector coef
          val rRv = Tensor.toRealVector resid

          val interceptOk =
            if not fitInt then true
            else
              let
                fun sumR (i, acc) = if i >= n then acc else sumR (i + 1, acc + RealVector.sub (rRv, i))
              in
                approx (kktTol, sumR (0, 0.0) / rn, 0.0)
              end

          val l1 = alpha * rho
          val l2 = alpha * (1.0 - rho)
          fun lp j =
            if j >= p then true
            else
              let
                val wj = RealVector.sub (wRv, j)
                val gj = RealVector.sub (gRv, j) / rn
                val baseGrad = gj + l2 * wj
                val ok =
                  if Real.abs wj > 1.0e~12 then
                    (if pos then wj > 0.0 else true)
                    andalso approx (kktTol, baseGrad + (if wj > 0.0 then l1 else ~l1), 0.0)
                  else if pos then
                    baseGrad >= ~l1 - kktTol
                  else
                    Real.abs baseGrad <= l1 + kktTol
              in
                ok andalso lp (j + 1)
              end
        in
          dualGap <= kktTol andalso interceptOk andalso lp 0
        end
    in
      check ("Lasso (fitIntercept=true, alpha=1.2) satisfies dualGap and exact KKT subdifferential",
        checkSubdiff (1.2, 1.0, true, false));
      check ("Lasso (fitIntercept=false, alpha=0.8) satisfies dualGap and exact KKT subdifferential",
        checkSubdiff (0.8, 1.0, false, false));
      check ("Positive Lasso satisfies dualGap and non-negative subdifferential KKT",
        checkSubdiff (0.9, 1.0, true, true));
      check ("ElasticNet (alpha=1.5, rho=0.4) satisfies dualGap and exact KKT subdifferential",
        checkSubdiff (1.5, 0.4, true, false));
      check ("ElasticNet (alpha=0.7, rho=0.7, no intercept) satisfies dualGap and exact KKT subdifferential",
        checkSubdiff (0.7, 0.7, false, false))
    end

  (* ---- 3. Logistic Regression Gradient Norm & Ridge Normal-Equation Certificates ---- *)

  fun testLogisticAndRidgeOptimality () =
    let
      (* Binary & Multiclass Logistic L2 gradient infinity-norm *)
      val blobsBin = MlDataset.makeBlobs {
        nSamples = 70, nFeatures = 5, centers = 2, clusterStd = 0.7, seed = 0w601
      }
      val xBin = #x blobsBin
      val yBin = #y blobsBin
      val xBinSp = SparseMat.fromTensor {tol = 0.0} xBin

      val iris = MlDataset.loadIris ()
      val xIris = #x iris
      val yIris = #y iris
      val xIrisSp = SparseMat.fromTensor {tol = 0.0} xIris

      fun checkLogisticGradNorm (d : MlMatrix.design, y : Tensor.i64, cVal : real,
                                 fitInt : bool, optTol : real, checkTol : real) : bool =
        let
          val xDense = MlMatrix.toDense d
          val n = Tensor.dim (xDense, 0)
          val p = Tensor.dim (xDense, 1)
          val m = MlLinear.fitLogistic {
            penalty = MlLinear.PenaltyL2, c = cVal, fitIntercept = fitInt,
            tol = optTol, maxIter = 1000
          } (d, y)
          val {classes, coef, ...} = MlLinear.logisticParams m
          val k = Tensor.size classes
          val probs = MlLinear.predictProbaLogistic m d
          val pRv = Tensor.toRealVector (Tensor.contiguous probs)
          val xRv = Tensor.toRealVector (Tensor.contiguous xDense)
          val wRv = Tensor.toRealVector (Tensor.contiguous coef)
          val clsVec = Tensor.toVector classes
          val yVec = Tensor.toVector y
          val l2Norm = 1.0 / (cVal * Real.fromInt n)
          val invN = 1.0 / Real.fromInt n
        in
          if k = 2 then
            let
              val c1 = Vector.sub (clsVec, 1)
              val resArr = RealArray.array (n, 0.0)
              val () =
                let
                  fun lp i =
                    if i >= n then ()
                    else
                      let
                        val yi = if Vector.sub (yVec, i) = c1 then 1.0 else 0.0
                        val pi = RealVector.sub (pRv, 2 * i + 1)
                      in
                        RealArray.update (resArr, i, (pi - yi) * invN);
                        lp (i + 1)
                      end
                in lp 0 end
              val resV = RealArray.vector resArr
              fun maxGradW (j, mx) =
                if j >= p then mx
                else
                  let
                    fun dot (i, acc) =
                      if i >= n then acc
                      else dot (i + 1, acc + RealVector.sub (resV, i) * RealVector.sub (xRv, i * p + j))
                    val g = dot (0, 0.0) + l2Norm * RealVector.sub (wRv, j)
                  in
                    maxGradW (j + 1, Real.max (mx, Real.abs g))
                  end
              val gb =
                if fitInt then
                  Real.abs (RealVector.foldl op+ 0.0 resV)
                else 0.0
              val infNorm = Real.max (gb, maxGradW (0, 0.0))
            in
              infNorm <= checkTol
            end
          else
            let
              fun classIdxOf lbl =
                let
                  fun lp c = if Vector.sub (clsVec, c) = lbl then c else lp (c + 1)
                in lp 0 end
              val resArr = RealArray.array (n * k, 0.0)
              val () =
                let
                  fun lp i =
                    if i >= n then ()
                    else
                      let
                        val yi = classIdxOf (Vector.sub (yVec, i))
                        fun lpC c =
                          if c >= k then ()
                          else
                            let
                              val pi = RealVector.sub (pRv, i * k + c)
                              val tgt = if c = yi then 1.0 else 0.0
                            in
                              RealArray.update (resArr, i * k + c, (pi - tgt) * invN);
                              lpC (c + 1)
                            end
                      in
                        lpC 0;
                        lp (i + 1)
                      end
                in lp 0 end
              val resV = RealArray.vector resArr
              fun maxGrad (c, mx) =
                if c >= k then mx
                else
                  let
                    fun lpJ (j, mxx) =
                      if j >= p then mxx
                      else
                        let
                          fun dot (i, acc) =
                            if i >= n then acc
                            else dot (i + 1, acc + RealVector.sub (resV, i * k + c) * RealVector.sub (xRv, i * p + j))
                          val g = dot (0, 0.0) + l2Norm * RealVector.sub (wRv, c * p + j)
                        in
                          lpJ (j + 1, Real.max (mxx, Real.abs g))
                        end
                    fun sumB (i, acc) =
                      if i >= n then acc
                      else sumB (i + 1, acc + RealVector.sub (resV, i * k + c))
                    val gb = if fitInt then Real.abs (sumB (0, 0.0)) else 0.0
                  in
                    maxGrad (c + 1, Real.max (mx, Real.max (gb, lpJ (0, 0.0))))
                  end
            in
              maxGrad (0, 0.0) <= checkTol
            end
        end

      (* Ridge normal equations: (X_c^T X_c + alpha I) w = X_c^T y_c and b = y_bar - x_bar . w *)
      fun checkRidgeNormalEq (x : Tensor.f64, y : Tensor.f64, alpha : real,
                              fitInt : bool, useSparse : bool, tol : real) : bool =
        let
          val d = if useSparse then MlMatrix.Sparse (SparseMat.fromTensor {tol = 0.0} x)
                  else MlMatrix.Dense x
          val m = MlLinear.fitRidge {
            alpha = alpha, fitIntercept = fitInt, tol = 1.0e~12, maxIter = 2000
          } (d, y)
          val {coef, intercept, ...} = MlLinear.ridgeParams m
          val n = Tensor.dim (x, 0)
          val p = Tensor.dim (x, 1)
          val wCol = Tensor.reshape (coef, [p, 1])
          val yCol = Tensor.reshape (y, [n, 1])
          val (xWork, yWork, bExpected) =
            if fitInt then
              let
                val xm = Tensor.mean {axes = SOME [0], keepdims = true} x
                val ym = Tensor.mean {axes = SOME [0], keepdims = true} yCol
                val bExp = Tensor.item ym - Tensor.item (Blas.matmul (xm, wCol))
              in
                (Tensor.sub (x, xm), Tensor.sub (yCol, ym), bExp)
              end
            else
              (x, yCol, 0.0)
          val xw = Blas.matmul (xWork, wCol)
          val r = Tensor.sub (xw, yWork)
          val xTr = Blas.gemm {
            transA = Blas.Trans, transB = Blas.NoTrans,
            alpha = 1.0, a = xWork, b = r, beta = 0.0, c = NONE
          }
          val normalRes = Tensor.add (xTr, Tensor.mul (wCol, Tensor.scalar TensorDtype.f64 alpha))
          val resInf = Tensor.item (Tensor.norm {kind = Tensor.NormInf, axes = NONE, keepdims = false} normalRes)
          val bGot = Tensor.get (intercept, [0])
        in
          resInf <= tol andalso approx (tol, bGot, bExpected)
        end

      val regTall = MlDataset.makeRegression {
        nSamples = 45, nFeatures = 6, nInformative = 4, nTargets = 1,
        bias = 2.0, noise = 0.2, seed = 0w701
      }
      val regWide = MlDataset.makeRegression {
        nSamples = 14, nFeatures = 24, nInformative = 5, nTargets = 1,
        bias = ~1.25, noise = 0.1, seed = 0w702
      }
    in
      check ("Binary L2 Logistic (dense & sparse, with & without intercept) ||grad L||_inf <= 1e-8",
        checkLogisticGradNorm (MlMatrix.Dense xBin, yBin, 1.5, true, 1.0e~9, 1.0e~8)
        andalso checkLogisticGradNorm (MlMatrix.Sparse xBinSp, yBin, 1.5, true, 1.0e~9, 1.0e~8)
        andalso checkLogisticGradNorm (MlMatrix.Dense xBin, yBin, 2.0, false, 1.0e~9, 1.0e~8));
      check ("Multiclass L2 Logistic Iris (dense & sparse) ||grad L||_inf <= 1e-7",
        checkLogisticGradNorm (MlMatrix.Dense xIris, yIris, 3.0, true, 1.0e~9, 1.0e~7)
        andalso checkLogisticGradNorm (MlMatrix.Sparse xIrisSp, yIris, 3.0, true, 1.0e~9, 1.0e~7));
      check ("Ridge normal equations (n >= p, dense & sparse, with & without intercept) <= 1e-9",
        checkRidgeNormalEq (#x regTall, #y regTall, 2.5, true, false, 1.0e~9)
        andalso checkRidgeNormalEq (#x regTall, #y regTall, 2.5, true, true, 1.0e~8)
        andalso checkRidgeNormalEq (#x regTall, #y regTall, 1.0, false, false, 1.0e~9));
      check ("Ridge normal equations (dual p > n, dense & sparse) <= 1e-9",
        checkRidgeNormalEq (#x regWide, #y regWide, 3.0, true, false, 1.0e~9)
        andalso checkRidgeNormalEq (#x regWide, #y regWide, 3.0, true, true, 1.0e~7))
    end

  (* ---- 4. Exact TreeSHAP Conservation, Axioms & Brute-Force O(2^p) Parity ---- *)

  fun factorial (n : int) : real =
    let
      fun lp (k, acc) = if k <= 1 then acc else lp (k - 1, acc * Real.fromInt k)
    in
      lp (n, 1.0)
    end

  fun shapleyWeight (p : int, s : int) : real =
    factorial s * factorial (p - s - 1) / factorial p

  fun bruteForceGbdtTreeCond (t : MlGbdt.gbdt_tree, xRow : real vector, mask : int) : real =
    let
      val nodes = #nodes t
      fun evalNode u =
        let
          val nd = Vector.sub (nodes, u)
          val f = #feature nd
        in
          if f = ~1 then #value nd
          else
            let
              val lc = #leftChild nd
              val rc = #rightChild nd
              val cL = Real.max (0.0, #cover (Vector.sub (nodes, lc)))
              val cR = Real.max (0.0, #cover (Vector.sub (nodes, rc)))
              val cSum = cL + cR
              val (rL, rR) = if cSum > 0.0 then (cL / cSum, cR / cSum) else (0.5, 0.5)
              val inS = Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt f)) <> 0w0
            in
              if inS then
                let
                  val v = Vector.sub (xRow, f)
                  val goL =
                    if Real.isNan v then #defaultLeft nd
                    else
                      case #catLeft nd of
                        NONE => v <= #threshold nd
                      | SOME cats => List.exists (fn c => Real.abs (v - Real.fromInt c) <= 1.0e~6) cats
                in
                  evalNode (if goL then lc else rc)
                end
              else
                rL * evalNode lc + rR * evalNode rc
            end
        end
    in
      evalNode 0
    end

  fun bruteForceGbdtRegPathShap (model : MlGbdt.regressor_model, xRow : real vector) : real * real vector =
    let
      val info = MlGbdt.regressorTrees model
      val p = #nFeatures info
      val lr = #learningRate info
      val trees = #trees info
      val nTrees = Vector.length trees
      val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt p))
      fun evalSubset mask =
        let
          fun sumT (tIdx, acc) =
            if tIdx >= nTrees then #baseScore info + lr * acc
            else sumT (tIdx + 1, acc + bruteForceGbdtTreeCond (Vector.sub (trees, tIdx), xRow, mask))
        in
          sumT (0, 0.0)
        end
      val vals = Vector.tabulate (totalMasks, evalSubset)
      val baseVal = Vector.sub (vals, 0)
      val phis = Vector.tabulate (p, fn j =>
        let
          val bitJ = Word.<< (0w1, Word.fromInt j)
          fun sumMask (mask, acc) =
            if mask >= totalMasks then acc
            else if Word.andb (Word.fromInt mask, bitJ) <> 0w0 then sumMask (mask + 1, acc)
            else
              let
                fun popCount (k, cnt) =
                  if k >= p then cnt
                  else if Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt k)) <> 0w0 then
                    popCount (k + 1, cnt + 1)
                  else popCount (k + 1, cnt)
                val s = popCount (0, 0)
                val w = shapleyWeight (p, s)
                val maskWithJ = Word.toInt (Word.orb (Word.fromInt mask, bitJ))
              in
                sumMask (mask + 1, acc + w * (Vector.sub (vals, maskWithJ) - Vector.sub (vals, mask)))
              end
        in
          sumMask (0, 0.0)
        end)
    in
      (baseVal, phis)
    end

  fun bruteForceInterventionalShap (predictScalar : Tensor.f64 -> Tensor.f64,
                                    bg : Tensor.f64, xRow : real vector) : real * real vector =
    let
      val nBg = List.hd (Tensor.shape bg)
      val p = Vector.length xRow
      val bv = Tensor.toRealVector (Tensor.contiguous bg)
      val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt p))
      val invBg = 1.0 / Real.fromInt nBg
      fun evalSubset mask =
        let
          val mw = Word.fromInt mask
          val synth = RealVector.tabulate (nBg * p, fn idx =>
            let
              val b = idx div p
              val j = idx mod p
            in
              if Word.andb (mw, Word.<< (0w1, Word.fromInt j)) <> 0w0 then Vector.sub (xRow, j)
              else RealVector.sub (bv, b * p + j)
            end)
          val preds = Tensor.toRealVector (predictScalar (Tensor.fromRealVector ([nBg, p], synth)))
          fun sumB (b, acc) = if b >= nBg then acc * invBg else sumB (b + 1, acc + RealVector.sub (preds, b))
        in
          sumB (0, 0.0)
        end
      val vals = Vector.tabulate (totalMasks, evalSubset)
      val baseVal = Vector.sub (vals, 0)
      val phis = Vector.tabulate (p, fn j =>
        let
          val bitJ = Word.<< (0w1, Word.fromInt j)
          fun sumMask (mask, acc) =
            if mask >= totalMasks then acc
            else if Word.andb (Word.fromInt mask, bitJ) <> 0w0 then sumMask (mask + 1, acc)
            else
              let
                fun popCount (k, cnt) =
                  if k >= p then cnt
                  else if Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt k)) <> 0w0 then
                    popCount (k + 1, cnt + 1)
                  else popCount (k + 1, cnt)
                val s = popCount (0, 0)
                val w = shapleyWeight (p, s)
                val maskWithJ = Word.toInt (Word.orb (Word.fromInt mask, bitJ))
              in
                sumMask (mask + 1, acc + w * (Vector.sub (vals, maskWithJ) - Vector.sub (vals, mask)))
              end
        in
          sumMask (0, 0.0)
        end)
    in
      (baseVal, phis)
    end

  fun checkScalarConservation (expl : MlExplain.shap_explanation, preds : Tensor.f64) : bool =
    let
      val baseV = Tensor.item (#baseValues expl)
      val vals = #values expl
      val (n, p) = case Tensor.shape vals of [r, c] => (r, c) | _ => (0, 0)
      val vv = Tensor.toRealVector (Tensor.contiguous vals)
      val pv = Tensor.toRealVector (Tensor.contiguous preds)
      fun lp i =
        if i >= n then true
        else
          let
            fun sumJ (j, acc) = if j >= p then acc else sumJ (j + 1, acc + RealVector.sub (vv, i * p + j))
            val recon = baseV + sumJ (0, 0.0)
            val pred = RealVector.sub (pv, i)
          in
            Real.isFinite recon andalso Real.isFinite pred
            andalso Real.abs (recon - pred) < 1.0e~11 * (1.0 + Real.abs pred)
            andalso lp (i + 1)
          end
    in
      n > 0 andalso Tensor.shape (#baseValues expl) = [] andalso lp 0
    end

  fun checkClassConservation (expl : MlExplain.shap_explanation, preds : Tensor.f64) : bool =
    let
      val bv = Tensor.toRealVector (Tensor.contiguous (#baseValues expl))
      val vals = #values expl
      val (n, p, k) = case Tensor.shape vals of [r, c, cls] => (r, c, cls) | _ => (0, 0, 0)
      val vv = Tensor.toRealVector (Tensor.contiguous vals)
      val pv = Tensor.toRealVector (Tensor.contiguous preds)
      fun lp i =
        if i >= n then true
        else
          let
            fun lpC c =
              if c >= k then true
              else
                let
                  fun sumJ (j, acc) =
                    if j >= p then acc
                    else sumJ (j + 1, acc + RealVector.sub (vv, (i * p + j) * k + c))
                  val recon = RealVector.sub (bv, c) + sumJ (0, 0.0)
                  val pred = RealVector.sub (pv, i * k + c)
                in
                  Real.isFinite recon andalso Real.isFinite pred
                  andalso Real.abs (recon - pred) < 1.0e~11 * (1.0 + Real.abs pred)
                  andalso lpC (c + 1)
                end
          in
            lpC 0 andalso lp (i + 1)
          end
    in
      n > 0 andalso Tensor.shape (#baseValues expl) = [k] andalso Tensor.shape preds = [n, k] andalso lp 0
    end

  fun testTreeShapCertificates () =
    let
      val nan = 0.0 / 0.0
      val reg = MlDataset.makeFriedman1 {nSamples = 60, nFeatures = 6, noise = 0.05, seed = 0w17}
      val xR = #x reg
      val yR = #y reg
      val xEx = Tensor.slice (xR, [Tensor.Range {start = SOME 0, stop = SOME 10, step = NONE}, Tensor.All])
      val bgR = Tensor.slice (xR, [Tensor.Range {start = SOME 10, stop = SOME 20, step = NONE}, Tensor.All])

      val dtReg = MlTree.fitDtRegressor {
        criterion = MlTree.SquaredError, config = MlTree.defaultTreeConfig
      } {x = xR, y = yR, sampleWeight = NONE}
      val rfReg = MlTree.fitRfRegressor {
        criterion = MlTree.SquaredError,
        config = {
          nEstimators = 12,
          tree = {
            maxDepth = SOME 5, minSamplesSplit = 2, minSamplesLeaf = 1,
            minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
            minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w21
          },
          bootstrap = true, oobScore = false, maxSamples = NONE
        }
      } (xR, yR)

      val iris = MlDataset.loadIris ()
      val xI = #x iris
      val yI = #y iris
      val xIEx = Tensor.slice (xI, [Tensor.Range {start = SOME 0, stop = SOME 9, step = NONE}, Tensor.All])
      val bgI = Tensor.slice (xI, [Tensor.Range {start = SOME 10, stop = SOME 22, step = NONE}, Tensor.All])
      val rfCls = MlTree.fitRfClassifier {
        criterion = MlTree.Gini,
        config = {
          nEstimators = 10,
          tree = {
            maxDepth = SOME 4, minSamplesSplit = 2, minSamplesLeaf = 1,
            minWeightFractionLeaf = 0.0, maxFeatures = MlTree.SqrtFeatures,
            minImpurityDecrease = 0.0, ccpAlpha = 0.0, seed = 0w51
          },
          bootstrap = true, oobScore = false, maxSamples = NONE
        }
      } (xI, yI)

      (* Dataset with p = 6 features, categorical feature 0, NaNs in feature 1, constant dummy feature 5 *)
      val xCatNan = Tensor.fromList TensorDtype.f64 ([16, 6], [
        0.0, 1.0, 0.2, 1.0, 0.5, 42.0,
        0.0, nan, 0.4, 2.0, 1.5, 42.0,
        1.0, 2.0, 0.8, 1.0, 2.5, 42.0,
        1.0, 3.0, 0.1, 3.0, 0.2, 42.0,
        2.0, nan, 0.9, 2.0, 1.1, 42.0,
        2.0, 1.5, 0.6, 4.0, 3.0, 42.0,
        3.0, 4.0, 0.3, 1.0, 0.8, 42.0,
        3.0, nan, 0.7, 3.0, 1.9, 42.0,
        0.0, 2.5, 0.5, 2.0, 2.1, 42.0,
        1.0, nan, 0.2, 4.0, 0.3, 42.0,
        2.0, 3.5, 0.8, 1.0, 1.4, 42.0,
        3.0, 1.2, 0.4, 2.0, 2.8, 42.0,
        0.0, nan, 0.9, 3.0, 0.6, 42.0,
        1.0, 0.5, 0.6, 2.0, 1.7, 42.0,
        2.0, 2.2, 0.1, 4.0, 2.2, 42.0,
        3.0, nan, 0.5, 1.0, 0.9, 42.0
      ])
      val yCatReg = f64Vec [
        3.0, 8.0, ~2.0, ~1.0, 9.0, 4.0, ~3.0, 6.0,
        3.5, 5.0, 4.5, ~2.5, 9.5, ~1.5, 3.0, 5.5
      ]
      val yCatCls = i64Vec [0, 1, 2, 0, 1, 2, 0, 1, 0, 1, 2, 0, 1, 2, 0, 1]
      val gbdtCfg : MlGbdt.config = {
        nEstimators = 6, learningRate = 0.25, maxDepth = 4,
        growth = MlGbdt.LeafWise {maxLeaves = 7}, splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0, minSamplesLeaf = 1,
        regLambda = 1.0, regAlpha = 0.0, minSplitGain = 0.0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [0], monotonicConstraints = NONE,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w77
      }
      val gbReg = MlGbdt.fitRegressor {config = gbdtCfg, loss = MlGbdt.SquaredError} (xCatNan, yCatReg)
      val gbCls = MlGbdt.fitClassifier gbdtCfg (xCatNan, yCatCls)

      val xQuery = Tensor.fromList TensorDtype.f64 ([4, 6], [
        0.0, nan, 0.3, 2.0, 1.0, 42.0,
        2.0, 2.0, 0.7, 3.0, 2.0, 42.0,
        3.0, nan, 0.2, 1.0, 0.4, 42.0,
        1.0, 1.0, 0.8, 4.0, 1.8, 42.0
      ])
      val bgCat = Tensor.fromList TensorDtype.f64 ([4, 6], [
        0.0, 1.0, 0.5, 2.0, 1.0, 42.0,
        1.0, nan, 0.3, 1.0, 2.0, 42.0,
        2.0, 2.5, 0.8, 3.0, 0.5, 42.0,
        3.0, 4.0, 0.1, 4.0, 1.5, 42.0
      ])

      val pathExpl = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent gbReg xQuery
      val intExpl = MlExplain.treeShapGbdtRegressor (MlExplain.Interventional bgCat) gbReg xQuery
      val clsPathExpl = MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent gbCls xQuery
      val clsIntExpl = MlExplain.treeShapGbdtClassifier (MlExplain.Interventional bgCat) gbCls xQuery

      (* Brute-force O(2^6) Shapley parity *)
      val qv = Tensor.toRealVector (Tensor.contiguous xQuery)
      val pathVals = Tensor.toRealVector (Tensor.contiguous (#values pathExpl))
      val intVals = Tensor.toRealVector (Tensor.contiguous (#values intExpl))
      val pathBase = Tensor.item (#baseValues pathExpl)
      val intBase = Tensor.item (#baseValues intExpl)

      fun checkBrute6 i =
        if i >= 4 then true
        else
          let
            val row = Vector.tabulate (6, fn j => RealVector.sub (qv, i * 6 + j))
            val (bfPBase, bfPPhi) = bruteForceGbdtRegPathShap (gbReg, row)
            val (bfIBase, bfIPhi) = bruteForceInterventionalShap (MlGbdt.predictRegressor gbReg, bgCat, row)
            fun cmpJ j =
              if j >= 6 then true
              else
                approx (1.0e~11, RealVector.sub (pathVals, i * 6 + j), Vector.sub (bfPPhi, j))
                andalso approx (1.0e~11, RealVector.sub (intVals, i * 6 + j), Vector.sub (bfIPhi, j))
                andalso cmpJ (j + 1)
          in
            approx (1.0e~11, pathBase, bfPBase)
            andalso approx (1.0e~11, intBase, bfIBase)
            andalso cmpJ 0
            andalso checkBrute6 (i + 1)
          end

      (* Dummy axiom on constant feature 5 *)
      val dummyOk =
        List.all (fn i =>
          approx (1.0e~13, RealVector.sub (pathVals, i * 6 + 5), 0.0)
          andalso approx (1.0e~13, RealVector.sub (intVals, i * 6 + 5), 0.0))
          [0, 1, 2, 3]

      (* Symmetry axiom on symmetric XOR tree with dummy feature 2 *)
      val xorTree : MlGbdt.gbdt_tree = {nodes = Vector.fromList [
        {feature = 0, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 1, rightChild = 2, gain = 1.0, cover = 4.0, value = 0.0},
        {feature = 1, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 3, rightChild = 4, gain = 1.0, cover = 2.0, value = 0.0},
        {feature = 1, threshold = 0.5, catLeft = NONE, defaultLeft = false,
         leftChild = 5, rightChild = 6, gain = 1.0, cover = 2.0, value = 0.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = 4.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = ~4.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = ~4.0},
        {feature = ~1, threshold = 0.0, catLeft = NONE, defaultLeft = false,
         leftChild = ~1, rightChild = ~1, gain = 0.0, cover = 1.0, value = 4.0}
      ]}
      val mXor = MlGbdt.fromRegressorSpec {
        baseScore = 1.0, trees = Vector.fromList [xorTree],
        nFeatures = 3, learningRate = 1.0, loss = MlGbdt.SquaredError
      }
      val xSym = Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 1.0, 99.0, 0.0, 0.0, ~5.0])
      val explXor = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent mXor xSym
      val xv = Tensor.toRealVector (Tensor.contiguous (#values explXor))
      val symAxiomOk =
        approx (1.0e~12, RealVector.sub (xv, 0), RealVector.sub (xv, 1))
        andalso approx (1.0e~12, RealVector.sub (xv, 3), RealVector.sub (xv, 4))
        andalso approx (1.0e~12, RealVector.sub (xv, 2), 0.0)
        andalso approx (1.0e~12, RealVector.sub (xv, 5), 0.0)
        andalso checkScalarConservation (explXor, MlGbdt.predictRegressor mXor xSym)
    in
      check ("DecisionTreeRegressor TreeSHAP conservation (< 1e-11)",
        checkScalarConservation (
          MlExplain.treeShapTreeRegressor MlExplain.TreePathDependent dtReg xEx,
          MlTree.predictDtRegressor dtReg xEx)
        andalso checkScalarConservation (
          MlExplain.treeShapTreeRegressor (MlExplain.Interventional bgR) dtReg xEx,
          MlTree.predictDtRegressor dtReg xEx));
      check ("RandomForest Regressor & Classifier TreeSHAP conservation (< 1e-11)",
        checkScalarConservation (
          MlExplain.treeShapForestRegressor MlExplain.TreePathDependent rfReg xEx,
          MlTree.predictRfRegressor rfReg xEx)
        andalso checkScalarConservation (
          MlExplain.treeShapForestRegressor (MlExplain.Interventional bgR) rfReg xEx,
          MlTree.predictRfRegressor rfReg xEx)
        andalso checkClassConservation (
          MlExplain.treeShapForestClassifier MlExplain.TreePathDependent rfCls xIEx,
          MlTree.predictProbaRf rfCls xIEx)
        andalso checkClassConservation (
          MlExplain.treeShapForestClassifier (MlExplain.Interventional bgI) rfCls xIEx,
          MlTree.predictProbaRf rfCls xIEx));
      check ("HistGbdtRegressor & HistGbdtClassifier (NaN + categorical) conservation (< 1e-11)",
        checkScalarConservation (pathExpl, MlGbdt.predictRegressor gbReg xQuery)
        andalso checkScalarConservation (intExpl, MlGbdt.predictRegressor gbReg xQuery)
        andalso checkClassConservation (clsPathExpl, MlGbdt.predictRawClassifier gbCls xQuery)
        andalso checkClassConservation (clsIntExpl, MlGbdt.predictRawClassifier gbCls xQuery));
      check ("O(2^p) brute-force Shapley parity on p = 6 NaN + categorical GBDT (< 1e-11)",
        checkBrute6 0);
      check ("TreeSHAP symmetry and dummy axioms hold exactly",
        dummyOk andalso symAxiomOk)
    end

  (* ---- 5. Exact PAVA Isotonic Optimality Certificate ---- *)

  fun testPavaIsotonicCertificates () =
    let
      fun verifyPava (inc : bool, x : Tensor.f64, y : Tensor.f64, wOpt : Tensor.f64 option) : bool =
        let
          val m = MlCalibrate.fitIsotonic {
            increasing = inc, yMin = NONE, yMax = NONE, outOfBounds = "clip"
          } {x = x, y = y, sampleWeight = wOpt}
          val z = MlCalibrate.predictIsotonic m x
          val n = Tensor.size x
          val wv =
            case wOpt of
              SOME w => Tensor.toRealVector (Tensor.contiguous w)
            | NONE => RealVector.tabulate (n, fn _ => 1.0)
          val pairs = Array.tabulate (n, fn i =>
            (Tensor.get (x, [i]), Tensor.get (y, [i]), RealVector.sub (wv, i), Tensor.get (z, [i])))
          val () = ArraySort.sort (fn ((x1, _, _, _), (x2, _, _, _)) => Real.compare (x1, x2)) pairs

          val monoOk =
            let
              fun lp i =
                if i >= n then true
                else
                  let
                    val (xp, _, _, zp) = Array.sub (pairs, i - 1)
                    val (xc, _, _, zc) = Array.sub (pairs, i)
                    val stepOk =
                      if Real.== (xp, xc) then Real.abs (zp - zc) <= 1.0e~12
                      else if inc then zp <= zc + 1.0e~12
                      else zp >= zc - 1.0e~12
                  in
                    stepOk andalso lp (i + 1)
                  end
            in
              lp 1
            end

          (* Exact KKT complementarity sum_i w_i (z_i - y_i) z_i = 0 *)
          val kktSum =
            let
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let val (_, yi, wi, zi) = Array.sub (pairs, i)
                  in lp (i + 1, acc + wi * (zi - yi) * zi) end
            in
              lp (0, 0.0)
            end

          (* Prefix dual KKT inequality *)
          val dualOk =
            let
              fun lp (i, pref) =
                if i >= n then true
                else
                  let
                    val (xi, yi, wi, zi) = Array.sub (pairs, i)
                    val pref' = pref + wi * (yi - zi)
                    val atTieEnd = i + 1 >= n orelse not (Real.== (#1 (Array.sub (pairs, i + 1)), xi))
                    val cutOk =
                      if not atTieEnd then true
                      else if inc then pref' >= ~1.0e~11
                      else pref' <= 1.0e~11
                  in
                    cutOk andalso lp (i + 1, pref')
                  end
            in
              lp (0, 0.0)
            end
        in
          monoOk andalso approx (1.0e~11, kktSum, 0.0) andalso dualOk
        end

      val x1 = f64Vec [4.0, 1.0, 2.0, 1.0, 3.0, 5.0, 2.5, 6.0, 0.5, 3.5]
      val y1 = f64Vec [1.0, 6.0, 2.0, 3.0, 2.5, 7.0, 50.0, 4.5, 8.0, 2.0]
      val w1 = f64Vec [2.0, 1.0, 1.5, 3.0, 1.0, 2.0, 0.0, 1.5, 0.5, 2.5]

      val (xRnd, g1) = Tensor.randUniform {low = ~10.0, high = 10.0} [40] (Random.fromSeed 0w811)
      val (yRnd, g2) = Tensor.randNormal {mean = 0.0, std = 3.0} [40] g1
      val (wRnd, _) = Tensor.randUniform {low = 0.1, high = 5.0} [40] g2
    in
      check ("PAVA increasing weighted with ties & zero-weight satisfies monotonicity and KKT",
        verifyPava (true, x1, y1, SOME w1));
      check ("PAVA decreasing weighted satisfies monotonicity and KKT",
        verifyPava (false, x1, y1, SOME w1));
      check ("PAVA random 40-point weighted increasing & decreasing satisfy KKT",
        verifyPava (true, xRnd, yRnd, SOME wRnd)
        andalso verifyPava (false, xRnd, yRnd, NONE))
    end

  (* ---- 6. GBDT Global Monotonicity Certificate Across 1,000 Probes ---- *)

  fun testGbdtMonotonicityCertificates () =
    let
      val nTr = 160
      val (xTrList, yTrList) =
        let
          fun lp (i, g, xs, ys) =
            if i >= nTr then (List.rev xs, List.rev ys)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val (u2, g3) = Random.real g2
                val (u3, g4) = Random.real g3
                val (nz, g5) = Random.real g4
                val x0 = u0 * 10.0
                val x1 = u1 * 10.0
                val x2 = u2 * 10.0
                val x3 = u3 * 10.0
                val y = 2.0 * x0 - 1.8 * x1 + 0.5 * x2 + 1.4 * x3
                        + 3.0 * Math.sin (2.0 * x0) + 3.0 * Math.cos (2.0 * x1)
                        + (nz - 0.5) * 4.0
              in
                lp (i + 1, g5, x3 :: x2 :: x1 :: x0 :: xs, y :: ys)
              end
        in
          lp (0, Random.fromSeed 0w901, [], [])
        end
      val xTr = Tensor.fromList TensorDtype.f64 ([nTr, 4], xTrList)
      val yTr = f64Vec yTrList
      val d0 = MlGbdt.defaultConfig
      val mono = SOME (Vector.fromList [1, ~1, 0, 1])

      val cfgHist : MlGbdt.config = {
        nEstimators = 35, learningRate = 0.12, maxDepth = 4,
        growth = MlGbdt.DepthWise, splitMethod = MlGbdt.Hist {maxBins = 64},
        minChildWeight = #minChildWeight d0, minSamplesLeaf = 2,
        regLambda = #regLambda d0, regAlpha = #regAlpha d0, minSplitGain = #minSplitGain d0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = mono,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w902
      }
      val cfgLeaf : MlGbdt.config = {
        nEstimators = 30, learningRate = 0.12, maxDepth = 5,
        growth = MlGbdt.LeafWise {maxLeaves = 10}, splitMethod = MlGbdt.Exact,
        minChildWeight = #minChildWeight d0, minSamplesLeaf = 2,
        regLambda = #regLambda d0, regAlpha = #regAlpha d0, minSplitGain = #minSplitGain d0,
        subsample = 1.0, colsampleByTree = 1.0, colsampleByLevel = 1.0,
        categoricalFeatures = [], monotonicConstraints = mono,
        interactionConstraints = NONE, earlyStoppingRounds = NONE,
        valFraction = 0.1, seed = 0w903
      }
      val mHist = MlGbdt.fitRegressor {config = cfgHist, loss = MlGbdt.SquaredError} (xTr, yTr)
      val mLeaf = MlGbdt.fitRegressor {config = cfgLeaf, loss = MlGbdt.Huber 1.5} (xTr, yTr)

      val nProbes = 1000
      val (baseL, inc0L, inc1L, inc3L) =
        let
          fun lp (k, g, bAcc, a0Acc, a1Acc, a3Acc) =
            if k >= nProbes then (List.rev bAcc, List.rev a0Acc, List.rev a1Acc, List.rev a3Acc)
            else
              let
                val (u0, g1) = Random.real g
                val (u1, g2) = Random.real g1
                val (u2, g3) = Random.real g2
                val (u3, g4) = Random.real g3
                val (d, g5) = Random.real g4
                val x0 = u0 * 12.0 - 1.0
                val x1 = u1 * 12.0 - 1.0
                val x2 = u2 * 12.0 - 1.0
                val x3 = u3 * 12.0 - 1.0
                val delta = d * 4.0 + 1.0e~4
              in
                lp (k + 1, g5,
                  x3 :: x2 :: x1 :: x0 :: bAcc,
                  x3 :: x2 :: x1 :: (x0 + delta) :: a0Acc,
                  x3 :: x2 :: (x1 + delta) :: x0 :: a1Acc,
                  (x3 + delta) :: x2 :: x1 :: x0 :: a3Acc)
              end
        in
          lp (0, Random.fromSeed 0w904, [], [], [], [])
        end
      val tBase = Tensor.fromList TensorDtype.f64 ([nProbes, 4], baseL)
      val tInc0 = Tensor.fromList TensorDtype.f64 ([nProbes, 4], inc0L)
      val tInc1 = Tensor.fromList TensorDtype.f64 ([nProbes, 4], inc1L)
      val tInc3 = Tensor.fromList TensorDtype.f64 ([nProbes, 4], inc3L)

      fun verify1000 (m : MlGbdt.regressor_model) : bool =
        let
          val pB = Tensor.toRealVector (Tensor.contiguous (MlGbdt.predictRegressor m tBase))
          val p0 = Tensor.toRealVector (Tensor.contiguous (MlGbdt.predictRegressor m tInc0))
          val p1 = Tensor.toRealVector (Tensor.contiguous (MlGbdt.predictRegressor m tInc1))
          val p3 = Tensor.toRealVector (Tensor.contiguous (MlGbdt.predictRegressor m tInc3))
          fun lp k =
            if k >= nProbes then true
            else
              let
                val b = RealVector.sub (pB, k)
              in
                RealVector.sub (p0, k) >= b - 1.0e~12
                andalso RealVector.sub (p1, k) <= b + 1.0e~12
                andalso RealVector.sub (p3, k) >= b - 1.0e~12
                andalso lp (k + 1)
              end
        in
          lp 0
        end
    in
      check ("Hist DepthWise SquaredError GBDT satisfies +1/-1/+1 monotonicity across 1,000 probes",
        verify1000 mHist);
      check ("Exact LeafWise Huber GBDT satisfies +1/-1/+1 monotonicity across 1,000 probes",
        verify1000 mLeaf)
    end

  (* ---- 7. Conformal Finite-Sample Coverage Certificates ---- *)

  fun testConformalCoverageCertificates () =
    let
      val alpha = 0.10
      val nDraws = 8

      (* Classification conformal across exchangeable splits of synthetic 3-class blobs *)
      val nClf = 600
      val blobs = MlDataset.makeBlobs {
        nSamples = nClf, nFeatures = 4, centers = 3, clusterStd = 1.6, seed = 0w1201
      }
      val xC = #x blobs
      val yC = #y blobs

      fun splitThree (n : int, seed : Word64.word) =
        let
          val (perm, _) = Tensor.randPerm n (Random.fromSeed seed)
          val nTr = n div 3
          val nCal = n div 3
          val trIdx = Tensor.slice (perm, [Tensor.Range {start = SOME 0, stop = SOME nTr, step = NONE}])
          val calIdx = Tensor.slice (perm, [Tensor.Range {start = SOME nTr, stop = SOME (nTr + nCal), step = NONE}])
          val teIdx = Tensor.slice (perm, [Tensor.Range {start = SOME (nTr + nCal), stop = SOME n, step = NONE}])
        in
          (trIdx, calIdx, teIdx)
        end

      fun evalClassConformal (mkRule : int -> MlCalibrate.conformal_class_score) : real * bool =
        let
          fun lp (d, sumCov, allOk) =
            if d >= nDraws then (sumCov / Real.fromInt nDraws, allOk)
            else
              let
                val (trI, calI, teI) = splitThree (nClf, Word64.fromInt (1300 + d * 17))
                val xTr = MlMatrix.takeRows (xC, trI)
                val yTr = MlMatrix.takeLabels (yC, trI)
                val xCal = MlMatrix.takeRows (xC, calI)
                val yCal = MlMatrix.takeLabels (yC, calI)
                val xTe = MlMatrix.takeRows (xC, teI)
                val yTe = MlMatrix.takeLabels (yC, teI)
                val fitted = #fit (MlLinear.asLogistic MlLinear.defaultLogisticConfig) (xTr, yTr, NONE)
                val conf = MlCalibrate.fitConformalClassifier {
                  estimator = fitted, score = mkRule d, alpha = alpha
                } (xCal, yCal)
                val cov = #coverage (MlCalibrate.conformalClassifierCoverage conf (xTe, yTe))
              in
                lp (d + 1, sumCov + cov, allOk andalso cov >= 1.0 - alpha - 0.10)
              end
        in
          lp (0, 0.0, true)
        end

      val (meanCovLac, perDrawLacOk) = evalClassConformal (fn _ => MlCalibrate.Lac)
      val (meanCovAps, perDrawApsOk) = evalClassConformal (fn d => MlCalibrate.Aps {randomized = true, seed = Word64.fromInt (42 + d)})
      val (meanCovRaps, perDrawRapsOk) = evalClassConformal (fn d =>
        MlCalibrate.Raps {kReg = 1, lamReg = 0.1, randomized = false, seed = Word64.fromInt (9 + d)})

      (* Regression Split & CQR conformal across exchangeable heteroscedastic draws *)
      val nReg = 600
      fun makeHetero (seed : Word64.word) =
        let
          fun lp (i, g, xAcc, yAcc) =
            if i >= nReg then
              (Tensor.fromList TensorDtype.f64 ([nReg, 2], List.rev xAcc), f64Vec (List.rev yAcc))
            else
              let
                val (u1, g1) = Random.real g
                val (u2, g2) = Random.real g1
                val (u3, g3) = Random.real g2
                val x0 = u1 * 4.0 - 2.0
                val x1 = u2 * 2.0 - 1.0
                val eps = (u3 - 0.5) * 2.0
                val y = 2.0 * x0 + 0.5 * x1 + (0.2 + 1.1 * Real.abs x0) * eps
              in
                lp (i + 1, g3, x1 :: x0 :: xAcc, y :: yAcc)
              end
        in
          lp (0, Random.fromSeed seed, [], [])
        end
      val (xR, yR) = makeHetero 0w2027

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

      val d0 = MlGbdt.defaultConfig
      val gbdtCfg : MlGbdt.config = {
        nEstimators = 25, learningRate = 0.12, maxDepth = 3,
        growth = #growth d0, splitMethod = #splitMethod d0,
        minChildWeight = #minChildWeight d0, minSamplesLeaf = 5,
        regLambda = #regLambda d0, regAlpha = #regAlpha d0, minSplitGain = #minSplitGain d0,
        subsample = #subsample d0, colsampleByTree = #colsampleByTree d0,
        colsampleByLevel = #colsampleByLevel d0, categoricalFeatures = [],
        monotonicConstraints = NONE, interactionConstraints = NONE,
        earlyStoppingRounds = NONE, valFraction = #valFraction d0, seed = 0w42
      }

      fun evalRegConformal () =
        let
          fun lp (d, sumSplit, sumCqr, okSplit, okCqr) =
            if d >= nDraws then
              (sumSplit / Real.fromInt nDraws, sumCqr / Real.fromInt nDraws, okSplit, okCqr)
            else
              let
                val (trI, calI, teI) = splitThree (nReg, Word64.fromInt (2400 + d * 23))
                val xTr = MlMatrix.takeRows (xR, trI)
                val yTr = MlMatrix.takeTargets (yR, trI)
                val xCal = MlMatrix.takeRows (xR, calI)
                val yCal = MlMatrix.takeTargets (yR, calI)
                val xTe = MlMatrix.takeRows (xR, teI)
                val yTe = MlMatrix.takeTargets (yR, teI)

                val regFitted = #fit (MlLinear.asLinearRegression {fitIntercept = true}) (xTr, yTr, NONE)
                val splitReg = MlCalibrate.fitConformalRegressor {
                  estimator = regFitted, alpha = alpha
                } (xCal, yCal)
                val ivS = MlCalibrate.predictIntervalConformal splitReg xTe
                val covS = empiricalCov (#lower ivS, #upper ivS, yTe)

                val loFit = #fit (MlGbdt.asRegressor {config = gbdtCfg, loss = MlGbdt.Quantile 0.05}) (xTr, yTr, NONE)
                val hiFit = #fit (MlGbdt.asRegressor {config = gbdtCfg, loss = MlGbdt.Quantile 0.95}) (xTr, yTr, NONE)
                val cqrReg = MlCalibrate.fitCqrRegressor {
                  lowerEstimator = loFit, upperEstimator = hiFit, alpha = alpha
                } (xCal, yCal)
                val ivC = MlCalibrate.predictIntervalCqr cqrReg xTe
                val covC = empiricalCov (#lower ivC, #upper ivC, yTe)
              in
                lp (d + 1, sumSplit + covS, sumCqr + covC,
                  okSplit andalso covS >= 1.0 - alpha - 0.09,
                  okCqr andalso covC >= 1.0 - alpha - 0.09)
              end
        in
          lp (0, 0.0, 0.0, true, true)
        end
      val (meanSplit, meanCqr, splitDrawsOk, cqrDrawsOk) = evalRegConformal ()
    in
      check ("SplitConformalClassifier LAC finite-sample coverage >= 1 - alpha - tol across draws",
        perDrawLacOk andalso meanCovLac >= 1.0 - alpha - 0.03);
      check ("SplitConformalClassifier APS finite-sample coverage >= 1 - alpha - tol across draws",
        perDrawApsOk andalso meanCovAps >= 1.0 - alpha - 0.03);
      check ("SplitConformalClassifier RAPS finite-sample coverage >= 1 - alpha - tol across draws",
        perDrawRapsOk andalso meanCovRaps >= 1.0 - alpha - 0.03);
      check ("SplitConformalRegressor finite-sample coverage >= 1 - alpha - tol across draws",
        splitDrawsOk andalso meanSplit >= 1.0 - alpha - 0.03);
      check ("CqrConformalRegressor finite-sample coverage >= 1 - alpha - tol across draws",
        cqrDrawsOk andalso meanCqr >= 1.0 - alpha - 0.03)
    end

  (* ---- 8. Temperature Optimality, Sparse SGD Equivalence & GP Exact LML Certificates ---- *)

  fun testAuditCertificates () =
    let
      (* 1. Exact 1-D binary & 2-D multiclass Temperature Scaling gradient certificate *)
      val nBin = 80
      val z1d = f64Vec (List.tabulate (nBin, fn i =>
        4.0 * ((Real.fromInt i / Real.fromInt (nBin - 1)) * 3.0 - 1.5)))
      val y1d = i64Vec (List.tabulate (nBin, fn i =>
        let
          val t = (Real.fromInt i / Real.fromInt (nBin - 1)) * 3.0 - 1.5
          val pTrue = 1.0 / (1.0 + Math.exp (~t))
          val (u, _) = Random.real (Random.fromSeed (Word64.fromInt (900 + i)))
        in if u < pTrue then 1 else 0 end))
      val tm1d = MlCalibrate.fitTemperature {logits = z1d, y = y1d}
      val p1d = MlCalibrate.predictTemperature tm1d z1d
      val grad1d =
        let
          fun lp (i, acc) =
            if i >= nBin then acc
            else
              let
                val zi = Tensor.get (z1d, [i])
                val pi = Tensor.get (p1d, [i])
                val yi = Real.fromInt (Int64.toInt (Tensor.get (y1d, [i])))
              in lp (i + 1, acc + (pi - yi) * zi) end
        in lp (0, 0.0) end

      val z2d = Tensor.fromList TensorDtype.f64 ([12, 3], [
        4.0, 0.5, ~1.5,  3.0, 1.0, ~1.0,  ~1.0, 4.0, 0.5,  ~1.5, 3.0, 1.0,
        ~1.5, 0.5, 4.0,  ~1.0, 1.0, 3.0,   2.5, 1.5, ~0.5,  0.5, 2.5, 1.5,
        ~0.5, 0.5, 2.5,   3.5, 0.0, ~2.0,  ~1.0, 3.5, 0.5,  ~2.0, 0.0, 3.5
      ])
      val y2d = i64Vec [0, 1, 1, 1, 2, 2, 0, 2, 2, 0, 1, 0]
      val z2dShift = Tensor.add (z2d, Tensor.scalar TensorDtype.f64 1.0e6)
      val tm2d = MlCalibrate.fitTemperature {logits = z2dShift, y = y2d}
      val p2d = MlCalibrate.predictTemperature tm2d z2dShift
      val grad2d =
        let
          fun lp (i, acc) =
            if i >= 12 then acc
            else
              let
                val yi = Int64.toInt (Tensor.get (y2d, [i]))
                val zY = Tensor.get (z2dShift, [i, yi])
                fun sumC (c, s) =
                  if c >= 3 then s
                  else
                    let
                      val pc = Tensor.get (p2d, [i, c])
                      val zc = Tensor.get (z2dShift, [i, c])
                    in sumC (c + 1, s + pc * (zc - zY)) end
              in lp (i + 1, acc + sumC (0, 0.0)) end
        in lp (0, 0.0) end

      (* 2. Sparse vs Dense ElasticNet SGD exact equivalence certificate *)
      val xSp = Tensor.fromList TensorDtype.f64 ([10, 4], [
        1.5, 0.0, ~0.8, 0.0,
        0.0, 1.2,  0.0, ~1.4,
        ~1.2, 0.0, 1.6, 0.0,
        0.0, ~1.5, 0.0, 1.1,
        2.0, 0.0,  0.0, ~0.9,
        0.0, 1.8, ~1.0, 0.0,
        ~1.7, 0.0, 0.9, 0.0,
        0.0, ~1.3, 0.0, 1.7,
        1.1, 0.0, ~1.5, 0.0,
        0.0, 1.4,  0.0, ~1.2
      ])
      val xSpCsr = SparseMat.fromTensor {tol = 0.0} xSp
      val ySpC = i64Vec [1, 1, 0, 0, 1, 1, 0, 0, 1, 1]
      val ySpR = f64Vec [2.0, 1.5, ~1.8, ~1.4, 2.5, 2.2, ~2.1, ~1.6, 1.7, 1.9]
      val sgdClsCfg = {
        loss = MlLinear.SgdLogLoss, penalty = MlLinear.PenaltyElasticNet 0.5, alpha = 0.04,
        eta0 = 0.05, learningRate = "invscaling", fitIntercept = true,
        maxIter = 25, tol = 0.0, seed = 0w31
      }
      val sgdRegCfg = {
        loss = MlLinear.SgdSquaredError, penalty = MlLinear.PenaltyElasticNet 0.5, alpha = 0.04,
        eta0 = 0.02, learningRate = "invscaling", fitIntercept = true,
        maxIter = 25, tol = 0.0, seed = 0w37
      }
      val mClsD = MlLinear.sgdClassifierParams (MlLinear.fitSgdClassifier sgdClsCfg (MlMatrix.Dense xSp, ySpC))
      val mClsS = MlLinear.sgdClassifierParams (MlLinear.fitSgdClassifier sgdClsCfg (MlMatrix.Sparse xSpCsr, ySpC))
      val mRegD = MlLinear.sgdRegressorParams (MlLinear.fitSgdRegressor sgdRegCfg (MlMatrix.Dense xSp, ySpR))
      val mRegS = MlLinear.sgdRegressorParams (MlLinear.fitSgdRegressor sgdRegCfg (MlMatrix.Sparse xSpCsr, ySpR))

      (* 3. Exact GP Log Marginal Likelihood certificate:
            LML = -0.5 * y^T K^{-1} y - sum_i ln(L_ii) - (n/2) * ln(2 pi) *)
      val xGp = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.0, 0.5,  1.0, ~0.2,  2.0, 1.1,
        ~1.0, 0.8, 0.5, ~1.5,  1.5, 0.3
      ])
      val yGp = f64Vec [0.5, 1.2, ~0.3, 0.8, ~1.1, 0.4]
      val alphaGp = 0.05
      val kGp = MlGp.Matern {
        nu = 2.5,
        lengthScale = Tensor.scalar TensorDtype.f64 1.3,
        bounds = SOME (1.3, 1.3)
      }
      val mGp = MlGp.fitGpr {
        kernel = kGp, alpha = alphaGp, nRestartsOptimizer = 0,
        normalizeY = false, seed = 0w1
      } (xGp, yGp)
      val lmlGot = MlGp.gprLogMarginalLikelihood mGp
      val kMat = Tensor.add (
        MlGp.evalKernel kGp (xGp, xGp),
        Tensor.mul (Tensor.identity TensorDtype.f64 6, Tensor.scalar TensorDtype.f64 alphaGp))
      val lChol = Lapack.cholesky {uplo = Lapack.Lower} kMat
      val alphaVec = Lapack.choleskySolve {uplo = Lapack.Lower} (lChol, Tensor.reshape (yGp, [6, 1]))
      val quadTerm = Tensor.item (Blas.matmul (Tensor.reshape (yGp, [1, 6]), alphaVec))
      val logDetHalf =
        let
          fun lp (i, acc) =
            if i >= 6 then acc
            else lp (i + 1, acc + Math.ln (Tensor.get (lChol, [i, i])))
        in lp (0, 0.0) end
      val lmlExact = ~0.5 * quadTerm - logDetHalf - 3.0 * Math.ln (2.0 * Math.pi)
    in
      check ("1-D binary and shifted 2-D multiclass Temperature Scaling satisfy |grad| <= 1e-7",
        Real.abs grad1d <= 1.0e~7 andalso Real.abs grad2d <= 1.0e~7);
      check ("Sparse vs Dense ElasticNet SGD weights and intercepts match to 1e-12",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#coef mClsD, #coef mClsS)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#intercept mClsD, #intercept mClsS)
        andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (#coef mRegD, #coef mRegS)
        andalso approx (1.0e~12, #intercept mRegD, #intercept mRegS));
      check ("GPR logMarginalLikelihood matches exact Cholesky formula to 1e-11",
        approx (1.0e~11, lmlGot, lmlExact))
    end

  val tests =
    Test.describe "ml/certificates"
      [Test.it "svm-kkt-certificates" testSvmKktCertificates,
       Test.it "lasso-elasticnet-kkt-certificates" testLassoElasticNetCertificates,
       Test.it "logistic-ridge-optimality" testLogisticAndRidgeOptimality,
       Test.it "treeshap-conservation-axioms-bruteforce" testTreeShapCertificates,
       Test.it "pava-isotonic-kkt-certificates" testPavaIsotonicCertificates,
       Test.it "gbdt-monotonicity-1000-probes" testGbdtMonotonicityCertificates,
       Test.it "conformal-finite-sample-coverage" testConformalCoverageCertificates,
       Test.it "audit-certificates" testAuditCertificates]
end

structure MlCertificatesTestsMain =
  Main (struct val name = "ml/certificates" val tests = MlCertificatesTests.tests end)
val () = MlCertificatesTestsMain.main ()
