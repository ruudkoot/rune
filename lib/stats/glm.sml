(* Generalized Linear Models (IRLS across 13 exponential-dispersion,
   quasi-likelihood, Tweedie, Beta, zero-inflated, and hurdle families), profile
   likelihood confidence intervals, marginal effects, and discrete-choice /
   censored models (Multinomial Logit, Ordinal, Tobit, Heckman).

   Implements: GLM *)
structure Glm :> GLM =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  datatype link =
      LinkCanonical
    | LinkIdentity
    | LinkLog
    | LinkLogit
    | LinkProbit
    | LinkCloglog
    | LinkCauchit
    | LinkInverse
    | LinkInverseSq
    | LinkSqrt
    | LinkPower of real

  datatype family =
      FamGaussian
    | FamBinomial
    | FamQuasiBinomial
    | FamPoisson
    | FamQuasiPoisson
    | FamNegBin of real option
    | FamGamma
    | FamInverseGaussian
    | FamTweedie of real
    | FamBeta
    | FamZeroInflatedPoisson
    | FamZeroInflatedNegBin
    | FamHurdlePoisson
    | FamHurdleNegBin

  datatype residual_kind =
      ResidResponse
    | ResidPearson
    | ResidDeviance
    | ResidWorking
    | ResidAnscombe
    | ResidQuantile

  datatype eff_link = datatype StatsInternal.eff_link

  type glm_fit = {
    family : family,
    effLink : eff_link,
    n : int,
    nEff : int,
    pCount : int,
    pInf : int,
    pTotal : int,
    rank : int,
    hasIntercept : bool,
    x : RealVector.vector,
    xInf : RealVector.vector option,
    y : RealVector.vector,
    trials : RealVector.vector option,
    weights : RealVector.vector option,
    offset : RealVector.vector option,
    featureNames : string vector,
    allNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    cov : RealVector.vector,
    covType : Regression.cov_type,
    mu : RealVector.vector,
    eta : RealVector.vector,
    piZero : RealVector.vector option,
    theta : real option,
    dispersion : real,
    deviance : real,
    nullDeviance : real,
    pearsonChi2 : real,
    logLik : real,
    nullLogLik : real,
    aic : real,
    aicc : real,
    bic : real,
    iterations : int,
    converged : bool,
    alpha : real,
    tol : real,
    maxIter : int
  }

  type mnlogit_fit = {
    n : int,
    p : int,
    nClasses : int,
    featureNames : string vector,
    beta : RealVector.vector,
    cov : RealVector.vector,
    logLik : real,
    nullLogLik : real,
    iterations : int,
    converged : bool
  }

  type ordinal_fit = {
    n : int,
    p : int,
    nClasses : int,
    effLink : eff_link,
    featureNames : string vector,
    beta : RealVector.vector,
    thresholds : RealVector.vector,
    cov : RealVector.vector,
    logLik : real,
    nullLogLik : real,
    iterations : int,
    converged : bool
  }

  type tobit_fit = {
    n : int,
    p : int,
    lower : real option,
    upper : real option,
    nLeftCensored : int,
    nRightCensored : int,
    nUncensored : int,
    featureNames : string vector,
    beta : RealVector.vector,
    sigma : real,
    covBeta : RealVector.vector,
    logLik : real,
    converged : bool
  }

  type heckman_fit = {
    n : int,
    nSelected : int,
    pOut : int,
    pSel : int,
    betaOut : RealVector.vector,
    betaSel : RealVector.vector,
    sigma : real,
    rho : real,
    lambdaImr : real,
    lambdaSe : real,
    lambdaPValue : real,
    covAll : RealVector.vector,
    allNames : string vector,
    logLik : real option,
    converged : bool
  }

  val lim = StatsLimits.default
  val nan = 0.0 / 0.0
  val ln2Pi = Math.ln (2.0 * Math.pi)
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val sqrt2 = Math.sqrt 2.0
  val sqrt2OverPi = Math.sqrt (2.0 / Math.pi)
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val translateBoundary = StatsInternal.translateBoundary

  fun safeExp x =
    if Real.isNan x then nan
    else if x > 709.78 then Real.posInf
    else if x < ~745.2 then 0.0
    else Math.exp x

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun runLbfgs {objective : RealVector.vector -> real, grad : RealVector.vector -> RealVector.vector,
                initial : RealVector.vector, historySize : int, gradTol : real, stepTol : real, maxIter : int}
    : {params : RealVector.vector, objective : real, iterations : int, converged : bool} =
    let
      val d = RealVector.length initial
      val res = TensorOptimize.lbfgs {
        objective = fn t => objective (T.toRealVector t),
        grad = fn t => T.fromRealVector ([d], grad (T.toRealVector t)),
        initial = T.fromRealVector ([d], initial),
        historySize = historySize,
        gradTol = gradTol,
        stepTol = stepTol,
        maxIter = maxIter
      }
    in
      {params = T.toRealVector (#params res), objective = #objective res,
       iterations = #iterations res, converged = #converged res}
    end

  fun runNelderMead {objective : RealVector.vector -> real, initial : RealVector.vector,
                     step : RealVector.vector, tol : real, maxIter : int}
    : {params : RealVector.vector, objective : real, iterations : int, converged : bool} =
    let
      fun toBoxed (v : RealVector.vector) : real vector =
        Vector.tabulate (RealVector.length v, fn i => RealVector.sub (v, i))
      fun fromBoxed (v : real vector) : RealVector.vector =
        RealVector.tabulate (Vector.length v, fn i => Vector.sub (v, i))
      val res = Optimize.nelderMead {
        objective = fn v => objective (fromBoxed v),
        initial = toBoxed initial,
        step = toBoxed step,
        tol = tol,
        maxIter = maxIter
      }
    in
      {params = fromBoxed (#params res), objective = #objective res,
       iterations = #iterations res, converged = #converged res}
    end

  (* ---- Input Validation ---- *)

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains NaN or Inf")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkAlpha (name : string, alpha : real) : unit =
    if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must lie in (0, 1)")
    else ()

  fun checkTolMaxIter (tol : real, maxIter : int) : unit =
    if not (Real.isFinite tol) orelse tol <= 0.0 then
      StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
    else if maxIter <= 0 then
      StatsError.fail (StatsError.InvalidConfig, "maxIter must be >= 1")
    else if maxIter > #maxIter lim then
      StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds limit")
    else ()

  fun checkDesignAndY (x : T.f64, y : T.f64, featOpt : string vector option)
    : int * int * RealVector.vector * RealVector.vector * string vector =
    let
      val (n, p) =
        case T.shape x of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "x must be a 2-D [n, p] tensor")
      val ny =
        case T.shape y of
          [r] => r
        | _ => StatsError.fail (StatsError.ShapeMismatch, "y must be a 1-D [n] tensor")
      val () =
        if n <= 0 orelse p <= 0 then
          StatsError.fail (StatsError.EmptyData, "x and y must be non-empty")
        else if n <> ny then
          StatsError.fail (StatsError.ShapeMismatch, "x row count and y length do not match")
        else if n > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, "sample count exceeds maxSamples limit")
        else if p > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "feature count exceeds maxFeatures limit")
        else ()
      val xv = T.toRealVector x
      val yv = T.toRealVector y
      val () = checkFiniteVec ("x", xv)
      val () = checkFiniteVec ("y", yv)
      val fNames =
        case featOpt of
          NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
        | SOME fnms =>
            if Vector.length fnms <> p then
              StatsError.fail (StatsError.ShapeMismatch, "featureNames length must match number of columns p")
            else fnms
    in
      (n, p, xv, yv, fNames)
    end

  fun checkOptVec (name : string, n : int, opt : T.f64 option) : RealVector.vector option =
    case opt of
      NONE => NONE
    | SOME t =>
        let
          val nt =
            case T.shape t of
              [r] => r
            | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] tensor")
          val () =
            if nt <> n then
              StatsError.fail (StatsError.ShapeMismatch, name ^ " length must match sample count n")
            else ()
          val v = T.toRealVector t
          val () = checkFiniteVec (name, v)
        in
          SOME v
        end

  fun checkI64Vec (name : string, n : int, t : T.i64) : Int64.int vector =
    case T.shape t of
      [r] =>
        if r <> n then StatsError.fail (StatsError.ShapeMismatch, name ^ " length must match n")
        else T.toVector t
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] i64 tensor")

  (* ---- Linear Algebra, QR & Sandwich Covariance Helpers ---- *)

  fun isColConstant (n : int, p : int, xv : RealVector.vector, j : int) : bool =
    if n <= 1 then true
    else
      let
        fun maxAbs (i, mx) =
          if i >= n then mx
          else maxAbs (i + 1, Real.max (mx, Real.abs (RealVector.sub (xv, i * p + j))))
        val scale = maxAbs (0, 0.0)
      in
        if Real.== (scale, 0.0) then true
        else
          let
            val v0 = RealVector.sub (xv, j)
            val tol = 1.0e~12 * scale
            fun loop i =
              if i >= n then true
              else if Real.abs (RealVector.sub (xv, i * p + j) - v0) <= tol then loop (i + 1)
              else false
          in
            loop 1
          end
      end

  fun hasConstantCol (n : int, p : int, xv : RealVector.vector, aliased : bool vector,
                      weightsOpt : RealVector.vector option) : bool =
    let
      fun isActive i =
        case weightsOpt of
          NONE => true
        | SOME wv => RealVector.sub (wv, i) > 0.0
      fun firstActive i =
        if i >= n then ~1
        else if isActive i then i
        else firstActive (i + 1)
      val i0 = firstActive 0
      fun chkCol j =
        if j >= p orelse i0 < 0 then false
        else if Vector.sub (aliased, j) then chkCol (j + 1)
        else
          let
            val v0 = RealVector.sub (xv, i0 * p + j)
            val a0 = Real.abs v0
          in
            if Real.== (a0, 0.0) then chkCol (j + 1)
            else
              let
                val tol = 1.0e~12 * a0
                fun loop i =
                  if i >= n then true
                  else if not (isActive i) then loop (i + 1)
                  else if Real.abs (RealVector.sub (xv, i * p + j) - v0) <= tol then loop (i + 1)
                  else false
              in
                if loop (i0 + 1) then true else chkCol (j + 1)
              end
          end
    in
      chkCol 0
    end

  type qr_sol = {
    rank : int,
    aliased : bool vector,
    beta : RealVector.vector,
    bMat : RealVector.vector,
    leverage : RealVector.vector
  }

  (* Solve weighted least squares min || diag(sqrtW) (X * beta - y) ||_2 via column-equilibrated pivoted QR *)
  fun solveWeightedQr (n : int, p : int, xv : RealVector.vector, yv : RealVector.vector, sqrtW : RealVector.vector) : qr_sol =
    let
      val r = StatsInternal.qrLeastSquares {
        n = n,
        p = p,
        x = xv,
        y = yv,
        sqrtWeights = SOME sqrtW,
        scaleMode = StatsInternal.ColNorm,
        rankTolFloor = 1.0e~12,
        checkR00Floor = false,
        computeFit = false
      }
    in
      {
        rank = #rank r,
        aliased = #aliased r,
        beta = #beta r,
        bMat = #bMat r,
        leverage = #leverage r
      }
    end

  fun invertSymPd (p : int, matVec : RealVector.vector) : RealVector.vector =
    if p = 0 then RealVector.fromList []
    else
      let
        val symV = RealVector.tabulate (p * p, fn idx =>
          let val i = idx div p val j = idx mod p
          in 0.5 * (RealVector.sub (matVec, i * p + j) + RealVector.sub (matVec, j * p + i)) end)
        val mT = T.fromRealVector ([p, p], symV)
      in
        let
          val chol = L.cholesky {uplo = L.Lower} mT
          val invT = L.choleskyInv {uplo = L.Lower} chol
        in
          T.toRealVector invT
        end
        handle _ =>
          let
            val {values, vectors} = L.eigh {uplo = L.Lower} mT
            val vals = T.toRealVector values
            val maxEv = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 vals
            val tol = Real.max (1.0e~12, 1.0e~12 * maxEv)
            val invDiag = RealVector.map (fn ev => if ev > tol then 1.0 / ev else 0.0) vals
            val scaled = T.mul (vectors, T.fromRealVector ([1, p], invDiag))
            val invT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = scaled, b = vectors, beta = 0.0, c = NONE}
          in
            T.toRealVector invT
          end
      end

  (* Solve H * d = g for Newton step, adding adaptive ridge if H is not SPD *)
  fun solveSpdStep (p : int, hVec : RealVector.vector, gVec : RealVector.vector) : RealVector.vector =
    let
      val sym = RealVector.tabulate (p * p, fn idx =>
        let val i = idx div p val j = idx mod p
        in 0.5 * (RealVector.sub (hVec, i * p + j) + RealVector.sub (hVec, j * p + i)) end)
      val gT = T.fromRealVector ([p], gVec)
      fun tryRidge (damp, tries) =
        if tries > 12 then
          StatsError.fail (StatsError.SingularMatrix, "Newton Hessian is singular")
        else
          let
            val hDamp = T.fromRealVector ([p, p], RealVector.tabulate (p * p, fn idx =>
              let val i = idx div p val j = idx mod p
              in if i = j then RealVector.sub (sym, idx) + damp else RealVector.sub (sym, idx) end))
          in
            let
              val chol = L.cholesky {uplo = L.Lower} hDamp
              val sol = L.choleskySolve {uplo = L.Lower} (chol, gT)
            in
              T.toRealVector sol
            end
            handle _ =>
              let val nextD = if Real.== (damp, 0.0) then 1.0e~10 else damp * 100.0
              in tryRidge (nextD, tries + 1) end
          end
    in
      tryRidge (0.0, 0)
    end

  fun sandwichFromMeat (p : int, bMat : RealVector.vector, meat : RealVector.vector) : RealVector.vector =
    let
      val bT = T.fromRealVector ([p, p], bMat)
      val mT = T.fromRealVector ([p, p], meat)
      val bm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bT, b = mT, beta = 0.0, c = NONE}
      val vT = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bm, b = bT, beta = 0.0, c = NONE}
      val vv = T.toRealVector vT
    in
      RealVector.tabulate (p * p, fn idx =>
        let val i = idx div p val j = idx mod p
        in 0.5 * (RealVector.sub (vv, i * p + j) + RealVector.sub (vv, j * p + i)) end)
    end

  fun autoNeweyWestLag (n : int, p : int, gMat : RealVector.vector, aliased : bool vector, kernelKind : string) : real =
    if n <= 1 then 0.0
    else
      let
        val z = RealVector.tabulate (n, fn t =>
          let
            fun sumJ (j, acc) =
              if j >= p then acc
              else if Vector.sub (aliased, j) then sumJ (j + 1, acc)
              else sumJ (j + 1, acc + RealVector.sub (gMat, t * p + j))
          in sumJ (0, 0.0) end)
        val nf = Real.fromInt n
        val (nLagExp, qOrder, cGamma) =
          if kernelKind = "bartlett" then (2.0 / 9.0, 1, 1.1447)
          else if kernelKind = "parzen" then (4.0 / 25.0, 2, 2.6614)
          else (2.0 / 25.0, 2, 1.3221)
        val nLag = Int.min (n - 1, Int.max (1, Real.floor (4.0 * Math.pow (nf / 100.0, nLagExp))))
        fun acov j =
          let
            fun loop (t, acc) =
              if t >= n then acc / nf
              else loop (t + 1, acc + RealVector.sub (z, t) * RealVector.sub (z, t - j))
          in loop (j, 0.0) end
        val sig0 = acov 0
        fun sumTerms (j, s0Acc, sqAcc) =
          if j > nLag then (s0Acc, sqAcc)
          else
            let
              val sj = acov j
              val jf = Real.fromInt j
              val jq = if qOrder = 1 then jf else jf * jf
            in
              sumTerms (j + 1, s0Acc + 2.0 * sj, sqAcc + 2.0 * jq * sj)
            end
        val (s0, sq) = sumTerms (1, sig0, 0.0)
      in
        if Real.abs s0 <= 1.0e~15 then 0.0
        else
          let
            val alphaHat = Math.pow (sq / s0, 2.0)
            val bw = cGamma * Math.pow (alphaHat * nf, 1.0 / Real.fromInt (2 * qOrder + 1))
          in
            Real.min (nf, Real.max (0.0, bw))
          end
      end

  fun hacMeat (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
               maxLagOpt : int option, kernel : string) : RealVector.vector =
    let
      val kLower = String.map Char.toLower kernel
      val () =
        if kLower = "bartlett" orelse kLower = "parzen" orelse kLower = "qs" then ()
        else StatsError.fail (StatsError.InvalidConfig, "unknown HAC kernel: " ^ kernel)
      val () =
        case maxLagOpt of
          NONE => ()
        | SOME l =>
            if l < 0 then StatsError.fail (StatsError.InvalidConfig, "HAC maxLag must be >= 0")
            else if l > #maxLag lim then StatsError.fail (StatsError.LimitExceeded, "HAC maxLag exceeds limit")
            else ()
      val gT = T.fromRealVector ([n, p], gMat)
      val m0 = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gT, b = gT, beta = 0.0, c = NONE}
      val mArr = RealArray.array (p * p, 0.0)
      val () = RealArray.copyVec {src = T.toRealVector m0, dst = mArr, di = 0}
      val bw =
        case maxLagOpt of
          SOME l => Real.fromInt (l + 1)
        | NONE =>
            let
              val raw0 = autoNeweyWestLag (n, p, gMat, aliased, kLower)
              val cap = Real.fromInt n
              val raw = if not (Real.isFinite raw0) orelse raw0 > cap then cap else Real.max (0.0, raw0)
            in if kLower = "qs" then raw else Real.fromInt (Real.floor raw + 1) end
      val doSkip =
        case maxLagOpt of
          SOME 0 => true
        | _ => (kLower <> "qs" andalso Real.floor (bw - 1.0) <= 0) orelse (kLower = "qs" andalso bw <= 0.0)
      val maxL =
        if doSkip then 0
        else if kLower = "qs" then n - 1
        else Int.min (n - 1, Real.floor (bw - 1.0))
      fun kernelWeight l =
        let val x = Real.fromInt l / bw
        in
          if kLower = "bartlett" then if x < 1.0 then 1.0 - x else 0.0
          else if kLower = "parzen" then
            if x <= 0.5 then 1.0 - 6.0 * x * x + 6.0 * x * x * x
            else if x <= 1.0 then let val d = 1.0 - x in 2.0 * d * d * d end
            else 0.0
          else
            let val z = 6.0 * Math.pi * x / 5.0
            in if Real.abs z <= 1.0e~12 then 1.0 else (3.0 / (z * z)) * (Math.sin z / z - Math.cos z) end
        end
      fun addLag l =
        if l > maxL then ()
        else
          let val w = kernelWeight l
          in
            if Real.abs w <= 1.0e~16 then addLag (l + 1)
            else
              let
                val gt = T.slice (gT, [T.Range {start = SOME l, stop = SOME n, step = SOME 1}, T.All])
                val gl = T.slice (gT, [T.Range {start = SOME 0, stop = SOME (n - l), step = SOME 1}, T.All])
                val gammaL = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gt, b = gl, beta = 0.0, c = NONE}
                val gv = T.toRealVector gammaL
                fun addI i =
                  if i >= p then ()
                  else
                    let
                      fun addJ j =
                        if j >= p then ()
                        else
                          let
                            val idx = i * p + j
                            val idxT = j * p + i
                            val v = RealArray.sub (mArr, idx) + w * (RealVector.sub (gv, idx) + RealVector.sub (gv, idxT))
                          in
                            RealArray.update (mArr, idx, v); addJ (j + 1)
                          end
                    in addJ 0; addI (i + 1) end
              in
                addI 0; addLag (l + 1)
              end
          end
      val () = addLag 1
    in
      RealArray.vector mArr
    end

  fun cluster1Meat (n : int, nEff : int, p : int, gMat : RealVector.vector, ids : Int64.int vector,
                    weightsOpt : RealVector.vector option, dfResid : int) : RealVector.vector =
    let
      val activeList =
        let
          fun collect (i, acc) =
            if i >= n then List.rev acc
            else
              let
                val keep =
                  case weightsOpt of
                    NONE => true
                  | SOME wv => RealVector.sub (wv, i) > 0.0
              in
                collect (i + 1, if keep then i :: acc else acc)
              end
        in collect (0, []) end
      val order = Array.fromList activeList
      val m = Array.length order
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let val oi = Array.sub (order, i) val oj = Array.sub (order, j)
                in
                  if Int64.<= (Vector.sub (ids, oi), Vector.sub (ids, oj)) then
                    (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else
                    (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, m)
      fun countClusters (idx, prevId, acc) =
        if idx >= m then acc
        else
          let val curId = Vector.sub (ids, Array.sub (order, idx))
          in
            if idx = 0 orelse curId <> prevId then countClusters (idx + 1, curId, acc + 1)
            else countClusters (idx + 1, prevId, acc)
          end
      val nClusters = countClusters (0, Int64.fromInt 0, 0)
      val () =
        if nClusters < 2 then
          StatsError.fail (StatsError.InsufficientData, "cluster-robust covariance requires at least 2 clusters")
        else if nClusters > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "cluster count exceeds maxGroups limit")
        else ()
      val cArr = RealArray.array (nClusters * p, 0.0)
      fun fillClusters (idx, cIdx, prevId) =
        if idx >= m then ()
        else
          let
            val row = Array.sub (order, idx)
            val curId = Vector.sub (ids, row)
            val nextC = if idx = 0 then 0 else if curId <> prevId then cIdx + 1 else cIdx
            val cOff = nextC * p
            val gOff = row * p
            fun addCols j =
              if j >= p then ()
              else
                (RealArray.update (cArr, cOff + j, RealArray.sub (cArr, cOff + j) + RealVector.sub (gMat, gOff + j));
                 addCols (j + 1))
          in
            addCols 0; fillClusters (idx + 1, nextC, curId)
          end
      val () = fillClusters (0, 0, Int64.fromInt 0)
      val cMat = T.fromRealVector ([nClusters, p], RealArray.vector cArr)
      val gFactor = Real.fromInt nClusters / Real.fromInt (nClusters - 1)
      val scale =
        if dfResid > 0 then
          gFactor * (Real.fromInt (Int.max (1, nEff - 1)) / Real.fromInt dfResid)
        else gFactor
      val mT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = scale, a = cMat, b = cMat, beta = 0.0, c = NONE}
    in
      T.toRealVector mT
    end

  fun cluster2PairIds (n : int, g1 : Int64.int vector, g2 : Int64.int vector) : Int64.int vector =
    let
      val order = Array.tabulate (n, fn i => i)
      fun cmp (i, j) =
        let val a1 = Vector.sub (g1, i) val b1 = Vector.sub (g1, j)
        in
          if Int64.< (a1, b1) then true
          else if Int64.> (a1, b1) then false
          else Int64.<= (Vector.sub (g2, i), Vector.sub (g2, j))
        end
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let val oi = Array.sub (order, i) val oj = Array.sub (order, j)
                in
                  if cmp (oi, oj) then (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, n)
      val out = Array.array (n, Int64.fromInt 0)
      fun assign (idx, curId, p1, p2) =
        if idx >= n then ()
        else
          let
            val row = Array.sub (order, idx)
            val c1 = Vector.sub (g1, row)
            val c2 = Vector.sub (g2, row)
            val nextId = if idx = 0 then 0 else if c1 <> p1 orelse c2 <> p2 then curId + 1 else curId
          in
            Array.update (out, row, Int64.fromInt nextId);
            assign (idx + 1, nextId, c1, c2)
          end
      val () = assign (0, 0, Int64.fromInt 0, Int64.fromInt 0)
    in
      Array.vector out
    end

  fun clipPsd (p : int, vVec : RealVector.vector) : RealVector.vector =
    let
      val vMat = T.fromRealVector ([p, p], vVec)
      val {values, vectors} = L.eigh {uplo = L.Lower} vMat
      val vals = T.toRealVector values
      val minEig = RealVector.foldl Real.min Real.posInf vals
    in
      if minEig >= 0.0 then vVec
      else
        let
          val clipped = RealVector.map (fn ev => Real.max (0.0, ev)) vals
          val diagSqrt = T.fromRealVector ([p, 1], RealVector.map Math.sqrt clipped)
          val vScaled = T.mul (vectors, T.transpose2d diagSqrt)
          val psd = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = vScaled, b = vScaled, beta = 0.0, c = NONE}
        in
          T.toRealVector psd
        end
    end

  fun driscollKraayMeat (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
                         timeIds : Int64.int vector, maxLagOpt : int option) : RealVector.vector =
    let
      val order = Array.tabulate (n, fn i => i)
      fun sortSlice (lo, hi) =
        if hi - lo <= 1 then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val () = (sortSlice (lo, mid); sortSlice (mid, hi))
            val tmp = Array.array (hi - lo, 0)
            fun merge (i, j, k) =
              if i >= mid andalso j >= hi then ()
              else if i >= mid then (Array.update (tmp, k, Array.sub (order, j)); merge (i, j + 1, k + 1))
              else if j >= hi then (Array.update (tmp, k, Array.sub (order, i)); merge (i + 1, j, k + 1))
              else
                let val oi = Array.sub (order, i) val oj = Array.sub (order, j)
                in
                  if Int64.<= (Vector.sub (timeIds, oi), Vector.sub (timeIds, oj)) then
                    (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else
                    (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, n)
      fun countT (idx, prevT, acc) =
        if idx >= n then acc
        else
          let val curT = Vector.sub (timeIds, Array.sub (order, idx))
          in if idx = 0 orelse curT <> prevT then countT (idx + 1, curT, acc + 1)
             else countT (idx + 1, prevT, acc) end
      val nT = countT (0, Int64.fromInt 0, 0)
      val () =
        if nT > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "time period count exceeds maxGroups limit")
        else ()
      val tArr = RealArray.array (nT * p, 0.0)
      fun fillT (idx, tIdx, prevT) =
        if idx >= n then ()
        else
          let
            val row = Array.sub (order, idx)
            val curT = Vector.sub (timeIds, row)
            val nextT = if idx = 0 then 0 else if curT <> prevT then tIdx + 1 else tIdx
            val tOff = nextT * p
            val gOff = row * p
            fun addCols j =
              if j >= p then ()
              else (RealArray.update (tArr, tOff + j, RealArray.sub (tArr, tOff + j) + RealVector.sub (gMat, gOff + j));
                    addCols (j + 1))
          in
            addCols 0; fillT (idx + 1, nextT, curT)
          end
      val () = fillT (0, 0, Int64.fromInt 0)
    in
      hacMeat (nT, p, RealArray.vector tArr, aliased, maxLagOpt, "bartlett")
    end

  fun computeCovFromScores (covType : Regression.cov_type, n : int, nEff : int, p : int, rank : int, dfResid : int,
                            dispersion : real, bMat : RealVector.vector, scoreRows : RealVector.vector,
                            weightsOpt : RealVector.vector option, aliased : bool vector,
                            leverage : RealVector.vector) : RealVector.vector =
    case covType of
      Regression.CovClassical => RealVector.map (fn v => dispersion * v) bMat
    | Regression.CovHC0 =>
        let
          val gT = T.fromRealVector ([n, p], scoreRows)
          val meat = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gT, b = gT, beta = 0.0, c = NONE})
        in sandwichFromMeat (p, bMat, meat) end
    | Regression.CovHC1 =>
        let
          val scale = if dfResid > 0 then Real.fromInt nEff / Real.fromInt dfResid else 1.0
          val gT = T.fromRealVector ([n, p], scoreRows)
          val meat = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = scale, a = gT, b = gT, beta = 0.0, c = NONE})
        in sandwichFromMeat (p, bMat, meat) end
    | Regression.CovHC2 =>
        let
          val gScaled = RealVector.tabulate (n * p, fn idx =>
            let val d = 1.0 - RealVector.sub (leverage, idx div p)
            in if d <= 1.0e~12 then 0.0 else RealVector.sub (scoreRows, idx) / Math.sqrt d end)
          val gT = T.fromRealVector ([n, p], gScaled)
          val meat = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gT, b = gT, beta = 0.0, c = NONE})
        in sandwichFromMeat (p, bMat, meat) end
    | Regression.CovHC3 =>
        let
          val gScaled = RealVector.tabulate (n * p, fn idx =>
            let val d = 1.0 - RealVector.sub (leverage, idx div p)
            in if d <= 1.0e~12 then 0.0 else RealVector.sub (scoreRows, idx) / d end)
          val gT = T.fromRealVector ([n, p], gScaled)
          val meat = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gT, b = gT, beta = 0.0, c = NONE})
        in sandwichFromMeat (p, bMat, meat) end
    | Regression.CovHC4 =>
        let
          val rf = Real.fromInt (Int.max (1, rank))
          val nf = Real.fromInt nEff
          val gScaled = RealVector.tabulate (n * p, fn idx =>
            let
              val hi = RealVector.sub (leverage, idx div p)
              val d = 1.0 - hi
            in
              if d <= 1.0e~12 then 0.0
              else RealVector.sub (scoreRows, idx) / Math.pow (d, 0.5 * Real.min (4.0, nf * hi / rf))
            end)
          val gT = T.fromRealVector ([n, p], gScaled)
          val meat = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = gT, b = gT, beta = 0.0, c = NONE})
        in sandwichFromMeat (p, bMat, meat) end
    | Regression.CovHAC {maxLag, kernel} =>
        clipPsd (p, sandwichFromMeat (p, bMat, hacMeat (n, p, scoreRows, aliased, maxLag, kernel)))
    | Regression.CovCluster1 g =>
        let val ids = checkI64Vec ("cluster", n, g)
        in sandwichFromMeat (p, bMat, cluster1Meat (n, nEff, p, scoreRows, ids, weightsOpt, dfResid)) end
    | Regression.CovCluster2 (g1, g2) =>
        let
          val ids1 = checkI64Vec ("cluster1", n, g1)
          val ids2 = checkI64Vec ("cluster2", n, g2)
          val ids12 = cluster2PairIds (n, ids1, ids2)
          val m1 = cluster1Meat (n, nEff, p, scoreRows, ids1, weightsOpt, dfResid)
          val m2 = cluster1Meat (n, nEff, p, scoreRows, ids2, weightsOpt, dfResid)
          val m12 = cluster1Meat (n, nEff, p, scoreRows, ids12, weightsOpt, dfResid)
          val meat = RealVector.tabulate (p * p, fn idx =>
            RealVector.sub (m1, idx) + RealVector.sub (m2, idx) - RealVector.sub (m12, idx))
        in clipPsd (p, sandwichFromMeat (p, bMat, meat)) end
    | Regression.CovDriscollKraay {timeIdx, maxLag} =>
        let val tIds = checkI64Vec ("timeIdx", n, timeIdx)
        in clipPsd (p, sandwichFromMeat (p, bMat, driscollKraayMeat (n, p, scoreRows, aliased, tIds, maxLag))) end

  fun buildCoefRows (p : int, useT : bool, dfResid : int, alpha : real, names : string vector,
                     beta : RealVector.vector, cov : RealVector.vector, aliased : bool vector) : Regression.coef_row vector =
    let
      val crit =
        if useT then
          if dfResid > 0 then Dist.quantile (Dist.StudentT {df = Real.fromInt dfResid}) (1.0 - 0.5 * alpha)
          else 0.0
        else Dist.quantile stdNormal (1.0 - 0.5 * alpha)
    in
      Vector.tabulate (p, fn j =>
        if Vector.sub (aliased, j) then
          {name = Vector.sub (names, j), estimate = 0.0, se = 0.0, stat = 0.0,
           pValue = 1.0, ciLo = 0.0, ciHi = 0.0, aliased = true}
        else
          let
            val est = RealVector.sub (beta, j)
            val vjj = Real.max (0.0, RealVector.sub (cov, j * p + j))
            val se = Math.sqrt vjj
            val stat =
              if se > 0.0 then est / se
              else if Real.== (est, 0.0) then 0.0
              else if est > 0.0 then Real.posInf
              else Real.negInf
            val pVal =
              if not (Real.isFinite stat) then 0.0
              else if useT then
                if dfResid <= 0 then 1.0
                else 2.0 * Dist.sf (Dist.StudentT {df = Real.fromInt dfResid}) (Real.abs stat)
              else 2.0 * Dist.sf stdNormal (Real.abs stat)
          in
            {
              name = Vector.sub (names, j),
              estimate = est,
              se = se,
              stat = stat,
              pValue = clamp (0.0, 1.0, pVal),
              ciLo = est - crit * se,
              ciHi = est + crit * se,
              aliased = false
            }
          end)
    end

  (* ---- Link Functions ---- *)

  fun isUnitIntervalFamily (fam : family) : bool =
    case fam of
      FamBinomial => true
    | FamQuasiBinomial => true
    | FamBeta => true
    | _ => false

  fun resolveLink (fam : family, l : link) : eff_link =
    let
      val el =
        case l of
          LinkCanonical =>
            (case fam of
               FamGaussian => ELIdentity
             | FamBinomial => ELLogit
             | FamQuasiBinomial => ELLogit
             | FamBeta => ELLogit
             | FamPoisson => ELLog
             | FamQuasiPoisson => ELLog
             | FamNegBin _ => ELLog
             | FamGamma => ELInverse
             | FamInverseGaussian => ELInverseSq
             | FamTweedie p => ELPower (1.0 - p)
             | FamZeroInflatedPoisson => ELLog
             | FamZeroInflatedNegBin => ELLog
             | FamHurdlePoisson => ELLog
             | FamHurdleNegBin => ELLog)
        | LinkIdentity => ELIdentity
        | LinkLog => ELLog
        | LinkLogit => ELLogit
        | LinkProbit => ELProbit
        | LinkCloglog => ELCloglog
        | LinkCauchit => ELCauchit
        | LinkInverse => ELInverse
        | LinkInverseSq => ELInverseSq
        | LinkSqrt => ELSqrt
        | LinkPower q =>
            if not (Real.isFinite q) then
              StatsError.fail (StatsError.InvalidConfig, "LinkPower exponent must be finite")
            else if Real.abs q < 1.0e~12 then ELLog
            else ELPower q
      val () =
        case el of
          ELLogit =>
            if not (isUnitIntervalFamily fam) then
              StatsError.fail (StatsError.InvalidConfig, "LinkLogit is only valid for Binomial, QuasiBinomial, or Beta")
            else ()
        | ELProbit =>
            if not (isUnitIntervalFamily fam) then
              StatsError.fail (StatsError.InvalidConfig, "LinkProbit is only valid for Binomial, QuasiBinomial, or Beta")
            else ()
        | ELCloglog =>
            if not (isUnitIntervalFamily fam) then
              StatsError.fail (StatsError.InvalidConfig, "LinkCloglog is only valid for Binomial, QuasiBinomial, or Beta")
            else ()
        | ELCauchit =>
            if not (isUnitIntervalFamily fam) then
              StatsError.fail (StatsError.InvalidConfig, "LinkCauchit is only valid for Binomial, QuasiBinomial, or Beta")
            else ()
        | _ => ()
      val () =
        case fam of
          FamZeroInflatedPoisson =>
            (case el of ELLog => () | ELIdentity => () | ELSqrt => ()
             | _ => StatsError.fail (StatsError.InvalidConfig, "zero-inflated Poisson requires Log, Identity, or Sqrt link"))
        | FamZeroInflatedNegBin =>
            (case el of ELLog => () | ELIdentity => () | ELSqrt => ()
             | _ => StatsError.fail (StatsError.InvalidConfig, "zero-inflated NegBin requires Log, Identity, or Sqrt link"))
        | FamHurdlePoisson =>
            (case el of ELLog => () | ELIdentity => () | ELSqrt => ()
             | _ => StatsError.fail (StatsError.InvalidConfig, "hurdle Poisson requires Log, Identity, or Sqrt link"))
        | FamHurdleNegBin =>
            (case el of ELLog => () | ELIdentity => () | ELSqrt => ()
             | _ => StatsError.fail (StatsError.InvalidConfig, "hurdle NegBin requires Log, Identity, or Sqrt link"))
        | _ => ()
    in
      el
    end

  val linkEta = StatsInternal.linkEta
  val linkInv = StatsInternal.linkInv
  val linkDeriv = StatsInternal.linkDeriv
  val linkSecondDeriv = StatsInternal.linkSecondDeriv

  fun sameEffLink (a : eff_link, b : eff_link) : bool =
    case (a, b) of
      (ELIdentity, ELIdentity) => true
    | (ELLog, ELLog) => true
    | (ELLogit, ELLogit) => true
    | (ELProbit, ELProbit) => true
    | (ELCloglog, ELCloglog) => true
    | (ELCauchit, ELCauchit) => true
    | (ELInverse, ELInverse) => true
    | (ELInverseSq, ELInverseSq) => true
    | (ELSqrt, ELSqrt) => true
    | (ELPower p1, ELPower p2) => Real.== (p1, p2)
    | _ => false

  fun isUnitIntervalLink (el : eff_link) : bool =
    case el of
      ELLogit => true
    | ELProbit => true
    | ELCloglog => true
    | ELCauchit => true
    | _ => false

  fun isBinomialFamily (fam : family) : bool =
    case fam of
      FamBinomial => true
    | FamQuasiBinomial => true
    | _ => false

  (* Tail-exact Binomial link evaluation avoiding 0/0, 1 - 1 = 0 cancellation, and clamping artifacts *)
  fun binomialEval (el : eff_link, eta : real)
    : {mu : real, oneMinusMu : real, logMu : real, log1mMu : real, dmu : real, ratio : real} =
    case el of
      ELLogit =>
        let
          val p = Special.expit eta
          val q = Special.expit (~eta)
          val logP = ~(Special.log1pexp (~eta))
          val logQ = ~(Special.log1pexp eta)
        in
          {mu = p, oneMinusMu = q, logMu = logP, log1mMu = logQ, dmu = p * q, ratio = 1.0}
        end
    | ELProbit =>
        let
          val p = 0.5 * Special.erfc (~eta / sqrt2)
          val q = 0.5 * Special.erfc (eta / sqrt2)
          val logP = Special.logNdtr eta
          val logQ = Special.logNdtr (~eta)
          val dmu = if Real.abs eta > 38.0 then 0.0 else invSqrt2Pi * Math.exp (~0.5 * eta * eta)
          val ratio =
            if eta < ~4.0 then
              (sqrt2OverPi / Special.erfcx (~eta / sqrt2)) / Real.max (1.0e~300, q)
            else if eta > 4.0 then
              (sqrt2OverPi / Special.erfcx (eta / sqrt2)) / Real.max (1.0e~300, p)
            else dmu / Real.max (1.0e~300, p * q)
        in
          {mu = p, oneMinusMu = q, logMu = logP, log1mMu = logQ, dmu = dmu, ratio = ratio}
        end
    | ELCloglog =>
        let
          val e = if eta > 500.0 then Math.exp 500.0
                  else if eta < ~500.0 then 0.0
                  else Math.exp eta
          val logQ = ~e
          val q = if e > 700.0 then 0.0 else Math.exp (~e)
          val p = if eta < ~35.0 then e
                  else ~(Special.expm1 (if e > 700.0 then ~700.0 else ~e))
          val logP = if eta < ~35.0 then eta - 0.5 * e
                     else if e > 40.0 then 0.0
                     else Special.log1mexp e
          val dmu = if eta > 6.5 orelse eta < ~500.0 then 0.0 else Math.exp (eta - e)
          val ratio = if eta < ~35.0 then 1.0
                      else if eta > 40.0 then e
                      else e / (~(Special.expm1 (~e)))
        in
          {mu = p, oneMinusMu = q, logMu = logP, log1mMu = logQ, dmu = dmu, ratio = ratio}
        end
    | ELCauchit =>
        let
          val p = if eta < ~1.0 then Math.atan (~(1.0 / eta)) / Math.pi
                  else 0.5 + Math.atan eta / Math.pi
          val q = if eta > 1.0 then Math.atan (1.0 / eta) / Math.pi
                  else 0.5 - Math.atan eta / Math.pi
          val dmu = 1.0 / (Math.pi * (1.0 + eta * eta))
          val ratio = dmu / Real.max (1.0e~300, p * q)
        in
          {mu = p, oneMinusMu = q,
           logMu = Math.ln (Real.max (1.0e~300, p)),
           log1mMu = Math.ln (Real.max (1.0e~300, q)),
           dmu = dmu, ratio = ratio}
        end
    | _ =>
        let
          val p = clamp (1.0e~15, 1.0 - 1.0e~15, Option.getOpt (linkInv (el, eta), 0.5))
          val q = 1.0 - p
          val dmu = linkDeriv (el, eta, p)
        in
          {mu = p, oneMinusMu = q, logMu = Math.ln p, log1mMu = Math.ln q,
           dmu = dmu, ratio = dmu / Real.max (1.0e~30, p * q)}
        end

  (* ---- Exponential-Dispersion Family Definitions ---- *)

  fun validateFamilyAndData (fam : family, n : int, y : RealVector.vector,
                             trialsOpt : RealVector.vector option,
                             weightsOpt : RealVector.vector option) : unit =
    let
      val () =
        case fam of
          FamNegBin (SOME th) =>
            if not (Real.isFinite th) orelse th <= 0.0 then
              StatsError.fail (StatsError.InvalidDistribution, "NegativeBinomial theta must be finite and > 0")
            else ()
        | FamTweedie p =>
            if not (Real.isFinite p) orelse p <= 1.0 orelse Real.== (p, 2.0) then
              StatsError.fail (StatsError.InvalidDistribution, "Tweedie variance power p must satisfy 1 < p < 2 or p > 2")
            else ()
        | _ => ()
      val () =
        case (fam, trialsOpt) of
          (FamBinomial, _) => ()
        | (FamQuasiBinomial, _) => ()
        | (_, SOME _) =>
            StatsError.fail (StatsError.InvalidConfig, "trials is only supported for FamBinomial and FamQuasiBinomial")
        | (_, NONE) => ()
      val () =
        case weightsOpt of
          NONE => ()
        | SOME wv =>
            let
              fun chk (i, hasPos) =
                if i >= n then
                  if not hasPos then StatsError.fail (StatsError.InvalidInput, "at least one weight must be positive")
                  else ()
                else
                  let val wi = RealVector.sub (wv, i)
                  in
                    if wi < 0.0 then StatsError.fail (StatsError.InvalidInput, "weights must be non-negative")
                    else chk (i + 1, hasPos orelse wi > 0.0)
                  end
            in chk (0, false) end
      val () =
        case trialsOpt of
          NONE => ()
        | SOME tv =>
            let
              fun chk i =
                if i >= n then ()
                else if RealVector.sub (tv, i) <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "trials entries must be strictly positive")
                else chk (i + 1)
            in chk 0 end
      fun checkIntCount (name, yi) =
        if yi < 0.0 orelse Real.abs (yi - Real.realRound yi) > 1.0e~9 then
          StatsError.fail (StatsError.InvalidInput, name ^ " requires non-negative integer counts y")
        else ()
      fun chkY i =
        if i >= n then ()
        else
          let val yi = RealVector.sub (y, i)
          in
            (case fam of
               FamGaussian => ()
             | FamBinomial =>
                 let val mi = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                 in
                   if yi < 0.0 orelse yi > mi + 1.0e~12 then
                     StatsError.fail (StatsError.InvalidInput, "Binomial y must satisfy 0 <= y <= trials")
                   else ()
                 end
             | FamQuasiBinomial =>
                 let val mi = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                 in
                   if yi < 0.0 orelse yi > mi + 1.0e~12 then
                     StatsError.fail (StatsError.InvalidInput, "QuasiBinomial y must satisfy 0 <= y <= trials")
                   else ()
                 end
             | FamPoisson =>
                 if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "Poisson y must be >= 0") else ()
             | FamQuasiPoisson =>
                 if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "QuasiPoisson y must be >= 0") else ()
             | FamNegBin _ =>
                 if yi < 0.0 then StatsError.fail (StatsError.InvalidInput, "NegativeBinomial y must be >= 0") else ()
             | FamGamma =>
                 if yi <= 0.0 then StatsError.fail (StatsError.InvalidInput, "Gamma y must be > 0") else ()
             | FamInverseGaussian =>
                 if yi <= 0.0 then StatsError.fail (StatsError.InvalidInput, "InverseGaussian y must be > 0") else ()
             | FamTweedie p =>
                 if p > 2.0 andalso yi <= 0.0 then
                   StatsError.fail (StatsError.InvalidInput, "Tweedie (p > 2) requires y > 0")
                 else if yi < 0.0 then
                   StatsError.fail (StatsError.InvalidInput, "Tweedie (1 < p < 2) requires y >= 0")
                 else ()
             | FamBeta =>
                 if yi <= 0.0 orelse yi >= 1.0 then
                   StatsError.fail (StatsError.InvalidInput, "Beta regression requires y strictly in (0, 1)")
                 else ()
             | FamZeroInflatedPoisson => checkIntCount ("ZeroInflatedPoisson", yi)
             | FamZeroInflatedNegBin => checkIntCount ("ZeroInflatedNegBin", yi)
             | FamHurdlePoisson => checkIntCount ("HurdlePoisson", yi)
             | FamHurdleNegBin => checkIntCount ("HurdleNegBin", yi));
            chkY (i + 1)
          end
    in
      chkY 0
    end

  fun validMu (fam : family, mu : real) : bool =
    Real.isFinite mu andalso
    (case fam of
       FamGaussian => true
     | FamBinomial => mu > 0.0 andalso mu < 1.0
     | FamQuasiBinomial => mu > 0.0 andalso mu < 1.0
     | FamBeta => mu > 0.0 andalso mu < 1.0
     | _ => mu > 0.0)

  fun varianceFn (fam : family, mu : real) : real =
    case fam of
      FamGaussian => 1.0
    | FamBinomial => Real.max (1.0e~30, mu * (1.0 - mu))
    | FamQuasiBinomial => Real.max (1.0e~30, mu * (1.0 - mu))
    | FamPoisson => Real.max (1.0e~30, mu)
    | FamQuasiPoisson => Real.max (1.0e~30, mu)
    | FamNegBin (SOME th) => Real.max (1.0e~30, mu + mu * mu / th)
    | FamNegBin NONE => Real.max (1.0e~30, mu)
    | FamGamma => Real.max (1.0e~30, mu * mu)
    | FamInverseGaussian => Real.max (1.0e~30, mu * mu * mu)
    | FamTweedie p => Real.max (1.0e~30, Math.pow (mu, p))
    | _ => 1.0

  fun unitDeviance (fam : family, y : real, mu : real, mTrial : real) : real =
    case fam of
      FamGaussian => let val d = y - mu in d * d end
    | FamBinomial =>
        let
          val p = clamp (0.0, 1.0, y / mTrial)
          val t1 = if p <= 0.0 then 0.0 else p * Math.ln (p / mu)
          val t2 = if p >= 1.0 then 0.0 else (1.0 - p) * Math.ln ((1.0 - p) / (1.0 - mu))
        in
          Real.max (0.0, 2.0 * mTrial * (t1 + t2))
        end
    | FamQuasiBinomial =>
        let
          val p = clamp (0.0, 1.0, y / mTrial)
          val t1 = if p <= 0.0 then 0.0 else p * Math.ln (p / mu)
          val t2 = if p >= 1.0 then 0.0 else (1.0 - p) * Math.ln ((1.0 - p) / (1.0 - mu))
        in
          Real.max (0.0, 2.0 * mTrial * (t1 + t2))
        end
    | FamPoisson =>
        let val t1 = if y <= 0.0 then 0.0 else y * Math.ln (y / mu)
        in Real.max (0.0, 2.0 * (t1 - (y - mu))) end
    | FamQuasiPoisson =>
        let val t1 = if y <= 0.0 then 0.0 else y * Math.ln (y / mu)
        in Real.max (0.0, 2.0 * (t1 - (y - mu))) end
    | FamNegBin (SOME th) =>
        let
          val t1 = if y <= 0.0 then 0.0 else y * Math.ln (y / mu)
          val t2 =
            if y >= mu then (y + th) * Special.log1p ((y - mu) / (mu + th))
            else ~((y + th) * Special.log1p ((mu - y) / (y + th)))
        in
          Real.max (0.0, 2.0 * (t1 - t2))
        end
    | FamGamma =>
        let val d = (y - mu) / mu
        in Real.max (0.0, 2.0 * (d - Special.log1p d)) end
    | FamInverseGaussian =>
        let val d = y - mu
        in Real.max (0.0, (d * d) / (mu * mu * y)) end
    | FamTweedie p =>
        let
          val t1 = if y <= 0.0 then 0.0 else Math.pow (y, 2.0 - p) / ((1.0 - p) * (2.0 - p))
          val t2 = if y <= 0.0 then 0.0 else y * Math.pow (mu, 1.0 - p) / (1.0 - p)
          val t3 = Math.pow (mu, 2.0 - p) / (2.0 - p)
        in
          Real.max (0.0, 2.0 * (t1 - t2 + t3))
        end
    | _ => 0.0

  fun unitDevianceEta (fam : family, el : eff_link, y : real, eta : real, mu : real, mTrial : real) : real =
    if isBinomialFamily fam then
      let
        val p = clamp (0.0, 1.0, y / mTrial)
        val b = binomialEval (el, eta)
        val t1 = if p <= 0.0 then 0.0 else p * (Math.ln p - #logMu b)
        val t2 = if p >= 1.0 then 0.0 else (1.0 - p) * (Math.ln (1.0 - p) - #log1mMu b)
      in
        Real.max (0.0, 2.0 * mTrial * (t1 + t2))
      end
    else unitDeviance (fam, y, mu, mTrial)

  (* Tweedie log-density via Dunn-Smyth (2005) series for 1 < p < 2 and Zolotarev integral for p > 2 *)
  fun tweedieLogPdf (p : real, y : real, mu : real, phi : real) : real =
    let
      val theta = Math.pow (mu, 1.0 - p) / (1.0 - p)
      val kappa = Math.pow (mu, 2.0 - p) / (2.0 - p)
      val core = (y * theta - kappa) / phi
    in
      if p < 2.0 then
        if y <= 0.0 then core
        else
          let
            val alpha = (2.0 - p) / (1.0 - p)
            val logZ = ~(alpha) * Math.ln y + alpha * Math.ln (p - 1.0)
                       - (1.0 - alpha) * Math.ln phi - Math.ln (2.0 - p)
            fun logWk k =
              let val fk = Real.fromInt k
              in fk * logZ - Special.lgamma (fk + 1.0) - Special.lgamma (~fk * alpha) end
            val kStarRaw = Math.pow (y, 2.0 - p) / ((2.0 - p) * phi)
            val kStar =
              if not (Real.isFinite kStarRaw) orelse kStarRaw > 1.0e9 then 1000000000
              else Int.max (1, Real.floor kStarRaw)
            val peak = logWk kStar
            fun logSum (a, b) = if a >= b then a + Special.log1p (Math.exp (b - a))
                                else b + Special.log1p (Math.exp (a - b))
            fun walkUp (k, acc) =
              if k > kStar + 2000 then acc
              else
                let val lk = logWk k
                in
                  if lk - acc < ~37.0 andalso k > kStar then acc
                  else walkUp (k + 1, logSum (acc, lk))
                end
            fun walkDown (k, acc) =
              if k < 1 then acc
              else
                let val lk = logWk k
                in
                  if lk - acc < ~37.0 andalso k < kStar then acc
                  else walkDown (k - 1, logSum (acc, lk))
                end
            val logW = walkDown (kStar - 1, walkUp (kStar + 1, peak))
          in
            core - Math.ln y + logW
          end
      else
        let
          val alpha = (p - 2.0) / (p - 1.0)
          val logC = alpha * Math.ln ((p - 1.0) * phi) - Math.ln (phi * (p - 2.0))
          val cPowInvA = Math.exp (logC / alpha)
          val x = y / cPowInvA
          val r = alpha / (1.0 - alpha)
          val logXR = ~(r) * Math.ln x
          fun integrand th =
            if th <= 1.0e~12 orelse th >= Math.pi - 1.0e~12 then 0.0
            else
              let
                val s = Math.sin th
                val logV = r * (Math.ln (Math.sin (alpha * th)) - Math.ln s)
                           + Math.ln (Math.sin ((1.0 - alpha) * th)) - Math.ln s
                val logU = logV + logXR
              in
                if logU > 6.5 orelse logU < ~700.0 then 0.0
                else
                  let val u = Math.exp logU
                  in u * Math.exp (~u) end
              end
          val qRes = Integrate.quad {absTol = 1.0e~12, relTol = 1.0e~12, maxSubdivisions = 200}
                       (integrand, Integrate.Finite 0.0, Integrate.Finite Math.pi)
          val fAlpha = Real.max (1.0e~300, (alpha / (Math.pi * (1.0 - alpha) * x)) * #value qRes)
          val logA = Math.ln fAlpha - logC / alpha
        in
          core + logA
        end
    end

  fun edfLogLik (fam : family, el : eff_link, n : int, y : RealVector.vector,
                 eta : RealVector.vector, mu : RealVector.vector,
                 trialsOpt : RealVector.vector option, weightsOpt : RealVector.vector option,
                 deviance : real, nEff : int) : real =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      fun mAt i = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
    in
      if not (Real.isFinite deviance) then
        (case fam of
           FamQuasiBinomial => nan
         | FamQuasiPoisson => nan
         | FamNegBin NONE => nan
         | _ => Real.negInf)
      else
      case fam of
        FamGaussian =>
          let
            val nf = Real.fromInt nEff
            val sumLogW =
              case weightsOpt of
                NONE => 0.0
              | SOME wv => RealVector.foldl (fn (wi, acc) => if wi > 0.0 then acc + Math.ln wi else acc) 0.0 wv
          in
            if deviance <= 0.0 then Real.posInf
            else 0.5 * (sumLogW - nf * (ln2Pi + 1.0 - Math.ln nf + Math.ln deviance))
          end
      | FamBinomial =>
          let
            fun sumL (i, acc) =
              if i >= n then acc
              else
                let
                  val wi = wAt i
                in
                  if wi <= 0.0 then sumL (i + 1, acc)
                  else
                    let
                      val yi = RealVector.sub (y, i)
                      val mi = mAt i
                      val b = binomialEval (el, RealVector.sub (eta, i))
                      val lcomb = Special.lgamma (mi + 1.0) - Special.lgamma (yi + 1.0) - Special.lgamma (mi - yi + 1.0)
                      val t1 = if yi <= 0.0 then 0.0 else yi * #logMu b
                      val t2 = if mi - yi <= 0.0 then 0.0 else (mi - yi) * #log1mMu b
                    in
                      sumL (i + 1, acc + wi * (lcomb + t1 + t2))
                    end
                end
          in sumL (0, 0.0) end
      | FamQuasiBinomial => nan
      | FamPoisson =>
          let
            fun sumL (i, acc) =
              if i >= n then acc
              else
                let val wi = wAt i
                in
                  if wi <= 0.0 then sumL (i + 1, acc)
                  else
                    let
                      val yi = RealVector.sub (y, i)
                      val mui = RealVector.sub (mu, i)
                      val t1 = if yi <= 0.0 then 0.0 else yi * Math.ln mui
                    in
                      sumL (i + 1, acc + wi * (t1 - mui - Special.lgamma (yi + 1.0)))
                    end
                end
          in sumL (0, 0.0) end
      | FamQuasiPoisson => nan
      | FamNegBin (SOME th) =>
          let
            fun sumL (i, acc) =
              if i >= n then acc
              else
                let val wi = wAt i
                in
                  if wi <= 0.0 then sumL (i + 1, acc)
                  else
                    let
                      val yi = RealVector.sub (y, i)
                      val mui = RealVector.sub (mu, i)
                      val tY = if yi <= 0.0 then 0.0 else yi * Math.ln mui
                      val ll = Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                               + th * Math.ln th + tY - (yi + th) * Math.ln (mui + th)
                    in
                      sumL (i + 1, acc + wi * ll)
                    end
                end
          in sumL (0, 0.0) end
      | FamNegBin NONE => nan
      | FamGamma =>
          let
            val nf = Real.fromInt (Int.max (1, nEff))
            val disp = deviance / nf
          in
            if disp <= 0.0 then Real.posInf
            else
              let
                val nu = 1.0 / disp
                fun sumL (i, acc) =
                  if i >= n then acc
                  else
                    let val wi = wAt i
                    in
                      if wi <= 0.0 then sumL (i + 1, acc)
                      else
                        let
                          val yi = RealVector.sub (y, i)
                          val mui = RealVector.sub (mu, i)
                          val shape = wi * nu
                          val ll = shape * Math.ln (shape * yi / mui) - shape * yi / mui - Special.lgamma shape - Math.ln yi
                        in
                          sumL (i + 1, acc + ll)
                        end
                    end
              in sumL (0, 0.0) end
          end
      | FamInverseGaussian =>
          let
            val nf = Real.fromInt (Int.max (1, nEff))
            val phi = deviance / nf
          in
            if phi <= 0.0 then Real.posInf
            else
              let
                fun sumL (i, acc) =
                  if i >= n then acc
                  else
                    let val wi = wAt i
                    in
                      if wi <= 0.0 then sumL (i + 1, acc)
                      else
                        let
                          val yi = RealVector.sub (y, i)
                          val mui = RealVector.sub (mu, i)
                          val d = yi - mui
                          val ll = ~0.5 * (Math.ln (2.0 * Math.pi * (phi / wi)) + 3.0 * Math.ln yi + (wi * d * d) / (phi * mui * mui * yi))
                        in
                          sumL (i + 1, acc + ll)
                        end
                    end
              in sumL (0, 0.0) end
          end
      | FamTweedie p =>
          let
            val nf = Real.fromInt (Int.max (1, nEff))
            val phi = Real.max (1.0e~12, deviance / nf)
            fun sumL (i, acc) =
              if i >= n then acc
              else
                let val wi = wAt i
                in
                  if wi <= 0.0 then sumL (i + 1, acc)
                  else sumL (i + 1, acc + tweedieLogPdf (p, RealVector.sub (y, i), RealVector.sub (mu, i), phi / wi))
                end
          in sumL (0, 0.0) end
      | _ => nan
    end

  fun initMuVector (fam : family, n : int, y : RealVector.vector, trialsOpt : RealVector.vector option) : RealVector.vector =
    case fam of
      FamGaussian => y
    | FamBinomial =>
        RealVector.tabulate (n, fn i =>
          let val mi = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
          in clamp (1.0e~4, 1.0 - 1.0e~4, (RealVector.sub (y, i) + 0.5) / (mi + 1.0)) end)
    | FamQuasiBinomial =>
        RealVector.tabulate (n, fn i =>
          let val mi = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
          in clamp (1.0e~4, 1.0 - 1.0e~4, (RealVector.sub (y, i) + 0.5) / (mi + 1.0)) end)
    | FamPoisson =>
        let val yMean = RealVector.foldl op + 0.0 y / Real.fromInt n
            val floorVal = Real.max (0.1, 0.1 * yMean)
        in RealVector.map (fn yi => Real.max (yi, floorVal)) y end
    | FamQuasiPoisson =>
        let val yMean = RealVector.foldl op + 0.0 y / Real.fromInt n
            val floorVal = Real.max (0.1, 0.1 * yMean)
        in RealVector.map (fn yi => Real.max (yi, floorVal)) y end
    | FamNegBin _ =>
        let val yMean = RealVector.foldl op + 0.0 y / Real.fromInt n
            val floorVal = Real.max (0.1, 0.1 * yMean)
        in RealVector.map (fn yi => Real.max (yi, floorVal)) y end
    | FamGamma =>
        let val yMean = RealVector.foldl op + 0.0 y / Real.fromInt n
        in RealVector.map (fn yi => Real.max (yi, 0.1 * yMean)) y end
    | FamInverseGaussian =>
        let val yMean = RealVector.foldl op + 0.0 y / Real.fromInt n
        in RealVector.map (fn yi => Real.max (yi, 0.1 * yMean)) y end
    | FamTweedie _ =>
        let
          val yMean = Real.max (0.1, RealVector.foldl op + 0.0 y / Real.fromInt n)
        in RealVector.map (fn yi => Real.max (yi, 0.25 * yMean)) y end
    | _ => y

  (* ---- IRLS Core Engine ---- *)

  type irls_out = {
    beta : RealVector.vector,
    rank : int,
    aliased : bool vector,
    bMat : RealVector.vector,
    leverage : RealVector.vector,
    eta : RealVector.vector,
    mu : RealVector.vector,
    deviance : real,
    pearsonChi2 : real,
    scoreRows : RealVector.vector,
    iterations : int,
    converged : bool
  }

  fun evalEtaMu (fam : family, el : eff_link, n : int, p : int, x : RealVector.vector,
                 offsetOpt : RealVector.vector option, beta : RealVector.vector)
    : (RealVector.vector * RealVector.vector) option =
    let
      val etaArr = RealArray.array (n, 0.0)
      val muArr = RealArray.array (n, 0.0)
      val useBinomExact = isBinomialFamily fam andalso isUnitIntervalLink el
      fun loop i =
        if i >= n then SOME (RealArray.vector etaArr, RealArray.vector muArr)
        else
          let
            val off = i * p
            fun dot (j, acc) =
              if j >= p then acc
              else dot (j + 1, acc + RealVector.sub (x, off + j) * RealVector.sub (beta, j))
            val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
            val et = dot (0, oVal)
          in
            if useBinomExact then
              if not (Real.isFinite et) orelse Real.abs et > 500.0 then NONE
              else
                let
                  val b = binomialEval (el, et)
                  val mStore = clamp (1.0e~300, 1.0 - 2.220446049250313e~16, #mu b)
                in
                  RealArray.update (etaArr, i, et);
                  RealArray.update (muArr, i, mStore);
                  loop (i + 1)
                end
            else
              case linkInv (el, et) of
                NONE => NONE
              | SOME m =>
                  if not (validMu (fam, m)) then NONE
                  else (RealArray.update (etaArr, i, et); RealArray.update (muArr, i, m); loop (i + 1))
          end
    in
      loop 0
    end

  fun computeDevAndScore (fam : family, el : eff_link, n : int, p : int, x : RealVector.vector,
                          y : RealVector.vector, trialsOpt : RealVector.vector option,
                          weightsOpt : RealVector.vector option, eta : RealVector.vector,
                          mu : RealVector.vector, aliased : bool vector)
    : real * real * RealVector.vector * RealVector.vector * real =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      fun mAt i = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
      val scoreRows = RealArray.array (n * p, 0.0)
      val scoreSum = RealArray.array (p, 0.0)
      val isBinom = isBinomialFamily fam
      fun loop (i, devAcc, pearAcc) =
        if i >= n then (devAcc, pearAcc)
        else
          let
            val wi = wAt i
            val yi = RealVector.sub (y, i)
            val mui = RealVector.sub (mu, i)
            val etai = RealVector.sub (eta, i)
            val mi = mAt i
          in
            if wi <= 0.0 then loop (i + 1, devAcc, pearAcc)
            else
              let
                val di = wi * unitDevianceEta (fam, el, yi, etai, mui, mi)
                val (diff, vmu, ratio) =
                  if isBinom then
                    let
                      val pObs = yi / mi
                      val b = binomialEval (el, etai)
                      val d =
                        if pObs >= 1.0 then #oneMinusMu b
                        else if pObs <= 0.0 then ~(#mu b)
                        else pObs - #mu b
                      val v = Real.max (1.0e~300, #mu b * #oneMinusMu b)
                    in
                      (d, v, #ratio b)
                    end
                  else
                    let
                      val v = varianceFn (fam, mui)
                      val r =
                        case (fam, el) of
                          (FamPoisson, ELLog) => 1.0
                        | (FamQuasiPoisson, ELLog) => 1.0
                        | (FamGamma, ELInverse) => ~1.0
                        | (FamInverseGaussian, ELInverseSq) => ~0.5
                        | _ => linkDeriv (el, etai, mui) / v
                    in
                      (yi - mui, v, r)
                    end
                val pear = wi * mi * (diff * diff) / vmu
                val si = wi * mi * diff * ratio
                val rowOff = i * p
                fun updJ j =
                  if j >= p then ()
                  else if Vector.sub (aliased, j) then updJ (j + 1)
                  else
                    let val gij = si * RealVector.sub (x, rowOff + j)
                    in
                      RealArray.update (scoreRows, rowOff + j, gij);
                      RealArray.update (scoreSum, j, RealArray.sub (scoreSum, j) + gij);
                      updJ (j + 1)
                    end
                val () = updJ 0
              in
                loop (i + 1, devAcc + di, pearAcc + pear)
              end
          end
      val (dev, pear) = loop (0, 0.0, 0.0)
      val scoreVec = RealArray.vector scoreSum
      val scoreInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 scoreVec
    in
      (dev, pear, RealArray.vector scoreRows, scoreVec, scoreInf)
    end

  fun runIrls (fam : family, el : eff_link, n : int, p : int, x : RealVector.vector,
               y : RealVector.vector, trialsOpt : RealVector.vector option,
               weightsOpt : RealVector.vector option, offsetOpt : RealVector.vector option,
               maxIter : int, tol : real, initBetaOpt : RealVector.vector option) : irls_out =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      fun mAt i = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
      val isBinom = isBinomialFamily fam
      val sqrtPriorW = RealVector.tabulate (n, fn i => Math.sqrt (wAt i))
      val scoreTarget = Real.min (tol, 1.0e~9)
      val nullInvalidRef = ref false
      val (beta0, eta0, mu0, qr0) =
        case initBetaOpt of
          SOME b =>
            (case evalEtaMu (fam, el, n, p, x, offsetOpt, b) of
               SOME (et, m) =>
                 let
                   val dummySqrtW = RealVector.tabulate (n, fn i =>
                     let
                       val wi = wAt i
                       val mi = mAt i
                       val mui = RealVector.sub (m, i)
                       val etai = RealVector.sub (et, i)
                       val wVal =
                         if isBinom then
                           let val bb = binomialEval (el, etai)
                           in wi * mi * #dmu bb * #ratio bb end
                         else
                           let val dmu = linkDeriv (el, etai, mui)
                               val vmu = varianceFn (fam, mui)
                           in wi * mi * dmu * dmu / vmu end
                     in if wi <= 0.0 orelse not (Real.isFinite wVal) orelse wVal <= 0.0 then 0.0 else Math.sqrt wVal end)
                   val q = solveWeightedQr (n, p, x, y, dummySqrtW)
                 in (b, et, m, q) end
             | NONE => StatsError.fail (StatsError.InvalidInput, "initial beta produces invalid mean"))
        | NONE =>
            if p = 0 then
              let
                val et = RealVector.tabulate (n, fn i => case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i))
                val q = solveWeightedQr (n, 0, x, y, sqrtPriorW)
              in
                case evalEtaMu (fam, el, n, 0, x, offsetOpt, RealVector.fromList []) of
                  SOME (etV, mV) => (RealVector.fromList [], etV, mV, q)
                | NONE =>
                    (nullInvalidRef := true;
                     (RealVector.fromList [], et, RealVector.tabulate (n, fn _ => Real.posInf), q))
              end
            else if (case (fam, el) of (FamGaussian, ELIdentity) => true | _ => false) then
              let
                val ySub = RealVector.tabulate (n, fn i =>
                  RealVector.sub (y, i) - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
                val q = solveWeightedQr (n, p, x, ySub, sqrtPriorW)
                val b = #beta q
                val (et, m) = Option.valOf (evalEtaMu (fam, el, n, p, x, offsetOpt, b))
              in (b, et, m, q) end
            else
              let
                val muInit = initMuVector (fam, n, y, trialsOpt)
                val etaTarget = RealVector.tabulate (n, fn i =>
                  linkEta (el, RealVector.sub (muInit, i))
                  - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
                val qInit = solveWeightedQr (n, p, x, etaTarget, sqrtPriorW)
                val bInit = #beta qInit
              in
                case evalEtaMu (fam, el, n, p, x, offsetOpt, bInit) of
                  SOME (et, m) => (bInit, et, m, qInit)
                | NONE =>
                    let
                      val yMean =
                        let
                          fun s (i, num, den) =
                            if i >= n then num / Real.max (1.0e~30, den)
                            else
                              let val wi = wAt i val mi = mAt i
                              in s (i + 1, num + wi * RealVector.sub (y, i), den + wi * mi) end
                        in s (0, 0.0, 0.0) end
                      val muC =
                        case fam of
                          FamBinomial => clamp (1.0e~3, 1.0 - 1.0e~3, yMean)
                        | FamQuasiBinomial => clamp (1.0e~3, 1.0 - 1.0e~3, yMean)
                        | FamGaussian => yMean
                        | _ => Real.max (1.0e~3, yMean)
                      val etaC = linkEta (el, muC)
                      val etaCVec = RealVector.tabulate (n, fn i =>
                        etaC - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
                      val qC = solveWeightedQr (n, p, x, etaCVec, sqrtPriorW)
                    in
                      case evalEtaMu (fam, el, n, p, x, offsetOpt, #beta qC) of
                        SOME (et, m) => (#beta qC, et, m, qC)
                      | NONE =>
                          let
                            val bZero = RealVector.tabulate (p, fn _ => 0.0)
                          in
                            case evalEtaMu (fam, el, n, p, x, offsetOpt, bZero) of
                              SOME (et, m) => (bZero, et, m, qC)
                            | NONE => StatsError.fail (StatsError.ConvergenceFailure, "failed to initialize valid GLM mean")
                          end
                    end
              end

      fun finalize (beta, eta, mu, qrS : qr_sol, iters, conv) : irls_out =
        if !nullInvalidRef then
          {
            beta = beta,
            rank = #rank qrS,
            aliased = #aliased qrS,
            bMat = #bMat qrS,
            leverage = #leverage qrS,
            eta = eta,
            mu = mu,
            deviance = Real.posInf,
            pearsonChi2 = Real.posInf,
            scoreRows = RealVector.fromList [],
            iterations = iters,
            converged = conv
          }
        else
          let
            val (dev, pear, scRows, _, _) =
              computeDevAndScore (fam, el, n, p, x, y, trialsOpt, weightsOpt, eta, mu, #aliased qrS)
          in
            {
              beta = beta,
              rank = #rank qrS,
              aliased = #aliased qrS,
              bMat = #bMat qrS,
              leverage = #leverage qrS,
              eta = eta,
              mu = mu,
              deviance = dev,
              pearsonChi2 = pear,
              scoreRows = scRows,
              iterations = iters,
              converged = conv
            }
          end

      fun irlsLoop (iter, beta, eta, mu, dev, qrPrev) =
        if p = 0 then finalize (beta, eta, mu, qrPrev, iter, true)
        else
        let
          val (_, _, _, _, scoreInf) =
            computeDevAndScore (fam, el, n, p, x, y, trialsOpt, weightsOpt, eta, mu, #aliased qrPrev)
        in
          if ((case (fam, el) of (FamGaussian, ELIdentity) => true | _ => false) andalso iter >= 1)
             orelse (iter >= 1 andalso scoreInf <= scoreTarget)
          then finalize (beta, eta, mu, qrPrev, iter, true)
          else if iter >= maxIter then
            finalize (beta, eta, mu, qrPrev, iter, scoreInf <= Real.max (tol, 1.0e~8))
          else
            let
              (* Construct IRLS weights sqrt(W) and working response z - offset *)
              val sqrtW = RealVector.tabulate (n, fn i =>
                let
                  val wi = wAt i
                in
                  if wi <= 0.0 then 0.0
                  else
                    let
                      val mi = mAt i
                      val mui = RealVector.sub (mu, i)
                      val etai = RealVector.sub (eta, i)
                      val wVal =
                        if isBinom then
                          let val bb = binomialEval (el, etai)
                          in wi * mi * #dmu bb * #ratio bb end
                        else
                          let
                            val dmu = linkDeriv (el, etai, mui)
                            val vmu = varianceFn (fam, mui)
                          in wi * mi * (dmu * dmu) / vmu end
                    in
                      if Real.isFinite wVal andalso wVal > 0.0 then Math.sqrt wVal else 0.0
                    end
                end)
              val zMinusOff = RealVector.tabulate (n, fn i =>
                let
                  val yi = RealVector.sub (y, i)
                  val mi = mAt i
                  val mui = RealVector.sub (mu, i)
                  val etai = RealVector.sub (eta, i)
                  val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                  val stepZ =
                    if isBinom then
                      let
                        val pObs = yi / mi
                        val bb = binomialEval (el, etai)
                      in
                        case el of
                          ELLogit =>
                            let
                              val pSafe = Real.max (1.0e~300, #mu bb)
                              val qSafe = Real.max (1.0e~300, #oneMinusMu bb)
                            in clamp (~1.0e6, 1.0e6, pObs / pSafe - (1.0 - pObs) / qSafe) end
                        | _ =>
                            let
                              val d =
                                if pObs >= 1.0 then #oneMinusMu bb
                                else if pObs <= 0.0 then ~(#mu bb)
                                else pObs - #mu bb
                              val wBase = #dmu bb * #ratio bb
                            in
                              if wBase <= 1.0e~300 then 0.0
                              else clamp (~1.0e6, 1.0e6, (d * #ratio bb) / wBase)
                            end
                      end
                    else
                      let val dmu = linkDeriv (el, etai, mui)
                      in if Real.abs dmu <= 1.0e~300 then 0.0 else (yi - mui) / dmu end
                in
                  (etai - oVal) + stepZ
                end)
              val qrCand = solveWeightedQr (n, p, x, zMinusOff, sqrtW)
              val betaCand = #beta qrCand
              fun tryStep (kHalve, step) =
                if kHalve > 32 then NONE
                else
                  let
                    val bTry =
                      if Real.== (step, 1.0) then betaCand
                      else RealVector.tabulate (p, fn j =>
                        RealVector.sub (beta, j) + step * (RealVector.sub (betaCand, j) - RealVector.sub (beta, j)))
                  in
                    case evalEtaMu (fam, el, n, p, x, offsetOpt, bTry) of
                      NONE => tryStep (kHalve + 1, 0.5 * step)
                    | SOME (etTry, muTry) =>
                        let
                          val (devTry, _, _, _, scInfTry) =
                            computeDevAndScore (fam, el, n, p, x, y, trialsOpt, weightsOpt, etTry, muTry, #aliased qrCand)
                          val tolDev = 1.0e~12 * (1.0 + Real.abs dev)
                        in
                          if Real.isFinite devTry andalso (devTry <= dev + tolDev orelse scInfTry < 0.9 * scoreInf) then
                            SOME (bTry, etTry, muTry, devTry, scInfTry, qrCand)
                          else
                            tryStep (kHalve + 1, 0.5 * step)
                        end
                  end
            in
              case tryStep (0, 1.0) of
                SOME (bNext, etNext, muNext, devNext, scNext, qrNext) =>
                  let
                    val maxStep = RealVector.foldli (fn (j, b, mx) =>
                      Real.max (mx, Real.abs (b - RealVector.sub (beta, j)))) 0.0 bNext
                    val relDev = Real.abs (dev - devNext) / (0.1 + Real.abs devNext)
                  in
                    if scNext <= scoreTarget andalso (relDev <= tol orelse maxStep <= tol) then
                      finalize (bNext, etNext, muNext, qrNext, iter + 1, true)
                    else
                      irlsLoop (iter + 1, bNext, etNext, muNext, devNext, qrNext)
                  end
              | NONE =>
                  (* Step-halving stalled: check if Fisher score is already converged or try gradient descent step *)
                  if scoreInf <= Real.max (tol, 1.0e~8) then
                    finalize (beta, eta, mu, qrPrev, iter, true)
                  else
                    finalize (beta, eta, mu, qrPrev, iter, false)
            end
        end
      val dev0 =
        if !nullInvalidRef then Real.posInf
        else #1 (computeDevAndScore (fam, el, n, p, x, y, trialsOpt, weightsOpt, eta0, mu0, #aliased qr0))
    in
      irlsLoop (0, beta0, eta0, mu0, dev0, qr0)
    end

  (* ---- Negative Binomial Unknown Theta (MASS::glm.nb) ---- *)

  fun negBinLogLikTheta (n : int, y : RealVector.vector, mu : RealVector.vector,
                         weightsOpt : RealVector.vector option, th : real) : real =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      fun loop (i, acc) =
        if i >= n then acc
        else
          let val wi = wAt i
          in
            if wi <= 0.0 then loop (i + 1, acc)
            else
              let
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu, i)
                val mut = mui + th
                val ll =
                  if yi <= 500.0 andalso Real.abs (yi - Real.fromInt (Real.round yi)) <= 1.0e~12 then
                    let
                      val ky = Real.round yi
                      fun sumPoch (k, s) =
                        if k >= ky then s
                        else sumPoch (k + 1, s + Math.ln ((th + Real.fromInt k) / mut))
                      val tY = if ky = 0 then 0.0 else yi * Math.ln mui - Special.lgamma (yi + 1.0)
                    in
                      sumPoch (0, 0.0) + tY - th * Special.log1p (mui / th)
                    end
                  else
                    let val tY = if yi <= 0.0 then 0.0 else yi * Math.ln mui
                    in Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                       + th * Math.ln th + tY - (yi + th) * Math.ln mut end
              in loop (i + 1, acc + wi * ll) end
          end
    in
      loop (0, 0.0)
    end

  fun fitNegBinTheta (n : int, y : RealVector.vector, mu : RealVector.vector,
                      weightsOpt : RealVector.vector option, thetaInit : real) : real =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      fun scoreAndInfo (th : real) : real * real =
        let
          val useLgammaFallback = ref false
          val () =
            let fun chk i = if i >= n then ()
                  else let val yi = RealVector.sub (y, i)
                       in if yi > 500.0 orelse Real.abs (yi - Real.fromInt (Real.round yi)) > 1.0e~12
                          then useLgammaFallback := true else chk (i + 1) end
            in chk 0 end
          val digTh = if !useLgammaFallback then Special.digamma th else 0.0
          val trigTh = if !useLgammaFallback then Special.trigamma th else 0.0
          fun loop (i, d1, d2) =
            if i >= n then (d1, d2)
            else
              let val wi = wAt i
              in
                if wi <= 0.0 then loop (i + 1, d1, d2)
                else
                  let
                    val yi = RealVector.sub (y, i)
                    val mui = RealVector.sub (mu, i)
                    val mut = mui + th
                    val (g1, g2) =
                      if yi <= 500.0 andalso Real.abs (yi - Real.fromInt (Real.round yi)) <= 1.0e~12 then
                        let
                          val ky = Real.round yi
                          fun sumInv (k, s1, s2) =
                            if k >= ky then (s1, s2)
                            else
                              let val r = 1.0 / (th + Real.fromInt k)
                              in sumInv (k + 1, s1 + r, s2 - r * r) end
                          val (s1, s2) = sumInv (0, 0.0, 0.0)
                          val d1Term = s1 - Special.log1p (mui / th) + (mui - yi) / mut
                          val d2Term = s2 + (mui * mui + yi * th) / (th * mut * mut)
                        in (d1Term, d2Term) end
                      else
                        (Special.digamma (yi + th) - digTh + Math.ln th + 1.0 - Math.ln mut - (yi + th) / mut,
                         Special.trigamma (yi + th) - trigTh + 1.0 / th - 2.0 / mut + (yi + th) / (mut * mut))
                  in
                    loop (i + 1, d1 + wi * g1, d2 + wi * g2)
                  end
              end
        in
          loop (0, 0.0, 0.0)
        end
      val maxEta = Math.ln 1.0e8
      val minEta = Math.ln 1.0e~6
      fun stepEta (iter, eta) =
        if iter >= 40 then Math.exp eta
        else
          let
            val th = Math.exp eta
            val (d1, d2) = scoreAndInfo th
            val gEta = th * d1
          in
            if Real.abs gEta <= 1.0e~11 then th
            else if eta >= maxEta andalso gEta > 0.0 then Math.exp maxEta
            else if eta <= minEta andalso gEta < 0.0 then Math.exp minEta
            else
              let
                val hEta = ~(th * d1 + th * th * d2)
                val delta = if hEta > 1.0e~12 then gEta / hEta else (if gEta > 0.0 then 0.5 else ~0.5)
                val deltaClamped = clamp (~2.0, 2.0, delta)
                val ll0 = negBinLogLikTheta (n, y, mu, weightsOpt, th)
                fun bt (k, s) =
                  if k > 20 then eta
                  else
                    let
                      val eTry = clamp (minEta, maxEta, eta + s * deltaClamped)
                      val llTry = negBinLogLikTheta (n, y, mu, weightsOpt, Math.exp eTry)
                    in
                      if Real.isFinite llTry andalso llTry >= ll0 - 1.0e~12 then eTry
                      else bt (k + 1, 0.5 * s)
                    end
                val etaNext = bt (0, 1.0)
              in
                if Real.abs (etaNext - eta) <= 1.0e~12 then Math.exp etaNext
                else stepEta (iter + 1, etaNext)
              end
          end
    in
      stepEta (0, Math.ln (clamp (1.0e~5, 1.0e6, thetaInit)))
    end

  fun fitNegBinUnknown (el : eff_link, n : int, p : int, x : RealVector.vector,
                        y : RealVector.vector, weightsOpt : RealVector.vector option,
                        offsetOpt : RealVector.vector option, maxIter : int, tol : real)
    : irls_out * real =
    let
      val poisFit = runIrls (FamPoisson, el, n, p, x, y, NONE, weightsOpt, offsetOpt, maxIter, tol, NONE)
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      val thetaMom =
        let
          val mu0 = #mu poisFit
          fun loop (i, num, den) =
            if i >= n then (num, den)
            else
              let
                val wi = wAt i
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu0, i)
                val d = yi - mui
              in
                loop (i + 1, num + wi * mui * mui, den + wi * (d * d - mui))
              end
          val (num, den) = loop (0, 0.0, 0.0)
        in
          if den <= 1.0e~6 then 10.0 else clamp (1.0e~3, 1.0e4, num / den)
        end
      val th0 = fitNegBinTheta (n, y, #mu poisFit, weightsOpt, thetaMom)
      fun outer (iter, betaCur, thCur, irlsCur) =
        let
          val irlsNext = runIrls (FamNegBin (SOME thCur), el, n, p, x, y, NONE, weightsOpt, offsetOpt, maxIter, tol, SOME betaCur)
          val thNext = fitNegBinTheta (n, y, #mu irlsNext, weightsOpt, thCur)
          val llPrev = negBinLogLikTheta (n, y, #mu irlsCur, weightsOpt, thCur)
          val llNext = negBinLogLikTheta (n, y, #mu irlsNext, weightsOpt, thNext)
          val relTh = Real.abs (thNext - thCur) / (1.0 + thNext)
          val relAlpha = Real.abs (1.0 / thNext - 1.0 / thCur) / (1.0 + 1.0 / thNext)
          val relLl = Real.abs (llNext - llPrev) / (1.0 + Real.abs llNext)
          val thConv = relTh <= Real.min (tol, 1.0e~9)
                       orelse (thCur >= 1.0e6 andalso thNext >= 1.0e6 andalso relAlpha <= Real.min (tol, 1.0e~7))
          val outerConv = thConv andalso relLl <= Real.min (tol, 1.0e~9) andalso #converged irlsNext
        in
          if outerConv orelse iter + 1 >= maxIter then
            let
              val irlsFinal = runIrls (FamNegBin (SOME thNext), el, n, p, x, y, NONE, weightsOpt, offsetOpt, maxIter, tol, SOME (#beta irlsNext))
            in
              ({beta = #beta irlsFinal, rank = #rank irlsFinal, aliased = #aliased irlsFinal,
                bMat = #bMat irlsFinal, leverage = #leverage irlsFinal, eta = #eta irlsFinal,
                mu = #mu irlsFinal, deviance = #deviance irlsFinal, pearsonChi2 = #pearsonChi2 irlsFinal,
                scoreRows = #scoreRows irlsFinal, iterations = iter + 1,
                converged = outerConv andalso #converged irlsFinal}, thNext)
            end
          else
            outer (iter + 1, #beta irlsNext, thNext, irlsNext)
        end
    in
      outer (0, #beta poisFit, th0, poisFit)
    end

  (* ---- Beta Regression (Mean-Precision Parameterization) ---- *)

  fun fitBetaGlm (el : eff_link, n : int, p : int, x : RealVector.vector, y : RealVector.vector,
                  weightsOpt : RealVector.vector option, offsetOpt : RealVector.vector option,
                  covType : Regression.cov_type, maxIter : int, tol : real)
    : {beta : RealVector.vector, phi : real, mu : RealVector.vector, eta : RealVector.vector,
       cov : RealVector.vector, aliased : bool vector, rank : int,
       deviance : real, pearsonChi2 : real, logLik : real, iterations : int, converged : bool} =
    let
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      val sqrtW = RealVector.tabulate (n, fn i => Math.sqrt (wAt i))
      val yTrans = RealVector.tabulate (n, fn i =>
        linkEta (el, RealVector.sub (y, i)) - (case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)))
      val qr0 = solveWeightedQr (n, p, x, yTrans, sqrtW)
      val beta0 = #beta qr0
      val rank = #rank qr0
      val aliased = #aliased qr0
      (* MoM initial precision *)
      val phi0 =
        let
          fun loop (i, acc) =
            if i >= n then acc / Real.fromInt n
            else
              let
                val yi = RealVector.sub (y, i)
                val off = i * p
                fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (x, off + j) * RealVector.sub (beta0, j))
                val et = dot (0, case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i))
                val mui = Option.getOpt (linkInv (el, et), yi)
                val d = yi - mui
              in loop (i + 1, acc + d * d) end
          val mse = Real.max (1.0e~4, loop (0, 0.0))
        in clamp (1.0, 1.0e4, 0.25 / mse - 1.0) end

      val yStar = RealVector.map (fn yi => Math.ln (yi / (1.0 - yi))) y
      val ln1mY = RealVector.map (fn yi => Special.log1p (~yi)) y
      val pTot = p + 1

      fun evalBetaObjGrad (params : RealVector.vector) : real * RealVector.vector =
        let
          val etaPhi = clamp (~20.0, 20.0, RealVector.sub (params, p))
          val phi = Math.exp etaPhi
          val lgPhi = Special.lgamma phi
          val digPhi = Special.digamma phi
          val gArr = RealArray.array (pTot, 0.0)
          fun loop (i, llAcc) =
            if i >= n then llAcc
            else
              let val wi = wAt i
              in
                if wi <= 0.0 then loop (i + 1, llAcc)
                else
                  let
                    val off = i * p
                    fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (x, off + j) * RealVector.sub (params, j))
                    val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                    val et = dot (0, oVal)
                    val mui =
                      case linkInv (el, et) of
                        SOME m => clamp (1.0e~12, 1.0 - 1.0e~12, m)
                      | NONE => 0.5
                    val dmu = linkDeriv (el, et, mui)
                    val a = mui * phi
                    val b = (1.0 - mui) * phi
                    val yi = RealVector.sub (y, i)
                    val ysi = RealVector.sub (yStar, i)
                    val l1y = RealVector.sub (ln1mY, i)
                    val ll = lgPhi - Special.lgamma a - Special.lgamma b + (a - 1.0) * Math.ln yi + (b - 1.0) * l1y
                    val muStar = Special.digamma a - Special.digamma b
                    val diffStar = ysi - muStar
                    val gBetaFac = wi * phi * diffStar * dmu
                    fun updJ j =
                      if j >= p then ()
                      else if Vector.sub (aliased, j) then updJ (j + 1)
                      else
                        (RealArray.update (gArr, j, RealArray.sub (gArr, j) - gBetaFac * RealVector.sub (x, off + j));
                         updJ (j + 1))
                    val () = updJ 0
                    val gPhi = wi * (mui * diffStar + l1y - Special.digamma b + digPhi)
                    val () = RealArray.update (gArr, p, RealArray.sub (gArr, p) - phi * gPhi)
                  in
                    loop (i + 1, llAcc + wi * ll)
                  end
              end
          val ll = loop (0, 0.0)
        in
          (~ll, RealArray.vector gArr)
        end

      val initParams = RealVector.tabulate (pTot, fn j => if j < p then RealVector.sub (beta0, j) else Math.ln phi0)
      val lbfgsRes = runLbfgs {
        objective = fn v => #1 (evalBetaObjGrad v),
        grad = fn v => #2 (evalBetaObjGrad v),
        initial = initParams,
        historySize = 10,
        gradTol = Real.min (tol, 1.0e~10),
        stepTol = 1.0e~12,
        maxIter = maxIter
      }

      (* Fisher-scoring / Newton polish on non-aliased parameters *)
      val activeIdx =
        let fun collect (j, acc) = if j >= pTot then Vector.fromList (List.rev acc)
              else if j < p andalso Vector.sub (aliased, j) then collect (j + 1, acc)
              else collect (j + 1, j :: acc)
        in collect (0, []) end
      val na = Vector.length activeIdx

      fun fisherInfoAndScores (params : RealVector.vector) =
        let
          val phi = Math.exp (clamp (~20.0, 20.0, RealVector.sub (params, p)))
          val digPhi = Special.digamma phi
          val trigPhi = Special.trigamma phi
          val infoArr = RealArray.array (pTot * pTot, 0.0)
          val scRows = RealArray.array (n * p, 0.0)
          val scRowsFull = RealArray.array (n * pTot, 0.0)
          fun loop i =
            if i >= n then ()
            else
              let val wi = wAt i
              in
                if wi <= 0.0 then loop (i + 1)
                else
                  let
                    val off = i * p
                    fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (x, off + j) * RealVector.sub (params, j))
                    val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                    val et = dot (0, oVal)
                    val mui = clamp (1.0e~12, 1.0 - 1.0e~12, Option.getOpt (linkInv (el, et), 0.5))
                    val dmu = linkDeriv (el, et, mui)
                    val a = mui * phi
                    val b = (1.0 - mui) * phi
                    val trigA = Special.trigamma a
                    val trigB = Special.trigamma b
                    val v = trigA + trigB
                    val c = phi * (trigA * mui - trigB * (1.0 - mui))
                    val d = trigA * mui * mui + trigB * (1.0 - mui) * (1.0 - mui) - trigPhi
                    val wbb = wi * phi * phi * v * dmu * dmu
                    val wbp = wi * phi * c * dmu
                    val wpp = wi * phi * phi * d
                    val diffStar = RealVector.sub (yStar, i) - (Special.digamma a - Special.digamma b)
                    val sBeta = wi * phi * diffStar * dmu
                    val sEtaPhi = wi * phi * (mui * diffStar + RealVector.sub (ln1mY, i) - Special.digamma b + digPhi)
                    fun updJ j =
                      if j >= p then ()
                      else if Vector.sub (aliased, j) then updJ (j + 1)
                      else
                        let
                          val xij = RealVector.sub (x, off + j)
                          val sj = sBeta * xij
                          val () = RealArray.update (scRows, off + j, sj)
                          val () = RealArray.update (scRowsFull, i * pTot + j, sj)
                          val () = RealArray.update (infoArr, j * pTot + p, RealArray.sub (infoArr, j * pTot + p) + wbp * xij)
                          val () = RealArray.update (infoArr, p * pTot + j, RealArray.sub (infoArr, p * pTot + j) + wbp * xij)
                          fun updK k =
                            if k >= p then ()
                            else if Vector.sub (aliased, k) then updK (k + 1)
                            else
                              (RealArray.update (infoArr, j * pTot + k,
                                 RealArray.sub (infoArr, j * pTot + k) + wbb * xij * RealVector.sub (x, off + k));
                               updK (k + 1))
                        in updK 0; updJ (j + 1) end
                    val () = updJ 0
                    val () = RealArray.update (scRowsFull, i * pTot + p, sEtaPhi)
                    val () = RealArray.update (infoArr, p * pTot + p, RealArray.sub (infoArr, p * pTot + p) + wpp)
                  in
                    loop (i + 1)
                  end
              end
          val () = loop 0
        in
          (RealArray.vector infoArr, RealArray.vector scRows, RealArray.vector scRowsFull)
        end

      fun obsHessBeta (params : RealVector.vector) : RealVector.vector =
        let
          val hArr = RealArray.array (na * na, 0.0)
          fun colLoop k =
            if k >= na then ()
            else
              let
                val j = Vector.sub (activeIdx, k)
                val xj = RealVector.sub (params, j)
                val eps = 1.0e~6 * Real.max (1.0, Real.abs xj)
                val pPlus = RealVector.tabulate (pTot, fn idx => if idx = j then xj + eps else RealVector.sub (params, idx))
                val pMinus = RealVector.tabulate (pTot, fn idx => if idx = j then xj - eps else RealVector.sub (params, idx))
                val gPlus = #2 (evalBetaObjGrad pPlus)
                val gMinus = #2 (evalBetaObjGrad pMinus)
                fun rowLoop m =
                  if m >= na then ()
                  else
                    let val i = Vector.sub (activeIdx, m)
                    in
                      RealArray.update (hArr, m * na + k, (RealVector.sub (gPlus, i) - RealVector.sub (gMinus, i)) / (2.0 * eps));
                      rowLoop (m + 1)
                    end
              in rowLoop 0; colLoop (k + 1) end
          val () = colLoop 0
        in
          RealVector.tabulate (na * na, fn idx =>
            let val r = idx div na val c = idx mod na
            in 0.5 * (RealArray.sub (hArr, r * na + c) + RealArray.sub (hArr, c * na + r)) end)
        end

      val polishMax = Int.min (25, Int.max (0, maxIter - #iterations lbfgsRes))

      fun polish (iter, params) =
        let
          val (nll, grad) = evalBetaObjGrad params
          val gInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 grad
        in
          if gInf <= 1.0e~10 then (params, iter, true)
          else if iter >= polishMax then (params, iter, gInf <= Real.max (tol, 1.0e~8))
          else
            let
              val hAct = obsHessBeta params
              val gAct = RealVector.tabulate (na, fn k => ~(RealVector.sub (grad, Vector.sub (activeIdx, k))))
              val dAct = solveSpdStep (na, hAct, gAct)
              fun bt (k, s) =
                if k > 20 then params
                else
                  let
                    val pArr = RealArray.tabulate (pTot, fn j => RealVector.sub (params, j))
                    fun addA idx =
                      if idx >= na then ()
                      else
                        let val j = Vector.sub (activeIdx, idx)
                        in RealArray.update (pArr, j, RealArray.sub (pArr, j) + s * RealVector.sub (dAct, idx)); addA (idx + 1) end
                    val () = addA 0
                    val pTry = RealArray.vector pArr
                    val (nllTry, gTry) = evalBetaObjGrad pTry
                    val gInfTry = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 gTry
                  in
                    if Real.isFinite nllTry andalso
                       (nllTry <= nll + 1.0e~12 orelse
                        (gInfTry < 0.9 * gInf andalso nllTry <= nll + 1.0e~8 * (1.0 + Real.abs nll))) then pTry
                    else bt (k + 1, 0.5 * s)
                  end
              val pNext = bt (0, 1.0)
            in
              polish (iter + 1, pNext)
            end
        end
      val (finalParams, pIters, conv) = polish (0, #params lbfgsRes)
      val betaFinal = RealVector.tabulate (p, fn j => RealVector.sub (finalParams, j))
      val phiFinal = Math.exp (clamp (~20.0, 20.0, RealVector.sub (finalParams, p)))
      val (nllFinal, _) = evalBetaObjGrad finalParams
      val (infoFull, scRows, scRowsFull) = fisherInfoAndScores finalParams
      val _ = scRowsFull
      val hAct = RealVector.tabulate (na * na, fn idx =>
        let val a = Vector.sub (activeIdx, idx div na) val b = Vector.sub (activeIdx, idx mod na)
        in RealVector.sub (infoFull, a * pTot + b) end)
      val bAct = invertSymPd (na, hAct)
      val bBetaArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun fillI i =
            if i >= na then ()
            else
              let val oi = Vector.sub (activeIdx, i)
              in
                if oi >= p then fillI (i + 1)
                else
                  let
                    fun fillJ j =
                      if j >= na then ()
                      else
                        let val oj = Vector.sub (activeIdx, j)
                        in
                          if oj < p then RealArray.update (bBetaArr, oi * p + oj, RealVector.sub (bAct, i * na + j)) else ();
                          fillJ (j + 1)
                        end
                  in fillJ 0; fillI (i + 1) end
              end
        in fillI 0 end
      val bBeta = RealArray.vector bBetaArr
      val nEff =
        case weightsOpt of
          NONE => n
        | SOME wv => RealVector.foldl (fn (wi, acc) => if wi > 0.0 then acc + 1 else acc) 0 wv
      val dfResid = Int.max (0, nEff - rank - 1)
      val etaVec = RealVector.tabulate (n, fn i =>
        let
          val off = i * p
          fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (x, off + j) * RealVector.sub (betaFinal, j))
        in dot (0, case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)) end)
      val muVec = RealVector.map (fn et => clamp (1.0e~12, 1.0 - 1.0e~12, Option.getOpt (linkInv (el, et), 0.5))) etaVec
      val lev = RealVector.tabulate (n, fn i =>
        let
          val wi = wAt i
          val mui = RealVector.sub (muVec, i)
          val dmu = linkDeriv (el, RealVector.sub (etaVec, i), mui)
          val v = Special.trigamma (mui * phiFinal) + Special.trigamma ((1.0 - mui) * phiFinal)
          val wbb = wi * phiFinal * phiFinal * v * dmu * dmu
          val off = i * p
          fun quad (j, a) =
            if j >= p then a
            else
              let
                val xij = RealVector.sub (x, off + j)
                fun inner (k, b) = if k >= p then b else inner (k + 1, b + RealVector.sub (bBeta, j * p + k) * RealVector.sub (x, off + k))
              in quad (j + 1, a + xij * inner (0, 0.0)) end
        in clamp (0.0, 1.0, wbb * quad (0, 0.0)) end)
      val covBeta = computeCovFromScores (covType, n, nEff, p, rank, dfResid, 1.0, bBeta, scRows, weightsOpt, aliased, lev)
      val pearson =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else
              let
                val wi = wAt i
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (muVec, i)
                val varY = mui * (1.0 - mui) / (1.0 + phiFinal)
                val d = yi - mui
              in loop (i + 1, acc + wi * d * d / Real.max (1.0e~30, varY)) end
        in loop (0, 0.0) end
      val deviance =
        let
          val lgPhi = Special.lgamma phiFinal
          fun loop (i, acc) =
            if i >= n then acc
            else
              let
                val wi = wAt i
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (muVec, i)
                val l1y = RealVector.sub (ln1mY, i)
                val ly = Math.ln yi
                val llSat = lgPhi - Special.lgamma (yi * phiFinal) - Special.lgamma ((1.0 - yi) * phiFinal)
                            + (yi * phiFinal - 1.0) * ly + ((1.0 - yi) * phiFinal - 1.0) * l1y
                val llFit = lgPhi - Special.lgamma (mui * phiFinal) - Special.lgamma ((1.0 - mui) * phiFinal)
                            + (mui * phiFinal - 1.0) * ly + ((1.0 - mui) * phiFinal - 1.0) * l1y
              in loop (i + 1, acc + Real.max (0.0, 2.0 * wi * (llSat - llFit))) end
        in loop (0, 0.0) end
    in
      {
        beta = betaFinal,
        phi = phiFinal,
        mu = muVec,
        eta = etaVec,
        cov = covBeta,
        aliased = aliased,
        rank = rank,
        deviance = deviance,
        pearsonChi2 = pearson,
        logLik = ~nllFinal,
        iterations = #iterations lbfgsRes + pIters,
        converged = conv
      }
    end

  (* ---- Zero-Inflated & Hurdle Models ---- *)

  fun logSumExp (a : real, b : real) : real =
    if a >= b then a + Special.log1p (Math.exp (b - a))
    else b + Special.log1p (Math.exp (a - b))

  fun fitZiOrHurdle (fam : family, el : eff_link, n : int, pCount : int, x : RealVector.vector,
                     pInf : int, xInf : RealVector.vector, y : RealVector.vector,
                     weightsOpt : RealVector.vector option, offsetOpt : RealVector.vector option,
                     covType : Regression.cov_type, maxIter : int, tol : real)
    : {betaAll : RealVector.vector, covAll : RealVector.vector, aliased : bool vector, rank : int,
       mu : RealVector.vector, eta : RealVector.vector, piZero : RealVector.vector,
       theta : real option, logLik : real, nullLogLik : real, deviance : real, nullDeviance : real,
       pearsonChi2 : real, iterations : int, converged : bool} =
    let
      val isNegBin = (case fam of FamZeroInflatedNegBin => true | FamHurdleNegBin => true | _ => false)
      val isHurdle = (case fam of FamHurdlePoisson => true | FamHurdleNegBin => true | _ => false)
      val pBeta = pCount + pInf
      val pOpt = if isNegBin then pBeta + 1 else pBeta
      fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
      val yZero = RealVector.map (fn yi => if yi <= 0.5 then 1.0 else 0.0) y
      val yPosMask = RealVector.map (fn yi => if yi > 0.5 then 1.0 else 0.0) y
      val nPos = RealVector.foldl (fn (m, a) => if m > 0.5 then a + 1 else a) 0 yPosMask
      val () =
        if isHurdle andalso (nPos = 0 orelse nPos = n) then
          StatsError.fail (StatsError.InsufficientData, "hurdle model requires both zero and positive counts")
        else ()

      (* Warm start betaCount via Poisson GLM on all y (ZI) or positive y (Hurdle) *)
      val countInitW =
        if isHurdle then
          SOME (RealVector.tabulate (n, fn i => wAt i * RealVector.sub (yPosMask, i)))
        else weightsOpt
      val countInitFit = runIrls (FamPoisson, el, n, pCount, x, y, NONE, countInitW, offsetOpt, Int.min (50, maxIter), 1.0e~6, NONE)
      val infY = if isHurdle then yPosMask else yZero
      val infInitFit = runIrls (FamBinomial, ELLogit, n, pInf, xInf, infY, NONE, weightsOpt, NONE, Int.min (50, maxIter), 1.0e~6, NONE)

      val aliasedAll = Vector.tabulate (pBeta, fn j =>
        if j < pCount then Vector.sub (#aliased countInitFit, j)
        else Vector.sub (#aliased infInitFit, j - pCount))
      val rank =
        let
          fun cnt (j, a) = if j >= pBeta then a else cnt (j + 1, if Vector.sub (aliasedAll, j) then a else a + 1)
        in cnt (0, 0) end

      fun evalModel (params : RealVector.vector) : real * RealVector.vector * RealVector.vector =
        let
          val th = if isNegBin then Math.exp (clamp (~20.0, 20.0, RealVector.sub (params, pBeta))) else 1.0
          val digTh = if isNegBin then Special.digamma th else 0.0
          val gArr = RealArray.array (pOpt, 0.0)
          val scRows = RealArray.array (n * pBeta, 0.0)
          fun loop (i, llAcc) : real option =
            if i >= n then SOME llAcc
            else
              let val wi = wAt i
              in
                if wi <= 0.0 then loop (i + 1, llAcc)
                else
                  let
                    val yi = RealVector.sub (y, i)
                    val offX = i * pCount
                    fun dotX (j, a) = if j >= pCount then a else dotX (j + 1, a + RealVector.sub (x, offX + j) * RealVector.sub (params, j))
                    val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                    val rawEtC = dotX (0, oVal)
                    val needMu = not isHurdle orelse yi > 0.5
                    val muRes : (real * real) option =
                      if not needMu then SOME (1.0, 0.0)
                      else if sameEffLink (el, ELLog) then
                        let
                          val etC = clamp (~30.0, 30.0, rawEtC)
                          val m = Math.exp etC
                        in SOME (m, m) end
                      else
                        case linkInv (el, rawEtC) of
                          SOME m =>
                            if Real.isFinite m andalso m > 1.0e~12 then
                              SOME (m, linkDeriv (el, rawEtC, m))
                            else NONE
                        | NONE => NONE
                  in
                    case muRes of
                      NONE => NONE
                    | SOME (mui, dmu) =>
                        let
                          val offZ = i * pInf
                          fun dotZ (j, a) = if j >= pInf then a else dotZ (j + 1, a + RealVector.sub (xInf, offZ + j) * RealVector.sub (params, pCount + j))
                          val etI = clamp (~30.0, 30.0, dotZ (0, 0.0))
                          val pi = Special.expit etI
                          val logPi = ~(Special.log1pexp (~etI))
                          val log1mPi = ~(Special.log1pexp etI)

                          val (ll, dEtaC, dEtaI, dLogTh) =
                            if isHurdle then
                              if yi <= 0.5 then
                                (* P(Y=0) = 1 - pi *)
                                (log1mPi, 0.0, ~pi, 0.0)
                              else if not isNegBin then
                                (* Hurdle Poisson positive: log(pi) + y*ln(mu) - mu - lgamma(y+1) - log(1 - exp(-mu)) *)
                                let
                                  val l1me = Special.log1mexp mui
                                  val p0 = safeExp (~mui)
                                  val denom = Real.max (1.0e~30, ~(Special.expm1 (~mui)))
                                  val dMu = (yi / mui - 1.0) - p0 / denom
                                  val llPos = logPi + yi * Math.ln mui - mui - Special.lgamma (yi + 1.0) - l1me
                                in
                                  (llPos, dMu * dmu, 1.0 - pi, 0.0)
                                end
                              else
                                (* Hurdle NegBin positive *)
                                let
                                  val mut = mui + th
                                  val logR = ~(Special.log1p (mui / th))
                                  val r = th / mut
                                  val p0 = Math.exp (th * logR)
                                  val l1mp0 = Special.log1mexp (~(th * logR))
                                  val denom = Real.max (1.0e~30, ~(Special.expm1 (th * logR)))
                                  val logNb = Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                                              + th * Math.ln th + yi * Math.ln mui - (yi + th) * Math.ln mut
                                  val dNbMu = yi / mui - (yi + th) / mut
                                  val dP0Mu = ~(p0 * th / mut)
                                  val dMu = dNbMu + dP0Mu / denom
                                  val dNbTh = Special.digamma (yi + th) - digTh + Math.ln th + 1.0 - Math.ln mut - (yi + th) / mut
                                  val dLogP0Th = logR + 1.0 - r
                                  val dTh = dNbTh + (p0 / denom) * dLogP0Th
                                in
                                  (logPi + logNb - l1mp0, dMu * dmu, 1.0 - pi, th * dTh)
                                end
                            else
                              (* Zero-Inflated models: pi = P(structural zero) *)
                              if not isNegBin then
                                if yi <= 0.5 then
                                  let
                                    val l1 = logPi
                                    val l2 = log1mPi - mui
                                    val lTot = logSumExp (l1, l2)
                                    val w1 = Math.exp (l1 - lTot)
                                    val w2 = 1.0 - w1
                                  in
                                    (lTot, ~w2 * dmu, w1 * (1.0 - pi) - w2 * pi, 0.0)
                                  end
                                else
                                  (log1mPi + yi * Math.ln mui - mui - Special.lgamma (yi + 1.0),
                                   (yi / mui - 1.0) * dmu, ~pi, 0.0)
                              else
                                let
                                  val mut = mui + th
                                  val r = th / mut
                                  val logP0 = th * Math.ln r
                                in
                                  if yi <= 0.5 then
                                    let
                                      val l1 = logPi
                                      val l2 = log1mPi + logP0
                                      val lTot = logSumExp (l1, l2)
                                      val w1 = Math.exp (l1 - lTot)
                                      val w2 = 1.0 - w1
                                      val dLogP0Mu = ~(th / mut)
                                      val dLogP0Th = Math.ln r + 1.0 - r
                                    in
                                      (lTot, w2 * dLogP0Mu * dmu, w1 * (1.0 - pi) - w2 * pi, w2 * th * dLogP0Th)
                                    end
                                  else
                                    let
                                      val logNb = Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                                                  + th * Math.ln th + yi * Math.ln mui - (yi + th) * Math.ln mut
                                      val dNbMu = yi / mui - (yi + th) / mut
                                      val dNbTh = Special.digamma (yi + th) - digTh + Math.ln th + 1.0 - Math.ln mut - (yi + th) / mut
                                    in
                                      (log1mPi + logNb, dNbMu * dmu, ~pi, th * dNbTh)
                                    end
                                end

                          fun updX j =
                            if j >= pCount then ()
                            else if Vector.sub (aliasedAll, j) then updX (j + 1)
                            else
                              let val s = wi * dEtaC * RealVector.sub (x, offX + j)
                              in
                                RealArray.update (gArr, j, RealArray.sub (gArr, j) - s);
                                RealArray.update (scRows, i * pBeta + j, s);
                                updX (j + 1)
                              end
                          fun updZ j =
                            if j >= pInf then ()
                            else if Vector.sub (aliasedAll, pCount + j) then updZ (j + 1)
                            else
                              let val s = wi * dEtaI * RealVector.sub (xInf, offZ + j)
                              in
                                RealArray.update (gArr, pCount + j, RealArray.sub (gArr, pCount + j) - s);
                                RealArray.update (scRows, i * pBeta + pCount + j, s);
                                updZ (j + 1)
                              end
                          val () = (updX 0; updZ 0)
                          val () =
                            if isNegBin then
                              RealArray.update (gArr, pBeta, RealArray.sub (gArr, pBeta) - wi * dLogTh)
                            else ()
                        in
                          loop (i + 1, llAcc + wi * ll)
                        end
                  end
              end
        in
          case loop (0, 0.0) of
            NONE => (Real.posInf, RealVector.tabulate (pOpt, fn _ => 0.0), RealVector.tabulate (n * pBeta, fn _ => 0.0))
          | SOME ll => (~ll, RealArray.vector gArr, RealArray.vector scRows)
        end

      val initVec = RealVector.tabulate (pOpt, fn j =>
        if j < pCount then RealVector.sub (#beta countInitFit, j)
        else if j < pBeta then
          let val v = RealVector.sub (#beta infInitFit, j - pCount)
          in if isHurdle then v else v end
        else Math.ln 2.0)

      val optRes =
        if not isNegBin then
          runLbfgs {
            objective = fn v => #1 (evalModel v),
            grad = fn v => #2 (evalModel v),
            initial = initVec,
            historySize = 12,
            gradTol = Real.min (tol, 1.0e~10),
            stepTol = 1.0e~12,
            maxIter = maxIter
          }
        else
          let
            val loOpt = Vector.tabulate (pOpt, fn j => if j = pBeta then SOME ~12.0 else NONE)
            val hiOpt = Vector.tabulate (pOpt, fn j => if j = pBeta then SOME 12.0 else NONE)
            val res = TensorOptimize.lbfgsB {
              objective = fn t => #1 (evalModel (T.toRealVector t)),
              grad = fn t => T.fromRealVector ([pOpt], #2 (evalModel (T.toRealVector t))),
              initial = T.fromRealVector ([pOpt], initVec),
              lower = loOpt,
              upper = hiOpt,
              historySize = 12,
              gradTol = Real.min (tol, 1.0e~10),
              stepTol = 1.0e~12,
              maxIter = maxIter
            }
          in
            {params = T.toRealVector (#params res), objective = #objective res,
             iterations = #iterations res, converged = #converged res}
          end

      (* Central-difference Hessian of -logLik over active parameters for Newton polish & exact Fisher info *)
      val activeIdx =
        let fun collect (j, acc) = if j >= pOpt then Vector.fromList (List.rev acc)
              else if j < pBeta andalso Vector.sub (aliasedAll, j) then collect (j + 1, acc)
              else collect (j + 1, j :: acc)
        in collect (0, []) end
      val na = Vector.length activeIdx

      fun isThetaBoundActive (params : RealVector.vector, grad : RealVector.vector) : bool =
        if not isNegBin then false
        else
          let
            val lt = RealVector.sub (params, pBeta)
            val gv = RealVector.sub (grad, pBeta)
          in
            (lt >= 11.999 andalso gv <= 0.0) orelse (lt <= ~11.999 andalso gv >= 0.0)
          end

      fun freeIndices (params : RealVector.vector, grad : RealVector.vector) : int vector =
        if not (isThetaBoundActive (params, grad)) then activeIdx
        else Vector.tabulate (na - 1, fn k => Vector.sub (activeIdx, k))

      fun numHessianSub (params : RealVector.vector, idxVec : int vector) : RealVector.vector =
        let
          val m = Vector.length idxVec
          val hArr = RealArray.array (m * m, 0.0)
          fun colLoop k =
            if k >= m then ()
            else
              let
                val j = Vector.sub (idxVec, k)
                val xj = RealVector.sub (params, j)
                val eps = 1.0e~6 * Real.max (1.0, Real.abs xj)
                val pPlus = RealVector.tabulate (pOpt, fn idx => if idx = j then xj + eps else RealVector.sub (params, idx))
                val pMinus = RealVector.tabulate (pOpt, fn idx => if idx = j then xj - eps else RealVector.sub (params, idx))
                val gPlus = #2 (evalModel pPlus)
                val gMinus = #2 (evalModel pMinus)
                fun rowLoop r =
                  if r >= m then ()
                  else
                    let
                      val i = Vector.sub (idxVec, r)
                      val v = (RealVector.sub (gPlus, i) - RealVector.sub (gMinus, i)) / (2.0 * eps)
                    in
                      RealArray.update (hArr, r * m + k, v);
                      rowLoop (r + 1)
                    end
              in rowLoop 0; colLoop (k + 1) end
          val () = colLoop 0
        in
          RealVector.tabulate (m * m, fn idx =>
            let val r = idx div m val c = idx mod m
            in 0.5 * (RealArray.sub (hArr, r * m + c) + RealArray.sub (hArr, c * m + r)) end)
        end

      fun kktGradInf (params : RealVector.vector, grad : RealVector.vector) : real =
        RealVector.foldli (fn (j, v, mx) =>
          if isNegBin andalso j = pBeta andalso isThetaBoundActive (params, grad) then mx
          else Real.max (mx, Real.abs v)) 0.0 grad

      val polishMax = Int.min (20, Int.max (0, maxIter - #iterations optRes))

      fun polish (iter, params) =
        let
          val (nll, grad, _) = evalModel params
          val gInf = kktGradInf (params, grad)
        in
          if gInf <= 1.0e~10 then (params, iter, true)
          else if iter >= polishMax then (params, iter, gInf <= Real.max (tol, 1.0e~8))
          else
            let
              val fIdx = freeIndices (params, grad)
              val nf = Vector.length fIdx
              val hAct = numHessianSub (params, fIdx)
              val gAct = RealVector.tabulate (nf, fn k => ~(RealVector.sub (grad, Vector.sub (fIdx, k))))
              val dAct = solveSpdStep (nf, hAct, gAct)
              fun bt (k, s) =
                if k > 20 then params
                else
                  let
                    val pArr = RealArray.tabulate (pOpt, fn j => RealVector.sub (params, j))
                    fun addA idx =
                      if idx >= nf then ()
                      else
                        let val j = Vector.sub (fIdx, idx)
                        in RealArray.update (pArr, j, RealArray.sub (pArr, j) + s * RealVector.sub (dAct, idx)); addA (idx + 1) end
                    val () = addA 0
                    val () =
                      if isNegBin then
                        RealArray.update (pArr, pBeta, clamp (~12.0, 12.0, RealArray.sub (pArr, pBeta)))
                      else ()
                    val pTry = RealArray.vector pArr
                    val (nllTry, gTry, _) = evalModel pTry
                    val gInfTry = kktGradInf (pTry, gTry)
                  in
                    if Real.isFinite nllTry andalso
                       (nllTry <= nll + 1.0e~12 orelse
                        (gInfTry < 0.9 * gInf andalso nllTry <= nll + 1.0e~8 * (1.0 + Real.abs nll))) then pTry
                    else bt (k + 1, 0.5 * s)
                  end
              val pNext = bt (0, 1.0)
            in
              polish (iter + 1, pNext)
            end
        end

      val (finalParams, pIters, conv) = polish (0, #params optRes)
      val (nllFinal, gFinal, scRows) = evalModel finalParams
      val fIdxFinal = freeIndices (finalParams, gFinal)
      val nfFinal = Vector.length fIdxFinal
      val hAct = numHessianSub (finalParams, fIdxFinal)
      val bAct = invertSymPd (nfFinal, hAct)
      val bBetaArr = RealArray.array (pBeta * pBeta, 0.0)
      val () =
        let
          fun fillI i =
            if i >= nfFinal then ()
            else
              let val oi = Vector.sub (fIdxFinal, i)
              in
                if oi >= pBeta then fillI (i + 1)
                else
                  let
                    fun fillJ j =
                      if j >= nfFinal then ()
                      else
                        let val oj = Vector.sub (fIdxFinal, j)
                        in
                          if oj < pBeta then RealArray.update (bBetaArr, oi * pBeta + oj, RealVector.sub (bAct, i * nfFinal + j)) else ();
                          fillJ (j + 1)
                        end
                  in fillJ 0; fillI (i + 1) end
              end
        in fillI 0 end
      val bBeta = RealArray.vector bBetaArr
      val betaAll = RealVector.tabulate (pBeta, fn j => RealVector.sub (finalParams, j))
      val thFinal = if isNegBin then SOME (Math.exp (clamp (~15.0, 15.0, RealVector.sub (finalParams, pBeta)))) else NONE
      val nEff =
        case weightsOpt of
          NONE => n
        | SOME wv => RealVector.foldl (fn (wi, acc) => if wi > 0.0 then acc + 1 else acc) 0 wv
      val dfResid = Int.max (0, nEff - rank - (if isNegBin then 1 else 0))
      val levZero = RealVector.tabulate (n, fn _ => 0.0)
      val covAll = computeCovFromScores (covType, n, nEff, pBeta, rank, dfResid, 1.0, bBeta, scRows, weightsOpt, aliasedAll, levZero)

      val etaCount = RealVector.tabulate (n, fn i =>
        let
          val offX = i * pCount
          fun dotX (j, a) = if j >= pCount then a else dotX (j + 1, a + RealVector.sub (x, offX + j) * RealVector.sub (betaAll, j))
        in dotX (0, case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)) end)
      val piVec = RealVector.tabulate (n, fn i =>
        let
          val offZ = i * pInf
          fun dotZ (j, a) = if j >= pInf then a else dotZ (j + 1, a + RealVector.sub (xInf, offZ + j) * RealVector.sub (betaAll, pCount + j))
        in Special.expit (dotZ (0, 0.0)) end)
      val muCount = RealVector.map (fn et => Real.max (1.0e~12, Option.getOpt (linkInv (el, et), 1.0e~12))) etaCount
      val (muObs, pearson) =
        let
          val muArr = RealArray.array (n, 0.0)
          fun loop (i, pAcc) =
            if i >= n then pAcc
            else
              let
                val wi = wAt i
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (muCount, i)
                val pii = RealVector.sub (piVec, i)
                val (meanY, varY) =
                  if isHurdle then
                    if not isNegBin then
                      let
                        val denom = Real.max (1.0e~30, ~(Special.expm1 (~mui)))
                        val ey = pii * mui / denom
                        val vy = Real.max (1.0e~30, ey * (1.0 + mui - ey))
                      in (ey, vy) end
                    else
                      let
                        val th = Option.valOf thFinal
                        val p0 = Math.pow (th / (mui + th), th)
                        val denom = Real.max (1.0e~30, 1.0 - p0)
                        val ey = pii * mui / denom
                        val ey2 = pii * (mui + mui * mui * (1.0 + 1.0 / th)) / denom
                        val vy = Real.max (1.0e~30, ey2 - ey * ey)
                      in (ey, vy) end
                  else
                    if not isNegBin then
                      let
                        val ey = (1.0 - pii) * mui
                        val vy = Real.max (1.0e~30, ey * (1.0 + pii * mui))
                      in (ey, vy) end
                    else
                      let
                        val th = Option.valOf thFinal
                        val ey = (1.0 - pii) * mui
                        val vy = Real.max (1.0e~30, ey * (1.0 + pii * mui + mui / th))
                      in (ey, vy) end
                val d = yi - meanY
              in
                RealArray.update (muArr, i, meanY);
                loop (i + 1, pAcc + wi * d * d / varY)
              end
          val pear = loop (0, 0.0)
        in
          (RealArray.vector muArr, pear)
        end

      (* Null model log-likelihood (empirical marginal mean/zero proportion) *)
      val nullLogLik =
        let
          fun evalNull (b0, g0, lnTh0) =
            let
              val th = Math.exp lnTh0
              val logPi = ~(Special.log1pexp (~g0))
              val log1mPi = ~(Special.log1pexp g0)
              fun loop (i, acc) =
                if i >= n then acc
                else
                  let val wi = wAt i
                  in
                    if wi <= 0.0 then loop (i + 1, acc)
                    else
                      let
                        val yi = RealVector.sub (y, i)
                        val oVal = case offsetOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                        val etN = b0 + oVal
                      in
                        case linkInv (el, etN) of
                          NONE => Real.negInf
                        | SOME mui =>
                            if mui <= 0.0 then Real.negInf
                            else
                              let
                                val ll =
                                  if isHurdle then
                                    if yi <= 0.5 then log1mPi
                                    else if not isNegBin then
                                      logPi + yi * Math.ln mui - mui - Special.lgamma (yi + 1.0) - Special.log1mexp mui
                                    else
                                      let val logR = ~(Special.log1p (mui / th))
                                      in logPi + Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                                         + th * Math.ln th + yi * Math.ln mui - (yi + th) * Math.ln (mui + th)
                                         - Special.log1mexp (~(th * logR)) end
                                  else
                                    if not isNegBin then
                                      if yi <= 0.5 then logSumExp (logPi, log1mPi - mui)
                                      else log1mPi + yi * Math.ln mui - mui - Special.lgamma (yi + 1.0)
                                    else
                                      let val logR = ~(Special.log1p (mui / th))
                                      in
                                        if yi <= 0.5 then logSumExp (logPi, log1mPi + th * logR)
                                        else log1mPi + Special.lgamma (yi + th) - Special.lgamma th - Special.lgamma (yi + 1.0)
                                             + th * Math.ln th + yi * Math.ln mui - (yi + th) * Math.ln (mui + th)
                                      end
                              in loop (i + 1, acc + wi * ll) end
                      end
                  end
              val totalLl = loop (0, 0.0)
            in if Real.isFinite totalLl then ~totalLl else 1.0e30 end
          val b0Init =
            case el of
              ELLog => 0.0
            | ELIdentity => 1.0
            | ELSqrt => 1.0
            | _ => 0.0
          val nullOpt = runNelderMead {
            objective = fn v =>
              if isNegBin then evalNull (RealVector.sub (v, 0), RealVector.sub (v, 1), clamp (~10.0, 10.0, RealVector.sub (v, 2)))
              else evalNull (RealVector.sub (v, 0), RealVector.sub (v, 1), 0.0),
            initial = if isNegBin then RealVector.fromList [b0Init, 0.0, 0.5] else RealVector.fromList [b0Init, 0.0],
            step = if isNegBin then RealVector.fromList [0.5, 0.5, 0.5] else RealVector.fromList [0.5, 0.5],
            tol = 1.0e~8,
            maxIter = 400
          }
        in ~(#objective nullOpt) end
    in
      {
        betaAll = betaAll,
        covAll = covAll,
        aliased = aliasedAll,
        rank = rank,
        mu = muObs,
        eta = etaCount,
        piZero = piVec,
        theta = thFinal,
        logLik = ~nllFinal,
        nullLogLik = nullLogLik,
        deviance = 2.0 * nllFinal,
        nullDeviance = ~2.0 * nullLogLik,
        pearsonChi2 = pearson,
        iterations = #iterations optRes + pIters,
        converged = conv
      }
    end

  (* ---- Public GLM Fit ---- *)

  fun fit {family, link, x, y, trials, weights, offset, xInflate, featureNames, covType, maxIter, tol, alpha} : glm_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ("alpha", alpha)
        val () = checkTolMaxIter (tol, maxIter)
        val (n, pCount, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val trialsOpt = checkOptVec ("trials", n, trials)
        val weightsOpt = checkOptVec ("weights", n, weights)
        val offsetOpt = checkOptVec ("offset", n, offset)
        val () = validateFamilyAndData (family, n, yv, trialsOpt, weightsOpt)
        val el = resolveLink (family, link)
        val nEff =
          case weightsOpt of
            NONE => n
          | SOME wv => RealVector.foldl (fn (wi, acc) => if wi > 0.0 then acc + 1 else acc) 0 wv
        val isZiHurdle =
          case family of
            FamZeroInflatedPoisson => true
          | FamZeroInflatedNegBin => true
          | FamHurdlePoisson => true
          | FamHurdleNegBin => true
          | _ => false
      in
        if isZiHurdle then
          let
            val (pInf, xInfVec) =
              case xInflate of
                NONE => (1, RealVector.tabulate (n, fn _ => 1.0))
              | SOME xi =>
                  let
                    val (ri, ci) =
                      case T.shape xi of
                        [r, c] => (r, c)
                      | _ => StatsError.fail (StatsError.ShapeMismatch, "xInflate must be a 2-D [n, pInf] tensor")
                    val () =
                      if ri <> n orelse ci <= 0 then
                        StatsError.fail (StatsError.ShapeMismatch, "xInflate row count must match n and have >= 1 column")
                      else if ci > #maxFeatures lim then
                        StatsError.fail (StatsError.LimitExceeded, "xInflate columns exceed maxFeatures limit")
                      else ()
                    val xiv = T.toRealVector xi
                    val () = checkFiniteVec ("xInflate", xiv)
                  in (ci, xiv) end
            val res = fitZiOrHurdle (family, el, n, pCount, xv, pInf, xInfVec, yv, weightsOpt, offsetOpt, covType, maxIter, tol)
            val pTotal = pCount + pInf
            val allNames = Vector.tabulate (pTotal, fn j =>
              if j < pCount then Vector.sub (fNames, j)
              else "inflate_" ^ Int.toString (j - pCount))
            val isNb = case family of FamZeroInflatedNegBin => true | FamHurdleNegBin => true | _ => false
            val kParam = #rank res + (if isNb then 1 else 0)
            val kf = Real.fromInt kParam
            val nf = Real.fromInt nEff
            val ll = #logLik res
            val aic = ~2.0 * ll + 2.0 * kf
            val aicc = if nEff - kParam - 1 > 0 then aic + 2.0 * kf * (kf + 1.0) / Real.fromInt (nEff - kParam - 1) else Real.posInf
            val bic = ~2.0 * ll + Math.ln nf * kf
            val hasInt = hasConstantCol (n, pCount, xv, Vector.tabulate (pCount, fn j => Vector.sub (#aliased res, j)), weightsOpt)
          in
            {
              family = family,
              effLink = el,
              n = n,
              nEff = nEff,
              pCount = pCount,
              pInf = pInf,
              pTotal = pTotal,
              rank = #rank res,
              hasIntercept = hasInt,
              x = xv,
              xInf = SOME xInfVec,
              y = yv,
              trials = trialsOpt,
              weights = weightsOpt,
              offset = offsetOpt,
              featureNames = fNames,
              allNames = allNames,
              beta = #betaAll res,
              aliased = #aliased res,
              cov = #covAll res,
              covType = covType,
              mu = #mu res,
              eta = #eta res,
              piZero = SOME (#piZero res),
              theta = #theta res,
              dispersion = 1.0,
              deviance = #deviance res,
              nullDeviance = #nullDeviance res,
              pearsonChi2 = #pearsonChi2 res,
              logLik = ll,
              nullLogLik = #nullLogLik res,
              aic = aic,
              aicc = aicc,
              bic = bic,
              iterations = #iterations res,
              converged = #converged res,
              alpha = alpha,
              tol = tol,
              maxIter = maxIter
            }
          end
        else if (case family of FamBeta => true | _ => false) then
          let
            val () =
              case xInflate of
                SOME _ => StatsError.fail (StatsError.InvalidConfig, "xInflate is only valid for zero-inflated and hurdle families")
              | NONE => ()
            val res = fitBetaGlm (el, n, pCount, xv, yv, weightsOpt, offsetOpt, covType, maxIter, tol)
            val hasInt = hasConstantCol (n, pCount, xv, #aliased res, weightsOpt)
            val nullBetaFit =
              let val xOne = RealVector.tabulate (n, fn _ => 1.0)
              in fitBetaGlm (el, n, 1, xOne, yv, weightsOpt, offsetOpt, Regression.CovClassical, Int.max (100, maxIter), tol) end
            val kParam = #rank res + 1
            val kf = Real.fromInt kParam
            val nf = Real.fromInt nEff
            val ll = #logLik res
            val aic = ~2.0 * ll + 2.0 * kf
            val aicc = if nEff - kParam - 1 > 0 then aic + 2.0 * kf * (kf + 1.0) / Real.fromInt (nEff - kParam - 1) else Real.posInf
            val bic = ~2.0 * ll + Math.ln nf * kf
          in
            {
              family = family,
              effLink = el,
              n = n,
              nEff = nEff,
              pCount = pCount,
              pInf = 0,
              pTotal = pCount,
              rank = #rank res,
              hasIntercept = hasInt,
              x = xv,
              xInf = NONE,
              y = yv,
              trials = NONE,
              weights = weightsOpt,
              offset = offsetOpt,
              featureNames = fNames,
              allNames = fNames,
              beta = #beta res,
              aliased = #aliased res,
              cov = #cov res,
              covType = covType,
              mu = #mu res,
              eta = #eta res,
              piZero = NONE,
              theta = SOME (#phi res),
              dispersion = 1.0,
              deviance = #deviance res,
              nullDeviance = #deviance nullBetaFit,
              pearsonChi2 = #pearsonChi2 res,
              logLik = ll,
              nullLogLik = #logLik nullBetaFit,
              aic = aic,
              aicc = aicc,
              bic = bic,
              iterations = #iterations res,
              converged = #converged res,
              alpha = alpha,
              tol = tol,
              maxIter = maxIter
            }
          end
        else
          let
            val () =
              case xInflate of
                SOME _ => StatsError.fail (StatsError.InvalidConfig, "xInflate is only valid for zero-inflated and hurdle families")
              | NONE => ()
            val (irlsRes, effFam, thetaOut) =
              case family of
                FamNegBin NONE =>
                  let val (ir, th) = fitNegBinUnknown (el, n, pCount, xv, yv, weightsOpt, offsetOpt, maxIter, tol)
                  in (ir, FamNegBin (SOME th), SOME th) end
              | FamNegBin (SOME th) =>
                  (runIrls (family, el, n, pCount, xv, yv, trialsOpt, weightsOpt, offsetOpt, maxIter, tol, NONE),
                   family, SOME th)
              | _ =>
                  (runIrls (family, el, n, pCount, xv, yv, trialsOpt, weightsOpt, offsetOpt, maxIter, tol, NONE),
                   family, NONE)
            val rank = #rank irlsRes
            val dfResid = Int.max (0, nEff - rank)
            val dispFixed =
              case effFam of
                FamBinomial => true
              | FamPoisson => true
              | FamNegBin _ => true
              | _ => false
            val dispersion =
              if dispFixed then 1.0
              else if dfResid > 0 then #pearsonChi2 irlsRes / Real.fromInt dfResid
              else 1.0
            val cov = computeCovFromScores (covType, n, nEff, pCount, rank, dfResid, dispersion,
                                            #bMat irlsRes, #scoreRows irlsRes, weightsOpt, #aliased irlsRes, #leverage irlsRes)
            val hasInt = hasConstantCol (n, pCount, xv, #aliased irlsRes, weightsOpt)
            val (nullDev, nullLl) =
              let
                val (nX, nP) =
                  if hasInt then (RealVector.tabulate (n, fn _ => 1.0), 1)
                  else (RealVector.fromList [], 0)
                val nullIrls = runIrls (effFam, el, n, nP, nX, yv, trialsOpt, weightsOpt, offsetOpt, Int.max (100, maxIter), tol, NONE)
              in
                (#deviance nullIrls,
                 edfLogLik (effFam, el, n, yv, #eta nullIrls, #mu nullIrls, trialsOpt, weightsOpt, #deviance nullIrls, nEff))
              end
            val ll = edfLogLik (effFam, el, n, yv, #eta irlsRes, #mu irlsRes, trialsOpt, weightsOpt, #deviance irlsRes, nEff)
            val extraParams =
              case family of
                FamGaussian => 1
              | FamGamma => 1
              | FamInverseGaussian => 1
              | FamTweedie _ => 1
              | FamNegBin NONE => 1
              | _ => 0
            val kParam = rank + extraParams
            val kf = Real.fromInt kParam
            val nf = Real.fromInt nEff
            val aic = if Real.isFinite ll then ~2.0 * ll + 2.0 * kf else nan
            val aicc =
              if not (Real.isFinite aic) then nan
              else if nEff - kParam - 1 > 0 then aic + 2.0 * kf * (kf + 1.0) / Real.fromInt (nEff - kParam - 1)
              else Real.posInf
            val bic = if Real.isFinite ll then ~2.0 * ll + Math.ln nf * kf else nan
          in
            {
              family = family,
              effLink = el,
              n = n,
              nEff = nEff,
              pCount = pCount,
              pInf = 0,
              pTotal = pCount,
              rank = rank,
              hasIntercept = hasInt,
              x = xv,
              xInf = NONE,
              y = yv,
              trials = trialsOpt,
              weights = weightsOpt,
              offset = offsetOpt,
              featureNames = fNames,
              allNames = fNames,
              beta = #beta irlsRes,
              aliased = #aliased irlsRes,
              cov = cov,
              covType = covType,
              mu = #mu irlsRes,
              eta = #eta irlsRes,
              piZero = NONE,
              theta = thetaOut,
              dispersion = dispersion,
              deviance = #deviance irlsRes,
              nullDeviance = nullDev,
              pearsonChi2 = #pearsonChi2 irlsRes,
              logLik = ll,
              nullLogLik = nullLl,
              aic = aic,
              aicc = aicc,
              bic = bic,
              iterations = #iterations irlsRes,
              converged = #converged irlsRes,
              alpha = alpha,
              tol = tol,
              maxIter = maxIter
            }
          end
      end)

  fun usesTDist (fam : family) : bool =
    case fam of
      FamGaussian => true
    | FamQuasiBinomial => true
    | FamQuasiPoisson => true
    | FamGamma => true
    | FamInverseGaussian => true
    | FamTweedie _ => true
    | _ => false

  fun coefTable (fit : glm_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val extra =
          case #family fit of
            FamBeta => 1
          | FamZeroInflatedNegBin => 1
          | FamHurdleNegBin => 1
          | _ => 0
        val dfResid = Int.max (0, #nEff fit - #rank fit - extra)
      in
        buildCoefRows (#pTotal fit, usesTDist (#family fit), dfResid, #alpha fit,
                       #allNames fit, #beta fit, #cov fit, #aliased fit)
      end)

  fun summary (fit : glm_fit) =
    translateBoundary (fn () =>
      let
        val nEff = #nEff fit
        val extra =
          case #family fit of
            FamBeta => 1
          | FamZeroInflatedNegBin => 1
          | FamHurdleNegBin => 1
          | _ => 0
        val dfNull = if #hasIntercept fit then Int.max (0, nEff - 1) else nEff
        val dfResid = Int.max (0, nEff - #rank fit - extra)
        val ll = #logLik fit
        val ll0 = #nullLogLik fit
        val mcfadden =
          if Real.isFinite ll andalso Real.isFinite ll0 andalso Real.abs ll0 > 1.0e~30 then
            1.0 - ll / ll0
          else nan
        val nagelkerke =
          if Real.isFinite ll andalso Real.isFinite ll0 andalso Real.abs ll0 > 1.0e~30 then
            let
              val nf = Real.fromInt nEff
              val a1 = 2.0 * (ll0 - ll) / nf
              val a0 = 2.0 * ll0 / nf
            in
              if a1 > 700.0 orelse a0 > 700.0 then nan
              else
                let
                  val num = ~(Special.expm1 a1)
                  val den = ~(Special.expm1 a0)
                in
                  if Real.abs den > 1.0e~30 then num / den else nan
                end
            end
          else nan
      in
        {
          n = #n fit,
          dfNull = dfNull,
          dfResid = dfResid,
          deviance = #deviance fit,
          nullDeviance = #nullDeviance fit,
          pearsonChi2 = #pearsonChi2 fit,
          dispersion = #dispersion fit,
          theta = #theta fit,
          logLik = ll,
          aic = #aic fit,
          aicc = #aicc fit,
          bic = #bic fit,
          pseudoR2McFadden = mcfadden,
          pseudoR2Nagelkerke = nagelkerke,
          iterations = #iterations fit,
          converged = #converged fit
        }
      end)

  (* ---- Profile Likelihood Confidence Intervals ---- *)

  fun profileCi {paramIdx : int, alpha : real} (fit : glm_fit) : real * real =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ("alpha", alpha)
        val pTot = #pTotal fit
        val () =
          if paramIdx < 0 orelse paramIdx >= pTot then
            StatsError.fail (StatsError.InvalidConfig, "paramIdx out of range")
          else if Vector.sub (#aliased fit, paramIdx) then
            StatsError.fail (StatsError.RankDeficient, "cannot compute profile CI for aliased parameter")
          else ()
        val () =
          case #family fit of
            FamZeroInflatedPoisson =>
              StatsError.fail (StatsError.UnsupportedOperation, "profileCi is not supported for zero-inflated models; use Wald CIs from coefTable")
          | FamZeroInflatedNegBin =>
              StatsError.fail (StatsError.UnsupportedOperation, "profileCi is not supported for zero-inflated models; use Wald CIs from coefTable")
          | FamHurdlePoisson =>
              StatsError.fail (StatsError.UnsupportedOperation, "profileCi is not supported for hurdle models; use Wald CIs from coefTable")
          | FamHurdleNegBin =>
              StatsError.fail (StatsError.UnsupportedOperation, "profileCi is not supported for hurdle models; use Wald CIs from coefTable")
          | FamBeta =>
              StatsError.fail (StatsError.UnsupportedOperation, "profileCi is not supported for Beta regression; use Wald CIs from coefTable")
          | _ => ()
        val n = #n fit
        val p = #pCount fit
        val x = #x fit
        val y = #y fit
        val el = #effLink fit
        val effFam =
          case #family fit of
            FamNegBin NONE => FamNegBin (SOME (Option.valOf (#theta fit)))
          | f => f
        val disp = #dispersion fit
        val dispFloor =
          case effFam of
            FamBinomial => 0.0
          | FamPoisson => 0.0
          | FamNegBin _ => 0.0
          | _ =>
              let
                fun wAt i = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                fun accF (i, s, cnt) =
                  if i >= n then if cnt > 0 then s / Real.fromInt cnt else 0.0
                  else
                    let val wi = wAt i
                    in
                      if wi <= 0.0 then accF (i + 1, s, cnt)
                      else
                        let
                          val yi = RealVector.sub (y, i)
                          val mui = RealVector.sub (#mu fit, i)
                          val sc = 1.0e~12 * Real.max (Real.abs yi, Real.abs mui)
                          val vmu = varianceFn (effFam, mui)
                        in accF (i + 1, s + wi * (sc * sc) / vmu, cnt + 1) end
                    end
              in accF (0, 0.0, 0) end
        val () =
          if not (Real.isFinite disp) orelse disp <= dispFloor then
            StatsError.fail (StatsError.SingularMatrix, "profileCi requires strictly positive finite dispersion")
          else ()
        val devHat = #deviance fit
        val chiCrit = Dist.quantile (Dist.ChiSquare {df = 1.0}) (1.0 - alpha)
        val est = RealVector.sub (#beta fit, paramIdx)
        val se = Math.sqrt (Real.max (1.0e~12, RealVector.sub (#cov fit, paramIdx * pTot + paramIdx)))
        val xReduced = RealVector.tabulate (n * (p - 1), fn idx =>
          let
            val i = idx div (p - 1)
            val c = idx mod (p - 1)
            val srcC = if c < paramIdx then c else c + 1
          in RealVector.sub (x, i * p + srcC) end)
        val lastBetaRed = ref (RealVector.tabulate (p - 1, fn c =>
          let val srcC = if c < paramIdx then c else c + 1
          in RealVector.sub (#beta fit, srcC) end))

        (* Evaluate f(t) = 0.5 * chiCrit - 0.5 * (D_prof(t) - D_hat) / disp; > 0 at MLE, = 0 at CI bounds *)
        fun evalProfile (t : real) : real =
          let
            val offT = RealVector.tabulate (n, fn i =>
              let val base = case #offset fit of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
              in base + t * RealVector.sub (x, i * p + paramIdx) end)
            val devT =
              if p = 1 then
                (case evalEtaMu (effFam, el, n, 0, xReduced, SOME offT, RealVector.fromList []) of
                   NONE => Real.posInf
                 | SOME (etT, muT) =>
                     let
                       fun sumD (i, a) =
                         if i >= n then a
                         else
                           let
                             val wi = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                             val mi = case #trials fit of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
                           in sumD (i + 1, a + wi * unitDevianceEta (effFam, el, RealVector.sub (y, i), RealVector.sub (etT, i), RealVector.sub (muT, i), mi)) end
                     in sumD (0, 0.0) end)
              else
                (let
                   val initB =
                     case evalEtaMu (effFam, el, n, p - 1, xReduced, SOME offT, !lastBetaRed) of
                       SOME _ => SOME (!lastBetaRed)
                     | NONE => NONE
                   val subIrls = runIrls (effFam, el, n, p - 1, xReduced, y, #trials fit, #weights fit, SOME offT,
                                          Int.max (80, #maxIter fit), 1.0e~10, initB)
                   val () = if #converged subIrls then lastBetaRed := #beta subIrls else ()
                 in #deviance subIrls end
                 handle _ => Real.posInf)
          in
            if not (Real.isFinite devT) then ~1.0e6
            else 0.5 * chiCrit - 0.5 * (devT - devHat) / disp
          end

        fun findSide (dir : real) : real =
          let
            val () = lastBetaRed := RealVector.tabulate (p - 1, fn c =>
              let val srcC = if c < paramIdx then c else c + 1
              in RealVector.sub (#beta fit, srcC) end)
            val step0 = Real.max (1.0e~4, 0.5 * se)
            fun bracket (k, tIn, fIn, step) =
              if k > 30 then StatsError.fail (StatsError.ConvergenceFailure, "profileCi failed to bracket root")
              else
                let
                  val tOut = est + dir * step
                  val fOut = evalProfile tOut
                in
                  if Real.isFinite fOut andalso fOut <= 0.0 then
                    let
                      val (a, b) = if tIn < tOut then (tIn, tOut) else (tOut, tIn)
                      val r = Optimize.brent {f = evalProfile, a = a, b = b, tol = 1.0e~10, maxIter = 80}
                    in #root r end
                  else if not (Real.isFinite fOut) then
                    StatsError.fail (StatsError.ConvergenceFailure, "profileCi encountered non-finite profile deviance")
                  else
                    bracket (k + 1, tOut, fOut, 2.0 * step)
                end
            val _ = dir
          in
            bracket (0, est, 0.5 * chiCrit, step0)
          end
      in
        (findSide ~1.0, findSide 1.0)
      end)

  (* ---- Residuals ---- *)

  fun negBinAnscombeIntegrand (alpha : real, u : real) : real =
    if u <= 0.0 then 0.0
    else
      let
        (* Substitute t = u * s^(3/2) to eliminate t^(-1/3) integrable singularity *)
        val u23 = Math.pow (u, 2.0 / 3.0)
        fun f s =
          if s <= 0.0 then 1.5 * u23
          else 1.5 * u23 * Math.pow (1.0 + alpha * u * Math.pow (s, 1.5), ~1.0 / 3.0)
        val q = Integrate.quad {absTol = 1.0e~12, relTol = 1.0e~12, maxSubdivisions = 50}
                  (f, Integrate.Finite 0.0, Integrate.Finite 1.0)
      in #value q end

  fun residuals (kind : residual_kind) (fit : glm_fit) : T.f64 =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val fam = #family fit
        val el = #effLink fit
        val y = #y fit
        val mu = #mu fit
        val eta = #eta fit
        val trialsOpt = #trials fit
        val weightsOpt = #weights fit
        fun wAt i = case weightsOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
        fun mAt i = case trialsOpt of NONE => 1.0 | SOME tv => RealVector.sub (tv, i)
        val effFam =
          case fam of
            FamNegBin NONE => FamNegBin (SOME (Option.valOf (#theta fit)))
          | f => f
        val b23 = Special.beta (2.0 / 3.0, 2.0 / 3.0)
        val gen0 = Random.fromSeed 0wx517cc1b727220a95
      in
        case kind of
          ResidResponse =>
            T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              let val yi = RealVector.sub (y, i) val mui = RealVector.sub (mu, i)
              in case fam of FamBinomial => yi / mAt i - mui | FamQuasiBinomial => yi / mAt i - mui | _ => yi - mui end))
        | ResidWorking =>
            T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              let
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu, i)
                val pObs = case fam of FamBinomial => yi / mAt i | FamQuasiBinomial => yi / mAt i | _ => yi
                val dmu = linkDeriv (el, RealVector.sub (eta, i), mui)
              in if Real.abs dmu <= 1.0e~300 then 0.0 else (pObs - mui) / dmu end))
        | ResidPearson =>
            T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              let
                val wi = wAt i
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu, i)
                val mi = mAt i
                val pObs = case fam of FamBinomial => yi / mi | FamQuasiBinomial => yi / mi | _ => yi
                val varU =
                  case effFam of
                    FamBeta => mui * (1.0 - mui) / (1.0 + Option.valOf (#theta fit))
                  | FamZeroInflatedPoisson =>
                      let val pii = RealVector.sub (Option.valOf (#piZero fit), i)
                          val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                      in mui * (1.0 + pii * muC) end
                  | FamZeroInflatedNegBin =>
                      let val pii = RealVector.sub (Option.valOf (#piZero fit), i)
                          val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                          val th = Option.valOf (#theta fit)
                      in mui * (1.0 + pii * muC + muC / th) end
                  | FamHurdlePoisson =>
                      let val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                      in mui * (1.0 + muC - mui) end
                  | FamHurdleNegBin =>
                      let val pii = RealVector.sub (Option.valOf (#piZero fit), i)
                          val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                          val th = Option.valOf (#theta fit)
                          val p0 = Math.pow (th / (muC + th), th)
                          val ey2 = pii * (muC + muC * muC * (1.0 + 1.0 / th)) / Real.max (1.0e~30, 1.0 - p0)
                      in ey2 - mui * mui end
                  | _ => varianceFn (effFam, mui) / mi
              in
                Math.sqrt wi * (pObs - mui) / Math.sqrt (Real.max (1.0e~30, varU))
              end))
        | ResidDeviance =>
            T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              let
                val wi = wAt i
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu, i)
                val mi = mAt i
                val pObs = case fam of FamBinomial => yi / mi | FamQuasiBinomial => yi / mi | _ => yi
                val sgn = if pObs >= mui then 1.0 else ~1.0
                val d =
                  case effFam of
                    FamBeta =>
                      let
                        val phi = Option.valOf (#theta fit)
                        val lgPhi = Special.lgamma phi
                        val l1y = Special.log1p (~yi)
                        val ly = Math.ln yi
                        val llS = lgPhi - Special.lgamma (yi * phi) - Special.lgamma ((1.0 - yi) * phi)
                                  + (yi * phi - 1.0) * ly + ((1.0 - yi) * phi - 1.0) * l1y
                        val llF = lgPhi - Special.lgamma (mui * phi) - Special.lgamma ((1.0 - mui) * phi)
                                  + (mui * phi - 1.0) * ly + ((1.0 - mui) * phi - 1.0) * l1y
                      in Real.max (0.0, 2.0 * (llS - llF)) end
                  | FamZeroInflatedPoisson => let val diff = yi - mui in diff * diff / Real.max (1.0e~30, mui) end
                  | FamZeroInflatedNegBin => let val diff = yi - mui in diff * diff / Real.max (1.0e~30, mui) end
                  | FamHurdlePoisson => let val diff = yi - mui in diff * diff / Real.max (1.0e~30, mui) end
                  | FamHurdleNegBin => let val diff = yi - mui in diff * diff / Real.max (1.0e~30, mui) end
                  | _ => unitDevianceEta (effFam, el, yi, RealVector.sub (eta, i), mui, mi)
              in
                sgn * Math.sqrt (Real.max (0.0, wi * d))
              end))
        | ResidAnscombe =>
            T.fromRealVector ([n], RealVector.tabulate (n, fn i =>
              let
                val sw = Math.sqrt (wAt i)
                val yi = RealVector.sub (y, i)
                val mui = RealVector.sub (mu, i)
                val mi = mAt i
              in
                sw * (case effFam of
                   FamGaussian => yi - mui
                 | FamBinomial =>
                     let
                       val pObs = clamp (0.0, 1.0, yi / mi)
                       val ay = b23 * Special.regBetaI (2.0 / 3.0, 2.0 / 3.0, pObs)
                       val am = b23 * Special.regBetaI (2.0 / 3.0, 2.0 / 3.0, mui)
                     in Math.sqrt mi * (ay - am) / Math.pow (Real.max (1.0e~30, mui * (1.0 - mui)), 1.0 / 6.0) end
                 | FamQuasiBinomial =>
                     let
                       val pObs = clamp (0.0, 1.0, yi / mi)
                       val ay = b23 * Special.regBetaI (2.0 / 3.0, 2.0 / 3.0, pObs)
                       val am = b23 * Special.regBetaI (2.0 / 3.0, 2.0 / 3.0, mui)
                     in Math.sqrt mi * (ay - am) / Math.pow (Real.max (1.0e~30, mui * (1.0 - mui)), 1.0 / 6.0) end
                 | FamPoisson =>
                     1.5 * (Math.pow (yi, 2.0 / 3.0) - Math.pow (mui, 2.0 / 3.0)) / Math.pow (mui, 1.0 / 6.0)
                 | FamQuasiPoisson =>
                     1.5 * (Math.pow (yi, 2.0 / 3.0) - Math.pow (mui, 2.0 / 3.0)) / Math.pow (mui, 1.0 / 6.0)
                 | FamNegBin (SOME th) =>
                     let
                       val a = 1.0 / th
                       val ay = negBinAnscombeIntegrand (a, yi)
                       val am = negBinAnscombeIntegrand (a, mui)
                     in (ay - am) / Math.pow (Real.max (1.0e~30, mui * (1.0 + a * mui)), 1.0 / 6.0) end
                 | FamGamma => 3.0 * (Math.pow (yi / mui, 1.0 / 3.0) - 1.0)
                 | FamInverseGaussian => Math.ln (yi / mui) / Math.sqrt mui
                 | FamTweedie p =>
                     if Real.abs (p - 3.0) < 1.0e~12 then
                       Math.ln (Real.max (1.0e~30, yi) / mui) / Math.sqrt mui
                     else
                       let val q = 1.0 - p / 3.0
                       in ((Math.pow (yi, q) - Math.pow (mui, q)) / q) / Math.pow (mui, p / 6.0) end
                 | _ => (yi - mui) / Math.sqrt (Real.max (1.0e~30, mui)))
              end))
        | ResidQuantile =>
            let
              val arr = RealArray.array (n, 0.0)
              fun loop (i, g) =
                if i >= n then ()
                else
                  let
                    val yi = RealVector.sub (y, i)
                    val mui = RealVector.sub (mu, i)
                    val mi = mAt i
                    val (u, g') =
                      case effFam of
                        FamGaussian =>
                          let val sd = Math.sqrt (Real.max (1.0e~30, #dispersion fit / Real.max (1.0e~12, wAt i)))
                          in (Dist.cdf (Dist.Normal {mu = mui, sigma = sd}) yi, g) end
                      | FamGamma =>
                          let
                            val phi = Real.max (1.0e~12, #dispersion fit / Real.max (1.0e~12, wAt i))
                            val sh = 1.0 / phi
                          in (Dist.cdf (Dist.GammaDist {shape = sh, rate = sh / mui}) yi, g) end
                      | FamInverseGaussian =>
                          let val phi = Real.max (1.0e~12, #dispersion fit / Real.max (1.0e~12, wAt i))
                          in (Dist.cdf (Dist.InverseGaussian {mu = mui, lambda = 1.0 / phi}) yi, g) end
                      | FamBeta =>
                          let val phi = Option.valOf (#theta fit)
                          in (Dist.cdf (Dist.BetaDist {alpha = mui * phi, beta = (1.0 - mui) * phi}) yi, g) end
                      | FamTweedie _ =>
                          let val sd = Math.sqrt (Real.max (1.0e~30, #dispersion fit * varianceFn (effFam, mui)))
                          in (Dist.cdf (Dist.Normal {mu = mui, sigma = sd}) yi, g) end
                      | _ =>
                          if yi > 1.0e9 orelse mi > 1.0e9 then
                            let val sd = Math.sqrt (Real.max (1.0e~30, varianceFn (effFam, mui) * mi))
                            in (Dist.cdf (Dist.Normal {mu = mui * mi, sigma = sd}) yi, g) end
                          else
                          let
                            val k = Real.round yi
                            val (a, b) =
                              case effFam of
                                FamBinomial =>
                                  let val d = Dist.Binomial {n = Real.round mi, p = mui}
                                  in (if k <= 0 then 0.0 else Dist.discreteCdf d (k - 1), Dist.discreteCdf d k) end
                              | FamQuasiBinomial =>
                                  let val d = Dist.Binomial {n = Real.round mi, p = mui}
                                  in (if k <= 0 then 0.0 else Dist.discreteCdf d (k - 1), Dist.discreteCdf d k) end
                              | FamPoisson =>
                                  let val d = Dist.Poisson {lambda = mui}
                                  in (if k <= 0 then 0.0 else Dist.discreteCdf d (k - 1), Dist.discreteCdf d k) end
                              | FamQuasiPoisson =>
                                  let val d = Dist.Poisson {lambda = mui}
                                  in (if k <= 0 then 0.0 else Dist.discreteCdf d (k - 1), Dist.discreteCdf d k) end
                              | FamNegBin (SOME th) =>
                                  let val d = Dist.NegativeBinomial {r = th, p = th / (th + mui)}
                                  in (if k <= 0 then 0.0 else Dist.discreteCdf d (k - 1), Dist.discreteCdf d k) end
                              | FamZeroInflatedPoisson =>
                                  let
                                    val pii = RealVector.sub (Option.valOf (#piZero fit), i)
                                    val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                                    val d = StatsDist.ZeroInflatedPoisson {pi0 = pii, lambda = muC}
                                  in (if k <= 0 then 0.0 else StatsDist.extCdf d (Real.fromInt (k - 1)), StatsDist.extCdf d (Real.fromInt k)) end
                              | FamZeroInflatedNegBin =>
                                  let
                                    val pii = RealVector.sub (Option.valOf (#piZero fit), i)
                                    val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                                    val th = Option.valOf (#theta fit)
                                    val d = StatsDist.ZeroInflatedNegBin {pi0 = pii, r = th, p = th / (th + muC)}
                                  in (if k <= 0 then 0.0 else StatsDist.extCdf d (Real.fromInt (k - 1)), StatsDist.extCdf d (Real.fromInt k)) end
                              | _ =>
                                  (* Hurdle models *)
                                  let
                                    val pii = RealVector.sub (Option.valOf (#piZero fit), i)
                                    val muC = Option.getOpt (linkInv (el, RealVector.sub (eta, i)), 1.0)
                                    fun cdfTrunc kk =
                                      if kk <= 0 then 1.0 - pii
                                      else
                                        case effFam of
                                          FamHurdlePoisson =>
                                            let
                                              val d = Dist.Poisson {lambda = muC}
                                              val p0 = Math.exp (~muC)
                                              val c = (Dist.discreteCdf d kk - p0) / Real.max (1.0e~30, 1.0 - p0)
                                            in (1.0 - pii) + pii * c end
                                        | _ =>
                                            let
                                              val th = Option.valOf (#theta fit)
                                              val p0 = Math.pow (th / (muC + th), th)
                                              val d = Dist.NegativeBinomial {r = th, p = th / (th + muC)}
                                              val c = (Dist.discreteCdf d kk - p0) / Real.max (1.0e~30, 1.0 - p0)
                                            in (1.0 - pii) + pii * c end
                                  in (if k <= 0 then 0.0 else cdfTrunc (k - 1), cdfTrunc k) end
                            val (rDraw, gNext) = Random.real g
                            val lo = clamp (1.0e~15, 1.0 - 1.0e~15, a)
                            val hi = clamp (lo, 1.0 - 1.0e~15, b)
                          in
                            (lo + rDraw * (hi - lo), gNext)
                          end
                    val qVal = Dist.quantile stdNormal (clamp (1.0e~15, 1.0 - 1.0e~15, u))
                  in
                    RealArray.update (arr, i, qVal);
                    loop (i + 1, g')
                  end
              val () = loop (0, gen0)
            in
              T.fromRealVector ([n], RealArray.vector arr)
            end
      end)

  (* ---- Predict, Likelihood Ratio Test & Marginal Effects ---- *)

  fun predict (fit : glm_fit) {xNew : T.f64, offsetNew : T.f64 option, kind : string}
    : {value : T.f64, se : T.f64} =
    translateBoundary (fn () =>
      let
        val kLower = String.map Char.toLower kind
        val isResponse =
          if kLower = "response" then true
          else if kLower = "link" then false
          else StatsError.fail (StatsError.InvalidConfig, "predict kind must be \"response\" or \"link\"")
        val pCount = #pCount fit
        val pTot = #pTotal fit
        val (m, c) =
          case T.shape xNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if c <> pCount then StatsError.fail (StatsError.ShapeMismatch, "xNew columns must match model p")
          else if m > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xNew rows exceed maxSamples limit")
          else ()
        val xnv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xnv)
        val offNewOpt = checkOptVec ("offsetNew", m, offsetNew)
        val beta = #beta fit
        val cov = #cov fit
        val aliased = #aliased fit
        val el = #effLink fit
        val fam = #family fit
        val valArr = RealArray.array (m, 0.0)
        val seArr = RealArray.array (m, 0.0)

        (* Weighted mean inflation linear predictor if xInf exists *)
        val (meanPi, meanZ) =
          case #xInf fit of
            NONE => (0.0, RealVector.fromList [])
          | SOME xi =>
              let
                val pInf = #pInf fit
                val n = #n fit
                fun wAt i = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                val wSum =
                  let fun s (i, a) = if i >= n then a else s (i + 1, a + wAt i)
                  in Real.max (1.0e~30, s (0, 0.0)) end
                val mz = RealVector.tabulate (pInf, fn j =>
                  let fun s (i, a) = if i >= n then a / wSum else s (i + 1, a + wAt i * RealVector.sub (xi, i * pInf + j))
                  in s (0, 0.0) end)
                val etI = RealVector.foldli (fn (j, zj, a) => a + zj * RealVector.sub (beta, pCount + j)) 0.0 mz
              in (Special.expit etI, mz) end

        fun rowLoop i =
          if i >= m then ()
          else
            let
              val off = i * pCount
              fun dot (j, a) =
                if j >= pCount then a
                else dot (j + 1, a + RealVector.sub (xnv, off + j) * RealVector.sub (beta, j))
              val oVal = case offNewOpt of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
              val et = dot (0, oVal)
              fun quadCov (gVec : RealVector.vector) : real =
                let
                  fun qI (j, acc) =
                    if j >= pTot then acc
                    else if Vector.sub (aliased, j) then qI (j + 1, acc)
                    else
                      let
                        val gj = RealVector.sub (gVec, j)
                        fun qK (k, ak) =
                          if k >= pTot then ak
                          else if Vector.sub (aliased, k) then qK (k + 1, ak)
                          else qK (k + 1, ak + RealVector.sub (cov, j * pTot + k) * RealVector.sub (gVec, k))
                      in qI (j + 1, acc + gj * qK (0, 0.0)) end
                in Math.sqrt (Real.max (0.0, qI (0, 0.0))) end
              val gLink = RealVector.tabulate (pTot, fn j => if j < pCount then RealVector.sub (xnv, off + j) else 0.0)
              val seLink = quadCov gLink
            in
              if not isResponse then
                (RealArray.update (valArr, i, et); RealArray.update (seArr, i, seLink))
              else
                let
                  val (mu, dmu) =
                    if isBinomialFamily fam andalso isUnitIntervalLink el then
                      let val b = binomialEval (el, et)
                      in (#mu b, #dmu b) end
                    else
                      case linkInv (el, et) of
                        SOME mVal => (mVal, linkDeriv (el, et, mVal))
                      | NONE => StatsError.fail (StatsError.InvalidInput, "prediction linear predictor out of inverse-link domain")
                in
                  case fam of
                    FamZeroInflatedPoisson =>
                      let
                        val ey = (1.0 - meanPi) * mu
                        val gResp = RealVector.tabulate (pTot, fn j =>
                          if j < pCount then (1.0 - meanPi) * dmu * RealVector.sub (xnv, off + j)
                          else ~(meanPi * (1.0 - meanPi) * mu * RealVector.sub (meanZ, j - pCount)))
                      in RealArray.update (valArr, i, ey); RealArray.update (seArr, i, quadCov gResp) end
                  | FamZeroInflatedNegBin =>
                      let
                        val ey = (1.0 - meanPi) * mu
                        val gResp = RealVector.tabulate (pTot, fn j =>
                          if j < pCount then (1.0 - meanPi) * dmu * RealVector.sub (xnv, off + j)
                          else ~(meanPi * (1.0 - meanPi) * mu * RealVector.sub (meanZ, j - pCount)))
                      in RealArray.update (valArr, i, ey); RealArray.update (seArr, i, quadCov gResp) end
                  | FamHurdlePoisson =>
                      let
                        val denom = Real.max (1.0e~30, ~(Special.expm1 (~mu)))
                        val ey = meanPi * mu / denom
                        val dEyDMu = meanPi * (denom - mu * safeExp (~mu)) / (denom * denom)
                        val gResp = RealVector.tabulate (pTot, fn j =>
                          if j < pCount then dEyDMu * dmu * RealVector.sub (xnv, off + j)
                          else meanPi * (1.0 - meanPi) * (mu / denom) * RealVector.sub (meanZ, j - pCount))
                      in RealArray.update (valArr, i, ey); RealArray.update (seArr, i, quadCov gResp) end
                  | FamHurdleNegBin =>
                      let
                        val th = Option.valOf (#theta fit)
                        val p0 = Math.pow (th / (mu + th), th)
                        val denom = Real.max (1.0e~30, 1.0 - p0)
                        val ey = meanPi * mu / denom
                        val dP0 = ~(p0 * th / (mu + th))
                        val dEyDMu = meanPi * (denom + mu * dP0) / (denom * denom)
                        val gResp = RealVector.tabulate (pTot, fn j =>
                          if j < pCount then dEyDMu * dmu * RealVector.sub (xnv, off + j)
                          else meanPi * (1.0 - meanPi) * (mu / denom) * RealVector.sub (meanZ, j - pCount))
                      in RealArray.update (valArr, i, ey); RealArray.update (seArr, i, quadCov gResp) end
                  | _ =>
                      (RealArray.update (valArr, i, mu); RealArray.update (seArr, i, Real.abs dmu * seLink))
                end;
              rowLoop (i + 1)
            end
        val () = rowLoop 0
      in
        {value = T.fromRealVector ([m], RealArray.vector valArr),
         se = T.fromRealVector ([m], RealArray.vector seArr)}
      end)

  fun familyTag (f : family) : int =
    case f of
      FamGaussian => 0
    | FamBinomial => 1
    | FamQuasiBinomial => 2
    | FamPoisson => 3
    | FamQuasiPoisson => 4
    | FamNegBin _ => 5
    | FamGamma => 6
    | FamInverseGaussian => 7
    | FamTweedie _ => 8
    | FamBeta => 9
    | FamZeroInflatedPoisson => 10
    | FamZeroInflatedNegBin => 11
    | FamHurdlePoisson => 12
    | FamHurdleNegBin => 13

  fun sameFamily (f1 : family, f2 : family) : bool =
    case (f1, f2) of
      (FamTweedie p1, FamTweedie p2) => Real.abs (p1 - p2) <= 1.0e~12
    | (FamNegBin (SOME t1), FamNegBin (SOME t2)) => Real.abs (t1 - t2) <= 1.0e~12 * Real.max (1.0, Real.abs t1)
    | _ => familyTag f1 = familyTag f2

  fun likelihoodRatioTest (fit1 : glm_fit, fit2 : glm_fit) : {stat : real, df : int, pValue : real} =
    translateBoundary (fn () =>
      let
        val () =
          if #n fit1 <> #n fit2 then
            StatsError.fail (StatsError.ShapeMismatch, "likelihoodRatioTest models must have the same sample size n")
          else if not (sameFamily (#family fit1, #family fit2)) then
            StatsError.fail (StatsError.InvalidInput, "likelihoodRatioTest models must have the same distribution family")
          else if not (Real.isFinite (#logLik fit1)) orelse not (Real.isFinite (#logLik fit2)) then
            StatsError.fail (StatsError.UnsupportedOperation, "likelihoodRatioTest is not available for quasi-likelihood models")
          else ()
        fun extraDf f =
          case f of
            FamNegBin NONE => 1
          | _ => 0
        val k1 = #rank fit1 + extraDf (#family fit1)
        val k2 = #rank fit2 + extraDf (#family fit2)
        val df = Int.abs (k1 - k2)
        val () =
          if df < 1 then
            StatsError.fail (StatsError.InvalidInput, "likelihoodRatioTest requires nested models with differing parameter counts")
          else ()
        val (llFull, llRed) = if k1 >= k2 then (#logLik fit1, #logLik fit2) else (#logLik fit2, #logLik fit1)
        val stat = Real.max (0.0, 2.0 * (llFull - llRed))
        val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) stat
      in
        {stat = stat, df = df, pValue = pVal}
      end)

  fun marginalEffects {kind : string} (fit : glm_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val kLower = String.map Char.toLower kind
        val isAme =
          if kLower = "ame" then true
          else if kLower = "mem" then false
          else StatsError.fail (StatsError.InvalidConfig, "marginalEffects kind must be \"ame\" or \"mem\"")
        val n = #n fit
        val p = #pCount fit
        val pTot = #pTotal fit
        val x = #x fit
        val beta = #beta fit
        val cov = #cov fit
        val aliased = #aliased fit
        val el = #effLink fit
        val fam = #family fit
        fun wAt i = case #weights fit of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
        val wSum =
          let fun s (i, a) = if i >= n then a else s (i + 1, a + wAt i)
          in s (0, 0.0) end
        val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * #alpha fit)

        val zMeanOpt =
          case #xInf fit of
            NONE => NONE
          | SOME xInf =>
              let val pInf = #pInf fit
              in SOME (RealVector.tabulate (pInf, fn j =>
                let fun s (i, a) = if i >= n then a / wSum else s (i + 1, a + wAt i * RealVector.sub (xInf, i * pInf + j))
                in s (0, 0.0) end)) end

        fun evalEyAndDeriv (xiRow : RealVector.vector, zRowOpt : RealVector.vector option,
                            offVal : real, bVec : RealVector.vector) : real * real * real =
          let
            val et = RealVector.foldli (fn (j, xj, a) => a + xj * RealVector.sub (bVec, j)) offVal xiRow
            val (mu, d1, d2) =
              if isBinomialFamily fam andalso isUnitIntervalLink el then
                let val b = binomialEval (el, et)
                in (#mu b, #dmu b, linkSecondDeriv (el, et, #mu b)) end
              else
                let val m = Option.getOpt (linkInv (el, et), Math.exp et)
                in (m, linkDeriv (el, et, m), linkSecondDeriv (el, et, m)) end
            fun evalPi defaultPi =
              case zRowOpt of
                NONE => defaultPi
              | SOME zRow =>
                  let val etI = RealVector.foldli (fn (j, zj, a) => a + zj * RealVector.sub (bVec, p + j)) 0.0 zRow
                  in Special.expit etI end
          in
            case fam of
              FamZeroInflatedPoisson =>
                let val pii = evalPi 0.0
                in (1.0 - pii, (1.0 - pii) * d1, (1.0 - pii) * d2) end
            | FamZeroInflatedNegBin =>
                let val pii = evalPi 0.0
                in (1.0 - pii, (1.0 - pii) * d1, (1.0 - pii) * d2) end
            | FamHurdlePoisson =>
                let
                  val pii = evalPi 1.0
                  val denom = Real.max (1.0e~30, ~(Special.expm1 (~mu)))
                  val e0 = safeExp (~mu)
                  val g1 = pii * (denom - mu * e0) / (denom * denom)
                in (pii, g1 * d1, g1 * d2) end
            | FamHurdleNegBin =>
                let
                  val pii = evalPi 1.0
                  val th = Option.valOf (#theta fit)
                  val p0 = Math.pow (th / (mu + th), th)
                  val denom = Real.max (1.0e~30, 1.0 - p0)
                  val dP0 = ~(p0 * th / (mu + th))
                  val g1 = pii * (denom + mu * dP0) / (denom * denom)
                in (pii, g1 * d1, g1 * d2) end
            | _ => (mu, d1, d2)
          end

        fun computeMeVec (bVec : RealVector.vector) : RealVector.vector =
          if isAme then
            let
              val sums = RealArray.array (p, 0.0)
              val pInf = #pInf fit
              fun loop i =
                if i >= n then ()
                else
                  let val wi = wAt i
                  in
                    if wi <= 0.0 then loop (i + 1)
                    else
                      let
                        val row = RealVector.tabulate (p, fn j => RealVector.sub (x, i * p + j))
                        val zRowOpt =
                          case #xInf fit of
                            NONE => NONE
                          | SOME xInf => SOME (RealVector.tabulate (pInf, fn j => RealVector.sub (xInf, i * pInf + j)))
                        val oVal = case #offset fit of NONE => 0.0 | SOME ov => RealVector.sub (ov, i)
                        val (_, d1, _) = evalEyAndDeriv (row, zRowOpt, oVal, bVec)
                        fun updJ j =
                          if j >= p then ()
                          else
                            (RealArray.update (sums, j, RealArray.sub (sums, j) + wi * d1 * RealVector.sub (bVec, j));
                             updJ (j + 1))
                      in updJ 0; loop (i + 1) end
                  end
              val () = loop 0
            in
              RealVector.tabulate (p, fn j =>
                if Vector.sub (aliased, j) then 0.0 else RealArray.sub (sums, j) / wSum)
            end
          else
            let
              val xBar = RealVector.tabulate (p, fn j =>
                let fun s (i, a) = if i >= n then a / wSum else s (i + 1, a + wAt i * RealVector.sub (x, i * p + j))
                in s (0, 0.0) end)
              val oBar = case #offset fit of NONE => 0.0
                | SOME ov => let fun s (i, a) = if i >= n then a / wSum else s (i + 1, a + wAt i * RealVector.sub (ov, i)) in s (0, 0.0) end
              val (_, d1, _) = evalEyAndDeriv (xBar, zMeanOpt, oBar, bVec)
            in
              RealVector.tabulate (p, fn j =>
                if Vector.sub (aliased, j) then 0.0 else d1 * RealVector.sub (bVec, j))
            end

        val meHat = computeMeVec beta
        (* Delta-method Jacobian d(ME)/d(beta) via central differences *)
        val jac = Array.tabulate (p, fn _ => RealArray.array (pTot, 0.0))
        val () =
          let
            fun colK k =
              if k >= pTot then ()
              else if Vector.sub (aliased, k) then colK (k + 1)
              else
                let
                  val bk = RealVector.sub (beta, k)
                  val eps = 1.0e~6 * Real.max (1.0, Real.abs bk)
                  val bPlus = RealVector.tabulate (pTot, fn idx => if idx = k then bk + eps else RealVector.sub (beta, idx))
                  val bMinus = RealVector.tabulate (pTot, fn idx => if idx = k then bk - eps else RealVector.sub (beta, idx))
                  val mPlus = computeMeVec bPlus
                  val mMinus = computeMeVec bMinus
                  fun rowJ j =
                    if j >= p then ()
                    else
                      (RealArray.update (Array.sub (jac, j), k, (RealVector.sub (mPlus, j) - RealVector.sub (mMinus, j)) / (2.0 * eps));
                       rowJ (j + 1))
                in rowJ 0; colK (k + 1) end
          in colK 0 end
      in
        Vector.tabulate (p, fn j =>
          if Vector.sub (aliased, j) then
            {name = Vector.sub (#featureNames fit, j), estimate = 0.0, se = 0.0, stat = 0.0,
             pValue = 1.0, ciLo = 0.0, ciHi = 0.0, aliased = true}
          else
            let
              val est = RealVector.sub (meHat, j)
              val gj = Array.sub (jac, j)
              fun quad (a, acc) =
                if a >= pTot then acc
                else
                  let
                    val ga = RealArray.sub (gj, a)
                    fun inner (b, ak) =
                      if b >= pTot then ak
                      else inner (b + 1, ak + RealVector.sub (cov, a * pTot + b) * RealArray.sub (gj, b))
                  in quad (a + 1, acc + ga * inner (0, 0.0)) end
              val se = Math.sqrt (Real.max (0.0, quad (0, 0.0)))
              val stat = if se > 0.0 then est / se else if Real.== (est, 0.0) then 0.0 else if est > 0.0 then Real.posInf else Real.negInf
              val pVal = if not (Real.isFinite stat) then 0.0 else 2.0 * Dist.sf stdNormal (Real.abs stat)
            in
              {
                name = Vector.sub (#featureNames fit, j),
                estimate = est,
                se = se,
                stat = stat,
                pValue = clamp (0.0, 1.0, pVal),
                ciLo = est - zCrit * se,
                ciHi = est + zCrit * se,
                aliased = false
              }
            end)
      end)

  (* ---- Multinomial Logistic Regression ---- *)

  fun fitMultinomialLogit {x : T.f64, y : T.i64, featureNames : string vector option, maxIter : int, tol : real} : mnlogit_fit =
    translateBoundary (fn () =>
      let
        val () = checkTolMaxIter (tol, maxIter)
        val (n, p) =
          case T.shape x of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "x must be a 2-D [n, p] tensor")
        val yvI = checkI64Vec ("y", n, y)
        val () =
          if n <= 0 orelse p <= 0 then StatsError.fail (StatsError.EmptyData, "x and y must be non-empty")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "sample count exceeds limit")
          else if p > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "feature count exceeds limit")
          else ()
        val xv = T.toRealVector x
        val () = checkFiniteVec ("x", xv)
        val fNames =
          case featureNames of
            NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
          | SOME fnms =>
              if Vector.length fnms <> p then StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch")
              else fnms
        val n64 = Int64.fromInt n
        val zero64 = Int64.fromInt 0
        val yArr = Array.tabulate (n, fn i =>
          let val v = Vector.sub (yvI, i)
          in
            if Int64.< (v, zero64) orelse Int64.>= (v, n64) then
              StatsError.fail (StatsError.InvalidInput, "mnlogit y must contain integer class labels 0 .. K-1 with K >= 2")
            else Int64.toInt v
          end)
        val maxC = Array.foldl Int.max ~1 yArr
        val () =
          if maxC < 1 then
            StatsError.fail (StatsError.InvalidInput, "mnlogit y must contain integer class labels 0 .. K-1 with K >= 2")
          else ()
        val kClasses = maxC + 1
        val () =
          if kClasses > #maxGroups lim then
            StatsError.fail (StatsError.LimitExceeded, "class count exceeds limit")
          else ()
        val counts = Array.array (kClasses, 0)
        val () = Array.app (fn c => Array.update (counts, c, Array.sub (counts, c) + 1)) yArr
        val () =
          let fun chk k = if k >= kClasses then () else if Array.sub (counts, k) = 0 then
                StatsError.fail (StatsError.InvalidInput, "all classes 0 .. K-1 must appear in y") else chk (k + 1)
          in chk 0 end
        val km1 = kClasses - 1
        val () = if km1 > #maxFeatures lim div p then StatsError.fail (StatsError.LimitExceeded, "parameter count exceeds limit") else ()
        val pTot = km1 * p

        val nullLogLik =
          let val nf = Real.fromInt n
          in Array.foldl (fn (c, acc) => acc + Real.fromInt c * Math.ln (Real.fromInt c / nf)) 0.0 counts end

        fun evalObjGrad (beta : RealVector.vector) : real * RealVector.vector * RealVector.vector =
          let
            val gArr = RealArray.array (pTot, 0.0)
            val probsArr = RealArray.array (n * kClasses, 0.0)
            val etas = RealArray.array (kClasses, 0.0)
            fun rowLoop (i, llAcc) =
              if i >= n then llAcc
              else
                let
                  val off = i * p
                  val yi = Array.sub (yArr, i)
                  val () = RealArray.update (etas, 0, 0.0)
                  fun compEta (k, mx) =
                    if k >= kClasses then mx
                    else
                      let
                        val bOff = (k - 1) * p
                        fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, off + j) * RealVector.sub (beta, bOff + j))
                        val et = dot (0, 0.0)
                      in RealArray.update (etas, k, et); compEta (k + 1, Real.max (mx, et)) end
                  val maxE = compEta (1, 0.0)
                  fun sumExp (k, a) =
                    if k >= kClasses then a
                    else sumExp (k + 1, a + Math.exp (RealArray.sub (etas, k) - maxE))
                  val lse = maxE + Math.ln (sumExp (0, 0.0))
                  val llI = RealArray.sub (etas, yi) - lse
                  fun fillP k =
                    if k >= kClasses then ()
                    else
                      let val pk = Math.exp (RealArray.sub (etas, k) - lse)
                      in RealArray.update (probsArr, i * kClasses + k, pk); fillP (k + 1) end
                  val () = fillP 0
                  fun updG k =
                    if k >= kClasses then ()
                    else
                      let
                        val pk = RealArray.sub (probsArr, i * kClasses + k)
                        val diff = (if yi = k then 1.0 else 0.0) - pk
                        val gOff = (k - 1) * p
                        fun updJ j =
                          if j >= p then ()
                          else
                            (RealArray.update (gArr, gOff + j, RealArray.sub (gArr, gOff + j) - diff * RealVector.sub (xv, off + j));
                             updJ (j + 1))
                      in updJ 0; updG (k + 1) end
                  val () = updG 1
                in
                  rowLoop (i + 1, llAcc + llI)
                end
            val ll = rowLoop (0, 0.0)
          in
            (~ll, RealArray.vector gArr, RealArray.vector probsArr)
          end

        fun assembleHessian (probs : RealVector.vector) : RealVector.vector =
          let
            val hArr = RealArray.array (pTot * pTot, 0.0)
            fun rowLoop i =
              if i >= n then ()
              else
                let
                  val off = i * p
                  val pOff = i * kClasses
                  fun loopK a =
                    if a >= km1 then ()
                    else
                      let
                        val pa = RealVector.sub (probs, pOff + a + 1)
                        fun loopM b =
                          if b < a then loopM (a)
                          else if b >= km1 then ()
                          else
                            let
                              val pb = RealVector.sub (probs, pOff + b + 1)
                              val w = if a = b then pa * (1.0 - pa) else ~(pa * pb)
                              val rBase = a * p
                              val cBase = b * p
                              fun updJ j =
                                if j >= p then ()
                                else
                                  let
                                    val xij = RealVector.sub (xv, off + j)
                                    val wx = w * xij
                                    fun updL l =
                                      if l >= p then ()
                                      else
                                        let
                                          val idx1 = (rBase + j) * pTot + (cBase + l)
                                          val addV = wx * RealVector.sub (xv, off + l)
                                        in
                                          RealArray.update (hArr, idx1, RealArray.sub (hArr, idx1) + addV);
                                          if a <> b then
                                            let val idx2 = (cBase + l) * pTot + (rBase + j)
                                            in RealArray.update (hArr, idx2, RealArray.sub (hArr, idx2) + addV) end
                                          else ();
                                          updL (l + 1)
                                        end
                                  in updL 0; updJ (j + 1) end
                            in updJ 0; loopM (b + 1) end
                      in loopM a; loopK (a + 1) end
                in loopK 0; rowLoop (i + 1) end
            val () = rowLoop 0
          in
            RealArray.vector hArr
          end

        val beta0 = RealVector.tabulate (pTot, fn _ => 0.0)
        fun newton (iter, beta) =
          let
            val (nll, grad, probs) = evalObjGrad beta
            val gInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 grad
          in
            if gInf <= Real.min (tol, 1.0e~9) then (beta, probs, nll, iter, true)
            else if iter >= maxIter then (beta, probs, nll, iter, gInf <= Real.max (tol, 1.0e~8))
            else
              let
                val hMat = assembleHessian probs
                val negGrad = RealVector.map ~ grad
                val step = solveSpdStep (pTot, hMat, negGrad)
                fun bt (k, s) =
                  if k > 25 then NONE
                  else
                    let
                      val bTry = RealVector.tabulate (pTot, fn j => RealVector.sub (beta, j) + s * RealVector.sub (step, j))
                      val (nllTry, _, _) = evalObjGrad bTry
                    in
                      if Real.isFinite nllTry andalso nllTry <= nll + 1.0e~12 then SOME bTry
                      else bt (k + 1, 0.5 * s)
                    end
              in
                case bt (0, 1.0) of
                  SOME bNext => newton (iter + 1, bNext)
                | NONE => (beta, probs, nll, iter, gInf <= Real.max (tol, 1.0e~8))
              end
          end
        val (betaFinal, probsFinal, nllFinal, iters, conv) = newton (0, beta0)
        val hFinal = assembleHessian probsFinal
        val cov = invertSymPd (pTot, hFinal)
      in
        {
          n = n,
          p = p,
          nClasses = kClasses,
          featureNames = fNames,
          beta = betaFinal,
          cov = cov,
          logLik = ~nllFinal,
          nullLogLik = nullLogLik,
          iterations = iters,
          converged = conv
        }
      end)

  fun mnlogitCoefTable (fit : mnlogit_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val km1 = #nClasses fit - 1
        val pTot = km1 * p
        val names = Vector.tabulate (pTot, fn idx =>
          let val k = idx div p + 1 val j = idx mod p
          in "class" ^ Int.toString k ^ ":" ^ Vector.sub (#featureNames fit, j) end)
        val aliased = Vector.tabulate (pTot, fn _ => false)
      in
        buildCoefRows (pTot, false, 0, 0.05, names, #beta fit, #cov fit, aliased)
      end)

  fun mnlogitSummary (fit : mnlogit_fit) =
    translateBoundary (fn () =>
      let
        val kTot = (#nClasses fit - 1) * #p fit
        val ll = #logLik fit
        val ll0 = #nullLogLik fit
        val nf = Real.fromInt (#n fit)
      in
        {
          n = #n fit,
          nClasses = #nClasses fit,
          dfResid = Int.max (0, (#nClasses fit - 1) * (#n fit - #p fit)),
          logLik = ll,
          nullLogLik = ll0,
          aic = ~2.0 * ll + 2.0 * Real.fromInt kTot,
          bic = ~2.0 * ll + Math.ln nf * Real.fromInt kTot,
          pseudoR2McFadden = if Real.abs ll0 > 1.0e~30 then 1.0 - ll / ll0 else nan,
          iterations = #iterations fit,
          converged = #converged fit
        }
      end)

  fun mnlogitPredict (fit : mnlogit_fit) (xNew : T.f64) : {probs : T.f64, classes : T.i64} =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val kClasses = #nClasses fit
        val (m, c) =
          case T.shape xNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if c <> p then StatsError.fail (StatsError.ShapeMismatch, "xNew columns mismatch model p")
          else if m > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xNew sample count exceeds limit")
          else ()
        val xnv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xnv)
        val beta = #beta fit
        val pArr = RealArray.array (m * kClasses, 0.0)
        val cArr = Array.array (m, Int64.fromInt 0)
        val etas = RealArray.array (kClasses, 0.0)
        fun rowLoop i =
          if i >= m then ()
          else
            let
              val off = i * p
              val () = RealArray.update (etas, 0, 0.0)
              fun compEta (k, mx) =
                if k >= kClasses then mx
                else
                  let
                    val bOff = (k - 1) * p
                    fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xnv, off + j) * RealVector.sub (beta, bOff + j))
                    val et = dot (0, 0.0)
                  in RealArray.update (etas, k, et); compEta (k + 1, Real.max (mx, et)) end
              val maxE = compEta (1, 0.0)
              fun sumE (k, a) = if k >= kClasses then a else sumE (k + 1, a + Math.exp (RealArray.sub (etas, k) - maxE))
              val lse = maxE + Math.ln (sumE (0, 0.0))
              fun fillP (k, bestK, bestP) =
                if k >= kClasses then Array.update (cArr, i, Int64.fromInt bestK)
                else
                  let
                    val pk = Math.exp (RealArray.sub (etas, k) - lse)
                    val () = RealArray.update (pArr, i * kClasses + k, pk)
                  in
                    if pk > bestP then fillP (k + 1, k, pk) else fillP (k + 1, bestK, bestP)
                  end
            in
              fillP (0, 0, ~1.0); rowLoop (i + 1)
            end
        val () = rowLoop 0
      in
        {probs = T.fromRealVector ([m, kClasses], RealArray.vector pArr),
         classes = T.fromVector D.i64 ([m], Array.vector cArr)}
      end)

  (* ---- Ordinal Regression (Cumulative Link / polr) ---- *)

  (* Returns (F(z), 1 - F(z), F'(z), F''(z)) with tail-accurate survival 1 - F(z). *)
  fun cdfSurvLinkEval (el : eff_link, z : real) : real * real * real * real =
    case el of
      ELLogit =>
        let
          val f = Special.expit z
          val s = Special.expit (~z)
          val d = f * s
        in (f, s, d, d * (s - f)) end
    | ELProbit =>
        let
          val f = 0.5 * Special.erfc (~z / sqrt2)
          val s = 0.5 * Special.erfc (z / sqrt2)
          val d = invSqrt2Pi * safeExp (~0.5 * z * z)
        in (f, s, d, ~z * d) end
    | ELCloglog =>
        if z > 6.5 then (1.0, 0.0, 0.0, 0.0)
        else if z < ~500.0 then (0.0, 1.0, 0.0, 0.0)
        else
          let
            val ez = Math.exp z
            val f = ~(Special.expm1 (~ez))
            val s = Math.exp (~ez)
            val d = Math.exp (z - ez)
          in (f, s, d, (1.0 - ez) * d) end
    | ELCauchit =>
        let
          val (f, s) =
            if z > 1.0 then
              let val sv = Math.atan (1.0 / z) / Math.pi in (1.0 - sv, sv) end
            else if z < ~1.0 then
              let val fv = Math.atan (~1.0 / z) / Math.pi in (fv, 1.0 - fv) end
            else
              (0.5 + Math.atan z / Math.pi, 0.5 - Math.atan z / Math.pi)
          val (d, dd) =
            if Real.abs z > 1.0e150 then (0.0, 0.0)
            else
              let
                val q = 1.0 + z * z
                val dv = 1.0 / (Math.pi * q)
              in (dv, (~2.0 * z / q) * dv) end
        in (f, s, d, dd) end
    | _ => (0.5, 0.5, 0.0, 0.0)

  fun cdfLinkInv (el : eff_link, p : real) : real =
    case el of
      ELLogit => Special.logit p
    | ELProbit => Dist.quantile stdNormal p
    | ELCloglog => Math.ln (~(Special.log1p (~p)))
    | ELCauchit => Math.tan (Math.pi * (p - 0.5))
    | _ => 0.0

  fun fitOrdinal {link : link, x : T.f64, y : T.i64, featureNames : string vector option, maxIter : int, tol : real} : ordinal_fit =
    translateBoundary (fn () =>
      let
        val () = checkTolMaxIter (tol, maxIter)
        val el =
          case link of
            LinkCanonical => ELLogit
          | LinkLogit => ELLogit
          | LinkProbit => ELProbit
          | LinkCloglog => ELCloglog
          | LinkCauchit => ELCauchit
          | _ => StatsError.fail (StatsError.InvalidConfig, "ordinal model requires Logit, Probit, Cloglog, or Cauchit link")
        val (n, p) =
          case T.shape x of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "x must be a 2-D [n, p] tensor")
        val yvI = checkI64Vec ("y", n, y)
        val () =
          if n <= 0 orelse p <= 0 then StatsError.fail (StatsError.EmptyData, "x and y must be non-empty")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "sample count exceeds limit")
          else if p > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "feature count exceeds limit")
          else ()
        val xv = T.toRealVector x
        val () = checkFiniteVec ("x", xv)
        val () =
          let
            fun chk j =
              if j >= p then ()
              else if isColConstant (n, p, xv, j) then
                StatsError.fail (StatsError.RankDeficient, "ordinal model includes thresholds; omit constant intercept column from x")
              else chk (j + 1)
          in chk 0 end
        val fNames =
          case featureNames of
            NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
          | SOME fnms =>
              if Vector.length fnms <> p then StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch")
              else fnms
        val n64 = Int64.fromInt n
        val zero64 = Int64.fromInt 0
        val yArr = Array.tabulate (n, fn i =>
          let val v = Vector.sub (yvI, i)
          in
            if Int64.< (v, zero64) orelse Int64.>= (v, n64) then
              StatsError.fail (StatsError.InvalidInput, "ordinal y must contain integer class labels 0 .. K-1 with K >= 2")
            else Int64.toInt v
          end)
        val maxC = Array.foldl Int.max ~1 yArr
        val () =
          if maxC < 1 then
            StatsError.fail (StatsError.InvalidInput, "ordinal y must contain integer class labels 0 .. K-1 with K >= 2")
          else ()
        val kClasses = maxC + 1
        val () =
          if kClasses > #maxGroups lim then
            StatsError.fail (StatsError.LimitExceeded, "class count exceeds limit")
          else ()
        val km1 = kClasses - 1
        val pTot = p + km1
        val () =
          if pTot > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "parameter count exceeds limit")
          else ()
        val counts = Array.array (kClasses, 0)
        val () = Array.app (fn c => Array.update (counts, c, Array.sub (counts, c) + 1)) yArr
        val () =
          let fun chk k = if k >= kClasses then () else if Array.sub (counts, k) = 0 then
                StatsError.fail (StatsError.InvalidInput, "all classes 0 .. K-1 must appear in y") else chk (k + 1)
          in chk 0 end
        val nullLogLik =
          let val nf = Real.fromInt n
          in Array.foldl (fn (c, acc) => acc + Real.fromInt c * Math.ln (Real.fromInt c / nf)) 0.0 counts end

        (* Unconstrained parameterization: beta[0..p-1], alpha0 = u0, alpha_k = alpha_{k-1} + exp(u_k) *)
        fun unpackThresholds (u : RealVector.vector) : RealVector.vector =
          let
            val arr = RealArray.array (km1, 0.0)
            val a0 = RealVector.sub (u, p)
            val () = RealArray.update (arr, 0, a0)
            fun loop (k, prev) =
              if k >= km1 then ()
              else
                let val ak = prev + Math.exp (clamp (~20.0, 20.0, RealVector.sub (u, p + k)))
                in RealArray.update (arr, k, ak); loop (k + 1, ak) end
            val () = loop (1, a0)
          in RealArray.vector arr end

        fun evalDirect (beta : RealVector.vector, alphas : RealVector.vector) : real * RealVector.vector * RealVector.vector =
          let
            val gArr = RealArray.array (pTot, 0.0)
            fun rowLoop (i, llAcc) =
              if i >= n then llAcc
              else
                let
                  val off = i * p
                  fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, off + j) * RealVector.sub (beta, j))
                  val eta = dot (0, 0.0)
                  val yi = Array.sub (yArr, i)
                  val (fHi, sHi, dHi, _) =
                    if yi = km1 then (1.0, 0.0, 0.0, 0.0)
                    else cdfSurvLinkEval (el, RealVector.sub (alphas, yi) - eta)
                  val (fLo, sLo, dLo, _) =
                    if yi = 0 then (0.0, 1.0, 0.0, 0.0)
                    else cdfSurvLinkEval (el, RealVector.sub (alphas, yi - 1) - eta)
                  val prob =
                    if yi = 0 then fHi
                    else if yi = km1 then sLo
                    else if fLo > 0.5 then sLo - sHi
                    else fHi - fLo
                in
                  if prob <= 1.0e~300 then
                    rowLoop (i + 1, llAcc - 700.0)
                  else
                    let
                      val dEta = (dLo - dHi) / prob
                      fun updB j =
                        if j >= p then ()
                        else
                          (RealArray.update (gArr, j, RealArray.sub (gArr, j) - dEta * RealVector.sub (xv, off + j));
                           updB (j + 1))
                      val () = updB 0
                      val () =
                        if yi < km1 then
                          RealArray.update (gArr, p + yi, RealArray.sub (gArr, p + yi) - dHi / prob)
                        else ()
                      val () =
                        if yi > 0 then
                          RealArray.update (gArr, p + yi - 1, RealArray.sub (gArr, p + yi - 1) + dLo / prob)
                        else ()
                    in
                      rowLoop (i + 1, llAcc + Math.ln prob)
                    end
                end
            val ll = rowLoop (0, 0.0)
          in
            (~ll, RealArray.vector gArr, alphas)
          end

        fun evalUnconstrained (u : RealVector.vector) : real * RealVector.vector =
          let
            val beta = RealVector.tabulate (p, fn j => RealVector.sub (u, j))
            val alphas = unpackThresholds u
            val (nll, gDirect, _) = evalDirect (beta, alphas)
            val gU = RealArray.array (pTot, 0.0)
            val () =
              let fun cp j = if j >= p then () else (RealArray.update (gU, j, RealVector.sub (gDirect, j)); cp (j + 1))
              in cp 0 end
            (* Chain rule: d(alpha_m)/d(u_0) = 1 for all m >= 0; d(alpha_m)/d(u_k) = exp(u_k) for m >= k *)
            val () =
              let
                fun sumFrom (m, acc) =
                  if m < 0 then ()
                  else
                    let val acc' = acc + RealVector.sub (gDirect, p + m)
                    in
                      if m = 0 then RealArray.update (gU, p, acc')
                      else RealArray.update (gU, p + m, acc' * Math.exp (clamp (~20.0, 20.0, RealVector.sub (u, p + m))));
                      sumFrom (m - 1, acc')
                    end
              in sumFrom (km1 - 1, 0.0) end
          in
            (nll, RealArray.vector gU)
          end

        val initAlphas =
          let
            val arr = RealArray.array (km1, 0.0)
            val nf = Real.fromInt n
            fun loop (k, cum) =
              if k >= km1 then ()
              else
                let val c = cum + Array.sub (counts, k)
                in RealArray.update (arr, k, cdfLinkInv (el, Real.fromInt c / nf)); loop (k + 1, c) end
            val () = loop (0, 0)
          in RealArray.vector arr end
        val initU = RealVector.tabulate (pTot, fn j =>
          if j < p then 0.0
          else if j = p then RealVector.sub (initAlphas, 0)
          else Math.ln (Real.max (1.0e~3, RealVector.sub (initAlphas, j - p) - RealVector.sub (initAlphas, j - p - 1))))

        val lbfgsBudget = Int.min (12, maxIter)
        val optRes = runLbfgs {
          objective = fn u => #1 (evalUnconstrained u),
          grad = fn u => #2 (evalUnconstrained u),
          initial = initU,
          historySize = 10,
          gradTol = Real.min (tol, 1.0e~10),
          stepTol = 1.0e~12,
          maxIter = lbfgsBudget
        }

        val betaInit = RealVector.tabulate (p, fn j => RealVector.sub (#params optRes, j))
        val alphaInit = unpackThresholds (#params optRes)

        fun directHessian (beta : RealVector.vector, alphas : RealVector.vector) : RealVector.vector =
          let
            val hArr = RealArray.array (pTot * pTot, 0.0)
            fun addH (r, c, v) =
              RealArray.update (hArr, r * pTot + c, RealArray.sub (hArr, r * pTot + c) + v)
            fun rowLoop i =
              if i >= n then ()
              else
                let
                  val off = i * p
                  fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, off + j) * RealVector.sub (beta, j))
                  val eta = dot (0, 0.0)
                  val yi = Array.sub (yArr, i)
                  val (fHi, sHi, dHi, ddHi) =
                    if yi = km1 then (1.0, 0.0, 0.0, 0.0)
                    else cdfSurvLinkEval (el, RealVector.sub (alphas, yi) - eta)
                  val (fLo, sLo, dLo, ddLo) =
                    if yi = 0 then (0.0, 1.0, 0.0, 0.0)
                    else cdfSurvLinkEval (el, RealVector.sub (alphas, yi - 1) - eta)
                  val probRaw =
                    if yi = 0 then fHi
                    else if yi = km1 then sLo
                    else if fLo > 0.5 then sLo - sHi
                    else fHi - fLo
                  val prob = Real.max (1.0e~300, probRaw)
                  val invP = 1.0 / prob
                  (* Derivatives of -log(prob) wrt eta and alpha_hi, alpha_lo *)
                  val dEta = (dLo - dHi) * invP
                  val d2Eta = ((ddHi - ddLo) * invP) - dEta * dEta
                  val d2Beta = ~d2Eta
                  fun bb j =
                    if j >= p then ()
                    else
                      let
                        val xj = RealVector.sub (xv, off + j)
                        fun inner k =
                          if k >= p then ()
                          else (addH (j, k, d2Beta * xj * RealVector.sub (xv, off + k)); inner (k + 1))
                      in inner 0; bb (j + 1) end
                  val () = bb 0
                  val dAHi = dHi * invP
                  val dALo = ~dLo * invP
                  val () =
                    if yi < km1 then
                      let
                        val d2Hi = ~(ddHi * invP - dAHi * dAHi)
                        val d2EtaHi = ~(~ddHi * invP - dEta * dAHi)
                        fun bHi j =
                          if j >= p then ()
                          else
                            let val v = d2EtaHi * RealVector.sub (xv, off + j)
                            in addH (j, p + yi, v); addH (p + yi, j, v); bHi (j + 1) end
                      in addH (p + yi, p + yi, d2Hi); bHi 0 end
                    else ()
                  val () =
                    if yi > 0 then
                      let
                        val d2Lo = ~( ~ddLo * invP - dALo * dALo)
                        val d2EtaLo = ~(ddLo * invP - dEta * dALo)
                        fun bLo j =
                          if j >= p then ()
                          else
                            let val v = d2EtaLo * RealVector.sub (xv, off + j)
                            in addH (j, p + yi - 1, v); addH (p + yi - 1, j, v); bLo (j + 1) end
                      in addH (p + yi - 1, p + yi - 1, d2Lo); bLo 0 end
                    else ()
                  val () =
                    if yi > 0 andalso yi < km1 then
                      let val d2HiLo = dAHi * dALo
                      in addH (p + yi, p + yi - 1, d2HiLo); addH (p + yi - 1, p + yi, d2HiLo) end
                    else ()
                in
                  rowLoop (i + 1)
                end
            val () = rowLoop 0
          in
            RealArray.vector hArr
          end

        val polishMax = Int.max (0, maxIter - #iterations optRes)

        fun polish (iter, beta, alphas) =
          let
            val (nll, grad, _) = evalDirect (beta, alphas)
            val gInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 grad
          in
            if gInf <= Real.min (tol, 1.0e~10) then
              (beta, alphas, nll, iter, true)
            else if iter >= polishMax then
              (beta, alphas, nll, iter, gInf <= Real.max (tol, 1.0e~8))
            else
              let
                val h = directHessian (beta, alphas)
                val step = solveSpdStep (pTot, h, RealVector.map ~ grad)
                fun bt (k, s) =
                  if k > 20 then NONE
                  else
                    let
                      val bTry = RealVector.tabulate (p, fn j => RealVector.sub (beta, j) + s * RealVector.sub (step, j))
                      val aTry = RealVector.tabulate (km1, fn j => RealVector.sub (alphas, j) + s * RealVector.sub (step, p + j))
                      fun isOrdered j = if j >= km1 then true else RealVector.sub (aTry, j) > RealVector.sub (aTry, j - 1) andalso isOrdered (j + 1)
                    in
                      if not (isOrdered 1) then bt (k + 1, 0.5 * s)
                      else
                        let val (nllTry, _, _) = evalDirect (bTry, aTry)
                        in if Real.isFinite nllTry andalso nllTry <= nll + 1.0e~12 then SOME (bTry, aTry) else bt (k + 1, 0.5 * s) end
                    end
              in
                case bt (0, 1.0) of
                  SOME (bN, aN) => polish (iter + 1, bN, aN)
                | NONE => (beta, alphas, nll, iter, gInf <= Real.max (tol, 1.0e~8))
              end
          end

        val (betaFinal, alphasFinal, nllFinal, pIters, conv) = polish (0, betaInit, alphaInit)
        val hFinal = directHessian (betaFinal, alphasFinal)
        val covFinal = invertSymPd (pTot, hFinal)
      in
        {
          n = n,
          p = p,
          nClasses = kClasses,
          effLink = el,
          featureNames = fNames,
          beta = betaFinal,
          thresholds = alphasFinal,
          cov = covFinal,
          logLik = ~nllFinal,
          nullLogLik = nullLogLik,
          iterations = #iterations optRes + pIters,
          converged = conv
        }
      end)

  fun ordinalCoefTable (fit : ordinal_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val km1 = #nClasses fit - 1
        val pTot = p + km1
        val names = Vector.tabulate (pTot, fn j =>
          if j < p then Vector.sub (#featureNames fit, j)
          else Int.toString (j - p) ^ "|" ^ Int.toString (j - p + 1))
        val paramsAll = RealVector.tabulate (pTot, fn j =>
          if j < p then RealVector.sub (#beta fit, j)
          else RealVector.sub (#thresholds fit, j - p))
        val aliased = Vector.tabulate (pTot, fn _ => false)
      in
        buildCoefRows (pTot, false, 0, 0.05, names, paramsAll, #cov fit, aliased)
      end)

  fun ordinalSummary (fit : ordinal_fit) =
    translateBoundary (fn () =>
      let
        val kTot = #p fit + #nClasses fit - 1
        val ll = #logLik fit
        val nf = Real.fromInt (#n fit)
      in
        {
          n = #n fit,
          nClasses = #nClasses fit,
          dfResid = Int.max (0, #n fit - kTot),
          logLik = ll,
          nullLogLik = #nullLogLik fit,
          aic = ~2.0 * ll + 2.0 * Real.fromInt kTot,
          bic = ~2.0 * ll + Math.ln nf * Real.fromInt kTot,
          iterations = #iterations fit,
          converged = #converged fit
        }
      end)

  fun ordinalPredict (fit : ordinal_fit) (xNew : T.f64) : {probs : T.f64, classes : T.i64} =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val kClasses = #nClasses fit
        val km1 = kClasses - 1
        val (m, c) =
          case T.shape xNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if c <> p then StatsError.fail (StatsError.ShapeMismatch, "xNew columns mismatch model p")
          else if m > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xNew sample count exceeds limit")
          else ()
        val xnv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xnv)
        val beta = #beta fit
        val alphas = #thresholds fit
        val el = #effLink fit
        val pArr = RealArray.array (m * kClasses, 0.0)
        val cArr = Array.array (m, Int64.fromInt 0)
        fun rowLoop i =
          if i >= m then ()
          else
            let
              val off = i * p
              fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xnv, off + j) * RealVector.sub (beta, j))
              val eta = dot (0, 0.0)
              fun fillK (k, prevF, prevS, bestK, bestP) =
                if k >= kClasses then Array.update (cArr, i, Int64.fromInt bestK)
                else
                  let
                    val (curF, curS, _, _) =
                      if k = km1 then (1.0, 0.0, 0.0, 0.0)
                      else cdfSurvLinkEval (el, RealVector.sub (alphas, k) - eta)
                    val pkRaw =
                      if k = 0 then curF
                      else if k = km1 then prevS
                      else if prevF > 0.5 then prevS - curS
                      else curF - prevF
                    val pk = Real.max (0.0, pkRaw)
                    val () = RealArray.update (pArr, i * kClasses + k, pk)
                  in
                    if pk > bestP then fillK (k + 1, curF, curS, k, pk) else fillK (k + 1, curF, curS, bestK, bestP)
                  end
            in
              fillK (0, 0.0, 1.0, 0, ~1.0); rowLoop (i + 1)
            end
        val () = rowLoop 0
      in
        {probs = T.fromRealVector ([m, kClasses], RealArray.vector pArr),
         classes = T.fromVector D.i64 ([m], Array.vector cArr)}
      end)

  (* ---- Tobit Censored Normal Regression (Olsen 1978 Reparameterization) ---- *)

  fun invMills (z : real) : real =
    if z >= 0.0 then
      let
        val phi = invSqrt2Pi * Math.exp (~0.5 * z * z)
        val cdf = 0.5 * Special.erfc (~z / sqrt2)
      in phi / cdf end
    else
      sqrt2OverPi / Special.erfcx (~z / sqrt2)

  (* -lambda'(z) = lambda(z) * (z + lambda(z)) in (0, 1); use asymptotic series
     for z < -40 where z + lambda(z) suffers catastrophic cancellation. *)
  fun millsDeriv (z : real) : real =
    if z < ~40.0 then
      let val invZ2 = 1.0 / (z * z)
      in clamp (0.0, 1.0, 1.0 - invZ2 * (1.0 - invZ2 * (6.0 - 50.0 * invZ2))) end
    else
      let val lam = invMills z
      in clamp (0.0, 1.0, lam * (z + lam)) end

  fun fitTobit {lower : real option, upper : real option, x : T.f64, y : T.f64, featureNames : string vector option} : tobit_fit =
    translateBoundary (fn () =>
      let
        val () =
          case lower of
            SOME lo => if not (Real.isFinite lo) then StatsError.fail (StatsError.InvalidConfig, "lower bound must be finite") else ()
          | NONE => ()
        val () =
          case upper of
            SOME hi => if not (Real.isFinite hi) then StatsError.fail (StatsError.InvalidConfig, "upper bound must be finite") else ()
          | NONE => ()
        val () =
          case (lower, upper) of
            (SOME lo, SOME hi) =>
              if lo >= hi then StatsError.fail (StatsError.InvalidConfig, "Tobit requires lower < upper") else ()
          | _ => ()
        val (n, p, xv, yv, fNames) = checkDesignAndY (x, y, featureNames)
        val loEps = 1.0e~12
        (* Classify observations: ~1 = left censored, 1 = right censored, 0 = uncensored *)
        val status = Array.array (n, 0)
        val (nLeft, nRight, nUncens) =
          let
            fun loop (i, nl, nr, nu) =
              if i >= n then (nl, nr, nu)
              else
                let val yi = RealVector.sub (yv, i)
                in
                  case (lower, upper) of
                    (SOME lo, _) =>
                      if yi < lo - loEps then
                        StatsError.fail (StatsError.InvalidInput, "Tobit y contains values below lower bound")
                      else if yi <= lo + loEps then
                        (Array.update (status, i, ~1); loop (i + 1, nl + 1, nr, nu))
                      else
                        (case upper of
                           SOME hi =>
                             if yi > hi + loEps then StatsError.fail (StatsError.InvalidInput, "Tobit y contains values above upper bound")
                             else if yi >= hi - loEps then (Array.update (status, i, 1); loop (i + 1, nl, nr + 1, nu))
                             else (Array.update (status, i, 0); loop (i + 1, nl, nr, nu + 1))
                         | NONE => (Array.update (status, i, 0); loop (i + 1, nl, nr, nu + 1)))
                  | (NONE, SOME hi) =>
                      if yi > hi + loEps then StatsError.fail (StatsError.InvalidInput, "Tobit y contains values above upper bound")
                      else if yi >= hi - loEps then (Array.update (status, i, 1); loop (i + 1, nl, nr + 1, nu))
                      else (Array.update (status, i, 0); loop (i + 1, nl, nr, nu + 1))
                  | (NONE, NONE) => (Array.update (status, i, 0); loop (i + 1, nl, nr, nu + 1))
                end
          in loop (0, 0, 0, 0) end
        val () =
          if nUncens <= p then
            StatsError.fail (StatsError.InsufficientData, "Tobit requires more uncensored observations than parameters")
          else ()

        (* Initial OLS on all y for (gamma, tau) = (beta / sigma, 1 / sigma) *)
        val qr0 = solveWeightedQr (n, p, xv, yv, RealVector.tabulate (n, fn _ => 1.0))
        val () =
          if #rank qr0 < p then
            StatsError.fail (StatsError.RankDeficient, "Tobit design matrix x is rank deficient")
          else ()
        val sig0 =
          let
            val beta0 = #beta qr0
            fun ss (i, a) =
              if i >= n then Math.sqrt (Real.max (1.0e~4, a / Real.fromInt (Int.max (1, n - p))))
              else
                let
                  val off = i * p
                  fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, off + j) * RealVector.sub (beta0, j))
                  val d = RealVector.sub (yv, i) - dot (0, 0.0)
                in ss (i + 1, a + d * d) end
          in ss (0, 0.0) end
        val tau0 = 1.0 / sig0
        val pTot = p + 1
        val initOlsen = RealVector.tabulate (pTot, fn j =>
          if j < p then RealVector.sub (#beta qr0, j) * tau0 else Math.ln tau0)

        (* Olsen (1978) log-likelihood in theta = (gamma, ln tau) *)
        fun evalOlsen (th : RealVector.vector) : real * RealVector.vector * RealVector.vector =
          let
            val lnTau = clamp (~20.0, 20.0, RealVector.sub (th, p))
            val tau = Math.exp lnTau
            val gArr = RealArray.array (pTot, 0.0)
            val hArr = RealArray.array (pTot * pTot, 0.0)
            fun addH (r, c, v) = RealArray.update (hArr, r * pTot + c, RealArray.sub (hArr, r * pTot + c) + v)
            fun rowLoop (i, llAcc) =
              if i >= n then llAcc
              else
                let
                  val off = i * p
                  fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xv, off + j) * RealVector.sub (th, j))
                  val xg = dot (0, 0.0)
                  val st = Array.sub (status, i)
                in
                  if st = ~1 then
                    let
                      val a = Option.valOf lower
                      val z = tau * a - xg
                      val ll = Special.logNdtr z
                      val lam = invMills z
                      val dLam = millsDeriv z (* -lambda'(z) in (0, 1) *)
                      fun updJ j =
                        if j >= p then ()
                        else
                          let
                            val xj = RealVector.sub (xv, off + j)
                            val () = RealArray.update (gArr, j, RealArray.sub (gArr, j) + lam * xj)
                            val () = addH (j, p, ~(tau * a * dLam * xj))
                            val () = addH (p, j, ~(tau * a * dLam * xj))
                            fun updK k =
                              if k >= p then ()
                              else (addH (j, k, dLam * xj * RealVector.sub (xv, off + k)); updK (k + 1))
                          in updK 0; updJ (j + 1) end
                      val () = updJ 0
                      val () = RealArray.update (gArr, p, RealArray.sub (gArr, p) - tau * a * lam)
                      val () = addH (p, p, tau * tau * a * a * dLam - tau * a * lam)
                    in rowLoop (i + 1, llAcc + ll) end
                  else if st = 1 then
                    let
                      val b = Option.valOf upper
                      val z = xg - tau * b
                      val ll = Special.logNdtr z
                      val lam = invMills z
                      val dLam = millsDeriv z
                      fun updJ j =
                        if j >= p then ()
                        else
                          let
                            val xj = RealVector.sub (xv, off + j)
                            val () = RealArray.update (gArr, j, RealArray.sub (gArr, j) - lam * xj)
                            val () = addH (j, p, ~(tau * b * dLam * xj))
                            val () = addH (p, j, ~(tau * b * dLam * xj))
                            fun updK k =
                              if k >= p then ()
                              else (addH (j, k, dLam * xj * RealVector.sub (xv, off + k)); updK (k + 1))
                          in updK 0; updJ (j + 1) end
                      val () = updJ 0
                      val () = RealArray.update (gArr, p, RealArray.sub (gArr, p) + tau * b * lam)
                      val () = addH (p, p, tau * tau * b * b * dLam + tau * b * lam)
                    in rowLoop (i + 1, llAcc + ll) end
                  else
                    let
                      val yi = RealVector.sub (yv, i)
                      val r = tau * yi - xg
                      val ll = lnTau - 0.5 * ln2Pi - 0.5 * r * r
                      fun updJ j =
                        if j >= p then ()
                        else
                          let
                            val xj = RealVector.sub (xv, off + j)
                            val () = RealArray.update (gArr, j, RealArray.sub (gArr, j) - r * xj)
                            val () = addH (j, p, ~(tau * yi * xj))
                            val () = addH (p, j, ~(tau * yi * xj))
                            fun updK k =
                              if k >= p then ()
                              else (addH (j, k, xj * RealVector.sub (xv, off + k)); updK (k + 1))
                          in updK 0; updJ (j + 1) end
                      val () = updJ 0
                      val () = RealArray.update (gArr, p, RealArray.sub (gArr, p) - (1.0 - r * tau * yi))
                      val () = addH (p, p, tau * tau * yi * yi + r * tau * yi)
                    in rowLoop (i + 1, llAcc + ll) end
                end
            val ll = rowLoop (0, 0.0)
          in
            (~ll, RealArray.vector gArr, RealArray.vector hArr)
          end

        val lbfgsRes = runLbfgs {
          objective = fn th => #1 (evalOlsen th),
          grad = fn th => #2 (evalOlsen th),
          initial = initOlsen,
          historySize = 10,
          gradTol = 1.0e~10,
          stepTol = 1.0e~12,
          maxIter = 300
        }

        fun polish (iter, th) =
          let
            val (nll, grad, hMat) = evalOlsen th
            val gInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 grad
          in
            if gInf <= 1.0e~10 orelse iter >= 20 then (th, nll, gInf <= 1.0e~8)
            else
              let
                val step = solveSpdStep (pTot, hMat, RealVector.map ~ grad)
                fun bt (k, s) =
                  if k > 20 then NONE
                  else
                    let
                      val thTry = RealVector.tabulate (pTot, fn j => RealVector.sub (th, j) + s * RealVector.sub (step, j))
                      val (nllTry, _, _) = evalOlsen thTry
                    in
                      if Real.isFinite nllTry andalso nllTry <= nll + 1.0e~12 then SOME thTry
                      else bt (k + 1, 0.5 * s)
                    end
              in
                case bt (0, 1.0) of
                  SOME thN => polish (iter + 1, thN)
                | NONE => (th, nll, gInf <= 1.0e~8)
              end
          end

        val (thFinal, nllFinal, conv) = polish (0, #params lbfgsRes)
        val (_, _, hOlsen) = evalOlsen thFinal
        val covOlsen = invertSymPd (pTot, hOlsen)
        val tauHat = Math.exp (RealVector.sub (thFinal, p))
        val sigHat = 1.0 / tauHat
        val betaHat = RealVector.tabulate (p, fn j => RealVector.sub (thFinal, j) * sigHat)

        (* Delta method from (gamma, ln tau) -> beta = gamma * exp(-ln tau):
           d beta_j / d gamma_k = sigHat * delta_{jk}, d beta_j / d (ln tau) = -betaHat_j *)
        val jac = T.fromRealVector ([p, pTot], RealVector.tabulate (p * pTot, fn idx =>
          let val j = idx div pTot val k = idx mod pTot
          in if k = j then sigHat else if k = p then ~(RealVector.sub (betaHat, j)) else 0.0 end))
        val covOlsenT = T.fromRealVector ([pTot, pTot], covOlsen)
        val jc = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = jac, b = covOlsenT, beta = 0.0, c = NONE}
        val covBetaT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = jc, b = jac, beta = 0.0, c = NONE}
      in
        {
          n = n,
          p = p,
          lower = lower,
          upper = upper,
          nLeftCensored = nLeft,
          nRightCensored = nRight,
          nUncensored = nUncens,
          featureNames = fNames,
          beta = betaHat,
          sigma = sigHat,
          covBeta = T.toRealVector covBetaT,
          logLik = ~nllFinal,
          converged = conv
        }
      end)

  fun tobitCoefTable (fit : tobit_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val aliased = Vector.tabulate (p, fn _ => false)
      in
        buildCoefRows (p, false, 0, 0.05, #featureNames fit, #beta fit, #covBeta fit, aliased)
      end)

  fun tobitSummary (fit : tobit_fit) =
    translateBoundary (fn () =>
      let
        val k = Real.fromInt (#p fit + 1)
        val nf = Real.fromInt (#n fit)
        val ll = #logLik fit
      in
        {
          n = #n fit,
          nLeftCensored = #nLeftCensored fit,
          nRightCensored = #nRightCensored fit,
          nUncensored = #nUncensored fit,
          sigma = #sigma fit,
          logLik = ll,
          aic = ~2.0 * ll + 2.0 * k,
          bic = ~2.0 * ll + Math.ln nf * k,
          converged = #converged fit
        }
      end)

  fun tobitPredict (fit : tobit_fit) (xNew : T.f64) : {latent : T.f64, expected : T.f64, se : T.f64} =
    translateBoundary (fn () =>
      let
        val p = #p fit
        val (m, c) =
          case T.shape xNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xNew must be a 2-D [m, p] tensor")
        val () =
          if c <> p then StatsError.fail (StatsError.ShapeMismatch, "xNew columns mismatch model p")
          else if m > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xNew sample count exceeds limit")
          else ()
        val xnv = T.toRealVector xNew
        val () = checkFiniteVec ("xNew", xnv)
        val beta = #beta fit
        val cov = #covBeta fit
        val sigmaVal = #sigma fit
        val latArr = RealArray.array (m, 0.0)
        val expArr = RealArray.array (m, 0.0)
        val seArr = RealArray.array (m, 0.0)
        fun rowLoop i =
          if i >= m then ()
          else
            let
              val off = i * p
              fun dot (j, a) = if j >= p then a else dot (j + 1, a + RealVector.sub (xnv, off + j) * RealVector.sub (beta, j))
              val mu = dot (0, 0.0)
              fun quad (j, a) =
                if j >= p then a
                else
                  let
                    val xj = RealVector.sub (xnv, off + j)
                    fun inner (k, b) = if k >= p then b else inner (k + 1, b + RealVector.sub (cov, j * p + k) * RealVector.sub (xnv, off + k))
                  in quad (j + 1, a + xj * inner (0, 0.0)) end
              val seLat = Math.sqrt (Real.max (0.0, quad (0, 0.0)))
              val ey =
                case (#lower fit, #upper fit) of
                  (NONE, NONE) => mu
                | (SOME a, NONE) =>
                    let
                      val z = (mu - a) / sigmaVal
                      val pUn = 0.5 * Special.erfc (~z / sqrt2)
                      val phi = invSqrt2Pi * safeExp (~0.5 * z * z)
                    in pUn * mu + sigmaVal * phi + (1.0 - pUn) * a end
                | (NONE, SOME b) =>
                    let
                      val z = (b - mu) / sigmaVal
                      val pUn = 0.5 * Special.erfc (~z / sqrt2)
                      val phi = invSqrt2Pi * safeExp (~0.5 * z * z)
                    in pUn * mu - sigmaVal * phi + (1.0 - pUn) * b end
                | (SOME a, SOME b) =>
                    let
                      val za = (a - mu) / sigmaVal
                      val zb = (b - mu) / sigmaVal
                      val fa = 0.5 * Special.erfc (~za / sqrt2)
                      val fb = 0.5 * Special.erfc (~zb / sqrt2)
                      val pa = invSqrt2Pi * safeExp (~0.5 * za * za)
                      val pb = invSqrt2Pi * safeExp (~0.5 * zb * zb)
                    in a * fa + b * (1.0 - fb) + (fb - fa) * mu + sigmaVal * (pa - pb) end
            in
              RealArray.update (latArr, i, mu);
              RealArray.update (expArr, i, ey);
              RealArray.update (seArr, i, seLat);
              rowLoop (i + 1)
            end
        val () = rowLoop 0
      in
        {
          latent = T.fromRealVector ([m], RealArray.vector latArr),
          expected = T.fromRealVector ([m], RealArray.vector expArr),
          se = T.fromRealVector ([m], RealArray.vector seArr)
        }
      end)

  (* ---- Heckman Sample-Selection Model (2-Step & Full MLE) ---- *)

  fun fitHeckman {method : string, xOutcome : T.f64, yOutcome : T.f64, xSelect : T.f64, selected : T.i64} : heckman_fit =
    translateBoundary (fn () =>
      let
        val mLower = String.map Char.toLower method
        val isMle =
          if mLower = "mle" then true
          else if mLower = "twostep" orelse mLower = "2step" then false
          else StatsError.fail (StatsError.InvalidConfig, "Heckman method must be \"twostep\" or \"mle\"")
        val (n, pOut, xOutV, yOutV, outNames) = checkDesignAndY (xOutcome, yOutcome, NONE)
        val (ns, pSel) =
          case T.shape xSelect of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xSelect must be a 2-D [n, pSel] tensor")
        val () =
          if ns <> n then StatsError.fail (StatsError.ShapeMismatch, "xSelect row count must match xOutcome")
          else if pSel <= 0 then StatsError.fail (StatsError.EmptyData, "xSelect must have at least 1 column")
          else if pSel > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "xSelect columns exceed limit")
          else ()
        val xSelV = T.toRealVector xSelect
        val () = checkFiniteVec ("xSelect", xSelV)
        val selI = checkI64Vec ("selected", n, selected)
        val zero64 = Int64.fromInt 0
        val one64 = Int64.fromInt 1
        val selFlags = Array.tabulate (n, fn i =>
          let val v = Vector.sub (selI, i)
          in
            if v = zero64 then 0
            else if v = one64 then 1
            else StatsError.fail (StatsError.InvalidInput, "selected entries must be 0 or 1")
          end)
        val nSel = Array.foldl (fn (v, a) => a + v) 0 selFlags
        val () =
          if nSel = 0 orelse nSel = n then
            StatsError.fail (StatsError.InsufficientData, "Heckman requires both selected (1) and unselected (0) observations")
          else if nSel <= pOut + 1 then
            StatsError.fail (StatsError.InsufficientData, "Heckman requires more selected observations than outcome parameters + 1")
          else ()

        (* Step 1: Probit selection model *)
        val ySelVec = RealVector.tabulate (n, fn i => Real.fromInt (Array.sub (selFlags, i)))
        val probitIrls = runIrls (FamBinomial, ELProbit, n, pSel, xSelV, ySelVec, NONE, NONE, NONE, 100, 1.0e~10, NONE)
        val gamma0 = #beta probitIrls
        val vGamma = #bMat probitIrls

        val selIndices =
          let fun collect (i, a) = if i >= n then Vector.fromList (List.rev a)
                else if Array.sub (selFlags, i) = 1 then collect (i + 1, i :: a)
                else collect (i + 1, a)
          in collect (0, []) end

        val zGam = RealVector.tabulate (n, fn i =>
          let val off = i * pSel
              fun dot (j, a) = if j >= pSel then a else dot (j + 1, a + RealVector.sub (xSelV, off + j) * RealVector.sub (gamma0, j))
          in dot (0, 0.0) end)
        val imrAll = RealVector.map invMills zGam
        val deltaAll = RealVector.map millsDeriv zGam

        (* Step 2: OLS on selected rows [xOutcome, imr] *)
        val pW = pOut + 1
        val wMat = RealVector.tabulate (nSel * pW, fn idx =>
          let
            val r = idx div pW
            val c = idx mod pW
            val origI = Vector.sub (selIndices, r)
          in
            if c < pOut then RealVector.sub (xOutV, origI * pOut + c)
            else RealVector.sub (imrAll, origI)
          end)
        val ySelOut = RealVector.tabulate (nSel, fn r => RealVector.sub (yOutV, Vector.sub (selIndices, r)))
        val qr2 = solveWeightedQr (nSel, pW, wMat, ySelOut, RealVector.tabulate (nSel, fn _ => 1.0))
        val () =
          if #rank qr2 < pW then
            StatsError.fail (StatsError.RankDeficient, "Heckman second-stage outcome + IMR matrix is rank deficient")
          else ()
        val betaW = #beta qr2
        val betaOut2 = RealVector.tabulate (pOut, fn j => RealVector.sub (betaW, j))
        val betaLam2 = RealVector.sub (betaW, pOut)
        val rss2 =
          let
            fun ss (r, a) =
              if r >= nSel then a
              else
                let
                  val off = r * pW
                  fun dot (j, s) = if j >= pW then s else dot (j + 1, s + RealVector.sub (wMat, off + j) * RealVector.sub (betaW, j))
                  val d = RealVector.sub (ySelOut, r) - dot (0, 0.0)
                in ss (r + 1, a + d * d) end
          in ss (0, 0.0) end
        val deltaBar =
          let fun s (r, a) = if r >= nSel then a / Real.fromInt nSel
                else s (r + 1, a + RealVector.sub (deltaAll, Vector.sub (selIndices, r)))
          in s (0, 0.0) end
        val sig2Hat = Real.max (1.0e~12, rss2 / Real.fromInt nSel + betaLam2 * betaLam2 * deltaBar)
        val sig2Step = Math.sqrt sig2Hat
        val rho2Step = clamp (~0.9999, 0.9999, betaLam2 / sig2Step)

        (* Greene (1981) corrected covariance for 2-step *)
        val wT = T.fromRealVector ([nSel, pW], wMat)
        val dVec = RealVector.tabulate (nSel, fn r =>
          Real.max (0.0, 1.0 - rho2Step * rho2Step * RealVector.sub (deltaAll, Vector.sub (selIndices, r))))
        val wD = T.fromRealVector ([nSel, pW], RealVector.tabulate (nSel * pW, fn idx =>
          RealVector.sub (wMat, idx) * RealVector.sub (dVec, idx div pW)))
        val wtDw = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = wT, b = wD, beta = 0.0, c = NONE}
        val wDelta = T.fromRealVector ([nSel, pW], RealVector.tabulate (nSel * pW, fn idx =>
          RealVector.sub (wMat, idx) * RealVector.sub (deltaAll, Vector.sub (selIndices, idx div pW))))
        val z1 = T.fromRealVector ([nSel, pSel], RealVector.tabulate (nSel * pSel, fn idx =>
          let val r = idx div pSel val c = idx mod pSel
          in RealVector.sub (xSelV, Vector.sub (selIndices, r) * pSel + c) end))
        val wtDelZ = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = wDelta, b = z1, beta = 0.0, c = NONE}
        val vGamT = T.fromRealVector ([pSel, pSel], vGamma)
        val qMid = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = rho2Step * rho2Step,
                           a = wtDelZ, b = vGamT, beta = 0.0, c = NONE}
        val qTerm = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = qMid, b = wtDelZ, beta = 0.0, c = NONE}
        val innerSum = T.add (wtDw, qTerm)
        val wtWInv = T.fromRealVector ([pW, pW], #bMat qr2)
        val midCov = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = sig2Hat, a = wtWInv, b = innerSum, beta = 0.0, c = NONE}
        val cov2StepW = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = midCov, b = wtWInv, beta = 0.0, c = NONE})

        val outAllNames = Vector.tabulate (pOut + pSel + 1, fn j =>
          if j < pOut then "out:" ^ Vector.sub (outNames, j)
          else if j < pOut + pSel then "sel:z" ^ Int.toString (j - pOut)
          else "imr")
      in
        if not isMle then
          let
            val lamSe = Math.sqrt (Real.max (0.0, RealVector.sub (cov2StepW, pOut * pW + pOut)))
            val lamZ = if lamSe > 0.0 then betaLam2 / lamSe else 0.0
            val lamP = clamp (0.0, 1.0, 2.0 * Dist.sf stdNormal (Real.abs lamZ))
            val pAll = pOut + pSel + 1
            val covAllArr = RealArray.array (pAll * pAll, 0.0)
            val () =
              let
                fun cpO i = if i >= pOut then () else
                  let fun cpJ j = if j >= pOut then () else
                        (RealArray.update (covAllArr, i * pAll + j, RealVector.sub (cov2StepW, i * pW + j)); cpJ (j + 1))
                  in cpJ 0; cpO (i + 1) end
                fun cpS i = if i >= pSel then () else
                  let fun cpJ j = if j >= pSel then () else
                        (RealArray.update (covAllArr, (pOut + i) * pAll + (pOut + j), RealVector.sub (vGamma, i * pSel + j)); cpJ (j + 1))
                  in cpJ 0; cpS (i + 1) end
              in
                cpO 0; cpS 0;
                RealArray.update (covAllArr, (pOut + pSel) * pAll + (pOut + pSel), lamSe * lamSe)
              end
          in
            {
              n = n,
              nSelected = nSel,
              pOut = pOut,
              pSel = pSel,
              betaOut = betaOut2,
              betaSel = gamma0,
              sigma = sig2Step,
              rho = rho2Step,
              lambdaImr = betaLam2,
              lambdaSe = lamSe,
              lambdaPValue = lamP,
              covAll = RealArray.vector covAllArr,
              allNames = outAllNames,
              logLik = NONE,
              converged = #converged probitIrls
            }
          end
        else
          (* Full-information MLE over theta = [betaOut (pOut), gammaSel (pSel), lnSigma, atanhRho] *)
          let
            val pOpt = pOut + pSel + 2
            val atanhRho0 = 0.5 * Math.ln ((1.0 + clamp (~0.95, 0.95, rho2Step)) / (1.0 - clamp (~0.95, 0.95, rho2Step)))
            val initTheta = RealVector.tabulate (pOpt, fn j =>
              if j < pOut then RealVector.sub (betaOut2, j)
              else if j < pOut + pSel then RealVector.sub (gamma0, j - pOut)
              else if j = pOut + pSel then Math.ln sig2Step
              else atanhRho0)

            fun evalMle (th : RealVector.vector) : real * RealVector.vector =
              let
                val lnSig = clamp (~15.0, 15.0, RealVector.sub (th, pOut + pSel))
                val sigmaVal = Math.exp lnSig
                val aRho = clamp (~8.0, 8.0, RealVector.sub (th, pOut + pSel + 1))
                val rho = Math.tanh aRho
                val oneMinusRho2 = Real.max (1.0e~12, 1.0 - rho * rho)
                val sq1mR2 = Math.sqrt oneMinusRho2
                val dRhoDa = oneMinusRho2 (* sech^2(aRho) = 1 - rho^2 *)
                val gArr = RealArray.array (pOpt, 0.0)
                fun rowLoop (i, llAcc) =
                  if i >= n then llAcc
                  else
                    let
                      val sOff = i * pSel
                      fun dotS (j, a) = if j >= pSel then a else dotS (j + 1, a + RealVector.sub (xSelV, sOff + j) * RealVector.sub (th, pOut + j))
                      val zg = dotS (0, 0.0)
                    in
                      if Array.sub (selFlags, i) = 0 then
                        let
                          val ll = Special.logNdtr (~zg)
                          val lam = invMills (~zg)
                          fun updS j =
                            if j >= pSel then ()
                            else (RealArray.update (gArr, pOut + j, RealArray.sub (gArr, pOut + j) + lam * RealVector.sub (xSelV, sOff + j));
                                  updS (j + 1))
                        in updS 0; rowLoop (i + 1, llAcc + ll) end
                      else
                        let
                          val oOff = i * pOut
                          fun dotO (j, a) = if j >= pOut then a else dotO (j + 1, a + RealVector.sub (xOutV, oOff + j) * RealVector.sub (th, j))
                          val xb = dotO (0, 0.0)
                          val u = (RealVector.sub (yOutV, i) - xb) / sigmaVal
                          val r = (zg + rho * u) / sq1mR2
                          val ll = ~lnSig - 0.5 * ln2Pi - 0.5 * u * u + Special.logNdtr r
                          val lam = invMills r
                          val dLlDU = ~u + lam * (rho / sq1mR2)
                          val dLlDZg = lam / sq1mR2
                          val dLlDLnSig = ~1.0 - dLlDU * u
                          val dRDRho = (u + rho * zg) / (oneMinusRho2 * sq1mR2)
                          val dLlDA = lam * dRDRho * dRhoDa
                          fun updO j =
                            if j >= pOut then ()
                            else (RealArray.update (gArr, j, RealArray.sub (gArr, j) - (~(1.0 / sigmaVal) * dLlDU) * RealVector.sub (xOutV, oOff + j));
                                  updO (j + 1))
                          fun updS j =
                            if j >= pSel then ()
                            else (RealArray.update (gArr, pOut + j, RealArray.sub (gArr, pOut + j) - dLlDZg * RealVector.sub (xSelV, sOff + j));
                                  updS (j + 1))
                        in
                          updO 0; updS 0;
                          RealArray.update (gArr, pOut + pSel, RealArray.sub (gArr, pOut + pSel) - dLlDLnSig);
                          RealArray.update (gArr, pOut + pSel + 1, RealArray.sub (gArr, pOut + pSel + 1) - dLlDA);
                          rowLoop (i + 1, llAcc + ll)
                        end
                    end
                val ll = rowLoop (0, 0.0)
              in
                (~ll, RealArray.vector gArr)
              end

            val loOpt = Vector.tabulate (pOpt, fn j =>
              if j = pOut + pSel then SOME ~15.0
              else if j = pOut + pSel + 1 then SOME ~8.0
              else NONE)
            val hiOpt = Vector.tabulate (pOpt, fn j =>
              if j = pOut + pSel then SOME 15.0
              else if j = pOut + pSel + 1 then SOME 8.0
              else NONE)
            val optRes = TensorOptimize.lbfgsB {
              objective = fn th => #1 (evalMle (T.toRealVector th)),
              grad = fn th => T.fromRealVector ([pOpt], #2 (evalMle (T.toRealVector th))),
              initial = T.fromRealVector ([pOpt], initTheta),
              lower = loOpt,
              upper = hiOpt,
              historySize = 12,
              gradTol = 1.0e~10,
              stepTol = 1.0e~12,
              maxIter = 400
            }

            fun isBoundActive (th : RealVector.vector, grad : RealVector.vector, j : int) : bool =
              if j = pOut + pSel then
                let val v = RealVector.sub (th, j) val g = RealVector.sub (grad, j)
                in (v >= 14.999 andalso g <= 0.0) orelse (v <= ~14.999 andalso g >= 0.0) end
              else if j = pOut + pSel + 1 then
                let val v = RealVector.sub (th, j) val g = RealVector.sub (grad, j)
                in (v >= 7.999 andalso g <= 0.0) orelse (v <= ~7.999 andalso g >= 0.0) end
              else false

            fun kktGradInf (th : RealVector.vector, grad : RealVector.vector) : real =
              RealVector.foldli (fn (j, v, mx) =>
                if isBoundActive (th, grad, j) then mx else Real.max (mx, Real.abs v)) 0.0 grad

            fun freeIndices (th : RealVector.vector, grad : RealVector.vector) : int vector =
              let
                fun collect (j, acc) =
                  if j >= pOpt then Vector.fromList (List.rev acc)
                  else if isBoundActive (th, grad, j) then collect (j + 1, acc)
                  else collect (j + 1, j :: acc)
              in collect (0, []) end

            fun evalMleHessianSub (th : RealVector.vector, idxVec : int vector) : RealVector.vector =
              let
                val m = Vector.length idxVec
                val hArr = RealArray.array (m * m, 0.0)
                fun colLoop k =
                  if k >= m then ()
                  else
                    let
                      val j = Vector.sub (idxVec, k)
                      val tk = RealVector.sub (th, j)
                      val eps = 1.0e~6 * Real.max (1.0, Real.abs tk)
                      val tPlus = RealVector.tabulate (pOpt, fn idx => if idx = j then tk + eps else RealVector.sub (th, idx))
                      val tMinus = RealVector.tabulate (pOpt, fn idx => if idx = j then tk - eps else RealVector.sub (th, idx))
                      val gPlus = #2 (evalMle tPlus)
                      val gMinus = #2 (evalMle tMinus)
                      fun rowL r =
                        if r >= m then ()
                        else
                          let val i = Vector.sub (idxVec, r)
                          in RealArray.update (hArr, r * m + k, (RealVector.sub (gPlus, i) - RealVector.sub (gMinus, i)) / (2.0 * eps));
                             rowL (r + 1) end
                    in rowL 0; colLoop (k + 1) end
                val () = colLoop 0
              in
                RealVector.tabulate (m * m, fn idx =>
                  let val r = idx div m val c = idx mod m
                  in 0.5 * (RealArray.sub (hArr, r * m + c) + RealArray.sub (hArr, c * m + r)) end)
              end

            fun polishMle (iter, th) =
              let
                val (nll, grad) = evalMle th
                val gInf = kktGradInf (th, grad)
              in
                if gInf <= 1.0e~10 orelse iter >= 25 then (th, nll, gInf <= 1.0e~8)
                else
                  let
                    val fIdx = freeIndices (th, grad)
                    val nf = Vector.length fIdx
                    val h = evalMleHessianSub (th, fIdx)
                    val gAct = RealVector.tabulate (nf, fn k => ~(RealVector.sub (grad, Vector.sub (fIdx, k))))
                    val step = solveSpdStep (nf, h, gAct)
                    fun bt (k, s) =
                      if k > 20 then NONE
                      else
                        let
                          val thArr = RealArray.tabulate (pOpt, fn j => RealVector.sub (th, j))
                          fun addA idx =
                            if idx >= nf then ()
                            else
                              let val j = Vector.sub (fIdx, idx)
                              in RealArray.update (thArr, j, RealArray.sub (thArr, j) + s * RealVector.sub (step, idx)); addA (idx + 1) end
                          val () = addA 0
                          val () = RealArray.update (thArr, pOut + pSel, clamp (~15.0, 15.0, RealArray.sub (thArr, pOut + pSel)))
                          val () = RealArray.update (thArr, pOut + pSel + 1, clamp (~8.0, 8.0, RealArray.sub (thArr, pOut + pSel + 1)))
                          val thTry = RealArray.vector thArr
                          val (nllTry, gTry) = evalMle thTry
                          val gInfTry = kktGradInf (thTry, gTry)
                        in
                          if Real.isFinite nllTry andalso
                             (nllTry <= nll + 1.0e~12 orelse
                              (gInfTry < 0.9 * gInf andalso nllTry <= nll + 1.0e~8 * (1.0 + Real.abs nll))) then
                            SOME thTry
                          else bt (k + 1, 0.5 * s)
                        end
                  in
                    case bt (0, 1.0) of
                      SOME thN => polishMle (iter + 1, thN)
                    | NONE => (th, nll, gInf <= 1.0e~8)
                  end
              end

            val (thFinal, nllFinal, convMle) = polishMle (0, T.toRealVector (#params optRes))
            val sigFinal = Math.exp (clamp (~15.0, 15.0, RealVector.sub (thFinal, pOut + pSel)))
            val rhoFinal = Math.tanh (clamp (~8.0, 8.0, RealVector.sub (thFinal, pOut + pSel + 1)))
            val lamImrFinal = rhoFinal * sigFinal
            val betaOutF = RealVector.tabulate (pOut, fn j => RealVector.sub (thFinal, j))
            val betaSelF = RealVector.tabulate (pSel, fn j => RealVector.sub (thFinal, pOut + j))

            (* Central-difference Hessian of -logLik over theta *)
            val allIdx = Vector.tabulate (pOpt, fn j => j)
            val hTheta = evalMleHessianSub (thFinal, allIdx)
            val covTheta = invertSymPd (pOpt, hTheta)
            (* Map theta -> [betaOut, betaSel, lambda = rho * sigma] *)
            val pAll = pOut + pSel + 1
            val dRhoDa = 1.0 - rhoFinal * rhoFinal
            val jac = T.fromRealVector ([pAll, pOpt], RealVector.tabulate (pAll * pOpt, fn idx =>
              let val r = idx div pOpt val c = idx mod pOpt
              in
                if r < pOut + pSel then if r = c then 1.0 else 0.0
                else if c = pOut + pSel then rhoFinal * sigFinal
                else if c = pOut + pSel + 1 then sigFinal * dRhoDa
                else 0.0
              end))
            val covThetaT = T.fromRealVector ([pOpt, pOpt], covTheta)
            val jc = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = jac, b = covThetaT, beta = 0.0, c = NONE}
            val covAll = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = jc, b = jac, beta = 0.0, c = NONE})
            val lamSe = Math.sqrt (Real.max (0.0, RealVector.sub (covAll, (pAll - 1) * pAll + (pAll - 1))))
            val lamZ = if lamSe > 0.0 then lamImrFinal / lamSe else 0.0
            val lamP = clamp (0.0, 1.0, 2.0 * Dist.sf stdNormal (Real.abs lamZ))
          in
            {
              n = n,
              nSelected = nSel,
              pOut = pOut,
              pSel = pSel,
              betaOut = betaOutF,
              betaSel = betaSelF,
              sigma = sigFinal,
              rho = rhoFinal,
              lambdaImr = lamImrFinal,
              lambdaSe = lamSe,
              lambdaPValue = lamP,
              covAll = covAll,
              allNames = outAllNames,
              logLik = SOME (~nllFinal),
              converged = convMle
            }
          end
      end)

  fun heckmanCoefTable (fit : heckman_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val pOut = #pOut fit
        val pSel = #pSel fit
        val pAll = pOut + pSel + 1
        val ests = RealVector.tabulate (pAll, fn j =>
          if j < pOut then RealVector.sub (#betaOut fit, j)
          else if j < pOut + pSel then RealVector.sub (#betaSel fit, j - pOut)
          else #lambdaImr fit)
        val aliased = Vector.tabulate (pAll, fn _ => false)
      in
        buildCoefRows (pAll, false, 0, 0.05, #allNames fit, ests, #covAll fit, aliased)
      end)

  fun heckmanSummary (fit : heckman_fit) =
    translateBoundary (fn () =>
      {
        n = #n fit,
        nSelected = #nSelected fit,
        sigma = #sigma fit,
        rho = #rho fit,
        lambdaImr = #lambdaImr fit,
        lambdaSe = #lambdaSe fit,
        lambdaPValue = #lambdaPValue fit,
        logLik = #logLik fit,
        converged = #converged fit
      })

  fun heckmanPredict (fit : heckman_fit) {xOutcomeNew : T.f64, xSelectNew : T.f64 option}
    : {outcome : T.f64, selectionProb : T.f64} =
    translateBoundary (fn () =>
      let
        val pOut = #pOut fit
        val pSel = #pSel fit
        val (m, cOut) =
          case T.shape xOutcomeNew of
            [r, cols] => (r, cols)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "xOutcomeNew must be a 2-D [m, pOut] tensor")
        val () =
          if cOut <> pOut then StatsError.fail (StatsError.ShapeMismatch, "xOutcomeNew columns mismatch pOut")
          else if m > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "xOutcomeNew sample count exceeds limit")
          else ()
        val xoV = T.toRealVector xOutcomeNew
        val () = checkFiniteVec ("xOutcomeNew", xoV)
        val betaOut = #betaOut fit
        val outArr = RealArray.array (m, 0.0)
        fun outLoop i =
          if i >= m then ()
          else
            let
              val off = i * pOut
              fun dot (j, a) = if j >= pOut then a else dot (j + 1, a + RealVector.sub (xoV, off + j) * RealVector.sub (betaOut, j))
            in RealArray.update (outArr, i, dot (0, 0.0)); outLoop (i + 1) end
        val () = outLoop 0
        val selProb =
          case xSelectNew of
            NONE =>
              let val pBase = Real.fromInt (#nSelected fit) / Real.fromInt (#n fit)
              in T.full D.f64 ([m], pBase) end
          | SOME xs =>
              let
                val (ms, cSel) =
                  case T.shape xs of
                    [r, cols] => (r, cols)
                  | _ => StatsError.fail (StatsError.ShapeMismatch, "xSelectNew must be a 2-D [m, pSel] tensor")
                val () =
                  if ms <> m orelse cSel <> pSel then
                    StatsError.fail (StatsError.ShapeMismatch, "xSelectNew shape must match [m, pSel]")
                  else ()
                val xsV = T.toRealVector xs
                val () = checkFiniteVec ("xSelectNew", xsV)
                val betaSel = #betaSel fit
              in
                T.fromRealVector ([m], RealVector.tabulate (m, fn i =>
                  let
                    val off = i * pSel
                    fun dot (j, a) = if j >= pSel then a else dot (j + 1, a + RealVector.sub (xsV, off + j) * RealVector.sub (betaSel, j))
                  in 0.5 * Special.erfc (~(dot (0, 0.0)) / sqrt2) end))
              end
      in
        {outcome = T.fromRealVector ([m], RealArray.vector outArr), selectionProb = selProb}
      end)
end
