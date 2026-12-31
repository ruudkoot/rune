(* Causal inference estimators: 2x2 DiD, TWFE event studies, Callaway-Sant'Anna
   staggered DiD with Rademacher uniform bands, propensity matching, IPW, AIPW,
   sharp/fuzzy local-linear RDD with IK/CCT & McCrary, and synthetic control.

   Implements: CAUSAL *)
structure Causal :> CAUSAL =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  datatype cs_control =
      NeverTreated
    | NotYetTreated

  datatype estimand =
      ATE
    | ATT

  datatype match_se_method =
      MatchAbadieImbens
    | MatchBootstrap

  datatype rdd_kernel =
      KernelTriangular
    | KernelEpanechnikov
    | KernelUniform

  datatype rdd_bw =
      BwIk
    | BwCct
    | BwFixed of real

  type did2x2_result = {
    att : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    n : int,
    nTreatedPre : int,
    nTreatedPost : int,
    nControlPre : int,
    nControlPost : int
  }

  type event_study_result = {
    periods : int vector,
    estimates : RealVector.vector,
    ses : RealVector.vector,
    ciLo : RealVector.vector,
    ciHi : RealVector.vector,
    pValues : RealVector.vector,
    preTrendTest : {stat : real, df : int, pValue : real},
    refPeriod : int,
    n : int
  }

  type cs_gt_row = {
    group : Int64.int,
    time : Int64.int,
    att : real,
    se : real,
    ciLo : real,
    ciHi : real,
    uniformBandLo : real,
    uniformBandHi : real,
    pValue : real
  }

  type cs_event_row = {
    relTime : int,
    att : real,
    se : real,
    ciLo : real,
    ciHi : real,
    uniformBandLo : real,
    uniformBandHi : real
  }

  type cs_result = {
    attGt : cs_gt_row vector,
    overallAtt : real,
    overallSe : real,
    overallCiLo : real,
    overallCiHi : real,
    overallPValue : real,
    dynamicAtt : cs_event_row vector,
    uniformCritVal : real,
    nUnits : int
  }

  type treatment_effect = {
    estimand : estimand,
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    n : int,
    nTreated : int,
    nControl : int
  }

  type match_result = {
    estimand : estimand,
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    nMatched : int,
    nUnmatched : int,
    propensityScores : Tensor.f64
  }

  type rdd_result = {
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    bcEstimate : real,
    robustSe : real,
    robustStat : real,
    robustPValue : real,
    robustCiLo : real,
    robustCiHi : real,
    bandwidth : real,
    biasBandwidth : real,
    nLeft : int,
    nRight : int,
    nEffLeft : int,
    nEffRight : int
  }

  type mccrary_result = {
    theta : real,
    se : real,
    zStat : real,
    pValue : real,
    binSize : real,
    bandwidth : real,
    nLeft : int,
    nRight : int
  }

  type synth_result = {
    weights : Tensor.f64,
    vWeights : Tensor.f64,
    preTreated : Tensor.f64,
    preSynth : Tensor.f64,
    postTreated : Tensor.f64,
    postSynth : Tensor.f64,
    effects : Tensor.f64,
    avgPostEffect : real,
    preRmspe : real,
    postRmspe : real,
    rmspeRatio : real,
    placeboPValue : real option,
    periodPValues : Tensor.f64 option,
    converged : bool
  }

  val lim = StatsLimits.default
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Shared Validation & Linear Algebra Helpers ---- *)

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
            if r <= 0 orelse c <= 0 then StatsError.fail (StatsError.EmptyData, name ^ " must be non-empty")
            else if r > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, name ^ " exceeds maxSamples")
            else if c > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, name ^ " exceeds maxFeatures")
            else ()
          val () =
            case expectedRows of
              NONE => ()
            | SOME nr => if r <> nr then StatsError.fail (StatsError.ShapeMismatch, name ^ " row count mismatch") else ()
          val v = T.toRealVector t
          val () = checkFiniteVec (name, v)
        in (r, c, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 2-D [n, p] tensor")

  fun checkI64Vec (name : string, n : int, t : T.i64) : Int64.int vector =
    case T.shape t of
      [r] =>
        if r <> n then StatsError.fail (StatsError.ShapeMismatch, name ^ " length must match n")
        else T.toVector t
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D [n] i64 tensor")

  fun checkBinaryVec (name : string, n : int, t : T.i64) : int vector =
    let
      val raw = checkI64Vec (name, n, t)
    in
      Vector.tabulate (n, fn i =>
        let val v = Vector.sub (raw, i)
        in
          if v = Int64.fromInt 0 then 0
          else if v = Int64.fromInt 1 then 1
          else StatsError.fail (StatsError.InvalidInput, name ^ " must contain only 0 and 1")
        end)
    end

  fun hasConstantCol (n : int, p : int, xv : RealVector.vector) : bool =
    let
      fun chk j =
        if j >= p then false
        else
          let
            val v0 = RealVector.sub (xv, j)
            val isC =
              if Real.abs v0 <= 1.0e~12 then false
              else
                let
                  val tol = 1.0e~12 * Real.max (1.0, Real.abs v0)
                  fun loop i =
                    if i >= n then true
                    else if Real.abs (RealVector.sub (xv, i * p + j) - v0) <= tol then loop (i + 1)
                    else false
                in loop 1 end
          in if isC then true else chk (j + 1) end
    in chk 0 end

  fun ensureIntercept (n : int, p : int, xv : RealVector.vector) : int * RealVector.vector =
    if hasConstantCol (n, p, xv) then (p, xv)
    else
      let
        val p1 = p + 1
        val out = RealVector.tabulate (n * p1, fn idx =>
          let val i = idx div p1 val j = idx mod p1
          in if j = 0 then 1.0 else RealVector.sub (xv, i * p + (j - 1)) end)
      in (p1, out) end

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

  fun sortReals (v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
      val order = sortIndicesBy (n, fn (i, j) => RealVector.sub (v, i) <= RealVector.sub (v, j))
    in
      RealVector.tabulate (n, fn k => RealVector.sub (v, Array.sub (order, k)))
    end

  val quantileSorted = StatsInternal.quantileSortedR7

  fun symmetrize (p : int, v : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (p * p, fn idx =>
      let val i = idx div p val j = idx mod p
      in 0.5 * (RealVector.sub (v, i * p + j) + RealVector.sub (v, j * p + i)) end)

  fun safeInt64Diff (a : Int64.int, b : Int64.int) : int =
    let
      val diff = IntInf.- (Int64.toLarge a, Int64.toLarge b)
      val maxI = IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
      val minI = IntInf.fromInt (case Int.minInt of SOME m => m | NONE => ~1073741824)
    in
      if IntInf.> (diff, maxI) orelse IntInf.< (diff, minI) then
        StatsError.fail (StatsError.LimitExceeded, "relative time difference exceeds integer range")
      else IntInf.toInt diff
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
      in T.toRealVector sol end

  fun solveSymPinv (p : int, aVec : RealVector.vector, bVec : RealVector.vector) : RealVector.vector =
    if p = 0 then RealVector.fromList []
    else
      let
        val aTen = T.fromRealVector ([p, p], symmetrize (p, aVec))
        val {values, vectors} = L.eigh {uplo = L.Lower} aTen
        val evals = T.toRealVector values
        val maxAbs = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 evals
      in
        if maxAbs <= 1.0e~15 then RealVector.tabulate (p, fn _ => 0.0)
        else
          let
            val tol = Real.max (1.0e~12, maxAbs * 1.0e~12)
            val vtb = T.toRealVector (B.mv (T.transpose2d vectors, T.fromRealVector ([p], bVec)))
            val scaled = RealVector.tabulate (p, fn k =>
              let val ev = RealVector.sub (evals, k)
              in if Real.abs ev > tol then RealVector.sub (vtb, k) / ev else 0.0 end)
          in T.toRealVector (B.mv (vectors, T.fromRealVector ([p], scaled))) end
      end

  fun invertSpdStrict (p : int, aVec : RealVector.vector) : RealVector.vector option =
    if p = 0 then SOME (RealVector.fromList [])
    else
      let
        val aTen = T.fromRealVector ([p, p], symmetrize (p, aVec))
        val {values, vectors} = L.eigh {uplo = L.Lower} aTen
        val evals = T.toRealVector values
        val maxEv = RealVector.foldl Real.max Real.negInf evals
        val minEv = RealVector.foldl Real.min Real.posInf evals
      in
        if not (Real.isFinite maxEv andalso Real.isFinite minEv) orelse maxEv <= 1.0e~15 orelse minEv <= 1.0e~12 * maxEv then
          NONE
        else
          let
            val invD = T.fromRealVector ([1, p], RealVector.map (fn ev => 1.0 / ev) evals)
            val scaled = T.mul (vectors, invD)
            val invT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = scaled, b = vectors, beta = 0.0, c = NONE}
          in SOME (symmetrize (p, T.toRealVector invT)) end
      end
      handle _ => NONE

  (* Fit binary logistic regression with slight ridge fallback if separation occurs *)
  fun fitPropensity (n : int, p : int, xMat : RealVector.vector, wVec : int vector, trimTol : real)
    : RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val (pEff, xEff) = ensureIntercept (n, p, xMat)
      val yF = T.fromRealVector ([n], RealVector.tabulate (n, fn i => Real.fromInt (Vector.sub (wVec, i))))
      val xT = T.fromRealVector ([n, pEff], xEff)
      val (beta, pHatRaw) =
        (let
           val fit = Glm.fit {
             family = Glm.FamBinomial,
             link = Glm.LinkLogit,
             x = xT,
             y = yF,
             trials = NONE,
             weights = NONE,
             offset = NONE,
             xInflate = NONE,
             featureNames = NONE,
             covType = Regression.CovClassical,
             maxIter = 200,
             tol = 1.0e~10,
             alpha = 0.05
           }
           val cTab = Glm.coefTable fit
           val bVec = RealVector.tabulate (pEff, fn j =>
             let val row = Vector.sub (cTab, j)
             in if #aliased row then 0.0 else #estimate row end)
           val pr = Glm.predict fit {xNew = xT, offsetNew = NONE, kind = "response"}
         in (bVec, T.toRealVector (#value pr)) end)
        handle StatsError.Error _ =>
          (* Ridge-regularized Newton fallback for small-sample / near-separation propensity fits *)
          let
            val lam = 1.0e~4
            val bArr = RealArray.array (pEff, 0.0)
            fun step it =
              if it >= 100 then ()
              else
                let
                  val gradArr = RealArray.array (pEff, 0.0)
                  val hessArr = RealArray.array (pEff * pEff, 0.0)
                  fun accRow i =
                    if i >= n then ()
                    else
                      let
                        fun etaLoop (j, acc) = if j >= pEff then acc else etaLoop (j + 1, acc + RealVector.sub (xEff, i * pEff + j) * RealArray.sub (bArr, j))
                        val eta = etaLoop (0, 0.0)
                        val pr = Special.expit eta
                        val wi = Real.fromInt (Vector.sub (wVec, i))
                        val r = wi - pr
                        val wt = pr * (1.0 - pr)
                        fun gLoop j =
                          if j >= pEff then ()
                          else
                            let
                              val xij = RealVector.sub (xEff, i * pEff + j)
                              val () = RealArray.update (gradArr, j, RealArray.sub (gradArr, j) + xij * r)
                              fun hLoop k =
                                if k >= pEff then ()
                                else (RealArray.update (hessArr, j * pEff + k,
                                        RealArray.sub (hessArr, j * pEff + k) + wt * xij * RealVector.sub (xEff, i * pEff + k));
                                      hLoop (k + 1))
                            in hLoop 0; gLoop (j + 1) end
                      in gLoop 0; accRow (i + 1) end
                  val () = accRow 0
                  val () =
                    let fun reg j = if j >= pEff then () else (RealArray.update (gradArr, j, RealArray.sub (gradArr, j) - lam * RealArray.sub (bArr, j));
                                                                RealArray.update (hessArr, j * pEff + j, RealArray.sub (hessArr, j * pEff + j) + lam); reg (j + 1))
                    in reg 0 end
                  val delta = solveSymLinear (pEff, RealArray.vector hessArr, RealArray.vector gradArr)
                  val maxD = RealVector.foldl (fn (d, m) => Real.max (m, Real.abs d)) 0.0 delta
                  fun upd j = if j >= pEff then () else (RealArray.update (bArr, j, RealArray.sub (bArr, j) + RealVector.sub (delta, j)); upd (j + 1))
                in
                  upd 0;
                  if maxD <= 1.0e~10 then () else step (it + 1)
                end
            val () = step 0
            val bVec = RealArray.vector bArr
            val pVec = RealVector.tabulate (n, fn i =>
              let fun dot (j, acc) = if j >= pEff then acc else dot (j + 1, acc + RealVector.sub (xEff, i * pEff + j) * RealVector.sub (bVec, j))
              in Special.expit (dot (0, 0.0)) end)
          in (bVec, pVec) end
      val pClipped = RealVector.map (fn p => Real.max (trimTol, Real.min (1.0 - trimTol, p))) pHatRaw
    in
      (pClipped, xEff, beta)
    end

  fun fitOlsSubset (nAll : int, pEff : int, xEff : RealVector.vector, yVec : RealVector.vector,
                    mask : int vector, target : int) : RealVector.vector =
    let
      val idxs =
        let fun collect (i, acc) = if i >= nAll then Vector.fromList (List.rev acc) else if Vector.sub (mask, i) = target then collect (i + 1, i :: acc) else collect (i + 1, acc)
        in collect (0, []) end
      val m = Vector.length idxs
      val () = if m <= 0 then StatsError.fail (StatsError.InsufficientData, "no observations in treatment subgroup") else ()
      val xSub = T.fromRealVector ([m, pEff], RealVector.tabulate (m * pEff, fn idx =>
        let val r = Vector.sub (idxs, idx div pEff) val c = idx mod pEff
        in RealVector.sub (xEff, r * pEff + c) end))
      val ySub = T.fromRealVector ([m], RealVector.tabulate (m, fn r => RealVector.sub (yVec, Vector.sub (idxs, r))))
      val fit = Regression.fitOls {x = xSub, y = ySub, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05}
      val xAllT = T.fromRealVector ([nAll, pEff], xEff)
      val pr = Regression.predict fit {xNew = xAllT, alpha = 0.05}
    in
      T.toRealVector (#mean pr)
    end

  fun normalInference (est : real, se : real, alpha : real) : real * real * real * real =
    let
      val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
      val stat = if se > 0.0 then est / se else if Real.== (est, 0.0) then 0.0 else if est > 0.0 then Real.posInf else Real.negInf
      val pv = if se > 0.0 then 2.0 * Dist.sf stdNormal (Real.abs stat) else if Real.== (est, 0.0) then 1.0 else 0.0
      val hw = zCrit * se
    in (stat, pv, est - hw, est + hw) end

  (* ---- 2x2 DiD & Event Study ---- *)

  fun did2x2 {y, treated, post, covariates, cluster, alpha} : did2x2_result =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val (n, yv) = checkVec1D ("y", y)
        val tr = checkBinaryVec ("treated", n, treated)
        val po = checkBinaryVec ("post", n, post)
        val (kCov, covVOpt) =
          case covariates of
            NONE => (0, NONE)
          | SOME c => let val (_, k, v) = checkMat2D ("covariates", c, SOME n) in (k, SOME v) end
        val (n00, n01, n10, n11) =
          let
            fun cnt (i, a, b, c, d) =
              if i >= n then (a, b, c, d)
              else
                case (Vector.sub (tr, i), Vector.sub (po, i)) of
                  (0, 0) => cnt (i + 1, a + 1, b, c, d)
                | (0, 1) => cnt (i + 1, a, b + 1, c, d)
                | (1, 0) => cnt (i + 1, a, b, c + 1, d)
                | _ => cnt (i + 1, a, b, c, d + 1)
          in cnt (0, 0, 0, 0, 0) end
        val () =
          if n00 = 0 orelse n01 = 0 orelse n10 = 0 orelse n11 = 0 then
            StatsError.fail (StatsError.InsufficientData, "all four 2x2 DiD cells must be non-empty")
          else ()
        val pTotal = 4 + kCov
        val xFull = RealVector.tabulate (n * pTotal, fn idx =>
          let
            val i = idx div pTotal
            val j = idx mod pTotal
            val ti = Real.fromInt (Vector.sub (tr, i))
            val pi = Real.fromInt (Vector.sub (po, i))
          in
            if j = 0 then 1.0
            else if j = 1 then ti
            else if j = 2 then pi
            else if j = 3 then ti * pi
            else case covVOpt of NONE => 0.0 | SOME cv => RealVector.sub (cv, i * kCov + (j - 4))
          end)
        val covType = case cluster of NONE => Regression.CovHC1 | SOME cl => Regression.CovCluster1 cl
        val fit = Regression.fitOls {
          x = T.fromRealVector ([n, pTotal], xFull),
          y = y,
          weights = NONE,
          featureNames = NONE,
          covType = covType,
          alpha = alpha
        }
        val row = Vector.sub (Regression.coefTable fit, 3)
        val () = if #aliased row then StatsError.fail (StatsError.RankDeficient, "DiD interaction term is collinear") else ()
      in
        {
          att = #estimate row,
          se = #se row,
          stat = #stat row,
          pValue = #pValue row,
          ciLo = #ciLo row,
          ciHi = #ciHi row,
          n = n,
          nTreatedPre = n10,
          nTreatedPost = n11,
          nControlPre = n00,
          nControlPost = n01
        }
      end)

  fun eventStudy {y, unitIds, timeIds, treated, treatTime, covariates, refPeriod, minRelTime, maxRelTime, cluster, alpha}
    : event_study_result =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val (n, _) = checkVec1D ("y", y)
        val uIds = checkI64Vec ("unitIds", n, unitIds)
        val tIds = checkI64Vec ("timeIds", n, timeIds)
        val tr = checkBinaryVec ("treated", n, treated)
        val tt = checkI64Vec ("treatTime", n, treatTime)
        val (kCov, covVOpt) =
          case covariates of
            NONE => (0, NONE)
          | SOME c => let val (_, k, v) = checkMat2D ("covariates", c, SOME n) in (k, SOME v) end
        (* Check duplicate (unit, time) *)
        val order = sortIndicesBy (n, fn (i, j) =>
          let val ui = Vector.sub (uIds, i) val uj = Vector.sub (uIds, j)
          in if Int64.< (ui, uj) then true else if Int64.> (ui, uj) then false else Int64.<= (Vector.sub (tIds, i), Vector.sub (tIds, j)) end)
        val () =
          let
            fun chkDup k =
              if k >= n then ()
              else
                let val p = Array.sub (order, k - 1) val c = Array.sub (order, k)
                in
                  if Vector.sub (uIds, p) = Vector.sub (uIds, c) andalso Vector.sub (tIds, p) = Vector.sub (tIds, c) then
                    StatsError.fail (StatsError.InvalidInput, "duplicate (unit, time) observation in eventStudy")
                  else chkDup (k + 1)
                end
          in chkDup 1 end

        val () =
          case (minRelTime, maxRelTime) of
            (SOME mn, SOME mx) =>
              if mn > mx then StatsError.fail (StatsError.InvalidConfig, "minRelTime must be <= maxRelTime")
              else ()
          | _ => ()

        (* Collect sorted unique relative periods excluding refPeriod *)
        val relTimeOpt = Vector.tabulate (n, fn i =>
          if Vector.sub (tr, i) = 0 then NONE
          else SOME (safeInt64Diff (Vector.sub (tIds, i), Vector.sub (tt, i))))
        val (rawRels, hasUnder, hasOver) =
          let
            fun collect (i, acc, uFlag, oFlag) =
              if i >= n then (acc, uFlag, oFlag)
              else
                case Vector.sub (relTimeOpt, i) of
                  NONE => collect (i + 1, acc, uFlag, oFlag)
                | SOME r =>
                    let
                      val isUnder = case minRelTime of NONE => false | SOME mn => r < mn
                      val isOver = case maxRelTime of NONE => false | SOME mx => r > mx
                    in
                      if isUnder then collect (i + 1, acc, true, oFlag)
                      else if isOver then collect (i + 1, acc, uFlag, true)
                      else if r <> refPeriod then collect (i + 1, r :: acc, uFlag, oFlag)
                      else collect (i + 1, acc, uFlag, oFlag)
                    end
          in collect (0, [], false, false) end
        val rawVec = Vector.fromList rawRels
        val mRaw = Vector.length rawVec
        val () = if mRaw = 0 then StatsError.fail (StatsError.InsufficientData, "no event-time periods outside refPeriod") else ()
        val rOrder = sortIndicesBy (mRaw, fn (a, b) => Vector.sub (rawVec, a) <= Vector.sub (rawVec, b))
        val periods =
          let
            fun uniq (idx, prev, acc) =
              if idx >= mRaw then Vector.fromList (List.rev acc)
              else
                let val cur = Vector.sub (rawVec, Array.sub (rOrder, idx))
                in
                  if idx = 0 orelse cur <> prev then uniq (idx + 1, cur, cur :: acc)
                  else uniq (idx + 1, prev, acc)
                end
          in uniq (0, 0, []) end
        val kEv = Vector.length periods
        val kUnder = if hasUnder then 1 else 0
        val kOver = if hasOver then 1 else 0
        val kBin = kUnder + kOver
        val pTotal = kEv + kBin + kCov
        val xFull = RealVector.tabulate (n * pTotal, fn idx =>
          let
            val i = idx div pTotal
            val j = idx mod pTotal
          in
            if j < kEv then
              case Vector.sub (relTimeOpt, i) of
                SOME r => if r = Vector.sub (periods, j) then 1.0 else 0.0
              | NONE => 0.0
            else if hasUnder andalso j = kEv then
              (case (Vector.sub (relTimeOpt, i), minRelTime) of
                 (SOME r, SOME mn) => if r < mn then 1.0 else 0.0
               | _ => 0.0)
            else if hasOver andalso j = kEv + kUnder then
              (case (Vector.sub (relTimeOpt, i), maxRelTime) of
                 (SOME r, SOME mx) => if r > mx then 1.0 else 0.0
               | _ => 0.0)
            else case covVOpt of NONE => 0.0 | SOME cv => RealVector.sub (cv, i * kCov + (j - kEv - kBin))
          end)
        val covType = case cluster of NONE => Regression.CovCluster1 unitIds | SOME cl => Regression.CovCluster1 cl
        val feFit = Econometrics.fitPanelFe {
          y = y,
          x = T.fromRealVector ([n, pTotal], xFull),
          feIds = Vector.fromList [unitIds, timeIds],
          weights = NONE,
          featureNames = NONE,
          covType = covType,
          alpha = alpha,
          maxIter = 1000,
          tol = 1.0e~10
        }
        val cTab = Econometrics.panelCoefTable feFit
        val estimates = RealVector.tabulate (kEv, fn j => #estimate (Vector.sub (cTab, j)))
        val ses = RealVector.tabulate (kEv, fn j => #se (Vector.sub (cTab, j)))
        val ciLo = RealVector.tabulate (kEv, fn j => #ciLo (Vector.sub (cTab, j)))
        val ciHi = RealVector.tabulate (kEv, fn j => #ciHi (Vector.sub (cTab, j)))
        val pValues = RealVector.tabulate (kEv, fn j => #pValue (Vector.sub (cTab, j)))

        (* Joint pre-trends Wald test for relTime < 0 *)
        val preIdx =
          let
            fun col (j, acc) =
              if j >= kEv then Vector.fromList (List.rev acc)
              else if Vector.sub (periods, j) < 0 andalso not (#aliased (Vector.sub (cTab, j))) then col (j + 1, j :: acc)
              else col (j + 1, acc)
          in col (0, []) end
        val qPre = Vector.length preIdx
        val preTrendTest =
          if qPre = 0 then {stat = 0.0, df = 0, pValue = 1.0}
          else
            let
              val covFull = T.toRealVector (Econometrics.panelCovParams feFit)
              val bSub = RealVector.tabulate (qPre, fn a => RealVector.sub (estimates, Vector.sub (preIdx, a)))
              val vSub = RealVector.tabulate (qPre * qPre, fn idx =>
                let val a = Vector.sub (preIdx, idx div qPre) val b = Vector.sub (preIdx, idx mod qPre)
                in RealVector.sub (covFull, a * pTotal + b) end)
              val {values, vectors} = L.eigh {uplo = L.Lower} (T.fromRealVector ([qPre, qPre], symmetrize (qPre, vSub)))
              val evals = T.toRealVector values
              val maxEv = RealVector.foldl Real.max 0.0 evals
              val vTol = Real.max (1.0e~300, maxEv * 1.0e~10)
              val vtb = T.toRealVector (B.mv (T.transpose2d vectors, T.fromRealVector ([qPre], bSub)))
              fun sumStat (k, dfCnt, acc) =
                if k >= qPre then (dfCnt, acc)
                else
                  let val ev = RealVector.sub (evals, k)
                  in
                    if ev <= vTol then sumStat (k + 1, dfCnt, acc)
                    else
                      let val proj = RealVector.sub (vtb, k)
                      in sumStat (k + 1, dfCnt + 1, acc + (proj * proj) / ev) end
                  end
              val (dfEff, stat) = sumStat (0, 0, 0.0)
              val pv = if dfEff = 0 then 1.0 else Dist.sf (Dist.ChiSquare {df = Real.fromInt dfEff}) stat
            in {stat = stat, df = dfEff, pValue = pv} end
      in
        {
          periods = periods,
          estimates = estimates,
          ses = ses,
          ciLo = ciLo,
          ciHi = ciHi,
          pValues = pValues,
          preTrendTest = preTrendTest,
          refPeriod = refPeriod,
          n = n
        }
      end)

  (* ---- Callaway & Sant'Anna (2021) Staggered DiD ---- *)

  fun callawaySantAnna {y, unitIds, timeIds, treated, treatTime, covariates, controlGroup, nBootstrap, seed, alpha}
    : cs_result =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if nBootstrap < 10 then StatsError.fail (StatsError.InvalidConfig, "nBootstrap must be >= 10")
          else if nBootstrap > #maxDraws lim then StatsError.fail (StatsError.LimitExceeded, "nBootstrap exceeds maxDraws")
          else ()
        val (n, yv) = checkVec1D ("y", y)
        val uIds = checkI64Vec ("unitIds", n, unitIds)
        val tIds = checkI64Vec ("timeIds", n, timeIds)
        val tr = checkBinaryVec ("treated", n, treated)
        val tt = checkI64Vec ("treatTime", n, treatTime)
        val (kCov, covVOpt) =
          case covariates of
            NONE => (0, NONE)
          | SOME c => let val (_, k, v) = checkMat2D ("covariates", c, SOME n) in (k, SOME v) end

        (* Encode unique time periods sorted ascending *)
        val tOrder = sortIndicesBy (n, fn (i, j) => Int64.<= (Vector.sub (tIds, i), Vector.sub (tIds, j)))
        val (uniqueTimes, nT, tIdxOfObs) =
          let
            val codeArr = Array.array (n, 0)
            fun loop (k, tIdx, prevT, acc) =
              if k >= n then (Vector.fromList (List.rev acc), tIdx + 1)
              else
                let
                  val row = Array.sub (tOrder, k)
                  val curT = Vector.sub (tIds, row)
                in
                  if k = 0 then (Array.update (codeArr, row, 0); loop (1, 0, curT, [curT]))
                  else if curT <> prevT then
                    (Array.update (codeArr, row, tIdx + 1); loop (k + 1, tIdx + 1, curT, curT :: acc))
                  else
                    (Array.update (codeArr, row, tIdx); loop (k + 1, tIdx, prevT, acc))
                end
            val (uts, cnt) = loop (0, 0, Int64.fromInt 0, [])
          in (uts, cnt, Array.vector codeArr) end
        val () = if nT < 2 then StatsError.fail (StatsError.InsufficientData, "need at least 2 time periods") else ()

        (* Group observations by unique unit *)
        val uOrder = sortIndicesBy (n, fn (i, j) =>
          let val ui = Vector.sub (uIds, i) val uj = Vector.sub (uIds, j)
          in if Int64.< (ui, uj) then true else if Int64.> (ui, uj) then false else Int.<= (Vector.sub (tIdxOfObs, i), Vector.sub (tIdxOfObs, j)) end)
        val unitSlices =
          let
            fun collect (k, start, acc) =
              if k >= n then Vector.fromList (List.rev ((start, n) :: acc))
              else
                let val cu = Vector.sub (uIds, Array.sub (uOrder, k))
                    val pu = Vector.sub (uIds, Array.sub (uOrder, k - 1))
                in if cu <> pu then collect (k + 1, k, (start, k) :: acc) else collect (k + 1, start, acc) end
          in collect (1, 0, []) end
        val nUnits = Vector.length unitSlices
        val () = if nUnits < 4 then StatsError.fail (StatsError.InsufficientData, "need at least 4 units for Callaway-Sant'Anna") else ()

        (* Per-unit structure: isTreated, cohortTime (if treated), obsRowPerT[tIdx] *)
        val unitInfo = Vector.tabulate (nUnits, fn u =>
          let
            val (lo, hi) = Vector.sub (unitSlices, u)
            val obsRow = Array.array (nT, ~1)
            val firstRow = Array.sub (uOrder, lo)
            val isTr = Vector.sub (tr, firstRow) = 1
            val gTime = Vector.sub (tt, firstRow)
            fun fill k =
              if k >= hi then ()
              else
                let
                  val r = Array.sub (uOrder, k)
                  val ti = Vector.sub (tIdxOfObs, r)
                in
                  if Array.sub (obsRow, ti) <> ~1 then
                    StatsError.fail (StatsError.InvalidInput, "duplicate (unit, time) observation")
                  else (Array.update (obsRow, ti, r); fill (k + 1))
                end
            val () = fill lo
          in {isTreated = isTr, cohort = gTime, obsRow = obsRow} end)

        (* Find unique treated cohorts sorted ascending *)
        val cohorts =
          let
            val trUnits =
              let fun go (u, acc) = if u >= nUnits then Vector.fromList acc else if #isTreated (Vector.sub (unitInfo, u)) then go (u + 1, #cohort (Vector.sub (unitInfo, u)) :: acc) else go (u + 1, acc)
              in go (0, []) end
            val m = Vector.length trUnits
            val () = if m = 0 then StatsError.fail (StatsError.InsufficientData, "no treated units in Callaway-Sant'Anna") else ()
            val ord = sortIndicesBy (m, fn (a, b) => Int64.<= (Vector.sub (trUnits, a), Vector.sub (trUnits, b)))
            fun uniq (k, prev, acc) =
              if k >= m then Vector.fromList (List.rev acc)
              else
                let val g = Vector.sub (trUnits, Array.sub (ord, k))
                in if k = 0 orelse g <> prev then uniq (k + 1, g, g :: acc) else uniq (k + 1, prev, acc) end
          in uniq (0, Int64.fromInt 0, []) end

        fun findBaseTIdx (g : Int64.int) : int option =
          let
            fun scan t =
              if t < 0 then NONE
              else if Int64.< (Vector.sub (uniqueTimes, t), g) then SOME t
              else scan (t - 1)
          in scan (nT - 1) end

        (* Compute ATT(g, t) and unit-level influence function psi_i (length nUnits) *)
        val gtCells =
          let
            fun loopG (gi, acc) =
              if gi >= Vector.length cohorts then Vector.fromList (List.rev acc)
              else
                let
                  val g = Vector.sub (cohorts, gi)
                  fun loopT (ti, accT) =
                    if ti >= nT then loopG (gi + 1, accT)
                    else
                      case findBaseTIdx g of
                        NONE => loopT (ti + 1, accT)
                      | SOME bIdx =>
                          if ti = bIdx then loopT (ti + 1, accT)
                          else
                            let
                              val tVal = Vector.sub (uniqueTimes, ti)
                              val maxGt = if Int64.> (g, tVal) then g else tVal
                              (* Collect units observed at both ti and bIdx *)
                              val activeUnits =
                                let
                                  fun go (u, accU) =
                                    if u >= nUnits then Vector.fromList (List.rev accU)
                                    else
                                      let
                                        val ui = Vector.sub (unitInfo, u)
                                        val rT = Array.sub (#obsRow ui, ti)
                                        val rB = Array.sub (#obsRow ui, bIdx)
                                      in
                                        if rT = ~1 orelse rB = ~1 then go (u + 1, accU)
                                        else
                                          let
                                            val inG = #isTreated ui andalso #cohort ui = g
                                            val inC =
                                              case controlGroup of
                                                NeverTreated => not (#isTreated ui)
                                              | NotYetTreated => (not (#isTreated ui)) orelse Int64.> (#cohort ui, maxGt)
                                          in
                                            if inG orelse inC then go (u + 1, (u, inG, rT, rB) :: accU)
                                            else go (u + 1, accU)
                                          end
                                      end
                                in go (0, []) end
                              val nSub = Vector.length activeUnits
                              val nG = Vector.foldl (fn ((_, ig, _, _), c) => if ig then c + 1 else c) 0 activeUnits
                              val nC = nSub - nG
                            in
                              if nG < 2 orelse nC < 2 then loopT (ti + 1, accT)
                              else
                                let
                                  val dySub = RealVector.tabulate (nSub, fn idx =>
                                    let val (_, _, rT, rB) = Vector.sub (activeUnits, idx)
                                    in RealVector.sub (yv, rT) - RealVector.sub (yv, rB) end)
                                  val psiArr = RealArray.array (nUnits, 0.0)
                                  val nUf = Real.fromInt nUnits
                                  val attVal =
                                    case covVOpt of
                                      NONE =>
                                        let
                                          val (sG, sC) =
                                            let
                                              fun s (k, sg, sc) =
                                                if k >= nSub then (sg, sc)
                                                else
                                                  let val dy = RealVector.sub (dySub, k) val (_, inG, _, _) = Vector.sub (activeUnits, k)
                                                  in if inG then s (k + 1, sg + dy, sc) else s (k + 1, sg, sc + dy) end
                                            in s (0, 0.0, 0.0) end
                                          val muG = sG / Real.fromInt nG
                                          val muC = sC / Real.fromInt nC
                                          val wG = nUf / Real.fromInt nG
                                          val wC = nUf / Real.fromInt nC
                                          fun fillPsi k =
                                            if k >= nSub then ()
                                            else
                                              let
                                                val (u, inG, _, _) = Vector.sub (activeUnits, k)
                                                val dy = RealVector.sub (dySub, k)
                                                val pVal = if inG then wG * (dy - muG) else ~wC * (dy - muC)
                                              in RealArray.update (psiArr, u, pVal); fillPsi (k + 1) end
                                        in fillPsi 0; muG - muC end
                                    | SOME cv =>
                                        let
                                          val xSub = RealVector.tabulate (nSub * kCov, fn idx =>
                                            let
                                              val k = idx div kCov
                                              val j = idx mod kCov
                                              val (_, _, _, rB) = Vector.sub (activeUnits, k)
                                            in RealVector.sub (cv, rB * kCov + j) end)
                                          val gMask = Vector.tabulate (nSub, fn k => if #2 (Vector.sub (activeUnits, k)) then 1 else 0)
                                          val (pHat, xEff, _) = fitPropensity (nSub, kCov, xSub, gMask, 1.0e~6)
                                          val pEff = RealVector.length xEff div nSub
                                          val m0Hat = fitOlsSubset (nSub, pEff, xEff, dySub, gMask, 0)
                                          val wG = RealVector.tabulate (nSub, fn k =>
                                            if Vector.sub (gMask, k) = 1 then nUf / Real.fromInt nG else 0.0)
                                          val rawC = RealVector.tabulate (nSub, fn k =>
                                            if Vector.sub (gMask, k) = 0 then
                                              let val pk = RealVector.sub (pHat, k) in pk / (1.0 - pk) end
                                            else 0.0)
                                          val sumRawC = RealVector.foldl (op +) 0.0 rawC
                                          val wC = RealVector.map (fn r => if sumRawC > 0.0 then nUf * r / sumRawC else 0.0) rawC
                                          val diff = RealVector.tabulate (nSub, fn k => RealVector.sub (dySub, k) - RealVector.sub (m0Hat, k))
                                          val thetaG =
                                            let fun s (k, a) = if k >= nSub then a / nUf else s (k + 1, a + RealVector.sub (wG, k) * RealVector.sub (diff, k))
                                            in s (0, 0.0) end
                                          val thetaC =
                                            let fun s (k, a) = if k >= nSub then a / nUf else s (k + 1, a + RealVector.sub (wC, k) * RealVector.sub (diff, k))
                                            in s (0, 0.0) end
                                          val att = thetaG - thetaC
                                          (* Outcome regression & propensity score influence terms *)
                                          val xC_xC = RealArray.array (pEff * pEff, 0.0)
                                          val xPs_h = RealArray.array (pEff * pEff, 0.0)
                                          val meanWdiffX = RealArray.array (pEff, 0.0)
                                          val meanWCX = RealArray.array (pEff, 0.0)
                                          val () =
                                            let
                                              fun acc k =
                                                if k >= nSub then ()
                                                else
                                                  let
                                                    val pk = RealVector.sub (pHat, k)
                                                    val wDiff = RealVector.sub (wG, k) - RealVector.sub (wC, k)
                                                    val wCk = RealVector.sub (wC, k)
                                                    val dk = RealVector.sub (diff, k) - thetaC
                                                    val isC = Vector.sub (gMask, k) = 0
                                                    fun jLoop j =
                                                      if j >= pEff then ()
                                                      else
                                                        let
                                                          val xkj = RealVector.sub (xEff, k * pEff + j)
                                                          val () = RealArray.update (meanWdiffX, j, RealArray.sub (meanWdiffX, j) + wDiff * xkj / nUf)
                                                          val () = RealArray.update (meanWCX, j, RealArray.sub (meanWCX, j) + wCk * dk * xkj / nUf)
                                                          fun lLoop l =
                                                            if l >= pEff then ()
                                                            else
                                                              let
                                                                val xkl = RealVector.sub (xEff, k * pEff + l)
                                                                val idx = j * pEff + l
                                                                val () = if isC then RealArray.update (xC_xC, idx, RealArray.sub (xC_xC, idx) + xkj * xkl / nUf) else ()
                                                                val () = RealArray.update (xPs_h, idx, RealArray.sub (xPs_h, idx) + pk * (1.0 - pk) * xkj * xkl / nUf)
                                                              in lLoop (l + 1) end
                                                        in lLoop 0; jLoop (j + 1) end
                                                  in jLoop 0; acc (k + 1) end
                                            in acc 0 end
                                          val orGain = solveSymPinv (pEff, RealArray.vector xC_xC, RealArray.vector meanWdiffX)
                                          val psGain = solveSymPinv (pEff, RealArray.vector xPs_h, RealArray.vector meanWCX)
                                          fun fillPsi k =
                                            if k >= nSub then ()
                                            else
                                              let
                                                val (u, _, _, _) = Vector.sub (activeUnits, k)
                                                val isC = Vector.sub (gMask, k) = 0
                                                val gk = Real.fromInt (Vector.sub (gMask, k))
                                                val pk = RealVector.sub (pHat, k)
                                                val dk = RealVector.sub (diff, k)
                                                val psiMain = RealVector.sub (wG, k) * (dk - thetaG) - RealVector.sub (wC, k) * (dk - thetaC)
                                                fun dotGain (gVec, factor) =
                                                  let fun s (j, a) = if j >= pEff then a else s (j + 1, a + RealVector.sub (gVec, j) * RealVector.sub (xEff, k * pEff + j))
                                                  in factor * s (0, 0.0) end
                                                val psiOr = if isC then ~ (dotGain (orGain, dk)) else 0.0
                                                val psiPs = ~ (dotGain (psGain, gk - pk))
                                              in
                                                RealArray.update (psiArr, u, psiMain + psiOr + psiPs);
                                                fillPsi (k + 1)
                                              end
                                        in fillPsi 0; att end
                                  val psiVec = RealArray.vector psiArr
                                  val se = Math.sqrt (RealVector.foldl (fn (v, a) => a + v * v) 0.0 psiVec) / nUf
                                in
                                  loopT (ti + 1, {group = g, time = tVal, att = attVal, se = se, psi = psiVec, nG = nG} :: accT)
                                end
                            end
                in
                  loopT (0, acc)
                end
          in loopG (0, []) end

        val mCells = Vector.length gtCells
        val () = if mCells = 0 then StatsError.fail (StatsError.InsufficientData, "no valid (group, time) cells for Callaway-Sant'Anna") else ()

        (* Rademacher multiplier bootstrap for uniform simultaneous bands *)
        val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        fun multiplierBootstrap (psis : RealVector.vector vector, ses : RealVector.vector) : real =
          let
            val m = Vector.length psis
            val nUf = Real.fromInt nUnits
            val maxStats = RealArray.array (nBootstrap, 0.0)
            fun drawBoot (b, gen) =
              if b >= nBootstrap then ()
              else
                let
                  val xiArr = RealArray.array (nUnits, 1.0)
                  fun fillXi (u, gCur) =
                    if u >= nUnits then gCur
                    else
                      let val (coin, gNext) = Random.bool gCur
                      in RealArray.update (xiArr, u, if coin then 1.0 else ~1.0); fillXi (u + 1, gNext) end
                  val genNext = fillXi (0, gen)
                  val xiV = RealArray.vector xiArr
                  fun maxCell (k, mx) =
                    if k >= m then mx
                    else
                      let
                        val sek = RealVector.sub (ses, k)
                      in
                        if sek <= 1.0e~15 then maxCell (k + 1, mx)
                        else
                          let
                            val psik = Vector.sub (psis, k)
                            fun dot (u, a) = if u >= nUnits then a else dot (u + 1, a + RealVector.sub (xiV, u) * RealVector.sub (psik, u))
                            val tStat = Real.abs ((dot (0, 0.0) / nUf) / sek)
                          in maxCell (k + 1, Real.max (mx, tStat)) end
                      end
                in
                  RealArray.update (maxStats, b, maxCell (0, 0.0));
                  drawBoot (b + 1, genNext)
                end
            val () = drawBoot (0, Random.fromSeed seed)
            val sortedMax = sortReals (RealArray.vector maxStats)
          in
            Real.max (zCrit, quantileSorted (sortedMax, 1.0 - alpha))
          end

        val cellPsis = Vector.map #psi gtCells
        val cellSes = RealVector.tabulate (mCells, fn k => #se (Vector.sub (gtCells, k)))
        val unifCrit = multiplierBootstrap (cellPsis, cellSes)

        val attGtRows = Vector.tabulate (mCells, fn k =>
          let
            val c = Vector.sub (gtCells, k)
            val att = #att c
            val se = #se c
            val (_, pv, ciLo, ciHi) = normalInference (att, se, alpha)
            val uHw = unifCrit * se
          in
            {
              group = #group c,
              time = #time c,
              att = att,
              se = se,
              ciLo = ciLo,
              ciHi = ciHi,
              uniformBandLo = att - uHw,
              uniformBandHi = att + uHw,
              pValue = pv
            }
          end)

        (* Overall post-treatment ATT (t >= g) weighted by cohort size nG *)
        val postCells =
          let
            fun collect (k, acc) =
              if k >= mCells then Vector.fromList (List.rev acc)
              else
                let val c = Vector.sub (gtCells, k)
                in if Int64.>= (#time c, #group c) then collect (k + 1, c :: acc) else collect (k + 1, acc) end
          in collect (0, []) end
        val (overallAtt, overallSe, overallCiLo, overallCiHi, overallPValue) =
          if Vector.length postCells = 0 then
            (0.0 / 0.0, 0.0 / 0.0, 0.0 / 0.0, 0.0 / 0.0, 0.0 / 0.0)
          else
            let
              val sumW = Real.fromInt (Vector.foldl (fn (c, s) => s + #nG c) 0 postCells)
              val est = Vector.foldl (fn (c, s) => s + (Real.fromInt (#nG c) / sumW) * #att c) 0.0 postCells
              val psiTot = RealVector.tabulate (nUnits, fn u =>
                Vector.foldl (fn (c, s) => s + (Real.fromInt (#nG c) / sumW) * RealVector.sub (#psi c, u)) 0.0 postCells)
              val se = Math.sqrt (RealVector.foldl (fn (v, a) => a + v * v) 0.0 psiTot) / Real.fromInt nUnits
              val (_, pv, lo, hi) = normalInference (est, se, alpha)
            in (est, se, lo, hi, pv) end

        (* Dynamic event-time aggregation by relTime = time - group *)
        val relVals = Vector.tabulate (mCells, fn k =>
          let val c = Vector.sub (gtCells, k)
          in safeInt64Diff (#time c, #group c) end)
        val relOrd = sortIndicesBy (mCells, fn (a, b) => Vector.sub (relVals, a) <= Vector.sub (relVals, b))
        val uniqueRels =
          let
            fun go (idx, prev, acc) =
              if idx >= mCells then Vector.fromList (List.rev acc)
              else
                let val r = Vector.sub (relVals, Array.sub (relOrd, idx))
                in if idx = 0 orelse r <> prev then go (idx + 1, r, r :: acc) else go (idx + 1, prev, acc) end
          in go (0, 0, []) end
        val nRels = Vector.length uniqueRels
        val dynRaw = Vector.tabulate (nRels, fn rIdx =>
          let
            val r = Vector.sub (uniqueRels, rIdx)
            val sub =
              let fun col (k, acc) = if k >= mCells then Vector.fromList (List.rev acc) else if Vector.sub (relVals, k) = r then col (k + 1, Vector.sub (gtCells, k) :: acc) else col (k + 1, acc)
              in col (0, []) end
            val sumW = Real.fromInt (Vector.foldl (fn (c, s) => s + #nG c) 0 sub)
            val est = Vector.foldl (fn (c, s) => s + (Real.fromInt (#nG c) / sumW) * #att c) 0.0 sub
            val psiR = RealVector.tabulate (nUnits, fn u =>
              Vector.foldl (fn (c, s) => s + (Real.fromInt (#nG c) / sumW) * RealVector.sub (#psi c, u)) 0.0 sub)
            val seR = Math.sqrt (RealVector.foldl (fn (v, a) => a + v * v) 0.0 psiR) / Real.fromInt nUnits
          in {relTime = r, att = est, se = seR, psi = psiR} end)
        val dynCrit = multiplierBootstrap (Vector.map #psi dynRaw, RealVector.tabulate (nRels, fn k => #se (Vector.sub (dynRaw, k))))
        val dynamicAtt = Vector.tabulate (nRels, fn k =>
          let
            val d = Vector.sub (dynRaw, k)
            val (_, _, lo, hi) = normalInference (#att d, #se d, alpha)
            val uHw = dynCrit * #se d
          in
            {relTime = #relTime d, att = #att d, se = #se d, ciLo = lo, ciHi = hi,
             uniformBandLo = #att d - uHw, uniformBandHi = #att d + uHw}
          end)
      in
        {
          attGt = attGtRows,
          overallAtt = overallAtt,
          overallSe = overallSe,
          overallCiLo = overallCiLo,
          overallCiHi = overallCiHi,
          overallPValue = overallPValue,
          dynamicAtt = dynamicAtt,
          uniformCritVal = unifCrit,
          nUnits = nUnits
        }
      end)

  (* ---- IPW, AIPW & Propensity Matching ---- *)

  fun ipw {y, treat, x, estimand, normalized, trimTol, alpha} : treatment_effect =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if not (Real.isFinite trimTol) orelse trimTol <= 0.0 orelse trimTol >= 0.49 then
            StatsError.fail (StatsError.InvalidConfig, "trimTol must lie in (0, 0.49)")
          else ()
        val (n, yv) = checkVec1D ("y", y)
        val wVec = checkBinaryVec ("treat", n, treat)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val n1 = Vector.foldl (fn (w, s) => s + w) 0 wVec
        val n0 = n - n1
        val () = if n1 < 2 orelse n0 < 2 then StatsError.fail (StatsError.InsufficientData, "need at least 2 treated and 2 control units") else ()
        val (eHat, xEff, _) = fitPropensity (n, p, xv, wVec, trimTol)
        val pEff = RealVector.length xEff div n
        val nf = Real.fromInt n
        val pTreat = Real.fromInt n1 / nf

        val (est, rawPsi, mu1Val, mu0Val, d1Val, d0Val) =
          case estimand of
            ATE =>
              let
                val w1 = RealVector.tabulate (n, fn i => if Vector.sub (wVec, i) = 1 then 1.0 / RealVector.sub (eHat, i) else 0.0)
                val w0 = RealVector.tabulate (n, fn i => if Vector.sub (wVec, i) = 0 then 1.0 / (1.0 - RealVector.sub (eHat, i)) else 0.0)
                val d1 = if normalized then RealVector.foldl (op +) 0.0 w1 else nf
                val d0 = if normalized then RealVector.foldl (op +) 0.0 w0 else nf
                val mu1 = let fun s (i, a) = if i >= n then a / d1 else s (i + 1, a + RealVector.sub (w1, i) * RealVector.sub (yv, i)) in s (0, 0.0) end
                val mu0 = let fun s (i, a) = if i >= n then a / d0 else s (i + 1, a + RealVector.sub (w0, i) * RealVector.sub (yv, i)) in s (0, 0.0) end
                val tau = mu1 - mu0
                val psi = RealVector.tabulate (n, fn i =>
                  let
                    val yi = RealVector.sub (yv, i)
                    val wi1 = RealVector.sub (w1, i)
                    val wi0 = RealVector.sub (w0, i)
                  in
                    if normalized then (nf / d1) * wi1 * (yi - mu1) - (nf / d0) * wi0 * (yi - mu0)
                    else wi1 * yi - wi0 * yi - tau
                  end)
              in (tau, psi, mu1, mu0, d1, d0) end
          | ATT =>
              let
                val w0 = RealVector.tabulate (n, fn i =>
                  if Vector.sub (wVec, i) = 0 then let val e = RealVector.sub (eHat, i) in e / (1.0 - e) end else 0.0)
                val d0 = if normalized then RealVector.foldl (op +) 0.0 w0 else Real.fromInt n1
                val mu1 =
                  let fun s (i, a) = if i >= n then a / Real.fromInt n1 else s (i + 1, if Vector.sub (wVec, i) = 1 then a + RealVector.sub (yv, i) else a)
                  in s (0, 0.0) end
                val mu0 =
                  let fun s (i, a) = if i >= n then a / d0 else s (i + 1, a + RealVector.sub (w0, i) * RealVector.sub (yv, i))
                  in s (0, 0.0) end
                val tau = mu1 - mu0
                val psi = RealVector.tabulate (n, fn i =>
                  let
                    val yi = RealVector.sub (yv, i)
                    val wi = Real.fromInt (Vector.sub (wVec, i))
                    val w0i = RealVector.sub (w0, i)
                  in
                    if normalized then
                      (wi / pTreat) * (yi - mu1) - (w0i / (d0 / nf)) * (yi - mu0)
                    else
                      (wi / pTreat) * (yi - tau) - (w0i / pTreat) * yi
                  end)
              in (tau, psi, mu1, mu0, Real.fromInt n1, d0) end

        (* Adjust influence function for propensity parameter uncertainty: psi_adj = psi + G^T H^{-1} s_i *)
        val hessArr = RealArray.array (pEff * pEff, 0.0)
        val gArr = RealArray.array (pEff, 0.0)
        val () =
          let
            fun acc i =
              if i >= n then ()
              else
                let
                  val ei = RealVector.sub (eHat, i)
                  val wi = Real.fromInt (Vector.sub (wVec, i))
                  val yi = RealVector.sub (yv, i)
                  val wt = ei * (1.0 - ei)
                  val dTauDeta =
                    case estimand of
                      ATE =>
                        if normalized then
                          ~((nf / d1Val) * (wi * (1.0 - ei) / ei) * (yi - mu1Val)
                            + (nf / d0Val) * ((1.0 - wi) * ei / (1.0 - ei)) * (yi - mu0Val))
                        else
                          ~((wi * (1.0 - ei) / ei) * yi + ((1.0 - wi) * ei / (1.0 - ei)) * yi)
                    | ATT =>
                        if normalized then
                          ~((nf / d0Val) * ((1.0 - wi) * ei / (1.0 - ei)) * (yi - mu0Val))
                        else
                          ~(((1.0 - wi) * ei / (1.0 - ei)) / pTreat * yi)
                  fun jLoop j =
                    if j >= pEff then ()
                    else
                      let
                        val xij = RealVector.sub (xEff, i * pEff + j)
                        val () = RealArray.update (gArr, j, RealArray.sub (gArr, j) + dTauDeta * xij / nf)
                        fun kLoop k =
                          if k >= pEff then ()
                          else (RealArray.update (hessArr, j * pEff + k,
                                  RealArray.sub (hessArr, j * pEff + k) + wt * xij * RealVector.sub (xEff, i * pEff + k) / nf);
                                kLoop (k + 1))
                      in kLoop 0; jLoop (j + 1) end
                in jLoop 0; acc (i + 1) end
          in acc 0 end
        val gain =
          (solveSymLinear (pEff, RealArray.vector hessArr, RealArray.vector gArr))
          handle _ => RealVector.tabulate (pEff, fn _ => 0.0)
        val psiAdj = RealVector.tabulate (n, fn i =>
          let
            val r = Real.fromInt (Vector.sub (wVec, i)) - RealVector.sub (eHat, i)
            fun dot (j, a) = if j >= pEff then a else dot (j + 1, a + RealVector.sub (gain, j) * RealVector.sub (xEff, i * pEff + j))
          in RealVector.sub (rawPsi, i) + r * dot (0, 0.0) end)
        val meanPsi = RealVector.foldl (op +) 0.0 psiAdj / nf
        val ssPsi = RealVector.foldl (fn (v, a) => let val d = v - meanPsi in a + d * d end) 0.0 psiAdj
        val se = Math.sqrt (ssPsi / (nf * nf))
        val (stat, pv, ciLo, ciHi) = normalInference (est, se, alpha)
      in
        {
          estimand = estimand, estimate = est, se = se, stat = stat, pValue = pv,
          ciLo = ciLo, ciHi = ciHi, n = n, nTreated = n1, nControl = n0
        }
      end)

  fun aipw {y, treat, x, estimand, trimTol, crossFitFolds, seed, alpha} : treatment_effect =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if not (Real.isFinite trimTol) orelse trimTol <= 0.0 orelse trimTol >= 0.49 then
            StatsError.fail (StatsError.InvalidConfig, "trimTol must lie in (0, 0.49)")
          else ()
        val () =
          case crossFitFolds of
            NONE => ()
          | SOME k =>
              if k < 2 then StatsError.fail (StatsError.InvalidConfig, "crossFitFolds must be >= 2")
              else ()
        val (n, yv) = checkVec1D ("y", y)
        val wVec = checkBinaryVec ("treat", n, treat)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val n1 = Vector.foldl (fn (w, s) => s + w) 0 wVec
        val n0 = n - n1
        val () = if n1 < 2 orelse n0 < 2 then StatsError.fail (StatsError.InsufficientData, "need at least 2 treated and 2 control units") else ()
        val (pEff, xEff) = ensureIntercept (n, p, xv)

        val (eHat, mu0Hat, mu1Hat) =
          case crossFitFolds of
            NONE =>
              let
                val (eh, _, _) = fitPropensity (n, p, xv, wVec, trimTol)
                val m0 = fitOlsSubset (n, pEff, xEff, yv, wVec, 0)
                val m1 = fitOlsSubset (n, pEff, xEff, yv, wVec, 1)
              in (eh, m0, m1) end
          | SOME kFolds =>
              let
                val () = if kFolds > n then StatsError.fail (StatsError.InsufficientData, "crossFitFolds exceeds sample size n") else ()
                (* Stratify K-fold assignment by treatment arm so every training fold has both treated and control units *)
                val trAll =
                  let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if Vector.sub (wVec, i) = 1 then c (i + 1, i :: a) else c (i + 1, a)
                  in c (0, []) end
                val ctAll =
                  let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if Vector.sub (wVec, i) = 0 then c (i + 1, i :: a) else c (i + 1, a)
                  in c (0, []) end
                val (g1, g2) = Random.split (Random.fromSeed seed)
                val permTr = T.toVector (#1 (T.randPerm n1 g1))
                val permCt = T.toVector (#1 (T.randPerm n0 g2))
                val foldOf = Array.array (n, 0)
                val () =
                  let
                    fun assignTr pos =
                      if pos >= n1 then ()
                      else (Array.update (foldOf, Vector.sub (trAll, Int64.toInt (Vector.sub (permTr, pos))), pos mod kFolds);
                            assignTr (pos + 1))
                    fun assignCt pos =
                      if pos >= n0 then ()
                      else (Array.update (foldOf, Vector.sub (ctAll, Int64.toInt (Vector.sub (permCt, pos))), pos mod kFolds);
                            assignCt (pos + 1))
                  in assignTr 0; assignCt 0 end
                val eArr = RealArray.array (n, 0.5)
                val m0Arr = RealArray.array (n, 0.0)
                val m1Arr = RealArray.array (n, 0.0)
                fun runFold f =
                  if f >= kFolds then ()
                  else
                    let
                      val trainIdx =
                        let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if Array.sub (foldOf, i) <> f then c (i + 1, i :: a) else c (i + 1, a)
                        in c (0, []) end
                      val testIdx =
                        let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if Array.sub (foldOf, i) = f then c (i + 1, i :: a) else c (i + 1, a)
                        in c (0, []) end
                      val nTr = Vector.length trainIdx
                      val nTe = Vector.length testIdx
                      val xTr = RealVector.tabulate (nTr * pEff, fn idx =>
                        RealVector.sub (xEff, Vector.sub (trainIdx, idx div pEff) * pEff + (idx mod pEff)))
                      val yTr = RealVector.tabulate (nTr, fn r => RealVector.sub (yv, Vector.sub (trainIdx, r)))
                      val wTr = Vector.tabulate (nTr, fn r => Vector.sub (wVec, Vector.sub (trainIdx, r)))
                      val (_, _, betaProp) = fitPropensity (nTr, pEff, xTr, wTr, trimTol)
                      val bLen = RealVector.length betaProp
                      (* Fit outcome models on training fold *)
                      val m0Tr =
                        let
                          val idxs0 =
                            let fun c (r, a) = if r >= nTr then Vector.fromList (List.rev a) else if Vector.sub (wTr, r) = 0 then c (r + 1, Vector.sub (trainIdx, r) :: a) else c (r + 1, a)
                            in c (0, []) end
                          val m0Cnt = Vector.length idxs0
                          val () = if m0Cnt <= 0 then StatsError.fail (StatsError.InsufficientData, "empty control fold in cross-fitting") else ()
                          val x0T = T.fromRealVector ([m0Cnt, pEff], RealVector.tabulate (m0Cnt * pEff, fn idx =>
                            RealVector.sub (xEff, Vector.sub (idxs0, idx div pEff) * pEff + (idx mod pEff))))
                          val y0T = T.fromRealVector ([m0Cnt], RealVector.tabulate (m0Cnt, fn r => RealVector.sub (yv, Vector.sub (idxs0, r))))
                        in Regression.fitOls {x = x0T, y = y0T, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05} end
                      val m1Tr =
                        let
                          val idxs1 =
                            let fun c (r, a) = if r >= nTr then Vector.fromList (List.rev a) else if Vector.sub (wTr, r) = 1 then c (r + 1, Vector.sub (trainIdx, r) :: a) else c (r + 1, a)
                            in c (0, []) end
                          val m1Cnt = Vector.length idxs1
                          val () = if m1Cnt <= 0 then StatsError.fail (StatsError.InsufficientData, "empty treated fold in cross-fitting") else ()
                          val x1T = T.fromRealVector ([m1Cnt, pEff], RealVector.tabulate (m1Cnt * pEff, fn idx =>
                            RealVector.sub (xEff, Vector.sub (idxs1, idx div pEff) * pEff + (idx mod pEff))))
                          val y1T = T.fromRealVector ([m1Cnt], RealVector.tabulate (m1Cnt, fn r => RealVector.sub (yv, Vector.sub (idxs1, r))))
                        in Regression.fitOls {x = x1T, y = y1T, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05} end
                      val xTeT = T.fromRealVector ([nTe, pEff], RealVector.tabulate (nTe * pEff, fn idx =>
                        RealVector.sub (xEff, Vector.sub (testIdx, idx div pEff) * pEff + (idx mod pEff))))
                      val p0Te = T.toRealVector (#mean (Regression.predict m0Tr {xNew = xTeT, alpha = 0.05}))
                      val p1Te = T.toRealVector (#mean (Regression.predict m1Tr {xNew = xTeT, alpha = 0.05}))
                      fun fillTe r =
                        if r >= nTe then ()
                        else
                          let
                            val i = Vector.sub (testIdx, r)
                            fun etaLoop (j, a) = if j >= bLen then a else etaLoop (j + 1, a + RealVector.sub (xEff, i * pEff + j) * RealVector.sub (betaProp, j))
                            val eVal = Real.max (trimTol, Real.min (1.0 - trimTol, Special.expit (etaLoop (0, 0.0))))
                          in
                            RealArray.update (eArr, i, eVal);
                            RealArray.update (m0Arr, i, RealVector.sub (p0Te, r));
                            RealArray.update (m1Arr, i, RealVector.sub (p1Te, r));
                            fillTe (r + 1)
                          end
                    in fillTe 0; runFold (f + 1) end
                val () = runFold 0
              in (RealArray.vector eArr, RealArray.vector m0Arr, RealArray.vector m1Arr) end

        val nf = Real.fromInt n
        val pTreat = Real.fromInt n1 / nf
        val (est, se) =
          case estimand of
            ATE =>
              let
                val phi = RealVector.tabulate (n, fn i =>
                  let
                    val wi = Real.fromInt (Vector.sub (wVec, i))
                    val yi = RealVector.sub (yv, i)
                    val ei = RealVector.sub (eHat, i)
                    val m0 = RealVector.sub (mu0Hat, i)
                    val m1 = RealVector.sub (mu1Hat, i)
                  in (m1 - m0) + wi * (yi - m1) / ei - (1.0 - wi) * (yi - m0) / (1.0 - ei) end)
                val meanPhi = RealVector.foldl (op +) 0.0 phi / nf
                val varPhi = RealVector.foldl (fn (v, a) => let val d = v - meanPhi in a + d * d end) 0.0 phi / (nf * Real.fromInt (n - 1))
              in (meanPhi, Math.sqrt (Real.max (0.0, varPhi))) end
          | ATT =>
              let
                val raw = RealVector.tabulate (n, fn i =>
                  let
                    val wi = Real.fromInt (Vector.sub (wVec, i))
                    val yi = RealVector.sub (yv, i)
                    val ei = RealVector.sub (eHat, i)
                    val m0 = RealVector.sub (mu0Hat, i)
                  in (wi / pTreat) * (yi - m0) - ((1.0 - wi) * ei / (pTreat * (1.0 - ei))) * (yi - m0) end)
                val tau = RealVector.foldl (op +) 0.0 raw / nf
                val psi = RealVector.tabulate (n, fn i =>
                  RealVector.sub (raw, i) - (Real.fromInt (Vector.sub (wVec, i)) / pTreat) * tau)
                val varPsi = RealVector.foldl (fn (v, a) => a + v * v) 0.0 psi / (nf * Real.fromInt (n - 1))
              in (tau, Math.sqrt (Real.max (0.0, varPsi))) end
        val (stat, pv, ciLo, ciHi) = normalInference (est, se, alpha)
      in
        {
          estimand = estimand, estimate = est, se = se, stat = stat, pValue = pv,
          ciLo = ciLo, ciHi = ciHi, n = n, nTreated = n1, nControl = n0
        }
      end)

  fun runMatchingCore (n : int, yv : RealVector.vector, wVec : int vector, pHat : RealVector.vector,
                       estimand : estimand, nNeighbors : int, caliper : real option, replace : bool,
                       computeAiSe : bool) =
    let
      val trIdx =
        let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if Vector.sub (wVec, i) = 1 then c (i + 1, i :: a) else c (i + 1, a)
        in c (0, []) end
      val ctIdx =
        let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if Vector.sub (wVec, i) = 0 then c (i + 1, i :: a) else c (i + 1, a)
        in c (0, []) end
      val n1 = Vector.length trIdx
      val n0 = Vector.length ctIdx
      val () = if n1 = 0 orelse n0 = 0 then StatsError.fail (StatsError.InsufficientData, "need both treated and control units for matching") else ()
      val kMatchW = RealArray.array (n, 0.0)
      val kMatchW2 = RealArray.array (n, 0.0)
      val y0Imputed = RealArray.array (n, 0.0)
      val y1Imputed = RealArray.array (n, 0.0)
      val matchedFlag = Array.array (n, false)

      fun findKNearest (score : real, pool : int vector, used : bool array option,
                        calOpt : real option, kReq : int) : int list =
        let
          val m = Vector.length pool
          val cands =
            let
              fun collect (idx, acc) =
                if idx >= m then acc
                else
                  let
                    val j = Vector.sub (pool, idx)
                    val okUsed = case used of NONE => true | SOME uArr => not (Array.sub (uArr, j))
                    val dist = Real.abs (score - RealVector.sub (pHat, j))
                    val okCal = case calOpt of NONE => true | SOME cal => dist <= cal
                  in
                    if okUsed andalso okCal then collect (idx + 1, (dist, j) :: acc)
                    else collect (idx + 1, acc)
                  end
            in Vector.fromList (collect (0, [])) end
          val nc = Vector.length cands
        in
          if nc = 0 then []
          else
            let
              val ord = sortIndicesBy (nc, fn (a, b) => #1 (Vector.sub (cands, a)) <= #1 (Vector.sub (cands, b)))
              val take = Int.min (kReq, nc)
              fun getL (k, acc) =
                if k >= take then List.rev acc
                else
                  let val j = #2 (Vector.sub (cands, Array.sub (ord, k)))
                  in (case used of NONE => () | SOME uArr => Array.update (uArr, j, true)); getL (k + 1, j :: acc) end
            in getL (0, []) end
        end

      val usedCtrl = if replace then NONE else SOME (Array.array (n, false))
      val () =
        let
          fun matchTr a =
            if a >= n1 then ()
            else
              let
                val i = Vector.sub (trIdx, a)
                val nbrs = findKNearest (RealVector.sub (pHat, i), ctIdx, usedCtrl, caliper, nNeighbors)
              in
                case nbrs of
                  [] => ()
                | _ =>
                    let
                      val mLen = Real.fromInt (length nbrs)
                      val invM = 1.0 / mLen
                      val invM2 = invM * invM
                      val yBar0 = List.foldl (fn (j, s) => s + RealVector.sub (yv, j)) 0.0 nbrs / mLen
                    in
                      Array.update (matchedFlag, i, true);
                      RealArray.update (y1Imputed, i, RealVector.sub (yv, i));
                      RealArray.update (y0Imputed, i, yBar0);
                      List.app (fn j =>
                        (RealArray.update (kMatchW, j, RealArray.sub (kMatchW, j) + invM);
                         RealArray.update (kMatchW2, j, RealArray.sub (kMatchW2, j) + invM2))) nbrs
                    end;
                matchTr (a + 1)
              end
        in matchTr 0 end

      val () =
        case estimand of
          ATT => ()
        | ATE =>
            let
              val usedTr = if replace then NONE else SOME (Array.array (n, false))
              fun matchCt a =
                if a >= n0 then ()
                else
                  let
                    val i = Vector.sub (ctIdx, a)
                    val nbrs = findKNearest (RealVector.sub (pHat, i), trIdx, usedTr, caliper, nNeighbors)
                  in
                    case nbrs of
                      [] => ()
                    | _ =>
                        let
                          val mLen = Real.fromInt (length nbrs)
                          val invM = 1.0 / mLen
                          val invM2 = invM * invM
                          val yBar1 = List.foldl (fn (j, s) => s + RealVector.sub (yv, j)) 0.0 nbrs / mLen
                        in
                          Array.update (matchedFlag, i, true);
                          RealArray.update (y0Imputed, i, RealVector.sub (yv, i));
                          RealArray.update (y1Imputed, i, yBar1);
                          List.app (fn j =>
                            (RealArray.update (kMatchW, j, RealArray.sub (kMatchW, j) + invM);
                             RealArray.update (kMatchW2, j, RealArray.sub (kMatchW2, j) + invM2))) nbrs
                        end;
                    matchCt (a + 1)
                  end
            in matchCt 0 end

      val (nTarget, nMatched) =
        let
          val targetPool = case estimand of ATT => trIdx | ATE => Vector.tabulate (n, fn i => i)
          val nt = Vector.length targetPool
          val nm = Vector.foldl (fn (i, c) => if Array.sub (matchedFlag, i) then c + 1 else c) 0 targetPool
        in (nt, nm) end
      val nUnmatched = nTarget - nMatched
      val () = if nMatched = 0 then StatsError.fail (StatsError.InsufficientData, "no units matched within caliper") else ()

      val est =
        let
          val sumDiff =
            let
              fun loop (i, acc) =
                if i >= n then acc
                else if Array.sub (matchedFlag, i) then
                  loop (i + 1, acc + (RealArray.sub (y1Imputed, i) - RealArray.sub (y0Imputed, i)))
                else loop (i + 1, acc)
            in loop (0, 0.0) end
        in sumDiff / Real.fromInt nMatched end

      val se =
        if not computeAiSe then 0.0
        else
          let
            (* Within-group nearest-neighbor conditional variance sigma^2_i (Abadie & Imbens 2006),
               without applying cross-group caliper so within-arm neighbors are always found *)
            val sig2 = RealArray.array (n, 0.0)
            fun withinPool (pool : int vector) =
              let
                val mp = Vector.length pool
                val kSelf = Int.min (nNeighbors, mp - 1)
              in
                if kSelf <= 0 then ()
                else
                  let
                    fun loop a =
                      if a >= mp then ()
                      else
                        let
                          val i = Vector.sub (pool, a)
                          val others = Vector.tabulate (mp - 1, fn b => Vector.sub (pool, if b < a then b else b + 1))
                          val nbrs = findKNearest (RealVector.sub (pHat, i), others, NONE, NONE, kSelf)
                          val nNbr = length nbrs
                        in
                          if nNbr > 0 then
                            let
                              val kf = Real.fromInt nNbr
                              val yMean = List.foldl (fn (j, s) => s + RealVector.sub (yv, j)) 0.0 nbrs / kf
                              val d = RealVector.sub (yv, i) - yMean
                            in RealArray.update (sig2, i, (kf / (kf + 1.0)) * d * d) end
                          else ();
                          loop (a + 1)
                        end
                  in loop 0 end
              end
            val () = (withinPool trIdx; withinPool ctIdx)
            val vAi =
              case estimand of
                ATE =>
                  let
                    fun loop (i, acc) =
                      if i >= n then acc / (Real.fromInt nMatched * Real.fromInt nMatched)
                      else
                        let
                          val km = RealArray.sub (kMatchW, i)
                          val km2 = RealArray.sub (kMatchW2, i)
                          val s2i = RealArray.sub (sig2, i)
                          val term =
                            if Array.sub (matchedFlag, i) then
                              let val d = (RealArray.sub (y1Imputed, i) - RealArray.sub (y0Imputed, i)) - est
                              in d * d + (km * km + 2.0 * km - km2) * s2i end
                            else (km * km - km2) * s2i
                        in loop (i + 1, acc + term) end
                  in loop (0, 0.0) end
              | ATT =>
                  let
                    fun loop (i, acc) =
                      if i >= n then acc / (Real.fromInt nMatched * Real.fromInt nMatched)
                      else if Vector.sub (wVec, i) = 1 then
                        if Array.sub (matchedFlag, i) then
                          let val d = (RealArray.sub (y1Imputed, i) - RealArray.sub (y0Imputed, i)) - est
                          in loop (i + 1, acc + d * d) end
                        else loop (i + 1, acc)
                      else
                        let
                          val km = RealArray.sub (kMatchW, i)
                          val km2 = RealArray.sub (kMatchW2, i)
                        in loop (i + 1, acc + (km * km - km2) * RealArray.sub (sig2, i)) end
                  in loop (0, 0.0) end
          in Math.sqrt (Real.max (0.0, vAi)) end
    in
      (est, se, nMatched, nUnmatched)
    end

  fun propensityMatch {y, treat, x, estimand, nNeighbors, caliper, replace, seMethod, nBootstrap, seed, alpha}
    : match_result =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if nNeighbors < 1 then StatsError.fail (StatsError.InvalidConfig, "nNeighbors must be >= 1")
          else ()
        val () =
          case caliper of
            NONE => ()
          | SOME c => if not (Real.isFinite c) orelse c <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "caliper must be finite and > 0") else ()
        val () =
          if seMethod = MatchBootstrap andalso nBootstrap < 5 then
            StatsError.fail (StatsError.InvalidConfig, "nBootstrap must be >= 5")
          else if seMethod = MatchBootstrap andalso nBootstrap > #maxDraws lim then
            StatsError.fail (StatsError.LimitExceeded, "nBootstrap exceeds maxDraws")
          else ()
        val (n, yv) = checkVec1D ("y", y)
        val wVec = checkBinaryVec ("treat", n, treat)
        val (_, p, xv) = checkMat2D ("x", x, SOME n)
        val (pHat, _, _) = fitPropensity (n, p, xv, wVec, 1.0e~6)
        val (est, aiSe, nMatched, nUnmatched) =
          runMatchingCore (n, yv, wVec, pHat, estimand, nNeighbors, caliper, replace, seMethod = MatchAbadieImbens)
        val se =
          case seMethod of
            MatchAbadieImbens => aiSe
          | MatchBootstrap =>
              let
                val bEsts = RealArray.array (nBootstrap, 0.0)
                fun bootLoop (b, gen) =
                  if b >= nBootstrap then ()
                  else
                    let
                      val idxArr = Array.array (n, 0)
                      fun drawI (k, gCur) =
                        if k >= n then gCur
                        else
                          let val (rIdx, gNext) = Random.int (0, n - 1) gCur
                          in Array.update (idxArr, k, rIdx); drawI (k + 1, gNext) end
                      val genNext = drawI (0, gen)
                      val yB = RealVector.tabulate (n, fn k => RealVector.sub (yv, Array.sub (idxArr, k)))
                      val wB = Vector.tabulate (n, fn k => Vector.sub (wVec, Array.sub (idxArr, k)))
                      val xB = RealVector.tabulate (n * p, fn idx =>
                        RealVector.sub (xv, Array.sub (idxArr, idx div p) * p + (idx mod p)))
                      val n1B = Vector.foldl (op +) 0 wB
                      val estB =
                        if n1B = 0 orelse n1B = n then est
                        else
                          let
                            val (pHatB, _, _) = fitPropensity (n, p, xB, wB, 1.0e~6)
                            val (eb, _, _, _) = runMatchingCore (n, yB, wB, pHatB, estimand, nNeighbors, caliper, replace, false)
                          in eb end
                          handle StatsError.Error _ => est
                    in
                      RealArray.update (bEsts, b, estB);
                      bootLoop (b + 1, genNext)
                    end
                val () = bootLoop (0, Random.fromSeed seed)
                val bVec = RealArray.vector bEsts
                val bMean = RealVector.foldl (op +) 0.0 bVec / Real.fromInt nBootstrap
                val bVar = RealVector.foldl (fn (v, s) => let val d = v - bMean in s + d * d end) 0.0 bVec / Real.fromInt (nBootstrap - 1)
              in Math.sqrt (Real.max (0.0, bVar)) end
        val (stat, pv, ciLo, ciHi) = normalInference (est, se, alpha)
      in
        {
          estimand = estimand, estimate = est, se = se, stat = stat, pValue = pv,
          ciLo = ciLo, ciHi = ciHi, nMatched = nMatched, nUnmatched = nUnmatched,
          propensityScores = T.fromRealVector ([n], pHat)
        }
      end)

  (* ---- Regression Discontinuity Design (Sharp, Fuzzy & McCrary) ---- *)

  fun evalRddKernel (kern : rdd_kernel, u : real) : real =
    let val au = Real.abs u
    in
      if au > 1.0 then 0.0
      else
        case kern of
          KernelTriangular => 1.0 - au
        | KernelEpanechnikov => 0.75 * (1.0 - u * u)
        | KernelUniform => 0.5
    end

  fun kernelIkConst (kern : rdd_kernel) : real =
    case kern of
      KernelTriangular => 3.4375
    | KernelEpanechnikov => 3.1999
    | KernelUniform => 2.7019

  fun sideMoments (sideX : RealVector.vector, sideY : RealVector.vector, h : real, kern : rdd_kernel, deg : int)
    : (RealVector.vector * RealVector.vector * RealVector.vector * int) option =
    let
      val n = RealVector.length sideX
      val d = deg + 1
      val sArr = RealArray.array (d * d, 0.0)
      val syArr = RealArray.array (d, 0.0)
      val cNextArr = RealArray.array (d, 0.0)
      val nEff = ref 0
      val () =
        let
          fun loop i =
            if i >= n then ()
            else
              let
                val xi = RealVector.sub (sideX, i)
                val u = xi / h
                val w = evalRddKernel (kern, u)
              in
                if w > 0.0 then
                  let
                    val () = nEff := !nEff + 1
                    val yi = RealVector.sub (sideY, i)
                    val phi = RealArray.array (d + 1, 1.0)
                    fun pows j = if j > d then () else (RealArray.update (phi, j, RealArray.sub (phi, j - 1) * u); pows (j + 1))
                    val () = pows 1
                    val uNext = RealArray.sub (phi, d)
                    fun rLoop r =
                      if r >= d then ()
                      else
                        let
                          val pr = RealArray.sub (phi, r)
                          val () = RealArray.update (syArr, r, RealArray.sub (syArr, r) + w * pr * yi)
                          val () = RealArray.update (cNextArr, r, RealArray.sub (cNextArr, r) + w * pr * uNext)
                          fun cLoop c =
                            if c >= d then ()
                            else (RealArray.update (sArr, r * d + c, RealArray.sub (sArr, r * d + c) + w * pr * RealArray.sub (phi, c));
                                  cLoop (c + 1))
                        in cLoop 0; rLoop (r + 1) end
                  in rLoop 0 end
                else ();
                loop (i + 1)
              end
        in loop 0 end
    in
      if !nEff < d + 1 then NONE
      else
        let
          val sMat = RealArray.vector sArr
          val sInv = invertSpdStrict (d, sMat)
        in
          case sInv of
            NONE => NONE
          | SOME inv =>
              let
                val syV = RealArray.vector syArr
                val beta = RealVector.tabulate (d, fn r =>
                  let fun dot (c, a) = if c >= d then a else dot (c + 1, a + RealVector.sub (inv, r * d + c) * RealVector.sub (syV, c))
                  in dot (0, 0.0) end)
              in SOME (beta, inv, RealArray.vector cNextArr, !nEff) end
        end
    end

  fun nnResiduals (sortedX : RealVector.vector, yForSorted : RealVector.vector, kNN : int) : RealVector.vector =
    let
      val n = RealVector.length sortedX
    in
      if n <= 1 then RealVector.tabulate (n, fn _ => 0.0)
      else
        RealVector.tabulate (n, fn i =>
          let
            val lo = Int.max (0, i - kNN)
            val hi = Int.min (n - 1, i + kNN)
            fun sumO (j, s, cnt) =
              if j > hi then (s, cnt)
              else if j = i then sumO (j + 1, s, cnt)
              else sumO (j + 1, s + RealVector.sub (yForSorted, j), cnt + 1)
            val (s, cnt) = sumO (lo, 0.0, 0)
            val mu = if cnt > 0 then s / Real.fromInt cnt else RealVector.sub (yForSorted, i)
            val jf = Real.fromInt cnt
            val d = RealVector.sub (yForSorted, i) - mu
          in if cnt > 0 then (jf / (jf + 1.0)) * d * d else 0.0 end)
    end

  fun ikBandwidth (xLeft : RealVector.vector, yLeft : RealVector.vector,
                   xRight : RealVector.vector, yRight : RealVector.vector, kern : rdd_kernel) : real =
    let
      val nL = RealVector.length xLeft
      val nR = RealVector.length xRight
      val n = nL + nR
      val nf = Real.fromInt n
      val xAll = RealVector.tabulate (n, fn i => if i < nL then RealVector.sub (xLeft, i) else RealVector.sub (xRight, i - nL))
      val yAll = RealVector.tabulate (n, fn i => if i < nL then RealVector.sub (yLeft, i) else RealVector.sub (yRight, i - nL))
      val xMean = RealVector.foldl (op +) 0.0 xAll / nf
      val xSd = Math.sqrt (Real.max (1.0e~12, RealVector.foldl (fn (v, a) => let val d = v - xMean in a + d * d end) 0.0 xAll / Real.fromInt (n - 1)))
      val h1 = 1.84 * xSd * Math.pow (nf, ~0.2)
      val (cL, sL, ssL) =
        let fun go (i, c, s, ss) = if i >= nL then (c, s, ss) else if RealVector.sub (xLeft, i) >= ~h1 then let val y = RealVector.sub (yLeft, i) in go (i + 1, c + 1, s + y, ss + y * y) end else go (i + 1, c, s, ss)
        in go (0, 0, 0.0, 0.0) end
      val (cR, sR, ssR) =
        let fun go (i, c, s, ss) = if i >= nR then (c, s, ss) else if RealVector.sub (xRight, i) <= h1 then let val y = RealVector.sub (yRight, i) in go (i + 1, c + 1, s + y, ss + y * y) end else go (i + 1, c, s, ss)
        in go (0, 0, 0.0, 0.0) end
      val fHat = Real.max (1.0e~12, Real.fromInt (cL + cR) / (2.0 * nf * h1))
      fun sampleVar (c, s, ss) = if c <= 1 then 1.0 else Real.max (1.0e~12, (ss - (s * s) / Real.fromInt c) / Real.fromInt (c - 1))
      val sig2L = sampleVar (cL, sL, ssL)
      val sig2R = sampleVar (cR, sR, ssR)

      (* Global cubic polynomial with jump at 0 for m^(3) *)
      val xCubic = RealVector.tabulate (n * 5, fn idx =>
        let
          val i = idx div 5
          val j = idx mod 5
          val xi = RealVector.sub (xAll, i)
        in
          if j = 0 then 1.0
          else if j = 1 then (if i >= nL then 1.0 else 0.0)
          else if j = 2 then xi
          else if j = 3 then xi * xi
          else xi * xi * xi
        end)
      val m3 =
        (let
           val fit3 = Regression.fitOls {x = T.fromRealVector ([n, 5], xCubic), y = T.fromRealVector ([n], yAll),
                                         weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05}
           val b3 = T.toRealVector (Regression.params fit3)
         in 6.0 * RealVector.sub (b3, 4) end)
        handle StatsError.Error _ => 0.0
      val h2Const = 3.56 * Math.pow (Real.max (1.0e~12, (sig2L + sig2R) / (fHat * Real.max (1.0e~6, m3 * m3))), 1.0 / 7.0)
      val h2L = Real.max (1.0e~6, h2Const * Math.pow (Real.fromInt nL, ~1.0 / 7.0))
      val h2R = Real.max (1.0e~6, h2Const * Math.pow (Real.fromInt nR, ~1.0 / 7.0))

      fun estM2 (sX, sY, hPilot, isRight) =
        let
          val deg2 =
            case sideMoments (sX, sY, hPilot, KernelUniform, 2) of
              SOME (beta2, _, _, n2) =>
                let
                  val m2 = 2.0 * RealVector.sub (beta2, 2) / (hPilot * hPilot)
                  val r = (720.0 * (if isRight then sig2R else sig2L)) / (Real.fromInt (Int.max (1, n2)) * Math.pow (hPilot, 4.0))
                in (m2, r) end
            | NONE => (0.0, 1.0)
        in deg2 end
      val (m2L, rL) = estM2 (xLeft, yLeft, h2L, false)
      val (m2R, rR) = estM2 (xRight, yRight, h2R, true)
      val dm2 = m2R - m2L
      val denom = fHat * (dm2 * dm2 + rL + rR)
      val ck = kernelIkConst kern
      val xSpan =
        let
          val mn = RealVector.foldl Real.min Real.posInf xAll
          val mx = RealVector.foldl Real.max Real.negInf xAll
        in mx - mn end
    in
      Real.min (0.5 * xSpan, Real.max (1.0e~12 * Real.max (1.0, xSpan), ck * Math.pow ((sig2L + sig2R) / Real.max (1.0e~12, denom), 0.2) * Math.pow (nf, ~0.2)))
    end

  fun rddSideStats (sideX : RealVector.vector, sideY : RealVector.vector, sideSig2 : RealVector.vector,
                    h : real, b : real, kern : rdd_kernel) =
    let
      val (beta1, invS1, c1_2, nEff) =
        case sideMoments (sideX, sideY, h, kern, 1) of
          SOME r => r
        | NONE => StatsError.fail (StatsError.InsufficientData, "insufficient observations inside RDD bandwidth")
      val (beta2, invS2, _, _) =
        case sideMoments (sideX, sideY, b, kern, 2) of
          SOME r => r
        | NONE => StatsError.fail (StatsError.InsufficientData, "insufficient observations inside RDD bias bandwidth")
      val muConv = RealVector.sub (beta1, 0)
      val gamma = RealVector.sub (invS1, 0) * RealVector.sub (c1_2, 0) + RealVector.sub (invS1, 1) * RealVector.sub (c1_2, 1)
      val bias = (h / b) * (h / b) * gamma * RealVector.sub (beta2, 2)
      val muBc = muConv - bias
      val n = RealVector.length sideX
      val ratioSq = (h / b) * (h / b)
      val lConvArr = RealArray.array (n, 0.0)
      val lBcArr = RealArray.array (n, 0.0)
      val (varConv, varRobust) =
        let
          fun loop (i, vc, vr) =
            if i >= n then (vc, vr)
            else
              let
                val xi = RealVector.sub (sideX, i)
                val uh = xi / h
                val wh = evalRddKernel (kern, uh)
                val lc = if wh > 0.0 then wh * (RealVector.sub (invS1, 0) + RealVector.sub (invS1, 1) * uh) else 0.0
                val ub = xi / b
                val wb = evalRddKernel (kern, ub)
                val lb2 = if wb > 0.0 then wb * (RealVector.sub (invS2, 6) + RealVector.sub (invS2, 7) * ub + RealVector.sub (invS2, 8) * ub * ub) else 0.0
                val lbc = lc - ratioSq * gamma * lb2
                val s2i = RealVector.sub (sideSig2, i)
              in
                RealArray.update (lConvArr, i, lc);
                RealArray.update (lBcArr, i, lbc);
                loop (i + 1, vc + lc * lc * s2i, vr + lbc * lbc * s2i)
              end
        in loop (0, 0.0, 0.0) end
    in
      {muConv = muConv, muBc = muBc, varConv = varConv, varRobust = varRobust,
       lConv = RealArray.vector lConvArr, lBc = RealArray.vector lBcArr, nEff = nEff}
    end

  fun splitSortRddSide (n : int, xCentered : RealVector.vector, yv : RealVector.vector, tvOpt : RealVector.vector option) =
    let
      val leftRaw =
        let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if RealVector.sub (xCentered, i) < 0.0 then c (i + 1, i :: a) else c (i + 1, a)
        in c (0, []) end
      val rightRaw =
        let fun c (i, a) = if i >= n then Vector.fromList (List.rev a) else if RealVector.sub (xCentered, i) >= 0.0 then c (i + 1, i :: a) else c (i + 1, a)
        in c (0, []) end
      val nL = Vector.length leftRaw
      val nR = Vector.length rightRaw
      val () = if nL < 4 orelse nR < 4 then StatsError.fail (StatsError.InsufficientData, "need at least 4 observations on each side of cutoff") else ()
      val ordL = sortIndicesBy (nL, fn (a, b) => RealVector.sub (xCentered, Vector.sub (leftRaw, a)) <= RealVector.sub (xCentered, Vector.sub (leftRaw, b)))
      val ordR = sortIndicesBy (nR, fn (a, b) => RealVector.sub (xCentered, Vector.sub (rightRaw, a)) <= RealVector.sub (xCentered, Vector.sub (rightRaw, b)))
      val xL = RealVector.tabulate (nL, fn k => RealVector.sub (xCentered, Vector.sub (leftRaw, Array.sub (ordL, k))))
      val yL = RealVector.tabulate (nL, fn k => RealVector.sub (yv, Vector.sub (leftRaw, Array.sub (ordL, k))))
      val xR = RealVector.tabulate (nR, fn k => RealVector.sub (xCentered, Vector.sub (rightRaw, Array.sub (ordR, k))))
      val yR = RealVector.tabulate (nR, fn k => RealVector.sub (yv, Vector.sub (rightRaw, Array.sub (ordR, k))))
      val tLOpt = Option.map (fn tv => RealVector.tabulate (nL, fn k => RealVector.sub (tv, Vector.sub (leftRaw, Array.sub (ordL, k))))) tvOpt
      val tROpt = Option.map (fn tv => RealVector.tabulate (nR, fn k => RealVector.sub (tv, Vector.sub (rightRaw, Array.sub (ordR, k))))) tvOpt
    in
      (xL, yL, tLOpt, nL, xR, yR, tROpt, nR)
    end

  fun selectRddBandwidths (bw : rdd_bw, xL, yL, xR, yR, kern : rdd_kernel) : real * real =
    case bw of
      BwFixed h =>
        if not (Real.isFinite h) orelse h <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "fixed bandwidth must be finite and > 0")
        else (h, h)
    | BwIk =>
        let val h = ikBandwidth (xL, yL, xR, yR, kern)
        in (h, h) end
    | BwCct =>
        let
          val h = ikBandwidth (xL, yL, xR, yR, kern)
          (* CCT quadratic bias pilot bandwidth b >= h *)
          val nL = RealVector.length xL
          val nR = RealVector.length xR
          val nf = Real.fromInt (nL + nR)
          val b = h * Math.pow (nf, 1.0 / 35.0) * 1.35
        in (h, b) end

  fun rddSharp {y, running, cutoff, kernel, bandwidth, alpha} : rdd_result =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = if not (Real.isFinite cutoff) then StatsError.fail (StatsError.InvalidConfig, "cutoff must be finite") else ()
        val (n, yv) = checkVec1D ("y", y)
        val (nr, rv) = checkVec1D ("running", running)
        val () = if nr <> n then StatsError.fail (StatsError.ShapeMismatch, "running length must match y") else ()
        val xCentered = RealVector.map (fn r => r - cutoff) rv
        val (xL, yL, _, nL, xR, yR, _, nR) = splitSortRddSide (n, xCentered, yv, NONE)
        val (h, b) = selectRddBandwidths (bandwidth, xL, yL, xR, yR, kernel)
        val sig2L = nnResiduals (xL, yL, 3)
        val sig2R = nnResiduals (xR, yR, 3)
        val stL = rddSideStats (xL, yL, sig2L, h, b, kernel)
        val stR = rddSideStats (xR, yR, sig2R, h, b, kernel)
        val estConv = #muConv stR - #muConv stL
        val seConv = Math.sqrt (Real.max (0.0, #varConv stR + #varConv stL))
        val (stat, pv, ciLo, ciHi) = normalInference (estConv, seConv, alpha)
        val estBc = #muBc stR - #muBc stL
        val seRob = Math.sqrt (Real.max (0.0, #varRobust stR + #varRobust stL))
        val (rStat, rPv, rCiLo, rCiHi) = normalInference (estBc, seRob, alpha)
      in
        {
          estimate = estConv, se = seConv, stat = stat, pValue = pv, ciLo = ciLo, ciHi = ciHi,
          bcEstimate = estBc, robustSe = seRob, robustStat = rStat, robustPValue = rPv,
          robustCiLo = rCiLo, robustCiHi = rCiHi,
          bandwidth = h, biasBandwidth = b, nLeft = nL, nRight = nR,
          nEffLeft = #nEff stL, nEffRight = #nEff stR
        }
      end)

  fun rddFuzzy {y, treat, running, cutoff, kernel, bandwidth, alpha} : rdd_result =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () = if not (Real.isFinite cutoff) then StatsError.fail (StatsError.InvalidConfig, "cutoff must be finite") else ()
        val (n, yv) = checkVec1D ("y", y)
        val (nt, tv) = checkVec1D ("treat", treat)
        val (nr, rv) = checkVec1D ("running", running)
        val () = if nt <> n orelse nr <> n then StatsError.fail (StatsError.ShapeMismatch, "input vector lengths must match") else ()
        val xCentered = RealVector.map (fn r => r - cutoff) rv
        val (xL, yL, tLOpt, nL, xR, yR, tROpt, nR) = splitSortRddSide (n, xCentered, yv, SOME tv)
        val tL = valOf tLOpt
        val tR = valOf tROpt
        val (h, b) = selectRddBandwidths (bandwidth, xL, yL, xR, yR, kernel)
        val dummySigL = RealVector.tabulate (nL, fn _ => 0.0)
        val dummySigR = RealVector.tabulate (nR, fn _ => 0.0)
        val yLSt = rddSideStats (xL, yL, dummySigL, h, b, kernel)
        val yRSt = rddSideStats (xR, yR, dummySigR, h, b, kernel)
        val tLSt = rddSideStats (xL, tL, dummySigL, h, b, kernel)
        val tRSt = rddSideStats (xR, tR, dummySigR, h, b, kernel)
        val tauY = #muConv yRSt - #muConv yLSt
        val tauD = #muConv tRSt - #muConv tLSt
        val tauYBc = #muBc yRSt - #muBc yLSt
        val tauDBc = #muBc tRSt - #muBc tLSt
        val () =
          if Real.abs tauD <= 1.0e~12 orelse Real.abs tauDBc <= 1.0e~12 then
            StatsError.fail (StatsError.SingularMatrix, "first-stage treatment jump at cutoff is zero")
          else ()
        val estConv = tauY / tauD
        val estBc = tauYBc / tauDBc

        fun fuzzySideVar (xS, yS, tS, lY, tau, denom) =
          let
            val m = RealVector.length xS
            val eS = RealVector.tabulate (m, fn i => RealVector.sub (yS, i) - tau * RealVector.sub (tS, i))
            val sig2 = nnResiduals (xS, eS, 3)
            fun sum (i, acc) =
              if i >= m then acc / (denom * denom)
              else let val li = RealVector.sub (lY, i) in sum (i + 1, acc + li * li * RealVector.sub (sig2, i)) end
          in sum (0, 0.0) end
        val seConv = Math.sqrt (Real.max (0.0, fuzzySideVar (xL, yL, tL, #lConv yLSt, estConv, tauD) +
                                              fuzzySideVar (xR, yR, tR, #lConv yRSt, estConv, tauD)))
        val seRob = Math.sqrt (Real.max (0.0, fuzzySideVar (xL, yL, tL, #lBc yLSt, estBc, tauDBc) +
                                             fuzzySideVar (xR, yR, tR, #lBc yRSt, estBc, tauDBc)))
        val (stat, pv, ciLo, ciHi) = normalInference (estConv, seConv, alpha)
        val (rStat, rPv, rCiLo, rCiHi) = normalInference (estBc, seRob, alpha)
      in
        {
          estimate = estConv, se = seConv, stat = stat, pValue = pv, ciLo = ciLo, ciHi = ciHi,
          bcEstimate = estBc, robustSe = seRob, robustStat = rStat, robustPValue = rPv,
          robustCiLo = rCiLo, robustCiHi = rCiHi,
          bandwidth = h, biasBandwidth = b, nLeft = nL, nRight = nR,
          nEffLeft = #nEff yLSt, nEffRight = #nEff yRSt
        }
      end)

  fun mccraryDensityTest {running, cutoff, binSize, bandwidth} : mccrary_result =
    translateBoundary (fn () =>
      let
        val () = if not (Real.isFinite cutoff) then StatsError.fail (StatsError.InvalidConfig, "cutoff must be finite") else ()
        val (n, rv) = checkVec1D ("running", running)
        val () = if n < 10 then StatsError.fail (StatsError.InsufficientData, "need at least 10 observations for McCrary test") else ()
        val xc = RealVector.map (fn r => r - cutoff) rv
        val nf = Real.fromInt n
        val xMean = RealVector.foldl (op +) 0.0 xc / nf
        val xSd = Math.sqrt (Real.max (1.0e~12, RealVector.foldl (fn (v, a) => let val d = v - xMean in a + d * d end) 0.0 xc / Real.fromInt (n - 1)))
        val bSize =
          case binSize of
            SOME b => if not (Real.isFinite b) orelse b <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "binSize must be > 0") else b
          | NONE => 2.0 * xSd * Math.pow (nf, ~0.5)
        val mnX = RealVector.foldl Real.min Real.posInf xc
        val mxX = RealVector.foldl Real.max Real.negInf xc
        val () = if mnX >= 0.0 orelse mxX <= 0.0 then StatsError.fail (StatsError.InsufficientData, "observations must span both sides of cutoff") else ()
        val maxBinsF = Real.fromInt (#maxSamples lim)
        val () =
          if ~mnX / bSize > maxBinsF orelse mxX / bSize > maxBinsF then
            StatsError.fail (StatsError.LimitExceeded, "too many histogram bins")
          else ()
        val kLeft = Int.max (2, Real.ceil (~mnX / bSize))
        val kRight = Int.max (2, Real.ceil (mxX / bSize))
        val () = if kLeft + kRight > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "too many histogram bins") else ()
        val cntL = Array.array (kLeft, 0)
        val cntR = Array.array (kRight, 0)
        val nL = ref 0
        val nR = ref 0
        val () =
          let
            fun binObs i =
              if i >= n then ()
              else
                let val xi = RealVector.sub (xc, i)
                in
                  if xi < 0.0 then
                    let val idx = Int.max (0, Int.min (kLeft - 1, Real.floor (~xi / bSize)))
                    in nL := !nL + 1; Array.update (cntL, idx, Array.sub (cntL, idx) + 1) end
                  else
                    let val idx = Int.max (0, Int.min (kRight - 1, Real.floor (xi / bSize)))
                    in nR := !nR + 1; Array.update (cntR, idx, Array.sub (cntR, idx) + 1) end;
                  binObs (i + 1)
                end
          in binObs 0 end
        val xBinsL = RealVector.tabulate (kLeft, fn k => ~(Real.fromInt k + 0.5) * bSize)
        val yBinsL = RealVector.tabulate (kLeft, fn k => Real.fromInt (Array.sub (cntL, k)) / (nf * bSize))
        val xBinsR = RealVector.tabulate (kRight, fn k => (Real.fromInt k + 0.5) * bSize)
        val yBinsR = RealVector.tabulate (kRight, fn k => Real.fromInt (Array.sub (cntR, k)) / (nf * bSize))
        val hBw =
          case bandwidth of
            SOME h => if not (Real.isFinite h) orelse h <= 2.0 * bSize then StatsError.fail (StatsError.InvalidConfig, "bandwidth must be > 2 * binSize") else h
          | NONE => Real.max (4.0 * bSize, 1.5 * xSd * Math.pow (nf, ~0.2))
        val stL =
          case sideMoments (xBinsL, yBinsL, hBw, KernelTriangular, 1) of
            SOME r => r
          | NONE => StatsError.fail (StatsError.InsufficientData, "insufficient bins on left side for McCrary test")
        val stR =
          case sideMoments (xBinsR, yBinsR, hBw, KernelTriangular, 1) of
            SOME r => r
          | NONE => StatsError.fail (StatsError.InsufficientData, "insufficient bins on right side for McCrary test")
        val fL = RealVector.sub (#1 stL, 0)
        val fR = RealVector.sub (#1 stR, 0)
        val () = if fL <= 1.0e~14 orelse fR <= 1.0e~14 then StatsError.fail (StatsError.InsufficientData, "estimated boundary density is non-positive") else ()
        val theta = Math.ln fR - Math.ln fL
        (* McCrary (2008) asymptotic SE: sqrt( (24 / 5) * (1 / (n * h)) * (1/fL + 1/fR) ) *)
        val se = Math.sqrt (Real.max (0.0, (24.0 / 5.0) * (1.0 / (nf * hBw)) * (1.0 / fL + 1.0 / fR)))
        val zStat = if se > 0.0 then theta / se else 0.0
        val pv = 2.0 * Dist.sf stdNormal (Real.abs zStat)
      in
        {
          theta = theta, se = se, zStat = zStat, pValue = pv,
          binSize = bSize, bandwidth = hBw, nLeft = !nL, nRight = !nR
        }
      end)

  (* ---- Synthetic Control (Simplex Optimization + Duchi Projection + Placebo Inference) ---- *)

  fun projectSimplex (v : RealVector.vector) : RealVector.vector =
    let
      val jDim = RealVector.length v
      val ord = sortIndicesBy (jDim, fn (a, b) => RealVector.sub (v, a) >= RealVector.sub (v, b))
      fun findRho (j, sumU, rho, rhoSum) =
        if j >= jDim then (rho, rhoSum)
        else
          let
            val uj = RealVector.sub (v, Array.sub (ord, j))
            val nextSum = sumU + uj
            val cond = uj - (nextSum - 1.0) / Real.fromInt (j + 1) > 0.0
          in
            if cond then findRho (j + 1, nextSum, j, nextSum)
            else findRho (j + 1, nextSum, rho, rhoSum)
          end
      val (rho, rhoSum) = findRho (0, 0.0, 0, RealVector.sub (v, Array.sub (ord, 0)))
      val tau = (rhoSum - 1.0) / Real.fromInt (rho + 1)
    in
      RealVector.tabulate (jDim, fn i => Real.max (0.0, RealVector.sub (v, i) - tau))
    end

  fun solveSynthSimplex (kDim : int, jDim : int, x1 : RealVector.vector, x0 : RealVector.vector,
                         vDiag : RealVector.vector, maxIter : int, tol : real)
    : RealVector.vector * bool =
    if jDim = 1 then (RealVector.fromList [1.0], true)
    else
      let
        (* H = X0^T diag(V) X0 (J x J), c = X0^T diag(V) X1 (J), normalized for scale invariance *)
        val x0T = T.fromRealVector ([kDim, jDim], x0)
        val vTen = T.fromRealVector ([kDim, 1], vDiag)
        val vx0 = T.mul (x0T, vTen)
        val hRaw = symmetrize (jDim, T.toRealVector (B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0, a = x0T, b = vx0, beta = 0.0, c = NONE}))
        val cRaw = T.toRealVector (B.mv (T.transpose2d vx0, T.fromRealVector ([kDim], x1)))
        val traceRaw =
          let fun tr (j, a) = if j >= jDim then a else tr (j + 1, a + RealVector.sub (hRaw, j * jDim + j))
          in tr (0, 0.0) end
        val maxAbsC = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 cRaw
        val hScale = Real.max (1.0e~12, Real.max (traceRaw / Real.fromInt jDim, maxAbsC))
        val invScale = 1.0 / hScale
        val hMat = RealVector.map (fn v => invScale * v) hRaw
        val cVec = RealVector.map (fn v => invScale * v) cRaw
        val hTen = T.fromRealVector ([jDim, jDim], hMat)

        fun gradOf (w : RealVector.vector) : RealVector.vector =
          let val hw = T.toRealVector (B.mv (hTen, T.fromRealVector ([jDim], w)))
          in RealVector.tabulate (jDim, fn j => RealVector.sub (hw, j) - RealVector.sub (cVec, j)) end

        (* Spectral Projected Gradient (Barzilai-Borwein + exact quadratic ray search + FW safeguard) *)
        val w0 = RealVector.tabulate (jDim, fn _ => 1.0 / Real.fromInt jDim)
        val g0 = gradOf w0
        val traceH =
          let fun tr (j, a) = if j >= jDim then a else tr (j + 1, a + RealVector.sub (hMat, j * jDim + j))
          in Real.max (1.0e~12, tr (0, 0.0)) end
        val alpha0 = Real.fromInt jDim / traceH

        fun spgLoop (it, wCur, gCur, alphaBb) =
          let
            val (minJ, minG) =
              let
                fun findMin (j, bj, bg) =
                  if j >= jDim then (bj, bg)
                  else
                    let val gj = RealVector.sub (gCur, j)
                    in if gj < bg then findMin (j + 1, j, gj) else findMin (j + 1, bj, bg) end
              in findMin (1, 0, RealVector.sub (gCur, 0)) end
            val fwGap =
              let fun s (j, a) = if j >= jDim then a else s (j + 1, a + RealVector.sub (wCur, j) * (RealVector.sub (gCur, j) - minG))
              in s (0, 0.0) end
          in
            if fwGap <= tol then (projectSimplex wCur, true)
            else if it >= maxIter then (projectSimplex wCur, false)
            else
              let
                val cand = projectSimplex (RealVector.tabulate (jDim, fn j => RealVector.sub (wCur, j) - alphaBb * RealVector.sub (gCur, j)))
                val dSpg = RealVector.tabulate (jDim, fn j => RealVector.sub (cand, j) - RealVector.sub (wCur, j))
                fun evalDir (d : RealVector.vector) =
                  let
                    val hd = T.toRealVector (B.mv (hTen, T.fromRealVector ([jDim], d)))
                    fun dots (j, gd, dhd) =
                      if j >= jDim then (gd, dhd)
                      else dots (j + 1, gd + RealVector.sub (gCur, j) * RealVector.sub (d, j), dhd + RealVector.sub (d, j) * RealVector.sub (hd, j))
                    val (gd, dhd) = dots (0, 0.0, 0.0)
                    val stepT =
                      if gd >= 0.0 then 0.0
                      else if dhd <= 1.0e~30 then 1.0
                      else Real.max (0.0, Real.min (1.0, ~gd / dhd))
                  in (d, stepT) end
                val (dUse, stepT, usedFw) =
                  let val (d1, t1) = evalDir dSpg
                  in
                    if t1 > 1.0e~15 then (d1, t1, false)
                    else
                      let
                        val dFw = RealVector.tabulate (jDim, fn j => (if j = minJ then 1.0 else 0.0) - RealVector.sub (wCur, j))
                        val (d2, t2) = evalDir dFw
                      in (d2, t2, true) end
                  end
              in
                if stepT <= 1.0e~15 then (projectSimplex wCur, fwGap <= Real.max (tol, 1.0e~6))
                else
                  let
                    val wNext = RealVector.tabulate (jDim, fn j => RealVector.sub (wCur, j) + stepT * RealVector.sub (dUse, j))
                    val gNext = gradOf wNext
                    val nextAlpha =
                      if usedFw then alpha0
                      else
                        let
                          fun bbDots (j, ss, sy) =
                            if j >= jDim then (ss, sy)
                            else
                              let
                                val sj = RealVector.sub (wNext, j) - RealVector.sub (wCur, j)
                                val yj = RealVector.sub (gNext, j) - RealVector.sub (gCur, j)
                              in bbDots (j + 1, ss + sj * sj, sy + sj * yj) end
                          val (ss, sy) = bbDots (0, 0.0, 0.0)
                        in
                          if sy > 1.0e~20 then Real.max (1.0e~10, Real.min (1.0e10, ss / sy))
                          else alpha0
                        end
                  in
                    spgLoop (it + 1, wNext, gNext, nextAlpha)
                  end
              end
          end
      in
        spgLoop (0, w0, g0, alpha0)
      end

  fun syntheticControl {yPreTreated, yPostTreated, yPreControl, yPostControl,
                        xTreated, xControl, vWeights, runPlacebo, maxIter, tol} : synth_result =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite tol) orelse tol <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "tol must be finite and > 0")
          else if maxIter < 1 then StatsError.fail (StatsError.InvalidConfig, "maxIter must be >= 1")
          else if maxIter > #maxIter lim then StatsError.fail (StatsError.LimitExceeded, "maxIter exceeds limit")
          else ()
        val (tPre, y1Pre) = checkVec1D ("yPreTreated", yPreTreated)
        val (tPost, y1Post) = checkVec1D ("yPostTreated", yPostTreated)
        val (_, jDonors, y0Pre) = checkMat2D ("yPreControl", yPreControl, SOME tPre)
        val (_, jPost, y0Post) = checkMat2D ("yPostControl", yPostControl, SOME tPost)
        val () = if jPost <> jDonors then StatsError.fail (StatsError.ShapeMismatch, "donor count mismatch between yPreControl and yPostControl") else ()
        val () = if runPlacebo andalso jDonors < 2 then StatsError.fail (StatsError.InsufficientData, "need at least 2 donors for placebo inference") else ()

        val (kPred, x1Raw, x0Raw) =
          case (xTreated, xControl) of
            (NONE, NONE) => (tPre, y1Pre, y0Pre)
          | (SOME xt, SOME xc) =>
              let
                val (kx, x1v) = checkVec1D ("xTreated", xt)
                val (_, jx, x0v) = checkMat2D ("xControl", xc, SOME kx)
                val () = if jx <> jDonors then StatsError.fail (StatsError.ShapeMismatch, "xControl column count must match donor count") else ()
              in (kx, x1v, x0v) end
          | _ => StatsError.fail (StatsError.InvalidConfig, "xTreated and xControl must both be SOME or both be NONE")

        (* Only standardize heterogeneous covariates when optimizing V automatically;
           preserve exact user-supplied vWeights and direct yPre MSPE when xTreated = NONE *)
        val useStd = Option.isSome xTreated andalso not (Option.isSome vWeights)
        val (x1Opt, x0Opt) =
          if not useStd then (x1Raw, x0Raw)
          else
            let
              val mArr = RealArray.array (kPred, 0.0)
              val sArr = RealArray.array (kPred, 1.0)
              fun compK k =
                if k >= kPred then ()
                else
                  let
                    val x1k = RealVector.sub (x1Raw, k)
                    fun sumC (j, s, ss) =
                      if j >= jDonors then (s, ss)
                      else let val v = RealVector.sub (x0Raw, k * jDonors + j) in sumC (j + 1, s + v, ss + v * v) end
                    val (sC, ssC) = sumC (0, x1k, x1k * x1k)
                    val cnt = Real.fromInt (jDonors + 1)
                    val mu = sC / cnt
                    val varK = Real.max (0.0, (ssC - cnt * mu * mu) / Real.fromInt jDonors)
                    val sd = Math.sqrt varK
                  in
                    RealArray.update (mArr, k, mu);
                    RealArray.update (sArr, k, if sd > 1.0e~12 then sd else 1.0);
                    compK (k + 1)
                  end
              val () = compK 0
              val x1s = RealVector.tabulate (kPred, fn k => (RealVector.sub (x1Raw, k) - RealArray.sub (mArr, k)) / RealArray.sub (sArr, k))
              val x0s = RealVector.tabulate (kPred * jDonors, fn idx =>
                let val k = idx div jDonors in (RealVector.sub (x0Raw, idx) - RealArray.sub (mArr, k)) / RealArray.sub (sArr, k) end)
            in (x1s, x0s) end

        fun preMspe (y1p : RealVector.vector, y0p : RealVector.vector, jCnt : int, w : RealVector.vector) : real =
          let
            fun tLoop (t, acc) =
              if t >= tPre then acc / Real.fromInt tPre
              else
                let
                  fun dot (j, s) = if j >= jCnt then s else dot (j + 1, s + RealVector.sub (y0p, t * jCnt + j) * RealVector.sub (w, j))
                  val d = RealVector.sub (y1p, t) - dot (0, 0.0)
                in tLoop (t + 1, acc + d * d) end
          in tLoop (0, 0.0) end

        val vUsed =
          case vWeights of
            SOME vt =>
              let
                val (kv, vv) = checkVec1D ("vWeights", vt)
                val () = if kv <> kPred then StatsError.fail (StatsError.ShapeMismatch, "vWeights length must match predictor dimension") else ()
                val () = RealVector.app (fn v => if v < 0.0 then StatsError.fail (StatsError.InvalidInput, "vWeights must be non-negative") else ()) vv
                val sumV = RealVector.foldl (op +) 0.0 vv
                val () = if sumV <= 0.0 then StatsError.fail (StatsError.InvalidInput, "vWeights must have positive sum") else ()
              in RealVector.map (fn v => v / sumV) vv end
          | NONE =>
              if kPred = 1 orelse not (Option.isSome xTreated) then
                RealVector.tabulate (kPred, fn _ => 1.0 / Real.fromInt kPred)
              else
                (* Optimize V in simplex via softmax parameterization with Nelder-Mead *)
                let
                  fun vFromTheta (theta : RealVector.vector) : RealVector.vector =
                    let
                      val raw = RealVector.tabulate (kPred, fn k => if k = 0 then 0.0 else RealVector.sub (theta, k - 1))
                      val mx = RealVector.foldl Real.max Real.negInf raw
                      val ex = RealVector.map (fn z => Math.exp (Real.max (~50.0, Real.min (50.0, z - mx)))) raw
                      val sm = RealVector.foldl (op +) 0.0 ex
                    in RealVector.map (fn e => e / sm) ex end
                  fun outerObj (theta : RealVector.vector) : real =
                    let
                      val vCand = vFromTheta theta
                      val (wCand, _) = solveSynthSimplex (kPred, jDonors, x1Opt, x0Opt, vCand, maxIter, tol)
                    in preMspe (y1Pre, y0Pre, jDonors, wCand) end
                  val initTh = RealVector.tabulate (kPred - 1, fn _ => 0.0)
                  val stepTh = RealVector.tabulate (kPred - 1, fn _ => 0.5)
                  val nm = Optimize.nelderMead {objective = outerObj, initial = initTh, step = stepTh, tol = 1.0e~6, maxIter = Int.min (200, kPred * 50)}
                in vFromTheta (#params nm) end

        val (wStar, conv) = solveSynthSimplex (kPred, jDonors, x1Opt, x0Opt, vUsed, maxIter, tol)
        val yPreSynth = RealVector.tabulate (tPre, fn t =>
          let fun dot (j, s) = if j >= jDonors then s else dot (j + 1, s + RealVector.sub (y0Pre, t * jDonors + j) * RealVector.sub (wStar, j))
          in dot (0, 0.0) end)
        val yPostSynth = RealVector.tabulate (tPost, fn t =>
          let fun dot (j, s) = if j >= jDonors then s else dot (j + 1, s + RealVector.sub (y0Post, t * jDonors + j) * RealVector.sub (wStar, j))
          in dot (0, 0.0) end)
        val effects = RealVector.tabulate (tPost, fn t => RealVector.sub (y1Post, t) - RealVector.sub (yPostSynth, t))
        val avgPost = RealVector.foldl (op +) 0.0 effects / Real.fromInt tPost
        val preRmspe = Math.sqrt (preMspe (y1Pre, y0Pre, jDonors, wStar))
        val postRmspe = Math.sqrt (RealVector.foldl (fn (e, s) => s + e * e) 0.0 effects / Real.fromInt tPost)
        val ratio1 = postRmspe / Real.max (1.0e~12, preRmspe)

        val (placeboP, periodP) =
          if not runPlacebo then (NONE, NONE)
          else
            let
              val jSub = jDonors - 1
              val geRatio = ref 1
              val gePeriod = Array.array (tPost, 1)
              fun runDon j0 =
                if j0 >= jDonors then ()
                else
                  let
                    val x1P = RealVector.tabulate (kPred, fn k => RealVector.sub (x0Opt, k * jDonors + j0))
                    val x0P = RealVector.tabulate (kPred * jSub, fn idx =>
                      let val k = idx div jSub val c = idx mod jSub val origJ = if c < j0 then c else c + 1
                      in RealVector.sub (x0Opt, k * jDonors + origJ) end)
                    val (wP, _) = solveSynthSimplex (kPred, jSub, x1P, x0P, vUsed, maxIter, tol)
                    val y1PreP = RealVector.tabulate (tPre, fn t => RealVector.sub (y0Pre, t * jDonors + j0))
                    val y0PreP = RealVector.tabulate (tPre * jSub, fn idx =>
                      let val t = idx div jSub val c = idx mod jSub val origJ = if c < j0 then c else c + 1
                      in RealVector.sub (y0Pre, t * jDonors + origJ) end)
                    val preRP = Math.sqrt (preMspe (y1PreP, y0PreP, jSub, wP))
                    val effP = RealVector.tabulate (tPost, fn t =>
                      let
                        fun dot (c, s) =
                          if c >= jSub then s
                          else let val origJ = if c < j0 then c else c + 1
                               in dot (c + 1, s + RealVector.sub (y0Post, t * jDonors + origJ) * RealVector.sub (wP, c)) end
                      in RealVector.sub (y0Post, t * jDonors + j0) - dot (0, 0.0) end)
                    val postRP = Math.sqrt (RealVector.foldl (fn (e, s) => s + e * e) 0.0 effP / Real.fromInt tPost)
                    val ratioP = postRP / Real.max (1.0e~12, preRP)
                    val () = if ratioP >= ratio1 then geRatio := !geRatio + 1 else ()
                    fun updT t =
                      if t >= tPost then ()
                      else
                        (if Real.abs (RealVector.sub (effP, t)) >= Real.abs (RealVector.sub (effects, t)) then
                           Array.update (gePeriod, t, Array.sub (gePeriod, t) + 1)
                         else ();
                         updT (t + 1))
                  in updT 0; runDon (j0 + 1) end
              val () = runDon 0
              val denom = Real.fromInt (jDonors + 1)
              val pOv = Real.fromInt (!geRatio) / denom
              val pPer = T.fromRealVector ([tPost], RealVector.tabulate (tPost, fn t => Real.fromInt (Array.sub (gePeriod, t)) / denom))
            in (SOME pOv, SOME pPer) end
      in
        {
          weights = T.fromRealVector ([jDonors], wStar),
          vWeights = T.fromRealVector ([kPred], vUsed),
          preTreated = yPreTreated,
          preSynth = T.fromRealVector ([tPre], yPreSynth),
          postTreated = yPostTreated,
          postSynth = T.fromRealVector ([tPost], yPostSynth),
          effects = T.fromRealVector ([tPost], effects),
          avgPostEffect = avgPost,
          preRmspe = preRmspe,
          postRmspe = postRmspe,
          rmspeRatio = ratio1,
          placeboPValue = placeboP,
          periodPValues = periodP,
          converged = conv
        }
      end)
end
