(* Shared pure Standard ML '97 classical multivariate statistics and regularized
   linear modeling core (docs/plans/math/nag.md, P0.M5).

   Implements: STATS_MULTIVAR *)
structure StatsMultivar :> STATS_MULTIVAR =
struct
  datatype rotation =
      NoRotation
    | Varimax
    | Quartimax
    | Equamax
    | Promax of real
    | Oblimin of real

  type pca_result = {
    mean : Tensor.f64,
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    scores : Tensor.f64
  }

  type factor_result = {
    loadings : Tensor.f64,
    uniquenesses : Tensor.f64,
    rotationMatrix : Tensor.f64,
    factorCorr : Tensor.f64,
    logLik : real,
    chiSqStat : real,
    df : int,
    converged : bool
  }

  type cca_result = {
    correlations : Tensor.f64,
    xWeights : Tensor.f64,
    yWeights : Tensor.f64,
    xScores : Tensor.f64,
    yScores : Tensor.f64,
    wilksLambda : Tensor.f64,
    pValues : Tensor.f64
  }

  type nearest_corr_result = {
    matrix : Tensor.f64,
    frobError : real,
    iterations : int,
    converged : bool
  }

  datatype linkage = Single | Complete | Average | Ward | Centroid | Median

  (* ---- Common Validation, Linear Algebra & Array Helpers ---- *)

  val epsMach : real = 2.220446049250313e~16

  fun clamp (x : real, lo : real, hi : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun checkFiniteReal (name : string, v : real) : unit =
    if Real.isFinite v then ()
    else StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")

  fun checkPosReal (name : string, v : real) : unit =
    (checkFiniteReal (name, v);
     if v <= 0.0 then
       StatsError.fail (StatsError.InvalidConfig, name ^ " must be strictly positive")
     else ())

  fun checkNonNegReal (name : string, v : real) : unit =
    (checkFiniteReal (name, v);
     if v < 0.0 then
       StatsError.fail (StatsError.InvalidConfig, name ^ " must be non-negative")
     else ())

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must be >= 1")
    else ()

  fun checkIterLimit (limOpt : StatsLimits.t option, name : string, maxIter : int) : unit =
    (checkPosInt (name, maxIter);
     case limOpt of
       NONE => ()
     | SOME lim =>
         if maxIter > #maxIter lim then
           StatsError.fail (StatsError.LimitExceeded,
             name ^ " (" ^ Int.toString maxIter ^ ") exceeds StatsLimits.maxIter (" ^
             Int.toString (#maxIter lim) ^ ")")
         else ())

  fun checkByteLimit (lim : StatsLimits.t, name : string, rows : int, cols : int) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt rows, IntInf.fromInt cols), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes lim) then
        StatsError.fail (StatsError.LimitExceeded,
          name ^ ": matrix allocation (" ^ IntInf.toString bytes ^ " bytes) exceeds StatsLimits.maxBytes")
      else ()
    end

  fun checkMatrix2d (limOpt : StatsLimits.t option, name : string, x : Tensor.f64)
      : int * int * Tensor.f64 * RealVector.vector =
    let
      val (n, p) =
        case Tensor.shape x of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 2-D matrix")
      val () =
        if n <= 0 orelse p <= 0 then
          StatsError.fail (StatsError.EmptyData, name ^ ": matrix must be non-empty")
        else ()
      val () =
        case limOpt of
          NONE => ()
        | SOME lim =>
            (if n > #maxSamples lim then
               StatsError.fail (StatsError.LimitExceeded, name ^ ": row count exceeds maxSamples")
             else if p > #maxFeatures lim then
               StatsError.fail (StatsError.LimitExceeded, name ^ ": column count exceeds maxFeatures")
             else checkByteLimit (lim, name, n, p))
      val xCont = Tensor.contiguous x
      val xRv = Tensor.toRealVector xCont
      val () =
        if RealVector.all Real.isFinite xRv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": matrix contains non-finite values")
    in
      (n, p, xCont, xRv)
    end

  fun checkVector1d (name : string, y : Tensor.f64) : int * Tensor.f64 * RealVector.vector =
    let
      val n =
        case Tensor.shape y of
          [m] => m
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 1-D vector")
      val () =
        if n <= 0 then
          StatsError.fail (StatsError.EmptyData, name ^ ": vector must be non-empty")
        else ()
      val yCont = Tensor.contiguous y
      val yRv = Tensor.toRealVector yCont
      val () =
        if RealVector.all Real.isFinite yRv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": vector contains non-finite values")
    in
      (n, yCont, yRv)
    end

  fun checkSquareDistMatrix (lim : StatsLimits.t, name : string, distMat : Tensor.f64)
      : int * RealVector.vector =
    let
      val (n, m) =
        case Tensor.shape distMat of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": distance matrix must be 2-D")
      val () =
        if n <= 0 orelse m <= 0 then
          StatsError.fail (StatsError.EmptyData, name ^ ": distance matrix must be non-empty")
        else if n <> m then
          StatsError.fail (StatsError.ShapeMismatch, name ^ ": distance matrix must be square")
        else if n > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": distance matrix size exceeds maxSamples")
        else checkByteLimit (lim, name, n, n)
      val dCont = Tensor.contiguous distMat
      val dRv = Tensor.toRealVector dCont
      val () =
        if RealVector.all Real.isFinite dRv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": distance matrix contains non-finite values")
      val out = RealArray.array (n * n, 0.0)
      fun iLp i =
        if i >= n then ()
        else
          let
            val diag = RealVector.sub (dRv, i * n + i)
            val () =
              if diag < ~1.0e~6 orelse diag > 1.0e~6 then
                StatsError.fail (StatsError.InvalidInput,
                  name ^ ": distance matrix diagonal must be zero")
              else RealArray.update (out, i * n + i, 0.0)
            fun jLp j =
              if j >= i then ()
              else
                let
                  val a = RealVector.sub (dRv, i * n + j)
                  val b = RealVector.sub (dRv, j * n + i)
                in
                  if a < 0.0 orelse b < 0.0 then
                    StatsError.fail (StatsError.InvalidInput,
                      name ^ ": distance matrix contains negative entries")
                  else if Real.abs (a - b) > 1.0e~6 * (1.0 + Real.max (a, b)) then
                    StatsError.fail (StatsError.InvalidInput,
                      name ^ ": distance matrix must be symmetric")
                  else
                    let val avg = 0.5 * (a + b)
                    in
                      RealArray.update (out, i * n + j, avg);
                      RealArray.update (out, j * n + i, avg);
                      jLp (j + 1)
                    end
                end
          in
            jLp 0;
            iLp (i + 1)
          end
      val () = iLp 0
    in
      (n, RealArray.vector out)
    end

  fun sumSqRv (rv : RealVector.vector) : real =
    let
      val len = RealVector.length rv
      fun lp (i, acc) =
        if i >= len then acc
        else let val v = RealVector.sub (rv, i) in lp (i + 1, acc + v * v) end
    in
      lp (0, 0.0)
    end

  fun maxAbsRv (rv : RealVector.vector) : real =
    let
      val len = RealVector.length rv
      fun lp (i, mx) =
        if i >= len then mx
        else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (rv, i))))
    in
      lp (0, 0.0)
    end

  fun rvDot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val len = RealVector.length a
      fun lp (i, acc) =
        if i >= len then acc
        else lp (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      lp (0, 0.0)
    end

  fun arrDot (a : RealArray.array, b : RealArray.array) : real =
    let
      val len = RealArray.length a
      fun lp (i, acc) =
        if i >= len then acc
        else lp (i + 1, acc + RealArray.sub (a, i) * RealArray.sub (b, i))
    in
      lp (0, 0.0)
    end

  fun arrNorm2 (a : RealArray.array) : real = Math.sqrt (arrDot (a, a))

  fun colMeansRv (xRv : RealVector.vector, n : int, p : int) : RealVector.vector =
    let
      val sums = RealArray.array (p, 0.0)
      fun rowLp i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (sums, j, RealArray.sub (sums, j) + RealVector.sub (xRv, base + j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (i + 1)
          end
      val () = rowLp 0
      val invN = 1.0 / Real.fromInt n
    in
      RealVector.tabulate (p, fn j => RealArray.sub (sums, j) * invN)
    end

  fun centerMatrixRv (xRv : RealVector.vector, meanRv : RealVector.vector, n : int, p : int) : Tensor.f64 =
    let
      val out = RealArray.array (n * p, 0.0)
      fun rowLp i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j, RealVector.sub (xRv, base + j) - RealVector.sub (meanRv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (i + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun symmetrizeArr (arr : RealArray.array, n : int) : Tensor.f64 =
    let
      val out = RealArray.array (n * n, 0.0)
      fun iLp i =
        if i >= n then ()
        else
          let
            val () = RealArray.update (out, i * n + i, RealArray.sub (arr, i * n + i))
            fun jLp j =
              if j >= i then ()
              else
                let val avg = 0.5 * (RealArray.sub (arr, i * n + j) + RealArray.sub (arr, j * n + i))
                in
                  RealArray.update (out, i * n + j, avg);
                  RealArray.update (out, j * n + i, avg);
                  jLp (j + 1)
                end
          in
            jLp 0;
            iLp (i + 1)
          end
      val () = iLp 0
    in
      Tensor.fromRealVector ([n, n], RealArray.vector out)
    end

  fun sliceVecTop (v : Tensor.f64, k : int) : Tensor.f64 =
    let val rv = Tensor.toRealVector (Tensor.contiguous v)
    in Tensor.fromRealVector ([k], RealVector.tabulate (k, fn i => RealVector.sub (rv, i))) end

  fun sliceRowsTop (m : Tensor.f64, k : int) : Tensor.f64 =
    let
      val p = Tensor.dim (m, 1)
      val rv = Tensor.toRealVector (Tensor.contiguous m)
    in
      Tensor.fromRealVector ([k, p], RealVector.tabulate (k * p, fn idx => RealVector.sub (rv, idx)))
    end

  fun sliceColsTop (m : Tensor.f64, k : int) : Tensor.f64 =
    let
      val r = Tensor.dim (m, 0)
      val c = Tensor.dim (m, 1)
      val rv = Tensor.toRealVector (Tensor.contiguous m)
      val out = RealArray.array (r * k, 0.0)
      fun iLp i =
        if i >= r then ()
        else
          let
            val srcBase = i * c
            val dstBase = i * k
            fun jLp j =
              if j >= k then ()
              else (RealArray.update (out, dstBase + j, RealVector.sub (rv, srcBase + j)); jLp (j + 1))
          in jLp 0; iLp (i + 1) end
      val () = iLp 0
    in
      Tensor.fromRealVector ([r, k], RealArray.vector out)
    end

  (* Deterministic sign flip for `u [n, k]` columns and `vh [k, p]` rows:
     largest-magnitude entry in each row of `vh` is non-negative. *)
  fun svdFlipBoth (u : Tensor.f64, vh : Tensor.f64) : Tensor.f64 * Tensor.f64 =
    let
      val n = Tensor.dim (u, 0)
      val k = Tensor.dim (vh, 0)
      val p = Tensor.dim (vh, 1)
      val uRv = Tensor.toRealVector (Tensor.contiguous u)
      val vhRv = Tensor.toRealVector (Tensor.contiguous vh)
      val signs = RealArray.array (k, 1.0)
      fun findSigns c =
        if c >= k then ()
        else
          let
            val base = c * p
            fun bestJ (j, bJ, bAbs) =
              if j >= p then bJ
              else
                let val a = Real.abs (RealVector.sub (vhRv, base + j))
                in if a > bAbs then bestJ (j + 1, j, a) else bestJ (j + 1, bJ, bAbs) end
            val bj = bestJ (0, 0, ~1.0)
            val sgn = if p > 0 andalso RealVector.sub (vhRv, base + bj) < 0.0 then ~1.0 else 1.0
          in
            RealArray.update (signs, c, sgn);
            findSigns (c + 1)
          end
      val () = findSigns 0
      val uOut = RealArray.array (n * k, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * k
                fun cLp c =
                  if c >= k then ()
                  else
                    (RealArray.update (uOut, base + c, RealArray.sub (signs, c) * RealVector.sub (uRv, base + c));
                     cLp (c + 1))
              in cLp 0; iLp (i + 1) end
        in iLp 0 end
      val vhOut = RealArray.array (k * p, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val sgn = RealArray.sub (signs, c)
                val base = c * p
                fun jLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (vhOut, base + j, sgn * RealVector.sub (vhRv, base + j));
                     jLp (j + 1))
              in jLp 0; cLp (c + 1) end
        in cLp 0 end
    in
      (Tensor.fromRealVector ([n, k], RealArray.vector uOut),
       Tensor.fromRealVector ([k, p], RealArray.vector vhOut))
    end

  (* Symmetric eigendecomposition in descending eigenvalue order with deterministic column signs. *)
  fun symEighDesc (a : Tensor.f64) : {values : RealVector.vector, vectors : RealVector.vector} =
    let
      val n = Tensor.dim (a, 0)
      val {values = valsT, vectors = vecsT} = Lapack.eigh {uplo = Lapack.Lower} a
      val valsRv = Tensor.toRealVector (Tensor.contiguous valsT)
      val vecsRv = Tensor.toRealVector (Tensor.contiguous vecsT)
      val valsDesc = RealVector.tabulate (n, fn c => RealVector.sub (valsRv, n - 1 - c))
      val vecsOut = RealArray.array (n * n, 0.0)
      fun colLp c =
        if c >= n then ()
        else
          let
            val srcCol = n - 1 - c
            fun bestRow (i, bI, bAbs) =
              if i >= n then bI
              else
                let val aVal = Real.abs (RealVector.sub (vecsRv, i * n + srcCol))
                in if aVal > bAbs then bestRow (i + 1, i, aVal) else bestRow (i + 1, bI, bAbs) end
            val br = bestRow (0, 0, ~1.0)
            val sgn = if RealVector.sub (vecsRv, br * n + srcCol) < 0.0 then ~1.0 else 1.0
            fun fillI i =
              if i >= n then ()
              else
                (RealArray.update (vecsOut, i * n + c, sgn * RealVector.sub (vecsRv, i * n + srcCol));
                 fillI (i + 1))
          in
            fillI 0;
            colLp (c + 1)
          end
      val () = colLp 0
    in
      {values = valsDesc, vectors = RealArray.vector vecsOut}
    end

  fun gemmNN (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

  fun gemmTN (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

  fun gemmNT (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

  (* ---- 1. Principal Component Analysis (PCA) ---- *)

  fun pca {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool}
      : pca_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.pca", data)
      val maxComp = Int.min (n, p)
      val k =
        case nComponents of
          NONE => maxComp
        | SOME c =>
            if c < 1 orelse c > maxComp then
              StatsError.fail (StatsError.InvalidConfig,
                "StatsMultivar.pca: nComponents (" ^ Int.toString c ^
                ") must be in [1, " ^ Int.toString maxComp ^ "]")
            else c
      val meanRv = colMeansRv (xRv, n, p)
      val xcT = centerMatrixRv (xRv, meanRv, n, p)
      val zMat =
        if not standardize then xcT
        else if n <= 1 then xcT
        else
          let
            val xcRv = Tensor.toRealVector xcT
            val denom = Real.fromInt (n - 1)
            val stds = RealArray.array (p, 0.0)
            fun sumColSq i =
              if i >= n then ()
              else
                let
                  val base = i * p
                  fun jLp j =
                    if j >= p then ()
                    else
                      let val v = RealVector.sub (xcRv, base + j)
                      in RealArray.update (stds, j, RealArray.sub (stds, j) + v * v); jLp (j + 1) end
                in jLp 0; sumColSq (i + 1) end
            val () = sumColSq 0
            val invStds = RealVector.tabulate (p, fn j =>
              let val v = RealArray.sub (stds, j) / denom
              in if v > 0.0 then 1.0 / Math.sqrt v else 0.0 end)
            val zArr = RealArray.array (n * p, 0.0)
            fun scaleRow i =
              if i >= n then ()
              else
                let
                  val base = i * p
                  fun jLp j =
                    if j >= p then ()
                    else
                      (RealArray.update (zArr, base + j,
                         RealVector.sub (xcRv, base + j) * RealVector.sub (invStds, j));
                       jLp (j + 1))
                in jLp 0; scaleRow (i + 1) end
            val () = scaleRow 0
          in
            Tensor.fromRealVector ([n, p], RealArray.vector zArr)
          end
      val zRv = Tensor.toRealVector (Tensor.contiguous zMat)
      val totalSs = sumSqRv zRv
      val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} zMat
      val uK0 = sliceColsTop (u, k)
      val sK = sliceVecTop (s, k)
      val vhK0 = sliceRowsTop (vh, k)
      val (uK, vhK) = svdFlipBoth (uK0, vhK0)
      val uKRv = Tensor.toRealVector (Tensor.contiguous uK)
      val sKRv = Tensor.toRealVector (Tensor.contiguous sK)
      val scoresArr = RealArray.array (n * k, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * k
                fun cLp c =
                  if c >= k then ()
                  else
                    (RealArray.update (scoresArr, base + c,
                       RealVector.sub (uKRv, base + c) * RealVector.sub (sKRv, c));
                     cLp (c + 1))
              in cLp 0; iLp (i + 1) end
        in iLp 0 end
      val denom = if n > 1 then Real.fromInt (n - 1) else 1.0
      val totalVar = if n > 1 then totalSs / denom else 0.0
      val evRv = RealVector.tabulate (k, fn c =>
        if n <= 1 then 0.0
        else let val sv = RealVector.sub (sKRv, c) in (sv * sv) / denom end)
      val evrRv = RealVector.tabulate (k, fn c =>
        if totalVar <= 0.0 then 0.0 else RealVector.sub (evRv, c) / totalVar)
    in
      {
        mean = Tensor.fromRealVector ([p], meanRv),
        components = vhK,
        explainedVariance = Tensor.fromRealVector ([k], evRv),
        explainedVarianceRatio = Tensor.fromRealVector ([k], evrRv),
        singularValues = sK,
        scores = Tensor.fromRealVector ([n, k], RealArray.vector scoresArr)
      }
    end

  (* ---- 2. Factor Loading Rotations (Orthomax + Promax + Direct Oblimin) ---- *)

  fun validateRotation (rot : rotation) : unit =
    case rot of
      Promax kappa =>
        (checkFiniteReal ("Promax kappa", kappa);
         if kappa <= 1.0 then
           StatsError.fail (StatsError.InvalidConfig, "Promax kappa must be > 1.0")
         else ())
    | Oblimin gamma => checkFiniteReal ("Oblimin gamma", gamma)
    | _ => ()

  (* Planar Jacobi exact Orthomax maximization for w = 0 (Quartimax), 1 (Varimax), k/2 (Equamax). *)
  fun orthomaxJacobi (workRv : RealVector.vector, p : int, k : int, w : real, maxIter : int, tol : real)
      : Tensor.f64 * bool =
    let
      val lArr = RealArray.tabulate (p * k, fn idx => RealVector.sub (workRv, idx))
      val tArr = RealArray.tabulate (k * k, fn idx => if idx div k = idx mod k then 1.0 else 0.0)
      val wOverP = w / Real.fromInt p
      fun sweep (iter : int) : bool =
        if iter >= maxIter then false
        else
          let
            val maxSinRef = ref 0.0
            fun pairR r =
              if r >= k - 1 then ()
              else
                let
                  fun pairS s =
                    if s >= k then ()
                    else
                      let
                        fun accum (i, sA, sB, sC, sD) =
                          if i >= p then (sA, sB, sC, sD)
                          else
                            let
                              val x = RealArray.sub (lArr, i * k + r)
                              val y = RealArray.sub (lArr, i * k + s)
                              val u = x * x - y * y
                              val v = 2.0 * x * y
                            in
                              accum (i + 1, sA + u, sB + v, sC + (u * u - v * v), sD + 2.0 * u * v)
                            end
                        val (sA, sB, sC, sD) = accum (0, 0.0, 0.0, 0.0, 0.0)
                        val num = sD - 2.0 * wOverP * sA * sB
                        val den = sC - wOverP * (sA * sA - sB * sB)
                        val mag = Math.sqrt (num * num + den * den)
                      in
                        if mag > 1.0e~15 then
                          let
                            val phi = 0.25 * Math.atan2 (num, den)
                            val c = Math.cos phi
                            val sn = Math.sin phi
                            val absSn = Real.abs sn
                          in
                            if absSn > !maxSinRef then maxSinRef := absSn else ();
                            if absSn > 1.0e~15 then
                              let
                                fun rotL i =
                                  if i >= p then ()
                                  else
                                    let
                                      val ir = i * k + r
                                      val is_ = i * k + s
                                      val xr = RealArray.sub (lArr, ir)
                                      val xs = RealArray.sub (lArr, is_)
                                    in
                                      RealArray.update (lArr, ir, c * xr + sn * xs);
                                      RealArray.update (lArr, is_, ~sn * xr + c * xs);
                                      rotL (i + 1)
                                    end
                                fun rotT i =
                                  if i >= k then ()
                                  else
                                    let
                                      val ir = i * k + r
                                      val is_ = i * k + s
                                      val tr = RealArray.sub (tArr, ir)
                                      val ts = RealArray.sub (tArr, is_)
                                    in
                                      RealArray.update (tArr, ir, c * tr + sn * ts);
                                      RealArray.update (tArr, is_, ~sn * tr + c * ts);
                                      rotT (i + 1)
                                    end
                              in
                                rotL 0;
                                rotT 0
                              end
                            else ()
                          end
                        else ();
                        pairS (s + 1)
                      end
                in
                  pairS (r + 1);
                  pairR (r + 1)
                end
            val () = pairR 0
          in
            if !maxSinRef <= tol then true
            else sweep (iter + 1)
          end
      val conv = sweep 0
    in
      (Tensor.fromRealVector ([k, k], RealArray.vector tArr), conv)
    end

  fun symmetrizeUnitDiag (m : Tensor.f64, k : int) : Tensor.f64 =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous m)
      val out = RealArray.array (k * k, 0.0)
      fun iLp i =
        if i >= k then ()
        else
          let
            val () = RealArray.update (out, i * k + i, 1.0)
            fun jLp j =
              if j >= i then ()
              else
                let
                  val avg = 0.5 * (RealVector.sub (rv, i * k + j) + RealVector.sub (rv, j * k + i))
                  val cl = clamp (avg, ~1.0, 1.0)
                in
                  RealArray.update (out, i * k + j, cl);
                  RealArray.update (out, j * k + i, cl);
                  jLp (j + 1)
                end
          in jLp 0; iLp (i + 1) end
      val () = iLp 0
    in
      Tensor.fromRealVector ([k, k], RealArray.vector out)
    end

  (* Direct Oblimin objective Q(Lambda) and gradient G_Q(Lambda) = dQ/dLambda. *)
  fun obliminObjGrad (lamT : Tensor.f64, p : int, k : int, gamma : real) : real * Tensor.f64 =
    let
      val lamRv = Tensor.toRealVector (Tensor.contiguous lamT)
      val l2 = RealArray.tabulate (p * k, fn idx =>
        let val v = RealVector.sub (lamRv, idx) in v * v end)
      val colMeans = RealArray.array (k, 0.0)
      val () =
        let
          val invP = 1.0 / Real.fromInt p
          fun cLp c =
            if c >= k then ()
            else
              let
                fun sumI (i, acc) =
                  if i >= p then acc else sumI (i + 1, acc + RealArray.sub (l2, i * k + c))
              in
                RealArray.update (colMeans, c, sumI (0, 0.0) * invP);
                cLp (c + 1)
              end
        in cLp 0 end
      val gArr = RealArray.array (p * k, 0.0)
      val qRef = ref 0.0
      val () =
        let
          fun iLp i =
            if i >= p then ()
            else
              let
                val base = i * k
                fun rowSum (c, acc) =
                  if c >= k then acc
                  else
                    let val cl2 = RealArray.sub (l2, base + c) - gamma * RealArray.sub (colMeans, c)
                    in rowSum (c + 1, acc + cl2) end
                val rSum = rowSum (0, 0.0)
                fun cLp c =
                  if c >= k then ()
                  else
                    let
                      val l2ij = RealArray.sub (l2, base + c)
                      val cl2ij = l2ij - gamma * RealArray.sub (colMeans, c)
                      val cl2n = rSum - cl2ij
                    in
                      qRef := !qRef + l2ij * cl2n;
                      RealArray.update (gArr, base + c, RealVector.sub (lamRv, base + c) * cl2n);
                      cLp (c + 1)
                    end
              in cLp 0; iLp (i + 1) end
        in iLp 0 end
    in
      (0.25 * (!qRef), Tensor.fromRealVector ([p, k], RealArray.vector gArr))
    end

  fun colNormalizeMat (mRv : RealVector.vector, k : int) : Tensor.f64 option =
    let
      val out = RealArray.array (k * k, 0.0)
      fun cLp c =
        if c >= k then true
        else
          let
            fun nrmSq (i, acc) =
              if i >= k then acc
              else let val v = RealVector.sub (mRv, i * k + c) in nrmSq (i + 1, acc + v * v) end
            val ns = nrmSq (0, 0.0)
          in
            if not (Real.isFinite ns) orelse ns <= 1.0e~24 then false
            else
              let
                val invN = 1.0 / Math.sqrt ns
                fun fillI i =
                  if i >= k then ()
                  else (RealArray.update (out, i * k + c, RealVector.sub (mRv, i * k + c) * invN); fillI (i + 1))
              in fillI 0; cLp (c + 1) end
          end
    in
      if cLp 0 then SOME (Tensor.fromRealVector ([k, k], RealArray.vector out)) else NONE
    end

  fun tryInvertWellConditioned (tMat : Tensor.f64, k : int) : Tensor.f64 option =
    let
      val invOpt =
        (SOME (Lapack.inv tMat))
        handle TensorError.TensorError _ => NONE
    in
      case invOpt of
        NONE => NONE
      | SOME tInv =>
          let
            val rv = Tensor.toRealVector (Tensor.contiguous tInv)
          in
            if RealVector.all Real.isFinite rv andalso maxAbsRv rv < 1.0e6 then SOME tInv
            else NONE
          end
    end

  (* Jennrich (2002) Gradient Projection Algorithm for Direct Oblimin on the oblique manifold. *)
  fun obliminGpa (workT : Tensor.f64, p : int, k : int, gamma : real,
                  tInit : Tensor.f64, maxIter : int, tol : real)
      : {tGpa : Tensor.f64, tInvT : Tensor.f64, qVal : real, converged : bool} =
    let
      val tInv0 =
        case tryInvertWellConditioned (tInit, k) of
          SOME ti => ti
        | NONE => Tensor.identity TensorDtype.f64 k
      val tStart =
        case tryInvertWellConditioned (tInit, k) of
          SOME _ => tInit
        | NONE => Tensor.identity TensorDtype.f64 k
      val tInvT0 = Tensor.contiguous (Tensor.transpose2d tInv0)
      val lam0 = gemmNN (workT, tInvT0)
      val (q0, gq0) = obliminObjGrad (lam0, p, k, gamma)

      fun loop (iter : int, tCur : Tensor.f64, tInvTCur : Tensor.f64,
                lamCur : Tensor.f64, qCur : real, gqCur : Tensor.f64, alpha : real) =
        let
          (* G = -T^{-T} G_Q^T Lambda *)
          val gqtLam = gemmTN (gqCur, lamCur)
          val gRaw = gemmNN (tInvTCur, gqtLam)
          val gRawRv = Tensor.toRealVector (Tensor.contiguous gRaw)
          val tRv = Tensor.toRealVector (Tensor.contiguous tCur)
          (* Project -gRaw onto oblique tangent space: gp[:, c] = g[:, c] - (t[:, c] . g[:, c]) t[:, c] *)
          val gpArr = RealArray.array (k * k, 0.0)
          val sSqRef = ref 0.0
          val () =
            let
              fun cLp c =
                if c >= k then ()
                else
                  let
                    fun dotI (i, acc) =
                      if i >= k then acc
                      else
                        let
                          val tVal = RealVector.sub (tRv, i * k + c)
                          val gVal = ~(RealVector.sub (gRawRv, i * k + c))
                        in dotI (i + 1, acc + tVal * gVal) end
                    val proj = dotI (0, 0.0)
                    fun setI i =
                      if i >= k then ()
                      else
                        let
                          val idx = i * k + c
                          val gp = ~(RealVector.sub (gRawRv, idx)) - proj * RealVector.sub (tRv, idx)
                        in
                          RealArray.update (gpArr, idx, gp);
                          sSqRef := !sSqRef + gp * gp;
                          setI (i + 1)
                        end
                  in setI 0; cLp (c + 1) end
            in cLp 0 end
          val sNorm = Math.sqrt (!sSqRef)
        in
          if sNorm <= tol then
            {tGpa = tCur, tInvT = tInvTCur, qVal = qCur, converged = true}
          else if iter >= maxIter then
            {tGpa = tCur, tInvT = tInvTCur, qVal = qCur, converged = false}
          else
            let
              val alphaStart = Real.min (16.0, 2.0 * alpha)
              fun backtrack (stepIdx : int, al : real) =
                if stepIdx >= 40 orelse al < 1.0e~12 then NONE
                else
                  let
                    val xCand = RealVector.tabulate (k * k, fn idx =>
                      RealVector.sub (tRv, idx) - al * RealArray.sub (gpArr, idx))
                  in
                    case colNormalizeMat (xCand, k) of
                      NONE => backtrack (stepIdx + 1, 0.5 * al)
                    | SOME tCand =>
                        (case tryInvertWellConditioned (tCand, k) of
                           NONE => backtrack (stepIdx + 1, 0.5 * al)
                         | SOME tInvCand =>
                             let
                               val tInvTCand = Tensor.contiguous (Tensor.transpose2d tInvCand)
                               val lamCand = gemmNN (workT, tInvTCand)
                               val (qCand, gqCand) = obliminObjGrad (lamCand, p, k, gamma)
                             in
                               if Real.isFinite qCand
                                  andalso qCand <= qCur - 0.5 * (!sSqRef) * al then
                                 SOME (tCand, tInvTCand, lamCand, qCand, gqCand, al)
                               else
                                 backtrack (stepIdx + 1, 0.5 * al)
                             end)
                  end
            in
              case backtrack (0, alphaStart) of
                NONE =>
                  {tGpa = tCur, tInvT = tInvTCur, qVal = qCur, converged = sNorm <= 10.0 * tol}
              | SOME (tNext, tInvTNext, lamNext, qNext, gqNext, alUsed) =>
                  loop (iter + 1, tNext, tInvTNext, lamNext, qNext, gqNext, alUsed)
            end
        end
    in
      loop (0, tStart, tInvT0, lam0, q0, gq0, 1.0)
    end

  fun rotateLoadings {
      loadings : Tensor.f64,
      rotation : rotation,
      kaiserNormalize : bool,
      maxIter : int,
      tol : real
    } : {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool} =
    let
      val (p, k, loadCont, loadRv) = checkMatrix2d (NONE, "StatsMultivar.rotateLoadings", loadings)
      val () = checkPosInt ("StatsMultivar.rotateLoadings maxIter", maxIter)
      val () = checkPosReal ("StatsMultivar.rotateLoadings tol", tol)
      val () = validateRotation rotation
      val eyeK = Tensor.identity TensorDtype.f64 k
    in
      if k = 1 then
        {rotated = Tensor.copy loadCont, transform = eyeK, factorCorr = eyeK, converged = true}
      else
        case rotation of
          NoRotation =>
            {rotated = Tensor.copy loadCont, transform = eyeK, factorCorr = eyeK, converged = true}
        | _ =>
            let
              val workRv =
                if not kaiserNormalize then loadRv
                else
                  let
                    val out = RealArray.array (p * k, 0.0)
                    fun rowLp i =
                      if i >= p then ()
                      else
                        let
                          val base = i * k
                          fun nrmSq (c, acc) =
                            if c >= k then acc
                            else let val v = RealVector.sub (loadRv, base + c) in nrmSq (c + 1, acc + v * v) end
                          val h = Math.sqrt (nrmSq (0, 0.0))
                          val invH = if h > 1.0e~12 then 1.0 / h else 0.0
                          fun scaleC c =
                            if c >= k then ()
                            else
                              (RealArray.update (out, base + c, RealVector.sub (loadRv, base + c) * invH);
                               scaleC (c + 1))
                        in scaleC 0; rowLp (i + 1) end
                    val () = rowLp 0
                  in
                    RealArray.vector out
                  end
              val workT = Tensor.fromRealVector ([p, k], workRv)
            in
              case rotation of
                Varimax =>
                  let val (tMat, conv) = orthomaxJacobi (workRv, p, k, 1.0, maxIter, tol)
                  in {rotated = gemmNN (loadCont, tMat), transform = tMat, factorCorr = eyeK, converged = conv} end
              | Quartimax =>
                  let val (tMat, conv) = orthomaxJacobi (workRv, p, k, 0.0, maxIter, tol)
                  in {rotated = gemmNN (loadCont, tMat), transform = tMat, factorCorr = eyeK, converged = conv} end
              | Equamax =>
                  let val (tMat, conv) = orthomaxJacobi (workRv, p, k, 0.5 * Real.fromInt k, maxIter, tol)
                  in {rotated = gemmNN (loadCont, tMat), transform = tMat, factorCorr = eyeK, converged = conv} end
              | Promax kappa =>
                  let
                    val (tVar, varConv) = orthomaxJacobi (workRv, p, k, 1.0, maxIter, tol)
                    val qMat = gemmNN (workT, tVar)
                    val qRv = Tensor.toRealVector (Tensor.contiguous qMat)
                    val pMat = Tensor.fromRealVector ([p, k], RealVector.tabulate (p * k, fn idx =>
                      let
                        val v = RealVector.sub (qRv, idx)
                        val av = Real.abs v
                      in
                        if av <= 0.0 then 0.0 else v * Math.pow (av, kappa - 1.0)
                      end))
                    val uRaw = #solution (Lapack.lstsq {rcond = NONE} (qMat, pMat))
                    val utu = gemmTN (uRaw, uRaw)
                    val utuInv =
                      (Lapack.inv utu)
                      handle TensorError.TensorError _ =>
                        Lapack.pinv {rcond = NONE} utu
                    val utuInvRv = Tensor.toRealVector (Tensor.contiguous utuInv)
                    val colScale = RealVector.tabulate (k, fn j =>
                      let val d = RealVector.sub (utuInvRv, j * k + j)
                      in if d > 1.0e~30 then Math.sqrt d else 1.0 end)
                    val uRawRv = Tensor.toRealVector (Tensor.contiguous uRaw)
                    val uScaled = Tensor.fromRealVector ([k, k], RealVector.tabulate (k * k, fn idx =>
                      RealVector.sub (uRawRv, idx) * RealVector.sub (colScale, idx mod k)))
                    val tMat = gemmNN (tVar, uScaled)
                    val ttt = gemmTN (tMat, tMat)
                    val phiRaw =
                      (Lapack.inv ttt)
                      handle TensorError.TensorError _ =>
                        Lapack.pinv {rcond = NONE} ttt
                    val phi = symmetrizeUnitDiag (phiRaw, k)
                  in
                    {
                      rotated = gemmNN (loadCont, tMat),
                      transform = tMat,
                      factorCorr = phi,
                      converged = varConv
                    }
                  end
              | Oblimin gamma =>
                  let
                    val (tVar, _) = orthomaxJacobi (workRv, p, k, 1.0, maxIter, tol)
                    val resVar = obliminGpa (workT, p, k, gamma, tVar, maxIter, tol)
                    val resEye = obliminGpa (workT, p, k, gamma, eyeK, maxIter, tol)
                    val best = if #qVal resVar <= #qVal resEye then resVar else resEye
                    val tMat = #tInvT best
                    val phi = symmetrizeUnitDiag (gemmTN (#tGpa best, #tGpa best), k)
                  in
                    {
                      rotated = gemmNN (loadCont, tMat),
                      transform = tMat,
                      factorCorr = phi,
                      converged = #converged best
                    }
                  end
              | NoRotation =>
                  {rotated = Tensor.copy loadCont, transform = eyeK, factorCorr = eyeK, converged = true}
            end
    end

  (* ---- 3. Maximum Likelihood Factor Analysis ---- *)

  fun factorAnalysis {
      limits : StatsLimits.t,
      data : Tensor.f64,
      nFactors : int,
      rotation : rotation,
      maxIter : int,
      tol : real
    } : factor_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.factorAnalysis", data)
      val m = nFactors
      val () = checkIterLimit (SOME limits, "StatsMultivar.factorAnalysis maxIter", maxIter)
      val () = checkPosReal ("StatsMultivar.factorAnalysis tol", tol)
      val () = validateRotation rotation
      val df = ((p - m) * (p - m) - (p + m)) div 2
      val () =
        if m < 1 orelse m >= p then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.factorAnalysis: nFactors must satisfy 1 <= nFactors < nFeatures")
        else if df < 0 then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.factorAnalysis: too many factors for " ^ Int.toString p ^
            " variables (df = " ^ Int.toString df ^ " < 0)")
        else if n <= p then
          StatsError.fail (StatsError.RankDeficient,
            "StatsMultivar.factorAnalysis: requires nSamples > nFeatures for full-rank correlation matrix")
        else checkByteLimit (limits, "StatsMultivar.factorAnalysis", p, p)

      (* Build standardized data Z and sample correlation matrix R *)
      val meanRv = colMeansRv (xRv, n, p)
      val xcT = centerMatrixRv (xRv, meanRv, n, p)
      val xcRv = Tensor.toRealVector xcT
      val denom = Real.fromInt (n - 1)
      val colVarArr = RealArray.array (p, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun jLp j =
                  if j >= p then ()
                  else
                    let val v = RealVector.sub (xcRv, base + j)
                    in RealArray.update (colVarArr, j, RealArray.sub (colVarArr, j) + v * v); jLp (j + 1) end
              in jLp 0; iLp (i + 1) end
        in iLp 0 end
      val invStd = RealVector.tabulate (p, fn j =>
        let val v = RealArray.sub (colVarArr, j) / denom
        in
          if v <= 1.0e~24 then
            StatsError.fail (StatsError.RankDeficient,
              "StatsMultivar.factorAnalysis: column " ^ Int.toString j ^ " has zero variance")
          else 1.0 / Math.sqrt v
        end)
      val zArr = RealArray.array (n * p, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun jLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (zArr, base + j,
                       RealVector.sub (xcRv, base + j) * RealVector.sub (invStd, j));
                     jLp (j + 1))
              in jLp 0; iLp (i + 1) end
        in iLp 0 end
      val zT = Tensor.fromRealVector ([n, p], RealArray.vector zArr)
      val rRaw = Blas.gemm {
        transA = Blas.Trans, transB = Blas.NoTrans,
        alpha = 1.0 / denom, a = zT, b = zT, beta = 0.0, c = NONE
      }
      val rMat = symmetrizeUnitDiag (rRaw, p)
      val rRv = Tensor.toRealVector (Tensor.contiguous rMat)

      (* Verify R is strictly positive definite via Cholesky and compute ln|R| and R^{-1} *)
      val cholL =
        (Lapack.cholesky {uplo = Lapack.Lower} rMat)
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.RankDeficient,
            "StatsMultivar.factorAnalysis: sample correlation matrix is not positive definite")
      val cholRv = Tensor.toRealVector (Tensor.contiguous cholL)
      val lnDetR =
        let
          fun lp (i, acc) =
            if i >= p then 2.0 * acc
            else
              let val d = RealVector.sub (cholRv, i * p + i)
              in
                if d <= 1.0e~12 then
                  StatsError.fail (StatsError.RankDeficient,
                    "StatsMultivar.factorAnalysis: sample correlation matrix is numerically singular")
                else lp (i + 1, acc + Math.ln d)
              end
        in lp (0, 0.0) end
      val rInv = Lapack.choleskyInv {uplo = Lapack.Lower} cholL
      val rInvRv = Tensor.toRealVector (Tensor.contiguous rInv)

      val psiLower = 1.0e~4
      val psiUpper = 1.0
      val psiInit = RealVector.tabulate (p, fn i =>
        let
          val dInv = RealVector.sub (rInvRv, i * p + i)
          val smcGuess =
            if Real.isFinite dInv andalso dInv > 0.0 then
              (1.0 - 0.5 * Real.fromInt m / Real.fromInt p) / dInv
            else 0.5
        in
          clamp (smcGuess, psiLower, 0.999)
        end)

      (* Profiled discrepancy F(psi) and exact analytical gradient dF/dpsi *)
      fun evalScaledEigh (psi : RealVector.vector) =
        let
          val invSqrt = RealVector.tabulate (p, fn i =>
            1.0 / Math.sqrt (Real.max (psiLower, RealVector.sub (psi, i))))
          val sArr = RealArray.array (p * p, 0.0)
          fun iLp i =
            if i >= p then ()
            else
              let
                val si = RealVector.sub (invSqrt, i)
                fun jLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (sArr, i * p + j,
                       si * RealVector.sub (rRv, i * p + j) * RealVector.sub (invSqrt, j));
                     jLp (j + 1))
              in jLp 0; iLp (i + 1) end
          val () = iLp 0
          val sMat = symmetrizeArr (sArr, p)
        in
          symEighDesc sMat
        end

      fun evalProfile (psi : RealVector.vector) : real * RealVector.vector =
        let
          val {values = omegas, vectors = vecs} = evalScaledEigh psi
          fun objLp (j, acc) =
            if j >= p then acc
            else
              let val w = Real.max (1.0e~300, RealVector.sub (omegas, j))
              in
                if j < m andalso w >= 1.0 then objLp (j + 1, acc)
                else objLp (j + 1, acc + (w - Math.ln w - 1.0))
              end
          val fVal = Real.max (0.0, objLp (0, 0.0))
          val gradVec = RealVector.tabulate (p, fn i =>
            let
              val pi = Real.max (psiLower, RealVector.sub (psi, i))
              fun comm (j, acc) =
                if j >= m then acc
                else
                  let
                    val ex = Real.max (0.0, RealVector.sub (omegas, j) - 1.0)
                    val vij = RealVector.sub (vecs, i * p + j)
                  in comm (j + 1, acc + ex * vij * vij) end
              val h2 = pi * comm (0, 0.0)
            in
              (pi + h2 - 1.0) / (pi * pi)
            end)
        in
          (fVal, gradVec)
        end

      val cacheRef : (RealVector.vector * real * RealVector.vector) option ref = ref NONE
      fun sameVec (a : RealVector.vector, b : RealVector.vector) : bool =
        let
          fun lp i =
            if i >= p then true
            else if Real.== (RealVector.sub (a, i), RealVector.sub (b, i)) then lp (i + 1)
            else false
        in lp 0 end

      fun evalCached (psi : RealVector.vector) : real * RealVector.vector =
        case !cacheRef of
          SOME (prev, fVal, gVal) =>
            if sameVec (prev, psi) then (fVal, gVal)
            else let val (f, g) = evalProfile psi in cacheRef := SOME (psi, f, g); (f, g) end
        | NONE =>
            let val (f, g) = evalProfile psi in cacheRef := SOME (psi, f, g); (f, g) end

      val lowerBounds = Vector.tabulate (p, fn _ => SOME psiLower)
      val upperBounds = Vector.tabulate (p, fn _ => SOME psiUpper)
      val optRes =
        Optimize.lbfgsB {
          objective = fn psi => #1 (evalCached psi),
          grad = fn psi => #2 (evalCached psi),
          initial = psiInit,
          lower = lowerBounds,
          upper = upperBounds,
          historySize = 10,
          gradTol = tol,
          stepTol = tol * 1.0e~3,
          maxIter = maxIter
        }
        handle MathError.Error {msg, ...} =>
          StatsError.fail (StatsError.ConvergenceFailure,
            "StatsMultivar.factorAnalysis: optimizer failed: " ^ msg)

      val psiOpt = RealVector.tabulate (p, fn i =>
        clamp (RealVector.sub (#params optRes, i), psiLower, psiUpper))
      val {values = optOmegas, vectors = optVecs} = evalScaledEigh psiOpt
      val fMin =
        let
          fun objLp (j, acc) =
            if j >= p then acc
            else
              let val w = Real.max (1.0e~300, RealVector.sub (optOmegas, j))
              in
                if j < m andalso w >= 1.0 then objLp (j + 1, acc)
                else objLp (j + 1, acc + (w - Math.ln w - 1.0))
              end
        in Real.max (0.0, objLp (0, 0.0)) end

      (* Unrotated loadings L0 [p, m]: L0[i, j] = sqrt(psi_i) * V[i, j] * sqrt(max(0, omega_j - 1)) *)
      val l0Arr = RealArray.array (p * m, 0.0)
      val () =
        let
          fun jLp j =
            if j >= m then ()
            else
              let
                val sc = Math.sqrt (Real.max (0.0, RealVector.sub (optOmegas, j) - 1.0))
                fun iLp i =
                  if i >= p then ()
                  else
                    let
                      val v = Math.sqrt (RealVector.sub (psiOpt, i)) * RealVector.sub (optVecs, i * p + j) * sc
                    in
                      RealArray.update (l0Arr, i * m + j, v);
                      iLp (i + 1)
                    end
                val () = iLp 0
                (* Deterministic column sign flip *)
                fun bestI (i, bI, bAbs) =
                  if i >= p then bI
                  else
                    let val a = Real.abs (RealArray.sub (l0Arr, i * m + j))
                    in if a > bAbs then bestI (i + 1, i, a) else bestI (i + 1, bI, bAbs) end
                val bi = bestI (0, 0, ~1.0)
                val () =
                  if RealArray.sub (l0Arr, bi * m + j) < 0.0 then
                    let fun negI i = if i >= p then () else (RealArray.update (l0Arr, i * m + j, ~(RealArray.sub (l0Arr, i * m + j))); negI (i + 1))
                    in negI 0 end
                  else ()
              in
                jLp (j + 1)
              end
        in jLp 0 end
      val l0Mat = Tensor.fromRealVector ([p, m], RealArray.vector l0Arr)
      val rotRes = rotateLoadings {
        loadings = l0Mat,
        rotation = rotation,
        kaiserNormalize = true,
        maxIter = maxIter,
        tol = tol
      }
      val bartlettMult = Real.max (0.0,
        Real.fromInt (n - 1) - Real.fromInt (2 * p + 5) / 6.0 - Real.fromInt (2 * m) / 3.0)
      val chiSqStat = bartlettMult * fMin
      val logLik = ~0.5 * Real.fromInt n *
        (Real.fromInt p * Math.ln (2.0 * Math.pi) + lnDetR + Real.fromInt p + fMin)
    in
      {
        loadings = #rotated rotRes,
        uniquenesses = Tensor.fromRealVector ([p], psiOpt),
        rotationMatrix = #transform rotRes,
        factorCorr = #factorCorr rotRes,
        logLik = logLik,
        chiSqStat = chiSqStat,
        df = df,
        converged = #converged optRes andalso #converged rotRes
      }
    end

  (* ---- 4. Canonical Correlation Analysis (CCA) ---- *)

  fun cca {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} : cca_result =
    let
      val () = StatsLimits.validate limits
      val (nx, px, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.cca x", x)
      val (ny, py, _, yRv) = checkMatrix2d (SOME limits, "StatsMultivar.cca y", y)
      val () =
        if nx <> ny then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.cca: row count mismatch (" ^ Int.toString nx ^ " vs " ^ Int.toString ny ^ ")")
        else if nx < px + py + 2 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.cca: need at least px + py + 2 observations")
        else ()
      val n = nx
      val xm = colMeansRv (xRv, n, px)
      val ym = colMeansRv (yRv, n, py)
      val xc = centerMatrixRv (xRv, xm, n, px)
      val yc = centerMatrixRv (yRv, ym, n, py)

      (* SVD-stabilized orthonormal bases for column spaces of Xc and Yc *)
      val {u = uxFull, s = sxFull, vh = vxhFull} =
        Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xc
      val {u = uyFull, s = syFull, vh = vyhFull} =
        Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} yc
      val sxRv = Tensor.toRealVector (Tensor.contiguous sxFull)
      val syRv = Tensor.toRealVector (Tensor.contiguous syFull)
      fun countRank (sRv : RealVector.vector, maxDim : int) : int =
        let
          val len = RealVector.length sRv
          val sMax = if len > 0 then RealVector.sub (sRv, 0) else 0.0
          val tolR = 1.0e~12 * Real.fromInt maxDim * sMax
          fun lp i = if i >= len then len else if RealVector.sub (sRv, i) > tolR then lp (i + 1) else i
        in
          if sMax <= 0.0 then 0 else lp 0
        end
      val rx = countRank (sxRv, Int.max (n, px))
      val ry = countRank (syRv, Int.max (n, py))
      val () =
        if rx = 0 orelse ry = 0 then
          StatsError.fail (StatsError.RankDeficient, "StatsMultivar.cca: zero-rank input block")
        else ()
      val ux = sliceColsTop (uxFull, rx)
      val uy = sliceColsTop (uyFull, ry)
      val vxh = sliceRowsTop (vxhFull, rx)
      val vyh = sliceRowsTop (vyhFull, ry)

      (* Cross-correlation matrix M = Ux^T @ Uy [rx, ry], SVD M = P diag(r) Qh *)
      val mMat = gemmTN (ux, uy)
      val {u = pMat, s = rMat, vh = qhMat} =
        Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} mMat
      val k = Int.min (rx, ry)
      val rRvRaw = Tensor.toRealVector (Tensor.contiguous rMat)
      val corrsRv = RealVector.tabulate (k, fn c => clamp (RealVector.sub (rRvRaw, c), 0.0, 1.0))

      val pK = sliceColsTop (pMat, k)        (* [rx, k] *)
      val qK = Tensor.contiguous (Tensor.transpose2d (sliceRowsTop (qhMat, k))) (* [ry, k] *)
      val scaleSqrt = Math.sqrt (Real.fromInt (n - 1))

      (* Wx = sqrt(n-1) * Vx * diag(1/sx) * P_k  [px, k] *)
      fun buildWeights (vhT : Tensor.f64, sRv : RealVector.vector, rRank : int, pDim : int,
                        rotK : Tensor.f64) : Tensor.f64 =
        let
          val vhRv = Tensor.toRealVector (Tensor.contiguous vhT) (* [rRank, pDim] *)
          val vScaled = RealArray.array (pDim * rRank, 0.0)
          fun iLp i =
            if i >= pDim then ()
            else
              let
                fun cLp c =
                  if c >= rRank then ()
                  else
                    (RealArray.update (vScaled, i * rRank + c,
                       (scaleSqrt / RealVector.sub (sRv, c)) * RealVector.sub (vhRv, c * pDim + i));
                     cLp (c + 1))
              in cLp 0; iLp (i + 1) end
          val () = iLp 0
          val vsT = Tensor.fromRealVector ([pDim, rRank], RealArray.vector vScaled)
        in
          gemmNN (vsT, rotK)
        end

      val wxRaw = buildWeights (vxh, sxRv, rx, px, pK)
      val wyRaw = buildWeights (vyh, syRv, ry, py, qK)
      val xScoresRaw = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = scaleSqrt,
        a = ux, b = pK, beta = 0.0, c = NONE
      }
      val yScoresRaw = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = scaleSqrt,
        a = uy, b = qK, beta = 0.0, c = NONE
      }

      (* Joint sign flip so largest-magnitude entry in each column of xWeights is positive *)
      val wxRv = Tensor.toRealVector (Tensor.contiguous wxRaw)
      val signs = RealArray.array (k, 1.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                fun bestI (i, bI, bAbs) =
                  if i >= px then bI
                  else
                    let val a = Real.abs (RealVector.sub (wxRv, i * k + c))
                    in if a > bAbs then bestI (i + 1, i, a) else bestI (i + 1, bI, bAbs) end
                val bi = bestI (0, 0, ~1.0)
              in
                if RealVector.sub (wxRv, bi * k + c) < 0.0 then RealArray.update (signs, c, ~1.0) else ();
                cLp (c + 1)
              end
        in cLp 0 end
      fun flipCols (mT : Tensor.f64, rows : int) : Tensor.f64 =
        let
          val rv = Tensor.toRealVector (Tensor.contiguous mT)
          val out = RealArray.array (rows * k, 0.0)
          fun iLp i =
            if i >= rows then ()
            else
              let
                val base = i * k
                fun cLp c =
                  if c >= k then ()
                  else
                    (RealArray.update (out, base + c, RealArray.sub (signs, c) * RealVector.sub (rv, base + c));
                     cLp (c + 1))
              in cLp 0; iLp (i + 1) end
          val () = iLp 0
        in
          Tensor.fromRealVector ([rows, k], RealArray.vector out)
        end
      val xWeights = flipCols (wxRaw, px)
      val yWeights = flipCols (wyRaw, py)
      val xScores = flipCols (xScoresRaw, n)
      val yScores = flipCols (yScoresRaw, n)

      (* Wilks' Lambda and Rao F-approximation (with Bartlett chi-square fallback) *)
      val wilksArr = RealArray.array (k, 1.0)
      val () =
        let
          fun back (i, prod) =
            if i < 0 then ()
            else
              let
                val r = RealVector.sub (corrsRv, i)
                val pNext = prod * Real.max (0.0, 1.0 - r * r)
              in
                RealArray.update (wilksArr, i, pNext);
                back (i - 1, pNext)
              end
        in back (k - 1, 1.0) end
      val wilksRv = RealArray.vector wilksArr
      val pValRv = RealVector.tabulate (k, fn i =>
        let
          val lam = RealVector.sub (wilksRv, i)
          val pi = Real.fromInt (px - i)
          val qi = Real.fromInt (py - i)
          val df1 = pi * qi
          val w = Real.fromInt (n - 1) - 0.5 * Real.fromInt (px + py + 1)
        in
          if lam <= 1.0e~300 then 0.0
          else if lam >= 1.0 then 1.0
          else
            let
              val pqSumSq = pi * pi + qi * qi
              val sVal =
                if pqSumSq > 5.0 then
                  let val num = pi * pi * qi * qi - 4.0
                  in if num > 0.0 then Math.sqrt (num / (pqSumSq - 5.0)) else 1.0 end
                else 1.0
              val df2 = w * sVal - 0.5 * df1 + 1.0
            in
              if df2 > 0.0 then
                let
                  val t = Math.pow (lam, 1.0 / sVal)
                in
                  if t <= 1.0e~300 then 0.0
                  else
                    let val fStat = ((1.0 - t) / t) * (df2 / df1)
                    in clamp (Dist.sf (Dist.FisherF {df1 = df1, df2 = df2}) fStat, 0.0, 1.0) end
                end
              else if w > 0.0 then
                let val chiSq = ~w * Math.ln lam
                in clamp (Dist.sf (Dist.ChiSquare {df = df1}) chiSq, 0.0, 1.0) end
              else 1.0
            end
        end)
    in
      {
        correlations = Tensor.fromRealVector ([k], corrsRv),
        xWeights = xWeights,
        yWeights = yWeights,
        xScores = xScores,
        yScores = yScores,
        wilksLambda = Tensor.fromRealVector ([k], wilksRv),
        pValues = Tensor.fromRealVector ([k], pValRv)
      }
    end

  (* ---- 5. Classical Metric Multidimensional Scaling (Torgerson-Gower) ---- *)

  fun mdsClassical {limits : StatsLimits.t, distMatrix : Tensor.f64, nComponents : int}
      : {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real} =
    let
      val () = StatsLimits.validate limits
      val (n, dRv) = checkSquareDistMatrix (limits, "StatsMultivar.mdsClassical", distMatrix)
      val k = nComponents
      val () =
        if k < 1 orelse k > n then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.mdsClassical: nComponents (" ^ Int.toString k ^
            ") must be in [1, " ^ Int.toString n ^ "]")
        else if k > #maxFeatures limits then
          StatsError.fail (StatsError.LimitExceeded,
            "StatsMultivar.mdsClassical: nComponents exceeds maxFeatures")
        else ()
      val d2 = RealVector.tabulate (n * n, fn idx =>
        let val v = RealVector.sub (dRv, idx) in v * v end)
      val colMeans = colMeansRv (d2, n, n)
      val invN = 1.0 / Real.fromInt n
      val grandMean =
        let fun lp (j, acc) = if j >= n then acc * invN else lp (j + 1, acc + RealVector.sub (colMeans, j))
        in lp (0, 0.0) end
      val bArr = RealArray.array (n * n, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * n
                val rm = RealVector.sub (colMeans, i)
                fun jLp j =
                  if j >= n then ()
                  else
                    (RealArray.update (bArr, base + j,
                       ~0.5 * (RealVector.sub (d2, base + j) - rm - RealVector.sub (colMeans, j) + grandMean));
                     jLp (j + 1))
              in jLp 0; iLp (i + 1) end
        in iLp 0 end
      val bSym = symmetrizeArr (bArr, n)
      val {values = evDesc, vectors = vecsDesc} = symEighDesc bSym
      val coordsArr = RealArray.array (n * k, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val sc = Math.sqrt (Real.max (0.0, RealVector.sub (evDesc, c)))
                fun iLp i =
                  if i >= n then ()
                  else
                    (RealArray.update (coordsArr, i * k + c, RealVector.sub (vecsDesc, i * n + c) * sc);
                     iLp (i + 1))
              in iLp 0; cLp (c + 1) end
        in cLp 0 end
      val sumPosK =
        let fun lp (c, acc) = if c >= k then acc else lp (c + 1, acc + Real.max (0.0, RealVector.sub (evDesc, c)))
        in lp (0, 0.0) end
      val sumAbsAll =
        let fun lp (c, acc) = if c >= n then acc else lp (c + 1, acc + Real.abs (RealVector.sub (evDesc, c)))
        in lp (0, 0.0) end
      val gof = if sumAbsAll <= 1.0e~300 then 1.0 else clamp (sumPosK / sumAbsAll, 0.0, 1.0)
    in
      {
        coords = Tensor.fromRealVector ([n, k], RealArray.vector coordsArr),
        eigenvalues = Tensor.fromRealVector ([n], evDesc),
        goodnessOfFit = gof
      }
    end

  (* ---- 6. Orthogonal & Similarity Procrustes Analysis ---- *)

  fun procrustes {target : Tensor.f64, source : Tensor.f64, allowScaling : bool, allowReflection : bool}
      : {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real} =
    let
      val (nt, pt, _, yRv) = checkMatrix2d (NONE, "StatsMultivar.procrustes target", target)
      val (ns, ps, xCont, xRv) = checkMatrix2d (NONE, "StatsMultivar.procrustes source", source)
      val () =
        if nt <> ns orelse pt <> ps then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.procrustes: target and source shapes must match")
        else ()
      val n = nt
      val p = pt
      val muY = colMeansRv (yRv, n, p)
      val muX = colMeansRv (xRv, n, p)
      val yc = centerMatrixRv (yRv, muY, n, p)
      val xc = centerMatrixRv (xRv, muX, n, p)
      val mMat = gemmTN (xc, yc) (* [p, p] *)
      val {u, s, vh} = Lapack.svd {mode = Lapack.SvdFull, algo = Lapack.SvdBidiagQr} mMat
      val sRv = Tensor.toRealVector (Tensor.contiguous s)
      val rRaw = gemmNN (u, vh)
      val (rMat, lastSign) =
        if allowReflection then (rRaw, 1.0)
        else
          let val d = Tensor.item (Lapack.det rRaw)
          in
            if d >= 0.0 then (rRaw, 1.0)
            else
              let
                val uRv = Tensor.toRealVector (Tensor.contiguous u)
                val uAdj = RealArray.tabulate (p * p, fn idx =>
                  let val col = idx mod p
                  in if col = p - 1 then ~(RealVector.sub (uRv, idx)) else RealVector.sub (uRv, idx) end)
                val uAdjT = Tensor.fromRealVector ([p, p], RealArray.vector uAdj)
              in
                (gemmNN (uAdjT, vh), ~1.0)
              end
          end
      val trRM =
        let
          fun lp (j, acc) =
            if j >= p then acc
            else
              let val sj = RealVector.sub (sRv, j)
              in lp (j + 1, acc + (if j = p - 1 then lastSign * sj else sj)) end
        in lp (0, 0.0) end
      val scale =
        if not allowScaling then 1.0
        else
          let val ssX = sumSqRv (Tensor.toRealVector xc)
          in if ssX <= 1.0e~300 then 1.0 else Real.max (0.0, trRM / ssX) end
      val muXRow = Tensor.fromRealVector ([1, p], muX)
      val muXRotRv = Tensor.toRealVector (Tensor.contiguous (gemmNN (muXRow, rMat)))
      val transRv = RealVector.tabulate (p, fn j =>
        RealVector.sub (muY, j) - scale * RealVector.sub (muXRotRv, j))
      val xRot = gemmNN (xCont, rMat)
      val xRotRv = Tensor.toRealVector (Tensor.contiguous xRot)
      val alignedArr = RealArray.array (n * p, 0.0)
      val resSqRef = ref 0.0
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun jLp j =
                  if j >= p then ()
                  else
                    let
                      val aVal = scale * RealVector.sub (xRotRv, base + j) + RealVector.sub (transRv, j)
                      val diff = RealVector.sub (yRv, base + j) - aVal
                    in
                      RealArray.update (alignedArr, base + j, aVal);
                      resSqRef := !resSqRef + diff * diff;
                      jLp (j + 1)
                    end
              in jLp 0; iLp (i + 1) end
        in iLp 0 end
    in
      {
        aligned = Tensor.fromRealVector ([n, p], RealArray.vector alignedArr),
        rotation = rMat,
        scale = scale,
        translation = Tensor.fromRealVector ([p], transRv),
        residualNorm = Math.sqrt (!resSqRef)
      }
    end

  (* ---- 7. Nearest Correlation Matrix (Qi-Sun 2006 Semismooth Newton + Higham Fallback) ---- *)

  datatype weight_mode =
      WUnweighted
    | WDiag of RealVector.vector
    | WHadamard of RealVector.vector

  (* Project symmetric [n, n] matrix onto PSD cone and return {psd, vals, vecs}. *)
  fun psdProject (a : Tensor.f64, n : int) : Tensor.f64 * RealVector.vector * RealVector.vector =
    let
      val {values = valsT, vectors = vecsT} = Lapack.eigh {uplo = Lapack.Lower} a
      val valsRv = Tensor.toRealVector (Tensor.contiguous valsT)
      val vecsRv = Tensor.toRealVector (Tensor.contiguous vecsT)
      (* Form P_pos = V_+ * diag(sqrt(lam_+)), then PSD = P_pos @ P_pos^T via BLAS *)
      fun countPos (i, cnt) =
        if i >= n then cnt
        else countPos (i + 1, if RealVector.sub (valsRv, i) > 0.0 then cnt + 1 else cnt)
      val r = countPos (0, 0)
    in
      if r = 0 then
        (Tensor.zeros TensorDtype.f64 [n, n], valsRv, vecsRv)
      else if r = n then
        (a, valsRv, vecsRv)
      else
        let
          val posIdx = Array.array (r, 0)
          fun collect (i, k) =
            if i >= n then ()
            else if RealVector.sub (valsRv, i) > 0.0 then
              (Array.update (posIdx, k, i); collect (i + 1, k + 1))
            else collect (i + 1, k)
          val () = collect (0, 0)
          val pScaled = RealArray.array (n * r, 0.0)
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * r
                fun kLp k =
                  if k >= r then ()
                  else
                    let
                      val col = Array.sub (posIdx, k)
                      val sc = Math.sqrt (RealVector.sub (valsRv, col))
                    in
                      RealArray.update (pScaled, base + k, RealVector.sub (vecsRv, i * n + col) * sc);
                      kLp (k + 1)
                    end
              in kLp 0; iLp (i + 1) end
          val () = iLp 0
          val psT = Tensor.fromRealVector ([n, r], RealArray.vector pScaled)
          val raw = gemmNT (psT, psT)
          val rawRv = Tensor.toRealVector (Tensor.contiguous raw)
          val symArr = RealArray.tabulate (n * n, fn idx => RealVector.sub (rawRv, idx))
        in
          (symmetrizeArr (symArr, n), valsRv, vecsRv)
        end
    end

  (* Higham (2002) Dykstra alternating-projections safeguarded solver for diag(Y) = targetDiag, Y >= 0. *)
  fun highamDykstra (aRv : RealVector.vector, targetDiag : RealVector.vector, n : int,
                     tol : real, maxIter : int) : Tensor.f64 * real * int * bool =
    let
      val yArr = RealArray.tabulate (n * n, fn idx => RealVector.sub (aRv, idx))
      val dsArr = RealArray.array (n * n, 0.0)
      fun loop (iter : int, lastX : Tensor.f64, lastDiagErr : real) =
        if iter >= maxIter then (lastX, lastDiagErr, iter, lastDiagErr <= tol)
        else
          let
            val rArr = RealArray.tabulate (n * n, fn idx => RealArray.sub (yArr, idx) - RealArray.sub (dsArr, idx))
            val rMat = symmetrizeArr (rArr, n)
            val (xMat, _, _) = psdProject (rMat, n)
            val xRv = Tensor.toRealVector (Tensor.contiguous xMat)
            val () =
              let
                fun idxLp idx =
                  if idx >= n * n then ()
                  else
                    (RealArray.update (dsArr, idx, RealVector.sub (xRv, idx) - RealArray.sub (rArr, idx));
                     RealArray.update (yArr, idx, RealVector.sub (xRv, idx));
                     idxLp (idx + 1))
              in idxLp 0 end
            val diagErrSqRef = ref 0.0
            val () =
              let
                fun iLp i =
                  if i >= n then ()
                  else
                    let
                      val diff = RealVector.sub (xRv, i * n + i) - RealVector.sub (targetDiag, i)
                    in
                      diagErrSqRef := !diagErrSqRef + diff * diff;
                      RealArray.update (yArr, i * n + i, RealVector.sub (targetDiag, i));
                      iLp (i + 1)
                    end
              in iLp 0 end
            val diagErr = Math.sqrt (!diagErrSqRef)
          in
            if diagErr <= tol then (xMat, diagErr, iter + 1, true)
            else loop (iter + 1, xMat, diagErr)
          end
    in
      loop (0, Tensor.fromRealVector ([n, n], aRv), Real.posInf)
    end

  (* Qi & Sun (2006) quadratically convergent semismooth Newton with Borsdorf-Higham (2010)
     diagonal-preconditioned CG for:
       min_{Y >= 0, diag(Y) = b} 0.5 ||Y - A||_F^2. *)
  fun qiSunSolve (aRv : RealVector.vector, targetDiag : RealVector.vector, n : int,
                  tol : real, maxIter : int) : Tensor.f64 * int * bool =
    let
      (* Initial dual y_0 = b - diag(A) *)
      val yInit = RealVector.tabulate (n, fn i =>
        RealVector.sub (targetDiag, i) - RealVector.sub (aRv, i * n + i))

      fun evalDual (y : RealVector.vector) =
        let
          val mArr = RealArray.tabulate (n * n, fn idx => RealVector.sub (aRv, idx))
          fun addDiag i =
            if i >= n then ()
            else (RealArray.update (mArr, i * n + i, RealArray.sub (mArr, i * n + i) + RealVector.sub (y, i));
                  addDiag (i + 1))
          val () = addDiag 0
          val mMat = symmetrizeArr (mArr, n)
          val {values = valsT, vectors = vecsT} = Lapack.eigh {uplo = Lapack.Lower} mMat
          val valsRv = Tensor.toRealVector (Tensor.contiguous valsT)
          val vecsRv = Tensor.toRealVector (Tensor.contiguous vecsT)
          (* Partition alpha = {i : lam_i > 0} and alphaBar = {i : lam_i <= 0} *)
          fun countPos (i, c) =
            if i >= n then c
            else countPos (i + 1, if RealVector.sub (valsRv, i) > 0.0 then c + 1 else c)
          val r = countPos (0, 0)
          val s = n - r
          val posSumSq =
            let
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let val lam = RealVector.sub (valsRv, i)
                  in lp (i + 1, if lam > 0.0 then acc + lam * lam else acc) end
            in lp (0, 0.0) end
          val theta = 0.5 * posSumSq - rvDot (targetDiag, y)
          (* diag((A + diag(y))_+)_k = sum_{j in alpha} lam_j * P_{k,j}^2 *)
          val gradVec = RealVector.tabulate (n, fn k =>
            let
              fun lp (j, acc) =
                if j >= n then acc
                else
                  let val lam = RealVector.sub (valsRv, j)
                  in
                    if lam > 0.0 then
                      let val pkj = RealVector.sub (vecsRv, k * n + j)
                      in lp (j + 1, acc + lam * pkj * pkj) end
                    else lp (j + 1, acc)
                  end
            in lp (0, 0.0) - RealVector.sub (targetDiag, k) end)
          val normG = Math.sqrt (sumSqRv gradVec)
        in
          {theta = theta, grad = gradVec, normG = normG, vals = valsRv, vecs = vecsRv, r = r, s = s}
        end

      fun buildPrimal (valsRv : RealVector.vector, vecsRv : RealVector.vector, r : int) : Tensor.f64 =
        if r = 0 then Tensor.zeros TensorDtype.f64 [n, n]
        else
          let
            val posIdx = Array.array (r, 0)
            fun collect (i, k) =
              if i >= n then ()
              else if RealVector.sub (valsRv, i) > 0.0 then
                (Array.update (posIdx, k, i); collect (i + 1, k + 1))
              else collect (i + 1, k)
            val () = collect (0, 0)
            val pScaled = RealArray.array (n * r, 0.0)
            fun iLp i =
              if i >= n then ()
              else
                let
                  val base = i * r
                  fun kLp k =
                    if k >= r then ()
                    else
                      let
                        val col = Array.sub (posIdx, k)
                        val sc = Math.sqrt (RealVector.sub (valsRv, col))
                      in
                        RealArray.update (pScaled, base + k, RealVector.sub (vecsRv, i * n + col) * sc);
                        kLp (k + 1)
                      end
                in kLp 0; iLp (i + 1) end
            val () = iLp 0
            val psT = Tensor.fromRealVector ([n, r], RealArray.vector pScaled)
            val raw = gemmNT (psT, psT)
            val rawRv = Tensor.toRealVector (Tensor.contiguous raw)
            val symArr = RealArray.tabulate (n * n, fn idx => RealVector.sub (rawRv, idx))
          in
            symmetrizeArr (symArr, n)
          end

      (* Solve (V + eta I) d = -g via Borsdorf-Higham diagonal-preconditioned CG *)
      fun solveNewtonStep (valsRv : RealVector.vector, vecsRv : RealVector.vector,
                           r : int, s : int, gVec : RealVector.vector, normG : real) : RealVector.vector =
        if r = n then
          (* V = I, exact step is d = -g *)
          RealVector.map ~ gVec
        else if r = 0 then
          (* V = 0, steepest descent step *)
          RealVector.map ~ gVec
        else
          let
            val posCols = Array.array (r, 0)
            val negCols = Array.array (s, 0)
            fun part (i, ri, si) =
              if i >= n then ()
              else if RealVector.sub (valsRv, i) > 0.0 then
                (Array.update (posCols, ri, i); part (i + 1, ri + 1, si))
              else
                (Array.update (negCols, si, i); part (i + 1, ri, si + 1))
            val () = part (0, 0, 0)

            (* Extract P_alpha [n, r] and P_alphaBar [n, s] *)
            val pAlphaArr = RealArray.array (n * r, 0.0)
            val pBarArr = RealArray.array (n * s, 0.0)
            val pAlphaSqArr = RealArray.array (n * r, 0.0)
            val pBarSqArr = RealArray.array (n * s, 0.0)
            val () =
              let
                fun iLp i =
                  if i >= n then ()
                  else
                    let
                      fun kLp k =
                        if k >= r then ()
                        else
                          let val v = RealVector.sub (vecsRv, i * n + Array.sub (posCols, k))
                          in
                            RealArray.update (pAlphaArr, i * r + k, v);
                            RealArray.update (pAlphaSqArr, i * r + k, v * v);
                            kLp (k + 1)
                          end
                      fun jLp j =
                        if j >= s then ()
                        else
                          let val v = RealVector.sub (vecsRv, i * n + Array.sub (negCols, j))
                          in
                            RealArray.update (pBarArr, i * s + j, v);
                            RealArray.update (pBarSqArr, i * s + j, v * v);
                            jLp (j + 1)
                          end
                    in kLp 0; jLp 0; iLp (i + 1) end
              in iLp 0 end
            val pAlphaT = Tensor.fromRealVector ([n, r], RealArray.vector pAlphaArr)
            val pBarT = Tensor.fromRealVector ([n, s], RealArray.vector pBarArr)
            val pBarRv = RealArray.vector pBarArr

            (* Omega [r, s]: Omega_{a,b} = lam_a / (lam_a - lam_b) *)
            val omegaArr = RealArray.array (r * s, 0.0)
            val () =
              let
                fun aLp a =
                  if a >= r then ()
                  else
                    let
                      val la = RealVector.sub (valsRv, Array.sub (posCols, a))
                      fun bLp b =
                        if b >= s then ()
                        else
                          let val lb = RealVector.sub (valsRv, Array.sub (negCols, b))
                          in
                            RealArray.update (omegaArr, a * s + b, la / (la - lb));
                            bLp (b + 1)
                          end
                    in bLp 0; aLp (a + 1) end
              in aLp 0 end
            val omegaRv = RealArray.vector omegaArr
            val omegaT = Tensor.fromRealVector ([r, s], omegaRv)

            (* T = P_alpha @ P_alpha^T [n, n], T2 = T o T for (alpha, alpha) block *)
            val tMat = gemmNT (pAlphaT, pAlphaT)
            val tRv = Tensor.toRealVector (Tensor.contiguous tMat)
            val t2Rv = RealVector.tabulate (n * n, fn idx =>
              let val v = RealVector.sub (tRv, idx) in v * v end)

            (* Borsdorf-Higham exact diagonal of V: V_kk = T_kk^2 + 2 * (P_alpha^2 Omega (P_bar^2)^T)_kk *)
            val pAlphaSqT = Tensor.fromRealVector ([n, r], RealArray.vector pAlphaSqArr)
            val zDiagMat = gemmNN (pAlphaSqT, omegaT) (* [n, s] *)
            val zDiagRv = Tensor.toRealVector (Tensor.contiguous zDiagMat)
            val eta = Real.max (1.0e~14, 1.0e~4 * Real.min (1.0, normG))
            val invPrecond = RealVector.tabulate (n, fn k =>
              let
                val tkk2 = RealVector.sub (t2Rv, k * n + k)
                fun sumJ (j, acc) =
                  if j >= s then acc
                  else sumJ (j + 1, acc + RealVector.sub (zDiagRv, k * s + j) * RealArray.sub (pBarSqArr, k * s + j))
                val vkk = tkk2 + 2.0 * sumJ (0, 0.0) + eta
              in
                1.0 / Real.max (1.0e~8, vkk)
              end)

            (* Exact O(n * r * s) operator: out = (V + eta I) h *)
            fun applyV (hArr : RealArray.array) : RealArray.array =
              let
                val out = RealArray.array (n, 0.0)
                (* (T o T) h + eta * h *)
                val () =
                  let
                    fun iLp i =
                      if i >= n then ()
                      else
                        let
                          val base = i * n
                          fun jLp (j, acc) =
                            if j >= n then acc
                            else jLp (j + 1, acc + RealVector.sub (t2Rv, base + j) * RealArray.sub (hArr, j))
                        in
                          RealArray.update (out, i, jLp (0, 0.0) + eta * RealArray.sub (hArr, i));
                          iLp (i + 1)
                        end
                  in iLp 0 end
                (* H h = 2 * diag(P_alpha (Omega o (P_alpha^T diag(h) P_bar)) P_bar^T) *)
                val hpBar = RealArray.array (n * s, 0.0)
                val () =
                  let
                    fun iLp i =
                      if i >= n then ()
                      else
                        let
                          val hi = RealArray.sub (hArr, i)
                          val base = i * s
                          fun jLp j =
                            if j >= s then ()
                            else (RealArray.update (hpBar, base + j, hi * RealVector.sub (pBarRv, base + j));
                                  jLp (j + 1))
                        in jLp 0; iLp (i + 1) end
                  in iLp 0 end
                val hpBarT = Tensor.fromRealVector ([n, s], RealArray.vector hpBar)
                val uMat = gemmTN (pAlphaT, hpBarT) (* [r, s] *)
                val uRv = Tensor.toRealVector (Tensor.contiguous uMat)
                val uScaled = Tensor.fromRealVector ([r, s], RealVector.tabulate (r * s, fn idx =>
                  RealVector.sub (omegaRv, idx) * RealVector.sub (uRv, idx)))
                val wMat = gemmNN (pAlphaT, uScaled) (* [n, s] *)
                val wRv = Tensor.toRealVector (Tensor.contiguous wMat)
                val () =
                  let
                    fun iLp i =
                      if i >= n then ()
                      else
                        let
                          val base = i * s
                          fun jLp (j, acc) =
                            if j >= s then acc
                            else jLp (j + 1, acc + RealVector.sub (wRv, base + j) * RealVector.sub (pBarRv, base + j))
                        in
                          RealArray.update (out, i, RealArray.sub (out, i) + 2.0 * jLp (0, 0.0));
                          iLp (i + 1)
                        end
                  in iLp 0 end
              in
                out
              end

            (* Preconditioned Conjugate Gradients solving (V + eta I) d = -g *)
            val dArr = RealArray.array (n, 0.0)
            val rArr = RealArray.tabulate (n, fn i => ~(RealVector.sub (gVec, i)))
            val zArr = RealArray.tabulate (n, fn i => RealVector.sub (invPrecond, i) * RealArray.sub (rArr, i))
            val pArr = RealArray.tabulate (n, fn i => RealArray.sub (zArr, i))
            val rz0 = arrDot (rArr, zArr)
            val cgTol = Real.max (1.0e~14, Real.min (0.1, normG) * normG)
            val maxCg = Int.min (n + 10, 200)
            fun cgLoop (it : int, rz : real) =
              if it >= maxCg orelse arrNorm2 rArr <= cgTol orelse rz <= 1.0e~30 then ()
              else
                let
                  val ap = applyV pArr
                  val pAp = arrDot (pArr, ap)
                in
                  if not (Real.isFinite pAp) orelse pAp <= 1.0e~30 then ()
                  else
                    let
                      val alpha = rz / pAp
                      fun upd i =
                        if i >= n then ()
                        else
                          let val rNew = RealArray.sub (rArr, i) - alpha * RealArray.sub (ap, i)
                          in
                            RealArray.update (dArr, i, RealArray.sub (dArr, i) + alpha * RealArray.sub (pArr, i));
                            RealArray.update (rArr, i, rNew);
                            RealArray.update (zArr, i, RealVector.sub (invPrecond, i) * rNew);
                            upd (i + 1)
                          end
                      val () = upd 0
                      val rzNew = arrDot (rArr, zArr)
                      val beta = rzNew / rz
                      fun updP i =
                        if i >= n then ()
                        else
                          (RealArray.update (pArr, i, RealArray.sub (zArr, i) + beta * RealArray.sub (pArr, i));
                           updP (i + 1))
                    in
                      updP 0;
                      cgLoop (it + 1, rzNew)
                    end
                end
            val () = cgLoop (0, rz0)
          in
            RealArray.vector dArr
          end

      val state0 = evalDual yInit
      fun newtonLoop (iter : int, yCur : RealVector.vector, st) =
        if #normG st <= tol then
          (buildPrimal (#vals st, #vecs st, #r st), iter, true)
        else if iter >= maxIter then
          (* Higham Dykstra safeguarded fallback *)
          let
            val newtonMat = buildPrimal (#vals st, #vecs st, #r st)
            val (hMat, hErr, _, hConv) = highamDykstra (aRv, targetDiag, n, tol, Int.max (50, maxIter))
          in
            if hErr < #normG st then (hMat, iter, hConv)
            else (newtonMat, iter, false)
          end
        else
          let
            val dRaw = solveNewtonStep (#vals st, #vecs st, #r st, #s st, #grad st, #normG st)
            val gdRaw = rvDot (#grad st, dRaw)
            val dNorm = Math.sqrt (sumSqRv dRaw)
            val (dVec, gd) =
              if Real.isFinite gdRaw andalso gdRaw < ~1.0e~12 * (#normG st) * dNorm then (dRaw, gdRaw)
              else (RealVector.map ~ (#grad st), ~((#normG st) * (#normG st)))
            (* Armijo backtracking line search *)
            fun lineSearch (lsIter : int, al : real) =
              if lsIter >= 30 then NONE
              else
                let
                  val yCand = RealVector.tabulate (n, fn i =>
                    RealVector.sub (yCur, i) + al * RealVector.sub (dVec, i))
                  val stCand = evalDual yCand
                in
                  if Real.isFinite (#theta stCand)
                     andalso (#theta stCand <= #theta st + 1.0e~4 * al * gd
                              orelse #normG stCand <= 0.5 * #normG st) then
                    SOME (yCand, stCand)
                  else lineSearch (lsIter + 1, 0.5 * al)
                end
          in
            case lineSearch (0, 1.0) of
              SOME (yNext, stNext) => newtonLoop (iter + 1, yNext, stNext)
            | NONE =>
                (* Fallback to Higham Dykstra if line search stalls *)
                let
                  val newtonMat = buildPrimal (#vals st, #vecs st, #r st)
                  val (hMat, hErr, _, hConv) = highamDykstra (aRv, targetDiag, n, tol, Int.max (50, maxIter))
                in
                  if hErr < #normG st then (hMat, iter + 1, hConv)
                  else (newtonMat, iter + 1, #normG st <= tol)
                end
          end
    in
      newtonLoop (0, yInit, state0)
    end

  fun nearestCorrelation {
      limits : StatsLimits.t,
      matrix : Tensor.f64,
      weights : Tensor.f64 option,
      minEigenvalue : real,
      tol : real,
      maxIter : int
    } : nearest_corr_result =
    let
      val () = StatsLimits.validate limits
      val (n, m) =
        case Tensor.shape matrix of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch,
                 "StatsMultivar.nearestCorrelation: matrix must be 2-D square")
      val () =
        if n <= 0 orelse m <= 0 then
          StatsError.fail (StatsError.EmptyData,
            "StatsMultivar.nearestCorrelation: matrix must be non-empty")
        else if n <> m then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.nearestCorrelation: matrix must be square")
        else if n > #maxSamples limits then
          StatsError.fail (StatsError.LimitExceeded,
            "StatsMultivar.nearestCorrelation: matrix dimension exceeds maxSamples")
        else checkByteLimit (limits, "StatsMultivar.nearestCorrelation", n, n)
      val () = checkFiniteReal ("StatsMultivar.nearestCorrelation minEigenvalue", minEigenvalue)
      val () =
        if minEigenvalue < 0.0 orelse minEigenvalue > 1.0 then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.nearestCorrelation: minEigenvalue must be in [0.0, 1.0]")
        else ()
      val () = checkPosReal ("StatsMultivar.nearestCorrelation tol", tol)
      val () = checkIterLimit (SOME limits, "StatsMultivar.nearestCorrelation maxIter", maxIter)

      val gCont = Tensor.contiguous matrix
      val gRv = Tensor.toRealVector gCont
      val () =
        if RealVector.all Real.isFinite gRv then ()
        else StatsError.fail (StatsError.NonFiniteInput,
               "StatsMultivar.nearestCorrelation: matrix contains non-finite values")

      val wMode =
        case weights of
          NONE => WUnweighted
        | SOME wTen =>
            let
              val wCont = Tensor.contiguous wTen
              val wRv = Tensor.toRealVector wCont
              val () =
                if RealVector.all Real.isFinite wRv then ()
                else StatsError.fail (StatsError.NonFiniteInput,
                       "StatsMultivar.nearestCorrelation: weights contain non-finite values")
            in
              case Tensor.shape wTen of
                [nw] =>
                  if nw <> n then
                    StatsError.fail (StatsError.ShapeMismatch,
                      "StatsMultivar.nearestCorrelation: 1-D weights length mismatch")
                  else if not (RealVector.all (fn v => v > 0.0) wRv) then
                    StatsError.fail (StatsError.InvalidInput,
                      "StatsMultivar.nearestCorrelation: 1-D weights must be strictly positive")
                  else WDiag wRv
              | [rw, cw] =>
                  if rw <> n orelse cw <> n then
                    StatsError.fail (StatsError.ShapeMismatch,
                      "StatsMultivar.nearestCorrelation: 2-D weights must match matrix shape")
                  else
                    let
                      val hArr = RealArray.array (n * n, 0.0)
                      val maxHRef = ref 0.0
                      fun iLp i =
                        if i >= n then ()
                        else
                          let
                            val d = RealVector.sub (wRv, i * n + i)
                            val () =
                              if d < 0.0 then
                                StatsError.fail (StatsError.InvalidInput,
                                  "StatsMultivar.nearestCorrelation: 2-D weights must be non-negative")
                              else (RealArray.update (hArr, i * n + i, d);
                                    if d > !maxHRef then maxHRef := d else ())
                            fun jLp j =
                              if j >= i then ()
                              else
                                let
                                  val a = RealVector.sub (wRv, i * n + j)
                                  val b = RealVector.sub (wRv, j * n + i)
                                in
                                  if a < 0.0 orelse b < 0.0 then
                                    StatsError.fail (StatsError.InvalidInput,
                                      "StatsMultivar.nearestCorrelation: 2-D weights must be non-negative")
                                  else if Real.abs (a - b) > 1.0e~6 * (1.0 + Real.max (a, b)) then
                                    StatsError.fail (StatsError.InvalidInput,
                                      "StatsMultivar.nearestCorrelation: 2-D weights must be symmetric")
                                  else
                                    let val avg = 0.5 * (a + b)
                                    in
                                      RealArray.update (hArr, i * n + j, avg);
                                      RealArray.update (hArr, j * n + i, avg);
                                      if avg > !maxHRef then maxHRef := avg else ();
                                      jLp (j + 1)
                                    end
                                end
                          in jLp 0; iLp (i + 1) end
                      val () = iLp 0
                    in
                      if !maxHRef <= 0.0 then
                        StatsError.fail (StatsError.InvalidInput,
                          "StatsMultivar.nearestCorrelation: 2-D weights cannot be all zero")
                      else WHadamard (RealArray.vector hArr)
                    end
              | _ =>
                  StatsError.fail (StatsError.ShapeMismatch,
                    "StatsMultivar.nearestCorrelation: weights must have shape [n] or [n, n]")
            end

      fun computeFrobError (xRv : RealVector.vector) : real =
        case wMode of
          WUnweighted =>
            let
              fun lp (idx, acc) =
                if idx >= n * n then Math.sqrt acc
                else
                  let val d = RealVector.sub (xRv, idx) - RealVector.sub (gRv, idx)
                  in lp (idx + 1, acc + d * d) end
            in lp (0, 0.0) end
        | WDiag wRv =>
            let
              fun iLp (i, acc) =
                if i >= n then Math.sqrt acc
                else
                  let
                    val wi = RealVector.sub (wRv, i)
                    fun jLp (j, a) =
                      if j >= n then a
                      else
                        let
                          val d = RealVector.sub (xRv, i * n + j) - RealVector.sub (gRv, i * n + j)
                        in jLp (j + 1, a + wi * RealVector.sub (wRv, j) * d * d) end
                  in iLp (i + 1, jLp (0, acc)) end
            in iLp (0, 0.0) end
        | WHadamard hRv =>
            let
              fun lp (idx, acc) =
                if idx >= n * n then Math.sqrt acc
                else
                  let val d = RealVector.sub (hRv, idx) * (RealVector.sub (xRv, idx) - RealVector.sub (gRv, idx))
                  in lp (idx + 1, acc + d * d) end
            in lp (0, 0.0) end

      val tau = minEigenvalue
    in
      if n = 1 orelse Real.== (tau, 1.0) then
        let
          val eyeN = Tensor.identity TensorDtype.f64 n
          val eyeRv = Tensor.toRealVector eyeN
        in
          {matrix = eyeN, frobError = computeFrobError eyeRv, iterations = 0, converged = true}
        end
      else
        let
          (* Symmetrize G -> A, then apply exact reduction A_tau = (A - tau I) / (1 - tau) *)
          val oneMinusTau = 1.0 - tau
          val aTauRv = RealVector.tabulate (n * n, fn idx =>
            let
              val i = idx div n
              val j = idx mod n
              val aij = 0.5 * (RealVector.sub (gRv, i * n + j) + RealVector.sub (gRv, j * n + i))
            in
              if i = j then (aij - tau) / oneMinusTau
              else aij / oneMinusTau
            end)

          val onesN = RealVector.tabulate (n, fn _ => 1.0)

          val (yMat, iters, conv) =
            case wMode of
              WUnweighted =>
                qiSunSolve (aTauRv, onesN, n, tol, maxIter)
            | WDiag wRv =>
                let
                  val sqrtW = RealVector.tabulate (n, fn i => Math.sqrt (RealVector.sub (wRv, i)))
                  val invSqrtW = RealVector.tabulate (n, fn i => 1.0 / RealVector.sub (sqrtW, i))
                  val aTildeRv = RealVector.tabulate (n * n, fn idx =>
                    let val i = idx div n; val j = idx mod n
                    in RealVector.sub (sqrtW, i) * RealVector.sub (aTauRv, idx) * RealVector.sub (sqrtW, j) end)
                  val (yTildeMat, it, cv) = qiSunSolve (aTildeRv, wRv, n, tol, maxIter)
                  val ytRv = Tensor.toRealVector (Tensor.contiguous yTildeMat)
                  val yRv = RealVector.tabulate (n * n, fn idx =>
                    let val i = idx div n; val j = idx mod n
                    in RealVector.sub (invSqrtW, i) * RealVector.sub (ytRv, idx) * RealVector.sub (invSqrtW, j) end)
                in
                  (Tensor.fromRealVector ([n, n], yRv), it, cv)
                end
            | WHadamard hRv =>
                (* Barzilai-Borwein spectral projected gradient over the correlation cone
                   using exact Qi-Sun inner projections (Qi & Sun 2011). *)
                let
                  val w2Rv = RealVector.tabulate (n * n, fn idx =>
                    let val h = RealVector.sub (hRv, idx) in h * h end)
                  val maxW2 = maxAbsRv w2Rv
                  val alphaMin = 1.0 / (10.0 * maxW2)
                  val alphaMax = 1.0e4 / maxW2
                  val innerTol = Real.min (1.0e~12, 0.01 * tol)
                  val (y0Mat, _, _) = qiSunSolve (aTauRv, onesN, n, innerTol, Int.max (50, maxIter))
                  val y0Rv = Tensor.toRealVector (Tensor.contiguous y0Mat)
                  fun spgLoop (it : int, yRv : RealVector.vector, alpha : real) =
                    if it >= maxIter then (Tensor.fromRealVector ([n, n], yRv), it, false)
                    else
                      let
                        val gArr = RealVector.tabulate (n * n, fn idx =>
                          RealVector.sub (w2Rv, idx) * (RealVector.sub (yRv, idx) - RealVector.sub (aTauRv, idx)))
                        val trialRv = RealVector.tabulate (n * n, fn idx =>
                          RealVector.sub (yRv, idx) - alpha * RealVector.sub (gArr, idx))
                        val (zMat, _, _) = qiSunSolve (trialRv, onesN, n, innerTol, Int.max (50, maxIter))
                        val zRv = Tensor.toRealVector (Tensor.contiguous zMat)
                        val dRv = RealVector.tabulate (n * n, fn idx =>
                          RealVector.sub (zRv, idx) - RealVector.sub (yRv, idx))
                        val dNorm = Math.sqrt (sumSqRv dRv)
                        val gd = rvDot (gArr, dRv)
                        val hdSq =
                          let
                            fun lp (idx, acc) =
                              if idx >= n * n then acc
                              else
                                let val di = RealVector.sub (dRv, idx)
                                in lp (idx + 1, acc + RealVector.sub (w2Rv, idx) * di * di) end
                          in lp (0, 0.0) end
                      in
                        if dNorm <= tol * Real.max (1.0, alpha) orelse hdSq <= 1.0e~30 orelse gd >= ~1.0e~24 then
                          (Tensor.fromRealVector ([n, n], yRv), it, true)
                        else
                          let
                            val lam = clamp (~gd / hdSq, 0.0, 1.0)
                            val yNextRv = RealVector.tabulate (n * n, fn idx =>
                              RealVector.sub (yRv, idx) + lam * RealVector.sub (dRv, idx))
                            val stepNorm = lam * dNorm
                            val alphaNext = clamp ((dNorm * dNorm) / hdSq, alphaMin, alphaMax)
                          in
                            if stepNorm <= tol then
                              (Tensor.fromRealVector ([n, n], yNextRv), it + 1, true)
                            else
                              spgLoop (it + 1, yNextRv, alphaNext)
                          end
                      end
                in
                  spgLoop (0, y0Rv, 1.0 / maxW2)
                end

          val yRv = Tensor.toRealVector (Tensor.contiguous yMat)
          (* Recover X = (1 - tau) Y + tau I with exact symmetry and exact unit diagonal *)
          val xArr = RealArray.array (n * n, 0.0)
          val () =
            let
              fun iLp i =
                if i >= n then ()
                else
                  let
                    val () = RealArray.update (xArr, i * n + i, 1.0)
                    fun jLp j =
                      if j >= i then ()
                      else
                        let
                          val avgY = 0.5 * (RealVector.sub (yRv, i * n + j) + RealVector.sub (yRv, j * n + i))
                          val xij = clamp (oneMinusTau * avgY, ~1.0, 1.0)
                        in
                          RealArray.update (xArr, i * n + j, xij);
                          RealArray.update (xArr, j * n + i, xij);
                          jLp (j + 1)
                        end
                  in jLp 0; iLp (i + 1) end
            in iLp 0 end
          val xFinalRv = RealArray.vector xArr
        in
          {
            matrix = Tensor.fromRealVector ([n, n], xFinalRv),
            frobError = computeFrobError xFinalRv,
            iterations = iters,
            converged = conv
          }
        end
    end

  (* ---- 8. K-Means Clustering (K-Means++ Initialization + Elkan Refinement) ---- *)

  fun sqDistRow (xv : RealVector.vector, aOff : int, yv : RealVector.vector, bOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealVector.sub (xv, aOff + c) - RealVector.sub (yv, bOff + c)
          in lp (c + 1, acc + d * d) end
    in lp (0, 0.0) end

  fun sqDistRowArr (xv : RealVector.vector, aOff : int, arr : RealArray.array, bOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealVector.sub (xv, aOff + c) - RealArray.sub (arr, bOff + c)
          in lp (c + 1, acc + d * d) end
    in lp (0, 0.0) end

  fun sqDistArrArr (a : RealArray.array, aOff : int, b : RealArray.array, bOff : int, p : int) : real =
    let
      fun lp (c, acc) =
        if c >= p then acc
        else
          let val d = RealArray.sub (a, aOff + c) - RealArray.sub (b, bOff + c)
          in lp (c + 1, acc + d * d) end
    in lp (0, 0.0) end

  fun meanFeatureVar (xv : RealVector.vector, n : int, p : int) : real =
    let
      val fnN = Real.fromInt n
      val means = RealArray.array (p, 0.0)
      fun sumR i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun sumC c =
              if c >= p then ()
              else (RealArray.update (means, c, RealArray.sub (means, c) + RealVector.sub (xv, base + c));
                    sumC (c + 1))
          in sumC 0; sumR (i + 1) end
      val () = sumR 0
      val () =
        let fun divC c = if c >= p then () else (RealArray.update (means, c, RealArray.sub (means, c) / fnN); divC (c + 1))
        in divC 0 end
      val vars = RealArray.array (p, 0.0)
      fun varR i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun varC c =
              if c >= p then ()
              else
                let val d = RealVector.sub (xv, base + c) - RealArray.sub (means, c)
                in RealArray.update (vars, c, RealArray.sub (vars, c) + d * d); varC (c + 1) end
          in varC 0; varR (i + 1) end
      val () = varR 0
      fun sumVars (c, acc) =
        if c >= p then acc / Real.fromInt (n * p)
        else sumVars (c + 1, acc + RealArray.sub (vars, c))
    in
      sumVars (0, 0.0)
    end

  fun initKMeansPlusPlus (xv : RealVector.vector, n : int, p : int, k : int, gen : Random.gen)
      : RealArray.array * Random.gen =
    let
      val centers = RealArray.array (k * p, 0.0)
      fun copyRow (srcIdx : int, dstIdx : int) : unit =
        let
          val sOff = srcIdx * p
          val dOff = dstIdx * p
          fun lp c =
            if c >= p then ()
            else (RealArray.update (centers, dOff + c, RealVector.sub (xv, sOff + c)); lp (c + 1))
        in lp 0 end
      val nLocalTrials = 2 + Real.floor (Math.ln (Real.fromInt k))
      val (firstIdxW, gen0) = Random.below (Word64.fromInt n) gen
      val firstIdx = Word64.toInt firstIdxW
      val () = copyRow (firstIdx, 0)
      val closestD2 = RealArray.array (n, 0.0)
      fun initD2 (i, pot) =
        if i >= n then pot
        else
          let val d2 = sqDistRow (xv, i * p, xv, firstIdx * p, p)
          in RealArray.update (closestD2, i, d2); initD2 (i + 1, pot + d2) end
      val initPot = initD2 (0, 0.0)

      fun pickCenter (cIdx : int, curPot : real, g : Random.gen) : Random.gen =
        if cIdx >= k then g
        else
          let
            fun sampleCandidates (t : int, g0 : Random.gen, bestId : int, bestPot : real, bestD2 : RealArray.array option)
                : int * real * RealArray.array option * Random.gen =
              if t >= nLocalTrials then (bestId, bestPot, bestD2, g0)
              else
                let
                  val (u, g1) = Random.real g0
                  val target = u * curPot
                  fun scan (i, acc) =
                    if i >= n - 1 then n - 1
                    else
                      let val nextAcc = acc + RealArray.sub (closestD2, i)
                      in if nextAcc >= target then i else scan (i + 1, nextAcc) end
                  val cand = scan (0, 0.0)
                  val candD2 = RealArray.array (n, 0.0)
                  fun evalCand (i, pot) =
                    if i >= n then pot
                    else
                      let
                        val d2New = sqDistRow (xv, i * p, xv, cand * p, p)
                        val d2Min = Real.min (RealArray.sub (closestD2, i), d2New)
                      in
                        RealArray.update (candD2, i, d2Min);
                        evalCand (i + 1, pot + d2Min)
                      end
                  val candPot = evalCand (0, 0.0)
                in
                  if bestId < 0 orelse candPot < bestPot then
                    sampleCandidates (t + 1, g1, cand, candPot, SOME candD2)
                  else
                    sampleCandidates (t + 1, g1, bestId, bestPot, bestD2)
                end
            val (chosen, nextPot, nextD2Opt, gNext) = sampleCandidates (0, g, ~1, curPot, NONE)
            val chosenSafe = if chosen < 0 then cIdx mod n else chosen
          in
            copyRow (chosenSafe, cIdx);
            (case nextD2Opt of
               NONE => ()
             | SOME arr =>
                 let fun cp i = if i >= n then () else (RealArray.update (closestD2, i, RealArray.sub (arr, i)); cp (i + 1))
                 in cp 0 end);
            pickCenter (cIdx + 1, nextPot, gNext)
          end
      val genEnd = pickCenter (1, initPot, gen0)
    in
      (centers, genEnd)
    end

  fun updateCentersAndRelocate (xv : RealVector.vector, n : int, p : int, k : int,
                                labels : int array, distSqPerSample : RealArray.array,
                                centers : RealArray.array) : RealArray.array * real =
    let
      val newCenters = RealArray.array (k * p, 0.0)
      val counts = Array.array (k, 0)
      fun accumR i =
        if i >= n then ()
        else
          let
            val lbl = Array.sub (labels, i)
            val xOff = i * p
            val cOff = lbl * p
            fun accumC c =
              if c >= p then ()
              else (RealArray.update (newCenters, cOff + c,
                      RealArray.sub (newCenters, cOff + c) + RealVector.sub (xv, xOff + c));
                    accumC (c + 1))
          in
            Array.update (counts, lbl, Array.sub (counts, lbl) + 1);
            accumC 0;
            accumR (i + 1)
          end
      val () = accumR 0

      val relocated = Array.array (n, false)
      fun relocateEmpty j =
        if j >= k then ()
        else if Array.sub (counts, j) > 0 then relocateEmpty (j + 1)
        else
          let
            fun findFarthest (i, bestI, bestD2) =
              if i >= n then bestI
              else if Array.sub (relocated, i) then findFarthest (i + 1, bestI, bestD2)
              else
                let
                  val oldLbl = Array.sub (labels, i)
                  val d2 = RealArray.sub (distSqPerSample, i)
                in
                  if Array.sub (counts, oldLbl) > 1 andalso (bestI < 0 orelse d2 > bestD2) then
                    findFarthest (i + 1, i, d2)
                  else findFarthest (i + 1, bestI, bestD2)
                end
            val farIdx = findFarthest (0, ~1, ~1.0)
            val pickIdx =
              if farIdx >= 0 then farIdx
              else
                let
                  fun anyUnrel i =
                    if i >= n then 0
                    else if not (Array.sub (relocated, i)) then i
                    else anyUnrel (i + 1)
                in anyUnrel 0 end
            val oldLbl = Array.sub (labels, pickIdx)
            val xOff = pickIdx * p
            val oldOff = oldLbl * p
            val newOff = j * p
            fun moveCoords c =
              if c >= p then ()
              else
                let val v = RealVector.sub (xv, xOff + c)
                in
                  RealArray.update (newCenters, oldOff + c, RealArray.sub (newCenters, oldOff + c) - v);
                  RealArray.update (newCenters, newOff + c, v);
                  moveCoords (c + 1)
                end
          in
            Array.update (relocated, pickIdx, true);
            Array.update (counts, oldLbl, Array.sub (counts, oldLbl) - 1);
            Array.update (counts, j, 1);
            Array.update (labels, pickIdx, j);
            RealArray.update (distSqPerSample, pickIdx, 0.0);
            moveCoords 0;
            relocateEmpty (j + 1)
          end
      val () = relocateEmpty 0

      fun normalizeJ j =
        if j >= k then ()
        else
          let
            val cnt = Real.fromInt (Array.sub (counts, j))
            val cOff = j * p
            fun divC c =
              if c >= p then ()
              else (RealArray.update (newCenters, cOff + c, RealArray.sub (newCenters, cOff + c) / cnt);
                    divC (c + 1))
          in divC 0; normalizeJ (j + 1) end
      val () = normalizeJ 0

      fun calcShift (j, acc) =
        if j >= k then acc
        else calcShift (j + 1, acc + sqDistArrArr (centers, j * p, newCenters, j * p, p))
      val shiftSq = calcShift (0, 0.0)
    in
      (newCenters, shiftSq)
    end

  fun assignExactFromCenters (xCont : Tensor.f64, centers : RealArray.array, n : int, p : int, k : int)
      : int array * real =
    let
      val cTensor = Tensor.fromRealVector ([k, p], RealArray.vector centers)
      val d2Mat = Tensor.cdist Tensor.DistSqEuclidean (xCont, cTensor)
      val d2v = Tensor.toRealVector (Tensor.contiguous d2Mat)
      val labels = Array.array (n, 0)
      fun assignR (i, inertiaAcc) =
        if i >= n then inertiaAcc
        else
          let
            val rowOff = i * k
            fun bestJ (j, bJ, bD) =
              if j >= k then (bJ, bD)
              else
                let val d = RealVector.sub (d2v, rowOff + j)
                in if d < bD then bestJ (j + 1, j, d) else bestJ (j + 1, bJ, bD) end
            val (bJ, bD) = bestJ (1, 0, RealVector.sub (d2v, rowOff))
          in
            Array.update (labels, i, bJ);
            assignR (i + 1, inertiaAcc + bD)
          end
      val inertia = assignR (0, 0.0)
    in
      (labels, inertia)
    end

  fun runElkanSingle (xCont : Tensor.f64, xv : RealVector.vector, n : int, p : int, k : int,
                      maxIter : int, tolEff : real, initCenters : RealArray.array)
      : RealArray.array * int array * real * int =
    let
      val cTensor0 = Tensor.fromRealVector ([k, p], RealArray.vector initCenters)
      val d0Mat = Tensor.cdist Tensor.DistEuclidean (xCont, cTensor0)
      val d0v = Tensor.toRealVector (Tensor.contiguous d0Mat)
      val labels = Array.array (n, 0)
      val uArr = RealArray.array (n, 0.0)
      val lArr = RealArray.array (n * k, 0.0)
      val rArr = Array.array (n, false)
      val distSqSample = RealArray.array (n, 0.0)
      val () =
        let
          fun initR i =
            if i >= n then ()
            else
              let
                val rowOff = i * k
                fun lpJ (j, bJ, bD) =
                  if j >= k then (bJ, bD)
                  else
                    let val d = RealVector.sub (d0v, rowOff + j)
                    in
                      RealArray.update (lArr, rowOff + j, d);
                      if d < bD then lpJ (j + 1, j, d) else lpJ (j + 1, bJ, bD)
                    end
                val (bJ, bD) = lpJ (0, 0, Real.posInf)
              in
                Array.update (labels, i, bJ);
                RealArray.update (uArr, i, bD);
                RealArray.update (distSqSample, i, bD * bD);
                initR (i + 1)
              end
        in initR 0 end

      val (centers1, shiftSq1) =
        updateCentersAndRelocate (xv, n, p, k, labels, distSqSample, initCenters)
      val deltaArr = RealArray.array (k, 0.0)
      val cDistArr = RealArray.array (k * k, 0.0)
      val sArr = RealArray.array (k, 0.0)

      fun updateBoundsAfterMove (oldC : RealArray.array, newC : RealArray.array) : unit =
        let
          fun compDelta j =
            if j >= k then ()
            else (RealArray.update (deltaArr, j, Math.sqrt (sqDistArrArr (oldC, j * p, newC, j * p, p)));
                  compDelta (j + 1))
          val () = compDelta 0
          fun updSample i =
            if i >= n then ()
            else
              let
                val a = Array.sub (labels, i)
                val da = RealArray.sub (deltaArr, a)
                val rowOff = i * k
                fun updJ j =
                  if j >= k then ()
                  else
                    let val lv = RealArray.sub (lArr, rowOff + j) - RealArray.sub (deltaArr, j)
                    in
                      RealArray.update (lArr, rowOff + j, if lv < 0.0 then 0.0 else lv);
                      updJ (j + 1)
                    end
              in
                RealArray.update (uArr, i, RealArray.sub (uArr, i) + da);
                Array.update (rArr, i, true);
                updJ 0;
                updSample (i + 1)
              end
        in updSample 0 end

      fun computeCenterHalfDists (curC : RealArray.array) : unit =
        let
          fun lpJ j =
            if j >= k then ()
            else
              let
                fun lpM m =
                  if m >= k then ()
                  else if m = j then
                    (RealArray.update (cDistArr, j * k + m, 0.0); lpM (m + 1))
                  else if m < j then
                    (RealArray.update (cDistArr, j * k + m, RealArray.sub (cDistArr, m * k + j));
                     lpM (m + 1))
                  else
                    let val d = Math.sqrt (sqDistArrArr (curC, j * p, curC, m * p, p))
                    in RealArray.update (cDistArr, j * k + m, d); lpM (m + 1) end
              in lpM 0; lpJ (j + 1) end
          val () = lpJ 0
          fun compS j =
            if j >= k then ()
            else
              let
                fun minOther (m, mn) =
                  if m >= k then mn
                  else if m = j then minOther (m + 1, mn)
                  else minOther (m + 1, Real.min (mn, RealArray.sub (cDistArr, j * k + m)))
                val mn = if k <= 1 then 0.0 else minOther (0, Real.posInf)
              in
                RealArray.update (sArr, j, 0.5 * mn);
                compS (j + 1)
              end
        in compS 0 end

      fun elkanAssign (curC : RealArray.array) : unit =
        let
          val () = computeCenterHalfDists curC
          fun ptLoop i =
            if i >= n then ()
            else
              let
                val rowOff = i * k
                val xOff = i * p
                val curA = ref (Array.sub (labels, i))
                val curU = ref (RealArray.sub (uArr, i))
                val () =
                  if !curU <= RealArray.sub (sArr, !curA) then ()
                  else
                    let
                      fun scanJ j =
                        if j >= k then ()
                        else
                          let val a = !curA
                          in
                            if j <> a
                               andalso !curU > RealArray.sub (lArr, rowOff + j)
                               andalso !curU > 0.5 * RealArray.sub (cDistArr, a * k + j) then
                              let
                                val () =
                                  if Array.sub (rArr, i) then
                                    let val dA = Math.sqrt (sqDistRowArr (xv, xOff, curC, a * p, p))
                                    in
                                      curU := dA;
                                      RealArray.update (uArr, i, dA);
                                      RealArray.update (lArr, rowOff + a, dA);
                                      Array.update (rArr, i, false)
                                    end
                                  else ()
                                val okStill =
                                  !curU > RealArray.sub (lArr, rowOff + j)
                                  andalso !curU > 0.5 * RealArray.sub (cDistArr, a * k + j)
                              in
                                if okStill then
                                  let val dj = Math.sqrt (sqDistRowArr (xv, xOff, curC, j * p, p))
                                  in
                                    RealArray.update (lArr, rowOff + j, dj);
                                    if dj < !curU orelse (Real.== (dj, !curU) andalso j < a) then
                                      (curA := j;
                                       curU := dj;
                                       Array.update (labels, i, j);
                                       RealArray.update (uArr, i, dj))
                                    else ()
                                  end
                                else ()
                              end
                            else ();
                            scanJ (j + 1)
                          end
                    in scanJ 0 end
                val finalD =
                  if Array.sub (rArr, i) then
                    let val d = Math.sqrt (sqDistRowArr (xv, xOff, curC, (!curA) * p, p))
                    in
                      RealArray.update (uArr, i, d);
                      RealArray.update (lArr, rowOff + (!curA), d);
                      Array.update (rArr, i, false);
                      d
                    end
                  else !curU
              in
                RealArray.update (distSqSample, i, finalD * finalD);
                ptLoop (i + 1)
              end
        in ptLoop 0 end

      fun loop (iter : int, oldC : RealArray.array, curC : RealArray.array, shiftSq : real) =
        if shiftSq <= tolEff orelse iter >= maxIter then
          let val (finalLabels, inertia) = assignExactFromCenters (xCont, curC, n, p, k)
          in (curC, finalLabels, inertia, iter) end
        else
          let
            val () = updateBoundsAfterMove (oldC, curC)
            val () = elkanAssign curC
            val (nextC, nextShift) = updateCentersAndRelocate (xv, n, p, k, labels, distSqSample, curC)
          in
            loop (iter + 1, curC, nextC, nextShift)
          end
    in
      loop (1, initCenters, centers1, shiftSq1)
    end

  fun kmeans {
      limits : StatsLimits.t,
      data : Tensor.f64,
      k : int,
      maxIter : int,
      tol : real,
      nInit : int,
      rng : Random.gen
    } : {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen} =
    let
      val () = StatsLimits.validate limits
      val (n, p, xContOrig, xvOrig) = checkMatrix2d (SOME limits, "StatsMultivar.kmeans", data)
      val () = checkPosInt ("StatsMultivar.kmeans k", k)
      val () =
        if k > #maxGroups limits then
          StatsError.fail (StatsError.LimitExceeded, "StatsMultivar.kmeans: k exceeds maxGroups")
        else if n < k then
          StatsError.fail (StatsError.InvalidInput,
            "StatsMultivar.kmeans: nSamples (" ^ Int.toString n ^ ") must be >= k (" ^ Int.toString k ^ ")")
        else ()
      val () = checkIterLimit (SOME limits, "StatsMultivar.kmeans maxIter", maxIter)
      val () = checkNonNegReal ("StatsMultivar.kmeans tol", tol)
      val () = checkPosInt ("StatsMultivar.kmeans nInit", nInit)

      val scaleAbs = maxAbsRv xvOrig
      val useRescale = scaleAbs > 1.0e140 orelse (scaleAbs > 0.0 andalso scaleAbs < 1.0e~140)
      val xCont =
        if useRescale then
          Tensor.fromRealVector ([n, p], RealVector.map (fn v => v / scaleAbs) xvOrig)
        else xContOrig
      val xv = if useRescale then Tensor.toRealVector xCont else xvOrig
      val mVar = meanFeatureVar (xv, n, p)
      val tolEff = if mVar > 0.0 then tol * mVar else tol

      fun runTries (t : int, g : Random.gen,
                    bestOpt : (RealArray.array * int array * real * int) option) =
        if t >= nInit then
          case bestOpt of
            SOME b => (b, g)
          | NONE => StatsError.fail (StatsError.InvalidConfig, "StatsMultivar.kmeans: nInit must be >= 1")
        else
          let
            val (initC, g') = initKMeansPlusPlus (xv, n, p, k, g)
            val res as (_, _, inertia, _) = runElkanSingle (xCont, xv, n, p, k, maxIter, tolEff, initC)
            val bestNext =
              case bestOpt of
                NONE => SOME res
              | SOME (b as (_, _, bInert, _)) => if inertia < bInert then SOME res else SOME b
          in
            runTries (t + 1, g', bestNext)
          end

      val ((bestC0, bestLbl, bestInertia0, bestIter), rngEnd) = runTries (0, rng, NONE)
      val bestCentersVec =
        if useRescale then RealVector.map (fn v => v * scaleAbs) (RealArray.vector bestC0)
        else RealArray.vector bestC0
      val bestInertia =
        if useRescale then bestInertia0 * scaleAbs * scaleAbs
        else bestInertia0
    in
      {
        centers = Tensor.fromRealVector ([k, p], bestCentersVec),
        labels = Array.vector bestLbl,
        inertia = bestInertia,
        iterations = bestIter,
        rng = rngEnd
      }
    end

  (* ---- 9. Hierarchical Agglomerative Clustering (NN-Chain + Lance-Williams) ---- *)

  fun sortMergesAsc (merges : (int * int * real * int) list) : (int * int * real * int) list =
    let
      fun leq ((_, _, d1 : real, s1 : int), (_, _, d2 : real, s2 : int)) =
        d1 < d2 orelse (Real.== (d1, d2) andalso s1 <= s2)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xr, y :: yr) =
            if leq (x, y) then x :: merge (xr, y :: yr) else y :: merge (x :: xr, yr)
      fun ms [] = []
        | ms [x] = [x]
        | ms ls =
            let val h = List.length ls div 2
            in merge (ms (List.take (ls, h)), ms (List.drop (ls, h))) end
    in
      ms merges
    end

  fun lanceWilliamsDist (lnk : linkage, na : int, nb : int, nc : int,
                         dab : real, dac : real, dbc : real) : real =
    case lnk of
      Single => Real.min (dac, dbc)
    | Complete => Real.max (dac, dbc)
    | Average => (Real.fromInt na * dac + Real.fromInt nb * dbc) / Real.fromInt (na + nb)
    | Ward =>
        let
          val fna = Real.fromInt na
          val fnb = Real.fromInt nb
          val fnc = Real.fromInt nc
          val den = fna + fnb + fnc
          val mx = Real.max (dac, Real.max (dbc, dab))
        in
          if mx <= 0.0 then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              val rac = dac / mx
              val rbc = dbc / mx
              val rab = dab / mx
              val num = (fna + fnc) * rac * rac + (fnb + fnc) * rbc * rbc - fnc * rab * rab
            in
              mx * Math.sqrt (Real.max (0.0, num / den))
            end
        end
    | Centroid =>
        let
          val fna = Real.fromInt na
          val fnb = Real.fromInt nb
          val fnab = fna + fnb
          val mx = Real.max (dac, Real.max (dbc, dab))
        in
          if mx <= 0.0 then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              val rac = dac / mx
              val rbc = dbc / mx
              val rab = dab / mx
              val num = (fna * rac * rac + fnb * rbc * rbc) / fnab
                        - (fna * fnb / (fnab * fnab)) * rab * rab
            in
              mx * Math.sqrt (Real.max (0.0, num))
            end
        end
    | Median =>
        let
          val mx = Real.max (dac, Real.max (dbc, dab))
        in
          if mx <= 0.0 then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              val rac = dac / mx
              val rbc = dbc / mx
              val rab = dab / mx
              val num = 0.5 * rac * rac + 0.5 * rbc * rbc - 0.25 * rab * rab
            in
              mx * Math.sqrt (Real.max (0.0, num))
            end
        end

  fun hierarchicalCluster {limits : StatsLimits.t, distMatrix : Tensor.f64, linkage : linkage}
      : {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector} =
    let
      val () = StatsLimits.validate limits
      val (n, dv) = checkSquareDistMatrix (limits, "StatsMultivar.hierarchicalCluster", distMatrix)
    in
      if n = 1 then
        {merges = Vector.fromList [], heights = RealVector.fromList [], sizes = Vector.fromList []}
      else
        let
          val dArr = RealArray.array (n * n, 0.0)
          val () = RealArray.copyVec {src = dv, dst = dArr, di = 0}
          val active = Array.array (n, true)
          val sz = Array.array (n, 1)
          fun getD (a, b) = RealArray.sub (dArr, a * n + b)
          fun setD (a, b, v) = (RealArray.update (dArr, a * n + b, v); RealArray.update (dArr, b * n + a, v))
          val reducible =
            case linkage of
              Centroid => false
            | Median => false
            | _ => true
        in
          if reducible then
            (* O(n^2) Benzecri Nearest-Neighbor Chain for reducible linkages *)
            let
              val chain = Array.array (n + 2, 0)
              val chainLen = ref 0
              val rawMerges = ref ([] : (int * int * real * int) list)
              fun findNextActive start =
                if start >= n then ~1
                else if Array.sub (active, start) then start
                else findNextActive (start + 1)
              fun nnChain (step : int) : unit =
                if step >= n - 1 then ()
                else
                  let
                    val () =
                      if !chainLen = 0 then
                        (Array.update (chain, 0, findNextActive 0); chainLen := 1)
                      else ()
                    fun advance () =
                      let
                        val top = Array.sub (chain, !chainLen - 1)
                        val prev = if !chainLen >= 2 then Array.sub (chain, !chainLen - 2) else ~1
                        fun bestNbr (c, bC, bD) =
                          if c >= n then (bC, bD)
                          else if c = top orelse not (Array.sub (active, c)) then bestNbr (c + 1, bC, bD)
                          else
                            let val d = getD (top, c)
                            in
                              if bC < 0 orelse d < bD orelse (Real.== (d, bD) andalso c = prev) then
                                bestNbr (c + 1, c, d)
                              else bestNbr (c + 1, bC, bD)
                            end
                        val (y, dxy) = bestNbr (0, ~1, Real.posInf)
                      in
                        if y = prev then
                          let
                            val a = Int.min (top, y)
                            val b = Int.max (top, y)
                            val na = Array.sub (sz, a)
                            val nb = Array.sub (sz, b)
                            val () = chainLen := !chainLen - 2
                            val () = rawMerges := (a, b, dxy, step) :: !rawMerges
                            fun updAll c =
                              if c >= n then ()
                              else
                                (if c <> a andalso c <> b andalso Array.sub (active, c) then
                                   let val dn = lanceWilliamsDist (linkage, na, nb, Array.sub (sz, c),
                                                  dxy, getD (a, c), getD (b, c))
                                   in setD (a, c, Real.max (dxy, dn)) end
                                 else ();
                                 updAll (c + 1))
                          in
                            updAll 0;
                            Array.update (active, b, false);
                            Array.update (sz, a, na + nb)
                          end
                        else
                          (Array.update (chain, !chainLen, y);
                           chainLen := !chainLen + 1;
                           advance ())
                      end
                  in
                    advance ();
                    nnChain (step + 1)
                  end
              val () = nnChain 0
              val sorted = sortMergesAsc (!rawMerges)
              (* Canonical 0-based dendrogram relabeling via union-find *)
              val parent = Array.tabulate (2 * n, fn i => i)
              val ufSize = Array.tabulate (2 * n, fn i => if i < n then 1 else 0)
              fun find x =
                let val p = Array.sub (parent, x)
                in if p = x then x else let val r = find p in Array.update (parent, x, r); r end end
              val mergesArr = Array.array (n - 1, (0, 0))
              val heightsArr = RealArray.array (n - 1, 0.0)
              val sizesArr = Array.array (n - 1, 0)
              fun pack (r, []) = ()
                | pack (r, (u, v, d, _) :: rest) =
                    let
                      val ru = find u
                      val rv = find v
                      val c1 = Int.min (ru, rv)
                      val c2 = Int.max (ru, rv)
                      val cnt = Array.sub (ufSize, c1) + Array.sub (ufSize, c2)
                      val newId = n + r
                    in
                      Array.update (parent, c1, newId);
                      Array.update (parent, c2, newId);
                      Array.update (ufSize, newId, cnt);
                      Array.update (mergesArr, r, (c1, c2));
                      RealArray.update (heightsArr, r, d);
                      Array.update (sizesArr, r, cnt);
                      pack (r + 1, rest)
                    end
              val () = pack (0, sorted)
            in
              {
                merges = Array.vector mergesArr,
                heights = RealArray.vector heightsArr,
                sizes = Array.vector sizesArr
              }
            end
          else
            (* Exact greedy Lance-Williams active-set clustering for non-reducible Centroid / Median *)
            let
              val clustId = Array.tabulate (n, fn i => i)
              val mergesArr = Array.array (n - 1, (0, 0))
              val heightsArr = RealArray.array (n - 1, 0.0)
              val sizesArr = Array.array (n - 1, 0)
              fun greedyStep (r : int) : unit =
                if r >= n - 1 then ()
                else
                  let
                    fun scanI (i, bA, bB, bD) =
                      if i >= n then (bA, bB, bD)
                      else if not (Array.sub (active, i)) then scanI (i + 1, bA, bB, bD)
                      else
                        let
                          fun scanJ (j, a0, b0, d0) =
                            if j >= n then (a0, b0, d0)
                            else if not (Array.sub (active, j)) then scanJ (j + 1, a0, b0, d0)
                            else
                              let val d = getD (i, j)
                              in
                                if a0 < 0 orelse d < d0 then scanJ (j + 1, i, j, d)
                                else scanJ (j + 1, a0, b0, d0)
                              end
                          val (a1, b1, d1) = scanJ (i + 1, bA, bB, bD)
                        in
                          scanI (i + 1, a1, b1, d1)
                        end
                    val (a, b, dab) = scanI (0, ~1, ~1, Real.posInf)
                    val na = Array.sub (sz, a)
                    val nb = Array.sub (sz, b)
                    val idA = Array.sub (clustId, a)
                    val idB = Array.sub (clustId, b)
                    val c1 = Int.min (idA, idB)
                    val c2 = Int.max (idA, idB)
                    val cnt = na + nb
                    fun updAll c =
                      if c >= n then ()
                      else
                        (if c <> a andalso c <> b andalso Array.sub (active, c) then
                           setD (a, c, lanceWilliamsDist (linkage, na, nb, Array.sub (sz, c),
                                         dab, getD (a, c), getD (b, c)))
                         else ();
                         updAll (c + 1))
                  in
                    updAll 0;
                    Array.update (active, b, false);
                    Array.update (sz, a, cnt);
                    Array.update (clustId, a, n + r);
                    Array.update (mergesArr, r, (c1, c2));
                    RealArray.update (heightsArr, r, dab);
                    Array.update (sizesArr, r, cnt);
                    greedyStep (r + 1)
                  end
              val () = greedyStep 0
            in
              {
                merges = Array.vector mergesArr,
                heights = RealArray.vector heightsArr,
                sizes = Array.vector sizesArr
              }
            end
        end
    end

  (* ---- 10. Exact LARS / LASSO Piecewise-Linear Regularization Path ---- *)

  fun larsPath {
      limits : StatsLimits.t,
      x : Tensor.f64,
      y : Tensor.f64,
      lassoMode : bool,
      maxSteps : int option
    } : {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector} =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.larsPath x", x)
      val (ny, _, yRv) = checkVector1d ("StatsMultivar.larsPath y", y)
      val () =
        if n <> ny then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.larsPath: x rows (" ^ Int.toString n ^ ") <> y length (" ^ Int.toString ny ^ ")")
        else ()
      val stepLimit =
        case maxSteps of
          NONE =>
            if lassoMode then Int.min (#maxIter limits, Int.max (8 * p, 500))
            else Int.min (n, p)
        | SOME ms =>
            if ms < 0 then
              StatsError.fail (StatsError.InvalidConfig, "StatsMultivar.larsPath: maxSteps must be >= 0")
            else if ms > #maxIter limits then
              StatsError.fail (StatsError.LimitExceeded, "StatsMultivar.larsPath: maxSteps exceeds maxIter")
            else ms

      val beta = RealArray.array (p, 0.0)
      val resid = RealArray.tabulate (n, fn i => RealVector.sub (yRv, i))
      val activeFlag = Array.array (p, false)
      val ignoredFlag = Array.array (p, false)

      fun computeCorr () : RealArray.array =
        let
          val c = RealArray.array (p, 0.0)
          fun rowLp i =
            if i >= n then c
            else
              let
                val ri = RealArray.sub (resid, i)
                val base = i * p
                fun colLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (c, j, RealArray.sub (c, j) + RealVector.sub (xRv, base + j) * ri);
                     colLp (j + 1))
              in colLp 0; rowLp (i + 1) end
        in rowLp 0 end

      fun recomputeResidual () : unit =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * p
                fun dot (j, acc) =
                  if j >= p then acc
                  else
                    let val bj = RealArray.sub (beta, j)
                    in if Real.== (bj, 0.0) then dot (j + 1, acc)
                       else dot (j + 1, acc + RealVector.sub (xRv, base + j) * bj) end
              in
                RealArray.update (resid, i, RealVector.sub (yRv, i) - dot (0, 0.0));
                rowLp (i + 1)
              end
        in rowLp 0 end

      fun maxAbsCorrAll (c : RealArray.array) : real =
        let
          fun lp (j, mx) =
            if j >= p then mx
            else lp (j + 1, Real.max (mx, Real.abs (RealArray.sub (c, j))))
        in lp (0, 0.0) end

      fun maxAbsCorrNonIgnored (c : RealArray.array) : real =
        let
          fun lp (j, mx) =
            if j >= p then mx
            else if Array.sub (ignoredFlag, j) then lp (j + 1, mx)
            else lp (j + 1, Real.max (mx, Real.abs (RealArray.sub (c, j))))
        in lp (0, 0.0) end

      (* Solve active Gram system (X_A^T X_A) z = 1 via Cholesky with collinearity check *)
      fun solveEquiangular (actList : (int * real) list)
          : {aa : real, wARv : RealVector.vector, uARv : RealVector.vector, actVec : (int * real) vector} option =
        let
          val actVec = Vector.fromList actList
          val k = Vector.length actVec
          val xA = Tensor.tabulate TensorDtype.f64 ([n, k], fn [i, m] =>
            let val (colIdx, sgn) = Vector.sub (actVec, m)
            in sgn * RealVector.sub (xRv, i * p + colIdx) end
            | _ => 0.0)
          val gA = gemmTN (xA, xA)
          val cholOpt =
            (SOME (Lapack.cholesky {uplo = Lapack.Lower} gA))
            handle TensorError.TensorError _ => NONE
        in
          case cholOpt of
            NONE => NONE
          | SOME ch =>
              let
                val chRv = Tensor.toRealVector (Tensor.contiguous ch)
                fun diagRange (m, mn, mx) =
                  if m >= k then (mn, mx)
                  else
                    let val d = RealVector.sub (chRv, m * k + m)
                    in diagRange (m + 1, Real.min (mn, d), Real.max (mx, d)) end
                val (minD, maxD) = diagRange (0, Real.posInf, 0.0)
              in
                if not (Real.isFinite minD) orelse maxD <= 1.0e~15 orelse minD <= 1.0e~9 * maxD then
                  NONE
                else
                  let
                    val onesK = Tensor.ones TensorDtype.f64 [k, 1]
                    val zOpt =
                      (SOME (Lapack.choleskySolve {uplo = Lapack.Lower} (ch, onesK)))
                      handle TensorError.TensorError _ => NONE
                  in
                    case zOpt of
                      NONE => NONE
                    | SOME zTen =>
                        let
                          val sumZ = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} zTen)
                        in
                          if not (Real.isFinite sumZ) orelse sumZ <= 1.0e~24 then NONE
                          else
                            let
                              val aa = 1.0 / Math.sqrt sumZ
                              val wA = Tensor.mul (zTen, Tensor.scalar TensorDtype.f64 aa)
                              val uA = Tensor.reshape (Blas.matmul (xA, wA), [n])
                            in
                              SOME {
                                aa = aa,
                                wARv = Tensor.toRealVector (Tensor.contiguous wA),
                                uARv = Tensor.toRealVector (Tensor.contiguous uA),
                                actVec = actVec
                              }
                            end
                        end
                  end
              end
        end

      val corr0 = computeCorr ()
      val alpha0 = maxAbsCorrAll corr0
      val knotsRev0 = [(alpha0, RealArray.vector beta)]

      fun removeAtIdx (idx : int, xs : (int * real) list) : (int * real) list =
        List.filter (fn (j, _) => j <> idx) xs

      fun loop (step : int, actList : (int * real) list, justDropped : bool,
                knotsRev : (real * RealVector.vector) list)
          : (int * real) list * (real * RealVector.vector) list =
        if step >= stepLimit then (actList, knotsRev)
        else
          let
            val corr = computeCorr ()
            val cMaxAll = maxAbsCorrNonIgnored corr
          in
            if cMaxAll <= 1.0e~12 then (actList, knotsRev)
            else
              let
                fun tryEnter (curAct : (int * real) list, needEnter : bool)
                    : ((int * real) list * {aa : real, wARv : RealVector.vector,
                                            uARv : RealVector.vector, actVec : (int * real) vector}) option =
                  if not needEnter then
                    (case curAct of
                       [] => tryEnter (curAct, true)
                     | _ =>
                         (case solveEquiangular curAct of
                            SOME eq => SOME (curAct, eq)
                          | NONE => NONE))
                  else
                    let
                      fun findBest (j, bJ, bAbs) =
                        if j >= p then (bJ, bAbs)
                        else if Array.sub (activeFlag, j) orelse Array.sub (ignoredFlag, j) then
                          findBest (j + 1, bJ, bAbs)
                        else
                          let val av = Real.abs (RealArray.sub (corr, j))
                          in if av > bAbs then findBest (j + 1, j, av) else findBest (j + 1, bJ, bAbs) end
                      val (jBest, bestAbs) = findBest (0, ~1, ~1.0)
                    in
                      if jBest < 0 orelse bestAbs <= 1.0e~12 then
                        (* No inactive variable left; if active set non-empty, finish to OLS *)
                        (case curAct of
                           [] => NONE
                         | _ => Option.map (fn eq => (curAct, eq)) (solveEquiangular curAct))
                      else
                        let
                          val sBest = if RealArray.sub (corr, jBest) >= 0.0 then 1.0 else ~1.0
                          val candAct = curAct @ [(jBest, sBest)]
                        in
                          case solveEquiangular candAct of
                            SOME eq =>
                              (Array.update (activeFlag, jBest, true);
                               SOME (candAct, eq))
                          | NONE =>
                              (* Collinear variable: ignore and try next best *)
                              (Array.update (ignoredFlag, jBest, true);
                               tryEnter (curAct, true))
                        end
                    end
              in
                case tryEnter (actList, not justDropped) of
                  NONE => (actList, knotsRev)
                | SOME (actCur, {aa, wARv, uARv, actVec}) =>
                    let
                      val kAct = Vector.length actVec
                      (* Inner products a = X^T u_A *)
                      val aCorr = RealArray.array (p, 0.0)
                      val () =
                        let
                          fun rLp i =
                            if i >= n then ()
                            else
                              let
                                val ui = RealVector.sub (uARv, i)
                                val base = i * p
                                fun cLp j =
                                  if j >= p then ()
                                  else
                                    (RealArray.update (aCorr, j,
                                       RealArray.sub (aCorr, j) + RealVector.sub (xRv, base + j) * ui);
                                     cLp (j + 1))
                              in cLp 0; rLp (i + 1) end
                        in rLp 0 end

                      (* Active correlation C_hat *)
                      val cMax =
                        let
                          fun actMax (m, mx) =
                            if m >= kAct then mx
                            else
                              let val (colIdx, _) = Vector.sub (actVec, m)
                              in actMax (m + 1, Real.max (mx, Real.abs (RealArray.sub (corr, colIdx)))) end
                        in Real.max (cMaxAll, actMax (0, 0.0)) end

                      val gammaOls = cMax / aa

                      (* Find minimum step gammaAdd until an inactive variable joins *)
                      val hasInactive =
                        let
                          fun anyI j =
                            if j >= p then false
                            else if not (Array.sub (activeFlag, j)) andalso not (Array.sub (ignoredFlag, j)) then true
                            else anyI (j + 1)
                        in anyI 0 end

                      val (gammaAdd, tiedZero) =
                        if not hasInactive orelse kAct >= Int.min (n, p) then (gammaOls, false)
                        else
                          let
                            val denTol = 1.0e~12 * (1.0 + aa)
                            fun scan (j, gBest, zTie) =
                              if j >= p then (gBest, zTie)
                              else if Array.sub (activeFlag, j) orelse Array.sub (ignoredFlag, j) then
                                scan (j + 1, gBest, zTie)
                              else
                                let
                                  val cj = RealArray.sub (corr, j)
                                  val aj = RealArray.sub (aCorr, j)
                                  val d1 = aa - aj
                                  val d2 = aa + aj
                                  val (g1, z1) =
                                    if d1 > denTol then
                                      let val cand = (cMax - cj) / d1
                                      in
                                        if cand >= ~1.0e~13 andalso cand < gBest then
                                          (Real.max (0.0, cand), cand <= 1.0e~13)
                                        else (gBest, zTie)
                                      end
                                    else (gBest, zTie)
                                  val (g2, z2) =
                                    if d2 > denTol then
                                      let val cand = (cMax + cj) / d2
                                      in
                                        if cand >= ~1.0e~13 andalso cand < g1 then
                                          (Real.max (0.0, cand), cand <= 1.0e~13)
                                        else (g1, z1)
                                      end
                                    else (g1, z1)
                                in
                                  scan (j + 1, g2, z2)
                                end
                          in
                            scan (0, gammaOls, false)
                          end

                      (* LASSO sign-crossing check when lassoMode = true *)
                      val (gammaDrop, dropCol) =
                        if not lassoMode then (Real.posInf, ~1)
                        else
                          let
                            fun scanDrop (m, gBest, dCol) =
                              if m >= kAct then (gBest, dCol)
                              else
                                let
                                  val (colIdx, sgn) = Vector.sub (actVec, m)
                                  val bm = RealArray.sub (beta, colIdx)
                                  val dm = sgn * RealVector.sub (wARv, m)
                                in
                                  if Real.abs bm > 1.0e~14 andalso Real.abs dm > 1.0e~15 then
                                    let val g = ~bm / dm
                                    in
                                      if g > 1.0e~14 andalso g < gBest then
                                        scanDrop (m + 1, g, colIdx)
                                      else scanDrop (m + 1, gBest, dCol)
                                    end
                                  else scanDrop (m + 1, gBest, dCol)
                                end
                          in
                            scanDrop (0, Real.posInf, ~1)
                          end
                    in
                      if tiedZero andalso gammaAdd <= 1.0e~13 andalso dropCol < 0 then
                        (* Simultaneous correlation tie: include next tied variable at same alpha *)
                        loop (step, actCur, false, knotsRev)
                      else if lassoMode andalso dropCol >= 0 andalso gammaDrop < gammaAdd then
                        (* LASSO variable drop before next addition *)
                        let
                          fun updW m =
                            if m >= kAct then ()
                            else
                              let
                                val (colIdx, sgn) = Vector.sub (actVec, m)
                                val delta = gammaDrop * sgn * RealVector.sub (wARv, m)
                              in
                                RealArray.update (beta, colIdx, RealArray.sub (beta, colIdx) + delta);
                                updW (m + 1)
                              end
                          val () = updW 0
                          val () = RealArray.update (beta, dropCol, 0.0)
                          val () = Array.update (activeFlag, dropCol, false)
                          val () = recomputeResidual ()
                          val alphaNow = maxAbsCorrAll (computeCorr ())
                          val actNext = removeAtIdx (dropCol, actCur)
                        in
                          loop (step + 1, actNext, true, (alphaNow, RealArray.vector beta) :: knotsRev)
                        end
                      else
                        let
                          val gamma = Real.min (gammaAdd, gammaOls)
                          fun updW m =
                            if m >= kAct then ()
                            else
                              let
                                val (colIdx, sgn) = Vector.sub (actVec, m)
                                val delta = gamma * sgn * RealVector.sub (wARv, m)
                              in
                                RealArray.update (beta, colIdx, RealArray.sub (beta, colIdx) + delta);
                                updW (m + 1)
                              end
                          val () = updW 0
                          val () = recomputeResidual ()
                          val alphaNow = maxAbsCorrAll (computeCorr ())
                          val knotsNext = (alphaNow, RealArray.vector beta) :: knotsRev
                        in
                          if gamma >= gammaOls - 1.0e~13 orelse alphaNow <= 1.0e~12 then
                            (actCur, knotsNext)
                          else
                            loop (step + 1, actCur, false, knotsNext)
                        end
                    end
              end
          end

      val (finalAct, knotsRev) =
        if stepLimit = 0 orelse alpha0 <= 1.0e~12 then ([], knotsRev0)
        else loop (0, [], false, knotsRev0)

      val knots = Vector.fromList (List.rev knotsRev)
      val mKnots = Vector.length knots
      val alphasRv = RealVector.tabulate (mKnots, fn t => #1 (Vector.sub (knots, t)))
      (* Pack coefPath as [p, mKnots] where column t is the coefficient vector at knot t *)
      val pathArr = RealArray.array (p * mKnots, 0.0)
      val () =
        let
          fun tLp t =
            if t >= mKnots then ()
            else
              let
                val bVec = #2 (Vector.sub (knots, t))
                fun jLp j =
                  if j >= p then ()
                  else (RealArray.update (pathArr, j * mKnots + t, RealVector.sub (bVec, j)); jLp (j + 1))
              in jLp 0; tLp (t + 1) end
        in tLp 0 end
    in
      {
        alphas = alphasRv,
        coefPath = Tensor.fromRealVector ([p, mKnots], RealArray.vector pathArr),
        activeOrder = Vector.fromList (List.map #1 finalAct)
      }
    end

  (* ---- 11. Exact SVD Ridge Regression with Effective DF & GCV ---- *)

  fun ridgeFit {
      limits : StatsLimits.t,
      x : Tensor.f64,
      y : Tensor.f64,
      lambda : real,
      fitIntercept : bool
    } : {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real} =
    let
      val () = StatsLimits.validate limits
      val (n, p, xCont, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.ridgeFit x", x)
      val (ny, yCont, yRv) = checkVector1d ("StatsMultivar.ridgeFit y", y)
      val () =
        if n <> ny then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.ridgeFit: x rows (" ^ Int.toString n ^ ") <> y length (" ^ Int.toString ny ^ ")")
        else ()
      val () = checkNonNegReal ("StatsMultivar.ridgeFit lambda", lambda)

      val rN = Real.fromInt n
      val (xWork, yWorkRv, xMeanOpt, yMean) =
        if not fitIntercept then (xCont, yRv, NONE, 0.0)
        else
          let
            val xm = colMeansRv (xRv, n, p)
            val ym =
              let fun lp (i, acc) = if i >= n then acc / rN else lp (i + 1, acc + RealVector.sub (yRv, i))
              in lp (0, 0.0) end
            val xc = centerMatrixRv (xRv, xm, n, p)
            val ycRv = RealVector.tabulate (n, fn i => RealVector.sub (yRv, i) - ym)
          in
            (xc, ycRv, SOME xm, ym)
          end

      val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xWork
      val r = Tensor.size s
      val sRv = Tensor.toRealVector (Tensor.contiguous s)
      val uRv = Tensor.toRealVector (Tensor.contiguous u)   (* [n, r] *)
      val vhRv = Tensor.toRealVector (Tensor.contiguous vh) (* [r, p] *)
      val sMax = if r > 0 then RealVector.sub (sRv, 0) else 0.0
      val pinvTol = Real.fromInt (Int.max (n, p)) * epsMach * sMax

      (* utY[k] = sum_i U[i, k] * yWork[i] *)
      val utY = RealVector.tabulate (r, fn k =>
        let
          fun lp (i, acc) =
            if i >= n then acc
            else lp (i + 1, acc + RealVector.sub (uRv, i * r + k) * RealVector.sub (yWorkRv, i))
        in lp (0, 0.0) end)

      val (filterF, dfEff) =
        let
          val fArr = RealArray.array (r, 0.0)
          fun lp (k, dfAcc) =
            if k >= r then (RealArray.vector fArr, dfAcc)
            else
              let val sk = RealVector.sub (sRv, k)
              in
                if Real.== (lambda, 0.0) then
                  if sk > pinvTol then
                    (RealArray.update (fArr, k, 1.0 / sk); lp (k + 1, dfAcc + 1.0))
                  else
                    (RealArray.update (fArr, k, 0.0); lp (k + 1, dfAcc))
                else
                  let
                    val sk2 = sk * sk
                    val den = sk2 + lambda
                  in
                    RealArray.update (fArr, k, sk / den);
                    lp (k + 1, dfAcc + sk2 / den)
                  end
              end
        in lp (0, 0.0) end

      (* beta[j] = sum_k Vh[k, j] * filterF[k] * utY[k] *)
      val betaRv = RealVector.tabulate (p, fn j =>
        let
          fun lp (k, acc) =
            if k >= r then acc
            else
              lp (k + 1, acc + RealVector.sub (vhRv, k * p + j)
                               * RealVector.sub (filterF, k) * RealVector.sub (utY, k))
        in lp (0, 0.0) end)

      val intercept =
        case xMeanOpt of
          NONE => 0.0
        | SOME xm => yMean - rvDot (xm, betaRv)

      (* Exact RSS = ||y - (intercept + X @ beta)||_2^2 *)
      val rss =
        let
          fun iLp (i, acc) =
            if i >= n then acc
            else
              let
                val base = i * p
                fun pred (j, sAcc) =
                  if j >= p then sAcc
                  else pred (j + 1, sAcc + RealVector.sub (xRv, base + j) * RealVector.sub (betaRv, j))
                val res = RealVector.sub (yRv, i) - (intercept + pred (0, 0.0))
              in iLp (i + 1, acc + res * res) end
        in iLp (0, 0.0) end

      val trH = if fitIntercept then 1.0 + dfEff else dfEff
      val denomGcv = rN - trH
      val gcv =
        if denomGcv <= 1.0e~12 then Real.posInf
        else (rN * rss) / (denomGcv * denomGcv)
      val _ = yCont
    in
      {
        coef = Tensor.fromRealVector ([p], betaRv),
        intercept = intercept,
        dfEff = dfEff,
        gcv = gcv
      }
    end

  (* ---- 11. Extended Nearest Correlation Matrix (`G02AK`, `G02AP`) ---- *)

  type fixed_rank_corr_result = {
    matrix : Tensor.f64,
    factors : Tensor.f64,
    frobError : real,
    iterations : int,
    converged : bool
  }

  fun checkSquareSymTarget (lim : StatsLimits.t, name : string, mat : Tensor.f64)
      : int * RealVector.vector =
    let
      val (n, m) =
        case Tensor.shape mat of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 2-D square matrix")
      val () =
        if n <= 0 orelse m <= 0 then
          StatsError.fail (StatsError.EmptyData, name ^ ": matrix must be non-empty")
        else if n <> m then
          StatsError.fail (StatsError.ShapeMismatch, name ^ ": matrix must be square")
        else if n > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": matrix dimension exceeds maxFeatures")
        else checkByteLimit (lim, name, n, n)
      val mCont = Tensor.contiguous mat
      val mRv = Tensor.toRealVector mCont
      val () =
        if RealVector.all Real.isFinite mRv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": matrix contains non-finite values")
      val symArr = RealArray.array (n * n, 0.0)
      fun iLp i =
        if i >= n then ()
        else
          let
            fun jLp j =
              if j >= n then ()
              else
                let val v = 0.5 * (RealVector.sub (mRv, i * n + j) + RealVector.sub (mRv, j * n + i))
                in RealArray.update (symArr, i * n + j, v); jLp (j + 1) end
          in jLp 0; iLp (i + 1) end
      val () = iLp 0
    in
      (n, RealArray.vector symArr)
    end

  fun nearestCorrelationFixedRank {
    limits : StatsLimits.t,
    matrix : Tensor.f64,
    rank : int,
    strictRank : bool,
    minDiag : real,
    tol : real,
    maxIter : int
  } : fixed_rank_corr_result =
    let
      val () = StatsLimits.validate limits
      val (n, aRv) = checkSquareSymTarget (limits, "StatsMultivar.nearestCorrelationFixedRank", matrix)
      val () =
        if rank < 1 orelse rank > n then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.nearestCorrelationFixedRank: rank must be in [1, n]")
        else ()
      val () = checkNonNegReal ("StatsMultivar.nearestCorrelationFixedRank minDiag", minDiag)
      val () =
        if minDiag >= 1.0 then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.nearestCorrelationFixedRank: minDiag must be < 1.0")
        else ()
      val () = checkPosReal ("StatsMultivar.nearestCorrelationFixedRank tol", tol)
      val () = checkIterLimit (SOME limits, "StatsMultivar.nearestCorrelationFixedRank maxIter", maxIter)

      val rMax = if strictRank then 1.0 else Math.sqrt (1.0 - minDiag)
      val aMat = Tensor.fromRealVector ([n, n], aRv)
      val {values = eigVals, vectors = eigVecs} = symEighDesc aMat
      val aNorm = Real.max (1.0, Math.sqrt (sumSqRv aRv))

      (* Project rows of F [n, rank] onto ball ||f_i|| <= rMax (or sphere = 1 if strictRank). *)
      fun projectRows (fArr : RealArray.array) : unit =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * rank
                fun normSq (c, acc) =
                  if c >= rank then acc
                  else let val v = RealArray.sub (fArr, base + c) in normSq (c + 1, acc + v * v) end
                val nrm = Math.sqrt (normSq (0, 0.0))
              in
                if strictRank then
                  if nrm > 1.0e~15 then
                    let
                      val sc = 1.0 / nrm
                      fun scLp c =
                        if c >= rank then ()
                        else (RealArray.update (fArr, base + c, RealArray.sub (fArr, base + c) * sc); scLp (c + 1))
                    in scLp 0 end
                  else
                    (RealArray.update (fArr, base, 1.0);
                     let fun zLp c = if c >= rank then () else (RealArray.update (fArr, base + c, 0.0); zLp (c + 1))
                     in zLp 1 end)
                else if nrm > rMax then
                  let
                    val sc = rMax / nrm
                    fun scLp c =
                      if c >= rank then ()
                      else (RealArray.update (fArr, base + c, RealArray.sub (fArr, base + c) * sc); scLp (c + 1))
                  in scLp 0 end
                else ();
                rowLp (i + 1)
              end
        in
          rowLp 0
        end

      (* Initialize F from top-k spectral factors of A. *)
      val fCur = RealArray.array (n * rank, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                fun cLp c =
                  if c >= rank then ()
                  else
                    let
                      val lam = Real.max (0.0, RealVector.sub (eigVals, c))
                      val v = RealVector.sub (eigVecs, i * n + c)
                    in
                      RealArray.update (fCur, i * rank + c, Math.sqrt lam * v);
                      cLp (c + 1)
                    end
              in cLp 0; iLp (i + 1) end
        in
          iLp 0;
          projectRows fCur
        end

      (* Objective 0.5 * ||X(F) - A||_F^2 and gradient G = 2 * E * F. *)
      fun evalObjAndGrad (fArr : RealArray.array) : real * RealArray.array =
        let
          val eArr = RealArray.array (n * n, 0.0)
          fun iLp (i, objAcc) =
            if i >= n then objAcc
            else
              let
                val bi = i * rank
                fun jLp (j, oAcc) =
                  if j >= n then oAcc
                  else
                    let
                      val xij =
                        if i = j then 1.0
                        else
                          let
                            val bj = j * rank
                            fun dot (c, s) =
                              if c >= rank then s
                              else dot (c + 1, s + RealArray.sub (fArr, bi + c) * RealArray.sub (fArr, bj + c))
                          in dot (0, 0.0) end
                      val diff = xij - RealVector.sub (aRv, i * n + j)
                      val eVal = if i = j andalso not strictRank then 0.0 else diff
                    in
                      RealArray.update (eArr, i * n + j, eVal);
                      jLp (j + 1, oAcc + diff * diff)
                    end
              in iLp (i + 1, jLp (0, objAcc)) end
          val sqErr = iLp (0, 0.0)
          val gArr = RealArray.array (n * rank, 0.0)
          fun giLp i =
            if i >= n then ()
            else
              let
                val ei = i * n
                val bi = i * rank
                fun cLp c =
                  if c >= rank then ()
                  else
                    let
                      fun kLp (k, acc) =
                        if k >= n then acc
                        else kLp (k + 1, acc + RealArray.sub (eArr, ei + k) * RealArray.sub (fArr, k * rank + c))
                    in
                      RealArray.update (gArr, bi + c, 2.0 * kLp (0, 0.0));
                      cLp (c + 1)
                    end
              in cLp 0; giLp (i + 1) end
          val () = giLp 0
        in
          (0.5 * sqErr, gArr)
        end

      fun copyArr (src : RealArray.array, dst : RealArray.array) : unit =
        let
          val len = RealArray.length src
          fun lp i = if i >= len then () else (RealArray.update (dst, i, RealArray.sub (src, i)); lp (i + 1))
        in lp 0 end

      (* Spectral Projected Gradient (Borsdorf-Higham-Raydan 2010) with GLL non-monotone line search. *)
      val mHist = 10
      val histArr = RealArray.array (mHist, 0.0)
      val (f0, gCur0) = evalObjAndGrad fCur
      val () =
        let fun lp i = if i >= mHist then () else (RealArray.update (histArr, i, f0); lp (i + 1))
        in lp 0 end

      val fTrial = RealArray.array (n * rank, 0.0)
      val dArr = RealArray.array (n * rank, 0.0)
      val sArr = RealArray.array (n * rank, 0.0)
      val yArr = RealArray.array (n * rank, 0.0)

      fun spgLoop (iter : int, fVal : real, gCur : RealArray.array, alpha : real) : int * bool =
        let
          val len = n * rank
          (* Projected gradient norm ||P(F - G) - F||_F *)
          val () =
            let fun lp i = if i >= len then () else (RealArray.update (fTrial, i, RealArray.sub (fCur, i) - RealArray.sub (gCur, i)); lp (i + 1))
            in lp 0; projectRows fTrial end
          val pgNorm =
            let
              fun lp (i, acc) =
                if i >= len then Math.sqrt acc
                else let val d = RealArray.sub (fTrial, i) - RealArray.sub (fCur, i) in lp (i + 1, acc + d * d) end
            in lp (0, 0.0) end
        in
          if pgNorm <= tol * aNorm then (iter, true)
          else if iter >= maxIter then (iter, false)
          else
            let
              (* Search direction d = P(F - alpha * G) - F *)
              val () =
                let fun lp i = if i >= len then () else (RealArray.update (fTrial, i, RealArray.sub (fCur, i) - alpha * RealArray.sub (gCur, i)); lp (i + 1))
                in lp 0; projectRows fTrial end
              val gTd =
                let
                  fun lp (i, acc) =
                    if i >= len then acc
                    else
                      let val di = RealArray.sub (fTrial, i) - RealArray.sub (fCur, i)
                      in RealArray.update (dArr, i, di); lp (i + 1, acc + RealArray.sub (gCur, i) * di) end
                in lp (0, 0.0) end
              val fMax =
                let fun lp (i, mx) = if i >= mHist then mx else lp (i + 1, Real.max (mx, RealArray.sub (histArr, i)))
                in lp (0, RealArray.sub (histArr, 0)) end
              fun lineSearch (step : real, lsIter : int) : real * real * RealArray.array =
                let
                  val () =
                    let fun lp i = if i >= len then () else (RealArray.update (fTrial, i, RealArray.sub (fCur, i) + step * RealArray.sub (dArr, i)); lp (i + 1))
                    in lp 0; projectRows fTrial end
                  val (fNew, gNew) = evalObjAndGrad fTrial
                in
                  if fNew <= fMax + 1.0e~4 * step * gTd orelse lsIter >= 20 orelse step < 1.0e~12 then
                    (step, fNew, gNew)
                  else
                    lineSearch (0.5 * step, lsIter + 1)
                end
              val (_, fNew, gNew) = lineSearch (1.0, 0)
              val () =
                let
                  fun lp i =
                    if i >= len then ()
                    else (
                      RealArray.update (sArr, i, RealArray.sub (fTrial, i) - RealArray.sub (fCur, i));
                      RealArray.update (yArr, i, RealArray.sub (gNew, i) - RealArray.sub (gCur, i));
                      lp (i + 1)
                    )
                in lp 0 end
              val sTs = arrDot (sArr, sArr)
              val sTy = arrDot (sArr, yArr)
              val alphaNext =
                if sTy <= 1.0e~14 then 1.0
                else clamp (sTs / sTy, 1.0e~8, 1.0e8)
              val () = copyArr (fTrial, fCur)
              val () = RealArray.update (histArr, (iter + 1) mod mHist, fNew)
            in
              if Math.sqrt sTs <= tol * 1.0e~3 * aNorm andalso Real.abs (fVal - fNew) <= tol * tol * aNorm * aNorm then
                (iter + 1, true)
              else
                spgLoop (iter + 1, fNew, gNew, alphaNext)
            end
        end

      val (iters, conv) = spgLoop (0, f0, gCur0, 1.0)
      val fVec = RealArray.vector fCur
      val xArr = RealArray.array (n * n, 0.0)
      val sqErrFinal =
        let
          fun iLp (i, acc) =
            if i >= n then acc
            else
              let
                val bi = i * rank
                fun jLp (j, aAcc) =
                  if j >= n then aAcc
                  else
                    let
                      val v =
                        if i = j then 1.0
                        else
                          let
                            val bj = j * rank
                            fun dot (c, s) =
                              if c >= rank then s
                              else dot (c + 1, s + RealVector.sub (fVec, bi + c) * RealVector.sub (fVec, bj + c))
                          in dot (0, 0.0) end
                      val d = v - RealVector.sub (aRv, i * n + j)
                    in
                      RealArray.update (xArr, i * n + j, v);
                      jLp (j + 1, aAcc + d * d)
                    end
              in iLp (i + 1, jLp (0, acc)) end
        in iLp (0, 0.0) end
    in
      {
        matrix = Tensor.fromRealVector ([n, n], RealArray.vector xArr),
        factors = Tensor.fromRealVector ([n, rank], fVec),
        frobError = Math.sqrt sqErrFinal,
        iterations = iters,
        converged = conv
      }
    end

  fun nearestCorrelationTarget {
    limits : StatsLimits.t,
    matrix : Tensor.f64,
    fixedMask : Tensor.mask,
    minEigenvalue : real,
    tol : real,
    maxIter : int
  } : nearest_corr_result =
    let
      val () = StatsLimits.validate limits
      val (n, aRv) = checkSquareSymTarget (limits, "StatsMultivar.nearestCorrelationTarget", matrix)
      val () =
        case Tensor.shape fixedMask of
          [r, c] =>
            if r = n andalso c = n then ()
            else StatsError.fail (StatsError.ShapeMismatch,
              "StatsMultivar.nearestCorrelationTarget: fixedMask shape must match matrix")
        | _ => StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.nearestCorrelationTarget: fixedMask must be 2-D")
      val () = checkNonNegReal ("StatsMultivar.nearestCorrelationTarget minEigenvalue", minEigenvalue)
      val () =
        if minEigenvalue >= 1.0 then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.nearestCorrelationTarget: minEigenvalue must be < 1.0")
        else ()
      val () = checkPosReal ("StatsMultivar.nearestCorrelationTarget tol", tol)
      val () = checkIterLimit (SOME limits, "StatsMultivar.nearestCorrelationTarget maxIter", maxIter)

      val maskVec = Tensor.toVector (Tensor.contiguous fixedMask)
      val fixedArr = Array.array (n * n, false)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                fun jLp j =
                  if j >= n then ()
                  else
                    let
                      val isF = (i = j) orelse Vector.sub (maskVec, i * n + j) orelse Vector.sub (maskVec, j * n + i)
                    in
                      Array.update (fixedArr, i * n + j, isF);
                      if isF andalso i <> j andalso Real.abs (RealVector.sub (aRv, i * n + j)) > 1.0 then
                        StatsError.fail (StatsError.InvalidInput,
                          "StatsMultivar.nearestCorrelationTarget: fixed off-diagonal entry outside [-1, 1]")
                      else ();
                      jLp (j + 1)
                    end
              in jLp 0; iLp (i + 1) end
        in iLp 0 end

      (* Build target values (1.0 on diagonal, symmetrized A on fixed off-diagonals). *)
      val targetRv = RealVector.tabulate (n * n, fn idx =>
        let val i = idx div n val j = idx mod n
        in if i = j then 1.0 else RealVector.sub (aRv, idx) end)

      (* Collect constraint indices: first n are diagonals (i,i), rest are fixed upper-triangle (i < j). *)
      val offPairsList =
        let
          fun iLp (i, acc) =
            if i >= n then List.rev acc
            else
              let
                fun jLp (j, a) =
                  if j >= n then a
                  else if Array.sub (fixedArr, i * n + j) then jLp (j + 1, (i, j) :: a)
                  else jLp (j + 1, a)
              in iLp (i + 1, jLp (i + 1, acc)) end
        in iLp (0, []) end
      val offPairs = Vector.fromList offPairsList
      val nOff = Vector.length offPairs
      val m = n + nOff

      val bShiftRv = RealVector.tabulate (n * n, fn idx =>
        let val i = idx div n val j = idx mod n
        in RealVector.sub (aRv, idx) - (if i = j then minEigenvalue else 0.0) end)

      fun projPsd (y : RealVector.vector) : Tensor.f64 * RealVector.vector =
        let
          val matArr = RealArray.array (n * n, 0.0)
          val () =
            let fun lp idx = if idx >= n * n then () else (RealArray.update (matArr, idx, RealVector.sub (bShiftRv, idx)); lp (idx + 1))
            in lp 0 end
          val () =
            let fun lp i = if i >= n then () else (RealArray.update (matArr, i * n + i, RealArray.sub (matArr, i * n + i) + RealVector.sub (y, i)); lp (i + 1))
            in lp 0 end
          val () =
            let
              fun lp k =
                if k >= nOff then ()
                else
                  let
                    val (i, j) = Vector.sub (offPairs, k)
                    val yk = RealVector.sub (y, n + k)
                  in
                    RealArray.update (matArr, i * n + j, RealArray.sub (matArr, i * n + j) + yk);
                    RealArray.update (matArr, j * n + i, RealArray.sub (matArr, j * n + i) + yk);
                    lp (k + 1)
                  end
            in lp 0 end
          val symT = Tensor.fromRealVector ([n, n], RealArray.vector matArr)
          val {values = vals, vectors = vecs} = symEighDesc symT
          val zArr = RealArray.array (n * n, 0.0)
          fun kLp k =
            if k >= n then ()
            else
              let val lam = RealVector.sub (vals, k)
              in
                if lam <= 0.0 then ()
                else
                  let
                    fun iLp i =
                      if i >= n then ()
                      else
                        let
                          val vi = RealVector.sub (vecs, i * n + k) * lam
                          fun jLp j =
                            if j >= n then ()
                            else
                              let val cur = RealArray.sub (zArr, i * n + j)
                              in
                                RealArray.update (zArr, i * n + j, cur + vi * RealVector.sub (vecs, j * n + k));
                                jLp (j + 1)
                              end
                        in jLp 0; iLp (i + 1) end
                  in iLp 0; kLp (k + 1) end
              end
          val () = kLp 0
          val zRv = RealArray.vector zArr
        in
          (Tensor.fromRealVector ([n, n], zRv), zRv)
        end

      fun dualObj (y : RealVector.vector) : real =
        let
          val (_, zRv) = projPsd y
          val halfNormSq = 0.5 * sumSqRv zRv
          val linDiag =
            let
              fun lp (i, acc) =
                if i >= n then acc
                else lp (i + 1, acc + RealVector.sub (y, i) * (1.0 - minEigenvalue))
            in lp (0, 0.0) end
          val linOff =
            let
              fun lp (k, acc) =
                if k >= nOff then acc
                else
                  let val (i, j) = Vector.sub (offPairs, k)
                  in lp (k + 1, acc + 2.0 * RealVector.sub (y, n + k) * RealVector.sub (targetRv, i * n + j)) end
            in lp (0, 0.0) end
        in
          halfNormSq - linDiag - linOff
        end

      fun dualGrad (y : RealVector.vector) : RealVector.vector =
        let
          val (_, zRv) = projPsd y
          val gArr = RealArray.array (m, 0.0)
          val () =
            let fun lp i = if i >= n then () else (RealArray.update (gArr, i, RealVector.sub (zRv, i * n + i) - (1.0 - minEigenvalue)); lp (i + 1))
            in lp 0 end
          val () =
            let
              fun lp k =
                if k >= nOff then ()
                else
                  let val (i, j) = Vector.sub (offPairs, k)
                  in RealArray.update (gArr, n + k, 2.0 * (RealVector.sub (zRv, i * n + j) - RealVector.sub (targetRv, i * n + j))); lp (k + 1) end
            in lp 0 end
        in
          RealArray.vector gArr
        end

      val optRes =
        Optimize.lbfgs {
          objective = dualObj,
          grad = dualGrad,
          initial = RealVector.tabulate (m, fn _ => 0.0),
          historySize = Int.min (20, Int.max (5, m)),
          gradTol = tol * 0.1,
          stepTol = 1.0e~14,
          maxIter = maxIter
        }
        handle MathError.Error _ =>
          {params = RealVector.tabulate (m, fn _ => 0.0), objective = 0.0, iterations = maxIter, converged = false}

      val (_, zRv0) = projPsd (#params optRes)
      val xInit = RealVector.tabulate (n * n, fn idx =>
        let val i = idx div n val j = idx mod n
        in RealVector.sub (zRv0, idx) + (if i = j then minEigenvalue else 0.0) end)

      fun maxConstraintErr (xRv : RealVector.vector) : real =
        let
          fun lp (idx, mx) =
            if idx >= n * n then mx
            else if Array.sub (fixedArr, idx) then
              lp (idx + 1, Real.max (mx, Real.abs (RealVector.sub (xRv, idx) - RealVector.sub (targetRv, idx))))
            else lp (idx + 1, mx)
        in lp (0, 0.0) end

      val err0 = maxConstraintErr xInit

      (* If dual L-BFGS did not hit tol directly, polish with Dykstra alternating projections. *)
      val (xFinalRv, itersFinal, convFinal) =
        if err0 <= tol then (xInit, #iterations optRes, true)
        else
          let
            val yArr = RealArray.array (n * n, 0.0)
            val dS = RealArray.array (n * n, 0.0)
            val () =
              let fun lp idx = if idx >= n * n then () else (RealArray.update (yArr, idx, RealVector.sub (aRv, idx)); lp (idx + 1))
              in lp 0 end
            fun dykstra (it : int) : RealVector.vector * int * bool =
              if it >= maxIter then
                let val cur = RealArray.vector yArr
                in (cur, #iterations optRes + it, maxConstraintErr cur <= tol * 10.0) end
              else
                let
                  val rRv = RealVector.tabulate (n * n, fn idx => RealArray.sub (yArr, idx) - RealArray.sub (dS, idx))
                  val {values = vals, vectors = vecs} = symEighDesc (Tensor.fromRealVector ([n, n], rRv))
                  val xArr = RealArray.array (n * n, 0.0)
                  val () =
                    let
                      fun kLp k =
                        if k >= n then ()
                        else
                          let val lam = Real.max (minEigenvalue, RealVector.sub (vals, k))
                          in
                            let
                              fun iLp i =
                                if i >= n then ()
                                else
                                  let
                                    val vi = RealVector.sub (vecs, i * n + k) * lam
                                    fun jLp j =
                                      if j >= n then ()
                                      else (RealArray.update (xArr, i * n + j, RealArray.sub (xArr, i * n + j) + vi * RealVector.sub (vecs, j * n + k)); jLp (j + 1))
                                  in jLp 0; iLp (i + 1) end
                            in iLp 0; kLp (k + 1) end
                          end
                    in kLp 0 end
                  val () =
                    let
                      fun lp idx =
                        if idx >= n * n then ()
                        else (
                          RealArray.update (dS, idx, RealArray.sub (xArr, idx) - RealVector.sub (rRv, idx));
                          if Array.sub (fixedArr, idx) then
                            RealArray.update (yArr, idx, RealVector.sub (targetRv, idx))
                          else
                            RealArray.update (yArr, idx, RealArray.sub (xArr, idx));
                          lp (idx + 1)
                        )
                    in lp 0 end
                  val xSnap = RealArray.vector xArr
                in
                  if maxConstraintErr xSnap <= tol then (xSnap, #iterations optRes + it + 1, true)
                  else dykstra (it + 1)
                end
            val (dykRv, dykIters, dykConv) = dykstra 0
          in
            if maxConstraintErr dykRv < err0 then (dykRv, dykIters, dykConv)
            else (xInit, #iterations optRes, err0 <= tol * 10.0)
          end

      val () =
        if not convFinal andalso maxConstraintErr xFinalRv > 1.0e~2 then
          StatsError.fail (StatsError.InvalidInput,
            "StatsMultivar.nearestCorrelationTarget: fixed target constraints are infeasible under PSD/minEigenvalue")
        else ()

      val frobErr =
        let
          fun lp (idx, acc) =
            if idx >= n * n then Math.sqrt acc
            else let val d = RealVector.sub (xFinalRv, idx) - RealVector.sub (aRv, idx) in lp (idx + 1, acc + d * d) end
        in lp (0, 0.0) end
    in
      {
        matrix = Tensor.fromRealVector ([n, n], xFinalRv),
        frobError = frobErr,
        iterations = itersFinal,
        converged = convFinal
      }
    end

  (* ---- 12. Partial Correlation & Fast-MCD Robust Covariance (`G02`) ---- *)

  type partial_corr_result = {
    partialCorr : Tensor.f64,
    tStats : Tensor.f64,
    pValues : Tensor.f64,
    df : int
  }

  fun partialCorrelation {limits : StatsLimits.t, data : Tensor.f64} : partial_corr_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.partialCorrelation", data)
      val () =
        if p < 2 then
          StatsError.fail (StatsError.InvalidInput, "StatsMultivar.partialCorrelation: requires at least 2 variables")
        else if n <= p + 1 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.partialCorrelation: requires n > p + 1 observations")
        else ()
      val xm = colMeansRv (xRv, n, p)
      val xc = centerMatrixRv (xRv, xm, n, p)
      val cov = Blas.gemm {
        transA = Blas.Trans, transB = Blas.NoTrans,
        alpha = 1.0 / Real.fromInt (n - 1), a = xc, b = xc, beta = 0.0, c = NONE
      }
      val prec =
        let val chol = Lapack.cholesky {uplo = Lapack.Lower} cov
        in Lapack.choleskyInv {uplo = Lapack.Lower} chol end
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.SingularMatrix,
            "StatsMultivar.partialCorrelation: sample covariance matrix is singular")
      val precRv = Tensor.toRealVector (Tensor.contiguous prec)
      val df = n - p
      val dfR = Real.fromInt df
      val tDist = Dist.StudentT {df = dfR}
      val pcorArr = RealArray.array (p * p, 0.0)
      val tArr = RealArray.array (p * p, 0.0)
      val pvArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun iLp i =
            if i >= p then ()
            else
              let
                val wii = RealVector.sub (precRv, i * p + i)
                fun jLp j =
                  if j >= p then ()
                  else if i = j then (
                    RealArray.update (pcorArr, i * p + j, 1.0);
                    RealArray.update (tArr, i * p + j, 0.0);
                    RealArray.update (pvArr, i * p + j, 0.0);
                    jLp (j + 1)
                  ) else
                    let
                      val wjj = RealVector.sub (precRv, j * p + j)
                      val wij = RealVector.sub (precRv, i * p + j)
                      val r = clamp (~wij / Math.sqrt (Real.max (1.0e~300, wii * wjj)), ~1.0, 1.0)
                      val denom = Real.max (1.0e~300, 1.0 - r * r)
                      val tVal =
                        if Real.abs r >= 1.0 - 1.0e~15 then (if r >= 0.0 then Real.posInf else Real.negInf)
                        else r * Math.sqrt (dfR / denom)
                      val pv =
                        if not (Real.isFinite tVal) then 0.0
                        else clamp (2.0 * Dist.sf tDist (Real.abs tVal), 0.0, 1.0)
                    in
                      RealArray.update (pcorArr, i * p + j, r);
                      RealArray.update (tArr, i * p + j, tVal);
                      RealArray.update (pvArr, i * p + j, pv);
                      jLp (j + 1)
                    end
              in jLp 0; iLp (i + 1) end
        in iLp 0 end
    in
      {
        partialCorr = Tensor.fromRealVector ([p, p], RealArray.vector pcorArr),
        tStats = Tensor.fromRealVector ([p, p], RealArray.vector tArr),
        pValues = Tensor.fromRealVector ([p, p], RealArray.vector pvArr),
        df = df
      }
    end

  fun partialCorrPair {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, z : Tensor.f64}
      : {r : real, tStat : real, df : int, pValue : real} =
    let
      val () = StatsLimits.validate limits
      val (nx, _, xRv) = checkVector1d ("StatsMultivar.partialCorrPair x", x)
      val (ny, _, yRv) = checkVector1d ("StatsMultivar.partialCorrPair y", y)
      val (nz, kz, _, zRv) = checkMatrix2d (SOME limits, "StatsMultivar.partialCorrPair z", z)
      val () =
        if nx <> ny orelse nx <> nz then
          StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.partialCorrPair: x, y, and z must have identical observation counts")
        else if nx <= kz + 2 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.partialCorrPair: requires n > k + 2 observations")
        else ()
      val pDes = kz + 1
      val zAug = Tensor.fromRealVector ([nx, pDes], RealVector.tabulate (nx * pDes, fn idx =>
        let val i = idx div pDes val j = idx mod pDes
        in if j = 0 then 1.0 else RealVector.sub (zRv, i * kz + (j - 1)) end))
      val xyMat = Tensor.fromRealVector ([nx, 2], RealVector.tabulate (nx * 2, fn idx =>
        let val i = idx div 2 val c = idx mod 2
        in if c = 0 then RealVector.sub (xRv, i) else RealVector.sub (yRv, i) end))
      val {solution = coefs, ...} = Lapack.lstsq {rcond = NONE} (zAug, xyMat)
      val fitted = gemmNN (zAug, coefs)
      val resid = Tensor.sub (xyMat, fitted)
      val resRv = Tensor.toRealVector (Tensor.contiguous resid)
      val (sxx, syy, sxy) =
        let
          fun lp (i, xx, yy, xy) =
            if i >= nx then (xx, yy, xy)
            else
              let
                val rx = RealVector.sub (resRv, 2 * i)
                val ry = RealVector.sub (resRv, 2 * i + 1)
              in lp (i + 1, xx + rx * rx, yy + ry * ry, xy + rx * ry) end
        in lp (0, 0.0, 0.0, 0.0) end
      val () =
        if sxx <= 1.0e~24 orelse syy <= 1.0e~24 then
          StatsError.fail (StatsError.InvalidInput,
            "StatsMultivar.partialCorrPair: zero residual variance after conditioning on z")
        else ()
      val r = clamp (sxy / Math.sqrt (sxx * syy), ~1.0, 1.0)
      val df = nx - 2 - kz
      val dfR = Real.fromInt df
      val tStat =
        if Real.abs r >= 1.0 - 1.0e~15 then (if r >= 0.0 then Real.posInf else Real.negInf)
        else r * Math.sqrt (dfR / (1.0 - r * r))
      val pValue =
        if not (Real.isFinite tStat) then 0.0
        else clamp (2.0 * Dist.sf (Dist.StudentT {df = dfR}) (Real.abs tStat), 0.0, 1.0)
    in
      {r = r, tStat = tStat, df = df, pValue = pValue}
    end

  type mcd_result = {
    location : Tensor.f64,
    covariance : Tensor.f64,
    correlation : Tensor.f64,
    mahalanobis : Tensor.f64,
    inlierMask : bool vector,
    supportSize : int,
    rawLogDet : real,
    rng : Random.gen
  }

  fun mcdRobustCov {
    limits : StatsLimits.t,
    data : Tensor.f64,
    alpha : real,
    nTrials : int,
    rng : Random.gen
  } : mcd_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.mcdRobustCov", data)
      val () = checkFiniteReal ("StatsMultivar.mcdRobustCov alpha", alpha)
      val () =
        if alpha < 0.5 orelse alpha > 1.0 then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.mcdRobustCov: alpha must lie in [0.5, 1.0]")
        else if n <= 2 * p then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.mcdRobustCov: requires n > 2 * p observations")
        else ()
      val () = checkIterLimit (SOME limits, "StatsMultivar.mcdRobustCov nTrials", nTrials)

      val hMin = (n + p + 1) div 2
      val h =
        if Real.>= (alpha, 1.0) then n
        else Int.max (hMin, Int.min (n, hMin + Real.floor ((2.0 * alpha - 1.0) * Real.fromInt (n - hMin))))

      (* Mean & covariance of a subset of indices (with denominator |S| - 1). *)
      fun subsetMeanCov (idxs : int vector) : RealVector.vector * Tensor.f64 =
        let
          val m = Vector.length idxs
          val rm = Real.fromInt m
          val muArr = RealArray.array (p, 0.0)
          val () =
            let
              fun kLp k =
                if k >= m then ()
                else
                  let
                    val row = Vector.sub (idxs, k) * p
                    fun jLp j =
                      if j >= p then ()
                      else (RealArray.update (muArr, j, RealArray.sub (muArr, j) + RealVector.sub (xRv, row + j)); jLp (j + 1))
                  in jLp 0; kLp (k + 1) end
            in
              kLp 0;
              let fun dLp j = if j >= p then () else (RealArray.update (muArr, j, RealArray.sub (muArr, j) / rm); dLp (j + 1))
              in dLp 0 end
            end
          val muRv = RealArray.vector muArr
          val covArr = RealArray.array (p * p, 0.0)
          val invDen = 1.0 / Real.fromInt (Int.max (1, m - 1))
          val () =
            let
              fun kLp k =
                if k >= m then ()
                else
                  let
                    val row = Vector.sub (idxs, k) * p
                    fun aLp a =
                      if a >= p then ()
                      else
                        let
                          val da = RealVector.sub (xRv, row + a) - RealVector.sub (muRv, a)
                          fun bLp b =
                            if b > a then ()
                            else
                              let val db = RealVector.sub (xRv, row + b) - RealVector.sub (muRv, b)
                              in RealArray.update (covArr, a * p + b, RealArray.sub (covArr, a * p + b) + da * db); bLp (b + 1) end
                        in bLp 0; aLp (a + 1) end
                  in aLp 0; kLp (k + 1) end
              val () = kLp 0
              fun symA a =
                if a >= p then ()
                else
                  let
                    fun symB b =
                      if b > a then ()
                      else
                        let val v = RealArray.sub (covArr, a * p + b) * invDen
                        in RealArray.update (covArr, a * p + b, v); RealArray.update (covArr, b * p + a, v); symB (b + 1) end
                  in symB 0; symA (a + 1) end
            in symA 0 end
        in
          (muRv, Tensor.fromRealVector ([p, p], RealArray.vector covArr))
        end

      (* Compute squared Mahalanobis distances & log-determinant via Cholesky. *)
      fun mahalSqAndLogDet (muRv : RealVector.vector, covT : Tensor.f64)
          : (RealVector.vector * real) option =
        let
          val chol = Lapack.cholesky {uplo = Lapack.Lower} covT
          val cholRv = Tensor.toRealVector (Tensor.contiguous chol)
          val logDet =
            let
              fun lp (j, acc) =
                if j >= p then 2.0 * acc
                else lp (j + 1, acc + Math.ln (RealVector.sub (cholRv, j * p + j)))
            in lp (0, 0.0) end
          val diffMat = Tensor.fromRealVector ([p, n], RealVector.tabulate (p * n, fn idx =>
            let val j = idx div n val i = idx mod n
            in RealVector.sub (xRv, i * p + j) - RealVector.sub (muRv, j) end))
          val solved = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (chol, diffMat)
          val sRv = Tensor.toRealVector (Tensor.contiguous solved)
          val d2 = RealVector.tabulate (n, fn i =>
            let
              fun lp (j, acc) =
                if j >= p then acc
                else let val v = RealVector.sub (sRv, j * n + i) in lp (j + 1, acc + v * v) end
            in lp (0, 0.0) end)
        in
          if Real.isFinite logDet then SOME (d2, logDet) else NONE
        end
        handle TensorError.TensorError _ => NONE

      fun smallestH (d2 : RealVector.vector) : int vector =
        let
          val arr = Array.tabulate (n, fn i => (RealVector.sub (d2, i), i))
          val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
            case Real.compare (a, b) of EQUAL => Int.compare (ia, ib) | ord => ord) arr
        in
          Vector.tabulate (h, fn k => #2 (Array.sub (arr, k)))
        end

      fun cSteps (idxs : int vector, maxSteps : int, prevLogDet : real) : (int vector * real) option =
        let
          val (mu, cov) = subsetMeanCov idxs
        in
          case mahalSqAndLogDet (mu, cov) of
            NONE => NONE
          | SOME (d2, ld) =>
              if maxSteps <= 0 orelse Real.abs (ld - prevLogDet) <= 1.0e~10 then
                SOME (idxs, ld)
              else
                cSteps (smallestH d2, maxSteps - 1, ld)
        end

      (* Draw random elemental subset of size p + 1 without replacement. *)
      fun sampleSubset (sz : int, g : Random.gen) : int vector * Random.gen =
        let
          val pool = Array.tabulate (n, fn i => i)
          fun draw (k, curG) =
            if k >= sz then curG
            else
              let
                val (jOff, g') = Random.int (0, n - k - 1) curG
                val j = k + jOff
                val tmp = Array.sub (pool, k)
              in
                Array.update (pool, k, Array.sub (pool, j));
                Array.update (pool, j, tmp);
                draw (k + 1, g')
              end
          val gFin = draw (0, g)
        in
          (Vector.tabulate (sz, fn k => Array.sub (pool, k)), gFin)
        end

      val (bestSubOpt, rngFin) =
        let
          fun trialLp (t : int, best : (int vector * real) option, g : Random.gen) =
            if t >= nTrials then (best, g)
            else
              let
                val (elem, g1) = sampleSubset (p + 1, g)
                val (mu0, cov0) = subsetMeanCov elem
                val candOpt =
                  case mahalSqAndLogDet (mu0, cov0) of
                    NONE => NONE
                  | SOME (d2, _) => cSteps (smallestH d2, 25, Real.posInf)
                val best' =
                  case (candOpt, best) of
                    (NONE, _) => best
                  | (SOME c, NONE) => SOME c
                  | (SOME (s1, ld1), SOME (s2, ld2)) => if ld1 < ld2 then SOME (s1, ld1) else SOME (s2, ld2)
              in
                trialLp (t + 1, best', g1)
              end
        in
          trialLp (0, NONE, rng)
        end

      val (bestIdxs, rawLd) =
        case bestSubOpt of
          SOME pair => pair
        | NONE =>
            StatsError.fail (StatsError.SingularMatrix,
              "StatsMultivar.mcdRobustCov: all elemental subsets were singular")

      val (rawMu, rawCov) = subsetMeanCov bestIdxs
      val fracH = Real.fromInt h / Real.fromInt n
      val qChiP = Dist.quantile (Dist.ChiSquare {df = Real.fromInt p}) fracH
      val cFactor =
        if h >= n then 1.0
        else fracH / Real.max (1.0e~12, Dist.cdf (Dist.ChiSquare {df = Real.fromInt (p + 2)}) qChiP)
      val rawCovScaled = Tensor.mul (rawCov, Tensor.scalar TensorDtype.f64 cFactor)

      (* Reweighting step at 0.975 chi-square cutoff. *)
      val cutoff = Dist.quantile (Dist.ChiSquare {df = Real.fromInt p}) 0.975
      val (rawD2, _) =
        case mahalSqAndLogDet (rawMu, rawCovScaled) of
          SOME v => v
        | NONE =>
            StatsError.fail (StatsError.SingularMatrix,
              "StatsMultivar.mcdRobustCov: scaled MCD covariance is singular")
      val inlierArr = Array.tabulate (n, fn i => RealVector.sub (rawD2, i) <= cutoff)
      val inlierList =
        let fun lp (i, acc) = if i >= n then List.rev acc else lp (i + 1, if Array.sub (inlierArr, i) then i :: acc else acc)
        in lp (0, []) end
      val (finMu, finCov) =
        if List.length inlierList <= p then (rawMu, rawCovScaled)
        else
          let
            val (rwMu, rwCov) = subsetMeanCov (Vector.fromList inlierList)
            val rwFactor = 0.975 / Real.max (1.0e~12, Dist.cdf (Dist.ChiSquare {df = Real.fromInt (p + 2)}) cutoff)
            val rwScaled = Tensor.mul (rwCov, Tensor.scalar TensorDtype.f64 rwFactor)
          in
            case mahalSqAndLogDet (rwMu, rwScaled) of
              SOME _ => (rwMu, rwScaled)
            | NONE => (rawMu, rawCovScaled)
          end
      val (finD2, _) =
        case mahalSqAndLogDet (finMu, finCov) of
          SOME v => v
        | NONE => (rawD2, rawLd)
      val finCovRv = Tensor.toRealVector (Tensor.contiguous finCov)
      val finCorrRv = RealVector.tabulate (p * p, fn idx =>
        let
          val i = idx div p
          val j = idx mod p
        in
          if i = j then 1.0
          else
            let
              val si = Math.sqrt (Real.max (1.0e~300, RealVector.sub (finCovRv, i * p + i)))
              val sj = Math.sqrt (Real.max (1.0e~300, RealVector.sub (finCovRv, j * p + j)))
            in clamp (RealVector.sub (finCovRv, idx) / (si * sj), ~1.0, 1.0) end
        end)
    in
      {
        location = Tensor.fromRealVector ([p], finMu),
        covariance = finCov,
        correlation = Tensor.fromRealVector ([p, p], finCorrRv),
        mahalanobis = Tensor.fromRealVector ([n], RealVector.map Math.sqrt finD2),
        inlierMask = Array.vector inlierArr,
        supportSize = h,
        rawLogDet = rawLd,
        rng = rngFin
      }
    end

  (* ---- 13. MANOVA, Hotelling T^2 & Box's M (`G03`) ---- *)

  type manova_stat = {
    statistic : real,
    fStat : real,
    df1 : real,
    df2 : real,
    pValue : real
  }

  type manova_result = {
    wilks : manova_stat,
    pillai : manova_stat,
    hotellingLawley : manova_stat,
    roy : manova_stat,
    eigenvalues : Tensor.f64,
    hMatrix : Tensor.f64,
    eMatrix : Tensor.f64,
    dfHyp : int,
    dfErr : int,
    groupLabels : Tensor.i64
  }

  fun partitionGroups (name : string, n : int, groups : Tensor.i64)
      : Int64.int vector * int vector vector =
    let
      val ng =
        case Tensor.shape groups of
          [m] => m
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": groups must be 1-D vector")
      val () =
        if ng <> n then
          StatsError.fail (StatsError.ShapeMismatch, name ^ ": groups length must match data rows")
        else ()
      val gVec = Tensor.toVector (Tensor.contiguous groups)
      val pairs = Array.tabulate (n, fn i => (Vector.sub (gVec, i), i))
      val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
        case Int64.compare (a, b) of EQUAL => Int.compare (ia, ib) | ord => ord) pairs
      fun collect (i, labelsAcc, bucketsAcc) =
        if i >= n then (Vector.fromList (List.rev labelsAcc), Vector.fromList (List.rev bucketsAcc))
        else
          let
            val lbl = #1 (Array.sub (pairs, i))
            fun scan (j, cur) =
              if j < n andalso #1 (Array.sub (pairs, j)) = lbl then
                scan (j + 1, #2 (Array.sub (pairs, j)) :: cur)
              else (j, Vector.fromList (List.rev cur))
            val (nextI, bucket) = scan (i, [])
          in
            collect (nextI, lbl :: labelsAcc, bucket :: bucketsAcc)
          end
      val (labels, buckets) = collect (0, [], [])
      val () =
        if Vector.length labels < 2 then
          StatsError.fail (StatsError.InsufficientData, name ^ ": requires at least 2 distinct groups")
        else ()
    in
      (labels, buckets)
    end

  fun fUpperPVal (fVal : real, df1 : real, df2 : real) : real =
    if not (Real.isFinite fVal) orelse df1 <= 0.0 orelse df2 <= 0.0 then 1.0
    else if fVal <= 0.0 then 1.0
    else clamp (Dist.sf (Dist.FisherF {df1 = df1, df2 = df2}) fVal, 0.0, 1.0)

  fun manova {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} : manova_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.manova", data)
      val (labels, buckets) = partitionGroups ("StatsMultivar.manova", n, groups)
      val g = Vector.length labels
      val dfHyp = g - 1
      val dfErr = n - g
      val () =
        if dfErr < p then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.manova: residual df (" ^ Int.toString dfErr ^ ") must be >= p (" ^ Int.toString p ^ ")")
        else ()
      val grandMean = colMeansRv (xRv, n, p)
      val hArr = RealArray.array (p * p, 0.0)
      val eArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun gLp c =
            if c >= g then ()
            else
              let
                val b = Vector.sub (buckets, c)
                val nk = Vector.length b
                val rnk = Real.fromInt nk
                val muArr = RealArray.array (p, 0.0)
                val () =
                  let
                    fun iLp i =
                      if i >= nk then ()
                      else
                        let
                          val row = Vector.sub (b, i) * p
                          fun jLp j =
                            if j >= p then ()
                            else (RealArray.update (muArr, j, RealArray.sub (muArr, j) + RealVector.sub (xRv, row + j)); jLp (j + 1))
                        in jLp 0; iLp (i + 1) end
                  in
                    iLp 0;
                    let fun dLp j = if j >= p then () else (RealArray.update (muArr, j, RealArray.sub (muArr, j) / rnk); dLp (j + 1))
                    in dLp 0 end
                  end
                val () =
                  let
                    fun aLp a =
                      if a >= p then ()
                      else
                        let
                          val da = RealArray.sub (muArr, a) - RealVector.sub (grandMean, a)
                          fun bLp bIdx =
                            if bIdx >= p then ()
                            else
                              let val db = RealArray.sub (muArr, bIdx) - RealVector.sub (grandMean, bIdx)
                              in
                                RealArray.update (hArr, a * p + bIdx, RealArray.sub (hArr, a * p + bIdx) + rnk * da * db);
                                bLp (bIdx + 1)
                              end
                        in bLp 0; aLp (a + 1) end
                  in aLp 0 end
                val () =
                  let
                    fun iLp i =
                      if i >= nk then ()
                      else
                        let
                          val row = Vector.sub (b, i) * p
                          fun aLp a =
                            if a >= p then ()
                            else
                              let
                                val da = RealVector.sub (xRv, row + a) - RealArray.sub (muArr, a)
                                fun bLp bIdx =
                                  if bIdx >= p then ()
                                  else
                                    let val db = RealVector.sub (xRv, row + bIdx) - RealArray.sub (muArr, bIdx)
                                    in
                                      RealArray.update (eArr, a * p + bIdx, RealArray.sub (eArr, a * p + bIdx) + da * db);
                                      bLp (bIdx + 1)
                                    end
                              in bLp 0; aLp (a + 1) end
                        in aLp 0; iLp (i + 1) end
                  in iLp 0 end
              in
                gLp (c + 1)
              end
        in gLp 0 end
      val hMat = Tensor.fromRealVector ([p, p], RealArray.vector hArr)
      val eMat = Tensor.fromRealVector ([p, p], RealArray.vector eArr)
      val cholE =
        Lapack.cholesky {uplo = Lapack.Lower} eMat
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.SingularMatrix,
            "StatsMultivar.manova: within-group error SSCP matrix E is singular")
      (* Generalized eigenvalues of H v = lambda E v via L^{-1} H L^{-T}. *)
      val tmp = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (cholE, hMat)
      val mSym = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (cholE, Tensor.transpose2d tmp)
      val mSymExact = Tensor.mul (Tensor.add (mSym, Tensor.transpose2d mSym), Tensor.scalar TensorDtype.f64 0.5)
      val {values = eigsRaw, ...} = symEighDesc mSymExact
      val eigs = RealVector.tabulate (p, fn i => Real.max (0.0, RealVector.sub (eigsRaw, i)))

      val rP = Real.fromInt p
      val rQ = Real.fromInt dfHyp
      val rDfRes = Real.fromInt dfErr
      val sInt = Int.min (p, dfHyp)
      val rS = Real.fromInt sInt
      val mVal = 0.5 * (Real.abs (rP - rQ) - 1.0)
      val nVal = 0.5 * (rDfRes - rP - 1.0)

      (* 1. Pillai's trace (exact R stats:::Pillai) *)
      val pillaiStat = RealVector.foldl (fn (lam, acc) => acc + lam / (1.0 + lam)) 0.0 eigs
      val pTmp1 = 2.0 * mVal + rS + 1.0
      val pTmp2 = 2.0 * nVal + rS + 1.0
      val pillaiDf1 = rS * pTmp1
      val pillaiDf2 = rS * pTmp2
      val pillaiF =
        if rS - pillaiStat <= 1.0e~15 then Real.posInf
        else (pTmp2 / pTmp1 * pillaiStat) / (rS - pillaiStat)
      val pillaiRes : manova_stat = {
        statistic = pillaiStat, fStat = pillaiF, df1 = pillaiDf1, df2 = pillaiDf2,
        pValue = fUpperPVal (pillaiF, pillaiDf1, pillaiDf2)
      }

      (* 2. Wilks' Lambda (exact R stats:::Wilks) *)
      val wilksStat = RealVector.foldl (fn (lam, acc) => acc / (1.0 + lam)) 1.0 eigs
      val wTmp1 = rDfRes - 0.5 * (rP - rQ + 1.0)
      val wTmp2 = (rP * rQ - 2.0) / 4.0
      val wDen = rP * rP + rQ * rQ - 5.0
      val wTmp3 = if wDen > 0.0 then Math.sqrt ((rP * rQ * rP * rQ - 4.0) / wDen) else 1.0
      val wilksDf1 = rP * rQ
      val wilksDf2 = wTmp1 * wTmp3 - 2.0 * wTmp2
      val wilksF =
        if wilksStat <= 1.0e~300 then Real.posInf
        else ((Math.pow (wilksStat, ~1.0 / wTmp3) - 1.0) * wilksDf2) / wilksDf1
      val wilksRes : manova_stat = {
        statistic = wilksStat, fStat = wilksF, df1 = wilksDf1, df2 = wilksDf2,
        pValue = fUpperPVal (wilksF, wilksDf1, wilksDf2)
      }

      (* 3. Hotelling-Lawley trace (exact R stats:::HL) *)
      val hlStat = RealVector.foldl (op +) 0.0 eigs
      val hlTmp1 = 2.0 * mVal + rS + 1.0
      val hlTmp2 = 2.0 * (rS * nVal + 1.0)
      val hlDf1 = rS * hlTmp1
      val hlDf2 = hlTmp2
      val hlF = (hlTmp2 * hlStat) / (rS * rS * hlTmp1)
      val hlRes : manova_stat = {
        statistic = hlStat, fStat = hlF, df1 = hlDf1, df2 = hlDf2,
        pValue = fUpperPVal (hlF, hlDf1, hlDf2)
      }

      (* 4. Roy's largest root (exact R stats:::Roy) *)
      val royStat = if p > 0 then RealVector.sub (eigs, 0) else 0.0
      val royDf1 = Real.max (rP, rQ)
      val royDf2 = rDfRes - royDf1 + rQ
      val royF = (royDf2 * royStat) / royDf1
      val royRes : manova_stat = {
        statistic = royStat, fStat = royF, df1 = royDf1, df2 = royDf2,
        pValue = fUpperPVal (royF, royDf1, royDf2)
      }
    in
      {
        wilks = wilksRes,
        pillai = pillaiRes,
        hotellingLawley = hlRes,
        roy = royRes,
        eigenvalues = Tensor.fromRealVector ([p], eigs),
        hMatrix = hMat,
        eMatrix = eMat,
        dfHyp = dfHyp,
        dfErr = dfErr,
        groupLabels = Tensor.fromList TensorDtype.i64 ([g], Vector.foldr (op ::) [] labels)
      }
    end

  fun hotellingT2 {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} =
    let
      val () = StatsLimits.validate limits
      val (n1, p1, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.hotellingT2 x", x)
      val (n2, p2, _, yRv) = checkMatrix2d (SOME limits, "StatsMultivar.hotellingT2 y", y)
      val () =
        if p1 <> p2 then
          StatsError.fail (StatsError.ShapeMismatch, "StatsMultivar.hotellingT2: feature counts mismatch")
        else if n1 + n2 <= p1 + 1 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.hotellingT2: requires n1 + n2 > p + 1 observations")
        else ()
      val p = p1
      val mx = colMeansRv (xRv, n1, p)
      val my = colMeansRv (yRv, n2, p)
      val diffRv = RealVector.tabulate (p, fn j => RealVector.sub (mx, j) - RealVector.sub (my, j))
      val xc = centerMatrixRv (xRv, mx, n1, p)
      val yc = centerMatrixRv (yRv, my, n2, p)
      val s1 = gemmTN (xc, xc)
      val s2 = gemmTN (yc, yc)
      val dfPool = Real.fromInt (n1 + n2 - 2)
      val sPool = Tensor.mul (Tensor.add (s1, s2), Tensor.scalar TensorDtype.f64 (1.0 / dfPool))
      val diffT = Tensor.fromRealVector ([p], diffRv)
      val sol =
        let val chol = Lapack.cholesky {uplo = Lapack.Lower} sPool
        in Lapack.choleskySolve {uplo = Lapack.Lower} (chol, diffT) end
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.SingularMatrix,
            "StatsMultivar.hotellingT2: pooled covariance matrix is singular")
      val solRv = Tensor.toRealVector (Tensor.contiguous sol)
      val quad = Real.max (0.0, rvDot (diffRv, solRv))
      val rn1 = Real.fromInt n1
      val rn2 = Real.fromInt n2
      val t2 = (rn1 * rn2 / (rn1 + rn2)) * quad
      val df1 = Real.fromInt p
      val df2 = Real.fromInt (n1 + n2 - p - 1)
      val fStat = (df2 / (dfPool * df1)) * t2
      val pValue = fUpperPVal (fStat, df1, df2)
    in
      {
        t2 = t2,
        fStat = fStat,
        df1 = df1,
        df2 = df2,
        pValue = pValue,
        meanDiff = diffT,
        pooledCov = sPool
      }
    end

  fun boxM {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.boxM", data)
      val (labels, buckets) = partitionGroups ("StatsMultivar.boxM", n, groups)
      val g = Vector.length labels
      val dfTot = Real.fromInt (n - g)
      val poolArr = RealArray.array (p * p, 0.0)
      val (sumLogDet, sumInvDf, sumInvDf2) =
        let
          fun gLp (c, sld, s1, s2) =
            if c >= g then (sld, s1, s2)
            else
              let
                val b = Vector.sub (buckets, c)
                val nk = Vector.length b
                val () =
                  if nk <= p then
                    StatsError.fail (StatsError.InsufficientData,
                      "StatsMultivar.boxM: every group must have n_i > p observations")
                  else ()
                val rnk = Real.fromInt nk
                val dfk = Real.fromInt (nk - 1)
                val muArr = RealArray.array (p, 0.0)
                val () =
                  let
                    fun iLp i =
                      if i >= nk then ()
                      else
                        let
                          val row = Vector.sub (b, i) * p
                          fun jLp j =
                            if j >= p then ()
                            else (RealArray.update (muArr, j, RealArray.sub (muArr, j) + RealVector.sub (xRv, row + j)); jLp (j + 1))
                        in jLp 0; iLp (i + 1) end
                  in
                    iLp 0;
                    let fun dLp j = if j >= p then () else (RealArray.update (muArr, j, RealArray.sub (muArr, j) / rnk); dLp (j + 1))
                    in dLp 0 end
                  end
                val sArr = RealArray.array (p * p, 0.0)
                val () =
                  let
                    fun iLp i =
                      if i >= nk then ()
                      else
                        let
                          val row = Vector.sub (b, i) * p
                          fun aLp a =
                            if a >= p then ()
                            else
                              let
                                val da = RealVector.sub (xRv, row + a) - RealArray.sub (muArr, a)
                                fun bLp bIdx =
                                  if bIdx >= p then ()
                                  else
                                    let val db = RealVector.sub (xRv, row + bIdx) - RealArray.sub (muArr, bIdx)
                                    in RealArray.update (sArr, a * p + bIdx, RealArray.sub (sArr, a * p + bIdx) + da * db); bLp (bIdx + 1) end
                              in bLp 0; aLp (a + 1) end
                        in aLp 0; iLp (i + 1) end
                  in iLp 0 end
                val () =
                  let
                    fun lp idx =
                      if idx >= p * p then ()
                      else (
                        RealArray.update (poolArr, idx, RealArray.sub (poolArr, idx) + RealArray.sub (sArr, idx));
                        RealArray.update (sArr, idx, RealArray.sub (sArr, idx) / dfk);
                        lp (idx + 1)
                      )
                  in lp 0 end
                val sMat = Tensor.fromRealVector ([p, p], RealArray.vector sArr)
                val chol =
                  Lapack.cholesky {uplo = Lapack.Lower} sMat
                  handle TensorError.TensorError _ =>
                    StatsError.fail (StatsError.SingularMatrix,
                      "StatsMultivar.boxM: within-group covariance matrix is singular")
                val cRv = Tensor.toRealVector (Tensor.contiguous chol)
                val logDet =
                  let fun lp (j, acc) = if j >= p then 2.0 * acc else lp (j + 1, acc + Math.ln (RealVector.sub (cRv, j * p + j)))
                  in lp (0, 0.0) end
              in
                gLp (c + 1, sld + dfk * logDet, s1 + 1.0 / dfk, s2 + 1.0 / (dfk * dfk))
              end
        in gLp (0, 0.0, 0.0, 0.0) end
      val () =
        let fun lp idx = if idx >= p * p then () else (RealArray.update (poolArr, idx, RealArray.sub (poolArr, idx) / dfTot); lp (idx + 1))
        in lp 0 end
      val poolMat = Tensor.fromRealVector ([p, p], RealArray.vector poolArr)
      val poolChol =
        Lapack.cholesky {uplo = Lapack.Lower} poolMat
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.SingularMatrix, "StatsMultivar.boxM: pooled covariance is singular")
      val pcRv = Tensor.toRealVector (Tensor.contiguous poolChol)
      val poolLogDet =
        let fun lp (j, acc) = if j >= p then 2.0 * acc else lp (j + 1, acc + Math.ln (RealVector.sub (pcRv, j * p + j)))
        in lp (0, 0.0) end
      val mStat = Real.max (0.0, dfTot * poolLogDet - sumLogDet)
      val rP = Real.fromInt p
      val rG = Real.fromInt g
      val c1 = (sumInvDf - 1.0 / dfTot) * (2.0 * rP * rP + 3.0 * rP - 1.0) / (6.0 * (rP + 1.0) * (rG - 1.0))
      val c2 = (sumInvDf2 - 1.0 / (dfTot * dfTot)) * ((rP - 1.0) * (rP + 2.0)) / (6.0 * (rG - 1.0))
      val df = 0.5 * rP * (rP + 1.0) * (rG - 1.0)
      val chiSqStat = Real.max (0.0, (1.0 - c1) * mStat)
      val pValue = clamp (Dist.sf (Dist.ChiSquare {df = df}) chiSqStat, 0.0, 1.0)
      val denF = c2 - c1 * c1
      val (fStat, fDf1, fDf2, fPValue) =
        if denF > 1.0e~12 then
          let
            val d2 = (df + 2.0) / denF
            val b1 = (1.0 - c1 - df / d2) / df
            val fs = Real.max (0.0, mStat * b1)
          in (fs, df, d2, fUpperPVal (fs, df, d2)) end
        else
          let
            val d2 = (df + 2.0) / Real.max (1.0e~12, ~denF)
            val b2 = (1.0 - c1 + 2.0 / d2) / d2
            val fs = Real.max (0.0, (d2 * mStat * b2) / (df * (1.0 - mStat * b2)))
          in (fs, df, d2, fUpperPVal (fs, df, d2)) end
    in
      {
        mStat = mStat,
        chiSqStat = chiSqStat,
        df = df,
        pValue = pValue,
        fStat = fStat,
        fDf1 = fDf1,
        fDf2 = fDf2,
        fPValue = fPValue
      }
    end

  (* ---- 14. Correspondence Analysis (`G03`) ---- *)

  type ca_result = {
    singularValues : Tensor.f64,
    inertias : Tensor.f64,
    inertiaRatio : Tensor.f64,
    totalInertia : real,
    chiSqStat : real,
    df : int,
    pValue : real,
    rowMasses : Tensor.f64,
    colMasses : Tensor.f64,
    rowCoords : Tensor.f64,
    colCoords : Tensor.f64,
    rowStdCoords : Tensor.f64,
    colStdCoords : Tensor.f64
  }

  type mca_result = {
    singularValues : Tensor.f64,
    inertias : Tensor.f64,
    inertiaRatio : Tensor.f64,
    totalInertia : real,
    rowCoords : Tensor.f64,
    categoryCoords : Tensor.f64,
    categoryCounts : int vector,
    nCategories : int
  }

  fun correspondenceAnalysis {limits : StatsLimits.t, table : Tensor.f64, nComponents : int option}
      : ca_result =
    let
      val () = StatsLimits.validate limits
      val (nr, nc, _, tRv) = checkMatrix2d (SOME limits, "StatsMultivar.correspondenceAnalysis", table)
      val () =
        if nr < 2 orelse nc < 2 then
          StatsError.fail (StatsError.InvalidInput,
            "StatsMultivar.correspondenceAnalysis: table must be at least 2 x 2")
        else ()
      val total =
        let
          fun lp (idx, acc) =
            if idx >= nr * nc then acc
            else
              let val v = RealVector.sub (tRv, idx)
              in
                if v < 0.0 then
                  StatsError.fail (StatsError.InvalidInput,
                    "StatsMultivar.correspondenceAnalysis: table contains negative entry")
                else lp (idx + 1, acc + v)
              end
        in lp (0, 0.0) end
      val () =
        if total <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "StatsMultivar.correspondenceAnalysis: table total must be > 0")
        else ()
      val rMass = RealVector.tabulate (nr, fn i =>
        let
          fun lp (j, acc) = if j >= nc then acc / total else lp (j + 1, acc + RealVector.sub (tRv, i * nc + j))
          val rm = lp (0, 0.0)
        in
          if rm <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "StatsMultivar.correspondenceAnalysis: zero row margin")
          else rm
        end)
      val cMass = RealVector.tabulate (nc, fn j =>
        let
          fun lp (i, acc) = if i >= nr then acc / total else lp (i + 1, acc + RealVector.sub (tRv, i * nc + j))
          val cm = lp (0, 0.0)
        in
          if cm <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "StatsMultivar.correspondenceAnalysis: zero column margin")
          else cm
        end)
      val maxK = Int.min (nr, nc) - 1
      val k =
        case nComponents of
          NONE => maxK
        | SOME c =>
            if c < 1 orelse c > maxK then
              StatsError.fail (StatsError.InvalidConfig,
                "StatsMultivar.correspondenceAnalysis: nComponents must lie in [1, min(r, c) - 1]")
            else c
      (* Standardized residual matrix S[i, j] = (P[i, j] - r_i c_j) / sqrt(r_i c_j) *)
      val sMat = Tensor.fromRealVector ([nr, nc], RealVector.tabulate (nr * nc, fn idx =>
        let
          val i = idx div nc
          val j = idx mod nc
          val pij = RealVector.sub (tRv, idx) / total
          val ri = RealVector.sub (rMass, i)
          val cj = RealVector.sub (cMass, j)
        in
          (pij - ri * cj) / Math.sqrt (ri * cj)
        end))
      val {u = uRaw, s = sRaw, vh = vhRaw} =
        Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} sMat
      val (uSign, vhSign) = svdFlipBoth (uRaw, vhRaw)
      val sRvAll = Tensor.toRealVector (Tensor.contiguous sRaw)
      val totalInertia =
        let
          fun lp (idx, acc) =
            if idx >= maxK then acc
            else let val sv = RealVector.sub (sRvAll, idx) in lp (idx + 1, acc + sv * sv) end
        in lp (0, 0.0) end
      val sTop = RealVector.tabulate (k, fn c => RealVector.sub (sRvAll, c))
      val inertTop = RealVector.tabulate (k, fn c => let val sv = RealVector.sub (sTop, c) in sv * sv end)
      val ratioTop = RealVector.tabulate (k, fn c =>
        if totalInertia <= 1.0e~30 then 0.0 else RealVector.sub (inertTop, c) / totalInertia)
      val uRv = Tensor.toRealVector (Tensor.contiguous uSign)
      val vhRv = Tensor.toRealVector (Tensor.contiguous vhSign)
      val rFull = Tensor.dim (uSign, 1)
      val rowStd = RealVector.tabulate (nr * k, fn idx =>
        let val i = idx div k val c = idx mod k
        in RealVector.sub (uRv, i * rFull + c) / Math.sqrt (RealVector.sub (rMass, i)) end)
      val colStd = RealVector.tabulate (nc * k, fn idx =>
        let val j = idx div k val c = idx mod k
        in RealVector.sub (vhRv, c * nc + j) / Math.sqrt (RealVector.sub (cMass, j)) end)
      val rowPrinc = RealVector.tabulate (nr * k, fn idx =>
        RealVector.sub (rowStd, idx) * RealVector.sub (sTop, idx mod k))
      val colPrinc = RealVector.tabulate (nc * k, fn idx =>
        RealVector.sub (colStd, idx) * RealVector.sub (sTop, idx mod k))
      val chiSq = total * totalInertia
      val df = (nr - 1) * (nc - 1)
      val pVal = clamp (Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) chiSq, 0.0, 1.0)
    in
      {
        singularValues = Tensor.fromRealVector ([k], sTop),
        inertias = Tensor.fromRealVector ([k], inertTop),
        inertiaRatio = Tensor.fromRealVector ([k], ratioTop),
        totalInertia = totalInertia,
        chiSqStat = chiSq,
        df = df,
        pValue = pVal,
        rowMasses = Tensor.fromRealVector ([nr], rMass),
        colMasses = Tensor.fromRealVector ([nc], cMass),
        rowCoords = Tensor.fromRealVector ([nr, k], rowPrinc),
        colCoords = Tensor.fromRealVector ([nc, k], colPrinc),
        rowStdCoords = Tensor.fromRealVector ([nr, k], rowStd),
        colStdCoords = Tensor.fromRealVector ([nc, k], colStd)
      }
    end

  fun multipleCorrespondenceAnalysis {
    limits : StatsLimits.t,
    categories : Tensor.i64,
    nComponents : int option
  } : mca_result =
    let
      val () = StatsLimits.validate limits
      val (n, q) =
        case Tensor.shape categories of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch,
            "StatsMultivar.multipleCorrespondenceAnalysis: categories must be 2-D [n, q]")
      val () =
        if n < 2 orelse q < 2 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.multipleCorrespondenceAnalysis: requires n >= 2 and q >= 2")
        else if n > #maxSamples limits orelse q > #maxFeatures limits then
          StatsError.fail (StatsError.LimitExceeded,
            "StatsMultivar.multipleCorrespondenceAnalysis: dimensions exceed limits")
        else ()
      val catVec = Tensor.toVector (Tensor.contiguous categories)
      (* Extract sorted unique levels for each variable column. *)
      val colLevels = Vector.tabulate (q, fn j =>
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (catVec, i * q + j))
          val () = ArraySort.sortInPlace Int64.compare arr
          fun uniq (i, prevOpt, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else
              let val v = Array.sub (arr, i)
              in
                case prevOpt of
                  SOME pVal => if v = pVal then uniq (i + 1, prevOpt, acc) else uniq (i + 1, SOME v, v :: acc)
                | NONE => uniq (i + 1, SOME v, v :: acc)
              end
          val u = uniq (0, NONE, [])
          val () =
            if Vector.length u < 2 then
              StatsError.fail (StatsError.InvalidInput,
                "StatsMultivar.multipleCorrespondenceAnalysis: every variable must have >= 2 categories")
            else ()
        in u end)
      val catCounts = Vector.tabulate (q, fn j => Vector.length (Vector.sub (colLevels, j)))
      val (offsets, totalCats) =
        let
          val arr = Array.array (q, 0)
          fun lp (j, acc) =
            if j >= q then (Array.vector arr, acc)
            else (Array.update (arr, j, acc); lp (j + 1, acc + Vector.sub (catCounts, j)))
        in lp (0, 0) end
      val () = checkByteLimit (limits, "StatsMultivar.multipleCorrespondenceAnalysis", n, totalCats)
      val zArr = RealArray.array (n * totalCats, 0.0)
      val () =
        let
          fun findLevel (lvls : Int64.int vector, v : Int64.int) : int =
            let
              fun bs (lo, hi) =
                let val mid = (lo + hi) div 2
                in
                  case Int64.compare (v, Vector.sub (lvls, mid)) of
                    EQUAL => mid
                  | LESS => bs (lo, mid - 1)
                  | GREATER => bs (mid + 1, hi)
                end
            in bs (0, Vector.length lvls - 1) end
          fun iLp i =
            if i >= n then ()
            else
              let
                fun jLp j =
                  if j >= q then ()
                  else
                    let
                      val lvls = Vector.sub (colLevels, j)
                      val pos = Vector.sub (offsets, j) + findLevel (lvls, Vector.sub (catVec, i * q + j))
                    in
                      RealArray.update (zArr, i * totalCats + pos, 1.0);
                      jLp (j + 1)
                    end
              in jLp 0; iLp (i + 1) end
        in iLp 0 end
      val maxK = Int.min (n - 1, totalCats - q)
      val k =
        case nComponents of
          NONE => maxK
        | SOME c =>
            if c < 1 orelse c > maxK then
              StatsError.fail (StatsError.InvalidConfig,
                "StatsMultivar.multipleCorrespondenceAnalysis: nComponents out of range [1, min(n - 1, J - q)]")
            else c
      val caRes = correspondenceAnalysis {
        limits = limits,
        table = Tensor.fromRealVector ([n, totalCats], RealArray.vector zArr),
        nComponents = SOME k
      }
    in
      {
        singularValues = #singularValues caRes,
        inertias = #inertias caRes,
        inertiaRatio = #inertiaRatio caRes,
        totalInertia = #totalInertia caRes,
        rowCoords = #rowCoords caRes,
        categoryCoords = #colCoords caRes,
        categoryCounts = catCounts,
        nCategories = totalCats
      }
    end

  (* ---- 15. Partial Least Squares (NIPALS / SIMPLS) & PCR (`G02`) ---- *)

  datatype pls_method = PlsNipals | PlsSimpls

  type pls_result = {
    xWeights : Tensor.f64,
    yWeights : Tensor.f64,
    xLoadings : Tensor.f64,
    yLoadings : Tensor.f64,
    xScores : Tensor.f64,
    yScores : Tensor.f64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    xMean : Tensor.f64,
    yMean : Tensor.f64,
    explainedVarX : Tensor.f64,
    explainedVarY : Tensor.f64
  }

  type pcr_result = {
    coef : Tensor.f64,
    intercept : Tensor.f64,
    xMean : Tensor.f64,
    yMean : Tensor.f64,
    components : Tensor.f64,
    scores : Tensor.f64,
    explainedVarX : Tensor.f64,
    rSquared : Tensor.f64
  }

  fun normalizeY2d (lim : StatsLimits.t, name : string, n : int, y : Tensor.f64)
      : int * RealVector.vector =
    case Tensor.shape y of
      [ny] =>
        let
          val (m, _, yRv) = checkVector1d (name, y)
          val () =
            if m <> n then StatsError.fail (StatsError.ShapeMismatch, name ^ ": y length mismatch") else ()
        in (1, yRv) end
    | [ny, q] =>
        let
          val (m, qc, _, yRv) = checkMatrix2d (SOME lim, name, y)
          val () =
            if m <> n then StatsError.fail (StatsError.ShapeMismatch, name ^ ": y row count mismatch") else ()
        in (qc, yRv) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": y must be 1-D or 2-D")

  fun colStdsRv (xRv : RealVector.vector, meanRv : RealVector.vector, n : int, p : int) : RealVector.vector =
    let
      val invDen = if n > 1 then 1.0 / Real.fromInt (n - 1) else 1.0
    in
      RealVector.tabulate (p, fn j =>
        let
          val mu = RealVector.sub (meanRv, j)
          fun lp (i, acc) =
            if i >= n then Math.sqrt (acc * invDen)
            else let val d = RealVector.sub (xRv, i * p + j) - mu in lp (i + 1, acc + d * d) end
          val sd = lp (0, 0.0)
        in if sd <= 1.0e~15 then 1.0 else sd end)
    end

  fun plsFit {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    nComponents : int,
    method : pls_method,
    scale : bool
  } : pls_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.plsFit x", x)
      val (q, yRv) = normalizeY2d (limits, "StatsMultivar.plsFit y", n, y)
      val maxA = Int.min (n - 1, p)
      val () =
        if n < 2 then
          StatsError.fail (StatsError.InsufficientData, "StatsMultivar.plsFit: requires at least 2 observations")
        else if nComponents < 1 orelse nComponents > maxA then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.plsFit: nComponents must be in [1, min(n - 1, p)]")
        else ()
      val aComp = nComponents
      val xMean = colMeansRv (xRv, n, p)
      val yMean = colMeansRv (yRv, n, q)
      val xStd = if scale then colStdsRv (xRv, xMean, n, p) else RealVector.tabulate (p, fn _ => 1.0)
      val yStd = if scale then colStdsRv (yRv, yMean, n, q) else RealVector.tabulate (q, fn _ => 1.0)

      val xWorkArr = RealArray.array (n * p, 0.0)
      val yWorkArr = RealArray.array (n * q, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else (
              let fun jLp j = if j >= p then () else (RealArray.update (xWorkArr, i * p + j, (RealVector.sub (xRv, i * p + j) - RealVector.sub (xMean, j)) / RealVector.sub (xStd, j)); jLp (j + 1))
              in jLp 0 end;
              let fun kLp k = if k >= q then () else (RealArray.update (yWorkArr, i * q + k, (RealVector.sub (yRv, i * q + k) - RealVector.sub (yMean, k)) / RealVector.sub (yStd, k)); kLp (k + 1))
              in kLp 0 end;
              iLp (i + 1)
            )
        in iLp 0 end

      val totVarX = Real.max (1.0e~30, sumSqRv (RealArray.vector xWorkArr))
      val totVarY = Real.max (1.0e~30, sumSqRv (RealArray.vector yWorkArr))

      val wMat = RealArray.array (p * aComp, 0.0) (* xWeights [p, a] *)
      val cMat = RealArray.array (q * aComp, 0.0) (* yWeights [q, a] *)
      val pMat = RealArray.array (p * aComp, 0.0) (* xLoadings [p, a] *)
      val qMat = RealArray.array (q * aComp, 0.0) (* yLoadings [q, a] *)
      val tMat = RealArray.array (n * aComp, 0.0) (* xScores [n, a] *)
      val uMat = RealArray.array (n * aComp, 0.0) (* yScores [n, a] *)
      val expX = RealArray.array (aComp, 0.0)
      val expY = RealArray.array (aComp, 0.0)

      val bScaled : Tensor.f64 =
        case method of
          PlsNipals =>
            let
              fun compLp a =
                if a >= aComp then ()
                else
                  let
                    (* Initialize u with column of Y with largest norm. *)
                    val bestCol =
                      let
                        fun kLp (k, bK, bNrm) =
                          if k >= q then bK
                          else
                            let
                              fun sLp (i, acc) = if i >= n then acc else let val v = RealArray.sub (yWorkArr, i * q + k) in sLp (i + 1, acc + v * v) end
                              val nrm = sLp (0, 0.0)
                            in if nrm > bNrm then kLp (k + 1, k, nrm) else kLp (k + 1, bK, bNrm) end
                      in kLp (0, 0, ~1.0) end
                    val uVec = RealArray.tabulate (n, fn i => RealArray.sub (yWorkArr, i * q + bestCol))
                    val wVec = RealArray.array (p, 0.0)
                    val tVec = RealArray.array (n, 0.0)
                    val cVec = RealArray.array (q, 0.0)
                    fun nipalsIter it =
                      let
                        val uNormSq = Real.max (1.0e~30, arrDot (uVec, uVec))
                        (* w = X^T u / ||X^T u|| *)
                        val () =
                          let
                            fun jLp j =
                              if j >= p then ()
                              else
                                let fun iLp (i, s) = if i >= n then s else iLp (i + 1, s + RealArray.sub (xWorkArr, i * p + j) * RealArray.sub (uVec, i))
                                in RealArray.update (wVec, j, iLp (0, 0.0) / uNormSq); jLp (j + 1) end
                            val () = jLp 0
                            val wNrm = arrNorm2 wVec
                            val () = if wNrm > 1.0e~15 then
                              let fun sLp j = if j >= p then () else (RealArray.update (wVec, j, RealArray.sub (wVec, j) / wNrm); sLp (j + 1)) in sLp 0 end
                            else ()
                          in () end
                        (* t = X w *)
                        val () =
                          let
                            fun iLp i =
                              if i >= n then ()
                              else
                                let fun jLp (j, s) = if j >= p then s else jLp (j + 1, s + RealArray.sub (xWorkArr, i * p + j) * RealArray.sub (wVec, j))
                                in RealArray.update (tVec, i, jLp (0, 0.0)); iLp (i + 1) end
                          in iLp 0 end
                        val tNormSq = Real.max (1.0e~30, arrDot (tVec, tVec))
                        (* c = Y^T t / (t^T t) *)
                        val () =
                          let
                            fun kLp k =
                              if k >= q then ()
                              else
                                let fun iLp (i, s) = if i >= n then s else iLp (i + 1, s + RealArray.sub (yWorkArr, i * q + k) * RealArray.sub (tVec, i))
                                in RealArray.update (cVec, k, iLp (0, 0.0) / tNormSq); kLp (k + 1) end
                          in kLp 0 end
                        val cNormSq = arrDot (cVec, cVec)
                      in
                        if q = 1 orelse it >= 200 orelse cNormSq <= 1.0e~30 then ()
                        else
                          let
                            val maxDiff =
                              let
                                fun iLp (i, md) =
                                  if i >= n then md
                                  else
                                    let
                                      fun kLp (k, s) = if k >= q then s else kLp (k + 1, s + RealArray.sub (yWorkArr, i * q + k) * RealArray.sub (cVec, k))
                                      val uNew = kLp (0, 0.0) / cNormSq
                                      val d = Real.abs (uNew - RealArray.sub (uVec, i))
                                    in RealArray.update (uVec, i, uNew); iLp (i + 1, Real.max (md, d)) end
                              in iLp (0, 0.0) end
                          in
                            if maxDiff <= 1.0e~12 then () else nipalsIter (it + 1)
                          end
                      end
                    val () = nipalsIter 0
                    val tNormSq = Real.max (1.0e~30, arrDot (tVec, tVec))
                    (* p_a = X^T t / (t^T t), q_a = Y^T t / (t^T t) = c *)
                    val pVec = RealArray.tabulate (p, fn j =>
                      let fun iLp (i, s) = if i >= n then s / tNormSq else iLp (i + 1, s + RealArray.sub (xWorkArr, i * p + j) * RealArray.sub (tVec, i))
                      in iLp (0, 0.0) end)
                    (* Deflate X -= t p^T, Y -= t c^T *)
                    val () =
                      let
                        fun iLp i =
                          if i >= n then ()
                          else
                            let val ti = RealArray.sub (tVec, i)
                            in
                              let fun jLp j = if j >= p then () else (RealArray.update (xWorkArr, i * p + j, RealArray.sub (xWorkArr, i * p + j) - ti * RealArray.sub (pVec, j)); jLp (j + 1)) in jLp 0 end;
                              let fun kLp k = if k >= q then () else (RealArray.update (yWorkArr, i * q + k, RealArray.sub (yWorkArr, i * q + k) - ti * RealArray.sub (cVec, k)); kLp (k + 1)) in kLp 0 end;
                              iLp (i + 1)
                            end
                      in iLp 0 end
                    val () =
                      let
                        fun jLp j = if j >= p then () else (RealArray.update (wMat, j * aComp + a, RealArray.sub (wVec, j)); RealArray.update (pMat, j * aComp + a, RealArray.sub (pVec, j)); jLp (j + 1))
                        fun kLp k = if k >= q then () else (RealArray.update (cMat, k * aComp + a, RealArray.sub (cVec, k)); RealArray.update (qMat, k * aComp + a, RealArray.sub (cVec, k)); kLp (k + 1))
                        fun iLp i = if i >= n then () else (RealArray.update (tMat, i * aComp + a, RealArray.sub (tVec, i)); RealArray.update (uMat, i * aComp + a, RealArray.sub (uVec, i)); iLp (i + 1))
                      in
                        jLp 0; kLp 0; iLp 0;
                        RealArray.update (expX, a, tNormSq * arrDot (pVec, pVec) / totVarX);
                        RealArray.update (expY, a, tNormSq * arrDot (cVec, cVec) / totVarY)
                      end
                  in
                    compLp (a + 1)
                  end
              val () = compLp 0
              val wT = Tensor.fromRealVector ([p, aComp], RealArray.vector wMat)
              val pT = Tensor.fromRealVector ([p, aComp], RealArray.vector pMat)
              val qT = Tensor.fromRealVector ([q, aComp], RealArray.vector qMat)
              val ptW = gemmTN (pT, wT)
              val rotW = Lapack.lstsq {rcond = NONE} (Tensor.transpose2d ptW, Tensor.transpose2d wT)
              val wStar = Tensor.transpose2d (#solution rotW)
            in
              gemmNT (wStar, qT)
            end

        | PlsSimpls =>
            let
              val xOrig = Tensor.fromRealVector ([n, p], RealArray.vector xWorkArr)
              val yOrig = Tensor.fromRealVector ([n, q], RealArray.vector yWorkArr)
              val sMat = gemmTN (xOrig, yOrig) (* [p, q] *)
              val sArr = RealArray.tabulate (p * q, fn idx => RealVector.sub (Tensor.toRealVector (Tensor.contiguous sMat), idx))
              val vBasis = RealArray.array (p * aComp, 0.0)
              fun compLp a =
                if a >= aComp then ()
                else
                  let
                    (* Dominant left singular vector of S [p, q] *)
                    val rVec = RealArray.array (p, 0.0)
                    val () =
                      if q = 1 then
                        let
                          fun jLp j = if j >= p then () else (RealArray.update (rVec, j, RealArray.sub (sArr, j)); jLp (j + 1))
                          val () = jLp 0
                          val nrm = arrNorm2 rVec
                        in
                          if nrm > 1.0e~15 then
                            let fun sLp j = if j >= p then () else (RealArray.update (rVec, j, RealArray.sub (rVec, j) / nrm); sLp (j + 1)) in sLp 0 end
                          else ()
                        end
                      else
                        let
                          val sT = Tensor.fromRealVector ([p, q], RealArray.vector sArr)
                          val {u = uS, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} sT
                          val uRv = Tensor.toRealVector (Tensor.contiguous uS)
                          val kS = Tensor.dim (uS, 1)
                          fun jLp j = if j >= p then () else (RealArray.update (rVec, j, RealVector.sub (uRv, j * kS)); jLp (j + 1))
                        in jLp 0 end
                    (* t = X_0 r *)
                    val tVec = RealArray.tabulate (n, fn i =>
                      let fun jLp (j, acc) = if j >= p then acc else jLp (j + 1, acc + RealArray.sub (xWorkArr, i * p + j) * RealArray.sub (rVec, j))
                      in jLp (0, 0.0) end)
                    (* Modified Gram-Schmidt orthogonalize t against prior T columns *)
                    val () =
                      let
                        fun prevLp b =
                          if b >= a then ()
                          else
                            let
                              val dot =
                                let fun iLp (i, s) = if i >= n then s else iLp (i + 1, s + RealArray.sub (tMat, i * aComp + b) * RealArray.sub (tVec, i))
                                in iLp (0, 0.0) end
                              fun subLp i =
                                if i >= n then ()
                                else (RealArray.update (tVec, i, RealArray.sub (tVec, i) - dot * RealArray.sub (tMat, i * aComp + b)); subLp (i + 1))
                            in subLp 0; prevLp (b + 1) end
                      in prevLp 0 end
                    val tNrm = arrNorm2 tVec
                    val () =
                      if tNrm > 1.0e~15 then (
                        let fun iLp i = if i >= n then () else (RealArray.update (tVec, i, RealArray.sub (tVec, i) / tNrm); iLp (i + 1)) in iLp 0 end;
                        let fun jLp j = if j >= p then () else (RealArray.update (rVec, j, RealArray.sub (rVec, j) / tNrm); jLp (j + 1)) in jLp 0 end
                      ) else ()
                    (* p_a = X_0^T t, q_a = Y_0^T t *)
                    val pVec = RealArray.tabulate (p, fn j =>
                      let fun iLp (i, s) = if i >= n then s else iLp (i + 1, s + RealArray.sub (xWorkArr, i * p + j) * RealArray.sub (tVec, i))
                      in iLp (0, 0.0) end)
                    val qVec = RealArray.tabulate (q, fn k =>
                      let fun iLp (i, s) = if i >= n then s else iLp (i + 1, s + RealArray.sub (yWorkArr, i * q + k) * RealArray.sub (tVec, i))
                      in iLp (0, 0.0) end)
                    val uVec = RealArray.tabulate (n, fn i =>
                      let fun kLp (k, s) = if k >= q then s else kLp (k + 1, s + RealArray.sub (yWorkArr, i * q + k) * RealArray.sub (qVec, k))
                      in kLp (0, 0.0) end)
                    (* Orthogonalize v = p_a against prior V basis *)
                    val vVec = RealArray.tabulate (p, fn j => RealArray.sub (pVec, j))
                    val () =
                      let
                        fun gsPass () =
                          let
                            fun prevLp b =
                              if b >= a then ()
                              else
                                let
                                  val dot =
                                    let fun jLp (j, s) = if j >= p then s else jLp (j + 1, s + RealArray.sub (vBasis, j * aComp + b) * RealArray.sub (vVec, j))
                                    in jLp (0, 0.0) end
                                  fun subLp j =
                                    if j >= p then ()
                                    else (RealArray.update (vVec, j, RealArray.sub (vVec, j) - dot * RealArray.sub (vBasis, j * aComp + b)); subLp (j + 1))
                                in subLp 0; prevLp (b + 1) end
                          in prevLp 0 end
                        val () = (gsPass (); gsPass ())
                        val vNrm = arrNorm2 vVec
                      in
                        if vNrm > 1.0e~15 then
                          let fun jLp j = if j >= p then () else (RealArray.update (vVec, j, RealArray.sub (vVec, j) / vNrm); jLp (j + 1))
                          in jLp 0 end
                        else ()
                      end
                    (* Deflate S := S - v (v^T S) *)
                    val () =
                      let
                        fun kLp k =
                          if k >= q then ()
                          else
                            let
                              val vts =
                                let fun jLp (j, s) = if j >= p then s else jLp (j + 1, s + RealArray.sub (vVec, j) * RealArray.sub (sArr, j * q + k))
                                in jLp (0, 0.0) end
                              fun jLp j =
                                if j >= p then ()
                                else (RealArray.update (sArr, j * q + k, RealArray.sub (sArr, j * q + k) - RealArray.sub (vVec, j) * vts); jLp (j + 1))
                            in jLp 0; kLp (k + 1) end
                      in kLp 0 end
                    val () =
                      let
                        fun jLp j =
                          if j >= p then ()
                          else (
                            RealArray.update (wMat, j * aComp + a, RealArray.sub (rVec, j));
                            RealArray.update (pMat, j * aComp + a, RealArray.sub (pVec, j));
                            RealArray.update (vBasis, j * aComp + a, RealArray.sub (vVec, j));
                            jLp (j + 1)
                          )
                        fun kLp k =
                          if k >= q then ()
                          else (
                            RealArray.update (cMat, k * aComp + a, RealArray.sub (qVec, k));
                            RealArray.update (qMat, k * aComp + a, RealArray.sub (qVec, k));
                            kLp (k + 1)
                          )
                        fun iLp i =
                          if i >= n then ()
                          else (
                            RealArray.update (tMat, i * aComp + a, RealArray.sub (tVec, i));
                            RealArray.update (uMat, i * aComp + a, RealArray.sub (uVec, i));
                            iLp (i + 1)
                          )
                      in
                        jLp 0; kLp 0; iLp 0;
                        RealArray.update (expX, a, arrDot (pVec, pVec) / totVarX);
                        RealArray.update (expY, a, arrDot (qVec, qVec) / totVarY)
                      end
                  in
                    compLp (a + 1)
                  end
              val () = compLp 0
              val rT = Tensor.fromRealVector ([p, aComp], RealArray.vector wMat)
              val qT = Tensor.fromRealVector ([q, aComp], RealArray.vector qMat)
            in
              gemmNT (rT, qT)
            end

      val bScaledRv = Tensor.toRealVector (Tensor.contiguous bScaled)
      val coefRv = RealVector.tabulate (p * q, fn idx =>
        let val j = idx div q val k = idx mod q
        in RealVector.sub (bScaledRv, idx) * RealVector.sub (yStd, k) / RealVector.sub (xStd, j) end)
      val interceptRv = RealVector.tabulate (q, fn k =>
        let
          fun lp (j, acc) =
            if j >= p then RealVector.sub (yMean, k) - acc
            else lp (j + 1, acc + RealVector.sub (xMean, j) * RealVector.sub (coefRv, j * q + k))
        in lp (0, 0.0) end)
    in
      {
        xWeights = Tensor.fromRealVector ([p, aComp], RealArray.vector wMat),
        yWeights = Tensor.fromRealVector ([q, aComp], RealArray.vector cMat),
        xLoadings = Tensor.fromRealVector ([p, aComp], RealArray.vector pMat),
        yLoadings = Tensor.fromRealVector ([q, aComp], RealArray.vector qMat),
        xScores = Tensor.fromRealVector ([n, aComp], RealArray.vector tMat),
        yScores = Tensor.fromRealVector ([n, aComp], RealArray.vector uMat),
        coef = Tensor.fromRealVector ([p, q], coefRv),
        intercept = Tensor.fromRealVector ([q], interceptRv),
        xMean = Tensor.fromRealVector ([p], xMean),
        yMean = Tensor.fromRealVector ([q], yMean),
        explainedVarX = Tensor.fromRealVector ([aComp], RealArray.vector expX),
        explainedVarY = Tensor.fromRealVector ([aComp], RealArray.vector expY)
      }
    end

  fun pcrFit {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    nComponents : int,
    standardize : bool
  } : pcr_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.pcrFit x", x)
      val (q, yRv) = normalizeY2d (limits, "StatsMultivar.pcrFit y", n, y)
      val maxA = Int.min (n - 1, p)
      val () =
        if n < 2 then
          StatsError.fail (StatsError.InsufficientData, "StatsMultivar.pcrFit: requires at least 2 observations")
        else if nComponents < 1 orelse nComponents > maxA then
          StatsError.fail (StatsError.InvalidConfig,
            "StatsMultivar.pcrFit: nComponents must lie in [1, min(n - 1, p)]")
        else ()
      val xMean = colMeansRv (xRv, n, p)
      val yMean = colMeansRv (yRv, n, q)
      val xStd = if standardize then colStdsRv (xRv, xMean, n, p) else RealVector.tabulate (p, fn _ => 1.0)
      val pcaRes = pca {limits = limits, data = x, nComponents = SOME nComponents, standardize = standardize}
      val scores = #scores pcaRes             (* [n, k] *)
      val comps = #components pcaRes          (* [k, p] *)
      val yc = centerMatrixRv (yRv, yMean, n, q)
      (* Regress yc on orthogonal PC scores: gamma = (T^T T)^{-1} T^T yc *)
      val tRv = Tensor.toRealVector (Tensor.contiguous scores)
      val ycRv = Tensor.toRealVector (Tensor.contiguous yc)
      val gammaRv = RealVector.tabulate (nComponents * q, fn idx =>
        let
          val c = idx div q
          val k = idx mod q
          fun lp (i, num, den) =
            if i >= n then (if den <= 1.0e~24 then 0.0 else num / den)
            else
              let val ti = RealVector.sub (tRv, i * nComponents + c)
              in lp (i + 1, num + ti * RealVector.sub (ycRv, i * q + k), den + ti * ti) end
        in lp (0, 0.0, 0.0) end)
      val compsRv = Tensor.toRealVector (Tensor.contiguous comps)
      val coefRv = RealVector.tabulate (p * q, fn idx =>
        let
          val j = idx div q
          val k = idx mod q
          fun lp (c, acc) =
            if c >= nComponents then acc / RealVector.sub (xStd, j)
            else lp (c + 1, acc + RealVector.sub (compsRv, c * p + j) * RealVector.sub (gammaRv, c * q + k))
        in lp (0, 0.0) end)
      val interceptRv = RealVector.tabulate (q, fn k =>
        let
          fun lp (j, acc) =
            if j >= p then RealVector.sub (yMean, k) - acc
            else lp (j + 1, acc + RealVector.sub (xMean, j) * RealVector.sub (coefRv, j * q + k))
        in lp (0, 0.0) end)
      val rSqRv = RealVector.tabulate (q, fn k =>
        let
          val ym = RealVector.sub (yMean, k)
          val b0 = RealVector.sub (interceptRv, k)
          fun lp (i, rss, tss) =
            if i >= n then (if tss <= 1.0e~30 then 1.0 else 1.0 - rss / tss)
            else
              let
                fun dot (j, s) =
                  if j >= p then s
                  else dot (j + 1, s + RealVector.sub (xRv, i * p + j) * RealVector.sub (coefRv, j * q + k))
                val yi = RealVector.sub (yRv, i * q + k)
                val e = yi - (b0 + dot (0, 0.0))
                val d = yi - ym
              in lp (i + 1, rss + e * e, tss + d * d) end
        in lp (0, 0.0, 0.0) end)
    in
      {
        coef = Tensor.fromRealVector ([p, q], coefRv),
        intercept = Tensor.fromRealVector ([q], interceptRv),
        xMean = Tensor.fromRealVector ([p], xMean),
        yMean = Tensor.fromRealVector ([q], yMean),
        components = comps,
        scores = scores,
        explainedVarX = #explainedVarianceRatio pcaRes,
        rSquared = Tensor.fromRealVector ([q], rSqRv)
      }
    end

  (* ---- 16. Furnival-Wilson Best-Subsets & Stepwise Regression (`G02`) ---- *)

  datatype subset_criterion = SubsetAic | SubsetBic | SubsetCp | SubsetAdjR2

  type subset_entry = {
    size : int,
    features : int vector,
    rss : real,
    rSquared : real,
    adjRSquared : real,
    cp : real,
    aic : real,
    bic : real,
    coef : Tensor.f64,
    intercept : real
  }

  type best_subsets_result = {
    bestBySize : subset_entry vector,
    overallBest : subset_entry,
    nodesVisited : int,
    nodesPruned : int
  }

  datatype stepwise_direction = StepForward | StepBackward | StepBoth

  type stepwise_step = {
    step : int,
    added : bool,
    feature : int,
    score : real,
    rss : real
  }

  type stepwise_result = {
    selected : int vector,
    trace : stepwise_step vector,
    coef : Tensor.f64,
    intercept : real,
    rss : real,
    rSquared : real,
    adjRSquared : real,
    cp : real,
    aic : real,
    bic : real
  }

  (* Symmetric Gaussian sweep operator on (m x m) dense tableau for pivot index k. *)
  fun sweepCopy (tab : RealVector.vector, m : int, k : int, tol : real) : RealVector.vector option =
    let
      val piv = RealVector.sub (tab, k * m + k)
    in
      if piv <= tol then NONE
      else
        let
          val invP = 1.0 / piv
          val out = RealArray.array (m * m, 0.0)
          fun iLp i =
            if i >= m then ()
            else if i = k then (
              let
                fun jLp j =
                  if j >= m then ()
                  else if j = k then (RealArray.update (out, k * m + k, ~invP); jLp (j + 1))
                  else (RealArray.update (out, k * m + j, RealVector.sub (tab, k * m + j) * invP); jLp (j + 1))
              in jLp 0; iLp (i + 1) end
            ) else
              let
                val aik = RealVector.sub (tab, i * m + k)
                fun jLp j =
                  if j >= m then ()
                  else if j = k then (RealArray.update (out, i * m + k, aik * invP); jLp (j + 1))
                  else
                    (RealArray.update (out, i * m + j,
                       RealVector.sub (tab, i * m + j) - aik * RealVector.sub (tab, k * m + j) * invP);
                     jLp (j + 1))
              in jLp 0; iLp (i + 1) end
          val () = iLp 0
        in
          SOME (RealArray.vector out)
        end
    end

  (* Reverse sweep (remove pivot k whose diagonal entry is negative). *)
  fun unsweepCopy (tab : RealVector.vector, m : int, k : int, tol : real) : RealVector.vector option =
    let
      val piv = RealVector.sub (tab, k * m + k)
    in
      if piv >= ~tol then NONE
      else
        let
          val invP = 1.0 / piv
          val out = RealArray.array (m * m, 0.0)
          fun iLp i =
            if i >= m then ()
            else if i = k then (
              let
                fun jLp j =
                  if j >= m then ()
                  else if j = k then (RealArray.update (out, k * m + k, ~invP); jLp (j + 1))
                  else (RealArray.update (out, k * m + j, ~(RealVector.sub (tab, k * m + j) * invP)); jLp (j + 1))
              in jLp 0; iLp (i + 1) end
            ) else
              let
                val aik = RealVector.sub (tab, i * m + k)
                fun jLp j =
                  if j >= m then ()
                  else if j = k then (RealArray.update (out, i * m + k, ~(aik * invP)); jLp (j + 1))
                  else
                    (RealArray.update (out, i * m + j,
                       RealVector.sub (tab, i * m + j) - aik * RealVector.sub (tab, k * m + j) * invP);
                     jLp (j + 1))
              in jLp 0; iLp (i + 1) end
          val () = iLp 0
        in
          SOME (RealArray.vector out)
        end
    end

  fun evalSubsetMetrics (n : int, tss : real, s2Full : real, size : int, rssRaw : real)
      : {rss : real, rSquared : real, adjRSquared : real, cp : real, aic : real, bic : real} =
    let
      val rss = Real.max (0.0, rssRaw)
      val rN = Real.fromInt n
      val kParam = Real.fromInt (size + 1) (* intercept + size predictors *)
      val r2 = if tss <= 1.0e~30 then 1.0 else clamp (1.0 - rss / tss, 0.0, 1.0)
      val adjR2 =
        if n - size - 1 <= 0 then ~Real.posInf
        else 1.0 - (1.0 - r2) * Real.fromInt (n - 1) / Real.fromInt (n - size - 1)
      val cp = if s2Full <= 1.0e~30 then kParam else rss / s2Full - rN + 2.0 * kParam
      val safeRss = Real.max (1.0e~300, rss / rN)
      val aic = rN * Math.ln safeRss + 2.0 * (kParam + 1.0)
      val bic = rN * Math.ln safeRss + Math.ln rN * (kParam + 1.0)
    in
      {rss = rss, rSquared = r2, adjRSquared = adjR2, cp = cp, aic = aic, bic = bic}
    end

  (* Lower score is better across all criteria. *)
  fun criterionScore (crit : subset_criterion, m : {rss : real, rSquared : real, adjRSquared : real, cp : real, aic : real, bic : real}) : real =
    case crit of
      SubsetAic => #aic m
    | SubsetBic => #bic m
    | SubsetCp => #cp m
    | SubsetAdjR2 => ~(#adjRSquared m)

  fun fitSubsetExact (xRv : RealVector.vector, yRv : RealVector.vector, n : int, p : int, feats : int vector)
      : Tensor.f64 * real * real =
    let
      val k = Vector.length feats
      val pDes = k + 1
      val xMat = Tensor.fromRealVector ([n, pDes], RealVector.tabulate (n * pDes, fn idx =>
        let val i = idx div pDes val c = idx mod pDes
        in if c = 0 then 1.0 else RealVector.sub (xRv, i * p + Vector.sub (feats, c - 1)) end))
      val yMat = Tensor.fromRealVector ([n, 1], yRv)
      val {solution = sol, ...} = Lapack.lstsq {rcond = NONE} (xMat, yMat)
      val solRv = Tensor.toRealVector (Tensor.contiguous sol)
      val intercept = RealVector.sub (solRv, 0)
      val coefFull = RealArray.array (p, 0.0)
      val () =
        let fun lp c = if c >= k then () else (RealArray.update (coefFull, Vector.sub (feats, c), RealVector.sub (solRv, c + 1)); lp (c + 1))
        in lp 0 end
      val coefRv = RealArray.vector coefFull
      val rss =
        let
          fun iLp (i, acc) =
            if i >= n then acc
            else
              let
                fun cLp (c, pred) =
                  if c >= k then pred
                  else
                    let val f = Vector.sub (feats, c)
                    in cLp (c + 1, pred + RealVector.sub (xRv, i * p + f) * RealVector.sub (coefRv, f)) end
                val e = RealVector.sub (yRv, i) - (intercept + cLp (0, 0.0))
              in iLp (i + 1, acc + e * e) end
        in iLp (0, 0.0) end
    in
      (Tensor.fromRealVector ([p], coefRv), intercept, rss)
    end

  fun bestSubsets {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    maxSize : int option,
    criterion : subset_criterion
  } : best_subsets_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.bestSubsets x", x)
      val (ny, _, yRv) = checkVector1d ("StatsMultivar.bestSubsets y", y)
      val () =
        if ny <> n then
          StatsError.fail (StatsError.ShapeMismatch, "StatsMultivar.bestSubsets: x rows <> y length")
        else if n <= p + 1 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.bestSubsets: requires n > p + 1 observations")
        else ()
      val maxK =
        case maxSize of
          NONE => Int.min (p, n - 2)
        | SOME k =>
            if k < 1 orelse k > Int.min (p, n - 2) then
              StatsError.fail (StatsError.InvalidConfig,
                "StatsMultivar.bestSubsets: maxSize must lie in [1, min(p, n - 2)]")
            else k

      (* Center X and y, build augmented (p+1)x(p+1) cross-product matrix G. *)
      val xMean = colMeansRv (xRv, n, p)
      val yMean =
        let fun lp (i, acc) = if i >= n then acc / Real.fromInt n else lp (i + 1, acc + RealVector.sub (yRv, i))
        in lp (0, 0.0) end
      val xcRv = RealVector.tabulate (n * p, fn idx => RealVector.sub (xRv, idx) - RealVector.sub (xMean, idx mod p))
      val ycRv = RealVector.tabulate (n, fn i => RealVector.sub (yRv, i) - yMean)
      val tss = sumSqRv ycRv

      (* Order features by decreasing marginal |corr(x_j, y)| so tight bounds are discovered immediately. *)
      val permArr = Array.tabulate (p, fn j =>
        let
          fun lp (i, sxx, sxy) =
            if i >= n then (if sxx <= 1.0e~30 then 0.0 else (sxy * sxy) / sxx)
            else
              let val xij = RealVector.sub (xcRv, i * p + j)
              in lp (i + 1, sxx + xij * xij, sxy + xij * RealVector.sub (ycRv, i)) end
        in (lp (0, 0.0, 0.0), j) end)
      val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
        case Real.compare (b, a) of EQUAL => Int.compare (ia, ib) | ord => ord) permArr
      val order = Vector.tabulate (p, fn j => #2 (Array.sub (permArr, j)))

      val m = p + 1
      val gArr = RealArray.array (m * m, 0.0)
      val () =
        let
          fun aLp a =
            if a >= p then ()
            else
              let
                val oa = Vector.sub (order, a)
                fun bLp b =
                  if b > a then ()
                  else
                    let
                      val ob = Vector.sub (order, b)
                      fun iLp (i, acc) =
                        if i >= n then acc
                        else iLp (i + 1, acc + RealVector.sub (xcRv, i * p + oa) * RealVector.sub (xcRv, i * p + ob))
                      val v = iLp (0, 0.0)
                    in
                      RealArray.update (gArr, a * m + b, v);
                      RealArray.update (gArr, b * m + a, v);
                      bLp (b + 1)
                    end
                val xy =
                  let fun iLp (i, acc) = if i >= n then acc else iLp (i + 1, acc + RealVector.sub (xcRv, i * p + oa) * RealVector.sub (ycRv, i))
                  in iLp (0, 0.0) end
              in
                bLp 0;
                RealArray.update (gArr, a * m + p, xy);
                RealArray.update (gArr, p * m + a, xy);
                aLp (a + 1)
              end
          val () = aLp 0
          val () = RealArray.update (gArr, p * m + p, tss)
        in () end
      val gInit = RealArray.vector gArr
      val pivTol = 1.0e~12 * Real.max (1.0, tss)

      (* Full model tableau for lower bound and s2Full. *)
      val (gFull, fullRss) =
        let
          fun sweepAll (k, cur) =
            if k >= p then (cur, Real.max (0.0, RealVector.sub (cur, p * m + p)))
            else
              case sweepCopy (cur, m, k, pivTol) of
                SOME nxt => sweepAll (k + 1, nxt)
              | NONE => sweepAll (k + 1, cur)
        in sweepAll (0, gInit) end
      val s2Full = fullRss / Real.fromInt (n - p - 1)

      val bestRssArr = RealArray.array (maxK + 1, Real.posInf)
      val bestSubArr = Array.array (maxK + 1, Vector.fromList [] : int vector)
      val visitedRef = Array.array (1, 0)
      val prunedRef = Array.array (1, 0)
      val maxStates = #maxExactStates limits

      fun mapToOrig (chosenRev : int list) : int vector =
        let
          val arr = Array.fromList (List.map (fn idx => Vector.sub (order, idx)) chosenRev)
          val () = ArraySort.sortInPlace Int.compare arr
        in Array.vector arr end

      fun maxBoundInRange (lo : int, hi : int) : real =
        let
          fun lp (s, mx) =
            if s > hi then mx
            else lp (s + 1, Real.max (mx, RealArray.sub (bestRssArr, s)))
        in lp (lo, ~1.0) end

      (* Furnival-Wilson dual-tableau branch-and-bound:
         incTab has `chosen` swept in; excTab has `chosen U [idx..p-1]` swept in (lower bound!). *)
      fun dfs (idx : int, kChosen : int, chosen : int list, incTab : RealVector.vector, excTab : RealVector.vector) : unit =
        let
          val vCnt = Array.sub (visitedRef, 0) + 1
          val () =
            if vCnt > maxStates then
              StatsError.fail (StatsError.LimitExceeded,
                "StatsMultivar.bestSubsets: search tree exceeded StatsLimits.maxExactStates")
            else Array.update (visitedRef, 0, vCnt)
          val rem = p - idx
          val minReach = Int.max (1, kChosen)
          val maxReach = Int.min (maxK, kChosen + rem)
          val lowerBound = Real.max (0.0, RealVector.sub (excTab, p * m + p))
        in
          if maxReach < minReach then ()
          else if lowerBound >= maxBoundInRange (minReach, maxReach) - 1.0e~12 then
            Array.update (prunedRef, 0, Array.sub (prunedRef, 0) + 1)
          else if idx >= p orelse kChosen >= maxK then ()
          else
            let
              (* Branch 1: Include variable `idx`. *)
              val () =
                case sweepCopy (incTab, m, idx, pivTol) of
                  NONE => ()
                | SOME incNext =>
                    let
                      val newK = kChosen + 1
                      val newChosen = idx :: chosen
                      val rssHere = Real.max (0.0, RealVector.sub (incNext, p * m + p))
                      val () =
                        if rssHere < RealArray.sub (bestRssArr, newK) then (
                          RealArray.update (bestRssArr, newK, rssHere);
                          Array.update (bestSubArr, newK, mapToOrig newChosen)
                        ) else ()
                    in
                      if newK < maxK andalso idx + 1 < p then
                        dfs (idx + 1, newK, newChosen, incNext, excTab)
                      else ()
                    end
              (* Branch 2: Exclude variable `idx` (unsweep from excTab to tighten lower bound!). *)
              val excNext =
                case unsweepCopy (excTab, m, idx, pivTol) of
                  SOME t => t
                | NONE => excTab
            in
              if idx + 1 < p andalso kChosen + (p - idx - 1) >= 1 then
                dfs (idx + 1, kChosen, chosen, incTab, excNext)
              else ()
            end
        end

      val () = dfs (0, 0, [], gInit, gFull)

      val entries = Vector.tabulate (maxK, fn idx =>
        let
          val sz = idx + 1
          val feats = Array.sub (bestSubArr, sz)
          val (coefT, b0, rssExact) = fitSubsetExact (xRv, yRv, n, p, feats)
          val met = evalSubsetMetrics (n, tss, s2Full, sz, rssExact)
        in
          {
            size = sz,
            features = feats,
            rss = #rss met,
            rSquared = #rSquared met,
            adjRSquared = #adjRSquared met,
            cp = #cp met,
            aic = #aic met,
            bic = #bic met,
            coef = coefT,
            intercept = b0
          }
        end)

      val overallBest =
        let
          fun lp (i, bestE, bestS) =
            if i >= maxK then bestE
            else
              let
                val e = Vector.sub (entries, i)
                val sc = criterionScore (criterion, {
                  rss = #rss e, rSquared = #rSquared e, adjRSquared = #adjRSquared e,
                  cp = #cp e, aic = #aic e, bic = #bic e
                })
              in if sc < bestS then lp (i + 1, e, sc) else lp (i + 1, bestE, bestS) end
          val e0 = Vector.sub (entries, 0)
          val s0 = criterionScore (criterion, {
            rss = #rss e0, rSquared = #rSquared e0, adjRSquared = #adjRSquared e0,
            cp = #cp e0, aic = #aic e0, bic = #bic e0
          })
        in lp (1, e0, s0) end
    in
      {
        bestBySize = entries,
        overallBest = overallBest,
        nodesVisited = Array.sub (visitedRef, 0),
        nodesPruned = Array.sub (prunedRef, 0)
      }
    end

  fun stepwiseRegression {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    direction : stepwise_direction,
    criterion : subset_criterion,
    maxSteps : int option
  } : stepwise_result =
    let
      val () = StatsLimits.validate limits
      val (n, p, _, xRv) = checkMatrix2d (SOME limits, "StatsMultivar.stepwiseRegression x", x)
      val (ny, _, yRv) = checkVector1d ("StatsMultivar.stepwiseRegression y", y)
      val () =
        if ny <> n then
          StatsError.fail (StatsError.ShapeMismatch, "StatsMultivar.stepwiseRegression: x rows <> y length")
        else if n <= p + 1 then
          StatsError.fail (StatsError.InsufficientData,
            "StatsMultivar.stepwiseRegression: requires n > p + 1 observations")
        else ()
      val stepLim =
        case maxSteps of
          NONE => Int.min (#maxIter limits, 4 * p + 10)
        | SOME s => (checkIterLimit (SOME limits, "StatsMultivar.stepwiseRegression maxSteps", s); s)

      val yMean =
        let fun lp (i, acc) = if i >= n then acc / Real.fromInt n else lp (i + 1, acc + RealVector.sub (yRv, i))
        in lp (0, 0.0) end
      val tss =
        let fun lp (i, acc) = if i >= n then acc else let val d = RealVector.sub (yRv, i) - yMean in lp (i + 1, acc + d * d) end
        in lp (0, 0.0) end
      val allFeats = Vector.tabulate (p, fn j => j)
      val (_, _, fullRss) = fitSubsetExact (xRv, yRv, n, p, allFeats)
      val s2Full = fullRss / Real.fromInt (n - p - 1)

      fun evalSet (active : bool array) : real * real * int vector =
        let
          val featsList =
            let fun lp (j, acc) = if j >= p then List.rev acc else lp (j + 1, if Array.sub (active, j) then j :: acc else acc)
            in lp (0, []) end
          val feats = Vector.fromList featsList
          val (_, _, rss) =
            if Vector.length feats = 0 then (Tensor.zeros TensorDtype.f64 [p], yMean, tss)
            else fitSubsetExact (xRv, yRv, n, p, feats)
          val met = evalSubsetMetrics (n, tss, s2Full, Vector.length feats, rss)
        in
          (criterionScore (criterion, met), rss, feats)
        end

      val active = Array.array (p, direction = StepBackward)
      val (initScore, _, _) = evalSet active

      fun stepLoop (st : int, curScore : real, traceAcc : stepwise_step list) : stepwise_step vector =
        if st >= stepLim then Vector.fromList (List.rev traceAcc)
        else
          let
            val allowAdd = (direction = StepForward orelse direction = StepBoth)
            val allowDrop = (direction = StepBackward orelse direction = StepBoth)
            fun bestAdd (j, bestOpt) =
              if j >= p then bestOpt
              else if Array.sub (active, j) then bestAdd (j + 1, bestOpt)
              else
                let
                  val () = Array.update (active, j, true)
                  val (sc, rss, _) = evalSet active
                  val () = Array.update (active, j, false)
                  val bestOpt' =
                    case bestOpt of
                      NONE => SOME (j, sc, rss)
                    | SOME (_, bs, _) => if sc < bs then SOME (j, sc, rss) else bestOpt
                in bestAdd (j + 1, bestOpt') end
            fun bestDrop (j, bestOpt) =
              if j >= p then bestOpt
              else if not (Array.sub (active, j)) then bestDrop (j + 1, bestOpt)
              else
                let
                  val () = Array.update (active, j, false)
                  val (sc, rss, _) = evalSet active
                  val () = Array.update (active, j, true)
                  val bestOpt' =
                    case bestOpt of
                      NONE => SOME (j, sc, rss)
                    | SOME (_, bs, _) => if sc < bs then SOME (j, sc, rss) else bestOpt
                in bestDrop (j + 1, bestOpt') end
            val addCand = if allowAdd then bestAdd (0, NONE) else NONE
            val dropCand = if allowDrop then bestDrop (0, NONE) else NONE
            val chosen =
              case (addCand, dropCand) of
                (SOME (ja, sa, ra), SOME (jd, sd, rd)) =>
                  if sa <= sd andalso sa < curScore - 1.0e~10 then SOME (true, ja, sa, ra)
                  else if sd < curScore - 1.0e~10 then SOME (false, jd, sd, rd)
                  else NONE
              | (SOME (ja, sa, ra), NONE) =>
                  if sa < curScore - 1.0e~10 then SOME (true, ja, sa, ra) else NONE
              | (NONE, SOME (jd, sd, rd)) =>
                  if sd < curScore - 1.0e~10 then SOME (false, jd, sd, rd) else NONE
              | (NONE, NONE) => NONE
          in
            case chosen of
              NONE => Vector.fromList (List.rev traceAcc)
            | SOME (isAdd, feat, newSc, newRss) => (
                Array.update (active, feat, isAdd);
                stepLoop (st + 1, newSc,
                  {step = st + 1, added = isAdd, feature = feat, score = newSc, rss = newRss} :: traceAcc)
              )
          end

      val trace = stepLoop (0, initScore, [])
      val (_, _, selFeats) = evalSet active
      val (coefT, intercept, rssFin) =
        if Vector.length selFeats = 0 then (Tensor.zeros TensorDtype.f64 [p], yMean, tss)
        else fitSubsetExact (xRv, yRv, n, p, selFeats)
      val met = evalSubsetMetrics (n, tss, s2Full, Vector.length selFeats, rssFin)
    in
      {
        selected = selFeats,
        trace = trace,
        coef = coefT,
        intercept = intercept,
        rss = #rss met,
        rSquared = #rSquared met,
        adjRSquared = #adjRSquared met,
        cp = #cp met,
        aic = #aic met,
        bic = #bic met
      }
    end
end

