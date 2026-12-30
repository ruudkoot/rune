(* Shared pure Standard ML '97 Gaussian Mixture Models (`GMM`) with EM
   estimation plus unified K-Means and Hierarchical clustering wrappers
   (docs/plans/math/nag/stats-g.md, P8.M1).

   Implements: STATS_CLUSTER *)
structure StatsCluster :> STATS_CLUSTER =
struct
  datatype cov_type = FullCov | TiedCov | DiagCov | SphericalCov

  datatype gmm_fit = GmmFit of {
    k : int,
    nSamples : int,
    nFeatures : int,
    covType : cov_type,
    weights : RealVector.vector,         (* [k] *)
    means : RealVector.vector,           (* [k, p] *)
    covariances : RealVector.vector,     (* [k, p, p] *)
    chols : RealVector.vector vector,    (* k lower [p, p] *)
    logDets : RealVector.vector,         (* [k] *)
    logLik : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  val lnTwoPi = Math.ln (2.0 * Math.pi)

  fun checkMat (limOpt : StatsLimits.t option, name : string, x : Tensor.f64)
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
    in (n, p, rv) end

  fun cholAndLogDet (matRv : RealVector.vector, p : int, reg : real) : RealVector.vector * real =
    let
      val regRv = RealVector.tabulate (p * p, fn idx =>
        let val i = idx div p val j = idx mod p
            val v = 0.5 * (RealVector.sub (matRv, i * p + j) + RealVector.sub (matRv, j * p + i))
        in if i = j then v + reg else v end)
      fun attempt bump =
        let
          val mT = Tensor.fromRealVector ([p, p], RealVector.tabulate (p * p, fn idx =>
            let val i = idx div p val j = idx mod p
            in RealVector.sub (regRv, idx) + (if i = j then bump else 0.0) end))
          val chol = Lapack.cholesky {uplo = Lapack.Lower} mT
          val cRv = Tensor.toRealVector (Tensor.contiguous chol)
          val ld =
            let fun lp (j, acc) = if j >= p then 2.0 * acc else lp (j + 1, acc + Math.ln (RealVector.sub (cRv, j * p + j)))
            in lp (0, 0.0) end
        in (cRv, ld) end
    in
      attempt 0.0
      handle TensorError.TensorError _ =>
        (attempt (Real.max (1.0e~6, 10.0 * reg))
         handle TensorError.TensorError _ => attempt 1.0e~3)
    end

  fun forwardQuad (lRv : RealVector.vector, p : int, diff : RealArray.array) : real =
    let
      val y = RealArray.array (p, 0.0)
      fun iLp (i, ss) =
        if i >= p then ss
        else
          let
            fun jLp (j, acc) = if j >= i then acc else jLp (j + 1, acc + RealVector.sub (lRv, i * p + j) * RealArray.sub (y, j))
            val yi = (RealArray.sub (diff, i) - jLp (0, 0.0)) / RealVector.sub (lRv, i * p + i)
          in RealArray.update (y, i, yi); iLp (i + 1, ss + yi * yi) end
    in iLp (0, 0.0) end

  fun eStep (xRv : RealVector.vector, n : int, p : int, k : int,
             weights : RealVector.vector, means : RealVector.vector,
             chols : RealVector.vector vector, logDets : RealVector.vector)
      : RealVector.vector * RealVector.vector * real =
    let
      val respArr = RealArray.array (n * k, 0.0)
      val logDensArr = RealArray.array (n, 0.0)
      val diffArr = RealArray.array (p, 0.0)
      val rowLog = RealArray.array (k, 0.0)
      val constTerm = Real.fromInt p * lnTwoPi
      fun iLp (i, totLl) =
        if i >= n then totLl
        else
          let
            fun cLp (c, mx) =
              if c >= k then mx
              else
                let
                  val w = Real.max (1.0e~300, RealVector.sub (weights, c))
                  fun jLp j =
                    if j >= p then ()
                    else (RealArray.update (diffArr, j, RealVector.sub (xRv, i * p + j) - RealVector.sub (means, c * p + j)); jLp (j + 1))
                  val () = jLp 0
                  val q = forwardQuad (Vector.sub (chols, c), p, diffArr)
                  val lv = Math.ln w - 0.5 * (constTerm + RealVector.sub (logDets, c) + q)
                in
                  RealArray.update (rowLog, c, lv);
                  cLp (c + 1, if c = 0 then lv else Real.max (mx, lv))
                end
            val mx = cLp (0, ~Real.posInf)
            val sumE =
              let
                fun lp (c, acc) =
                  if c >= k then acc
                  else
                    let val e = Math.exp (RealArray.sub (rowLog, c) - mx)
                    in RealArray.update (respArr, i * k + c, e); lp (c + 1, acc + e) end
              in lp (0, 0.0) end
            val lse = mx + Math.ln (Real.max (1.0e~300, sumE))
            val () = RealArray.update (logDensArr, i, lse)
            val () =
              let fun lp c = if c >= k then () else (RealArray.update (respArr, i * k + c, RealArray.sub (respArr, i * k + c) / sumE); lp (c + 1))
              in lp 0 end
          in iLp (i + 1, totLl + lse) end
      val ll = iLp (0, 0.0)
    in
      (RealArray.vector respArr, RealArray.vector logDensArr, ll)
    end

  fun nFreeParams (covType : cov_type, k : int, p : int) : int =
    let
      val covParams =
        case covType of
          FullCov => k * p * (p + 1) div 2
        | TiedCov => p * (p + 1) div 2
        | DiagCov => k * p
        | SphericalCov => k
    in
      (k - 1) + k * p + covParams
    end

  fun fitGmm {
    limits : StatsLimits.t,
    data : Tensor.f64,
    k : int,
    covType : cov_type,
    regCovar : real,
    maxIter : int,
    tol : real,
    nInit : int,
    rng : Random.gen
  } : gmm_fit * Random.gen =
    let
      val () = StatsLimits.validate limits
      val (n, p, xRv) = checkMat (SOME limits, "StatsCluster.fitGmm", data)
      val () =
        if k < 1 orelse k > n then
          StatsError.fail (StatsError.InvalidInput, "StatsCluster.fitGmm: k must lie in [1, nSamples]")
        else if not (Real.isFinite regCovar) orelse regCovar < 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "StatsCluster.fitGmm: regCovar must be >= 0.0")
        else if not (Real.isFinite tol) orelse tol <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "StatsCluster.fitGmm: tol must be > 0.0")
        else if maxIter < 1 orelse maxIter > #maxIter limits then
          StatsError.fail (StatsError.InvalidConfig, "StatsCluster.fitGmm: maxIter out of range")
        else if nInit < 1 orelse nInit > #maxIter limits then
          StatsError.fail (StatsError.InvalidConfig, "StatsCluster.fitGmm: nInit out of range")
        else ()

      val rN = Real.fromInt n
      val effReg = Real.max (1.0e~12, regCovar)

      fun mStep (resp : RealVector.vector)
          : RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector vector * RealVector.vector =
        let
          val nkArr = RealArray.array (k, 0.0)
          val () =
            let
              fun iLp i =
                if i >= n then ()
                else
                  let fun cLp c = if c >= k then () else (RealArray.update (nkArr, c, RealArray.sub (nkArr, c) + RealVector.sub (resp, i * k + c)); cLp (c + 1))
                  in cLp 0; iLp (i + 1) end
            in iLp 0 end
          val weights = RealVector.tabulate (k, fn c => Real.max (1.0e~10, RealArray.sub (nkArr, c)) / rN)
          val wSum = RealVector.foldl (op +) 0.0 weights
          val weightsNorm = RealVector.map (fn w => w / wSum) weights

          val meansArr = RealArray.array (k * p, 0.0)
          val () =
            let
              fun cLp c =
                if c >= k then ()
                else
                  let
                    val nk = Real.max (1.0e~10, RealArray.sub (nkArr, c))
                    fun jLp j =
                      if j >= p then ()
                      else
                        let
                          fun iLp (i, acc) =
                            if i >= n then acc / nk
                            else iLp (i + 1, acc + RealVector.sub (resp, i * k + c) * RealVector.sub (xRv, i * p + j))
                        in RealArray.update (meansArr, c * p + j, iLp (0, 0.0)); jLp (j + 1) end
                  in jLp 0; cLp (c + 1) end
            in cLp 0 end
          val means = RealArray.vector meansArr

          (* Compute per-component full scatter matrices first, then project to covType. *)
          val covsArr = RealArray.array (k * p * p, 0.0)
          val () =
            let
              fun cLp c =
                if c >= k then ()
                else
                  let
                    val nk = Real.max (1.0e~10, RealArray.sub (nkArr, c))
                    val cOff = c * p * p
                    fun iLp i =
                      if i >= n then ()
                      else
                        let
                          val r = RealVector.sub (resp, i * k + c)
                          fun aLp a =
                            if a >= p then ()
                            else
                              let val da = RealVector.sub (xRv, i * p + a) - RealVector.sub (means, c * p + a)
                                  fun bLp b =
                                    if b > a then ()
                                    else
                                      let val db = RealVector.sub (xRv, i * p + b) - RealVector.sub (means, c * p + b)
                                      in RealArray.update (covsArr, cOff + a * p + b, RealArray.sub (covsArr, cOff + a * p + b) + r * da * db); bLp (b + 1) end
                              in bLp 0; aLp (a + 1) end
                        in aLp 0; iLp (i + 1) end
                    val () = iLp 0
                    fun symA a =
                      if a >= p then ()
                      else
                        let fun symB b =
                          if b > a then ()
                          else
                            let val v = RealArray.sub (covsArr, cOff + a * p + b) / nk
                            in RealArray.update (covsArr, cOff + a * p + b, v); RealArray.update (covsArr, cOff + b * p + a, v); symB (b + 1) end
                        in symB 0; symA (a + 1) end
                  in symA 0; cLp (c + 1) end
            in cLp 0 end

          (* Apply covariance structure constraints. *)
          val () =
            case covType of
              FullCov => ()
            | TiedCov =>
                let
                  val pooled = RealArray.array (p * p, 0.0)
                  fun cLp c =
                    if c >= k then ()
                    else
                      let val w = RealVector.sub (weightsNorm, c)
                          fun idxLp idx =
                            if idx >= p * p then ()
                            else (RealArray.update (pooled, idx, RealArray.sub (pooled, idx) + w * RealArray.sub (covsArr, c * p * p + idx)); idxLp (idx + 1))
                      in idxLp 0; cLp (c + 1) end
                  val () = cLp 0
                  fun copyC c =
                    if c >= k then ()
                    else
                      let fun idxLp idx = if idx >= p * p then () else (RealArray.update (covsArr, c * p * p + idx, RealArray.sub (pooled, idx)); idxLp (idx + 1))
                      in idxLp 0; copyC (c + 1) end
                in copyC 0 end
            | DiagCov =>
                let
                  fun cLp c =
                    if c >= k then ()
                    else
                      let fun idxLp idx =
                        if idx >= p * p then ()
                        else (if idx div p <> idx mod p then RealArray.update (covsArr, c * p * p + idx, 0.0) else (); idxLp (idx + 1))
                      in idxLp 0; cLp (c + 1) end
                in cLp 0 end
            | SphericalCov =>
                let
                  fun cLp c =
                    if c >= k then ()
                    else
                      let
                        val tr =
                          let fun jLp (j, acc) = if j >= p then acc / Real.fromInt p else jLp (j + 1, acc + RealArray.sub (covsArr, c * p * p + j * p + j))
                          in jLp (0, 0.0) end
                        fun idxLp idx =
                          if idx >= p * p then ()
                          else (RealArray.update (covsArr, c * p * p + idx, if idx div p = idx mod p then tr else 0.0); idxLp (idx + 1))
                      in idxLp 0; cLp (c + 1) end
                in cLp 0 end

          (* Add regCovar on diagonals and compute Cholesky factors & log-dets. *)
          val ldArr = RealArray.array (k, 0.0)
          val chols = Vector.tabulate (k, fn c =>
            let
              val cOff = c * p * p
              val matRv = RealVector.tabulate (p * p, fn idx => RealArray.sub (covsArr, cOff + idx))
              val (ch, ld) = cholAndLogDet (matRv, p, effReg)
              val () = RealArray.update (ldArr, c, ld)
              val () =
                let fun jLp j = if j >= p then () else (RealArray.update (covsArr, cOff + j * p + j, RealArray.sub (covsArr, cOff + j * p + j) + effReg); jLp (j + 1))
                in jLp 0 end
            in ch end)
        in
          (weightsNorm, means, RealArray.vector covsArr, chols, RealArray.vector ldArr)
        end

      fun runSingleInit (g : Random.gen) : gmm_fit * Random.gen =
        let
          (* Initialize via K-Means++ *)
          val kmRes = StatsMultivar.kmeans {
            limits = limits, data = data, k = k, maxIter = 20, tol = 1.0e~4, nInit = 1, rng = g
          }
          val lbls = #labels kmRes
          val initResp = RealVector.tabulate (n * k, fn idx =>
            let val i = idx div k val c = idx mod k
            in if Vector.sub (lbls, i) = c then 0.9 + 0.1 / Real.fromInt k else 0.1 / Real.fromInt k end)
          val (w0, m0, cov0, ch0, ld0) = mStep initResp

          fun emLoop (it : int, prevLl : real, w, m, cov, ch, ld) =
            let
              val (resp, _, ll) = eStep (xRv, n, p, k, w, m, ch, ld)
              val avgDelta = Real.abs (ll - prevLl) / rN
            in
              if it > 0 andalso avgDelta <= tol then
                (w, m, cov, ch, ld, ll, it, true)
              else if it >= maxIter then
                (w, m, cov, ch, ld, ll, it, false)
              else
                let val (w', m', cov', ch', ld') = mStep resp
                in emLoop (it + 1, ll, w', m', cov', ch', ld') end
            end

          val (wF, mF, covF, chF, ldF, llF, itersF, convF) =
            emLoop (0, ~Real.posInf, w0, m0, cov0, ch0, ld0)
          val nPar = Real.fromInt (nFreeParams (covType, k, p))
          val aic = 2.0 * nPar - 2.0 * llF
          val bic = nPar * Math.ln rN - 2.0 * llF
        in
          (GmmFit {
            k = k, nSamples = n, nFeatures = p, covType = covType,
            weights = wF, means = mF, covariances = covF,
            chols = chF, logDets = ldF,
            logLik = llF, aic = aic, bic = bic,
            iterations = itersF, converged = convF
          }, #rng kmRes)
        end

      fun multiInit (r : int, bestOpt : gmm_fit option, g : Random.gen) : gmm_fit * Random.gen =
        if r >= nInit then (Option.valOf bestOpt, g)
        else
          let
            val (cand as GmmFit cf, g') = runSingleInit g
            val best' =
              case bestOpt of
                NONE => SOME cand
              | SOME (prev as GmmFit pf) => if #logLik cf > #logLik pf then SOME cand else SOME prev
          in multiInit (r + 1, best', g') end
    in
      multiInit (0, NONE, rng)
    end

  fun predictProbaGmm (GmmFit f) (xNew : Tensor.f64) : Tensor.f64 =
    let
      val (m, p, xRv) = checkMat (NONE, "StatsCluster.predictProbaGmm", xNew)
      val () =
        if p <> #nFeatures f then
          StatsError.fail (StatsError.ShapeMismatch, "StatsCluster.predictProbaGmm: feature count mismatch")
        else ()
      val (resp, _, _) = eStep (xRv, m, p, #k f, #weights f, #means f, #chols f, #logDets f)
    in
      Tensor.fromRealVector ([m, #k f], resp)
    end

  fun predictGmm (fit as GmmFit f) (xNew : Tensor.f64) : int vector =
    let
      val prob = predictProbaGmm fit xNew
      val m = Tensor.dim (prob, 0)
      val k = #k f
      val pRv = Tensor.toRealVector (Tensor.contiguous prob)
    in
      Vector.tabulate (m, fn i =>
        let
          fun lp (c, bestC, bestP) =
            if c >= k then bestC
            else
              let val v = RealVector.sub (pRv, i * k + c)
              in if v > bestP then lp (c + 1, c, v) else lp (c + 1, bestC, bestP) end
        in lp (1, 0, RealVector.sub (pRv, i * k)) end)
    end

  fun scoreSamplesGmm (GmmFit f) (xNew : Tensor.f64) : Tensor.f64 =
    let
      val (m, p, xRv) = checkMat (NONE, "StatsCluster.scoreSamplesGmm", xNew)
      val () =
        if p <> #nFeatures f then
          StatsError.fail (StatsError.ShapeMismatch, "StatsCluster.scoreSamplesGmm: feature count mismatch")
        else ()
      val (_, logDens, _) = eStep (xRv, m, p, #k f, #weights f, #means f, #chols f, #logDets f)
    in
      Tensor.fromRealVector ([m], logDens)
    end

  fun sampleGmm (GmmFit f) (n : int, rng : Random.gen) =
    let
      val () =
        if n < 0 then
          StatsError.fail (StatsError.InvalidInput, "StatsCluster.sampleGmm: n must be >= 0")
        else if n > #maxSamples StatsLimits.default then
          StatsError.fail (StatsError.LimitExceeded, "StatsCluster.sampleGmm: n exceeds maxSamples")
        else ()
      val k = #k f
      val p = #nFeatures f
      val weights = #weights f
      val means = #means f
      val chols = #chols f
      val outArr = RealArray.array (n * p, 0.0)
      val lblArr = Array.array (n, 0)
      fun drawCat (u : real) : int =
        let
          fun lp (c, acc) =
            if c >= k - 1 then k - 1
            else
              let val acc' = acc + RealVector.sub (weights, c)
              in if u <= acc' then c else lp (c + 1, acc') end
        in lp (0, 0.0) end
      fun drawStdNorm (g : Random.gen) : real * Random.gen =
        Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g
      fun rowLp (i, g) =
        if i >= n then g
        else
          let
            val (u, g1) = Random.real g
            val c = drawCat u
            val () = Array.update (lblArr, i, c)
            val zArr = RealArray.array (p, 0.0)
            fun zLp (j, curG) =
              if j >= p then curG
              else let val (zj, g') = drawStdNorm curG in RealArray.update (zArr, j, zj); zLp (j + 1, g') end
            val g2 = zLp (0, g1)
            val ch = Vector.sub (chols, c)
            fun fillJ j =
              if j >= p then ()
              else
                let
                  fun lLp (l, s) = if l > j then s else lLp (l + 1, s + RealVector.sub (ch, j * p + l) * RealArray.sub (zArr, l))
                in
                  RealArray.update (outArr, i * p + j, RealVector.sub (means, c * p + j) + lLp (0, 0.0));
                  fillJ (j + 1)
                end
            val () = fillJ 0
          in rowLp (i + 1, g2) end
      val rngFin = rowLp (0, rng)
    in
      {
        samples = Tensor.fromRealVector ([n, p], RealArray.vector outArr),
        labels = Array.vector lblArr,
        rng = rngFin
      }
    end

  fun gmmSummary (GmmFit f) = {
    k = #k f,
    nSamples = #nSamples f,
    nFeatures = #nFeatures f,
    covType = #covType f,
    weights = Tensor.fromRealVector ([#k f], #weights f),
    means = Tensor.fromRealVector ([#k f, #nFeatures f], #means f),
    covariances = Tensor.fromRealVector ([#k f, #nFeatures f, #nFeatures f], #covariances f),
    logLik = #logLik f,
    aic = #aic f,
    bic = #bic f,
    iterations = #iterations f,
    converged = #converged f
  }

  val kmeans = StatsMultivar.kmeans
  val hierarchicalCluster = StatsMultivar.hierarchicalCluster
end
