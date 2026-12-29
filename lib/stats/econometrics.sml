(* Instrumental-variables estimation (2SLS, LIML, Fuller, 2-step/iterated/CUE
   GMM, weak-IV & overidentification diagnostics), SUR/3SLS systems, and panel
   models (multi-way FE, Swamy-Arora/Nerlove RE, FD, Between, Arellano-Bond).

   Implements: ECONOMETRICS *)
structure Econometrics :> ECONOMETRICS =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  datatype gmm_mode =
      GmmTwoStep
    | GmmIterated of {maxIter : int, tol : real}
    | GmmCue

  datatype re_method =
      ReSwamyArora
    | ReNerlove

  type equation_spec = {
    y : Tensor.f64,
    x : Tensor.f64,
    featureNames : string vector option
  }

  type iv_fit = {
    method : string,
    n : int,
    nEff : int,
    p : int,
    kExog : int,
    kEndog : int,
    lExcl : int,
    lTotal : int,
    rank : int,
    dfResid : int,
    kClass : real option,
    y : RealVector.vector,
    x : RealVector.vector,
    xExog : RealVector.vector option,
    xEndog : RealVector.vector,
    zExcl : RealVector.vector,
    zFull : RealVector.vector,
    xInstr : RealVector.vector,
    weights : RealVector.vector option,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    bMat : RealVector.vector,
    cov : RealVector.vector,
    covType : Regression.cov_type,
    fitted : RealVector.vector,
    resid : RealVector.vector,
    residUsed : RealVector.vector,
    leverage : RealVector.vector,
    sigma : real,
    rSquared : real,
    adjRSquared : real,
    fStat : real,
    fPValue : real,
    jStatOpt : real option,
    gmmWeightOpt : (RealVector.vector * RealVector.vector) option,
    alpha : real
  }

  type system_fit = {
    method : string,
    n : int,
    nEquations : int,
    eqFeatureCounts : int vector,
    eqNames : string vector vector,
    beta : RealVector.vector,
    cov : RealVector.vector,
    sigmaMat : RealVector.vector,
    fittedEqs : RealVector.vector vector,
    residEqs : RealVector.vector vector,
    dfResid : int,
    systemRSquared : real,
    bpStat : real,
    bpDf : int,
    bpPValue : real,
    iterations : int,
    converged : bool,
    alpha : real
  }

  type panel_fit = {
    method : string,
    n : int,
    nEff : int,
    nEntities : int,
    p : int,
    rank : int,
    dfAbsorbed : int,
    dfResid : int,
    xUsed : RealVector.vector,
    residUsed : RealVector.vector,
    fitted : RealVector.vector,
    resid : RealVector.vector,
    fixedEffects : RealVector.vector vector,
    featureNames : string vector,
    beta : RealVector.vector,
    aliased : bool vector,
    bMat : RealVector.vector,
    leverage : RealVector.vector,
    cov : RealVector.vector,
    covType : Regression.cov_type,
    weighted : bool,
    interceptMask : bool vector,
    rSquared : real,
    rSquaredWithin : real,
    fStat : real,
    fPValue : real,
    sigma : real,
    sigmaU : real option,
    sigmaA : real option,
    rho : real option,
    alpha : real
  }

  type ab_fit = {
    nObs : int,
    nEntities : int,
    nInstruments : int,
    arLags : int,
    twoStep : bool,
    p : int,
    featureNames : string vector,
    beta : RealVector.vector,
    cov : RealVector.vector,
    sigma : real,
    hansenStat : real,
    hansenDf : int,
    hansenPValue : real,
    ar1Z : real,
    ar1PValue : real,
    ar2Z : real,
    ar2PValue : real,
    alpha : real
  }

  val lim = StatsLimits.default
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Validation Helpers ---- *)

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains NaN or Inf")
        else loop (i + 1)
    in loop 0 end

  fun checkAlpha (alpha : real) : unit =
    if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, "alpha must lie in (0, 1)")
    else ()

  fun checkTolMaxIter (tol : real, maxIter : int) : unit =
    if not (Real.isFinite tol) orelse tol <= 0.0 then
      StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
    else if maxIter <= 0 then
      StatsError.fail (StatsError.InvalidConfig, "maxIter must be >= 1")
    else if maxIter > #maxIter lim then
      StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds limit")
    else ()

  fun checkVec1D (name : string, t : T.f64) : int * RealVector.vector =
    case T.shape t of
      [n] =>
        let
          val () =
            if n <= 0 then StatsError.fail (StatsError.EmptyData, name ^ " must be non-empty")
            else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, name ^ " exceeds maxSamples")
            else ()
          val v = T.toRealVector t
          val () = checkFiniteVec (name, v)
        in (n, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] tensor")

  fun checkMat2D (name : string, t : T.f64, expectedRows : int option) : int * int * RealVector.vector =
    case T.shape t of
      [r, c] =>
        let
          val () =
            if r <= 0 orelse c <= 0 then
              StatsError.fail (StatsError.EmptyData, name ^ " must be non-empty")
            else if r > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, name ^ " row count exceeds maxSamples")
            else if c > #maxFeatures lim then
              StatsError.fail (StatsError.LimitExceeded, name ^ " column count exceeds maxFeatures")
            else ()
          val () =
            case expectedRows of
              NONE => ()
            | SOME nr =>
                if r <> nr then
                  StatsError.fail (StatsError.ShapeMismatch, name ^ " row count mismatch")
                else ()
          val v = T.toRealVector t
          val () = checkFiniteVec (name, v)
        in (r, c, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 2-D [n, p] tensor")

  fun checkI64Vec (name : string, n : int, t : T.i64) : Int64.int vector =
    case T.shape t of
      [r] =>
        if r <> n then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " length must match sample count n")
        else T.toVector t
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] i64 tensor")

  fun checkWeightsOpt (wOpt : T.f64 option, n : int, minPos : int)
    : (RealVector.vector * RealVector.vector * int) option =
    case wOpt of
      NONE => NONE
    | SOME wt =>
        let
          val (nw, wv) = checkVec1D ("weights", wt)
          val () =
            if nw <> n then StatsError.fail (StatsError.ShapeMismatch, "weights length must match n")
            else ()
          fun scan (i, cntPos) =
            if i >= n then cntPos
            else
              let val wi = RealVector.sub (wv, i)
              in
                if wi < 0.0 then StatsError.fail (StatsError.InvalidInput, "weights must be non-negative")
                else scan (i + 1, if wi > 0.0 then cntPos + 1 else cntPos)
              end
          val nEff = scan (0, 0)
          val () =
            if nEff < minPos then
              StatsError.fail (StatsError.InsufficientData, "insufficient positive weights")
            else ()
          val sqrtW = RealVector.map Math.sqrt wv
        in
          SOME (wv, sqrtW, nEff)
        end

  fun hconcatMats (n : int, c1 : int, m1 : RealVector.vector, c2 : int, m2 : RealVector.vector)
    : RealVector.vector =
    let val c = c1 + c2
    in
      RealVector.tabulate (n * c, fn idx =>
        let
          val i = idx div c
          val j = idx mod c
        in
          if j < c1 then RealVector.sub (m1, i * c1 + j)
          else RealVector.sub (m2, i * c2 + (j - c1))
        end)
    end

  fun scaleMatRows (n : int, p : int, m : RealVector.vector, s : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (n * p, fn idx =>
      RealVector.sub (m, idx) * RealVector.sub (s, idx div p))

  fun scaleVecElems (n : int, v : RealVector.vector, s : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (n, fn i => RealVector.sub (v, i) * RealVector.sub (s, i))

  fun symmetrize (p : int, v : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (p * p, fn idx =>
      let val i = idx div p val j = idx mod p
      in 0.5 * (RealVector.sub (v, i * p + j) + RealVector.sub (v, j * p + i)) end)

  (* ---- Linear Algebra Helpers ---- *)

  fun invertSpdOrSym (p : int, aVec : RealVector.vector) : RealVector.vector =
    if p = 0 then RealVector.fromList []
    else
      let
        val aSym = symmetrize (p, aVec)
        val aTen = T.fromRealVector ([p, p], aSym)
        val invTen =
          (let val chol = L.cholesky {uplo = L.Lower} aTen
           in L.choleskyInv {uplo = L.Lower} chol end)
          handle TensorError.TensorError _ =>
            let
              val {values, vectors} = L.eigh {uplo = L.Lower} aTen
              val evals = T.toRealVector values
              val maxAbs = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 evals
              val tol = Real.max (1.0e~12, maxAbs * 1.0e~12)
              val _ =
                if maxAbs <= 1.0e~15 then
                  StatsError.fail (StatsError.SingularMatrix, "matrix is numerically zero")
                else ()
              val invD = T.fromRealVector ([1, p], RealVector.map (fn ev =>
                if Real.abs ev <= tol then StatsError.fail (StatsError.SingularMatrix, "matrix is singular")
                else 1.0 / ev) evals)
              val scaled = T.mul (vectors, invD)
            in
              B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = scaled, b = vectors, beta = 0.0, c = NONE}
            end
      in
        symmetrize (p, T.toRealVector invTen)
      end

  fun pinvSym (p : int, aVec : RealVector.vector) : RealVector.vector * int =
    if p = 0 then (RealVector.fromList [], 0)
    else
      let
        val aSym = symmetrize (p, aVec)
        val aTen = T.fromRealVector ([p, p], aSym)
        val {values, vectors} = L.eigh {uplo = L.Lower} aTen
        val evals = T.toRealVector values
        val maxAbs = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 evals
        val tol = Real.max (1.0e~12, maxAbs * 1.0e~12)
        val rank = RealVector.foldl (fn (ev, c) => if Real.abs ev > tol then c + 1 else c) 0 evals
        val invD = T.fromRealVector ([1, p], RealVector.map (fn ev =>
          if Real.abs ev <= tol then 0.0 else 1.0 / ev) evals)
        val scaled = T.mul (vectors, invD)
        val pinvT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = scaled, b = vectors, beta = 0.0, c = NONE}
      in
        (symmetrize (p, T.toRealVector pinvT), rank)
      end

  fun solveSymLinear (p : int, aVec : RealVector.vector, bVec : RealVector.vector) : RealVector.vector =
    if p = 0 then RealVector.fromList []
    else
      let
        val aTen = T.fromRealVector ([p, p], symmetrize (p, aVec))
        val bTen = T.fromRealVector ([p], bVec)
        val sol =
          (let val chol = L.cholesky {uplo = L.Lower} aTen
           in L.choleskySolve {uplo = L.Lower} (chol, bTen) end)
          handle TensorError.TensorError _ => L.solve (aTen, bTen)
      in
        T.toRealVector sol
      end

  type qr_sol = {
    rank : int,
    aliased : bool vector,
    beta : RealVector.vector,
    bMat : RealVector.vector,
    leverage : RealVector.vector,
    fitted : RealVector.vector,
    resid : RealVector.vector,
    rss : real
  }

  fun colL2Norms (n : int, p : int, xv : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (p, fn j =>
      let
        fun loop (i, ss) =
          if i >= n then Math.sqrt ss
          else
            let val v = RealVector.sub (xv, i * p + j)
            in loop (i + 1, ss + v * v) end
      in loop (0, 0.0) end)

  fun solveQrLeastSquaresWithScale (n : int, p : int, xv : RealVector.vector, yv : RealVector.vector,
                                    colScaleOpt : RealVector.vector option) : qr_sol =
    let
      val r = StatsInternal.qrLeastSquares {
        n = n,
        p = p,
        x = xv,
        y = yv,
        sqrtWeights = NONE,
        scaleMode = (case colScaleOpt of SOME sc => StatsInternal.CustomScale sc | NONE => StatsInternal.ColMax),
        rankTolFloor = 1.0e~11,
        checkR00Floor = Option.isSome colScaleOpt,
        computeFit = true
      }
    in
      {
        rank = #rank r,
        aliased = #aliased r,
        beta = #beta r,
        bMat = #bMat r,
        leverage = #leverage r,
        fitted = #fitted r,
        resid = #resid r,
        rss = #rss r
      }
    end

  fun solveQrLeastSquares (n : int, p : int, xv : RealVector.vector, yv : RealVector.vector) : qr_sol =
    solveQrLeastSquaresWithScale (n, p, xv, yv, NONE)

  fun orthonormalBasisWithScale (n : int, l : int, zv : RealVector.vector,
                                 colScaleOpt : RealVector.vector option) : int * RealVector.vector =
    let
      val colScale =
        case colScaleOpt of
          SOME sc => sc
        | NONE =>
            RealVector.tabulate (l, fn j =>
              let
                fun loop (i, mx) =
                  if i >= n then mx
                  else loop (i + 1, Real.max (mx, Real.abs (RealVector.sub (zv, i * l + j))))
              in loop (0, 0.0) end)
      val zScaled = T.fromRealVector ([n, l], RealVector.tabulate (n * l, fn idx =>
        let val s = RealVector.sub (colScale, idx mod l)
        in if Real.== (s, 0.0) then 0.0 else RealVector.sub (zv, idx) / s end))
      val {q, r, ...} = L.qrPivoted {mode = L.QrReduced} zScaled
      val rv = T.toRealVector r
      val kMax = Int.min (n, l)
      val r00Abs = Real.abs (RealVector.sub (rv, 0))
      val rankTol = Real.max (1.0e~11, Real.fromInt (Int.max (n, l)) * 2.220446049250313e~14)
      val rank =
        if Real.== (r00Abs, 0.0) orelse (Option.isSome colScaleOpt andalso r00Abs <= rankTol) then 0
        else
          let
            fun cnt k =
              if k >= kMax then kMax
              else if Real.abs (RealVector.sub (rv, k * l + k)) <= rankTol * r00Abs then k
              else cnt (k + 1)
          in cnt 0 end
    in
      if rank = 0 then (0, RealVector.fromList [])
      else
        let val qRed = T.slice (q, [T.All, T.Range {start = SOME 0, stop = SOME rank, step = SOME 1}])
        in (rank, T.toRealVector qRed) end
    end

  fun orthonormalBasis (n : int, l : int, zv : RealVector.vector) : int * RealVector.vector =
    orthonormalBasisWithScale (n, l, zv, NONE)

  (* ---- Sandwich Covariance Engine (supporting all Regression.cov_type) ---- *)

  val isColConstant = StatsInternal.isColConstant

  fun hasConstantCol (n : int, p : int, xv : RealVector.vector, aliased : bool vector) : bool =
    let
      fun chk j =
        if j >= p then false
        else if Vector.sub (aliased, j) then chk (j + 1)
        else if Real.abs (RealVector.sub (xv, j)) > 1.0e~12 andalso isColConstant (n, p, xv, j) then true
        else chk (j + 1)
    in chk 0 end

  fun sandwichFromMeat (p : int, bMat : RealVector.vector, meat : RealVector.vector) : RealVector.vector =
    let
      val bT = T.fromRealVector ([p, p], bMat)
      val mT = T.fromRealVector ([p, p], meat)
      val bm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bT, b = mT, beta = 0.0, c = NONE}
      val vT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = bm, b = bT, beta = 0.0, c = NONE}
    in
      symmetrize (p, T.toRealVector vT)
    end

  fun scoreMatrix (n : int, p : int, xv : RealVector.vector, resid : RealVector.vector, aliased : bool vector)
    : RealVector.vector =
    RealVector.tabulate (n * p, fn idx =>
      let val i = idx div p val j = idx mod p
      in if Vector.sub (aliased, j) then 0.0 else RealVector.sub (resid, i) * RealVector.sub (xv, idx) end)

  fun meatWeighted (n : int, p : int, xv : RealVector.vector, aliased : bool vector, rowW : RealVector.vector)
    : RealVector.vector =
    let
      val xw = T.fromRealVector ([n, p], RealVector.tabulate (n * p, fn idx =>
        let val i = idx div p val j = idx mod p
        in if Vector.sub (aliased, j) then 0.0 else RealVector.sub (rowW, i) * RealVector.sub (xv, idx) end))
      val mT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xw, b = xw, beta = 0.0, c = NONE}
    in
      T.toRealVector mT
    end

  fun autoNeweyWestLag (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
                        xv : RealVector.vector, kernelKind : string) : real =
    if n <= 1 then 0.0
    else
      let
        val hasNonConst =
          let
            fun chk j =
              if j >= p then false
              else if not (Vector.sub (aliased, j)) andalso not (isColConstant (n, p, xv, j)) then true
              else chk (j + 1)
          in chk 0 end
        val activeNonConst = Vector.tabulate (p, fn j =>
          not (Vector.sub (aliased, j)) andalso (if hasNonConst then not (isColConstant (n, p, xv, j)) else true))
        val z = RealVector.tabulate (n, fn t =>
          let
            fun sumJ (j, acc) =
              if j >= p then acc
              else if Vector.sub (activeNonConst, j) then sumJ (j + 1, acc + RealVector.sub (gMat, t * p + j))
              else sumJ (j + 1, acc)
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
            in sumTerms (j + 1, s0Acc + 2.0 * sj, sqAcc + 2.0 * jq * sj) end
        val (s0, sq) = sumTerms (1, sig0, 0.0)
      in
        if Real.abs s0 <= 1.0e~15 then 0.0
        else
          let
            val gamma = cGamma * Math.pow (sq / s0, 2.0)
            val bw = Math.pow (gamma * nf, 1.0 / Real.fromInt (2 * qOrder + 1))
          in Real.min (nf, Real.max (0.0, bw)) end
      end

  fun hacMeat (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
               xv : RealVector.vector, maxLagOpt : int option, kernel : string) : RealVector.vector =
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
            let val raw = autoNeweyWestLag (n, p, gMat, aliased, xv, kLower)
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
                fun addEntries i =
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
                          in RealArray.update (mArr, idx, v); addJ (j + 1) end
                    in addJ 0; addEntries (i + 1) end
              in addEntries 0; addLag (l + 1) end
          end
      val () = addLag 1
    in RealArray.vector mArr end

  fun sortIndicesBy (n : int, cmp : int * int -> bool) : int array =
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
                  if cmp (oi, oj) then (Array.update (tmp, k, oi); merge (i + 1, j, k + 1))
                  else (Array.update (tmp, k, oj); merge (i, j + 1, k + 1))
                end
            val () = merge (lo, mid, 0)
            fun copyBack k =
              if k >= hi - lo then ()
              else (Array.update (order, lo + k, Array.sub (tmp, k)); copyBack (k + 1))
          in copyBack 0 end
      val () = sortSlice (0, n)
    in order end

  fun cluster1Meat (n : int, p : int, gMat : RealVector.vector, ids : Int64.int vector, dfResid : int)
    : RealVector.vector =
    let
      val order = sortIndicesBy (n, fn (i, j) => Int64.<= (Vector.sub (ids, i), Vector.sub (ids, j)))
      fun countClusters (idx, prevId, acc) =
        if idx >= n then acc
        else
          let val curId = Vector.sub (ids, Array.sub (order, idx))
          in
            if idx = 0 orelse curId <> prevId then countClusters (idx + 1, curId, acc + 1)
            else countClusters (idx + 1, prevId, acc)
          end
      val nClusters = countClusters (0, Int64.fromInt 0, 0)
      val () =
        if nClusters > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "cluster count exceeds maxGroups limit")
        else ()
      val cArr = RealArray.array (nClusters * p, 0.0)
      fun fillClusters (idx, cIdx, prevId) =
        if idx >= n then ()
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
            addCols 0;
            fillClusters (idx + 1, nextC, curId)
          end
      val () = fillClusters (0, 0, Int64.fromInt 0)
      val cMat = T.fromRealVector ([nClusters, p], RealArray.vector cArr)
      val scale =
        if nClusters > 1 andalso dfResid > 0 then
          (Real.fromInt nClusters / Real.fromInt (nClusters - 1)) *
          (Real.fromInt (Int.max (1, n - 1)) / Real.fromInt dfResid)
        else 1.0
      val mT = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = scale, a = cMat, b = cMat, beta = 0.0, c = NONE}
    in
      T.toRealVector mT
    end

  fun cluster2PairIds (n : int, g1 : Int64.int vector, g2 : Int64.int vector) : Int64.int vector =
    let
      val order = sortIndicesBy (n, fn (i, j) =>
        let val a1 = Vector.sub (g1, i) val b1 = Vector.sub (g1, j)
        in if Int64.< (a1, b1) then true else if Int64.> (a1, b1) then false else Int64.<= (Vector.sub (g2, i), Vector.sub (g2, j)) end)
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
        in T.toRealVector psd end
    end

  fun driscollKraayMeat (n : int, p : int, gMat : RealVector.vector, aliased : bool vector,
                         timeIds : Int64.int vector, maxLagOpt : int option) : RealVector.vector =
    let
      val order = sortIndicesBy (n, fn (i, j) => Int64.<= (Vector.sub (timeIds, i), Vector.sub (timeIds, j)))
      fun countT (idx, prevT, acc) =
        if idx >= n then acc
        else
          let val curT = Vector.sub (timeIds, Array.sub (order, idx))
          in if idx = 0 orelse curT <> prevT then countT (idx + 1, curT, acc + 1) else countT (idx + 1, prevT, acc) end
      val nT = countT (0, Int64.fromInt 0, 0)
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
          in addCols 0; fillT (idx + 1, nextT, curT) end
      val () = fillT (0, 0, Int64.fromInt 0)
      val tMat = RealArray.vector tArr
      val dummyX = RealVector.tabulate (nT * p, fn _ => 1.0)
    in
      hacMeat (nT, p, tMat, aliased, dummyX, maxLagOpt, "bartlett")
    end

  fun computeMeat (covType : Regression.cov_type, n : int, nEff : int, p : int, rank : int, dfResid : int,
                   xUsed : RealVector.vector, residUsed : RealVector.vector, aliased : bool vector,
                   leverage : RealVector.vector) : RealVector.vector =
    case covType of
      Regression.CovClassical =>
        StatsError.fail (StatsError.InvalidConfig, "CovClassical does not use meat")
    | Regression.CovHC0 =>
        meatWeighted (n, p, xUsed, aliased, RealVector.map Real.abs residUsed)
    | Regression.CovHC1 =>
        let val scale = if dfResid > 0 then Math.sqrt (Real.fromInt nEff / Real.fromInt dfResid) else 1.0
        in meatWeighted (n, p, xUsed, aliased, RealVector.map (fn r => scale * Real.abs r) residUsed) end
    | Regression.CovHC2 =>
        let
          val rw = RealVector.tabulate (n, fn i =>
            let val d = 1.0 - RealVector.sub (leverage, i)
            in if d <= 1.0e~12 then 0.0 else Real.abs (RealVector.sub (residUsed, i)) / Math.sqrt d end)
        in meatWeighted (n, p, xUsed, aliased, rw) end
    | Regression.CovHC3 =>
        let
          val rw = RealVector.tabulate (n, fn i =>
            let val d = 1.0 - RealVector.sub (leverage, i)
            in if d <= 1.0e~12 then 0.0 else Real.abs (RealVector.sub (residUsed, i)) / d end)
        in meatWeighted (n, p, xUsed, aliased, rw) end
    | Regression.CovHC4 =>
        let
          val rf = Real.fromInt (Int.max (1, rank))
          val nf = Real.fromInt nEff
          val rw = RealVector.tabulate (n, fn i =>
            let val hi = RealVector.sub (leverage, i) val d = 1.0 - hi
            in
              if d <= 1.0e~12 then 0.0
              else let val delta = Real.min (4.0, nf * hi / rf)
                   in Real.abs (RealVector.sub (residUsed, i)) / Math.pow (d, 0.5 * delta) end
            end)
        in meatWeighted (n, p, xUsed, aliased, rw) end
    | Regression.CovHAC {maxLag, kernel} =>
        hacMeat (n, p, scoreMatrix (n, p, xUsed, residUsed, aliased), aliased, xUsed, maxLag, kernel)
    | Regression.CovCluster1 g =>
        let
          val ids = checkI64Vec ("cluster", n, g)
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
        in cluster1Meat (n, p, gMat, ids, dfResid) end
    | Regression.CovCluster2 (g1, g2) =>
        let
          val ids1 = checkI64Vec ("cluster1", n, g1)
          val ids2 = checkI64Vec ("cluster2", n, g2)
          val ids12 = cluster2PairIds (n, ids1, ids2)
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
          val m1 = cluster1Meat (n, p, gMat, ids1, dfResid)
          val m2 = cluster1Meat (n, p, gMat, ids2, dfResid)
          val m12 = cluster1Meat (n, p, gMat, ids12, dfResid)
        in
          RealVector.tabulate (p * p, fn idx =>
            RealVector.sub (m1, idx) + RealVector.sub (m2, idx) - RealVector.sub (m12, idx))
        end
    | Regression.CovDriscollKraay {timeIdx, maxLag} =>
        let
          val tIds = checkI64Vec ("timeIdx", n, timeIdx)
          val gMat = scoreMatrix (n, p, xUsed, residUsed, aliased)
        in driscollKraayMeat (n, p, gMat, aliased, tIds, maxLag) end

  fun computeCovMatrix (covType : Regression.cov_type, n : int, nEff : int, p : int, rank : int, dfResid : int,
                        sigma : real, xUsed : RealVector.vector, residUsed : RealVector.vector,
                        aliased : bool vector, bMat : RealVector.vector, leverage : RealVector.vector)
    : RealVector.vector =
    case covType of
      Regression.CovClassical =>
        let val s2 = sigma * sigma
        in RealVector.map (fn v => s2 * v) bMat end
    | Regression.CovCluster2 _ =>
        let val meat = computeMeat (covType, n, nEff, p, rank, dfResid, xUsed, residUsed, aliased, leverage)
        in clipPsd (p, sandwichFromMeat (p, bMat, meat)) end
    | _ =>
        let val meat = computeMeat (covType, n, nEff, p, rank, dfResid, xUsed, residUsed, aliased, leverage)
        in sandwichFromMeat (p, bMat, meat) end

  fun buildCoefTable (names : string vector, beta : RealVector.vector, cov : RealVector.vector,
                      aliased : bool vector, dfOpt : int option, alpha : real) : Regression.coef_row vector =
    let
      val p = Vector.length names
      val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
      val crit =
        case dfOpt of
          NONE => zCrit
        | SOME df =>
            if df <= 0 then zCrit
            else Dist.quantile (Dist.StudentT {df = Real.fromInt df}) (1.0 - 0.5 * alpha)
      fun pValFromStat (st : real) : real =
        if not (Real.isFinite st) then 0.0 / 0.0
        else
          case dfOpt of
            NONE => 2.0 * Dist.sf stdNormal (Real.abs st)
          | SOME df =>
              if df <= 0 then 2.0 * Dist.sf stdNormal (Real.abs st)
              else 2.0 * Dist.sf (Dist.StudentT {df = Real.fromInt df}) (Real.abs st)
    in
      Vector.tabulate (p, fn j =>
        let
          val al = Vector.sub (aliased, j)
          val est = RealVector.sub (beta, j)
        in
          if al then
            {name = Vector.sub (names, j), estimate = 0.0, se = 0.0 / 0.0, stat = 0.0 / 0.0,
             pValue = 0.0 / 0.0, ciLo = 0.0 / 0.0, ciHi = 0.0 / 0.0, aliased = true}
          else
            let
              val vjj = Real.max (0.0, RealVector.sub (cov, j * p + j))
              val se = Math.sqrt vjj
              val st = if se > 0.0 then est / se else if Real.== (est, 0.0) then 0.0 else if est > 0.0 then Real.posInf else Real.negInf
              val pv = if se > 0.0 then pValFromStat st else if Real.== (est, 0.0) then 1.0 else 0.0
              val hw = crit * se
            in
              {name = Vector.sub (names, j), estimate = est, se = se, stat = st, pValue = pv,
               ciLo = est - hw, ciHi = est + hw, aliased = false}
            end
        end)
    end

  fun modelFStatWithMask (p : int, skipMask : bool vector, beta : RealVector.vector, cov : RealVector.vector,
                          aliased : bool vector, dfResid : int) : int * real * real =
    let
      val activeIdx =
        let
          fun collect (j, acc) =
            if j >= p then List.rev acc
            else if Vector.sub (aliased, j) orelse Vector.sub (skipMask, j) then collect (j + 1, acc)
            else collect (j + 1, j :: acc)
        in Vector.fromList (collect (0, [])) end
      val q = Vector.length activeIdx
    in
      if q = 0 orelse dfResid <= 0 then (0, 0.0, 1.0)
      else
        let
          val bSub = RealVector.tabulate (q, fn a => RealVector.sub (beta, Vector.sub (activeIdx, a)))
          val vSub = RealVector.tabulate (q * q, fn idx =>
            let val a = Vector.sub (activeIdx, idx div q) val b = Vector.sub (activeIdx, idx mod q)
            in RealVector.sub (cov, a * p + b) end)
          val w =
            (let val sol = solveSymLinear (q, vSub, bSub)
                 fun dot (i, acc) = if i >= q then acc else dot (i + 1, acc + RealVector.sub (bSub, i) * RealVector.sub (sol, i))
             in Real.max (0.0, dot (0, 0.0)) end)
            handle _ => 0.0
          val fVal = w / Real.fromInt q
          val pv = Dist.sf (Dist.FisherF {df1 = Real.fromInt q, df2 = Real.fromInt dfResid}) fVal
        in
          (q, fVal, pv)
        end
    end

  fun modelFStat (p : int, hasInt : bool, beta : RealVector.vector, cov : RealVector.vector,
                  aliased : bool vector, xv : RealVector.vector, n : int, dfResid : int) : int * real * real =
    let
      val skipMask = Vector.tabulate (p, fn j => hasInt andalso isColConstant (n, p, xv, j))
    in
      modelFStatWithMask (p, skipMask, beta, cov, aliased, dfResid)
    end

  (* ---- IV Shared Preparation & Estimators ---- *)

  fun prepareIvInputs (y : T.f64, xExogOpt : T.f64 option, xEndog : T.f64, zExcl : T.f64,
                       weightsOpt : T.f64 option, featureNamesOpt : string vector option, alpha : real) =
    let
      val () = checkAlpha alpha
      val (n, yv) = checkVec1D ("y", y)
      val (kExog, xExogVOpt) =
        case xExogOpt of
          NONE => (0, NONE)
        | SOME xe =>
            let val (_, c, v) = checkMat2D ("xExog", xe, SOME n)
            in (c, SOME v) end
      val (_, kEndog, xEndogV) = checkMat2D ("xEndog", xEndog, SOME n)
      val (_, lExcl, zExclV) = checkMat2D ("zExcl", zExcl, SOME n)
      val p = kExog + kEndog
      val lTotal = kExog + lExcl
      val () =
        if p > #maxFeatures lim orelse lTotal > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "feature or instrument count exceeds maxFeatures")
        else if lExcl < kEndog then
          StatsError.fail (StatsError.RankDeficient, "order condition failed: fewer excluded instruments than endogenous regressors")
        else ()
      val fNames =
        case featureNamesOpt of
          NONE =>
            Vector.tabulate (p, fn j =>
              if j < kExog then "exog" ^ Int.toString j
              else "endog" ^ Int.toString (j - kExog))
        | SOME fnms =>
            if Vector.length fnms <> p then
              StatsError.fail (StatsError.ShapeMismatch, "featureNames length must equal kExog + kEndog")
            else fnms
      val wInfo = checkWeightsOpt (weightsOpt, n, p + 1)
      val nEff = case wInfo of NONE => n | SOME (_, _, ne) => ne
      val xFull =
        case xExogVOpt of
          NONE => xEndogV
        | SOME xe => hconcatMats (n, kExog, xe, kEndog, xEndogV)
      val zFull =
        case xExogVOpt of
          NONE => zExclV
        | SOME xe => hconcatMats (n, kExog, xe, lExcl, zExclV)
      val (yUsed, xUsed, zUsed, xeUsedOpt, xdUsed, zeUsed) =
        case wInfo of
          NONE => (yv, xFull, zFull, xExogVOpt, xEndogV, zExclV)
        | SOME (_, sqW, _) =>
            (scaleVecElems (n, yv, sqW),
             scaleMatRows (n, p, xFull, sqW),
             scaleMatRows (n, lTotal, zFull, sqW),
             Option.map (fn xe => scaleMatRows (n, kExog, xe, sqW)) xExogVOpt,
             scaleMatRows (n, kEndog, xEndogV, sqW),
             scaleMatRows (n, lExcl, zExclV, sqW))
    in
      {n = n, nEff = nEff, p = p, kExog = kExog, kEndog = kEndog, lExcl = lExcl, lTotal = lTotal,
       yv = yv, xFull = xFull, zFull = zFull, xExogVOpt = xExogVOpt, xEndogV = xEndogV, zExclV = zExclV,
       yUsed = yUsed, xUsed = xUsed, zUsed = zUsed, xeUsedOpt = xeUsedOpt, xdUsed = xdUsed, zeUsed = zeUsed,
       wInfo = wInfo, fNames = fNames}
    end

  fun finalizeIvFit (method : string, prep, beta : RealVector.vector, aliased : bool vector, rank : int,
                     bMat : RealVector.vector, xInstr : RealVector.vector, leverage : RealVector.vector,
                     kClass : real option, covType : Regression.cov_type, jStatOpt : real option, alpha : real) : iv_fit =
    let
      val n = #n prep
      val nEff = #nEff prep
      val p = #p prep
      val yv = #yv prep
      val xFull = #xFull prep
      val fitted = RealVector.tabulate (n, fn i =>
        let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xFull, i * p + j) * RealVector.sub (beta, j))
        in dot (0, 0.0) end)
      val resid = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (fitted, i))
      val residUsed =
        case #wInfo prep of
          NONE => resid
        | SOME (_, sqW, _) => scaleVecElems (n, resid, sqW)
      val rss = RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 residUsed
      val dfResid = nEff - rank
      val sigma = if dfResid > 0 then Math.sqrt (rss / Real.fromInt dfResid) else 0.0
      val cov = computeCovMatrix (covType, n, nEff, p, rank, dfResid, sigma, xInstr, residUsed, aliased, bMat, leverage)
      val hasInt = hasConstantCol (n, p, xFull, aliased)
      val yUsed = #yUsed prep
      val tss =
        if hasInt then
          let
            val wVecOpt = Option.map #1 (#wInfo prep)
            val yMean =
              case wVecOpt of
                NONE => RealVector.foldl (op +) 0.0 yv / Real.fromInt n
              | SOME wv =>
                  let
                    fun sumW (i, sw, syw) =
                      if i >= n then syw / sw
                      else let val wi = RealVector.sub (wv, i) in sumW (i + 1, sw + wi, syw + wi * RealVector.sub (yv, i)) end
                  in sumW (0, 0.0, 0.0) end
          in
            case wVecOpt of
              NONE => RealVector.foldl (fn (y, acc) => let val d = y - yMean in acc + d * d end) 0.0 yv
            | SOME wv =>
                let
                  fun sumT (i, acc) =
                    if i >= n then acc
                    else let val d = RealVector.sub (yv, i) - yMean
                         in sumT (i + 1, acc + RealVector.sub (wv, i) * d * d) end
                in sumT (0, 0.0) end
          end
        else RealVector.foldl (fn (y, acc) => acc + y * y) 0.0 yUsed
      val rSquared = if tss > 0.0 then 1.0 - rss / tss else 0.0
      val adjDen = if hasInt then nEff - 1 else nEff
      val adjRSquared =
        if dfResid > 0 andalso adjDen > 0 andalso tss > 0.0 then
          1.0 - (1.0 - rSquared) * (Real.fromInt adjDen / Real.fromInt dfResid)
        else rSquared
      val (_, fStat, fPValue) = modelFStat (p, hasInt, beta, cov, aliased, xFull, n, dfResid)
    in
      {
        method = method,
        n = n,
        nEff = nEff,
        p = p,
        kExog = #kExog prep,
        kEndog = #kEndog prep,
        lExcl = #lExcl prep,
        lTotal = #lTotal prep,
        rank = rank,
        dfResid = dfResid,
        kClass = kClass,
        y = yv,
        x = xFull,
        xExog = #xExogVOpt prep,
        xEndog = #xEndogV prep,
        zExcl = #zExclV prep,
        zFull = #zFull prep,
        xInstr = xInstr,
        weights = Option.map #1 (#wInfo prep),
        featureNames = #fNames prep,
        beta = beta,
        aliased = aliased,
        bMat = bMat,
        cov = cov,
        covType = covType,
        fitted = fitted,
        resid = resid,
        residUsed = residUsed,
        leverage = leverage,
        sigma = sigma,
        rSquared = rSquared,
        adjRSquared = adjRSquared,
        fStat = fStat,
        fPValue = fPValue,
        jStatOpt = jStatOpt,
        gmmWeightOpt = NONE,
        alpha = alpha
      }
    end

  fun fitIv2sls {y, xExog, xEndog, zExcl, weights, featureNames, covType, alpha} : iv_fit =
    translateBoundary (fn () =>
      let
        val prep = prepareIvInputs (y, xExog, xEndog, zExcl, weights, featureNames, alpha)
        val n = #n prep
        val p = #p prep
        val lTotal = #lTotal prep
        val (rZ, qzV) = orthonormalBasis (n, lTotal, #zUsed prep)
        val () =
          if rZ < p then
            StatsError.fail (StatsError.RankDeficient, "instrument matrix rank is smaller than regressor count")
          else ()
        val qzT = T.fromRealVector ([n, rZ], qzV)
        val xT = T.fromRealVector ([n, p], #xUsed prep)
        val yT = T.fromRealVector ([n], #yUsed prep)
        val aMat = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = xT, beta = 0.0, c = NONE}
        val bzVec = B.mv (T.transpose2d qzT, yT)
        val xScales = colL2Norms (n, p, #xUsed prep)
        val sol = solveQrLeastSquaresWithScale (rZ, p, T.toRealVector aMat, T.toRealVector bzVec, SOME xScales)
        val () =
          if #rank sol < p then
            StatsError.fail (StatsError.RankDeficient, "second-stage projected design matrix is rank-deficient")
          else ()
        val xHat = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = aMat, beta = 0.0, c = NONE}
        val xHatV = T.toRealVector xHat
        val bT = T.fromRealVector ([p, p], #bMat sol)
        val xbT = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = xHat, b = bT, beta = 0.0, c = NONE}
        val xbV = T.toRealVector xbT
        val lev = RealVector.tabulate (n, fn i =>
          let
            fun ss (j, acc) =
              if j >= p then acc
              else ss (j + 1, acc + RealVector.sub (xHatV, i * p + j) * RealVector.sub (xbV, i * p + j))
          in Real.min (1.0, Real.max (0.0, ss (0, 0.0))) end)
      in
        finalizeIvFit ("2SLS", prep, #beta sol, #aliased sol, #rank sol, #bMat sol, xHatV, lev, SOME 1.0, covType, NONE, alpha)
      end)

  fun fitKClassCore (method : string, fullerAlphaOpt : real option,
                     {y, xExog, xEndog, zExcl, weights, featureNames, covType, alpha}) : iv_fit =
    let
      val prep = prepareIvInputs (y, xExog, xEndog, zExcl, weights, featureNames, alpha)
      val n = #n prep
      val nEff = #nEff prep
      val p = #p prep
      val kExog = #kExog prep
      val kEndog = #kEndog prep
      val lExcl = #lExcl prep
      val lTotal = #lTotal prep
      val (rZ, qzV) = orthonormalBasis (n, lTotal, #zUsed prep)
      val () =
        if rZ < p then
          StatsError.fail (StatsError.RankDeficient, "instrument matrix rank is smaller than regressor count")
        else ()
      val () =
        if nEff <= rZ then
          StatsError.fail (StatsError.InsufficientData, "insufficient observations relative to instruments for LIML/Fuller")
        else ()
      val () =
        case fullerAlphaOpt of
          NONE => ()
        | SOME fa =>
            if not (Real.isFinite fa) orelse fa < 0.0 then
              StatsError.fail (StatsError.InvalidConfig, "fullerAlpha must be finite and >= 0")
            else ()
      val m1Cols = 1 + kEndog
      val w1Mat = hconcatMats (n, 1, #yUsed prep, kEndog, #xdUsed prep)
      val w1T = T.fromRealVector ([n, m1Cols], w1Mat)
      val z2T = T.fromRealVector ([n, lExcl], #zeUsed prep)
      val (w1Tilde, z2Tilde) =
        case #xeUsedOpt prep of
          NONE => (w1T, z2T)
        | SOME xeV =>
            let
              val (r1, q1V) = orthonormalBasis (n, kExog, xeV)
            in
              if r1 = 0 then (w1T, z2T)
              else
                let
                  val q1T = T.fromRealVector ([n, r1], q1V)
                  val q1w = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = w1T, beta = 0.0, c = NONE}
                  val q1z = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = z2T, beta = 0.0, c = NONE}
                  val wt = T.sub (w1T, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = q1w, beta = 0.0, c = NONE})
                  val zt = T.sub (z2T, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = q1z, beta = 0.0, c = NONE})
                in (wt, zt) end
            end
      val z2Scales = colL2Norms (n, lExcl, #zeUsed prep)
      val (r2, q2V) = orthonormalBasisWithScale (n, lExcl, T.toRealVector z2Tilde, SOME z2Scales)
      val () =
        if r2 < kEndog then
          StatsError.fail (StatsError.RankDeficient, "excluded instruments have insufficient rank after partialling out exogenous covariates")
        else ()
      val q2T = T.fromRealVector ([n, r2], q2V)
      val q2w = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q2T, b = w1Tilde, beta = 0.0, c = NONE}
      val mzW1 = T.sub (w1Tilde, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q2T, b = q2w, beta = 0.0, c = NONE})
      val aLiml = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = w1Tilde, b = w1Tilde, beta = 0.0, c = NONE}
      val bLiml = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = mzW1, b = mzW1, beta = 0.0, c = NONE}
      val aLimlS = T.fromRealVector ([m1Cols, m1Cols], symmetrize (m1Cols, T.toRealVector aLiml))
      val bLimlS = T.fromRealVector ([m1Cols, m1Cols], symmetrize (m1Cols, T.toRealVector bLiml))
      (* Solve B v = mu A v instead of A v = lambda B v: since A = B + C >= B >= 0,
         A stays SPD even when B = W1^T M_Z W1 is singular (e.g. structural error
         lies in span of first-stage errors), giving kappa = 1 / max(mu). If A itself
         is singular (exact noiseless fit or rank-deficient X caught below), kappa = 1. *)
      val kLiml =
        (let
           val {values, ...} = L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (bLimlS, aLimlS)
           val muMax = RealVector.foldl Real.max 0.0 (T.toRealVector values)
         in
           if muMax > 1.0e~15 then Real.max (1.0, 1.0 / muMax) else 1.0
         end)
        handle TensorError.TensorError _ => 1.0
      val kVal =
        case fullerAlphaOpt of
          NONE => kLiml
        | SOME fa => kLiml - fa / Real.fromInt (nEff - rZ)
      val qzT = T.fromRealVector ([n, rZ], qzV)
      val xT = T.fromRealVector ([n, p], #xUsed prep)
      val yT = T.fromRealVector ([n], #yUsed prep)
      val qzx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = xT, beta = 0.0, c = NONE}
      val qzy = B.mv (T.transpose2d qzT, yT)
      val xScales = colL2Norms (n, p, #xUsed prep)
      val fsCheck = solveQrLeastSquaresWithScale (rZ, p, T.toRealVector qzx, T.toRealVector qzy, SOME xScales)
      val () =
        if #rank fsCheck < p then
          StatsError.fail (StatsError.RankDeficient, "first-stage projected design matrix is rank-deficient")
        else ()
      val pxX = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = qzx, beta = 0.0, c = NONE}
      val mzX = T.sub (xT, pxX)
      val xInstrT = T.sub (xT, T.mul (T.scalar D.f64 kVal, mzX))
      val xInstrV = T.toRealVector xInstrT
      val xtx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xT, b = xInstrT, beta = 0.0, c = NONE}
      val xty = B.mv (T.transpose2d xInstrT, yT)
      val hMat = symmetrize (p, T.toRealVector xtx)
      val () =
        let
          val hScaled = RealVector.tabulate (p * p, fn idx =>
            let
              val i = idx div p val j = idx mod p
              val d = RealVector.sub (xScales, i) * RealVector.sub (xScales, j)
            in if d <= 0.0 then 0.0 else RealVector.sub (hMat, idx) / d end)
          val {values = hEigs, ...} = L.eigh {uplo = L.Lower} (T.fromRealVector ([p, p], hScaled))
          val hEvs = T.toRealVector hEigs
          val maxAbs = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 hEvs
          val rTol = Real.max (1.0e~11, Real.fromInt p * 2.220446049250313e~14)
          val rankOk =
            maxAbs > rTol andalso
            RealVector.foldl (fn (v, ok) => ok andalso Real.abs v > rTol * maxAbs) true hEvs
        in
          if not rankOk then
            StatsError.fail (StatsError.RankDeficient, "k-class instrument cross-product matrix is rank-deficient")
          else ()
        end
      val bMat = invertSpdOrSym (p, hMat)
      val beta = solveSymLinear (p, hMat, T.toRealVector xty)
      val aliased = Vector.tabulate (p, fn _ => false)
      val bT = T.fromRealVector ([p, p], bMat)
      val xbT = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = xInstrT, b = bT, beta = 0.0, c = NONE}
      val xbV = T.toRealVector xbT
      val lev = RealVector.tabulate (n, fn i =>
        let
          fun ss (j, acc) =
            if j >= p then acc
            else ss (j + 1, acc + RealVector.sub (xInstrV, i * p + j) * RealVector.sub (xbV, i * p + j))
        in Real.min (1.0, Real.max (0.0, ss (0, 0.0))) end)
    in
      finalizeIvFit (method, prep, beta, aliased, p, bMat, xInstrV, lev, SOME kVal, covType, NONE, alpha)
    end

  fun fitLiml spec : iv_fit =
    translateBoundary (fn () => fitKClassCore ("LIML", NONE, spec))

  fun fitFuller {y, xExog, xEndog, zExcl, fullerAlpha, weights, featureNames, covType, alpha} : iv_fit =
    translateBoundary (fn () =>
      fitKClassCore ("Fuller", SOME fullerAlpha,
        {y = y, xExog = xExog, xEndog = xEndog, zExcl = zExcl, weights = weights,
         featureNames = featureNames, covType = covType, alpha = alpha}))

  fun fitGmm {mode, y, xExog, xEndog, zExcl, weights, featureNames, covType, alpha} : iv_fit =
    translateBoundary (fn () =>
      let
        val () =
          case mode of
            GmmIterated {maxIter, tol} => checkTolMaxIter (tol, maxIter)
          | _ => ()
        val prep = prepareIvInputs (y, xExog, xEndog, zExcl, weights, featureNames, alpha)
        val n = #n prep
        val nEff = #nEff prep
        val p = #p prep
        val lTotal = #lTotal prep
        val xUsed = #xUsed prep
        val yUsed = #yUsed prep
        val zUsed = #zUsed prep

        val (rZ, qzV) = orthonormalBasis (n, lTotal, zUsed)
        val () =
          if rZ < p then
            StatsError.fail (StatsError.RankDeficient, "instrument matrix rank is smaller than regressor count")
          else ()
        val qzT = T.fromRealVector ([n, rZ], qzV)
        val xT = T.fromRealVector ([n, p], xUsed)
        val yT = T.fromRealVector ([n], yUsed)
        val aMat = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = xT, beta = 0.0, c = NONE}
        val bzVec = B.mv (T.transpose2d qzT, yT)
        val xScales = colL2Norms (n, p, xUsed)
        val sol1 = solveQrLeastSquaresWithScale (rZ, p, T.toRealVector aMat, T.toRealVector bzVec, SOME xScales)
        val () =
          if #rank sol1 < p then
            StatsError.fail (StatsError.RankDeficient, "second-stage projected design matrix is rank-deficient")
          else ()
        val beta1 = #beta sol1

        val zT = T.fromRealVector ([n, lTotal], zUsed)
        val szx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0 / Real.fromInt n, a = zT, b = xT, beta = 0.0, c = NONE}
        val szy = B.mv (T.transpose2d zT, T.mul (T.scalar D.f64 (1.0 / Real.fromInt n), yT))
        val ztz = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0 / Real.fromInt n, a = zT, b = zT, beta = 0.0, c = NONE}
        val ztzInv = invertSpdOrSym (lTotal, T.toRealVector ztz)
        val zAliased = Vector.tabulate (lTotal, fn _ => false)
        val zLev = RealVector.tabulate (n, fn _ => 0.0)

        fun residsFor (beta : RealVector.vector) : RealVector.vector =
          RealVector.tabulate (n, fn i =>
            let
              fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xUsed, i * p + j) * RealVector.sub (beta, j))
            in RealVector.sub (yUsed, i) - dot (0, 0.0) end)

        fun momentMean (res : RealVector.vector) : RealVector.vector =
          let
            val rT = T.fromRealVector ([n], res)
            val gBar = B.mv (T.transpose2d zT, rT)
          in RealVector.map (fn v => v / Real.fromInt n) (T.toRealVector gBar) end

        fun omegaFor (res : RealVector.vector) : RealVector.vector =
          case covType of
            Regression.CovClassical =>
              let
                val s2 = RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 res / Real.fromInt (Int.max (1, nEff))
                val ztzV = T.toRealVector ztz
              in RealVector.map (fn v => s2 * v) ztzV end
          | _ =>
              let
                val meat = computeMeat (covType, n, nEff, lTotal, rZ, Int.max (1, nEff - p), zUsed, res, zAliased, zLev)
                val scaled = RealVector.map (fn v => v / Real.fromInt n) meat
              in
                case covType of
                  Regression.CovCluster2 _ => clipPsd (lTotal, scaled)
                | _ => scaled
              end

        fun weightMatFor (res : RealVector.vector) : RealVector.vector =
          let val om = omegaFor res
          in
            (invertSpdOrSym (lTotal, om))
            handle StatsError.Error _ =>
              let val (pinvOm, _) = pinvSym (lTotal, om)
              in pinvOm end
          end

        fun gmmStep (wVec : RealVector.vector) : RealVector.vector * RealVector.vector =
          let
            val wT = T.fromRealVector ([lTotal, lTotal], wVec)
            val wszx = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = wT, b = szx, beta = 0.0, c = NONE}
            val aGmm = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = szx, b = wszx, beta = 0.0, c = NONE}
            val bGmm = B.mv (T.transpose2d wszx, szy)
            val hGmm = symmetrize (p, T.toRealVector aGmm)
            val betaNew = solveSymLinear (p, hGmm, T.toRealVector bGmm)
            val hInv = invertSpdOrSym (p, hGmm)
            val covNew = RealVector.map (fn v => v / Real.fromInt n) hInv
          in
            (betaNew, covNew)
          end

        fun jStatOf (beta : RealVector.vector, wVec : RealVector.vector) : real =
          let
            val gBar = momentMean (residsFor beta)
            val gT = T.fromRealVector ([lTotal], gBar)
            val wT = T.fromRealVector ([lTotal, lTotal], wVec)
            val wg = B.mv (wT, gT)
            val wgV = T.toRealVector wg
            fun dot (i, acc) = if i >= lTotal then acc else dot (i + 1, acc + RealVector.sub (gBar, i) * RealVector.sub (wgV, i))
          in
            Real.max (0.0, Real.fromInt n * dot (0, 0.0))
          end

        val (methodName, betaFinal, wFinal) =
          case mode of
            GmmTwoStep =>
              let
                val w2 = weightMatFor (residsFor beta1)
                val (b2, _) = gmmStep w2
              in ("GMM-2Step", b2, w2) end
          | GmmIterated {maxIter, tol} =>
              let
                fun iter (k, bCur, wCur) =
                  if k >= maxIter then (bCur, wCur)
                  else
                    let
                      val wNext = weightMatFor (residsFor bCur)
                      val (bNext, _) = gmmStep wNext
                      val diff =
                        let
                          fun mx (j, m) =
                            if j >= p then m
                            else mx (j + 1, Real.max (m, Real.abs (RealVector.sub (bNext, j) - RealVector.sub (bCur, j))))
                        in mx (0, 0.0) end
                    in
                      if diff <= tol then (bNext, wNext)
                      else iter (k + 1, bNext, wNext)
                    end
                val (bIt, wIt) = iter (0, beta1, ztzInv)
              in ("GMM-Iterated", bIt, wIt) end
          | GmmCue =>
              let
                val w2 = weightMatFor (residsFor beta1)
                val (b2, _) = gmmStep w2
                fun obj (bt : T.f64) : real =
                  let
                    val bv = T.toRealVector bt
                    val res = residsFor bv
                    val wCur = weightMatFor res
                  in jStatOf (bv, wCur) end
                fun gradCd (bt : T.f64) : T.f64 =
                  let
                    val bv = T.toRealVector bt
                  in
                    T.fromRealVector ([p], RealVector.tabulate (p, fn j =>
                      let
                        val h = 1.0e~6 * Real.max (1.0, Real.abs (RealVector.sub (bv, j)))
                        val bPlus = T.fromRealVector ([p], RealVector.tabulate (p, fn i =>
                          if i = j then RealVector.sub (bv, i) + h else RealVector.sub (bv, i)))
                        val bMinus = T.fromRealVector ([p], RealVector.tabulate (p, fn i =>
                          if i = j then RealVector.sub (bv, i) - h else RealVector.sub (bv, i)))
                      in (obj bPlus - obj bMinus) / (2.0 * h) end))
                  end
                val resOpt = TensorOptimize.lbfgs {
                  objective = obj,
                  grad = gradCd,
                  initial = T.fromRealVector ([p], b2),
                  historySize = 10,
                  gradTol = 1.0e~9,
                  stepTol = 1.0e~12,
                  maxIter = 200
                }
                val bCue = T.toRealVector (#params resOpt)
                val wCue = weightMatFor (residsFor bCue)
              in ("GMM-CUE", bCue, wCue) end

        val (_, covFinal) = gmmStep wFinal
        val jVal = jStatOf (betaFinal, wFinal)
        val aliased = Vector.tabulate (p, fn _ => false)
        val xHat = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = aMat, beta = 0.0, c = NONE}
        val xHatV = T.toRealVector xHat
        val fitBase = finalizeIvFit (methodName, prep, betaFinal, aliased, p, #bMat sol1, xHatV,
                                     RealVector.tabulate (n, fn _ => 0.0), NONE, covType, SOME jVal, alpha)
      in
        {
          method = #method fitBase,
          n = #n fitBase,
          nEff = #nEff fitBase,
          p = #p fitBase,
          kExog = #kExog fitBase,
          kEndog = #kEndog fitBase,
          lExcl = #lExcl fitBase,
          lTotal = #lTotal fitBase,
          rank = #rank fitBase,
          dfResid = #dfResid fitBase,
          kClass = #kClass fitBase,
          y = #y fitBase,
          x = #x fitBase,
          xExog = #xExog fitBase,
          xEndog = #xEndog fitBase,
          zExcl = #zExcl fitBase,
          zFull = #zFull fitBase,
          xInstr = #xInstr fitBase,
          weights = #weights fitBase,
          featureNames = #featureNames fitBase,
          beta = #beta fitBase,
          aliased = #aliased fitBase,
          bMat = #bMat fitBase,
          cov = covFinal,
          covType = covType,
          fitted = #fitted fitBase,
          resid = #resid fitBase,
          residUsed = #residUsed fitBase,
          leverage = #leverage fitBase,
          sigma = #sigma fitBase,
          rSquared = #rSquared fitBase,
          adjRSquared = #adjRSquared fitBase,
          fStat = #fStat fitBase,
          fPValue = #fPValue fitBase,
          jStatOpt = SOME jVal,
          gmmWeightOpt = SOME (wFinal, T.toRealVector szx),
          alpha = alpha
        }
      end)

  fun withIvCovType cov (fit : iv_fit) : iv_fit =
    translateBoundary (fn () =>
      let
        val covNew =
          case #gmmWeightOpt fit of
            NONE =>
              computeCovMatrix (cov, #n fit, #nEff fit, #p fit, #rank fit, #dfResid fit, #sigma fit,
                                #xInstr fit, #residUsed fit, #aliased fit, #bMat fit, #leverage fit)
          | SOME (wMatV, szxV) =>
              let
                val n = #n fit
                val nEff = #nEff fit
                val p = #p fit
                val lTotal = #lTotal fit
                val sqWOpt = Option.map (RealVector.map Math.sqrt) (#weights fit)
                val zUsed = case sqWOpt of NONE => #zFull fit | SOME sqW => scaleMatRows (n, lTotal, #zFull fit, sqW)
                val res = #residUsed fit
                val om =
                  case cov of
                    Regression.CovClassical =>
                      let
                        val s2 = RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 res / Real.fromInt (Int.max (1, nEff))
                        val zT = T.fromRealVector ([n, lTotal], zUsed)
                        val ztz = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans,
                                                          alpha = s2 / Real.fromInt n, a = zT, b = zT, beta = 0.0, c = NONE})
                      in symmetrize (lTotal, ztz) end
                  | _ =>
                      let
                        val (rZ, _) = orthonormalBasis (n, lTotal, zUsed)
                        val zAliased = Vector.tabulate (lTotal, fn _ => false)
                        val zLev = RealVector.tabulate (n, fn _ => 0.0)
                        val meat = computeMeat (cov, n, nEff, lTotal, rZ, Int.max (1, nEff - p), zUsed, res, zAliased, zLev)
                        val scaled = RealVector.map (fn v => v / Real.fromInt n) meat
                      in
                        case cov of
                          Regression.CovCluster2 _ => clipPsd (lTotal, scaled)
                        | _ => scaled
                      end
                val wT = T.fromRealVector ([lTotal, lTotal], wMatV)
                val szxT = T.fromRealVector ([lTotal, p], szxV)
                val omT = T.fromRealVector ([lTotal, lTotal], om)
                val wszx = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = wT, b = szxT, beta = 0.0, c = NONE}
                val hGmm = symmetrize (p, T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = szxT, b = wszx, beta = 0.0, c = NONE}))
                val hInvT = T.fromRealVector ([p, p], invertSpdOrSym (p, hGmm))
                val mid = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0,
                                  a = wszx,
                                  b = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = omT, b = wszx, beta = 0.0, c = NONE},
                                  beta = 0.0, c = NONE}
                val sand = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0 / Real.fromInt n,
                                   a = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = hInvT, b = mid, beta = 0.0, c = NONE},
                                   b = hInvT, beta = 0.0, c = NONE}
              in symmetrize (p, T.toRealVector sand) end
        val hasInt = hasConstantCol (#n fit, #p fit, #x fit, #aliased fit)
        val (_, fStat, fPValue) =
          modelFStat (#p fit, hasInt, #beta fit, covNew, #aliased fit, #x fit, #n fit, #dfResid fit)
      in
        {
          method = #method fit, n = #n fit, nEff = #nEff fit, p = #p fit, kExog = #kExog fit,
          kEndog = #kEndog fit, lExcl = #lExcl fit, lTotal = #lTotal fit, rank = #rank fit,
          dfResid = #dfResid fit, kClass = #kClass fit, y = #y fit, x = #x fit,
          xExog = #xExog fit, xEndog = #xEndog fit, zExcl = #zExcl fit, zFull = #zFull fit,
          xInstr = #xInstr fit, weights = #weights fit, featureNames = #featureNames fit,
          beta = #beta fit, aliased = #aliased fit, bMat = #bMat fit, cov = covNew,
          covType = cov, fitted = #fitted fit, resid = #resid fit, residUsed = #residUsed fit,
          leverage = #leverage fit, sigma = #sigma fit, rSquared = #rSquared fit,
          adjRSquared = #adjRSquared fit, fStat = fStat, fPValue = fPValue,
          jStatOpt = #jStatOpt fit, gmmWeightOpt = #gmmWeightOpt fit, alpha = #alpha fit
        }
      end)

  fun weakIvDiagnostics (fit : iv_fit) =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val nEff = #nEff fit
        val kExog = #kExog fit
        val kEndog = #kEndog fit
        val lExcl = #lExcl fit
        val lTotal = #lTotal fit
        val df2 = nEff - lTotal
        val () =
          if df2 <= 0 then StatsError.fail (StatsError.InsufficientData, "insufficient degrees of freedom for weak-IV diagnostics")
          else ()
        val sqWOpt = Option.map (RealVector.map Math.sqrt) (#weights fit)
        val xd = case sqWOpt of NONE => #xEndog fit | SOME sqW => scaleMatRows (n, kEndog, #xEndog fit, sqW)
        val ze = case sqWOpt of NONE => #zExcl fit | SOME sqW => scaleMatRows (n, lExcl, #zExcl fit, sqW)
        val xdT = T.fromRealVector ([n, kEndog], xd)
        val zeT = T.fromRealVector ([n, lExcl], ze)
        val (xdTilde, zeTilde) =
          case #xExog fit of
            NONE => (xdT, zeT)
          | SOME xe =>
              let
                val xeU = case sqWOpt of NONE => xe | SOME sqW => scaleMatRows (n, kExog, xe, sqW)
                val (r1, q1V) = orthonormalBasis (n, kExog, xeU)
              in
                if r1 = 0 then (xdT, zeT)
                else
                  let
                    val q1T = T.fromRealVector ([n, r1], q1V)
                    val q1x = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = xdT, beta = 0.0, c = NONE}
                    val q1z = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = zeT, beta = 0.0, c = NONE}
                  in
                    (T.sub (xdT, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = q1x, beta = 0.0, c = NONE}),
                     T.sub (zeT, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q1T, b = q1z, beta = 0.0, c = NONE}))
                  end
              end
        val zeTildeV = T.toRealVector zeTilde
        val (rZ2, q2V) = orthonormalBasisWithScale (n, lExcl, zeTildeV, SOME (colL2Norms (n, lExcl, ze)))
        val () =
          if rZ2 < kEndog then
            StatsError.fail (StatsError.RankDeficient, "excluded instruments are rank-deficient")
          else ()
        val q2T = T.fromRealVector ([n, rZ2], q2V)
        val q2x = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = q2T, b = xdTilde, beta = 0.0, c = NONE}
        val xHat2 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q2T, b = q2x, beta = 0.0, c = NONE}
        val vResidMat = T.sub (xdTilde, xHat2)
        val vTv = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0 / Real.fromInt df2, a = vResidMat, b = vResidMat, beta = 0.0, c = NONE}
        val xHatTxHat = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xHat2, b = xHat2, beta = 0.0, c = NONE}
        val aCd = T.fromRealVector ([kEndog, kEndog], symmetrize (kEndog, T.toRealVector xHatTxHat))
        val bCd = T.fromRealVector ([kEndog, kEndog], symmetrize (kEndog, T.toRealVector vTv))
        val {values = cdEigs, ...} = L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (aCd, bCd)
        val craggDonaldF = Real.max (0.0, T.get (cdEigs, [0]) / Real.fromInt rZ2)

        (* Per-endogenous first-stage regressions on Z_full *)
        val zFullV = case sqWOpt of NONE => #zFull fit | SOME sqW => scaleMatRows (n, lTotal, #zFull fit, sqW)
        val fsF = RealArray.array (kEndog, 0.0)
        val fsP = RealArray.array (kEndog, 1.0)
        val () =
          let
            fun runEndog j =
              if j >= kEndog then ()
              else
                let
                  val yj = RealVector.tabulate (n, fn i => RealVector.sub (xd, i * kEndog + j))
                  val sol = solveQrLeastSquares (n, lTotal, zFullV, yj)
                  val sigma2 = #rss sol / Real.fromInt df2
                  val covPi = computeCovMatrix (#covType fit, n, nEff, lTotal, #rank sol, df2,
                                                Math.sqrt (Real.max (0.0, sigma2)), zFullV, #resid sol,
                                                #aliased sol, #bMat sol, #leverage sol)
                  val exclIdx =
                    let
                      fun collect (a, acc) =
                        if a >= lExcl then Vector.fromList (List.rev acc)
                        else if Vector.sub (#aliased sol, kExog + a) then collect (a + 1, acc)
                        else collect (a + 1, (kExog + a) :: acc)
                    in collect (0, []) end
                  val nExclAct = Vector.length exclIdx
                  val (fVal, pVal) =
                    if nExclAct = 0 then (0.0, 1.0)
                    else
                      let
                        val bExcl = RealVector.tabulate (nExclAct, fn a => RealVector.sub (#beta sol, Vector.sub (exclIdx, a)))
                        val vExcl = RealVector.tabulate (nExclAct * nExclAct, fn idx =>
                          let val a = Vector.sub (exclIdx, idx div nExclAct) val b = Vector.sub (exclIdx, idx mod nExclAct)
                          in RealVector.sub (covPi, a * lTotal + b) end)
                        val w =
                          let
                            val s = solveSymLinear (nExclAct, vExcl, bExcl)
                            fun dot (a, acc) = if a >= nExclAct then acc else dot (a + 1, acc + RealVector.sub (bExcl, a) * RealVector.sub (s, a))
                          in Real.max (0.0, dot (0, 0.0)) end
                        val fv = w / Real.fromInt nExclAct
                        val pv = Dist.sf (Dist.FisherF {df1 = Real.fromInt nExclAct, df2 = Real.fromInt df2}) fv
                      in (fv, pv) end
                in
                  RealArray.update (fsF, j, fVal);
                  RealArray.update (fsP, j, pVal);
                  runEndog (j + 1)
                end
          in runEndog 0 end

        (* Kleibergen-Paap rk Wald F using orthonormal excluded-instrument basis Q2 (handles collinear Z2) *)
        val kpF =
          if kEndog = 1 then RealArray.sub (fsF, 0)
          else
            let
              (* With orthonormal Q2 ([n, rZ2]), G = Q2^T Q2 = I and Pi = Q2^T xdTilde = q2x *)
              val xTx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xdTilde, b = xdTilde, beta = 0.0, c = NONE}
              val {values = xEigs, vectors = xVecs} = L.eigh {uplo = L.Lower} (T.fromRealVector ([kEndog, kEndog], symmetrize (kEndog, T.toRealVector xTx)))
              fun invSqrtMat (dim, evals, vecs) =
                let
                  val d = T.fromRealVector ([1, dim], RealVector.map (fn ev => 1.0 / Math.sqrt (Real.max (1.0e~14, ev))) (T.toRealVector evals))
                  val sc = T.mul (vecs, d)
                in B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = sc, b = vecs, beta = 0.0, c = NONE} end
              val fInvSqrt = invSqrtMat (kEndog, xEigs, xVecs)
              val theta = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q2x, b = fInvSqrt, beta = 0.0, c = NONE}
              val {u, vh, ...} = L.svd {mode = L.SvdFull, algo = L.SvdBidiagQr} theta
              val qRank = kEndog - 1
              val aPerp = T.slice (u, [T.All, T.Range {start = SOME qRank, stop = SOME rZ2, step = SOME 1}])
              val svdV = T.transpose2d vh
              val bPerp = T.slice (svdV, [T.All, T.Range {start = SOME qRank, stop = SOME kEndog, step = SOME 1}])
              val lamMat = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                                   a = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = aPerp, b = theta, beta = 0.0, c = NONE},
                                   b = bPerp, beta = 0.0, c = NONE}
              val lamVec = T.toRealVector lamMat
              val mDim = rZ2 - qRank
              val za = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = q2T, b = aPerp, beta = 0.0, c = NONE}
              val vb = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                               a = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = vResidMat, b = fInvSqrt, beta = 0.0, c = NONE},
                               b = bPerp, beta = 0.0, c = NONE}
              val zaV = T.toRealVector za
              val vbV = T.toRealVector vb
              val rkStat =
                case #covType fit of
                  Regression.CovClassical =>
                    let
                      val sig2Vb = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 vbV / Real.fromInt df2
                      val lamNorm2 = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 lamVec
                    in if sig2Vb > 0.0 then lamNorm2 / sig2Vb else 0.0 end
                | ct =>
                    let
                      val sMat = RealVector.tabulate (n * mDim, fn idx =>
                        let val i = idx div mDim val m = idx mod mDim
                        in RealVector.sub (zaV, i * mDim + m) * RealVector.sub (vbV, i) end)
                      val sAliased = Vector.tabulate (mDim, fn _ => false)
                      val sLev = RealVector.tabulate (n, fn _ => 0.0)
                      val meatRaw = computeMeat (ct, n, nEff, mDim, mDim, df2, sMat, RealVector.tabulate (n, fn _ => 1.0), sAliased, sLev)
                      val meat = case ct of Regression.CovCluster2 _ => clipPsd (mDim, meatRaw) | _ => meatRaw
                      val solLam = solveSymLinear (mDim, meat, lamVec)
                      fun dot (i, acc) = if i >= mDim then acc else dot (i + 1, acc + RealVector.sub (lamVec, i) * RealVector.sub (solLam, i))
                    in Real.max (0.0, dot (0, 0.0)) end
            in rkStat / Real.fromInt rZ2 end
      in
        {
          firstStageF = RealArray.vector fsF,
          firstStagePValues = RealArray.vector fsP,
          craggDonaldF = craggDonaldF,
          kleibergenPaapF = kpF
        }
      end)

  fun hansenJ (fit : iv_fit) : {stat : real, df : int, pValue : real} =
    translateBoundary (fn () =>
      let
        val df = #lTotal fit - #p fit
      in
        if df <= 0 then {stat = 0.0, df = 0, pValue = 1.0}
        else
          case #jStatOpt fit of
            SOME j =>
              let val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) j
              in {stat = j, df = df, pValue = pv} end
          | NONE =>
              let
                val n = #n fit
                val nEff = #nEff fit
                val lTotal = #lTotal fit
                val sqWOpt = Option.map (RealVector.map Math.sqrt) (#weights fit)
                val zUsed = case sqWOpt of NONE => #zFull fit | SOME sqW => scaleMatRows (n, lTotal, #zFull fit, sqW)
                val eUsed = #residUsed fit
              in
                case #covType fit of
                  Regression.CovClassical =>
                    let
                      val (rZ, qzV) = orthonormalBasis (n, lTotal, zUsed)
                      val qzT = T.fromRealVector ([n, rZ], qzV)
                      val eT = T.fromRealVector ([n], eUsed)
                      val qze = B.mv (T.transpose2d qzT, eT)
                      val qzeV = T.toRealVector qze
                      val num = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 qzeV
                      val rss = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 eUsed
                      val stat = if rss > 0.0 then Real.fromInt nEff * num / rss else 0.0
                      val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) stat
                    in {stat = stat, df = df, pValue = pv} end
                | ct =>
                    (* Wooldridge (1995) robust overidentification score test using U_perp in col(Z) orthogonal to P_Z X *)
                    let
                      val lExcl = #lExcl fit
                      val p = #p fit
                      val xUsed = case sqWOpt of NONE => #x fit | SOME sqW => scaleMatRows (n, p, #x fit, sqW)
                      val zeUsed = case sqWOpt of NONE => #zExcl fit | SOME sqW => scaleMatRows (n, lExcl, #zExcl fit, sqW)
                      val (rZ, qzV) = orthonormalBasis (n, lTotal, zUsed)
                      val qzT = T.fromRealVector ([n, rZ], qzV)
                      val xT = T.fromRealVector ([n, p], xUsed)
                      val qzx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = xT, beta = 0.0, c = NONE}
                      val xHatV = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = qzx, beta = 0.0, c = NONE})
                      val (rX, qxV) = orthonormalBasis (n, p, xHatV)
                      val qxT = T.fromRealVector ([n, rX], qxV)
                      val zeT = T.fromRealVector ([n, lExcl], zeUsed)
                      val qxZe = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = qxT, b = zeT, beta = 0.0, c = NONE}
                      val zPerpT = T.sub (zeT, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = qxT, b = qxZe, beta = 0.0, c = NONE})
                      val zPerpV = T.toRealVector zPerpT
                      val (rPerp, qPerpV) = orthonormalBasisWithScale (n, lExcl, zPerpV, SOME (colL2Norms (n, lExcl, zeUsed)))
                      val dfUse = Int.min (df, rPerp)
                    in
                      if dfUse <= 0 then {stat = 0.0, df = 0, pValue = 1.0}
                      else
                        let
                          val uSub = T.slice (T.fromRealVector ([n, rPerp], qPerpV),
                                              [T.All, T.Range {start = SOME 0, stop = SOME dfUse, step = SOME 1}])
                          val uV = T.toRealVector uSub
                          val eT = T.fromRealVector ([n], eUsed)
                          val sumG = T.toRealVector (B.mv (T.transpose2d uSub, eT))
                          val uAliased = Vector.tabulate (dfUse, fn _ => false)
                          val uLev = RealVector.tabulate (n, fn _ => 0.0)
                          val meat = computeMeat (ct, n, nEff, dfUse, dfUse, Int.max (1, nEff - p), uV, eUsed, uAliased, uLev)
                          val meatUse = case ct of Regression.CovCluster2 _ => clipPsd (dfUse, meat) | _ => meat
                          val sol = solveSymLinear (dfUse, meatUse, sumG)
                          fun dot (i, acc) = if i >= dfUse then acc else dot (i + 1, acc + RealVector.sub (sumG, i) * RealVector.sub (sol, i))
                          val stat = Real.max (0.0, dot (0, 0.0))
                          val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt dfUse}) stat
                        in {stat = stat, df = dfUse, pValue = pv} end
                    end
              end
      end)

  fun hausmanTest (fit : iv_fit) : {stat : real, df : int, pValue : real} =
    translateBoundary (fn () =>
      let
        val n = #n fit
        val nEff = #nEff fit
        val p = #p fit
        val kEndog = #kEndog fit
        val lTotal = #lTotal fit
        val sqWOpt = Option.map (RealVector.map Math.sqrt) (#weights fit)
        val zUsed = case sqWOpt of NONE => #zFull fit | SOME sqW => scaleMatRows (n, lTotal, #zFull fit, sqW)
        val xdUsed = case sqWOpt of NONE => #xEndog fit | SOME sqW => scaleMatRows (n, kEndog, #xEndog fit, sqW)
        val xUsed = case sqWOpt of NONE => #x fit | SOME sqW => scaleMatRows (n, p, #x fit, sqW)
        val yUsed = case sqWOpt of NONE => #y fit | SOME sqW => scaleVecElems (n, #y fit, sqW)
        val vArr = RealArray.array (n * kEndog, 0.0)
        val () =
          let
            fun fs j =
              if j >= kEndog then ()
              else
                let
                  val yj = RealVector.tabulate (n, fn i => RealVector.sub (xdUsed, i * kEndog + j))
                  val sol = solveQrLeastSquares (n, lTotal, zUsed, yj)
                  fun cp i =
                    if i >= n then ()
                    else (RealArray.update (vArr, i * kEndog + j, RealVector.sub (#resid sol, i)); cp (i + 1))
                in cp 0; fs (j + 1) end
          in fs 0 end
        val pAug = p + kEndog
        val xAug = hconcatMats (n, p, xUsed, kEndog, RealArray.vector vArr)
        val solAug = solveQrLeastSquares (n, pAug, xAug, yUsed)
        val dfRes = nEff - #rank solAug
        val () =
          if dfRes <= 0 then StatsError.fail (StatsError.InsufficientData, "insufficient degrees of freedom for Hausman test")
          else ()
        val sigma = Math.sqrt (#rss solAug / Real.fromInt dfRes)
        val covAug = computeCovMatrix (#covType fit, n, nEff, pAug, #rank solAug, dfRes, sigma,
                                       xAug, #resid solAug, #aliased solAug, #bMat solAug, #leverage solAug)
        val activeV =
          let
            fun col (j, acc) =
              if j >= kEndog then Vector.fromList (List.rev acc)
              else if Vector.sub (#aliased solAug, p + j) then col (j + 1, acc)
              else col (j + 1, (p + j) :: acc)
          in col (0, []) end
        val q = Vector.length activeV
      in
        if q = 0 then {stat = 0.0, df = 0, pValue = 1.0}
        else
          let
            val bSub = RealVector.tabulate (q, fn a => RealVector.sub (#beta solAug, Vector.sub (activeV, a)))
            val vSub = RealVector.tabulate (q * q, fn idx =>
              let val a = Vector.sub (activeV, idx div q) val b = Vector.sub (activeV, idx mod q)
              in RealVector.sub (covAug, a * pAug + b) end)
            val sol = solveSymLinear (q, vSub, bSub)
            fun dot (i, acc) = if i >= q then acc else dot (i + 1, acc + RealVector.sub (bSub, i) * RealVector.sub (sol, i))
            val stat = Real.max (0.0, dot (0, 0.0))
            val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt q}) stat
          in {stat = stat, df = q, pValue = pv} end
      end)

  fun coefTable (fit : iv_fit) =
    buildCoefTable (#featureNames fit, #beta fit, #cov fit, #aliased fit, SOME (#dfResid fit), #alpha fit)

  fun params (fit : iv_fit) = T.fromRealVector ([#p fit], #beta fit)
  fun covParams (fit : iv_fit) = T.fromRealVector ([#p fit, #p fit], #cov fit)
  fun fittedValues (fit : iv_fit) = T.fromRealVector ([#n fit], #fitted fit)
  fun residuals (fit : iv_fit) = T.fromRealVector ([#n fit], #resid fit)

  fun summary (fit : iv_fit) = {
    method = #method fit,
    n = #nEff fit,
    rank = #rank fit,
    nInstruments = #lTotal fit,
    dfResid = #dfResid fit,
    kClass = #kClass fit,
    rSquared = #rSquared fit,
    adjRSquared = #adjRSquared fit,
    fStat = #fStat fit,
    fPValue = #fPValue fit,
    sigma = #sigma fit
  }

  fun predict (fit : iv_fit) (xNew : T.f64) : {mean : T.f64, se : T.f64} =
    translateBoundary (fn () =>
      let
        val (m, c, xNewV) = checkMat2D ("xNew", xNew, NONE)
        val p = #p fit
        val () = if c <> p then StatsError.fail (StatsError.ShapeMismatch, "xNew column count must match p") else ()
        val beta = #beta fit
        val cov = #cov fit
        val meanV = RealVector.tabulate (m, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xNewV, i * p + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) end)
        val xCov = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                           a = T.fromRealVector ([m, p], xNewV),
                           b = T.fromRealVector ([p, p], cov), beta = 0.0, c = NONE}
        val xcV = T.toRealVector xCov
        val seV = RealVector.tabulate (m, fn i =>
          let
            fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xNewV, i * p + j) * RealVector.sub (xcV, i * p + j))
          in Math.sqrt (Real.max (0.0, dot (0, 0.0))) end)
      in
        {mean = T.fromRealVector ([m], meanV), se = T.fromRealVector ([m], seV)}
      end)

  (* ---- Systems of Equations: SUR & 3SLS ---- *)

  fun solveSystemCore (method : string, equations : equation_spec list, instrumentsOpt : T.f64 option,
                       iterated : bool, maxIter : int, tol : real, alpha : real) : system_fit =
    let
      val () = checkAlpha alpha
      val () = if iterated then checkTolMaxIter (tol, maxIter) else ()
      val () =
        case equations of
          [] => StatsError.fail (StatsError.EmptyData, "equations list must be non-empty")
        | _ => ()
      val mEq = length equations
      val () = if mEq > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "too many equations") else ()
      val (n0, _) = checkVec1D ("equation 0 y", #y (hd equations))
      val eqList = Vector.fromList equations
      val parsed = Vector.tabulate (mEq, fn m =>
        let
          val eq = Vector.sub (eqList, m)
          val (ny, yv) = checkVec1D ("equation y", #y eq)
          val () = if ny <> n0 then StatsError.fail (StatsError.ShapeMismatch, "all equations must share sample size n") else ()
          val (_, pm, xv) = checkMat2D ("equation x", #x eq, SOME n0)
          val fNames =
            case #featureNames eq of
              NONE => Vector.tabulate (pm, fn j => "eq" ^ Int.toString m ^ "_x" ^ Int.toString j)
            | SOME fnms =>
                if Vector.length fnms <> pm then
                  StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch in equation " ^ Int.toString m)
                else fnms
        in (yv, pm, xv, fNames) end)
      val pCounts = Vector.map #2 parsed
      val totalP = Vector.foldl (op +) 0 pCounts
      val () = if totalP > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "total parameter count exceeds limit") else ()
      val pOffsets =
        let
          val arr = Array.array (mEq, 0)
          fun go (m, acc) = if m >= mEq then () else (Array.update (arr, m, acc); go (m + 1, acc + Vector.sub (pCounts, m)))
          val () = go (0, 0)
        in Array.vector arr end
      val eqNames = Vector.map #4 parsed
      val yVecs = Vector.map #1 parsed
      val xVecs = Vector.map #3 parsed

      (* Projection onto Z for 3SLS (or identity for SUR) *)
      val (xProjTen, zRankOpt) =
        case instrumentsOpt of
          NONE =>
            (Vector.tabulate (mEq, fn m => T.fromRealVector ([n0, Vector.sub (pCounts, m)], Vector.sub (xVecs, m))), NONE)
        | SOME zTen =>
            let
              val (_, lZ, zv) = checkMat2D ("instruments", zTen, SOME n0)
              val (rZ, qzV) = orthonormalBasis (n0, lZ, zv)
              val () =
                if rZ = 0 then
                  StatsError.fail (StatsError.RankDeficient, "instruments matrix has zero rank")
                else ()
              val qzT = T.fromRealVector ([n0, rZ], qzV)
              val xp = Vector.tabulate (mEq, fn m =>
                let
                  val pm = Vector.sub (pCounts, m)
                  val () = if rZ < pm then StatsError.fail (StatsError.RankDeficient, "instruments rank smaller than equation regressor count") else ()
                  val xT = T.fromRealVector ([n0, pm], Vector.sub (xVecs, m))
                  val qzx = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = xT, beta = 0.0, c = NONE}
                in B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = qzT, b = qzx, beta = 0.0, c = NONE} end)
            in (xp, SOME rZ) end

      (* Precompute cross-products Xp_m^T Xp_k and Xp_m^T y_k *)
      val xtxBlocks = Array2.tabulate Array2.RowMajor (mEq, mEq, fn (m, k) =>
        let
          val xm = Vector.sub (xProjTen, m)
          val xk = Vector.sub (xProjTen, k)
          val prod = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = xm, b = xk, beta = 0.0, c = NONE}
        in T.toRealVector prod end)
      val xtyBlocks = Array2.tabulate Array2.RowMajor (mEq, mEq, fn (m, k) =>
        let
          val xm = Vector.sub (xProjTen, m)
          val yk = T.fromRealVector ([n0], Vector.sub (yVecs, k))
          val prod = B.mv (T.transpose2d xm, yk)
        in T.toRealVector prod end)

      (* Initial equation-by-equation OLS / 2SLS *)
      val initBetaArr = RealArray.array (totalP, 0.0)
      val () =
        let
          fun initEq m =
            if m >= mEq then ()
            else
              let
                val pm = Vector.sub (pCounts, m)
                val off = Vector.sub (pOffsets, m)
                val scaleOpt = Option.map (fn _ => colL2Norms (n0, pm, Vector.sub (xVecs, m))) zRankOpt
                val sol = solveQrLeastSquaresWithScale (n0, pm, T.toRealVector (Vector.sub (xProjTen, m)), Vector.sub (yVecs, m), scaleOpt)
                val () = if #rank sol < pm then StatsError.fail (StatsError.RankDeficient, "singular regressor matrix in equation " ^ Int.toString m) else ()
                fun cp j = if j >= pm then () else (RealArray.update (initBetaArr, off + j, RealVector.sub (#beta sol, j)); cp (j + 1))
              in cp 0; initEq (m + 1) end
        in initEq 0 end
      val initBeta = RealArray.vector initBetaArr

      fun computeResiduals (beta : RealVector.vector) : RealVector.vector vector =
        Vector.tabulate (mEq, fn m =>
          let
            val pm = Vector.sub (pCounts, m)
            val off = Vector.sub (pOffsets, m)
            val xv = Vector.sub (xVecs, m)
            val yv = Vector.sub (yVecs, m)
          in
            RealVector.tabulate (n0, fn i =>
              let
                fun dot (j, acc) =
                  if j >= pm then acc
                  else dot (j + 1, acc + RealVector.sub (xv, i * pm + j) * RealVector.sub (beta, off + j))
              in RealVector.sub (yv, i) - dot (0, 0.0) end)
          end)

      fun computeSigmaMat (resids : RealVector.vector vector) : RealVector.vector =
        RealVector.tabulate (mEq * mEq, fn idx =>
          let
            val m = idx div mEq
            val k = idx mod mEq
            val rm = Vector.sub (resids, m)
            val rk = Vector.sub (resids, k)
            fun dot (i, acc) = if i >= n0 then acc else dot (i + 1, acc + RealVector.sub (rm, i) * RealVector.sub (rk, i))
          in dot (0, 0.0) / Real.fromInt n0 end)

      fun glsStep (sigmaVec : RealVector.vector) : RealVector.vector * RealVector.vector =
        let
          val omega = invertSpdOrSym (mEq, sigmaVec)
          val lhsArr = RealArray.array (totalP * totalP, 0.0)
          val rhsArr = RealArray.array (totalP, 0.0)
          fun fillM m =
            if m >= mEq then ()
            else
              let
                val pm = Vector.sub (pCounts, m)
                val offM = Vector.sub (pOffsets, m)
                fun fillK k =
                  if k >= mEq then ()
                  else
                    let
                      val pk = Vector.sub (pCounts, k)
                      val offK = Vector.sub (pOffsets, k)
                      val wmk = RealVector.sub (omega, m * mEq + k)
                      val xx = Array2.sub (xtxBlocks, m, k)
                      val xy = Array2.sub (xtyBlocks, m, k)
                      fun addR i =
                        if i >= pm then ()
                        else
                          let
                            val _ = RealArray.update (rhsArr, offM + i, RealArray.sub (rhsArr, offM + i) + wmk * RealVector.sub (xy, i))
                            fun addC j =
                              if j >= pk then ()
                              else
                                (RealArray.update (lhsArr, (offM + i) * totalP + (offK + j),
                                   RealArray.sub (lhsArr, (offM + i) * totalP + (offK + j)) + wmk * RealVector.sub (xx, i * pk + j));
                                 addC (j + 1))
                          in addC 0; addR (i + 1) end
                    in addR 0; fillK (k + 1) end
              in fillK 0; fillM (m + 1) end
          val () = fillM 0
          val lhsV = symmetrize (totalP, RealArray.vector lhsArr)
          val covMat = invertSpdOrSym (totalP, lhsV)
          val betaNew = solveSymLinear (totalP, lhsV, RealArray.vector rhsArr)
        in
          (betaNew, covMat)
        end

      val (betaFinal, covFinal, sigmaFinal, iters, conv) =
        let
          val s0 = computeSigmaMat (computeResiduals initBeta)
          val (b1, c1) = glsStep s0
        in
          if not iterated then (b1, c1, computeSigmaMat (computeResiduals b1), 1, true)
          else
            let
              fun loop (it, bPrev, cPrev, sPrev) =
                if it >= maxIter then (bPrev, cPrev, sPrev, it, false)
                else
                  let
                    val sNext = computeSigmaMat (computeResiduals bPrev)
                    val (bNext, cNext) = glsStep sNext
                    val diff =
                      let fun mx (j, m) = if j >= totalP then m else mx (j + 1, Real.max (m, Real.abs (RealVector.sub (bNext, j) - RealVector.sub (bPrev, j))))
                      in mx (0, 0.0) end
                  in
                    if diff <= tol then (bNext, cNext, computeSigmaMat (computeResiduals bNext), it + 1, true)
                    else loop (it + 1, bNext, cNext, sNext)
                  end
            in loop (1, b1, c1, s0) end
        end

      val resFinal = computeResiduals betaFinal
      val fitFinal = Vector.tabulate (mEq, fn m =>
        let val yv = Vector.sub (yVecs, m) val rv = Vector.sub (resFinal, m)
        in RealVector.tabulate (n0, fn i => RealVector.sub (yv, i) - RealVector.sub (rv, i)) end)

      (* Breusch-Pagan test of cross-equation independence *)
      val (bpStat, bpDf, bpPValue) =
        if mEq < 2 then (0.0, 0, 1.0)
        else
          let
            fun sumSq (m, k, acc) =
              if m >= mEq then acc
              else if k >= mEq then sumSq (m + 1, m + 2, acc)
              else
                let
                  val smm = RealVector.sub (sigmaFinal, m * mEq + m)
                  val skk = RealVector.sub (sigmaFinal, k * mEq + k)
                  val smk = RealVector.sub (sigmaFinal, m * mEq + k)
                  val r2 = if smm > 0.0 andalso skk > 0.0 then (smk * smk) / (smm * skk) else 0.0
                in sumSq (m, k + 1, acc + r2) end
            val stat = Real.fromInt n0 * sumSq (0, 1, 0.0)
            val dfBp = (mEq * (mEq - 1)) div 2
            val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt dfBp}) stat
          in (stat, dfBp, pv) end

      (* McElroy system R^2 = 1 - e' (Sigma^-1 otimes I) e / (y_c' (Sigma^-1 otimes I) y_c) *)
      val sysR2 =
        let
          val omega = invertSpdOrSym (mEq, sigmaFinal)
          val yCentered = Vector.tabulate (mEq, fn m =>
            let
              val yv = Vector.sub (yVecs, m)
              val ym = RealVector.foldl (op +) 0.0 yv / Real.fromInt n0
            in RealVector.map (fn v => v - ym) yv end)
          fun quadForm vecs =
            let
              fun mLoop (m, acc) =
                if m >= mEq then acc
                else
                  let
                    val vm = Vector.sub (vecs, m)
                    fun kLoop (k, kAcc) =
                      if k >= mEq then kAcc
                      else
                        let
                          val vk = Vector.sub (vecs, k)
                          val w = RealVector.sub (omega, m * mEq + k)
                          fun dot (i, dAcc) = if i >= n0 then dAcc else dot (i + 1, dAcc + RealVector.sub (vm, i) * RealVector.sub (vk, i))
                        in kLoop (k + 1, kAcc + w * dot (0, 0.0)) end
                  in mLoop (m + 1, acc + kLoop (0, 0.0)) end
            in mLoop (0, 0.0) end
          val num = quadForm resFinal
          val den = quadForm yCentered
        in if den > 0.0 then 1.0 - num / den else 0.0 end
      val dfResid = n0 * mEq - totalP
    in
      {
        method = method,
        n = n0,
        nEquations = mEq,
        eqFeatureCounts = pCounts,
        eqNames = eqNames,
        beta = betaFinal,
        cov = covFinal,
        sigmaMat = sigmaFinal,
        fittedEqs = fitFinal,
        residEqs = resFinal,
        dfResid = dfResid,
        systemRSquared = sysR2,
        bpStat = bpStat,
        bpDf = bpDf,
        bpPValue = bpPValue,
        iterations = iters,
        converged = conv,
        alpha = alpha
      }
    end

  fun fitSur {equations, iterated, maxIter, tol, alpha} : system_fit =
    translateBoundary (fn () =>
      solveSystemCore (if iterated then "ISUR" else "SUR", equations, NONE, iterated, maxIter, tol, alpha))

  fun fitThreeSls {equations, instruments, iterated, maxIter, tol, alpha} : system_fit =
    translateBoundary (fn () =>
      solveSystemCore (if iterated then "I3SLS" else "3SLS", equations, SOME instruments, iterated, maxIter, tol, alpha))

  fun systemCoefTable (fit : system_fit) : Regression.coef_row vector =
    let
      val namesList =
        let
          fun collect (m, acc) =
            if m >= #nEquations fit then List.concat (List.rev acc)
            else
              let val nm = Vector.sub (#eqNames fit, m)
              in collect (m + 1, List.tabulate (Vector.length nm, fn j => Vector.sub (nm, j)) :: acc) end
        in Vector.fromList (collect (0, [])) end
      val aliased = Vector.tabulate (Vector.length namesList, fn _ => false)
    in
      buildCoefTable (namesList, #beta fit, #cov fit, aliased, NONE, #alpha fit)
    end

  fun systemEquationCoefTable (eqIdx : int) (fit : system_fit) : Regression.coef_row vector =
    translateBoundary (fn () =>
      let
        val () =
          if eqIdx < 0 orelse eqIdx >= #nEquations fit then
            StatsError.fail (StatsError.InvalidInput, "equation index out of range")
          else ()
        val pm = Vector.sub (#eqFeatureCounts fit, eqIdx)
        val totalP = RealVector.length (#beta fit)
        val off =
          let fun sum (m, acc) = if m >= eqIdx then acc else sum (m + 1, acc + Vector.sub (#eqFeatureCounts fit, m))
          in sum (0, 0) end
        val bEq = RealVector.tabulate (pm, fn j => RealVector.sub (#beta fit, off + j))
        val cEq = RealVector.tabulate (pm * pm, fn idx =>
          let val i = off + (idx div pm) val j = off + (idx mod pm)
          in RealVector.sub (#cov fit, i * totalP + j) end)
        val nms = Vector.sub (#eqNames fit, eqIdx)
        val aliased = Vector.tabulate (pm, fn _ => false)
      in
        buildCoefTable (nms, bEq, cEq, aliased, NONE, #alpha fit)
      end)

  fun systemParams (fit : system_fit) = T.fromRealVector ([RealVector.length (#beta fit)], #beta fit)
  fun systemCovParams (fit : system_fit) =
    let val p = RealVector.length (#beta fit)
    in T.fromRealVector ([p, p], #cov fit) end
  fun systemResidualCov (fit : system_fit) =
    let val m = #nEquations fit
    in T.fromRealVector ([m, m], #sigmaMat fit) end
  fun systemFittedValues (fit : system_fit) =
    Vector.map (fn v => T.fromRealVector ([#n fit], v)) (#fittedEqs fit)
  fun systemResiduals (fit : system_fit) =
    Vector.map (fn v => T.fromRealVector ([#n fit], v)) (#residEqs fit)
  fun systemSummary (fit : system_fit) = {
    method = #method fit, n = #n fit, nEquations = #nEquations fit, dfResid = #dfResid fit,
    systemRSquared = #systemRSquared fit, bpStat = #bpStat fit, bpDf = #bpDf fit,
    bpPValue = #bpPValue fit, iterations = #iterations fit, converged = #converged fit
  }

  fun systemPredict (eqIdx : int) (fit : system_fit) (xNew : T.f64) : {mean : T.f64, se : T.f64} =
    translateBoundary (fn () =>
      let
        val () =
          if eqIdx < 0 orelse eqIdx >= #nEquations fit then
            StatsError.fail (StatsError.InvalidInput, "equation index out of range")
          else ()
        val pm = Vector.sub (#eqFeatureCounts fit, eqIdx)
        val (m, c, xNewV) = checkMat2D ("xNew", xNew, NONE)
        val () = if c <> pm then StatsError.fail (StatsError.ShapeMismatch, "xNew column count mismatch") else ()
        val totalP = RealVector.length (#beta fit)
        val off =
          let fun sum (k, acc) = if k >= eqIdx then acc else sum (k + 1, acc + Vector.sub (#eqFeatureCounts fit, k))
          in sum (0, 0) end
        val bEq = RealVector.tabulate (pm, fn j => RealVector.sub (#beta fit, off + j))
        val cEq = RealVector.tabulate (pm * pm, fn idx =>
          let val i = off + (idx div pm) val j = off + (idx mod pm)
          in RealVector.sub (#cov fit, i * totalP + j) end)
        val meanV = RealVector.tabulate (m, fn i =>
          let fun dot (j, acc) = if j >= pm then acc else dot (j + 1, acc + RealVector.sub (xNewV, i * pm + j) * RealVector.sub (bEq, j))
          in dot (0, 0.0) end)
        val xCov = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                           a = T.fromRealVector ([m, pm], xNewV),
                           b = T.fromRealVector ([pm, pm], cEq), beta = 0.0, c = NONE}
        val xcV = T.toRealVector xCov
        val seV = RealVector.tabulate (m, fn i =>
          let fun dot (j, acc) = if j >= pm then acc else dot (j + 1, acc + RealVector.sub (xNewV, i * pm + j) * RealVector.sub (xcV, i * pm + j))
          in Math.sqrt (Real.max (0.0, dot (0, 0.0))) end)
      in
        {mean = T.fromRealVector ([m], meanV), se = T.fromRealVector ([m], seV)}
      end)

  (* ---- Panel Econometrics ---- *)

  fun factorEncode (n : int, rawIds : Int64.int vector) : int * int vector =
    let
      val order = sortIndicesBy (n, fn (i, j) => Int64.<= (Vector.sub (rawIds, i), Vector.sub (rawIds, j)))
      val codeArr = Array.array (n, 0)
      fun assign (idx, curCode, prevId) =
        if idx >= n then curCode + 1
        else
          let
            val row = Array.sub (order, idx)
            val cid = Vector.sub (rawIds, row)
            val nextCode = if idx = 0 then 0 else if cid <> prevId then curCode + 1 else curCode
          in
            Array.update (codeArr, row, nextCode);
            assign (idx + 1, nextCode, cid)
          end
      val nGroups = if n = 0 then 0 else assign (0, 0, Int64.fromInt 0)
      val () =
        if nGroups > #maxGroups lim then
          StatsError.fail (StatsError.LimitExceeded, "fixed-effect group count exceeds maxGroups limit")
        else ()
    in
      (nGroups, Array.vector codeArr)
    end

  fun countBipartiteComponents (n : int, wOpt : RealVector.vector option, gA : int, codesA : int vector,
                                gB : int, codesB : int vector) : int =
    let
      val total = gA + gB
      val parent = Array.tabulate (total, fn i => i)
      val rankArr = Array.array (total, 0)
      fun find x =
        let
          val px = Array.sub (parent, x)
        in
          if px = x then x
          else let val r = find px in Array.update (parent, x, r); r end
        end
      fun union (x, y) =
        let
          val rx = find x
          val ry = find y
        in
          if rx = ry then ()
          else
            let
              val kx = Array.sub (rankArr, rx)
              val ky = Array.sub (rankArr, ry)
            in
              if kx < ky then Array.update (parent, rx, ry)
              else if kx > ky then Array.update (parent, ry, rx)
              else (Array.update (parent, ry, rx); Array.update (rankArr, rx, kx + 1))
            end
        end
      val activeA = Array.array (gA, false)
      val activeB = Array.array (gB, false)
      fun linkObs i =
        if i >= n then ()
        else
          let
            val active = case wOpt of NONE => true | SOME wv => RealVector.sub (wv, i) > 0.0
          in
            if active then
              let val a = Vector.sub (codesA, i) val b = Vector.sub (codesB, i)
              in
                Array.update (activeA, a, true);
                Array.update (activeB, b, true);
                union (a, gA + b)
              end
            else ();
            linkObs (i + 1)
          end
      val () = linkObs 0
      val seen = Array.array (total, false)
      fun countRoots (i, acc) =
        if i >= total then acc
        else
          let
            val isAct = if i < gA then Array.sub (activeA, i) else Array.sub (activeB, i - gA)
          in
            if not isAct then countRoots (i + 1, acc)
            else
              let val r = find i
              in
                if Array.sub (seen, r) then countRoots (i + 1, acc)
                else (Array.update (seen, r, true); countRoots (i + 1, acc + 1))
              end
          end
    in
      countRoots (0, 0)
    end

  fun fitPanelFe {y, x, feIds, weights, featureNames, covType, alpha, maxIter, tol} : panel_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = checkTolMaxIter (tol, maxIter)
        val (n, yv) = checkVec1D ("y", y)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val kFe = Vector.length feIds
        val () =
          if kFe = 0 then StatsError.fail (StatsError.InvalidConfig, "feIds must contain at least one fixed-effect vector")
          else if kFe > 64 then StatsError.fail (StatsError.LimitExceeded, "too many fixed-effect dimensions")
          else ()
        val fNames =
          case featureNames of
            NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
          | SOME fnms =>
              if Vector.length fnms <> p then StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch")
              else fnms
        val wInfo = checkWeightsOpt (weights, n, 1)
        val wVecOpt = Option.map #1 wInfo
        val wVec = case wVecOpt of NONE => RealVector.tabulate (n, fn _ => 1.0) | SOME w => w
        val nEff = case wInfo of NONE => n | SOME (_, _, ne) => ne
        val totalW = RealVector.foldl (op +) 0.0 wVec

        val encoded = Vector.tabulate (kFe, fn k =>
          let val raw = checkI64Vec ("feIds[" ^ Int.toString k ^ "]", n, Vector.sub (feIds, k))
          in factorEncode (n, raw) end)
        val groupCounts = Vector.map #1 encoded
        val groupCodes = Vector.map #2 encoded

        (* Precompute weighted group denominators for each FE dimension *)
        val groupDenoms = Vector.tabulate (kFe, fn k =>
          let
            val gk = Vector.sub (groupCounts, k)
            val ck = Vector.sub (groupCodes, k)
            val dArr = RealArray.array (gk, 0.0)
            fun acc i =
              if i >= n then ()
              else
                let val g = Vector.sub (ck, i)
                in RealArray.update (dArr, g, RealArray.sub (dArr, g) + RealVector.sub (wVec, i)); acc (i + 1) end
          in acc 0; RealArray.vector dArr end)

        (* Connected-component absorbed degrees of freedom (Correia 2016) for k <= 2,
           and exact Schur-complement Gramian rank of active FE dummy subspace for k >= 3 *)
        val activeGroupCount = Vector.tabulate (kFe, fn k =>
          let
            val den = Vector.sub (groupDenoms, k)
          in RealVector.foldl (fn (d, c) => if d > 0.0 then c + 1 else c) 0 den end)
        fun bipartiteBound () =
          let
            val g0 = Vector.sub (activeGroupCount, 0)
            fun addDim (k, acc) =
              if k >= kFe then acc
              else
                let
                  val gk = Vector.sub (activeGroupCount, k)
                  fun maxComp (j, mc) =
                    if j >= k then mc
                    else
                      let val c = countBipartiteComponents (n, wVecOpt,
                                    Vector.sub (groupCounts, j), Vector.sub (groupCodes, j),
                                    Vector.sub (groupCounts, k), Vector.sub (groupCodes, k))
                      in maxComp (j + 1, Int.max (mc, c)) end
                  val cMax = maxComp (0, 1)
                in addDim (k + 1, acc + Int.max (0, gk - cMax)) end
          in addDim (1, g0) end
        val dfAbsorbed =
          if kFe = 1 then Vector.sub (activeGroupCount, 0)
          else if kFe = 2 then bipartiteBound ()
          else
            let
              fun findKStar (k, bestK, bestG) =
                if k >= kFe then (bestK, bestG)
                else
                  let val gk = Vector.sub (activeGroupCount, k)
                  in if gk > bestG then findKStar (k + 1, k, gk) else findKStar (k + 1, bestK, bestG) end
              val (kStar, gStarActive) = findKStar (1, 0, Vector.sub (activeGroupCount, 0))
              val otherDims = List.filter (fn k => k <> kStar) (List.tabulate (kFe, fn k => k))
              val otherDimVec = Vector.fromList otherDims
              val nOther = Vector.length otherDimVec
              val (activeMaps, lRest) =
                let
                  fun build (idx, off, acc) =
                    if idx >= nOther then (Vector.fromList (List.rev acc), off)
                    else
                      let
                        val k = Vector.sub (otherDimVec, idx)
                        val gk = Vector.sub (groupCounts, k)
                        val den = Vector.sub (groupDenoms, k)
                        val mp = Array.array (gk, ~1)
                        fun scan (g, curOff) =
                          if g >= gk then curOff
                          else if RealVector.sub (den, g) > 0.0 then
                            (Array.update (mp, g, curOff); scan (g + 1, curOff + 1))
                          else scan (g + 1, curOff)
                        val nextOff = scan (0, off)
                      in build (idx + 1, nextOff, Array.vector mp :: acc) end
                in build (0, 0, []) end
            in
              if lRest = 0 then gStarActive
              else if lRest > 2000 then bipartiteBound ()
              else
                let
                  val activeRowsList =
                    let
                      fun collect (i, acc) =
                        if i >= n then List.rev acc
                        else if RealVector.sub (wVec, i) > 0.0 then collect (i + 1, i :: acc)
                        else collect (i + 1, acc)
                    in collect (0, []) end
                  val nActive = List.length activeRowsList
                in
                  if nActive = 0 then 0
                  else
                    let
                      val activeArr = Array.fromList activeRowsList
                      fun cmpTuple (i, j) =
                        let
                          fun lp k =
                            if k >= kFe then true
                            else
                              let
                                val ck = Vector.sub (groupCodes, k)
                                val ci = Vector.sub (ck, i) val cj = Vector.sub (ck, j)
                              in if ci < cj then true else if ci > cj then false else lp (k + 1) end
                        in lp 0 end
                      fun sameTuple (i, j) =
                        let
                          fun lp k =
                            if k >= kFe then true
                            else
                              let val ck = Vector.sub (groupCodes, k)
                              in Vector.sub (ck, i) = Vector.sub (ck, j) andalso lp (k + 1) end
                        in lp 0 end
                      fun sortRows (lo, hi) =
                        if hi - lo <= 1 then ()
                        else
                          let
                            val mid = lo + (hi - lo) div 2
                            val () = (sortRows (lo, mid); sortRows (mid, hi))
                            val tmp = Array.array (hi - lo, 0)
                            fun merge (i, j, k) =
                              if i >= mid andalso j >= hi then ()
                              else if i >= mid then (Array.update (tmp, k, Array.sub (activeArr, j)); merge (i, j + 1, k + 1))
                              else if j >= hi then (Array.update (tmp, k, Array.sub (activeArr, i)); merge (i + 1, j, k + 1))
                              else
                                let val ai = Array.sub (activeArr, i) val aj = Array.sub (activeArr, j)
                                in
                                  if cmpTuple (ai, aj) then (Array.update (tmp, k, ai); merge (i + 1, j, k + 1))
                                  else (Array.update (tmp, k, aj); merge (i, j + 1, k + 1))
                                end
                            val () = merge (lo, mid, 0)
                            fun cp k = if k >= hi - lo then () else (Array.update (activeArr, lo + k, Array.sub (tmp, k)); cp (k + 1))
                          in cp 0 end
                      val () = sortRows (0, nActive)
                      val gCountStar = Vector.sub (groupCounts, kStar)
                      val starCodes = Vector.sub (groupCodes, kStar)
                      val buckets = Array.array (gCountStar, [] : int list)
                      fun fillBuckets (idx, prevRow) =
                        if idx >= nActive then ()
                        else
                          let
                            val r = Array.sub (activeArr, idx)
                            val keep = idx = 0 orelse not (sameTuple (prevRow, r))
                          in
                            if keep then
                              let val g = Vector.sub (starCodes, r)
                              in Array.update (buckets, g, r :: Array.sub (buckets, g)) end
                            else ();
                            fillBuckets (idx + 1, if keep then r else prevRow)
                          end
                      val () = fillBuckets (0, 0)
                      val sArr = RealArray.array (lRest * lRest, 0.0)
                      val bVec = RealArray.array (lRest, 0.0)
                      val inTouched = Array.array (lRest, false)
                      fun procBucket g =
                        if g >= gCountStar then ()
                        else
                          let val rows = Array.sub (buckets, g)
                          in
                            case rows of
                              [] => procBucket (g + 1)
                            | _ =>
                                let
                                  val m = List.length rows
                                  val invM = 1.0 / Real.fromInt m
                                  val touchedRef = ref ([] : int list)
                                  val colsScratch = Array.array (nOther, 0)
                                  fun accRow r =
                                    let
                                      fun getCols idx =
                                        if idx >= nOther then ()
                                        else
                                          let
                                            val k = Vector.sub (otherDimVec, idx)
                                            val rawC = Vector.sub (Vector.sub (groupCodes, k), r)
                                            val col = Vector.sub (Vector.sub (activeMaps, idx), rawC)
                                          in
                                            Array.update (colsScratch, idx, col);
                                            if not (Array.sub (inTouched, col)) then
                                              (Array.update (inTouched, col, true); touchedRef := col :: (!touchedRef))
                                            else ();
                                            RealArray.update (bVec, col, RealArray.sub (bVec, col) + 1.0);
                                            getCols (idx + 1)
                                          end
                                      val () = getCols 0
                                      fun addPairs a =
                                        if a >= nOther then ()
                                        else
                                          let
                                            val ca = Array.sub (colsScratch, a)
                                            val base = ca * lRest
                                            fun inner b =
                                              if b >= nOther then ()
                                              else
                                                let val cb = Array.sub (colsScratch, b)
                                                in RealArray.update (sArr, base + cb, RealArray.sub (sArr, base + cb) + 1.0); inner (b + 1) end
                                          in inner 0; addPairs (a + 1) end
                                    in addPairs 0 end
                                  val () = List.app accRow rows
                                  val touched = !touchedRef
                                  val () = List.app (fn a =>
                                    let
                                      val ba = RealArray.sub (bVec, a) * invM
                                      val base = a * lRest
                                    in
                                      List.app (fn b =>
                                        RealArray.update (sArr, base + b,
                                          RealArray.sub (sArr, base + b) - ba * RealArray.sub (bVec, b))) touched
                                    end) touched
                                  val () = List.app (fn a =>
                                    (RealArray.update (bVec, a, 0.0); Array.update (inTouched, a, false))) touched
                                in procBucket (g + 1) end
                          end
                      val () = procBucket 0
                      val sSym = T.fromRealVector ([lRest, lRest], symmetrize (lRest, RealArray.vector sArr))
                      val {values = sEigs, ...} = L.eigh {uplo = L.Lower} sSym
                      val sEvs = T.toRealVector sEigs
                      val maxEv = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 sEvs
                      val rankS =
                        if maxEv <= 1.0e~10 then 0
                        else
                          let val rTol = Real.max (1.0e~10, 1.0e~12 * maxEv)
                          in RealVector.foldl (fn (v, c) => if v > rTol then c + 1 else c) 0 sEvs end
                    in gStarActive + rankS end
                end
            end

        (* In-place projection P_k on a mutable RealArray of length n *)
        fun projectDimInPlace (k : int, arr : RealArray.array) : unit =
          let
            val gk = Vector.sub (groupCounts, k)
            val ck = Vector.sub (groupCodes, k)
            val den = Vector.sub (groupDenoms, k)
            val sums = RealArray.array (gk, 0.0)
            fun sumLoop i =
              if i >= n then ()
              else
                let val g = Vector.sub (ck, i)
                in RealArray.update (sums, g, RealArray.sub (sums, g) + RealVector.sub (wVec, i) * RealArray.sub (arr, i));
                   sumLoop (i + 1) end
            val () = sumLoop 0
            fun subLoop i =
              if i >= n then ()
              else
                let
                  val g = Vector.sub (ck, i)
                  val d = RealVector.sub (den, g)
                  val mu = if d > 0.0 then RealArray.sub (sums, g) / d else 0.0
                in RealArray.update (arr, i, RealArray.sub (arr, i) - mu); subLoop (i + 1) end
          in subLoop 0 end

        (* Symmetric Kaczmarz sweep T = P_0 ... P_{K-1} ... P_0 *)
        fun symSweep (v : RealVector.vector) : RealVector.vector =
          let
            val arr = RealArray.array (n, 0.0)
            val () = RealArray.copyVec {src = v, dst = arr, di = 0}
            fun fwd k = if k >= kFe then () else (projectDimInPlace (k, arr); fwd (k + 1))
            fun bwd k = if k < 0 then () else (projectDimInPlace (k, arr); bwd (k - 1))
            val () = fwd 0
            val () = bwd (kFe - 2)
          in RealArray.vector arr end

        fun wDot (a : RealVector.vector, b : RealVector.vector) : real =
          let
            fun loop (i, acc) =
              if i >= n then acc
              else loop (i + 1, acc + RealVector.sub (wVec, i) * RealVector.sub (a, i) * RealVector.sub (b, i))
          in loop (0, 0.0) end

        fun demeanVector (v : RealVector.vector) : RealVector.vector =
          if kFe = 1 then symSweep v
          else
            let
              (* CG-accelerated symmetric Kaczmarz solving (I - T) u_fe = v - T(v) *)
              val tv = symSweep v
              val r0 = RealVector.tabulate (n, fn i => RealVector.sub (v, i) - RealVector.sub (tv, i))
              val xArr = RealArray.array (n, 0.0)
              val rArr = RealArray.array (n, 0.0)
              val pArr = RealArray.array (n, 0.0)
              val () = RealArray.copyVec {src = r0, dst = rArr, di = 0}
              val () = RealArray.copyVec {src = r0, dst = pArr, di = 0}
              val rho0 = wDot (r0, r0)
              val vScale = Real.max (1.0, RealVector.foldl (fn (a, m) => Real.max (m, Real.abs a)) 0.0 v)
              val tolScaled = tol * vScale
              fun cgLoop (it, rhoPrev) =
                let
                  val maxR =
                    let
                      fun scan (i, mx) =
                        if i >= n then mx
                        else if RealVector.sub (wVec, i) > 0.0 then
                          scan (i + 1, Real.max (mx, Real.abs (RealArray.sub (rArr, i))))
                        else scan (i + 1, mx)
                    in scan (0, 0.0) end
                in
                  if maxR <= tolScaled orelse rhoPrev <= 0.0 then ()
                  else if it >= maxIter then
                    StatsError.fail (StatsError.ConvergenceFailure, "multi-way fixed effects projection failed to converge")
                  else
                    let
                      val pCur = RealArray.vector pArr
                      val tp = symSweep pCur
                      val q = RealVector.tabulate (n, fn i => RealVector.sub (pCur, i) - RealVector.sub (tp, i))
                      val denom = wDot (pCur, q)
                    in
                      if denom <= 1.0e~30 then ()
                      else
                        let
                          val alphaCg = rhoPrev / denom
                          fun upd i =
                            if i >= n then ()
                            else
                              (RealArray.update (xArr, i, RealArray.sub (xArr, i) + alphaCg * RealVector.sub (pCur, i));
                               RealArray.update (rArr, i, RealArray.sub (rArr, i) - alphaCg * RealVector.sub (q, i));
                               upd (i + 1))
                          val () = upd 0
                          val rNew = RealArray.vector rArr
                          val rhoNew = wDot (rNew, rNew)
                          val betaCg = rhoNew / rhoPrev
                          fun updP i =
                            if i >= n then ()
                            else (RealArray.update (pArr, i, RealVector.sub (rNew, i) + betaCg * RealVector.sub (pCur, i));
                                  updP (i + 1))
                          val () = updP 0
                        in cgLoop (it + 1, rhoNew) end
                    end
                end
              val () = cgLoop (0, rho0)
              val demeaned = RealVector.tabulate (n, fn i => RealVector.sub (v, i) - RealArray.sub (xArr, i))
            in
              symSweep demeaned
            end

        val yDm = demeanVector yv
        val xDmArr = RealArray.array (n * p, 0.0)
        val absorbedCol = Array.array (p, false)
        val () =
          let
            fun procCol j =
              if j >= p then ()
              else
                let
                  val col = RealVector.tabulate (n, fn i => RealVector.sub (xv, i * p + j))
                  val normOrig = Math.sqrt (wDot (col, col))
                  val colDm = demeanVector col
                  val normDm = Math.sqrt (wDot (colDm, colDm))
                in
                  if normDm <= 1.0e~10 * Real.max (1.0, normOrig) then
                    Array.update (absorbedCol, j, true)
                  else
                    let fun fill i = if i >= n then () else (RealArray.update (xDmArr, i * p + j, RealVector.sub (colDm, i)); fill (i + 1))
                    in fill 0 end;
                  procCol (j + 1)
                end
          in procCol 0 end
        val xDm = RealArray.vector xDmArr
        val (yUsed, xUsed) =
          case wInfo of
            NONE => (yDm, xDm)
          | SOME (_, sqW, _) => (scaleVecElems (n, yDm, sqW), scaleMatRows (n, p, xDm, sqW))

        val sol = solveQrLeastSquares (n, p, xUsed, yUsed)
        val aliased = Vector.tabulate (p, fn j => Array.sub (absorbedCol, j) orelse Vector.sub (#aliased sol, j))
        val dfResid = nEff - #rank sol - dfAbsorbed
        val () =
          if dfResid <= 0 then
            StatsError.fail (StatsError.InsufficientData, "insufficient residual degrees of freedom after absorbing fixed effects")
          else ()
        val sigma = Math.sqrt (#rss sol / Real.fromInt dfResid)
        val cov = computeCovMatrix (covType, n, nEff, p, #rank sol, dfResid, sigma, xUsed, #resid sol, aliased, #bMat sol, #leverage sol)

        (* Recover fixed effects via alternating projections on u = y - X * beta using unweighted residuals *)
        val beta = #beta sol
        val xb = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) end)
        val uVec = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (xb, i))
        val residUnweighted = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xDm, i * p + j) * RealVector.sub (beta, j))
          in RealVector.sub (yDm, i) - dot (0, 0.0) end)
        val feRes = RealVector.tabulate (n, fn i => RealVector.sub (uVec, i) - RealVector.sub (residUnweighted, i))
        val feEsts =
          let
            val alphas = Vector.tabulate (kFe, fn k => RealArray.array (Vector.sub (groupCounts, k), 0.0))
            val remArr = RealArray.array (n, 0.0)
            val () = RealArray.copyVec {src = feRes, dst = remArr, di = 0}
            fun updateK k =
              let
                val gk = Vector.sub (groupCounts, k)
                val ck = Vector.sub (groupCodes, k)
                val den = Vector.sub (groupDenoms, k)
                val ak = Vector.sub (alphas, k)
                val sums = RealArray.array (gk, 0.0)
                fun sLoop i =
                  if i >= n then ()
                  else (RealArray.update (sums, Vector.sub (ck, i), RealArray.sub (sums, Vector.sub (ck, i)) + RealVector.sub (wVec, i) * RealArray.sub (remArr, i));
                        sLoop (i + 1))
                val () = sLoop 0
                val delta = RealVector.tabulate (gk, fn g =>
                  let val d = RealVector.sub (den, g)
                  in if d > 0.0 then RealArray.sub (sums, g) / d else 0.0 end)
                fun aLoop g = if g >= gk then () else (RealArray.update (ak, g, RealArray.sub (ak, g) + RealVector.sub (delta, g)); aLoop (g + 1))
                fun rLoop i = if i >= n then () else (RealArray.update (remArr, i, RealArray.sub (remArr, i) - RealVector.sub (delta, Vector.sub (ck, i))); rLoop (i + 1))
              in aLoop 0; rLoop 0 end
            fun sweep it =
              if it >= (if kFe = 1 then 1 else Int.max (200, maxIter)) then ()
              else
                let
                  fun dims k = if k >= kFe then () else (updateK k; dims (k + 1))
                  val () = dims 0
                  val maxRem =
                    let
                      fun mx (i, m) =
                        if i >= n then m
                        else if RealVector.sub (wVec, i) > 0.0 then mx (i + 1, Real.max (m, Real.abs (RealArray.sub (remArr, i))))
                        else mx (i + 1, m)
                    in mx (0, 0.0) end
                in if maxRem <= 1.0e~11 then () else sweep (it + 1) end
          in
            sweep 0;
            Vector.map RealArray.vector alphas
          end

        val fittedFull = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (residUnweighted, i))
        val residFull = residUnweighted
        val residUsed = #resid sol
        val tssWithin = wDot (yDm, yDm)
        val yMean =
          let fun s (i, acc) = if i >= n then acc / totalW else s (i + 1, acc + RealVector.sub (wVec, i) * RealVector.sub (yv, i))
          in s (0, 0.0) end
        val tssTotal =
          let fun s (i, acc) = if i >= n then acc else let val d = RealVector.sub (yv, i) - yMean in s (i + 1, acc + RealVector.sub (wVec, i) * d * d) end
          in s (0, 0.0) end
        val rssActual = #rss sol
        val rSqWithin = if tssWithin > 0.0 then 1.0 - rssActual / tssWithin else 0.0
        val rSqTotal = if tssTotal > 0.0 then 1.0 - rssActual / tssTotal else 0.0
        val (_, fStat, fPValue) = modelFStat (p, false, beta, cov, aliased, xUsed, n, dfResid)
      in
        {
          method = if kFe = 1 then "Panel-FE-1Way" else "Panel-FE-" ^ Int.toString kFe ^ "Way",
          n = n,
          nEff = nEff,
          nEntities = Vector.sub (activeGroupCount, 0),
          p = p,
          rank = #rank sol,
          dfAbsorbed = dfAbsorbed,
          dfResid = dfResid,
          xUsed = xUsed,
          residUsed = residUsed,
          fitted = fittedFull,
          resid = residFull,
          fixedEffects = feEsts,
          featureNames = fNames,
          beta = beta,
          aliased = aliased,
          bMat = #bMat sol,
          leverage = #leverage sol,
          cov = cov,
          covType = covType,
          weighted = Option.isSome wInfo,
          interceptMask = Vector.tabulate (p, fn _ => false),
          rSquared = rSqTotal,
          rSquaredWithin = rSqWithin,
          fStat = fStat,
          fPValue = fPValue,
          sigma = sigma,
          sigmaU = NONE,
          sigmaA = NONE,
          rho = NONE,
          alpha = alpha
        }
      end)

  fun fitPanelRe {y, x, entityIds, method, featureNames, covType, alpha} : panel_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val (n, yv) = checkVec1D ("y", y)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val rawIds = checkI64Vec ("entityIds", n, entityIds)
        val fNames =
          case featureNames of
            NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
          | SOME fnms =>
              if Vector.length fnms <> p then StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch")
              else fnms
        val (nEnt, codes) = factorEncode (n, rawIds)
        val () =
          if nEnt < 2 then StatsError.fail (StatsError.InsufficientData, "random effects require at least 2 entities")
          else ()
        val counts = Array.array (nEnt, 0)
        val ySums = RealArray.array (nEnt, 0.0)
        val xSums = RealArray.array (nEnt * p, 0.0)
        val () =
          let
            fun acc i =
              if i >= n then ()
              else
                let
                  val g = Vector.sub (codes, i)
                  val () = Array.update (counts, g, Array.sub (counts, g) + 1)
                  val () = RealArray.update (ySums, g, RealArray.sub (ySums, g) + RealVector.sub (yv, i))
                  fun accJ j =
                    if j >= p then ()
                    else (RealArray.update (xSums, g * p + j, RealArray.sub (xSums, g * p + j) + RealVector.sub (xv, i * p + j));
                          accJ (j + 1))
                in accJ 0; acc (i + 1) end
          in acc 0 end
        val yMeans = RealVector.tabulate (nEnt, fn g => RealArray.sub (ySums, g) / Real.fromInt (Array.sub (counts, g)))
        val xMeans = RealVector.tabulate (nEnt * p, fn idx =>
          let val g = idx div p in RealArray.sub (xSums, idx) / Real.fromInt (Array.sub (counts, g)) end)

        (* Within (FE) regression for sigma_u^2 *)
        val yWithin = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (yMeans, Vector.sub (codes, i)))
        val xWithin = RealVector.tabulate (n * p, fn idx =>
          let val i = idx div p val j = idx mod p val g = Vector.sub (codes, i)
          in RealVector.sub (xv, idx) - RealVector.sub (xMeans, g * p + j) end)
        val solW = solveQrLeastSquares (n, p, xWithin, yWithin)
        val dfWithin = n - nEnt - #rank solW
        val () = if dfWithin <= 0 then StatsError.fail (StatsError.InsufficientData, "insufficient within-entity degrees of freedom") else ()

        val (sigmaU2, sigmaA2) =
          case method of
            ReSwamyArora =>
              let
                val sU2 = #rss solW / Real.fromInt dfWithin
                val solB = solveQrLeastSquares (nEnt, p, xMeans, yMeans)
                val dfB = nEnt - #rank solB
                val sA2 =
                  if dfB <= 0 then 0.0
                  else
                    let
                      fun sumInvT (g, acc) =
                        if g >= nEnt then acc
                        else sumInvT (g + 1, acc + (1.0 - RealVector.sub (#leverage solB, g)) / Real.fromInt (Array.sub (counts, g)))
                      val corr = sU2 * sumInvT (0, 0.0)
                    in Real.max (0.0, (#rss solB - corr) / Real.fromInt dfB) end
              in (sU2, sA2) end
          | ReNerlove =>
              let
                val sU2 = #rss solW / Real.fromInt n
                val bW = #beta solW
                val hasInt = hasConstantCol (n, p, xv, Array.vector (Array.array (p, false)))
                val aHats = RealVector.tabulate (nEnt, fn g =>
                  let
                    fun dot (j, acc) =
                      if j >= p then acc
                      else if hasInt andalso isColConstant (n, p, xv, j) then dot (j + 1, acc)
                      else dot (j + 1, acc + RealVector.sub (xMeans, g * p + j) * RealVector.sub (bW, j))
                  in RealVector.sub (yMeans, g) - dot (0, 0.0) end)
                val aMean = RealVector.foldl (op +) 0.0 aHats / Real.fromInt nEnt
                val sA2 = RealVector.foldl (fn (a, acc) => let val d = a - aMean in acc + d * d end) 0.0 aHats / Real.fromInt (nEnt - 1)
              in (sU2, Real.max (0.0, sA2)) end

        val thetas = RealVector.tabulate (nEnt, fn g =>
          let
            val tg = Real.fromInt (Array.sub (counts, g))
            val denom = sigmaU2 + tg * sigmaA2
          in
            if denom <= 0.0 then 0.0
            else 1.0 - Math.sqrt (Real.max (0.0, sigmaU2 / denom))
          end)
        val yStar = RealVector.tabulate (n, fn i =>
          let val g = Vector.sub (codes, i)
          in RealVector.sub (yv, i) - RealVector.sub (thetas, g) * RealVector.sub (yMeans, g) end)
        val xStar = RealVector.tabulate (n * p, fn idx =>
          let val i = idx div p val j = idx mod p val g = Vector.sub (codes, i)
          in RealVector.sub (xv, idx) - RealVector.sub (thetas, g) * RealVector.sub (xMeans, g * p + j) end)

        val solRe = solveQrLeastSquares (n, p, xStar, yStar)
        val dfResid = n - #rank solRe
        val () = if dfResid <= 0 then StatsError.fail (StatsError.InsufficientData, "insufficient degrees of freedom for random effects") else ()
        val sigma = Math.sqrt (#rss solRe / Real.fromInt dfResid)
        val cov = computeCovMatrix (covType, n, n, p, #rank solRe, dfResid, sigma, xStar, #resid solRe, #aliased solRe, #bMat solRe, #leverage solRe)

        val beta = #beta solRe
        val fittedOrig = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xv, i * p + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) end)
        val residOrig = RealVector.tabulate (n, fn i => RealVector.sub (yv, i) - RealVector.sub (fittedOrig, i))

        (* Overall & within R^2 *)
        val yMeanAll = RealVector.foldl (op +) 0.0 yv / Real.fromInt n
        val tssTotal = RealVector.foldl (fn (y, acc) => let val d = y - yMeanAll in acc + d * d end) 0.0 yv
        val rssTotal = RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 residOrig
        val rSqTotal = if tssTotal > 0.0 then 1.0 - rssTotal / tssTotal else 0.0
        val tssWithin = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 yWithin
        val rssWithin = RealVector.tabulate (n, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xWithin, i * p + j) * RealVector.sub (beta, j))
          in RealVector.sub (yWithin, i) - dot (0, 0.0) end)
        val rssWithinVal = RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 rssWithin
        val rSqWithin = if tssWithin > 0.0 then 1.0 - rssWithinVal / tssWithin else 0.0

        val hasInt = hasConstantCol (n, p, xv, #aliased solRe)
        val intMask = Vector.tabulate (p, fn j => hasInt andalso isColConstant (n, p, xv, j))
        val (_, fStat, fPValue) = modelFStatWithMask (p, intMask, beta, cov, #aliased solRe, dfResid)
        val rho = if sigmaU2 + sigmaA2 > 0.0 then sigmaA2 / (sigmaU2 + sigmaA2) else 0.0
      in
        {
          method = case method of ReSwamyArora => "Panel-RE-SwamyArora" | ReNerlove => "Panel-RE-Nerlove",
          n = n, nEff = n, nEntities = nEnt, p = p, rank = #rank solRe, dfAbsorbed = 0, dfResid = dfResid,
          xUsed = xStar, residUsed = #resid solRe, fitted = fittedOrig, resid = residOrig,
          fixedEffects = Vector.fromList [], featureNames = fNames, beta = beta, aliased = #aliased solRe,
          bMat = #bMat solRe, leverage = #leverage solRe, cov = cov, covType = covType,
          weighted = false,
          interceptMask = intMask,
          rSquared = rSqTotal, rSquaredWithin = rSqWithin, fStat = fStat, fPValue = fPValue,
          sigma = sigma, sigmaU = SOME (Math.sqrt sigmaU2), sigmaA = SOME (Math.sqrt sigmaA2),
          rho = SOME rho, alpha = alpha
        }
      end)

  fun fitPanelFd {y, x, entityIds, timeIds, featureNames, covType, alpha} : panel_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val (n, yv) = checkVec1D ("y", y)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val eIds = checkI64Vec ("entityIds", n, entityIds)
        val tIds = checkI64Vec ("timeIds", n, timeIds)
        val fNames =
          case featureNames of
            NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
          | SOME fnms =>
              if Vector.length fnms <> p then StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch")
              else fnms
        val order = sortIndicesBy (n, fn (i, j) =>
          let val ei = Vector.sub (eIds, i) val ej = Vector.sub (eIds, j)
          in if Int64.< (ei, ej) then true else if Int64.> (ei, ej) then false else Int64.<= (Vector.sub (tIds, i), Vector.sub (tIds, j)) end)
        (* Check duplicate (entity, time) and build difference row index pairs *)
        val (diffPairs, nEnt) =
          let
            fun collect (k, pairs, ents) =
              if k >= n then (Vector.fromList (List.rev pairs), ents)
              else if k = 0 then collect (1, pairs, 1)
              else
                let
                  val prev = Array.sub (order, k - 1)
                  val cur = Array.sub (order, k)
                  val ep = Vector.sub (eIds, prev)
                  val ec = Vector.sub (eIds, cur)
                  val tp = Vector.sub (tIds, prev)
                  val tc = Vector.sub (tIds, cur)
                in
                  if ep = ec then
                    if tp = tc then StatsError.fail (StatsError.InvalidInput, "duplicate (entity, time) key in panel")
                    else collect (k + 1, (prev, cur) :: pairs, ents)
                  else collect (k + 1, pairs, ents + 1)
                end
          in collect (0, [], 0) end
        val nDiff = Vector.length diffPairs
        val () = if nDiff <= 1 then StatsError.fail (StatsError.InsufficientData, "insufficient differenced observations") else ()

        (* Remap covType if cluster/time vectors were supplied at length n *)
        fun sliceI64 (t : T.i64) : T.i64 =
          case T.shape t of
            [r] =>
              if r = nDiff then t
              else if r = n then
                let val tv = T.toVector t
                in T.fromVector D.i64 ([nDiff], Vector.tabulate (nDiff, fn k => Vector.sub (tv, #2 (Vector.sub (diffPairs, k))))) end
              else StatsError.fail (StatsError.ShapeMismatch, "cluster/time vector length matches neither n nor nDiff")
          | _ => StatsError.fail (StatsError.ShapeMismatch, "cluster/time vector must be 1-D")
        val covTypeEff =
          case covType of
            Regression.CovCluster1 g => Regression.CovCluster1 (sliceI64 g)
          | Regression.CovCluster2 (g1, g2) => Regression.CovCluster2 (sliceI64 g1, sliceI64 g2)
          | Regression.CovDriscollKraay {timeIdx, maxLag} => Regression.CovDriscollKraay {timeIdx = sliceI64 timeIdx, maxLag = maxLag}
          | other => other

        val dy = RealVector.tabulate (nDiff, fn k =>
          let val (i0, i1) = Vector.sub (diffPairs, k)
          in RealVector.sub (yv, i1) - RealVector.sub (yv, i0) end)
        val dxArr = RealArray.array (nDiff * p, 0.0)
        val () =
          let
            fun fillK k =
              if k >= nDiff then ()
              else
                let
                  val (i0, i1) = Vector.sub (diffPairs, k)
                  fun fillJ j =
                    if j >= p then ()
                    else (RealArray.update (dxArr, k * p + j, RealVector.sub (xv, i1 * p + j) - RealVector.sub (xv, i0 * p + j));
                          fillJ (j + 1))
                in fillJ 0; fillK (k + 1) end
          in fillK 0 end
        val dx = RealArray.vector dxArr
        val sol = solveQrLeastSquares (nDiff, p, dx, dy)
        val dfResid = nDiff - #rank sol
        val () = if dfResid <= 0 then StatsError.fail (StatsError.InsufficientData, "insufficient degrees of freedom in first-difference model") else ()
        val sigma = Math.sqrt (#rss sol / Real.fromInt dfResid)
        val cov = computeCovMatrix (covTypeEff, nDiff, nDiff, p, #rank sol, dfResid, sigma, dx, #resid sol, #aliased sol, #bMat sol, #leverage sol)
        val tss = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 dy
        val rSq = if tss > 0.0 then 1.0 - #rss sol / tss else 0.0
        val (_, fStat, fPValue) = modelFStat (p, false, #beta sol, cov, #aliased sol, dx, nDiff, dfResid)
      in
        {
          method = "Panel-FD", n = nDiff, nEff = nDiff, nEntities = nEnt, p = p, rank = #rank sol,
          dfAbsorbed = 0, dfResid = dfResid, xUsed = dx, residUsed = #resid sol,
          fitted = #fitted sol, resid = #resid sol, fixedEffects = Vector.fromList [],
          featureNames = fNames, beta = #beta sol, aliased = #aliased sol, bMat = #bMat sol,
          leverage = #leverage sol, cov = cov, covType = covTypeEff,
          weighted = false,
          interceptMask = Vector.tabulate (p, fn _ => false), rSquared = rSq,
          rSquaredWithin = rSq, fStat = fStat, fPValue = fPValue, sigma = sigma,
          sigmaU = NONE, sigmaA = NONE, rho = NONE, alpha = alpha
        }
      end)

  fun fitPanelBetween {y, x, entityIds, featureNames, covType, alpha} : panel_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val (n, yv) = checkVec1D ("y", y)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val rawIds = checkI64Vec ("entityIds", n, entityIds)
        val fNames =
          case featureNames of
            NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
          | SOME fnms =>
              if Vector.length fnms <> p then StatsError.fail (StatsError.ShapeMismatch, "featureNames length mismatch")
              else fnms
        val (nEnt, codes) = factorEncode (n, rawIds)
        val () = if nEnt < 2 then StatsError.fail (StatsError.InsufficientData, "between estimator requires at least 2 entities") else ()
        val counts = Array.array (nEnt, 0)
        val ySums = RealArray.array (nEnt, 0.0)
        val xSums = RealArray.array (nEnt * p, 0.0)
        val () =
          let
            fun acc i =
              if i >= n then ()
              else
                let
                  val g = Vector.sub (codes, i)
                  val () = Array.update (counts, g, Array.sub (counts, g) + 1)
                  val () = RealArray.update (ySums, g, RealArray.sub (ySums, g) + RealVector.sub (yv, i))
                  fun accJ j =
                    if j >= p then ()
                    else (RealArray.update (xSums, g * p + j, RealArray.sub (xSums, g * p + j) + RealVector.sub (xv, i * p + j));
                          accJ (j + 1))
                in accJ 0; acc (i + 1) end
          in acc 0 end
        val yMeans = RealVector.tabulate (nEnt, fn g => RealArray.sub (ySums, g) / Real.fromInt (Array.sub (counts, g)))
        val xMeans = RealVector.tabulate (nEnt * p, fn idx =>
          let val g = idx div p in RealArray.sub (xSums, idx) / Real.fromInt (Array.sub (counts, g)) end)
        val sol = solveQrLeastSquares (nEnt, p, xMeans, yMeans)
        val dfResid = nEnt - #rank sol
        val () = if dfResid <= 0 then StatsError.fail (StatsError.InsufficientData, "insufficient entities for between estimator") else ()
        val sigma = Math.sqrt (#rss sol / Real.fromInt dfResid)
        val cov = computeCovMatrix (covType, nEnt, nEnt, p, #rank sol, dfResid, sigma, xMeans, #resid sol, #aliased sol, #bMat sol, #leverage sol)
        val hasInt = hasConstantCol (nEnt, p, xMeans, #aliased sol)
        val intMask = Vector.tabulate (p, fn j => hasInt andalso isColConstant (nEnt, p, xMeans, j))
        val yMeanAll = RealVector.foldl (op +) 0.0 yMeans / Real.fromInt nEnt
        val tss =
          if hasInt then RealVector.foldl (fn (v, acc) => let val d = v - yMeanAll in acc + d * d end) 0.0 yMeans
          else RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 yMeans
        val rSq = if tss > 0.0 then 1.0 - #rss sol / tss else 0.0
        val (_, fStat, fPValue) = modelFStatWithMask (p, intMask, #beta sol, cov, #aliased sol, dfResid)
      in
        {
          method = "Panel-Between", n = nEnt, nEff = nEnt, nEntities = nEnt, p = p, rank = #rank sol,
          dfAbsorbed = 0, dfResid = dfResid, xUsed = xMeans, residUsed = #resid sol,
          fitted = #fitted sol, resid = #resid sol, fixedEffects = Vector.fromList [],
          featureNames = fNames, beta = #beta sol, aliased = #aliased sol, bMat = #bMat sol,
          leverage = #leverage sol, cov = cov, covType = covType, weighted = false, interceptMask = intMask, rSquared = rSq,
          rSquaredWithin = rSq, fStat = fStat, fPValue = fPValue, sigma = sigma,
          sigmaU = NONE, sigmaA = NONE, rho = NONE, alpha = alpha
        }
      end)

  fun withPanelCovType cov (fit : panel_fit) : panel_fit =
    translateBoundary (fn () =>
      let
        val covNew =
          computeCovMatrix (cov, #n fit, #nEff fit, #p fit, #rank fit, #dfResid fit, #sigma fit,
                            #xUsed fit, #residUsed fit, #aliased fit, #bMat fit, #leverage fit)
        val intMask = #interceptMask fit
        val (_, fStat, fPValue) =
          modelFStatWithMask (#p fit, intMask, #beta fit, covNew, #aliased fit, #dfResid fit)
      in
        {
          method = #method fit, n = #n fit, nEff = #nEff fit, nEntities = #nEntities fit, p = #p fit,
          rank = #rank fit, dfAbsorbed = #dfAbsorbed fit, dfResid = #dfResid fit,
          xUsed = #xUsed fit, residUsed = #residUsed fit, fitted = #fitted fit, resid = #resid fit,
          fixedEffects = #fixedEffects fit, featureNames = #featureNames fit, beta = #beta fit,
          aliased = #aliased fit, bMat = #bMat fit, leverage = #leverage fit, cov = covNew,
          covType = cov, weighted = #weighted fit, interceptMask = intMask, rSquared = #rSquared fit, rSquaredWithin = #rSquaredWithin fit,
          fStat = fStat, fPValue = fPValue, sigma = #sigma fit, sigmaU = #sigmaU fit,
          sigmaA = #sigmaA fit, rho = #rho fit, alpha = #alpha fit
        }
      end)

  fun panelCoefTable (fit : panel_fit) =
    buildCoefTable (#featureNames fit, #beta fit, #cov fit, #aliased fit, SOME (#dfResid fit), #alpha fit)
  fun panelParams (fit : panel_fit) = T.fromRealVector ([#p fit], #beta fit)
  fun panelCovParams (fit : panel_fit) = T.fromRealVector ([#p fit, #p fit], #cov fit)
  fun panelFittedValues (fit : panel_fit) = T.fromRealVector ([#n fit], #fitted fit)
  fun panelResiduals (fit : panel_fit) = T.fromRealVector ([#n fit], #resid fit)
  fun panelFixedEffects (fit : panel_fit) =
    Vector.map (fn v => T.fromRealVector ([RealVector.length v], v)) (#fixedEffects fit)
  fun panelSummary (fit : panel_fit) = {
    method = #method fit, n = #nEff fit, nEntities = #nEntities fit, rank = #rank fit,
    dfAbsorbed = #dfAbsorbed fit, dfResid = #dfResid fit, rSquared = #rSquared fit,
    rSquaredWithin = #rSquaredWithin fit, fStat = #fStat fit, fPValue = #fPValue fit,
    sigma = #sigma fit, sigmaU = #sigmaU fit, sigmaA = #sigmaA fit, rho = #rho fit
  }

  fun panelPredict (fit : panel_fit) (xNew : T.f64) : {mean : T.f64, se : T.f64} =
    translateBoundary (fn () =>
      let
        val (m, c, xNewV) = checkMat2D ("xNew", xNew, NONE)
        val p = #p fit
        val () = if c <> p then StatsError.fail (StatsError.ShapeMismatch, "xNew column count must match p") else ()
        val beta = #beta fit
        val cov = #cov fit
        val meanV = RealVector.tabulate (m, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xNewV, i * p + j) * RealVector.sub (beta, j))
          in dot (0, 0.0) end)
        val xCov = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                           a = T.fromRealVector ([m, p], xNewV),
                           b = T.fromRealVector ([p, p], cov), beta = 0.0, c = NONE}
        val xcV = T.toRealVector xCov
        val seV = RealVector.tabulate (m, fn i =>
          let fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (xNewV, i * p + j) * RealVector.sub (xcV, i * p + j))
          in Math.sqrt (Real.max (0.0, dot (0, 0.0))) end)
      in
        {mean = T.fromRealVector ([m], meanV), se = T.fromRealVector ([m], seV)}
      end)

  fun mundlakTest {y, x, entityIds, covType} : {stat : real, df : int, pValue : real} =
    translateBoundary (fn () =>
      let
        val (n, yv) = checkVec1D ("y", y)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val rawIds = checkI64Vec ("entityIds", n, entityIds)
        val (nEnt, codes) = factorEncode (n, rawIds)
        val counts = Array.array (nEnt, 0)
        val xSums = RealArray.array (nEnt * p, 0.0)
        val () =
          let
            fun acc i =
              if i >= n then ()
              else
                let
                  val g = Vector.sub (codes, i)
                  val () = Array.update (counts, g, Array.sub (counts, g) + 1)
                  fun accJ j =
                    if j >= p then ()
                    else (RealArray.update (xSums, g * p + j, RealArray.sub (xSums, g * p + j) + RealVector.sub (xv, i * p + j));
                          accJ (j + 1))
                in accJ 0; acc (i + 1) end
          in acc 0 end
        val xMeanObs = RealVector.tabulate (n * p, fn idx =>
          let val i = idx div p val j = idx mod p val g = Vector.sub (codes, i)
          in RealArray.sub (xSums, g * p + j) / Real.fromInt (Array.sub (counts, g)) end)
        (* Identify time-varying columns *)
        val tvCols =
          let
            fun chk (j, acc) =
              if j >= p then Vector.fromList (List.rev acc)
              else
                let
                  fun diffSs (i, dAcc, xAcc) =
                    if i >= n then (dAcc, xAcc)
                    else
                      let
                        val xij = RealVector.sub (xv, i * p + j)
                        val d = xij - RealVector.sub (xMeanObs, i * p + j)
                      in diffSs (i + 1, dAcc + d * d, xAcc + xij * xij) end
                  val (ds, xs) = diffSs (0, 0.0, 0.0)
                in
                  if ds > 1.0e~12 * Real.max (1.0, xs) then chk (j + 1, j :: acc)
                  else chk (j + 1, acc)
                end
          in chk (0, []) end
        val q = Vector.length tvCols
        val () = if q = 0 then StatsError.fail (StatsError.InsufficientData, "no time-varying covariates for Mundlak test") else ()
        val xBarTv = RealVector.tabulate (n * q, fn idx =>
          let val i = idx div q val j = Vector.sub (tvCols, idx mod q)
          in RealVector.sub (xMeanObs, i * p + j) end)
        val hasInt = hasConstantCol (n, p, xv, Vector.tabulate (p, fn _ => false))
        val xAug =
          if hasInt then hconcatMats (n, p, xv, q, xBarTv)
          else
            let
              val ones = RealVector.tabulate (n, fn _ => 1.0)
              val xWithInt = hconcatMats (n, 1, ones, p, xv)
            in hconcatMats (n, p + 1, xWithInt, q, xBarTv) end
        val pBase = if hasInt then p else p + 1
        val pTotal = pBase + q
        val reFit = fitPanelRe {
          y = y,
          x = T.fromRealVector ([n, pTotal], xAug),
          entityIds = entityIds,
          method = ReSwamyArora,
          featureNames = NONE,
          covType = covType,
          alpha = 0.05
        }
        val bAll = #beta reFit
        val cAll = #cov reFit
        val alAll = #aliased reFit
        val actIdx =
          let
            fun col (k, acc) =
              if k >= q then Vector.fromList (List.rev acc)
              else if Vector.sub (alAll, pBase + k) then col (k + 1, acc)
              else col (k + 1, (pBase + k) :: acc)
          in col (0, []) end
        val qAct = Vector.length actIdx
        val () = if qAct = 0 then StatsError.fail (StatsError.RankDeficient, "entity mean terms are collinear") else ()
        val bSub = RealVector.tabulate (qAct, fn a => RealVector.sub (bAll, Vector.sub (actIdx, a)))
        val vSub = RealVector.tabulate (qAct * qAct, fn idx =>
          let val a = Vector.sub (actIdx, idx div qAct) val b = Vector.sub (actIdx, idx mod qAct)
          in RealVector.sub (cAll, a * pTotal + b) end)
        val sol = solveSymLinear (qAct, vSub, bSub)
        fun dot (i, acc) = if i >= qAct then acc else dot (i + 1, acc + RealVector.sub (bSub, i) * RealVector.sub (sol, i))
        val stat = Real.max (0.0, dot (0, 0.0))
        val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt qAct}) stat
      in
        {stat = stat, df = qAct, pValue = pv}
      end)

  fun hausmanFeRe (feFit : panel_fit, reFit : panel_fit) : {stat : real, df : int, pValue : real} =
    translateBoundary (fn () =>
      let
        val p = #p feFit
        val () =
          if p <> #p reFit then StatsError.fail (StatsError.ShapeMismatch, "FE and RE fits must have the same number of covariates")
          else ()
        val idx =
          let
            fun collect (j, acc) =
              if j >= p then Vector.fromList (List.rev acc)
              else if not (Vector.sub (#aliased feFit, j)) andalso not (Vector.sub (#aliased reFit, j)) then
                collect (j + 1, j :: acc)
              else collect (j + 1, acc)
          in collect (0, []) end
        val q = Vector.length idx
        val () = if q = 0 then StatsError.fail (StatsError.InsufficientData, "no common non-aliased slopes for Hausman test") else ()
        val d = RealVector.tabulate (q, fn a =>
          let val j = Vector.sub (idx, a)
          in RealVector.sub (#beta feFit, j) - RealVector.sub (#beta reFit, j) end)
        fun extractSub (mat : RealVector.vector) : RealVector.vector =
          RealVector.tabulate (q * q, fn k =>
            let
              val a = Vector.sub (idx, k div q)
              val b = Vector.sub (idx, k mod q)
            in RealVector.sub (mat, a * p + b) end)
        (* Evaluate Hausman statistic on equilibrated difference D (V_FE - V_RE) D,
           making both the eigenvalue tolerance and quadratic form invariant to
           arbitrary per-column predictor rescaling. *)
        fun evalDiff (vFe : RealVector.vector, vRe : RealVector.vector) =
          let
            val scales = RealVector.tabulate (q, fn a =>
              let
                val cFe = Real.abs (RealVector.sub (vFe, a * q + a))
                val cRe = Real.abs (RealVector.sub (vRe, a * q + a))
                val m = Real.max (cFe, cRe)
              in if m > 0.0 then Math.sqrt m else 1.0 end)
            val vEq = symmetrize (q, RealVector.tabulate (q * q, fn k =>
              let
                val a = k div q
                val b = k mod q
              in
                (RealVector.sub (vFe, k) - RealVector.sub (vRe, k))
                / RealVector.sub (scales, a)
                / RealVector.sub (scales, b)
              end))
            val dEq = RealVector.tabulate (q, fn a =>
              RealVector.sub (d, a) / RealVector.sub (scales, a))
            val {values, vectors} = L.eigh {uplo = L.Lower} (T.fromRealVector ([q, q], vEq))
            val evals = T.toRealVector values
            val maxEig = RealVector.foldl Real.max 0.0 evals
            val minEig = RealVector.foldl Real.min Real.posInf evals
            val tol = 1.0e~10 * Real.max (1.0, maxEig)
            val vecV = T.toRealVector vectors
            fun sumStat (k, dfCnt, acc) =
              if k >= q then (dfCnt, acc)
              else
                let val ev = RealVector.sub (evals, k)
                in
                  if ev <= tol then sumStat (k + 1, dfCnt, acc)
                  else
                    let
                      fun proj (a, s) =
                        if a >= q then s
                        else proj (a + 1, s + RealVector.sub (vecV, a * q + k) * RealVector.sub (dEq, a))
                      val pd = proj (0, 0.0)
                    in sumStat (k + 1, dfCnt + 1, acc + (pd * pd) / ev) end
                end
            val (dfCnt, st) = sumStat (0, 0, 0.0)
          in
            {minEig = minEig, tol = tol, df = dfCnt, stat = st}
          end
        val vFeRaw = extractSub (#cov feFit)
        val vReRaw = extractSub (#cov reFit)
        val rawRes = evalDiff (vFeRaw, vReRaw)
        (* Under classical errors, V_FE - V_RE can fail to be PSD in finite samples
           (especially under H1 where sigma_RE^2 > sigma_FE^2) solely because FE and RE
           plug in different scalar estimates of sigma_u^2. Fall back to the common
           consistent disturbance variance (Stata sigmaless: sigma_FE^2 * (B_FE - B_RE)),
           which is guaranteed PSD for 1-way FE vs RE. *)
        val res =
          if #minEig rawRes >= ~(#tol rawRes) andalso #df rawRes > 0 then rawRes
          else
            case (#covType feFit, #covType reFit) of
              (Regression.CovClassical, Regression.CovClassical) =>
                if not (#weighted feFit) andalso not (#weighted reFit) andalso #sigma feFit > 0.0 then
                  let
                    val sigFe = #sigma feFit
                    val s2 = sigFe * sigFe
                    val vFeC = RealVector.map (fn v => s2 * v) (extractSub (#bMat feFit))
                    val vReC = RealVector.map (fn v => s2 * v) (extractSub (#bMat reFit))
                    val commonRes = evalDiff (vFeC, vReC)
                  in
                    if #df commonRes > 0 then commonRes else rawRes
                  end
                else
                  (case #sigmaU reFit of
                     SOME sU =>
                       if sU > 0.0 then
                         let
                           val s2U = sU * sU
                           val vReC = RealVector.map (fn v => s2U * v) (extractSub (#bMat reFit))
                           val commonRes = evalDiff (vFeRaw, vReC)
                         in
                           if #df commonRes > 0 andalso (#df rawRes = 0 orelse #minEig commonRes >= ~(#tol commonRes)) then
                             commonRes
                           else rawRes
                         end
                       else rawRes
                   | NONE => rawRes)
            | _ => rawRes
        val dfH = #df res
        val stat = #stat res
        val () = if dfH = 0 then StatsError.fail (StatsError.SingularMatrix, "Hausman variance difference matrix has no positive eigenvalues") else ()
        val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt dfH}) stat
      in
        {stat = stat, df = dfH, pValue = pv}
      end)

  (* ---- Arellano-Bond Dynamic Panel GMM ---- *)

  fun fitArellanoBond {y, xExog, entityIds, timeIds, arLags, maxInstrLags, collapse, twoStep, alpha} : ab_fit =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if arLags < 1 then StatsError.fail (StatsError.InvalidConfig, "arLags must be >= 1")
          else if arLags > #maxOrder lim then StatsError.fail (StatsError.LimitExceeded, "arLags exceeds maxOrder")
          else ()
        val () =
          case maxInstrLags of
            NONE => ()
          | SOME m =>
              if m < 1 then StatsError.fail (StatsError.InvalidConfig, "maxInstrLags must be >= 1")
              else if m > #maxLag lim then StatsError.fail (StatsError.LimitExceeded, "maxInstrLags exceeds maxLag")
              else ()
        val (n, yv) = checkVec1D ("y", y)
        val (kExog, xeVOpt) =
          case xExog of
            NONE => (0, NONE)
          | SOME xe =>
              let val (_, c, v) = checkMat2D ("xExog", xe, SOME n)
              in (c, SOME v) end
        val eIds = checkI64Vec ("entityIds", n, entityIds)
        val tIds = checkI64Vec ("timeIds", n, timeIds)

        (* Sort by (entity, time) and find global time grid *)
        val order = sortIndicesBy (n, fn (i, j) =>
          let val ei = Vector.sub (eIds, i) val ej = Vector.sub (eIds, j)
          in if Int64.< (ei, ej) then true else if Int64.> (ei, ej) then false else Int64.<= (Vector.sub (tIds, i), Vector.sub (tIds, j)) end)
        val minT64 = Vector.foldl Int64.min (Vector.sub (tIds, 0)) tIds
        val maxT64 = Vector.foldl Int64.max (Vector.sub (tIds, 0)) tIds
        val minTInf = Int64.toLarge minT64
        val spanInf = IntInf.- (Int64.toLarge maxT64, minTInf)
        val () =
          if IntInf.> (spanInf, IntInf.fromInt (#maxSamples lim)) then
            StatsError.fail (StatsError.LimitExceeded, "time span exceeds limits")
          else ()
        val nPeriods = IntInf.toInt spanInf + 1
        val () =
          if nPeriods < arLags + 3 then
            StatsError.fail (StatsError.InsufficientData, "need at least arLags + 3 time periods for Arellano-Bond")
          else if nPeriods > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "time span exceeds limits")
          else ()

        (* Group sorted indices by entity *)
        val entitySlices =
          let
            fun collect (k, start, acc) =
              if k >= n then List.rev ((start, n) :: acc)
              else
                let val curE = Vector.sub (eIds, Array.sub (order, k))
                    val prevE = Vector.sub (eIds, Array.sub (order, k - 1))
                in
                  if curE <> prevE then collect (k + 1, k, (start, k) :: acc)
                  else collect (k + 1, start, acc)
                end
          in Vector.fromList (if n = 0 then [] else collect (1, 0, [])) end
        val nEnt = Vector.length entitySlices
        val pTotal = arLags + kExog

        (* First differenced equation periods tIdx in [arLags + 1 .. nPeriods - 1] *)
        val firstDiffT = arLags + 1
        val nEqPeriods = nPeriods - firstDiffT
        val gmmInstrPerT = Vector.tabulate (nEqPeriods, fn u =>
          let
            val t = firstDiffT + u
            val avail = t - 1 (* lags 2 .. t *)
          in
            case maxInstrLags of
              NONE => avail
            | SOME m => Int.min (avail, m)
          end)
        val maxAvailLag =
          let val raw = nPeriods - 2
          in case maxInstrLags of NONE => raw | SOME m => Int.min (raw, m) end
        val nGmmCols =
          if collapse then maxAvailLag
          else Vector.foldl (op +) 0 gmmInstrPerT
        val gmmColOff =
          let
            val arr = Array.array (nEqPeriods, 0)
            fun go (u, acc) = if u >= nEqPeriods then () else (Array.update (arr, u, acc); go (u + 1, acc + Vector.sub (gmmInstrPerT, u)))
            val () = go (0, 0)
          in Array.vector arr end
        val lTotal = nGmmCols + kExog
        val () =
          if lTotal < pTotal then
            StatsError.fail (StatsError.RankDeficient, "Arellano-Bond requires at least as many instruments as parameters")
          else if lTotal > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "instrument count exceeds maxFeatures; set collapse=true or maxInstrLags")
          else ()

        (* Build per-entity (dy_i, dX_i, Z_i, tIndices_i) *)
        val entityData = Vector.tabulate (nEnt, fn e =>
          let
            val (lo, hi) = Vector.sub (entitySlices, e)
            val obsRowForT = Array.array (nPeriods, ~1)
            fun fillObs k =
              if k >= hi then ()
              else
                let
                  val row = Array.sub (order, k)
                  val tIdx = IntInf.toInt (IntInf.- (Int64.toLarge (Vector.sub (tIds, row)), minTInf))
                in
                  if Array.sub (obsRowForT, tIdx) <> ~1 then
                    StatsError.fail (StatsError.InvalidInput, "duplicate (entity, time) key in panel")
                  else (Array.update (obsRowForT, tIdx, row); fillObs (k + 1))
                end
            val () = fillObs lo
            fun hasObs t = t >= 0 andalso t < nPeriods andalso Array.sub (obsRowForT, t) <> ~1
            fun validDiffT t =
              let
                fun chkL l =
                  if l > arLags + 1 then true
                  else hasObs (t - l) andalso chkL (l + 1)
              in hasObs t andalso chkL 1 end
            val validTs =
              let
                fun go (t, acc) =
                  if t >= nPeriods then Vector.fromList (List.rev acc)
                  else go (t + 1, if validDiffT t then t :: acc else acc)
              in go (firstDiffT, []) end
            val ti = Vector.length validTs
            val dyi = RealVector.tabulate (ti, fn r =>
              let val t = Vector.sub (validTs, r)
              in RealVector.sub (yv, Array.sub (obsRowForT, t)) - RealVector.sub (yv, Array.sub (obsRowForT, t - 1)) end)
            val dXi = RealVector.tabulate (ti * pTotal, fn idx =>
              let
                val r = idx div pTotal
                val j = idx mod pTotal
                val t = Vector.sub (validTs, r)
              in
                if j < arLags then
                  let val lag = j + 1
                  in RealVector.sub (yv, Array.sub (obsRowForT, t - lag)) - RealVector.sub (yv, Array.sub (obsRowForT, t - lag - 1)) end
                else
                  case xeVOpt of
                    NONE => 0.0
                  | SOME xeV =>
                      let val jj = j - arLags
                          val r1 = Array.sub (obsRowForT, t)
                          val r0 = Array.sub (obsRowForT, t - 1)
                      in RealVector.sub (xeV, r1 * kExog + jj) - RealVector.sub (xeV, r0 * kExog + jj) end
              end)
            val ziArr = RealArray.array (ti * lTotal, 0.0)
            val () =
              let
                fun fillR r =
                  if r >= ti then ()
                  else
                    let
                      val t = Vector.sub (validTs, r)
                      val u = t - firstDiffT
                      val nL = Vector.sub (gmmInstrPerT, u)
                      fun fillL idxL =
                        if idxL >= nL then ()
                        else
                          let
                            val s = t - 2 - idxL
                            val col = if collapse then idxL else Vector.sub (gmmColOff, u) + idxL
                          in
                            if hasObs s then
                              RealArray.update (ziArr, r * lTotal + col, RealVector.sub (yv, Array.sub (obsRowForT, s)))
                            else ();
                            fillL (idxL + 1)
                          end
                      val () = fillL 0
                      val () =
                        case xeVOpt of
                          NONE => ()
                        | SOME xeV =>
                            let
                              val r1 = Array.sub (obsRowForT, t)
                              val r0 = Array.sub (obsRowForT, t - 1)
                              fun fillEx jj =
                                if jj >= kExog then ()
                                else (RealArray.update (ziArr, r * lTotal + nGmmCols + jj,
                                        RealVector.sub (xeV, r1 * kExog + jj) - RealVector.sub (xeV, r0 * kExog + jj));
                                      fillEx (jj + 1))
                            in fillEx 0 end
                    in fillR (r + 1) end
              in fillR 0 end
          in {ti = ti, ts = validTs, dy = dyi, dX = dXi, Z = RealArray.vector ziArr} end)

        val nObsTotal = Vector.foldl (fn (ed, acc) => acc + #ti ed) 0 entityData
        val () = if nObsTotal <= pTotal then StatsError.fail (StatsError.InsufficientData, "insufficient differenced panel observations for Arellano-Bond") else ()

        (* Accumulate S_ZX = sum Z_i' dX_i, S_Zy = sum Z_i' dy_i, H_1 = sum Z_i' H_i Z_i *)
        val szxArr = RealArray.array (lTotal * pTotal, 0.0)
        val szyArr = RealArray.array (lTotal, 0.0)
        val h1Arr = RealArray.array (lTotal * lTotal, 0.0)
        val () =
          let
            fun accE e =
              if e >= nEnt then ()
              else
                let
                  val ed = Vector.sub (entityData, e)
                  val ti = #ti ed
                in
                  if ti = 0 then accE (e + 1)
                  else
                    let
                      val zT = T.fromRealVector ([ti, lTotal], #Z ed)
                      val xT = T.fromRealVector ([ti, pTotal], #dX ed)
                      val yT = T.fromRealVector ([ti], #dy ed)
                      val zx = T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = zT, b = xT, beta = 0.0, c = NONE})
                      val zy = T.toRealVector (B.mv (T.transpose2d zT, yT))
                      val ts = #ts ed
                      val hi = T.fromRealVector ([ti, ti], RealVector.tabulate (ti * ti, fn idx =>
                        let val r = idx div ti val c = idx mod ti val dt = Int.abs (Vector.sub (ts, r) - Vector.sub (ts, c))
                        in if dt = 0 then 2.0 else if dt = 1 then ~1.0 else 0.0 end))
                      val zh = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = zT, b = hi, beta = 0.0, c = NONE}
                      val zhz = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = zh, b = zT, beta = 0.0, c = NONE})
                      fun addVec (dst, src, len, i) = if i >= len then () else (RealArray.update (dst, i, RealArray.sub (dst, i) + RealVector.sub (src, i)); addVec (dst, src, len, i + 1))
                    in
                      addVec (szxArr, zx, lTotal * pTotal, 0);
                      addVec (szyArr, zy, lTotal, 0);
                      addVec (h1Arr, zhz, lTotal * lTotal, 0);
                      accE (e + 1)
                    end
                end
          in accE 0 end

        val szx = RealArray.vector szxArr
        val szy = RealArray.vector szyArr
        val szxT = T.fromRealVector ([lTotal, pTotal], szx)
        val szyT = T.fromRealVector ([lTotal], szy)
        val (a1, _) = pinvSym (lTotal, RealArray.vector h1Arr)

        fun solveGmmWithA (aMatV : RealVector.vector) : RealVector.vector * RealVector.vector =
          let
            val aT = T.fromRealVector ([lTotal, lTotal], aMatV)
            val aSzx = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = aT, b = szxT, beta = 0.0, c = NONE}
            val breadInv = symmetrize (pTotal, T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = szxT, b = aSzx, beta = 0.0, c = NONE}))
            val bread = invertSpdOrSym (pTotal, breadInv)
            val rhs = T.toRealVector (B.mv (T.transpose2d aSzx, szyT))
            val delta = solveSymLinear (pTotal, breadInv, rhs)
          in (delta, bread) end

        fun residsForEntity (ed, delta : RealVector.vector) : RealVector.vector =
          let val ti = #ti ed val dX = #dX ed val dy = #dy ed
          in
            RealVector.tabulate (ti, fn r =>
              let fun dot (j, acc) = if j >= pTotal then acc else dot (j + 1, acc + RealVector.sub (dX, r * pTotal + j) * RealVector.sub (delta, j))
              in RealVector.sub (dy, r) - dot (0, 0.0) end)
          end

        fun meatOfResids (residsAll : RealVector.vector vector) : RealVector.vector * RealVector.vector =
          let
            val mArr = RealArray.array (lTotal * lTotal, 0.0)
            val zeArr = RealArray.array (lTotal, 0.0)
            fun loop e =
              if e >= nEnt then ()
              else
                let val ed = Vector.sub (entityData, e) val ti = #ti ed
                in
                  if ti = 0 then loop (e + 1)
                  else
                    let
                      val zT = T.fromRealVector ([ti, lTotal], #Z ed)
                      val eT = T.fromRealVector ([ti], Vector.sub (residsAll, e))
                      val ze = T.toRealVector (B.mv (T.transpose2d zT, eT))
                      val zeT = T.fromRealVector ([lTotal, 1], ze)
                      val outer = T.toRealVector (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = zeT, b = zeT, beta = 0.0, c = NONE})
                      fun addM i = if i >= lTotal * lTotal then () else (RealArray.update (mArr, i, RealArray.sub (mArr, i) + RealVector.sub (outer, i)); addM (i + 1))
                      fun addZ i = if i >= lTotal then () else (RealArray.update (zeArr, i, RealArray.sub (zeArr, i) + RealVector.sub (ze, i)); addZ (i + 1))
                    in addM 0; addZ 0; loop (e + 1) end
                end
          in loop 0; (symmetrize (lTotal, RealArray.vector mArr), RealArray.vector zeArr) end

        val (beta1, bread1) = solveGmmWithA a1
        val res1All = Vector.tabulate (nEnt, fn e => residsForEntity (Vector.sub (entityData, e), beta1))
        val (m1, ze1) = meatOfResids res1All
        val cov1Robust =
          let
            val b1T = T.fromRealVector ([pTotal, pTotal], bread1)
            val a1T = T.fromRealVector ([lTotal, lTotal], a1)
            val m1T = T.fromRealVector ([lTotal, lTotal], m1)
            val cMat = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                               a = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = b1T, b = szxT, beta = 0.0, c = NONE},
                               b = a1T, beta = 0.0, c = NONE}
            val v = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                            a = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = cMat, b = m1T, beta = 0.0, c = NONE},
                            b = cMat, beta = 0.0, c = NONE}
          in symmetrize (pTotal, T.toRealVector v) end

        val (betaFinal, covFinal, resFinal, aFinal, zeFinal, rankA) =
          if not twoStep then
            let val (_, rA) = pinvSym (lTotal, RealArray.vector h1Arr)
            in (beta1, cov1Robust, res1All, a1, ze1, rA) end
          else
            let
              val (a2, rankA2) = pinvSym (lTotal, m1)
              val (beta2, bread2) = solveGmmWithA a2
              val res2All = Vector.tabulate (nEnt, fn e => residsForEntity (Vector.sub (entityData, e), beta2))
              val (_, ze2) = meatOfResids res2All
              (* Windmeijer (2005) finite-sample variance correction *)
              val b2T = T.fromRealVector ([pTotal, pTotal], bread2)
              val a2T = T.fromRealVector ([lTotal, lTotal], a2)
              val c2 = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                               a = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = b2T, b = szxT, beta = 0.0, c = NONE},
                               b = a2T, beta = 0.0, c = NONE}
              val vA2ze2 = T.toRealVector (B.mv (a2T, T.fromRealVector ([lTotal], ze2)))
              val dArr = RealArray.array (pTotal * pTotal, 0.0)
              val () =
                let
                  fun colK k =
                    if k >= pTotal then ()
                    else
                      let
                        val dvArr = RealArray.array (lTotal, 0.0)
                        fun accEnt e =
                          if e >= nEnt then ()
                          else
                            let val ed = Vector.sub (entityData, e) val ti = #ti ed
                            in
                              if ti = 0 then accEnt (e + 1)
                              else
                                let
                                  val z = #Z ed
                                  val dX = #dX ed
                                  val e1 = Vector.sub (res1All, e)
                                  val zT = T.fromRealVector ([ti, lTotal], z)
                                  val e1T = T.fromRealVector ([ti], e1)
                                  val xkVec = RealVector.tabulate (ti, fn r => RealVector.sub (dX, r * pTotal + k))
                                  val ze = T.toRealVector (B.mv (T.transpose2d zT, e1T))
                                  val zx = T.toRealVector (B.mv (T.transpose2d zT, T.fromRealVector ([ti], xkVec)))
                                  fun dot (l, s1, s2) =
                                    if l >= lTotal then (s1, s2)
                                    else let val w = RealVector.sub (vA2ze2, l)
                                         in dot (l + 1, s1 + RealVector.sub (zx, l) * w, s2 + RealVector.sub (ze, l) * w) end
                                  val (sZx, sZe) = dot (0, 0.0, 0.0)
                                  fun upd l =
                                    if l >= lTotal then ()
                                    else
                                      (RealArray.update (dvArr, l, RealArray.sub (dvArr, l) + (RealVector.sub (ze, l) * sZx + RealVector.sub (zx, l) * sZe));
                                       upd (l + 1))
                                in upd 0; accEnt (e + 1) end
                            end
                        val () = accEnt 0
                        val colVec = T.toRealVector (B.mv (c2, T.fromRealVector ([lTotal], RealArray.vector dvArr)))
                        fun writeRow r =
                          if r >= pTotal then ()
                          else (RealArray.update (dArr, r * pTotal + k, RealVector.sub (colVec, r)); writeRow (r + 1))
                      in writeRow 0; colK (k + 1) end
                in colK 0 end
              val dMat = T.fromRealVector ([pTotal, pTotal], RealArray.vector dArr)
              val db = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = dMat, b = b2T, beta = 0.0, c = NONE}
              val c1T = T.fromRealVector ([pTotal, pTotal], cov1Robust)
              val dvd = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                                a = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = dMat, b = c1T, beta = 0.0, c = NONE},
                                b = dMat, beta = 0.0, c = NONE}
              val wc = T.add (T.add (b2T, T.add (db, T.transpose2d db)), dvd)
            in
              (beta2, symmetrize (pTotal, T.toRealVector wc), res2All, a2, ze2, rankA2)
            end

        val rssDiff = Vector.foldl (fn (rv, acc) => acc + RealVector.foldl (fn (e, s) => s + e * e) 0.0 rv) 0.0 resFinal
        val sigmaDiff = Math.sqrt (rssDiff / Real.fromInt (Int.max (1, nObsTotal - pTotal)))

        (* Sargan / Hansen J overidentification test *)
        val (hansenStat, hansenDf, hansenP) =
          let
            val df = Int.max (0, rankA - pTotal)
          in
            if df = 0 then (0.0, 0, 1.0)
            else
              let
                val aZe = T.toRealVector (B.mv (T.fromRealVector ([lTotal, lTotal], aFinal), T.fromRealVector ([lTotal], zeFinal)))
                fun dot (l, acc) = if l >= lTotal then acc else dot (l + 1, acc + RealVector.sub (zeFinal, l) * RealVector.sub (aZe, l))
                val raw = Real.max (0.0, dot (0, 0.0))
                val stat = if twoStep then raw else let val s2Eps = 0.5 * (rssDiff / Real.fromInt nObsTotal) in if s2Eps > 0.0 then raw / s2Eps else 0.0 end
                val pv = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) stat
              in (stat, df, pv) end
          end

        (* Arellano-Bond AR(m) test for m = 1, 2 *)
        fun arTest (mLag : int) : real * real =
          let
            val (_, breadFinal) = solveGmmWithA aFinal
            val cMat = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0,
                               a = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                                           a = T.fromRealVector ([pTotal, pTotal], breadFinal), b = szxT, beta = 0.0, c = NONE},
                               b = T.fromRealVector ([lTotal, lTotal], aFinal), beta = 0.0, c = NONE}
            val numArr = ref 0.0
            val d0Arr = ref 0.0
            val eLagXArr = RealArray.array (pTotal, 0.0)
            val zeLagArr = RealArray.array (lTotal, 0.0)
            fun loop e =
              if e >= nEnt then ()
              else
                let
                  val ed = Vector.sub (entityData, e)
                  val ti = #ti ed
                  val ts = #ts ed
                  val ei = Vector.sub (resFinal, e)
                  val dX = #dX ed
                  val z = #Z ed
                  val eLag = RealVector.tabulate (ti, fn r =>
                    let
                      val targetT = Vector.sub (ts, r) - mLag
                      fun findR k = if k >= ti then 0.0 else if Vector.sub (ts, k) = targetT then RealVector.sub (ei, k) else findR (k + 1)
                    in findR 0 end)
                  val eDot =
                    let fun s (r, acc) = if r >= ti then acc else s (r + 1, acc + RealVector.sub (eLag, r) * RealVector.sub (ei, r))
                    in s (0, 0.0) end
                in
                  numArr := !numArr + eDot;
                  d0Arr := !d0Arr + eDot * eDot;
                  let
                    fun accX r =
                      if r >= ti then ()
                      else
                        let val elr = RealVector.sub (eLag, r)
                            fun jj j = if j >= pTotal then () else (RealArray.update (eLagXArr, j, RealArray.sub (eLagXArr, j) + elr * RealVector.sub (dX, r * pTotal + j)); jj (j + 1))
                        in jj 0; accX (r + 1) end
                    fun accZ r =
                      if r >= ti then ()
                      else
                        let val er = RealVector.sub (ei, r)
                            fun ll l = if l >= lTotal then () else (RealArray.update (zeLagArr, l, RealArray.sub (zeLagArr, l) + RealVector.sub (z, r * lTotal + l) * er * eDot); ll (l + 1))
                        in ll 0; accZ (r + 1) end
                  in accX 0; accZ 0 end;
                  loop (e + 1)
                end
            val () = loop 0
            val eLagX = T.fromRealVector ([pTotal], RealArray.vector eLagXArr)
            val zeLag = T.fromRealVector ([lTotal], RealArray.vector zeLagArr)
            val cZe = B.mv (cMat, zeLag)
            val d1Term =
              let
                val exV = RealArray.vector eLagXArr
                val czV = T.toRealVector cZe
                fun s (j, acc) = if j >= pTotal then acc else s (j + 1, acc + RealVector.sub (exV, j) * RealVector.sub (czV, j))
              in ~2.0 * s (0, 0.0) end
            val vEx = T.toRealVector (B.mv (T.fromRealVector ([pTotal, pTotal], covFinal), eLagX))
            val d2Term =
              let
                val exV = RealArray.vector eLagXArr
                fun s (j, acc) = if j >= pTotal then acc else s (j + 1, acc + RealVector.sub (exV, j) * RealVector.sub (vEx, j))
              in s (0, 0.0) end
            val denom = !d0Arr + d1Term + d2Term
          in
            if denom <= 1.0e~20 then (0.0, 1.0)
            else
              let
                val z = !numArr / Math.sqrt denom
                val pv = 2.0 * Dist.sf stdNormal (Real.abs z)
              in (z, pv) end
          end
        val (ar1Z, ar1P) = arTest 1
        val (ar2Z, ar2P) = arTest 2
        val fNames = Vector.tabulate (pTotal, fn j =>
          if j < arLags then "L" ^ Int.toString (j + 1) ^ ".y"
          else "D.x" ^ Int.toString (j - arLags))
      in
        {
          nObs = nObsTotal,
          nEntities = nEnt,
          nInstruments = lTotal,
          arLags = arLags,
          twoStep = twoStep,
          p = pTotal,
          featureNames = fNames,
          beta = betaFinal,
          cov = covFinal,
          sigma = sigmaDiff,
          hansenStat = hansenStat,
          hansenDf = hansenDf,
          hansenPValue = hansenP,
          ar1Z = ar1Z,
          ar1PValue = ar1P,
          ar2Z = ar2Z,
          ar2PValue = ar2P,
          alpha = alpha
        }
      end)

  fun abCoefTable (fit : ab_fit) =
    buildCoefTable (#featureNames fit, #beta fit, #cov fit, Vector.tabulate (#p fit, fn _ => false), NONE, #alpha fit)
  fun abParams (fit : ab_fit) = T.fromRealVector ([#p fit], #beta fit)
  fun abCovParams (fit : ab_fit) = T.fromRealVector ([#p fit, #p fit], #cov fit)
  fun abSummary (fit : ab_fit) = {
    nObs = #nObs fit, nEntities = #nEntities fit, nInstruments = #nInstruments fit,
    arLags = #arLags fit, twoStep = #twoStep fit, sigma = #sigma fit
  }
  fun abDiagnostics (fit : ab_fit) = {
    hansen = {stat = #hansenStat fit, df = #hansenDf fit, pValue = #hansenPValue fit},
    ar1 = {zStat = #ar1Z fit, pValue = #ar1PValue fit},
    ar2 = {zStat = #ar2Z fit, pValue = #ar2PValue fit}
  }
end
