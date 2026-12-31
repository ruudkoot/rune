(* Shared pure Standard ML '97 Linear and Quadratic Discriminant Analysis
   (`LDA` and `QDA`) with optional covariance shrinkage and Fisher canonical
   variate projection (docs/plans/math/nag/stats-g.md, P8.M1).

   Implements: STATS_DISCRIM *)
structure StatsDiscrim :> STATS_DISCRIM =
struct
  datatype lda_fit = LdaFit of {
    classes : Int64.int vector,
    priors : RealVector.vector,
    means : RealVector.vector,     (* [k, p] *)
    pooledCov : Tensor.f64,        (* [p, p] *)
    pooledInv : RealVector.vector, (* [p, p] *)
    scalings : Tensor.f64,         (* [p, r] *)
    explainedRatio : Tensor.f64,   (* [r] *)
    overallMean : RealVector.vector,
    nSamples : int,
    nFeatures : int
  }

  datatype qda_fit = QdaFit of {
    classes : Int64.int vector,
    priors : RealVector.vector,
    means : RealVector.vector,           (* [k, p] *)
    covariances : Tensor.f64,            (* [k, p, p] *)
    chols : RealVector.vector vector,    (* k lower [p, p] Cholesky factors *)
    logDets : RealVector.vector,         (* [k] *)
    nSamples : int,
    nFeatures : int
  }

  fun checkFiniteMat (limOpt : StatsLimits.t option, name : string, x : Tensor.f64)
      : int * int * RealVector.vector =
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
            if n > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, name ^ ": rows exceed maxSamples")
            else if p > #maxFeatures lim then
              StatsError.fail (StatsError.LimitExceeded, name ^ ": features exceed maxFeatures")
            else ()
      val rv = Tensor.toRealVector (Tensor.contiguous x)
      val () =
        if RealVector.all Real.isFinite rv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite values")
    in
      (n, p, rv)
    end

  fun groupClasses (name : string, n : int, y : Tensor.i64) : Int64.int vector * int vector vector =
    let
      val ny =
        case Tensor.shape y of
          [m] => m
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": y must be 1-D vector")
      val () =
        if ny <> n then
          StatsError.fail (StatsError.ShapeMismatch, name ^ ": x rows <> y length")
        else ()
      val yv = Tensor.toVector (Tensor.contiguous y)
      val pairs = Array.tabulate (n, fn i => (Vector.sub (yv, i), i))
      val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
        case Int64.compare (a, b) of EQUAL => Int.compare (ia, ib) | ord => ord) pairs
      fun collect (i, lbls, bkts) =
        if i >= n then (Vector.fromList (List.rev lbls), Vector.fromList (List.rev bkts))
        else
          let
            val l = #1 (Array.sub (pairs, i))
            fun scan (j, acc) =
              if j < n andalso #1 (Array.sub (pairs, j)) = l then
                scan (j + 1, #2 (Array.sub (pairs, j)) :: acc)
              else (j, Vector.fromList (List.rev acc))
            val (nxt, b) = scan (i, [])
          in collect (nxt, l :: lbls, b :: bkts) end
      val (labels, buckets) = collect (0, [], [])
      val () =
        if Vector.length labels < 2 then
          StatsError.fail (StatsError.InsufficientData, name ^ ": requires at least 2 distinct classes")
        else ()
    in
      (labels, buckets)
    end

  fun validatePriors (name : string, k : int, buckets : int vector vector, n : int, priorsOpt : RealVector.vector option)
      : RealVector.vector =
    case priorsOpt of
      NONE => RealVector.tabulate (k, fn c => Real.fromInt (Vector.length (Vector.sub (buckets, c))) / Real.fromInt n)
    | SOME pr =>
        let
          val () =
            if RealVector.length pr <> k then
              StatsError.fail (StatsError.ShapeMismatch, name ^ ": priors length must match number of classes")
            else ()
          val s =
            let
              fun lp (c, acc) =
                if c >= k then acc
                else
                  let val v = RealVector.sub (pr, c)
                  in
                    if not (Real.isFinite v) orelse v <= 0.0 then
                      StatsError.fail (StatsError.InvalidConfig, name ^ ": priors must be finite and strictly positive")
                    else lp (c + 1, acc + v)
                  end
            in lp (0, 0.0) end
          val () =
            if Real.abs (s - 1.0) > 1.0e~6 then
              StatsError.fail (StatsError.InvalidConfig, name ^ ": priors must sum to 1.0")
            else ()
        in
          RealVector.map (fn v => v / s) pr
        end

  fun softmaxRow (logits : RealArray.array, k : int, out : RealArray.array, base : int) : unit =
    let
      val mx =
        let fun lp (c, m) = if c >= k then m else lp (c + 1, Real.max (m, RealArray.sub (logits, c)))
        in lp (1, RealArray.sub (logits, 0)) end
      val sumE =
        let
          fun lp (c, acc) =
            if c >= k then acc
            else
              let val e = Math.exp (RealArray.sub (logits, c) - mx)
              in RealArray.update (out, base + c, e); lp (c + 1, acc + e) end
        in lp (0, 0.0) end
      fun norm c =
        if c >= k then ()
        else (RealArray.update (out, base + c, RealArray.sub (out, base + c) / sumE); norm (c + 1))
    in
      norm 0
    end

  fun fitLda {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.i64,
    priors : RealVector.vector option,
    shrinkage : real option
  } : lda_fit =
    let
      val () = StatsLimits.validate limits
      val (n, p, xRv) = checkFiniteMat (SOME limits, "StatsDiscrim.fitLda", x)
      val (classes, buckets) = groupClasses ("StatsDiscrim.fitLda", n, y)
      val k = Vector.length classes
      val () =
        if n <= k then
          StatsError.fail (StatsError.InsufficientData, "StatsDiscrim.fitLda: requires n > nClasses")
        else ()
      val shrinkVal =
        case shrinkage of
          NONE => 0.0
        | SOME s =>
            if not (Real.isFinite s) orelse s < 0.0 orelse s > 1.0 then
              StatsError.fail (StatsError.InvalidConfig, "StatsDiscrim.fitLda: shrinkage must lie in [0, 1]")
            else s
      val pr = validatePriors ("StatsDiscrim.fitLda", k, buckets, n, priors)

      (* Class means [k, p] and pooled within-class covariance [p, p]. *)
      val meansArr = RealArray.array (k * p, 0.0)
      val swArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val b = Vector.sub (buckets, c)
                val nc = Vector.length b
                val rnc = Real.fromInt nc
                val () =
                  let
                    fun iLp i =
                      if i >= nc then ()
                      else
                        let val row = Vector.sub (b, i) * p
                            fun jLp j = if j >= p then () else (RealArray.update (meansArr, c * p + j, RealArray.sub (meansArr, c * p + j) + RealVector.sub (xRv, row + j)); jLp (j + 1))
                        in jLp 0; iLp (i + 1) end
                  in
                    iLp 0;
                    let fun jLp j = if j >= p then () else (RealArray.update (meansArr, c * p + j, RealArray.sub (meansArr, c * p + j) / rnc); jLp (j + 1))
                    in jLp 0 end
                  end
                val () =
                  let
                    fun iLp i =
                      if i >= nc then ()
                      else
                        let val row = Vector.sub (b, i) * p
                            fun aLp a =
                              if a >= p then ()
                              else
                                let val da = RealVector.sub (xRv, row + a) - RealArray.sub (meansArr, c * p + a)
                                    fun bLp bIdx =
                                      if bIdx >= p then ()
                                      else
                                        let val db = RealVector.sub (xRv, row + bIdx) - RealArray.sub (meansArr, c * p + bIdx)
                                        in RealArray.update (swArr, a * p + bIdx, RealArray.sub (swArr, a * p + bIdx) + da * db); bLp (bIdx + 1) end
                                in bLp 0; aLp (a + 1) end
                        in aLp 0; iLp (i + 1) end
                  in iLp 0 end
              in cLp (c + 1) end
        in cLp 0 end
      val invDf = 1.0 / Real.fromInt (n - k)
      val () =
        let fun lp idx = if idx >= p * p then () else (RealArray.update (swArr, idx, RealArray.sub (swArr, idx) * invDf); lp (idx + 1))
        in lp 0 end
      val () =
        if shrinkVal > 0.0 then
          let
            val trMean =
              let fun lp (j, acc) = if j >= p then acc / Real.fromInt p else lp (j + 1, acc + RealArray.sub (swArr, j * p + j))
              in lp (0, 0.0) end
            fun lp idx =
              if idx >= p * p then ()
              else
                let val i = idx div p val j = idx mod p
                    val target = if i = j then trMean else 0.0
                in
                  RealArray.update (swArr, idx, (1.0 - shrinkVal) * RealArray.sub (swArr, idx) + shrinkVal * target);
                  lp (idx + 1)
                end
          in lp 0 end
        else ()
      val pooledCov = Tensor.fromRealVector ([p, p], RealArray.vector swArr)
      val pooledChol =
        Lapack.cholesky {uplo = Lapack.Lower} pooledCov
        handle TensorError.TensorError _ =>
          StatsError.fail (StatsError.SingularMatrix,
            "StatsDiscrim.fitLda: pooled covariance matrix is singular (consider specifying shrinkage)")
      val pooledInvT = Lapack.choleskyInv {uplo = Lapack.Lower} pooledChol
      val pooledInvRv = Tensor.toRealVector (Tensor.contiguous pooledInvT)
      val meansRv = RealArray.vector meansArr

      (* Prior-weighted grand mean and between-class scatter Sb for Fisher canonical variates. *)
      val grandMean = RealVector.tabulate (p, fn j =>
        let fun cLp (c, acc) = if c >= k then acc else cLp (c + 1, acc + RealVector.sub (pr, c) * RealVector.sub (meansRv, c * p + j))
        in cLp (0, 0.0) end)
      val sbArr = RealArray.array (p * p, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val w = RealVector.sub (pr, c)
                fun aLp a =
                  if a >= p then ()
                  else
                    let val da = RealVector.sub (meansRv, c * p + a) - RealVector.sub (grandMean, a)
                        fun bLp bIdx =
                          if bIdx >= p then ()
                          else
                            let val db = RealVector.sub (meansRv, c * p + bIdx) - RealVector.sub (grandMean, bIdx)
                            in RealArray.update (sbArr, a * p + bIdx, RealArray.sub (sbArr, a * p + bIdx) + w * da * db); bLp (bIdx + 1) end
                    in bLp 0; aLp (a + 1) end
              in aLp 0; cLp (c + 1) end
        in cLp 0 end
      val sbMat = Tensor.fromRealVector ([p, p], RealArray.vector sbArr)
      val tmp = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (pooledChol, sbMat)
      val symB = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (pooledChol, Tensor.transpose2d tmp)
      val symBExact = Tensor.mul (Tensor.add (symB, Tensor.transpose2d symB), Tensor.scalar TensorDtype.f64 0.5)
      val {values = valsT, vectors = vecsT} = Lapack.eigh {uplo = Lapack.Lower} symBExact
      val valsRv = Tensor.toRealVector (Tensor.contiguous valsT)
      val vecsRv = Tensor.toRealVector (Tensor.contiguous vecsT)
      val rMax = Int.min (k - 1, p)
      (* Descending top rMax eigenvectors mapped back by L^{-T}. *)
      val topV = Tensor.fromRealVector ([p, rMax], RealVector.tabulate (p * rMax, fn idx =>
        let val row = idx div rMax val col = idx mod rMax
        in RealVector.sub (vecsRv, row * p + (p - 1 - col)) end))
      val scalings = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.Trans, unitDiag = false} (pooledChol, topV)
      val evTop = RealVector.tabulate (rMax, fn c => Real.max (0.0, RealVector.sub (valsRv, p - 1 - c)))
      val evSum = RealVector.foldl (op +) 0.0 evTop
      val evRatio = RealVector.tabulate (rMax, fn c =>
        if evSum <= 1.0e~30 then 0.0 else RealVector.sub (evTop, c) / evSum)
    in
      LdaFit {
        classes = classes,
        priors = pr,
        means = meansRv,
        pooledCov = pooledCov,
        pooledInv = pooledInvRv,
        scalings = scalings,
        explainedRatio = Tensor.fromRealVector ([rMax], evRatio),
        overallMean = grandMean,
        nSamples = n,
        nFeatures = p
      }
    end

  fun predictProbaLda (LdaFit f) (xNew : Tensor.f64) : Tensor.f64 =
    let
      val (m, p, xRv) = checkFiniteMat (NONE, "StatsDiscrim.predictProbaLda", xNew)
      val () =
        if p <> #nFeatures f then
          StatsError.fail (StatsError.ShapeMismatch, "StatsDiscrim.predictProbaLda: feature count mismatch")
        else ()
      val k = Vector.length (#classes f)
      val inv = #pooledInv f
      val means = #means f
      val pr = #priors f
      (* Precompute w_c = Sigma^{-1} mu_c and b_c = -0.5 mu_c^T Sigma^{-1} mu_c + ln pi_c *)
      val wArr = RealArray.array (k * p, 0.0)
      val bArr = RealArray.array (k, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                fun jLp (j, quadAcc) =
                  if j >= p then RealArray.update (bArr, c, ~0.5 * quadAcc + Math.ln (RealVector.sub (pr, c)))
                  else
                    let
                      fun lLp (l, s) =
                        if l >= p then s
                        else lLp (l + 1, s + RealVector.sub (inv, j * p + l) * RealVector.sub (means, c * p + l))
                      val wVal = lLp (0, 0.0)
                    in
                      RealArray.update (wArr, c * p + j, wVal);
                      jLp (j + 1, quadAcc + RealVector.sub (means, c * p + j) * wVal)
                    end
              in jLp (0, 0.0); cLp (c + 1) end
        in cLp 0 end
      val outArr = RealArray.array (m * k, 0.0)
      val logits = RealArray.array (k, 0.0)
      val () =
        let
          fun iLp i =
            if i >= m then ()
            else
              let
                fun cLp c =
                  if c >= k then ()
                  else
                    let
                      fun jLp (j, s) =
                        if j >= p then s
                        else jLp (j + 1, s + RealVector.sub (xRv, i * p + j) * RealArray.sub (wArr, c * p + j))
                    in
                      RealArray.update (logits, c, jLp (0, RealArray.sub (bArr, c)));
                      cLp (c + 1)
                    end
              in
                cLp 0;
                softmaxRow (logits, k, outArr, i * k);
                iLp (i + 1)
              end
        in iLp 0 end
    in
      Tensor.fromRealVector ([m, k], RealArray.vector outArr)
    end

  fun predictLda (fit as LdaFit f) (xNew : Tensor.f64) : Tensor.i64 =
    let
      val prob = predictProbaLda fit xNew
      val m = Tensor.dim (prob, 0)
      val k = Vector.length (#classes f)
      val pRv = Tensor.toRealVector (Tensor.contiguous prob)
      val labels = List.tabulate (m, fn i =>
        let
          fun lp (c, bestC, bestP) =
            if c >= k then Vector.sub (#classes f, bestC)
            else
              let val v = RealVector.sub (pRv, i * k + c)
              in if v > bestP then lp (c + 1, c, v) else lp (c + 1, bestC, bestP) end
        in lp (1, 0, RealVector.sub (pRv, i * k)) end)
    in
      Tensor.fromList TensorDtype.i64 ([m], labels)
    end

  fun transformLda (LdaFit f) {xNew : Tensor.f64, nComponents : int option} : Tensor.f64 =
    let
      val (m, p, xRv) = checkFiniteMat (NONE, "StatsDiscrim.transformLda", xNew)
      val () =
        if p <> #nFeatures f then
          StatsError.fail (StatsError.ShapeMismatch, "StatsDiscrim.transformLda: feature count mismatch")
        else ()
      val rMax = Tensor.dim (#scalings f, 1)
      val r =
        case nComponents of
          NONE => rMax
        | SOME c =>
            if c < 1 orelse c > rMax then
              StatsError.fail (StatsError.InvalidConfig, "StatsDiscrim.transformLda: nComponents out of range")
            else c
      val om = #overallMean f
      val xc = Tensor.fromRealVector ([m, p], RealVector.tabulate (m * p, fn idx =>
        RealVector.sub (xRv, idx) - RealVector.sub (om, idx mod p)))
      val scSub =
        if r = rMax then #scalings f
        else Tensor.slice (#scalings f, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME r, step = SOME 1}])
    in
      Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = xc, b = scSub, beta = 0.0, c = NONE}
    end

  fun ldaSummary (LdaFit f) =
    let val k = Vector.length (#classes f)
    in {
      classes = Tensor.fromList TensorDtype.i64 ([k], Vector.foldr (op ::) [] (#classes f)),
      priors = Tensor.fromRealVector ([k], #priors f),
      means = Tensor.fromRealVector ([k, #nFeatures f], #means f),
      pooledCov = #pooledCov f,
      scalings = #scalings f,
      explainedVarianceRatio = #explainedRatio f,
      nSamples = #nSamples f,
      nFeatures = #nFeatures f
    } end

  fun fitQda {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.i64,
    priors : RealVector.vector option,
    regParam : real
  } : qda_fit =
    let
      val () = StatsLimits.validate limits
      val (n, p, xRv) = checkFiniteMat (SOME limits, "StatsDiscrim.fitQda", x)
      val (classes, buckets) = groupClasses ("StatsDiscrim.fitQda", n, y)
      val k = Vector.length classes
      val () =
        if not (Real.isFinite regParam) orelse regParam < 0.0 orelse regParam > 1.0 then
          StatsError.fail (StatsError.InvalidConfig, "StatsDiscrim.fitQda: regParam must lie in [0, 1]")
        else ()
      val pr = validatePriors ("StatsDiscrim.fitQda", k, buckets, n, priors)
      val meansArr = RealArray.array (k * p, 0.0)
      val covsAll = RealArray.array (k * p * p, 0.0)
      val logDetsArr = RealArray.array (k, 0.0)
      val chols = Vector.tabulate (k, fn c =>
        let
          val b = Vector.sub (buckets, c)
          val nc = Vector.length b
          val () =
            if nc < 2 then
              StatsError.fail (StatsError.InsufficientData,
                "StatsDiscrim.fitQda: each class requires at least 2 observations")
            else ()
          val rnc = Real.fromInt nc
          val () =
            let
              fun iLp i =
                if i >= nc then ()
                else
                  let val row = Vector.sub (b, i) * p
                      fun jLp j = if j >= p then () else (RealArray.update (meansArr, c * p + j, RealArray.sub (meansArr, c * p + j) + RealVector.sub (xRv, row + j)); jLp (j + 1))
                  in jLp 0; iLp (i + 1) end
            in
              iLp 0;
              let fun jLp j = if j >= p then () else (RealArray.update (meansArr, c * p + j, RealArray.sub (meansArr, c * p + j) / rnc); jLp (j + 1))
              in jLp 0 end
            end
          val sArr = RealArray.array (p * p, 0.0)
          val () =
            let
              fun iLp i =
                if i >= nc then ()
                else
                  let val row = Vector.sub (b, i) * p
                      fun aLp a =
                        if a >= p then ()
                        else
                          let val da = RealVector.sub (xRv, row + a) - RealArray.sub (meansArr, c * p + a)
                              fun bLp bIdx =
                                if bIdx >= p then ()
                                else
                                  let val db = RealVector.sub (xRv, row + bIdx) - RealArray.sub (meansArr, c * p + bIdx)
                                  in RealArray.update (sArr, a * p + bIdx, RealArray.sub (sArr, a * p + bIdx) + da * db); bLp (bIdx + 1) end
                          in bLp 0; aLp (a + 1) end
                  in aLp 0; iLp (i + 1) end
              val () = iLp 0
              val invDf = 1.0 / Real.fromInt (nc - 1)
              fun sc idx =
                if idx >= p * p then ()
                else
                  let val i = idx div p val j = idx mod p
                      val raw = RealArray.sub (sArr, idx) * invDf
                      val v = (1.0 - regParam) * raw + (if i = j then regParam else 0.0)
                  in
                    RealArray.update (sArr, idx, v);
                    RealArray.update (covsAll, c * p * p + idx, v);
                    sc (idx + 1)
                  end
            in sc 0 end
          val sMat = Tensor.fromRealVector ([p, p], RealArray.vector sArr)
          val chol =
            Lapack.cholesky {uplo = Lapack.Lower} sMat
            handle TensorError.TensorError _ =>
              StatsError.fail (StatsError.SingularMatrix,
                "StatsDiscrim.fitQda: class covariance matrix is singular (consider positive regParam)")
          val cRv = Tensor.toRealVector (Tensor.contiguous chol)
          val ld =
            let fun lp (j, acc) = if j >= p then 2.0 * acc else lp (j + 1, acc + Math.ln (RealVector.sub (cRv, j * p + j)))
            in lp (0, 0.0) end
          val () = RealArray.update (logDetsArr, c, ld)
        in cRv end)
    in
      QdaFit {
        classes = classes,
        priors = pr,
        means = RealArray.vector meansArr,
        covariances = Tensor.fromRealVector ([k, p, p], RealArray.vector covsAll),
        chols = chols,
        logDets = RealArray.vector logDetsArr,
        nSamples = n,
        nFeatures = p
      }
    end

  fun forwardSolveLower (lRv : RealVector.vector, p : int, rhs : RealArray.array) : real =
    let
      val y = RealArray.array (p, 0.0)
      fun iLp (i, ss) =
        if i >= p then ss
        else
          let
            fun jLp (j, acc) =
              if j >= i then acc
              else jLp (j + 1, acc + RealVector.sub (lRv, i * p + j) * RealArray.sub (y, j))
            val yi = (RealArray.sub (rhs, i) - jLp (0, 0.0)) / RealVector.sub (lRv, i * p + i)
          in
            RealArray.update (y, i, yi);
            iLp (i + 1, ss + yi * yi)
          end
    in iLp (0, 0.0) end

  fun predictProbaQda (QdaFit f) (xNew : Tensor.f64) : Tensor.f64 =
    let
      val (m, p, xRv) = checkFiniteMat (NONE, "StatsDiscrim.predictProbaQda", xNew)
      val () =
        if p <> #nFeatures f then
          StatsError.fail (StatsError.ShapeMismatch, "StatsDiscrim.predictProbaQda: feature count mismatch")
        else ()
      val k = Vector.length (#classes f)
      val means = #means f
      val pr = #priors f
      val chols = #chols f
      val lds = #logDets f
      val outArr = RealArray.array (m * k, 0.0)
      val logits = RealArray.array (k, 0.0)
      val diffArr = RealArray.array (p, 0.0)
      val () =
        let
          fun iLp i =
            if i >= m then ()
            else
              let
                fun cLp c =
                  if c >= k then ()
                  else
                    let
                      fun jLp j =
                        if j >= p then ()
                        else (RealArray.update (diffArr, j, RealVector.sub (xRv, i * p + j) - RealVector.sub (means, c * p + j)); jLp (j + 1))
                      val () = jLp 0
                      val quad = forwardSolveLower (Vector.sub (chols, c), p, diffArr)
                      val logp = ~0.5 * (RealVector.sub (lds, c) + quad) + Math.ln (RealVector.sub (pr, c))
                    in
                      RealArray.update (logits, c, logp);
                      cLp (c + 1)
                    end
              in
                cLp 0;
                softmaxRow (logits, k, outArr, i * k);
                iLp (i + 1)
              end
        in iLp 0 end
    in
      Tensor.fromRealVector ([m, k], RealArray.vector outArr)
    end

  fun predictQda (fit as QdaFit f) (xNew : Tensor.f64) : Tensor.i64 =
    let
      val prob = predictProbaQda fit xNew
      val m = Tensor.dim (prob, 0)
      val k = Vector.length (#classes f)
      val pRv = Tensor.toRealVector (Tensor.contiguous prob)
      val labels = List.tabulate (m, fn i =>
        let
          fun lp (c, bestC, bestP) =
            if c >= k then Vector.sub (#classes f, bestC)
            else
              let val v = RealVector.sub (pRv, i * k + c)
              in if v > bestP then lp (c + 1, c, v) else lp (c + 1, bestC, bestP) end
        in lp (1, 0, RealVector.sub (pRv, i * k)) end)
    in
      Tensor.fromList TensorDtype.i64 ([m], labels)
    end

  fun qdaSummary (QdaFit f) =
    let val k = Vector.length (#classes f)
    in {
      classes = Tensor.fromList TensorDtype.i64 ([k], Vector.foldr (op ::) [] (#classes f)),
      priors = Tensor.fromRealVector ([k], #priors f),
      means = Tensor.fromRealVector ([k, #nFeatures f], #means f),
      covariances = #covariances f,
      nSamples = #nSamples f,
      nFeatures = #nFeatures f
    } end
end
